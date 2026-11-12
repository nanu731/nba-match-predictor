source("scripts/prepare_darko_slate.R")

# Synthetic leaderboard and feeds only; no network or real forecast is used.
now <- as.POSIXct("2026-11-07 15:00:00", tz = "UTC")
csv <- tempfile(fileext = ".csv")
players <- data.frame(Player = paste0("Fixture Player ", 1:16), `NBA ID` = as.character(1:16),
  Team = rep(c("Boston Celtics", "Chicago Bulls"), each = 8), ODPM = 1, DDPM = -0.5,
  MPG = 30, Pace = 100, check.names = FALSE)
write.csv(players, csv, row.names = FALSE)
metadata <- tempfile(fileext = ".json")
info <- list(ratings_through = "2026-11-06", acquired_at = "2026-11-07T14:00:00.000Z",
             sha256 = digest::digest(file = csv, algo = "sha256"))
jsonlite::write_json(info, metadata, auto_unbox = TRUE)
empty_feed <- function(url) list(date = "2026-11-07", schedule = list(stale = FALSE, data = list()))
empty <- prepare_darko_slate(csv, metadata, read_feed = empty_feed, clock = function() now)
stopifnot(empty$source == "DARKO", empty$date == "2026-11-07", length(empty$games) == 0L,
          empty$ratings_through == info$ratings_through, empty$acquired_at == info$acquired_at,
          empty$sha256 == info$sha256, empty$coverage$scheduled == 0L)
encoded <- jsonlite::fromJSON(jsonlite::toJSON(empty, auto_unbox = TRUE), simplifyVector = FALSE)
stopifnot(is.list(encoded$games), length(encoded$games) == 0L)
cat("PASS: verified empty slate succeeds with unchanged source/date metadata and games array\n")

game <- function(id) list(game_id = id, home_id = "2", away_id = "4", home_team = "Boston Celtics",
  away_team = "Chicago Bulls", tipoff_utc = "2026-11-07T17:00:00Z", status = "STATUS_SCHEDULED",
  completed = FALSE, season_type = 2L, cup_final = FALSE)
summary <- function(id) list(header = list(id = id, competitions = list(list(
  date = "2026-11-07T17:00Z", status = list(type = list(name = "STATUS_SCHEDULED")),
  competitors = list(list(id = "2", homeAway = "home"), list(id = "4", homeAway = "away"))))), injuries = list())
partial_feed <- function(url) {
  if (grepl("/api/today$", url)) return(list(date = "2026-11-07",
    schedule = list(stale = FALSE, data = list(game("101"), game("102")))))
  summary(if (grepl("101$", url)) "101" else "wrong-id")
}
partial <- suppressMessages(prepare_darko_slate(csv, metadata, partial_feed, function() now))
stopifnot(partial$coverage$scheduled == 2L, partial$coverage$prepared == 1L,
          identical(partial$coverage$failed_game_ids, list("102")), length(partial$games) == 1L,
          partial$games[[1]]$game_id == "101", partial$games[[1]]$possessions == 100,
          all(abs(partial$games[[1]]$home$minutes - 30) < 1e-9),
          abs(sum(partial$games[[1]]$home$minutes) - 240) < 1e-9,
          all(partial$games[[1]]$home$offense == 1), all(partial$games[[1]]$home$defense == -0.5))
failed_feed <- function(url) {
  if (grepl("/api/today$", url)) return(list(date = "2026-11-07",
    schedule = list(stale = FALSE, data = list(game("102")))))
  summary("wrong-id")
}
stopifnot(inherits(try(suppressMessages(prepare_darko_slate(csv, metadata, failed_feed, function() now)), silent = TRUE), "try-error"))
cat("PASS: partial slate reports failed IDs, zero-of-positive fails, and rating/minute formulas are unchanged\n")

snapshot_path <- tempfile()
jsonlite::write_json(partial$rating_snapshot, snapshot_path, auto_unbox = TRUE, digits = 12)
reused <- suppressMessages(prepare_darko_slate(snapshot_path, read_feed = partial_feed, clock = function() now))
stopifnot(identical(reused$games, partial$games), reused$sha256 == info$sha256,
          reused$acquired_at == info$acquired_at,
          identical(names(reused$rating_snapshot$players), c("name","player_id","team","offense","defense","mpg","pace")))
legacy <- suppressMessages(prepare_darko_slate(csv, "2026-11-06", empty_feed, function() now))
stopifnot(legacy$ratings_through == "2026-11-06", length(legacy$games) == 0L)
cat("PASS: private normalized snapshot reuses identical rotations; original CSV/date mode still works\n")

reject_metadata <- function(change) {
  altered <- modifyList(info, change)
  jsonlite::write_json(altered, metadata, auto_unbox = TRUE)
  inherits(try(suppressMessages(prepare_darko_slate(csv, metadata, empty_feed, function() now)), silent = TRUE), "try-error")
}
stopifnot(reject_metadata(list(acquired_at = "2026-11-07T15:00:01Z")),
          reject_metadata(list(acquired_at = "2026-11-05T14:00:00Z")),
          reject_metadata(list(sha256 = paste(rep("0",64),collapse=""))),
          reject_metadata(list(ratings_through = "2026-11-08")),
          reject_metadata(list(source = "Other source")),
          reject_metadata(list(acquired_at = "not-a-time")))
stopifnot(inherits(try(prepare_darko_slate(csv,"2026-02-31",empty_feed,function() now),silent=TRUE),"try-error"))
cat("PASS: source/hash/date/acquisition metadata rejects future, inconsistent and malformed observations\n")

bad_csv <- tempfile(fileext = ".csv")
for (field in c("ODPM", "DDPM", "Player", "NBA ID", "Team")) {
  bad <- players
  bad[[field]][1] <- switch(field, ODPM = 30.01, DDPM = -30.01, Player = "!!!", `NBA ID` = "0", Team = "")
  write.csv(bad,bad_csv,row.names=FALSE)
  stopifnot(inherits(try(prepare_darko_slate(bad_csv,"2026-11-06",empty_feed,function() now),silent=TRUE),"try-error"))
}
bad <- players; bad$ODPM[1] <- Inf; write.csv(bad,bad_csv,row.names=FALSE)
stopifnot(inherits(try(prepare_darko_slate(bad_csv,"2026-11-06",empty_feed,function() now),silent=TRUE),"try-error"))
cat("PASS: nonfinite/out-of-range ratings and invalid player/roster identities fail before preparation\n")

# Preserve source missingness while assuming zero minutes in the rotation.
unprojected <- players[1, ]; unprojected$Player <- "Unprojected Player"
unprojected$`NBA ID` <- "99"; unprojected$MPG <- "—"
with_missing <- rbind(players, unprojected)
write.csv(with_missing, bad_csv, row.names = FALSE)
missing <- prepare_darko_slate(bad_csv, "2026-11-06", empty_feed, function() now)
stopifnot(is.na(missing$rating_snapshot$players$mpg[17]))
jsonlite::write_json(missing$rating_snapshot, snapshot_path, auto_unbox=TRUE, na="null")
roundtrip <- prepare_darko_slate(snapshot_path, read_feed=empty_feed, clock=function() now)
stopifnot(is.na(roundtrip$rating_snapshot$players$mpg[17]))
withheld <- suppressMessages(prepare_darko_slate(bad_csv,"2026-11-06",partial_feed,function() now))
stopifnot(identical(withheld$games,partial$games), withheld$minute_policy=="dash-zero-v1", !"99" %in% withheld$games[[1]]$home$player_id)
out_feed <- function(url) {
  x <- partial_feed(url)
  if (!grepl("/api/today$",url)) x$injuries <- list(list(team=list(id="2"),
    injuries=list(list(status="Out",athlete=list(displayName="Unprojected Player")))))
  x
}
with_out <- suppressMessages(prepare_darko_slate(bad_csv,"2026-11-06",out_feed,function() now))
stopifnot(identical(with_out$games,partial$games))
with_missing$Team[17] <- "Detroit Pistons"
write.csv(with_missing,bad_csv,row.names=FALSE)
unaffected <- suppressMessages(prepare_darko_slate(bad_csv,"2026-11-06",partial_feed,function() now))
stopifnot(identical(unaffected$games,partial$games))
for (value in c("garbage", "", "Inf", "49", "-1")) {
  with_missing$MPG[17] <- value
  write.csv(with_missing,bad_csv,row.names=FALSE)
  stopifnot(inherits(try(prepare_darko_slate(bad_csv,"2026-11-06",empty_feed,function() now),silent=TRUE),"try-error"))
}
cat("PASS: missing MPG survives cache roundtrip, assumes zero for unprojected players, allows verified Out/unaffected teams, rejects malformed workloads\n")
