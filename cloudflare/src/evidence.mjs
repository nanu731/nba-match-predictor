import {forecastIdentity} from './archive.mjs';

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
    db.prepare('SELECT model_id,game_id,target,observed_at,reason FROM forecast_observations WHERE game_id IN (SELECT value FROM json_each(?))').bind(ids).all()
  ]);
  const known=new Map(games.map(game=>[game.game_id,game]));
  const eligible=observed.results.filter(row=>forecastIdentity({...row,issued_at:row.observed_at},known.get(row.game_id)));
  const models={};
  for(const name of ['darko','team']) {
    const records=games.map(game=>({game,model:name==='darko'?game.darko:game}));
    const saved=target=>records.filter(({model})=>genuine(model?.[target]));
    const captured=new Set(eligible.filter(row=>family(row.model_id)===name).map(row=>row.game_id));
    const reasonCounts={capture_window_elapsed:0,inputs_unavailable:0,insufficient_history:0,schedule_ineligible:0,unknown:0};
    for(const {game,model} of records) {
      if(genuine(model?.win)) continue;
      const deployments=new Set(eligible.filter(row=>row.game_id===game.game_id&&family(row.model_id)===name).map(row=>row.model_id));
      const reason=observations.results.filter(row=>row.game_id===game.game_id&&row.target==='win'&&deployments.has(row.model_id))
        .sort((a,b)=>Date.parse(b.observed_at)-Date.parse(a.observed_at))[0]?.reason;
      const group=failureGroup(reason);
      reasonCounts[group==='saved'?'unknown':group]++;
    }
    models[name]={known_games:games.length,captured_on_time:captured.size,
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
