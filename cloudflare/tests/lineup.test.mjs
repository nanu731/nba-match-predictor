import test from 'node:test';
import assert from 'node:assert/strict';
import bundle from '../model.json' with {type:'json'};
import {withReportedInjuries,reportedMedicalOuts,darkoPrediction,darkoTeamRatings,validDarkoSnapshot} from '../src/lineup.mjs';

const now = Date.parse('2026-11-06T21:00:00Z'), stamp = new Date(now).toISOString();
const game = {game_date:'2026-11-06',game_id:'10',home_id:'1',away_id:'2',neutral_site:true};
const cache = data => ({data,retrieved_at:stamp});
const close = (a,b) => assert.ok(Math.abs(a-b)<1e-10);
const baseline = {available:true,probability:.55,drivers:[],score:{available:true,home_points:114,away_points:110}};
const report = {team_id:'1',provider_player_id:'55',athlete:'Example Player',normalized_status:'out',reported_status:'Out',detail:'Ankle',news_updated_at:stamp};

test('recent supported medical reports change only the win estimate and uncertain or conflicting reports fall back',()=>{
  const result = withReportedInjuries(baseline,game,cache([report]),now);
  assert.ok(result.probability < baseline.probability);
  close(Math.log(result.probability/(1-result.probability))-Math.log(.55/.45),-.0708760149558434);
  assert.equal(result.score,baseline.score);
  for (const row of [
    {...report,normalized_status:'uncertain'}, {...report,conflict:true}, {...report,provider_player_id:null},
    {...report,reported_status:'IR'}, {...report,detail:'Rest'}, {...report,news_updated_at:null},
    {...report,news_updated_at:'2026-11-05T20:00:00Z'}
  ]) assert.equal(withReportedInjuries(baseline,game,cache([row]),now),baseline);
  assert.equal(withReportedInjuries(baseline,game,cache([report,report]),now),baseline);
});

test('shared medical reports retain overlay counts, expiry and filtering without interpreting zero as health',()=>{
  const earlier=new Date(now-23*3600000).toISOString();
  const rows=[report,{...report,athlete:'Away Player',team_id:'2',provider_player_id:'56',news_updated_at:earlier},
    {...report,athlete:'Future News',news_updated_at:new Date(now+1).toISOString()},
    {...report,athlete:'Old News',news_updated_at:new Date(now-25*3600000).toISOString()},
    {...report,athlete:'Conflicted',identity_conflict:true},
    {...report,athlete:'Duplicate'}, {...report,athlete:'duplicate'},
    {...report,athlete:'Personal',detail:'Personal'}, {...report,athlete:'Rest',detail:'Rest'},
    {...report,athlete:'Questionable',normalized_status:'uncertain',reported_status:'Questionable'}];
  const filtered=reportedMedicalOuts(game,cache(rows),now);
  assert.equal(filtered.available,true);
  assert.deepEqual(filtered.home,[report]);assert.deepEqual(filtered.away,[rows[1]]);
  assert.equal(filtered.valid_until,now+3600000);
  const overlay=withReportedInjuries(baseline,game,cache(rows),now);
  close(overlay.probability,baseline.probability);
  assert.deepEqual(overlay.injuries,{home:1,away:1,baseline_probability:.55,observed_at:stamp,valid_until:filtered.valid_until});
  assert.deepEqual(reportedMedicalOuts(game,cache([]),now).home,[]);
  assert.equal(reportedMedicalOuts(game,cache([]),now).available,true);
  for(const feed of [null,{...cache(rows),retrieved_at:new Date(now+1).toISOString()},
    {...cache(rows),retrieved_at:new Date(now-25*3600000).toISOString()},{...cache(rows),error:'failed'}]) {
    assert.equal(reportedMedicalOuts(game,feed,now).available,false);
    assert.equal(withReportedInjuries(baseline,game,feed,now),baseline);
  }
  const unavailable={available:false};
  assert.equal(withReportedInjuries(unavailable,game,cache(rows),now),unavailable);
});

const team = offset => Array.from({length:6},(_,i)=>({player_id:String(offset+i),minutes:i===5?0:48,offense:0,defense:0}));
const snapshot = {source:'DARKO',date:game.game_date,ratings_as_of:stamp,rotation_as_of:stamp,
  games:[{game_id:game.game_id,home_id:game.home_id,away_id:game.away_id,possessions:100,home:team(10),away:team(20)}]};
test('DARKO uses replacement minutes for score and winner with no dependence on Elo or recent form',()=>{
  const data = structuredClone(snapshot), {home} = data.games[0];
  home[0].offense = 6; home[0].defense = 2;
  assert.equal(validDarkoSnapshot(data,now),true);
  const full = darkoPrediction(bundle,game,cache(data),now);
  close(full.score.margin,8);
  for(const side of ['home','away']) close(full.score.components[side].reduce((sum,row)=>sum+row.value,0),full.score[`${side}_points`]);
  assert.equal(full.score.projected_possessions,100);
  const aggregate = structuredClone(data);
  const matchup = aggregate.games[0];
  matchup.ratings = darkoTeamRatings(matchup);
  delete matchup.home;
  delete matchup.away;
  assert.deepEqual(darkoPrediction(bundle,game,cache(aggregate),now),full);
  home[0].minutes = 0; home[5].minutes = 48; home[5].offense = -2; home[5].defense = -1;
  const unavailable = darkoPrediction(bundle,game,cache(data),now);
  close(unavailable.score.margin,-3);
  assert.ok(full.probability>.5 && unavailable.probability<.5);
  assert.deepEqual(darkoPrediction({score:bundle.score},game,cache(data),now),unavailable);
  assert.equal(darkoPrediction(bundle,game,cache(data),now+25*3600000).available,false);
  assert.equal(darkoPrediction(bundle,{...game,away_id:'3'},cache(data),now).available,false);
  const impossible = structuredClone(snapshot);
  for(const player of impossible.games[0].home.concat(impossible.games[0].away)) {
    player.offense = -30;
    player.defense = 30;
  }
  assert.equal(darkoPrediction(bundle,game,cache(impossible),now).available,false);
  home[5].minutes = 47;
  assert.equal(darkoPrediction(bundle,game,cache(data),now).available,false);
});
