import {readCache,isFresh,writeCache,failCache} from './store.mjs';
import {readMoneylines} from './moneyline.mjs';
import {fitPolicy,policyProbability,selectMoneyline,evaluateTrial,usableSnapshot,pairedQuotes} from './betting-model.mjs';

export const BETTING_START='2026-11-13';
const STATE_KEY='betting:v1:state',DAY=86400000;
const seasonAt=now=>new Date(now).getUTCFullYear()-(new Date(now).getUTCMonth()<6?1:0);
const baseline={id:'market-baseline',status:'baseline',coefficients:{a:0,b:0},training_count:0,policy_version:'betting-v1'};
const initial=()=>({champion:baseline,latest:null,trial:null,last_fit_week:null,last_review:null});
const pass=reason=>({action:'pass',reason,stake:0});
const weekStart=now=>{
  const day=new Date(now);
  day.setUTCHours(0,0,0,0);
  day.setUTCDate(day.getUTCDate()-(day.getUTCDay()+6)%7);
  return day.toISOString();
};
const parse=value=>JSON.parse(value);
async function persistState(db,state,now,statements=[]) {
  const stamp=new Date(now).toISOString();
  await db.batch([...statements,db.prepare('INSERT INTO cache(key,payload,retrieved_at,attempted_at,error) VALUES(?,?,?,?,NULL) ON CONFLICT(key) DO UPDATE SET payload=excluded.payload,retrieved_at=excluded.retrieved_at,attempted_at=excluded.attempted_at,error=NULL')
    .bind(STATE_KEY,JSON.stringify(state),stamp,stamp)]);
}
function decimal(odds) {
  return Number.isInteger(odds)&&Math.abs(odds)>=100&&Math.abs(odds)<=100000?
    odds>0?1+odds/100:1+100/-odds:null;
}
function normalizeSnapshot(game,comparison,now) {
  const captured_at=new Date(now).toISOString();
  const fresh=value=>Number.isFinite(Date.parse(value))&&Date.parse(value)<=now&&now-Date.parse(value)<=600000;
  const quotes=Object.values(comparison?.quotes??{}).filter(quote=>
    quote&&quote.valid_until>now&&fresh(quote.retrieved_at)&&(quote.updated_at==null||fresh(quote.updated_at))&&
    decimal(quote.home.odds)&&decimal(quote.away.odds)).map(quote=>({
      bookmaker:quote.bookmaker,home_odds:quote.home.odds,away_odds:quote.away.odds,
      retrieved_at:quote.retrieved_at,updated_at:quote.updated_at,source_url:quote.source_url
    }));
  const market=quotes.map(quote=>{
    const home=1/decimal(quote.home_odds),away=1/decimal(quote.away_odds);
    return home/(home+away);
  });
  const snapshot={game_id:game.game_id,game_date:game.game_date,tipoff:game.tipoff_utc,captured_at,
    home_id:game.home_id,away_id:game.away_id,home:game.home_team,away:game.away_team,
    darko_probability:comparison?.probability??null,market_probability:market.length?market.reduce((a,b)=>a+b,0)/market.length:null,
    has_minute_assumptions:!!comparison?.minute_assumptions?.length,quotes,
    forecast_family:'darko_rotation_preview_v1',forecast_inputs:comparison?.input_source??null};
  snapshot.eligible=usableSnapshot(snapshot);
  return snapshot;
}

export async function settleBetting(db,now=Date.now()) {
  // Resolve the same ordered sources in one statement. Never join multiple observations per game.
  const pending=await db.prepare(`
    WITH pending AS (
      SELECT d.*, r.payload AS final_result
      FROM betting_decisions d
      LEFT JOIN betting_settlements s USING(game_id)
      LEFT JOIN results r USING(game_id)
      WHERE s.game_id IS NULL AND d.tipoff<?
    ), observed AS (
      SELECT o.game_id, o.result,
        ROW_NUMBER() OVER (PARTITION BY o.game_id ORDER BY o.last_seen_at DESC) AS recency
      FROM observed_games o JOIN pending p USING(game_id)
      WHERE p.final_result IS NULL AND o.result IS NOT NULL
    )
    SELECT p.*, c.payload AS schedule_json, o.result AS observed_result
    FROM pending p
    LEFT JOIN cache c ON c.key='schedule:'||p.game_date AND p.final_result IS NULL
    LEFT JOIN observed o ON o.game_id=p.game_id AND o.recency=1`).bind(new Date(now).toISOString()).all();
  const schedules=new Map();
  for(const row of pending.results) {
    const saved=parse(row.payload),snapshot=saved.snapshot;
    if(!row.final_result && !schedules.has(row.game_date)){
      let games;
      try { games=parse(row.schedule_json); } catch { /* Ignore malformed cache as readCache does. */ }
      schedules.set(row.game_date,Array.isArray(games)?games:[]);
    }
    const game=row.final_result?parse(row.final_result):schedules.get(row.game_date).find(game=>game.game_id===row.game_id)
      ??(row.observed_result?parse(row.observed_result):null);
    if(!game||game.home_id!==snapshot.home_id||game.away_id!==snapshot.away_id) continue;
    let status=null,home_won=null;
    if(['STATUS_CANCELED','STATUS_POSTPONED'].includes(game.status)||game.game_date!==row.game_date) status='void';
    else if(game.completed===true&&game.status==='STATUS_FINAL'&&
      Number.isInteger(game.home_score)&&Number.isInteger(game.away_score)&&
      game.home_score>0&&game.away_score>0&&game.home_score!==game.away_score) {
      status='final';home_won=Number(game.home_score>game.away_score);
    }
    if(!status) continue;
    await db.prepare('INSERT OR IGNORE INTO betting_settlements(game_id,settled_at,status,payload) VALUES(?,?,?,?)')
      .bind(row.game_id,new Date(now).toISOString(),status,JSON.stringify({home_won,home_score:game.home_score??null,
        away_score:game.away_score??null,source:'ESPN',reason:status==='void'?'Game canceled, postponed or moved to another date.':null})).run();
  }
}

export async function advanceBetting(db,now=Date.now()) {
  let state=(await readCache(db,STATE_KEY))?.data??initial();
  const statements=[],season=seasonAt(now),seasonStart=season+'-07-01';
  const stamp=new Date(now).toISOString(),week=weekStart(now);
  if(state.season!==undefined&&state.season!==season) {
    if(state.trial) statements.push(db.prepare('UPDATE betting_trials SET evaluation=? WHERE id=? AND evaluation IS NULL')
      .bind(JSON.stringify({status:'hold',reason:'Season ended; current-season learning restarts.',reviewed_at:stamp}),state.trial.id));
    state=initial();
  }
  state.season=season;
  if(state.last_fit_week!==week) {
    const cutoff=seasonAt(Date.parse(week))===season?week:seasonStart+'T00:00:00.000Z';
    const rows=await db.prepare('SELECT d.payload,s.settled_at,s.payload AS result FROM betting_decisions d JOIN betting_settlements s USING(game_id) WHERE s.status=? AND s.settled_at<? AND d.game_date>=? ORDER BY d.captured_at,d.game_id')
      .bind('final',cutoff,seasonStart).all();
    const records=rows.results.map(row=>({...parse(row.payload).snapshot,...parse(row.result),settled_at:row.settled_at}));
    const model={...fitPolicy(records,cutoff),id:'betting-v1:'+season+':'+week};
    statements.push(db.prepare('INSERT OR IGNORE INTO betting_models(id,created_at,payload) VALUES(?,?,?)')
      .bind(model.id,stamp,JSON.stringify(model)));
    state.last_fit_week=week;
    state.training_reason=model.reason;
    if(model.status==='ready') state.latest=model;
  }
  if(state.trial&&now>=Date.parse(state.trial.review_at)) {
    const rows=await db.prepare('SELECT d.payload,s.settled_at,s.status,s.payload AS result FROM betting_decisions d LEFT JOIN betting_settlements s USING(game_id) WHERE d.trial_id=? ORDER BY d.captured_at,d.game_id')
      .bind(state.trial.id).all();
    const comparable=rows.results.map(row=>{
      const saved=parse(row.payload),result=row.result?parse(row.result):{};
      return {...saved.snapshot,...result,settled_at:row.settled_at,voided:row.status==='void',
        champion_probability:saved.champion_probability,challenger_probability:saved.challenger_probability,
        champion_decision:saved.decision,challenger_decision:saved.challenger_decision};
    }).filter(row=>Number.isFinite(row.champion_probability)&&Number.isFinite(row.challenger_probability));
    const review=evaluateTrial(state.trial,comparable,stamp);
    if(review.status!=='pending') {
      if(review.status==='promote') state.champion=state.trial.challenger;
      state.last_review={...review,trial_id:state.trial.id,reviewed_at:stamp};
      statements.push(db.prepare('UPDATE betting_trials SET evaluation=? WHERE id=? AND evaluation IS NULL')
        .bind(JSON.stringify(state.last_review),state.trial.id));
      state.trial=null;
    }
  }
  if(!state.trial&&state.latest&&state.latest.id!==state.champion.id) {
    const trial={id:'trial:'+stamp,start_at:stamp,end_at:new Date(now+28*DAY).toISOString(),
      review_at:new Date(now+30*DAY).toISOString(),champion:state.champion,challenger:state.latest};
    state.trial=trial;
    statements.push(db.prepare('INSERT INTO betting_trials(id,start_at,end_at,review_at,payload) VALUES(?,?,?,?,?)')
      .bind(trial.id,trial.start_at,trial.end_at,trial.review_at,JSON.stringify(trial)));
  }
  await persistState(db,state,now,statements);
  return state;
}

export async function captureBetting(db,bundle,date,state,now=Date.now()) {
  const started=Date.now(),observed=()=>now+Math.max(0,Date.now()-started);
  const schedule=await readCache(db,'schedule:'+date);
  if(!isFresh(schedule,600,observed())) return;
  const previous=await db.prepare('SELECT game_id FROM betting_decisions WHERE game_date=?').bind(date).all();
  const savedIds=new Set(previous.results.map(row=>row.game_id));
  const readyAt=observed();
  const due=(schedule.data??[]).filter(game=>!savedIds.has(game.game_id)&&Date.parse(game.tipoff_utc)-readyAt<=3600000);
  if(!due.length) return;
  const comparisons=due.some(game=>Date.parse(game.tipoff_utc)-readyAt>=3300000)?await readMoneylines(db,bundle,date,observed()):{games:[]};
  for(const game of due) {
    if(game.game_date!==date||date<BETTING_START||game.season_type!==2||game.cup_final!==false) continue;
    const captured=observed(),remaining=Date.parse(game.tipoff_utc)-captured;
    if(!Number.isFinite(remaining)||remaining>3600000) continue;
    const onTime=remaining>=3300000&&game.status==='STATUS_SCHEDULED'&&game.completed===false;
    const comparison=onTime?comparisons.games.find(row=>row.game_id===game.game_id):null;
    const snapshot=normalizeSnapshot(game,comparison,captured);
    const trial=state.trial&&captured>=Date.parse(state.trial.start_at)&&captured<Date.parse(state.trial.end_at)?state.trial:null;
    const decision=onTime?selectMoneyline(snapshot,state.champion):pass('The one-hour pregame capture window was missed.');
    const challenger_decision=trial&&onTime?selectMoneyline(snapshot,trial.challenger):null;
    const saved={snapshot,decision,challenger_decision,model_version:state.champion.id,
      champion_probability:onTime&&snapshot.eligible?policyProbability(snapshot,state.champion):null,
      challenger_probability:trial&&onTime&&snapshot.eligible?policyProbability(snapshot,trial.challenger):null};
    const sourceTimes=[schedule.retrieved_at,snapshot.captured_at,...snapshot.quotes.flatMap(quote=>[quote.retrieved_at,...(quote.updated_at?[quote.updated_at]:[])])];
    const validUntil=Math.min(Date.parse(schedule.retrieved_at)+600000,
      snapshot.eligible?comparison.valid_until:Infinity,
      ...snapshot.quotes.flatMap(quote=>[Date.parse(quote.retrieved_at)+600000,...(quote.updated_at?[Date.parse(quote.updated_at)+600000]:[])]),
      trial?Date.parse(trial.end_at):Infinity);
    // The database clock prevents a delayed write from backdating an eligible observation.
    const result=await db.prepare(`WITH clock AS (SELECT julianday('now') AS time,strftime('%Y-%m-%dT%H:%M:%fZ','now') AS captured)
      INSERT OR IGNORE INTO betting_decisions(game_id,game_date,tipoff,captured_at,trial_id,payload)
      SELECT ?,?,?,captured,?,json_set(?,'$.snapshot.captured_at',captured) FROM clock
      WHERE time>=julianday(?)-60.0/1440 AND (?=0 OR (time<=julianday(?)-55.0/1440
        AND time<julianday(?) AND NOT EXISTS(
          SELECT 1 FROM json_each(?) WHERE julianday(value) IS NULL OR julianday(value)>clock.time)))`)
      .bind(game.game_id,date,game.tipoff_utc,trial?.id??null,JSON.stringify(saved),game.tipoff_utc,
        Number(onTime),game.tipoff_utc,new Date(validUntil).toISOString(),JSON.stringify(sourceTimes)).run();
    if(!result.meta.changes) {
      const missed={snapshot:normalizeSnapshot(game,null,observed()),
        decision:pass('The capture window or input validity elapsed before the database save.'),
        challenger_decision:null,model_version:state.champion.id,champion_probability:null,challenger_probability:null};
      await db.prepare(`INSERT OR IGNORE INTO betting_decisions(game_id,game_date,tipoff,captured_at,trial_id,payload)
        SELECT ?,?,?,strftime('%Y-%m-%dT%H:%M:%fZ','now'),NULL,
          json_set(?,'$.snapshot.captured_at',strftime('%Y-%m-%dT%H:%M:%fZ','now'))
        WHERE julianday('now')>=julianday(?)-60.0/1440`)
        .bind(game.game_id,date,game.tipoff_utc,JSON.stringify(missed),game.tipoff_utc).run();
    }
  }
}

export async function refreshBetting(db,bundle,date,now=Date.now()) {
  const started=Date.now();
  const lease=await db.prepare('INSERT INTO refresh_locks(key,expires_at) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET expires_at=excluded.expires_at WHERE refresh_locks.expires_at<?')
    .bind('betting:v1',now+120000,now).run();
  if(!lease.meta.changes) return;
  try {
    let state=(await readCache(db,STATE_KEY))?.data??initial();
    const warnings=[];
    try {await settleBetting(db,now);} catch(error) {warnings.push('results');console.error('Paper settlement failed:',error.message);}
    try {state=await advanceBetting(db,now);} catch(error) {warnings.push('training');console.error('Paper training retained the prior policy:',error.message);}
    try {await captureBetting(db,bundle,date,state,now+Math.max(0,Date.now()-started));} catch(error) {warnings.push('capture');console.error('Paper capture failed:',error.message);}
    if(warnings.length) await failCache(db,'betting:v1:health','Could not update '+warnings.join(', '),new Date(now).toISOString());
    else await writeCache(db,'betting:v1:health',{ok:true},new Date(now).toISOString());
    return {warnings};
  } finally {await db.prepare('DELETE FROM refresh_locks WHERE key=?').bind('betting:v1').run();}
}

function graded(decision,row) {
  if(!row) return {status:'pending',profit_units:null};
  if(row.status==='void') return {status:'void',profit_units:0};
  if(decision?.action!=='paper_candidate') return {status:'not_selected',profit_units:0};
  const result=parse(row.result),won=(decision.side==='home')===Boolean(result.home_won);
  return {status:won?'won':'lost',profit_units:won?decision.decimal_odds-1:-1};
}
function bettingCoverage(schedule,rows,date,now) {
  const known=new Map((Array.isArray(schedule?.data)?schedule.data:[])
    .filter(game=>game.game_date===date&&game.season_type===2&&game.cup_final===false)
    .map(game=>[game.game_id,game]));
  const recorded=new Map(rows.filter(row=>row.game_date===date).map(row=>[row.game_id,row]));
  const failures={missing_record:0,not_yet_due:0,missing_after_window:0,outside_capture_window:0,
    missing_darko:0,minute_assumptions:0,fewer_than_two_fresh_books:0,invalid_snapshot:0};
  const counts={recorded_games:recorded.size,on_time_games:0,darko_games:0,paired_books_games:0,
    eligible_games:0,settled_eligible_games:0};
  for(const [id,game] of known) if(!recorded.has(id)) {
    failures.missing_record++;
    const remaining=Date.parse(game.tipoff_utc)-now;
    if(Number.isFinite(remaining)&&remaining>3600000) failures.not_yet_due++;
    else if(Number.isFinite(remaining)&&remaining<3300000) failures.missing_after_window++;
  }
  for(const row of recorded.values()) {
    const snapshot=parse(row.payload).snapshot,remaining=Date.parse(snapshot.tipoff)-Date.parse(snapshot.captured_at);
    const onTime=Number.isFinite(remaining)&&remaining>=3300000&&remaining<=3600000;
    const darko=Number.isFinite(snapshot.darko_probability)&&snapshot.darko_probability>0&&snapshot.darko_probability<1;
    const books=pairedQuotes(snapshot).length>=2,eligible=onTime&&usableSnapshot(snapshot);
    if(onTime) counts.on_time_games++; else failures.outside_capture_window++;
    if(darko) counts.darko_games++; else failures.missing_darko++;
    if(books) counts.paired_books_games++; else failures.fewer_than_two_fresh_books++;
    if(snapshot.has_minute_assumptions===true) failures.minute_assumptions++;
    if(!usableSnapshot(snapshot)) failures.invalid_snapshot++;
    if(eligible) {
      counts.eligible_games++;
      const result=row.result?parse(row.result):null;
      if(row.status==='final'&&[0,1].includes(result?.home_won)&&
        Date.parse(row.settled_at)>Date.parse(snapshot.tipoff)&&Date.parse(row.settled_at)<=now) counts.settled_eligible_games++;
    }
  }
  return {date,scope:'Known regular-season games and saved betting decisions for this date',
    schedule_available:Array.isArray(schedule?.data),known_schedule_games:Array.isArray(schedule?.data)?known.size:null,
    schedule_retrieved_at:schedule?.retrieved_at??null,schedule_attempted_at:schedule?.attempted_at??null,
    schedule_update_delayed:!!schedule?.error,...counts,
    recorded_outside_schedule:Array.isArray(schedule?.data)?[...recorded.keys()].filter(id=>!known.has(id)).length:null,
    overlapping_failures:failures,note:'Counts overlap; this is not a shrinking funnel. Missing records do not establish why collection was missed.'};
}

const finite=value=>Number.isFinite(value)?value:null;
function trialSummary(row) {
  const trial=parse(row.payload),review=row.evaluation?parse(row.evaluation):null;
  const policy=value=>({id:value?.id??null,training_count:finite(value?.training_count),training_cutoff:value?.training_cutoff??null});
  const metrics=value=>value?Object.fromEntries(['games','log_loss','brier','selections','profit','yield'].map(key=>[key,finite(value[key])])):null;
  return {id:row.id,start_at:row.start_at,end_at:row.end_at,review_at:row.review_at,
    status:review?.status??'pending',reason:review?.reason??'The locked test has not been reviewed.',reviewed_at:review?.reviewed_at??null,
    champion:policy(trial.champion),challenger:policy(trial.challenger),
    counts:review?.counts?Object.fromEntries(['games','unsettled','voided'].map(key=>[key,finite(review.counts[key])])):null,
    champion_metrics:metrics(review?.champion_metrics),challenger_metrics:metrics(review?.challenger_metrics),market_metrics:metrics(review?.market_metrics)};
}
function closingComparison(saved,close,now) {
  const {snapshot,decision}=saved,tip=Date.parse(snapshot.tipoff),retrieved=Date.parse(close?.source_retrieved_at);
  if(decision.action!=='paper_candidate'||!['home','away'].includes(decision.side)||!close||close.closing!==true||
    close.game_id!==snapshot.game_id||close.home_id!==snapshot.home_id||close.away_id!==snapshot.away_id||
    !Number.isFinite(tip)||Date.parse(close.tipoff)!==tip||!Number.isFinite(retrieved)||retrieved<tip||retrieved>now||
    close.bookmaker!=='DraftKings'||!decimal(close.home_moneyline)||!decimal(close.away_moneyline)||!decimal(decision.odds)) return null;
  const home=1/decimal(close.home_moneyline),away=1/decimal(close.away_moneyline);
  const fair=(decision.side==='home'?home:away)/(home+away),price=close[decision.side+'_moneyline'];
  return {reference_book:close.bookmaker,same_book:decision.bookmaker===close.bookmaker,side:decision.side,
    saved_odds:decision.odds,closing_odds:price,closing_fair_probability:fair,
    price_ratio_advantage:decimal(decision.odds)/decimal(price)-1,
    closing_fair_expected_return:decimal(decision.odds)*fair-1,source_retrieved_at:close.source_retrieved_at};
}
function bettingEvidence(rows,trials,closes,now) {
  const selected=rows.map(row=>({row,saved:parse(row.payload)})).filter(({saved})=>saved.decision.action==='paper_candidate');
  const path=[],shopping={reference_book:'DraftKings',settled_selections:0,matched_games:0,missing_reference_games:0,
    selected_profit_units:0,reference_profit_units:0,difference_units:0};
  let cumulative=0,peak=0,maxDrawdown=0,closingCount=0;
  for(const {row,saved} of [...selected].sort((a,b)=>(a.row.settled_at??'').localeCompare(b.row.settled_at??'')||a.row.game_id.localeCompare(b.row.game_id))) {
    if(closingComparison(saved,closes.get(`market-close:${row.game_date}:${row.game_id}`),now)) closingCount++;
    const result=graded(saved.decision,row.status?row:null);
    if(!['won','lost'].includes(result.status)) continue;
    cumulative+=result.profit_units;peak=Math.max(peak,cumulative);const drawdown=peak-cumulative;maxDrawdown=Math.max(maxDrawdown,drawdown);
    path.push({game_id:row.game_id,game_date:row.game_date,home:saved.snapshot.home,away:saved.snapshot.away,settled_at:row.settled_at,model_version:saved.model_version,
      profit_units:result.profit_units,cumulative_profit_units:cumulative,drawdown_units:drawdown});
    shopping.settled_selections++;
    const reference=pairedQuotes(saved.snapshot).find(quote=>quote.bookmaker==='DraftKings');
    if(!reference) {shopping.missing_reference_games++;continue;}
    const price=reference[saved.decision.side+'_decimal'];
    if(!Number.isFinite(price)) {shopping.missing_reference_games++;continue;}
    shopping.matched_games++;shopping.selected_profit_units+=result.profit_units;
    shopping.reference_profit_units+=result.status==='won'?price-1:-1;
  }
  shopping.difference_units=shopping.selected_profit_units-shopping.reference_profit_units;
  return {scope:'All saved decisions, using the policy active at capture. One unit per selection; pending and void selections excluded from profit.',
    trials:trials.map(trialSummary),profit_path:path,max_drawdown_units:path.length?maxDrawdown:null,price_shopping:shopping,
    closing_coverage:{selected_games:selected.length,matched_games:closingCount,missing_games:selected.length-closingCount}};
}

export async function readBetting(db,date,today,now=Date.now()) {
  const state=(await readCache(db,STATE_KEY))?.data??initial();
  const health=await readCache(db,'betting:v1:health');
  const schedule=await readCache(db,'schedule:'+date);
  const [trialRows,closeRows]=await Promise.all([
    db.prepare('SELECT id,start_at,end_at,review_at,payload,evaluation FROM betting_trials ORDER BY start_at,id').all(),
    db.prepare('SELECT key,payload FROM cache WHERE key LIKE ? AND payload IS NOT NULL').bind('market-close:%').all()
  ]);
  const closes=new Map();
  for(const row of closeRows.results) {
    try {closes.set(row.key,parse(row.payload));} catch { /* An unreadable close stays unavailable without hiding the saved ledger. */ }
  }
  const rows=await db.prepare('SELECT d.*,s.settled_at,s.status,s.payload AS result FROM betting_decisions d LEFT JOIN betting_settlements s USING(game_id) ORDER BY d.game_date DESC,d.tipoff,d.game_id').all();
  const summary={selections:0,settled:0,wins:0,losses:0,voids:0,profit_units:0,staked_units:0,yield:null,pending:0};
  const games=[];let training_games=0;
  for(const row of rows.results) {
    const saved=parse(row.payload),settlement=graded(saved.decision,row.status?row:null);
    if(row.status==='final'&&saved.snapshot.eligible&&row.game_date>=seasonAt(now)+'-07-01') training_games++;
    if(saved.decision.action==='paper_candidate') {
      summary.selections++;
      if(settlement.status==='pending') summary.pending++;
      else if(settlement.status==='void') summary.voids++;
      else {
        summary.settled++;summary.staked_units++;summary.profit_units+=settlement.profit_units;
        summary[settlement.status==='won'?'wins':'losses']++;
      }
    }
    if(row.game_date===date) games.push({...saved.snapshot,decision:saved.decision,
      settlement,model_version:saved.model_version,closing_comparison:closingComparison(saved,closes.get(`market-close:${row.game_date}:${row.game_id}`),now)});
  }
  if(summary.staked_units) summary.yield=summary.profit_units/summary.staked_units;
  return {date,today,start_date:BETTING_START,server_time:new Date(now).toISOString(),summary,games,
    coverage:{...bettingCoverage(schedule,rows.results,date,now),collection_last_success_at:health?.retrieved_at??null,collection_last_attempt_at:health?.attempted_at??null},
    evidence:bettingEvidence(rows.results,trialRows.results,closes,now),
    learning:{phase:state.champion.status==='ready'?'active':state.trial?'evaluating':'collecting',
      training_games,minimum_training_games:200,reason:health?.error?'Some updates are delayed; saved decisions and the prior policy are retained.':state.training_reason??null,model_version:state.champion.id,
      trained_at:state.champion.training_cutoff??null,trial_ends_at:state.trial?.end_at??null,
      trial_review_at:state.trial?.review_at??null,last_review:state.last_review},
    policy:{unit:'one paper unit',capture_minutes_before_tipoff:60,capture_window_minutes:5,training:'weekly',
      evaluation_days:28,minimum_expected_return:0.03,decimal_odds_range:[1.2,5],execution_verified:false}};
}
