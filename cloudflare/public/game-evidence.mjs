const time=value=>Number.isFinite(Date.parse(value))?new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',dateStyle:'medium',timeStyle:'short'}).format(new Date(value)):'Unavailable';
const price=value=>Number.isFinite(value)?`${value>0?'+':''}${value}`:'Unavailable';
export function evidenceHTML(data,escape) {
  const selected=data.checkpoints.filter(row=>row.selected);
  const records=selected.map(row=>{
    const name=row.family==='darko'?'DARKO':'Team';
    const sources=Object.entries(row.source_times??{}).map(([key,value])=>`${escape(key.replaceAll('_',' '))}: ${time(value)}`).join(' · ');
    const pieces=Object.entries(row.components??{}).filter(([key,values])=>key!=='unit'&&Array.isArray(values)&&values.length);
    return `<section><h5>${name} ${row.target==='win'?'win chance':'score'}</h5><p>Saved ${time(row.issued)} New York time. ${row.horizon==='final120'?'Within two hours of scheduled tipoff.':'Earlier pregame checkpoint.'}</p>${Number.isFinite(row.projected_possessions)?`<p>Projected possessions per team: ${row.projected_possessions.toFixed(1)}. More possessions raise both teams’ scoring opportunities.</p>`:''}${sources?`<p class="feed-status">${sources}</p>`:''}${row.minute_assumptions?.length?`<p>Missing projected minutes treated as zero: ${row.minute_assumptions.map(player=>escape(player.name)).join(', ')}.</p>`:''}${pieces.length?pieces.map(([key,values])=>`<div class="table-scroll" tabindex="0" role="region" aria-label="${name} ${key} score components"><table class="table"><caption>${name} ${key==='home'?'home points':key==='away'?'away points':key==='margin'?'home scoring margin':'combined points'} · point contributions</caption><thead><tr><th scope="col">Input</th><th scope="col">Points</th></tr></thead><tbody>${values.map(item=>`<tr><th scope="row">${escape(item.label)}</th><td>${item.value.toFixed(2)}</td></tr>`).join('')}<tr><th scope="row">Sum before display rounding</th><td>${values.reduce((sum,item)=>sum+item.value,0).toFixed(2)}</td></tr></tbody></table></div>`).join(''):row.target==='score'?'<p class="feed-status">A score breakdown was not retained for this forecast.</p>':''}</section>`;
  }).join('');
  const markets=[...data.markets.pregame,...(data.markets.closing?[data.markets.closing]:[])];
  return `<details class="game-inputs"><summary>Saved inputs and prices</summary>${records||'<p>No original forecast checkpoints retained. Any rebuilt estimates are identified above.</p>'}<p class="feed-status">${escape(data.availability.reason)} Current player reports are not historical inputs.</p>${markets.length?`<div class="table-scroll" tabindex="0" role="region" aria-label="Saved sportsbook prices"><table class="table"><caption>Home and away moneylines, including overtime. A closing reference is not the price used to make a pick.</caption><thead><tr><th scope="col">Source</th><th scope="col">Home</th><th scope="col">Away</th><th scope="col">Timing</th></tr></thead><tbody>${markets.map(row=>`<tr><th scope="row">${escape(row.bookmaker)}</th><td>${price(row.home_moneyline)}</td><td>${price(row.away_moneyline)}</td><td>${row.kind==='source_reported_close'?'Source-reported closing reference':'Saved pregame'} · retrieved ${time(row.source_retrieved_at)}</td></tr>`).join('')}</tbody></table></div>`:'<p>No matching saved prices available.</p>'}<p><a href="#today">Current forecasts</a> · <a href="#players">Current player reports</a></p></details>`;
}
export async function loadGameEvidence(element,game,json,escape) {
  if(!element||element.dataset.loaded) return;
  element.dataset.loaded='loading';element.textContent='Loading saved inputs…';
  try {
    const data=await json('/api/game?'+new URLSearchParams({date:game.date,game:game.game_id}));
    element.innerHTML=evidenceHTML(data,escape);element.dataset.loaded='true';
  } catch {delete element.dataset.loaded;element.textContent='Saved inputs could not load. Close and reopen this game to retry.';}
}
