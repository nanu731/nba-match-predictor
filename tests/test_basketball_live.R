source("R/historical_availability.R")
scope <- new.env(parent = globalenv())
sys.source("R/basketball_live.R", envir = scope)
scope$utc_now <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
today <- as.Date(format(Sys.time(), "%Y-%m-%d", tz = "America/New_York"))
history <- data.frame(game_id = c("99000001", "99000002"), game_date = today - 2:1,
  home_id = "1", away_id = "2", home_score = 110, away_score = 100,
  completed = TRUE, season = as.integer(format(today, "%Y")) - as.integer(format(today, "%m") < "07"),
  season_type = 2L, cup_final = FALSE, neutral_site = FALSE)
attr(history, "coverage_verified") <- TRUE
same <- history; same$game_date <- as.character(same$game_date)
stopifnot(identical(scope$basketball_live_hash_history(history), scope$basketball_live_hash_history(same)))

scope$load_basketball_live_report <- function() list(ready = TRUE, model = list(
  model_sha256 = "fixture-only", cutoff_date = "2026-04-12", feature_state = list(kind = "fixture"),
  identities = list("data/history.csv" = "fixture-history", "data/basketball_team_boxes.csv" = "fixture-teams",
    "data/basketball_player_boxes.csv" = "fixture-players")))
scope$basketball_game_index <- function(x) { x$game_date <- as.Date(x$game_date); x }
scope$basketball_live_tables <- function() list(teams = data.frame(), players = data.frame())
calls <- 0L
original_loader <- scope$load_basketball_live_report
scope$load_basketball_live_report <- function() list(ready = TRUE, model = list(
  selected = list(win = "frozen_reference", score = "frozen_reference"), injury_fits = list()))
retained <- scope$prepare_basketball_live(history, fetch = FALSE)
stopifnot(!retained$ready, grepl("retained", retained$reason), calls == 0L)
scope$load_basketball_live_report <- original_loader
scope$fetch_basketball_game <- function(game, fetch, repair_players = FALSE) {
  calls <<- calls + 1L
  teams <- game[rep(1L, 2L), ]; teams$game_date <- as.character(teams$game_date)
  teams$team_id <- c(game$home_id, game$away_id)
  players <- teams; players$player_id <- c("fixture-player-1", "fixture-player-2")
  list(teams = teams, players = players, retrieved_at = scope$utc_now(), source_url = "https://example.invalid/fixture", player_error = NULL)
}
path <- tempfile(fileext = ".rds")
first <- scope$prepare_basketball_live(history, fetch = FALSE, max_new_games = 1L, cache_path = path)
stopifnot(first$ready, calls == 1L, length(first$pending_games) == 1L)
second <- scope$prepare_basketball_live(history, force = TRUE, fetch = FALSE, max_new_games = 1L, cache_path = path)
stopifnot(second$ready, calls == 2L, length(second$pending_games) == 0L, nrow(second$teams) == 4L)
scope$prepare_basketball_live(history, fetch = FALSE, cache_path = path) |> invisible()
stopifnot(calls == 2L)
changed <- history; changed$home_score[1] <- 111
third <- scope$prepare_basketball_live(changed, force = TRUE, fetch = FALSE, cache_path = path)
stopifnot(third$ready, calls == 3L,
  all(third$teams$home_score[third$teams$game_id == history$game_id[1]] == 111))
unverified <- history; attr(unverified, "coverage_verified") <- FALSE
stopifnot(!scope$prepare_basketball_live(unverified)$ready, calls == 3L,
  !scope$prepare_basketball_live(history, max_new_games = -1)$ready)
unlink(path)

# A valid team box must not conceal a failed player box on the next refresh.
original_fetch <- scope$fetch_basketball_game
scope$basketball_live_cache <- new.env(parent = emptyenv())
scope$fetch_basketball_game <- function(game, fetch, repair_players = FALSE) {
  value <- original_fetch(game, fetch, repair_players)
  value$players <- data.frame(); value$player_error <- "fixture incomplete players"
  value
}
path <- tempfile(fileext = ".rds")
partial <- scope$prepare_basketball_live(history, force = TRUE, fetch = FALSE, cache_path = path)
stopifnot(partial$ready, nrow(partial$teams) == 4L,
  length(partial$pending_team_games) == 0L, length(partial$pending_player_games) == 2L)
scope$fetch_basketball_game <- original_fetch
repaired <- scope$prepare_basketball_live(history, force = TRUE, fetch = FALSE, cache_path = path)
stopifnot(repaired$ready, nrow(repaired$teams) == 4L, nrow(repaired$players) == 4L,
  length(repaired$pending_games) == 0L, !anyDuplicated(repaired$teams[c("game_id", "team_id")]))
unlink(path)

# Mock only the prepared-data and feature boundaries; no remote call or fit occurs.
prepared <- list(ready = TRUE, reason = NULL, signature = "fixture", history = history,
  teams = data.frame(), players = data.frame(), checkpoint = list(kind = "fixture"), date_states = list(),
  source_ids = list(), pending_games = character(), failures = list(), retrieved_at = scope$utc_now(),
  model = list(cutoff_date = "2026-04-12"))
scope$prepare_basketball_live <- function(...) {
  if (exists("prepared", scope$basketball_live_cache, inherits = FALSE)) scope$basketball_live_cache$prepared else prepared
}
scope$basketball_live_cache <- new.env(parent = emptyenv())
builds <- 0L
scope$build_basketball_features <- function(games, ...) {
  builds <<- builds + 1L
  attr(games, "basketball_state") <- list(as_of_date = max(as.Date(games$game_date)))
  attr(games, "state") <- list(kind = "advanced-fixture")
  games
}
scope$basketball_matchup_from_state <- function(state, fixture) fixture
scope$availability_utc <- availability_utc
reports <- 0L
scope$basketball_current_availability <- function(...) {
  reports <<- reports + 1L
  list(ready = FALSE, reason = "Fixture actual report is stale", snapshot = NULL)
}
game <- history[1, ]; game$game_id <- "99000003"; game$game_date <- today
game$completed <- FALSE; game$home_score <- game$away_score <- NA_real_
game$status <- "STATUS_SCHEDULED"
game$tipoff_utc <- format(Sys.time() + 7200, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
one <- scope$basketball_live_context(game, history)
game$game_id <- "99000004"
two <- scope$basketball_live_context(game, history)
stopifnot(one$ready, two$ready, builds == 1L, reports == 2L,
  !one$injury_ready, one$horizon == "core", grepl("stale", one$injury_reason))
game$hypothetical <- TRUE
stopifnot(scope$basketball_live_context(game, history)$ready, reports == 2L)
game$completed <- TRUE
stopifnot(!scope$basketball_live_context(game, history)$ready, builds == 1L)
cat("PASS: live source limits/cache reconciliation, shared date profiles, coverage checks and explicit stale/hypothetical injury fallbacks\n")
