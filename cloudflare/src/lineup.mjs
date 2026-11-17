import {isFresh} from './store.mjs';
import {timestamp} from './feeds.mjs';
import injuryCandidate from '../../data/injury_win_shadow_candidate.json' with {type:'json'};

const hours = 3600000;
// 2,459 development games, 2023–25; points divided by estimated possessions.
const leaguePointsPer100 = 112.0871563081;
const sigmoid = z => 1 / (1 + Math.exp(-z));
const isId = id => typeof id === 'string' && /^\d+$/.test(id);
const darkoUnavailable = reason => ({available:false,reason,score:{available:false,reason}});

export function reportedMedicalOuts(game, feed, now) {
  const reports = new Map(), conflicts = new Set();
  const available = isFresh(feed, 24 * 3600, now) && Array.isArray(feed.data);
  if (available) {
    for (const row of feed.data) {
      if (![game.home_id, game.away_id].includes(row.team_id) || !isId(row.provider_player_id) ||
          typeof row.athlete !== 'string' || !row.athlete.trim() || row.athlete.startsWith('Unnamed player')) continue;
      const key = row.athlete.normalize('NFKC').toLowerCase().trim();
      if (reports.has(key)) conflicts.add(key);
      reports.set(key, row);
    }
  }
  const home = [], away = [];
  let validUntil = Date.parse(feed?.retrieved_at) + 24 * hours;
  for (const [id, row] of reports) {
    const newsAt = Date.parse(row.news_updated_at);
    // Sleeper supplies a news timestamp, so this remains a conditional estimate.
    if (conflicts.has(id) || row.conflict || row.identity_conflict || row.normalized_status !== 'out' ||
        !/^out$/i.test(row.reported_status ?? '') ||
        !Number.isFinite(newsAt) || newsAt > Date.parse(feed.retrieved_at) || now - newsAt > 24 * hours ||
        !row.detail || /\b(rest|personal|suspension|assignment|g[ -]league|not with team)\b/i.test(row.detail) ||
        !(/^(achilles|ankle|back|calf|elbow|finger|foot|groin|hamstring|hand|hip|knee|leg|pectoral|quadriceps|ribs?|shoulder|thumb|toe|wrist)(\s*·|$)/i.test(row.detail) ||
          /\b(injury|illness|surgery|sprain|strain|fracture|soreness|contusion|concussion|recovery)\b/i.test(row.detail))) continue;
    (row.team_id === game.home_id ? home : away).push(row);
    validUntil = Math.min(validUntil, newsAt + 24 * hours);
  }
  return {available,home,away,observed_at:available?feed.retrieved_at:null,valid_until:validUntil,
    ...(available?{}:{reason:'A verified Sleeper retrieval within 24 hours is unavailable.'})};
}

export function withReportedInjuries(baseline, game, feed, now) {
  if (!baseline.available) return baseline;
  const reports = reportedMedicalOuts(game,feed,now);
  const home = reports.home.length, away = reports.away.length;
  if (!home && !away) return baseline;
  const delta = injuryCandidate.log_odds_per_player * (away - home);
  const p = baseline.probability;
  return {...baseline, probability:sigmoid(Math.log(p / (1 - p)) + delta),
    drivers:[...baseline.drivers, {signal:'recent injury reports', contribution:delta}],
    injuries:{home,away,baseline_probability:p,observed_at:reports.observed_at,valid_until:reports.valid_until}};
}

export function validateDarkoGame(row) {
  if (!isId(row?.game_id) || !isId(row.home_id) || !isId(row.away_id) || row.home_id === row.away_id ||
      !Number.isFinite(row.possessions) || row.possessions < 70 || row.possessions > 135) return false;
  const all = ['home', 'away'].flatMap(side => row[side] ?? []);
  if (new Set(all.map(player => player?.player_id)).size !== all.length) return false;
  return ['home', 'away'].every(side => {
    const players = row[side];
    return Array.isArray(players) && players.length >= 5 && players.every(player =>
      isId(player?.player_id) && Number.isFinite(player.minutes) && player.minutes >= 0 && player.minutes <= 48 &&
      (player.minutes === 0 || [player.offense, player.defense].every(value => Number.isFinite(value) && Math.abs(value) <= 30))) &&
      Math.abs(players.reduce((sum, player) => sum + player.minutes, 0) - 240) < 1e-6;
  });
}

function timelyDarkoSnapshot(snapshot, now) {
  const ratings = Date.parse(timestamp(snapshot?.ratings_as_of)), rotation = Date.parse(timestamp(snapshot?.rotation_as_of));
  return snapshot?.source === 'DARKO' && Number.isFinite(ratings) && Number.isFinite(rotation) &&
    ratings <= now && now - ratings <= 7 * 24 * hours && rotation <= now && now - rotation <= 24 * hours;
}

export function darkoTeamRatings(game) {
  return Object.fromEntries(['home', 'away'].map(side => [side,
    Object.fromEntries(['offense', 'defense'].map(key => [key, game[side].reduce((sum, player) =>
      sum + (player.minutes > 0 ? player.minutes / 48 * player[key] : 0), 0)]))]));
}

export function validDarkoSnapshot(snapshot, now) {
  return timelyDarkoSnapshot(snapshot, now) && Array.isArray(snapshot.games) && snapshot.games.length <= 30 &&
    snapshot.games.every(validateDarkoGame) && new Set(snapshot.games.map(game => game.game_id)).size === snapshot.games.length;
}

export function darkoPrediction(bundle, game, feed, now) {
  const missing = 'Current DARKO player ratings or expected minutes are missing or out of date for one or both teams.';
  if (!isFresh(feed, 24 * 3600, now) || feed.data.date !== game.game_date ||
      !Array.isArray(feed.data.games)) return darkoUnavailable(missing);
  const rows = feed.data.games.filter(item => item?.game_id === game.game_id);
  const row = rows[0];
  if (rows.length !== 1 || row.home_id !== game.home_id || row.away_id !== game.away_id ||
      !Number.isFinite(row.possessions) || row.possessions < 70 || row.possessions > 135)
    return darkoUnavailable(missing);
  const source={...feed.data,...row.source};
  const observed=Date.parse(row.source?.observed_at??feed.retrieved_at);
  if(!Number.isFinite(observed)||observed>now||!timelyDarkoSnapshot(source,observed)||!timelyDarkoSnapshot(source,now))
    return darkoUnavailable(missing);
  const ratings = row.ratings ?? (validateDarkoGame(row) ? darkoTeamRatings(row) : null);
  if (!['home', 'away'].every(side => ['offense', 'defense'].every(key =>
    Number.isFinite(ratings?.[side]?.[key]) && Math.abs(ratings[side][key]) <= 150)))
    return darkoUnavailable(missing);
  const venue = game.neutral_site ? 0 : bundle.score.margin_coefficients[0] / bundle.score.difference_scale[0];
  const k = row.possessions / 100;
  const home = k * (leaguePointsPer100 + ratings.home.offense - ratings.away.defense) + venue / 2;
  const away = k * (leaguePointsPer100 + ratings.away.offense - ratings.home.defense) - venue / 2;
  if (![home, away].every(points => Number.isFinite(points) && points > 0))
    return darkoUnavailable('Projected rotations returned an invalid score.');
  const margin = home - away, slope = 0.12971116848;
  return {available:true, model_id:'darko_rotation_preview_v1', probability:sigmoid(margin * slope),
    minute_assumptions:source.minute_assumptions??[],
    input_source:{minute_policy:source.minute_policy??null,minute_assumptions:source.minute_assumptions??[],ratings_retrieved_at:source.ratings_acquired_at??new Date(observed).toISOString(),
      ratings_as_of:source.ratings_as_of,rotation_as_of:source.rotation_as_of,ratings_through:source.ratings_through??null},
    ratings_through:source.ratings_through ?? null,
    valid_until:Math.min(Date.parse(source.ratings_as_of) + 7 * 24 * hours, Date.parse(source.rotation_as_of) + 24 * hours),
    drivers:[{signal:'projected players and minutes',contribution:(margin - venue) * slope},
      {signal:'home court',contribution:venue * slope}],
    score:{available:true,home_points:home,away_points:away,margin,total:home+away,
      components:{unit:'points',home:[{label:'League scoring at projected pace',value:k*leaguePointsPer100},
        {label:'Home offense',value:k*ratings.home.offense},{label:'Away defense',value:-k*ratings.away.defense},
        {label:'Venue',value:venue/2}],away:[{label:'League scoring at projected pace',value:k*leaguePointsPer100},
        {label:'Away offense',value:k*ratings.away.offense},{label:'Home defense',value:-k*ratings.home.defense},
        {label:'Venue',value:-venue/2}],margin:[],total:[]},projected_possessions:row.possessions}};
}
