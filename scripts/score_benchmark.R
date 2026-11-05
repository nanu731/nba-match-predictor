# Run from the project root. No downloads, installs, tuning, or final-season evaluation.
source("R/model.R")
source("R/score_model.R")
design <- jsonlite::fromJSON("data/score_design.json", simplifyVector = FALSE)
validate_score_design(design)
initial_path <- "data/score_initial_benchmark.json"
if (!file.exists(initial_path)) stop("Preserve the initial score benchmark before this reviewed metadata run.")
initial <- jsonlite::fromJSON(initial_path)
previous_fit <- readRDS("data/score_model.rds")$fit
provenance <- list(initial_benchmark_path = initial_path, initial_benchmark_sha256 = score_hash(initial_path),
  initial_generated_at = initial$generated_at, initial_selected_model = initial$selected_model,
  initial_predictions_sha256 = initial$predictions$sha256, initial_artifact_sha256 = initial$artifact$sha256,
  clarification = design$implementation_clarification)
games <- read.csv("data/history.csv", stringsAsFactors = FALSE)
games <- model_games(games)
if ("cup_final" %in% names(games)) games <- games[!is.na(games$cup_final) & !games$cup_final, ]
games <- games[games$completed, ]
windows <- jsonlite::fromJSON("data/benchmark.json")$split_metadata$validation_windows
# Build development features without exposing any 2025-26 outcomes to selection.
development <- games[games$game_date <= as.Date(max(windows$validation_end)), ]
features <- build_score_features(development)
predictions <- list(); failures <- list(); coverage <- list()
for (fold in seq_len(nrow(windows))) {
  window <- windows[fold, ]
  train <- features[features$game_date < as.Date(window$validation_start) & features$score_eligible, ]
  observed <- features[features$game_date >= as.Date(window$validation_start) &
    features$game_date <= as.Date(window$validation_end), ]
  valid <- observed[observed$score_eligible, ]
  coverage[[fold]] <- data.frame(fold = fold, training_eligible = nrow(train),
    observed = nrow(observed), eligible = nrow(valid),
    insufficient_history = sum(!observed$score_eligible))
  fits <- list()
  for (name in score_candidate_names) {
    result <- tryCatch({
      fit <- fit_score_candidate(name, train, members = fits)
      pair <- predict_score_candidate(fit, valid)
      if (any(!is.finite(pair)) || any(pair < 0)) stop("Nonfinite or negative development output.")
      list(fit = fit, pair = pair)
    }, error = function(e) e)
    row <- data.frame(game_id = valid$game_id, game_date = as.character(valid$game_date),
      fold = fold, model = name, home_score = valid$home_score, away_score = valid$away_score,
      home_points = NA_real_, away_points = NA_real_, available = FALSE, reason = "")
    if (inherits(result, "error")) {
      reason <- conditionMessage(result)
      failures[[length(failures) + 1L]] <- data.frame(model = name, fold = fold, reason = reason)
      row$reason <- reason
      cat("Window", fold, name, "FAILED:", reason, "\n")
    } else {
      fits[[name]] <- result$fit
      row$home_points <- result$pair[, 1]; row$away_points <- result$pair[, 2]
      row$available <- TRUE
      cat("Window", fold, name, "team MAE", round(mean((abs(row$home_points - row$home_score) +
        abs(row$away_points - row$away_score)) / 2), 4), "\n")
    }
    predictions[[length(predictions) + 1L]] <- row
  }
}
predictions <- do.call(rbind, predictions)
coverage <- do.call(rbind, coverage)
failures <- if (length(failures)) do.call(rbind, failures) else data.frame(model = character(), fold = integer(), reason = character())
metrics <- do.call(rbind, lapply(score_candidate_names, function(name) {
  p <- predictions[predictions$model == name, ]
  complete <- all(p$available)
  value <- if (complete) score_metrics(p$home_score, p$away_score, p$home_points, p$away_points) else
    stats::setNames(rep(NA_real_, 6), c("team_mae", "team_rmse", "total_mae", "margin_mae", "home_bias", "away_bias"))
  data.frame(model = name, status = if (complete) "success" else "failed", issued = sum(p$available),
    eligible_fixtures = nrow(p), as.list(value), row.names = NULL)
}))
best <- metrics$model[which.min(metrics$team_mae)]
if (!length(best)) stop("Every candidate failed; no score artifact is produced.")
reference <- predictions[predictions$model == best, ]
reference_loss <- (abs(reference$home_points - reference$home_score) + abs(reference$away_points - reference$away_score)) / 2
days <- split(seq_len(nrow(reference)), reference$game_date)
metrics$paired_standard_error <- NA_real_
for (name in metrics$model[metrics$status == "success"]) {
  candidate <- predictions[predictions$model == name, ]
  if (!identical(candidate$game_id, reference$game_id)) stop("Candidate fixtures are misaligned.")
  loss <- (abs(candidate$home_points - candidate$home_score) + abs(candidate$away_points - candidate$away_score)) / 2
  set.seed(104L)
  differences <- replicate(500, {
    i <- unlist(days[sample.int(length(days), length(days), replace = TRUE)], use.names = FALSE)
    mean(loss[i] - reference_loss[i])
  })
  metrics$paired_standard_error[metrics$model == name] <- stats::sd(differences)
}
metrics$within_one_se <- metrics$status == "success" &
  metrics$team_mae - min(metrics$team_mae, na.rm = TRUE) <= metrics$paired_standard_error + 1e-12
selected <- metrics$model[which(metrics$within_one_se)[1]]
per_window <- do.call(rbind, lapply(score_candidate_names, function(name) do.call(rbind,
  lapply(seq_len(nrow(windows)), function(fold) {
    p <- predictions[predictions$model == name & predictions$fold == fold, ]
    values <- if (all(p$available)) score_metrics(p$home_score, p$away_score, p$home_points, p$away_points) else
      stats::setNames(rep(NA_real_, 6), c("team_mae", "team_rmse", "total_mae", "margin_mae", "home_bias", "away_bias"))
    data.frame(model = name, fold = fold, n = nrow(p), issued = sum(p$available), as.list(values), row.names = NULL)
  }))))
# Selection is finished before the already-examined third season enters this deployment refit.
all_features <- build_score_features(games)
refit_features <- all_features[all_features$score_eligible, ]
if (selected == "fixed_blend") {
  members <- lapply(c("ols", "xgboost"), fit_score_candidate, features = refit_features)
  names(members) <- c("ols", "xgboost")
  fit <- fit_score_candidate(selected, refit_features, members)
} else fit <- fit_score_candidate(selected, refit_features)
if (!identical(selected, initial$selected_model) || !identical(fit, previous_fit) ||
    !isTRUE(all.equal(metrics, initial$metrics, tolerance = 1e-10, check.attributes = FALSE)) ||
    !isTRUE(all.equal(per_window, initial$per_window, tolerance = 1e-10, check.attributes = FALSE)))
  stop("The reviewed metadata run changed fitted weights, selection or numerical metrics.")
identities <- stats::setNames(lapply(score_identity_files, score_hash), score_identity_files)
model <- list(schema_version = 1L, status = "experimental expected final points; not prospectively validated",
  selected_model = selected, fit = fit, cutoff_date = as.character(max(games$game_date)),
  trained_through = as.character(max(games$game_date)), training_n = nrow(refit_features),
  configuration = design, identities = identities, seeds = list(fitting_seed = 20261104L, bootstrap_seed = 104L),
  development_cutoff = as.character(max(development$game_date)), selection_uses_2025_26 = FALSE)
candidate_predictions <- tempfile(fileext = ".csv")
write.csv(predictions, candidate_predictions, row.names = FALSE, na = "")
if (!identical(score_hash(candidate_predictions), initial$predictions$sha256))
  stop("The reviewed metadata run changed saved per-game predictions.")
saveRDS(model, "data/score_model.rds", compress = "xz")
if (!file.copy(candidate_predictions, "data/score_predictions.csv", overwrite = TRUE))
  stop("Could not save unchanged score prediction evidence.")
benchmark <- list(schema_version = 1L, generated_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  status = "Exploratory development comparison; no independent 2025-26 or prospective evaluation",
  selected_model = selected, best_mean_model = best, selection_rule = design$selection,
  selection_uses_2025_26 = FALSE, development_cutoff = model$development_cutoff,
  deployment_training_cutoff = model$cutoff_date, deployment_training_n = model$training_n,
  logistic = "Unsuitable for numerical scores: the frozen logistic classifier estimates win probability, not final points.",
  configuration = design, seeds = model$seeds, provenance = provenance,
  metrics = metrics, per_window = per_window,
  validation_windows = windows, coverage = coverage, failures = failures,
  identities = identities, artifact = list(path = "data/score_model.rds", sha256 = score_hash("data/score_model.rds")),
  predictions = list(path = "data/score_predictions.csv", sha256 = score_hash("data/score_predictions.csv")),
  runtime = list(R = as.character(getRversion()), packages = as.list(vapply(c("digest", "jsonlite", "ranger", "xgboost", "nnet"),
    function(package) as.character(utils::packageVersion(package)), character(1)))))
jsonlite::write_json(benchmark, "data/score_benchmark.json", pretty = TRUE, auto_unbox = TRUE, digits = 12, na = "null")
format_metric <- function(x) ifelse(is.finite(x), sprintf("%.3f", x), "failed")
metric_rows <- apply(metrics, 1, function(row) paste0("| ", row[["model"]], " | ", row[["status"]],
  " | ", format_metric(as.numeric(row[["team_mae"]])), " | ", format_metric(as.numeric(row[["team_rmse"]])),
  " | ", format_metric(as.numeric(row[["total_mae"]])), " | ", format_metric(as.numeric(row[["margin_mae"]])),
  " | ", format_metric(as.numeric(row[["home_bias"]])), " / ", format_metric(as.numeric(row[["away_bias"]])),
  " | ", format_metric(as.numeric(row[["paired_standard_error"]])), " | ", row[["within_one_se"]], " |"))
window_rows <- apply(per_window, 1, function(row) paste0("| ", row[["model"]], " | ", row[["fold"]], " | ",
  row[["n"]], " | ", format_metric(as.numeric(row[["team_mae"]])), " | ", format_metric(as.numeric(row[["team_rmse"]])),
  " | ", format_metric(as.numeric(row[["total_mae"]])), " | ", format_metric(as.numeric(row[["margin_mae"]])),
  " | ", format_metric(as.numeric(row[["home_bias"]])), " / ", format_metric(as.numeric(row[["away_bias"]])), " |"))
report <- c("# Exploratory expected-final-score experiment", "",
  paste0("Selected **", selected, "** using development data only. Lowest measured development MAE: **", best,
    "**. This is an experimental point preview, not validated future accuracy or a confirmatory release."), "",
  "The target is recorded final points including overtime. Home and away points determine total and home-minus-away margin. An expected score is an average; rounded averages may tie. No simulations, ranges or score-derived win probabilities are supplied.", "",
  "## Design and data boundaries", "",
  "The ten fixed specifications in `data/score_design.json` were attempted on identical eligible fixtures in the existing three expanding 2024–25 windows, initially trained on 2023–24. All games receive equal training weight. Failed methods remain in the report and prediction record and cannot win selection. There were no setting searches or outcome-driven retries.", "",
  "2025–26 outcomes were excluded from development feature construction, fitting and selection. After selection, only the selected specification was refitted on all three examined seasons for the deployment draft. Those data are not a fresh score-model test; no 2025–26 score evaluation is reported.", "",
  "Inputs include only completed regular-season games on earlier game dates. All fixtures on a date are read before any result from that date updates features. Historical dates do not establish verified midnight completion or source-arrival times. NBA Cup championship games are excluded. Injuries, news, lineups, possessions and player effects are absent.", "",
  "Recent scoring means use up to ten previous current-season games and require at least five per team. Rating, margin, rest and back-to-back rules match the frozen feature builder. Ratings shrink halfway toward 1500 between seasons; scoring/margin windows and minimum-game counts reset. Only current-season scoring histories count toward score eligibility.", "",
  "## Review clarification and original evidence", "",
  "After review, metadata now explicitly distinguish fitting seed 20261104 from date-bootstrap seed 104. Bootstrap 104 was fixed in the implementation before the first run but omitted from the initial JSON; it has been retained. Several fixed engine settings that were already implemented are now explicit too. This is a documentation and validation correction after examining results, not a new preregistration, retuning or fresh independent test.", "",
  "The reviewed rerun checks byte-identical saved predictions, identical selected fitted weights and selection, and unchanged numerical metrics (allowing only the original JSON rounding). No fitted predictions, hyperparameters, errors or bootstrap standard errors changed. Strict design equality checks now reject unsupported changes; the identity manifest now also includes the frozen benchmark that supplies validation windows.", "",
  paste0("Original benchmark preserved at `", initial_path, "` (SHA-256 `", provenance$initial_benchmark_sha256,
    "`), generated ", provenance$initial_generated_at, ". Original selection: **", provenance$initial_selected_model,
    "**. Original predictions SHA-256: `", provenance$initial_predictions_sha256, "`."), "",
  "## Algorithms", "",
  "League mean uses training mean game total plus a through-origin signed venue-margin estimate (neutral venue = zero). Recent for/against averages each team's recent points scored with the opponent's recent points allowed; half of a training-estimated residual venue margin is added to one side and subtracted from the other.", "",
  "OLS fits total on an intercept and the symmetric average recent combined total, and margin on signed venue, rating, recent-margin, rest and back-to-back differences, with no margin intercept. Ordinary least squares chooses weights that minimize squared numerical errors. Ridge uses the same standardized inputs with fixed 0.01 coefficient penalty and an unpenalized total intercept. Training-only standardization keeps the ridge penalty comparable across inputs.", "",
  "Poisson and Gamma log-link regressions fit stacked per-side points with a shared scoring environment and opposite signed venue/difference terms. These are numerical point models; Poisson's mean–variance assumption need not describe actual basketball scoring. Logistic regression is unsuitable for this numeric target: the frozen logistic classifier predicts who wins, not how many points either team scores.", "",
  "Random forest (200 trees, depth 4, minimum node 40), shallow boosting (80 rounds, depth 2, rate 0.05, lambda 5, minimum child weight 30), and a three-unit neural network (decay 1, maximum 300 iterations) fit separate total/margin regressions. Forest mtry is the smaller of 2 and the available input count. Regression targets are standardized on training only. Mirrored margin training and opposite-perspective averaging enforce symmetry. Fixed blend averages OLS and boosted points equally. Fitting seed is 20261104; neural nonconvergence fails without a retry.", "",
  "For every method, swapping team and venue perspective preserves total and negates margin; neutral sites have zero venue boost. Singular fits and nonfinite/negative predictions fail; outputs are never clipped or silently replaced.", "",
  "## Development results", "",
  paste0("Observed validation fixtures: ", sum(coverage$observed), "; eligible: ", sum(coverage$eligible),
    "; withheld for fewer than five earlier current-season games: ", sum(coverage$insufficient_history), "."), "",
  "Primary metric is average per-team absolute error in points; lower is better. RMSE is per-team root mean squared error. Bias is predicted minus recorded points. The paired standard error resamples whole dates 500 times (seed 104) against the best mean-MAE candidate. The first candidate in declared simplicity order within one paired standard error of that best is selected; this is a simplicity rule, not a significance or release test.", "",
  "| Method | Status | Team MAE | Team RMSE | Total MAE | Margin MAE | Home / away bias | Paired SE | Within one SE |",
  "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |", metric_rows, "",
  "| Method | Window | Eligible games | Team MAE | Team RMSE | Total MAE | Margin MAE | Home / away bias |",
  "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |", window_rows, "",
  "## Failures and deployment limits", "",
  if (!nrow(failures)) "No candidate fitting or development prediction failures occurred." else
    paste(apply(failures, 1, function(row) paste0("- Window ", row[["fold"]], " ", row[["model"]], ": ", row[["reason"]])), collapse = "\n"), "",
  paste0("The selected refit uses ", model$training_n, " eligible games through ", model$cutoff_date,
    ". Prediction dates at or before that training cutoff are withheld. The application must additionally verify schedule, regular-season/Cup scope, source coverage/freshness and pre-tipoff issuance; the score function verifies dates, teams, venue, current-season minimum history and finite nonnegative outputs."), "",
  "`load_score_model()` verifies the model SHA-256 against the separate benchmark and requires all source, configuration, benchmark-script, historical-input and validation-window-source identities, and verifies the saved prediction-evidence hash before application use. This detects accidental staleness; it is not a signed security guarantee. Prediction failures return an explicit unavailable state. The saved CSV retains each eligible candidate/window prediction or failure. JSON retains window coverage, full metrics, failures, settings, versions and artifact hashes.", "",
  "Scores and the frozen win forecast are separate estimates and may favor different teams. They must be disclosed without forcing agreement. Prospective cohort size, frozen issuance policy, reliability thresholds and any future distribution/release gates remain unresolved in `SCORE_MODEL_PLAN.md`.")
writeLines(report, "SCORE_EXPERIMENT.md")
print(metrics, row.names = FALSE)
cat("SELECTED:", selected, "; BEST MEAN:", best, "\n")
