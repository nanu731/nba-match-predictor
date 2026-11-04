# One local database keeps successful feed snapshots and prospective forecasts.
store_connect <- function(path = "data/predictor.sqlite") {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  connection <- DBI::dbConnect(RSQLite::SQLite(), path)
  DBI::dbExecute(connection, "PRAGMA busy_timeout = 5000")
  DBI::dbExecute(connection, "CREATE TABLE IF NOT EXISTS feeds (
    key TEXT PRIMARY KEY, payload TEXT, retrieved_at TEXT,
    attempted_at TEXT NOT NULL, last_error TEXT)")
  DBI::dbExecute(connection, "CREATE TABLE IF NOT EXISTS predictions (
    game_id TEXT NOT NULL, issued_at TEXT NOT NULL, tipoff_utc TEXT NOT NULL,
    model_id TEXT NOT NULL, home_id TEXT NOT NULL, away_id TEXT NOT NULL,
    probability REAL NOT NULL CHECK(probability >= 0 AND probability <= 1),
    inputs TEXT NOT NULL, PRIMARY KEY(game_id, model_id, issued_at))")
  connection
}

utc_now <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

cached_feed <- function(key, fetch, force = FALSE, ttl = 900,
                        path = "data/predictor.sqlite", validate = NULL) {
  connection <- store_connect(path)
  on.exit(DBI::dbDisconnect(connection))
  previous <- DBI::dbGetQuery(connection, "SELECT * FROM feeds WHERE key = ?", params = list(key))
  age <- if (nrow(previous) && !is.na(previous$retrieved_at))
    as.numeric(difftime(Sys.time(), as.POSIXct(previous$retrieved_at,
      format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), units = "secs")) else Inf
  decode <- function(row, stale, error = NULL) list(
    data = if (nrow(row) && !is.na(row$payload)) {
      value <- jsonlite::fromJSON(row$payload)
      if (is.data.frame(value)) value else data.frame()
    } else NULL,
    retrieved_at = if (nrow(row)) row$retrieved_at else NA_character_,
    stale = stale, error = error)
  if (!force && is.finite(age) && age >= 0 && age < ttl)
    return(decode(previous, !is.na(previous$last_error),
      if (!is.na(previous$last_error)) previous$last_error else NULL))
  tryCatch({
    value <- fetch()
    if (!is.data.frame(value)) stop("Feed returned an invalid table")
    if (!is.null(validate)) validate(value, decode(previous, FALSE)$data)
    payload <- jsonlite::toJSON(value, dataframe = "rows", na = "null", digits = NA)
    now <- utc_now()
    DBI::dbWithTransaction(connection, DBI::dbExecute(connection,
      "INSERT INTO feeds(key,payload,retrieved_at,attempted_at,last_error) VALUES(?,?,?,?,NULL)
       ON CONFLICT(key) DO UPDATE SET payload=excluded.payload,
       retrieved_at=excluded.retrieved_at, attempted_at=excluded.attempted_at,last_error=NULL",
      params = list(key, as.character(payload), now, now)))
    list(data = value, retrieved_at = now, stale = FALSE, error = NULL)
  }, error = function(error) {
    message <- conditionMessage(error)
    DBI::dbExecute(connection,
      "INSERT INTO feeds(key,attempted_at,last_error) VALUES(?,?,?)
       ON CONFLICT(key) DO UPDATE SET attempted_at=excluded.attempted_at,last_error=excluded.last_error",
      params = list(key, utc_now(), message))
    decode(previous, TRUE, message)
  })
}

load_schedule <- function(date, force = FALSE) {
  date <- as.Date(date)
  if (length(date) != 1L || is.na(date)) stop("Choose one valid game date")
  cached_feed(paste0("schedule:", date), function() schedule_for_date(date), force)
}

load_news <- function(force = FALSE) cached_feed("news", nba_news, force)

load_availability <- function(force = FALSE) {
  result <- cached_feed("availability", nba_injuries, force)
  if (is.data.frame(result$data) && nrow(result$data)) {
    result$data$conflict <- grepl("^out$", result$data$status, ignore.case = TRUE) &
      grepl("probable|questionable|available|will play", result$data$detail, ignore.case = TRUE)
    result$data$conflict[is.na(result$data$conflict)] <- FALSE
  }
  result
}

validate_result_snapshot <- function(value, previous = NULL) {
  if (!is.data.frame(value) || !"game_id" %in% names(value) ||
      anyNA(value$game_id) || anyDuplicated(value$game_id)) stop("Invalid results snapshot")
  if (is.data.frame(previous) && nrow(previous) &&
      length(setdiff(previous$game_id, value$game_id)))
    stop("Completed games disappeared from the results feed; previous snapshot retained")
  invisible(TRUE)
}

validate_result_coverage <- function(games, records, season) {
  required <- c("team_id", "wins", "losses", "games_played")
  if (!is.data.frame(records) || nrow(records) != 30L ||
      !all(required %in% names(records)) || anyNA(records[required]) ||
      !setequal(as.character(records$team_id), as.character(1:30)) ||
      any(records$games_played != records$wins + records$losses))
    stop("Current-season standings coverage is unverified; forecasts withheld")
  games <- games[games$season == season & games$completed, , drop = FALSE]
  ids <- as.character(records$team_id)
  if (any(!c(as.character(games$home_id), as.character(games$away_id)) %in% ids))
    stop("Current results contain unknown teams; forecasts withheld")
  home_won <- games$home_score > games$away_score
  winners <- c(as.character(games$home_id[home_won]), as.character(games$away_id[!home_won]))
  losers <- c(as.character(games$away_id[home_won]), as.character(games$home_id[!home_won]))
  wins <- as.integer(table(factor(winners, levels = ids)))
  losses <- as.integer(table(factor(losers, levels = ids)))
  if (any(wins != records$wins | losses != records$losses))
    stop("Current results do not reconcile with standings; games may be missing or feeds may be out of sync. Refresh feeds to retry.")
  invisible(TRUE)
}

# Current results update pregame features without refitting or selecting a model.
live_history <- function(force = FALSE) {
  historical <- historical_games()
  today <- as.Date(format(Sys.time(), "%Y-%m-%d", tz = "America/New_York"))
  year <- as.integer(format(today, "%Y")) - as.integer(as.integer(format(today, "%m")) < 10)
  first_year <- if (nrow(historical)) min(max(historical$season) + 1L, year) else year
  months <- format(seq(as.Date(paste0(first_year, "-10-01")),
    as.Date(format(today, "%Y-%m-01")), by = "month"), "%Y%m")
  failures <- character()
  for (month in months) {
    current_month <- month == format(today, "%Y%m")
    current <- cached_feed(paste0("results:", month), function() {
      games <- normalize_schedule(fetch_espn("scoreboard", list(dates = month, limit = 1000)))
      if (nrow(games) >= 1000) stop("Results may be truncated; forecasts withheld")
      games <- games[games$completed & games$status == "STATUS_FINAL" &
        games$season_type == 2L & !games$cup_final, , drop = FALSE]
      if (anyNA(games[c("home_score", "away_score")]) ||
          any(games$home_score <= 0 | games$away_score <= 0 | games$home_score == games$away_score))
        stop("Completed results have invalid scores; forecasts withheld")
      games
    }, force = force, ttl = if (current_month || month == tail(months, 2)[1]) 900 else 86400,
      validate = validate_result_snapshot)
    if (!is.null(current$error)) failures <- c(failures, paste(month, current$error))
    if (!is.data.frame(current$data) || !nrow(current$data)) next
    common <- intersect(names(historical), names(current$data))
    historical <- rbind(historical[, common, drop = FALSE], current$data[, common, drop = FALSE])
    historical <- historical[!duplicated(historical$game_id, fromLast = TRUE), , drop = FALSE]
    historical <- historical[order(historical$game_date, historical$game_id), , drop = FALSE]
  }
  for (record_year in seq.int(first_year, year)) {
    records <- cached_feed(paste0("records:", record_year), function() nba_record_counts(record_year),
      force, ttl = if (record_year == year) 900 else 86400)
    if (!is.null(records$error)) failures <- c(failures, records$error)
    coverage_error <- tryCatch({ validate_result_coverage(historical, records$data, record_year); NULL },
      error = function(error) conditionMessage(error))
    if (!is.null(coverage_error)) failures <- c(failures, coverage_error)
  }
  attr(historical, "recent_feed_error") <- if (length(failures)) paste(failures, collapse = "; ") else NULL
  attr(historical, "recent_retrieved_at") <- records$retrieved_at
  attr(historical, "latest_completed_date") <- if (nrow(historical)) max(as.character(historical$game_date)) else NA_character_
  attr(historical, "coverage_verified") <- !length(failures)
  historical
}

save_prediction <- function(game, probability, model_id, inputs = list(),
                            path = "data/predictor.sqlite") {
  required <- c("game_id", "tipoff_utc", "home_id", "away_id", "status", "completed")
  if (!is.data.frame(game) || nrow(game) != 1L || !all(required %in% names(game))) return(FALSE)
  tipoff <- as.POSIXct(game$tipoff_utc, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  if (is.na(tipoff) || tipoff <= Sys.time() || is.na(game$status) || game$status != "STATUS_SCHEDULED" ||
      !identical(as.logical(game$completed), FALSE) || anyNA(game[c("game_id", "home_id", "away_id")]) ||
      game$home_id == game$away_id ||
      length(probability) != 1L || !is.finite(probability) || probability < 0 || probability > 1 ||
      length(model_id) != 1L || is.na(model_id) || !nzchar(model_id)) return(FALSE)
  connection <- store_connect(path)
  on.exit(DBI::dbDisconnect(connection))
  DBI::dbExecute(connection,
    "INSERT OR IGNORE INTO predictions VALUES(?,?,?,?,?,?,?,?)",
    params = list(as.character(game$game_id), utc_now(), as.character(game$tipoff_utc), model_id,
      as.character(game$home_id), as.character(game$away_id), as.numeric(probability),
      as.character(jsonlite::toJSON(inputs, auto_unbox = TRUE, null = "null", digits = NA))))
  TRUE
}

prediction_log <- function(path = "data/predictor.sqlite", limit = 1000L) {
  connection <- store_connect(path)
  on.exit(DBI::dbDisconnect(connection))
  query <- "SELECT * FROM predictions ORDER BY issued_at DESC"
  if (is.null(limit)) {
    result <- DBI::dbGetQuery(connection, query)
  } else {
    if (length(limit) != 1L || !is.finite(limit) || limit < 1 || limit != floor(limit)) stop("Invalid ledger limit")
    result <- DBI::dbGetQuery(connection, paste(query, "LIMIT ?"), params = list(as.integer(limit)))
  }
  attr(result, "total_count") <- DBI::dbGetQuery(connection, "SELECT COUNT(*) AS n FROM predictions")$n
  result
}
