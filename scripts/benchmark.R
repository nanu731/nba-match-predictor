# Run from the project root: Rscript scripts/benchmark.R
# One fixed experiment. Existing results are reused, never silently retuned.
source("R/model.R")
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("jsonlite must be installed.")
if (!file.exists("data/history.csv")) stop("Fetch verified historical games first; no substitute data is used.")

input_hash <- unname(tools::md5sum("data/history.csv"))
implementation_hash <- unname(tools::md5sum("R/model.R"))
experiment <- list(schema_version = 1L, input_md5 = input_hash,
  implementation_md5 = implementation_hash,
  benchmark_script_md5 = unname(tools::md5sum("scripts/benchmark.R")),
  code_revision = unname(system2("git", c("rev-parse", "HEAD"), stdout = TRUE)),
  candidate_config = model_configuration(),
  protocol = list(
    holdout = "Coefficients fixed throughout final season; only lagged features update from earlier completed games.",
    production_refit = "After locked evaluation only: refit the frozen selected method/configuration using all three seasons; no holdout-driven selection changes.",
    eligibility = "All completed regular-season games; same rows for every candidate, initial unknown history uses explicit neutral priors.",
    live_eligibility = "At least five prior completed games per team, valid distinct IDs, date strictly after fitted-through cutoff.",
    preprocessing = "Estimated only inside each chronological training window; no full-dataset preprocessing."))
lock_path <- "data/model_selection.json"
if (file.exists(lock_path)) {
  locked <- jsonlite::read_json(lock_path, simplifyVector = FALSE)
  if (!identical(locked$input_md5, input_hash) || !identical(locked$implementation_md5, implementation_hash))
    stop("This experiment is locked. Inputs or implementation changed; preserve the earlier test and review a new experiment explicitly.")
  if (all(file.exists(c("data/benchmark.json", "data/model.rds", "data/benchmark_predictions.csv")))) {
    source("R/artifacts.R")
    verify_artifacts()
    message("Reusing the completed, locked experiment; holdout was not evaluated again.")
    quit(save = "no", status = 0)
  }
  stop("A selection lock exists without complete outputs. Review the interrupted experiment before continuing.")
}

games <- model_games(utils::read.csv("data/history.csv", stringsAsFactors = FALSE))
games <- games[games$completed, ]
games <- games[order(games$game_date, games$game_id), ]
if (length(unique(games$season)) != 3L) stop("This fixed pilot requires exactly three seasons.")
model <- train_model(games)
experiment$selected_model <- model$selected_model
experiment$selection_rule <- model$selection_rule
experiment$selection <- model$selection
experiment$split_metadata <- model$split_metadata
experiment$selection_frozen_at <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
jsonlite::write_json(experiment, lock_path, auto_unbox = TRUE, pretty = TRUE, na = "null")
message("Selection frozen using development only: ", model$selected_model)

# First and only evaluation of final-season outcomes, after selection is saved.
features <- build_features(games)
holdout <- features[features$season == model$split_metadata$holdout_season, ]
predictions <- dplyr::bind_rows(model$validation,
  prediction_rows(model$candidate_fits, holdout, "holdout"))
stopifnot(all(is.finite(predictions$probability)), all(predictions$probability > 0),
          all(predictions$probability < 1), !anyNA(predictions$home_win))

summaries <- list(); calibration <- list(); index <- 0L
for (split in c("validation", "holdout")) {
  baseline <- predictions[predictions$model == "home_baseline" & predictions$split == split, ]
  for (name in model_candidate_names) {
    index <- index + 1L
    p <- predictions[predictions$model == name & predictions$split == split, ]
    stopifnot(identical(p$game_id, baseline$game_id))
    score <- model_scores(p$home_win, p$probability)
    uncertainty <- date_bootstrap(p)
    # Paired resampling compares the same dates/games with the home baseline.
    candidate_loss <- -p$home_win * log(p$probability) - (1 - p$home_win) * log1p(-p$probability)
    baseline_loss <- -baseline$home_win * log(baseline$probability) -
      (1 - baseline$home_win) * log1p(-baseline$probability)
    days <- split(seq_len(nrow(p)), p$game_date)
    set.seed(104L)
    difference <- replicate(500L, {
      i <- unlist(days[sample.int(length(days), length(days), replace = TRUE)], use.names = FALSE)
      mean(candidate_loss[i] - baseline_loss[i])
    })
    summaries[[index]] <- data.frame(model = name, split = split, n = nrow(p),
      log_loss = unname(score["log_loss"]), brier = unname(score["brier"]),
      accuracy = unname(score["accuracy"]), uncertainty,
      log_loss_difference_from_baseline = mean(candidate_loss - baseline_loss),
      difference_lower = unname(stats::quantile(difference, 0.025)),
      difference_upper = unname(stats::quantile(difference, 0.975)))
    bin <- pmin(10L, floor(p$probability * 10) + 1L)
    calibration[[index]] <- dplyr::bind_rows(lapply(1:10, function(b) {
      rows <- bin == b
      data.frame(model = name, split = split, bin = b, lower = (b - 1) / 10,
        upper = b / 10, n = sum(rows),
        mean_probability = if (any(rows)) mean(p$probability[rows]) else NA_real_,
        observed_home_win = if (any(rows)) mean(p$home_win[rows]) else NA_real_)
    }))
  }
}
metrics <- dplyr::bind_rows(summaries)

# Deployment refit was declared before holdout evaluation: retain the frozen
# method/configuration, then fit that one method on all available results.
production_fit <- if (model$selected_model == "ensemble") {
  list(method = "ensemble", members = lapply(c("logistic", "xgboost"), fit_candidate, features = features))
} else fit_candidate(model$selected_model, features)
model$fit <- production_fit
model$candidate_fits <- NULL
model$validation <- NULL
model$development_trained_through <- model$trained_through
model$trained_through <- model$cutoff_date <- as.character(max(games$game_date))
model$selection_frozen_at <- experiment$selection_frozen_at
model$input_md5 <- input_hash
model$implementation_md5 <- implementation_hash
model$code_revision <- experiment$code_revision
model$split_metadata$production_refit <- "Frozen selected method/configuration fitted on all three seasons after one holdout evaluation; holdout never changes selection."
model$package_versions <- vapply(c("R", "dplyr", "ranger", "xgboost", "nnet"), function(package)
  if (package == "R") as.character(getRversion()) else as.character(utils::packageVersion(package)), character(1))
saveRDS(model, "data/model.rds.tmp")
# Verify the persisted engine can predict before publishing the artifact.
restored <- readRDS("data/model.rds.tmp")
stopifnot(isTRUE(all.equal(predict_candidate(model$fit, tail(features, 2)),
                          predict_candidate(restored$fit, tail(features, 2)), tolerance = 1e-12)))

labels <- c(home_baseline = "Home-win frequency", bradley_terry = "Bradley–Terry",
  logistic = "Logistic regression", random_forest = "Random forest", xgboost = "Shallow boosted trees",
  neural_net = "Tiny neural network", ensemble = "Equal logistic / boosted-tree blend")
report <- list(schema_version = 1L,
  generated_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  selected_model = model$selected_model, selected_model_label = unname(labels[model$selected_model]),
  model_labels = as.list(labels), selection_rule = model$selection_rule,
  selection_frozen_at = experiment$selection_frozen_at,
  trained_through = model$trained_through, development_trained_through = model$development_trained_through,
  features = model_feature_names, selection = model$selection,
  metrics = metrics, calibration = dplyr::bind_rows(calibration),
  split_metadata = model$split_metadata, candidate_config = model$candidate_config,
  sample = list(games = nrow(games), seasons = sort(unique(games$season)),
    start = as.character(min(games$game_date)), end = as.character(max(games$game_date)),
    neutral_site_games = sum(games$neutral_site), excluded_incomplete_games = sum(!model_games(utils::read.csv("data/history.csv"))$completed)),
  uncertainty = "95% percentile intervals from 500 resamples of whole game dates. Baseline comparisons and selection use paired dates; intervals do not measure future season drift or all sources of model uncertainty.",
  limitations = c(
    "A three-season historical pilot does not establish future superiority. Selection uses only the middle season; final-season comparisons never select or tune the method.",
    "Retrospective replay of results, not archived live forecasts. Later completed results update later rolling features under the frozen rules.",
    "No historical injury, lineup, player impact, trades, or news inputs. Current information is display-only and unknown availability does not mean healthy.",
    "Team strength and form can change quickly. Season rating shrinkage and older-season downweighting reduce, but cannot remove, roster drift.",
    "Neutral venues suppress home advantage when flagged by the source; missing venue flags default to ordinary home court.",
    "Scoring-margin and rating settings are fixed, not tuned. Displayed factors are context rather than causal attributions.",
    "Calibration bins contain unequal samples; sparse bins and date-bootstrap ranges should be read cautiously.",
    "Saved production fit is refitted after evaluation using all available seasons. It refuses dates on or before its training cutoff; benchmark predictions remain separate."
  ), input_md5 = input_hash, implementation_md5 = implementation_hash,
  benchmark_script_md5 = experiment$benchmark_script_md5, code_revision = experiment$code_revision,
  package_versions = as.list(model$package_versions))
jsonlite::write_json(report, "data/benchmark.json.tmp", auto_unbox = TRUE, pretty = TRUE,
                     na = "null", digits = 10)
utils::write.csv(predictions, "data/benchmark_predictions.csv.tmp", row.names = FALSE, na = "")
stopifnot(file.rename("data/model.rds.tmp", "data/model.rds"),
          file.rename("data/benchmark.json.tmp", "data/benchmark.json"),
          file.rename("data/benchmark_predictions.csv.tmp", "data/benchmark_predictions.csv"))
print(metrics[c("model", "split", "n", "log_loss", "brier", "accuracy")], row.names = FALSE)
message("Saved locked comparison, calibration, per-game predictions, and production model.")
