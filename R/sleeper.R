# Sleeper's full player catalogue is documented for at most daily retrieval.
sleeper_team_ids <- c(ATL = "1", BOS = "2", NOP = "3", CHI = "4", CLE = "5",
  DAL = "6", DEN = "7", DET = "8", GSW = "9", HOU = "10", IND = "11",
  LAC = "12", LAL = "13", MIA = "14", MIL = "15", MIN = "16", BKN = "17",
  NYK = "18", ORL = "19", PHI = "20", PHX = "21", POR = "22", SAC = "23",
  SAS = "24", OKC = "25", UTA = "26", WAS = "27", TOR = "28", MEM = "29", CHA = "30")

sleeper_status_conflict <- function(rows) {
  tolower(rows$reported_status) %in% c("out", "ir") &
    grepl("\\b(available|will play|probable|questionable)\\b", rows$detail, ignore.case = TRUE) &
    !grepl("unavailable|not available|will not play|won't play", rows$detail, ignore.case = TRUE)
}

normalize_sleeper_players <- function(payload) {
  if (!is.list(payload) || !length(payload) || is.null(names(payload)) ||
      anyDuplicated(names(payload)) ||
      !all(grepl("^[0-9]+$", names(payload)) | names(payload) %in% names(sleeper_team_ids)))
    stop("Sleeper player catalogue is malformed")
  teams <- payload[names(payload) %in% names(sleeper_team_ids)]
  if (length(teams) && any(!vapply(teams, function(x) is.list(x) &&
    identical(x$position, "DEF") && identical(x$sport, "nba"), logical(1))))
    stop("Invalid Sleeper fantasy team entries")
  payload <- payload[grepl("^[0-9]+$", names(payload))]
  if (!length(payload)) stop("Sleeper returned no individual players")
  text <- function(x) if (is.character(x) && length(x) == 1L && !is.na(x) &&
    nzchar(trimws(x)) && !grepl("[[:cntrl:]]", x)) trimws(x) else NA_character_
  rows <- lapply(names(payload), function(id) {
    player <- payload[[id]]
    if (!is.list(player) || !identical(text(player$player_id), id) ||
        !identical(text(player$sport), "nba")) stop("Invalid Sleeper player identity")
    name <- text(player$full_name)
    if (is.na(name)) name <- text(paste(text(player$first_name), text(player$last_name)))
    if (is.na(name) || grepl("^NA | NA$", name)) name <- paste("Unnamed player", id)
    team <- text(player$team)
    team_id <- unname(sleeper_team_ids[team])
    status <- text(player$injury_status)
    normalized <- if (is.na(status)) "unknown" else switch(tolower(status),
      out = "out", ir = "out", doubtful = "uncertain", questionable = "uncertain",
      dtd = "uncertain", probable = "uncertain", available = "available", "unknown")
    note <- c(text(player$injury_body_part), text(player$injury_notes))
    note <- unique(note[!is.na(note)])
    news_time <- player$news_updated
    news_at <- if (is.numeric(news_time) && length(news_time) == 1L &&
      is.finite(news_time) && news_time > 0) format(as.POSIXct(news_time / 1000,
        origin = "1970-01-01", tz = "UTC"), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC") else NA_character_
    data.frame(provider = "Sleeper", provider_player_id = id,
      team_id = team_id, team = if (is.na(team)) "Unknown team" else team,
      athlete_id = paste0("sleeper:", id), espn_id = text(player$espn_id), athlete = name,
      position = text(player$position), reported_status = status,
      status = if (is.na(status)) "Unknown (no injury status supplied)" else status,
      normalized_status = normalized, reported_at = NA_character_, news_updated_at = news_at,
      detail = if (length(note)) paste(note, collapse = " · ") else "No injury detail supplied.",
      reported_status_available = !is.na(status), identity_conflict = FALSE,
      comment_conflict = FALSE, conflict = FALSE, player_news_url = NA_character_)
  })
  result <- do.call(rbind, rows)
  result$comment_conflict <- sleeper_status_conflict(result)
  result$conflict <- result$comment_conflict
  result$normalized_status[result$conflict] <- "unknown"
  result$status[result$conflict] <- "Unknown (source status and note differ)"
  result
}

fetch_sleeper_players <- function() {
  response <- httr2::request("https://api.sleeper.app/v1/players/nba") |>
    httr2::req_timeout(30) |> httr2::req_perform()
  normalize_sleeper_players(httr2::resp_body_json(response, simplifyVector = FALSE))
}

load_sleeper_players <- function(force = FALSE, path = "data/predictor.sqlite",
                                fetch = fetch_sleeper_players, now = Sys.time()) {
  connection <- store_connect(path)
  on.exit(DBI::dbDisconnect(connection))
  # Atomically reserve before network access, including across app processes.
  reserved <- DBI::dbExecute(connection,
    "INSERT INTO feeds(key,attempted_at,last_error) VALUES('sleeper_players',?,'Retrieval in progress')
     ON CONFLICT(key) DO UPDATE SET attempted_at=excluded.attempted_at,last_error=excluded.last_error
     WHERE feeds.attempted_at <= ?",
    params = list(format(now, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
      format(now - 86400, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")))
  if (reserved == 0L) {
    previous <- DBI::dbGetQuery(connection, "SELECT * FROM feeds WHERE key = 'sleeper_players'")
    data <- if (!is.na(previous$payload)) jsonlite::fromJSON(previous$payload) else NULL
    result <- list(data = data, retrieved_at = previous$retrieved_at,
      stale = !is.na(previous$last_error),
      error = if (!is.na(previous$last_error)) previous$last_error else NULL)
  } else {
    result <- cached_feed("sleeper_players", fetch, force = TRUE, ttl = 86400, path = path,
      validate = function(value, previous) {
        required <- c("provider_player_id", "team_id", "athlete", "reported_status", "reported_at")
        if (!nrow(value) || !all(required %in% names(value)) ||
            anyNA(value$provider_player_id) || anyDuplicated(value$provider_player_id))
          stop("Invalid Sleeper snapshot; previous data retained")
      })
    if (is.null(result$error)) DBI::dbExecute(connection,
      "INSERT OR IGNORE INTO feeds(key,payload,retrieved_at,attempted_at,last_error)
       SELECT 'sleeper_snapshot:' || retrieved_at,payload,retrieved_at,attempted_at,last_error
       FROM feeds WHERE key = 'sleeper_players'")
  }
  if (is.data.frame(result$data)) {
    flags <- c("reported_status_available", "identity_conflict", "comment_conflict", "conflict")
    for (name in setdiff(names(result$data), flags)) result$data[[name]] <- as.character(result$data[[name]])
    for (name in intersect(names(result$data), flags)) result$data[[name]] <- as.logical(result$data[[name]])
    # Apply the conflict rule to older successful snapshots as well.
    result$data$comment_conflict <- sleeper_status_conflict(result$data)
    result$data$conflict <- result$data$comment_conflict
    result$data$normalized_status[result$data$conflict] <- "unknown"
  }
  result$provider <- "Sleeper"
  result
}

load_availability <- function(force = FALSE) {
  result <- load_sleeper_players(force)
  if (is.data.frame(result$data))
    result$data <- result$data[result$data$reported_status_available, , drop = FALSE]
  result
}
