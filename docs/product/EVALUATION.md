# Saved-forecast evaluation definitions

Defined November 16, 2026 before publishing these analyses. This is descriptive
reporting, not a model-selection experiment. It does not change the frozen models,
training cutoffs, betting gates or historical predictions.

- Unit: one unique game ID with matching teams and scheduled tipoff. Ambiguous
  duplicates are excluded rather than selected using the outcome.
- Eligible forecasts: original saved or verified recovered pregame estimates,
  with target, model identity and a valid issuance before the matching tipoff.
  Rebuilt DARKO estimates and Team replays are separate evidence.
- Final: verified, non-tied positive integer scores. Latest corrected final is used
  for forecast diagnostics; saved betting settlements retain their own audit policy.
- Winner accuracy: probabilities above 50% select home, below 50% select away;
  exactly 50% has no directional pick. Probability metrics still include 50–50.
- Score error: actual minus forecast. Bias is its mean; absolute error ignores sign.
  Margin and total require a valid saved score, independent of win-target coverage.
- Daily recap: selected date, or latest completed date in the filtered view.
  Same-game win and score comparisons have separate common-game cohorts.
- Probability evaluation: Brier error and natural-log loss; lower is better.
  Endpoint probabilities are clipped to [0.000001, 0.999999] for finite log loss only.
- Calibration: five fixed 20-percentage-point home-probability bands, with 100%
  included in the final band. Show count, mean forecast and actual home-win rate.
  These are sample descriptions, not confidence intervals or superiority tests.
- Expected home wins: sum of unrounded probabilities; actual home wins: count.
- Model timing: same games do not mean identical information. Report issuance
  gaps rather than silently claiming forecasts were synchronized.
- Market comparison: use only the original pregame model/market pair captured
  together with matching identity and valid source chronology. Never replace its
  prices with closing odds. This cohort differs from the latest Archive forecast.
  A synchronized Team/market record is not assumed to exist.
- Biggest misses: larger absolute error of margin and total; show both errors.
  Do not infer injuries, shooting luck or another basketball cause from scores alone.

Model changes require their own chronological out-of-sample experiment. Do not tune
these reporting definitions to improve the displayed record.
