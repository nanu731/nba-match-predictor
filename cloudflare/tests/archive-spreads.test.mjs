import assert from 'node:assert/strict';
import test from 'node:test';
import replay from '../../data/spread_cover_archive_replay.json' with {type:'json'};
import {archivedSpread} from '../src/archive-spreads.mjs';
import {spreadRecord} from '../public/archive.mjs';

const game={game_id:'live',date:'2026-12-06',tipoff:'2026-12-06T23:00:00Z',home_id:'1',away_id:'2',season_type:2,cup_final:false};
const retrieved='2026-12-06T22:00:00Z';
const snapshot={game_id:'live',game_date:game.date,tipoff:game.tipoff,home_id:'1',away_id:'2',
  captured_at:'2026-12-06T22:02:00Z',schedule_retrieved_at:retrieved,team_margin:12,
  draftkings_quote:{source_retrieved_at:retrieved,home_spread:-3,home_moneyline:-180,away_moneyline:155,spread_prices:{home:-120,away:110}}};
test('grades the side at the posted handicap and settles one unit at its saved odds',()=>{
  const grade=(lead,teamMargin=12)=>archivedSpread({...game,final:{home:100+lead,away:100}},{...snapshot,team_margin:teamMargin});
  assert.equal(grade(4).side,'home');
  assert.equal(grade(4).units,100/120);
  assert.equal(grade(2).units,-1);
  assert.equal(grade(3).result,'Push');
  assert.equal(grade(3).units,0);
  assert.equal(grade(2,-20).side,'away');
  assert.equal(grade(2,-20).units,1.1);
  assert.equal(archivedSpread(game,snapshot).result,'Pending');
  assert.equal(archivedSpread(game,snapshot).units,null);
  for(const change of [{home_id:'3'},{tipoff:'2026-12-06T23:30:00Z'},{captured_at:'2026-12-06T22:59:00Z'},{schedule_retrieved_at:null}])
    assert.equal(archivedSpread(game,{...snapshot,...change}),null);
});
test('inclusive filters keep pending and unpriced picks out of ROI while pushes count as settled stakes',()=>{
  const games=[[3,'Missed',-1],[2,'Push',0],[2,'Covered',null],[2,'Pending',null],[1.9999,'Covered',1]].map(([gap,result,units])=>({spread_pick:{source:'pregame',gap,result,units}}));
  games.push({spread_pick:{source:'replay',gap:4,result:'Covered',units:1}});
  const record=spreadRecord(games,'pregame',2);
  assert.deepEqual(record.results,{Covered:1,Missed:1,Push:1,Pending:1});
  assert.equal(record.units,-1);assert.equal(record.staked,2);
});
test('frozen replay preserves eligibility at all four cutoffs',()=>{
  const games=Object.entries(replay).map(([game_id,row])=>({spread_pick:archivedSpread({...game,...row,game_id,final:{home:99,away:100}})}));
  assert.deepEqual([0,1,2,3].map(gap=>spreadRecord(games,'replay',gap).picks.length),[204,94,25,7]);
});
test('DARKO challenger uses its fixed quarter weight and the selected side payout',()=>{
  const quote={...snapshot.draftkings_quote,home_moneyline:-110,away_moneyline:-110};
  const inputs={...snapshot,darko_margin:4,draftkings_quote:quote};
  const pick=archivedSpread({...game,final:{home:101,away:100}},inputs,true);
  assert.equal(pick.source,'challenger');assert.equal(pick.model_home_handicap,-1);
  assert.equal(pick.gap,2);assert.equal(pick.side,'away');assert.equal(pick.units,1.1);
  assert.equal(archivedSpread(game,snapshot,true),null);
});
test('accuracy uses the paired final margin and keeps extreme games in both statistics',async()=>{
  const {spreadAccuracyHTML}=await import('../public/archive.mjs');
  const games=[1,3,96].map(home=>({final:{home:100+home,away:100},pregame_margins:{darko:0,team:1,book:-1}}));
  const html=spreadAccuracyHTML([...games,{final:null},{final:{home:99,away:98}}]);
  assert.match(html,/3 matched finals/);
  assert.match(html,/33.33 pts.*32.33 pts.*34.33 pts/);
  assert.match(html,/3.00 pts.*2.00 pts.*4.00 pts/);
  assert.match(spreadAccuracyHTML(games.slice(0,2)),/2.00 pts.*1.00 pts.*3.00 pts/);
  assert.match(spreadAccuracyHTML([]),/0 matched finals/);
});
test('a pick-em with exact agreement still supplies all three accuracy margins',async()=>{
  const {attachArchiveSpreads}=await import('../src/archive-spreads.mjs');
  const fixture={...game,final:{home:102,away:100}};
  const payload={...snapshot,team_margin:0,darko_margin:0,draftkings_quote:{...snapshot.draftkings_quote,home_spread:0,home_moneyline:-110,away_moneyline:-110}};
  const key='spread:v1:'+game.date+':'+game.game_id+':'+game.tipoff;
  const db={prepare:()=>({bind:()=>({all:async()=>({results:[{key,payload:JSON.stringify(payload)}]})})})};
  await attachArchiveSpreads(db,[fixture]);
  assert.equal(fixture.spread_pick,null);assert.equal(fixture.challenger_spread,null);
  for(const key of ['darko','team','book']) assert.equal(Math.abs(fixture.pregame_margins[key]),0);
});
