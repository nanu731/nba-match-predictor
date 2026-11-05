# Public ESPN summaries, retrieved retrospectively; never archived pregame inputs.
if (!exists("rotation_minutes", mode = "function")) source("R/rotation.R")
basketball_value <- function(x) {
  if (is.atomic(x) && length(x) == 1L && !is.na(x)) as.character(x) else NA_character_
}

basketball_http <- function(source, attempts = 2L) {
  httr2::request(source) |> httr2::req_timeout(20) |>
    httr2::req_retry(max_tries = attempts, max_seconds = 45) |> httr2::req_perform() |>
    httr2::resp_body_json(simplifyVector = FALSE)
}

basketball_raw <- function(game_id, cache_dir = "data/cache", fetch = TRUE,
                           fresh = FALSE, validate = NULL, request = basketball_http) {
  id <- basketball_value(game_id)
  if (is.na(id) || !grepl("^[0-9]+$", id)) stop("Invalid ESPN game ID")
  source <- paste0("https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=", id)
  paths <- file.path(cache_dir, paste0(c("basketball_espn_", "rotation_espn_"), id, ".json"))
  check <- function(envelope) {
    payload <- if (!is.null(envelope$payload)) envelope$payload else envelope
    if (!identical(basketball_value(payload$header$id), id) ||
        length(payload$header$competitions) != 1L ||
        !isTRUE(payload$header$competitions[[1]]$status$type$completed)) stop("Wrong or nonfinal summary")
    if (!is.null(validate)) validate(payload)
    list(payload = payload, retrieved_at = basketball_value(envelope$retrieved_at), source_url = source)
  }
  for (path in if (fresh) character() else paths[file.exists(paths)]) {
    cached <- tryCatch(check(jsonlite::read_json(path)), error = function(e) NULL)
    if (!is.null(cached)) return(c(cached, list(cache_path = path, cached = TRUE)))
  }
  if (!fetch) stop("No usable cached summary")
  envelope <- list(payload = request(source, attempts = if (fresh) 1L else 2L),
    retrieved_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), source_url = source)
  # Full summaries contain large unrelated play-by-play and current aggregates.
  envelope$payload <- envelope$payload[intersect(c("header", "boxscore", "gameInfo", "meta"), names(envelope$payload))]
  result <- check(envelope)
  dir.create(cache_dir, recursive = TRUE, showWarnings = FALSE)
  temporary <- tempfile("basketball_", tmpdir = cache_dir)
  on.exit(unlink(temporary))
  jsonlite::write_json(envelope, temporary, auto_unbox = TRUE, null = "null", digits = NA)
  if (!file.rename(temporary, paths[1])) stop("Could not save summary cache")
  c(result, list(cache_path = paths[1], cached = FALSE))
}

basketball_count <- function(x, label) {
  text <- basketball_value(x)
  if (is.na(text) || !grepl("^[0-9]+$", text)) stop("Missing or invalid ", label)
  value <- as.numeric(text)
  if (!is.finite(value)) stop("Nonfinite ", label)
  value
}

basketball_pair <- function(x, label) {
  text <- basketball_value(x)
  if (is.na(text) || !grepl("^[0-9]+-[0-9]+$", text)) stop("Missing or invalid ", label)
  values <- as.numeric(strsplit(text, "-", fixed = TRUE)[[1]])
  if (any(!is.finite(values)) || values[1] > values[2]) stop("Unreconciled ", label)
  values
}

normalize_basketball_teams <- function(payload, expected_game = NULL) {
  header <- payload$header
  id <- basketball_value(header$id)
  if (is.na(id) || !grepl("^[0-9]+$", id)) stop("Missing game identity")
  if (length(header$competitions) != 1L) stop("Expected one competition")
  competition <- header$competitions[[1]]
  if (!isTRUE(competition$status$type$completed) ||
      !identical(competition$status$type$name, "STATUS_FINAL")) stop("Summary is not final")
  neutral <- competition$neutralSite
  if (!is.logical(neutral) || length(neutral) != 1L || is.na(neutral)) stop("Unknown explicit venue")
  tipoff <- as.POSIXct(basketball_value(competition$date), format = "%Y-%m-%dT%H:%M", tz = "UTC")
  if (length(tipoff) != 1L || is.na(tipoff)) stop("Invalid tipoff")
  season <- basketball_count(header$season$year, "season") - 1L
  if (basketball_count(header$season$type, "season type") != 2L) stop("Not regular season")
  if (length(competition$competitors) != 2L) stop("Expected two opponents")
  side <- function(which) {
    found <- Filter(function(x) identical(x$homeAway, which), competition$competitors)
    if (length(found) != 1L) stop("Invalid home/away orientation")
    found[[1]]
  }
  home <- side("home"); away <- side("away")
  home_id <- basketball_value(home$team$id); away_id <- basketball_value(away$team$id)
  if (anyNA(c(home_id, away_id)) || home_id == away_id ||
      !all(c(home_id, away_id) %in% as.character(1:30))) stop("Invalid NBA opponents")
  hs <- basketball_count(home$score, "home score"); aws <- basketball_count(away$score, "away score")
  if (hs <= 0 || aws <= 0 || hs == aws) stop("Invalid final scores")
  detail <- basketball_value(competition$status$type$detail)
  period <- if (identical(detail, "Final")) 4L else if (identical(detail, "Final/OT")) 5L else
    if (!is.na(detail) && grepl("^Final/[2-8]OT$", detail))
      4L + as.integer(sub("^Final/([2-8])OT$", "\\1", detail)) else NA_integer_
  if (is.na(period)) stop("Unknown final period/overtime")
  if (!is.null(competition$status$period) && basketball_count(competition$status$period, "period") != period)
    stop("Conflicting final period")
  if (length(payload$boxscore$teams) != 2L) stop("Missing two team boxes")
  optional_location <- function(value) tryCatch({
    text <- basketball_value(value)
    if (!is.na(text) && nzchar(trimws(text))) text else NA_character_
  }, error = function(e) NA_character_)
  teams <- lapply(payload$boxscore$teams, function(group) {
    team <- basketball_value(group$team$id)
    if (is.na(team) || !team %in% c(home_id, away_id)) stop("Wrong team box identity")
    is_home <- team == home_id
    if (!is.null(group$homeAway) && !identical(group$homeAway, if (is_home) "home" else "away"))
      stop("Team box orientation mismatch")
    stat <- function(key, optional = FALSE) {
      found <- Filter(function(x) identical(x$name, key), group$statistics)
      if (optional && !length(found)) return(NA_character_)
      if (length(found) != 1L) stop("Missing or duplicate team stat: ", key)
      basketball_value(found[[1]]$displayValue)
    }
    optional_count <- function(key) tryCatch(basketball_count(stat(key, TRUE), key), error = function(e) NA_real_)
    fg <- basketball_pair(stat("fieldGoalsMade-fieldGoalsAttempted"), "FG")
    threes <- basketball_pair(stat("threePointFieldGoalsMade-threePointFieldGoalsAttempted"), "3PT")
    ft <- basketball_pair(stat("freeThrowsMade-freeThrowsAttempted"), "FT")
    points <- if (is_home) hs else aws
    if (threes[1] > fg[1] || threes[2] > fg[2] || fg[1] - threes[1] > fg[2] - threes[2] ||
        2 * fg[1] + threes[1] + ft[1] != points) stop("Shots do not reconcile to final score")
    oreb <- basketball_count(stat("offensiveRebounds"), "OREB")
    dreb <- basketball_count(stat("defensiveRebounds"), "DREB")
    reb <- optional_count("totalRebounds")
    if (!is.na(reb) && reb != oreb + dreb) stop("Rebounds do not reconcile")
    tov <- basketball_count(stat("totalTurnovers"), "totalTurnovers")
    data.frame(game_id = id, game_date = format(tipoff, "%Y-%m-%d", tz = "America/New_York"),
      tipoff_utc = format(tipoff, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), season = season,
      team_id = team, opponent_id = if (is_home) away_id else home_id,
      home = is_home, home_id = home_id, away_id = away_id, home_score = hs, away_score = aws,
      neutral_site = neutral, venue = as.integer(!neutral), period = period, overtime = period - 4L,
      venue_id = optional_location(payload$gameInfo$venue$id),
      venue_city = optional_location(payload$gameInfo$venue$address$city),
      venue_state = optional_location(payload$gameInfo$venue$address$state),
      points = points, opponent_points = if (is_home) aws else hs,
      fgm = fg[1], fga = fg[2], fg3m = threes[1], fg3a = threes[2], ftm = ft[1], fta = ft[2],
      oreb = oreb, dreb = dreb, turnovers = tov, assists = optional_count("assists"),
      paint_points = optional_count("pointsInPaint"), fastbreak_points = optional_count("fastBreakPoints"))
  })
  teams <- do.call(rbind, teams)
  if (anyDuplicated(teams$team_id)) stop("Duplicate team boxes")
  if (!is.null(expected_game)) {
    if (!is.data.frame(expected_game) || nrow(expected_game) != 1L ||
        as.character(expected_game$game_id) != id) stop("Wrong expected game identity")
    if (("completed" %in% names(expected_game) && !isTRUE(expected_game$completed)) ||
        ("cup_final" %in% names(expected_game) && isTRUE(expected_game$cup_final)) ||
        ("season_type" %in% names(expected_game) && !identical(as.integer(expected_game$season_type), 2L)))
      stop("Indexed game is not eligible completed regular-season data")
    validate_rotation_box_index(teams, expected_game)
    if ("tipoff_utc" %in% names(expected_game) && any(teams$tipoff_utc != expected_game$tipoff_utc))
      stop("Box-score/index tipoff mismatch")
  }
  teams
}

normalize_basketball_players <- function(payload, teams) {
  # Reuse the frozen parser's rounding/OT minute checks without changing its source.
  rows <- normalize_rotation_summary(payload, teams$game_id[1])
  rows$starter <- NA
  rows$fga <- rows$fta <- rows$assists <- rows$turnovers <- NA_real_
  rows$points <- rows$fgm <- rows$fg3m <- rows$fg3a <- rows$ftm <- NA_real_
  for (group in payload$boxscore$players) {
    stats <- group$statistics[[1]]
    keys <- unlist(stats$keys, use.names = FALSE)
    for (athlete in stats$athletes) {
      index <- which(rows$team_id == basketball_value(group$team$id) &
        rows$player_id == basketball_value(athlete$athlete$id))
      if (length(index) != 1L || !is.logical(athlete$starter) ||
          length(athlete$starter) != 1L || is.na(athlete$starter)) stop("Malformed player starter or identity")
      rows$starter[index] <- athlete$starter
      # DNP has observed zero minutes, but no implied injury or zero-filled box stats.
      if (rows$did_not_play[index]) next
      stat <- function(key) {
        position <- which(keys == key)
        if (length(position) != 1L || length(athlete$stats) < position) stop("Missing player stat: ", key)
        athlete$stats[[position]]
      }
      fg <- basketball_pair(stat("fieldGoalsMade-fieldGoalsAttempted"), "player FG")
      three <- basketball_pair(stat("threePointFieldGoalsMade-threePointFieldGoalsAttempted"), "player 3PT")
      ft <- basketball_pair(stat("freeThrowsMade-freeThrowsAttempted"), "player FT")
      points <- basketball_count(stat("points"), "player points")
      if (three[1] > fg[1] || three[2] > fg[2] || fg[1] - three[1] > fg[2] - three[2] ||
          2 * fg[1] + three[1] + ft[1] != points) stop("Unreconciled player scoring")
      rows$fgm[index] <- fg[1]; rows$fga[index] <- fg[2]
      rows$fg3m[index] <- three[1]; rows$fg3a[index] <- three[2]
      rows$ftm[index] <- ft[1]; rows$fta[index] <- ft[2]; rows$points[index] <- points
      rows$assists[index] <- basketball_count(stat("assists"), "player assists")
      rows$turnovers[index] <- basketball_count(stat("turnovers"), "player turnovers")
    }
  }
  if (anyDuplicated(paste(rows$game_id, rows$player_id))) stop("Duplicate player across teams")
  rows$fg3a_reconciled <- NA
  for (i in seq_len(nrow(teams))) {
    p <- rows[rows$team_id == teams$team_id[i] & !rows$did_not_play, ]
    rows$fg3a_reconciled[rows$team_id == teams$team_id[i]] <- sum(p$fg3a) == teams$fg3a[i]
    if (sum(p$points) != teams$points[i] || sum(p$fgm) != teams$fgm[i] ||
        sum(p$fg3m) != teams$fg3m[i] || sum(p$ftm) != teams$ftm[i] ||
        sum(p$fga) != teams$fga[i] || sum(p$fta) != teams$fta[i] ||
        sum(p$turnovers) > teams$turnovers[i]) stop("Player/team scoring, attempt or turnover mismatch for team ",
          teams$team_id[i], ": player/team points ", sum(p$points), "/", teams$points[i],
          ", FGA ", sum(p$fga), "/", teams$fga[i], ", 3PA ", sum(p$fg3a), "/", teams$fg3a[i],
          ", FTA ", sum(p$fta), "/", teams$fta[i], ", turnovers ", sum(p$turnovers), "/", teams$turnovers[i])
  }
  rows
}

normalize_basketball_summary <- function(payload, expected_game = NULL) {
  teams <- normalize_basketball_teams(payload, expected_game)
  player_error <- NULL
  players <- tryCatch(normalize_basketball_players(payload, teams), error = function(e) {
    player_error <<- conditionMessage(e)
    data.frame()
  })
  warnings <- if (nrow(players) && any(!players$fg3a_reconciled))
    paste("Optional player 3PA totals disagree with team source:",
      paste(unique(players$team_id[!players$fg3a_reconciled]), collapse = ", ")) else character()
  list(teams = teams, players = players, player_error = player_error, player_warnings = warnings)
}

fetch_basketball_game <- function(game, cache_dir = "data/cache", fetch = TRUE,
                                  repair_players = FALSE, request = basketball_http) {
  if (!is.data.frame(game) || nrow(game) != 1L) stop("Supply one indexed game")
  raw <- tryCatch(basketball_raw(game$game_id, cache_dir, fetch = FALSE), error = function(e) NULL)
  result <- if (!is.null(raw)) tryCatch(normalize_basketball_summary(raw$payload, game),
    error = function(e) e) else simpleError("No usable cached summary")
  needs_teams <- inherits(result, "error")
  needs_players <- !needs_teams && repair_players && !is.null(result$player_error)
  if (needs_teams || needs_players) {
    if (!fetch && needs_teams) stop(conditionMessage(result))
    if (fetch) {
      candidate <- tryCatch(basketball_raw(game$game_id, cache_dir, fetch = TRUE, fresh = TRUE,
        request = request, validate = function(payload) {
          checked <- normalize_basketball_summary(payload, game)
          if (needs_players && !is.null(checked$player_error)) stop(checked$player_error)
        }), error = function(e) e)
      if (inherits(candidate, "error")) {
        if (needs_teams) stop("Summary reconciliation/repair failed: ", conditionMessage(candidate))
        result$repair_error <- conditionMessage(candidate)
      } else {
        raw <- candidate
        result <- normalize_basketball_summary(raw$payload, game)
      }
    }
  }
  c(result, raw[c("retrieved_at", "source_url", "cache_path", "cached")])
}

basketball_publish <- function(games, downloads = NULL) {
  team_rows <- list(); player_rows <- list(); audit_rows <- vector("list", nrow(games))
  for (i in seq_len(nrow(games))) {
    game <- games[i, , drop = FALSE]
    entry <- list(game_id = game$game_id, season = game$season, team_ready = FALSE,
      player_ready = FALSE, reason = "No usable summary", retrieved_at = NA_character_,
      source_url = paste0("https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=", game$game_id))
    parsed <- tryCatch({
      raw <- basketball_raw(game$game_id, fetch = FALSE)
      entry$cache_path <- raw$cache_path
      entry$cache_md5 <- unname(tools::md5sum(raw$cache_path))
      entry$retrieved_at <- raw$retrieved_at
      entry$source_url <- raw$source_url
      entry$source_last_updated <- basketball_value(raw$payload$meta$lastUpdatedAt)
      entry$first_play_wallclock <- basketball_value(raw$payload$meta$firstPlayWallClock)
      entry$last_play_wallclock <- basketball_value(raw$payload$meta$lastPlayWallClock)
      normalize_basketball_summary(raw$payload, game)
    }, error = function(e) {entry$reason <<- conditionMessage(e); NULL})
    if (!is.null(parsed)) {
      entry$team_ready <- TRUE
      entry$player_ready <- is.null(parsed$player_error) && nrow(parsed$players) > 0L
      entry$reason <- if (entry$player_ready) "ok" else parsed$player_error
      entry$player_warnings <- parsed$player_warnings
      team_rows[[length(team_rows) + 1L]] <- parsed$teams
      if (entry$player_ready) player_rows[[length(player_rows) + 1L]] <- parsed$players
    }
    if (!is.null(downloads) && !isTRUE(downloads[[i]]$ready)) entry$download_error <- downloads[[i]]$reason
    audit_rows[[i]] <- entry
    if (i %% 250L == 0L) message("Normalized ", i, "/", nrow(games))
  }
  teams <- if (length(team_rows)) do.call(rbind, team_rows) else data.frame()
  players <- if (length(player_rows)) do.call(rbind, player_rows) else data.frame()
  by_season <- lapply(sort(unique(games$season)), function(year) {
    selected <- Filter(function(x) x$season == year, audit_rows)
    t <- if (nrow(teams)) teams[teams$season == year, , drop = FALSE] else data.frame()
    p <- if (nrow(players)) players[players$season == year, , drop = FALSE] else data.frame()
    list(season = year, requested = length(selected),
      team_games = sum(vapply(selected, function(x) x$team_ready, logical(1))),
      player_games = sum(vapply(selected, function(x) x$player_ready, logical(1))),
      player_warning_games = sum(vapply(selected, function(x) length(x$player_warnings) > 0L, logical(1))),
      team_rows = nrow(t), player_rows = nrow(p),
      team_missing_values = as.list(colSums(is.na(t))),
      active_player_missing_values = if (nrow(p)) as.list(colSums(is.na(p[!p$did_not_play, , drop = FALSE]))) else list(),
      dnp_rows = if (nrow(p)) sum(p$did_not_play) else 0L,
      missing_team_ids = vapply(Filter(function(x) !x$team_ready, selected), function(x) x$game_id, ""),
      missing_player_ids = vapply(Filter(function(x) !x$player_ready, selected), function(x) x$game_id, ""))
  })
  audit <- list(retrieved_audit_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
    history_md5 = unname(tools::md5sum("data/history.csv")), requested_games = nrow(games),
    team_rows = nrow(teams), player_rows = nrow(players), seasons = by_season, games = audit_rows,
    source = "Public undocumented ESPN summary endpoint; no authentication; max two concurrent requests",
    field_definitions = list(season = "NBA season start year", points = "Header final score, reconciled as 2*fgm+fg3m+ftm",
      fgm = "All field goals made, including threes", fga = "All field goal attempts", fg3m = "Three-point makes",
      fg3a = "Three-point attempts", ftm = "Free throws made", fta = "Free throw attempts",
      oreb = "ESPN offensiveRebounds", dreb = "ESPN defensiveRebounds",
      turnovers = "Team: totalTurnovers ONLY, never plus turnovers/teamTurnovers. Player: turnovers",
      minutes_raw = "Observed rounded provider minutes, including OT; DNP zero minutes, not an injury inference",
      minutes = "Raw team minutes proportionally normalized to 240 for rotation compatibility",
      starter = "Observed realized starter boolean, not an archived announced lineup",
      player_scoring = "Player points and made shots parsed from provider stat keys; arithmetic and complete-team point/made-shot sums checked; DNP stats remain NA",
      fg3a_reconciled = "Optional player 3PA sum matches team 3PA; FALSE means do not use the team's player 3PA breakdown, but independently validated points/FGA/FTA remain usable; discrepancy recorded in per-game warnings",
      venue = "1 nonneutral, 0 neutral, from explicit source flag matched to frozen index",
      venue_location = "Optional venue_id/venue_city/venue_state from gameInfo.venue and its address only; no team-location fallback",
      optional = "assists, paint_points, fastbreak_points may be NA; absent player box stats are never zero-filled"),
    limitations = c("Retrieved retrospectively, not an archived pregame source",
      "Provider data may have been revised; lastUpdatedAt/retrieval do not prove original arrival or availability",
      "Prior Eastern game dates do not establish verified midnight completion times",
      "Rounded player minutes do not establish exact possession exposure",
      "Player coverage excludes unreconciled games and may not be random; team and player sample coverage differ",
      "DNP and absence do not establish historical injury or full roster coverage",
      "Internal score/index reconciliation is not independent source authentication",
      "New summary caches retain header, boxscore, gameInfo and meta only; unrelated plays/current aggregates omitted; existing caches unchanged"))
  audit <- basketball_commit(teams, players, audit)
  message("Published ", nrow(teams), " team rows and ", nrow(players), " player rows; see per-game audit for gaps")
  invisible(audit)
}

# CSVs are separate files: publish the hash-bearing audit last and roll back on errors.
basketball_commit <- function(teams, players, audit, output_dir = "data", replace = file.rename) {
  filenames <- c("basketball_team_boxes.csv", "basketball_player_boxes.csv", "basketball_source_audit.json")
  paths <- file.path(output_dir, filenames)
  tables <- list(teams, players)
  if (!ncol(players)) tables[[2]] <- data.frame(game_id = character(), team_id = character(), player_id = character())
  for (i in 1:2) {
    value <- tables[[i]]
    if (!is.data.frame(value) || !"game_id" %in% names(value)) stop("Invalid candidate table")
    if (file.exists(paths[i])) {
      old <- read.csv(paths[i], colClasses = c(game_id = "character"))
      if (any(!old$game_id %in% value$game_id)) stop("Refresh would remove previously successful games: ", paths[i])
    }
  }
  if (nrow(teams) != audit$team_rows || nrow(players) != audit$player_rows ||
      anyDuplicated(paste(teams$game_id, teams$team_id)) || any(table(teams$game_id) != 2L) ||
      (nrow(players) && anyDuplicated(paste(players$game_id, players$player_id)))) stop("Candidate coverage is inconsistent")
  stage <- tempfile("basketball_generation_", tmpdir = output_dir)
  dir.create(stage)
  keep_stage <- FALSE
  on.exit(if (!keep_stage) unlink(stage, recursive = TRUE))
  candidates <- file.path(stage, filenames)
  for (i in 1:2) {
    write.csv(tables[[i]], candidates[i], row.names = FALSE, na = "")
    check <- read.csv(candidates[i], colClasses = c(game_id = "character", team_id = "character"))
    if (nrow(check) != nrow(tables[[i]])) stop("Candidate CSV round trip failed")
  }
  hashes <- as.list(stats::setNames(unname(tools::md5sum(candidates[1:2])), filenames[1:2]))
  audit$publication <- list(state = "committed", generation = paste(unlist(hashes), collapse = ":"), files = hashes)
  jsonlite::write_json(audit, candidates[3], auto_unbox = TRUE, pretty = TRUE, na = "null", null = "null", digits = NA)
  check <- jsonlite::read_json(candidates[3])
  if (!identical(check$publication$files, hashes)) stop("Candidate audit round trip failed")
  existed <- file.exists(paths)
  backups <- file.path(stage, paste0("previous_", filenames))
  if (any(existed) && !all(file.copy(paths[existed], backups[existed]))) stop("Could not preserve previous generation")
  tryCatch({
    for (i in 1:3) {
      if (!isTRUE(replace(candidates[i], paths[i]))) stop("Could not publish ", paths[i])
    }
  }, error = function(error) {
    restored <- TRUE
    for (i in 1:3) {
      if (existed[i]) restored <- isTRUE(file.rename(backups[i], paths[i])) && restored else
        restored <- (unlink(paths[i]) == 0L) && restored
    }
    if (!restored) {
      keep_stage <<- TRUE
      stop("Publication and rollback failed; recovery copies retained at ", stage)
    }
    stop("Publication failed; previous generation restored: ", conditionMessage(error))
  })
  invisible(audit)
}

read_basketball_tables <- function(output_dir = "data") {
  audit <- jsonlite::read_json(file.path(output_dir, "basketball_source_audit.json"))
  expected <- audit$publication$files
  filenames <- c("basketball_team_boxes.csv", "basketball_player_boxes.csv")
  if (!identical(audit$publication$state, "committed") || !setequal(names(expected), filenames))
    stop("Basketball generation is not committed")
  actual <- unname(tools::md5sum(file.path(output_dir, filenames)))
  if (anyNA(actual) || !identical(actual, unname(unlist(expected[filenames])))) stop("Mixed or changed basketball generation")
  teams <- read.csv(file.path(output_dir, filenames[1]), na.strings = "", colClasses = c(game_id = "character", team_id = "character"))
  players <- read.csv(file.path(output_dir, filenames[2]), na.strings = "", colClasses = c(game_id = "character", team_id = "character", player_id = "character"))
  if (nrow(teams) != audit$team_rows || nrow(players) != audit$player_rows) stop("Basketball audit count mismatch")
  after <- unname(tools::md5sum(file.path(output_dir, filenames)))
  marker <- jsonlite::read_json(file.path(output_dir, "basketball_source_audit.json"))$publication$generation
  if (!identical(actual, after) || !identical(marker, audit$publication$generation)) stop("Basketball generation changed during read")
  list(teams = teams, players = players, audit = audit)
}
