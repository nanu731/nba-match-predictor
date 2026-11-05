# New, unfitted feature specification. No frozen model/source/artifact is edited.
# Shared API: build_basketball_features(games, team_boxes, player_boxes);
# basketball_matchup_features(games, team_boxes, player_boxes, fixture).
# initial_state=attr(previous_features,"state") resumes after completed dates.
# attr(features,"basketball_state") supplies predate profiles for the exact-date
# basketball_matchup_from_state(state,fixture) fast path. Invalidate source/data
# corrections in the caller's cache; the two state objects have different cutoffs.
# A fixture is one indexed game row; the wrapper discards its result/target box.
# Output includes team_eligible, player_eligible, adjustment_eligible,
# travel_eligible, basketball_eligible and explicit reasons. Optional blocks stay
# NA when unavailable; no caller may replace missing features with zero silently.
if (!exists("build_features", mode = "function")) source("R/model.R")
if (!exists("build_score_features", mode = "function")) source("R/score_model.R")

basketball_rate_names <- c("ortg", "drtg", "pace48", "efg", "tov_rate", "oreb_rate", "fta_rate",
  "allow_efg", "force_tov_rate", "allow_oreb_rate", "allow_fta_rate", "three_rate", "allow_three_accuracy")
basketball_schedule_names <- c("rest_days", "games_4d", "road_games_7d")
basketball_player_names <- c("continuity", "usage_hhi", "assist_hhi", "assists_per100")
basketball_style_names <- c("style_three", "style_rebound", "style_turnover")
basketball_observation_metadata <- c("game_id", "game_date", "season", "team_id", "opponent_id", "venue_id",
                                      "adjusted_points", "adjusted_opponent_points")
basketball_fundamental_names <- c("adjusted_ortg", "adjusted_drtg", setdiff(basketball_rate_names, c("ortg", "drtg")),
                                  basketball_schedule_names)
basketball_feature_bundles <- list(
  legacy = list(margin = c("home_advantage", "rating_diff", "margin_diff", "rest_diff", "b2b_diff"),
                total = "scoring_environment"),
  # Legacy rest_diff already equals rest_days_diff / 7 on eligible fixtures.
  fundamentals = list(margin = paste0(setdiff(basketball_fundamental_names, "rest_days"), "_diff"),
                      total = paste0(basketball_fundamental_names, "_mean")),
  player_history = list(margin = paste0(basketball_player_names, "_diff"),
                        total = paste0(basketball_player_names, "_mean")),
  style = list(margin = paste0(basketball_style_names, "_diff"), total = paste0(basketball_style_names, "_mean")))
basketball_margin_feature_names <- unlist(lapply(basketball_feature_bundles, `[[`, "margin"), use.names = FALSE)
basketball_total_feature_names <- unlist(lapply(basketball_feature_bundles, `[[`, "total"), use.names = FALSE)
basketball_optional_schedule_features <- list(margin = "venue_transitions_7d_diff",
  total = "venue_transitions_7d_mean", eligibility = "venue_history_eligible")

basketball_game_index <- function(games) {
  required <- c("game_id", "game_date", "season", "home_id", "away_id", "home_score", "away_score",
                "completed", "season_type", "cup_final")
  if (!is.data.frame(games) || !all(required %in% names(games))) stop("Incomplete basketball game index.")
  games <- as.data.frame(games)
  for (name in c("game_id", "home_id", "away_id")) games[[name]] <- as.character(games[[name]])
  games$game_date <- as.Date(games$game_date)
  if (anyNA(games[c("game_id", "game_date", "season", "home_id", "away_id", "completed")]) ||
      anyDuplicated(games$game_id) || any(!nzchar(games$game_id)) ||
      any(!nzchar(games$home_id)) || any(!nzchar(games$away_id)) || any(games$home_id == games$away_id))
    stop("Invalid basketball game identity/date or duplicate game IDs.")
  start <- as.integer(format(games$game_date, "%Y")) - as.integer(format(games$game_date, "%m") < "07")
  if (nrow(games) && !all(games$season == start)) stop("Basketball season must use the starting year.")
  if (!is.logical(games$completed) || !is.logical(games$cup_final)) stop("Completion and Cup flags must be logical.")
  if (!"neutral_site" %in% names(games)) games$neutral_site <- NA
  if (!is.logical(games$neutral_site)) stop("Neutral-site flags must be logical or unknown.")
  for (name in c("venue_id", "venue_latitude", "venue_longitude"))
    if (!name %in% names(games)) games[[name]] <- if (name == "venue_id") NA_character_ else NA_real_
  games$venue_id <- as.character(games$venue_id)
  games
}

basketball_box_observations <- function(games, team_boxes) {
  stat_names <- c("fgm", "fga", "fg3m", "fg3a", "ftm", "fta", "oreb", "dreb", "turnovers")
  required <- c("game_id", "game_date", "season", "team_id", "opponent_id", "period",
                "points", "opponent_points", stat_names)
  if (!is.data.frame(team_boxes) || (nrow(team_boxes) && !all(required %in% names(team_boxes))))
    stop("Incomplete normalized team-box schema.")
  count_names <- c("poss_est", "game_minutes", "points", "opponent_points", stat_names,
                   paste0("opp_", stat_names))
  observations <- list()
  venues <- list()
  for (i in seq_len(nrow(games))) {
    game <- games[i, ]
    if (!isTRUE(game$completed) || is.na(game$season_type) || game$season_type != 2L || !identical(game$cup_final, FALSE)) next
    box <- if (nrow(team_boxes)) team_boxes[as.character(team_boxes$game_id) == game$game_id, , drop = FALSE] else data.frame()
    # Static arena identity cannot be gated by the target's realized box counts.
    if (nrow(box) == 2L && "venue_id" %in% names(box) &&
        !anyNA(box[c("game_date", "season", "team_id", "opponent_id", "venue_id")]) &&
        !anyDuplicated(box$team_id) && setequal(as.character(box$team_id), c(game$home_id, game$away_id)) &&
        all(as.character(box$game_date) == as.character(game$game_date)) && all(box$season == game$season) &&
        all(as.character(box$opponent_id) == ifelse(as.character(box$team_id) == game$home_id, game$away_id, game$home_id)) &&
        all(nzchar(as.character(box$venue_id))) && length(unique(as.character(box$venue_id))) == 1L)
      venues[[length(venues) + 1L]] <- data.frame(game_id = game$game_id, venue_id = as.character(box$venue_id[1]))
    valid <- tryCatch({
      if (nrow(box) != 2L || anyNA(box[required]) || anyDuplicated(box$team_id) ||
          !setequal(as.character(box$team_id), c(game$home_id, game$away_id))) stop("Missing paired boxes")
      box <- box[match(c(game$home_id, game$away_id), as.character(box$team_id)), ]
      if (any(as.character(box$opponent_id) != rev(c(game$home_id, game$away_id))) ||
          any(as.character(box$game_date) != as.character(game$game_date)) || any(box$season != game$season)) stop("Box/index mismatch")
      values <- as.matrix(box[c("period", "points", "opponent_points", stat_names)])
      if (!is.numeric(values) || any(!is.finite(values)) || any(values < 0) || any(values != floor(values)) ||
          length(unique(box$period)) != 1L || box$period[1] < 4L || box$period[1] > 12L) stop("Invalid counts/periods")
      if (any(!is.finite(c(game$home_score, game$away_score))) || game$home_score == game$away_score ||
          any(box$points != c(game$home_score, game$away_score)) ||
          any(box$opponent_points != rev(box$points)) || any(box$fga <= 0) ||
          any(box$fgm > box$fga | box$fg3m > box$fgm | box$fg3a > box$fga |
              box$fg3m > box$fg3a | box$ftm > box$fta) ||
          any(2 * box$fgm + box$fg3m + box$ftm != box$points)) stop("Unreconciled shots/scores")
      for (name in stat_names) box[[paste0("opp_", name)]] <- rev(box[[name]])
      box$poss_est <- mean(box$fga + 0.44 * box$fta - box$oreb + box$turnovers)
      if (box$poss_est[1] <= 0) stop("Nonpositive estimated possessions")
      box$game_minutes <- 48 + 5 * (box$period - 4L)
      box$game_date <- game$game_date
      box$team_id <- as.character(box$team_id)
      arena <- if ("venue_id" %in% names(box)) as.character(box$venue_id) else rep(NA_character_, 2L)
      box$venue_id <- if (!anyNA(arena) && all(nzchar(arena)) && length(unique(arena)) == 1L) arena else NA_character_
      box$adjusted_points <- box$adjusted_opponent_points <- NA_real_
      box[c("game_id", "game_date", "season", "team_id", "opponent_id", "venue_id", count_names,
             "adjusted_points", "adjusted_opponent_points")]
    }, error = function(e) NULL)
    if (!is.null(valid)) observations[[length(observations) + 1L]] <- valid
  }
  empty <- data.frame(game_id = character(), game_date = as.Date(character()), season = integer(),
                       team_id = character(), opponent_id = character(), venue_id = character())
  for (name in c(count_names, "adjusted_points", "adjusted_opponent_points")) empty[[name]] <- numeric()
  list(observations = if (length(observations)) do.call(rbind, observations) else empty,
    venues = if (length(venues)) do.call(rbind, venues) else data.frame(game_id = character(), venue_id = character()))
}

basketball_rates <- function(counts) {
  ratio <- function(a, b) if (is.finite(a) && is.finite(b) && b > 0) a / b else NA_real_
  c(ortg = 100 * ratio(counts[["points"]], counts[["poss_est"]]),
    drtg = 100 * ratio(counts[["opponent_points"]], counts[["poss_est"]]),
    pace48 = 48 * ratio(counts[["poss_est"]], counts[["game_minutes"]]),
    efg = ratio(counts[["fgm"]] + 0.5 * counts[["fg3m"]], counts[["fga"]]),
    tov_rate = ratio(counts[["turnovers"]], counts[["poss_est"]]),
    oreb_rate = ratio(counts[["oreb"]], counts[["oreb"]] + counts[["opp_dreb"]]),
    fta_rate = ratio(counts[["fta"]], counts[["fga"]]),
    allow_efg = ratio(counts[["opp_fgm"]] + 0.5 * counts[["opp_fg3m"]], counts[["opp_fga"]]),
    force_tov_rate = ratio(counts[["opp_turnovers"]], counts[["poss_est"]]),
    allow_oreb_rate = ratio(counts[["opp_oreb"]], counts[["opp_oreb"]] + counts[["dreb"]]),
    allow_fta_rate = ratio(counts[["opp_fta"]], counts[["opp_fga"]]),
    three_rate = ratio(counts[["fg3a"]], counts[["fga"]]),
    allow_three_accuracy = ratio(counts[["opp_fg3m"]], counts[["opp_fg3a"]]))
}

basketball_team_profile <- function(team, season, past_games, observations, league_mean) {
  played <- past_games[past_games$home_id == team | past_games$away_id == team, , drop = FALSE]
  current <- played[played$season == season, , drop = FALSE]
  current_n <- nrow(current)
  current <- tail(current[order(current$game_date, current$game_id), ], 10L)
  rows <- observations[observations$team_id == team & observations$game_id %in% current$game_id, , drop = FALSE]
  complete <- nrow(current) > 0L && nrow(rows) == nrow(current)
  count_names <- setdiff(names(observations), basketball_observation_metadata)
  empty <- stats::setNames(rep(NA_real_, length(basketball_rate_names)), basketball_rate_names)
  prior <- league_mean
  prior_source <- if (length(prior)) "earlier_league_only" else "unavailable"
  previous <- played[played$season == season - 1L, , drop = FALSE]
  previous_rows <- observations[observations$team_id == team & observations$game_id %in% previous$game_id, , drop = FALSE]
  if (length(prior) && nrow(previous) >= 5L && nrow(previous_rows) == nrow(previous)) {
    prior <- 0.5 * prior + 0.5 * colMeans(previous_rows[count_names])
    prior_source <- "half_previous_season_half_earlier_league"
  } else if (nrow(previous)) prior_source <- paste0(prior_source, "_previous_season_incomplete_or_short")
  raw <- shrunk <- empty
  adjusted <- c(ortg = NA_real_, drtg = NA_real_)
  if (complete) {
    total <- colSums(rows[count_names])
    raw <- basketball_rates(total)
    if (length(prior)) {
      pooled <- total + 5 * prior
      shrunk <- basketball_rates(pooled)
      if (all(is.finite(rows$adjusted_points)) && all(is.finite(rows$adjusted_opponent_points)))
        adjusted <- c(ortg = 100 * (sum(rows$adjusted_points) + 5 * prior[["points"]]) / pooled[["poss_est"]],
          drtg = 100 * (sum(rows$adjusted_opponent_points) + 5 * prior[["opponent_points"]]) / pooled[["poss_est"]])
    }
  } else if (!nrow(current) && length(prior)) shrunk <- basketball_rates(5 * prior)
  list(raw = raw, shrunk = shrunk, adjusted = adjusted, current_n = current_n, complete = complete,
    prior_source = prior_source, rows = rows, current = current,
    all_n = nrow(played), history_valid = all(is.finite(played$home_score) & is.finite(played$away_score) &
      played$home_score > 0 & played$away_score > 0 & played$home_score != played$away_score),
    eligible = nrow(current) >= 5L && complete && all(is.finite(shrunk)))
}

basketball_player_profile <- function(team, profile, players) {
  empty <- stats::setNames(rep(NA_real_, length(basketball_player_names)), basketball_player_names)
  unavailable <- function(reason) list(values = empty, eligible = FALSE, reason = reason)
  required <- c("game_id", "team_id", "player_id", "minutes_raw", "did_not_play", "fga", "fta", "turnovers", "assists")
  if (!profile$eligible) return(unavailable("Team window or prior is unavailable."))
  if (!is.data.frame(players) || !nrow(players) || !all(required %in% names(players)))
    return(unavailable("Missing required earlier player-box columns/rows."))
  selected <- players[as.character(players$team_id) == team & players$game_id %in% profile$current$game_id, , drop = FALSE]
  if (anyNA(selected[c("game_id", "player_id", "minutes_raw", "did_not_play")]) ||
      !is.logical(selected$did_not_play) || anyDuplicated(selected[c("game_id", "player_id")]) ||
      any(!nzchar(as.character(selected$player_id))) || any(!is.finite(selected$minutes_raw)) ||
      any(selected$minutes_raw < 0) || any(selected$did_not_play & selected$minutes_raw != 0))
    return(unavailable("Invalid or duplicate earlier player identities/minutes."))
  active <- selected[!selected$did_not_play & selected$minutes_raw > 0, , drop = FALSE]
  values <- as.matrix(active[c("fga", "fta", "turnovers", "assists")])
  if (!is.numeric(values) || anyNA(values) || any(!is.finite(values)) || any(values < 0) || any(values != floor(values)))
    return(unavailable("Unknown earlier participating-player attempts, turnovers or assists."))
  shares <- list()
  for (id in profile$current$game_id) {
    p <- active[active$game_id == id, , drop = FALSE]
    box <- profile$rows[profile$rows$game_id == id, , drop = FALSE]
    expected_minutes <- 5 * box$game_minutes
    if (nrow(p) < 5L || sum(p$minutes_raw) <= 0 ||
        abs(sum(p$minutes_raw) - expected_minutes) > max(3, nrow(p) * 0.6) ||
        any(p$minutes_raw > box$game_minutes + 0.6) ||
        abs(sum(p$fga) - box$fga) > 1e-8 || abs(sum(p$fta) - box$fta) > 1e-8 ||
        sum(p$turnovers) > box$turnovers + 1e-8)
      return(unavailable("Missing or unreconciled earlier player game/minute/attempt totals."))
    shares[[length(shares) + 1L]] <- stats::setNames(p$minutes_raw / sum(p$minutes_raw), as.character(p$player_id))
  }
  continuity <- vapply(seq.int(2L, length(shares)), function(i) {
    ids <- union(names(shares[[i - 1L]]), names(shares[[i]]))
    before <- after <- stats::setNames(numeric(length(ids)), ids)
    # Zero here is an observed nonappearance in a fully reconciled PRIOR game,
    # not an imputed injury, lineup, or a missing player box.
    before[names(shares[[i - 1L]])] <- shares[[i - 1L]]
    after[names(shares[[i]])] <- shares[[i]]
    sum(pmin(before, after))
  }, numeric(1))
  usage <- stats::aggregate(active$fga + 0.44 * active$fta + active$turnovers,
                             list(player_id = as.character(active$player_id)), sum)$x
  assists <- stats::aggregate(active$assists, list(player_id = as.character(active$player_id)), sum)$x
  if (sum(usage) <= 0 || sum(assists) <= 0) return(unavailable("Usage or assist concentration has a zero denominator."))
  values <- c(continuity = mean(continuity), usage_hhi = sum((usage / sum(usage))^2),
    assist_hhi = sum((assists / sum(assists))^2), assists_per100 = 100 * sum(assists) / sum(profile$rows$poss_est))
  list(values = values, eligible = TRUE,
    reason = "Complete earlier-game minute shares and count-based usage/assist proxies; not a predicted or confirmed lineup.")
}

basketball_schedule_profile <- function(team, day, past, fixture) {
  played <- past[past$home_id == team | past$away_id == team, , drop = FALSE]
  played <- played[order(played$game_date, played$game_id), , drop = FALSE]
  week <- played[played$game_date >= day - 7L, , drop = FALSE]
  road <- if (anyNA(week$neutral_site)) NA_real_ else sum(week$away_id == team & !week$neutral_site)
  rest <- if (nrow(played)) min(7, as.numeric(day - tail(played$game_date, 1))) else NA_real_
  distance <- NA_real_
  venue_changed <- NA_real_
  known_id <- function(game) nrow(game) == 1L && !is.na(game$venue_id) && nzchar(as.character(game$venue_id))
  known_venue <- function(game) nrow(game) == 1L &&
    !is.na(game$venue_id) && nzchar(as.character(game$venue_id)) &&
    is.numeric(game$venue_latitude) && is.numeric(game$venue_longitude) &&
    is.finite(game$venue_latitude) && is.finite(game$venue_longitude) &&
    abs(game$venue_latitude) <= 90 && abs(game$venue_longitude) <= 180
  previous <- tail(played, 1)
  if (nrow(previous) && as.numeric(day - previous$game_date) <= 7 && known_id(previous) && known_id(fixture))
    venue_changed <- as.numeric(as.character(previous$venue_id) != as.character(fixture$venue_id))
  venue_transitions <- if (anyNA(week$venue_id) || any(!nzchar(as.character(week$venue_id)))) NA_real_ else
    if (nrow(week) >= 2L) sum(head(as.character(week$venue_id), -1) != tail(as.character(week$venue_id), -1)) else 0
  if (nrow(previous) && as.numeric(day - previous$game_date) <= 7 && known_venue(previous) && known_venue(fixture)) {
    latitude <- c(previous$venue_latitude, fixture$venue_latitude) * pi / 180
    delta <- (fixture$venue_longitude - previous$venue_longitude) * pi / 180
    a <- sin(diff(latitude) / 2)^2 + cos(latitude[1]) * cos(latitude[2]) * sin(delta / 2)^2
    distance <- 3958.7613 * 2 * asin(sqrt(pmin(1, pmax(0, a))))
  }
  c(rest_days = rest, games_4d = sum(played$game_date >= day - 4L),
    road_games_7d = road, venue_changed = venue_changed,
    venue_transitions_7d = venue_transitions, venue_distance_miles = distance)
}

basketball_add_legacy <- function(games, index) {
  columns <- c("home_advantage", "rating_diff", "margin_diff", "rest_diff", "b2b_diff", "scoring_environment")
  combined <- dplyr::bind_rows(index, games[intersect(names(index), names(games))])
  combined <- combined[!duplicated(combined$game_id, fromLast = TRUE), , drop = FALSE]
  supported <- !is.na(combined$season_type) & combined$season_type == 2L &
    !is.na(combined$cup_final) & !combined$cup_final
  valid <- !is.na(combined$neutral_site) & (!combined$completed |
    (is.finite(combined$home_score) & is.finite(combined$away_score) & combined$home_score > 0 &
       combined$away_score > 0 & combined$home_score != combined$away_score))
  legacy <- if (any(supported & valid)) build_score_features(combined[supported & valid, , drop = FALSE]) else NULL
  for (name in columns) games[[name]] <- if (is.null(legacy)) rep(NA_real_, nrow(games)) else
    legacy[[name]][match(games$game_id, legacy$game_id)]
  # An unknown historical venue/count is not converted into a known home game.
  bad_dates <- combined$game_date[supported & combined$completed & !valid]
  prior_valid <- vapply(games$game_date, function(day) !any(as.numeric(bad_dates) < as.numeric(day)), logical(1))
  games$legacy_win_eligible <- games$legacy_win_eligible & prior_valid &
    apply(games[setdiff(columns, "scoring_environment")], 1, function(x) all(is.finite(x)))
  games$legacy_total_eligible <- games$legacy_total_eligible & prior_valid & is.finite(games$scoring_environment)
  games
}

build_basketball_features <- function(games, team_boxes = data.frame(), player_boxes = data.frame(),
                                      initial_state = NULL, .date_state = NULL) {
  games <- basketball_game_index(games)
  index <- games[c("game_id", "game_date", "season", "home_id", "away_id", "home_score", "away_score",
                   "completed", "season_type", "cup_final", "neutral_site", "venue_id", "venue_latitude", "venue_longitude")]
  if (!is.null(initial_state)) {
    if (!identical(initial_state$kind, "basketball_checkpoint_v1")) stop("Invalid basketball checkpoint.")
    old <- initial_state$index
    older <- index[index$game_date <= initial_state$cutoff_date, , drop = FALSE]
    check <- c("game_id", "game_date", "season", "home_id", "away_id", "home_score", "away_score", "completed", "season_type", "cup_final", "neutral_site")
    matched <- match(older$game_id, old$game_id)
    if (anyNA(matched) || !isTRUE(all.equal(as.matrix(older[check]), as.matrix(old[matched, check]), check.attributes = FALSE)))
      stop("Earlier indexed history changed; invalidate the checkpoint and replay corrected inputs.")
    games <- games[games$game_date > initial_state$cutoff_date, , drop = FALSE]
    index <- dplyr::bind_rows(old, index[index$game_date > initial_state$cutoff_date, , drop = FALSE])
  }
  if (!is.null(.date_state) && (!identical(.date_state$kind, "basketball_date_v1") ||
      any(games$game_date != .date_state$as_of_date) || any(games$completed)))
    stop("Prepared date profiles accept only incomplete fixtures on their exact forecast date.")
  prepared <- if (is.null(.date_state)) basketball_box_observations(games, team_boxes) else
    list(observations = .date_state$empty_observations, venues = data.frame(game_id = character(), venue_id = character()))
  observations <- prepared$observations
  # Arena identity is static fixture metadata, not a target performance input.
  # Only fully paired, index-reconciled boxes can enrich a historical arena ID.
  recorded_venues <- prepared$venues
  arena <- as.character(recorded_venues$venue_id[match(games$game_id, recorded_venues$game_id)])
  supplied <- !is.na(games$venue_id) & nzchar(as.character(games$venue_id))
  games$venue_conflict <- supplied & !is.na(arena) & as.character(games$venue_id) != arena
  games$venue_id[!supplied] <- arena[!supplied]
  games$venue_id[games$venue_conflict] <- NA_character_
  index$venue_id[match(games$game_id, index$game_id)] <- games$venue_id
  players_by_team <- if (is.data.frame(player_boxes) && "team_id" %in% names(player_boxes))
    split(player_boxes, as.character(player_boxes$team_id)) else list()
  count_names <- setdiff(names(observations), basketball_observation_metadata)
  for (side in c("home", "away")) {
    for (name in c(paste0("raw_", basketball_rate_names), basketball_rate_names,
                   "adjusted_ortg", "adjusted_drtg", "current_n", basketball_schedule_names,
                   basketball_player_names, "venue_changed", "venue_transitions_7d", "venue_distance_miles")) games[[paste0(side, "_", name)]] <- rep(NA_real_, nrow(games))
    games[[paste0(side, "_prior_source")]] <- rep("unavailable", nrow(games))
    games[[paste0(side, "_player_reason")]] <- rep("Earlier player history unavailable.", nrow(games))
  }
  games$team_eligible <- games$adjustment_eligible <- rep(FALSE, nrow(games))
  games$player_eligible <- games$travel_eligible <- games$fundamentals_eligible <- games$basketball_eligible <-
    games$style_eligible <- rep(FALSE, nrow(games))
  games$legacy_win_eligible <- games$legacy_total_eligible <- rep(FALSE, nrow(games))
  games$venue_change_eligible <- games$venue_history_eligible <- rep(FALSE, nrow(games))
  games$player_reason <- rep("Earlier player history unavailable.", nrow(games))
  games$travel_reason <- rep("Observed previous/target venue coordinates within seven days are required; no destination is inferred.", nrow(games))
  games$basketball_venue <- ifelse(is.na(games$neutral_site), NA_real_, as.integer(!games$neutral_site))
  games$team_reason <- rep("Insufficient or missing earlier current-season paired team boxes.", nrow(games))
  past_observations <- if (is.null(initial_state)) observations[FALSE, ] else initial_state$past_observations
  checkpoint <- initial_state
  terminal_state <- .date_state
  for (indices in split(seq_len(nrow(games)), games$game_date)) {
    day <- games$game_date[indices[1]]
    season <- games$season[indices[1]]
    past <- if (!is.null(.date_state)) .date_state$past_games else index[index$completed & !is.na(index$season_type) & index$season_type == 2L &
      !is.na(index$cup_final) & !index$cup_final & index$game_date < day, , drop = FALSE]
    league_mean <- if (nrow(past_observations)) colMeans(past_observations[count_names]) else numeric()
    teams <- if (day == max(games$game_date)) unique(c(index$home_id, index$away_id)) else
      unique(c(games$home_id[indices], games$away_id[indices]))
    profiles <- if (!is.null(.date_state)) .date_state$profiles else
      stats::setNames(lapply(teams, basketball_team_profile, season = season,
        past_games = past, observations = past_observations, league_mean = league_mean), teams)
    if (!all(c(games$home_id[indices], games$away_id[indices]) %in% names(profiles)))
      stop("A matchup team is absent from the prepared date profiles.")
    player_profiles <- if (!is.null(.date_state)) .date_state$player_profiles else
      stats::setNames(lapply(teams, function(team) basketball_player_profile(team, profiles[[team]], players_by_team[[team]])), teams)
    if (day == max(games$game_date)) terminal_state <- list(kind = "basketball_date_v1", as_of_date = day,
      season = season, past_games = past, profiles = profiles, player_profiles = player_profiles,
      empty_observations = observations[FALSE, ])
    for (i in indices) {
      for (side in c("home", "away")) {
        team <- games[[paste0(side, "_id")]][i]
        profile <- profiles[[team]]
        for (name in basketball_rate_names) {
          games[[paste0(side, "_raw_", name)]][i] <- profile$raw[[name]]
          games[[paste0(side, "_", name)]][i] <- profile$shrunk[[name]]
        }
        games[[paste0(side, "_adjusted_ortg")]][i] <- profile$adjusted[["ortg"]]
        games[[paste0(side, "_adjusted_drtg")]][i] <- profile$adjusted[["drtg"]]
        games[[paste0(side, "_current_n")]][i] <- profile$current_n
        games[[paste0(side, "_prior_source")]][i] <- profile$prior_source
        schedule <- basketball_schedule_profile(team, day, past, games[i, ])
        for (name in names(schedule)) games[[paste0(side, "_", name)]][i] <- schedule[[name]]
        player <- player_profiles[[team]]
        for (name in basketball_player_names) games[[paste0(side, "_", name)]][i] <- player$values[[name]]
        games[[paste0(side, "_player_reason")]][i] <- player$reason
      }
      games$team_eligible[i] <- profiles[[games$home_id[i]]]$eligible && profiles[[games$away_id[i]]]$eligible
      games$adjustment_eligible[i] <- games$team_eligible[i] &&
        all(is.finite(c(profiles[[games$home_id[i]]]$adjusted, profiles[[games$away_id[i]]]$adjusted)))
      if (games$team_eligible[i]) games$team_reason[i] <- "At least five earlier current-season games; complete last-ten paired boxes and earlier-only priors."
      supported <- !is.na(games$season_type[i]) && games$season_type[i] == 2L &&
        identical(games$cup_final[i], FALSE) && is.finite(games$basketball_venue[i])
      history_valid <- profiles[[games$home_id[i]]]$history_valid && profiles[[games$away_id[i]]]$history_valid
      games$legacy_win_eligible[i] <- supported && history_valid &&
        min(profiles[[games$home_id[i]]]$all_n, profiles[[games$away_id[i]]]$all_n) >= 5L
      games$legacy_total_eligible[i] <- supported && history_valid &&
        min(profiles[[games$home_id[i]]]$current_n, profiles[[games$away_id[i]]]$current_n) >= 5L
      games$team_eligible[i] <- games$team_eligible[i] && supported
      games$adjustment_eligible[i] <- games$adjustment_eligible[i] && supported
      games$player_eligible[i] <- games$team_eligible[i] && all(is.finite(as.numeric(games[i,
        paste0(rep(c("home_", "away_"), each = length(basketball_player_names)), basketball_player_names)])))
      games$travel_eligible[i] <- supported && all(is.finite(c(games$home_venue_distance_miles[i], games$away_venue_distance_miles[i])))
      games$venue_change_eligible[i] <- supported && all(is.finite(c(games$home_venue_changed[i], games$away_venue_changed[i])))
      games$venue_history_eligible[i] <- supported && all(is.finite(c(games$home_venue_transitions_7d[i], games$away_venue_transitions_7d[i])))
      if (games$player_eligible[i]) games$player_reason[i] <- "Complete earlier player history; empirical roles only, not a confirmed lineup."
      if (!supported) games$team_reason[i] <- "Unknown target venue flag or unsupported/unknown regular-season/Cup eligibility."
      if (games$travel_eligible[i]) games$travel_reason[i] <- "Great-circle separation between observed venues, not actual travel miles or an itinerary."
    }
    # Opponent adjustments are fixed using profiles known BEFORE this past game.
    today <- observations[observations$game_date == day, , drop = FALSE]
    for (j in seq_len(nrow(today))) {
      opponent <- profiles[[as.character(today$opponent_id[j])]]$shrunk
      league <- if (length(league_mean)) basketball_rates(league_mean)[["ortg"]] else NA_real_
      if (all(is.finite(c(opponent[c("ortg", "drtg")], league)))) {
        today$adjusted_points[j] <- today$points[j] + today$poss_est[j] * (league - opponent[["drtg"]]) / 100
        today$adjusted_opponent_points[j] <- today$opponent_points[j] + today$poss_est[j] * (league - opponent[["ortg"]]) / 100
      }
    }
    past_observations <- rbind(past_observations, today)
    if (is.null(.date_state) && all(index$completed[index$game_date <= day]))
      checkpoint <- list(kind = "basketball_checkpoint_v1", cutoff_date = day,
        index = index[index$game_date <= day, , drop = FALSE], past_observations = past_observations)
  }
  measures <- c(basketball_rate_names, "adjusted_ortg", "adjusted_drtg", basketball_schedule_names,
                 basketball_player_names, "venue_changed", "venue_transitions_7d", "venue_distance_miles")
  for (name in measures) {
    games[[paste0(name, "_diff")]] <- games[[paste0("home_", name)]] - games[[paste0("away_", name)]]
    games[[paste0(name, "_mean")]] <- (games[[paste0("home_", name)]] + games[[paste0("away_", name)]]) / 2
  }
  cross <- list(
    style_three = cbind(games$home_three_rate * games$away_allow_three_accuracy,
                        games$away_three_rate * games$home_allow_three_accuracy),
    style_rebound = cbind(games$home_oreb_rate * games$away_allow_oreb_rate,
                          games$away_oreb_rate * games$home_allow_oreb_rate),
    style_turnover = cbind(games$away_tov_rate * games$home_force_tov_rate,
                           games$home_tov_rate * games$away_force_tov_rate))
  for (name in names(cross)) {
    games[[paste0(name, "_diff")]] <- cross[[name]][, 1] - cross[[name]][, 2]
    games[[paste0(name, "_mean")]] <- rowMeans(cross[[name]])
  }
  games$fundamentals_eligible <- games$team_eligible & games$adjustment_eligible &
    apply(games[basketball_feature_bundles$fundamentals$margin], 1, function(x) all(is.finite(x)))
  games$basketball_eligible <- games$fundamentals_eligible & games$player_eligible
  games$player_history_eligible <- games$basketball_eligible
  games$style_eligible <- games$basketball_eligible &
    apply(games[basketball_feature_bundles$style$margin], 1, function(x) all(is.finite(x)))
  games$fundamentals_reason <- ifelse(games$fundamentals_eligible, "Complete fundamentals, pre-date opponent adjustments and schedule.",
    ifelse(!games$team_eligible, games$team_reason, "Earlier opponent-strength adjustments or schedule inputs are unavailable."))
  games <- basketball_add_legacy(games, if (is.null(.date_state)) index else .date_state$past_games)
  attr(games, "basketball_state") <- terminal_state
  attr(games, "state") <- checkpoint
  games
}

basketball_matchup_from_state <- function(state, fixture) {
  if (!is.data.frame(fixture) || nrow(fixture) != 1L) stop("Supply one indexed matchup fixture.")
  fixture$completed <- FALSE
  fixture$home_score <- fixture$away_score <- NA_real_
  build_basketball_features(fixture, .date_state = state)
}

basketball_matchup_features <- function(games, team_boxes, player_boxes, fixture) {
  if (!is.data.frame(fixture) || nrow(fixture) != 1L) stop("Supply one indexed matchup fixture.")
  fixture$completed <- FALSE
  fixture$home_score <- fixture$away_score <- NA_real_
  fixture <- basketball_game_index(fixture)
  games <- basketball_game_index(games)
  history <- games[games$game_date < fixture$game_date, , drop = FALSE]
  # Only the venue/schedule/identity fields of the target are retained.
  fixture <- fixture[intersect(names(fixture), names(history))]
  combined <- dplyr::bind_rows(history, fixture)
  tail(build_basketball_features(combined, team_boxes, player_boxes), 1L)
}
