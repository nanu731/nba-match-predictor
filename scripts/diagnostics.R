# Separate descriptive evidence only. Never reruns scripts/benchmark.R.
source("R/artifacts.R")
source("R/model.R")
source("R/diagnostics.R")
verify_artifacts()
frozen <- jsonlite::read_json("data/benchmark.json", simplifyVector = TRUE)
selection <- jsonlite::read_json("data/model_selection.json", simplifyVector = TRUE)
predictions <- utils::read.csv("data/benchmark_predictions.csv", stringsAsFactors = FALSE)
games <- utils::read.csv("data/history.csv", stringsAsFactors = FALSE)
stopifnot(frozen$selected_model == "logistic", selection$selected_model == "logistic")
elo_config <- selection$candidate_config$feature_policy$elo
stopifnot(elo_config$k == 20, elo_config$fixed_home_points == 65,
          elo_config$initial_rating == 1500, elo_config$season_retention == 0.5)

calibration <- calibration_diagnostics(predictions, frozen$calibration)
features <- build_features(games)
elo <- elo_reference_diagnostics(features, predictions)
manifest <- jsonlite::read_json("data/artifact_manifest.json", simplifyVector = TRUE)
report <- list(schema_version = 1L,
  generated_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  frozen_evidence = list(selected_model = frozen$selected_model, selection_unchanged = TRUE,
    frozen_experiment_sources_commit = manifest$frozen_experiment_sources_commit,
    files = manifest$files,
    diagnostics_source_md5 = unname(tools::md5sum("R/diagnostics.R")),
    diagnostics_script_md5 = unname(tools::md5sum("scripts/diagnostics.R"))),
  calibration = calibration,
  calibration_method = list(name = "95% Wilson score interval for observed home-win frequency",
    source = "https://www.itl.nist.gov/div898/handbook/prc/section2/prc241.htm",
    interpretation = "Descriptive bin-rate uncertainty, not an interval for an individual game's probability. Empty bins remain unknown; predictions and bin boundaries are unchanged."),
  elo_reference = list(status = "post_holdout_exploratory",
    label = "Fixed Elo-only reference — exploratory, added after holdout inspection",
    disclosure = "This descriptive comparison was added after the final holdout had been inspected. It was never a selection candidate, is not confirmatory validation, and cannot change the frozen logistic model or support claims of future superiority.",
    formula = "plogis(log(10) * (rating_diff * 400 + 65 * home_advantage) / 400)",
    config = elo_config, metrics = elo,
    comparison = "Differences are Elo minus frozen logistic on identical games. Negative log-loss/Brier differences favor Elo; positive accuracy differences favor Elo. Logistic validation predictions retain their original expanding-window fits; final-season coefficients remain fixed.",
    uncertainty = "95% percentile intervals from 500 paired resamples of whole game dates, seed 104. Descriptive only; conditional on these seasons and the already-inspected results."),
  prospective_policy = list(version = "prospective-v1-coverage-verified-first-issuance",
    frozen_at = "2026-11-04T22:21:35Z",
    unit = "One forecast per game_id and model_id; scores are reported separately by model_id.",
    issuance = "First eligible issuance strictly before its recorded tipoff. Inputs JSON must contain the boolean coverage_verified=true at issuance; missing, false, numeric or malformed flags are ineligible. Later issuances never replace the first eligible forecast.",
    legacy = "Earlier unverified ledger rows remain retained and excluded from the primary cohort, regardless of their eventual outcomes.",
    matching = "Require exact home/away IDs, identical recorded/result tipoff, and matching America/New_York game date. Rescheduled games or changed dates/tipoffs are excluded without replacement by a later forecast.",
    outcome = "Require completed STATUS_FINAL, season_type=2, cup_final=false, and valid untied positive scores. Unknown/nonfinal outcomes remain pending when eligibility is known; conflicting/unknown eligibility is excluded.",
    duplicates = "Ambiguous first timestamps or duplicate result records are excluded rather than choosing a favorable row.",
    metrics = "Log loss, Brier score and accuracy only for resolved forecasts, separately per model. No resolved forecasts means metrics=NULL. Log-loss probabilities clip to [1e-6,1-1e-6] for numerical stability; Brier uses the issued probability.",
    coverage = "Counts describe the supplied complete ledger: game/model pairs resolved, pending or excluded, plus all original rows, later issuances and ineligible issuances. They are not a coverage rate over every scheduled NBA game.",
    preservation = "Pure prospect_score(ledger, results) returns the original ledger unchanged and an audit disposition for every original row; it never writes, deletes or overwrites ledger records."),
  limitations = c(
    "Calibration Wilson intervals use a binomial independence approximation; repeated teams, common game dates, season drift and post-selection uncertainty are not fully captured.",
    "Sparse calibration tails can have very wide intervals. Zero-game bins do not establish calibration and remain null.",
    "Date-block resampling accounts for shared dates, not all serial dependence or changes in rosters and playing strength.",
    "The Elo reference is post-holdout exploratory evidence. No candidate, configuration, coefficient, frozen score or selected method was changed.",
    "Prospective scores must use the complete ledger and verified result records. Pending games and excluded legacy forecasts are never treated as wins, losses or successful predictions."
  ))
jsonlite::write_json(report, "data/diagnostics.json", auto_unbox = TRUE, pretty = TRUE,
                     na = "null", digits = 10)
verify_artifacts()
print(elo, row.names = FALSE)
cat("PASS: separate diagnostics saved; frozen experiment integrity remains intact\n")
