import {loadArchiveSeason} from './archive.mjs';

const probability=value=>Number.isFinite(value)&&value>=0&&value<=1;
const forDog=(snapshot,value)=>snapshot.underdog_side==='home'?value:1-value;
const savedFinal=game=>game.watch?.state==='saved'&&game.watch.in_cohort===true&&game.final&&
  Number.isInteger(game.final.home)&&Number.isInteger(game.final.away)&&game.final.home!==game.final.away;

export function upsetStats(games) {
  const rows=games.filter(savedFinal).filter(game=>['market_probability','darko_probability'].every(key=>probability(game.watch.snapshot[key])));
  const won=game=>Number(game.final[game.watch.snapshot.underdog_side]>game.final[game.watch.snapshot.underdog_side==='home'?'away':'home']);
  const score=(sample,key)=>{
    let expected=0,brier=0,log_loss=0;
    for(const game of sample) {
      const p=forDog(game.watch.snapshot,game.watch.snapshot[key]),y=won(game);
      expected+=p;brier+=(p-y)**2;
      const bounded=Math.min(1-1e-15,Math.max(1e-15,p));
      log_loss-=y*Math.log(bounded)+(1-y)*Math.log(1-bounded);
    }
    return {n:sample.length,expected,brier:sample.length?brier/sample.length:null,log_loss:sample.length?log_loss/sample.length:null};
  };
  const team=rows.filter(game=>probability(game.watch.snapshot.team_probability));
  return {n:rows.length,wins:rows.reduce((sum,game)=>sum+won(game),0),
    market:score(rows,'market_probability'),darko:score(rows,'darko_probability'),
    team:score(team,'team_probability'),team_market:score(team,'market_probability'),
    bands:[[0,.2],[.2,.3],[.3,.4],[.4,.5]].map(([low,high])=>{
      const sample=rows.filter(game=>{
        const q=forDog(game.watch.snapshot,game.watch.snapshot.market_probability);return q>=low&&q<high;
      });
      return {low,high,n:sample.length,wins:sample.reduce((sum,game)=>sum+won(game),0),
        market:score(sample,'market_probability'),darko:score(sample,'darko_probability')};
    })};
}

export function rankUpsets(games,sort='market') {
  const key=game=>{
    const row=game.watch?.snapshot;
    if(!row||!['saved','preview'].includes(game.watch.state)) return -Infinity;
    const q=forDog(row,row.market_probability),p=forDog(row,row.darko_probability);
    return sort==='darko'?p:sort==='difference'?p-q:q;
  };
  return [...games].sort((a,b)=>key(b)-key(a)||a.tipoff.localeCompare(b.tipoff)||a.game_id.localeCompare(b.game_id));
}

export function expireUpsetPreviews(games,now) {
  return games.map(game=>game.watch?.state==='preview'&&
    (!Number.isFinite(Date.parse(game.watch.valid_until))||Date.parse(game.watch.valid_until)<=now||
      Date.parse(game.tipoff)<=now||now-Date.parse(game.watch.snapshot?.source_retrieved_at)>600000)?
    {...game,watch:{...game.watch,state:'unavailable',snapshot:undefined,reason:'This preview has expired. Refresh for the latest comparison.'}}:game);
}

export function setupUpsets({json,escape,dateLabel,team}) {
  const $=id=>document.getElementById(id);
  const range=$('upset-range'),view=$('upset-view'),sort=$('upset-sort'),search=$('upset-search');
  const list=$('upset-games'),status=$('upset-status'),results=$('upset-results');
  const pct=value=>probability(value)?`${(100*value).toFixed(1)}%`:'Unavailable';
  const number=value=>Number.isFinite(value)?value.toFixed(3):'—';
  const time=value=>Number.isFinite(Date.parse(value))?new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',month:'short',day:'numeric',hour:'numeric',minute:'2-digit',timeZoneName:'short'}).format(new Date(value)):'Unavailable';
  const delta=value=>`${value>0?'+':value<0?'−':''}${Math.abs(100*value).toFixed(1)} percentage points`;
  let data,loading=false,failed=false,limit=30,clockSkew=0,expiryTimer;
  const label=(game,side)=>game[side]??game[`${side}_id`];
  function render() {
    if(!data) return;
    const focusable='summary,a[href],[tabindex]';
    const active=document.activeElement,activeGame=active?.closest('[data-upset-game]');
    const focusRoot=activeGame??(results.contains(active)?results:null);
    const focusIndex=focusRoot?[...focusRoot.querySelectorAll(focusable)].indexOf(active):-1;
    const now=Date.now()+clockSkew;
    const current=expireUpsetPreviews(data.games,now);
    clearTimeout(expiryTimer);
    const nextExpiry=Math.min(...current.filter(game=>game.watch?.state==='preview').map(game=>Date.parse(game.watch.valid_until)));
    if(Number.isFinite(nextExpiry)) expiryTimer=setTimeout(render,Math.max(1,nextExpiry-now+1));
    const openGames=new Map([...list.querySelectorAll('[data-upset-game]')].map(element=>[element.dataset.upsetGame,[element.open,...[...element.querySelectorAll('details')].map(detail=>detail.open)]]));
    const openResults=[...results.querySelectorAll('details')].map(element=>element.open);
    const stats=upsetStats(data.games),saved=data.games.filter(game=>game.watch?.state==='saved').length;
    const row=(name,value)=>`<tr><th scope="row">${name}</th><td>${value.n}</td><td>${value.n?value.expected.toFixed(1):'—'}</td><td>${number(value.brier)}</td><td>${number(value.log_loss)}</td></tr>`;
    results.innerHTML=`<div class="upset-totals"><p><strong>${saved}</strong> saved comparisons</p><p><strong>${stats.n}</strong> completed</p><p><strong>${stats.wins}</strong> underdog wins</p></div>
      <details><summary>Results so far</summary>${stats.n?`<p>Same ${stats.n} completed games for DARKO and the market. Small samples do not establish an advantage.</p>`:'<p>No completed saved comparisons yet. Earlier games and previews are not scored.</p>'}
      <div class="table-scroll" tabindex="0" role="region" aria-label="Underdog forecast evaluation"><table class="table model-weight-table"><caption>Saved pregame probabilities versus final results</caption><thead><tr><th scope="col">Forecast</th><th scope="col">Games</th><th scope="col">Expected wins</th><th scope="col">Brier error</th><th scope="col">Log loss</th></tr></thead><tbody>${row('Market',stats.market)}${row('DARKO',stats.darko)}</tbody></table></div>
      <p>Expected wins add up each team’s chances. Both error measures reward accurate probabilities; lower is better.</p>
      ${stats.team.n?`<p>Team model available in ${stats.team.n} of these ${stats.n} games. On that same subset: Team Brier ${number(stats.team.brier)}, market ${number(stats.team_market.brier)}; Team log loss ${number(stats.team.log_loss)}, market ${number(stats.team_market.log_loss)}.</p>`:'<p>No matched Team-model results yet.</p>'}
      <details><summary>Are similar underdogs winning as often as expected?</summary><div class="table-scroll" tabindex="0" role="region" aria-label="Calibration by market underdog chance"><table class="table model-weight-table"><caption>Groups fixed by saved market chance; averages are descriptive</caption><thead><tr><th scope="col">Market group</th><th scope="col">Games</th><th scope="col">Actual wins</th><th scope="col">Average market chance</th><th scope="col">Average DARKO chance</th></tr></thead><tbody>${stats.bands.map(band=>`<tr><th scope="row">${band.low*100}–under ${band.high*100}%</th><td>${band.n}</td><td>${band.n?pct(band.wins/band.n):'—'}</td><td>${band.n?pct(band.market.expected/band.n):'—'}</td><td>${band.n?pct(band.darko.expected/band.n):'—'}</td></tr>`).join('')}</tbody></table></div><p>These groups can be noisy. No uncertainty intervals or ranking advantage have been established.</p></details></details>`;
    const terms=search.value.toLowerCase().trim().split(/\s+/).filter(Boolean);
    const visible=current.filter(game=>terms.every(term=>[game.home,game.away,game.home_abbr,game.away_abbr,game.date,dateLabel(game.date)].join(' ').toLowerCase().includes(term))&&
      (view.value!=='upcoming'||(!game.final&&Date.parse(game.tipoff)>now))&&
      (view.value!=='completed'||game.final)&&(view.value!=='saved'||game.watch?.state==='saved'));
    const games=rankUpsets(visible,sort.value);
    const cohort=current.filter(game=>game.watch?.in_cohort===true);
    const unavailable=cohort.filter(game=>game.watch?.state==='unavailable').length;
    status.textContent=`${cohort.length} study games · ${saved} saved · ${unavailable} unavailable${data.collection_started_at?'':' · Collection has not started'}${failed?' · Refresh failed; showing last loaded data':''}`;
    list.innerHTML=games.length?games.slice(0,limit).map(game=>{
      const watch=game.watch??{state:'unavailable'},snapshot=watch.snapshot;
      const usable=snapshot&&['saved','preview'].includes(watch.state);
      const side=usable?snapshot.underdog_side:null;
      const name=side?label(game,side):null;
      const title=name?`${escape(name)} upset chance`:`${escape(label(game,'away'))} at ${escape(label(game,'home'))}`;
      const logo=side?team(game[`${side}_id`])?.logo:null;
      const safeLogo=typeof logo==='string'&&/^https:\/\/a\.espncdn\.com\/(i\/teamlogos\/nba\/|guid\/)[A-Za-z0-9/_-]+\.png$/.test(logo);
      const q=usable?forDog(snapshot,snapshot.market_probability):null,p=usable?forDog(snapshot,snapshot.darko_probability):null;
      const t=usable&&probability(snapshot.team_probability)?forDog(snapshot,snapshot.team_probability):null;
      const text=usable?(p>.5?'DARKO favors the market underdog.':p===.5?'DARKO sees an even matchup.':'DARKO still favors the opponent.')+' '+
        (Math.abs(p-q)<.0005?'DARKO and the market are nearly level.':`DARKO is ${delta(Math.abs(p-q))} ${p>q?'higher':'lower'} than the market.`):'';
      const tag=game.final?`Final · ${game.final.away}–${game.final.home}`:time(game.tipoff);
      const body=usable?`<div class="upset-probabilities">${[['Market',q],['DARKO',p],['Team (original)',t]].map(([name,value])=>`<div><span>${name}</span><strong>${pct(value)}</strong></div>`).join('')}</div><p>${escape(text)}</p>
        ${t===null?`<p class="feed-status">Team model unavailable: ${escape(snapshot.team_unavailable_reason??'A current Team estimate was not available at this observation.')}</p>`:''}
        ${game.final?`<p class="upset-outcome"><strong>${escape(name)} ${game.final[side]>game.final[side==='home'?'away':'home']?'won':'lost'}.</strong> ${p===.5?'DARKO made no winner pick.':`DARKO’s winner pick was ${(p>.5)===(game.final[side]>game.final[side==='home'?'away':'home'])?'correct':'incorrect'}.`}</p>`:''}
        ${(snapshot.context??[]).slice(0,2).map(note=>`<p class="feed-status">${escape(note)}</p>`).join('')}
        <details><summary>Source and saved comparison</summary><p>${watch.state==='saved'?'Saved':'Preview calculated'} ${time(snapshot.issued_at)}. Prices retrieved ${time(snapshot.source_retrieved_at)}. ${escape(snapshot.bookmaker)} full-game moneylines, including overtime.</p>
        <p>Prices: ${escape(label(game,'away'))} ${snapshot.away_moneyline>0?'+':''}${escape(snapshot.away_moneyline)} · ${escape(label(game,'home'))} ${snapshot.home_moneyline>0?'+':''}${escape(snapshot.home_moneyline)}. Exact quote time is unknown.</p>
        <p>The market chance removes the bookmaker’s margin proportionally. It is an estimate, not the true chance or a betting recommendation. Team and DARKO forecasts are shown separately; no extra bonuses are added.</p>
        <p>DARKO ratings through ${escape(snapshot.sources?.darko?.ratings_through??snapshot.sources?.ratings_through??'unavailable')}. The Team forecast uses its original inputs; the Today page may also show an injury adjustment.</p>
        ${/^https:\/\/www\.espn\.com\/nba\/game\/_\/gameId\/\d+$/.test(snapshot.source_url??'')?`<a href="${escape(snapshot.source_url)}">Odds source via ESPN</a>`:''}</details>`:
        `<p>${escape(watch.reason??'No eligible pregame comparison was saved.')}</p>`;
      return `<details class="archive-game upset-game" data-upset-game="${escape(game.game_id)}"><summary><span class="upset-heading">${safeLogo?`<img class="upset-logo" src="${escape(logo)}" alt="" width="32" height="32" loading="lazy" decoding="async">`:''}<strong>${title}</strong><span class="upset-state">${watch.state==='preview'?'Preview · not scored':watch.state==='saved'?'Saved pregame':watch.state==='outside'?'Outside study':'Unavailable'}</span></span><span class="archive-game-date">${escape(dateLabel(game.date))} · ${escape(tag)}</span>${name?`<span class="upset-matchup">${escape(label(game,'away'))} at ${escape(label(game,'home'))}</span><span class="vegas-comparison">Market ${pct(q)} · DARKO ${pct(p)} · Team ${pct(t)}</span>`:''}</summary><div class="archive-game-body">${body}</div></details>`;
    }).join(''):'<p class="archive-chart-empty">No games match this view.</p>';
    $('upset-more').hidden=games.length<=limit;
    [...results.querySelectorAll('details')].forEach((element,index)=>{element.open=openResults[index]??false;});
    for(const element of list.querySelectorAll('[data-upset-game]')) {
      const open=openGames.get(element.dataset.upsetGame);
      if(open) {element.open=open[0];[...element.querySelectorAll('details')].forEach((detail,index)=>{detail.open=open[index+1]??false;});}
    }
    if(focusRoot&&focusIndex>=0) {
      const root=activeGame?[...list.querySelectorAll('[data-upset-game]')].find(element=>element.dataset.upsetGame===activeGame.dataset.upsetGame):results;
      const target=root?.querySelectorAll(focusable)[focusIndex];
      (target?.tagName===active.tagName?target:root?.querySelector('summary'))?.focus({preventScroll:true});
    }
  }
  async function refresh() {
    if(loading) return;
    loading=true;range.disabled=true;list.setAttribute('aria-busy','true');
    try {
      const selected=range.value;
      let next=await json(`/api/upsets${selected&&selected!=='season'?`?month=${encodeURIComponent(selected)}`:''}`);
      if(selected==='season') next=await loadArchiveSeason(json,next,'/api/upsets');
      const months=[];
      for(let date=new Date(next.start.slice(0,7)+'-01T12:00:00Z');date.toISOString().slice(0,7)<=next.today.slice(0,7);date.setUTCMonth(date.getUTCMonth()+1)) months.unshift(date.toISOString().slice(0,7));
      range.innerHTML='<option value="season">Full regular season</option>'+months.map(month=>`<option value="${month}">${escape(new Intl.DateTimeFormat('en-US',{month:'long',year:'numeric',timeZone:'UTC'}).format(new Date(month+'-01')))}</option>`).join('');
      range.value=next.month;data=next;clockSkew=Date.parse(next.server_time)-Date.now();failed=false;render();
    } catch {failed=true;if(data) {range.value=data.month;render();}else status.textContent='Upset Watch is unavailable. Try Refresh.';}
    finally {loading=false;range.disabled=!data;list.removeAttribute('aria-busy');}
  }
  for(const control of [view,sort,search]) control.addEventListener(control===search?'input':'change',()=>{limit=30;render();});
  range.addEventListener('change',()=>{limit=30;refresh();});
  $('upset-more').addEventListener('click',()=>{limit+=30;render();});
  setInterval(()=>{if(!document.hidden&&!$('upsets').hidden) render();},60000);
  return {refresh};
}
