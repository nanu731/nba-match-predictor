-- One saved Spread Spotlight per day, before the all-game trial started.
WITH picks AS (
  SELECT key, payload AS pick FROM cache
  WHERE key GLOB 'daily-pick:v1:????-??-??:spread'
    AND key >= 'daily-pick:v1:2026-11-08:' AND key < 'daily-pick:v1:2026-12-05:'
), graded AS (
  SELECT pick->>'$.margin' AS darko, -(pick->>'$.quote.value') AS market,
    (r.payload->>'$.home_score') - (r.payload->>'$.away_score') AS actual,
    pick->>'$.quote.bookmaker' AS book
  FROM picks JOIN results r ON r.game_id = pick->>'$.game_id'
  WHERE key = 'daily-pick:v1:' || r.game_date || ':spread'
    AND pick->>'$.home_id' = r.payload->>'$.home_id' AND pick->>'$.away_id' = r.payload->>'$.away_id'
    AND pick->>'$.tipoff' = r.payload->>'$.tipoff_utc'
    AND julianday(pick->>'$.issued_at') < julianday(pick->>'$.tipoff')
    AND julianday(pick->>'$.quote.retrieved_at') <= julianday(pick->>'$.issued_at')
    AND (pick->>'$.quote.updated_at' IS NULL OR julianday(pick->>'$.quote.updated_at') <= julianday(pick->>'$.issued_at'))
    AND julianday(pick->>'$.issued_at') < julianday((pick->>'$.valid_until') / 1000.0, 'unixepoch')
    AND r.season = 2026 AND r.payload->>'$.season_type' = 2 AND r.payload->>'$.cup_final' = 0
    AND r.payload->>'$.status' = 'STATUS_FINAL' AND r.payload->>'$.completed' = 1
    AND json_type(r.payload,'$.home_score') = 'integer' AND r.payload->>'$.home_score' > 0
    AND json_type(r.payload,'$.away_score') = 'integer' AND r.payload->>'$.away_score' > 0
    AND actual <> 0 AND json_type(pick,'$.margin') IN ('integer','real')
    AND json_type(pick,'$.quote.value') IN ('integer','real') AND darko <> market
    AND pick->>'$.side' = CASE WHEN darko > market THEN 'home' ELSE 'away' END
    AND pick->>'$.line' = CASE WHEN darko > market THEN -market ELSE market END
)
SELECT (SELECT count(*) FROM picks) AS saved, count(*) AS graded,
  group_concat(DISTINCT book) AS books, round(avg(abs(actual-darko)),3) AS darko_mae,
  round(avg(abs(actual-market)),3) AS book_mae,
  round(avg(abs(actual-(darko+market)/2.0)),3) AS midpoint_mae,
  count(CASE WHEN (actual-market)*(darko-market)>0 THEN 1 END) AS covered,
  count(CASE WHEN (actual-market)*(darko-market)<0 THEN 1 END) AS missed,
  count(CASE WHEN actual=market THEN 1 END) AS pushes
FROM graded;
