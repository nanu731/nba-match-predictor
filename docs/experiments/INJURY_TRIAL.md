# Injury adjustment trial

The November 5, 2026 council selected an in-house rating times replacement minutes
as the first challenger. This separate exploratory trial uses the existing official-derived
report snapshots and player boxes. The previous studies and live model stay intact.

- Audit all 2023–24 and 2024–25 regular-season games first, excluding the NBA Cup
  championship. Use report editions dated at or before 120 minutes to tipoff,
  the last five indexed same-season team boxes on earlier dates, strict name/team
  identity matches, and the corrected 240-minute joint allocator. Earlier boxes
  are a roster proxy. Report edition times are retrospective, and first-observed
  publication times are unavailable.
- Compare the team-only baseline with four signed home-minus-away inputs on the
  same fixtures: prior minutes lost, prior shot/turnover usage lost, replacement
  scoring-rate change, and replacement game-level ridge impact change. Verified
  Outs lose minutes. Other statuses retain their reference role in this conditional
  replay. Use fallback if required inputs are missing or an allocation is infeasible.
- Refit the existing ridge logistic and OLS specifications on earlier dates for each
  block. Build 2023–24 calibration rows with expanding monthly fits. Test on the
  three original 2024–25 validation windows. Player ridge uses the existing fixed
  penalty of 100, fitted on earlier games only. Each add-on has one nonnegative
  slope and no new intercept on top of the team-only log odds or margin. Fit these
  slopes only on already scored earlier blocks, with at least 30 eligible rows for
  a diagnostic fit. Use zero-delta identity, and hold the predicted total fixed.
- Assess paired log loss and margin MAE, Brier score, per-team score MAE, and all-game
  fallback. Resample calendar weeks 500 times with seed 104. The original coverage
  floors still apply to any promotion discussion: 300 issued pairs and 200 eligible
  training rows in each window. Win needs at least 0.002 lower log loss and score
  at least 0.10 points/team lower MAE with paired 95% upper error differences below
  zero, and no fold regression over 0.01 log loss or 0.5 points/team. The margin
  must also improve on average for a score change. A fresh prospective trial with
  real first-observation timestamps remains required before public use.
- Exclude 2025–26 from this run. DARKO and Expected EPM lack a verified free reusable
  point-in-time dataset. A licensed daily BPM or LEBRON feed and a validated
  possession-level model are outside this comparison.

The trial script writes local results for review. Candidate forecasts are research
outputs with separate provenance and never enter the public Archive.

## Roster integrity correction

An audit of the first run exposed a 2025-02-20 fixture with two traded players
present in both teams' prior-five rotations. The corrected trial withholds a
rotation when a positive-minute player's latest earlier box identifies them
with another team. This source-only rule applies to all windows and every
candidate. The original comparison was exploratory and this correction is
not a fresh test. Earlier box membership remains a proxy for a dated roster.
