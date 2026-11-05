# Independent basketball / forecasting review 3

Reviewed revision: `a4d4b412b0408b34651119d8fb5213cccd0e0081` (`a4d4b41`). Review date: November 5, 2026.

**Grade: 90/100.** This grades the research artifact, basketball assumptions, evidence discipline and operating safeguards. It is neither a probability of project success nor a forecast-accuracy percentage. The implementation is strong; improved basketball forecasting has **not** been established. Retaining both original models is the appropriate outcome of these fixed gates.

I chose this rubric independently and did not read another expert review or coordinate criteria or scores with another reviewer.

## Weighted rubric

| Criterion | Weight | Awarded | Reason for deduction |
| --- | ---: | ---: | --- |
| Basketball feature validity and accounting | 18 | 17 | Coherent accounting, but short-window opponent/style/continuity measures remain noisy proxies, with no demonstrated incremental value. |
| Win probabilities and calibration | 14 | 13 | Proper loss and useful calibration diagnostics; tail support is sparse and calibration-parameter uncertainty is not quantified. |
| Expected final points | 12 | 11 | Symmetric total/margin construction is sound; MAE is not a strictly consistent loss for a conditional-mean target, and prospective point-model evidence is absent. |
| Chronology, selection and evidential interpretation | 20 | 19 | Excellent separation and honest non-promotion; all examined seasons remain retrospective and cannot establish transport to future seasons. |
| Source coverage and missing-data treatment | 10 | 9 | Missingness is explicit, but player-box attrition leaves only 497/1,230 common development fixtures and limits generalization. |
| Injury identity, timing and replacement assumptions | 10 | 8 | Conservative timing/identity checks; dated membership and conditional replacement validity remain unresolved, with only 163 issued matched pairs. |
| Runtime, fallback and prospective persistence | 12 | 9 | Strong sealed artifacts and safe fallbacks; stable deployment/horizon denominators and independent score collection/evaluation are incomplete. |
| Clarity and user interpretation | 4 | 4 | Clear distinction between retained models, inactive research inputs, conditional scenarios and unproved future performance. |
| **Total** | **100** | **90** | |

## Evidence checked

- Read `BASKETBALL_V2_RESULTS.md`, `BASKETBALL_V2_PLAN.md`, `BASKETBALL_V2_AVAILABILITY.md`, the V2 design, feature/injury dictionaries, relevant PRODUCT/README passages, benchmark/ablation evidence and source audit.
- Inspected `R/basketball_data.R`, `R/basketball_features.R`, `R/historical_availability.R`, `R/basketball_injury_features.R`, `R/basketball_model.R`, `R/basketball_live.R`, `scripts/basketball_benchmark.R`, original score-model construction and app/store/prospective-evaluation paths.
- Independently checked all 24,600 CSV prediction keys for uniqueness; recomputed the common cohort (497, with windows 137/217/143), injury eligibility (221) and successfully issued pairs (163), and reconciled the 3,689 team / 3,520 player coverage counts to the 3,690 per-game audit entries.
- Independently reproduced assessment win log loss `0.597983030109`, Brier `0.205941660750`, favored accuracy `0.682926829268`, and score team MAE `9.573065843211` on 1,151 pairs. Reproduced fundamentals development own-cohort log loss `0.600614804372` and score MAE `9.217838750784`; these own-cohort figures must not rank it against the larger reference cohort.
- Successfully loaded and verified the sealed model, source/config/input/frozen manifests, historical checkpoint and saved prediction/ablation identities.
- Ran five existing offline test files successfully: `test_basketball_data.R`, `test_basketball_features.R`, `test_basketball_injury_features.R`, `test_basketball_live.R`, and `test_app_v2.R`. Did **not** run the fitting tests or rerun a benchmark. These passes establish the checked behaviors, not predictive ability.
- Viewed `artifacts/basketball-v2-desktop.png` and `artifacts/basketball-v2-mobile.png`. The rendered cards legibly disclose original models retained and experimental expected scores. These screenshots do not independently establish feed freshness or interaction behavior.
- Reproduced the coverage-key issue below using a temporary SQLite database. No network calls, model fitting, source/data edits or commits were made for this review; only this report was added.

## Strengths

1. **Basketball quantities are defined carefully.** Possessions use paired team estimates, pace divides by elapsed regulation-plus-overtime minutes, Four Factors pool counts before division, and total turnovers are not double counted (`R/basketball_features.R:88–132`). The player measures use lagged reconciled exposure rather than target starters or minutes. Road-game counts are not sold as actual travel.
2. **Chronology is implemented, not merely asserted.** Date batches read the same predate state; opponent adjustment uses profiles available before each historical game; transforms and seasonal weights use training rows (`R/basketball_features.R:325–396`; `R/basketball_model.R:86–97,164–181`). Missing indexed windows are withheld rather than compressed into a more convenient history.
3. **Selection fails safely.** The fixed 500-game requirement is not relaxed because 497 is close. Separate win/score decisions retain the references, the injury fit failures remain visible, and all twelve unperformed ablations are explicitly infeasible. There is no fabricated enriched assessment or causal ablation claim.
4. **Probability and score interpretation is honest.** Mirroring enforces signed symmetry, totals remain symmetric, invalid points are rejected, linear terms reconstruct actual fitted sums, and tree inputs are not presented as invented feature attribution. Score/probability favorites may disagree. Overtime and rounding are disclosed.
5. **The operating fallback is real.** Artifact hashes verify, the actual saved V2 artifact has no enriched fits, and `prepare_basketball_live()` skips unused feature fetching when both references were retained (`R/basketball_live.R:42–47`). Post-tipoff and stale-input gates are checked in the application. Cache repair validates before replacing successful data.

## Concrete findings and fixes

### 1. P2 — prospective coverage lacks a stable deployment/horizon key

`app.R:124–141` builds successful identities from the actual model/tier/horizon, while `app.R:850–863` assigns unavailable games a different key without an issuance horizon. `R/store.R:14–18,234–239` keys coverage by `(game_id, model_id)`, and `R/diagnostics.R:154–167` chooses first forecasts by that same model identity. Consequently, a failed refresh followed by a successful fallback creates two coverage rows for one event and one V2 deployment. My temporary-database reproduction returned two rows, with `had_forecast` values 0 and 1. A tier changing within the same deployment/horizon can similarly produce multiple separately scored “first” forecasts.

The current UI accurately calls these **game/model pairs**; this is not evidence that it currently claims a false coverage percentage. However, those pairs are insufficient for the design's event/version/horizon, consecutive-fixture cohort without an additional grouping policy (`data/basketball_v2_design.json:72`).

**Fix before starting such a cohort:** give every observed game a stable deployment-version/target/horizon key, including withheld games; retain actual source-model and tier identities as separate provenance. Freeze the actual lock time and consecutive-fixture ordering, then derive the fixed first-1,000 cohort from this denominator. Preserve existing records and do not retroactively reinterpret them as that cohort. PRODUCT correctly says there is currently no promoted V2 model with newly collected prospective evidence (`PRODUCT.md:42–44`), so this is a readiness gap rather than an invalidation of the historical comparison.

### 2. P2 — score forecasts have no independent prospective issuance/evaluation path

`app.R:862` skips persistence whenever win probability is unavailable, even though the application deliberately permits a valid independent score to remain visible. Expected points are saved only inside a successful win record's inputs (`app.R:864–873`); `R/diagnostics.R:123–145,220–225` evaluates probabilities and win outcomes only. A displayed score can therefore have no record, and different score versions inherit the win model's first-issuance grouping.

**Fix before claiming prospective expected-score evidence:** save available score pairs independently under score version and horizon, preserving full precision and the first valid score issuance even when win chance withholds. Record score withholding in the same stable cohort, and add target-specific matched-final evaluation for team error, total/margin error and signed bias. Keep the original win evaluation unchanged. Saving a nested score is useful audit context but does not complete this separate study.

### 3. P3 — machine-readable injury count and generated prose need explicit semantics

`scripts/basketball_benchmark.R:177–190` sets `matched_n = nrow(control)` before requiring available predictions, so its value is 221 although only 163 control/add-on pairs issued. The current results and Guide correctly explain this distinction; the field name alone does not. Also, the report generator at `scripts/basketball_benchmark.R:395` unconditionally says selected fits are refitted, whereas this actual run retained originals and performed no V2 final refit. The checked-in results correctly use conditional wording.

**Fix:** in a separately labelled future reporting revision, expose both `eligible_pairs_n` and `issued_pairs_n`, and generate retained/refitted prose from the actual fit state. Do not overwrite the sealed experiment or refit merely to repair reporting. This is a reproducibility/consumer-interpretation issue, not evidence of an incorrect promotion.

## Statistical and basketball limits requiring additional evidence

- The matched fundamentals win difference is worse by about `+0.00299` log loss; its saved weekly-block interval includes zero. The score change of about `−0.06962` points/team is below the locked practical threshold and also has an interval spanning zero. There is no established enriched gain to deploy. Reaching 500 through post-result gate changes would not solve this.
- The retained win calibration intercept/slope (`0.0312`, `1.0557`) are reassuring descriptive checks, not proof of reliable future probabilities. The assessment's 0–10% bin contains four games and its 90–100% bin 22. Weekly paired resampling helps model comparisons, but neither sparse Wilson bins nor a single historical season establishes calibration across teams, roster shocks or new scoring environments. Do not recalibrate on this assessment.
- The expected-points models are estimates of averages, without a fitted joint score distribution. No valid ranges, exact-score probabilities or score-implied win chances follow from them. For a future **mean** forecast study, predeclare a mean-consistent primary loss such as squared error alongside MAE; do not change this locked MAE-based selection retrospectively.
- The injury proxy can be numerically precise while basketball deployment is wrong. Five-game minutes/rates include role changes and garbage time; a player traded during that window can remain a prior-positive replacement recipient because unlisted status is explicitly unknown (`R/basketball_injury_features.R:92–113`). Name/team matching proves an earlier identity, not current active membership (`R/historical_availability.R:94–107`). Dated roster/transaction evidence and independently observed pregame reports are needed before interpreting this as a realistic rotation forecast. The present disclosure and non-promotion appropriately contain this risk.
- The archive is a retrospective transformation, with only bounded official-PDF reconciliation. Internal report times are not independently captured original arrival times, and corrected boxes are not original as-of inputs. A prospective archive with retrieval time, source identity, immutable first issuance and observed coverage is needed to resolve that gap. A daily archive refresh may miss usable late reports; successful retrieval alone cannot solve report freshness.
- Player coverage is materially selective: 165 rejected games have the broad reason “Malformed player minutes or identity,” and a missing box can invalidate several later rolling windows. The complete-case common cohort is only 40.4% of development fixtures. A reason-specific source audit and new verified coverage can explain or reduce this attrition, but cannot make the current subset representative by assertion. No imputation or missing-as-healthy shortcut is warranted.

I would accept this revision as an honest, safeguarded research implementation with the original forecasts retained. I would not approve a claim of improved future accuracy, a validated injury adjustment, or a completed prospective score evaluation on this evidence.

## Re-review addendum — November 5, 2026

Corrected revision reviewed: `8e6a7ac707290501c5fafd9f43761e64ae5a80c1` (`8e6a7ac`). **Revised grade: 93/100**, using exactly my original criteria and weights. The original review and 90/100 score above remain intact. The three-point increase is entirely for repaired collection/persistence behavior; it is not an increase in demonstrated predictive ability.

| Original criterion | Weight | Original | Revised |
| --- | ---: | ---: | ---: |
| Basketball feature validity and accounting | 18 | 17 | 17 |
| Win probabilities and calibration | 14 | 13 | 13 |
| Expected final points | 12 | 11 | 11 |
| Chronology, selection and evidential interpretation | 20 | 19 | 19 |
| Source coverage and missing-data treatment | 10 | 9 | 9 |
| Injury identity, timing and replacement assumptions | 10 | 8 | 8 |
| Runtime, fallback and prospective persistence | 12 | 9 | **12** |
| Clarity and user interpretation | 4 | 4 | 4 |
| **Total** | **100** | **90** | **93** |

**Original findings 1 and 2 are resolved for the new collection.** `R/prospective.R:19–35,75–102` records a durable actual lock and shared immutable fixture ranks, with membership independent of forecast success. `R/prospective.R:105–152` separately preserves the first issuance for each event/target/horizon, records rejected/withheld attempts, and retains actual model/tier lineage separately from the opportunity key. `app.R:875–907` observes the schedule before inference and attempts score saving independently of win availability. `R/prospective.R:168–218` evaluates the primary first-1,000 cohort separately from later fixtures, reports unobserved horizons and withholding, and computes independent score errors. Resume during an artifact outage retains the existing lock and denominator while missing/changed artifacts cannot issue. Earlier records remain outside this new cohort.

The reporting correction also addresses my original finding 3 without rewriting sealed evidence: `BASKETBALL_V2_CORRECTIONS.md` explicitly defines 221 eligible versus 163 issued injury pairs and identifies the historical driver's unconditional refit sentence. A future evidence schema should still name those counts separately; the preserved historical JSON/template should not be mistaken for a corrected new experiment.

I also checked the separately named joint allocator (`R/rotation_allocation.R:38–104,137–212`). Residual rerouting repairs the overlapping-role capacity failure while retaining conditional-scenario labels, minute conservation, caps, status/timing checks and unchanged association coefficients. Its use in the live scenario does not repair or validate the archived injury comparison, which appropriately remains untouched. My injury-evidence score therefore remains 8/10.

**Checks performed:** independently ran `tests/test_prospective.R`, `tests/test_rotation_allocation.R`, `tests/test_app_v2.R` and `tests/test_app_prospective.R`; all passed. These covered shared ranks across 1,001 fixtures, primary/outside separation, exact synthetic score errors, immutable first scores during win recovery, early/final120 separation, cold outage resume, and joint-allocation feasibility/permutation/cap guards. Reverified the sealed V2 artifact and its source/config/data/evidence identities. A targeted Git comparison confirmed no changes to the original/V2 fitted models, frozen feature/model/benchmark sources, V2 configuration or saved prediction/benchmark/ablation evidence. I did not rerun the full verifier or refit anything.

A read-only query of the actual local database independently confirmed lock time `2026-11-05T06:59:59Z`, cohort size 1,000, two members ranked 1–2, and two early win plus two early score issuances with original model identities. I viewed the final cohort/mobile screenshots; the Guide correctly shows collecting status and no matched final outcomes. This verifies a collection start, not a completed study. I did not consult another expert's report, perform network requests, edit source/data or commit.

**Remaining limits:** the retrospective common cohort is still 497 games, the injury comparison still has only 163 issued matched pairs, and all previously examined seasons remain unsuitable as a fresh test. Sparse calibration tails, the conditional-mean/MAE distinction, dated roster membership, original report-arrival timing and realistic replacement/usage assumptions remain unresolved. The new collector can gather the missing evidence; its software tests and two enrolled fixtures do not supply that evidence yet. No new material implementation defect emerged from this focused re-review.
