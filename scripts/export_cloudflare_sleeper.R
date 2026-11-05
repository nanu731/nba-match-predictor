# Reuse the dated public Sleeper snapshot without another full-catalogue request.
# Read-only access; no account credentials or existing forecasts are exported.
source("R/data.R")
source("R/store.R")
source("R/sleeper.R")
path <- "data/predictor.sqlite"
if (file.exists(path)) {
  connection <- DBI::dbConnect(RSQLite::SQLite(), path, flags = RSQLite::SQLITE_RO)
  row <- DBI::dbGetQuery(connection, "SELECT payload,retrieved_at,attempted_at,last_error FROM feeds WHERE key='sleeper_players'")
  DBI::dbDisconnect(connection)
  if (nrow(row) == 1L && !is.na(row$payload) && !is.na(row$retrieved_at)) {
    players <- jsonlite::fromJSON(row$payload)
    # The app's adapter applies the same supplied-status and conflict policy.
    reports <- players[players$reported_status_available, , drop = FALSE]
    reports$comment_conflict <- sleeper_status_conflict(reports)
    reports$conflict <- reports$comment_conflict
    reports$normalized_status[reports$conflict] <- "unknown"
    dir.create("cloudflare/.wrangler", recursive = TRUE, showWarnings = FALSE)
    jsonlite::write_json(list(data = reports, retrieved_at = row$retrieved_at, attempted_at = row$attempted_at, error = row$last_error),
      "cloudflare/.wrangler/sleeper-bootstrap.json", auto_unbox = TRUE, digits = NA, na = "null", null = "null")
    cat("Exported sourced Sleeper reports without a network request.\n")
  }
}
