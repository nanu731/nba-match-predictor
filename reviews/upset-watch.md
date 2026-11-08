# Upset Watch local draft: independent AI reviews

Reviewed November 7, 2026, against the local draft based on `940d50b`.
Three fresh agents independently inspected the implementation using their own
rubrics. These are AI artifact assessments, not human professional credentials,
user-study results or estimates of predictive accuracy. No score was fabricated
or substituted for a future forecasting test.

## Scores and feedback retained

| Specialty | Original | Intermediate | Final |
| --- | ---: | ---: | ---: |
| Basketball forecasting/statistical methodology | 88 | — | 97 |
| Forecasting data and algorithm reliability | 87 | 94 | 98 |
| Basketball communication and sports-web usability | 78 | — | 93 |
| Mean | 84.3 | — | **96.0** |

The reviewers were asked for strict independent grades and concrete corrections,
not to reach a target number. Re-reviews used each reviewer's original rubric.

### Methodology: 88 → 97

Original rubric: underdog definition/probability orientation 20; temporal integrity
and provenance 25; cohort and coverage 20; matched evaluation and claims 25;
verification/auditability 10. Final allocations: **20 / 25 / 19 / 24 / 9**.

Confirmed strengths: fixed market underdog, correct home/away conversion,
first-write-wins forecasts, separate matched Team subset, proper probability
scores and no unsupported edge claim.

Requested corrections: require genuine DARKO acquisition metadata rather than a
fallback observation time; distinguish study coverage from historical/ineligible
games; enforce the locked season endpoint. All were independently verified as
fixed. The reviewer ran 19 targeted tests and independently reproduced the prior
acquisition failure and subsequent rejection. The remaining documentation start
definition was also corrected after review. Browser access from this reviewer
was unavailable; no browser verification is attributed to this review.

Remaining deductions: descriptive market bands do not fully assess DARKO-specific
calibration; paired uncertainty remains future work before superiority claims;
informative missingness can limit generalization.

### Reliability: 87 → 94 → 98

Original rubric: atomic issuance/database-clock enforcement 25; provenance 25;
schedule identity/cohort coverage 20; probability orientation/evaluation 15;
outage handling/isolation/verification 15. Final allocations: **25 / 24 / 20 / 15 / 14**.

Confirmed corrections: require raw acquisition times; expire previews at their
earliest input deadline; merge enrollment observations atomically. The second
review caught a new recovery case: an incomplete `observed_games` row could hide
an existing valid capture when the schedule disappeared. Scope metadata now
recovers only from an exactly matching enrollment, with tests for identity/time
mismatches and existing conflicting scope. Available DARKO source hashes are
retained. The reviewer independently ran **108/108 passing tests**, inspected
the recovery fix and observed the real local preview. No unresolved P1/P2 finding
remained.

Remaining deductions: snapshots do not retain every input needed for fully
independent reconstruction; local checks cannot establish sustained production
refresh/storage reliability.

### Fan comprehension/usability: 78 → 93

Original rubric: probability/model comprehension 25; evidence integrity 25;
ranking/discovery/context 20; mobile/keyboard/refresh usability 20;
validation/failure handling 10. Final allocations: **24 / 24 / 18 / 18 / 9**.

All five original findings were verified as addressed: redraws preserve focus,
open cards and scroll position; mobile sorting occupies a full row; model types
and percentage points are explained; missing Team probabilities expose their
reason; searching a displayed date works. Independent connected-browser checks
covered real previews, keyboard tabs and a simulated refresh failure. Populated
synthetic QA was browser-only and never entered the database. The reviewer ran
**19/19 targeted tests**; a separate scripted Chrome launch was blocked by its
process permissions, so it used the connected browser instead.

The remaining P3 was a slightly clipped ranking label at 320px. The recommended
shorter label, “DARKO − market, highest first,” was applied after the final grade;
the recorded 93 was not inflated for that copy fix. The reviewer found no
material blocker to a local user preview.

## Coordinator verification

- Full automated suite: **108/108 passed** after the recovery/source-hash changes.
- Focused browser-only regression passed: matched counts, missing reasons,
  displayed-date search, focus/open-state preservation, refresh failure, mobile
  width/overflow, earliest preview expiry and keyboard tab navigation.
- Real public schedule data and a newly downloaded DARKO CSV through November 6
  populated local previews through the existing preparation/validation path.
  Five of six then-pregame matchups prepared; the rejected matchup stayed
  unavailable. Nothing was fabricated to fill that coverage gap.
- Production database copying was unavailable because Cloudflare returned an
  account authorization error. The local draft instead used free public data;
  no production write, deployment or Git push was attempted.
- Build uses the existing dry-run check. The project has no separate configured
  type-checker/linter; syntax checks and diff review apply. Coverage percentages
  and assistive-device testing are not claimed.

The local study database is separate from production. Historical results and
browser fixtures are not prospective Upset Watch performance. User approval of
the preview is still required before push/publication.

## November 8 research integration

The later research-informed revision adds optional frozen recent-form and Sleeper
medical-Out context, separate win/close-loss/other-loss outcomes, unknown-overtime
handling and a separately labelled research-price subset. It adds no coefficients
or probability bonuses. The original scores above apply to the earlier draft;
this revision was independently reviewed without assigning a new numerical grade.

That review found optional context could expire during persistence and block a
valid forecast. A single guarded retry now omits unverifiable/expired optional
evidence while preserving all core source/window/identity checks. Live previews
expire optional fields separately; saved as-of evidence remains immutable.
The independent re-review found no remaining material findings and passed 29
targeted tests plus independent staggered-expiry checks. Its earlier differential
checks matched 360 old/new injury-overlay outputs and 42 outcome cases.

Coordinator checks: 125 automated tests passed; the focused desktop/mobile browser
check passed for outcome browsing, unchanged overall totals, evidence orientation,
legacy missing context, focus/open-state preservation, failed refresh, expiry and
keyboard tabs. Browser fixtures never enter the database. Five of seven November
8 matchups prepared from sourced DARKO inputs; two source/roster mismatches stayed
unavailable. Source dates remain visible. No new forecasting advantage, close-loss
probability, dependency, production publication or frozen-model change is claimed.
