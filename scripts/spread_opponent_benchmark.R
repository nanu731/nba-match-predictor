# Development-only comparison of the Team margin with and without opponent-adjusted strength.
source("R/model.R")
source("R/score_model.R")

opponent_difference <- function(games) {
  teams <- sort(unique(c(games$home_id, games$away_id)))
  x <- model_matrix(games, "bradley_terry", teams)
  difference <- numeric(nrow(games))
  for (season in split(seq_len(nrow(games)), games$season)) {
    # Ten games of shrinkage toward average; one game's weight on zero home advantage.
    gram <- diag(c(1, rep(10, length(teams))))
    rhs <- numeric(ncol(x))
    for (day in split(season, games$game_date[season])) {
      strength <- solve(gram, rhs)
      difference[day] <- x[day, -1, drop = FALSE] %*% strength[-1]
      played <- day[games$completed[day]]
      design <- x[played, , drop = FALSE]
      gram <- gram + crossprod(design)
      rhs <- rhs + crossprod(design, games$home_score[played] - games$away_score[played])
    }
  }
  difference
}

games <- read.csv("data/history.csv", stringsAsFactors = FALSE)
features <- build_score_features(subset(games, season %in% c(2023, 2024) & completed & !cup_final))
features$opponent_difference <- opponent_difference(features)
windows <- jsonlite::fromJSON("data/benchmark.json")$split_metadata$validation_windows
saved <- subset(read.csv("data/score_predictions.csv"), model == "ols" & available)
predictions <- lapply(seq_len(nrow(windows)), function(fold) {
  start <- as.Date(windows$validation_start[fold])
  end <- as.Date(windows$validation_end[fold])
  train <- subset(features, score_eligible & game_date < start)
  valid <- subset(features, score_eligible & game_date >= start & game_date <= end)
  y <- train$home_score - train$away_score
  x <- score_margin_matrix(train)
  xv <- score_margin_matrix(valid)
  base <- drop(xv %*% score_linear_fit(x, y))
  reference <- saved[saved$fold == fold, ]
  stopifnot(identical(as.character(valid$game_id), as.character(reference$game_id)),
            all(abs(base - (reference$home_points - reference$away_points)) < 1e-7))
  fit <- score_linear_fit(cbind(x, train$opponent_difference), y)
  data.frame(game_id = valid$game_id, game_date = valid$game_date, fold,
             actual = valid$home_score - valid$away_score, team = base,
             adjusted = drop(cbind(xv, valid$opponent_difference) %*% fit))
})
write.csv(do.call(rbind, predictions), stdout(), row.names = FALSE)
