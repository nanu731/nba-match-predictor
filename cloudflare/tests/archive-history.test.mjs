import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import bundle from '../model.json' with {type:'json'};
import worker from '../src/worker.mjs';
import {readArchive,refreshArchiveReplays} from '../src/archive.mjs';
import {readCache,writeCache,saveResults} from '../src/store.mjs';

function memory(t) {
  const raw=new DatabaseSync(':memory:');
  raw.exec(readFileSync(new URL('../migrations/0001_initial.sql',import.meta.url),'utf8'));
  t.after(()=>raw.close());
  const db={prepare(sql) {
    const statement=raw.prepare(sql);
    const bound=values=>({bind:(...next)=>bound(next),
      first:async()=>statement.get(...values)??null,
      all:async()=>({results:statement.all(...values)}),
      run:async()=>({meta:{changes:Number(statement.run(...values).changes)}})});
    return bound([]);
  }};
  return {db,raw};
}
// Synthetic outcomes exercise chronology; they are never exported as real evidence.
const result=(id,date,extra={})=>({game_id:id,game_date:date,season:2026,tipoff_utc:`${date}T23:00:00Z`,
  home_id:'1',away_id:'2',home_team:'Home',away_team:'Away',home_abbreviation:'H',away_abbreviation:'A',
  home_score:110,away_score:100,completed:true,status:'STATUS_FINAL',season_type:2,cup_final:false,neutral_site:false,...extra});
const history=Array.from({length:7},(_,i)=>result(`history-${i}`,new Date(Date.parse('2026-10-20T12:00:00Z')+i*2*86400000).toISOString().slice(0,10)));
const now=Date.parse('2026-11-07T15:00:00Z');
const times={standings:'2026-11-07T14:55:00Z',results:'2026-11-07T14:54:00Z'};
const key='archive-team-replays:v1';

test('opening-night fixed replay batches dates, retains score warmup, and ignores later outcomes',async t=>{
  const {db}=memory(t);
  const games=[...history,result('same-date','2026-10-30',{home_id:'3',away_id:'4'}),result('future','2026-11-06')];
  await refreshArchiveReplays(db,bundle,games,times,now);
  const cached=await readCache(db,key),rows=cached.data.games;
  assert.equal(rows.length,8);
  assert.ok(rows[0].win,'frozen earlier-season history supports the opening win estimate');
  assert.equal(rows[0].score,null);
  assert.match(rows[0].unavailable.score,/five completed games earlier in the current season/);
  const firstScore=rows.find(row=>row.score);
  assert.equal(firstScore.game_id,'history-5');
  assert.equal(firstScore.score.kind,'replay');
  assert.equal(firstScore.score.issued,undefined,'a replay is never represented as a pregame issuance');
  assert.equal(firstScore.score.source.prior_results_through,'2026-10-28');
  const changed=games.map(game=>game.game_date>='2026-10-30'?{...game,home_score:70,away_score:160}:game);
  await refreshArchiveReplays(db,bundle,changed,times,now+1000);
  const replayed=(await readCache(db,key)).data;
  for(const row of rows.filter(row=>row.tipoff<='2026-10-30T23:00:00Z')) {
    const actual=replayed.games.find(game=>game.game_id===row.game_id);
    assert.equal(actual.win?.probability,row.win?.probability,'same-date and future results cannot alter the win estimate');
    assert.equal(actual.score?.home,row.score?.home,'same-date and future results cannot alter score estimates');
  }
  await refreshArchiveReplays(db,bundle,[...changed.filter(game=>game.game_date<'2026-11-06'),result('different-future','2026-11-07')],times,now+2000);
  assert.equal((await readCache(db,key)).retrieved_at,new Date(now+1000).toISOString(),'current results do not recompute unchanged history');
});

test('Archive merges saved, recovered, then replay targets without changing forecast rows',async t=>{
  const {db,raw}=memory(t);
  await saveResults(db,history);
  await refreshArchiveReplays(db,bundle,history,times,now);
  const game=history[5],issued='2026-10-30T15:00:00Z';
  raw.prepare('INSERT INTO forecasts VALUES(?,?,?,?,?,?,?,?,?,?)').run('saved-model',game.game_id,'win','early',issued,
    game.tipoff_utc,game.home_id,game.away_id,JSON.stringify({probability:.61}),JSON.stringify({coverage_verified:true}));
  const forecasts=raw.prepare('SELECT * FROM forecasts').all();
  const recovered={model_ids:{win:bundle.win.model_id,score:bundle.score.model_id},games:[{
    game_id:game.game_id,tipoff:game.tipoff_utc,home_id:game.home_id,away_id:game.away_id,
    win:{probability:.8,issued},score:{home:109,away:103,total:212,margin:6,issued},source:{ledger:'synthetic-test'}}]};
  await writeCache(db,'archive-team-recovered:v1',recovered);
  let archive=await readArchive(db,'2026-10','2026-11-07',bundle);
  let matched=archive.games.find(row=>row.game_id===game.game_id);
  assert.equal(matched.win.probability,.61);assert.equal(matched.win.issued,issued);assert.equal(matched.win.kind,'saved');assert.equal(matched.win.horizon,'early');
  assert.equal(matched.score.home,recovered.games[0].score.home);assert.equal(matched.score.issued,issued);assert.equal(matched.score.kind,'recovered');
  assert.equal(matched.team_recovered,true);
  assert.match(archive.games[0].darko.unavailable,/No saved pregame DARKO inputs/);
  assert.equal(archive.games[0].score,null);
  assert.equal(archive.games[0].win.kind,'replay');
  assert.deepEqual(raw.prepare('SELECT * FROM forecasts').all(),forecasts);

  recovered.games[0].home_id='3';
  await writeCache(db,'archive-team-recovered:v1',recovered);
  matched=(await readArchive(db,'2026-10','2026-11-07',bundle)).games.find(row=>row.game_id===game.game_id);
  assert.equal(matched.score.kind,'replay','identity mismatch rejects recovered actuals');
  const cached=(await readCache(db,key)).data;
  cached.games.find(row=>row.game_id===game.game_id).tipoff='2026-10-30T22:00:00Z';
  await writeCache(db,key,cached);
  matched=(await readArchive(db,'2026-10','2026-11-07',bundle)).games.find(row=>row.game_id===game.game_id);
  assert.equal(matched.score,null,'tipoff mismatch rejects replay');
  cached.model_ids.score='other-model';
  await writeCache(db,key,cached);
  archive=await readArchive(db,'2026-10','2026-11-07',bundle);
  assert.equal(archive.games[0].win,null,'different fixed models cannot supply a replay');
  assert.deepEqual(raw.prepare('SELECT * FROM forecasts').all(),forecasts);
});

test('public Archive includes opening night and excludes Cup finals and postseason without deleting results',async t=>{
  const {db,raw}=memory(t);
  await saveResults(db,[{...history[0],period:5},result('cup','2026-10-21',{cup_final:true}),result('playoff','2026-10-22',{season_type:3})]);
  const response=await worker.fetch(new Request('https://example.test/api/archive?month=2026-10'),{DB:db});
  assert.equal(response.status,200);
  const archive=await response.json();
  assert.equal(archive.start,'2026-10-20');
  assert.equal(archive.regular_season_end,'2027-04-11');
  assert.deepEqual(archive.games.map(game=>game.game_id),[history[0].game_id]);
  assert.equal(archive.games[0].overtime,true,'Archive carries verified overtime without changing the final-score shape');
  assert.equal(raw.prepare('SELECT COUNT(*) AS n FROM results').get().n,3);
  const comparison=await worker.fetch(new Request('https://example.test/api/vegas?month=2026-10'),{DB:db});
  assert.equal(comparison.status,400,'comparison eligibility still starts on November 6');
});

test('an actual dated pregame DARKO snapshot can recover an earlier estimate, while later snapshots cannot',async t=>{
  const {db}=memory(t),game=history[0],at='2026-10-20T15:00:00Z';
  await saveResults(db,[game]);
  const snapshot={source:'DARKO',date:game.game_date,model_id:'darko_rotation_preview_v1',ratings_as_of:at,rotation_as_of:at,
    games:[{game_id:game.game_id,home_id:game.home_id,away_id:game.away_id,possessions:100,
      ratings:{home:{offense:2,defense:1},away:{offense:0,defense:0}}}]};
  await writeCache(db,'darko:2026-10-20',snapshot,at);
  const recovered=(await readArchive(db,'2026-10','2026-11-07',bundle)).games[0];
  assert.equal(recovered.darko.reconstructed,true);assert.ok(recovered.darko.win);assert.equal(recovered.darko.unavailable,undefined);
  await writeCache(db,'darko:2026-10-20',snapshot,'2026-10-21T01:00:00Z');
  const unavailable=(await readArchive(db,'2026-10','2026-11-07',bundle)).games[0];
  assert.equal(unavailable.darko.win,null);assert.match(unavailable.darko.unavailable,/No saved pregame DARKO inputs/);
});
