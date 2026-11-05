# R modules

[app.R](../app.R) loads these modules from the repository root. Source filenames
remain stable because frozen experiments verify their exact paths and contents.
Research modules are not automatically active in the displayed predictor.

## Data and live context

| Module | Responsibility |
| --- | --- |
| [data.R](data.R) | ESPN schedules, results, news, and team metadata |
| [sleeper.R](sleeper.R) | Reported player availability and bounded refresh |
| [basketball_data.R](basketball_data.R) | Reconciled team/player boxes and safe publication |
| [historical_availability.R](historical_availability.R) | Archived report timing, identity, and coverage |
| [basketball_live.R](basketball_live.R) | Research context, incremental state, and fallbacks |

## Models and basketball calculations

| Module | Responsibility |
| --- | --- |
| [model.R](model.R) | Original win features, candidates, selection, and inference |
| [score_model.R](score_model.R) | Experimental total/margin models and validation |
| [basketball_features.R](basketball_features.R) | Lagged efficiency, pace, workload, player history, and style |
| [basketball_model.R](basketball_model.R) | Fixed V2 comparison and verified inference |
| [basketball_injury_features.R](basketball_injury_features.R) | Sealed historical injury/replacement experiment |
| [rotation.R](rotation.R) | Original player-minute association and archived scenario method |
| [rotation_allocation.R](rotation_allocation.R) | Post-study joint-capacity conditional UI scenario |

## Persistence and evaluation

| Module | Responsibility |
| --- | --- |
| [store.R](store.R) | SQLite feed cache and original forecast records |
| [prospective.R](prospective.R) | Fixed cohort and independent win/score first issuances |
| [diagnostics.R](diagnostics.R) | Calibration summaries and outcome reconciliation |
| [artifacts.R](artifacts.R) | Original frozen-evidence integrity checks |

The [model guide](../docs/guides/MODEL_GUIDE.md) explains the math. The
[test index](../tests/README.md) shows the corresponding checks.
