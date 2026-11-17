# Six-agent predictor review — November 16, 2026

Six independent AI reviewers assessed the current predictor. Three inspected usability,
interaction and editorial presentation; three assessed additional features and analyses.
These are AI judgments, not human user studies or evidence of predictive accuracy.
The review was read-only: no website, model or production-data changes were made.

## Coordinator synthesis

| UX reviewer | Score |
| --- | ---: |
| First-time NBA fan | 70/100 |
| Interaction/accessibility | 72/100 |
| Sports editor/bettor | 68/100 |
| Arithmetic average | 70/100 |

Rubrics differ, so the mean is a summary of these opinions, not a calibrated benchmark.
Feature reviewers ranked opportunities rather than assigning arbitrary readiness grades.

### Fix first

1. Correct Guide copy that still describes the removed winner/spread/total daily cards.
2. Keep Today useful after tipoff: show available scores, distinguish started/final
   from missing forecasts, and link to the immutable saved prediction/result.
3. Give all sections stable URLs, Back/Forward behavior and discoverable mobile navigation.
4. Make Archive game details reachable immediately and latest-first; reduce repeated
   charts/status text. Provide an accessible alternative to selecting a graph point.
5. Compact the betting warmup view; distinguish not-yet-evaluated games from bets
   rejected by an active policy. Preserve the evidence gates.
6. Make prospective results primary, retrospective comparisons secondary, and scope
   every aggregate clearly when filters affect only its game list.
7. Identify which player reports and rotation assumptions a forecast actually used,
   separately from the general Sleeper feed and its refresh time.

### Feature order

1. Shared game details and stable links, reusing the Archive record.
2. Daily results recap, including coverage and largest defined errors.
3. Same-game model comparisons and calibration with sample support.
4. Coverage/pass-reason summary and complete policy-trial history.
5. Exact lineup assumptions and pace/efficiency score explanations.
6. Followed teams and next-day schedule browsing without accounts.
7. Forecast-change history after checking retained pregame snapshots.
8. Decision-linked closing-price comparisons, cumulative paper profit/drawdown and
   price/probability sensitivity once suitable observations exist.
9. Hypothetical rotation sensitivity and prespecified basketball error/upset analyses,
   kept separate from the production predictor until independently evaluated.

Avoid adding a tab for each feature, relaxing sample gates to manufacture picks,
retrospectively inventing missing forecasts, or presenting a point spread/total
estimate as a tested probability of a bet winning.

### Inspection limits

Live review occurred late on November 16, New York time. No pregame markets remained;
empty current prices were expected, not classified as a feed outage. The betting
API reported28/200 eligible settled games and no selected bets at inspection. The
UX panel inspected all eight menus in desktop Chromium, with mobile emulation and
selected keyboard/error-recovery checks. Feature reviewers used live menus/APIs,
source and existing protocols. No physical-device study, full screen-reader audit,
new model experiment, fresh external research or profitability validation was done.
Individual reports below state their narrower evidence and limitations. Temporary
screenshot paths are local supporting artifacts, not committed evidence files.

## Full independent reports


## UX — first-time NBA fan

### Independent UX review — first-time NBA fan

Reviewed November 16, 2026, around 10:55–11:00 PM New York time. Read-only live inspection of all eight sections at 1440×1000 and mobile navigation/selected flows at 375×812, using isolated Chrome through Playwright. Dark appearance inspected visually. Late-night empty pregame lists are expected; the criticisms below concern their presentation, not a claim of feed failure.

#### Strict score: 70/100

Rubric: navigation/findability 13/20; plain-language clarity 14/20; getting the fan's answer 12/20; visual hierarchy/readability 17/20; mobile convenience 14/20. This is a subjective product review, not a measured usability study. The underlying work is substantial and the dark style is convincing, but the visitor must understand too much of the project's internal organization before getting a simple game answer.

#### Highest-priority observed issues

1. **Today becomes a dead end after tipoff.** Every game appeared under “Games without a pregame forecast,” even though Archive has saved forecasts for today's games. Seven games were Final, but Today showed no actual score, saved pick, correctness, or direct archive link; each row instead repeated “Pregame forecasts are available until tipoff” and offered Player reports. This can look like forecasts vanished or were never made. Preserve the pregame-only inference rule, but show final/live score when available and a “Saved prediction & result” link; rename the group “Started and completed games.” Evidence: public/app.mjs lines181/186 and actual Today display. This is not a request for live win probabilities.

2. **Guide directly contradicts the current Picks page.** “Which model am I seeing?” still says Picks uses DARKO for winners/spreads and Team for totals, while the page has replaced those cards with a moneyline paper policy. A fan who reads the guide learns the wrong product. Replace this sentence with the current policy description. Evidence: public/index.html:184, observed live.

3. **Mobile navigation hides important destinations without explaining the gesture.** At375px the navigation viewport was346px wide versus512px content; Vegas was clipped and Upset Watch/Guide offscreen. There is no visible “More,” scroll cue, or indication of hidden destinations. Horizontal scrolling works technically, but new users may never discover the missing sections. Add a compact More menu or clear edge/arrow affordance; retain tab keyboard behavior.

4. **Archive charts are visually busy but offer a weak answer to “how well is this working?”** The connected orange win/loss zigzag and white probability curve dominate the page; the next chart connects binary right/wrong values across unrelated games. The lines imply continuity that is not useful, and identifying one matchup requires precise dot selection. At desktop the first model's charts already fill most of a screen; Team and replay charts push game details much farther down. Keep the data but favor a compact correct/incorrect strip and a rolling accuracy view, with a visible “Jump to games” link or collapsed secondary charts. An implementation should preserve point-level access and full model labels.

5. **Picks of the Day currently promises a payoff that it cannot give yet.** It says “Profit picks” and “Picks of the Day,” then gives zero selections, six all-zero record measures,28/200 training games, and eight passes. The restraint is statistically appropriate; the presentation makes the main section feel empty or broken. During collection, replace the six zero stats with one short status explaining that no betting selections are active yet and the next milestone; keep the complete record in a disclosure. Do not invent a launch date or start picking prematurely.

6. **Passed-game explanations expose internal vocabulary.** All eight saved passes read “Warmup or market baseline: no trained paper selection.” A common fan cannot tell whether these games were bad bets or the system simply is not ready. Use “Not evaluated for a bet yet — the model is collecting its initial training games,” group common reasons, and reserve policy IDs/technical terms for details. Evidence: live passed-game disclosure; src/betting-model.mjs:101.

#### Medium-priority observed issues

7. **Vegas uses equal visual weight for genuine pregame performance and after-game comparisons.** The screen showed75.0% pregame alongside100.0% comparisons made after the game. The headings are honest, but many readers will retain the larger number. Fold retrospective results under a clearly secondary disclosure and let pregame evidence lead. Do not combine samples.

8. **Search/filter semantics are inconsistent across analysis pages.** Archive filters change its charts; Vegas and Upset Watch say filters change only the list while headline totals stay unchanged. A fan filtering to Boston could think the75% number is Boston's. The small note is not enough for an intuitive contract. Either make summaries follow the same filters or label them prominently as “All games in November” and show a separate filtered game count. The smallest remedy is explicit scope headings next to each summary.

9. **Upset Watch's empty-state advice is generic when the real reason is knowable.** At this late hour its default Upcoming list was empty, while it prominently showed66 eligible games,50 saved,49 completed,15 underdog wins. “No games match. Clear the search…” suggests I applied a bad filter, although I did nothing. Say “No pregame matchups remain today” and provide a one-click “View completed games.” This does not mean the feature's underlying data are missing.

10. **Player reports can look current even when almost a full day old.** At10:55PM the player feed said updated1:09AM, and it listed53 reports. Daily refresh is disclosed, but the page is named Player reports and a fan planning around a late scratch needs the distinction immediately. Show the report age beside the heading and link to the authoritative latest status; do not silently treat every old report as a new change. Today should also explain which injury source/time its particular forecast used, on demand.

11. **Several pages compete to answer the same question with different vocabulary.** Picks has “Moneyline value,” Vegas has “DARKO vs. sportsbooks,” and Upset Watch shows DARKO minus sportsbook. Their purposes differ internally, but the visitor must infer which one to use. Add one concise purpose line at each top and contextual links: today's raw prices, saved model-vs-market results, underdog comparisons. Avoid another introductory essay.

12. **Archive detail order starts with old games rather than the recent results the user likely wants.** The November list began November1 and paginated30 of117. The date and search controls help, but a visitor checking last night's accuracy needs extra work. Default to newest completed games first or provide an obvious Newest/Oldest control; preserve chart chronological order.

13. **Compare is a useful sandbox but its default-model mismatch is easy to miss.** Today defaults DARKO; Compare uses Team only. The explanatory sentence says this, and the submitted Boston/Milwaukee comparison succeeded, but users moving between pages may assume their DARKO selection carries over. Put a “Team model” label directly on the result and next to the Compare action, not only in introductory text. No need to build DARKO hypothetical rotations as a quick fix.

#### Smaller but worthwhile polish

14. **Repeated disclaimer paragraphs bury the action.** Picks says paper policy, observed prices, not fills, threshold not proof, raw comparison not recommendation, prices are snapshots and no valid pairs. Each fact may matter, but all need not occupy top-level space together. Keep one prominent risk/status sentence, then an expandable “Method and limitations.” Preserve factual clarity; do not remove essential uncertainty.

15. **Terminology forces mental conversion.** Home scoring margin, combined points, probability error, paper unit, yield, market baseline and percentage points appear across different sections. Short local explanations are more useful than expecting the Guide to do all the work. Examples: “Home margin (+ means home wins)” and “Total points (both teams).” A one-unit record should explain that a unit is a fixed hypothetical stake.

16. **Status labels are not fan language.** “End period” appeared for Phoenix/Denver; it does not say which period, current score or whether overtime is involved. If the feed supplies period/clock, render a conventional scoreboard label; otherwise use “In progress” rather than a low-level provider status.

#### What is working

- Dark mode has a restrained charcoal palette, readable text and visible selected states; the serif sports-editorial identity feels distinct without decorative clutter.
- Full team names, explicit home/away roles, permanent odds observations and transparent “Unavailable” states are valuable.
- Archive team/date filters and expandable game details are useful; the inspected detail clearly separated replay from saved pregame evidence.
- The hypothetical comparison worked and displayed a clear matchup, date, probability and projected score.
- Sources and model limitations are unusually transparent. The problem is mostly where and how often they are shown, not their existence.

#### Suggested first pass

Fix the contradictory Guide sentence; improve Today's after-tipoff state and archive link; make hidden mobile tabs discoverable; simplify collection/pass copy; separate retrospective Vegas evidence from prospective evidence. These are higher value than adding decoration or more dashboards.

Skipped: physical-device testing, screen-reader testing, daytime pregame-state inspection, financial/model validation, and full light-mode visual review. No files or production data changed. Main review limitation: late-night state means pregame cards and active raw-moneyline tables were unavailable naturally, so their daytime usability needs a separate check.


## UX — interaction and accessibility

### Independent interaction and accessibility review

Reviewed November 16, 2026 (live evening slate). Score: **72/100**.

Rubric: navigation/orientation 12/20; core task completion 13/20; accessibility/keyboard 16/20; responsive presentation 15/20; recovery and truthful state communication 16/20. This is a reviewer judgment about the interface, not model accuracy.

Two-sentence assessment: The predictor has credible technical foundations—working native controls, keyboard tab navigation, retained data after an outage, and a readable dark palette—but several everyday journeys still end in confusing or needlessly long screens. Its largest weaknesses are losing the visitor's place, hiding final-game usefulness on Today, and mixing sophisticated betting terminology with inconsistent product explanations.

#### Highest-priority criticism

1. **Today becomes nearly useless after tipoff (high).** Live Today showed seven Final games and one End period game, all grouped as “Games without a pregame forecast,” each repeating “Pregame forecasts are available until tipoff.” It shows neither final score nor a link to the saved forecast, although Archive has saved forecasts for that date. This wrongly suggests that forecasts were never made and forces the visitor to discover the archive manually. Smallest remedy: distinguish Final/In progress from “forecast never saved,” show final scores already supplied, and offer a direct “Prediction and result” link carrying game identity into Archive. Do not calculate a fresh post-tipoff prediction. Evidence: `/tmp/ux-interaction-today.png`; `cloudflare/public/app.mjs:179–182`.

2. **Menus do not behave like navigable pages (high).** From `/`, clicking Archive leaves the URL at `/`; reloading returns to Today. Opening `/#guide` also displays Today; only three hashes are honored. Browser Back, bookmarking and sharing cannot reliably preserve the viewed section, much less a team's filtered archive. Smallest remedy: synchronize every tab with a valid fragment/history entry, handle Back/Forward, and later encode filter state. Verified live; code `app.mjs:86–113,319`.

3. **The Guide actively contradicts the current betting section (high).** “Which model am I seeing?” still says Picks of the Day uses DARKO for winners/spreads and Team for totals, whereas the live page is now a calibrated moneyline paper policy. This is a trust defect, not merely wordiness. Replace that sentence with the implemented policy description and name raw Moneyline value separately. Evidence: live Guide and `index.html:184`.

4. **Archive puts the usable game list several screens below the controls (medium).** At 375px, the Game details heading begins around **3,171 CSS pixels** down the document. The first mobile viewport reaches only the beginning of a lengthy chart-status paragraph. Three chart groups (including replay) each repeat freshness and interpretation text, so a visitor looking up one result must wade through an analytics report. Smallest remedy: a “Jump to games” link immediately below filters, latest-first default for game rows, and collapsible charts/replay. Preserve full analysis for readers who want it. Evidence: `/tmp/ux-interaction-mobile-archive.png` and `/tmp/ux-interaction-checks.json`.

5. **Interactive chart dots are mouse-only and too delicate on a phone (medium).** The November view contained 560 `.archive-hit` elements, zero with a tab stop, inside six `aria-hidden` SVGs. The prompt says “Select a dot,” but keyboard and screen-reader visitors cannot take that action; a separately accessible game list mitigates access to values but is not an equivalent direct interaction. At narrow widths, dots require horizontal scrolling and precision. Smallest remedy: add a clearly visible accessible “Browse chart games” control/list or an accessible selected-game stepper; do not dump 560 points into the tab order. Source confirms only a click handler, `archive.mjs:135–139,403–415`.

6. **Mobile navigation hides several destinations without a strong cue (medium).** Eight tabs occupy 512px inside a 346px strip. Initially the final destinations are offscreen; after selecting later tabs, the beginning is clipped. Horizontal scrolling works, and keyboard navigation works, but the overflow is not self-explanatory. Smallest remedy: explicit edge scroll affordances or a compact “More” menu, retaining the current selected-page label. Evidence: mobile screenshots. This is discoverability criticism, not a claim that navigation is broken.

7. **“Picks of the Day” currently presents a research console, not picks (medium).** Live state was 28/200 games, no selections, six zero-valued record metrics, “Paper policy,” “units,” “actual fills,” and later a second empty moneyline section. The information is honest but asks a casual visitor to interpret internal vocabulary before seeing anything useful. Smallest remedy: lead with “Betting picks are being tested—28 of 200 games collected,” explain what happens next in one sentence, and collapse the empty performance ledger until there are selections. “Simulated results” is clearer than “paper record” for beginners. Don't manufacture a pick just to fill space.

8. **Upset Watch's default empty state blames filters even when the day's games have started (medium).** Live Upcoming displayed “No games match. Clear the search, choose All games, or try another date range,” despite an empty search, while 50 saved comparisons /49 completed/15 underdog wins appeared above it. Smallest remedy: “No upcoming games left today” with an actual “View completed games” button. Keep the monthly summary clearly separate from filtered-list counts.

#### Smaller, worthwhile fixes

9. **Filters mean different things across sections.** Archive filters change charts/counts, while Vegas and Upset filters change only the game list and leave aggregate metrics unchanged. Both disclose this, so it is not concealed, but users should not need to reread a footnote to understand basic filtering. Either align behavior or label the stationary cards “November totals—unfiltered” beside the numbers.

10. **Two date-picker experiences:** Picks uses the browser's native date input while Archive has a styled calendar; only Archive has a visible separate clear-date action. A consistent calendar interaction would feel more finished, though this is low priority compared with data/navigation issues.

11. **Archive starts with the oldest rows.** In the November live view, the first 30 details were November1–4 replay-heavy games, even though the user is likely checking tonight. Add Latest/Oldest or simply make latest first while preserving chronological chart order.

12. **Compare allows an obviously invalid same-team submission.** Server validation correctly returns “Choose two different teams,” but only after a loading/error round trip. Exclude the selected opposing team or flag it inline before submitting. The error currently calls this “Comparison unavailable,” making a user-input problem sound like a system outage.

13. **View context is expensive to recover.** Changing tabs scrolls to page top every time. A visitor reading a lower archive game then checking the Guide cannot resume at that spot by returning. Preserve per-tab scroll position or provide a persistent game detail route.

14. **The long-form status/explanation copy is too visually similar.** Repeated 13px gray source/status paragraphs, permanent cautions, and operational refresh cadence compete with the actual matchup. Keep the timestamp and essential missing-data reason; place refresh cadence and methodology inside disclosures. This is especially noticeable on the mobile Archive screenshot.

#### What worked

- No page-level horizontal overflow at 375px in any of the eight sections; horizontal overflow is confined to navigation/chart/table regions.
- No browser JavaScript errors during the live all-menu pass.
- Tab Arrow/Home/End behavior works. Calendar focus moves to a date, ArrowLeft moves by a day, Enter selects and closes, and Escape restores focus to its trigger.
- Archive no-match message gives sensible recovery choices. A browser-only intercepted503 after real data loaded retained all30 game rows and clearly said it was showing the last loaded games.
- Light/dark switching works, dark palette is restrained and legible, controls are generally substantial. The 13px show-all checkbox is inside a larger44px clickable label, so I did **not** count it as a tiny-target defect.
- Comparison validates duplicate teams; no invalid output was returned.
- Forecast history, reconstruction labels and betting uncertainty are exposed rather than hidden.

#### Evidence and scope

Actual live isolated Chromium desktop1440×900 and phone-emulated375×812; all eight menus; dark screenshots throughout and a light-mode check; live calendar/team/search controls; tab keys; direct-link/reload; invalid comparison; client-only simulated archive read failure. Read-only source inspection supplemented these observations. Artifacts: `/tmp/ux-interaction-report.json`, `/tmp/ux-interaction-checks.json`, `/tmp/ux-interaction-*.png`.

Skipped physical phones, Safari/Firefox, an actual screen reader, full WCAG certification and pre-tipoff odds states because all live games had started. Ratings are interface judgments; no claim about predictive accuracy or future profitability follows from this audit.


## UX — sports editor and bettor

### Independent sports-editor / bettor UX review

Reviewed the live site on November 16, 2026, approximately 10:55–11:00 PM New York time. Read-only; no site or database changes.

#### Verdict: 68/100

This is a credible analytical project with an attractive editorial identity, but the website still exposes the project's internal research process more readily than it helps a fan answer the next practical question. Its biggest weaknesses are the post-tipoff experience, conflicting explanations, dense performance presentation, and a betting destination that currently presents an empty research dashboard as “Picks of the Day.”

Rubric (my own): visual identity/readability 17/20; navigation and task continuity 14/20; editorial clarity/consistency 12/20; evidence presentation 13/20; everyday sports-reader usefulness 12/20. This is an interface judgment, not a forecast-accuracy grade.

#### Priority findings

##### 1. High — Guide gives an objectively outdated account of Picks of the Day
Observed live and in index.html: “Which model am I seeing?” says Picks uses DARKO for winners and spreads and Team for totals. The actual tab has replaced those three categories with a calibrated moneyline paper policy. The nearby “How Profit picks learns” paragraph describes the new policy, so the same page contradicts itself.

Why it hurts: a visitor cannot tell which model generated a betting recommendation; someone relying on spread/total guidance is promised features that no longer exist there.
Smallest remedy: correct that model-routing sentence and give the new policy one consistent public name throughout. Add a targeted copy consistency check when feature destinations change.

##### 2. High — Today becomes unhelpful precisely when fans return to check results
Observed: seven finals and one started game are grouped under “Games without a pregame forecast,” each repeating “Pregame forecasts are available until tipoff.” Final scores are not shown; the only per-game action is Player reports. Archive has saved predictions for several of these same games, including Boston's incorrect pick.

Why it hurts: the heading suggests predictions were never available, and a fan must discover Archive, filter/search again, and scroll through graphs just to learn whether the earlier prediction won.
Smallest remedy: keep the immutable saved prediction on Today after tipoff, label it “Pregame pick,” show the result/status, and link directly to that game's archive detail. If no saved record exists, say that only for that game. Separate “Finished” and “In progress” instead of treating started games as forecast failures. This is not a request to generate live probabilities.

##### 3. High — “Profit picks” overpromises while the first screen is almost entirely a warmup report
Observed: zero selections, six zero/unavailable accounting metrics, 28/200 training games, eight passed games all saying “Warmup or market baseline: no trained paper selection.” At 390px wide, the first viewport is consumed before a useful selection or comparison is visible.

Why it hurts: “Picks of the Day” promises decisions; the page instead appears nonfunctional or unfinished. The sophisticated training gate is valid, but its accounting layout is premature.
Smallest remedy: a compact warmup state (“Learning from saved games: 28 of 200. No betting picks yet.”), a clear next stage (“Then a 28-day paper test”), and a link to current model/price comparisons. Hide the zero ledger behind “Tracking details” until there are selections. Consider “Betting watch” or “Paper betting” until there is a validated active policy; don't weaken the evidence gate to fill the screen.

##### 4. High — Archive charts are visually busy without efficiently answering whether the model is reliable
Observed: each model displays a connected probability line, a connected 0/1 outcome line, and another connected correct/incorrect series. Three large chart blocks, including replay, precede Game details. A home loss is plotted at 0%/“Loss,” which invites viewers to treat a binary result as a true probability. Connecting unrelated games creates dramatic sawtooth movement with little basketball meaning.

Why it hurts: visual complexity substitutes for an interpretable performance story. A predicted 70% win followed by a loss is not automatically a bad probability estimate.
Smallest remedy: lead with concise saved-pick coverage and matched-game results; make the existing per-game chart expandable. Use discrete dots/strips for outcomes instead of continuous binary curves, and offer a calibration view as a separate analytical improvement. Keep game selection accessible regardless of chart expansion.

##### 5. Medium-high — Latest results are buried behind oldest-first records
Observed: November Archive opens Game details at Nov 1 and shows “1–30 of 117”; searching Boston still starts Nov 1 and ends Nov 16. Vegas displays the unfinished Nov16 game, then starts completed records at Nov6.

Why it hurts: the returning visitor's most likely question—“How did yesterday/today go?”—takes unnecessary filtering or pagination. The freshest evidence feels buried.
Smallest remedy: newest completed games first by default, with an explicit oldest/newest switch. Charts can retain chronological ordering independently.

##### 6. Medium-high — Vegas gives retrospective results too much authority and uses space badly
Observed screenshot: an explanatory sentence occupies the first full column of a three-column grid, leaving pregame and after-game summaries in the other two. “Comparisons made after the game” shows DARKO 100.0% at equal prominence to the prospective 75.0% comparison.

Why it hurts: the layout wastes one-third of the summary region; readers can anchor on the impressive retrospective number despite the honest label.
Smallest remedy: put the scope sentence above the grid; make prospective matched-game results primary. Collapse retrospective evidence under a plainly labeled historical appendix and explain why it is excluded. Keep paired probabilities and forecast timing visible in details.

##### 7. Medium — Menu names and functions overlap without a clear visitor journey
Observed: Picks contains raw moneyline comparisons, Vegas contains DARKO-vs-book comparisons, Upset Watch contains another form of DARKO-vs-book comparison, and Archive contains results. “Vegas” opens a title called “DARKO vs. sportsbooks.” Compare uses only the secondary Team model despite DARKO being the default elsewhere.

Why it hurts: a newcomer has to learn the implementation taxonomy instead of choosing a straightforward task.
Smallest remedy: align navigation labels with page headings (e.g., “Sportsbooks”), add one short purpose sentence to each overlapping destination, and cross-link a game's forecast, price comparison and saved result. Clearly keep “Team-model sandbox” in Compare's immediate subtitle. A wholesale navigation rewrite is not required.

##### 8. Medium — Mobile hides the last destinations with little discovery help
Observed at390px: navigation viewport361px, scroll width512px; Vegas is clipped and Upset Watch/Guide are offscreen. There is no obvious menu button, chevron, or explicit overflow cue.

Why it hurts: less technical readers may never discover the methodology or later menus.
Smallest remedy: an edge fade/chevron that signals horizontal scrolling, or a compact “More” menu. Preserve keyboard navigation and active-tab visibility. This is a discoverability issue, not a claim that the menus are inaccessible by touch.

##### 9. Medium — Betting terminology is written for the developer, not the fan
Observed: “paper policy,” “actual fills,” “eligible settled games,” “market baseline,” “policy threshold,” “yield,” and “required payout” occur before any actual selections. The eight pass explanations repeat an internal warmup reason verbatim.

Why it hurts: casual fans and ordinary sports bettors understand odds and wins/losses; they should not need a model-governance vocabulary to understand why there is no pick.
Smallest remedy: “simulated bets,” “saved prices,” “completed games with usable data,” and “still collecting results” in the main view. Put policy versions/technical criteria in the existing disclosure. Define yield next to its label when it first appears.

##### 10. Medium — Upset Watch's empty state and aggregate scope feel disconnected
Observed default Upcoming at this late hour: 66 eligible games,50 saved,49 completed,15 underdog wins, followed by “No games match. Clear the search, choose All games, or try another date range.” Search was empty; there were simply no upcoming games. Search/show filters do not update aggregate totals, which is disclosed in a sentence.

Why it hurts: the page suggests the user caused a filter problem and presents historical totals beside an empty upcoming list. Readers may assume totals describe the current filter.
Smallest remedy: “No upcoming underdogs remain today. View completed games” with a working action. Label aggregate blocks “Season record” or “November record” directly, or make their scope follow visible filters where statistically appropriate.

##### 11. Medium — Upset detail repeats the numbers and then partially retracts its own usefulness
Observed expanded Clippers example: all three probabilities appear in the summary and again as large values, then in prose. Injury counts show0–0 followed by coverage unknown and no player-quality measure; a further paragraph says the context neither changes probabilities nor explains the disagreement. Another sentence says the odds fall outside the historical study's range.

Why it hurts: the user reads a lot to learn that much of the apparent explanation isn't an explanation. Injury zeros look like a healthy-roster claim until the caveat is read.
Smallest remedy: one probability comparison, one direct interpretation, then optional “Context only.” Replace unknown-coverage zeros with “Coverage unknown” in the main row, retain raw counts in details, and move research-cohort exclusions to methodology. Do not invent a causal explanation for DARKO's gap.

##### 12. Medium — Injury-source differences are too easy to miss
Observed: Players is a Sleeper feed updated1:09AM, while the inspection was about10:55PM; Today and Guide say DARKO removes ESPN Out players. Compare applies no injury adjustment. This is disclosed, but a Player reports link from a DARKO forecast naturally implies that those displayed reports are the ones used by that forecast.

Why it hurts: a fan checking a questionable star can mistake an old, different-source report for the model's current rotation input.
Smallest remedy: make “Reports used by this forecast” visible in the game's explanation, with source/time and excluded players; label the general Players feed “Sleeper reports” in its heading. Show age in plain language. I did not establish that the reports were wrong—this is source alignment and freshness communication.

#### Smaller nits

- “End period” on Today is provider terminology; show a recognizable period/halftime label when available.
- “Updated10:55PM” is ambiguous when schedule freshness and ratings freshness differ; label what was updated.
- Team identity is strong in forecast cards but disappears into text-heavy archive/market rows. Small consistent logos can improve scanning without adding decoration.
- The Guide inserts six sentences about learning a betting policy between the simple Win chance and Projected score introductions. Group basic reading instructions first, advanced betting methodology later.
- Archive “Home scoring margin” forces away-team followers to invert the sign; the expanded detail should lead with “Boston by5.6” before technical signed errors (it does provide this, but the wide table dominates).
- On desktop, the long rightward gap between a finished matchup and its Player reports link feels like a disconnected table action; the useful action should be the saved result.
- Several menus say “Find a game” but offer different date/filter mechanics. Standardize the small filter conventions before adding more controls.

#### What is working

- Distinctive editorial masthead and restrained cream/navy palette; much more coherent than a generic betting dashboard.
- Clear team names, generous touch targets, accessible native controls and expandable details.
- Honest separation of retrospective replay from saved forecasts and paired sportsbook comparison.
- No manufactured picks or zero-sample success rate during warmup.
- Search/filtering worked; hypothetical Boston/New York comparison returned a readable result; expanded records exposed both prediction and final score.

#### Evidence and limits

Inspected all eight live menus in an isolated Chrome/Playwright browser at1440×1000; checked mobile390×844 navigation/Picks. Expanded a completed Upset Watch game, a Boston Archive record, all passed picks, and submitted a read-only hypothetical Boston/New York comparison. Read current index.html to confirm the stale Guide sentence. Screenshots: /tmp/editor-audit-today.png, /tmp/editor-audit-archive.png, /tmp/editor-audit-vegas.png, /tmp/editor-audit-mobile.png. Text captures exist as /tmp/editor-audit-<tab>.txt.

Not checked: physical phones, screen readers, pregame live content during this late-night visit, or statistical validity of the forecast models. No feed outage is alleged; the major risk is misinterpretation of correctly available data and inconsistent product explanations.


## Features — basketball analytics

### Basketball analytics feature review — November 16, 2026

Independent AI review, focused on useful basketball questions rather than adding more tabs. Read-only. I inspected the live public Today, Archive, Upset Watch and model APIs and the implemented DARKO, Team, injury, archive and upset code. This is a feature/evidence review, not a browser usability test or new empirical research study.

#### What already exists

The product already has DARKO/Team switching; projected total and margin; Team-only hypothetical rest comparisons; player reports; per-game error charts; team/date archive filters; market comparisons; an underdog comparison with saved form/availability context and fixed probability groups; and a prospective moneyline learning policy. Four Factors, efficiency, pace and matchup interactions were previously researched and tested in basketball V2. Recommending simply “add injuries,” “add an archive,” or “use pace” would miss that history.

Live checks on November16 found117 November archive games and82 Upset Watch records. These include different evidence types and unavailable predictions; they are not117 or82 matched live-model observations. The first Today game had an ESPN final105–115, while its current forecast was intentionally unavailable after tipoff. This supports joining saved predictions to current results rather than issuing a fresh forecast for completed games.

#### Ranked additions

##### 1. One game dossier connecting prediction, players and result

**Question:** “What did you predict for this game, why, and how did it finish?”

Add a game details view reachable from Today, Archive, Vegas and Upset Watch, using the same game ID. Show saved DARKO and Team chances, score, actual result, odds timestamp and short explanation together. Keep the current/latest prediction distinct from the frozen graded prediction. This extends existing archive detail rather than inventing another independent model page.

**Available:** game IDs, teams, source times, saved forecasts, final scores, player report filtering and market records. **Missing:** a shared route/view and joins across current endpoints; some games legitimately lack a saved forecast. **Validation:** correct team orientation, immutable saved estimates, no replay mixed into live accuracy. **Effort:** medium; $0 with existing data. **Type:** descriptive. **Value:** highest—makes existing work usable before collecting new inputs.

##### 2. Rotation and absence sensitivity, expressed in basketball points

**Question:** “If this questionable player sits or plays fewer minutes, how much does the forecast move?”

Add a clearly hypothetical comparison of the saved projected rotation with one bounded alternative: player out/limited, minutes redistributed to eligible teammates, always totaling240 per team. Show which teammates absorb minutes, then changes in projected margin, total and win chance. Keep the default forecast unchanged. A compact rotation summary should first explain whose expected minutes matter; current DARKO explanation aggregates them into one driver.

**Available:** private DARKO player offense/defense and projected minutes, validated240-minute rotation logic, source timestamps, reports. **Missing:** reliable role-aware replacement allocations and an explicitly permitted public presentation of source-derived player information. Do not expose private raw rating snapshots through an endpoint merely for convenience. **Validation:** minute conservation, no duplicate players, plausible caps, excluded players remain excluded; compare scenario accuracy prospectively before promoting it. **Effort:** medium/high; $0 conditional on current source access/usage rules. **Type:** sensitivity analysis, not an empirically established injury effect. This avoids double-counting another injury penalty on DARKO’s already-adjusted minutes.

##### 3. A matched-game reliability dashboard

**Question:** “When DARKO says70%, how often does that team actually win—and is it better than Team?”

Extend archive analysis beyond favorite accuracy: fixed probability bins, mean predicted chance versus observed frequency, sample counts, Brier score and log loss. Compare DARKO and Team on exactly the same saved pregame games. Include total/margin bias and average absolute error on their common score cohort. Show separate all-available coverage for transparency. Upset Watch already has grouped analysis for underdogs; this would cover the whole forecast population.

**Available:** saved probabilities, scores, finals and evidence-kind tags. **Missing:** general aggregation UI and uncertainty calculations. **Validation:** orientation, exact50–50 policy, matched cohorts, no retrospective reconstruction represented as contemporaneous publication; predeclare groups and minimum counts. **Effort:** medium; $0. **Type:** descriptive model evaluation. Do not interpret a high win rate in a favorite-heavy sample as skill beyond the market.

##### 4. Pace and scoring environment card

**Question:** “Why is this game expected to finish high or low scoring?”

Display projected possessions alongside each team’s expected scoring efficiency, then explain total approximately as possessions times combined efficiency. For DARKO, separate the existing offensive and opposing defensive contributions instead of the present generic statement. A fan can distinguish “more trips” from “better scoring on each trip.” Keep values explicitly model estimates.

**Available:** DARKO calculation already uses possessions and aggregate offense/defense; Team model uses recent scoring environment. **Missing:** a safe public aggregate explanation payload and clear labels distinguishing the two models’ different constructions. **Validation:** displayed components reconstruct the exact unrounded score; never give Team a possession decomposition it does not have. **Effort:** small/medium; $0. **Type:** explanation, no model change.

##### 5. Forecast revision timeline with cause labels

**Question:** “Why did the forecast change from this morning?”

Show a short timeline of meaningful pregame revisions: first estimate, changed projected minutes/source update, latest estimate, graded snapshot. Where retained inputs permit it, calculate the exact change due to minutes versus ratings versus venue/pace. Where they do not, say only that inputs changed; do not assert causation from two coincident timestamps.

**Available:** current snapshots, source lineage and some forecast/input history. **Missing:** guaranteed complete revision history and stable attribution snapshots; audit retention first. **Validation:** no postgame revisions, fixed graded baseline, bounded storage, no rating/news double counting. **Effort:** medium; $0 with compact event storage. **Type:** explanation and audit. Do not promise a complete historical timeline where only first-write forecasts survive.

##### 6. A postgame “where the miss came from” panel

**Question:** “Was the score wrong because of pace, shooting, turnovers or an unexpected rotation?”

Begin cheaply with existing data: was the margin wrong, total wrong, or both; did the favored team lose; did overtime inflate the total? Later add final possessions, effective shooting, turnovers, offensive rebounds and free throws from verified box scores, comparing against saved pregame expectations. Label this a postgame account, not proof those factors could have been predicted.

**Available:** saved margins/totals, finals and overtime tags. **Missing:** consistent final box scores, pregame expectations for each basketball component and realized player minutes. **Validation:** box-score identities and possession definitions, overtime normalization, no “expected” factor reconstructed with final-game data. **Effort:** small first stage, high enriched stage; no new paid source required in principle, but free source completeness must be tested. **Type:** descriptive error analysis.

##### 7. Team trend profile with opponent context

**Question:** “Is this team improving, or did it just play weak opponents?”

Extend the existing team archive filter with a compact season profile: schedule strength, home/away and rest splits, recent versus season scoring margin, and predicted versus actual wins. Use opponent-adjusted descriptive summaries only when the adjustment is specified and supported. Show counts; avoid ranking a five-game streak as a new stable team strength.

**Available:** dated results, teams, Elo/history features, schedule/rest information and forecasts. **Missing:** presentation and carefully defined opponent adjustment; full current Four Factors coverage is not established by this review. **Validation:** strictly earlier opponent ratings for pregame analyses, fixed windows, matching model coverage. **Effort:** medium; $0. **Type:** descriptive first. Any new predictive feature needs a separately locked prospective comparison; the old basketball V2 gate must not be relaxed after the fact.

##### 8. Upset profiles that test pregame hypotheses

**Question:** “Which kinds of underdogs does the model misjudge?”

Extend the existing underdog probability groups with a small prespecified set of basketball contexts—rest disadvantage, road/home, expected pace, rotation uncertainty—reporting expected versus actual wins and matched model/market losses. Favor a few clear tables over an automatically mined list of “winning patterns.” Only include contexts saved before tipoff.

**Available:** saved underdog probabilities, market benchmark, some form/rest and medical-out context. **Missing:** consistent frozen rotation uncertainty and pace context in every historical row. **Validation:** fixed groups before new results, sparse-cell suppression, coverage counts, future confirmation for any resulting rule. **Effort:** medium; $0. **Type:** exploratory diagnosis; cannot claim it predicts an upset mechanism yet.

#### Order and restraint

Build1 and4 first: they explain existing information without new training or feeds. Build3 next so later modeling changes have an honest scoreboard. Then prototype2 as a separate scenario, add5 only after auditing retained snapshots, and pursue6–8 incrementally with explicit data contracts.

Do not build a new “upset score” from arbitrary weighted anecdotes, small-sample player-on/off impact, automatic hot-streak bonuses, fabricated confidence ranges, parlay recommendations, or in-game probabilities in this round. The user shelved the latter; the others would add apparent precision without supporting evidence. Do not let a new metric silently modify the frozen Team model or add Elo to DARKO without testing double-counting.

No predictive accuracy, profit improvement or free-feed coverage was established by this review. I did not inspect physical devices, acquire new datasets, or run fresh model comparisons.


## Features — betting evidence

### Independent feature review — betting evidence and model evaluation

Reviewed November 16, 2026, approximately 11:05 PM New York time. Read-only inspection of live `/api/betting`, `/api/vegas`, `/api/upsets`, `/api/archive`, the corresponding public renderers, `src/betting-model.mjs`, `src/betting.mjs`, `src/vegas.mjs`, and the implemented betting protocol/research. This is an AI product/evidence assessment, not a human betting professional's endorsement or an independent profitability study.

#### Main judgment

The predictor needs a clearer evidence layer before it needs more markets or more models. It already has meaningful ingredients: immutable pregame observations, market comparison, properly separated replay records, underdog evaluation, paired closing-price collection, a small regularized betting model, fixed paper trials and zero-stake passes. Adding another generic accuracy chart or an EV calculator would duplicate existing work. The useful next features should answer whether probabilities are trustworthy, which games the evidence actually covers, and how much observed prices matter.

At review time the live betting API reported 28 eligible settled training games, no selected bets, no active trained policy and no paper stakes. Eight November 16 records were present. An inspected record contained three named bookmakers with timestamps, DARKO probability, market probability and rating/rotation provenance. This is a real evidence collection stage, not a profitable strategy track record. The API returned 82 Vegas games, 82 Upset Watch games and 117 November Archive games; these are different scopes, not interchangeable denominators.

#### Ranked feature opportunities

##### 1. One matched-game evidence view for DARKO, Team and the market — highest priority

**Question:** “Which forecast is better when they are judged on the same games?”

**Gap:** Vegas already compares DARKO with the market on a matched sample and exposes Brier error. Upset Watch already adds log loss, expected wins and market-probability bands. Archive's two models can cover different games. There is no unified, plain-language comparison separating all-model common coverage, each model's own coverage, timing differences and reconstructed versus contemporaneously saved forecasts.

**Smallest feature:** A compact “Same games” comparison inside Archive or Vegas, with sample size, mean probability error, expected versus actual home wins, favorite accuracy and the exact inclusion rule. Make “All three available” and “Each model's coverage” distinct views. Keep same-game comparisons at known prediction horizons; do not imply equal information when issuance times differ. Show a simple explanation of why accuracy alone is insufficient.

**Data:** Existing Archive, Vegas and Upset snapshots provide much of the needed data. A synchronized Team probability in the betting snapshot may need prospective collection; historical issuance mismatches cannot be fixed by quietly recomputing predictions.

**Validation:** Test exact game-ID intersections, team orientation, timing and provenance exclusions. Any uncertainty calculation should respect chronological clustering; do not label tiny metric differences a winner. Zero additional feed cost; medium implementation effort.

##### 2. Coverage and exclusion funnel — highest priority, low cost

**Question:** “Are these results representative, and why is the model not making a pick?”

**Gap:** Some coverage exists in Upset Watch and Archive, and Picks shows a training count and individual pass reasons. There is no coherent explanation of how today's scheduled games become usable training games, candidate selections and settled results, nor whether missingness clusters in certain conditions.

**Smallest feature:** A single funnel: scheduled → captured on time → valid DARKO → sufficient books → settled → eligible for training. Show counts and grouped reasons, with the affected games available on click. Separately identify “policy still training” from “evaluated and no qualifying price.” Add a last-successful-capture timestamp and the next collection milestone, not an invented readiness date.

**Data:** Existing schedule, decision snapshots, eligibility flags and outcomes support most stages. Current free-text reasons are broad, so structured reason codes would improve attribution going forward. Preserve one primary reason plus independent failures when known; a game missing two feeds must not count twice in the denominator.

**Validation:** Reconcile every stage to unique game IDs and show unknown causes honestly. Missing games must not be backfilled with postgame estimates. Zero additional feed cost; small-to-medium effort. This is more valuable now than another headline win rate.

##### 3. Calibration view with sample support, not a magic confidence badge

**Question:** “When the model says 70%, do those teams win roughly 70% of the time?”

**Gap:** Upset Watch has descriptive bands based on *market underdog probability*. That is not a general reliability diagram grouped by each model's own issued probability. The current general win-rate figures cannot answer whether DARKO is overconfident or underconfident.

**Smallest feature:** A reliability chart/table for saved forecasts across fixed probability bands: mean issued chance, observed win frequency, count and date range. Put sample support beside every estimate. Add a cumulative expected-minus-actual wins plot to show directional bias. Show incumbent and challenger only on out-of-sample records generated before results.

**Data:** Archive saved probabilities/finals and the betting ledger already support collection. The current 28-game betting sample is far too thin for useful detailed bands; display “insufficient observations” instead of smooth-looking curves. Reconstructed DARKO and historical Team replays must remain separate evidence categories.

**Validation:** Freeze bins and the evaluation definition before seeing results; avoid letting arbitrary filters manufacture convincing calibration. A frequency interval is not an individual-game probability interval. Zero feed cost; medium effort.

##### 4. Link each frozen paper decision to its later closing price

**Question:** “Did the observed price improve or deteriorate after the policy made its decision?”

**Gap:** Closing lines already exist in Vegas. The missing feature is *decision-linked* closing-line analysis at the actual frozen selection price, rather than another generic closing-odds display.

**Smallest feature:** In each paper selection's details, show saved bookmaker/price/time, a separately named closing reference and a consistently defined price comparison. Aggregate only matched, valid full-game moneylines. Report both raw price movement and a clearly labeled margin-free closing comparison; never merge them into one unexplained CLV percentage.

**Data:** Betting quotes and existing ESPN/DraftKings closing observations can be joined by game and side. A DraftKings close is a cross-book reference when the saved selection was FanDuel or Caesars; the UI must say so. Exact quote time and account-level fill availability remain missing.

**Validation:** Verify same market, overtime convention, teams, side, postponement handling and price provenance. Positive CLV is diagnostic evidence, not proof of true probability or profit. Zero additional feed cost if existing closing coverage suffices; medium effort. Missing close stays missing.

##### 5. A visible policy trial history

**Question:** “What changed in the betting model, and why was the new version adopted?”

**Gap:** The backend stores models, trials, candidate predictions and evaluations; the public response surfaces the latest review and incumbent state. Visitors cannot inspect the full sequence of completed trials or easily separate candidate research from active-policy results.

**Smallest feature:** Expandable history with each version's training cutoff/count, fixed test dates, actual common sample, log loss, paper selections/profit, promotion or retention decision and reason. Preserve failed trials alongside successful ones. Explain the learned DARKO contribution in plain language without pretending its coefficient is a causal importance score.

**Data:** Existing `betting_models`, `betting_trials` and decision records. No new external feed. Small-to-medium effort.

**Validation:** Never present a candidate's training performance as test performance. Report all completed trials so repeated testing is visible; the current positive-profit/28-day gates are operational rules, not a statistical significance certificate. Expose this limitation instead of silently implying that “promoted” means proven profitable.

##### 6. Paper profit path, drawdown and price-shopping contribution

**Question:** “How uneven were the results, and did apparent success come from model selection or better quoted prices?”

**Gap:** Picks already has net units, yield and win/loss totals. It lacks a time path and the worst cumulative decline. Aggregate ROI can conceal a large losing run or one lucky longshot. It also does not isolate the contribution of choosing the best observed book.

**Smallest feature:** Once selections exist, show cumulative one-unit paper profit, maximum drawdown, settled count and date range, keeping voids/pending separate. A companion comparison can price the *same frozen selected sides* at a predeclared reference book when that book was available at capture, isolating price-shopping on a common sample.

**Data:** Existing frozen prices and settlements; reference-book comparison needs no new feed where quotes were saved. Zero feed cost; small-to-medium effort.

**Validation:** Preserve chronological order and all original selections. Do not rerun historical selection using today's model. Show price-shopping comparison coverage, because excluding games without the reference quote changes the sample. These remain hypothetical quoted returns, not executable or realized profits. Do not add Kelly bankroll growth before probability and execution evidence justify it.

##### 7. Price and probability sensitivity at the individual decision

**Question:** “How fragile is this apparent opportunity?”

**Gap:** Raw moneylines already show break-even probability and the policy already stores a minimum qualifying decimal price. The missing analysis is how quickly the conclusion changes when probability or the attainable price is worse.

**Smallest feature:** Beside the saved required price, show the break-even probability cushion in percentage points and a tiny explicit scenario table: current estimate and a few fixed downward probability changes, at the saved quote and one worse price. Use this as educational sensitivity, not a confidence interval or a new auto-selection gate. Convert required price to American odds for the site's existing audience.

**Data:** Existing probability and saved odds; no new feed. Small effort.

**Validation:** Label scenarios as assumptions, not measured uncertainty. Do not choose scenario sizes after observing which bets won. A longshot can have large nominal EV but a narrow probability cushion; this view explains that without declaring longshots automatically bad.

##### 8. Prespecified drift and score-error diagnostics before expanding to spread/total betting

**Question:** “Has the model stopped behaving as it did earlier, and are score errors good enough to price another market?”

**Gap:** Archive has per-game margin and total residuals, but no compact diagnostic showing persistent bias, coverage deterioration or changing error spread over time. There is not yet a validated spread/total betting distribution; adding an Over/Under recommendation from the mean alone would jump over this missing step.

**Smallest feature:** Fixed-window mean signed error and absolute error for margin/total, plus win-probability error and capture coverage. Mark model versions and use minimum observation counts. For future spread/total research, first freeze a separate chronological distribution-fitting experiment and retain push probabilities, then assess out-of-sample coverage and threshold probabilities before any selections go live.

**Data:** Archive residuals and model/source timestamps already support descriptive diagnostics. Betting-grade spread/total evaluation also needs timestamped lines and payouts, not merely point lines. Coverage may require new prospective capture using existing sources; do not assume all historical payouts exist.

**Validation:** A flagged window calls for investigation, not automatic weight tuning. Repeated monitoring creates false alarms; predeclare windows and intervention rules. Zero paid feed need for initial diagnostics; medium effort for displays, larger research effort for new betting markets.

#### Recommended order

1. Coverage funnel and truthful collection state.
2. Matched-game evidence and calibration, with insufficient-data states.
3. Trial history and decision-linked closing comparisons.
4. Profit/drawdown and sensitivity views once paper selections exist.
5. Drift diagnostics, then separately tested spread/total probabilities if enough prospective evidence accumulates.

Put these inside the existing Archive, Vegas and Picks sections. Another top-level tab for every diagnostic would make the app harder to understand. The first release can be tables plus one useful chart; no new frontend framework is necessary.

#### What I would not add now

- Player props, same-game parlays, live betting or automated wagering: new data and dependence problems overwhelm the current evidence base.
- “Confidence scores,” stars or guaranteed-profit language without an explicitly validated meaning.
- An ensemble selected by trying many cutoffs on these same 28 games.
- A profit leaderboard that mixes replays, reconstructed inputs, genuine pregame decisions and multiple policies.
- User-account stake sizing, actual-account integration or a new paid odds feed merely to decorate the current zero-stake collection phase.
- A higher simulation count as a substitute for a validated score distribution.

Skipped: physical-device/browser usability testing, private database contents, execution/fill verification, fresh external betting research, and independent reproduction of past model studies. This review assesses gaps against inspected implementation and public records; it does not establish profitable selections or future accuracy.


## Features — everyday product use

### Independent feature review — daily product utility

Reviewed November 16, 2026, around 11 PM New York time. Read-only live browser inspection of all eight menus at desktop width, supported by public frontend/source inspection. This is an independent AI product review, not a user study or a prediction-quality assessment. No files in the repository or production data were changed.

#### Verdict

The best next feature is a complete game journey, not another analysis tab. The product already offers considerable analytical breadth, but a fan must stitch together Today, Players, Archive, Vegas and Upset Watch to answer one question about one game. Several useful additions can reuse saved data and existing components at zero additional service cost.

Late-night observations ground this review: Today had seven finals and one in-progress matchup but no scores in its rows; Archive had 117 games and 116 finals; Picks was collecting 28/200 eligible games and had no active paper bets. These are point-in-time observations, not fixed product totals. Empty current moneyline tables were expected because no pregame games remained.

#### Ranked additions

##### 1. One game detail view that survives tipoff — highest priority, medium effort

**Question:** “What did you predict for this game, what changed, and what actually happened?”

Today cards should open a reusable game detail view keyed by game ID. Before tipoff it would show current forecasts, the two models side by side, team-specific reports and current prices. After tipoff it would show the saved pregame forecast and the latest available score/result, with an explicit distinction between current and saved information. Archive and Vegas should link to that same game view instead of creating separate dead ends.

**Reuse:** schedule/results, model-specific archive records, existing game IDs, report filters and sportsbook comparison components. Existing Player reports links already establish the cross-section pattern.

**New work/data:** a shared read-only game view and link/state handling; do not create another model or duplicate the ledger. A first version can be a deep link to expanded Archive details rather than a new endpoint. Saved records—not today's reconstructed forecast—must power completed games.

**Risk/validation:** a historical game must never display current injuries as if they were known before tipoff. Test ID matching, model labels, absent saved forecasts, postponed games and back/forward navigation. Live scores do not imply live win probabilities.

##### 2. A compact daily recap — high priority, small-to-medium effort

**Question:** “How did yesterday's predictions do, and which games were the biggest misses?”

Add a date-based recap above the existing Archive game list or in the finished Today view: saved picks right/graded, pending/missing counts, average margin/total errors, and three biggest misses with links to their original predictions. Offer a paired-model toggle so “DARKO vs Team” uses the same games. Keep replay evidence separate.

**Reuse:** Archive already exposes outcomes, estimates, errors and filters; this is a new summary, not new data collection or another season-wide chart.

**New work/data:** a fixed aggregate over the selected date and a compact ranked list. It answers a different question from the existing per-game chart and all-time accuracy table.

**Risk/validation:** daily samples can be tiny. Show denominators and missing records; never call one good day a trend. “Biggest miss” should mean a declared numerical error, not an invented basketball explanation. This is a useful daily return reason without notifications or accounts.

##### 3. Follow teams and remember the visitor's view — high priority, small effort

**Question:** “Can I get straight to the Celtics and keep the filters I chose?”

Let a visitor follow one or more teams locally. Offer a “My teams” filter on Today and Players, preserve the chosen model/appearance, and retain the Archive's explicit team/date selection when returning to it. Keep “All teams” one click away and show active filters clearly.

**Reuse:** team IDs, existing selects, local-storage handling used for appearance. No account, server profile or paid notification service is necessary.

**New work/data:** small browser-only preference record, not a new database feature. Make browser-only persistence explicit and allow reset.

**Risk/validation:** cross-page preferences must not silently alter statistical summary scope. A followed team is a browsing preference, not a reason to suppress league-wide model evaluation. Test blocked storage, new visitors and stale team IDs.

##### 4. “What changed since the last forecast?” — high value, medium effort after a data audit

**Question:** “Why was this team 62% earlier and 54% now?”

Show the previous observed forecast, latest forecast and change in percentage points, plus the source update times that changed. If saved evidence identifies a rotation/minutes change, show that factual change. If the cause cannot be reconstructed, say “Forecast updated after new inputs” rather than inventing an injury explanation.

**Reuse:** the repository already has forecast observations, saved forecast records and DARKO input provenance. Current Today shows freshness but not a visitor-facing history of changes.

**New work/data:** verify whether observations retain enough numerical snapshots and source identity before promising a timeline. If not, start a small append-only future-only change record; don't fabricate historical curves. First version needs only previous/current, not a complex intraday chart.

**Risk/validation:** observed changes are not causal attribution. Team fallback versus DARKO must never appear as a same-model movement. Limit storage by meaningful observed changes and preserve existing immutable graded forecasts.

##### 5. Tomorrow's schedule and a useful no-games state — medium-high priority, medium effort

**Question:** “Tonight is over; what can I check next?”

Add Yesterday/Today/Tomorrow navigation to the schedule. Yesterday leads to saved forecasts/results; Tomorrow shows the actual scheduled slate and start times. Publish future predictions only when the existing input-validity rules permit them; otherwise show “Forecast not ready” with the schedule still useful.

**Reuse:** dated schedules, Compare's permitted future dates and date utilities exist. Compare is hypothetical and is not a substitute for an actual future slate.

**New work/data:** a narrowly validated date parameter/read route or cached next-day schedule, using the existing free source. Avoid an arbitrary multi-year calendar or a new feed.

**Risk/validation:** tomorrow's roster/rotation may not yet be available. Do not reuse today's availability as a confirmed tomorrow lineup. Test New York midnight rollover, no-game dates, postponements and source delays.

##### 6. Matchup-specific lineup assumptions — medium-high priority, medium effort

**Question:** “Which absences and expected minutes does this particular DARKO forecast actually assume?”

Inside a game's existing “What DARKO uses” disclosure, show a concise list of confirmed report changes and any missing-minute assumptions, with the rotation's update time. Link to the relevant player reports but distinguish the source used by DARKO from the general Sleeper catalogue. Start with exceptions/out players rather than an enormous roster table.

**Reuse:** existing DARKO source provenance, minute-assumption fields, player identity and game/team mapping. Today already has model explanations, and Players already has reports; the missing product link is between one issued forecast and its exact assumptions.

**New work/data:** a sanitized public explanation payload if names/minutes are not currently exposed. Keep private raw rating snapshots private and check source redistribution constraints before exposing new player metrics. No need to publish full DARKO CSV values.

**Risk/validation:** an expected rotation is not a confirmed lineup. Omit causal “player X cost 7%” statements unless the actual model counterfactual is computed and labelled. Historical views require historical assumptions, not current news.

##### 7. A price-shopping view using the books already collected — medium priority, small effort

**Question:** “For the side I already want to inspect, which available book offers the best price?”

Keep the existing three-book table, but add a team/side selector and highlight the best currently valid payout for that same outcome. Optionally allow “books I can use” as a local display filter. Label this “Best observed price,” separately from the model's bet-selection decision.

**Reuse:** FanDuel, DraftKings and Caesars paired quotes and expiry handling already exist. This is not a missing multi-book feed or another EV formula; it is a more usable view of the existing comparisons.

**New work/data:** deterministic decimal-payout comparison, selected-book preference and visible retrieval time. No bookmaker account connection, affiliate routing or betting execution.

**Risk/validation:** the highest quoted payout can be stale or unavailable to a particular user. Maintain existing expiry checks and avoid calling the line executable. Changing a visitor's book filter must not rewrite the official fixed paper record.

##### 8. Share a specific game, date or filtered result — medium priority, small effort

**Question:** “Can I send my friend exactly the prediction or result I am looking at?”

Support stable, copied links for all tabs and game details, including a selected date/team where relevant. Use a small “Copy link” action; add a compact share summary only after URLs work. A saved-game link should open the saved forecast, not today's live replacement.

**Reuse:** tab IDs, game IDs and existing date/team filter values. The app currently only recognizes a subset of initial hashes, and tab clicks do not provide a complete route contract.

**New work/data:** URL state with validation and browser back/forward support. No image-generation service, account or social integration is needed.

**Risk/validation:** shared live forecasts change, so show “current forecast” versus “saved pregame forecast.” Invalid or unavailable IDs need a readable fallback. Do not leak private import details in URLs.

#### Suggested order

1. Complete the game journey and stable game links together.
2. Add daily recap using the same saved records.
3. Remember followed teams and explicitly selected filters.
4. Add Tomorrow and better postgame routing.
5. Add exact lineup assumptions and then change history after auditing available snapshots.
6. Add price shopping when current pregame tables are populated; keep it separate from the paper-policy verdict.

This order makes the current eight sections feel like one product before adding more analytical breadth.

#### Do not build next

- Another top-level tab for each idea; put features in existing game/Archive/Picks views.
- Accounts, push notifications, email digests or paid feeds just to create retention. Local preferences and a good daily recap are simpler.
- Parlay builders, automatic bet placement, a vague “confidence score,” or badges suggesting an edge is proven.
- A full player-stat fantasy product; it would dilute the game-prediction purpose and expand feed requirements.
- Head-to-head rivalry or streak narratives framed as new predictive signal without separate evidence.
- Retrospective forecast movement, missing lineups or earlier recommended bets reconstructed as if they were recorded live.

#### What already works and should be reused

The site has date/team filtering, historical game details, dual model forecasts, player reports, a hypothetical rest sandbox, named book comparisons, observed pregame timestamps and separate replay labels. None of those need to be rebuilt. The value of the suggestions is connecting them to the visitor's current game and daily routine.

#### Evidence and limits

Live route inspected: https://nbapredictions.happybuddha1008.workers.dev/ — all Today, Picks, Players, Compare, Archive, Vegas, Upset Watch and Guide menus. Source paths inspected: cloudflare/public/app.mjs, index.html, forecast.mjs, upset.mjs; cloudflare/src/lineup.mjs; existing SQL migration tables. The audit did not access private account data or alter production.

Skipped physical devices, mobile gestures, all historical periods and pre-tipoff populated price tables. Feature effort is a relative estimate, not a delivery commitment; private snapshot contents and source redistribution permissions would need checking before lineup/change-history work.
