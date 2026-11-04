# Independent historical source sample

Predeclared before external lookup at 2026-11-04 22:42:24 UTC: sort the frozen CSV by `tipoff_utc`, then `game_id`; select the first and last game of each start-year season. No substitutions or additional games.

| Season | ESPN ID | Eastern date | Away at home | Frozen away–home score |
|---|---|---|---|---|
| 2023–24 | 401584689 | 2023-10-24 | Lakers at Nuggets | 107–119 |
| 2023–24 | 401585828 | 2024-04-14 | Trail Blazers at Kings | 82–121 |
| 2024–25 | 401704627 | 2024-10-22 | Knicks at Celtics | 109–132 |
| 2024–25 | 401705766 | 2025-04-13 | Suns at Kings | 98–109 |
| 2025–26 | 401809243 | 2025-10-21 | Rockets at Thunder | 124–125 |
| 2025–26 | 401811055 | 2026-04-12 | Kings at Trail Blazers | 110–122 |

All six frozen records mark `neutral_site = FALSE`. Scores above describe the frozen CSV, not independently authenticated results.

## Source access findings

Two free source attempts were made through web retrieval between 22:42:24 and 22:42:53 UTC on 2026-11-04 (completion recorded at 22:42:53 UTC). Neither returned usable source content; these are attempted-retrieval times, not successful retrieval timestamps.

1. Official NBA seasonal results: [exact LeagueGameFinder request](https://stats.nba.com/stats/leaguegamefinder?LeagueID=00&Season=2023-24&SeasonType=Regular%20Season). Retrieval reported “not accessible via this tool”; no HTTP status or data was supplied. No season results were obtained. This does not establish whether the endpoint itself is unavailable or requires different request parameters.
2. Independent publisher: [Basketball-Reference, Lakers at Nuggets, 2023-10-24](https://www.basketball-reference.com/boxscores/202310240DEN.html). Retrieval returned HTTP 403 Forbidden. No score, team, date, or venue content was accessible. Further pages were not requested after this access denial.

No accounts, cookies, proxies, paywalls, dependencies, or additional sources were used. No current schedule was substituted for historical final scores.

## Field reconciliation

U = unverified from an independent source. The first game's Basketball-Reference page was attempted and blocked. Remaining games were not individually looked up after the source access failures; their successful retrieval timestamps and source content are unavailable.

| ESPN ID | Date | Teams/orientation | Final scores | Neutral venue |
|---|---|---|---|---|
| 401584689 | U | U | U | U |
| 401585828 | U | U | U | U |
| 401704627 | U | U | U | U |
| 401705766 | U | U | U | U |
| 401809243 | U | U | U | U |
| 401811055 | U | U | U | U |

Result: **0 of 6 games independently verified; 0 discrepancies established.** Neither outcome authenticates the frozen records. Existing season-count checks and reconciliation with another ESPN endpoint can detect coverage problems but do not independently authenticate individual games. This bounded audit leaves all six records' external verification outstanding. Frozen history, model results, predictions, and raw snapshots were not changed.
