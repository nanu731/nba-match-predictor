source("R/basketball_features.R")

stopifnot("rest_diff" %in% basketball_margin_feature_names,
          !"rest_days_diff" %in% basketball_margin_feature_names,
          "rest_days_mean" %in% basketball_total_feature_names,
          !anyDuplicated(basketball_margin_feature_names),
          !anyDuplicated(basketball_total_feature_names))
cat("PASS: signed model vector has one rest term; symmetric total rest remains\n")

# Invented boxes for hand-worked arithmetic only, never experimental results.
basketball_fixture <- function(n = 7L) {
  split_counts <- function(total) rep(floor(total / 5), 5) + as.integer(seq_len(5) <= total %% 5)
  games <- data.frame(game_id = paste0("g", seq_len(n)),
    game_date = as.Date("2023-10-01") + seq_len(n) - 1L,
    home_id = "A", away_id = "B", home_score = 100, away_score = 90,
    completed = TRUE, season = 2023L, season_type = 2L, cup_final = FALSE,
    neutral_site = FALSE, venue_id = "observed-arena", venue_latitude = 0, venue_longitude = 0)
  teams <- do.call(rbind, lapply(seq_len(n), function(i) data.frame(
    game_id = games$game_id[i], game_date = games$game_date[i], season = 2023L,
    team_id = c("A", "B"), opponent_id = c("B", "A"), period = 4L,
    points = c(100, 90), opponent_points = c(90, 100),
    fgm = c(35, 32), fga = c(80, 75), fg3m = c(10, 8), fg3a = c(30, 25),
    ftm = c(20, 18), fta = c(25, 20), oreb = c(10, 8), dreb = c(30, 28),
    turnovers = c(12, 15), assists = c(20, 16))))
  players <- do.call(rbind, lapply(seq_len(nrow(teams)), function(i) data.frame(
    game_id = teams$game_id[i], team_id = teams$team_id[i],
    player_id = paste0(teams$team_id[i], 1:5), minutes_raw = 48,
    did_not_play = FALSE, fga = split_counts(teams$fga[i]), fta = split_counts(teams$fta[i]),
    turnovers = split_counts(teams$turnovers[i]), assists = split_counts(teams$assists[i]))))
  list(games = games, teams = teams, players = players)
}

x <- basketball_fixture()
boundary <- basketball_fixture(5L)
boundary$games$game_date <- as.Date("2023-10-09") + c(-8L, -7L, -5L, -4L, 0L)
boundary$teams$game_date <- boundary$games$game_date[match(boundary$teams$game_id, boundary$games$game_id)]
boundary$games$venue_id <- c("excluded-eight", "included-seven", "shared", "shared", "target")
boundary_features <- build_basketball_features(boundary$games, boundary$teams, boundary$players)
stopifnot(boundary_features$home_games_4d[5] == 1L,
          boundary_features$away_road_games_7d[5] == 3L,
          boundary_features$home_venue_transitions_7d[5] == 1L)
cat("PASS: prior-day windows include exact four/seven-day boundaries and exclude five/eight-day events\n")

features <- build_basketball_features(x$games, x$teams, x$players)
stopifnot("rest_days_diff" %in% names(features))
# Possessions: .5 * [(80+11-10+12) + (75+8.8-8+15)] = 91.9.
stopifnot(abs(features$home_raw_ortg[6] - 10000 / 91.9) < 1e-10,
          abs(features$home_raw_pace48[6] - 91.9) < 1e-10,
          abs(features$home_raw_efg[6] - 0.5) < 1e-10,
          abs(features$home_raw_oreb_rate[6] - 10 / 38) < 1e-10,
          abs(features$home_raw_fta_rate[6] - 0.3125) < 1e-10,
          abs(features$home_raw_tov_rate[6] - 12 / 91.9) < 1e-10,
          features$team_eligible[6], !features$team_eligible[5])
cat("PASS: hand-worked estimated possessions, efficiency and four-factor ratios\n")

ot <- x
ot$teams$period[ot$teams$game_id == "g1"] <- 5L
ot_features <- build_basketball_features(ot$games, ot$teams, ot$players)
stopifnot(abs(ot_features$home_raw_pace48[6] - 459.5 / 245 * 48) < 1e-10,
          abs(ot_features$home_raw_ortg[6] - features$home_raw_ortg[6]) < 1e-10)
missing <- x
missing$teams <- missing$teams[missing$teams$game_id != "g2", ]
missing_features <- build_basketball_features(missing$games, missing$teams, missing$players)
stopifnot(!missing_features$team_eligible[6], is.na(missing_features$home_ortg[6]))
stopifnot(abs(features$home_continuity[6] - 1) < 1e-10,
          features$player_eligible[6], features$home_rest_days[6] == 1,
          features$home_games_4d[6] == 4, features$home_road_games_7d[6] == 0,
          features$away_road_games_7d[6] == 5)
stopifnot(abs(features$home_usage_hhi[6] - 2123 / 10609) < 1e-12,
          abs(features$home_assist_hhi[6] - 0.2) < 1e-12)
cat("PASS: overtime pace uses elapsed minutes; missing prior boxes abstain; schedule/player math is lagged\n")

counts <- x
counts$teams$fga[counts$teams$game_id == "g1" & counts$teams$team_id == "A"] <- 90
count_features <- build_basketball_features(counts$games, counts$teams, counts$players)
stopifnot(abs(count_features$home_raw_efg[6] - 200 / 410) < 1e-12)
changed <- x
changed$teams$points[changed$teams$game_id == "g7"] <- 999
changed$players$minutes_raw[changed$players$game_id == "g7"] <- 1
changed_features <- build_basketball_features(changed$games, changed$teams, changed$players)
predictors <- setdiff(names(features), names(x$games))
stopifnot(identical(lapply(predictors, function(n) features[[n]][1:6]),
                    lapply(predictors, function(n) changed_features[[n]][1:6])))
same_day <- x
same_day$games$game_date[5] <- same_day$games$game_date[6]
same_day$teams$game_date[same_day$teams$game_id == "g5"] <- same_day$games$game_date[6]
before <- build_basketball_features(same_day$games, same_day$teams, same_day$players)
same_day$teams$points[same_day$teams$game_id == "g5"] <- 999
after <- build_basketball_features(same_day$games, same_day$teams, same_day$players)
stopifnot(identical(lapply(predictors, function(n) before[[n]][6]), lapply(predictors, function(n) after[[n]][6])))
cat("PASS: aggregate counts precede ratios; same-day/future target boxes and minutes cannot enter earlier inputs\n")

next_season <- x
next_season$games$game_id <- paste0("next_", next_season$games$game_id)
next_season$games$game_date <- next_season$games$game_date + 366
next_season$games$season <- 2024L
next_season$teams$game_id <- paste0("next_", next_season$teams$game_id)
next_season$teams$game_date <- next_season$teams$game_date + 366
next_season$teams$season <- 2024L
next_season$players$game_id <- paste0("next_", next_season$players$game_id)
combined <- list(games = rbind(x$games, next_season$games), teams = rbind(x$teams, next_season$teams),
                 players = rbind(x$players, next_season$players))
seasons <- build_basketball_features(combined$games, combined$teams, combined$players)
stopifnot(seasons$home_current_n[8] == 0L, is.na(seasons$home_raw_ortg[8]),
          abs(seasons$home_ortg[8] - 9750 / 91.9) < 1e-10,
          !seasons$team_eligible[8], !seasons$player_eligible[8],
          seasons$home_prior_source[8] == "half_previous_season_half_earlier_league")
cat("PASS: season windows reset; earlier previous-season and league counts supply explicit priors\n")

full <- basketball_fixture(14L)
all_features <- build_basketball_features(full$games, full$teams, full$players)
fixture <- full$games[14, ]
live <- basketball_matchup_features(full$games, full$teams, full$players, fixture)
feature_columns <- intersect(c(basketball_margin_feature_names, basketball_total_feature_names), names(live))
stopifnot(all_features$fundamentals_eligible[14], all_features$basketball_eligible[14],
          all_features$style_eligible[14],
          isTRUE(all.equal(as.numeric(live[feature_columns]), as.numeric(all_features[14, feature_columns]), tolerance = 1e-12)))
fixture$game_id <- "swap"; fixture$home_id <- "B"; fixture$away_id <- "A"; fixture$neutral_site <- TRUE
swapped <- basketball_matchup_features(full$games, full$teams, full$players, fixture)
signed <- grep("_diff$", feature_columns, value = TRUE)
symmetric <- grep("_mean$", feature_columns, value = TRUE)
stopifnot(all(abs(as.numeric(live[signed]) + as.numeric(swapped[signed])) < 1e-10),
          all(abs(as.numeric(live[symmetric]) - as.numeric(swapped[symmetric])) < 1e-10),
          swapped$basketball_venue == 0)
cat("PASS: historical/live engines agree; swapping teams negates margin inputs and preserves total inputs\n")

missing_players <- full$players[full$players$game_id != "g10", ]
withheld <- basketball_matchup_features(full$games, full$teams, missing_players, full$games[14, ])
stopifnot(withheld$fundamentals_eligible, !withheld$player_eligible, !withheld$basketball_eligible,
          is.na(withheld$home_usage_hhi), is.na(withheld$home_continuity))
fixture <- full$games[14, ]; fixture$neutral_site <- TRUE
fixture$venue_id <- NA_character_; fixture$venue_latitude <- fixture$venue_longitude <- NA_real_
unknown <- basketball_matchup_features(full$games, full$teams, full$players, fixture)
stopifnot(unknown$basketball_venue == 0, !unknown$travel_eligible,
          is.na(unknown$home_venue_distance_miles), unknown$fundamentals_eligible)
fixture$venue_id <- "observed-target"; fixture$venue_latitude <- 0; fixture$venue_longitude <- 1
distance <- basketball_matchup_features(full$games, full$teams, full$players, fixture)
stopifnot(distance$travel_eligible, abs(distance$home_venue_distance_miles - 69.09342) < 1e-4)
cat("PASS: missing player rows abstain separately; neutral venues never acquire an inferred destination\n")

fixture$venue_latitude <- fixture$venue_longitude <- NA_real_
venue_proxy <- basketball_matchup_features(full$games, full$teams, full$players, fixture)
stopifnot(venue_proxy$venue_change_eligible, venue_proxy$home_venue_changed == 1,
          !venue_proxy$travel_eligible, is.na(venue_proxy$home_venue_distance_miles))
cat("PASS: observed venue changes are available separately from unverified travel miles\n")

arena <- full
arena$games$venue_id <- NA_character_
arena$teams$venue_id <- ifelse(arena$teams$game_id %in% c("g9", "g10", "g13"), "arena-two", "arena-one")
arena_fixture <- arena$games[14, ]; arena_fixture$venue_id <- "known-scheduled-arena"
arena_features <- basketball_matchup_features(arena$games, arena$teams, arena$players, arena_fixture)
# Prior seven dates g7..g13: one,one,two,two,one,one,two -> three transitions.
stopifnot(arena_features$venue_history_eligible, arena_features$home_venue_transitions_7d == 3,
          arena_features$away_venue_transitions_7d == 3, arena_features$fundamentals_eligible)
arena$teams$venue_id[arena$teams$game_id == "g10"] <- NA_character_
unknown_arena <- basketball_matchup_features(arena$games, arena$teams, arena$players, arena_fixture)
stopifnot(!unknown_arena$venue_history_eligible, is.na(unknown_arena$home_venue_transitions_7d),
          unknown_arena$fundamentals_eligible)
cat("PASS: prior venue transitions use validated earlier arena IDs; missing IDs do not become zero travel\n")

ot$players$minutes_raw[ot$players$game_id == "g1"] <- 53
normalized_ot <- build_basketball_features(ot$games, ot$teams, ot$players)
stopifnot(normalized_ot$player_eligible[6], abs(normalized_ot$home_continuity[6] - 1) < 1e-12)
target_unknown <- full$games[14, ]; target_unknown$neutral_site <- NA
unknown_target <- basketball_matchup_features(full$games, full$teams, full$players, target_unknown)
stopifnot(!unknown_target$fundamentals_eligible, !unknown_target$legacy_win_eligible,
          is.na(unknown_target$basketball_venue))
cat("PASS: overtime player shares normalize observed exposure; unknown target venue abstains\n")

arena_target <- full
arena_target$games$venue_id <- NA_character_
arena_target$teams$venue_id <- "arena-one"
before_target <- build_basketball_features(arena_target$games, arena_target$teams, arena_target$players)
arena_target$teams$points[arena_target$teams$game_id == "g14"] <- 999
after_target <- build_basketball_features(arena_target$games, arena_target$teams, arena_target$players)
stopifnot(identical(lapply(predictors, function(n) before_target[[n]][14]),
                    lapply(predictors, function(n) after_target[[n]][14])))
cat("PASS: target performance cannot gate static venue metadata or target feature availability\n")

state <- attr(all_features, "basketball_state")
cached <- basketball_matchup_from_state(state, full$games[14, ])
stopifnot(isTRUE(all.equal(as.numeric(cached[feature_columns]), as.numeric(live[feature_columns]), tolerance = 1e-12)))
wrong_date <- full$games[14, ]; wrong_date$game_date <- wrong_date$game_date + 1L
stopifnot(inherits(try(basketball_matchup_from_state(state, wrong_date), silent = TRUE), "try-error"))
cat("PASS: cached date state reproduces the replay and refuses another forecast date\n")

prefix <- build_basketball_features(full$games[1:9, ], full$teams, full$players)
checkpoint <- attr(prefix, "state")
resumed <- build_basketball_features(full$games, full$teams, full$players, initial_state = checkpoint)
stopifnot(nrow(resumed) == 5L,
          isTRUE(all.equal(as.matrix(resumed[feature_columns]), as.matrix(all_features[10:14, feature_columns]),
                            tolerance = 1e-12, check.attributes = FALSE)))
delta_only <- build_basketball_features(full$games[10:14, ], full$teams, full$players, initial_state = checkpoint)
stopifnot(isTRUE(all.equal(as.matrix(delta_only[feature_columns]), as.matrix(resumed[feature_columns]), tolerance = 1e-12)))
correction <- full$games; correction$home_score[1] <- 101
stopifnot(inherits(try(build_basketball_features(correction, full$teams, full$players, initial_state = checkpoint), silent = TRUE), "try-error"))
pending_fixture <- full$games[14, ]; pending_fixture$completed <- FALSE
pending_fixture$home_score <- pending_fixture$away_score <- NA_real_
pending <- build_basketball_features(rbind(full$games[1:13, ], pending_fixture), full$teams, full$players)
stopifnot(attr(pending, "state")$cutoff_date == full$games$game_date[13])
season_checkpoint <- attr(build_basketball_features(x$games, x$teams, x$players), "state")
season_resume <- build_basketball_features(next_season$games, next_season$teams, next_season$players, initial_state = season_checkpoint)
stopifnot(isTRUE(all.equal(as.matrix(season_resume[feature_columns]), as.matrix(seasons[8:14, feature_columns]),
                            tolerance = 1e-12, check.attributes = FALSE)))
cat("PASS: incremental replay equals full replay across seasons; corrections invalidate and pending dates do not advance state\n")

save_path <- tempfile(fileext = '.rds')
saveRDS(state, save_path)
restored <- basketball_matchup_from_state(readRDS(save_path), full$games[14, ])
stopifnot(identical(as.matrix(restored[feature_columns]), as.matrix(cached[feature_columns])))
cat("PASS: persisted prepared state preserves matchup features\n")
