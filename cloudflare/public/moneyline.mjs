const signed=value=>`${value<0?'−':'+'}$${Math.abs(value).toFixed(2)}`;
const odds=value=>`${value>0?'+':'−'}${Math.abs(value)}`;
const time=value=>new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',hour:'numeric',minute:'2-digit',timeZoneName:'short'}).format(new Date(value));
const BOOKS=['FanDuel','DraftKings','Caesars'];
const decimalPrice=value=>Number.isInteger(value)&&Math.abs(value)>=100&&Math.abs(value)<=100000?value>0?1+value/100:1+100/-value:null;
export function usableBookPreferences(value) {
  return Array.isArray(value)?BOOKS.filter(book=>value.includes(book)):BOOKS;
}
export function moneylineView(data,now,selectedBooks=null) {
  const games=(data?.games??[]).filter(game=>game.valid_until>now&&Date.parse(game.tipoff)>now).map(game=>({...game,
    quotes:Object.fromEntries(Object.entries(game.quotes).map(([book,quote])=>[book,(selectedBooks===null||selectedBooks.includes(book))&&quote?.valid_until>now?quote:null]))}));
  for(const game of games) game.best_prices=Object.fromEntries(['home','away'].map(side=>{
    const available=Object.values(game.quotes).filter(quote=>quote&&decimalPrice(quote[side]?.odds));
    available.sort((a,b)=>decimalPrice(b[side].odds)-decimalPrice(a[side].odds)||a.bookmaker.localeCompare(b.bookmaker));
    return [side,available[0]?.bookmaker??null];
  }));
  const candidates=games.flatMap(game=>Object.values(game.quotes).filter(Boolean).flatMap(quote=>['home','away'].map(side=>({
    game,quote,side,value:quote[side]})))).filter(row=>Number.isFinite(row.value.expected_return));
  candidates.sort((a,b)=>b.value.expected_return-a.value.expected_return||a.game.tipoff.localeCompare(b.game.tipoff)||a.quote.bookmaker.localeCompare(b.quote.bookmaker));
  return {games,best:candidates.find(row=>row.value.verdict==='positive')??null,count:candidates.length};
}

export function setupMoneylines({json,escape,safeSource}) {
  const section=document.getElementById('moneyline-value'),root=document.getElementById('moneyline-games'),status=document.getElementById('moneyline-status');
  let data=null,loading=false,enabled=false,clockSkew=0,failed=false,nextExpiry=Infinity,selectedBooks=BOOKS;
  try {selectedBooks=usableBookPreferences(JSON.parse(localStorage.getItem('nba-usable-books')));} catch { /* Storage is optional. */ }
  const preferences=document.getElementById('moneyline-book-preferences');
  if(preferences) {
    preferences.innerHTML=`<fieldset><legend>Sportsbooks I can use</legend>${BOOKS.map(book=>`<label><input type="checkbox" value="${book}" ${selectedBooks.includes(book)?'checked':''}> ${book}</label>`).join(' ')}<p class="feed-status">Saved on this device. Filters this comparison only; saved policy picks stay unchanged.</p></fieldset>`;
    preferences.addEventListener('change',event=>{
      if(event.target?.type!=='checkbox'||!BOOKS.includes(event.target.value)) return;
      selectedBooks=BOOKS.filter(book=>book===event.target.value?event.target.checked:selectedBooks.includes(book));
      try {localStorage.setItem('nba-usable-books',JSON.stringify(selectedBooks));} catch { /* The current view still works. */ }
      render();
    });
  }
  const now=()=>Date.now()+clockSkew;
  function render() {
    if(!data) return;
    const view=moneylineView(data,now(),selectedBooks);
    nextExpiry=Math.min(...view.games.flatMap(game=>[game.valid_until,...Object.values(game.quotes).filter(Boolean).map(quote=>quote.valid_until)]));
    status.textContent=failed?'Could not refresh prices. Unexpired snapshots remain below.':
      !data.schedule_fresh?'Waiting for an updated schedule.':`${view.games.length} upcoming game${view.games.length===1?'':'s'} · ${view.count} model-to-price comparisons. Prices are snapshots, not a live sportsbook feed.`;
    const books=data.books.filter(book=>selectedBooks.includes(book));
    const hint=document.getElementById('moneyline-scroll-hint');if(hint) hint.hidden=!view.games.length||!books.length;
    const best=document.getElementById('moneyline-best');
    best.textContent=!books.length?'Select a sportsbook to compare available prices.':view.count?'Raw DARKO comparisons only. The betting policy above decides which paper picks qualify.':'No valid model-and-price pairs to compare yet.';
    root.innerHTML=view.games.map(game=>{
      const price=(side,book)=>{
        const quote=game.quotes[book],value=quote?.[side];
        if(!value) return '<td class="moneyline-missing">Line unavailable</td>';
        const calculated=Number.isFinite(value.expected_return);
        const label=value.verdict==='positive'?'Positive model value':value.verdict==='negative'?'Negative model value':'Break-even';
        return `<td${calculated?` class="moneyline-${value.verdict}"`:''}><strong>${odds(value.odds)}</strong>${game.best_prices[side]===book?'<span>Best available payout</span>':''}${calculated?
          `<span>${(value.breakeven*100).toFixed(1)}% to break even</span><b>${signed(value.expected_return*100)}</b><span>per $100 · ${label}</span>`:'<span>DARKO estimate unavailable</span>'}</td>`;
      };
      const sources=Object.values(game.quotes).filter(Boolean).map(quote=>`<p>${escape(quote.bookmaker)}${quote.article?' Research article':quote.source_url?.startsWith('https://www.scoredy.com/')?' via Scoredy':' via ESPN'}: collected ${escape(time(quote.retrieved_at))}${quote.updated_at?`; source updated ${escape(time(quote.updated_at))}`:''}. ${safeSource(quote.source_url)?`<a href="${escape(quote.source_url)}" target="_blank" rel="noopener noreferrer">Source</a>`:''}</p>`).join('');
      return `<article class="moneyline-game"><h4>${escape(game.away)} at ${escape(game.home)}</h4><p class="feed-status">${escape(time(game.tipoff))} · Full game, including overtime</p>
        <div class="moneyline-table" role="region" aria-label="${escape(game.away)} at ${escape(game.home)} moneyline comparison" tabindex="0"><table><caption>Estimated net profit or loss per $100 wagered</caption>
        <thead><tr><th scope="col">Team</th><th scope="col">DARKO win chance</th>${books.map(book=>`<th scope="col">${escape(book)}</th>`).join('')}</tr></thead><tbody>
        ${['home','away'].map(side=>`<tr><th scope="row">${escape(game[side])}</th><td>${Number.isFinite(game.probability)?((side==='home'?game.probability:1-game.probability)*100).toFixed(1)+'%':'Unavailable'}</td>${books.map(book=>price(side,book)).join('')}</tr>`).join('')}</tbody></table></div>
        ${game.minute_assumptions?.length?`<p class="feed-status">DARKO assumes 0 minutes for ${game.minute_assumptions.map(player=>escape(player.name)).join(', ')} because projected minutes were missing.</p>`:''}
        ${sources?`<details class="pick-source"><summary>Price sources and times</summary>${sources}<p>Collection time is when we read the source. It does not confirm the price is still offered. Check the sportsbook before placing a bet.</p></details>`:''}</article>`;
    }).join('')||'<p>No upcoming games with current data. Completed games are excluded from this comparison.</p>';
  }
  async function refresh(show=true) {
    enabled=show;section.hidden=!show;
    if(!show||loading) return;
    render();loading=true;root.setAttribute('aria-busy','true');
    try {
      const next=await json('/api/moneylines');
      const server=Date.parse(next.server_time);
      if(!Number.isFinite(server)||!Array.isArray(next.games)||!Array.isArray(next.books)) throw new Error('Invalid moneyline data.');
      data=next;clockSkew=server-Date.now();failed=false;render();
    } catch {
      failed=true;
      if(data) render();else {status.textContent='Moneyline comparisons are unavailable. Select Refresh to try again.';root.innerHTML='';}
    } finally {loading=false;root.removeAttribute('aria-busy');}
  }
  // Remove expired comparisons even if the next request fails or a tab sleeps through tipoff.
  setInterval(()=>{if(enabled&&!document.hidden&&now()>=nextExpiry) render();},1000);
  document.addEventListener('visibilitychange',()=>{if(enabled&&!document.hidden) {render();void refresh();}});
  return {refresh};
}
