source("R/basketball_data.R")
games <- read.csv("data/history.csv", colClasses = c(game_id = "character", home_id = "character", away_id = "character"))
games <- games[order(games$tipoff_utc, games$game_id), ]
download_only <- "--download-only" %in% commandArgs(trailingOnly = TRUE)
offline <- "--cached" %in% commandArgs(trailingOnly = TRUE)
results <- vector("list", nrow(games))
for (start in seq.int(1L, nrow(games), by = 2L)) {
  indices <- seq.int(start, min(start + 1L, nrow(games)))
  batch <- parallel::mclapply(indices, function(i) {
    tryCatch({
      raw <- basketball_raw(games$game_id[i], fetch = !offline)
      list(game_id = games$game_id[i], ready = TRUE, cache_path = raw$cache_path,
        retrieved_at = raw$retrieved_at, cached = raw$cached)
    }, error = function(e) list(game_id = games$game_id[i], ready = FALSE, reason = conditionMessage(e)))
  }, mc.cores = 2L)
  results[indices] <- batch
  if (start %% 100L == 1L || tail(indices, 1) == nrow(games))
    message("Summary retrieval ", tail(indices, 1), "/", nrow(games),
      "; usable ", sum(vapply(results[seq_len(tail(indices, 1))], function(x) isTRUE(x$ready), logical(1))))
}
if (!download_only) {
  source("R/basketball_data.R")
  basketball_publish(games, results)
}
