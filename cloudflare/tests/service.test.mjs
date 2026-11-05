import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import test from 'node:test';
import {predictMatchup} from '../src/model.mjs';
import {addDays,blockReason,deriveStates,inferGame,modelKey,readState,seasonFor,validateComparison,validateCoverage} from '../src/service.mjs';

const bundle = JSON.parse(await readFile(new URL('../model.json', import.meta.url)));
const fixtures = JSON.parse(await readFile(new URL('./model-fixtures.json', import.meta.url)));
const today = '2026-11-05';
const now = Date.parse(`${today}T16:00:00Z`);
// These deliberately invented results stay in memory and are never written to D1.
const prior = fixtures.replays.find(row => row.name === 'synthetic-date-batches').games.map(game =>
  ({...game, season:seasonFor(game.game_date), cup_final:false, status:'STATUS_FINAL'}));
const finalsToday = [
  {...prior[0],game_id:'synthetic-today-1',game_date:today,home_id:'1',away_id:'2',home_score:145,away_score:98},
  {...prior[0],game_id:'synthetic-today-2',game_date:today,home_id:'1',away_id:'3',home_score:88,away_score:140}
];
const standingsFor = (games,season=2026) => {
  const rows = Array.from({length:30},(_,i)=>({team_id:String(i+1),wins:0,losses:0,games_played:0}));
  for (const game of games.filter(row=>row.season===season)) {
    const home=rows[Number(game.home_id)-1],away=rows[Number(game.away_id)-1];
    if(game.home_score>game.away_score) {home.wins++;away.losses++;} else {away.wins++;home.losses++;}
    home.games_played++;away.games_played++;
  }
  return rows;
};
const games = [...prior,...finalsToday];
const states = deriveStates(bundle,games,today,standingsFor(games));
const scheduled = {game_id:'synthetic-upcoming',game_date:today,tipoff_utc:`${today}T23:00:00Z`,
  home_id:'1',away_id:'2',status:'STATUS_SCHEDULED',completed:false,neutral_site:false,cup_final:false,season_type:2};

test('deriveStates batches whole dates, excludes every same-day final from Today, and retains them for future comparisons',()=>{
  const withoutToday = deriveStates(bundle,prior,today,standingsFor(prior));
  assert.deepEqual(states.today,withoutToday.today,'known finals today must never change a Today prediction');
  assert.equal(states.today.last_date,prior.at(-1).game_date);
  assert.equal(states.future.last_date,today);
  assert.equal(states.future.teams['1'].current_n,states.today.teams['1'].current_n+2);
  assert.equal(states.future.teams['2'].current_n,states.today.teams['2'].current_n+1);
  assert.equal(states.future.teams['3'].current_n,states.today.teams['3'].current_n+1);
  assert.equal(states.date,today);assert.equal(states.model_key,modelKey(bundle));
  const sameDay = inferGame(bundle,states,scheduled,{now});
  assert.equal(sameDay.available,true);assert.equal(sameDay.score.available,true);
  assert.equal(sameDay.probability,predictMatchup(bundle,withoutToday.today,'1','2',today,false).probability);
  const future = predictMatchup(bundle,states.future,'1','2',addDays(today,1),false);
  const excludingKnown = predictMatchup(bundle,withoutToday.future,'1','2',addDays(today,1),false);
  assert.equal(future.available,true);assert.equal(future.features.home_games_prior,sameDay.features.home_games_prior+2);
  assert.notEqual(future.probability,excludingKnown.probability,'tomorrow may use known completed games from today');
  assert.deepEqual(deriveStates(bundle,[...games].reverse(),today,standingsFor(games)),states,'provider row order does not change chronological state');
});

test('standings reconcile exact wins and losses, including every zero-game team and an empty new season',()=>{
  const valid=standingsFor(games);
  assert.doesNotThrow(()=>validateCoverage(games,valid,2026));
  const sameGamesWrongOutcome=structuredClone(valid);
  sameGamesWrongOutcome[0].wins--;sameGamesWrongOutcome[0].losses++;
  assert.throws(()=>validateCoverage(games,sameGamesWrongOutcome,2026),/do not yet match/);
  for (const mutate of [rows=>rows.pop(),rows=>{rows[29].team_id='1';},rows=>{rows[29].team_id='31';},rows=>{rows[29].games_played=1;},rows=>{rows[29].wins=rows[29].games_played=1;},rows=>{rows[0].wins=.5;},rows=>{rows[0].losses=-1;}]) {
    const rows=structuredClone(valid);mutate(rows);assert.throws(()=>validateCoverage(games,rows,2026));
  }
  const zeros=standingsFor([]);
  assert.doesNotThrow(()=>validateCoverage([],zeros,2026));
  const empty=deriveStates(bundle,[],'2026-10-01',zeros);
  const first= predictMatchup(bundle,empty.today,'1','2','2026-10-01',false);
  assert.equal(first.features.home_current_n,0);assert.equal(first.features.away_current_n,0);
  assert.equal(first.score.available,false,'old-season counts cannot qualify an opening-day score');
  const staleSeason=standingsFor(prior);assert.throws(()=>validateCoverage([],staleSeason,2026),/do not yet match/);
  const seedRecords=Object.entries(bundle.initialRecords).map(([team_id,record])=>({team_id,...record,games_played:record.wins+record.losses}));
  assert.doesNotThrow(()=>deriveStates(bundle,[],addDays(bundle.historyThrough,1),seedRecords),'frozen seed games count when the requested season matches the seed season');
});

test('future results and duplicate result identities prevent state publication',()=>{
  assert.throws(()=>deriveStates(bundle,[...games,games[0]],today,standingsFor(games)),/chronology/);
  const future={...finalsToday[0],game_id:'synthetic-future',game_date:addDays(today,1)};
  assert.throws(()=>deriveStates(bundle,[...games,future],today,standingsFor([...games,future])),/chronology/);
});

test('readState rejects stale, failed, future-dated, wrong-date and wrong-model caches',async()=>{
  const sourceTimes={standings:new Date(now).toISOString(),results:new Date(now).toISOString()};
  const stored = data => ({key:'states',payload:JSON.stringify({source_times:sourceTimes,...data}),retrieved_at:new Date(now).toISOString(),attempted_at:new Date(now).toISOString(),error:null});
  // Exercise real readCache/isFresh through the D1 read interface, without a database write.
  const db = row => ({prepare(sql){assert.match(sql,/SELECT \* FROM cache/);return {bind(key){assert.equal(key,'states');return {first:async()=>row};}};}});
  const good=stored(states);
  assert.equal((await readState(db(good),bundle,today,now)).ready,true);
  const candidates=[null,{...good,error:'Refresh failed'},{...good,payload:'{malformed'},
    {...good,retrieved_at:new Date(now-1200001).toISOString()},
    {...good,retrieved_at:new Date(now+1).toISOString()},
    stored({...states,date:addDays(today,-1)}),stored({...states,model_key:'different-model'}),
    stored({...states,source_times:null}),
    stored({...states,source_times:{...sourceTimes,results:new Date(now-1200001).toISOString()}}),
    stored({...states,source_times:{...sourceTimes,standings:new Date(now-1200001).toISOString()}}),
    stored({...states,source_times:{...sourceTimes,results:new Date(now+1).toISOString()}}),
    stored({...states,source_times:{...sourceTimes,standings:'unknown'}})];
  for(const row of candidates) {
    const result=await readState(db(row),bundle,today,now);
    assert.equal(result.ready,false);assert.ok(result.reason.length);
  }
  assert.equal((await readState(db({...good,retrieved_at:new Date(now-1200000).toISOString()}),bundle,today,now)).ready,true,'inclusive freshness boundary');
  const boundary=stored({...states,source_times:{standings:new Date(now-1200000).toISOString(),results:new Date(now-1200000).toISOString()}});
  assert.equal((await readState(db(boundary),bundle,today,now)).ready,true,'underlying-source freshness boundary is also inclusive');
});

test('pregame gates withhold both targets on stale history, at tipoff, unknown venue, Cup and unsupported statuses',()=>{
  assert.equal(blockReason(scheduled,now),null);
  assert.equal(inferGame(bundle,states,scheduled,{now,ready:true}).available,true);
  const unavailable=inferGame(bundle,states,scheduled,{now,ready:false,reason:'Results could not be verified.'});
  assert.equal(unavailable.available,false);assert.equal(unavailable.score.available,false);assert.match(unavailable.reason,/verified/);
  const changes=[{tipoff_utc:new Date(now).toISOString()},{tipoff_utc:'unknown'},{neutral_site:null},{cup_final:true},{cup_final:null},{season_type:3},{completed:true},
    ...['STATUS_FINAL','STATUS_IN_PROGRESS','STATUS_POSTPONED','STATUS_CANCELED','UNKNOWN'].map(status=>({status}))];
  for(const change of changes) {
    const game={...scheduled,...change};assert.ok(blockReason(game,now));
    const result=inferGame(bundle,null,game,{now,ready:true});
    assert.equal(result.available,false);assert.equal(result.score.available,false,'blocked game must not reach model inference');
  }
  const neutral=inferGame(bundle,states,{...scheduled,neutral_site:true},{now});
  assert.equal(neutral.available,true);assert.equal(neutral.features.home,0);
});

test('hypothetical comparison enforces distinct known teams and inclusive seven-day calendar bounds',()=>{
  for(const date of [today,addDays(today,7)]) assert.doesNotThrow(()=>validateComparison('1','30',date,today));
  for(const [home,away,date] of [['1','1',today],['0','2',today],['31','2',today],[null,'2',today],['1','2',addDays(today,-1)],['1','2',addDays(today,8)],['1','2','2026-02-30'],['1','2','2026-11-05T00:00:00Z']])
    assert.throws(()=>validateComparison(home,away,date,today),/Choose /);
  assert.equal(addDays('2026-12-28',7),'2027-01-04');
  assert.doesNotThrow(()=>validateComparison('1','2','2027-01-04','2026-12-28'));
  assert.throws(()=>validateComparison('1','2','2027-01-05','2026-12-28'));
});
