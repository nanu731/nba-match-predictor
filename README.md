# NBA Match Predictor

An NBA pregame predictor with a [public web app](https://nbapredictions.happybuddha1008.workers.dev)
and a local **R, Shiny, and SQLite** reference. Browse schedules, compare win
probabilities and projected scores, and inspect sourced player reports and news.

The public version runs on Cloudflare Workers and D1 Free. The R app also runs
locally. Both use free public feeds; no paid prediction API or account cookies.
See [launch verification and limits](docs/guides/LAUNCH.md).

![NBA Match Predictor dashboard](docs/images/predictor-desktop.jpg)

*Recorded dashboard example, November 5, 2026. The image is not a current forecast.*

## Start here

| I want to… | Read or open |
| --- | --- |
| Open the public predictor | [NBA Match Predictor](https://nbapredictions.happybuddha1008.workers.dev) |
| Run the dashboard | [Local setup](#run-locally) |
| Prepare public hosting | [Launch status](docs/guides/LAUNCH.md), [Cloudflare app](cloudflare/README.md) |
| Understand the active algorithms | [Model guide](docs/guides/MODEL_GUIDE.md) |
| Find the side that covers a posted spread | [Today’s spreads](https://nbapredictions.happybuddha1008.workers.dev/#spread), [model and backtest](docs/experiments/SPREAD_COVER.md) |
| Try the separate spread research draft | [Local calculator, backtests and limits](docs/experiments/SPREAD_DRAFT.md) |
| See the latest comparison | [Basketball V2 results](docs/experiments/BASKETBALL_V2_RESULTS.md) |
| Find a source file or script | [Repository map](#repository-map) |
| Explore research and earlier experiments | [Documentation index](docs/README.md) |
| Inspect live evaluation definitions | [Saved-forecast evaluation](docs/product/EVALUATION.md) |
| Inspect independent AI feedback | [Review index](reviews/README.md) |
| Read the complete implementation history | [Detailed project history](docs/guides/PROJECT_HISTORY.md) |

## Run locally

1. Use the R packages recorded in [renv.lock](renv.lock). The project supports an
   existing project-local `.R-library` and never installs packages automatically.
2. Open [nba-match-predictor.Rproj](nba-match-predictor.Rproj) in RStudio, open
   [app.R](app.R), and select **Run App**. On this Mac, you can also double-click
   [Start Predictor.command](Start%20Predictor.command).
3. Keep the app running and the computer connected for feed updates. The server
   listens only on `127.0.0.1`; cached data remains available when feeds fail.

Schedules and news are checked every 15 minutes while running. Sleeper's player
catalogue is checked at most daily, including manual refresh. Missing reports
mean unknown, and a reported status does not confirm a starting lineup.

## Current model and evidence

The active win model is **ridge logistic regression** using prior team ratings,
recent scoring margins, venue, rest, and back-to-back differences. Experimental
points come from **two ordinary least-squares regressions** for total and margin.

The separate basketball V2 comparison implemented efficiency, pace, Four Factors,
workload, player history, style interactions, and timestamped injury proxies.
It **retained the original models**: the seven-way common development sample had
497 games against the fixed 500 minimum, and the injury tier also failed its
coverage requirement. Those rules were not relaxed after seeing results.

| Retrospective 2025–26 measure | Result | Games |
| --- | ---: | ---: |
| Win log loss | 0.59798 | 1,230 |
| Win Brier score | 0.20594 | 1,230 |
| Favored-team accuracy | 68.3% | 1,230 |
| Expected-score absolute error per team | 9.573 points | 1,151 |

Win figures reuse archived original predictions. The score assessment reconstructs
its original specification using development training only; it is not archived
live issuance. All three historical seasons had already been examined. These
results and the [AI reviews](reviews/basketball-v2/basketball-v2-review-summary.md)
do not establish future accuracy.

The working app separately records first win and score forecasts in a fixed
1,000-fixture prospective cohort, preserving withholding and model/source lineage.
The corrected joint replacement-minute calculator is a conditional scenario;
it does not change either active predictor. See the
[post-study corrections](docs/experiments/BASKETBALL_V2_CORRECTIONS.md).

## Repository map

```text
nba-match-predictor/
├── app.R                    # Shiny entry point
├── R/                       # Data, models, storage, and evaluation
├── scripts/                 # Fetching, verification, and archived study drivers
├── tests/                   # Offline regression and integration checks
├── data/                    # Versioned datasets and frozen model evidence
├── www/                     # Dashboard styles
├── docs/
│   ├── guides/              # Model explanation and implementation history
│   ├── product/             # Requirements and visual design
│   ├── research/            # Basketball inputs and availability-source audit
│   ├── experiments/         # Locked plans, results, and corrections
│   └── images/              # Documentation screenshots
└── reviews/
    ├── basketball-v2/       # Latest technical expert reviews
    ├── methodology/         # Original methodology and source audits
    ├── usability/           # Basketball-fan usability rounds
    └── appearance/          # Sports-page design reviews
```

Each main working directory has a focused index:
[R modules](R/README.md), [scripts](scripts/README.md),
[data and artifacts](data/README.md), and [tests](tests/README.md).
Code and frozen evidence keep their original paths so the recorded integrity
checks remain valid. Historical citations in review records refer to the revision
that was evaluated; current document locations are listed in the indexes.

## Verify

Run from the project root:

```r
source("scripts/verify.R")
```

The suite checks parsing, chronological inputs, inference, persistence, source
failure behavior, Shiny flows, and frozen artifact identities. It does not install
packages or refresh remote feeds. The command-line equivalent is
`Rscript scripts/verify.R`.

Historical benchmark drivers are preserved for provenance; they are not routine
update commands. See [script purposes and restrictions](scripts/README.md).

## Data and scope

ESPN supplies schedules, results, team metadata, and attributed news links;
Sleeper supplies reported player statuses. The historical availability experiment
uses an audited official-derived archive. Source timestamps, missing coverage,
and limitations are recorded alongside the evidence.

Raw caches, the local SQLite database, installed packages, and preserved local
backups stay outside Git. Live in-game probability is shelved. No exact-score
probability, validated score range, confirmed lineup, or betting-edge claim is
provided. Public endpoint availability and usage terms can change; source access
does not establish a redistribution license.

Security controls and reporting limitations are documented in [security.md](security.md).
