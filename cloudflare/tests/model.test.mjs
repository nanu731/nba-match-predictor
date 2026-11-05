import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import test from 'node:test';
import {initialState, advanceDate, predictMatchup} from '../src/model.mjs';

const bundle = JSON.parse(await readFile(new URL('../model.json', import.meta.url)));
const fixtures = JSON.parse(await readFile(new URL('./model-fixtures.json', import.meta.url)));
const close = (actual, expected, context) => {
  if (expected === null) assert.equal(actual, null, context);
  else assert.ok(Number.isFinite(actual) && Math.abs(actual - expected) < 1e-9, `${context}: ${actual} != ${expected}`);
};

for (const fixture of fixtures.cases) {
  test(`R parity: ${fixture.name}`, () => {
    const {request, expected} = fixture;
    const saved = structuredClone(fixture.state);
    const actual = predictMatchup(bundle, fixture.state, request.home, request.away, request.date, request.neutral);
    assert.equal(actual.available, expected.available, 'win eligibility');
    if (expected.available) close(actual.probability, expected.probability, 'probability');
    assert.equal(actual.score.available, expected.score.available, 'score eligibility');
    if (expected.score.available) for (const key of ['home_points', 'away_points', 'total', 'margin']) close(actual.score[key], expected.score[key], key);
    for (const [key, value] of Object.entries(expected.features)) close(actual.features[key], value, key);
    assert.deepEqual(fixture.state, saved, 'inference must not mutate cached history');
    if (actual.available) {
      const eta = actual.drivers.reduce((sum, row) => sum + row.contribution, 0);
      close(actual.probability, Math.min(1 - 1e-6, Math.max(1e-6, 1 / (1 + Math.exp(-eta)))), 'fitted explanation');
    }
  });
}

for (const replay of fixtures.replays) {
  test(`R state replay: ${replay.name}`, () => {
    let state = initialState(Object.keys(bundle.initialState.teams));
    const dates = [...new Set(replay.games.map(game => game.game_date))].sort();
    for (const date of dates) state = advanceDate(state, replay.games.filter(game => game.game_date === date));
    assert.equal(state.season, replay.expected_state.season);
    assert.equal(state.last_date, replay.expected_state.last_date);
    for (const [id, expected] of Object.entries(replay.expected_state.teams)) {
      const team = state.teams[id];
      for (const key of ['rating', 'played', 'current_n', 'last_day']) close(team[key], expected[key], `${id} ${key}`);
      for (const key of ['margins', 'points_for', 'points_against']) assert.deepEqual(team[key], expected[key], `${id} ${key}`);
    }
  });
}

test('withhold corrupt parameters and invalid/negative score output without substitution', () => {
  const {state, request} = fixtures.cases.find(fixture => fixture.name === 'frozen-history-home');
  const predict = model => predictMatchup(model, state, request.home, request.away, request.date, false);
  const noScore = structuredClone(bundle); noScore.score.total_coefficients = [-1000, 0];
  assert.equal(predict(noScore).available, true);
  assert.equal(predict(noScore).score.available, false);
  const noWin = structuredClone(bundle); noWin.win.scale[0] = 0;
  assert.equal(predict(noWin).available, false);
  assert.equal(predict(noWin).score.available, true);
  const nonfinite = structuredClone(bundle); nonfinite.score.total_coefficients[0] = Infinity;
  assert.equal(predict(nonfinite).score.available, false);
  const badCutoff = structuredClone(bundle); badCutoff.win.cutoff = badCutoff.score.cutoff = '2026-02-30';
  assert.equal(predict(badCutoff).available, false); assert.equal(predict(badCutoff).score.available, false);
});

test('complete-date advancement rejects replay, duplicate IDs and unsupported outcomes', () => {
  const game = fixtures.replays[0].games[0];
  const state = initialState(Object.keys(bundle.initialState.teams));
  const advanced = advanceDate(state, [game]);
  assert.equal(state.last_date, null, 'advancement returns a new state');
  assert.throws(() => advanceDate(advanced, [game]), /strictly later/);
  assert.throws(() => advanceDate(state, [game, game]), /Duplicate/);
  for (const change of [{completed: false}, {neutral_site: null}, {cup_final: true}, {season_type: 3}, {home_score: game.away_score}])
    assert.throws(() => advanceDate(state, [{...game, ...change}]), /Invalid completed/);
  assert.equal(predictMatchup(bundle, advanced, game.home_id, game.away_id, game.game_date).available, false, 'same-date history must never leak');
});

test('invalid identity, calendar date, and venue withhold both targets', () => {
  const state = bundle.initialState;
  for (const [home, away, date, neutral] of [['1', '1', '2026-10-15', false], ['1', '2', '2026-02-30', false], ['1', '2', '2026-10-15', null]]) {
    const result = predictMatchup(bundle, state, home, away, date, neutral);
    assert.equal(result.available, false); assert.equal(result.score.available, false);
  }
});
