source("R/data.R")
source("R/store.R")
# Known source-record totals expose a syntactically successful missing-results feed.
games <- data.frame(game_id = "fixture-result", season = 2026L, completed = TRUE,
  home_id = "1", away_id = "2", home_score = 110, away_score = 100,
  game_date = "2026-10-31", tipoff_utc = "2026-11-01T03:30:00Z", status = "STATUS_FINAL",
  season_type = 2L, neutral_site = FALSE, cup_final = FALSE)
records <- data.frame(team_id = as.character(1:30), wins = 0L, losses = 0L, games_played = 0L)
records$wins[1] <- 1L; records$losses[2] <- 1L; records$games_played[1:2] <- 1L
stopifnot(validate_result_coverage(games, records, 2026L))
stopifnot(inherits(try(validate_result_coverage(games[FALSE, ], records, 2026L), silent = TRUE), "try-error"))
zero_records <- records
zero_records[c("wins", "losses", "games_played")] <- 0L
stopifnot(validate_result_coverage(games[FALSE, ], zero_records, 2026L))
path <- tempfile(fileext = ".sqlite")
accepted <- data.frame(game_id = c("accepted-1", "accepted-2"))
invisible(cached_feed("results:fixture", function() accepted, path = path, validate = validate_result_snapshot))
shortened <- cached_feed("results:fixture", function() accepted[1, , drop = FALSE],
  force = TRUE, path = path, validate = validate_result_snapshot)
stopifnot(shortened$stale, nrow(shortened$data) == 2L, !is.null(shortened$error))
unlink(path)
cat("PASS: empty/shortened results withhold forecasts; legitimate zero-game season is allowed\n")

# An October game finalizes after midnight: manual November refresh must recover it.
store_environment <- new.env(parent = globalenv())
sys.source("R/store.R", envir = store_environment)
store_environment$Sys.time <- function() as.POSIXct("2026-11-01T12:00:00Z", tz = "UTC")
store_environment$historical_games <- function() games[FALSE, ]
store_environment$cached_feed <- function(key, fetch, force = FALSE, ttl = 900, ...) {
  value <- if (startsWith(key, "records:")) records else
    if (key == "results:202610" && force) games else games[FALSE, ]
  list(data = value, retrieved_at = "2026-11-01T12:00:00Z", stale = FALSE, error = NULL)
}
stale_month <- store_environment$live_history()
refreshed_month <- store_environment$live_history(force = TRUE)
stopifnot(!isTRUE(attr(stale_month, "coverage_verified")),
  isTRUE(attr(refreshed_month, "coverage_verified")), nrow(refreshed_month) == 1L)
cat("PASS: manual refresh recovers a late-finished previous-month game\n")
