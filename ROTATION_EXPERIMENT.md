# Experimental rotation calculator

This separate calculator estimates conditional margin changes from game-level player-minute associations. It does not change the primary win or score model, use historical injuries, convert effects to Elo, or claim causal injury impact.

## Recorded design and observed coverage

Design recorded before fitting: 2026-11-05T04:46:35.672925+00:00. The fixed pilot requested the last 400 completed 2025–26 regular-season games in the existing history (2026-02-20 through 2026-04-12).
Retrieved/validated: 388 of 400 games; 12 failures. Raw responses remain ignored in data/cache. At most two public ESPN requests ran concurrently; no account, cookies, paid source or dependency was used.
Player minutes are rounded by ESPN. Final/OT status determines expected team minutes; rows must reconcile within a rounding tolerance. Raw minutes are retained, then each team-game is normalized to 240 regulation player-minutes. This does not identify exact possession exposure.

The nominal first 300 games lose 3 same-date boundary games and 10 invalid boxes: 300 − 3 − 10 = 287 diagnostic fit games through 2026-03-30. The nominal final 100 begin 2026-03-31. The diagnostic fit never receives games on or after that date.
One fixed ridge penalty of 100 minimizes summed game-margin squared error plus 100 times squared player coefficients; venue is unpenalized. Features are signed player minutes / team total minutes × 5, with no other scaling and no penalty search. The player universe is fitted on training only. Effects are margin points per 48 normalized minutes, not points per 100 possessions.

## Exploratory diagnostics

The baseline is the diagnostic training mean home margin. Comparisons use the same eligible games within each row. Lower errors are better. Missing prior history and unseen positive-minute players withhold predictions; excluded rows and per-game diagnostic predictions are recorded in data/rotation_benchmark.json.

| Diagnostic | Games | MAE | Baseline MAE | RMSE | Baseline RMSE |
| --- | ---: | ---: | ---: | ---: | ---: |
| Prior-five-game predicted minutes | 53 | 13.785 | 15.339 | 16.407 | 17.979 |
| Actual minutes: conditional oracle only | 51 | 13.118 | 14.591 | 15.465 | 16.908 |

Prior-minute predictions use only five strictly earlier New York game dates in the same season. Each player's average includes zeros when absent; the prior observed player set is used without the target game's actual roster. Actual target participation, starters and minutes are never used in that diagnostic. Prior observed rosters can themselves be stale after transactions; this is a limitation, not a reconstructed historical availability feed.

After diagnostics the identical fixed model was refitted on 388 valid pilot games through 2026-04-12, with 526 fitted player IDs. That artifact is the calculator input, not the diagnostic fit.

## Conditional replacement calculation

The baseline is a complete 240-minute rotation from five earlier same-season team games matched to a supplied current ESPN roster. A roster mismatch, missing box, unknown player effect, player whose team differs from the impact fit, ambiguous name/team match, stale source snapshot, unknown report time outside explicit conditional mode, or incomplete replacement capacity withholds the automatic numeric result.
Only uniquely normalized exact name + team matches connect a provider row to an ESPN roster ID; provenance is retained. This is a name-based mapping, not a provider-verified ID crosswalk. Out/IR rows are zero-minute conditional assumptions. Uncertain statuses require an explicit 'if all uncertain players play' scenario, with no invented participation probability. Unlisted players are also conditional availability assumptions, never confirmed healthy.
Vacated minutes are allocated to teammates sharing an observed G/F/C role, weighted by their prior-five-game minutes, with iterative 48-minute caps. No unobserved zero-minute player is invented as a replacement. The output lists each inferred recipient and minutes. This is a transparent heuristic, not a confirmed coaching rotation.
For complete rotations the team delta is sum((projected minutes − baseline minutes) × effect / 48). Both rotations sum to 240; unchanged pre-existing absences contribute zero and equal-effect replacements produce zero. The delta is relative to the observed baseline to reduce double counting of existing absences. It is not added to the primary team's rating or forecast.

## Limitations and sources

400 late-season games are a bounded feasibility pilot, with strongly correlated teammates and endogenous minutes affected by game state, foul trouble and coaching. Ridge shrinkage stabilizes a solution; it does not make player effects causal or individually reliable. Rookie, traded and absent players can be unsupported. The model is an experimental association and its sparse, selected diagnostic cohort is not evidence of general pregame accuracy or injury prediction. Existing 2025–26 outcomes were already inspected; this is exploratory development, never a new untouched final test.
Source route: [ESPN public undocumented summary](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401584689). HTTP access establishes feasibility, not a documented API/SLA, complete archive or broad reuse license. Successful caches are preserved on failures. No access bypass is used.
The statistical principle is informed by [Sill's original regularized adjusted-plus-minus paper](https://supermariogiacomazzo.github.io/STOR538_WEBSITE/Articles/Basketball/Basketball_Sill.pdf). That paper uses substitution stints and realized deployment; it does not validate this coarser game-level estimator or the replacement heuristic.
DARKO has free public ratings and a CSV control, but its [terms](https://www.darko.app/assistant-terms) say chart reuse does not grant a separate bulk-dataset license. Whether a small current-table snapshot counts as bulk is unspecified, not an explicit ban on personal reading. No DARKO values, paid EPM values or obsolete RAPTOR values are used here.
read_rotation_model() checks saved-model MD5 against the benchmark, requires matching source/design/pilot-script/history identity manifests, and checks artifact kind, units, version and training coverage before exposing player effects. These checks detect accidental changes and stale artifacts; they are not signed security guarantees. Reproduction from existing caches uses Rscript scripts/rotation_pilot.R; adding --fetch permits bounded missing-box retrieval, sequentially, with no new dependency. Existing jsonlite and httr2 packages are loaded from .R-library.
Current Sleeper statuses do not have verified injury report times in the checked catalogue; retrieval/news update times are not substituted. Automatic report-timed mode withholds these rows. An explicit conditional_snapshot scenario may instead assume a cached reported absence holds, only when its source retrieval is no more than 24 hours old, with publication time still shown as unknown. This is an outcome-independent contract clarification recorded in data/rotation_design.json; all identity, history, effect and replacement checks still apply.
