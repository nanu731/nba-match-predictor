# Used by backtest_spread_draft.py --prior-ratings. Both fits use identical earlier games.
source("R/model.R")

prior_ratings <- function(games) {
  teams <- sort(unique(c(games$home_id, games$away_id)))
  design <- model_matrix(games, "bradley_terry", teams)
  gram <- diag(c(1, rep(10, length(teams))))
  targets <- as.matrix(games[c("closing", "actual")])
  rhs <- matrix(0, ncol(design), ncol(targets))
  predicted <- matrix(NA_real_, nrow(games), ncol(targets))

  for (day in sort(unique(games$game_date))) {
    rows <- which(games$game_date == day)
    predicted[rows, ] <- design[rows, , drop = FALSE] %*% solve(gram, rhs)
    played <- rows[complete.cases(targets[rows, , drop = FALSE])]
    x <- design[played, , drop = FALSE]
    gram <- gram + crossprod(x)
    rhs <- rhs + crossprod(x, targets[played, , drop = FALSE])
  }
  data.frame(game_id = games$game_id, prior_closes = predicted[, 1], prior_scores = predicted[, 2])
}

if (identical(commandArgs(trailingOnly = TRUE), "--self-check")) {
  games <- data.frame(game_id = 1:5, game_date = c(1, 2, 2, 2, 3), home_id = 1, away_id = 2,
                      home_advantage = 1, closing = c(10, 4, 20, NA, 3), actual = c(2, 30, 10, 70, 4))
  original <- prior_ratings(games)
  changed <- games
  changed$closing[2] <- -15
  changed$actual[2] <- -12
  modified <- prior_ratings(changed)
  stopifnot(all(original[1, -1] == 0), all(original[2, -1] > 0),
            identical(original[1:4, ], modified[1:4, ]), all(original[5, -1] != modified[5, -1]))
  changed <- games
  changed$actual[4] <- -70
  stopifnot(identical(original, prior_ratings(changed)))
} else {
  games <- read.csv(file("stdin"), na.strings = "")
  write.csv(prior_ratings(games), stdout(), row.names = FALSE)
}
