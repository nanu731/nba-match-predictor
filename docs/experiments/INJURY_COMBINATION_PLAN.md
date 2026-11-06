# Follow-up injury candidate screen

This follow-up is exploratory development. The 2024–25 outcomes have already
been examined. Preserve all prior studies, exclude 2025–26, and require fresh
observed-at-cutoff evidence before any public model change.

## Source and eligibility

Use the same official-derived two-hour report snapshots and strictly earlier
player boxes. Require both teams listed, unique names, known statuses, and
unique prior team/name matches for every **Out** row when computing workload.
Non-Out rows do not enter this confirmed-Out estimator. They remain unknown for
participation. A missing Out identity withholds workload even if its minutes
might be zero. A count-only candidate requires no player-box join.

For workload, use at least four valid boxes from the last five indexed same-season
games. Validate 240 minutes, participating-player usage and scoring, and require
positive-minute roster identities to agree with the latest earlier team observed.
The fourth-box rule is a separately named proxy that exposes missing history. A
scoring-rate replacement feature additionally requires the corrected joint
allocator. No rating is required to measure missing workload. Retain missingness
and fallback in each prediction.

## Fixed candidates

- **Out count**, **Lost minutes**, **Lost usage**, **Lost points share**, and
  **Replacement scoring rate** each use one signed feature and a fitted
  nonnegative adjustment on top of the team forecast.
- **Minutes + usage** averages the two fitted adjustments. **Usage + replacement**
  averages usage and replacement adjustments where both fit, using usage alone
  when no replacement can be computed. Averaging is on log-odds and margin
  scales and keeps the baseline in each combination once.
- **Workload + count fallback** uses the minutes/usage blend when workload is
  available and uses the independently trained Out count otherwise. The
  route is chosen by source availability alone.

Build earlier calibration predictions with the same expanding 2023–24 monthly
fits, then score the original three 2024–25 validation windows. Fit each component
on its own earlier eligible examples. Reuse the previous one-slope fitting and
error rules, including the diagnostic 30-game fitting floor. Score each policy
on its own paired sample and on a common sample for comparisons between
candidates, with the team-only baseline on exactly the same games. Also measure
full-slate fallback, nonzero changes and per-route coverage.

Carry forward the original 300 paired-game and 200 training-row floors, paired
seven-day uncertainty and practical gains (0.002 win log loss and 0.10
points/team score MAE), fold regression limits, and the separate margin check.
For a combination, all component fits used in a window must meet the
200-row requirement. A method clearing these retrospective gates is a
shadow-trial candidate. The public gate also requires true first-observed
timestamps and useful out-of-sample gains on consecutive new games at the same
cutoff. Scoring totals stay fixed.

[Prior trial results](INJURY_TRIAL_RESULTS.md).
[Minutes and player impact precedent](https://dunksandthrees.com/about/epm).
[Earlier minutes and depth-chart combination](https://fivethirtyeight.com/methodology/how-our-nba-predictions-work/).
[Forecast combination research](https://scholar.harvard.edu/files/stock/files/forecasting_with_many_predictors.pdf).
