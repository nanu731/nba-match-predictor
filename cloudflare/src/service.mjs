import {advanceDate,predictMatchup} from './model.mjs';
import {nyDate,validDate,fetchSchedule,fetchTeams,fetchNews,fetchAvailability,fetchStandings,fetchResults} from './feeds.mjs';
import {readCache,writeCache,failCache,refreshCache,isFresh,saveResults,allResults,recordForecasts} from './store.mjs';
import {saveOutsideModelFinals,refreshArchiveReplays} from './archive.mjs';
import {darkoPrediction} from './lineup.mjs';
import {captureMarket,refreshClosingMarkets,refreshVegas} from './vegas.mjs';
import {refreshMoneylineFeed} from './moneyline-feed.mjs';
import {refreshBetting} from './betting.mjs';
import {recordUpsets} from './upset.mjs';
import {dailyPicks,recordDailyPicks,recordSpreadSnapshots} from './picks.mjs';

export const seasonFor=date=>Number(date.slice(0,4))-(Number(date.slice(5,7))<7?1:0);
export const addDays=(date,n)=>new Date(Date.parse(`${date}T12:00:00Z`)+n*86400000).toISOString().slice(0,10);
export const modelKey=bundle=>`${bundle.identities['data/model.rds']}:${bundle.identities['data/score_model.rds']}`;
export function blockReason(game,now=Date.now()) {
  if (game.cup_final!==false||game.season_type!==2) return 'This game is outside the regular-season model.';
  if (typeof game.neutral_site!=='boolean') return 'Venue is unconfirmed.';
  if (game.status!=='STATUS_SCHEDULED'||game.completed!==false||!Number.isFinite(Date.parse(game.tipoff_utc))||Date.parse(game.tipoff_utc)<=now)
    return 'This game has started, finished, or has an unconfirmed pregame status.';
  return null;
}
export function validateCoverage(games,standings,season,initialRecords={}) {
  if (!Array.isArray(standings)||standings.length!==30||new Set(standings.map(row=>row.team_id)).size!==30) throw new Error('Current results coverage is unverified.');
  const counts=Object.fromEntries(Array.from({length:30},(_,i)=>[String(i+1),{wins:initialRecords[String(i+1)]?.wins??0,losses:initialRecords[String(i+1)]?.losses??0}]));
  for (const game of games.filter(game=>game.season===season)) {
    if (!Object.hasOwn(counts,game.home_id)||!Object.hasOwn(counts,game.away_id)) throw new Error('Unknown team in results.');
    const winner=game.home_score>game.away_score?game.home_id:game.away_id;
    counts[winner].wins++; counts[winner===game.home_id?game.away_id:game.home_id].losses++;
  }
  for (const row of standings) {
    const value=counts[row.team_id];
    if (!value||!Number.isInteger(row.wins)||!Number.isInteger(row.losses)||row.wins<0||row.losses<0||row.wins+row.losses!==row.games_played||value.wins!==row.wins||value.losses!==row.losses)
      throw new Error('Results and standings do not yet match. Predictions are temporarily unavailable.');
  }
}
export function deriveStates(bundle,games,today,standings) {
  const sorted=games.filter(game=>game.game_date>bundle.historyThrough).sort((a,b)=>a.game_date.localeCompare(b.game_date)||a.game_id.localeCompare(b.game_id));
  if (new Set(sorted.map(game=>game.game_id)).size!==sorted.length||sorted.some(game=>game.game_date>today)) throw new Error('Invalid result chronology.');
  validateCoverage(sorted,standings,seasonFor(today),bundle.initialState.season===seasonFor(today)?bundle.initialRecords:{});
  let state=structuredClone(bundle.initialState), todayState=state;
  for (let i=0;i<sorted.length;) {
    const date=sorted[i].game_date, batch=[];
    while(i<sorted.length&&sorted[i].game_date===date) batch.push(sorted[i++]);
    if (date===today) todayState=structuredClone(state);
    state=advanceDate(state,batch);
    if (date<today) todayState=structuredClone(state);
  }
  return {date:today,model_key:modelKey(bundle),today:todayState,future:state};
}
export function inferGame(bundle,states,game,{now=Date.now(),ready=true,reason=null}={}) {
  const blocked=blockReason(game,now);
  if (blocked||!ready) {
    const why=blocked||reason||'Recent results are unavailable. Try Refresh.';
    return {available:false,reason:why,score:{available:false,reason:why}};
  }
  return predictMatchup(bundle,states.today,game.home_id,game.away_id,game.game_date,game.neutral_site);
}
export function monthRange(start,end) {
  const result=[];let [year,month]=start.slice(0,7).split('-').map(Number);
  const final=end.slice(0,7).replace('-','');
  for (;;) {
    const key=`${year}${String(month).padStart(2,'0')}`;
    if (key>final) break;
    result.push(key); if (++month===13) {year++;month=1;}
  }
  return result;
}
export async function rebuildStates(db,bundle,today,fetcher=fetch,now=Date.now()) {
  const months=monthRange(bundle.historyThrough,today), current=today.slice(0,7).replace('-','');
  let problem=null;const recentTimes=[];
  for (const month of months) {
    const fresh=month>=(months.at(-2)??current)?840:86400;
    const cached=await refreshCache(db,`results:${month}`,fresh,async previous=>{
      const finals=await fetchResults(month,{fetcher,includeOutsideModel:true});
      const games=finals.filter(game=>game.season_type===2&&!game.cup_final);
      if (previous?.some(old=>!games.some(game=>game.game_id===old.game_id))) throw new Error('Completed results disappeared; saved results retained.');
      const old=new Map((previous??[]).map(game=>[game.game_id,JSON.stringify(game)]));
      await saveResults(db,games.filter(game=>game.game_date>bundle.historyThrough&&game.game_date<=today&&old.get(game.game_id)!==JSON.stringify(game)));
      try { await saveOutsideModelFinals(db,month,finals.filter(game=>game.season_type!==2||game.cup_final),today,now); }
      catch (error) { console.error('Could not save out-of-model Archive finals:',error.message); }
      return games;
    },{now});
    if (!isFresh(cached,fresh+300,now)) problem='Recent results could not be refreshed.';
    if(fresh===840) recentTimes.push(Date.parse(cached?.retrieved_at));
  }
  const records=await refreshCache(db,`standings:${seasonFor(today)}`,840,()=>fetchStandings(seasonFor(today),{fetcher}),{now});
  if (!isFresh(records,1200,now)) problem='Current standings could not be verified.';
  if (problem) {await failCache(db,'states',problem);return;}
  try {
    const games=await allResults(db);
    const states=deriveStates(bundle,games,today,records.data);
    states.source_times={standings:records.retrieved_at,results:new Date(Math.min(...recentTimes)).toISOString()};
    await writeCache(db,'states',states,new Date(now).toISOString());
    await db.prepare(`UPDATE observed_games SET status='STATUS_FINAL',result=(SELECT r.payload FROM results r WHERE r.game_id=observed_games.game_id)
      WHERE (status!='STATUS_FINAL' OR result IS NOT (SELECT payload FROM results WHERE results.game_id=observed_games.game_id))
      AND EXISTS(SELECT 1 FROM results r WHERE r.game_id=observed_games.game_id AND json_extract(r.payload,'$.home_id')=observed_games.home_id AND json_extract(r.payload,'$.away_id')=observed_games.away_id)`).run();
    try { await refreshArchiveReplays(db,bundle,games,states.source_times,now); }
    catch(error) { console.error('Could not refresh historical Archive replays:',error.message); }
  } catch(error) { await failCache(db,'states',error); }
}
export async function readState(db,bundle,today,now=Date.now()) {
  const cached=await readCache(db,'states');
  const freshTime=value=>Number.isFinite(Date.parse(value))&&Date.parse(value)<=now&&now-Date.parse(value)<=1200000;
  const ready=isFresh(cached,1200,now)&&cached.data.date===today&&cached.data.model_key===modelKey(bundle)&&
    freshTime(cached.data.source_times?.standings)&&freshTime(cached.data.source_times?.results);
  return {cached,ready,reason:ready?null:'Recent results are unavailable. Predictions will return after the next successful update.'};
}
export async function saveScheduledPredictions(db,bundle,today,now=Date.now()) {
  const started=Date.now();
  const [feed,state,darko,availability]=await Promise.all([readCache(db,`schedule:${today}`),readState(db,bundle,today,now),
    readCache(db,`darko:${today}`),readCache(db,'availability')]);
  if (!feed?.data) return;
  const ready=isFresh(feed,1200,now)&&state.ready;
  await recordForecasts(db,bundle,feed.data,game=>inferGame(bundle,state.cached?.data,game,{now,ready,reason:state.reason}),
    {schedule_retrieved_at:feed.retrieved_at,history_retrieved_at:state.cached?.retrieved_at,source_times:state.cached?.data?.source_times,coverage_verified:ready},now);
  if(darko?.data) await recordForecasts(db,bundle,feed.data,game=>{
    const reason=!isFresh(feed,1200,now)?'Schedule is stale.':blockReason(game,now);
    return reason?{available:false,reason,score:{available:false,reason}}:darkoPrediction(bundle,game,darko,now);
  },{forecast_family:'darko',schedule_retrieved_at:feed.retrieved_at,
    ratings_retrieved_at:darko.retrieved_at,ratings_as_of:darko.data.ratings_as_of,
    rotation_as_of:darko.data.rotation_as_of,coverage_verified:isFresh(feed,1200,now)},now);
  try {
    const fanduel=await readCache(db,`vegas:${today}`);
    const observed=now+Math.max(0,Date.now()-started);
    const teamValidUntil=ready?Math.min(...[state.cached.retrieved_at,...Object.values(state.cached.data.source_times)].map(Date.parse))+1200000:null;
    const games=feed.data.map(game=>({...game,prediction:inferGame(bundle,state.cached?.data,game,{now:observed,ready,reason:state.reason}),
      darko_prediction:!blockReason(game,observed)?darkoPrediction(bundle,game,darko,observed):null}));
    const picks=dailyPicks(games,{date:today,now:observed,schedule:feed,teamValidUntil,fanduel});
    try {await recordSpreadSnapshots(db,picks.spreadSnapshots);}
    catch(error) {console.error('Could not save spread observations:',error.message);}
    await recordDailyPicks(db,picks,today,observed);
  } catch(error) {console.error('Could not save daily picks:',error.message);}
  try {
    await recordUpsets(db,bundle,feed,darko,{state,infer:(game,observed)=>
      inferGame(bundle,state.cached?.data,game,{now:observed,ready:state.ready,reason:state.reason})},
    now+Math.max(0,Date.now()-started),availability);
  } catch(error) { console.error('Could not capture Upset Watch:',error.message); }
}
// Future fixtures are browsing data only; inference still uses today's verified state.
export async function refreshTomorrowSchedule(db,today,{fetcher=fetch,now=Date.now()}={}) {
  try {
    const tomorrow=addDays(today,1);
    const result=await refreshCache(db,`schedule:${tomorrow}`,3600,()=>fetchSchedule(tomorrow,{fetcher}),{now});
    if(result?.error) console.warn('Tomorrow’s schedule could not refresh; the previous fixture list is retained.');
    return result;
  } catch {
    console.warn('Tomorrow’s schedule is unavailable; current-day forecasts were preserved.');
    return null;
  }
}

export async function refreshJob(db,bundle,kind,{fetcher=fetch,now=Date.now()}={}) {
  const started=Date.now();
  const today=nyDate(new Date(now).toISOString());
  if (kind==='schedule') {
    await refreshCache(db,`schedule:${today}`,240,()=>fetchSchedule(today,{fetcher}),{now});
    await refreshVegas(db,bundle,today,{fetcher,now:now+Math.max(0,Date.now()-started)});
    await saveScheduledPredictions(db,bundle,today,now+Math.max(0,Date.now()-started));
    await captureMarket(db,bundle,today,now+Math.max(0,Date.now()-started));
    try {
      const moneylines=await refreshMoneylineFeed(db,today,{fetcher,now:now+Math.max(0,Date.now()-started)});
      if(moneylines?.error) console.warn('Moneyline prices could not refresh; earlier timestamps retained.');
    } catch {console.warn('Moneyline refresh unavailable; forecast updates were preserved.');}
    try {await refreshBetting(db,bundle,today,now+Math.max(0,Date.now()-started));}
    catch(error) {console.error('Betting paper policy refresh failed; saved decisions retained:',error.message);}
    // Revisit one older unresolved slate per job; finals and cancellations may arrive after midnight.
    const older=await db.prepare("SELECT tipoff_utc FROM observed_games WHERE status NOT IN ('STATUS_FINAL','STATUS_CANCELED') ORDER BY last_seen_at LIMIT 30").all();
    const oldDate=older.results.map(row=>nyDate(row.tipoff_utc)).find(date=>date<today);
    if(oldDate) {
      const prior=await refreshCache(db,`schedule:${oldDate}`,840,()=>fetchSchedule(oldDate,{fetcher}),{now});
      if(isFresh(prior,1200,now)) for(const game of prior.data) {
        await db.prepare(`UPDATE observed_games SET last_seen_at=?,status=?,result=CASE WHEN ? THEN ? ELSE result END WHERE game_id=? AND home_id=? AND away_id=? AND status NOT IN ('STATUS_FINAL','STATUS_CANCELED')`)
          .bind(new Date(now).toISOString(),game.status,Number(game.completed||['STATUS_CANCELED','STATUS_POSTPONED'].includes(game.status)),JSON.stringify(game),game.game_id,game.home_id,game.away_id).run();
      }
    }
    await refreshTomorrowSchedule(db,today,{fetcher,now:now+Math.max(0,Date.now()-started)});
  } else if (kind==='results') {
    await rebuildStates(db,bundle,today,fetcher,now);
    await saveScheduledPredictions(db,bundle,today,now+Math.max(0,Date.now()-started));
    await refreshClosingMarkets(db,bundle,today,{fetcher,now:now+Math.max(0,Date.now()-started)});
    try {await refreshBetting(db,bundle,today,now+Math.max(0,Date.now()-started));}
    catch(error) {console.error('Betting paper results refresh failed; saved decisions retained:',error.message);}
  } else if (kind==='news') await refreshCache(db,'news',840,()=>fetchNews({fetcher}),{now});
  else if (kind==='teams') await refreshCache(db,'teams',82800,()=>fetchTeams({fetcher}),{now});
  else if (kind==='availability') await refreshCache(db,'availability',86400,()=>fetchAvailability({fetcher}),{now});
  else throw new Error('Unknown refresh job.');
}
export function validateComparison(home,away,date,today) {
  if (!/^(?:[1-9]|[12][0-9]|30)$/.test(home??'')||!/^(?:[1-9]|[12][0-9]|30)$/.test(away??'')||home===away) throw new Error('Choose two different teams.');
  if (!validDate(date)||date<today||date>addDays(today,7)) throw new Error('Choose a date from today through the next seven days.');
}
export function parseRestOverride(raw) {
  if(raw===null||raw===undefined) return null;
  if(typeof raw!=='string'||!/^[1-7]$/.test(raw)) throw new Error('Choose days since last game from 1 through 7+.');
  return Number(raw);
}
export function compareWithRest(bundle,state,homeId,awayId,date,overrides={}) {
  if(!validDate(date)||homeId===awayId||!Object.hasOwn(state.teams,homeId)||!Object.hasOwn(state.teams,awayId))
    throw new Error('Choose two different teams and a valid date.');
  for(const side of ['home','away']) if(overrides[side]!=null&&(!Number.isInteger(overrides[side])||overrides[side]<1||overrides[side]>7))
    throw new Error('Choose days since last game from 1 through 7+.');
  const day=Date.parse(`${date}T00:00:00Z`)/86400000,rest={};
  const baseline=predictMatchup(bundle,state,homeId,awayId,date,false);
  const custom_rest=overrides.home!=null||overrides.away!=null;
  // In fixed inference, last_day is read only for calendar rest and its linked B2B flag.
  // A disposable copy leaves ratings, results, and the saved history untouched.
  const scenario=custom_rest?structuredClone(state):state;
  for(const [side,id] of [['home',homeId],['away',awayId]]) {
    const known=state.teams[id].last_day!==null;
    const recorded_days=known?Math.min(7,day-state.teams[id].last_day):7;
    const overridden=overrides[side]!=null,days=overridden?overrides[side]:recorded_days;
    rest[side]={recorded_days,known,days,back_to_back:days===1,overridden};
    if(overridden) scenario.teams[id].last_day=day-days;
  }
  return {prediction:custom_rest?predictMatchup(bundle,scenario,homeId,awayId,date,false):baseline,baseline,custom_rest,rest};
}
