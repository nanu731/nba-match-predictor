# How the predictor works

Verified against the original artifacts and separate basketball V2 comparison on
November 5, 2026. The active win and score algorithms remain those below. V2
implemented and compared efficiency/pace, Four Factors, workload, player history,
style interactions and timestamped injury/replacement proxies, but no challenger
qualified: the shared development sample was 497 games against a predeclared
500-game minimum, and injury coverage also failed its separate gate. We kept
the rules and original forecasts. [The full results](../experiments/BASKETBALL_V2_RESULTS.md)
distinguish matched comparisons, missing data and retrospective limitations.

The score specification now also has a separately labelled reconstructed
2025–26 assessment: 9.573 points mean absolute error per team over 1,151 eligible
games, with 79 games withheld. It remains an experimental average, without an
independent confirmation or validated score range. Historical availability
coverage is not evidence that injury adjustments improve forecasts; none is active.

| Question | Algorithm | Status |
| --- | --- | --- |
| Which team is more likely to win? | Ridge logistic regression with five inputs, including an Elo-style team-rating difference | Running pregame model |
| What final points should we expect? | Ordinary least-squares regressions for combined total and home-minus-away margin | Fitted experimental preview |
| How wide is the range of plausible scores? | A separately validated error distribution; paired residual resampling is one candidate | Not implemented or validated |
| What if the reported absences hold, and teammates replace those minutes? | Separate ridge game-level player-minute association plus role-based minutes allocation | Experimental conditional calculator; does not change win/score models |
| How do chances change during a game? | No algorithm selected or implemented | Shelved at the user's request |

The post-study conditional calculator now allocates all vacated role-compatible
minutes jointly, with 48-minute caps and 240-minute conservation. It preserves
the earlier fitted association coefficients and does not change either active
predictor. The archived injury experiment used the earlier sequential allocator;
its evidence has not been regenerated with the corrected method.

New prospective collection uses stable deployment identity and independent win
and score records at early/final120 horizons. The first 1,000 observed scope
fixtures retain their ranks even when a forecast is withheld or a game is later
excluded. It starts at its real runtime lock; old records are not backfilled.
Score errors, probability losses and counts remain separate. No completed new
cohort or future accuracy is claimed.

## The current win predictor: ridge logistic regression

Logistic regression learns a weighted combination of inputs and converts it to
a number between zero and one. Here its target is whether the home team won:
1 for a home win and 0 for an away win. A 60% estimate means the model assigns
that side a 0.60 chance; it does not identify a certain winner or a six-point margin.
Whether forecasts near 60% actually win that often is a calibration question
that must be measured across many forecasts.

The model has five inputs:

| Input | What it means in this implementation |
| --- | --- |
| Home court | 1 for the normal home venue; 0 for a known neutral venue |
| Rating difference | Home minus away Elo-style rating, reflecting earlier wins/losses and opponent strength |
| Recent-margin difference | Difference between teams' mean points scored minus points conceded over their previous ten completed games this season; fewer available games use the available history |
| Rest difference | Difference in calendar days since each team's last completed game, capped at seven; initial unknown rest is set to seven |
| Back-to-back difference | Whether the home team played the previous day, minus whether the away team did |

These use completed regular-season games on strictly earlier New York game dates.
All games on a date receive inputs before any result from that date updates the
ratings. A prior-date historical replay is not proof of literal midnight data
availability: original arrival/completion timestamps are unavailable.

The deployed code first divides rating differences by 400, margins by 15 and
rest by seven, then scales each input by a training-derived root-mean-square
value. This puts differently sized inputs on comparable scales for the penalty.
Expressed back in the original display units, its saved fitted equation is
approximately:

```text
z = 0.231602 × home court
  + 0.005025918 × rating difference
  + 0.029631332 × recent-margin difference
  + 0.021262923 × rest-day difference
  − 0.204866352 × back-to-back difference

home win probability = 1 / (1 + exp(−z))
away win probability = 1 − home win probability
```

The weights above are fitted values, not proposed settings or claims of causation.
There is no extra intercept. The probability conversion is an S-shaped curve:
positive combined evidence favors home, negative evidence favors away, and zero
gives 50%. A coefficient changes the combined evidence, not a fixed number of
percentage points; the probability change depends on the starting probability.
Rest and back-to-back inputs overlap, so inspect their combined contribution.
Raw coefficient size alone is not a ranking of feature importance.

During fitting, **log loss** penalizes incorrect probability forecasts, especially
confident mistakes. **Ridge regularization** adds a penalty for large coefficients,
helping resist fitting noise. The fixed penalty is 0.005 on the four team-difference
inputs; the home-court coefficient is unpenalized. This does not eliminate overfitting.
Base R's BFGS numerical optimizer finds the coefficients; BFGS is the fitting
procedure, not another prediction model.

Each game also appears from the reversed perspective during training, with input
signs and outcome reversed. This enforces consistent treatment of the two sides;
it does not create independent extra games. Prediction also reconciles the two
perspectives and bounds probabilities away from exactly zero and one.

More recent seasons receive more fitting weight: each earlier season has half
the weight of the next. The deployed coefficients were fitted through April 12,
2026 and remain fixed between evaluated releases. New earlier-date results update
the inputs, not the learned coefficients.

## The Elo-style rating is one input

Teams start at 1,500. After a completed game, each team's rating changes according
to the difference between the observed win/loss and its rating-based expected
result. The update factor is 20: an unexpected win moves the rating more than an
expected win. The rating update includes a fixed 65-rating-unit home advantage,
suppressed at neutral venues. Between seasons, half of each team's deviation
from 1,500 is retained. Recent scoring margins reset each season.

Those settings build the rating history. The final displayed forecast comes from
the logistic equation above, which combines rating with the other four inputs.
The 65-unit rating-update rule is not the fitted logistic home-court coefficient.

Bradley–Terry, random forest, boosted trees, a small neural network and a fixed
logistic/boosted-tree blend were candidates in the original comparison. They are
not voting together in the running predictor. The selected model is logistic.

## Why it was selected, and what the evidence means

The frozen comparison used 3,690 games across three regular seasons. Training
started with 2023–24; three expanding 2024–25 validation windows compared the
same seven candidate methods. Selection preferred the simplest candidate within
one paired date-bootstrap standard error of the best validation log loss.
Logistic regression met that rule. This supports a restrained choice under that
experiment, not universal superiority over other algorithms.

The original final 2025–26 test contained 1,230 games:

| Measure | Selected logistic | Constant home-win baseline |
| --- | ---: | ---: |
| Log loss; lower is better | 0.598 | 0.687 |
| Brier probability error; lower is better | 0.206 | 0.247 |
| Favored-team accuracy | 68.3% | 55.4% |

These are retrospective results. After evaluation, only the selected specification
was refitted on all three seasons for deployment. Its current fitted coefficients
are not the coefficients that originally generated the held-out test predictions.
The historical test has now been examined and cannot become an untouched test
for the new score experiment. Date resampling preserves same-date dependence
but does not fully address dependence across dates or repeated teams.

Injuries, starters, minutes restrictions, individual player impact, trades, news,
travel and possession-based pace are not current predictive inputs. They can
matter in basketball; this model has not measured their extra predictive value.
An explanatory signal shows what moved this model's estimate, not proof of why
the real game will be won.

## The experimental score model: two linear regressions

Ordinary least-squares linear regression predicts a numerical value by adding
weighted inputs. Training chooses weights that minimize squared errors. It is
small, inspectable and available in the existing R stack. Ten fixed candidates
were compared before selecting this method; see [SCORE_EXPERIMENT.md](../experiments/SCORE_EXPERIMENT.md).

The two fitted targets are:

1. **Total T:** home final points plus away final points. Start with an intercept
   and one predictor: the average of the teams' recent combined game totals.
   This measures recent scoring environment; it is not possession-based pace.
2. **Margin M:** home final points minus away final points. Start with rating,
   recent margin, rest and back-to-back differences plus signed venue advantage.
   The formula preserves perspective symmetry: reversing sides keeps
   total unchanged and negates margin. A neutral venue has no home boost.

The specification, equal game weighting and selection policy were fixed in
`data/score_design.json` before comparison. Score coefficients are learned
from score targets; the win classifier's weights are not reused. The total has
an intercept; the signed margin equation does not.

Convert the two predictions back to team points:

```text
expected home points = (T + M) / 2
expected away points = (T − M) / 2
```

For arithmetic illustration only, T = 224 and M = 6 would give home 115 and
away 109. This is not a forecast or a measured project result. Expected points
are averages over possible outcomes, not the most likely exact score. Rounded
expected points can tie. Recorded final scores include overtime because the
current history cannot separate regulation scoring from overtime.

The window is ten prior current-season games, with at least five for
each team. This differs from the deployed classifier's five-earlier-games check,
which counts earlier completed history across seasons. There is no guarantee
that a valid pregame win forecast will also qualify for a score forecast.

On 1,152 eligible 2024–25 development games, OLS had average per-team absolute
error of 9.308 points, versus 9.459 for recent for/against averages and 10.201
for league means. Seventy-eight early-season games were withheld. Ridge,
Poisson, Gamma and the fixed blend were also within one paired standard error
of the best; OLS was both best in mean error and earlier in the simplicity order.
Its approximately 0.15-point improvement over recent averages is modest, below
the earlier proposed 0.5-point useful-improvement target for a validated release.

Primary evaluation measures how many points off each team's estimate is on
average. Squared-error training and absolute-error evaluation serve different
purposes; both were fixed before this comparison. Total/margin errors, bias and
window coverage are also recorded. No score ranges are supplied. After selection,
the selected model was fitted on 3,452 eligible games across all three examined
seasons through April 12, 2026. Those examined data are not a fresh score test.

## What simulations would add

Linear regressions produce expected values without simulating thousands of games.
A simulation would add a distribution of plausible outcomes around those means.
One candidate is to resample paired total/margin errors from chronological
out-of-sample predictions, preserving their observed relationship. That approach
still needs validation of conditional variation, joint dependence, integer and
nonnegative score support, and treatment of ties/overtime.

Forty thousand independent draws would give a worst-case 95% Monte Carlo
sampling margin near 0.5 percentage points for a simulated win fraction. That
only measures numerical precision within the assumed distribution. It does not
make that distribution accurate, supply 40,000 real training games or resolve
injury uncertainty. Expected points and range endpoints need separate numerical
stability checks. A narrow confidence interval around an average is not the
predictive range for the actual game's score.

The separate [score plan](../experiments/SCORE_MODEL_PLAN.md) still requires a fixed future
evaluation cohort before a validated release. Its planning
range of 500–1,000 real games is not an established sample-size calculation.
The fitted score draft has development errors only; no independent future accuracy
result or simulated score distribution exists yet.
The [injury-feed readiness contract](../product/PRODUCT.md#shelved-work-and-injury-feed-readiness)
keeps possible new reports separate from both models until historical timing and
predictive benefit can be evaluated.

## Replacement-aware team strength: the conditional experiment

Sleeper is connected and its exact status wording is retained. Its checked NBA
catalogue contains no ESPN player IDs and no verified injury publication times.
The calculator therefore matches only unique normalized full name + team pairs
against a current ESPN roster, retaining that name-based provenance. Ambiguous
matches withhold a result; this is not a provider-verified ID crosswalk.

The separate pilot fits actual game margin from signed player-minute fractions
plus venue. It minimizes summed squared errors plus a fixed ridge penalty of
100 on player coefficients; venue is unpenalized. The fixed sample requested
400 late-2025–26 games, of which 388 had usable identities/minutes. Refit effects
cover 526 player IDs. This is a strongly shrunk **game-level rotation association**,
not substitution-stint RAPM, EPM or causal player value.

For an eligible selected game, five earlier current-season boxes establish a
reference rotation. Rounded and overtime minutes are normalized to 240 total
regulation player-minutes. The conditional scenario assigns zero minutes to
reported Out/IR players. Vacated minutes go to teammates sharing a G/F/C role,
weighted by recent playing time and capped at 48 per player. Uncertain players
need an explicit 'if all uncertain players play' assumption. Unlisted players
are also availability assumptions, not confirmed participants.

The numerical calculation is:

```text
team-strength change = sum((scenario minutes − recent minutes) × player effect / 48)
home-margin change = home team change − away team change
```

Each rotation totals 240. A player who already averaged zero recent minutes
contributes no additional absence penalty; equal-effect replacements contribute
zero change. That accounting reduces double counting, but the five-game rotation
does not reconstruct the exact player exposure represented by Elo.

Fresh retrieval within 24 hours can support the explicitly conditional 'if these
cached reported absences hold' scenario while publication time stays unknown.
Stale reports, missing history, unsupported player effects, roster changes or
incomplete replacement capacity withhold the number. Where allocation itself is
supported, minutes can still be displayed with a reason why impact is unavailable.

Game-state and coaching choices influence actual minutes, and teammates are
strongly correlated. The small selected diagnostic cohort is exploratory, not
proof of future injury-aware accuracy. No conversion to Elo or win probability,
and no addition to the expected score, is performed. Full methods and measured
coverage are in [ROTATION_EXPERIMENT.md](../experiments/ROTATION_EXPERIMENT.md).
