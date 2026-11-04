# Test the actual server at feed boundaries; never call the remote service here.
app_environment <- new.env(parent = globalenv())
sys.source("app.R", envir = app_environment)
coverage_observations <- list()
app_environment$record_schedule_coverage <- function(games, model_id, issued, reasons) {
  coverage_observations[[length(coverage_observations) + 1L]] <<- list(games = games, issued = issued, reasons = reasons)
  invisible(nrow(games))
}
app_environment$schedule_coverage <- function(...) data.frame()
stopifnot(grepl("05:08 PM EST", app_environment$time_label("2026-11-03T22:08Z")),
  grepl("date only", app_environment$time_label("2026-11-03")),
  app_environment$time_label(NA_character_) == "Unknown time")
calls <- 0L
fixture_day <- as.Date(format(Sys.time(), "%Y-%m-%d", tz = "America/New_York"))
app_environment$today_ny <- function() fixture_day
app_environment$live_history <- function(force = FALSE) {
  value <- app_environment$historical_games()
  attr(value, "recent_retrieved_at") <- "2026-11-04T12:00:00Z"
  attr(value, "coverage_verified") <- TRUE
  value
}
app_environment$load_schedule <- function(date, force = FALSE) {
  calls <<- calls + 1L
  list(data = app_environment$empty_schedule(), retrieved_at = "2026-11-04T12:00:00Z", stale = FALSE, error = NULL)
}
app_environment$load_news <- app_environment$load_availability <- function(force = FALSE)
  list(data = data.frame(), retrieved_at = "2026-11-04T12:00:00Z", stale = FALSE, error = NULL)
shiny::testServer(app_environment$server, {
  session$flushReact()
  stopifnot(calls == 1L)
  session$elapse(60000)
  stopifnot(calls == 1L)
  session$elapse(14 * 60000)
  stopifnot(calls == 2L)
  session$setInputs(refresh = 1L)
  stopifnot(calls == 3L)
  fixture_day <<- fixture_day + 1
  session$elapse(60000)
  stopifnot(calls == 4L)
})
cat("PASS: status clock does not refresh feeds every minute; 15-minute/manual/day-change refresh works\n")

# Exercise nonempty schedule, custom feedback, invalidation, and failure withholding.
fixture_day <- as.Date(format(Sys.time() + 7200, "%Y-%m-%d", tz = "America/New_York"))
fixture_game <- data.frame(game_id = "scheduled-fixture", tipoff_utc = format(Sys.time() + 7200,
  "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), game_date = as.character(fixture_day),
  home_id = "1", away_id = "2", home_team = "Atlanta Hawks", away_team = "Boston Celtics",
  home_score = 0, away_score = 0, status = "STATUS_SCHEDULED", completed = FALSE,
  season = as.integer(format(fixture_day, "%Y")) - as.integer(as.integer(format(fixture_day, "%m")) < 7),
  season_type = 2L, neutral_site = FALSE, cup_final = FALSE)
missing_results <- FALSE
history_calls <- 0L
saved <- list()
app_environment$load_schedule <- function(date, force = FALSE)
  list(data = fixture_game, retrieved_at = "2026-11-04T12:00:00Z", stale = FALSE, error = NULL)
app_environment$live_history <- function(force = FALSE) {
  history_calls <<- history_calls + 1L
  value <- app_environment$historical_games()
  attr(value, "recent_retrieved_at") <- "2026-11-04T12:00:00Z"
  attr(value, "coverage_verified") <- !missing_results
  attr(value, "fixture_revision") <- history_calls
  if (missing_results) attr(value, "recent_feed_error") <- "Missing current results fixture"
  value
}
app_environment$save_prediction <- function(game, probability, model_id, inputs = list()) {
  saved[[length(saved) + 1L]] <<- list(game = game$game_id, probability = probability, inputs = inputs)
  TRUE
}
html_text <- function(value) if (is.list(value)) value$html else as.character(value)
shiny::testServer(app_environment$server, {
  selector_updates <- list()
  original_send <- session$sendInputMessage
  session$sendInputMessage <- function(inputId, message) {
    if (inputId %in% c("home", "away")) selector_updates[[inputId]] <<- message
    original_send(inputId, message)
  }
  session$flushReact()
  stopifnot(length(saved) == 1L, is.finite(saved[[1]]$probability),
    isTRUE(saved[[1]]$inputs$coverage_verified))
  text <- html_text(output$schedule)
  stopifnot(grepl("Atlanta Hawks", text), grepl("%", text), !grepl("Estimate unavailable", text))
  session$setInputs(home = "1", away = "1", matchup_date = as.character(fixture_day), compare = 1L)
  stopifnot(grepl("Choose two different teams", html_text(output$custom_result)))
  session$setInputs(home = "1", away = "2", compare = 2L)
  stopifnot(grepl("Hypothetical comparison calculated", html_text(output$custom_result)), length(saved) == 1L)
  session$setInputs(away = "3")
  stopifnot(grepl("Matchup changed", html_text(output$custom_result)))
  session$setInputs(home = "2")
  selector_updates <- list()
  session$setInputs(refresh = 1L)
  stopifnot(identical(as.character(selector_updates$home$value), "2"),
    identical(as.character(selector_updates$away$value), "3"))
  saved_before_failure <- length(saved)
  missing_results <<- TRUE
  session$setInputs(refresh = 2L)
  stopifnot(grepl("Comparison withheld", html_text(output$custom_result)),
    grepl("Recent results are unavailable", html_text(output$schedule)), length(saved) == saved_before_failure)
  latest <- tail(coverage_observations, 1)[[1]]
  stopifnot(!unname(latest$issued[fixture_game$game_id]),
    nzchar(unname(latest$reasons[fixture_game$game_id])))
})
cat("PASS: scheduled estimates, same-team feedback, custom invalidation, and missing-results withholding\n")

# A canceled schedule must reach the displayed evaluator, even without a final.
missing_results <- FALSE
fixture_game$status <- "STATUS_CANCELED"
saved_before_cancellation <- length(saved)
app_environment$prediction_log <- function(...) data.frame(game_id = fixture_game$game_id,
  model_id = "fixture-model", issued_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  tipoff_utc = fixture_game$tipoff_utc, home_id = fixture_game$home_id,
  away_id = fixture_game$away_id, probability = .6, inputs = '{"coverage_verified":true}')
shiny::testServer(app_environment$server, {
  session$flushReact()
  text <- html_text(output$prospective)
  stopifnot(grepl("0 resolved · 0 pending · 1 excluded", text),
    !grepl("awaiting_result", text), length(saved) == saved_before_cancellation)
})
cat("PASS: canceled schedules reach the displayed prospective evaluation without a completed result\n")
