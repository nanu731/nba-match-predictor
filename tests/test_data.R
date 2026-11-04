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
