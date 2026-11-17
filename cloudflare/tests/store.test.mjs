import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync, mkdtempSync, rmSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {readCache, writeCache, failCache, refreshCache, isFresh, saveResults, allResults, recordForecasts} from '../src/store.mjs';
import {initialState} from '../src/model.mjs';
import {archiveMonth,readArchive,saveOutsideModelFinals} from '../src/archive.mjs';
import {nyDate, parseSchedule} from '../src/feeds.mjs';
import {addDays, seasonFor, rebuildStates, refreshJob, saveScheduledPredictions} from '../src/service.mjs';
import {darkoPrediction} from '../src/lineup.mjs';
import {publishDarkoRefresh} from '../src/darko-refresh.mjs';

const schema = readFileSync(new URL('../migrations/0001_initial.sql', import.meta.url), 'utf8');
// Exercise the production SQL against SQLite, rather than mirroring storage in a Map.
function open(file = ':memory:') {
  const raw = new DatabaseSync(file);
  raw.exec(schema);
  let closed = false;
  const db = {prepare(sql) {
    const statement = raw.prepare(sql);
    const bound = values => ({
      bind: (...next) => bound(next),
      first: async () => { const row = statement.get(...values); return row ? {...row} : null; },
      all: async () => ({results: statement.all(...values).map(row => ({...row}))}),
      run: async () => {const result = statement.run(...values); return {meta:{changes:Number(result.changes), last_row_id:Number(result.lastInsertRowid)}};}
    });
    return bound([]);
  }};
  return {db,raw,close() {if (!closed) {raw.close(); closed = true;}}};
}
function memory(t) {const value = open(); t.after(() => value.close()); return value;}
const bundle = {identities:{'data/model.rds':'fixture-win-hash','data/score_model.rds':'fixture-score-hash'},win:{model_id:'fixture-win'},score:{model_id:'fixture-score'}};
function game(id, tipoff = Date.now() + 3 * 3600000) {
  return {game_id:id,game_date:new Date(tipoff).toISOString().slice(0,10),tipoff_utc:new Date(tipoff).toISOString(),home_id:'1',away_id:'2',status:'STATUS_SCHEDULED',completed:false,season_type:2,cup_final:false};
}
function estimate(probability = .6, scoreAvailable = true) {
  return {available:true,probability,features:{rating_diff:.2},score:{available:scoreAvailable,home_points:112.25,away_points:109.75,total:222,margin:2.5,reason:scoreAvailable?null:'insufficient_history'}};
}
const source = {retrieved_at:new Date().toISOString(),coverage_verified:true};
const rows = (raw,table) => raw.prepare(`SELECT * FROM ${table}`).all().map(row => ({...row}));

test('failed cache refresh preserves last good payload/date and rate-limits failed attempts', async t => {
  const {db,raw} = memory(t), now = Date.now(), old = new Date(now - 120000).toISOString();
  await writeCache(db,'injuries',[{reported_status:'Out'}],old);
  let calls = 0;
  const load = async () => {calls++; throw new Error('Synthetic upstream outage');};
  const failed = await refreshCache(db,'injuries',60,load,{now});
  assert.equal(calls,1); assert.deepEqual(failed.data,[{reported_status:'Out'}]);
  assert.equal(failed.retrieved_at,old); assert.equal(failed.attempted_at,new Date(now).toISOString());
  assert.match(failed.error,/upstream outage/u); assert.equal(isFresh(failed,60,now),false);
  const blocked = await refreshCache(db,'injuries',60,load,{now:now + 1000});
  assert.equal(calls,1); assert.deepEqual(blocked,failed);
  assert.equal(rows(raw,'refresh_locks').length,0);
  const recovered = await refreshCache(db,'injuries',60,async()=>[{reported_status:'Questionable'}],{now:now+61000});
  assert.deepEqual(recovered.data,[{reported_status:'Questionable'}]); assert.equal(recovered.error,null);
  assert.equal(isFresh(recovered,60,now+61000),true); assert.equal(isFresh(recovered,60,now),false);
});

test('a refresh lease prevents overlapping loads and is released after success', async t => {
  const {db,raw} = memory(t), now = Date.now();
  let begin, finish, loads = 0;
  const entered = new Promise(resolve => {begin=resolve;});
  const gate = new Promise(resolve => {finish=resolve;});
  const first = refreshCache(db,'slow',60,async()=>{loads++; begin(); await gate; return ['first'];},{now});
  await entered;
  const second = await refreshCache(db,'slow',60,async()=>{loads++; return ['second'];},{now});
  assert.equal(second,null); assert.equal(loads,1); assert.equal(rows(raw,'refresh_locks').length,1);
  finish(); assert.deepEqual((await first).data,['first']);
  assert.equal(rows(raw,'refresh_locks').length,0);
  raw.prepare('INSERT INTO refresh_locks VALUES(?,?)').run('expired',now-1);
  assert.deepEqual((await refreshCache(db,'expired',60,async()=>['recovered'],{now})).data,['recovered']);
});

test('malformed stored JSON is unavailable and cache errors keep the successful retrieval date', async t => {
  const {db,raw} = memory(t), stamp = new Date().toISOString();
  assert.equal(await readCache(db,'missing'),null);
  raw.prepare('INSERT INTO cache VALUES(?,?,?,?,?)').run('broken','{',stamp,stamp,null);
  const broken = await readCache(db,'broken');
  assert.equal(broken.data,null); assert.match(broken.error,/could not be read/u); assert.equal(isFresh(broken,900),false);
  await failCache(db,'broken',new Error('fixture failure'));
  assert.equal((await readCache(db,'broken')).retrieved_at,stamp);
});

test('bulk result storage crosses statement chunks, upserts corrections and returns date/ID order', async t => {
  const {db} = memory(t);
  const games = Array.from({length:47},(_,i)=>({game_id:`result-${String(i).padStart(2,'0')}`,game_date:i%2?'2026-11-02':'2026-11-01',season:2026,home_score:100+i,away_score:90}));
  await saveResults(db,games);
  const correction = {...games[0],home_score:151};
  await saveResults(db,[correction]);
  const actual = await allResults(db);
  assert.equal(actual.length,47); assert.equal(actual.find(row=>row.game_id===correction.game_id).home_score,151);
  assert.deepEqual(actual.map(row=>`${row.game_date}:${row.game_id}`),actual.map(row=>`${row.game_date}:${row.game_id}`).sort());
});

test('the entire eligible slate enrolls before inference, including independent withheld targets', async t => {
  const {db,raw} = memory(t), now = Date.now(), games = [game('withheld',now+3*3600000),game('score-only',now+4*3600000)];
  const seen = [];
  await recordForecasts(db,bundle,games,current=>{
    seen.push(rows(raw,'observed_games').map(row=>row.game_id).sort());
    if(current.game_id==='withheld') return {available:false,reason:'missing_history',score:{available:false,reason:'insufficient_history'}};
    return {...estimate(),available:false,reason:'win_unavailable'};
  },source,now);
  assert.deepEqual(seen,[['score-only','withheld'],['score-only','withheld']]);
  const observations = rows(raw,'forecast_observations'); assert.equal(observations.length,4);
  assert.equal(observations.find(row=>row.game_id==='withheld'&&row.target==='win').reason,'missing_history');
  const issued = rows(raw,'forecasts'); assert.equal(issued.length,1); assert.equal(issued[0].target,'score');
  assert.equal(JSON.parse(issued[0].forecast).home_points,112.25);
  assert.equal(JSON.parse(issued[0].source).model_id,bundle.score.model_id);
  assert.equal(rows(raw,'deployments').length,1);
});

test('first issuance is immutable per target/horizon and win recovery cannot replace an earlier score', async t => {
  const {db,raw} = memory(t), now = Date.now(), upcoming = game('immutable',now+3*3600000);
  await recordForecasts(db,bundle,[upcoming],()=>({...estimate(),available:false,reason:'win_unavailable'}),source,now);
  const originalScore = rows(raw,'forecasts')[0];
  await recordForecasts(db,bundle,[upcoming],()=>({...estimate(.7),score:{...estimate().score,home_points:120}}),source,now+1000);
  let forecasts = rows(raw,'forecasts'); assert.equal(forecasts.length,2);
  assert.deepEqual(forecasts.find(row=>row.target==='score'),originalScore);
  const originalWin = forecasts.find(row=>row.target==='win');
  await recordForecasts(db,bundle,[upcoming],()=>estimate(.9),source,now+2000);
  forecasts = rows(raw,'forecasts'); assert.deepEqual(forecasts.find(row=>row.target==='win'),originalWin);
  await recordForecasts(db,bundle,[upcoming],()=>estimate(.8),source,now+90*60000);
  forecasts = rows(raw,'forecasts'); assert.equal(forecasts.length,4);
  assert.equal(forecasts.filter(row=>row.horizon==='early').length,2);
  assert.equal(forecasts.filter(row=>row.horizon==='final120').length,2);
  assert.equal(JSON.parse(forecasts.find(row=>row.target==='win'&&row.horizon==='final120').forecast).probability,.8);
  assert.equal(rows(raw,'observed_games').length,1);
  // Source identity changes for the same fixture must not silently alter the enrolled teams.
  let changedIdentityCalls=0;
  await recordForecasts(db,bundle,[{...upcoming,home_id:'3'}],()=>{changedIdentityCalls++; return estimate();},source,now+3000);
  assert.equal(changedIdentityCalls,0);
});

test('post-tipoff and unsupported games never issue; crossing tipoff during inference is also blocked', async t => {
  const {db,raw} = memory(t), now=Date.now(); let calls=0;
  const past=game('past',now-1000), unsupported={...game('cup',now+3600000),cup_final:true};
  await recordForecasts(db,bundle,[past,unsupported],()=>{calls++; return estimate();},source,now);
  assert.equal(calls,0); assert.equal(rows(raw,'forecasts').length,0); assert.equal(rows(raw,'observed_games').length,0);
  const tipoff=Date.now()+40, crossing=game('crossing',tipoff);
  await recordForecasts(db,bundle,[crossing],()=>{
    while(Date.now()<=tipoff+5) { /* Move the real clock past tipoff; no fake SQL clock. */ }
    return estimate();
  },source,Date.now());
  assert.equal(rows(raw,'observed_games').length,1); assert.equal(rows(raw,'forecasts').length,0);
  assert.ok(rows(raw,'forecast_observations').every(row=>row.reason!=='issued'), 'Tipoff withholding must not be recorded as an issuance');
});

test('the SQL write-time tipoff guard survives a slow observation write', async t => {
  const {db,raw}=memory(t), tipoff=Date.now()+40, upcoming=game('write-time',tipoff);
  const prepare=db.prepare.bind(db);
  db.prepare=sql=>{
    const statement=prepare(sql);
    if(!sql.startsWith('INSERT INTO forecast_observations')) return statement;
    return {...statement,bind(...values) {
      const bound=statement.bind(...values);
      return {...bound,async run() {
        const result=await bound.run();
        while(Date.now()<=tipoff+5) { /* Simulate a database round trip crossing tipoff. */ }
        return result;
      }};
    }};
  };
  let inferenceTime;
  await recordForecasts(db,bundle,[upcoming],()=>{inferenceTime=Date.now(); return estimate();},source,Date.now());
  assert.ok(inferenceTime<tipoff); assert.equal(rows(raw,'forecast_observations').length,2);
  assert.equal(rows(raw,'forecasts').length,0);
  assert.ok(rows(raw,'forecast_observations').every(row=>row.reason!=='issued'), 'A SQL-rejected issuance must be recorded as withheld');
});

test('cold SQLite reopen preserves cache, enrollment, original forecasts and resolved game status', async () => {
  const directory=mkdtempSync(join(tmpdir(),'nba-cloudflare-store-')), path=join(directory,'fixture.sqlite');
  let opened=open(path);
  try {
    const now=Date.now(), upcoming=game('durable',now+3*3600000);
    await writeCache(opened.db,'schedule',[upcoming]);
    await recordForecasts(opened.db,bundle,[upcoming],()=>estimate(),source,now);
    const before=rows(opened.raw,'forecasts');
    opened.close(); opened=open(path);
    assert.deepEqual((await readCache(opened.db,'schedule')).data,[upcoming]);
    assert.deepEqual(rows(opened.raw,'forecasts'),before); assert.equal(rows(opened.raw,'observed_games').length,1);
    await recordForecasts(opened.db,bundle,[{...upcoming,status:'STATUS_FINAL',completed:true,home_score:112,away_score:110}],()=>{throw new Error('Final game must not invoke inference');},source,now+1000);
    assert.equal(rows(opened.raw,'observed_games')[0].status,'STATUS_FINAL');
    assert.equal(JSON.parse(rows(opened.raw,'observed_games')[0].result).home_score,112);
    assert.deepEqual(rows(opened.raw,'forecasts'),before);
  } finally {opened.close(); rmSync(directory,{recursive:true,force:true});}
});

// These service fixtures are synthetic and live only in the test database.
function finalEvent(id, date, home = '1', away = '2') {
  return {id,date:`${date}T20:00:00Z`,season:{year:seasonFor(date)+1,type:2},status:{type:{name:'STATUS_FINAL',completed:true}},competitions:[{neutralSite:false,notes:[],competitors:[{homeAway:'home',team:{id:home,displayName:`Fixture team ${home}`},score:'112'},{homeAway:'away',team:{id:away,displayName:`Fixture team ${away}`},score:'110'}]}]};
}
function standingsPayload(games, season) {
  const counts=Object.fromEntries(Array.from({length:30},(_,i)=>[String(i+1),{wins:0,losses:0}]));
  for(const result of games.filter(row=>row.season===season)) {counts[result.home_id].wins++;counts[result.away_id].losses++;}
  return {season:{year:season+1},children:[{standings:{entries:Object.entries(counts).map(([id,record])=>({team:{id,displayName:`Fixture team ${id}`},stats:[{name:'wins',value:record.wins},{name:'losses',value:record.losses}]}))}}]};
}
function integrationBundle(today) {
  return {...bundle,historyThrough:addDays(today,-2),initialState:initialState(Array.from({length:30},(_,i)=>String(i+1))),initialRecords:{}};
}
const jsonResponse=body=>({ok:true,status:200,json:async()=>body});

test('monthly results resolve a yesterday enrollment once; unchanged finals do not rewrite observed games', async t => {
  const {db,raw}=memory(t), now=Date.now(), today=nyDate(new Date(now).toISOString()), yesterday=addDays(today,-1), model=integrationBundle(today);
  const event=finalEvent('yesterday-final',yesterday), final=parseSchedule({events:[event]})[0];
  const upcoming={...final,status:'STATUS_SCHEDULED',completed:false,home_score:0,away_score:0};
  await recordForecasts(db,model,[upcoming],()=>({available:false,reason:'Synthetic history unavailable',score:{available:false,reason:'Synthetic history unavailable'}}),source,Date.parse(final.tipoff_utc)-3600000);
  raw.exec('CREATE TABLE observed_update_audit(game_id TEXT); CREATE TRIGGER audit_observed_update AFTER UPDATE ON observed_games BEGIN INSERT INTO observed_update_audit VALUES(NEW.game_id); END;');
  const fetcher=async url=>{
    const parsed=new URL(url);
    if(parsed.pathname.endsWith('/standings')) return jsonResponse(standingsPayload([final],seasonFor(today)));
    const month=parsed.searchParams.get('dates');
    return jsonResponse({events:month===yesterday.slice(0,7).replace('-','')?[event]:[]});
  };
  await rebuildStates(db,model,today,fetcher,now);
  const state=await readCache(db,'states'); assert.equal(state.error,null); assert.equal(state.data.date,today);
  const saved=rows(raw,'observed_games')[0]; assert.equal(saved.status,'STATUS_FINAL');
  assert.deepEqual(JSON.parse(saved.result),final); assert.equal(rows(raw,'observed_update_audit').length,1);
  await rebuildStates(db,model,today,fetcher,now+901000);
  assert.deepEqual(rows(raw,'observed_games')[0],saved); assert.equal(rows(raw,'observed_update_audit').length,1,'the unchanged final must not incur another observed-game write');
});

test('prior schedule reconciliation cannot overwrite a final or resolve a mismatched/stale report', async t => {
  const {db,raw}=memory(t), now=Date.now(), today=nyDate(new Date(now).toISOString()), yesterday=addDays(today,-1), model=integrationBundle(today);
  const finalSource=finalEvent('already-final',yesterday), pendingSource=finalEvent('still-pending',yesterday,'3','4');
  const final=parseSchedule({events:[finalSource]})[0], pending=parseSchedule({events:[pendingSource]})[0];
  const asScheduled=result=>({...result,status:'STATUS_SCHEDULED',completed:false,home_score:0,away_score:0});
  await recordForecasts(db,model,[asScheduled(final),asScheduled(pending)],()=>({available:false,reason:'Synthetic history unavailable',score:{available:false}}),source,Date.parse(final.tipoff_utc)-3600000);
  const historyFetcher=async url=>new URL(url).pathname.endsWith('/standings')?jsonResponse(standingsPayload([final],seasonFor(today))):jsonResponse({events:new URL(url).searchParams.get('dates')===yesterday.slice(0,7).replace('-','')?[finalSource]:[]});
  await rebuildStates(db,model,today,historyFetcher,now);
  const originalFinal=rows(raw,'observed_games').find(row=>row.game_id===final.game_id);
  let failPrior=false, priorCalls=0;
  const oldScheduled=structuredClone(finalSource); oldScheduled.status.type={name:'STATUS_SCHEDULED',completed:false};
  const mismatched=finalEvent(pending.game_id,yesterday,'5','4');
  const fetcher=async url=>{
    const requested=new URL(url).searchParams.get('dates');
    if(requested===yesterday.replaceAll('-','')) {
      priorCalls++; if(failPrior) throw new Error('Synthetic prior schedule outage');
      return jsonResponse({events:[oldScheduled,mismatched]});
    }
    return jsonResponse({events:[]});
  };
  await refreshJob(db,model,'schedule',{fetcher,now});
  assert.equal(priorCalls,1); assert.deepEqual(rows(raw,'observed_games').find(row=>row.game_id===final.game_id),originalFinal);
  let stillPending=rows(raw,'observed_games').find(row=>row.game_id===pending.game_id);
  assert.equal(stillPending.status,'STATUS_SCHEDULED'); assert.equal(stillPending.result,null);
  const cancellation={...pending,status:'STATUS_CANCELED',completed:false};
  await writeCache(db,`schedule:${yesterday}`,[asScheduled(final),cancellation],new Date(now-2000000).toISOString());
  failPrior=true;
  await refreshJob(db,model,'schedule',{fetcher,now:now+1000});
  assert.equal(priorCalls,2); assert.deepEqual(rows(raw,'observed_games').find(row=>row.game_id===final.game_id),originalFinal);
  stillPending=rows(raw,'observed_games').find(row=>row.game_id===pending.game_id);
  assert.equal(stillPending.status,'STATUS_SCHEDULED'); assert.equal(stillPending.result,null,'stale cancellation must not resolve an enrollment');
});

test('Archive joins ESPN finals to the latest eligible forecasts and includes games without a forecast', async t => {
  const {db,raw} = memory(t);
  const final = (id,date='2026-11-06') => parseSchedule({events:[finalEvent(id,date)]})[0];
  const matchup = final('archive-match');
  const scheduled = {...matchup,completed:false,status:'STATUS_SCHEDULED'};
  const canceled = {...final('archive-canceled'),completed:false,status:'STATUS_CANCELED'};
  const noForecast = final('archive-missed');
  const corrected = {...matchup,home_score:101,away_score:107};
  const outside = {...final('archive-cup'),cup_final:true};
  const rescheduled = {...scheduled,game_id:'archive-moved'};
  const past = final('archive-before','2026-11-05');
  await writeCache(db,'schedule:2026-11-06',[scheduled,canceled,rescheduled]);
  await saveResults(db,[past,corrected,noForecast,final(rescheduled.game_id,'2026-12-02')]);
  await saveOutsideModelFinals(db,'202611',[outside],'2026-11-07',Date.parse('2026-11-07T15:00:00Z'));
  const insert = raw.prepare('INSERT INTO forecasts VALUES(?,?,?,?,?,?,?,?,?,?)');
  const add = (id, target, horizon, issued, value, {verified=true,home='1'}={}) => {
    insert.run(id,matchup.game_id,target,horizon,issued,matchup.tipoff_utc,home,'2',JSON.stringify(value),JSON.stringify({coverage_verified:verified}));
  };
  add('model','win','early','2026-11-06T15:00:00Z',{probability:.7});
  add('model','win','final120','2026-11-06T19:00:00Z',{probability:.6});
  add('late','win','final120','2026-11-06T20:00:00Z',{probability:.9});
  add('unverified','win','final120','2026-11-06T19:30:00Z',{probability:.9},{verified:false});
  add('mismatched','win','final120','2026-11-06T19:45:00Z',{probability:.9},{home:'3'});
  add('model','score','early','2026-11-06T15:00:00Z',estimate().score);
  const before = rows(raw,'forecasts');
  const archive = await readArchive(db,'2026-11','2026-11-07');
  assert.deepEqual(archive.games.map(game=>game.game_id),['archive-before','archive-canceled','archive-cup','archive-match','archive-missed']);
  const paired = archive.games.find(game=>game.game_id===matchup.game_id);
  assert.deepEqual(paired.final,{home:101,away:107});
  assert.equal(paired.win.probability,.6);assert.equal(paired.win.issued,'2026-11-06T19:00:00Z');assert.equal(paired.win.horizon,'final120');
  assert.deepEqual([paired.score.home,paired.score.away,paired.score.total,paired.score.margin],[112.25,109.75,222,2.5]);
  assert.equal(paired.score.issued,'2026-11-06T15:00:00Z');assert.equal(paired.score.target,'score');
  assert.equal(archive.games.find(game=>game.game_id===canceled.game_id).final,null);
  assert.ok(archive.games.find(game=>game.game_id===outside.game_id).final);
  assert.equal(archive.games.find(game=>game.game_id===noForecast.game_id).win,null);
  assert.deepEqual(rows(raw,'forecasts'),before);
  assert.deepEqual((await readArchive(db,'2026-11','2026-11-05')).games.map(game=>game.game_id),['archive-before']);
  assert.deepEqual((await readArchive(db,'2026-11','2026-11-05',null,'2026-11-06')).games,[]);
});

test('Archive months start at opening night, stop at season end, and preserve comparison launch', () => {
  assert.equal(archiveMonth(null,'2026-11-05'),'2026-11');
  assert.equal(archiveMonth(null,'2027-01-01'),'2027-01');
  assert.equal(archiveMonth('2026-11','2027-01-01'),'2026-11');
  assert.equal(archiveMonth('2026-10','2027-01-01'),'2026-10');
  assert.equal(archiveMonth(null,'2027-07-01'),'2027-04');
  assert.equal(archiveMonth('2026-10','2027-01-01','2026-11-06'),null);
  for (const month of ['2026-09','2027-02','2026-13','2026-11-01','2026-1','']) {
    assert.equal(archiveMonth(month,'2027-01-01'),null);
  }
});

test('ESPN refresh archives out-of-model finals without using them to update ratings', async t => {
  const {db} = memory(t);
  const today = '2026-11-07', now = Date.parse('2026-11-07T15:00:00Z');
  const model = integrationBundle(today);
  const regular = finalEvent('regular-result','2026-11-06');
  const cup = finalEvent('cup-result','2026-11-06','3','4');
  cup.competitions[0].notes = [{headline:'NBA Cup Championship'}];
  const events = [regular,cup];
  const records = standingsPayload(parseSchedule({events:[regular]}),seasonFor(today));
  const fetcher = async url => jsonResponse(new URL(url).pathname.endsWith('/standings') ? records : {events});
  await rebuildStates(db,model,today,fetcher,now);
  assert.equal((await readCache(db,'states')).error,null);
  assert.deepEqual((await allResults(db)).map(game=>game.game_id),['regular-result']);
  const {games} = await readArchive(db,'2026-11',today);
  assert.deepEqual(games.map(game=>[game.game_id,game.final.home,game.final.away]),[
    ['cup-result',112,110],['regular-result',112,110]
  ]);
});

test('Team and DARKO forecasts keep separate immutable records and Archive estimates', async t => {
  const {db,raw}=memory(t), now=Date.now(), scheduled=game('dual-model');
  await recordForecasts(db,bundle,[scheduled],()=>estimate(.6),source,now);
  await recordForecasts(db,bundle,[scheduled],()=>({...estimate(.4),model_id:'darko_rotation_preview_v1'}),
    {...source,forecast_family:'darko'},now);
  await recordForecasts(db,bundle,[scheduled],()=>estimate(.9),{...source,forecast_family:'darko'},now+1000);
  assert.equal(rows(raw,'forecasts').length,4);
  const date=nyDate(scheduled.tipoff_utc);
  await saveResults(db,[{...scheduled,game_date:date,season:seasonFor(date),completed:true,status:'STATUS_FINAL',home_score:112,away_score:110}]);
  const archived=await readArchive(db,date.slice(0,7),date);
  assert.equal(archived.games[0].win.probability,.6);
  assert.equal(archived.games[0].darko.win.probability,.4);
});

test('earlier DARKO inputs reconstruct only when saved before tipoff and retain their label',async t=>{
  const {db}=memory(t), today='2026-11-07';
  const final=parseSchedule({events:[finalEvent('reconstructed','2026-11-06')]})[0];
  await saveResults(db,[final]);
  const data={source:'DARKO',date:'2026-11-06',ratings_as_of:'2026-11-04T00:00:00Z',
    rotation_as_of:'2026-11-06T14:00:00Z',games:[{game_id:final.game_id,home_id:'1',away_id:'2',possessions:100,
      ratings:{home:{offense:2,defense:1},away:{offense:0,defense:0}}}]};
  const model={score:{margin_coefficients:[3],difference_scale:[1]}};
  await writeCache(db,'darko:2026-11-06',data,final.tipoff_utc);
  assert.equal((await readArchive(db,'2026-11',today,model)).games[0].darko.win,null);
  await writeCache(db,'darko:2026-11-06',data,'2026-11-06T15:00:00Z');
  const darko=(await readArchive(db,'2026-11',today,model)).games[0].darko;
  assert.equal(darko.reconstructed,true);
  assert.equal(darko.inputs_saved,'2026-11-06T15:00:00Z');
  assert.ok(darko.win.probability>.5);
  assert.equal(darko.score.margin,6);
});


test('scheduled saves record DARKO independently when team history is unavailable',async t=>{
  const {db,raw}=memory(t),now=Date.now();
  const scheduled={...game('scheduled-darko'),neutral_site:false};
  const date=nyDate(scheduled.tipoff_utc),stamp=new Date(now).toISOString();
  scheduled.game_date=date;
  const model={...bundle,score:{...bundle.score,margin_coefficients:[3],difference_scale:[1]}};
  await writeCache(db,`schedule:${date}`,[scheduled],stamp);
  await writeCache(db,`darko:${date}`,{source:'DARKO',date,ratings_as_of:stamp,rotation_as_of:stamp,
    games:[{game_id:scheduled.game_id,home_id:'1',away_id:'2',possessions:100,
      ratings:{home:{offense:2,defense:1},away:{offense:0,defense:0}}}]},stamp);
  await saveScheduledPredictions(db,model,date,now);
  const saved=rows(raw,'forecasts');
  assert.equal(saved.length,2);
  assert.ok(saved.every(row=>row.model_id.startsWith('cloudflare-darko-v1:')));
  assert.deepEqual(saved.map(row=>row.target).sort(),['score','win']);
  const score=JSON.parse(saved.find(row=>row.target==='score').forecast);
  for(const side of ['home','away']) assert.ok(Math.abs(score.components[side].reduce((sum,row)=>sum+row.value,0)-score[`${side}_points`])<1e-6);
  assert.equal(JSON.parse(saved.find(row=>row.target==='win').source).drivers.length,2);
  assert.equal(score.projected_possessions,100);
});

test('automated DARKO publication validates source, preserves partial games and rejects concurrent or older updates',async t=>{
  const {db,raw}=memory(t),now=Date.now(),stamp=new Date(now).toISOString(),date=nyDate(stamp);
  const scheduled=[{...game('123'),game_date:date,neutral_site:false},{...game('124'),game_date:date,neutral_site:false}];
  await writeCache(db,`schedule:${date}`,scheduled,stamp);
  const players=Array.from({length:300},(_,i)=>({player_id:String(i+1),name:`Fixture ${i}`,team:'Fixture team',
    offense:0,defense:0,mpg:24,pace:100}));
  scheduled.forEach(row=>{row.home_team='Home fixture';row.away_team='Away fixture';});
  await writeCache(db,`schedule:${date}`,scheduled,stamp);
  players[299]={...players[299],team:'Home fixture',mpg:null};
  players[298]={...players[298],team:'Home fixture',mpg:0};
  const rotation=start=>players.slice(start,start+6).map(player=>({player_id:player.player_id,minutes:40,offense:0,defense:0}));
  const input={source:'DARKO',minute_policy:'dash-zero-v1',date,ratings_through:date,ratings_as_of:`${date}T00:00:00Z`,rotation_as_of:stamp,
    rating_snapshot:{source:'DARKO',ratings_through:date,acquired_at:stamp,sha256:'a'.repeat(64),players},
    games:scheduled.map(row=>({game_id:row.game_id,home_id:row.home_id,away_id:row.away_id,possessions:100,home:rotation(0),away:rotation(6)}))};
  assert.equal((await publishDarkoRefresh(db,input,now)).prepared,2);
  const initial=await readCache(db,`darko:${date}`);
  const assumptions=[{player_id:'300',name:'Fixture 299',team:'Home fixture',assumed_minutes:0}];
  assert.deepEqual(initial.data.games[0].source.minute_assumptions,assumptions);
  const model={...bundle,score:{...bundle.score,margin_coefficients:[3],difference_scale:[1]}};
  const infer=row=>darkoPrediction(model,row,initial,now);
  assert.deepEqual(infer(scheduled[0]).minute_assumptions,assumptions);
  await recordForecasts(db,model,scheduled,infer,{...source,forecast_family:'darko'},now);
  const archived=await readArchive(db,date.slice(0,7),date);
  assert.deepEqual(archived.games[0].darko.minute_assumptions,assumptions);
  const partial={...input,rotation_as_of:new Date(now+1000).toISOString(),games:input.games.slice(0,1)};
  const result=await publishDarkoRefresh(db,partial,now+1000);
  assert.equal(result.retained,1);
  const saved=await readCache(db,`darko:${date}`);
  assert.equal(saved.data.games[0].source.ratings_acquired_at,stamp);
  assert.equal(saved.data.games[1].source.rotation_as_of,stamp);
  await assert.rejects(publishDarkoRefresh(db,{...partial,rotation_as_of:new Date(now-1000).toISOString()},now+2000));
  const before=rows(raw,'cache');
  const conflicting={prepare(sql){
    if(sql.startsWith('WITH allowed')) raw.prepare("UPDATE cache SET retrieved_at='concurrent' WHERE key='darko-ratings'").run();
    return db.prepare(sql);
  }};
  await assert.rejects(publishDarkoRefresh(conflicting,partial,now+3000),/concurrent refresh/);
  assert.equal((await readCache(db,`darko:${date}`)).payload,saved.payload);
  assert.equal((await readCache(db,'darko-ratings')).retrieved_at,'concurrent');
  assert.ok(before.length>=initial.data.games.length);
  await assert.rejects(publishDarkoRefresh(db,{...partial,games:[],missing_minutes_game_ids:['123'],
    rotation_as_of:new Date(now-1000).toISOString()},now+3500),/Older rotations/);
  const archiveBefore=rows(raw,'forecasts');
  const withheld=await publishDarkoRefresh(db,{...partial,rotation_as_of:new Date(now+4000).toISOString(),
    missing_minutes_game_ids:['124']},now+4000);
  assert.equal(withheld.retained,0);
  assert.deepEqual((await readCache(db,`darko:${date}`)).data.games.map(row=>row.game_id),['123']);
  assert.deepEqual(rows(raw,'forecasts'),archiveBefore);
  const zero=await publishDarkoRefresh(db,{...partial,games:[],missing_minutes_game_ids:['123','124'],rotation_as_of:new Date(now+5000).toISOString()},now+5000);
  assert.equal(zero.prepared,0);
  assert.equal((await readCache(db,`darko:${date}`)).data.games.length,0);
  await assert.rejects(publishDarkoRefresh(db,partial,now+6000),/Older rotations/);
});

test('health distinguishes missing schedule, idle slate and database outage without leaking internals',async t=>{
  const {default:worker}=await import('../src/worker.mjs');
  const {db}=memory(t),date=nyDate(new Date().toISOString());
  const request=()=>new Request('https://predictor.test/api/health');
  let result=await (await worker.fetch(request(),{DB:db})).json();
  assert.equal(result.status,'unavailable');assert.equal(result.schedule.fresh,false);
  await writeCache(db,`schedule:${date}`,[]);
  result=await (await worker.fetch(request(),{DB:db})).json();
  assert.equal(result.status,'idle');assert.equal(result.darko.available_games,0);
  const failed=await worker.fetch(request(),{DB:{prepare(){throw new Error('private database detail');}}});
  assert.equal(failed.status,503);assert.doesNotMatch(await failed.text(),/private database detail/);
});
