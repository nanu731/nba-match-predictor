-- Run against the predictor database. Positive margins favor the home team.
-- The archive can contain several tipoffs for a rescheduled game. Only the
-- tipoff and teams on the verified final can enter the comparison.
WITH finals AS (
  SELECT game_id, game_date, payload AS final FROM results
  WHERE game_date >= '2026-12-05' AND season = 2026
    AND payload->>'$.season_type' = 2 AND payload->>'$.cup_final' = 0
    AND payload->>'$.status' = 'STATUS_FINAL' AND payload->>'$.completed' = 1
    AND json_type(payload,'$.home_score') = 'integer' AND payload->>'$.home_score' > 0
    AND json_type(payload,'$.away_score') = 'integer' AND payload->>'$.away_score' > 0
    AND payload->>'$.home_score' <> payload->>'$.away_score'
), observations AS (
  SELECT f.*, c.payload AS snapshot
  FROM finals f LEFT JOIN cache c ON c.key =
    'spread:v1:' || f.game_date || ':' || f.game_id || ':' || (f.final->>'$.tipoff_utc')
    AND c.payload->>'$.home_id' = f.final->>'$.home_id'
    AND c.payload->>'$.away_id' = f.final->>'$.away_id'
    AND c.payload->>'$.tipoff' = f.final->>'$.tipoff_utc'
    AND julianday(c.payload->>'$.captured_at') BETWEEN julianday(f.final->>'$.tipoff_utc','-60 minutes')
      AND julianday(f.final->>'$.tipoff_utc','-55 minutes')
), inputs AS (
  SELECT game_id, game_date, final->>'$.tipoff_utc' AS tipoff, snapshot,
    (final->>'$.home_score') - (final->>'$.away_score') AS actual,
    -(snapshot->>'$.home_spread') AS market,
    CASE WHEN json_type(snapshot,'$.team_margin') IN ('integer','real') THEN snapshot->>'$.team_margin' END AS team,
    snapshot->>'$.darko_margin' AS darko,
    snapshot->>'$.bookmaker' AS book, snapshot->>'$.spread_prices.home' AS home_price,
    snapshot->>'$.spread_prices.away' AS away_price,
    json_type(snapshot,'$.draftkings_quote') IS NOT NULL AS draft_tracked,
    CASE WHEN snapshot->>'$.draftkings_quote.source_retrieved_at' = snapshot->>'$.schedule_retrieved_at'
      AND julianday(snapshot->>'$.schedule_retrieved_at') BETWEEN julianday(snapshot->>'$.captured_at','-10 minutes')
      AND julianday(snapshot->>'$.captured_at') AND json_type(snapshot,'$.draftkings_quote.home_spread') IN ('integer','real')
      THEN snapshot->>'$.draftkings_quote.home_spread' END AS dk_handicap,
    snapshot->>'$.draftkings_quote.home_moneyline' AS dk_home_ml, snapshot->>'$.draftkings_quote.away_moneyline' AS dk_away_ml,
    snapshot->>'$.draftkings_quote.spread_prices.home' AS dk_home_price, snapshot->>'$.draftkings_quote.spread_prices.away' AS dk_away_price
  FROM observations
), matched AS (
  SELECT * FROM inputs
  WHERE json_type(snapshot,'$.home_spread') IN ('integer','real')
    AND json_type(snapshot,'$.team_margin') IN ('integer','real')
    AND json_type(snapshot,'$.darko_margin') IN ('integer','real')
  ORDER BY game_date, game_id LIMIT 300
), methods(name) AS (
  VALUES ('Sportsbook'), ('Team'), ('DARKO'), ('Team + DARKO'), ('Market + models')
), estimates AS (
  SELECT m.name, g.*, CASE m.name
    WHEN 'Sportsbook' THEN market WHEN 'Team' THEN team WHEN 'DARKO' THEN darko
    WHEN 'Team + DARKO' THEN (team + darko)/2.0
    ELSE 0.5*market + 0.25*team + 0.25*darko END AS estimate
  FROM methods m LEFT JOIN matched g ON TRUE
), daily AS (
  SELECT name, game_date, count(*) AS games, sum(abs(estimate-actual)) AS loss
  FROM estimates WHERE game_id IS NOT NULL GROUP BY name, game_date
)
SELECT name, (SELECT count(*) FROM finals) AS regular_season_finals,
  (SELECT count(snapshot) FROM observations) AS captured_finals,
  (SELECT count(*) FROM observations WHERE snapshot IS NOT NULL AND snapshot->>'$.home_spread' IS NULL) AS missing_line,
  (SELECT count(*) FROM observations WHERE snapshot IS NOT NULL AND snapshot->>'$.team_margin' IS NULL) AS missing_team,
  (SELECT count(*) FROM observations WHERE snapshot IS NOT NULL AND snapshot->>'$.darko_margin' IS NULL) AS missing_darko,
  count(game_id) AS matched_finals,
  round(avg(abs(estimate-actual)),3) AS mean_absolute_error_points,
  round(avg(estimate-actual),3) AS home_margin_bias_points,
  count(CASE WHEN actual=market THEN 1 END) AS market_pushes,
  count(CASE WHEN estimate=market AND actual<>market THEN 1 END) AS no_side_on_decisive_lines,
  count(CASE WHEN (estimate-market)*(actual-market)>0 THEN 1 END) AS covers_correct,
  count(CASE WHEN (estimate-market)*(actual-market)<0 THEN 1 END) AS covers_wrong,
  CASE WHEN name='Sportsbook' THEN json_group_array(json_array(market,actual,home_price,away_price))
    FILTER (WHERE book='DraftKings' AND abs(market)-CAST(abs(market) AS INTEGER)=0.5) END AS draftkings_half_points,
  CASE WHEN name='Sportsbook' THEN json_group_array(json_array(actual,team,darko,draft_tracked,dk_handicap,dk_home_ml,dk_away_ml))
    FILTER (WHERE game_id IS NOT NULL) END AS draft_games,
  CASE WHEN name='Sportsbook' THEN (SELECT json_group_array(json_array(game_date,game_id,tipoff,actual,team,dk_handicap,
      dk_home_ml,dk_away_ml,dk_home_price,dk_away_price))
    FROM (SELECT * FROM inputs WHERE draft_tracked=1 ORDER BY julianday(tipoff), game_id)) END AS draft_tracking_games,
  (SELECT json_group_object(d.game_date,json_array(d.games,d.loss)) FROM daily d WHERE d.name=e.name) AS day_blocks
FROM estimates e GROUP BY name ORDER BY name;
