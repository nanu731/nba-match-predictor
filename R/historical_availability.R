# Historical reports are retrospective documents, not a contemporaneous feed log.
# Provider NBA IDs remain separate from ESPN IDs inferred from earlier box scores.
availability_utc <- function(x) {
  as.POSIXct(x, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
}

availability_team_code <- function(x) {
  teams <- c("Atlanta Hawks"="ATL", "Boston Celtics"="BOS", "Brooklyn Nets"="BKN",
    "Charlotte Hornets"="CHA", "Chicago Bulls"="CHI", "Cleveland Cavaliers"="CLE",
    "Dallas Mavericks"="DAL", "Denver Nuggets"="DEN", "Detroit Pistons"="DET",
    "Golden State Warriors"="GSW", "Houston Rockets"="HOU", "Indiana Pacers"="IND",
    "LA Clippers"="LAC", "Los Angeles Clippers"="LAC", "Los Angeles Lakers"="LAL",
    "Memphis Grizzlies"="MEM", "Miami Heat"="MIA", "Milwaukee Bucks"="MIL",
    "Minnesota Timberwolves"="MIN", "New Orleans Pelicans"="NOP", "New York Knicks"="NYK",
    "Oklahoma City Thunder"="OKC", "Orlando Magic"="ORL", "Philadelphia 76ers"="PHI",
    "Phoenix Suns"="PHX", "Portland Trail Blazers"="POR", "Sacramento Kings"="SAC",
    "San Antonio Spurs"="SAS", "Toronto Raptors"="TOR", "Utah Jazz"="UTA", "Washington Wizards"="WAS")
  unname(teams[as.character(x)])
}

availability_name <- function(x, surname_first = FALSE) {
  if (surname_first) x <- vapply(strsplit(as.character(x), ",", fixed = TRUE), function(z) {
    if (length(z) == 2L) paste(trimws(z[2]), trimws(z[1])) else paste(z, collapse = " ")
  }, character(1))
  # Transliteration handles accents; aliases or initials are never guessed.
  x <- iconv(x, from = "UTF-8", to = "ASCII//TRANSLIT")
  tolower(gsub("[^[:alnum:]]", "", x))
}

normalize_availability_archive <- function(x, ending_season, source) {
  x <- as.data.frame(x)
  required <- c("season", "report_datetime", "game_date", "report_matchup", "team",
    "report_player_name", "current_status", "reason", "game_id", "team_id", "person_id", "match_method")
  if (!all(required %in% names(x)) || !nrow(x)) stop("Incomplete historical availability archive")
  if (anyNA(x$season) || any(x$season != ending_season)) stop("Archive season stamp mismatch")
  if (!inherits(x$report_datetime, "POSIXct")) stop("Unexpected report timestamp representation")
  # The RDS stores Eastern *wall times* as naive epochs. Treating those epochs as
  # UTC would admit a report four or five hours too early (verified against PDFs).
  wall <- format(x$report_datetime, "%Y-%m-%d %H:%M:%S", tz = "UTC")
  eastern <- as.POSIXct(wall, format = "%Y-%m-%d %H:%M:%S", tz = "America/New_York")
  if (anyNA(eastern) || any(format(eastern, "%Y-%m-%d %H:%M:%S", tz = "America/New_York") != wall))
    stop("Invalid or nonexistent Eastern report timestamp")
  # A repeated fall-back wall hour has two instants. Use the later one so the
  # archive can never enter a forecast one hour before its possible issue time.
  later_same <- format(eastern + 3600, "%Y-%m-%d %H:%M:%S", tz = "America/New_York") == wall
  earlier_same <- format(eastern - 3600, "%Y-%m-%d %H:%M:%S", tz = "America/New_York") == wall
  eastern[later_same] <- eastern[later_same] + 3600
  dates <- as.Date(x$game_date)
  if (anyNA(dates) || any(dates < as.Date(paste0(ending_season - 1L, "-07-01"))) ||
      any(dates > as.Date(paste0(ending_season, "-09-30")))) stop("Game date outside archive season")
  report_dates <- as.Date(substr(wall, 1, 10))
  if (any(dates < report_dates - 3L | dates > report_dates + 7L)) stop("Anomalous report/game date separation")
  ids <- function(v) {
    v <- as.character(v)
    if (any(!is.na(v) & (!grepl("^[0-9]+$", v) | suppressWarnings(as.numeric(v)) <= 0)))
      stop("Invalid archived identifier")
    v
  }
  named <- !is.na(x$report_player_name) & nzchar(trimws(x$report_player_name))
  not_submitted <- !is.na(x$reason) & x$reason == "NOT YET SUBMITTED"
  if (any(!named & !not_submitted) || any(named & !x$current_status %in%
      c("Available", "Probable", "Questionable", "Doubtful", "Out"))) stop("Invalid availability row/status")
  if (any(!is.na(x$match_method) & !x$match_method %in% c("exact", "family", "league", "roster")))
    stop("Unknown archived identity matching method")
  if (any(named & (is.na(x$person_id) != is.na(x$match_method))))
    stop("Archived player ID lacks consistent matching provenance")
  out <- data.frame(archive_season = as.integer(x$season), report_wall_time_et = wall,
    report_at_utc = format(eastern, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
    ambiguous_eastern_clock = later_same | earlier_same,
    game_date = as.character(dates), matchup = as.character(x$report_matchup),
    team_name = as.character(x$team), team_code = availability_team_code(x$team),
    report_player_name = as.character(x$report_player_name), status = as.character(x$current_status),
    reason = as.character(x$reason), archived_nba_game_id = ids(x$game_id),
    archived_nba_team_id = ids(x$team_id), archived_nba_person_id = ids(x$person_id),
    archived_match_method = as.character(x$match_method), source_url = source$source_url,
    source_sha256 = source$sha256, source_retrieved_at_utc = source$retrieved_at_utc,
    stringsAsFactors = FALSE)
  out
}

index_availability_archive <- function(archive) {
  attr(archive, "report_times") <- sort(unique(archive$report_at_utc))
  key <- paste(archive$report_at_utc, archive$game_date, archive$matchup, sep = "|")
  attr(archive, "report_index") <- split(seq_len(nrow(archive)), key)
  archive
}

availability_map_earlier_players <- function(rows, game, players) {
  rows$espn_player_id <- NA_character_
  rows$player_mapping <- ifelse(is.na(rows$report_player_name), "not_a_player", "unavailable")
  if (is.null(players) || !nrow(players)) return(rows)
  required <- c("game_date", "team_id", "player_id", "name")
  if (!all(required %in% names(players))) stop("Earlier player history lacks identity columns")
  # Target-game rows (including actual DNP/roster) cannot establish a mapping.
  identities <- attr(players, "availability_identity_rows")
  if (is.null(identities)) identities <- players
  earlier <- identities[!is.na(identities$game_date) & as.character(identities$game_date) < as.character(game$game_date), required]
  earlier <- earlier[!is.na(earlier$player_id) & !is.na(earlier$team_id) & !is.na(earlier$name) &
    grepl("^[1-9][0-9]*$", earlier$player_id), ]
  earlier$key <- availability_name(earlier$name)
  for (i in which(!is.na(rows$report_player_name))) {
    key <- availability_name(rows$report_player_name[i], surname_first = TRUE)
    hits <- unique(as.character(earlier$player_id[!is.na(earlier$key) & earlier$key == key &
      as.character(earlier$team_id) == as.character(rows$espn_team_id[i])]))
    if (length(hits) == 1L) {
      rows$espn_player_id[i] <- hits
      rows$player_mapping[i] <- "unique_exact_normalized_name_and_team_in_earlier_boxes"
    } else if (length(hits) > 1L) rows$player_mapping[i] <- "ambiguous_earlier_identity"
  }
  rows
}

index_availability_players <- function(players) {
  required <- c("game_date", "team_id", "player_id", "name")
  if (!all(required %in% names(players))) return(players)
  identities <- players[order(as.character(players$game_date)), required]
  attr(identities, "availability_identity_rows") <- NULL
  key <- paste(identities$team_id, identities$player_id, availability_name(identities$name), sep = "|")
  # The first observed date for a name/team/ID is sufficient for the strict
  # earlier-date identity lookup, without repeatedly scanning all box rows.
  attr(players, "availability_identity_rows") <- identities[!duplicated(key), ]
  players
}

availability_for_game <- function(archive, game, players = NULL, cutoff_minutes = 120,
                                  max_report_age_hours = 24) {
  if (nrow(game) != 1L || !all(c("game_id", "game_date", "tipoff_utc", "home_id", "away_id",
      "home_team", "away_team", "season") %in% names(game))) stop("Supply one scheduled history game")
  if (length(cutoff_minutes) != 1L || !is.finite(cutoff_minutes) || cutoff_minutes <= 0 ||
      length(max_report_age_hours) != 1L || !is.finite(max_report_age_hours) || max_report_age_hours <= 0)
    stop("Cutoff and maximum report age must be positive")
  tip <- availability_utc(game$tipoff_utc)
  if (is.na(tip)) stop("Invalid scheduled tipoff")
  cutoff <- tip - cutoff_minutes * 60
  cutoff_text <- format(cutoff, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  if ("forecast_game_id" %in% names(archive)) {
    rows <- archive[archive$forecast_game_id == as.character(game$game_id), , drop = FALSE]
    if (!nrow(rows)) stop("Game absent from saved availability cohort")
    if (any(rows$forecast_cutoff_utc != cutoff_text) || any(rows$max_report_age_hours != max_report_age_hours) ||
        any(rows$forecast_game_date != as.character(game$game_date)) ||
        any(rows$scheduled_tipoff_utc != as.character(game$tipoff_utc))) stop("Saved availability cutoff/schedule mismatch; rebuild from archive")
    if (any(!is.na(rows$report_at_utc) & rows$report_at_utc > cutoff_text)) stop("Saved report is after cutoff")
    report_at <- unique(rows$report_at_utc[!is.na(rows$report_at_utc)])
  } else {
    if (is.null(attr(archive, "report_index"))) archive <- index_availability_archive(archive)
    times <- attr(archive, "report_times")
    eligible <- times[times <= cutoff_text]
    report_at <- if (length(eligible)) tail(eligible, 1L) else character()
    teams <- data.frame(team_name = c(as.character(game$home_team), as.character(game$away_team)),
      espn_team_id = c(as.character(game$home_id), as.character(game$away_id)), stringsAsFactors = FALSE)
    teams$team_code <- availability_team_code(teams$team_name)
    if (anyNA(teams$team_code)) stop("Unknown schedule team")
    matchup <- paste0(teams$team_code[2], "@", teams$team_code[1])
    idx <- if (length(report_at)) attr(archive, "report_index")[[paste(report_at, game$game_date, matchup, sep = "|")]] else NULL
    selected <- archive[if (is.null(idx)) integer() else idx, , drop = FALSE]
    rows_list <- vector("list", 2L)
    for (i in seq_len(2L)) {
      r <- selected[!is.na(selected$team_code) & selected$team_code == teams$team_code[i], , drop = FALSE]
      state <- if (!length(report_at)) "missing_report" else if (as.numeric(difftime(cutoff,
        availability_utc(report_at), units = "hours")) > max_report_age_hours) "stale_report" else if (!nrow(selected))
        "game_missing_from_report" else if (!nrow(r)) "team_missing_from_report" else if
        (any(r$reason == "NOT YET SUBMITTED", na.rm = TRUE)) "not_yet_submitted" else "listed"
      key <- paste(r$report_player_name, sep = "|")
      if (anyDuplicated(key)) state <- "ambiguous_duplicate_player"
      if (!nrow(r)) {
        r <- archive[NA_integer_, , drop = FALSE]
        r$team_name <- teams$team_name[i]; r$team_code <- teams$team_code[i]
        r$game_date <- as.character(game$game_date); r$matchup <- matchup
        if (length(report_at)) {
          provenance <- archive[match(report_at, archive$report_at_utc), ]
          cols <- c("archive_season", "report_wall_time_et", "report_at_utc", "ambiguous_eastern_clock",
            "source_url", "source_sha256", "source_retrieved_at_utc")
          r[cols] <- provenance[cols]
        }
      }
      r$espn_team_id <- teams$espn_team_id[i]
      r$coverage_state <- state
      r$forecast_game_id <- as.character(game$game_id)
      r$forecast_game_date <- as.character(game$game_date)
      r$scheduled_tipoff_utc <- as.character(game$tipoff_utc)
      r$forecast_cutoff_utc <- cutoff_text
      r$max_report_age_hours <- max_report_age_hours
      rows_list[[i]] <- r
    }
    rows <- do.call(rbind, rows_list)
  }
  rows <- availability_map_earlier_players(rows, game, players)
  teams <- unique(rows[c("espn_team_id", "team_code", "coverage_state")])
  list(rows = rows, teams = teams, report_at_utc = if (length(report_at)) report_at else NA_character_,
    cutoff_utc = cutoff_text, coverage_ready = all(teams$coverage_state == "listed"),
    player_mapping_ready = all(teams$coverage_state == "listed") &&
      all(!is.na(rows$espn_player_id[!is.na(rows$report_player_name)])),
    retrospective = TRUE, unlisted_player_status = "unknown",
    limitation = "Archived report time is not independently logged original publication availability; source IDs are retrospective mappings, not a verified NBA-to-ESPN crosswalk.")
}

read_availability_history <- function(path = "data/availability_history.csv",
                                      audit_path = sub("\\.csv$", "_audit.json", path)) {
  if (!file.exists(path) || !file.exists(audit_path)) stop("Availability snapshot or source audit missing")
  audit <- jsonlite::read_json(audit_path, simplifyVector = TRUE)
  hash <- system2("shasum", c("-a", "256", shQuote(path)), stdout = TRUE)
  if (!length(hash) || !identical(substr(hash[1], 1, 64), audit$normalized_csv_sha256))
    stop("Availability snapshot hash differs from its audit")
  x <- read.csv(path, colClasses = "character", na.strings = "", check.names = FALSE)
  required <- c("forecast_game_id", "forecast_game_date", "forecast_cutoff_utc", "report_at_utc",
    "scheduled_tipoff_utc", "max_report_age_hours", "espn_team_id", "team_code", "report_player_name",
    "status", "reason", "coverage_state", "source_sha256")
  if (!all(required %in% names(x)) || nrow(x) != audit$snapshot_rows ||
      any(!is.na(x$report_at_utc) & x$report_at_utc > x$forecast_cutoff_utc))
    stop("Invalid audited availability snapshot")
  x
}
