# Ordered predictor improvement backlog

Prepared November 16, 2026 from [all six independent reviews](predictor-six-agent-review-2026-11-16.md).
Tasks 1–12 were implemented in order in the November 16–17 session. See the [implementation and six independent reviews](predictor-post-implementation-six-reviews-2026-11-16.md). Tasks 13–14 remain deferred. The plan and review grades are not promises of improved forecast accuracy.
Duplicate findings are merged. Order favors factual correctness, daily usability,
then interpretable evidence, then optional analyses requiring additional data.

## Rules for every task

- Reuse the current eight sections and existing data/components; no new top-level tab by default.
- Preserve DARKO-first presentation, the Team model option, saved forecasts, original
  prices, evidence labels and frozen model experiments.
- Keep contemporaneously saved predictions, reconstructed estimates and replays
  distinguishable; do not combine their success rates or manufacture missing records.
- Keep spending at zero. Confirm any dependency, structural reorganization or deletion
  before proceeding. No actual wagering or account integration is part of this plan.
- Check each changed flow in desktop/mobile light/dark modes, keyboard use and relevant
  loading/empty/error states. Test data calculations at their shared source. Commit
  completed tasks individually; release small verified changes instead of one large rewrite.
- Reviewer suggestions are hypotheses about usefulness. Do not alter statistical
  gates, fit features or claim improved prediction accuracy merely to improve a review score.

## Ordered tasks

### 1. Correct explanations, empty states and obvious input friction

**Includes:** stale Guide description of the removed three forecast picks; inconsistent
model names; Compare's Team-only identity; premature profit language; jargon in warmup,
passes and units/yield; repeated warnings; generic Upset empty-state advice; duplicate
same-team Compare submissions; ambiguous update labels and report-source names.

**Deliver:** correct Guide/model routing and group basic reading instructions before
advanced betting methods. Use concise stage-specific betting copy, collapse empty
accounting details, and distinguish collecting/not evaluated from an active policy's
no-bet decision. Keep essential limitations visible once; put operational detail in
disclosures. Show an actionable completed-games option when no upcoming underdogs
remain. Validate duplicate teams inline while retaining server validation. Label
schedule versus ratings freshness and the general Sleeper reports source accurately.

**Done when:** no current section contradicts another; empty states explain the real
reason and next action; no picks or readiness dates are invented. **Depends on:** none.

### 2. Make navigation, URLs and return visits reliable

**Includes:** hidden mobile tabs, only some initial hashes working, reload returning
to Today, missing Back/Forward, lost scroll position and inability to share a view.

**Deliver:** valid routes for all tabs, Back/Forward, reload persistence and invalid-link
fallback. Make mobile overflow discoverable and keep the selected destination visible.
Add validated date/team/game URL state as the corresponding views support it, with a
copy-link action. Restore useful per-section position without moving keyboard focus
unexpectedly. Distinguish links to current forecasts from immutable saved records.

**Done when:** a visitor can open, refresh, share, leave and return to the same view
on a phone or with a keyboard. **Depends on:** none; before game-link work below.

### 3. Restore Today's usefulness after tipoff

**Includes:** misleading “without a pregame forecast” group, no final scores or saved
prediction link, raw “End period” wording and disconnected Player reports actions.

**Deliver:** upcoming/in-progress/finished states; scores and conventional status when
the source supplies them; an obvious link to the existing saved prediction and result.
Only call a forecast missing when its saved record is actually absent. Keep Player
reports as a secondary action. First version can link to Archive, not a new endpoint.

**Done when:** a fan can check a finished game's result and original prediction from
Today without searching again. Never generate new post-tipoff probabilities.
**Depends on:** task 2 for reliable links; does not wait for the full game view in task 7.

### 4. Make Archive and game lookup fast and accessible

**Includes:** several screens of charts before details, oldest-first results, repeated
status text, binary zigzag clutter, delicate mouse-only chart points, inconsistent
date controls and home-margin wording that makes away fans mentally reverse signs.

**Deliver:** immediate access to game details, newest-first rows, chronological chart
order, collapsible secondary/replay analysis and compact discrete outcomes instead
of connected binary results where appropriate. Keep all requested win/margin/total
analysis accessible. Provide a keyboard-accessible chart-game list or selected-game
stepper rather than hundreds of tab stops. Reuse calendar conventions and clear-filter
actions across applicable screens. Lead game summaries with “Team by X” and retain
signed technical errors in details. Use consistent small team identifiers/logos where useful.

**Done when:** a visitor can reach a recent matchup in one obvious action and inspect
the same information without precise pointer input. **Depends on:** task 2.

### 5. Make evidence scope and filtering consistent

**Includes:** equally prominent prospective/retrospective results, misleading comparison
denominators, filters affecting lists but not summary cards, wasted Vegas summary column,
and overlapping purposes of Picks/Vegas/Upset/Archive.

**Deliver:** genuine pregame evidence first, retrospective results in a secondary
disclosure, and scope/count labels beside every aggregate. Keep fixed study aggregates
fixed and explicitly labeled; show separate filtered counts instead of silently changing
the research cohort. Move the Vegas explanation above its grid. Add short purpose
lines and contextual links; align menu/page terminology without creating another tab.

**Done when:** a team filter cannot reasonably make an all-league percentage look
team-specific, and retrospective performance cannot be mistaken for live results.
**Depends on:** task 1; coordinate with task 4.

### 6. Audit retained data and explain coverage gaps

**Includes:** missingness/collection funnel, generic pass reasons, uncertain revision
history, exact lineup provenance and data prerequisites for later comparisons.

**Deliver:** inventory existing stored fields and timestamps; distinguish retained
history from data that must be collected going forward. Add a compact coverage view:
scheduled, captured on time, usable forecasts/prices, settled and training-eligible.
Group failures using defined reasons, distinguish unknown causes, and expose last
successful collection. If new fields are necessary, add only those needed by approved
analyses and start prospectively; keep private raw DARKO snapshots private.

**Done when:** unique-game counts reconcile and later features have explicit data
contracts rather than assumed historical availability. **Depends on:** task 5's scope rules.
Audit/data collection may run alongside tasks 2–5 so future evidence is not lost.

### 7. Connect one game across forecasts, reports, prices and results

**Includes:** the shared game view requested by multiple reviewers, source mismatch,
exact lineup assumptions, repeated Upset probabilities/context and opaque score reasoning.

**Deliver:** extend existing game details into a shared destination reached from Today,
Archive, Vegas and Upset Watch. Separate current and frozen estimates. Show DARKO and
Team, result, relevant prices/times, actual forecast-source assumptions and excluded
players when available. Unknown injury coverage must not look like a confirmed zero.
Explain DARKO's pace/offense/defense score components from its actual calculation;
explain Team through its own fitted contributions. Remove repeated probability prose.

**Done when:** one game can be understood without piecing together five sections;
displayed components reproduce its estimate and historical inputs are not replaced by
current reports. **Depends on:** tasks 2, 3, 5 and 6. Do not expose private source CSVs.

### 8. Add a concise daily recap and basic miss analysis

**Includes:** yesterday/today performance, largest misses and whether the error was
in the projected margin, combined points or both.

**Deliver:** selected-date correct/graded count, pending/missing coverage, mean absolute
margin/total error and a few biggest errors with game links. Offer same-game comparison
for both models; keep replays separate. Show overtime effects only where source data
support them. Do not invent a basketball cause from a final score alone.

**Done when:** a returning fan can understand the day's outcomes in one compact block,
with sample sizes and original game records available. **Depends on:** tasks 4–7.

### 9. Add fair model comparison and calibration

**Includes:** matched DARKO/Team/market performance, reliability by probability band,
expected versus actual wins and interpretable general score errors.

**Deliver:** common-game comparisons alongside each model's coverage, explicit timing
and provenance, log loss/Brier error, fixed model-probability calibration bins with
counts, and margin/total bias and absolute error. Keep this distinct from existing
market-underdog bands. Suppress unsupported detail rather than smoothing sparse data.

**Done when:** readers can ask whether a 70% estimate behaves like 70%, without treating
one loss as proof of a bad probability or different coverage as model superiority.
**Depends on:** tasks 5 and 6; task 8 provides reusable summaries. Freeze definitions
before examining new results; uncertainty claims need an appropriate dependence-aware method.

### 10. Add convenient team preferences and dated schedule browsing

**Includes:** followed teams, remembered explicit filters/model choice and
Yesterday/Today/Tomorrow browsing with a useful no-games state.

**Deliver:** optional browser-local favorites with reset and All teams, retained
explicit browsing preferences, and actual dated schedules. Yesterday opens saved
results; Tomorrow can show fixtures before forecasts are ready. No accounts or paid
notifications. Preferences must not silently filter official evaluation aggregates.

**Done when:** repeat visitors reach their teams quickly; blocked storage, New York
midnight, postponements and unavailable future rotations behave sensibly.
**Depends on:** tasks 2, 3 and 5. This independent convenience work can move earlier
if it does not delay evidence/correctness fixes.

### 11. Make betting decisions and their evidence inspectable

**Includes:** full trial history, best observed same-side price, usable-book preferences,
probability/price sensitivity, decision-linked closing prices, cumulative paper profit,
maximum drawdown and price-shopping contribution.

**Deliver in order:** (a) all completed trials, including retained/failed candidates,
with training/test boundaries; (b) best valid observed price and minimum required price
in familiar odds units, separate from the official selection; (c) explicitly assumed
sensitivity scenarios and probability cushion; (d) frozen-decision versus named closing
reference; (e) chronological profit/drawdown once selections exist. A fixed reference-book
comparison must use the same selected sides and report missing quote coverage.

**Done when:** a visitor can see why a candidate was promoted, what price was saved,
and how results depend on price, without confusing quoted paper returns with real fills
or assuming positive closing-line movement proves profit. **Depends on:** tasks 5, 6
and 9. Do not delay useful collection/trial explanations while waiting for profit samples;
do delay profit charts that would otherwise be empty or misleading.

### 12. Add an honest forecast revision history

**Includes:** earlier/current probability, changed minutes/source times, visible model
switches and the immutable version used for grading.

**Deliver:** begin with previous/current and meaningful saved changes, not a complex
chart. Show an explanation only when retained inputs support it; otherwise say inputs
changed. Distinguish DARKO-to-Team fallback from a same-model revision. Record only
necessary future snapshots when past history is incomplete.

**Done when:** visitors can explain the observed change without fabricated historical
curves or causal claims. **Depends on:** tasks 6 and 7; use bounded storage.

### 13. Add a separate hypothetical rotation/absence tool

**Includes:** questionable player out/limited, explicit replacement minutes and resulting
change in margin, total and win chance.

**Deliver:** one bounded alternative to a saved projected rotation, transparent minute
redistribution and the existing forecast as reference. Conserve 240 minutes per team,
respect exclusions and plausible caps, and clearly label scenarios as hypothetical.
Do not add a second injury penalty to already-adjusted DARKO minutes.

**Done when:** the scenario is mechanically valid and interpretable. Changing official
replacement logic requires separate prospective validation, not just a plausible scenario.
**Depends on:** tasks 6, 7 and 9; verify source presentation constraints first.

### 14. Expand basketball diagnostics, then separately test new betting markets

**Includes:** opponent-context team trends; fixed rest/home/pace/rotation-uncertainty
upset groups; enriched postgame explanations; fixed-window drift and score-error
diagnostics; possible future spread/total probability modeling.

**Deliver in order:** descriptive trends with counts and earlier opponent context;
prespecified error/upset groups; verified final box-score factors and saved pregame
expectations where coverage permits; then a separately frozen chronological score-
distribution experiment, including pushes and overtime treatment, before any spread/
total betting selections. Explain shooting/pace/turnover misses as postgame observations,
not as proof those outcomes were predictable.

**Done when:** each analysis has adequate, timestamped coverage and declared definitions.
New model factors or markets require independent out-of-sample evidence and must not
reuse final-test results for tuning. **Depends on:** tasks 6, 9, 12 and any required
new verified data. These are conditional research tasks, not promised production features.

## Deliberately deferred

No new tabs for each analysis, arbitrary upset/confidence scores, automatic wagering,
parlays, player props, live win probabilities, paid feeds, account systems or notification
services in this backlog. No simulation-count increase as a substitute for a tested
distribution. No relaxing existing sample gates to populate the page. No streak or
head-to-head narrative promoted into a model factor without evidence.

## Release checkpoints

After tasks 1–5, repeat the three UX perspectives on the corrected visitor journeys,
including populated pregame and postgame states. After tasks 7–9, check that game
context and comparative evidence are accurate and understandable. Review conditional
research tasks against statistical/data requirements, not agent scores. Physical phones,
Safari/Firefox and assistive technology should supplement the earlier Chromium-emulated
inspection before claiming broad accessibility coverage.
