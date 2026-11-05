# Design System: NBA Match Predictor

## Overview

The incumbent interface is an editorial basketball scoreboard: cream ground, navy
rules and type, a restrained rust action accent, serif headings and large paired
percentages. It is a local Shiny/bslib dashboard with Today, Players, Compare and
Guide destinations. PRODUCT.md owns product truth; this reference records the
implemented visual system and the evidence requirements its presentation must preserve.

Use native web controls and semantic headings, buttons, tables and disclosures.
The system uses local system fonts, flat surfaces and a small authored geometric
half-court mark. Team logos use ESPN-provided image URLs. No remote fonts, paid assets, frontend framework or
animation libraries are introduced.

## Colors

- **Navy ink** (#15283f) carries primary text, masthead rules, active navigation and
  the favored team's probability segment.
- **Rust** (#bd530e) marks the Compare action, active tab underline, caret and
  court details. Compare and link hover use darker rust (#963f08); the Player
  reports button uses the main rust on hover.
- **Cream paper** (#f7f5f0) is the page ground; **warm surface** (#fffefa) separates
  scorecards and fields without a raised-card effect.
- **Muted slate** (#526174) carries secondary metadata; **light rule** (#cbd0d5)
  separates supporting content. Fields use a stronger control border (#758394).
  Secondary probability segments use #b4bfca.
- Quoted source-status badges use a warm neutral fill (#ece8de). Cached/error text
  uses dark rust (#843b0b); keyboard focus uses #98400b.
- When a logo is unavailable, source team colors fill fallback abbreviation badges after six-hex validation. Text is
  black (#000000) when standard linear-sRGB relative luminance exceeds .179 and
  white (#ffffff) otherwise, maintaining at least 4.5:1 contrast. Unknown color
  defaults to navy ink with white text.
- Increased-contrast preference darkens muted text to #263d55 and rules to #526174.

**The Explicit Value Rule.** Color never supplies a team's identity, probability,
favorite status or availability state by itself. Keep names, percentages and state
text present; decorative metadata cannot block inference.

## Typography

Display type uses `ui-serif, Georgia, "Times New Roman", serif`. Body text, team
names and controls use `system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI",
sans-serif`. No fonts are downloaded.

- The masthead is tightly tracked, weight 750, with a responsive size
  (`clamp(1.7rem, 4vw, 3rem)`) and compact line height (1.05).
  The court sits beside the capital letters on desktop, with a .66rem gap; only
  its painted key uses rust, while the surrounding strokes stay navy.
- Section headings use the same serif (2rem, line height 1.15). Supporting headings
  use system sans (1.2rem, weight 700). Guide's historical/live subsection headings
  use serif (1.3rem) below its main title.
- Body uses the browser's normal base size (`html` at 100%) and line height 1.5.
  Paragraphs generally stop at 74 characters; Compare's introduction stops at 68.
- Team names use full readable labels. Supporting metadata uses `--type-meta`
  (.8125rem / 13px at a 16px base); supporting detail uses `--type-detail`
  (.875rem / 14px). Source report prose uses 1rem with 1.55 line height. Decorative
  badges use bold, compact source abbreviations with separate fit rules.
- Scorecard percentages use tabular figures, tight tracking and responsive size
  (`clamp(1.8rem, 3.5vw, 2.7rem)`). The favored team's number is weight 800.
  Compare enlarges probabilities to 3rem; Guide's comparative figures are 2.4rem.
- Times, factor values and tables also use tabular figures. Supporting information
  remains visible and readable rather than hover-only.

## Layout

The content container is at most 1240px wide, with 2rem horizontal padding. Spacing
and thin rules separate supporting sections; bounded surfaces are reserved for
actual scorecards. The masthead aligns the title/mark with Refresh and ends with a
3px navy rule. The four destinations follow in one tab row.

Today aligns its heading/date with a team filter on desktop. The compact fetched
and result-cutoff line and injury/lineup caveat precede games. Available pregame
estimates come first in one continuous chronological two-column grid with 1rem
gaps, with the scheduled time on every card. Other games follow chronologically
in compact source-state rows. This is presentation ordering only; it does not change eligibility, inference or ledger policy.

Compare's controls, result scorecard and assumptions share a 56rem maximum width.
Desktop controls align at the top in home/away/date/action columns; the date-range
helper stays beneath its own date field. Players places availability beside league
news in a 1.15:1 desktop grid with a 2rem gap. Guide keeps its historical percentages
in paired columns with aligned labels, numbers and “correct” captions.

At 850px and below, Players stacks and Compare uses two control columns. At 700px
and below:

- Outer padding becomes .9rem. The masthead keeps title, mark and Refresh together;
  the title is 1.25rem, the mark 1.75rem and its supporting line is hidden. The
  mark omits fine basket/arc details at this size.
- Tabs remain a single equal-width row. Section headings become 1.65rem. Today's
  filter fills the available width beside its label beneath the heading.
- Scorecards become one column with .75rem gaps and .85rem by 1rem padding.
  Team names may wrap, while percentages remain together at 2rem.
- Compare keeps home/away in two columns and gives date/action a full row. Its
  scorecard padding becomes 1rem and probabilities 2.2rem. Selected team text may
  truncate inside the control; the resulting scorecard retains full team names.
- Players reduces gaps; its redundant availability heading remains available to
  assistive technology. Secondary game's report action moves beneath its content.
  Guide keeps the paired comparison with 2rem figures.

## Elevation & Depth

Surfaces are flat. Warm background changes, borders and navy top rules establish
hierarchy; there are no card shadows. Active tabs use an inset rust underline.
Focus uses a persistent visible outline (3px, offset 3px), with competing shadows
removed. Recalculation lowers opacity with a brief 120ms transition. Reduced-motion
preference disables transitions, animations and smooth scrolling.

## Shapes

The form language is rectangular and precise. Scorecards have square corners,
light bottom rules and stronger navy top edges; Compare also has a full light
border. Fields and buttons use a small 3px radius, team badges 2px. Probability
tracks are flat, 12px high, with a 3px split between segments. The half-court mark
is an authored inline SVG of court lines, key, arcs and basket in navy/rust; it is
decorative, hidden from assistive technology and non-focusable. It uses no
NBA/team logo or downloaded artwork.

## Components

### Navigation and controls

Today, Players, Compare and Guide retain stable internal panel values. Tabs use
muted text, navy active text and a 3px rust active underline; hover adds a light
warm fill. Refresh is a navy outlined action. Compare is rust with white text.
Its hover and focus backgrounds use dark rust; preserve the separate visible
focus outline. Status text replaces provider underscores with spaces without
changing the source state used for eligibility.
Fields have warm surfaces and the stronger control border. Disabled buttons reduce
opacity and show an unavailable cursor; active buttons briefly reduce opacity.

Buttons, fields, selects, checkbox labels, disclosure summaries and principal links
have targets of at least 44px. Checkbox targets style Shiny's actual label, with
its native checkbox and text aligned together. Preserve the skip link, visible
keyboard focus, semantic table captions/headings and focusable horizontal table
regions. Do not hide essential information behind hover.

### Paired probability scorecards

Each team occupies an aligned badge/name/percentage row with explicit Home/Away
labels and full accessible names. The team above 50% is labeled Favored and receives
stronger navy text/segment styling regardless of its home/away role. An even result
states 50.0% each. The decorative split bar always accompanies actual percentages
and explicit home/away probability labels; it is hidden from assistive technology.
Never create visual probability values for an unavailable estimate.
The bar has a labeled, decorative 50% midpoint reference, independent of the
forecast split. It helps compare close games without adding another metric.

Today's cards use actual team logos from ESPN's team catalogue, with validated
scoreboard URLs as a backup. Only approved HTTPS ESPN PNG paths are accepted.
Logos sit on a transparent 40px square, preserve aspect ratio, and use empty alt
text because the full team name is adjacent. Missing or failed images fall back
to source abbreviations and contrast-selected source colors; unknown identity
uses H/A and navy/white. Logo metadata has its own daily cache and manual refresh;
its failure never blocks inference. Its retrieval status is in Data freshness.
Four- and five-letter abbreviations use smaller type to retain inset within the
same tile; full names carry the accessible identity.
Compare matches catalogue logos by exact team ID, including teams absent from
today's slate. Schedule metadata supplies abbreviations and colors; when identity
is unknown, omit redundant fallback boxes. Full team names stay present.

Collapsed Why this estimate and Player reports share a scorecard footer row; opening
the explanation expands it across the card. It starts with up to two strongest
fitted signals for each side, ordered by absolute signed logistic contribution.
Compute contributions from the saved coefficients and training scales, including
zero home advantage on neutral courts. Suppress the explanation if it cannot
reconstruct the displayed probability or the saved method is incompatible. These
are model signals, not causes or percentage-point effects. Probability frequency
wording is conditional on calibration; injury/lineup/news exclusions stay explicit.
See all inputs retains the input-through date,
team-specific earlier completed-game counts for the target season, methodology
and factor comparisons. The first available game and custom result explain the
win chance as an approximate frequency without promising an outcome.
Leave space below an expanded summary for its visible focus outline. Factor rows
precede the complete methodology/provenance note, keeping interpretation close to
its quantities. Compact result metadata retains both the hypothetical date and
calculation date/time. If every unavailable game shares one reason, show that
reason once above the supporting list; mixed reasons stay attached to each game.

Factor differences are explicitly home minus away. Keep their region within
40rem, with a two-column label/value grid and navy, weight-650 signed values and
units. Align each named-team interpretation beneath its factor; do not place
unrelated units on common-scale bars or imply causal contributions. A single nested
Factor definitions disclosure holds descriptions. Rating units are distinct from scoring points and percentages;
the fitted model learns the rating gap's weight. Do not substitute the rating
system's reference probability for the model forecast.

Unavailable games use compact rows with full matchup, time, status, withholding
reason and Player reports access. Do not leave a blank probability area or invent
live scores. Player reports opens Players filtered to that game's two teams.

### Freshness, withholding and hypothetical results

Today shows the New York date, source status, tipoff and pregame estimates only
for future scheduled regular-season games with known venue status, excluding Cup
finals. A known neutral venue uses zero home advantage by appending only the
selected scheduled row to inference history; unknown venue withholds that game.
Compare retains ordinary home court.

Recent-results feed errors withhold new estimates. Cached schedules and news stay
browsable, with retrieval times, stale states and errors visible. Full retrieval
and coverage evidence follows the slate in Data freshness & sources. “Results
through” means the latest earlier completed-game date; the standings comparison
checks coverage against the same provider, not independent source accuracy.
Readable month labels accompany results retrieval times. Poll feeds every 15
minutes while running; check pregame eligibility each minute. Refresh is explicit.
The footer explains running-computer/internet requirements and older cached data.
The server defaults to loopback (127.0.0.1).

Compare requires different teams and a target from today through the next seven
days, enforced by server validation. Show the exact permitted range beneath the
picker and in errors. The compact range states the end year and includes both
years when crossing a year boundary. Retain entered valid calendar dates so users
can correct them. Results name both teams, target date, calculation time and actual
input-through date. Hold today's information fixed without assumed intervening games or known
future injuries. Hypotheticals are never saved as actual forecasts. Invalidate a
comparison on input changes, every refresh, date rollover, unavailable model/history
or recent-results errors.

### Players and league news

Keep the setup compact: one unknown-availability caveat, a report filter, source
freshness and readable report articles. Default to today's teams and eight matching
reports. Show the expansion control only above eight, labeled with the actual
matching count. Keep the League news jump link near the title.

Reports separate player/team, quoted source-status badge, calendar-day age,
publication time and attribution. Missing reports mean unknown, never healthy or
confirmed to play. Quote original reported status only; missing legacy originals
require refresh. Preserve same-player conflicting reports with times/comments,
including evidence beyond the compact preview; do not merge distinct teammates.
Label source player-news comments as potentially unrelated to availability, using
normal-weight muted qualifier text. Link only to provider-supplied ESPN player news
when available, never an invented original report.

News defaults to six attributed headlines. The first headline uses larger serif
type; supporting headlines are compact. Show-all appears only above six and names
the available count. Escape source text, link only to safe HTTPS article URLs,
show publication timestamps and do not republish full articles. Current reports
and news are context, not historical model inputs.

### Guide, saved records and frozen evidence

Guide opens with artifact-derived historical holdout accuracy and a clearly
labeled home-win baseline (“always favored the home team”), using aligned paired
figures, the report's held-out season/sample and a historical-only caution. Follow
with the live record: Finished forecasts, Awaiting results and Not scored, with
plain explanations before technical detail. Do not imply artifact/review scores
measure future accuracy.

Keep the full study, selection, metrics, calibration and ledger accounting in
native disclosures. Distinguish validation from holdout and historical result-based
replays from archived pregame forecasts. Preserve window dates, sample sizes,
uncertainty, selected-model calibration chart/table and visible missing-report states.
Replay uses strictly earlier game dates, excluding same-day results; unknown
historical finish times cannot establish literal midnight availability. Validation
uses three expanding fits; final holdout coefficients are fixed before evaluation.
Metrics come from data/benchmark.json independently of the production model artifact;
never tune or reselect from final-test results or review grades.

Every refresh verifies R/artifacts.R's manifest before loading the production model.
Failure clears the model, withholds forecasts and benchmark display, and shows the
integrity error while schedule/news browsing remains available. UI files are outside
the frozen evidence manifest. Preserve data/model_selection.json and the frozen
experiment. A correction changing historical predictions needs separately labeled
evidence.

Diagnostics remain separate from frozen selection and verify report file digests
before rendering. Wilson ranges describe observed bin rates, not individual-game
probability intervals; keep sparse-bin/dependence cautions. The exploratory Elo
reference was added after holdout inspection and is not a selection candidate.

Prospective evaluation uses the full ledger and current history, preserving pending
and excluded reasons and showing no performance metrics with zero resolved games.
Verified coverage at issuance is required; retain legacy unverified records and
exclude them regardless of outcome. First eligible records count once per game/model;
later issuances remain audit detail. Explain repeated saves in plain language before
technical policy. Readable model names appear in the main saved-record view, with
raw identifiers and latest 20 issuances in audit details. Totals use the full database
count, never the capped preview. New records retain coverage_verified and input
coverage; do not rewrite older ledger history.

Inference caching is per session/refresh revision and keyed by teams, date and
stable scheduled-game identity, venue, tipoff and status; hypotheticals are separate.
Integrity, coverage, freshness and current eligibility precede every cache lookup.
Every refresh clears cached inference. The minute clock may hide a game at tipoff
without rerunning other unchanged estimates. The current New York day updates only
on actual date rollover. Compare does not directly follow the minute clock, so
Matchup context stays open through ordinary minute ticks; day rollover, manual
refresh and feed revisions still invalidate affected results. Preserve successful
feed caches on refresh failure and transactional database writes.

## Do's and Don'ts

- **Do** preserve explicit names, units, source attribution, unknown states and
  withholding reasons throughout visual refinements.
- **Do** keep controls keyboard-accessible, source metadata readable, paired figures
  aligned and full team labels present when controls truncate them.
- **Do** verify server behavior separately from desktop/mobile appearance. This
  reference is based on app.R and www/styles.css; it does not certify browser,
  keyboard, responsive or test results. Record completed verification with evidence.
- **Don't** replace missing data with fabricated probabilities, availability, results,
  source coverage, successful checks or review grades.
- **Don't** promote injury/news context, factor descriptions or historical replay
  into claims the frozen model contract and available evidence cannot support.
- **Don't** add dependencies, paid resources, downloaded branding or remote fonts
  as part of an ordinary extension of this incumbent system.
