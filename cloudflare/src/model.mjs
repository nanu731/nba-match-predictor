// Fixed-model inference. Parameters are exported from the verified R artifacts;
// no model fitting or model selection takes place in the Worker.
const FEATURES = ['home', 'rating_diff', 'margin_diff', 'rest_diff', 'b2b_diff'];
const SIGNALS = ['home court', 'past results', 'recent scoring margins', 'rest between games', 'back-to-back schedule'];
const mean = values => values.length ? values.reduce((a, b) => a + b, 0) / values.length : null;
const tail = values => values.slice(-10);
const sigmoid = value => value >= 0 ? 1 / (1 + Math.exp(-value)) : Math.exp(value) / (1 + Math.exp(value));

function dayNumber(date) {
  if (typeof date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(date)) throw new Error('A valid game date is required.');
  const milliseconds = Date.parse(`${date}T00:00:00Z`);
  if (!Number.isFinite(milliseconds) || new Date(milliseconds).toISOString().slice(0, 10) !== date)
    throw new Error('A valid game date is required.');
  return milliseconds / 86400000;
}

const seasonFor = date => Number(date.slice(0, 4)) - (Number(date.slice(5, 7)) < 7 ? 1 : 0);
const validDate = value => { try { dayNumber(value); return true; } catch { return false; } };
const blankTeam = () => ({rating: 1500, last_day: null, played: 0, current_n: 0, margins: [], points_for: [], points_against: []});

export function initialState(teamIds) {
  if (!Array.isArray(teamIds) || !teamIds.length || teamIds.some(id => typeof id !== 'string' || !id) || new Set(teamIds).size !== teamIds.length)
    throw new Error('Unique team IDs are required.');
  return {season: null, last_date: null, teams: Object.fromEntries(teamIds.map(id => [id, blankTeam()]))};
}

function forSeason(state, date) {
  const copy = structuredClone(state);
  const season = seasonFor(date);
  if (copy.season !== null && copy.season !== season) {
    for (const team of Object.values(copy.teams)) {
      team.rating = 1500 + .5 * (team.rating - 1500);
      team.margins = []; team.points_for = []; team.points_against = []; team.current_n = 0;
    }
  }
  copy.season = season;
  return copy;
}

// Call once with the entire completed date, never once per game. All Elo updates
// use ratings from before that date, matching R's date-batched replay.
export function advanceDate(state, games) {
  if (!Array.isArray(games) || !games.length) throw new Error('A complete date of results is required.');
  const date = games[0].game_date;
  const day = dayNumber(date);
  if (state.last_date !== null && date <= state.last_date) throw new Error('Results must advance by a complete, strictly later date.');
  if (new Set(games.map(game => game.game_id)).size !== games.length) throw new Error('Duplicate result IDs.');
  for (const game of games) {
    if (game.game_date !== date || typeof game.game_id !== 'string' || !game.game_id ||
        !Object.hasOwn(state.teams, game.home_id) || !Object.hasOwn(state.teams, game.away_id) || game.home_id === game.away_id ||
        game.completed !== true || game.season_type !== 2 || typeof game.neutral_site !== 'boolean' || game.cup_final === true ||
        !Number.isFinite(game.home_score) || !Number.isFinite(game.away_score) ||
        game.home_score < 0 || game.away_score < 0 || game.home_score === game.away_score)
      throw new Error('Invalid completed regular-season result.');
  }
  const next = forSeason(state, date);
  const changes = Object.fromEntries(Object.keys(next.teams).map(id => [id, 0]));
  for (const game of games) {
    const home = next.teams[game.home_id], away = next.teams[game.away_id];
    const expected = sigmoid(Math.log(10) * (home.rating - away.rating + 65 * Number(!game.neutral_site)) / 400);
    const delta = 20 * (Number(game.home_score > game.away_score) - expected);
    changes[game.home_id] += delta; changes[game.away_id] -= delta;
    const margin = game.home_score - game.away_score;
    home.margins = tail([...home.margins, margin]); away.margins = tail([...away.margins, -margin]);
    home.points_for = tail([...home.points_for, game.home_score]); away.points_for = tail([...away.points_for, game.away_score]);
    home.points_against = tail([...home.points_against, game.away_score]); away.points_against = tail([...away.points_against, game.home_score]);
    home.last_day = away.last_day = day;
    home.played++; away.played++; home.current_n++; away.current_n++;
  }
  for (const [id, team] of Object.entries(next.teams)) team.rating += changes[id];
  next.last_date = date;
  return next;
}

function matchupFeatures(state, homeId, awayId, date, neutralSite) {
  const day = dayNumber(date);
  if (state.last_date !== null && date <= state.last_date) throw new Error('History must exclude games on or after the requested date.');
  if (typeof homeId !== 'string' || typeof awayId !== 'string' || homeId === awayId ||
      !Object.hasOwn(state.teams, homeId) || !Object.hasOwn(state.teams, awayId)) throw new Error('Choose two different teams with earlier history.');
  if (typeof neutralSite !== 'boolean') throw new Error('A confirmed venue is required.');
  const next = forSeason(state, date);
  const home = next.teams[homeId], away = next.teams[awayId];
  const rest = team => team.last_day === null ? 7 : Math.min(7, day - team.last_day);
  const homeRest = rest(home), awayRest = rest(away);
  const forHome = mean(home.points_for), againstHome = mean(home.points_against);
  const forAway = mean(away.points_for), againstAway = mean(away.points_against);
  const scoringKnown = home.current_n > 0 && away.current_n > 0;
  return {
    home: Number(!neutralSite), rating_diff: (home.rating - away.rating) / 400,
    margin_diff: ((mean(home.margins) ?? 0) - (mean(away.margins) ?? 0)) / 15,
    rest_diff: (homeRest - awayRest) / 7, b2b_diff: Number(homeRest === 1) - Number(awayRest === 1),
    home_games_prior: home.played, away_games_prior: away.played,
    home_current_n: home.current_n, away_current_n: away.current_n,
    home_recent_for: scoringKnown ? forHome : null, home_recent_against: scoringKnown ? againstHome : null,
    away_recent_for: scoringKnown ? forAway : null, away_recent_against: scoringKnown ? againstAway : null,
    scoring_environment: scoringKnown ? (forHome + againstHome + forAway + againstAway) / 2 : null
  };
}

const unavailable = reason => ({available: false, reason});

export function predictMatchup(bundle, state, homeId, awayId, gameDate, neutralSite = false) {
  let features;
  try { features = matchupFeatures(state, homeId, awayId, gameDate, neutralSite); }
  catch (error) { return {...unavailable(error.message), score: unavailable(error.message)}; }
  const result = {available: false, probability: null, reason: null, features, drivers: [], score: unavailable('Score unavailable.')};
  const x = FEATURES.map(name => features[name]);
  const win = bundle?.win;
  if (bundle?.schemaVersion !== 1 || !win || win.method !== 'logistic' || !validDate(win.cutoff) || !Array.isArray(win.scale) || win.scale.length !== 5 ||
      !Array.isArray(win.coefficients) || win.coefficients.length !== 5 ||
      win.scale.some(value => !Number.isFinite(value) || value <= 0) || win.coefficients.some(value => !Number.isFinite(value)))
    result.reason = 'A verified win model is unavailable.';
  else if (gameDate <= win.cutoff) result.reason = 'Choose a date after the win model training cutoff.';
  else if (Math.min(features.home_games_prior, features.away_games_prior) < 5)
    result.reason = 'Each team needs at least five earlier completed games.';
  else {
    const contributions = x.map((value, i) => value / win.scale[i] * win.coefficients[i]);
    const eta = contributions.reduce((a, b) => a + b, 0);
    const probability = Math.min(1 - 1e-6, Math.max(1e-6, (sigmoid(eta) + 1 - sigmoid(-eta)) / 2));
    if (!Number.isFinite(probability)) result.reason = 'Win chance unavailable.';
    else {
      result.available = true; result.probability = probability;
      result.model_id = win.model_id;
      result.drivers = contributions.map((contribution, i) => ({signal: SIGNALS[i], contribution}));
    }
  }
  const score = bundle?.score;
  if (bundle?.schemaVersion !== 1 || !score || score.method !== 'ols' || !validDate(score.cutoff) || !Number.isFinite(score.environment_mean) ||
      !Number.isFinite(score.environment_scale) || score.environment_scale <= 0 ||
      !Array.isArray(score.difference_scale) || score.difference_scale.length !== 5 ||
      score.difference_scale.some(value => !Number.isFinite(value) || value <= 0) ||
      !Array.isArray(score.total_coefficients) || score.total_coefficients.length !== 2 ||
      !Array.isArray(score.margin_coefficients) || score.margin_coefficients.length !== 5 ||
      [...score.total_coefficients, ...score.margin_coefficients].some(value => !Number.isFinite(value)))
    result.score = unavailable('A verified score model is unavailable.');
  else if (gameDate <= score.cutoff) result.score = unavailable('Choose a date after the score model training cutoff.');
  else if (Math.min(features.home_current_n, features.away_current_n) < 5 || !Number.isFinite(features.scoring_environment))
    result.score = unavailable('Each team needs at least five completed games earlier in the current season.');
  else {
    const environment = (features.scoring_environment - score.environment_mean) / score.environment_scale;
    const total = score.total_coefficients[0] + environment * score.total_coefficients[1];
    const margin = x.reduce((sum, value, i) => sum + value / score.difference_scale[i] * score.margin_coefficients[i], 0);
    const home = (total + margin) / 2, away = (total - margin) / 2;
    result.score = !Number.isFinite(home) || !Number.isFinite(away) || home < 0 || away < 0 ?
      unavailable('The score model produced invalid expected points.') :
      {available: true, home_points: home, away_points: away, total: home + away, margin: home - away,
        model_id: score.model_id, reason: null, inputs: features};
  }
  return result;
}
