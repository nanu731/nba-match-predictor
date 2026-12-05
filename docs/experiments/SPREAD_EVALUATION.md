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

## Earlier-season diagnostic

The retrospective script `scripts/spread_margin_benchmark.py` reads public monthly Archive snapshots. Original Team and DARKO estimates with identical pregame issue times provide a model-only development comparison. Those earlier records typically came from a different forecast horizon. They do not count toward the prospective comparison.
