# Separate exploratory expected-final-points model. The frozen win model is unchanged.
# Source R/model.R first: its chronological rating and rest rules are shared.
score_candidate_names <- c("league_mean", "recent_for_against", "ols", "ridge",
  "poisson", "gamma", "random_forest", "xgboost", "neural_net", "fixed_blend")
score_hash <- function(path) digest::digest(file = path, algo = "sha256")

# These are equality checks for this one fixed experiment, not tunable options.
validate_score_design <- function(design) {
  expected_settings <- c(ridge = 0.01, trees = 200, forest_depth = 4, forest_min_node = 40,
    boost_depth = 2, boost_rounds = 80, boost_eta = 0.05, boost_lambda = 5,
    neural_units = 3, neural_decay = 1, seed = 20261104, date_bootstrap_draws = 500,
    fitting_seed = 20261104, bootstrap_seed = 104, forest_mtry_max = 2,
    boost_min_child_weight = 30, boost_subsample = 1, boost_colsample_bytree = 1,
    threads = 1, neural_max_iterations = 300, neural_max_weights = 100,
    fixed_blend_ols_weight = 0.5, fixed_blend_boost_weight = 0.5)
  settings <- unlist(design$settings, use.names = TRUE)
  if (!is.numeric(settings) || !setequal(names(settings), names(expected_settings)) ||
      anyDuplicated(names(settings)) || !identical(as.numeric(settings[names(expected_settings)]),
        as.numeric(expected_settings))) stop("Score design settings disagree with the fixed implementation.")
  if (!identical(as.numeric(design$window), 10) ||
      !identical(as.numeric(design$minimum_current_season_games_per_team), 5))
    stop("Score design requires previous-ten scoring and five earlier current-season games.")
  if (!identical(unlist(design$candidates_in_simplicity_order, use.names = FALSE), score_candidate_names))
    stop("Score candidate order disagrees with the fixed implementation.")
  if (!identical(model_feature_names, c("rating_diff", "margin_diff", "rest_diff", "b2b_diff")))
    stop("Shared score difference features changed.")
  expected_policy <- list(
    version = "score-draft-1",
    target = "recorded final points including overtime",
    scope = "regular season, NBA Cup championship excluded",
    data = "data/history.csv; preserve original experiment artifacts",
    cutoff = "completed games on strictly earlier America/New_York dates",
    validation = "2023-24 initial training; same three expanding 2024-25 date windows as frozen win benchmark; never select using 2025-26 outcomes",
    inputs = "total: symmetric recent combined scoring environment; margin: venue, existing Elo/recent-margin/rest/back-to-back differences; count/positive GLM: symmetric scoring environment and signed differences",
    fit_policy = "training-only transforms; fixed settings, no tuning grid; all methods scored on identical eligible fixtures",
    primary_metric = "mean of home and away absolute point errors per game",
    selection = "exclude failed/nonfinite/negative-output candidates; choose first in simplicity order within one paired date-bootstrap standard error of best development mean per-team absolute error; preserve all failures",
    training_weighting = "equal game weight in each training window",
    refit = "after development-only selection, refit selected specification on all three historical seasons for prospective experimental preview; examined 2025-26 supplies no independent score accuracy claim",
    fallback = "withhold on missing/invalid/stale required history, unknown venue, insufficient current-season history, unsupported game or after tipoff; no clipping or silent substitution",
    symmetry = "swapping teams and venue perspective preserves total and negates margin; neutral venue has zero home term",
    distribution = "none in v1; no score ranges, simulated win probability or exact-score probability claim",
    coherence = "score draft and frozen win model are separate; disclose different favored teams, never force agreement")
  for (name in names(expected_policy))
    if (!identical(design[[name]], expected_policy[[name]])) stop("Score design policy changed: ", name)
  if (!identical(unlist(design$secondary_metrics, use.names = FALSE), c("team_rmse", "total_mae",
      "margin_mae", "home_bias", "away_bias", "per_window_error", "issued_and_withheld_counts")))
    stop("Score secondary metrics changed.")
  invisible(TRUE)
}

score_identity_files <- c("R/score_model.R", "R/model.R", "scripts/score_benchmark.R",
  "data/score_design.json", "data/history.csv", "data/benchmark.json")

build_score_features <- function(games) {
  games <- model_games(games)
  if ("cup_final" %in% names(games) && any(is.na(games$cup_final) | games$cup_final))
    stop("Score history must exclude NBA Cup championships and unknown Cup flags.")
  games <- build_features(games)
  for (name in c("home_current_n", "away_current_n", "home_recent_for", "away_recent_for",
                 "home_recent_against", "away_recent_against", "scoring_environment"))
    games[[name]] <- rep(NA_real_, nrow(games))
  teams <- unique(c(games$home_id, games$away_id))
  points_for <- points_against <- stats::setNames(rep(list(numeric()), length(teams)), teams)
  counts <- stats::setNames(numeric(length(teams)), teams)
  previous_season <- NULL
  for (indices in split(seq_len(nrow(games)), games$game_date)) {
    season <- games$season[indices[1]]
    if (!is.null(previous_season) && season != previous_season) {
      points_for <- points_against <- stats::setNames(rep(list(numeric()), length(teams)), teams)
      counts[] <- 0
    }
    previous_season <- season
    # Read every fixture before updating any result from its date.
    for (i in indices) {
      home <- games$home_id[i]; away <- games$away_id[i]
      games$home_current_n[i] <- counts[home]; games$away_current_n[i] <- counts[away]
      if (counts[home] && counts[away]) {
        games$home_recent_for[i] <- mean(points_for[[home]])
        games$away_recent_for[i] <- mean(points_for[[away]])
        games$home_recent_against[i] <- mean(points_against[[home]])
        games$away_recent_against[i] <- mean(points_against[[away]])
        games$scoring_environment[i] <- (games$home_recent_for[i] + games$home_recent_against[i] +
          games$away_recent_for[i] + games$away_recent_against[i]) / 2
      }
    }
    for (i in indices[games$completed[indices]]) {
      home <- games$home_id[i]; away <- games$away_id[i]
      points_for[[home]] <- tail(c(points_for[[home]], games$home_score[i]), 10)
      points_for[[away]] <- tail(c(points_for[[away]], games$away_score[i]), 10)
      points_against[[home]] <- tail(c(points_against[[home]], games$away_score[i]), 10)
      points_against[[away]] <- tail(c(points_against[[away]], games$home_score[i]), 10)
      counts[c(home, away)] <- counts[c(home, away)] + 1
    }
  }
  games$score_eligible <- games$home_current_n >= 5 & games$away_current_n >= 5 &
    is.finite(games$scoring_environment)
  games
}

score_margin_matrix <- function(features) {
  cbind(venue = features$home_advantage, as.matrix(features[model_feature_names]))
}

score_recent_pair <- function(features) {
  cbind(home = (features$home_recent_for + features$away_recent_against) / 2,
        away = (features$away_recent_for + features$home_recent_against) / 2)
}

score_linear_fit <- function(x, y, ridge = FALSE) {
  if (!ridge) {
    fit <- stats::lm.fit(x, y)
    if (fit$rank < ncol(x) || any(!is.finite(fit$coefficients))) stop("Singular linear fit.")
    return(fit$coefficients)
  }
  penalty <- rep(0.01, ncol(x))
  penalty[colnames(x) == "intercept"] <- 0
  drop(solve(crossprod(x) / nrow(x) + diag(penalty, ncol(x)), crossprod(x, y) / nrow(x)))
}

# Fixed small regression engines; scale/response transforms use training rows only.
score_engine_fit <- function(method, x, y) {
  set.seed(20261104)
  if (method == "random_forest") return(ranger::ranger(x = as.data.frame(x), y = y,
    num.trees = 200, mtry = min(2L, ncol(x)), min.node.size = 40,
    max.depth = 4, num.threads = 1, seed = 20261104, write.forest = TRUE))
  if (method == "xgboost") return(xgboost::xgb.train(params = list(
    objective = "reg:squarederror", max_depth = 2, eta = 0.05, min_child_weight = 30,
    subsample = 1, colsample_bytree = 1, lambda = 5, nthread = 1, seed = 20261104),
    data = xgboost::xgb.DMatrix(x, label = y), nrounds = 80, verbose = 0))
  fit <- nnet::nnet(x, y, size = 3, linout = TRUE, decay = 1,
    maxit = 300, trace = FALSE, MaxNWts = 100)
  if (fit$convergence != 0) stop("Neural network did not converge in 300 iterations.")
  fit
}

score_engine_predict <- function(method, fit, x) {
  switch(method,
    random_forest = predict(fit, data = as.data.frame(x), num.threads = 1)$predictions,
    xgboost = predict(fit, xgboost::xgb.DMatrix(x)),
    neural_net = drop(predict(fit, x, type = "raw")))
}

fit_score_candidate <- function(method, features, members = NULL) {
  if (!nrow(features) || !all(features$completed & features$score_eligible))
    stop("Training requires eligible completed fixtures.")
  if (!method %in% score_candidate_names) stop("Unknown score method.")
  fit <- list(method = method)
  total <- features$home_score + features$away_score
  margin <- features$home_score - features$away_score
  venue <- features$home_advantage
  if (method == "fixed_blend") {
    if (is.null(members$ols) || is.null(members$xgboost)) stop("Blend requires successful OLS and boosted fits.")
    fit$members <- members[c("ols", "xgboost")]; return(fit)
  }
  if (method %in% c("league_mean", "recent_for_against")) {
    fit$total_mean <- mean(total)
    residual <- margin
    if (method == "recent_for_against") {
      pair <- score_recent_pair(features)
      residual <- margin - (pair[, 1] - pair[, 2])
    }
    if (!sum(venue^2)) stop("Training contains no nonneutral fixture to estimate venue adjustment.")
    fit$venue <- sum(venue * residual) / sum(venue^2)
    return(fit)
  }
  fit$environment_mean <- mean(features$scoring_environment)
  fit$environment_scale <- stats::sd(features$scoring_environment)
  if (!is.finite(fit$environment_scale) || fit$environment_scale < 1e-8) stop("Constant scoring environment.")
  environment <- matrix((features$scoring_environment - fit$environment_mean) /
    fit$environment_scale, ncol = 1, dimnames = list(NULL, "environment"))
  differences <- score_margin_matrix(features)
  fit$difference_scale <- sqrt(colMeans(differences^2))
  fit$difference_scale[fit$difference_scale < 1e-8] <- 1
  differences <- sweep(differences, 2, fit$difference_scale, "/")
  if (method %in% c("ols", "ridge")) {
    fit$total_coefficients <- score_linear_fit(cbind(intercept = 1, environment), total, method == "ridge")
    fit$margin_coefficients <- score_linear_fit(differences, margin, method == "ridge")
  } else if (method %in% c("poisson", "gamma")) {
    # Stack both team perspectives: shared environment, opposite venue/difference signs.
    x <- cbind(intercept = 1, rbind(environment, environment), rbind(differences, -differences))
    family <- if (method == "poisson") stats::poisson(link = "log") else stats::Gamma(link = "log")
    engine <- stats::glm.fit(x, c(features$home_score, features$away_score), family = family)
    if (!engine$converged || engine$rank < ncol(x) || any(!is.finite(engine$coefficients)))
      stop("Positive/count regression did not converge or was singular.")
    fit$coefficients <- engine$coefficients
  } else {
    fit$total_mean <- mean(total); fit$total_sd <- stats::sd(total)
    fit$margin_sd <- sqrt(mean(margin^2))
    fit$total_engine <- score_engine_fit(method, environment, (total - fit$total_mean) / fit$total_sd)
    fit$margin_engine <- score_engine_fit(method, rbind(differences, -differences),
      c(margin, -margin) / fit$margin_sd)
  }
  fit
}

predict_score_candidate <- function(fit, features) {
  if (!nrow(features)) return(matrix(numeric(), ncol = 2, dimnames = list(NULL, c("home", "away"))))
  method <- fit$method
  if (length(method) != 1 || !method %in% score_candidate_names) stop("Unknown score method.")
  if (method == "fixed_blend") return((predict_score_candidate(fit$members$ols, features) +
    predict_score_candidate(fit$members$xgboost, features)) / 2)
  if (method %in% c("league_mean", "recent_for_against")) {
    margin <- fit$venue * features$home_advantage
    if (method == "recent_for_against") {
      pair <- score_recent_pair(features)
      return(pair + cbind(margin / 2, -margin / 2))
    }
    total <- rep(fit$total_mean, nrow(features))
  } else {
    environment <- matrix((features$scoring_environment - fit$environment_mean) /
      fit$environment_scale, ncol = 1, dimnames = list(NULL, "environment"))
    differences <- sweep(score_margin_matrix(features), 2, fit$difference_scale, "/")
    if (method %in% c("poisson", "gamma")) {
      n <- nrow(features)
      x <- cbind(intercept = 1, rbind(environment, environment), rbind(differences, -differences))
      points <- exp(drop(x %*% fit$coefficients))
      return(cbind(home = points[seq_len(n)], away = points[n + seq_len(n)]))
    }
    if (method %in% c("ols", "ridge")) {
      total <- drop(cbind(intercept = 1, environment) %*% fit$total_coefficients)
      margin <- drop(differences %*% fit$margin_coefficients)
    } else {
      total <- fit$total_mean + fit$total_sd * score_engine_predict(method, fit$total_engine, environment)
      margin <- fit$margin_sd * (score_engine_predict(method, fit$margin_engine, differences) -
        score_engine_predict(method, fit$margin_engine, -differences)) / 2
    }
  }
  cbind(home = (total + margin) / 2, away = (total - margin) / 2)
}

score_metrics <- function(home, away, predicted_home, predicted_away) {
  errors <- c(predicted_home - home, predicted_away - away)
  c(team_mae = mean(abs(errors)), team_rmse = sqrt(mean(errors^2)),
    total_mae = mean(abs(predicted_home + predicted_away - home - away)),
    margin_mae = mean(abs(predicted_home - predicted_away - home + away)),
    home_bias = mean(predicted_home - home), away_bias = mean(predicted_away - away))
}

load_score_model <- function(path = "data/score_model.rds", benchmark_path = "data/score_benchmark.json") {
  benchmark <- jsonlite::fromJSON(benchmark_path, simplifyVector = FALSE)
  if (!identical(score_hash(path), benchmark$artifact$sha256)) stop("Score model artifact hash mismatch.")
  model <- readRDS(path)
  if (!identical(model$schema_version, 1L) || !identical(model$selected_model, benchmark$selected_model))
    stop("Score model artifact metadata mismatch.")
  # Require every identity even if both copies of the manifest have lost a key.
  for (identities in list(model$identities, benchmark$identities)) {
    if (!is.list(identities) || length(identities) != length(score_identity_files) ||
        !setequal(names(identities), score_identity_files) || anyDuplicated(names(identities)))
      stop("Score model identity manifest is missing required keys or contains unexpected keys.")
    for (file in score_identity_files) {
      value <- identities[[file]]
      if (!is.character(value) || length(value) != 1 || is.na(value) ||
          !grepl("^[a-f0-9]{64}$", value) || !file.exists(file) ||
          !identical(score_hash(file), value)) stop("Score model source/config/input hash mismatch: ", file)
    }
  }
  if (!identical(model$identities, benchmark$identities)) stop("Score model identity manifest mismatch.")
  if (!identical(model$seeds, list(fitting_seed = 20261104L, bootstrap_seed = 104L)) ||
      !identical(model$seeds, benchmark$seeds)) stop("Score model seed metadata mismatch.")
  validate_score_design(model$configuration)
  validate_score_design(benchmark$configuration)
  if (!identical(model$configuration, benchmark$configuration)) stop("Score model configuration mismatch.")
  if (!identical(benchmark$predictions$path, "data/score_predictions.csv") ||
      !file.exists(benchmark$predictions$path) ||
      !identical(score_hash(benchmark$predictions$path), benchmark$predictions$sha256))
    stop("Score prediction evidence hash mismatch.")
  model
}

predict_score_matchup <- function(model, history, home_id, away_id, game_date, neutral_site = NULL) {
  unavailable <- function(reason) list(available = FALSE, home_points = NA_real_, away_points = NA_real_,
    total = NA_real_, margin = NA_real_, explanation = "Experimental expected final points are unavailable.",
    inputs = list(), reason = reason)
  date <- tryCatch(as.Date(game_date), error = function(e) as.Date(NA))
  if (length(date) != 1 || is.na(date) || length(home_id) != 1 || length(away_id) != 1 ||
      is.na(home_id) || is.na(away_id) || !nzchar(as.character(home_id)) ||
      !nzchar(as.character(away_id)) || home_id == away_id) return(unavailable("Choose two different teams and a valid game date."))
  cutoff <- tryCatch(as.Date(model$cutoff_date), error = function(e) as.Date(NA))
  if (is.null(model$fit) || length(cutoff) != 1 || is.na(cutoff))
    return(unavailable("No trained score model is available."))
  if (date <= cutoff) return(unavailable("Choose a date after the score model training cutoff."))
  if (!"neutral_site" %in% names(history)) return(unavailable("History requires verified venue flags."))
  history <- tryCatch(model_games(history), error = function(e) e)
  if (inherits(history, "error")) return(unavailable(paste("History is invalid:", conditionMessage(history))))
  scheduled <- history[history$game_date == date & history$home_id == home_id & history$away_id == away_id, ]
  if (nrow(scheduled) > 1) return(unavailable("The scheduled matchup is ambiguous."))
  if (is.null(neutral_site)) {
    if (nrow(scheduled) != 1) return(unavailable("A scheduled venue flag is required."))
    neutral_site <- scheduled$neutral_site[1]
  }
  if (!is.logical(neutral_site) || length(neutral_site) != 1 || is.na(neutral_site))
    return(unavailable("A valid venue flag is required."))
  if (nrow(scheduled) == 1 && !identical(neutral_site, scheduled$neutral_site[1]))
    return(unavailable("Venue flag disagrees with the scheduled matchup."))
  if (nrow(scheduled) && "cup_final" %in% names(scheduled) &&
      (is.na(scheduled$cup_final[1]) || scheduled$cup_final[1]))
    return(unavailable("NBA Cup championships are outside this score model."))
  prior <- history[history$completed & history$game_date < date, ]
  if ("cup_final" %in% names(prior)) {
    if (anyNA(prior$cup_final)) return(unavailable("History contains unknown NBA Cup championship flags."))
    prior <- prior[!prior$cup_final, ]
  }
  fixture <- data.frame(game_id = "score-draft-request", game_date = date, home_id = as.character(home_id),
    away_id = as.character(away_id), home_score = NA_real_, away_score = NA_real_, completed = FALSE,
    season = as.integer(format(date, "%Y")) - as.integer(as.integer(format(date, "%m")) < 7),
    season_type = 2L, neutral_site = neutral_site)
  prior <- prior[names(fixture)]
  inputs <- tryCatch(tail(build_score_features(rbind(prior, fixture)), 1), error = function(e) e)
  if (inherits(inputs, "error")) return(unavailable(paste("Score features failed:", conditionMessage(inputs))))
  if (!inputs$score_eligible) return(unavailable("Each team needs at least five completed games earlier in the current season."))
  pair <- tryCatch(predict_score_candidate(model$fit, inputs), error = function(e) e)
  if (inherits(pair, "error")) return(unavailable(paste("Score prediction failed:", conditionMessage(pair))))
  if (length(pair) != 2 || any(!is.finite(pair)) || any(pair < 0))
    return(unavailable("The score model produced invalid expected points."))
  list(available = TRUE, home_points = unname(pair[1]), away_points = unname(pair[2]),
    total = unname(sum(pair)), margin = unname(pair[1] - pair[2]), reason = NULL,
    explanation = paste("Experimental expected final points, including overtime;", model$selected_model,
      "selected on historical development games. No score ranges or validated accuracy claim."),
    inputs = as.list(inputs[c("game_date", "home_current_n", "away_current_n", "home_recent_for",
      "away_recent_for", "home_recent_against", "away_recent_against", "scoring_environment",
      "home_advantage", model_feature_names)]))
}
