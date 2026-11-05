.libPaths(c(".R-library", .libPaths()))
source("R/historical_availability.R")

# Rebuild only the fixed 120-minute issuance tier. Full version histories stay
# ignored; successful source caches survive retrieval or validation failures.
cache_dir <- "data/cache/availability_history"
dir.create(cache_dir, recursive = TRUE, showWarnings = FALSE)
fetch <- "--fetch" %in% commandArgs(trailingOnly = TRUE)
sha256_file <- function(path) {
  value <- system2("shasum", c("-a", "256", shQuote(path)), stdout = TRUE)
  if (!length(value) || !grepl("^[a-f0-9]{64} ", value[1])) stop("Unable to hash availability source")
  substr(value[1], 1, 64)
}
archives <- list(); asset_audits <- list()
for (ending in 2024:2026) {
  url <- sprintf("https://github.com/sportsdataverse/sportsdataverse-data/releases/download/nba_stats_injury_report/injury_report_%d.rds", ending)
  path <- file.path(cache_dir, sprintf("injury_report_%d.rds", ending))
  metadata_path <- sub("\\.rds$", ".metadata.json", path)
  if (!file.exists(path)) {
    if (!fetch) stop("Missing source cache; explicitly use --fetch for the three public assets")
    tmp <- tempfile("availability_download_", tmpdir = cache_dir)
    tryCatch({
      download.file(url, tmp, mode = "wb", quiet = TRUE, method = "libcurl")
      downloaded <- readRDS(tmp)
      stamp <- list(source_url = url, retrieved_at_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
        sha256 = sha256_file(tmp), bytes = unname(file.info(tmp)$size))
      normalize_availability_archive(downloaded, ending, stamp)
      if (!file.rename(tmp, path)) stop("Unable to save validated source cache")
      jsonlite::write_json(stamp, metadata_path, auto_unbox = TRUE, pretty = TRUE)
    }, error = function(e) stop("Availability fetch failed; existing source caches retained: ", conditionMessage(e)))
  }
  if (!file.exists(metadata_path)) stop("Source retrieval metadata missing")
  metadata <- jsonlite::read_json(metadata_path, simplifyVector = TRUE)
  if (!identical(metadata$source_url, url) || !identical(metadata$sha256, sha256_file(path)))
    stop("Source cache identity/hash mismatch")
  raw <- as.data.frame(readRDS(path))
  x <- normalize_availability_archive(raw, ending, metadata)
  named <- !is.na(x$report_player_name)
  times <- unique(x[c("report_wall_time_et", "report_at_utc")])
  daily <- as.data.frame(table(substr(times$report_wall_time_et, 1, 10)), stringsAsFactors = FALSE)
  names(daily) <- c("report_date_et", "version_count")
  asset_audits[[as.character(ending)]] <- c(metadata, list(ending_season = ending, rows = nrow(x),
    distinct_reports = nrow(times), first_report_wall_et = min(times$report_wall_time_et),
    last_report_wall_et = max(times$report_wall_time_et), named_rows = sum(named),
    unmatched_named_nba_ids = sum(named & is.na(x$archived_nba_person_id)),
    not_yet_submitted_rows = sum(x$reason == "NOT YET SUBMITTED", na.rm = TRUE),
    null_archived_game_ids = sum(is.na(x$archived_nba_game_id)),
    ambiguous_clock_rows_conservatively_delayed = sum(x$ambiguous_eastern_clock),
    duplicate_keys = sum(duplicated(x[c("report_at_utc", "game_date", "matchup", "team_name", "report_player_name")])),
    archived_identity_methods = as.list(table(x$archived_match_method, useNA = "ifany")),
    report_versions_by_date = daily))
  archives[[as.character(ending)]] <- x
}
archive <- index_availability_archive(do.call(rbind, archives))

# The five source documents were downloaded in the bounded six-request probe.
# Their local text was extracted with the already installed macOS PDFKit API.
samples <- c("2023-10-24", "2024-01-15", "2024-10-22", "2025-01-15", "2025-10-21")
sample_audits <- lapply(samples, function(date) {
  stem <- file.path(cache_dir, paste0(date, "_05PM"))
  pdf <- paste0(stem, ".pdf"); txt <- paste0(stem, ".txt")
  mp <- paste0(pdf, ".metadata.json")
  if (!all(file.exists(c(pdf, txt, mp)))) stop("Official PDF verification cache missing")
  meta <- jsonlite::read_json(mp, simplifyVector = TRUE)
  if (sha256_file(pdf) != meta$sha256) stop("Official PDF hash mismatch")
  lines <- readLines(txt, warn = FALSE)
  headers <- unique(lines[grepl("^Injury Report:", lines)])
  expected_header <- paste("Injury Report:", format(as.Date(date), "%m/%d/%y"), "05:30 PM")
  if (!identical(headers, expected_header)) stop("Official PDF internal timestamp mismatch")
  wall <- paste(date, "17:30:00")
  source <- archive[archive$report_wall_time_et == wall, ]
  if (!nrow(source)) stop("Verified official report missing from publisher archive")
  nys <- sum(grepl("NOT YET SUBMITTED", lines, fixed = TRUE))
  if (sum(source$reason == "NOT YET SUBMITTED", na.rm = TRUE) != nys)
    stop("Official PDF submission-state comparison failed")
  named <- source[!is.na(source$report_player_name), ]
  text <- paste(lines, collapse = " ")
  missing_names <- named$report_player_name[!vapply(named$report_player_name, grepl,
    logical(1), x = text, fixed = TRUE)]
  # Every archived raw name and status must occur in the corresponding source;
  # this is a bounded content check, not a full independent spatial table parser.
  if (length(missing_names) || any(!vapply(unique(named$status), grepl, logical(1), x = text, fixed = TRUE)))
    stop("Official PDF name/status comparison failed")
  c(meta, list(internal_header = headers, report_wall_time_et = wall,
    verified_report_at_utc = unique(source$report_at_utc), archive_rows = nrow(source),
    archived_named_rows = nrow(named), all_archived_names_present = TRUE,
    not_yet_submitted_rows = nys, filename_time_is_not_header_time = TRUE,
    comparison_limit = "Names/status vocabulary/header/submission counts checked; not an independent complete cell-by-cell PDF parser."))
})

history <- read.csv("data/history.csv", colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
games <- history[history$completed & history$season_type == 2 & !history$cup_final &
  history$season %in% 2023:2025, ]
games <- games[order(games$tipoff_utc, games$game_id), ]
if (anyDuplicated(games$game_id)) stop("Duplicate forecast game in history")
snapshots <- lapply(seq_len(nrow(games)), function(i) availability_for_game(archive, games[i, ])$rows)
snapshots <- do.call(rbind, snapshots)
snapshots$espn_player_id <- NULL
snapshots$player_mapping <- NULL
team_coverage <- unique(snapshots[c("forecast_game_id", "forecast_game_date", "archive_season", "espn_team_id", "coverage_state")])
coverage_by_season <- lapply(2023:2025, function(season) {
  ids <- games$game_id[games$season == season]
  t <- team_coverage[team_coverage$forecast_game_id %in% ids, ]
  state <- tapply(t$coverage_state == "listed", t$forecast_game_id, all)
  list(starting_season = season, scheduled_games = length(ids),
    both_teams_listed = sum(state), team_coverage_states = as.list(table(t$coverage_state)),
    games_without_both_teams_listed = sum(!state))
})
history_dates <- sort(unique(games$game_date))
report_dates <- unique(substr(archive$report_wall_time_et, 1, 10))
audit <- list(version = 1L, kind = "retrospective_archived_official_injury_reports_fixed_issuance",
  generated_at_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  publisher_documentation = "https://py.sportsdataverse.org/docs/nba/reference/loaders/stats#load_nba_stats_injury_report",
  publisher_release = "https://github.com/sportsdataverse/sportsdataverse-data/releases/tag/nba_stats_injury_report",
  timing_rule = "Recover RDS naive wall time with format(tz='UTC'); reinterpret America/New_York; convert to UTC. Ambiguous repeated fall-back clock hours use later UTC.",
  issuance_minutes_before_scheduled_tipoff = 120L, max_report_age_hours = 24L,
  report_choice = "Latest archive version globally at or before cutoff; no fallback to an older favorable report when game/team absent.",
  game_cohort = "Existing completed regular-season history, starting seasons 2023:2025, excluding cup_final; no outcomes used to select report.",
  forecast_games = nrow(games), snapshot_rows = nrow(snapshots), coverage_by_season = coverage_by_season,
  history_game_dates_without_any_archive_report = history_dates[!history_dates %in% report_dates],
  sources = asset_audits, official_pdf_samples = sample_audits,
  sixth_official_pdf_probe = list(url = "https://ak-static.cms.nba.com/referee/injury/Injury-Report_2026-01-15_05PM.pdf",
    http_status = 403L, interpretation = "Old filename inaccessible; no claim day/archive absent. Publisher documents 15-minute naming cadence after 2025-12-21."),
  player_identity = "Archived NBA IDs and methods are retained as retrospective provenance only. ESPN player mapping occurs at forecast time using uniquely normalized exact name/team in strictly earlier-date box histories. Target box/DNP and future roster identity never used.",
  unlisted_player_status = "unknown",
  limitations = c("Retrospective documents are not original publication-availability logs.",
    "Publisher name-to-NBA-ID joins may use later season boxes/rosters; these IDs are not predictive inputs or a verified ESPN crosswalk.",
    "Listed teams may omit healthy players; omission is not proof of available status.",
    "Five PDF content checks do not establish complete or error-free archive coverage.",
    "Source supplies no per-row original PDF URL or document hash; release-file provenance is preserved separately from sampled official PDFs.",
    "The saved CSV is only the declared 120-minute retrospective issuance tier; current Sleeper retrievals have different unknown report timing."))

# Optional metadata from the single separately authorized current-season probe.
# This never downloads a fourth source or silently makes it model-ready.
current_path <- file.path(cache_dir, "injury_report_2027.rds")
current_metadata_path <- sub("\\.rds$", ".metadata.json", current_path)
if (all(file.exists(c(current_path, current_metadata_path)))) {
  current_meta <- jsonlite::read_json(current_metadata_path, simplifyVector = TRUE)
  if (!identical(current_meta$sha256, sha256_file(current_path))) stop("Current probe cache hash mismatch")
  current <- normalize_availability_archive(readRDS(current_path), 2027L, current_meta)
  audit$current_archive_probe <- c(current_meta, list(rows = nrow(current),
    distinct_reports = length(unique(current$report_at_utc)),
    latest_report_wall_time_et = max(current$report_wall_time_et),
    latest_report_at_utc = max(current$report_at_utc),
    interpretation = "One optional current-season source probe. Retrieval is not report issue time; this asset was already over 24h behind when fetched and therefore fails current injury eligibility."))
}

# Validate the complete new output before either tracked artifact is written.
if (any(!is.na(snapshots$report_at_utc) & snapshots$report_at_utc > snapshots$forecast_cutoff_utc))
  stop("A selected report is after its forecast cutoff")
if (nrow(team_coverage) != 2L * nrow(games)) stop("Coverage must explicitly retain both teams")
csv_tmp <- tempfile("availability_normalized_", tmpdir = "data", fileext = ".csv")
json_tmp <- tempfile("availability_audit_", tmpdir = "data", fileext = ".json")
write.csv(snapshots, csv_tmp, row.names = FALSE, na = "")
audit$normalized_csv_sha256 <- sha256_file(csv_tmp)
jsonlite::write_json(audit, json_tmp, auto_unbox = TRUE, pretty = TRUE, na = "null", null = "null")
if (!file.rename(csv_tmp, "data/availability_history.csv")) stop("Unable to save normalized availability snapshots")
if (!file.rename(json_tmp, "data/availability_history_audit.json")) stop("Unable to save availability audit")
cat(sprintf("Saved %d retrospective snapshots (%d rows), fixed 120 minutes before tipoff.\n", nrow(games), nrow(snapshots)))
print(coverage_by_season)
