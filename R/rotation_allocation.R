# Post-study runtime scenario correction. Frozen rotation/injury feature sources,
# fitted coefficients and historical predictions are intentionally not modified.
if (!exists("rotation_delta", mode = "function")) source("R/rotation.R")

joint_rotation_method <- "post_study_joint_role_maxflow_v1"

allocate_rotation_minutes_joint <- function(rotation, out_player_ids, cap = 48, tolerance = 1e-8) {
  unavailable <- function(reason, feasible = NA, ...) list(ready = FALSE, feasible = feasible,
    reason = reason, allocation_method = joint_rotation_method, scenario_only = TRUE, ...)
  required <- c("player_id", "minutes", "position")
  if (!is.data.frame(rotation) || !all(required %in% names(rotation)) || !nrow(rotation) ||
      anyNA(rotation[required]) || anyDuplicated(as.character(rotation$player_id)) ||
      any(!nzchar(as.character(rotation$player_id))) || !is.numeric(rotation$minutes) ||
      length(cap) != 1L || !is.numeric(cap) || !is.finite(cap) || cap <= 0 || cap > 48 ||
      length(tolerance) != 1L || !is.numeric(tolerance) || !is.finite(tolerance) || tolerance <= 0 || tolerance > 1e-4 ||
      any(!is.finite(rotation$minutes)) || any(rotation$minutes < 0 | rotation$minutes > cap + tolerance) ||
      abs(sum(rotation$minutes) - 240) > max(1e-6, tolerance))
    return(unavailable("Supply unique identities and a complete 240-minute reference rotation, each player between zero and 48 minutes"))
  if ("team_id" %in% names(rotation) && (anyNA(rotation$team_id) || length(unique(rotation$team_id)) != 1L))
    return(unavailable("A joint allocation must describe exactly one known team"))
  out_player_ids <- as.character(out_player_ids)
  if (anyNA(out_player_ids) || anyDuplicated(out_player_ids) ||
      any(!out_player_ids %in% as.character(rotation$player_id)))
    return(unavailable("Out-player identities must be unique known reference players"))
  original_ids <- as.character(rotation$player_id)
  r <- rotation[order(original_ids), , drop = FALSE]
  r$player_id <- as.character(r$player_id)
  out <- r$player_id %in% out_player_ids
  missing <- which(out & r$minutes > tolerance)
  recipients <- which(!out & r$minutes > tolerance & r$minutes < cap - tolerance)
  if (any(vapply(r$position[missing], function(x) !length(rotation_role(x)), logical(1))))
    return(unavailable("A positive-minute absence has no known G/F/C role"))
  empty_allocations <- data.frame(from_player_id = character(), to_player_id = character(),
    minutes = numeric(), method = character(), stringsAsFactors = FALSE)
  r$projected_minutes <- r$minutes
  r$projected_minutes[out] <- 0
  demand <- sum(r$minutes[missing])
  # Source -> absent player -> compatible recipient -> sink. Recipient-to-sink
  # capacity is shared across all absences, so flexible roles cannot steal the
  # only capacity needed by another absence without residual rerouting.
  source <- 1L
  out_nodes <- seq_along(missing) + 1L
  recipient_nodes <- seq_along(recipients) + length(missing) + 1L
  sink <- length(missing) + length(recipients) + 2L
  capacity <- flow <- matrix(0, sink, sink)
  if (length(missing)) capacity[source, out_nodes] <- r$minutes[missing]
  if (length(recipients)) capacity[recipient_nodes, sink] <- cap - r$minutes[recipients]
  for (i in seq_along(missing)) for (j in seq_along(recipients)) {
    compatible <- length(intersect(rotation_role(r$position[missing[i]]),
      rotation_role(r$position[recipients[j]]))) > 0L
    if (compatible) capacity[out_nodes[i], recipient_nodes[j]] <- r$minutes[missing[i]]
  }
  add_flow <- function(from, to, amount) {
    flow[from, to] <<- flow[from, to] + amount
    flow[to, from] <<- flow[to, from] - amount
  }
  # Keep the existing reference-minute proportional preference when feasible.
  # A partial seed is never labelled infeasible: residual max-flow below can
  # reverse an earlier assignment to free scarce compatible capacity.
  for (i in seq_along(missing)) {
    left <- capacity[source, out_nodes[i]]
    while (left > tolerance) {
      eligible <- which(capacity[out_nodes[i], recipient_nodes] > tolerance &
        capacity[recipient_nodes, sink] - flow[recipient_nodes, sink] > tolerance)
      if (!length(eligible)) break
      weights <- r$minutes[recipients[eligible]]
      gains <- pmin(left * weights / sum(weights),
        capacity[recipient_nodes[eligible], sink] - flow[recipient_nodes[eligible], sink])
      if (sum(gains) <= tolerance) break
      for (j in seq_along(eligible)) {
        recipient <- recipient_nodes[eligible[j]]
        add_flow(source, out_nodes[i], gains[j])
        add_flow(out_nodes[i], recipient, gains[j])
        add_flow(recipient, sink, gains[j])
      }
      left <- left - sum(gains)
    }
  }
  augmentations <- 0L
  repeat {
    residual <- capacity - flow
    parent <- integer(sink); parent[source] <- source
    queue <- source; cursor <- 1L
    while (cursor <= length(queue) && parent[sink] == 0L) {
      from <- queue[cursor]; cursor <- cursor + 1L
      # Canonical player-ID order is the deterministic tie rule, independent
      # of incoming roster/status row order. Reverse edges permit rerouting.
      next_nodes <- which(parent == 0L & residual[from, ] > tolerance)
      if (length(next_nodes)) {
        parent[next_nodes] <- from
        queue <- c(queue, next_nodes)
      }
    }
    if (parent[sink] == 0L) break
    node <- sink; amount <- Inf
    while (node != source) {
      amount <- min(amount, residual[parent[node], node]); node <- parent[node]
    }
    node <- sink
    while (node != source) {
      add_flow(parent[node], node, amount); node <- parent[node]
    }
    augmentations <- augmentations + 1L
  }
  assigned <- sum(flow[source, out_nodes])
  unallocated <- max(0, demand - assigned)
  if (unallocated > max(1e-6, tolerance)) {
    reachable <- which(parent != 0L)
    return(unavailable(sprintf("No feasible joint allocation under the declared G/F/C roles and 48-minute caps: %.6g minutes remain unallocated", unallocated),
      feasible = FALSE, required_minutes = demand, assigned_minutes = assigned,
      unallocated_minutes = unallocated,
      blocked_absence_ids = r$player_id[missing[out_nodes %in% reachable]],
      saturated_recipient_ids = r$player_id[recipients[recipient_nodes %in% reachable]],
      allocations = empty_allocations))
  }
  allocations <- list()
  for (i in seq_along(missing)) for (j in seq_along(recipients)) {
    amount <- flow[out_nodes[i], recipient_nodes[j]]
    if (amount > tolerance) allocations[[length(allocations) + 1L]] <- data.frame(
      from_player_id = r$player_id[missing[i]], to_player_id = r$player_id[recipients[j]], minutes = amount,
      method = "joint G/F/C capacity; proportional reference-minute seed; residual max-flow; 48-minute cap; scenario-only",
      stringsAsFactors = FALSE)
  }
  if (length(recipients)) r$projected_minutes[recipients] <- r$minutes[recipients] + flow[recipient_nodes, sink]
  r$minute_change <- r$projected_minutes - r$minutes
  if (abs(sum(r$projected_minutes) - 240) > max(1e-6, tolerance) ||
      any(r$projected_minutes < -tolerance | r$projected_minutes > cap + tolerance))
    return(unavailable("Joint solver did not reconcile the complete capped rotation"))
  r <- r[match(original_ids, r$player_id), , drop = FALSE]
  list(ready = TRUE, feasible = TRUE,
    reason = "Feasible conditional rotation; joint capacity correction is post-study and not new predictive evidence",
    rotation = r, allocations = if (length(allocations)) do.call(rbind, allocations) else empty_allocations,
    allocation_method = joint_rotation_method, scenario_only = TRUE, required_minutes = demand,
    assigned_minutes = assigned, unallocated_minutes = unallocated, residual_augmentations = augmentations)
}

project_rotation_joint <- function(rotation, statuses, model, as_of = Sys.time(),
    max_status_age_hours = 24, uncertain_scenario = FALSE, conditional_snapshot = FALSE) {
  validate_rotation_model(model)
  unavailable <- function(reason) rotation_not_ready(reason,
    allocation_method = joint_rotation_method, scenario_only = TRUE, no_probability_conversion = TRUE)
  r <- rotation
  if (!all(c("player_id", "minutes", "position", "team_id") %in% names(r)))
    return(unavailable("Incomplete baseline roster or minutes"))
  if (as.Date(model$trained_through) >= as.Date(as_of, tz = "America/New_York"))
    return(unavailable("Impact fit is not strictly earlier than forecast date"))
  if (anyNA(r[c("player_id", "minutes", "position", "team_id")]) || anyDuplicated(r$player_id) ||
      any(!is.finite(r$minutes)) || any(r$minutes < 0 | r$minutes > 48 + 1e-8) ||
      abs(sum(r$minutes) - 240) > 1e-6)
    return(unavailable("Baseline must have unique identities and 240 finite minutes, each between zero and 48"))
  if (!all(c("player_id", "status", "reported_at") %in% names(statuses)))
    return(unavailable("Availability has no verified report timestamps"))
  if (anyNA(statuses$player_id) || anyDuplicated(statuses$player_id) || any(!statuses$player_id %in% r$player_id))
    return(unavailable("Unmatched or ambiguous availability identity"))
  report_time <- as.POSIXct(statuses$reported_at, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
  age <- as.numeric(difftime(as_of, report_time, units = "hours"))
  if (any(!is.na(age) & (age < 0 | age > max_status_age_hours)))
    return(unavailable("Availability report is future-dated or stale"))
  unknown_report <- anyNA(age)
  if (unknown_report && !conditional_snapshot)
    return(unavailable("Availability report time is missing; only an explicit conditional snapshot scenario can proceed"))
  if (conditional_snapshot) {
    if (!"retrieved_at" %in% names(statuses)) return(unavailable("Conditional source snapshot needs a retrieval timestamp"))
    retrieval <- as.POSIXct(statuses$retrieved_at, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
    retrieval_age <- as.numeric(difftime(as_of, retrieval, units = "hours"))
    if (anyNA(retrieval_age) || any(retrieval_age < 0 | retrieval_age > max_status_age_hours))
      return(unavailable("Conditional source snapshot is stale or undated"))
  }
  status <- tolower(trimws(as.character(statuses$status)))
  if (any(!status %in% c("out", "ir", "available", "probable", "questionable", "doubtful", "dtd")))
    return(unavailable("Unknown availability status"))
  uncertain <- statuses$player_id[status %in% c("probable", "questionable", "doubtful", "dtd")]
  if (length(uncertain) && !uncertain_scenario)
    return(unavailable("Uncertain participation: choose an explicitly conditional scenario"))
  out_ids <- statuses$player_id[status %in% c("out", "ir")]
  allocation <- allocate_rotation_minutes_joint(r, out_ids)
  if (!allocation$ready) {
    allocation$no_probability_conversion <- TRUE
    return(allocation)
  }
  projected <- r
  projected$minutes <- allocation$rotation$projected_minutes
  # Keep the archived fitted association math and coefficients unchanged. This
  # new runtime allocation supplies no new impact estimator or historical test.
  answer <- rotation_delta(r, projected, model$effects)
  if (!answer$ready) {
    answer$rotation <- r
    answer$rotation$projected_minutes <- projected$minutes
    answer$rotation$minute_change <- projected$minutes - r$minutes
    answer$rotation$effect <- model$effects$effect[match(r$player_id, model$effects$player_id)]
  }
  impacts <- model$effects[match(r$player_id, model$effects$player_id), ]
  active <- r$minutes > 0 | projected$minutes > 0
  transported <- is.finite(impacts$effect) & (is.na(impacts$last_team_id) | impacts$last_team_id != r$team_id)
  if (any(active & transported)) {
    answer$ready <- FALSE
    answer$reason <- "Player/team changed since impact fit; transported impact unsupported"
    answer$delta_margin <- NULL
    answer$rotation$contribution <- NULL
  }
  answer$allocations <- allocation$allocations
  answer$allocation_method <- joint_rotation_method
  answer$scenario_only <- TRUE
  answer$allocation_evidence <- "Post-study joint-capacity software correction; unchanged fitted game-level associations; no new historical predictive evidence or causal player impact"
  answer$no_probability_conversion <- TRUE
  answer$scenario <- if (length(uncertain)) "If all uncertain and unlisted players are available for the projected minutes" else
    "If all unlisted players are available for the projected minutes"
  if (conditional_snapshot) answer$scenario <- paste("If these cached reported absences hold;", answer$scenario)
  answer$publication_time_unknown <- unknown_report
  answer$conditional_snapshot <- conditional_snapshot
  answer$availability_complete <- FALSE
  answer
}
