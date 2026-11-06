const metrics = {
  win: {title:'Home win chance', unit:'%', errorUnit:'percentage points', actualLabel:'Home won (100%) or lost (0%)'},
  margin: {title:'Scoring margin', unit:' pts', errorUnit:'points', actualLabel:'ESPN final margin'},
  total: {title:'Total points', unit:' pts', errorUnit:'points', actualLabel:'ESPN final total'}
};
const number = value => value.toFixed(1);
const signed = value => `${value < -0.05 ? '−' : value >= 0.05 ? '+' : ''}${number(Math.abs(value))}`;
const marginLabel = (value,home,away,escape) => Math.abs(value) < .05
  ? 'Even margin' : `${escape(value > 0 ? home : away)} by ${number(Math.abs(value))}`;

function comparisons(game) {
  const actual = game.final;
  const win = game.win?.probability;
  return {
    win: [win == null ? null : win*100, actual ? (actual.home > actual.away ? 100 : 0) : null],
    margin: [game.score?.margin ?? null, actual ? actual.home-actual.away : null],
    total: [game.score?.total ?? null, actual ? actual.home+actual.away : null]
  };
}

function drawChart(points, metric, error, width, escape) {
  const height = error ? 155 : 208;
  const left = 48, right = width-22, top = 15, bottom = height-30;
  const values = points.flatMap(point => error ? [point.actual-point.estimate] : [point.estimate,point.actual]);
  const step = metric === 'win' ? 25 : 10;
  const low = Math.floor(Math.min(...values)/step)*step;
  const high = Math.ceil(Math.max(...values)/step)*step;
  const extent = Math.max(Math.abs(low),Math.abs(high),step);
  const min = error ? -extent : metric === 'win' ? 0 : low;
  const max = error ? extent : metric === 'win' ? 100 : Math.max(high,min+step);
  const x = index => points.length === 1 ? (left+right)/2 : left+(right-left)*index/(points.length-1);
  const y = value => bottom-(bottom-top)*(value-min)/(max-min);
  const ticks = Array.from({length:5},(_,i) => min+(max-min)*i/4);
  const axisUnit = metric === 'win' ? (error ? ' pp' : '%') : '';
  const grid = ticks.map(value => `<line class="${value === 0 ? 'archive-zero' : 'archive-grid'}" x1="${left}" x2="${right}" y1="${y(value)}" y2="${y(value)}"/><text x="${left-7}" y="${y(value)+4}" text-anchor="end">${Number(value.toFixed(1))}${axisUnit}</text>`).join('');
  const labels = [...new Set([0,Math.floor((points.length-1)/2),points.length-1])].map(i =>
    `<text x="${x(i)}" y="${height-8}" text-anchor="middle">${escape(points[i].date.slice(5))}</text>`).join('');
  const series = (key, getValue) => {
    const coords = points.map((point,i) => [x(i),y(getValue(point))]);
    const line = `<polyline class="archive-${key}" points="${coords.map(pair=>pair.join(',')).join(' ')}"/>`;
    const dots = coords.map(([cx,cy],i) => {
      const point = points[i];
      const label = error ? `${signed(getValue(point))} ${metrics[metric].errorUnit}` : number(getValue(point))+metrics[metric].unit;
      return `<circle class="archive-dot archive-${key}" cx="${cx}" cy="${cy}" r="3.5"/><circle class="archive-hit" cx="${cx}" cy="${cy}" r="8" data-game="${i}"><title>${escape(point.label)} · ${label}</title></circle>`;
    }).join('');
    return line+dots;
  };
  return `<svg width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" aria-hidden="true">${grid}${labels}${error ? series('error',p=>p.actual-p.estimate) : series('estimate',p=>p.estimate)+series('actual',p=>p.actual)}</svg>`;
}

export function setupArchive({json,team,escape,empty,dateLabel}) {
  const $ = id => document.getElementById(id);
  const month = $('archive-month'), search = $('archive-search'), metric = $('archive-metric');
  const status = $('archive-status'), charts = $('archive-charts'), list = $('archive-games');
  const monthLabel = new Intl.DateTimeFormat('en-US',{month:'long',year:'numeric',timeZone:'UTC'});
  let data, request = 0, chartPoints = [], latestMonth, renderedWidth;

  function displayGame(game) {
    const home = game.home ?? team(game.home_id)?.team ?? `Team ${game.home_id}`;
    const away = game.away ?? team(game.away_id)?.team ?? `Team ${game.away_id}`;
    return {...game,home,away,label:`${away} at ${home}`,values:comparisons(game)};
  }

  function gameDetails(game,index) {
    const {home,away,final,score,win,values} = game;
    const date = dateLabel(game.date);
    const winner = final ? (final.home > final.away ? home : away) : null;
    const pick = win && win.probability !== .5 ? (win.probability > .5 ? home : away) : null;
    const chance = win ? `${escape(home)} ${number(win.probability*100)}% · ${escape(away)} ${number((1-win.probability)*100)}%` : 'No saved win estimate';
    const pickText = win ? (pick ? `${escape(pick)} favored${winner ? (winner === pick ? ' · Correct pick' : ' · Missed pick') : ''}` : 'Even matchup') : '';
    const finalText = final ? `${escape(away)} ${final.away} · ${escape(home)} ${final.home} (${escape(winner)} won)` : gameStatus(game);
    const projected = score ? `${escape(away)} ${number(score.away)} · ${escape(home)} ${number(score.home)}<br>${marginLabel(score.margin,home,away,escape)}` : 'No saved score estimate';
    const tableRows = Object.entries(values).map(([key,[estimate,actual]]) => {
      const {title,unit,errorUnit} = metrics[key];
      return `<tr><th scope="row">${title}</th><td>${estimate == null ? '—' : number(estimate)+unit}</td><td>${actual == null ? '—' : number(actual)+unit}</td><td>${estimate == null || actual == null ? '—' : `${signed(actual-estimate)} ${errorUnit}`}</td></tr>`;
    }).join('');
    const source = /^\d+$/.test(game.game_id) ? `<a href="https://www.espn.com/nba/game/_/gameId/${game.game_id}">View on ESPN</a>` : '';
    return `<details class="archive-game" id="archive-game-${index}"><summary><span class="archive-game-date">${escape(date)}</span><strong>${escape(game.label)}</strong><span class="archive-game-status">${escape(gameStatus(game))}</span></summary>
      <div class="archive-game-body"><dl>
        <div><dt>Win pick</dt><dd>${chance}${pickText ? `<br>${pickText}` : ''}</dd></div>
        <div><dt>Projected score</dt><dd>${projected}</dd></div>
        <div><dt>ESPN result</dt><dd>${finalText}</dd></div>
      </dl><div class="table-scroll" tabindex="0" role="region" aria-label="Forecast errors for ${escape(game.label)}"><table class="table archive-errors"><thead><tr><th scope="col">Measure</th><th scope="col">Estimate</th><th scope="col">Actual</th><th scope="col">Error</th></tr></thead><tbody>${tableRows}</tbody></table></div>${source}</div>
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
      const text = [game.label,game.date,dateLabel(game.date),game.home_abbr,game.away_abbr,game.game_id].join(' ').toLowerCase();
      return terms.every(term=>text.includes(term));
    });
    const key = metric.value;
    const selected = metrics[key];
    chartPoints = games.flatMap((game,index) => {
      const [estimate,actual] = game.values[key];
      return estimate == null || actual == null ? [] : [{index,label:game.label,date:game.date,estimate,actual}];
    });
    status.textContent = status.dataset.error ? 'Could not refresh the archive. Showing the last loaded games.' :
      `${games.length} ${games.length === 1 ? 'game' : 'games'} · ${chartPoints.length} with both a saved estimate and final result`;
    if (chartPoints.length) {
      const availableWidth = Math.max(220,renderedWidth-40);
      const width = Math.max(availableWidth,68+chartPoints.length*15);
      const meanError = chartPoints.reduce((sum,p)=>sum+Math.abs(p.actual-p.estimate),0)/chartPoints.length;
      const picks = key === 'win' ? chartPoints.filter(p=>p.estimate !== 50) : [];
      const accuracy = picks.length ? `${picks.filter(p=>(p.estimate>50)===(p.actual===100)).length} of ${picks.length} picks correct · ` : '';
      charts.innerHTML = `<figure class="archive-figure"><figcaption><h3>${selected.title} vs. actual</h3><p>${accuracy}Average absolute error <strong>${number(meanError)} ${selected.errorUnit}</strong></p></figcaption>
        <div class="archive-legend"><span class="legend-estimate">Saved estimate</span><span class="legend-actual">${selected.actualLabel}</span></div>
        <div class="archive-chart-scroll" tabindex="0" role="region" aria-label="Charts in game order. Individual values are listed in Game details.">
          ${drawChart(chartPoints,key,false,width,escape)}
          <div class="archive-error-title"><h4>Error by game</h4><p>Actual minus estimate. Zero is an exact match.</p></div>
          ${drawChart(chartPoints,key,true,width,escape)}
        </div><p class="feed-status archive-chart-hint">Select a dot to open the game, or browse the details below.${width > availableWidth ? ' Scroll the chart for more games.' : ''}</p></figure>`;
    } else {
      charts.innerHTML = '<p class="archive-chart-empty">Charts appear once a game has both a saved estimate for this measure and an ESPN final.</p>';
    }
    const opened = new Set([...list.querySelectorAll('details[open]')].map(item=>item.dataset.id));
    list.innerHTML = games.length ? games.map(gameDetails).join('') : empty(
      terms.length ? 'No games match your search' : 'No games recorded yet',
      terms.length ? 'Try a team name, abbreviation, or date in this month.' : 'Games will appear here as ESPN schedules and results come in.'
    );
    games.forEach((game,index)=>{
      const detail = $(`archive-game-${index}`);
      detail.dataset.id = game.game_id;
      detail.open = opened.has(game.game_id);
    });
  }

  async function refresh() {
    const version = ++request;
    const selected = month.value;
    const query = selected && selected !== latestMonth ? `?month=${encodeURIComponent(selected)}` : '';
    if (!data || selected !== data.month) {
      status.textContent = 'Loading the archive…';
      charts.hidden = list.hidden = true;
    }
    try {
      const next = await json(`/api/archive${query}`);
      if (version !== request) return;
      latestMonth = next.today.slice(0,7) < next.start.slice(0,7) ? next.start.slice(0,7) : next.today.slice(0,7);
      const choices = [];
      const first = new Date(`${next.start.slice(0,7)}-01T00:00:00Z`);
      for (const date = new Date(`${latestMonth}-01T00:00:00Z`); date >= first; date.setUTCMonth(date.getUTCMonth()-1)) {
        choices.push(`<option value="${date.toISOString().slice(0,7)}">${monthLabel.format(date)}</option>`);
      }
      month.innerHTML = choices.join('');
      month.value = next.month;
      month.disabled = false;
      charts.hidden = list.hidden = false;
      if (JSON.stringify(data) !== JSON.stringify(next) || status.dataset.error || renderedWidth !== charts.clientWidth) {
        data = next;
        delete status.dataset.error;
        render();
      }
    } catch {
      if (version !== request) return;
      status.dataset.error = 'true';
      status.textContent = data ? 'Could not refresh the archive. Showing the last loaded games.' : 'The archive is unavailable. Try Refresh.';
      if (data) {
        month.value = data.month;
        charts.hidden = list.hidden = false;
      }
    }
  }

  month.addEventListener('change',refresh);
  search.addEventListener('input',render);
  metric.addEventListener('change',render);
  window.addEventListener('resize',()=>{
    if (charts.clientWidth && charts.clientWidth !== renderedWidth) render();
  });
  charts.addEventListener('click',event=>{
    const dot = event.target.closest('[data-game]');
    if (!dot) return;
    const detail = $(`archive-game-${chartPoints[Number(dot.dataset.game)].index}`);
    detail.open = true;
    detail.querySelector('summary').focus({preventScroll:true});
    detail.scrollIntoView({block:'start'});
  });
  return {refresh};
}
