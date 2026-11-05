source("R/data.R")

# Synthetic provider records are parser fixtures, never benchmark data.
fixture <- list(events = list(list(id = "fixture-1", date = "2024-01-16T00:00Z",
  season = list(year = 2024L, type = 2L),
  status = list(type = list(name = "STATUS_FINAL", completed = TRUE)),
  competitions = list(list(neutralSite = FALSE, notes = list(), competitors = list(
    list(homeAway = "away", team = list(id = "2", displayName = "Away fixture"), score = "105"),
    list(homeAway = "home", team = list(id = "1", displayName = "Home fixture"), score = "110")))))))
game <- normalize_schedule(fixture)
stopifnot(game$game_date == "2024-01-15", game$season == 2023L,
  game$home_id == "1", game$away_id == "2", game$home_score == 110,
  game$tipoff_utc == "2024-01-16T00:00:00Z", !game$cup_final)
stopifnot(nrow(normalize_schedule(list(events = list()))) == 0)
stopifnot(inherits(try(normalize_schedule(list(events = NULL)), silent = TRUE), "try-error"))
bad <- fixture
bad$events <- c(bad$events, bad$events)
stopifnot(inherits(try(normalize_schedule(bad), silent = TRUE), "try-error"))
cup <- fixture
cup$events[[1]]$competitions[[1]]$notes <- list(list(headline = "NBA Cup Championship"))
stopifnot(normalize_schedule(cup)$cup_final)
stopifnot(inherits(try(normalize_schedule(list()), silent = TRUE), "try-error"))
cat("PASS: team orientation, Eastern day, season labels, Cup scope, empty/malformed feeds\n")

local({
  cosmetics <- c("home_abbreviation", "away_abbreviation", "home_color", "away_color", "home_logo", "away_logo")
  stopifnot(all(is.na(game[cosmetics])), identical(names(empty_schedule()), names(game)),
    all(vapply(empty_schedule()[cosmetics], is.character, logical(1))))
  decorated <- fixture
  decorated$events[[1]]$competitions[[1]]$competitors[[1]]$team$abbreviation <- "AWY"
  decorated$events[[1]]$competitions[[1]]$competitors[[1]]$team$color <- "aBc123"
  decorated$events[[1]]$competitions[[1]]$competitors[[2]]$team$abbreviation <- "HME"
  decorated$events[[1]]$competitions[[1]]$competitors[[2]]$team$color <- "123DEF"
  logo <- "https://a.espncdn.com/i/teamlogos/nba/500/scoreboard/atl.png"
  decorated$events[[1]]$competitions[[1]]$competitors[[2]]$team$logo <- logo
  normalized <- normalize_schedule(decorated)
  stopifnot(normalized$home_abbreviation == "HME", normalized$away_abbreviation == "AWY",
    normalized$home_color == "123DEF", normalized$away_color == "aBc123", normalized$home_logo == logo,
    identical(normalized[setdiff(names(game), cosmetics)], game[setdiff(names(game), cosmetics)]))
  for (bad in list(NULL, NA_character_, "", "  ", c("A", "B"), list("A"), 1L, "A\nB")) {
    decorated$events[[1]]$competitions[[1]]$competitors[[2]]$team$abbreviation <- bad
    stopifnot(is.na(normalize_schedule(decorated)$home_abbreviation))
  }
  for (bad in list(NULL, NA_character_, "", "#123DEF", "12345", "1234567", "GG1234",
    "123DEF; background:url(evil)", c("123DEF", "456ABC"), list("123DEF"), 123456L, "123DEF\n")) {
    decorated$events[[1]]$competitions[[1]]$competitors[[2]]$team$color <- bad
    stopifnot(is.na(normalize_schedule(decorated)$home_color))
  }
  for (bad in list(NULL, NA_character_, "javascript:alert(1)", sub("https:", "http:", logo),
    sub("a.espncdn.com", "a.espncdn.com.evil.example", logo, fixed = TRUE), paste0(logo, "\n"),
    paste0(logo, "?tracking=1"), sub("png$", "svg", logo), c(logo, logo))) {
    decorated$events[[1]]$competitions[[1]]$competitors[[2]]$team$logo <- bad
    stopifnot(!safe_team_logo(bad), is.na(normalize_schedule(decorated)$home_logo))
  }
})
cat("PASS: optional team abbreviations and six-hex colors preserve orientation; malformed cosmetics never block games\n")

local({
  logo <- "https://a.espncdn.com/i/teamlogos/nba/500/atl.png"
  payload <- list(sports = list(list(leagues = list(list(teams = list(
    list(team = list(id = "1", logos = list(list(href = logo, rel = list("full", "default"))))),
    list(team = list(id = "2", logos = list(list(href = "https://evil.example/logo.png", rel = list("default")))))))))))
  fetch_espn <- function(...) payload
  parse <- nba_team_identity; environment(parse) <- environment()
  rows <- parse()
  stopifnot(identical(rows$team_id, c("1", "2")), rows$logo[1] == logo, is.na(rows$logo[2]))
  payload$sports[[1]]$leagues[[1]]$teams[[2]]$team$id <- "1"
  stopifnot(inherits(try(parse(), silent = TRUE), "try-error"))
})
cat("PASS: provider logo URLs are constrained to HTTPS ESPN PNGs; catalogue identities are unique\n")

local({
  # These reports deliberately omit provider IDs to reproduce the live defect offline.
  report <- function(name, status, id = NULL) list(athlete = list(id = id, displayName = name),
    status = status, date = "2026-11-04T20:00Z", shortComment = "Synthetic injury report")
  reports <- list(report("Fixture Ada", "Out"), report("Fixture Bea", "Day-To-Day", " "),
    report("Fixture Cee", "Out"), report("Fixture Cee", "Day-To-Day"),
    report(NULL, "Out"), report(" ", "Day-To-Day"),
    report("Fixture ID name", "Out", "fixture-id"),
    report("Fixture ID renamed", "Day-To-Day", "fixture-id"))
  payload <- list(status = "success", timestamp = "2026-11-04T20:00Z", injuries = list(
    list(id = "1", displayName = "Fixture team", injuries = reports)))
  fetch_espn <- function(path, query = list()) payload
  parse <- nba_injuries
  environment(parse) <- environment()
  injuries <- parse()
  stopifnot(identical(injuries$reported_status, vapply(reports, function(x) x$status, "")),
    identical(injuries$identity_conflict, c(FALSE, FALSE, TRUE, TRUE, FALSE, FALSE, TRUE, TRUE)),
    identical(injuries$status[c(1, 2, 5, 6)], c("Out", "Day-To-Day", "Out", "Day-To-Day")),
    all(injuries$status[c(3, 4, 7, 8)] == "Unknown (conflicting reports)"))
  payload$injuries <- list()
  stopifnot(nrow(parse()) == 0L, is.logical(parse()$identity_conflict),
    is.character(parse()$reported_status))
})
cat("PASS: missing player IDs never merge teammates; duplicate identities retain raw statuses; anonymous reports remain separate\n")

local({
  valid <- "https://www.espn.com/nba/player/news/_/id/fixture-player"
  link <- function(href, rel = c("news", "desktop")) list(href = href, rel = as.list(rel))
  links <- list(list(link(valid)), NULL,
    list(link("http://www.espn.com/nba/player/news/_/id/fixture")),
    list(link("https://www.espn.com.evil.example/nba/player/news/_/id/fixture")),
    list(link("https://evil.example/nba/player/news/_/id/fixture")),
    list(link("javascript:alert(1)")), list(link("sportscenter://nba/player/news")),
    list(link(valid, "news")), list(link(valid, c("news", "mobile"))),
    list(link("https://www.espn.com/nba/player/_/id/fixture")),
    list(link(paste0(valid, "\n"))), list(link(paste0(valid, "\\bad"))),
    list(link(NA_character_)), list(list(rel = list("news", "desktop"))),
    list(link("https://evil.example"), link(valid)))
  payload <- list(status = "success", injuries = list(list(id = "1", displayName = "Fixture team",
    injuries = lapply(seq_along(links), function(i) list(
      athlete = list(displayName = paste("Fixture player", i), links = links[[i]]), status = "Out")))))
  fetch_espn <- function(...) payload
  parse <- nba_injuries
  environment(parse) <- environment()
  result <- parse()
  stopifnot(identical(result$player_news_url[c(1, 15)], c(valid, valid)),
    all(is.na(result$player_news_url[2:14])))
  payload$injuries <- list()
  stopifnot(is.character(parse()$player_news_url), length(parse()$player_news_url) == 0L)
})
cat("PASS: player news links require provider desktop-news relation and safe HTTPS ESPN URL; no guessed URLs\n")
