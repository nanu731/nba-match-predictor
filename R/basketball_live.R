# Versioned research inference; original models remain explicit caller fallbacks.
basketball_live_cache <- new.env(parent = emptyenv())

basketball_live_hash_history <- function(games) {
  fields <- intersect(c("game_id", "game_date", "home_id", "away_id", "home_score", "away_score",
    "completed", "season", "season_type", "cup_final", "neutral_site", "venue_id"), names(games))
  x <- games[order(as.character(games$game_date), as.character(games$game_id)), fields, drop = FALSE]
  x <- as.data.frame(lapply(x, as.character), stringsAsFactors = FALSE)
  rownames(x) <- NULL
  digest::digest(x, algo = "sha256")
}

load_basketball_live_report <- function() {
  tryCatch({
    model <- load_basketball_model()
    list(ready = TRUE, model = model,
      report = jsonlite::read_json("data/basketball_v2_benchmark.json", simplifyVector = TRUE), reason = NULL)
  }, error = function(e) list(ready = FALSE, model = NULL, report = NULL,
    reason = "The basketball research model is unavailable or could not be verified."))
}

basketball_live_tables <- function() {
  tables <- read_basketball_tables()
  list(teams = tables$teams, players = tables$players)
}

basketball_live_save <- function(value, path) {
  temporary <- tempfile("basketball-live-", tmpdir = dirname(path))
  on.exit(unlink(temporary))
  saveRDS(value, temporary)
  if (!file.rename(temporary, path)) stop("Could not preserve the basketball context cache.")
}

prepare_basketball_live <- function(history, force = FALSE, fetch = TRUE, max_new_games = 50L,
                                    cache_path = "data/live_basketball_current.rds") {
  unavailable <- function(reason) list(ready = FALSE, reason = reason)
  if (!is.data.frame(history) || !nrow(history)) return(unavailable("Completed result history is unavailable."))
  if (!isTRUE(attr(history, "coverage_verified")) || !is.null(attr(history, "recent_feed_error")))
    return(unavailable("Completed results have not passed the current coverage check."))
  if (length(max_new_games) != 1L || !is.finite(max_new_games) || max_new_games < 0 || max_new_games != floor(max_new_games))
    return(unavailable("The source request limit must be a nonnegative whole number."))
  verified <- load_basketball_live_report()
  if (!isTRUE(verified$ready)) return(unavailable(verified$reason))
  model <- verified$model
  if (identical(unname(unlist(model$selected[c("win", "score")])), rep("frozen_reference", 2L)) &&
      !length(model$injury_fits))
    return(unavailable("The basketball comparison retained the original win and score models; no enriched tier qualified."))
  today <- as.Date(format(Sys.time(), "%Y-%m-%d", tz = "America/New_York"))
  prior_rows <- history[history$completed & as.Date(history$game_date) < today, , drop = FALSE]
  signature <- paste(model$model_sha256, basketball_live_hash_history(prior_rows), sep = ":")
  if (!force && exists("prepared", basketball_live_cache, inherits = FALSE) &&
      identical(basketball_live_cache$prepared$signature, signature)) {
    previous <- basketball_live_cache$prepared
    age <- as.numeric(difftime(Sys.time(), availability_utc(previous$retrieved_at), units = "secs"))
    if (!length(previous$pending_games) || (is.finite(age) && age >= 0 && age < 900)) return(previous)
  }
  tryCatch({
    history <- basketball_game_index(history)
    prior <- history[history$completed & history$game_date < today, , drop = FALSE]
    tables <- basketball_live_tables()
    frozen_ids <- as.character(read.csv("data/history.csv", colClasses = c(game_id = "character"))$game_id)
    base_identity <- model$identities[c("data/history.csv", "data/basketball_team_boxes.csv", "data/basketball_player_boxes.csv")]
    current <- if (file.exists(cache_path)) tryCatch(readRDS(cache_path), error = function(e) NULL) else NULL
    if (is.null(current) || !identical(current$base_identity, base_identity))
      current <- list(base_identity = base_identity, teams = data.frame(), players = data.frame(), sources = list())
    # Reconcile current cached rows against the current result index before reuse.
    if (nrow(current$teams)) {
      for (id in unique(current$teams$game_id)) {
        game <- prior[prior$game_id == id, , drop = FALSE]
        box <- current$teams[current$teams$game_id == id, , drop = FALSE]
        valid <- nrow(game) == 1L && nrow(box) == 2L &&
          all(box$home_id == game$home_id & box$away_id == game$away_id &
            box$home_score == game$home_score & box$away_score == game$away_score &
            box$neutral_site == game$neutral_site & box$game_date == as.character(game$game_date))
        if (!isTRUE(valid)) {
          current$teams <- current$teams[current$teams$game_id != id, , drop = FALSE]
          if (nrow(current$players)) current$players <- current$players[current$players$game_id != id, , drop = FALSE]
        }
      }
    }
    extras <- prior[!prior$game_id %in% frozen_ids, , drop = FALSE]
    missing_teams <- !extras$game_id %in% as.character(current$teams$game_id)
    missing_players <- !extras$game_id %in% as.character(current$players$game_id)
    needed <- extras[missing_teams | missing_players, , drop = FALSE]
    # Fill new team results before retrying incomplete player boxes.
    needed <- needed[order(needed$game_id %in% as.character(current$teams$game_id),
      needed$game_date, needed$game_id), , drop = FALSE]
    failures <- list()
    attempted <- head(seq_len(nrow(needed)), max_new_games)
    for (i in attempted) {
      game <- needed[i, , drop = FALSE]
      value <- tryCatch(fetch_basketball_game(game, fetch = fetch, repair_players = TRUE), error = function(e) e)
      if (inherits(value, "error")) { failures[[as.character(game$game_id)]] <- conditionMessage(value); next }
      if (nrow(current$teams)) current$teams <- current$teams[current$teams$game_id != game$game_id, , drop = FALSE]
      current$teams <- dplyr::bind_rows(current$teams, value$teams)
      if (nrow(value$players)) {
        if (nrow(current$players)) current$players <- current$players[current$players$game_id != game$game_id, , drop = FALSE]
        current$players <- dplyr::bind_rows(current$players, value$players)
      }
      current$sources[[as.character(game$game_id)]] <- list(retrieved_at = value$retrieved_at,
        source_url = value$source_url, player_error = value$player_error)
    }
    if (length(attempted)) basketball_live_save(current, cache_path)
    tables$teams <- dplyr::bind_rows(tables$teams, current$teams)
    tables$players <- dplyr::bind_rows(tables$players, current$players)
    for (key in c("teams", "players")) if (nrow(tables[[key]]) &&
      anyDuplicated(paste(tables[[key]]$game_id, tables[[key]]$team_id,
        if (key == "players") tables[[key]]$player_id else "", sep = ":"))) stop("Duplicate live box identities.")
    pending_teams <- setdiff(as.character(extras$game_id), as.character(current$teams$game_id))
    pending_players <- setdiff(as.character(extras$game_id), as.character(current$players$game_id))
    prepared <- list(ready = TRUE, reason = NULL, signature = signature, model = model,
      history = prior, teams = tables$teams, players = tables$players, checkpoint = model$feature_state,
      date_states = list(), source_ids = current$sources, failures = failures,
      pending_games = union(pending_teams, pending_players), pending_team_games = pending_teams,
      pending_player_games = pending_players,
      retrieved_at = utc_now())
    basketball_live_cache$prepared <- prepared
    prepared
  }, error = function(e) unavailable(paste("Basketball context unavailable:", conditionMessage(e))))
}

basketball_live_context <- function(game, history, force = FALSE) {
  unavailable <- function(reason) list(ready = FALSE, reason = reason, features = NULL,
    injury_features = NULL, injury_ready = FALSE, injury_reason = reason, horizon = "core",
    report_time = NA_character_, retrieved_at = NA_character_, source_ids = list())
  if (!is.data.frame(game) || nrow(game) != 1L || !all(c("game_id", "game_date", "home_id", "away_id",
      "completed", "season", "season_type", "cup_final", "neutral_site") %in% names(game)))
    return(unavailable("One complete scheduled or hypothetical fixture is required."))
  if (isTRUE(game$completed) || anyNA(game[c("home_id", "away_id", "neutral_site", "season_type", "cup_final")]) ||
      game$home_id == game$away_id || game$season_type != 2L || game$cup_final)
    return(unavailable("Fixture scope or venue is unconfirmed."))
  hypothetical <- "hypothetical" %in% names(game) && isTRUE(game$hypothetical)
  if (!hypothetical) {
    if (!all(c("status", "tipoff_utc") %in% names(game)) || game$status != "STATUS_SCHEDULED")
      return(unavailable("This fixture is not confirmed pregame."))
    tipoff <- availability_utc(game$tipoff_utc)
    if (is.na(tipoff) || tipoff <= Sys.time()) return(unavailable("This game has started or its tipoff is unknown."))
  }
  prepared <- prepare_basketball_live(history, force)
  if (!isTRUE(prepared$ready)) return(unavailable(prepared$reason))
  tryCatch({
    date <- as.Date(game$game_date)
    if (length(date) != 1L || is.na(date) || date <= as.Date(prepared$model$cutoff_date))
      return(unavailable("Choose a forecast date after the research model training period."))
    key <- as.character(date)
    state <- prepared$date_states[[key]]
    if (is.null(state)) {
      fixture <- game
      fixture$completed <- FALSE; fixture$home_score <- fixture$away_score <- NA_real_
      combined <- dplyr::bind_rows(prepared$history[prepared$history$game_id != fixture$game_id, , drop = FALSE], fixture)
      rows <- build_basketball_features(combined, prepared$teams, prepared$players,
        initial_state = prepared$checkpoint)
      state <- attr(rows, "basketball_state")
      if (is.null(state)) stop("Prepared date profiles are unavailable.")
      prepared$checkpoint <- attr(rows, "state")
      prepared$date_states[[key]] <- state
      basketball_live_cache$prepared <- prepared
    }
    features <- basketball_matchup_from_state(state, game)
    injury <- NULL; report <- NULL
    injury_reason <- "Hypothetical matchups do not use injury forecasts."
    horizon <- "core"
    if (!hypothetical) {
      report <- basketball_current_availability(game, prepared$players)
      injury_reason <- report$reason
      if (isTRUE(report$ready)) {
        injury <- build_basketball_injury_features(dplyr::bind_rows(prepared$history, game),
          prepared$players, report$snapshot$rows, target_game_ids = game$game_id)
        if (!isTRUE(injury$injury_eligible)) injury_reason <- injury$injury_reason else horizon <- "fixed_120_minutes"
      }
    }
    if (!hypothetical && availability_utc(game$tipoff_utc) <= Sys.time())
      return(unavailable("The game started while its inputs were loading."))
    list(ready = TRUE, reason = NULL, features = features, injury_features = injury,
      injury_ready = !is.null(injury) && isTRUE(injury$injury_eligible), injury_reason = injury_reason,
      horizon = horizon, report_time = if (!is.null(report$snapshot)) report$snapshot$report_at_utc else NA_character_,
      retrieved_at = prepared$retrieved_at, source_ids = prepared$source_ids,
      pending_games = prepared$pending_games, failures = prepared$failures)
  }, error = function(e) unavailable(paste("Research features unavailable:", conditionMessage(e))))
}
