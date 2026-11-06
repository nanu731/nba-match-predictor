# Follow-up injury screen results

**The medical Out count is the first candidate for a prospective win trial.**
It cleared the historical screening thresholds in an already inspected
development season. None of the twelve policies cleared the score gate.
The public predictor still uses the team-only model.

The [original combination plan](INJURY_COMBINATION_PLAN.md),
[relative-count diagnostic](INJURY_COUNT_DEVIATION_PLAN.md), and
[medical-count diagnostic](INJURY_MEDICAL_COUNT_PLAN.md) specify the
experiments. The runner is `scripts/injury_combination.R`. Its two modes,
`audit medical` and `compare medical`, produce a local coverage audit,
per-game predictions, and the comparison JSON.

## Results

The 2024–25 slate contains 1,230 games. The report lists both teams in 1,218,
and prior boxes and Out identities support the workload features on 341.
The paired sample for each policy intersects its coverage with team score
eligibility so the win and score diagnostics share games. Each row compares
with the team-only model on those same games. Lower error differences are
better. The additional common-sample comparison uses 322 games across all
policies.

| Candidate | Paired games | Win log-loss change | Spread MAE change | Points/team MAE change | Historical win gate |
| --- | ---: | ---: | ---: | ---: | --- |
| Medical Out count | 1,145 | −0.00392 | −0.050 | −0.028 | Pass |
| Out count | 1,145 | −0.00320 | −0.022 | −0.011 | Pass |
| Relative Out count | 1,139 | −0.00105 | −0.007 | +0.001 | Fail |
| Lost minutes | 341 | −0.00755 | −0.147 | −0.031 | Fail |
| Lost usage | 341 | −0.01003 | −0.178 | −0.038 | Fail |
| Lost points share | 341 | −0.00868 | −0.167 | −0.036 | Fail |
| Replacement scoring rate | 324 | −0.00088 | −0.045 | −0.018 | Fail |
| Minutes + usage | 341 | −0.00896 | −0.163 | −0.036 | Fail |
| Usage + replacement | 341 | −0.00679 | −0.122 | −0.038 | Fail |
| Workload + count fallback | 1,145 | −0.00355 | −0.036 | −0.010 | Fail |
| Workload + relative count fallback | 1,141 | −0.00306 | −0.048 | −0.010 | Fail |
| Workload + medical count fallback | 1,145 | −0.00482 | −0.059 | −0.021 | Fail |

Medical count moved paired win log loss from 0.60254 to 0.59861 and Brier
error down by 0.00179. Its paired seven-day bootstrap 95% interval for
log-loss change was [−0.00729, −0.00077]. The workload/medical fallback
had a larger average gain on the same games, with interval
[−0.01108, +0.00035]. Lost usage had the best raw paired gain on its
smaller cohort, with interval [−0.02362, +0.00389]. The intervals describe
individual exploratory comparisons and do not account for searching across
multiple candidates. Across all 1,230 games, the medical-count policy
reduced win log loss by 0.00365 with baseline fallback.

Medical count changed 953 of 1,145 paired win predictions. The average
absolute win change was 1.73 percentage points. On those same games the mean
absolute log-odds terms were 0.544 for team rating, 0.222 for home court,
0.221 for recent form, 0.099 for back-to-back, 0.008 for rest, and 0.087 for the
injury adjustment. These are observed contribution magnitudes on this sample,
rather than fixed shares of predictive importance. The candidate adds to the
team-model log odds once. The research score variants preserve the existing
total and none met the 0.10 points/team improvement threshold.

## Frozen candidate for new games

The [research-only coefficient](../../data/injury_win_shadow_candidate.json)
uses 2,083 chronologically predicted calibration games through April 13, 2025.
Apply 0.070876 log odds per extra medical Out on the **away** team relative
to home. Missing or conflicting reports return the team-only estimate.
The comparison did not use the 2025–26 final-test season.

Before starting a prospective cohort, verify permitted source use and lock the
collector, report criteria and first fixture. Pair the same deployed team-only
forecast with the candidate using the latest valid report issued and observed
by two hours before tipoff, with age at most 24 hours. Record both forecasts,
the report edition, first-observation time and fallback reason. Review the first
1,000 consecutive in-scope fixtures once, including withholds. The locked win
gate requires at least 300 pairs, at least 0.002 lower paired log loss, a
paired seven-day bootstrap 95% upper difference below zero, no material
degradation in the full-slate policy and documented cutoff reliability.
Track Brier error and calibration and keep the public gate separate from
any later confirmed-starters experiment.

A single [November 5 official edition](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2026-11-05_11_00PM.pdf)
was captured locally at about 11:35 p.m. Eastern and hashed. It included next-day
games and separate medical and G League reasons. This was a source capture,
with no cutoff forecast issued or fresh game scored. The original team win
predictions matched the archived validation predictions within 1e-9.
Chronology, injury snapshots and allocation checks passed.
