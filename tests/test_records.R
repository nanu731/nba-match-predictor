source("R/data.R")

# Synthetic standings test parser rules, never model features or benchmark results.
entries <- lapply(1:30, function(id) list(
  team = list(id = as.character(id), displayName = paste("Fixture team", id)),
  stats = list(list(name = "wins", value = 3), list(name = "losses", value = 2))))
fixture <- list(season = list(year = 2027L), children = list(
  list(standings = list(entries = entries[1:15])),
  list(standings = list(entries = entries[16:30]))))
records <- normalize_records(fixture, 2026L)
stopifnot(nrow(records) == 30L, !anyDuplicated(records$team_id),
  identical(records$team_id, as.character(1:30)),
  all(records$wins == 3), all(records$losses == 2), all(records$games_played == 5))
reject <- function(payload, year = 2026L) {
  stopifnot(inherits(try(normalize_records(payload, year), silent = TRUE), "try-error"))
}
reject(fixture, 2025L)
for (year in list(NA_real_, Inf, 2026.5, "2026", c(2025, 2026))) reject(fixture, year)
bad <- fixture; bad$season$year <- NULL; reject(bad)
bad <- fixture; bad$children <- NULL; reject(bad)
bad <- fixture; bad$children <- list(); reject(bad)
bad <- fixture; bad$children[[1]]$standings$entries <- NULL; reject(bad)
bad <- fixture; bad$children[[1]]$standings$entries <- entries[1:14]; reject(bad)
bad <- fixture; bad$children[[1]]$standings$entries[[1]] <- entries[[2]]; reject(bad)
bad <- fixture; bad$children[[1]]$standings$entries[[1]]$team$id <- "31"; reject(bad)
bad <- fixture; bad$children[[1]]$standings$entries[[1]]$stats <- NULL; reject(bad)
for (value in list(NULL, NA_real_, NaN, Inf, -1, 1.5, "3", TRUE)) {
  bad <- fixture
  bad$children[[1]]$standings$entries[[1]]$stats[[1]]$value <- value
  reject(bad)
}
bad <- fixture; bad$children[[1]]$standings$entries[[1]]$stats <- list(list(name = "wins", value = 3)); reject(bad)
bad <- fixture; bad$children[[1]]$standings$entries[[1]]$stats[[3]] <- list(name = "wins", value = 3); reject(bad)
zero <- fixture
for (conference in seq_along(zero$children)) for (entry in 1:15) for (stat in 1:2)
  zero$children[[conference]]$standings$entries[[entry]]$stats[[stat]]$value <- 0
stopifnot(all(normalize_records(zero, 2026L)$games_played == 0))
cat("PASS: full-team standings, exact season, zero season, missing/duplicate teams, malformed counts\n")

check_cached_audit <- function() {
  repo <- normalizePath(".")
  work <- tempfile("cached-audit-")
  dir.create(work)
  on.exit(unlink(work, recursive = TRUE), add = TRUE)
  for (directory in c("R", "scripts", "data", "data/cache")) dir.create(file.path(work, directory))
  stopifnot(file.copy("R/data.R", file.path(work, "R/data.R")),
    file.copy("scripts/fetch_history.R", file.path(work, "scripts/fetch_history.R")),
    file.copy("data/history.csv", file.path(work, "data/history.csv")))
  snapshots <- list.files("data/cache", pattern = "^espn_[0-9]{6}\\.json$", full.names = TRUE)
  stopifnot(length(snapshots) == 21L, all(file.copy(snapshots, file.path(work, "data/cache"))))
  writeLines("Successful audit fixture remains unchanged", file.path(work, "data/source_audit.json"))
  setwd(work)
  on.exit(setwd(repo), add = TRUE, after = FALSE)
  hashes <- function() tools::md5sum(sort(list.files(".", recursive = TRUE, full.names = TRUE)))
  before <- hashes()
  output <- system2(file.path(R.home("bin"), "Rscript"), c("scripts/fetch_history.R", "--cached"), stdout = TRUE, stderr = TRUE)
  stopifnot(is.null(attr(output, "status")), identical(before, hashes()),
    any(grepl("no files written", output, fixed = TRUE)))
  unlink("data/cache/espn_202310.json")
  before <- hashes()
  output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
    c("scripts/fetch_history.R", "--cached"), stdout = TRUE, stderr = TRUE))
  stopifnot(attr(output, "status") != 0L, identical(before, hashes()),
    !file.exists("data/source_audit_failure.json"))
  cat("PASS: successful and failed cached audits write no files\n")
}
check_cached_audit()
