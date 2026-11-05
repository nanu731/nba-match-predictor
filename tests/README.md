# Tests

Run [scripts/verify.R](../scripts/verify.R) from the repository root. It executes
the complete offline suite and checks saved artifact identities. Tests use
synthetic fixtures, mocked requests, or temporary databases; they do not install
packages, refresh feeds, or repeat the historical model assessment.

| Area | Test files |
| --- | --- |
| Parsing and result coverage | `test_data.R`, `test_records.R`, `test_coverage.R`, `test_basketball_data.R` |
| Cache and reported availability | `test_store.R`, `test_sleeper.R`, `test_historical_availability.R` |
| Original win/score/rotation | `test_models.R`, `test_scores.R`, `test_rotation.R`, `test_artifacts.R` |
| Basketball methods | `test_basketball_features.R`, `test_basketball_injury_features.R`, `test_basketball_models.R`, `test_basketball_live.R` |
| Joint conditional allocation | `test_rotation_allocation.R` |
| Outcome and prospective evaluation | `test_diagnostics.R`, `test_evaluation.R`, `test_prospective.R` |
| Shiny and integration | `test_app.R`, `test_app_v2.R`, `test_app_prospective.R` |

Implementations are indexed under [R](../R/README.md). Passing checks establish
tested behavior, not future forecast accuracy or real-device accessibility.
Independent review and browser evidence are under [reviews](../reviews/README.md).
