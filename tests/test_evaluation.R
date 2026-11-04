source("R/data.R")
source("R/store.R")
source("R/diagnostics.R")
path <- tempfile(fileext = ".sqlite")
tipoff <- format(Sys.time() + 7200, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
day <- format(Sys.time() + 7200, "%Y-%m-%d", tz = "America/New_York")
games <- data.frame(game_id = c("fixture-issued", "fixture-withheld"), tipoff_utc = tipoff,
  game_date = day, home_id = "1", away_id = "2", home_score = 0, away_score = 0,
  status = "STATUS_SCHEDULED", completed = FALSE, season = 2026L, season_type = 2L,
  neutral_site = FALSE, cup_final = FALSE)
invisible(record_schedule_coverage(games, "fixture-model", c("fixture-issued" = TRUE),
  c("fixture-withheld" = "coverage_unverified"), path))
coverage <- schedule_coverage(path)
stopifnot(nrow(coverage) == 2L, sum(coverage$had_forecast) == 1L,
  coverage$reason[coverage$game_id == "fixture-withheld"] == "coverage_unverified")
first_seen <- coverage$first_seen_at
invisible(record_schedule_coverage(games, "fixture-model", c("fixture-withheld" = TRUE), path = path))
coverage <- schedule_coverage(path)
stopifnot(nrow(coverage) == 2L, sum(coverage$had_forecast) == 2L,
  identical(first_seen, coverage$first_seen_at))

cancelled <- games[1, ]
cancelled$status <- "STATUS_CANCELED"
invisible(cached_feed(paste0("schedule:", day), function() cancelled, path = path))
ledger <- data.frame(game_id = cancelled$game_id, model_id = "fixture-model", issued_at = utc_now(),
  tipoff_utc = tipoff, home_id = "1", away_id = "2", probability = .6,
  inputs = '{"coverage_verified":true}')
known <- evaluation_results(games[FALSE, ], current_feed = NULL, game_ids = ledger$game_id, path = path)
scored <- prospect_score(ledger, known)
stopifnot(scored$counts$pending == 0L, scored$counts$excluded == 1L, is.null(scored$metrics))
final <- cancelled
final$completed <- TRUE; final$status <- "STATUS_FINAL"
final$home_score <- 110; final$away_score <- 100
known <- evaluation_results(final, current_feed = list(data = games, retrieved_at = utc_now()),
  game_ids = ledger$game_id, path = path)
stopifnot(nrow(known) == 1L, known$status == "STATUS_FINAL",
  prospect_score(ledger, known)$counts$resolved == 1L)
unlink(path)
cat("PASS: outcome-blind observed denominator, persistent cancellations, and final-result precedence\n")
