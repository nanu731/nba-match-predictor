# 2023–24 star absence matchup study

This is a historical diagnostic, not an independent model-selection or live
promotion test. Define stars using the three [2022–23 All-NBA teams](https://pr.nba.com/2022-23-kia-all-nba-team/),
before the evaluated season. Keep the player's award-season team except Damian
Lillard, who was [traded to Milwaukee before opening night](https://www.nba.com/news/damian-lillard-traded-to-bucks-2023).

- Use 2023–24 regular-season games and the existing archived report issued by
  two hours before scheduled tipoff. First-observed publication times are not
  available in the archive. For a star-out case require a named medical Out
  and a complete player box that confirms zero minutes. For a star-played
  case require positive recorded minutes and no Out status for that star.
  Realized participation defines comparison groups, not model inputs.
- Build team-only predictions from December through April with logistic fits on
  strictly earlier dates. Beginning in January, fit win-only nonnegative
  add-ons on earlier out-of-fold predictions, with the same 30-row diagnostic
  minimum and ridge penalty of 0.005 as the injury screens. Compare medical Out
  count, all Out count, lost minutes, lost usage, replacement scoring rate,
  the minutes/usage blend with medical-count fallback, and a new medical
  All-NBA Out count. Require both teams' valid reports. Missing predictors or
  fits fall back to the team-only probability. Exclude the candidate fitted
  through April 2025 from accuracy scoring.
- Compare the same team, focal star and opponent with and without the star.
  Prefer identical home/away venue, allow up to 120 calendar days between
  games, and require the team-only probabilities to be within 12 percentage
  points. Greedily take the closest baseline probabilities, then closest
  dates, then stable game/player IDs. Use a game at most once per matching
  analysis. Separately report a broader same-opponent sensitivity comparison
  that allows a venue change under the same probability and date limits.
  Neither matching analysis uses scores or winners to choose cases.
- Report individual probabilities, outcomes, and paired-sample log loss, Brier
  score and pick counts. Show issuance coverage and full-pair fallback. An
  illustrative medical-count counterfactual removes the focal star's single
  Out entry while holding the game's existing inputs fixed. This isolates the
  model adjustment, not a causal estimate. One game or a small set of pairs
  cannot establish probability calibration.

This study leaves the live model and the previously sealed benchmarks unchanged.
