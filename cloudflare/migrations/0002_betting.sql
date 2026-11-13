-- Separate prospective paper experiment; original forecasts remain unchanged.
CREATE TABLE IF NOT EXISTS betting_decisions (
  game_id TEXT PRIMARY KEY, game_date TEXT NOT NULL, tipoff TEXT NOT NULL,
  captured_at TEXT NOT NULL, trial_id TEXT, payload TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS betting_decisions_date ON betting_decisions(game_date);
CREATE INDEX IF NOT EXISTS betting_decisions_trial ON betting_decisions(trial_id);
CREATE TABLE IF NOT EXISTS betting_settlements (
  game_id TEXT PRIMARY KEY REFERENCES betting_decisions(game_id),
  settled_at TEXT NOT NULL, status TEXT NOT NULL, payload TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS betting_models (
  id TEXT PRIMARY KEY, created_at TEXT NOT NULL, payload TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS betting_trials (
  id TEXT PRIMARY KEY, start_at TEXT NOT NULL, end_at TEXT NOT NULL,
  review_at TEXT NOT NULL, payload TEXT NOT NULL, evaluation TEXT
);
