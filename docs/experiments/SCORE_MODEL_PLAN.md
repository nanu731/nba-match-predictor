# Separate score-model evaluation plan

**Roadmap v0.3 — November 4, 2026, America/New_York. Future confirmation not frozen.**

The original proposal below remains the roadmap for a validated release.
Following the user's request for a working draft, point-model comparison was
specified in `data/score_design.json` and completed in [SCORE_EXPERIMENT.md](SCORE_EXPERIMENT.md).
OLS now supplies an **experimental preview**, not a validated release. Its modest
development improvement does not meet the proposed 0.5-point useful-improvement
target below, and no future confirmation or score distribution is claimed.
Unresolved future numerical targets remain design choices, not measured results.

## Question and boundaries

Can a small model provide useful expected final points and honest uncertainty
beyond simple scoring averages, using consistently available pregame information?

Predict recorded final points, including overtime. Derive total and home-minus-away
margin from the same score pair. Final points alone cannot identify regulation
scoring or the overtime process. An expected score is an average, not necessarily
the most likely exact score; rounded averages can tie even though a completed game cannot.

Preserve the current classifier, selection lock, historical report and manifest.
The 3,690 historical games and examined 2025–26 test are exploratory material for
this new question, not fresh confirmation. Injuries, lineups, news, player impact
and possession-based pace are excluded from v1. Live in-game probabilities are
shelved at the user's request; no live model or recorder is part of this plan.
Additional injury-feed readiness is recorded in [PRODUCT.md](../product/PRODUCT.md).

## Proposed small experiment

Initial read-only structural preflight on November 4: `data/history.csv` has 3,690
unique game IDs, no missing point pairs and no tied recorded finals; 12 rows have
neutral-site flags. It has no overtime, period or regulation-score columns. The
proposed five-earlier-current-season-game rule retains 3,452 historical fixtures
and withholds 238, with same-day games excluded from the counts. These are data
availability checks, not accuracy results, independent source reconciliation or
proof of historical as-of timing. No model was fitted for these checks.

The initial proposal favored ordinary least-squares regression. The subsequent
bounded comparison also tested ridge, Poisson, Gamma, forest, boosting, a small
neural network and a fixed blend, using existing packages and no tuning grid.
OLS was selected; the original classifier and its experiment remain unchanged.

| Method | Construction |
| --- | --- |
| Baseline A | Training-period league-average home/away points, with a predeclared neutral-site rule. |
| Baseline B | Equal combination of a team's recent points scored and its opponent's recent points allowed; venue adjustment estimated on training only. |
| Candidate | Separate total and margin regressions; home points = (total + margin)/2, away points = (total - margin)/2. |

Propose one symmetric predictor plus intercept for total: the average of both
teams' recent combined game totals. Propose existing rating, recent-margin, rest
and back-to-back differences plus signed venue advantage for margin. Swapping
perspectives must preserve total and negate margin; neutral sites have no home boost.

Ordinary least squares learns weights that minimize squared differences between
predicted and actual totals/margins on training games. It predicts numerical
points; the deployed logistic regression instead learns from win/loss outcomes.
The score weights must be learned separately, not copied from the classifier.
Training weighting and exact formulas are still design-freeze decisions. See
[MODEL_GUIDE.md](../guides/MODEL_GUIDE.md) for the plain-language algorithm explanation.

Propose a previous-10-game current-season window and a minimum five earlier
current-season games per team. Report the resulting early-season withholding.
Exact formulas, season boundaries, missing-history and singular-fit behavior must
be executable and fixed before fitting. Document a measured failure before adding complexity.

## Data and issuance contract

- Inputs use completed games on strictly earlier New York game dates. No same-day
  or future results. Training transforms use training rows only.
- Historical completion/arrival timestamps are unavailable; replay is retrospective,
  not proof of literal as-of availability. Preserve correction/coverage limitations.
- The prospective record is the first successful coverage-verified estimate per
  event/model on its game date before observed tipoff, under frozen eligibility rules.
  Hypotheticals, postseason and Cup finals do not count.
- Compare every method on the same snapshot and eligible games. Save game/team IDs,
  issue and tipoff times, source observation/retrieval times, cutoff, input/config/model
  hashes, points, ranges and withholding reasons in separate score-experiment records.
- Count every observed fixture, including unavailable predictions. Preserve failures,
  cancellations, changed schedules and pending outcomes; never select a later better forecast.
- Keep coefficients fixed through the future test. Rolling inputs update only by
  frozen rules. The original classifier is neither retrained nor overwritten.

## Two freezes, then one future evaluation

1. **Data preflight:** audit IDs, final scores, seasons, venue/neutral flags,
   regular-season scope, missingness, overtime meaning and prior-date feature construction.
2. **Design freeze:** commit exact candidates/baselines, features, chronological
   windows, selection rule, metrics, failure policy and seeds. Resolve the TODOs below first.
3. **Exploratory development:** use 2023–24 training and the three expanding
   2024–25 windows recorded in `data/benchmark.json`. Score methods on identical games.
   These windows and any examined 2025–26 analysis are not an untouched new test.
4. **Prospective freeze:** select one specification using development only, fix its
   fitted model/refit policy, cohort selection rule and exact real-game count N.
   Record actual UTC lock time and code/data/config/model identities. Only subsequently
   issued forecasts can enter the new confirmatory cohort; no start date is claimed yet.
   Propose the first N consecutive observed fixtures in the declared basketball/date
   scope, counting withheld issuances rather than collecting N successful forecasts.
   Report downtime/unobserved-game limitations; do not claim complete league coverage.
5. **One future evaluation:** evaluate at the declared cohort end. No outcome-driven
   retuning, repeated peeking, optional stopping or threshold changes. Operational failures
   may be inspected without tuning to outcome errors. Inconclusive evidence means no release;
   a revised model needs a new version and new future evaluation.

## Measures and proposed release gates

Primary point measure: mean per-team absolute error averaged per game. Also report
home/away, total and margin error and bias. Compare paired losses on the same games,
resampling whole dates or contiguous date blocks. Repeated teams and serial
dependence limit independent-game confidence calculations.

| Gate | Proposal before showing scores |
| --- | --- |
| Point value | Beat the stronger baseline; paired 95% difference interval below zero. Proposed useful improvement target: at least 0.5 points per team on average. |
| Ranges | Evaluate 80% predictive ranges for team points, total and margin: coverage, width and interval/probabilistic score. Coverage alone can reward excessively wide ranges. |
| Distribution | If simulating, check joint behavior and score-derived win chances; CRPS for total/margin plus a declared joint-distribution check supplement point error. |
| Coherence | Fix discrepancy limits and which prediction is authoritative before future testing. Do not bend simulated scores merely to match the frozen classifier. |
| Coverage | Publish issued/withheld counts against every observed fixture, including early-season and source exclusions. Fix minimum acceptable coverage in advance. |
| Reliability | Invalid/stale required data, unsupported venues or post-tipoff requests withhold estimates. Expected points must be finite/nonnegative; record invalid outputs rather than silently clipping them. |

Choose N from development-only paired-error variability and date-block precision
estimates before the prospective lock. A planning range of 500–1,000 future games
is **not a power calculation**. Propose targeting a 95% primary-difference interval
half-width no greater than 0.5 points per team. If more games are needed, fix that
larger cohort before starting or declare the intended test insufficient; never
extend collection until significance appears. Exact N remains unresolved.

## Simulations come second

Compute expected points analytically when possible. If ranges require a distribution,
develop it from chronological out-of-fold residuals, not optimistic in-sample errors.
Paired total/margin residual resampling is a candidate, not proof of realistic
conditional dependence. Check spread/dependence across seasons, scoring levels
and mismatches before fixing a distribution.

Specify nonnegative/integer support, total-margin parity, and treatment of simulated
ties before fitting. Do not silently discard draws or invent an overtime mechanism.
About 40,000 independent draws give worst-case simulated win-frequency sampling
error near +/-0.5 percentage points at 95% confidence, not forecast accuracy.
Mean points and range endpoints need their own numerical tolerances and repeated-seed checks.

## Freeze blockers and next actions

- `TODO_DATA_PREFLIGHT`: score/venue/eligibility and historical-timing audit.
- `TODO_EXACT_SPEC`: hand-check all candidate/baseline formulas, windows, neutral
  symmetry, missingness, singular fits and selection rule on development only.
- `TODO_DISTRIBUTION_SPEC`: specify ranges, joint support and numerical stability tolerances.
- `TODO_RELEASE_THRESHOLDS`: finalize interval, coherence and coverage tolerances;
  confirm the proposed useful-improvement target before seeing future errors.
- `TODO_PROSPECTIVE_N`: estimate development-only precision; fix N and cohort-end rule.
- `TODO_LOCK`: record separate artifact identities and actual lock time.

Current state: point-model specification and exploratory comparison are complete.
Expected points can be previewed with an experimental label. Scheduled issuances
retain unrounded score outputs and their model identity inside the existing
forecast input record; hypothetical comparisons are not saved. This is not yet
a locked score-cohort evaluation. Simulations, ranges, exact prospective cohort,
confirmatory release gates and live in-game prediction remain unimplemented.

Method reference: [Forecasting: Principles and Practice](https://otexts.com/fpp3/toolbox.html).
