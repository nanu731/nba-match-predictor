# Cloudflare web app

The public serving layer for the NBA predictor. The original local R/Shiny app
and frozen statistical evidence remain unchanged. [Open the public predictor](https://nbapredictions.happybuddha1008.workers.dev).
Published November 5, 2026; see [launch verification](../docs/guides/LAUNCH.md).

## Map

| Path | Purpose |
| --- | --- |
| `src/model.mjs`, `model.json` | Fixed logistic win and OLS score inference; verified R parameters and starting team states |
| `src/feeds.mjs` | ESPN and Sleeper parsing, validation and read-only fetching |
| `src/service.mjs` | Chronology, standings reconciliation, freshness and refresh jobs |
| `src/store.mjs`, `migrations/` | Durable D1 caches, observed games and immutable forecast records |
| `src/worker.mjs` | Public read-only requests and scheduled refresh entry points |
| `public/` | Today, Players, Compare, Archive, Vegas, Upset Watch (local draft) and Guide |
| `src/vegas.mjs`, `public/vegas.mjs` | DraftKings moneylines, reported closing lines, FanDuel fallback and paired DARKO comparisons |
| `src/upset.mjs`, `public/upset.mjs` | Separate underdog comparison, immutable pregame captures and matched prospective results |
| `src/lineup.mjs` | Conditional Sleeper win adjustment and standalone DARKO forecast |
| `scripts/bootstrap.mjs` | Local validated preparation; ignored UPSERT-only seed for a new hosted database |
| `scripts/recover-archive.mjs` | Read-only recovery of compatible, verified original Team predictions into a separate Archive cache |
| `tests/` | R parity fixtures, parsers, real SQLite storage and service checks |

The public Guide has four-sentence introductions and an optional “How the model
works” disclosure. Its read-only `/api/model` data comes directly from the fixed
parameters, without a database query. A regression check reconstructs independent
R outputs from the displayed-unit weights; another enforces the four-sentence copy.

Wrangler deploys the app and Playwright downloads the official DARKO CSV. Node's
test runner and SQLite support supply the tests. The browser has no framework dependency. Package versions
are locked in `package-lock.json`; installed packages and runtime state are ignored.

## Prediction and record policy

No training or selection runs in Cloudflare. `scripts/export_cloudflare.R` verifies
and exports the already-selected artifacts. Independent R fixtures cover neutral
courts, date batching, season transitions, incomplete history and invalid outputs.
Only earlier New York game dates enter a scheduled prediction. Future hypothetical
comparisons may use already-known finals from today, matching the R app. Both targets
retain their own availability rules. Compare and the Archive use the original team model.

The hosted ledger is a **new collection**, identified by `cloudflare-v1` plus the
original artifact hashes. It does not import, merge, replace or extend the local
study's locked cohort or claim its prospective results. Enrollment precedes inference,
including withheld fixtures. Win and score are saved independently, once per game,
model and early/final120 horizon. No public request writes forecasts. Overnight finals
and known cancellations are reconciled against the original enrolled team identities.
Original local databases and experimental replacement-minute scenarios remain local.

## Today’s forecast models

- **Team model** applies an experimental win adjustment from recent Sleeper medical Out reports. A player needs a recognized team, a distinct Sleeper identity, medical details and a news timestamp within 24 hours. Ambiguous, uncertain, nonmedical and stale entries are excluded. The news timestamp approximates freshness and does not establish game-specific report publication. The coefficient comes from the earlier medical-count screen. Sleeper is a different source from that screen and the display is an exploratory overlay. Team projected scores and archived team-only estimates keep their original definitions.
- **DARKO Preview** computes expected scores from the current projected rotation, expected possessions, a league-wide baseline of 112.09 points per 100 estimated possessions from 2,459 regular-season games in 2023–25, and the existing home-court margin term. It uses no Elo, team form or team-specific scoring averages. Both teams need 240 projected minutes and offensive and defensive DPM for each expected participant. The generic score-to-win mapping comes from the prior local scenario study. These forecasts have no prospective validation.

The current-slate preparer at `../scripts/prepare_darko_slate.R` takes the official
[DARKO leaderboard](https://www.darko.app/) CSV and the date displayed after
“Ratings through”. It verifies the current schedule and ESPN matchup reports,
excludes reported Out players, and allocates 240 minutes in proportion to DARKO’s
workload estimates across the ten highest-minute available players, up to 42 minutes
per player. Uncertain players are assumed to play. The average of the two
minutes-weighted pace estimates sets expected possessions.

Keep the raw CSV, normalized snapshots and generated SQL out of Git. The importer at
`scripts/import-darko.mjs` verifies complete rotations and emits a D1 upsert with
aggregate team strengths only. A file can be a `worker_snapshot` returned
by the R scenario runner (provide string `game_id`, both `team_id`s and full rating
snapshots) or a normalized snapshot with:

- `source` equal to `DARKO`, Eastern `date`, and ISO timestamps `ratings_as_of` and
  `rotation_as_of`.
- `games` rows with ESPN string IDs `game_id`, `home_id` and `away_id`, expected
  `possessions`, and `home` and `away` arrays of `player_id`, `minutes`, `offense`
  and `defense`. Positive defensive values indicate points prevented.

Import a complete slate together via Wrangler D1. Forecasts require matching scheduled
teams, an unstarted regular-season game, ratings dated within seven days and rotations
prepared within 24 hours. The GitHub workflow in `.github/workflows/darko-refresh.yml`
checks hourly at minute 17, downloads an advanced source edition or a CSV last
acquired over 24 hours ago, and rebuilds pregame rotations using the accepted source.
A manual dispatch can force a download. Missing or expired data shows an unavailable
preview. See [automation operation](../docs/guides/DARKO_AUTOMATION.md).

The static page renders its first loading state before JavaScript. The browser reuses a
recent slate while revalidating and reuses comparisons only for identical inputs.
Saved forecasts still expire at source freshness limits and before tipoff.

## Hypothetical rest scenarios

Compare accepts optional `home_rest` and `away_rest` values, exact integers 1–7
(the interface labels 7 as 7+). Omission preserves game history. One calendar day
means a back-to-back; users cannot independently contradict that flag. The original
win/score inference and model artifacts remain unchanged: an isolated state copy
replaces only the selected teams’ last-game dates during the hypothetical calculation.
The API returns the original estimate, scenario, explicit fallback/override metadata
and derived flags. It still requires verified fresh results and makes no database writes.
Team/date changes clear assumptions; “Use game history” resets and recalculates.

Changes are displayed in home-win **percentage points** and home scoring-margin
points. They are fitted model sensitivity, not causal rest effects or new accuracy
evidence. Longer gaps have sparse initial-training support; six days was unobserved
in eligible initial-training team rows and interpolates between the observed five and
seven day inputs. Seven or more days is capped. These controls do not rewrite games,
ratings, the scheduled slate or the forecast ledger. The original R/Shiny comparison
is unchanged; this feature belongs to the hosted web app.

## Refresh and budget

The five cron jobs separate the workload: schedules every five minutes, results and
standings two minutes later, news another two minutes later, team metadata daily, and a lightweight Sleeper due-check every 15 minutes.
Sleeper’s catalogue is fetched at most once per 24 hours. A four-minute schedule retry window and a 14-minute retry window
for the other 15-minute ESPN jobs avoids skipping a cycle because of scheduler jitter. Times in cron configuration are UTC. Database leases prevent concurrent
fetches; unsuccessful attempts respect the feed interval, including Sleeper's daily
limit. A failed update preserves the last successful snapshot. Forecasts require
schedule and underlying recent-result/standings sources within 20 minutes; stale data
can still be browsed with a warning. The browser rechecks games every five minutes
while visible and closes pregame estimates at tipoff.

D1's first-per-target records are immutable. Result updates only write changed finals.
Remote Cloudflare scheduled-handler tests passed for the launch slate and wrote
independent win/score records. The first automatic production availability due-check ran with outcome `ok` and
no exceptions. Ongoing CPU/query budgets and later full-catalogue refreshes still
need observation; the initial checks are not proof of future capacity. Keep Workers/D1 on Free;
limits can interrupt service rather than authorize an upgrade or spending.

## Release checks and operation

The project scripts run Node checks, tests, dry-run deployment and a loopback preview
on port 3848. The original R preview stays on port 3847. Bootstrap reuses the existing
dated Sleeper snapshot through `scripts/export_cloudflare_sleeper.R` before fetching
anything due. `scripts/verify_cloudflare_live.R` compares the prepared current slate to
the unchanged R inference functions without fitting or re-evaluating historical tests.

Deploy only after account authorization, creation of the new D1 database, application
of the migration, and verified seed import. Check the public page plus `/api/today`,
`/api/context`, `/api/compare` and `/api/health`; health alone checks model-state readiness.
Then inspect actual cron executions, CPU/queries and saved records before claiming
unattended refresh is verified. Redeploys preserve D1; a rollback deploys earlier code
against its compatible schema. No destructive migration is provided.

Do not commit `.wrangler/`, bootstrap SQL, provider credentials, logs or node_modules.
The database binding in `wrangler.jsonc` points to the separately provisioned
`nba-predictor` database; its resource ID is not an authentication credential. The public address uses the account’s existing `workers.dev` subdomain.
No standalone domain was purchased.


## Archive model comparisons

The Archive covers the 2026–27 regular season from October 20 through April 11.
Its public view excludes preseason, playoffs and the Cup championship, which does
not count toward each team's 82 regular-season games. The team selector matches
home or away and combines with month/full-season selection and search; the same
filtered games feed both models' charts, summaries, pagination and details.

The Archive stores Team and DARKO win and score forecasts under separate model IDs.
The schedule and results jobs save DARKO when a fresh slate snapshot exists, with
the same pregame and immutable issuance checks as the Team model. Each game shows
both estimates against the ESPN final. Win results use a check or cross for a
correct or incorrect favorite, and exact 50% estimates are even picks. Team and
DARKO charts appear together in both the month and full-season views, each with
its own correct-pick count and percentage. The Guide reports historical Team
accuracy from the saved validation and holdout predictions, separately from the
training season and current injury adjustment. DARKO's historical seasons are
explicitly marked not tested. A separate Guide table loads the full-season Archive
and calculates current Team and DARKO correct-pick percentages with each model's
own completed directional forecasts; these are not historical backtest results.

The November 6 preview saved its DARKO inputs before tipoff without saving a
forecast ledger entry. The Archive reproduces those deterministic estimates from
the saved snapshot and labels them as such. Inputs first saved after tipoff cannot
produce an archived prediction.

Earlier Team forecasts can be recovered from the original local ledger only when
their exact model IDs, verified coverage and pretip issuance match. Existing hosted
records take priority. A separate recovery cache retains the original timestamps;
neither the local ledger nor the hosted forecast rows are changed. The recovery
script emits SQL for an explicit local or authorized remote import; do not commit
that SQL or the cached data.

Where an earlier Team record is absent before November 6, the verified results
job can build a labeled historical replay from the frozen starting state and fixed
coefficients. Each complete date is predicted before its results update the state.
The separate replay cache is recomputed only when those inputs change. These are
later calculations, not forecasts that were actually published. Replays have
separate chart/accuracy summaries and do not enter the Guide's saved-pick accuracy.
No model is trained or reselected. The unchanged score model's five-game warmup
still applies. DARKO needs an actual dated pregame snapshot; current ratings never
fill historical gaps. Read [Archive coverage and evidence](../docs/guides/ARCHIVE.md).

`scripts/check-archive-browser.mjs` checks team/date/search combinations, both
models' summaries, separate replay charts, pagination, chart drilldown and mobile
layout using browser-only synthetic fixtures; it writes no forecast data.

## Sportsbook comparisons

Vegas prefers explicitly attributed DraftKings moneylines from ESPN. The existing
schedule job now checks every five minutes (four-minute retry spacing), saving
the latest valid quote and current DARKO estimate before tipoff. Source retrieval
and model capture times are separate; live-price fields are never read. Once a
game starts, its last captured model estimate stays fixed. An unavailable model
or price retains the earlier complete pair, with delayed updates labeled.

After a final, the results job requests up to three missing closing-line summaries
per run, including previous-month games that finalized after midnight. It accepts
only matching game, team, tipoff and final-status identities. ESPN-reported closing
moneylines replace the displayed market benchmark, preserving the saved pregame
DARKO probability. The exact last executable sportsbook quote and its timestamp
are not independently verified. Closing comparisons for the first nine games are
backfilled and labeled retrospective, separately from future captured predictions.

FanDuel Research remains a fallback. Direct Cloudflare article requests returned
HTTP 403, so the existing hourly GitHub updater sends a limited article body and
acquisition timestamp through its authenticated publication route. Acquisition
must be within five minutes; fallback captures are marked delayed after 70 minutes.
No new dependency, paid feed or additional cron trigger is required.

Both American moneylines become implied probabilities; dividing each by their sum
proportionally removes the book margin. Differences are percentage points, not
percentages or a promised advantage. Neither model uses betting odds as an input.

The FanDuel fallback is a published article snapshot, not a live sportsbook feed
or a verified closing line. Source first-publication, last-update and retrieval times
are retained; a price has no independent timestamp. Team names and date match
ESPN identities without relying on heading or moneyline order. Unrecognized
article layouts preserve the previous successful capture rather than guess.

Before tipoff, a valid fallback capture stores the current DARKO probability and
FanDuel article quote together. Further pregame refreshes can replace that pair; a missing
DARKO forecast preserves the previous complete pair. Captures freeze when the
listed game starts. A revised tipoff requires a new valid capture. Retrospective
prices never enter the paired pregame evaluation. No betting odds enter either
prediction model, and no historical model artifacts are changed.

The first nine primary comparisons use ESPN-reported closing lines and their saved
DARKO estimates, explicitly labeled retrospective. Earlier article records remain
stored as fallback evidence. Both groups report correctness and probability error
(Brier score) on their own matched completed games. Even picks contribute to
probability error but are excluded from correct-pick percentages. Missing
forecasts, missing prices and pending games do not contribute to those results.
The API reads the same monthly Archive and durable comparison cache; visitors
cannot write either. No database migration or dependency is needed.

## Upset Watch local draft

The new tab compares each market underdog's original Team, DARKO and proportionally
normalized DraftKings probability. It adds no coefficients or probability bonuses.
Default sorting shows closest market matchups; optional sorts show DARKO chance
or signed DARKO-minus-market difference. The original Team estimate here excludes
the Today page's optional injury adjustment. A higher underdog chance is not
necessarily a winner pick or evidence of a betting advantage.

The existing forecast jobs enroll games and target a capture one hour before
tipoff, accepting the first valid save from 60 through 50 minutes before tipoff.
Atomic, dedicated cache records retain raw prices, exact identities, model versions,
input provenance and fixed underdog identity. Closing prices cannot replace them.
Earlier previews are unscored and expire at the earliest input deadline. Study
coverage starts with its database-recorded observation time; previous games are
outside the cohort. Missing inputs and missed windows remain visible. A revised
tipoff requires its own qualifying capture. Scope ends April 11, 2027.

`/api/upsets` is read-only and supports the existing month/full-season navigation.
Completed captures report expected/actual wins, matched log loss and Brier error,
plus descriptive market-probability groups. The Team subset gets its own matched
market comparison. This draft does not train a new model or establish an upset
prediction advantage. Read the [protocol](../docs/experiments/UPSET_WATCH_PLAN.md)
and [independent reviews](../reviews/upset-watch.md).

The local draft runs on loopback port 3851 pending user review; it has not been
pushed or deployed. `scripts/check-upset-browser.mjs` uses the already installed
Chrome/Playwright against that preview for focused regression checks. Its synthetic
examples are intercepted only in the test browser and never enter the database.
No dependency, migration, cron trigger or additional feed is introduced.

The November 8 research integration adds optional frozen pregame evidence:
verified previous-5-to-10-game scoring margins and recent qualifying Sleeper
medical Out observations. It reuses the Today overlay's filter without changing
that overlay or either core forecast. Report counts have unknown roster coverage;
publication times remain unknown, and missing old context is not backfilled.
Available context participates in capture-time and expiry checks. These are
descriptive facts, not validated incremental upset signals or probability bonuses.

Saved finals distinguish upset wins, close losses (five or fewer points or any
overtime loss), and other losses. Larger losses without verified overtime stay
unclassified; every confirmed loss still counts in the original binary probability
scores. The research-price subset (+120 or longer, or at most 45% no-vig) is
reported separately at the watch's earlier cutoff. The research used later prices
and NBA injury reports, so its historic results do not become this watch's results.
No close-loss probability or new fitted model is introduced.

### Picks of the Day

Since November 13, 2026, the tab displays a separate moneyline paper policy through
`GET /api/betting?date=YYYY-MM-DD`. It collects immutable pregame decisions, trains
a small market/DARKO calibration weekly and requires a fixed prospective trial
before promotion. It can show no selections while collecting evidence. See the
[implemented protocol](../docs/experiments/BETTING_POLICY.md) for exact cutoffs,
selection rules, profit accounting, limitations and recovery.

`src/betting-model.mjs` owns the pure policy; `src/betting.mjs` owns persistence and
settlement. `public/betting.mjs` renders the policy through `public/picks.mjs`'s
date controls. `scripts/check-betting-browser.mjs` tests synthetic display states.
The previous forecast-pick API and records below remain available for compatibility;
the three original cards are no longer displayed in the tab.

#### Earlier forecast-pick protocol

`GET /api/picks?date=YYYY-MM-DD` reads permanent daily selections from November 8,
2026 onward. The default is the current New York date. Earlier, invalid and future
dates are rejected. The tab follows Today across midnight unless the reader chooses
a historical date.

Selection starts at noon America/New_York on the next successful scheduled refresh;
launch day starts on its first successful refresh. Totals and spread independently
wait for their first valid pregame candidate, then keep that selection and line.
The winner follows the highest current valid DARKO chance until the first scheduled
tipoff of the day, then freezes. SQL checks the cutoff, tipoff and input expiry
against the database clock. Winner revisions preserve the prior record atomically;
later games and outcomes cannot change the frozen selection. No historical picks are
fabricated or backfilled.

- Winner: largest available DARKO win probability, taking either side.
- Total: largest absolute Team projected total minus sportsbook total. Its sign
  determines Over or Under. Squaring this gap would give the same ranking.
- Spread Spotlight: DARKO home margin plus the home sportsbook handicap. Positive
  chooses home; negative chooses away with the opposite handicap. Rank the absolute
  gap in points. This is not a calibrated probability of covering or a proven edge.

The same game may fill multiple categories. Only unstarted 2026–27 regular-season
matchups with current inputs qualify. A missing category stays empty until a valid
estimate arrives before tipoff. Exact zero gaps produce no directional pick. Ties
in rankings use scheduled tipoff, then game ID, for repeatability.

FanDuel Research article spread/total lines are preferred when the matched pregame
article update and retrieval are within 70 minutes. Missing or stale FanDuel markets
fall back independently to paired DraftKings lines in ESPN's schedule, retrieved
within ten minutes. Article lines can lag the sportsbook; neither source establishes
the bookmaker's exact quote time. FanDuel's separate projected favorite/probability
is never used as our prediction. Parser failures preserve existing cache policy.
The existing schedule job refreshes the article through its existing 14-minute
attempt limiter; no new paid feed, dependency or scheduler is introduced.

ESPN finals, including overtime, grade each fixed selection separately. Total or
spread equality is a push. Changed teams/tipoff, cancellation or postponement is
ungraded. Results update on read from the existing results/observed-game records;
the saved prediction and sportsbook line remain unchanged. Accuracy here describes
these selected picks, not the full model's performance or betting return.

`src/picks.mjs` owns ranking, first-write persistence and grading; `public/picks.mjs`
owns the date picker and display. `tests/picks.test.mjs` covers signs, chronology,
freshness, source priority, immutability, database-clock rejection, grading and date
validation. `scripts/check-picks-browser.mjs` uses browser-only examples to check
history, fixed expired-source selections, all result states, source disclosures,
failed updates, keyboard navigation, mobile, landscape and reduced motion.

The Archive search accepts team or matchup text and has a themed calendar beside
it. Selecting a day filters both models' charts and game details, combines with
the team/text filters, and loads that month's archive when needed. Clear date filter
clears the day filter; a manual date-range change also clears it. Available days
run from opening night through the latest archive date. Calendar buttons support
arrow keys, Home/End and Escape; failed month loads restore the previous selection.

Winner-selection policy revision: at the owner's request, the winner now follows
the highest current valid DARKO chance before the day's first scheduled tipoff.
The stored cutoff can tighten but cannot move later. A started-game status also
blocks changes. At the cutoff the winner freezes, even if its own game starts later.
Totals and spread keep their first-valid, fixed selection. Each winner replacement
atomically preserves its previous snapshot under a daily-pick-revision cache key;
only the final active selection is graded. No outcome is used to choose a revision.

### Missing DARKO workloads

The official CSV can show an em dash for an unprojected MPG value. The importer
preserves that value as JSON null, keeps the player's identity, and checks ESPN
Out listings before preparing the rotation. Under the owner-approved `dash-zero-v1`
policy (November 12, 2026), that exact dash means an assumed zero rotation minutes.
Live prediction details and saved Archive details name the affected players; the
raw snapshot still records missing MPG rather than a reported numeric zero.
At least eight available players with positive projected minutes are still required.
Other malformed numeric values still fail validation. Older refreshes cannot
replace newer rotations, and existing archived forecasts are never rewritten. A rejected fresh download/preparation can retry an eligible cached
rating snapshot with current injuries and its original source timestamps. Valid
partial slates take priority over cache fallback. Degraded fallback still reports
a failed refresh so persistent source failures remain visible.

GitHub's hourly schedule is best-effort; skipped no-game runs do not prove forecast
publication. Verify the publication step and prepared/scheduled coverage when
investigating notifications. No paid scheduling or additional dependencies are used.

### Contingency and recovery plan

| Failure | Automatic response | Recovery / stop condition |
| --- | --- | --- |
| DARKO download or preparation fails | Retry eligible validated ratings with original dates and current injury reports | Next scheduled or manual refresh; expired ratings remain unavailable |
| Exact dash for player minutes | Assume zero rotation minutes and name the player in prediction details | Preserve raw missingness and the policy with saved predictions |
| Malformed minutes, uncertain identity or too few rated players | Withhold affected DARKO matchup; Today displays an explicitly labelled, eligible Team backup | Fresh valid player data; do not guess identities |
| ESPN/Sleeper transient network or 502/503/504 error | One retry within the original request deadline; retain last good cache on failure | Existing cron retries; no retries for authorization or malformed data |
| Shared schedule/results unavailable | Suppress forecasts whose required inputs fail freshness checks | Successful scheduled refresh; Team is not a substitute for a missing shared schedule |
| Injury reports unavailable | Eligible unadjusted Team baseline; DARKO requires its own validated rotation | Restore reports; absent reports do not mean healthy players |
| FanDuel unavailable | Existing named DraftKings/ESPN prices where available; otherwise no market comparison | Never synthesize a line or silently replace a frozen pick |
| Optional work fails after DARKO publication | Preserve published forecasts, report which follow-up failed | Schedule job retries archive/market capture; forecasts missed before tipoff stay missing |
| GitHub schedule delayed/disabled | Eligible existing DARKO remains; then labelled Team backup; then no forecast | Check latest publication step, workflow enabled/default branch, free quota; dispatch existing workflow after fixing cause |
| OIDC/authentication rejected | Protected writes stop; current eligible artifacts remain | Repair repository/ref/workflow permissions; never weaken identity checks or retry authorization failures indefinitely |
| Database outage or exhausted quota | API returns sanitized 503; loaded browser data ages out under original deadlines | Inspect D1/account limits and service status; no automatic paid upgrade |
| Browser storage/network failure | Storage is optional; retain last loaded dated slate, enforce expiry on wake and each minute | Refresh/reconnect; no current forecast from expired schedule |
| Bad deployment / platform outage | Static files may remain available while API is down; no claim of cross-provider failover | Redeploy last verified Git commit after inspecting compatibility; platform outage needs provider recovery |
| Accidental database modification | Cloudflare D1 Time Travel is always on, seven-day history on Free | Stop writers, identify pre-incident timestamp, inspect/export current state if authorized, obtain approval before destructive restore, verify archives then restart writers |

`/api/health` reports schedule freshness, Team readiness, eligible/available DARKO
coverage and cache attempt/success timestamps. `idle` means a fresh schedule has no
eligible games, not a successful model refresh. `degraded` requires inspecting
coverage and source ages; a 200 response alone is not a health verdict. This is a
read-only diagnostic endpoint, not an independently scheduled alert service.
GitHub failure notifications and sanitized Worker logs remain the alert channels.

Recovery acceptance: verify the refresh publication step, then `/api/health` and
`/api/today`; confirm model identity, source date, game coverage, and expiry. Never
backfill missed pregame forecasts with postgame information. Preserve fixed Picks
and Archive attribution. UI Team backups affect Today presentation only.

D1 recovery is provider-managed, not a cross-provider backup. A separate full local
SQL export requires explicit approval and must stay outside Git. On November 12,
2026, the approved `.wrangler/recovery-2026-11-12.sql` copy was exported, restricted
to owner access, and restored into an isolated in-memory SQLite database: integrity
check passed and nine tables were restored. It is a one-time local copy, not a
recurring backup. A production restore has not been rehearsed because it overwrites live data.
See [D1 Time Travel](https://developers.cloudflare.com/d1/reference/time-travel/)
and [D1 import/export](https://developers.cloudflare.com/d1/best-practices/import-export-data/).
No new providers, dependencies, paid services, or permanent credentials are added.

### Approved secondary final-score source: Sleeper

The owner approved Sleeper final NBA results on November 12, 2026 as an accepted
backup when ESPN has not supplied a final. This is source policy, not an active
integration: no usable real-game score endpoint has yet been verified. Sleeper's
[documented league matchups](https://docs.sleeper.com/#getting-matchups-in-a-league)
contain fantasy points, not NBA team scores. The checked public routes
`https://api.sleeper.com/schedule/nba/regular/2026` and
`https://api.sleeper.app/v1/schedule/nba/regular/2026` returned 403 and 404 respectively.
Do not treat those routes as implemented or attempt to bypass access controls.

Before enabling this backup, verify a permitted feed with explicit final status,
actual home/away team scores, game date and team identities. Match it uniquely to
an existing game, retain Sleeper provenance and retrieval time, and accept only
completed non-tied basketball scores. Use ESPN first; use Sleeper when its verified
final fills a missing ESPN final. A later ESPN correction should retain provenance
rather than conceal a conflict. Final results grade the original pregame forecast
and feed subsequent game features; they must never rewrite that forecast or fill
in a prediction that was never saved. Coverage completeness checks still apply.


### Moneyline value

Picks of the Day includes a separate, current-day moneyline comparison for both
teams at FanDuel, DraftKings and Caesars. This raw comparison uses DARKO only,
separately from the calibrated paper policy above, and does not place wagers.
`/api/moneylines` is read-only and returns no private rating snapshots.

For American odds, break-even probability is `100 / (odds + 100)` for positive
prices and `abs(odds) / (abs(odds) + 100)` for negative prices. Expected net return
per dollar is `DARKO probability / break-even probability - 1`. Thus 60% at +100
means +$20 expected net profit per $100, while 60% at -150 is break-even. The
calculation uses the offered payout with vig, never a de-vigged price; a model
advantage over a fair market probability alone does not establish positive EV.
Calculations use unrounded probabilities. This is a model estimate, not evidence
that DARKO betting is profitable.

The existing schedule job collects publicly displayed Scoredy moneyline tables
for the three named books. ESPN DraftKings and FanDuel Research remain fallback
sources. Event identities, home/away sides, full-game market and price format
must match before comparison. Snapshot collection times are displayed; they are
not claims that a price is executable or unchanged at the sportsbook. Missing
books remain unavailable instead of borrowing another book's line. Promotions,
taxes, personal limits and bet settlement exceptions are not modeled.

Scoredy and ESPN snapshots expire after ten minutes; FanDuel articles require
both collection and article update within seventy minutes. Schedule freshness,
confirmed venue, DARKO validity and pregame status are independently required.
The browser removes expired comparisons and refreshes when returning from sleep;
saved paper picks remain visible with their original observed prices. Public
source failures retain successful cache payloads with their original timestamps.

### Appearance

The header offers Light, Dark and System. System is the default and follows the
operating system's color scheme, including changes while the page is open. An
explicit choice is saved in browser local storage and shared across same-site
tabs. If storage is blocked, switching still works for the current page. The
small external theme script runs before the stylesheet to avoid a wrong-theme
flash; no inline script or new CSP permission is required.
