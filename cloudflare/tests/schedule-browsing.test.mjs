import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import worker from '../src/worker.mjs';
import bundle from '../model.json' with {type:'json'};
import {nyDate} from '../src/feeds.mjs';
import {writeCache,readCache} from '../src/store.mjs';
import {addDays,refreshTomorrowSchedule,refreshJob} from '../src/service.mjs';
function memory(t) {
  const raw=new DatabaseSync(':memory:');raw.exec(readFileSync(new URL('../migrations/0001_initial.sql',import.meta.url),'utf8'));
  t.after(()=>raw.close());return {raw,prepare(sql) {const stmt=raw.prepare(sql);const bind=values=>({bind:(...args)=>bind(args),
    all:async()=>({results:stmt.all(...values)}),first:async()=>stmt.get(...values)??null,run:async()=>({meta:{changes:Number(stmt.run(...values).changes)}})});return bind([]);}};
}
const fixture=(date,id='1')=>({id,date:`${date}T23:00:00Z`,season:{year:Number(date.slice(0,4))+(Number(date.slice(5,7))>=7?1:0),type:2},
  status:{type:{name:'STATUS_SCHEDULED',completed:false}},competitions:[{neutralSite:false,notes:[],competitors:[
    {homeAway:'home',team:{id:'1',displayName:'Home',abbreviation:'H'},score:'0'},
    {homeAway:'away',team:{id:'2',displayName:'Away',abbreviation:'A'},score:'0'}]}]});
const json=body=>({ok:true,status:200,json:async()=>body,text:async()=>''});

test('dated schedule requests are read-only, bounded to NY yesterday/tomorrow, and expose no inference fields',async t=>{
  const db=memory(t),now=Date.parse('2026-11-17T04:55:00Z');t.mock.method(Date,'now',()=>now);
  const today=nyDate(new Date(now).toISOString()),tomorrow=addDays(today,1);
  assert.equal(today,'2026-11-16');
  await writeCache(db,`schedule:${tomorrow}`,[{game_id:'1',game_date:tomorrow,tipoff_utc:`${tomorrow}T23:00:00Z`,home_id:'1',away_id:'2',status:'STATUS_POSTPONED',
    prediction:{probability:.99},darko_prediction:{probability:.99},raw_csv:'PRIVATE',betting_lines:{private:true}}],new Date(now).toISOString());
  const before=db.raw.prepare('SELECT * FROM cache').all();
  const request=date=>worker.fetch(new Request(`https://example.test/api/schedule?date=${date}`),{DB:db});
  const response=await request(tomorrow);assert.equal(response.status,200);const output=await response.json();
  assert.equal(output.date,tomorrow);assert.equal(output.today,today);assert.equal(output.schedule.stale,false);
  assert.equal(output.schedule.data[0].status,'STATUS_POSTPONED');assert.doesNotMatch(JSON.stringify(output),/prediction|PRIVATE|raw_csv|betting_lines/);
  for(const date of ['2026-02-30',addDays(today,-2),addDays(today,2),'not-a-date']) assert.equal((await request(date)).status,400);
  assert.equal((await request(addDays(today,-1))).status,200);
  assert.equal((await worker.fetch(new Request(`https://example.test/api/schedule?date=${tomorrow}`,{method:'POST'}),{DB:db})).status,405);
  assert.deepEqual(db.raw.prepare('SELECT * FROM cache').all(),before);assert.equal(db.raw.prepare('SELECT count(*) n FROM forecasts').get().n,0);
});

test('missing schedule and confirmed no-games schedule remain distinct',async t=>{
  const db=memory(t),today=nyDate(new Date().toISOString()),url=`https://example.test/api/schedule?date=${today}`;
  const missing=await (await worker.fetch(new Request(url),{DB:db})).json();assert.equal(missing.schedule.data,null);assert.equal(missing.schedule.stale,true);
  const missingToday=await (await worker.fetch(new Request('https://example.test/api/today'),{DB:db})).json();assert.equal(missingToday.schedule.data,null);
  await writeCache(db,`schedule:${today}`,[],new Date().toISOString());
  const empty=await (await worker.fetch(new Request(url),{DB:db})).json();assert.deepEqual(empty.schedule.data,[]);assert.equal(empty.schedule.stale,false);
  const emptyToday=await (await worker.fetch(new Request('https://example.test/api/today'),{DB:db})).json();assert.deepEqual(emptyToday.schedule.data,[]);
});

test('tomorrow prefetch respects one-hour TTL, retains successful fixtures on outage, and never records forecasts',async t=>{
  const db=memory(t),today='2026-11-16',now=Date.parse('2026-11-16T17:00:00Z'),tomorrow=addDays(today,1);let requests=0,fail=false;
  t.mock.method(console,'warn',()=>{});
  const fetcher=async url=>{requests++;assert.equal(new URL(url).searchParams.get('dates'),tomorrow.replaceAll('-',''));
    if(fail) throw new Error('Synthetic outage');return json({events:[fixture(tomorrow)]});};
  const first=await refreshTomorrowSchedule(db,today,{fetcher,now});assert.equal(first.data.length,1);
  await refreshTomorrowSchedule(db,today,{fetcher,now:now+3599000});assert.equal(requests,1);
  fail=true;const failed=await refreshTomorrowSchedule(db,today,{fetcher,now:now+3601000});assert.equal(requests,2);
  assert.deepEqual(failed.data,first.data);assert.equal(failed.retrieved_at,first.retrieved_at);assert.match(failed.error,/outage/);
  assert.equal(db.raw.prepare('SELECT count(*) n FROM forecasts').get().n,0);assert.equal(db.raw.prepare('SELECT count(*) n FROM observed_games').get().n,0);
  const broken={prepare(){throw new Error('Synthetic database outage');}};
  assert.equal(await refreshTomorrowSchedule(broken,today,{fetcher,now}),null);
});

test('schedule job prefetches future fixtures without enrolling or inferring tomorrow’s games',async t=>{
  const db=memory(t),now=Date.now(),today=nyDate(new Date(now).toISOString()),tomorrow=addDays(today,1),seen=[];
  t.mock.method(console,'error',()=>{});t.mock.method(console,'warn',()=>{});
  const fetcher=async url=>{const date=new URL(url).searchParams.get('dates');if(date) seen.push(date);
    return json({events:date===tomorrow.replaceAll('-','')?[fixture(tomorrow,'future-only')]:[]});};
  await refreshJob(db,bundle,'schedule',{fetcher,now});
  assert.ok(seen.includes(tomorrow.replaceAll('-','')));assert.equal((await readCache(db,`schedule:${tomorrow}`)).data[0].game_id,'future-only');
  assert.equal(db.raw.prepare('SELECT count(*) n FROM forecasts').get().n,0);assert.equal(db.raw.prepare('SELECT count(*) n FROM observed_games').get().n,0);
});
