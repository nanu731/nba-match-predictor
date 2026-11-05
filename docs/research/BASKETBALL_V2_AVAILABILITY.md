# Historical availability and basketball v2 feasibility

Checked November 5, 2026. This work adds a separate historical availability dataset and reader; it does not fit a model or change frozen forecasts. No package was installed, no paid service/account/cookies were used, and original artifacts were preserved.

## Result

**Historical availability is feasible with existing tools.** A bounded official-PDF check and a publicly released, compact transformed archive remove the earlier assumption that only current Sleeper statuses are available. The resulting evidence is retrospective: report headers establish document issue times, not independently logged original publication availability.

Three public SportsDataverse RDS assets were fetched once into ignored `data/cache/availability_history/`. They are readable with base R. The publisher documents Eastern-naive report times, source names/statuses, explicit `NOT YET SUBMITTED`, and retrospective name-to-NBA-ID matching. Its archive is a transformation of official reports, rather than an NBA-operated API. [Publisher schema](https://py.sportsdataverse.org/docs/nba/reference/loaders/stats#load_nba_stats_injury_report), [release and matching provenance](https://github.com/sportsdataverse/sportsdataverse-data/releases/tag/nba_stats_injury_report)

| Ending season | Raw rows | Distinct report versions | Named rows without publisher NBA person ID | Source RDS bytes |
| --- | ---: | ---: | ---: | ---: |
| 2024 | 201,552 | 2,083 | 2,987 | 509,237 |
| 2025 | 215,095 | 2,050 | 2,844 | 541,092 |
| 2026 | 376,069 | 3,439 | 3,129 | 793,249 |

These are direct counts of the fetched assets. Raw `NOT YET SUBMITTED` row counts are 18,996, 19,611 and 33,327 respectively. The three duplicate identity keys in 2024 are repeated `UNK@UNK`/`Non-NBA Team` submission rows, outside the NBA regular-season cohort. There are no duplicate identity keys in the other two assets. Full source URLs, SHA-256 hashes, retrieval times, per-date version counts and limitations are recorded in `data/availability_history_audit.json`. Computed hashes also agree with the release's published asset digests. [Publisher asset metadata](https://github.com/sportsdataverse/sportsdataverse-data/releases/expanded_assets/nba_stats_injury_report)

## Six official PDF requests and five local extractions

Exactly six distinct historical official PDF URLs were requested. Five returned HTTP 200; the old-style January 2026 filename returned 403. No bypass or request sweep was attempted. Local Python `pypdf`, `pdfplumber`, `fitz`, `PyPDF2`, `pdfminer` and `Quartz`, R `pdftools`, and `pdftotext` were absent. System Swift/PDFKit and Objective-C/PDFKit both successfully extracted the five documents using an isolated temporary module cache; no dependency was needed.

| Official source | Internal header, Eastern | Pages | `NOT YET SUBMITTED` rows |
| --- | --- | ---: | ---: |
| [2023-10-24 `_05PM`](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2023-10-24_05PM.pdf) | 2023-10-24 17:30 | 4 | 5 |
| [2024-01-15 `_05PM`](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2024-01-15_05PM.pdf) | 2024-01-15 17:30 | 9 | 5 |
| [2024-10-22 `_05PM`](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2024-10-22_05PM.pdf) | 2024-10-22 17:30 | 4 | 7 |
| [2025-01-15 `_05PM`](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2025-01-15_05PM.pdf) | 2025-01-15 17:30 | 10 | 5 |
| [2025-10-21 `_05PM`](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2025-10-21_05PM.pdf) | 2025-10-21 17:30 | 4 | 8 |
| [2026-01-15 old `_05PM`](https://ak-static.cms.nba.com/referee/injury/Injury-Report_2026-01-15_05PM.pdf) | Inaccessible: HTTP 403 | — | — |

For each successful document, every archived raw player name appears in the extracted source text; the status vocabulary, internal report header and submission-state counts agree. This is a bounded content check, **not an independent complete cell-by-cell PDF table parser**. The PDFs themselves supply names/team/matchup rather than stable player IDs. Wrapped reasons, suffixes and inherited table columns require careful parsing.

The publisher documents a switch from hourly reports to 15-minute reports after December 21, 2025. Its January 15, 2026 archive actually contains 20 report versions, including 17:15 and 18:00 but not 17:30. The failed old filename therefore proves neither a missing day nor an unavailable archive. The historical official landing page redirects to the current season, so it is not a verified historical index. [Release cadence](https://github.com/sportsdataverse/sportsdataverse-data/releases/tag/nba_stats_injury_report), [official landing page/policy](https://official.nba.com/nba-injury-report-2026-27-season/)

## Fixed issuance tier and measured coverage

The implemented contract is **120 minutes before scheduled tipoff**, with a maximum report age of 24 hours. For each game, choose the latest archive report version globally no later than that cutoff, then inspect that version's game/team rows. Never substitute a newer report or silently fall back to an older, more complete report. Both teams receive explicit coverage records. A missing team, missing game, stale report or unsubmitted team remains unknown. A listed team does not establish that every unlisted player is healthy.

| Starting season | Existing completed regular-season games | Both teams explicitly listed | Games retaining missing coverage |
| --- | ---: | ---: | ---: |
| 2023 | 1,230 | 1,198 | 32 |
| 2024 | 1,230 | 1,218 | 12 |
| 2025 | 1,230 | 1,221 | 9 |

The normalized CSV has 40,393 rows for these 3,690 games. Of 7,380 team coverage records, 7,326 are listed, 52 have missing teams and two have a missing game. No selected report is later than its cutoff. All selected versions are within 14.5 hours of issuance; none breaches the declared 24-hour cap. Raw submission failures remain preserved in source audits even though this fixed issuance cohort has no selected `NOT YET SUBMITTED` team. Outcomes, actual starters, minutes and target-game DNP never select a report.

**RDS timezone trap:** its timestamp has no timezone attribute and encodes printed `17:30` as a naive epoch. Default local R display showed `13:30 EDT`. Treating that epoch as actual UTC would admit injury information four or five hours early. The reader recovers wall time using `format(..., tz="UTC")`, reinterprets it in `America/New_York`, and converts to UTC. All five PDF headers verify this conversion, including winter's five-hour offset. Repeated fall-back clock times use the later possible UTC instant; nonexistent spring clock times fail validation.

## Identity and integration contract

`read_availability_history()` reads the saved issuance cohort. `availability_for_game(archive, game, players=NULL, cutoff_minutes=120, max_report_age_hours=24)` returns `rows`, explicit `teams` coverage, report/cutoff UTC, `coverage_ready`, `player_mapping_ready`, and the retrospective warning. Saved snapshots reject a different cutoff or changed schedule; rebuilding needs the ignored full archives.

Rows retain `forecast_game_id`, `espn_team_id`, raw `report_player_name`, `status`, `reason`, report/cutoff timestamps, coverage, source URL/hash/retrieval, and **separately named** `archived_nba_game_id`, `archived_nba_team_id`, `archived_nba_person_id`, `archived_match_method`. Those publisher NBA mappings may use later season boxes/rosters, so they are provenance only and never a historical predictive identity crosswalk.

An ESPN player mapping is made only from uniquely normalized exact name plus ESPN team in **strictly earlier game-date player box history**. Name suffixes/accents normalize; aliases and initial guesses do not. No prior match or multiple prior identities leaves the mapping unavailable/ambiguous. Target-game actual roster, DNP or later trade history cannot repair it. This still does not verify active membership on the target date; dated transactions remain a separate prerequisite for full rotation reconstruction. The fixed dataset supplies injury labels; it does not establish expected minutes or causal player quality.

One subsequently authorized current-season probe fetched that 2026–27 RDS (62,689 bytes; publisher update November 4, 2026 at 15:05:49 UTC). Its 26,886 rows contain 305 versions, but the latest internal report is November 4 at 00:00 Eastern/05:00 UTC. At retrieval on November 5 at 05:47 UTC, that report was already more than 24 hours old. Thus fresh retrieval does **not** establish a current report. Its SHA-256 `fb48975811c27328351f592a702143fa3566d3dca030ede1236cc750bcbfbfe4` matches the publisher. Exact metadata is in the audit. Current Sleeper retrievals have unknown injury publication times and are not equivalent to this issuance tier. [Current publisher asset listing](https://github.com/sportsdataverse/sportsdataverse-data/releases/expanded_assets/nba_stats_injury_report), [Sleeper public API scope](https://docs.sleeper.com/)

`basketball_current_availability()` verifies archive hash/source, actual report age, retrieval age, fixed issuance, source coverage and earlier identity. It returns the core tier before the 120-minute issuance time, after scheduled tipoff, or on any unresolved/future/stale evidence. After issuance and before scheduled tipoff it may call `basketball_refresh_current_availability(game_or_season, force=FALSE, now=Sys.time(), fetch=..., cache_dir=...)`. A scalar season means the NBA starting year; an injected `fetch(url,destination)` supports network-free tests.

The refresh permits at most one public attempt per rolling 24 hours, counting manual/failed attempts and the current probe's existing retrieval time. `force=TRUE` does not bypass that budget. A persisted global attempt record and atomic lock prevent repeated/concurrent requests; the public GitHub ending-season RDS URL is fixed, with no credentials, a 20-second request timeout, no configured retry and a 5 MiB candidate-size cap. Source/season/schema/time/hash validation occurs before cache replacement. Future report times and regression of the latest accepted report time are rejected. Successful raw cache and metadata survive failed retrieval/validation; replacement preserves rollback copies until both candidate files publish. Actual report age remains separate from retrieval age, and stale reports still select the core tier. Daily checks can miss intraday updates and do not promise a dependable live feed. No extra request was made for this operational repair. A valid result still carries the archive's original-publication-availability limitation; the current probe fails the freshness gate.

## Optional injury feature implementation

`R/basketball_injury_features.R` independently exposes `build_basketball_injury_features(games, players, archive, target_game_ids=NULL)`. Optional target IDs restrict output/computation while the complete `games` index still defines prior history, so live fixtures do not recompute the whole archive. It uses exactly five indexed earlier current-season games per team, refusing to skip a missing box. The prior rotation is each player's pooled normalized minutes divided by five and totals 240. Only points, attempts, turnovers and assists in those same five games estimate player rates. Historical publisher NBA IDs do not repair ESPN identity. Every named report row must resolve uniquely against earlier player/team evidence; otherwise all optional features stay missing.

The six per-team features are sourced-out minute share, shot/turnover-proxy share, assist share, uncertain minute share, conditional scoring-rate change and conditional usage-concentration change. Signed home-minus-away features serve win/margin models; symmetric means serve total-score models. `Out`/`IR` remove reference exposure. Questionable, doubtful, probable and DTD statuses contribute uncertain load, with no invented participation probability. A missing player who already has zero reference minutes changes neither rotation nor scoring rate.

Replacements are a declared **conditional scenario**, not confirmed availability: other prior-positive teammates, including uncertain and unlisted players, retain their reference availability for this calculation. Missing minutes go to same-G/F/C teammates in proportion to reference minutes, iterating 48-minute caps. No unseen/zero-reference replacement is created; insufficient capacity withholds the whole tier. Scoring changes use the difference between complete rotations times prior points per normalized minute. This is a box-score rate proxy, not causal impact, RAPM or a fixed star penalty. Exact formulas, units, source timing and eligibility are recorded in `data/basketball_injury_dictionary.json`; per-team rotations/statuses/allocations are attached as `team_audit` on the feature table.

The module has no fit or automatic probability adjustment. Measured full-history feature coverage requires the separately produced player dataset with actual `points`; a missing points column explicitly withholds the tier. The future-data tests cannot certify the original publication time of retrospectively fetched historical boxes.

## Small basketball extensions justified for exploratory development

Post-study clarification: these are the earlier research proposals. The sealed
V2 comparison actually tested an uncentered three-attempt-share × opponent
allowed-three-accuracy product, not the centered attempt-allowance alternative
suggested below. Neither version establishes defensive shot-quality control.
See `docs/experiments/BASKETBALL_V2_CORRECTIONS.md` for the saved schema and allocation limitations;
the original implementation, dictionaries and predictions remain unchanged.

These are **project hypotheses**, not transferable published coefficients or promised accuracy improvements:

- Separate scoring efficiency from estimated possession volume. Lag all team box counts by earlier New York game date, reconcile overtime, aggregate counts before forming rates, and keep any opponent adjustment trained on earlier data only. Use eFG `(FGM + 0.5*3PM)/FGA`, offensive-rebound opportunity share, turnover rate and one declared free-throw-rate convention. The possession approximation's free-throw coefficient is an approximation rather than exact NBA possessions; the four-factor paper warns its appropriate value varies. Its accounting fit does not validate a pregame forecast. [Original four-factor research](https://arxiv.org/html/2305.13032v2)
- Use stable prior-season/league shrinkage with a small predeclared recency rule. Minutes/roles can change faster than shooting ability; DARKO motivates that distinction but supplies no fitted constants for this repository. [Author's methodology](https://www.darko.app/about)
- Track prior-minute continuity and the missing share of earlier offensive involvement separately. A box-score shot/turnover share is only a usage proxy; official usage measures plays consumed during court exposure. Expected rotations and replacement capacity must conserve 240 regulation player-minutes. Injury adjustments should describe changes relative to the reference rotation already encoded by the team baseline. EPM's published approach combines expected playing time with predictive player impact, rather than fixed star penalties. [NBA usage definition](https://www.nba.com/stats/help/glossary#usgpct), [EPM methodology](https://dunksandthrees.com/about/epm)
- After main effects, predeclare at most three centered offense-by-opponent-defense interactions: offensive rebounding versus opponent rebound allowance, three-point attempt share versus opponent three-point attempt allowance, and turnover tendency versus opponent turnover pressure. Use home/away reversal consistently and regularize. These are transparent, box-score-supported candidates; no source establishes their improvement here. The four-factor paper establishes nonlinear accounting relationships, not this specific predictive construction. Tiny head-to-head samples and target-game matchups are excluded. [Four-factor interaction structure](https://arxiv.org/html/2305.13032v2)

The old final test has already been inspected; new results must remain exploratory. Historical injury coverage now supports a separately labelled experiment. It does not solve missing identity, expected participation/minutes, dated membership, original publication availability, or same-horizon live operation. Fresh expert review assesses the artifact; it cannot manufacture future forecast evidence.

## Verification

`tests/test_historical_availability.R` passes: exact cutoff inclusion; future report exclusion; default-timezone trap; winter/DST conversion; missing report/team/game and explicit unsubmitted states; strict earlier-box identities; future/DNP perturbation invariance; ambiguous IDs; invalid dates/statuses/zero IDs; saved-cutoff/schedule mismatch; and a modified status failing its saved audit hash. `tests/test_basketball_injury_features.R` passes hand arithmetic, 240-minute conservation, equal-rate replacements, zero continuing-absence subtraction, future/target roster/DNP/outcome invariance, missing prior box, ambiguous identity/status, unsubmitted source, insufficient replacement capacity, perspective symmetry, and pre-issuance/stale-report live fallback. Its mocked refresh cases cover failed/manual/global daily throttling, preserved raw cache and metadata, successful newer reports, regressing/future/incorrect-season/status/corrupt payload rejection, exact source allowlisting and a new season's asset. `scripts/fetch_availability_history.R` rebuilds the historical snapshots from the cached three assets, verifies source hashes and the five official PDF comparisons, and publishes coverage before any model uses the data. No model was fitted by this work.
