# Scripts

Run scripts from the repository root so `R/` and `data/` references resolve.
Start the app through [app.R](../app.R) or the root launcher, not a benchmark.
No script installs packages automatically.

## Verification and descriptive checks

| Script | Purpose |
| --- | --- |
| [verify.R](verify.R) | Complete offline regression suite and artifact checks |
| [diagnostics.R](diagnostics.R) | Separate descriptive diagnostics; no model reselection |

## Cloudflare publishing

| Script | Purpose |
| --- | --- |
| [export_cloudflare.R](export_cloudflare.R) | Export verified fixed parameters and independent parity fixtures; no fitting |
| [export_cloudflare_sleeper.R](export_cloudflare_sleeper.R) | Read-only export of the existing dated public snapshot into ignored launch state |
| [verify_cloudflare_live.R](verify_cloudflare_live.R) | Compare prepared current-slate outputs against unchanged R inference |

The [Cloudflare app](../cloudflare/README.md) owns the hosted code, configuration,
bootstrap and Node tests. Launch scripts do not retrain or reselect the models.

## Explicit data collection

| Script | Purpose |
| --- | --- |
| [fetch_history.R](fetch_history.R) | Historical results; `--cached` audits saved snapshots without downloading |
| [fetch_basketball.R](fetch_basketball.R) | Reconciled historical team/player boxes |
| [fetch_availability_history.R](fetch_availability_history.R) | Audited historical availability snapshots |

Collection scripts can access public sources and write normalized data. They are
not required to open the checked-in model. Routine feed updates are handled by
the running app, with bounded requests and cache preservation.

## Frozen experiment drivers

| Script | Recorded study |
| --- | --- |
| [benchmark.R](benchmark.R) | Original win comparison |
| [score_benchmark.R](score_benchmark.R) | Original expected-score comparison |
| [rotation_pilot.R](rotation_pilot.R) | Player-minute association pilot |
| [basketball_benchmark.R](basketball_benchmark.R) | Separate basketball V2 comparison |

These files are preserved byte-for-byte as scientific evidence, not routine
maintenance commands. Some refuse to replace sealed results; others are
historical reproduction drivers that can refit/write files. Do not run them
simply to refresh the app or reorganize documentation.

Their report writers may use former root-level Markdown output names. Current
readable reports are in [the experiment index](../docs/README.md#experiments).
Changing frozen drivers or inputs invalidates integrity checks; a new
prediction-changing experiment requires its own plan and evidence.
