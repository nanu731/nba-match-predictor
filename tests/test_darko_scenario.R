.libPaths(c(".R-library", .libPaths()))
source("R/darko_scenario.R")

input <- jsonlite::fromJSON("tests/darko_scenario_example.json")
near <- function(x, y) isTRUE(all.equal(x, y, tolerance = 1e-8))
result <- darko_matchup_scenario(input, .1)
stopifnot(result$ready, result$estimate$favorite == "away",
  near(result$estimate$home_win, plogis(qlogis(.55) - .1 * 11 / 3)),
  near(result$estimate$home_points, 114 - 8 / 3),
  near(result$estimate$away_points, 113),
  near(result$changes$total, -5 / 3),
  near(result$home$replacement_ratings$weighted_defense, -.5),
  near(result$home$replacement_ratings$weighted_offense, 0),
  near(sum(result$home$rotation$projected_minutes), 240))

reversed <- input
reversed$home <- input$away
reversed$away <- input$home
reversed$baseline$home_win <- 1 - input$baseline$home_win
reversed$baseline$home_points <- input$baseline$away_points
reversed$baseline$away_points <- input$baseline$home_points
swap <- darko_matchup_scenario(reversed, .1)
stopifnot(near(swap$estimate$away_win, result$estimate$home_win),
  near(swap$estimate$away_points, result$estimate$home_points),
  near(swap$changes$margin, -result$changes$margin))

unknown <- input
unknown$home$availability$players$status <- "questionable"
answer <- darko_matchup_scenario(unknown, .1)
stopifnot(!answer$ready, identical(answer$estimate, answer$baseline))
unknown$home$assume_play <- "H5"
answer <- darko_matchup_scenario(unknown, .1)
stopifnot(answer$ready, identical(answer$estimate, answer$baseline))
unknown$home$assume_play <- NULL
unknown$home$assume_sit <- "H5"
stopifnot(identical(darko_matchup_scenario(unknown, .1)$estimate, result$estimate))

already_out <- input
already_out$home$reference$minutes[c(5, 6, 7)] <- c(0, 40, 40)
already_out$home$ratings <- NULL
answer <- darko_matchup_scenario(already_out, .1)
stopifnot(answer$ready, identical(answer$estimate, answer$baseline))
returns <- already_out
returns$home$availability$players$status <- "available"
returns$home$ratings <- input$home$ratings
returns$home$projected <- input$home$reference
answer <- darko_matchup_scenario(returns, .1)
stopifnot(answer$ready, near(answer$changes$margin, -result$changes$margin),
  near(answer$changes$total, -result$changes$total))

missing <- input
missing$home$ratings$players <- missing$home$ratings$players[1:2, ]
future <- input
future$home$ratings$observed_at <- future$tipoff
unfiled <- input
unfiled$away$availability$team_listed <- FALSE
wrong_minutes <- input
wrong_minutes$away$reference$minutes[1] <- 31
for (invalid in list(missing, future, unfiled, wrong_minutes)) {
  answer <- darko_matchup_scenario(invalid, .1)
  stopifnot(!answer$ready, identical(answer$estimate, answer$baseline))
}

cat("DARKO scenarios preserve baseline safeguards, 240-minute rotations and score/win signs\n")
