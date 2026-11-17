import {gameLink} from './navigation.mjs';
import {loadArchiveSeason} from './archive.mjs';

const probability=value=>Number.isFinite(value)&&value>=0&&value<=1;
const forDog=(snapshot,value)=>snapshot.underdog_side==='home'?value:1-value;
const savedFinal=game=>game.watch?.state==='saved'&&game.watch.in_cohort===true&&game.final&&
  Number.isInteger(game.final.home)&&Number.isInteger(game.final.away)&&game.final.home!==game.final.away;

export function upsetOutcome(game) {
  const side=game.watch?.snapshot?.underdog_side;
  if(!game.final||!['home','away'].includes(side)||![game.final.home,game.final.away].every(Number.isInteger)||game.final.home===game.final.away) return null;
  const margin=game.final[side]-game.final[side==='home'?'away':'home'];
  if(margin>0) return 'win';
  if(margin>=-5||game.overtime===true) return 'close_loss';
  return game.overtime===false?'other_loss':'unclassified_loss';
}

export function inResearchPriceRange(snapshot) {
  if(!snapshot||!['home','away'].includes(snapshot.underdog_side)||!probability(snapshot.market_probability)) return false;
  const q=forDog(snapshot,snapshot.market_probability),moneyline=snapshot[`${snapshot.underdog_side}_moneyline`];
  return q<.5&&(q<=.45||Number.isInteger(moneyline)&&moneyline>=120);
}

const readableReason = value => String(value).replaceAll('A current DARKO rating snapshot and projected rotations for both teams are needed.', 'Current DARKO player ratings or expected minutes are missing or out of date for one or both teams.')
  .replaceAll('The time to save this game’s comparison passed before Upset Watch tracking began.', 'Tracking began after this game’s saving deadline.')
  .replaceAll('No snapshot was saved in the 60–50 minute capture window.', 'No comparison was saved 50–60 minutes before tipoff.')
  .replaceAll('A schedule and market retrieval within 10 minutes is required.', 'The schedule or sportsbook odds are out of date. Refresh to check again.');

export function pregameEvidence(snapshot) {
  const {form,availability}=snapshot.evidence??{},side=snapshot.underdog_side,other=side==='home'?'away':'home';
  const formKnown=form?.available&&[form.home_margin,form.away_margin].every(Number.isFinite);
  return {form:formKnown?{available:true,dog:form[`${side}_margin`],opponent:form[`${other}_margin`],
    dog_games:form[`${side}_games`],opponent_games:form[`${other}_games`],observed_at:form.observed_at,inputs_through:form.inputs_through}:
    {available:false,reason:form?.reason??'No recent team results were saved with this comparison.'},
    availability:availability?.available?{...availability,dog:availability[side],opponent:availability[other]}:
    {available:false,reason:availability?.reason??'No player availability reports were saved with this comparison.'}};
}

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
  const research=rows.filter(game=>inResearchPriceRange(game.watch.snapshot));
  const outcomes={win:0,close_loss:0,other_loss:0,unclassified_loss:0};
  for(const game of rows) {const outcome=upsetOutcome(game);if(outcome) outcomes[outcome]++;}
  return {n:rows.length,wins:rows.reduce((sum,game)=>sum+won(game),0),
    outcomes,research:{n:research.length,market:score(research,'market_probability'),darko:score(research,'darko_probability')},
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
  return games.map(game=>{
    if(game.watch?.state!=='preview') return game;
    if(!Number.isFinite(Date.parse(game.watch.valid_until))||Date.parse(game.watch.valid_until)<=now||
      Date.parse(game.tipoff)<=now||now-Date.parse(game.watch.snapshot?.source_retrieved_at)>600000)
      return {...game,watch:{...game.watch,state:'unavailable',snapshot:undefined,reason:'This preview has expired. Refresh for the latest comparison.'}};
    const evidence={...game.watch.snapshot?.evidence};
    let changed=false;
    for(const key of ['form','availability']) if(evidence[key]?.available&&Date.parse(evidence[key].valid_until)<=now) {
      evidence[key]={available:false,reason:'This pregame information has expired. Refresh for current information.'};changed=true;
    }
    return changed?{...game,watch:{...game.watch,snapshot:{...game.watch.snapshot,evidence}}}:game;
  });
}

export function setupUpsets({json,escape,dateLabel,team}) {
  const $=id=>document.getElementById(id);
  const range=$('upset-range'),view=$('upset-view'),sort=$('upset-sort'),search=$('upset-search');
  const list=$('upset-games'),status=$('upset-status'),results=$('upset-results');
  const pct=value=>probability(value)?`${(100*value).toFixed(1)}%`:'Unavailable';
  const number=value=>Number.isFinite(value)?value.toFixed(3):'Unavailable';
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
    const nextExpiry=Math.min(...current.filter(game=>game.watch?.state==='preview').flatMap(game=>
      [game.watch.valid_until,...Object.values(game.watch.snapshot.evidence??{}).filter(value=>value.available).map(value=>value.valid_until)]
        .map(Date.parse).filter(Number.isFinite)));
    if(Number.isFinite(nextExpiry)) expiryTimer=setTimeout(render,Math.max(1,nextExpiry-now+1));
    const openGames=new Map([...list.querySelectorAll('[data-upset-game]')].map(element=>[element.dataset.upsetGame,[element.open,...[...element.querySelectorAll('details')].map(detail=>detail.open)]]));
    const openResults=[...results.querySelectorAll('details')].map(element=>element.open);
    const stats=upsetStats(data.games),saved=data.games.filter(game=>game.watch?.state==='saved').length;
    const row=(name,value)=>`<tr><th scope="row">${name}</th><td>${value.n}</td><td>${value.n?value.expected.toFixed(1):'Unavailable'}</td><td>${number(value.brier)}</td><td>${number(value.log_loss)}</td></tr>`;
    results.innerHTML=`<p class="feed-status">Range record · all games in this date range. Search, sorting and Show change only the list below. Upset wins and loss categories show saved comparisons only.</p><div class="upset-totals"><p><strong>${saved}</strong> saved comparisons</p><p><strong>${stats.n}</strong> completed</p><p><strong>${stats.wins}</strong> underdog wins</p></div>
      <details><summary>Results so far</summary>${stats.n?`<p>DARKO and the sportsbook use the same ${stats.n} completed games. A small sample cannot establish which is better.</p>`:'<p>No saved pregame comparisons have a final result yet. Results exclude earlier games and previews.</p>'}
      <div class="table-scroll" tabindex="0" role="region" aria-label="Underdog forecast evaluation"><table class="table model-weight-table"><caption>Saved pregame probabilities versus final results</caption><thead><tr><th scope="col">Forecast</th><th scope="col">Games</th><th scope="col">Expected wins</th><th scope="col">Brier error</th><th scope="col">Log loss</th></tr></thead><tbody>${row('Sportsbook',stats.market)}${row('DARKO',stats.darko)}</tbody></table></div>
      <p>Expected wins adds up the underdogs’ win chances: five teams at 40% would give two expected wins.</p><p>Brier error and log loss compare predicted chances with final results; lower values mean less error. Brier error measures squared probability error, while log loss penalizes confident mistakes more.</p>
      <p><strong>Outcomes:</strong> ${stats.outcomes.win} upset win${stats.outcomes.win===1?'':'s'} · ${stats.outcomes.close_loss} close loss${stats.outcomes.close_loss===1?'':'es'} · ${stats.outcomes.other_loss} other loss${stats.outcomes.other_loss===1?'':'es'}${stats.outcomes.unclassified_loss?` · ${stats.outcomes.unclassified_loss} loss${stats.outcomes.unclassified_loss===1?'':'es'} with overtime unverified`:''}.</p>
      <p>A close loss means losing by five or fewer points, or losing in overtime. It counts as a loss. The models do not estimate the chance of a close loss.</p>
      ${stats.team.n?`<p>Team model available in ${stats.team.n} of these ${stats.n} games. On that same subset: Team Brier ${number(stats.team.brier)}, sportsbook ${number(stats.team_market.brier)}; Team log loss ${number(stats.team.log_loss)}, sportsbook ${number(stats.team_market.log_loss)}.</p>`:'<p>No completed games have both a Team forecast and a sportsbook forecast yet.</p>'}
      <details><summary>Odds covered by the historical study</summary><p>The five-season study used underdog moneylines of +120 or higher, or a win chance of 45% or less after removing the bookmaker’s margin. ${stats.research.n} saved completed comparisons meet that rule using odds when saved.</p>
      ${stats.research.n?`<p>On those same games: DARKO Brier ${number(stats.research.darko.brier)}, sportsbook ${number(stats.research.market.brier)}; DARKO log loss ${number(stats.research.darko.log_loss)}, sportsbook ${number(stats.research.market.log_loss)}.</p>`:''}
      <p>These games form a subset of Upset Watch. Our saved comparisons do not recreate the study’s closing-price results.</p></details>
      <details><summary>Win rates by sportsbook chance</summary><div class="table-scroll" tabindex="0" role="region" aria-label="Calibration by sportsbook underdog chance"><table class="table model-weight-table"><caption>Groups use saved sportsbook probabilities. Averages describe this sample.</caption><thead><tr><th scope="col">Sportsbook group</th><th scope="col">Games</th><th scope="col">Actual win rate</th><th scope="col">Average sportsbook chance</th><th scope="col">Average DARKO chance</th></tr></thead><tbody>${stats.bands.map(band=>`<tr><th scope="row">${band.low===0?`Under ${band.high*100}%`:`${band.low*100}% to below ${band.high*100}%`}</th><td>${band.n}</td><td>${band.n?pct(band.wins/band.n):'Unavailable'}</td><td>${band.n?pct(band.market.expected/band.n):'Unavailable'}</td><td>${band.n?pct(band.darko.expected/band.n):'Unavailable'}</td></tr>`).join('')}</tbody></table></div><p>Win rates can swing in small groups. We have not calculated a range showing how uncertain each win rate is.</p></details></details>`;
    const terms=search.value.toLowerCase().trim().split(/\s+/).filter(Boolean);
    const outcomeFilter={wins:'win',close:'close_loss',other:'other_loss',unclassified:'unclassified_loss'}[view.value];
    const visible=current.filter(game=>terms.every(term=>[game.home,game.away,game.home_abbr,game.away_abbr,game.date,dateLabel(game.date)].join(' ').toLowerCase().includes(term))&&
      (view.value!=='upcoming'||(!game.final&&Date.parse(game.tipoff)>now))&&
      (view.value!=='completed'||game.final)&&(view.value!=='saved'||game.watch?.state==='saved')&&
      (!outcomeFilter||savedFinal(game)&&upsetOutcome(game)===outcomeFilter));
    const games=rankUpsets(visible,sort.value);
    const cohort=current.filter(game=>game.watch?.in_cohort===true);
    const unavailable=cohort.filter(game=>game.watch?.state==='unavailable').length;
    status.textContent=`${cohort.length} eligible games · ${saved} saved · ${unavailable} unavailable${data.collection_started_at?'':' · Collection has not started'}${failed?' · Refresh failed; showing last loaded data':''}`;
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
      const evidence=usable?pregameEvidence(snapshot):null,opponent=side?label(game,side==='home'?'away':'home'):null;
      const signed=value=>`${value>0?'+':''}${value.toFixed(1)}`;
      const outcome=upsetOutcome(game),outcomeText={win:'Upset win',close_loss:'Close loss',other_loss:'Other loss',unclassified_loss:'Loss · overtime unverified'}[outcome];
      const context=usable?`<section class="upset-evidence" aria-label="Saved pregame context"><h4>Pregame context</h4><dl>
        <div><dt>Recent team results</dt><dd>${evidence.form.available?`${escape(name)} ${signed(evidence.form.dog)} · ${escape(opponent)} ${signed(evidence.form.opponent)} points per game.
          <span>Average points scored minus points allowed over ${escape(name)}’s previous ${evidence.form.dog_games} games and ${escape(opponent)}’s previous ${evidence.form.opponent_games} games. Positive values mean the team outscored its opponents.</span>`:escape(evidence.form.reason)}</dd></div>
        <div><dt>Players reported out</dt><dd>${evidence.availability.available?`${escape(name)} ${evidence.availability.dog.count} · ${escape(opponent)} ${evidence.availability.opponent.count}.
          <span>Recent Sleeper reports of players out for medical reasons. Coverage is unknown, so a zero count cannot confirm a healthy roster. Counts give no measure of player quality.</span>`:escape(evidence.availability.reason)}</dd></div>
      </dl><p class="feed-status">This pregame information does not change the probabilities or establish a reason for the gap between DARKO and the sportsbook.</p></section>`:'';
      const text=usable?(p>.5?'DARKO favors the sportsbook underdog.':p===.5?'DARKO sees an even matchup.':'DARKO favors the opponent.')+' '+
        (Math.abs(p-q)<.0005?'DARKO and the sportsbook give about the same chance.':`DARKO is ${(Math.abs(p-q)*100).toFixed(1)} percentage points ${p>q?'higher':'lower'} than the sportsbook.`):'';
      const tag=game.final?`Final · ${game.final.away}–${game.final.home}`:time(game.tipoff);
      const body=usable?`<div class="upset-probabilities">${[['DARKO',p],['Team (original)',t],['Sportsbook',q]].map(([name,value])=>`<div><span>${name}</span><strong>${pct(value)}</strong></div>`).join('')}</div><p>${escape(text)}</p>
        ${t===null?`<p class="feed-status">Team model unavailable: ${escape(snapshot.team_unavailable_reason??'No current Team forecast was available when saved.')}</p>`:''}
        ${game.final?`<p class="upset-outcome"><strong>${escape(outcomeText)} · ${escape(name)} ${game.final[side]>game.final[side==='home'?'away':'home']?'won':'lost'}.</strong> ${p===.5?'DARKO made no winner pick.':`DARKO’s winner pick was ${(p>.5)===(game.final[side]>game.final[side==='home'?'away':'home'])?'correct':'incorrect'}.`}</p>`:''}
        <p class="feed-status">${inResearchPriceRange(snapshot)?'These odds fall within the historical study’s range.':'This underdog’s odds fall outside the historical study’s range.'}</p>
        ${context}
        ${(snapshot.context??[]).slice(0,2).map(note=>`<p class="feed-status">${escape(note)}</p>`).join('')}
        <details><summary>Sources and saved times</summary><p>${watch.state==='saved'?'Saved':'Preview calculated'} ${time(snapshot.issued_at)}. Prices retrieved ${time(snapshot.source_retrieved_at)}. ${escape(snapshot.bookmaker)} moneylines (odds for an outright win), including overtime.</p>
        <p>Prices: ${escape(label(game,'away'))} ${snapshot.away_moneyline>0?'+':''}${escape(snapshot.away_moneyline)} · ${escape(label(game,'home'))} ${snapshot.home_moneyline>0?'+':''}${escape(snapshot.home_moneyline)}. The source does not give the time of the quote.</p>
        <p>We remove the bookmaker’s markup and adjust the two win chances to add up to 100%. These estimated win chances are not betting recommendations. DARKO and Team forecasts appear separately, without extra adjustments.</p>
        <p>DARKO ratings through ${escape(snapshot.sources?.darko?.ratings_through??snapshot.sources?.ratings_through??'unavailable')}. The Team forecast uses its original inputs; the Today page may also show an injury adjustment.</p>
        ${evidence.form.available?`<p>Recent results captured ${time(evidence.form.observed_at)}, using completed game dates through ${escape(evidence.form.inputs_through)}.</p>`:''}
        ${evidence.availability.available?`<p>Sleeper reports checked ${time(evidence.availability.observed_at)}. The source gives news update times, but no publication times for game-specific reports. The historical study used NBA injury reports, which differ from these Sleeper reports.</p>
          <ul>${[...evidence.availability.dog.reports,...evidence.availability.opponent.reports].map(report=>`<li>${escape(report.athlete)} · news updated ${time(report.news_updated_at)}</li>`).join('')}</ul>`:''}
        ${/^https:\/\/www\.espn\.com\/nba\/game\/_\/gameId\/\d+$/.test(snapshot.source_url??'')?`<a href="${escape(snapshot.source_url)}">Odds source via ESPN</a>`:''}</details>`:
        `<p>${escape(readableReason(watch.reason??'No eligible pregame comparison was saved.'))}</p>`;
      return `<details class="archive-game upset-game" data-upset-game="${escape(game.game_id)}"><summary><span class="upset-heading">${safeLogo?`<img class="upset-logo" src="${escape(logo)}" alt="" width="32" height="32" loading="lazy" decoding="async">`:''}<strong>${title}</strong><span class="upset-state">${watch.state==='preview'?'Preview · not scored':watch.state==='saved'?'Saved pregame':watch.state==='outside'?'Not tracked':'Unavailable'}${usable&&outcomeText?` · ${escape(outcomeText)}`:''}</span></span><span class="archive-game-date">${escape(dateLabel(game.date))} · ${escape(tag)}</span>${name?`<span class="upset-matchup">${escape(label(game,'away'))} at ${escape(label(game,'home'))}</span><span class="vegas-comparison">DARKO ${pct(p)} · Team ${pct(t)} · Sportsbook ${pct(q)}</span>`:''}</summary><div class="archive-game-body"><p><a href="${escape(gameLink(game))}">Saved forecasts, prices and result</a></p>${body}</div></details>`;
    }).join(''):(view.value==='upcoming'&&!search.value.trim()?'<p class="archive-chart-empty">No upcoming games remain in this range.</p><button type="button" id="upset-completed">View completed games</button>':'<p class="archive-chart-empty">No games match. Clear the search or try another date range.</p>');
    $('upset-completed')?.addEventListener('click',()=>{view.value='completed';render();});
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
  async function openView(route) {
    if(route.month) {range.innerHTML+=`<option value="${escape(route.month)}">Requested range</option>`;range.value=route.month;}
    search.value=route.q??'';
    if(route.view&&[...view.options].some(option=>option.value===route.view)) view.value=route.view;
    if(route.sort&&[...sort.options].some(option=>option.value===route.sort)) sort.value=route.sort;
    limit=30;await refresh();render();
  }
  return {refresh,openView};
}
