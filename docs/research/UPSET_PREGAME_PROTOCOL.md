# Five-season pregame upset study: analysis contract

Started 2026-11-07 at 23:46:49 America/New_York (2026-11-08 04:46:49 UTC).
Research only; this does not change the frozen experiment or live forecasts.

## Population and information cutoff

Study the 2021–22 through 2025–26 completed regular seasons. Exclude preseason,
play-in, playoffs and NBA Cup championship games. Audit 1,230 games per season
and 82 appearances for each of 30 teams. Cup finals may inform subsequent rest
where available, but never enter the outcome sample.

Use paired prices from the same provider and quote type. Prefer explicitly
reported closing pregame prices, then a verified earlier pregame snapshot.
Never use live prices or ambiguous postgame `current` fields. Where several
untimed closing records exist, use deterministic provider preference FanDuel,
DraftKings, Caesars, then other non-live providers; this is a tie rule, not
proof one quote is later. Keep source URLs, raw quotes, retrieval time and
quote type. Source-labelled closing prices retrieved retrospectively are not
the project's own archived pregame observations. Missing quote timestamps
remain missing. Pool providers as the user requested; disclose coverage.

Coverage amendment before association results: ESPN's 2021–22 records lack
explicit close/open pairs. Fill missing paired records from Bet Better's
published no-vig consensus probabilities only when date, teams and both scores
match. The publisher describes collection approximately 30 minutes pregame.
Preserve the CSV hash and source; never fabricate missing raw moneylines or
de-vig an already normalized probability again. This supports the <=45% arm,
but cannot recover the +120-only arm when probability exceeds 45%. Show the
paired-only sensitivity separately. Rounded consensus probabilities at the
45% boundary need an exclusion sensitivity. Do not call this exact-tick data.
Selection order is explicit close, approximately 30-minute consensus, then
explicit opening pair. The one opening-only pair found also has a publisher-
described approximately 30-minute consensus probability, which takes priority
under this source-type hierarchy; actual temporal ordering is unverified. Its
opening price does not determine eligibility when consensus is selected.

For American odds a, raw probability is 100/(100+a) for positive a and
abs(a)/(100+abs(a)) otherwise. Divide each side by the paired sum. Select the
lower-probability team, and include it if its moneyline is >= +120 OR its
no-vig probability is <= .45. Preserve both eligibility flags. Ties are not
underdogs. Require valid distinct teams, finite prices and valid paired sums.

Mutually exclusive outcomes: win at any margin; loss by <=5 points OR an
overtime loss; other loss. Overtime is outcome information only. Unknown
overtime status cannot silently become regulation. Retain close-margin and
overtime flags independently. All qualifying losses remain in denominators.

## Small initial feature set

All predictors use games on strictly earlier local dates. Historical final
boxes can supply earlier-game statistics, never target-game statistics.
This is the repository's date-based replay convention, not verified completion
timestamps. Reset form windows each season; require five prior games for form.
Use ten prior games (or all available after five), without window searching.

1. Venue: underdog home indicator; neutral-site games get no home advantage.
2. Recovery: underdog minus favorite days since preceding game, capped at seven;
   flag back-to-back status separately. Season-opening rest is unknown.
3. Form: underdog minus favorite mean scoring margin over prior ten games.
4. Change in form: recent-ten margin versus each team's earlier season mean;
   require at least five earlier games outside the recent window.
5. Previous meeting: underdog's signed margin in the latest earlier same-season
   meeting; missing is unknown, not zero. Do not use future series results.
6. Three-point exposure: underdog prior-ten 3PA/FGA, plus opponent 3PA allowed/FGA
   allowed as a separately labelled matchup description.
7. Expected pace: mean of both teams' prior-ten estimated possessions per 48
   minutes. Possessions use the project's existing box-score approximation.
8. Rebounding and turnovers: lagged underdog offensive-rebound rate versus
   favorite allowed offensive-rebound rate; lagged underdog turnover rate versus
   favorite forced-turnover rate. Any interactions are exploratory, not fitted
   bonuses. Avoid target-game realized factors.

Availability needs authentic historical pregame reports. Actual minutes/DNPs
will not substitute for those reports. Travel geography and player-level
features are later work unless basic measures leave an answer unresolved.

## Evidence and uncertainty

Report coverage before results; count wins, close losses and other losses by
season and market-probability band. Compare feature associations adjusting for
market log-odds, season, and home venue (except when venue itself is tested).
Analyze wins and close losses separately; also
estimate close loss conditional on losing to distinguish competitiveness from
simply converting close losses into wins. Report sample sizes, uncertainty and
multiple-comparison adjustment; do not select only favorable nominal p-values.
Availability amendment before fitting its effects: existing audited 120-minute
snapshots support an eleventh term, favorite minus underdog medically reported
Out counts, for 2023–24 onward. No minutes/impact weighting or absent-report
imputation is introduced. The eleven terms across three outcome definitions
form one 33-comparison Holm family in the pooled analysis. Paired-price-only
and rounded-consensus-boundary exclusions are source-sensitivity checks, each
reported separately rather than used to select a winning specification.
Coefficient intervals use weekly score clusters;
paired prediction differences use weekly resampling. Both are approximate:
neither fully models repeated-team dependence spanning multiple weeks.

A fixed small chronological diagnostic may compare a calibrated-market model
against market plus home/rest/recent margin, training on earlier seasons and
scoring later seasons. No search over feature combinations or thresholds.
For full-cohort close-loss forecasts, fit the conditional close-loss probability
using earlier losing underdogs, then multiply by one minus the separately fitted
win probability. This yields coherent win/close-loss/other-loss probabilities.
Score close-loss forecasts on all eligible test games; conditional-on-loss
scores are an additional diagnostic only. Compare against an equally constructed
market-only calibration baseline because a moneyline alone does not specify
the probability of losing narrowly.
2025–26 has already been examined elsewhere in the project: it is not a fresh
untouched test, even for this separately labelled study. Such diagnostics are
retrospective, not prospective validation or permission to tune the frozen
model. Report matched Brier/log-loss differences with date-block uncertainty.

Plausible mechanisms are explanations to investigate, not identified causal
effects. Association beyond a market control is still observational. A useful
answer may be that no simple added predictor has reliable support.

## Deliverables and scope

New research notes and reproducible collection/analysis scripts only. Raw
downloads and game-level working data stay in ignored data/cache/upset_pregame/.
No dependencies, paid sources, production edits, model reselection or deployment.
Use existing R packages and shared parsing helpers where suitable. The public
source search and all limitations will be recorded in the final report.

## Explicit exploratory follow-up after the initial results

At approximately 05:07 UTC, the first 33 market-adjusted associations had no
Holm-adjusted discoveries, and the fixed simple chronological model had worse
win log loss. Two specific missing distinctions motivate a bounded follow-up:

- Opening-to-closing probability movement for the same selected provider and
  paired sides, oriented toward the eventual pregame underdog. Use only explicit
  open/close fields, never ambiguous current/live quotes.
- Current reported Injury/Illness Out count minus the team's mean count in its
  preceding five regular-season games, requiring all five reports, then favorite
  minus underdog deviation. This measures count change, not identification of
  newly injured players or lost player value. Standalone protocol/reconditioning
  reasons remain excluded under the unchanged narrow count definition.

These six additional outcome associations are post-initial-result exploration,
not preregistered confirmation. Preserve the original 33-test outputs, show the
expanded 39-test Holm family, and do not add either factor to the fixed
chronological model or promote it into production from these results.

## Companion association analysis

At approximately 05:30 UTC, add the same feature/outcome associations without
the market-probability control, retaining season and venue controls. This
answers the user's broader correlation question and separates association at
all from incremental information beyond the price. It is a secondary
descriptive analysis added after the main null findings, not a new forecasting
candidate. Report a combined 78-test Holm family (39 with and 39 without market
control) for these comparisons, alongside the preserved original results.
There is no feature/threshold search or change to chronological forecasts.

A 28-day-block uncertainty sensitivity was also added to the unchanged
chronological loss differences to examine dependence longer than one week.
