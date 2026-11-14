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

The hosted dark theme uses a neutral near-black canvas (#101113), charcoal panels
(#191b1f), soft off-white text (#e8e9ec), and muted gray metadata (#a6a9b0).
Subtle #34373e rules separate content; stronger #727781 borders identify controls.
Warm amber (#efa36b) marks selection, primary actions and keyboard focus. Dark mode
keeps the editorial typography but avoids white panel outlines and large inverted
controls. Positive/negative labels retain both text and green/red color. Light
mode keeps the original palette below; System follows the operating system.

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

Today aligns its heading/date with a team filter on desktop. A single known
retrieval time and any stale-data warning precede games. Available pregame
estimates come first in one continuous chronological two-column grid with 1rem
gaps, with the scheduled time on every card. Other games follow chronologically
in compact source-state rows. This is presentation ordering only; it does not change eligibility, inference or ledger policy.

Compare's controls, result scorecard and assumptions share a 56rem maximum width.
Desktop controls align at the top in home/away/date/action columns; the date-range
helper stays beneath its own date field. Players places availability beside league
news in a 1.15:1 desktop grid with a 2rem gap. Guide is a short explanation of
win chance, projected score, basketball signals and player-report limits.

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
- Players reduces gaps. Its team filter retains an accessible label. Secondary
  game's report action moves beneath its content.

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
its failure never blocks inference.
Four- and five-letter abbreviations use smaller type to retain inset within the
same tile; full names carry the accessible identity.
Compare matches catalogue logos by exact team ID, including teams absent from
today's slate. Schedule metadata supplies abbreviations and colors; when identity
is unknown, omit redundant fallback boxes. Full team names stay present.

“Why this pick?” and Player reports share a scorecard footer row; opening the
explanation expands it across the card. Show up to two strongest fitted signals
for each side, ordered by absolute signed logistic contribution. Compute from
saved coefficients and training scales, including zero home advantage on neutral
courts; do not claim attribution when the displayed estimate cannot be reconstructed.
These are model signals, not causes or percentage-point effects. “Why this score?”
briefly explains scoring total and margin, gives their estimated values, and states
that the points are an average rather than an exact final score. Retain rounded-tie
and different-favorite notices when relevant.

Keep version names, tiers, raw feature values, input cutoffs, research outcomes and
unknown timestamps out of public scorecards. Guide explains uncertainty and that
player reports are separate context. Preserve precise model identity, inputs and
source lineage in saved records and project documentation. Leave space below an
expanded summary for its visible focus outline. Hypothetical results display the
chosen game date. Shared withholding reasons appear once above supporting rows;
mixed reasons stay attached to each game.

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
browsable, with known retrieval times and concise stale/error notices. A Sources
disclosure attributes games/news to ESPN and player reports to Sleeper. Omit unknown
timestamps, internal coverage details and local-operation footer prose. Poll feeds
every 15 minutes while running; check pregame eligibility each minute. Refresh is explicit.
The server defaults to loopback (127.0.0.1).

Compare requires different teams and a target from today through the next seven
days, enforced by server validation. Show the exact permitted range beneath the
picker and in errors. The compact range states the end year and includes both
years when crossing a year boundary. Retain entered valid calendar dates so users
can correct them. Results name both teams and the hypothetical target date. Hold today's information fixed without assumed intervening games or known
future injuries. Hypotheticals are never saved as actual forecasts. Invalidate a
comparison on input changes, every refresh, date rollover, unavailable model/history
or recent-results errors.

### Players and league news

Keep the setup compact: one unknown-availability caveat, a report filter, source
freshness and readable report articles. Default to today's teams and eight matching
reports. Show the expansion control only above eight, labeled with the actual
matching count. Keep the League news jump link near the title.

Reports separate player/team, supplied source status and useful injury or news
detail. Show publication time only when supplied, and one known retrieval time per
feed. Missing reports or statuses mean unknown, never healthy or confirmed to play.
Preserve conflicting same-player reports and useful comments; do not merge distinct
teammates. Link only to provider-supplied ESPN player news when available. Do not
invent report dates or a starting lineup. Replacement minutes stay inside a native
disclosure with the scenario assumptions and its separation from predictions.

News defaults to six attributed headlines. The first headline uses larger serif
type; supporting headlines are compact. Show-all appears only above six and names
the available count. Escape source text, link only to safe HTTPS article URLs,
show publication timestamps and do not republish full articles. Current reports
and news are context, not historical model inputs.

### Guide, saved records and frozen evidence

Guide is for fans: a probability example, approximate-score meaning, the main
basketball signals and player-report limitations. Keep research versions, selection
history, sample thresholds, calibration/ledger tables and cohort bookkeeping in
project documentation and internal reporting. Their server renderers remain for
existing verification; they are not mounted in the visitor interface. No public
model-accuracy claim is introduced by this copy change.

The public Guide's Win chance, Projected score and Why this pick introductions
each contain four sentences. A native “How the model works” disclosure holds
the requested logistic/OLS model explanation, complete input definitions,
learned weights, total/margin equations and input limits. Load displayed weights
from the deployed model through the read-only `/api/model` response, independently
of live database availability. Tables use explicit units and distinguish win
evidence from margin points; rounded weights are not importance percentages.
Win-weight rows also show clearly labelled one-input illustrations from a shared
50–50 starting point, with exact weights beneath. Explain that these percentage
changes depend on the starting chance and cannot be added. Score rows use signed
basketball-point gap changes; tiny effects read as almost zero while retaining
their numeric weights. Brief Elo and margin definitions distinguish rating units
from scoreboard points.

Every refresh verifies R/artifacts.R's manifest before loading the production model.
Failure clears the model, withholds forecasts, and shows a concise unavailable
notice while schedule/news browsing remains available. Detailed integrity errors
remain internal. UI files are outside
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

## Hosted comparison rest controls

Keep optional rest assumptions in a native disclosure beneath team/date controls.
Each team chooses game history or 1–7+ calendar days since its last game. Show the
linked back-to-back status as Yes (1) or No (0), without an inconsistent independent
switch. On phones stack the two rest controls; keep the comparison action after them.
Custom results retain the game-history probabilities and score, then label the custom
estimate and show changes in percentage points and scoring-margin points. Avoid
causal claims. Reset recalculates using history; changing teams or date clears inputs
and invalidates earlier responses. Unknown last-game history stays visibly unknown
when its seven-day fallback is shown. Scheduled games and saved forecasts are separate.
