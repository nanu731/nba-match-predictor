# Independent basketball and forecast-validation review 4

Reviewed revision: `a4d4b412b0408b34651119d8fb5213cccd0e0081` (`a4d4b41`). Review date: November 5, 2026. I chose the criteria below independently and did not read the other expert review files. This score assesses the complete local research application and evidence, not future NBA forecast accuracy.

**Grade: 87/100.** The retrospective comparison is unusually careful about refusing an unsupported promotion. The retained original forecasts are the appropriate outcome of this experiment. Two defects in prospective coverage recording and a reproducible limitation in the conditional replacement allocator prevent a higher completeness grade.

## Independently chosen rubric

| Criterion | Weight | Awarded | Reason |
| --- | ---: | ---: | --- |
| Basketball input definitions and feature construction | 20 | 19 | Sound count aggregation, paired estimated possessions, overtime normalization, opponent centering and explicit proxy labels; some documentation disagrees about the three-point interaction. |
| Availability, identity, roles and replacement semantics | 15 | 12 | Strong time/identity/missingness gates and conserved minutes; greedy allocation can falsely reject a feasible rotation, and dated active membership remains unresolved. |
| Chronology, leakage control and artifact reproducibility | 20 | 19 | Strict earlier-date replay, training-only transforms, sealed identities and cutoff checks; historical source arrival/completion timestamps are not verified. |
| Matched validation, selection discipline and uncertainty | 20 | 18 | Correctly retains references at 497 versus the fixed 500 gate; reports matched differences and uncertainty honestly. Previously examined seasons and incomplete prospective coverage machinery limit validation completeness. |
| Probability and expected-score interpretation | 10 | 9 | Separate proper win metrics and score errors, symmetry, calibration counts and explicit disagreement/experimental-score labels; no validated score distribution or future calibration evidence. |
| Operational reliability, evidence recording and communication | 15 | 10 | Clear fallback/status UI, cache-preserving paths and strong integrity checks; the actual app-to-store coverage boundary incorrectly records successful forecasts as unavailable and does not assign one stable denominator identity before inference. |
| **Total** | **100** | **87** | |

## What I inspected and verified

I inspected the locked V2 design/plan, results, feature and injury dictionaries, source/availability documentation, feature/injury/model/live implementations, benchmark script, original win/score implementations, application integration, store/evaluation code and relevant tests. I viewed both supplied desktop/mobile screenshots. The coordinating agent's browser record, `reviews/basketball-v2-browser-evidence.md`, is supplied observation, not my own browser session. It reports a working loopback app, loaded team logos, expanded Guide metrics, no mobile overflow and 19 passing test files; I did not independently repeat that full suite or browser interaction.

My own offline checks:

- Ran `tests/test_basketball_features.R`, `tests/test_historical_availability.R` and `tests/test_basketball_injury_features.R`; all completed successfully. These cover hand arithmetic, lagging/future perturbations, missing boxes, same-date handling, checkpoint equivalence, report timing/identity and conditional rotations. No experimental models were fitted or historical assessments rerun.
- Loaded the actual V2 artifact through `load_basketball_model()`: both selected targets are `frozen_reference`, with zero enriched core fits and zero injury fits. The required artifact/source/config/evidence checks passed.
- Independently read the saved CSV and recomputed assessment win log loss **0.5979830301090243** on **1,230/1,230** games and score per-team MAE **9.573065843210973** on **1,151/1,230** games. Both targets independently have **497** common eligible development games. All **24,600** prediction identity rows are unique; model/prediction/ablation SHA-256 values match the benchmark.
- Reproduced the coverage-call defect in a temporary SQLite database using the app's exact unnamed-scalar argument pattern: a supplied `TRUE`/`issued` became `had_forecast=0`, `reason=forecast_unavailable`.
- Reproduced the allocator's ID-order sensitivity using a synthetic, exactly conserved 240-minute rotation. These synthetic examples establish software behavior, not NBA performance.

## Strengths

The basketball arithmetic is defensible for a free box-score model. `R/basketball_features.R:98–132` distinguishes estimated possessions and per-48 pace from offensive/defensive efficiency, uses opportunity denominators for rebounding, and aggregates counts before division. `R/basketball_features.R:135–169,325–393` uses earlier-only league/team priors and freezes each past game's opponent adjustment before its outcome is applied. Missing indexed boxes are not quietly replaced with older valid games. Player continuity and usage/assist concentration are described as lagged proxies rather than official usage, target lineups or player impact.

The experiment does not turn a near-miss coverage threshold into a success. `R/basketball_model.R:244–285` keeps the fixed common-cohort gate, excludes incomplete predictions and separates simplicity from practical-gain/window gates. `BASKETBALL_V2_RESULTS.md:36–44` explicitly explains why the fundamentals candidate's lower own-cohort log loss is misleading, distinguishes injury eligibility from issued pairs, and separately labels reconstructed score evidence. No enriched result is claimed for the final assessment. The documented twelve infeasible ablations are honest consequences of retaining the reference, not missing positive evidence to be filled in.

The injury path correctly separates report issue time, retrieval time, publisher IDs and earlier ESPN identity evidence. It handles Eastern-naive timestamps, refuses target-game identity repair, and treats unavailable reports as unavailable (`R/historical_availability.R:30–47,88–109,125–194`). Minute conservation and continued-absence handling are valuable safeguards. The five-game scoring-rate delta is explicitly conditional and is not presented as causal NBA player value.

The displayed score and probability are allowed to disagree. The screenshots make team identities, probabilities and retained-model status readable at both sizes; expected scores are marked experimental. Artifact loading checks the serialized model, configuration, original inputs and saved prediction/ablation identities (`R/basketball_model.R:288–318`), and the no-fit live path avoids unnecessary enriched-source work (`R/basketball_live.R:45–47`).

## Concrete findings and fixes

### 1. High: successful forecasts are recorded as unavailable in the prospective denominator

**Evidence:** `app.R:878–879` passes `issued` and `reasons` after `unname()`. `R/store.R:230–232` then indexes those arguments by the character game ID. An unnamed scalar has no such name: its lookup produces `NA`, `isTRUE()` becomes false, and the reason falls back to `forecast_unavailable`. This affects the real integration path even when `save_prediction()` succeeded at `app.R:864–876`.

**Consequence:** the Guide's observed scheduled-game counts can classify successfully issued forecasts as withheld. First-issuance probabilities remain saved, but the denominator evidence needed to interpret prospective coverage is wrong. The supplied passing suite does not establish correctness of this boundary.

**Fix:** preserve the game-ID names when passing the two vectors, or explicitly make and validate scalar semantics in `record_schedule_coverage()`. Add one integration check through the actual app call into a temporary database: an issued fixture must have `had_forecast=1` and reason `issued`; a genuinely withheld fixture must retain its actual reason. Do not rewrite old evidence silently; record the affected coverage period and any recoverable reconstruction separately.

### 2. Medium: denominator identity changes depending on whether inference succeeds

**Evidence:** `app.R:850–852` initially assigns a V2 identity containing `unavailable`, without the forecast horizon. Only successful inference replaces it with `result$model_id` at line 863. Successful retained-reference identities include method, tier, horizon and actual original identity (`app.R:135–141`). `R/store.R:235–239` keys coverage by `(game_id, model_id)`.

**Consequence:** one event that is first withheld and later issued can leave an unavailable-model denominator row plus a separate issued-model row. It is then unclear which withheld fixtures belong to the same version/horizon pipeline being scored. Aggregate game/model counts can duplicate an event beyond the deliberately separate early/final-120-minute cohorts. This is separate from the unnamed-vector bug.

**Fix:** choose a stable intended experiment/target/horizon/artifact coverage identity before attempting inference and use it for both issuance and withholding. Preserve the actual core/injury/frozen source identity as additional forecast metadata. Check a withheld-to-issued retry and an early-to-final120 transition: one denominator row per intended event/version/horizon, with first issuance preserved. The current code is not yet sufficient for the design's first-1,000 observed-fixture claim (`BASKETBALL_V2_RESULTS.md:52`).

### 3. Medium, inactive tier: feasible replacement capacity can be rejected solely because of player-ID order

**Evidence:** the rotation is sorted by player ID at `R/basketball_injury_features.R:74`; missing players are processed sequentially at lines 100–114. A flexible G/F absence can consume the remaining guard capacity before a guard-only absence is processed.

**Reproduction:** two out players, G/F and G, each have 24 reference minutes; available G and F each have 24; three C players each have 48. Reference total is 240. A feasible assignment gives the missing G/F's 24 minutes to F and the missing G's 24 to G, reaching 48 each. Processing G/F first instead gives 12 minutes to each recipient, then exhausts the guard's capacity and reports `Insufficient prior-positive same-role replacement capacity`. Swapping only the two out-player identifiers so G is processed first makes the same basketball scenario ready.

**Consequence:** optional-tier eligibility and resulting proxies can depend on arbitrary identifier ordering rather than basketball capacity. This does not alter the currently deployed references because injury promotion failed.

**Fix:** before any future injury promotion, use a simultaneous capacity-aware assignment, or a declared allocation policy with a separate feasibility check and a precise reason distinguishing greedy-policy failure from genuine absence of capacity. Include the flexible-role/scarce-role fixture above. Because the present heuristic is sealed in the dictionary, preserve the current evidence and label any prediction-changing correction as a new method; do not rerun selection on the same outcomes and call it fresh validation.

### 4. Low: the written three-point interaction recommendation and implemented feature differ

**Evidence:** `BASKETBALL_V2_AVAILABILITY.md:81` recommends centered three-point attempt share against opponent three-point **attempt allowance**. The actual sealed dictionary at `data/basketball_feature_dictionary.json:87–88,128–131` and code at `R/basketball_features.R:404–413` use the uncentered product of own attempt share and opponent three-point **accuracy allowed**. Standardizing the completed feature is not the same as centering its two component rates before multiplication.

**Fix:** align the explanatory document with the feature that was actually tested, explicitly calling it an accuracy-allowance interaction. Preserve the locked implementation and results. Any attempt-allowance/centered alternative belongs in a separately frozen future experiment, not a post-results correction masquerading as the same model.

## Remaining external-evidence limits

- All three historical seasons were already examined. Honest chronological replay and paired weekly intervals cannot restore an untouched holdout. The measured fundamentals score difference is small and uncertain; it is not evidence that the new basketball inputs improve future forecasts.
- Reports and boxes were fetched retrospectively. Five official-PDF reconciliations establish bounded agreement, not universal cell-level correctness or original publication availability. Earlier game dates are not verified midnight completion times. I performed no source downloads or independent external reconciliation.
- Current dated roster membership, expected rotations, uncertain-player participation and net player value remain unresolved. The dictionary explicitly acknowledges this (`data/basketball_injury_dictionary.json:35–38`). A traded/departed player can remain in the five-game reference; unlisted/uncertain replacements are scenario assumptions. Minute conservation does not resolve those basketball uncertainties.
- Calendar-week resampling is a sensible local dependence allowance, but it does not eliminate repeated-team, season-regime or model-selection uncertainty. Wilson calibration-bin intervals use an independence approximation; the application appropriately says so. No validated per-game score range, joint score distribution or betting-edge claim is supported.
- There is no completed, genuinely prospective V2 cohort. The proposed 1,000-fixture evaluation requires corrected coverage identities/recording and a clearly saved lock/ordered denominator before it can produce interpretable coverage and performance evidence. Screenshots and reviewer grades cannot supply that evidence.

No code, data, model, threshold or dependency was changed for this review. Only this review file was written; no commit was made.

## Appended correction: finding 1 withdrawn

Correction date: November 5, 2026. The coordinating agent challenged my reading of the caller, and I re-inspected `git show a4d4b41:app.R` and `git show a4d4b41:R/store.R` directly. **Finding 1 is invalid and is withdrawn.** The original review above is preserved to make the mistake and score history visible.

At `app.R:878–879`, `unname()` applies only to `model_ids[games$game_id[i]]`. The arguments `issued[games$game_id[i]]` and `reasons[games$game_id[i]]` retain their game-ID names. `R/store.R:230–231` performs the named lookup and then removes the returned value's name, which is correct. My original temporary-database example incorrectly removed the names from both arguments before calling the function; it did not reproduce the actual app boundary. The earlier statements that this was the app's exact argument pattern and that successful forecasts are thereby recorded as unavailable are false.

I reran a temporary-database check using the exact reviewed caller expression and named vectors for two fixtures. It returned:

| Fixture | Supplied issuance | Stored `had_forecast` | Stored reason |
| --- | --- | ---: | --- |
| `review-issued` | `TRUE` | 1 | `issued` |
| `review-withheld` | `FALSE` | 0 | `history_unverified` |

Both assertions passed. This check used no production database, source downloads, model fitting or benchmark rerun. The coordinating agent also reported two actual local V2 coverage records with `had_forecast=1` and reason `issued`; those are supplied observations, while the temporary-database reproduction above is my independent check.

**Corrected grade for the same immutable revision: 90/100.** Operational reliability, evidence recording and communication changes from **10/15 to 13/15** because the asserted high-severity recording defect does not exist. Two points remain deducted in that category for the independently traced stable-denominator identity issue in finding 2. The other category scores remain **19/20, 12/15, 19/20, 18/20 and 9/10**; thus the corrected total is **19 + 12 + 19 + 18 + 9 + 13 = 90**. The initial **87/100** remains an explicitly superseded score, not a second independent review.

Findings 2, 3 and 4 and the external-evidence limits remain. References above to a need to correct coverage *recording* should now be read as the still-valid denominator-identity concern, not the withdrawn unnamed-argument claim. No source or historical evidence change is warranted for finding 1. The replacement allocator remains an inactive, separately labelled method issue; its correction must preserve the current sealed experiment rather than silently change historical predictions.

## Re-review addendum — November 5, 2026

Reviewed corrected immutable revision: **`8e6a7ac707290501c5fafd9f43761e64ae5a80c1`**. **Updated grade: 95/100**, using the same original criteria and weights. The original 87 and its exact-caller correction to 90 above remain preserved. This is a re-review of repaired delivery, not a new independent reviewer or a performance estimate.

| Original criterion | Weight | Updated score | Change from corrected 90 |
| --- | ---: | ---: | --- |
| Basketball input definitions and feature construction | 20 | 20 | +1: the tested three-point accuracy-allowance product is now distinguished from the earlier research suggestion. |
| Availability, identity, roles and replacement semantics | 15 | 14 | +2: joint runtime allocation fixes false capacity failures; membership/participation assumptions and the archived injury method remain limited. |
| Chronology, leakage control and artifact reproducibility | 20 | 19 | Unchanged: the original historical timing boundary remains. |
| Matched validation, selection discipline and uncertainty | 20 | 19 | +1: there is now an actual locked, independently counted prospective collection; no completed future assessment exists. |
| Probability and expected-score interpretation | 10 | 9 | Unchanged: honest separate targets, without validated predictive score distributions or future calibration. |
| Operational reliability, evidence recording and communication | 15 | 14 | +1: stable opportunities, independent targets, durable outage recovery and real-backend tests address the denominator defect; future runtime-version lineage needs discipline. |
| **Total** | **100** | **95** | **+5** |

**Independent checks:** I read the new collector, joint allocator, actual app integration, correction index and focused tests; viewed all three supplied final desktop/mobile/cohort screenshots; and independently ran `tests/test_prospective.R`, `tests/test_rotation_allocation.R`, `tests/test_app_prospective.R` and `tests/test_app_v2.R` in isolated test environments. All four completed successfully. I loaded the sealed V2 artifact again and confirmed zero enriched core/injury fits. A direct Git comparison against `a4d4b41` found no changes in the inspected sealed original/V2 feature/model/rotation sources, benchmark driver, designs, fitted weights, prediction CSV or benchmark/ablation evidence. No fitting, network retrieval or production-database inspection was performed for this re-review.

**Disposition of the remaining original findings:**

- **Finding 2 is addressed for the new collection.** `R/prospective.R:75–102` enrolls the observed fixture before inference; rank and lock membership do not depend on model/tier or issuance success. Separate target/horizon first issuances are enforced by the database key and `INSERT OR IGNORE` (`R/prospective.R:15,105–152`). The app observes first and then attempts both targets (`app.R:873–907`); the real-backend Shiny test verifies score-only issuance, preserved first score, and subsequent win recovery without changing membership. The collector/evaluator tests cover the first-1,000 boundary, outside-cohort fixtures, withholding, missing horizons, reschedules, invalid inputs, changed artifacts and cold-session lock resumption. Earlier evidence is preserved separately rather than repaired by invented backfill.
- **Finding 3 is addressed in the active conditional scenario UI, with the historical qualification preserved.** The residual-flow solver can undo a flexible-role assignment to free scarce role capacity (`R/rotation_allocation.R:38–114`). Both counterexamples, permutations, genuine infeasibility, caps and conserved 240 minutes pass. The app now uses `project_rotation_joint()` at `app.R:239`. The sealed historical injury allocator and rows deliberately remain unchanged; the repaired runtime scenario therefore supplies no corrected historical injury performance or promotion claim. That is the appropriate evidence boundary.
- **Finding 4 is addressed by clarification rather than model alteration.** `BASKETBALL_V2_CORRECTIONS.md:19–27` explicitly identifies the uncentered accuracy-allowance product and the sealed exporter's unconditional refit sentence. The original prediction-generating method and evidence were preserved.
- **Finding 1 remains withdrawn.** None of these changes validates my earlier mistaken unnamed-vector assertion.

**Remaining issues and limits:** The collector's lock identity includes protocol and model artifact hashes, while runtime code hashes are stored as the lock's initial provenance (`app.R:357–362`, `R/prospective.R:29–35,134–144`). This permits cosmetic changes without resetting membership, as intended. Before any future substantive inference/eligibility change, require a distinct protocol/version or explicitly capture current runtime hashes per issuance; otherwise reusing the lock would make later code lineage harder to audit. This is a forward maintenance boundary, not evidence that this revision changed predictions or falsified its current cohort.

The examined-season, original source-arrival/completion-time, bounded official-PDF reconciliation, dated roster membership, participation, noncausal player-value, dependent calibration and absent score-distribution limits remain unchanged. Two pending observed fixtures are a collection start, not an accuracy result. Their actual lock time and database counts are reported by the coordinating agent's browser evidence; I independently verified that the supplied cohort screenshot displays two enrolled fixtures, independent early win/score counts, unobserved final120 horizons and no matched final outcomes. I did not independently browse the running app or re-run the reported full 22-file verifier. The focused checks and source inspection found no new blocking regression in these corrections.

Only this review addendum was written. No source/data edits or commit were made.
