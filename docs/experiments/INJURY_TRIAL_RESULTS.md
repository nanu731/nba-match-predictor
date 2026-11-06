# Injury trial results

The [trial protocol](INJURY_TRIAL.md) compared four adjustments using
2024–25 development windows. **No candidate qualified for the predictor.**
Lost offensive usage had the lowest observed errors on matched games.
These are retrospective development results for the selected specifications,
rather than an evaluation of the deployed fit on fresh games.

## Coverage

| 2024–25 stage | Games |
| --- | ---: |
| Regular-season games in the three windows | 1,230 |
| Both teams listed in the cutoff report | 1,218 |
| Both reports map to earlier player identities with recognized statuses | 377 |
| Earlier boxes, consistent prior team membership and joint rotations | 209 |
| Matched forecasts including prior player-rating support | 135 |

The earlier-box identity and roster proxy cannot establish confirmed game-day
membership. The team-consistency correction reduced initially feasible
rotations from 221 to 209. Matched samples by window were 11, 78, and 46.
Earlier calibration counts were 144, 155, and 233 against the 200-per-window
promotion floor. The 135 paired games miss the 300-game floor. The comparison
uses the same pairs across candidates, including the prior-rated-player
requirement, so it does not estimate each simpler candidate's standalone coverage.

## Comparison

All deltas are candidate minus team-only error on the same 135 games.

| Candidate | Win log-loss delta | Brier delta | Spread MAE delta | Points/team MAE delta |
| --- | ---: | ---: | ---: | ---: |
| Lost minutes | −0.00851 | −0.00392 | −0.236 | −0.029 |
| Lost usage | −0.00921 | −0.00407 | −0.248 | −0.036 |
| Replacement scoring rate | −0.00183 | −0.00076 | −0.026 | +0.00007 |
| Replacement ridge | 0.00000 | 0.00000 | +0.003 | +0.001 |

The lost-usage candidate's paired log loss went from 0.66290 to 0.65370 and
margin MAE from 11.583 to 11.335. Paired seven-day block-bootstrap 95% intervals
for those deltas were −0.02448 to +0.00331 and −0.585 to +0.054, respectively.
Its points/team MAE gain of 0.036 is below the 0.10 practical threshold.
Across the full slate with team-model fallback, log loss improved by 0.00101
over 1,230 games and margin MAE by 0.029 over 1,152 score-eligible games.
The replacement ridge assigned zero win weight in every window.

## Interpretation and checks

Lost usage is the next candidate to verify prospectively. On the matched
sample its mean absolute adjustment was 2.13 win percentage points and 1.37
spread points. For comparison, the mean absolute spread contributions were
3.18 for team rating, 2.11 for venue, 1.79 for recent form, 0.68 for back-to-back
and 0.07 for days since the last game. These are magnitudes of fitted terms on
the same 135 games. The offset leaves each existing term in place, and shifting
the spread redistributes the fixed projected total between the teams.

Archived independent 2024–25 team-only estimates agreed with the rebuilt
baseline to within 1e-9. The trial checks additive term reconstruction, zero
input identity, incompatible roster exclusion and fallback. Five existing
R test files for chronology, source snapshots, player impact and joint
allocation passed. None of the 2025–26 outcomes was used in the trial.
No injury coefficients were exported to the production bundle.

The next evidence needed is first-observed availability at the two-hour cutoff
and a prospective comparison, counting every fallback as well as paired
forecasts. Confirmed starters require their own later cutoff.
