# Upset Watch v1: descriptive, prospective comparison

Prepared November 7, 2026. Local draft; production collection begins only after
the user approves publication. Protocol identifier: `upset-watch-v1`.

## Purpose and limits

Help a fan compare market underdogs using unchanged Team and DARKO forecasts.
This is a descriptive layer, not a fitted upset classifier, ensemble, betting
system, or demonstrated improvement. See the [research review](../research/UNDERDOG_RESEARCH.md).
The historical final test, model artifacts and selection remain unchanged.

Default ordering is closest market matchups. Optional ordering uses highest
DARKO underdog probability or highest signed DARKO-minus-market difference.
All eligible comparisons remain accessible; search, sorting and display filters
never select the evaluation cohort. No top-N list or ranking superiority is
claimed. An underdog with a 40% chance is still more likely to lose.

## Cohort and capture contract

- NBA regular-season games only, excluding the Cup final. Enroll scheduled games,
  including games whose prices or forecasts are unavailable. The normal schedule
  refresh and forecast paths perform collection; reading the page cannot enroll
  or issue a forecast. No additional external polling is introduced.
- Atomically record the collection start in each database. Study coverage includes
  regular-season games through April 11, 2027 whose collection window has not
  already ended at that start, including later games missed during an outage.
  Older, ineligible and pre-collection games are labelled outside the study and
  do not enter its coverage denominator. A future season needs a new protocol.
- Target one hour before scheduled tipoff. Accept the first valid database save
  from 60 through 50 minutes before tipoff, inclusive. These are operational
  tolerances for the five-minute refresh, not validated optimal prediction times.
  Actual issuance times remain available; the study does not claim an exact
  fixed 60-minute horizon. Missed windows are missing, never backfilled.
- Before that window, fresh inputs may generate an explicitly unscored preview.
  A preview can change underdog identity; an accepted saved record cannot.
- Use DraftKings paired full-game moneylines, including overtime, as parsed from
  ESPN. Do not mix bookmakers, sides, games or markets. Unsupported/missing prices
  stay unavailable. FanDuel fallback and closing prices in Vegas are not inputs
  to this protocol.
- Schedule/market retrieval must be no more than ten minutes old. Exact quote time
  is unavailable, so retrieval freshness does not establish a fresh executable
  price. Preserve this limitation with each record. Neither current closing odds
  nor subsequently retrieved prices replace the saved pair.
- Convert American odds to implied probabilities, then normalize both sides by
  their sum. Fix the underdog from the lower normalized probability. Exactly tied
  markets have no underdog and cannot qualify. Proportional normalization estimates
  market probabilities; it does not recover known true probabilities.
- Require valid, timely DARKO inputs using the existing model's checks. Preserve
  ratings acquisition, rating/rotation as-of times and retrieval times. The original
  Team forecast is included only with verified current state/result timestamps;
  otherwise save it as unavailable. Do not manufacture missing input times.
- Keep the original Team probability separate from the Today page's optional
  injury-adjusted Team forecast. No new injury, rest, matchup or home-court bonus
  is applied. Context notes describe existing inputs, not independent evidence.

## Integrity and outcomes

Use atomic first-write-wins records in the existing database cache, under a
dedicated prefix. These records are durable study evidence, not an expiring
response cache. Do not apply cache cleanup or generic upserts to snapshot keys.
Preserve game/team IDs, scheduled tipoff, raw prices and book, source URL,
retrieval/issuance times, probabilities, model identities/artifact hashes, input
times and fixed underdog orientation. Recheck the actual database clock and
source validity at persistence so work crossing the window cannot qualify.

Enrollment and unsuccessful capture reasons are separate from immutable snapshots.
Keep prior snapshots when tipoff changes; require a new qualifying issuance for
the new schedule. Canceled/postponed games and identity/time mismatches do not
grade a former issuance. Completed games without an eligible capture remain
visible as missing evidence. Existing historical games are not retroactively
enrolled as prospective successes.

Use ESPN final full-game scores, including overtime, through the existing results
path. Join results by game and verified team/tipoff identity; attach them separately
from predictions. Winner outcome is one for the saved underdog winning, zero for
losing. Tied or unconfirmed finals are not scored. Display-only score rounding
does not enter this evaluation.

## Evaluation fixed before production collection

The collection runs from the database-recorded first observation of an active
future regular-season game through the end of the 2026–27 regular season, even
when that first observation cannot issue a valid forecast. November 6 historical comparisons and local
test fixtures are not prospective evidence. No claim of full-season coverage is
made when observation starts later or feeds fail.

Primary descriptive measure: average log loss. Supporting measures: Brier error,
actual wins, sum of expected wins, and sample/coverage counts. Numerical log loss
clips endpoints at `1e-15` solely to avoid infinite display values. Score DARKO
and the market on the identical set of completed valid saved comparisons.
Compare the Team model only on its available subset, against market probabilities
on that exact same subset. Missing Team forecasts cannot silently change DARKO's
cohort. Previews, retrospective rebuilds, missed windows and superseded issuances
never enter results.

Calibration groups are fixed by saved market underdog chance: below 20%,
20–under 30%, 30–under 40%, and 40–under 50%. Report group counts, actual win rate
and mean market/DARKO probabilities. These are descriptive averages, not a fitted
calibration correction or proof that the model is better. UI filters do not
change these aggregates.

The draft does not provide uncertainty intervals, statistical superiority tests,
profit estimates or automatic promotion. Before any superiority claim, specify
paired temporal-block uncertainty analysis, sensitivity to block length, minimum
practical improvement and coverage/calibration safeguards. Repeated teams,
unequal capture times and informative missingness limit precision. Do not pick
an endpoint after observing favorable results. Any fitted challenger or promoted
probability adjustment requires a separately versioned, locked experiment with
new prospective confirmation; already examined seasons are exploratory only.

## Draft acceptance

Verify capture timing, input provenance, probability orientation, favorite flips,
immutable records, missing coverage, schedule revisions and closing-price isolation.
Check keyboard navigation, mobile layout, preview expiration, failed-refresh
behavior and matched evaluation. Three independent AI reviewers choose their own
rubrics; their scores assess this artifact, not actual forecast skill or human
professional endorsement. Record real scores and unresolved limitations.

No push or deployment before the user sees this working local draft.

## Research integration amendment — November 8, 2026

The [five-season study](../research/UPSET_PREGAME_REPORT.md) did not establish
additional predictive information beyond the market for the tested proxies. Its
simple venue/rest/form add-on worsened chronological win log loss. Consequently,
this amendment adds context and descriptive evaluation, with no new probability
adjustment, model selection, bonus, ranking rule or close-loss probability.

New captures include optional `pregame-context-v1` evidence:

- **Recent form:** each team's average margin across its previous 5–10 current-
  season games, using the verified current state and strictly earlier dates.
  Unknown, stale, insufficient or same/future-date history remains unavailable.
- **Observed medical Out reports:** the existing Sleeper filtering is shared with
  the Today overlay, preserving its behavior. Keep only identified, nonconflicting
  recent medical Out observations. Save counts, names, news update times and
  retrieval time, with roster coverage explicitly unknown and game-specific
  report publication time null. Zero observed reports is not proof of health.
  Counts are not player value, expected minutes or a new prediction input.

Available optional context joins the actual SQL source-time and expiry guards.
Missing optional context does not block an otherwise eligible comparison. These
fields are saved once with the forecast and never refreshed on a past record.
If optional evidence expires or cannot be verified during the save, one guarded
retry omits that context while retaining every forecast/source/window check. An
expired optional field in a live preview becomes unavailable independently of
valid model probabilities. Saved as-of evidence does not expire retrospectively.
Older records without them display missing context rather than today's reports.
The source differs from the study's transformed NBA injury-report counts at a
two-hour cutoff; its correlation cannot be transferred as a validated Sleeper
coefficient. Existing Team and DARKO probabilities remain unchanged.

Completed saved games now have separate descriptive outcomes: any underdog win;
a loss by five points or fewer or any overtime loss; and other losses. A close
loss is never a successful upset. Carry ESPN's verified final period/overtime
metadata alongside scores. If a loss exceeds five points and overtime cannot be
verified, retain it as an unclassified loss. It still contributes to the original
binary win score, but is not guessed into the other-loss group. Results and
overtime are outcome labels only, never pregame inputs. No win/close-loss groups
are used to select a favorable evaluation cohort.

All-under-50% eligibility and the original 60–50 minute capture remain unchanged.
Show a secondary, explicitly identified subset matching the study's +120-or-
at-most-45% price definition at our own saved cutoff. Its market/DARKO comparison
uses identical games. It is not the study's later-closing-price cohort. Primary
results continue to include all valid saved comparisons, independent of display
filters. Research figures do not become prospective website results.

This outcome/evidence amendment is recorded before production publication. Local
pre-existing captures remain immutable; their newly displayed outcome categories
are descriptive, not a newly untouched statistical test. Historical research
results and prior reviewer grades are not validation of the added evidence cards.
