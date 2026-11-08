# Separate exploratory study; never writes frozen inputs, models, or forecasts.
suppressPackageStartupMessages(library(dplyr))
suppressPackageStartupMessages(library(tidyr))
cache <- "data/cache/upset_pregame"

implied <- function(a) ifelse(a > 0, 100 / (100 + a), abs(a) / (100 + abs(a)))
classify <- function(margin, period) {
  ifelse(margin > 0, "win", ifelse(margin >= -5 | period > 4, "close_loss", "other_loss"))
}

# Strict earlier dates make the target's own result unavailable to every window.
prior_profile <- function(d) {
  rows <- lapply(seq_len(nrow(d)), function(i) {
    past <- d[d$game_date < d$game_date[i], ]
    recent <- tail(past, 10)
    earlier <- head(past, max(0, nrow(past) - 10))
    ready <- nrow(recent) >= 5
    rate <- function(num, den) {
      if (!ready || anyNA(recent[c(num, den)]) || sum(recent[[den]]) <= 0) return(NA_real_)
      sum(recent[[num]]) / sum(recent[[den]])
    }
    data.frame(game_id = d$game_id[i], team_id = d$team_id[i], prior_n = nrow(past),
      prior_date = if (nrow(past)) as.character(max(past$game_date)) else NA_character_,
      margin10 = if (ready) mean(recent$margin) else NA_real_,
      form_change = if (ready && nrow(earlier) >= 5) mean(recent$margin) - mean(earlier$margin) else NA_real_,
      three_share = rate("fg3a", "fga"), allow_three = rate("opp_fg3a", "opp_fga"),
      orb_rate = rate("oreb", "orb_chances"), allow_orb = rate("opp_oreb", "opp_orb_chances"),
      tov_rate = rate("turnovers", "poss"), force_tov = rate("opp_turnovers", "poss"),
      pace = if (ready && !anyNA(recent[c("poss", "minutes")]))
        sum(recent$poss) / sum(recent$minutes) * 48 else NA_real_)
  })
  bind_rows(rows)
}

cluster_coefficient <- function(fit, clusters, term = "x") {
  # Weekly score clusters allow games in the same week to share disturbances.
  X <- model.matrix(fit)
  stopifnot(length(clusters) == nrow(X), fit$converged, fit$rank == ncol(X))
  bread <- solve(crossprod(X, X * as.numeric(fit$weights)))
  scores <- rowsum(X * as.numeric(residuals(fit, type = "response")), clusters, reorder = FALSE)
  G <- nrow(scores); n <- nrow(X); k <- ncol(X)
  stopifnot(G > k, n > k)
  variance <- bread %*% crossprod(scores) %*% bread * G / (G - 1) * (n - 1) / (n - k)
  estimate <- unname(coef(fit)[term]); se <- sqrt(variance[term, term])
  c(estimate = estimate, se = se, low = estimate - qt(.975, G - 1) * se,
    high = estimate + qt(.975, G - 1) * se, p = 2 * pt(-abs(estimate / se), G - 1), clusters = G)
}

self_check <- function() {
  stopifnot(abs(implied(120) - 100 / 220) < 1e-12,
    identical(classify(c(1, -5, -6, -9), c(4, 4, 4, 5)), c("win", "close_loss", "other_loss", "close_loss")))
  d <- data.frame(game_id = as.character(1:8), team_id = "1", game_date = as.Date("2021-01-01") + 0:7,
    margin = 1:8, fg3a = 30, fga = 80, opp_fg3a = 31, opp_fga = 81,
    oreb = 10, orb_chances = 40, opp_oreb = 11, opp_orb_chances = 41,
    turnovers = 12, opp_turnovers = 13, poss = 100, minutes = 48)
  a <- prior_profile(d)
  d$margin[8] <- 999; d$fg3a[8] <- 999
  b <- prior_profile(d)
  stopifnot(identical(a, b), a$margin10[6] == 3, is.na(a$margin10[5]),
    all(as.Date(a$prior_date[-1]) < d$game_date[-1]))
  d$margin[6] <- 99
  changed <- prior_profile(d)
  stopifnot(changed$margin10[6] == a$margin10[6], changed$margin10[7] != a$margin10[7])
  d$game_date[7] <- d$game_date[6]
  same_date <- prior_profile(d)
  stopifnot(same_date$prior_n[6] == same_date$prior_n[7])
  invisible(TRUE)
}
self_check()
if ("--self-check" %in% commandArgs(TRUE)) {
  cat("Analysis cutoff, odds, and outcome checks passed\n")
  quit(status = 0)
}

games <- read.csv(file.path(cache, "games_odds.csv"), colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
games$game_date <- as.Date(games$game_date)
games$neutral_site <- tolower(as.character(games$neutral_site)) == "true"
stopifnot(!anyDuplicated(games$game_id), all(table(games$season) == 1230), all(games$period >= 4))
box_path <- file.path(cache, "team_boxes.csv")
boxes <- read.csv(if (file.exists(box_path)) box_path else "data/basketball_team_boxes.csv",
                  colClasses = c(game_id = "character", team_id = "character", opponent_id = "character"))
stopifnot(!anyDuplicated(paste(boxes$game_id, boxes$team_id)))
stats <- c("fg3a", "fga", "fta", "oreb", "dreb", "turnovers")
box <- boxes |> select(game_id, team_id, all_of(stats))
opp <- box |> rename(opponent_id = team_id) |> rename_with(~ paste0("opp_", .x), all_of(stats))
teams <- bind_rows(
  games |> transmute(game_id, game_date, season, period, team_id = home_id, opponent_id = away_id, margin = home_score - away_score),
  games |> transmute(game_id, game_date, season, period, team_id = away_id, opponent_id = home_id, margin = away_score - home_score)
) |> left_join(box, by = c("game_id", "team_id")) |> left_join(opp, by = c("game_id", "opponent_id")) |>
  mutate(poss = ((fga + .44 * fta - oreb + turnovers) +
                   (opp_fga + .44 * opp_fta - opp_oreb + opp_turnovers)) / 2,
    minutes = 48 + 5 * (period - 4), orb_chances = oreb + opp_dreb, opp_orb_chances = opp_oreb + dreb) |>
  arrange(game_date, game_id)
profiles <- teams |> group_by(season, team_id) |>
  group_modify(~ prior_profile(mutate(.x, team_id = .y$team_id)) |> select(-team_id)) |> ungroup()
stopifnot(all((profiles |> group_by(season, team_id) |> summarise(first_n = first(prior_n), .groups = "drop"))$first_n == 0))

# Cup championships affect recovery even though they are not study outcomes.
rest_games <- games |> select(game_id, game_date, home_id, away_id, season)
cup_path <- file.path(cache, "excluded_cup_finals.csv")
if (file.exists(cup_path)) {
  cup <- read.csv(cup_path, colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
  cup$game_date <- as.Date(cup$game_date)
  rest_games <- bind_rows(rest_games, cup |> select(all_of(names(rest_games))))
}
rest <- bind_rows(rest_games |> transmute(game_id, game_date, season, team_id = home_id),
                  rest_games |> transmute(game_id, game_date, season, team_id = away_id)) |>
  arrange(game_date, game_id) |> group_by(season, team_id) |>
  mutate(rest = pmin(7, as.numeric(game_date - lag(game_date)))) |> ungroup() |> select(game_id, team_id, rest)
profiles <- profiles |> left_join(rest, by = c("game_id", "team_id"))

if (!"consensus_home_probability" %in% names(games)) games$consensus_home_probability <- NA_real_
games <- games |> mutate(hraw = implied(home_moneyline), araw = implied(away_moneyline),
  overround = hraw + araw,
  effective_source = case_when(odds_phase == "close" ~ "reported_close",
    is.finite(consensus_home_probability) ~ "consensus_approx_30min", odds_phase == "open" ~ "reported_open",
    TRUE ~ "unavailable"),
  hp = ifelse(effective_source == "consensus_approx_30min", consensus_home_probability, hraw / overround),
  dog_home = hp < .5, probability = pmin(hp, 1 - hp),
  moneyline = ifelse(dog_home, home_moneyline, away_moneyline),
  qualify_price = ifelse(effective_source %in% c("reported_close", "reported_open"), moneyline >= 120, NA),
  qualify_probability = probability <= .45,
  eligible = is.finite(hp) & hp > 0 & hp < 1 & hp != .5 &
    (coalesce(qualify_price, FALSE) | qualify_probability),
  dog_id = ifelse(dog_home, home_id, away_id), favorite_id = ifelse(dog_home, away_id, home_id),
  dog_team = ifelse(dog_home, home_team, away_team), favorite_team = ifelse(dog_home, away_team, home_team),
  margin = ifelse(dog_home, home_score - away_score, away_score - home_score),
  outcome = classify(margin, period), home = as.numeric(dog_home & !neutral_site))
stopifnot(all(games$overround[is.finite(games$overround)] > .8), all(games$overround[is.finite(games$overround)] < 1.5))
dog <- profiles |> select(-season) |> rename(dog_id = team_id) |>
  rename_with(~ paste0("dog_", .x), -c(game_id, dog_id))
fav <- profiles |> select(-season) |> rename(favorite_id = team_id) |>
  rename_with(~ paste0("fav_", .x), -c(game_id, favorite_id))
d <- games |> filter(eligible) |> left_join(dog, by = c("game_id", "dog_id")) |>
  left_join(fav, by = c("game_id", "favorite_id")) |>
  mutate(rest_diff = dog_rest - fav_rest, margin_diff = dog_margin10 - fav_margin10,
    form_change = dog_form_change - fav_form_change,
    three_share = dog_three_share, three_matchup = (dog_three_share + fav_allow_three) / 2,
    pace = (dog_pace + fav_pace) / 2, rebound_matchup = (dog_orb_rate + fav_allow_orb) / 2,
    turnover_matchup = (dog_tov_rate + fav_force_tov) / 2,
    dog_b2b = dog_rest == 1, favorite_b2b = fav_rest == 1,
    close_margin_loss = margin < 0 & margin >= -5, overtime_loss = margin < 0 & period > 4,
    logitp = qlogis(probability), week = floor(as.numeric(game_date - as.Date("2021-10-01")) / 7),
    win = as.integer(outcome == "win"), close_loss = as.integer(outcome == "close_loss"),
    band = cut(probability, c(0, .15, .25, .35, .40, .50), right = FALSE))
d$last_meeting <- vapply(seq_len(nrow(d)), function(i) {
  past <- games |> filter(season == d$season[i], game_date < d$game_date[i],
    (home_id == d$dog_id[i] & away_id == d$favorite_id[i]) |
      (away_id == d$dog_id[i] & home_id == d$favorite_id[i])) |> arrange(game_date)
  if (!nrow(past)) return(NA_real_)
  last <- tail(past, 1)
  if (last$home_id == d$dog_id[i]) last$home_score - last$away_score else last$away_score - last$home_score
}, numeric(1))
stopifnot(!anyDuplicated(d$game_id), all(is.na(d$dog_prior_date) | as.Date(d$dog_prior_date) < d$game_date),
  all(is.na(d$fav_prior_date) | as.Date(d$fav_prior_date) < d$game_date))
availability_path <- file.path(cache, "availability_features.csv")
d$medical_out_advantage <- NA_real_
d$absence_shock_advantage <- NA_real_
if (file.exists(availability_path)) {
  availability <- read.csv(availability_path, colClasses = c(game_id = "character"))
  stopifnot(!anyDuplicated(availability$game_id))
  matched <- match(d$game_id, availability$game_id)
  d$medical_out_advantage <- ifelse(d$dog_home, -1, 1) * availability$medical_out_home_minus_away[matched]
  d$absence_shock_advantage <- ifelse(d$dog_home, -1, 1) *
    (availability$home_out_deviation5[matched] - availability$away_out_deviation5[matched])
}
d$market_move <- NA_real_
market_path <- file.path(cache, "market_features.csv")
if (file.exists(market_path)) {
  market <- read.csv(market_path, colClasses = c(game_id = "character"))
  stopifnot(!anyDuplicated(market$game_id))
  matched <- match(d$game_id, market$game_id)
  d$market_move <- ifelse(d$dog_home, 1, -1) *
    (market$close_home_probability[matched] - market$open_home_probability[matched])
}
write.csv(d, file.path(cache, "analysis_games.csv"), row.names = FALSE)
coverage <- games |> group_by(season, effective_source) |> summarise(games = n(), .groups = "drop")
write.csv(coverage, file.path(cache, "coverage.csv"), row.names = FALSE)
providers <- games |> group_by(season, effective_source, provider_name) |> summarise(games = n(),
  consensus_fills = sum(is.finite(consensus_home_probability)), .groups = "drop")
write.csv(providers, file.path(cache, "provider_coverage.csv"), row.names = FALSE)
counts <- d |> group_by(season) |> summarise(n = n(), wins = sum(win), close_losses = sum(close_loss),
  other_losses = sum(outcome == "other_loss"), expected_wins = sum(probability),
  overtime_losses = sum(margin < 0 & period > 4), ot_losses_over5 = sum(margin < -5 & period > 4), .groups = "drop")
write.csv(counts, file.path(cache, "outcomes.csv"), row.names = FALSE)
bands <- d |> group_by(season, band) |> summarise(n = n(), wins = sum(win), close_losses = sum(close_loss),
  other_losses = sum(outcome == "other_loss"),
  mean_probability = mean(probability), win_rate = mean(win), close_rate = mean(close_loss), .groups = "drop")
write.csv(bands, file.path(cache, "probability_bands.csv"), row.names = FALSE)

features <- c("home", "rest_diff", "margin_diff", "form_change", "last_meeting", "three_share",
              "three_matchup", "pace", "rebound_matchup", "turnover_matchup", "medical_out_advantage",
              "absence_shock_advantage", "market_move")
feature_coverage <- d |> group_by(season) |>
  summarise(across(all_of(features), ~ sum(is.finite(.x))), .groups = "drop")
write.csv(feature_coverage, file.path(cache, "feature_coverage.csv"), row.names = FALSE)
descriptive <- d |> group_by(outcome) |> summarise(n = n(), mean_market = mean(probability),
  across(all_of(features), ~ if (all(is.na(.x))) NA_real_ else mean(.x, na.rm = TRUE)), .groups = "drop")
write.csv(descriptive, file.path(cache, "outcome_profiles.csv"), row.names = FALSE)
season_profiles <- d |> group_by(season, outcome) |> summarise(n = n(),
  across(c(probability, margin_diff, medical_out_advantage),
    list(mean = ~ mean(.x, na.rm = TRUE), observed = ~ sum(is.finite(.x)))), .groups = "drop")
write.csv(season_profiles, file.path(cache, "season_outcome_profiles.csv"), row.names = FALSE)
effects <- list()
for (cohort in c("pooled", "paired_only", "consensus_boundary_removed"))
for (feature in features) for (target in c("win", "close_loss", "close_given_loss")) {
  z <- d[is.finite(d[[feature]]), ]
  if (cohort == "paired_only") z <- z[z$effective_source %in% c("reported_close", "reported_open"), ]
  if (cohort == "consensus_boundary_removed") z <- z[!(is.finite(z$consensus_home_probability) & abs(z$probability - .45) < .000051), ]
  if (target == "close_given_loss") z <- z[z$win == 0, ]
  z$y <- z[[if (target == "win") "win" else "close_loss"]]
  scale <- if (feature == "home") 1 else sd(z[[feature]])
  if (nrow(z) < 100 || !is.finite(scale) || scale == 0) next
  z$x <- z[[feature]] / scale
  formula <- reformulate(c("logitp", if (n_distinct(z$season) > 1) "factor(season)",
    if (feature != "home") "home", "x"), response = "y")
  fit <- glm(formula, data = z, family = binomial())
  effect <- cluster_coefficient(fit, z$week)
  # The companion estimate separates a basketball association from information beyond the market.
  without_market <- glm(reformulate(c(if (n_distinct(z$season) > 1) "factor(season)",
    if (feature != "home") "home", "x"), response = "y"), data = z, family = binomial())
  raw_effect <- cluster_coefficient(without_market, z$week)
  stage <- if (feature %in% c("absence_shock_advantage", "market_move")) "exploratory_followup" else "initial"
  effects[[length(effects) + 1]] <- data.frame(cohort, stage, feature, target, n = nrow(z), scale,
    odds_ratio = exp(effect["estimate"]), low = exp(effect["low"]), high = exp(effect["high"]),
    p = effect["p"], clusters = effect["clusters"],
    without_market_odds_ratio = exp(raw_effect["estimate"]), without_market_low = exp(raw_effect["low"]),
    without_market_high = exp(raw_effect["high"]), without_market_p = raw_effect["p"])
}
effects <- bind_rows(effects) |> group_by(cohort) |> mutate(p_holm = p.adjust(p, method = "holm"),
  without_market_p_holm = p.adjust(without_market_p, method = "holm"),
  p_holm_combined = p.adjust(c(p, without_market_p), method = "holm")[seq_len(n())],
  without_market_p_holm_combined = p.adjust(c(p, without_market_p), method = "holm")[n() + seq_len(n())]) |> ungroup()
write.csv(effects, file.path(cache, "associations.csv"), row.names = FALSE)

# Fixed small candidate, chronological checks only; no model/threshold selection.
scores <- list()
for (prediction_cohort in c("pooled", "paired_only")) for (holdout_year in 2022:2025) {
  z <- d |> filter(is.finite(rest_diff), is.finite(margin_diff))
  if (prediction_cohort == "paired_only") z <- z |> filter(effective_source == "reported_close")
  train <- z |> filter(.data$season < holdout_year)
  test <- z |> filter(.data$season == holdout_year)
  if (nrow(train) < 100 || nrow(test) < 100) next
  win_market <- glm(win ~ logitp, train, family = binomial())
  win_simple <- glm(win ~ logitp + home + rest_diff + margin_diff, train, family = binomial())
  losses <- train |> filter(win == 0)
  close_market <- glm(close_loss ~ logitp, losses, family = binomial())
  close_simple <- glm(close_loss ~ logitp + home + rest_diff + margin_diff, losses, family = binomial())
  pw0 <- predict(win_market, test, type = "response")
  pw1 <- predict(win_simple, test, type = "response")
  qc0 <- predict(close_market, test, type = "response")
  qc1 <- predict(close_simple, test, type = "response")
  for (target in c("win", "close_loss", "close_given_loss")) {
    test$y <- test[[if (target == "win") "win" else "close_loss"]]
    test$calibrated <- switch(target, win = pw0, close_loss = (1 - pw0) * qc0, close_given_loss = qc0)
    test$simple <- switch(target, win = pw1, close_loss = (1 - pw1) * qc1, close_given_loss = qc1)
    test$target <- target
    test$cohort <- prediction_cohort
    selected <- if (target == "close_given_loss") test |> filter(win == 0) else test
    scores[[length(scores) + 1]] <- selected |>
      select(game_id, game_date, week, season, cohort, target, y, probability, calibrated, simple)
  }
  stopifnot(all(pw0 + (1-pw0)*qc0 <= 1), all(pw1 + (1-pw1)*qc1 <= 1))
}
scores <- bind_rows(scores)
if (nrow(scores)) {
  scores <- scores |> mutate(across(c(probability, calibrated, simple), ~ pmax(1e-8, pmin(1 - 1e-8, .x))))
  write.csv(scores, file.path(cache, "chronological_predictions.csv"), row.names = FALSE)
  long <- scores |> pivot_longer(c(probability, calibrated, simple), names_to = "model", values_to = "p") |>
    filter(!(target != "win" & model == "probability")) |>
    mutate(logloss = -(y * log(p) + (1 - y) * log(1 - p)), brier = (y - p)^2)
  score_summary <- long |> group_by(cohort, season, target, model) |>
    summarise(n = n(), logloss = mean(logloss), brier = mean(brier), .groups = "drop")
  write.csv(score_summary, file.path(cache, "chronological_scores.csv"), row.names = FALSE)
  set.seed(20261107)
  intervals <- list()
  for (prediction_cohort in unique(scores$cohort))
  for (target_name in unique(scores$target)) for (metric in c("logloss", "brier")) {
    z <- scores |> filter(.data$target == target_name, .data$cohort == prediction_cohort)
    z$delta <- if (metric == "logloss") -(z$y * log(z$simple) + (1-z$y) * log(1-z$simple)) +
      (z$y * log(z$calibrated) + (1-z$y) * log(1-z$calibrated)) else
        (z$y - z$simple)^2 - (z$y - z$calibrated)^2
    blocks <- split(z$delta, z$week)
    boot <- replicate(1000, mean(unlist(blocks[sample.int(length(blocks), length(blocks), replace = TRUE)])))
    intervals[[length(intervals) + 1]] <- data.frame(cohort = prediction_cohort, target = target_name, metric, n = nrow(z), delta = mean(z$delta),
      low = quantile(boot, .025), high = quantile(boot, .975))
  }
  write.csv(bind_rows(intervals), file.path(cache, "chronological_intervals.csv"), row.names = FALSE)
  # Four-week blocks test sensitivity to dependence beyond the primary weekly blocks.
  set.seed(20261109)
  longblock_intervals <- list()
  for (prediction_cohort in unique(scores$cohort))
  for (target_name in unique(scores$target)) for (metric in c("logloss", "brier")) {
    z <- scores |> filter(.data$target == target_name, .data$cohort == prediction_cohort)
    delta <- if (metric == "logloss") -(z$y * log(z$simple) + (1-z$y) * log(1-z$simple)) +
      (z$y * log(z$calibrated) + (1-z$y) * log(1-z$calibrated)) else
        (z$y - z$simple)^2 - (z$y - z$calibrated)^2
    block_id <- floor(as.numeric(as.Date(z$game_date) - as.Date("2021-10-01")) / 28)
    blocks <- split(delta, block_id)
    boot <- replicate(1000, mean(unlist(blocks[sample.int(length(blocks), length(blocks), replace = TRUE)])))
    longblock_intervals[[length(longblock_intervals) + 1]] <- data.frame(cohort = prediction_cohort,
      target = target_name, metric, n = nrow(z), blocks = length(blocks), delta = mean(delta),
      low = quantile(boot, .025), high = quantile(boot, .975))
  }
  write.csv(bind_rows(longblock_intervals), file.path(cache, "chronological_28day_intervals.csv"), row.names = FALSE)
}
cat("Study rows:", nrow(d), "\n")
print(counts)
print(effects)

# Export aggregate evidence only; individual source records remain in ignored cache.
set.seed(20261108)
calibration_blocks <- split(d$win - d$probability, d$week)
calibration_boot <- replicate(2000, mean(unlist(calibration_blocks[
  sample.int(length(calibration_blocks), length(calibration_blocks), replace = TRUE)])))
calibration <- list(observed_minus_expected = mean(d$win - d$probability),
  low = unname(quantile(calibration_boot, .025)), high = unname(quantile(calibration_boot, .975)),
  method = "Calendar-week block percentile bootstrap", repetitions = 2000, seed = 20261108)
inputs <- c(file.path(cache, c("games_odds.csv", "team_boxes.csv", "availability_features.csv", "market_features.csv")),
  "scripts/upset_pregame_research.R", "data/model_selection.json")
result <- list(kind = "retrospective_exploratory_upset_study", generated_at_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  input_md5 = as.list(tools::md5sum(inputs)), R_version = R.version.string,
  package_versions = list(dplyr = as.character(packageVersion("dplyr")), tidyr = as.character(packageVersion("tidyr"))),
  totals = list(games = nrow(games), qualifying = nrow(d), wins = sum(d$win), close_losses = sum(d$close_loss),
    other_losses = sum(d$outcome == "other_loss"), market_expected_wins = sum(d$probability)),
  coverage = coverage, outcomes = counts, bands = bands, feature_coverage = feature_coverage,
  outcome_profiles = descriptive, season_outcome_profiles = season_profiles, associations = effects,
  market_calibration = calibration,
  chronological_scores = if (exists("score_summary")) score_summary else NULL,
  chronological_intervals = if (exists("intervals")) bind_rows(intervals) else NULL,
  chronological_28day_intervals = if (exists("longblock_intervals")) bind_rows(longblock_intervals) else NULL,
  limitations = c("Source-labelled closing fields have no exact historical quote times",
    "Consensus values are publisher-reported approximately 30-minute snapshots, without raw prices",
    "Weekly uncertainty does not fully account for dependence across weeks",
    "Repeatedly examined historical seasons are not fresh prospective evidence"))
jsonlite::write_json(result, "docs/research/UPSET_PREGAME_RESULTS.json", auto_unbox = TRUE, pretty = TRUE,
  digits = NA, na = "null", null = "null")

suppressPackageStartupMessages(library(ggplot2))
band_totals <- d |> group_by(band) |> summarise(n = n(), win = mean(win), close_loss = mean(close_loss),
  other_loss = mean(outcome == "other_loss"), market = mean(probability), .groups = "drop")
band_totals$label <- factor(c("Below 15%", "15–25%", "25–35%", "35–40%", "40–45%"),
                            levels = c("Below 15%", "15–25%", "25–35%", "35–40%", "40–45%"))
bars <- band_totals |> pivot_longer(c(win, close_loss, other_loss), names_to = "outcome", values_to = "rate") |>
  mutate(outcome = factor(outcome, levels = c("win", "close_loss", "other_loss"),
    labels = c("Underdog win", "Close loss", "Other loss")))
plot <- ggplot(bars, aes(label, rate, fill = outcome)) +
  geom_col(width = .7, color = "white", linewidth = .4, position = position_stack(reverse = TRUE)) +
  geom_text(aes(label = sprintf("%.1f%%", 100 * rate)), position = position_stack(vjust = .5, reverse = TRUE), size = 4) +
  geom_point(data = band_totals, aes(label, market), inherit.aes = FALSE, shape = 18, size = 3.5) +
  geom_text(data = band_totals, aes(label, 1.035, label = paste0("n = ", format(n, big.mark = ","))), inherit.aes = FALSE, size = 3.8) +
  scale_fill_manual(values = c("Underdog win" = "#75A6B2", "Close loss" = "#E7BE78", "Other loss" = "#E3E7E8")) +
  scale_y_continuous(labels = function(x) paste0(round(x*100), "%"), breaks = seq(0, 1, .25), limits = c(0, 1.08), expand = c(0, 0)) +
  labs(title = "Higher market chances meant more wins and close losses",
    subtitle = paste(format(nrow(d), big.mark = ","), "qualifying underdogs · Five regular seasons · Retrospective pooled-source study"),
    x = "Pregame no-vig market win probability", y = "Share of games", fill = NULL,
    caption = sprintf("Close loss: loss by ≤5 points or any overtime loss. Black diamond: mean market win chance.\nClosing-labelled pairs plus approximately 30-minute consensus supplements; %d games lack usable odds.", sum(games$effective_source == "unavailable"))) +
  theme_minimal(base_size = 13) + theme(panel.grid.major.x = element_blank(), legend.position = "top",
    plot.title = element_text(face = "bold"), plot.caption = element_text(hjust = 0), plot.margin = margin(15, 20, 15, 15))
ggsave("docs/research/UPSET_PREGAME_OUTCOMES.png", plot, width = 11, height = 6.5, dpi = 160, bg = "white")

feature_labels <- c(home = "Home venue", rest_diff = "Rest advantage", margin_diff = "Recent margin advantage",
  form_change = "Improvement in recent form", last_meeting = "Previous meeting margin",
  three_share = "Underdog three-point attempt share", three_matchup = "Three-point matchup exposure",
  pace = "Expected pace", rebound_matchup = "Offensive-rebound matchup", turnover_matchup = "Turnover matchup",
  medical_out_advantage = "Opponent Injury/Illness Out count advantage",
  absence_shock_advantage = "Opponent absence-count increase*", market_move = "Pregame market movement toward dog*")
forest <- effects |> filter(cohort == "pooled", target %in% c("win", "close_loss")) |>
  mutate(label = factor(feature_labels[feature], levels = rev(feature_labels)),
    target = factor(target, levels = c("win", "close_loss"), labels = c("Underdog win", "Close loss")))
plot <- ggplot(forest, aes(odds_ratio, label)) + geom_vline(xintercept = 1, linetype = "dashed", color = "#8C989B") +
  geom_errorbar(aes(xmin = low, xmax = high), orientation = "y", width = .15, color = "#426B77") +
  geom_point(color = "#244C59", size = 2) + facet_wrap(~target) +
  scale_x_log10(breaks = c(.8, .9, 1, 1.1, 1.2)) +
  labs(title = "No tested factor showed a clear added association beyond the market",
    subtitle = "Odds ratios per 1 SD higher feature (home: home vs. away/neutral); 95% approximate weekly-cluster intervals",
    x = "Outcome odds ratio · 1 means no additional association", y = NULL,
    caption = "Adjusted for market probability, season and venue. All pooled intervals cross 1; no Holm-adjusted discoveries.\n*Exploratory follow-ups after the initial null results. Sample sizes vary; counts do not measure player value.") +
  theme_minimal(base_size = 11) + theme(panel.grid.major.y = element_blank(), plot.title = element_text(face = "bold"),
    plot.caption = element_text(hjust = 0), plot.margin = margin(15, 20, 15, 15))
ggsave("docs/research/UPSET_PREGAME_ASSOCIATIONS.png", plot, width = 12, height = 7, dpi = 160, bg = "white")
