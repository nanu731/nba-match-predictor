# Datasets and model evidence

Versioned normalized inputs and saved evidence live here. Exact paths and hashes
are part of the frozen study contracts, so files are indexed instead of moved.

| Area | Main files | Read alongside |
| --- | --- | --- |
| Original win model | `history.csv`, `model.rds`, `model_selection.json`, `benchmark.json`, `benchmark_predictions.csv`, `artifact_manifest.json`, `source_audit.json` | [Model guide](../docs/guides/MODEL_GUIDE.md) |
| Expected scores | `score_model.rds`, `score_design.json`, `score_benchmark.json`, `score_initial_benchmark.json`, `score_predictions.csv` | [Score experiment](../docs/experiments/SCORE_EXPERIMENT.md) |
| Rotation association | `rotation_design.json`, `rotation_model.rds`, `rotation_benchmark.json` | [Rotation experiment](../docs/experiments/ROTATION_EXPERIMENT.md) |
| Team/player boxes | `basketball_team_boxes.csv`, `basketball_player_boxes.csv`, `basketball_source_audit.json`, `basketball_feature_dictionary.json` | [V2 results](../docs/experiments/BASKETBALL_V2_RESULTS.md) |
| Availability archive | `availability_history.csv`, `availability_history_audit.json`, `basketball_injury_dictionary.json` | [Availability audit](../docs/research/BASKETBALL_V2_AVAILABILITY.md) |
| V2 comparison | `basketball_v2_design.json`, `basketball_v2_model.rds`, `basketball_v2_benchmark.json`, `basketball_v2_predictions.csv`, `basketball_v2_ablation.json` | [Plan](../docs/experiments/BASKETBALL_V2_PLAN.md), [results](../docs/experiments/BASKETBALL_V2_RESULTS.md), [corrections](../docs/experiments/BASKETBALL_V2_CORRECTIONS.md) |
| Descriptive diagnostics | `diagnostics.json` | [Evaluation modules](../R/README.md#persistence-and-evaluation) |

CSV files contain tables. JSON records settings, metrics, dictionaries, or audits.
RDS files are serialized R objects loaded by the application.

## Local-only state

The following are ignored by Git and are not distributed:

- `cache/`: raw responses and retained source snapshots.
- `predictor.sqlite` and sidecar files: live cache, forecasts, and actual cohort.
- `live_*.rds`: current operational state caches.
- `local-backups/`: preserved duplicate CSVs of unverified origin, excluded from
  every model input and integrity manifest.

Do not hand-edit frozen artifacts to make a check pass. Historical filenames
inside saved JSON remain as recorded; [the documentation index](../docs/README.md)
gives current document locations. Source access does not itself establish
redistribution rights.
