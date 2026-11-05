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
  DBI::dbExecute(connection, "CREATE TABLE IF NOT EXISTS schedule_coverage (
    game_id TEXT NOT NULL, model_id TEXT NOT NULL, tipoff_utc TEXT NOT NULL,
    home_id TEXT NOT NULL, away_id TEXT NOT NULL, first_seen_at TEXT NOT NULL,
    last_seen_at TEXT NOT NULL, had_forecast INTEGER NOT NULL, reason TEXT NOT NULL,
    PRIMARY KEY(game_id,model_id))")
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

load_team_identity <- function(force = FALSE)
  cached_feed("team_identity", nba_team_identity, force, ttl = 24 * 60 * 60)

load_espn_availability <- function(force = FALSE) {
  result <- cached_feed("availability", nba_injuries, force)
  if (is.data.frame(result$data)) {
    legacy <- !"reported_status" %in% names(result$data)
    if (legacy) {
      result$data$reported_status <- rep(NA_character_, nrow(result$data))
      result$data$status <- rep("Unknown (original provider status unavailable)", nrow(result$data))
    }
    result$data$reported_status_available <- !is.na(result$data$reported_status) &
      nzchar(trimws(result$data$reported_status))
    result$data$status_note <- ifelse(result$data$reported_status_available, "",
      "Original provider status unavailable in this cached record; refresh required")
    if (!"identity_conflict" %in% names(result$data))
      result$data$identity_conflict <- rep(NA, nrow(result$data))
    result$data$comment_conflict <- grepl("^out$", result$data$reported_status, ignore.case = TRUE) &
      grepl("probable|questionable|available|will play", result$data$detail, ignore.case = TRUE)
    result$data$comment_conflict[is.na(result$data$comment_conflict)] <- FALSE
    result$data$conflict <- (!is.na(result$data$identity_conflict) & result$data$identity_conflict) |
      result$data$comment_conflict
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
  result_times <- character()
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
    result_times[month] <- current$retrieved_at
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
  attr(historical, "coverage_checked_at") <- records$retrieved_at
  attr(historical, "result_snapshot_times") <- result_times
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

# Observe the denominator before outcomes, including known games with no forecast.
record_schedule_coverage <- function(games, model_id, issued = logical(), reasons = character(),
                                     path = "data/predictor.sqlite") {
  if (!is.data.frame(games) || !nrow(games)) return(invisible(0L))
  required <- c("game_id", "tipoff_utc", "home_id", "away_id", "completed", "status", "season_type", "cup_final")
  if (!all(required %in% names(games)) || length(model_id) != 1L || is.na(model_id) || !nzchar(model_id))
    stop("Invalid schedule coverage input")
  time <- as.POSIXct(games$tipoff_utc, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  keep <- !games$completed & games$status == "STATUS_SCHEDULED" & games$season_type == 2L &
    !games$cup_final & !is.na(time) & time > Sys.time()
  keep[is.na(keep)] <- FALSE
  games <- games[keep, , drop = FALSE]
  if (!nrow(games)) return(invisible(0L))
  if (anyNA(games[c("game_id", "home_id", "away_id")]) || anyDuplicated(games$game_id) ||
      any(games$home_id == games$away_id)) stop("Invalid scheduled game identities")
  connection <- store_connect(path)
  on.exit(DBI::dbDisconnect(connection))
  DBI::dbWithTransaction(connection, {
    for (i in seq_len(nrow(games))) {
      game <- games[i, ]
      had_forecast <- isTRUE(unname(issued[as.character(game$game_id)]))
      reason <- unname(reasons[as.character(game$game_id)])
      if (length(reason) != 1L || is.na(reason) || !nzchar(reason)) reason <- if (had_forecast) "issued" else "forecast_unavailable"
      now <- utc_now()
      DBI::dbExecute(connection,
        "INSERT INTO schedule_coverage VALUES(?,?,?,?,?,?,?,?,?)
         ON CONFLICT(game_id,model_id) DO UPDATE SET tipoff_utc=excluded.tipoff_utc,
         last_seen_at=excluded.last_seen_at,had_forecast=MAX(schedule_coverage.had_forecast,excluded.had_forecast),reason=excluded.reason",
        params = list(as.character(game$game_id), model_id, as.character(game$tipoff_utc),
          as.character(game$home_id), as.character(game$away_id), now, now, as.integer(had_forecast), reason))
    }
  })
  invisible(nrow(games))
}

schedule_coverage <- function(path = "data/predictor.sqlite") {
  connection <- store_connect(path)
  on.exit(DBI::dbDisconnect(connection))
  DBI::dbGetQuery(connection, "SELECT * FROM schedule_coverage ORDER BY first_seen_at,game_id")
}

# Known cancellations survive a day change through saved schedule snapshots.
evaluation_results <- function(history, current_feed = NULL, game_ids = NULL,
                               path = "data/predictor.sqlite") {
  fields <- c("game_id", "game_date", "tipoff_utc", "home_id", "away_id", "completed", "status",
    "season_type", "cup_final", "home_score", "away_score")
  tables <- list()
  add <- function(value, observed = "") {
    if (!is.data.frame(value) || !nrow(value) || !all(fields %in% names(value))) return(invisible(NULL))
    if (!is.null(game_ids)) value <- value[value$game_id %in% game_ids, , drop = FALSE]
    if (!nrow(value)) return(invisible(NULL))
    value <- value[, fields, drop = FALSE]
    value$game_date <- as.character(value$game_date)
    if (length(observed) != 1L || is.na(observed)) observed <- ""
    value$.observed <- observed
    tables[[length(tables) + 1L]] <<- value
  }
  add(history)
  connection <- store_connect(path)
  on.exit(DBI::dbDisconnect(connection))
  cached <- DBI::dbGetQuery(connection, "SELECT payload,retrieved_at FROM feeds WHERE key LIKE 'schedule:%' AND payload IS NOT NULL")
  for (i in seq_len(nrow(cached))) add(jsonlite::fromJSON(cached$payload[i]), cached$retrieved_at[i])
  if (!is.null(current_feed)) add(current_feed$data, current_feed$retrieved_at)
  if (!length(tables)) return(data.frame())
  all <- dplyr::bind_rows(tables)
  dplyr::bind_rows(lapply(split(all, all$game_id), function(group) {
    final <- group$completed & group$status == "STATUS_FINAL"
    final[is.na(final)] <- FALSE
    if (any(final)) return(unique(group[final, fields, drop = FALSE]))
    observed <- group$.observed
    observed[is.na(observed)] <- ""
    unique(group[observed == max(observed), fields, drop = FALSE])
  }))
}
