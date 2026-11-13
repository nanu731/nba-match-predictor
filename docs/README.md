# Documentation

Start with the [model guide](guides/MODEL_GUIDE.md) for the running algorithms, or
the [latest results](experiments/BASKETBALL_V2_RESULTS.md) for the fixed comparison.
[The repository landing page](../README.md) covers startup and the directory map.

## Guides and product

| Document | Purpose |
| --- | --- |
| [Model guide](guides/MODEL_GUIDE.md) | Win/score equations, inputs, and limitations |
| [Archive coverage](guides/ARCHIVE.md) | Opening-night scope, team filters, saved records, historical replays and gaps |
| [Launch status](guides/LAUNCH.md) | Free-hosting options, address status, and deployment requirements |
| [Detailed project history](guides/PROJECT_HISTORY.md) | Complete earlier landing-page content and implementation history |
| [Publication history](guides/PUBLICATION_HISTORY.md) | Email-private GitHub publication and original-to-published commit lookup |
| [Product requirements](product/PRODUCT.md) | Scope, source contracts, and shelved work |
| [Visual design](product/DESIGN.md) | Implemented layout, styling, and accessibility decisions |

## Research

| Document | Purpose |
| --- | --- |
| [Basketball inputs](research/BASKETBALL_RESEARCH.md) | Published methods and the improvement sequence |
| [Availability audit](research/BASKETBALL_V2_AVAILABILITY.md) | Report timing, identity, source reconciliation, and conditional proxies |
| [Underdog research](research/UNDERDOG_RESEARCH.md) | Upset mechanisms, candidate signals, and a separate evaluation roadmap |
| [Bet-selection research](research/BET_SELECTION_RESEARCH.md) | Moneyline, spread and total value; calibration, uncertainty and prospective evaluation |
| [Sharp-bettor practices](research/SHARP_BETTING_RESEARCH.md) | Practitioner evidence on price targets, execution, exposure and uncertainty-aware selection |

## Experiments

| Study | Plan | Results and follow-up |
| --- | --- | --- |
| Basketball V2 | [Locked comparison](experiments/BASKETBALL_V2_PLAN.md) | [Results](experiments/BASKETBALL_V2_RESULTS.md), [corrections](experiments/BASKETBALL_V2_CORRECTIONS.md) |
| Expected scores | [Evaluation roadmap](experiments/SCORE_MODEL_PLAN.md) | [Score experiment](experiments/SCORE_EXPERIMENT.md) |
| Upset Watch | [Prospective comparison protocol](experiments/UPSET_WATCH_PLAN.md) | Local draft; no prospective performance claim |
| Profit picks | [Prospective betting policy](experiments/BETTING_POLICY.md) | Current-season collection and fixed paper trials; no established profit claim |
| Rotation associations | [Fixed design](../data/rotation_design.json) | [Rotation experiment](experiments/ROTATION_EXPERIMENT.md) |

Original win evidence is indexed in [data](../data/README.md). Independent AI
review records are grouped under [reviews](../reviews/README.md).

## Relocation and reproducibility

Former root-level documents now live in the folders above, retaining recognizable
base filenames. The complete former root README is preserved as
`guides/PROJECT_HISTORY.md`. Navigable Markdown links have been updated.

Frozen source, settings, weights, normalized data, predictions, and integrity
manifests have not been changed or moved. Old filenames in sealed JSON or
historical citations describe the original study layout. Archived report writers
retain their original output names; this organization did not rerun a study.
