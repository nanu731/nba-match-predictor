import {nyDate,validDate} from './feeds.mjs';
import {readCache,writeCache} from './store.mjs';
import {darkoPrediction} from './lineup.mjs';
import {advanceDate,predictMatchup} from './model.mjs';

export const ARCHIVE_START = '2026-10-20';
export const SAVED_FORECAST_START = '2026-11-06';
// Final regular-season date in the NBA's 2026–27 schedule release.
export const REGULAR_SEASON_END = '2027-04-11';
const outsideKey = month => `archive-finals:${month.replace('-','')}`;
const replayKey = 'archive-team-replays:v1';
const recoveredKey = 'archive-team-recovered:v1';
const modelIds = bundle => ({win:bundle.win?.model_id,score:bundle.score?.model_id});
const matchingModels = (saved,bundle) => saved?.win && saved?.score && saved.win===bundle.win?.model_id && saved.score===bundle.score?.model_id;

export async function refreshArchiveReplays(db,bundle,games,sourceTimes,now=Date.now()) {
  const history=games.filter(game=>game.game_date>bundle.historyThrough&&game.game_date<SAVED_FORECAST_START)
    .sort((a,b)=>a.game_date.localeCompare(b.game_date)||a.game_id.localeCompare(b.game_id));
  if(!history.some(game=>game.game_date>=ARCHIVE_START)) return;
  const signatureInput=JSON.stringify({initial:bundle.initialState,win:bundle.win,score:bundle.score,history});
  const digest=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(signatureInput));
  const input_signature=Array.from(new Uint8Array(digest),value=>value.toString(16).padStart(2,'0')).join('');
  const previous=await readCache(db,replayKey);
  if(previous?.data?.input_signature===input_signature&&matchingModels(previous.data.model_ids,bundle)) return;
  if(new Set(history.map(game=>game.game_id)).size!==history.length) throw new Error('Duplicate Archive replay result IDs.');
  const generated_at=new Date(now).toISOString();
  const source={protocol:'fixed-model-prior-date-replay-v1',history_through:bundle.historyThrough,
    input_results_through:history.at(-1).game_date,coverage_verified_at:generated_at,input_times:sourceTimes};
  let state=structuredClone(bundle.initialState);
  const replays=[];
  for(let i=0;i<history.length;) {
    const date=history[i].game_date,batch=[];
    while(i<history.length&&history[i].game_date===date) batch.push(history[i++]);
    for(const game of batch.filter(game=>game.game_date>=ARCHIVE_START)) {
      const prediction=predictMatchup(bundle,state,game.home_id,game.away_id,date,game.neutral_site);
      const metadata=target=>({kind:'replay',generated_at,model_id:bundle[target].model_id,source:{...source,prior_results_through:state.last_date}});
      replays.push({game_id:game.game_id,tipoff:game.tipoff_utc,home_id:game.home_id,away_id:game.away_id,
        win:prediction.available?{probability:prediction.probability,...metadata('win')}:null,
        score:prediction.score.available?{home:prediction.score.home_points,away:prediction.score.away_points,
          total:prediction.score.total,margin:prediction.score.margin,...metadata('score')}:null,
        unavailable:{win:prediction.reason,score:prediction.score.reason}});
    }
    state=advanceDate(state,batch);
  }
  await writeCache(db,replayKey,{model_ids:modelIds(bundle),generated_at,input_signature,source,games:replays},generated_at);
}

export async function saveOutsideModelFinals(db,month,finals,today,now) {
  const relevant = finals.filter(game => game.game_date >= ARCHIVE_START && game.game_date <= today &&
    game.game_date.slice(0,7).replace('-','') === month);
  if (!relevant.length) return;
  const key = outsideKey(month);
  const previous = await readCache(db,key);
  const merged = new Map((previous?.data ?? []).map(game => [game.game_id,game]));
  let changed = false;
  for (const game of relevant) {
    if (JSON.stringify(merged.get(game.game_id)) === JSON.stringify(game)) continue;
    merged.set(game.game_id,game);
    changed = true;
  }
  if (changed) await writeCache(db,key,[...merged.values()],new Date(now).toISOString());
}

export function archiveMonth(requested,today,start=ARCHIVE_START) {
  const firstMonth=start.slice(0,7);
  const end=start===ARCHIVE_START&&today>REGULAR_SEASON_END?REGULAR_SEASON_END:today;
  const latest = end.slice(0,7) < firstMonth ? firstMonth : end.slice(0,7);
  const month = requested ?? latest;
  return validDate(`${month}-01`) && month >= firstMonth && month <= latest ? month : null;
}

function compactGame(game) {
  const final = game.status === 'STATUS_FINAL' && game.completed === true &&
    Number.isInteger(game.home_score) && Number.isInteger(game.away_score) &&
    game.home_score > 0 && game.away_score > 0 && game.home_score !== game.away_score;
  return {
    game_id:game.game_id, date:game.game_date, tipoff:game.tipoff_utc, status:game.status,
    home_id:game.home_id, away_id:game.away_id, home:game.home_team, away:game.away_team,
    home_abbr:game.home_abbreviation, away_abbr:game.away_abbreviation,
    final:final ? {home:game.home_score,away:game.away_score} : null,
    overtime:typeof game.overtime==='boolean'?game.overtime:
      Number.isInteger(game.period)&&game.period>=4?game.period>4:null,
    neutral_site:game.neutral_site,season_type:game.season_type,cup_final:game.cup_final,
    win:null, score:null, darko:{win:null,score:null}
  };
}

// Public forecast records deliberately omit raw ratings, rotations and arbitrary source fields.
export function forecastTimes(source={}) {
  const times={};
  for(const key of ['schedule_retrieved_at','history_retrieved_at','ratings_retrieved_at','ratings_as_of','rotation_as_of'])
    if(typeof source[key]==='string'&&Number.isFinite(Date.parse(source[key]))) times[key]=source[key];
  for(const key of ['standings','results']) if(typeof source.source_times?.[key]==='string'&&Number.isFinite(Date.parse(source.source_times[key])))
    times[key]=source.source_times[key];
  return times;
}
export function forecastIdentity(saved,game) {
  return saved.home_id===game.home_id&&saved.away_id===game.away_id&&
    Number.isFinite(Date.parse(saved.tipoff_utc))&&Date.parse(saved.tipoff_utc)===Date.parse(game.tipoff)&&
    Number.isFinite(Date.parse(saved.issued_at))&&Date.parse(saved.issued_at)<Date.parse(game.tipoff);
}
export function publicForecast(saved,game) {
  if(!forecastIdentity(saved,game)||!['win','score'].includes(saved.target)) return null;
  let value,source;
  try {value=JSON.parse(saved.forecast);source=JSON.parse(saved.source);} catch {return null;}
  if(source?.coverage_verified!==true&&source?.coverage_verified!==1) return null;
  const fields=saved.target==='win'?
    Number.isFinite(value?.probability)&&value.probability>=0&&value.probability<=1?{probability:value.probability}:null:
    [value?.home_points,value?.away_points,value?.total,value?.margin].every(Number.isFinite)&&value.home_points>0&&value.away_points>0&&
      Math.abs(value.home_points+value.away_points-value.total)<1e-6&&Math.abs(value.home_points-value.away_points-value.margin)<1e-6?
      {home:value.home_points,away:value.away_points,total:value.total,margin:value.margin}:null;
  if(!fields) return null;
  return {...fields,kind:'saved',model_id:typeof source.model_id==='string'?source.model_id:saved.model_id,
    deployment_id:saved.model_id,target:saved.target,horizon:saved.horizon??null,issued:saved.issued_at,
    tipoff:game.tipoff,home_id:game.home_id,away_id:game.away_id,source_times:forecastTimes(source)};
}
export function publicMinuteAssumptions(assumptions) {
  if(!Array.isArray(assumptions)) return [];
  return assumptions.filter(row=>row&&typeof row==='object').map(row=>Object.fromEntries(
    ['player_id','player_name','name','team','team_id','reason','assumed_minutes','projected_minutes','original_value'].filter(key=>
      typeof row[key]==='string'||typeof row[key]==='number').map(key=>[key,row[key]])));
}

export async function readArchive(db,month,today,bundle=null,start=ARCHIVE_START) {
  const from = month === start.slice(0,7) ? start : `${month}-01`;
  const through = today.slice(0,7) === month ? today : `${month}-31`;
  const output = {start, regular_season_end:REGULAR_SEASON_END, today, month, games:[]};
  if (today < from) return output;

  const {results:snapshots} = await db.prepare(`
    SELECT payload FROM cache WHERE key BETWEEN ? AND ? AND payload IS NOT NULL ORDER BY key
  `).bind(`schedule:${from}`,`schedule:${through}`).all();
  const scheduled = snapshots.flatMap(row => JSON.parse(row.payload));
  const [year,monthNumber] = month.split('-').map(Number);
  // An Eastern game date can extend into the following UTC day.
  const utcEnd = new Date(Date.UTC(year,monthNumber,2)).toISOString().slice(0,10);
  const {results:observed} = await db.prepare(`SELECT game_id,tipoff_utc,home_id,away_id,status,result
    FROM observed_games WHERE tipoff_utc >= ? AND tipoff_utc < ? ORDER BY last_seen_at
  `).bind(`${from}T00:00:00`,utcEnd).all();
  const games = new Map(scheduled.map(game => [game.game_id,compactGame(game)]));
  for (const row of observed) {
    const saved = games.get(row.game_id);
    if (saved && (!row.result || saved.final)) continue;
    const game = row.result ? JSON.parse(row.result) : {...row,game_date:nyDate(row.tipoff_utc)};
    if (saved && game.status !== 'STATUS_FINAL' && game.tipoff_utc !== saved.tipoff) continue;
    games.set(game.game_id,compactGame(game));
  }
  const outside = await readCache(db,outsideKey(month));
  for (const game of outside?.data ?? []) games.set(game.game_id,compactGame(game));
  // Monthly ESPN finals also recover games that were never captured before tipoff.
  const {results:finals} = await db.prepare(`SELECT payload FROM results
    WHERE game_date BETWEEN ? AND ? OR game_id IN (SELECT value FROM json_each(?))
  `).bind(from,through,JSON.stringify([...games.keys()])).all();
  for (const row of finals) {
    const game = JSON.parse(row.payload);
    games.set(game.game_id,compactGame(game));
  }
  output.games = [...games.values()].filter(game => game.date >= from && game.date <= through)
    .sort((a,b) => a.tipoff.localeCompare(b.tipoff) || a.game_id.localeCompare(b.game_id));
  if (!output.games.length) return output;

  const {results:forecasts} = await db.prepare(`SELECT model_id,game_id,home_id,away_id,issued_at,tipoff_utc,target,horizon,forecast,source
    FROM forecasts WHERE game_id IN (SELECT value FROM json_each(?))
    AND json_extract(source,'$.coverage_verified') = 1
    ORDER BY issued_at DESC, horizon DESC, model_id DESC
  `).bind(JSON.stringify(output.games.map(game => game.game_id))).all();
  for (const saved of forecasts) {
    const game = games.get(saved.game_id);
    const target = saved.model_id.startsWith('cloudflare-darko-v1:') ? game.darko : game;
    if(target[saved.target]) continue;
    const value=publicForecast(saved,game);
    if(!value) continue;
    target[saved.target]=value;
    if(target===game.darko) target.minute_assumptions??=publicMinuteAssumptions(JSON.parse(saved.source).minute_assumptions);

  }
  if(bundle) {
    const [recovered,replays]=await Promise.all([readCache(db,recoveredKey),readCache(db,replayKey)]);
    for(const [cache,replay] of [[recovered,false],[replays,true]]) {
      if(!matchingModels(cache?.data?.model_ids,bundle)) continue;
      for(const saved of cache.data.games??[]) {
        const game=games.get(saved.game_id);
        if(!game||game.date>=SAVED_FORECAST_START||game.home_id!==saved.home_id||game.away_id!==saved.away_id||game.tipoff!==saved.tipoff) continue;
        for(const target of ['win','score']) {
          const value=saved[target];
          const valid=target==='win'?Number.isFinite(value?.probability)&&value.probability>=0&&value.probability<=1:
            [value?.home,value?.away,value?.total,value?.margin].every(Number.isFinite)&&value.home>=0&&value.away>=0;
          if(game[target]||!valid) continue;
          if(replay) {
            if(value.kind!=='replay'||value.model_id!==bundle[target].model_id||!Number.isFinite(Date.parse(value.generated_at))||
              value.source?.protocol!=='fixed-model-prior-date-replay-v1'||!(value.source.prior_results_through<game.date)) continue;
          } else if(!(Date.parse(value.issued)<Date.parse(game.tipoff))) continue;
          const fields=target==='win'?{probability:value.probability}:{home:value.home,away:value.away,total:value.total,margin:value.margin};
          game[target]={...fields,kind:replay?'replay':'recovered',model_id:bundle[target].model_id,target,horizon:null,
            issued:replay?null:value.issued,tipoff:game.tipoff,home_id:game.home_id,away_id:game.away_id,
            source_times:forecastTimes(saved.source?.[target]??value.source)};
          if(replay) Object.assign(game[target],{generated_at:value.generated_at,source:{protocol:value.source.protocol,
            prior_results_through:value.source.prior_results_through,history_through:value.source.history_through}});
          if(!replay) {game.team_recovered=true;game.team_recovered_source={type:'verified_original_pregame_ledger'};}
        }
        if(replay) game.team_unavailable=saved.unavailable;
      }
    }
    for(const game of output.games) if(game.date<SAVED_FORECAST_START) {
      game.team_unavailable??={win:'No recoverable Team estimate is available.',score:'No recoverable Team estimate is available.'};
    }
    const {results:rows} = await db.prepare(`SELECT payload,retrieved_at,error FROM cache
      WHERE key BETWEEN ? AND ? AND payload IS NOT NULL`).bind(`darko:${from}`,`darko:${through}`).all();
    const snapshots = new Map(rows.map(row=>({...row,data:JSON.parse(row.payload)})).map(row=>[row.data.date,row]));
    for(const game of output.games) {
      if(game.darko.win || game.darko.score || typeof game.neutral_site!=='boolean') continue;
      const snapshot = snapshots.get(game.date), stamp=Date.parse(snapshot?.retrieved_at);
      if(!(stamp<Date.parse(game.tipoff))) continue;
      if(snapshot.data.model_id!=='darko_rotation_preview_v1'&&snapshot.data.date!=='2026-11-06') continue;
      // Earlier preview releases kept inputs only. Rebuild those with an explicit label.
      const result=darkoPrediction(bundle,{...game,game_date:game.date},snapshot,stamp);
      if(!result.available) continue;
      game.darko={reconstructed:true,inputs_saved:snapshot.retrieved_at,minute_assumptions:publicMinuteAssumptions(result.minute_assumptions),
        win:{probability:result.probability,kind:'reconstructed',target:'win',model_id:result.model_id,issued:null,horizon:null,
          inputs_saved:snapshot.retrieved_at,source_times:forecastTimes(result.input_source)},
        score:{home:result.score.home_points,away:result.score.away_points,total:result.score.total,margin:result.score.margin,
          kind:'reconstructed',target:'score',model_id:result.model_id,issued:null,horizon:null,
          inputs_saved:snapshot.retrieved_at,source_times:forecastTimes(result.input_source)}};
    }
    for(const game of output.games) if(game.date<SAVED_FORECAST_START&&!game.darko.win&&!game.darko.score)
      game.darko.unavailable='No saved pregame DARKO inputs are available for this date.';
  }
  return output;
}
