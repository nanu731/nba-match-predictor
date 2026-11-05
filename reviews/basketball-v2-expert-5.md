# Basketball V2 independent expert review 5

Reviewed revision: `a4d4b412b0408b34651119d8fb5213cccd0e0081` (`a4d4b41`).

**Score: 89/100.** This is a carefully controlled, well-explained negative challenger experiment and a working local application. Retaining the original models is the correct recorded decision. The deliverable does not yet establish an improved basketball forecast, a dependable live injury signal, or validated player replacement value. Those distinctions drive my score; a failed promotion gate is not itself an implementation defect.

## Independently chosen rubric

| Criterion | Weight | Earned | Reason for deduction |
| --- | ---: | ---: | --- |
| Basketball signal, availability and replacement validity | 20 | 16 | Sensible box-score signals, but player rates and replacement allocation are narrow conditional proxies; current membership, defensive contribution and role changes remain unresolved. |
| Chronological construction and experiment discipline | 20 | 19 | Strong prior-date construction and locked selection; finalized records and report headers cannot establish original as-of availability. |
| Fair comparison, coverage and strength of evidence | 20 | 17 | Matched comparison and fallback reporting are sound; only 497 common development games, 163 issued injury pairs and no feasible selected-model ablations leave the central enrichment questions unresolved. |
| Probabilities, expected scores and calibration | 15 | 13 | Proper scoring, calibration and coherent score arithmetic are present; calibration parameter uncertainty and prespecified subgroup/season-transfer evidence are limited. |
| Operational behavior, persistence and reproducibility | 15 | 14 | Strong verification/fallback/persistence boundaries; the future fixed 1,000-fixture cohort still needs an executable enrollment contract before any promoted release. |
| Truthful, understandable explanations and scope | 10 | 10 | The dashboard and results clearly disclose retained models, conditional assumptions, coverage failures and retrospective limits. |
| **Total** | **100** | **89** | |

This rubric evaluates the available artifact, not future win-picking accuracy. I did not use another Basketball V2 expert's review or grade.

## Evidence inspected and checks performed

I inspected the locked plan/design/results, feature and injury dictionaries, source/availability audits, the per-game V2 evidence, relevant original and V2 R code, app integration, storage/evaluation code, and tests. HEAD resolved to the reviewed revision. I left existing untracked data copies and other review files untouched and did not use the duplicate CSVs as evidence.

My own offline run completed these nine test files with exit 0: `test_basketball_data.R`, `test_basketball_features.R`, `test_historical_availability.R`, `test_basketball_injury_features.R`, `test_basketball_models.R`, `test_basketball_live.R`, `test_app_v2.R`, `test_store.R`, and `test_artifacts.R`. Model tests use explicitly synthetic fitting fixtures; I ran no historical fit or assessment rerun and made no network requests. These checks cover arithmetic, chronological perturbations, cache rollback, injury identity/timing, symmetry, persisted inference, selection rejection, app fallback and actual sealed-artifact loading. I do not claim to have independently rerun all 19 files.

Separately, I recomputed counts and primary errors directly from all 24,600 saved rows in `data/basketball_v2_predictions.csv`, without using the benchmark's summary functions. I reproduced 497 common eligible development fixtures for each target; 221 eligible versus 163 issued injury rows per target/candidate; assessment win log loss `0.5979830301090243`; and assessment team score MAE `9.573065843210973` on 1,151 pairs. Development candidate errors also agreed with the published table to displayed precision. This checks internal arithmetic, not independent source truth.

I read the coordinator's ungraded `reviews/basketball-v2-browser-evidence.md` and visually inspected `artifacts/basketball-v2-desktop.png` and `artifacts/basketball-v2-mobile.png`. The images show readable team identities, probabilities, experimental scores and retained-model labeling. Browser operation, viewport measurement and full-suite success reported there are the coordinator's observations, not my own browser checks. I did not perform a physical-phone, keyboard or screen-reader journey.

## Strengths

1. **Basketball accounting is materially credible.** Paired possession estimates use total turnovers and reconcile final scores; pace divides by overtime-adjusted elapsed minutes (`R/basketball_features.R:88–105`). Ratios aggregate opportunities before division, including the correct offensive-rebound denominator (`118–132`). Five earlier game-equivalents and prior-season/league pooling are explicit rather than borrowed final-season averages (`135–169`). These are defensible modest inputs, with appropriate warnings that estimated possessions and opponent centering are approximations.

2. **Chronology is enforced at the right unit.** All games on a date read strictly earlier-date profiles; only afterward are that day's observations and pregame opponent adjustments added (`R/basketball_features.R:325–396`). The matchup wrapper strips target outcomes (`436–446`). Training-only scaling, fixed season weights and signed mirroring are visible in `R/basketball_model.R:86–114,164–181`. Historical fits use dates preceding each validation window and reject overlap (`scripts/basketball_benchmark.R:101–107,131–144`). Same-day and future perturbation tests passed in my run.

3. **The experiment resists misleading coverage comparisons.** The common cohort intersects candidate eligibility and enforces 500 overall/100 per window before promotion (`R/basketball_model.R:244–264`). Injury controls and add-ons use identical eligible training cohorts and a fixed 200-row minimum (`scripts/basketball_benchmark.R:146–194`). The failed first-window fits are retained, not silently dropped. Matched-reference and fallback-pipeline summaries are separate from own-cohort errors (`278–310`). The explanation of why fundamentals' lower own log loss is not a matched improvement is particularly useful (`BASKETBALL_V2_RESULTS.md:34–46`).

4. **Availability is not treated as omniscience.** The reader repairs naive Eastern timestamps conservatively and uses the latest global report no later than the fixed cutoff (`R/historical_availability.R:37–47,125–194`). Identity matching uses earlier boxes rather than target-game appearances (`88–108`). Unknown reports and unlisted players remain unknown. Both 240-minute conservation and 48-minute caps are enforced, and uncertain/unlisted replacement recipients are exposed as scenario assumptions (`R/basketball_injury_features.R:79–134`).

5. **The deployed behavior matches the negative result.** There are no new V2 fits to use; live preparation returns immediately when both references were retained (`R/basketball_live.R:34–47`). Source/configuration/input/evidence identities and the serialized checkpoint are verified on load (`R/basketball_model.R:288–318`). The app checks schedule freshness and tipoff around loading and caching (`app.R:636–720`), preserves the underlying original model identity alongside the release identity (`90–162`), and saves first issuance via `INSERT OR IGNORE` (`R/store.R:176–193`). The Guide expressly says the added inputs are inactive (`app.R:1083–1114`).

6. **Probability and points are kept conceptually separate.** Point pairs derive consistently from total and margin; invalid pairs fail rather than being clipped (`R/basketball_model.R:186–197`). Log loss/Brier/calibration are reported for probabilities (`200–226`). Score explanations say average final points including overtime and flag disagreement with the win favorite (`app.R:189–210`). There is no fabricated score interval or conversion of average margin into a win probability.

## Actionable findings and remaining work

### 1. The player tier is an exposure model, not validated replacement value

The five-game baseline averages observed minutes and uses each player's own points/usage per minute (`R/basketball_injury_features.R:22–76`). Missing minutes are reassigned in proportion to earlier minutes among broad G/F/C-compatible recipients (`100–114`). This cannot identify defensive impact, lineup interaction, usage-efficiency changes when a star sits, or who actually joins the rotation. Recent trades and long absences can also make an old five-game average a poor representation of the upcoming roster. For example, an already absent player's average exposure can decay toward zero despite substantial importance when available.

The implementation labels these limitations honestly and does not deploy the effect, so this is an evidence limitation rather than an active misleading penalty. Before any future promotion, obtain dated team membership and observed pregame rotation expectations, audit short/long absences and roster changes separately, and validate the resulting forecast increment on a newly locked cohort. Do not hand-assign player penalties or retrofit target minutes. Richer impact estimation is justified only if a separately planned test shows the simple proxy is inadequate and the requisite historical inputs are available.

### 2. Coverage failure leaves much of the basketball research unresolved

Player-history/style candidates issue only 497/1,230 development games; injury candidates issue 163/1,230. A full ten-game completeness requirement propagates individual source gaps into many later abstentions (`R/basketball_features.R:135–141,179–199`). All twelve target/block ablation records are correctly infeasible because no enriched specification was selected (`scripts/basketball_benchmark.R:197–210`; `BASKETBALL_V2_RESULTS.md:48`). Consequently, there is no measured attribution of useful predictive information to the requested blocks. The archive does establish an honest attempted comparison, but not that those blocks work or that they are universally useless.

For a future, separately frozen design, predeclare coverage diagnostics by team, month and missingness reason before modeling. Consider a predeclared staged comparison so an optional sparse player tier cannot prevent a sufficiently covered fundamentals comparison; preserve this experiment's seven-way gate and all its results unchanged. Do not repair three games merely to cross 500 and reinterpret this sealed run as a new confirmation. A revised data/method experiment must receive its own identity and evidence label.

### 3. Calibration evidence is descriptive and does not establish portability

The calibration intercept/slope are point estimates; Wilson bin intervals use independent-binomial assumptions, while the bootstrap compares losses in fixed calendar weeks (`R/basketball_model.R:213–241`). The Guide correctly acknowledges repeated-team/date dependence (`app.R:1114`). A slope near one in the examined season is reassuring internal evidence, but does not establish calibration for the upcoming season, early-season roster transitions, neutral sites or the sparse injury-eligible subset. Only the retained references receive assessment rows, as the locked plan requires (`scripts/basketball_benchmark.R:255–274`); enriched challengers have no assessment claim.

Before a future release, prespecify a small set of meaningful reliability/coverage slices and uncertainty for calibration parameters in the prospective protocol. Report uncertainty and abstentions even when results are disappointing. Do not recalibrate or choose features using these already examined assessment outcomes. An interval for a single final score would require separate distributional validation; withholding it now is correct.

### 4. A future 1,000-fixture cohort is a documented policy, not yet a completed evaluator

The current evaluator preserves first eligible issuance per game/model and reports all resolved saved forecasts (`R/diagnostics.R:154–234`). Coverage records preserve observed scheduled pairs (`R/store.R:210–248`), but there is no executable V2 enrollment record fixing the post-lock cohort start, its first 1,000 consecutive scope fixtures, horizon-specific withheld records and completion state. In particular, unsuccessful forecasts initially use a generic unavailable identity (`app.R:848–851`), whereas successful forecasts get actual model/tier/horizon identities (`863–879`). Future analysis cannot simply group those rows and assume it has one complete fixed-horizon cohort.

No enriched model is active, and `PRODUCT.md` explicitly postpones a new prospective cohort until an actual promoted release. This is therefore pending release infrastructure, not evidence that today's active original forecasts are numerically wrong. Before promotion, add and test immutable enrollment keyed by event/release/horizon independently of whether issuance succeeded. Preserve a stable unavailable reason and cohort index; freeze the first 1,000 observed scope fixtures and report cancellations/exclusions separately. Existing post-tipoff and first-issuance safeguards should remain.

## External evidence limits

The five historical PDF reconciliations documented in `BASKETBALL_V2_AVAILABILITY.md:19–34` are useful bounded checks; they are not universal status-cell verification or proof of when those reports were publicly accessible. Prior-game-date replay cannot reconstruct completion, correction and source-arrival timestamps. A once-per-day archive refresh can miss intraday injury changes (`R/basketball_injury_features.R:225–232,308–352`). Independent publication logs, verified identities/membership and prospective observation are needed to close those gaps. More unit tests or a higher review grade cannot supply them.

The appropriate disposition is to keep the original forecasts active, keep the V2 evidence sealed, and describe the new machinery as evaluated research that did not qualify a replacement. That is what this revision does.

## Re-review addendum — November 5, 2026

Corrected revision reviewed: `8e6a7ac707290501c5fafd9f43761e64ae5a80c1`. Original assessment above remains **89/100** for `a4d4b41`. Using exactly the same rubric and weights, my corrected-artifact score is **91/100**.

| Original criterion | Weight | Original | Revised |
| --- | ---: | ---: | ---: |
| Basketball signal, availability and replacement validity | 20 | 16 | 17 |
| Chronological construction and experiment discipline | 20 | 19 | 19 |
| Fair comparison, coverage and strength of evidence | 20 | 17 | 17 |
| Probabilities, expected scores and calibration | 15 | 13 | 13 |
| Operational behavior, persistence and reproducibility | 15 | 14 | 15 |
| Truthful, understandable explanations and scope | 10 | 10 | 10 |
| **Total** | **100** | **89** | **91** |

The operational deduction in finding 4 is resolved at this revision. Durable lock identity, immutable ranks, independent target/horizon observations, and first-issuance uniqueness are implemented in `R/prospective.R:19–35,75–153`. Enrollment obtains a database write reservation before assigning ranks; the evaluator separates the first 1,000 members from later fixtures and reports never-observed horizons, withholding, exclusions and pending outcomes (`168–218`). App enrollment precedes inference, and win/score attempts are made independently (`app.R:867–908`). Actual forecasting-model identities remain separate from the cohort lock. Cold-session resume preserves the existing unique lock during artifact loss and refuses ambiguous deployments (`R/prospective.R:38–54`); missing/changed artifacts cannot issue (`135–138`). This supplies the concrete collection boundary previously missing, without fabricating old observations.

Basketball validity gains one point for the separate runtime scenario correction. `R/rotation_allocation.R:37–134` models shared recipient capacity jointly and uses residual rerouting, rather than declaring a feasible rotation impossible because a flexible recipient was allocated too early. Canonical ID ordering makes row permutations reproducible. The adapter retains timing/identity/uncertainty checks and the unchanged fitted association effects (`137–213`). This improves mathematical feasibility under the declared G/F/C assumptions; it does not validate the projected rotation or player value. The sealed historical injury allocator remains unchanged, so this correction cannot repair its historical eligibility counts or support an injury promotion.

My own offline rerun passed five test files with exit 0: `test_prospective.R`, `test_rotation_allocation.R`, `test_app_prospective.R`, `test_app_v2.R`, and `test_artifacts.R`. Checks include rank 1,000 versus outside-cohort membership, hand-computed score errors, first-score preservation on win recovery, early/final120 separation, retained withholding reasons/source metadata, actual-backend Shiny enrollment before inference, cold artifact outage, role-capacity counterexamples, conservation and row-order invariance. I also loaded the sealed V2 artifact successfully with both frozen references retained. A Git comparison against `a4d4b41` showed no changes under `data/`, or in the original model/score/rotation sources, sealed V2 data/feature/injury/model sources, or benchmark driver. No historical fitting, assessment rerun or network request was performed.

I read the updated ungraded browser record and inspected the final cohort screenshot. It visibly reports two enrolled fixtures, two pending early issuances per target, no final120 observations and no performance claim. The actual `06:59:59Z` lock and browser operation are the coordinator's reported observations; my own integration checks used temporary databases. I did not rerun the full 22-file verifier or conduct a live browser/device journey.

The other deductions remain. Matched development coverage and calibration evidence are unchanged. Broad roles, recent exposure, uncertain/unlisted participation, defensive impact, roster changes and usage redistribution still limit basketball interpretation. Historical timestamps still lack independently logged publication availability. The new cohort measures the retained deployed pipeline on fixtures this computer observes; it is not an enriched-model trial or a completed future validation. Future substantive deployment changes need an explicit new protocol identity/lock, while cosmetic changes should retain the cohort. The corrections document usefully distinguishes the exact tested interaction and preserved historical schema/template limitations from later runtime fixes. None of these repairs warrants changing the frozen model choice or claiming better forecast accuracy.
