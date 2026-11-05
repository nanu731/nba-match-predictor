.libPaths(c(".R-library", .libPaths()))
source("R/rotation.R")

expect_error <- function(expr) stopifnot(inherits(tryCatch({force(expr); NULL}, error = identity), "error"))
near <- function(x, y) isTRUE(all.equal(x, y, tolerance = 1e-8, check.attributes = FALSE))
now <- as.POSIXct("2026-11-04T12:00:00", format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
roster <- data.frame(player_id = as.character(1:8), name = paste("Player", 1:8),
  position = c(rep("G", 4), rep("F", 4)), team_id = "13", minutes = 30)
effects <- data.frame(player_id = as.character(1:8), effect = c(5, 1, 2, 3, 2, 2, 2, 2), last_team_id = "13")
model <- list(kind = "experimental_game_level_rotation_association", unit = "margin_points_per_48",
  effects = effects, venue = 2, trained_through = "2026-04-12")
status <- data.frame(player_id = "1", status = "Out", reported_at = "2026-11-04T10:00:00Z",
  retrieved_at = "2026-11-04T11:00:00Z")
scenario <- project_rotation(roster, status, model, as_of = now)
stopifnot(scenario$ready, near(sum(scenario$rotation$projected_minutes), 240),
  scenario$rotation$projected_minutes[1] == 0, near(sum(scenario$allocations$minutes), 30),
  all(scenario$allocations$to_player_id %in% c("2", "3", "4")), scenario$delta_margin < 0,
  !any(scenario$rotation$projected_minutes > 48), scenario$no_probability_conversion)
stopifnot(near(scenario$delta_margin, (-30 * 5 + 10 * 1 + 10 * 2 + 10 * 3) / 48))

# Existing absence or an unchanged scenario must not be subtracted twice.
absent <- roster
absent$minutes <- scenario$rotation$projected_minutes
again <- project_rotation(absent, status, model, as_of = now)
stopifnot(again$ready, near(again$delta_margin, 0), nrow(again$allocations) == 0)
same <- rotation_delta(roster, roster, effects)
stopifnot(same$ready, near(same$delta_margin, 0))
equal <- model; equal$effects$effect <- 2
equal_scenario <- project_rotation(roster, status, equal, as_of = now)
stopifnot(equal_scenario$ready, near(equal_scenario$delta_margin, 0))

# Iterative caps conserve all vacated minutes without an impossible player.
cap_roster <- roster
cap_roster$minutes <- c(44, 47, 40, 9, 25, 25, 25, 25)
cap <- project_rotation(cap_roster, status, model, as_of = now)
stopifnot(cap$ready, near(sum(cap$rotation$projected_minutes), 240), max(cap$rotation$projected_minutes) <= 48 + 1e-8)
only_guard <- roster; only_guard$position <- c("C", rep("G", 7))
stopifnot(!project_rotation(only_guard, status, model, as_of = now)$ready)
broken <- roster; broken$minutes[8] <- 29
stopifnot(!rotation_delta(broken, roster, effects)$ready)
unseen <- model; unseen$effects <- unseen$effects[-2, ]
withheld <- project_rotation(roster, status, unseen, as_of = now)
stopifnot(!withheld$ready, is.null(withheld$delta_margin), nrow(withheld$allocations) > 0,
  near(sum(withheld$rotation$projected_minutes), 240), anyNA(withheld$rotation$effect))
traded <- model; traded$effects$last_team_id[2] <- "7"
withheld_trade <- project_rotation(roster, status, traded, as_of = now)
stopifnot(!withheld_trade$ready, is.null(withheld_trade$delta_margin),
  nrow(withheld_trade$allocations) > 0, near(sum(withheld_trade$rotation$projected_minutes), 240))

# Unknown publication time may only enter the explicitly conditional fresh-snapshot mode.
unknown <- status; unknown$reported_at <- NA_character_
stopifnot(!project_rotation(roster, unknown, model, as_of = now)$ready)
conditional <- project_rotation(roster, unknown, model, as_of = now, conditional_snapshot = TRUE)
stopifnot(conditional$ready, conditional$publication_time_unknown, conditional$conditional_snapshot,
  grepl("cached reported absences hold", conditional$scenario))
stale <- unknown; stale$retrieved_at <- "2026-11-01T11:00:00Z"
stopifnot(!project_rotation(roster, stale, model, as_of = now, conditional_snapshot = TRUE)$ready)
future <- status; future$reported_at <- "2026-11-05T10:00:00Z"
stopifnot(!project_rotation(roster, future, model, as_of = now)$ready)
uncertain <- status; uncertain$status <- "DTD"
stopifnot(!project_rotation(roster, uncertain, model, as_of = now)$ready)
explicit <- project_rotation(roster, uncertain, model, as_of = now, uncertain_scenario = TRUE)
stopifnot(explicit$ready, grepl("uncertain", explicit$scenario), near(explicit$delta_margin, 0))
leaky <- model; leaky$trained_through <- "2026-11-04"
stopifnot(!project_rotation(roster, status, leaky, as_of = now)$ready)

# A name is only a mapping when normalized name AND team are unique.
inj <- data.frame(name = "Player 1", team = "LAL", status = "Out", reported_at = NA_character_)
mapped <- map_rotation_statuses(roster, inj, "LAL")
stopifnot(mapped$player_id == "1", grepl("exact normalized", mapped$mapping))
duplicate_roster <- roster; duplicate_roster$name[2] <- duplicate_roster$name[1]
stopifnot(is.na(map_rotation_statuses(duplicate_roster, inj, "LAL")$player_id))
stopifnot(all(is.na(map_rotation_statuses(roster, rbind(inj, inj), "LAL")$player_id)))
wrong_team <- inj; wrong_team$team <- "DEN"
stopifnot(is.na(map_rotation_statuses(roster, wrong_team, "LAL")$player_id))
ambiguous <- status; ambiguous$player_id <- NA_character_
stopifnot(!project_rotation(roster, ambiguous, model, as_of = now)$ready)

# Strict prior-date history with zeros for absent appearances; later changes cannot enter.
boxes <- do.call(rbind, lapply(seq_len(6), function(i) data.frame(
  game_id = as.character(100 + i), game_date = sprintf("2026-10-%02d", 20 + i),
  season = 2026L, team_id = "13", player_id = roster$player_id,
  name = roster$name, position = roster$position, minutes = if (i == 6) rep(999, 8) else roster$minutes)))
prior <- recent_rotation_minutes(boxes, "13", "2026-10-26", roster, season = 2026)
stopifnot(prior$ready, near(prior$rotation$minutes, rep(30, 8)), !"106" %in% prior$games)
perturbed <- boxes; perturbed$minutes[perturbed$game_date >= "2026-10-26"] <- -10000
perturbed$margin <- 999999
stopifnot(identical(prior, recent_rotation_minutes(perturbed, "13", "2026-10-26", roster, season = 2026)))
stopifnot(!recent_rotation_minutes(boxes, "13", "2026-10-25", roster, season = 2026)$ready,
  !recent_rotation_minutes(boxes, "13", "2026-10-26", roster, season = 2025)$ready)
index <- data.frame(game_id = as.character(101:106), game_date = sprintf("2026-10-%02d", 21:26),
  home_id = "13", away_id = "7", completed = TRUE, season = 2026L)
missing <- boxes[boxes$game_id != "103", ]
stopifnot(!recent_rotation_minutes(missing, "13", "2026-10-27", roster, season = 2026, expected_games = index)$ready)

# Independently constructed parser example: rounded minutes, DNP reason ignored for participants.
make_group <- function(team) list(team = list(id = team, abbreviation = paste0("T", team)),
  statistics = list(list(keys = list("minutes"), athletes = lapply(1:8, function(i) list(
    athlete = list(id = paste0(team, i), displayName = paste("Athlete", team, i), position = list(abbreviation = "G")),
    didNotPlay = FALSE, reason = "COACH'S DECISION", stats = list(if (i == 1) "29" else "30"))))))
payload <- list(header = list(id = "12345", season = list(year = 2027L), competitions = list(list(
  date = "2026-11-04T02:00Z", neutralSite = FALSE,
  status = list(type = list(completed = TRUE, detail = "Final")),
  competitors = list(list(homeAway = "home", team = list(id = "13"), score = "110"),
    list(homeAway = "away", team = list(id = "7"), score = "104"))))),
  boxscore = list(players = list(make_group("13"), make_group("7"))))
parsed <- normalize_rotation_summary(payload, "12345")
stopifnot(all(parsed$game_date == "2026-11-03"), all(parsed$margin == 6),
  all(parsed$home_score == 110), all(parsed$away_score == 104),
  near(sum(parsed$minutes[parsed$team_id == "13"]), 240), sum(parsed$minutes_raw[parsed$team_id == "13"]) == 239)
bad <- payload; bad$boxscore$players[[1]]$statistics[[1]]$athletes[[1]]$athlete$id <- NULL
expect_error(normalize_rotation_summary(bad))
bad <- payload; bad$boxscore$players[[1]]$statistics[[1]]$athletes[[1]]$stats <- list("--")
expect_error(normalize_rotation_summary(bad))
bad <- payload; bad$header$competitions[[1]]$status$type$completed <- FALSE
expect_error(normalize_rotation_summary(bad))
bad <- payload; bad$header$competitions[[1]]$neutralSite <- NULL
expect_error(normalize_rotation_summary(bad))
bad <- payload; bad$header$competitions[[1]]$neutralSite <- "false"
expect_error(normalize_rotation_summary(bad))
expect_error(normalize_rotation_summary(payload, "999"))

# Never replace a successful response with an invalid fetch; no network needed.
tmp <- tempfile("rotation_test_"); dir.create(tmp)
jsonlite::write_json(list(payload = payload, retrieved_at = "2026-11-04T12:00:00Z"),
  file.path(tmp, "rotation_espn_12345.json"), auto_unbox = TRUE)
before <- readBin(file.path(tmp, "rotation_espn_12345.json"), "raw", n = 100000)
games <- data.frame(game_id = "12345", game_date = "2026-11-03", season = 2026L, completed = TRUE,
  home_id = "13", away_id = "7", home_score = 110, away_score = 104, neutral_site = FALSE)
cached <- fetch_rotation_boxes(games, "2026-11-04", tmp, fetch = FALSE)
stopifnot(cached$audit$ready, cached$requests == 0,
  identical(before, readBin(file.path(tmp, "rotation_espn_12345.json"), "raw", n = 100000)))

# Supplied game identities, each score and venue must agree with the primary box.
for (field in c("home_id", "away_id", "home_score", "away_score", "neutral_site")) {
  wrong <- games
  wrong[[field]] <- switch(field, home_id = "999", away_id = "999", home_score = 111,
    away_score = 105, neutral_site = TRUE)
  expect_error(validate_rotation_box_index(parsed, wrong))
  rejected <- fetch_rotation_boxes(wrong, "2026-11-04", tmp, fetch = FALSE)
  stopifnot(!rejected$audit$ready, rejected$requests == 0, nrow(rejected$players) == 0,
    identical(before, readBin(file.path(tmp, "rotation_espn_12345.json"), "raw", n = 100000)))
}
# The same margin is insufficient: both individual final scores are verified.
wrong <- games; wrong$home_score <- 111; wrong$away_score <- 105
stopifnot(!fetch_rotation_boxes(wrong, "2026-11-04", tmp, fetch = FALSE)$audit$ready)
unknown_venue <- games; unknown_venue$neutral_site <- NA
stopifnot(!fetch_rotation_boxes(unknown_venue, "2026-11-04", tmp, fetch = FALSE)$audit$ready)
missing_venue <- games; missing_venue$neutral_site <- NULL
expect_error(fetch_rotation_boxes(missing_venue, "2026-11-04", tmp, fetch = FALSE))

# Artifact verification detects changed coefficients and incomplete/stale provenance.
real <- read_rotation_model()
manifest <- jsonlite::read_json("data/rotation_benchmark.json", simplifyVector = FALSE)
model_copy <- file.path(tmp, "model.rds")
benchmark_copy <- file.path(tmp, "benchmark.json")
file.copy("data/rotation_model.rds", model_copy)
file.copy("data/rotation_benchmark.json", benchmark_copy)
stopifnot(identical(read_rotation_model(model_copy, benchmark_copy)$effects, real$effects))
changed <- real; changed$effects$effect[1] <- changed$effects$effect[1] + 0.01
saveRDS(changed, model_copy)
expect_error(read_rotation_model(model_copy, benchmark_copy))

# A reserialized artifact cannot silently authorize a different design/source identity.
for (identity_file in c("data/rotation_design.json", "R/rotation.R", "scripts/rotation_pilot.R", "data/history.csv")) {
  bad <- manifest
  changed <- real
  changed$identities[[identity_file]] <- paste(rep("0", 32), collapse = "")
  bad$identities <- changed$identities
  saveRDS(changed, model_copy)
  bad$artifact$md5 <- rotation_hash(model_copy)
  jsonlite::write_json(bad, benchmark_copy, auto_unbox = TRUE, digits = 12)
  expect_error(read_rotation_model(model_copy, benchmark_copy))
}
bad <- manifest; bad$identities[["R/rotation.R"]] <- NULL
jsonlite::write_json(bad, benchmark_copy, auto_unbox = TRUE, digits = 12)
expect_error(read_rotation_model(model_copy, benchmark_copy))
bad <- manifest; bad$artifact$md5 <- NULL
jsonlite::write_json(bad, benchmark_copy, auto_unbox = TRUE, digits = 12)
expect_error(read_rotation_model(model_copy, benchmark_copy))
cat("PASS: rotation conservation, replacement equality/caps, existing absences, date leakage, source timing, identity, missing effects, parser/cache integrity and artifact provenance\n")
