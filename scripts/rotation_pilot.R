.libPaths(c(".R-library", .libPaths()))
source("R/rotation.R")

# The recorded design is deliberately read before any outcome fitting.
design_path <- "data/rotation_design.json"
if (!file.exists(design_path)) stop("Record the fixed rotation design before fitting")
design <- jsonlite::read_json(design_path, simplifyVector = TRUE)
if (!identical(as.numeric(design$ridge_penalty), 100) || design$history_window != 5 ||
    length(design$game_ids) != 400L) stop("Unexpected rotation design")
history <- read.csv("data/history.csv", colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
requested <- history[match(design$game_ids, history$game_id), ]
if (anyNA(requested$game_id) || anyDuplicated(requested$game_id)) stop("Design game IDs do not match history")
requested <- requested[order(requested$game_date, requested$tipoff_utc, requested$game_id), ]
boundary <- min(requested$game_date[301:400])
nominal_train <- requested$game_id[1:300]
train_ids <- requested$game_id[requested$game_id %in% nominal_train & requested$game_date < boundary]
diagnostic_ids <- requested$game_id[301:400]
boxes <- fetch_rotation_boxes(requested, as.Date(max(requested$game_date)) + 1L,
  fetch = "--fetch" %in% commandArgs(trailingOnly = TRUE), request_limit = 400L)
players <- boxes$players
if (!nrow(players)) stop("No valid pilot boxes; successful caches retained")
valid_ids <- unique(players$game_id)
train <- players[players$game_id %in% train_ids, ]
if (length(unique(train$game_id)) < 250L) stop("Fewer than 250 reconciled pre-boundary games; pilot inadequate")
model <- fit_rotation_model(train, penalty = 100)
actual <- list(); predicted <- list(); excluded <- list()
for (id in diagnostic_ids) {
  g <- requested[requested$game_id == id, ]
  target <- players[players$game_id == id, ]
  if (!nrow(target)) {
    excluded[[length(excluded) + 1L]] <- data.frame(game_id = id, diagnostic = "both", reason = "Missing or invalid target box")
    next
  }
  oracle <- tryCatch(rotation_model_matrix(target, model$effects$player_id), error = function(e) NULL)
  coefficients <- c(model$venue, model$effects$effect)
  if (!is.null(oracle)) actual[[length(actual) + 1L]] <- data.frame(game_id = id,
    actual_margin = g$home_score - g$away_score,
    predicted_margin = as.numeric(oracle$x %*% coefficients), baseline_margin = model$baseline_home_margin)
  else excluded[[length(excluded) + 1L]] <- data.frame(game_id = id, diagnostic = "actual_minutes", reason = "Unseen positive-minute player")
  projections <- list(); reasons <- character()
  for (team in c(g$home_id, g$away_id)) {
    earlier <- players[players$team_id == team & players$game_date < g$game_date & players$season == 2025, ]
    prior_games <- unique(earlier[c("game_id", "game_date")])
    prior_games <- head(prior_games[order(prior_games$game_date, prior_games$game_id, decreasing = TRUE), ], 5L)
    earlier <- earlier[earlier$game_id %in% prior_games$game_id, ]
    roster <- earlier[!duplicated(earlier$player_id, fromLast = TRUE), c("player_id", "name", "position", "team_id")]
    r <- recent_rotation_minutes(players, team, g$game_date, roster, season = 2025, expected_games = history)
    if (!r$ready) { reasons <- c(reasons, r$reason); next }
    z <- r$rotation
    effects <- model$effects$effect[match(z$player_id, model$effects$player_id)]
    if (any(!is.finite(effects[z$minutes > 0]))) { reasons <- c(reasons, "Unseen positive-minute player in earlier rotation"); next }
    projections[[team]] <- sum(z$minutes[z$minutes > 0] / 48 * effects[z$minutes > 0])
  }
  if (length(projections) == 2L) predicted[[length(predicted) + 1L]] <- data.frame(game_id = id,
    actual_margin = g$home_score - g$away_score,
    predicted_margin = model$venue * unique(target$venue) + projections[[g$home_id]] - projections[[g$away_id]],
    baseline_margin = model$baseline_home_margin)
  else excluded[[length(excluded) + 1L]] <- data.frame(game_id = id, diagnostic = "prior_five_minutes", reason = paste(unique(reasons), collapse = "; "))
}
metric <- function(rows) {
  if (!length(rows)) return(list(games = 0L, mae = NULL, rmse = NULL, baseline_mae = NULL, baseline_rmse = NULL))
  x <- do.call(rbind, rows)
  e <- x$predicted_margin - x$actual_margin
  be <- x$baseline_margin - x$actual_margin
  list(games = nrow(x), mae = mean(abs(e)), rmse = sqrt(mean(e^2)),
    baseline_mae = mean(abs(be)), baseline_rmse = sqrt(mean(be^2)), rows = x)
}
benchmark <- list(version = 1L, exploratory = TRUE, created_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  design_recorded_at = design$recorded_before_fit_utc,
  requested_games = nrow(requested), valid_games = length(valid_ids), failed_games = nrow(requested) - length(valid_ids),
  fit_games = length(unique(train$game_id)), fit_through = model$trained_through,
  first_diagnostic_date = boundary, nominal_diagnostic_games = 100L,
  excluded_same_date_training_games = 300L - length(train_ids),
  prior_five_minutes = metric(predicted), actual_minutes_oracle = metric(actual),
  exclusions = if (length(excluded)) do.call(rbind, excluded) else list(),
  box_audit = boxes$audit,
  warning = "Exploratory game-level associations; no historical injury labels, forecast archive, untouched test, or causal replacement estimate. Actual-minute results are conditional oracle diagnostics.")
refit <- fit_rotation_model(players, penalty = 100)
refit$design_recorded_at <- design$recorded_before_fit_utc
refit$diagnostic_model_fitted_games <- model$fitted_games
seal_rotation_artifacts(refit, benchmark)

fmt <- function(x) if (is.null(x)) "unavailable" else sprintf("%.3f", x)
report <- c("# Experimental rotation calculator", "",
  "This separate calculator estimates conditional margin changes from game-level player-minute associations. It does not change the primary win or score model, use historical injuries, convert effects to Elo, or claim causal injury impact.", "",
  "## Recorded design and observed coverage", "",
  sprintf("Design recorded before fitting: %s. The fixed pilot requested the last 400 completed 2025–26 regular-season games in the existing history (%s through %s).", design$recorded_before_fit_utc, min(requested$game_date), max(requested$game_date)),
  sprintf("Retrieved/validated: %d of 400 games; %d failures. Raw responses remain ignored in data/cache. At most two public ESPN requests ran concurrently; no account, cookies, paid source or dependency was used.", length(valid_ids), 400 - length(valid_ids)),
  "Player minutes are rounded by ESPN. Final/OT status determines expected team minutes; rows must reconcile within a rounding tolerance. Raw minutes are retained, then each team-game is normalized to 240 regulation player-minutes. This does not identify exact possession exposure.", "",
  sprintf("The nominal first 300 games lose %d same-date boundary games and %d invalid boxes: 300 − %d − %d = %d diagnostic fit games through %s. The nominal final 100 begin %s. The diagnostic fit never receives games on or after that date.", benchmark$excluded_same_date_training_games, length(train_ids) - model$fitted_games, benchmark$excluded_same_date_training_games, length(train_ids) - model$fitted_games, model$fitted_games, model$trained_through, boundary),
  "One fixed ridge penalty of 100 minimizes summed game-margin squared error plus 100 times squared player coefficients; venue is unpenalized. Features are signed player minutes / team total minutes × 5, with no other scaling and no penalty search. The player universe is fitted on training only. Effects are margin points per 48 normalized minutes, not points per 100 possessions.", "",
  "## Exploratory diagnostics", "",
  "The baseline is the diagnostic training mean home margin. Comparisons use the same eligible games within each row. Lower errors are better. Missing prior history and unseen positive-minute players withhold predictions; excluded rows and per-game diagnostic predictions are recorded in data/rotation_benchmark.json.", "",
  "| Diagnostic | Games | MAE | Baseline MAE | RMSE | Baseline RMSE |",
  "| --- | ---: | ---: | ---: | ---: | ---: |",
  sprintf("| Prior-five-game predicted minutes | %d | %s | %s | %s | %s |", benchmark$prior_five_minutes$games, fmt(benchmark$prior_five_minutes$mae), fmt(benchmark$prior_five_minutes$baseline_mae), fmt(benchmark$prior_five_minutes$rmse), fmt(benchmark$prior_five_minutes$baseline_rmse)),
  sprintf("| Actual minutes: conditional oracle only | %d | %s | %s | %s | %s |", benchmark$actual_minutes_oracle$games, fmt(benchmark$actual_minutes_oracle$mae), fmt(benchmark$actual_minutes_oracle$baseline_mae), fmt(benchmark$actual_minutes_oracle$rmse), fmt(benchmark$actual_minutes_oracle$baseline_rmse)), "",
  "Prior-minute predictions use only five strictly earlier New York game dates in the same season. Each player's average includes zeros when absent; the prior observed player set is used without the target game's actual roster. Actual target participation, starters and minutes are never used in that diagnostic. Prior observed rosters can themselves be stale after transactions; this is a limitation, not a reconstructed historical availability feed.", "",
  sprintf("After diagnostics the identical fixed model was refitted on %d valid pilot games through %s, with %d fitted player IDs. That artifact is the calculator input, not the diagnostic fit.", refit$fitted_games, refit$trained_through, nrow(refit$effects)), "",
  "## Conditional replacement calculation", "",
  "The baseline is a complete 240-minute rotation from five earlier same-season team games matched to a supplied current ESPN roster. A roster mismatch, missing box, unknown player effect, player whose team differs from the impact fit, ambiguous name/team match, stale source snapshot, unknown report time outside explicit conditional mode, or incomplete replacement capacity withholds the automatic numeric result.",
  "Only uniquely normalized exact name + team matches connect a provider row to an ESPN roster ID; provenance is retained. This is a name-based mapping, not a provider-verified ID crosswalk. Out/IR rows are zero-minute conditional assumptions. Uncertain statuses require an explicit 'if all uncertain players play' scenario, with no invented participation probability. Unlisted players are also conditional availability assumptions, never confirmed healthy.",
  "Vacated minutes are allocated to teammates sharing an observed G/F/C role, weighted by their prior-five-game minutes, with iterative 48-minute caps. No unobserved zero-minute player is invented as a replacement. The output lists each inferred recipient and minutes. This is a transparent heuristic, not a confirmed coaching rotation.",
  "For complete rotations the team delta is sum((projected minutes − baseline minutes) × effect / 48). Both rotations sum to 240; unchanged pre-existing absences contribute zero and equal-effect replacements produce zero. The delta is relative to the observed baseline to reduce double counting of existing absences. It is not added to the primary team's rating or forecast.", "",
  "## Limitations and sources", "",
  "400 late-season games are a bounded feasibility pilot, with strongly correlated teammates and endogenous minutes affected by game state, foul trouble and coaching. Ridge shrinkage stabilizes a solution; it does not make player effects causal or individually reliable. Rookie, traded and absent players can be unsupported. The model is an experimental association and its sparse, selected diagnostic cohort is not evidence of general pregame accuracy or injury prediction. Existing 2025–26 outcomes were already inspected; this is exploratory development, never a new untouched final test.",
  "Source route: [ESPN public undocumented summary](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401584689). HTTP access establishes feasibility, not a documented API/SLA, complete archive or broad reuse license. Successful caches are preserved on failures. No access bypass is used.",
  "The statistical principle is informed by [Sill's original regularized adjusted-plus-minus paper](https://supermariogiacomazzo.github.io/STOR538_WEBSITE/Articles/Basketball/Basketball_Sill.pdf). That paper uses substitution stints and realized deployment; it does not validate this coarser game-level estimator or the replacement heuristic.",
  "DARKO has free public ratings and a CSV control, but its [terms](https://www.darko.app/assistant-terms) say chart reuse does not grant a separate bulk-dataset license. Whether a small current-table snapshot counts as bulk is unspecified, not an explicit ban on personal reading. No DARKO values, paid EPM values or obsolete RAPTOR values are used here.",
  "read_rotation_model() checks saved-model MD5 against the benchmark, requires matching source/design/pilot-script/history identity manifests, and checks artifact kind, units, version and training coverage before exposing player effects. These checks detect accidental changes and stale artifacts; they are not signed security guarantees. Reproduction from existing caches uses Rscript scripts/rotation_pilot.R; adding --fetch permits bounded missing-box retrieval, sequentially, with no new dependency. Existing jsonlite and httr2 packages are loaded from .R-library.",
  "Current Sleeper statuses do not have verified injury report times in the checked catalogue; retrieval/news update times are not substituted. Automatic report-timed mode withholds these rows. An explicit conditional_snapshot scenario may instead assume a cached reported absence holds, only when its source retrieval is no more than 24 hours old, with publication time still shown as unknown. This is an outcome-independent contract clarification recorded in data/rotation_design.json; all identity, history, effect and replacement checks still apply.")
writeLines(report, "ROTATION_EXPERIMENT.md")
cat("Rotation pilot:", length(valid_ids), "valid games;", model$fitted_games, "diagnostic training games;", benchmark$prior_five_minutes$games, "prior-minute diagnostics;", nrow(refit$effects), "refitted player effects\n")
