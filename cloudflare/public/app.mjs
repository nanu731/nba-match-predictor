import {readPreferences,savePreferences} from './preferences.mjs';
import {PANELS,readRoute,gameLink,replaceView} from './navigation.mjs';
import {selectForecast} from './forecast.mjs';
import {setupArchive,loadArchiveSeason,archiveAccuracy,roundedScore} from './archive.mjs';
import {setupVegas} from './vegas.mjs';
import {setupUpsets} from './upset.mjs';
import {setupPicks} from './picks.mjs';

const $=id=>document.getElementById(id);
const escape=value=>String(value??'').replace(/[&<>"']/g,char=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
const safeLogo=url=>typeof url==='string'&&/^https:\/\/a\.espncdn\.com\/(i\/teamlogos\/nba\/|guid\/)[A-Za-z0-9/_-]+\.png$/.test(url);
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
const upsets=setupUpsets({json,escape,dateLabel,team});
const picks=setupPicks({json,escape,logo,dateLabel});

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
function logo(row,side) {
  const id=row[`${side}_id`],metadata=team(id),url=row[`${side}_logo`]??metadata?.logo;
  if(!safeLogo(url)) return '<span class="team-logo" aria-hidden="true"></span>';
  return `<span class="team-logo is-loading"><img src="${escape(url)}" alt="" width="40" height="40" loading="lazy" decoding="async" referrerpolicy="no-referrer"></span>`;
}
function score(result,home,away,p) {
  const value=result.score;
  if(!value?.available) return `<p class="score-unavailable">${escape(value?.reason??'Score unavailable.')}</p>`;
  const {home:h,away:a}=roundedScore(value.home_points,value.away_points);
  return `<div class="score-preview"><p class="score-label">Projected score</p><p class="expected-points">${h===a?'Equal projected scores':`${escape(home)} <strong>${h}</strong> · ${escape(away)} <strong>${a}</strong>`}</p>
    <details class="score-explanation"><summary>Score calculation</summary><p>${result.model_id?.startsWith('darko_')?'We use projected player contributions, the expected number of possessions and home court to estimate the score.':'We estimate total points from recent scoring and the margin from team strength, home court and rest.'}</p><p>Projected lead: ${escape(value.margin>=0?home:away)} by ${Math.abs(value.margin).toFixed(1)}. Total: ${value.total.toFixed(1)} points.</p><p>These scores are estimated averages, including overtime. Actual scores will vary.</p></details>
    ${Number.isFinite(p)&&(p-.5)*value.margin<0?'<p class="score-disagreement">We calculate win chance and projected score as separate estimates. In this matchup, they favor different teams.</p>':''}</div>`;
}
function estimate(result,row) {
  const p=result?.available?result.probability:null;
  const known=Number.isFinite(p)&&p>=0&&p<=1;
  const side=name=>{
    const home=name==='home',favorite=known&&(home?p>.5:p<.5);
    return `<div class="team-score-row${favorite?' is-favored':''}">${logo(row,name)}<div class="team-identity"><span class="team-role">${home?'Home':'Away'}${favorite?' · Favored':''}</span><span class="team-name">${escape(row[`${name}_team`])}</span></div>${known?`<strong class="team-chance">${(100*(home?p:1-p)).toFixed(1)}%</strong>`:''}</div>`;
  };
  const drivers=[...(result?.drivers??[])].sort((a,b)=>Math.abs(b.contribution)-Math.abs(a.contribution));
  const explanation=[true,false].map(home=>{
    const signals=drivers.filter(item=>home?item.contribution>1e-10:item.contribution< -1e-10).slice(0,2);
    return signals.length?`<p class="driver-summary"><strong>For ${escape(home?row.home_team:row.away_team)}:</strong> ${signals.map(item=>escape(item.signal==='projected players and minutes'?'player ratings and expected playing time':item.signal)).join(', ')}.</p>`:'';
  }).join('');
  const ratingDate=result?.ratings_through?formatDate(`${result.ratings_through}T12:00:00Z`):'';
  return `${side('home')}${side('away')}${known?`<div class="probability-labels"><span>Home win chance</span><span class="bar-midpoint-label" aria-hidden="true">50%</span><span>Away win chance</span></div><div class="probability-track" aria-hidden="true"><span class="probability-side ${p>.5?'is-favored':''}" style="width:${100*p}%"></span><span class="probability-side ${p<.5?'is-favored':''}" style="width:${100*(1-p)}%"></span></div>${p===.5?'<p class="favorite-label">Equal win chances · 50.0% each</p>':''}`:empty('Win chance unavailable',result?.reason)}
    ${result?.injuries? `<p class="injury-context-note">Injury adjustment: ${result.injuries.home} home and ${result.injuries.away} away players reported out for medical reasons. Home win chance before adjustment: ${(100*result.injuries.baseline_probability).toFixed(1)}%.</p>` : ''}
    ${result?.minute_assumptions?.length?`<p class="injury-context-note"><strong>Minutes assumption:</strong> ${result.minute_assumptions.map(player=>`${escape(player.name)} (${escape(player.team)})`).join(', ')} — DARKO supplied no numeric projected minutes; this prediction assumes 0 minutes.</p>`:''}
    ${score(result??{},row.home_team,row.away_team,p)}${known?`<details class="estimate-details"><summary>${result.model_id?.startsWith('darko_')?'What DARKO uses':'Factors behind the pick'}</summary>${explanation||'<p>We estimate win chance from previous games.</p>'}${ratingDate?`<p class="feed-status">DARKO ratings through ${escape(ratingDate)} · ESPN player reports</p>`:''}</details>`:''}`;
}
function renderToday() {
  const viewSlate=schedulePreview??slate;
  $('schedule-heading').textContent=schedulePreview?'Tomorrow’s games':'Today’s games';
  $('schedule-today').setAttribute('aria-pressed',String(!schedulePreview));
  $('schedule-tomorrow').setAttribute('aria-pressed',String(!!schedulePreview));
  const selected=$('schedule-team').value;
  $('follow-team').disabled=!/^\d+$/.test(selected);
  $('follow-team').textContent=preferences.favorites.includes(selected)?'Unfollow selected team':'Follow selected team';
  const darko=forecastModel==='darko';
  const slateRows=viewSlate?.schedule.data??[];
  const pregameRow=row=>Date.parse(row.tipoff_utc)>now()&&row.status==='STATUS_SCHEDULED';
  const darkoMissing=darko&&slateRows.some(pregameRow)&&!slateRows.some(row=>
    pregameRow(row)&&row.darko_prediction?.available&&row.darko_prediction.valid_until>now());
  $('forecast-model-note').textContent=schedulePreview?'Tomorrow’s fixtures only. Current-day ratings and rotations are not reused as tomorrow’s forecasts.':darkoMissing?
    'DARKO is unavailable. Eligible games show a clearly labelled Team model backup.':
    darko?'DARKO uses player ratings and expected minutes.':
    'Forecasts use team strength, recent results, rest and available injury reports.';
  $('use-team-forecast').hidden=!darkoMissing;
  if(!viewSlate||!Array.isArray(viewSlate.schedule?.data)) {$('date-label').textContent=viewSlate?.date?dateLabel(viewSlate.date):'';$('today-freshness').textContent='Schedule unavailable.';$('schedule').innerHTML=empty('Games unavailable','Select Refresh to try again.');return;}
  let rows=slateRows;
  $('date-label').textContent=`${dateLabel(viewSlate.date)} · ${rows.length} games`;
  const stale=viewSlate.schedule.stale||now()-Date.parse(viewSlate.schedule.retrieved_at)>1200000;
  $('today-freshness').textContent=[stale?'Showing saved games. Updates unavailable':viewSlate.refreshFailed?'Showing the last loaded games. Updates unavailable':null,formatTime(viewSlate.schedule.retrieved_at)?`Schedule updated ${formatTime(viewSlate.schedule.retrieved_at)}`:null].filter(Boolean).join(' · ');
  const filter=$('schedule-team').value;
  if(filter==='favorites') rows=rows.filter(row=>[row.home_id,row.away_id].some(id=>preferences.favorites.includes(id)));
  else if(filter!=='all') rows=rows.filter(row=>[row.home_id,row.away_id].includes(filter));
  if(!rows.length) {$('schedule').innerHTML=empty(filter==='all'?'No games listed':'No matching games',filter==='all'?'The schedule has no games for this date.':'Choose All teams or another team.');return;}
  rows=[...rows].sort((a,b)=>a.tipoff_utc.localeCompare(b.tipoff_utc));
  const available=[],other=[],started=[];
  for(const row of rows) {
    const choice=selectForecast(row,viewSlate,forecastModel,now());
    const injury=row.injury_prediction;
    const result=choice?.result??(forecastModel==='darko'?row.darko_prediction:
      injury?.injuries?.valid_until>now()?injury:row.prediction);
    const pregame=pregameRow(row)&&!stale;
    const validUntil=choice?.model==='team'?viewSlate.team_valid_until:result?.valid_until;
    const fresh=validUntil==null||now()<validUntil;
    const playable=!!choice;
    const reports=`<button type="button" class="game-context-button" data-game="${escape(row.game_id)}" aria-label="Player reports for ${escape(row.away_team)} and ${escape(row.home_team)}">Player reports</button>`;
    const label=`${row.away_team} at ${row.home_team}`;
    const heading=`<div class="game-heading"><p>${formatTime(row.tipoff_utc)}</p><span class="game-status">${escape(row.status.replace('STATUS_','').replaceAll('_',' ').toLowerCase().replace(/^./,letter=>letter.toUpperCase()))}</span></div>`;
    if(playable) available.push(`<article class="game-row" data-game-card="${escape(row.game_id)}" data-expires="${Math.min(Date.parse(row.tipoff_utc),Date.parse(viewSlate.schedule.retrieved_at)+1200000,validUntil??Infinity,result?.injuries?.valid_until??Infinity)}" aria-label="${escape(label)}"><h4 class="visually-hidden">${escape(label)}</h4>${heading}${row.neutral_site?'<p class="venue-note">Neutral venue</p>':''}${choice.fallback?'<p class="withheld-note"><strong>Team model backup</strong> · DARKO inputs are unavailable for this game.</p>':''}${estimate(result,row)}${reports}</article>`);
    else {
      const hasStarted=row.completed||['STATUS_IN_PROGRESS','STATUS_HALFTIME','STATUS_END_PERIOD','STATUS_FINAL'].includes(row.status)||Date.parse(row.tipoff_utc)<=now();
      const reason=schedulePreview?'Forecasts will appear on game day when current inputs are available.':darkoMissing&&pregame?'':stale||!fresh?'Updated pregame forecasts unavailable.':result?.reason??'Forecast unavailable.';
      const actual=Number.isFinite(row.home_score)&&Number.isFinite(row.away_score)?`${escape(row.away_team)} <strong>${row.away_score}</strong> · ${escape(row.home_team)} <strong>${row.home_score}</strong>`:'Score not available yet';
      const resultHeading=hasStarted?`<div class="game-heading"><p>${formatTime(row.tipoff_utc)}</p><span class="game-status">${row.completed?'Final':row.status==='STATUS_POSTPONED'?'Postponed':row.status==='STATUS_CANCELED'?'Canceled':row.status==='STATUS_SCHEDULED'?'Awaiting status update':'In progress'}</span></div>`:heading;
      (hasStarted?started:other).push(`<article class="game-row is-secondary" aria-label="${escape(label)}"><h4 class="secondary-matchup">${escape(label)}</h4>${resultHeading}${hasStarted?`<p>${actual}</p><p><a href="${gameLink(row)}">Saved prediction &amp; result</a></p>`:reason?`<p class="withheld-note">${escape(reason)}</p>`:''}${reports}</article>`);
    }
  }
  const opened=[...$('schedule').querySelectorAll('details[open]')].map(item=>[item.closest('[data-game-card]')?.dataset.gameCard,item.className]);
  $('schedule').innerHTML=`${available.length?`<section class="slate-section"><h3>Upcoming games</h3><div class="game-list">${available.join('')}</div></section>`:''}${started.length?`<section class="slate-section secondary-slate"><h3>Started and completed games</h3><div class="game-list game-list-secondary">${started.join('')}</div></section>`:''}${other.length?`<section class="slate-section secondary-slate"><h3>Forecasts not available</h3><div class="game-list game-list-secondary">${other.join('')}</div></section>`:''}`;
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
  $('availability').innerHTML=total?`${total>8?`<label class="show-all"><input id="reports-all" type="checkbox" ${showReports?'checked':''}> Show all ${total} reports</label>`:''}<p class="feed-status">Showing ${rows.length} of ${total} matching reports.</p><div class="player-reports">${rows.map(row=>`<article class="player-report"><div class="player-heading"><h3>${escape(row.athlete)}</h3><span class="source-status">${escape(({DTD:'Day-to-day (DTD)',IR:'Injured reserve (IR)'})[row.reported_status]||row.reported_status||'Availability unknown')}</span></div><p class="report-metadata">${escape(team(row.team_id)?.team??row.team)}${formatDate(row.reported_at)?` · Reported ${formatDate(row.reported_at)}`:''}</p>${row.detail?`<p class="source-comment"><span class="comment-label">Report details</span>${escape(row.detail)}</p>`:''}${row.conflict?'<p>The reported status and injury details conflict. Player availability is unclear.</p>':''}</article>`).join('')}</div>`:empty('No matching player reports','Try another team. A missing report leaves player availability unknown.');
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
function invalidateComparison() {comparisonVersion++;compareRequest?.abort();$('custom-result').removeAttribute('aria-busy');$('custom-result').innerHTML=empty('Select a matchup','Choose two teams and a date, then select Compare matchup.');}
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
  const card=result=>`<section class="comparison-scorecard" aria-label="Hypothetical matchup forecast"><h3>${escape(row.away_team)} at ${escape(row.home_team)}</h3><div class="comparison-metadata"><p>Team model · Hypothetical game date: ${formatDate(`${date}T12:00:00Z`)}</p></div>${restComparison(result,row)}${estimate(result.prediction,row)}</section>`;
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
document.addEventListener('load',event=>{if(event.target.matches?.('.team-logo img')) event.target.parentElement.classList.remove('is-loading');},true);
document.addEventListener('error',event=>{if(event.target.matches?.('.team-logo img')) {event.target.hidden=true;event.target.parentElement.classList.remove('is-loading');}},true);
setInterval(()=>{if(!document.hidden&&slate&&[...$('schedule').querySelectorAll('[data-expires]')].some(card=>Number(card.dataset.expires)<=now())) renderToday();},60000);
setInterval(()=>{if(!document.hidden) {load();if(!$('archive').hidden) archive.refresh();if(!$('guide').hidden) refreshAccuracy();if(!$('vegas').hidden) vegas.refresh();if(!$('upsets').hidden) upsets.refresh();if(!$('picks').hidden) picks.refresh();}},300000);
document.addEventListener('visibilitychange',()=>{if(!document.hidden) {if(slate) renderToday();load();}});
async function followRoute() {
  if(routed===location.hash) return;routed=location.hash;
  const anchor=document.getElementById(location.hash.slice(1));
  if(anchor&&!PANELS.includes(anchor.id)) {
    const section=anchor.closest('[role=tabpanel]');
    if(section) activate(section.id,false,false);
    if(anchor.tagName==='DETAILS') anchor.open=true;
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
