source("R/model.R")
source("R/score_model.R")

# Invented scores below are hand-worked test fixtures, never benchmark evidence.
score_fixture <- function(n = 12L) data.frame(game_id = paste0("score-test-", seq_len(n)),
  game_date = as.Date("2026-10-01") + seq_len(n) - 1L,
  home_id = "A", away_id = "B", home_score = 99 + seq_len(n), away_score = 89 + seq_len(n),
  completed = TRUE, season = 2026L, season_type = 2L, neutral_site = FALSE)
expect_error <- function(expression) stopifnot(inherits(tryCatch({force(expression); NULL}, error = function(e) e), "error"))
design <- jsonlite::fromJSON("data/score_design.json", simplifyVector = FALSE)
validate_score_design(design)
bad_design <- design; bad_design$settings$ridge <- 0.02
expect_error(validate_score_design(bad_design))
bad_design <- design; bad_design$settings$bootstrap_seed <- 20261104L
expect_error(validate_score_design(bad_design))
bad_design <- design; bad_design$settings$forest_mtry_max <- NULL
expect_error(validate_score_design(bad_design))
bad_design <- design; bad_design$window <- 20L
expect_error(validate_score_design(bad_design))
bad_design <- design; bad_design$minimum_current_season_games_per_team <- 4L
expect_error(validate_score_design(bad_design))
bad_design <- design; bad_design$training_weighting <- "season decay"
expect_error(validate_score_design(bad_design))
bad_design <- design; bad_design$candidates_in_simplicity_order <- rev(bad_design$candidates_in_simplicity_order)
expect_error(validate_score_design(bad_design))
bad_design <- design; bad_design$selection <- "drop failed windows and choose best remaining mean"
expect_error(validate_score_design(bad_design))
bad_design <- design; bad_design$symmetry <- "unconstrained"
expect_error(validate_score_design(bad_design))
cat("PASS: changed settings, seeds, history rules and selection/symmetry policies are rejected\n")

games <- score_fixture()
features <- build_score_features(games)
stopifnot(!any(features$score_eligible[1:5]), all(features$score_eligible[6:12]),
  features$home_current_n[6] == 5, features$away_current_n[6] == 5,
  features$home_recent_for[6] == 102, features$home_recent_against[6] == 92,
  features$away_recent_for[6] == 92, features$away_recent_against[6] == 102,
  features$scoring_environment[6] == 194,
  features$home_recent_for[12] == 105.5, features$away_recent_for[12] == 95.5,
  features$scoring_environment[12] == 201)
cat("PASS: hand-worked point totals, five-game eligibility and previous-ten window\n")

changed <- games
changed$home_score[6:12] <- 500:506
changed$away_score[6:12] <- 1:7
input_names <- c("home_current_n", "away_current_n", "home_recent_for", "away_recent_for",
  "home_recent_against", "away_recent_against", "scoring_environment", model_feature_names)
stopifnot(identical(features[1:6, input_names], build_score_features(changed)[1:6, input_names]))
same_day <- games[6, ]; same_day$game_id <- "same-date-fixture"
same_day$home_score <- 999; same_day$away_score <- 1
replayed <- build_score_features(rbind(games, same_day))
stopifnot(identical(unlist(features[6, input_names], use.names = FALSE),
  unlist(replayed[6, input_names], use.names = FALSE)),
  replayed$home_current_n[13] == 5, replayed$scoring_environment[13] == 194)
new_season <- games[1, ]; new_season$game_id <- "next-season"
new_season$game_date <- as.Date("2027-10-01"); new_season$season <- 2027L
reset <- tail(build_score_features(rbind(games, new_season)), 1)
stopifnot(!reset$score_eligible, reset$home_current_n == 0, reset$away_current_n == 0,
  reset$margin_diff == 0)
cat("PASS: same-day/future outcomes cannot enter features; season counts reset\n")

fixture_model <- list(selected_model = "league_mean", cutoff_date = "2026-09-30",
  fit = list(method = "league_mean", total_mean = 194, venue = 10))
one <- predict_score_matchup(fixture_model, games, "A", "B", "2026-10-06")
stopifnot(one$available, one$home_points == 102, one$away_points == 92,
  one$total == 194, one$margin == 10)
forward <- predict_score_matchup(fixture_model, games, "A", "B", "2026-10-07", neutral_site = FALSE)
future <- changed; future$home_score[1:6] <- games$home_score[1:6]
future$away_score[1:6] <- games$away_score[1:6]
stopifnot(identical(forward, predict_score_matchup(fixture_model, future, "A", "B", "2026-10-07", neutral_site = FALSE)))
neutral_history <- games; neutral_history$neutral_site[6] <- TRUE
neutral <- predict_score_matchup(fixture_model, neutral_history, "A", "B", "2026-10-06")
stopifnot(neutral$available, neutral$home_points == 97, neutral$away_points == 97,
  neutral$inputs$home_advantage == 0,
  !predict_score_matchup(fixture_model, neutral_history, "A", "B", "2026-10-06", neutral_site = FALSE)$available)
stopifnot(!predict_score_matchup(fixture_model, games, "A", "A", "2026-10-06")$available,
  !predict_score_matchup(fixture_model, games, "A", "B", "2026-09-30", FALSE)$available,
  !predict_score_matchup(fixture_model, games, "A", "B", "2026-10-05")$available,
  !predict_score_matchup(fixture_model, games, "NEW", "B", "2026-10-06", FALSE)$available,
  !predict_score_matchup(fixture_model, games, "A", "B", "2026-10-20")$available,
  !predict_score_matchup(fixture_model, games, "A", "B", "2026-10-06", NA)$available)
negative <- fixture_model; negative$fit$total_mean <- -100
nonfinite <- fixture_model; nonfinite$fit$total_mean <- Inf
broken <- fixture_model; broken$fit$method <- "unknown"
stopifnot(!predict_score_matchup(negative, games, "A", "B", "2026-10-06")$available,
  !predict_score_matchup(nonfinite, games, "A", "B", "2026-10-06")$available,
  !predict_score_matchup(broken, games, "A", "B", "2026-10-06")$available)
expect_error(fit_score_candidate("ols", features[6, ]))
cat("PASS: scheduled neutral venue, cutoff/history checks and invalid-output withholding\n")

benchmark <- jsonlite::fromJSON("data/score_benchmark.json")
predictions <- read.csv("data/score_predictions.csv", stringsAsFactors = FALSE)
stopifnot(identical(benchmark$metrics$model, score_candidate_names),
  !benchmark$selection_uses_2025_26,
  max(as.Date(predictions$game_date)) <= as.Date("2025-04-13"),
  all(table(predictions$model) == sum(benchmark$coverage$eligible)),
  !anyDuplicated(predictions[c("game_id", "model")]),
  identical(score_hash("data/score_predictions.csv"), benchmark$predictions$sha256))
# Recalculate evidence from the saved per-game rows, rather than trusting the report.
for (name in benchmark$metrics$model[benchmark$metrics$status == "success"]) {
  rows <- predictions[predictions$model == name, ]
  reference <- predictions[predictions$model == benchmark$selected_model, ]
  stopifnot(identical(rows$game_id, reference$game_id), all(rows$available))
  actual <- score_metrics(rows$home_score, rows$away_score, rows$home_points, rows$away_points)
  expected <- unlist(benchmark$metrics[benchmark$metrics$model == name, names(actual)], use.names = FALSE)
  stopifnot(max(abs(actual - expected)) < 1e-8)
}
cat("PASS: identical development cohorts, saved metric evidence and no final-season score evaluation\n")

model <- load_score_model()
loaded_prediction <- predict_score_matchup(model, games, "A", "B", "2026-10-06")
stopifnot(loaded_prediction$available,
  abs(loaded_prediction$total - loaded_prediction$home_points - loaded_prediction$away_points) < 1e-12,
  abs(loaded_prediction$margin - loaded_prediction$home_points + loaded_prediction$away_points) < 1e-12)
copy <- tempfile(fileext = ".rds"); saveRDS(model, copy)
stopifnot(identical(loaded_prediction,
  predict_score_matchup(readRDS(copy), games, "A", "B", "2026-10-06")))
# Corrupted model bytes fail the manifest before prediction.
corrupt <- model; corrupt$fit$total_coefficients[1] <- corrupt$fit$total_coefficients[1] + 1
saveRDS(corrupt, copy)
expect_error(load_score_model(copy))
# Even a matching model-byte hash cannot bypass stale source/config/input identities.
corrupt <- model; corrupt$identities[["R/score_model.R"]] <- strrep("0", 64)
saveRDS(corrupt, copy)
manifest <- jsonlite::fromJSON("data/score_benchmark.json", simplifyVector = FALSE)
manifest$artifact$sha256 <- score_hash(copy); manifest$identities <- corrupt$identities
manifest_path <- tempfile(fileext = ".json")
jsonlite::write_json(manifest, manifest_path, auto_unbox = TRUE)
expect_error(load_score_model(copy, manifest_path))
# Missing keys in both manifests must fail, not turn identity verification into an empty loop.
corrupt <- model; corrupt$identities[["data/benchmark.json"]] <- NULL
saveRDS(corrupt, copy)
manifest <- jsonlite::fromJSON("data/score_benchmark.json", simplifyVector = FALSE)
manifest$artifact$sha256 <- score_hash(copy); manifest$identities <- corrupt$identities
jsonlite::write_json(manifest, manifest_path, auto_unbox = TRUE)
expect_error(load_score_model(copy, manifest_path))
corrupt$identities <- NULL; saveRDS(corrupt, copy)
manifest$artifact$sha256 <- score_hash(copy); manifest$identities <- NULL
jsonlite::write_json(manifest, manifest_path, auto_unbox = TRUE)
expect_error(load_score_model(copy, manifest_path))
# The saved prediction evidence is required even when model and source hashes agree.
manifest <- jsonlite::fromJSON("data/score_benchmark.json", simplifyVector = FALSE)
manifest$predictions$sha256 <- strrep("0", 64)
jsonlite::write_json(manifest, manifest_path, auto_unbox = TRUE)
expect_error(load_score_model("data/score_model.rds", manifest_path))
initial <- jsonlite::fromJSON("data/score_initial_benchmark.json")
stopifnot(identical(benchmark$selected_model, initial$selected_model),
  identical(benchmark$predictions$sha256, initial$predictions$sha256),
  identical(benchmark$provenance$initial_benchmark_sha256, score_hash("data/score_initial_benchmark.json")),
  isTRUE(all.equal(benchmark$metrics, initial$metrics, tolerance = 1e-10)),
  identical(benchmark$seeds$fitting_seed, 20261104L), identical(benchmark$seeds$bootstrap_seed, 104L))
cat("PASS: reload, required identity manifests, prediction hashes and unchanged initial evidence\n")

# Check each numerical construction with one fitted development window, without tuning.
history <- read.csv("data/history.csv", stringsAsFactors = FALSE)
training <- build_score_features(history[as.Date(history$game_date) <= as.Date("2024-04-14"), ])
training <- training[training$score_eligible, ]
a <- tail(training, 1); a$home_advantage <- 0
b <- a
b$home_id <- a$away_id; b$away_id <- a$home_id
b[model_feature_names] <- -a[model_feature_names]
b$home_recent_for <- a$away_recent_for; b$away_recent_for <- a$home_recent_for
b$home_recent_against <- a$away_recent_against; b$away_recent_against <- a$home_recent_against
fits <- list()
for (name in score_candidate_names) {
  fit <- fit_score_candidate(name, training, fits); fits[[name]] <- fit
  x <- predict_score_candidate(fit, a); y <- predict_score_candidate(fit, b)
  stopifnot(max(abs(x - y[, 2:1, drop = FALSE])) < 1e-9)
  # Perspective reversal also reverses signed venue, while keeping the same physical court.
  a$home_advantage <- 1; b$home_advantage <- -1
  x <- predict_score_candidate(fit, a); y <- predict_score_candidate(fit, b)
  stopifnot(max(abs(x - y[, 2:1, drop = FALSE])) < 1e-9)
  a$home_advantage <- 0; b$home_advantage <- 0
}
cat("PASS: all ten candidates preserve point/total/margin symmetry at neutral and signed venues\n")
