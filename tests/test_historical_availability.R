.libPaths(c(".R-library", .libPaths()))
source("R/historical_availability.R")
expect_error <- function(expr) stopifnot(inherits(tryCatch({force(expr); NULL}, error = identity), "error"))
source_meta <- list(source_url = "https://example.invalid/source.rds", sha256 = paste(rep("a", 64), collapse = ""),
  retrieved_at_utc = "2026-11-05T05:00:00Z")
raw <- data.frame(season = 2024L,
  report_datetime = as.POSIXct(c("2023-10-24 16:30:00", "2023-10-24 16:30:00",
    "2023-10-24 17:30:00", "2023-10-24 17:30:00", "2023-10-24 18:30:00"), tz = "UTC"),
  game_date = as.Date("2023-10-24"), report_matchup = "LAL@DEN",
  team = c("Denver Nuggets", "Los Angeles Lakers", "Denver Nuggets", "Los Angeles Lakers", "Los Angeles Lakers"),
  report_player_name = c("Porter Jr., Michael", "James, LeBron", "Porter Jr., Michael", NA, "James, LeBron"),
  current_status = c("Probable", "Questionable", "Available", NA, "Out"),
  reason = c("Injury/Illness - Ankle", "Injury/Illness - Ankle", "Injury/Illness - Ankle", "NOT YET SUBMITTED", "Injury/Illness - Ankle"),
  game_id = "0022300061", team_id = c(1610612743, 1610612747, 1610612743, 1610612747, 1610612747),
  person_id = c(1629008, 2544, 1629008, NA, 2544), match_method = c("exact", "exact", "exact", NA, "exact"))
archive <- normalize_availability_archive(raw, 2024L, source_meta)
stopifnot(archive$report_at_utc[1] == "2023-10-24T20:30:00Z",
  archive$report_at_utc[3] == "2023-10-24T21:30:00Z")
game <- data.frame(game_id = "401584689", game_date = "2023-10-24", tipoff_utc = "2023-10-24T23:30:00Z",
  home_id = "7", away_id = "13", home_team = "Denver Nuggets", away_team = "Los Angeles Lakers", season = 2023L)
earlier <- data.frame(game_date = c("2023-10-20", "2023-10-20", "2023-10-24"),
  team_id = c("7", "13", "7"), player_id = c("4278104", "1966", "9999"),
  name = c("Michael Porter Jr.", "LeBron James", "Michael Porter Jr."), minutes = c(30, 35, 48))
snapshot <- availability_for_game(archive, game, earlier)
stopifnot(snapshot$report_at_utc == "2023-10-24T21:30:00Z", !snapshot$coverage_ready,
  !snapshot$player_mapping_ready, snapshot$unlisted_player_status == "unknown",
  snapshot$rows$espn_player_id[snapshot$rows$team_code == "DEN"] == "4278104",
  snapshot$teams$coverage_state[snapshot$teams$team_code == "LAL"] == "not_yet_submitted",
  !"Out" %in% snapshot$rows$status, !"9999" %in% snapshot$rows$espn_player_id)

# Future boxes, DNP and current-game names cannot repair or change a prior mapping.
perturbed <- earlier
perturbed$minutes <- 9999
perturbed$name[perturbed$game_date >= game$game_date] <- "James, LeBron"
perturbed$player_id[perturbed$game_date >= game$game_date] <- "12345"
stopifnot(identical(snapshot, availability_for_game(archive, game, perturbed)))
without_prior <- availability_for_game(archive, game, earlier[earlier$game_date == game$game_date, ])
stopifnot(all(is.na(without_prior$rows$espn_player_id)))
ambiguous <- rbind(earlier, transform(earlier[1, ], player_id = "1111"))
stopifnot(availability_for_game(archive, game, ambiguous)$rows$player_mapping[1] == "ambiguous_earlier_identity")

# A latest report missing the matchup must not silently resurrect older statuses.
missing <- archive
missing$matchup[missing$report_at_utc == "2023-10-24T21:30:00Z"] <- "BOS@NYK"
missing_snapshot <- availability_for_game(missing, game)
stopifnot(all(missing_snapshot$teams$coverage_state == "game_missing_from_report"),
  all(is.na(missing_snapshot$rows$status)), !missing_snapshot$coverage_ready)
older <- game; older$tipoff_utc <- "2023-10-24T20:00:00Z"
stopifnot(all(availability_for_game(archive, older)$teams$coverage_state == "missing_report"))
stale <- game; stale$tipoff_utc <- "2023-10-26T23:30:00Z"
stopifnot(all(availability_for_game(archive, stale)$teams$coverage_state == "stale_report"))

# Winter and repeated DST hours are converted conservatively; nonexistent clock
# times cannot be interpreted as earlier valid reports.
winter <- raw[1, ]; winter$game_date <- as.Date("2024-01-15")
winter$report_datetime <- as.POSIXct("2024-01-15 17:30:00", tz = "UTC")
stopifnot(normalize_availability_archive(winter, 2024L, source_meta)$report_at_utc == "2024-01-15T22:30:00Z")
fall <- raw[1, ]; fall$game_date <- as.Date("2023-11-05")
fall$report_datetime <- as.POSIXct("2023-11-05 01:30:00", tz = "UTC")
fall_result <- normalize_availability_archive(fall, 2024L, source_meta)
stopifnot(fall_result$report_at_utc == "2023-11-05T06:30:00Z", fall_result$ambiguous_eastern_clock)
spring <- raw[1, ]; spring$game_date <- as.Date("2024-03-10")
spring$report_datetime <- as.POSIXct("2024-03-10 02:30:00", tz = "UTC")
expect_error(normalize_availability_archive(spring, 2024L, source_meta))
bad <- raw; bad$person_id[1] <- 0
expect_error(normalize_availability_archive(bad, 2024L, source_meta))
bad <- raw; bad$season[1] <- 2025
expect_error(normalize_availability_archive(bad, 2024L, source_meta))
bad <- raw; bad$current_status[1] <- "Healthy"
expect_error(normalize_availability_archive(bad, 2024L, source_meta))
bad <- raw; bad$game_date[1] <- as.Date("2022-01-01")
expect_error(normalize_availability_archive(bad, 2024L, source_meta))
bad <- raw; bad$match_method[1] <- NA_character_
expect_error(normalize_availability_archive(bad, 2024L, source_meta))

# Fixed saved snapshots reject a different issuance horizon and changed schedule.
saved <- snapshot$rows
roundtrip <- availability_for_game(saved, game, earlier)
stopifnot(identical(snapshot$rows, roundtrip$rows))
expect_error(availability_for_game(saved, game, earlier, cutoff_minutes = 60))
changed <- game; changed$tipoff_utc <- "2023-10-25T00:00:00Z"
expect_error(availability_for_game(saved, changed, earlier))
tampered <- saved; tampered$report_at_utc <- "2023-10-24T23:00:00Z"
expect_error(availability_for_game(tampered, game))

# An edited saved status must not silently keep the original audit provenance.
tmp <- tempfile("availability_integrity_", fileext = ".csv")
audit_tmp <- sub("\\.csv$", "_audit.json", tmp)
write.csv(saved, tmp, row.names = FALSE, na = "")
hash <- substr(system2("shasum", c("-a", "256", shQuote(tmp)), stdout = TRUE)[1], 1, 64)
jsonlite::write_json(list(snapshot_rows = nrow(saved), normalized_csv_sha256 = hash),
  audit_tmp, auto_unbox = TRUE)
stopifnot(nrow(read_availability_history(tmp)) == nrow(saved))
edited <- saved; edited$status[1] <- "Out"
write.csv(edited, tmp, row.names = FALSE, na = "")
expect_error(read_availability_history(tmp))
cat("Historical availability timing, coverage and identity tests passed.\n")
