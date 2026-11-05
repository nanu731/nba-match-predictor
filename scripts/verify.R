# Public-boundary checks; nothing here installs packages or refreshes remote data.
for (file in c("tests/test_data.R", "tests/test_models.R", "tests/test_artifacts.R", "tests/test_store.R", "tests/test_sleeper.R", "tests/test_scores.R", "tests/test_rotation.R", "tests/test_records.R", "tests/test_coverage.R", "tests/test_diagnostics.R", "tests/test_evaluation.R", "tests/test_basketball_data.R", "tests/test_basketball_features.R", "tests/test_historical_availability.R", "tests/test_basketball_injury_features.R", "tests/test_basketball_models.R", "tests/test_basketball_live.R", "tests/test_rotation_allocation.R", "tests/test_prospective.R", "tests/test_app_v2.R", "tests/test_app_prospective.R", "tests/test_app.R")) {
  cat("Checking", file, "\n")
  source(file, local = new.env(parent = globalenv()))
}
report <- jsonlite::read_json("data/benchmark.json", simplifyVector = TRUE)
stopifnot(
  identical(unname(tools::md5sum("data/history.csv")), report$input_md5),
  identical(unname(tools::md5sum("R/model.R")), report$implementation_md5))
source("R/artifacts.R")
verify_artifacts()
predictions <- read.csv("data/benchmark_predictions.csv")
stopifnot(!anyDuplicated(predictions[c("game_id", "model", "split")]),
  all(is.finite(predictions$probability)), all(predictions$probability > 0 & predictions$probability < 1))
invisible(lapply(c("app.R", list.files("R", full.names = TRUE, pattern = "[.]R$")), parse))
cat("PASS: frozen artifact digests, finite probabilities, and application syntax\n")
