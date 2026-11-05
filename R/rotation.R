# Experimental game-level player associations. Never changes the primary model.
rotation_value <- function(x, fallback = NA_character_) {
  if (length(x) == 1L && !is.na(x)) as.character(x) else fallback
}

rotation_not_ready <- function(reason, ...) list(ready = FALSE, reason = reason, ...)

rotation_name <- function(x) {
  # Exact transliterated name and team only: no approximate/fuzzy identity joins.
  x <- iconv(as.character(x), from = "UTF-8", to = "ASCII//TRANSLIT")
  trimws(gsub(" +", " ", gsub("[^a-z0-9 ]", "", tolower(x))))
}

rotation_minutes <- function(x) {
  if (length(x) != 1L || is.na(x)) return(NA_real_)
  x <- as.character(x)
  if (grepl("^[0-9]+:[0-5][0-9]$", x)) {
    z <- as.numeric(strsplit(x, ":", fixed = TRUE)[[1]])
    return(z[1] + z[2] / 60)
  }
  if (!grepl("^[0-9]+(\\.[0-9]+)?$", x)) return(NA_real_)
  as.numeric(x)
}

normalize_rotation_summary <- function(payload, expected_game = NULL) {
  h <- payload$header
  id <- rotation_value(h$id)
  if (is.na(id) || !grepl("^[0-9]+$", id)) stop("Missing ESPN game identity")
  if (!is.null(expected_game) && id != as.character(expected_game)) stop("Wrong ESPN game identity")
  if (length(h$competitions) != 1L) stop("Expected one game competition")
  competition <- h$competitions[[1]]
  if (!isTRUE(competition$status$type$completed)) stop("Box score is not final")
  if (!is.logical(competition$neutralSite) || length(competition$neutralSite) != 1L ||
      is.na(competition$neutralSite)) stop("Unknown source venue flag")
  date <- as.POSIXct(rotation_value(competition$date), format = "%Y-%m-%dT%H:%M", tz = "UTC")
  if (is.na(date)) stop("Missing game date")
  game_date <- format(date, "%Y-%m-%d", tz = "America/New_York")
  competitors <- competition$competitors
  if (length(competitors) != 2L) stop("Expected two competitors")
  side <- function(which) {
    z <- Filter(function(v) identical(v$homeAway, which), competitors)
    if (length(z) != 1L) stop("Invalid competitor side")
    z[[1]]
  }
  home <- side("home"); away <- side("away")
  hid <- rotation_value(home$team$id); aid <- rotation_value(away$team$id)
  hs <- suppressWarnings(as.numeric(rotation_value(home$score)))
  as <- suppressWarnings(as.numeric(rotation_value(away$score)))
  if (is.na(hid) || is.na(aid) || hid == aid || !all(is.finite(c(hs, as)))) stop("Invalid team or score")
  detail <- rotation_value(competition$status$type$detail)
  period <- if (identical(detail, "Final")) 4L else if (identical(detail, "Final/OT")) 5L else
    if (!is.na(detail) && grepl("^Final/[2-8]OT$", detail))
      4L + as.integer(sub("^Final/([2-8])OT$", "\\1", detail)) else NA_integer_
  if (!is.finite(period) || period < 4L || period > 12L) stop("Unknown completed-game period")
  expected_total <- 240 + 25 * (period - 4L)
  groups <- payload$boxscore$players
  if (length(groups) != 2L) stop("Missing player box-score groups")
  result <- lapply(groups, function(group) {
    team <- rotation_value(group$team$id)
    if (!team %in% c(hid, aid)) stop("Player team does not match game")
    if (length(group$statistics) != 1L) stop("Invalid statistics groups")
    s <- group$statistics[[1]]
    keys <- unlist(s$keys, use.names = FALSE)
    minute_index <- which(keys == "minutes")
    if (length(minute_index) != 1L || !length(s$athletes)) stop("Missing minutes key or players")
    rows <- lapply(s$athletes, function(a) {
      pid <- rotation_value(a$athlete$id)
      name <- rotation_value(a$athlete$displayName)
      dnp <- a$didNotPlay
      if (!is.logical(dnp) || length(dnp) != 1L || is.na(dnp)) stop("Missing DNP indicator")
      minute <- if (dnp) 0 else if (length(a$stats) >= minute_index)
        rotation_minutes(a$stats[[minute_index]]) else NA_real_
      if (is.na(pid) || !grepl("^[0-9]+$", pid) || is.na(name) || !nzchar(name) ||
          !is.finite(minute) || minute < 0 || minute > expected_total / 5 + 0.6) stop("Malformed player minutes or identity")
      data.frame(game_id = id, game_date = game_date, season = as.integer(h$season$year) - 1L,
        team_id = team, team_abbreviation = rotation_value(group$team$abbreviation),
        player_id = pid, name = name, position = rotation_value(a$athlete$position$abbreviation),
        minutes_raw = minute, did_not_play = dnp, stringsAsFactors = FALSE)
    })
    rows <- do.call(rbind, rows)
    if (anyDuplicated(rows$player_id)) stop("Duplicate player in a team box score")
    total <- sum(rows$minutes_raw)
    if (total <= 0 || abs(total - expected_total) > max(3, nrow(rows) * 0.6)) stop("Unreconciled team minutes")
    # Preserve raw rounded/OT exposure; normalized regulation fractions total 240.
    rows$minutes <- rows$minutes_raw / total * 240
    rows$home_id <- hid; rows$away_id <- aid
    rows$home_score <- hs; rows$away_score <- as
    rows$margin <- hs - as
    rows$venue <- if (competition$neutralSite) 0 else 1
    rows$period <- period
    rows
  })
  out <- do.call(rbind, result)
  if (length(unique(out$team_id)) != 2L || anyNA(out$season)) stop("Incomplete team identities")
  out
}

validate_rotation_box_index <- function(parsed, game) {
  if (nrow(game) != 1L || !is.logical(game$neutral_site) || length(game$neutral_site) != 1L ||
      is.na(game$neutral_site)) stop("Game index has unknown venue flag")
  home_score <- suppressWarnings(as.numeric(game$home_score))
  away_score <- suppressWarnings(as.numeric(game$away_score))
  if (length(home_score) != 1L || length(away_score) != 1L || !all(is.finite(c(home_score, away_score))))
    stop("Game index has unknown final scores")
  if (any(parsed$game_date != as.character(game$game_date)) || any(parsed$season != game$season))
    stop("Box-score/index date or season mismatch")
  if (anyNA(c(game$home_id, game$away_id)) ||
      any(parsed$home_id != as.character(game$home_id)) || any(parsed$away_id != as.character(game$away_id)))
    stop("Box-score/index home or away team mismatch")
  if (any(parsed$home_score != home_score) || any(parsed$away_score != away_score))
    stop("Box-score/index individual final-score mismatch")
  if (any(parsed$venue != as.integer(!game$neutral_site))) stop("Box-score/index venue mismatch")
  invisible(parsed)
}

fetch_rotation_boxes <- function(games, cutoff_date, cache_dir = "data/cache", fetch = TRUE,
                                 request_limit = 20L) {
  cutoff <- as.Date(cutoff_date)
  if (length(cutoff) != 1L || is.na(cutoff)) stop("One valid cutoff date is required")
  required <- c("game_id", "game_date", "completed", "season", "home_id", "away_id",
    "home_score", "away_score", "neutral_site")
  if (!all(required %in% names(games))) stop("Incomplete game index")
  games <- games[!is.na(games$completed) & games$completed &
      as.Date(games$game_date) < cutoff, , drop = FALSE]
  games <- games[!duplicated(games$game_id), , drop = FALSE]
  dir.create(cache_dir, recursive = TRUE, showWarnings = FALSE)
  boxes <- list(); audits <- list(); requests <- 0L
  for (i in seq_len(nrow(games))) {
    id <- as.character(games$game_id[i])
    if (!grepl("^[0-9]+$", id)) stop("Invalid game ID")
    path <- file.path(cache_dir, paste0("rotation_espn_", id, ".json"))
    source <- paste0("https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=", id)
    parsed <- NULL; reason <- "No valid cached box score"; from_cache <- FALSE
    if (file.exists(path)) {
      parsed <- tryCatch({
        old <- jsonlite::read_json(path, simplifyVector = FALSE)
        x <- if (!is.null(old$payload)) old$payload else old
        z <- normalize_rotation_summary(x, id)
        validate_rotation_box_index(z, games[i, , drop = FALSE])
        z
      }, error = function(e) {reason <<- conditionMessage(e); NULL})
      from_cache <- !is.null(parsed)
    }
    if (is.null(parsed) && fetch && requests < request_limit) {
      requests <- requests + 1L
      parsed <- tryCatch({
        payload <- httr2::request(source) |> httr2::req_timeout(20) |>
          httr2::req_perform() |> httr2::resp_body_json(simplifyVector = FALSE)
        z <- normalize_rotation_summary(payload, id)
        validate_rotation_box_index(z, games[i, , drop = FALSE])
        envelope <- list(retrieved_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
          source_url = source, payload = payload)
        temp <- tempfile(pattern = "rotation_", tmpdir = cache_dir)
        jsonlite::write_json(envelope, temp, auto_unbox = TRUE)
        if (!file.rename(temp, path)) stop("Could not save box score cache")
        z
      }, error = function(e) {reason <<- conditionMessage(e); NULL})
    }
    if (!is.null(parsed)) boxes[[length(boxes) + 1L]] <- parsed
    audits[[i]] <- data.frame(game_id = id, ready = !is.null(parsed), cached = from_cache,
      reason = if (is.null(parsed)) reason else "ok", stringsAsFactors = FALSE)
  }
  list(players = if (length(boxes)) do.call(rbind, boxes) else data.frame(),
    audit = if (length(audits)) do.call(rbind, audits) else data.frame(), requests = requests)
}

rotation_model_matrix <- function(players, ids) {
  games <- unique(players[c("game_id", "game_date", "margin", "venue")])
  games <- games[order(games$game_date, games$game_id), , drop = FALSE]
  x <- matrix(0, nrow(games), length(ids) + 1L,
    dimnames = list(games$game_id, c("venue", ids)))
  x[, 1] <- games$venue
  for (i in seq_len(nrow(players))) {
    p <- players[i, ]
    col <- match(p$player_id, ids)
    if (is.na(col) && p$minutes > 0) stop("Unseen positive-minute player")
    if (!is.na(col)) x[match(p$game_id, games$game_id), col + 1L] <-
      x[match(p$game_id, games$game_id), col + 1L] + p$minutes / 48 * ifelse(p$team_id == p$home_id, 1, -1)
  }
  list(x = x, games = games)
}

fit_rotation_model <- function(players, penalty = 100) {
  if (!nrow(players) || length(unique(players$game_id)) < 100L) stop("At least 100 reconciled games required for the exploratory fit")
  if (any(!is.finite(players$minutes)) || any(players$minutes < 0)) stop("Invalid training minutes")
  ids <- sort(unique(players$player_id[players$minutes > 0]))
  design <- rotation_model_matrix(players, ids)
  regularizer <- diag(c(0, rep(penalty, length(ids))))
  b <- as.numeric(solve(crossprod(design$x) + regularizer, crossprod(design$x, design$games$margin)))
  names(b) <- colnames(design$x)
  identities <- unique(players[c("player_id", "name", "position", "team_id")])
  latest <- players[order(players$game_date, players$game_id), ]
  latest <- latest[!duplicated(latest$player_id, fromLast = TRUE), c("player_id", "team_id")]
  names(latest)[2] <- "last_team_id"
  effects <- merge(data.frame(player_id = ids, effect = unname(b[-1]), stringsAsFactors = FALSE), latest, by = "player_id", all.x = TRUE)
  model <- list(version = 1L, kind = "experimental_game_level_rotation_association",
    unit = "margin_points_per_48", penalty = penalty, venue = unname(b[1]), effects = effects,
    identities = identities, fitted_games = nrow(design$x), trained_through = max(players$game_date),
    fitted_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
    baseline_home_margin = mean(design$games$margin), history_window = 5L)
  validate_rotation_model(model)
  model
}

validate_rotation_model <- function(model) {
  if (!is.list(model) || !identical(model$kind, "experimental_game_level_rotation_association") ||
      !identical(model$unit, "margin_points_per_48") || !is.data.frame(model$effects) ||
      !all(c("player_id", "effect", "last_team_id") %in% names(model$effects)) ||
      anyDuplicated(model$effects$player_id) || anyNA(model$effects$player_id) ||
      any(!is.finite(model$effects$effect)) || length(model$venue) != 1L ||
      !is.finite(model$venue) || is.na(as.Date(model$trained_through))) stop("Invalid rotation model")
  invisible(model)
}

rotation_identity_files <- c("R/rotation.R", "scripts/rotation_pilot.R", "data/rotation_design.json", "data/history.csv")

rotation_hash <- function(path) {
  if (length(path) != 1L || !file.exists(path)) stop("Rotation integrity file is missing: ", path)
  unname(tools::md5sum(path))
}

seal_rotation_artifacts <- function(model, benchmark, model_path = "data/rotation_model.rds",
                                    benchmark_path = "data/rotation_benchmark.json") {
  validate_rotation_model(model)
  identities <- as.list(stats::setNames(vapply(rotation_identity_files, rotation_hash, character(1)), rotation_identity_files))
  model$identities <- identities
  benchmark$identities <- identities
  saveRDS(model, model_path)
  benchmark$artifact <- list(path = model_path, md5 = rotation_hash(model_path),
    kind = model$kind, unit = model$unit, version = model$version,
    fitted_games = model$fitted_games, trained_through = model$trained_through)
  jsonlite::write_json(benchmark, benchmark_path, auto_unbox = TRUE, pretty = TRUE, na = "null", digits = 12)
  invisible(model)
}

read_rotation_model <- function(path = "data/rotation_model.rds",
                                 benchmark_path = "data/rotation_benchmark.json") {
  benchmark <- jsonlite::read_json(benchmark_path, simplifyVector = FALSE)
  required <- c("version", "exploratory", "requested_games", "valid_games", "fit_games",
    "prior_five_minutes", "actual_minutes_oracle", "identities", "artifact")
  if (!is.list(benchmark) || !all(required %in% names(benchmark)) ||
      !isTRUE(benchmark$exploratory) || !is.list(benchmark$identities) ||
      !setequal(names(benchmark$identities), rotation_identity_files) ||
      !is.list(benchmark$artifact) || !all(c("md5", "kind", "unit", "version", "fitted_games", "trained_through") %in% names(benchmark$artifact)))
    stop("Rotation benchmark integrity metadata is incomplete")
  if (!identical(rotation_hash(path), benchmark$artifact$md5)) stop("Rotation model artifact hash mismatch")
  model <- readRDS(path)
  validate_rotation_model(model)
  if (!identical(model$identities, benchmark$identities)) stop("Rotation model identity manifest mismatch")
  for (file in rotation_identity_files) {
    expected <- benchmark$identities[[file]]
    if (!is.character(expected) || length(expected) != 1L || !identical(rotation_hash(file), expected))
      stop("Rotation source/config/input hash mismatch: ", file)
  }
  artifact <- benchmark$artifact
  if (!identical(model$kind, artifact$kind) || !identical(model$unit, artifact$unit) ||
      as.integer(model$version) != as.integer(artifact$version) ||
      as.integer(model$fitted_games) != as.integer(artifact$fitted_games) ||
      !identical(model$trained_through, artifact$trained_through) ||
      as.integer(model$fitted_games) != as.integer(benchmark$valid_games))
    stop("Rotation model artifact metadata mismatch")
  model
}

fetch_rotation_roster <- function(team_id, cache_dir = "data/cache", fetch = TRUE,
                                  as_of = Sys.time(), max_age_hours = 24) {
  team_id <- as.character(team_id)
  if (length(team_id) != 1L || !grepl("^[0-9]+$", team_id)) stop("Invalid ESPN team ID")
  path <- file.path(cache_dir, paste0("rotation_roster_", team_id, ".json"))
  source <- paste0("https://site.api.espn.com/apis/site/v2/sports/basketball/nba/teams/", team_id, "/roster")
  normalize <- function(envelope) {
    p <- envelope$payload
    if (!identical(rotation_value(p$team$id), team_id) || !length(p$athletes)) stop("Incomplete ESPN current roster")
    roster <- do.call(rbind, lapply(p$athletes, function(a) data.frame(
      player_id = rotation_value(a$id), name = rotation_value(a$displayName),
      position = rotation_value(a$position$abbreviation), team_id = team_id,
      team_abbreviation = rotation_value(p$team$abbreviation), stringsAsFactors = FALSE)))
    if (anyNA(roster) || anyDuplicated(roster$player_id)) stop("Ambiguous ESPN current roster")
    retrieved <- as.POSIXct(envelope$retrieved_at, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
    age <- as.numeric(difftime(as_of, retrieved, units = "hours"))
    if (length(age) != 1L || is.na(age) || age < 0 || age > max_age_hours) stop("Current roster snapshot is stale or undated")
    list(ready = TRUE, reason = "Current ESPN roster; historical membership not implied", roster = roster,
      retrieved_at = envelope$retrieved_at, source_url = source,
      source_timestamp = rotation_value(p$timestamp), season = p$season)
  }
  cached <- if (file.exists(path)) tryCatch(normalize(jsonlite::read_json(path)), error = function(e) NULL) else NULL
  if (!is.null(cached)) return(cached)
  if (!fetch) return(rotation_not_ready("No fresh current ESPN roster cache"))
  tryCatch({
    p <- httr2::request(source) |> httr2::req_timeout(20) |>
      httr2::req_perform() |> httr2::resp_body_json(simplifyVector = FALSE)
    envelope <- list(payload = p, retrieved_at = format(as_of, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), source_url = source)
    result <- normalize(envelope)
    dir.create(cache_dir, recursive = TRUE, showWarnings = FALSE)
    temp <- tempfile(pattern = "rotation_roster_", tmpdir = cache_dir)
    jsonlite::write_json(envelope, temp, auto_unbox = TRUE)
    if (!file.rename(temp, path)) stop("Could not save current roster cache")
    result
  }, error = function(e) rotation_not_ready(conditionMessage(e)))
}

recent_rotation_minutes <- function(boxes, team_id, cutoff_date, roster, window = 5L,
                                    season = NULL, expected_games = NULL) {
  if (is.list(boxes) && !is.data.frame(boxes)) boxes <- boxes$players
  required <- c("player_id", "name", "position", "team_id")
  if (!is.data.frame(roster) || !nrow(roster) || !all(required %in% names(roster)) ||
      anyNA(roster[required]) || anyDuplicated(roster$player_id) ||
      any(as.character(roster$team_id) != as.character(team_id))) return(rotation_not_ready("Missing or ambiguous current ESPN roster"))
  cutoff <- as.Date(cutoff_date)
  if (length(cutoff) != 1L || is.na(cutoff)) return(rotation_not_ready("Invalid forecast date"))
  if (!nrow(boxes) || !all(c("team_id", "game_date", "season", "game_id", "minutes", "player_id") %in% names(boxes)))
    return(rotation_not_ready("No usable earlier player boxes"))
  b <- boxes[boxes$team_id == as.character(team_id) & as.Date(boxes$game_date) < cutoff, ]
  if (!is.null(season)) b <- b[b$season == season, ]
  game_index <- unique(b[c("game_id", "game_date")])
  game_index <- game_index[order(game_index$game_date, game_index$game_id, decreasing = TRUE), ]
  if (nrow(game_index) < window) return(rotation_not_ready("Fewer than five earlier same-season team boxes"))
  selected <- head(game_index$game_id, window)
  if (!is.null(expected_games)) {
    e <- expected_games[(expected_games$home_id == team_id | expected_games$away_id == team_id) &
      as.Date(expected_games$game_date) < cutoff & expected_games$completed, ]
    if (!is.null(season)) e <- e[e$season == season, ]
    e <- e[order(e$game_date, e$game_id, decreasing = TRUE), ]
    if (nrow(e) < window || !setequal(selected, head(as.character(e$game_id), window)))
      return(rotation_not_ready("A required recent team box is missing"))
  }
  b <- b[b$game_id %in% selected, ]
  if (any(b$minutes > 0 & !b$player_id %in% roster$player_id))
    return(rotation_not_ready("Recent minutes include a player outside the supplied current roster; roster-change allocation unknown"))
  r <- roster
  r$minutes <- vapply(as.character(r$player_id), function(id) sum(b$minutes[b$player_id == id]) / window, numeric(1))
  if (abs(sum(r$minutes) - 240) > 1e-6 || any(r$minutes < 0 | r$minutes > 48 + 1e-6))
    return(rotation_not_ready("Incomplete baseline rotation minutes"))
  list(ready = TRUE, reason = "Prior five-game observed rotation, not a confirmed lineup", rotation = r,
    games = selected, through = max(b$game_date), provenance = "ESPN IDs; strictly earlier dates; normalized regulation minutes; zeros included for absences")
}

map_rotation_statuses <- function(roster, injuries, team_abbreviation = NULL) {
  if (!all(c("player_id", "name", "team_id") %in% names(roster))) stop("Incomplete ESPN roster")
  if (!all(c("name", "team", "status") %in% names(injuries))) stop("Injury rows need name, team, status")
  roster$key <- paste(rotation_name(roster$name), as.character(roster$team_id), sep = "|")
  injury_team <- as.character(injuries$team)
  if (!is.null(team_abbreviation)) injury_team[injury_team == team_abbreviation] <- unique(as.character(roster$team_id))
  keys <- paste(rotation_name(injuries$name), injury_team, sep = "|")
  out <- injuries
  out$player_id <- NA_character_
  out$mapping <- "unmatched exact normalized name and team"
  for (i in seq_len(nrow(out))) {
    if (is.na(keys[i]) || is.na(injuries$name[i]) || !nzchar(rotation_name(injuries$name[i])) ||
        is.na(injury_team[i]) || !nzchar(injury_team[i])) next
    hits <- which(roster$key == keys[i])
    duplicate_count <- sum(keys == keys[i], na.rm = TRUE)
    if (length(hits) == 1L && duplicate_count == 1L) {
      out$player_id[i] <- as.character(roster$player_id[hits])
      out$mapping[i] <- "unique exact normalized name + team; ESPN roster ID"
    } else if (length(hits) > 1L || duplicate_count > 1L) out$mapping[i] <- "ambiguous identity or duplicate reports"
  }
  out
}

rotation_delta <- function(baseline, projected, effects) {
  need <- c("player_id", "minutes")
  if (!all(need %in% names(baseline)) || !all(need %in% names(projected)) ||
      anyNA(baseline[need]) || anyNA(projected[need]) || anyDuplicated(baseline$player_id) ||
      anyDuplicated(projected$player_id) || !setequal(baseline$player_id, projected$player_id))
    return(rotation_not_ready("Incomplete or mismatched rotation identities"))
  if (any(!is.finite(c(baseline$minutes, projected$minutes))) ||
      any(c(baseline$minutes, projected$minutes) < 0 | c(baseline$minutes, projected$minutes) > 48 + 1e-8) ||
      abs(sum(baseline$minutes) - 240) > 1e-6 || abs(sum(projected$minutes) - 240) > 1e-6)
    return(rotation_not_ready("Both rotations must total 240 minutes with player minutes between zero and 48"))
  if (!all(c("player_id", "effect") %in% names(effects)) || anyDuplicated(effects$player_id))
    return(rotation_not_ready("Invalid player effects"))
  z <- baseline
  z$projected_minutes <- projected$minutes[match(z$player_id, projected$player_id)]
  z$minute_change <- z$projected_minutes - z$minutes
  z$effect <- effects$effect[match(z$player_id, effects$player_id)]
  active <- z$minutes > 0 | z$projected_minutes > 0
  if (any(!is.finite(z$effect[active]))) return(rotation_not_ready("A positive-minute player has no fitted impact"))
  z$contribution <- 0
  z$contribution[active] <- z$minute_change[active] * z$effect[active] / 48
  list(ready = TRUE, reason = "Experimental conditional rotation association; primary probability unchanged",
    delta_margin = sum(z$contribution), unit = "margin_points_per_48", rotation = z,
    no_probability_conversion = TRUE)
}

rotation_role <- function(x) {
  if (length(x) != 1L || is.na(x)) return(character())
  unique(strsplit(gsub("[^GFC]", "", toupper(x)), "")[[1]])
}

project_rotation <- function(rotation, statuses, model, as_of = Sys.time(),
                             max_status_age_hours = 24, uncertain_scenario = FALSE,
                             conditional_snapshot = FALSE) {
  validate_rotation_model(model)
  r <- rotation
  if (!all(c("player_id", "minutes", "position", "team_id") %in% names(r)))
    return(rotation_not_ready("Incomplete baseline roster or minutes"))
  if (as.Date(model$trained_through) >= as.Date(as_of, tz = "America/New_York"))
    return(rotation_not_ready("Impact fit is not strictly earlier than forecast date"))
  if (anyNA(r[c("player_id", "minutes", "position", "team_id")]) || anyDuplicated(r$player_id) ||
      any(!is.finite(r$minutes)) || any(r$minutes < 0 | r$minutes > 48 + 1e-8) ||
      abs(sum(r$minutes) - 240) > 1e-6)
    return(rotation_not_ready("Baseline must have unique identities and 240 finite minutes, each between zero and 48"))
  if (!all(c("player_id", "status", "reported_at") %in% names(statuses)))
    return(rotation_not_ready("Availability has no verified report timestamps"))
  if (anyNA(statuses$player_id) || anyDuplicated(statuses$player_id) || any(!statuses$player_id %in% r$player_id))
    return(rotation_not_ready("Unmatched or ambiguous availability identity"))
  report_time <- as.POSIXct(statuses$reported_at, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
  age <- as.numeric(difftime(as_of, report_time, units = "hours"))
  if (any(!is.na(age) & (age < 0 | age > max_status_age_hours)))
    return(rotation_not_ready("Availability report is future-dated or stale"))
  unknown_report <- anyNA(age)
  if (unknown_report && !conditional_snapshot)
    return(rotation_not_ready("Availability report time is missing; only an explicit conditional snapshot scenario can proceed"))
  if (conditional_snapshot) {
    if (!"retrieved_at" %in% names(statuses)) return(rotation_not_ready("Conditional source snapshot needs a retrieval timestamp"))
    retrieval <- as.POSIXct(statuses$retrieved_at, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
    retrieval_age <- as.numeric(difftime(as_of, retrieval, units = "hours"))
    if (anyNA(retrieval_age) || any(retrieval_age < 0 | retrieval_age > max_status_age_hours))
      return(rotation_not_ready("Conditional source snapshot is stale or undated"))
  }
  status <- tolower(trimws(as.character(statuses$status)))
  if (any(!status %in% c("out", "ir", "available", "probable", "questionable", "doubtful", "dtd")))
    return(rotation_not_ready("Unknown availability status"))
  uncertain <- statuses$player_id[status %in% c("probable", "questionable", "doubtful", "dtd")]
  if (length(uncertain) && !uncertain_scenario)
    return(rotation_not_ready("Uncertain participation: choose an explicitly conditional scenario"))
  # Unlisted roster members are assumptions in this scenario, never confirmed healthy.
  out_ids <- statuses$player_id[status %in% c("out", "ir")]
  projected <- r
  projected$minutes[projected$player_id %in% out_ids] <- 0
  allocations <- list()
  for (id in out_ids) {
    lost <- r$minutes[match(id, r$player_id)]
    if (lost <= 1e-8) next
    role <- rotation_role(r$position[match(id, r$player_id)])
    compatible <- vapply(r$position, function(x) length(intersect(role, rotation_role(x))) > 0, logical(1))
    eligible <- which(compatible & !r$player_id %in% out_ids & r$minutes > 0 & projected$minutes < 48 - 1e-8)
    if (!length(eligible)) return(rotation_not_ready("No observed role-compatible replacement minutes"))
    while (lost > 1e-8) {
      eligible <- eligible[projected$minutes[eligible] < 48 - 1e-8]
      if (!length(eligible)) return(rotation_not_ready("Role-compatible replacements cannot absorb vacated minutes"))
      weights <- r$minutes[eligible] / sum(r$minutes[eligible])
      gains <- pmin(lost * weights, 48 - projected$minutes[eligible])
      if (sum(gains) < 1e-8) return(rotation_not_ready("Replacement allocation cannot conserve minutes"))
      for (j in seq_along(eligible)) if (gains[j] > 1e-8) {
        k <- eligible[j]
        allocations[[length(allocations) + 1L]] <- data.frame(from_player_id = id,
          to_player_id = as.character(r$player_id[k]), minutes = gains[j],
          method = "shared G/F/C role; prior-five-game minute weights; 48-minute cap; inferred, not confirmed")
      }
      projected$minutes[eligible] <- projected$minutes[eligible] + gains
      lost <- lost - sum(gains)
    }
  }
  answer <- rotation_delta(r, projected, model$effects)
  # Minutes remain useful when a numerical player effect is unsupported.
  if (!answer$ready) {
    answer$rotation <- r
    answer$rotation$projected_minutes <- projected$minutes
    answer$rotation$minute_change <- projected$minutes - r$minutes
    answer$rotation$effect <- model$effects$effect[match(r$player_id, model$effects$player_id)]
  }
  impacts <- model$effects[match(r$player_id, model$effects$player_id), ]
  active <- r$minutes > 0 | projected$minutes > 0
  transported <- is.finite(impacts$effect) & (is.na(impacts$last_team_id) | impacts$last_team_id != r$team_id)
  if (any(active & transported)) {
    answer$ready <- FALSE
    answer$reason <- "Player/team changed since impact fit; transported impact unsupported"
    answer$delta_margin <- NULL
    answer$rotation$contribution <- NULL
  }
  answer$allocations <- if (length(allocations)) do.call(rbind, allocations) else
    data.frame(from_player_id = character(), to_player_id = character(), minutes = numeric(), method = character())
  answer$scenario <- if (length(uncertain)) "If all uncertain and unlisted players are available for the projected minutes" else
    "If all unlisted players are available for the projected minutes"
  if (conditional_snapshot) answer$scenario <- paste("If these cached reported absences hold;", answer$scenario)
  answer$publication_time_unknown <- unknown_report
  answer$conditional_snapshot <- conditional_snapshot
  answer$availability_complete <- FALSE
  answer
}
