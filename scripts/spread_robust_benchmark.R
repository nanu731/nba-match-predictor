# Test one change to the Team margin fit on the existing 2024–25 validation windows.
source("R/model.R")
source("R/score_model.R")
windows <- jsonlite::fromJSON("data/benchmark.json")$split_metadata$validation_windows
games <- read.csv("data/history.csv", stringsAsFactors = FALSE)
games <- subset(games, season %in% c(2023, 2024) & completed & !cup_final)
features <- build_score_features(games)
reference <- subset(read.csv("data/score_predictions.csv"), model == "ols" & available)
predictions <- lapply(seq_len(nrow(windows)), function(fold) {
  start <- as.Date(windows$validation_start[fold])
  end <- as.Date(windows$validation_end[fold])
  train <- subset(features, score_eligible & game_date < start)
  valid <- subset(features, score_eligible & game_date >= start & game_date <= end)
  baseline <- fit_score_candidate("ols", train)
  scaled_inputs <- function(rows) sweep(score_margin_matrix(rows), 2, baseline$difference_scale, "/")
  x <- scaled_inputs(train)
  y <- train$home_score - train$away_score
  # A fixed one-point smoothing scale makes absolute error differentiable near zero.
  loss <- function(b) mean(sqrt(1 + (drop(x %*% b) - y)^2) - 1)
  gradient <- function(b) {
    error <- drop(x %*% b) - y
    drop(crossprod(x, error / sqrt(1 + error^2))) / length(y)
  }
  fit <- optim(baseline$margin_coefficients, loss, gr = gradient, method = "BFGS",
               control = list(reltol = 1e-12, maxit = 500))
  stopifnot(fit$convergence == 0, max(abs(gradient(fit$par))) < 1e-4)
  inputs <- scaled_inputs(valid)
  original <- drop(inputs %*% baseline$margin_coefficients)
  saved <- reference[reference$fold == fold, ]
  stopifnot(identical(as.character(saved$game_id), as.character(valid$game_id)),
            all(abs(original - (saved$home_points - saved$away_points)) < 1e-7))
  data.frame(fold, game_id = valid$game_id, game_date = valid$game_date,
             actual = valid$home_score - valid$away_score, original,
             robust = drop(inputs %*% fit$par))
})
write.csv(do.call(rbind, predictions), stdout(), row.names = FALSE)
