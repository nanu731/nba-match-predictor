import {gameLink} from './navigation.mjs';

export const EVALUATION_POLICY='saved-pregame-v1';
const time=value=>typeof value==='string'?Date.parse(value):NaN;
const probability=value=>Number.isFinite(value)&&value>=0&&value<=1;
const average=values=>values.length?values.reduce((sum,value)=>sum+value,0)/values.length:null;
const display=value=>value==null?'Unavailable':value.toFixed(1);

// A duplicate identity is ambiguous; exclude all copies instead of choosing a winner.
export function uniqueGames(games) {
  const counts=new Map();
  for(const game of games) if(game?.game_id) counts.set(game.game_id,(counts.get(game.game_id)??0)+1);
  return games.filter(game=>typeof game?.game_id==='string'&&counts.get(game.game_id)===1);
}
export function validFinal(game) {
  return game.status==='STATUS_FINAL'&&Number.isInteger(game.final?.home)&&Number.isInteger(game.final?.away)&&
    game.final.home>0&&game.final.away>0&&game.final.home!==game.final.away;
}
export function eligibleForecast(game,model,target) {
  const value=(model==='darko'?game.darko:game)?.[target];
  if(!['saved','recovered'].includes(value?.kind)||value.target!==target||typeof value.model_id!=='string'||!value.model_id||
    !game.home_id||!game.away_id||game.home_id===game.away_id||value.home_id!==game.home_id||value.away_id!==game.away_id||
    !Number.isFinite(time(game.tipoff))||time(value.tipoff)!==time(game.tipoff)||!(time(value.issued)<time(game.tipoff))) return null;
  if(target==='win') return probability(value.probability)?value:null;
  if(target!=='score'||![value.home,value.away,value.margin,value.total].every(Number.isFinite)||value.home<=0||value.away<=0||
    Math.abs(value.home-value.away-value.margin)>1e-6||Math.abs(value.home+value.away-value.total)>1e-6) return null;
  return value;
}

export function summarize(games,model='darko') {
  const rows=uniqueGames(games),winRows=[],scoreRows=[];
  const coverage={known:rows.length,final:0,saved_win:0,saved_score:0,pending_win:0,pending_score:0,
    missing_win:0,missing_score:0,reconstructed_win:0,replay_win:0,excluded_duplicate_ids:new Set(games.map(row=>row?.game_id)).size-rows.length};
  for(const game of rows) {
    const final=validFinal(game),win=eligibleForecast(game,model,'win'),score=eligibleForecast(game,model,'score');
    const kind=(model==='darko'?game.darko:game)?.win?.kind;
    if(kind==='reconstructed') coverage.reconstructed_win++;
    if(kind==='replay') coverage.replay_win++;
    coverage.final+=Number(final);
    for(const [target,value] of [['win',win],['score',score]]) {
      coverage[value?'saved_'+target:'missing_'+target]++;
      if(value&&!final&&!['STATUS_CANCELED','STATUS_POSTPONED'].includes(game.status)) coverage['pending_'+target]++;
    }
    if(final&&win) winRows.push({game,forecast:win,actual:Number(game.final.home>game.final.away)});
    if(final&&score) scoreRows.push({game,forecast:score,
      margin_error:game.final.home-game.final.away-score.margin,total_error:game.final.home+game.final.away-score.total});
  }
  const decisive=winRows.filter(row=>row.forecast.probability!==.5);
  return {policy:EVALUATION_POLICY,model,coverage,
    win:{graded:winRows.length,decisive:decisive.length,even:winRows.length-decisive.length,
      correct:decisive.filter(row=>Number(row.forecast.probability>.5)===row.actual).length},
    score:{graded:scoreRows.length,margin_mae:average(scoreRows.map(row=>Math.abs(row.margin_error))),
      total_mae:average(scoreRows.map(row=>Math.abs(row.total_error))),margin_bias:average(scoreRows.map(row=>row.margin_error)),
      total_bias:average(scoreRows.map(row=>row.total_error))},
    largest_misses:scoreRows.toSorted((a,b)=>Math.max(Math.abs(b.margin_error),Math.abs(b.total_error))-
      Math.max(Math.abs(a.margin_error),Math.abs(a.total_error))||a.game.game_id.localeCompare(b.game.game_id)).slice(0,3),
    win_rows:winRows,score_rows:scoreRows};
}

export function matchedRecap(games) {
  const rows=uniqueGames(games).filter(validFinal);
  const win=rows.filter(game=>eligibleForecast(game,'darko','win')&&eligibleForecast(game,'team','win'));
  const score=rows.filter(game=>eligibleForecast(game,'darko','score')&&eligibleForecast(game,'team','score'));
  return {win_games:win.length,score_games:score.length,
    darko:{win:summarize(win,'darko').win,score:summarize(score,'darko').score},
    team:{win:summarize(win,'team').win,score:summarize(score,'team').score}};
}

export function recapHTML(games,escape,date='') {
  const summaries=['darko','team'].map(model=>summarize(games,model));
  const title=date?`Daily recap · ${escape(date)}`:'Daily recap';
  if(!games.length) return `<h3>${title}</h3><p>No games match this date and these filters.</p>`;
  const matched=matchedRecap(games);
  const result=summary=>`${summary.win.correct} / ${summary.win.decisive} winner picks correct${summary.win.even?` · ${summary.win.even} at 50–50`:''}`;
  return `<h3>${title}</h3><p class="feed-status">Games matching your current filters. Only original saved pregame forecasts count; rebuilt estimates and historical replays stay separate.</p>
    <div class="table-scroll" tabindex="0" role="region" aria-label="Daily model recap"><table class="table"><thead><tr><th scope="col">Model</th><th scope="col">Winner picks</th><th scope="col">Average margin miss</th><th scope="col">Average total miss</th><th scope="col">Coverage</th></tr></thead><tbody>${summaries.map(summary=>`<tr><th scope="row">${summary.model==='darko'?'DARKO':'Team'}</th><td>${result(summary)}</td><td>${display(summary.score.margin_mae)}${summary.score.graded?' pts':''}</td><td>${display(summary.score.total_mae)}${summary.score.graded?' pts':''}</td><td>${summary.win.graded} graded win forecasts · ${summary.score.graded} graded score forecasts · ${summary.coverage.pending_win} win forecasts awaiting a result · ${summary.coverage.missing_win} games without an eligible saved win forecast · ${summary.coverage.missing_score} without an eligible score forecast</td></tr>`).join('')}</tbody></table></div>
    <p class="feed-status">Same-game comparison: ${matched.win_games} games with both win forecasts; DARKO ${result(matched.darko)}, Team ${result(matched.team)}. ${matched.score_games} games have both score forecasts: average margin miss DARKO ${display(matched.darko.score.margin_mae)} / Team ${display(matched.team.score.margin_mae)} points; total miss DARKO ${display(matched.darko.score.total_mae)} / Team ${display(matched.team.score.total_mae)} points. Forecasts may have been saved at different times.</p>
    <details><summary>Largest score misses</summary><p>Ranked by the larger of the margin or total miss, in points. A final score shows where a forecast missed; it does not explain why.</p>${summaries.map(summary=>`<h4>${summary.model==='darko'?'DARKO':'Team'}</h4>${summary.largest_misses.length?`<ul>${summary.largest_misses.map(row=>`<li><a href="${gameLink(row.game)}">${escape(row.game.away)} at ${escape(row.game.home)}</a> · margin off by ${display(Math.abs(row.margin_error))} pts · total off by ${display(Math.abs(row.total_error))} pts${row.game.overtime===true?' · includes overtime':''}</li>`).join('')}</ul>`:'<p>No eligible settled score forecasts.</p>'}`).join('')}</details>`;
}
