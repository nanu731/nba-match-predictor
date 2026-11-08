import test from 'node:test';
import assert from 'node:assert/strict';
import {recoverSavedPredictions} from '../scripts/recover-archive.mjs';

const model={win:{model_id:'fixed-win'},score:{model_id:'fixed-score'}};
const record=(issued='2026-11-04T18:00:00Z')=>({game_id:'1',model_id:'fixed-win',issued_at:issued,
  tipoff_utc:'2026-11-05T01:00:00Z',home_id:'1',away_id:'2',probability:.6,
  inputs:JSON.stringify({coverage_verified:true,experimental_score:{available:true,model_id:'fixed-score',source_model_id:'fixed-score',
    home_points:110,away_points:105,total:215,margin:5}})});

test('recovery selects the latest genuine matching pregame record and keeps independent score provenance',()=>{
  const older=record('2026-11-04T17:00:00Z'),latest=record();
  const noScore={...latest,probability:.7,inputs:JSON.stringify({coverage_verified:true})};
  const newerUnverified={...record('2026-11-04T19:00:00Z'),probability:.99,inputs:'{"coverage_verified":false}'};
  const rows=recoverSavedPredictions([older,newerUnverified,noScore],model).games;
  assert.equal(rows.length,1);assert.equal(rows[0].win.probability,.7);assert.equal(rows[0].win.issued,latest.issued_at);
  assert.equal(rows[0].score.issued,older.issued_at);assert.equal(rows[0].score.home,110);
  assert.equal(rows[0].source.win.coverage_verified,true);
  assert.equal(rows[0].win.kind,undefined);
});

test('recovery never imports after-tipoff, unverified, incompatible or invalid records as saved predictions',()=>{
  const base=record();
  const bad=[{...base,model_id:'other-model'},{...base,issued_at:base.tipoff_utc},{...base,probability:NaN},
    {...base,home_id:'2'},{...base,inputs:'invalid'},{...base,inputs:'{}'},
    {...base,tipoff_utc:'2026-10-19T23:00:00Z',issued_at:'2026-10-19T18:00:00Z'},
    {...base,tipoff_utc:'2026-11-07T01:00:00Z',issued_at:'2026-11-06T18:00:00Z'}];
  assert.deepEqual(recoverSavedPredictions(bad,model).games,[]);
  const wrongScore={...base,inputs:JSON.stringify({coverage_verified:true,experimental_score:{
    available:true,model_id:'other-score',source_model_id:'other-score',home_points:110,away_points:105,total:215,margin:5}})};
  assert.equal(recoverSavedPredictions([wrongScore],model).games[0].score,null);
});
