# Five-season NBA pregame upset research

Research date: November 8, 2026. Seasons: 2021–22 through 2025–26, regular season only.

**Better recent scoring margins and a more favorable injury-absence count were associated with underdog wins. Better recent margins also distinguished close losses from other losses. However, this study did not establish reliable additional information for these tested proxies after accounting for market probability.** A small model adding venue, rest and recent scoring margin performed slightly worse than a market-calibration baseline on later seasons. That is a useful negative result: the evidence does not justify adding an “upset bonus” to the current product.

The requested five-season history contains 6,150 games. Usable source-labelled closing prices or published pregame consensus probabilities were available for 6,146. Of these, **5,266 games qualified under the requested underdog definition: 1,529 wins, 800 close losses, and 2,937 other losses.** These are this study's calculations, not figures copied from a published betting strategy. The [local game-by-game ledger](../../data/cache/upset_pregame/analysis_games.csv) contains all qualifying games, outcome labels and reconstructed pregame features (ignored cache, not included in Git); aggregate evidence is saved in [the results file](UPSET_PREGAME_RESULTS.json).

## What counted, and what was known before the game

The underdog is the lower-probability team after proportional removal of the bookmaker's margin. It qualifies if its American moneyline is **+120 or longer OR its no-vig probability is at most 45%**. Both sides of a paired quote must come from the same provider and phase. An already normalized consensus probability is not normalized a second time.

The three exclusive outcomes are:

1. **Win:** any winning margin.
2. **Close loss:** loss by five points or fewer, or any overtime loss.
3. **Other loss:** every remaining qualifying loss.

There were 150 overtime losses, including **56 losses by more than five points** that still belong in the close-loss group. Overtime and final margin determine the outcome label only; neither enters a predictor. Games with in-game injuries or shooting streaks remain in the sample. Their in-game events do not enter the features.

All rolling statistics use strictly earlier local game dates. Windows reset each season; form requires at least five previous games and uses the previous ten when available. Previous-meeting evidence uses the latest earlier meeting in the same season. NBA Cup finals are excluded from study outcomes but included in subsequent rest calculations. This follows the project's historical date-based replay convention, not a claim that every earlier game had finished by midnight.

The feature set began with venue, rest differential, recent margin differential, improvement in form, previous-meeting margin, three-point attempt share, three-point matchup exposure, expected pace, rebounding matchup, turnover matchup, and the difference in reported Injury/Illness Out counts. The injury snapshots were issued no later than two hours before scheduled tipoff, with the existing 24-hour maximum report-age rule. No actual target-game minutes, DNP labels, later injury reports, current player ratings, or final-season aggregates were substituted for pregame information.

After the initial null findings, two **explicitly exploratory** follow-ups examined same-provider opening-to-closing probability movement and changes in absence counts relative to the exactly five previous team games, requiring all five counts observed. The initial results were preserved. Neither follow-up changed the fixed prediction model. See the [analysis contract and amendments](UPSET_PREGAME_PROTOCOL.md).

## Coverage and source quality

| Season | Scheduled games | Explicit closing pairs | Consensus supplements | No usable odds | Reconciled box-score games | Both-team injury counts |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2021–22 | 1,230 | 0 | 1,227 | 3 | 1,230 | 1,209 |
| 2022–23 | 1,230 | 1,168 | 61 | 1 | 1,230 | 1,207 |
| 2023–24 | 1,230 | 1,230 | 0 | 0 | 1,230 | 1,198 |
| 2024–25 | 1,230 | 1,230 | 0 | 0 | 1,229 | 1,218 |
| 2025–26 | 1,230 | 1,229 | 1 | 0 | 1,230 | 1,221 |
| **Total** | **6,150** | **4,857** | **1,289** | **4** | **6,149** | **6,053** |

The four games without an admissible price are Sacramento at New Orleans (October 29, 2021), Utah at Milwaukee (October 31, 2021), Miami at Philadelphia (March 21, 2022), and Milwaukee at Charlotte (December 3, 2022). Bounded searches for dated paired pregame previews did not resolve them.

Every season passes 1,230 games, 30 teams and 82 appearances per team. Cup finals, All-Star games, preseason, play-in and playoffs are excluded. The single unreconciled box is Portland–New Orleans on October 25, 2024; missing statistics remain missing and reduce subsequent feature coverage rather than being repaired with invented values.

**Closing pairs:** ESPN's historical core endpoint exposes explicit per-provider open/close/current objects even where its summary endpoint has no prices. Selection uses explicit closing pairs first, with deterministic provider preference rather than the most favorable price. The selected labels are ESPN BET (2,659), DraftKings (2,197), and Caesars Sportsbook (Colorado) (1). Names are the provider labels returned at retrieval, not independent confirmation of historical branding. Example: [ESPN historical paired odds](https://sports.core.api.espn.com/v2/sports/basketball/leagues/nba/events/401584689/competitions/401584689/odds?limit=100). No FanDuel-specific five-season archive was established.

**Consensus supplements:** Bet Better publishes a CC BY dataset of normalized probabilities, described as averages of at least three books collected approximately 30 minutes before tipoff. It ends March 13, 2026, so it cannot alone cover the fifth full season. We matched date, teams and both scores, removed Cup finals, preserved its hash and provenance, and used it only where an explicit close was absent. For the one opening-only ESPN game, the publisher-described approximately 30-minute consensus took priority over its untimed opening quote; actual temporal ordering is unverified. [Publisher methodology](https://betbetter.world/studies/nba-back-to-backs-2021-2026), [data repository](https://github.com/edushinka/sports-closing-price-studies), [dataset deposit](https://data.mendeley.com/datasets/5mygfmbjsj/1).

These are **retrospectively retrieved historical records**, not our own original pregame captures. Exact quote timestamps are unavailable. A field labelled `close` does not independently prove the last executable price. For consensus-only games, the raw +120 criterion cannot be reconstructed; the <=45% criterion is directly available. Among the paired-price qualifying games, 178 qualified only through probability, 4,033 met both conditions, and none qualified solely through +120. The first-season gap therefore remains a genuine evidence limitation, not proof of complete paired-odds coverage.

**Cross-source price comparison:** among 4,605 exact game/score matches with both explicit closing pairs and the external consensus, median absolute probability difference was **0.50 percentage points**, the 95th percentile **2.05 points**, and the maximum **28.26 points**. There were 106 threshold-inclusion disagreements and 22 strict favorite reversals, plus 42 tied/untied differences. Similar prices are common, but not guaranteed.

The largest discrepancy was Memphis–Minnesota on February 2, 2026: saved DraftKings closing prices imply Memphis 27.79%, while the external consensus says 56.05%. An early FanDuel article lists Minnesota −230/Memphis +190, supporting Memphis's underdog direction; it does not certify the final close. The fixed closing-price preference kept the anomalous consensus value out of this game's main analysis. We did not change prices to match outcomes. [FanDuel pregame article](https://www.fanduel.com/research/grizzlies-vs-timberwolves-prediction-nba-odds-spread-best-bets-for-2-2-2026), [DraftKings pregame preview](https://dknetwork.draftkings.com/2026/02/02/minnesota-timberwolves-vs-memphis-grizzlies-prediction-pick-for-monday-2-2-26/).

A further first-season cross-check used a public raw-moneyline file with matching dates and final scores. Across 1,227 overlaps, the median difference was 0.61 percentage points, with nine favorite reversals and 32 inclusion disagreements. Its bookmaker and quote timing are undocumented, and upstream sources may overlap; it is corroboration only, not an independent closing-price authentication or a replacement for the selected data. [Raw-file publisher](https://github.com/aaryanshah607/nba-line-sheet).

**Injury provenance:** the five-season transformed archive is supplied by SportsDataverse, with the existing normalization, cutoff, identity and hash checks reused. Two newly fetched older assets matched publisher SHA-256 hashes. One official NBA PDF from each added season was checked: all 52 concatenated name/status/reason strings were found in each extracted document, and the total unsubmitted-entry counts agreed at seven; inherited team columns were not independently parsed. This validates two sampled transformations, not every historical report or original publication availability. The count deliberately covers status Out with reasons beginning Injury/Illness; standalone health-and-safety protocols, concussion protocols and reconditioning are outside this narrow feature. Missing reports are not healthy teams. [Publisher archive](https://github.com/sportsdataverse/sportsdataverse-data/releases/tag/nba_stats_injury_report), [detailed provenance and literature](UPSET_PREGAME_LITERATURE.md).

## What happened to the underdogs

| Season | Qualifying games | Wins | Close losses | Other losses | Market-expected wins |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2021–22 | 1,053 | 318 | 153 | 582 | 318.6 |
| 2022–23 | 994 | 310 | 172 | 512 | 312.3 |
| 2023–24 | 1,059 | 299 | 148 | 612 | 312.2 |
| 2024–25 | 1,086 | 310 | 168 | 608 | 313.1 |
| 2025–26 | 1,074 | 292 | 159 | 623 | 307.1 |
| **Total** | **5,266** | **1,529** | **800** | **2,937** | **1,563.3** |

Overall, underdogs won **29.0%**, lost closely **15.2%**, and lost otherwise **55.8%**. The market implied 29.7% wins. The observed-minus-expected difference was −0.65 percentage points; an approximate weekly-block interval was −1.83 to +0.46 points. This does not establish a systematic market mispricing in this sample.

![Outcome distribution by pregame market probability](UPSET_PREGAME_OUTCOMES.png)

| Pregame probability band | Games | Win rate | Close-loss rate |
| --- | ---: | ---: | ---: |
| Below 15% | 552 | 9.2% | 9.2% |
| 15% to <25% | 1,187 | 21.2% | 13.0% |
| 25% to <35% | 1,570 | 28.9% | 16.1% |
| 35% to <40% | 923 | 38.2% | 17.0% |
| 40% through 45% | 1,034 | 40.6% | 18.0% |

These are descriptive historical rates, not a newly validated forecast table. Selecting stronger underdogs would increase the watchlist's hit rate without demonstrating a new edge.

## Which pregame trends distinguished the groups?

Among games with usable recent-history profiles, winning underdogs had a smaller recent-strength deficit: their prior-ten-game margin averaged **5.10 points below the favorite's**, compared with **5.76** for close losses and **7.50** for other losses. Their average market chance was also higher: **33.2%**, compared with **31.4%** and **27.4%** respectively. Reported Injury/Illness Out counts likewise looked less unfavorable for winners. In each of the five seasons, winners had a better average recent-margin differential and absence-count balance than the other-loss group; close losses also had a better recent-margin differential than other losses in every season. This consistency is descriptive, not five independent confirmations. These differences are consistent with stronger and less depleted teams being more competitive; they do not isolate a causal effect or establish information beyond the price.

The eleven initial factors were tested against three outcomes: win, close loss, and close loss conditional on losing. Each main association controlled for market log-odds, season and venue, with venue omitted as a separate control when it was itself the tested factor. Continuous effects use one sample standard deviation; the home indicator uses home versus away or neutral. Intervals use weekly score clusters. The initial 33 comparisons were expanded to 39 with the two follow-up factors.

A secondary analysis then repeated these same comparisons **without the market control**, retaining season and venue. This addresses whether factors distinguish outcomes at all, rather than whether they add information beyond the price. It was added after the initial null findings and is exploratory. The combined correction covers all 78 comparisons per cohort; the intervals below are ordinary 95% intervals, not simultaneous intervals.

Three associations survived that combined Holm correction in the pooled data, and the same three survived in the explicit-pair-only check:

| Pregame factor and outcome | Games | Increase represented | Without market control: odds ratio [95% interval] | Combined adjusted p | With market control: odds ratio [95% interval] |
| --- | ---: | --- | --- | --- | --- |
| Better recent margin → win | 4,929 | 8.15 points in prior-ten-game margin difference | **1.31 [1.22, 1.40]** | <0.000001 | 0.99 [0.91, 1.07] |
| More favorable Injury/Illness Out count → win | 5,188 | 2.25 more favorite Outs relative to underdog | **1.19 [1.12, 1.27]** | 0.000023 | 1.04 [0.97, 1.12] |
| Better recent margin → close loss, among losses | 3,515 | 8.29 points in prior-ten-game margin difference | **1.24 [1.14, 1.35]** | 0.000159 | 1.01 [0.91, 1.12] |

The practical reading is straightforward: underdogs whose recent performance is closer to the favorite's, and those with a better absence-count balance, win more often. Among underdogs that lose, a smaller recent-strength deficit is associated with a greater chance of a close loss under the study definition, including overtime losses. These are associations across available games, not proof of causation or a rule that identifies individual upsets. The two predictors were tested separately; this does not show they contribute independently of each other.

**No factor survived correction for the unconditional close-loss outcome**, even without market adjustment. A stronger underdog can turn some losses into wins, so being competitive does not necessarily mean a higher probability of specifically recording a close loss. Conditioning on an eventual loss also selects on an outcome and cannot itself serve as a pregame selection rule; the forecasting diagnostic below converts conditional probabilities back to full-cohort probabilities.

**None of the market-adjusted associations was statistically clear even before correction.** That remained true for all 39 tests and in both source-sensitivity checks. The apparent raw advantages are consistent with information already reflected in the market, although coefficient attenuation alone does not prove full market efficiency. Small effects, nonlinear patterns and better measurements remain possible.

The recent-margin analysis has 4,929 usable games; 337 qualifying games lack the required history, so these results do not establish an opening-week form rule. Other features have their own reported sample sizes. The paired-only association check retains 4,211 qualifying games. The rounded-boundary check removes just one consensus game, so it is a narrow rounding check, not a substantial independent validation sample.

| Factor | Win odds ratio, 95% interval | Close-loss odds ratio, 95% interval | Practical reading |
| --- | --- | --- | --- |
| More rest than favorite | 1.04 [0.99, 1.11] | 1.03 [0.96, 1.11] | Plausible recovery benefit; no reliable extra signal here |
| Better recent scoring margin | 0.99 [0.91, 1.07] | 1.01 [0.92, 1.12] | Raw strength difference is largely reflected in market chance |
| Better last head-to-head margin | 0.94 [0.86, 1.02] | 0.96 [0.88, 1.06] | No supported “they beat this team before” rule |
| More three-point attempts | 1.00 [0.94, 1.07] | 1.04 [0.96, 1.12] | Shot volume alone did not identify extra upset danger |
| Higher expected pace | 1.00 [0.94, 1.07] | 0.95 [0.88, 1.03] | Slower games may be closer, but this estimate is inconclusive |
| More favorable rebound matchup | 0.97 [0.90, 1.04] | 1.08 [1.00, 1.16] | Weak close-loss tendency; unrounded lower bound is below 1 |
| More opponent Injury/Illness Outs | 1.04 [0.97, 1.12] | 1.01 [0.92, 1.12] | Counts are a crude measure, not lineup value |
| Opponent absence-count increase* | 1.03 [0.96, 1.09] | 0.96 [0.88, 1.04] | No clear support for this simple disruption proxy |
| Market movement toward underdog* | 1.03 [0.94, 1.12] | 1.00 [0.90, 1.11] | Earlier-to-later movement added no clear information beyond the later price |

An odds ratio of 1 is no extra association; these are not percentage-point changes in win probability. *Follow-up analyses after the initial results. Exact estimates, all 13 factors, both adjustment sets, sample sizes and conditional-loss results are in the [results JSON](UPSET_PREGAME_RESULTS.json).

![Market-adjusted associations and uncertainty](UPSET_PREGAME_ASSOCIATIONS.png)

## Could the mechanisms still be causal?

**Recovery:** fatigue and disrupted sleep can plausibly reduce performance. NBA travel studies support conditional schedule associations, but travel direction and home/away sequence matter; a universal travel penalty is not justified. The closing market can already account for those effects. [Charest et al., original study](https://pmc.ncbi.nlm.nih.gov/articles/PMC8636381/), [Leota et al., original study](https://pmc.ncbi.nlm.nih.gov/articles/PMC9245584/).

**Shot variance and pace:** an inferior team can sometimes improve its chance of an upset by accepting greater scoring variance or reducing possessions, depending on the cost to expected scoring. That mechanism does not mean a high-three-point-volume team will shoot well tonight. A strategy can increase both upset wins and severe losses, so it need not increase close losses. Our lagged volume/pace proxies did not establish an additional market-adjusted effect. [Skinner's analytical model](https://arxiv.org/abs/1111.0693).

**Lineup disruption:** removing a productive player can reduce expected scoring, defense or continuity. But an Out count treats very different players equally, and a longstanding absence can already be reflected in recent team performance. Resting decisions, player quality and underlying team strength can affect both reported absences and outcomes, so the association does not isolate the effect of removing a player. The count-deviation follow-up addressed only the number of absences, not who changed, replacement quality or expected minutes. It cannot settle whether a well-measured lineup-strength change would help. Earlier NBA spread-market research also found that closing prices largely absorbed absence-related opening biases; that older setting is supporting context, not validation of our cohort. [Dare, Dennis and Paul (2015)](https://www.sciencedirect.com/science/article/pii/S1544612315000227).

**Recent form and previous meetings:** earlier scoring margins can measure team strength, but opponent quality, roster changes and shooting noise also affect them. Prior success is a predictor candidate, not itself a causal explanation for the next result. A small head-to-head sample does not establish a persistent matchup advantage.

Crucially, **conditioning on the market asks about additional predictive information, not the total causal effect of a factor**. If an injury changes team strength and the sportsbook adjusts correctly, the injury can matter causally while its residual coefficient is near zero. This observational study cannot identify causal effects or explain why a particular realized upset occurred using pregame information alone.

## Did the simplest new prediction model help?

The diagnostic trained only on earlier seasons and scored later seasons. It compared a market-only logistic calibration with the same calibration plus home venue, rest differential and recent margin differential. No feature selection or threshold search used later results. For close-loss forecasts, a model fitted on earlier losing underdogs estimates P(close loss | loss); multiplying by 1 − P(win) produces coherent win/close-loss/other-loss probabilities. Close-loss forecasts are evaluated on all eligible test games, not just actual losses.

| Evaluation | Matched games | Extra-model minus baseline log loss | Approximate 95% interval |
| --- | ---: | ---: | --- |
| Pooled sources: win | 3,941 | +0.00162 | +0.00018 to +0.00308 |
| Pooled sources: close loss | 3,941 | +0.00047 | −0.00028 to +0.00116 |
| Explicit closing pairs only: win | 3,013 | +0.00184 | +0.00064 to +0.00304 |
| Explicit closing pairs only: close loss | 3,013 | +0.00076 | −0.00010 to +0.00160 |

Positive differences are worse. Brier-score comparisons tell the same story: the additional model worsens win forecasts, with inconclusive close-loss differences. This is evidence against promoting this particular simple add-on, not evidence that no better model can exist.

These are separately labelled retrospective diagnostics. The project's 2025–26 outcomes have already been examined elsewhere, so this is **not a fresh untouched test**. Weekly resampling allows within-week dependence but does not fully represent dependence across weeks or repeated teams. A 28-day-block sensitivity check likewise found no improvement: pooled win log-loss difference +0.00162, interval approximately +0.00001 to +0.00343; the close-loss interval still included zero. This uses only 27 nonempty blocks (21 for paired-only), so tail precision is limited. Neither retrospective significance nor a review score establishes prospective Upset Watch accuracy.

## Concrete examples: similar reasons, different results

To illustrate the limitation without selecting only wins, these are the earliest explicit-close games in each outcome category meeting the same descriptive conditions: market chance 25–40%, more rest, better recent margin, and no disadvantage in the narrow Out-count measure. This is an illustration selected after outcomes, not a validated strategy.

| Underdog and date | Market chance | Rest advantage | Recent-margin advantage | Result |
| --- | ---: | ---: | ---: | --- |
| Washington at Dallas, Jan. 24, 2023 | 28.9% | 1 day | 8.5 points | Won by 1 |
| Portland vs. Memphis, Nov. 2, 2022 | 34.5% | 3 days | 8.1 points | Lost by 5 |
| Charlotte at Chicago, Nov. 2, 2022 | 30.0% | 1 day | 0.5 points | Lost by 18 |

All inputs in this table are reconstructed from prior records; result is a separate outcome. Portland's pregame preview listed Lillard out, illustrating why equal absence counts do not imply equal player value. [Official pregame preview](https://www.nba.com/blazers/news/trail-blazers-look-to-stay-atop-the-western-conference-against-grizzlies).

Washington had already announced Porziņģis's ankle injury, so a favorable count balance did not mean full strength. [Pregame announcement](https://www.nba.com/news/wizards-kristaps-porzingis-week-to-week-with-left-ankle-sprain). Chicago's preview noted a back-to-back and LaVine uncertainty; those warnings did not guarantee competitiveness. [Team preview](https://www.nba.com/bulls/news/keys-to-the-game-bulls-vs-hornets-11-02-22). These are qualitative pregame checks, not additional fitted predictors or retrospective explanations using in-game events.

## What this means for a novel Upset Watch

1. **Separate winning from competitiveness.** Show an outright-win chance and, only after validation, a distinct close-loss chance. Do not count a close loss as a successful upset pick.
2. **Use pregame explanations as evidence cards.** Lead with recent-strength difference and documented absence balance, the two supported win correlates without market adjustment—not validated incremental upset signals; label rest and lineup uncertainty as context. Show timestamps and distinguish counts from player value. None warrants an invented probability bonus beyond the odds.
3. **Treat volatility as a hypothesis, not a badge of proven danger.** Three-point reliance and pace have mechanisms worth studying, but this test did not validate a reliable variance-based upset rule.
4. **Make source uncertainty visible.** A disagreement between books or archives can reflect timing or bad data. It is not automatically a betting edge or evidence the market missed an injury.
5. **Keep the simple market baseline until a new method earns promotion.** A future candidate should first distinguish which players became unavailable, their strictly prior minutes and likely replacement roles, rather than simply counting Outs. A separate variance hypothesis could test whether pregame three-point exposure matters differently for deep versus mild underdogs, rather than assuming one effect for all prices. Neither improvement was validated here; each must be specified before new evaluation data and tested on newly issued forecasts. The present results do not authorize tuning the frozen experiment.

The strongest honest recommendation is an **explainable, separately scored win-and-competitiveness watch**, with the market as its benchmark. The novel contribution would be transparent pregame evidence and separate outcomes, not a claimed historical discovery that the data did not support.

The [existing Upset Watch](../experiments/UPSET_WATCH_PLAN.md) freezes its comparison 60–50 minutes before tipoff. This study uses later closing-labelled prices where available; favorite identity and eligibility can therefore differ. Its historical numbers must not be presented as the existing watch's performance or as evidence that its earlier forecast had the closing information. Future validation should save both sides of the actual quote and the exact injury-report version at the watch's own cutoff.

## Reproduction and checks

The collector, box parser, availability reconstruction, market-movement extractor and R analysis are separate research scripts under `scripts/upset_pregame_research*`. They reuse the project's existing parsers and installed packages. Raw responses, hashes and game-level ledgers remain under ignored `data/cache/upset_pregame/`; no dependency was installed and no paid source was used.

Independent Python reconstruction matched all 5,266 qualifying IDs and outcome labels. A separate feature audit checked 147,868 values without discrepancies, including all chronological margin/rest/meeting calculations and 56 overtime losses by more than five. Box-rate arithmetic was independently sampled in 30 games. These checks establish internal consistency and cutoff behavior, not the historical truth of every upstream quote.

See [aggregate results](UPSET_PREGAME_RESULTS.json), [source and feature audit](UPSET_PREGAME_AUDIT.json), [protocol](UPSET_PREGAME_PROTOCOL.md), and [primary-source literature](UPSET_PREGAME_LITERATURE.md).

Not tested: complete player-value/rotation forecasts, verified travel itineraries, every possible nonlinear interaction, executable betting returns, or future predictive performance. Source timestamps, transformed injury archives, limited proxies and observational confounding remain material limits.
