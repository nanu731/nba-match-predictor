# NBA bet selection beyond raw model EV

Researched November 13, 2026. Research memo, not a betting-performance result or a change to the frozen experiment. Read alongside [underdog research](UNDERDOG_RESEARCH.md) and [its evaluation protocol](UPSET_PREGAME_PROTOCOL.md). No source reviewed establishes a profitable strategy for this application's forecasts.

## Recommendation

Treat the current `p × decimal odds − 1` calculation as **model-implied expected return**, not a validated recommendation. The smallest defensible next experiment is a separate, chronological calibration and market-blend comparison, followed by a locked selective-betting evaluation at genuinely available prices. “No qualifying bet” must be an ordinary outcome. A constrained blend is a modest candidate that can be rejected; the literature does not establish that blending always beats either constituent.

The current DARKO margin conversion uses a fixed logistic slope, `0.12971116848`, in `cloudflare/src/lineup.mjs`. That transformation produces a probability but does not, by itself, establish calibration for today's rotations, forecast horizon, or market-underdog subset. The team-score forecast and DARKO forecast should remain identifiable comparators; agreement between them is not independent confirmation.

## Current application audit and the Jazz example

Read-only code and production-API audit, November 13, 2026. These are dated observations, not permanent counts or a betting-performance study.

- The [moneyline implementation](../../cloudflare/src/moneyline.mjs) already calculates EV using the raw payout. Its limitation is confidence in the supplied probability and quote, not missing bookmaker-margin arithmetic.
- DARKO's sigmoid slope comes from 1,152 Team score-model development margins, rather than historical DARKO forecasts. It transfers a generic margin-to-win relationship. See [lineup.mjs](../../cloudflare/src/lineup.mjs) and [darko_scenario.R](../../scripts/darko_scenario.R).
- The November [Vegas endpoint](https://nbapredictions.happybuddha1008.workers.dev/api/vegas?month=2026-11), checked at 13:55:39 UTC, had 51 completed games, 40 completed DARKO forecasts and 30 comparable pregame DARKO/market pairs. None of those 30 pairs had either side below 15% DARKO win probability. That cannot establish longshot calibration.
- The three-book collector replaces its daily cache; it does not retain every price observation. Daily spread/total picks save selected numerical lines, but not their payout prices. Existing records therefore cannot establish all-book historical betting yield. See [moneyline-feed.mjs](../../cloudflare/src/moneyline-feed.mjs), [store.mjs](../../cloudflare/src/store.mjs), and [picks.mjs](../../cloudflare/src/picks.mjs).
- Existing [upset research](UPSET_PREGAME_REPORT.md) found that its simple market-plus-basketball-features challenger worsened win forecasts. Plausible basketball reasoning alone does not establish a mispriced bet.

At 13:54:54 UTC (8:54:54 a.m. New York time), the [moneyline endpoint](https://nbapredictions.happybuddha1008.workers.dev/api/moneylines) showed Utah at Houston with Utah's DARKO probability **12.413788%**, and **+900** at FanDuel, DraftKings and Caesars. The public comparison source was collected at 13:50:24.887 UTC; its underlying quote-update time was unknown. These were snapshots, not verified executable offers.

| Quantity | Calculation or meaning |
| --- | --- |
| Decimal odds | 10.00 |
| Break-even win chance | 10% |
| Model-implied return | 0.12413788 × 10 − 1 = +24.14% |
| Probability cushion | Only 2.414 percentage points above break-even |
| If true win chance were 9% | 0.09 × 10 − 1 = −10% |
| Chance of losing, if DARKO is right | 87.59% |

This is **high nominal EV with weak supporting evidence**, not mathematically low EV. Proposed classification: **Watch — longshot probability not yet validated**. Missing comparable observations do not prove the forecast wrong; they prevent presenting the advantage as established. Automatically selecting favorites would not fix this: a likely winner can still be overpriced.

## Primary evidence and its limits

**Probability evaluation — general theory.** Gneiting and Raftery explain strictly proper scoring rules: truthful predictive distributions optimize expected score. Logarithmic and quadratic/Brier scores therefore evaluate probabilities rather than only which team is favored. Their calibration-and-sharpness distinction matters: a constant base-rate prediction can be calibrated but uninformative. This supports scoring probabilities and checking calibration together; it does not prove betting profitability or prescribe an NBA calibration method. Their empirical example concerns weather. [Gneiting and Raftery (2007), author-hosted full paper](https://sites.stat.washington.edu/raftery/Research/PDF/Gneiting2007jasa.pdf).

**Calibration and betting — NBA empirical study.** Walsh and Joshi compare model selection using classwise calibration error versus winner accuracy. Earlier seasons are used for development and selection; a separate 2018–19 season supplies the betting simulation, using Westgate closing moneylines. The calibration-selected systems outperform their accuracy-selected counterparts in that experiment. Important limits: one betting season, a particular model/search pipeline, and a published simulation rather than this app's forecast archive. Their “ROI” is percentage change in initial bankroll, not profit divided by total stakes; those denominators must not be conflated. Their method also adds a probability-bin occupancy constraint because low calibration error alone can reward concentrated predictions. The evidence motivates probability-aware evaluation, not copying their returns or assuming calibration alone guarantees a profitable edge. [Walsh and Joshi, latest arXiv revision v4 (2024), sections 4, 8–9](https://arxiv.org/html/2303.06021v4).

**Combining market and history — soccer empirical study, not NBA evidence.** Egidi, Pauli and Torelli combine historical and bookmaker-derived scoring rates in a Bayesian model. Their Table 4 is a useful negative result: model Brier scores are worse than both bookmaker-derived alternatives in all four leagues reported. Their betting section's attractive quantities are *model-expected* profits; the authors explicitly distinguish expected profit from realized returns. Thus this paper motivates considering market information but does not demonstrate that a simple probability blend improves NBA moneyline forecasts or that reported positive expected profit is realized betting success. [Egidi, Pauli and Torelli (2018), author-hosted published paper, Table 4 and section 5](https://leoegidi.github.io/paper/combining_egidi.pdf).

**NBA market efficiency — older spread-market evidence.** Schnytzer and Weinberg study five seasons, 1999–2000 through 2003–04. Their explanatory regressions find information beyond the line, but their prospective-style simulations estimate from preceding observations and generally fail to produce profitable bets. Increasing disagreement filters does not produce consistent gains. The lesson is that explanatory fit, statistical market inefficiency, and executable profit are different claims. This is an older point-spread study, not modern moneyline or longshot calibration evidence. The university PDF timed out; the full text inspected was explicitly uploaded by author Adi Schnytzer. [Schnytzer and Weinberg, author-uploaded paper, section 4.4](https://www.researchgate.net/publication/24131329_Is_the_NBA_betting_market_efficient).

**Backtest selection — general financial methodology.** Bailey, Borwein, López de Prado and Zhu formalize how selecting among backtests can create apparent success. They stress that the number of attempted configurations matters and that a nominal holdout does not erase repeated researcher exposure. Their proposed combinatorial method is not a requirement for this small project and is not a replacement for respecting historical information time. The practical implication here is to log attempted weights and filters, limit the candidate set, and reserve genuinely new observations for confirmation. [Bailey et al., author-hosted manuscript (2015), subsequently published in the Journal of Computational Finance](https://www.davidhbailey.com/dhbpapers/backtest-prob.pdf).

## Why the biggest displayed EV can be fragile

The following is a direct mathematical derivation, not an empirical NBA finding. For decimal odds `d`, one unit staked returns net profit `d − 1` on a win and `−1` on a loss. Therefore:

- Expected net return is `p d − 1`; break-even probability is `1/d`.
- A probability error of `Δp` creates an expected-return error of `d Δp`.
- Conditional on known `p`, profit variance is `d² p(1 − p)`.

For a hypothetical bet at decimal odds 6, changing estimated probability from 20% to 16% changes implied EV from +20% to −4%. This is arithmetic, not a project result. Large payouts amplify probability-estimation errors, and sparse longshot observations make tail calibration difficult to assess. A large disagreement may represent useful information, but it may also expose a missing injury, stale quote, unsupported probability tail, or model error.

For paired home/away prices, proportional no-vig home probability is `(1/d_home) / ((1/d_home) + (1/d_away))`. This is a transparent normalization assumption, not the uniquely correct market probability. Use it as a benchmark; use the **actual offered decimal odds** for betting EV. A positive difference from the normalized probability need not clear the bookmaker's margin.

Neither an overall calibration statistic nor an interval around a bin's observed win rate certifies a particular game's probability. Selection can isolate the model's weakest region. Calibration checks should therefore include predeclared odds bands and the selected bets, with counts and uncertainty, while retaining the full eligible cohort.

## Spread and total probabilities

Squared-error regression targets a conditional mean; that does not determine the chance of exceeding a sportsbook line. [Gneiting, Making and Evaluating Point Forecasts](https://www.bundesbank.de/resource/blob/635562/7d3de0f3fc003e5b4864828143f268cf/mL/2012-06-01-eltville-11-gneiting-paper-data.pdf). Dmochowski derives bet selection from outcome quantiles, but its empirical evidence is NFL and its derivation excludes pushes; its numerical thresholds must not become NBA defaults. [Dmochowski (2023)](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0287601).

The following is payoff arithmetic. With decimal odds d and win/loss/push probabilities pW, pL, pP, expected net return per unit is:

**EV = (d − 1) pW − pL = d pW + pP − 1.**

A push contributes zero profit. Positive EV requires pW / (1 − pP) > 1/d, provided not every outcome pushes. At −110 with no pushes, break-even is 52.38%; this is arithmetic, not a discovered NBA selection threshold.

| Market | Required probability | Current output | Smallest extension to evaluate |
| --- | --- | --- | --- |
| Moneyline | Chance of winning, including applicable overtime | DARKO sigmoid probability | Logistic recalibration and constrained market blend |
| Spread | For home margin M and signed home handicap h: chance M+h is positive, zero or negative | DARKO expected margin | Distribution of earlier out-of-sample DARKO margin errors |
| Total | For total T and line L: chance T is above, equal to or below L | Team expected total | Distribution of earlier out-of-sample Team total errors |

Start the spread/total experiment with a pooled empirical residual distribution. It assumes errors carry across games; evaluate stability across forecast horizons, line ranges and rotation disruptions. If errors do not transfer, abstain in unsupported conditions or evaluate a conditional residual model. A parametric approximation is a separate candidate; changing distribution shape does not fix changing conditions. DARKO needs its own residuals: borrowing Team errors without validation would repeat the current probability-transfer problem.

For integer totals/margins, a continuous approximation must allocate probability to integer bins to calculate pushes. Half-point lines cannot push. Keep support coherent: overtime-inclusive NBA margins cannot be zero; any joint score simulation must obey integer-score and parity constraints. More simulations reduce numerical sampling noise, not errors in the fitted distribution. Simply shifting the current sigmoid by the handicap assumes an unvalidated spread distribution.

Store market period and settlement convention. Inspected DraftKings rules refund single-bet pushes and generally include basketball overtime, with named exceptions. These are jurisdiction-specific rules; compare matching contracts. [DraftKings Kansas rules, pages 6 and 47](https://boothillcasino.com/wp-content/uploads/2026/10/KS-DKE-House-Rules-v13.0-EN-CLEAN-9.2.26.pdf).

## Basketball checks without double counting

These are proposed diagnostics, not new fitted weights:

- **Moneyline:** check active players, minutes, replacements, venue and forecast time when the model strongly disagrees with the market. Disagreement can reveal a missing input as well as an opportunity.
- **Spread:** winning and covering differ. Test prediction errors in close games and large projected margins rather than assuming a high win chance means a high cover chance.
- **Total:** possessions and both teams' scoring efficiency matter. NBA pace means possessions per 48 minutes; overtime-inclusive totals require more than a pace number. Shooting variability and lineup disruption are candidates to explain error variation, not automatic adjustments. [NBA glossary](https://www.nba.com/stats/help/glossary).
- **Availability:** evaluate credible play/sit and minutes-limit scenarios through the existing rotation model. If the edge disappears in an unresolved scenario, mark Watch. Do not assign “questionable” an invented participation probability or deduct an injury already reflected in DARKO's rotation. Official reports change throughout game day, so retain publication and observation times. [NBA injury-report policy](https://official.nba.com/nba-injury-report-2026-27-season/).

Recent wins, head-to-head results, “must win,” public-betting percentages and reverse-line-movement stories receive no discretionary points. Any addition must demonstrate incremental value over the same-time market. Agreement among three books is not three independent confirmations of a bet.

## Smallest testable challenger

This section proposes a project design; its coefficients and thresholds have not been estimated or validated.

1. **Fix the information time.** Record an immutable row before tipoff: game ID, observation time, scheduled tipoff, bookmaker, both raw prices, model version, full-precision probabilities, and feature/report cutoffs. Use actual snapshots, not current DARKO ratings or later injury reports reconstructed as if available earlier. Exclude stale, live, missing, or mismatched quotes by a rule fixed before outcomes. A later closing price can be a separate benchmark, never an earlier input.
2. **Calibrate on earlier forecasts.** Fit a simple logistic recalibration of model log-odds using only earlier out-of-sample predictions and their resolved outcomes. Inspect intercept, slope, calibration counts and losses. Do not use fitted training predictions to claim calibration. Retain the uncalibrated forecast as a control.
3. **Fit one constrained blend.** Candidate home probability: `p_blend = (1 − w) p_market + w p_model_calibrated`, with `0 ≤ w ≤ 1`. Learn the single weight on earlier chronological validation predictions using log loss, not maximum betting return. The away probability is its complement. Keep `w = 0` and `w = 1` controls; no evidence yet justifies a fixed 50/50 split. Convex weighting limits extrapolation but does not guarantee calibration; check the final blended probabilities explicitly. Permit market-only to win.
4. **Freeze a selection rule separately.** Use offered-price EV after calibration/blending. Predeclare one conservative edge threshold and data-quality requirements; if historical precision cannot justify a threshold, collect paper forecasts instead of inventing one. Do not search dozens of odds caps, team filters, or disagreement cutoffs and report the best. A lower-EV rule is a possible later challenger under explicitly justified uncertainty assumptions. The true probability of an individual game is unobserved: an interval around that probability is model-dependent, unlike predictive intervals whose outcome coverage can be checked over games. An arbitrary haircut or play/sit sensitivity range is not a statistical confidence interval.

This design uses market shrinkage because the model must demonstrate incremental information before its strongest disagreements drive decisions. It makes a limited hypothesis testable without adding a new basketball model. As a constraint, the blend cannot represent an optimal probability outside its two inputs; upgrade only if chronological evidence shows that limit matters.

## Eligibility and abstention

Use a deterministic sequence before ranking any candidates. These are proposed research gates, not a validated betting strategy:

| Gate | Requirement | Result when unmet |
| --- | --- | --- |
| Comparable event | Same game, team orientation, full-game moneyline settlement, and pre-tip observation | Exclude with a mismatch or live-price reason. |
| Usable quote | Finite paired decimal prices greater than one, recorded bookmaker/source and observation time, within the predeclared age limit | Exclude as missing, invalid, or stale; never substitute a later quote. |
| Usable forecast | Versioned probability strictly between zero and one, recorded inputs/cutoffs, and supported model operation | Abstain with the missing-input or unsupported-operation reason. |
| Validated scope | The odds range and game/availability conditions fall within the locked evaluation's supported scope | Show research-only disagreement; do not extrapolate a bet recommendation. |
| Price clears rule | Calibrated/blended EV clears the previously locked threshold at the offered price | No qualifying bet. |
| Evidence ready | The selection policy has completed its declared confirmation evaluation | Until then, label any passing row a paper candidate, not a validated bet. |

The age limit, supported odds range, and edge threshold require predeclared values justified by available data; none is supplied by these papers. Record every gate failure and retain excluded-game counts. A known but unresolved rotation scenario should prompt abstention when the policy's qualifying edge disappears across plausible recorded scenarios; scenarios are sensitivity checks, not calibrated participation probabilities. Rank only eligible paper candidates by the declared rule, and allow an empty list.

## Evaluation that can reject the idea

Replay in date order: train/calibrate/select using earlier data, issue later predictions, resolve outcomes, then advance the cutoff. Every transformation, weight and selection threshold belongs inside the earlier fitting process. Keep the existing final test and model-selection artifact unchanged; previously examined games can support labelled exploration, not a newly untouched confirmation claim.

Compare raw model, calibrated model, same-time market, and constrained blend on identical eligible games. Use log loss as the primary forecast metric, Brier score and calibration as supporting measures, and report paired differences. Separate all-game forecasting from betting-policy evaluation. Market-only may have the best loss while a limited, predeclared subset has different economic behavior; neither aggregate score nor a few profitable bets proves the other claim.

For the betting evaluation, begin with equal paper stakes to isolate selection from bankroll sizing. Report total stakes, net profit, yield (`profit / stakes`), number and percentage of games selected, odds distribution, wins/losses, and maximum drawdown. If bankroll return is reported, label its denominator separately. Show uncertainty using a declared temporal block scheme, acknowledging dependence and small tail samples. Report periods and bands without selecting only successful ones. A later closing-price comparison is a diagnostic, not proof of profitability.

Predeclare the confirmation horizon and promotion criteria before new outcomes. Require credible evidence of incremental forecast quality, acceptable calibration/coverage, and betting results whose uncertainty does not hide economically important losses. Report an inconclusive result as inconclusive. A no-bet policy is a valid reference outcome when offered prices leave no demonstrated edge.

The recommended deliverable is an auditable paper-candidate layer with explicit abstention reasons, backed by chronological calibration and one constrained-blend experiment. Promote it to a betting recommendation only after new, locked evidence supports that claim; increasing the displayed EV or number of picks is not a success criterion.

## Visitor-facing decision and implementation order

Keep **most likely winner** distinct from **best supported price advantage**. Neither requires a bet every day.

| Proposed label | Meaning |
| --- | --- |
| Qualified candidate | The locked policy passed its evaluation and this exact price passes its evidence, input and value checks; the outcome remains uncertain. |
| Watch | A usable price comparison suggests model-implied value, but calibration support or a material rotation assumption remains unresolved. |
| Pass | No qualifying advantage, or a missing, stale, invalid or mismatched quote prevents selection. State the data reason; missing evidence is not proof of negative EV. |

Display book/line/odds, age, estimated probability, break-even probability, nominal return per 100 paper units, sensitivity, and one plain-language reason. Avoid an invented confidence score. When uncertainty analysis becomes defensible, rank qualified candidates by conservative estimated return. Until then, show nominal EV and sensitivity separately; an arbitrary haircut is not a statistical confidence bound. No minimum win probability or universal odds cap was established here.

Recommended order:

1. **Retain decision-time evidence.** Append records for every eligible game and skipped decision: model/version, forecasts and input times, all three books' paired prices, spread/total payout prices as well as lines, market/period and settlement. Use one predeclared pregame horizon and a deterministic missed-cutoff rule. Later closing prices belong in separate fields. Reuse existing storage patterns.
2. **Compare moneyline calibration.** Evaluate raw DARKO, recalibrated DARKO, market-only and one constrained blend chronologically. A historical Team study can exercise the pipeline but cannot certify DARKO. Previously inspected seasons remain development evidence.
3. **Evaluate spread/total distributions.** Use prior out-of-sample Team-total errors and newly retained DARKO-margin errors. Test probabilities at offered lines and discrete push handling before showing spread/total EV.
4. **Freeze and paper-test the policy.** Fix the selection rule, evaluation horizon and promotion criteria before new outcomes. Use equal paper stakes. Group records from the same game and respect temporal dependence; three books or multiple markets are not independent games. Report selection rate, calibration, realized yield and drawdown with uncertainty.
5. **Promote only with evidence.** Precision depends on odds, selected-bet count and dependence, so there is no universal sufficient sample count. An inconclusive result cannot promote itself after a convenient winning streak. Preserve the core forecasts and frozen historical evidence.

Closing-line value is a secondary diagnostic. Older NBA research reports that line movement improved spread forecasts, but not that every modern close equals truth. Record both price and line on the same contract; favorable closing comparisons do not replace calibration or realized returns. [Gandar et al. (1998), publisher abstract only](https://onlinelibrary.wiley.com/doi/abs/10.1111/0022-1082.155346).

Sizing is separate. Robust Kelly research considers uncertain probability distributions; it does not prescribe a universal fractional stake for this app. Fixed paper stakes isolate selection quality from bankroll sizing. [Sun and Boyd, Distributional Robust Kelly Gambling](https://web.stanford.edu/~boyd/papers/robust_kelly.html).

## Research scope and confidence

Used Matt Pocock's fresh-context research workflow, ECC's research structure, primary-source reading, and an independent local/live-data audit. Firecrawl/Exa were unavailable, so available web search/open tools supplied the research. Questions covered probability versus profit, longshot uncertainty, the three markets, basketball information timing, and chronological evaluation. Sources distinguish theory, NBA evidence, non-NBA evidence and proposals; the 1998 market study was accessible only as an abstract.

**High confidence:** payoff formulas, the implementation audit, and the need for same-time prices and outcome distributions. **Unproven:** which calibration/blend/distribution wins here, any profitable threshold, and future returns. Papers were inspected, not independently reproduced. No model training, live deployment, wager placement, new dependency or paid feed was performed for this research deliverable.
