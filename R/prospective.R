# Fixed, observed prospective cohort. Existing forecast tables remain independent.
if (!exists("diagnostic_utc", mode = "function")) source("R/diagnostics.R")
if (!exists("score_metrics", mode = "function")) source("R/score_model.R")

prospective_now <- function() Sys.time()
prospective_stamp <- function(now) format(now, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
prospective_json <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE, null = "null", digits = NA))
prospective_connect <- function(path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  con <- DBI::dbConnect(RSQLite::SQLite(), path)
  DBI::dbExecute(con, "PRAGMA busy_timeout=5000")
  DBI::dbExecute(con, "CREATE TABLE IF NOT EXISTS prospective_locks (lock_id TEXT PRIMARY KEY, locked_at TEXT NOT NULL, cohort_size INTEGER NOT NULL, deployment TEXT NOT NULL)")
  DBI::dbExecute(con, "CREATE TABLE IF NOT EXISTS prospective_cohort (lock_id TEXT NOT NULL, game_id TEXT NOT NULL, rank INTEGER NOT NULL, observed_at TEXT NOT NULL, tipoff_utc TEXT NOT NULL, home_id TEXT NOT NULL, away_id TEXT NOT NULL, PRIMARY KEY(lock_id,game_id), UNIQUE(lock_id,rank))")
  DBI::dbExecute(con, "CREATE TABLE IF NOT EXISTS prospective_observations (id INTEGER PRIMARY KEY, lock_id TEXT NOT NULL, game_id TEXT NOT NULL, target TEXT NOT NULL, horizon TEXT NOT NULL, observed_at TEXT NOT NULL, tipoff_utc TEXT NOT NULL, source TEXT NOT NULL)")
  DBI::dbExecute(con, "CREATE TABLE IF NOT EXISTS prospective_issuances (lock_id TEXT NOT NULL, game_id TEXT NOT NULL, target TEXT NOT NULL, horizon TEXT NOT NULL, issued_at TEXT NOT NULL, tipoff_utc TEXT NOT NULL, home_id TEXT NOT NULL, away_id TEXT NOT NULL, model_id TEXT NOT NULL, tier TEXT NOT NULL, probability REAL, home_points REAL, away_points REAL, source TEXT NOT NULL, PRIMARY KEY(lock_id,game_id,target,horizon))")
  con
}

prospective_lock <- function(deployment, path = "data/predictor.sqlite") {
  if (!is.list(deployment) || length(deployment$protocol_id) != 1L ||
      is.na(deployment$protocol_id) || !nzchar(deployment$protocol_id) ||
      !length(deployment$model_artifacts) || is.null(names(deployment$model_artifacts)) ||
      anyDuplicated(names(deployment$model_artifacts)) || any(!nzchar(names(deployment$model_artifacts))))
    stop("Named model artifacts and a stable protocol_id are required.")
  files <- unlist(deployment$model_artifacts)
  if (anyNA(files) || any(!file.exists(files))) stop("Deployment artifact unavailable.")
  hashes <- vapply(files, function(p) digest::digest(file = p, algo = "sha256"), character(1))
  hashes <- hashes[order(names(hashes))]
  identity <- list(policy = "observed-first1000-v1", protocol_id = deployment$protocol_id, model_sha256 = as.list(hashes))
  lock_id <- digest::digest(identity, algo = "sha256")
  deployment$model_sha256 <- as.list(hashes)
  con <- prospective_connect(path); on.exit(DBI::dbDisconnect(con))
  DBI::dbExecute(con, "INSERT OR IGNORE INTO prospective_locks VALUES(?,?,1000,?)",
    params = list(lock_id, prospective_stamp(prospective_now()), prospective_json(deployment)))
  DBI::dbGetQuery(con, "SELECT * FROM prospective_locks WHERE lock_id=?", params = list(lock_id))
}

# Resume coverage during an artifact outage without manufacturing a new lock.
prospective_resume <- function(protocol_id, path = "data/predictor.sqlite") {
  if (!is.character(protocol_id) || length(protocol_id) != 1L || is.na(protocol_id) ||
      !nzchar(trimws(protocol_id))) stop("One nonempty protocol_id is required.")
  if (!file.exists(path)) return(NULL)
  con <- DBI::dbConnect(RSQLite::SQLite(), path)
  on.exit(DBI::dbDisconnect(con))
  if (!DBI::dbExistsTable(con, "prospective_locks")) return(NULL)
  locks <- DBI::dbGetQuery(con, "SELECT * FROM prospective_locks")
  matches <- vapply(locks$deployment, function(text) {
    deployment <- jsonlite::fromJSON(text, simplifyVector = FALSE)
    identical(deployment$protocol_id, protocol_id)
  }, logical(1))
  found <- locks[matches, , drop = FALSE]
  if (nrow(found) > 1L) stop("Ambiguous prospective protocol: multiple deployments require explicit lock selection.")
  if (!nrow(found)) return(NULL)
  found
}

prospective_get_lock <- function(con, lock_id) {
  if (is.data.frame(lock_id)) lock_id <- lock_id$lock_id
  if (length(lock_id) != 1L || is.na(lock_id)) stop("One lock_id is required.")
  lock <- DBI::dbGetQuery(con, "SELECT * FROM prospective_locks WHERE lock_id=?", params = list(lock_id))
  if (nrow(lock) != 1L) stop("Unknown prospective lock.")
  lock
}
prospective_fixture <- function(game, now, locked_at) {
  required <- c("game_id", "tipoff_utc", "home_id", "away_id", "status", "completed", "season_type", "cup_final")
  if (!is.data.frame(game) || nrow(game) != 1L || !all(required %in% names(game)) || anyNA(game[required])) return(FALSE)
  tip <- diagnostic_utc(game$tipoff_utc)
  all(nzchar(trimws(as.character(unlist(game[c("game_id", "home_id", "away_id")]))))) &&
    game$home_id != game$away_id && identical(game$status, "STATUS_SCHEDULED") &&
    identical(game$completed, FALSE) && game$season_type == 2 && identical(game$cup_final, FALSE) &&
    !is.na(tip) && now < tip && now >= diagnostic_utc(locked_at)
}
prospective_horizon <- function(tipoff, now) if (as.numeric(difftime(diagnostic_utc(tipoff), now, units = "secs")) > 7200) "early" else "final120"

prospective_observe <- function(lock_id, games, source = list(), path = "data/predictor.sqlite") {
  con <- prospective_connect(path); on.exit(DBI::dbDisconnect(con))
  lock <- prospective_get_lock(con, lock_id); now <- prospective_now(); stamp <- prospective_stamp(now)
  if (!is.data.frame(games)) stop("Observed schedule must be a table.")
  if (!nrow(games)) return(invisible(0L))
  keep <- vapply(seq_len(nrow(games)), function(i) prospective_fixture(games[i, , drop = FALSE], now, lock$locked_at), logical(1))
  games <- games[keep, , drop = FALSE]
  if (!nrow(games)) return(invisible(0L))
  if (anyDuplicated(games$game_id)) stop("Duplicate observed fixture identities.")
  games <- games[order(games$tipoff_utc, as.character(games$game_id)), , drop = FALSE]
  # Acquire the write reservation before reading the next cohort rank.
  DBI::dbExecute(con, "BEGIN IMMEDIATE")
  tryCatch({
    for (i in seq_len(nrow(games))) {
      g <- games[i, ]; id <- as.character(g$game_id)
      old <- DBI::dbGetQuery(con, "SELECT * FROM prospective_cohort WHERE lock_id=? AND game_id=?", params = list(lock$lock_id, id))
      if (nrow(old) && (old$home_id != g$home_id || old$away_id != g$away_id)) stop("Observed fixture teams changed.")
      if (!nrow(old)) {
        rank <- DBI::dbGetQuery(con, "SELECT COALESCE(MAX(rank),0)+1 AS next_rank FROM prospective_cohort WHERE lock_id=?", params = list(lock$lock_id))$next_rank
        DBI::dbExecute(con, "INSERT INTO prospective_cohort VALUES(?,?,?,?,?,?,?)", params = list(lock$lock_id, id, rank, stamp, g$tipoff_utc, as.character(g$home_id), as.character(g$away_id)))
      }
      for (target in c("win", "score")) DBI::dbExecute(con,
        "INSERT INTO prospective_observations(lock_id,game_id,target,horizon,observed_at,tipoff_utc,source) VALUES(?,?,?,?,?,?,?)",
        params = list(lock$lock_id, id, target, prospective_horizon(g$tipoff_utc, now), stamp, g$tipoff_utc, prospective_json(source)))
    }
    DBI::dbExecute(con, "COMMIT")
  }, error = function(e) { DBI::dbExecute(con, "ROLLBACK"); stop(e) })
  invisible(nrow(games))
}

prospective_issue <- function(lock_id, game, target, forecast, source, path = "data/predictor.sqlite") {
  con <- prospective_connect(path); on.exit(DBI::dbDisconnect(con))
  lock <- prospective_get_lock(con, lock_id); now <- prospective_now()
  reject <- function(reason) list(saved = FALSE, reason = reason)
  if (length(target) != 1L || !target %in% c("win", "score")) return(reject("invalid_target"))
  if (!prospective_fixture(game, now, lock$locked_at)) return(reject("not_eligible_pregame_fixture"))
  stamp <- prospective_stamp(now); horizon <- prospective_horizon(game$tipoff_utc, now)
  prior <- DBI::dbGetQuery(con, "SELECT * FROM prospective_observations WHERE lock_id=? AND game_id=? AND target=? AND horizon=? AND tipoff_utc=? AND observed_at<=?",
    params = list(lock$lock_id, as.character(game$game_id), target, horizon, game$tipoff_utc, stamp))
  if (!nrow(prior)) return(reject("observe_fixture_before_issuance"))
  cohort <- DBI::dbGetQuery(con, "SELECT * FROM prospective_cohort WHERE lock_id=? AND game_id=?", params = list(lock$lock_id, as.character(game$game_id)))
  if (cohort$home_id != game$home_id || cohort$away_id != game$away_id) return(reject("fixture_identity_changed"))
  # Append attempts only after matching an already observed pregame opportunity.
  # Keep the caller's source intact, including failed-source metadata.
  attempted_source <- source
  record_attempt <- function(saved, reason) {
    audit <- list(source = attempted_source, attempt = list(saved = saved, reason = reason,
      available = isTRUE(forecast$available), forecast_reason = forecast$reason,
      model_id = forecast$model_id, tier = forecast$tier))
    DBI::dbExecute(con,
      "INSERT INTO prospective_observations(lock_id,game_id,target,horizon,observed_at,tipoff_utc,source) VALUES(?,?,?,?,?,?,?)",
      params = list(lock$lock_id, as.character(game$game_id), target, horizon, stamp,
        game$tipoff_utc, prospective_json(audit)))
    list(saved = saved, reason = reason)
  }
  reject <- function(reason) record_attempt(FALSE, reason)
  if (!isTRUE(forecast$available)) return(reject("forecast_withheld"))
  retrieved <- if (length(source$retrieved_at) == 1L) diagnostic_utc(source$retrieved_at) else as.POSIXct(NA)
  if (!isTRUE(source$coverage_verified) || is.na(retrieved) || retrieved > now || as.numeric(difftime(now, retrieved, units = "secs")) > 900) return(reject("source_coverage_or_time_unverified"))
  deployment <- jsonlite::fromJSON(lock$deployment, simplifyVector = FALSE)
  for (name in names(deployment$model_artifacts)) {
    file <- deployment$model_artifacts[[name]]
    if (!file.exists(file) || !identical(digest::digest(file = file, algo = "sha256"), deployment$model_sha256[[name]])) return(reject("deployment_artifact_changed"))
  }
  for (name in c("model_id", "tier")) if (length(forecast[[name]]) != 1L || is.na(forecast[[name]]) || !nzchar(forecast[[name]])) return(reject("missing_actual_model_lineage"))
  valid_number <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x)
  if (target == "win" && (!valid_number(forecast$probability) || forecast$probability < 0 || forecast$probability > 1)) return(reject("invalid_probability"))
  if (target == "score" && (!valid_number(forecast$home_points) || !valid_number(forecast$away_points) || min(forecast$home_points, forecast$away_points) < 0)) return(reject("invalid_points"))
  source$deployment_model_sha256 <- deployment$model_sha256
  source$runtime_provenance <- deployment$provenance
  DBI::dbWithTransaction(con, {
    n <- DBI::dbExecute(con, "INSERT OR IGNORE INTO prospective_issuances VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)", params = list(
      lock$lock_id, as.character(game$game_id), target, horizon, stamp, game$tipoff_utc,
      as.character(game$home_id), as.character(game$away_id), forecast$model_id, forecast$tier,
      if (target == "win") forecast$probability else NA_real_, if (target == "score") forecast$home_points else NA_real_,
      if (target == "score") forecast$away_points else NA_real_, prospective_json(source)))
    record_attempt(n == 1L, if (n == 1L) "first_issuance_saved" else "first_issuance_already_preserved")
  })
}

prospective_read <- function(lock_id, path = "data/predictor.sqlite") {
  con <- prospective_connect(path); on.exit(DBI::dbDisconnect(con))
  DBI::dbBegin(con)
  on.exit(try(DBI::dbRollback(con), silent = TRUE), add = TRUE)
  lock <- prospective_get_lock(con, lock_id)
  out <- list(lock = lock)
  for (name in c("cohort", "observations", "issuances")) out[[name]] <- DBI::dbGetQuery(con,
    paste0("SELECT * FROM prospective_", name, " WHERE lock_id=?"), params = list(lock$lock_id))
  out$cohort <- out$cohort[order(out$cohort$rank), , drop = FALSE]
  DBI::dbCommit(con)
  out
}

prospective_evaluate <- function(snapshot, results) {
  lock <- snapshot$lock; cohort <- snapshot$cohort; observed <- snapshot$observations; issued <- snapshot$issuances
  if (nrow(lock) != 1L || lock$cohort_size != 1000L || anyDuplicated(cohort$game_id) || anyDuplicated(cohort$rank) ||
      !identical(as.integer(sort(cohort$rank)), seq_len(nrow(cohort)))) stop("Invalid fixed cohort membership.")
  summaries <- list(); details <- list()
  for (target in c("win", "score")) for (horizon in c("early", "final120")) {
    p <- issued[issued$target == target & issued$horizon == horizon, , drop = FALSE]
    # Reuse the existing timing/coverage/outcome reconciler. The placeholder for
    # score rows is solely an adapter; its probability metrics are discarded.
    ledger <- p; ledger$model_id <- rep(paste(lock$lock_id, target, horizon, sep = ":"), nrow(p))
    if (target == "score") ledger$probability <- rep(.5, nrow(p))
    # Independently reject malformed or out-of-lock rows supplied to the pure
    # evaluator, even if a caller bypassed the normal collector.
    timing <- diagnostic_utc(p$issued_at)
    tips <- diagnostic_utc(p$tipoff_utc)
    valid <- !is.na(timing) & !is.na(tips) & timing >= diagnostic_utc(lock$locked_at) & timing < tips
    expected_horizon <- ifelse(as.numeric(difftime(tips, timing, units = "secs")) > 7200, "early", "final120")
    valid <- valid & expected_horizon == horizon & p$lock_id == lock$lock_id
    if (target == "score") valid <- valid & is.finite(p$home_points) & is.finite(p$away_points) & p$home_points >= 0 & p$away_points >= 0
    valid[is.na(valid)] <- FALSE
    ledger$inputs <- p$source
    ledger$inputs[!valid] <- '{"coverage_verified":false}'
    assessment <- prospect_score(ledger, results)
    f <- assessment$forecasts
    f$rank <- cohort$rank[match(f$game_id, cohort$game_id)]
    if (nrow(f) && anyNA(f$rank)) stop("Issuance outside recorded cohort.")
    for (scope in c("primary", "outside")) {
      members <- cohort$game_id[if (scope == "primary") cohort$rank <= 1000L else cohort$rank > 1000L]
      obs <- unique(observed$game_id[observed$target == target & observed$horizon == horizon & observed$game_id %in% members])
      part <- f[f$game_id %in% members, , drop = FALSE]
      resolved <- part[part$status == "resolved", , drop = FALSE]
      metrics <- NULL
      if (nrow(resolved)) {
        if (target == "win") metrics <- diagnostic_scores(resolved$home_win, resolved$probability)
        else {
          actual <- results[match(resolved$game_id, results$game_id), ]
          prediction <- p[match(resolved$game_id, p$game_id), ]
          metrics <- score_metrics(actual$home_score, actual$away_score, prediction$home_points, prediction$away_points)
        }
      }
      key <- paste(target, horizon, scope, sep = ":")
      summaries[[key]] <- list(target = target, horizon = horizon, scope = scope, members = length(members),
        observed = length(obs), never_observed_horizon = length(setdiff(members, obs)), issued = nrow(part),
        withheld = length(setdiff(obs, part$game_id)), pending = sum(part$status == "pending"),
        excluded = sum(part$status == "excluded"), resolved = nrow(resolved), metrics = metrics)
    }
    details[[paste(target, horizon, sep = ":")]] <- f
  }
  list(lock = lock, primary_members = min(1000L, nrow(cohort)), outside_members = max(0L, nrow(cohort) - 1000L),
    enrollment_complete = nrow(cohort) >= 1000L, summaries = summaries, forecasts = details,
    limitation = "Observed fixtures only; retained deployed pipeline. Interim descriptive results do not establish future accuracy.")
}
