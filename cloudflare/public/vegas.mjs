import {teamLogo} from './team-logo.mjs';
import {gameLink} from './navigation.mjs';
import {loadArchiveSeason,pickResult} from './archive.mjs';

export function comparisonStats(games) {
  const sample=games.filter(game=>game.final&&Number.isFinite(game.market?.home_probability)&&Number.isFinite(game.comparison_probability));
  const stats=key=>{
    let correct=0,picks=0,error=0;
    for(const game of sample) {
      const p=key==='darko'?game.comparison_probability:game.market.home_probability;
      const won=game.final.home>game.final.away;
      error+=(p-Number(won))**2;
      if(p!==.5) {picks++;if((p>.5)===won) correct++;}
    }
    return {correct,picks,brier:sample.length?error/sample.length:null};
  };
  const disagreements=sample.filter(game=>game.comparison_probability!==.5&&game.market.home_probability!==.5&&
    (game.comparison_probability>.5)!==(game.market.home_probability>.5));
  return {games:sample.length,darko:stats('darko'),market:stats('market'),disagreements:disagreements.length,
    darko_disagreements_correct:disagreements.filter(game=>(game.comparison_probability>.5)===(game.final.home>game.final.away)).length};
}

export function setupVegas({json,escape,dateLabel}) {
  const $=id=>document.getElementById(id);
  const range=$('vegas-range'),view=$('vegas-view'),search=$('vegas-search'),status=$('vegas-status');
  const list=$('vegas-games'),summary=$('vegas-summary'),more=$('vegas-more');
  const pct=value=>Number.isFinite(value)?(100*value).toFixed(1)+'%':'Unavailable';
  const delta=value=>`${value>0?'+':value<0?'−':''}${Math.abs(value*100).toFixed(1)} percentage points`;
  const time=value=>new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',month:'short',day:'numeric',hour:'numeric',minute:'2-digit',timeZoneName:'short'}).format(new Date(value));
  let data,loading=false,limit=30;
  function render() {
    if(!data) return;
    summary.innerHTML='<p class="feed-status">Range record · all games in this date range. Search and Show change only the list below.</p>'+[['Pregame forecasts',data.games.filter(game=>game.comparable)],
      ['Comparisons made after the game',data.games.filter(game=>game.market?.kind==='retrospective')]].map(([title,games])=>{
      const stats=comparisonStats(games);
      const result=value=>`${value.correct} / ${value.picks} correct${value.picks?` · ${(100*value.correct/value.picks).toFixed(1)}%`:''}`;
      return `${title==='Pregame forecasts'?'<section><h3>Pregame forecasts</h3>':'<details class="retrospective-results"><summary>After-game comparisons · excluded from pregame performance</summary>'}${stats.games?`<p><strong>DARKO:</strong> ${result(stats.darko)}<br><strong>Sportsbook:</strong> ${result(stats.market)}</p>
        <p>${stats.disagreements?`Different winner picks: ${stats.disagreements}. DARKO picked the winner in ${stats.darko_disagreements_correct} of those games.`:'Both picked the same winner in every completed comparison.'}</p>
        <details><summary>Probability error</summary><p>DARKO ${stats.darko.brier.toFixed(3)} · Sportsbook ${stats.market.brier.toFixed(3)}. This checks how close the predicted chances were to the outcomes. The Brier score measures the average squared difference between the home win probability and the result (win = 1, loss = 0). Lower scores mean less error.</p></details>`:
        '<p>No completed comparisons yet.</p>'}${title==='Pregame forecasts'?'</section>':'</details>'}`;
    }).join('');
    const terms=search.value.toLowerCase().trim().split(/\s+/).filter(Boolean);
    const games=data.games.filter(game=>{
      const text=[game.home,game.away,game.home_abbr,game.away_abbr,game.date].join(' ').toLowerCase();
      const p=game.comparison_probability,q=game.market?.home_probability;
      return terms.every(term=>text.includes(term))&&(view.value!=='completed'||game.final)&&
        (view.value!=='upcoming'||(!game.final&&Date.parse(game.tipoff)>Date.now()))&&
        (view.value!=='opposite'||(Number.isFinite(p)&&Number.isFinite(q)&&p!==.5&&q!==.5&&(p>.5)!==(q>.5)));
    }).sort((a,b)=>Number(Boolean(a.final))-Number(Boolean(b.final))||(a.final?b.tipoff.localeCompare(a.tipoff):a.tipoff.localeCompare(b.tipoff)));
    list.innerHTML=games.length?games.slice(0,limit).map(game=>{
      const quote=game.market,p=game.comparison_probability,q=quote?.home_probability;
      const paired=Number.isFinite(p)&&Number.isFinite(q);
      const book=escape(quote?.bookmaker??'FanDuel');
      const home=escape(game.home??game.home_id),away=escape(game.away??game.away_id);
      const opposite=paired&&p!==.5&&q!==.5&&(p>.5)!==(q>.5);
      const underdog=q<.5?home:away;
      const higher=paired&&q!==.5&&(q<.5?p-q:q-p)>.0005;
      const tag=opposite?`DARKO favors the market underdog · ${underdog}`:higher?`DARKO gives the market underdog a higher chance · ${underdog}`:'';
      const showHome=higher?q<.5:p>=.5;
      const lean=paired?`<span class="vegas-comparison">${p===.5?'50–50 pick · ':''}${showHome?home:away}: DARKO ${pct(showHome?p:1-p)} · ${book} ${pct(showHome?q:1-q)} · ${delta(showHome?p-q:q-p)}</span>`:'';
      const names=[['away',away],['home',home]];
      const details=quote?`<p class="feed-status">${quote.kind==='retrospective'?(quote.closing?'After-game comparison · closing odds reported by ESPN':'After-game article prices · pregame timing unverified'):!Number.isFinite(quote.darko_probability)?'Published pregame prices · DARKO unavailable':quote.stale&&!game.final?'Last captured comparison · updates delayed':quote.closing?'DARKO saved before tipoff · closing odds reported by ESPN':'Latest captured pregame comparison'}</p>
        <div class="table-scroll" tabindex="0" role="region" aria-label="DARKO and sportsbook comparison"><table class="table model-weight-table vegas-table"><caption>Difference = DARKO chance minus sportsbook chance.</caption><thead><tr><th scope="col">Team</th><th scope="col">DARKO</th><th scope="col">${book}</th><th scope="col">Difference</th><th scope="col">Result</th></tr></thead><tbody>${names.map(([side,name])=>{
          const model=Number.isFinite(p)?side==='home'?p:1-p:null,book=side==='home'?q:1-q;
          return `<tr><th scope="row">${name}</th><td>${pct(model)}</td><td>${pct(book)}</td><td>${model===null?'Unavailable':delta(model-book)}</td><td>${game.final?(game.final[side]>game.final[side==='home'?'away':'home']?'Win':'Loss'):'Pending'}</td></tr>`;
        }).join('')}</tbody></table></div>
        ${game.final?`<p>DARKO ${pickResult(p,game.final)} · ${book} ${pickResult(q,game.final)}</p>`:''}
        ${paired?'':'<p>DARKO was unavailable when these prices were captured, so this comparison does not count toward results.</p>'}
        <details><summary>Prices and source</summary><p>${away}: ${quote.away_moneyline>0?'+':''}${quote.away_moneyline} · ${home}: ${quote.home_moneyline>0?'+':''}${quote.home_moneyline}</p>
        ${quote.bookmaker==='DraftKings'?`<p>${quote.closing?'ESPN reported these as the closing odds, the final prices before the game.':'Latest captured moneyline, the odds for an outright win.'} Price retrieved ${time(quote.source_retrieved_at)}. ${game.comparable?'DARKO prediction saved '+time(quote.captured_at)+'.':''} The source does not give the time of the quote.</p>`:`<p>Article updated ${time(quote.updated_at)}. Retrieved ${time(quote.source_retrieved_at??quote.captured_at)}. Comparison captured ${time(quote.captured_at)}. The source does not give the time of the price.</p>`}
        ${/^https:\/\/(www\.fanduel\.com\/research\/nba-predictions-odds-\d+-\d+-\d{4}|www\.espn\.com\/nba\/game\/_\/gameId\/\d+)$/.test(quote.source_url)?`<a href="${escape(quote.source_url)}">${book} source${quote.bookmaker==='DraftKings'?' via ESPN':''}</a>`:''}
        ${game.darko?.reconstructed&&quote.kind==='retrospective'?'<p>DARKO estimate recalculated using inputs saved before tipoff.</p>':''}</details>`:
        '<p>No sportsbook odds for an outright win are available for this game yet.</p>';
      return `<details class="archive-game vegas-game"><summary><span class="archive-game-date">${escape(dateLabel(game.date))}</span><strong>${teamLogo(game.away_id)}${away} at ${teamLogo(game.home_id)}${home}</strong><span class="archive-game-status">${game.final?`Final · ${game.final.away}–${game.final.home}`:escape(time(game.tipoff))}</span>${lean}${tag?`<span class="vegas-tag">${tag}</span>`:''}</summary><div class="archive-game-body"><p><a href="${escape(gameLink(game))}">Saved forecasts, prices and result</a></p>${details}</div></details>`;
    }).join(''):'<p class="archive-chart-empty">No games match this view.</p>';
    more.hidden=games.length<=limit;
  }
  async function refresh() {
    if(loading) return;
    loading=true;range.disabled=true;list.setAttribute('aria-busy','true');
    try {
      const selected=range.value;
      let next=await json(`/api/vegas${selected&&selected!=='season'?`?month=${encodeURIComponent(selected)}`:''}`);
      if(selected==='season') next=await loadArchiveSeason(json,next,'/api/vegas');
      const latest=next.today.slice(0,7),months=[];
      for(let date=new Date(next.start.slice(0,7)+'-01T12:00:00Z');date.toISOString().slice(0,7)<=latest;date.setUTCMonth(date.getUTCMonth()+1)) months.unshift(date.toISOString().slice(0,7));
      range.innerHTML='<option value="season">Full regular season</option>'+months.map(month=>`<option value="${month}">${escape(new Intl.DateTimeFormat('en-US',{month:'long',year:'numeric',timeZone:'UTC'}).format(new Date(month+'-01')))}</option>`).join('');
      range.value=next.month;range.disabled=false;
      data=next;
      status.textContent=`${next.games.filter(game=>game.market).length} of ${next.games.length} games with sportsbook prices`;
      render();
    } catch {if(data) range.value=data.month;status.textContent=data?'Could not refresh. Showing the last loaded comparisons.':'Comparisons are unavailable. Try Refresh.';}
    finally {loading=false;range.disabled=!data;list.removeAttribute('aria-busy');}
  }
  for(const control of [view,search]) control.addEventListener(control===search?'input':'change',()=>{limit=30;render();});
  range.addEventListener('change',()=>{limit=30;refresh();});
  more.addEventListener('click',()=>{limit+=30;render();});
  async function openView(route) {
    if(route.month) {range.innerHTML+=`<option value="${escape(route.month)}">Requested range</option>`;range.value=route.month;}
    search.value=route.q??'';
    if(route.view&&[...view.options].some(option=>option.value===route.view)) view.value=route.view;
    limit=30;await refresh();render();
  }
  return {refresh,openView};
}
