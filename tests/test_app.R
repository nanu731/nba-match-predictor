# Test the actual server at feed boundaries; never call the remote service here.
app_environment <- new.env(parent = globalenv())
sys.source("app.R", envir = app_environment)
calls <- 0L
fixture_day <- as.Date(format(Sys.time(), "%Y-%m-%d", tz = "America/New_York"))
app_environment$today_ny <- function() fixture_day
app_environment$live_history <- function(force = FALSE) {
  value <- app_environment$historical_games()
  attr(value, "recent_retrieved_at") <- "2026-11-04T12:00:00Z"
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
