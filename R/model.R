# Pregame cutoff: midnight America/New_York on game_date. Only completed
# regular-season games on earlier dates may enter the features.
model_feature_names <- c("rating_diff", "margin_diff", "rest_diff", "b2b_diff")
model_candidate_names <- c("home_baseline", "bradley_terry", "logistic",
                           "random_forest", "xgboost", "neural_net", "ensemble")

model_games <- function(games) {
  required <- c("game_id", "game_date", "home_id", "away_id", "home_score",
                "away_score", "completed", "season", "season_type")
  if (!all(required %in% names(games))) stop("Missing game columns: ",
    paste(setdiff(required, names(games)), collapse = ", "))
  games <- as.data.frame(games)
  games$game_date <- as.Date(games$game_date)
  games$home_id <- as.character(games$home_id)
  games$away_id <- as.character(games$away_id)
  games$game_id <- as.character(games$game_id)
  games$completed <- as.logical(games$completed)
  if (!"neutral_site" %in% names(games)) games$neutral_site <- FALSE
  games$neutral_site <- as.logical(games$neutral_site)
  if (anyNA(games[c("game_date", "home_id", "away_id", "game_id", "completed", "season", "season_type", "neutral_site")]) ||
      anyDuplicated(games$game_id) || any(!nzchar(games$game_id)) ||
      any(!nzchar(games$home_id)) || any(!nzchar(games$away_id)) ||
      any(games$home_id == games$away_id)) stop("Invalid dates, IDs, completion flags, or duplicate games.")
  if (any(games$season_type != 2)) stop("Models accept regular-season games only (season_type = 2).")
  season_start <- as.integer(format(games$game_date, "%Y")) -
    as.integer(as.integer(format(games$game_date, "%m")) < 7)
  if (nrow(games) && !all(games$season == season_start) && !all(games$season == season_start + 1L))
    stop("Season labels must consistently use the starting or ending year.")
  games$season <- season_start
  final <- games$completed
  if (any(!is.finite(games$home_score[final])) ||
      any(!is.finite(games$away_score[final])) ||
      any(games$home_score[final] < 0 | games$away_score[final] < 0) ||
      any(games$home_score[final] == games$away_score[final]))
    stop("Completed games require finite, nonnegative, untied scores.")
  games
}

build_features <- function(games) {
  games <- model_games(games)
  for (name in c(model_feature_names, "home_games_prior", "away_games_prior"))
    games[[name]] <- numeric(nrow(games))
  games$home_win <- ifelse(games$completed, as.integer(games$home_score > games$away_score), NA_integer_)
  games$home_advantage <- as.integer(!games$neutral_site)
  if (!nrow(games)) return(games)
  teams <- unique(c(games$home_id, games$away_id))
  rating <- stats::setNames(rep(1500, length(teams)), teams)
  last_day <- stats::setNames(rep(NA_real_, length(teams)), teams)
  played <- stats::setNames(numeric(length(teams)), teams)
  margins <- stats::setNames(rep(list(numeric()), length(teams)), teams)
  previous_season <- NULL
  days <- split(seq_len(nrow(games)), games$game_date)
  for (indices in days) {
    season <- unique(games$season[indices])
    if (length(season) != 1) stop("A game date cannot belong to two seasons.")
    if (!is.null(previous_season) && season != previous_season) {
      rating <- 1500 + 0.5 * (rating - 1500)
      margins <- stats::setNames(rep(list(numeric()), length(teams)), teams)
    }
    previous_season <- season
    day <- as.numeric(games$game_date[indices[1]])
    # Read the whole date before updating any result on that date.
    for (i in indices) {
      home <- games$home_id[i]; away <- games$away_id[i]
      rest <- pmin(7, day - last_day[c(home, away)])
      rest[is.na(rest)] <- 7
      margin <- vapply(margins[c(home, away)], function(x) if (length(x)) mean(x) else 0, numeric(1))
      games$rating_diff[i] <- (rating[home] - rating[away]) / 400
      games$margin_diff[i] <- (margin[1] - margin[2]) / 15
      games$rest_diff[i] <- (rest[1] - rest[2]) / 7
      games$b2b_diff[i] <- as.integer(rest[1] == 1) - as.integer(rest[2] == 1)
      games$home_games_prior[i] <- played[home]
      games$away_games_prior[i] <- played[away]
    }
    changes <- rating * 0
    for (i in indices[games$completed[indices]]) {
      home <- games$home_id[i]; away <- games$away_id[i]
      expected <- stats::plogis(log(10) * (rating[home] - rating[away] + 65 * games$home_advantage[i]) / 400)
      delta <- 20 * (games$home_win[i] - expected)
      changes[home] <- changes[home] + delta
      changes[away] <- changes[away] - delta
      margin <- games$home_score[i] - games$away_score[i]
      margins[[home]] <- tail(c(margins[[home]], margin), 10)
      margins[[away]] <- tail(c(margins[[away]], -margin), 10)
      last_day[c(home, away)] <- day
      played[c(home, away)] <- played[c(home, away)] + 1
    }
    rating <- rating + changes
  }
  games
}

model_matrix <- function(features, method, teams = NULL) {
  if (method == "bradley_terry") {
    x <- matrix(0, nrow(features), length(teams) + 1,
                dimnames = list(NULL, c("home", paste0("team_", teams))))
    x[, 1] <- features$home_advantage
    home <- match(features$home_id, teams); away <- match(features$away_id, teams)
    known <- which(!is.na(home)); x[cbind(known, home[known] + 1)] <- 1
    known <- which(!is.na(away)); x[cbind(known, away[known] + 1)] <- -1
    return(x)
  }
  cbind(home = features$home_advantage, as.matrix(features[model_feature_names]))
}

fit_candidate <- function(method, features) {
  y <- features$home_win
  weights <- 0.5^(max(features$season) - features$season)
  weights <- weights / mean(weights)
  if (anyNA(y) || length(unique(y)) != 2) stop("Training requires completed games with both outcomes.")
  fit <- list(method = method)
  if (method == "home_baseline") {
    at_home <- features$home_advantage == 1
    fit$probability <- (sum(weights[at_home] * y[at_home]) + 1) / (sum(weights[at_home]) + 2)
    return(fit)
  }
  fit$teams <- sort(unique(c(features$home_id, features$away_id)))
  x <- model_matrix(features, method, fit$teams)
  # Mirrored perspectives keep team/venue signs coherent for every algorithm.
  x <- rbind(x, -x); y <- c(y, 1 - y)
  weights <- rep(weights, 2)
  fit$scale <- sqrt(colMeans(x^2))
  fit$scale[fit$scale < 1e-8] <- 1
  x <- sweep(x, 2, fit$scale, "/")
  set.seed(20261104)
  if (method %in% c("bradley_terry", "logistic")) {
    penalty <- rep(if (method == "bradley_terry") 0.01 else 0.005, ncol(x))
    penalty[1] <- 0
    objective <- function(beta) {
      eta <- drop(x %*% beta)
      mean(weights * (pmax(eta, 0) + log1p(exp(-abs(eta))) - y * eta)) + sum(penalty * beta^2) / 2
    }
    gradient <- function(beta) drop(crossprod(x, weights * (stats::plogis(drop(x %*% beta)) - y))) / length(y) + penalty * beta
    opt <- stats::optim(rep(0, ncol(x)), objective, gradient, method = "BFGS", control = list(maxit = 300))
    if (opt$convergence != 0) stop(method, " optimization did not converge.")
    fit$coefficients <- opt$par
  } else if (method == "random_forest") {
    if (!requireNamespace("ranger", quietly = TRUE)) stop("ranger is required; no automatic installation.")
    fit$engine <- ranger::ranger(x = as.data.frame(x), y = factor(y, levels = c(0, 1)),
      probability = TRUE, num.trees = 200, mtry = 2, min.node.size = 40,
      max.depth = 4, num.threads = 1, seed = 20261104, case.weights = weights)
  } else if (method == "xgboost") {
    if (!requireNamespace("xgboost", quietly = TRUE)) stop("xgboost is required; no automatic installation.")
    fit$engine <- xgboost::xgb.train(params = list(objective = "binary:logistic", max_depth = 2,
      eta = 0.05, min_child_weight = 30, subsample = 1, colsample_bytree = 1,
      lambda = 5, nthread = 1, seed = 20261104), data = xgboost::xgb.DMatrix(x, label = y, weight = weights),
      nrounds = 80, verbose = 0)
  } else if (method == "neural_net") {
    if (!requireNamespace("nnet", quietly = TRUE)) stop("nnet is required; no automatic installation.")
    fit$engine <- nnet::nnet(x, y, weights = weights, size = 3, entropy = TRUE, decay = 1,
      maxit = 300, trace = FALSE, MaxNWts = 100)
    if (fit$engine$convergence != 0) stop("Neural network did not converge.")
  } else stop("Unknown model: ", method)
  fit
}

predict_candidate <- function(fit, features) {
  if (!nrow(features)) return(numeric())
  if (fit$method == "home_baseline") return(ifelse(features$home_advantage == 0, 0.5, fit$probability))
  if (fit$method == "ensemble") return(rowMeans(do.call(cbind, lapply(fit$members,
    predict_candidate, features = features))))
  x <- model_matrix(features, fit$method, fit$teams)
  x <- sweep(x, 2, fit$scale, "/")
  both <- rbind(x, -x)
  raw <- switch(fit$method,
    bradley_terry = stats::plogis(drop(both %*% fit$coefficients)),
    logistic = stats::plogis(drop(both %*% fit$coefficients)),
    random_forest = predict(fit$engine, data = as.data.frame(both), num.threads = 1)$predictions[, "1"],
    xgboost = predict(fit$engine, xgboost::xgb.DMatrix(both)),
    neural_net = drop(predict(fit$engine, both, type = "raw")))
  n <- nrow(features)
  p <- (raw[seq_len(n)] + 1 - raw[n + seq_len(n)]) / 2
  pmin(1 - 1e-6, pmax(1e-6, p))
}

model_scores <- function(y, p) {
  p <- pmin(1 - 1e-6, pmax(1e-6, p))
  c(log_loss = mean(-y * log(p) - (1 - y) * log1p(-p)),
    brier = mean((p - y)^2), accuracy = mean((p >= 0.5) == y))
}

# Resampling whole dates preserves dependence between games on the same slate.
date_bootstrap <- function(predictions, repetitions = 500L, seed = 104L) {
  by_day <- split(seq_len(nrow(predictions)), predictions$game_date)
  if (length(by_day) < 2) stop("Uncertainty requires at least two game dates.")
  set.seed(seed)
  draws <- replicate(repetitions, {
    i <- unlist(by_day[sample.int(length(by_day), length(by_day), replace = TRUE)], use.names = FALSE)
    model_scores(predictions$home_win[i], predictions$probability[i])[c("log_loss", "brier")]
  })
  list(log_loss_lower = unname(stats::quantile(draws[1, ], 0.025)),
       log_loss_upper = unname(stats::quantile(draws[1, ], 0.975)),
       brier_lower = unname(stats::quantile(draws[2, ], 0.025)),
       brier_upper = unname(stats::quantile(draws[2, ], 0.975)))
}

model_configuration <- function() list(
  feature_policy = list(cutoff = "Start of game_date in America/New_York; completed regular-season games on strictly earlier dates only",
    elo = list(k = 20, fixed_home_points = 65, initial_rating = 1500, season_retention = 0.5),
    margin = "Mean signed scoring margin from previous 10 games; reset each season",
    rest = "Days since last completed game, capped at 7; unknown initial rest is 7",
    scale = "Rating / 400, margin / 15, rest / 7; RMS estimated on training rows only",
    symmetry = "Mirrored team/venue perspectives during fitting; complementary perspective average during prediction",
    training_weights = "Each earlier season receives half the weight of the next; weights normalized within training only",
    neutral_sites = "Home-advantage input is zero; missing neutral_site defaults to FALSE",
    season_labels = "Normalized to starting calendar year using game_date"),
  home_baseline = list(prior = "Beta(1,1) home-win frequency"),
  bradley_terry = list(team_ridge = 0.01, home_penalty = 0),
  logistic = list(ridge = 0.005, home_penalty = 0),
  random_forest = list(trees = 200, mtry = 2, min_node_size = 40, max_depth = 4),
  xgboost = list(rounds = 80, max_depth = 2, eta = 0.05, min_child_weight = 30, lambda = 5),
  neural_net = list(hidden_units = 3, decay = 1, max_iterations = 300),
  ensemble = list(members = c("logistic", "xgboost"), weights = c(0.5, 0.5)),
  seed = 20261104L, bootstrap_repetitions = 500L)

fit_candidates <- function(features) {
  fits <- stats::setNames(lapply(head(model_candidate_names, -1), fit_candidate, features = features),
                           head(model_candidate_names, -1))
  fits$ensemble <- list(method = "ensemble", members = fits[c("logistic", "xgboost")])
  fits
}

prediction_rows <- function(fits, features, split) {
  dplyr::bind_rows(lapply(names(fits), function(name) data.frame(
    game_id = features$game_id, game_date = features$game_date, season = features$season,
    model = name, split = split, home_win = features$home_win,
    probability = predict_candidate(fits[[name]], features))))
}

train_model <- function(games) {
  games <- model_games(games)
  games <- games[games$completed, ]
  seasons <- sort(unique(games$season))
  if (length(seasons) < 3) stop("Need three seasons: initial training, development validation, and locked holdout.")
  holdout_season <- tail(seasons, 1)
  development <- games[games$season < holdout_season, ]
  features <- build_features(development)
  validation_season <- tail(seasons, 2)[1]
  validation_dates <- sort(unique(features$game_date[features$season == validation_season]))
  # Three predeclared expanding windows when there are enough distinct slates.
  folds <- if (length(validation_dates) >= 60) 3L else 1L
  date_fold <- ceiling(seq_along(validation_dates) * folds / length(validation_dates))
  predictions <- list(); windows <- list()
  for (fold in seq_len(folds)) {
    dates <- validation_dates[date_fold == fold]
    train <- features[features$game_date < min(dates), ]
    valid <- features[features$game_date %in% dates, ]
    if (nrow(train) < 100 || nrow(valid) < 20) stop("Insufficient completed games for chronological validation.")
    fits <- fit_candidates(train)
    predictions[[fold]] <- prediction_rows(fits, valid, "validation")
    windows[[fold]] <- list(fold = fold, training_start = as.character(min(train$game_date)),
      training_end = as.character(max(train$game_date)), validation_start = as.character(min(dates)),
      validation_end = as.character(max(dates)), training_n = nrow(train), validation_n = nrow(valid))
  }
  validation <- dplyr::bind_rows(predictions)
  losses <- vapply(model_candidate_names, function(name) {
    p <- validation[validation$model == name, ]
    model_scores(p$home_win, p$probability)[["log_loss"]]
  }, numeric(1))
  best <- model_candidate_names[which.min(losses)]
  reference <- validation[validation$model == best, ]
  days <- split(seq_len(nrow(reference)), reference$game_date)
  # A paired date-block standard error measures uncertainty in the improvement.
  tolerance <- vapply(model_candidate_names, function(name) {
    candidate <- validation[validation$model == name, ]
    if (!identical(candidate$game_id, reference$game_id)) stop("Validation rows are misaligned.")
    a <- -candidate$home_win * log(candidate$probability) - (1 - candidate$home_win) * log1p(-candidate$probability)
    b <- -reference$home_win * log(reference$probability) - (1 - reference$home_win) * log1p(-reference$probability)
    set.seed(104L)
    differences <- replicate(500, {
      i <- unlist(days[sample.int(length(days), length(days), replace = TRUE)], use.names = FALSE)
      mean(a[i] - b[i])
    })
    stats::sd(differences)
  }, numeric(1))
  eligible <- losses - min(losses) <= tolerance + 1e-12
  selected <- model_candidate_names[which(eligible)[1]]
  fits <- fit_candidates(features)
  list(schema_version = 1L, selected_model = selected, fit = fits[[selected]],
    candidate_fits = fits, validation = validation,
    selection = data.frame(model = model_candidate_names, log_loss = losses,
      paired_standard_error = tolerance, eligible = eligible),
    selection_rule = "Select the first model in declared simplicity order whose validation log loss is within one paired date-bootstrap standard error of the best; final season excluded.",
    cutoff_date = as.character(max(development$game_date)),
    trained_through = as.character(max(development$game_date)),
    features = model_feature_names, candidate_config = model_configuration(),
    split_metadata = list(training_seasons = head(seasons, -2), validation_season = validation_season,
      holdout_season = holdout_season, validation_windows = windows,
      development_n = nrow(development), holdout_n = sum(games$season == holdout_season),
      cutoff = "Start of game_date in America/New_York", selection_uses_holdout = FALSE))
}

predict_matchup <- function(model, history, home_id, away_id, game_date) {
  unavailable <- function(reason) list(probability = NA_real_, factors = data.frame(), available = FALSE, reason = reason)
  date <- tryCatch(as.Date(game_date), error = function(e) as.Date(NA))
  if (length(date) != 1 || is.na(date) || length(home_id) != 1 || length(away_id) != 1 ||
      is.na(home_id) || is.na(away_id) || !nzchar(as.character(home_id)) ||
      !nzchar(as.character(away_id)) || home_id == away_id) return(unavailable("Choose two different teams and a valid game date."))
  if (is.null(model$fit) || is.null(model$cutoff_date)) return(unavailable("No trained model is available."))
  if (date <= as.Date(model$cutoff_date)) return(unavailable("This model was fitted through that date. Choose a date after its training cutoff."))
  history <- tryCatch(model_games(history), error = function(e) e)
  if (inherits(history, "error")) return(unavailable(paste("History is invalid:", conditionMessage(history))))
  prior <- history[history$completed & history$game_date < date, ]
  if (!all(c(as.character(home_id), as.character(away_id)) %in% c(prior$home_id, prior$away_id)))
    return(unavailable("A team has no completed regular-season history before this date."))
  year <- as.integer(format(date, "%Y")) - as.integer(as.integer(format(date, "%m")) < 7)
  target <- prior[NA_integer_, ]; target <- target[1, ]
  target$game_id <- "__prediction__"
  if (target$game_id %in% prior$game_id) return(unavailable("Reserved prediction ID conflicts with history."))
  target$game_date <- date; target$home_id <- as.character(home_id); target$away_id <- as.character(away_id)
  target$home_score <- NA_real_; target$away_score <- NA_real_
  matching <- history$game_date == date & history$home_id == home_id & history$away_id == away_id
  target$completed <- FALSE; target$season <- year; target$season_type <- 2L
  target$neutral_site <- if (any(matching)) any(history$neutral_site[matching]) else FALSE
  features <- tail(build_features(dplyr::bind_rows(prior, target)), 1)
  if (min(features$home_games_prior, features$away_games_prior) < 5)
    return(unavailable("At least five earlier completed games are required for each team."))
  probability <- tryCatch(predict_candidate(model$fit, features)[1], error = function(e) NA_real_)
  if (!is.finite(probability)) return(unavailable("The saved model could not produce a probability."))
  factors <- data.frame(
    factor = c("Prior rating difference", "Recent scoring margin difference", "Rest difference", "Back-to-back difference"),
    value = as.numeric(features[1, model_feature_names]) * c(400, 15, 7, 1),
    description = c("Home minus away; previous results only; ratings shrink toward average each season.",
      "Home minus away average margin over each team's previous 10 games this season; points.",
      "Home minus away days since last completed game; each capped at seven days.",
      "+1: home team alone played yesterday; -1: away team alone played yesterday; 0: equal."))
  list(probability = probability, factors = factors, available = TRUE,
    reason = paste0("Pregame estimate using completed regular-season games before ", date,
      ". Injuries, starting lineups and news are not model inputs.",
      if (model$selected_model == "home_baseline") " Selected model uses only historical home-win frequency; displayed team factors do not affect it." else " Displayed factors are inputs or context, not causal explanations."))
}
