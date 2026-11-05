# Separate optional feature tier: no fitted coefficients, impact ratings or
# probabilities. Every numerical delta is a declared conditional rotation proxy.
if (!exists("availability_for_game", mode = "function")) source("R/historical_availability.R")

basketball_injury_names <- c("injury_out_minutes_share", "injury_out_usage_share",
  "injury_out_assist_share", "injury_uncertain_minutes_share", "injury_points_rate_delta",
  "injury_usage_hhi_delta")
basketball_injury_margin_names <- paste0(basketball_injury_names, "_diff")
basketball_injury_total_names <- paste0(basketball_injury_names, "_mean")

basketball_injury_role <- function(x) {
  if (length(x) != 1L || is.na(x)) return(character())
  unique(strsplit(gsub("[^GFC]", "", toupper(x)), "")[[1]])
}

basketball_injury_reference <- function(game, team_id, games, players, player_index = NULL) {
  unavailable <- function(reason) list(ready = FALSE, reason = reason, team_id = as.character(team_id))
  required <- c("game_id", "game_date", "season", "team_id", "player_id", "name", "position",
    "minutes", "points", "fga", "fta", "turnovers", "assists")
  if (!is.data.frame(players) || !nrow(players) || !all(required %in% names(players)))
    return(unavailable("Missing player history or required earlier points/usage/minute columns"))
  past <- games[games$completed & games$season_type == 2 & !games$cup_final &
    games$season == game$season & as.character(games$game_date) < as.character(game$game_date) &
    (games$home_id == team_id | games$away_id == team_id), , drop = FALSE]
  past <- tail(past[order(past$game_date, past$game_id), ], 5L)
  if (nrow(past) != 5L) return(unavailable("Fewer than five indexed earlier current-season team games"))
  if (is.null(player_index)) p <- players[players$game_id %in% past$game_id & players$team_id == team_id, , drop = FALSE]
  else {
    indices <- unlist(player_index[paste(past$game_id, team_id, sep = "|")], use.names = FALSE)
    p <- players[indices, , drop = FALSE]
  }
  # Keep the shared identity lookup out of every per-team rotation/audit copy.
  attr(p, "availability_identity_rows") <- NULL
  if (!setequal(unique(as.character(p$game_id)), as.character(past$game_id)))
    return(unavailable("An indexed previous player box is missing; window is not skipped"))
  if (anyNA(p[c("game_id", "game_date", "season", "team_id", "player_id", "name", "minutes")]) ||
      anyDuplicated(p[c("game_id", "player_id")]) || any(!grepl("^[1-9][0-9]*$", p$player_id)) ||
      any(!is.finite(p$minutes)) || any(p$minutes < 0 | p$minutes > 48 + 1e-6) ||
      any(p$season != game$season) || any(as.character(p$game_date) != as.character(past$game_date[match(p$game_id, past$game_id)])))
    return(unavailable("Invalid earlier player identity/date/minutes"))
  if ("did_not_play" %in% names(p) && (!is.logical(p$did_not_play) || anyNA(p$did_not_play) ||
      any(p$did_not_play & p$minutes != 0))) return(unavailable("Contradictory earlier DNP/minute evidence"))
  sums <- tapply(p$minutes, p$game_id, sum)
  if (any(abs(sums - 240) > 1e-5)) return(unavailable("Earlier player boxes do not each conserve 240 normalized minutes"))
  stats <- c("points", "fga", "fta", "turnovers", "assists")
  active <- p$minutes > 0
  values <- as.matrix(p[active, stats])
  if (!is.numeric(values) || any(!is.finite(values)) || any(values < 0))
    return(unavailable("Unknown participating-player points/usage/assists; no numeric proxy"))
  # Observed zero-minute rows in validated prior boxes are nonappearance, not an
  # inferred target-game injury. They contribute no reference exposure.
  zero_values <- as.matrix(p[!active, stats])
  if (any(is.finite(zero_values) & zero_values != 0))
    return(unavailable("Positive counts with zero observed exposure make a player rate undefined"))
  for (stat in stats) p[[stat]][!active] <- 0
  p <- p[order(p$game_date, p$game_id), ]
  ids <- unique(as.character(p$player_id))
  roster <- p[match(ids, p$player_id), c("player_id", "name", "position", "team_id")]
  # Use the last observed position/name within the declared prior window.
  latest <- p[!duplicated(p$player_id, fromLast = TRUE), c("player_id", "name", "position", "team_id")]
  roster <- latest[match(ids, latest$player_id), ]
  total <- function(column) as.numeric(tapply(p[[column]], p$player_id, sum)[ids])
  exposure <- total("minutes")
  roster$minutes <- exposure / 5
  roster$usage <- total("fga") + 0.44 * total("fta") + total("turnovers")
  roster$assists <- total("assists")
  roster$points_per_minute <- roster$usage_per_minute <- 0
  positive <- exposure > 0
  roster$points_per_minute[positive] <- total("points")[positive] / exposure[positive]
  roster$usage_per_minute[positive] <- roster$usage[positive] / exposure[positive]
  if (any(vapply(roster$position[positive], function(x) !length(basketball_injury_role(x)), logical(1))) ||
      sum(roster$usage) <= 0 || sum(roster$assists) <= 0)
    return(unavailable("Unknown prior-positive position or zero usage/assist denominator"))
  roster <- roster[order(as.character(roster$player_id)), ]
  list(ready = TRUE, reason = "Complete last-five indexed prior boxes", team_id = as.character(team_id),
    rotation = roster, prior_game_ids = as.character(past$game_id), prior_through = max(as.character(past$game_date)))
}

basketball_injury_team <- function(reference, statuses) {
  unavailable <- function(reason) list(ready = FALSE, reason = reason,
    values = stats::setNames(rep(NA_real_, length(basketball_injury_names)), basketball_injury_names),
    reference = reference, statuses = statuses)
  if (!reference$ready) return(unavailable(reference$reason))
  if (!nrow(statuses) || any(statuses$coverage_state != "listed")) return(unavailable("Missing, stale, ambiguous or unsubmitted report coverage"))
  named <- statuses[!is.na(statuses$report_player_name), , drop = FALSE]
  if (!nrow(named) || anyNA(named$espn_player_id) || anyDuplicated(named$espn_player_id))
    return(unavailable("Unmatched or ambiguous report identity; unavailable is not healthy"))
  definite <- c("Out", "IR")
  uncertain <- c("Questionable", "Doubtful", "Probable", "DTD")
  if (anyNA(named$status) || any(!named$status %in% c(definite, uncertain, "Available")))
    return(unavailable("Unknown explicit availability status"))
  r <- reference$rotation
  r$status <- named$status[match(r$player_id, named$espn_player_id)]
  r$status[is.na(r$status)] <- "unlisted_unknown"
  out <- r$status %in% definite
  doubt <- r$status %in% uncertain
  r$projected_minutes <- r$minutes
  r$projected_minutes[out] <- 0
  allocations <- list()
  for (i in which(out & r$minutes > 0)) {
    role <- basketball_injury_role(r$position[i])
    candidates <- which(!out & r$minutes > 0 & vapply(r$position,
      function(x) length(intersect(role, basketball_injury_role(x))) > 0L, logical(1)))
    left <- r$minutes[i]
    while (left > 1e-7) {
      eligible <- candidates[r$projected_minutes[candidates] < 48 - 1e-8]
      if (!length(eligible)) return(unavailable("Insufficient prior-positive same-role replacement capacity"))
      add <- pmin(left * r$minutes[eligible] / sum(r$minutes[eligible]), 48 - r$projected_minutes[eligible])
      if (!is.finite(sum(add)) || sum(add) < 1e-10) return(unavailable("Replacement allocation made no progress"))
      r$projected_minutes[eligible] <- r$projected_minutes[eligible] + add
      left <- left - sum(add)
      allocations[[length(allocations) + 1L]] <- data.frame(from_player_id = r$player_id[i],
        to_player_id = r$player_id[eligible], minutes = add, recipient_status = r$status[eligible])
    }
  }
  if (abs(sum(r$minutes) - 240) > 1e-5 || abs(sum(r$projected_minutes) - 240) > 1e-5 ||
      any(r$projected_minutes < 0 | r$projected_minutes > 48 + 1e-6))
    return(unavailable("Conditional reference/projected rotations fail minute conservation"))
  hhi <- function(minutes) {
    usage <- minutes * r$usage_per_minute
    if (sum(usage) <= 0) return(NA_real_)
    sum((usage / sum(usage))^2)
  }
  values <- c(injury_out_minutes_share = sum(r$minutes[out]) / 240,
    injury_out_usage_share = sum(r$usage[out]) / sum(r$usage),
    injury_out_assist_share = sum(r$assists[out]) / sum(r$assists),
    injury_uncertain_minutes_share = sum(r$minutes[doubt]) / 240,
    injury_points_rate_delta = sum((r$projected_minutes - r$minutes) * r$points_per_minute),
    injury_usage_hhi_delta = hhi(r$projected_minutes) - hhi(r$minutes))
  if (any(!is.finite(values))) return(unavailable("A conditional points/usage proxy is undefined"))
  list(ready = TRUE, reason = "Conditional reported-absence proxy; uncertain/unlisted teammates are not confirmed available",
    values = values, reference = reference, statuses = statuses, rotation = r,
    allocations = if (length(allocations)) do.call(rbind, allocations) else data.frame(),
    assumption = "Reported Out/IR hold; all other prior-positive teammates retain reference availability for this scenario only. No participation probabilities.")
}

build_basketball_injury_features <- function(games, players, archive, target_game_ids = NULL) {
  required <- c("game_id", "game_date", "season", "home_id", "away_id", "home_team", "away_team",
    "tipoff_utc", "completed", "season_type", "cup_final")
  if (!is.data.frame(games) || !all(required %in% names(games)) || anyDuplicated(games$game_id) ||
      anyNA(games[required])) stop("Complete unique indexed games are required for injury features")
  targets <- if (is.null(target_game_ids)) seq_len(nrow(games)) else match(as.character(target_game_ids), as.character(games$game_id))
  if (anyNA(targets) || anyDuplicated(targets)) stop("Requested injury targets must be unique indexed game IDs")
  players <- index_availability_players(players)
  player_index <- if (nrow(players) && all(c("game_id", "team_id") %in% names(players)))
    split(seq_len(nrow(players)), paste(players$game_id, players$team_id, sep = "|")) else NULL
  if (!"forecast_game_id" %in% names(archive)) archive <- index_availability_archive(archive)
  output <- vector("list", length(targets)); audits <- vector("list", length(targets))
  for (i in seq_along(targets)) {
    game <- games[targets[i], , drop = FALSE]
    refs <- lapply(c(as.character(game$home_id), as.character(game$away_id)), function(team)
      basketball_injury_reference(game, team, games, players, player_index))
    snap <- tryCatch(availability_for_game(archive, game, players), error = function(e) list(error = conditionMessage(e)))
    if (!is.null(snap$error)) teams <- lapply(refs, function(ref) list(ready = FALSE, reason = snap$error, reference = ref))
    else teams <- lapply(seq_len(2L), function(j) basketball_injury_team(refs[[j]],
      snap$rows[snap$rows$espn_team_id == c(as.character(game$home_id), as.character(game$away_id))[j], , drop = FALSE]))
    ready <- all(vapply(teams, function(x) x$ready, logical(1)))
    row <- data.frame(game_id = as.character(game$game_id), injury_eligible = ready,
      injury_reason = if (ready) "Conditional fixed-120-minute archived injury tier" else
        paste(unique(vapply(teams[!vapply(teams, function(x) x$ready, logical(1))], function(x) x$reason, character(1))), collapse = "; "),
      stringsAsFactors = FALSE)
    for (k in seq_along(basketball_injury_names)) {
      row[[basketball_injury_margin_names[k]]] <- if (ready) teams[[1]]$values[k] - teams[[2]]$values[k] else NA_real_
      row[[basketball_injury_total_names[k]]] <- if (ready) mean(c(teams[[1]]$values[k], teams[[2]]$values[k])) else NA_real_
    }
    output[[i]] <- row
    audits[[i]] <- list(game_id = as.character(game$game_id), home = teams[[1]], away = teams[[2]],
      report_at_utc = snap$report_at_utc, cutoff_utc = snap$cutoff_utc, source_error = snap$error)
  }
  result <- if (length(output)) do.call(rbind, output) else data.frame()
  if (nrow(result)) rownames(result) <- result$game_id
  attr(result, "team_audit") <- audits
  attr(result, "injury_contract") <- "Fixed 120-minute retrospective issuance; conditional rate proxies, not confirmed rotations, causal impact or RAPM. Strict earlier-date last-five same-season box history."
  result
}

basketball_availability_hash <- function(path) {
  hash <- system2("shasum", c("-a", "256", shQuote(path)), stdout = TRUE)
  if (!length(hash) || !grepl("^[a-f0-9]{64} ", hash[1])) stop("Cannot hash availability cache")
  substr(hash[1], 1, 64)
}

basketball_fetch_availability_rds <- function(url, destination) {
  # A single logical request with a bounded timeout; no retry or account needed.
  if (length(url) != 1L || is.na(url) || !grepl("^https://github\\.com/sportsdataverse/sportsdataverse-data/releases/download/nba_stats_injury_report/injury_report_20[0-9]{2}\\.rds$", url))
    stop("Current injury download URL is not allowlisted")
  response <- httr2::request(url) |> httr2::req_timeout(20) |> httr2::req_perform()
  bytes <- httr2::resp_body_raw(response)
  if (!length(bytes) || length(bytes) > 5 * 1024^2) stop("Unexpected injury archive download size")
  writeBin(bytes, destination)
  invisible(destination)
}

basketball_refresh_current_availability <- function(game_or_season, force = FALSE,
    now = Sys.time(), fetch = basketball_fetch_availability_rds,
    cache_dir = "data/cache/availability_history") {
  now <- as.POSIXct(now, tz = "UTC")
  season <- if (is.data.frame(game_or_season)) {
    if (nrow(game_or_season) != 1L || !"season" %in% names(game_or_season)) stop("Supply one fixture or a starting season")
    game_or_season$season
  } else game_or_season
  season <- suppressWarnings(as.numeric(as.character(season)))
  if (length(now) != 1L || is.na(now) || length(season) != 1L || is.na(season) ||
      !is.finite(suppressWarnings(as.numeric(season))) || as.numeric(season) != floor(as.numeric(season)) ||
      as.numeric(season) < 2018 || as.numeric(season) > as.integer(format(now, "%Y", tz = "UTC")) ||
      !is.logical(force) || length(force) != 1L || is.na(force) || !is.function(fetch))
    stop("Invalid current availability refresh parameters")
  ending <- as.integer(season) + 1L
  url <- sprintf("https://github.com/sportsdataverse/sportsdataverse-data/releases/download/nba_stats_injury_report/injury_report_%d.rds", ending)
  dir.create(cache_dir, recursive = TRUE, showWarnings = FALSE)
  path <- file.path(cache_dir, sprintf("injury_report_%d.rds", ending))
  metadata_path <- sub("\\.rds$", ".metadata.json", path)
  ledger_path <- file.path(cache_dir, "current_refresh_attempt.json")
  parse_time <- function(text) {
    if (is.null(text) || length(text) != 1L) return(as.POSIXct(NA, tz = "UTC"))
    as.POSIXct(substr(text, 1, 19), format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
  }
  read_json <- function(file) {
    if (!file.exists(file)) return(NULL)
    tryCatch(jsonlite::read_json(file, simplifyVector = TRUE), error = function(e) NULL)
  }
  result <- function(attempted, updated, reason, metadata = NULL) list(attempted = attempted,
    updated = updated, reason = reason, source_url = url, cache_path = path,
    metadata = metadata, force_does_not_bypass_daily_limit = TRUE)
  previous <- read_json(metadata_path)
  ledger <- read_json(ledger_path)
  times <- c(parse_time(previous$retrieved_at_utc), parse_time(ledger$last_attempt_at_utc))
  valid <- times[!is.na(times)]
  if (length(valid)) {
    elapsed <- as.numeric(difftime(now, max(valid), units = "hours"))
    if (elapsed < 0) return(result(FALSE, FALSE, "Last source retrieval/attempt is future-dated; refresh withheld", previous))
    if (elapsed < 24) return(result(FALSE, FALSE, "Daily injury archive attempt limit: wait24h since retrieval/attempt (including manual/failed attempts)", previous))
  }
  # Persist the attempt before network activity, including failures and manual
  # refreshes. An atomic lock prevents two app sessions starting the same attempt.
  lock <- file.path(cache_dir, "current_refresh.lock")
  if (dir.exists(lock)) {
    lock_age <- as.numeric(difftime(now, file.info(lock)$mtime, units = "secs"))
    if (is.finite(lock_age) && lock_age > 120) unlink(lock, recursive = TRUE)
  }
  if (!dir.create(lock, showWarnings = FALSE)) return(result(FALSE, FALSE, "An injury archive refresh is already in progress", previous))
  on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  # Recheck the ledger after claiming the lock in case another session finished.
  latest_ledger <- read_json(ledger_path)
  latest_time <- parse_time(latest_ledger$last_attempt_at_utc)
  if (!is.na(latest_time) && as.numeric(difftime(now, latest_time, units = "hours")) < 24)
    return(result(FALSE, FALSE, "Daily injury archive attempt limit after concurrent refresh", previous))
  stamp <- format(now, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  record <- list(last_attempt_at_utc = stamp, starting_season = as.integer(season), source_url = url,
    forced = force, outcome = "attempt_started")
  save_ledger <- function(record) {
    tmp <- tempfile("availability_attempt_", tmpdir = cache_dir)
    on.exit(unlink(tmp))
    jsonlite::write_json(record, tmp, auto_unbox = TRUE, pretty = TRUE)
    if (!file.rename(tmp, ledger_path)) stop("Unable to persist availability attempt throttle")
  }
  save_ledger(record)
  candidate <- tempfile("availability_candidate_", tmpdir = cache_dir)
  candidate_metadata <- tempfile("availability_candidate_metadata_", tmpdir = cache_dir)
  backup <- tempfile("availability_previous_", tmpdir = cache_dir)
  backup_metadata <- tempfile("availability_previous_metadata_", tmpdir = cache_dir)
  on.exit(unlink(c(candidate, candidate_metadata, backup, backup_metadata)), add = TRUE)
  outcome <- tryCatch({
    accepted_max <- NA_character_
    if (file.exists(path) && !is.null(previous) && identical(previous$source_url, url) &&
        identical(previous$sha256, basketball_availability_hash(path))) {
      old <- normalize_availability_archive(readRDS(path), ending, previous)
      accepted_max <- max(old$report_at_utc)
    }
    fetch(url, candidate)
    if (!file.exists(candidate) || is.na(file.info(candidate)$size) ||
        file.info(candidate)$size <= 0 || file.info(candidate)$size > 5 * 1024^2)
      stop("Missing or oversized candidate injury archive")
    metadata <- list(source_url = url, retrieved_at_utc = stamp,
      sha256 = basketball_availability_hash(candidate), bytes = unname(file.info(candidate)$size),
      original_publication_availability_verified = FALSE)
    normalized <- normalize_availability_archive(readRDS(candidate), ending, metadata)
    latest <- max(normalized$report_at_utc)
    if (availability_utc(latest) > now) stop("Candidate archive has a future internal report time")
    if (!is.na(accepted_max) && latest < accepted_max) stop("Candidate archive regresses the latest accepted internal report time")
    metadata$latest_report_at_utc <- latest
    jsonlite::write_json(metadata, candidate_metadata, auto_unbox = TRUE, pretty = TRUE)
    had_raw <- file.exists(path); had_metadata <- file.exists(metadata_path)
    if (had_raw && !file.copy(path, backup)) stop("Unable to preserve accepted archive before replacement")
    if (had_metadata && !file.copy(metadata_path, backup_metadata)) stop("Unable to preserve accepted metadata before replacement")
    if (!file.rename(candidate, path)) stop("Unable to publish validated current archive")
    if (!file.rename(candidate_metadata, metadata_path)) {
      if (had_raw) file.copy(backup, path, overwrite = TRUE) else unlink(path)
      if (had_metadata) file.copy(backup_metadata, metadata_path, overwrite = TRUE)
      stop("Unable to publish current metadata; previous cache restored")
    }
    age <- as.numeric(difftime(now, availability_utc(latest), units = "hours"))
    reason <- if (age > 24) sprintf("Validated cache updated; latest actual report is %.1fh old and stale", age) else
      sprintf("Validated cache updated; latest actual report is %.1fh old; fixed-cutoff coverage still required", age)
    record$outcome <- "validated_cache_saved"; record$latest_report_at_utc <- latest
    # The attempt was already durably recorded before the request. A final
    # outcome-log failure must not relabel a successfully validated cache save.
    tryCatch(save_ledger(record), error = function(e) NULL)
    result(TRUE, TRUE, reason, metadata)
  }, error = function(e) {
    record$outcome <- "failed_previous_cache_retained"; record$error <- conditionMessage(e)
    tryCatch(save_ledger(record), error = function(e) NULL)
    result(TRUE, FALSE, paste("Current archive refresh failed; previous cache retained:", conditionMessage(e)), previous)
  })
  outcome
}

basketball_current_availability <- function(game, players, as_of = Sys.time(),
    cache_dir = "data/cache/availability_history", max_retrieval_age_hours = 24,
    refresh = TRUE, fetch = basketball_fetch_availability_rds) {
  refresh_result <- NULL
  actual_report_at_utc <- NA_character_; actual_report_age_hours <- NA_real_
  unavailable <- function(reason) list(ready = FALSE, reason = reason, tier = "core",
    snapshot = NULL, refresh = refresh_result, latest_report_at_utc = actual_report_at_utc,
    report_age_hours = actual_report_age_hours, original_publication_availability_verified = FALSE)
  if (nrow(game) != 1L || !all(c("season", "tipoff_utc") %in% names(game)))
    return(unavailable("One scheduled fixture is required"))
  now <- as.POSIXct(as_of, tz = "UTC")
  tip <- availability_utc(game$tipoff_utc)
  cutoff <- tip - 120 * 60
  if (is.na(now) || is.na(tip)) return(unavailable("Unknown prediction or scheduled tipoff time"))
  if (now < cutoff) return(unavailable("Fixed injury issuance time has not arrived; use core tier"))
  if (now >= tip) return(unavailable("Scheduled tipoff has passed; no pregame injury tier"))
  refresh_result <- if (isTRUE(refresh)) tryCatch(basketball_refresh_current_availability(game,
    now = now, fetch = fetch, cache_dir = cache_dir), error = function(e)
      list(attempted = FALSE, updated = FALSE, reason = paste("Refresh unavailable:", conditionMessage(e)))) else
    list(attempted = FALSE, reason = "Refresh disabled")
  ending <- as.integer(game$season) + 1L
  path <- file.path(cache_dir, sprintf("injury_report_%d.rds", ending))
  metadata_path <- sub("\\.rds$", ".metadata.json", path)
  if (!all(file.exists(c(path, metadata_path)))) return(unavailable("No audited current archive cache"))
  tryCatch({
    metadata <- jsonlite::read_json(metadata_path, simplifyVector = TRUE)
    expected_url <- sprintf("https://github.com/sportsdataverse/sportsdataverse-data/releases/download/nba_stats_injury_report/injury_report_%d.rds", ending)
    if (!identical(metadata$source_url, expected_url)) stop("Current archive source identity mismatch")
    hash <- system2("shasum", c("-a", "256", shQuote(path)), stdout = TRUE)
    if (!length(hash) || !identical(substr(hash[1], 1, 64), metadata$sha256)) stop("Current archive hash mismatch")
    retrieved <- as.POSIXct(substr(metadata$retrieved_at_utc, 1, 19), format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
    age <- as.numeric(difftime(now, retrieved, units = "hours"))
    archive <- normalize_availability_archive(readRDS(path), ending, metadata)
    actual_report_at_utc <- max(archive$report_at_utc)
    actual_report_age_hours <- as.numeric(difftime(now, availability_utc(actual_report_at_utc), units = "hours"))
    if (!is.finite(actual_report_age_hours) || actual_report_age_hours < 0) stop("Current archive's latest actual report is future-dated")
    if (actual_report_age_hours > 24) stop(sprintf("Current archive's latest actual report is %.1fh old and stale", actual_report_age_hours))
    if (!is.finite(age) || age < 0 || age > max_retrieval_age_hours) stop("Current archive retrieval is future-dated or stale")
    snap <- availability_for_game(archive, game, index_availability_players(players))
    if (!snap$coverage_ready || !snap$player_mapping_ready) stop("Current fixed-cutoff report coverage or earlier player mapping is unresolved")
    list(ready = TRUE, reason = "Fresh cached public archive at fixed issuance; conditional and retrospective source limitations remain",
      tier = "conditional_injury", snapshot = snap, refresh = refresh_result, source_url = metadata$source_url,
      source_sha256 = metadata$sha256, retrieved_at_utc = metadata$retrieved_at_utc,
      latest_report_at_utc = actual_report_at_utc, report_age_hours = actual_report_age_hours,
      original_publication_availability_verified = FALSE)
  }, error = function(e) unavailable(conditionMessage(e)))
}
