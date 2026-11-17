import {forecastIdentity,publicForecast,publicMinuteAssumptions} from './archive.mjs';
import {readCache} from './store.mjs';
import {fairProbability} from './vegas.mjs';

const family=model=>model.startsWith('cloudflare-darko-v1:')?'darko':'team';
const genuine=value=>value&&['saved','recovered'].includes(value.kind);
const latest=values=>values.filter(value=>Number.isFinite(Date.parse(value))).sort((a,b)=>Date.parse(b)-Date.parse(a)).at(0)??null;
const failureGroup=reason=>{
  if(reason==='issued') return 'saved';
  if(reason==='tipoff_passed_before_save') return 'capture_window_elapsed';
  if(/stale|out of date|fresh|unavailable|missing/i.test(reason??'')) return 'inputs_unavailable';
  if(/five completed|warmup|history|recent games/i.test(reason??'')) return 'insufficient_history';
  if(/cancel|postpon|started|tipoff|not scheduled/i.test(reason??'')) return 'schedule_ineligible';
  return 'unknown';
};

// These counts describe retained known games, not a claim of complete league coverage.
// Observations are overwritten by the writer, so failure reasons are last retained reasons.
export async function readArchiveCoverage(db,archive) {
  const games=archive.games??[],ids=JSON.stringify(games.map(game=>game.game_id));
  const [observed,observations]=await Promise.all([
    db.prepare('SELECT model_id,game_id,observed_at,tipoff_utc,home_id,away_id FROM observed_games WHERE game_id IN (SELECT value FROM json_each(?))').bind(ids).all(),
    db.prepare("SELECT model_id,game_id,target,observed_at,reason FROM forecast_observations WHERE target='win' AND game_id IN (SELECT value FROM json_each(?))").bind(ids).all()
  ]);
  const known=new Map(games.map(game=>[game.game_id,game]));
  const eligible=observed.results.filter(row=>forecastIdentity({...row,issued_at:row.observed_at},known.get(row.game_id)));
  const deployments=new Map(),captured={darko:new Set(),team:new Set()},lastReason={darko:new Map(),team:new Map()};
  for(const row of eligible) {
    if(!deployments.has(row.game_id)) deployments.set(row.game_id,new Set());
    deployments.get(row.game_id).add(row.model_id);
    captured[family(row.model_id)].add(row.game_id);
  }
  for(const row of observations.results) {
    if(row.target!=='win'||!deployments.get(row.game_id)?.has(row.model_id)) continue;
    const reasons=lastReason[family(row.model_id)],previous=reasons.get(row.game_id);
    if(!previous||Date.parse(row.observed_at)>Date.parse(previous.observed_at)) reasons.set(row.game_id,row);
  }
  const models={};
  for(const name of ['darko','team']) {
    const records=games.map(game=>({game,model:name==='darko'?game.darko:game}));
    const saved=target=>records.filter(({model})=>genuine(model?.[target]));
    const reasonCounts={capture_window_elapsed:0,inputs_unavailable:0,insufficient_history:0,schedule_ineligible:0,unknown:0};
    for(const {game,model} of records) {
      if(genuine(model?.win)) continue;
      const reason=lastReason[name].get(game.game_id)?.reason;
      const group=failureGroup(reason);
      reasonCounts[group==='saved'?'unknown':group]++;
    }
    models[name]={known_games:games.length,captured_on_time:captured[name].size,
      saved_win:saved('win').length,saved_score:saved('score').length,
      settled_win:saved('win').filter(({game})=>game.final).length,
      settled_score:saved('score').filter(({game})=>game.final).length,
      missing_win:games.length-saved('win').length,missing_score:games.length-saved('score').length,
      reconstructed_win:records.filter(({model})=>model?.win?.kind==='reconstructed').length,
      replay_win:records.filter(({model})=>model?.win?.kind==='replay').length,
      last_saved_at:latest(records.flatMap(({model})=>[model?.win?.issued,model?.score?.issued])),
      missing_win_reasons:reasonCounts};
  }
  return {scope:'known_archive_games',known_games:games.length,settled_games:games.filter(game=>game.final).length,
    models,usable_prices:null,training_eligible:null,
    limitations:['Counts describe games retained in this view; a missing record does not prove a collection failure.',
      'Capture, forecast and settled-result counts overlap; they are not a single funnel.',
      'Failure groups use the last retained win observation, not a complete attempt history.',
      'Price coverage and training eligibility belong to the separate frozen betting-decision cohort.']};
}

const FEATURES=['home','rating_diff','margin_diff','rest_diff','b2b_diff'];
const LABELS=['Home court','Past results','Recent scoring margins','Rest between games','Back-to-back schedule'];
const near=(a,b)=>Number.isFinite(a)&&Number.isFinite(b)&&Math.abs(a-b)<1e-6;
function scoreComponents(saved,value,source,bundle) {
  if(saved.target!=='score') return null;
  const component=value.components;
  if(family(saved.model_id)==='darko') {
    const names={home:['League scoring at projected pace','Home offense','Away defense','Venue'],
      away:['League scoring at projected pace','Away offense','Home defense','Venue']};
    if(component?.unit!=='points'||!['home','away'].every(side=>Array.isArray(component[side])&&component[side].length===4&&
      component[side].every((row,i)=>row.label===names[side][i]&&Number.isFinite(row.value))&&
      near(component[side].reduce((sum,row)=>sum+row.value,0),value[`${side}_points`]))) return null;
    return {unit:'points',home:component.home.map(({label,value})=>({label,value})),away:component.away.map(({label,value})=>({label,value})),margin:[],total:[]};
  }
  const model=bundle?.score,features=source.inputs??value.inputs??source.features;
  if(!model||source.model_id!==model.model_id||!features||!FEATURES.every(name=>Number.isFinite(features[name]))||
    !Number.isFinite(features.scoring_environment)||!Array.isArray(model.margin_coefficients)||!Array.isArray(model.difference_scale)||
    model.margin_coefficients.length!==5||model.difference_scale.length!==5||!Array.isArray(model.total_coefficients)||
    model.total_coefficients.length!==2||!Number.isFinite(model.environment_scale)||model.environment_scale<=0) return null;
  const margin=FEATURES.map((name,i)=>({label:LABELS[i],value:features[name]/model.difference_scale[i]*model.margin_coefficients[i]}));
  const total=[{label:'Baseline total',value:model.total_coefficients[0]},
    {label:'Recent scoring environment',value:(features.scoring_environment-model.environment_mean)/model.environment_scale*model.total_coefficients[1]}];
  if(!near(margin.reduce((sum,row)=>sum+row.value,0),value.margin)||!near(total.reduce((sum,row)=>sum+row.value,0),value.total)) return null;
  return {unit:'points',home:[],away:[],margin,total};
}
const matchingMarket=(row,game)=>row?.game_id===game.game_id&&row.home_id===game.home_id&&row.away_id===game.away_id&&
  Number.isFinite(Date.parse(row.tipoff))&&Date.parse(row.tipoff)===Date.parse(game.tipoff);
function publicMarket(row,game,{closing=false,bookmaker}={}) {
  if(!matchingMarket(row,game)) return null;
  let probability;
  try {probability=fairProbability(row.home_moneyline,row.away_moneyline);} catch {return null;}
  const name=row.bookmaker??bookmaker;
  if(typeof name!=='string'||!name.trim()) return null;
  if(closing) {
    if(!game.final||row.closing!==true||!Number.isFinite(Date.parse(row.source_retrieved_at))) return null;
    return {bookmaker:name,home_moneyline:row.home_moneyline,away_moneyline:row.away_moneyline,home_probability:probability,
      source_retrieved_at:row.source_retrieved_at,kind:'source_reported_close'};
  }
  const captured=Date.parse(row.captured_at),source=Date.parse(row.source_retrieved_at);
  if(row.kind!=='pregame'||row.closing===true||!(captured<Date.parse(game.tipoff))||!(source<=captured)||
    (row.updated_at&&!(Date.parse(row.updated_at)<=captured))) return null;
  return {bookmaker:name,home_moneyline:row.home_moneyline,away_moneyline:row.away_moneyline,home_probability:probability,
    darko_probability:Number.isFinite(row.darko_probability)&&row.darko_probability>=0&&row.darko_probability<=1?row.darko_probability:null,
    captured_at:row.captured_at,source_retrieved_at:row.source_retrieved_at,kind:'pregame'};
}
export async function readGameEvidence(db,archive,game_id,bundle=null) {
  const game=archive.games.find(row=>row.game_id===game_id);
  if(!game) return null;
  const [forecasts,market,fanduel,close]=await Promise.all([
    db.prepare('SELECT * FROM forecasts WHERE game_id=? ORDER BY issued_at,target,model_id,horizon').bind(game_id).all(),
    readCache(db,`vegas-market:${game.date}`),readCache(db,`vegas:${game.date}`),readCache(db,`market-close:${game.date}:${game_id}`)
  ]);
  const checkpoints=[];
  for(const row of forecasts.results) {
    const forecast=publicForecast(row,game);
    if(!forecast) continue;
    const name=family(row.model_id),selected=(name==='darko'?game.darko:game)?.[row.target];
    const source=JSON.parse(row.source),value=JSON.parse(row.forecast);
    checkpoints.push({...forecast,family:name,
      selected:selected?.deployment_id===row.model_id&&selected?.horizon===row.horizon&&selected?.issued===row.issued_at,
      minute_assumptions:publicMinuteAssumptions(source.minute_assumptions),components:scoreComponents(row,value,source,bundle),
      projected_possessions:name==='darko'&&row.target==='score'&&Number.isFinite(value.projected_possessions)?value.projected_possessions:null});
  }
  const pregame=[];
  for(const [feed,bookmaker] of [[market,null],[fanduel,'FanDuel']]) for(const row of feed?.data?.games??[]) {
    const quote=publicMarket(row,game,{bookmaker});
    if(quote&&!pregame.some(existing=>existing.bookmaker===quote.bookmaker&&existing.captured_at===quote.captured_at)) pregame.push(quote);
  }
  return {game_id,date:game.date,identity:{home_id:game.home_id,away_id:game.away_id,tipoff:game.tipoff},checkpoints,
    markets:{pregame,closing:publicMarket(close?.data,game,{closing:true})},
    history:{scope:'retained_early_final120_checkpoints',complete:false},
    availability:{coverage:'unknown',reason:'Historical injury-report coverage was not retained with these forecasts.'}};
}

// Market pairs are read directly. Closing reports must never overwrite their entry prices.
export async function readArchiveMarketPairs(db,archive) {
  if(!archive.games?.length) return {};
  const dates=archive.games.map(game=>game.date).sort(),from=dates[0],through=dates.at(-1);
  const {results}=await db.prepare(`SELECT key,payload FROM cache WHERE payload IS NOT NULL AND
    ((key BETWEEN ? AND ?) OR (key BETWEEN ? AND ?))`)
    .bind(`vegas-market:${from}`,`vegas-market:${through}`,`vegas:${from}`,`vegas:${through}`).all();
  const games=new Map(archive.games.map(game=>[game.game_id,game])),pairs={};
  for(const record of results) {
    let data;
    try {data=JSON.parse(record.payload);} catch {continue;}
    if(!Array.isArray(data?.games)) continue;
    const date=record.key.slice(record.key.indexOf(':')+1);
    for(const row of data.games) {
      const game=games.get(row?.game_id);
      if(!game||game.date!==date) continue;
      const quote=publicMarket(row,game,{bookmaker:record.key.startsWith('vegas:')?'FanDuel':null});
      if(!quote||quote.darko_probability===null) continue;
      const previous=pairs[game.game_id];
      const newer=!previous||Date.parse(quote.captured_at)>Date.parse(previous.captured_at);
      const preferred=previous&&Date.parse(quote.captured_at)===Date.parse(previous.captured_at)&&quote.bookmaker==='FanDuel'&&previous.bookmaker!=='FanDuel';
      if(newer||preferred) pairs[game.game_id]={game_id:game.game_id,home_id:game.home_id,away_id:game.away_id,tipoff:game.tipoff,
        ...quote,comparison_scope:'same_capture_darko_market'};
    }
  }
  return pairs;
}
