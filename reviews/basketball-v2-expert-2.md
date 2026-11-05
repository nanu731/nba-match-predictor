# Independent basketball and ML review 2

Reviewed immutable revision: **a4d4b412b0408b34651119d8fb5213cccd0e0081**. Review date: November 5, 2026. **Score: 91/100.**

I chose the following rubric independently and did not read another expert's report. This grades the complete research/application artifact, including the decision to retain the original specifications. It does not grade future forecast accuracy. I did not fit models, change settings, fetch sources, edit implementation/evidence, or commit. The only repository file I wrote is this review. Two pre-existing untracked duplicate box CSVs were not used.

| Criterion | Weight | Awarded |
| --- | ---: | ---: |
| Basketball accounting, team features and matchup specification | 25 | 22 |
| Player roles, absence exposure and replacement semantics | 15 | 12 |
| Chronology, comparisons and selection discipline | 25 | 24 |
| Application behavior, reliability and intelligibility | 20 | 19 |
| Evidence integrity, auditability and disclosures | 15 | 14 |
| **Total** | **100** | **91** |

## Judgment

This is a credible, restrained local research deliverable. Its strongest result is a justified non-promotion: the all-candidate common development cohort is 497, below the locked 500 requirement, so neither enriched target qualifies. The three windows still have 137, 217 and 143 common games. The gate was not relaxed because the miss was small. The original win and score specifications remain active, injury predictions are not promoted, and the app says that plainly. I found no demonstrated target-outcome leakage in the checked feature paths.

Full credit is withheld primarily because the basketball/player extensions remain descriptive hypotheses, the replacement allocator has an independently reproduced order-dependence defect, and some machine-readable terminology needs more precise interpretation. These are bounded criticisms; they do not justify replacing or tuning the frozen models using the already examined seasons.

## What is well implemented

- **Possessions and rates:** paired estimated possessions use both teams' FGA, FTA, offensive rebounds and total turnovers. The implementation aggregates counts before ratios, distinguishes FTA/FGA from FTM/FGA, uses rebound opportunities for OREB share, and normalizes pace for overtime while retaining all final points. The 0.44 approximation is disclosed rather than represented as exact possessions. See `R/basketball_features.R:88–100,118–132` and the accounting section of `data/basketball_feature_dictionary.json`.
- **Earlier-only priors and opponent adjustment:** the five pseudo-games are count-based; previous-season team counts enter only when complete; league counts use earlier dates. Past-game offensive adjustment has the correct sign against a strong defense, and defensive adjustment has the correct sign against a strong offense. Those adjustments are fixed using the opponent's profile before that past game, rather than today's retrospective opponent quality (`R/basketball_features.R:135–169,325–339,383–393`). This is transparent centering, appropriately not advertised as fitted schedule-adjusted efficiency.
- **Basketball distinctions survive engineering:** current-season windows reset, missing indexed boxes are not silently skipped, pace and efficiency are separate, minute continuity differs from usage/assist concentration, and road-game counts are not labelled miles. Three-point defense is expressly allowed accuracy, not tracking-based contest quality. See `R/basketball_features.R:172–218,221–248,404–420`.
- **Scores and probabilities:** separate win and total/margin engines preserve signed versus symmetric structure, training-only transforms, and exact arithmetic reconstruction of team points. Negative/nonfinite point outputs fail instead of being clipped. Separate favorites may disagree. No unsupported predictive interval or score-derived win probability is manufactured (`R/basketball_model.R:86–114,140–197`; `app.R:172–209`). An additive rate/pace model is a reasonable fixed challenger; it should not be interpreted as a mechanistic possession simulator.
- **Comparisons are not coverage rankings:** matched games, own-cohort errors and fallback-pipeline errors are separated. The script locks core selection before injury choice and the single retrospective assessment. Fixed calendar-week paired resampling, practical-gain gates and per-window regression gates are implemented (`R/basketball_model.R:229–285`; `scripts/basketball_benchmark.R:131–195,255–310`). All twelve diagnostic records correctly say infeasible because no enriched core was selected; they are not fabricated ablation findings.
- **Availability semantics:** the earlier-date exact-name/team crosswalk avoids using the publisher's later retrospective IDs as historical features. Out/IR exposure is distinct from uncertainty; unlisted players remain unknown; 240-minute totals and 48-minute caps are checked. The conditional replacement assumption is explicit, and publication availability is not inferred from retrieval time (`R/basketball_injury_features.R:16–76,79–134`; `BASKETBALL_V2_AVAILABILITY.md`).
- **Operational conservatism:** the actual retained artifact skips unnecessary enriched-context fetching (`R/basketball_live.R:42–47`), and the app preserves the actual original source identities while labelling the V2 decision (`app.R:90–163`). Hash checks bind the saved model, required sources, inputs, configuration, prediction CSV and diagnostics (`R/basketball_model.R:288–318`).

## Findings and concrete improvements

### 1. Replacement capacity depends on processing order, not just feasible roles

**Moderate optional-tier defect; no effect on currently retained forecasts.** At `R/basketball_injury_features.R:100–114`, each missing player's minutes are allocated immediately in proportion to eligible teammates' reference minutes. A flexible recipient can consume capacity needed by a later, more constrained role. The message then asserts insufficient same-role capacity even when a valid assignment exists.

I reproduced this without fitting or files: prior minutes `[8,8,40,40,48,48,48]`, positions `[G,C,G-C,G,F,F,F]`, with the first two players Out. The G-first calculation returns `FALSE: Insufficient prior-positive same-role replacement capacity`; reversing the two absent rows returns `TRUE`. A feasible 240-minute target is `[0,0,48,48,48,48,48]`, allocating the G absence to the G recipient and the C absence to the G-C recipient. All players respect the declared role and cap rules. Production reference rows are sorted by player ID (`R/basketball_injury_features.R:74`), so this can make arbitrary identity ordering determine feature availability.

For a separately labelled future/corrected version, reserve capacity for constrained roles or solve the small joint allocation before computing rate changes; use reference-minute proportionality as an objective within feasible assignments. Add one overlapping-role counterexample. Until then, accurately describe failure as failure of this allocation heuristic rather than proof of insufficient feasible capacity. Do not silently regenerate the frozen predictions: this correction can change historical eligibility and injury features and therefore needs separately labelled evidence.

### 2. The basketball interactions have clear formulas but limited basketball identification

`style_three` multiplies offensive three-attempt share by opponent allowed three-point **accuracy** (`R/basketball_features.R:404–413`), whereas the earlier research discussion also mentions attempt allowance. These are distinct basketball mechanisms. Allowed accuracy over a short window mixes shot quality, opponent shooters and substantial shooting noise; the product is not a verified defensive contest or matchup effect. Likewise, G/F/C overlap is a broad role proxy, not evidence that the replacement can supply the same creation, screening, spacing or defensive assignment. Raw points per minute cannot establish net player impact.

The dictionary and current result disclosures mostly handle this correctly. Keep the exact locked formulas and names; in future research explicitly distinguish shot-volume suppression from accuracy allowance, and reserve any stronger player-impact or stylistic claim for a newly locked comparison with adequate coverage. The present evidence supports “implemented hypotheses,” not “basketball additions improve forecasts.” This is a model-validity limitation rather than an instruction to add features or tune now.

### 3. Distinguish eligible from successfully issued pairs in the schema itself

`data/basketball_v2_benchmark.json` records `injury.*.matched_n = 221`, although only 163 successful control/add-on pairs exist. The code computes that field from eligible rows (`scripts/basketball_benchmark.R:177–194`). The results document and Guide explicitly explain the distinction, so a reader of those views is not misled. A generic JSON consumer could still read “matched_n” as the evaluated sample size.

For future schema versions, use separate `eligible_pair_n` and `issued_pair_n` fields and keep failure counts per window. Preserve the sealed original JSON and its hash; an external explanatory schema note is sufficient for this frozen version. Similarly, the feature dictionary retains its original pre-fit workstream status, which should be read as provenance rather than the final delivery state; a small delivery index can make that distinction easier without changing locked evidence.

## Checks independently performed

1. Confirmed HEAD equals the reviewed commit and inspected the plan, fixed design/dictionaries, results, source/availability disclosures, feature/model/injury/live implementations, app boundaries, and relevant score/evaluation code.
2. Ran `tests/test_basketball_features.R` and `tests/test_app_v2.R` in the installed local R library. Both passed, including hand-worked possession/Four Factor/OT arithmetic, prior-date and same-day invariance, missing-history abstention, incremental/full replay equivalence, retained-artifact identities, source-failure fallback, early/custom injury exclusion, and post-load tipoff gating. These checks fit no models and use mocked app feed boundaries. They do not certify public-feed availability.
3. Independently read all 24,600 V2 per-game CSV rows: no duplicate `(game_id,target,model,split)` keys. Recomputed common eligibility: **497** for each target, windows **137/217/143**. Recomputed matched fundamentals-minus-reference differences on 1,016 development games: win log loss **+0.002990139190**, score MAE **−0.069616679055** points per team. The latter is below the locked 0.10-point practical gain. I inspected the saved block intervals and their implementation; I did not rerun a fitting experiment.
4. Recomputed retained assessment counts/losses: win **1,230**, log loss **0.597983030109**; score **1,151**, team MAE **9.573065843211**. Checked the four saved window-1 injury fit failures and all twelve infeasible ablation records. The score assessment is appropriately labelled reconstruction, not archived issuance.
5. Visually inspected the supplied desktop and mobile screenshots. The cards visibly identify retained originals, experimental expected scores, team sides, percentages and local times. The mobile cards remain readable. This is screenshot inspection, not my own full browser accessibility audit; I did not rely on another reviewer’s reported tests or grade.
6. Ran the independent overlapping-role counterexample described above. It reproduces the optional allocator's false infeasibility.

## Evidence that implementation cannot manufacture

All three historical seasons were already examined. The retrospective assessment cannot become a fresh holdout, and weekly resampling does not remove selection history or prove future calibration. The original score assessment is a fixed-specification reconstruction; it is not a record of forecasts issued in 2025–26. Prior-game-date replay is not verified original source-arrival timing. Five official PDF reconciliations are bounded source checks, not universal validation of every transformed archive cell. Missing boxes, dated roster membership, expected playing time, true player impact, exact possession events, actual travel and reliable current report delivery remain limited by external evidence. No promoted V2 model exists to support a new prospective-accuracy claim. A future promoted version needs its own locked consecutive cohort, including withholding, and must not reuse this review score as forecasting evidence.

**Disposition:** strong research/application artifact with justified retention of the originals; **91/100**, with one reproduced optional-tier algorithm defect and the concrete interpretation/schema improvements above. This score is independent of any desired review average.

## Addendum — November 5, 2026, corrected revision

Independently re-reviewed **8e6a7ac707290501c5fafd9f43761e64ae5a80c1** using exactly my original criteria and weights. The original review and **91/100** remain above. **Revised artifact score: 94/100.** I did not read other expert reports or use the desired average to set this grade.

| Same criterion | Weight | Revised awarded |
| --- | ---: | ---: |
| Basketball accounting, team features and matchup specification | 25 | 22 |
| Player roles, absence exposure and replacement semantics | 15 | 14 |
| Chronology, comparisons and selection discipline | 25 | 24 |
| Application behavior, reliability and intelligibility | 20 | 19 |
| Evidence integrity, auditability and disclosures | 15 | 15 |
| **Total** | **100** | **94** |

**My concrete allocator finding is addressed for the application's conditional scenarios.** `R/rotation_allocation.R:38–114` constructs a shared-capacity role network and permits residual rerouting after the proportional seed. This fixes the underlying constrained-capacity problem rather than merely changing the order of absent players. The adapter uses unchanged fitted association coefficients, keeps the earlier-date/source/uncertainty guards, and explicitly prohibits probability conversion (`R/rotation_allocation.R:137–212`). The app calls the separately named adapter at `app.R:239`. The sealed injury-feature heuristic still has the original limitation; preserving it is the appropriate evidence boundary because changing it would alter historical eligibility. There is no corrected injury promotion or performance claim. This earns two additional player/replacement points.

**The schema/interpretation remedy requested in my review is delivered.** `BASKETBALL_V2_CORRECTIONS.md` distinguishes 221 eligible from 163 successfully issued pairs, explains pre-fit workstream wording, identifies the exact uncentered accuracy-allowance product, and corrects the historical exporter’s unconditional refit wording. The original hashes and JSON remain intact. This earns the final audit/disclosure point; I do not require changing a sealed artifact to improve its terminology.

**The new prospective collector is a substantive operational improvement.** I inspected its durable lock, transactionally ranked shared membership, independent win/score and early/final120 issuance keys, preservation of first issuance and rejected-attempt lineage, read-only cold-outage resume, and independent point-error evaluator (`R/prospective.R:19–55,75–153,168–218`). The real app enrolls observed fixtures before inference and records score-only output even when the win forecast withholds (`app.R:868–925`). This makes future collection more defensible without backfilling the old ledger. It does not supply a completed new study, and enrollment remains explicitly limited to schedules actually observed by the running app.

**Checks personally rerun:** `tests/test_rotation_allocation.R`, `tests/test_prospective.R`, `tests/test_app_prospective.R`, and `tests/test_app_v2.R`, together under isolated local test environments, all exited successfully. These exercise my original overlapping-role counterexample, the other declared overlap fixture, roster/status permutations, true infeasibility, 240-minute conservation, caps, unsupported effects and timestamps; a 1,001-fixture temporary-database boundary; independent score error arithmetic; immutable first issuance; source/model/tipoff rejection; score-only app issuance; early/final120 membership continuity; and cold artifact-outage withholding. I ran no historical fits or downloads. The actual sealed-artifact checks in the app test passed. A direct revision diff showed no changes to the frozen basketball features/injury/model/benchmark code, `data/`, original model/score sources, or fitted rotation source. Only this addendum was written by me.

I also visually inspected `artifacts/basketball-v2-final-cohort.png`: it reports two enrolled, pending fixtures, distinguishes never-observed late horizons from withheld forecasts, and explicitly reports no prospective performance before matched outcomes. This was screenshot inspection, not my own full browser audit. A minor presentation improvement remains: the cohort table breaks several short column headings across awkward lines at the supplied desktop width; provide adequate header widths or horizontal scrolling without fragmenting words (`app.R:1348–1350`).

**Remaining limits:** broad G/F/C compatibility and reference-minute weights remain conditional basketball assumptions; the max-flow solution establishes feasibility under those assumptions, not the coach's rotation, causal player quality or optimal minute allocation. The short-window three-point-accuracy interaction, raw scoring-rate proxy and additive score specification remain unvalidated hypotheses. The 497-game promotion failure, examined seasons, reconstructed score assessment, source-arrival uncertainty and incomplete external evidence are unchanged. The new first-1,000 collector has begun collecting rather than proving forecasting quality. I found no new substantive regression in the checked correction paths. **94/100 is an artifact grade, not a forecast-accuracy estimate.**
