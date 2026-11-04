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
