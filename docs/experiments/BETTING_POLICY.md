# Prospective betting policy v1

Implemented November 13, 2026. This replaces the three forecast cards in Picks of
the Day with a separate moneyline paper policy. Existing forecast models, sealed
historical experiments and older daily selections are preserved. No bets are
placed. Spread and total selection awaits separately tested outcome distributions.

## Decision record

The existing five-minute refresh saves one record per regular-season game at the
first successful refresh between 60 and 55 minutes before scheduled tipoff. A
missed window becomes a pass, never a reconstructed pregame prediction. Missing
data at capture also means pass; later prices do not rewrite that record.

An eligible record requires current DARKO inputs without assumed-zero missing
minutes and paired home/away moneylines from at least two distinct books. Prices
must have been retrieved within ten minutes; an available source update time must
also be within ten minutes. Retrieval does not prove sportsbook executability.
The snapshot retains every eligible paired quote, forecast provenance, capture
time, policy version, selected price and reason. Saved eligible passes also train
the model, preventing training only on the bets it chose.

ESPN final scores settle records, including overtime. Canceled, postponed or
date-moved games are void. A winning one-unit selection earns decimal odds minus
one; a loss costs one unit. Voids have zero profit and are excluded from yield's
stake denominator. Historical predictions and payouts never change on retraining.

## Small calibration model

For each book, convert both American prices to implied probabilities and divide
home probability by the sum to remove the margin proportionally. Let `q` be the
mean of these paired home probabilities, and `r` the saved DARKO home probability:

```
logit(p) = logit(q) + a + b * (logit(r) - logit(q))
```

`a` learns a general home-probability correction. `b`, constrained to zero through
one, learns how far to move from consensus toward DARKO. Minimize summed binary
log loss plus `10 * (a² + b²) / 2`; shrinking toward zero favors the market when
the evidence is weak. A two-variable Newton solver fits this without dependencies.

Every UTC Monday, fit only saved games whose results were observed strictly before
that week's cutoff. Require 200 unique eligible games, including 40 home wins and
40 home losses. Training uses the current July-to-June season and resets in July;
archives remain intact. Weekly fits queue candidates without changing a running
trial. Nonconvergence or a failed refresh preserves the prior policy.

## Selection and promotion

- Start with a market-only baseline that always passes.
- A trained candidate requires at least 30 earlier games in the current game's
  fixed 20-percentage-point market-probability band. This is coverage, not a
  confidence interval or evidence of local calibration.
- Compare each side's probability with each actual offered payout. Require decimal
  odds from 1.20 through 5.00 and estimated net return `p * decimal_odds - 1` of
  at least 3%. Choose at most one side/book per game, with the highest qualifying
  return. Alphabetical book order resolves exact ties.
- Each selection risks one paper unit. The minimum qualifying decimal price is
  `1.03 / p`. No bankroll allocation, exposure optimization or real fills are claimed.
- Freeze both incumbent and candidate for 28 days of new decisions, followed by
  48 hours for settlement. Compare the same eligible games and their original prices.
- At the fixed review, require at least 100 comparable games and 20 candidate
  selections. Candidate log loss must beat the incumbent and be no worse than
  consensus. Its paper profit must exceed both zero and the incumbent's profit.
- Otherwise retain the incumbent, including when games are unresolved at the
  fixed endpoint. Do not extend trials until they look successful. The next queued
  weekly candidate can begin a new prospective trial.

These sample sizes, odds limits, ridge penalty and 3% buffer are locked engineering
defaults, not empirically established optimal settings. Unlike the broader research
roadmap, v1 does not implement bootstrap lower bounds, a closing-line benchmark or
spread/total distributions. The prospective gates reduce opportunistic tuning but
do not correct for repeated trials or establish statistical significance. A promoted
policy remains experimental; paper profit at observed prices is not realized profit.

## Operation and recovery

`src/betting-model.mjs` owns fitting, selection and trial evaluation.
`src/betting.mjs` owns immutable decisions, settlement, weekly state and read-only
`/api/betting`. The existing schedule and result jobs call the refresh. Settlement,
training and capture failures are isolated; health records expose delayed updates.
Public requests cannot train or write decisions. The separate raw DARKO comparison
below the policy is arithmetic, not a policy recommendation.

Migration `0002_betting.sql` adds four tables and two indices; it changes no existing
forecast tables. Apply it before deploying the new code. A code rollback can leave
these additive tables intact. Do not delete the ledger or backfill missed decisions.

Tests cover chronological cutoffs, stale/missing quotes, strict settlement timing,
fixed trial boundaries, profit arithmetic, no-selection behavior, immutable writes,
failure isolation, season reset and read-only access. Browser fixtures check dates,
paper results, raw-comparison separation, failures and mobile/light/dark layouts;
synthetic fixture performance is never presented as model evidence.
