source("R/model.R")

# Invented games are test fixtures only; never used in the benchmark.
fixture_games <- function() {
  data.frame(
    game_id = as.character(1:4),
    game_date = as.Date(c("2023-10-24", "2023-10-24", "2023-10-25", "2023-10-27")),
    home_id = c("A", "C", "A", "B"), away_id = c("B", "D", "C", "A"),
    home_score = c(110, 100, 90, 115), away_score = c(100, 105, 100, 109),
    completed = TRUE, season = 2023L, season_type = 2L
  )
}

games <- fixture_games()
features <- build_features(games)
changed <- games
changed$home_score[4] <- 999
stopifnot(identical(features[1:3, ], build_features(changed)[1:3, ]))
stopifnot(features$home_games_prior[1] == 0,
          features$home_games_prior[3] == 1,
          features$away_games_prior[3] == 1,
          features$b2b_diff[3] == 0,
          abs(features$margin_diff[3] - 1) < 1e-10)
cat("PASS: pregame features exclude current and future results\n")

neutral <- games
neutral$neutral_site <- TRUE
neutral_features <- build_features(neutral)
stopifnot(length(neutral_features$home_advantage) == 4,
          all(neutral_features$home_advantage == 0))
baseline <- fit_candidate("home_baseline", features[1:3, ])
stopifnot(predict_candidate(baseline, neutral_features)[1] == 0.5)
cat("PASS: neutral sites suppress home advantage\n")

season_games <- games[c(1, 4), ]
season_games$game_date[2] <- as.Date("2024-10-24")
season_games$season[2] <- 2024L
new_season <- build_features(season_games)
stopifnot(new_season$margin_diff[2] == 0,
          abs(new_season$rating_diff[2] - (-0.020376)) < 1e-5,
          new_season$rest_diff[2] == 0)
end_year_labels <- games
end_year_labels$season <- 2024L
stopifnot(identical(build_features(end_year_labels)$season, rep(2023L, 4)))
cat("PASS: new seasons shrink ratings, reset form, and normalize season labels\n")

set.seed(31)
training_fixture <- do.call(rbind, lapply(2023:2025, function(year) {
  n <- if (year == 2023) 120L else 60L
  dates <- as.Date(paste0(year, "-10-01")) + seq_len(n) - 1L
  home <- rep(c("A", "B", "C", "D"), length.out = n)
  away <- rep(c("C", "D", "B", "A"), length.out = n)
  margin <- sample(c(-12L, -5L, 4L, 10L), n, replace = TRUE)
  data.frame(game_id = paste(year, seq_len(n), sep = "-"), game_date = dates,
    home_id = home, away_id = away, home_score = 105L + margin,
    away_score = 105L, completed = TRUE, season = year, season_type = 2L)
}))
trained <- train_model(training_fixture)
changed_holdout <- training_fixture
held <- changed_holdout$season == 2025
changed_holdout$home_score[held] <- 210 - changed_holdout$home_score[held]
trained_changed <- train_model(changed_holdout)
stopifnot(identical(trained$selected_model, trained_changed$selected_model),
          identical(trained$validation, trained_changed$validation),
          trained$cutoff_date == "2024-11-29",
          !trained$split_metadata$selection_uses_holdout,
          identical(trained$fit$scale, trained_changed$fit$scale))
cat("PASS: final-season outcomes cannot influence selection or preprocessing\n")

first_holdout <- training_fixture[which(held)[1], ]
live <- predict_matchup(trained, training_fixture, first_holdout$home_id,
                       first_holdout$away_id, first_holdout$game_date)
historical_features <- build_features(training_fixture)
historical <- predict_candidate(trained$fit, historical_features[which(held)[1], ])
stopifnot(live$available, is.finite(live$probability), live$probability > 0,
          live$probability < 1, abs(live$probability - historical) < 1e-12,
          !predict_matchup(trained, training_fixture, "A", "A", as.Date("2025-10-01"))$available,
          !predict_matchup(trained, training_fixture, "NEW", "A", as.Date("2025-10-01"))$available,
          !predict_matchup(trained, training_fixture, "A", "B", as.Date("2024-11-29"))$available)
cat("PASS: live and historical features agree, invalid and in-sample requests withhold\n")

# Swapping perspective at a neutral venue must complement the probability.
forward <- historical_features[which(held)[1], ]
forward$home_advantage <- 0
reverse <- forward
reverse$home_id <- forward$away_id; reverse$away_id <- forward$home_id
reverse[model_feature_names] <- -forward[model_feature_names]
for (fit in trained$candidate_fits) {
  a <- predict_candidate(fit, forward); b <- predict_candidate(fit, reverse)
  stopifnot(abs(a + b - 1) < 1e-10)
}
cat("PASS: all candidates preserve neutral-site team/perspective symmetry\n")

changed_day <- training_fixture
changed_day$home_score[held] <- changed_holdout$home_score[held]
same_day <- predict_matchup(trained, changed_day, first_holdout$home_id,
                           first_holdout$away_id, first_holdout$game_date)
stopifnot(identical(live$probability, same_day$probability))
cat("PASS: same-day and future results do not enter a live prediction\n")

pending <- games
pending$completed[1] <- FALSE
pending$home_score[1] <- NA_real_; pending$away_score[1] <- NA_real_
pending_features <- build_features(pending)
stopifnot(pending_features$home_games_prior[3] == 0,
          pending_features$rest_diff[3] == 6 / 7,
          pending_features$b2b_diff[3] == -1)
bad <- games; bad$game_id[2] <- bad$game_id[1]
stopifnot(inherits(try(build_features(bad), silent = TRUE), "try-error"))
bad <- games; bad$season_type[1] <- 3L
stopifnot(inherits(try(build_features(bad), silent = TRUE), "try-error"))
cat("PASS: incomplete games never update form/rest; invalid and postseason records fail clearly\n")

artifact <- tempfile(fileext = ".rds")
saveRDS(trained, artifact)
restored <- readRDS(artifact)
for (name in model_candidate_names) {
  original <- predict_candidate(trained$candidate_fits[[name]], forward)
  from_disk <- predict_candidate(restored$candidate_fits[[name]], forward)
  stopifnot(abs(original - from_disk) < 1e-12)
}
cat("PASS: all persisted model engines retain their predictions\n")
