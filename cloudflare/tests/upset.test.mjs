import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {writeCache,readCache} from '../src/store.mjs';
import {nyDate} from '../src/feeds.mjs';
import {upsetCandidate,recordUpsets,readUpsets} from '../src/upset.mjs';

const minute=60000;
const bundle={win:{model_id:'original-fixed-logistic'},score:{margin_coefficients:[3],difference_scale:[1]},
  identities:{'data/model.rds':'fixed-win','data/score_model.rds':'fixed-score'}};
function memory(t,beforeRun=async()=>{}) {
  const raw=new DatabaseSync(':memory:');
  raw.exec(readFileSync(new URL('../migrations/0001_initial.sql',import.meta.url),'utf8'));
  t.after(()=>raw.close());
  return {raw,prepare(sql) {
    const stmt=raw.prepare(sql);
    const bound=args=>({bind:(...values)=>bound(values),first:async()=>stmt.get(...args)??null,
      all:async()=>({results:stmt.all(...args)}),run:async()=>{await beforeRun(sql,args);return {meta:{changes:Number(stmt.run(...args).changes)}};}});
    return bound([]);
  }};
}
function fixture(now=Date.now(),changes={}) {
  const date=nyDate(changes.tipoff_utc??new Date(now+55*minute).toISOString()),at=new Date(now).toISOString();
  const game={game_id:'123',game_date:date,tipoff_utc:new Date(now+55*minute).toISOString(),home_id:'1',away_id:'27',
    home_team:'Atlanta Hawks',away_team:'Washington Wizards',home_abbreviation:'ATL',away_abbreviation:'WSH',
    status:'STATUS_SCHEDULED',completed:false,season_type:2,cup_final:false,neutral_site:false,
    market:{bookmaker:'DraftKings',home_moneyline:-150,away_moneyline:130},...changes};
  const schedule={data:[game],retrieved_at:at,error:null};
  const darko={data:{source:'DARKO',date,ratings_as_of:at,rotation_as_of:at,ratings_acquired_at:at,
    games:[{game_id:game.game_id,home_id:game.home_id,away_id:game.away_id,possessions:100,
      source:{source_sha256:'Ab'.repeat(32)},
      ratings:{home:{offense:2,defense:1},away:{offense:0,defense:0}}}]},retrieved_at:at,error:null};
  const team={state:{ready:true,cached:{data:{date,model_key:'fixed-win:fixed-score',source_times:{standings:at,results:at}},retrieved_at:at,error:null}},
    infer:()=>({available:true,probability:.62})};
  return {now,date,game,schedule,darko,team};
}
async function prepare(db,f) {
  await writeCache(db,`schedule:${f.date}`,f.schedule.data,f.schedule.retrieved_at);
  await writeCache(db,`darko:${f.date}`,f.darko.data,f.darko.retrieved_at);
}
const savedRows=db=>db.raw.prepare("SELECT payload FROM cache WHERE key LIKE 'upset-snapshot:%'").all().map(row=>JSON.parse(row.payload));
const read=(db,f,now=f.now)=>readUpsets(db,f.date.slice(0,7),f.date,bundle,now,f.team);
function contextFixture() {
  const f=fixture(),at=new Date(f.now).toISOString();
  f.team.state.cached.data.today={season:2026,last_date:new Date(Date.parse(`${f.date}T12:00:00Z`)-86400000).toISOString().slice(0,10),
    teams:{'1':{current_n:12,margins:[1,2,3,4,5,6,7,8,9,10]},'27':{current_n:5,margins:[-3,-2,-1,0,1]}}};
  f.availability={retrieved_at:at,data:[{team_id:'27',provider_player_id:'10',athlete:'Example Away',
    normalized_status:'out',reported_status:'Out',detail:'Ankle',news_updated_at:new Date(f.now-3600000).toISOString()}]};
  return f;
}

test('new context uses strictly prior same-season margins and observed medical reports without changing model probabilities',()=>{
  const f=contextFixture();
  const baseline=upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now);
  const result=upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now,f.availability);
  const snapshot=result.snapshot;
  assert.equal(snapshot.evidence_version,'pregame-context-v1');
  assert.deepEqual(snapshot.evidence.form,{available:true,home_margin:5.5,away_margin:-1,home_games:10,away_games:5,
    observed_at:f.team.state.cached.retrieved_at,inputs_through:f.team.state.cached.data.today.last_date,
    valid_until:new Date(f.now+20*minute).toISOString()});
  assert.deepEqual(snapshot.evidence.availability,{available:true,source:'Sleeper',observed_at:f.availability.retrieved_at,
    report_published_at:null,coverage:'unknown',valid_until:new Date(f.now+23*60*minute).toISOString(),home:{count:0,reports:[]},
    away:{count:1,reports:[{athlete:'Example Away',news_updated_at:f.availability.data[0].news_updated_at}]}});
  assert.ok(result.source_times.includes(f.availability.retrieved_at));
  assert.ok(result.source_times.includes(f.availability.data[0].news_updated_at));
  for(const key of ['market_probability','darko_probability','team_probability','model_ids','context'])
    assert.deepEqual(snapshot[key],baseline.snapshot[key]);
  for(const report of [{...f.availability.data[0],identity_conflict:true},
    {...f.availability.data[0],news_updated_at:new Date(f.now+1).toISOString()},
    {...f.availability.data[0],news_updated_at:new Date(f.now-25*3600000).toISOString()}]) {
    const excluded=upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now,{...f.availability,data:[report]}).snapshot;
    assert.equal(excluded.evidence.availability.away.count,0);
    assert.equal(excluded.evidence.availability.coverage,'unknown');
    assert.equal(excluded.team_probability,snapshot.team_probability);assert.equal(excluded.darko_probability,snapshot.darko_probability);
  }
  f.availability.data[0].news_updated_at=new Date(f.now-24*3600000+minute).toISOString();
  const expiring=upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now,f.availability);
  assert.equal(expiring.valid_until,new Date(f.now+minute).toISOString());
  assert.equal(expiring.forecast_valid_until,baseline.forecast_valid_until);
  assert.equal(expiring.snapshot.evidence.availability.valid_until,expiring.valid_until);
  const formOnly=contextFixture();formOnly.team.infer=null;
  formOnly.team.state.cached.data.source_times.results=new Date(formOnly.now-20*minute+minute).toISOString();
  const formExpiry=upsetCandidate(bundle,formOnly.game,formOnly.schedule,formOnly.darko,formOnly.team,formOnly.now);
  assert.equal(formExpiry.snapshot.evidence.form.valid_until,new Date(formOnly.now+minute).toISOString());
  assert.equal(formExpiry.valid_until,formExpiry.snapshot.evidence.form.valid_until);
  assert.equal(formExpiry.forecast_valid_until,new Date(formOnly.now+10*minute).toISOString());
  for(const change of [history=>{history.teams['27'].current_n=4;history.teams['27'].margins.pop();},
    history=>{history.last_date=f.date;},history=>{history.season=2025;}]) {
    const changed=structuredClone(f.team.state);change(changed.cached.data.today);
    const candidate=upsetCandidate(bundle,f.game,f.schedule,f.darko,{...f.team,state:changed},f.now,f.availability);
    assert.equal(candidate.snapshot.evidence.form.available,false);assert.ok(candidate.snapshot.evidence.form.reason);
  }
  f.team.state.cached.data.source_times.results=new Date(f.now-21*minute).toISOString();
  const stale=upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now);
  assert.equal(stale.snapshot.evidence.form.available,false);assert.equal(stale.snapshot.evidence.availability.available,false);
  assert.equal(stale.snapshot.darko_probability,baseline.snapshot.darko_probability);
});

test('captured context is frozen and older payloads never borrow current form or availability',async t=>{
  const db=memory(t),f=contextFixture();await prepare(db,f);
  await writeCache(db,'availability',f.availability.data,f.availability.retrieved_at);
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now,f.availability);
  const saved=savedRows(db)[0];assert.equal(saved.evidence.availability.away.count,1);
  f.team.state.cached.data.today.teams['1'].margins.fill(99);
  f.availability.data[0].athlete='Changed Player';
  await writeCache(db,'availability',f.availability.data,f.availability.retrieved_at);
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now,f.availability);
  assert.deepEqual((await read(db,f)).games[0].watch.snapshot,saved);
  const legacy={...saved};delete legacy.evidence;delete legacy.evidence_version;
  db.raw.prepare("UPDATE cache SET payload=? WHERE key LIKE 'upset-snapshot:%'").run(JSON.stringify(legacy));
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now,f.availability);
  assert.deepEqual((await read(db,f)).games[0].watch.snapshot,legacy);
});

test('schedule captures and read-only previews use cached availability while source guards omit future optional acquisition',async t=>{
  const db=memory(t),f=contextFixture();await prepare(db,f);
  await writeCache(db,'availability',f.availability.data,f.availability.retrieved_at);
  const {saveScheduledPredictions}=await import('../src/service.mjs');
  await saveScheduledPredictions(db,bundle,f.date,f.now);
  assert.equal(savedRows(db)[0].evidence.availability.away.count,1);
  const preview=contextFixture();preview.game.tipoff_utc=new Date(preview.now+90*minute).toISOString();
  preview.availability.data[0].news_updated_at=new Date(preview.now-24*3600000+minute).toISOString();
  await prepare(db,preview);
  await writeCache(db,'availability',preview.availability.data,preview.availability.retrieved_at);
  const watch=(await read(db,preview)).games[0].watch;
  assert.equal(watch.snapshot.evidence.availability.away.count,1);
  assert.equal(watch.valid_until,new Date(preview.now+10*minute).toISOString());
  assert.equal(watch.snapshot.evidence.availability.valid_until,new Date(preview.now+minute).toISOString());
  assert.equal(savedRows(db).length,1);
  const guarded=memory(t),future=contextFixture();
  future.availability.retrieved_at=new Date(future.now+minute).toISOString();
  await recordUpsets(guarded,bundle,future.schedule,future.darko,future.team,future.now+minute,future.availability);
  assert.equal(savedRows(guarded).length,1);
  assert.equal(savedRows(guarded)[0].evidence.availability.available,false);
  assert.equal(savedRows(guarded)[0].sources.availability,undefined);
  await recordUpsets(guarded,bundle,future.schedule,future.darko,future.team,Date.now());
  assert.equal(savedRows(guarded).length,1);
  assert.equal(savedRows(guarded)[0].evidence.availability.available,false);
});

test('context expiry during SQL persistence retries once without context, preserving core clock guards',async t=>{
  for(const expiring of ['availability','form','market','darko','window']) {
    let attempts=0;
    const db=memory(t,async sql=>{
      if(sql.startsWith('WITH clock')&&++attempts===1) await new Promise(resolve=>setTimeout(resolve,180));
    });
    const f=contextFixture(),expires=new Date(f.now+100).toISOString();
    f.availability.data[0].news_updated_at=new Date(f.now-24*3600000+100).toISOString();
    if(expiring==='form') {
      f.team.infer=null;
      f.team.state.cached.data.source_times.results=new Date(f.now-20*minute+100).toISOString();
    }
    if(expiring==='market') f.schedule.retrieved_at=new Date(f.now-10*minute+100).toISOString();
    if(expiring==='darko') f.darko.data.rotation_as_of=new Date(f.now-24*3600000+100).toISOString();
    if(expiring==='window') {
      f.game.tipoff_utc=new Date(f.now+50*minute+100).toISOString();
      await writeCache(db,'upset-study:v1',{started_at:new Date(f.now-minute).toISOString()},new Date(f.now-minute).toISOString());
    }
    const before=upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now,f.availability);
    assert.equal(before.valid_until,expires);
    await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now,f.availability);
    const saved=savedRows(db);
    if(['availability','form'].includes(expiring)) {
      assert.equal(attempts,2);assert.equal(saved.length,1);
      for(const evidence of Object.values(saved[0].evidence)) {
        assert.equal(evidence.available,false);assert.match(evidence.reason,/at save/);
      }
      assert.equal(saved[0].sources.form,undefined);assert.equal(saved[0].sources.availability,undefined);
      assert.equal(saved[0].darko_probability,before.snapshot.darko_probability);
      assert.equal(saved[0].team_probability,before.snapshot.team_probability);
      await recordUpsets(db,bundle,f.schedule,f.darko,f.team,Date.now(),f.availability);
      assert.deepEqual(savedRows(db),saved);
    } else {assert.equal(saved.length,0);assert.equal(attempts,1);}
  }
});

test('the first valid in-window issuance is immutable, fixes the underdog, and keeps results and closing lines separate',async t=>{
  const db=memory(t),f=fixture();await prepare(db,f);
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  const snapshot=savedRows(db)[0];
  assert.equal(snapshot.underdog_side,'away');assert.equal(snapshot.team_probability,.62);
  assert.ok(snapshot.market_probability>.5);assert.ok(snapshot.darko_probability>.5);
  assert.equal(snapshot.quote_time,null);assert.equal(snapshot.source_retrieved_at,f.schedule.retrieved_at);
  assert.equal(snapshot.sources.darko.ratings_retrieved_at,f.darko.retrieved_at);
  assert.equal(snapshot.sources.darko.source_sha256,'Ab'.repeat(32));
  assert.equal(snapshot.model_ids.team,bundle.win.model_id);assert.deepEqual(snapshot.model_artifacts,bundle.identities);
  assert.ok(Date.parse(snapshot.issued_at)>=f.now);assert.ok(Date.parse(snapshot.issued_at)<Date.parse(f.game.tipoff_utc));
  const changed=fixture(Date.now(),{...f.game,market:{bookmaker:'DraftKings',home_moneyline:150,away_moneyline:-170}});
  changed.team.infer=()=>({available:true,probability:.2});changed.darko.data.games[0].ratings.home.offense=-10;
  await prepare(db,changed);
  await Promise.all([recordUpsets(db,bundle,changed.schedule,changed.darko,changed.team,changed.now),
    recordUpsets(db,bundle,changed.schedule,changed.darko,changed.team,changed.now)]);
  assert.deepEqual(savedRows(db),[snapshot]);
  await writeCache(db,`market-close:${f.date}:123`,{home_probability:.99,darko_probability:.99});
  const final={...f.game,status:'STATUS_FINAL',completed:true,home_score:100,away_score:110,season:2026};
  db.raw.prepare('INSERT INTO results VALUES(?,?,?,?)').run('123',f.date,2026,JSON.stringify(final));
  const output=await read(db,f,Date.parse(f.game.tipoff_utc)+minute);
  assert.equal(output.protocol,'upset-watch-v1');assert.equal(output.games[0].watch.state,'saved');
  assert.deepEqual(output.games[0].watch.snapshot,snapshot);assert.deepEqual(output.games[0].final,{home:100,away:110});
});

test('market orientation changes the underdog side without relabeling home-oriented probabilities',()=>{
  const f=fixture();f.game.market={bookmaker:'DraftKings',home_moneyline:150,away_moneyline:-170};
  const candidate=upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now).snapshot;
  assert.equal(candidate.underdog_side,'home');assert.ok(candidate.market_probability<.5);
  assert.ok(candidate.darko_probability>.5);assert.equal(candidate.team_probability,.62);
  f.team.infer=()=>({available:true,probability:.62,drivers:[{signal:'past results',contribution:.4},
    {signal:'recent scoring margins',contribution:.9},{signal:'rest between games',contribution:-2}]});
  const context=upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now).snapshot.context;
  assert.equal(context.length,2);assert.match(context[0],/recent scoring margins/);assert.match(context[1],/home team/);
  f.game.market={bookmaker:'DraftKings',home_moneyline:-150,away_moneyline:130};
  assert.match(upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now).snapshot.context[0],/rest between games/);
  f.team.infer=()=>{throw new Error('Unavailable original state');};
  const optional=upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now).snapshot;
  assert.equal(optional.team_probability,null);assert.match(optional.team_unavailable_reason,/could not be produced/);
  f.team.state.cached.data.source_times.results=new Date(f.now-21*minute).toISOString();
  f.team.infer=()=>assert.fail('Stale original Team inputs cannot be used');
  assert.equal(upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now).snapshot.team_probability,null);
  f.darko.data.games[0].source.source_sha256='invalid';
  assert.equal(upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now).snapshot.sources.darko.source_sha256,null);
});

test('missing, stale, tied and unverified inputs remain enrolled with reasons; original Team is optional',async t=>{
  const db=memory(t),f=fixture(),tied={...f.game,game_id:'124',market:{bookmaker:'DraftKings',home_moneyline:-110,away_moneyline:-110}},
    missing={...f.game,game_id:'125',market:null},noDarko={...f.game,game_id:'126'},venue={...f.game,game_id:'127',neutral_site:null},
    outside={...f.game,game_id:'128',season_type:3};
  f.schedule.data=[f.game,tied,missing,noDarko,venue,outside];f.team.state.ready=false;
  await prepare(db,f);await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  assert.equal(savedRows(db).length,1);assert.equal(savedRows(db)[0].team_probability,null);
  assert.equal(savedRows(db)[0].sources.team,null);assert.match(savedRows(db)[0].team_unavailable_reason,/Team estimate was unavailable/);
  assert.equal(db.raw.prepare("SELECT COUNT(*) AS n FROM cache WHERE key LIKE 'upset-enrollment:%'").get().n,5);
  const output=await read(db,f);assert.equal(output.games.length,6);
  const watch=id=>output.games.find(game=>game.game_id===id).watch;
  assert.equal(watch('123').state,'saved');assert.match(watch('124').reason,/tied/);assert.match(watch('125').reason,/moneylines/);
  assert.match(watch('126').reason,/DARKO/);assert.match(watch('127').reason,/Venue/);assert.match(watch('128').reason,/regular-season/);
  const stale={...f.schedule,retrieved_at:new Date(f.now-10*minute-1).toISOString()};
  assert.match(upsetCandidate(bundle,f.game,stale,f.darko,f.team,f.now).reason,/out of date/);
  for(const value of [null,1,f.date,'unknown',new Date(f.now+minute).toISOString()]) {
    const darko=structuredClone(f.darko);darko.data.ratings_acquired_at=value;
    assert.match(upsetCandidate(bundle,f.game,f.schedule,darko,f.team,f.now).reason,/when the DARKO inputs were collected/);
  }
  const missingAcquisition=structuredClone(f.darko);delete missingAcquisition.data.ratings_acquired_at;
  assert.match(upsetCandidate(bundle,f.game,f.schedule,missingAcquisition,f.team,f.now).reason,/when the DARKO inputs were collected/);
  missingAcquisition.data.games[0].source={ratings_acquired_at:f.darko.retrieved_at};
  assert.ok(upsetCandidate(bundle,f.game,f.schedule,missingAcquisition,f.team,f.now).snapshot);
  const overriddenAcquisition=structuredClone(f.darko);overriddenAcquisition.data.games[0].source={ratings_acquired_at:null};
  assert.match(upsetCandidate(bundle,f.game,f.schedule,overriddenAcquisition,f.team,f.now).reason,/when the DARKO inputs were collected/);
  for(const value of [null,'unknown',new Date(f.now+minute).toISOString()]) {
    const darko={...f.darko,retrieved_at:value};
    assert.match(upsetCandidate(bundle,f.game,f.schedule,darko,f.team,f.now).reason,/DARKO/);
  }
  const old=structuredClone(f.darko);old.data.rotation_as_of=new Date(f.now-24*60*minute-1).toISOString();
  assert.match(upsetCandidate(bundle,f.game,f.schedule,old,f.team,f.now).reason,/DARKO/);
});

test('previews are read-only and unscored; no previews or backfills appear after the capture window',async t=>{
  const db=memory(t),f=fixture(Date.now(),{tipoff_utc:new Date(Date.now()+90*minute).toISOString()});await prepare(db,f);
  const before=db.raw.prepare('SELECT COUNT(*) AS n FROM cache').get().n;
  const notStarted=await read(db,f);assert.equal(notStarted.collection_started_at,null);
  assert.equal(notStarted.games[0].watch.state,'outside');assert.equal(notStarted.games[0].watch.in_cohort,false);
  assert.equal(db.raw.prepare('SELECT COUNT(*) AS n FROM cache').get().n,before);assert.equal(savedRows(db).length,0);
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  const count=db.raw.prepare('SELECT COUNT(*) AS n FROM cache').get().n;
  const preview=await read(db,f);assert.equal(preview.games[0].watch.state,'preview');assert.match(preview.games[0].watch.reason,/Unscored/);
  assert.equal(preview.games[0].watch.in_cohort,true);assert.ok(preview.collection_started_at);
  assert.equal(preview.games[0].watch.valid_until,new Date(f.now+10*minute).toISOString());
  assert.equal(db.raw.prepare('SELECT COUNT(*) AS n FROM cache').get().n,count);
  assert.equal(savedRows(db).length,0);
  const late=Date.parse(f.game.tipoff_utc)-49*minute;
  const fresh=fixture(late,f.game);await prepare(db,fresh);
  await recordUpsets(db,bundle,fresh.schedule,fresh.darko,fresh.team,late);
  assert.equal(savedRows(db).length,0);assert.equal((await read(db,fresh,late)).games[0].watch.state,'unavailable');
  const started={...f.game,status:'STATUS_IN_PROGRESS'};f.schedule.data=[started];await prepare(db,f);
  const after=(await read(db,f,Date.parse(f.game.tipoff_utc)+minute)).games[0];
  assert.equal(after.watch.state,'unavailable');assert.match(after.watch.reason,/No snapshot/);
});

test('a changed tipoff retains old issuance history and needs its own capture; cancellation cannot grade a saved row',async t=>{
  const db=memory(t),f=fixture();await prepare(db,f);await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  const original=savedRows(db)[0],revised=fixture(Date.now(),{...f.game,tipoff_utc:new Date(Date.now()+85*minute).toISOString()});
  await prepare(db,revised);await recordUpsets(db,bundle,revised.schedule,revised.darko,revised.team,revised.now);
  const preview=(await read(db,revised)).games[0];assert.equal(preview.watch.state,'preview');
  assert.notEqual(preview.watch.snapshot.tipoff,original.tipoff);assert.deepEqual(savedRows(db),[original]);
  revised.schedule.data=[{...revised.game,status:'STATUS_POSTPONED'}];await prepare(db,revised);
  assert.equal((await read(db,revised)).games[0].watch.state,'unavailable');
  f.schedule.data=[{...f.game,status:'STATUS_CANCELED'}];await prepare(db,f);
  const canceled=(await read(db,f)).games[0];assert.equal(canceled.watch.state,'unavailable');assert.match(canceled.watch.reason,/canceled or postponed/);
});

test('SQL checks actual write time and source availability, not a caller clock that would allow a late or future-source issuance',async t=>{
  const db=memory(t),actual=Date.now();
  // Caller observes 60 minutes before tipoff, but the real database sees only 49 minutes left.
  const late=fixture(actual-11*minute,{tipoff_utc:new Date(actual+49*minute).toISOString()});
  await recordUpsets(db,bundle,late.schedule,late.darko,late.team,late.now);assert.equal(savedRows(db).length,0);
  const future=fixture(actual+minute);await recordUpsets(db,bundle,future.schedule,future.darko,future.team,future.now);
  assert.equal(savedRows(db).length,0);
  const expired=fixture(actual-2*minute,{tipoff_utc:new Date(actual+55*minute).toISOString()});
  expired.schedule.retrieved_at=new Date(actual-11*minute).toISOString();
  await recordUpsets(db,bundle,expired.schedule,expired.darko,expired.team,expired.now);assert.equal(savedRows(db).length,0);
  const enrollment=await readCache(db,`upset-enrollment:${late.date}:123`);
  assert.ok(enrollment.data.observations.some(row=>/before the database save/.test(row.reason)));
});

test('elapsed work crossing the end of the capture window cannot save a snapshot',async t=>{
  const db=memory(t,async sql=>{if(sql.startsWith('WITH clock')) await new Promise(resolve=>setTimeout(resolve,80));});
  const f=fixture(Date.now(),{tipoff_utc:new Date(Date.now()+50*minute+40).toISOString()});
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);assert.equal(savedRows(db).length,0);
});

test('enrollment survives a missing schedule row and a missed window reports the observed input failure',async t=>{
  const db=memory(t),f=fixture(Date.now(),{market:null});await prepare(db,f);
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  await writeCache(db,`schedule:${f.date}`,[],new Date().toISOString());
  const output=await read(db,f,Date.parse(f.game.tipoff_utc)-49*minute);
  assert.equal(output.games.length,1);assert.equal(output.games[0].watch.state,'unavailable');assert.match(output.games[0].watch.reason,/moneylines/);
});

test('a changed enrolled team identity preserves metadata and cannot create a new issuance or preview',async t=>{
  const db=memory(t),f=fixture(Date.now(),{market:null});await prepare(db,f);
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  const changed=fixture(Date.now(),{...f.game,home_id:'2',market:{bookmaker:'DraftKings',home_moneyline:-150,away_moneyline:130}});
  await prepare(db,changed);await recordUpsets(db,bundle,changed.schedule,changed.darko,changed.team,changed.now);
  const enrollment=await readCache(db,`upset-enrollment:${f.date}:123`);
  assert.equal(enrollment.data.game.home_id,'1');assert.equal(enrollment.data.identity_conflict,true);
  assert.equal(savedRows(db).length,0);assert.match((await read(db,changed)).games[0].watch.reason,/identity changed/);
});

test('the public monthly route validates months, serves a live read-only preview, and rejects mutation methods',async t=>{
  const {default:worker}=await import('../src/worker.mjs');
  const db=memory(t),f=fixture(Date.now(),{tipoff_utc:new Date(Date.now()+90*minute).toISOString()});await prepare(db,f);
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  const count=db.raw.prepare('SELECT COUNT(*) AS n FROM cache').get().n;
  const result=await worker.fetch(new Request(`https://example.test/api/upsets?month=${f.date.slice(0,7)}`),{DB:db});
  assert.equal(result.status,200);
  const output=await result.json();assert.equal(output.protocol,'upset-watch-v1');assert.ok(output.server_time);
  if(f.date>nyDate(new Date().toISOString())) assert.deepEqual(output.games,[],'tomorrow is not included in today’s monthly view');
  else {assert.equal(output.games[0].watch.state,'preview');assert.equal(output.games[0].watch.snapshot.team_probability,null);}
  assert.equal(db.raw.prepare('SELECT COUNT(*) AS n FROM cache').get().n,count);
  assert.equal((await worker.fetch(new Request('https://example.test/api/upsets?month=2026-13'),{DB:db})).status,400);
  assert.equal((await worker.fetch(new Request('https://example.test/api/upsets',{method:'POST'}),{DB:db})).status,405);
});

test('an Upset Watch persistence failure cannot prevent normal forecasts from being saved',async t=>{
  const {saveScheduledPredictions}=await import('../src/service.mjs');
  const db=memory(t,async(sql,args)=>{if(args[0]?.startsWith?.('upset-enrollment:')) throw new Error('Simulated watch write failure');});
  const f=fixture();await prepare(db,f);
  t.mock.method(console,'error',()=>{});
  await saveScheduledPredictions(db,bundle,f.date,f.now);
  assert.ok(db.raw.prepare('SELECT COUNT(*) AS n FROM forecasts').get().n>0);
  assert.equal(savedRows(db).length,0);
});

test('the fixed collection season cannot enroll, preview, or issue games after April 11, 2027',async t=>{
  const db=memory(t),f=fixture(Date.parse('2027-04-12T16:00:00Z'));
  await prepare(db,f);await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  assert.equal(await readCache(db,'upset-study:v1'),null);assert.equal(savedRows(db).length,0);
  assert.equal(db.raw.prepare("SELECT COUNT(*) AS n FROM cache WHERE key LIKE 'upset-enrollment:%'").get().n,0);
  const output=await read(db,f);assert.equal(output.regular_season_end,'2027-04-11');
  assert.equal(output.games[0].watch.state,'outside');assert.equal(output.games[0].watch.in_cohort,false);
  assert.match(output.games[0].watch.reason,/2026–27/);
  assert.match(upsetCandidate(bundle,f.game,f.schedule,f.darko,f.team,f.now).reason,/collection dates/);
  const before=fixture(Date.parse('2026-11-05T16:00:00Z'));
  assert.match(upsetCandidate(bundle,before.game,before.schedule,before.darko,before.team,before.now).reason,/collection dates/);
});

test('study start is immutable and prospective coverage includes games missed entirely during an outage',async t=>{
  const db=memory(t),f=fixture(Date.now(),{tipoff_utc:new Date(Date.now()+90*minute).toISOString()});await prepare(db,f);
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  const start=(await readCache(db,'upset-study:v1')).data.started_at;
  assert.ok(Date.parse(start)>=f.now);assert.ok(Date.parse(start)<=Date.now());
  const historical={...f.game,game_id:'124',tipoff_utc:new Date(f.now-2*60*minute).toISOString(),
    status:'STATUS_FINAL',completed:true,home_score:100,away_score:110};
  const alreadyClosed={...f.game,game_id:'125',tipoff_utc:new Date(f.now+49*minute).toISOString()};
  const unseen={...historical,game_id:'126',tipoff_utc:new Date(f.now+2*60*minute).toISOString()};
  const postseason={...f.game,game_id:'127',season_type:3},cup={...f.game,game_id:'128',cup_final:true};
  f.schedule.data=[f.game,historical,alreadyClosed,unseen,postseason,cup];await prepare(db,f);
  const count=db.raw.prepare('SELECT COUNT(*) AS n FROM cache').get().n;
  const output=await read(db,f,f.now+3*60*minute);
  assert.equal(output.collection_started_at,start);assert.equal(output.games.length,6);
  const watch=id=>output.games.find(game=>game.game_id===id).watch;
  assert.equal(watch('123').in_cohort,true);assert.equal(watch('126').in_cohort,true);
  assert.equal(watch('126').state,'unavailable');assert.match(watch('126').reason,/No snapshot/);
  for(const id of ['124','125','127','128']) {assert.equal(watch(id).state,'outside');assert.equal(watch(id).in_cohort,false);}
  assert.match(watch('124').reason,/before Upset Watch tracking began/);
  assert.equal(db.raw.prepare('SELECT COUNT(*) AS n FROM cache').get().n,count);
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,Date.now());
  assert.equal((await readCache(db,'upset-study:v1')).data.started_at,start);
});

test('study initialization waits for an active future game even if its capture window has already ended',async t=>{
  const db=memory(t),f=fixture(Date.now(),{status:'STATUS_FINAL',completed:true,tipoff_utc:new Date(Date.now()-minute).toISOString()});
  await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);assert.equal(await readCache(db,'upset-study:v1'),null);
  const active=fixture(Date.now(),{tipoff_utc:new Date(Date.now()+40*minute).toISOString()});await prepare(db,active);
  await recordUpsets(db,bundle,active.schedule,active.darko,active.team,active.now);
  assert.ok((await read(db,active)).collection_started_at);
  assert.equal((await read(db,active)).games[0].watch.state,'outside');assert.equal(savedRows(db).length,0);
});

test('overlapping jobs append both input failures atomically and retain the first enrollment and study start',async t=>{
  let release,entered;
  const gate=new Promise(resolve=>{release=resolve;}),blocked=new Promise(resolve=>{entered=resolve;});
  let held=false;
  const db=memory(t,async(sql,args)=>{
    if(!held&&sql.startsWith('WITH incoming')&&args[3].includes('moneylines')) {held=true;entered();await gate;}
  });
  const f=fixture(Date.now(),{market:null}),other=fixture(Date.now(),{...f.game,
    market:{bookmaker:'DraftKings',home_moneyline:-110,away_moneyline:-110}});
  const first=recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);await blocked;
  const study=(await readCache(db,'upset-study:v1')).data.started_at;
  await recordUpsets(db,bundle,other.schedule,other.darko,other.team,other.now);
  const prior=(await readCache(db,`upset-enrollment:${f.date}:123`)).data;
  release();await first;
  const enrolled=(await readCache(db,`upset-enrollment:${f.date}:123`)).data;
  assert.equal(enrolled.first_seen_at,prior.first_seen_at);assert.equal(enrolled.observations.length,2);
  assert.match(enrolled.observations[0].reason,/tied/);assert.match(enrolled.observations[1].reason,/moneylines/);
  assert.equal((await readCache(db,'upset-study:v1')).data.started_at,study);assert.equal(savedRows(db).length,0);
});

test('a matching enrollment restores missing scope metadata on a recovered observation without changing known scope',async t=>{
  const db=memory(t),f=fixture();await prepare(db,f);await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  const saved=savedRows(db)[0];
  db.raw.prepare('INSERT INTO observed_games VALUES(?,?,?,?,?,?,?,?,?)').run('fixed-model',f.game.game_id,
    new Date(f.now).toISOString(),f.game.tipoff_utc,f.game.home_id,f.game.away_id,new Date(f.now).toISOString(),f.game.status,null);
  await writeCache(db,`schedule:${f.date}`,[],new Date().toISOString());
  const recovered=(await read(db,f)).games[0];
  assert.equal(recovered.season_type,2);assert.equal(recovered.cup_final,false);
  assert.equal(recovered.watch.state,'saved');assert.equal(recovered.watch.in_cohort,true);
  assert.deepEqual(recovered.watch.snapshot,saved);
  await writeCache(db,`schedule:${f.date}`,[{...f.game,season_type:3,cup_final:true}],new Date().toISOString());
  const knownOutside=(await read(db,f)).games[0];
  assert.equal(knownOutside.season_type,3);assert.equal(knownOutside.cup_final,true);
  assert.equal(knownOutside.watch.state,'outside');assert.equal(knownOutside.watch.in_cohort,false);
});

test('a recovered observation with different teams or tipoff cannot borrow enrollment scope or use its saved snapshot',async t=>{
  const db=memory(t),f=fixture();await prepare(db,f);await recordUpsets(db,bundle,f.schedule,f.darko,f.team,f.now);
  await writeCache(db,`schedule:${f.date}`,[],new Date().toISOString());
  db.raw.prepare('INSERT INTO observed_games VALUES(?,?,?,?,?,?,?,?,?)').run('fixed-model',f.game.game_id,
    new Date(f.now).toISOString(),f.game.tipoff_utc,'2',f.game.away_id,new Date(f.now).toISOString(),f.game.status,null);
  const differentTeams=(await read(db,f)).games[0];
  assert.equal(differentTeams.season_type,undefined);assert.equal(differentTeams.watch.state,'outside');
  assert.equal(differentTeams.watch.snapshot,undefined);
  db.raw.prepare('UPDATE observed_games SET home_id=?,tipoff_utc=?').run(f.game.home_id,new Date(Date.parse(f.game.tipoff_utc)+minute).toISOString());
  const differentTip=(await read(db,f)).games[0];
  assert.equal(differentTip.cup_final,undefined);assert.equal(differentTip.watch.state,'outside');
  assert.equal(differentTip.watch.snapshot,undefined);assert.equal(savedRows(db).length,1);
});
