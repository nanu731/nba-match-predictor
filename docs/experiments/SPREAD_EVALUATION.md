# Pregame spread evaluation

Starting December 5, 2026, measure how closely each forecast predicts the final home scoring margin, including overtime. A home win by six has an actual margin of +6. A sportsbook handicap of home −6 implies a margin of +6. Use full precision until displaying the results.

## Pregame record

On each regular-season game day, the existing schedule job can save one observation per game and scheduled tipoff during the window from 60 to 55 minutes before tipoff. At the first eligible observation it freezes the Team and DARKO score margins and the signed home handicap. Use the existing fresh FanDuel line when available, then the DraftKings line on the latest eligible ESPN schedule. Keep the book, source, retrieval time and model identifiers. A missing value stays missing. A change to tipoff or opponents invalidates the earlier comparison. Exclude the Cup championship.

## First prospective comparison

The primary outcome is mean absolute margin error in points. Compare these five forecasts on exactly the same games:

| Forecast | Projected home margin |
|---|---|
| Sportsbook | Negative of the saved home handicap |
| Team | Saved Team margin |
| DARKO | Saved DARKO margin |
| Model average | Equal shares of Team and DARKO |
| Market-adjusted model | Half sportsbook, one quarter Team, one quarter DARKO |

The market-adjusted model is the primary challenger. Its fixed weights shrink the independent model average halfway toward the bookmaker. It must be described as using the sportsbook line. The independent average is a secondary comparison. Neither formula uses fitted weights or selects games based on disagreement with the market.

Use the first 300 matched finals ordered by NBA game date and game ID. This is a fixed review milestone, not a power calculation. If the season ends earlier, report the smaller cohort and its uncertainty. Report known finals, observations saved and fully matched games alongside the scores. Summarize signed error (positive means overstating the home margin). For against-the-spread results, a model chooses home when its margin exceeds the sportsbook margin and away when it falls below. Report correct and wrong sides, pushes, and model agreements with the line separately. An agreement makes no pick.

Run the read-only query in `cloudflare/scripts/evaluate-spreads.sql` for interim tracking. For a promotion review, compare each game's absolute error for the primary challenger with the sportsbook and each standalone model. Resample whole NBA dates with replacement, using the same dates for each method in each replicate. Use 10,000 replicates, seed 20261205, and an upper one-sided 95% bound for each mean paired difference (challenger minus baseline). Require all three upper bounds below zero before promoting the market-adjusted forecast. Review missing-line and missing-model coverage when interpreting the result. A new weighting or cutoff needs fresh evaluation.

`python3 scripts/review_spread_trial.py` runs that comparison against the production database using the project's Wrangler installation. It reports the number of finals with a saved observation and counts missing lines, Team estimates and DARKO estimates within those observations. These counts can overlap. Each date contributes its total absolute error and game count, so games on a busy night carry the same individual weight as games on a short slate. The script reports uncertainty once at least two dates are available and applies the promotion criterion only at 300 matched games.

## Earlier-season diagnostic

The retrospective script `scripts/spread_margin_benchmark.py` reads public monthly Archive snapshots. Original Team and DARKO estimates with identical pregame issue times provide a model-only development comparison. Those earlier records typically came from a different forecast horizon. They do not count toward the prospective comparison.

### Daily spread picks, November 8 through December 4, 2026

Before the all-game trial, Spread Spotlight saved one eligible game on a day when it could make a pick. It chose the largest available disagreement between DARKO and the posted spread at selection time. All 24 saved picks matched a final, and every saved line came from DraftKings. DARKO's side covered 11 times and missed 13 times (45.8%, zero pushes).

| Forecast on those same 24 games | Average margin miss |
|---|---:|
| DraftKings at selection time | 12.792 points |
| Half DraftKings, half DARKO | 13.193 points |
| DARKO | 13.856 points |

Moving halfway toward DraftKings reduced DARKO's margin error but still missed by more than DraftKings alone. The midpoint picks the same side of the spread as DARKO every time. This small, deliberately selected sample gives no reason to give extra weight to a large disagreement. It cannot measure accuracy across the full schedule.

The read-only query in `cloudflare/scripts/evaluate-archived-spread-picks.sql` checks the saved quote, issue time, teams, tipoff and selected side before grading against the final score.

### Archived opening and closing lines, 2024–25

We matched 1,151 of the 1,152 eligible Team validation forecasts to ESPN BET's paired opening handicaps. All 1,151 also had paired closing handicaps. One game lacked a verified opening pair. The script requires matching event and team IDs, the named provider, and equal and opposite home and away lines. It reads the archived handicap field separately from the price paid on a winning bet.

| Mean absolute margin error in points | First validation window | Second | Third | All games |
|---|---:|---:|---:|---:|
| Games | 310 | 405 | 436 | 1,151 |
| Team model | 10.131 | 11.613 | 10.865 | 10.930 |
| Sportsbook opening line | 10.758 | 11.428 | 10.617 | 10.940 |
| Half opening line, half Team | 10.269 | 11.405 | 10.646 | 10.811 |
| Sportsbook closing line | 9.887 | 11.258 | 10.321 | 10.534 |

The fixed blend beat the opener by 0.129 points per game on average. A paired bootstrap over game dates gave a 95% interval of 0.021 to 0.236 points of improvement. The blend beat the opener in the first two windows. The opener was closer in the third. Team picked the covering side at the opening handicap 604 times out of 1,151 (52.5%). The blend gives the same side because it moves Team halfway toward the same line. Every verified opening line in this archive was a half-point number.

These are retrospective comparisons. The Team specification was selected using this validation season. Opening quotes lack verified wall-clock timestamps, so we cannot establish that each Team forecast was available while its opening price could still be taken. The line moved between open and close in 892 of the 1,151 games. The closing line was the strongest margin reference. These results support testing market information at a fixed pregame time. They do not qualify a forecast for promotion or establish betting profitability.

Reproduce with `python3 scripts/spread_opening_benchmark.py`. It uses the frozen score predictions, historical results, and the existing ESPN odds cache collected for the upset research. The raw odds cache is local and is excluded from Git.

### Downweighting blowouts in the Team margin fit

We tested the same five Team inputs and the same three chronological windows with one change. The candidate minimized the mean of `sqrt(1 + error²) − 1` in points, so a large miss increases the training loss approximately in proportion to its size. The one-point smoothing scale was fixed before the run. The original fit used squared error. Both methods retrained only on eligible games before each validation window. The script verifies that its original margins reproduce every saved OLS validation prediction before comparing the candidate.

| Average margin miss in points | First window | Second | Third | All 1,152 games |
|---|---:|---:|---:|---:|
| Original Team | 10.158 | 11.613 | 10.865 | 10.937 |
| Robust Team | 10.218 | 11.590 | 10.888 | 10.954 |

On the 1,151 games with verified sportsbook lines, robust Team missed by 10.948 points, original Team by 10.930, the opener by 10.940, and the close by 10.534. The candidate improved one of three windows. Keep the original Team fit in the prospective comparison. Run `Rscript --vanilla scripts/spread_robust_benchmark.R` for the per-game development predictions.

### Adjusting team strength for opponent quality

We added one input to the Team margin regression: the difference between two teams' season-to-date scoring strength after accounting for who they played and where. Each day, a least-squares fit estimates one rating per team and a shared home-court advantage from earlier dates in that season. Team ratings shrink toward zero with a fixed penalty of ten, and home advantage has a penalty of one. Only the difference in team ratings enters the existing margin regression, which already has a home-court term. Each validation window uses regression coefficients fitted before the window begins.

| Average margin miss in points | First window | Second | Third | All 1,152 games |
|---|---:|---:|---:|---:|
| Original Team | 10.158 | 11.613 | 10.865 | 10.937 |
| Team with opponent adjustment | 10.023 | 11.615 | 10.901 | 10.915 |

The average improvement was 0.022 points. A paired bootstrap over game dates (10,000 draws, seed 20261205) ranged from 0.072 points worse to 0.115 better at 95%. On the 1,151 games with verified lines, the equal blend of adjusted Team and the opener missed by 10.814 points, compared with 10.811 for the original blend and 10.534 for the closing line. The candidate improved only the first window. Keep the original prospective trial unchanged.

`Rscript --vanilla scripts/spread_opponent_benchmark.R` produces the per-game comparisons and verifies all baseline predictions against the frozen validation record.

### Does the price on each side improve the point line?

Two teams can have opposite handicaps but different payouts for covering. We converted each side's opening spread price to implied probability, then divided the home probability by the sum of both probabilities to remove the proportional bookmaker margin. For a half-point line, add `sigma × inverse_normal(home_cover_probability)` to the sportsbook's projected home margin. This assumes symmetric, approximately normal margin errors. Equal prices produce zero adjustment. We used only verified same-game, same-team, same-provider opening pairs. Whole-point lines would require accounting for pushes.

The standard deviation of opening margin errors was 13.899 points on 1,212 regular-season games from 2023–24. We fixed that scale for the 1,151 eligible 2024–25 validation games. Eighteen training games and one validation game lacked an eligible pair of opening handicaps.

| Average margin miss in points | First window | Second | Third | All games |
|---|---:|---:|---:|---:|
| Opening spread | 10.758 | 11.428 | 10.617 | 10.940 |
| Price-adjusted opening spread | 10.219 | 11.437 | 10.608 | 10.795 |
| Half Team, half opening spread | 10.269 | 11.405 | 10.646 | 10.811 |
| Half Team, half price-adjusted spread | 10.051 | 11.414 | 10.642 | 10.754 |

The price adjustment improved the opener by 0.145 points per game (paired date-bootstrap 95% interval, 0.054 to 0.248). Almost all of the gain came from 65 games where one side paid more than even money. On the other 1,086 games the opening spread missed by 10.780 points and the adjusted spread by 10.772. The equal Team blends both missed by 10.753 on those games. This payout breakdown was inspected after seeing the window results. Some archived prices were as extreme as +650 against −1100, and the archive lacks timestamps to establish when those quotes were available. Retain the existing live forecast pending evidence from timestamped pregame quotes.

Reproduce with `python3 scripts/spread_price_benchmark.py`. The optional `--data` directory contains the historical fixtures, frozen score predictions and ESPN odds cache in the same layout as `data/`.

Starting after the December 5 slate's two captures, each new one-hour observation can also retain the home and away DraftKings spread prices from the same schedule response and point line. Omit the pair when either price is missing or the selected line is from FanDuel. At the first 300-game main review, report coverage and compare the unadjusted and price-adjusted margins on eligible half-point pairs, using the frozen historical scale of 13.898734942708304. This exploratory comparison has no effect on the primary decision rule. Earlier observations remain as recorded.

The live review script includes this comparison under `spread_price_comparison`. It counts DraftKings half-point games in the main matched cohort, then counts how many have both valid prices. Both mean errors use that smaller set. An empty set reports no estimate.
