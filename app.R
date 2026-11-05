library(shiny)
library(bslib)
source("R/data.R", local = TRUE)
source("R/model.R", local = TRUE)
source("R/store.R", local = TRUE)
source("R/sleeper.R", local = TRUE)
source("R/score_model.R", local = TRUE)
source("R/rotation.R", local = TRUE)
if (file.exists("R/rotation_allocation.R")) source("R/rotation_allocation.R", local = TRUE)
source("R/artifacts.R", local = TRUE)
source("R/diagnostics.R", local = TRUE)
if (file.exists("R/prospective.R")) source("R/prospective.R", local = TRUE)
if (file.exists("R/basketball_data.R")) source("R/basketball_data.R", local = TRUE)
if (file.exists("R/basketball_features.R")) source("R/basketball_features.R", local = TRUE)
if (file.exists("R/historical_availability.R")) source("R/historical_availability.R", local = TRUE)
if (file.exists("R/basketball_injury_features.R")) source("R/basketball_injury_features.R", local = TRUE)
if (file.exists("R/basketball_model.R")) source("R/basketball_model.R", local = TRUE)
if (file.exists("R/basketball_live.R")) source("R/basketball_live.R", local = TRUE)

today_ny <- function() as.Date(format(Sys.time(), tz = "America/New_York", format = "%Y-%m-%d"))
date_range_label <- function(today = today_ny()) {
  end <- today + 7
  start_format <- if (format(today, "%Y") == format(end, "%Y")) "%b %d" else "%b %d, %Y"
  paste(format(today, start_format), "–", format(end, "%b %d, %Y"))
}
report_age_label <- function(x, today = today_ny()) {
  if (!length(x) || is.na(x[1])) return("age unknown")
  time <- as.POSIXct(x[1], format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
  if (is.na(time)) time <- as.POSIXct(x[1], format = "%Y-%m-%dT%H:%MZ", tz = "UTC")
  day <- if (!is.na(time)) as.Date(time, tz = "America/New_York") else
    tryCatch(as.Date(x[1]), error = function(error) as.Date(NA))
  age <- as.integer(today - day)
  if (is.na(age)) "age unknown" else if (age < 0) "future report date; check source" else
    if (age == 0) "today" else paste(age, if (age == 1) "day old" else "days old")
}
read_local <- function(path, reader) tryCatch(if (file.exists(path)) reader(path) else NULL, error = function(e) NULL)
time_label <- function(x) {
  if (is.null(x) || !length(x) || is.na(x[1]) || !nzchar(as.character(x[1]))) return("Unknown time")
  time <- as.POSIXct(x[1], format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
  if (is.na(time)) time <- as.POSIXct(x[1], format = "%Y-%m-%dT%H:%MZ", tz = "UTC")
  if (is.na(time) && grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", x[1])) {
    date <- tryCatch(as.Date(x[1]), error = function(error) as.Date(NA))
    if (!is.na(date)) return(paste(format(date, "%b %d, %Y"), "· date only"))
  }
  if (is.na(time)) return("Unknown time")
  format(time, "%b %d, %Y · %I:%M %p %Z", tz = "America/New_York")
}
# One eligibility rule keeps displayed and saved scheduled estimates consistent.
game_block_reason <- function(game, now = Sys.time()) {
  if (isTRUE(game$cup_final)) return("Cup finals are outside this regular-season model.")
  if (length(game$neutral_site) != 1L || is.na(game$neutral_site))
    return("Venue is unconfirmed; an estimate is withheld for this game.")
  if (!isTRUE(game$season_type == 2L)) return("This game is outside the regular-season model.")
  start <- as.POSIXct(game$tipoff_utc, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
  if (!identical(as.character(game$status), "STATUS_SCHEDULED") || isTRUE(game$completed) ||
      is.na(start) || start <= now) return("This game has started, finished, or has an unconfirmed pregame status.")
  NULL
}
forecast_coverage <- function(history, home, away, target_date) {
  target_date <- as.Date(target_date)
  dates <- as.Date(history$game_date)
  prior <- history[history$completed & dates < target_date, , drop = FALSE]
  dates <- as.Date(prior$game_date)
  season_start <- as.integer(format(target_date, "%Y")) - as.integer(as.integer(format(target_date, "%m")) < 7)
  seasons <- as.integer(format(dates, "%Y")) - as.integer(as.integer(format(dates, "%m")) < 7)
  current <- prior[seasons == season_start, , drop = FALSE]
  count <- function(id) sum(as.character(current$home_id) == as.character(id) | as.character(current$away_id) == as.character(id))
  list(inputs_through = if (nrow(prior)) as.character(max(dates)) else NA_character_,
    season_start = season_start, home_games = count(home), away_games = count(away))
}
recent_history_error <- function(history) {
  if (!isTRUE(attr(history, "coverage_verified")) || !is.null(attr(history, "recent_feed_error")))
    return("Recent results are unavailable. Upcoming estimates are withheld because completed games may be missing. Refresh feeds to try again.")
  NULL
}
safe_link <- function(x) is.character(x) && length(x) == 1L && !is.na(x) &&
  grepl("^https://[A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?(/|$)", x) && !grepl("[[:cntrl:]]", x)
feed_status <- function(feed, label) {
  if (is.null(feed)) return(tags$p(class = "feed-status", paste(label, "has not loaded.")))
  tags$div(class = paste("feed-status", if (isTRUE(feed$stale)) "is-stale"),
    tags$p(paste(label, "· retrieved", time_label(feed$retrieved_at),
      if (isTRUE(feed$stale)) "· Cached / stale" else "")),
    if (!is.null(feed$error)) tags$p(role = "status", paste("Refresh failed:", feed$error, "Try Refresh feeds.")))
}
empty_message <- function(title, text) tags$div(class = "empty-state", tags$h3(title), tags$p(text))

basketball_method_label <- function(method) {
  if (is.null(method) || !length(method) || is.na(method[1])) return("Method unavailable")
  if (identical(method[1], "logistic")) "Logistic regression" else if (identical(method[1], "home_baseline")) "Historical home-win rate" else if (identical(method[1], "frozen_reference")) "Earlier frozen model" else if (grepl("xgboost", method[1])) "Boosted-tree model" else if (grepl("random_forest", method[1])) "Random forest" else
    if (grepl("ridge", method[1])) "Regularized linear model" else if (grepl("ols", method[1])) "Ordinary least-squares model" else as.character(method[1])
}
apply_basketball_v2_result <- function(original, prediction, artifact, horizon = "core", injury_allowed = FALSE, source_context = list()) {
  result <- original
  hash <- artifact$model_sha256
  verified <- is.character(hash) && length(hash) == 1L && !is.na(hash) && grepl("^[a-fA-F0-9]{64}$", hash)
  version <- artifact$version
  if (!is.character(version) || length(version) != 1L || is.na(version) || !nzchar(version)) verified <- FALSE
  family_for <- function(target) {
    active <- if (identical(prediction[[paste0(target, "_tier")]], "injury")) artifact$injury_fits[[target]] else artifact$fits[[target]]
    if (!is.null(active$spec$family)) return(active$spec$family)
    method <- prediction[[paste0(target, "_model")]]
    if (is.null(method)) return(NULL)
    if (grepl("xgboost", method)) "xgboost" else if (grepl("random_forest", method)) "random_forest" else
      if (grepl("ridge", method)) "ridge" else if (grepl("ols", method)) "ols" else NULL
  }
  for (target in c("win", "score")) {
    active <- if (identical(prediction[[paste0(target, "_tier")]], "injury")) artifact$injury_fits[[target]] else artifact$fits[[target]]
    if (isTRUE(prediction[[paste0(target, "_available")]]) && !is.null(active$spec$candidate))
      prediction[[paste0(target, "_model")]] <- active$spec$candidate
  }
  reason <- function(target) {
    text <- prediction[[paste0(target, "_reason")]]
    if (!verified) "V2 artifact identity unavailable; using the earlier model where available." else
      if (identical(prediction[[paste0(target, "_tier")]], "injury") && !isTRUE(injury_allowed))
        "Verified timestamped availability is not eligible at this horizon; using the earlier model where available." else
      if (isTRUE(prediction[[paste0(target, "_available")]]) && !isTRUE(if (target == "win") win else score))
        "V2 target output or identity is invalid; using the earlier verified target where available." else
      if (is.null(text) || !length(text)) "V2 target unavailable; using the earlier model where available." else text
  }
  allowed <- function(target) verified && isTRUE(prediction[[paste0(target, "_available")]]) &&
    is.character(prediction[[paste0(target, "_model")]]) && length(prediction[[paste0(target, "_model")]]) == 1L &&
    !is.na(prediction[[paste0(target, "_model")]]) && nzchar(prediction[[paste0(target, "_model")]]) &&
    !identical(prediction[[paste0(target, "_model")]], "frozen_reference") &&
    (identical(prediction[[paste0(target, "_tier")]], "core") ||
      (identical(prediction[[paste0(target, "_tier")]], "injury") && isTRUE(injury_allowed)))
  identity <- function(target) paste(version, target, prediction[[paste0(target, "_model")]],
    prediction[[paste0(target, "_tier")]], hash, sep = ":")
  win <- allowed("win") && length(prediction$probability) == 1L && is.finite(prediction$probability) &&
    prediction$probability > 0 && prediction$probability < 1
  score <- allowed("score") && length(prediction$home_points) == 1L && length(prediction$away_points) == 1L &&
    all(is.finite(c(prediction$home_points, prediction$away_points, prediction$total, prediction$margin))) &&
    length(prediction$total) == 1L && length(prediction$margin) == 1L &&
    min(prediction$home_points, prediction$away_points) >= 0 &&
    abs(prediction$total - prediction$home_points - prediction$away_points) < 1e-7 &&
    abs(prediction$margin - prediction$home_points + prediction$away_points) < 1e-7
  if (verified) {
    result$source_model_id <- original$model_id
    if (!is.null(result$score$model_id)) result$score$source_model_id <- result$score$model_id
  }
  if (win) {
    result$available <- TRUE; result$probability <- prediction$probability
    result$model_id <- identity("win"); result$source_model_id <- result$model_id; result$win_method <- prediction$win_model
    result$win_tier <- prediction$win_tier; result$win_family <- family_for("win"); result$win_contributions <- prediction$contributions$win; result$win_context <- prediction$context$win
  }
  if (score) result$score <- list(available = TRUE, home_points = prediction$home_points,
    away_points = prediction$away_points, total = prediction$total, margin = prediction$margin,
    method = prediction$score_model, family = family_for("score"), cutoff_date = artifact$cutoff_date, tier = prediction$score_tier, bundle = prediction$score_bundle,
    model_id = identity("score"), source_model_id = identity("score"), research_version = version, reason = reason("score"),
    contributions = prediction$contributions[c("total", "margin")], context = prediction$context[c("total", "margin")])
  result$research <- list(version = version, win_active = win, score_active = score,
    win_retained = verified && identical(artifact$selected$win, "frozen_reference") && is.null(artifact$injury_fits$win),
    score_retained = verified && identical(artifact$selected$score, "frozen_reference") && is.null(artifact$injury_fits$score),
    win_tier = if (win) prediction$win_tier else "frozen_reference",
    score_tier = if (score) prediction$score_tier else "frozen_reference",
    win_reason = reason("win"), score_reason = reason("score"),
    win_bundle = prediction$win_bundle, score_bundle = prediction$score_bundle,
    horizon = horizon, win_family = if (win) family_for("win") else NULL, score_family = if (score) family_for("score") else NULL,
    model_sha256 = if (verified) hash else NULL, sources = source_context)
  result
}
basketball_context_ui <- function(context, title) {
  if (!is.list(context) || !length(context) || is.null(names(context))) return(NULL)
  tags$details(class = "v2-contributions", tags$summary(title),
    tags$p("Actual inputs supplied to this model, not estimated feature importance or causal effects."),
    tags$dl(lapply(seq_along(context), function(i) tagList(tags$dt(gsub("_", " ", names(context)[i])),
      tags$dd(if (is.numeric(context[[i]]) && length(context[[i]]) == 1L && is.finite(context[[i]])) sprintf("%.4f", context[[i]]) else "Unknown")))))
}
basketball_contributions_ui <- function(contribution, expected, title) {
  if (!is.list(contribution) || length(contribution$units) != 1L || !contribution$units %in% c("log_odds", "points") || !is.matrix(contribution$terms) || nrow(contribution$terms) != 1L ||
      !is.numeric(contribution$terms) || !ncol(contribution$terms) || is.null(colnames(contribution$terms)) ||
      any(!is.finite(contribution$terms)) || length(expected) != 1L || !is.finite(expected) ||
      abs(sum(contribution$terms) - expected) > 1e-7 || length(contribution$sum) != 1L ||
      !is.finite(contribution$sum) || abs(contribution$sum - expected) > 1e-7) return(NULL)
  values <- contribution$terms[1, ]; ordered <- order(abs(values), decreasing = TRUE)
  tags$details(class = "v2-contributions", tags$summary(title),
    tags$p(if (identical(contribution$units, "log_odds")) "Actual fitted contributions on the model’s log-odds scale, not percentage points or causal effects." else
      "Actual fitted contributions in points, not causal player or team effects."),
    tags$dl(lapply(ordered, function(i) tagList(tags$dt(gsub("_", " ", names(values)[i])), tags$dd(sprintf("%+.4f", values[i]))))))
}

score_preview_ui <- function(score, home, away, probability) {
  if (is.null(score)) return(NULL)
  if (!isTRUE(score$available)) return(tags$p(class = "score-unavailable", "Score draft unavailable: ", score$reason))
  method <- if (is.null(score$family)) score$method else score$family
  disagrees <- is.finite(probability) && (probability - .5) * score$margin < 0
  rounded <- floor(c(score$home_points, score$away_points) + .5)
  tags$div(class = "score-preview",
    tags$p(class = "score-label", "Expected score · experimental"),
    tags$p(class = "expected-points", home, " ", tags$strong(rounded[1]),
      tags$span(" · ", `aria-hidden` = "true"), away, " ", tags$strong(rounded[2])),
    tags$details(tags$summary("Why these points?"),
      if (is.null(score$research_version)) tags$p("Recent scoring sets the combined scoring estimate. Prior team ratings, recent margins, venue and rest set the gap.") else
        tags$p(paste(basketball_method_label(method), "·", score$tier, "inputs ·", score$research_version)) ,
      tags$p(sprintf("Combined points: %.1f. Expected margin: %s by %.1f.", score$total,
        if (score$margin >= 0) home else away, abs(score$margin))),
      tags$p(if (is.null(score$research_version)) "Two linear regressions estimate averages, including overtime. This is an experimental preview, not an exact-score prediction or a validated score range. Injuries do not change these points." else
        paste(basketball_method_label(method), "estimates average final points including overtime. This is a working research V2 preview, not an exact-score prediction or a validated score range.",
          if (identical(score$tier, "injury")) "Verified timestamped availability inputs are active; conditional proxies are not causal player value." else "Current injury reports do not change this core estimate.")),
      if (!is.null(score$research_version)) tags$p(score$reason),
      if (grepl("ridge|ols", if (is.null(method)) "" else method)) tagList(
        basketball_contributions_ui(score$contributions$total, score$total, "Actual combined-points contributions"),
        basketball_contributions_ui(score$contributions$margin, score$margin, "Actual margin contributions")),
      if (!grepl("ridge|ols", if (is.null(method)) "" else method)) tagList(
        basketball_context_ui(score$context$total, "Combined-points model inputs"), basketball_context_ui(score$context$margin, "Margin model inputs")),
      if (rounded[1] == rounded[2]) tags$p("Rounded averages are level; a completed NBA game cannot finish tied.")),
    if (disagrees) tags$p(class = "score-disagreement", "The score draft and win model favor different teams. They are separate estimates; the displayed win chance is unchanged."))
}

calculate_rotation_context <- function(game, history, feed, uncertain = FALSE) {
  if (is.null(game)) return(rotation_not_ready("Choose Player reports beside a scheduled game on Today first."))
  block <- game_block_reason(game)
  if (!is.null(block)) return(rotation_not_ready(block))
  if (!is.null(recent_history_error(history))) return(rotation_not_ready(recent_history_error(history)))
  if (isTRUE(feed$stale) || !is.null(feed$error) || !is.data.frame(feed$data))
    return(rotation_not_ready("A current successful Sleeper snapshot is required."))
  model <- tryCatch(read_rotation_model(), error = function(e) e)
  if (inherits(model, "error")) return(rotation_not_ready(conditionMessage(model)))
  date <- as.Date(game$game_date)
  season <- as.integer(format(date, "%Y")) - as.integer(as.integer(format(date, "%m")) < 7)
  teams <- c(as.character(game$home_id), as.character(game$away_id))
  results <- lapply(teams, function(team) {
    roster <- fetch_rotation_roster(team)
    if (!isTRUE(roster$ready)) return(roster)
    games <- history[history$completed & as.Date(history$game_date) < date & history$season == season &
      (as.character(history$home_id) == team | as.character(history$away_id) == team), , drop = FALSE]
    games <- games[order(as.Date(games$game_date), games$game_id, decreasing = TRUE), , drop = FALSE]
    if (nrow(games) < 5L) return(rotation_not_ready("Fewer than five earlier current-season games."))
    boxes <- fetch_rotation_boxes(head(games, 5L), date, request_limit = 5L)
    baseline <- recent_rotation_minutes(boxes$players, team, date, roster$roster,
      season = season, expected_games = games)
    if (!isTRUE(baseline$ready)) return(baseline)
    rows <- feed$data[!is.na(feed$data$team_id) & as.character(feed$data$team_id) == team, , drop = FALSE]
    if (!nrow(rows)) return(rotation_not_ready("No source injury rows for this team; participation remains unknown."))
    if (any(rows$conflict)) return(rotation_not_ready("Source status and note conflict; resolve the report before a scenario."))
    injuries <- data.frame(name = rows$athlete, team = as.character(rows$team_id),
      status = rows$reported_status, reported_at = rows$reported_at,
      retrieved_at = rep(feed$retrieved_at, nrow(rows)))
    mapped <- map_rotation_statuses(roster$roster, injuries)
    result <- project_rotation_joint(baseline$rotation, mapped, model,
      uncertain_scenario = uncertain, conditional_snapshot = TRUE)
    result$mapping <- mapped
    result$baseline_through <- baseline$through
    result$roster_retrieved_at <- roster$retrieved_at
    result
  })
  if (!is.null(game_block_reason(game))) return(rotation_not_ready("The game started or became ineligible while its inputs were loading."))
  names(results) <- teams
  list(ready = all(vapply(results, function(x) isTRUE(x$ready), logical(1))), teams = results,
    game = game, uncertain = uncertain,
    home_margin_change = if (all(vapply(results, function(x) isTRUE(x$ready), logical(1))))
      results[[1]]$delta_margin - results[[2]]$delta_margin else NA_real_)
}

factor_sentence <- function(factor, value, home, away) {
  if (!is.finite(value)) return(paste(factor, "unavailable"))
  higher <- if (value > 0) home else away
  lower <- if (value > 0) away else home
  if (factor == "Back-to-back difference") return(if (value == 0) "No difference in back-to-back status" else
    paste(if (value > 0) home else away, "played yesterday;", if (value > 0) away else home, "did not"))
  if (factor == "Prior rating difference") return(if (value == 0) "Both teams have the same result-based team-strength rating" else
    paste(higher, "has a result-based team-strength rating", sprintf("%.1f", abs(value)),
      "rating units higher than", lower, "(not scoring points or win percentage)"))
  measure <- switch(factor, "Prior rating difference" = "rating points", "Recent scoring margin difference" = "points of recent average scoring margin",
    "Rest difference" = "days since the last completed game (capped at seven)", "units")
  if (value == 0) paste("Equal", tolower(factor), "for both teams") else
    paste(higher, "has", sprintf("%.1f", abs(value)), "more", measure, "than", lower)
}
saved_model_label <- function(id) {
  if (grepl("^basketball-v2", id)) {
    parts <- strsplit(id, ":", fixed = TRUE)[[1]]
    return(paste("Research V2", if (length(parts) >= 3) basketball_method_label(parts[3]) else "model", if (length(parts) >= 4) parts[4] else ""))
  }
  method <- strsplit(as.character(id), ":", fixed = TRUE)[[1]][1]
  labels <- c(home_baseline = "Home-win baseline", bradley_terry = "Bradley–Terry", logistic = "Logistic regression",
    random_forest = "Random forest", xgboost = "Boosted trees", neural_net = "Neural network", ensemble = "Fixed blend")
  if (method %in% names(labels)) unname(labels[method]) else "Other saved model"
}

logistic_drivers <- function(model, result, game = NULL) {
  fit <- model$fit
  factors <- result$factors
  keys <- c("home", "rating_diff", "margin_diff", "rest_diff", "b2b_diff")
  labels <- c("Prior rating difference", "Recent scoring margin difference", "Rest difference", "Back-to-back difference")
  if (!isTRUE(result$available) || !identical(fit$method, "logistic") ||
      !is.data.frame(factors) || !all(c("factor", "value") %in% names(factors)) ||
      anyDuplicated(factors$factor) || !all(labels %in% factors$factor) ||
      !is.numeric(factors$value) || !is.numeric(fit$scale) || !is.numeric(fit$coefficients) ||
      !identical(names(fit$scale), keys) || length(fit$coefficients) != length(keys)) return(NULL)
  values <- factors$value[match(labels, factors$factor)]
  inputs <- c(as.numeric(!isTRUE(game$neutral_site)), values / c(400, 15, 7, 1))
  if (!is.numeric(inputs) || any(!is.finite(inputs)) || any(!is.finite(fit$scale)) ||
      any(fit$scale <= 0) || any(!is.finite(fit$coefficients))) return(NULL)
  contribution <- inputs / fit$scale * fit$coefficients
  reconstructed <- min(1 - 1e-6, max(1e-6, stats::plogis(sum(contribution))))
  if (length(result$probability) != 1L || !is.finite(result$probability) ||
      abs(reconstructed - result$probability) > 1e-8) return(NULL)
  data.frame(signal = c("home court", "past results", "recent scoring margins", "rest between games", "back-to-back schedule"),
    contribution = as.numeric(contribution))
}

team_badge <- function(game, side, fallback = TRUE) {
  logo <- if (!is.null(game)) game[[paste0(side, "_logo")]] else NULL
  label <- if (!is.null(game)) game[[paste0(side, "_abbreviation")]] else NULL
  if (length(label) != 1L || is.na(label) || !grepl("^[[:alnum:]]{1,5}$", label)) {
    if (!fallback && !safe_team_logo(logo)) return(NULL)
    label <- if (side == "home") "H" else "A"
  }
  color <- if (!is.null(game)) game[[paste0(side, "_color")]] else NULL
  style <- NULL
  if (length(color) == 1L && !is.na(color) && grepl("^[0-9A-Fa-f]{6}$", color)) {
    channels <- strtoi(substring(color, c(1, 3, 5), c(2, 4, 6)), base = 16L) / 255
    linear <- ifelse(channels <= .04045, channels / 12.92, ((channels + .055) / 1.055)^2.4)
    luminance <- sum(linear * c(.2126, .7152, .0722))
    style <- paste0("--team-color:#", color, ";--team-ink:", if (luminance > .179) "#000000" else "#ffffff")
  }
  badge <- tags$span(class = paste("team-badge", if (nchar(label) > 3L) "is-long", if (nchar(label) > 4L) "is-very-long"),
    style = style, `aria-hidden` = "true", label)
  if (!safe_team_logo(logo)) return(badge)
  badge$attribs$hidden <- NA
  tags$span(class = "team-logo", `aria-hidden` = "true",
    tags$img(src = logo, alt = "", width = "40", height = "40", loading = "lazy", decoding = "async",
      referrerpolicy = "no-referrer", onerror = "this.hidden=true; this.nextElementSibling.hidden=false;"), badge)
}
team_score_rows <- function(home, away, probability = NULL, game = NULL, fallback_badges = TRUE) {
  row <- function(side, name, chance) {
    badge <- team_badge(game, side, fallback = fallback_badges)
    tags$div(class = paste("team-score-row", if (!is.null(chance) && chance > .5) "is-favored", if (is.null(badge)) "has-no-badge"),
    badge, tags$div(class = "team-identity", tags$span(class = "team-role", if (side == "home") "Home" else "Away",
      if (!is.null(chance) && chance > .5) " · Favored"),
      tags$span(class = "team-name", name)),
    if (!is.null(chance)) tags$strong(class = "team-chance", sprintf("%.1f%%", 100 * chance)))
  }
  tags$div(class = "team-score-rows", row("home", home, probability), row("away", away, if (!is.null(probability)) 1-probability else NULL))
}

matchup_metadata <- function(schedule, home, away, identity = NULL) {
  metadata <- list()
  if (is.data.frame(schedule) && nrow(schedule)) for (side in c("home", "away")) {
    id <- if (side == "home") home else away
    source_side <- "home"; index <- match(id, schedule$home_id)
    if (is.na(index)) { source_side <- "away"; index <- match(id, schedule$away_id) }
    if (is.na(index)) next
    for (field in c("abbreviation", "color", "logo")) {
      value <- schedule[[paste0(source_side, "_", field)]]
      if (!is.null(value)) metadata[[paste0(side, "_", field)]] <- value[index]
    }
  }
  if (is.data.frame(identity) && nrow(identity) && all(c("team_id", "logo") %in% names(identity)))
    for (side in c("home", "away")) {
      id <- if (side == "home") home else away
      logo <- identity$logo[match(id, identity$team_id)]
      if (safe_team_logo(logo)) metadata[[paste0(side, "_logo")]] <- logo
    }
  metadata
}

prospective_deployment <- function() list(
  protocol_id = "basketball-v2-1-observed-first1000-v1",
  model_artifacts = list(basketball_v2 = "data/basketball_v2_model.rds", win_reference = "data/model.rds", score_reference = "data/score_model.rds"),
  provenance = list(version = "basketball-v2-1", policy = "One shared first-1000 observed fixture cohort; independent win/score and early/final120 opportunities",
    runtime_sha256 = as.list(vapply(c("app.R", "R/prospective.R", "R/basketball_live.R"),
      function(file) digest::digest(file = file, algo = "sha256"), character(1)))))
prospective_source_context <- function(feed, history) {
  coverage_time <- attr(history, "coverage_checked_at")
  if (is.null(coverage_time)) coverage_time <- attr(history, "recent_retrieved_at")
  stamps <- c(if (length(feed$retrieved_at) == 1L) feed$retrieved_at else NA_character_,
    if (length(coverage_time) == 1L) coverage_time else NA_character_)
  times <- suppressWarnings(as.POSIXct(stamps, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC"))
  list(coverage_verified = isTRUE(attr(history, "coverage_verified")) && is.null(attr(history, "recent_feed_error")) &&
      !isTRUE(feed$stale) && is.null(feed$error),
    retrieved_at = if (!anyNA(times)) format(min(times), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC") else NA_character_,
    schedule_retrieved_at = feed$retrieved_at, coverage_checked_at = coverage_time,
    schedule_stale = isTRUE(feed$stale), schedule_error = feed$error, results_error = attr(history, "recent_feed_error"),
    result_snapshot_times = attr(history, "result_snapshot_times"))
}

ui <- page_fluid(
  title = "NBA Match Predictor",
  theme = bs_theme(version = 5, bg = "#F7F5F0", fg = "#15283F", primary = "#15283F",
    base_font = font_collection("system-ui", "-apple-system", "BlinkMacSystemFont", "Segoe UI", "sans-serif")),
  tags$head(tags$link(rel = "stylesheet", type = "text/css", href = "styles.css"),
    tags$script(HTML("document.addEventListener('DOMContentLoaded', function () { $(document).on('shown.bs.tab', function () { window.requestAnimationFrame(function () { window.scrollTo(0, 0); }); }); });"))),
  tags$a(class = "skip-link", href = "#main-content", "Skip to content"),
  tags$header(class = "app-header", tags$div(class = "masthead-wordmark",
    tags$span(class = "brand-mark", `aria-hidden` = "true", HTML('<svg viewBox="0 0 48 48" xmlns="http://www.w3.org/2000/svg" aria-hidden="true" focusable="false" fill="none" stroke="currentColor" stroke-width="2"><path d="M7 4h34v40H7z"/><path d="M17 4v15h14V4z" fill="#bd530e" stroke="#bd530e"/><path class="court-detail" d="M17 19a7 7 0 0 0 14 0M17 44a7 7 0 0 1 14 0"/><path d="M7 10h3v5a14 14 0 0 0 28 0v-5h3"/><path class="court-detail" d="M20 8h8"/><circle class="court-detail" cx="24" cy="11" r="2.5"/></svg>')),
    tags$div(tags$h1("NBA Match Predictor"), tags$p("Pregame estimates & player context"))),
    actionButton("refresh", "Refresh", class = "refresh-button", `aria-label` = "Refresh feeds")),
  tags$main(id = "main-content",
    conditionalPanel(condition = "!output.initial_ready", tags$p(class = "loading-status", role = "status",
      "Loading schedule, completed results and player reports…")),
    navset_tab(id = "view",
      nav_panel("Today", value = "today",
        tags$div(class = "slate-toolbar", tags$div(class = "section-heading", tags$h2("Today’s games"), uiOutput("date_label")),
          selectInput("schedule_team", "Find a team’s games", choices = c("All teams" = "__all__"))),
        uiOutput("integrity_status"), uiOutput("today_freshness"),
        uiOutput("basketball_scope"),
        uiOutput("save_status"), uiOutput("schedule"),
        tags$details(class = "freshness-details", tags$summary("Data freshness & sources"),
          uiOutput("schedule_status"), uiOutput("history_status"), uiOutput("team_identity_status"))),
      nav_panel("Players", value = "context",
        tags$div(class = "players-toolbar", tags$h2("Player reports"),
          tags$a(href = "#league-news", class = "news-jump", "League news")),
        tags$p(class = "players-intro", "Sleeper’s reported injury statuses are shown as supplied. Missing status means unknown; a report does not confirm the starting lineup."),
        tags$div(class = "context-layout",
          tags$section(class = "availability-section", tags$h3("Player availability"),
            selectInput("availability_team", "Filter player reports", choices = c("Today’s teams" = "__today__", "Selected game" = "__matchup__", "All teams" = "__all__")),
            uiOutput("availability_status"),
            tags$details(class = "rotation-study", tags$summary("Explore replacement minutes · joint capacity scenario"),
              tags$p("Choose Player reports beside an upcoming game on Today. This scenario assumes the cached reported absences hold and unlisted players can take their inferred minutes. It does not confirm a lineup or change the win chance or expected score."),
              checkboxInput("rotation_uncertain", "Assume all uncertain-status players play (probable, questionable, doubtful, DTD)", FALSE),
              actionButton("rotation_run", "Explore reported absences"), uiOutput("rotation_result")),
            uiOutput("availability")),
          tags$section(id = "league-news", tags$h3("Around the league"),
            tags$p("ESPN headlines · opens the original article"),
            uiOutput("news_status"), uiOutput("news_controls"), uiOutput("news")))),
      nav_panel("Compare", value = "custom",
        tags$h2("Compare matchups"),
        tags$p(class = "compare-intro", "Hypothetical only. Holds today’s information fixed for up to seven days ahead. Future results and injuries are unknown. Comparisons are not saved."),
        tags$div(class = "matchup-controls", selectInput("home", "Home team", choices = character()),
          selectInput("away", "Away team", choices = character()),
          tags$div(class = "date-control", dateInput("matchup_date", "Hypothetical game date", value = today_ny()), uiOutput("date_help")),
          actionButton("compare", "Compare matchup", class = "compare-button")),
        uiOutput("custom_result"),
        tags$details(class = "comparison-assumptions", tags$summary("Comparison assumptions"),
          tags$p("Today’s information is held fixed, with no assumed intervening games or known future results or injuries. Home and away roles matter. These comparisons are hypothetical and are not saved as forecasts."))),
      nav_panel("Guide", value = "method",
        tags$h2("How it works"),
        uiOutput("method_integrity_status"), uiOutput("basketball_method"), uiOutput("fixed_cohort"),
        tags$details(tags$summary("Earlier saved records · outside the fixed cohort"), uiOutput("prospective")),
        tags$details(tags$summary("Earlier frozen pilot · historical baseline"), uiOutput("historical_summary")),
        uiOutput("score_method"),
        tags$p("A 60% win chance means an estimate of about 60 wins in 100 comparable games. One game can go either way. Confirmed lineups are unknown; only the labeled late V2 tier can use verified timestamped availability proxies."),
        tags$details(tags$summary("Saved forecasts · one first eligible record per game and model"), uiOutput("ledger")),
        tags$details(tags$summary("Earlier frozen pilot · full metrics & calibration"),
        tags$h3("What the model can see"),
        tags$p("Completed regular-season results from strictly earlier game dates in America/New_York; same-day games are excluded. Historical finish timestamps are unavailable, so this replay cannot establish literal midnight as-of availability. Candidate inputs include prior ratings, recent scoring margins, rest and back-to-back differences. The constant home-win baseline uses historical home-win frequency only."),
        tags$p("Injuries, confirmed lineups, player minutes, trades and news are not model inputs. Displayed factors describe context, not causal explanations."),
        tags$h3("A small historical pilot"),
        tags$p("Retrospective result-based replays are not archived live forecasts. Training, development validation and a final holdout are separated chronologically. Selection uses validation only; the holdout does not choose the model. A small historical experiment does not establish future predictive superiority."),
        uiOutput("model_status"), uiOutput("benchmark"),
        uiOutput("calibration_heading"), plotOutput("calibration_plot", height = "320px"), uiOutput("calibration_table"), uiOutput("elo_reference"),
        tags$details(tags$summary("Metrics and selection"),
          tags$p("Log loss penalizes confident incorrect predictions; lower is better. Brier score is mean squared probability error; lower is better. Accuracy counts correct favored-team picks and does not assess probability quality. Calibration compares predicted probabilities with observed win rates."),
          tags$p("Candidate models: constant home-win baseline, Bradley–Terry, logistic regression, random forest, shallow boosted trees, tiny neural network and a fixed blend. Prefer simpler models when validation evidence cannot distinguish them.")),
        tags$h3("Sources and freshness"),
        tags$p("Schedules and news come from ESPN. Injury statuses come from Sleeper’s public NBA catalogue, checked at most daily, including after manual refresh. Sleeper does not supply a verified injury-report publication time here; retrieval time is when this app fetched it. A news-update time is not an injury-report time. Missing availability remains unknown."))))

  ),
  tags$footer(tags$p("Local basketball analysis · Times use America/New_York."),
    tags$details(tags$summary("Refresh & offline use"), tags$p("Schedules and news refresh every 15 minutes while this app and computer are running. Sleeper’s full player catalogue is checked at most once per 24 hours, including manual refresh. Internet is needed for new data; cached data may be older.")))
)

server <- function(input, output, session) {
  initial_ready <- reactiveVal(FALSE)
  history <- reactiveVal(NULL)
  save_failed <- reactiveVal(FALSE)
  data_revision <- reactiveVal(0L)
  inference_cache <- new.env(parent = emptyenv())
  inference_cache$revision <- -1L
  inference_cache$values <- new.env(parent = emptyenv())
  selected_context_game <- reactiveVal(NULL)
  rotation_result <- reactiveVal(NULL)
  model <- reactiveVal(NULL)
  basketball_model <- reactiveVal(NULL)
  basketball_report <- reactiveVal(NULL)
  basketball_error <- reactiveVal("V2 research artifact not loaded.")
  cohort_lock <- reactiveVal(NULL)
  cohort_error <- reactiveVal("The prospective lock has not loaded.")
  cohort_revision <- reactiveVal(0L)
  score_model <- reactiveVal(NULL)
  score_error <- reactiveVal("Score draft has not loaded.")
  integrity_error <- reactiveVal("Frozen experiment integrity has not been checked yet. Forecasts are withheld.")
  schedule_feed <- reactiveVal(NULL); news_feed <- reactiveVal(NULL); availability_feed <- reactiveVal(NULL)
  team_identity_feed <- reactiveVal(NULL)
  clock <- reactiveTimer(60000, session)
  current_day <- reactiveVal(today_ny())
  observe({ clock(); current_day(today_ny()) })
  loaded_day <- reactiveVal(as.Date(NA))
  fetch_feed <- function(fun, ...) tryCatch(fun(...), error = function(e)
    list(data = NULL, retrieved_at = NULL, stale = TRUE, error = conditionMessage(e)))
  refresh <- function(force = FALSE) {
    data_revision(data_revision() + 1L)
    rotation_result(NULL)
    inference_cache$revision <- data_revision()
    inference_cache$values <- new.env(parent = emptyenv())
    model(NULL)
    score_model(NULL)
    basketball_model(NULL); basketball_report(NULL)
    basketball_error(tryCatch({
      report <- load_basketball_live_report()
      if (!isTRUE(report$ready)) stop(report$reason)
      selected <- if (is.null(report$model)) load_basketball_model() else report$model
      basketball_model(selected); basketball_report(report$report); NULL
    }, error = function(e) conditionMessage(e)))
    cohort_error(tryCatch({
      existing <- prospective_resume("basketball-v2-1-observed-first1000-v1")
      if (is.data.frame(existing) && nrow(existing) == 1L) cohort_lock(existing)
      else if (is.null(cohort_lock()) && !is.null(basketball_model())) cohort_lock(prospective_lock(prospective_deployment()))
      if (is.null(cohort_lock())) "No prospective lock is recorded; earlier rows are not enrolled." else NULL
    }, error = function(e) conditionMessage(e)))
    score_error(tryCatch({ score_model(load_score_model()); NULL }, error = function(e) {
      message("Score draft verification failed: ", conditionMessage(e))
      "The score draft could not be verified. Refresh feeds after its model is updated."
    }))
    integrity_error(tryCatch({ verify_artifacts(); NULL }, error = function(e) conditionMessage(e)))
    if (is.null(integrity_error())) {
      loaded <- tryCatch(readRDS("data/model.rds"), error = function(e) e)
      if (inherits(loaded, "error")) integrity_error(paste("Saved model could not be read:", conditionMessage(loaded))) else model(loaded)
    }
    withProgress(message = "Refreshing local basketball data", value = 0, {
    history(tryCatch(live_history(force = force), error = function(e) NULL))
    if (!is.null(basketball_model()) && !is.null(history())) {
      preparation <- tryCatch(prepare_basketball_live(history(), force = force), error = function(e) e)
      if (inherits(preparation, "error")) basketball_error(conditionMessage(preparation)) else
        if (!isTRUE(preparation$ready)) basketball_error(preparation$reason)
    }
    incProgress(.25)
    schedule_feed(fetch_feed(load_schedule, current_day(), force = force))
    news_feed(fetch_feed(load_news, force = force))
    availability_feed(fetch_feed(load_availability, force = force))
    team_identity_feed(fetch_feed(load_team_identity, force = force))
    loaded_day(current_day())
    initial_ready(TRUE)
    incProgress(.75)
    })
  }
  output$initial_ready <- reactive(initial_ready())
  outputOptions(output, "initial_ready", suspendWhenHidden = FALSE)
  observe({ invalidateLater(15 * 60 * 1000, session); isolate(refresh()) })
  observeEvent(input$refresh, refresh(TRUE))
  observeEvent(input$context_game, {
    games <- schedule_feed()$data
    if (is.null(games)) return()
    game <- games[games$game_id == input$context_game, , drop = FALSE]
    if (nrow(game) != 1L) return()
    selected_context_game(game)
    updateSelectInput(session, "availability_team", selected = "__matchup__")
    updateCheckboxInput(session, "availability_all", value = FALSE)
    updateTabsetPanel(session, "view", selected = "context")
  })
  observeEvent(current_day(), {
    if (!is.null(schedule_feed()) && !identical(current_day(), loaded_day())) {
      refresh()
      chosen <- as.Date(input$matchup_date)
      if (!length(chosen) || is.na(chosen) || chosen < current_day() || chosen > current_day() + 7) chosen <- current_day()
      updateDateInput(session, "matchup_date", value = chosen)
    }
  }, ignoreInit = TRUE)
  teams <- reactive({
    h <- history()
    if (is.null(h)) return(character())
    ids <- c(as.character(h$home_id), as.character(h$away_id))
    names <- c(h$home_team, h$away_team)
    keep <- !duplicated(ids) & !is.na(ids) & !is.na(names)
    choices <- stats::setNames(ids[keep], names[keep])
    choices[order(names(choices))]
  })
  observeEvent(teams(), {
    choices <- teams()
    home <- isolate(input$home)
    away <- isolate(input$away)
    if (is.null(home) || !home %in% choices) home <- head(unname(choices), 1)
    if (is.null(away) || !away %in% choices) away <- head(unname(choices[seq_along(choices) != 1]), 1)
    updateSelectInput(session, "home", choices = choices, selected = home)
    updateSelectInput(session, "away", choices = choices, selected = away)
  })
  observeEvent(schedule_feed(), {
    games <- schedule_feed()$data
    choices <- c("All teams" = "__all__")
    if (is.data.frame(games) && nrow(games)) {
      ids <- c(as.character(games$home_id), as.character(games$away_id))
      labels <- c(games$home_team, games$away_team)
      keep <- !duplicated(ids)
      options <- stats::setNames(ids[keep], labels[keep])
      choices <- c(choices, options[order(names(options))])
    }
    selected <- isolate(input$schedule_team)
    if (is.null(selected) || !selected %in% choices) selected <- "__all__"
    updateSelectInput(session, "schedule_team", choices = choices, selected = selected)
  })
  observeEvent(input$availability_team, updateCheckboxInput(session, "availability_all", value = FALSE))
  observeEvent(input$rotation_run, {
    game <- selected_context_game()
    value <- if (isTRUE(schedule_feed()$stale) || !is.null(schedule_feed()$error))
      rotation_not_ready("Refresh the schedule before a new rotation scenario.") else {
      current <- schedule_feed()$data
      if (!is.null(game) && is.data.frame(current)) {
        matching <- current[current$game_id == game$game_id, , drop = FALSE]
        game <- if (nrow(matching) == 1L) matching else NULL
      }
      withProgress(message = "Checking player history and replacement minutes", value = .2,
        tryCatch(calculate_rotation_context(game, history(), availability_feed(), isTRUE(input$rotation_uncertain)),
          error = function(e) rotation_not_ready(conditionMessage(e))))
    }
    rotation_result(list(value = value, revision = data_revision(),
      game_id = if (!is.null(game)) as.character(game$game_id) else NA_character_,
      uncertain = isTRUE(input$rotation_uncertain)))
  }, ignoreInit = TRUE)
  output$rotation_result <- renderUI({
    clock()
    saved <- rotation_result()
    if (is.null(saved)) return(tags$p(class = "feed-status", "No scenario calculated. Player effects are experimental; no adjustment is applied automatically."))
    chosen <- selected_context_game()
    source_times <- c(availability_feed()$retrieved_at,
      unlist(lapply(saved$value$teams, function(x) x$roster_retrieved_at), use.names = FALSE))
    snapshot_times <- as.POSIXct(source_times, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
    ages <- as.numeric(difftime(Sys.time(), snapshot_times, units = "hours"))
    if (!length(ages) || anyNA(ages) || any(ages < 0 | ages > 24))
      return(tags$p("A required injury or roster snapshot is now too old. Refresh feeds and explore the scenario again."))
    if (!identical(saved$revision, data_revision()) || !identical(saved$uncertain, isTRUE(input$rotation_uncertain)) ||
        (!is.null(chosen) && !identical(saved$game_id, as.character(chosen$game_id))))
      return(tags$p("Inputs changed. Explore reported absences again."))
    if (!is.null(chosen) && !is.null(game_block_reason(chosen)))
      return(tags$p("This game is no longer eligible for a pregame scenario."))
    value <- saved$value
    if (is.null(value$teams)) return(empty_message("Rotation scenario unavailable", value$reason))
    teams <- value$teams
    game <- value$game
    labels <- stats::setNames(c(game$home_team, game$away_team), c(game$home_id, game$away_id))
    tagList(tags$p(tags$strong(paste(game$away_team, "at", game$home_team)), " · ", game$game_date),
      tags$p("Conditional scenario: the cached reported absences hold; unlisted players",
      if (saved$uncertain) "and all uncertain players" else "", "can take the inferred minutes. Injury publication time is unknown."),
      if (isTRUE(value$ready)) tags$p(tags$strong(sprintf("Combined team-strength change: %+.2f margin points for the home side, relative to the recent rotation.", value$home_margin_change))),
      lapply(names(teams), function(id) {
        team <- teams[[id]]
        rows <- team$rotation
        reason <- switch(team$reason,
          "Player/team changed since impact fit; transported impact unsupported" =
            "A player has changed teams since this player model was trained. Minutes are shown, but the effect is not reliable enough to estimate.",
          "A positive-minute player has no fitted impact" =
            "A player in this rotation does not have enough historical data for an impact estimate.",
          "Unmatched or ambiguous availability identity" =
            "An injury report could not be matched to one player on the current roster.", team$reason)
        tags$section(class = "rotation-team", tags$h4(labels[[id]]),
          if (isTRUE(team$ready)) tags$p(sprintf("Conditional team-strength change: %+.2f margin points.", team$delta_margin)) else
            tags$p("Team-strength change unavailable: ", reason),
          if (is.data.frame(rows) && all(c("minutes", "projected_minutes", "minute_change") %in% names(rows))) {
            rows <- rows[rows$minutes > 0 | rows$projected_minutes > 0, , drop = FALSE]
            rows <- rows[order(abs(rows$minute_change), decreasing = TRUE), , drop = FALSE]
            report_table("Inferred rotation · recent versus scenario minutes", c("Player", "Recent", "Scenario", "Change"),
              lapply(seq_len(nrow(rows)), function(i) tags$tr(tags$td(rows$name[i]),
                tags$td(sprintf("%.1f", rows$minutes[i])), tags$td(sprintf("%.1f", rows$projected_minutes[i])),
                tags$td(sprintf("%+.1f", rows$minute_change[i])))))
          },
          if (is.data.frame(team$allocations) && nrow(team$allocations))
            tags$p("Vacated minutes go to teammates sharing a guard, forward or center role, weighted by recent minutes and capped at 48. These are inferred replacements, not confirmed coaching decisions."))
      }),
      tags$p(class = "estimate-note", "Both rotations conserve 240 minutes. Effects come from a small, strongly shrunk game-level pilot, not causal player value. Joint role-compatible capacity allocation is a conditional scenario, not a new fitted impact or injury forecast. Neither the win chance nor expected score is changed."))
  })
  observeEvent(availability_feed(), {
    rows <- availability_feed()$data
    choices <- c("Today’s teams" = "__today__", "Selected game" = "__matchup__", "All teams" = "__all__")
    if (is.data.frame(rows) && nrow(rows)) {
      keep <- !duplicated(rows$team_id) & !is.na(rows$team_id) & !is.na(rows$team)
      team_choices <- stats::setNames(as.character(rows$team_id[keep]), rows$team[keep])
      choices <- c(choices, team_choices[order(names(team_choices))])
    }
    selected <- isolate(input$availability_team)
    if (is.null(selected) || !selected %in% choices) selected <- "__today__"
    updateSelectInput(session, "availability_team", choices = choices, selected = selected)
  })
  infer <- function(home, away, date, game = NULL) {
    if (!is.null(integrity_error())) return(list(available = FALSE, reason = paste("Forecast withheld:", integrity_error())))
    if (is.null(model()) || is.null(history())) return(list(available = FALSE, reason = "Model or historical data unavailable. No probability can be shown."))
    freshness_error <- recent_history_error(history())
    if (!is.null(freshness_error)) return(list(available = FALSE, reason = freshness_error))
    if (!is.null(game)) {
      if (isTRUE(schedule_feed()$stale) || !is.null(schedule_feed()$error))
        return(list(available = FALSE, reason = "The schedule is cached or stale. Refresh feeds before a new pregame estimate."))
      reason <- game_block_reason(game)
      if (!is.null(reason)) return(list(available = FALSE, reason = reason))
    }
    # Eligibility is time-dependent and must be checked even on a cache hit.
    if (!identical(inference_cache$revision, data_revision())) {
      inference_cache$revision <- data_revision()
      inference_cache$values <- new.env(parent = emptyenv())
    }
    fixture <- game
    if (is.null(fixture)) {
      fixture <- history()[1, , drop = FALSE]
      fixture$game_id <- paste("hypothetical", home, away, as.character(date), sep = ":")
      fixture$home_id <- home; fixture$away_id <- away; fixture$game_date <- as.character(date)
      fixture$season <- as.integer(format(as.Date(date), "%Y")) - as.integer(as.integer(format(as.Date(date), "%m")) < 7)
      fixture$completed <- FALSE; fixture$home_score <- fixture$away_score <- NA_real_
      fixture$neutral_site <- FALSE; fixture$season_type <- 2L; fixture$cup_final <- FALSE
      fixture$tipoff_utc <- NA_character_; fixture$status <- "STATUS_SCHEDULED"; fixture$hypothetical <- TRUE
    } else fixture$hypothetical <- FALSE
    horizon <- "hypothetical"
    if (!is.null(game)) {
      tip <- as.POSIXct(game$tipoff_utc, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
      horizon <- if (as.numeric(difftime(tip, Sys.time(), units = "mins")) <= 120) "final120" else "early"
    }
    live <- if (is.null(basketball_model()) || !is.null(basketball_error())) list(ready = FALSE, reason = basketball_error()) else
      tryCatch(basketball_live_context(fixture, history()), error = function(e) list(ready = FALSE, reason = conditionMessage(e)))
    report_time <- if (length(live$report_time) == 1L && !is.na(live$report_time))
      as.POSIXct(live$report_time, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC") else as.POSIXct(NA, tz = "UTC")
    timestamp_valid <- !is.null(game) && !is.na(report_time) && report_time <= tip - 120*60 &&
      report_time <= Sys.time() && as.numeric(difftime(Sys.time(), report_time, units = "hours")) <= 24
    injury_allowed <- !is.null(game) && identical(horizon, "final120") && isTRUE(live$injury_ready) && timestamp_valid
    if (isTRUE(live$injury_ready) && !timestamp_valid) {
      live$injury_ready <- FALSE
      live$injury_reason <- "The availability timestamp is missing, future-dated, stale or after the fixed report cutoff; core/frozen inputs apply."
    }
    if (!is.null(game)) {
      block <- game_block_reason(game)
      if (!is.null(block)) return(list(available = FALSE, reason = block))
    }
    parts <- c(if (is.null(game)) "hypothetical" else "scheduled",
      as.character(home), as.character(away), as.character(date),
      if (!is.null(game)) unlist(lapply(c("game_id", "neutral_site", "tipoff_utc", "completed", "status", "season_type", "cup_final"),
        function(field) as.character(game[[field]])), use.names = FALSE))
    parts <- c(parts, horizon, basketball_model()$model_sha256, as.character(live$ready),
      as.character(live$injury_ready), as.character(live$report_time), as.character(live$retrieved_at), live$reason)
    key <- paste0(nchar(parts), ":", parts, collapse = "|")
    if (exists(key, envir = inference_cache$values, inherits = FALSE))
      return(get(key, envir = inference_cache$values, inherits = FALSE))
    tryCatch({
      context <- history()
      if (!is.null(game)) {
        # Append only this game, so unrelated unknown venue flags cannot invalidate it.
        context <- model_games(context)
        scheduled <- model_games(game)
        context <- context[context$game_id != scheduled$game_id, , drop = FALSE]
        context <- dplyr::bind_rows(context, scheduled)
      }
      result <- predict_matchup(model(), context, home, away, date)
      result$coverage <- forecast_coverage(context, home, away, date)
      result$model_id <- paste(model()$selected_model, unname(tools::md5sum("data/model.rds")), sep = ":")
      result$win_method <- model()$selected_model; result$win_tier <- "frozen_reference"
      result$score <- if (is.null(score_model())) list(available = FALSE, reason = score_error()) else
        predict_score_matchup(score_model(), context, home, away, date,
          neutral_site = if (is.null(game)) FALSE else game$neutral_site)
      if (isTRUE(result$score$available)) result$score$model_id <- paste0("score:",
        score_model()$selected_model, ":", unname(tools::md5sum("data/score_model.rds")))
      selected <- if (isTRUE(live$ready) && !is.null(basketball_model())) tryCatch(
        predict_basketball_v2(basketball_model(), live$features, if (injury_allowed) live$injury_features else NULL),
        error = function(e) list(win_available = FALSE, score_available = FALSE, win_reason = conditionMessage(e), score_reason = conditionMessage(e))) else
        list(win_available = FALSE, score_available = FALSE, win_reason = live$reason, score_reason = live$reason)
      result <- apply_basketball_v2_result(result, selected, basketball_model(), horizon, injury_allowed,
        source_context = c(live[c("retrieved_at", "source_ids", "report_time", "injury_ready", "injury_reason", "horizon", "pending_games", "failures")],
          list(features = live$features, injury_features = if (injury_allowed) live$injury_features else NULL)))
      if (!is.null(game)) {
        block <- game_block_reason(game)
        if (!is.null(block)) return(list(available = FALSE, reason = block))
      }
      if (isTRUE(result$available)) assign(key, result, envir = inference_cache$values)
      result
    }, error = function(e)
      list(available = FALSE, reason = paste("Estimate unavailable:", conditionMessage(e))))
  }
  estimate_ui <- function(result, home, away, compact = FALSE, explain_chance = !compact,
                          reason_text = result$reason, game = NULL, fallback_badges = TRUE) {
    if (!isTRUE(result$available) || length(result$probability) != 1 || !is.finite(result$probability))
      return(tagList(team_score_rows(home, away, game = game, fallback_badges = fallback_badges),
        empty_message("Win chance unavailable", result$reason),
        if (isTRUE(result$score$available)) score_preview_ui(result$score, home, away, NA_real_)))
    p <- min(1, max(0, result$probability))
    drivers <- if (isTRUE(result$research$win_active)) NULL else logistic_drivers(model(), result, game)
    explanation <- if (isTRUE(result$research$win_active)) {
      tagList(tags$p(paste(basketball_method_label(if (is.null(result$win_family)) result$win_method else result$win_family), "·", result$research$win_tier, "inputs ·", result$research$version)),
        if (grepl("ridge|ols", if (is.null(result$win_family)) result$win_method else result$win_family)) basketball_contributions_ui(result$win_contributions,
          stats::qlogis(p), "Actual win-model contributions") else tagList(tags$p("This nonlinear model does not provide a certified per-feature attribution. Input context is not feature importance."),
            basketball_context_ui(result$win_context, "Win model inputs")))
    } else if (!is.null(drivers)) {
      order <- order(abs(drivers$contribution), decreasing = TRUE)
      toward <- function(home_side) {
        indices <- order[if (home_side) drivers$contribution[order] > 1e-10 else drivers$contribution[order] < -1e-10]
        if (!length(indices)) return(NULL)
        tags$p(class = "driver-summary", tags$strong(paste0("For ", if (home_side) home else away, ": ")),
          paste0(paste(head(drivers$signal[indices], 2L), collapse = ", "), "."))
      }
      tags$div(class = "forecast-explanation", tags$p(class = "explanation-label", "The model’s strongest signals"),
        if (p == .5) tags$p("The signals balance out; neither team has an edge."),
        toward(p >= .5), toward(p < .5))
    } else if (identical(model()$selected_model, "home_baseline"))
      tags$p("This estimate uses the historical home-team win rate, rather than team-specific signals.") else NULL
    factor_rows <- if (is.data.frame(result$factors) && nrow(result$factors)) lapply(seq_len(nrow(result$factors)), function(i) {
      factor <- result$factors$factor[i]; value <- result$factors$value[i]
      unit <- switch(factor, "Prior rating difference" = "rating units", "Recent scoring margin difference" = "points",
        "Rest difference" = "days", "Back-to-back difference" = "indicator", "units")
      label <- switch(factor, "Prior rating difference" = "Result-based rating", "Recent scoring margin difference" = "Recent scoring margin",
        "Rest difference" = "Rest", "Back-to-back difference" = "Back-to-back status", factor)
      tags$div(class = "factor-row", tags$div(class = "factor-heading", tags$strong(label),
        tags$span(class = "factor-value", if (factor %in% c("Rest difference", "Back-to-back difference")) sprintf("%+.0f", value) else sprintf("%+.1f", value), " ", unit)),
        tags$p(factor_sentence(factor, value, home, away)))
    }) else NULL
    tagList(team_score_rows(home, away, p, game, fallback_badges),
      tags$div(class = "probability-labels", tags$span("Home win chance"),
        tags$span(class = "bar-midpoint-label", `aria-hidden` = "true", "50%"), tags$span("Away win chance")),
      tags$div(class = "probability-track", `aria-hidden` = "true",
        tags$span(class = paste("probability-side", if (p > .5) "is-favored"), style = paste0("width:", 100*p, "%")),
        tags$span(class = paste("probability-side", if (p < .5) "is-favored"), style = paste0("width:", 100*(1-p), "%"))),
      if (p == .5) tags$p(class = "favorite-label", "Even matchup · 50.0% win chance each"),
      if (!is.null(result$research)) {
        if (isTRUE(result$research$win_retained) && isTRUE(result$research$score_retained))
          tags$p(class = "v2-model-status", "V2 research: original win and score models retained") else
          tags$p(class = "v2-model-status", "Working research V2 · Win: ",
            if (isTRUE(result$research$win_active)) paste(basketball_method_label(if (is.null(result$win_family)) result$win_method else result$win_family), result$research$win_tier) else if (isTRUE(result$research$win_retained)) "original specification retained" else "earlier-model fallback",
            " · Score: ", if (isTRUE(result$research$score_active)) paste(basketball_method_label(if (is.null(result$score$family)) result$score$method else result$score$family), result$research$score_tier) else if (isTRUE(result$research$score_retained)) "original specification retained" else "earlier-model fallback")
      },
      score_preview_ui(result$score, home, away, p),
      tags$details(class = "estimate-details", tags$summary("Why this estimate"),
        explanation,
        if (explain_chance) tags$p(class = "chance-meaning", paste0("About ", floor(100*max(p,1-p)+.5),
          " wins in 100 similar games ", if (p == .5) "for either team" else "for the favorite",
          ", if these percentages prove reliable. Any one game can go either way.")),
        tags$p(class = "estimate-note", if (identical(result$research$win_tier, "injury"))
          "Verified, timestamped report proxies are active. They are conditional exposure estimates, not causal player value or confirmed lineups." else
          "Current player reports and news do not change this core or earlier-model estimate."),
        if (!is.null(result$research)) tagList(tags$p("Win tier: ", result$research$win_tier, " · ", result$research$win_reason),
          tags$p("Score tier: ", result$research$score_tier, " · ", result$research$score_reason),
          tags$p("Win inputs: ", if (isTRUE(result$research$win_active)) gsub("_", " ", result$research$win_bundle) else "earlier frozen inputs",
            " · Score inputs: ", if (isTRUE(result$research$score_active)) gsub("_", " ", result$research$score_bundle) else "earlier frozen inputs"),
          if (!is.null(result$research$sources$injury_reason)) tags$p("Availability tier: ", result$research$sources$injury_reason),
          tags$p("Research version: ", result$research$version, " · Source retrieved: ", time_label(result$research$sources$retrieved_at)),
          tags$p("Availability report published: ", time_label(result$research$sources$report_time))),
        if (!is.null(result$coverage)) tags$p(class = "input-coverage", "Inputs through ", result$coverage$inputs_through),
        tags$details(class = "input-details", tags$summary("See all inputs"),
        if (!is.null(result$coverage)) tags$p(class = "input-coverage", "Earlier games this season: ",
          home, " ", result$coverage$home_games, " · ", away, " ", result$coverage$away_games),
        if (isTRUE(result$research$win_active)) tags$p("The earlier-result context below is not a certified attribution or a complete list of V2 model inputs."),
        if (length(factor_rows)) tagList(tags$p(class = "factor-direction", "Factor differences · home − away"), tags$div(class = "factor-list", factor_rows),
          tags$details(class = "factor-definitions", tags$summary("Factor definitions"), tags$dl(lapply(seq_len(nrow(result$factors)), function(i)
            tagList(tags$dt(result$factors$factor[i]), tags$dd(result$factors$description[i],
              if (result$factors$factor[i] == "Prior rating difference") " Rating units describe team strength from earlier results, not scoring points. The fitted model learns how much this rating gap affects its win estimate.")))))),
        tags$p(class = "estimate-note", reason_text))))
  }
  integrity_notice <- reactive({
    if (is.null(integrity_error())) return(NULL)
    tags$div(class = "empty-state", role = "alert", tags$h3("Forecasts withheld"),
      tags$p(integrity_error()), tags$p("Restore the recorded experiment files, then refresh feeds. Cached schedule and news browsing remains available."))
  })
  output$integrity_status <- renderUI(integrity_notice())
  output$method_integrity_status <- renderUI(integrity_notice())
  output$date_label <- renderUI({
    games <- schedule_feed()$data
    tags$p(format(current_day(), "%a, %b %d"), if (!is.null(games)) paste(" ·", nrow(games), "games") else "")
  })
  output$today_freshness <- renderUI({
    feed <- schedule_feed(); h <- history()
    state <- if (is.null(feed$data)) "Schedule unavailable" else if (isTRUE(feed$stale) || !is.null(feed$error)) "Schedule cached / stale" else "Schedule refreshed"
    prior <- if (!is.null(h)) as.Date(h$game_date[h$completed & as.Date(h$game_date) < current_day()]) else as.Date(character())
    through <- if (length(prior)) format(max(prior), "%b %d, %Y") else "unknown"
    issue <- if (is.null(h) || !is.null(recent_history_error(h))) " · Recent results unavailable; forecasts withheld" else ""
    retrieved <- time_label(feed$retrieved_at)
    if (startsWith(retrieved, format(today_ny(), "%b %d, %Y"))) retrieved <- sub("^.* · ", "", retrieved)
    tags$p(class = "today-freshness", role = "status", paste0(
      if (state != "Schedule refreshed") paste0(state, " · ") else "", "Fetched ", retrieved,
      " · Results through ", through, issue))
  })
  output$schedule_status <- renderUI(feed_status(schedule_feed(), "ESPN schedule"))
  output$news_status <- renderUI(feed_status(news_feed(), "ESPN news"))
  output$availability_status <- renderUI(tagList(feed_status(availability_feed(), "Sleeper injury catalogue"),
    tags$p(class = "feed-status", "Daily snapshot · injury report time unknown · not a live notification feed. Reports do not change the frozen win estimate.")))
  output$team_identity_status <- renderUI(feed_status(team_identity_feed(), "ESPN team logos"))
  output$history_status <- renderUI({
    h <- history()
    if (is.null(h)) return(tags$p(role = "status", "Historical results unavailable; estimates cannot be calculated."))
    times <- attr(h, "result_snapshot_times")
    tagList(feed_status(list(retrieved_at = attr(h, "coverage_checked_at"),
      stale = !is.null(attr(h, "recent_feed_error")), error = attr(h, "recent_feed_error")), "Standings coverage checked"),
      tags$p("Results through means the latest completed game dated before today. Same-day results are excluded. Counts checked means team wins and losses match ESPN standings; this checks coverage, not independent source accuracy."),
      if (length(times)) tags$ul(lapply(seq_along(times), function(i)
        tags$li(paste(format(as.Date(paste0(names(times)[i], "01"), "%Y%m%d"), "%B %Y"),
          "results · retrieved", time_label(times[i]))))))
  })
  output$save_status <- renderUI(if (save_failed()) tags$p(role = "status", "A local forecast record could not be saved. Displayed estimates remain available."))
  observeEvent(list(schedule_feed(), history(), model(), cohort_lock()), {
    feed <- schedule_feed(); games <- feed$data
    if (is.null(games) || !nrow(games)) return()
    failed <- FALSE
    lock <- cohort_lock()
    source <- prospective_source_context(feed, history())
    observed <- FALSE
    if (!is.null(lock)) observed <- tryCatch({ prospective_observe(lock, games, source); TRUE }, error = function(e) {
      cohort_error(conditionMessage(e)); failed <<- TRUE; FALSE
    })
    issued <- stats::setNames(rep(FALSE, nrow(games)), as.character(games$game_id))
    reasons <- stats::setNames(rep("forecast_unavailable", nrow(games)), as.character(games$game_id))
    model_id <- if (is.null(model())) "unavailable" else paste(model()$selected_model,
      unname(tools::md5sum("data/model.rds")), sep = ":")
    model_ids <- stats::setNames(rep(model_id, nrow(games)), as.character(games$game_id))
    for (i in seq_len(nrow(games))) {
      game <- games[i, , drop = FALSE]
      tip <- as.POSIXct(game$tipoff_utc, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
      horizon <- if (!is.na(tip) && as.numeric(difftime(tip, Sys.time(), units = "mins")) <= 120) "final120" else "early"
      model_ids[game$game_id] <- if (!is.null(lock)) paste(lock$lock_id, "win", horizon, sep = ":") else paste("legacy-coverage", model_id, "win", horizon, sep = ":")
      block <- game_block_reason(game)
      if (is.null(block) && (isTRUE(feed$stale) || !is.null(feed$error))) block <- "schedule_stale_or_unavailable"
      result <- if (is.null(block)) infer(game$home_id, game$away_id, game$game_date, game = game) else
        list(available = FALSE, reason = block, score = list(available = FALSE, reason = block))
      if (observed) {
        lineage <- c(source, list(research = result$research, inputs_through = result$coverage$inputs_through,
          actual_win_model_id = result$model_id, score_metadata = result$score))
        for (target in c("win", "score")) {
          forecast <- if (target == "win") list(available = isTRUE(result$available), probability = result$probability,
            model_id = result$model_id, tier = if (is.null(result$win_tier)) "frozen_reference" else result$win_tier,
            reason = if (isTRUE(result$available)) result$research$win_reason else result$reason) else {
              value <- result$score
              if (is.null(value)) value <- list(available = FALSE, reason = "Score output unavailable")
              if (is.null(value$tier)) value$tier <- "frozen_reference"
              value
            }
          attempt <- tryCatch(prospective_issue(lock, game, target, forecast, lineage), error = function(e) {
            cohort_error(conditionMessage(e)); list(saved = FALSE, reason = "local_write_error")
          })
          if (isTRUE(forecast$available) && !isTRUE(attempt$saved) && !identical(attempt$reason, "first_issuance_already_preserved")) failed <- TRUE
        }
      }
      if (!isTRUE(result$available)) { reasons[game$game_id] <- result$reason; next }
      ok <- tryCatch(save_prediction(game, result$probability, result$model_id,
        inputs = list(factors = result$factors, neutral_site = game$neutral_site,
          model_cutoff = if (isTRUE(result$research$win_active)) basketball_model()$cutoff_date else model()$cutoff_date,
          coverage_verified = isTRUE(attr(history(), "coverage_verified")),
          coverage_checked_at = attr(history(), "coverage_checked_at"),
          results_snapshot_times = attr(history(), "result_snapshot_times"),
          history_cutoff = result$coverage$inputs_through, season_game_counts = result$coverage,
          recent_retrieved_at = attr(history(), "recent_retrieved_at"),
          recent_feed_error = attr(history(), "recent_feed_error"),
          research_v2 = result$research, actual_win_model_id = if (is.null(result$source_model_id)) result$model_id else result$source_model_id, research_deployment_id = if (is.null(lock)) NULL else lock$lock_id, experimental_score = result$score)), error = function(e) FALSE)
      if (!isTRUE(ok)) failed <- TRUE
      issued[game$game_id] <- isTRUE(ok)
      reasons[game$game_id] <- if (isTRUE(ok)) "issued" else "ledger_write_failed"
    }
    for (i in seq_len(nrow(games))) tryCatch(record_schedule_coverage(games[i, , drop = FALSE],
      unname(model_ids[games$game_id[i]]), issued[games$game_id[i]], reasons[games$game_id[i]]), error = function(error) { failed <<- TRUE })
    if (observed) cohort_revision(cohort_revision() + 1L)
    save_failed(failed)
  }, priority = 100)
  output$schedule <- renderUI({
    clock(); feed <- schedule_feed(); games <- feed$data
    if (is.null(games)) return(empty_message("Schedule unavailable", "Refresh feeds to try again. No games or estimates have been invented."))
    if (!nrow(games)) return(empty_message("No games listed", "The source returned no games for today."))
    if (!is.null(input$schedule_team) && input$schedule_team != "__all__")
      games <- games[games$home_id == input$schedule_team | games$away_id == input$schedule_team, , drop = FALSE]
    if (!nrow(games)) return(empty_message("No matching games", "Choose All teams or another team."))
    games <- games[order(games$tipoff_utc), , drop = FALSE]
    blocks <- lapply(seq_len(nrow(games)), function(i) game_block_reason(games[i, , drop = FALSE]))
    results <- lapply(seq_len(nrow(games)), function(i) {
      game <- games[i, , drop = FALSE]
      if (is.null(blocks[[i]])) infer(game$home_id, game$away_id, game$game_date, game = game) else NULL
    })
    available <- vapply(results, function(result) isTRUE(result$available) || isTRUE(result$score$available), logical(1))
    withheld_reason <- function(i) if (!is.null(blocks[[i]])) blocks[[i]] else results[[i]]$reason
    distinct_reasons <- unique(vapply(which(!available), withheld_reason, character(1)))
    shared_reason <- if (length(distinct_reasons) == 1L) distinct_reasons else NULL
    report_button <- function(game) tags$button(type = "button", class = "btn game-context-button", `data-game-id` = game$game_id,
      `aria-label` = paste("Player reports for", game$away_team, "and", game$home_team),
      onclick = "Shiny.setInputValue('context_game', this.dataset.gameId, {priority: 'event'}); window.scrollTo(0, 0)", "Player reports")
    render_game <- function(i) {
      game <- games[i, , drop = FALSE]; result <- results[[i]]
      metadata <- matchup_metadata(games, game$home_id, game$away_id, team_identity_feed()$data)
      for (field in names(metadata)) game[[field]] <- metadata[[field]]
      matchup_label <- paste(game$away_team, if (isTRUE(game$neutral_site)) "vs" else "at", game$home_team)
      full_tipoff <- time_label(game$tipoff_utc)
      heading <- tags$div(class = "game-heading", tags$p(tags$time(datetime = game$tipoff_utc, title = full_tipoff,
        sub("^.* · ", "", full_tipoff))), tags$span(class = "game-status", gsub("_", " ", sub("^STATUS_", "", game$status), fixed = TRUE)))
      if (!available[i]) return(tags$article(class = "game-row is-secondary", `aria-label` = matchup_label,
        tags$h4(class = "secondary-matchup", matchup_label), heading,
        if (is.null(shared_reason)) tags$p(class = "withheld-note", "No pregame estimate: ", withheld_reason(i)), report_button(game)))
      tags$article(class = "game-row", `aria-label` = matchup_label, tags$h4(class = "visually-hidden", matchup_label), heading,
        if (isTRUE(game$neutral_site)) tags$p(class = "venue-note", "Neutral venue · home-court advantage suppressed"),
        estimate_ui(result, game$home_team, game$away_team, compact = TRUE, explain_chance = TRUE, game = game), report_button(game))
    }
    tagList(if (any(available)) tags$section(class = "slate-section", tags$h3("Upcoming pregame estimates"),
      tags$div(class = "game-list", lapply(which(available), render_game))),
      if (any(!available)) tags$section(class = "slate-section secondary-slate", tags$h3("Other games · no pregame estimate"),
        if (!is.null(shared_reason)) tags$p(class = "withheld-note", shared_reason),
        tags$div(class = "game-list game-list-secondary", lapply(which(!available), render_game))))
  })

  output$availability <- renderUI({
    source_rows <- availability_feed()$data
    rows <- source_rows
    if (is.null(rows) || !nrow(rows)) return(empty_message("Availability unknown", "No player reports are available. This does not mean every player is healthy or expected to play."))
    selected <- input$availability_team
    if (is.null(selected) || selected == "__today__") {
      games <- schedule_feed()$data
      if (is.null(games)) return(empty_message("Today’s teams unavailable", "Refresh the schedule or choose All teams to browse source reports."))
      rows <- rows[as.character(rows$team_id) %in% c(as.character(games$home_id), as.character(games$away_id)), , drop = FALSE]
    } else if (selected == "__matchup__") {
      game <- selected_context_game()
      if (is.null(game)) return(empty_message("Choose a game", "Use Player reports beside a game on Today to view both teams."))
      rows <- rows[as.character(rows$team_id) %in% c(as.character(game$home_id), as.character(game$away_id)), , drop = FALSE]
    } else if (selected != "__all__") rows <- rows[!is.na(rows$team_id) & as.character(rows$team_id) == selected, , drop = FALSE]
    if (!nrow(rows)) return(empty_message("No matching player reports", "Availability is unknown for players without a report. Try another team filter."))
    total <- nrow(rows)
    if (!isTRUE(input$availability_all)) rows <- head(rows, 8)
    status_text <- function(row) {
      raw <- row$reported_status
      if (length(raw) != 1L || is.na(raw) || !nzchar(trimws(raw)))
        "Original source status unavailable; refresh required" else as.character(raw)
    }
    report_detail <- function(row) {
      detail <- row$detail
      if (length(detail) != 1L || is.na(detail) || !nzchar(detail)) detail <- "No source comment provided."
      evidence <- NULL
      if (isTRUE(row$identity_conflict)) {
        present <- function(x) length(x) == 1L && !is.na(x) && nzchar(trimws(x))
        if (present(row$athlete_id) && "athlete_id" %in% names(source_rows)) {
          matching <- !is.na(source_rows$athlete_id) & source_rows$athlete_id == row$athlete_id
        } else if (present(row$athlete) && present(row$team_id)) {
          matching <- !is.na(source_rows$athlete) & !is.na(source_rows$team_id) &
            trimws(source_rows$athlete) == trimws(row$athlete) & source_rows$team_id == row$team_id
        } else matching <- rep(FALSE, nrow(source_rows))
        other <- source_rows[matching, , drop = FALSE]
        evidence <- tags$details(tags$summary("Conflicting same-player reports · availability unknown"),
          if (nrow(other)) tags$ul(lapply(seq_len(nrow(other)), function(j) tags$li(
            paste(status_text(other[j, , drop = FALSE]), "·", time_label(other$reported_at[j]), "·",
              if (is.na(other$detail[j])) "No source comment" else other$detail[j]))))
          else tags$p("Conflicting evidence is unavailable in this cache. Refresh reports."))
      }
      sleeper <- "provider" %in% names(row) && identical(row$provider, "Sleeper")
      tagList(tags$p(class = "source-comment", tags$span(class = "comment-label",
        if (sleeper) "Sleeper injury detail" else "Source player-news comment · may be unrelated to availability"), detail),
        if (sleeper && "news_updated_at" %in% names(row) && !is.na(row$news_updated_at))
          tags$p(class = "report-metadata", "Source news updated ", time_label(row$news_updated_at), " · not an injury-report timestamp"), evidence,
        if (isTRUE(row$comment_conflict)) tags$p("The source status and comment may differ. Current availability is unknown; both are shown above."))
    }
    tagList(if (total > 8L) checkboxInput("availability_all", paste("Show all", total, "matching player reports"), isTRUE(isolate(input$availability_all))),
      tags$p(class = "feed-status", paste("Showing", nrow(rows), "of", total, "matching reports.",
      if (identical(selected, "__matchup__") && !is.null(selected_context_game())) paste(selected_context_game()$away_team, "and", selected_context_game()$home_team) else "")),
      tags$div(class = "player-reports", lapply(seq_len(nrow(rows)), function(i)
        tags$article(class = "player-report",
          tags$div(class = "player-heading", tags$h4(rows$athlete[i]),
            tags$span(class = "source-status", "Source status: ", status_text(rows[i, , drop = FALSE]))),
          tags$p(class = "report-metadata", tags$span(rows$team[i]), tags$span(paste("Reported", time_label(rows$reported_at[i]), "·", report_age_label(rows$reported_at[i])))),
          report_detail(rows[i, , drop = FALSE]),
          if ("player_news_url" %in% names(rows) && safe_link(rows$player_news_url[i]))
            tags$a(class = "player-source-link", href = rows$player_news_url[i], target = "_blank", rel = "noopener noreferrer",
              paste("ESPN player news:", rows$athlete[i]))))))
  })
  output$news_controls <- renderUI({
    rows <- news_feed()$data
    if (is.null(rows) || nrow(rows) <= 6L) return(NULL)
    checkboxInput("news_all", paste("Show all", nrow(rows), "headlines"), isTRUE(isolate(input$news_all)))
  })
  output$news <- renderUI({
    rows <- news_feed()$data
    if (is.null(rows) || !nrow(rows)) return(empty_message("No news available", "Refresh feeds to request the latest source headlines."))
    total <- nrow(rows)
    if (!isTRUE(input$news_all)) rows <- head(rows, 6)
    tagList(tags$p(class = "feed-status", paste("Showing", nrow(rows), "of", total, "headlines.")), tags$ul(class = "news-list", lapply(seq_len(nrow(rows)), function(i) tags$li(
      if (safe_link(rows$url[i])) tags$a(href = rows$url[i], rows$headline[i], target = "_blank", rel = "noopener noreferrer") else tags$span(rows$headline[i]),
      tags$p(class = "feed-status", paste("ESPN · published", time_label(rows$published[i])))))))
  })
  output$date_help <- renderUI(tags$p(class = "feed-status", paste("Allowed:", date_range_label(current_day()))))
  comparison <- eventReactive(input$compare, {
    date <- as.Date(input$matchup_date)
    if (!length(date) || is.na(date) || date < today_ny() || date > today_ny() + 7)
      return(list(available = FALSE, reason = paste0(
        if (length(date) && !is.na(date)) paste0("You chose ", format(date, "%b %d, %Y"), ". ") else "Enter a date. ",
        "Choose ", date_range_label(), ".")))
    list(result = infer(input$home, input$away, date), home = input$home, away = input$away, date = date,
      revision = data_revision(), calculated_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
  })
  output$custom_result <- renderUI({
    if (!is.null(integrity_error())) return(empty_message("Comparison withheld", integrity_error()))
    if (is.null(model()) || is.null(history())) return(empty_message("Comparison unavailable", "A verified model and recent historical results are required."))
    freshness_error <- recent_history_error(history())
    if (!is.null(freshness_error)) return(empty_message("Comparison withheld", freshness_error))
    if (!length(teams())) return(empty_message("Teams unavailable", "Historical data is needed to populate team choices."))
    if (identical(input$home, input$away)) return(tags$p(role = "alert", "Choose two different teams."))
    if (!input$compare) return(empty_message("Choose a matchup", "Select two teams and a date, then compare."))
    # Hide the previous answer as soon as any input changes.
    comparison_value <- comparison()
    if (!is.null(comparison_value$reason)) return(empty_message("Estimate unavailable", comparison_value$reason))
    if (!identical(comparison_value$revision, data_revision()))
      return(empty_message("Data refreshed", "Select Compare matchup again to calculate with the refreshed model and results."))
    if (comparison_value$date < current_day())
      return(empty_message("Comparison expired", "Choose today or a date within the next seven days and compare again."))
    if (!identical(comparison_value$home, input$home) || !identical(comparison_value$away, input$away) ||
        !identical(comparison_value$date, as.Date(input$matchup_date)))
      return(empty_message("Matchup changed", "Select Compare matchup to calculate this comparison."))
    tags$section(class = "comparison-scorecard", `aria-label` = "Hypothetical matchup result",
      tags$h3(paste(names(teams())[match(input$away, teams())], "at", names(teams())[match(input$home, teams())])),
      tags$div(class = "comparison-metadata", tags$p(paste("Hypothetical game date:", format(comparison_value$date, "%b %d, %Y"))),
        tags$p(paste("Calculated:", time_label(comparison_value$calculated_at)))),
      estimate_ui(comparison_value$result, names(teams())[match(input$home, teams())], names(teams())[match(input$away, teams())],
        game = matchup_metadata(schedule_feed()$data, input$home, input$away, team_identity_feed()$data), fallback_badges = FALSE,
        reason_text = paste("Using results through", comparison_value$result$coverage$inputs_through,
          "for this hypothetical", format(comparison_value$date, "%B %d, %Y"),
          "matchup. Injuries, lineups and news are not model inputs. Factors show context, not causes.")))
  })
  output$model_status <- renderUI({
    m <- model()
    if (is.null(m)) return(empty_message("Trained model unavailable", "Candidate results will appear after the historical experiment finishes."))
    tagList(tags$p(paste("Selected model:", m$selected_model, "· fitted through", m$cutoff_date)), tags$p(m$selection_rule))
  })
  benchmark <- reactive({
    clock()
    if (!is.null(integrity_error())) return(NULL)
    read_local("data/benchmark.json", function(path) jsonlite::read_json(path, simplifyVector = TRUE))
  })
  report_table <- function(caption, headings, rows) {
    tags$div(class = "table-scroll", tabindex = "0", role = "region", `aria-label` = caption,
      tags$table(class = "table", tags$caption(caption),
        tags$thead(tags$tr(lapply(headings, tags$th, scope = "col"))), tags$tbody(rows)))
  }
  output$basketball_scope <- renderUI({
    selected <- basketball_model()
    retained <- !is.null(selected) && identical(selected$selected$win, "frozen_reference") &&
      identical(selected$selected$score, "frozen_reference") && !length(selected$injury_fits)
    tags$p(class = "model-scope-note", if (retained)
      "Basketball additions were evaluated; original win and score specifications remain active. Sleeper reports and replacement scenarios remain context." else
      "Sleeper reports remain context. Active or retained models are identified on each card; no confirmed lineup is assumed.")
  })
  output$basketball_method <- renderUI({
    report <- basketball_report()
    if (is.null(report) || is.null(basketball_model())) return(empty_message("Working research V2 unavailable",
      paste("Earlier verified models remain the fallback.", basketball_error())))
    number <- function(x, digits = 3) if (length(x) == 1L && is.finite(x)) formatC(x, digits = digits, format = "f") else "Unavailable"
    primary <- function(summary, target) if (target == "win") summary$log_loss else summary$team_mae
    entries <- report$summaries
    rows <- lapply(entries, function(entry) {
      target <- entry$target
      tags$tr(tags$td(if (entry$split == "assessment") "2025–26 retrospective assessment" else "2024–25 development"),
        tags$td(if (target == "win") "Win chance" else "Expected points"), tags$td(gsub("_", " ", entry$model)),
        tags$td(entry$observed), tags$td(entry$issued), tags$td(entry$withheld),
        tags$td(number(primary(entry$own, target))), tags$td(entry$common_reference_n),
        tags$td(number(primary(entry$common_candidate, target))), tags$td(number(primary(entry$common_frozen, target))),
        tags$td(entry$all_observed_fallback_pipeline$n), tags$td(number(primary(entry$all_observed_fallback_pipeline, target))),
        tags$td(paste(number(entry$paired_common_reference$mean), "[", number(entry$paired_common_reference$lower), ",", number(entry$paired_common_reference$upper), "]")))
    })
    cal_key <- paste("assessment", "win", if (isTRUE(report$injury$win$promoted)) "injury_addon" else report$selected$win, sep = ":")
    selected_summary <- entries[[cal_key]]
    calibration <- selected_summary$own$calibration
    if (!is.null(calibration) && !is.data.frame(calibration)) calibration <- dplyr::bind_rows(calibration)
    retained <- identical(report$selected$win, "frozen_reference") && identical(report$selected$score, "frozen_reference") &&
      !isTRUE(report$injury$win$promoted) && !isTRUE(report$injury$score$promoted)
    tagList(tags$h3(if (retained) "Basketball V2 · original models retained" else "Basketball V2 · working research"),
      if (retained) tags$p("The original win and expected-score specifications were retained. Added fundamentals, player, style and availability inputs were evaluated for research; they are not active forecast inputs."),
      if (!is.null(report$selection$win$common_n)) tags$p(paste("Matched development games — win:", report$selection$win$common_n,
        "· score:", report$selection$score$common_n, "· fixed minimum:", report$configuration$minimum_common_development_games,
        ". The threshold was not changed.")),
      if (!is.null(report$injury$win$matched_n)) tags$p(paste("Availability comparison — win:", report$injury$win$matched_n,
        "eligible /", report$injury$win$addon_metrics$n, "issued; score:", report$injury$score$matched_n,
        "eligible /", report$injury$score$addon_metrics$n, "issued. Minimum matched development requirement:",
        report$configuration$injury_tier$minimum_development_games, ". Neither an unknown report nor a missing player is treated as healthy.")),
      tags$p(paste("Win model:", basketball_method_label(report$selected$win), "· Score model:", basketball_method_label(report$selected$score))),
      if (isTRUE(report$injury$win$promoted) || isTRUE(report$injury$score$promoted)) tags$p("Late verified-report method — win: ",
        if (isTRUE(report$injury$win$promoted)) basketball_method_label(report$injury$win$family) else "not promoted", " · score: ",
        if (isTRUE(report$injury$score$promoted)) basketball_method_label(report$injury$score$family) else "not promoted"),
      tags$p("All historical seasons were previously examined. The 2025–26 post-selection assessment is retrospective, not a fresh untouched test or evidence of future accuracy. Win and score targets were selected separately on development games."),
      tags$p(paste("Version:", report$version, if (retained) "· Retained artifact / historical checkpoint cutoff" else "· Research fit cutoff", report$cutoff_date, "· Report generated", time_label(report$generated_at))),
      tags$p(paste("Timestamped availability tier promoted — win:", if (isTRUE(report$injury$win$promoted)) "yes" else "no", "· score:", if (isTRUE(report$injury$score$promoted)) "yes" else "no",
        ". Live use requires verified reports in the final 120 minutes before tipoff; otherwise core or earlier models apply. Daily Sleeper publication times are never substituted.")),
      tags$details(tags$summary("V2 comparisons, coverage & calibration"),
        tags$p("Primary error is log loss for win chance and mean absolute point error per team for scores; lower is better. Own-coverage errors use different fixture sets and must not rank candidates. Matched columns compare the same fixtures. The fallback column includes the earlier model when a candidate was unavailable."),
        report_table("V2 retrospective metrics and issued/withheld coverage", c("Period", "Target", "Candidate", "Observed", "Issued", "Withheld", "Own error", "Matched games", "Matched error", "Matched frozen error", "Fallback issued", "Fallback-pipeline error", "Matched change vs frozen [95% range]"), rows),
        tags$p(paste("Source coverage:", report$sources$team_games, "team-box games and", report$sources$player_games, "player-box games out of", report$sources$requested, "indexed fixtures.")),
        tags$h4("Selected win tier · assessment calibration"),
        tags$p(paste("Available fixtures:", selected_summary$own$n, "· Calibration intercept:", number(selected_summary$own$calibration_intercept),
          "· slope:", number(selected_summary$own$calibration_slope))),
        if (is.data.frame(calibration)) report_table("Observed win rates on the selected tier’s available assessment fixtures", c("Probability bin", "Games", "Mean prediction", "Observed wins", "95% observed-rate interval"),
          lapply(seq_len(nrow(calibration)), function(i) {
            r <- calibration[i, ]
            percentage <- function(x) if (length(x) == 1L && is.finite(x)) sprintf("%.1f%%", 100*x) else "Unknown"
            tags$tr(tags$td(paste(percentage(r$lower), "to", percentage(r$upper))), tags$td(r$n), tags$td(percentage(r$mean_probability)),
              tags$td(percentage(r$observed_rate)), tags$td(paste(percentage(r$wilson_lower), "to", percentage(r$wilson_upper))))
          })),
        tags$p("Sparse-bin Wilson intervals use an independence approximation and do not measure uncertainty in one game. Repeated teams and dates can violate independence. Paired model comparisons use fixed seven-day calendar blocks; no model was reselected using assessment errors.")))
  })
  output$score_method <- renderUI({
    if (is.null(score_model())) return(empty_message("Score draft unavailable", score_error()))
    report <- read_local("data/score_benchmark.json", function(path) jsonlite::read_json(path, simplifyVector = TRUE))
    if (is.null(report)) return(NULL)
    metrics <- report$metrics
    tags$details(class = "score-study", tags$summary("Earlier score baseline · separate experimental study"),
      tags$p("Selected method: two ordinary least-squares linear regressions, one for combined points and one for home-minus-away margin. Team points are (total + margin)/2 and (total − margin)/2."),
      tags$p("All ten fixed candidates used the same 1,152 eligible 2024–25 development games; 78 early-season fixtures lacked enough history. OLS had the lowest average point error and was the simplest competitive fitted method."),
      report_table("Exploratory score comparison · lower point error is better", c("Method", "Average error per team, points"),
        lapply(seq_len(nrow(metrics)), function(i) tags$tr(tags$td(gsub("_", " ", metrics$model[i])),
          tags$td(if (is.finite(metrics$team_mae[i])) sprintf("%.3f", metrics$team_mae[i]) else "Unavailable")))),
      tags$p("These are development errors, not independent confirmation or a percentage accuracy. The roughly 0.15-point improvement over recent scoring averages is modest. Scores remain experimental; future confirmation, score ranges and simulation are pending."),
      tags$p("After selection, the score draft was fitted on all three examined seasons through April 12, 2026. It does not change the frozen win model and may favor a different team. Both models exclude injuries."))
  })
  model_label <- function(report, name) {
    value <- report$model_labels[[name]]
    if (is.null(value)) gsub("_", " ", name) else value
  }
  output$historical_summary <- renderUI({
    b <- benchmark()
    if (is.null(b)) return(empty_message("Historical results unavailable", "The verified report could not be loaded."))
    selected <- b$metrics[b$metrics$split == "holdout" & b$metrics$model == b$selected_model, , drop = FALSE]
    baseline <- b$metrics[b$metrics$split == "holdout" & b$metrics$model == "home_baseline", , drop = FALSE]
    if (nrow(selected) != 1L || nrow(baseline) != 1L) return(empty_message("Historical summary unavailable", "See the full report for available comparisons."))
    season_start <- as.integer(b$split_metadata$holdout_season)
    season <- sprintf("%d–%02d", season_start, (season_start + 1L) %% 100L)
    tagList(tags$h3("Historical test"), tags$p(class = "study-sample", paste(season, "·", selected$n, "games reserved for the final test")),
      tags$div(class = "historical-comparison",
        tags$div(tags$span("Model favored-team picks"), tags$strong(sprintf("%.1f%%", 100 * selected$accuracy)), tags$span("correct")),
        tags$div(tags$span("Baseline · always favored the home team"), tags$strong(sprintf("%.1f%%", 100 * baseline$accuracy)), tags$span("correct"))),
      tags$p("This is a small historical replay, not an archived live record or proof of future performance. The final test did not choose the model."))
  })
  output$benchmark <- renderUI({
    b <- benchmark()
    if (is.null(b) || !is.data.frame(b$metrics))
      return(empty_message("Benchmark report unavailable", "Verified candidate metrics require data/benchmark.json. No results have been invented."))
    metrics_table <- function(split, title) {
      values <- b$metrics[b$metrics$split == split, , drop = FALSE]
      rows <- lapply(seq_len(nrow(values)), function(i) {
        r <- values[i, ]
        tags$tr(tags$th(scope = "row", model_label(b, r$model)), tags$td(r$n),
          tags$td(sprintf("%.4f", r$log_loss)),
          tags$td(sprintf("%.4f–%.4f", r$log_loss_lower, r$log_loss_upper)),
          tags$td(sprintf("%.4f", r$brier)), tags$td(sprintf("%.1f%%", 100 * r$accuracy)),
          tags$td(sprintf("%.4f [%.4f, %.4f]", r$log_loss_difference_from_baseline, r$difference_lower, r$difference_upper)))
      })
      tagList(tags$h3(title), report_table(paste(title, "· all candidates scored on the same games"),
        c("Candidate", "Games", "Log loss", "95% interval", "Brier", "Accuracy", "Loss difference vs home baseline [95% interval]"), rows))
    }
    windows <- b$split_metadata$validation_windows
    tagList(tags$p(paste("Report generated:", time_label(b$generated_at))),
      tags$p(paste("Sample:", b$sample$games, "games from", b$sample$start, "through", b$sample$end,
        "·", b$sample$neutral_site_games, "neutral-site games ·", b$sample$excluded_incomplete_games, "incomplete games excluded.")),
      tags$p(paste("Frozen choice:", b$selected_model_label, "· selection recorded", time_label(b$selection_frozen_at))),
      tags$p(b$selection_rule),
      tags$p(paste("Validation season starts in", b$split_metadata$validation_season, "· holdout season starts in", b$split_metadata$holdout_season, "and ends", b$sample$end, "· holdout games:", b$split_metadata$holdout_n)),
      tags$p("Validation uses three expanding fits: later fits include earlier games from the middle season. It is not a single fit trained only on the first season."),
      if (is.data.frame(windows)) report_table("Chronological validation windows",
        c("Fit", "Training starts", "Training ends", "Training games", "Validation starts", "Validation ends", "Validation games"),
        lapply(seq_len(nrow(windows)), function(i) tags$tr(lapply(windows[i, c("fold", "training_start", "training_end", "training_n", "validation_start", "validation_end", "validation_n")], tags$td)))),
      metrics_table("validation", "Development validation · used for selection"),
      tags$p(paste("Holdout coefficients were fixed after development through", b$development_trained_through,
        "while rolling result-based features could update from prior game dates. Holdout outcomes did not choose the model.")),
      metrics_table("holdout", "Final holdout · evaluated after selection"),
      tags$p(paste("Production refit through", b$trained_through, "after the holdout evaluation. The production artifact is distinct from the development fits scored above.")),
      tags$h3("What uncertainty covers"), tags$p(b$uncertainty),
      tags$p("Whole-date resampling accounts for games sharing a date, but not all dependence across dates or repeated teams. These intervals describe this historical sample and do not establish future performance."),
      tags$details(tags$summary("Report limitations"), tags$ul(lapply(b$limitations, tags$li))))
  })
  diagnostics <- reactive({
    clock()
    if (is.null(benchmark())) return(NULL)
    d <- read_local("data/diagnostics.json", function(path) jsonlite::read_json(path, simplifyVector = TRUE))
    if (is.null(d) || !isTRUE(d$frozen_evidence$selection_unchanged)) return(NULL)
    expected <- unlist(d$frozen_evidence$files, use.names = TRUE)
    if (!length(expected) || any(!file.exists(names(expected))) ||
        anyNA(tools::md5sum(names(expected))) ||
        any(unname(tools::md5sum(names(expected))) != unname(expected))) return(NULL)
    d
  })
  calibration_rows <- reactive({
    b <- benchmark()
    if (is.null(b) || !is.data.frame(b$calibration)) return(NULL)
    d <- diagnostics()
    values <- if (!is.null(d) && is.data.frame(d$calibration)) d$calibration else b$calibration
    values[values$model == b$selected_model, , drop = FALSE]
  })
  output$calibration_heading <- renderUI({
    if (is.null(calibration_rows())) return(NULL)
    tagList(tags$h3(paste("Calibration ·", benchmark()$selected_model_label)),
      tags$p("Each point compares a probability bin’s average home-win estimate with its observed home-win rate. The diagonal is agreement. Vertical ranges show 95% Wilson intervals for the observed win rate, not uncertainty in an individual game’s probability. Sparse bins can have wide ranges; empty bins remain unknown."),
      tags$p("These descriptive intervals assume independent outcomes. Repeated teams, common dates and season changes can violate that assumption; they are not evidence of future calibration."),
      if (is.null(diagnostics())) tags$p(role = "status", "Observed-rate intervals are unavailable; the original calibration points and counts remain below."))
  })
  output$calibration_plot <- renderPlot({
    rows <- calibration_rows()
    if (is.null(rows)) return(invisible(NULL))
    par(mar = c(4.5, 4.5, 1, 1), bg = "#F7F5F0", fg = "#15283F", col.axis = "#15283F", col.lab = "#15283F")
    plot(c(0, 1), c(0, 1), type = "n", xlab = "Mean predicted home-win probability", ylab = "Observed home-win rate", xaxs = "i", yaxs = "i")
    abline(0, 1, col = "#526174", lty = 3)
    for (split in c("validation", "holdout")) {
      r <- rows[rows$split == split & rows$n > 0 & is.finite(rows$mean_probability) & is.finite(rows$observed_home_win), ]
      if (all(c("wilson_lower", "wilson_upper") %in% names(r))) {
        intervals <- r[is.finite(r$wilson_lower) & is.finite(r$wilson_upper), , drop = FALSE]
        segments(intervals$mean_probability, intervals$wilson_lower, intervals$mean_probability, intervals$wilson_upper,
          col = if (split == "validation") "#15283F" else "#BD530E")
      }
      points(r$mean_probability, r$observed_home_win, pch = if (split == "validation") 1 else 17,
        col = if (split == "validation") "#15283F" else "#BD530E", cex = 1.2)
    }
    legend("topleft", legend = c("Validation", "Holdout"), pch = c(1, 17), col = c("#15283F", "#BD530E"), bty = "n")
  }, res = 96)
  output$calibration_table <- renderUI({
    rows <- calibration_rows()
    if (is.null(rows)) return(NULL)
    percentage <- function(x) if (is.finite(x)) sprintf("%.1f%%", 100 * x) else "No games"
    report_table("Selected-model calibration · probability ranges and game counts",
      c("Split", "Probability bin", "Games", "Mean prediction", "Observed home wins", "95% observed-rate interval"),
      lapply(seq_len(nrow(rows)), function(i) {
        r <- rows[i, ]
        tags$tr(tags$td(r$split), tags$td(sprintf("%.0f–%.0f%%", 100 * r$lower, 100 * r$upper)),
          tags$td(r$n), tags$td(percentage(r$mean_probability)), tags$td(percentage(r$observed_home_win)),
          tags$td(if (!r$n) "No games" else if (all(c("wilson_lower", "wilson_upper") %in% names(r)))
            paste(percentage(r$wilson_lower), "to", percentage(r$wilson_upper)) else "Unavailable"))
      }))
  })
  output$elo_reference <- renderUI({
    d <- diagnostics()
    if (is.null(d) || !is.data.frame(d$elo_reference$metrics)) return(tags$p(class = "feed-status", "Additional historical diagnostics are unavailable."))
    reference <- d$elo_reference
    values <- reference$metrics
    tags$details(tags$summary("Additional historical reference · exploratory"),
      tags$h3("Elo-only reference"),
      tags$p("Added after final holdout inspection. This comparison was never used to select, retune or replace the frozen model."),
      tags$p(reference$disclosure), tags$p(reference$comparison),
      report_table("Exploratory Elo reference on the same historical games",
        c("Split", "Games", "Log loss", "Brier", "Accuracy", "Loss difference vs frozen logistic [95% interval]"),
        lapply(seq_len(nrow(values)), function(i) {
          r <- values[i, ]
          tags$tr(tags$td(r$split), tags$td(r$n), tags$td(sprintf("%.4f", r$log_loss)),
            tags$td(sprintf("%.4f", r$brier)), tags$td(sprintf("%.1f%%", 100 * r$accuracy)),
            tags$td(sprintf("%.4f [%.4f, %.4f]", r$log_loss_difference_vs_frozen_logistic, r$log_loss_difference_lower, r$log_loss_difference_upper)))
        })), tags$p(reference$uncertainty),
      tags$details(tags$summary("Reference rule and diagnostic limits"), tags$p(reference$formula), tags$ul(lapply(d$limitations, tags$li))))
  })
  fixed_evaluation <- reactive({
    clock(); cohort_revision()
    lock <- cohort_lock()
    if (is.null(lock)) return(list(error = cohort_error()))
    tryCatch({
      snapshot <- prospective_read(lock)
      results <- history()
      if (is.null(results)) results <- data.frame()
      results <- evaluation_results(results, schedule_feed(), game_ids = snapshot$cohort$game_id)
      list(snapshot = snapshot, evaluated = prospective_evaluate(snapshot, results))
    }, error = function(e) list(error = conditionMessage(e)))
  })
  output$fixed_cohort <- renderUI({
    value <- fixed_evaluation()
    if (!is.null(value$error) || is.null(value$evaluated)) return(empty_message("Fixed prospective cohort not started",
      paste("No earlier rows are enrolled retrospectively.", value$error)))
    evaluated <- value$evaluated; snapshot <- value$snapshot
    primary <- Filter(function(entry) identical(entry$scope, "primary"), evaluated$summaries)
    label <- function(entry) paste(if (entry$target == "win") "Win chance" else "Expected points",
      if (entry$horizon == "early") "· more than 120 minutes before tipoff" else "· final 120 minutes")
    metric <- function(entry, name, percent = FALSE) {
      number <- entry$metrics[[name]]
      if (length(number) != 1L || !is.finite(number)) return("Unavailable")
      if (percent) sprintf("%.1f%%", 100*number) else sprintf("%.4f", number)
    }
    wins <- Filter(function(entry) entry$target == "win" && entry$resolved > 0, primary)
    scores <- Filter(function(entry) entry$target == "score" && entry$resolved > 0, primary)
    attempts <- tail(snapshot$observations, 20L)
    attempts <- if (nrow(attempts)) lapply(seq_len(nrow(attempts)), function(i) {
      audit <- tryCatch(jsonlite::fromJSON(attempts$source[i], simplifyVector = FALSE), error = function(e) NULL)
      if (is.null(audit$attempt)) return(NULL)
      tags$tr(tags$td(attempts$target[i]), tags$td(attempts$horizon[i]), tags$td(time_label(attempts$observed_at[i])),
        tags$td(gsub("_", " ", audit$attempt$reason)), tags$td(audit$attempt$forecast_reason))
    }) else list()
    tagList(tags$h3("New fixed prospective cohort"),
      tags$p(paste(evaluated$primary_members, "of 1,000 observed fixtures enrolled ·",
        if (isTRUE(evaluated$enrollment_complete)) "Enrollment complete; outcomes remain descriptive." else "Collecting — interim results only.")),
      tags$p(class = "feed-status", paste("Actual lock:", time_label(evaluated$lock$locked_at),
        "· One shared fixture cohort; win and points are evaluated independently at each observed horizon.")),
      report_table("First 1,000 fixtures · coverage stays visible when forecasts withhold", c("Target / timing", "Enrolled", "Seen at horizon", "Issued", "Withheld", "Awaiting result", "Not scored", "Finished", "Horizon not observed"),
        lapply(primary, function(entry) tags$tr(tags$th(scope = "row", label(entry)), tags$td(entry$members), tags$td(entry$observed),
          tags$td(entry$issued), tags$td(entry$withheld), tags$td(entry$pending), tags$td(entry$excluded), tags$td(entry$resolved), tags$td(entry$never_observed_horizon)))),
      if (!length(wins) && !length(scores)) tags$p("No matched final outcomes yet. No prospective win or score performance is reported."),
      if (length(wins)) report_table("Interim win performance · resolved forecasts only", c("Timing", "Finished", "Log loss", "Brier", "Favored-team accuracy"),
        lapply(wins, function(entry) tags$tr(tags$td(label(entry)), tags$td(entry$resolved), tags$td(metric(entry, "log_loss")),
          tags$td(metric(entry, "brier")), tags$td(metric(entry, "accuracy", TRUE))))),
      if (length(scores)) report_table("Interim expected-score errors · points, not percentage accuracy", c("Timing", "Finished", "Average team error", "Team RMSE", "Total error", "Margin error", "Home bias", "Away bias"),
        lapply(scores, function(entry) tags$tr(tags$td(label(entry)), tags$td(entry$resolved), tags$td(metric(entry, "team_mae")),
          tags$td(metric(entry, "team_rmse")), tags$td(metric(entry, "total_mae")), tags$td(metric(entry, "margin_mae")),
          tags$td(metric(entry, "home_bias")), tags$td(metric(entry, "away_bias"))))),
      tags$details(tags$summary("Fixed cohort policy and latest recording attempts"),
        tags$p("Membership starts at the actual lock, follows observed fixture order and stops the primary cohort at rank 1,000. Withheld, postponed and unmatched cases are retained; later fixtures cannot replace them. A missed early or late observation is shown separately. Later refreshes cannot replace a target’s first eligible issuance."),
        tags$p(paste(evaluated$outside_members, "later fixtures retained outside the primary cohort. Metrics are descriptive and do not establish future accuracy. The app cannot record schedules while the computer is off.")),
        tags$p("Earlier model/tier-based coverage groups are preserved as earlier evidence, not backfilled into this cohort. Their grouping does not establish a fixed pipeline denominator; this does not invalidate the saved probabilities or imply their issued flags were wrong."),
        if (length(Filter(Negate(is.null), attempts))) report_table("Latest target recording attempts", c("Target", "Horizon", "Recorded", "Outcome", "Reason"), attempts),
        tags$p(paste("Lock ID:", evaluated$lock$lock_id))))
  })
  prospective <- reactive({
    clock()
    tryCatch({
      ledger <- prediction_log(limit = NULL)
      results <- history()
      if (is.null(results)) results <- data.frame()
      results <- evaluation_results(results, schedule_feed(), game_ids = ledger$game_id)
      prospect_score(ledger, results)
    }, error = function(e) list(error = conditionMessage(e)))
  })
  output$prospective <- renderUI({
    scored <- prospective()
    if (!is.null(scored$error)) return(empty_message("Saved forecast evaluation unavailable", scored$error))
    counts <- scored$counts
    coverage <- tryCatch(schedule_coverage(), error = function(error) NULL)
    reasons <- if (nrow(scored$forecasts)) as.data.frame(table(scored$forecasts$status, scored$forecasts$reason), stringsAsFactors = FALSE) else NULL
    if (!is.null(reasons)) reasons <- reasons[reasons$Freq > 0, , drop = FALSE]
    tagList(tags$h3("Earlier saved-record view"),
      tags$p(paste("Finished forecasts:", counts$resolved, "· Awaiting results:", counts$pending, "· Not scored:", counts$excluded)),
      tags$p(class = "feed-status", "Not scored means a forecast failed an eligibility or matching rule, such as a changed tipoff or missing verified inputs. It is excluded regardless of whether its pick won."),
      if (!is.null(recent_history_error(history()))) tags$p(role = "status", "Recent results coverage is unavailable. Matches below use cached history; pending counts may include games whose final results have not loaded."),
      if (!counts$resolved) tags$p("No eligible saved forecasts have a matched final result yet. Performance scores are pending.") else
        report_table("Resolved saved forecasts only · results are separate for each saved model",
          c("Model", "Resolved games", "Log loss", "Brier", "Accuracy"),
          lapply(seq_len(nrow(scored$metrics)), function(i) {
            r <- scored$metrics[i, ]
            tags$tr(tags$td(saved_model_label(r$model_id)), tags$td(r$n), tags$td(sprintf("%.4f", r$log_loss)),
              tags$td(sprintf("%.4f", r$brier)), tags$td(sprintf("%.1f%%", 100 * r$accuracy)))
          })),
      tags$details(tags$summary("Which forecasts count, and why others are pending or excluded"),
        tags$p("Example: if we save several predictions for the same game, only the first one saved before tipoff with verified inputs counts. Refreshing cannot replace it with a later, luckier pick. Each model version is kept separate."),
        tags$p("A forecast waits until a final score matches its teams and scheduled start. Changed schedules, unverified inputs or conflicting records are not scored, whether the pick would have won or lost."),
        tags$details(tags$summary("Technical audit and policy definitions"),
      if (is.data.frame(coverage)) tags$p(paste("Observed scheduled games:", nrow(coverage),
        "game/model pairs ·", sum(coverage$had_forecast == 1L), "with a saved forecast ·",
        sum(coverage$had_forecast == 0L), "without one.")),
      tags$p(paste("Coverage:", counts$ledger_rows, "saved issuances across", counts$game_model_pairs,
        "game/model pairs. Later eligible issuances retained:", counts$later_issuances, ". Unverified-coverage issuances:", counts$coverage_unverified_issuances, ".")),
        tags$p("Earlier coverage used model/tier-dependent groups and is not the fixed first-1,000 cohort. Those original records are retained without inventing missing observations. Saved probabilities remain available for their own audit."),
        tags$p("The scheduled-game denominator is recorded before tipoff from available valid schedule snapshots, including cached schedules and known games with forecasts withheld. It cannot count games on days when this computer never observed a schedule. Older forecasts predate this denominator and remain distinguishable in the ledger."),
        if (is.data.frame(coverage) && any(coverage$had_forecast == 0L)) tags$ul(lapply(unique(coverage$reason[coverage$had_forecast == 0L]), tags$li)),
        tags$p("The first eligible issuance before recorded tipoff counts once for each game and model. Verified coverage at issuance is required. Older rows without that flag remain saved and are excluded regardless of their outcome. Later issuances remain in the ledger but are not extra scored forecasts."),
        tags$p("A result must match teams, tipoff, local date and a completed regular-season non-Cup game with valid scores. Rescheduled or ambiguous matches are excluded. Pending games do not receive a score."),
        if (!is.null(reasons)) report_table("Game/model evaluation status and reason", c("Status", "Reason", "Pairs"),
          lapply(seq_len(nrow(reasons)), function(i) tags$tr(tags$td(reasons$Var1[i]),
            tags$td(gsub("_", " ", reasons$Var2[i])), tags$td(reasons$Freq[i])))),
        tags$p(paste("Policy:", scored$policy_version)))))
  })
  output$ledger <- renderUI({
    clock(); scored <- prospective()
    if (!is.null(scored$error)) return(tags$p("Local forecast ledger unavailable."))
    rows <- scored$ledger
    first <- scored$forecasts[!is.na(scored$forecasts$ledger_row), , drop = FALSE]
    if (nrow(first)) first <- head(first[order(first$issued_at, decreasing = TRUE), , drop = FALSE], 20)
    team_name <- function(id) {
      label <- names(teams())[match(as.character(id), unname(teams()))]
      if (length(label) != 1L || is.na(label)) paste("Team ID", id) else label
    }
    tagList(if (nrow(first)) report_table("Latest first eligible forecasts · home-team win chance",
      c("Issued", "Away", "Home", "Home win chance", "Model", "Status"),
      lapply(seq_len(nrow(first)), function(i) tags$tr(tags$td(time_label(first$issued_at[i])),
        tags$td(team_name(first$away_id[i])), tags$td(team_name(first$home_id[i])),
        tags$td(sprintf("%.1f%%", 100 * first$probability[i])), tags$td(saved_model_label(first$model_id[i])), tags$td(first$status[i]))))
      else tags$p("No eligible first forecasts are saved yet."),
      tags$details(tags$summary(paste("Audit:", nrow(rows), "raw saved issuances · latest 20 shown")),
        tags$p("Refreshes may save another issuance of the same game. Only the first eligible issuance counts once per game and model. Original rows are retained."),
        if (nrow(rows)) report_table("Raw issuances and saved model identifiers", c("Issued", "Game ID", "Home win chance", "Model ID"),
          lapply(seq_len(min(20, nrow(rows))), function(i) tags$tr(tags$td(time_label(rows$issued_at[i])),
            tags$td(rows$game_id[i]), tags$td(sprintf("%.1f%%", 100 * rows$probability[i])), tags$td(rows$model_id[i]))))))
  })
}

shinyApp(ui, server, options = list(host = "127.0.0.1"))
