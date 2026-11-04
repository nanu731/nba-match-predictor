library(shiny)
library(bslib)
source("R/data.R", local = TRUE)
source("R/model.R", local = TRUE)
source("R/store.R", local = TRUE)
source("R/artifacts.R", local = TRUE)
source("R/diagnostics.R", local = TRUE)

today_ny <- function() as.Date(format(Sys.time(), tz = "America/New_York", format = "%Y-%m-%d"))
read_local <- function(path, reader) tryCatch(if (file.exists(path)) reader(path) else NULL, error = function(e) NULL)
time_label <- function(x) {
  if (is.null(x) || !length(x) || is.na(x[1]) || !nzchar(as.character(x[1]))) return("Unknown time")
  time <- as.POSIXct(x[1], format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
  if (is.na(time)) time <- as.POSIXct(x[1], format = "%Y-%m-%dT%H:%MZ", tz = "UTC")
  if (is.na(time) && grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", x[1])) {
    date <- tryCatch(as.Date(x[1]), error = function(error) as.Date(NA))
    if (!is.na(date)) return(paste(format(date, "%b %d, %Y"), "· date only"))
  }
  if (is.na(time)) return("Unknown time")
  format(time, "%b %d, %Y · %I:%M %p %Z", tz = "America/New_York")
}
# One eligibility rule keeps displayed and saved scheduled estimates consistent.
game_block_reason <- function(game, now = Sys.time()) {
  if (isTRUE(game$cup_final)) return("Cup finals are outside this regular-season model.")
  if (length(game$neutral_site) != 1L || is.na(game$neutral_site))
    return("Venue is unconfirmed; an estimate is withheld for this game.")
  if (!isTRUE(game$season_type == 2L)) return("This game is outside the regular-season model.")
  start <- as.POSIXct(game$tipoff_utc, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
  if (!identical(as.character(game$status), "STATUS_SCHEDULED") || isTRUE(game$completed) ||
      is.na(start) || start <= now) return("This game has started, finished, or has an unconfirmed pregame status.")
  NULL
}
forecast_coverage <- function(history, home, away, target_date) {
  target_date <- as.Date(target_date)
  dates <- as.Date(history$game_date)
  prior <- history[history$completed & dates < target_date, , drop = FALSE]
  dates <- as.Date(prior$game_date)
  season_start <- as.integer(format(target_date, "%Y")) - as.integer(as.integer(format(target_date, "%m")) < 7)
  seasons <- as.integer(format(dates, "%Y")) - as.integer(as.integer(format(dates, "%m")) < 7)
  current <- prior[seasons == season_start, , drop = FALSE]
  count <- function(id) sum(as.character(current$home_id) == as.character(id) | as.character(current$away_id) == as.character(id))
  list(inputs_through = if (nrow(prior)) as.character(max(dates)) else NA_character_,
    season_start = season_start, home_games = count(home), away_games = count(away))
}
recent_history_error <- function(history) {
  if (!isTRUE(attr(history, "coverage_verified")) || !is.null(attr(history, "recent_feed_error")))
    return("Recent results are unavailable. Upcoming estimates are withheld because completed games may be missing. Refresh feeds to try again.")
  NULL
}
safe_link <- function(x) is.character(x) && length(x) == 1L && !is.na(x) &&
  grepl("^https://[A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?(/|$)", x) && !grepl("[[:cntrl:]]", x)
feed_status <- function(feed, label) {
  if (is.null(feed)) return(tags$p(class = "feed-status", paste(label, "has not loaded.")))
  tags$div(class = paste("feed-status", if (isTRUE(feed$stale)) "is-stale"),
    tags$p(paste(label, "· retrieved", time_label(feed$retrieved_at),
      if (isTRUE(feed$stale)) "· Cached / stale" else "")),
    if (!is.null(feed$error)) tags$p(role = "status", paste("Refresh failed:", feed$error, "Try Refresh feeds.")))
}
empty_message <- function(title, text) tags$div(class = "empty-state", tags$h3(title), tags$p(text))

ui <- page_fluid(
  title = "NBA Match Predictor",
  theme = bs_theme(version = 5, bg = "#F7F5F0", fg = "#15283F", primary = "#15283F",
    base_font = font_collection("system-ui", "-apple-system", "BlinkMacSystemFont", "Segoe UI", "sans-serif")),
  tags$head(tags$link(rel = "stylesheet", type = "text/css", href = "styles.css")),
  tags$a(class = "skip-link", href = "#main-content", "Skip to content"),
  tags$header(class = "app-header", tags$div(tags$h1("NBA Match Predictor"),
    tags$p("Pregame estimates & player context")),
    actionButton("refresh", "Refresh feeds", class = "refresh-button")),
  tags$main(id = "main-content",
    navset_tab(id = "view",
      nav_panel("Today", value = "today",
        tags$div(class = "section-heading", tags$h2("Today’s games"), uiOutput("date_label")),
        uiOutput("integrity_status"), uiOutput("today_freshness"),
        tags$p(class = "model-scope-note", "Estimates exclude injuries and lineups. Player reports are in Context."),
        tags$details(class = "freshness-details", tags$summary("Data freshness & sources"),
          uiOutput("schedule_status"), uiOutput("history_status")), uiOutput("save_status"),
        uiOutput("schedule")),
      nav_panel("Context", value = "context",
        tags$h2("Player reports & league news"),
        tags$p("Reported availability is context only. Missing reports mean unknown, never confirmed healthy. Injuries and news do not change this model’s probabilities."),
        tags$div(class = "context-layout",
          tags$section(tags$h3("Player availability"),
            selectInput("availability_team", "Filter player reports", choices = c("Today’s teams" = "__today__", "Selected game" = "__matchup__", "All teams" = "__all__")),
            checkboxInput("availability_all", "Show all matching player reports", FALSE),
            uiOutput("availability_status"), uiOutput("availability")),
          tags$section(tags$h3("Around the league"),
            tags$p("ESPN headlines · opens the original article"),
            uiOutput("news_status"), checkboxInput("news_all", "Show all headlines", FALSE), uiOutput("news")))),
      nav_panel("Custom matchup", value = "custom",
        tags$h2("Build a matchup"),
        tags$p("A hypothetical comparison for today or the next seven days. It holds today’s information fixed, assumes no intervening games, and cannot know future results or injuries. Home and away roles matter. These comparisons are not saved as forecasts."),
        tags$div(class = "matchup-controls", selectInput("home", "Home team", choices = character()),
          selectInput("away", "Away team", choices = character()),
          dateInput("matchup_date", "Hypothetical game date", value = today_ny(), min = today_ny(), max = today_ny() + 7),
          actionButton("compare", "Compare matchup", class = "compare-button")),
        uiOutput("custom_result")),
      nav_panel("Methodology", value = "method",
        tags$h2("How to read the estimate"),
        tags$p("A 60% win probability means an estimate of about 60 wins in 100 comparable games. It does not guarantee the outcome of one game."),
        tags$h3("What the model can see"),
        tags$p("Completed regular-season results from strictly earlier game dates in America/New_York; same-day games are excluded. Historical finish timestamps are unavailable, so this replay cannot establish literal midnight as-of availability. Candidate inputs include prior ratings, recent scoring margins, rest and back-to-back differences. The constant home-win baseline uses historical home-win frequency only."),
        tags$p("Injuries, confirmed lineups, player minutes, trades and news are not model inputs. Displayed factors describe context, not causal explanations."),
        tags$h3("A small historical pilot"),
        tags$p("Retrospective result-based replays are not archived live forecasts. Training, development validation and a final holdout are separated chronologically. Selection uses validation only; the holdout does not choose the model. A small historical experiment does not establish future predictive superiority."),
        uiOutput("method_integrity_status"), uiOutput("model_status"), uiOutput("benchmark"),
        uiOutput("calibration_heading"), plotOutput("calibration_plot", height = "320px"), uiOutput("calibration_table"), uiOutput("elo_reference"),
        tags$details(tags$summary("Metrics and selection"),
          tags$p("Log loss penalizes confident incorrect predictions; lower is better. Brier score is mean squared probability error; lower is better. Accuracy counts correct favored-team picks and does not assess probability quality. Calibration compares predicted probabilities with observed win rates."),
          tags$p("Candidate models: constant home-win baseline, Bradley–Terry, logistic regression, random forest, shallow boosted trees, tiny neural network and a fixed blend. Prefer simpler models when validation evidence cannot distinguish them.")),
        tags$h3("Sources and freshness"),
        tags$p("Schedules, availability and news come from ESPN’s public, undocumented feeds. They can change or fail. Publication times describe reports; retrieval times describe this app’s last successful fetch. Availability conflicts stay visible rather than being resolved by a guess."),
        tags$h3("Saved pregame estimates"),
        tags$p("Only eligible future scheduled games are saved locally. Custom comparisons are excluded. A saved estimate is a dated record, not evidence that the model will perform well."),
        uiOutput("prospective"), uiOutput("ledger")))
  ),
  tags$footer(tags$p("Local basketball analysis · Times use America/New_York."),
    tags$details(tags$summary("Refresh & offline use"), tags$p("Feeds refresh every 15 minutes while this app and computer are running. Internet is needed for new data; cached data may be older.")))
)

server <- function(input, output, session) {
  history <- reactiveVal(NULL)
  save_failed <- reactiveVal(FALSE)
  data_revision <- reactiveVal(0L)
  inference_cache <- new.env(parent = emptyenv())
  inference_cache$revision <- -1L
  inference_cache$values <- new.env(parent = emptyenv())
  selected_context_game <- reactiveVal(NULL)
  model <- reactiveVal(NULL)
  integrity_error <- reactiveVal("Frozen experiment integrity has not been checked yet. Forecasts are withheld.")
  schedule_feed <- reactiveVal(NULL); news_feed <- reactiveVal(NULL); availability_feed <- reactiveVal(NULL)
  clock <- reactiveTimer(60000, session)
  current_day <- reactive({ clock(); today_ny() })
  loaded_day <- reactiveVal(as.Date(NA))
  fetch_feed <- function(fun, ...) tryCatch(fun(...), error = function(e)
    list(data = NULL, retrieved_at = NULL, stale = TRUE, error = conditionMessage(e)))
  refresh <- function(force = FALSE) {
    data_revision(data_revision() + 1L)
    inference_cache$revision <- data_revision()
    inference_cache$values <- new.env(parent = emptyenv())
    model(NULL)
    integrity_error(tryCatch({ verify_artifacts(); NULL }, error = function(e) conditionMessage(e)))
    if (is.null(integrity_error())) {
      loaded <- tryCatch(readRDS("data/model.rds"), error = function(e) e)
      if (inherits(loaded, "error")) integrity_error(paste("Saved model could not be read:", conditionMessage(loaded))) else model(loaded)
    }
    withProgress(message = "Refreshing local basketball data", value = 0, {
    history(tryCatch(live_history(force = force), error = function(e) NULL))
    incProgress(.25)
    schedule_feed(fetch_feed(load_schedule, current_day(), force = force))
    news_feed(fetch_feed(load_news, force = force))
    availability_feed(fetch_feed(load_availability, force = force))
    loaded_day(current_day())
    incProgress(.75)
    })
  }
  observe({ invalidateLater(15 * 60 * 1000, session); isolate(refresh()) })
  observeEvent(input$refresh, refresh(TRUE))
  observeEvent(input$context_game, {
    games <- schedule_feed()$data
    if (is.null(games)) return()
    game <- games[games$game_id == input$context_game, , drop = FALSE]
    if (nrow(game) != 1L) return()
    selected_context_game(game)
    updateSelectInput(session, "availability_team", selected = "__matchup__")
    updateCheckboxInput(session, "availability_all", value = FALSE)
    updateTabsetPanel(session, "view", selected = "context")
  })
  observeEvent(current_day(), {
    if (!is.null(schedule_feed()) && !identical(current_day(), loaded_day())) {
      refresh()
      chosen <- as.Date(input$matchup_date)
      if (!length(chosen) || is.na(chosen) || chosen < current_day() || chosen > current_day() + 7) chosen <- current_day()
      updateDateInput(session, "matchup_date", value = chosen, min = current_day(), max = current_day() + 7)
    }
  }, ignoreInit = TRUE)
  teams <- reactive({
    h <- history()
    if (is.null(h)) return(character())
    ids <- c(as.character(h$home_id), as.character(h$away_id))
    names <- c(h$home_team, h$away_team)
    keep <- !duplicated(ids) & !is.na(ids) & !is.na(names)
    choices <- stats::setNames(ids[keep], names[keep])
    choices[order(names(choices))]
  })
  observeEvent(teams(), {
    choices <- teams()
    home <- isolate(input$home)
    away <- isolate(input$away)
    if (is.null(home) || !home %in% choices) home <- head(unname(choices), 1)
    if (is.null(away) || !away %in% choices) away <- head(unname(choices[seq_along(choices) != 1]), 1)
    updateSelectInput(session, "home", choices = choices, selected = home)
    updateSelectInput(session, "away", choices = choices, selected = away)
  })
  observeEvent(availability_feed(), {
    rows <- availability_feed()$data
    choices <- c("Today’s teams" = "__today__", "Selected game" = "__matchup__", "All teams" = "__all__")
    if (is.data.frame(rows) && nrow(rows)) {
      keep <- !duplicated(rows$team_id) & !is.na(rows$team_id) & !is.na(rows$team)
      team_choices <- stats::setNames(as.character(rows$team_id[keep]), rows$team[keep])
      choices <- c(choices, team_choices[order(names(team_choices))])
    }
    selected <- isolate(input$availability_team)
    if (is.null(selected) || !selected %in% choices) selected <- "__today__"
    updateSelectInput(session, "availability_team", choices = choices, selected = selected)
  })
  infer <- function(home, away, date, game = NULL) {
    if (!is.null(integrity_error())) return(list(available = FALSE, reason = paste("Forecast withheld:", integrity_error())))
    if (is.null(model()) || is.null(history())) return(list(available = FALSE, reason = "Model or historical data unavailable. No probability can be shown."))
    freshness_error <- recent_history_error(history())
    if (!is.null(freshness_error)) return(list(available = FALSE, reason = freshness_error))
    if (!is.null(game)) {
      reason <- game_block_reason(game)
      if (!is.null(reason)) return(list(available = FALSE, reason = reason))
    }
    # Eligibility is time-dependent and must be checked even on a cache hit.
    if (!identical(inference_cache$revision, data_revision())) {
      inference_cache$revision <- data_revision()
      inference_cache$values <- new.env(parent = emptyenv())
    }
    parts <- c(if (is.null(game)) "hypothetical" else "scheduled",
      as.character(home), as.character(away), as.character(date),
      if (!is.null(game)) unlist(lapply(c("game_id", "neutral_site", "tipoff_utc", "completed", "status", "season_type", "cup_final"),
        function(field) as.character(game[[field]])), use.names = FALSE))
    key <- paste0(nchar(parts), ":", parts, collapse = "|")
    if (exists(key, envir = inference_cache$values, inherits = FALSE))
      return(get(key, envir = inference_cache$values, inherits = FALSE))
    tryCatch({
      context <- history()
      if (!is.null(game)) {
        # Append only this game, so unrelated unknown venue flags cannot invalidate it.
        context <- model_games(context)
        scheduled <- model_games(game)
        context <- context[context$game_id != scheduled$game_id, , drop = FALSE]
        context <- dplyr::bind_rows(context, scheduled)
      }
      result <- predict_matchup(model(), context, home, away, date)
      result$coverage <- forecast_coverage(context, home, away, date)
      if (isTRUE(result$available)) assign(key, result, envir = inference_cache$values)
      result
    }, error = function(e)
      list(available = FALSE, reason = paste("Estimate unavailable:", conditionMessage(e))))
  }
  estimate_ui <- function(result, home, away, compact = FALSE) {
    if (!isTRUE(result$available) || length(result$probability) != 1 || !is.finite(result$probability))
      return(empty_message("Estimate unavailable", result$reason))
    p <- min(1, max(0, result$probability))
    tagList(tags$div(class = "probability-labels", tags$span(paste(home, sprintf("%.1f%%", 100 * p))),
      tags$span(paste(away, sprintf("%.1f%%", 100 * (1 - p))))),
      tags$div(class = "probability-track", `aria-hidden` = "true",
        tags$div(class = "probability-home", style = paste0("width:", 100 * p, "%"))),
      if (!is.null(result$coverage)) tags$p(class = "input-coverage",
        paste("Inputs through", result$coverage$inputs_through, "· Earlier games this season:"),
        tags$br(), paste(home, result$coverage$home_games, "·", away, result$coverage$away_games)),
      if (!compact) tags$p(class = "estimate-note", result$reason),
      tags$details(tags$summary("Estimate details & matchup context"),
        if (compact) tags$p(class = "estimate-note", result$reason),
        if (is.data.frame(result$factors) && nrow(result$factors))
        tags$dl(lapply(seq_len(nrow(result$factors)), function(i) tagList(
          tags$dt(paste(result$factors$factor[i], sprintf("%.2f", result$factors$value[i]))),
          tags$dd(result$factors$description[i]))))))
  }
  integrity_notice <- reactive({
    if (is.null(integrity_error())) return(NULL)
    tags$div(class = "empty-state", role = "alert", tags$h3("Forecasts withheld"),
      tags$p(integrity_error()), tags$p("Restore the recorded experiment files, then refresh feeds. Cached schedule and news browsing remains available."))
  })
  output$integrity_status <- renderUI(integrity_notice())
  output$method_integrity_status <- renderUI(integrity_notice())
  output$date_label <- renderUI(tags$p(format(current_day(), "%A, %B %d, %Y")))
  output$today_freshness <- renderUI({
    feed <- schedule_feed(); h <- history()
    state <- if (is.null(feed$data)) "Schedule unavailable" else if (isTRUE(feed$stale) || !is.null(feed$error)) "Schedule cached / stale" else "Schedule refreshed"
    prior <- if (!is.null(h)) as.Date(h$game_date[h$completed & as.Date(h$game_date) < current_day()]) else as.Date(character())
    through <- if (length(prior)) format(max(prior), "%b %d, %Y") else "unknown"
    issue <- if (is.null(h) || !is.null(recent_history_error(h))) " · Recent results unavailable; forecasts withheld" else ""
    tags$p(class = "today-freshness", role = "status", paste0(state, " · Inputs through ", through, issue))
  })
  output$schedule_status <- renderUI(feed_status(schedule_feed(), "ESPN schedule"))
  output$news_status <- renderUI(feed_status(news_feed(), "ESPN news"))
  output$availability_status <- renderUI(feed_status(availability_feed(), "ESPN availability"))
  output$history_status <- renderUI({
    h <- history()
    if (is.null(h)) return(tags$p(role = "status", "Historical results unavailable; estimates cannot be calculated."))
    times <- attr(h, "result_snapshot_times")
    tagList(feed_status(list(retrieved_at = attr(h, "coverage_checked_at"),
      stale = !is.null(attr(h, "recent_feed_error")), error = attr(h, "recent_feed_error")), "Standings coverage checked"),
      if (length(times)) tags$ul(lapply(seq_along(times), function(i)
        tags$li(paste("Results month", names(times)[i], "· retrieved", time_label(times[i]))))))
  })
  output$save_status <- renderUI(if (save_failed()) tags$p(role = "status", "A local forecast record could not be saved. Displayed estimates remain available."))
  observeEvent(list(schedule_feed(), history(), model()), {
    feed <- schedule_feed(); games <- feed$data
    if (is.null(games) || !nrow(games)) return()
    failed <- FALSE
    issued <- stats::setNames(rep(FALSE, nrow(games)), as.character(games$game_id))
    reasons <- stats::setNames(rep("forecast_unavailable", nrow(games)), as.character(games$game_id))
    model_id <- if (is.null(model())) "unavailable" else paste(model()$selected_model,
      unname(tools::md5sum("data/model.rds")), sep = ":")
    for (i in seq_len(nrow(games))) {
      game <- games[i, , drop = FALSE]
      block <- game_block_reason(game)
      if (!is.null(block)) { reasons[game$game_id] <- block; next }
      if (isTRUE(feed$stale) || !is.null(feed$error)) {
        reasons[game$game_id] <- "schedule_stale_or_unavailable"
        next
      }
      result <- infer(game$home_id, game$away_id, game$game_date, game = game)
      if (!isTRUE(result$available)) { reasons[game$game_id] <- result$reason; next }
      ok <- tryCatch(save_prediction(game, result$probability, model_id,
        inputs = list(factors = result$factors, neutral_site = game$neutral_site, model_cutoff = model()$cutoff_date,
          coverage_verified = isTRUE(attr(history(), "coverage_verified")),
          coverage_checked_at = attr(history(), "coverage_checked_at"),
          results_snapshot_times = attr(history(), "result_snapshot_times"),
          history_cutoff = result$coverage$inputs_through, season_game_counts = result$coverage,
          recent_retrieved_at = attr(history(), "recent_retrieved_at"),
          recent_feed_error = attr(history(), "recent_feed_error"))), error = function(e) FALSE)
      if (!isTRUE(ok)) failed <- TRUE
      issued[game$game_id] <- isTRUE(ok)
      reasons[game$game_id] <- if (isTRUE(ok)) "issued" else "ledger_write_failed"
    }
    tryCatch(record_schedule_coverage(games, model_id, issued, reasons), error = function(error) { failed <<- TRUE })
    save_failed(failed)
  })
  output$schedule <- renderUI({
    clock(); feed <- schedule_feed(); games <- feed$data
    if (is.null(games)) return(empty_message("Schedule unavailable", "Refresh feeds to try again. No games or estimates have been invented."))
    if (!nrow(games)) return(empty_message("No games listed", "The source returned no games for today."))
    tags$div(class = "game-list", lapply(seq_len(nrow(games)), function(i) {
      game <- games[i, , drop = FALSE]
      block_reason <- game_block_reason(game)
      eligible <- is.null(block_reason)
      result <- if (eligible) infer(game$home_id, game$away_id, game$game_date, game = game) else NULL
      tags$article(class = "game-row", tags$div(class = "game-heading",
        tags$h3(paste(game$away_team, if (isTRUE(game$neutral_site)) "vs" else "at", game$home_team)),
        if (isTRUE(game$neutral_site)) tags$p("Neutral venue · home-court advantage suppressed"),
        tags$p(paste(time_label(game$tipoff_utc), "·", sub("^STATUS_", "", game$status)))),
        if (eligible) estimate_ui(result, game$home_team, game$away_team, compact = TRUE) else
          tags$p(paste("No pregame estimate:", block_reason)),
        tags$button(type = "button", class = "btn game-context-button", `data-game-id` = game$game_id,
          `aria-label` = paste("Player reports for", game$away_team, "and", game$home_team),
          onclick = "Shiny.setInputValue('context_game', this.dataset.gameId, {priority: 'event'})", "Player reports"))
    }))
  })
  output$availability <- renderUI({
    rows <- availability_feed()$data
    if (is.null(rows) || !nrow(rows)) return(empty_message("Availability unknown", "No player reports are available. This does not mean every player is healthy or expected to play."))
    selected <- input$availability_team
    if (is.null(selected) || selected == "__today__") {
      games <- schedule_feed()$data
      if (is.null(games)) return(empty_message("Today’s teams unavailable", "Refresh the schedule or choose All teams to browse source reports."))
      rows <- rows[as.character(rows$team_id) %in% c(as.character(games$home_id), as.character(games$away_id)), , drop = FALSE]
    } else if (selected == "__matchup__") {
      game <- selected_context_game()
      if (is.null(game)) return(empty_message("Choose a game", "Use Player reports beside a game on Today to view both teams."))
      rows <- rows[as.character(rows$team_id) %in% c(as.character(game$home_id), as.character(game$away_id)), , drop = FALSE]
    } else if (selected != "__all__") rows <- rows[!is.na(rows$team_id) & as.character(rows$team_id) == selected, , drop = FALSE]
    if (!nrow(rows)) return(empty_message("No matching player reports", "Availability is unknown for players without a report. Try another team filter."))
    total <- nrow(rows)
    if (!isTRUE(input$availability_all)) rows <- head(rows, 8)
    tagList(tags$p(class = "feed-status", paste("Showing", nrow(rows), "of", total, "matching reports.",
      if (identical(selected, "__matchup__") && !is.null(selected_context_game())) paste(selected_context_game()$away_team, "and", selected_context_game()$home_team) else "")),
    tags$div(class = "table-scroll", tabindex = "0", role = "region", `aria-label` = "Player availability table, scroll horizontally if needed", tags$table(class = "table", tags$caption("Source-reported availability; differing reports are retained."),
      tags$thead(tags$tr(lapply(c("Team", "Player", "Reported status", "Report time", "Report detail"), tags$th, scope = "col"))),
      tags$tbody(lapply(seq_len(nrow(rows)), function(i) tags$tr(tags$td(rows$team[i]), tags$td(rows$athlete[i]),
        tags$td(if (is.na(rows$status[i]) || !nzchar(rows$status[i])) "Unknown" else rows$status[i]),
        tags$td(time_label(rows$reported_at[i])),
        tags$td(paste(if (isTRUE(rows$conflict[i])) "Possible status/comment conflict:" else "", rows$detail[i]))))))))
  })
  output$news <- renderUI({
    rows <- news_feed()$data
    if (is.null(rows) || !nrow(rows)) return(empty_message("No news available", "Refresh feeds to request the latest source headlines."))
    if (!isTRUE(input$news_all)) rows <- head(rows, 6)
    tags$ul(class = "news-list", lapply(seq_len(nrow(rows)), function(i) tags$li(
      if (safe_link(rows$url[i])) tags$a(href = rows$url[i], rows$headline[i], target = "_blank", rel = "noopener noreferrer") else tags$span(rows$headline[i]),
      tags$p(class = "feed-status", paste("ESPN · published", time_label(rows$published[i]))))))
  })
  comparison <- eventReactive(input$compare, {
    date <- as.Date(input$matchup_date)
    if (!length(date) || is.na(date) || date < today_ny() || date > today_ny() + 7) return(list(available = FALSE, reason = "Choose today or a date within the next seven days."))
    list(result = infer(input$home, input$away, date), home = input$home, away = input$away, date = date,
      revision = data_revision(), calculated_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
  })
  output$custom_result <- renderUI({
    clock()
    if (!is.null(integrity_error())) return(empty_message("Comparison withheld", integrity_error()))
    if (is.null(model()) || is.null(history())) return(empty_message("Comparison unavailable", "A verified model and recent historical results are required."))
    freshness_error <- recent_history_error(history())
    if (!is.null(freshness_error)) return(empty_message("Comparison withheld", freshness_error))
    if (!length(teams())) return(empty_message("Teams unavailable", "Historical data is needed to populate team choices."))
    if (identical(input$home, input$away)) return(tags$p(role = "alert", "Choose two different teams."))
    if (!input$compare) return(empty_message("Choose a matchup", "Select two teams and a date, then compare."))
    # Hide the previous answer as soon as any input changes.
    comparison_value <- comparison()
    if (!is.null(comparison_value$reason)) return(empty_message("Estimate unavailable", comparison_value$reason))
    if (!identical(comparison_value$revision, data_revision()))
      return(empty_message("Data refreshed", "Select Compare matchup again to calculate with the refreshed model and results."))
    if (comparison_value$date < current_day())
      return(empty_message("Comparison expired", "Choose today or a date within the next seven days and compare again."))
    if (!identical(comparison_value$home, input$home) || !identical(comparison_value$away, input$away) ||
        !identical(comparison_value$date, as.Date(input$matchup_date)))
      return(empty_message("Matchup changed", "Select Compare matchup to calculate this comparison."))
    tagList(tags$p(class = "feed-status", paste("Hypothetical comparison calculated", time_label(comparison_value$calculated_at))),
      estimate_ui(comparison_value$result, names(teams())[match(input$home, teams())], names(teams())[match(input$away, teams())]))
  })
  output$model_status <- renderUI({
    m <- model()
    if (is.null(m)) return(empty_message("Trained model unavailable", "Candidate results will appear after the historical experiment finishes."))
    tagList(tags$p(paste("Selected model:", m$selected_model, "· fitted through", m$cutoff_date)), tags$p(m$selection_rule))
  })
  benchmark <- reactive({
    clock()
    if (!is.null(integrity_error())) return(NULL)
    read_local("data/benchmark.json", function(path) jsonlite::read_json(path, simplifyVector = TRUE))
  })
  report_table <- function(caption, headings, rows) {
    tags$div(class = "table-scroll", tabindex = "0", role = "region", `aria-label` = caption,
      tags$table(class = "table", tags$caption(caption),
        tags$thead(tags$tr(lapply(headings, tags$th, scope = "col"))), tags$tbody(rows)))
  }
  model_label <- function(report, name) {
    value <- report$model_labels[[name]]
    if (is.null(value)) gsub("_", " ", name) else value
  }
  output$benchmark <- renderUI({
    b <- benchmark()
    if (is.null(b) || !is.data.frame(b$metrics))
      return(empty_message("Benchmark report unavailable", "Verified candidate metrics require data/benchmark.json. No results have been invented."))
    metrics_table <- function(split, title) {
      values <- b$metrics[b$metrics$split == split, , drop = FALSE]
      rows <- lapply(seq_len(nrow(values)), function(i) {
        r <- values[i, ]
        tags$tr(tags$th(scope = "row", model_label(b, r$model)), tags$td(r$n),
          tags$td(sprintf("%.4f", r$log_loss)),
          tags$td(sprintf("%.4f–%.4f", r$log_loss_lower, r$log_loss_upper)),
          tags$td(sprintf("%.4f", r$brier)), tags$td(sprintf("%.1f%%", 100 * r$accuracy)),
          tags$td(sprintf("%.4f [%.4f, %.4f]", r$log_loss_difference_from_baseline, r$difference_lower, r$difference_upper)))
      })
      tagList(tags$h3(title), report_table(paste(title, "· all candidates scored on the same games"),
        c("Candidate", "Games", "Log loss", "95% interval", "Brier", "Accuracy", "Loss difference vs home baseline [95% interval]"), rows))
    }
    windows <- b$split_metadata$validation_windows
    tagList(tags$p(paste("Report generated:", time_label(b$generated_at))),
      tags$p(paste("Sample:", b$sample$games, "games from", b$sample$start, "through", b$sample$end,
        "·", b$sample$neutral_site_games, "neutral-site games ·", b$sample$excluded_incomplete_games, "incomplete games excluded.")),
      tags$p(paste("Frozen choice:", b$selected_model_label, "· selection recorded", time_label(b$selection_frozen_at))),
      tags$p(b$selection_rule),
      tags$p(paste("Validation season starts in", b$split_metadata$validation_season, "· holdout season starts in", b$split_metadata$holdout_season, "and ends", b$sample$end, "· holdout games:", b$split_metadata$holdout_n)),
      tags$p("Validation uses three expanding fits: later fits include earlier games from the middle season. It is not a single fit trained only on the first season."),
      if (is.data.frame(windows)) report_table("Chronological validation windows",
        c("Fit", "Training starts", "Training ends", "Training games", "Validation starts", "Validation ends", "Validation games"),
        lapply(seq_len(nrow(windows)), function(i) tags$tr(lapply(windows[i, c("fold", "training_start", "training_end", "training_n", "validation_start", "validation_end", "validation_n")], tags$td)))),
      metrics_table("validation", "Development validation · used for selection"),
      tags$p(paste("Holdout coefficients were fixed after development through", b$development_trained_through,
        "while rolling result-based features could update from prior game dates. Holdout outcomes did not choose the model.")),
      metrics_table("holdout", "Final holdout · evaluated after selection"),
      tags$p(paste("Production refit through", b$trained_through, "after the holdout evaluation. The production artifact is distinct from the development fits scored above.")),
      tags$h3("What uncertainty covers"), tags$p(b$uncertainty),
      tags$p("Whole-date resampling accounts for games sharing a date, but not all dependence across dates or repeated teams. These intervals describe this historical sample and do not establish future performance."),
      tags$details(tags$summary("Report limitations"), tags$ul(lapply(b$limitations, tags$li))))
  })
  diagnostics <- reactive({
    clock()
    if (is.null(benchmark())) return(NULL)
    d <- read_local("data/diagnostics.json", function(path) jsonlite::read_json(path, simplifyVector = TRUE))
    if (is.null(d) || !isTRUE(d$frozen_evidence$selection_unchanged)) return(NULL)
    expected <- unlist(d$frozen_evidence$files, use.names = TRUE)
    if (!length(expected) || any(!file.exists(names(expected))) ||
        anyNA(tools::md5sum(names(expected))) ||
        any(unname(tools::md5sum(names(expected))) != unname(expected))) return(NULL)
    d
  })
  calibration_rows <- reactive({
    b <- benchmark()
    if (is.null(b) || !is.data.frame(b$calibration)) return(NULL)
    d <- diagnostics()
    values <- if (!is.null(d) && is.data.frame(d$calibration)) d$calibration else b$calibration
    values[values$model == b$selected_model, , drop = FALSE]
  })
  output$calibration_heading <- renderUI({
    if (is.null(calibration_rows())) return(NULL)
    tagList(tags$h3(paste("Calibration ·", benchmark()$selected_model_label)),
      tags$p("Each point compares a probability bin’s average home-win estimate with its observed home-win rate. The diagonal is agreement. Vertical ranges show 95% Wilson intervals for the observed win rate, not uncertainty in an individual game’s probability. Sparse bins can have wide ranges; empty bins remain unknown."),
      tags$p("These descriptive intervals assume independent outcomes. Repeated teams, common dates and season changes can violate that assumption; they are not evidence of future calibration."),
      if (is.null(diagnostics())) tags$p(role = "status", "Observed-rate intervals are unavailable; the original calibration points and counts remain below."))
  })
  output$calibration_plot <- renderPlot({
    rows <- calibration_rows()
    if (is.null(rows)) return(invisible(NULL))
    par(mar = c(4.5, 4.5, 1, 1), bg = "#F7F5F0", fg = "#15283F", col.axis = "#15283F", col.lab = "#15283F")
    plot(c(0, 1), c(0, 1), type = "n", xlab = "Mean predicted home-win probability", ylab = "Observed home-win rate", xaxs = "i", yaxs = "i")
    abline(0, 1, col = "#526174", lty = 3)
    for (split in c("validation", "holdout")) {
      r <- rows[rows$split == split & rows$n > 0 & is.finite(rows$mean_probability) & is.finite(rows$observed_home_win), ]
      if (all(c("wilson_lower", "wilson_upper") %in% names(r))) {
        intervals <- r[is.finite(r$wilson_lower) & is.finite(r$wilson_upper), , drop = FALSE]
        segments(intervals$mean_probability, intervals$wilson_lower, intervals$mean_probability, intervals$wilson_upper,
          col = if (split == "validation") "#15283F" else "#BD530E")
      }
      points(r$mean_probability, r$observed_home_win, pch = if (split == "validation") 1 else 17,
        col = if (split == "validation") "#15283F" else "#BD530E", cex = 1.2)
    }
    legend("topleft", legend = c("Validation", "Holdout"), pch = c(1, 17), col = c("#15283F", "#BD530E"), bty = "n")
  }, res = 96)
  output$calibration_table <- renderUI({
    rows <- calibration_rows()
    if (is.null(rows)) return(NULL)
    percentage <- function(x) if (is.finite(x)) sprintf("%.1f%%", 100 * x) else "No games"
    report_table("Selected-model calibration · probability ranges and game counts",
      c("Split", "Probability bin", "Games", "Mean prediction", "Observed home wins", "95% observed-rate interval"),
      lapply(seq_len(nrow(rows)), function(i) {
        r <- rows[i, ]
        tags$tr(tags$td(r$split), tags$td(sprintf("%.0f–%.0f%%", 100 * r$lower, 100 * r$upper)),
          tags$td(r$n), tags$td(percentage(r$mean_probability)), tags$td(percentage(r$observed_home_win)),
          tags$td(if (!r$n) "No games" else if (all(c("wilson_lower", "wilson_upper") %in% names(r)))
            paste(percentage(r$wilson_lower), "to", percentage(r$wilson_upper)) else "Unavailable"))
      }))
  })
  output$elo_reference <- renderUI({
    d <- diagnostics()
    if (is.null(d) || !is.data.frame(d$elo_reference$metrics)) return(tags$p(class = "feed-status", "Additional historical diagnostics are unavailable."))
    reference <- d$elo_reference
    values <- reference$metrics
    tags$details(tags$summary("Additional historical reference · exploratory"),
      tags$h3("Elo-only reference"),
      tags$p("Added after final holdout inspection. This comparison was never used to select, retune or replace the frozen model."),
      tags$p(reference$disclosure), tags$p(reference$comparison),
      report_table("Exploratory Elo reference on the same historical games",
        c("Split", "Games", "Log loss", "Brier", "Accuracy", "Loss difference vs frozen logistic [95% interval]"),
        lapply(seq_len(nrow(values)), function(i) {
          r <- values[i, ]
          tags$tr(tags$td(r$split), tags$td(r$n), tags$td(sprintf("%.4f", r$log_loss)),
            tags$td(sprintf("%.4f", r$brier)), tags$td(sprintf("%.1f%%", 100 * r$accuracy)),
            tags$td(sprintf("%.4f [%.4f, %.4f]", r$log_loss_difference_vs_frozen_logistic, r$log_loss_difference_lower, r$log_loss_difference_upper)))
        })), tags$p(reference$uncertainty),
      tags$details(tags$summary("Reference rule and diagnostic limits"), tags$p(reference$formula), tags$ul(lapply(d$limitations, tags$li))))
  })
  prospective <- reactive({
    clock()
    tryCatch({
      ledger <- prediction_log(limit = NULL)
      results <- history()
      if (is.null(results)) results <- data.frame()
      results <- evaluation_results(results, schedule_feed(), game_ids = ledger$game_id)
      prospect_score(ledger, results)
    }, error = function(e) list(error = conditionMessage(e)))
  })
  output$prospective <- renderUI({
    scored <- prospective()
    if (!is.null(scored$error)) return(empty_message("Saved forecast evaluation unavailable", scored$error))
    counts <- scored$counts
    coverage <- tryCatch(schedule_coverage(), error = function(error) NULL)
    reasons <- if (nrow(scored$forecasts)) as.data.frame(table(scored$forecasts$status, scored$forecasts$reason), stringsAsFactors = FALSE) else NULL
    if (!is.null(reasons)) reasons <- reasons[reasons$Freq > 0, , drop = FALSE]
    tagList(tags$h3("How saved forecasts are doing"),
      if (is.data.frame(coverage)) tags$p(paste("Observed scheduled games:", nrow(coverage),
        "game/model pairs ·", sum(coverage$had_forecast == 1L), "with a saved forecast ·",
        sum(coverage$had_forecast == 0L), "without one.")),
      tags$p(paste(counts$resolved, "resolved ·", counts$pending, "pending ·", counts$excluded, "excluded game/model pairs.")),
      tags$p(paste("Coverage:", counts$ledger_rows, "saved issuances across", counts$game_model_pairs,
        "game/model pairs. Later eligible issuances retained:", counts$later_issuances, ". Unverified-coverage issuances:", counts$coverage_unverified_issuances, ".")),
      if (!is.null(recent_history_error(history()))) tags$p(role = "status", "Recent results coverage is unavailable. Matches below use cached history; pending counts may include games whose final results have not loaded."),
      if (!counts$resolved) tags$p("No eligible saved forecasts have a matched final result yet. Performance scores are pending.") else
        report_table("Resolved saved forecasts only · results are separate for each saved model",
          c("Model", "Resolved games", "Log loss", "Brier", "Accuracy"),
          lapply(seq_len(nrow(scored$metrics)), function(i) {
            r <- scored$metrics[i, ]
            tags$tr(tags$td(r$model_id), tags$td(r$n), tags$td(sprintf("%.4f", r$log_loss)),
              tags$td(sprintf("%.4f", r$brier)), tags$td(sprintf("%.1f%%", 100 * r$accuracy)))
          })),
      tags$details(tags$summary("Which forecasts count, and why others are pending or excluded"),
        tags$p("The scheduled-game denominator is recorded before tipoff from available valid schedule snapshots, including cached schedules and known games with forecasts withheld. It cannot count games on days when this computer never observed a schedule. Older forecasts predate this denominator and remain distinguishable in the ledger."),
        if (is.data.frame(coverage) && any(coverage$had_forecast == 0L)) tags$ul(lapply(unique(coverage$reason[coverage$had_forecast == 0L]), tags$li)),
        tags$p("The first eligible issuance before recorded tipoff counts once for each game and model. Verified coverage at issuance is required. Older rows without that flag remain saved and are excluded regardless of their outcome. Later issuances remain in the ledger but are not extra scored forecasts."),
        tags$p("A result must match teams, tipoff, local date and a completed regular-season non-Cup game with valid scores. Rescheduled or ambiguous matches are excluded. Pending games do not receive a score."),
        if (!is.null(reasons)) report_table("Game/model evaluation status and reason", c("Status", "Reason", "Pairs"),
          lapply(seq_len(nrow(reasons)), function(i) tags$tr(tags$td(reasons$Var1[i]),
            tags$td(gsub("_", " ", reasons$Var2[i])), tags$td(reasons$Freq[i])))),
        tags$p(paste("Policy:", scored$policy_version))))
  })
  output$ledger <- renderUI({
    clock(); rows <- tryCatch(prediction_log(), error = function(e) NULL)
    if (is.null(rows)) return(tags$p("Local forecast ledger unavailable."))
    total <- attr(rows, "total_count")
    if (is.null(total)) total <- nrow(rows)
    recent <- head(rows, 20)
    team_name <- function(id) {
      label <- names(teams())[match(as.character(id), unname(teams()))]
      if (length(label) != 1L || is.na(label)) paste("Team ID", id) else label
    }
    tagList(tags$p(paste(total, "saved pregame estimate records in the local ledger.")),
      if (nrow(recent)) tags$details(tags$summary("View latest saved forecasts (up to 20)"),
        report_table("Most recently issued local forecasts · probability is for the home team",
          c("Issued", "Away", "Home", "Home win", "Model"),
          lapply(seq_len(nrow(recent)), function(i) tags$tr(tags$td(time_label(recent$issued_at[i])),
            tags$td(team_name(recent$away_id[i])), tags$td(team_name(recent$home_id[i])),
            tags$td(sprintf("%.1f%%", 100 * recent$probability[i])), tags$td(recent$model_id[i])))))
      else tags$p("No eligible pregame forecasts have been saved yet."))
  })
}

shinyApp(ui, server, options = list(host = "127.0.0.1"))
