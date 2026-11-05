# Separate fixed V2 experiment. Original model code and artifacts are immutable.
basketball_v2_candidates <- c("frozen_reference", "ridge_legacy", "ridge_fundamentals",
  "ridge_player_history", "ridge_style", "xgboost_style", "random_forest_style")
basketball_v2_hash <- function(path) digest::digest(file = path, algo = "sha256")
basketball_v2_identity_files <- c("R/model.R", "R/score_model.R", "R/basketball_data.R",
  "R/basketball_features.R", "R/historical_availability.R", "R/basketball_injury_features.R",
  "R/basketball_model.R", "scripts/basketball_benchmark.R", "data/basketball_v2_design.json",
  "data/basketball_feature_dictionary.json", "data/basketball_injury_dictionary.json",
  "data/history.csv", "data/basketball_team_boxes.csv", "data/basketball_player_boxes.csv",
  "data/basketball_source_audit.json", "data/availability_history.csv", "data/availability_history_audit.json",
  "data/model.rds", "data/model_selection.json", "data/artifact_manifest.json", "data/benchmark.json",
  "data/benchmark_predictions.csv", "data/score_model.rds", "data/score_benchmark.json", "data/score_predictions.csv")

basketball_v2_configuration <- function() {
  x <- jsonlite::fromJSON("data/basketball_v2_design.json", simplifyVector = FALSE)
  expected <- c(fitting_seed = 20261105, bootstrap_seed = 20261105, bootstrap_draws = 500,
    bootstrap_calendar_block_days = 7, logistic_ridge = .005, score_ridge = .01,
    unpenalized_venue = 1, trees = 200, forest_depth = 4, forest_min_node = 40,
    forest_mtry = 2, boost_depth = 2, boost_rounds = 80, boost_eta = .05,
    boost_lambda = 5, boost_min_child_weight = 30, threads = 1,
    training_season_weight_retention = .5)
  actual <- unlist(x$settings)
  if (!identical(x$version, "basketball-v2-1") || !isTRUE(x$recorded_before_fitting) ||
      !identical(unlist(x$core_candidates_in_simplicity_order, use.names = FALSE), basketball_v2_candidates) ||
      !setequal(names(actual), names(expected)) || any(actual[names(expected)] != expected) ||
      x$minimum_common_development_games != 500 || x$minimum_common_games_per_window != 100 ||
      x$injury_tier$minimum_development_games != 300 || x$injury_tier$minimum_training_games_per_window != 200)
    stop("V2 configuration disagrees with the fixed experiment.")
  x
}

basketball_v2_spec <- function(candidate, injury = FALSE, remove = character()) {
  if (!candidate %in% basketball_v2_candidates[-1]) stop("No fitted V2 spec for ", candidate)
  bundle <- if (candidate %in% c("xgboost_style", "random_forest_style")) "style" else sub("^ridge_", "", candidate)
  blocks <- names(basketball_feature_bundles)[seq_len(match(bundle, names(basketball_feature_bundles)))]
  sets <- list(margin = unlist(lapply(basketball_feature_bundles[blocks], `[[`, "margin"), use.names = FALSE),
               total = unlist(lapply(basketball_feature_bundles[blocks], `[[`, "total"), use.names = FALSE))
  if (injury) {
    sets$margin <- c(sets$margin, basketball_injury_margin_names)
    sets$total <- c(sets$total, basketball_injury_total_names)
  }
  sets <- lapply(sets, setdiff, y = remove)
  list(candidate = candidate, bundle = bundle, family = if (startsWith(candidate, "ridge_")) "ridge" else
    if (candidate == "xgboost_style") "xgboost" else "random_forest", features = sets, injury = injury)
}

# Diagnostic-only substitution: remove joint shrinkage/opponent processing while
# retaining the selected specification and every other feature block.
basketball_v2_raw_profiles <- function(features) {
  required <- paste0(rep(c("home_raw_", "away_raw_"), each = length(basketball_rate_names)), basketball_rate_names)
  if (!all(required %in% names(features))) stop("Raw-profile diagnostic requires every earlier-only raw rate.")
  for (side in c("home", "away")) {
    for (name in basketball_rate_names) features[[paste0(side, "_", name)]] <- features[[paste0(side, "_raw_", name)]]
    features[[paste0(side, "_adjusted_ortg")]] <- features[[paste0(side, "_raw_ortg")]]
    features[[paste0(side, "_adjusted_drtg")]] <- features[[paste0(side, "_raw_drtg")]]
  }
  for (name in c(basketball_rate_names, "adjusted_ortg", "adjusted_drtg")) {
    home <- features[[paste0("home_", name)]]; away <- features[[paste0("away_", name)]]
    features[[paste0(name, "_diff")]] <- home - away
    features[[paste0(name, "_mean")]] <- (home + away) / 2
  }
  products <- list(
    style_three = cbind(features$home_three_rate * features$away_allow_three_accuracy,
      features$away_three_rate * features$home_allow_three_accuracy),
    style_rebound = cbind(features$home_oreb_rate * features$away_allow_oreb_rate,
      features$away_oreb_rate * features$home_allow_oreb_rate),
    style_turnover = cbind(features$away_tov_rate * features$home_force_tov_rate,
      features$home_tov_rate * features$away_force_tov_rate))
  for (name in names(products)) {
    features[[paste0(name, "_diff")]] <- products[[name]][, 1] - products[[name]][, 2]
    features[[paste0(name, "_mean")]] <- rowMeans(products[[name]])
  }
  features
}

basketball_v2_eligible <- function(features, spec, target) {
  flag <- if (spec$bundle == "legacy") if (target == "win") "legacy_win_eligible" else "legacy_total_eligible" else
    paste0(spec$bundle, "_eligible")
  needed <- unique(c(spec$features$margin, if (target == "score") spec$features$total))
  if (!all(c(flag, needed) %in% names(features))) return(rep(FALSE, nrow(features)))
  ok <- !is.na(features[[flag]]) & features[[flag]]
  if (spec$injury) ok <- ok & !is.na(features$injury_eligible) & features$injury_eligible
  ok & apply(features[needed], 1, function(x) is.numeric(x) && all(is.finite(x)))
}

basketball_v2_engine <- function(x, y, weights, family, kind, settings) {
  if (!nrow(x) || any(!is.finite(x)) || any(!is.finite(y))) stop("No finite eligible training rows.")
  signed <- kind != "total"
  if (signed) {
    x <- rbind(x, -x); y <- c(y, if (kind == "win") 1 - y else -y); weights <- rep(weights, 2)
  }
  # Mirroring fixes signed centers at zero; totals use training-only centers.
  center <- if (signed) rep(0, ncol(x)) else colSums(x * weights) / sum(weights)
  names(center) <- colnames(x)
  x <- sweep(x, 2, center, "-")
  scale <- sqrt(colSums(x^2 * weights) / sum(weights)); scale[scale < 1e-8] <- 1
  x <- sweep(x, 2, scale, "/")
  fit <- list(family = family, kind = kind, feature_names = colnames(x), center = center, scale = scale)
  if (family %in% c("ridge", "ols")) {
    if (kind == "total") x <- cbind(intercept = 1, x)
    penalty <- rep(if (kind == "win") settings$logistic_ridge else settings$score_ridge, ncol(x))
    if (family == "ols") penalty[] <- 0
    penalty[colnames(x) %in% c("intercept", "home_advantage")] <- 0
    if (kind == "win") {
      objective <- function(b) {
        eta <- drop(x %*% b)
        sum(weights * (pmax(eta, 0) + log1p(exp(-abs(eta))) - y * eta)) / sum(weights) + sum(penalty * b^2) / 2
      }
      gradient <- function(b) drop(crossprod(x, weights * (stats::plogis(drop(x %*% b)) - y))) / sum(weights) + penalty * b
      opt <- stats::optim(rep(0, ncol(x)), objective, gradient, method = "BFGS", control = list(maxit = 300))
      if (opt$convergence != 0) stop("Fixed ridge optimizer did not converge.")
      fit$coefficients <- stats::setNames(opt$par, colnames(x))
    } else fit$coefficients <- stats::setNames(drop(solve(crossprod(x, x * weights) / sum(weights) +
      diag(penalty, ncol(x)), crossprod(x, weights * y) / sum(weights))), colnames(x))
  } else {
    fit$response_center <- if (kind == "win") 0 else sum(weights * y) / sum(weights)
    fit$response_scale <- if (kind == "win") 1 else sqrt(sum(weights * (y - fit$response_center)^2) / sum(weights))
    if (fit$response_scale < 1e-8) fit$response_scale <- 1
    label <- (y - fit$response_center) / fit$response_scale
    set.seed(settings$fitting_seed)
    if (family == "random_forest") {
      if (!requireNamespace("ranger", quietly = TRUE)) stop("Installed ranger unavailable; no installation attempted.")
      if (kind == "win") label <- factor(y, levels = c(0, 1))
      fit$engine <- ranger::ranger(x = as.data.frame(x), y = label, probability = kind == "win",
        num.trees = settings$trees, mtry = min(settings$forest_mtry, ncol(x)),
        min.node.size = settings$forest_min_node, max.depth = settings$forest_depth,
        num.threads = settings$threads, seed = settings$fitting_seed, case.weights = weights)
    } else {
      if (!requireNamespace("xgboost", quietly = TRUE)) stop("Installed xgboost unavailable; no installation attempted.")
      fit$engine <- xgboost::xgb.train(params = list(objective = if (kind == "win") "binary:logistic" else "reg:squarederror",
        max_depth = settings$boost_depth, eta = settings$boost_eta, min_child_weight = settings$boost_min_child_weight,
        subsample = 1, colsample_bytree = 1, lambda = settings$boost_lambda,
        nthread = settings$threads, seed = settings$fitting_seed),
        data = xgboost::xgb.DMatrix(x, label = label, weight = weights), nrounds = settings$boost_rounds, verbose = 0)
    }
  }
  fit
}

basketball_v2_engine_predict <- function(fit, features, contributions = FALSE) {
  x <- as.matrix(features[fit$feature_names])
  if (!is.numeric(x) || any(!is.finite(x))) stop("Required feature is unknown or nonfinite.")
  x <- sweep(sweep(x, 2, fit$center, "-"), 2, fit$scale, "/")
  if (fit$family %in% c("ridge", "ols")) {
    if (fit$kind == "total") x <- cbind(intercept = 1, x)
    terms <- sweep(x, 2, fit$coefficients, "*")
    eta <- rowSums(terms)
    if (contributions) return(list(terms = terms, sum = eta,
      units = if (fit$kind == "win") "log_odds" else "points"))
    return(if (fit$kind == "win") stats::plogis(eta) else eta)
  }
  n <- nrow(x)
  both <- if (fit$kind == "total") x else rbind(x, -x)
  if (fit$family == "random_forest") {
    raw <- predict(fit$engine, data = as.data.frame(both), num.threads = 1)$predictions
    if (fit$kind == "win") raw <- raw[, "1"]
  } else raw <- predict(fit$engine, xgboost::xgb.DMatrix(both))
  if (fit$kind != "win") raw <- raw * fit$response_scale + fit$response_center
  if (fit$kind == "total") return(raw)
  if (fit$kind == "win") (raw[seq_len(n)] + 1 - raw[n + seq_len(n)]) / 2 else
    (raw[seq_len(n)] - raw[n + seq_len(n)]) / 2
}

fit_basketball_v2 <- function(features, target, candidate, spec = basketball_v2_spec(candidate)) {
  settings <- basketball_v2_configuration()$settings
  if (!target %in% c("win", "score") || !nrow(features) || anyNA(features$completed) || !all(features$completed) ||
      !all(basketball_v2_eligible(features, spec, target)) || anyNA(features$game_date) ||
      any(!is.finite(features$home_score)) || any(!is.finite(features$away_score)) ||
      any(features$home_score < 0 | features$away_score < 0 | features$home_score == features$away_score))
    stop("Fitting requires completed eligible, dated rows with known outcomes.")
  weights <- settings$training_season_weight_retention^(max(features$season) - features$season)
  weights <- weights / mean(weights)
  fit <- list(target = target, spec = spec, training_n = nrow(features),
    training_ids = as.character(features$game_id), cutoff_date = as.character(max(as.Date(features$game_date))))
  signed <- as.matrix(features[spec$features$margin])
  if (target == "win") fit$win <- basketball_v2_engine(signed,
    as.numeric(features$home_score > features$away_score), weights, spec$family, "win", settings)
  else {
    fit$margin <- basketball_v2_engine(signed, features$home_score - features$away_score, weights, spec$family, "margin", settings)
    fit$total <- basketball_v2_engine(as.matrix(features[spec$features$total]),
      features$home_score + features$away_score, weights, spec$family, "total", settings)
  }
  fit
}

basketball_v2_predict_fit <- function(fit, features) {
  if (!all(basketball_v2_eligible(features, fit$spec, fit$target))) stop("Required feature bundle unavailable.")
  if (fit$target == "win") {
    p <- basketball_v2_engine_predict(fit$win, features)
    if (any(!is.finite(p)) || any(p <= 0 | p >= 1)) stop("Invalid win probabilities.")
    return(p)
  }
  total <- basketball_v2_engine_predict(fit$total, features)
  margin <- basketball_v2_engine_predict(fit$margin, features)
  pair <- cbind(home_points = (total + margin) / 2, away_points = (total - margin) / 2)
  if (any(!is.finite(pair)) || any(pair < 0)) stop("Invalid expected points; no clipping or silent replacement.")
  pair
}

basketball_v2_loss <- function(rows, target) {
  if (target == "win") {
    p <- pmin(1 - 1e-12, pmax(1e-12, rows$probability)); y <- as.numeric(rows$home_score > rows$away_score)
    -y * log(p) - (1 - y) * log1p(-p)
  } else (abs(rows$home_points - rows$home_score) + abs(rows$away_points - rows$away_score)) / 2
}

basketball_v2_metrics <- function(rows, target) {
  rows <- rows[rows$available, , drop = FALSE]
  if (!nrow(rows)) return(list(n = 0L))
  if (target == "score") return(c(list(n = nrow(rows)), as.list(score_metrics(rows$home_score, rows$away_score,
    rows$home_points, rows$away_points))))
  p <- rows$probability; y <- as.numeric(rows$home_score > rows$away_score)
  calibration <- lapply(seq_len(10L), function(b) {
    keep <- p >= (b - 1) / 10 & if (b == 10) p <= 1 else p < b / 10
    n <- sum(keep); rate <- if (n) mean(y[keep]) else NA_real_; z <- stats::qnorm(.975)
    middle <- if (n) (rate + z^2 / (2 * n)) / (1 + z^2 / n) else NA_real_
    half <- if (n) z * sqrt(rate * (1 - rate) / n + z^2 / (4 * n^2)) / (1 + z^2 / n) else NA_real_
    data.frame(bin = b, lower = (b - 1) / 10, upper = b / 10, n = n,
      mean_probability = if (n) mean(p[keep]) else NA_real_, observed_rate = rate,
      wilson_lower = middle - half, wilson_upper = middle + half)
  })
  glm_fit <- tryCatch(suppressWarnings(stats::glm(y ~ stats::qlogis(p), family = stats::binomial())), error = function(e) NULL)
  co <- if (!is.null(glm_fit) && isTRUE(glm_fit$converged)) stats::coef(glm_fit) else c(NA_real_, NA_real_)
  list(n = nrow(rows), log_loss = mean(basketball_v2_loss(rows, target)), brier = mean((p - y)^2),
    favored_accuracy = mean((p >= .5) == y), calibration_intercept = unname(co[1]),
    calibration_slope = unname(co[2]), calibration = do.call(rbind, calibration))
}

basketball_v2_paired <- function(difference, dates) {
  if (!length(difference) || any(!is.finite(difference))) return(list(mean = NA_real_, se = NA_real_, lower = NA_real_, upper = NA_real_))
  # Calendar weeks keep nearby games together and leave seven-day boundaries fixed.
  week <- floor(as.numeric(as.Date(dates) - as.Date("1970-01-05")) / 7)
  blocks <- split(seq_along(difference), week)
  if (length(blocks) < 2L) return(list(mean = mean(difference), se = NA_real_, lower = NA_real_, upper = NA_real_))
  set.seed(20261105L)
  draws <- replicate(500L, {
    i <- unlist(blocks[sample.int(length(blocks), length(blocks), replace = TRUE)], use.names = FALSE)
    mean(difference[i])
  })
  list(mean = mean(difference), se = stats::sd(draws), lower = unname(stats::quantile(draws, .025)),
    upper = unname(stats::quantile(draws, .975)), blocks = length(blocks))
}

basketball_v2_select <- function(rows, target, windows = 1:3) {
  if (any(rows$split != "development") || any(as.Date(rows$game_date) > as.Date("2025-04-13")))
    stop("Assessment outcomes cannot enter V2 selection.")
  candidates <- basketball_v2_candidates
  common <- Reduce(intersect, lapply(candidates, function(name) rows$game_id[rows$model == name & rows$eligible]))
  reference <- rows[rows$model == "frozen_reference" & rows$game_id %in% common, ]
  reference <- reference[order(reference$game_id), ]
  counts <- table(factor(reference$fold, levels = windows))
  if (length(common) < 500L || any(counts < 100L)) return(list(selected = "frozen_reference",
    status = "no_eligible_champion", reason = "Common development cohort below fixed 500 overall / 100 per-window minimum.",
    common_ids = common, common_n = length(common), per_window_common_n = as.list(counts), comparisons = list()))
  loss <- list(); comparison <- list()
  for (name in candidates) {
    p <- rows[rows$model == name & rows$game_id %in% common, ]; p <- p[match(reference$game_id, p$game_id), ]
    success <- nrow(p) == nrow(reference) && !anyNA(p$available) && all(p$available)
    if (success) loss[[name]] <- basketball_v2_loss(p, target)
    comparison[[name]] <- list(model = name, complete = success,
      primary = if (success) mean(loss[[name]]) else NA_real_, common_n = nrow(reference),
      metrics = if (success) basketball_v2_metrics(p, target) else NULL,
      per_window_metrics = if (success) lapply(windows, function(w) c(list(fold = w),
        basketball_v2_metrics(p[p$fold == w, ], target))) else NULL)
  }
  if (is.null(loss$frozen_reference)) stop("Recorded frozen reference missing on common cohort.")
  best <- names(which.min(vapply(loss, mean, numeric(1))))
  for (name in names(loss)) {
    paired_best <- basketball_v2_paired(loss[[name]] - loss[[best]], reference$game_date)
    paired_frozen <- basketball_v2_paired(loss[[name]] - loss$frozen_reference, reference$game_date)
    differences <- vapply(windows, function(w) mean((loss[[name]] - loss$frozen_reference)[reference$fold == w]), numeric(1))
    comparison[[name]]$paired_best <- paired_best; comparison[[name]]$paired_frozen <- paired_frozen
    comparison[[name]]$window_difference_from_frozen <- differences
    comparison[[name]]$within_one_se <- is.finite(paired_best$se) && paired_best$mean <= paired_best$se + 1e-12
    comparison[[name]]$complexity_gate <- name == "frozen_reference" ||
      (paired_frozen$mean <= -if (target == "win") .002 else .10) &&
      all(differences <= if (target == "win") .01 else .5)
  }
  within <- candidates[vapply(comparison, function(x) isTRUE(x$within_one_se), logical(1))]
  proposed <- within[1]
  selected <- if (length(proposed) && isTRUE(comparison[[proposed]]$complexity_gate)) proposed else "frozen_reference"
  list(selected = selected, best_mean = best, proposed_one_se = proposed,
    status = if (selected == "frozen_reference") "frozen_reference_retained" else "enriched_champion",
    reason = if (selected == "frozen_reference") "Fixed simplicity/complexity gate retained the recorded frozen reference." else "Passed fixed common-cohort simplicity and complexity gates.",
    common_ids = reference$game_id, common_n = nrow(reference), per_window_common_n = as.list(counts), comparisons = comparison)
}

load_basketball_model <- function(path = "data/basketball_v2_model.rds", benchmark_path = "data/basketball_v2_benchmark.json") {
  benchmark <- jsonlite::fromJSON(benchmark_path, simplifyVector = FALSE)
  if (!file.exists(path) || !identical(basketball_v2_hash(path), benchmark$artifact$sha256)) stop("V2 model artifact hash mismatch.")
  model <- readRDS(path)
  if (!identical(model$schema_version, 1L) || !identical(model$version, "basketball-v2-1") ||
      !identical(model$selected, benchmark$selected) || !identical(model$cutoff_date, "2026-04-12") ||
      !identical(model$selection_uses_2025_26, FALSE)) stop("V2 model metadata mismatch.")
  state <- model$feature_state
  if (!is.list(state) || !identical(state$kind, "basketball_checkpoint_v1") ||
      !identical(as.character(state$cutoff_date), model$cutoff_date) || !is.data.frame(state$index) ||
      nrow(state$index) != 3690L || anyDuplicated(state$index$game_id) ||
      any(as.Date(state$index$game_date) > as.Date(model$cutoff_date)) ||
      !identical(digest::digest(state, algo = "sha256"), benchmark$feature_state$sha256) ||
      !identical(benchmark$feature_state$kind, state$kind)) stop("V2 feature checkpoint identity/cutoff mismatch.")
  for (manifest in list(model$identities, benchmark$identities)) {
    if (!is.list(manifest) || length(manifest) != length(basketball_v2_identity_files) ||
        !setequal(names(manifest), basketball_v2_identity_files) || anyDuplicated(names(manifest))) stop("V2 identity manifest requires every exact source/config/input/frozen key.")
    for (file in basketball_v2_identity_files) if (!is.character(manifest[[file]]) || length(manifest[[file]]) != 1L ||
      !file.exists(file) || !identical(basketball_v2_hash(file), manifest[[file]])) stop("V2 source/config/input/frozen hash mismatch: ", file)
  }
  if (!identical(model$identities, benchmark$identities) ||
      !identical(model$configuration, basketball_v2_configuration()) ||
      !identical(model$configuration, benchmark$configuration)) stop("V2 configuration/identity manifest mismatch.")
  if (!identical(model$evidence$predictions, benchmark$predictions) ||
      !identical(model$evidence$ablation, benchmark$ablation)) stop("V2 evidence manifests disagree with the saved model.")
  if (!identical(benchmark$predictions$path, "data/basketball_v2_predictions.csv") ||
      !identical(benchmark$ablation$path, "data/basketball_v2_ablation.json")) stop("V2 evidence paths disagree with required artifacts.")
  for (evidence in list(benchmark$predictions, benchmark$ablation)) if (
    !file.exists(evidence$path) || !identical(basketball_v2_hash(evidence$path), evidence$sha256)) stop("V2 prediction/ablation evidence hash mismatch.")
  model$model_sha256 <- benchmark$artifact$sha256
  model
}

predict_basketball_v2 <- function(model, one_feature_row, injury_feature_row = NULL) {
  out <- list(available = FALSE, win_available = FALSE, score_available = FALSE, probability = NA_real_,
    home_points = NA_real_, away_points = NA_real_, total = NA_real_, margin = NA_real_,
    version = model$version, win_model = model$selected$win, score_model = model$selected$score,
    win_bundle = NA_character_, score_bundle = NA_character_, win_tier = "unavailable", score_tier = "unavailable",
    win_reason = "", score_reason = "", reasons = character(), contributions = list(), context = list())
  fail <- function(reason) { out$win_reason <- out$score_reason <- reason; out$reasons <- reason; out }
  row <- one_feature_row
  if (!is.data.frame(row) || nrow(row) != 1L || !all(c("game_id", "game_date", "home_id", "away_id", "neutral_site", "season_type", "cup_final") %in% names(row)))
    return(fail("One complete indexed fixture feature row is required."))
  date <- tryCatch(as.Date(row$game_date), error = function(e) as.Date(NA))
  cutoff <- tryCatch(as.Date(model$cutoff_date), error = function(e) as.Date(NA))
  if (length(date) != 1L || is.na(date) || length(cutoff) != 1L || is.na(cutoff) || date <= cutoff)
    return(fail("Fixture date must be after the saved model training cutoff."))
  if (anyNA(row[c("game_id", "home_id", "away_id", "neutral_site", "season_type", "cup_final")]) ||
      !is.logical(row$neutral_site) || row$home_id == row$away_id || row$season_type != 2 || row$cup_final ||
      any(!nzchar(as.character(unlist(row[c("game_id", "home_id", "away_id")]))))) return(fail("Invalid or unsupported fixture identity, venue or scope."))
  if (isTRUE(row$completed)) return(fail("Completed fixtures cannot receive new prospective estimates."))
  if (!"home_advantage" %in% names(row) || !is.finite(row$home_advantage) ||
      row$home_advantage != as.integer(!row$neutral_site)) return(fail("Venue feature disagrees with the verified fixture venue flag."))
  for (target in c("win", "score")) {
    candidate <- model$selected[[target]]; core <- model$fits[[target]]; active <- core; tier <- "core"
    reason <- "Core feature tier; archived injury tier was not promoted or is unavailable."
    enhanced <- model$injury_fits[[target]]
    if ((identical(candidate, "frozen_reference") || is.null(core)) && is.null(enhanced)) {
      out[[paste0(target, "_reason")]] <- "Recorded frozen reference retained; caller must apply explicit original-model fallback."
      next
    }
    valid_injury <- !is.null(enhanced) && is.data.frame(injury_feature_row) && nrow(injury_feature_row) == 1L &&
      identical(as.character(injury_feature_row$game_id), as.character(row$game_id)) && isTRUE(injury_feature_row$injury_eligible)
    if (valid_injury) {
      for (name in setdiff(names(injury_feature_row), "game_id")) row[[name]] <- injury_feature_row[[name]]
      if (basketball_v2_eligible(row, enhanced$spec, target)) { active <- enhanced; tier <- "injury"; reason <- "Promoted fixed-120-minute injury tier; caller verified live report/tipoff eligibility." }
    }
    if (is.null(active)) {
      out[[paste0(target, "_reason")]] <- "Injury tier unavailable; caller must apply explicit frozen-reference fallback."
      next
    }
    prediction <- tryCatch(basketball_v2_predict_fit(active, row), error = function(e) e)
    if (inherits(prediction, "error") && tier == "injury" && !is.null(core)) {
      active <- core; tier <- "core"; reason <- "Injury input failed; explicit core fallback."
      prediction <- tryCatch(basketball_v2_predict_fit(active, row), error = function(e) e)
    }
    out[[paste0(target, "_bundle")]] <- active$spec$bundle
    if (inherits(prediction, "error")) { out[[paste0(target, "_reason")]] <- conditionMessage(prediction); next }
    out[[paste0(target, "_available")]] <- TRUE; out[[paste0(target, "_tier")]] <- tier
    if (tier == "injury") out[[paste0(target, "_model")]] <- paste0(active$spec$family, "_", active$spec$bundle, "_injury_addon")
    out[[paste0(target, "_reason")]] <- reason
    if (target == "win") out$probability <- unname(prediction[1]) else {
      out$home_points <- unname(prediction[1, 1]); out$away_points <- unname(prediction[1, 2])
      out$total <- out$home_points + out$away_points; out$margin <- out$home_points - out$away_points
    }
    for (kind in if (target == "win") "win" else c("total", "margin")) {
      engine <- active[[kind]]
      if (engine$family %in% c("ridge", "ols")) out$contributions[[kind]] <- basketball_v2_engine_predict(engine, row, TRUE)
      else out$context[[kind]] <- as.list(row[engine$feature_names])
    }
  }
  out$available <- out$win_available || out$score_available
  out$reasons <- unique(c(out$win_reason, out$score_reason))
  out
}
