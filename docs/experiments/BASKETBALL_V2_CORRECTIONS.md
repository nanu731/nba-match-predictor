# Post-study corrections and delivery index

The fixed experiment at `a4d4b41` retained the original win and score models.
Its source, configuration, normalized inputs, predictions, model artifact and
assessment remain sealed. This document distinguishes that historical evidence
from subsequent application repairs. No correction authorizes a new promotion,
changes fitted weights, or converts examined seasons into an untouched test.

## Interpret the saved evidence precisely

- `data/basketball_v2_benchmark.json` uses `injury.*.matched_n` for **eligible**
  control/add-on pairs: 221. Only 163 pairs issued both forecasts; 58 were withheld
  because first-window training had 198 games against the fixed 200 minimum.
  Use issued counts for evaluated losses. The JSON retains its original schema.
- Feature dictionaries and source headers describe their pre-fit workstream
  state. Final decisions and coverage are in `docs/experiments/BASKETBALL_V2_RESULTS.md`; a
  dictionary's historical "unfitted" wording does not mean the comparison was
  never executed or that a new model was promoted.
- The tested three-point interaction is the uncentered product of a team's
  earlier three-attempt share and its opponent's earlier allowed three-point
  accuracy, followed by the declared training transform. It is **not** a centered
  attempt-allowance interaction. The earlier research suggestion is a distinct,
  untested alternative. Neither estimates contest quality or causal defense.
- The sealed benchmark driver's report template has an unconditional refit
  sentence. Its actual refit loop skips retained references. The delivered results
  document corrects this: no V2 weights were refitted. The driver normally reuses
  sealed evidence and must not be rerun to silently rewrite this examined study.

## Replacement-allocation finding

Independent experts reproduced a false infeasibility in the archived sequential
G/F/C allocator, in both the V2 injury experiment and the earlier conditional
rotation calculator. A flexible role can consume capacity needed by a later
restricted role. For example, Out G and C players with eight minutes each,
available G-C and G players with forty each, and three F players with forty-eight
each have a feasible conserved rotation. The G-first heuristic can reject it.
Changing that method can change historical injury eligibility, so the archived
injury rows and all failed promotion gates remain untouched. No injury weights
are active. The original study cannot establish the performance of a corrected
allocation method.

`R/rotation_allocation.R` now exposes the separately named
`project_rotation_joint()` conditional adapter and joint-capacity solver. It
starts with the earlier proportional-minute preference and uses residual
maximum-flow rerouting to satisfy overlapping roles jointly when feasible.
Canonical player-ID order breaks ties; feasibility no longer depends on the
order of absences. Both reviewers' counterexamples, row permutations, true
infeasibility, minute/cap conservation and source/uncertainty guards are tested.
It reuses the unchanged fitted association coefficients. This
is an allocation correction, not a validated participation, rotation or player-
impact forecast. Unlisted/uncertain teammates, dated membership, defensive
value and usage changes remain unresolved basketball assumptions.

## Prospective evaluation boundary

The old ledger preserves actual probability issuances. Its pipeline coverage
identity can differ between withheld and issued observations, and scores were
nested under win records. Those records must remain visible without silently
reconstructing missing observations. A separate fixed collection starts only at
its actual durable lock, with stable deployment identity and independently
recorded targets/horizons. It must not backfill this interval or count later
successful forecasts in place of withheld members of the first 1,000 fixtures.
The original historical metrics and small existing live sample do not become a
completed new prospective study.

`R/prospective.R` implements this separate collector with durable locks, immutable
fixture ranks and first issuance per target/horizon. Atomic writes preserve actual
model/tier/source lineage and rejected-attempt reasons. A cold session can resume
the unique existing protocol lock during an artifact outage; ambiguity is refused.
Missing/changed artifacts cannot issue forecasts. The pure evaluator reports
primary versus outside-cohort membership, observed/never-observed horizons,
issued/withheld/pending/excluded/resolved counts and independent score errors.
Tests use temporary databases and isolated clocks, including the full verifier's
local test environments. Cosmetic UI provenance does not reset cohort membership.

## Independent review record

Five fresh AI experts independently chose their own weighted criteria at the same
immutable revision `a4d4b41`. Original scores were **89, 91, 90, 87, 89**, averaging
**89.2/100**. Their original reports are retained in `reviews/basketball-v2/basketball-v2-expert-1.md`
through `reviews/basketball-v2/basketball-v2-expert-5.md`. A challenged finding or subsequent
repair must be recorded as an explicit addendum rather than overwriting those
scores. Reviews assess the artifact, not future predictive accuracy; the review
threshold was not supplied in the review prompts.
The repository plan itself contains the user's threshold and was available to
reviewers; this is independent contextual AI review, not blinded scoring.

Expert 4 subsequently withdrew its unnamed-vector coverage finding after
reproducing the exact caller: it preserves the required names. The original
report remains, followed by the expert's correction and revised **90/100** for
the same revision. The corrected five-review average is **89.8/100**. No source
change was made for that invalid finding. The independently reproduced stable-
denominator and joint-allocation findings still require the separate repairs.

Those repairs were subsequently committed and verified at `8e6a7ac`. Using the
same original rubrics, the five agents reassessed it at **93, 94, 93, 95 and 91**,
averaging **93.2/100**. All five exceeded 90. See
`reviews/basketball-v2/basketball-v2-review-summary.md` for the complete score progression and
links to their unchanged initial reviews and dated addenda. The frozen historical
experiment and active model weights were not altered to obtain these grades.
