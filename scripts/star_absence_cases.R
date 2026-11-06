# Research-only case matching and walk-forward probability evaluation.
.libPaths(c(".R-library", .libPaths()))
source("R/model.R")
source("R/historical_availability.R")

output <- "artifacts/star-absence-cases"
dir.create(output, recursive = TRUE, showWarnings = FALSE)
audit <- readRDS("artifacts/injury-combination-medical/audit.rds")
stopifnot(identical(tools::md5sum(names(audit$hashes)), audit$hashes))
games <- read.csv("data/history.csv", colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
games <- games[games$season == 2023 & games$completed & games$season_type == 2 & !games$cup_final, ]
games <- build_features(games)
games$Medical <- audit$features[["Medical Out count"]][match(games$game_id, audit$features$game_id)]
games$Count <- audit$features[["Out count"]][match(games$game_id, audit$features$game_id)]
games$Minutes <- audit$features[["Lost minutes"]][match(games$game_id, audit$features$game_id)]
games$Usage <- audit$features[["Lost usage"]][match(games$game_id, audit$features$game_id)]
games$Replacement <- audit$features[["Replacement scoring rate"]][match(games$game_id, audit$features$game_id)]

# All-NBA 2022–23 as of May 2023; Lillard's September trade precedes this sample.
stars <- data.frame(player = c("Giannis Antetokounmpo", "Luka Doncic", "Joel Embiid",
  "Shai Gilgeous-Alexander", "Jayson Tatum", "Jaylen Brown", "Jimmy Butler",
  "Stephen Curry", "Nikola Jokic", "Donovan Mitchell", "De'Aaron Fox",
  "LeBron James", "Damian Lillard", "Julius Randle", "Domantas Sabonis"),
  team_id = c("15", "6", "20", "25", "2", "2", "14", "9", "7", "5", "23", "13", "15", "18", "23"))
stars$key <- availability_name(stars$player)
players <- read.csv("data/basketball_player_boxes.csv", colClasses = c(game_id = "character",
  player_id = "character", team_id = "character"))
players <- players[players$season == 2023, ]
players$key <- availability_name(players$name)
# ESPN's display suffix differs from the award and report name.
players$key[players$key == "jimmybutleriii" & players$player_id == "6430"] <- "jimmybutler"
star_id <- lapply(seq_len(nrow(stars)), function(i)
  unique(players$player_id[players$key == stars$key[i] & players$team_id == stars$team_id[i]]))
stopifnot(all(lengths(star_id) == 1L))
stars$espn_id <- unlist(star_id)
box_index <- split(players[c("game_id", "team_id", "player_id", "minutes", "did_not_play")],
  paste(players$game_id, players$team_id, sep = "|"))
archive <- read_availability_history()
archive <- archive[archive$forecast_game_id %in% games$game_id, ]
archive_index <- split(archive, archive$forecast_game_id)
appearances <- list()
games$Star <- NA_real_
for (i in seq_len(nrow(games))) {
  g <- games[i, ]
  if (!is.finite(g$Medical)) next
  snap <- availability_for_game(archive_index[[g$game_id]], g)
  stopifnot(snap$coverage_ready, snap$report_at_utc <= snap$cutoff_utc)
  rows <- snap$rows
  rows$key <- availability_name(rows$report_player_name, surname_first = TRUE)
  rows$key[!is.na(rows$key) & rows$key == "jimmybutleriii" & rows$espn_team_id == "14"] <- "jimmybutler"
  rows$medical <- rows$status == "Out" & startsWith(tolower(trimws(rows$reason)), "injury/illness")
  home <- rows$espn_team_id == g$home_id
  is_star <- paste(rows$espn_team_id, rows$key) %in% paste(stars$team_id, stars$key)
  games$Star[i] <- sum(rows$medical & is_star & !home) - sum(rows$medical & is_star & home)
  for (j in which(stars$team_id %in% c(g$home_id, g$away_id))) {
    s <- stars[j, ]
    actual <- box_index[[paste(g$game_id, s$team_id, sep = "|")]]
    if (is.null(actual) || anyNA(actual$minutes) || abs(sum(actual$minutes) - 240) > 1e-5) next
    minute <- sum(actual$minutes[actual$player_id == s$espn_id])
    player_report <- rows[rows$espn_team_id == s$team_id & rows$key == s$key, ]
    status <- if (nrow(player_report) == 1L) player_report$status else NA_character_
    medical <- nrow(player_report) == 1L && isTRUE(player_report$medical)
    label <- if (medical && minute == 0) "Out" else if (minute > 0 && !isTRUE(status == "Out")) "Played" else NA_character_
    if (is.na(label)) next
    home_team <- s$team_id == g$home_id
    appearances[[length(appearances) + 1L]] <- data.frame(game_id = g$game_id, date = g$game_date,
      player = s$player, team_id = s$team_id, team = if (home_team) g$home_team else g$away_team,
      opponent = if (home_team) g$away_team else g$home_team,
      opponent_id = if (home_team) g$away_id else g$home_id,
      home = home_team, venue = if (g$neutral_site) "Neutral" else if (home_team) "Home" else "Away",
      status = label, minutes = minute,
      home_medical = sum(rows$medical & home), away_medical = sum(rows$medical & !home),
      injury_status = ifelse(is.na(status), "Not listed", status), report_at = snap$report_at_utc)
  }
}
appearances <- do.call(rbind, appearances)

signal_names <- c("Medical", "Count", "Minutes", "Usage", "Replacement", "Star")
fit_slope <- function(rows, column) {
  rows <- rows[is.finite(rows[[column]]), ]
  if (nrow(rows) < 30L) return(NA_real_)
  x <- rows[[column]]
  scale <- sqrt(mean(x^2))
  if (scale < 1e-8 || mean(x * (rows$baseline - rows$home_win)) >= 0) return(0)
  s <- x / scale
  base <- qlogis(rows$baseline)
  loss <- function(b) {
    eta <- base + b * s
    mean(pmax(eta, 0) + log1p(exp(-abs(eta))) - rows$home_win * eta) + .005 * b^2 / 2
  }
  optimize(loss, c(0, 8))$minimum / scale
}

calibration <- forecasts <- list()
for (start in as.character(seq(as.Date("2023-12-01"), as.Date("2024-04-01"), by = "month"))) {
  earlier <- games[games$game_date < start, ]
  g <- games[format(games$game_date, "%Y-%m") == substr(start, 1, 7), ]
  fit <- fit_candidate("logistic", earlier)
  g$baseline <- predict_candidate(fit, g)
  if (length(calibration)) {
    prior <- do.call(rbind, calibration)
    stopifnot(max(prior$game_date) < min(g$game_date))
    slopes <- setNames(vapply(signal_names, function(s) fit_slope(prior, s), numeric(1)), signal_names)
    adjustment <- sweep(as.matrix(g[signal_names]), 2, slopes, "*")
    blend <- (adjustment[, "Minutes"] + adjustment[, "Usage"]) / 2
    blend[!is.finite(blend)] <- adjustment[!is.finite(blend), "Medical"]
    adjustment <- cbind(adjustment, Hybrid = blend)
    active <- is.finite(adjustment)
    adjustment[!active] <- 0
    result <- as.data.frame(plogis(qlogis(g$baseline) + adjustment))
    for (s in colnames(adjustment)) result[[s]][adjustment[, s] == 0] <- g$baseline[adjustment[, s] == 0]
    names(active) <- NULL
    colnames(active) <- paste0("issued_", colnames(adjustment))
    terms <- sweep(model_matrix(g, "logistic"), 2, fit$coefficients / fit$scale, "*")
    colnames(terms) <- paste0("term_", colnames(terms))
    stopifnot(max(abs(rowSums(terms) - qlogis(g$baseline))) < 1e-8)
    forecasts[[length(forecasts) + 1L]] <- data.frame(game_id = g$game_id, baseline = g$baseline,
      result, active, terms, medical_slope = slopes["Medical"], row.names = NULL)
  }
  calibration[[length(calibration) + 1L]] <- g
}
forecast <- do.call(rbind, forecasts)
cases <- merge(appearances, forecast, by = "game_id")
cases <- cases[cases$issued_Medical, ]
models <- c("baseline", signal_names, "Hybrid")
for (model in models) cases[[model]] <- ifelse(cases$home, cases[[model]], 1 - cases[[model]])
cases$medical_if_star_plays <- ifelse(cases$status == "Out",
  plogis(qlogis(cases$Medical) + cases$medical_slope), NA_real_)

match_cases <- function(cases, same_venue = TRUE) {
  idx <- seq_len(nrow(cases))
  out <- data.frame(i = idx[cases$status == "Out"], cases[cases$status == "Out", c("player", "team_id", "opponent_id")])
  played <- data.frame(j = idx[cases$status == "Played"], cases[cases$status == "Played", c("player", "team_id", "opponent_id")])
  pairs <- merge(out, played, by = c("player", "team_id", "opponent_id"))
  a <- cases[pairs$i, ]; b <- cases[pairs$j, ]
  pairs$gap <- abs(a$baseline - b$baseline)
  pairs$days <- abs(as.numeric(a$date - b$date))
  pairs$a <- a$game_id; pairs$b <- b$game_id
  pairs <- pairs[pairs$gap <= .12 & pairs$days <= 120 & (!same_venue | a$venue == b$venue), ]
  pairs <- pairs[order(pairs$gap, pairs$days, pairs$a, pairs$b, pairs$player), ]
  used <- character()
  take <- logical(nrow(pairs))
  for (i in seq_len(nrow(pairs))) {
    ids <- c(pairs$a[i], pairs$b[i])
    if (any(ids %in% used)) next
    take[i] <- TRUE
    used <- c(used, ids)
  }
  pairs[take, ]
}

evaluate <- function(pairs) {
  selected <- rbind(transform(cases[pairs$i, ], pair = seq_len(nrow(pairs))),
    transform(cases[pairs$j, ], pair = seq_len(nrow(pairs))))
  scores <- games[match(selected$game_id, games$game_id), ]
  selected$team_points <- ifelse(selected$home, scores$home_score, scores$away_score)
  selected$opponent_points <- ifelse(selected$home, scores$away_score, scores$home_score)
  selected$won <- selected$team_points > selected$opponent_points
  metrics <- function(rows) do.call(rbind, lapply(models, function(name) {
    p <- pmin(1 - 1e-6, pmax(1e-6, rows[[name]]))
    data.frame(model = name, n = nrow(rows),
      issued = if (name == "baseline") nrow(rows) else sum(rows[[paste0("issued_", name)]]),
      log_loss = mean(ifelse(rows$won, -log(p), -log1p(-p))),
      brier = mean((p - rows$won)^2),
      correct = sum((p >= .5) == rows$won))
  }))
  all_issued <- Reduce(`&`, selected[paste0("issued_", models[-1])])
  # Keep a common pair only when every candidate issued for both games.
  complete_pair <- selected$pair %in% unique(selected$pair[!all_issued])
  common <- selected[!complete_pair, ]
  list(games = selected, policy = metrics(selected),
    common = if (nrow(common)) metrics(common) else NULL,
    medical_mean_star_only_pp = mean((selected$medical_if_star_plays - selected$Medical) * 100, na.rm = TRUE))
}

primary <- match_cases(cases)
broader <- match_cases(cases, FALSE)
stopifnot(!anyDuplicated(c(primary$a, primary$b)), !anyDuplicated(c(broader$a, broader$b)))
strict <- evaluate(primary)
loose <- evaluate(broader)
write.csv(strict$games, file.path(output, "same_venue_games.csv"), row.names = FALSE)
write.csv(loose$games, file.path(output, "any_venue_games.csv"), row.names = FALSE)
jsonlite::write_json(list(strict = strict[names(strict) != "games"], broader = loose[names(loose) != "games"]),
  file.path(output, "summary.json"), auto_unbox = TRUE, pretty = TRUE, digits = 10)
cat("Same venue:", nrow(primary), "pairs; same opponent across venues:", nrow(broader), "pairs\n")
print(strict$policy)
print(loose$policy)
