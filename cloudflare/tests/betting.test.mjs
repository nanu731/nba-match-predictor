import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import bundle from '../model.json' with {type:'json'};
import {writeCache,saveResults,readCache} from '../src/store.mjs';
import {captureBetting,settleBetting,advanceBetting,readBetting,refreshBetting} from '../src/betting.mjs';
import worker from '../src/worker.mjs';

const now=Date.parse('2026-11-13T18:00:00Z'),date='2026-11-13',iso=time=>new Date(time).toISOString();
const baseline={id:'market-baseline',status:'baseline',coefficients:{a:0,b:0}};
function memory(t) {
  const raw=new DatabaseSync(':memory:');
  for(const file of ['0001_initial.sql','0002_betting.sql']) raw.exec(readFileSync(new URL('../migrations/'+file,import.meta.url),'utf8'));
  t.after(()=>raw.close());
  const db={raw,prepare(sql) {
    const stmt=raw.prepare(sql);
    const bound=args=>({bind:(...next)=>bound(next),first:async()=>stmt.get(...args)??null,
      all:async()=>({results:stmt.all(...args)}),run:async()=>({meta:{changes:Number(stmt.run(...args).changes)}})});
    return bound([]);
  },async batch(statements) {
    raw.exec('BEGIN');
    try {const result=[];for(const statement of statements) result.push(await statement.run());raw.exec('COMMIT');return result;}
    catch(error) {raw.exec('ROLLBACK');throw error;}
  }};
  return db;
}
const game=(id='1',tip=now+3600000)=>({game_id:id,game_date:date,season:2027,season_type:2,cup_final:false,
  home_id:'1',away_id:'2',home_team:'Atlanta Hawks',away_team:'Boston Celtics',neutral_site:true,
  tipoff_utc:iso(tip),status:'STATUS_SCHEDULED',completed:false});
async function inputs(db,games=[game()],time=now) {
  await writeCache(db,'schedule:'+date,games,iso(time));
  await writeCache(db,'darko:'+date,{source:'DARKO',date,ratings_as_of:iso(time),rotation_as_of:iso(time),
    games:games.map(g=>({game_id:g.game_id,home_id:g.home_id,away_id:g.away_id,possessions:100,
      ratings:{home:{offense:2,defense:0},away:{offense:0,defense:0}}}))},iso(time));
  await writeCache(db,'moneyline-feed:'+date,{games:games.flatMap(g=>['FanDuel','DraftKings','Caesars'].map(bookmaker=>({
    game_id:g.game_id,home_id:g.home_id,away_id:g.away_id,tipoff:g.tipoff_utc,bookmaker,
    home_moneyline:100,away_moneyline:100,source_retrieved_at:iso(time),updated_at:null,source_url:'https://www.scoredy.com/basketball'
  })))},iso(time));
}

test('one-hour capture freezes both model inputs and all quotes; later information cannot overwrite a decision',async t=>{
  const db=memory(t);await inputs(db);
  await captureBetting(db,bundle,date,{champion:baseline},now-1);
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_decisions').get().n,0);
  await captureBetting(db,bundle,date,{champion:baseline},now);
  const original=db.raw.prepare('SELECT payload FROM betting_decisions').get().payload;
  const saved=JSON.parse(original);
  assert.equal(saved.snapshot.quotes.length,3);assert.equal(saved.snapshot.eligible,true);
  assert.equal(saved.snapshot.market_probability,.5);assert.ok(saved.snapshot.darko_probability>.5);
  assert.equal(saved.decision.action,'pass');
  await inputs(db,[game()],now+60000);
  await captureBetting(db,bundle,date,{champion:{...baseline,id:'changed'}},now+60000);
  assert.equal(db.raw.prepare('SELECT payload FROM betting_decisions').get().payload,original);
});

test('missed window and missing prices remain explicit passes without reconstructed training observations',async t=>{
  const db=memory(t);await inputs(db,[game('late',now+3200000),game('missing')]);
  await writeCache(db,'moneyline-feed:'+date,{games:[]},iso(now));
  await captureBetting(db,bundle,date,{champion:baseline},now);
  const rows=(await readBetting(db,date,date,now)).games;
  assert.equal(rows.length,2);assert.ok(rows.every(row=>!row.eligible&&row.decision.action==='pass'));
  assert.match(rows.find(row=>row.game_id==='late').decision.reason,/window was missed/);
  assert.equal(rows.find(row=>row.game_id==='late').darko_probability,null);
});

test('results settle original paper prices once, void reschedules, and never mutate saved decisions',async t=>{
  const db=memory(t);await inputs(db,[game('winner'),game('void')]);
  await captureBetting(db,bundle,date,{champion:baseline},now);
  const row=db.raw.prepare('SELECT payload FROM betting_decisions WHERE game_id=?').get('winner');
  const saved=JSON.parse(row.payload);
  saved.decision={action:'paper_candidate',side:'home',decimal_odds:2.5,odds:150,stake:1};
  db.raw.prepare('UPDATE betting_decisions SET payload=? WHERE game_id=?').run(JSON.stringify(saved),'winner');
  const immutable=db.raw.prepare('SELECT payload FROM betting_decisions WHERE game_id=?').get('winner').payload;
  await saveResults(db,[{...game('winner'),status:'STATUS_FINAL',completed:true,home_score:112,away_score:110}]);
  await writeCache(db,'schedule:'+date,[{...game('void'),status:'STATUS_POSTPONED'}],iso(now+4*3600000));
  await settleBetting(db,now+4*3600000);await settleBetting(db,now+5*3600000);
  const view=await readBetting(db,date,date,now+5*3600000);
  assert.equal(view.summary.profit_units,1.5);assert.equal(view.summary.yield,1.5);
  assert.equal(view.summary.settled,1);assert.equal(view.summary.wins,1);
  assert.equal(view.games.find(row=>row.game_id==='void').settlement.status,'void');
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_settlements').get().n,2);
  assert.equal(db.raw.prepare('SELECT payload FROM betting_decisions WHERE game_id=?').get('winner').payload,immutable);
});

test('weekly fitting is idempotent and a frozen trial does not change when a newer model is queued',async t=>{
  const db=memory(t);
  const first=await advanceBetting(db,now);
  await advanceBetting(db,now+3600000);
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_models').get().n,1);
  assert.equal(first.champion.id,'market-baseline');
  const challenger={...baseline,id:'candidate-one',status:'ready',training_cutoff:iso(now-86400000),training_count:200};
  const state={...first,latest:challenger};
  await writeCache(db,'betting:v1:state',state,iso(now));
  const trialState=await advanceBetting(db,now+1);
  assert.equal(trialState.trial.challenger.id,challenger.id);
  await writeCache(db,'betting:v1:state',{...trialState,latest:{...challenger,id:'newer'}},iso(now+2));
  assert.equal((await advanceBetting(db,now+3)).trial.challenger.id,'candidate-one');
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_trials').get().n,1);
});

test('public betting API is read-only and rejects write methods or unexpected query parameters',async t=>{
  const db=memory(t),today=new Intl.DateTimeFormat('en-CA',{timeZone:'America/New_York',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
  const result=await worker.fetch(new Request('https://example.com/api/betting?date='+today),{DB:db});
  assert.equal(result.status,200);assert.equal((await result.json()).learning.phase,'collecting');
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_models').get().n,0);
  assert.equal((await worker.fetch(new Request('https://example.com/api/betting',{method:'POST'}),{DB:db})).status,405);
  assert.equal((await worker.fetch(new Request('https://example.com/api/betting?stake=100'),{DB:db})).status,400);
});

test('new season resets active models and support while preserving previous decisions and accounting',async t=>{
  const db=memory(t);await inputs(db);
  await captureBetting(db,bundle,date,{champion:baseline},now);
  const state=await advanceBetting(db,now);
  await writeCache(db,'betting:v1:state',{...state,champion:{...baseline,id:'old-active',status:'ready'},latest:{...baseline,id:'old-latest',status:'ready'}},iso(now));
  const rolled=await advanceBetting(db,Date.parse('2027-07-01T12:00:00Z'));
  assert.equal(rolled.champion.id,'market-baseline');assert.equal(rolled.latest,null);assert.equal(rolled.trial,null);
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_decisions').get().n,1);
  assert.equal((await readBetting(db,'2027-07-01','2027-07-01',Date.parse('2027-07-01T12:00:00Z'))).learning.training_games,0);
});

test('failed refresh releases lease and preserves the last saved state',async t=>{
  const db=memory(t);await inputs(db);
  await refreshBetting(db,bundle,date,now);
  const before=(await readCache(db,'betting:v1:state')).data;
  const original=db.batch;db.batch=async()=>{throw new Error('simulated write outage');};
  assert.deepEqual((await refreshBetting(db,bundle,date,now+60000)).warnings,['training']);
  assert.deepEqual((await readCache(db,'betting:v1:state')).data,before);
  assert.equal(db.raw.prepare('SELECT count(*) n FROM refresh_locks WHERE key=?').get('betting:v1').n,0);
  db.batch=original;
});
