# Prepare the latest DARKO leaderboard download for the local Cloudflare importer.
.libPaths(c(".R-library", .libPaths()))
source("R/rotation.R")

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2L || !grepl("^\\d{4}-\\d{2}-\\d{2}$", args[2]))
  stop("Expected the official leaderboard CSV and the YYYY-MM-DD ratings-through date")
through <- as.Date(args[2])
now <- Sys.time()
today <- as.Date(now, tz = "America/New_York")
if (is.na(through) || through > today || today - through > 6)
  stop("The source must show an incorporated-game date in the past seven days")

ratings <- read.csv(args[1], fileEncoding = "UTF-8-BOM", check.names = FALSE, colClasses = "character")
columns <- c("Player", "NBA ID", "Team", "ODPM", "DDPM", "MPG", "Pace")
if (!all(columns %in% names(ratings)) || anyDuplicated(ratings[["NBA ID"]]) ||
    !all(grepl("^\\d+$", ratings[["NBA ID"]])))
  stop("The leaderboard is missing required columns or unique NBA IDs")
ratings <- ratings[columns]
names(ratings) <- c("name", "player_id", "team", "offense", "defense", "mpg", "pace")
numbers <- c("offense", "defense", "mpg", "pace")
ratings[numbers] <- lapply(ratings[numbers], as.numeric)
if (!all(vapply(ratings[numbers], function(x) all(is.finite(x)), logical(1))) ||
    any(ratings$mpg < 0 | ratings$mpg > 48 | ratings$pace < 70 | ratings$pace > 135))
  stop("The leaderboard has invalid player ratings, minutes, or pace")
ratings$team_key <- rotation_name(sub("^LA Clippers$", "Los Angeles Clippers", ratings$team))
ratings$player_key <- rotation_name(ratings$name)

read_feed <- function(url) jsonlite::fromJSON(url, simplifyVector = FALSE)
slate <- read_feed("https://nbapredictions.happybuddha1008.workers.dev/api/today")
if (!identical(slate$date, as.character(today)) || !identical(slate$schedule$stale, FALSE))
  stop("A fresh schedule for today is required")

team_rotation <- function(team_name, team_id, summary) {
  key <- rotation_name(sub("^LA Clippers$", "Los Angeles Clippers", team_name))
  roster <- ratings[ratings$team_key == key, ]
  team <- roster[roster$mpg > 0, ]
  if (nrow(team) < 8L || anyDuplicated(team$player_key)) stop("Incomplete or ambiguous DARKO roster for ", team_name)
  groups <- Filter(function(group) identical(as.character(group$team$id), team_id), summary$injuries)
  if (length(groups) > 1L) stop("Duplicate ESPN injury groups for ", team_name)
  outs <- if (length(groups)) Filter(function(row) identical(row$status, "Out"), groups[[1]]$injuries) else list()
  if (length(outs)) {
    out_names <- vapply(outs, function(row) rotation_value(row$athlete$displayName), character(1))
    keys <- rotation_name(out_names)
    if (anyNA(keys) || any(!keys %in% roster$player_key))
      stop("Unmatched ESPN Out listing for ", team_name, " (",
        paste(out_names[is.na(keys) | !keys %in% roster$player_key], collapse = ", "), ")")
    team <- team[!team$player_key %in% keys, ]
  }
  team <- head(team[order(-team$mpg, team$player_id), ], 10)
  if (nrow(team) < 8L) stop("Fewer than eight rated available players for ", team_name)
  # The highest projected workloads lead the rotation, including reserve call-ups.
  cap <- 42
  multiplier <- uniroot(function(scale) sum(pmin(cap, scale * team$mpg)) - 240,
    c(0, cap / min(team$mpg)), tol = 1e-10)$root
  team$minutes <- pmin(cap, multiplier * team$mpg)
  team
}

prepare_game <- function(game) {
  url <- paste0("https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=", game$game_id)
  summary <- read_feed(url)
  competition <- summary$header$competitions[[1]]
  team_ids <- vapply(competition$competitors, function(team) as.character(team$id), character(1))
  if (!identical(as.character(summary$header$id), game$game_id) ||
      !setequal(team_ids, c(game$home_id, game$away_id)) ||
      !identical(competition$status$type$name, "STATUS_SCHEDULED") ||
      !"injuries" %in% names(summary) || !is.list(summary$injuries))
    stop("ESPN did not confirm the scheduled matchup and injury list")
  home <- team_rotation(game$home_team, game$home_id, summary)
  away <- team_rotation(game$away_team, game$away_id, summary)
  if (as.POSIXct(game$tipoff_utc, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC") <= Sys.time())
    stop("Tipoff passed while preparing the rotation")
  possessions <- mean(c(weighted.mean(home$pace, home$minutes), weighted.mean(away$pace, away$minutes)))
  fields <- c("player_id", "minutes", "offense", "defense")
  list(game_id = game$game_id, home_id = game$home_id, away_id = game$away_id,
    possessions = possessions, home = home[fields], away = away[fields])
}

games <- Filter(function(game) identical(game$status, "STATUS_SCHEDULED") &&
  isFALSE(game$completed) && game$season_type == 2 && isFALSE(game$cup_final) &&
  as.POSIXct(game$tipoff_utc, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC") > now, slate$schedule$data)
eligible <- lapply(games, function(game) tryCatch(prepare_game(game), error = function(error) {
  message(game$away_team, " at ", game$home_team, ": ", conditionMessage(error))
  NULL
}))
ready <- Filter(Negate(is.null), eligible)
finished <- Sys.time()
message(length(ready), " of ", length(games), " pregame matchups prepared")
if (!length(ready)) stop("No matchup had verified inputs")
cat(jsonlite::toJSON(list(source = "DARKO", date = as.character(today),
  ratings_through = as.character(through), ratings_as_of = paste0(through, "T00:00:00Z"),
  rotation_as_of = format(finished, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), games = ready),
  auto_unbox = TRUE, digits = 12), "\n")
