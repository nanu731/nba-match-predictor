source("R/data.R")
cache_only <- "--cached" %in% commandArgs(trailingOnly = TRUE)
if (!cache_only) dir.create("data/cache", recursive = TRUE, showWarnings = FALSE)
obtained <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
# Write beside the destination, then rename, so a failed run preserves good files.
save_json <- function(value, path) {
  if (cache_only) stop("Cached auditing cannot write files")
  temporary <- tempfile(tmpdir = dirname(path))
  on.exit(unlink(temporary))
  jsonlite::write_json(value, temporary, auto_unbox = TRUE, pretty = TRUE, null = "null")
  if (!file.rename(temporary, path)) stop("Could not publish ", path)
}
all_games <- list(); months <- list(); failures <- character(); excluded <- character()
staged <- list()
for (start_year in 2023:2025) {
  for (month in format(seq(as.Date(paste0(start_year, "-10-01")),
                          as.Date(paste0(start_year + 1L, "-04-01")), by = "month"), "%Y%m")) {
    path <- paste0("data/cache/espn_", month, ".json")
    result <- tryCatch({
      payload <- if (cache_only) {
        if (!file.exists(path)) stop("Missing cached month: ", month)
        jsonlite::read_json(path)
      } else fetch_espn("scoreboard", list(dates = month, limit = 1000))
      games <- espn_games(payload)
      if (!nrow(games) || nrow(games) >= 1000L) stop("Empty or possibly truncated month")
      # Keep source events, without current team aggregates/leaders or tracking links.
      clean <- lapply(payload$events, function(e) {
        e$links <- NULL
        e$competitions <- lapply(e$competitions, function(c) {
          c$competitors <- lapply(c$competitors, function(t) {
            t$statistics <- t$leaders <- t$records <- t$links <- NULL
            t$team <- t$team[intersect(names(t$team), c("id", "displayName", "abbreviation"))]
            t
          })
          c$leaders <- c$headlines <- c$highlights <- NULL
          c
        })
        e
      })
      staged[[path]] <- list(obtained_at = if (cache_only) payload$obtained_at else obtained(),
        query = list(dates = month, limit = 1000), events = clean)
      list(games = games, cached = cache_only, payload = payload)
    }, error = function(e) {
      failures <<- c(failures, paste(month, conditionMessage(e)))
      if (!file.exists(path)) return(NULL)
      tryCatch({
        payload <- jsonlite::read_json(path)
        list(games = espn_games(payload), cached = TRUE, payload = payload)
      }, error = function(cache_error) {
        failures <<- c(failures, paste(month, "cache:", conditionMessage(cache_error)))
        NULL
      })
    })
    if (is.null(result)) next
    games <- result$games
    excluded <- c(excluded, games$game_id[games$cup_final])
    months[[month]] <- list(rows = nrow(games), used_cache = result$cached,
      first_date = min(games$game_date), last_date = max(games$game_date))
    all_games[[month]] <- games
    message(month, ": ", nrow(games), " source events")
  }
}
fail_refresh <- function(reason, audit = list()) {
  audit$failure_reason <- reason
  audit$failed_at <- obtained()
  audit$failures <- failures
  if (!cache_only) save_json(audit, "data/source_audit_failure.json")
  stop(reason, "; existing history, snapshots and successful audit preserved")
}
if (!length(all_games)) fail_refresh("No historical data retrieved")
games <- do.call(rbind, all_games)
duplicates <- unique(games$game_id[duplicated(games$game_id)])
games <- games[!duplicated(games$game_id), ]
games <- games[games$completed & games$status == "STATUS_FINAL" & games$season_type == 2L &
  games$season %in% 2023:2025 & games$home_id %in% as.character(1:30) &
  games$away_id %in% as.character(1:30) & !games$cup_final, ]
if (!nrow(games) || anyNA(games[c("home_score", "away_score")]) ||
    any(games$home_score <= 0 | games$away_score <= 0 | games$home_score == games$away_score)) {
  fail_refresh("Invalid completed scores")
}
seasons <- lapply(2023:2025, function(year) {
  subset <- games[games$season == year, ]
  appearances <- table(c(subset$home_id, subset$away_id))
  list(season = year, games = nrow(subset), teams = length(appearances),
    team_games = as.list(appearances), first_date = if(nrow(subset)) min(subset$game_date) else NA,
    last_date = if(nrow(subset)) max(subset$game_date) else NA,
    count_checks_pass = nrow(subset) == 1230L && length(appearances) == 30L && all(appearances == 82L))
})
valid <- length(months) == 21L && !length(failures) && all(vapply(seasons, function(x) x$count_checks_pass, logical(1)))
audit <- list(obtained_at = obtained(), source = "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard",
  months = months, seasons = seasons, duplicate_ids = duplicates, failures = failures,
  excluded_cup_final_ids = excluded,
  count_checks_pass = valid, completeness = "Count and team-appearance checks only; no independent game-by-game reconciliation",
  injuries = list(availability = "structured_current_feed_verified", endpoint = "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/injuries",
    reason = "Current team/player status and report dates available; no historical snapshots. Missing player data remains unknown, never healthy"),
  limitations = c("Undocumented ESPN API", "No historical aggregate statistics used", "NBA Cup final must be excluded; unexpected extra games block publication"))
if (!valid) fail_refresh(if (cache_only) "Cached history audit failed" else
  "History audit failed; see data/source_audit_failure.json", audit)
games <- games[order(games$tipoff_utc, games$game_id), ]
# Current display identity must not change the frozen historical experiment schema.
display_fields <- c("home_abbreviation", "away_abbreviation", "home_color", "away_color", "home_logo", "away_logo")
games <- games[, setdiff(names(games), display_fields), drop = FALSE]
csv_lines <- character()
connection <- textConnection("csv_lines", "w", local = TRUE)
write.csv(games, connection, row.names = FALSE, na = "")
close(connection)
if (file.exists("data/history.csv") && !identical(csv_lines, readLines("data/history.csv")))
  fail_refresh("Refreshed history differs from frozen history", audit)
if (cache_only) {
  for (season in seasons) message("Season ", season$season, ": ", season$games,
    " games; 30 teams with 82 appearances each")
  message("Cached audit passed: ", nrow(games), " games; no files written")
} else {
if (!file.exists("data/history.csv")) {
  temporary <- tempfile(tmpdir = "data")
  writeLines(csv_lines, temporary)
  if (!file.rename(temporary, "data/history.csv")) stop("Could not publish history")
}
# Existing snapshots are immutable; only publish new months after the whole audit passes.
for (path in names(staged)) if (!file.exists(path)) save_json(staged[[path]], path)
save_json(audit, "data/source_audit.json")
message("Published ", nrow(games), " audited games")
}
