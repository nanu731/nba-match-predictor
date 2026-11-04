# ESPN is a public, undocumented feed: retain dated snapshots for reproducibility.
fetch_espn <- function(path, query = list()) {
  if (!grepl("^[a-z/]+$", path)) stop("Invalid ESPN endpoint")
  request <- httr2::request(paste0(
    "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/", path))
  request <- do.call(httr2::req_url_query, c(list(request), query))
  response <- request |> httr2::req_timeout(30) |> httr2::req_retry(max_tries = 3) |>
    httr2::req_perform()
  result <- httr2::resp_body_json(response, simplifyVector = FALSE)
  if (!is.list(result) || !is.null(result$code)) stop("Invalid ESPN response")
  result
}

require_espn_collection <- function(payload, key) {
  value <- payload[[key]]
  if (!key %in% names(payload) || is.null(value) || !is.list(value) ||
      !is.null(names(value)) || any(!vapply(value, function(x) is.list(x) && !is.null(x), logical(1))))
    stop("Invalid ESPN collection: ", key)
  invisible(value)
}

empty_schedule <- function() {
  data.frame(game_id = character(), tipoff_utc = character(), game_date = character(),
    home_id = character(), away_id = character(), home_team = character(),
    away_team = character(), home_score = numeric(), away_score = numeric(),
    status = character(), completed = logical(), season = integer(), season_type = integer(),
    neutral_site = logical(), cup_final = logical())
}

normalize_schedule <- function(payload) {
  require_espn_collection(payload, "events")
  if (!length(payload$events)) return(empty_schedule())
  scalar <- function(x, fallback = NA_character_) if (length(x) == 1L) x else fallback
  rows <- lapply(payload$events, function(event) {
    competition <- event$competitions[[1]]
    side <- function(which) {
      matches <- Filter(function(x) identical(x$homeAway, which), competition$competitors)
      if (length(matches) != 1L) stop("Invalid home/away competitors")
      matches[[1]]
    }
    home <- side("home"); away <- side("away")
    tipoff <- as.POSIXct(event$date, format = "%Y-%m-%dT%H:%M", tz = "UTC")
    status <- event$status$type
    data.frame(game_id = scalar(event$id),
      tipoff_utc = format(tipoff, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
      game_date = format(tipoff, "%Y-%m-%d", tz = "America/New_York"),
      home_id = scalar(home$team$id), away_id = scalar(away$team$id),
      home_team = scalar(home$team$displayName), away_team = scalar(away$team$displayName),
      home_score = as.numeric(scalar(home$score)), away_score = as.numeric(scalar(away$score)),
      status = scalar(status$name), completed = isTRUE(status$completed),
      season = as.integer(scalar(event$season$year, NA_integer_)) - 1L,
      season_type = as.integer(scalar(event$season$type, NA_integer_)),
      neutral_site = if (is.logical(competition$neutralSite) && length(competition$neutralSite) == 1L)
        competition$neutralSite else NA,
      cup_final = any(vapply(competition$notes, function(note) {
        headline <- scalar(note$headline, "")
        !is.na(headline) && grepl("(NBA Cup|In-Season Tournament).*Championship", headline, ignore.case = TRUE)
      }, logical(1))))
  })
  result <- do.call(rbind, rows)
  if (anyNA(result[c("game_id", "tipoff_utc", "home_id", "away_id", "season", "season_type")]) ||
      any(result$home_id == result$away_id)) stop("Invalid game identity or tipoff")
  if (anyDuplicated(result$game_id)) stop("Duplicate game IDs in scoreboard")
  result
}

espn_games <- normalize_schedule

schedule_for_date <- function(date) {
  date <- as.Date(date)
  if (length(date) != 1L || is.na(date)) stop("Supply one valid date")
  games <- espn_games(fetch_espn("scoreboard", list(dates = format(date, "%Y%m%d"), limit = 1000)))
  games[games$game_date == as.character(date), , drop = FALSE]
}

nba_news <- function() {
  payload <- fetch_espn("news")
  require_espn_collection(payload, "articles")
  empty <- data.frame(id = character(), headline = character(), published = character(), url = character())
  if (!length(payload$articles)) return(empty)
  value <- function(x) if (length(x) == 1L) as.character(x) else NA_character_
  result <- do.call(rbind, lapply(payload$articles, function(x) data.frame(
    id = value(x$id), headline = value(x$headline), published = value(x$published),
    url = value(x$links$web$href))))
  result[!is.na(result$url) & grepl("^https://([A-Za-z0-9-]+\\.)*espn\\.com/", result$url), , drop = FALSE]
}

nba_injuries <- function() {
  payload <- fetch_espn("injuries")
  if (!identical(payload$status, "success") || !"injuries" %in% names(payload))
    stop("Injury availability unknown: invalid ESPN response")
  require_espn_collection(payload, "injuries")
  for (team in payload$injuries) require_espn_collection(team, "injuries")
  result <- data.frame(team_id = character(), team = character(), athlete_id = character(),
    athlete = character(), status = character(), reported_at = character(), detail = character())
  value <- function(x) if (length(x) == 1L) as.character(x) else NA_character_
  for (team in payload$injuries) for (injury in team$injuries) {
    result <- rbind(result, data.frame(team_id = value(team$id), team = value(team$displayName),
      athlete_id = value(injury$athlete$id), athlete = value(injury$athlete$displayName),
      status = value(injury$status), reported_at = value(injury$date), detail = value(injury$shortComment)))
  }
  attr(result, "source_timestamp") <- payload$timestamp
  attr(result, "missing_availability") <- "unknown"
  keys <- paste(result$team_id, result$athlete_id)
  conflicts <- names(Filter(function(x) length(unique(x)) > 1L, split(result$status, keys)))
  if (length(conflicts)) result$status[keys %in% conflicts] <- "Unknown (conflicting reports)"
  attr(result, "conflicting_reports") <- conflicts
  result
}

historical_games <- function() {
  if (!file.exists("data/history.csv")) stop("History unavailable; run scripts/fetch_history.R")
  read.csv("data/history.csv", colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
}
