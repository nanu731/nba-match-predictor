# Basketball V2 results

Selected win reference/specification: **frozen_reference**. Selected expected-score reference/specification: **frozen_reference**.

This is a fixed retrospective comparison of three previously examined seasons. It is not a fresh holdout or evidence of future forecast accuracy. Expected final points include overtime; they are conditional averages, not exact scores, ranges or a score-derived probability.

The fixed design was recorded before fitting. Separate win/score selection uses the common eligible fixtures across all seven core candidates in the original three expanding 2024–25 windows. Training-only transforms and season weights are applied, signed features are mirrored, and totals remain symmetric. Whole calendar weeks are resampled 500 times. The first candidate within one paired standard error of the best must also pass the fixed practical-gain and per-window gates to replace the frozen reference. Failed or incomplete candidates cannot win. The 2025–26 season enters once after all core and injury choices are locked.

Common development games: win 497; score 497, against the fixed minimum of 500. The three windows contain 137, 217 and 143 common fixtures, each above the separate 100-game window minimum. Both targets therefore report **no_eligible_champion** and retain the frozen reference. No enriched candidate is declared best or promoted; the threshold and candidate roster remain unchanged.

| Split | Target | Specification | Issued / observed | Own primary error | Matched reference difference | Fallback pipeline primary error |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| development | win | frozen_reference | 1230 / 1230 | 0.60463 | 0.00000 | 0.60463 |
| development | win | ridge_legacy | 1230 / 1230 | 0.60457 | -0.00006 | 0.60457 |
| development | win | ridge_fundamentals | 1016 / 1230 | 0.60061 | 0.00299 | 0.60710 |
| development | win | ridge_player_history | 497 / 1230 | 0.60894 | 0.00912 | 0.60832 |
| development | win | ridge_style | 497 / 1230 | 0.60915 | 0.00932 | 0.60840 |
| development | win | xgboost_style | 497 / 1230 | 0.60750 | 0.00768 | 0.60774 |
| development | win | random_forest_style | 497 / 1230 | 0.62956 | 0.02974 | 0.61665 |
| development | win | injury_control | 163 / 1230 | 0.64791 | 0.01089 | 0.60607 |
| development | win | injury_addon | 163 / 1230 | 0.64463 | 0.00761 | 0.60564 |
| development | score | frozen_reference | 1152 / 1230 | 9.30789 | 0.00000 | 9.30789 |
| development | score | ridge_legacy | 1152 / 1230 | 9.31273 | 0.00484 | 9.31273 |
| development | score | ridge_fundamentals | 1016 / 1230 | 9.21784 | -0.06962 | 9.24649 |
| development | score | ridge_player_history | 497 / 1230 | 9.61509 | 0.06367 | 9.33536 |
| development | score | ridge_style | 497 / 1230 | 9.61466 | 0.06324 | 9.33518 |
| development | score | xgboost_style | 497 / 1230 | 9.61183 | 0.06040 | 9.33395 |
| development | score | random_forest_style | 497 / 1230 | 9.75778 | 0.20636 | 9.39692 |
| development | score | injury_control | 163 / 1230 | 8.54708 | 0.01976 | 9.31069 |
| development | score | injury_addon | 163 / 1230 | 8.75116 | 0.22383 | 9.33956 |
| assessment | win | frozen_reference | 1230 / 1230 | 0.59798 | 0.00000 | 0.59798 |
| assessment | score | frozen_reference | 1151 / 1230 | 9.57307 | 0.00000 | 9.57307 |

Win primary error is log loss; score primary error is mean per-team absolute point error. Own coverage differs, so own errors must not rank feature bundles. Selection and paired differences use matched games. The JSON and per-game CSV retain every observed candidate row, eligibility, withheld reason, per-window results, calibration-bin counts/Wilson intervals/intercept/slope, secondary score errors and fallback coverage.

On the 1,016 development games shared by `ridge_fundamentals` and the frozen reference, the win log-loss difference (candidate minus reference) is **+0.002990139190**: worse on those matched games, with a seven-day block-bootstrap 95% interval of **−0.002382713455 to +0.009115069561**. Its apparently lower own-cohort log loss in the table must not be compared with the reference's larger cohort. The matched score-MAE difference is **−0.069616679055 points per team**, with interval **−0.192901283951 to +0.074963357959**. That numerical gain is below the fixed 0.10-point practical threshold and its interval includes zero. These are descriptive matched comparisons, not a promotion or a replacement for the failed all-candidate coverage gate.

The single post-selection 2025–26 assessment retains the references. The archived win reference issues **1,230 / 1,230** predictions: log loss **0.597983030109**, Brier **0.205941660749**, favored accuracy **0.682926829268**, calibration intercept **0.031183828108** and slope **1.055677405883**. The separately reconstructed original score reference issues **1,151 / 1,230** point pairs, withholding 79 for its original minimum-history rule: team MAE **9.573065843211**, team RMSE **12.053663790522**, total MAE **15.313792238111**, margin MAE **11.387412244357**, home bias **+0.351682669570** and away bias **−0.003059965783** points. The score reconstruction uses 2,301 original eligible development rows through 2025-04-13. Full saved precision and per-game evidence are in the separate benchmark JSON/CSV; the assessment is retrospective and supplies no enriched-challenger result.

The frozen win reference uses archived original out-of-sample predictions. The frozen score reference has archived 2024–25 validation only (1,152 eligible of 1,230 observed). Its 2025–26 assessment is explicitly a reconstruction of the original selected fixed OLS specification fitted only through 2025-04-13, not archived issuance and not the deployed all-history fit. Original model code and artifacts remain unchanged.

Source coverage: 3689 team-box games and 3520 player-box games out of 3,690 indexed fixtures. Missing indexed boxes are not skipped in required windows. Every requested ID has an audited attempt; missing source coverage remains visible. Historical replay means strictly earlier game dates, not verified midnight completion or source-arrival timestamps.

Injury promotion is **FALSE for both targets**. There are 221 injury-eligible development pairs, but only **163 pairs have issued predictions from both the matched control and add-on**. In window 1, each target has 198 eligible training games, below the fixed 200-game requirement; both fits fail explicitly and all 58 otherwise injury-eligible validation pairs are withheld. Windows 2 and 3 issue 98 and 65 matched pairs. Thus 221 describes eligibility, not successful paired issuance, and the fixed 300-game development requirement and complete-fit requirement are unmet.

The optional injury comparison uses one same-family core control and one additive specification on exactly identical eligible training/assessment cohorts, with no tuning. It requires 300 matched development games and 200 training games per window, a paired 95% loss-difference upper bound below zero, a fixed practical gain and bounded window regressions. Missing/unsubmitted/stale/ambiguous reports are unavailable, never healthy. Lagged exposure and replacement proxies are conditional scenarios, not causal impact, confirmed lineups or assigned participation probabilities. Live injury forecasts additionally require a matching fresh observed report in the final 120 minutes before tipoff; otherwise the application explicitly falls back to core/frozen.

Six fixed block diagnostics are recorded per target in data/basketball_v2_ablation.json. All twelve target/block records are explicitly infeasible because no enriched core specification was selected; no diagnostic models were fitted and no diagnostic result was used for reselection. These diagnostics never select or tune the model. The priors/opponent-adjustment diagnostic keeps the same specification and original full-spec training/validation cohorts while substituting raw previous-ten rates for shrunk/adjusted rates and recomputing the three raw style products. Other blocks remain unchanged. It diagnoses joint shrinkage/opponent processing, not causal effects; any undefined raw input makes the diagnostic infeasible rather than silently changing its cohort.

No new V2 core or injury weights are deployed or refitted: both targets retain their existing frozen artifacts, unchanged. The V2 artifact records that fallback decision and the historical checkpoint through 2026-04-12. The serialized artifact includes the same-source historical feature checkpoint for efficient prospective updates, with no dependency on a local raw/derived cache. The loader verifies exact required source/config/input/frozen identities, the serialized model and saved prediction/ablation evidence. Inference refuses dates on or before that cutoff, unknown inputs, unsupported games and invalid points. Frozen-reference targets return an explicit fallback requirement; the application owns schedule freshness and pre-tipoff checks. Linear explanations reconstruct actual log-odds/point sums; tree displays report feature context without invented attribution. Probability and expected-score favorites can disagree.

Prospective evidence remains uncollected. The design calls for the first 1,000 consecutive observed eligible-scope fixtures after actual lock, counting withheld forecasts and preserving first issuance per event/version/horizon without optional stopping. Reviewer grades evaluate the artifact, not future accuracy.

Runtime: 72.1 seconds. Fitting/development failure records: 4; final refit failure records: 0. Full reasons are retained in the benchmark JSON.
