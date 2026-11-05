# Pure application-boundary fixtures; no network, fitting, or database writes.
v2_app <- new.env(parent = globalenv())
sys.source("app.R", envir = v2_app)
original <- list(available = TRUE, probability = .6, model_id = "logistic:frozen-fixture", win_method = "logistic",
  score = list(available = TRUE, home_points = 110.25, away_points = 108.75, total = 219, margin = 1.5,
    model_id = "score:ols:frozen-fixture"))
artifact <- list(version = "basketball-v2-fixture", model_sha256 = paste(rep("a", 64), collapse = ""),
  selected = list(win = "ridge_style", score = "xgboost_style"), cutoff_date = "2026-04-12")
prediction <- list(win_available = TRUE, score_available = TRUE, probability = .7,
  home_points = 109.123456789, away_points = 112.234567891,
  total = 221.35802468, margin = -3.111111102,
  win_model = "ridge_style", score_model = "xgboost_style", win_tier = "core", score_tier = "core",
  win_bundle = "style", score_bundle = "style", win_reason = "Core fixture", score_reason = "Core score fixture", contributions = list())
merged <- v2_app$apply_basketball_v2_result(original, prediction, artifact, "early")
stopifnot(merged$probability == .7, merged$score$home_points == prediction$home_points,
  grepl("basketball-v2-fixture:win:ridge_style:core:early:", merged$model_id, fixed = TRUE),
  grepl("basketball-v2-fixture:score:xgboost_style:core:early:", merged$score$model_id, fixed = TRUE),
  merged$model_id != original$model_id, merged$research$win_active, merged$research$score_active)
fallback <- prediction; fallback$win_available <- FALSE; fallback$win_model <- "frozen_reference"
fallback$win_reason <- "Frozen reference retained"
partial <- v2_app$apply_basketball_v2_result(original, fallback, artifact)
stopifnot(identical(partial$probability, original$probability), identical(partial$source_model_id, original$model_id), grepl(":frozen_reference:", partial$model_id, fixed = TRUE),
  !partial$research$win_active, partial$research$score_active)
invalid <- v2_app$apply_basketball_v2_result(original, prediction, list(version = artifact$version, model_sha256 = "invalid"))
stopifnot(identical(invalid$probability, original$probability), identical(invalid$score, original$score))
injury <- prediction; injury$win_tier <- injury$score_tier <- "injury"
early <- v2_app$apply_basketball_v2_result(original, injury, artifact, "early", injury_allowed = FALSE)
late <- v2_app$apply_basketball_v2_result(original, injury, artifact, "final120", injury_allowed = TRUE)
stopifnot(!early$research$win_active, !early$research$score_active, late$research$win_active,
  late$research$score_active, late$model_id != merged$model_id)
contributions <- list(terms = matrix(c(.2, .3), nrow = 1, dimnames = list(NULL, c("venue", "rating"))),
  sum = .5, units = "log_odds")
stopifnot(!is.null(v2_app$basketball_contributions_ui(contributions, .5, "Actual fixture")),
  is.null(v2_app$basketball_contributions_ui(contributions, .6, "Wrong reconstruction")))
score_text <- as.character(v2_app$score_preview_ui(merged$score, "Home fixture", "Away fixture", .7))
stopifnot(grepl("Boosted-tree model", score_text), !grepl("Two linear regressions", score_text),
  grepl("favor different teams", score_text), !grepl("Actual combined-points contributions", score_text))
cat("PASS: V2 per-target fallback, model/tier/horizon identity, full score precision, injury gate and honest algorithm/contribution explanations\n")

# The actual Shiny server uses mocked live boundaries, not the public feeds.
fixture_tipoff <- Sys.time() + 180 * 60
fixture_day <- as.Date(format(fixture_tipoff, "%Y-%m-%d", tz = "America/New_York"))
fixture_game <- data.frame(game_id = "v2-server-fixture", game_date = as.character(fixture_day),
  tipoff_utc = format(fixture_tipoff, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  home_id = "1", away_id = "2", home_team = "Atlanta Hawks", away_team = "Boston Celtics",
  completed = FALSE, home_score = NA_real_, away_score = NA_real_, status = "STATUS_SCHEDULED",
  season = as.integer(format(fixture_day, "%Y")) - as.integer(as.integer(format(fixture_day, "%m")) < 7),
  season_type = 2L, neutral_site = FALSE, cup_final = FALSE)
prepared <- 0L; calls <- 0L; saved_v2 <- list(); received_injury <- list(); synthetic <- list()
source_failed <- FALSE; started_during_load <- FALSE; force_start <- FALSE; missing_report_time <- FALSE
v2_app$today_ny <- function() fixture_day
v2_app$verify_artifacts <- function(...) TRUE
fixture_report <- list(version = artifact$version, selected = artifact$selected, cutoff_date = artifact$cutoff_date,
  generated_at = "2026-11-05T12:00:00Z", injury = list(win = list(promoted = FALSE), score = list(promoted = FALSE)),
  sources = list(team_games = 3L, player_games = 3L, requested = 3L), summaries = list(
    `assessment:win:ridge_style` = list(split = "assessment", target = "win", model = "ridge_style", observed = 3L, issued = 2L, withheld = 1L,
      own = list(n = 2L, log_loss = .3, calibration_intercept = 0, calibration_slope = 1,
        calibration = data.frame(lower = 0, upper = .1, n = 2L, mean_probability = .05, observed_rate = .5, wilson_lower = .1, wilson_upper = .9)),
      common_reference_n = 2L, common_candidate = list(log_loss = .3), common_frozen = list(log_loss = .4), all_observed_fallback_pipeline = list(log_loss = .35))))
v2_app$load_basketball_live_report <- function(...) list(ready = TRUE, model = artifact, report = fixture_report)
v2_app$prepare_basketball_live <- function(...) {prepared <<- prepared + 1L; list(ready = TRUE)}
v2_app$basketball_live_context <- function(game, history, ...) {
  synthetic[[length(synthetic) + 1L]] <<- isTRUE(game$hypothetical)
  if (started_during_load) force_start <<- TRUE
  if (source_failed) return(list(ready = FALSE, reason = "Paired box source failed fixture"))
  list(ready = TRUE, features = game, injury_features = data.frame(game_id = game$game_id, injury_eligible = TRUE),
    injury_ready = TRUE, injury_reason = "Timestamped fixture report",
    report_time = if (missing_report_time || isTRUE(game$hypothetical)) NA_character_ else
      format(as.POSIXct(game$tipoff_utc, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC") - 121*60, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
    retrieved_at = "2026-11-05T12:01:00Z", source_ids = "verified fixture report")
}
v2_app$predict_basketball_v2 <- function(model, one_feature_row, injury_feature_row = NULL) {
  calls <<- calls + 1L
  received_injury[[length(received_injury) + 1L]] <<- list(row = injury_feature_row)
  result <- prediction
  if (!is.null(injury_feature_row)) result$win_tier <- result$score_tier <- "injury"
  result
}
v2_app$live_history <- function(...) {
  h <- v2_app$historical_games(); attr(h, "coverage_verified") <- TRUE; h
}
v2_app$predict_matchup <- function(...) list(available = TRUE, probability = .6, factors = data.frame(), reason = "Original fixture")
v2_app$load_score_model <- function(...) list(selected_model = "ols")
v2_app$predict_score_matchup <- function(...) original$score
v2_app$load_schedule <- function(...) list(data = fixture_game, retrieved_at = "2026-11-05T12:00:00Z", stale = FALSE, error = NULL)
v2_app$load_news <- v2_app$load_availability <- v2_app$load_team_identity <- function(...)
  list(data = data.frame(), retrieved_at = NA_character_, stale = FALSE, error = NULL)
v2_app$save_prediction <- function(game, probability, model_id, inputs, ...) {
  saved_v2[[length(saved_v2) + 1L]] <<- list(probability = probability, model_id = model_id, inputs = inputs); TRUE
}
v2_app$prediction_log <- v2_app$schedule_coverage <- function(...) data.frame()
v2_app$record_schedule_coverage <- function(...) invisible(TRUE)
original_block <- v2_app$game_block_reason
v2_app$game_block_reason <- function(game, now = Sys.time()) if (force_start) "Game started during V2 input loading" else original_block(game, now)
shiny::testServer(v2_app$server, {
  session$flushReact()
  stopifnot(prepared == 1L, length(saved_v2) == 1L, calls == 1L,
    grepl("basketball-v2-fixture:win:ridge_style:core:early:", saved_v2[[1]]$model_id, fixed = TRUE),
    identical(saved_v2[[1]]$inputs$experimental_score$home_points, prediction$home_points),
    is.null(received_injury[[1]]$row))
  guide <- output$basketball_method$html
  stopifnot(grepl("not a fresh untouched test", guide), grepl("Issued", guide), grepl("Withheld", guide),
    grepl("assessment calibration", guide), grepl("10.0% to 90.0%", guide))
  text <- output$schedule$html
  stopifnot(grepl("Working research V2", text), grepl("Boosted-tree model", text), !grepl("Two linear regressions", text))
  count_before <- length(saved_v2)
  custom <- isolate(infer("1", "2", fixture_day))
  stopifnot(isTRUE(custom$research$win_active), is.null(tail(received_injury, 1)[[1]]$row),
    isTRUE(tail(synthetic, 1)[[1]]), length(saved_v2) == count_before)
  source_failed <<- TRUE
  session$setInputs(refresh = 1L)
  fallback_result <- isolate(infer("1", "2", fixture_day, game = fixture_game))
  stopifnot(!fallback_result$research$win_active, !fallback_result$research$score_active,
    fallback_result$probability == .6, grepl(":frozen_reference:", fallback_result$model_id, fixed = TRUE),
    grepl("logistic:", fallback_result$source_model_id, fixed = TRUE),
    grepl("Paired box source failed", fallback_result$research$win_reason), prepared == 2L)
  source_failed <<- FALSE
  late_game <- fixture_game; late_game$tipoff_utc <- format(Sys.time()+60*60, "%Y-%m-%dT%H:%M:%SZ", tz="UTC")
  late <- isolate(infer("1", "2", fixture_day, game = late_game))
  stopifnot(identical(late$research$win_tier, "injury"), !is.null(tail(received_injury, 1)[[1]]$row))
  missing_report_time <<- TRUE
  no_timestamp <- isolate(infer("1", "2", fixture_day, game = late_game))
  stopifnot(identical(no_timestamp$research$win_tier, "core"), is.null(tail(received_injury, 1)[[1]]$row),
    grepl("timestamp", no_timestamp$research$sources$injury_reason))
  missing_report_time <<- FALSE
  started_during_load <<- TRUE
  after_start <- isolate(infer("1", "2", fixture_day, game = late_game))
  stopifnot(!isTRUE(after_start$available), grepl("started during", after_start$reason))
})
cat("PASS: Shiny V2 identity/precision, per-refresh preparation, source-error fallback, early/custom injury exclusion, final120 tier and post-load tipoff gate\n")

# A frozen-reference core can still have a promoted OLS injury score fit: label the actual engine.
ols_artifact <- artifact
ols_artifact$injury_fits <- list(score = list(spec = list(candidate = "ridge_legacy", family = "ols")))
ols_prediction <- injury; ols_prediction$score_model <- "frozen_reference"
ols_result <- v2_app$apply_basketball_v2_result(original, ols_prediction, ols_artifact, "final120", TRUE)
ols_text <- as.character(v2_app$score_preview_ui(ols_result$score, "Home", "Away", .7))
stopifnot(identical(ols_result$score$family, "ols"), grepl("Ordinary least-squares model", ols_text),
  !grepl("Regularized linear model", ols_text))
cat("PASS: promoted availability scores use the artifact’s actual engine family rather than the core candidate name
")

# A failed shared preparation is attempted once and cannot trigger per-card downloads.
source_failed <- started_during_load <- force_start <- FALSE
context_attempts <- 0L
v2_app$prepare_basketball_live <- function(...) list(ready = FALSE, reason = "Shared source preparation failed fixture")
v2_app$basketball_live_context <- function(...) {context_attempts <<- context_attempts + 1L; stop("Unexpected per-card source call")}
shiny::testServer(v2_app$server, {
  session$flushReact()
  result <- isolate(infer("1", "2", fixture_day, game = fixture_game))
  stopifnot(context_attempts == 0L, !result$research$win_active,
    grepl("Shared source preparation failed", result$research$win_reason))
  score_only <- list(available = FALSE, reason = "Win fixture unavailable", score = merged$score)
  text <- as.character(estimate_ui(score_only, "Home", "Away"))
  stopifnot(grepl("Win chance unavailable", text), grepl("expected-points", text), !grepl("Home win chance", text))
})
cat("PASS: failed preparation suppresses per-card source work; a valid independent score remains visible when win chance withholds\n")

tree_score <- merged$score; tree_score$context <- list(total = list(pace_mean = 98.25), margin = list(adjusted_ortg_diff = 7.5))
tree_text <- as.character(v2_app$score_preview_ui(tree_score, "Home", "Away", .7))
stopifnot(grepl("98.2500", tree_text), grepl("not estimated feature importance", tree_text),
  !grepl("Actual combined-points contributions", tree_text))
cat("PASS: nonlinear score explanations expose actual numeric context without inventing importance
")

reference_signal <- prediction
reference_signal$win_model <- reference_signal$score_model <- "frozen_reference"
reference_signal$probability <- .99
reference_result <- v2_app$apply_basketball_v2_result(original, reference_signal, artifact)
stopifnot(!reference_result$research$win_active, !reference_result$research$score_active,
  identical(reference_result$probability, original$probability),
  identical(reference_result$score$home_points, original$score$home_points))
cat("PASS: frozen_reference never substitutes an accidental reconstructed/in-sample output for the original forecast
")

# Read and verify the sealed real artifact; this test never fits or fetches data.
actual_app <- new.env(parent = globalenv())
sys.source("app.R", envir = actual_app)
actual_report <- actual_app$load_basketball_live_report()
stopifnot(isTRUE(actual_report$ready), identical(actual_report$model$selected$win, "frozen_reference"),
  identical(actual_report$model$selected$score, "frozen_reference"), !length(actual_report$model$injury_fits))
real_history <- actual_app$historical_games(); attr(real_history, "coverage_verified") <- TRUE
no_fit_context <- actual_app$prepare_basketball_live(real_history, fetch = FALSE)
stopifnot(!isTRUE(no_fit_context$ready), grepl("retained", no_fit_context$reason))
actual_signal <- actual_app$predict_basketball_v2(actual_report$model, fixture_game)
stopifnot(!actual_signal$win_available, !actual_signal$score_available)
retained <- actual_app$apply_basketball_v2_result(original, actual_signal, actual_report$model, "early")
stopifnot(retained$research$win_retained, retained$research$score_retained,
  identical(retained$probability, original$probability), identical(retained$score$home_points, original$score$home_points))
actual_app$load_basketball_live_report <- function(...) actual_report
actual_app$prepare_basketball_live <- function(...) no_fit_context
actual_app$live_history <- function(...) real_history
actual_app$load_schedule <- function(...) list(data = actual_app$empty_schedule(), stale = FALSE, error = NULL, retrieved_at = NA_character_)
actual_app$load_news <- actual_app$load_availability <- actual_app$load_team_identity <- function(...)
  list(data = data.frame(), stale = FALSE, error = NULL, retrieved_at = NA_character_)
actual_app$prediction_log <- actual_app$schedule_coverage <- function(...) data.frame()
actual_app$record_schedule_coverage <- function(...) invisible(TRUE)
shiny::testServer(actual_app$server, {
  session$flushReact()
  guide <- output$basketball_method$html
  card <- as.character(estimate_ui(retained, "Home fixture", "Away fixture"))
  stopifnot(grepl("original win and score models retained", card), !grepl("Working research V2 · Win", card, fixed = TRUE))
  stopifnot(grepl("Retained artifact / historical checkpoint cutoff", guide), !grepl("Refitted through", guide))
  stopifnot(grepl("original models retained", guide), grepl("not active forecast inputs", guide),
    grepl("fixed minimum: 500", guide), grepl("221 eligible / 163 issued", guide),
    grepl("497", guide), grepl("not a fresh untouched test", guide),
    grepl("original win and score specifications remain active", output$basketball_scope$html))
})
cat("PASS: sealed actual artifact retains both originals, skips no-fit context, and Guide reports 497/500 plus 221 eligible/163 issued without claiming active additions\n")
