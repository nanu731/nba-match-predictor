# Retrospective exploratory inputs; the frozen basketball tables stay unchanged.
source("R/basketball_data.R")
args <- commandArgs(trailingOnly = TRUE)
fetch <- "--fetch" %in% args
root <- "data/cache/upset_pregame"
cache <- file.path(root, "boxes")
output <- file.path(root, "team_boxes.csv")
dir.create(cache, recursive = TRUE, showWarnings = FALSE)
read_boxes <- function(path) read.csv(path, na.strings = "", colClasses = c(
  game_id = "character", team_id = "character", opponent_id = "character",
  home_id = "character", away_id = "character"))
existing <- read_boxes("data/basketball_team_boxes.csv")

# Exercise the shared parser against a previously reconciled real game and reject a bad index.
if ("--self-check" %in% args) {
  history <- read.csv("data/history.csv", colClasses = c(game_id = "character"))
  game <- history[history$game_id == existing$game_id[1], , drop = FALSE]
  raw <- basketball_raw(game$game_id, fetch = FALSE)
  parsed <- normalize_basketball_teams(raw$payload, game)
  expected <- existing[existing$game_id == game$game_id, ]
  expected <- expected[match(parsed$team_id, expected$team_id), ]
  stopifnot(nrow(parsed) == 2L, all(parsed$points == expected$points),
    all(parsed$fg3a == expected$fg3a))
  game$home_score <- game$home_score + 1L
  stopifnot(inherits(try(normalize_basketball_teams(raw$payload, game), silent = TRUE), "try-error"))
  message("Existing-parser self-check passed")
  quit(status = 0L)
}

games <- read.csv(file.path(root, "schedule.csv"), colClasses = c(
  game_id = "character", home_id = "character", away_id = "character"))
games$neutral_site <- as.logical(games$neutral_site)
games$tipoff_utc <- format(as.POSIXct(games$tipoff_utc, format = "%Y-%m-%dT%H:%M", tz = "UTC"),
  "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
stopifnot(!anyDuplicated(games$game_id), !anyNA(games$neutral_site), !anyNA(games$tipoff_utc))
if (file.exists(output)) {
  prior <- read_boxes(output)
  existing <- rbind(existing, prior[!prior$game_id %in% existing$game_id, ])
}
needed <- games[!games$game_id %in% existing$game_id, , drop = FALSE]
results <- vector("list", nrow(needed))
if (nrow(needed)) for (start in seq.int(1L, nrow(needed), by = 2L)) {
  indices <- seq.int(start, min(start + 1L, nrow(needed)))
  results[indices] <- parallel::mclapply(indices, function(i) {
    game <- needed[i, , drop = FALSE]
    tryCatch({
      raw <- basketball_raw(game$game_id, cache_dir = cache, fetch = fetch,
        validate = function(payload) normalize_basketball_teams(payload, game))
      list(game_id = game$game_id, ready = TRUE,
        teams = normalize_basketball_teams(raw$payload, game),
        source_url = raw$source_url, retrieved_at = raw$retrieved_at)
    }, error = function(e) list(game_id = game$game_id, ready = FALSE, reason = conditionMessage(e)))
  }, mc.cores = 2L)
  if (start %% 100L == 1L || tail(indices, 1) == nrow(needed))
    message("Historical boxes ", tail(indices, 1), "/", nrow(needed), "; usable ",
      sum(vapply(results[seq_len(tail(indices, 1))], function(x) isTRUE(x$ready), logical(1))))
}
ready <- Filter(function(x) isTRUE(x$ready), results)
teams <- if (length(ready)) rbind(existing, do.call(rbind, lapply(ready, `[[`, "teams"))) else existing
teams <- teams[order(teams$game_date, teams$game_id, teams$team_id), ]
stopifnot(!anyDuplicated(paste(teams$game_id, teams$team_id)), all(table(teams$game_id) == 2L),
  all(teams$points == 2 * teams$fgm + teams$fg3m + teams$ftm),
  all(existing$game_id %in% teams$game_id))
coverage <- lapply(sort(unique(games$season)), function(season) {
  ids <- games$game_id[games$season == season]
  list(season = season, scheduled_games = length(ids),
    ready_games = sum(ids %in% teams$game_id), missing_ids = ids[!ids %in% teams$game_id])
})
audit <- list(created_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  source = "Public ESPN historical summary; existing validated team parser",
  original_team_boxes_md5 = unname(tools::md5sum("data/basketball_team_boxes.csv")),
  schedules_md5 = unname(tools::md5sum(file.path(root, "schedule.csv"))),
  seasons = coverage, failures = Filter(function(x) !isTRUE(x$ready), results),
  limitations = c("Retrospective retrieval, not verified historical arrival times",
    "Prior game dates do not establish midnight completion", "Successful cached games retained on failure"))
stage <- tempfile("team_boxes_", tmpdir = root)
write.csv(teams, stage, row.names = FALSE, na = "")
stopifnot(nrow(read_boxes(stage)) == nrow(teams))
audit$team_boxes_md5 <- unname(tools::md5sum(stage))
audit_stage <- tempfile("team_boxes_audit_", tmpdir = root)
jsonlite::write_json(audit, audit_stage, auto_unbox = TRUE, pretty = TRUE, null = "null", na = "null")
stopifnot(file.rename(stage, output))
stopifnot(file.rename(audit_stage, file.path(root, "team_boxes_audit.json")))
message("Published ", nrow(teams), " team rows; failures ", length(audit$failures))
print(coverage)
