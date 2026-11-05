# NBA Match Predictor

A personal NBA pregame predictor built in R, with free ESPN/Sleeper data and a local
Shiny dashboard. The database and models run on your computer. No paid service,
public hosting, account cookies, or prediction API is required.

## Basketball V2 comparison — November 5, 2026

The new comparison **retained the original ridge logistic win model and OLS
total/margin score model**. It did not qualify a more complex replacement.
The seven core candidates shared only 497 development games, below the fixed
500-game minimum; the injury comparison also failed its coverage gate. Those
rules were recorded before fitting and were not relaxed after seeing results.

The added pipeline audits team/player boxes, builds strictly earlier efficiency,
pace, Four Factors, schedule workload, player continuity and three style
interactions, and evaluates timestamped injury/replacement proxies separately.
It covers 3,689 valid team-box games and 3,520 valid player-box games from 3,690
attempted games. Missing boxes and uncertain report identities remain unavailable.
These new basketball features **do not currently change displayed forecasts**.

| Retained specification, retrospective 2025–26 assessment | Result | Coverage |
| --- | ---: | ---: |
| Win log loss | 0.59798 | 1,230 / 1,230 games |
| Win Brier score | 0.20594 | 1,230 / 1,230 games |
| Favored-team accuracy | 68.3% | 1,230 / 1,230 games |
| Expected-score mean absolute error per team | 9.573 points | 1,151 / 1,230 games |

The win figures reuse archived original predictions. The score assessment
reconstructs the original selected specification using training through April 13,
2025; it is not archived live issuance. All three seasons had already been
examined. Neither this replay nor reviewer grades establish future performance.
The app retains actual original model identities and skips unused V2 feature
downloads/calculations when no enriched tier is active.

See [full results](../experiments/BASKETBALL_V2_RESULTS.md), [locked plan](../experiments/BASKETBALL_V2_PLAN.md),
[availability audit](../research/BASKETBALL_V2_AVAILABILITY.md), and the per-game evidence in
`data/basketball_v2_predictions.csv`. The benchmark refuses to overwrite sealed
evidence. Further model changes require a new prospective evaluation plan.

Post-study runtime corrections are separate from those sealed predictions. The
conditional replacement calculator uses a joint role/capacity allocator, because
the archived greedy allocator can reject feasible rotations. Its new assignment
does not change win probabilities or expected scores. The separate prospective
collector fixes the first 1,000 observed scope fixtures at its actual runtime
lock, retains withholding, and independently saves/evaluates first win and score
forecasts for early and final-120-minute horizons. An unobserved horizon is
reported separately from an observed withholding. Model/tier lineage is separate
from stable cohort identity; old ledger rows remain unchanged. Interim metrics
are descriptive until the fixed collection completes. See
[corrections and review history](../experiments/BASKETBALL_V2_CORRECTIONS.md).

## Original frozen pilot

The frozen pilot contains **3,690 regular-season games**, with 1,230 games in
each of 2023–24, 2024–25, and 2025–26. Every season passes event-ID, score,
30-team, and 82-appearances-per-team checks. NBA Cup championship games are
excluded. These are count checks, not independent game-by-game reconciliation.

Seven fixed candidates were compared: constant home-win frequency,
Bradley–Terry, logistic regression, random forest, shallow XGBoost, a tiny
neural network, and an equal logistic/XGBoost blend. Logistic regression was
selected using development validation alone.

| Final 2025–26 test, 1,230 games | Logistic regression | Home-win baseline |
| --- | ---: | ---: |
| Log loss, lower is better | 0.598 | 0.687 |
| Brier score, lower is better | 0.206 | 0.247 |
| Favored-team accuracy | 68.3% | 55.4% |

These are retrospective results, **not a guarantee of future performance**.
See `data/benchmark.json` and `data/benchmark_predictions.csv` for actual
metrics, calibration, uncertainty, and every out-of-sample probability.

## Run locally

Open `nba-match-predictor.Rproj` in RStudio, open `app.R`, and use **Run App**.
Alternatively, double-click `Start Predictor.command` on this Mac.
The browser connects only to your own computer at `127.0.0.1`.

Required packages: shiny, bslib, RSQLite, DBI, httr2, jsonlite, dplyr, ranger,
xgboost, and nnet. Optional `renv` records package versions. Package installation
requires the user's explicit dependency approval; the project never installs
packages automatically. A project-local `.R-library` is supported.

The checked-in selected model is small and ready to load. The app refreshes
schedules and news every 15 minutes while running, with a manual refresh button.
Sleeper's full player catalogue is retrieved at most once per 24 hours, including manual refresh. The
computer must remain running and connected for new data. Failed refreshes
preserve successful snapshots and expose errors; missing current results
withhold new forecasts. Cached schedules and news remain browsable.
Completed current-season wins and losses must reconcile for every team with a
separate ESPN standings endpoint before forecasts are enabled. A shortened
results snapshot cannot erase accepted completed game IDs. Manual refresh
checks every relevant month, including games that finished after a month ended.
Standings reconciliation is a same-provider coverage check, not independent
authentication of every source record.

## What a probability uses

The selected logistic model uses home court, prior results-based team ratings,
recent scoring-margin differences, rest, and back-to-back differences. Ratings
shrink halfway toward average between seasons; recent margins reset. The
parameters, candidates, and selection rule were fixed for this pilot.

The feature rule uses **earlier game dates in America/New_York**. No result
from the target date or later enters its features. Historical completion
timestamps are unavailable: a late-night prior-day game may finish after midnight.
Consequently, these results do not establish a literal midnight forecast cutoff.
Live inference uses source-reported completed prior-day games available at refresh.
Live model coefficients stay fixed between deliberate, evaluated releases;
earlier completed results update the rolling inputs.

Injuries, starters, minutes restrictions, player impact, trades, travel, and news
are **not** predictive inputs. Current injury reports and news are context only.
Missing reports mean unknown. A listed status is not a confirmed starting lineup.
Conflicting status/comment fields are flagged rather than guessed away.
Provider comments can also be general player news, such as contract reporting,
and may not explain the quoted availability status. Neither field confirms who
will play. Player-news links point to provider-supplied news pages, not necessarily
the original article behind a report.

Custom matchups are hypothetical, assume the selected home venue, and are
excluded from the prospective forecast ledger. In-progress, completed,
postponed, Cup championship, and unknown-venue fixtures do not
receive fresh pregame forecasts in the interface.
Known neutral sites suppress home-court advantage using the same model rule as
the historical comparison.

## Evaluation and reproducibility

1. Initial training: 2023–24. Three prespecified expanding validation windows:
   2024–25. Every candidate is scored on the same validation games.
2. Choose the simplest candidate within one paired date-cluster bootstrap
   standard error of the best validation log loss.
3. Freeze the selection in `data/model_selection.json`, then refit candidates
   on the two development seasons and score 2025–26 once under fixed rules.
4. After evaluation, refit only the frozen selected specification on all three
   seasons for deployment. Test performance does not choose or tune the model.

The uncertainty calculation resamples whole game dates. It preserves dependence
within each date, but does not model dependence across consecutive dates. The
historical results are replays of finalized records, not archived live forecasts;
later provider corrections and schedule revisions cannot be reconstructed.

`scripts/benchmark.R` reuses a completed locked experiment after checking its
integrity manifest. Changed inputs or model implementation cause an explicit refusal, rather than silently overwriting
the earlier test. Design a separate future experiment to revise methodology.
`data/model_selection.json` records source/configuration hashes and the Git
working-tree base revision; the exact model source is pinned by its MD5 digest.
The integrity manifest separately identifies the commit containing the original
experiment source and checks current output files without rescoring the holdout.

Run `scripts/verify.R` for parser, leakage, inference, persistence, and artifact
checks. Synthetic records in tests are fixtures only, never benchmark data.
`scripts/fetch_history.R --cached` can audit saved raw monthly snapshots;
without `--cached`, it retrieves source data and preserves prior good history
when the audit fails. Raw caches and the SQLite database stay outside Git.

## Descriptive checks added after the frozen experiment

`data/diagnostics.json` adds Wilson intervals for observed calibration-bin win
rates and an exploratory Elo-only reference using the already fixed rating
settings. They do not recalibrate or reselect the deployed model. Elo was added
after the holdout was inspected and is not a new confirmatory test. In that
reference, holdout Elo log loss is 0.6062 versus logistic 0.5980; the paired
difference interval crosses zero, so this does not establish superiority over
Elo. Wilson intervals assume binomial sampling and do not remove repeated-team
or across-date dependence.

The prospective policy was recorded before the first November 4, 2026 tipoff.
It scores the first coverage-verified, eligible issuance per game/model before
recorded tipoff. Later predictions cannot replace it. Legacy unverified rows
remain in the ledger and are excluded under that outcome-blind rule. Changed
tipoffs, dates, teams, or ambiguous records are reported as exclusions. Pending
games produce no accuracy claim. The evaluator preserves every original row;
only final outcomes produce scores, and scores are separate for each model version.
Known cancellations and postponements are carried into evaluation from saved
schedule snapshots, even when no completed result exists. Final results take
precedence over older schedule states; conflicting finals remain ambiguous.

A separate pregame coverage record counts observed scheduled game/model pairs
with and without saved forecasts, including withholding reasons. It starts after
the original ledger and cannot reconstruct schedules this computer never observed.
Standings coverage checks and monthly results snapshots have separate timestamps.
An attempted six-game independent historical-source audit is documented in
`reviews/methodology/independent-source-audit.md`; access failures left all six unverified.

## Review record

The separate November 5 basketball V2 deliverable was reviewed by five fresh AI
basketball/ML experts using their own rubrics. After the documented runtime
corrections, their unchanged-rubric scores were **93, 94, 93, 95, 91**, averaging
**93.2/100** at application revision `8e6a7ac`. All initial scores, one withdrawn
finding, specific feedback and re-review addenda are preserved in the
[V2 review record](../../reviews/basketball-v2/basketball-v2-review-summary.md). The complete 22-file
verifier and final focused app tests passed; desktop and 375px browser views were
checked. These grades do not establish predictive improvement or future accuracy.

Five independent fresh-context AI expert reviewers initially averaged 82.4/100;
their same-rubric re-review averaged 88.4/100 after reliability improvements.
The user approved proceeding to usability review while retaining those real scores.
Evidence limitations remain; additional interface changes do not prove future accuracy.

Five fresh AI reviewers adopted basketball-fan perspectives and chose their own
usability criteria. Repeated assessments using those unchanged rubrics averaged
81.0, 91.2, 95.6, then **98.0/100**. Final individual scores were **96, 97, 100,
99, 98** for application commit `c9667da`; all rounds are retained in `reviews/`.
The requested target was not disclosed to graders. Later rounds used recorded
visible behavior from separate ungraded browser verifiers and updated screenshots,
with each grader's earlier own live tests distinguished. These are AI artifact
judgments, not a human study, scientific accuracy evidence, or universal perfection.
At that revision, remaining suggestions included desktop comparison-field alignment, clearer
labelling of unrelated player-news comments, and an optional compact slate overview.

The final verification suite passed parser, chronological-feature, inference,
cache, coverage, artifact-integrity, prospective-scoring and Shiny-flow checks.
Browser checks covered date rejection/retention/recovery, team filtering, source
links and report caveats, saved-record/audit disclosure, keyboard tabs and settled
last-game report navigation. A 375px viewport showed no document overflow.
Real-phone and full screen-reader journeys were not performed. In the restricted
test process, R emitted a non-blocking Sass cache-write warning; the suite exited
successfully and the dashboard rendered.

A later panel of five fresh AI appearance critics retained their own original
rubrics throughout eight rounds. The final average reached **95.0/100**, with
scores **95, 97, 95, 95, 93** for application commit `b26c9c0`. The threshold was
not disclosed to graders. The resulting sports-editorial scorecards, source-color
team badges, clearer report typography and compact comparison layout preserve the
frozen statistical evidence. See the [appearance review](../../reviews/appearance/appearance-summary.md)
for every round, specific sports-page references, scope and remaining limitations.
These are subjective AI assessments, not a human study or prediction-quality score.

## Project files

- `R/data.R`: source retrieval and normalization.
- `R/model.R`: pregame features, fixed candidates, selection, and inference.
- `R/store.R`: local SQLite feed cache and prospective forecast ledger.
- `app.R`, `www/styles.css`: local interface.
- `docs/product/PRODUCT.md`, `docs/product/DESIGN.md`: requirements and interface decisions.
- `data/source_audit.json`: source coverage checks and limitations.

Sources: [ESPN scoreboard](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard),
[news](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/news), and
[injuries](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/injuries).
Team logos use provider-supplied URLs from the public
[team catalogue](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/teams?limit=100),
cached daily and refreshed manually with the other feeds. Missing images retain
a readable abbreviation fallback; logo failures do not block forecasts.

Each forecast's **Why this estimate** disclosure shows the strongest signals
supporting either team. For the saved logistic model, these are calculated from
its actual scaled inputs and fitted coefficients, and displayed only if their
sum reconstructs the shown probability. They are model signals, not causal claims.
Raw inputs and definitions remain under **See all inputs**. A separate experimental
score preview now uses two OLS regressions for total and margin. It was selected
from ten fixed candidates on 1,152 eligible development games: 9.308 points/team
MAE versus 9.459 for recent scoring averages, with 78 early-season games withheld.
This modest development gain is not independent confirmation or a validated score
release. No simulated score distribution or score ranges are supplied. See
[SCORE_EXPERIMENT.md](../experiments/SCORE_EXPERIMENT.md) for every candidate and window.

[SCORE_MODEL_PLAN.md](../experiments/SCORE_MODEL_PLAN.md) records the separate future evaluation
roadmap and unresolved confirmatory release/sample-size decisions. The point-model
comparison design is in `data/score_design.json`; the future cohort is not frozen.

[MODEL_GUIDE.md](MODEL_GUIDE.md) explains the actual saved ridge-logistic predictor,
its Elo-style input, and the experimental total/margin linear regressions for scores.
Live in-game probabilities are shelved. [PRODUCT.md](../product/PRODUCT.md#shelved-work-and-injury-feed-readiness)
records the source contract for availability feeds. Sleeper is connected through
its public NBA catalogue; Real is not connected. Injuries remain display-only
context for the frozen win model. Sleeper's exact status is retained, missing
status means unknown, and its news-update field is not an injury publication time.
Successful normalized snapshots are archived in the local database for future
as-observed evaluation; they do not reconstruct historical injury reports.

Players also offers **Explore replacement minutes**, a separate conditional
experiment for a selected upcoming game. Its fixed ridge pilot uses 388 valid
ESPN game boxes and 526 player effects. It reallocates reported absentees' recent
minutes to role-compatible teammates, conserves 240 minutes and shows the
estimated strength change relative to the recent rotation when supported.
Unknown effects, trades, ambiguous identities, stale snapshots and missing
history withhold numerical effects; inferred minutes can still be shown where
possible. This is not RAPM, a confirmed lineup, a causal injury estimate, or an
adjustment to the main probability/score. See [ROTATION_EXPERIMENT.md](../experiments/ROTATION_EXPERIMENT.md).

[BASKETBALL_RESEARCH.md](../research/BASKETBALL_RESEARCH.md) surveys predictive player-impact
methods and prioritizes future efficiency, pace, four-factor and rotation inputs.
Matchup/style interactions remain research only.

These public endpoints are undocumented and can change. Public accessibility
does not establish a redistribution license. This project is a personal local
prototype; it links to original articles and does not copy full stories.
