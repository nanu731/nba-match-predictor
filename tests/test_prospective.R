source("R/prospective.R")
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
clock <- clock + 2*3600
stopifnot(!prospective_issue(lock, games[1, ], "win", win, source_info, path)$saved)
prospective_observe(lock, games, source_info, path)
stopifnot(nrow(prospective_read(lock, path)$cohort) == 1001L)
unlink(c(path, artifact))
cat("PASS: immutable runtime lock/shared first1000 cohort, independent score issuance, horizons/withholding, source/model/tipoff guards and pure outcome metrics\n")
