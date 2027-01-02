import {teamLogo} from './team-logo.mjs';
import {readPreferences,savePreferences} from './preferences.mjs';
import {PANELS,readRoute,gameLink,replaceView} from './navigation.mjs';
import {selectForecast} from './forecast.mjs';
import {setupArchive,loadArchiveSeason,archiveAccuracy,roundedScore} from './archive.mjs';
import {setupVegas} from './vegas.mjs';
import {setupUpsets} from './upset.mjs';
import {setupPicks} from './picks.mjs';

const $=id=>document.getElementById(id);
const escape=value=>String(value??'').replace(/[&<>"']/g,char=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
const safeNews=url=>typeof url==='string'&&/^https:\/\/([A-Za-z0-9-]+\.)*espn\.com\//.test(url)&&!/[\s\\]/.test(url);
const formatTime=value=>Number.isFinite(Date.parse(value))?new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',hour:'numeric',minute:'2-digit',timeZoneName:'short'}).format(new Date(value)):'';
const formatDate=value=>Number.isFinite(Date.parse(value))?new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',month:'short',day:'2-digit',year:'numeric'}).format(new Date(value)):'';
const gameDateFormat=new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',weekday:'short',month:'short',day:'2-digit'});
const dateLabel=date=>gameDateFormat.format(new Date(`${date}T12:00:00Z`));
const empty=(title,detail='')=>`<div class="empty-state"><h3>${escape(title)}</h3>${detail?`<p>${escape(detail)}</p>`:''}</div>`;
let slate=null,context=null,clockSkew=0,comparisonVersion=0,loading=false,contextAt=0,selectedMatchup=null,showReports=false,showNews=false;
let requestedView=null;
let requestedScheduleDate=readRoute(location.hash).panel==='today'?readRoute(location.hash).date:null;
let preferences=readPreferences(),forecastModel=preferences.model,panelMotion,compareRequest,schedulePreview=null,scheduleRequest=0;
document.querySelector(`[name=forecast-model][value=${forecastModel}]`).checked=true;
const shiftDate=(date,days)=>new Date(Date.parse(date+'T12:00:00Z')+days*86400000).toISOString().slice(0,10);
const comparisonCache=new Map();
const slateCacheKey='nba-slate-v2';
const now=()=>Date.now()+clockSkew;
const skeleton='<div class="forecast-skeleton is-compact" aria-hidden="true"></div>';
function glide(element) {
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  panelMotion?.cancel();
  panelMotion=element.animate([{opacity:.55,transform:'translateY(6px)'},{opacity:1,transform:'translateY(0)'}],
    {duration:210,easing:'cubic-bezier(.16,1,.3,1)'});
}
const teams=()=>context?.teams?.data??[];
const team=id=>teams().find(row=>row.team_id===id);
const option=(value,label)=>`<option value="${escape(value)}">${escape(label)}</option>`;
const archive=setupArchive({json,team,teams,escape,empty,dateLabel});
const vegas=setupVegas({json,escape,dateLabel});
const upsets=setupUpsets({json,escape,dateLabel});
const picks=setupPicks({json,escape});

let accuracyLoading=false;
async function refreshAccuracy() {
  if(accuracyLoading) return;
  accuracyLoading=true;
  const rows=$('guide-live-accuracy'),status=$('guide-accuracy-status');
  rows.setAttribute('aria-busy','true');
  try {
    const data=await loadArchiveSeason(json,await json('/api/archive'));
    rows.innerHTML=[['darko','DARKO'],['team','Team model (original)']].map(([model,label])=>{
      const {correct,total}=archiveAccuracy(data.games,model);
      return `<tr><th scope="row">${label}</th><td>${correct} / ${total}</td><td>${total?(100*correct/total).toFixed(1)+'%':'No picks'}</td></tr>`;
    }).join('');
    const through=data.today<data.regular_season_end?data.today:data.regular_season_end;
    status.textContent=`${formatDate(data.start+'T12:00:00Z')} – ${formatDate(through+'T12:00:00Z')}`;
  } catch {
    status.textContent=rows.children.length?'Could not refresh results. Showing the saved results.':'Results unavailable. Select Refresh to try again.';
  } finally {accuracyLoading=false;rows.removeAttribute('aria-busy');}
}

let guideLoaded=false,guideLoading=false;
$('model-guide').addEventListener('toggle',async()=>{
  if(!$('model-guide').open||guideLoaded||guideLoading) return;
  guideLoading=true;$('model-weights').textContent='Loading model weights…';
  try {
    const model=await json('/api/model');
    if(model.win?.method!=='logistic'||model.score?.method!=='ols'||
       ![model.win.weights,model.score.margin_weights].every(values=>Array.isArray(values)&&values.length===5&&values.every(Number.isFinite))||
       ![model.score.total_intercept,model.score.total_slope].every(Number.isFinite)) throw new Error('Invalid model details.');
    const inputs=[
      ['Home court','1 at the home team’s venue; 0 at a confirmed neutral venue.'],
      ['Team strength','Home rating minus away rating, in units of 100 points. Elo-style ratings measure team strength from past results.'],
      ['Recent form','Home average scoring margin minus away average, per point. Each average uses the team’s previous ten games this season.'],
      ['Days since last game','Home days since the last completed game minus away days, per calendar day. Each team has a seven-day maximum.'],
      ['Back-to-back schedule','1 if the home team alone played yesterday; −1 if the away team alone did; 0 if both or neither did.']
    ];
    const signed=value=>`${value<0?'−':'+'}${Math.abs(value).toFixed(6)}`;
    const table=(values,caption,heading,definitions,display)=>`<div class="table-scroll" tabindex="0" role="region" aria-label="${caption}"><table class="table model-weight-table"><caption>${caption}</caption><thead><tr><th scope="col">Input</th><th scope="col">${heading}</th></tr></thead><tbody>${inputs.map(([label,meaning],i)=>`<tr><th scope="row"><span class="input-label">${label}</span>${definitions?`<span class="input-meaning">${meaning}</span>`:''}</th><td>${display(values[i])}<span class="weight-detail">Weight ${signed(values[i])}</span></td></tr>`).join('')}</tbody></table></div>`;
    const chanceExample=value=>`<span class="weight-effect">50% → ${(100/(1+Math.exp(-value))).toFixed(1)}%</span>`;
    const marginEffect=value=>`<span class="weight-effect">${Math.abs(value)<.005?'Almost 0':`${value<0?'−':'+'}${Math.abs(value).toFixed(2)}`} pts</span>`;
    $('model-weights').innerHTML='<p>Each example starts at a 50% home win chance and changes one input by the amount described below. All other inputs stay at zero. Use these examples to read the weights; a matchup forecast combines the inputs.</p>'+
      table(model.win.weights,'Effect of each input from a 50% starting chance','Home win chance',true,chanceExample)+
      '<p>The team-strength example uses a 100-point rating advantage. The change in win chance depends on the starting chance, so you cannot add the percentages in this table. Each row uses its own input unit; compare weights with those units in mind. We round the displayed weights and use their full precision for forecasts.</p>';
    $('score-margin-weights').innerHTML=table(model.score.margin_weights,'Effect on the home scoring margin, using the input sizes above','Margin change',false,marginEffect)+
      '<p>To calculate the home scoring margin, we add the five weighted inputs without an extra constant. The days-since-last-game weight is close to zero; the back-to-back input has a separate weight. We estimated these relationships from past games. They do not establish cause and effect.</p>';
    $('score-total-equation').innerHTML=`<p><strong>Total points = ${model.score.total_intercept.toFixed(6).replace('-','−')} + ${model.score.total_slope.toFixed(6)} × scoring environment.</strong> We multiply the scoring environment by the fitted weight, then add the constant. The four recent scoring averages have equal weight in that environment.</p>`;
    guideLoaded=true;
  } catch {
    $('model-weights').textContent='Model weights unavailable. Close and reopen this section to try again.';
  } finally {guideLoading=false;}
});

let activePanel='today',routed=null;
const panelScroll=new Map();
function activate(panel,focus=false,record=true) {
  if(!PANELS.includes(panel)) return;
  panelScroll.set(activePanel,scrollY);
  const changed=activePanel!==panel;activePanel=panel;
  if(record&&readRoute(location.hash).panel!==panel) {history.pushState(null,'','#'+panel);routed=location.hash;}
  for(const button of document.querySelectorAll('[role="tab"]')) {
    const selected=button.dataset.panel===panel;
    button.setAttribute('aria-selected',String(selected));button.tabIndex=selected?0:-1;button.classList.toggle('active',selected);
    $(button.dataset.panel).hidden=!selected;
    if(selected&&focus) button.focus();
  }
  if(changed) window.scrollTo({top:panelScroll.get(panel)??0,behavior:'instant'});
  const tab=$('tab-'+panel),strip=tab.closest('[role=tablist]'),box=tab.getBoundingClientRect(),bounds=strip.getBoundingClientRect();
  if(box.left<bounds.left) strip.scrollLeft+=box.left-bounds.left;
  else if(box.right>bounds.right) strip.scrollLeft+=box.right-bounds.right;
  $('mobile-sections').value=panel;
  glide($(panel));
  if(panel==='today') syncTodayRoute();
  if(panel==='spread') renderSpreads();
  if(panel==='picks') picks.refresh();
  if(panel==='archive') archive.refresh();
  if(panel==='guide') refreshAccuracy();
  if(panel==='vegas') vegas.refresh();
  if(panel==='upsets') upsets.refresh();
}
for(const [index,button] of [...document.querySelectorAll('[role="tab"]')].entries()) {
  button.addEventListener('click',()=>activate(button.dataset.panel));
  button.addEventListener('keydown',event=>{
    const tabs=[...document.querySelectorAll('[role="tab"]')];
    let target;
    if(event.key==='ArrowRight') target=(index+1)%tabs.length;
    if(event.key==='ArrowLeft') target=(index+tabs.length-1)%tabs.length;
    if(event.key==='Home') target=0;
    if(event.key==='End') target=tabs.length-1;
    if(target!==undefined) {event.preventDefault();activate(tabs[target].dataset.panel,true);}
  });
}
function estimate(result,row) {
  const p=result?.available?result.probability:null;
  const known=Number.isFinite(p)&&p>=0&&p<=1;
  const score=result?.score;
  const points=score?.available?roundedScore(score.home_points,score.away_points):null;
  const side=name=>{
    const home=name==='home',favorite=known&&(home?p>.5:p<.5);
    const role=(home?'Home':'Away')+(favorite?' · Favored':'');
    return `<tr><th scope="row"><div class="forecast-team">${teamLogo(row[name+'_id'])}<span><span class="team-role">${role}</span>${escape(row[name+'_team'])}</span></div></th><td>${known?((home?p:1-p)*100).toFixed(1)+'%':'—'}</td><td>${points?points[name]:'—'}</td></tr>`;
  };
  const drivers=[...(result?.drivers??[])].sort((a,b)=>Math.abs(b.contribution)-Math.abs(a.contribution));
  const explanation=[true,false].map(home=>{
    const signals=drivers.filter(item=>home?item.contribution>1e-10:item.contribution< -1e-10).slice(0,2);
    return signals.length?`<p class="driver-summary"><strong>For ${escape(home?row.home_team:row.away_team)}:</strong> ${signals.map(item=>escape(item.signal==='projected players and minutes'?'player ratings and expected playing time':item.signal)).join(', ')}.</p>`:'';
  }).join('');
  const ratingDate=result?.ratings_through?formatDate(`${result.ratings_through}T12:00:00Z`):'';
  return `<table class="forecast-table"><thead><tr><th scope="col">Team</th><th scope="col">Win chance</th><th scope="col">Projected points</th></tr></thead><tbody>${side('away')}${side('home')}</tbody></table>
    ${known?(p===.5?'<p>Equal win chances</p>':''):empty('Win chance unavailable',result?.reason)}
    ${points?(points.home===points.away?'<p>Equal projected scores</p>':''):`<p class="feed-status">${escape(score?.reason??'Score unavailable.')}</p>`}
    ${points&&known&&(p-.5)*score.margin<0?'<p class="score-disagreement">Win chance and projected score favor different teams in this matchup.</p>':''}
    ${result?.injuries? `<p class="injury-context-note">Injury adjustment: ${result.injuries.home} home and ${result.injuries.away} away players reported out for medical reasons. Home win chance before adjustment: ${(100*result.injuries.baseline_probability).toFixed(1)}%.</p>` : ''}
    ${result?.minute_assumptions?.length?`<p class="injury-context-note"><strong>Minutes assumption:</strong> ${result.minute_assumptions.map(player=>`${escape(player.name)} (${escape(player.team)})`).join(', ')} — DARKO supplied no numeric projected minutes; this prediction assumes 0 minutes.</p>`:''}
    <details class="estimate-details"><summary>Why this forecast?</summary>${explanation}
      ${points?`<p>${result.model_id?.startsWith('darko_')?'Expected minutes weight each player’s contribution. Pace sets how many possessions each team gets.':'Recent scoring sets the total. Team strength, recent margins, home court and rest shape the projected lead.'}</p>`:''}
      ${points?`<p>Projected margin: ${score.margin===0?'Even':escape(score.margin>0?row.home_team:row.away_team)+' by '+Math.abs(score.margin).toFixed(1)} · Total: ${score.total.toFixed(1)} points, including overtime.</p>`:''}
      ${ratingDate?`<p class="feed-status">DARKO ratings through ${escape(ratingDate)} · ESPN injury reports</p>`:''}</details>`;
}
const spreadNumber=(value,places)=>Math.abs(value)<0.5*10**(-places)?'PK':(value<0?'−':'+')+Number(Math.abs(value).toFixed(places));
function spreadLine(row,full=false) {
  const spread=row.spread;
  if(slate?.refreshFailed||!spread||!(spread.valid_until>now()))
    return '<p class="feed-status">Spread pending a fresh Team forecast and DraftKings line.</p>';
  const home=escape(row.home_abbreviation||row.home_team);
  const posted=spread.book_home_handicap;
  const side=spread.side;
  const selection=side?escape(row[side+'_abbreviation']||row[side+'_team'])+' '+spreadNumber(side==='home'?posted:-posted,1):'No lean';
  const price=spread.price==null?'Price unavailable':('Price '+spreadNumber(spread.price,0)+' · '+(100*spread.break_even).toFixed(1)+'% to break even');
  const detail=side?selection+' · '+(spread.gap<0.05?'&lt;0.1':spread.gap.toFixed(1))+' pt gap'+
    (full?' · '+(100*spread.probability).toFixed(1)+'% to cover · '+price:''):'Model and book agree';
  return `<div class="game-spread" data-expires="${spread.valid_until}"><p><strong>Model spread ${home} ${spreadNumber(spread.model_home_handicap,1)}</strong> · DraftKings ${home} ${spreadNumber(posted,1)}</p><p class="feed-status">${side?'Lean · ':''}${detail}</p></div>`;
}

function renderSpreads() {
  const rows=slate?.schedule?.data;
  if(!Array.isArray(rows)) {
    $('spread-slate').textContent='Today’s schedule is unavailable.';
    return;
  }
  const games=rows.filter(row=>row.status==='STATUS_SCHEDULED'&&row.completed===false&&row.season_type===2&&row.cup_final===false&&Date.parse(row.tipoff_utc)>now())
    .sort((a,b)=>Date.parse(a.tipoff_utc)-Date.parse(b.tipoff_utc));
  $('spread-slate').innerHTML=games.length?`<h3>Pregame lines · ${dateLabel(slate.date)}</h3><div class="game-list">${games.map(row=>
    `<article class="game-row"><h4>${teamLogo(row.away_id)}${escape(row.away_team)} at ${teamLogo(row.home_id)}${escape(row.home_team)}</h4><p class="feed-status">${formatTime(row.tipoff_utc)}</p>${spreadLine(row,true)}</article>`).join('')}</div>`:
    '<p>No upcoming regular-season games on today’s schedule.</p>';
}
function renderToday() {
  renderSpreads();
  const viewSlate=schedulePreview??slate;
  $('schedule-heading').textContent=schedulePreview?'Tomorrow’s games':'Today’s games';
  $('schedule-today').setAttribute('aria-pressed',String(!schedulePreview));
  $('schedule-tomorrow').setAttribute('aria-pressed',String(!!schedulePreview));
  const selected=$('schedule-team').value;
  $('follow-team').disabled=!/^\d+$/.test(selected);
  $('follow-team').textContent=preferences.favorites.includes(selected)?'Unfollow selected team':'Follow selected team';
  const darko=forecastModel==='darko';
  const slateRows=viewSlate?.schedule.data??[];
  let rows=slateRows;
  const filter=$('schedule-team').value;
  if(filter==='favorites') rows=rows.filter(row=>[row.home_id,row.away_id].some(id=>preferences.favorites.includes(id)));
  else if(filter!=='all') rows=rows.filter(row=>[row.home_id,row.away_id].includes(filter));
  const pregameRow=row=>Date.parse(row.tipoff_utc)>now()&&row.status==='STATUS_SCHEDULED';
  $('forecast-model').hidden=!!schedulePreview;
  const darkoMissing=!schedulePreview&&darko&&rows.some(pregameRow)&&!rows.some(row=>selectForecast(row,viewSlate,'darko',now())?.model==='darko');
  $('forecast-model-note').textContent=schedulePreview?'Forecasts appear on game day when player projections are available.':darkoMissing?
    'DARKO forecasts are unavailable. Team forecasts appear where available.':
    darko?'DARKO uses player ratings and expected minutes.':
    'Forecasts use team strength, recent results, rest and available injury reports.';
  $('use-team-forecast').hidden=!darkoMissing;
  if(!viewSlate||!Array.isArray(viewSlate.schedule?.data)) {$('date-label').textContent=viewSlate?.date?dateLabel(viewSlate.date):'';$('today-freshness').textContent='Schedule unavailable.';$('schedule').innerHTML=empty('Games unavailable','Select Refresh to try again.');return;}
  const stale=viewSlate.schedule.stale||now()-Date.parse(viewSlate.schedule.retrieved_at)>1200000;
  $('today-freshness').textContent=[stale?'Showing saved games. Updates unavailable':viewSlate.refreshFailed?'Showing the last loaded games. Updates unavailable':null,(stale||viewSlate.refreshFailed)&&formatTime(viewSlate.schedule.retrieved_at)?`Schedule updated ${formatTime(viewSlate.schedule.retrieved_at)}`:null].filter(Boolean).join(' · ');
  $('date-label').textContent=`${dateLabel(viewSlate.date)} · ${rows.length} ${rows.length===1?'game':'games'}`;
  if(!rows.length) {$('schedule').innerHTML=empty(filter==='all'?'No games listed':'No matching games',filter==='all'?'The schedule has no games for this date.':'Choose All teams or another team.');return;}
  const tipoff=row=>Number.isFinite(Date.parse(row.tipoff_utc))?Date.parse(row.tipoff_utc):Infinity;
  rows=[...rows].sort((a,b)=>tipoff(a)-tipoff(b));
  const upcoming=[],started=[],finals=[],scheduleChanges=[];
  for(const row of rows) {
    const choice=selectForecast(row,viewSlate,forecastModel,now());
    const injury=row.injury_prediction;
    const result=choice?.result??(forecastModel==='darko'?row.darko_prediction:
      injury?.injuries?.valid_until>now()?injury:row.prediction);
    const validUntil=choice?.model==='team'?viewSlate.team_valid_until:result?.valid_until;
    const fresh=validUntil==null||now()<validUntil;
    const playable=!!choice;
    const reports=`<button type="button" class="game-context-button" data-game="${escape(row.game_id)}" aria-label="Player reports for ${escape(row.away_team)} and ${escape(row.home_team)}">Injury reports</button>`;
    const label=`${row.away_team} at ${row.home_team}`;
    const modelLabel=choice?.fallback?'Team model backup · DARKO unavailable':choice?.model==='darko'?'DARKO-based':'Team model';
    if(playable) upcoming.push(`<article class="game-row" data-game-card="${escape(row.game_id)}" data-expires="${Math.min(Date.parse(row.tipoff_utc),Date.parse(viewSlate.schedule.retrieved_at)+1200000,validUntil??Infinity,result?.injuries?.valid_until??Infinity)}" aria-label="${escape(label)}"><h4 class="visually-hidden">${escape(label)}</h4><div class="game-heading"><p>${formatTime(row.tipoff_utc)}</p><span class="game-status">${modelLabel}</span></div>${row.neutral_site?'<p class="venue-note">Neutral venue</p>':''}${estimate(result,row)}${spreadLine(row)}${reports}</article>`);
    else {
      const changed=['STATUS_POSTPONED','STATUS_CANCELED'].includes(row.status);
      const final=row.completed||row.status==='STATUS_FINAL';
      const underway=['STATUS_IN_PROGRESS','STATUS_HALFTIME','STATUS_END_PERIOD'].includes(row.status)||Date.parse(row.tipoff_utc)<=now();
      const group=changed?scheduleChanges:final?finals:underway?started:upcoming;
      const hasScores=(final||underway)&&!changed&&Number.isFinite(row.home_score)&&Number.isFinite(row.away_score);
      const teamLabel=side=>teamLogo(row[side+'_id'])+escape(row[side+'_team'])+(hasScores?` <strong>${row[side+'_score']}</strong>`:'');
      const matchup=teamLabel('away')+(hasScores?' · ':' at ')+teamLabel('home');
      const status=changed?row.status==='STATUS_POSTPONED'?'Postponed':'Canceled':final?'Final':underway?row.status==='STATUS_SCHEDULED'?'Awaiting status update':'In progress':'';
      const timing=Number.isFinite(Date.parse(row.tipoff_utc))?formatTime(row.tipoff_utc):'Tipoff TBD';
      const reason=stale||!fresh?'Updated forecast unavailable.':result?.reason??'Forecast unavailable.';
      const detail=group===upcoming?`${schedulePreview?'':`<p class="withheld-note">${escape(reason)}</p>`}${!schedulePreview&&row.season_type===2&&row.cup_final===false?spreadLine(row):''}${reports}`:
        changed?'':`${hasScores?'':'<p>Score unavailable</p>'}<p><a href="${gameLink(row)}">${final?'Game record':'Pregame record'}</a></p>`;
      const quickScore=hasScores?`<button type="button" data-score-game="${escape(row.game_id)}">
        <span>${escape(row.away_team)}</span><strong>${row.away_score}</strong>
        <span>${escape(row.home_team)}</span><strong>${row.home_score}</strong>
        <small>${timing} · ${status}</small><span aria-hidden="true">›</span>
      </button>`:'';
      group.push(`<article class="game-row is-secondary" aria-label="${escape(label)}">${quickScore}<h4 class="secondary-matchup">${matchup}</h4><div class="game-heading"><p>${timing}</p><span class="game-status">${status}</span></div>${detail}</article>`);
    }
  }
  const opened=[...$('schedule').querySelectorAll('details[open]')].map(item=>[item.closest('[data-game-card]')?.dataset.gameCard,item.className]);
  const groupHTML=(items,title,secondary=false)=>items.length?`<section class="slate-section">${title?`<h3>${title}</h3>`:''}<div class="game-list${secondary?' game-list-secondary':''}">${items.join('')}</div></section>`:'';
  $('schedule').innerHTML=groupHTML(upcoming,schedulePreview?'':'Upcoming games')+groupHTML(started,'Started games',true)+groupHTML(finals,'Final scores',true)+groupHTML(scheduleChanges,'Schedule changes',true);
  for(const [id,className] of opened) {if(id) $('schedule').querySelector(`[data-game-card="${CSS.escape(id)}"] details.${className}`)?.setAttribute('open','');}
  for(const button of $('schedule').querySelectorAll('[data-game]')) button.addEventListener('click',()=>{
    selectedMatchup=viewSlate.schedule.data.find(row=>row.game_id===button.dataset.game);setupTeams();$('availability-team').value='matchup';renderPlayers();activate('players');$('availability-team').focus({preventScroll:true});
  });
}
function feedLabel(feed,label) {
  const date=formatDate(feed?.retrieved_at),time=formatTime(feed?.retrieved_at);
  return [label,date&&time?`Updated ${date} · ${time}`:null,feed?.stale?'Saved information may be out of date':null,feed?.error?'Could not load updates.':null].filter(Boolean).join(' · ');
}
function renderPlayers() {
  const focused=document.activeElement?.id;
  const feed=context?.availability;
  $('availability-status').textContent=feedLabel(feed,'Sleeper player reports · daily updates');
  let rows=feed?.data??[];
  const filter=$('availability-team').value;
  if(filter==='today') {const ids=new Set((slate?.schedule.data??[]).flatMap(row=>[row.home_id,row.away_id]));rows=rows.filter(row=>ids.has(row.team_id));}
  else if(filter==='matchup'&&selectedMatchup) rows=rows.filter(row=>[selectedMatchup.home_id,selectedMatchup.away_id].includes(row.team_id));
  else if(filter!=='all') rows=rows.filter(row=>row.team_id===filter);
  const total=rows.length;if(!showReports) rows=rows.slice(0,8);
  $('availability').innerHTML=total?`${total>8?`<label class="show-all"><input id="reports-all" type="checkbox" ${showReports?'checked':''}> Show all ${total} reports</label>`:''}<p class="feed-status">Showing ${rows.length} of ${total} matching reports.</p><div class="player-reports">${rows.map(row=>`<article class="player-report"><div class="player-heading"><h3>${escape(row.athlete)}</h3><span class="source-status">${escape(({DTD:'Day-to-day (DTD)',IR:'Injured reserve (IR)'})[row.reported_status]||row.reported_status||'Availability unknown')}</span></div><p class="report-metadata">${teamLogo(row.team_id)}${escape(team(row.team_id)?.team??row.team)}${formatDate(row.reported_at)?` · Reported ${formatDate(row.reported_at)}`:''}</p>${row.detail?`<p class="source-comment"><span class="comment-label">Report details</span>${escape(row.detail)}</p>`:''}${row.conflict?'<p>The reported status and injury details conflict. Player availability is unclear.</p>':''}</article>`).join('')}</div>`:empty('No matching player reports','Try another team. A missing report leaves player availability unknown.');
  $('reports-all')?.addEventListener('change',event=>{showReports=event.target.checked;renderPlayers();});
  const news=context?.news,items=news?.data??[],shown=showNews?items:items.slice(0,6);
  $('news-status').textContent=feedLabel(news,'ESPN news');
  $('news').innerHTML=items.length?`${items.length>6?`<label class="show-all"><input id="news-all" type="checkbox" ${showNews?'checked':''}> Show all ${items.length} headlines</label>`:''}<ul class="news-list">${shown.map(row=>`<li>${safeNews(row.url)?`<a href="${escape(row.url)}" target="_blank" rel="noopener noreferrer">${escape(row.headline)}</a>`:`<span>${escape(row.headline)}</span>`}<p class="feed-status">ESPN${formatDate(row.published)?` · ${formatDate(row.published)}`:''}</p></li>`).join('')}</ul>`:empty('No headlines available','Select Refresh to check for headlines.');
  $('news-all')?.addEventListener('change',event=>{showNews=event.target.checked;renderPlayers();});
  if(['reports-all','news-all'].includes(focused)) $(focused)?.focus({preventScroll:true});
}
function setupTeams() {
  archive.updateTeams();
  const choices=[...teams()].sort((a,b)=>a.team.localeCompare(b.team));
  const backups=new Map((slate?.schedule.data??[]).flatMap(row=>[[row.home_id,row.home_team],[row.away_id,row.away_team]]));
  const scheduleChoices=choices.length?choices.map(row=>[row.team_id,row.team]):[...backups.entries()];
  for(const [id,prefix] of [['schedule-team',option('all','All teams')+(preferences.favorites.length?option('favorites','My teams'):'')],['availability-team',option('today','Playing today')+(selectedMatchup?option('matchup','This matchup'):'')+option('all','All teams')]]) {
    const old=id==='schedule-team'?preferences.team:$(id).value;$(id).innerHTML=prefix+scheduleChoices.map(([id,name])=>option(id,name)).join('');
    if([...$(id).options].some(option=>option.value===old)) $(id).value=old;
  }
  for(const [id,defaultIndex] of [['home',0],['away',1]]) {
    const old=id==='schedule-team'?preferences.team:$(id).value;$(id).innerHTML=choices.map(row=>option(row.team_id,row.team)).join('');
    if(choices.some(row=>row.team_id===old)) $(id).value=old;else if(choices[defaultIndex]) $(id).value=choices[defaultIndex].team_id;
    $(id).disabled=!choices.length;
  }
  $('compare-form').querySelector('[type="submit"]').disabled=!choices.length;
}
function invalidateComparison() {comparisonVersion++;compareRequest?.abort();$('custom-result').removeAttribute('aria-busy');$('custom-result').innerHTML='';}
function updateRestControls(rest=null) {
  for(const side of ['home','away']) {
    $(`${side}-rest-team`).textContent=team($(side).value)?.team??`${side==='home'?'Home':'Away'} team`;
    const selected=$(`${side}-rest`).value,info=rest?.[side];
    $(`${side}-rest-status`).textContent=selected?`Back-to-back: ${selected==='1'?'Yes':'No'}`:
      info?`${info.known?`${info.recorded_days===7?'7+':info.recorded_days} ${info.recorded_days===1?'day':'days'} from game history`:'Last game unknown; using 7 days'} · Back-to-back: ${info.back_to_back?'Yes':'No'}`:'Back-to-back: from game history';
  }
}
function clearRestAssumptions() {for(const side of ['home','away']) $(`${side}-rest`).value='';updateRestControls();}
for(const id of ['home','away','matchup-date']) $(id).addEventListener('change',()=>{clearRestAssumptions();invalidateComparison();});
for(const side of ['home','away']) $(`${side}-rest`).addEventListener('change',()=>{updateRestControls();invalidateComparison();});
$('reset-rest').addEventListener('click',()=>{clearRestAssumptions();invalidateComparison();$('compare-form').requestSubmit();});
function restComparison(result,row) {
  if(!result.custom_rest) return '<p class="scenario-label">Using game history</p>';
  const base=result.baseline,scenario=result.prediction;
  const delta=(value,unit)=>Math.abs(value)<1e-10?'unchanged from game history':Math.abs(value)<.005?`less than 0.01 ${unit} ${value>0?'higher':'lower'} than game history`:`${Math.abs(value).toFixed(2)} ${unit} ${value>0?'higher':'lower'} than game history`;
  const assumptions=['home','away'].map(side=>`${escape(side==='home'?row.home_team:row.away_team)}: ${result.rest[side].days===7?'7+':result.rest[side].days} ${result.rest[side].days===1?'day':'days'}${result.rest[side].overridden?' (your choice)':result.rest[side].known?' (game history)':' (last game unknown; using 7 days)'}`).join(' · ');
  const chance=base.available?`${escape(row.home_team)} ${(100*base.probability).toFixed(1)}% · ${escape(row.away_team)} ${(100*(1-base.probability)).toFixed(1)}%`:'Win chance unavailable';
  const display=base.score.available?roundedScore(base.score.home_points,base.score.away_points):null;
  const score=display?(display.home===display.away?'Equal projected scores':`${escape(row.away_team)} ${display.away} – ${escape(row.home_team)} ${display.home}`):'Projected score unavailable';
  return `<div class="rest-baseline"><h4>Using recorded rest days</h4><p>${chance}</p><p>${score}</p></div><p class="scenario-label">With your chosen rest days</p><p class="feed-status">${assumptions}</p>${base.available&&scenario.available?`<p class="feed-status">Home win chance: ${delta((scenario.probability-base.probability)*100,'percentage points')}.</p>`:''}${base.score.available&&scenario.score.available?`<p class="feed-status">Home scoring margin: ${delta(scenario.score.margin-base.score.margin,'points')}.</p>`:''}`;
}
function syncTodayRoute() {if(slate&&activePanel==='today') replaceView('today',{date:schedulePreview?.date??slate.date,team:preferences.team,model:forecastModel,teams:preferences.team==='favorites'?preferences.favorites.join(','):''});}
function rememberPreferences() {
  syncTodayRoute();
  $('preferences-status').textContent=savePreferences(preferences)?'Saved in this browser.':'Browser storage is blocked; preferences apply until you leave.';
}
$('schedule-team').addEventListener('change',()=>{preferences.team=$('schedule-team').value;rememberPreferences();renderToday();});
$('follow-team').addEventListener('click',()=>{
  const id=$('schedule-team').value;if(!/^\d+$/.test(id)) return;
  preferences.favorites=preferences.favorites.includes(id)?preferences.favorites.filter(value=>value!==id):[...preferences.favorites,id];
  rememberPreferences();setupTeams();renderToday();
});
$('reset-preferences').addEventListener('click',()=>{
  preferences={model:'darko',team:'all',favorites:[]};forecastModel='darko';document.querySelector('[name=forecast-model][value=darko]').checked=true;
  rememberPreferences();setupTeams();renderToday();
});
$('schedule-yesterday').addEventListener('click',()=>{if(slate) location.hash='#archive?'+new URLSearchParams({date:shiftDate(slate.date,-1),...(/^\d+$/.test(preferences.team)?{team:preferences.team}:{})});});
$('schedule-today').addEventListener('click',()=>{scheduleRequest++;schedulePreview=null;requestedScheduleDate=null;syncTodayRoute();renderToday();});
async function showTomorrow() {
  if(!slate) return;const id=++scheduleRequest,date=shiftDate(slate.date,1);
  $('schedule-tomorrow').disabled=true;$('today-freshness').textContent='Loading tomorrow’s schedule…';
  try {
    const next=await json('/api/schedule?date='+date);
    if(id!==scheduleRequest) return;
    schedulePreview=next;requestedScheduleDate=null;syncTodayRoute();setupTeams();renderToday();
  } catch {if(id===scheduleRequest) $('today-freshness').textContent='Tomorrow’s schedule is unavailable. Try again.';}
  finally {$('schedule-tomorrow').disabled=false;}
}
$('schedule-tomorrow').addEventListener('click',showTomorrow);
$('availability-team').addEventListener('change',()=>{showReports=false;renderPlayers();});
$('forecast-model').addEventListener('change',event=>{
  forecastModel=event.target.value;preferences.model=forecastModel;rememberPreferences();
  if(slate) {renderToday();glide($('schedule'));}
});
$('use-team-forecast').addEventListener('click',()=>{
  $('team-model-option').click();
  $('team-model-option').focus();
});
async function json(url,signal) {
  const timeout=AbortSignal.timeout(20000);
  const response=await fetch(url,{cache:'no-store',signal:signal?AbortSignal.any([signal,timeout]):timeout});
  const data=await response.json();if(!response.ok) throw new Error(data.error??'Updates are unavailable. Try Refresh.');return data;
}
$('compare-form').addEventListener('submit',async event=>{
  event.preventDefault();const version=++comparisonVersion,home=$('home').value,away=$('away').value,date=$('matchup-date').value;
  compareRequest?.abort();compareRequest=new AbortController();
  const target=$('custom-result');
  if(home===away) {target.innerHTML=empty('Choose two different teams','Change either team, then compare again.');$('away').focus();return;}
  const params=new URLSearchParams({home,away,date});
  for(const side of ['home','away']) if($(`${side}-rest`).value) params.set(`${side}_rest`,$(`${side}-rest`).value);
  const key=params.toString(),cached=comparisonCache.get(key);
  const row={home_id:home,away_id:away,home_team:team(home)?.team??'Home team',away_team:team(away)?.team??'Away team'};
  const card=result=>`<section class="comparison-scorecard" aria-label="Hypothetical matchup forecast"><h3>${escape(row.away_team)} at ${escape(row.home_team)}</h3><div class="comparison-metadata"><p>Team model · Current results, no injury adjustment · ${formatDate(`${date}T12:00:00Z`)}</p></div>${restComparison(result,row)}${estimate(result.prediction,row)}</section>`;
  target.setAttribute('aria-busy','true');
  target.innerHTML=`<p class="loading-status" role="status">${cached?'Checking for an updated comparison…':'Calculating forecast…'}</p>${cached?card(cached):skeleton}`;
  try {
    const result=await json(`/api/compare?${key}`,compareRequest.signal);
    if(version!==comparisonVersion) return;
    comparisonCache.delete(key);
    if(comparisonCache.size>=20) comparisonCache.delete(comparisonCache.keys().next().value);
    comparisonCache.set(key,result);
    updateRestControls(result.rest);
    target.innerHTML=card(result);
    if(!$('compare').hidden) glide(target);
  } catch(error) {
    if(version===comparisonVersion) target.innerHTML=cached?
      `<p class="feed-status" role="status">Could not update this comparison. Showing your saved result.</p>${card(cached)}`:empty('Comparison unavailable',error.message);
  } finally {
    if(version===comparisonVersion) target.removeAttribute('aria-busy');
  }
});
function applyRequestedView() {
  if(!requestedView||!slate||!teams().length) return;
  const route=requestedView;requestedView=null;
  const select=(id,value)=>{if(value&&[...$(id).options].some(option=>option.value===value)) $(id).value=value;};
  if(route.panel==='players') {
    if(route.team==='matchup'&&team(route.home)&&team(route.away)) {selectedMatchup={home_id:route.home,away_id:route.away};setupTeams();}
    select('availability-team',route.team);renderPlayers();return;
  }
  select('home',route.home);select('away',route.away);
  if(route.date&&route.date>=$('matchup-date').min&&route.date<=$('matchup-date').max) $('matchup-date').value=route.date;
  select('home-rest',route.home_rest);select('away-rest',route.away_rest);
  if(route.home&&route.away) $('compare-form').requestSubmit();
}
async function load({full=false}={}) {
  if(loading) return;loading=true;$('refresh').disabled=true;$('page-status').textContent=slate?'Checking for updates…':'Loading games and player reports…';
  const problems=[];
  const fetchContext=full||!context||Date.now()-contextAt>900000;
  const results=await Promise.allSettled([json('/api/today'),fetchContext?json('/api/context'):Promise.resolve(context)]);
  if(results[0].status==='fulfilled') {
    if(slate&&slate.inputs_updated_at!==results[0].value.inputs_updated_at) {comparisonCache.clear();invalidateComparison();}
    slate=results[0].value;if(schedulePreview&&schedulePreview.date!==shiftDate(slate.date,1)) {scheduleRequest++;schedulePreview=null;}clockSkew=Date.parse(slate.server_time)-Date.now();
    try {sessionStorage.setItem(slateCacheKey,JSON.stringify({slate,clockSkew,saved:Date.now()}));} catch {}
    const input=$('matchup-date'),end=new Date(Date.parse(`${slate.date}T12:00:00Z`)+7*86400000).toISOString().slice(0,10);
    if(input.min!==slate.date) {input.min=slate.date;input.max=end;input.value=slate.date;clearRestAssumptions();invalidateComparison();}
    $('date-help').textContent=`Choose a date from ${formatDate(`${slate.date}T12:00:00Z`)} – ${formatDate(`${end}T12:00:00Z`)}`;
  } else {problems.push('Could not refresh games.');if(slate) slate.refreshFailed=true;}
  if(results[1].status==='fulfilled') {context=results[1].value;if(fetchContext) contextAt=Date.now();} else {
    problems.push('Could not refresh player reports or news.');
    if(context) for(const key of ['teams','availability','news']) context[key].stale=true;
  }
  setupTeams();updateRestControls();renderToday();$('schedule').removeAttribute('aria-busy');renderPlayers();$('page-status').textContent=problems.join(' ') +(problems.length?' Select Refresh to try again.':'');
  applyRequestedView();
  $('refresh').disabled=false;loading=false;
  if(slate&&(schedulePreview||requestedScheduleDate===shiftDate(slate.date,1))) showTomorrow();
  else {requestedScheduleDate=null;syncTodayRoute();}
}
$('refresh').addEventListener('click',()=>{invalidateComparison();load({full:true});if(!$('archive').hidden) archive.refresh();if(!$('guide').hidden) refreshAccuracy();if(!$('vegas').hidden) vegas.refresh();if(!$('upsets').hidden) upsets.refresh();if(!$('picks').hidden) picks.refresh();});
setInterval(()=>{if(!document.hidden&&slate&&(activePanel==='spread'||[...document.querySelectorAll('[data-expires]')].some(card=>Number(card.dataset.expires)<=now()))) renderToday();},60000);
setInterval(()=>{if(!document.hidden) {load();if(!$('archive').hidden) archive.refresh();if(!$('guide').hidden) refreshAccuracy();if(!$('vegas').hidden) vegas.refresh();if(!$('upsets').hidden) upsets.refresh();if(!$('picks').hidden) picks.refresh();}},300000);
document.addEventListener('visibilitychange',()=>{if(!document.hidden) {if(slate) renderToday();load();}});
async function followRoute() {
  if(routed===location.hash) return;routed=location.hash;
  const anchor=document.getElementById(location.hash.slice(1));
  if(anchor&&!PANELS.includes(anchor.id)) {
    const section=anchor.closest('[role=tabpanel]');
    if(section) activate(section.id,false,false);
    const disclosure=anchor.closest('details');if(disclosure) disclosure.open=true;
    anchor.scrollIntoView();return;
  }
  const route=readRoute(location.hash);
  if(route.panel==='today') {
    if(route.model) {forecastModel=route.model;preferences.model=route.model;document.querySelector(`[name=forecast-model][value=${forecastModel}]`).checked=true;}
    if(route.teams) preferences.favorites=route.teams;
    if(route.team&&/^(all|favorites|\d{1,3})$/.test(route.team)) preferences.team=route.team;
    requestedScheduleDate=route.date;schedulePreview=null;
    if(slate&&route.date===shiftDate(slate.date,1)) showTomorrow();
    setupTeams();renderToday();
  }
  if(['vegas','upsets','picks'].includes(route.panel)) {
    const module={vegas,upsets,picks}[route.panel],opening=module.openView(route);
    activate(route.panel,false,false);await opening;return;
  }
  if(['compare','players'].includes(route.panel)) {requestedView=route;applyRequestedView();}
  activate(route.panel,false,false);
  if(route.panel==='archive'&&(route.date||route.team||route.game||route.month||route.q||route.metric)) await archive.openView(route);
}
addEventListener('viewstatechange',()=>{routed=location.hash;});
addEventListener('popstate',followRoute);addEventListener('hashchange',followRoute);
followRoute();
function syncViewRoute() {
  if(activePanel==='archive') archive.rememberView();
  if(activePanel==='today') syncTodayRoute();
  const mapping={picks:{date:'picks-date'},vegas:{month:'vegas-range',q:'vegas-search',view:'vegas-view'},upsets:{month:'upset-range',q:'upset-search',view:'upset-view',sort:'upset-sort'},compare:{home:'home',away:'away',date:'matchup-date',home_rest:'home-rest',away_rest:'away-rest'},players:{team:'availability-team'}};
  if(mapping[activePanel]) {
    const values=Object.fromEntries(Object.entries(mapping[activePanel]).map(([key,id])=>[key,$(id).value]));
    if(activePanel==='players'&&values.team==='matchup'&&selectedMatchup) Object.assign(values,{home:selectedMatchup.home_id,away:selectedMatchup.away_id});
    replaceView(activePanel,values);
  }
}
for(const name of ['change','input']) document.addEventListener(name,event=>{
  if(event.target.matches?.('#picks-date,#vegas-range,#vegas-search,#vegas-view,#upset-range,#upset-search,#upset-view,#upset-sort,#home,#away,#matchup-date,#home-rest,#away-rest,#availability-team')) syncViewRoute();
});
$('copy-view-link').addEventListener('click',async()=>{
  syncViewRoute();
  try {await navigator.clipboard.writeText(location.href);$('link-status').textContent='Link copied.';}
  catch {$('link-status').textContent='Copy the address from your browser to share this view.';}
});
$('mobile-sections').addEventListener('change',event=>activate(event.target.value));
try {
  const cached=JSON.parse(sessionStorage.getItem(slateCacheKey));
  const age=Date.now()-cached?.saved;
  if(age>=0&&age<300000&&Number.isFinite(cached.clockSkew)&&
    cached.slate?.date===new Date(Date.now()+cached.clockSkew).toLocaleDateString('en-CA',{timeZone:'America/New_York'})&&
    Array.isArray(cached.slate?.schedule?.data)) {
    slate=cached.slate;clockSkew=cached.clockSkew;setupTeams();renderToday();$('schedule').removeAttribute('aria-busy');
  }
} catch {}
load({full:true});

setInterval(()=>{if(!document.hidden&&!$('picks').hidden) picks.refresh();},60000);

// Keep the current team filter when changing the order of results.
;(() => {
  const get = (id) => document.getElementById(id);
  const results = get('schedule');
  const team = get('schedule-team');
  if (!results || !team) return;
  document.documentElement.dataset.slate = 'basketball';
  const node = (tag, text, name) => {
    const el = document.createElement(tag);
    if (name) el.className = name;
    if (text) el.textContent = text;
    return el;
  };
  const stamp = node('p', '', 'slate-source');
  stamp.hidden = true;
  get('schedule-heading').after(stamp);
  const actions = document.querySelector('.header-actions');
  const options = node('details', '', 'slate-options');
  options.append(node('summary', 'Options'));
  actions.before(options);
  options.append(actions);
  options.after(get('refresh'));
  const wide = matchMedia('(min-width: 55rem)');
  options.open = wide.matches;
  wide.addEventListener('change', () => {
    options.open = wide.matches;
  });
  const filter = node('button', 'Clear team', 'clear-team');
  filter.type = 'button';
  team.after(filter);
  filter.addEventListener('click', () => {
    team.value = 'all';
    team.focus({ preventScroll: true });
    team.dispatchEvent(new Event('change', { bubbles: true }));
  });
  const mode = node('div', '', 'slate-order');
  const toggle = node('button', 'Closest finals first');
  toggle.type = 'button';
  toggle.setAttribute('aria-pressed', 'false');
  const note = node('span');
  note.setAttribute('role', 'status');
  const quick = node('button', 'Quick view');
  quick.type = 'button';
  quick.setAttribute('aria-pressed', 'true');
  const caption = node('span', 'Away team first');
  mode.append(quick, caption, toggle, note);
  results.classList.add('quick-view');
  let selectedGame;
  quick.addEventListener('click', () => {
    const active = results.classList.toggle('quick-view');
    quick.setAttribute('aria-pressed', String(active));
    caption.hidden = !active;
    if (active && selectedGame) {
      results.querySelector(`[data-score-game="${CSS.escape(selectedGame)}"]`)?.focus();
      selectedGame = null;
    }
  });
  results.addEventListener('click', event => {
    const button = event.target.closest('[data-score-game]');
    if (!button) return;
    selectedGame = button.dataset.scoreGame;
    quick.click();
    const row = button.closest('article');
    row.tabIndex = -1;
    row.focus({ preventScroll: true });
    row.scrollIntoView({ block: 'center' });
  });
  results.before(mode);
  const order = new WeakMap();
  let sort = false;
  function score(row) {
    const title = row.querySelector('.secondary-matchup');
    const names = row.getAttribute('aria-label')?.split(' at ');
    const nums = title?.querySelectorAll('strong');
    if (nums?.length !== 2 || names?.length !== 2) return;
    const gap = Math.abs(
      Number(nums[0].textContent) - Number(nums[1].textContent),
    );
    if (!title.classList.contains('score-pair')) {
      const logos = title.querySelectorAll('img');
      const lines = names.map((name, i) => {
        const line = node('span', '', 'score-line');
        if (logos[i]) line.append(logos[i]);
        line.append(node('span', name), nums[i]);
        return line;
      });
      title.classList.add('score-pair');
      title.replaceChildren(...lines);
    }
    return row.querySelector('.game-status')?.textContent === 'Final'
      ? gap
      : null;
  }
  function update() {
    observer.disconnect();
    const checked = Date.parse((schedulePreview ?? slate)?.schedule?.retrieved_at);
    stamp.hidden =
      !Number.isFinite(checked) || !results.querySelector('article');
    if (!stamp.hidden)
      stamp.textContent =
        'Schedule checked · ' +
        new Date(checked).toLocaleString(undefined, {
          month: 'short',
          day: 'numeric',
          hour: 'numeric',
          minute: '2-digit',
          timeZoneName: 'short',
        });
    filter.hidden = !team.value || team.value === 'all';
    const lists = results.querySelectorAll('.game-list-secondary');
    let count = 0;
    for (const list of lists) {
      const rows = [...list.querySelectorAll(':scope > article')];
      const items = rows.map((row, i) => {
        if (!order.has(row)) order.set(row, i);
        return { row, gap: score(row) };
      });
      const gaps = items.filter((g) => Number.isFinite(g.gap));
      if (gaps.length < 2) continue;
      count += gaps.length;
      gaps.sort(
        (a, b) =>
          (sort ? a.gap - b.gap : 0) || order.get(a.row) - order.get(b.row),
      );
      const sorted = sort
        ? [...gaps, ...items.filter((g) => !Number.isFinite(g.gap))]
        : items.sort((a, b) => order.get(a.row) - order.get(b.row));
      if (rows.some((row, i) => row !== sorted[i].row))
        list.append(...sorted.map((g) => g.row));
    }
    mode.hidden = !results.querySelector('[data-score-game]');
    toggle.hidden = count < 2;
    note.textContent = sort && !toggle.hidden ? 'By final score margin' : '';
    toggle.setAttribute('aria-pressed', String(sort));
    observer.observe(results, { childList: true });
  }
  const observer = new MutationObserver(update);
  toggle.addEventListener('click', () => {
    sort = !sort;
    update();
  });
  team.addEventListener('change', () => queueMicrotask(update));
  update();
})();
