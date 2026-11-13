import test from 'node:test';
import assert from 'node:assert/strict';
import {fitPolicy,policyProbability,selectMoneyline,evaluateTrial,usableSnapshot} from '../src/betting-model.mjs';

const captured='2026-11-01T18:00:00Z',cutoff='2026-11-02T00:00:00Z';
const quote=bookmaker=>({bookmaker,home_odds:100,away_odds:100,retrieved_at:captured,updated_at:null,source_url:'https://example.com/odds'});
const snapshot=(i=0)=>({game_id:`game-${i}`,game_date:'2026-11-01',tipoff:'2026-11-01T19:00:00Z',captured_at:captured,
  darko_probability:i%2?.25:.75,market_probability:.5,quotes:[quote('FanDuel'),quote('DraftKings')],
  home_won:i%2?0:1,settled_at:'2026-11-01T22:00:00Z'});
const records=()=>Array.from({length:200},(_,i)=>snapshot(i));
const current=()=>({...snapshot(),game_id:'new-game',game_date:'2026-11-02',captured_at:cutoff,tipoff:'2026-11-02T01:00:00Z',
  quotes:[quote('FanDuel'),quote('DraftKings')].map(q=>({...q,retrieved_at:cutoff}))});

test('regularized fit learns useful DARKO deviations, counts passes, and exposes support without claiming confidence',()=>{
  const model=fitPolicy(records().map(row=>({...row,action:'pass'})),cutoff);
  assert.equal(model.status,'ready');assert.equal(model.training_count,200);
  assert.ok(model.coefficients.b>0&&model.coefficients.b<=1);assert.ok(Math.abs(model.coefficients.a)<1e-8);
  assert.ok(policyProbability(current(),model)>.5);assert.equal(model.support_bins[2].count,200);
  assert.equal(model.confidence,undefined);
  const uninformative=records().map(row=>({...row,darko_probability:.5}));
  assert.deepEqual(fitPolicy(uninformative,cutoff).coefficients,{a:0,b:0});
});

test('fit excludes future settlement, later observations, prior seasons, duplicate games and unsupported inputs',()=>{
  assert.equal(usableSnapshot(snapshot()),true);
  assert.equal(usableSnapshot({...snapshot(),quotes:[]}),false);
  const model=fitPolicy([...records(),...records(),
    {...snapshot(201),settled_at:cutoff},
    {...snapshot(202),captured_at:cutoff,tipoff:'2026-11-02T01:00:00Z'},
    {...snapshot(203),game_date:'2025-11-01'},
    {...snapshot(204),has_minute_assumptions:true}],cutoff);
  assert.equal(model.training_count,200);
  assert.equal(fitPolicy(records().slice(1),cutoff).status,'warmup');
  assert.equal(fitPolicy(records().map(row=>({...row,home_won:1})),cutoff).status,'warmup');
  assert.equal(fitPolicy(records(),'bad-date').training_count,0);
  assert.equal(fitPolicy(records().map(row=>({...row,settled_at:row.captured_at})),cutoff).training_count,0);
});

test('selection uses offered payouts and a required price, one side and one unit per game',()=>{
  const model=fitPolicy(records(),cutoff),decision=selectMoneyline(current(),model);
  assert.equal(decision.action,'paper_candidate');assert.equal(decision.side,'home');assert.equal(decision.stake,1);
  assert.equal(decision.bookmaker,'DraftKings','book-name tie break is deterministic');
  assert.equal(decision.expected_return,decision.probability*2-1);
  assert.equal(decision.required_decimal_odds,1.03/decision.probability);
  const away=selectMoneyline({...current(),darko_probability:.25},model);
  assert.equal(away.side,'away');assert.equal(away.probability,1-away.home_probability);
  assert.equal(selectMoneyline(current(),{status:'baseline',coefficients:{a:0,b:0}}).stake,0);
});

test('missing support, future training, expired or invalid pairs, minute assumptions and unsupported payouts pass',()=>{
  const model=fitPolicy(records(),cutoff),game=current();
  for(const change of [{has_minute_assumptions:true},{market_probability:.6},{darko_probability:0},
    {tipoff:cutoff},{quotes:null},{quotes:[game.quotes[0]]},
    {quotes:game.quotes.map(q=>({...q,retrieved_at:'2026-11-01T23:49:59Z'}))},
    {quotes:game.quotes.map(q=>({...q,updated_at:'2026-11-02T00:00:01Z'}))},
    {quotes:game.quotes.map(q=>({...q,away_odds:99}))}])
    assert.equal(selectMoneyline({...game,...change},model).action,'pass');
  assert.equal(selectMoneyline(game,{...model,support_bins:[]}).stake,0);
  assert.equal(selectMoneyline(game,{...model,training_cutoff:'2026-11-02T00:00:01Z'}).stake,0);
  const longshot={...game,darko_probability:.9,market_probability:1/6,
    quotes:game.quotes.map(q=>({...q,home_odds:500,away_odds:-500}))};
  assert.equal(selectMoneyline(longshot,{...model,support_bins:Array.from({length:5},()=>({count:50}))}).stake,0);
});

const trial={start_at:'2026-11-03T00:00:00Z',end_at:'2026-12-01T00:00:00Z',review_at:'2026-12-03T00:00:00Z'};
const pass={action:'pass',stake:0};
const bet={action:'paper_candidate',side:'home',stake:1,odds:100,decimal_odds:2};
const trialRows=()=>Array.from({length:100},(_,i)=>({game_id:`trial-${i}`,captured_at:'2026-11-04T12:00:00Z',
  settled_at:'2026-11-04T22:00:00Z',home_won:i<70?1:0,champion_probability:.5,challenger_probability:.7,
  market_probability:.5,champion_decision:pass,challenger_decision:bet}));

test('locked trial scores every game, promotes only at review time, and computes one-unit profit/yield',()=>{
  assert.equal(evaluateTrial(trial,trialRows(),trial.end_at).status,'pending');
  const result=evaluateTrial(trial,trialRows(),trial.review_at);
  assert.equal(result.status,'promote');assert.equal(result.counts.games,100);
  assert.equal(result.challenger_metrics.profit,40);assert.equal(result.challenger_metrics.yield,.4);
  assert.equal(result.champion_metrics.yield,null);assert.equal(result.champion_metrics.games,100);
  assert.ok(Math.abs(result.market_metrics.log_loss-Math.log(2))<1e-12);
  const late=trialRows();late[0].settled_at='2026-12-02T22:00:00Z';
  assert.equal(evaluateTrial(trial,late,trial.review_at).status,'promote','fixed 48-hour settlement grace is included');
});

test('too few bets/games, worse probabilities, poor profit and unresolved outcomes all retain champion',()=>{
  for(const rows of [trialRows().slice(1),
    trialRows().map((row,i)=>({...row,challenger_decision:i<19?bet:pass})),
    trialRows().map(row=>({...row,challenger_probability:.99})),
    trialRows().map((row,i)=>({...row,challenger_decision:i>=70?bet:pass})),
    trialRows().map((row,i)=>i===0?{...row,settled_at:'2026-12-03T00:00:01Z'}:row)])
    assert.equal(evaluateTrial(trial,rows,trial.review_at).status,'hold');
  const duplicate=[...trialRows(),trialRows()[0]];
  assert.match(evaluateTrial(trial,duplicate,trial.review_at).reason,/duplicate/);
});

test('trial settlement respects away outcomes and negative American odds, rejects fabricated payout or stake',()=>{
  const rows=trialRows().map(row=>({...row,challenger_decision:{...bet,side:'away',odds:-200,decimal_odds:1.5}}));
  const result=evaluateTrial(trial,rows,trial.review_at);
  assert.equal(result.challenger_metrics.profit,-55,'70 losses at -1 plus 30 wins at +0.5');
  rows[0].challenger_decision={...bet,decimal_odds:5};
  assert.match(evaluateTrial(trial,rows,trial.review_at).reason,/Invalid paper/);
  rows[0].challenger_decision={...bet,stake:2};
  assert.match(evaluateTrial(trial,rows,trial.review_at).reason,/Invalid paper/);
});

test('valid voids are counted without changing profit or forecasting denominators; unresolved voids hold',()=>{
  const voided={...trialRows()[0],game_id:'voided-game',voided:true,home_won:null};
  const result=evaluateTrial(trial,[...trialRows(),voided],trial.review_at);
  assert.equal(result.status,'promote');assert.equal(result.counts.voided,1);assert.equal(result.counts.games,100);
  assert.equal(result.challenger_metrics.profit,40);assert.equal(result.challenger_metrics.selections,100);
  assert.equal(evaluateTrial(trial,[...trialRows(),{...voided,settled_at:null}],trial.review_at).status,'hold');
  assert.equal(evaluateTrial(trial,[...trialRows(),{...voided,home_won:1}],trial.review_at).status,'hold');
});

test('constrained calibration converges at both weight boundaries and satisfies interior stationarity',()=>{
  const wrong=records().map(row=>({...row,darko_probability:1-row.darko_probability}));
  assert.equal(fitPolicy(wrong,cutoff).coefficients.b,0);
  assert.equal(fitPolicy(records(),cutoff).coefficients.b,1);
  const mixed=Array.from({length:1200},(_,i)=>({...snapshot(i),darko_probability:i%2?.3:.7,
    home_won:i%10<6?(i%2?0:1):(i%2?1:0)}));
  const fitted=fitPolicy(mixed,cutoff);
  assert.equal(fitted.status,'ready');assert.ok(fitted.coefficients.b>0&&fitted.coefficients.b<1);
  let ga=10*fitted.coefficients.a,gb=10*fitted.coefficients.b;
  for(const row of mixed) {
    const error=policyProbability(row,fitted)-row.home_won;
    ga+=error;gb+=error*Math.log(row.darko_probability/(1-row.darko_probability));
  }
  assert.ok(Math.abs(ga)<1e-6);assert.ok(Math.abs(gb)<1e-6);
});
