local({
source("R/prospective.R", local = TRUE)
path <- tempfile(fileext = ".sqlite")
artifact <- tempfile(); writeLines("fixture model", artifact)
clock <- as.POSIXct("2030-01-01T12:00:00Z", format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
prospective_now <- function() clock
lock <- prospective_lock(list(protocol_id = "test-retained-pipeline", model_artifacts = list(win = artifact, score = artifact), provenance = list(app = "first")), path)
again <- prospective_lock(list(protocol_id = "test-retained-pipeline", model_artifacts = list(win = artifact, score = artifact), provenance = list(app = "cosmetic-change")), path)
stopifnot(identical(lock, again))
games <- data.frame(game_id = sprintf("g%04d", 1:1001), tipoff_utc = "2030-01-01T20:00:00Z", home_id = "1", away_id = "2",
 status = "STATUS_SCHEDULED", completed = FALSE, season_type = 2L, cup_final = FALSE)
source_info <- list(coverage_verified = TRUE, retrieved_at = "2030-01-01T12:00:00Z")
win <- list(available = TRUE, model_id = "actual-logistic", tier = "retained", probability = .7)
score <- list(available = TRUE, model_id = "actual-ols", tier = "retained", home_points = 110, away_points = 100)
stopifnot(!prospective_issue(lock, games[1, ], "win", win, source_info, path)$saved)
prospective_observe(lock, games, source_info, path)
prospective_observe(lock, games[1:2, ], source_info, path)
stopifnot(!prospective_issue(lock, games[1, ], "win", win, list(coverage_verified = FALSE), path)$saved,
 prospective_issue(lock, games[1, ], "score", score, source_info, path)$saved,
 prospective_issue(lock, games[2, ], "win", win, source_info, path)$saved,
 prospective_issue(lock, games[1001, ], "score", score, source_info, path)$saved)
before_attempt <- prospective_read(lock, path)
withheld <- list(available = FALSE, reason = "Five earlier score games unavailable")
stopifnot(!prospective_issue(lock, games[2, ], "score", withheld, source_info, path)$saved)
after_attempt <- prospective_read(lock, path)
last <- tail(after_attempt$observations, 1)
audit <- jsonlite::fromJSON(last$source, simplifyVector = FALSE)
stopifnot(last$target == "score", audit$attempt$reason == "forecast_withheld",
 audit$attempt$forecast_reason == withheld$reason, identical(audit$source, source_info),
 identical(before_attempt$observations, head(after_attempt$observations, -1)),
 identical(before_attempt$cohort, after_attempt$cohort), identical(before_attempt$issuances, after_attempt$issuances),
 any(after_attempt$issuances$game_id == games$game_id[2] & after_attempt$issuances$target == "win"))
score$home_points <- 999
stopifnot(!prospective_issue(lock, games[1, ], "score", score, source_info, path)$saved)
clock <- clock + 6*3600
source_info$retrieved_at <- prospective_stamp(clock)
prospective_observe(lock, games[1, ], source_info, path)
stopifnot(prospective_issue(lock, games[1, ], "win", win, source_info, path)$saved)
snapshot <- prospective_read(lock, path)
stopifnot(nrow(snapshot$cohort) == 1001L, identical(snapshot$cohort$rank, 1:1001),
 sum(snapshot$issuances$target == "score") == 2L, snapshot$issuances$home_points[snapshot$issuances$target == "score"][1] == 110)
results <- games; results$game_date <- "2030-01-01"; results$completed <- TRUE; results$status <- "STATUS_FINAL"
results$home_score <- 112; results$away_score <- 96
report <- prospective_evaluate(snapshot, results)
a <- report$summaries[["score:early:primary"]]
stopifnot(a$members == 1000L, a$observed == 1000L, a$withheld == 999L, a$resolved == 1L,
 a$metrics[["team_mae"]] == 3, abs(a$metrics[["team_rmse"]] - sqrt(10)) < 1e-12,
 a$metrics[["total_mae"]] == 2, a$metrics[["margin_mae"]] == 6,
 a$metrics[["home_bias"]] == -2, a$metrics[["away_bias"]] == 4,
 report$summaries[["score:final120:primary"]]$withheld == 1L,
 report$summaries[["score:final120:primary"]]$never_observed_horizon == 999L,
 report$summaries[["score:early:outside"]]$resolved == 1L)
rescheduled <- results; rescheduled$tipoff_utc[1] <- "2030-01-02T20:00:00Z"
stopifnot(prospective_evaluate(snapshot, rescheduled)$summaries[["score:early:primary"]]$excluded == 1L)
stopifnot(prospective_evaluate(snapshot, results[FALSE, ])$summaries[["score:early:primary"]]$pending == 1L)
bad <- snapshot
bad$issuances$home_points[bad$issuances$target == "score"] <- -1
stopifnot(prospective_evaluate(bad, results)$summaries[["score:early:primary"]]$resolved == 0L)
stale <- source_info; stale$retrieved_at <- "2030-01-01T12:00:00Z"
stopifnot(!prospective_issue(lock, games[1, ], "score", score, stale, path)$saved)
# Concurrent sessions share uniqueness constraints and immutable first issuance.
con <- prospective_connect(path)
stopifnot(inherits(try(DBI::dbExecute(con, "INSERT INTO prospective_cohort SELECT * FROM prospective_cohort LIMIT 1"), silent = TRUE), "try-error"))
DBI::dbDisconnect(con)
writeLines("changed model", artifact)
stopifnot(!prospective_issue(lock, games[1, ], "score", score, source_info, path)$saved)
before_tipoff_rejection <- prospective_read(lock, path)$observations
clock <- clock + 2*3600
stopifnot(!prospective_issue(lock, games[1, ], "win", win, source_info, path)$saved)
stopifnot(identical(prospective_read(lock, path)$observations, before_tipoff_rejection))
prospective_observe(lock, games, source_info, path)
stopifnot(nrow(prospective_read(lock, path)$cohort) == 1001L)
# Resume is read-only and can keep coverage during a cold-session artifact outage.
missing_db <- tempfile(fileext = ".sqlite")
stopifnot(is.null(prospective_resume("test-retained-pipeline", missing_db)), !file.exists(missing_db),
 is.null(prospective_resume("unknown-protocol", path)))
prior_lock <- prospective_read(lock, path)$lock
unlink(artifact)
resumed <- prospective_resume("test-retained-pipeline", path)
stopifnot(identical(resumed, prior_lock))
future <- games[1, ]; future$game_id <- "outage-fixture"; future$tipoff_utc <- "2030-01-02T20:00:00Z"
prospective_observe(resumed, future, list(coverage_verified = FALSE, reason = "artifact missing"), path)
stopifnot(!prospective_issue(resumed, future, "win", win, list(coverage_verified = TRUE,
 retrieved_at = prospective_stamp(clock)), path)$saved)
stopifnot(!prospective_issue(resumed, future, "score", list(available = FALSE, reason = "artifact unavailable"),
 list(coverage_verified = FALSE), path)$saved)
after_outage <- prospective_read(resumed, path)
stopifnot(nrow(after_outage$cohort) == 1002L, identical(after_outage$lock, prior_lock),
 !any(after_outage$issuances$game_id == "outage-fixture"))
writeLines("second deployment", artifact)
second_lock <- prospective_lock(list(protocol_id = "test-retained-pipeline",
 model_artifacts = list(win = artifact, score = artifact)), path)
stopifnot(second_lock$lock_id != lock$lock_id,
 inherits(try(prospective_resume("test-retained-pipeline", path), silent = TRUE), "try-error"))
unlink(c(path, artifact))
cat("PASS: immutable runtime lock/shared first1000 cohort, independent score issuance, horizons/withholding, source/model/tipoff guards and pure outcome metrics\n")
})
