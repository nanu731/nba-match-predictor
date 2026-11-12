# Prepare the latest DARKO leaderboard download for the local Cloudflare importer.
.libPaths(c(".R-library", .libPaths()))
source("R/rotation.R")

prepare_darko_slate <- function(path, source_info = NULL,
    read_feed = function(url) jsonlite::fromJSON(url, simplifyVector = FALSE), clock = Sys.time) {
  now <- clock()
  today <- as.Date(now, tz = "America/New_York")
  scalar_text <- function(x) is.character(x) && length(x) == 1L && !is.na(x) && nzchar(trimws(x))
  timestamp <- function(x) {
    if (!scalar_text(x) || !grepl("^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\.[0-9]+)?Z$", x))
      return(as.POSIXct(NA))
    parsed <- as.POSIXct(x, format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC")
    if (is.na(parsed) || format(parsed, "%Y-%m-%dT%H:%M:%S", tz = "UTC") != substr(x, 1, 19)) as.POSIXct(NA) else parsed
  }
  normalized <- is.null(source_info) || grepl("[.]json$", path, ignore.case = TRUE)
  if (normalized) {
    if (!is.null(source_info)) stop("A normalized snapshot supplies its own metadata; omit the second argument")
    metadata <- jsonlite::fromJSON(path, simplifyVector = TRUE)
    # In private JSON, sha256 identifies the original CSV; its bytes are absent.
    if (!identical(metadata$source, "DARKO")) stop("The normalized snapshot must identify DARKO as its source")
    ratings <- metadata$players
    through_text <- metadata$ratings_through
  } else {
    if (!scalar_text(source_info)) stop("Expected the leaderboard CSV and a date or metadata JSON path")
    csv_hash <- digest::digest(file = path, algo = "sha256")
    if (file.exists(source_info)) {
      metadata <- jsonlite::fromJSON(source_info, simplifyVector = TRUE)
      if (!scalar_text(metadata$sha256) || tolower(metadata$sha256) != csv_hash)
        stop("Snapshot SHA-256 does not match the leaderboard CSV")
      through_text <- metadata$ratings_through
    } else {
      through_text <- source_info
      # Legacy date mode records local observation, not an unknown download time.
      metadata <- list(ratings_through = through_text,
        acquired_at = format(now, "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"), sha256 = csv_hash)
    }
    raw <- read.csv(path, fileEncoding = "UTF-8-BOM", check.names = FALSE, colClasses = "character")
    columns <- c("Player", "NBA ID", "Team", "ODPM", "DDPM", "MPG", "Pace")
    if (!all(columns %in% names(raw))) stop("The leaderboard is missing required columns")
    ratings <- raw[columns]
    names(ratings) <- c("name", "player_id", "team", "offense", "defense", "mpg", "pace")
  }
  if (!is.null(metadata$source) && !identical(metadata$source, "DARKO")) stop("Unexpected snapshot source")
  through <- if (scalar_text(through_text) && grepl("^\\d{4}-\\d{2}-\\d{2}$", through_text))
    as.Date(through_text, format = "%Y-%m-%d") else as.Date(NA)
  acquired <- timestamp(metadata$acquired_at)
  if (is.na(through) || as.character(through) != through_text || through > today || today - through > 6)
    stop("The source must show an incorporated-game date in the past seven days")
  if (is.na(acquired) || acquired > now || through > as.Date(acquired, tz = "America/New_York") ||
      !scalar_text(metadata$sha256) || !grepl("^[0-9a-fA-F]{64}$", metadata$sha256))
    stop("Invalid snapshot acquisition time, source date, or SHA-256 metadata")
  fields <- c("name", "player_id", "team", "offense", "defense", "mpg", "pace")
  if (!is.data.frame(ratings) || !nrow(ratings) || !all(fields %in% names(ratings)) ||
      anyNA(ratings[setdiff(fields, "mpg")]) || anyDuplicated(ratings$player_id) ||
      !is.character(ratings$name) || !is.character(ratings$team) ||
      !all(grepl("^[1-9][0-9]*$", as.character(ratings$player_id))))
    stop("The leaderboard is missing required columns or unique NBA IDs")
  ratings <- ratings[fields]
  ratings$player_id <- as.character(ratings$player_id)
  missing_mpg <- if (normalized) is.na(ratings$mpg) else ratings$mpg == "—"
  numbers <- c("offense", "defense", "mpg", "pace")
  ratings[numbers] <- lapply(ratings[numbers], function(x) suppressWarnings(as.numeric(as.character(x))))
  if (!all(vapply(ratings[setdiff(numbers, "mpg")], function(x) all(is.finite(x)), logical(1))) ||
      any(abs(ratings$offense) > 30 | abs(ratings$defense) > 30) ||
      any(!missing_mpg & !is.finite(ratings$mpg)) ||
      any(ratings$mpg < 0 | ratings$mpg > 48, na.rm = TRUE) ||
      any(ratings$pace < 70 | ratings$pace > 135))
    stop("The leaderboard has invalid player ratings, minutes, or pace")
  ratings$mpg[missing_mpg] <- NA_real_
  ratings$team_key <- rotation_name(sub("^LA Clippers$", "Los Angeles Clippers", ratings$team))
  ratings$player_key <- rotation_name(ratings$name)
  if (anyNA(ratings[c("team_key", "player_key")]) || any(!nzchar(ratings$team_key)) ||
      any(!nzchar(ratings$player_key)) || anyDuplicated(ratings[c("team_key", "player_key")]))
    stop("The leaderboard has empty or ambiguous player/team identities")

  slate <- read_feed("https://nbapredictions.happybuddha1008.workers.dev/api/today")
  if (!identical(slate$date, as.character(today)) || !identical(slate$schedule$stale, FALSE) ||
      !is.list(slate$schedule$data))
    stop("A fresh schedule for today is required")
  if (any(!vapply(slate$schedule$data, function(game) is.list(game) && scalar_text(game$game_id) &&
      scalar_text(game$status) && is.logical(game$completed) && length(game$completed) == 1L && !is.na(game$completed) &&
      is.numeric(game$season_type) && length(game$season_type) == 1L && is.finite(game$season_type) &&
      is.logical(game$cup_final) && length(game$cup_final) == 1L && !is.na(game$cup_final) &&
      !is.na(timestamp(game$tipoff_utc)), logical(1)))) stop("The schedule has malformed game records")

  team_rotation <- function(team_name, team_id, summary) {
    key <- rotation_name(sub("^LA Clippers$", "Los Angeles Clippers", team_name))
    roster <- ratings[ratings$team_key == key, ]
    team <- roster
    if (nrow(team) < 8L || anyDuplicated(team$player_key)) stop("Incomplete or ambiguous DARKO roster for ", team_name)
    groups <- Filter(function(group) identical(as.character(group$team$id), team_id), summary$injuries)
    if (length(groups) > 1L) stop("Duplicate ESPN injury groups for ", team_name)
    outs <- if (length(groups)) Filter(function(row) identical(row$status, "Out"), groups[[1]]$injuries) else list()
    if (length(outs)) {
      out_names <- vapply(outs, function(row) rotation_value(row$athlete$displayName), character(1))
      keys <- rotation_name(out_names)
      if (anyNA(keys) || any(!keys %in% roster$player_key))
        stop("Unmatched ESPN Out listing for ", team_name, " (",
          paste(out_names[is.na(keys) | !keys %in% roster$player_key], collapse = ", "), ")")
      team <- team[!team$player_key %in% keys, ]
    }
    if (anyNA(team$mpg)) stop("Missing DARKO projected minutes for ", team_name, " (",
      paste(team$name[is.na(team$mpg)], collapse = ", "), ")")
    team <- team[team$mpg > 0, ]
    team <- head(team[order(-team$mpg, team$player_id), ], 10)
    if (nrow(team) < 8L) stop("Fewer than eight rated available players for ", team_name)
    # The highest projected workloads lead the rotation, including reserve call-ups.
    cap <- 42
    multiplier <- uniroot(function(scale) sum(pmin(cap, scale * team$mpg)) - 240,
      c(0, cap / min(team$mpg)), tol = 1e-10)$root
    team$minutes <- pmin(cap, multiplier * team$mpg)
    team
  }

  prepare_game <- function(game) {
    for (field in c("game_id", "home_id", "away_id"))
      if (!scalar_text(game[[field]]) || !grepl("^[1-9][0-9]*$", game[[field]])) stop("Invalid scheduled game/team identity")
    if (game$home_id == game$away_id || !scalar_text(game$home_team) || !scalar_text(game$away_team))
      stop("Invalid scheduled roster identity")
    url <- paste0("https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=", game$game_id)
    summary <- read_feed(url)
    competition <- summary$header$competitions[[1]]
    team_ids <- vapply(competition$competitors, function(team) as.character(team$id), character(1))
    if (!identical(as.character(summary$header$id), game$game_id) ||
        !setequal(team_ids, c(game$home_id, game$away_id)) ||
        !identical(competition$status$type$name, "STATUS_SCHEDULED") ||
        !"injuries" %in% names(summary) || !is.list(summary$injuries))
      stop("ESPN did not confirm the scheduled matchup and injury list")
    home_side <- Filter(function(team) identical(team$homeAway, "home"), competition$competitors)
    away_side <- Filter(function(team) identical(team$homeAway, "away"), competition$competitors)
    if (length(home_side) != 1L || length(away_side) != 1L ||
        as.character(home_side[[1]]$id) != game$home_id || as.character(away_side[[1]]$id) != game$away_id)
      stop("ESPN home/away identities do not match the schedule")
    summary_time <- competition$date
    if (scalar_text(summary_time) && grepl("T[0-9]{2}:[0-9]{2}Z$", summary_time))
      summary_time <- sub("Z$", ":00Z", summary_time)
    if (is.na(timestamp(summary_time)) || timestamp(summary_time) != timestamp(game$tipoff_utc) ||
        as.Date(timestamp(game$tipoff_utc), tz = "America/New_York") != today)
      stop("ESPN tipoff/date does not match today's schedule")
    home <- team_rotation(game$home_team, game$home_id, summary)
    away <- team_rotation(game$away_team, game$away_id, summary)
    if (timestamp(game$tipoff_utc) <= clock())
      stop("Tipoff passed while preparing the rotation")
    possessions <- mean(c(weighted.mean(home$pace, home$minutes), weighted.mean(away$pace, away$minutes)))
    fields <- c("player_id", "minutes", "offense", "defense")
    list(game_id = game$game_id, home_id = game$home_id, away_id = game$away_id,
      possessions = possessions, home = home[fields], away = away[fields])
  }

  games <- Filter(function(game) identical(game$status, "STATUS_SCHEDULED") &&
    isFALSE(game$completed) && isTRUE(game$season_type == 2) && isFALSE(game$cup_final) &&
    !is.na(timestamp(game$tipoff_utc)) && timestamp(game$tipoff_utc) > now, slate$schedule$data)
  missing_minutes <- character()
  eligible <- lapply(games, function(game) tryCatch(prepare_game(game), error = function(error) {
    if (startsWith(conditionMessage(error), "Missing DARKO projected minutes"))
      missing_minutes <<- c(missing_minutes, game$game_id)
    message(game$away_team, " at ", game$home_team, ": ", conditionMessage(error))
    NULL
  }))
  ready <- unname(Filter(Negate(is.null), eligible))
  failed <- games[vapply(eligible, is.null, logical(1))]
  finished <- clock()
  message(length(ready), " of ", length(games), " pregame matchups prepared")
  if (length(games) && !length(ready) && !length(missing_minutes)) stop("No matchup had verified inputs")
  list(source = "DARKO", date = as.character(today),
    ratings_through = as.character(through), ratings_as_of = paste0(through, "T00:00:00Z"),
    acquired_at = metadata$acquired_at, sha256 = tolower(metadata$sha256),
    rotation_as_of = format(finished, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), games = ready,
    missing_minutes_game_ids = unname(as.list(missing_minutes)),
    coverage = list(scheduled = length(games), prepared = length(ready),
      failed_game_ids = unname(lapply(failed, function(game) as.character(game$game_id)))),
    rating_snapshot = list(source = "DARKO", ratings_through = as.character(through),
      acquired_at = metadata$acquired_at, sha256 = tolower(metadata$sha256), players = ratings[fields]))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (!length(args) %in% 1:2) stop("Expected a normalized JSON snapshot, or leaderboard CSV plus date/metadata JSON")
  result <- prepare_darko_slate(args[1], if (length(args) == 2L) args[2] else NULL)
  cat(jsonlite::toJSON(result, auto_unbox = TRUE, digits = 12, na = "null"), "\n")
}
