# Spread predictor draft

## Decision fixed before the replay

Forecast the final home scoring margin, including overtime. The challenger averages three estimates with equal weights:

1. The Team model’s unrounded home margin.
2. The negative of the sportsbook’s signed home handicap.
3. The margin implied by the same sportsbook’s two moneylines. Remove the bookmaker margin proportionally, then multiply the standard normal quantile of home win probability by 13.898734942708304 points. That scale was estimated from 2023–24 opening-spread errors.

Two of the three inputs come from one sportsbook. This is a market-informed estimate, and their agreement is no measure of independent confidence. Test the fixed rule on the frozen 2024–25 development forecasts. Separately replay November 6 through December 4, 2026 using saved pregame Team and DARKO forecasts issued at the same time and DraftKings’ explicitly archived opening quotes. The two sources do not establish a common wall-clock time. Use the close only as a later benchmark. Compare the original one-hour trial formula using the opener as a proxy in this replay. Keep prospective grading separate.

Use mean absolute margin error on identical games as the primary measure. Report coverage, signed error, ATS counts, and paired date uncertainty where available. The draft remains available for research even when it loses. No tuning on the replay, final-test season, or reviewer scores.

## Run the draft

Open the [local calculator](http://127.0.0.1:3852/) or start it with `python3 scripts/spread_preview.py`. The calculator uses the same Python forecast as the backtest. The example uses a saved Sacramento Team forecast and a DraftKings opener. Changing the fields makes a hypothetical scenario. The live slate is available at `/today` and through `python3 scripts/predict_spread.py today`. A current estimate requires a scheduled game, a fresh Team forecast, and a fresh paired DraftKings handicap and moneyline. Quote retrieval time is observable. The bookmaker’s underlying update time is unknown.

## Backtest results

Mean absolute error is the average distance between projected and final home margin. Lower is better.

| Forecast | 2024–25 development, 1,151 games | 2026–27 replay, 170 games |
|---|---:|---:|
| Equal-thirds draft | 10.776 | 10.554 |
| Team | 10.930 | 10.842 |
| DARKO | Unavailable | 10.742 |
| Sportsbook opener | 10.940 | 10.518 |
| Team/opener midpoint | 10.811 | 10.583 |
| Original trial formula using the opener | Unavailable | 10.529 |
| Later sportsbook close | 10.534 | 10.600 |

The development set used ESPN BET. One of the 1,152 eligible forecasts lacked a verified opener. The draft improved on the opener by 0.165 points using full precision (paired 95% date-bootstrap interval for improvement, 0.071 to 0.258). Its 0.036-point improvement over the simpler midpoint had an interval from 0.012 worse to 0.084 better. It picked the side that covered the opener 615 times in 1,151 games. Opening spreads and moneylines favored opposite teams in 19 games. Excluding them kept the direction of the result; that check was exploratory.

For the separate DraftKings replay, 34 of 204 archived games lacked Team and DARKO projections saved at the same time. On the remaining 170 games the draft was 0.036 points worse than the opener (paired 95% interval for draft minus opener, −0.166 to +0.224). It picked the covering side 80 times and missed 90. The data cannot establish a betting return or show that the archived opener was still available when the basketball forecasts were issued.

**Decision.** Keep the equal-thirds rule as a separately labeled research draft. There is evidence that it can improve an opening forecast, and insufficient evidence of a repeatable advantage over the book or the simpler midpoint. A change to the public model requires fresh, same-time evidence.

## Why use the linear Team forecast?

The original score experiment already saved out-of-sample margins from ten methods, including ridge regression, random forest, boosted trees, and a small neural network. On the 1,152 eligible 2024–25 games, Team least squares missed by 10.937 points, the forest by 11.082, boosting by 11.053, and the neural network by 10.952. This gives the draft a simple basketball input with existing chronology checks. DARKO provides an independent player-rating baseline where genuine pregame rotations exist. [Saved candidate metrics](../../data/score_benchmark.json)

## Reproduce the comparisons

- `python3 scripts/backtest_spread_draft.py` reads the saved 2023–24 and 2024–25 fixtures, validation predictions and historical odds cache. Use `--odds` for a different cache location. Its JSON output includes exclusions, individual windows, paired uncertainty and the contradictory-price sensitivity.
- `python3 scripts/replay_spread_draft.py --fetch` downloads the public archive and explicit DraftKings phases on the first run. Run without `--fetch` for an offline replay. This run’s digest of sorted matched game IDs, dates, outcomes and forecasts was `7c8a4da81445aea3e65e26a70a9df075cd836133eaed733c0a8390d4abe41d23`. Corrections by the sources can change a future download.
- `python3 scripts/review_spread_trial.py` reads the production one-hour trial. The draft comparison counts complete DraftKings quote pairs on the primary matched cohort separately. It uses the full-precision forecasts available at capture and the actual final. The primary challenger’s existing promotion rule is unchanged.
