source("R/basketball_data.R")

# Synthetic totals isolate reconciliation and malformed-data behavior, never model evidence.
stat <- function(name, value) list(name = name, displayValue = value)
keys <- c("minutes", "fieldGoalsMade-fieldGoalsAttempted", "freeThrowsMade-freeThrowsAttempted", "assists", "turnovers",
  "points", "threePointFieldGoalsMade-threePointFieldGoalsAttempted")
team <- function(id, home, fg) list(team = list(id = id), homeAway = home, statistics = list(
  stat("fieldGoalsMade-fieldGoalsAttempted", fg),
  stat("threePointFieldGoalsMade-threePointFieldGoalsAttempted", "10-30"),
  stat("freeThrowsMade-freeThrowsAttempted", "10-20"), stat("offensiveRebounds", "10"),
  stat("defensiveRebounds", "30"), stat("totalRebounds", "40"),
  stat("turnovers", "10"), stat("teamTurnovers", "2"), stat("totalTurnovers", "12")))
players <- function(id, fg) list(team = list(id = id, abbreviation = "FIX"), statistics = list(list(
  keys = as.list(keys), athletes = lapply(1:5, function(i) list(
    athlete = list(id = paste0(id, i), displayName = paste("Fixture", id, i)),
    didNotPlay = FALSE, starter = TRUE, stats = as.list(c("48", fg, "2-4", "4", "2",
      if(id == "1") "24" else "22", "2-6")))))))
fixture <- list(header = list(id = "12345", season = list(year = 2024L, type = 2L), competitions = list(list(
  date = "2023-10-25T00:30Z", neutralSite = FALSE,
  status = list(type = list(completed = TRUE, name = "STATUS_FINAL", detail = "Final")),
  competitors = list(list(homeAway = "home", team = list(id = "1"), score = "120"),
    list(homeAway = "away", team = list(id = "2"), score = "110"))))),
  boxscore = list(teams = list(team("1", "home", "50-100"), team("2", "away", "45-90")),
    players = list(players("1", "10-20"), players("2", "9-18"))))
index <- data.frame(game_id = "12345", game_date = "2023-10-24", season = 2023L,
  home_id = "1", away_id = "2", home_score = 120, away_score = 110, neutral_site = FALSE,
  tipoff_utc = "2023-10-25T00:30:00Z")
result <- normalize_basketball_summary(fixture, index)
stopifnot(nrow(result$teams) == 2L, nrow(result$players) == 10L, is.null(result$player_error),
  all(result$teams$turnovers == 12), all(result$teams$game_date == "2023-10-24"),
  all(result$teams$points == 2 * result$teams$fgm + result$teams$fg3m + result$teams$ftm),
  all(result$players$starter), all(result$players$minutes_raw == 48),
  sum(result$players$points[result$players$team_id == "1"]) == 120)
stopifnot(all(is.na(result$teams$venue_id)), all(is.na(result$teams$venue_city)), all(is.na(result$teams$venue_state)))
located <- fixture
located$gameInfo <- list(venue = list(id = "fixture-venue", address = list(city = "Fixture city", state = "ZZ")))
location <- normalize_basketball_summary(located, index)$teams
stopifnot(all(location$venue_id == "fixture-venue"), all(location$venue_city == "Fixture city"), all(location$venue_state == "ZZ"))
located$gameInfo$venue <- "malformed optional metadata"
stopifnot(all(is.na(normalize_basketball_summary(located, index)$teams$venue_city)))
reject <- function(payload = fixture, expected = index)
  stopifnot(inherits(try(normalize_basketball_summary(payload, expected), silent = TRUE), "try-error"))
bad <- index; bad$home_score <- 121; reject(expected = bad)
bad <- index; bad$home_id <- "3"; reject(expected = bad)
bad <- index; bad$neutral_site <- TRUE; reject(expected = bad)
bad <- index; bad$game_date <- "2023-10-25"; reject(expected = bad)
bad <- index; bad$cup_final <- TRUE; reject(expected = bad)
bad <- index; bad$completed <- FALSE; reject(expected = bad)
bad <- fixture; bad$boxscore$teams[[2]] <- bad$boxscore$teams[[1]]; reject(bad)
bad <- fixture; bad$boxscore$teams[[1]]$statistics[[1]]$displayValue <- "49-100"; reject(bad)
bad <- fixture; bad$boxscore$teams[[1]]$statistics[[9]] <- NULL; reject(bad)
bad <- fixture; bad$header$competitions[[1]]$neutralSite <- NULL; reject(bad)
bad <- fixture; bad$boxscore$players[[1]]$statistics[[1]]$athletes[[1]]$stats[[2]] <- "broken"
partial <- normalize_basketball_summary(bad, index)
stopifnot(nrow(partial$teams) == 2L, nrow(partial$players) == 0L, !is.null(partial$player_error))
bad <- fixture; bad$boxscore$players[[1]]$statistics[[1]]$athletes[[1]]$stats[[6]] <- "25"
partial <- normalize_basketball_summary(bad, index)
stopifnot(nrow(partial$teams) == 2L, nrow(partial$players) == 0L,
  grepl("Unreconciled player scoring", partial$player_error))
bad <- fixture; bad$boxscore$players[[1]]$statistics[[1]]$athletes[[1]]$stats[[7]] <- "2-5"
partial <- normalize_basketball_summary(bad, index)
stopifnot(is.null(partial$player_error), nrow(partial$players) == 10L,
  !any(partial$players$fg3a_reconciled[partial$players$team_id == "1"]),
  all(partial$players$fg3a_reconciled[partial$players$team_id == "2"]),
  length(partial$player_warnings) == 1L)
ot <- fixture; ot$header$competitions[[1]]$status$type$detail <- "Final/OT"
for (t in 1:2) for (p in 1:5) ot$boxscore$players[[t]]$statistics[[1]]$athletes[[p]]$stats[[1]] <- "53"
overtime <- normalize_basketball_summary(ot, index)
stopifnot(all(overtime$teams$overtime == 1L), all(overtime$players$minutes_raw == 53),
  all(overtime$players$minutes == 48), is.null(overtime$player_error))
rounded <- fixture
rounded$boxscore$players[[1]]$statistics[[1]]$athletes[[1]]$stats[[1]] <- "47"
stopifnot(is.null(normalize_basketball_summary(rounded, index)$player_error))
dnp <- fixture
dnp$boxscore$players[[1]]$statistics[[1]]$athletes[[6]] <- list(
  athlete = list(id = "999", displayName = "Fixture DNP"), didNotPlay = TRUE, starter = FALSE, stats = list())
absence <- normalize_basketball_summary(dnp, index)$players
stopifnot(absence$minutes_raw[absence$player_id == "999"] == 0,
  is.na(absence$fga[absence$player_id == "999"]), is.na(absence$turnovers[absence$player_id == "999"]))
local({
  cache <- tempfile("basketball-cache-"); dir.create(cache)
  on.exit(unlink(cache, recursive = TRUE))
  path <- file.path(cache, "rotation_espn_12345.json")
  jsonlite::write_json(list(payload = fixture, retrieved_at = "2026-11-05T01:00:00Z"), path, auto_unbox = TRUE)
  hash <- tools::md5sum(path)
  cached <- fetch_basketball_game(index, cache, fetch = FALSE)
  stopifnot(cached$cached, nrow(cached$teams) == 2L, identical(hash, tools::md5sum(path)))
  stopifnot(inherits(try(basketball_raw("54321", cache, fetch = FALSE), silent = TRUE), "try-error"))
})
cat("PASS: score/team/date/venue reconciliation; total turnover semantics; independent team validation; OT/rounding/DNP; immutable cache reuse\n")

local({
  cache <- tempfile("basketball-http-boundary-"); dir.create(cache)
  on.exit(unlink(cache, recursive = TRUE))
  path <- file.path(cache, "basketball_espn_12345.json")
  save <- function(payload) jsonlite::write_json(list(payload = payload, retrieved_at = "2026-11-05T01:00:00Z"), path, auto_unbox = TRUE)
  stale <- fixture; stale$header$competitions[[1]]$date <- "2023-10-26T00:30Z"
  save(stale); old <- tools::md5sum(path); calls <- 0L
  request <- function(source, attempts) {
    calls <<- calls + 1L; stopifnot(attempts == 1L, grepl("event=12345$", source)); fixture
  }
  fixed <- fetch_basketball_game(index, cache, request = request)
  stopifnot(calls == 1L, !fixed$cached, nrow(fixed$players) == 10L, !identical(old, tools::md5sum(path)))
  save(stale); old <- tools::md5sum(path); calls <- 0L
  request <- function(source, attempts) {
    calls <<- calls + 1L; bad <- fixture
    bad$boxscore$teams[[1]]$statistics[[1]]$displayValue <- "49-100"; bad
  }
  stopifnot(inherits(try(fetch_basketball_game(index, cache, request = request), silent = TRUE), "try-error"),
    calls == 1L, identical(old, tools::md5sum(path)))
  broken <- fixture; broken$boxscore$players[[1]]$statistics[[1]]$athletes[[1]]$stats[[1]] <- "--"
  save(broken); old <- tools::md5sum(path); calls <- 0L
  request <- function(source, attempts) {calls <<- calls + 1L; stop("Mock HTTP offline")}
  retained <- fetch_basketball_game(index, cache, repair_players = TRUE, request = request)
  stopifnot(calls == 1L, nrow(retained$teams) == 2L, !is.null(retained$player_error),
    grepl("offline", retained$repair_error), identical(old, tools::md5sum(path)))
  calls <- 0L
  retained <- fetch_basketball_game(index, cache, request = request)
  stopifnot(calls == 0L, nrow(retained$teams) == 2L)
  request <- function(source, attempts) {calls <<- calls + 1L; fixture}
  fixed <- fetch_basketball_game(index, cache, repair_players = TRUE, request = request)
  stopifnot(calls == 1L, nrow(fixed$players) == 10L, is.null(fixed$player_error))
})
cat("PASS: one HTTP-boundary repair validates before replacing raw bytes; failed player repair retains usable teams\n")

local({
  output <- tempfile("basketball-generation-"); dir.create(output)
  on.exit(unlink(output, recursive = TRUE))
  audit <- list(team_rows = nrow(result$teams), player_rows = nrow(result$players))
  basketball_commit(result$teams, result$players, audit, output)
  paths <- file.path(output, c("basketball_team_boxes.csv", "basketball_player_boxes.csv", "basketball_source_audit.json"))
  before <- tools::md5sum(paths)
  loaded <- read_basketball_tables(output)
  stopifnot(nrow(loaded$teams) == 2L, nrow(loaded$players) == 10L)
  # Player validation failure must occur before ANY destination replacement.
  empty <- result$players[FALSE, ]; bad_audit <- list(team_rows = 2L, player_rows = 0L)
  stopifnot(inherits(try(basketball_commit(result$teams, empty, bad_audit, output), silent = TRUE), "try-error"),
    identical(before, tools::md5sum(paths)))
  revised <- result$teams; revised$venue_city <- "Revised fixture city"
  for (fail_at in 2:3) {
    calls <- 0L
    replace <- function(from, to) {
      calls <<- calls + 1L
      if (calls == fail_at) stop("Mock publication failure")
      file.rename(from, to)
    }
    stopifnot(inherits(try(basketball_commit(revised, result$players, audit, output, replace), silent = TRUE), "try-error"),
      identical(before, tools::md5sum(paths)), nrow(read_basketball_tables(output)$players) == 10L)
  }
  # A reader rejects a mixed generation even when row counts still agree.
  write.csv(revised, paths[1], row.names = FALSE, na = "")
  stopifnot(inherits(try(read_basketball_tables(output), silent = TRUE), "try-error"))
})
cat("PASS: candidate validation precedes publication; replacement/audit failures roll back all bytes; reader rejects mixed generations\n")
