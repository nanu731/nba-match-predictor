# Public launch

**Published November 5, 2026:**
[Open NBA Match Predictor](https://nbapredictions.happybuddha1008.workers.dev).
Anyone can open the HTTPS address without signing in or installing an app.
No domain was purchased. Cloudflare supplied the existing account's `workers.dev`
address. The project repository remains private.

## What is deployed

Cloudflare Workers serves Today, Players, Compare and Guide. D1 stores public
feed snapshots, results, verified model state and a new independent forecast
collection. The original R/Shiny project and its local databases remain intact.
The hosted app runs without the laptop; ordinary public requests only read data.

The deployment uses the existing selected logistic win model and OLS score model.
There was no retraining, reselection, new injury adjustment or simulation. Parameter
and chronology parity is checked against the unchanged R implementation. The local
experimental replacement-minute tool remains in the R app.

See the [Cloudflare implementation](../../cloudflare/README.md) for its file map,
refresh intervals, first-per-target record policy and operating instructions.

## Verification

- 44 Node checks pass: independent R parity, Guide weight accuracy and sentence counts, feed parsing, date/venue/freshness
  gates, real SQLite cache preservation and immutable records, overnight finals,
  source identity and restart persistence.
- All 22 original R verification files pass; frozen artifact identities are intact.
- At launch, both current scheduled matchups match R win/score outputs with zero
  observed numerical difference. This is implementation parity, not evidence of
  future prediction accuracy.
- Public HTTPS, actual logos, current games, 30 team choices, player reports,
  headlines and a generated comparison were checked. An invalid same-team request
  returns a helpful error. API responses are not cached as fresh indefinitely.
- The live Worker reads the new D1 database after deployment; the seed did not
  import any local historical forecasts or credentials.

Cloudflare remote scheduled-handler tests refreshed the hosted state and saved
four independent target forecasts across the two observed games. These were
explicit launch tests through a private preview entry, not evidence that the new
production cron scheduler had fired. No synthetic fixtures were imported.

The first automatic production availability due-check ran successfully on
November 5 at 15:09 UTC (10:09 AM Eastern), with outcome `ok` and no exceptions.
It retained the existing snapshot because another full Sleeper retrieval was not
yet due. Schedule/results handlers were tested remotely as described above;
ongoing CPU/query budgets and later full-catalogue refreshes remain operating checks,
not guarantees established by this initial launch. Sleeper's next full-catalogue
fetch is not forced before its 24-hour interval.

## Rest comparison release — November 5, 2026

Version `8d6ddf35-8404-4af1-8d9b-6eba453ad1db` adds optional per-team
calendar rest assumptions to the hosted Compare tab. The independent council
recommended a bounded sensitivity comparison with derived back-to-back status,
a game-history reference, and no claim of causal effects or improved accuracy.

All 54 Node checks pass, including the independent R inference fixtures and ten
rest/API checks. Syntax checks and Wrangler dry-run pass. Desktop (1280 px) and
phone (375 px) inspection found no horizontal overflow; custom calculation, history
reset and clearing assumptions on a team change were verified in the browser.
The live API returned the unchanged baseline alongside a custom scenario, retained
the score total, rejected invalid/duplicate rest values with HTTP 400, and returned
the original comparison afterward. The published browser displayed the scenario
and its differences. Frozen model parameters, R code and statistical selection were
not changed; no new historical accuracy experiment was run.

## Cost and remaining limits

Workers and D1 stay on their Free plans. Free allowances are finite; limits may
interrupt updates or access. No automatic paid upgrade or domain purchase is
configured. A future standalone address, such as `nbapredictions.com`, would need
separate domain ownership and is outside the zero-dollar launch.

## Primary documentation

- [Worker static assets](https://developers.cloudflare.com/workers/static-assets/)
- [Workers Free limits](https://developers.cloudflare.com/workers/platform/limits/)
- [D1 pricing and free limits](https://developers.cloudflare.com/d1/platform/pricing/)
- [Cron activation and testing](https://developers.cloudflare.com/workers/configuration/cron-triggers/)
