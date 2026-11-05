# NBA Match Predictor interface

The committed PRODUCT.md owns product truth. This is a local Shiny/bslib working
dashboard with Today, Context, Custom matchup, and Methodology destinations. Use native web
controls and semantic headings, buttons, tables and disclosures. No remote fonts,
paid assets, frontend framework, decorative charts, or animation libraries.

## Visual decisions

- Ground #F7F5F0; surface #FFFFFF; navy text #15283F; secondary text #526174;
  borders #D4D8DC; selection/action accent #BD530E; focus #98400B.
- System fonts, 16px base, 1.55 line height; headings use weight and restrained
  negative tracking. Numerical comparisons use tabular figures.
- Content width 1160px maximum; 32px desktop / 16px mobile outer padding.
- Vertical game rows share one bounded surface. Other sections use spacing and
  rules. Probability bars always have explicit team names and percentages.
- 44px control targets, persistent visible keyboard focus, no hover-only content,
  skip link, semantic table captions and headings. Reduced motion disables motion.

## Behavior and truth

Today shows the New York date, status, tipoff and pregame estimates only for future,
scheduled regular-season games with known venue status, excluding Cup finals.
Known neutral venues use the existing model’s zero home-advantage input by appending
only the selected scheduled row to inference history. Unknown venue status withholds
only that game. Custom matchups retain ordinary home court. New estimates
are withheld whenever the recent-results feed reports an error; cached schedules
and news remain browsable. Feed retrieval times and errors remain
visible. Missing player reports mean unknown. News is escaped text linking to HTTPS
source articles with publication timestamps. Context never claims to be model input
unless the saved model contract says so.

Custom comparisons require different teams and today/future dates. They are
hypothetical and never saved as actual forecasts. Historical result-based replays
are explicitly distinguished from archived pregame forecasts. Metrics come only
from data/benchmark.json, independently of the production model artifact. Validation
and holdout are labeled separately, with window dates, sample sizes, uncertainty,
and selected-model calibration chart/table. Missing reports have a visible state.
Replay uses strictly earlier game dates, excludes same-day results and cannot claim
literal midnight availability without historical finish timestamps. Validation uses
three expanding fits; final holdout coefficients are fixed before evaluation.

Feeds poll every 15 minutes while the app is running; the clock checks pregame
eligibility each minute. Manual refresh is explicit. Loopback is the app default.

## Verification boundary

R syntax and the design detector can be checked without Shiny. Shiny now loads with approved local packages. Offline server checks verify comparison
timestamps, refresh invalidation, recent-feed withholding, full ledger count and
benchmark rendering. Keyboard, 375px mobile and desktop browser verification remain
for the coordinating chat. Do not describe browser checks as passed until run.

## Frozen evidence integrity

Each refresh verifies R/artifacts.R’s manifest before reading the production model.
Failures clear the loaded model, withhold forecasts and benchmark display, and show
the integrity error. Schedule/news browsing remains available. UI files are not
part of the frozen statistical evidence manifest.

Custom comparisons show their calculation time and are invalidated on every feed
refresh, model/history unavailability, recent-results errors, input changes, or
date rollover. Ledger totals use the database total count, not its capped row list.

Context puts team-filtered availability beside league news on desktop, stacked on
mobile. Availability defaults to today’s teams and eight matching reports; show-all
controls expose the rest. News defaults to six headlines. Today links directly to
Context above the schedule. The ledger discloses the latest 20 records with issued
time, teams, home-win probability and saved model identifier.

## Focused mobile refinement

Today puts a compact schedule freshness / input-through line and one injury-input
caveat ahead of games. Full retrieval timestamps live in a freshness disclosure;
running-computer and refresh-frequency details live in the footer. Per-game
methodology is inside the estimate disclosure. Player reports buttons open Context
filtered to that game's two teams; unrelated league reports stay out of that view.

Forecasts show the latest earlier-game-date input and each team's prior completed
game count for the target season. Counts derive from history rather than the
model's cumulative played count; saved forecast inputs retain this coverage.
Custom dates are limited to today plus seven days and explicitly hold current
information fixed, with no assumed intervening games or known future injuries.

New saved forecasts include an explicit coverage_verified flag from the live-history
reconciliation. Older records are retained; evaluation eligibility is governed by
the separate prospective policy rather than rewriting ledger history.

## Diagnostic panels

Diagnostics are separate from frozen model selection. The app checks the report’s
frozen file digests before showing Wilson observed-rate intervals or the exploratory
Elo reference. Wilson ranges are descriptive bin-rate ranges, not game-probability
intervals; sparse bins and dependence limitations remain explicit. Elo was added
after holdout inspection and cannot be presented as a selection candidate.
Prospective evaluation reads the full ledger with limit=NULL and current history,
uses pure prospect_score(), shows pending/excluded reasons, and presents no metrics
when zero forecasts are resolved. Legacy unverified rows stay retained and excluded.

Inference results are cached per session and refresh revision, keyed by teams,
date and stable scheduled-game fields including game ID, venue, tipoff and status
(hypotheticals are separate). Integrity,
coverage, freshness and current game eligibility run before every cache lookup.
Every refresh clears cached results. The minute clock can therefore hide a game
at tipoff without rerunning unchanged model inference for other games.

## Usability feedback pass

Navigation labels are Today, Players, Compare and Guide, with stable panel values
and a single mobile row of controls at least 44px high.
Today filters by team and explicitly labels favorite, home and away probabilities.
Custom results name the teams and target date. Context factors name the team with
the higher contextual measure and its unit without claiming causal contribution.
Guide opens with artifact-derived historical holdout accuracy and a historical-only
caution, followed by the live record. Full study, calibration, selection and raw
ledger accounting remain in disclosures. The saved-forecast view shows first
eligible records per game/model using readable model names; raw identifiers and
refresh issuances are audit detail. An initial loading status precedes network work.
Player reports use readable articles instead of wide tables, preserving the player,
team, quoted source status, publication time, comment and conflicting evidence on
narrow screens. They quote reported_status only; absent legacy originals require refresh.
Same-player conflicts show preserved reports/times/comments, including evidence
outside the compact eight-row preview. Distinct teammates are never merged here.

The historical headline names the report’s held-out season and explains the home-win
baseline as always favoring the home team. Live counts use Finished forecasts,
Awaiting results and Not scored; schedule denominators and repeated issuance counts
are in the audit disclosure. Rating differences use the result-based strength
rating’s own units, explicitly distinct from scoring points and win percentages.
News show-all appears only above six headlines and names the available count.

The compact mobile header keeps title and Refresh together; supporting copy remains
in the relevant destinations. The first game and custom result explain their win
chance as an approximate frequency, without promising an outcome. Rating context
offers a 100-unit / approximately 64–36 reference for the underlying Elo formula
before home court, explicitly separate from the full model's forecast.
Results-month names are readable dates. The freshness disclosure defines the
prior-date cutoff and same-provider standings check. Player cards link only to
provider-supplied ESPN player news when available, not an invented original article.
Guide explains unscored forecasts and avoids technical terminology in its opening.

Date limits are enforced by server validation, with the exact permitted range
beside the picker and in errors. The picker retains valid calendar dates outside
the permitted range so users can correct them. Comparisons name both the actual
input-through date and hypothetical target date. Guide explains repeated saves
with a plain example before a separate technical-audit disclosure. Players has a
league-news jump link and calendar-day report-age labels. Today exposes retrieval
time without hiding the result cutoff; full source timestamps remain available.

## Scoreboard visual extension

The cream/navy/rust palette now carries an editorial sports scoreboard: system
serif masthead/section headings, system sans controls and team labels, large tabular
probabilities, precise navy rules, flat warm surfaces and a two-column desktop slate.
Mobile uses one column and the same compact two-team scorecard. The filter sits
beside the heading on desktop and fills the mobile width. Full freshness evidence
follows the slate; fetched time, result cutoff and excluded inputs remain visible.

Each team has its own aligned row, explicit Home/Away label and full accessible
name. The favored row and its proportional bar segment use the stronger navy
regardless of home/away role. A substantial 12px split bar always accompanies actual
probability text. No visual values are generated when an estimate is unavailable.
Source abbreviations and six-hex colors only decorate small text badges. Missing or
malformed metadata falls back to H/A and a neutral stripe; it cannot block inference.
No team logos, paid assets or external fonts are introduced.

Per-game season counts and factor definitions live in the input disclosure. Context
factors are aligned label/value/unit rows with named-team interpretation, never
misleading common-scale bars. Compare shares this scorecard and puts its date-range
helper beneath an aligned control row. Players separates name, quoted status badge,
report age and attribution. General player-news comments are labeled as potentially
unrelated to availability. Guide uses the same editorial rules and reading scale,
with every existing metric, source, diagnostic and raw ledger disclosure preserved.

The stylesheet is consolidated into one set of base, component and responsive
rules. Forty-four-pixel targets, keyboard focus, unknown/error states, narrow-screen
resilience and reduced-motion support remain required. Offline server checks pass;
the coordinating chat owns the bounded desktop/mobile browser review.

Collapsed input details and Player reports share the scorecard footer row; opening
details expands them to full width. Essential role/status metadata is at least
12px at the default font size.

## Focused second appearance review

The slate presents available upcoming pregame estimates first, then every other
game in compact source-state rows. Each group is chronological. This is display
ordering only: eligibility, inference and ledger rules remain unchanged, with no
invented live scores. Compact unavailable rows retain full matchup names, time,
status, reason and player-report access without an empty probability area.

Player setup uses a shorter caveat and smaller section gaps. The expansion control
appears only above eight matching reports, labeled with its actual count. Compare's
date helper sits beneath its own field, while all control tops align. Compare reuses
source abbreviation/color metadata for chosen IDs from the current schedule only;
unknown identity omits redundant H/A boxes. Larger abbreviation type and a consistent
decorative source-color underline preserve readable navy text without unverified
colored-fill contrast. Full team names remain present.

Guide distinguishes its main title from section headings and shows the unchanged
held-out model/baseline percentages as a labeled numerical comparison with season,
sample and caution. The first league headline is larger; supporting headlines are
compact. Minor rules are lighter so navigation and scorecards retain emphasis.

The masthead includes a small authored inline SVG basketball seam mark in navy and
rust. It is decorative, hidden from assistive technology, non-focusable, and uses
no NBA/team logo or downloaded asset. Its mobile size is 1.4rem beside the title.
