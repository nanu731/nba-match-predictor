# Exploratory only. The coverage audit reads no game scores or outcomes.
.libPaths(c(".R-library", .libPaths()))
source("R/historical_availability.R")
source("R/rotation_allocation.R")

args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) %in% c(1L, 2L), args[1] %in% c("audit", "compare"),
  length(args) == 1L || args[2] %in% c("relative", "medical"))
relative <- length(args) == 2L
medical <- relative && args[2] == "medical"
out <- if (relative) paste0("artifacts/injury-combination-", args[2]) else "artifacts/injury-combination"
dir.create(out, recursive = TRUE, showWarnings = FALSE)
inputs <- c("data/history.csv", "data/basketball_player_boxes.csv", "data/availability_history.csv",
  "data/availability_history_audit.json", "data/model_selection.json", "R/model.R",
  "R/score_model.R", "R/historical_availability.R", "R/rotation.R", "R/rotation_allocation.R",
  "scripts/injury_combination.R", "docs/experiments/INJURY_COMBINATION_PLAN.md")
hashes <- tools::md5sum(inputs)
if (relative) hashes <- c(hashes, tools::md5sum("docs/experiments/INJURY_COUNT_DEVIATION_PLAN.md"))
if (medical) hashes <- c(hashes, tools::md5sum("docs/experiments/INJURY_MEDICAL_COUNT_PLAN.md"))
stopifnot(!anyNA(hashes))
read_games <- function(outcomes = FALSE) {
  classes <- c(game_id = "character", home_id = "character", away_id = "character")
  if (!outcomes) classes <- c(classes, home_score = "NULL", away_score = "NULL")
  g <- read.csv("data/history.csv", colClasses = classes)
  g <- g[g$season %in% 2023:2024 & g$completed & g$season_type == 2 & !g$cup_final, ]
  g[order(g$game_date, g$game_id), ]
}

base_signals <- c("Out count", "Lost minutes", "Lost usage", "Lost points share", "Replacement scoring rate",
  if (medical) "Medical Out count")
signals <- if (relative) c(base_signals, "Relative Out count") else base_signals
workload <- base_signals[2:4]

validated_box <- function(box) {
  if (is.null(box) || !nrow(box) || anyNA(box[c("player_id", "minutes", "did_not_play")]) ||
      anyDuplicated(box$player_id) || any(!grepl("^[1-9][0-9]*$", box$player_id)) ||
      any(!is.finite(box$minutes) | box$minutes < 0 | box$minutes > 48 + 1e-6) ||
      abs(sum(box$minutes) - 240) > 1e-5 || any(box$did_not_play & box$minutes > 0)) return(NULL)
  fields <- c("points", "fga", "fta", "turnovers")
  active <- box$minutes > 0
  stats <- as.matrix(box[active, fields])
  zero <- as.matrix(box[!active, fields])
  if (any(!is.finite(stats) | stats < 0) || any(is.finite(zero) & zero != 0)) return(NULL)
  box[active, , drop = FALSE]
}

team_signal <- function(rows, prior, boxes, observed_team, team_id) {
  values <- setNames(rep(NA_real_, length(base_signals)), base_signals)
  reply <- function(reason, n = 0L) list(values = values, boxes = n, reason = reason)
  if (!nrow(rows) || anyNA(rows$coverage_state) || any(rows$coverage_state != "listed") ||
      anyNA(rows$report_player_name) || any(!nzchar(rows$report_player_name)) ||
      anyDuplicated(availability_name(rows$report_player_name, surname_first = TRUE)) ||
      anyNA(rows$status) || any(!rows$status %in% c("Available", "Probable", "Questionable", "Doubtful", "Out")))
    return(reply("Report incomplete or ambiguous"))
  out <- rows$espn_player_id[rows$status == "Out"]
  values["Out count"] <- length(out)
  if (medical) {
    reasons <- tolower(trimws(rows$reason[rows$status == "Out"]))
    if (!anyNA(reasons) && all(nzchar(reasons)))
      values["Medical Out count"] <- sum(startsWith(reasons, "injury/illness"))
  }
  if (anyNA(out) || anyDuplicated(out) || !isTRUE(all(observed_team[out] == team_id)))
    return(reply("Out identity or team unresolved"))
  if (length(prior) != 5L) return(reply("Fewer than five indexed prior games"))
  earlier <- Filter(Negate(is.null), boxes[paste(prior, team_id, sep = "|")])
  n <- length(earlier)
  if (n < 4L) return(reply("Fewer than four valid prior player boxes", n))
  p <- do.call(rbind, earlier)
  p <- p[order(p$game_date, p$game_id), ]
  r <- p[!duplicated(p$player_id, fromLast = TRUE), c("player_id", "position", "team_id")]
  if (!isTRUE(all(observed_team[r$player_id] == team_id)))
    return(reply("Earlier rotation conflicts with latest known team", n))
  total <- function(value) unname(tapply(value, p$player_id, sum)[r$player_id])
  r$minutes <- total(p$minutes) / n
  usage <- total(p$fga + 0.44 * p$fta + p$turnovers)
  points <- total(p$points)
  if (sum(usage) <= 0 || sum(points) <= 0) return(reply("Missing workload denominator", n))
  missing <- r$player_id %in% out
  values[workload] <- c(sum(r$minutes[missing]), sum(usage[missing]) / sum(usage),
    sum(points[missing]) / sum(points))
  if (!any(missing)) {
    values["Replacement scoring rate"] <- 0
    return(reply("Ready", n))
  }
  fit <- allocate_rotation_minutes_joint(r, r$player_id[missing])
  if (!fit$ready) return(reply("Workload ready, replacement allocation unavailable", n))
  stopifnot(abs(sum(fit$rotation$minute_change)) < 1e-6)
  values["Replacement scoring rate"] <- -sum(fit$rotation$minute_change * points / (n * r$minutes))
  reply("Ready", n)
}

if (args[1] == "audit") {
  games <- read_games()
  players <- read.csv("data/basketball_player_boxes.csv", colClasses = c(game_id = "character",
    player_id = "character", team_id = "character", home_score = "NULL", away_score = "NULL", margin = "NULL"))
  players <- players[players$season %in% 2023:2024, ]
  game_row <- match(players$game_id, games$game_id)
  stopifnot(!anyNA(game_row), all(players$game_date == games$game_date[game_row]),
    all(players$team_id == games$home_id[game_row] | players$team_id == games$away_id[game_row]))
  players <- index_availability_players(players)
  archive <- read_availability_history()
  report_index <- split(archive[archive$forecast_game_id %in% games$game_id, ],
    archive$forecast_game_id[archive$forecast_game_id %in% games$game_id])
  stopifnot(setequal(names(report_index), games$game_id))
  box_index <- lapply(split(seq_len(nrow(players)), paste(players$game_id, players$team_id, sep = "|")),
    function(i) validated_box(players[i, ]))
  membership <- unique(players[c("game_date", "player_id", "team_id")])
  membership <- membership[order(membership$game_date), ]
  membership_day <- as.integer(as.Date(membership$game_date))
  last_row <- 0L
  observed_team <- setNames(character(), character())
  team_games <- lapply(split(rep(seq_len(nrow(games)), 2L), c(games$home_id, games$away_id)), sort)
  reported_counts <- setNames(numeric(), character())
  features <- vector("list", nrow(games))
  for (i in seq_len(nrow(games))) {
    g <- games[i, ]
    through <- findInterval(as.integer(as.Date(g$game_date)) - 1L, membership_day)
    if (through > last_row) {
      changes <- membership[seq.int(last_row + 1L, through), ]
      observed_team[changes$player_id] <- changes$team_id
      last_row <- through
    }
    snap <- availability_for_game(report_index[[g$game_id]], g, players)
    estimate <- lapply(c(g$home_id, g$away_id), function(team) {
      previous <- team_games[[team]]
      prior <- previous[games$game_date[previous] < g$game_date & games$season[previous] == g$season]
      rows <- snap$rows[snap$rows$espn_team_id == team, ]
      prior_ids <- games$game_id[tail(prior, 5L)]
      estimate <- team_signal(rows, prior_ids, box_index, observed_team, team)
      if (relative) {
        current <- estimate$values[["Out count"]]
        previous_counts <- reported_counts[paste(prior_ids, team, sep = "|")]
        known <- is.finite(previous_counts)
        estimate$values["Relative Out count"] <- if (sum(known) >= 4L) current - mean(previous_counts[known]) else NA_real_
        reported_counts[paste(g$game_id, team, sep = "|")] <<- current
      }
      estimate
    })
    row <- data.frame(game_id = g$game_id, date = g$game_date, season = g$season,
      cutoff = snap$cutoff_utc, report_at = snap$report_at_utc,
      home_boxes = estimate[[1]]$boxes, away_boxes = estimate[[2]]$boxes,
      home_reason = estimate[[1]]$reason, away_reason = estimate[[2]]$reason)
    # Missing-workload magnitudes favor the opponent, so sign away minus home.
    row[signals] <- as.list(estimate[[2]]$values - estimate[[1]]$values)
    features[[i]] <- row
  }
  features <- do.call(rbind, features)
  saveRDS(list(hashes = hashes, features = features), file.path(out, "audit.rds"))
  write.csv(features, file.path(out, "coverage.csv"), row.names = FALSE)
  print(sapply(split(features[signals], features$season), function(x) colSums(is.finite(as.matrix(x)))))
  quit()
}

source("R/model.R")
source("R/score_model.R")
audit <- readRDS(file.path(out, "audit.rds"))
stopifnot(identical(audit$hashes, hashes))
features <- build_score_features(read_games(TRUE))
features[signals] <- audit$features[match(features$game_id, audit$features$game_id), signals]
stopifnot(setequal(features$game_id, audit$features$game_id))
windows <- jsonlite::fromJSON("data/model_selection.json")$split_metadata$validation_windows
months <- seq(as.Date("2023-12-01"), as.Date("2024-04-01"), by = "month")
blocks <- rbind(data.frame(from = months, through = c(months[-1L] - 1L, as.Date("2024-04-14")), fold = 0L),
  data.frame(from = as.Date(windows$validation_start), through = as.Date(windows$validation_end), fold = windows$fold))

fit_offset <- function(train, signal) {
  train <- train[is.finite(train[[signal]]) & is.finite(train$base_margin), ]
  n <- nrow(train)
  if (n < 30L) return(c(n = n, win = NA_real_, margin = NA_real_))
  x <- train[[signal]]
  scale <- sqrt(mean(x^2))
  if (scale < 1e-8) return(c(n = n, win = 0, margin = 0))
  s <- x / scale
  base <- qlogis(train$base_win)
  loss <- function(b) {
    eta <- base + b * s
    mean(pmax(eta, 0) + log1p(exp(-abs(eta))) - train$home_win * eta) + .005 * b^2 / 2
  }
  win <- if (mean(s * (train$base_win - train$home_win)) >= 0) 0 else optimize(loss, c(0, 8))$minimum / scale
  margin <- max(0, sum(x * (train$actual_margin - train$base_margin)) / sum(x^2))
  c(n = n, win = win, margin = margin)
}

make_policy <- function(row, name, offsets, components, alternate = NULL) {
  first <- offsets[[components[1]]]
  if (length(components) == 2L) {
    second <- offsets[[components[2]]]
    both <- is.finite(first$win) & is.finite(second$win)
    first$win[both] <- (first$win[both] + second$win[both]) / 2
    first$margin[both] <- (first$margin[both] + second$margin[both]) / 2
    first$n[both] <- pmin(first$n[both], second$n[both])
    first$route[both] <- name
  }
  if (!is.null(alternate)) {
    replace <- !is.finite(first$win)
    first[replace, ] <- offsets[[alternate]][replace, ]
  }
  matched <- is.finite(first$win) & is.finite(first$margin) & is.finite(row$base_margin)
  data.frame(row, candidate = name, matched, training_n = first$n,
    route = ifelse(matched, first$route, "Team-only"),
    win = ifelse(matched & first$win != 0, plogis(qlogis(row$base_win) + first$win), row$base_win),
    margin = ifelse(matched, row$base_margin + first$margin, row$base_margin),
    win_change = ifelse(matched, first$win, 0),
    margin_change = ifelse(matched, first$margin, 0),
    check.names = FALSE)
}

calibration <- predictions <- list()
for (i in seq_len(nrow(blocks))) {
  b <- blocks[i, ]
  train <- features[features$game_date < b$from, ]
  test <- features[features$game_date >= b$from & features$game_date <= b$through, ]
  win_fit <- fit_candidate("logistic", train)
  base_win <- predict_candidate(win_fit, test)
  pair <- predict_score_candidate(fit_score_candidate("ols", train[train$score_eligible, ]), test)
  pair[!test$score_eligible, ] <- NA_real_
  row <- data.frame(game_id = test$game_id, date = test$game_date, fold = b$fold,
    home_win = test$home_win, home = test$home_score, away = test$away_score,
    actual_margin = test$home_score - test$away_score, base_win, base_margin = pair[, 1] - pair[, 2],
    total = rowSums(pair), test[signals], check.names = FALSE)
  if (b$fold > 0L) {
    previous <- do.call(rbind, calibration)
    stopifnot(max(previous$date) < min(row$date))
    terms <- sweep(model_matrix(test, "logistic"), 2, win_fit$coefficients / win_fit$scale, "*")
    stopifnot(all(abs(rowSums(terms) - qlogis(row$base_win)) < 1e-8))
    colnames(terms) <- paste0("win_", colnames(terms))
    evaluation <- cbind(row, terms)
    offsets <- setNames(lapply(signals, function(signal) {
      fit <- fit_offset(previous, signal)
      data.frame(win = row[[signal]] * fit["win"], margin = row[[signal]] * fit["margin"],
        n = fit["n"], route = signal, row.names = NULL)
    }), signals)
    for (name in signals) predictions[[length(predictions) + 1L]] <- make_policy(evaluation, name, offsets, name)
    usage <- c("Lost usage", "Lost minutes")
    predictions[[length(predictions) + 1L]] <- make_policy(evaluation, "Minutes + usage", offsets, usage)
    predictions[[length(predictions) + 1L]] <- make_policy(evaluation, "Usage + replacement", offsets,
      c("Lost usage", "Replacement scoring rate"))
    predictions[[length(predictions) + 1L]] <- make_policy(evaluation, "Workload + count fallback", offsets, usage, "Out count")
    if (relative) predictions[[length(predictions) + 1L]] <- make_policy(evaluation, "Workload + relative count fallback", offsets,
      usage, "Relative Out count")
    if (medical) predictions[[length(predictions) + 1L]] <- make_policy(evaluation, "Workload + medical count fallback", offsets,
      usage, "Medical Out count")
  }
  calibration[[i]] <- row
}
predictions <- do.call(rbind, predictions)
stopifnot(all(predictions$win[predictions$win_change == 0] == predictions$base_win[predictions$win_change == 0]),
  all(predictions$margin[predictions$margin_change == 0] == predictions$base_margin[predictions$margin_change == 0], na.rm = TRUE),
  all(predictions$win_change[!predictions$matched] == 0), all(predictions$margin_change[!predictions$matched] == 0))
write.csv(predictions, file.path(out, "predictions.csv"), row.names = FALSE)

error <- function(row, control) {
  p <- pmin(1 - 1e-6, pmax(1e-6, if (control) row$base_win else row$win))
  margin <- if (control) row$base_margin else row$margin
  cbind(log_loss = -row$home_win * log(p) - (1 - row$home_win) * log1p(-p),
    brier = (p - row$home_win)^2, spread_mae = abs(row$actual_margin - margin),
    team_mae = (abs(row$home - (row$total + margin) / 2) + abs(row$away - (row$total - margin) / 2)) / 2)
}
interval <- function(delta, date) {
  g <- split(delta, as.integer(date) %/% 7L)
  if (!length(g)) return(c(NA_real_, NA_real_))
  n <- lengths(g)
  totals <- vapply(g, sum, numeric(1))
  set.seed(104)
  stats::quantile(replicate(500L, {
    ids <- sample.int(length(n), replace = TRUE)
    sum(totals[ids]) / sum(n[ids])
  }), c(.025, .975), names = FALSE)
}

policies <- split(predictions, predictions$candidate)
common <- Reduce(intersect, lapply(policies, function(r) r$game_id[r$matched]))
report <- lapply(policies, function(r) {
  p <- r[r$matched, ]
  all_delta <- error(r, FALSE) - error(r, TRUE)
  delta <- all_delta[r$matched, , drop = FALSE]
  means <- colMeans(delta)
  intervals <- lapply(seq_len(ncol(delta)), function(i) interval(delta[, i], p$date))
  names(intervals) <- colnames(delta)
  folds <- if (nrow(p)) aggregate(delta, list(fold = p$fold), mean) else data.frame()
  coverage <- nrow(p) >= 300L && nrow(folds) == 3L && all(p$training_n >= 200L)
  list(paired = nrow(p), nonzero_win = sum(p$win_change != 0), nonzero_score = sum(p$margin_change != 0),
    calibration_by_fold = if (nrow(p)) aggregate(p$training_n, list(fold = p$fold), min) else data.frame(),
    routes = as.list(table(r$route)), paired_baseline = as.list(colMeans(error(p, TRUE))),
    paired_error = as.list(colMeans(error(p, FALSE))), paired_delta = as.list(means),
    intervals = intervals, folds = folds, common_delta = as.list(colMeans(all_delta[r$game_id %in% common, , drop = FALSE])),
    full_slate_delta = as.list(colMeans(all_delta, na.rm = TRUE)), coverage = coverage,
    historical_win = coverage && means["log_loss"] <= -.002 && intervals$log_loss[2] < 0 && max(folds$log_loss) <= .01,
    historical_score = coverage && means["team_mae"] <= -.10 && intervals$team_mae[2] < 0 &&
      means["spread_mae"] < 0 && max(folds$team_mae) <= .5)
})
jsonlite::write_json(list(common_games = length(common), policies = report), file.path(out, "comparison.json"),
  auto_unbox = TRUE, pretty = TRUE, digits = 10, na = "null")
if (medical && report[["Medical Out count"]]$historical_win) {
  selected <- fit_offset(do.call(rbind, calibration), "Medical Out count")
  stopifnot(is.finite(selected["win"]), selected["win"] > 0)
  candidate <- list(kind = "research_shadow_only", target = "win", signal = "away_medical_out_count_minus_home_medical_out_count",
    cutoff_minutes = 120L, source_max_age_hours = 24L, log_odds_per_player = unname(selected["win"]),
    calibration_games = unname(selected["n"]), calibration_through = max(audit$features$date),
    team_bundle_md5 = unname(tools::md5sum("cloudflare/model.json")), public_promotion = FALSE)
  jsonlite::write_json(candidate, file.path(out, "shadow-candidate.json"), auto_unbox = TRUE, pretty = TRUE, digits = 14)
}
print(do.call(rbind, lapply(report, function(x) c(n = x$paired, unlist(x$paired_delta),
  coverage = x$coverage, win_gate = x$historical_win, score_gate = x$historical_score))))
