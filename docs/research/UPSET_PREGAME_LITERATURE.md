# Pregame upset research: primary-source evidence

Research dates: 2026-11-07–08 (America/New_York). Scope: candidate mechanisms for the requested 2021–22 through 2025–26 regular-season study. This is literature and source research, not a completed empirical analysis of that cohort. No effect below establishes a profitable betting rule or causal proof. Existing frozen model evidence remains unchanged.

## Cohort and outcome definitions

These are proposed operational definitions for the requested analysis, not literature findings:

- Record separately whether the team qualifies by American moneyline of +120 or longer, or by paired-market no-vig probability at or below 45%; retain their union and report the overlap. The criteria are not equivalent. +120 implies a raw probability of 100/220, approximately 45.45%, before removing margin.
- Calculate no-vig probability as the team's raw implied probability divided by the sum for both teams, using the same bookmaker and snapshot. Do not combine unmatched sides or use a closing quote as if it were available earlier.
- Keep three mutually exclusive outcomes: underdog win; underdog loss by at most five points OR in overtime; other loss. Retain separate close-margin and overtime flags so an overtime loss by more than five still qualifies and is identifiable. Do not label close losses as successful bets.
- Keep all qualifying games as the denominator. Studying only wins and near misses cannot identify what distinguishes them from ordinary underdog losses.

## What the primary evidence supports

### Rest and travel: plausible, conditional schedule signals

Charest et al. examined 3,005 back-to-back sequences in different cities over 2013–2020. Results varied by whether the second game was home or away; the distance association was apparent on returns home, not uniformly across sequences. After excluding returns home, eastward travel compared favorably with westward travel. The study adjusted team quality using season winning percentage, which is unsuitable as a pregame historical feature unless reconstructed from prior games. These findings support measuring context, not copying its coefficients into a forecast. [Original study](https://pmc.ncbi.nlm.nih.gov/articles/PMC8636381/)

Leota et al. found worse point differential for home teams with estimated eastward jet lag, but no statistically significant directional effect for away teams. The home win-percentage comparison with no jet lag was marginal (p = 0.051), whereas point differential differed significantly. This does not support an unconditional claim that eastward travel reduces win probability. [Original study](https://pmc.ncbi.nlm.nih.gov/articles/PMC9245584/)

**Candidate variables, proposed here:** both teams' rest days, back-to-back status, games in the previous four/seven days, preceding-game venue, home/away sequence, arena-to-arena distance, and time-zone change. Prefer the rest differential to an isolated underdog flag. Travel distance is a schedule proxy: flights, arrival time, sleep, and actual recovery are unobserved. Home advantage, opponent strength, rotation decisions, and rest-related absences can confound associations. Do not describe arena distance as verified travel itinerary.

### Recent performance: measure changing strength, do not assume a streak effect

Waggoner et al.'s 34-season study reports relationships between streaks, point spreads, and scoring differences, with season-specific variation. Its results are not a validation of a current moneyline upset strategy. [Author institution record and abstract](https://repository.lsu.edu/kinesiology_pubs/326/)

Kononovicius compared NBA 1995–2018 win-record persistence with random models and found the apparent persistence compatible with simple random processes. This cautions against interpreting a streak itself as an independent mechanism. [Author paper](https://arxiv.org/abs/1810.03383)

**Candidate variables, proposed here:** prior-game rolling scoring margin, possession-adjusted offense and defense, and the difference between recent form and longer-run strength. Use one prespecified recent window rather than searching many windows for the best historical upset story. NBA educational documentation explains why per-possession comparisons remove the volume advantage of playing faster. [NBA explanation](https://jr.nba.com/basictraditional-stats-vs-advanced-stats/)

Opponent quality, home/away mix, roster changes, and shooting noise can make recent improvement misleading. A win streak and a recent margin average largely describe overlapping information. Compare any added signal against pregame market probability: a basketball relationship can already be reflected in the price.

### Matchups and three-point variance: a mechanism, not a universal recipe

Skinner's theoretical framework shows why an underdog can sometimes improve its chance to win by accepting greater outcome variance, including through shot selection and pace. It also explicitly treats the tradeoff with expected scoring; increasing risk indiscriminately is not optimal. This is mathematical strategy evidence, not an estimate for the requested five seasons. [Author paper](https://arxiv.org/abs/1111.0693)

**Candidate variables, proposed here:** lagged three-point attempt share and shooting percentage; opponent three-point attempt share allowed; expected pace; offensive-rebound opportunities; turnover pressure; free-throw generation. Use each team's prior games only. These style pairings are hypotheses, not demonstrated mismatch advantages. Begin with a small number of interpretable interactions rather than a large feature search.

A high three-point attempt rate measures exposure to shot variance, not certainty of a hot shooting night. Actual game three-point percentage, turnover margin, offensive rebounds, and foul trouble belong in a separate postgame mechanism table. They cannot explain what was knowable before tip-off. A mechanism that increases both upset wins and blowout losses may improve the win tail without increasing close losses; evaluate those outcomes separately.

### Injuries: availability information needs an authentic historical timestamp

An NBA-hosted historical PDF was directly verified for November 15, 2024. It lists game times, players, participation statuses, and reasons, including non-injury G League designations. Its URL ends in `02PM.pdf`, but its internal header says **02:30 PM**. A filename-derived timestamp can therefore make information appear available too early. [Verified original PDF](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2024-11-15_02PM.pdf)

The requested 2025–26 injury-report landing URL redirected to the current 2026–27 page during this research. Current requirements are not evidence of historical reporting deadlines or complete archives for all five requested seasons. [Current NBA reporting page](https://official.nba.com/nba-injury-report-2026-27-season/)

**Existing project coverage is available for three seasons.** The saved `data/availability_history.csv` and its audit contain a separately validated SportsDataverse transformation of official injury reports. Direct counts in this research confirm both teams explicitly listed for **1,198/1,230 games in 2023–24, 1,218/1,230 in 2024–25, and 1,221/1,230 in 2025–26**. Selection uses the latest global report issued no later than 120 minutes before scheduled tip-off, with a 24-hour age cap; missing teams remain unknown. The existing source audit includes publisher hashes and bounded checks against five official PDF headers. See [the project's availability evidence](BASKETBALL_V2_AVAILABILITY.md) and [publisher release](https://github.com/sportsdataverse/sportsdataverse-data/releases/tag/nba_stats_injury_report).

**Research extension now covers the two older seasons as well.** The release explicitly lists ending-season 2022 and 2023 RDS files. The two downloaded files match the publisher's SHA-256 digests and pass the existing archive normalizer, yielding 206,716 rows/2,231 report versions and 183,846 rows/2,113 versions respectively. Using the identical two-hour cutoff and medical-Out count validation gives **1,209/1,230 ready games in 2021–22 and 1,207/1,230 in 2022–23**. Later-season count-ready totals remain 1,198, 1,218 and 1,221. Raw files, source metadata, per-season missing game IDs, and output hashes are retained in the ignored research cache; original three-season snapshots are unchanged. [Publisher assets and digests](https://github.com/sportsdataverse/sportsdataverse-data/releases/expanded_assets/nba_stats_injury_report)

**Bounded primary-document validation for the extension:** exactly two official PDFs were requested, both HTTP 200, and extracted with the system PDFKit library. The [October 19, 2021 report](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2021-10-19_05PM.pdf) and [October 18, 2022 report](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2022-10-18_05PM.pdf) both show 17:30 Eastern internally, matching the normalized archives' 21:30 UTC timestamps rather than their filenames' nominal 17:00. Each contains 52 named listings and seven unsubmitted-team rows: every archived name/status/reason string was found in the corresponding extracted text, and submission counts agree. Examples include DiVincenzo as Out with left-ankle reconstruction surgery in 2021 and Baldwin Jr. as Questionable with a right-thumb sprain in 2022. Retrieval hashes, headers, examples, and comparison results are saved under `data/cache/upset_pregame/availability/pdf_checks/comparison_audit.json`. This checks two documents and transformation consistency, not every report or independently parsed inherited team/matchup columns; it cannot prove original publication availability.

This supports a separately labelled five-season injury-count analysis with explicit missing coverage, not independently logged original publication availability. The implemented count includes only `Out` rows whose reason starts with `Injury/Illness`. Standalone health-and-safety protocols, concussion protocols, return-to-competition reconditioning, rest, and nonmedical absences are outside that strict definition; the older archives contain such categories, so this is not a count of every medically related absence. The saved two-hour snapshots are earlier than the supplemental consensus odds' approximately 30-minute horizon, so assess injury associations conditional on later odds as such, not as a same-time forecast. Simple reported medical-out counts can avoid retrospective player-ID mappings; any prior-minute weighting must use strictly earlier team/player history and preserve mapping failures. Do not interpret either measure as causal player impact.

**Candidate variables, proposed here:** report statuses at a fixed pregame cutoff; missing-report flag; lagged minutes/usage of reported-out players; and lineup continuity calculated from earlier games. Keep questionable, doubtful, out, available, and missing distinct. Do not assign arbitrary participation probabilities or fixed star-point penalties. A player listed in a report is not necessarily injured or absent; preserve reason and status.

Validate the report's internal time, timezone, matchup, and publication provenance against the chosen cutoff. Missing reports are unknown, not healthy. Never infer pregame availability from actual minutes or a postgame did-not-play field. The PDF example establishes one artifact's availability, not archive completeness or a quantified injury effect. Market odds may already incorporate reported absences.

## Additional evidence for the next measurement step

Dare, Dennis and Paul (2015) studied NBA player absences and spread movement in 1996–97 through 2004–05. The publisher's indexed abstract and methods excerpts report that prices generally moved against depleted teams and that closing prices largely removed opening-price biases. This is consistent with absences mattering while adding little information beyond the close. It is older spread-market evidence, not a five-season moneyline validation. Its absence data identify players who did not play, so it does not establish that every absence was announced before an opening bet. Full subscriber text was not accessed. [Original publisher record](https://www.sciencedirect.com/science/article/pii/S1544612315000227).

Petridis and Pelechrinis's January 2026 L-RAPM preprint uses prior-season player ratings and expanding weekly lineup data to predict points per possession, addressing sparse lineup samples through player-informed regularization. It reports better results than raw lineup ratings, especially for little-used combinations. The evaluation conditions on the lineups observed during possessions; it does not predict pregame rotations or demonstrate a moneyline advantage. Its relevance here is a measurement lesson: raw lineup averages and head counts are weak substitutes for expected personnel quality. A future pregame version must estimate rotation exposure before tipoff and cannot borrow the target game's actual lineups. [Author preprint and experimental design](https://arxiv.org/html/2601.15000v1).

## Subsequent exploratory count-deviation follow-up

After the initial association analysis returned no multiplicity-adjusted signal, a targeted follow-up was specified: each team's current `Injury/Illness` Out count minus its mean count over exactly five strictly earlier-date current-season games. All five prior counts and the current count must be observed; missing games are not skipped. This contrasts a report's count with its recent baseline, but does **not** identify newly injured players, measure injury severity, or establish a new disruption causally. Raw counts remain available. The test is explicitly post-null exploratory work and does not change frozen models or select a new forecasting rule. Current/future-count perturbations, missing-window counts, and same-date exclusion have self-checks in the research availability script.

## Smallest defensible empirical follow-through

The following is proposed research design, not completed validation:

1. Audit game, odds, and injury coverage by season before computing rates; expose unmatched games and missing timestamps. A complete schedule does not establish complete historical odds or injury coverage.
2. Fix the odds cutoff and both cohort definitions. Build pregame variables from prior game dates under the repository's existing historical-replay limitation; do not claim verified midnight completion times.
3. Compare wins, close/OT losses, and ordinary losses within similar market-probability ranges, separating home/away and season. Raw group differences otherwise mostly rediscover favorite strength.
4. Report counts and uncertainty alongside effect sizes. Treat team/season dependence, multiple comparisons, and small subgroup samples as limitations. Avoid ranking many mechanisms by nominal p-values.
5. Label all retrospective associations exploratory. Any revised predictive specification needs separately labelled chronological evidence; do not tune or reselect using the repository's frozen final test.

The five-season injury-count coverage above was measured using the existing issuance and count validation rules; 97 games remain unavailable. No fitted effect, causal identification, or profitability evaluation was performed in this literature note. The studies motivate a small prespecified feature set; they do not supply historical coverage or a validated upset detector.
