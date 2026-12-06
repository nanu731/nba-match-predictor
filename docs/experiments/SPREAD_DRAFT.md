# Spread predictor draft

## Decision fixed before the replay

Forecast the final home scoring margin, including overtime. The challenger averages three estimates with equal weights:

1. The Team model’s unrounded home margin.
2. The negative of the sportsbook’s signed home handicap.
3. The margin implied by the same sportsbook’s two moneylines. Remove the bookmaker margin proportionally, then multiply the standard normal quantile of home win probability by 13.898734942708304 points. That scale was estimated from 2023–24 opening-spread errors.

Two of the three inputs come from one sportsbook. This is a market-informed estimate, and their agreement is no measure of independent confidence. Test the fixed rule on the frozen 2024–25 development forecasts. Separately replay November 6 through December 4, 2026 using saved pregame Team and DARKO forecasts issued at the same time and DraftKings’ explicitly archived opening quotes. The two sources do not establish a common wall-clock time. Use the close only as a later benchmark. Compare the original one-hour trial formula using the opener as a proxy in this replay. Keep prospective grading separate.

Use mean absolute margin error on identical games as the primary measure. Report coverage, signed error, ATS counts, and paired date uncertainty where available. The draft remains available for research even when it loses. No tuning on the replay, final-test season, or reviewer scores.
