# Research only. The audit reads no score or outcome columns.
.libPaths(c(".R-library", .libPaths()))
source("R/basketball_injury_features.R")
source("R/rotation_allocation.R")

out <- "artifacts/injury-trial"
dir.create(out, recursive = TRUE, showWarnings = FALSE)
mode <- commandArgs(trailingOnly = TRUE)
stopifnot(length(mode) == 1L, mode %in% c("audit", "compare"))
input_files <- c("data/history.csv", "data/basketball_player_boxes.csv",
  "data/availability_history.csv", "data/availability_history_audit.json",
  "data/model_selection.json", "docs/experiments/INJURY_TRIAL.md",
  "scripts/injury_trial.R", "R/model.R", "R/score_model.R", "R/rotation.R",
  "R/historical_availability.R", "R/basketball_injury_features.R", "R/rotation_allocation.R")
identities <- tools::md5sum(input_files)
if (anyNA(identities)) stop("Trial inputs are incomplete")

read_games <- function(outcomes = FALSE) {
  columns <- c(game_id = "character", home_id = "character", away_id = "character")
  if (!outcomes) columns <- c(columns, home_score = "NULL", away_score = "NULL")
  games <- read.csv("data/history.csv", colClasses = columns)
  games <- games[games$season %in% 2023:2024 & games$completed & games$season_type == 2 & !games$cup_final, ]
  games[order(games$game_date, games$game_id), ]
}

read_players <- function(outcomes = FALSE) {
  columns <- c(game_id = "character", player_id = "character", team_id = "character",
    home_id = "character", away_id = "character")
  if (!outcomes) columns <- c(columns, home_score = "NULL", away_score = "NULL", margin = "NULL")
  players <- read.csv("data/basketball_player_boxes.csv", colClasses = columns)
  players[players$season %in% 2023:2024, ]
}

audit_trial <- function(games, players) {
  archive <- read_availability_history()
  archive <- archive[archive$forecast_game_id %in% games$game_id, ]
  stopifnot(setequal(unique(archive$forecast_game_id), games$game_id))
  archive_index <- split(archive, archive$forecast_game_id)
  players <- index_availability_players(players)
  player_index <- split(seq_len(nrow(players)), paste(players$game_id, players$team_id, sep = "|"))
  membership <- unique(players[c("game_date", "player_id", "team_id")])
  membership <- membership[order(membership$game_date), ]
  membership_day <- as.integer(as.Date(membership$game_date))
  last_member <- 0L
  observed_team <- setNames(character(), character())
  rotations <- vector("list", nrow(games))
  teams <- vector("list", 2L * nrow(games))
  for (i in seq_len(nrow(games))) {
    game <- games[i, ]
    through <- findInterval(as.integer(as.Date(game$game_date)) - 1L, membership_day)
    if (through > last_member) {
      changes <- membership[seq.int(last_member + 1L, through), ]
      observed_team[changes$player_id] <- changes$team_id
      last_member <- through
    }
    snapshot <- availability_for_game(archive_index[[game$game_id]], game, players)
    ids <- c(game$home_id, game$away_id)
    for (j in seq_along(ids)) {
      team <- ids[j]
      ref <- basketball_injury_reference(game, team, games, players, player_index)
      statuses <- snapshot$rows[snapshot$rows$espn_team_id == team, ]
      report <- nrow(statuses) > 0L && all(statuses$coverage_state == "listed")
      named <- statuses[!is.na(statuses$report_player_name), ]
      mapped <- report && nrow(named) > 0L && !anyNA(named$espn_player_id) &&
        !anyDuplicated(named$espn_player_id) &&
        all(named$status %in% c("Out", "IR", "Doubtful", "Questionable", "Probable", "DTD", "Available"))
      current_proxy <- FALSE
      if (ref$ready) {
        prior_positive <- ref$rotation$player_id[ref$rotation$minutes > 0]
        current_proxy <- isTRUE(all(observed_team[prior_positive] == team))
      }
      allocation <- NULL
      if (mapped && current_proxy) {
        absent <- intersect(ref$rotation$player_id, named$espn_player_id[named$status %in% c("Out", "IR")])
        allocation <- allocate_rotation_minutes_joint(ref$rotation, absent)
        if (allocation$ready) {
          r <- allocation$rotation
          r$definitely_out <- r$player_id %in% absent
          r$side <- if (j == 1L) 1 else -1
          rotations[[i]] <- rbind(rotations[[i]], r)
        }
      }
      reason <- if (!report) paste(statuses$coverage_state, collapse = ", ") else if (!mapped)
        "Report identity or status unresolved" else if (!ref$ready) ref$reason else if (!current_proxy)
        "Prior rotation contradicts latest earlier team observation" else if (!allocation$ready)
        "Joint replacement capacity unavailable" else "Ready for conditional replay"
      teams[[2L * (i - 1L) + j]] <- data.frame(game_id = game$game_id, team_id = team,
        date = game$game_date, season = game$season, cutoff = snapshot$cutoff_utc,
        report_at = snapshot$report_at_utc, report, mapped, history = ref$ready, current_proxy,
        allocation = isTRUE(allocation$ready), reason)
    }
    r <- rotations[[i]]
    if (!identical(sort(unique(r$side)), c(-1, 1))) rotations[i] <- list(NULL) else
      stopifnot(!anyDuplicated(r$player_id[r$minutes > 0]))
  }
  names(rotations) <- games$game_id
  list(identities = identities, coverage = do.call(rbind, teams), rotations = rotations)
}

if (mode == "audit") {
  audit <- audit_trial(read_games(), read_players())
  saveRDS(audit, file.path(out, "audit.rds"))
  write.csv(audit$coverage, file.path(out, "coverage.csv"), row.names = FALSE)
  print(with(audit$coverage, table(season, reason)))
  quit()
}

source("R/model.R")
source("R/score_model.R")
audit <- readRDS(file.path(out, "audit.rds"))
if (!identical(audit$identities, identities)) stop("Trial inputs changed; repeat the outcome-blind audit")
games <- read_games(TRUE)
players <- read_players(TRUE)
x <- build_score_features(games)
windows <- jsonlite::fromJSON("data/model_selection.json")$split_metadata$validation_windows

# Same signed minutes and penalty as the earlier pilot, vectorized for repeated
# date blocks. Only players with prior positive minutes get a coefficient.
fit_player_effects <- function(p) {
  ids <- sort(unique(p$player_id[p$minutes > 0]))
  games <- unique(p[c("game_id", "margin", "venue")])
  if (anyDuplicated(games$game_id) || anyDuplicated(p[c("game_id", "player_id")]))
    stop("Duplicate or contradictory player-box training rows")
  design <- cbind(games$venue, matrix(0, nrow(games), length(ids)))
  positive <- p[p$minutes > 0, ]
  indices <- cbind(match(positive$game_id, games$game_id), 1L + match(positive$player_id, ids))
  design[indices] <- ifelse(positive$team_id == positive$home_id, 1, -1) * positive$minutes / 48
  beta <- solve(crossprod(design) + diag(c(0, rep(100, length(ids)))),
    crossprod(design, games$margin))
  setNames(drop(beta)[-1], ids)
}

methods <- c("Lost minutes", "Lost usage", "Replacement scoring rate", "Replacement ridge")
signals <- function(rotation, effects) {
  missing <- setNames(rep(NA_real_, length(methods)), methods)
  if (is.null(rotation)) return(missing)
  r <- rotation
  moved <- abs(r$minute_change) > 1e-8
  if (anyNA(effects[r$player_id[moved]])) return(missing)
  usage <- r$usage / ave(r$usage, r$side, FUN = sum)
  setNames(c(-sum(r$side * r$minutes * r$definitely_out),
    -sum(r$side * usage * r$definitely_out),
    sum(r$side * r$minute_change * r$points_per_minute),
    sum(r$side[moved] * r$minute_change[moved] * effects[r$player_id[moved]] / 48)), methods)
}

fit_addons <- function(train) {
  slope <- matrix(NA_real_, length(methods), 2L, dimnames = list(methods, c("win", "margin")))
  if (nrow(train) < 30L) return(slope)
  for (method in methods) {
    signal <- train[[method]]
    scale <- sqrt(mean(signal^2))
    if (scale < 1e-8) {
      slope[method, ] <- 0
      next
    }
    s <- signal / scale
    loss <- function(beta) {
      eta <- qlogis(train$base_win) + beta * s
      mean(pmax(eta, 0) + log1p(exp(-abs(eta))) - train$home_win * eta) + .005 * beta^2 / 2
    }
    slope[method, "win"] <- if (mean(s * (train$base_win - train$home_win)) >= 0) 0 else
      stats::optimize(loss, c(0, 8))$minimum / scale
    slope[method, "margin"] <- max(0, sum(signal * (train$margin - train$base_margin)) / sum(signal^2))
  }
  slope
}

months <- seq(as.Date("2023-12-01"), as.Date("2024-04-01"), by = "month")
blocks <- rbind(data.frame(from = months, through = c(months[-1L] - 1, as.Date("2024-04-14")), fold = 0L),
  data.frame(from = as.Date(windows$validation_start), through = as.Date(windows$validation_end), fold = windows$fold))
emitted <- list()
results <- list()
for (i in seq_len(nrow(blocks))) {
  block <- blocks[i, ]
  earlier <- x[x$game_date < block$from, ]
  target <- x[x$game_date >= block$from & x$game_date <= block$through, ]
  win_fit <- fit_candidate("logistic", earlier)
  score_fit <- fit_score_candidate("ols", earlier[earlier$score_eligible, ])
  effects <- fit_player_effects(players[players$game_date < as.character(block$from), ])
  pair <- predict_score_candidate(score_fit, target)
  row <- data.frame(game_id = target$game_id, game_date = target$game_date,
    fold = block$fold, home_win = target$home_win, margin = target$home_score - target$away_score,
    home = target$home_score, away = target$away_score, base_win = predict_candidate(win_fit, target),
    base_margin = pair[, 1] - pair[, 2], total = rowSums(pair), check.names = FALSE)
  row[!target$score_eligible, c("base_margin", "total")] <- NA_real_
  matrix_signals <- t(vapply(audit$rotations[row$game_id], signals, setNames(numeric(length(methods)), methods),
    effects = effects))
  row[methods] <- as.data.frame(matrix_signals)
  valid <- complete.cases(row[, c("base_win", "base_margin", methods)])
  if (block$fold > 0L) {
    training <- do.call(rbind, emitted)
    slopes <- fit_addons(training)
    win_terms <- sweep(model_matrix(target, "logistic"), 2, win_fit$coefficients / win_fit$scale, "*")
    margin_terms <- sweep(score_margin_matrix(target), 2, score_fit$margin_coefficients / score_fit$difference_scale, "*")
    stopifnot(all(abs(rowSums(win_terms) - qlogis(row$base_win)) < 1e-8),
      all(abs(rowSums(margin_terms) - row$base_margin) < 1e-8, na.rm = TRUE))
    colnames(win_terms) <- paste0("win_", colnames(win_terms))
    colnames(margin_terms) <- paste0("spread_", colnames(margin_terms))
    row <- cbind(row, win_terms, margin_terms)
    for (method in methods) {
      add_win <- slopes[method, "win"] * row[[method]]
      add_margin <- slopes[method, "margin"] * row[[method]]
      usable <- valid & is.finite(add_win) & is.finite(add_margin)
      results[[length(results) + 1L]] <- transform(row,
        candidate = method, training_n = nrow(training), matched = usable,
        win = ifelse(usable, plogis(qlogis(base_win) + add_win), base_win),
        spread = ifelse(usable, base_margin + add_margin, base_margin),
        log_odds_change = ifelse(usable, add_win, NA_real_),
        margin_change = ifelse(usable, add_margin, NA_real_))
    }
    cat("Window", block$fold, "team games", nrow(row), "feature ready", sum(valid),
      "earlier calibration rows", nrow(training), "\n")
  }
  emitted[[i]] <- row[valid, c("home_win", "margin", "base_win", "base_margin", methods)]
}
predictions <- do.call(rbind, results)
stopifnot(all(predictions$win[!predictions$matched] == predictions$base_win[!predictions$matched]),
  all(predictions$spread[!predictions$matched] == predictions$base_margin[!predictions$matched], na.rm = TRUE),
  all(predictions$margin_change[predictions$matched & predictions[[methods[1]]] == 0 &
    predictions[[methods[2]]] == 0 & predictions[[methods[3]]] == 0 & predictions[[methods[4]]] == 0] == 0))
write.csv(predictions, file.path(out, "predictions.csv"), row.names = FALSE)

week_interval <- function(differences, dates) {
  if (!length(differences)) return(c(NA_real_, NA_real_))
  groups <- split(differences, as.integer(dates) %/% 7L)
  sizes <- lengths(groups)
  totals <- vapply(groups, sum, numeric(1))
  set.seed(104)
  replicate(500L, {
    draw <- sample.int(length(groups), replace = TRUE)
    sum(totals[draw]) / sum(sizes[draw])
  }) |> stats::quantile(c(.025, .975), names = FALSE)
}

errors <- function(r, control = FALSE) {
  p <- if (control) r$base_win else r$win
  spread <- if (control) r$base_margin else r$spread
  p <- pmin(1 - 1e-6, pmax(1e-6, p))
  cbind(log_loss = -r$home_win * log(p) - (1 - r$home_win) * log1p(-p),
    brier = (p - r$home_win)^2, margin_mae = abs(r$margin - spread),
    team_mae = (abs(r$home - (r$total + spread) / 2) + abs(r$away - (r$total - spread) / 2)) / 2)
}

assess <- function(r) {
  paired <- r[r$matched, ]
  test <- errors(paired)
  base <- errors(paired, TRUE)
  delta <- test - base
  intervals <- vapply(colnames(delta), function(metric) week_interval(delta[, metric], paired$game_date), numeric(2))
  folds <- rowsum(delta, paired$fold) / as.vector(table(paired$fold))
  training <- unique(r[c("fold", "training_n")])
  coverage_pass <- nrow(paired) >= 300L && all(training$training_n >= 200L) && nrow(folds) == 3L
  gain <- colMeans(delta)
  list(paired_games = nrow(paired), changed_win_games = sum(abs(paired$log_odds_change) > 1e-8),
    changed_spread_games = sum(abs(paired$margin_change) > 1e-8), training = training,
    baseline = as.list(colMeans(base)), trial = as.list(colMeans(test)),
    paired_delta = as.list(gain), paired_intervals = as.list(as.data.frame(intervals)),
    full_slate_delta = as.list(colMeans(errors(r) - errors(r, TRUE), na.rm = TRUE)),
    average_absolute_win_change_pp = mean(abs(paired$win - paired$base_win)) * 100,
    average_absolute_margin_change = mean(abs(paired$margin_change)),
    coverage_pass = coverage_pass,
    historical_win_gate = coverage_pass && gain["log_loss"] <= -.002 && intervals[2, "log_loss"] < 0 && max(folds[, "log_loss"]) <= .01,
    historical_score_gate = coverage_pass && gain["team_mae"] <= -.10 && intervals[2, "team_mae"] < 0 &&
      gain["margin_mae"] < 0 && max(folds[, "team_mae"]) <= .5)
}

report <- setNames(lapply(methods, function(method) assess(predictions[predictions$candidate == method, ])), methods)
jsonlite::write_json(report, file.path(out, "comparison.json"), auto_unbox = TRUE, pretty = TRUE, digits = 10)
print(do.call(rbind, lapply(report, function(candidate) unlist(candidate[c("paired_games", "paired_delta", "coverage_pass")]))))
