# NBA spread betting model

Today shows the cover model alongside the posted DraftKings spread on eligible pregame matchups. The Spread section lists the slate and explains the model. [Public spreads](https://nbapredictions.happybuddha1008.workers.dev/#spread)

[Compare a model spread with a posted line](http://127.0.0.1:3852/cover) or [see pregame sides](http://127.0.0.1:3852/today) in the local preview. Start it with `python3 scripts/spread_preview.py`. The existing margin trial continues to run separately.

## Read a pick

Team A is −6.5. If the model puts Team A at −8.3, the lean is **Team A −6.5**, with 1.8 points of projected cushion. If the model puts Team A at −4.6, the lean is **Team B +6.5**, with 1.9 points of cushion. Team B can lose the game by six and still cover. Equal lines give no lean. Every selection uses the handicap actually offered.

The model also estimates the chance of a cover among bets that end in a win or loss. The same lean can be a paper pick at −110 and a pass at −180, which requires winning 64.3% of decided bets to break even. A missing payout permits a directional lean only. Full-game scores include overtime. An exact tie against a whole-point handicap refunds the stake. [DraftKings general settlement rules](https://sportsbook.draftkings.com/help/general-betting-rules) · [Basketball rules](https://sportsbook.draftkings.com/help/sport-rules/basketball)

## What was fitted

The training label was whether the home team beat the posted handicap. The two predictors were the Team forecast and the moneyline-implied margin, each measured in points above or below the posted home margin. The existing moneyline conversion removes the book’s margin from a matched pair of win prices and uses the fixed 2023–24 conversion scale.

A two-coefficient logistic regression used a unit ridge penalty, nonnegative slopes and no intercept. This makes the prediction symmetric when home and away swap, and gives 50% when both estimates equal the posted margin. The fitted slopes were 0.03996 and 0.07443 per point. Dividing each by their sum gives a model line of roughly **35% Team and 65% moneyline-implied margin**. The sportsbook handicap sets the threshold that the selected team must beat. The selected side’s spread payout determines the break-even rate. A paper pick requires its estimated cover probability to exceed that threshold. This rule tests one side per game.

## Results at archived prices

The first 310 development games furnished the initial fit. The next two chronological blocks were predicted using only earlier blocks, yielding 841 forward-tested games. We then froze the coefficients using all 1,151 development games and replayed all 204 eligible games from November 6 through December 4, 2026. Previous project work had already examined this replay. No coefficients or price cutoffs were selected from it.

| Sample and strategy | Covers–losses | Passes | Average points above handicap on selections | Net units | Return on stakes |
|---|---:|---:|---:|---:|---:|
| 841 forward-tested games, every lean | 426–415 | 0 | +0.40 | −29.76 | −3.54% |
| 841 forward-tested games, price-filtered | 303–279 | 259 | +0.63 | −1.04 | −0.18% |
| 204 recent games, every lean | 99–105 | 0 | +0.56 | −15.03 | −7.37% |
| 204 recent games, price-filtered | 52–52 | 100 | +0.83 | −4.53 | −4.35% |
| 204 recent games, original draft, every lean | 95–109 | 0 | −0.19 | −22.56 | −11.06% |

All selections in these samples had a spread payout and none pushed. Each priced selection risked one simulated unit. Winning a qualifying game by 20 extra points paid the same as covering by half a point. Positive average points above the handicap can therefore coexist with a losing record or a negative return.

The model’s Brier score on the 204 games was 0.24915 versus 0.25052 for the de-vigged spread prices. On the 841 earlier games it was worse, 0.25132 versus 0.25009. Lower is better. The recent price-filtered return had a date-bootstrap 95% interval of approximately −24.6% to +14.2% per stake. The opener has no verified timestamp shared with the Team forecast. The backtest represents hypothetical fills and does not demonstrate profitable execution.

## Minimum disagreement in points

Each cutoff uses the absolute difference between the unrounded model margin and the sportsbook’s opening margin. Exactly one, two or three points qualifies for the corresponding cutoff. An exact agreement produces no selection. The three groups overlap because a three-point gap also qualifies at one and two. All 1,045 games used archived side-specific payouts, with one simulated unit risked per qualifying bet and no pushes.

| Sample | Minimum gap | All leans: bets | Cover rate | Net units | ROI | Price-filtered: bets | Cover rate | Net units | ROI |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 2024–25 forward (841) | Any lean | 841 | 50.65% | -29.76 | -3.54% | 582 | 52.06% | -1.04 | -0.18% |
| 2024–25 forward (841) | 1 pts | 502 | 53.59% | +9.70 | +1.93% | 473 | 53.07% | +5.76 | +1.22% |
| 2024–25 forward (841) | 2 pts | 254 | 51.97% | -3.60 | -1.42% | 253 | 51.78% | -4.15 | -1.64% |
| 2024–25 forward (841) | 3 pts | 82 | 48.78% | -6.17 | -7.52% | 81 | 48.15% | -6.72 | -8.30% |
| 2026–27 replay (204) | Any lean | 204 | 48.53% | -15.03 | -7.37% | 104 | 50.00% | -4.53 | -4.35% |
| 2026–27 replay (204) | 1 pts | 94 | 48.94% | -6.11 | -6.50% | 87 | 51.72% | -0.97 | -1.11% |
| 2026–27 replay (204) | 2 pts | 25 | 60.00% | +3.61 | +14.43% | 25 | 60.00% | +3.61 | +14.43% |
| 2026–27 replay (204) | 3 pts | 7 | 71.43% | +2.56 | +36.56% | 7 | 71.43% | +2.56 | +36.56% |

Among the existing paper picks, the one-point cutoff improved both cover rate and ROI in both samples. It still lost 0.97 simulated units on the recent games. At two points and above, all 25 recent bets already passed the price filter. Seven of those 25 also qualified at three points. The profitable cutoffs differed between samples, and all date-bootstrap intervals for ROI include zero.

Reproduce with `python3 scripts/backtest_spread_cover.py --gap-test`. The 841-game evaluation uses only earlier training blocks for each prediction. The 204-game replay uses the frozen coefficients. The zero-cutoff rows match the original evaluation exactly. [Detailed counts and intervals](../../data/spread_cover_gap_evaluation.json)

## Reproduce and follow the test

`python3 scripts/backtest_spread_cover.py` verifies the frozen source manifest, fits the model with base R, and reproduces the [saved coefficients and evaluation](../../data/spread_cover_evaluation.json). `python3 scripts/backtest_spread_cover.py --prospective` grades the frozen betting rule against completed games with eligible one-hour quotes already collected by the live trial. This is a separate read-only report. No wager is placed.

### Spread picks in the Archive

The pregame record applies the published cover model to the immutable Team projection and paired DraftKings quote saved 55–60 minutes before tipoff. A missing quote or Team projection leaves the game ungraded. Historical replay uses the 204 verified opening lines from November 6 through December 4 and is displayed separately. Rebuild its public line file with `python3 scripts/export_spread_archive.py`.

Each filter includes every lean whose unrounded gap meets the cutoff. A final grades the chosen side at the saved sportsbook handicap, including overtime. ROI divides net units by priced, settled one-unit stakes. An unpriced pick can count in the record, a push refunds the stake, and a pending game contributes to neither record nor ROI. The Archive reads existing snapshots independently of the 300-game trial.

### Prospective decision for the 25% DARKO challenger

Use the fixed 25% DARKO and 75% moneyline margin on matched regular-season finals from December 6, 2026 through April 11, 2027. Grade all qualifying one-hour snapshots, including exact agreements, with equal weight per game. The primary measure is absolute error in home scoring margin. The two benchmarks are the current Team blend and the DraftKings spread captured at the same time. Closing spreads and betting returns are descriptive.

Make the decision at the season review, from April 19, 2027, allowing a week for final scores to settle. Resample whole game dates 10,000 times using the existing paired-error procedure. The challenger qualifies for review only if its upper one-sided 95% bound on excess mean absolute error is below zero against both benchmarks. Report paired coverage before any deployment decision. Interim results are descriptive. This evaluation runs independently of the original 300-game trial.
