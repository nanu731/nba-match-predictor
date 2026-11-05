source("R/store.R")
source("R/sleeper.R")

player <- function(id, status = NULL, team = "BOS") list(player_id = id, sport = "nba",
  full_name = paste("Fixture", id), team = team, injury_status = status,
  injury_body_part = "Ankle", news_updated = 1793822400000)
payload <- list(`1` = player("1", "Out"), `2` = player("2", "DTD"),
  `3` = player("3"), `4` = player("4", "Future unknown label", "OTHER"),
  BOS = list(player_id = "BOS", sport = "nba", position = "DEF"))
rows <- normalize_sleeper_players(payload)
stopifnot(identical(rows$reported_status, c("Out", "DTD", NA_character_, "Future unknown label")),
  identical(rows$normalized_status, c("out", "uncertain", "unknown", "unknown")),
  all(is.na(rows$reported_at)), all(!is.na(rows$news_updated_at)),
  nrow(rows) == 4L, all(is.na(rows$espn_id)), rows$team_id[1] == "2", is.na(rows$team_id[4]),
  !rows$reported_status_available[3], rows$status[3] == "Unknown (no injury status supplied)")
bad <- payload; bad[["1"]]$player_id <- "2"
stopifnot(inherits(try(normalize_sleeper_players(bad), silent = TRUE), "try-error"),
  inherits(try(normalize_sleeper_players(list()), silent = TRUE), "try-error"))
contradiction <- payload
contradiction[["1"]]$injury_notes <- "Available tonight"
contradiction <- normalize_sleeper_players(contradiction)
stopifnot(contradiction$comment_conflict[1], contradiction$reported_status[1] == "Out",
  contradiction$normalized_status[1] == "unknown")

local({
  path <- tempfile(fileext = ".sqlite")
  on.exit(unlink(path))
  calls <- 0L
  fetch <- function() { calls <<- calls + 1L; rows }
  first <- load_sleeper_players(path = path, fetch = fetch)
  again <- load_sleeper_players(force = TRUE, path = path, fetch = fetch)
  stopifnot(calls == 1L, identical(first$data, again$data), !again$stale)
  connection <- store_connect(path)
  DBI::dbExecute(connection, "UPDATE feeds SET attempted_at = '2000-01-01T00:00:00Z' WHERE key = 'sleeper_players'")
  failed <- load_sleeper_players(path = path, fetch = function() { calls <<- calls + 1L; stop("fixture offline") })
  blocked <- load_sleeper_players(force = TRUE, path = path, fetch = fetch)
  stopifnot(calls == 2L, failed$stale, blocked$stale, identical(first$data, failed$data),
    identical(failed$retrieved_at, first$retrieved_at), grepl("fixture offline", blocked$error))
  archive <- DBI::dbGetQuery(connection, "SELECT * FROM feeds WHERE key LIKE 'sleeper_snapshot:%'")
  stopifnot(nrow(archive) == 1L,
    identical(jsonlite::fromJSON(archive$payload)$reported_status, first$data$reported_status))
  DBI::dbDisconnect(connection)
})
local({
  path <- tempfile(fileext = ".sqlite"); on.exit(unlink(path))
  calls <- 0L
  fetch <- function() {
    calls <<- calls + 1L
    concurrent <- load_sleeper_players(path = path, fetch = function() { calls <<- calls + 1L; rows })
    stopifnot(concurrent$stale, is.null(concurrent$data))
    rows
  }
  result <- load_sleeper_players(path = path, fetch = fetch)
  stopifnot(calls == 1L, !result$stale, nrow(result$data) == 4L)
})
cat("PASS: Sleeper preserves statuses, unknowns and timestamp meanings; manual refresh/failures respect daily limit and snapshots survive\n")
