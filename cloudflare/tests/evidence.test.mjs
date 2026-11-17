import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {readArchive,publicForecast} from '../src/archive.mjs';
import {readArchiveCoverage,readGameEvidence,readArchiveMarketPairs} from '../src/evidence.mjs';
import bundle from '../model.json' with {type:'json'};
import {darkoPrediction} from '../src/lineup.mjs';
import {writeCache} from '../src/store.mjs';
function memory(t) {
  const raw=new DatabaseSync(':memory:');raw.exec(readFileSync(new URL('../migrations/0001_initial.sql',import.meta.url),'utf8'));
  t.after(()=>raw.close());return {raw,prepare(sql) {const stmt=raw.prepare(sql);const bind=values=>({bind:(...args)=>bind(args),
    all:async()=>({results:stmt.all(...values)}),first:async()=>stmt.get(...values)??null,run:async()=>({meta:{changes:Number(stmt.run(...values).changes)}})});return bind([]);}};
}
const game={game_id:'1',game_date:'2026-11-10',tipoff_utc:'2026-11-10T23:00:00Z',home_id:'1',away_id:'2',status:'STATUS_SCHEDULED'};
const saved={model_id:'cloudflare-darko-v1:a:b',game_id:'1',home_id:'1',away_id:'2',issued_at:'2026-11-10T21:00:00Z',
  tipoff_utc:game.tipoff_utc,target:'win',horizon:'final120',forecast:JSON.stringify({probability:.6}),
  source:JSON.stringify({coverage_verified:true,model_id:'darko_rotation_preview_v1',ratings_as_of:'2026-11-10T17:00:00Z',raw_csv:'PRIVATE',source_sha256:'PRIVATE',
    source_times:{results:'2026-11-10T16:00:00Z',private:'PRIVATE'},minute_assumptions:[{name:'Player',team:'ATL',assumed_minutes:0,raw:'PRIVATE'}]})};
const insert=(db,row)=>db.raw.prepare('INSERT INTO forecasts VALUES(?,?,?,?,?,?,?,?,?,?)').run(row.model_id,row.game_id,row.target,row.horizon,row.issued_at,row.tipoff_utc,row.home_id,row.away_id,row.forecast,row.source);

test('forecast public contract retains independent timing and identities, rejects mismatches, and excludes private fields',()=>{
  const compact={...game,tipoff:game.tipoff_utc};const output=publicForecast(saved,compact);
  assert.equal(output.kind,'saved');assert.equal(output.horizon,'final120');assert.equal(output.model_id,'darko_rotation_preview_v1');
  assert.equal(output.source_times.ratings_as_of,'2026-11-10T17:00:00Z');assert.doesNotMatch(JSON.stringify(output),/PRIVATE|raw_csv|source_sha256/);
  for(const override of [{home_id:'3'},{away_id:'3'},{tipoff_utc:'2026-11-10T23:01:00Z'},{issued_at:game.tipoff_utc},{issued_at:'invalid'},
    {forecast:'{"probability":2}'},{source:'{"coverage_verified":false}'},{target:'private'}]) assert.equal(publicForecast({...saved,...override},compact),null);
  assert.equal(publicForecast({...saved,target:'score',forecast:'{"home_points":110,"away_points":100,"total":220,"margin":10}'},compact),null);
});

test('archive keeps win and score separate, skips changed tipoffs, and coverage reconciles unique games',async t=>{
  const db=memory(t);await writeCache(db,'schedule:2026-11-10',[game,{...game,game_id:'2'}]);insert(db,saved);
  insert(db,{...saved,target:'score',issued_at:'2026-11-10T18:00:00Z',horizon:'early',forecast:JSON.stringify({home_points:110,away_points:100,total:210,margin:10})});
  insert(db,{...saved,model_id:'cloudflare-darko-v1:changed',issued_at:'2026-11-10T22:00:00Z',tipoff_utc:'2026-11-10T23:01:00Z',forecast:'{"probability":0.99}'});
  db.raw.prepare('INSERT INTO observed_games VALUES(?,?,?,?,?,?,?,?,?)').run(saved.model_id,'1','2026-11-10T17:00:00Z',game.tipoff_utc,'1','2','2026-11-10T22:00:00Z','STATUS_SCHEDULED',null);
  const archive=await readArchive(db,'2026-11','2026-11-10');const row=archive.games[0];
  assert.equal(row.darko.win.probability,.6);assert.equal(row.darko.score.horizon,'early');assert.notEqual(row.darko.win.issued,row.darko.score.issued);
  assert.deepEqual(row.darko.minute_assumptions,[{name:'Player',team:'ATL',assumed_minutes:0}]);
  assert.doesNotMatch(JSON.stringify(archive),/PRIVATE/);
  const coverage=await readArchiveCoverage(db,archive);
  assert.equal(coverage.models.darko.captured_on_time,1);assert.equal(coverage.models.darko.saved_win,1);assert.equal(coverage.models.darko.missing_win,1);
  assert.equal(Object.values(coverage.models.darko.missing_win_reasons).reduce((a,b)=>a+b),1);
  assert.equal(coverage.models.team.missing_win,2);assert.equal(coverage.training_eligible,null);
  assert.equal(db.raw.prepare('SELECT count(*) AS n FROM forecasts').get().n,3,'readers do not change retained rows');
});

test('game evidence keeps historical checkpoints and entry quotes separate from named closing reports',async t=>{
  const db=memory(t);await writeCache(db,'schedule:2026-11-10',[game]);insert(db,saved);
  insert(db,{...saved,horizon:'early',issued_at:'2026-11-10T18:00:00Z',forecast:'{"probability":0.55}'});
  insert(db,{...saved,model_id:'cloudflare-darko-v1:other',home_id:'3'});
  const archive=await readArchive(db,'2026-11','2026-11-10');archive.games[0].final={home:110,away:100};
  const quote={game_id:game.game_id,home_id:'1',away_id:'2',tipoff:game.tipoff_utc,kind:'pregame',bookmaker:'DraftKings',
    captured_at:'2026-11-10T22:00:00Z',source_retrieved_at:'2026-11-10T21:59:00Z',home_moneyline:-150,away_moneyline:130,darko_probability:.61,
    raw_csv:'PRIVATE',darko_inputs:{private:'PRIVATE'}};
  await writeCache(db,'vegas-market:2026-11-10',{games:[quote]});
  await writeCache(db,'market-close:2026-11-10:1',{...quote,closing:true,home_moneyline:-200,away_moneyline:170,source_retrieved_at:'2026-11-11T03:00:00Z'});
  const before=db.raw.prepare('SELECT * FROM forecasts').all(),result=await readGameEvidence(db,archive,'1',bundle);
  assert.equal(result.checkpoints.length,2);assert.equal(result.checkpoints[0].selected,false);assert.equal(result.checkpoints[1].selected,true);
  assert.equal(result.markets.pregame[0].home_moneyline,-150);assert.equal(result.markets.pregame[0].darko_probability,.61);
  assert.equal(result.markets.closing.home_moneyline,-200);assert.equal(result.history.complete,false);assert.equal(result.availability.coverage,'unknown');
  assert.doesNotMatch(JSON.stringify(result),/PRIVATE|raw_csv|darko_inputs/);assert.deepEqual(db.raw.prepare('SELECT * FROM forecasts').all(),before);
  await writeCache(db,'vegas-market:2026-11-10',{games:[{...quote,captured_at:game.tipoff_utc}]});
  await writeCache(db,'market-close:2026-11-10:1',{...quote,closing:true,home_id:'3'});
  const rejected=await readGameEvidence(db,archive,'1',bundle);assert.deepEqual(rejected.markets.pregame,[]);assert.equal(rejected.markets.closing,null);
  assert.equal(await readGameEvidence(db,archive,'unknown'),null);
});

test('saved aggregate DARKO score components reproduce the forecast without exposing private players; old scores stay unexplained',async t=>{
  const db=memory(t),at='2026-11-10T18:00:00Z';await writeCache(db,'schedule:2026-11-10',[game]);
  const prediction=darkoPrediction(bundle,{...game,neutral_site:false},{retrieved_at:at,data:{date:game.game_date,source:'DARKO',ratings_as_of:at,rotation_as_of:at,
    games:[{game_id:'1',home_id:'1',away_id:'2',possessions:103,ratings:{home:{offense:2,defense:1},away:{offense:0,defense:-1}}}]}},Date.parse(at));
  assert.equal(prediction.available,true);
  insert(db,{...saved,target:'score',horizon:'early',forecast:JSON.stringify(prediction.score)});
  insert(db,{...saved,target:'score',horizon:'final120',issued_at:'2026-11-10T22:00:00Z',forecast:JSON.stringify({...prediction.score,components:null})});
  const archive=await readArchive(db,'2026-11','2026-11-10');
  let result=await readGameEvidence(db,archive,'1',bundle);
  for(const side of ['home','away']) assert.ok(Math.abs(result.checkpoints[0].components[side].reduce((sum,row)=>sum+row.value,0)-prediction.score[`${side}_points`])<1e-6);
  assert.equal(result.checkpoints[0].projected_possessions,103);assert.equal(result.checkpoints[1].components,null);
  db.raw.prepare("UPDATE forecasts SET forecast=? WHERE horizon='early'").run(JSON.stringify({...prediction.score,components:{...prediction.score.components,home:[{label:'PRIVATE',value:999}]}}));
  result=await readGameEvidence(db,archive,'1',bundle);assert.equal(result.checkpoints[0].components,null);assert.doesNotMatch(JSON.stringify(result),/PRIVATE/);
});

test('Team contributions require the matching model and reproduce stored margin and total',async t=>{
  const db=memory(t);await writeCache(db,'schedule:2026-11-10',[game]);
  const features={home:1,rating_diff:.2,margin_diff:.1,rest_diff:.1,b2b_diff:0,scoring_environment:229};
  const model=bundle.score;
  const margin=['home','rating_diff','margin_diff','rest_diff','b2b_diff'].reduce((sum,key,i)=>sum+features[key]/model.difference_scale[i]*model.margin_coefficients[i],0);
  const total=model.total_coefficients[0]+(features.scoring_environment-model.environment_mean)/model.environment_scale*model.total_coefficients[1];
  insert(db,{...saved,model_id:'cloudflare-v1:a:b',target:'score',forecast:JSON.stringify({home_points:(total+margin)/2,away_points:(total-margin)/2,total,margin}),
    source:JSON.stringify({coverage_verified:true,model_id:model.model_id,inputs:{...features,private:'PRIVATE'}})});
  const archive=await readArchive(db,'2026-11','2026-11-10');
  const result=await readGameEvidence(db,archive,'1',bundle);assert.equal(result.checkpoints[0].components.margin.length,5);
  assert.equal(result.checkpoints[0].components.total.length,2);assert.doesNotMatch(JSON.stringify(result),/PRIVATE/);
  assert.equal((await readGameEvidence(db,archive,'1',{score:{...model,model_id:'changed'}})).checkpoints[0].components,null);
});

test('shared game route validates identity/date and rejects writes',async t=>{
  const {default:worker}=await import('../src/worker.mjs');const db=memory(t);
  await writeCache(db,'schedule:2026-11-10',[{...game,season_type:2,cup_final:false}]);insert(db,saved);
  const request=url=>worker.fetch(new Request(url),{DB:db});
  const response=await request('https://example.test/api/game?date=2026-11-10&game=1');assert.equal(response.status,200);
  const result=await response.json();assert.equal(result.game_id,'1');assert.equal(result.checkpoints.length,1);
  assert.equal((await request('https://example.test/api/game?date=2026-11-10&game=missing')).status,400);
  assert.equal((await request('https://example.test/api/game?date=not-a-date&game=1')).status,400);
  assert.equal((await worker.fetch(new Request('https://example.test/api/game?date=2026-11-10&game=1',{method:'POST'}),{DB:db})).status,405);
});

test('bulk market pairs keep same-capture forecasts, choose the latest valid entry once per game, and never borrow closing odds',async t=>{
  const db=memory(t),game2={...game,game_id:'2'},game3={...game,game_id:'3'};
  await writeCache(db,'schedule:2026-11-10',[game,game2,game3]);
  const quote={game_id:'1',home_id:'1',away_id:'2',tipoff:game.tipoff_utc,kind:'pregame',bookmaker:'DraftKings',
    captured_at:'2026-11-10T22:00:00Z',source_retrieved_at:'2026-11-10T21:59:00Z',home_moneyline:-150,away_moneyline:130,
    home_probability:.999,darko_probability:.61,raw_csv:'PRIVATE'};
  await writeCache(db,'vegas-market:2026-11-10',{games:[quote,{...quote,game_id:'2',home_id:'9'},
    {...quote,game_id:'3',source_retrieved_at:'2026-11-10T22:01:00Z'}]});
  await writeCache(db,'vegas:2026-11-10',{games:[{...quote,bookmaker:'FanDuel',captured_at:'2026-11-10T22:10:00Z',darko_probability:.63},
    {...quote,bookmaker:'FanDuel',game_id:'2',captured_at:game.tipoff_utc},
    {...quote,bookmaker:'FanDuel',game_id:'3',closing:true}]});
  await writeCache(db,'market-close:2026-11-10:1',{...quote,closing:true,home_moneyline:-500});
  const archive=await readArchive(db,'2026-11','2026-11-10');
  const prepare=db.prepare;let queries=0;db.prepare=sql=>{queries++;return prepare(sql);};
  const pairs=await readArchiveMarketPairs(db,archive);assert.equal(queries,1,'bulk reader does not query per game');
  assert.deepEqual(Object.keys(pairs),['1']);assert.equal(pairs['1'].bookmaker,'FanDuel');assert.equal(pairs['1'].darko_probability,.63);
  assert.equal(pairs['1'].home_moneyline,-150);assert.notEqual(pairs['1'].home_probability,.999);
  assert.equal(pairs['1'].home_id,'1');assert.equal(pairs['1'].tipoff,game.tipoff_utc);assert.equal(pairs['1'].comparison_scope,'same_capture_darko_market');
  assert.doesNotMatch(JSON.stringify(pairs),/PRIVATE|raw_csv/);
  await writeCache(db,'vegas:2026-11-10',{games:[{...quote,bookmaker:'FanDuel'}]});
  assert.equal((await readArchiveMarketPairs(db,archive))['1'].bookmaker,'FanDuel','equal-time tie has a stable preferred book');
  assert.deepEqual(await readArchiveMarketPairs(db,{games:[]}),{});
});

test('coverage indexes retain latest valid win reasons without counting duplicate deployments or mismatched enrollment',async t=>{
  const db=memory(t);await writeCache(db,'schedule:2026-11-10',[game,{...game,game_id:'2'}]);
  const observed=db.raw.prepare('INSERT INTO observed_games VALUES(?,?,?,?,?,?,?,?,?)');
  const observation=db.raw.prepare('INSERT INTO forecast_observations VALUES(?,?,?,?,?,?,?)');
  for(const [model,id,home] of [['cloudflare-darko-v1:old','1','1'],['cloudflare-darko-v1:new','1','1'],
    ['cloudflare-darko-v1:wrong','2','9'],['cloudflare-v1:team','1','1']]) {
    observed.run(model,id,'2026-11-10T17:00:00Z',game.tipoff_utc,home,'2','2026-11-10T22:00:00Z','STATUS_SCHEDULED',null);
    observation.run(model,id,'win','early','2026-11-10T18:00:00Z','Missing ratings','{}');
  }
  observation.run('cloudflare-darko-v1:new','1','win','final120','2026-11-10T22:00:00Z','tipoff_passed_before_save','{}');
  observation.run('cloudflare-darko-v1:new','1','score','final120','2026-11-10T22:10:00Z','insufficient history','{}');
  const archive=await readArchive(db,'2026-11','2026-11-10');const coverage=await readArchiveCoverage(db,archive);
  assert.equal(coverage.models.darko.captured_on_time,1);assert.equal(coverage.models.darko.missing_win_reasons.capture_window_elapsed,1);
  assert.equal(coverage.models.darko.missing_win_reasons.unknown,1);assert.equal(coverage.models.darko.missing_win_reasons.inputs_unavailable,0);
  assert.equal(coverage.models.team.captured_on_time,1);assert.equal(coverage.models.team.missing_win_reasons.inputs_unavailable,1);
  for(const model of Object.values(coverage.models)) assert.equal(Object.values(model.missing_win_reasons).reduce((sum,n)=>sum+n,0),model.missing_win);
});
