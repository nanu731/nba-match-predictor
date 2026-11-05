-- This hosted collection starts independently; local study records are never rewritten.
CREATE TABLE IF NOT EXISTS cache (
  key TEXT PRIMARY KEY, payload TEXT, retrieved_at TEXT, attempted_at TEXT, error TEXT
);
CREATE TABLE IF NOT EXISTS results (
  game_id TEXT PRIMARY KEY, game_date TEXT NOT NULL, season INTEGER NOT NULL,
  payload TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS results_date ON results(game_date,game_id);
CREATE INDEX IF NOT EXISTS results_season ON results(season);
CREATE TABLE IF NOT EXISTS refresh_locks (key TEXT PRIMARY KEY, expires_at INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS deployments (
  model_id TEXT PRIMARY KEY, launched_at TEXT NOT NULL, artifacts TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS observed_games (
  model_id TEXT NOT NULL, game_id TEXT NOT NULL, observed_at TEXT NOT NULL,
  tipoff_utc TEXT NOT NULL, home_id TEXT NOT NULL, away_id TEXT NOT NULL,
  last_seen_at TEXT NOT NULL, status TEXT NOT NULL, result TEXT,
  PRIMARY KEY(model_id,game_id)
);
CREATE TABLE IF NOT EXISTS forecast_observations (
  model_id TEXT NOT NULL, game_id TEXT NOT NULL, target TEXT NOT NULL,
  horizon TEXT NOT NULL, observed_at TEXT NOT NULL, reason TEXT, source TEXT NOT NULL,
  PRIMARY KEY(model_id,game_id,target,horizon)
);
CREATE TABLE IF NOT EXISTS forecasts (
  model_id TEXT NOT NULL, game_id TEXT NOT NULL, target TEXT NOT NULL,
  horizon TEXT NOT NULL, issued_at TEXT NOT NULL, tipoff_utc TEXT NOT NULL,
  home_id TEXT NOT NULL, away_id TEXT NOT NULL, forecast TEXT NOT NULL, source TEXT NOT NULL,
  PRIMARY KEY(model_id,game_id,target,horizon)
);
