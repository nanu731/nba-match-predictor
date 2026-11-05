.libPaths(c(".R-library", .libPaths()))
source("R/rotation_allocation.R")
near <- function(x, y) isTRUE(all.equal(as.numeric(x), as.numeric(y), tolerance = 1e-8))
now <- as.POSIXct("2026-11-05 11:00:00", tz = "UTC")
make_rotation <- function(minutes, roles) data.frame(player_id = as.character(seq_along(minutes)),
  team_id = "13", minutes = minutes, position = roles, stringsAsFactors = FALSE)
make_model <- function(r) list(kind = "experimental_game_level_rotation_association",
  unit = "margin_points_per_48", effects = data.frame(player_id = r$player_id,
    effect = seq_along(r$player_id), last_team_id = "13"), venue = 0, trained_through = "2026-04-12")
statuses <- data.frame(player_id = c("1", "2"), status = "Out", reported_at = "2026-11-05T10:00:00Z")
projection_by_id <- function(answer) {
  r <- answer$rotation
  stats::setNames(r$projected_minutes[order(r$player_id)], sort(r$player_id))
}
check_assignment <- function(r, out, answer) {
  stopifnot(answer$ready, near(sum(answer$rotation$minutes), 240),
    near(sum(answer$rotation$projected_minutes), 240), all(answer$rotation$projected_minutes <= 48 + 1e-8),
    all(answer$rotation$projected_minutes >= 0),
    all(answer$rotation$projected_minutes[answer$rotation$player_id %in% out] == 0),
    answer$scenario_only, answer$allocation_method == "post_study_joint_role_maxflow_v1")
  a <- answer$allocations
  if (nrow(a)) {
    stopifnot(near(sum(a$minutes), sum(r$minutes[r$player_id %in% out])),
      all(a$from_player_id %in% out), all(!a$to_player_id %in% out))
    for (i in seq_len(nrow(a))) stopifnot(length(intersect(
      rotation_role(r$position[match(a$from_player_id[i], r$player_id)]),
      rotation_role(r$position[match(a$to_player_id[i], r$player_id)]))) > 0L)
  }
}

# Expert2: the scarce C role must retain access to the flexible G-C recipient.
r <- make_rotation(c(8, 8, 40, 40, 48, 48, 48), c("G", "C", "G-C", "G", "F", "F", "F"))
model <- make_model(r)
old_g_first <- project_rotation(r, statuses, model, as_of = now)
old_c_first <- project_rotation(r, statuses[2:1, ], model, as_of = now)
stopifnot(!old_g_first$ready, old_c_first$ready)
joint <- allocate_rotation_minutes_joint(r, c("1", "2"))
check_assignment(r, c("1", "2"), joint)
stopifnot(near(joint$rotation$projected_minutes, c(0, 0, 48, 48, 48, 48, 48)), joint$residual_augmentations > 0L)
wrapped <- project_rotation_joint(r, statuses, model, as_of = now)
stopifnot(wrapped$ready, wrapped$no_probability_conversion, wrapped$scenario_only,
  grepl("Post-study", wrapped$allocation_evidence), !wrapped$availability_complete)
check_assignment(r, c("1", "2"), wrapped)

# Expert4: a G/F absence cannot consume capacity needed by a G-only absence.
flexible <- make_rotation(c(24, 24, 24, 24, 48, 48, 48), c("G/F", "G", "G", "F", "C", "C", "C"))
flex_result <- allocate_rotation_minutes_joint(flexible, c("1", "2"))
check_assignment(flexible, c("1", "2"), flex_result)
stopifnot(near(flex_result$rotation$projected_minutes, c(0, 0, 48, 48, 48, 48, 48)))

# Input/status ordering changes neither feasibility nor ID-keyed allocation.
# Renaming the two absent IDs also cannot make a feasible role network fail.
for (order in list(7:1, c(2, 4, 1, 7, 3, 5, 6), c(3, 1, 5, 2, 6, 4, 7))) {
  for (reference in list(r, flexible)) {
    expected <- allocate_rotation_minutes_joint(reference, c("1", "2"))
    permuted <- allocate_rotation_minutes_joint(reference[order, ], c("2", "1"))
    check_assignment(reference, c("1", "2"), permuted)
    stopifnot(identical(projection_by_id(expected), projection_by_id(permuted)),
      identical(expected$allocations, permuted$allocations))
    adapter <- project_rotation_joint(reference[order, ], statuses[2:1, ], make_model(reference), as_of = now)
    stopifnot(adapter$ready, identical(projection_by_id(expected), projection_by_id(adapter)))
  }
}
renamed <- flexible
renamed$player_id[1:2] <- c("2", "1")
stopifnot(allocate_rotation_minutes_joint(renamed, c("1", "2"))$ready)

# Proportional prior-minute preference remains in the simple feasible case;
# iterative caps are conserved rather than manufacturing a zero-minute player.
simple <- make_rotation(rep(30, 8), c(rep("G", 4), rep("F", 4)))
simple_result <- allocate_rotation_minutes_joint(simple, "1")
check_assignment(simple, "1", simple_result)
stopifnot(near(simple_result$rotation$projected_minutes, c(0, 40, 40, 40, 30, 30, 30, 30)),
  simple_result$residual_augmentations == 0L)
caps <- simple; caps$minutes <- c(44, 47, 40, 9, 25, 25, 25, 25)
capped <- allocate_rotation_minutes_joint(caps, "1")
check_assignment(caps, "1", capped)
stopifnot(near(capped$rotation$projected_minutes, c(0, 48, 48, 44, 25, 25, 25, 25)))
unchanged <- allocate_rotation_minutes_joint(simple, character())
stopifnot(unchanged$ready, near(unchanged$rotation$projected_minutes, simple$minutes), nrow(unchanged$allocations) == 0L)
continuing <- make_rotation(c(0, rep(40, 6)), c("G", rep("F", 6)))
continued <- allocate_rotation_minutes_joint(continuing, "1")
stopifnot(continued$ready, near(continued$rotation$projected_minutes, continuing$minutes),
  continued$required_minutes == 0, nrow(continued$allocations) == 0L)

# True role/cap infeasibility has an explicit unmet demand after max-flow, not a
# failure of a greedy policy. Additional zero-reference players cannot repair it.
impossible <- r; impossible$position[4] <- "F"
failed <- allocate_rotation_minutes_joint(impossible, c("1", "2"))
stopifnot(!failed$ready, identical(failed$feasible, FALSE), near(failed$unallocated_minutes, 8),
  grepl("declared", failed$reason), is.null(failed$rotation))
zero <- rbind(impossible, data.frame(player_id = "8", team_id = "13", minutes = 0, position = "G"))
stopifnot(!allocate_rotation_minutes_joint(zero, c("1", "2"))$ready)
bad <- r; bad$position[1] <- "UNKNOWN"
stopifnot(!allocate_rotation_minutes_joint(bad, c("1", "2"))$ready)
bad <- r; bad$minutes[7] <- 47
stopifnot(!allocate_rotation_minutes_joint(bad, c("1", "2"))$ready)
bad <- r; bad$minutes[7] <- 49; bad$minutes[6] <- 47
stopifnot(!allocate_rotation_minutes_joint(bad, c("1", "2"))$ready)
bad <- r; bad$player_id[2] <- "1"
stopifnot(!allocate_rotation_minutes_joint(bad, "1")$ready,
  !allocate_rotation_minutes_joint(r, "unknown")$ready,
  !allocate_rotation_minutes_joint(r, c("1", "1"))$ready)

# The new adapter preserves the archived source, timing, uncertainty and effect
# support boundaries. It does not reinterpret unknown as healthy or add a model.
unknown_status <- statuses; unknown_status$status[1] <- "Unknown"
stale <- statuses; stale$reported_at <- "2026-11-01T10:00:00Z"
future <- statuses; future$reported_at <- "2026-11-06T10:00:00Z"
uncertain <- statuses; uncertain$status[2] <- "Questionable"
stopifnot(!project_rotation_joint(r, unknown_status, model, as_of = now)$ready,
  !project_rotation_joint(r, stale, model, as_of = now)$ready,
  !project_rotation_joint(r, future, model, as_of = now)$ready,
  !project_rotation_joint(r, uncertain, model, as_of = now)$ready,
  project_rotation_joint(r, uncertain, model, as_of = now, uncertain_scenario = TRUE)$ready)
unknown_time <- statuses; unknown_time$reported_at <- NA_character_
unknown_time$retrieved_at <- "2026-11-05T10:30:00Z"
stopifnot(!project_rotation_joint(r, unknown_time, model, as_of = now)$ready)
conditional <- project_rotation_joint(r, unknown_time, model, as_of = now, conditional_snapshot = TRUE)
stopifnot(conditional$ready, conditional$publication_time_unknown, conditional$conditional_snapshot,
  grepl("cached reported absences hold", conditional$scenario))
unknown_time$retrieved_at <- "2026-11-01T10:30:00Z"
stopifnot(!project_rotation_joint(r, unknown_time, model, as_of = now, conditional_snapshot = TRUE)$ready)
unmapped <- statuses; unmapped$player_id[1] <- NA_character_
duplicate <- rbind(statuses, statuses[1, ])
stopifnot(!project_rotation_joint(r, unmapped, model, as_of = now)$ready,
  !project_rotation_joint(r, duplicate, model, as_of = now)$ready)
unseen <- model; unseen$effects <- unseen$effects[-3, ]
unsupported <- project_rotation_joint(r, statuses, unseen, as_of = now)
stopifnot(!unsupported$ready, is.null(unsupported$delta_margin),
  near(sum(unsupported$rotation$projected_minutes), 240), nrow(unsupported$allocations) > 0L)
transported <- model; transported$effects$last_team_id[3] <- "7"
stopifnot(!project_rotation_joint(r, statuses, transported, as_of = now)$ready)
same_date_fit <- model; same_date_fit$trained_through <- "2026-11-05"
stopifnot(!project_rotation_joint(r, statuses, same_date_fit, as_of = now)$ready)
cat("Post-study joint rotation allocation and conditional adapter tests passed.\n")
