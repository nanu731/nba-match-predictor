# Compare the hosted adapter's current prospective outputs to unchanged R functions.
source("R/model.R")
source("R/score_model.R")
source("R/artifacts.R")
verify_artifacts()
current <- jsonlite::read_json("cloudflare/.wrangler/live-parity.json", simplifyVector = TRUE)
history <- read.csv("data/history.csv", colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
required <- c("game_id", "game_date", "home_id", "away_id", "home_score", "away_score", "completed", "season", "season_type", "neutral_site")
history <- history[required]
if (nrow(current$results)) history <- rbind(history, current$results[required])
history <- history[order(history$game_date, history$game_id), ]
stopifnot(!anyDuplicated(history$game_id), nrow(current$games) > 0)
win_model <- readRDS("data/model.rds")
score_model <- load_score_model()
maximum <- 0
for (i in seq_len(nrow(current$games))) {
  game <- current$games[i, ]
  target <- game[required]
  inputs <- rbind(history, target)
  expected <- predict_matchup(win_model, inputs, game$home_id, game$away_id, game$game_date)
  points <- predict_score_matchup(score_model, inputs, game$home_id, game$away_id, game$game_date, neutral_site = game$neutral_site)
  actual <- game$prediction
  stopifnot(identical(expected$available, actual$available), identical(points$available, actual$score$available))
  delta <- abs(expected$probability - actual$probability)
  if (points$available) delta <- c(delta, abs(unlist(points[c("home_points", "away_points", "total", "margin")]) -
    unlist(actual$score[c("home_points", "away_points", "total", "margin")])))
  stopifnot(all(is.finite(delta)), all(delta <= 1e-9))
  maximum <- max(maximum, delta)
}
cat(sprintf("PASS: %d current scheduled matchups match unchanged R win/score predictions; maximum absolute difference %.3g.\n", nrow(current$games), maximum))
