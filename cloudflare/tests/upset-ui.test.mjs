import test from 'node:test';
import assert from 'node:assert/strict';
import {upsetStats,rankUpsets,expireUpsetPreviews} from '../public/upset.mjs';

const game=(id,side,q,p,t,won,state='saved')=>({game_id:id,tipoff:'2026-11-08T01:00:00Z',
  final:won===null?null:side==='home'?{home:won?110:100,away:won?100:110}:{home:won?100:110,away:won?110:100},
  watch:{state,in_cohort:true,snapshot:{underdog_side:side,market_probability:side==='home'?q:1-q,
    darko_probability:side==='home'?p:1-p,team_probability:t===null?null:side==='home'?t:1-t}}});

test('underdog evaluation uses frozen probabilities and matched cohorts, not previews or missing Team forecasts',()=>{
  const rows=[game('1','home',.3,.4,.35,true),game('2','away',.4,.6,null,false),
    game('3','away',.2,.8,.6,true,'preview'),game('4','home',.4,.5,.3,null)];
  const stats=upsetStats(rows);
  assert.equal(stats.n,2);assert.equal(stats.wins,1);
  assert.ok(Math.abs(stats.market.expected-.7)<1e-12);
  assert.ok(Math.abs(stats.darko.expected-1)<1e-12);
  assert.ok(Math.abs(stats.market.brier-.325)<1e-12);
  assert.ok(Math.abs(stats.darko.brier-.36)<1e-12);
  assert.equal(stats.team.n,1);assert.equal(stats.team_market.n,1);
  assert.ok(Math.abs(stats.team_market.brier-.49)<1e-12);
  assert.equal(stats.bands.reduce((sum,band)=>sum+band.n,0),2);
  assert.equal(upsetStats([]).market.log_loss,null);
});

test('market, DARKO and signed disagreement sorting mean different things and do not mutate games',()=>{
  const rows=[game('1','home',.3,.55,.4,null),game('2','away',.45,.5,.4,null),game('3','away',.2,.6,.4,null),
    {game_id:'4',tipoff:'2026-11-08T01:00:00Z',watch:{state:'unavailable'}}];
  assert.deepEqual(rankUpsets(rows,'market').map(row=>row.game_id),['2','1','3','4']);
  assert.deepEqual(rankUpsets(rows,'darko').map(row=>row.game_id),['3','1','2','4']);
  assert.deepEqual(rankUpsets(rows,'difference').map(row=>row.game_id),['3','1','2','4']);
  assert.deepEqual(rows.map(row=>row.game_id),['1','2','3','4']);
});

test('probability loss remains finite at endpoints and tied final scores never count',()=>{
  const tied={...game('2','home',.4,.5,.5,true),final:{home:110,away:110}};
  const stats=upsetStats([game('1','home',.3,0,null,true),tied]);
  assert.equal(stats.n,1);assert.equal(stats.darko.brier,1);assert.ok(Number.isFinite(stats.darko.log_loss));
});

test('previews expire at their earliest model deadline even when price retrieval is still fresh',()=>{
  const now=Date.now(),row=game('1','home',.3,.4,null,null,'preview');
  row.tipoff=new Date(now+7200000).toISOString();row.watch.valid_until=new Date(now+1000).toISOString();
  row.watch.snapshot.source_retrieved_at=new Date(now).toISOString();
  assert.equal(expireUpsetPreviews([row],now)[0].watch.state,'preview');
  assert.equal(expireUpsetPreviews([row],now+1000)[0].watch.state,'unavailable');
  assert.equal(expireUpsetPreviews([row],now+2000)[0].watch.snapshot,undefined);
  assert.equal(row.watch.state,'preview');
});
