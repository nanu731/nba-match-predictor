import test from 'node:test';
import assert from 'node:assert/strict';
import {eligibleForecast,uniqueGames,summarize,matchedRecap,recapHTML} from '../public/evaluation.mjs';

function game(id='a',p=.7) {
  const identity={model_id:'model-v1',kind:'saved',issued:'2026-11-16T16:00:00Z',tipoff:'2026-11-16T23:00:00Z',home_id:'1',away_id:'2'};
  const win={...identity,target:'win',probability:p};
  const score={...identity,target:'score',home:110,away:100,total:210,margin:10};
  return {game_id:id,date:'2026-11-16',home:'Home',away:'Away',home_id:'1',away_id:'2',tipoff:identity.tipoff,status:'STATUS_FINAL',
    final:{home:112,away:105},win,score,darko:{win:{...win},score:{...score}}};
}
test('recap distinguishes target coverage, 50–50, pending and separate historical evidence',()=>{
  const a=game(),b=game('b',.5),c=game('c'),d=game('d'),e=game('e');
  b.darko.score=null;c.final=null;c.status='STATUS_SCHEDULED';d.darko.win.kind='reconstructed';e.darko.win.kind='replay';
  const summary=summarize([a,b,c,d,e]);
  assert.deepEqual(summary.win,{graded:2,decisive:1,even:1,correct:1});
  assert.equal(summary.coverage.pending_win,1);assert.equal(summary.coverage.pending_score,1);
  assert.equal(summary.coverage.reconstructed_win,1);assert.equal(summary.coverage.replay_win,1);
  assert.equal(summary.score.graded,3);assert.equal(summary.score.margin_mae,3);assert.equal(summary.score.total_mae,7);
  assert.equal(summary.score.margin_bias,-3);assert.equal(summary.score.total_bias,7);
});
test('eligibility rejects incorrect identity, late issuance, missing metadata and inconsistent scores',()=>{
  for(const patch of [{home_id:'2'},{tipoff:'2026-11-17T23:00:00Z'},{issued:'2026-11-16T23:00:00Z'},
    {issued:null},{kind:'reconstructed'},{target:'score'},{probability:1.01},{model_id:''}]) {
    const row=game();Object.assign(row.darko.win,patch);assert.equal(eligibleForecast(row,'darko','win'),null);
  }
  const row=game();row.darko.score.total=211;assert.equal(eligibleForecast(row,'darko','score'),null);
  row.darko.win.kind='recovered';assert.ok(eligibleForecast(row,'darko','win'));
});
test('duplicate identities and invalid final scores cannot inflate grading',()=>{
  const a=game(),b=game('b');b.final.away=b.final.home;
  assert.deepEqual(uniqueGames([a,a,b]),[b]);
  const summary=summarize([a,a,b]);assert.equal(summary.win.graded,0);assert.equal(summary.coverage.excluded_duplicate_ids,1);
});
test('common-game cohorts are target-specific and corrected finals change grades, not forecasts',()=>{
  const a=game(),b=game('b');b.darko.score=null;b.win=null;
  const matched=matchedRecap([a,b]);assert.equal(matched.win_games,1);assert.equal(matched.score_games,1);
  assert.equal(matched.darko.win.correct,1);
  a.final={home:99,away:105};assert.equal(summarize([a]).win.correct,0);assert.equal(a.darko.win.probability,.7);
});
test('recap renders escaped matchup links, filter scope, sample sizes and genuine empty state',()=>{
  const escape=value=>String(value).replaceAll('<','&lt;').replaceAll('>','&gt;');
  const a=game();a.home='<script>';a.overtime=true;
  const html=recapHTML([a],escape,a.date);
  assert.match(html,/matching your current filters/);assert.match(html,/1 graded win forecasts/);
  assert.match(html,/#archive\?date=2026-11-16&game=a/);assert.match(html,/&lt;script&gt;/);assert.match(html,/includes overtime/);
  assert.match(recapHTML([],escape,a.date),/No games match this date/);
});
