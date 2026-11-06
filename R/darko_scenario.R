# Conditional player-rating scenarios. This module is separate from live inference.
source("R/rotation_allocation.R")

darko_time <- function(value) {
  if (!is.character(value) || length(value) != 1L || is.na(value) ||
      !grepl("^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}Z$", value)) return(as.POSIXct(NA, tz = "UTC"))
  time <- as.POSIXct(value, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  if (is.na(time) || format(time, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC") != value)
    return(as.POSIXct(NA, tz = "UTC"))
  time
}

darko_snapshot_ok <- function(snapshot, cutoff, max_hours) {
  if (!is.list(snapshot) || !is.character(snapshot$source) || length(snapshot$source) != 1L ||
      is.na(snapshot$source) || !nzchar(trimws(snapshot$source))) return(FALSE)
  issued <- darko_time(snapshot$as_of)
  observed <- darko_time(snapshot$observed_at)
  isTRUE(issued <= observed && observed <= cutoff &&
    as.numeric(difftime(cutoff, issued, units = "hours")) <= max_hours)
}

darko_rotation_ok <- function(rotation) {
  keys <- c("player_id", "minutes")
  is.data.frame(rotation) && all(keys %in% names(rotation)) && nrow(rotation) > 0L &&
    is.character(rotation$player_id) && !anyNA(rotation$player_id) &&
    all(nzchar(rotation$player_id)) && !anyDuplicated(rotation$player_id) &&
    is.numeric(rotation$minutes) && all(is.finite(rotation$minutes)) &&
    all(rotation$minutes >= 0 & rotation$minutes <= 48 + 1e-8) &&
    abs(sum(rotation$minutes) - 240) <= 1e-6
}

darko_team_scenario <- function(team, cutoff) {
  unavailable <- function(reason) list(ready = FALSE, reason = reason)
  reference <- team$reference
  if (!darko_rotation_ok(reference) || !"position" %in% names(reference))
    return(unavailable("A valid 240-minute reference rotation is required"))
  report <- team$availability
  if (!darko_snapshot_ok(report, cutoff, 24) || !isTRUE(report$team_listed))
    return(unavailable("No complete, timely availability snapshot for this team"))
  rows <- report$players
  if (is.null(rows) || length(rows) == 0L)
    rows <- data.frame(player_id = character(), status = character())
  status_levels <- c("out", "available", "probable", "questionable", "doubtful", "unknown")
  if (!is.data.frame(rows) || !all(c("player_id", "status") %in% names(rows)) ||
      anyDuplicated(rows$player_id) || !all(rows$player_id %in% reference$player_id) ||
      !all(rows$status %in% status_levels))
    return(unavailable("An availability identity or status is unresolved"))
  uncertain <- rows$player_id[rows$status %in% c("questionable", "doubtful", "unknown")]
  sit <- as.character(team$assume_sit)
  play <- as.character(team$assume_play)
  if (anyDuplicated(c(sit, play)) || !setequal(c(sit, play), uncertain))
    return(unavailable("Choose play or sit for each uncertain reported player"))
  out <- c(rows$player_id[rows$status == "out"], sit)
  if (is.null(team$projected)) {
    result <- allocate_rotation_minutes_joint(reference, out)
    if (!result$ready) return(unavailable(result$reason))
    projected <- result$rotation$projected_minutes
    allocations <- result$allocations
    method <- "role-compatible allocation weighted by recent minutes"
  } else {
    override <- team$projected
    if (!darko_rotation_ok(override) || !setequal(override$player_id, reference$player_id))
      return(unavailable("A manual rotation needs the same players and 240 minutes"))
    projected <- override$minutes[match(reference$player_id, override$player_id)]
    if (any(projected[reference$player_id %in% out] != 0))
      return(unavailable("Ruled-out and assumed-sitting players need zero minutes"))
    allocations <- NULL
    method <- "manual projected rotation"
  }

  minutes <- projected - reference$minutes
  changed <- abs(minutes) > 1e-8
  offense <- defense <- numeric(length(minutes))
  offense_dpm <- defense_dpm <- rep(NA_real_, length(minutes))
  if (any(changed)) {
    snapshot <- team$ratings
    if (!darko_snapshot_ok(snapshot, cutoff, 7 * 24))
      return(unavailable("A dated, timely rating snapshot is required for changed minutes"))
    ratings <- snapshot$players
    required <- c("player_id", "offense", "defense")
    if (!is.data.frame(ratings) || !all(required %in% names(ratings)) ||
        !is.character(ratings$player_id) || anyNA(ratings$player_id) || any(!nzchar(ratings$player_id)) ||
        anyDuplicated(ratings$player_id) ||
        !is.numeric(ratings$offense) || !is.numeric(ratings$defense))
      return(unavailable("The ratings need unique player IDs and numeric offensive and defensive values"))
    matched <- match(reference$player_id[changed], ratings$player_id)
    if (anyNA(matched) || any(!is.finite(c(ratings$offense[matched], ratings$defense[matched]))))
      return(unavailable("A player whose minutes change lacks an offensive or defensive rating"))
    offense_dpm[changed] <- ratings$offense[matched]
    defense_dpm[changed] <- ratings$defense[matched]
    offense[changed] <- minutes[changed] / 48 * offense_dpm[changed]
    defense[changed] <- minutes[changed] / 48 * defense_dpm[changed]
  }
  replacements <- if (!is.null(allocations) && nrow(allocations) > 0L) do.call(rbind,
    lapply(split(allocations, allocations$from_player_id), function(rows) {
      ids <- match(rows$to_player_id, reference$player_id)
      data.frame(out_player_id = rows$from_player_id[1], minutes = sum(rows$minutes),
        weighted_offense = weighted.mean(offense_dpm[ids], rows$minutes),
        weighted_defense = weighted.mean(defense_dpm[ids], rows$minutes))
    })) else NULL
  list(ready = TRUE, method = method, out = out, assume_play = play, assume_sit = sit,
    offense = sum(offense), defense = sum(defense), allocations = allocations, replacement_ratings = replacements,
    reference_source = team$reference_source,
    report = report[c("source", "as_of", "observed_at", "team_listed", "players")],
    ratings = team$ratings[c("source", "as_of", "observed_at")],
    rotation = transform(reference, projected_minutes = projected, minute_change = minutes,
      offense_dpm = offense_dpm, defense_dpm = defense_dpm,
      offense_contribution = offense, defense_contribution = defense))
}

darko_matchup_scenario <- function(input, win_slope) {
  baseline <- input$baseline
  valid <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x)
  if (!all(vapply(baseline[c("home_win", "home_points", "away_points")], valid, logical(1))) ||
      !isTRUE(baseline$home_win > 0 && baseline$home_win < 1) ||
      !isTRUE(baseline$home_points > 0 && baseline$away_points > 0))
    stop("Supply a valid team-only win chance and projected scores")
  result <- function(p, h, a) list(home_win = p, away_win = 1 - p,
    favorite = if (p > .5) "home" else if (p < .5) "away" else "even",
    home_points = h, away_points = a, margin = h - a, total = h + a)
  base <- result(baseline$home_win, baseline$home_points, baseline$away_points)
  context <- list(kind = "conditional_scenario", input_kind = input$input_kind,
    cutoff = input$cutoff, tipoff = input$tipoff, baseline_observed_at = baseline$observed_at,
    possessions = input$possessions, baseline = base)
  fallback <- function(reason) c(context, list(ready = FALSE, reason = reason, estimate = base))
  cutoff <- darko_time(input$cutoff)
  tipoff <- darko_time(input$tipoff)
  base_at <- darko_time(baseline$observed_at)
  if (!isTRUE(cutoff < tipoff && base_at <= cutoff))
    return(fallback("A pregame cutoff and team forecast observed by that cutoff are required"))
  if (!valid(input$possessions) || input$possessions <= 0 || !valid(win_slope) || win_slope <= 0)
    return(fallback("Expected possessions and the win-to-margin scale are required"))
  if (anyDuplicated(c(input$home$reference$player_id, input$away$reference$player_id)))
    return(fallback("Roster identity occurs more than once across the matchup"))
  home <- darko_team_scenario(input$home, cutoff)
  away <- darko_team_scenario(input$away, cutoff)
  if (!home$ready || !away$ready) return(fallback(paste(c(if (!home$ready) paste("Home:", home$reason),
    if (!away$ready) paste("Away:", away$reason)), collapse = ". ")))
  k <- input$possessions / 100
  home_change <- k * (home$offense - away$defense)
  away_change <- k * (away$offense - home$defense)
  margin_change <- home_change - away_change
  probability <- if (abs(margin_change) < 1e-12) base$home_win else
    plogis(qlogis(base$home_win) + win_slope * margin_change)
  h <- base$home_points + home_change
  a <- base$away_points + away_change
  if (!all(is.finite(c(h, a, margin_change))) || min(h, a) <= 0)
    return(fallback("The scenario implies an invalid score"))
  estimate <- if (home_change == 0 && away_change == 0) base else result(probability, h, a)
  c(context, list(ready = TRUE, estimate = estimate,
    changes = list(home_win_pp = 100 * (probability - base$home_win),
      home_points = home_change, away_points = away_change, margin = margin_change,
      total = home_change + away_change), home = home, away = away))
}
