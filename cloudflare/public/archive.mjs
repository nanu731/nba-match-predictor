import {teamLogo} from './team-logo.mjs';
import {readRoute,replaceView,gameLink} from './navigation.mjs';
import {recapHTML,comparisonHTML} from './evaluation.mjs';
import {loadGameEvidence} from './game-evidence.mjs';
const metrics = {
  win: {title:'Home win chance', unit:'%', errorUnit:'percentage points', actualLabel:'Home win or loss'},
  margin: {title:'Home scoring margin', unit:' pts', errorUnit:'points', actualLabel:'ESPN final margin'},
  total: {title:'Combined points', unit:' pts', errorUnit:'points', actualLabel:'ESPN combined points'}
};
const number = value => value.toFixed(1);
const signed = value => `${value < -0.05 ? '−' : value >= 0.05 ? '+' : ''}${number(Math.abs(value))}`;
const marginLabel = (value,home,away,escape) => Math.abs(value) < .05
  ? 'Even projected margin' : `${escape(value > 0 ? home : away)} by ${number(Math.abs(value))}`;
const SEASON = 'season';
const PAGE_SIZE = 30;

export function roundedScore(home,away) {
  let h=Math.round(home),a=Math.round(away);
  if(h===a&&home!==away) {
    if(home>away) h++;
    else a++;
  }
  return {home:h,away:a};
}

export function pickResult(probability,final) {
  if (!Number.isFinite(probability)) return 'Unavailable';
  if (!final) return 'Pending';
  if (probability === .5) return '50–50 pick';
  const correct=(probability>.5)===(final.home>final.away);
  return `<span class="pick-result ${correct?'is-correct':'is-incorrect'}">${correct?'✓ Correct':'✗ Incorrect'}</span>`;
}

export function archiveAccuracy(games,model='team',kind='saved') {
  let correct=0,total=0;
  for(const game of games) {
    const win=(model==='darko'?game.darko:game)?.win;
    const evidence=win?.kind==='replay'?'replay':win?.kind==='reconstructed'?'reconstructed':'saved';
    if(evidence!==kind) continue;
    const probability=win?.probability;
    if(!game.final||!Number.isFinite(probability)||probability===.5) continue;
    total++;
    if((probability>.5)===(game.final.home>game.final.away)) correct++;
  }
  return {correct,total};
}

export function archiveCoverage(games,model,key='win') {
  const hasSaved=game=>{
    const value=(model==='darko'?game.darko:game)?.[key==='win'?'win':'score'];
    return !['replay','reconstructed'].includes(value?.kind)&&Number.isFinite(key==='win'?value?.probability:value?.[key]);
  };
  const completed=games.filter(game=>game.final);
  const latestResult=completed.map(game=>game.date).sort().at(-1)??null;
  return {latestResult,latestGraded:completed.filter(hasSaved).map(game=>game.date).sort().at(-1)??null,
    missingLatest:completed.filter(game=>game.date===latestResult&&!hasSaved(game)).length,
    pending:games.filter(game=>!game.final&&hasSaved(game)&&!['STATUS_CANCELED','STATUS_POSTPONED'].includes(game.status)).length};
}

function originLabel(forecast) {
  if(!forecast) return '';
  return ({saved:'Saved before tipoff',recovered:'Recovered pregame record',reconstructed:'Rebuilt from saved inputs',replay:'Historical replay'})[forecast.kind]??'Timing unverified';
}
function originNote(forecast) {
  return forecast?`<span class="input-meaning">${originLabel(forecast)}</span>`:'';
}

export function archiveTableRows(game) {
  const team=comparisons(game),darko=comparisons(game,'darko');
  return Object.keys(metrics).map(key=>{
    const {title,unit,errorUnit}=metrics[key];
    const [original,actual]=team[key],alternative=darko[key][0];
    const estimate=(value,forecast)=>value==null?'Unavailable':number(value)+unit+originNote(forecast);
    const outcome=value=>key==='win'?pickResult(value==null?null:value/100,game.final):
      value==null||actual==null?'Unavailable':`${signed(actual-value)} ${errorUnit}`;
    const result=key==='win'?(actual==null?'Pending':actual===100?'Win':'Loss'):estimate(actual);
    return `<tr><th scope="row">${title}</th><td>${estimate(alternative,game.darko?.[key==='win'?'win':'score'])}</td><td>${estimate(original,game[key==='win'?'win':'score'])}</td><td>${result}</td><td>${outcome(alternative)}</td><td>${outcome(original)}</td></tr>`;
  }).join('');
}

function archiveMonths(start,through) {
  const months = [];
  const last = through.slice(0,7);
  for (const date = new Date(`${start.slice(0,7)}-01T00:00:00Z`); date.toISOString().slice(0,7) <= last; date.setUTCMonth(date.getUTCMonth()+1)) {
    months.push(date.toISOString().slice(0,7));
  }
  return months;
}

export async function loadArchiveSeason(json,latest,path='/api/archive') {
  const through = latest.today < latest.regular_season_end ? latest.today : latest.regular_season_end;
  const months = archiveMonths(latest.start,through);
  const parts = await Promise.all(months.map(month => month === latest.month ? latest : json(`${path}?month=${month}`)));
  // Later records take precedence if ESPN reschedules an event into another month.
  const byId = new Map(parts.flatMap(part => part.games.map(game => [game.game_id,game])));
  const games = [...byId.values()].filter(game => game.date >= latest.start && game.date <= through)
    .sort((a,b) => a.tipoff.localeCompare(b.tipoff) || a.game_id.localeCompare(b.game_id));
  return {...latest,month:SEASON,games,coverage_parts:parts.filter(part=>part.coverage).map(part=>({...part.coverage,month:part.month}))};
}

function comparisons(game,model='team') {
  const actual = game.final;
  const estimate = model==='darko'?game.darko:game;
  const win = estimate?.win?.probability;
  return {
    win: [win == null ? null : win*100, actual ? (actual.home > actual.away ? 100 : 0) : null],
    margin: [estimate?.score?.margin ?? null, actual ? actual.home-actual.away : null],
    total: [estimate?.score?.total ?? null, actual ? actual.home+actual.away : null]
  };
}

export function drawChart(points, metric, error, width, escape, season) {
  const pickChart=metric==='win'&&error;
  const pick=point=>point.estimate===50?0:(point.estimate>50)===(point.actual===100)?1:-1;
  const height = error ? 155 : 208;
  const left = pickChart?80:48, right = width-22, top = 15, bottom = height-30;
  const values = points.flatMap(point => error ? (point.actual==null?[]:[point.actual-point.estimate]) : [point.estimate,point.actual]).filter(Number.isFinite);
  if(!values.length) values.push(0);
  const step = metric === 'win' ? 25 : 10;
  const low = Math.floor(Math.min(...values)/step)*step;
  const high = Math.ceil(Math.max(...values)/step)*step;
  const extent = Math.max(Math.abs(low),Math.abs(high),step);
  const min = pickChart?-1:error ? -extent : metric === 'win' ? 0 : low;
  const max = pickChart?1:error ? extent : metric === 'win' ? 100 : Math.max(high,min+step);
  const x = index => points.length === 1 ? (left+right)/2 : left+(right-left)*index/(points.length-1);
  const y = value => bottom-(bottom-top)*(value-min)/(max-min);
  const ticks = pickChart?[-1,0,1]:Array.from({length:5},(_,i) => min+(max-min)*i/4);
  const tickLabel=value=>pickChart?(value===1?'✓ Correct':value===-1?'✗ Incorrect':'50–50'):
    metric==='win'?(value===100?'Win':value===0?'Loss':`${value}%`):Number(value.toFixed(1));
  const grid = ticks.map(value => `<line class="${value === 0 ? 'archive-zero' : 'archive-grid'}" x1="${left}" x2="${right}" y1="${y(value)}" y2="${y(value)}"/><text x="${left-7}" y="${y(value)+4}" text-anchor="end">${tickLabel(value)}</text>`).join('');
  const monthlyTicks = points.flatMap((point,i) => i === 0 || point.date.slice(0,7) !== points[i-1].date.slice(0,7) ? [i] : []);
  const indices = season && monthlyTicks.length > 1 ? monthlyTicks : points.every(point=>point.date===points[0].date)?[Math.floor((points.length-1)/2)]:[0,Math.floor((points.length-1)/2),points.length-1];
  const labelledDates=new Set();
  const labels = [...new Set(indices)].filter(i=>{if(labelledDates.has(points[i].date)) return false;labelledDates.add(points[i].date);return true;}).map(i =>
    `<text x="${x(i)}" y="${height-8}" text-anchor="middle">${escape(points[i].date.slice(5))}</text>`).join('');
  const hitWidth = points.length === 1 ? 8 : Math.min(8,(right-left)/(2*(points.length-1)));
  const series = (key, getValue) => {
    const coords = points.map((point,i) => point.actual==null&&key!=='estimate'?null:[x(i),y(getValue(point))]);
    const segments=[[]];
    for(const pair of coords) {if(pair) segments.at(-1).push(pair.join(','));else segments.push([]);}
    const line = metric==='win'&&key!=='estimate'?'':segments.filter(part=>part.length).map(part=>`<polyline class="archive-${key}" points="${part.join(' ')}"/>`).join('');
    const dots = coords.map((pair,i) => {
      if(!pair) return '';
      const [cx,cy]=pair;
      const point = points[i];
      const label = pickChart?tickLabel(getValue(point)):metric==='win'&&key==='actual'?(getValue(point)===100?'Win':'Loss'):
        error ? `${signed(getValue(point))} ${metrics[metric].errorUnit}` : number(getValue(point))+metrics[metric].unit;
      return `<circle class="archive-dot archive-${key}${point.actual==null?' is-pending':''}" cx="${cx}" cy="${cy}" r="${Math.min(3.5,hitWidth)}"/><ellipse class="archive-hit" cx="${cx}" cy="${cy}" rx="${hitWidth}" ry="8" data-game="${point.index}"><title>${escape(point.label)} · ${label}${point.actual==null?' · Awaiting final score':''}</title></ellipse>`;
    }).join('');
    return line+dots;
  };
  return `<svg width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" aria-hidden="true">${grid}${labels}${error ? series('error',pickChart?pick:p=>p.actual-p.estimate) : series('estimate',p=>p.estimate)+series('actual',p=>p.actual)}</svg>`;
}

export function archiveCalendarDays(month,start,end) {
  const first=new Date(`${month}-01T12:00:00Z`),days=new Date(Date.UTC(first.getUTCFullYear(),first.getUTCMonth()+1,0)).getUTCDate();
  return [...Array(first.getUTCDay()).fill(null),...Array.from({length:days},(_,index)=>{
    const date=`${month}-${String(index+1).padStart(2,'0')}`;
    return {date,day:index+1,disabled:date<start||date>end};
  })];
}

export function spreadAccuracyHTML(games) {
  const matched=games.filter(g=>g.final && g.pregame_margins);
  const errors=['darko','team','book'].map(key=>matched.map(g=>
    Math.abs(g.pregame_margins[key]-(g.final.home-g.final.away))).sort((a,b)=>a-b));
  const n=matched.length;
  const row=(label,stat)=>`<tr><th scope="row">${label}</th>${errors.map(values=>
    `<td>${n?stat(values).toFixed(2)+' pts':'—'}</td>`).join('')}</tr>`;
  return `<p>${n} matched final${n===1?'':'s'} in this view · Pregame tracking from Dec 6, 2026</p>
    <div class="table-scroll" tabindex="0" role="region" aria-label="Matched spread accuracy"><table class="table"><thead><tr><th scope="col">Margin error</th><th scope="col">25% DARKO blend</th><th scope="col">Current Team blend</th><th scope="col">DraftKings</th></tr></thead><tbody>
    ${row('Average miss',v=>v.reduce((a,b)=>a+b,0)/n)}
    ${row('Median miss',v=>(v[Math.floor((n-1)/2)]+v[Math.floor(n/2)])/2)}</tbody></table></div>
    <p class="feed-status">Each column uses the same finals, including overtime, and lines saved 55–60 minutes before tipoff. Every game counts. Blowouts can move the average. The median is the middle miss when games are ordered by error.</p>`;
}

export function spreadRecord(games,source,gap) {
  const picks=games.filter(({spread_pick:p})=>p?.source===source&&p.gap>=gap);
  const results={Covered:0,Missed:0,Push:0,Pending:0};
  let units=0,staked=0;
  for(const {spread_pick:p} of picks) {
    results[p.result]++;
    if(Number.isFinite(p.units)) {units+=p.units;staked++;}
  }
  return {picks,results,units,staked};
}

export function setupArchive({json,team,teams=()=>[],escape,empty,dateLabel}) {
  const $ = id => document.getElementById(id);
  const range = $('archive-range'), search = $('archive-search'), metric = $('archive-metric');
  const teamFilter = $('archive-team'), spreadSource=$('spread-history-source'), spreadGap=$('spread-history-gap');
  const status = $('archive-status'), charts = $('archive-charts'), gameSection = $('archive-games');
  const list = $('archive-game-list'), pager = $('archive-pages'), previous = $('archive-prev'), nextPage = $('archive-next');
  const monthLabel = new Intl.DateTimeFormat('en-US',{month:'long',year:'numeric',timeZone:'UTC'});
  const dateRangeLabel = new Intl.DateTimeFormat('en-US',{month:'short',day:'numeric',year:'numeric',timeZone:'UTC'});
  let data, request = 0, latestMonth, renderedWidth, page = 0, shownGames = [];

  const calendar=$('archive-calendar'),calendarButton=$('archive-calendar-button'),calendarDays=$('archive-calendar-days');
  let selectedDate='',calendarMonth='';
  let savedView={};
  try {savedView=readRoute(localStorage.getItem('nba-archive-view')??'');} catch {}
  const initial=readRoute(location.hash).panel==='archive'?readRoute(location.hash):savedView;
  if(initial.month) {range.innerHTML=`<option value="${escape(initial.month)}">Saved range</option>`;range.value=initial.month;}
  metric.value=initial.metric??'win';spreadGap.value=initial.gap??'0';spreadSource.value=initial.source??'pregame';
  selectedDate=initial.date??'';search.value=initial.q??'';
  let preferredTeam=initial.team??'all';
  function rememberView() {
    const values={month:range.value,date:selectedDate,team:teamFilter.value,q:search.value,metric:metric.value};
    if(metric.value==='spread') {values.gap=spreadGap.value;values.source=spreadSource.value;}
    const linked=readRoute(location.hash).game;if(linked&&search.value===linked) values.game=linked;
    const hash='#archive?'+new URLSearchParams(values);
    try {localStorage.setItem('nba-archive-view',hash);} catch {}
    if(!$('archive').hidden) replaceView('archive',values);
  }
  const calendarEnd=()=>data.today<data.regular_season_end?data.today:data.regular_season_end;
  const shiftDate=(date,days)=>new Date(Date.parse(`${date}T12:00:00Z`)+days*86400000).toISOString().slice(0,10);
  const shiftMonth=(month,offset)=>{const date=new Date(`${month}-01T12:00:00Z`);date.setUTCMonth(date.getUTCMonth()+offset);return date.toISOString().slice(0,7);};
  function drawCalendar(focusDate) {
    if(!data) return;
    calendarMonth||=selectedDate.slice(0,7)||(range.value!==SEASON?range.value:calendarEnd().slice(0,7));
    const end=calendarEnd();
    $('archive-calendar-title').textContent=monthLabel.format(new Date(`${calendarMonth}-01T12:00:00Z`));
    $('archive-calendar-prev').disabled=calendarMonth<=data.start.slice(0,7);
    $('archive-calendar-next').disabled=calendarMonth>=end.slice(0,7);
    const days=archiveCalendarDays(calendarMonth,data.start,end);
    const preferred=focusDate||selectedDate;
    const active=preferred?.startsWith(calendarMonth)?preferred:data.today.startsWith(calendarMonth)?data.today:days.find(day=>day&&!day.disabled)?.date;
    calendarDays.innerHTML=days.map(day=>day?`<button type="button" data-date="${day.date}" aria-label="${escape(dateRangeLabel.format(new Date(`${day.date}T12:00:00Z`)))}" aria-pressed="${selectedDate===day.date}" ${day.date===data.today?'aria-current="date"':''} tabindex="${day.date===active?0:-1}" ${day.disabled?'disabled':''}>${day.day}</button>`:'<span aria-hidden="true"></span>').join('');
    const label=$('archive-date-selection');label.hidden=!selectedDate;
    const dateText=selectedDate?dateRangeLabel.format(new Date(`${selectedDate}T12:00:00Z`)):'';
    label.textContent=selectedDate?`Game date: ${dateText}`:'';
    calendarButton.setAttribute('aria-label',selectedDate?`Change game date: ${dateText}`:'Choose a game date');
    calendarButton.classList.toggle('has-date',!!selectedDate);
    $('archive-date-clear').disabled=!selectedDate;
    if(focusDate) calendarDays.querySelector(`[data-date="${focusDate}"]`)?.focus();
  }
  function positionCalendar() {
    const box=calendarButton.getBoundingClientRect(),popup=calendar.getBoundingClientRect();
    calendar.style.left=`${Math.max(12,Math.min(box.right-popup.width,innerWidth-popup.width-12))}px`;
    calendar.style.top=`${Math.max(12,Math.min(box.bottom+8,innerHeight-popup.height-12))}px`;
  }
  calendar.addEventListener('beforetoggle',event=>{if(event.newState==='open') {calendarMonth=selectedDate.slice(0,7)||(range.value!==SEASON?range.value:calendarEnd().slice(0,7));drawCalendar();}});
  calendar.addEventListener('toggle',event=>{if(event.newState==='open') {positionCalendar();calendarDays.querySelector('[tabindex="0"]')?.focus();}});
  $('archive-calendar-prev').addEventListener('click',()=>{calendarMonth=shiftMonth(calendarMonth,-1);drawCalendar();positionCalendar();});
  $('archive-calendar-next').addEventListener('click',()=>{calendarMonth=shiftMonth(calendarMonth,1);drawCalendar();positionCalendar();});
  calendarDays.addEventListener('keydown',event=>{
    const date=event.target.dataset.date;
    if(!date) return;
    const weekday=new Date(`${date}T12:00:00Z`).getUTCDay();
    const delta={ArrowLeft:-1,ArrowRight:1,ArrowUp:-7,ArrowDown:7,Home:-weekday,End:6-weekday}[event.key];
    if(delta===undefined) return;
    event.preventDefault();const next=shiftDate(date,delta);
    if(next<data.start||next>calendarEnd()) return;
    calendarMonth=next.slice(0,7);drawCalendar(next);positionCalendar();
  });
  calendarDays.addEventListener('click',async event=>{
    const date=event.target.closest('[data-date]')?.dataset.date;
    if(!date) return;
    const previousDate=selectedDate;selectedDate=date;page=0;calendar.hidePopover();calendarButton.focus();
    if(range.value!==SEASON&&range.value!==date.slice(0,7)) {
      range.value=date.slice(0,7);
      if(!await refresh()&&selectedDate===date) selectedDate=previousDate;
    } else render();
    drawCalendar();rememberView();
  });
  $('archive-date-clear').addEventListener('click',()=>{selectedDate='';page=0;drawCalendar();render();rememberView();calendar.hidePopover();calendarButton.focus();});

  function displayGame(game) {
    const home = game.home ?? team(game.home_id)?.team ?? `Team ${game.home_id}`;
    const away = game.away ?? team(game.away_id)?.team ?? `Team ${game.away_id}`;
    return {...game,home,away,label:`${away} at ${home}`};
  }

  function gameDetails(game,index) {
    const {home,away,final} = game;
    const date = dateLabel(game.date);
    const winner=final?(final.home>final.away?home:away):null;
    const verdict=(model,win)=>{
      if(!Number.isFinite(win?.probability)) return `${model}: No pick`;
      const origin=win.kind==='saved'?'':` (${originLabel(win)})`;
      if(win.probability===.5) return `${model}: 50–50${origin}`;
      return `${model}: ${escape(win.probability>.5?home:away)} · ${pickResult(win.probability,final)}${origin}`;
    };
    const modelSummary=(estimate,unavailable={})=>{
      const win=estimate?.win, score=estimate?.score;
      const reason=typeof unavailable==='string'?{win:unavailable,score:unavailable}:unavailable;
      if(!win&&!score&&reason?.win&&reason.win===reason.score) return `Win chance and projected score unavailable. ${escape(reason.win)}`;
      const chance=win?`${escape(home)} ${number(win.probability*100)}% · ${escape(away)} ${number((1-win.probability)*100)}%${originNote(win)}`:
        escape(reason?.win??'No saved win estimate');
      const display=score?roundedScore(score.home,score.away):null;
      const projected=display?(display.home===display.away?'Equal projected scores':`${escape(away)} ${display.away} · ${escape(home)} ${display.home}<br>${marginLabel(score.margin,home,away,escape)}`)+
        originNote(score):escape(reason?.score??'No saved score estimate');
      return `Win chance: ${chance}<br>Projected score: ${projected}`;
    };
    const source = /^\d+$/.test(game.game_id) ? `<a href="https://www.espn.com/nba/game/_/gameId/${game.game_id}">View on ESPN</a>` : '';
    return `<details class="archive-game" id="archive-game-${index}"><summary><span class="archive-game-date">${escape(date)}</span><strong>${teamLogo(game.away_id)}${escape(away)} at ${teamLogo(game.home_id)}${escape(home)}</strong><span class="archive-game-status">${final?`${escape(winner)} won ${Math.max(final.home,final.away)}–${Math.min(final.home,final.away)}`:escape(gameStatus(game))}</span>${final?`<span class="archive-picks">${verdict('DARKO',game.darko?.win)}<br>${verdict('Team',game.win)}</span>`:''}</summary>
      <div class="archive-game-body"><dl>
        <div><dt>DARKO</dt><dd>${modelSummary(game.darko,game.darko?.unavailable)}</dd></div>
        <div><dt>Team model</dt><dd>${modelSummary(game,game.team_unavailable)}</dd></div>
      </dl><details class="comparison-assumptions"><summary>Compare win chance, margin and total</summary><div class="table-scroll" tabindex="0" role="region" aria-label="Forecast comparisons for ${escape(game.label)}"><table class="table archive-errors"><caption>Win and loss refer to the home team. Score error is the actual margin or total minus the forecast.</caption><thead><tr><th scope="col">Measure</th><th scope="col">DARKO estimate</th><th scope="col">Team estimate</th><th scope="col">Actual</th><th scope="col">DARKO result / error</th><th scope="col">Team result / error</th></tr></thead><tbody>${archiveTableRows(game)}</tbody></table></div></details>
      ${game.team_recovered?'<p class="feed-status">Saved Team estimates come from their original pregame records.</p>':''}
      ${game.win?.kind==='replay'||game.score?.kind==='replay'?'<p class="feed-status">An estimate labeled Historical replay was calculated after the game using earlier game dates. Only that estimate is excluded from saved-pick accuracy.</p>':''}
      ${game.darko?.minute_assumptions?.length?`<p class="feed-status">DARKO assumed 0 minutes for ${game.darko.minute_assumptions.map(player=>escape(player.name)).join(', ')} because their projected minutes were missing.</p>`:''}
      ${game.darko?.reconstructed?'<p class="feed-status">DARKO estimate recalculated using inputs saved before tipoff.</p>':''}<p><a href="${escape(gameLink(game))}">Open this game</a>${source?` · ${source}`:''}</p><div class="game-evidence" aria-live="polite"></div></div>
    </details>`;
  }

  function gameStatus(game) {
    if (game.final) return 'Final';
    if (game.status === 'STATUS_CANCELED') return 'Canceled';
    if (game.status === 'STATUS_POSTPONED') return 'Postponed';
    return Date.parse(game.tipoff) > Date.now() && game.status === 'STATUS_SCHEDULED' ? 'Scheduled' : 'Awaiting ESPN final';
  }

  function updateTeams() {
    const selectedTeam = preferredTeam??teamFilter.value;
    const choices = new Map([...teamFilter.options].filter(option=>option.value!=='all').map(option=>[option.value,option.textContent]));
    for (const row of teams()) choices.set(String(row.team_id),row.team);
    for (const game of (data?.games??[]).map(displayGame)) {
      if (!choices.has(String(game.home_id))) choices.set(String(game.home_id),game.home);
      if (!choices.has(String(game.away_id))) choices.set(String(game.away_id),game.away);
    }
    teamFilter.innerHTML = '<option value="all">All teams</option>'+[...choices].sort((a,b)=>a[1].localeCompare(b[1]))
      .map(([id,name])=>`<option value="${escape(id)}">${escape(name)}</option>`).join('');
    const found=[...teamFilter.options].some(option=>option.value===selectedTeam);
    teamFilter.value=found?selectedTeam:'all';if(found) preferredTeam=null;
  }

  function renderSpreads(games) {
    $('spread-accuracy').innerHTML=spreadAccuracyHTML(games);
    const challenger=spreadSource.value==='challenger';
    const history=challenger?games.map(game=>({...game,spread_pick:game.challenger_spread})):games;
    const {picks,results,units,staked}=spreadRecord(history,spreadSource.value,Number(spreadGap.value));
    const signedNumber=(n,digits=0)=>(n>0?'+':'')+n.toFixed(digits);
    const handicap=n=>n===0?'PK':signedNumber(n,Number.isInteger(n)?0:2);
    const roi=staked?signedNumber(100*units/staked,2)+'%':'—';
    $('spread-history-summary').textContent=`${picks.length} picks · ${results.Covered} wins, ${results.Missed} losses, ${results.Push} pushes · ${results.Pending} pending · ROI ${roi}`+
      (staked?` (${signedNumber(units,2)} units on ${staked} settled stakes)`:'');
    const replay=spreadSource.value==='replay';
    const note=challenger?'25% DARKO and 75% DraftKings moneyline-implied margin. Tracking starts December 6 using inputs saved 55–60 minutes before tipoff.':replay?'Historical replay uses DraftKings opening lines. These picks were reconstructed after the games.':'Pregame picks use the Team projection and DraftKings lines saved 55–60 minutes before tipoff.';
    const rows=picks.map(game=>{
      const p=game.spread_pick,home=escape(game.home_abbr||game.home),away=escape(game.away_abbr||game.away);
      const side=p.side==='home'?home:away,posted=p.side==='home'?p.book_home_handicap:-p.book_home_handicap;
      return `<tr><th scope="row"><a href="${escape(gameLink(game))}">${teamLogo(game.away_id)}${away} at ${teamLogo(game.home_id)}${home}</a><br><small>${escape(dateLabel(game.date))}</small></th><td>${home} ${handicap(p.model_home_handicap)}</td><td>${home} ${handicap(p.book_home_handicap)}</td><td>${p.gap.toFixed(2)}</td><td>${side} ${handicap(posted)}</td><td>${p.price==null?'—':signedNumber(p.price)}</td><td>${escape(p.result)}</td></tr>`;
    });
    $('spread-history-table').innerHTML=`<p class="feed-status">${note}</p>`+(rows.length?
      `<div class="table-scroll" tabindex="0" role="region" aria-label="Spread picks by game"><table class="table"><thead><tr>${['Game','Model line','DraftKings line','Gap (pts)','Our side','Odds','Result'].map(label=>`<th scope="col">${label}</th>`).join('')}</tr></thead><tbody>${rows.join('')}</tbody></table></div>`:
      '<p>No spread picks match these filters.</p>')+(!replay?'<p><a href="#archive?month=season&amp;metric=spread&amp;source=replay">View the full historical replay</a></p>':'');
  }

  function render() {
    if (!data) return;
    updateTeams();
    const selectedTeam = teamFilter.value;
    renderedWidth = charts.clientWidth;
    const terms = search.value.toLowerCase().trim().split(/\s+/).filter(Boolean);
    const games = data.games.map(displayGame).filter(game => {
      if(selectedDate&&game.date!==selectedDate) return false;
      if (selectedTeam!=='all'&&String(game.home_id)!==selectedTeam&&String(game.away_id)!==selectedTeam) return false;
      if (!terms.length) return true;
      const text = [game.label,game.date,dateLabel(game.date),game.home_abbr,game.away_abbr,game.game_id].join(' ').toLowerCase();
      return terms.every(term=>text.includes(term));
    });
    games.sort((a,b)=>b.tipoff.localeCompare(a.tipoff)||b.game_id.localeCompare(a.game_id));
    shownGames = games;
    const recap=$('archive-recap');
    const spreads=metric.value==='spread';
    $('archive-spreads').hidden=!spreads;
    for(const element of [charts,gameSection,$('archive-coverage-details'),$('archive-evaluation-details'),$('archive-jump'),$('archive-spread-jump')]) element.hidden=spreads;
    if(spreads) {
      recap.hidden=true;
      status.textContent=status.dataset.error?'Could not refresh the archive. Showing the last loaded games.':'';
      renderSpreads(games);
      return;
    }
    const position=selectedDate||terms.length||games.length===1?recap:$('archive-evaluation-details');
    if(position.nextElementSibling!==gameSection) position.after(gameSection);
    recap.hidden=!games.length;
    $('archive-clear-matchup').hidden=!!games.length||(selectedTeam==='all'&&!terms.length);
    $('archive-clear-matchup').textContent=selectedDate?`Show all games for ${dateLabel(selectedDate)}`:'Show all teams in this range';
    const recapDate=selectedDate||games.filter(game=>game.final).map(game=>game.date).sort().at(-1)||data.today;
    $('archive-recap').innerHTML=recapHTML(games.filter(game=>game.date===recapDate),escape,recapDate);
    $('archive-evaluation').innerHTML=comparisonHTML(games,escape);
    const key = metric.value;
    const selected = metrics[key];
    const season = data.month === SEASON;
    const coverage = season ? `${dateRangeLabel.format(new Date(data.start))} – ${dateRangeLabel.format(new Date(data.regular_season_end))} · ` : '';
    status.textContent = status.dataset.error ? 'Could not refresh the archive. Showing the last loaded games.' :
      `${coverage}${games.length} ${games.length === 1 ? 'game' : 'games'} · ${games.filter(game=>game.final).length} final${games.filter(game=>game.final).length===1?'':'s'}`;
    charts.innerHTML=(games.length?['darko','team']:[]).map(model=>{
      const modelName=model==='darko'?'DARKO':'Team model';
      const coverage=archiveCoverage(games,model,key);
      const updates=[coverage.latestResult?`Results through ${dateLabel(coverage.latestResult)}.`:'No final scores in this view yet.',
        coverage.latestGraded?`Latest graded ${modelName} game: ${dateLabel(coverage.latestGraded)}.`:'',
        coverage.missingLatest?`${dateLabel(coverage.latestResult)}: ${coverage.missingLatest} completed game${coverage.missingLatest===1?' has':'s have'} no saved ${modelName} prediction for this chart.`:'',
        coverage.pending?`${coverage.pending} saved prediction${coverage.pending===1?' is':'s are'} awaiting final scores.`:'',
        ''].filter(Boolean).join(' ');
      const updateNote=`<p class="feed-status archive-coverage" role="status">${escape(updates)}</p>`;
      const allPoints=games.flatMap((game,index)=>{
        const [estimate,actual]=comparisons(game,model)[key];
        const forecast=(model==='darko'?game.darko:game)?.[key==='win'?'win':'score'];
        return estimate==null?[]:[{index,label:game.label,date:game.date,tipoff:game.tipoff,estimate,actual,kind:['replay','reconstructed'].includes(forecast?.kind)?forecast.kind:'saved'}];
      });
      return ['saved','reconstructed','replay'].map(kind=>{
      const points=allPoints.filter(point=>point.kind===kind).sort((a,b)=>a.tipoff.localeCompare(b.tipoff));
      const heading=`${modelName}${kind==='replay'?' · Historical replay':kind==='reconstructed'?' · Rebuilt from saved inputs':''} · ${key==='win'?'Home win chances and results':selected.title+' vs. actual'}`;
      if(!points.length) return kind!=='saved'?'':`<section class="archive-figure"><h3>${heading}</h3>${updateNote}<p class="archive-chart-empty">No games in this view have a saved pregame forecast. See historical replays below when available.</p></section>`;
      const availableWidth=Math.max(220,renderedWidth-40);
      const width=Math.max(availableWidth,68+points.length*(season?8:15));
      const completed=points.filter(point=>point.actual!=null);
      const meanError=completed.length?completed.reduce((sum,p)=>sum+Math.abs(p.actual-p.estimate),0)/completed.length:null;
      const {correct,total}=archiveAccuracy(games,model,kind);
      const accuracy=total?`${correct} of ${total} picks correct · ${number(100*correct/total)}%`:completed.length?'50–50 picks only':'Awaiting final scores';
      return `<figure class="archive-figure"><figcaption><h3>${heading}</h3>${kind==='saved'?updateNote:''}<p>${key==='win'?accuracy:meanError==null?'Awaiting final scores':`Average absolute error <strong>${number(meanError)} ${selected.errorUnit}</strong> (average miss)`}</p>${kind==='reconstructed'?'<p class="feed-status">Calculated later from retained pregame inputs. Kept separate from original saved forecasts.</p>':''}${kind==='replay'?'<p class="feed-status">Replay calculated after the game using earlier game dates. It does not count toward saved pregame performance.</p>':''}</figcaption>
        ${key==='win'?'<p>Each game shows the predicted home win chance and whether home won.</p>':key==='margin'?'<p>Home points minus away points. Positive means home is ahead.</p>':'<p>Combined points add both teams’ scores.</p>'}<div class="archive-legend">${points.some(point=>point.actual==null)?'<span>Dashed dots: awaiting final score (not graded)</span>':''}<span class="legend-estimate">${modelName} estimate</span><span class="legend-actual">${selected.actualLabel}</span></div>
        <div class="archive-chart-scroll" tabindex="0" role="region" aria-label="${modelName} charts in game order. See game details for individual values.">
          ${drawChart(points,key,false,width,escape,season)}
          <div class="archive-error-title"><h4>${key==='win'?'Pick by game':'Error by game'}</h4><p>${key==='win'?'Each pick is correct, incorrect or 50–50.':key==='margin'?'Actual home margin minus projected home margin. +3 means home’s margin was 3 points higher than projected; zero is an exact match.':'Actual combined points minus projected combined points. +3 means the teams scored 3 more points than projected; zero is an exact match.'}</p></div>
          ${drawChart(points,key,true,width,escape,season)}
        </div><p class="feed-status archive-chart-hint">Select a point to open its game.${width>availableWidth?' Scroll the chart for more games.':''}</p></figure>`;
      }).join('');
    }).join('');
    const coverageParts=data.coverage_parts??(data.coverage?[data.coverage]:[]);
    $('archive-collection').innerHTML=coverageParts.length?`<p>${data.games.length} unique known games in the whole date range, before search or team filters. Collection counts below overlap; they are not a shrinking funnel.${data.month===SEASON?' Monthly records are shown separately because a rescheduled game can appear in more than one month.':''}</p>`+coverageParts.map(part=>`${part.month?`<h4>${escape(part.month)}</h4>`:''}`+['darko','team'].map(model=>{
      const row=part.models[model];
      const reasons=Object.entries(row.missing_win_reasons).map(([key,value])=>`${key.replaceAll('_',' ')}: ${value}`).join(' · ');
      return `<h5>${model==='darko'?'DARKO':'Team model'}</h5><p>${row.known_games} known · ${row.captured_on_time} observed before tipoff · ${row.saved_win} saved win estimates · ${row.saved_score} saved scores · ${row.settled_win} win estimates with finals.</p><p class="feed-status">Missing win records — ${escape(reasons)}. Last saved: ${row.last_saved_at?escape(new Date(row.last_saved_at).toLocaleString()):'Unavailable'}.</p>`;
    }).join('')).join('')+'<p class="feed-status">Missing records do not prove an import failed. Reasons describe the last retained attempt. Rebuilt estimates and replays are excluded here. Price and training coverage are shown in Betting picks.</p>':'<p>Collection details unavailable for this response.</p>';
    renderGamePage();
  }

  function renderGamePage() {
    const count = shownGames.length;
    page = Math.min(page,Math.max(0,Math.ceil(count/PAGE_SIZE)-1));
    const start = page*PAGE_SIZE;
    const games = shownGames.slice(start,start+PAGE_SIZE);
    const opened = new Set([...list.querySelectorAll('details[open]')].map(item=>item.dataset.id));
    const filtering = !!selectedDate || search.value.trim().length > 0 || teamFilter.value !== 'all';
    list.innerHTML = games.length ? games.map((game,i)=>gameDetails(game,start+i)).join('') : empty(
      filtering ? (teamFilter.value!=='all'?`No games for ${escape(teamFilter.selectedOptions[0].textContent)}${selectedDate?' on '+escape(dateLabel(selectedDate)):''}`:'No games match your filters') : 'No games recorded yet',
      filtering ? 'Try a different date or team.' : 'Games appear here as ESPN publishes schedules and results.'
    );
    games.forEach((game,i)=>{
      const detail = $(`archive-game-${start+i}`);
      detail.dataset.id = game.game_id;
      detail.addEventListener('toggle',()=>{if(detail.open) loadGameEvidence(detail.querySelector('.game-evidence'),game,json,escape);});
      detail.open = opened.has(game.game_id);
    });
    pager.hidden = count <= PAGE_SIZE;
    previous.disabled = start === 0;
    nextPage.disabled = start+PAGE_SIZE >= count;
    $('archive-page-count').textContent = count ? `${start+1}–${start+games.length} of ${count}` : '';
  }

  async function refresh() {
    const placeholder = $('archive-placeholder');
    const version = ++request;
    const selected = range.value;
    const query = selected && selected !== SEASON && selected !== latestMonth ? `?month=${encodeURIComponent(selected)}` : '';
    if (!data || selected !== data.month) {
      status.textContent = 'Loading the archive…';
      charts.hidden = gameSection.hidden = $('archive-spreads').hidden = true;
      placeholder.hidden = false;
    }
    try {
      const snapshot = await json(`/api/archive${query}`);
      if (version !== request) return;
      const next = selected === SEASON ? await loadArchiveSeason(json,snapshot) : snapshot;
      if (version !== request) return;
      const through=next.today<next.regular_season_end?next.today:next.regular_season_end;
      latestMonth = through.slice(0,7) < next.start.slice(0,7) ? next.start.slice(0,7) : through.slice(0,7);
      const choices = archiveMonths(next.start,latestMonth).reverse().map(month =>
        `<option value="${month}">${monthLabel.format(new Date(`${month}-01T00:00:00Z`))}</option>`);
      range.innerHTML = `<option value="${SEASON}">Full regular season</option>${choices.join('')}`;
      range.value = next.month;
      range.disabled = false;calendarButton.disabled=false;
      charts.hidden = gameSection.hidden = metric.value==='spread';
      $('archive-spreads').hidden=metric.value!=='spread';
      if (JSON.stringify(data) !== JSON.stringify(next) || status.dataset.error || renderedWidth !== charts.clientWidth) {
        if (data?.month !== next.month) page = 0;
        data = next;
        delete status.dataset.error;
        render();
      }
      drawCalendar();
      return true;
    } catch {
      if (version !== request) return;
      status.dataset.error = 'true';
      status.textContent = data ? 'Could not refresh the archive. Showing the last loaded games.' : 'The archive is unavailable. Try Refresh.';
      if (data) {
        range.value = data.month;
        render();
      }
      return false;
    } finally {
      if (version === request) placeholder.hidden = true;
    }
  }

  range.addEventListener('change',()=>{selectedDate='';calendarMonth='';page=0;render();rememberView();refresh();});
  search.addEventListener('input',()=>{page=0;render();rememberView();});
  $('archive-clear-matchup').addEventListener('click',()=>{search.value='';teamFilter.value='all';preferredTeam=null;page=0;render();rememberView();list.querySelector('summary')?.focus();});
  teamFilter.addEventListener('change',()=>{page=0;render();rememberView();});
  function showPage(change) {page+=change;renderGamePage();list.querySelector('summary')?.focus({preventScroll:true});gameSection.scrollIntoView({block:'start'});}
  previous.addEventListener('click',()=>showPage(-1));
  nextPage.addEventListener('click',()=>showPage(1));
  for(const control of [metric,spreadSource,spreadGap]) control.addEventListener('change',()=>{render();rememberView();});
  window.addEventListener('resize',()=>{
    if(calendar.matches(':popover-open')) positionCalendar();
    if (charts.clientWidth && charts.clientWidth !== renderedWidth) render();
  });
  charts.addEventListener('click',event=>{
    const dot = event.target.closest('[data-game]');
    if (!dot) return;
    const index = Number(dot.dataset.game);
    const targetPage = Math.floor(index/PAGE_SIZE);
    if (page !== targetPage) {
      page = targetPage;
      renderGamePage();
    }
    const detail = $(`archive-game-${index}`);
    detail.open = true;
    detail.querySelector('summary').focus({preventScroll:true});
    detail.scrollIntoView({block:'start'});
  });
  async function openView(route) {
    metric.value=route.metric??'win';spreadSource.value=route.source??'pregame';spreadGap.value=route.gap??'0';
    search.value=route.q??'';selectedDate=route.date??'';preferredTeam=route.team??'all';
    if(route.month) {range.innerHTML+=`<option value="${escape(route.month)}">Requested range</option>`;range.value=route.month;}
    if(route.date&&route.month!==SEASON) {range.innerHTML+=`<option value="${route.date.slice(0,7)}">Requested month</option>`;range.value=route.date.slice(0,7);selectedDate=route.date;}
    if(!await refresh()) return;
    if(route.team&&[...teamFilter.options].some(option=>option.value===route.team)) teamFilter.value=route.team;
    if(route.game) {search.value=route.game;selectedDate='';}
    page=0;render();
    const detail=route.game?[...list.querySelectorAll('details[data-id]')].find(item=>item.dataset.id===route.game):null;
    if(detail) {detail.open=true;detail.querySelector('summary').focus({preventScroll:true});detail.scrollIntoView({block:'start'});}
  }
  return {refresh,updateTeams,openView,rememberView};
}
