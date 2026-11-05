# Fixed retrospective V2 comparison. No downloads, installs, tuning or frozen writes.
.libPaths(c(".R-library", .libPaths()))
source("R/model.R"); source("R/score_model.R")
source("R/basketball_features.R"); source("R/basketball_injury_features.R")
source("R/basketball_model.R")
started <- proc.time()[["elapsed"]]
configuration <- basketball_v2_configuration()
source("R/artifacts.R")
invisible(verify_artifacts())
invisible(load_score_model())
if (file.exists("data/basketball_v2_benchmark.json")) {
  existing <- tryCatch(load_basketball_model(), error = function(e) e)
  if (!inherits(existing, "error")) { message("Reusing the sealed V2 evidence; assessment was not repeated."); quit(status = 0L) }
  stop("Existing V2 evidence is stale or invalid. Preserve its revision before an explicitly labelled correction: ", conditionMessage(existing))
}
identities_before <- stats::setNames(lapply(basketball_v2_identity_files, basketball_v2_hash), basketball_v2_identity_files)
audit <- jsonlite::fromJSON("data/basketball_source_audit.json")
games <- read.csv("data/history.csv", stringsAsFactors = FALSE, colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
games <- basketball_game_index(games)
games <- games[games$completed & games$season_type == 2 & !games$cup_final, ]
games <- games[order(games$game_date, games$game_id), ]
if (nrow(games) != 3690L || audit$requested_games != 3690L || nrow(audit$games) != 3690L ||
    anyDuplicated(audit$games$game_id) || !setequal(as.character(audit$games$game_id), games$game_id))
  stop("Wait for the completed source audit of all 3690 requested game IDs before fitting.")
windows <- jsonlite::fromJSON("data/benchmark.json")$split_metadata$validation_windows
development_cutoff <- as.Date(max(windows$validation_end))
team <- read.csv("data/basketball_team_boxes.csv", stringsAsFactors = FALSE,
  colClasses = c(game_id = "character", team_id = "character", opponent_id = "character"))
players <- read.csv("data/basketball_player_boxes.csv", stringsAsFactors = FALSE,
  colClasses = c(game_id = "character", team_id = "character", player_id = "character"))
if (nrow(team) != audit$team_rows || nrow(players) != audit$player_rows ||
    !identical(unname(tools::md5sum("data/history.csv")), audit$history_md5))
  stop("Normalized basketball data and completed source audit disagree; no fits run.")
archive <- read_availability_history()
# Cache only derived features, keyed by every input/implementation identity.
feature_data <- function(scope, earlier_features = NULL) {
  key <- digest::digest(list(scope$game_id, identities_before[c("R/model.R", "R/score_model.R", "R/basketball_features.R",
    "R/historical_availability.R", "R/basketball_injury_features.R", "data/history.csv", "data/basketball_team_boxes.csv",
    "data/basketball_player_boxes.csv", "data/availability_history.csv")]), algo = "sha256")
  cache <- file.path(tempdir(), paste0("basketball_v2_features_", key, ".rds"))
  # A stable temporary path also permits reuse after a process exits.
  cache <- file.path("/private/tmp", basename(cache))
  if (file.exists(cache)) return(readRDS(cache))
  cat("Building strictly prior-date features for", nrow(scope), "indexed fixtures\n")
  x <- build_basketball_features(scope, team, players,
    initial_state = if (is.null(earlier_features)) NULL else attr(earlier_features, "state"))
  checkpoint <- attr(x, "state"); date_state <- attr(x, "basketball_state")
  injury <- build_basketball_injury_features(scope, players, archive, target_game_ids = x$game_id)
  attr(injury, "team_audit") <- NULL
  for (name in setdiff(names(injury), "game_id")) x[[name]] <- injury[[name]][match(x$game_id, injury$game_id)]
  if (!is.null(earlier_features)) x <- dplyr::bind_rows(earlier_features, x)
  attr(x, "state") <- checkpoint; attr(x, "basketball_state") <- date_state
  saveRDS(x, cache)
  x
}
features <- feature_data(games[games$game_date <= development_cutoff, ])
# The original score reference owns its eligibility; enriched-box coverage cannot redefine it.
score_reference_development <- build_score_features(games[games$game_date <= development_cutoff, ])
score_reference_assessment <- NULL
frozen_win <- read.csv("data/benchmark_predictions.csv", stringsAsFactors = FALSE, colClasses = c(game_id = "character"))
win_name <- jsonlite::fromJSON("data/benchmark.json")$selected_model
frozen_win <- frozen_win[frozen_win$model == win_name, ]
frozen_score <- read.csv("data/score_predictions.csv", stringsAsFactors = FALSE, colClasses = c(game_id = "character"))
score_name <- jsonlite::fromJSON("data/score_benchmark.json")$selected_model
frozen_score <- frozen_score[frozen_score$model == score_name, ]
reconstructed_score_fit <- NULL
failures <- list(); coverage <- list(); predictions <- list()

rows_for <- function(observed, target, candidate, fold, split, train = NULL, spec = NULL, require_full_cohort = FALSE) {
  row <- data.frame(game_id = as.character(observed$game_id), game_date = as.character(observed$game_date),
    season = observed$season, split = split, fold = fold, target = target, model = candidate,
    home_score = observed$home_score, away_score = observed$away_score,
    eligible = FALSE, available = FALSE, probability = NA_real_, home_points = NA_real_, away_points = NA_real_,
    reason = "Required prior feature bundle unavailable.", stringsAsFactors = FALSE)
  fit <- NULL
  if (candidate == "frozen_reference") {
    p <- if (target == "win") frozen_win else frozen_score
    index <- match(row$game_id, p$game_id)
    if (target == "score" && split == "assessment") {
      original <- score_reference_assessment[match(row$game_id, score_reference_assessment$game_id), ]
      if (anyNA(original$game_id)) stop("Original score assessment fixture mapping is incomplete.")
      valid <- original$score_eligible
      pair <- predict_score_candidate(reconstructed_score_fit, original[valid, ])
      row$eligible <- valid; row$available <- valid
      row$home_points[valid] <- pair[, 1]; row$away_points[valid] <- pair[, 2]
      row$reason[valid] <- "Reconstructed original selected score specification fitted only through 2025-04-13; not archived issuance."
    } else {
      row$eligible <- !is.na(index)
      if (target == "win") {
        row$probability <- p$probability[index]; row$available <- row$eligible & is.finite(row$probability)
      } else {
        row$home_points <- p$home_points[index]; row$away_points <- p$away_points[index]
        row$available <- row$eligible & !is.na(p$available[index]) & p$available[index]
      }
      row$reason[row$available] <- "Original archived out-of-sample frozen-reference prediction."
      row$reason[!row$eligible] <- "No eligible archived frozen-reference prediction."
    }
  } else {
    if (is.null(spec)) spec <- basketball_v2_spec(candidate)
    valid <- basketball_v2_eligible(observed, spec, target); row$eligible <- valid
    training <- train[basketball_v2_eligible(train, spec, target), ]
    result <- tryCatch({
      if (require_full_cohort && (nrow(training) != nrow(train) || !all(valid)))
        stop("Diagnostic inputs unavailable on the original full-spec cohort; no rows were substituted or silently dropped.")
      if (spec$injury && nrow(training) < 200L) stop("Injury tier below fixed 200 eligible training games per window.")
      fit <- fit_basketball_v2(training, target, candidate, spec)
      if (any(as.Date(observed$game_date) <= as.Date(fit$cutoff_date))) stop("Training cutoff overlaps prediction date.")
      pred <- if (any(valid)) basketball_v2_predict_fit(fit, observed[valid, ]) else NULL
      list(fit = fit, prediction = pred)
    }, error = function(e) e)
    if (inherits(result, "error")) {
      row$reason[valid] <- paste("Candidate failed:", conditionMessage(result))
      failures[[length(failures) + 1L]] <<- list(target = target, model = candidate, fold = fold, split = split,
        reason = conditionMessage(result))
    } else {
      fit <- result$fit
      if (any(valid)) {
        if (target == "win") row$probability[valid] <- result$prediction else {
          row$home_points[valid] <- result$prediction[, 1]; row$away_points[valid] <- result$prediction[, 2]
        }
        row$available[valid] <- TRUE; row$reason[valid] <- "Issued from complete strictly earlier eligible feature bundle."
      }
    }
    coverage[[length(coverage) + 1L]] <<- list(target = target, model = candidate, fold = fold, split = split,
      training_eligible = nrow(training), observed = nrow(row), eligible = sum(row$eligible),
      issued = sum(row$available), withheld = sum(!row$available), reasons = as.list(table(row$reason[!row$available])))
  }
  list(rows = row, fit = fit)
}

for (fold in seq_len(nrow(windows))) {
  w <- windows[fold, ]; train <- features[features$game_date < as.Date(w$validation_start), ]
  observed <- features[features$game_date >= as.Date(w$validation_start) & features$game_date <= as.Date(w$validation_end), ]
  for (target in c("win", "score")) for (candidate in basketball_v2_candidates) {
    result <- rows_for(observed, target, candidate, fold, "development", train)
    predictions[[length(predictions) + 1L]] <- result$rows
    cat("Development", fold, target, candidate, "issued", sum(result$rows$available), "of", nrow(observed), "\n")
  }
}
core_rows <- do.call(rbind, predictions)
selection <- lapply(c("win", "score"), function(target) basketball_v2_select(core_rows[core_rows$target == target, ], target))
names(selection) <- c("win", "score")
selected <- lapply(selection, `[[`, "selected")
cat("DEVELOPMENT SELECTION LOCKED:", selected$win, "/", selected$score, "\n")

# This same-family comparison cannot change core selection.
injury <- list(); injury_specs <- list()
for (target in c("win", "score")) {
  chosen <- selected[[target]]
  spec <- basketball_v2_spec(if (chosen == "frozen_reference") "ridge_legacy" else chosen)
  if (chosen == "frozen_reference" && target == "score") spec$family <- "ols"
  enhanced <- spec; enhanced$injury <- TRUE
  enhanced$features$margin <- c(enhanced$features$margin, basketball_injury_margin_names)
  enhanced$features$total <- c(enhanced$features$total, basketball_injury_total_names)
  injury_specs[[target]] <- enhanced
  paired_rows <- list()
  for (fold in seq_len(nrow(windows))) {
    w <- windows[fold, ]; past <- features[features$game_date < as.Date(w$validation_start), ]
    observed <- features[features$game_date >= as.Date(w$validation_start) & features$game_date <= as.Date(w$validation_end), ]
    train <- past[basketball_v2_eligible(past, enhanced, target), ]
    valid <- basketball_v2_eligible(observed, enhanced, target)
    # Controls and add-ons share EXACT training/validation rows, including missingness.
    for (tier in c("injury_control", "injury_addon")) {
      active <- if (tier == "injury_control") spec else enhanced
      active$injury <- TRUE
      if (tier == "injury_control") {
        active$features <- spec$features
      }
      result <- rows_for(observed, target, tier, fold, "development", train, active)
      result$rows$eligible <- valid
      result$rows$available <- result$rows$available & valid
      result$rows$reason[!valid] <- observed$injury_reason[!valid]
      paired_rows[[length(paired_rows) + 1L]] <- result$rows
    }
  }
  ip <- do.call(rbind, paired_rows); predictions[[length(predictions) + 1L]] <- ip
  control <- ip[ip$model == "injury_control" & ip$eligible, ]; addon <- ip[ip$model == "injury_addon" & ip$eligible, ]
  addon <- addon[match(control$game_id, addon$game_id), ]
  complete <- nrow(control) >= 300L && !anyNA(addon$available) && all(control$available & addon$available)
  paired <- if (complete) basketball_v2_paired(basketball_v2_loss(addon, target) - basketball_v2_loss(control, target), control$game_date) else NULL
  per_window <- if (complete) vapply(seq_len(nrow(windows)), function(fold) {
    keep <- control$fold == fold
    if (!any(keep)) return(Inf)
    mean((basketball_v2_loss(addon, target) - basketball_v2_loss(control, target))[keep])
  }, numeric(1)) else NULL
  promoted <- complete && is.finite(paired$upper) && paired$upper < 0 &&
    paired$mean <= -if (target == "win") .002 else .10
  promoted <- promoted && all(per_window <= if (target == "win") .01 else .5)
  injury[[target]] <- list(promoted = promoted, core = chosen, family = spec$family, bundle = spec$bundle,
    matched_n = nrow(control), same_training_cohort = TRUE, complete = complete, paired = paired,
    per_window_difference = per_window, control_metrics = basketball_v2_metrics(control, target),
    addon_metrics = basketball_v2_metrics(addon, target),
    reason = if (promoted) "Passed fixed paired 95% upper-bound, practical-gain and window gates." else
      "No injury promotion: insufficient matched coverage, failed fit, or fixed evidence gate not met.")
}

# Six diagnostic block removals of the selected core; never eligible for selection.
ablation_groups <- list(
  efficiency_pace = c("ortg", "drtg", "adjusted_ortg", "adjusted_drtg", "pace48"),
  four_factors = c("efg", "tov_rate", "oreb_rate", "fta_rate", "allow_efg", "force_tov_rate", "allow_oreb_rate", "allow_fta_rate", "three_rate", "allow_three_accuracy"),
  schedule_venue_proxy = c("rest_diff", "b2b_diff", "rest_days", "games_4d", "road_games_7d", "venue_changed", "venue_transitions_7d"),
  priors_opponent_adjustment = c(basketball_rate_names, "adjusted_ortg", "adjusted_drtg", basketball_style_names),
  player_history = basketball_player_names, style = basketball_style_names)
ablations <- list()
for (target in c("win", "score")) for (block in names(ablation_groups)) {
  key <- paste(target, block, sep = ":"); chosen <- selected[[target]]
  if (chosen == "frozen_reference") {
    ablations[[key]] <- list(target = target, block = block, feasible = FALSE,
      reason = "No selected enriched core specification; frozen reference retained. No diagnostic reselection.")
    next
  }
  full_spec <- basketball_v2_spec(chosen)
  all_names <- unique(unlist(full_spec$features, use.names = FALSE))
  stripped <- sub("_(diff|mean)$", "", all_names)
  affected <- all_names[all_names %in% ablation_groups[[block]] | stripped %in% ablation_groups[[block]]]
  raw_diagnostic <- block == "priors_opponent_adjustment"
  remove <- if (raw_diagnostic) character() else affected
  if (!length(affected)) {
    ablations[[key]] <- list(target = target, block = block, feasible = FALSE, removed = character(), reason = "Block absent from selected specification.")
    next
  }
  spec <- basketball_v2_spec(chosen, remove = remove)
  diagnostic <- list()
  for (fold in seq_len(nrow(windows))) {
    w <- windows[fold, ]; train <- features[features$game_date < as.Date(w$validation_start), ]
    observed <- features[features$game_date >= as.Date(w$validation_start) & features$game_date <= as.Date(w$validation_end), ]
    # Preserve full-spec rows to measure the block rather than a change of cohort.
    train <- train[basketball_v2_eligible(train, full_spec, target), ]
    observed <- observed[basketball_v2_eligible(observed, full_spec, target), ]
    if (raw_diagnostic) {
      train <- basketball_v2_raw_profiles(train); observed <- basketball_v2_raw_profiles(observed)
    }
    result <- rows_for(observed, target, paste0("ablation_", block), fold, "diagnostic", train, spec, require_full_cohort = TRUE)
    diagnostic[[fold]] <- result$rows
  }
  p <- do.call(rbind, diagnostic)
  predictions[[length(predictions) + 1L]] <- p
  reference <- core_rows[core_rows$target == target & core_rows$model == chosen, ]
  reference <- reference[match(p$game_id, reference$game_id), ]
  good <- p$available & reference$available
  ablations[[key]] <- list(target = target, block = block, feasible = all(good), removed = remove,
    operation = if (raw_diagnostic) "Substitute previous-ten raw rates for shrunk/adjusted rates; recompute all three raw style products; retain same feature names, other inputs and full-spec cohort." else "Remove declared input columns; retain original full-spec cohort.",
    replaced_inputs = if (raw_diagnostic) affected else character(),
    n = sum(good), observed_full_spec = nrow(p),
    reason = if (all(good)) "Complete original full-spec cohort retained." else "Diagnostic infeasible on complete original cohort; explicit failures/unknown inputs retained.",
    withheld_reasons = as.list(table(p$reason[!p$available])),
    metrics = basketball_v2_metrics(p, target),
    per_window = lapply(seq_len(nrow(windows)), function(fold) c(list(fold = fold),
      basketball_v2_metrics(p[p$fold == fold, ], target))),
    paired_difference = if (all(good) && any(good)) basketball_v2_paired(basketball_v2_loss(p[good, ], target) -
      basketball_v2_loss(reference[good, ], target), p$game_date[good]) else NULL,
    interpretation = "Diagnostic only. Not used to select models or feature blocks; no causal interpretation.")
}

# Selection and injury promotion are now finished. Assess the already-examined third season once.
all_features <- feature_data(games, earlier_features = features)
assessment <- all_features[all_features$season == 2025L, ]
score_reference_assessment <- build_score_features(games)
score_train <- score_reference_development[score_reference_development$score_eligible, ]
if (!nrow(score_train) || any(score_train$game_date > development_cutoff))
  stop("Original score reconstruction requires nonempty development-only original eligible features.")
reconstructed_score_fit <- fit_score_candidate(score_name, score_train)
assessment_rows <- list()
for (target in c("win", "score")) {
  for (candidate in unique(c("frozen_reference", selected[[target]]))) {
    result <- rows_for(assessment, target, candidate, 4L, "assessment", features)
    assessment_rows[[length(assessment_rows) + 1L]] <- result$rows
  }
  if (isTRUE(injury[[target]]$promoted)) {
    spec <- injury_specs[[target]]
    result <- rows_for(assessment, target, "injury_addon", 4L, "assessment", features, spec)
    assessment_rows[[length(assessment_rows) + 1L]] <- result$rows
  }
}
predictions[[length(predictions) + 1L]] <- do.call(rbind, assessment_rows)
predictions <- do.call(rbind, predictions)

summaries <- list()
for (split in c("development", "assessment")) for (target in c("win", "score")) {
  part <- predictions[predictions$split == split & predictions$target == target, ]
  frozen <- part[part$model == "frozen_reference", ]
  for (candidate in unique(part$model)) {
    p <- part[part$model == candidate, ]; p <- p[match(frozen$game_id, p$game_id), ]
    own <- p[!is.na(p$available) & p$available, ]
    common <- !is.na(p$available) & p$available & frozen$available
    fallback <- frozen
    if (candidate == "injury_addon") {
      core <- part[part$model == selected[[target]], ]
      core <- core[match(frozen$game_id, core$game_id), ]
      core_ok <- !is.na(core$available) & core$available
      fallback[core_ok, c("probability", "home_points", "away_points", "available")] <- core[core_ok,
        c("probability", "home_points", "away_points", "available")]
    }
    fallback$probability[common] <- p$probability[common]
    fallback$home_points[common] <- p$home_points[common]; fallback$away_points[common] <- p$away_points[common]
    # Enhanced outputs may cover reference-withheld rows; retained explicitly.
    only_new <- !is.na(p$available) & p$available & !frozen$available
    fallback[only_new, c("probability", "home_points", "away_points", "available")] <- p[only_new,
      c("probability", "home_points", "away_points", "available")]
    key <- paste(split, target, candidate, sep = ":")
    summaries[[key]] <- list(split = split, target = target, model = candidate,
      observed = nrow(frozen), eligible = sum(p$eligible, na.rm = TRUE), issued = nrow(own), withheld = nrow(frozen) - nrow(own),
      own = basketball_v2_metrics(own, target), common_reference_n = sum(common),
      paired_common_reference = if (any(common)) basketball_v2_paired(basketball_v2_loss(p[common, ], target) -
        basketball_v2_loss(frozen[common, ], target), frozen$game_date[common]) else NULL,
      common_candidate = basketball_v2_metrics(p[common, ], target), common_frozen = basketball_v2_metrics(frozen[common, ], target),
      fallback_issued = sum(fallback$available), fallback_withheld = sum(!fallback$available),
      all_observed_fallback_pipeline = basketball_v2_metrics(fallback, target),
      per_window = lapply(sort(unique(p$fold[!is.na(p$fold)])), function(fold)
        c(list(fold = fold), basketball_v2_metrics(p[!is.na(p$fold) & p$fold == fold, ], target))))
  }
}

fits <- list(); injury_fits <- list(); refit_failures <- list()
for (target in c("win", "score")) {
  chosen <- selected[[target]]
  if (chosen != "frozen_reference") {
    spec <- basketball_v2_spec(chosen)
    train <- all_features[basketball_v2_eligible(all_features, spec, target), ]
    result <- tryCatch(fit_basketball_v2(train, target, chosen, spec), error = function(e) e)
    if (inherits(result, "error")) refit_failures[[target]] <- conditionMessage(result) else fits[[target]] <- result
  }
  if (isTRUE(injury[[target]]$promoted)) {
    spec <- injury_specs[[target]]; train <- all_features[basketball_v2_eligible(all_features, spec, target), ]
    result <- tryCatch(fit_basketball_v2(train, target, "injury_addon", spec), error = function(e) e)
    if (inherits(result, "error")) refit_failures[[paste0(target, "_injury")]] <- conditionMessage(result) else injury_fits[[target]] <- result
  }
}
identities <- stats::setNames(lapply(basketball_v2_identity_files, basketball_v2_hash), basketball_v2_identity_files)
if (!identical(identities, identities_before)) stop("Source/config/data/frozen files changed during the run; no artifacts written.")
model <- list(schema_version = 1L, version = configuration$version,
  status = "Fixed retrospective research challenger; future accuracy unconfirmed", selected = selected,
  fits = fits, injury_fits = injury_fits, injury = injury, refit_failures = refit_failures,
  feature_state = attr(all_features, "state"),
  required_bundle = lapply(fits, function(x) x$spec$bundle), cutoff_date = "2026-04-12",
  development_cutoff = as.character(development_cutoff), selection_uses_2025_26 = FALSE,
  configuration = configuration, identities = identities)
if (is.null(model$feature_state) || !identical(model$feature_state$kind, "basketball_checkpoint_v1") ||
    nrow(model$feature_state$index) != 3690L ||
    as.character(model$feature_state$cutoff_date) != model$cutoff_date) stop("Final same-source historical checkpoint is incomplete; no artifacts written.")
utils::write.csv(predictions, "data/basketball_v2_predictions.csv", row.names = FALSE, na = "")
jsonlite::write_json(list(version = configuration$version, never_used_for_reselection = TRUE,
  block_definitions = ablation_groups, results = ablations), "data/basketball_v2_ablation.json",
  auto_unbox = TRUE, pretty = TRUE, na = "null", digits = 12)
model$evidence <- list(
  predictions = list(path = "data/basketball_v2_predictions.csv", sha256 = basketball_v2_hash("data/basketball_v2_predictions.csv")),
  ablation = list(path = "data/basketball_v2_ablation.json", sha256 = basketball_v2_hash("data/basketball_v2_ablation.json")))
saveRDS(model, "data/basketball_v2_model.rds", compress = "xz")
report <- list(schema_version = 1L, version = configuration$version,
  generated_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), status = model$status,
  selected = selected, selection = selection, injury = injury, configuration = configuration,
  selection_uses_2025_26 = FALSE, development_cutoff = model$development_cutoff,
  cutoff_date = model$cutoff_date, validation_windows = windows, summaries = summaries, coverage = coverage,
  feature_state = list(kind = model$feature_state$kind, cutoff_date = as.character(model$feature_state$cutoff_date),
    indexed_games = nrow(model$feature_state$index), sha256 = digest::digest(model$feature_state, algo = "sha256")),
  failures = failures, refit_failures = refit_failures,
  sources = list(requested = 3690L, audit = "data/basketball_source_audit.json",
    team_games = length(unique(team$game_id)), player_games = length(unique(players$game_id)),
    per_season = lapply(sort(unique(games$season)), function(s) list(season = s, indexed = sum(games$season == s),
      team_games = length(intersect(games$game_id[games$season == s], team$game_id)),
      player_games = length(intersect(games$game_id[games$season == s], players$game_id))))),
  baseline_provenance = list(win = "Selected frozen model archived original out-of-sample validation and 2025-26 predictions.",
    score_development = "Selected frozen OLS archived original validation predictions; unavailable original rows remain withheld.",
    score_assessment = "One separately labelled reconstruction of original selected OLS specification, fitted only through 2025-04-13; never the deployed all-history fit, never archived issuance.",
    score_assessment_training_n = nrow(score_train), score_assessment_training_cutoff = as.character(max(score_train$game_date))),
  identities = identities, artifact = list(path = "data/basketball_v2_model.rds", sha256 = basketball_v2_hash("data/basketball_v2_model.rds")),
  predictions = model$evidence$predictions, ablation = model$evidence$ablation,
  elapsed_seconds = proc.time()[["elapsed"]] - started,
  runtime = list(R = as.character(getRversion()), packages = as.list(vapply(c("digest", "jsonlite", "ranger", "xgboost"),
    function(x) as.character(utils::packageVersion(x)), character(1)))))
jsonlite::write_json(report, "data/basketball_v2_benchmark.json", auto_unbox = TRUE, pretty = TRUE, na = "null", digits = 12)
lines <- c("# Basketball V2 results", "", paste0("Selected win reference/specification: **", selected$win,
  "**. Selected expected-score reference/specification: **", selected$score, "**."), "",
  "This is a fixed retrospective comparison of three previously examined seasons. It is not a fresh holdout or evidence of future forecast accuracy. Expected final points include overtime; they are conditional averages, not exact scores, ranges or a score-derived probability.", "",
  "The fixed design was recorded before fitting. Separate win/score selection uses the common eligible fixtures across all seven core candidates in the original three expanding 2024–25 windows. Training-only transforms and season weights are applied, signed features are mirrored, and totals remain symmetric. Whole calendar weeks are resampled 500 times. The first candidate within one paired standard error of the best must also pass the fixed practical-gain and per-window gates to replace the frozen reference. Failed or incomplete candidates cannot win. The 2025–26 season enters once after all core and injury choices are locked.", "",
  paste0("Common development games: win ", selection$win$common_n, "; score ", selection$score$common_n, ". Win status: ",
    selection$win$status, ". Score status: ", selection$score$status, "."), "",
  "| Split | Target | Specification | Issued / observed | Own primary error | Matched reference difference | Fallback pipeline primary error |",
  "| --- | --- | --- | ---: | ---: | ---: | ---: |")
for (x in summaries) {
  metric <- if (x$target == "win") "log_loss" else "team_mae"
  fmt <- function(y) if (is.null(y) || !is.finite(y)) "unavailable" else sprintf("%.5f", y)
  lines <- c(lines, paste0("| ", x$split, " | ", x$target, " | ", x$model, " | ", x$issued, " / ", x$observed,
    " | ", fmt(x$own[[metric]]), " | ", fmt(x$paired_common_reference$mean), " | ",
    fmt(x$all_observed_fallback_pipeline[[metric]]), " |"))
}
lines <- c(lines, "", "Win primary error is log loss; score primary error is mean per-team absolute point error. Own coverage differs, so own errors must not rank feature bundles. Selection and paired differences use matched games. The JSON and per-game CSV retain every observed candidate row, eligibility, withheld reason, per-window results, calibration-bin counts/Wilson intervals/intercept/slope, secondary score errors and fallback coverage.", "",
  "The frozen win reference uses archived original out-of-sample predictions. The frozen score reference has archived 2024–25 validation only (1,152 eligible of 1,230 observed). Its 2025–26 assessment is explicitly a reconstruction of the original selected fixed OLS specification fitted only through 2025-04-13, not archived issuance and not the deployed all-history fit. Original model code and artifacts remain unchanged.", "",
  paste0("Source coverage: ", report$sources$team_games, " team-box games and ", report$sources$player_games,
    " player-box games out of 3,690 indexed fixtures. Missing indexed boxes are not skipped in required windows. Every requested ID has an audited attempt; missing source coverage remains visible. Historical replay means strictly earlier game dates, not verified midnight completion or source-arrival timestamps."), "",
  paste0("Injury win promotion: ", injury$win$promoted, " (matched development n=", injury$win$matched_n,
    "). Score promotion: ", injury$score$promoted, " (n=", injury$score$matched_n, ")."), "",
  "The optional injury comparison uses one same-family core control and one additive specification on exactly identical eligible training/assessment cohorts, with no tuning. It requires 300 matched development games and 200 training games per window, a paired 95% loss-difference upper bound below zero, a fixed practical gain and bounded window regressions. Missing/unsubmitted/stale/ambiguous reports are unavailable, never healthy. Lagged exposure and replacement proxies are conditional scenarios, not causal impact, confirmed lineups or assigned participation probabilities. Live injury forecasts additionally require a matching fresh observed report in the final 120 minutes before tipoff; otherwise the application explicitly falls back to core/frozen.", "",
  "Six fixed block diagnostics are recorded per target in data/basketball_v2_ablation.json. Absent blocks or absence of an enriched selected specification are explicitly infeasible. These diagnostics never select or tune the model. The priors/opponent-adjustment diagnostic keeps the same specification and original full-spec training/validation cohorts while substituting raw previous-ten rates for shrunk/adjusted rates and recomputing the three raw style products. Other blocks remain unchanged. It diagnoses joint shrinkage/opponent processing, not causal effects; any undefined raw input makes the diagnostic infeasible rather than silently changing its cohort.", "",
  "Selected fits are refitted on all eligible examined history through 2026-04-12. The serialized artifact includes the same-source historical feature checkpoint for efficient prospective updates, with no dependency on a local raw/derived cache. The loader verifies exact required source/config/input/frozen identities, the serialized model and saved prediction/ablation evidence. Inference refuses dates on or before that cutoff, unknown inputs, unsupported games and invalid points. Frozen-reference targets return an explicit fallback requirement; the application owns schedule freshness and pre-tipoff checks. Linear explanations reconstruct actual log-odds/point sums; tree displays report feature context without invented attribution. Probability and expected-score favorites can disagree.", "",
  "Prospective evidence remains uncollected. The design calls for the first 1,000 consecutive observed eligible-scope fixtures after actual lock, counting withheld forecasts and preserving first issuance per event/version/horizon without optional stopping. Reviewer grades evaluate the artifact, not future accuracy.", "",
  paste0("Runtime: ", round(report$elapsed_seconds, 1), " seconds. Fitting/development failure records: ", length(failures),
    "; final refit failure records: ", length(refit_failures), ". Full reasons are retained in the benchmark JSON."))
writeLines(lines, "BASKETBALL_V2_RESULTS.md")
invisible(load_basketball_model())
cat("Saved separate sealed V2 artifacts.\n")
