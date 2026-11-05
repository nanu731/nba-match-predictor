# Exercise the real Shiny observer and collector together; only feeds and model
# outputs are fixtures. Every database call below uses a temporary path.
scope <- new.env(parent = globalenv())
sys.source("app.R", envir = scope)
db_path <- tempfile(fileext = ".sqlite")
for (name in c("prospective_lock", "prospective_resume", "prospective_observe", "prospective_issue", "prospective_read")) {
  scope[[name]] <- local({
    implementation <- scope[[name]]
    function(...) implementation(..., path = db_path)
  })
}
now <- scope$utc_now()
day <- scope$today_ny()
game <- data.frame(game_id = "collector-integration-fixture",
  game_date = as.character(day), tipoff_utc = format(Sys.time() + 4*3600, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  home_id = "1", away_id = "2", home_team = "Atlanta Hawks", away_team = "Boston Celtics",
  home_score = 0, away_score = 0, completed = FALSE, status = "STATUS_SCHEDULED",
  season = as.integer(format(day, "%Y")) - as.integer(as.integer(format(day, "%m")) < 7),
  season_type = 2L, cup_final = FALSE, neutral_site = FALSE)
win_ready <- FALSE
scope$live_history <- function(...) {
  h <- scope$historical_games()
  attr(h, "coverage_verified") <- TRUE
  attr(h, "recent_retrieved_at") <- attr(h, "coverage_checked_at") <- scope$utc_now()
  h
}
scope$load_schedule <- function(...) list(data = game, stale = FALSE, error = NULL, retrieved_at = scope$utc_now())
scope$load_news <- scope$load_availability <- scope$load_team_identity <- function(...)
  list(data = data.frame(), stale = FALSE, error = NULL, retrieved_at = now)
scope$predict_matchup <- function(...) {
  lock <- scope$prospective_resume("basketball-v2-1-observed-first1000-v1")
  stopifnot(nrow(scope$prospective_read(lock)$cohort) == 1L)
  list(available = win_ready, probability = .6,
    factors = data.frame(), reason = if (win_ready) "Fixture issued" else "Fixture win unavailable")
}
scope$predict_score_matchup <- function(...) list(available = TRUE,
  home_points = 111.123456789, away_points = 105.987654321,
  total = 217.111111110, margin = 5.135802468, method = "ols", family = "ols")
scope$save_prediction <- function(...) TRUE
scope$record_schedule_coverage <- function(...) invisible(TRUE)
scope$prediction_log <- scope$schedule_coverage <- function(...) data.frame()
shiny::testServer(scope$server, {
  session$flushReact()
  locked <- isolate(cohort_lock())
  stopifnot(is.data.frame(locked), nrow(locked) == 1L)
  first <- scope$prospective_read(locked)
  stopifnot(nrow(first$cohort) == 1L, first$cohort$game_id == game$game_id,
    first$cohort$rank == 1L, nrow(first$issuances) == 1L,
    first$issuances$target == "score", first$issuances$horizon == "early",
    abs(first$issuances$home_points - 111.123456789) < 1e-12,
    grepl("^score:ols:", first$issuances$model_id))
  audits <- lapply(first$observations$source, jsonlite::fromJSON, simplifyVector = FALSE)
  stopifnot(any(vapply(audits, function(x) identical(x$attempt$forecast_reason, "Fixture win unavailable"), logical(1))))
  win_ready <<- TRUE
  session$setInputs(refresh = 1L)
  second <- scope$prospective_read(isolate(cohort_lock()))
  stopifnot(identical(first$cohort, second$cohort), nrow(second$issuances) == 2L,
    setequal(second$issuances$target, c("win", "score")),
    grepl("^logistic:", second$issuances$model_id[second$issuances$target == "win"]),
    identical(first$issuances, second$issuances[second$issuances$target == "score", , drop = FALSE]))
  guide <- output$fixed_cohort$html
  stopifnot(grepl("1 of 1,000", guide), grepl("Expected points", guide), grepl("No matched final outcomes yet", guide))
})
unlink(db_path)
cat("PASS: actual Shiny observer enrolls before inference, saves score-only output independently, and preserves cohort/first score on win recovery\n")
