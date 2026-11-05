# Basketball predictors and player availability: research notes

Checked November 4, 2026. Research only; no model, matchup implementation, dependency, or frozen evidence changed. Read alongside `docs/product/PRODUCT.md` and `docs/guides/MODEL_GUIDE.md`. Source statements below are distinguished from project recommendations; none establishes an accuracy gain for this application.

## Recommended order

November 5 implementation follow-up: the complete recommended sequence was
implemented as a separate fixed comparison in [Basketball V2](../experiments/BASKETBALL_V2_RESULTS.md).
It audited boxes, evaluated efficiency/pace and workload, established timestamped
availability, tested conservative replacement proxies, and bounded the final
matchup step to three style interactions. No candidate qualified for deployment;
the 497-game common development cohort missed the fixed 500-game gate. This is
an evidence-based retention of the simpler originals, not a claim that every new
input is useless. Own RAPM, tracking data and actual geographic travel remain
deferred for missing reliable free inputs. The dated research priorities below
record the reasoning before implementation. Earlier separate
[rotation](../experiments/ROTATION_EXPERIMENT.md) and [score](../experiments/SCORE_EXPERIMENT.md) reports are preserved.

1. **Audit and cache historical player/team box scores first.** ESPN's existing game IDs can retrieve player minutes and ordinary team statistics without another package or paid feed. Three successful samples establish feasibility, not season-wide coverage.
2. **Evaluate a small team-efficiency/pace extension separately.** Build strictly lagged offensive/defensive efficiency, possession estimates and four-factor summaries; compare against the unchanged team model in chronological development. This is a lower data burden than reconstructing lineups or a proprietary impact metric.
3. **Establish historical availability timing before injury adjustments.** Official historical NBA PDFs exist in two tested years, but the archive, identity mapping and report cutoffs need an audit. Until then, availability remains display-only under `docs/product/PRODUCT.md`.
4. **If that gate passes, test one rotation-change feature.** Estimate expected minutes and the quality of the players receiving vacated minutes; measure change relative to the rotation already represented in the team baseline. Learn its contribution from development games. Do not assign fixed percentage-point penalties.
5. **Defer own RAPM, tracking data and matchup interactions.** They require materially more data and validation. Published sophistication is a research lead, not a reason to implement every component.

These priorities are project judgments, not findings that a source tested on this repository.

## What published impact methods actually do

| Method | Primary-source finding | Practical implication |
| --- | --- | --- |
| RAPTOR | FiveThirtyEight's official repository separates box-score and on/off components and expresses total impact in points above average per 100 possessions. Its files are player-season or player-team-season summaries; historical variants use different inputs across eras. The publisher stopped updating sports forecasts in June 2023. | Useful historical methodological reference, not a current injury-aware feed or an archive of pregame ratings. Full-season values used earlier in the same season would leak later performance. [RAPTOR data dictionary](https://github.com/fivethirtyeight/data/tree/master/nba-raptor), [publisher repository and license](https://github.com/fivethirtyeight/data) |
| EPM | The current methodology combines a statistical player prior with regularized adjusted plus-minus. **Expected EPM** uses information before its date; **Actual EPM** describes the season. Team forecasts combine impact with predicted minutes and known availability. Game-optimized EPM already incorporates opponent, rest, venue and expected teammates. | The relevant concept is predictive impact × expected playing time. Do not mix Actual EPM with historical pregame inputs or add context adjustments twice. Public methodology is readable; paid data/API offerings do not meet this project's zero-spend constraint. [EPM methodology](https://dunksandthrees.com/about/epm), [subscription offerings](https://dunksandthrees.com/subscribe) |
| DARKO/DPM | DARKO forecasts player performance using stat-specific decay and other adjustments; DPM combines projected box-score performance and on/off information. Its roster explanation scales player DPM by the player's fraction of 48 minutes. | Ability and role should have different update speeds. Its exact fitted decay settings should not become arbitrary project constants. [DARKO methodology](https://www.darko.app/about) |
| BPM 2.0 | Daniel Myers's specification uses traditional box scores, estimated position/role and team performance. The team adjustment forces minute-weighted player estimates to match adjusted team efficiency. Position/role estimates use the season's data; defensive contributions absent from the box score remain difficult to identify. | BPM is not an independent measurement of team strength. A season-final BPM or game BPM whose ancillary estimates use later season data is not automatically safe for pregame replay. A locally recomputed pre-date variant must be labelled separately. [Author's BPM specification](https://www.basketball-reference.com/about/bpm2.html) |

Access limitations: the two original FiveThirtyEight methodology article URLs redirected to ABC politics during this check, so the RAPTOR claims above rely on the publisher's surviving repository. Direct BPM page retrieval returned 403; the search service returned indexed text from the author's page, including its calculation sequence and limitations. No inaccessible coefficient table was independently verified.

**DARKO history is not an original forecast archive.** Its own terms describe past ratings as retrospective pregame estimates that can change after refits. The site exposes a CSV download control and a public no-account assistant endpoint, but the chart-reuse permission explicitly does not grant a bulk-dataset license. Thus free charts do not establish an approved, reproducible bulk historical model input. [DARKO leaderboard](https://www.darko.app/), [assistant documentation](https://www.darko.app/assistant), [history and reuse terms](https://www.darko.app/assistant-terms)

### Regularized adjusted plus-minus: useful principle, substantial prerequisite

Joseph Sill's 2010 paper fits substitution-stint scoring efficiency using signed indicators for the ten players, possession weights and a home advantage, with a ridge penalty to stabilize noisy, correlated estimates. It separates a final test from parameter choice. **Its test predictions condition on the game's actual substitution history and possessions.** That evaluates player ratings given realized deployment, not the complete problem of predicting availability, minutes and game outcome before tip-off. [Sill, original paper, hosted copy](https://supermariogiacomazzo.github.io/STOR538_WEBSITE/Articles/Basketball/Basketball_Sill.pdf)

Project inference: do not transplant that paper's numerical accuracy, penalty, or minute cutoff. A home-built RAPM needs validated play-by-play, substitution reconciliation, correct possessions and a much wider player history. Ordinary box-score plus/minus cannot reconstruct who shared the court. The existing ridge-model machinery does not remove this data problem.

## A viable free box-score route, with measured limits

The primary ESPN endpoint is:

`https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event={existing_game_id}`

Small read-only probes returned HTTP 200 and two player/team box-score groups for each game below. The dates and IDs were matched to `data/history.csv`; this was not a full historical import.

| ESPN event | Scheduled UTC time in response | What was checked |
| --- | --- | --- |
| [401584689](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401584689) | 2023-10-24 23:30 | LAL–DEN, player/team/event IDs, named stat keys, minutes, DNP flags |
| [401704628](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401704628) | 2024-10-23 02:00 | MIN–LAL; its New York game date is October 22 |
| [401809244](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401809244) | 2025-10-22 02:00 | GSW–LAL; its New York game date is October 21 |

Observed fields include `header.id`, competition `date`, team `id`, `athlete.id`, `starter`, `didNotPlay`, and `statistics.keys` paired with each athlete's `stats`. Team data includes made/attempted shots and rebounds. LeBron James's ESPN ID `1966` appeared in both the 2023 and 2024 samples: evidence for a provider identifier, not proof of every player's cross-season stability. ESPN IDs differ from NBA and Basketball-Reference IDs; retain provider namespaces and verify crosswalks rather than joining names alone. [2023 response](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401584689), [2024 response](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401704628)

Important observed traps:

- Player minutes were integer-rounded; six sampled team sums ranged from 239 to 241. Preserve supplied values and allow rounding tolerance when reconciling regulation minutes; overtime needs a different total. Do not assert exact player-level possession exposure from these minutes.
- `reason = "COACH'S DECISION"` appeared even for players who participated. Interpret DNP reasons only together with `didNotPlay`; neither field records what was known before the game.
- DNP rows do not prove a complete historical roster or injury list. Missing players, empty stats and missing groups need explicit states.
- `meta.lastUpdatedAt`, `firstPlayWallClock`, and `lastPlayWallClock` existed in all three responses. They are useful audit candidates, but fetching them now does not prove the historical time at which a complete, corrected box score became available. Preserve the existing prior-New-York-date replay limitation.

All observations in this list come from the three linked primary responses. No payment, login, cookie extraction or new dependency was needed. A documented public API contract, rate limit, historical completeness promise, revision policy and bulk-use permission were not established. Use small, cached, resumable retrievals with attribution and conservative failure handling; do not advertise a guaranteed feed.

An official NBA alternative, [`cdn.nba.com/.../boxscore_0022300001.json`](https://cdn.nba.com/static/json/liveData/boxscore/boxscore_0022300001.json), returned HTTP 403 in the direct probe. It is not a verified working fallback in this environment. No blocking bypass was attempted.

Before a box-score dataset is model-ready, audit all eligible game IDs for missing games, duplicate player/team rows, stat-key changes, traded-player identity, missingness by season, minutes formats and overtime, and player/team total reconciliation. Keep raw responses local and ignored, preserve successful caches on failure, and publish counts from the actual audit. These checks have not yet been run.

### What can honestly ship immediately?

At this research checkpoint there are **three checked historical summaries, six team boxes, no full-season box-score audit, no fitted player-impact estimator and no reconciled Sleeper-to-ESPN crosswalk**. That supports a source-feasibility finding, not an automatic numerical injury adjustment.

The locally saved November 4 Sleeper catalogue was independently counted: 2,176 records (2,146 individuals and 30 fantasy-team DEF entries), 112 nonempty individual injury statuses (`Out`: 83, `DTD`: 24, `IR`: 5), and zero nonempty `espn_id` fields. Names and teams are mapping candidates, not verified identifiers. `news_updated` is present but was not established as the publication time of an injury report. The response does not show who reported each item first or establish status completeness. [Primary catalogue route](https://api.sleeper.app/v1/players/nba), [free noncommercial API documentation](https://docs.sleeper.com/)

**Immediate product recommendation:** retain the baseline probability; display attributed availability with unknown timing/mapping honestly. A user-editable rotation scenario may redistribute minutes and check that both rotations are complete, but should not display a freshly invented injury-adjusted probability. Abstain when identity, available replacements or player history is unresolved.

**Smallest subsequent experimental estimator:** fit prior-game home margin against signed home/away player minute fractions plus venue, using ridge shrinkage in existing base R. Label it a *game-level rotation association*, not RAPM, EPM or causal injury impact. This coarser model is a project hypothesis inspired by the penalized lineup-regression principle in [Sill's paper](https://supermariogiacomazzo.github.io/STOR538_WEBSITE/Articles/Basketball/Basketball_Sill.pdf); the paper does not validate this aggregation. Game-level minutes are affected by score, foul trouble and coaching, and players often move together, so even regularization cannot isolate causal replacement effects. A few recent games are inadequate to estimate many player coefficients credibly. Fit on sufficiently broad earlier history, use one shared player universe and explicit unknown-player handling, and test forecasts made with predicted minutes. Realized-minute tests must be labelled conditional diagnostics. Only after fitting and integrity checks could an isolated, explicitly experimental panel show its conditional margin change; chronological evidence is still required before promoting it to the main probability.

A simpler raw on/off proxy derived from box-score plus/minus and minutes is not a justified automatic penalty: it conflates shared teammates, opposing bench units and game state, while rounded minutes distort off-court exposure. This follows directly from the teammate/opponent problem motivating adjusted plus-minus in the same primary paper.

## Availability archives: promising, not solved

Two free official NBA historical PDFs were accessible and contain report time, game date/time, matchup, team, player name, status and reason: [October 24, 2023](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2023-10-24_05PM.pdf) and [October 22, 2024](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2024-10-22_05PM.pdf). Both URLs end in `_05PM`, but **the internal headers say 05:30 PM**. Use the document header, not a guessed filename timestamp. The tables lack stable player IDs and include `NOT YET SUBMITTED` teams; their absence must not become “healthy.” These two samples do not establish complete daily archives or original publication availability.

The current official policy calls for advance and game-day submissions with exceptions and continual updates. The former 2023–24 landing URL redirected to the current season, so it did not establish a historical index. [Current NBA policy and report links](https://official.nba.com/nba-injury-report-2026-27-season/)

Recommended feasibility audit: choose a forecast cutoff first, find reports with internal timestamps no later than that cutoff, preserve source URL/document/hash/report time/retrieval time, verify each game's coverage, and resolve player names with dated team membership. Record unknown, not submitted, ambiguous identity and unavailable report separately. A report before tip-off is still too late for a declared morning forecast. Current news, actual participation, starters and realized minutes cannot fill historical pregame gaps.

## How to measure replacement impact without counting the team twice

Proposed accounting, **not fitted coefficients or a proven model**:

`rotation change = sum_i [(expected minutes_i - reference minutes_i) / 48] * prior impact_i`

Use pre-cutoff information for both minute sets and the player rating. Each regulation rotation totals 240 player-minutes, so signed minute changes sum to zero. Vacated minutes go to identified available teammates with plausible caps; they do not disappear. A missing star's effect is the quality difference versus the players who replace those minutes. Average-player impact zero and a metric's theoretical replacement level are different reference concepts. The minutes scaling is consistent with [DARKO's roster explanation](https://www.darko.app/about); the rotation-deviation construction is a project hypothesis.

The reference rotation should approximate the historical exposure already encoded in Elo/recent margin, including existing absences. A player absent for weeks may already be largely reflected in that baseline; subtracting his full healthy value again would overstate the adjustment. Trades, debuts and returns need explicit dated membership and reference rules. BPM's team adjustment creates additional overlap with team-strength inputs. A delta reduces this risk but cannot mathematically guarantee its elimination: test whether it adds information conditional on the unchanged baseline.

Start with a transparent lagged minutes estimate and shrink uncertain player ability toward a declared prior. Do not call a handful of box-score averages “EPM” or “RAPM.” If no defensible free pre-date impact input exists, keep the adjustment as a labelled scenario or postpone it. For questionable players, compare explicitly labelled in/out rotations; averaging their win probabilities requires a justified participation probability, not an invented mapping from status labels. Minutes restrictions require sourced evidence or an explicit hypothetical assumption.

## Team efficiency, pace and style: research candidates

Pace measures possessions per 48 minutes. [NBA glossary](https://www.nba.com/stats/help/glossary) For efficiency, a published box-score approximation is `FGA + TOV - OREB + mu * FTA`; it is not exact possession counting. Poropudas and Halme emphasize that possession-ending free throws vary over time and team offensive rebounds can be missing from ordinary NBA summaries. Their four-factor framework uses shooting efficiency, turnover rate, offensive rebounding and free throws and shows nonlinear dependence between them. That is an accounting relationship, not evidence that contemporaneous factor values are pregame predictors. [Original research, October 2026 revision](https://arxiv.org/html/2305.13032v2)

Project recommendation: aggregate earlier counts before dividing, use opponent-side denominators for rebound opportunities, and declare the chosen turnover/free-throw-rate convention. Do not mix `FTM/FGA` with `FTA/FGA` under one name. Keep possession estimates consistent across training/inference, shrink short samples, account for overtime, and never import a final-season league constant or opponent rating into earlier dates. Start with lagged team efficiency and pace; any opponent-strength adjustment must itself be fitted using earlier games. Elo already adjusts for opponent strength, so compare incremental value and correlated inputs instead of presuming another adjustment helps.

For style interactions, Matthew Goldberg's original thesis models player-style combinations against opponent lineups and reports improvement in its own experiment. That motivates possible complementarity; it does not establish a portable gain here. [Original thesis record and abstract](https://dash.harvard.edu/entities/publication/0075cd04-4c76-4193-9b8f-5a3437bd1741)

Research-only hypotheses include three-point attempt profile versus opponent three-point allowance, offensive rebounding versus defensive rebounding, and ball security versus opponent turnover creation. Opponent-adjusted main effects should precede interactions. An eventual experiment should prespecify very few interactions, respect home/away symmetry, shrink them and compare chronologically; no matchup code is recommended now.

## Proposed basketball input backlog

This order is a project recommendation, not measured feature importance. Published
models do not establish universal weights for this app; learn any weights on
earlier development games and assess incremental value against the unchanged baseline.

| Priority | Input to investigate | Basketball purpose and test | Data/overfitting limit |
| --- | --- | --- | --- |
| 1 | Separate opponent-adjusted offensive and defensive efficiency, plus pace | Separate scoring ability from possessions; compare point and probability errors to Elo/margin alone. | Requires reconciled earlier team box counts, overtime handling and train-only opponent adjustments. |
| 2 | Lagged four-factor main effects: effective FG%, turnovers per possession, offensive-rebound share and a fixed free-throw-rate convention | Explain whether a team's advantage comes from shooting, protecting possessions, second chances or foul pressure. | Aggregate earlier counts before dividing; shrink small samples; avoid redundant versions of the same signal. The accounting relationship does not supply predictive coefficients. |
| 3 | Predicted minutes and incremental rotation quality | Test whether expected absences/returns and actual replacement quality add information beyond the team baseline. | Needs dated availability and membership; validate predicted minutes, not oracle realized minutes. The implemented calculator is exploratory only. |
| 4 | Schedule load and travel | Compare back-to-backs already present with three-in-four nights, trip length, time-zone changes and home/away stretches. | Game dates give some load features; travel needs verified venue/time information. Do not add overlapping rest penalties by hand. |
| 5 | Stable priors with separate update rates | Test whether recent minutes/roles should update faster than shooting ability; shrink short-season efficiency toward prior-season/league information. | Choose a very small declared decay/prior set on development only. DARKO's stat-specific forecasting motivates the idea, not transferable fitted constants. |
| 6 | Rotation continuity, role and usage redistribution | Measure whether returning players, new starters and missing primary creators alter who handles the ball and receives shots. | Requires broader player-box history; minutes and usage are separate targets. Positions alone do not identify a player's actual offensive role. |
| 7 | Style/matchup interactions — research only | Examples: offensive rebounding versus opponent defensive rebounding; three-point volume versus opponent shot allowance; ball security versus pressure; rim attempts versus rim protection. | Main effects first, then a few prespecified shrunk interactions. Head-to-head win streaks and tiny player-versus-player samples are poor substitutes for stable style data. No such input is implemented. |
| 8 | Shot quality, defensive tracking and garbage-time adjustments | Could distinguish difficult-shot luck from repeatable creation and remove misleading late-game exposure. | No reliable free reproducible tracking/history source was established here. Treat as later feasibility work, not a required dependency. |

The primary methodological sources for these proposals are the linked
[EPM methodology](https://dunksandthrees.com/about/epm),
[DARKO methodology](https://www.darko.app/about),
[NBA glossary](https://www.nba.com/stats/help/glossary),
[four-factor research](https://arxiv.org/html/2305.13032v2), and
[style-interaction thesis](https://dash.harvard.edu/entities/publication/0075cd04-4c76-4193-9b8f-5a3437bd1741).
They motivate hypotheses; the proposed ordering and tests above are ours.

## Evidence boundary

Preserve `data/model_selection.json`, the deployed baseline and its original historical predictions. The already-inspected 2025–26 final test cannot become an untouched test for these ideas. Label any new historical development as exploratory, freeze the next specification before a future cohort, and compare identical eligible games with coverage reported. Evaluate probability log loss, Brier score and calibration; minutes errors and margin errors answer different questions. Neither published metric reputation, oracle realized-minute tests, retrospective provider histories nor a review grade demonstrates future win-probability improvement for this app.
