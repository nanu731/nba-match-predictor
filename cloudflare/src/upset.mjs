import {readCache,isFresh} from './store.mjs';
import {SAVED_FORECAST_START as ARCHIVE_START,REGULAR_SEASON_END,readArchive} from './archive.mjs';
import {darkoPrediction,reportedMedicalOuts} from './lineup.mjs';
import {fairProbability} from './vegas.mjs';
import {timestamp,validDate} from './feeds.mjs';

export const UPSET_PROTOCOL='upset-watch-v1';
const minute=60000;
const stamp=value=>Number.isFinite(Date.parse(value))?Date.parse(value):NaN;
const probability=value=>Number.isFinite(value)&&value>=0&&value<=1;
const identity=game=>`${game.game_date}:${game.game_id}:${game.tipoff_utc}`;
const regular=game=>game.season_type===2&&game.cup_final===false&&game.game_date>=ARCHIVE_START&&game.game_date<=REGULAR_SEASON_END;
const active=game=>game.status==='STATUS_SCHEDULED'&&game.completed===false;
const inWindow=(game,now)=>now>=stamp(game.tipoff_utc)-60*minute&&now<=stamp(game.tipoff_utc)-50*minute;
const same=(saved,game)=>saved?.home_id===game.home_id&&saved.away_id===game.away_id&&saved.tipoff===game.tipoff_utc;

function recentForm(game,state,ready) {
  if(!ready||state.cached.data.date!==game.game_date) return {available:false,reason:'Verified current results within 20 minutes are unavailable.'};
  const history=state.cached.data.today;
  const season=Number(game.game_date.slice(0,4))-(Number(game.game_date.slice(5,7))<7?1:0);
  if(history?.season!==season||!validDate(history?.last_date)||history.last_date>=game.game_date)
    return {available:false,reason:'Verified same-season results strictly before this game date are unavailable.'};
  const home=history.teams?.[game.home_id],away=history.teams?.[game.away_id];
  if(![home,away].every(team=>Number.isInteger(team?.current_n)&&team.current_n>=5&&
    Array.isArray(team.margins)&&team.margins.length===Math.min(10,team.current_n)&&team.margins.every(Number.isFinite)))
    return {available:false,reason:'Each team needs at least five earlier same-season completed games with verified scoring margins.'};
  const mean=team=>team.margins.reduce((sum,value)=>sum+value,0)/team.margins.length;
  return {available:true,home_margin:mean(home),away_margin:mean(away),home_games:home.margins.length,
    away_games:away.margins.length,observed_at:state.cached.retrieved_at,inputs_through:history.last_date};
}

// Probabilities keep their original home-team orientation; the market fixes the underdog once.
export function upsetCandidate(bundle,game,schedule,darko,team,now=Date.now(),availability=null,includeContext=true) {
  const tip=stamp(game.tipoff_utc);
  if(!regular(game)) return {reason:'This game is outside the 2026–27 regular-season collection dates.'};
  if(!active(game)||!(tip>now)) return {reason:'This game has started, finished, or is no longer scheduled.'};
  if(typeof game.neutral_site!=='boolean') return {reason:'Venue is unconfirmed.'};
  if(!isFresh(schedule,600,now)) return {reason:'The schedule or sportsbook odds are out of date. Refresh to check again.'};
  if(game.market?.bookmaker!=='DraftKings') return {reason:'Paired DraftKings full-game moneylines are unavailable.'};
  let q;
  try {q=fairProbability(game.market.home_moneyline,game.market.away_moneyline);}
  catch {return {reason:'Paired DraftKings full-game moneylines are unavailable.'};}
  if(q===.5) return {reason:'The paired market prices are tied; there is no underdog.'};
  const prediction=darkoPrediction(bundle,game,darko,now);
  if(!prediction.available||!probability(prediction.probability)) return {reason:prediction.reason??'A current DARKO estimate is unavailable.'};
  const row=darko.data.games.find(row=>row.game_id===game.game_id);
  const rawSource={...darko.data,...row.source};
  if(!timestamp(rawSource.ratings_acquired_at)||stamp(rawSource.ratings_acquired_at)>now)
    return {reason:'We could not verify when the DARKO inputs were collected.'};
  const sources={schedule_retrieved_at:schedule.retrieved_at,market_retrieved_at:schedule.retrieved_at,
    darko:{retrieved_at:darko.retrieved_at,observed_at:row.source?.observed_at??darko.retrieved_at,...prediction.input_source,
      source_sha256:typeof rawSource.source_sha256==='string'&&/^[a-f0-9]{64}$/i.test(rawSource.source_sha256)?rawSource.source_sha256:null},team:null};
  const required=[schedule.retrieved_at,darko.retrieved_at,sources.darko.observed_at,
    prediction.input_source.ratings_retrieved_at,prediction.input_source.ratings_as_of,prediction.input_source.rotation_as_of];
  if(required.some(value=>!Number.isFinite(stamp(value))||stamp(value)>now))
    return {reason:'We could not verify when the DARKO inputs were collected.'};
  let until=Math.min(stamp(schedule.retrieved_at)+10*minute,stamp(darko.retrieved_at)+24*60*minute,prediction.valid_until);
  let forecastUntil=until;
  let original=null,teamReason=team?.state?.reason??'The original Team estimate was unavailable at this observation.';
  const context=[game.neutral_site?'The game is at a neutral venue.':`The underdog is the ${q<.5?'home':'away'} team.`];
  const state=team?.state, times=state?.cached?.data?.source_times;
  const teamTimes=[state?.cached?.retrieved_at,times?.standings,times?.results];
  const teamReady=state?.ready&&isFresh(state.cached,1200,now)&&teamTimes.every(value=>Number.isFinite(stamp(value))&&stamp(value)<=now&&now-stamp(value)<=20*minute);
  const omittedReason='Optional pregame context expired or could not be verified at save; omitted.';
  const form=includeContext?recentForm(game,state,teamReady):{available:false,reason:omittedReason};
  const reports=reportedMedicalOuts(game,includeContext?availability:null,now);
  const medical={available:reports.available,source:'Sleeper',observed_at:reports.observed_at,
    report_published_at:null,coverage:'unknown',...(reports.available?{valid_until:new Date(reports.valid_until).toISOString()}:
      {reason:includeContext?reports.reason:omittedReason}),
    ...Object.fromEntries(['home','away'].map(side=>[side,{count:reports[side].length,
      reports:reports[side].map(row=>({athlete:row.athlete,news_updated_at:row.news_updated_at}))}]))};
  if(form.available) {
    form.valid_until=new Date(Math.min(...teamTimes.map(value=>stamp(value)+20*minute))).toISOString();
    sources.form={state_retrieved_at:state.cached.retrieved_at,...times};
    required.push(...teamTimes);
    until=Math.min(until,stamp(form.valid_until));
  }
  if(reports.available) {
    const news=[...reports.home,...reports.away].map(row=>row.news_updated_at);
    sources.availability={retrieved_at:reports.observed_at,news_updated_at:news};
    required.push(reports.observed_at,...news);
    until=Math.min(until,reports.valid_until);
  }
  if(teamReady&&team.infer) {
    let result;
    try {result=team.infer(game,now);}
    catch {result={available:false,reason:'The original Team estimate could not be produced at this observation.'};}
    if(result?.available&&probability(result.probability)) {
      original=result.probability;
      sources.team={state_retrieved_at:state.cached.retrieved_at,...times,model_key:state.cached.data.model_key};
      required.push(...teamTimes);
      until=Math.min(until,...teamTimes.map(value=>stamp(value)+20*minute));
      forecastUntil=Math.min(forecastUntil,...teamTimes.map(value=>stamp(value)+20*minute));
      const direction=q<.5?1:-1;
      const supporting=(result.drivers??[]).filter(row=>typeof row.signal==='string'&&Number.isFinite(row.contribution)&&row.contribution*direction>0)
        .sort((a,b)=>direction*(b.contribution-a.contribution))[0];
      if(supporting) context.unshift(`Original Team model: ${supporting.signal} is its strongest contribution supporting the underdog.`);
    } else teamReason=result?.reason??teamReason;
  }
  return {snapshot:{protocol:UPSET_PROTOCOL,issued_at:new Date(now).toISOString(),game_id:game.game_id,
    tipoff:game.tipoff_utc,home_id:game.home_id,away_id:game.away_id,underdog_side:q<.5?'home':'away',
    market_probability:q,darko_probability:prediction.probability,team_probability:original,
    team_unavailable_reason:original===null?teamReason:null,
    bookmaker:'DraftKings',home_moneyline:game.market.home_moneyline,away_moneyline:game.market.away_moneyline,
    source_retrieved_at:schedule.retrieved_at,quote_time:null,
    source_url:`https://www.espn.com/nba/game/_/gameId/${game.game_id}`,
    model_ids:{team:original===null?null:bundle.win.model_id,darko:prediction.model_id},
    model_artifacts:bundle.identities??null,sources,context,
    evidence_version:'pregame-context-v1',evidence:{form,availability:medical}},
    source_times:required,valid_until:new Date(until).toISOString(),forecast_valid_until:new Date(forecastUntil).toISOString()};
}

async function saveEnrollment(db,game,reason,observed) {
  const at=new Date(observed).toISOString();
  // Merge inside one statement so concurrent jobs cannot replace another observation or the first identity.
  await db.prepare(`WITH incoming AS (SELECT ? AS key,? AS game,? AS at,? AS reason,? AS during_window),
    merged AS (SELECT incoming.*,cache.payload AS previous,CASE WHEN cache.payload IS NOT NULL AND
      (json_extract(cache.payload,'$.game.home_id')!=json_extract(incoming.game,'$.home_id') OR
       json_extract(cache.payload,'$.game.away_id')!=json_extract(incoming.game,'$.away_id'))
      THEN 1 ELSE 0 END AS conflict FROM incoming LEFT JOIN cache ON cache.key=incoming.key),
    observation AS (SELECT *,CASE WHEN conflict THEN 'The enrolled game team identity changed; the original enrollment is retained.'
      ELSE reason END AS actual_reason FROM merged)
    INSERT INTO cache(key,payload,retrieved_at,attempted_at,error)
    SELECT key,json_object('game',json(CASE WHEN conflict THEN json_extract(previous,'$.game') ELSE game END),
      'identity_conflict',json(CASE WHEN conflict THEN 'true' ELSE 'false' END),
      'first_seen_at',coalesce(json_extract(previous,'$.first_seen_at'),at),'last_seen_at',at,'reason',actual_reason,
      'observations',json(CASE WHEN during_window THEN json_insert(coalesce(json_extract(previous,'$.observations'),'[]'),
        '$[#]',json_object('at',at,'tipoff',json_extract(game,'$.tipoff_utc'),'reason',actual_reason))
        ELSE coalesce(json_extract(previous,'$.observations'),'[]') END)),at,at,NULL FROM observation WHERE 1
    ON CONFLICT(key) DO UPDATE SET payload=excluded.payload,retrieved_at=excluded.retrieved_at,
      attempted_at=excluded.attempted_at,error=NULL`)
    .bind(`upset-enrollment:${game.game_date}:${game.game_id}`,JSON.stringify(game),at,reason,Number(inWindow(game,observed))).run();
  return readCache(db,`upset-enrollment:${game.game_date}:${game.game_id}`);
}

export async function recordUpsets(db,bundle,schedule,darko,team,now=Date.now(),availability=null) {
  const started=Date.now();
  const future=(schedule?.data??[]).filter(game=>regular(game)&&active(game)&&stamp(game.tipoff_utc)>now);
  if(future.length) await db.prepare(`INSERT OR IGNORE INTO cache(key,payload,retrieved_at,attempted_at,error)
    SELECT 'upset-study:v1',json_object('protocol',?,'started_at',strftime('%Y-%m-%dT%H:%M:%fZ','now')),
      strftime('%Y-%m-%dT%H:%M:%fZ','now'),strftime('%Y-%m-%dT%H:%M:%fZ','now'),NULL
    WHERE EXISTS(SELECT 1 FROM json_each(?) WHERE julianday(value)>julianday('now'))`)
    .bind(UPSET_PROTOCOL,JSON.stringify(future.map(game=>game.tipoff_utc))).run();
  const study=await readCache(db,'upset-study:v1');
  for(const game of schedule?.data??[]) {
    if(!regular(game)) continue;
    const observed=now+Math.max(0,Date.now()-started);
    const candidate=upsetCandidate(bundle,game,schedule,darko,team,observed,availability);
    const phase=observed<stamp(game.tipoff_utc)-60*minute?'Before the 60–50 minute capture window.':
      observed>stamp(game.tipoff_utc)-50*minute?'No snapshot was saved in the 60–50 minute capture window.':null;
    const reason=candidate.reason??phase??'Eligible for capture.';
    const enrolled=await saveEnrollment(db,game,reason,observed);
    if(!candidate.snapshot||!inWindow(game,observed)||enrolled.data.identity_conflict||
      !(stamp(game.tipoff_utc)-50*minute>=stamp(study?.data?.started_at))) continue;
    // The database clock closes the race between inference and persistence; the first valid row wins.
    const persist=candidate=>db.prepare(`WITH clock AS (SELECT julianday('now') AS time,strftime('%Y-%m-%dT%H:%M:%fZ','now') AS issued)
      INSERT OR IGNORE INTO cache(key,payload,retrieved_at,attempted_at,error)
      SELECT ?,json_set(?,'$.issued_at',issued),issued,issued,NULL FROM clock
      WHERE time>=julianday(?)-60.0/1440 AND time<=julianday(?)-50.0/1440
      AND time<=julianday(?) AND time>=julianday(?) AND NOT EXISTS(
        SELECT 1 FROM json_each(?) WHERE julianday(value) IS NULL OR julianday(value)>clock.time)
      AND EXISTS(SELECT 1 FROM cache WHERE key=? AND json_extract(payload,'$.game.home_id')=?
        AND json_extract(payload,'$.game.away_id')=? AND json_extract(payload,'$.identity_conflict')=0)`)
      .bind(`upset-snapshot:${identity(game)}`,JSON.stringify(candidate.snapshot),game.tipoff_utc,game.tipoff_utc,
        candidate.valid_until,study.data.started_at,JSON.stringify(candidate.source_times),
        `upset-enrollment:${game.game_date}:${game.game_id}`,game.home_id,game.away_id).run();
    let result=await persist(candidate);
    if(!result.meta.changes&&!await readCache(db,`upset-snapshot:${identity(game)}`)) {
      if(candidate.snapshot.evidence.form.available||candidate.snapshot.evidence.availability.available) {
        // Optional context expiring during a write must not discard an otherwise valid capture.
        const retryAt=now+Math.max(0,Date.now()-started);
        const fallback=upsetCandidate(bundle,game,schedule,darko,team,retryAt,null,false);
        if(fallback.snapshot&&inWindow(game,retryAt)) result=await persist(fallback);
      }
      if(!result.meta.changes&&!await readCache(db,`upset-snapshot:${identity(game)}`))
        await saveEnrollment(db,game,'The capture window or input validity elapsed before the database save.',now+Math.max(0,Date.now()-started));
    }
  }
}

function compactEnrollment(game) {
  return {game_id:game.game_id,date:game.game_date,tipoff:game.tipoff_utc,status:game.status,
    home_id:game.home_id,away_id:game.away_id,home:game.home_team,away:game.away_team,
    home_abbr:game.home_abbreviation,away_abbr:game.away_abbreviation,neutral_site:game.neutral_site,
    season_type:game.season_type,cup_final:game.cup_final,
    final:null,win:null,score:null,darko:{win:null,score:null}};
}

export async function readUpsets(db,month,today,bundle,now=Date.now(),team=null) {
  const archive=await readArchive(db,month,today,bundle,ARCHIVE_START);
  const [enrolled,saved,schedule,darko,study,availability]=await Promise.all([
    db.prepare('SELECT payload FROM cache WHERE key BETWEEN ? AND ? AND payload IS NOT NULL')
      .bind(`upset-enrollment:${month}-01:`,`upset-enrollment:${month}-31:~`).all(),
    db.prepare('SELECT payload FROM cache WHERE key BETWEEN ? AND ? AND payload IS NOT NULL')
      .bind(`upset-snapshot:${month}-01:`,`upset-snapshot:${month}-31:~`).all(),
    readCache(db,`schedule:${today}`),readCache(db,`darko:${today}`),readCache(db,'upset-study:v1'),readCache(db,'availability')
  ]);
  const collectionStartedAt=Number.isFinite(stamp(study?.data?.started_at))?study.data.started_at:null;
  const enrollments=new Map(enrolled.results.map(row=>JSON.parse(row.payload)).map(row=>[row.game.game_id,row]));
  const snapshots=saved.results.map(row=>JSON.parse(row.payload));
  const current=new Map((schedule?.data??[]).map(game=>[game.game_id,game]));
  const games=new Map(archive.games.map(game=>[game.game_id,game]));
  for(const {game} of enrollments.values()) {
    const existing=games.get(game.game_id);
    if(!existing&&game.game_date>=archive.start&&game.game_date<=today) games.set(game.game_id,compactEnrollment(game));
    else if(existing&&same(existing,game)) for(const key of ['season_type','cup_final'])
      if(existing[key]==null&&game[key]!=null) existing[key]=game[key];
  }
  archive.games=[...games.values()].sort((a,b)=>a.tipoff.localeCompare(b.tipoff)||a.game_id.localeCompare(b.game_id)).map(game=>{
    const outsideReason=!regular({...game,game_date:game.date})?'This game is outside the 2026–27 regular-season collection.':
      !collectionStartedAt?'Upset Watch has not started saving comparisons yet.':
      !(stamp(game.tipoff)-50*minute>=stamp(collectionStartedAt))?'The time to save this game’s comparison passed before Upset Watch tracking began.':null;
    if(outsideReason) return {...game,watch:{state:'outside',in_cohort:false,reason:outsideReason}};
    const enrollment=enrollments.get(game.game_id);
    const raw=game.date===today?current.get(game.game_id):enrollment?.game;
    const matching={game_date:game.date,game_id:game.game_id,tipoff_utc:game.tipoff,home_id:game.home_id,away_id:game.away_id};
    const snapshot=snapshots.find(row=>row.game_id===game.game_id&&same(row,matching));
    // A rescheduled, canceled, or postponed game cannot grade its former issuance.
    if(snapshot&&(!raw||same(snapshot,raw))&&stamp(snapshot.issued_at)>=stamp(collectionStartedAt)&&
      ![game.status,raw?.status].some(status=>['STATUS_CANCELED','STATUS_POSTPONED'].includes(status))) return {...game,watch:{state:'saved',in_cohort:true,snapshot}};
    let reason=snapshot&&stamp(snapshot.issued_at)<stamp(collectionStartedAt)?'The saved issuance predates prospective collection and is not eligible.':
      snapshot&&raw&&!same(snapshot,raw)?'The scheduled tipoff or team identity changed; the earlier issuance is not eligible.':
      snapshot?'This game was canceled or postponed; the saved issuance is not eligible.':
      snapshots.some(row=>row.game_id===game.game_id)?'The scheduled tipoff or team identity changed; the earlier issuance is not eligible.':null;
    if(enrollment?.identity_conflict) return {...game,watch:{state:'unavailable',in_cohort:true,reason:enrollment.reason}};
    if(raw&&same({...matching,tipoff:game.tipoff},raw)&&game.date===today&&now<stamp(game.tipoff)-60*minute) {
      const candidate=upsetCandidate(bundle,raw,schedule,darko,team,now,availability);
      if(candidate.snapshot) return {...game,watch:{state:'preview',in_cohort:true,snapshot:candidate.snapshot,valid_until:candidate.forecast_valid_until,
        reason:'Unscored live preview. The first valid snapshot is saved 60–50 minutes before tipoff.'}};
      reason??=candidate.reason;
    }
    if(!reason) {
      if(['STATUS_CANCELED','STATUS_POSTPONED'].includes(game.status)) reason='This game was canceled or postponed.';
      else if(now>stamp(game.tipoff)-50*minute) {
        const issues=enrollment?.observations?.filter(row=>row.tipoff===game.tipoff&&row.reason!=='Eligible for capture.').map(row=>row.reason)??[];
        reason=`No snapshot was saved in the 60–50 minute capture window.${issues.length?' '+[...new Set(issues)].join(' '):''}`;
      } else if(raw) reason=upsetCandidate(bundle,raw,schedule,darko,team,now,availability).reason??'Awaiting the next scheduled capture in the 60–50 minute window.';
      else reason='The required pregame inputs were not captured.';
    }
    return {...game,watch:{state:'unavailable',in_cohort:true,reason}};
  });
  return {...archive,collection_started_at:collectionStartedAt,server_time:new Date(now).toISOString(),protocol:UPSET_PROTOCOL};
}
