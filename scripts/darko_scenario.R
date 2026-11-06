# Local scenario runner. Supply a JSON scenario and an optional directory of
# normalized player/game logs (using the existing repository filenames).
.libPaths(c(".R-library", .libPaths()))
source("R/darko_scenario.R")
args <- commandArgs(trailingOnly = TRUE)
if (!length(args) %in% c(1L, 2L)) stop("Expected one scenario JSON and optional game-log directory")
input <- jsonlite::fromJSON(args[1])
data_dir <- if (length(args) == 2L) args[2] else "data"

sides <- c("home", "away")
need_logs <- sides[vapply(input[sides], function(team) is.null(team$reference), logical(1))]
if (length(need_logs)) {
  ids <- c(game_id = "character", home_id = "character", away_id = "character")
  history <- read.csv(file.path(data_dir, "history.csv"), colClasses = ids)
  boxes <- read.csv(file.path(data_dir, "basketball_player_boxes.csv"),
    colClasses = c(ids, player_id = "character", team_id = "character"))
  date <- as.Date(darko_time(input$tipoff), tz = "America/New_York")
  if (is.na(date)) stop("Invalid tipoff")
  reference_date <- as.Date(darko_time(input$cutoff), tz = "America/New_York")
  if (is.na(reference_date)) stop("Invalid pregame cutoff")
  season <- as.integer(format(date, "%Y")) - as.integer(format(date, "%m") < "07")
  scope <- history[history$completed & history$season_type == 2 & !history$cup_final, ]
}
for (side in need_logs) {
  team <- input[[side]]
  # Explicit rosters and earlier indexed games keep trades and missing boxes visible.
  if (is.null(team$team_id) || is.null(team$roster))
    stop(side, " needs a roster and team ID or an explicit reference rotation")
  reference <- recent_rotation_minutes(boxes, as.character(team$team_id), reference_date, team$roster,
    season = season, expected_games = scope)
  if (!reference$ready) {
    input[[side]]$reference <- NULL
    input[[side]]$reference_error <- reference$reason
  } else {
    input[[side]]$reference <- reference$rotation
    input[[side]]$reference_source <- reference[c("games", "through", "provenance")]
  }
}

# This is a score-margin-to-win scale from archived development predictions.
# No injury rating is fitted and the 2025–26 final test stays out.
p <- read.csv("data/score_predictions.csv")
p <- p[p$model == "ols" & p$available & p$game_date <= "2025-04-13", ]
scale_fit <- glm(I(home_score > away_score) ~ 0 + I(home_points - away_points), data = p,
  family = binomial())
win_slope <- unname(coef(scale_fit)[1])
result <- darko_matchup_scenario(input, win_slope)
result$scenario_win_log_odds_per_margin_point <- win_slope
result$win_scale_games <- nrow(p)
result$reference_errors <- list(home = input$home$reference_error, away = input$away$reference_error)
cat(jsonlite::toJSON(result, pretty = TRUE, auto_unbox = TRUE, digits = 10, null = "null"), "\n")
