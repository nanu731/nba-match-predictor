source("R/store.R")
path <- tempfile(fileext = ".sqlite")
sample <- data.frame(game_id = "real-test-boundary", home_id = "1", away_id = "2")
first <- cached_feed("sample", function() sample, path = path)
stopifnot(identical(first$data, sample), !first$stale, is.null(first$error))
failed <- cached_feed("sample", function() stop("offline fixture"), force = TRUE, path = path)
stopifnot(identical(failed$data, sample), failed$stale, failed$error == "offline fixture",
  identical(first$retrieved_at, failed$retrieved_at))
missing <- cached_feed("missing", function() stop("offline fixture"), path = path)
stopifnot(is.null(missing$data), missing$stale)
future <- sample
future$tipoff_utc <- format(Sys.time() + 3600, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
future$status <- "STATUS_SCHEDULED"
future$completed <- FALSE
stopifnot(save_prediction(future, .6, "test-model", path = path),
  !save_prediction(future, 2, "test-model", path = path))
past <- future
past$tipoff_utc <- "2020-01-01T00:00:00Z"
stopifnot(!save_prediction(past, .6, "test-model", path = path), nrow(prediction_log(path)) == 1L)
unlink(path)
cat("PASS: failed refresh preserves snapshots; ledger rejects past and invalid forecasts\n")
