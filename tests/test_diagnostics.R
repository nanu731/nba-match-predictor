source("R/diagnostics.R")

interval <- wilson_interval(c(0, 5, 10, 0), c(10, 10, 10, 0))
stopifnot(abs(interval$lower[1]) < 1e-12,
          abs(interval$upper[1] - 0.2775328) < 1e-6,
          abs(interval$lower[2] - 0.2365931) < 1e-6,
          abs(interval$upper[2] - 0.7634069) < 1e-6,
          abs(interval$upper[3] - 1) < 1e-12,
          is.na(interval$lower[4]), is.na(interval$upper[4]))
cat("PASS: Wilson intervals cover zero/all-success bins and leave empty bins unknown\n")

ledger <- data.frame(game_id = c("g1", "g1", "g2"), model_id = "frozen-model",
  issued_at = c("2026-11-04T18:00:00Z", "2026-11-04T19:00:00Z", "2026-11-05T01:00:01Z"),
  tipoff_utc = "2026-11-05T01:00:00Z", home_id = "A", away_id = "B",
  probability = c(0.6, 0.99, 0.99), inputs = '{"coverage_verified":true}', stringsAsFactors = FALSE)
results <- data.frame(game_id = c("g1", "g2"), game_date = "2026-11-04",
  tipoff_utc = "2026-11-05T01:00:00Z", home_id = "A", away_id = "B",
  completed = TRUE, status = "STATUS_FINAL", season_type = 2L, cup_final = FALSE,
  home_score = 110, away_score = 100, stringsAsFactors = FALSE)
scored <- prospect_score(ledger, results)
stopifnot(scored$counts$resolved == 1L, scored$counts$excluded == 1L,
          scored$counts$later_issuances == 1L,
          abs(scored$metrics$log_loss - 0.5108256238) < 1e-9,
          abs(scored$metrics$brier - 0.16) < 1e-12,
          scored$metrics$accuracy == 1,
          identical(scored$ledger, ledger), nrow(scored$rows) == 3,
          scored$forecasts$probability[scored$forecasts$game_id == "g1"] == 0.6)
cat("PASS: first eligible issuance is scored; a later better forecast cannot replace it\n")

pending <- prospect_score(ledger[1:2, ], results[FALSE, ])
stopifnot(pending$counts$pending == 1L, pending$counts$resolved == 0L,
          pending$counts$excluded == 0L, is.null(pending$metrics))
scheduled <- results[1, ]; scheduled$completed <- FALSE; scheduled$status <- "STATUS_SCHEDULED"
scheduled$home_score <- scheduled$away_score <- NA_real_
stopifnot(prospect_score(ledger[1:2, ], scheduled)$counts$pending == 1L)
late <- prospect_score(ledger[3, ], results)
at_tipoff <- ledger[3, ]; at_tipoff$issued_at <- at_tipoff$tipoff_utc
stopifnot(late$counts$excluded == 1L, is.null(late$metrics),
          prospect_score(at_tipoff, results)$counts$excluded == 1L)
cat("PASS: no final results means no metrics; issuance at or after tipoff is rejected\n")

rescheduled <- results[1, ]; rescheduled$tipoff_utc <- "2026-11-05T02:00:00Z"
later_better <- ledger[1:2, ]; later_better$tipoff_utc[2] <- rescheduled$tipoff_utc
reschedule_score <- prospect_score(later_better, rescheduled)
stopifnot(reschedule_score$counts$excluded == 1L, is.null(reschedule_score$metrics),
          reschedule_score$forecasts$reason == "rescheduled_or_date_mismatch")
rescheduled_day <- results[1, ]; rescheduled_day$game_date <- "2026-11-05"
stopifnot(prospect_score(ledger[1, ], rescheduled_day)$counts$excluded == 1L)
wrong_teams <- results[1, ]; wrong_teams$home_id <- "B"; wrong_teams$away_id <- "A"
stopifnot(prospect_score(ledger[1:2, ], wrong_teams)$counts$excluded == 1L)
cup <- results[1, ]; cup$cup_final <- TRUE
postseason <- results[1, ]; postseason$season_type <- 3L
unknown_cup <- results[1, ]; unknown_cup$cup_final <- NA
stopifnot(prospect_score(ledger[1, ], cup)$counts$excluded == 1L,
          prospect_score(ledger[1, ], postseason)$counts$excluded == 1L,
          prospect_score(ledger[1, ], unknown_cup)$counts$excluded == 1L)
cat("PASS: reschedules, team mismatches, Cup finals, postseason and unknown eligibility remain unscored\n")

reordered <- prospect_score(ledger[c(2, 3, 1), ], results)
stopifnot(identical(reordered$metrics, scored$metrics))
both_models <- rbind(ledger[1, ], transform(ledger[1, ], model_id = "another-model", probability = 0.2))
separate <- prospect_score(both_models, results)
stopifnot(separate$counts$resolved == 2L, nrow(separate$metrics) == 2L,
          all(separate$metrics$n == 1L), identical(separate$ledger, both_models))
empty <- prospect_score(data.frame(), data.frame())
stopifnot(empty$counts$ledger_rows == 0L, empty$counts$resolved == 0L, is.null(empty$metrics))
cat("PASS: input order cannot choose a better forecast; models stay separate and an empty ledger stays empty\n")

prediction_fixture <- data.frame(model = "logistic", split = "validation",
  probability = c(0.05, 0.05, 0.95, 0.95), home_win = c(0L, 1L, 1L, 1L))
bin_fixture <- data.frame(model = "logistic", split = "validation", bin = c(1L, 10L),
  lower = c(0, 0.9), upper = c(0.1, 1), n = c(2L, 2L),
  mean_probability = c(0.05, 0.95), observed_home_win = c(0.5, 1))
calibration <- calibration_diagnostics(prediction_fixture, bin_fixture)
stopifnot(identical(calibration$home_wins, c(1L, 2L)),
          abs(calibration$wilson_lower[1] - 0.09453121) < 1e-7,
          abs(calibration$wilson_upper[2] - 1) < 1e-12,
          identical(calibration$mean_probability, bin_fixture$mean_probability))
cat("PASS: calibration adds count-based intervals without changing forecasts or bin means\n")

feature_fixture <- data.frame(game_id = c("e1", "e2", "e3", "e4"),
  game_date = as.Date(c("2024-11-01", "2024-11-02", "2025-11-01", "2025-11-02")),
  rating_diff = 0, home_advantage = c(1L, 0L, 1L, 0L), home_win = c(1L, 0L, 1L, 0L))
frozen_fixture <- data.frame(game_id = feature_fixture$game_id,
  game_date = feature_fixture$game_date, model = "logistic",
  split = rep(c("validation", "holdout"), each = 2),
  home_win = feature_fixture$home_win, probability = 0.5)
elo <- elo_reference_diagnostics(feature_fixture, frozen_fixture)
stopifnot(nrow(elo) == 2L, all(elo$n == 2L),
          all(abs(elo$log_loss - 0.6083042915) < 1e-9),
          all(elo$log_loss_difference_vs_frozen_logistic < 0),
          all(elo$log_loss_difference_lower <= elo$log_loss_difference_upper))
cat("PASS: fixed Elo suppresses neutral-site advantage and compares paired identical games\n")

legacy <- ledger[1:2, ]; legacy$inputs[1] <- "{}"
verified <- prospect_score(legacy, results)
stopifnot(verified$counts$resolved == 1L,
          verified$forecasts$probability == 0.99,
          verified$rows$reason[1] == "coverage_unverified")
for (input in c("{}", "malformed", '{"coverage_verified":false}', '{"coverage_verified":1}', "null",
                '{"coverage_verified":true,"coverage_verified":false}')) {
  unknown <- ledger[1, ]; unknown$inputs <- input
  check <- prospect_score(unknown, results)
  stopifnot(check$counts$excluded == 1L, is.null(check$metrics), identical(check$ledger, unknown))
}
unknown <- ledger[1, ]; unknown$inputs <- NULL
stopifnot(prospect_score(unknown, results)$counts$excluded == 1L)
cat("PASS: coverage verification is required at issuance; legacy and malformed flags stay retained and unscored\n")
