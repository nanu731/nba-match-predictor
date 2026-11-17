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
  const dateText=/^\d{4}-\d{2}-\d{2}$/.test(date)?new Intl.DateTimeFormat('en-US',{month:'short',day:'numeric',timeZone:'UTC'}).format(new Date(date+'T12:00:00Z')):date;
  const title=date?`Daily recap · ${escape(dateText)}`:'Daily recap';
  if(!games.length) return `<h3>${title}</h3><p>No games match this date and these filters.</p>`;
  const matched=matchedRecap(games);
  const result=summary=>summary.win.decisive?`${summary.win.correct} / ${summary.win.decisive} correct`:summary.win.even?'50–50 picks only':'No graded picks';
  return `<h3>${title}</h3><p class="feed-status">Games matching your current filters · original saved forecasts only.</p>
    <div class="table-scroll" tabindex="0" role="region" aria-label="Daily model recap"><table class="table recap-table"><thead><tr><th scope="col">Model</th><th scope="col">Winner picks</th><th scope="col">Average margin miss</th><th scope="col">Average total miss</th></tr></thead><tbody>${summaries.map(summary=>`<tr><th scope="row">${summary.model==='darko'?'DARKO':'Team'}</th><td>${result(summary)}</td><td>${display(summary.score.margin_mae)}${summary.score.graded?' pts':''}</td><td>${display(summary.score.total_mae)}${summary.score.graded?' pts':''}</td></tr>`).join('')}</tbody></table></div>
    <details><summary>Coverage, shared games and biggest misses</summary>
    ${summaries.map(summary=>`<p><strong>${summary.model==='darko'?'DARKO':'Team'}:</strong> ${summary.win.graded} graded win forecasts · ${summary.score.graded} graded score forecasts · ${summary.coverage.pending_win} awaiting a result · ${summary.coverage.missing_win} without a saved win forecast · ${summary.coverage.missing_score} without a saved score${summary.win.even?` · ${summary.win.even} at 50–50`:''}.</p>`).join('')}
    <p class="feed-status">Rebuilt estimates and historical replays are excluded. ${matched.win_games?`On ${matched.win_games} games with both win forecasts: DARKO ${result(matched.darko)}, Team ${result(matched.team)}.`:'No completed games have both original saved win forecasts.'} ${matched.score_games?`On ${matched.score_games} games with both score forecasts: average margin miss DARKO ${display(matched.darko.score.margin_mae)} / Team ${display(matched.team.score.margin_mae)} points; total miss DARKO ${display(matched.darko.score.total_mae)} / Team ${display(matched.team.score.total_mae)} points.`:''} Forecasts may have been saved at different times.</p>
    <h4>Largest score misses</h4><p>Ranked by the larger of the margin or total miss. A final score shows where a forecast missed; it does not explain why.</p>${summaries.map(summary=>`<h5>${summary.model==='darko'?'DARKO':'Team'}</h5>${summary.largest_misses.length?`<ul>${summary.largest_misses.map(row=>`<li><a href="${gameLink(row.game)}">${escape(row.game.away)} at ${escape(row.game.home)}</a> · margin off by ${display(Math.abs(row.margin_error))} pts · total off by ${display(Math.abs(row.total_error))} pts${row.game.overtime===true?' · includes overtime':''}</li>`).join('')}</ul>`:'<p>No eligible settled score forecasts.</p>'}`).join('')}</details>`;
}

// Fixed before viewing results; clipping only keeps endpoint log loss finite.
export const LOG_LOSS_EPSILON=1e-6;
export const PROBABILITY_BANDS=Object.freeze([0,.2,.4,.6,.8,1]);
function probabilityMetrics(rows) {
  const probabilities=rows.map(row=>row.probability),actuals=rows.map(row=>row.actual);
  return {games:rows.length,expected_home_wins:probabilities.reduce((sum,p)=>sum+p,0),actual_home_wins:actuals.reduce((sum,y)=>sum+y,0),
    brier:average(rows.map(({probability:p,actual:y})=>(p-y)**2)),
    log_loss:average(rows.map(({probability:p,actual:y})=>{
      const bounded=Math.min(1-LOG_LOSS_EPSILON,Math.max(LOG_LOSS_EPSILON,p));
      return -(y*Math.log(bounded)+(1-y)*Math.log(1-bounded));
    }))};
}
export function calibration(games,model='darko') {
  const rows=summarize(games,model).win_rows.map(row=>({probability:row.forecast.probability,actual:row.actual}));
  return {model,...probabilityMetrics(rows),bands:PROBABILITY_BANDS.slice(0,-1).map((lower,index)=>{
    const upper=PROBABILITY_BANDS[index+1],values=rows.filter(row=>row.probability>=lower&&(index===4?row.probability<=upper:row.probability<upper));
    return {lower,upper,includes_upper:index===4,games:values.length,
      mean_probability:average(values.map(row=>row.probability)),home_win_rate:average(values.map(row=>row.actual)),
      expected_home_wins:values.reduce((sum,row)=>sum+row.probability,0),actual_home_wins:values.reduce((sum,row)=>sum+row.actual,0)};
  })};
}
function timing(games,target) {
  const gaps=games.map(game=>Math.abs(time(game.darko[target].issued)-time(game[target].issued))/60000).sort((a,b)=>a-b);
  const middle=Math.floor(gaps.length/2);
  return {games:gaps.length,same_time:gaps.filter(value=>value===0).length,
    median_gap_minutes:gaps.length?(gaps.length%2?gaps[middle]:(gaps[middle-1]+gaps[middle])/2):null,
    max_gap_minutes:gaps.at(-1)??null};
}
export function matchedComparison(games) {
  const rows=uniqueGames(games).filter(validFinal);
  const win=rows.filter(game=>eligibleForecast(game,'darko','win')&&eligibleForecast(game,'team','win'));
  const score=rows.filter(game=>eligibleForecast(game,'darko','score')&&eligibleForecast(game,'team','score'));
  return {win_games:win.length,score_games:score.length,win_timing:timing(win,'win'),score_timing:timing(score,'score'),
    darko:{win:calibration(win,'darko'),score:summarize(score,'darko').score},
    team:{win:calibration(win,'team'),score:summarize(score,'team').score}};
}

function pairedQuote(game) {
  const quote=game.market_pair;
  if(!quote||quote.kind!=='pregame'||quote.closing===true||quote.comparison_scope!=='same_capture_darko_market'||
    quote.game_id!==game.game_id||quote.home_id!==game.home_id||quote.away_id!==game.away_id||
    !Number.isFinite(time(game.tipoff))||time(quote.tipoff)!==time(game.tipoff)||
    !(time(quote.source_retrieved_at)<=time(quote.captured_at))||!(time(quote.captured_at)<time(game.tipoff))||
    typeof quote.bookmaker!=='string'||!quote.bookmaker.trim()||!probability(quote.home_probability)||!probability(quote.darko_probability)) return null;
  const odds=[quote.home_moneyline,quote.away_moneyline];
  if(!odds.every(value=>Number.isInteger(value)&&Math.abs(value)>=100&&Math.abs(value)<=100000)) return null;
  const [home,away]=odds.map(value=>value<0?-value/(-value+100):100/(value+100));
  return Math.abs(home/(home+away)-quote.home_probability)<=1e-10?quote:null;
}
export function pairedMarketSummary(games) {
  const rows=uniqueGames(games).filter(validFinal).flatMap(game=>{
    const quote=pairedQuote(game);return quote?[{game,quote,actual:Number(game.final.home>game.final.away)}]:[];
  });
  return {games:rows.length,game_ids:rows.map(row=>row.game.game_id),
    darko:probabilityMetrics(rows.map(row=>({probability:row.quote.darko_probability,actual:row.actual}))),
    market:probabilityMetrics(rows.map(row=>({probability:row.quote.home_probability,actual:row.actual}))),
    bookmakers:[...new Set(rows.map(row=>row.quote.bookmaker))].sort()};
}
function marketComparisonHTML(games,escape) {
  const paired=pairedMarketSummary(games);
  const explanation='<p class="feed-status">This uses the DARKO probability retained with each pregame quote, which can differ from its Archive forecast. Each game counts once using its latest retained valid capture; this is not a full price history. Team forecasts and source-reported closing prices are excluded. The capture did not retain a separate DARKO model-version field.</p>';
  if(!paired.games) return '<h4>DARKO and sportsbook probabilities</h4><p>No eligible completed games with a matching saved pregame quote in this view.</p>'+explanation;
  return `<h4>DARKO and sportsbook probabilities</h4><p>${paired.games} games · ${paired.bookmakers.map(escape).join(', ')}. Both probabilities came from the same capture.</p><div class="table-scroll" tabindex="0" role="region" aria-label="DARKO and paired sportsbook probabilities"><table class="table"><thead><tr><th scope="col">Probability source</th><th scope="col">Brier error ↓</th><th scope="col">Log loss ↓</th><th scope="col">Expected / actual home wins</th></tr></thead><tbody>${['darko','market'].map(key=>`<tr><th scope="row">${key==='darko'?'DARKO at quote capture':'Sportsbook, markup removed'}</th><td>${metric(paired[key].brier)}</td><td>${metric(paired[key].log_loss)}</td><td>${display(paired[key].expected_home_wins)} / ${paired[key].actual_home_wins}</td></tr>`).join('')}</tbody></table></div>${explanation}`;
}

const metric=value=>value==null?'Unavailable':value.toFixed(3);
const percent=value=>value==null?'—':`${(100*value).toFixed(1)}%`;
const signed=value=>value==null?'Unavailable':`${value>0?'+':''}${value.toFixed(1)}`;
export function comparisonHTML(games,escape) {
  const matched=matchedComparison(games),all=['darko','team'].map(model=>({model,summary:summarize(games,model),calibration:calibration(games,model)}));
  return `<div class="comparison-assumptions">
    <p>These results use games matching your current filters. We compare original saved forecasts on the same completed games. Rebuilt forecasts and historical replays are excluded.</p>
    <p>${all.map(row=>`${row.model==='darko'?'DARKO':'Team'} coverage: ${row.summary.win.graded} graded win forecasts and ${row.summary.score.graded} graded score forecasts`).join(' · ')}.</p>
    <div class="table-scroll" tabindex="0" role="region" aria-label="Models on common games"><table class="table"><caption>Same-game comparison · ${matched.win_games} games for win probabilities · ${matched.score_games} for scores</caption><thead><tr><th scope="col">Model</th><th scope="col">Brier error ↓</th><th scope="col">Log loss ↓</th><th scope="col">Expected / actual home wins</th><th scope="col">Margin miss / bias</th><th scope="col">Total miss / bias</th></tr></thead><tbody>${['darko','team'].map(model=>{const row=matched[model];return `<tr><th scope="row">${model==='darko'?'DARKO':'Team'}</th><td>${metric(row.win.brier)}</td><td>${metric(row.win.log_loss)}</td><td>${display(row.win.expected_home_wins)} / ${row.win.actual_home_wins}</td><td>${display(row.score.margin_mae)} / ${signed(row.score.margin_bias)} pts</td><td>${display(row.score.total_mae)} / ${signed(row.score.total_bias)} pts</td></tr>`;}).join('')}</tbody></table></div>
    <p class="feed-status">Same games do not mean the same forecast time. Win forecasts: ${matched.win_timing.same_time} saved at the same time; typical gap ${display(matched.win_timing.median_gap_minutes)} minutes, largest ${display(matched.win_timing.max_gap_minutes)}. Score forecasts: ${matched.score_timing.same_time} at the same time; typical gap ${display(matched.score_timing.median_gap_minutes)} minutes, largest ${display(matched.score_timing.max_gap_minutes)}. “Typical” is the median absolute gap.</p>
    <p>Lower Brier error and log loss mean better probability forecasts on these games. Log loss penalizes confident mistakes more heavily. Expected home wins add the forecast probabilities; actual home wins count the results. Score miss is the average absolute error; positive bias means the actual home margin or total was higher than projected.</p>
    <h4>Do the percentages match the results?</h4><p>Each model uses all of its eligible completed games here, so its sample can differ from the same-game table. Bands are fixed in advance. Small counts can swing sharply; this is a description of past results, not proof that one model is better.</p>
    ${all.map(({model,calibration:result})=>`<div class="table-scroll" tabindex="0" role="region" aria-label="${model==='darko'?'DARKO':'Team'} probability bands"><table class="table"><caption>${model==='darko'?'DARKO':'Team'} · home win chances</caption><thead><tr><th scope="col">Forecast band</th><th scope="col">Games</th><th scope="col">Average forecast</th><th scope="col">Actual home win rate</th><th scope="col">Expected / actual home wins</th></tr></thead><tbody>${result.bands.map(band=>`<tr><th scope="row">${Math.round(band.lower*100)}% to ${band.includes_upper?'':'under '}${Math.round(band.upper*100)}%</th><td>${band.games}</td><td>${percent(band.mean_probability)}</td><td>${percent(band.home_win_rate)}</td><td>${display(band.expected_home_wins)} / ${band.actual_home_wins}</td></tr>`).join('')}</tbody></table></div>`).join('')}
    <p class="feed-status">For log loss only, probabilities are bounded to 0.000001–0.999999 so an endpoint prediction has a finite score. No error bars or statistical superiority claims are made.</p>
    ${marketComparisonHTML(games,escape)}</div>`;
}
