const metrics = {
  win: {title:'Home win chance', unit:'%', errorUnit:'percentage points', actualLabel:'Home win or loss'},
  margin: {title:'Scoring margin', unit:' pts', errorUnit:'points', actualLabel:'ESPN final margin'},
  total: {title:'Total points', unit:' pts', errorUnit:'points', actualLabel:'ESPN final total'}
};
const number = value => value.toFixed(1);
const signed = value => `${value < -0.05 ? '−' : value >= 0.05 ? '+' : ''}${number(Math.abs(value))}`;
const marginLabel = (value,home,away,escape) => Math.abs(value) < .05
  ? 'Even margin' : `${escape(value > 0 ? home : away)} by ${number(Math.abs(value))}`;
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
  if (!Number.isFinite(probability)) return '—';
  if (!final) return 'Pending';
  if (probability === .5) return 'Even pick';
  const correct=(probability>.5)===(final.home>final.away);
  return `<span class="pick-result ${correct?'is-correct':'is-incorrect'}">${correct?'✓ Correct':'✗ Incorrect'}</span>`;
}

export function archiveAccuracy(games,model='team') {
  let correct=0,total=0;
  for(const game of games) {
    const probability=(model==='darko'?game.darko:game)?.win?.probability;
    if(!game.final||!Number.isFinite(probability)||probability===.5) continue;
    total++;
    if((probability>.5)===(game.final.home>game.final.away)) correct++;
  }
  return {correct,total};
}

export function archiveTableRows(game) {
  const team=comparisons(game),darko=comparisons(game,'darko');
  return Object.keys(metrics).map(key=>{
    const {title,unit,errorUnit}=metrics[key];
    const [original,actual]=team[key],alternative=darko[key][0];
    const estimate=value=>value==null?'—':number(value)+unit;
    const outcome=value=>key==='win'?pickResult(value==null?null:value/100,game.final):
      value==null||actual==null?'—':`${signed(actual-value)} ${errorUnit}`;
    const result=key==='win'?(actual==null?'Pending':actual===100?'Win':'Loss'):estimate(actual);
    return `<tr><th scope="row">${title}</th><td>${estimate(original)}</td><td>${estimate(alternative)}</td><td>${result}</td><td>${outcome(original)}</td><td>${outcome(alternative)}</td></tr>`;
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
  return {...latest,month:SEASON,games};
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

function drawChart(points, metric, error, width, escape, season) {
  const pickChart=metric==='win'&&error;
  const pick=point=>point.estimate===50?0:(point.estimate>50)===(point.actual===100)?1:-1;
  const height = error ? 155 : 208;
  const left = pickChart?80:48, right = width-22, top = 15, bottom = height-30;
  const values = points.flatMap(point => error ? [point.actual-point.estimate] : [point.estimate,point.actual]);
  const step = metric === 'win' ? 25 : 10;
  const low = Math.floor(Math.min(...values)/step)*step;
  const high = Math.ceil(Math.max(...values)/step)*step;
  const extent = Math.max(Math.abs(low),Math.abs(high),step);
  const min = pickChart?-1:error ? -extent : metric === 'win' ? 0 : low;
  const max = pickChart?1:error ? extent : metric === 'win' ? 100 : Math.max(high,min+step);
  const x = index => points.length === 1 ? (left+right)/2 : left+(right-left)*index/(points.length-1);
  const y = value => bottom-(bottom-top)*(value-min)/(max-min);
  const ticks = pickChart?[-1,0,1]:Array.from({length:5},(_,i) => min+(max-min)*i/4);
  const tickLabel=value=>pickChart?(value===1?'✓ Correct':value===-1?'✗ Incorrect':'Even'):
    metric==='win'?(value===100?'Win':value===0?'Loss':`${value}%`):Number(value.toFixed(1));
  const grid = ticks.map(value => `<line class="${value === 0 ? 'archive-zero' : 'archive-grid'}" x1="${left}" x2="${right}" y1="${y(value)}" y2="${y(value)}"/><text x="${left-7}" y="${y(value)+4}" text-anchor="end">${tickLabel(value)}</text>`).join('');
  const monthlyTicks = points.flatMap((point,i) => i === 0 || point.date.slice(0,7) !== points[i-1].date.slice(0,7) ? [i] : []);
  const indices = season && monthlyTicks.length > 1 ? monthlyTicks : [0,Math.floor((points.length-1)/2),points.length-1];
  const labels = [...new Set(indices)].map(i =>
    `<text x="${x(i)}" y="${height-8}" text-anchor="middle">${escape(points[i].date.slice(5))}</text>`).join('');
  const hitWidth = points.length === 1 ? 8 : Math.min(8,(right-left)/(2*(points.length-1)));
  const series = (key, getValue) => {
    const coords = points.map((point,i) => [x(i),y(getValue(point))]);
    const line = `<polyline class="archive-${key}" points="${coords.map(pair=>pair.join(',')).join(' ')}"/>`;
    const dots = coords.map(([cx,cy],i) => {
      const point = points[i];
      const label = pickChart?tickLabel(getValue(point)):metric==='win'&&key==='actual'?(getValue(point)===100?'Win':'Loss'):
        error ? `${signed(getValue(point))} ${metrics[metric].errorUnit}` : number(getValue(point))+metrics[metric].unit;
      return `<circle class="archive-dot archive-${key}" cx="${cx}" cy="${cy}" r="${Math.min(3.5,hitWidth)}"/><ellipse class="archive-hit" cx="${cx}" cy="${cy}" rx="${hitWidth}" ry="8" data-game="${point.index}"><title>${escape(point.label)} · ${label}</title></ellipse>`;
    }).join('');
    return line+dots;
  };
  return `<svg width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" aria-hidden="true">${grid}${labels}${error ? series('error',pickChart?pick:p=>p.actual-p.estimate) : series('estimate',p=>p.estimate)+series('actual',p=>p.actual)}</svg>`;
}

export function setupArchive({json,team,escape,empty,dateLabel}) {
  const $ = id => document.getElementById(id);
  const range = $('archive-range'), search = $('archive-search'), metric = $('archive-metric');
  const status = $('archive-status'), charts = $('archive-charts'), gameSection = $('archive-games');
  const list = $('archive-game-list'), pager = $('archive-pages'), previous = $('archive-prev'), nextPage = $('archive-next');
  const monthLabel = new Intl.DateTimeFormat('en-US',{month:'long',year:'numeric',timeZone:'UTC'});
  const dateRangeLabel = new Intl.DateTimeFormat('en-US',{month:'short',day:'numeric',year:'numeric',timeZone:'UTC'});
  let data, request = 0, latestMonth, renderedWidth, page = 0, shownGames = [];

  function displayGame(game) {
    const home = game.home ?? team(game.home_id)?.team ?? `Team ${game.home_id}`;
    const away = game.away ?? team(game.away_id)?.team ?? `Team ${game.away_id}`;
    return {...game,home,away,label:`${away} at ${home}`};
  }

  function gameDetails(game,index) {
    const {home,away,final} = game;
    const date = dateLabel(game.date);
    const winner = final ? (final.home > final.away ? home : away) : null;
    const actual = final ? `${escape(away)} ${final.away} · ${escape(home)} ${final.home} (${escape(winner)} won)` : gameStatus(game);
    const modelSummary=estimate=>{
      const win=estimate?.win, score=estimate?.score;
      const chance=win?`${escape(home)} ${number(win.probability*100)}% · ${escape(away)} ${number((1-win.probability)*100)}%`:'No saved win estimate';
      const display=score?roundedScore(score.home,score.away):null;
      const projected=display?(display.home===display.away?'Even scoring projection':`${escape(away)} ${display.away} · ${escape(home)} ${display.home}<br>${marginLabel(score.margin,home,away,escape)}`):'No saved score estimate';
      return `${chance}<br>${projected}`;
    };
    const source = /^\d+$/.test(game.game_id) ? `<a href="https://www.espn.com/nba/game/_/gameId/${game.game_id}">View on ESPN</a>` : '';
    return `<details class="archive-game" id="archive-game-${index}"><summary><span class="archive-game-date">${escape(date)}</span><strong>${escape(game.label)}</strong><span class="archive-game-status">${escape(gameStatus(game))}</span>${final?`<span class="archive-picks">Team ${pickResult(game.win?.probability,final)} · DARKO ${pickResult(game.darko?.win?.probability,final)}</span>`:''}</summary>
      <div class="archive-game-body"><dl>
        <div><dt>Team model</dt><dd>${modelSummary(game)}</dd></div>
        <div><dt>DARKO</dt><dd>${modelSummary(game.darko)}</dd></div>
        <div><dt>ESPN result</dt><dd>${actual}</dd></div>
      </dl><div class="table-scroll" tabindex="0" role="region" aria-label="Forecast comparisons for ${escape(game.label)}"><table class="table archive-errors"><caption>Win or Loss refers to the home team. Score errors are actual minus estimate.</caption><thead><tr><th scope="col">Measure</th><th scope="col">Team estimate</th><th scope="col">DARKO estimate</th><th scope="col">Actual</th><th scope="col">Team result / error</th><th scope="col">DARKO result / error</th></tr></thead><tbody>${archiveTableRows(game)}</tbody></table></div>
      ${game.darko?.reconstructed?'<p class="feed-status">DARKO estimate reproduced from inputs saved before tipoff.</p>':''}${source}</div>
    </details>`;
  }

  function gameStatus(game) {
    if (game.final) return 'Final';
    if (game.status === 'STATUS_CANCELED') return 'Canceled';
    if (game.status === 'STATUS_POSTPONED') return 'Postponed';
    return Date.parse(game.tipoff) > Date.now() && game.status === 'STATUS_SCHEDULED' ? 'Scheduled' : 'Awaiting ESPN final';
  }

  function render() {
    if (!data) return;
    renderedWidth = charts.clientWidth;
    const terms = search.value.toLowerCase().trim().split(/\s+/).filter(Boolean);
    const games = data.games.map(displayGame).filter(game => {
      if (!terms.length) return true;
      const text = [game.label,game.date,dateLabel(game.date),game.home_abbr,game.away_abbr,game.game_id].join(' ').toLowerCase();
      return terms.every(term=>text.includes(term));
    });
    shownGames = games;
    const key = metric.value;
    const selected = metrics[key];
    const season = data.month === SEASON;
    const coverage = season ? `${dateRangeLabel.format(new Date(data.start))} – ${dateRangeLabel.format(new Date(data.regular_season_end))} · ` : '';
    status.textContent = status.dataset.error ? 'Could not refresh the archive. Showing the last loaded games.' :
      `${coverage}${games.length} ${games.length === 1 ? 'game' : 'games'} · ${games.filter(game=>game.final).length} finals`;
    charts.innerHTML=['team','darko'].map(model=>{
      const modelName=model==='darko'?'DARKO':'Team model';
      const points=games.flatMap((game,index)=>{
        const [estimate,actual]=comparisons(game,model)[key];
        return estimate==null||actual==null?[]:[{index,label:game.label,date:game.date,estimate,actual}];
      });
      if(!points.length) return `<section class="archive-figure"><h3>${modelName} · ${selected.title} vs. actual</h3><p class="archive-chart-empty">Charts appear once a game has both a saved estimate for this measure and an ESPN final.</p></section>`;
      const availableWidth=Math.max(220,renderedWidth-40);
      const width=Math.max(availableWidth,68+points.length*(season?8:15));
      const meanError=points.reduce((sum,p)=>sum+Math.abs(p.actual-p.estimate),0)/points.length;
      const {correct,total}=archiveAccuracy(games,model);
      const accuracy=total?`${correct} of ${total} picks correct · ${number(100*correct/total)}%`:'Even picks';
      return `<figure class="archive-figure"><figcaption><h3>${modelName} · ${selected.title} vs. actual</h3><p>${key==='win'?accuracy:`Average absolute error <strong>${number(meanError)} ${selected.errorUnit}</strong>`}</p></figcaption>
        <div class="archive-legend"><span class="legend-estimate">${modelName} estimate</span><span class="legend-actual">${selected.actualLabel}</span></div>
        <div class="archive-chart-scroll" tabindex="0" role="region" aria-label="${modelName} charts in game order. Individual values are listed in Game details.">
          ${drawChart(points,key,false,width,escape,season)}
          <div class="archive-error-title"><h4>${key==='win'?'Pick by game':'Error by game'}</h4><p>${key==='win'?'Each pick is marked correct, incorrect or even.':'Actual minus estimate. Zero is an exact match.'}</p></div>
          ${drawChart(points,key,true,width,escape,season)}
        </div><p class="feed-status archive-chart-hint">Select a dot to open the game, or browse the details below.${width>availableWidth?' Scroll the chart for more games.':''}</p></figure>`;
    }).join('');
    renderGamePage();
  }

  function renderGamePage() {
    const count = shownGames.length;
    page = Math.min(page,Math.max(0,Math.ceil(count/PAGE_SIZE)-1));
    const start = page*PAGE_SIZE;
    const games = shownGames.slice(start,start+PAGE_SIZE);
    const opened = new Set([...list.querySelectorAll('details[open]')].map(item=>item.dataset.id));
    const filtering = search.value.trim().length > 0;
    list.innerHTML = games.length ? games.map((game,i)=>gameDetails(game,start+i)).join('') : empty(
      filtering ? 'No games match your search' : 'No games recorded yet',
      filtering ? 'Try a team name, abbreviation, or date in this range.' : 'Games will appear here as ESPN schedules and results come in.'
    );
    games.forEach((game,i)=>{
      const detail = $(`archive-game-${start+i}`);
      detail.dataset.id = game.game_id;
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
      charts.hidden = gameSection.hidden = true;
      placeholder.hidden = false;
    }
    try {
      const snapshot = await json(`/api/archive${query}`);
      if (version !== request) return;
      const next = selected === SEASON ? await loadArchiveSeason(json,snapshot) : snapshot;
      if (version !== request) return;
      latestMonth = next.today.slice(0,7) < next.start.slice(0,7) ? next.start.slice(0,7) : next.today.slice(0,7);
      const choices = archiveMonths(next.start,latestMonth).reverse().map(month =>
        `<option value="${month}">${monthLabel.format(new Date(`${month}-01T00:00:00Z`))}</option>`);
      range.innerHTML = `<option value="${SEASON}">Full regular season</option>${choices.join('')}`;
      range.value = next.month;
      range.disabled = false;
      charts.hidden = gameSection.hidden = false;
      if (JSON.stringify(data) !== JSON.stringify(next) || status.dataset.error || renderedWidth !== charts.clientWidth) {
        if (data?.month !== next.month) page = 0;
        data = next;
        delete status.dataset.error;
        render();
      }
    } catch {
      if (version !== request) return;
      status.dataset.error = 'true';
      status.textContent = data ? 'Could not refresh the archive. Showing the last loaded games.' : 'The archive is unavailable. Try Refresh.';
      if (data) {
        range.value = data.month;
        charts.hidden = gameSection.hidden = false;
      }
    } finally {
      if (version === request) placeholder.hidden = true;
    }
  }

  range.addEventListener('change',refresh);
  search.addEventListener('input',()=>{page=0;render();});
  previous.addEventListener('click',()=>{page--;renderGamePage();});
  nextPage.addEventListener('click',()=>{page++;renderGamePage();});
  metric.addEventListener('change',render);
  window.addEventListener('resize',()=>{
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
  return {refresh};
}
