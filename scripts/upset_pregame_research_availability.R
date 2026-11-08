# Research-only named report counts; no target minutes or retrospective player IDs.
source("R/historical_availability.R")

medical_out_count <- function(rows) {
  if (!nrow(rows) || anyNA(rows$coverage_state) || any(rows$coverage_state != "listed") ||
      anyNA(rows$report_player_name) || any(!nzchar(rows$report_player_name)) ||
      anyDuplicated(availability_name(rows$report_player_name, surname_first = TRUE)) ||
      anyNA(rows$status) || any(!rows$status %in% c("Available", "Probable", "Questionable", "Doubtful", "Out")))
    return(NA_integer_)
  reasons <- tolower(trimws(rows$reason[rows$status == "Out"]))
  if (anyNA(reasons) || any(!nzchar(reasons))) return(NA_integer_)
  sum(startsWith(reasons, "injury/illness"))
}

# Exploratory follow-up after the initial null: count change, not newly injured identities.
prior_out_mean5 <- function(d) {
  vapply(seq_len(nrow(d)), function(i) {
    past <- d[d$game_date < d$game_date[i], , drop = FALSE]
    past <- tail(past[order(past$game_date, past$game_id), , drop = FALSE], 5L)
    if (nrow(past) != 5L || anyNA(past$count)) NA_real_ else mean(past$count)
  }, numeric(1))
}

# Missing reports/reasons never become zero; nonmedical absences stay separate.
fixture <- data.frame(coverage_state = "listed", report_player_name = c("One, Player", "Two, Player", "Three, Player"),
  status = c("Out", "Out", "Questionable"), reason = c("Injury/Illness - Knee", "G League - Two-Way", "Injury/Illness - Ankle"))
stopifnot(medical_out_count(fixture) == 1L)
fixture$reason[1] <- NA_character_
stopifnot(is.na(medical_out_count(fixture)))
fixture$coverage_state <- "team_missing_from_report"
stopifnot(is.na(medical_out_count(fixture)))
history_fixture <- data.frame(game_id = as.character(1:8),
  game_date = as.Date("2022-01-01") + 0:7, count = 1:8)
prior <- prior_out_mean5(history_fixture)
history_fixture$count[6:8] <- c(900, 800, 700)
changed <- prior_out_mean5(history_fixture)
stopifnot(identical(prior[1:6], changed[1:6]), prior[6] == 3, prior[7] == 4,
  all(is.na(prior[1:5])))
history_fixture$count[3] <- NA_real_
stopifnot(is.na(prior_out_mean5(history_fixture)[6]))
history_fixture <- data.frame(game_id = as.character(1:7),
  game_date = as.Date("2022-01-01") + c(0:5, 5), count = 1:7)
stopifnot(identical(prior_out_mean5(history_fixture)[6:7], c(3, 3)))
if ("--self-check" %in% commandArgs(TRUE)) {
  cat("Medical report count checks passed\n")
  quit(status = 0L)
}

root <- "data/cache/upset_pregame"
games <- read.csv(file.path(root, "schedule.csv"), colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
games$tipoff_utc <- format(as.POSIXct(games$tipoff_utc, format = "%Y-%m-%dT%H:%M", tz = "UTC"),
  "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
stopifnot(!anyDuplicated(games$game_id), !anyNA(games$tipoff_utc))
archive <- read_availability_history()
# Older seasons reuse the same issuance parser; publisher IDs never enter the count.
older <- list(); source_audit <- list()
expected_hash <- c(`2022` = "4ed87d05ed6e085b1a4d2505678a30099f8a9ee4027171737b429717f7c9996d",
  `2023` = "d315da099c563748e2af2642a7fdb8ac494cb62002408aa9f0d784dec0bb4e7d")
archive_dir <- file.path(root, "availability")
dir.create(archive_dir, recursive = TRUE, showWarnings = FALSE)
sha256 <- function(path) substr(system2("shasum", c("-a", "256", shQuote(path)), stdout = TRUE)[1], 1, 64)
for (ending in 2022:2023) {
  url <- sprintf("https://github.com/sportsdataverse/sportsdataverse-data/releases/download/nba_stats_injury_report/injury_report_%d.rds", ending)
  path <- file.path(archive_dir, sprintf("injury_report_%d.rds", ending))
  metadata_path <- sub("\\.rds$", ".metadata.json", path)
  if (!file.exists(path)) {
    if (!"--fetch" %in% commandArgs(TRUE)) stop("Missing older injury archive; use --fetch")
    temporary <- tempfile("availability_", tmpdir = archive_dir)
    request <- httr2::request(url) |> httr2::req_timeout(30)
    httr2::req_perform(request, path = temporary)
    hash <- sha256(temporary)
    if (!identical(hash, unname(expected_hash[as.character(ending)]))) stop("Publisher archive hash mismatch")
    metadata <- list(source_url = url, sha256 = hash,
      retrieved_at_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
      bytes = unname(file.info(temporary)$size),
      publisher_metadata = "https://github.com/sportsdataverse/sportsdataverse-data/releases/expanded_assets/nba_stats_injury_report")
    normalized <- normalize_availability_archive(readRDS(temporary), ending, metadata)
    stopifnot(file.rename(temporary, path))
    jsonlite::write_json(metadata, metadata_path, auto_unbox = TRUE, pretty = TRUE)
  }
  metadata <- jsonlite::read_json(metadata_path, simplifyVector = TRUE)
  stopifnot(identical(metadata$source_url, url),
    identical(sha256(path), unname(expected_hash[as.character(ending)])),
    identical(metadata$sha256, unname(expected_hash[as.character(ending)])))
  normalized <- normalize_availability_archive(readRDS(path), ending, metadata)
  older[[as.character(ending)]] <- normalized
  source_audit[[as.character(ending)]] <- c(metadata, list(rows = nrow(normalized),
    report_versions = length(unique(normalized$report_at_utc)),
    statuses = as.list(table(normalized$status, useNA = "ifany")),
    first_report = min(normalized$report_at_utc), last_report = max(normalized$report_at_utc)))
}
older <- index_availability_archive(do.call(rbind, older))
features <- lapply(seq_len(nrow(games)), function(i) {
  game <- games[i, ]
  snapshot <- tryCatch(availability_for_game(if (game$season < 2023) older else archive, game), error = function(e) list(error = conditionMessage(e)))
  home <- away <- NA_integer_
  reason <- snapshot$error
  if (is.null(reason)) {
    home <- medical_out_count(snapshot$rows[snapshot$rows$espn_team_id == game$home_id, ])
    away <- medical_out_count(snapshot$rows[snapshot$rows$espn_team_id == game$away_id, ])
    reason <- if (is.finite(home) && is.finite(away)) "Both teams listed; medical Out reasons observed" else
      "Missing or ambiguous team report, status, name, or Out reason"
  }
  data.frame(game_id = game$game_id, season = game$season, home_medical_out = home,
    away_medical_out = away, medical_out_home_minus_away = home - away,
    availability_ready = is.finite(home) && is.finite(away), availability_reason = reason,
    report_at_utc = if (is.null(snapshot$report_at_utc)) NA_character_ else snapshot$report_at_utc,
    cutoff_utc = if (is.null(snapshot$cutoff_utc)) NA_character_ else snapshot$cutoff_utc)
})
features <- do.call(rbind, features)
stopifnot(nrow(features) == nrow(games), !anyDuplicated(features$game_id))
team_counts <- rbind(
  data.frame(game_id = games$game_id, game_date = games$game_date, season = games$season,
    team_id = games$home_id, count = features$home_medical_out, side = "home"),
  data.frame(game_id = games$game_id, game_date = games$game_date, season = games$season,
    team_id = games$away_id, count = features$away_medical_out, side = "away"))
team_counts$prior_mean5 <- NA_real_
for (idx in split(seq_len(nrow(team_counts)), interaction(team_counts$season, team_counts$team_id)))
  team_counts$prior_mean5[idx] <- prior_out_mean5(team_counts[idx, ])
team_counts$deviation5 <- team_counts$count - team_counts$prior_mean5
for (side in c("home", "away")) {
  selected <- team_counts[team_counts$side == side, ]
  features[[paste0(side, "_out_prior_mean5")]] <- selected$prior_mean5[match(features$game_id, selected$game_id)]
  features[[paste0(side, "_out_deviation5")]] <- selected$deviation5[match(features$game_id, selected$game_id)]
}
stage <- tempfile("availability_features_", tmpdir = root)
write.csv(features, stage, row.names = FALSE, na = "")
stopifnot(file.rename(stage, file.path(root, "availability_features.csv")))
coverage <- lapply(sort(unique(features$season)), function(season) {
  selected <- features[features$season == season, ]
  list(season = season, games = nrow(selected), both_medical_counts_ready = sum(selected$availability_ready),
    both_deviations_ready = sum(is.finite(selected$home_out_deviation5) & is.finite(selected$away_out_deviation5)),
    unavailable_ids = selected$game_id[!selected$availability_ready])
})
stopifnot(all(is.na(features$report_at_utc) | features$report_at_utc <= features$cutoff_utc))
audit <- list(created_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  original_snapshot_sha256 = sha256("data/availability_history.csv"),
  added_sources = source_audit, seasons = coverage, cutoff_minutes = 120L,
  deviation5_definition = "Current Injury/Illness Out count minus mean of exactly five strictly earlier-date current-season team games; all five counts required; no skipping missing games",
  deviation5_status = "Exploratory follow-up after initial null associations; not new-injury identification or model reselection",
  output_sha256 = sha256(file.path(root, "availability_features.csv")),
  limitations = c("Retrospective report issuance, not independently logged publication availability",
    "Medical-Out counts do not measure player impact or health of unlisted players"))
audit_stage <- tempfile("availability_audit_", tmpdir = root)
jsonlite::write_json(audit, audit_stage, auto_unbox = TRUE, pretty = TRUE, null = "null", na = "null")
stopifnot(file.rename(audit_stage, file.path(root, "availability_features_audit.json")))
print(with(features, table(season, availability_ready)))
cat("Counts describe named medical Out reports, not impact or the health of unlisted players.\n")
cat("Retrospective archive issue times do not verify original publication availability.\n")
