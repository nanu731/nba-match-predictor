import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {readArchive,publicForecast} from '../src/archive.mjs';
import {readArchiveCoverage} from '../src/evidence.mjs';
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
