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

| Forecast | 2024–25 development (1,151) | 2026–27 all eligible (204) | 2026–27 common with DARKO (170) |
|---|---:|---:|---:|
| Equal-thirds draft | 10.776 | 10.510 | 10.554 |
| Team | 10.930 | 10.879 | 10.842 |
| DARKO | — | — | 10.742 |
| Sportsbook opener | 10.940 | 10.436 | 10.518 |
| Team/opener midpoint | 10.811 | 10.560 | 10.583 |
| Market only (handicap/moneyline midpoint) | 10.847 | 10.419 | 10.487 |
| Original trial formula using the opener | — | — | 10.529 |
| Later sportsbook close | 10.534 | 10.534 | 10.600 |

**The development gain was concentrated.** ESPN BET supplied a verified opener for 1,151 of 1,152 eligible Team forecasts. The draft improved on that opener by 0.165 points per game (paired 95% date-bootstrap interval for improvement, 0.071 to 0.258). The first 310 games contributed 93% of the total reduction in error. Across the later 841 the gain was 0.015, with an interval spanning zero. In a separate, overlapping sensitivity analysis, 65 games with a spread payout above even money on one side contributed 74% of the improvement. These breakdowns were examined after the aggregate result and did not change the model.

**The gain did not carry into the later season.** Every one of the 204 regular-season finals in the specified period had a saved pregame Team forecast and an eligible DraftKings opener. The draft missed by 0.074 points more than the opener (paired 95% interval, −0.087 to +0.235). The market-only midpoint was 0.091 points closer than the draft (interval for draft minus midpoint, −0.029 to +0.209). The original comparison across all methods included 170 games. Twenty-six had no valid saved DARKO score and eight had a different issue time. On the common 170, the draft missed by 0.036 more points than the opener (interval −0.166 to +0.224).

**Margin accuracy and betting results differed.** The draft chose the covering side in 615 of 1,151 development games. Risking one simulated unit on every lean at the selected side’s archived spread payout lost 4.984 units (−0.43%). The full later replay went 95–109 and lost 22.557 simulated units (−11.06%). The 170-game subset went 80–90 and lost 17.245 units. These prices are historical references. Availability at forecast issue, execution and stake limits are unverified.

**Decision.** Keep the fixed rule as a research draft. Its addition of moneyline information to Team and the opener gained 0.036 points over the simpler midpoint in development (interval from 0.012 worse to 0.084 better). In the later games a market-only estimate did better. The draft has shown no repeatable advantage over the book.

The basketball forecasts in the common replay came 119.06–119.75 minutes before tip. The live benchmark uses 55–60 minutes. Opening quotes have a phase label and no verified wall-clock time. The archive and the fixed one-hour test answer different comparisons. We exclude closing quotes from all predictor inputs and require them only for paired closing-benchmark results.

## What changes when Team gets less weight?

The market estimate averages the opener and the margin implied by both moneylines from that book. We varied only the Team share and kept the two market inputs equally weighted. We specified five weights before computing the sensitivity table. The 204-game market-only advantage was already known when the question was asked, so this is an exploratory comparison.

| Team share | 2024–25 ESPN BET, 1,151 games | Nov 6–Dec 4, 2026 DraftKings, 204 games |
|---|---:|---:|
| 0% | 10.847 | 10.419 |
| 10% | 10.819 | 10.438 |
| 16⅔% | 10.803 | 10.452 |
| 25% | 10.787 | 10.480 |
| 33⅓%, current draft | 10.776 | 10.510 |

Entries are average absolute misses in points, including overtime. Halving the Team weight improved the recent margin error by 0.058 points per game (paired 95% date-bootstrap interval for improvement, 0.001 to 0.115). In the older period it **added** 0.027 points of error (95% interval for the added error, −0.008 to +0.062). Removing Team improved the recent average by 0.091, with an interval for improvement of −0.029 to +0.209. These are individual comparisons across 28 recent game dates and 153 older dates. They share games and do not account for selecting a weight after seeing the results.

**Where the recent difference came from.** At one-third weight, Team shifted the market margin by an average of 0.734 points in either direction. The shift helped on 95 games, saving 63.05 points of absolute error, and hurt on 109, adding 81.55. The net cost was 18.50 points across 204 games. A shift toward the team favored by the market midpoint accounted for 16.26 of those points across 89 games, compared with 2.23 across the 115 shifts toward the underdog. Both homeward and awayward adjustments contributed about nine points. In the older sample, adjustments toward the market favorite **saved** 26.75 points across 399 games. The data identify where errors arose. They cannot establish which basketball news or lineup assumptions caused them.

The older period favors the current weight within the tested range. The recent period favors market-only. Neither period establishes a transferable lower weight. The live one-hour test already compares the current draft with market-only under the same capture rules. Reproduce this offline analysis with `python3 scripts/spread_team_weight.py`. [Full sensitivity results](../../data/spread_team_weight_evaluation.json)

## Why use the linear Team forecast?

The original score experiment already saved out-of-sample margins from ten methods, including ridge regression, random forest, boosted trees, and a small neural network. On the 1,152 eligible 2024–25 games, Team least squares missed by 10.937 points, the forest by 11.082, boosting by 11.053, and the neural network by 10.952. This gives the draft a simple basketball input with existing chronology checks. DARKO provides an independent player-rating baseline where genuine pregame rotations exist. [Saved candidate metrics](../../data/score_benchmark.json)

## An alternative learned from prior sportsbook lines

We also tested neutral-court team power ratings trained on *previous games’* closing handicaps, an approach motivated by how books incorporate news and informed wagers. Each date’s home and away ratings were estimated before incorporating any result or line from that day. Team effects used a ridge penalty of ten, the home-court term a penalty of one. The fit weighted prior games equally across the two development seasons. The control used the identical model and games with final margins as its training target.

Across 1,151 validation games the market-trained ratings missed by 11.652 points; final-score-trained ratings missed by 11.466. The former did worse in each window. This rules out this specific implementation as a draft upgrade. Run `python3 scripts/backtest_spread_draft.py --prior-ratings` to repeat it. The target game’s closing line is excluded from training for that game.

## One-hour prospective test

The draft gets its own fixed comparison. At 55–60 minutes before tipoff, the worker saves the Team margin, the DraftKings home handicap and both DraftKings moneylines. It also saves both sides’ spread payouts when available. The source time measures receipt from ESPN. DraftKings’ internal update time is unknown. Missing DARKO and another book being the primary spread source do not disqualify a complete draft record. Missing payouts exclude only the return calculation. Captured inputs are immutable.

Evaluate the first 300 eligible finals in tipoff and game-ID order. On the same games, compare absolute errors with DraftKings, Team, the Team/DraftKings midpoint and the DraftKings handicap/moneyline midpoint. For manual promotion review, the upper one-sided 95% bound on each paired difference in error must be below zero, resampling whole game dates. The report includes sample coverage, signed home bias, cover records and hypothetical returns. Accuracy alone cannot establish betting profitability.

**How the complete draft performed by handicap.** In the 204-game replay the draft and opener missed by 10.77 and 10.44 points on lines of three or fewer points (36 games), 10.55 and 10.51 between three and ten (124 games), and 10.17 and 10.23 on double-digit lines (44 games). The full blend and its components can behave differently. On the 36 shortest lines, the moneyline-implied margin alone missed by 10.30 and Team missed by 11.56. These exploratory groups did not change the weights. The date bootstrap preserves dependence within each game date. An effect lasting several dates could make these intervals too narrow.

[Five independent reviews and follow-up changes](../../reviews/methodology/spread-draft-review.md)

## Reproduce the comparisons

- `python3 scripts/verify_spread_draft_inputs.py --fetch` restores missing public odds and archive inputs and checks them against the [frozen manifest](../../data/spread_draft_manifest.json). It refuses a changed input. If the provider revises historical data, an original matching copy is needed to reproduce that run.
- [Recorded evaluation output](../../data/spread_draft_evaluation.json) includes the development, later-season and prior-ratings comparisons.

- `python3 scripts/backtest_spread_draft.py` reads the saved 2023–24 and 2024–25 fixtures, validation predictions and historical odds cache. Use `--odds` for a different cache location. Its JSON output includes exclusions, individual windows, paired uncertainty and the contradictory-price sensitivity.
- `python3 scripts/replay_spread_draft.py --fetch` downloads the public archive and explicit DraftKings phases on the first run. Run without `--fetch` for an offline replay. This run’s digest of sorted matched game IDs, dates, outcomes and forecasts was `7c8a4da81445aea3e65e26a70a9df075cd836133eaed733c0a8390d4abe41d23`. Corrections by the sources can change a future download.
- `python3 scripts/review_spread_trial.py` reads the production one-hour trial. It reports the independently eligible draft cohort and a separate comparison restricted to games with all models. It uses the full-precision forecasts available at capture and the actual final. The primary challenger’s existing promotion rule is unchanged.
