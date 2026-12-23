import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import bundle from '../model.json' with {type:'json'};
import {writeCache,saveResults,readCache} from '../src/store.mjs';
import {captureBetting,settleBetting,advanceBetting,readBetting,refreshBetting} from '../src/betting.mjs';
import worker from '../src/worker.mjs';

const now=Date.now(),date=new Date(now).toISOString().slice(0,10),iso=time=>new Date(time).toISOString();
const baseline={id:'market-baseline',status:'baseline',coefficients:{a:0,b:0}};
function memory(t,beforeRun=async()=>{}) {
  const raw=new DatabaseSync(':memory:');
  for(const file of ['0001_initial.sql','0002_betting.sql']) raw.exec(readFileSync(new URL('../migrations/'+file,import.meta.url),'utf8'));
  t.after(()=>raw.close());
  const db={raw,prepare(sql) {
    const stmt=raw.prepare(sql);
    const bound=args=>({bind:(...next)=>bound(next),first:async()=>stmt.get(...args)??null,
      all:async()=>({results:stmt.all(...args)}),run:async()=>{await beforeRun(sql);return {meta:{changes:Number(stmt.run(...args).changes)}};}});
    return bound([]);
  },async batch(statements) {
    raw.exec('BEGIN');
    try {const result=[];for(const statement of statements) result.push(await statement.run());raw.exec('COMMIT');return result;}
    catch(error) {raw.exec('ROLLBACK');throw error;}
  }};
  return db;
}
const game=(id='1',tip=now+3600000)=>({game_id:id,game_date:date,season:2027,season_type:2,cup_final:false,
  home_id:'1',away_id:'2',home_team:'Atlanta Hawks',away_team:'Boston Celtics',neutral_site:true,
  tipoff_utc:iso(tip),status:'STATUS_SCHEDULED',completed:false});
async function inputs(db,games=[game()],time=now) {
  await writeCache(db,'schedule:'+date,games,iso(time));
  await writeCache(db,'darko:'+date,{source:'DARKO',date,ratings_as_of:iso(time),rotation_as_of:iso(time),
    games:games.map(g=>({game_id:g.game_id,home_id:g.home_id,away_id:g.away_id,possessions:100,
      ratings:{home:{offense:2,defense:0},away:{offense:0,defense:0}}}))},iso(time));
  await writeCache(db,'moneyline-feed:'+date,{games:games.flatMap(g=>['FanDuel','DraftKings','Caesars'].map(bookmaker=>({
    game_id:g.game_id,home_id:g.home_id,away_id:g.away_id,tipoff:g.tipoff_utc,bookmaker,
    home_moneyline:100,away_moneyline:100,source_retrieved_at:iso(time),updated_at:null,source_url:'https://www.scoredy.com/basketball'
  })))},iso(time));
}

test('one-hour capture freezes both model inputs and all quotes; later information cannot overwrite a decision',async t=>{
  const db=memory(t);await inputs(db);
  await captureBetting(db,bundle,date,{champion:baseline},now-60000);
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_decisions').get().n,0);
  await captureBetting(db,bundle,date,{champion:baseline},now);
  const original=db.raw.prepare('SELECT payload FROM betting_decisions').get().payload;
  const saved=JSON.parse(original);
  assert.equal(saved.snapshot.quotes.length,3);assert.equal(saved.snapshot.eligible,true);
  assert.equal(saved.snapshot.market_probability,.5);assert.ok(saved.snapshot.darko_probability>.5);
  assert.equal(saved.decision.action,'pass');
  await inputs(db,[game()],now+60000);
  await captureBetting(db,bundle,date,{champion:{...baseline,id:'changed'}},now+60000);
  assert.equal(db.raw.prepare('SELECT payload FROM betting_decisions').get().payload,original);
});

test('missed window and missing prices remain explicit passes without reconstructed training observations',async t=>{
  const db=memory(t);await inputs(db,[game('late',now+3200000),game('missing')]);
  await writeCache(db,'moneyline-feed:'+date,{games:[]},iso(now));
  await captureBetting(db,bundle,date,{champion:baseline},now);
  const rows=(await readBetting(db,date,date,now)).games;
  assert.equal(rows.length,2);assert.ok(rows.every(row=>!row.eligible&&row.decision.action==='pass'));
  assert.match(rows.find(row=>row.game_id==='late').decision.reason,/window was missed/);
  assert.equal(rows.find(row=>row.game_id==='late').darko_probability,null);
});

test('database time rejects late captures and expired or future inputs without inventing eligible evidence',async t=>{
  for(const scenario of ['late','expired','future']) {
    const db=memory(t),actual=Date.now(),caller=scenario==='future'?actual+60000:actual-120000;
    const tip=actual+(scenario==='late'?54:58)*60000;
    await inputs(db,[game(scenario,tip)],caller);
    if(scenario==='expired') await writeCache(db,'schedule:'+date,[game(scenario,tip)],iso(actual-660000));
    await captureBetting(db,bundle,date,{champion:baseline},caller);
    const saved=JSON.parse(db.raw.prepare('SELECT payload FROM betting_decisions').get().payload);
    assert.equal(saved.snapshot.eligible,false,scenario);
    assert.equal(saved.champion_probability,null,scenario);
    assert.equal(saved.decision.action,'pass',scenario);
    assert.match(saved.decision.reason,/before the database save/,scenario);
  }
});

test('a future caller cannot reserve an early game with either a direct or fallback pass',async t=>{
  const db=memory(t),actual=Date.now(),scheduled=game('early',actual+70*60000),prepare=db.prepare;
  let offset=0;
  // Advance the database clock for the later capture without waiting twelve real minutes.
  db.prepare=sql=>prepare(sql.replaceAll("'now'",`'${iso(Date.now()+offset)}'`));
  for(const minutesAhead of [12,20]) {
    const caller=actual+minutesAhead*60000;
    await inputs(db,[scheduled],caller);
    await captureBetting(db,bundle,date,{champion:baseline},caller);
    assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_decisions').get().n,0);
  }
  offset=12*60000;
  const later=Date.now()+offset;
  await inputs(db,[scheduled],later);
  await captureBetting(db,bundle,date,{champion:baseline},later);
  const saved=JSON.parse(db.raw.prepare('SELECT payload FROM betting_decisions').get().payload);
  assert.equal(saved.snapshot.eligible,true);
  assert.match(saved.decision.reason,/Warmup or market baseline/);
});

test('a write crossing the capture boundary, quote expiry or forecast expiry saves only a missed-data pass',async t=>{
  for(const scenario of ['window','quote','forecast']) {
    const db=memory(t,async sql=>{if(sql.startsWith('WITH clock')) await new Promise(resolve=>setTimeout(resolve,150));});
    const captured=Date.now(),tip=captured+(scenario==='window'?55:58)*60000+50;
    await inputs(db,[game(scenario,tip)],captured);
    if(scenario==='quote') {
      const feed=await readCache(db,'moneyline-feed:'+date);
      feed.data.games=feed.data.games.map(quote=>({...quote,source_retrieved_at:iso(captured-600000+50)}));
      await writeCache(db,'moneyline-feed:'+date,feed.data,iso(captured));
    }
    if(scenario==='forecast') {
      const feed=await readCache(db,'darko:'+date);
      feed.data.rotation_as_of=iso(captured-86400000+50);
      await writeCache(db,'darko:'+date,feed.data,iso(captured));
    }
    await captureBetting(db,bundle,date,{champion:baseline},captured);
    const saved=JSON.parse(db.raw.prepare('SELECT payload FROM betting_decisions').get().payload);
    assert.equal(saved.snapshot.eligible,false,scenario);
    assert.equal(saved.champion_probability,null,scenario);
    assert.equal(saved.decision.action,'pass',scenario);
    assert.match(saved.decision.reason,/before the database save/,scenario);
  }
});

test('results settle original paper prices once, void reschedules, and never mutate saved decisions',async t=>{
  const db=memory(t);await inputs(db,[game('winner'),game('void')]);
  await captureBetting(db,bundle,date,{champion:baseline},now);
  const row=db.raw.prepare('SELECT payload FROM betting_decisions WHERE game_id=?').get('winner');
  const saved=JSON.parse(row.payload);
  saved.decision={action:'paper_candidate',side:'home',decimal_odds:2.5,odds:150,stake:1};
  db.raw.prepare('UPDATE betting_decisions SET payload=? WHERE game_id=?').run(JSON.stringify(saved),'winner');
  const immutable=db.raw.prepare('SELECT payload FROM betting_decisions WHERE game_id=?').get('winner').payload;
  await saveResults(db,[{...game('winner'),status:'STATUS_FINAL',completed:true,home_score:112,away_score:110}]);
  await writeCache(db,'schedule:'+date,[{...game('void'),status:'STATUS_POSTPONED'}],iso(now+4*3600000));
  await settleBetting(db,now+4*3600000);await settleBetting(db,now+5*3600000);
  const view=await readBetting(db,date,date,now+5*3600000);
  assert.equal(view.summary.profit_units,1.5);assert.equal(view.summary.yield,1.5);
  assert.equal(view.summary.settled,1);assert.equal(view.summary.wins,1);
  assert.equal(view.games.find(row=>row.game_id==='void').settlement.status,'void');
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_settlements').get().n,2);
  assert.equal(db.raw.prepare('SELECT payload FROM betting_decisions WHERE game_id=?').get('winner').payload,immutable);
});

test('weekly fitting is idempotent and a frozen trial does not change when a newer model is queued',async t=>{
  const db=memory(t);
  const first=await advanceBetting(db,now);
  await advanceBetting(db,now+3600000);
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_models').get().n,1);
  assert.equal(first.champion.id,'market-baseline');
  const challenger={...baseline,id:'candidate-one',status:'ready',training_cutoff:iso(now-86400000),training_count:200};
  const state={...first,latest:challenger};
  await writeCache(db,'betting:v1:state',state,iso(now));
  const trialState=await advanceBetting(db,now+1);
  assert.equal(trialState.trial.challenger.id,challenger.id);
  await writeCache(db,'betting:v1:state',{...trialState,latest:{...challenger,id:'newer'}},iso(now+2));
  assert.equal((await advanceBetting(db,now+3)).trial.challenger.id,'candidate-one');
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_trials').get().n,1);
});

test('public betting API is read-only and rejects write methods or unexpected query parameters',async t=>{
  const db=memory(t),today=new Intl.DateTimeFormat('en-CA',{timeZone:'America/New_York',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
  const result=await worker.fetch(new Request('https://example.com/api/betting?date='+today),{DB:db});
  assert.equal(result.status,200);assert.equal((await result.json()).learning.phase,'collecting');
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_models').get().n,0);
  assert.equal((await worker.fetch(new Request('https://example.com/api/betting',{method:'POST'}),{DB:db})).status,405);
  assert.equal((await worker.fetch(new Request('https://example.com/api/betting?stake=100'),{DB:db})).status,400);
});

test('new season resets active models and support while preserving previous decisions and accounting',async t=>{
  const db=memory(t);await inputs(db);
  await captureBetting(db,bundle,date,{champion:baseline},now);
  const state=await advanceBetting(db,now);
  await writeCache(db,'betting:v1:state',{...state,champion:{...baseline,id:'old-active',status:'ready'},latest:{...baseline,id:'old-latest',status:'ready'}},iso(now));
  const rolled=await advanceBetting(db,Date.parse('2027-07-01T12:00:00Z'));
  assert.equal(rolled.champion.id,'market-baseline');assert.equal(rolled.latest,null);assert.equal(rolled.trial,null);
  assert.equal(db.raw.prepare('SELECT count(*) n FROM betting_decisions').get().n,1);
  assert.equal((await readBetting(db,'2027-07-01','2027-07-01',Date.parse('2027-07-01T12:00:00Z'))).learning.training_games,0);
});

test('failed refresh releases lease and preserves the last saved state',async t=>{
  const db=memory(t);await inputs(db);
  await refreshBetting(db,bundle,date,now);
  const before=(await readCache(db,'betting:v1:state')).data;
  const original=db.batch;db.batch=async()=>{throw new Error('simulated write outage');};
  assert.deepEqual((await refreshBetting(db,bundle,date,now+60000)).warnings,['training']);
  assert.deepEqual((await readCache(db,'betting:v1:state')).data,before);
  assert.equal(db.raw.prepare('SELECT count(*) n FROM refresh_locks WHERE key=?').get('betting:v1').n,0);
  db.batch=original;
});


test('coverage counts unique known games and overlapping capture gates without blaming future games',async t=>{
  const db=memory(t),games=[game('valid'),game('late',now+3200000),game('future',now+7200000)];
  await inputs(db,games);
  await captureBetting(db,bundle,date,{champion:baseline},now);
  await writeCache(db,'schedule:'+date,[...games,games[0]],iso(now));
  await saveResults(db,[{...game('valid'),status:'STATUS_FINAL',completed:true,home_score:112,away_score:110}]);
  await settleBetting(db,now+4*3600000);
  const coverage=(await readBetting(db,date,date,now)).coverage;
  assert.equal(coverage.known_schedule_games,3);assert.equal(coverage.recorded_games,2);
  assert.equal(coverage.on_time_games,1);assert.equal(coverage.darko_games,1);
  assert.equal(coverage.paired_books_games,1);assert.equal(coverage.eligible_games,1);
  assert.equal(coverage.settled_eligible_games,0,'a future settlement is not yet eligible at the requested time');
  assert.equal(coverage.overlapping_failures.missing_record,1);
  assert.equal(coverage.overlapping_failures.not_yet_due,1);
  assert.equal(coverage.overlapping_failures.missing_after_window,0);
  assert.equal(coverage.overlapping_failures.outside_capture_window,1);
  assert.equal(coverage.overlapping_failures.missing_darko,1);
  assert.equal(coverage.overlapping_failures.fewer_than_two_fresh_books,1);
  assert.match(coverage.note,/overlap/);
  assert.equal((await readBetting(db,date,date,now+4*3600000)).coverage.settled_eligible_games,1);
});

test('coverage distinguishes unavailable schedule from empty slate and recomputes stale-book eligibility',async t=>{
  const db=memory(t);
  const absent=(await readBetting(db,date,date,now)).coverage;
  assert.equal(absent.schedule_available,false);assert.equal(absent.known_schedule_games,null);
  await writeCache(db,'schedule:'+date,[],iso(now));
  assert.equal((await readBetting(db,date,date,now)).coverage.known_schedule_games,0);
  await inputs(db);await captureBetting(db,bundle,date,{champion:baseline},now);
  const saved=JSON.parse(db.raw.prepare('SELECT payload FROM betting_decisions').get().payload);
  saved.snapshot.quotes=saved.snapshot.quotes.map(q=>({...q,retrieved_at:iso(now-600001)}));
  saved.snapshot.has_minute_assumptions=true;
  db.raw.prepare('UPDATE betting_decisions SET payload=?').run(JSON.stringify(saved));
  await writeCache(db,'schedule:'+date,[],iso(now));
  const coverage=(await readBetting(db,date,date,now)).coverage;
  assert.equal(coverage.recorded_outside_schedule,1);assert.equal(coverage.eligible_games,0);
  assert.equal(coverage.overlapping_failures.fewer_than_two_fresh_books,1);
  assert.equal(coverage.overlapping_failures.minute_assumptions,1);
  assert.equal(coverage.overlapping_failures.invalid_snapshot,1);
});

test('evidence sanitizes every trial and orders original-policy profit with matched same-side prices',async t=>{
  const db=memory(t);await inputs(db,[game('loss'),game('win'),game('no-reference'),game('void')]);
  await captureBetting(db,bundle,date,{champion:baseline},now);
  for(const [id,side,odds,status,home_won,offset] of [
    ['loss','away',150,'final',1,2],['win','away',150,'final',0,1],['no-reference','home',100,'final',0,3],['void','home',100,'void',null,4]]) {
    const saved=JSON.parse(db.raw.prepare('SELECT payload FROM betting_decisions WHERE game_id=?').get(id).payload);
    saved.decision={action:'paper_candidate',side,odds,decimal_odds:odds===150?2.5:2,stake:1,bookmaker:'FanDuel'};
    saved.model_version='policy-at-capture';
    if(id==='no-reference') saved.snapshot.quotes=saved.snapshot.quotes.filter(q=>q.bookmaker!=='DraftKings');
    db.raw.prepare('UPDATE betting_decisions SET payload=? WHERE game_id=?').run(JSON.stringify(saved),id);
    db.raw.prepare('INSERT INTO betting_settlements VALUES(?,?,?,?)').run(id,iso(now+(4+offset)*3600000),status,JSON.stringify({home_won}));
  }
  for(let i=0;i<3;i++) db.raw.prepare('INSERT INTO betting_trials VALUES(?,?,?,?,?,?)').run('trial'+i,iso(now+i),iso(now+28*86400000+i),iso(now+30*86400000+i),JSON.stringify({
    private_ratings:'PRIVATE',champion:baseline,challenger:{id:'candidate'+i,training_count:200,private_ratings:'PRIVATE'}}),i?JSON.stringify({status:'hold',reason:'Insufficient evidence',counts:{games:20,unsettled:0,voided:0,secret:'PRIVATE'},challenger_metrics:{games:20,selections:2,profit:-1,secret:'PRIVATE'}}):null);
  const evidence=(await readBetting(db,date,date,now+10*3600000)).evidence;
  assert.equal(evidence.trials.length,3);assert.doesNotMatch(JSON.stringify(evidence.trials),/PRIVATE|private_ratings|secret/);
  assert.equal(evidence.trials[0].status,'pending');assert.equal(evidence.trials[1].status,'hold');
  assert.deepEqual(evidence.profit_path.map(point=>point.game_id),['win','loss','no-reference']);
  assert.deepEqual(evidence.profit_path.map(point=>point.cumulative_profit_units),[1.5,.5,-.5]);assert.equal(evidence.max_drawdown_units,2);
  assert.deepEqual(evidence.price_shopping,{reference_book:'DraftKings',settled_selections:3,matched_games:2,missing_reference_games:1,selected_profit_units:.5,reference_profit_units:0,difference_units:.5});
  assert.ok(evidence.profit_path.every(point=>point.model_version==='policy-at-capture'));
});

test('closing comparisons require matching explicit closes and preserve the selected side',async t=>{
  const db=memory(t);await inputs(db);await captureBetting(db,bundle,date,{champion:baseline},now);
  const saved=JSON.parse(db.raw.prepare('SELECT payload FROM betting_decisions').get().payload);
  saved.decision={action:'paper_candidate',side:'away',odds:150,decimal_odds:2.5,stake:1,bookmaker:'FanDuel'};
  db.raw.prepare('UPDATE betting_decisions SET payload=?').run(JSON.stringify(saved));
  const close={game_id:'1',home_id:'1',away_id:'2',tipoff:game().tipoff_utc,closing:true,bookmaker:'DraftKings',home_moneyline:-150,away_moneyline:130,source_retrieved_at:iso(now+5*3600000)};
  await writeCache(db,'market-close:'+date+':1',close,close.source_retrieved_at);
  const view=await readBetting(db,date,date,now+6*3600000),comparison=view.games[0].closing_comparison;
  assert.equal(comparison.closing_odds,130);assert.equal(comparison.same_book,false);
  assert.ok(Math.abs(comparison.price_ratio_advantage-(2.5/2.3-1))<1e-12);
  assert.ok(Math.abs(comparison.closing_fair_expected_return-(2.5*((1/2.3)/(.6+1/2.3))-1))<1e-12);
  assert.equal(view.evidence.closing_coverage.matched_games,1);
  for(const change of [{closing:false},{home_id:'wrong'},{away_id:'wrong'},{game_id:'wrong'},
    {tipoff:iso(now+3600001)},{source_retrieved_at:iso(now)},{source_retrieved_at:iso(now+7*3600000)},{bookmaker:null},{away_moneyline:99}]) {
    await writeCache(db,'market-close:'+date+':1',{...close,...change},close.source_retrieved_at);
    assert.equal((await readBetting(db,date,date,now+6*3600000)).games[0].closing_comparison,null);
  }
});

test('settlement reads one slate and preserves final, schedule and latest observation priority',async t=>{
  const db=memory(t), key='2026-11-15';
  const game={home_id:'1',away_id:'2',game_date:key,completed:true,status:'STATUS_FINAL',home_score:95,away_score:91};
  for(let i=0;i<30;i++){
    const id=String(i);
    db.raw.prepare("INSERT INTO betting_decisions VALUES(?,?,?, ?,NULL,?)")
      .run(id,key,key,key,JSON.stringify({snapshot:game}));
    if(i<28)db.raw.prepare('INSERT INTO results VALUES(?,?,2026,?)').run(id,key,JSON.stringify(game));
    else for(const n of [0,1])db.raw.prepare('INSERT INTO observed_games VALUES(?,?,?,?,?,?,?,?,?)')
      .run('model'+n,id,key,key,'1','2',key+'T0'+n,'STATUS_FINAL',JSON.stringify({...game,home_score:90+n*6}));
  }
  await writeCache(db,'schedule:'+key,['0','28'].map(game_id=>({...game,game_id,home_score:84})),key);
  let reads=0;
  const counted={...db,prepare(sql){if(/^\s*(SELECT|WITH)/i.test(sql))reads++;return db.prepare(sql);}};
  await settleBetting(counted,Date.parse('2026-11-16'));
  assert.equal(reads,1);
  const rows=db.raw.prepare('SELECT game_id,payload FROM betting_settlements').all();
  assert.equal(rows.length,30);
  for(const row of rows)assert.equal(JSON.parse(row.payload).home_score, row.game_id==='28'?84:row.game_id==='29'?96:95);
});
