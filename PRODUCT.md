# NBA Match Predictor

## Scope

A personal, local R web application for pregame NBA win probabilities, schedules,
attributed news links, and honestly labelled player-availability information.
No additional spending, paid data, hosting, API billing, or account cookies.
Existing computer, internet, and the user's existing assistant allowance are assumed.

Occam's razor is the core design rule: choose the simplest complete implementation
and the simplest model the development evidence supports. No invented results.

## Model experiment

- Compare a constant home-win baseline, Bradley–Terry, modest logistic regression,
  random forest, shallow boosted trees, a tiny neural network, and a fixed blend.
- Use completed regular-season games; document exclusions and data coverage.
- Initially train on 2023–24; use three prespecified expanding training windows
  to select using 2024–25 only. Later windows include earlier validation-season
  results. Freeze selection and refitting rules
  before evaluating 2025–26. Never change the selection because of test results.
- Historical inputs use finalized results with an earlier game date in
  America/New_York. Same-day results are excluded. Historical completion timestamps
  are unavailable, so this prior-game-date replay does not establish literal
  midnight availability. It is not an archive of live forecasts. Earlier results
  may update later rolling features under fixed rules.
- Preprocessing is fitted only on training data. Candidate configurations and seed
  are fixed; no broad tuning search. Score identical evaluation games for all models.
- Primary measure: log loss. Also report Brier score, accuracy, calibration, and
  paired uncertainty from date-block resampling. Prefer simpler models when the
  validation evidence cannot distinguish their performance.
- A small historical experiment does not establish future predictive superiority.
  Current injury/news information is display-only until as-of historical data is verified.

## Required behavior

1. Today's schedule shows local game time, game status, and both teams clearly.
2. Scheduled matchups have a probability when required history is available;
   in-progress/completed games are not presented as fresh pregame forecasts.
3. A custom matchup excludes same-team choices and explains hypothetical forecasts.
4. The interface explains probability, historical sample limits, and excluded factors.
5. Live data has retrieval timestamps, source attribution, and stale/error states.
   Missing availability means unknown; it never means healthy or confirmed to play.
6. Failed refreshes preserve the last valid cache. Database writes are transactional.
7. News is attributed links, without full-article republication or unsafe URLs/HTML.
8. The app runs on loopback only. It does not require a public server or paid service.
9. Refreshes need a running computer and internet. Offline use retains cached data.
10. The interface works with keyboard navigation, reduced motion, and narrow screens.

## Agreed verification boundaries

- Data retrieval/cache: validated records, stable IDs, honest empty/error states,
  safe URLs, preservation of last successful data, and database round trips.
- Feature construction: later-score perturbation cannot change earlier/same-day
  features; rest and season boundaries have independent hand-worked examples.
- Training/inference: chronological split, fixed selection, training-only scaling,
  finite bounded probabilities, and consistent historical/live feature rules.
- User interface: schedule/matchup/news/methodology flows, same-team validation,
  clear unknown availability, responsive layout, focus, and useful failure states.

## Delivery

Implementation chats own separate files. Brain integrates, checks, and commits each
completed step. Independent review examines both requirements and code quality.
Review findings are resolved with reproducible evidence, never invented metrics.
