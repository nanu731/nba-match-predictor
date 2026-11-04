# App contract (separate from the frozen experiment; no recalibration/reselection):
# data/diagnostics.json: schema_version, generated_at, frozen_evidence,
# calibration [model,split,bin,lower,upper,n,home_wins,mean_probability,
# observed_home_win,wilson_lower,wilson_upper], elo_reference {status,disclosure,
# formula,metrics [split,n,log_loss,brier,accuracy, paired differences vs frozen
# logistic and 95% date-bootstrap intervals]}, prospective_policy, limitations.
# prospect_score(ledger, results) is pure and returns counts, metrics (NULL with
# zero resolved; otherwise per-model rows model_id,n,log_loss,brier,accuracy),
# forecasts (one row/game/model, status resolved/pending/excluded, reason),
# rows (all original issuances plus audit disposition/reason), and ledger
# (the original table unchanged). No database writes and no model refitting.
# Primary prospective cohort v1 additionally requires inputs JSON containing
# coverage_verified=true at issuance; absent/malformed/false flags are ineligible.

wilson_interval <- function(successes, n) {
  if (length(successes) != length(n) || anyNA(successes) || anyNA(n) ||
      any(!is.finite(successes)) || any(!is.finite(n)) ||
      any(n < 0 | successes < 0 | successes > n | n != floor(n) | successes != floor(successes)))
    stop("Wilson intervals require integer counts with 0 <= successes <= n.")
  # NIST score interval: https://www.itl.nist.gov/div898/handbook/prc/section2/prc241.htm
  lower <- upper <- rep(NA_real_, length(n))
  valid <- n > 0
  z <- stats::qnorm(0.975)
  p <- successes[valid] / n[valid]
  denominator <- 1 + z^2 / n[valid]
  center <- (p + z^2 / (2 * n[valid])) / denominator
  half <- z * sqrt(p * (1 - p) / n[valid] + z^2 / (4 * n[valid]^2)) / denominator
  lower[valid] <- pmax(0, center - half)
  upper[valid] <- pmin(1, center + half)
  data.frame(lower = lower, upper = upper)
}

diagnostic_scores <- function(y, probability) {
  # Same numerical clipping as the frozen experiment, including ledger 0/1s.
  p <- pmin(1 - 1e-6, pmax(1e-6, probability))
  c(log_loss = mean(-y * log(p) - (1 - y) * log1p(-p)),
    brier = mean((probability - y)^2), accuracy = mean((probability >= 0.5) == y))
}

diagnostic_utc <- function(value) {
  value <- as.character(value)
  parsed <- suppressWarnings(as.POSIXct(value, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
  canonical <- format(parsed, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  parsed[is.na(value) | is.na(canonical) | canonical != value] <- NA
  parsed
}

calibration_diagnostics <- function(predictions, calibration) {
  if (!all(c("model", "split", "probability", "home_win") %in% names(predictions)) ||
      !all(c("model", "split", "bin", "n", "mean_probability", "observed_home_win") %in% names(calibration)))
    stop("Calibration diagnostics require frozen predictions and bin counts.")
  if (anyNA(predictions[c("probability", "home_win")]) ||
      any(!is.finite(predictions$probability)) || any(predictions$probability < 0 | predictions$probability > 1) ||
      any(!predictions$home_win %in% 0:1) || anyDuplicated(calibration[c("model", "split", "bin")]))
    stop("Invalid prediction values or duplicate calibration bins.")
  bin <- pmin(10L, floor(predictions$probability * 10) + 1L)
  calibration$home_wins <- vapply(seq_len(nrow(calibration)), function(i) {
    match <- predictions$model == calibration$model[i] & predictions$split == calibration$split[i] &
      bin == calibration$bin[i]
    n <- sum(match)
    if (n != calibration$n[i]) stop("Frozen calibration count does not match predictions.")
    if (n && (abs(mean(predictions$probability[match]) - calibration$mean_probability[i]) > 1e-8 ||
              abs(mean(predictions$home_win[match]) - calibration$observed_home_win[i]) > 1e-8))
      stop("Frozen calibration means do not match predictions.")
    as.integer(sum(predictions$home_win[match]))
  }, integer(1))
  interval <- wilson_interval(calibration$home_wins, calibration$n)
  calibration$wilson_lower <- interval$lower
  calibration$wilson_upper <- interval$upper
  calibration
}

elo_reference_diagnostics <- function(features, predictions) {
  required <- c("game_id", "game_date", "rating_diff", "home_advantage", "home_win")
  if (!all(required %in% names(features)) ||
      !all(c("game_id", "game_date", "model", "split", "home_win", "probability") %in% names(predictions)) ||
      anyDuplicated(features$game_id)) stop("Elo diagnostics require unique pregame features and frozen prediction rows.")
  reference <- predictions[predictions$model == "logistic", , drop = FALSE]
  if (!nrow(reference) || anyDuplicated(reference$game_id) ||
      !setequal(unique(reference$split), c("validation", "holdout")))
    stop("Expected frozen logistic validation and holdout predictions.")
  # This exact Elo rule was already used for lagged ratings in the locked model.
  probability <- stats::plogis(log(10) * (features$rating_diff * 400 + 65 * features$home_advantage) / 400)
  matched <- match(reference$game_id, features$game_id)
  if (anyNA(matched) || anyNA(reference[c("home_win", "probability")]) ||
      any(reference$home_win != features$home_win[matched]) ||
      any(as.character(reference$game_date) != as.character(features$game_date[matched])) ||
      any(!is.finite(probability[matched])) || any(!is.finite(reference$probability)) ||
      any(reference$probability < 0 | reference$probability > 1)) stop("Elo/reference games or outcomes do not align.")
  reference$elo_probability <- probability[matched]
  do.call(rbind, lapply(c("validation", "holdout"), function(split) {
    part <- reference[reference$split == split, , drop = FALSE]
    scores <- diagnostic_scores(part$home_win, part$elo_probability)
    logistic <- diagnostic_scores(part$home_win, part$probability)
    days <- split(seq_len(nrow(part)), part$game_date)
    if (length(days) < 2L) stop("Paired date uncertainty requires at least two dates per split.")
    # Keep random draws local so displaying a diagnostic cannot change other RNG users.
    had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
    if (had_seed) previous_seed <- get(".Random.seed", envir = .GlobalEnv)
    on.exit(if (had_seed) assign(".Random.seed", previous_seed, envir = .GlobalEnv) else
      rm(list = ".Random.seed", envir = .GlobalEnv), add = TRUE)
    set.seed(104L)
    difference <- replicate(500L, {
      i <- unlist(days[sample.int(length(days), length(days), replace = TRUE)], use.names = FALSE)
      diagnostic_scores(part$home_win[i], part$elo_probability[i]) -
        diagnostic_scores(part$home_win[i], part$probability[i])
    })
    interval <- t(apply(difference, 1, stats::quantile, probs = c(0.025, 0.975)))
    data.frame(split = split, n = nrow(part),
      log_loss = unname(scores["log_loss"]), brier = unname(scores["brier"]), accuracy = unname(scores["accuracy"]),
      log_loss_difference_vs_frozen_logistic = unname(scores["log_loss"] - logistic["log_loss"]),
      log_loss_difference_lower = interval["log_loss", 1], log_loss_difference_upper = interval["log_loss", 2],
      brier_difference_vs_frozen_logistic = unname(scores["brier"] - logistic["brier"]),
      brier_difference_lower = interval["brier", 1], brier_difference_upper = interval["brier", 2],
      accuracy_difference_vs_frozen_logistic = unname(scores["accuracy"] - logistic["accuracy"]),
      accuracy_difference_lower = interval["accuracy", 1], accuracy_difference_upper = interval["accuracy", 2],
      row.names = NULL)
  }))
}

prospect_score <- function(ledger, results) {
  if (!is.data.frame(ledger) || !is.data.frame(results)) stop("Ledger and results must be tables.")
  required <- c("game_id", "model_id", "issued_at", "tipoff_utc", "home_id", "away_id", "probability")
  if (nrow(ledger) && !all(required %in% names(ledger))) stop("Ledger is missing required identity, timing, or probability columns.")
  result_required <- c("game_id", "game_date", "tipoff_utc", "home_id", "away_id",
                       "completed", "status", "season_type", "cup_final", "home_score", "away_score")
  if (nrow(results) && !all(result_required %in% names(results)))
    stop("Results must include date, tipoff, teams, final status, regular-season/Cup flags, and scores.")
  rows <- ledger
  rows$ledger_row <- seq_len(nrow(ledger))
  rows$disposition <- rep("ineligible", nrow(ledger))
  rows$reason <- rep("invalid_issuance", nrow(ledger))
  forecasts <- data.frame(game_id = character(), model_id = character(), ledger_row = integer(),
    issued_at = character(), tipoff_utc = character(), home_id = character(), away_id = character(),
    probability = numeric(), status = character(), reason = character(), home_win = integer())
  if (nrow(ledger)) {
    issued <- diagnostic_utc(ledger$issued_at)
    tipoff <- diagnostic_utc(ledger$tipoff_utc)
    probability <- suppressWarnings(as.numeric(as.character(ledger$probability)))
    identity <- vapply(ledger[c("game_id", "model_id", "home_id", "away_id")],
      function(value) !is.na(value) & nzchar(trimws(as.character(value))), logical(nrow(ledger)))
    if (nrow(ledger) == 1L) identity <- matrix(identity, nrow = 1L)
    eligible <- rowSums(identity) == 4 & ledger$home_id != ledger$away_id &
      !is.na(issued) & !is.na(tipoff) & issued < tipoff &
      is.finite(probability) & probability >= 0 & probability <= 1
    eligible[is.na(eligible)] <- FALSE
    coverage_verified <- if ("inputs" %in% names(ledger)) vapply(as.character(ledger$inputs), function(input) {
      flag <- tryCatch(jsonlite::fromJSON(input, simplifyVector = FALSE), error = function(e) NULL)
      is.list(flag) && !anyDuplicated(names(flag)) && isTRUE(flag$coverage_verified)
    }, logical(1)) else rep(FALSE, nrow(ledger))
    eligible <- eligible & coverage_verified
    rows$reason[!coverage_verified] <- "coverage_unverified"
    rows$reason[!is.na(issued) & !is.na(tipoff) & issued >= tipoff] <- "at_or_after_recorded_tipoff"
    # Length-prefix IDs so separators inside a model ID cannot merge groups.
    keys <- paste0(nchar(as.character(ledger$game_id)), ":", ledger$game_id,
                   nchar(as.character(ledger$model_id)), ":", ledger$model_id)
    groups <- split(seq_len(nrow(ledger)), factor(keys, levels = unique(keys)))
    forecast_rows <- lapply(groups, function(group) {
      valid <- group[eligible[group]]
      chosen <- if (length(valid)) valid[order(issued[valid], valid)][1] else NA_integer_
      first <- if (!is.na(chosen)) chosen else group[1]
      forecast <- data.frame(game_id = as.character(ledger$game_id[first]),
        model_id = as.character(ledger$model_id[first]), ledger_row = chosen,
        issued_at = as.character(ledger$issued_at[first]), tipoff_utc = as.character(ledger$tipoff_utc[first]),
        home_id = as.character(ledger$home_id[first]), away_id = as.character(ledger$away_id[first]),
        probability = probability[first], status = "excluded",
        reason = if (any(coverage_verified[group])) "no_eligible_issuance" else "no_coverage_verified_issuance",
        home_win = NA_integer_)
      if (is.na(chosen)) return(forecast)
      later <- setdiff(valid, chosen)
      rows$disposition[later] <<- "later_issuance"
      rows$reason[later] <<- "first_eligible_issuance_preserved"
      assess <- function() {
        # Conflicting forecasts with the same first timestamp have no unique first.
        if (sum(issued[valid] == issued[chosen]) > 1L)
          return(list(status = "excluded", reason = "ambiguous_first_issuance", home_win = NA_integer_))
        matching <- if (nrow(results)) which(as.character(results$game_id) == forecast$game_id) else integer()
        outcome <- function(status, reason, y = NA_integer_) list(status = status, reason = reason, home_win = y)
        if (!length(matching)) return(outcome("pending", "awaiting_result"))
        if (length(matching) != 1L) return(outcome("excluded", "ambiguous_result"))
        result <- results[matching, , drop = FALSE]
        if (anyNA(result[c("home_id", "away_id")]) ||
            as.character(result$home_id) != forecast$home_id || as.character(result$away_id) != forecast$away_id)
          return(outcome("excluded", "teams_do_not_match"))
        actual_tipoff <- diagnostic_utc(result$tipoff_utc)
        actual_day <- as.character(result$game_date)
        recorded_day <- format(tipoff[chosen], "%Y-%m-%d", tz = "America/New_York")
        if (is.na(actual_tipoff) || is.na(actual_day)) return(outcome("excluded", "result_timing_unknown"))
        if (actual_tipoff != tipoff[chosen] || actual_day != recorded_day ||
            actual_day != format(actual_tipoff, "%Y-%m-%d", tz = "America/New_York"))
          return(outcome("excluded", "rescheduled_or_date_mismatch"))
        if ("game_date" %in% names(ledger) &&
            (is.na(ledger$game_date[chosen]) || as.character(ledger$game_date[chosen]) != recorded_day))
          return(outcome("excluded", "recorded_date_mismatch"))
        regular <- suppressWarnings(as.numeric(as.character(result$season_type)))
        cup <- as.logical(result$cup_final)
        if (is.na(regular) || regular != 2L || is.na(cup) || cup)
          return(outcome("excluded", "not_verified_regular_non_cup"))
        completed <- as.logical(result$completed)
        status <- as.character(result$status)
        if (is.na(completed) || is.na(status)) return(outcome("excluded", "result_status_unknown"))
        if (grepl("CANCEL|POSTPON", status)) return(outcome("excluded", "cancelled_or_postponed"))
        if (!completed && status != "STATUS_FINAL") return(outcome("pending", "awaiting_final_result"))
        if (!completed || status != "STATUS_FINAL") return(outcome("excluded", "conflicting_final_status"))
        home <- suppressWarnings(as.numeric(as.character(result$home_score)))
        away <- suppressWarnings(as.numeric(as.character(result$away_score)))
        if (!is.finite(home) || !is.finite(away) || home <= 0 || away <= 0 || home == away)
          return(outcome("excluded", "invalid_final_scores"))
        outcome("resolved", "matched_final_regular_season_result", as.integer(home > away))
      }
      assessment <- assess()
      forecast[c("status", "reason", "home_win")] <- assessment
      rows$disposition[chosen] <<- assessment$status
      rows$reason[chosen] <<- assessment$reason
      forecast
    })
    forecasts <- do.call(rbind, forecast_rows)
    rownames(forecasts) <- NULL
  }
  resolved <- forecasts[forecasts$status == "resolved", , drop = FALSE]
  metrics <- if (nrow(resolved)) do.call(rbind, lapply(unique(resolved$model_id), function(model) {
    part <- resolved[resolved$model_id == model, , drop = FALSE]
    score <- diagnostic_scores(part$home_win, part$probability)
    data.frame(model_id = model, n = nrow(part), log_loss = unname(score["log_loss"]),
      brier = unname(score["brier"]), accuracy = unname(score["accuracy"]))
  })) else NULL
  list(policy_version = "prospective-v1-coverage-verified-first-issuance",
    counts = list(ledger_rows = nrow(ledger), game_model_pairs = nrow(forecasts),
    selected = sum(!is.na(forecasts$ledger_row)), resolved = nrow(resolved),
    pending = sum(forecasts$status == "pending"), excluded = sum(forecasts$status == "excluded"),
    later_issuances = sum(rows$disposition == "later_issuance"),
    ineligible_issuances = sum(rows$disposition == "ineligible"),
    coverage_unverified_issuances = sum(rows$reason == "coverage_unverified")),
    metrics = metrics, forecasts = forecasts, rows = rows, ledger = ledger)
}
