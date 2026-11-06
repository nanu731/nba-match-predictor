# What 2023–24 star absences did to the forecasts

The [matched study](STAR_ABSENCE_CASES.md) found **6 same-opponent, same-venue
pairs** and **24 pairs** when a venue change was allowed. Those are separate
matching analyses and can overlap. The win models were rebuilt from earlier
2023–24 games. The coefficient fitted through April 2025 was excluded from
accuracy scoring. For both groups the archived medical reports were issued
by the two-hour cutoff; the original publication observation times are unknown.

## Same-venue cases

Each probability is for the named player's team. Scores are shown from that
team's perspective. Minutes in the evaluation file use the existing normalized
player boxes; confirmed participation uses positive minutes.

| Star and opponent | Star played | Star out | Medical-count win chance, played / out |
| --- | --- | --- | ---: |
| Jaylen Brown at Chicago | Feb 22, W 129–112 | Mar 23, W 124–113 | 72.5% / 72.2% |
| LeBron James vs. Minnesota | Mar 10, W 120–109 | Apr 7, L 117–127 | 44.1% / 41.2% |
| Stephen Curry at San Antonio | Mar 31, W 117–113 | Mar 11, W 112–102 | 75.6% / 72.2% |
| Jimmy Butler at Detroit | Mar 15, W 108–95 | Mar 17, W 104–101 | 70.6% / 71.4% |
| Stephen Curry at Dallas | Apr 5, L 106–108 | Mar 13, L 99–109 | 39.8% / 41.8% |
| Jayson Tatum at Indiana | Jan 6, W 118–101 | Jan 8, L 131–133 | 66.8% / 69.3% |

The star's team won 5 of 6 games with the player and 3 of 6 without.
In the broader matching analysis those counts were 21 of 24 and 12 of 24.
Other injuries, schedules, opponent availability and the stars' minutes when
playing differ, so these differences do not identify the causal effect.

### Lakers vs. Timberwolves

On March 10, James was questionable at the cutoff and played 38 minutes.
The team model gave LA a 44.97% chance and medical count moved it to 44.13%.
The Lakers won 120–109, so that adjustment worsened the probability for the
recorded winner. On April 7, the cutoff report listed James Out. LA had a
42.90% team-only chance, which fell to 41.25% with the medical count, and
lost 117–127. The count adjustment improved that game's forecast.
Both models picked Minnesota both times. Paired log loss improved from
0.6798 to 0.6750. [March 10 ESPN summary](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401585560)
· [April 7 ESPN summary](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401585771)

Holding the April game fixed and removing only James from the medical Out
count changes LA's chance from 41.25% to 41.80%. The full 1.65-point
adjustment also reflects other reported absences. The back-to-back term
contributed −0.388 log odds in April and zero in March, so the between-game
change is larger than the isolated medical-count effect. Across the six
strict Out games, that one-player counterfactual averaged 0.66 percentage
points. The historical weight varied by month, and the later frozen
candidate uses a different weight.

### Celtics at Pacers

Boston went from a 118–101 win with Tatum on January 6 to a 131–133 loss
without him on January 8. The January 8 team-only and medical-count estimates
were 70.40% and 69.32%. Lost usage dropped Boston all the way to 8.84%.
It benefited in log loss when Indiana won, but that large swing illustrates
the risk of fitting an adjustment early in one season on a small sample.
[January 6 ESPN summary](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401585121)
· [January 8 ESPN summary](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401585135)

## Candidate comparison

Log loss measures the probability assigned to the actual winner. Brier is
squared probability error. Both are lower-is-better. Results include
team-only fallback where a candidate could not issue.

| Candidate | Same venue log loss | Same venue Brier | Correct picks / 12 | Issued / 12 | Broader log loss | Correct picks / 48 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Team-only | 0.4977 | 0.1571 | 10 | 12 | 0.5522 | 31 |
| Medical Out count | 0.4933 | 0.1553 | 10 | 12 | 0.5507 | 31 |
| All Out count | 0.4708 | 0.1467 | 10 | 12 | 0.5400 | 31 |
| Lost minutes | 0.3969 | 0.1123 | 11 | 6 | 0.5218 | 33 |
| Lost usage | 0.3935 | 0.1132 | 11 | 6 | 0.5177 | 33 |
| Replacement scoring rate | 0.4899 | 0.1539 | 10 | 5 | 0.5496 | 31 |
| All-NBA medical Out count | 0.5185 | 0.1663 | 10 | 12 | 0.5432 | 31 |
| Minutes/usage with medical fallback | 0.3956 | 0.1128 | 11 | 12 | 0.5185 | 33 |

Only two strict pairs and seven broader pairs had outputs from every
candidate for both games. In a post hoc sensitivity check removing the
entire Tatum pair from the strict sample, log loss was 0.4342 for team-only,
0.4334 for medical count, 0.4385 for lost usage and 0.4359 for the blend.
The strongest strict-sample workload result therefore depends on a single
pair. The all-star flag also changed rankings between match definitions.

This is useful as a case check and cannot validate probability calibration.
The result supports a modest medical-count trial against the team model and
treating minutes/usage as a challenger with separate coverage. It does not
qualify any forecast adjustment for the live predictor. The runner writes
both complete match sets and all probabilities to the ignored
`artifacts/star-absence-cases/` directory.
