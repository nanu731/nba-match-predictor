# Test the actual server at feed boundaries; never call the remote service here.
app_environment <- new.env(parent = globalenv())
sys.source("app.R", envir = app_environment)
app_environment$prospective_resume <- function(...) NULL
app_environment$prospective_lock <- function(...) stop("Fixed cohort disabled at offline test boundary")
app_environment$prospective_observe <- app_environment$prospective_issue <- app_environment$prospective_read <- function(...) stop("No production cohort access in tests")
app_environment$load_basketball_live_report <- function(...) list(ready = FALSE, reason = "V2 disabled by offline test boundary")
app_environment$prepare_basketball_live <- function(...) list(ready = FALSE, reason = "Offline fixture")
# Keep every server test away from the real forecast database.
app_environment$prediction_log <- function(...) data.frame()
coverage_observations <- list()
app_environment$record_schedule_coverage <- function(games, model_id, issued, reasons) {
  coverage_observations[[length(coverage_observations) + 1L]] <<- list(games = games, issued = issued, reasons = reasons)
  invisible(nrow(games))
}
app_environment$schedule_coverage <- function(...) data.frame()
app_environment$load_team_identity <- function(...) list(data = data.frame(team_id = character(), logo = character()),
  retrieved_at = NA_character_, stale = FALSE, error = NULL)
stopifnot(app_environment$date_range_label(as.Date("2026-11-04")) == "Nov 04 – Nov 11, 2026",
  app_environment$date_range_label(as.Date("2026-12-28")) == "Dec 28, 2026 – Jan 04, 2027")
stopifnot(grepl("05:08 PM EST", app_environment$time_label("2026-11-03T22:08Z")),
  grepl("date only", app_environment$time_label("2026-11-03")),
  app_environment$time_label(NA_character_) == "Unknown time")
stopifnot(app_environment$report_age_label("2026-11-03T22:08Z", as.Date("2026-11-04")) == "1 day old",
  app_environment$report_age_label("2026-11-04T00:08Z", as.Date("2026-11-04")) == "1 day old",
  app_environment$report_age_label(NA_character_, as.Date("2026-11-04")) == "age unknown")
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
  stopifnot(grepl("Hypothetical game date:", html_text(output$custom_result)), length(saved) == 1L)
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
  stopifnot(prospective()$counts$resolved == 0L, prospective()$counts$pending == 0L, prospective()$counts$excluded == 1L,
    !grepl("awaiting_result", text), length(saved) == saved_before_cancellation)
})
cat("PASS: canceled schedules reach the displayed prospective evaluation without a completed result\n")

# Feedback-driven UI boundaries: fixtures stay in memory and all writes are mocked.
fixture_game$status <- "STATUS_SCHEDULED"
other_game <- fixture_game
other_game$game_id <- "other-scheduled-fixture"
other_game$home_id <- "3"; other_game$away_id <- "4"
other_game$home_team <- "New Orleans Pelicans"; other_game$away_team <- "Chicago Bulls"
app_environment$load_schedule <- function(...) list(data = rbind(fixture_game, other_game),
  retrieved_at = "2026-11-04T12:00:00Z", stale = FALSE, error = NULL)
fixture_ledger <- data.frame(game_id = rep(fixture_game$game_id, 2), model_id = "logistic:fixture-hash",
  issued_at = format(Sys.time() - c(120, 60), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  tipoff_utc = fixture_game$tipoff_utc, home_id = fixture_game$home_id, away_id = fixture_game$away_id,
  probability = c(.6, .7), inputs = '{"coverage_verified":true}')
legacy_forecast <- fixture_ledger[1, ]
legacy_forecast$model_id <- "logistic:legacy-hash"
legacy_forecast$inputs <- '{"coverage_verified":false}'
legacy_forecast$probability <- .9
fixture_ledger <- rbind(fixture_ledger, legacy_forecast)
app_environment$prediction_log <- function(limit = 1000L) fixture_ledger
app_environment$load_availability <- function(...) list(data = data.frame(
  team_id = "1", team = "Atlanta Hawks", athlete_id = c("same-player", "same-player", NA),
  athlete = c("Report fixture", "Report fixture", "Legacy fixture"),
  status = c("Unknown (conflicting reports)", "Unknown (conflicting reports)", "Pretend old derived status"),
  reported_status = c("Out", "Questionable", NA), identity_conflict = c(TRUE, TRUE, FALSE),
  comment_conflict = FALSE, reported_at = c("2026-11-04T10:00:00Z", "2026-11-04T11:00:00Z", NA),
    detail = c("First source comment", "Second source comment", "Legacy source comment"),
    player_news_url = c("https://www.espn.com/nba/player/news/_/id/fixture-player", NA, NA)),
  retrieved_at = "2026-11-04T12:00:00Z", stale = FALSE, error = NULL)
app_environment$load_news <- function(...) list(data = data.frame(id = as.character(1:7),
  headline = paste("Headline fixture", 1:7), published = "2026-11-04T12:00:00Z",
  url = paste0("https://www.espn.com/nba/story/", 1:7)),
  retrieved_at = "2026-11-04T12:00:00Z", stale = FALSE, error = NULL)
stopifnot(grepl("Loading games and player reports", as.character(app_environment$ui)),
  grepl("Today", as.character(app_environment$ui)),
  grepl("Guide", as.character(app_environment$ui)),
  !grepl('id="(basketball_scope|basketball_method|fixed_cohort|historical_summary|save_status)"', as.character(app_environment$ui)),
  !grepl("Local basketball analysis|Refresh &amp; offline use|Today’s teams", as.character(app_environment$ui)),
  grepl("Atlanta Hawks has a result-based team-strength rating 2.0 rating units higher than Boston Celtics",
    app_environment$factor_sentence("Prior rating difference", 2, "Atlanta Hawks", "Boston Celtics")))
shiny::testServer(app_environment$server, {
  session$flushReact()
  stopifnot(isTRUE(initial_ready()))
  session$setInputs(schedule_team = "1")
  filtered <- html_text(output$schedule)
  stopifnot(grepl("Atlanta Hawks", filtered), !grepl("New Orleans Pelicans", filtered),
    grepl("Favored", filtered), grepl("Home", filtered), grepl("Away", filtered),
    grepl("Home win chance", filtered), grepl("Away win chance", filtered),
    grepl("Why this pick?", filtered, fixed = TRUE), !grepl("Win tier:|Research version:|Inputs through|Factor definitions", filtered))
  session$setInputs(schedule_team = "__all__")
  stopifnot(grepl("New Orleans Pelicans", html_text(output$schedule)))
  session$setInputs(home = "1", away = "2", matchup_date = as.character(fixture_day), compare = 1L)
  comparison_text <- html_text(output$custom_result)
  stopifnot(grepl("Boston Celtics at Atlanta Hawks", comparison_text), grepl("Hypothetical game date:", comparison_text))
  stopifnot(!grepl("Using results through|Inputs through|Calculated:", comparison_text), grepl("Why this pick?", comparison_text, fixed = TRUE))
  render_count <- 0L
  observe({ output$custom_result; render_count <<- render_count + 1L })
  session$flushReact()
  previous_count <- render_count
  session$elapse(60000)
  stopifnot(render_count == previous_count)
  rejected_date <- as.character(fixture_day + 20)
  session$setInputs(matchup_date = rejected_date, compare = 2L)
  stopifnot(identical(input$matchup_date, rejected_date),
    grepl("You chose", html_text(output$custom_result)),
    grepl(app_environment$date_range_label(), html_text(output$custom_result), fixed = TRUE))
  session$setInputs(matchup_date = as.character(fixture_day), compare = 3L)
  stopifnot(grepl("Hypothetical game date:", html_text(output$custom_result)))
  session$setInputs(availability_team = "__all__")
  availability_text <- html_text(output$availability)
  stopifnot(grepl("Out", availability_text), grepl("Questionable", availability_text),
    grepl("Conflicting same-player reports", availability_text), grepl("First source comment", availability_text),
    grepl("Second source comment", availability_text), grepl("Availability unknown", availability_text),
    !grepl("Pretend old derived status", availability_text),
    grepl("Player news: Report fixture", availability_text), !grepl("Unknown time|age unknown", availability_text))
  stopifnot(grepl("Show all 7 headlines", html_text(output$news_controls)),
    grepl("Showing 6 of 7 headlines", html_text(output$news)))
  session$setInputs(news_all = TRUE)
  stopifnot(grepl("Headline fixture 7", html_text(output$news)))
  fewer_news <- isolate(news_feed()); fewer_news$data <- head(fewer_news$data, 6)
  news_feed(fewer_news); session$flushReact()
  stopifnot(is.null(output$news_controls))
  stopifnot(grepl("2025–26", html_text(output$historical_summary)), grepl("always favored the home team", html_text(output$historical_summary)), grepl("68.3%", html_text(output$historical_summary)),
    grepl("55.4%", html_text(output$historical_summary)))
  ledger_text <- html_text(output$ledger)
  first_records <- strsplit(ledger_text, "<details>", fixed = TRUE)[[1]][1]
  stopifnot(grepl("Logistic regression", first_records), grepl("60.0%", first_records),
    !grepl("70.0%", first_records), !grepl("90.0%", first_records), !grepl("fixture-hash", first_records),
    grepl("fixture-hash", ledger_text), nrow(prospective()$forecasts) == 2L,
    sum(!is.na(prospective()$forecasts$ledger_row)) == 1L)
})
cat("PASS: team filtering, favorite/venue labels, dated comparison, original reports/conflicts, counted news, historical summary, first-eligible ledger\n")

# Cosmetic feed fields are optional and untrusted; they never change a forecast.
source_badge <- app_environment$team_badge(data.frame(home_abbreviation = "ATL", home_color = "123456"), "home")
stopifnot(grepl("ATL", as.character(source_badge)), identical(source_badge$attribs$style, "--team-color:#123456;--team-ink:#ffffff"),
  identical(app_environment$team_badge(data.frame(home_abbreviation = "ATL", home_color = "ffffff"), "home")$attribs$style,
    "--team-color:#ffffff;--team-ink:#000000"))
stopifnot(grepl("is-long", app_environment$team_badge(data.frame(home_abbreviation = "UTAH"), "home")$attribs$class),
  grepl("is-very-long", app_environment$team_badge(data.frame(home_abbreviation = "ABCDE"), "home")$attribs$class))
bad_badge <- app_environment$team_badge(data.frame(home_abbreviation = "<script>", home_color = "red;display:none"), "home")
stopifnot(is.null(bad_badge$attribs$style), identical(bad_badge$children[[1]], "H"),
  identical(app_environment$team_badge(NULL, "away")$children[[1]], "A"))
# The away favorite gets the same emphasis as a home favorite; roles stay explicit.
away_favorite <- app_environment$team_score_rows("Home fixture", "Away fixture", .2)
stopifnot(!grepl("is-favored", away_favorite$children[[1]]$attribs$class),
  grepl("is-favored", away_favorite$children[[2]]$attribs$class),
  grepl("80.0%", as.character(away_favorite$children[[2]])),
  grepl("Home", as.character(away_favorite)), grepl("Away", as.character(away_favorite)))
cat("PASS: optional team identity is escaped/validated, H/A fallbacks work, away favorites receive equal emphasis\n")

logo <- "https://a.espncdn.com/i/teamlogos/nba/500/atl.png"
logo_badge <- app_environment$team_badge(list(home_logo = logo), "home", fallback = FALSE)
stopifnot(logo_badge$attribs$class == "team-logo", logo_badge$children[[1]]$attribs$src == logo,
  logo_badge$children[[1]]$attribs$alt == "", "hidden" %in% names(logo_badge$children[[2]]$attribs),
  is.null(app_environment$team_badge(list(home_logo = "https://evil.example/logo.png"), "home", fallback = FALSE)))
catalogue <- data.frame(team_id = "1", logo = logo)
stopifnot(app_environment$matchup_metadata(NULL, "1", "2", catalogue)$home_logo == logo,
  is.null(app_environment$matchup_metadata(NULL, "1", "2", catalogue)$away_logo))
cat("PASS: official logo markup retains full-name accessibility and a hidden image-failure fallback; catalogue works without a schedule\n")

local({
  keys <- c("home", "rating_diff", "margin_diff", "rest_diff", "b2b_diff")
  model <- list(fit = list(method = "logistic", scale = stats::setNames(rep(1, 5), keys),
    coefficients = c(.2, .1, .6, 0, -.4)))
  result <- list(available = TRUE, probability = plogis(.5), factors = data.frame(
    factor = c("Prior rating difference", "Recent scoring margin difference", "Rest difference", "Back-to-back difference"),
    value = c(400, 15, 0, 1)))
  drivers <- app_environment$logistic_drivers(model, result)
  stopifnot(isTRUE(all.equal(drivers$contribution, c(.2, .1, .6, 0, -.4))),
    drivers$signal[which.max(drivers$contribution)] == "recent scoring margins",
    drivers$signal[which.min(drivers$contribution)] == "back-to-back schedule")
  result$probability <- plogis(.3)
  neutral <- app_environment$logistic_drivers(model, result, list(neutral_site = TRUE))
  stopifnot(neutral$contribution[1] == 0,
    is.null(app_environment$logistic_drivers(model, result)))
  model$fit$method <- "neural_net"
  stopifnot(is.null(app_environment$logistic_drivers(model, result)))
})
cat("PASS: explanations reconstruct the saved probability, rank fitted effects rather than raw values, respect neutral court and suppress incompatible models\n")

home_favorite <- as.character(app_environment$team_score_rows("Home fixture", "Away fixture", .6))
stopifnot(grepl("60.0%", home_favorite, fixed = TRUE), grepl("40.0%", home_favorite, fixed = TRUE),
  !grepl("0.6%", home_favorite, fixed = TRUE), !grepl("0.4%", home_favorite, fixed = TRUE))
cat("PASS: public probability text converts both 0–1 values to percentages\n")

# Compare reuses only supplied team identity, including reversed venue roles.
metadata_fixture <- data.frame(home_id = "1", away_id = "2", home_abbreviation = "ATL", away_abbreviation = "BOS",
  home_color = "123456", away_color = "654321")
reversed <- app_environment$matchup_metadata(metadata_fixture, "2", "1")
stopifnot(identical(reversed$home_abbreviation, "BOS"), identical(reversed$away_abbreviation, "ATL"),
  identical(reversed$home_color, "654321"), length(app_environment$matchup_metadata(data.frame(), "1", "2")) == 0L,
  is.null(app_environment$team_badge(NULL, "home", fallback = FALSE)))

# Started games remain visible but cannot displace eligible upcoming forecasts.
started_game <- fixture_game
started_game$status <- "STATUS_IN_PROGRESS"
started_game$tipoff_utc <- format(Sys.time() - 3600, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
later_game <- other_game
later_game$game_id <- "later-pregame-fixture"
later_game$home_id <- "5"; later_game$away_id <- "6"
later_game$home_team <- "Cleveland Cavaliers"; later_game$away_team <- "Dallas Mavericks"
later_game$tipoff_utc <- format(Sys.time() + 10800, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
app_environment$load_schedule <- function(...) list(data = rbind(later_game, started_game, other_game),
  retrieved_at = "2026-11-04T12:00:00Z", stale = FALSE, error = NULL)
shiny::testServer(app_environment$server, {
  session$flushReact()
  text <- html_text(output$schedule)
  position <- function(value) regexpr(value, text, fixed = TRUE)[1]
  stopifnot(position("Upcoming pregame estimates") > 0,
    position("Upcoming pregame estimates") < position("Other games · no pregame estimate"),
    position("Chicago Bulls at New Orleans Pelicans") < position("Dallas Mavericks at Cleveland Cavaliers"),
    position("Dallas Mavericks at Cleveland Cavaliers") < position("Boston Celtics at Atlanta Hawks"),
    grepl("no pregame estimate", text, ignore.case = TRUE), grepl("Player reports", text))
  duplicate_started <- started_game; duplicate_started$game_id <- "second-started-fixture"
  changed_feed <- schedule_feed(); changed_feed$data <- rbind(changed_feed$data, duplicate_started)
  schedule_feed(changed_feed); session$flushReact()
  shared_message <- app_environment$game_block_reason(started_game)
  text <- html_text(output$schedule)
  stopifnot(lengths(regmatches(text, gregexpr(shared_message, text, fixed = TRUE))) == 1L)
  changed_feed$data$neutral_site[changed_feed$data$game_id == "second-started-fixture"] <- NA
  schedule_feed(changed_feed); session$flushReact()
  text <- html_text(output$schedule)
  stopifnot(grepl(shared_message, text, fixed = TRUE), grepl("Venue is unconfirmed", text, fixed = TRUE))
  session$setInputs(availability_team = "__all__")
  stopifnot(!grepl('id="availability_all"', html_text(output$availability), fixed = TRUE))
})
cat("PASS: metadata lookup preserves source identity, empty Compare identity omits badges, future estimates lead chronologically, started games remain visible\n")

local({
  score <- list(available = TRUE, home_points = 111.2, away_points = 110.8, total = 222, margin = .4)
  text <- as.character(app_environment$score_preview_ui(score, "Home fixture", "Away fixture", .4))
  stopifnot(grepl("Projected score", text, fixed = TRUE),
    grepl("Rounded averages are level", text), grepl("favor different teams", text),
    grepl("not an exact-score prediction", text), !grepl("111.2", text, fixed = TRUE))
  unavailable <- as.character(app_environment$score_preview_ui(list(available = FALSE,
    reason = "Fixture insufficient history"), "Home", "Away", .6))
  stopifnot(grepl("Fixture insufficient history", unavailable), !grepl("expected-points", unavailable))
})

app_environment$live_history <- function(...) {
  value <- app_environment$historical_games()
  extra <- value[seq_len(10), ]
  extra$game_id <- paste0("score-ui-fixture-", seq_len(10))
  extra$game_date <- as.character(fixture_day - 10:1)
  extra$home_id <- "1"; extra$away_id <- "2"
  extra$home_score <- 110 + seq_len(10); extra$away_score <- 105 + seq_len(10)
  extra$season <- as.integer(format(fixture_day, "%Y")) - as.integer(as.integer(format(fixture_day, "%m")) < 7)
  extra$season_type <- 2L; extra$completed <- TRUE; extra$neutral_site <- FALSE
  value <- rbind(value, extra)
  attr(value, "coverage_verified") <- TRUE
  attr(value, "recent_retrieved_at") <- "2026-11-04T12:00:00Z"
  value
}
app_environment$load_schedule <- function(...) list(data = fixture_game, stale = FALSE,
  retrieved_at = "2026-11-04T12:00:00Z", error = NULL)
saved <- list()
shiny::testServer(app_environment$server, {
  session$flushReact()
  text <- html_text(output$schedule)
  stopifnot(grepl("Projected score", text, fixed = TRUE),
    length(saved) == 1L, isTRUE(saved[[1]]$inputs$experimental_score$available),
    nzchar(saved[[1]]$inputs$experimental_score$model_id),
    is.finite(saved[[1]]$inputs$experimental_score$home_points))
  invalid_score <- score_model(); invalid_score$cutoff_date <- as.character(fixture_day)
  score_model(invalid_score); data_revision(data_revision() + 1L)
  session$flushReact()
  text <- html_text(output$schedule)
  stopifnot(grepl("Score unavailable", text), grepl("Home win chance", text))
  stale <- schedule_feed(); stale$stale <- TRUE; schedule_feed(stale)
  session$flushReact()
  text <- html_text(output$schedule)
  stopifnot(grepl("schedule is cached or stale", text), !grepl("Projected score", text, fixed = TRUE),
    grepl("Atlanta Hawks", text))
})
cat("PASS: experimental score UI distinguishes averages and model disagreement, archives unrounded points, and preserves win estimates when scores withhold\n")

stopifnot(!app_environment$calculate_rotation_context(NULL, NULL, NULL)$ready)
original_availability_loader <- app_environment$load_availability
app_environment$load_availability <- function(...) {
  value <- original_availability_loader(...)
  value$retrieved_at <- app_environment$utc_now()
  value
}
app_environment$calculate_rotation_context <- function(game, history, feed, uncertain = FALSE) {
  rows <- data.frame(name = paste("Rotation fixture", 1:6), minutes = rep(40, 6),
    projected_minutes = c(0, rep(48, 5)), minute_change = c(-40, rep(8, 5)))
  team <- list(ready = FALSE, reason = "Fixture player has no fitted effect", rotation = rows,
    allocations = data.frame(minutes = 8))
  list(ready = FALSE, teams = stats::setNames(list(team, team), c(game$home_id, game$away_id)),
    game = game, uncertain = uncertain)
}
saved <- list()
shiny::testServer(app_environment$server, {
  session$flushReact()
  session$setInputs(context_game = fixture_game$game_id)
  session$setInputs(rotation_run = 1L, rotation_uncertain = FALSE)
  session$flushReact()
  text <- html_text(output$rotation_result)
  stopifnot(grepl("Fixture player has no fitted effect", text), grepl("Inferred rotation", text),
    grepl("Rotation fixture 1", text), grepl("not confirmed coaching decisions", text),
    !grepl("Combined team-strength change", text), length(saved) == 1L)
  session$setInputs(rotation_uncertain = TRUE)
  stopifnot(grepl("Inputs changed", html_text(output$rotation_result)), length(saved) == 1L)
  session$setInputs(rotation_uncertain = FALSE)
  expired <- rotation_result()
  expired$value$teams[[1]]$roster_retrieved_at <- format(Sys.time() - 25 * 3600,
    "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  rotation_result(expired); session$flushReact()
  stopifnot(grepl("injury or roster snapshot is now too old", html_text(output$rotation_result)))
})
cat("PASS: replacement panel preserves inferred minutes when numeric effects withhold and invalidates changed assumptions without changing forecasts\n")
