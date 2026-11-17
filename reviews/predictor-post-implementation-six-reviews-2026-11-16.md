# Six independent reviews after the twelve-task implementation

Session: November 16, 2026; completed November 17 UTC. Three fresh UX reviewers and three fresh feature reviewers chose their own criteria. Reviews assess the artifact, not future forecast accuracy or profitability. Scores were not used to change model parameters or statistical gates.

## Scores and verification

| Reviewer | Score / 100 | Timing |
| --- | ---: | --- |
| UX: accessibility | 84 | Independent reviewed snapshot; not rescored to inflate the result |
| UX: fan and bettor | 78 | Independent reviewed snapshot; not rescored to inflate the result |
| UX: visual design | 84 | Independent reviewed snapshot; not rescored to inflate the result |
| Features: analytics | 87 | Independent reviewed snapshot; not rescored to inflate the result |
| Features: betting | 84 | Independent reviewed snapshot; not rescored to inflate the result |
| Features: product | 88 | After independently verifying the missing-schedule fix (initially 86) |

## Corrections made from these reviews

- Preserved keyboard focus for report/news toggles and Today → Players navigation.
- Shared/reloaded links now retain Compare, historical Picks, Vegas, Upset and Players selections, alongside Today/Archive. Favorites can travel with a Today link.
- Yesterday carries a selected team into Archive. Archive pagination focuses and scrolls to the first new game; changing the chart measure opens its chart.
- Added final scores to collapsed game rows, mobile table-scroll cues, wrapping copy feedback at 320px, compact team preferences and Guide topic links.
- Removed a swipe instruction when no moneyline tables exist; corrected chart location wording and Guide eligibility wording.
- Missing Today schedules return an unknown state, not a false zero-game assertion. This was independently rechecked by the product reviewer.
- Betting capture now checks actual database write time, the capture window and source validity. Delayed writes and future caller clocks cannot create an eligible backdated decision or reserve an early permanent pass. Existing records remain immutable.
- Clarified that policy-check success is not proof a new observation was collected. Recovered-only game summaries do not claim early/final-two-hour checkpoint history exists.
- Earlier implementation audits also removed summed cross-month coverage claims for rescheduled games and indexed observation lookups without changing their meaning.

The accessibility reviewer independently rechecked all three reported P2 issues and all eight sections at 320px in both themes. Root browser checks cover full shared filter round trips, focus, pagination, chart opening, copy feedback, original navigation, and betting/moneyline fixture states. Full source reports below retain their original observations and limits; a finding can be fixed after its initial score.

## Release verification

- Full Node suite: **224 passed, 0 failed**.
- Worker build and Wrangler dry-run: passed.
- Fourteen navigation/preferences/browser regressions: passed.
- Betting and moneyline browser fixtures: passed, including failure retention, expiry, date isolation, desktop/mobile and light/dark.
- Shared-view, focus, pagination, chart-open and 320px copy-feedback checks: passed locally and on the deployed website.
- Published source commit: `4655b5f`; Cloudflare version `e36876a9-06d8-477a-bbf1-56aba293dbbf`.
- Live public health, Today, Archive, Betting and saved-game APIs returned successfully. New coverage, evidence and checkpoint fields were present; inspected saved-game output contained no raw source payloads.
- The first post-release New York midnight schedule job loaded November 17’s five fixtures and prefetched November 18’s twelve fixtures; both dated endpoints returned HTTP 200 with successful source timestamps. Forecast readiness remains separate from schedule availability.
- No dependency, migration, paid service, frozen model artifact or historical forecast mutation was added by this release. Newly retained score explanations apply prospectively.
- Some displayed accuracy denominators can change because rebuilt DARKO estimates are now reported separately from original saved forecasts. Underlying predictions and finals are unchanged.

## Remaining suggestions, ordered by value

1. Version/horizon-specific weekly evaluation and source-age/capture-lead-time summaries. Keep these descriptive, and show counts before interpreting differences.
2. Collection-health history, to distinguish recurring missed windows, source gaps and successful recovery across days. Existing records retain only some latest failure reasons.
3. Direct saved-bet and raw-moneyline game links; improve portable views further for browser-local sportsbook preferences and multi-team Yesterday browsing.
4. A prespecified baseline and paired uncertainty analysis when there is enough prospective evidence. Do not add fitted thresholds to make current records look better.
5. Richer input-change explanations, requiring additional bounded prospective records rather than recreating historical rotations.
6. Incremental convenience: swap home/away, compact followed-team context, clearer live announcements for filtered report counts and further news de-duplication.
7. Later conditional research: rotation scenarios and new betting markets remain tasks 13–14 of the original plan, outside the requested twelve.

No physical-device, screen-reader, Safari/Firefox, production-load or long-run profitability certification is claimed. Some populated betting states were checked with explicitly synthetic browser fixtures because the live policy has not made selections.

## Full independent reports

---

## UX: accessibility

# Independent accessibility, keyboard and mobile UX review

**Score: 84/100.** The interface is usable and considerably more careful than a typical small prediction dashboard. It is not polished enough for a clean accessibility sign-off: two real focus failures remain, and the generic copy-link affordance overpromises for dated Picks. No critical blocker was found in the inspected paths.

Reviewed independently on 2026-11-16, checkout HEAD `1a20111`. I did not read another review or change implementation files. This score is my rubric, not a WCAG conformance score and not a prediction-quality grade.

## Rubric

| Area | Score | Reason |
| --- | ---: | --- |
| Keyboard operation and focus continuity | 18/25 | Strong native controls, tab keys and calendar; repeatable focus loss in Players and cross-section report navigation. |
| Semantics and accessible feedback | 18/20 | Labels, landmarks, status regions, table headers and equivalent game details are good; Players result changes have weak announcements. |
| Mobile layout and touch usability | 17/20 | All eight sections fit 390px without document overflow; dense controls, long pages and undisclosed horizontal table content cost usability. |
| Readability, themes and information clarity | 18/20 | Both themes are coherent; explicit simulation and evidence limitations are unusually clear; empty-view copy and article density need refinement. |
| Navigation, sharing and recovery | 13/15 | Mobile section selector, archive links, native details and local state work; historical Picks links lose the date. |
| **Total** | **84/100** | |

## Method and evidence boundary

- Headless installed Chrome through the repository's existing Playwright. Desktop viewport 1440×1000; mobile viewport 390×1000 for the section matrix, and 390×844 for keyboard checks. One supplementary Players reflow check at 320px also had no document overflow.
- Visited and captured **all eight sections in light and dark at both primary widths**, collecting DOM text, dimensions and runtime/API errors. Visually inspected representative screenshots across sections and themes; I did not visually scrutinize every pixel of all 32 captures.
- Served current local frontend and real local Worker at `http://127.0.0.1:3857`. Archive and game-evidence requests remained local. Other `/api/` GETs were fulfilled from the public production API to inspect populated current data with the new frontend. No production mutation occurred.
- Local archive recovery data ends around November 12; live current APIs supplied November 16. The resulting cross-date discrepancy is a review setup limitation, **not a production defect**. I did not grade missing local November 16 archive games or current empty-slate preview behavior as failures.
- No page exceptions or non-200 API responses occurred in the main section matrix. All 32 section states had document width equal to viewport width. This does not mean every nested table column is visible without horizontal scrolling.
- Checked actual Tab, Enter, Space, arrow keys, Home, End and Escape. Inspected focus after asynchronous rendering settled, rather than trusting immediate post-click snapshots.
- Raw observations: `/tmp/nba-ux-observations.json`, `/tmp/nba-ux-interactions.json`, `/tmp/nba-ux-focus.json`, `/tmp/nba-ux-share.json`. Screenshots: `/tmp/nba-ux-{1440|390}-{light|dark}-{section}.png`, plus `/tmp/nba-ux-mobile-detail.png`.

## Actionable findings

### P2 — Players destroys the focused “Show all” control

**Reproduction:** Players → Team: All teams → focus “Show all reports” → Space → wait for rendering → Space again.

The first Space checks the control and expands the list, but `document.activeElement` becomes `body`. The second Space scrolls the page about 804px instead of unchecking it. The checkbox remains checked. The visible focus cue is lost, which is particularly disorienting when expansion creates a very long report list.

`cloudflare/public/app.mjs:231–236` replaces all of `#availability` and `#news` inside `renderPlayers()`, including the checkbox that triggered the change. The headlines checkbox uses the same replacement pattern; its identical failure is source-supported, but the current news response did not expose that checkbox for a separate runtime reproduction.

**Small fix:** Keep the controlling checkbox outside the replaced content, or restore focus to the corresponding newly rendered checkbox. Give the changed report count a persistent polite status region. Do not make the entire long report list live.

### P2 — “Player reports” changes section without transferring focus

**Reproduction:** On Today, keyboard-focus a game's “Player reports” button and press Enter. After 300ms, Players is visible but focus is on `body`; the originating button belongs to the now-hidden Today panel. There is no focused destination control or heading.

The next Tab happened to land on “League news” in this Chrome run, so this is not an absolute keyboard trap. It is nevertheless a loss of context: the user requested reports for one matchup and receives neither focused matchup controls nor an explicit destination announcement.

The handler at `cloudflare/public/app.mjs:215` calls `activate('players')` without requesting focus; `activate()` focuses the tab only when its optional argument is true.

**Small fix:** On this specific action, focus Players' heading or its Team selector after setting “This matchup.” A heading may use `tabindex="-1"`. Avoid moving focus on automatic background refreshes.

### P2 — Historical Picks “Copy link” silently loses the selected date

**Reproduction:** Picks of the Day → Pick date November 10, 2026 → Copy link. The copied URL is `http://127.0.0.1:3857/#picks`. Opening/reloading that URL resets the date to November 16, 2026.

The global action is presented as copying the current view, but a recipient sees a different set of saved decisions. This is more consequential than a cosmetic preference because the date identifies the evidence being shared.

**Small fix:** Serialize and restore the Picks date in the route, using the existing route/date infrastructure. If full view sharing is intentionally unsupported elsewhere, label the action “Copy section link” in those sections. Archive sharing passed: searching Warriors copied `#archive?month=2026-11&q=Warriors`, and the list showed six matching finals.

### P3 — Archive tables hide material columns on phones without a local scrolling cue

At 390px, the daily recap's fixed-minimum-width table shows the model and winner picks, but score-error columns extend beyond the visible region. Expanded game comparison tables do the same. Their keyboard-focusable scroll regions and labelled tables are a good technical foundation, but the page gives no nearby “scroll sideways” cue. Thin or overlay scrollbars are easy to miss on a phone.

**Small fix:** Add a short, mobile-only horizontal-scroll hint beside the affected tables or a visual edge cue. Reuse the approach already present for moneyline comparisons. This is a discoverability problem, not page-wide overflow.

### P3 — Important mobile content starts after too much repeated navigation and configuration

At 390px the page shows the horizontal tab strip **and** a Section dropdown. The dropdown solves the hidden-tab problem, but both consume vertical space. Today then adds date navigation, follow/reset actions and model controls before its first game. Upset Watch places four tall filters, range statistics and explanatory controls ahead of the list; its no-upcoming message and “View completed games” action land more than a screen below the section heading.

**Small fix:** Prefer one primary mobile section navigation and compact secondary controls, or put optional filters behind a disclosure. Preserve direct access to the selected date/model. This is an ergonomic refinement, not justification to remove useful controls.

### P3 — Moneyline empty state retains an instruction for tables that do not exist

The populated current API correctly had zero upcoming games at review time. Picks displayed “No valid model-and-price pairs to compare yet,” “Swipe each table sideways to compare all three sportsbooks,” and then “No upcoming games with current data.” There were no tables to swipe. The distinction between absent data and no upcoming games is also harder to infer than necessary.

**Small fix:** Hide the swipe hint when no comparison table is rendered; choose one primary empty-state sentence explaining whether no games remain or inputs are unavailable. The factual zero-upcoming result itself is not a defect.

### P3 — Guide is readable but expensive to scan on mobile

The closed-methodology Guide still occupies roughly 3,193px at 390px width. Useful topics such as model identity, historical accuracy and current-season evidence are separated by long prose, with no local contents links. Heading navigation helps screen-reader users, but touch users must hunt through the whole page.

**Small fix:** Add a short set of in-page topic links near the top, using existing headings/IDs. Keep methodological detail in its existing disclosure; do not replace careful qualifications with unqualified claims.

## Coverage of every section

| Section | Observed strengths and actual checks | Criticism / limitation |
| --- | --- | --- |
| **Today** | Current production API rendered eight November 16 completed games. Final scores and saved-result links were legible. Team/model controls are labelled; disabled Follow state was correct for All teams. Mobile reflow passed. | Report-link focus failure; large control stack on mobile. No unstarted forecast cards existed at the live review time, so I did not verify their populated current rendering. |
| **Picks of the Day** | Simulation is explicit; “29 / 200” collection progress and the subsequent 28-day test are explained. Date input worked. Both themes rendered cleanly. Historical date selection loaded; sharing was directly tested. | Copy link drops selected historical date. Empty moneyline instructions refer to absent tables. No selected simulated bet or upcoming moneyline table was available in the inspected current response. |
| **Players** | Injury uncertainty, DTD/IR terms, source freshness and team filtering are clear. Team: All teams and report expansion were exercised. League news jump reached the correct content; next Tab reached the first story. | Confirmed Show-all focus loss, cross-section focus loss, and non-live report-count updates. Long all-reports list magnifies the effect. |
| **Compare** | Actual request returned Atlanta 32.2% / Boston 67.8%, projected 109–115. Labelled home/away/date controls and an `aria-live` result region; readable light/dark mobile layout. Rest assumptions are optional and explained. | Home/away selects are tight side-by-side on mobile for long names, though usable. I did not exercise every rest override or same-team validation path. |
| **Archive** | Local new API produced 86 November games / 82 finals, 30 per page, daily recap, searchable game details, evidence disclosures and model charts. Keyboard opened game detail. Calendar opened with focus on Nov 16, Left moved to Nov 15, Escape returned focus to Date. Filtered share URL retained Warriors query. | Horizontal table content needs a visible cue. Local historical data is intentionally behind live data, so awaiting finals in this preview are not scored as production failures. Charts have equivalent game details; I did not test every individual chart hit target. |
| **Vegas** | Current API rendered 82 priced games; pregame and retrospective results were distinctly separated. Completed filter worked. Winner counts and model disagreement are plain text, not color alone. | Long 30-row list requires substantial scrolling; compact summaries can become dense on mobile. Filter-state sharing was not independently exercised. |
| **Upset Watch** | Upcoming empty state offers “View completed games.” Switching Show to All produced 50 saved comparisons and actual game summaries. Range statistics explicitly say filters affect the list, not the record. Outcomes use words in addition to color. | Controls and range record push the useful empty-state action too far down mobile. Current Upcoming empty state was expected at review time. |
| **Guide** | Historical and current evidence are separated and qualified. Opened “How the model works”; learned weights loaded successfully. Tables use headings, row labels and focusable scroll regions. Both themes remained readable. | Long mobile reading path needs topic navigation. Formula comprehension was not tested with beginner participants or a screen reader. |

## Checks that passed and should be preserved

- First Tab reaches the skip link. Activating it bypassed masthead controls; next Tab reached Today navigation. The `main` target itself is not programmatically focusable, but Chrome's subsequent tab position worked.
- Tab navigation supports ArrowRight, Home and End, updates `aria-selected`, keeps one tab in the tab order, and brings the chosen tab into the mobile strip.
- Mobile dropdown exposes all eight sections even when horizontal tabs are clipped.
- Native labelled form controls, native details/summary, semantic table headings/captions, textual outcome labels and polite result regions are used extensively.
- Calendar date buttons have full date names; arrow navigation and Escape/focus return worked after the native popover toggle event settled.
- Light/dark styling remained coherent in the sampled screenshots. Focus outlines are explicitly defined. Reduced-motion CSS and JavaScript checks exist; runtime OS preference switching was not separately tested.
- Archive is genuinely populated and inspectable, not a decorative empty mockup. Model evidence, reconstructed forecasts and actual outcomes have distinct wording.

## Limits and remaining risk

No VoiceOver/NVDA session, real iPhone/Android touch test, Safari/Firefox pass, automated WCAG audit, exhaustive contrast measurement, 200–400% browser zoom audit, or network-failure/offline simulation was performed. The 320px spot check is not a substitute for a full zoom audit. Native Chrome focus checks establish real keyboard bugs but do not establish the exact announcements of a particular screen reader.

I did not edit code, add dependencies, commit, inspect other reviewers' work, or write to production. The review combines a local archive snapshot with live read-only current APIs; cross-date data mismatches must not be interpreted as defects in the deployed product.

**Priority:** Fix the two focus paths and dated Picks sharing first. The remaining findings are small refinements; none requires a new framework or dependency.

## Independent fix recheck — 2026-11-16

The original **84/100** above is preserved as the score of the reviewed pre-fix state. This is a targeted verification of changes subsequently served by the preview, not a rescore or a repeat of the entire audit. I did not inspect the coordinator's browser-test implementation or depend on its reported pass.

**All three original P2 reproductions now pass:**

1. **Players Show all reports:** after keyboard Space, focus remains on the newly rendered `#reports-all` checkbox. A second Space unchecks it, with focus still on the checkbox and `scrollY` unchanged at 0. The prior 804px accidental scroll did not recur.
2. **Today → Player reports:** after Enter and a 300ms settling interval, focus is on visible `select#availability-team` in Players; “This matchup” is available. Focus no longer falls back to the body.
3. **Historical Picks sharing:** selected November 10, copied `#picks?date=2026-11-10`, reloaded it, and observed `#picks-date` still `2026-11-10`. Archive query sharing remained functional, with Warriors returning six matching games.

**Narrow mobile recheck:** all eight sections at **320×844**, in both light and dark, had `document.documentElement.scrollWidth === 320`, including after pressing Copy link. Every visible “Link copied.” status stayed inside the viewport (right edge approximately 305.6px). A screenshot of the 320px dark Today view confirms the controls and feedback wrap without clipping. The mobile Team preferences disclosure is closed initially. Moneyline's swipe hint is hidden when there are no tables. Guide's Historical tests topic link remains in Guide and scrolls its destination heading into view (approximately 41px from the top after settling).

Calendar arrow navigation and Escape/focus return were also repeated and still passed. The report/news checkbox focus restoration uses the same code branch, but current news data still did not expose a Show all headlines control for an independent populated runtime test.

Evidence from the recheck is in `/tmp/nba-ux-focus.json`, `/tmp/nba-ux-share.json`, `/tmp/nba-ux-recheck-mobile.json`, and `/tmp/nba-ux-recheck-320-dark-today.png`. The two original focus/share JSON files were regenerated by the same independent scripts and now contain the post-fix results; the original reproduced values remain recorded in this report.

Remaining limits: this recheck did not independently round-trip the new Compare/Vegas/Upset/Players shared state, simulate clipboard failure, repeat full desktop inspection, or run a screen reader/physical phone. The report-count paragraph still has no live-region semantics, so the earlier suggestion for a concise update announcement remains a minor accessibility refinement. No implementation files were changed and no commits were made.

---

## UX: fan and bettor

# Independent fan / sports-bettor usability review

**Score: 78/100.** This is a usable, legible research-oriented basketball tool, but a casual fan still has to learn its section boundaries and do too much scrolling to answer simple questions. This score evaluates this interface, not prediction accuracy or expected betting profit.

Independent rubric: finding and completing everyday tasks 18/25; at-a-glance usefulness 20/25; language and honest interpretation 18/20; mobile/readability 15/20; consistent state and sharing 7/10.

## What I checked

Reviewed the new frontend at `http://127.0.0.1:3857`, using Chrome headless at 1440×1000 and 390×1000 in both Light and Dark. Captured all eight sections in all four configurations (32 states), inspected the visible content and representative screenshots, and measured page overflow. No page-level horizontal overflow and no browser JavaScript page errors occurred in that run.

Current-day APIs were proxied read-only to the existing production API; `/api/archive` and `/api/game` stayed on the new local Worker and its private November 12 recovery dataset. Thus current-day sections showed November 16, while local archive games stopped at November 12. I did not penalize this known mixed-date preview limitation or the missing current local slate. Production's old frontend was not reviewed. I read the actual new `public/archive.mjs`, navigation, Today, Picks, Vegas and Upset Watch rendering code. No other review was read.

Exercised: all section navigation, appearance selection, following Boston, Yesterday, full-season archive/team/calendar filters, a Boston–Philadelphia November 10 game expansion, archive pagination, archive chart selection, a Boston–Lakers hypothetical comparison, historical Picks date, Vegas search, Upset Watch completed/search filters, and the League news anchor. Only temporary review artifacts were written; no repository changes, commits, deployments or live writes.

## Highest-value fixes

1. **Archive pagination leaves the reader at the bottom of the new page.** On a fresh mobile Archive view, click Next games. It changes to `31–60 of 86`, but scrollY remains 3636 and the first new game is 2323 pixels above the viewport. A reader now has to scroll upward several screens to start reading the page they requested. Scroll/focus the Game details heading or first new summary after either page action. Evidence: `/tmp/nba-fan-targeted.json`; `public/archive.mjs:425–426` only rerenders the list. Priority: medium.

2. **“Copy link” does not preserve several views people will want to share.** Compare Boston at home against the Lakers and submit: the URL is only `#compare`. Change Picks date to November 12: only `#picks`. Search Boston in Vegas or choose Completed and search Boston in Upset Watch: only `#vegas` / `#upsets`. The common Copy link handler copies this URL, so a recipient cannot reproduce the chosen matchup/date/filter. Today and Archive preserve substantially more state, making the behavior inconsistent. Either serialize the relevant state or label unsupported buttons “Copy section link.” Evidence: `/tmp/nba-fan-actions.json`, `public/app.mjs:397`, `navigation.mjs`. Priority: medium.

3. **Yesterday unexpectedly changes sections and loses the selected team.** Select Boston Celtics in Today, then Yesterday. The app switches to Archive with `#archive?date=2026-11-15` and Team = All teams. Tomorrow stays in Today. This interrupts a simple “show me my team's adjacent games” task. Preserve the selected team, and make the cross-section destination explicit (“Yesterday’s results”) if retaining this routing. The absence of November 15 archive data in this test is the preview limitation, not the finding. Evidence: `/tmp/nba-fan-actions.json`, `public/app.mjs:292`. Priority: medium.

4. **The always-visible Archive Chart dropdown can appear to do nothing.** Leave “Charts: win chances, margins and totals” closed; change Chart to Home scoring margin. The detail remains closed and no visible chart changes. Put the dropdown inside the charts disclosure or open the charts when it changes. Browser confirmed `chartOpen: false`. Evidence: `public/index.html:113,127`, `public/archive.mjs:427`. Priority: medium.

5. **Mobile Archive hides important columns without explaining sideways scrolling.** At 390px the Daily recap's Average total miss is beyond the right edge; expanded game comparisons hide Actual and error columns. The screen fits correctly, but the missing information looks like clipping because there is no visible swipe hint. Add the small hint already used in Moneyline value, or present a compact stacked summary. Evidence: `/tmp/nba-fan-game.png` and `/tmp/nba-fan-390-light-archive.png`. Priority: medium.

6. **Archive’s collapsed games omit the actual score.** Boston–Philadelphia November 10 shows Final and “DARKO Correct · Team Correct,” but I have to open it to learn that Boston won 123–101. A basketball fan checks the winner and score before model correctness. Include the compact final score in the collapsed summary; Vegas already does this. Evidence: `public/archive.mjs:254`, `/tmp/nba-fan-actions.json`. Priority: medium.

7. **Mobile spends too much of the first screen on controls.** Today has a tab strip plus section dropdown, appearance, refresh, copy link, a team filter, date buttons, a disabled Follow selected team button, Reset teams & model, freshness and model controls before game content. Both navigation systems are usable, but the duplication and prominent reset/follow actions make the first task harder to scan. Keep one primary mobile section selector and reduce preference actions to a secondary control. Archive/Today/Vegas pages measured 4636/2447/6336 pixels in the initial mobile view. Length is not itself a bug; the avoidable work before results is the concern. Priority: low–medium.

8. **Filtering means different things in different result sections.** Archive's recap follows the selected team/search; Vegas and Upset Watch keep whole-range totals while filtering only the game list. For example Boston search still shows 50 saved comparisons and 16 underdog wins. The explanatory copy is truthful, so this is not an incorrect statistic, but a casual reader can naturally attach the big totals to their current selection. A conspicuous “All teams, November” label on the totals would be a small fix; consistent filtered summaries would be a larger option. Evidence: `/tmp/nba-fan-actions.json`, `vegas.mjs:32`, `upset.mjs:121`. Priority: low–medium.

## All eight sections

| Section | What works | Remaining fan-facing friction |
|---|---|---|
| Today | Team selector, clear dates, final scores, and direct saved-result links are useful. | Yesterday resets the task context; preference controls dominate mobile. All eight current games were final, so fresh pregame cards were not live-tested. |
| Picks of the Day | “Simulated,” no selections, collection progress, and raw comparison versus policy recommendations are honest. | The title promises picks while the policy is still collecting evidence. The long raw comparison block still shows sportsbook controls and a swipe hint when there are no tables; conditionally compact that empty state. |
| Players | Injury labels are readable, absence of a report is explained, matchup/team filtering helps, and League news has a jump link. | “Playing today” displayed 8 of 53 reports, with no player search; finding one player requires a team choice or expanding a large list. Two identical Portland–Minnesota highlight headlines appeared in the first four news items. Deduplicate headlines/URLs if they are the same story. |
| Compare | Simple form; hypothetical date and no-injury-adjustment limitation are prominent; submitted matchup produced readable probabilities and score. | Cannot share the selected comparison. No swap-home/away control, so reversing a matchup takes two selections; useful but lower priority than the bugs above. |
| Archive | Calendar + team + text filters work together; original/rebuilt/replay categories are separated; detailed evidence is available without flooding the first screen. | Pagination, hidden chart response, silent sideways tables, and missing collapsed scores are concrete friction. “Follow each team’s 82-game schedule” also suggests more future schedule coverage than a date picker that stops today delivers. |
| Vegas | Plain explanation of the odds comparison; full scores in collapsed rows; retrospective evidence separated. | “Vegas” is less descriptive than its page title “DARKO vs. sportsbooks.” Lots of similar percentage lines; team/search totals do not follow filtering and filtered views cannot be shared. |
| Upset Watch | Percentages refer to the same underdog; no upcoming games offers a direct View completed games action; outcomes are clearly labeled. | Initial mobile empty-state action is below the first screen because controls and whole-month stats come first. Sort and Show choices are verbose, especially the technical overtime-unknown category. |
| Guide | Strong plain-language probability explanation, no guaranteed-profit implication, separate historical/current evidence, technical detail behind a disclosure. | Main text is still long and the paragraph explaining which model each section uses reveals a complicated mental model. A short task-to-section list would be easier to scan. |

## Strengths and limits

The restrained typography and spacing are coherent in both themes. Mobile native controls remain practical; nothing required horizontal page scrolling. Source names, model identities, simulation status, and evidence limits are unusually explicit. Calendar filtering and an expanded local archive game worked; a new user can get useful answers without understanding the formulas.

I did not assess predictive quality, mathematical correctness, sportsbook profitability, production deployment readiness, real-device Safari/touch behavior, screen-reader behavior, clipboard permission behavior, or every failure/offline state. All production requests were GETs. The live snapshot had no unstarted games, so live populated moneyline tables, real-time forecast expiry, and active-policy picks remain unverified. Archive data came from the private recovery snapshot; do not interpret its missing recent games as a production outage. Screenshots and browser logs are `/tmp/nba-fan-*.png`, `/tmp/nba-fan-views.json`, `/tmp/nba-fan-actions.json`, and `/tmp/nba-fan-targeted.json`.

---

## UX: visual design

# Independent final UX/UI and sports visual-design review

**Score: 84/100.** A credible, restrained sports-analysis product with strong evidence labeling and consistent light/dark styling. The remaining weaknesses are interaction completeness and small-screen information priority, rather than a need for a redesign. This is a judgment of the inspected interface, not a forecast-accuracy score.

Reviewed independently; no other review reports read. No repository edits, commits, production writes, purchases, or dependencies added. All review artifacts are in `/tmp/nba-ux-captures/`.

## Scope and evidence

- Real local updated frontend and Worker: `http://127.0.0.1:3857/`.
- Local archive, game-evidence, Vegas, Upset Watch APIs used the supplied private November 12 recovery database.
- To inspect populated current sections, Playwright routed read-only requests for today/context/model/moneylines/betting/compare/schedule to the production API. The production frontend was not substituted.
- Captured all eight sections at 1440×1000 and 390×844, each in light and dark: 32 full-page captures. Inspected rendered layouts, text, controls and representative expanded content. Additional 320×700 checks, successful custom matchup, archive calendar, filtered archive, expanded game, charts/evaluation/coverage, guide model details, copied links, and pagination.
- No uncaught page JavaScript errors in the 32-view capture; no document horizontal overflow at 1440 or 390 in the initial states. Additional stateful 320 test exposed a real overflow described below.
- `results.json` records section text, visible control geometry and overflow for every capture; `interactions.json` records follow-up results. Filenames identify viewport/theme/section.
- Current production response had eight final games and zero upcoming moneyline comparisons. Thus empty upcoming-moneyline results were a real time-of-day state, not proof of a broken source.
- **The source changed during review.** An archive pagination repair and automatic chart opening appeared after the initial interaction test. Those changes are distinguished below; the score does not penalize the repaired pagination behavior.

## Independent rubric

| Area | Score | Reason |
|---|---:|---|
| Visual hierarchy, typography, sports identity | 18/20 | Coherent editorial identity, clear figures, restrained accent; mobile top-of-page controls crowd out the slate. |
| Responsive layout and interaction affordance | 16/20 | Strong 390px layouts and calendar; copy feedback breaks 320px layout; some horizontal tables lack an obvious cue. |
| Navigation, state, sharing | 15/20 | Eight sections reachable, mobile selector useful, archive query restores; sharing is inconsistent outside Today/Archive. |
| Evidence comprehension and disclosure | 19/20 | Saved/rebuilt/replay distinctions, paper results, denominators, and missing data are handled carefully. |
| Workflow polish and consistency | 16/20 | Working comparison/calendar and useful expansion; several avoidable text and empty-state inconsistencies remain. |
| **Total** | **84/100** | |

## Confirmed remaining defects and concrete improvements

### P2 — Copy feedback pushes the global toolbar outside a 320px viewport

Reproduce: open the site at 320×700 and select **Copy link**. Document width changes to 348px. `#link-status` starts at x=303.64 and ends at x=348.48. The message is clipped, the page gains horizontal scrolling, and the problem follows the user across sections because the global status persists. At 390px the button instead wraps into two lines and grows taller after copying, producing a visible layout shift.

Evidence: `mobile-320-copy-overflow.png`, `mobile-compare-result.png`; `.section-tools` in `cloudflare/public/styles.css:595` is a nonwrapping flex row. Make the status occupy a separate row on narrow screens or reserve a stable bounded status area. Keep the copy button label on one line. Verify both successful-copy and clipboard-failure messages.

### P2 — Copy link loses the custom comparison and other section-specific choices

Reproduce: Compare → home Los Angeles Lakers, away Golden State Warriors → Compare matchup → Copy link. The result was Lakers 63.6%, but clipboard contained only `/#compare`. Opening/reloading restores Atlanta/Boston and the empty “Select a matchup” state. A recipient cannot see the matchup the sender intended. Similarly, Vegas → search Boston → Show Completed → Copy link produces only `/#vegas` and omits those filters.

Evidence: `interactions.json` includes exact copied URLs and reloaded values. The global handler only serializes Today and Archive state (`cloudflare/public/app.mjs`, copy-view-link handler). Smallest honest fix: label the action “Copy section link” on unsupported sections. Better completion: encode supported comparison parameters and filtered views, using the existing route mechanism. Do not imply historical frozen forecasts for a hypothetical comparison that is recalculated from current data.

### P2 — Mobile archive summary conceals a principal metric without an obvious scroll cue

At 390px, the daily recap table is wider than the screen; “Average total miss” is off to the right. Expanded game tables also conceal Actual and model-result/error columns. Scrolling works and document width remains contained, so this is an affordance issue rather than layout corruption. The narrow viewport screenshot makes the table look simply cut off; on touch devices there is often no persistent scrollbar.

Evidence: `mobile-archive-expanded.png`, `mobile-light-archive.png`. Add a short overflow-only swipe hint or visible edge fade for these actual overflowing regions. Keep table semantics and existing keyboard-scroll regions. The recap itself could also use two compact model blocks on mobile, but a hint is the smaller complete change.

### P3 — Mobile Today puts secondary controls ahead of the main content

At 390px, the first game starts around the lower part of the first screen after branding, appearance, tabs, duplicate section selector, copy action, heading/date, team filter, three date actions, follow action, reset action, freshness, model selector and explanatory text. Follow and Reset each take another row. The slate is the core sports task; the current stack makes the page feel administrative on a phone.

Evidence: `mobile-light-today.png`, `mobile-dark-today.png`. Keep date/team/model controls immediate; put Reset and optional follow preferences in a compact preferences disclosure or a secondary menu. Keep their state/status discoverable. This is information-priority polish, not a request for a new design system.

### P3 — Empty moneyline state still instructs the user to swipe nonexistent tables

With zero upcoming games, mobile Picks shows “Swipe each table sideways to compare all three sportsbooks” immediately after “No valid model-and-price pairs to compare yet,” followed by another no-upcoming-games explanation. There are no tables to swipe. The three sportsbook checkboxes remain prominent despite having nothing to filter.

Evidence: `mobile-dark-picks.png`. Show the swipe instruction only when a comparison table exists and overflows; consolidate the two empty explanations. Keeping sportsbook preferences available is reasonable, but they should be secondary in an empty state.

### P3 — Chart instruction points in the wrong direction

Expanded archive charts say “use the keyboard-accessible game details above.” The game details are below the chart disclosure. This affects every chart panel and misdirects readers, especially with several long charts expanded on mobile.

Evidence: `mobile-archive-charts.png`; `cloudflare/public/archive.mjs:342`. Change “above” to “below” or use a direct anchor link so future layout changes cannot invalidate the instruction.

### P3 — Duplicate news headlines reduce useful scan density

The populated Players feed showed “Portland Trail Blazers vs. Minnesota Timberwolves: Game Highlights” twice consecutively with the same displayed date. This is source-content duplication, not an invented application-data failure. Nevertheless, the rendered product repeats an indistinguishable item in a four-story list.

Evidence: `desktop-light-players.png`, `mobile-dark-players.png`. Dedupe identical canonical links; if the links genuinely identify different clips, expose a distinguishing subtitle rather than silently dropping distinct content. No claim is made that the underlying URLs are identical.

## Section-by-section observations

| Section | What works | Remaining polish |
|---|---|---|
| Today | Date/time context, model identity, result links and player-report links are clear. Final-game rows are readable and do not pretend to be live forecasts. | Mobile control stack too tall; final scores could be visually stronger relative to supporting links. Current-day upcoming forecast cards were not available in the live response. |
| Picks of the Day | Simulated status is explicit. Collection progress (29/200 in the observed response), pass disclosure, and all-dates results scope communicate the current policy state honestly. | Empty-state duplication and irrelevant swipe hint; no shareable pick-date state. |
| Players | Good desktop two-column editorial layout; simple team filter; status tags and timestamps; useful League news jump on mobile. | Duplicate-looking news item; “Show all 53 reports” can create a very long phone page. Native checkbox itself is small, though its label is clickable—no unsupported claim of an accessibility failure. |
| Compare | Clear Home/Away labels, strong primary action, optional rest assumptions, readable result, actual working calculation. Home advantage is visually clear. | Copy loses parameters. Two side-by-side mobile team selects truncate “Los Angeles Lakers” and “Golden State Warriors”; full names remain available in the native menu and result. A stacked layout would improve selection confidence at small widths. |
| Archive | Calendar is well sized and remains in the 390px viewport; focus moves to a date; date selection returns six Nov10 finals; search survives a copied URL and reload. Results, inputs and history are separated well. | Hidden right-side table metrics, wrong-direction chart hint. Deep nested evidence remains dense but appropriately optional. |
| Vegas | Scope note correctly explains that search/Show affect the list while the range record stays unchanged; retrospective comparisons are separated. Missing DARKO is explicit. | Sharing drops filters; a substantial block of framing precedes the games on mobile. Summary-card empty space on desktop is a minor aesthetic issue, not a broken grid. |
| Upset Watch | All three chances refer to the named underdog; outcome classes and saved-comparison scope are explained. Sorting/filtering is useful. | Long mobile list; disclosure chevron sits on a separate line from the team heading in some rows, weakening visual grouping. Consider inline alignment as a small CSS refinement. |
| Guide | Strong plain-language probability explanation, clear model mapping, denominators, study limitations, and readable model weights. | Mobile reading is lengthy; a compact contents list linking the existing headings would improve scanning. This is optional, not necessary to pass. |

## Initial finding repaired during review

Archive Next games initially replaced rows while keeping the user at the bottom: `scrollY=3886`, first new row top `-2572.94`, page `31–60 of 86`. The current source now has `showPage()` focusing the first summary and scrolling the game section into view. A fresh browser verification passed after that change: page 31–60, first row top 0.06px, focus on SUMMARY. This is resolved on the latest inspected source and is not counted as an outstanding issue.

## Known preview limitations excluded from defect scoring

- Local Nov12 games awaiting finals and missing post-Nov12 archive data are properties of the supplied recovery snapshot, not evidence that the production collector failed.
- No DARKO row or saved checkpoint was invented to fill a gap. Missing historical inputs were treated as missing.
- Current production had finished games and no upcoming price tables, so no claim is made to have visually tested a populated live moneyline table in this review.
- Current-season percentages observed against the local snapshot are review data, not an assessment of future forecast accuracy or proof of model quality.

## Suggested order

1. Fix copy-feedback wrapping and make shared-link behavior honest/complete.
2. Add overflow cues to archive tables and correct chart/empty-state instructions.
3. Reduce the mobile Today control stack, then refine duplicated news and select truncation if useful.

No redesign, dependency, new chart framework, extra model feature, or broad test sweep is warranted for these issues.

Not checked: physical iOS/Android devices, Safari/Firefox, screen-reader speech output, a live unstarted forecast slate, populated live moneyline tables, every possible filter combination, or the production deployment of the new frontend. Risk: this is a hybrid read-only preview review with a moving local source baseline, so final deployment still needs a short targeted check of the repaired interactions.

---

## Features: analytics

# Independent feature and analytics review

Reviewed November 16, 2026. Artifact capability/evidence score: **87/100**. This score evaluates reporting integrity and usefulness, not forecast accuracy or a model's future performance. No earlier review was consulted. No project files, database records, model choices, or deployment state were changed.

## Scope and independent rubric

| Criterion | Earned / available | Assessment |
|---|---:|---|
| Cohort validity and provenance | 24 / 25 | Strong target-specific eligibility, original/recovered versus replay separation, identity and pregame checks; version aggregation remains implicit. |
| Probability evaluation | 22 / 25 | Correct proper scores, fixed calibration bins, sample sizes and common-game comparison; no fixed baseline reference or paired uncertainty yet. |
| Basketball score diagnostics | 17 / 20 | Margin/total absolute error and signed bias, OT annotation, largest misses and additive components; limited residual and pace-versus-efficiency diagnosis. |
| Timing, market and missingness transparency | 16 / 20 | Honest known-game denominator, timestamps and same-capture market cohort; source-age and paired-market version limitations persist. |
| Reproducibility and usable evidence | 8 / 10 | Definitions, meaningful tests, per-game evidence and stable IDs; no compact downloadable evaluation cohort/policy artifact. |
| **Total** | **87 / 100** | Useful descriptive reporting with careful evidence boundaries. |

## Evidence actually inspected

Read `cloudflare/public/evaluation.mjs`, `cloudflare/src/evidence.mjs`, `cloudflare/src/archive.mjs`, `cloudflare/public/archive.mjs`, `cloudflare/public/game-evidence.mjs`, relevant Worker routes, `docs/product/EVALUATION.md`, product requirements, and targeted tests. Read the local server's `/api/archive?month=2026-11`, `/api/archive?month=2026-10`, and `/api/game?date=2026-11-10&game=401909965` APIs. These are the private local snapshot, not an assertion about public/live coverage.

The November response reports today as November 16 but contains games only through November 12: 86 known games, 82 finals, 27 eligible completed DARKO win/score forecasts and 49 Team forecasts. The common-game cohort is 27 for each target; 26 of those comparisons share issuance times and the maximum gap is 63.1531 minutes. The market cohort has 26 completed games, all retained DraftKings pairs. October contains 88 games, with 88 Team historical replays and no original saved forecasts. None of these sample counts establishes full NBA coverage.

For a reproducibility spot-check, the common November cohort yields DARKO/Team Brier error 0.1782408 / 0.1752662 and log loss 0.5372226 / 0.5269575. These are descriptive values from this local snapshot, not evidence of superiority. DARKO calibration band counts are 1, 10, 7, 6, 3; the extreme bins plainly do not support precise reliability claims.

Ran `node --test tests/evaluation.test.mjs tests/evidence.test.mjs tests/archive-season.test.mjs` from `cloudflare`: **27 passed, zero failed**. This was the targeted analytics check, not the complete repository test suite.

## What is already convincing

- Proper scoring rules use unrounded probabilities; endpoint clipping affects log loss only. A 50–50 forecast stays in proper scores but creates no directional pick. Margin and total bias have an explicit actual-minus-predicted sign.
- Win and score evaluations have independent eligibility and common-game cohorts. Duplicate IDs, invalid finals, mismatched teams/tipoff, late issuance and inconsistent saved score components are rejected by the evaluator.
- Reconstructed DARKO inputs and Team prior-date replays do not inflate saved-forecast evaluation. Corrected finals can update descriptive grades without changing the saved forecast.
- Market evaluation uses the DARKO probability retained with the quote, with no substitution of the later Archive forecast or closing price. Odds normalization and chronology are independently checked; a stable latest-valid-pair rule counts each game once.
- Collection counts explicitly describe known retained games and overlap; they are not presented as an end-to-end conversion funnel. Missing availability remains unknown. Per-game components must sum to the actual stored forecast before they are exposed.
- The inspected game's history shows both early and within-two-hours checkpoints, separate model families, and selected records. Historical DARKO scores without retained components honestly say the breakdown is unavailable.

## Prioritized recommendations

### P2 — Make model-version aggregation explicit before the next model change

`evaluation.mjs:summarize`, `calibration`, and `matchedComparison` pool eligible records by model family. Eligibility requires a nonempty model ID but does not partition by it. The current inspected sample has one underlying win-model ID per family, so I found no current mixed-version result. However, Archive selection can take the latest retained deployment per game, and a future promotion would silently make the family row a mixture unless the reporting contract changes.

Smallest improvement: label these rows as the saved operational record, expose included model IDs/first-last dates and horizon counts, and partition when the underlying model changes. Do not reselect historical checkpoints based on outcomes. Data prerequisite: the model ID, deployment ID, horizon and issuance already retained. For same-capture market pairs, a model-version field is absent; add it prospectively and preserve the existing historical limitation instead of inventing it.

### P2 — Show forecast lead time and source age alongside issuance gaps

Same issuance timestamps can conceal substantially different information ages. In actual game 401909965, the selected DARKO and Team records were both issued November 11 at 02:00:15Z. DARKO ratings were dated November 8 and retrieved November 9; Team history was retrieved November 11 at 01:47Z. The app exposes these facts in game details, but the aggregate timing row only summarizes absolute issuance gaps.

Smallest improvement: add early/final120 counts, median lead time to tipoff, and known/unknown input-age counts with a concise age summary. This measures operational freshness without claiming that newer data necessarily improves predictions. Data prerequisite: existing source timestamps; retrieval time must remain distinct from the provider's as-of/publication time.

### P2 — Add a fixed baseline reference before interpreting model differences

The proper-score comparison is useful but lacks an absolute reference for how much predictive information it contains. A fixed 50% baseline on exactly the same eligible games requires no fitting and would help interpret Brier and log loss. A training-only historical home-rate baseline is another defensible option if its exact training window/value are frozen and recorded. Do not estimate a favorable constant from the displayed evaluation outcomes.

Prerequisite: none for 50%; frozen development data and baseline identity for a historical home-rate baseline. Keep these references out of the winner-pick leaderboard when they are exactly 50–50.

### P2 — Prespecify paired uncertainty when a larger prospective sample exists

The code correctly avoids superiority claims and says there are no error bars. For users deciding whether differences matter, the next analytical step is a paired per-game loss difference on the exact common cohort, aggregated/resampled by game date, with sample/date counts. This is more useful than displaying ever more decimals or separate model confidence intervals.

Prerequisite: enough prospectively retained dates under stable model/reporting rules; fix the method and reporting cadence before inspecting the expanded results. With only 27 common games here, preserving the current descriptive warning is appropriate. No refitting, calibration correction, threshold change or model promotion follows from this review.

### P3 — Add descriptive score-error distributions and an OT sensitivity view

MAE and bias can conceal whether errors are widespread or dominated by a few games. A compact median absolute miss plus 80th/90th percentile, and all-finals versus known-regulation/known-OT/unknown-OT counts, would describe that shape without pretending to be a predictive interval. Keep the official all-finals result as primary; never remove OT games just to improve metrics.

Prerequisite: current final scores and explicit overtime metadata suffice for descriptive subsets. Actual regulation-only scoring requires period-level scores; do not infer it by subtracting an arbitrary OT allowance. Future prediction intervals require separately validated pregame residual/distribution evidence, not in-sample percentiles relabeled as coverage guarantees.

### P3 — Preserve pace-versus-efficiency evidence prospectively

Projected possessions and additive score components make future DARKO forecasts interpretable. Diagnosing whether a total miss came from pace versus efficiency also requires actual possessions and the exact scoring/possession definitions. Those are not supplied by final scores, and old missing decompositions should stay missing.

Prerequisite: timestamped projected possessions already being saved, matched final box-score possession inputs, a fixed possession estimator and OT treatment. No need to add a feed or dependency solely for the current review; use this as a data readiness requirement before advertising causal basketball explanations.

### P3 — Export the evaluated cohort and policy, not just headline metrics

A compact read-only download containing game ID, dates, forecast identity/horizon, eligibility reason, original probability/score, final result and policy version would make the rendered result reproducible and distinguish intentional exclusions from a filter mistake. `EVALUATION_POLICY` exists in summaries, but the ordinary rendered comparison does not expose a frozen evaluated-cohort artifact.

Prerequisite: existing public sanitized records and evaluation policy. Exclude raw private inputs; include the actual filtered cohort and separate market cohort. This is a useful follow-up, not a requirement for changing the current models.

## Defects and limits

I found **no P0/P1 analytics defect** and no observed improper arithmetic or use of postgame forecasts in the reviewed local evaluation. The above P2 items are interpretability and future-cohort safeguards, not findings that the current displayed calculations are wrong.

One lower-priority contract inconsistency is worth addressing if recovered records are used: `readArchive` can grade a verified recovered Team forecast from `archive-team-recovered:v1`, while `readGameEvidence` reads checkpoints only from the `forecasts` table. A game with only a recovered original can therefore be eligible in evaluation but its evidence panel says no original checkpoints were retained. Show the recovered selected record with its verified-ledger provenance, without inventing early/final120 history. The inspected October/November snapshot contains no recovered records, so this is a code-path finding, not an observed affected game.

Skipped: full browser/accessibility review, live/public endpoints, all-repository testing, independent re-verification of source final scores, and model retraining. Risk: these very small, selectively captured local cohorts cannot establish calibration precision, superiority, injury effects, profitable betting or future forecast accuracy.

---

## Features: betting

# Independent betting feature review

Reviewed 2026-11-16 (API observation 2026-11-17 04:48 UTC). Score: **84/100 for the implemented artifact**, not forecast accuracy, investability, or future profit. Rubric chosen independently before comparing with any other reviewer; no other reviews read.

| Criterion | Score | Reason |
|---|---:|---|
| Price mathematics and paper accounting | 25/25 | Offered payouts, both odds signs, equal stakes, void/pending separation, and matched same-side price comparison are coherent. |
| Prospective chronology and selection discipline | 21/30 | Frozen decisions, earlier settlements, full eligible-game fitting and locked candidate tests are strong. Confirmed elapsed-work capture defect prevents full credit. |
| Auditability and evidence honesty | 21/25 | Trial history, policy identities/cutoffs, profit path, coverage and closing-price limitations are useful. Refresh success is mislabeled collection success; cohort coverage is only date-specific. |
| Decision clarity and practical completeness | 13/15 | Saved policy picks and raw DARKO price comparisons are clearly distinguished; required payout, assumption sensitivity and book preferences answer real questions. Warmup decision details mostly show unavailable values despite retained inputs. |
| Verification | 4/5 | 94 focused tests initially yielded 93 passes and one UI-stub failure during concurrent navigation work; coordinator reports the eight UI tests now pass after fixing that issue. Boundary defect reproduced independently. |

## Concrete findings

1. **P2: a late database operation can save an eligible decision outside the locked capture window.** `cloudflare/src/betting.mjs:124-145` keeps the caller's `now` across schedule lookup, previous-record lookup, moneyline reads, and insertion. It does not verify actual write time. `/tmp/nba-betting-capture-boundary-review.mjs` reproduces this with an in-memory database, 150 ms lookup delay, and a game initially 55 minutes plus 50 ms away: it saves `paper_candidate`, eligible=true, claiming 3,300,050 ms remain when only 3,299,894 ms actually remain. This is a protocol-integrity bug even though these timings remain before tipoff; slow operations can also consume source validity. Existing Upset capture uses elapsed-work and SQL-clock guards that can supply the small consistent fix. No existing history should be rewritten. No claim that a production row was affected.

2. **P3: “Last successful collection” actually means a refresh completed without throwing.** `captureBetting` silently returns for an unavailable/stale schedule or no due games (`src/betting.mjs:125-130`); `refreshBetting` still writes successful health (`149-160`); the UI labels that timestamp successful collection (`public/betting.mjs:45`). A healthy no-op is valid, but the current wording can imply newly collected evidence during a data outage. Smallest fix: call it the last successful policy check, or track successful capture separately if that distinct information is needed.

The transient UI failure was `document.querySelector is not a function` in the test DOM stub at `public/moneyline.mjs:45`. It was reported immediately; the coordinator fixed it. It is not a sportsbook math defect.

## Evidence actually observed

- Local server `http://127.0.0.1:3857/api/betting`: older private snapshot, zero betting games, no trials or selections, no schedule for the selected current date. Empty state is honest; this snapshot cannot establish current collector coverage.
- Read-only public `https://nbapredictions.happybuddha1008.workers.dev/api/betting`: 29 completed eligible training games, eight saved baseline passes for November 16, zero selections, zero settled stakes, yield=null. The response did not include the new coverage/evidence sections present in the local implementation. These states must not be conflated.
- Production's eight inspected rows contain three paired observed books and pregame capture stamps; quote update times are null, which means acquisition freshness does not verify sportsbook quote age or executability.
- No candidate-trial outcome, selected-profit path, closing-price performance, or live fill quality was established by these observations. The user is not promised any of them by this review.

## Existing capabilities worth retaining

- Policy is separate from raw DARKO: a constrained two-parameter market-offset calibration uses all earlier eligible games, including passes. Minimum sample/class/support thresholds are operating rules, not statistical confidence claims.
- Every selected game uses an actual observed payout, one side and one paper unit. Offered-price EV correctly retains bookmaker margin; market probability removes it only for the probability benchmark.
- Weekly candidates face fixed 28-day later-game tests and a 48-hour settlement grace; all-game log loss plus paper-profit gates prevent promotion solely from a flattering selected win rate. Every saved test is exposed, including holds.
- Picks now makes the policy the primary decision artifact. Older winner/spread/total ranking code remains distinct: total/spread gaps are point disagreements rather than cover probabilities. No added spread/total strategy is warranted without a calibrated distribution and matching saved prices.
- Vegas separates retrospective comparisons and saved pregame comparisons, with source times and reported closing-price limitations. Upset Watch fixes the market underdog prospectively, scores matched cohorts, and keeps underdog wins, close losses and overtime losses distinct. Its context is explanatory rather than an unvalidated feature bonus.
- The new all-time paper curve, drawdown, matched same-selection DraftKings comparison, individual closing reference, required price and probability-reduction sensitivity are useful diagnostic features with appropriate limitations.

## Useful next analyses, with prerequisites

1. **Collection audit before model embellishment.** Combine daily known-schedule, recorded, eligible and settled counts over the actual prospective collection period; retain overlapping failure reasons and distinguish unknown schedule from zero games. Prerequisite: dependable capture timing and a trustworthy known-game denominator across outages. This diagnoses missing evidence; it is not an accuracy leaderboard.
2. **Frozen probability calibration against the market.** On identical settled prospective games, report paired loss differences and fixed probability bands with sample counts. Prerequisite: enough actual completed candidate trials and saved out-of-sample probabilities; predeclare grouping and uncertainty method. The current 29 training games are not evaluation evidence.
3. **Separate price shopping from forecasting advantage.** Use the already implemented same-side/same-game reference comparison and disclose unmatched coverage. Prerequisite: a real selected cohort with usable reference prices at capture; execution remains unverified. Do not interpret the matched difference as the strategy's standalone alpha.
4. **Closing-reference diagnostics.** Summarize same-book and cross-book closing comparisons separately with coverage. Prerequisite: explicit, identity-matched closing records and enough selected games. Better closing price is a diagnostic, not proof of realizable or future profit.
5. **Uncertainty and stability after evidence accrues.** Describe uncertainty around paired loss and unit returns, preserving chronological/day dependence and exposing all candidate attempts. Prerequisite: sufficient settled prospective data and a prespecified analysis; never pick favorable subgroups or repeatedly tune thresholds on the frozen final test. Existing +2/+5 percentage-point sensitivity is a transparent hypothetical exercise, not an uncertainty interval.

No need now for Kelly sizing, parlays, extra model families, player props, paid feeds, or a new dashboard. They would not repair the present evidence bottleneck.

Scope: source/test review, local/public read-only API inspection, and one isolated in-memory reproduction. No bets, repository edits, commits or production writes occurred before this report. Browser appearance and real sportsbook fills were not checked; future profitability remains unproven.

## Remediation after independent review

After the score/report was sent, the coordinator authorized a narrow fix in `cloudflare/src/betting.mjs` and `cloudflare/tests/betting.test.mjs`. The capture path now advances its clock across async work, propagates elapsed settlement/training time, enforces the actual SQL write window and input expiries, and uses the database capture timestamp. Rejected writes save only an explicit ineligible pass; existing decisions remain protected by `INSERT OR IGNORE`. New regressions cover late/future caller times, stale schedule, and writes crossing the window, quote expiry and forecast expiry. All 41 focused betting/model/UI/moneyline/service tests passed after the final change; diff whitespace check passed. No commit or deployment was performed by this reviewer. The 84/100 score above describes the independently reviewed pre-fix artifact and was not retroactively increased.

---

## Features: product

# Independent feature/product review

Reviewed November 16, 2026 (New York date). Scope: current working-tree Cloudflare implementation, all eight sections in the local Worker preview at `127.0.0.1:3857`, expanded Archive evaluation/coverage/game details, and read-only production API samples. Local history was seeded through November 12 and is deliberately incomplete/stale; its statistics below are interface evidence, not a fresh production performance report. No other review reports were read. No repository edits, commits, production writes, or new dependencies.

## Verdict and own rubric: 88/100 after verified correction (initially 86/100)

This is a useful, substantially complete pregame fan tool with an unusually inspectable saved-forecast archive. The daily schedule, model choice and fallback, player context, hypothetical comparisons, cross-book prices, historical outcomes, and explicit paper-policy lifecycle form a coherent product. More prediction categories would add less value than making collection continuity and model-version history easier to inspect.

| Criterion | Score | Assessment |
| --- | ---: | --- |
| Everyday fan workflows | 22/25 | Schedule browsing, favorites, model preferences, game links, matchup comparison, and postgame revisit are present. Team-centered context still requires switching sections. |
| Explanation and assumption visibility | 18/20 | Plain-language model distinctions, hypothetical-rest assumptions, source timestamps, score components and retained checkpoints. Historical injury explanations remain unavailable rather than invented. |
| Retrospective and longitudinal usefulness | 22/25 | Saved/rebuilt/replay separation, coverage, matched-game probability metrics, score miss/bias, calibration bands and same-capture market comparisons. No week-by-week/version-separated trend view yet. |
| Price comparison and decision discipline | 17/20 | Three-book filtering, best payout, break-even/return calculation, saved decisions, sensitivity, matched price-shopping results, closing-reference coverage and candidate history. Current data could not demonstrate active selections or live quotes at this late hour. |
| Missing-data and workflow resilience | 9/10 | Good fallback and stale-data copy generally; the reproduced missing-schedule defect was corrected and independently rechecked. |
| **Total** | **88/100** | **Artifact/product assessment only; neither a forecast-accuracy estimate nor a profitability claim.** |

## Confirmed defect, subsequently corrected

**P2 — Missing Today schedule is presented as an empty NBA slate.**

- Reproduction: the seeded local `/api/today` returned `schedule: {data: [], retrieved_at: null, stale: true, error: null}`. Today displayed “Mon, Nov 16 · 0 games”, “No games listed”, and “The schedule has no games for this date.” A saved-data warning above it does not make that factual assertion correct.
- Cause: `cloudflare/src/worker.mjs` around lines 88–93 converts an absent schedule to `[]` before returning the response. `cloudflare/public/app.mjs` around lines 180–188 correctly has a missing-array state, but cannot reach it for this response and instead renders the empty-list claim.
- Smallest complete repair: preserve `null` for absent/invalid schedule data, matching the new `/api/schedule` contract, and avoid displaying a numeric zero game count until the schedule is known. A valid cached `[]` must continue to mean a genuinely empty schedule. Add one behavior check for missing versus valid-empty Today data.
- This is **not a claimed production outage**: the production API read during review had eight games with a fresh schedule. The intentionally stale preview exposed the failure-state behavior.

**Correction independently verified:** after the coordinator changed the implementation, a fresh local browser/API check returned `schedule.data: null`, displayed “Games unavailable / Select Refresh to try again,” and rendered the date without a false zero-game count. The original reproduction remains above as evidence. The coordinator reports four schedule-browsing tests passing; I did not independently rerun those tests. This correction raises resilience from 7/10 to 9/10 and the final artifact score from 86 to 88.

No other feature blocker was established in this review. Share-link/focus changes being handled concurrently by the coordinator were not treated as completed or independently graded here.

## What the current sections already deliver

| Section | Independently inspected capability and limit |
| --- | --- |
| Today | Yesterday/today/tomorrow, team filter/favorites, persisted model choice, explicit Team fallback, current-versus-started-game distinction, reports navigation. Missing-cache defect above; do not confuse seeded historical data with a live slate. |
| Picks of the Day | Historical decision dates, simulated-policy stage, pass reasons, all-date accounting, raw current moneylines, selected-book preferences. Production read showed 29/200 eligible completed training games and eight saved decisions on November 16, with the inspected decision passing during warmup. Zero active selections is valid policy behavior. |
| Players | Team/matchup context, source/status language, explicit unknown availability and attributed news. Player reports are daily and cannot establish confirmed lineups. |
| Compare | Home/away choices, future hypothetical date, optional rest assumptions and clear Team-only/no-injury scope. This is scenario exploration, not a past-date replay. |
| Archive | Date/team/search filtering, daily recap, overall collection coverage, saved versus reconstructed evidence, paired model/probability metrics, calibration, charts, score errors, per-game inputs/prices and partial checkpoint history. Useful for finding where predictions missed without pretending to explain causation. |
| Vegas | Same-game DARKO/market comparison, opposite picks, saved odds provenance, pregame and retrospective separation, probability error and direct archive links. Its closing-reference comparison is a different cohort from Archive's same-capture market table; keep that distinction. |
| Upset Watch | All three probabilities for the same underdog, useful sorting, immutable capture rules, recent form/medical-out context, saved result categories and a completed-games escape from an empty upcoming list. No unsupported “upset bonus.” |
| Guide | Probability interpretation, equations and trained weights, distinctions among models/policy, historical versus current saved evidence, injury limitations and calculation details. Current frontend is clearer than the top-level README/product specification, which still describes an older model/availability scope. |

The seeded Archive showed 27 common eligible win/score games, visible forecast-time gap reporting, and 26 same-capture market pairs. These establish that the views are populated and distinguish cohorts; they do not establish predictive superiority. I observed no uncaught browser errors while opening the eight sections.

## Optional next work, ranked by usefulness

These are proposals, not missing acceptance requirements or authorization to implement. None should reselect the frozen model based on existing final-test outcomes.

| Priority | Smallest useful addition | User benefit | Data requirement and boundary |
| --- | --- | --- | --- |
| 1 | **Weekly and model-version evaluation table** inside Archive: games, retained coverage, Brier/log loss, margin/total miss and bias, using the same eligible-game policy. Start with a table before another chart. | Answers “Is performance changing, or did coverage/model mix change?” Current aggregate tables can conceal those differences. | Existing saved issue time, final, model/deployment ID and existing metrics support most of it. Keep fixed time buckets, explicit counts and no superiority claim; split model versions before pooling. Same-capture market records lack a separate DARKO-version field, so label older rows unknown and retain the field prospectively before version-specific market claims. |
| 2 | **Capture-health trend**: known games versus captured-before-tipoff, eligible and settled by day, with the last successful collection. | Explains why one model disappears or why paper training appears stalled. Coverage is more actionable now than another prediction algorithm. | Existing observed games, forecast observations and betting coverage can support it. “Unknown” must remain unknown; 54 missing DARKO records in this seeded monthly view were explicitly unclassified. Preserve failure reasons and compare counts on one declared schedule scope. |
| 3 | **One-game navigation from raw moneylines and saved betting decisions** into existing Archive game details. | Completes the research-to-decision-to-result path without making users find the same matchup again. Vegas already has this; moneyline game headings and individual saved betting cards are plain text. | Existing date/game IDs and `gameLink` helper are sufficient. For future games without an Archive record, use Today or a clearly labeled unavailable state rather than linking to a missing record. No new feed needed. |
| 4 | **Forecast-change reasons from retained input snapshots**, beginning with Out-status changes and rotation-minute deltas. | Answers the natural fan question “Why did this number move?” The current history reports time/checkpoint deltas and source-time changes but correctly avoids inventing causes. | Must retain player identities, status observations, projected minutes, ratings version and source retrieval/publication times per checkpoint. Current `readGameEvidence` explicitly returns historical injury coverage unknown. Do not backfill current reports or call source-refresh timing a causal explanation. Keep the original forecast immutable. |
| 5 | **Book availability and saved-price comparison at a glance** beside the current table: freshest capture per book, explicit missing-book reason, and payout difference from a chosen reference. | Makes “best available payout” useful when a user's books differ or one source is missing. | Existing quotes/expiry/book preferences support much of it; distinguish source collection time from price-change time and preserve actual observed payouts. For genuine line-movement/closing-value history, retain timestamped quote sequences and same-book closing references first. Current latest-capture data cannot support an opening-to-closing chart. |
| 6 | **Compact selected-team context**, reusing Today favorites and Archive filters: next known game, recent actual results, reported absences, and saved forecast performance with counts. | Gives non-betting fans a reason to return without navigating four sections. | Reuse current schedule/history and attributed reports; avoid claiming confirmed availability. Keep predictive performance separate from team win/loss form. No standings/playoff simulation, new feed, or new model is needed for this first version. |

## Documentation coherence

README and `docs/product/PRODUCT.md` still describe the original Team model/injury display-only stage and omit much of the active DARKO/moneyline/paper-policy surface. Current Guide and code explicitly describe an experimental Team injury adjustment and DARKO rotation handling. Reconcile the descriptions with the already-authorized current implementation, preserving the original frozen model's historical identity and limitations. This is documentation maintenance, not a recommendation to change models.

## Verification limits

Browser inspection used the latest working tree while the coordinator was making isolated UX changes; exact line numbers may shift. Production access was GET-only and late in the slate: the moneyline endpoint had zero unstarted games, so I did not independently verify populated current cross-book prices, actual active paper selections, or a completed 28-day candidate promotion. Those mechanisms were inspected in code, not claimed as live operating history. I did not run the full test suite, validate forecast mathematics, audit security, or treat sample statistics as future accuracy.

Skipped new models, notifications, live-game probabilities, player props, paid feeds and broad feature expansion. Main remaining risk: sparse/nonuniform retained data can make attractive comparisons look more conclusive than they are; keep coverage, version and timing boundaries visible.
