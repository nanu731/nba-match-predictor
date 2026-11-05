# NBA Match Predictor

## Scope

An NBA pregame predictor with a local R reference and, as authorized November 5,
2026, a public Cloudflare web app for win probabilities, projected scores, schedules,
attributed news links and honestly labelled player-availability information.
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

November 5, 2026 outcome: [Basketball V2](../experiments/BASKETBALL_V2_RESULTS.md) implemented the
recommended basketball feature sequence and separate injury comparison under
locked rules. Neither target qualified a replacement; the original win/score
models remain active with their original identities. The new timestamped archive
does not by itself authorize a predictive injury effect. Research features and
conditional player scenarios remain distinct from displayed forecasts. A future
promoted version must start its own fixed prospective cohort; there is no active
V2 model for which to claim newly collected prospective results.

1. Today's schedule shows local game time, game status, and both teams clearly.
2. Scheduled matchups have a probability when required history is available;
   in-progress/completed games are not presented as fresh pregame forecasts.
3. A custom matchup excludes same-team choices and explains hypothetical forecasts.
4. The interface explains probability, approximate scores and player-report limits concisely.
   Research methodology and historical evidence stay in project documentation.
5. Live data has known retrieval timestamps, source attribution, and concise stale/error states.
   Omit unknown timestamps and development metadata from the visitor interface.
   Missing availability means unknown; it never means healthy or confirmed to play.
6. Failed refreshes preserve the last valid cache. Database writes are transactional.
7. News is attributed links, without full-article republication or unsafe URLs/HTML.
8. Local previews run on loopback only. The public app uses Cloudflare Free; no paid service.
9. The local app needs a running computer for refreshes. Public Cloudflare refreshes run independently; failed updates preserve cached data.
10. The interface works with keyboard navigation, reduced motion, and narrow screens.

## Shelved work and injury-feed readiness

**November 4, 2026:** live in-game win probabilities are shelved at the user's
request. Do not build a live model, event recorder or live-probability interface
while this is shelved. Ordinary schedule/status refreshes and the pregame predictor
continue. A future restart requires a separate data and evaluation decision.

Sleeper's public NBA catalogue is now connected for reported availability.
Real remains an optional, unconnected source. The first implementation is display-only
for the frozen win model. Successful normalized snapshots are retained under dated
keys in the existing local feeds table; no database migration is needed.

| Provider | Verified route and remaining limit |
| --- | --- |
| Sleeper | Connected public read-only API, free for non-commercial use with no token. Both manual and automatic retrieval respect a 24-hour attempt limit. The inspected snapshot has 2,146 individual entries and 112 injury statuses, excluding 30 fantasy-team records. All ESPN-ID fields are missing; a player crosswalk is not established by this feed. Injury publication time, completeness and fast notifications remain unverified. |
| Real | Its published terms restrict automated access and systematic collection without permission. Use a provider-approved API/export or permission before automation; an ordinary consumer account does not establish that route. |

The small adapter uses the existing R/SQLite stack and preserves source statuses.
Out/IR normalize to reported unavailable, DTD/questionable/doubtful/probable remain
uncertain, and absent or unrecognized status remains unknown. These categories
are not probabilities of participation. Before notification or automatic injury-model
use, resolve `TODO_NOTIFICATION_ROUTE`, `TODO_PLAYER_CROSSWALK` and
`TODO_INJURY_PUBLICATION_TIME`; do not invent an API or freshness promise.

The adapter's planned record contains provider, provider event/player ID, verified
canonical player/team/game mapping where available, original status and note,
normalized status, source link, provider report time when supplied, first-observed
time and retrieval time in UTC. Preserve an explicit unknown when a timestamp or
mapping is absent. Retrieval time does not prove when the report was published.
Retain changes rather than replacing earlier observations, and deduplicate repeated
events within each provider. Any eventual schema change is separate work.

Treat a report as evidence of what that provider reported, never a 100% guarantee
of participation or an assertion that all injuries have been captured. Missing
means unknown. Preserve conflicting source reports and their times; two apps may
repeat the same upstream report, so agreement is not two independent confirmations.
An unambiguously newer report may supersede an earlier report under a declared
policy, without erasing history. Do not silently choose a status when timing is unclear.

Before enabling a feed, verify identity mapping, status meanings, source permissions,
missing timestamps, duplicate/corrected/conflicting reports, stale/offline behavior
and actual observed delay against timestamped official reports. Preserve successful
caches on failure. No source login, paid plan or new dependency is needed for this
integration. No notification collector is currently implemented.

Using availability to change probabilities is a later experiment: it requires
historical reports as known before each forecast, a defensible player-impact
measure, and chronological comparison against the unchanged baseline. Do not
backfill today's injury statuses into old games or hand-assign arbitrary penalties.

A separate conditional rotation calculator is now implemented, as documented in
`docs/experiments/ROTATION_EXPERIMENT.md`. Its measured game-level associations and inferred
replacement minutes can describe a relative team-strength scenario. They do not
enter the frozen win model or the OLS score draft. Source statuses remain attributed
facts about the report; uncertain/unlisted participation remains an explicit
scenario assumption. Missing injury publication times are never fabricated.

Sources checked November 4, 2026: [Sleeper API documentation](https://docs.sleeper.com/),
[Real terms](https://docs.realapp.link/policies/terms-of-use), and
[NBA official injury-report policy](https://official.nba.com/nba-injury-report-2026-27-season/).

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
