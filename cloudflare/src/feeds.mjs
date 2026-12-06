// Public read-only sources; cache policy and durable writes belong to the Worker.
const ESPN = 'https://site.api.espn.com/apis/site/v2/sports/basketball/nba/';
export const SLEEPER_TEAM_IDS = Object.freeze({ATL:'1', BOS:'2', NOP:'3', CHI:'4', CLE:'5', DAL:'6', DEN:'7', DET:'8', GSW:'9', HOU:'10', IND:'11', LAC:'12', LAL:'13', MIA:'14', MIL:'15', MIN:'16', BKN:'17', NYK:'18', ORL:'19', PHI:'20', PHX:'21', POR:'22', SAC:'23', SAS:'24', OKC:'25', UTA:'26', WAS:'27', TOR:'28', MEM:'29', CHA:'30'});

const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const text = value => typeof value === 'string' && value.trim() && !/[\u0000-\u001f\u007f]/u.test(value) ? value.trim() : null;
const count = value => typeof value === 'number' && Number.isFinite(value) && value >= 0 && Number.isInteger(value);
const collection = (value, name) => {
  if (!Array.isArray(value) || value.some(item => !object(item))) throw new Error(`Invalid ${name} collection`);
  return value;
};
const unique = (rows, key, label) => {
  if (new Set(rows.map(row => row[key])).size !== rows.length) throw new Error(`Duplicate ${label}`);
  return rows;
};
function requiredText(value, name) {
  const result = text(value);
  if (!result) throw new Error(`Invalid ${name}`);
  return result;
}
function identifier(value, name) {
  const result = requiredText(value, name);
  if (/\s/u.test(result)) throw new Error(`Invalid ${name}`);
  return result;
}
export function validDate(value) {
  return typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/u.test(value) &&
    Number.isFinite(Date.parse(`${value}T00:00:00Z`)) && new Date(`${value}T00:00:00Z`).toISOString().slice(0, 10) === value;
}
export function timestamp(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2}(?:\.\d{1,3})?)?(?:Z|[+-]\d{2}:\d{2})$/u.test(value) || !validDate(value.slice(0, 10))) return null;
  const milliseconds = Date.parse(value);
  return Number.isFinite(milliseconds) ? new Date(milliseconds).toISOString().replace('.000Z', 'Z') : null;
}
export function nyDate(value) {
  const parts = new Intl.DateTimeFormat('en-US', {timeZone:'America/New_York', year:'numeric', month:'2-digit', day:'2-digit'}).formatToParts(new Date(value));
  const part = type => parts.find(p => p.type === type).value;
  return `${part('year')}-${part('month')}-${part('day')}`;
}
export function safeTeamLogo(value) {
  return typeof value === 'string' && /^https:\/\/a\.espncdn\.com\/(i\/teamlogos\/nba\/|guid\/)[A-Za-z0-9/_-]+\.png$/u.test(value) ? value : null;
}
export function safeEspnLink(value) {
  if (typeof value !== 'string' || /[\s\\\u0000-\u001f\u007f]/u.test(value)) return null;
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && !url.username && !url.password && !url.port && /(^|\.)espn\.com$/u.test(url.hostname) ? url.href : null;
  } catch { return null; }
}
const color = value => typeof value === 'string' && /^[A-Fa-f0-9]{6}$/u.test(value) ? value : null;
function americanOdds(value) {
  const n=typeof value==='number'?value:typeof value==='string'&&/^[+−-]?\d+$/.test(value)?Number(value.replace('−','-')):NaN;
  return Number.isInteger(n)&&Math.abs(n)>=100&&Math.abs(n)<=100000?n:null;
}
export function parseMarketOdds(rows,home,away,closingOnly=false) {
  if(!Array.isArray(rows)) return null;
  const matches=rows.filter(row=>row?.provider?.id==='100'&&row.provider.name==='DraftKings');
  if(matches.length!==1) return null;
  const row=matches[0];
  for(const [side,id] of [['home',home],['away',away]]) {
    const supplied=row[side+'TeamOdds']?.teamId??row[side+'TeamOdds']?.team?.id;
    if(supplied!==undefined&&String(supplied)!==id) return null;
  }
  const price=side=>americanOdds(row.moneyline?.[side]?.close?.odds??(!closingOnly?
    row[side+'TeamOdds']?.current?.moneyLine?.american??row[side+'TeamOdds']?.moneyLine:undefined));
  const h=price('home'),a=price('away');
  return h===null||a===null?null:{bookmaker:'DraftKings',home_moneyline:h,away_moneyline:a};
}
export function parseGameLines(rows,home,away) {
  if(!Array.isArray(rows)) return null;
  const matches=rows.filter(row=>row?.provider?.id==='100'&&row.provider.name==='DraftKings');
  if(matches.length!==1) return null;
  const row=matches[0];
  for(const [side,id] of [['home',home],['away',away]]) {
    const supplied=row[side+'TeamOdds']?.teamId??row[side+'TeamOdds']?.team?.id;
    if(supplied!==undefined&&String(supplied)!==id) return null;
  }
  const number=value=>typeof value==='number'&&Number.isFinite(value)?value:
    typeof value==='string'&&/^[+−-]?\d+(?:\.\d+)?$/.test(value)?Number(value.replace('−','-')):null;
  const h=number(row.pointSpread?.home?.close?.line),a=number(row.pointSpread?.away?.close?.line);
  const spread=h!==null&&a!==null&&Math.abs(h)<=60&&Math.abs(h+a)<1e-9&&Number.isInteger(h*2)?h:null;
  const over=row.total?.over?.close?.line,under=row.total?.under?.close?.line;
  const total=over!==undefined||under!==undefined?
    typeof over==='string'&&typeof under==='string'&&/^o\d+(?:\.\d+)?$/.test(over)&&/^u\d+(?:\.\d+)?$/.test(under)&&over.slice(1)===under.slice(1)?Number(over.slice(1)):null:
    number(row.overUnder);
  const validTotal=total!==null&&total>=100&&total<=400&&Number.isInteger(total*2)?total:null;
  if(spread===null&&validTotal===null) return null;
  const lines={bookmaker:'DraftKings',home_spread:spread,total:validTotal};
  const homePrice=americanOdds(row.pointSpread?.home?.close?.odds),awayPrice=americanOdds(row.pointSpread?.away?.close?.odds);
  if(spread!==null&&homePrice!==null&&awayPrice!==null) lines.spread_prices={home:homePrice,away:awayPrice};
  const homeMoneyline=americanOdds(row.moneyline?.home?.close?.odds),awayMoneyline=americanOdds(row.moneyline?.away?.close?.odds);
  if(spread!==null&&h===-a&&homeMoneyline!==null&&awayMoneyline!==null)
    lines.spread_moneylines={home:homeMoneyline,away:awayMoneyline};
  return lines;
}

function points(value) {
  if ((typeof value !== 'number' && typeof value !== 'string') || (typeof value === 'string' && !/^\d+(?:\.\d+)?$/u.test(value))) return null;
  const number = Number(value);
  return Number.isFinite(number) && number >= 0 ? number : null;
}

export function parseSchedule(payload) {
  if (!object(payload) || payload.code !== undefined) throw new Error('Invalid ESPN scoreboard');
  const rows = collection(payload.events, 'scoreboard events').map(event => {
    if (!Array.isArray(event.competitions) || !object(event.competitions[0])) throw new Error('Missing game competition');
    const competition = event.competitions[0];
    const competitors = collection(competition.competitors, 'competitors');
    const side = name => {
      const matches = competitors.filter(item => item.homeAway === name);
      if (matches.length !== 1 || !object(matches[0].team)) throw new Error('Invalid home/away competitors');
      return matches[0];
    };
    const home = side('home'), away = side('away');
    const tipoff = timestamp(event.date);
    const year = event.season?.year, seasonType = event.season?.type;
    if (!tipoff || !Number.isInteger(year) || !Number.isInteger(seasonType) || !object(event.status?.type) || typeof event.status.type.completed !== 'boolean') throw new Error('Invalid game time, season or status');
    const homeId = identifier(home.team.id, 'home ID'), awayId = identifier(away.team.id, 'away ID');
    if (homeId === awayId) throw new Error('Home and away IDs must differ');
    const homeScore = points(home.score), awayScore = points(away.score);
    const completed = event.status.type.completed;
    const rawPeriod=event.status.period??competition.status?.period;
    const period=Number.isInteger(rawPeriod)&&rawPeriod>=0?rawPeriod:null;
    if (completed && (homeScore === null || awayScore === null || homeScore === awayScore || !Number.isInteger(homeScore) || !Number.isInteger(awayScore))) throw new Error('Invalid completed game scores');
    const date = nyDate(tipoff);
    const startYear = Number(date.slice(0, 4)) - (Number(date.slice(5, 7)) < 7 ? 1 : 0);
    if (year !== startYear + 1) throw new Error('Game season does not match its date');
    const notes = competition.notes === undefined ? [] : collection(competition.notes, 'competition notes');
    return {
      game_id: identifier(event.id, 'game ID'), tipoff_utc: tipoff, game_date: date,
      home_id: homeId, away_id: awayId,
      home_team: requiredText(home.team.displayName, 'home team name'), away_team: requiredText(away.team.displayName, 'away team name'),
      home_score: homeScore, away_score: awayScore,
      market:parseMarketOdds(competition.odds,homeId,awayId),
      betting_lines:parseGameLines(competition.odds,homeId,awayId),
      status: identifier(event.status.type.name, 'game status'), completed,period,
      overtime:completed&&period!==null&&period>=4?period>4:null,
      season: year - 1, season_type: seasonType,
      neutral_site: typeof competition.neutralSite === 'boolean' ? competition.neutralSite : null,
      cup_final: notes.some(note => typeof note.headline === 'string' && /(NBA Cup|In-Season Tournament).*Championship/iu.test(note.headline)),
      home_abbreviation: text(home.team.abbreviation), away_abbreviation: text(away.team.abbreviation),
      home_color: color(home.team.color), away_color: color(away.team.color),
      home_logo: safeTeamLogo(home.team.logo), away_logo: safeTeamLogo(away.team.logo)
    };
  });
  return unique(rows, 'game_id', 'game IDs');
}

export function parseTeams(payload) {
  const teams = payload?.sports?.[0]?.leagues?.[0]?.teams;
  if (!Array.isArray(teams) || !teams.length) throw new Error('Team catalogue is unavailable');
  const rows = collection(teams, 'teams').map(item => {
    const team = item.team;
    if (!object(team) || typeof team.id !== 'string' || !/^\d+$/u.test(team.id)) throw new Error('Invalid team identity');
    const logo = Array.isArray(team.logos) ? team.logos.find(item => Array.isArray(item.rel) && item.rel.includes('default') && safeTeamLogo(item.href))?.href : null;
    return {team_id: team.id, team: requiredText(team.displayName, 'team name'), abbreviation: text(team.abbreviation), color: color(team.color), logo: logo ?? null};
  });
  return unique(rows, 'team_id', 'team IDs');
}

export function parseNews(payload) {
  if (!object(payload) || payload.code !== undefined) throw new Error('Invalid ESPN news');
  const rows = collection(payload.articles, 'news articles').flatMap(article => {
    const url = safeEspnLink(article.links?.web?.href), headline = text(article.headline);
    if (!url || !headline) return [];
    const id = (typeof article.id === 'number' && Number.isFinite(article.id)) ? String(article.id) : text(article.id);
    return [{id: id ?? url, headline, published: timestamp(article.published), url}];
  });
  // Repeated syndicated links should not duplicate a headline in the visitor list.
  return rows.filter((row, i) => rows.findIndex(other => other.url === row.url) === i);
}

export function parseStandings(payload, seasonStart) {
  if (!Number.isInteger(seasonStart) || !object(payload) || payload.season?.year !== seasonStart + 1) throw new Error('Standings season does not match requested season');
  const rows = collection(payload.children, 'standings conferences').flatMap(conference =>
    collection(conference.standings?.entries, 'standings entries').map(entry => {
      const stats = collection(entry.stats, 'standings stats');
      const statCount = name => {
        const matches = stats.filter(stat => stat.name === name);
        if (matches.length !== 1 || !count(matches[0].value)) throw new Error(`Invalid standings ${name}`);
        return matches[0].value;
      };
      const wins = statCount('wins'), losses = statCount('losses');
      return {team_id:identifier(entry.team?.id, 'standings team ID'), team:requiredText(entry.team?.displayName, 'standings team'), wins, losses, games_played:wins + losses};
    }));
  unique(rows, 'team_id', 'standings teams');
  if (rows.length !== 30 || rows.some(row => !/^(?:[1-9]|[12]\d|30)$/u.test(row.team_id))) throw new Error('Incomplete standings team coverage');
  return rows.sort((a, b) => Number(a.team_id) - Number(b.team_id));
}

export function parseAvailability(payload) {
  if (!object(payload) || !Object.keys(payload).length) throw new Error('Sleeper catalogue is malformed');
  const rows = [];
  let individuals = 0;
  for (const [id, player] of Object.entries(payload)) {
    if (Object.hasOwn(SLEEPER_TEAM_IDS, id)) {
      if (!object(player) || player.position !== 'DEF' || player.sport !== 'nba') throw new Error('Invalid Sleeper fantasy team');
      continue;
    }
    if (!/^\d+$/u.test(id) || !object(player) || player.player_id !== id || player.sport !== 'nba') throw new Error('Invalid Sleeper player identity');
    individuals++;
    const reported = text(player.injury_status);
    if (!reported) continue;
    const team = text(player.team);
    const detail = [...new Set([text(player.injury_body_part), text(player.injury_notes)].filter(Boolean))].join(' · ') || null;
    const statusKey = reported.toLowerCase();
    const statuses = {out:'out', ir:'out', doubtful:'uncertain', questionable:'uncertain', dtd:'uncertain', probable:'uncertain', available:'available'};
    const normalized = Object.hasOwn(statuses, statusKey) ? statuses[statusKey] : 'unknown';
    const conflict = ['out','ir'].includes(statusKey) && /\b(available|will play|probable|questionable)\b/iu.test(detail ?? '') && !/unavailable|not available|will not play|won't play/iu.test(detail ?? '');
    const newsAt = typeof player.news_updated === 'number' && Number.isFinite(player.news_updated) && player.news_updated > 0 && player.news_updated <= 8640000000000000 ? new Date(player.news_updated).toISOString().replace('.000Z', 'Z') : null;
    const fallbackName = [text(player.first_name), text(player.last_name)].filter(Boolean).join(' ');
    rows.push({provider:'Sleeper', provider_player_id:id, athlete_id:`sleeper:${id}`, espn_id:text(player.espn_id), athlete:text(player.full_name) ?? (fallbackName || `Unnamed player ${id}`),
      team_id:Object.hasOwn(SLEEPER_TEAM_IDS, team) ? SLEEPER_TEAM_IDS[team] : null, team:team ?? 'Unknown team', position:text(player.position),
      reported_status:reported, status:conflict ? 'Unknown (source status and note differ)' : reported,
      normalized_status:conflict ? 'unknown' : normalized, reported_at:null, news_updated_at:newsAt, detail,
      reported_status_available:true, identity_conflict:false, comment_conflict:conflict, conflict, player_news_url:null});
  }
  if (!individuals) throw new Error('Sleeper returned no individual players');
  return rows;
}

async function requestJson(url, fetcher, timeoutMs = 15000) {
  const signal=AbortSignal.timeout(timeoutMs);
  for(let attempt=0;attempt<2;attempt++) {
    let response;
    try {response=await fetcher(url,{signal,headers:{Accept:'application/json'}});}
    catch(error) {
      if(attempt||signal.aborted||!(error instanceof TypeError)) throw error;
    }
    if(response?.ok) return response.json();
    if(response&&(attempt||![502,503,504].includes(response.status)))
      throw new Error(`Source request failed (${response.status})`);
    if(response?.body) await response.body.cancel();
    if(!attempt) await new Promise(resolve=>setTimeout(resolve,250));
  }
}
export async function fetchSchedule(date, {fetcher = fetch} = {}) {
  if (!validDate(date)) throw new Error('Supply one valid schedule date');
  return parseSchedule(await requestJson(`${ESPN}scoreboard?region=us&lang=en&dates=${date.replaceAll('-', '')}&limit=1000`, fetcher)).filter(row => row.game_date === date);
}
export async function fetchResults(month, {fetcher = fetch, includeOutsideModel = false} = {}) {
  if (typeof month !== 'string' || !/^\d{6}$/u.test(month) || !validDate(`${month.slice(0, 4)}-${month.slice(4)}-01`)) throw new Error('Supply one valid results month');
  const payload = await requestJson(`${ESPN}scoreboard?dates=${month}&limit=1000`, fetcher);
  if (Array.isArray(payload?.events) && payload.events.length >= 1000) throw new Error('Results may be truncated');
  const finals = parseSchedule(payload).filter(row => row.completed && row.status === 'STATUS_FINAL');
  const rows = finals.filter(row => row.season_type === 2 && !row.cup_final);
  if (rows.some(row => row.home_score <= 0 || row.away_score <= 0)) throw new Error('Completed results have invalid scores');
  return includeOutsideModel ? finals.filter(row => row.home_score > 0 && row.away_score > 0) : rows;
}
export async function fetchTeams({fetcher = fetch} = {}) {
  return parseTeams(await requestJson(`${ESPN}teams?limit=100`, fetcher));
}
export async function fetchNews({fetcher = fetch} = {}) {
  return parseNews(await requestJson(`${ESPN}news`, fetcher));
}
export async function fetchAvailability({fetcher = fetch} = {}) {
  return parseAvailability(await requestJson('https://api.sleeper.app/v1/players/nba', fetcher, 30000));
}
export async function fetchStandings(seasonStart, {fetcher = fetch} = {}) {
  if (!Number.isInteger(seasonStart)) throw new Error('Supply one integer season start year');
  return parseStandings(await requestJson(`https://site.api.espn.com/apis/v2/sports/basketball/nba/standings?season=${seasonStart + 1}`, fetcher), seasonStart);
}
