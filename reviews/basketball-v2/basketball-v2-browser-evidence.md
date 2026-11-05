# Basketball V2 browser and verification evidence

Observed by the coordinating agent on November 5, 2026, about 06:31 UTC, against
application commit `a4d4b41`. This is an ungraded verification record, not an
independent expert assessment or predictive-performance claim.

- The loopback app at `http://127.0.0.1:3847/` loaded both scheduled games and
  current results through November 4. Cards visibly identify original win/score
  models as retained, with experimental expected scores and actual team logos.
- All four visible team images loaded. Full adjacent team names remain visible.
- The first game's explanation identifies the fitted win signals and explains
  that total/margin regressions estimate average points. Injuries remain excluded;
  neither exact scores nor score intervals are claimed.
- Guide visibly states 497 common development games against the fixed 500 gate,
  221 injury-eligible / 163 issued pairs against 300 required, no promotion,
  examined-season limitations, and the retained-artifact/checkpoint cutoff.
- Expanded Guide rendered all candidate coverage/matched/fallback metrics and
  the selected reference's 1,230-game calibration table. The existing live ledger
  displayed 14 resolved original-model forecasts; this tiny changing count is not
  a V2 accuracy result.
- At a 375 × 812 browser viewport, document width was 364 pixels, including while
  the metrics table was expanded. No document overflow or Shiny output error was
  observed. The temporary viewport override was reset.
- Screenshots are local ignored artifacts: `artifacts/basketball-v2-desktop.png`
  and `artifacts/basketball-v2-mobile.png`. Phone screenshot shows the game-card
  region. This was browser emulation, not a physical-phone or screen-reader test.

`Rscript scripts/verify.R` completed all 19 test files with exit 0 after the sealed
comparison. This includes original artifact integrity, source arithmetic and
publication rollback, strictly lagged features, injury timestamp/identity and
rotation checks, model symmetry/persistence/selection, live fallback/request
limits, and Shiny flows. The final wording/actual-artifact Guide additions were
subsequently verified with `tests/test_app_v2.R` by App & Integration; they do not
change feature/model implementations. The known restricted-process Sass cache
warning was non-blocking. Original and V2 integrity checks passed again without
rerunning the historical assessment.

No new V2 weights are active. The no-fit path avoids unnecessary box downloads
and feature replay. One current-season player-box gap was retained when an
optional raw-cache warmup rejected malformed provider minutes/identity; it does
not change the active original inputs. Two unexpected untracked `* 2.csv` files
have unverified origin and were preserved untouched, excluded from fitting,
manifests and commits.

## Post-study runtime verification

Application correction commit `613208b` adds the joint conditional allocation and
the independent fixed prospective collector. The complete 22-file verifier passed
with exit 0 after these runtime changes. The final app-level cold-outage and
early/final120 tests passed separately after their assertions were consolidated.
Root's real-backend Shiny integration test also passed in verifier-local scope:
score-only issuance preceded win recovery without changing membership or first
score, with the cohort asserted present inside the predictor before inference.
All test databases were temporary. The restricted-process Sass cache warning
remained non-blocking. The original and V2 artifact checks still pass; a Git diff
against `a4d4b41` shows no changes in the sealed model/feature/rotation sources,
weights, predictions or benchmark.

The real browser created its actual durable lock at **2026-11-05T06:59:59Z**.
At **07:00:00Z**, fixtures `401909936` and `401909937` acquired ranks 1 and 2.
Each has separate early win and score issuance with original actual model IDs.
The SQLite record and visible Guide agree: 2 of 1,000 enrolled, two pending early
forecasts for each target, zero final120 observations yet, and no new-cohort
performance claim. Earlier ledger rows are explicitly outside the new cohort.
This is a collection start, not completed future validation.

Corrected screenshots use distinct filenames so the initial review evidence is
preserved: `artifacts/basketball-v2-final-desktop.png`,
`artifacts/basketball-v2-final-cohort.png` and
`artifacts/basketball-v2-final-mobile.png`. All three were captured. The final
375px Today and Guide checks showed 364px document width and no Shiny output
errors; the viewport override was reset. The working Today view remains open.
