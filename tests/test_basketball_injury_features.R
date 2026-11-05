.libPaths(c(".R-library", .libPaths()))
source("R/basketball_injury_features.R")
near <- function(x, y) isTRUE(all.equal(x, y, tolerance = 1e-8, check.attributes = FALSE))
days <- sprintf("2024-01-%02d", 1:6)
games <- data.frame(game_id = as.character(101:106), game_date = days, season = 2023L,
  home_id = "7", away_id = "13", home_team = "Denver Nuggets", away_team = "Los Angeles Lakers",
  tipoff_utc = paste0(days, "T23:30:00Z"), completed = TRUE, season_type = 2L,
  cup_final = FALSE, neutral_site = FALSE, home_score = 110, away_score = 100)
players <- do.call(rbind, lapply(seq_len(6), function(g) do.call(rbind, lapply(c("7", "13"), function(t) {
  data.frame(game_id = games$game_id[g], game_date = days[g], season = 2023L,
    team_id = t, player_id = paste0(t, 1:8), name = paste("Player", t, 1:8),
    position = c(rep("G", 4), rep("F", 4)), minutes = 30,
    points = if (t == "7") c(30, rep(15, 7)) else rep(15, 8), fga = 10, fta = 0,
    turnovers = 0, assists = 5)
}))))
raw <- data.frame(season = 2024L, report_datetime = as.POSIXct("2024-01-06 16:30:00", tz = "UTC"),
  game_date = as.Date("2024-01-06"), report_matchup = "LAL@DEN",
  team = c("Denver Nuggets", "Denver Nuggets", "Los Angeles Lakers"),
  report_player_name = c("Player 7 1", "Player 7 2", "Player 13 1"),
  current_status = c("Out", "Questionable", "Available"), reason = "Injury/Illness - Ankle",
  game_id = "0022300001", team_id = c(1610612743, 1610612743, 1610612747),
  person_id = 1:3, match_method = "exact")
meta <- list(source_url = "https://example.invalid/source.rds", sha256 = paste(rep("a", 64), collapse = ""),
  retrieved_at_utc = "2026-11-05T05:00:00Z")
archive <- normalize_availability_archive(raw, 2024L, meta)
features <- build_basketball_injury_features(games, players, archive)
row <- features[features$game_id == "106", ]
audit <- attr(features, "team_audit")[[6]]
target_only <- build_basketball_injury_features(games, players, archive, target_game_ids = "106")
stopifnot(identical(lapply(row, identity), lapply(target_only, identity)),
  identical(audit, attr(target_only, "team_audit")[[1]]), nrow(target_only) == 1L)
stopifnot(row$injury_eligible, all(!features$injury_eligible[1:5]),
  near(row$injury_out_minutes_share_diff, 1 / 8), near(row$injury_out_usage_share_diff, 1 / 8),
  near(row$injury_out_assist_share_diff, 1 / 8), near(row$injury_uncertain_minutes_share_diff, 1 / 8),
  near(row$injury_points_rate_delta_diff, -15), near(row$injury_usage_hhi_delta_diff, 1 / 48),
  near(row$injury_out_minutes_share_mean, 1 / 16),
  near(sum(audit$home$rotation$projected_minutes), 240),
  near(audit$home$rotation$projected_minutes, c(0, 40, 40, 40, 30, 30, 30, 30)),
  near(sum(audit$home$allocations$minutes), 30),
  all(audit$home$allocations$to_player_id %in% c("72", "73", "74")),
  all(audit$home$rotation$projected_minutes <= 48),
  audit$home$rotation$status[2] == "Questionable",
  any(audit$home$rotation$status == "unlisted_unknown"))

# Equal per-minute scoring replacements give exactly zero score-rate delta.
equal <- players; equal$points <- 15
equal_result <- build_basketball_injury_features(games, equal, archive)
stopifnot(near(equal_result$injury_points_rate_delta_diff[6], 0))

# A continuing absence already missing from the reference is not subtracted anew.
absent <- players
for (id in games$game_id[1:5]) {
  absent$minutes[absent$game_id == id & absent$team_id == "7"] <- c(0, 40, 40, 40, 30, 30, 30, 30)
  absent[absent$game_id == id & absent$player_id == "71", c("points", "fga", "fta", "turnovers", "assists")] <- 0
}
existing <- build_basketball_injury_features(games, absent, archive)
stopifnot(existing$injury_eligible[6], near(existing$injury_out_minutes_share_diff[6], 0),
  near(existing$injury_out_usage_share_diff[6], 0), near(existing$injury_points_rate_delta_diff[6], 0),
  near(existing$injury_usage_hhi_delta_diff[6], 0))

# Target/future realized roster, DNP, points, minutes and outcome perturbations
# cannot alter a feature issued from the prior five games and archived report.
future <- players
future[future$game_date >= days[6], c("minutes", "points", "fga", "fta", "assists", "turnovers")] <- 99999
future$name[future$game_date >= days[6]] <- "Different Actual Roster"
future$did_not_play <- future$game_date >= days[6]
changed_games <- games; changed_games$home_score[6] <- 10000
future_result <- build_basketball_injury_features(changed_games, future, archive)
stopifnot(identical(row, future_result[6, ]))
future_target_only <- build_basketball_injury_features(changed_games, future, archive, target_game_ids = "106")
stopifnot(identical(lapply(target_only, identity), lapply(future_target_only, identity)))

# Missing one indexed previous box is not repaired by selecting an older box.
missing <- players[!(players$game_id == "103" & players$team_id == "7"), ]
missing_result <- build_basketball_injury_features(games, missing, archive)
stopifnot(!missing_result$injury_eligible[6], all(is.na(missing_result[6, basketball_injury_margin_names])))
no_points <- players; no_points$points[1] <- NA_real_
stopifnot(!build_basketball_injury_features(games, no_points, archive)$injury_eligible[6])

# Unmapped names, ambiguous historical identities, source non-submission and
# unrecognized statuses remain unavailable rather than becoming healthy zeros.
ambiguous <- rbind(players, transform(players[1, ], player_id = "99999", minutes = 0,
  points = 0, fga = 0, fta = 0, turnovers = 0, assists = 0))
stopifnot(!build_basketball_injury_features(games, ambiguous, archive)$injury_eligible[6])
unknown <- archive; unknown$report_player_name[1] <- "Unseen Player"
stopifnot(!build_basketball_injury_features(games, players, unknown)$injury_eligible[6])
not_submitted <- archive[1:2, ]; not_submitted$reason[1] <- "NOT YET SUBMITTED"
not_submitted$report_player_name[1] <- NA_character_
stopifnot(!build_basketball_injury_features(games, players, not_submitted)$injury_eligible[6])
unknown_status <- archive; unknown_status$status[1] <- "Unknown"
stopifnot(!build_basketball_injury_features(games, players, unknown_status)$injury_eligible[6])
no_capacity <- players; no_capacity$position[no_capacity$player_id == "71"] <- "C"
stopifnot(!build_basketball_injury_features(games, no_capacity, archive)$injury_eligible[6])

# Changing the declared perspective reverses signed features and preserves means.
swapped <- games
swapped$home_id <- games$away_id; swapped$away_id <- games$home_id
swapped$home_team <- games$away_team; swapped$away_team <- games$home_team
swapped$neutral_site <- TRUE
swapped_archive <- archive; swapped_archive$matchup <- "DEN@LAL"
swapped_result <- build_basketball_injury_features(swapped, players, swapped_archive)
stopifnot(swapped_result$injury_eligible[6],
  near(unlist(row[basketball_injury_margin_names]), -unlist(swapped_result[6, basketball_injury_margin_names])),
  near(unlist(row[basketball_injury_total_names]), unlist(swapped_result[6, basketball_injury_total_names])))

# A live adapter never exposes a future issuance tier or mistakes a freshly
# retrieved, old source report for current injury information.
tmp <- tempfile("current_availability_"); dir.create(tmp)
cache_path <- file.path(tmp, "injury_report_2024.rds")
saveRDS(raw, cache_path)
current_meta <- meta
current_meta$source_url <- "https://github.com/sportsdataverse/sportsdataverse-data/releases/download/nba_stats_injury_report/injury_report_2024.rds"
current_meta$retrieved_at_utc <- "2024-01-06T21:00:00Z"
current_meta$sha256 <- substr(system2("shasum", c("-a", "256", shQuote(cache_path)), stdout = TRUE)[1], 1, 64)
metadata_path <- file.path(tmp, "injury_report_2024.metadata.json")
jsonlite::write_json(current_meta, metadata_path, auto_unbox = TRUE)
fixture <- games[6, ]
early <- basketball_current_availability(fixture, players, as.POSIXct("2024-01-06 20:00:00", tz = "UTC"), tmp)
fresh <- basketball_current_availability(fixture, players, as.POSIXct("2024-01-06 22:00:00", tz = "UTC"), tmp)
stopifnot(!early$ready, early$tier == "core", fresh$ready,
  fresh$tier == "conditional_injury", !fresh$original_publication_availability_verified)
late_fixture <- fixture; late_fixture$game_date <- "2024-01-07"
late_fixture$tipoff_utc <- "2024-01-07T23:30:00Z"
current_meta$retrieved_at_utc <- "2024-01-07T21:00:00Z"
jsonlite::write_json(current_meta, metadata_path, auto_unbox = TRUE)
old_report <- basketball_current_availability(late_fixture, players,
  as.POSIXct("2024-01-07 22:00:00", tz = "UTC"), tmp)
stopifnot(!old_report$ready, old_report$tier == "core", grepl("actual report", old_report$reason),
  near(old_report$report_age_hours, 24.5))

# Public refresh is once per rolling24h including manual/failed attempts, with
# a persisted global ledger. Candidate validation occurs before cache changes.
refresh_tmp <- tempfile("availability_refresh_"); dir.create(refresh_tmp)
accepted_path <- file.path(refresh_tmp, "injury_report_2024.rds")
accepted_meta_path <- file.path(refresh_tmp, "injury_report_2024.metadata.json")
saveRDS(raw, accepted_path)
accepted_meta <- current_meta
accepted_meta$retrieved_at_utc <- "2024-01-06T21:00:00Z"
accepted_meta$sha256 <- basketball_availability_hash(accepted_path)
jsonlite::write_json(accepted_meta, accepted_meta_path, auto_unbox = TRUE)
old_bytes <- readBin(accepted_path, "raw", n = 100000)
old_meta_bytes <- readBin(accepted_meta_path, "raw", n = 100000)
calls <- 0L
failed_fetch <- function(url, destination) {calls <<- calls + 1L; stop("Mock public source failure")}
at <- function(day) as.POSIXct(paste0("2024-01-", day, " 22:00:00"), tz = "UTC")
failed <- basketball_refresh_current_availability(2023L, now = at("07"), fetch = failed_fetch, cache_dir = refresh_tmp)
manual_retry <- basketball_refresh_current_availability(2023L, force = TRUE, now = at("07") + 60,
  fetch = failed_fetch, cache_dir = refresh_tmp)
other_season_retry <- basketball_refresh_current_availability(2024L, force = TRUE, now = at("07") + 120,
  fetch = failed_fetch, cache_dir = refresh_tmp)
stopifnot(failed$attempted, !failed$updated, !manual_retry$attempted, !other_season_retry$attempted, calls == 1L,
  identical(old_bytes, readBin(accepted_path, "raw", n = 100000)),
  identical(old_meta_bytes, readBin(accepted_meta_path, "raw", n = 100000)))
failed_adapter <- basketball_current_availability(late_fixture, players, at("07") + 60,
  refresh_tmp, fetch = failed_fetch)
stopifnot(!failed_adapter$ready, failed_adapter$tier == "core", calls == 1L,
  grepl("actual report", failed_adapter$reason), failed_adapter$report_age_hours > 24)
candidate <- raw
candidate$game_date <- as.Date("2024-01-08")
candidate$report_datetime <- as.POSIXct("2024-01-08 16:30:00", tz = "UTC")
good_fetch <- function(url, destination) {
  calls <<- calls + 1L
  stopifnot(identical(url, accepted_meta$source_url))
  saveRDS(candidate, destination)
}
updated <- basketball_refresh_current_availability(2023L, now = at("08"), fetch = good_fetch, cache_dir = refresh_tmp)
stopifnot(updated$attempted, updated$updated, calls == 2L,
  updated$metadata$latest_report_at_utc == "2024-01-08T21:30:00Z",
  updated$metadata$source_url == accepted_meta$source_url)
saved_hash <- basketball_availability_hash(accepted_path)
saved_meta_hash <- basketball_availability_hash(accepted_meta_path)

candidate$game_date <- as.Date("2024-01-07")
candidate$report_datetime <- as.POSIXct("2024-01-07 16:30:00", tz = "UTC")
regression <- basketball_refresh_current_availability(2023L, now = at("09"), fetch = good_fetch, cache_dir = refresh_tmp)
stopifnot(!regression$updated, grepl("regresses", regression$reason),
  saved_hash == basketball_availability_hash(accepted_path), saved_meta_hash == basketball_availability_hash(accepted_meta_path))
candidate$season <- 2025L
wrong_season <- basketball_refresh_current_availability(2023L, now = at("10"), fetch = good_fetch, cache_dir = refresh_tmp)
stopifnot(!wrong_season$updated, grepl("season", wrong_season$reason), saved_hash == basketball_availability_hash(accepted_path))
candidate$season <- 2024L
candidate$game_date <- as.Date("2024-01-12")
candidate$report_datetime <- as.POSIXct("2024-01-12 16:30:00", tz = "UTC")
future_report <- basketball_refresh_current_availability(2023L, now = at("11"), fetch = good_fetch, cache_dir = refresh_tmp)
stopifnot(!future_report$updated, grepl("future internal", future_report$reason), saved_hash == basketball_availability_hash(accepted_path))
candidate$current_status[1] <- "Healthy"
bad_status <- basketball_refresh_current_availability(2023L, now = at("12"), fetch = good_fetch, cache_dir = refresh_tmp)
stopifnot(!bad_status$updated, grepl("status", bad_status$reason), saved_hash == basketball_availability_hash(accepted_path))
corrupt_fetch <- function(url, destination) {calls <<- calls + 1L; writeBin(charToRaw("not an RDS archive"), destination)}
corrupt <- basketball_refresh_current_availability(2023L, now = at("13"), fetch = corrupt_fetch, cache_dir = refresh_tmp)
stopifnot(!corrupt$updated, saved_hash == basketball_availability_hash(accepted_path),
  saved_meta_hash == basketball_availability_hash(accepted_meta_path))

# A later NBA starting season gets its own exact public asset, while preserving
# the earlier accepted cache. No actual request occurs in these mocked tests.
next_season_raw <- raw; next_season_raw$season <- 2025L
next_season_raw$game_date <- as.Date("2024-10-10")
next_season_raw$report_datetime <- as.POSIXct("2024-10-10 16:30:00", tz = "UTC")
next_fetch <- function(url, destination) {
  stopifnot(url == "https://github.com/sportsdataverse/sportsdataverse-data/releases/download/nba_stats_injury_report/injury_report_2025.rds")
  saveRDS(next_season_raw, destination)
}
next_season <- basketball_refresh_current_availability(2024L, now = as.POSIXct("2024-10-10 22:00:00", tz = "UTC"),
  fetch = next_fetch, cache_dir = refresh_tmp)
stopifnot(next_season$updated, file.exists(file.path(refresh_tmp, "injury_report_2025.rds")),
  saved_hash == basketball_availability_hash(accepted_path))
bad_url <- tryCatch({basketball_fetch_availability_rds("https://example.invalid/archive.rds", tempfile()); NULL}, error = identity)
stopifnot(inherits(bad_url, "error"), grepl("allowlisted", conditionMessage(bad_url)))

# The adapter does not even attempt a refresh before fixed issuance.
early_calls <- 0L
early_fetch <- function(url, destination) {early_calls <<- early_calls + 1L; stop("Should not fetch before issuance")}
early_adapter <- basketball_current_availability(fixture, players,
  as.POSIXct("2024-01-06 20:00:00", tz = "UTC"), refresh_tmp, fetch = early_fetch)
stopifnot(!early_adapter$ready, early_calls == 0L)
cat("Basketball injury reference, conditional replacement and leakage tests passed.\n")
