import test from 'node:test';
import assert from 'node:assert/strict';
import {eligibleForecast,uniqueGames,summarize,matchedRecap,recapHTML,calibration,matchedComparison,pairedMarketSummary,comparisonHTML,LOG_LOSS_EPSILON} from '../public/evaluation.mjs';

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
test('fixed calibration bands include each boundary once and 100% in the last band',()=>{
  const rows=[0,.2,.4,.6,.8,1].map((p,i)=>game(String(i),p));
  const result=calibration(rows);
  assert.deepEqual(result.bands.map(row=>row.games),[1,1,1,1,2]);
  assert.equal(result.expected_home_wins,3);assert.equal(result.actual_home_wins,6);
  assert.equal(calibration([]).brier,null);assert.equal(calibration([]).bands[0].mean_probability,null);
  assert.ok(Math.abs(calibration([game('x',0)]).log_loss+Math.log(LOG_LOSS_EPSILON))<1e-10);
  assert.equal(calibration([game('x',0)]).brier,1);
});
test('matched comparison reports actual issuance gaps and probability errors on common games',()=>{
  const a=game(),b=game('b'),excluded=game('c');
  b.darko.win.issued='2026-11-16T18:00:00Z';b.darko.score.issued='2026-11-16T17:00:00Z';excluded.win=null;
  const result=matchedComparison([a,b,excluded]);
  assert.equal(result.win_games,2);assert.equal(result.score_games,3);
  assert.deepEqual(result.win_timing,{games:2,same_time:1,median_gap_minutes:60,max_gap_minutes:120});
  assert.ok(Math.abs(result.darko.win.brier-.09)<1e-10);
  assert.ok(Math.abs(result.darko.win.log_loss+Math.log(.7))<1e-10);
});
function marketGame(id='market') {
  const row=game(id,.9);
  row.market_pair={game_id:id,home_id:row.home_id,away_id:row.away_id,tipoff:row.tipoff,kind:'pregame',bookmaker:'Test book',
    home_moneyline:-150,away_moneyline:130,home_probability:.6/(.6+100/230),darko_probability:.4,
    captured_at:'2026-11-16T18:00:00Z',source_retrieved_at:'2026-11-16T17:59:00Z',comparison_scope:'same_capture_darko_market'};
  return row;
}
test('market cohort uses paired DARKO, never the unrelated archive or a closing overlay',()=>{
  const a=marketGame(),result=pairedMarketSummary([a]);
  assert.equal(result.games,1);assert.equal(result.darko.expected_home_wins,.4);
  assert.equal(result.darko.brier,.36);assert.equal(result.market.expected_home_wins,a.market_pair.home_probability);
  for(const patch of [{game_id:'different'},{away_id:'3'},{tipoff:'2026-11-17T23:00:00Z'},
    {source_retrieved_at:'2026-11-16T18:01:00Z'},{captured_at:a.tipoff},{kind:'retrospective'},{closing:true},
    {home_probability:.8},{darko_probability:NaN},{comparison_scope:'unknown'}]) {
    const row=marketGame();Object.assign(row.market_pair,patch);assert.equal(pairedMarketSummary([row]).games,0);
  }
  assert.equal(pairedMarketSummary([a,a]).games,0);
});
test('comparison clearly distinguishes coverage, timing and paired market versions',()=>{
  const html=comparisonHTML([marketGame()],value=>String(value));
  assert.match(html,/Same games do not mean the same forecast time/);
  assert.match(html,/0% to under 20%/);assert.match(html,/80% to 100%/);
  assert.match(html,/DARKO at quote capture/);assert.match(html,/Team forecasts and source-reported closing prices are excluded/);
  assert.match(comparisonHTML([],value=>String(value)),/No eligible completed games with a matching saved pregame quote/);
});
