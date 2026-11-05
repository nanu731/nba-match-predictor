# Export verified, already-fitted artifacts and an independent R parity oracle.
# Nothing here fits a model, fetches a feed, or changes the frozen experiment.
source("R/model.R")
source("R/score_model.R")
source("R/artifacts.R")
verify_artifacts()
win_model <- readRDS("data/model.rds")
score_model <- load_score_model()
v2_model <- readRDS("data/basketball_v2_model.rds")
stopifnot(identical(win_model$selected_model, "logistic"), identical(score_model$selected_model, "ols"),
  identical(v2_model$selected$win, "frozen_reference"), identical(v2_model$selected$score, "frozen_reference"),
  !length(v2_model$injury_fits))

empty_team_state <- function() list(rating = 1500, last_day = NULL, played = 0L, current_n = 0L,
  margins = numeric(), points_for = numeric(), points_against = numeric())

export_state <- function(games, team_ids) {
  games <- model_games(games)
  games <- games[games$completed, , drop = FALSE]
  teams <- stats::setNames(lapply(team_ids, function(id) empty_team_state()), team_ids)
  previous_season <- NULL
  last_date <- NULL
  for (indices in split(seq_len(nrow(games)), games$game_date)) {
    season <- games$season[indices[1]]
    if (!is.null(previous_season) && season != previous_season) {
      for (id in team_ids) {
        teams[[id]]$rating <- 1500 + .5 * (teams[[id]]$rating - 1500)
        teams[[id]]$margins <- teams[[id]]$points_for <- teams[[id]]$points_against <- numeric()
        teams[[id]]$current_n <- 0L
      }
    }
    previous_season <- season
    day <- as.numeric(games$game_date[indices[1]])
    change <- stats::setNames(numeric(length(team_ids)), team_ids)
    for (i in indices) {
      h <- games$home_id[i]; a <- games$away_id[i]
      expected <- stats::plogis(log(10) * (teams[[h]]$rating - teams[[a]]$rating + 65 * as.integer(!games$neutral_site[i])) / 400)
      delta <- 20 * (as.integer(games$home_score[i] > games$away_score[i]) - expected)
      change[h] <- change[h] + delta; change[a] <- change[a] - delta
      for (id in c(h, a)) {
        points <- if (id == h) games$home_score[i] else games$away_score[i]
        against <- if (id == h) games$away_score[i] else games$home_score[i]
        teams[[id]]$margins <- tail(c(teams[[id]]$margins, points - against), 10)
        teams[[id]]$points_for <- tail(c(teams[[id]]$points_for, points), 10)
        teams[[id]]$points_against <- tail(c(teams[[id]]$points_against, against), 10)
        teams[[id]]$last_day <- day
        teams[[id]]$played <- teams[[id]]$played + 1L
        teams[[id]]$current_n <- teams[[id]]$current_n + 1L
      }
    }
    for (id in team_ids) teams[[id]]$rating <- teams[[id]]$rating + change[id]
    last_date <- as.character(games$game_date[indices[1]])
  }
  # Explicit arrays preserve the empty-array and one-element-array JSON shape.
  for (id in team_ids) for (key in c("margins", "points_for", "points_against"))
    teams[[id]][[key]] <- I(unname(teams[[id]][[key]]))
  list(season = previous_season, last_date = last_date, teams = teams)
}

history <- read.csv("data/history.csv", colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
team_ids <- sort(unique(c(history$home_id, history$away_id)))
model_id <- function(file, prefix) paste0(prefix, unname(tools::md5sum(file)))
win <- list(method = win_model$fit$method, cutoff = win_model$cutoff_date,
  model_id = model_id("data/model.rds", "logistic:"),
  scale = I(unname(win_model$fit$scale)), coefficients = I(unname(win_model$fit$coefficients)))
score <- c(list(method = score_model$fit$method, cutoff = score_model$cutoff_date,
  model_id = model_id("data/score_model.rds", "score:ols:")), score_model$fit[setdiff(names(score_model$fit), "method")])
for (key in c("difference_scale", "total_coefficients", "margin_coefficients")) score[[key]] <- I(unname(score[[key]]))
files <- c("data/model.rds", "data/score_model.rds", "data/basketball_v2_model.rds", "data/history.csv", "R/model.R", "R/score_model.R")
seed_season <- max(history$season)
seed_games <- history[history$season == seed_season & history$completed, ]
seed_records <- stats::setNames(lapply(team_ids, function(id) {
  won <- (seed_games$home_id == id & seed_games$home_score > seed_games$away_score) |
    (seed_games$away_id == id & seed_games$away_score > seed_games$home_score)
  played <- seed_games$home_id == id | seed_games$away_id == id
  list(wins = sum(won), losses = sum(played) - sum(won))
}), team_ids)
bundle <- list(initialRecords = seed_records, schemaVersion = 1L, win = win, score = score,
  featureOrder = I(c("home", model_feature_names)),
  historyThrough = max(as.character(history$game_date)),
  identities = as.list(stats::setNames(vapply(files, score_hash, character(1)), files)),
  initialState = export_state(history, team_ids))
jsonlite::write_json(bundle, "cloudflare/model.json", auto_unbox = TRUE, pretty = TRUE, digits = 17, null = "null", na = "null")

oracle <- function(name, games, home, away, date, neutral = FALSE) {
  prior <- games[games$completed & as.Date(games$game_date) < as.Date(date), , drop = FALSE]
  ids <- unique(c(team_ids, games$home_id, games$away_id, home, away))
  # The prediction row supplies venue metadata to the unchanged win reference.
  target <- data.frame(game_id = paste0("cloudflare-parity-", name), game_date = as.Date(date),
    home_id = home, away_id = away, home_score = NA_real_, away_score = NA_real_, completed = FALSE,
    season = as.integer(substr(date, 1, 4)) - as.integer(as.integer(substr(date, 6, 7)) < 7),
    season_type = 2L, neutral_site = neutral)
  input <- prior[names(target)]
  input$game_date <- as.Date(input$game_date)
  input <- rbind(input, target)
  win_result <- predict_matchup(win_model, input, home, away, date)
  score_result <- predict_score_matchup(score_model, input, home, away, date, neutral_site = neutral)
  f <- tail(build_score_features(input), 1)
  expected_features <- as.list(f[c("rating_diff", "margin_diff", "rest_diff", "b2b_diff",
    "home_games_prior", "away_games_prior", "home_current_n", "away_current_n", "home_recent_for",
    "away_recent_for", "home_recent_against", "away_recent_against", "scoring_environment")])
  expected_features$home <- f$home_advantage
  list(name = name, state = export_state(prior, ids),
    request = list(home = home, away = away, date = date, neutral = neutral),
    expected = list(available = win_result$available, probability = win_result$probability,
      features = expected_features, score = score_result[c("available", "home_points", "away_points", "total", "margin")]))
}

# These invented games are explicitly test fixtures, never forecast evidence.
synthetic <- data.frame(game_id = paste0("synthetic-only-", seq_len(16)),
  game_date = as.Date("2026-10-01") + c(0:11, 5, 5, 12, 13),
  home_id = rep(c("1", "2", "3", "1"), 4), away_id = rep(c("2", "3", "1", "2"), 4),
  home_score = 100 + seq_len(16), away_score = 96 + seq_len(16) %% 6,
  completed = TRUE, season = 2026L, season_type = 2L, neutral_site = rep(c(FALSE, FALSE, TRUE, FALSE), 4))
synthetic <- synthetic[order(synthetic$game_date, synthetic$game_id), , drop = FALSE]
incomplete <- synthetic[1, ]; incomplete$game_id <- "synthetic-incomplete"
incomplete$game_date <- as.Date("2026-10-15"); incomplete$completed <- FALSE
incomplete$home_score <- incomplete$away_score <- NA_real_
synthetic <- rbind(synthetic, incomplete)

cases <- list(
  oracle("frozen-history-home", history, "1", "2", "2026-04-13"),
  oracle("frozen-history-neutral", history, "1", "2", "2026-04-13", TRUE),
  oracle("frozen-history-neutral-reversed", history, "2", "1", "2026-04-13", TRUE),
  oracle("model-cutoff", history, "1", "2", "2026-04-12"),
  oracle("new-season-score-withheld", history, "1", "2", "2026-10-01"),
  oracle("long-gap-rest-cap", history, "1", "2", "2026-06-01"),
  oracle("same-day-results-excluded", synthetic, "1", "2", "2026-10-06"),
  oracle("same-day-batched-elo", synthetic, "1", "2", "2026-10-07"),
  oracle("score-current-season-eligible", synthetic, "1", "2", "2026-10-12"),
  oracle("last-ten-and-incomplete", synthetic, "1", "2", "2026-10-16"),
  oracle("neutral-reversal-home", synthetic, "1", "2", "2026-10-16", TRUE),
  oracle("neutral-reversal-away", synthetic, "2", "1", "2026-10-16", TRUE),
  oracle("unseen-team", history, "NEW", "2", "2026-04-13"))
fields <- c("game_id", "game_date", "home_id", "away_id", "home_score", "away_score", "completed", "season_type", "neutral_site")
replays <- list(list(name = "frozen-history", games = history[fields], expected_state = bundle$initialState),
  list(name = "synthetic-date-batches", games = synthetic[synthetic$completed, fields], expected_state = export_state(synthetic, team_ids)))
jsonlite::write_json(list(cases = cases, replays = replays), "cloudflare/tests/model-fixtures.json",
  auto_unbox = TRUE, pretty = FALSE, dataframe = "rows", digits = 17, null = "null", na = "null")
cat("Exported fixed logistic/OLS parameters and initial state;", length(cases), "independent R parity cases. No fitting or remote access.\n")
