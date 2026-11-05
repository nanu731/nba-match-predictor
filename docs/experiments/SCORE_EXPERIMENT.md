# Exploratory expected-final-score experiment

Selected **ols** using development data only. Lowest measured development MAE: **ols**. This is an experimental point preview, not validated future accuracy or a confirmatory release.

The target is recorded final points including overtime. Home and away points determine total and home-minus-away margin. An expected score is an average; rounded averages may tie. No simulations, ranges or score-derived win probabilities are supplied.

## Design and data boundaries

The ten fixed specifications in `data/score_design.json` were attempted on identical eligible fixtures in the existing three expanding 2024–25 windows, initially trained on 2023–24. All games receive equal training weight. Failed methods remain in the report and prediction record and cannot win selection. There were no setting searches or outcome-driven retries.

2025–26 outcomes were excluded from development feature construction, fitting and selection. After selection, only the selected specification was refitted on all three examined seasons for the deployment draft. Those data are not a fresh score-model test; no 2025–26 score evaluation is reported.

Inputs include only completed regular-season games on earlier game dates. All fixtures on a date are read before any result from that date updates features. Historical dates do not establish verified midnight completion or source-arrival times. NBA Cup championship games are excluded. Injuries, news, lineups, possessions and player effects are absent.

Recent scoring means use up to ten previous current-season games and require at least five per team. Rating, margin, rest and back-to-back rules match the frozen feature builder. Ratings shrink halfway toward 1500 between seasons; scoring/margin windows and minimum-game counts reset. Only current-season scoring histories count toward score eligibility.

## Review clarification and original evidence

After review, metadata now explicitly distinguish fitting seed 20261104 from date-bootstrap seed 104. Bootstrap 104 was fixed in the implementation before the first run but omitted from the initial JSON; it has been retained. Several fixed engine settings that were already implemented are now explicit too. This is a documentation and validation correction after examining results, not a new preregistration, retuning or fresh independent test.

The reviewed rerun checks byte-identical saved predictions, identical selected fitted weights and selection, and unchanged numerical metrics (allowing only the original JSON rounding). No fitted predictions, hyperparameters, errors or bootstrap standard errors changed. Strict design equality checks now reject unsupported changes; the identity manifest now also includes the frozen benchmark that supplies validation windows.

Original benchmark preserved at `data/score_initial_benchmark.json` (SHA-256 `403e8114d7d9af32fb15605b98a084f25909274367c0e48d0d13fe7b46c6924f`), generated 2026-11-05T04:46:57Z. Original selection: **ols**. Original predictions SHA-256: `bd8d8b3a00eceb3bc3cc55496f19bd71730df6fe8532226c859d8e8033ae6762`.

## Algorithms

League mean uses training mean game total plus a through-origin signed venue-margin estimate (neutral venue = zero). Recent for/against averages each team's recent points scored with the opponent's recent points allowed; half of a training-estimated residual venue margin is added to one side and subtracted from the other.

OLS fits total on an intercept and the symmetric average recent combined total, and margin on signed venue, rating, recent-margin, rest and back-to-back differences, with no margin intercept. Ordinary least squares chooses weights that minimize squared numerical errors. Ridge uses the same standardized inputs with fixed 0.01 coefficient penalty and an unpenalized total intercept. Training-only standardization keeps the ridge penalty comparable across inputs.

Poisson and Gamma log-link regressions fit stacked per-side points with a shared scoring environment and opposite signed venue/difference terms. These are numerical point models; Poisson's mean–variance assumption need not describe actual basketball scoring. Logistic regression is unsuitable for this numeric target: the frozen logistic classifier predicts who wins, not how many points either team scores.

Random forest (200 trees, depth 4, minimum node 40), shallow boosting (80 rounds, depth 2, rate 0.05, lambda 5, minimum child weight 30), and a three-unit neural network (decay 1, maximum 300 iterations) fit separate total/margin regressions. Forest mtry is the smaller of 2 and the available input count. Regression targets are standardized on training only. Mirrored margin training and opposite-perspective averaging enforce symmetry. Fixed blend averages OLS and boosted points equally. Fitting seed is 20261104; neural nonconvergence fails without a retry.

For every method, swapping team and venue perspective preserves total and negates margin; neutral sites have zero venue boost. Singular fits and nonfinite/negative predictions fail; outputs are never clipped or silently replaced.

## Development results

Observed validation fixtures: 1230; eligible: 1152; withheld for fewer than five earlier current-season games: 78.

Primary metric is average per-team absolute error in points; lower is better. RMSE is per-team root mean squared error. Bias is predicted minus recorded points. The paired standard error resamples whole dates 500 times (seed 104) against the best mean-MAE candidate. The first candidate in declared simplicity order within one paired standard error of that best is selected; this is a simplicity rule, not a significance or release test.

| Method | Status | Team MAE | Team RMSE | Total MAE | Margin MAE | Home / away bias | Paired SE | Within one SE |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| league_mean | success | 10.201 | 12.755 | 15.857 | 12.655 | 0.393 / 0.105 | 0.094 | FALSE |
| recent_for_against | success | 9.459 | 11.816 | 14.929 | 11.415 | 0.197 / -0.291 | 0.031 | FALSE |
| ols | success | 9.308 | 11.654 | 14.929 | 10.937 | 0.182 / -0.241 | 0.000 | TRUE |
| ridge | success | 9.308 | 11.654 | 14.929 | 10.938 | 0.174 / -0.229 | 0.001 | TRUE |
| poisson | success | 9.309 | 11.656 | 14.939 | 10.931 | 0.170 / -0.252 | 0.004 | TRUE |
| gamma | success | 9.309 | 11.656 | 14.939 | 10.932 | 0.170 / -0.249 | 0.004 | TRUE |
| random_forest | success | 9.380 | 11.732 | 14.991 | 11.082 | -0.332 / 0.040 | 0.032 | FALSE |
| xgboost | success | 9.357 | 11.711 | 14.941 | 11.053 | -0.150 / -0.083 | 0.030 | FALSE |
| neural_net | success | 9.334 | 11.679 | 14.955 | 10.952 | 0.089 / -0.224 | 0.016 | FALSE |
| fixed_blend | success | 9.316 | 11.663 | 14.925 | 10.955 | 0.016 / -0.162 | 0.015 | TRUE |

| Method | Window | Eligible games | Team MAE | Team RMSE | Total MAE | Margin MAE | Home / away bias |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| league_mean | 1 | 311 | 10.269 | 12.636 | 16.421 | 11.623 | 1.196 / 1.775 |
| league_mean | 2 | 405 | 10.151 | 12.718 | 15.817 | 13.084 | 0.805 / -0.036 |
| league_mean | 3 | 436 | 10.200 | 12.873 | 15.492 | 12.992 | -0.562 / -0.954 |
| recent_for_against | 1 | 311 | 9.546 | 11.704 | 15.688 | 10.288 | -0.037 / 0.272 |
| recent_for_against | 2 | 405 | 9.364 | 11.780 | 14.468 | 12.029 | 0.077 / -1.017 |
| recent_for_against | 3 | 436 | 9.486 | 11.929 | 14.816 | 11.649 | 0.476 / -0.018 |
| ols | 1 | 311 | 9.459 | 11.642 | 15.693 | 10.158 | -0.167 / 0.212 |
| ols | 2 | 405 | 9.221 | 11.617 | 14.446 | 11.613 | -0.027 / -1.080 |
| ols | 3 | 436 | 9.281 | 11.697 | 14.832 | 10.865 | 0.625 / 0.214 |
| ridge | 1 | 311 | 9.460 | 11.642 | 15.692 | 10.156 | -0.163 / 0.237 |
| ridge | 2 | 405 | 9.222 | 11.618 | 14.449 | 11.612 | -0.029 / -1.060 |
| ridge | 3 | 436 | 9.280 | 11.697 | 14.830 | 10.869 | 0.604 / 0.211 |
| poisson | 1 | 311 | 9.469 | 11.652 | 15.707 | 10.178 | -0.208 / 0.197 |
| poisson | 2 | 405 | 9.213 | 11.612 | 14.452 | 11.588 | -0.046 / -1.085 |
| poisson | 3 | 436 | 9.285 | 11.699 | 14.843 | 10.859 | 0.641 / 0.202 |
| gamma | 1 | 311 | 9.469 | 11.651 | 15.706 | 10.175 | -0.205 / 0.202 |
| gamma | 2 | 405 | 9.213 | 11.612 | 14.452 | 11.589 | -0.044 / -1.085 |
| gamma | 3 | 436 | 9.285 | 11.700 | 14.843 | 10.861 | 0.637 / 0.205 |
| random_forest | 1 | 311 | 9.557 | 11.737 | 15.808 | 10.380 | -0.816 / 0.508 |
| random_forest | 2 | 405 | 9.263 | 11.681 | 14.441 | 11.674 | -0.473 / -0.738 |
| random_forest | 3 | 436 | 9.363 | 11.776 | 14.920 | 11.034 | 0.145 / 0.430 |
| xgboost | 1 | 311 | 9.541 | 11.731 | 15.797 | 10.408 | -0.478 / 0.356 |
| xgboost | 2 | 405 | 9.256 | 11.664 | 14.412 | 11.655 | -0.313 / -0.799 |
| xgboost | 3 | 436 | 9.319 | 11.740 | 14.821 | 10.954 | 0.235 / 0.270 |
| neural_net | 1 | 311 | 9.465 | 11.650 | 15.738 | 10.119 | -0.214 / 0.070 |
| neural_net | 2 | 405 | 9.271 | 11.669 | 14.467 | 11.670 | -0.161 / -1.020 |
| neural_net | 3 | 436 | 9.300 | 11.708 | 14.849 | 10.878 | 0.538 / 0.305 |
| fixed_blend | 1 | 311 | 9.491 | 11.668 | 15.736 | 10.231 | -0.323 / 0.284 |
| fixed_blend | 2 | 405 | 9.223 | 11.621 | 14.423 | 11.595 | -0.170 / -0.939 |
| fixed_blend | 3 | 436 | 9.277 | 11.697 | 14.813 | 10.878 | 0.430 / 0.242 |

## Failures and deployment limits

No candidate fitting or development prediction failures occurred.

The selected refit uses 3452 eligible games through 2026-04-12. Prediction dates at or before that training cutoff are withheld. The application must additionally verify schedule, regular-season/Cup scope, source coverage/freshness and pre-tipoff issuance; the score function verifies dates, teams, venue, current-season minimum history and finite nonnegative outputs.

`load_score_model()` verifies the model SHA-256 against the separate benchmark and requires all source, configuration, benchmark-script, historical-input and validation-window-source identities, and verifies the saved prediction-evidence hash before application use. This detects accidental staleness; it is not a signed security guarantee. Prediction failures return an explicit unavailable state. The saved CSV retains each eligible candidate/window prediction or failure. JSON retains window coverage, full metrics, failures, settings, versions and artifact hashes.

Scores and the frozen win forecast are separate estimates and may favor different teams. They must be disclosed without forcing agreement. Prospective cohort size, frozen issuance policy, reliability thresholds and any future distribution/release gates remain unresolved in `docs/experiments/SCORE_MODEL_PLAN.md`.
