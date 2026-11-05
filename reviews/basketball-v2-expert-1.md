# Independent basketball and forecast-method review

Reviewed revision: `a4d4b412b0408b34651119d8fb5213cccd0e0081` (`a4d4b41`). Review date: November 5, 2026. Reviewer: expert 1, independently assessing NBA analytics, statistical learning and forecast evaluation. No other expert reports were consulted. No model was fitted, benchmark rerun, source downloaded, code/data changed or commit created for this review.

## Verdict and weighted rubric

**89/100.** This is a careful, usable local research artifact with unusually good safeguards against inflated evidence. It is not yet a complete prospective evaluation system. Retaining the original models after the fixed coverage gate failed is the correct outcome, and is not itself a deduction. No enriched predictive improvement was established.

| Criterion | Weight | Awarded | Basis |
| --- | ---: | ---: | --- |
| Basketball inputs, roles and win/score specification | 20 | 18 | Sound possession/rate accounting, sensible lagged proxies, separate targets and coherent symmetry; player roles remain coarse historical summaries, not a target rotation or predictive player-impact system. |
| Chronology, leakage prevention and source-time discipline | 20 | 19 | Whole-date read-before-update, earlier-only opponent profiles and identities, training-only transforms, explicit archive timezone handling; original source-arrival/completion timing remains unverified. |
| Forecast evaluation, matched comparisons and model selection | 25 | 23 | Fixed candidates/settings, matched cohorts, proper probability losses, score secondary metrics, blocked uncertainty, strict nonpromotion and honest reconstruction; all seasons were previously examined and no future validation exists. |
| Availability and replacement validity | 15 | 13 | Unknown coverage stays unknown, identities are lagged, minutes conserve 240, replacement assumptions are explicit and separate from causal value; no validated participation/minutes/impact forecast or reliable same-horizon live injury feed. |
| Operational reliability, integrity and prospective accountability | 15 | 11 | Strong manifests, cache preservation, cutoff checks and tested fallbacks; stable pipeline coverage and the promised fixed future cohort/score evaluation remain incomplete. |
| Honest, usable explanations | 5 | 5 | Actual active models and experimental points are visible; retained specifications, failed gates, mismatched cohorts, conditional scenarios and uncertainty limitations are clearly disclosed. |
| **Total** | **100** | **89** | |

This score evaluates the complete artifact and its practical evidence, not a probability that it will predict future games well. The externally unverified limits above are distinguished from the repairable implementation findings below.

## Evidence personally checked

- Read `BASKETBALL_V2_PLAN.md`, `BASKETBALL_V2_RESULTS.md`, `BASKETBALL_V2_AVAILABILITY.md`, relevant `PRODUCT.md`/`README.md` protocol sections, fixed V2 design and feature dictionaries.
- Traced team/player normalization, prior-date feature construction, opponent centering, injury identity/timing/allocation, V2 fitting/prediction/selection/loading, benchmark cohort construction, original win/score engines, conditional rotation logic, app fallback/ledger behavior, and prospective scoring. Read the relevant public tests; did not treat synthetic fixtures as predictive evidence.
- Independently loaded the sealed V2 artifact through `load_basketball_model()`. It verified successfully, selected `frozen_reference` for both targets, contained no fitted V2 or injury targets, and retained a 3,690-game checkpoint.
- Independently recomputed from `data/basketball_v2_predictions.csv`: common eligible development cohort **497** for each target, with windows **137/217/143**; injury control and add-on each **221 eligible / 163 issued**; assessment win log loss **0.597983030109** over **1,230** rows; assessment score team MAE **9.573065843211** over **1,151** rows. The fundamentals candidate's matched win log-loss change was **+0.002990139190**, confirming that its smaller own-cohort error is not a win over the reference.
- Personally ran the offline data, features, historical availability and live-path checks (`tests/test_basketball_data.R`, `tests/test_basketball_features.R`, `tests/test_historical_availability.R`, `tests/test_basketball_live.R`); all completed successfully. These used synthetic fixtures/mocked requests and artifact reads, with no fit or download. I did not rerun the full suite or model-fitting tests.
- Inspected `artifacts/basketball-v2-desktop.png` and `artifacts/basketball-v2-mobile.png`. Both visibly label original models as retained and expected points as experimental. Also read the coordinator's ungraded `reviews/basketball-v2-browser-evidence.md`; its browser/full-suite claims are supporting observer evidence, not my own browser tests.
- The checkout was at the requested revision. Two untracked `* 2.csv` files were present and were not used or altered.

## Concrete findings and fixes

### P2 — Coverage identity changes when a forecast succeeds, fragmenting the pipeline denominator

`app.R:850–851` assigns every unissued V2 observation an identity ending in `unavailable:<artifact hash>`, without a horizon. An issued observation instead receives `result$model_id` at `app.R:863`; the retained-model identity contains the actual earlier method, `frozen_reference`, horizon and original artifact identity (`app.R:135–141`). `record_schedule_coverage()` stores these as separate `(game_id, model_id)` keys (`R/store.R:14–18`, `R/store.R:235–239`). Consequently, a fixture first observed during a source failure and later successfully issued can occupy two coverage groups. A permanently withheld fixture cannot be assigned to the same early/final120 pipeline denominator as successful fixtures from the recorded key alone. Richer-model versus fallback tier changes would fragment it further.

The raw rows are preserved, so this is repairable accounting rather than destroyed evidence. **Fix:** record a stable deployment/cohort identity from version, target, declared horizon and artifact hash before inference, independent of success or active/fallback tier. Keep the actual issuing model/tier/source lineage in separate fields. Aggregate observed fixtures and first issuance using the stable identity, while retaining failure observations. Verify a withheld-then-issued fixture, permanently withheld fixture and early/final120 transition each enter the intended denominator once. Do not rewrite the historical ledger to simulate observations that never occurred.

### P2 — The declared first-1,000 prospective protocol and point-forecast evaluation are not executable yet

The fixed design promises the first 1,000 consecutive observed eligible-scope fixtures after actual lock, counting withheld forecasts (`data/basketball_v2_design.json:72`; also `BASKETBALL_V2_RESULTS.md:52`). The current evaluator accepts only ledger and results, groups by game/model, and calculates metrics over every resolved group (`R/diagnostics.R:121–128`, `154–168`, `220–234`). It has no explicit V2 lock record, fixed cohort membership/rank, 1,000-fixture boundary, or schedule-coverage input. Thus ordinary first-issuance scoring works, but it cannot itself demonstrate that the planned fixed denominator and no-optional-stopping rule were followed.

Expected points are saved nested inside win-forecast inputs (`app.R:864–873`); `prospect_score()` only evaluates probability. A score-only issuance/withholding also has no independent target coverage path, because the save loop skips a result when the win result is unavailable (`app.R:861–862`). This matters for a design that deliberately selects win and score separately.

**Fix:** add an immutable prospective lock/cohort record and a pure evaluator joining stable per-target/per-horizon coverage to first eligible issuance and outcomes. Freeze membership using observed schedule information before outcomes, count withheld fixtures within the 1,000 rather than replacing them with later successful forecasts, and preserve later rows outside that primary cohort. Evaluate score MAE/RMSE/total/margin/bias using the independently first-issued score identity, with its own eligible/issued/withheld counts. Until implemented, describe this as a planned collection/evaluation protocol; do not claim the existing general ledger already enforces it. This requires no historical model reselection or new fit.

### P3 — The sealed benchmark's report-writing branch still overstates refitting

The checked-in final results correctly say that no V2 core or injury weights were refitted (`BASKETBALL_V2_RESULTS.md:50`). However, the report-generation text in `scripts/basketball_benchmark.R:395` unconditionally says selected fits are refitted on all eligible history, while its actual refit loop skips `frozen_reference` (`315–327`). Current normal reruns correctly reuse sealed evidence, so this does not change current forecasts. It makes the writer an inaccurate source for a future separately labelled reconstruction/correction.

**Fix:** make the generated sentence conditional on retained targets and actual saved fits, distinguishing the historical checkpoint from a new fit, and preserve the existing sealed results. This is a documentation-generation repair, not permission to rerun the examined assessment.

## Strengths that should be preserved

- The 497/500 result is handled honestly. The all-candidate gate is not quietly relaxed by three games, and a smaller own-cohort error is not promoted as a matched improvement (`R/basketball_model.R:244–285`; results lines 9 and 34–36). Injury eligibility is correctly separated from issued paired forecasts; failed 198-row fits are visible rather than credited as 221 successful forecasts.
- Team features aggregate counts before ratios, share a paired possession estimate, normalize pace for overtime, and refuse incomplete actual windows (`R/basketball_features.R:98–100`, `118–169`). Opponent adjustments use pregame profiles and are applied after that date's feature reads (`325–393`). I found no target-outcome leakage in these paths.
- Training transforms and season weights use training data only. Mirrored signed inputs and symmetric totals are coherent for ridge and trees (`R/basketball_model.R:86–161`, `164–197`). Win probability and conditional average points need not identify the same favorite; the UI explicitly permits and explains disagreement (`app.R:189–210`).
- Availability normalization explicitly repairs the naive-Eastern timestamp representation, deals conservatively with DST ambiguity, and maps identities using earlier boxes instead of retrospective publisher IDs (`R/historical_availability.R:37–48`, `88–110`). Missing/unsubmitted/ambiguous source coverage does not become health. Replacement scenarios remove only declared absences, keep status uncertainty visible, enforce capacity and 240 minutes, and do not turn scoring-rate or ridge associations into causal player effects.
- Artifact/source/config/evidence hashes and cache rollback behavior are substantial operational strengths. The no-enriched-fit live path avoids unnecessary source requests. The current UI explains the actual retained model rather than marketing a feature list that is not deployed.

## What still needs external evidence

No code-only repair can create an untouched historical holdout or establish future forecast performance. Keep the current historical assessment retrospective. A real locked prospective cohort is needed, with its observed coverage limitations retained; scores and review grades must not be used for historical reselection.

Five PDF reconciliations check a limited subset of transformed availability records, not every cell/version or original publication arrival. Likewise, same-provider standings reconciliation checks completeness, not independent correctness of every box. A wider independent, outcome-blind source audit and as-observed publication capture would strengthen source validity. Prior-game dates are not proof of midnight completion or source availability.

The player blocks are sensible exploratory proxies, but the artifact still lacks verified target-date membership/transactions, calibrated participation/minutes forecasts, validated replacement assignment and predictive player impact. The conditional G/F/C minute allocation and points-per-minute proxy should remain explicitly conditional. Current archive freshness and daily throttling do not supply a dependable pretipoff injury feed. Keeping this tier unpromoted is appropriate.

Finally, no selected enriched specification means the twelve block diagnostics are honestly infeasible, not evidence that efficiency, four factors, schedule, player information or style never help. Any future revised feature/model study needs a separately labelled design and new evidence; neither this review nor the existing retrospective numbers justify tuning those blocks now.

## Addendum — November 5, 2026, corrected deliverable `8e6a7ac`

Independently re-reviewed `8e6a7ac707290501c5fafd9f43761e64ae5a80c1` against `a4d4b41`, using the same rubric and weights. The original review and **89/100** remain intact. **Updated score: 93/100.** The increase credits repaired prospective accounting and joint scenario feasibility, not any new predictive result or desired review threshold. No other experts' reports were read for this reassessment.

| Same criterion | Weight | Original | Revised |
| --- | ---: | ---: | ---: |
| Basketball inputs, roles and win/score specification | 20 | 18 | 18 |
| Chronology, leakage prevention and source-time discipline | 20 | 19 | 19 |
| Forecast evaluation, matched comparisons and model selection | 25 | 23 | 23 |
| Availability and replacement validity | 15 | 13 | 14 |
| Operational reliability, integrity and prospective accountability | 15 | 11 | 14 |
| Honest, usable explanations | 5 | 5 | 5 |
| **Total** | **100** | **89** | **93** |

**My two P2 findings are addressed for the new collector.** A durable protocol/artifact lock, shared immutable fixture rank, independently observed win/score opportunities and target/horizon first-issuance keys now replace model-dependent coverage grouping (`R/prospective.R:12–15`, `19–35`, `75–102`, `105–152`). The app enrolls the schedule before inference (`app.R:868–890`) and attempts score persistence before its legacy win-unavailable exit (`895–910`). Actual model/tier lineage is separate from the cohort key. Rejected eligible attempts preserve their source metadata and reasons; a cold session can resume the unique prior lock during artifact failure without starting a replacement cohort (`R/prospective.R:38–54`, `117–138`). The pure evaluator separates ranks 1–1,000 from later fixtures, retains withheld/unobserved horizons, reconciles outcomes and calculates point errors independently (`168–218`). Earlier records are explicitly outside this new collection rather than backfilled.

**The replacement correction is appropriately separated from historical evidence.** I inspected the residual-flow solver and adapter (`R/rotation_allocation.R:38–134`, `137–212`) and personally ran its overlapping-role, permutation, infeasibility, conservation and source-guard checks. Joint rerouting fixes a real false-infeasibility mechanism while preserving the declared role/cap assumptions. The app uses the separately named conditional adapter (`app.R:239`). Unchanged fitted associations remain scenario-only; neither the primary probabilities nor the historical injury experiment were retrospectively revised. This earns one availability-validity point, while the target-membership, participation/minutes and player-impact evidence limitations remain.

**The P3 template issue is now explicitly contained and documented.** `BASKETBALL_V2_CORRECTIONS.md` distinguishes the stale sealed writer sentence from the actual skip-reference refit behavior and accurate delivered results. Keeping that historical source unchanged is reasonable under the artifact seal. A future separately labelled study still needs an accurate writer; do not use the old template as an exact regeneration of the final explanatory document. The correction also accurately distinguishes the tested uncentered three-point accuracy product from an untested centered attempt-allowance suggestion.

**Evidence personally verified in this pass:** the Git comparison found no differences in the sealed model/feature/availability sources, benchmark driver or `data/` evidence; the sealed loader reverified both original targets with no V2/injury fits. I ran `tests/test_rotation_allocation.R`, `tests/test_prospective.R`, `tests/test_app_prospective.R` and `tests/test_app_v2.R`; all passed, including the real collector through Shiny, score-only issuance before win recovery, unchanged first score/cohort membership, early/final120 separation and cold outage resume. These were offline temporary-database checks without fits or network. The coordinator's 22-file suite is separately reported evidence, not a suite I personally reran.

I also queried the actual SQLite collector read-only: its lock is **2026-11-05T06:59:59Z**, ranks 1 and 2 were observed at **07:00:00Z**, and it contains two early issuances for each target. The final cohort/mobile screenshots agree with the retained-model and collecting-state disclosures; the cohort screenshot reports two pending early forecasts per target and no finished outcomes. No future accuracy claim follows from that collection start.

**Remaining assessment:** I found no new blocking regression in the reviewed corrections. Future evidence is still absent, all historical seasons remain examined, original arrival/completion timing and broader independent source correctness remain unverified, and the corrected allocator is not a validated NBA rotation/impact forecast. Those unchanged substantive limits explain the remaining rubric deductions. The prospective system can only count fixtures/horizons this running computer actually observes; its UI now says so. No historical threshold, weights, prediction or promotion decision should change in response to this higher artifact score.
