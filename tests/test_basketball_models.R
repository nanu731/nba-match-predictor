.libPaths(c(".R-library", .libPaths()))
source("R/model.R"); source("R/score_model.R")
source("R/basketball_features.R"); source("R/basketball_injury_features.R")
source("R/basketball_model.R")
expect_failure <- function(expression) stopifnot(inherits(tryCatch(force(expression), error = function(e) e), "error"))

# Hand-computed diagnostic: .5*.3 - .1*.2 = .13; average = .085.
raw <- data.frame(rating_diff = 9, rest_days_diff = 3, continuity_diff = .4)
for (side in c("home", "away")) for (name in basketball_rate_names) raw[[paste0(side, "_raw_", name)]] <- .25
raw$home_raw_ortg <- 110; raw$away_raw_ortg <- 100
raw$home_raw_three_rate <- .5; raw$away_raw_three_rate <- .1
raw$home_raw_allow_three_accuracy <- .2; raw$away_raw_allow_three_accuracy <- .3
unprocessed <- basketball_v2_raw_profiles(raw)
stopifnot(abs(unprocessed$adjusted_ortg_diff - 10) < 1e-12,
  abs(unprocessed$style_three_diff - .13) < 1e-12, abs(unprocessed$style_three_mean - .085) < 1e-12,
  identical(unprocessed[c("rating_diff", "rest_days_diff", "continuity_diff")], raw[c("rating_diff", "rest_days_diff", "continuity_diff")]))
unknown_raw <- raw; unknown_raw$home_raw_three_rate <- NA_real_
stopifnot(is.na(basketball_v2_raw_profiles(unknown_raw)$style_three_diff))
cat("PASS: raw-profile diagnostic changes only joint processing and downstream style products\n")

# Synthetic arithmetic fixtures are test inputs, never experimental evidence.
set.seed(19)
n <- 240L
x <- data.frame(game_id = paste0("synthetic-", seq_len(n)), game_date = as.Date("2023-10-01") + seq_len(n),
  season = 2023L, completed = TRUE, home_id = "1", away_id = "2", neutral_site = FALSE,
  season_type = 2L, cup_final = FALSE, home_advantage = 1,
  rating_diff = rnorm(n), margin_diff = rnorm(n), rest_diff = rnorm(n), b2b_diff = rep(c(-1, 0, 1), length.out = n),
  scoring_environment = 220 + rnorm(n, sd = 10), legacy_win_eligible = TRUE, legacy_total_eligible = TRUE)
x$home_score <- 112 + 5 * x$rating_diff + rnorm(n, sd = 7)
x$away_score <- 108 - 3 * x$rating_diff + rnorm(n, sd = 7)
for (target in c("win", "score")) {
  fit <- fit_basketball_v2(x, target, "ridge_legacy")
  row <- x[1:3, ]; mirrored <- row
  for (name in fit$spec$features$margin) mirrored[[name]] <- -mirrored[[name]]
  p <- basketball_v2_predict_fit(fit, row); q <- basketball_v2_predict_fit(fit, mirrored)
  if (target == "win") stopifnot(max(abs(p + q - 1)) < 1e-12) else
    stopifnot(max(abs(p[, 1] - q[, 2])) < 1e-10, max(abs(rowSums(p) - rowSums(q))) < 1e-10)
  for (kind in if (target == "win") "win" else c("total", "margin")) {
    terms <- basketball_v2_engine_predict(fit[[kind]], row, TRUE)
    raw <- basketball_v2_engine_predict(fit[[kind]], row)
    stopifnot(max(abs(rowSums(terms$terms) - terms$sum)) < 1e-12,
      max(abs(terms$sum - if (kind == "win") stats::qlogis(raw) else raw)) < 1e-10)
  }
  unknown <- row; unknown$rating_diff[1] <- NA_real_
  expect_failure(basketball_v2_predict_fit(fit, unknown))
  # A prediction batch cannot alter transforms fitted exclusively on training.
  changed <- row; changed$scoring_environment <- changed$scoring_environment + 1000
  invisible(basketball_v2_predict_fit(fit, changed))
  stopifnot(identical(fit, unserialize(serialize(fit, NULL))))
}
cat("PASS: signed symmetry, coherent totals, exact contributions and unknown-input rejection\n")
for (family in c("xgboost", "random_forest")) for (target in c("win", "score")) {
  spec <- basketball_v2_spec("ridge_legacy"); spec$family <- family
  fit <- fit_basketball_v2(x, target, "ridge_legacy", spec)
  row <- x[1:3, ]; mirrored <- row
  for (name in spec$features$margin) mirrored[[name]] <- -mirrored[[name]]
  p <- basketball_v2_predict_fit(fit, row); q <- basketball_v2_predict_fit(fit, mirrored)
  if (target == "win") stopifnot(max(abs(p + q - 1)) < 1e-12) else
    stopifnot(max(abs(p[, 1] - q[, 2])) < 1e-10, max(abs(rowSums(p) - rowSums(q))) < 1e-10)
  path <- tempfile(fileext = ".rds"); saveRDS(fit, path)
  stopifnot(max(abs(basketball_v2_predict_fit(readRDS(path), row) - p)) < 1e-12)
}
cat("PASS: bounded tree win/margin symmetry, total symmetry and persisted prediction identity\n")


win <- fit_basketball_v2(x, "win", "ridge_legacy")
score <- fit_basketball_v2(x, "score", "ridge_legacy")
model <- list(version = "basketball-v2-1", selected = list(win = "ridge_legacy", score = "ridge_legacy"),
  fits = list(win = win, score = score), injury_fits = list(), cutoff_date = "2026-04-12")
row <- x[1, ]; row$completed <- FALSE; row$game_date <- as.Date("2026-11-05")
p <- predict_basketball_v2(model, row)
stopifnot(p$available, p$win_available, p$score_available, p$win_tier == "core")
past <- row; past$game_date <- as.Date("2026-04-12")
stopifnot(!predict_basketball_v2(model, past)$available)
unknown <- row; unknown$rating_diff <- NA_real_
stopifnot(!predict_basketball_v2(model, unknown)$available)
unsupported <- row; unsupported$cup_final <- TRUE
stopifnot(!predict_basketball_v2(model, unsupported)$available)
frozen <- model; frozen$selected <- list(win = "frozen_reference", score = "frozen_reference"); frozen$fits <- list()
stopifnot(!predict_basketball_v2(frozen, row)$available,
  grepl("explicit original-model fallback", predict_basketball_v2(frozen, row)$win_reason))
cat("PASS: inference cutoff, scope, missingness and explicit frozen fallback\n")
injured <- x; injured$injury_eligible <- TRUE
for (k in seq_along(basketball_injury_margin_names)) {
  injured[[basketball_injury_margin_names[k]]] <- sin(seq_len(n) / k) / 10
  injured[[basketball_injury_total_names[k]]] <- cos(seq_len(n) / k) / 10
}
addon <- fit_basketball_v2(injured, "win", "ridge_legacy", basketball_v2_spec("ridge_legacy", injury = TRUE))
injury_row <- injured[1, c("game_id", "injury_eligible", basketball_injury_margin_names, basketball_injury_total_names)]
only_addon <- frozen; only_addon$injury_fits <- list(win = addon)
p <- predict_basketball_v2(only_addon, row, injury_row)
stopifnot(p$win_available, p$win_tier == "injury", p$win_model == "ridge_legacy_injury_addon", !p$score_available)
missing_injury <- injury_row; missing_injury[[basketball_injury_margin_names[1]]] <- NA_real_
stopifnot(!predict_basketball_v2(only_addon, row, missing_injury)$win_available)
core_addon <- model; core_addon$injury_fits <- list(win = addon)
stopifnot(predict_basketball_v2(core_addon, row, missing_injury)$win_tier == "core")
wrong_event <- injury_row; wrong_event$game_id <- "another-event"
stopifnot(!predict_basketball_v2(only_addon, row, wrong_event)$win_available)
cat("PASS: injury event identity, actual active-model labels and explicit core/frozen fallbacks\n")


# Selection uses identical observed games and cannot consume the assessment.
ids <- paste0("selection-", seq_len(600L)); dates <- as.Date("2024-10-22") + rep(0:149, each = 4)
y <- rep(c(0, 1), 300)
rows <- do.call(rbind, lapply(basketball_v2_candidates, function(name) {
  correct <- if (name == "frozen_reference") .5 else if (name == "ridge_legacy") .52 else .65
  data.frame(game_id = ids, game_date = dates, split = "development", fold = rep(1:3, each = 200),
    model = name, eligible = TRUE, available = TRUE, home_score = ifelse(y, 110, 100), away_score = 105,
    probability = ifelse(y, correct, 1 - correct))
}))
selection <- basketball_v2_select(rows, "win")
stopifnot(selection$selected == "ridge_fundamentals", selection$common_n == 600L)
partial <- rows; partial$eligible[partial$model == "ridge_style" & partial$fold == 1] <- FALSE
stopifnot(basketball_v2_select(partial, "win")$status == "no_eligible_champion")
failed <- rows; failed$available[failed$model == "ridge_fundamentals"] <- FALSE
stopifnot(basketball_v2_select(failed, "win")$selected == "ridge_player_history")
score_rows <- rows
error <- ifelse(score_rows$model == "frozen_reference", 4, ifelse(score_rows$model == "ridge_legacy", 3.9, 2))
score_rows$home_points <- score_rows$home_score + error
score_rows$away_points <- score_rows$away_score + error
stopifnot(basketball_v2_select(score_rows, "score")$selected == "ridge_fundamentals")
# A numerically best replacement can still fail the predeclared practical gain.
tiny <- rows; tiny$probability <- ifelse(tiny$home_score > tiny$away_score, .5001, .4999)
tiny$probability[tiny$model == "frozen_reference"] <- .5
stopifnot(basketball_v2_select(tiny, "win")$selected == "frozen_reference")
assessment <- rows; assessment$split <- "assessment"
expect_failure(basketball_v2_select(assessment, "win"))
future <- rows; future$game_date <- as.Date("2025-11-01")
expect_failure(basketball_v2_select(future, "win"))
zero <- basketball_v2_paired(rep(0, 600), dates)
stopifnot(zero$mean == 0, zero$se == 0, zero$upper == 0)
cat("PASS: same-cohort fixed-gate selection, failed candidate exclusion and no assessment reselection\n")

# Original score-reference eligibility remains independent of enriched-box flags.
history <- read.csv("data/history.csv", stringsAsFactors = FALSE,
  colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
history <- history[history$completed & history$season_type == 2 & !history$cup_final, ]
windows <- jsonlite::fromJSON("data/benchmark.json")$split_metadata$validation_windows
reference <- build_score_features(history[as.Date(history$game_date) <= as.Date(max(windows$validation_end)), ])
original_predictions <- read.csv("data/score_predictions.csv", stringsAsFactors = FALSE, colClasses = c(game_id = "character"))
original_predictions <- original_predictions[original_predictions$model == jsonlite::fromJSON("data/score_benchmark.json")$selected_model, ]
validation <- reference$game_date >= as.Date(min(windows$validation_start)) & reference$score_eligible
stopifnot(sum(reference$score_eligible) > 0L, sum(validation) == 1152L,
  setequal(as.character(reference$game_id[validation]), as.character(original_predictions$game_id)),
  max(reference$game_date) == as.Date("2025-04-13"))
assessment_reference <- build_score_features(history)
assessment_eligible <- assessment_reference$season == 2025 & assessment_reference$score_eligible
stopifnot(sum(assessment_eligible) > 0L, sum(assessment_reference$season == 2025) == 1230L)
cat("PASS: original score reference reconstructs nonempty development and assessment eligibility without enriched flags; no reference fits run\n")

if (file.exists("data/basketball_v2_benchmark.json")) {
  loaded <- load_basketball_model()
  stopifnot(identical(loaded$selection_uses_2025_26, FALSE), loaded$cutoff_date == "2026-04-12")
  # Corrupt copies test trust boundaries while all sealed files stay untouched.
  report <- jsonlite::fromJSON("data/basketball_v2_benchmark.json", simplifyVector = FALSE)
  temporary_report <- tempfile(fileext = ".json"); temporary_model <- tempfile(fileext = ".rds")
  bad <- report; bad$identities[[1]] <- paste(rep("0", 64), collapse = "")
  jsonlite::write_json(bad, temporary_report, auto_unbox = TRUE)
  expect_failure(load_basketball_model(benchmark_path = temporary_report))
  bad <- report; bad$identities[[1]] <- NULL
  jsonlite::write_json(bad, temporary_report, auto_unbox = TRUE)
  expect_failure(load_basketball_model(benchmark_path = temporary_report))
  bad_model <- readRDS("data/basketball_v2_model.rds"); bad_model$feature_state$kind <- "wrong"
  saveRDS(bad_model, temporary_model)
  bad <- report; bad$artifact$sha256 <- basketball_v2_hash(temporary_model)
  jsonlite::write_json(bad, temporary_report, auto_unbox = TRUE)
  expect_failure(load_basketball_model(temporary_model, temporary_report))
  bad_model <- readRDS("data/basketball_v2_model.rds"); bad_model$configuration$version <- "wrong"
  saveRDS(bad_model, temporary_model)
  bad <- report; bad$artifact$sha256 <- basketball_v2_hash(temporary_model)
  jsonlite::write_json(bad, temporary_report, auto_unbox = TRUE)
  expect_failure(load_basketball_model(temporary_model, temporary_report))
  bad <- report; bad$predictions$sha256 <- paste(rep("0", 64), collapse = "")
  jsonlite::write_json(bad, temporary_report, auto_unbox = TRUE)
  expect_failure(load_basketball_model(benchmark_path = temporary_report))
  cat("PASS: persisted reload and missing/corrupt source, configuration and evidence manifests\n")
} else cat("SKIP: persisted-artifact checks await completed audited benchmark; synthetic engine checks passed\n")
