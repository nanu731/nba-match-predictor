# Archive coverage and forecast evidence

The Archive now starts on **October 20, 2026**, opening night, and runs through
**April 11, 2027**, the regular-season endpoint. Each team's target is 82 completed
regular-season games; the league total is 1,230 unique games. The Cup championship,
preseason and postseason are excluded from this public view, with stored results
retained. Opening/end dates and the 82-game schedule are from the
[NBA's official schedule release](https://pr.nba.com/2026-27-nba-regular-season-schedule/).

Choose **Full regular season** and a team to view its completed/saved games since
opening night. Month, team and text search combine. Matching includes that team
at home or away. Both models' charts, correctness/error summaries and game details
use the same filtered game list. Clicking a chart point still opens the correct
game after filtering and pagination. All 30 teams are offered when the team feed
is available; game metadata provides fallback choices during a feed failure.

## What an estimate means

1. **Saved pregame:** an actual forecast recorded before tipoff. Verified records
   under the exact current model can also be recovered from the original local
   ledger, retaining their original issuance time. Hosted saved records take
   priority; recovery does not rewrite either ledger.
2. **Historical replay:** the unchanged Team model applied later to the historical
   matchup. It starts from the frozen April 12, 2026 state and uses only completed
   dates earlier than that game. Results from the entire game date are applied
   afterward, so neither that game's outcome nor another result on the same date
   becomes an input. Replay charts and accuracy are separate from actual saved
   pregame performance. Replays are excluded from the Guide's saved-pick percentage.
3. **Unavailable:** the required evidence or model inputs are absent. The game and
   its ESPN result remain visible. Missing estimates do not silently count as wrong,
   correct or 50%, and are not filled using today's player ratings.

The first replay period is October 20–November 5. It is a retrospective comparison,
not a new untouched test, model-selection exercise or a verified reconstruction
of exactly when overnight results became available. Actual saved records always
take priority, independently for win and score targets.

## Verified local recovery on November 7, 2026

The results cache contains **123 completed games from October 20–November 5**.
All 123 have an available fixed Team win calculation: 16 genuine compatible
pregame records and 107 labeled replays in the current preview. Fourteen of the
genuine records were added from the local ledger; two were already hosted locally.
The same period has 45 Team score estimates: two genuine and 43 replayed. The other
78 games lack enough prior current-season history under the original score model.
The first eligible score estimates are October 30. Its five-earlier-games rule was
not relaxed to fill the Archive.

No project database or cache contained pregame DARKO forecasts or player-rating/
rotation snapshots for October 20–November 5. Those historical DARKO cells are
unavailable. If a genuinely dated, compatible pregame snapshot is recovered later,
the existing snapshot checks can reconstruct its estimate with a label. An earlier
date selected using current ratings is not equivalent to a saved historical input.

These counts describe this local preview's available evidence, not a promise of
future accuracy or a claim that every future game will have both forecasts. ESPN
finals and saved estimates accumulate through the season; source failures can leave
prediction gaps even when all 82 results are eventually available for a team.

The original model files, frozen experiments and November 6 Vegas/Upset Watch
comparison cutoffs are unchanged. The Archive update is local and has not been
pushed or deployed together with the pending Upset Watch draft.
