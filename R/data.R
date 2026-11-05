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

safe_team_logo <- function(url) {
  is.character(url) && length(url) == 1L && !is.na(url) &&
    !grepl("[[:cntrl:]]", url) &&
    grepl("^https://a\\.espncdn\\.com/(i/teamlogos/nba/|guid/)[A-Za-z0-9/_-]+\\.png$", url)
}

nba_team_identity <- function() {
  payload <- fetch_espn("teams", list(limit = 100))
  teams <- payload$sports[[1]]$leagues[[1]]$teams
  if (!is.list(teams) || !length(teams)) stop("Team identity feed is unavailable")
  rows <- lapply(teams, function(item) {
    team <- item$team
    if (!is.character(team$id) || length(team$id) != 1L || is.na(team$id) ||
        !grepl("^[0-9]+$", team$id)) stop("Invalid team identity")
    logos <- Filter(function(logo) safe_team_logo(logo$href) && "default" %in% unlist(logo$rel), team$logos)
    data.frame(team_id = team$id,
      logo = if (length(logos)) logos[[1]]$href else NA_character_)
  })
  result <- do.call(rbind, rows)
  if (anyDuplicated(result$team_id)) stop("Duplicate team identity")
  result
}

empty_schedule <- function() {
  data.frame(game_id = character(), tipoff_utc = character(), game_date = character(),
    home_id = character(), away_id = character(), home_team = character(),
    away_team = character(), home_score = numeric(), away_score = numeric(),
    status = character(), completed = logical(), season = integer(), season_type = integer(),
    neutral_site = logical(), cup_final = logical(), home_abbreviation = character(),
    away_abbreviation = character(), home_color = character(), away_color = character(),
    home_logo = character(), away_logo = character())
}

normalize_schedule <- function(payload) {
  require_espn_collection(payload, "events")
  if (!length(payload$events)) return(empty_schedule())
  scalar <- function(x, fallback = NA_character_) if (length(x) == 1L) x else fallback
  optional_text <- function(x) {
    if (is.character(x) && length(x) == 1L && !is.na(x) &&
        nzchar(trimws(x)) && !grepl("[[:cntrl:]]", x)) trimws(x) else NA_character_
  }
  optional_color <- function(x) {
    if (is.character(x) && length(x) == 1L && !is.na(x) &&
        grepl("^[0-9A-Fa-f]{6}$", x)) x else NA_character_
  }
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
      }, logical(1))),
      home_abbreviation = optional_text(home$team$abbreviation),
      away_abbreviation = optional_text(away$team$abbreviation),
      home_color = optional_color(home$team$color), away_color = optional_color(away$team$color),
      home_logo = if (safe_team_logo(home$team$logo)) home$team$logo else NA_character_,
      away_logo = if (safe_team_logo(away$team$logo)) away$team$logo else NA_character_)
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
    athlete = character(), status = character(), reported_at = character(), detail = character(),
    player_news_url = character())
  value <- function(x) if (length(x) == 1L) as.character(x) else NA_character_
  player_news_url <- function(links) {
    if (!is.list(links)) return(NA_character_)
    for (link in links) {
      if (!is.list(link)) next
      href <- link$href
      if (all(c("news", "desktop") %in% unlist(link$rel, use.names = FALSE)) &&
          is.character(href) && length(href) == 1L && !is.na(href) &&
          grepl("^https://([A-Za-z0-9-]+\\.)*espn\\.com/nba/player/news/", href) &&
          !grepl("[[:space:][:cntrl:]]", href) && !grepl("\\", href, fixed = TRUE)) return(href)
    }
    NA_character_
  }
  for (team in payload$injuries) for (injury in team$injuries) {
    result <- rbind(result, data.frame(team_id = value(team$id), team = value(team$displayName),
      athlete_id = value(injury$athlete$id), athlete = value(injury$athlete$displayName),
      status = value(injury$status), reported_at = value(injury$date), detail = value(injury$shortComment),
      player_news_url = player_news_url(injury$athlete$links)))
  }
  attr(result, "source_timestamp") <- payload$timestamp
  attr(result, "missing_availability") <- "unknown"
  result$reported_status <- result$status
  present <- function(x) !is.na(x) & nzchar(trimws(x))
  team_keys <- ifelse(present(result$team_id), result$team_id, result$team)
  # Anonymous reports stay separate; missing IDs must never merge teammates.
  keys <- sprintf("anonymous:%d", seq_len(nrow(result)))
  named <- present(result$athlete) & present(team_keys)
  keys[named] <- paste("name", team_keys[named], trimws(result$athlete[named]), sep = ":")
  identified <- present(result$athlete_id)
  keys[identified] <- paste("id", trimws(result$athlete_id[identified]), sep = ":")
  conflicts <- names(Filter(function(x) length(unique(x[present(x)])) > 1L,
    split(result$reported_status, keys)))
  result$identity_conflict <- keys %in% conflicts
  result$status[result$identity_conflict] <- "Unknown (conflicting reports)"
  attr(result, "conflicting_reports") <- conflicts
  result
}

historical_games <- function() {
  if (!file.exists("data/history.csv")) stop("History unavailable; run scripts/fetch_history.R")
  read.csv("data/history.csv", colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
}

# Standings totals verify result coverage only; they are not historical model inputs.
normalize_records <- function(payload, season_start) {
  if (length(season_start) != 1L || !is.numeric(season_start) ||
      !is.finite(season_start) || season_start != floor(season_start))
    stop("Supply one integer season start year")
  year <- payload$season$year
  if (length(year) != 1L || !is.numeric(year) || is.na(year) || year != season_start + 1)
    stop("Standings season does not match requested season")
  require_espn_collection(payload, "children")
  rows <- list()
  for (conference in payload$children) {
    require_espn_collection(conference$standings, "entries")
    for (entry in conference$standings$entries) {
      id <- entry$team$id
      team <- entry$team$displayName
      if (length(id) != 1L || !is.character(id) || is.na(id) ||
          length(team) != 1L || !is.character(team) || is.na(team) || !nzchar(trimws(team)))
        stop("Invalid standings team")
      require_espn_collection(entry, "stats")
      count <- function(name) {
        matches <- Filter(function(stat) identical(stat$name, name), entry$stats)
        if (length(matches) != 1L) stop("Missing or duplicate standings stat: ", name)
        value <- matches[[1]]$value
        if (length(value) != 1L || !is.numeric(value) || !is.finite(value) ||
            value < 0 || value != floor(value)) stop("Invalid standings count: ", name)
        value
      }
      wins <- count("wins"); losses <- count("losses")
      rows[[length(rows) + 1L]] <- data.frame(team_id = id, team = team,
        wins = wins, losses = losses, games_played = wins + losses)
    }
  }
  result <- do.call(rbind, rows)
  if (is.null(result) || nrow(result) != 30L || anyDuplicated(result$team_id) ||
      !setequal(result$team_id, as.character(1:30))) stop("Incomplete standings team coverage")
  result[order(as.integer(result$team_id)), , drop = FALSE]
}

nba_record_counts <- function(season_start) {
  if (length(season_start) != 1L || !is.numeric(season_start) ||
      !is.finite(season_start) || season_start != floor(season_start))
    stop("Supply one integer season start year")
  response <- httr2::request("https://site.api.espn.com/apis/v2/sports/basketball/nba/standings") |>
    httr2::req_url_query(season = season_start + 1L) |>
    httr2::req_timeout(15) |> httr2::req_retry(max_tries = 2) |> httr2::req_perform()
  normalize_records(httr2::resp_body_json(response, simplifyVector = FALSE), season_start)
}
