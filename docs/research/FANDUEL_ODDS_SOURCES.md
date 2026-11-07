# Free FanDuel NBA moneyline source check

Checked November 7, 2026 with bounded public HTTP requests. No account,
cookies, paid service, dependency, or access-control bypass was used.

## Viable first-party source: dated FanDuel Research articles

The public daily articles for [November 6](https://www.fanduel.com/research/nba-predictions-odds-11-6-2026)
and [November 7](https://www.fanduel.com/research/nba-predictions-odds-11-7-2026)
both returned HTTP 200. Their article bodies contain respectively nine and seven
NBA matchups with both teams' American moneylines and links to FanDuel Sportsbook.
This establishes a usable **FanDuel Research article snapshot**, not an official
real-time, opening, or closing odds feed. The articles also contain numberFire
predictions; those percentages are separate from the quoted moneylines and must
not be presented as DARKO or no-vig bookmaker probabilities.

The observed daily URL pattern is
`https://www.fanduel.com/research/nba-predictions-odds-{month}-{day}-{year}`.
Two successful dates establish feasibility, not a promise that future articles
will exist or retain this structure. A missing page or unmatched game must stay
missing rather than falling back silently to another sportsbook.

### Exact observed structure

1. Read the JSON inside HTML `script#__NEXT_DATA__`.
2. Select `props.pageProps.article` and verify its `slug` and NBA sport.
3. `article.body` is a **JSON-encoded string**, requiring another JSON parse.
4. The result is a Portable Text block array: 79 blocks on November 6 and 63
   on November 7. Each `style == "h3"` block names a matchup using the full
   team names, separated by ` vs. `.
5. Concatenate `block.children[].text` within each block. A subsequent block
   beginning `Moneyline:` supplies two nickname/value pairs separated by a
   comma. Each value is a signed American integer. Other blocks include spread,
   total, game time, and TV information. Stop the matchup at the next heading.

An independent local assert check parsed nine and seven unique headings,
respectively, with exactly two distinct team nicknames and valid signed
moneylines per game. It did not establish a supported public API contract.

Use the full heading to establish the two teams, then assign each moneyline by
nickname. Join the **unordered team pair plus New York game date** to the
schedule; get home/away and event ID from the schedule. Neither article order,
heading order, nor favorite-first moneyline order determines home/away.

The [November 6 ESPN schedule](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard?dates=20261106&limit=100)
verified every event/team pair below. ESPN uses aliases `NO`, `SA`, `GS`, `NY`,
and `UTAH`; the article uses full names and nicknames, including `Pelicans`,
`Spurs`, `Warriors`, `Knicks`, `Jazz`, and the two-word `Trail Blazers`.
Do not derive aliases by taking the first word or assuming three-letter codes.

### November 6: all nine observed pairs

Moneyline facts are from the linked November 6 FanDuel Research article above;
home/away and event IDs are from the linked ESPN schedule.

| ESPN event | Away | Away moneyline | Home | Home moneyline |
| --- | --- | ---: | --- | ---: |
| 401909287 | WSH | +235 | ATL | -290 |
| 401909288 | BOS | -405 | CHA | +320 |
| 401909289 | PHI | -154 | CLE | +130 |
| 401909290 | UTAH | +210 | DAL | -255 |
| 401909291 | OKC | -164 | MEM | +138 |
| 401909292 | TOR | -154 | MIL | +130 |
| 401909293 | MIN | -164 | NO | +138 |
| 401909294 | POR | +130 | LAL | -154 |
| 401909295 | SA | -1493 | SAC | +870 |

### November 7: seven observed pairs

Moneyline facts are from the linked November 7 FanDuel Research article above;
home/away and IDs are from the [November 7 ESPN schedule](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard?dates=20261107&limit=100).

| ESPN event | Away | Away moneyline | Home | Home moneyline |
| --- | --- | ---: | --- | ---: |
| 401909938 | DEN | -330 | IND | +265 |
| 401909939 | BKN | +215 | ATL | -260 |
| 401909940 | NY | -215 | CLE | +180 |
| 401909941 | WSH | +420 | OKC | -559 |
| 401909942 | ORL | +210 | GS | -255 |
| 401909943 | HOU | -255 | PHX | +210 |
| 401909944 | SA | -215 | POR | +180 |

### Timing and historical evidence limits

The two article records exposed these values:

| Game date | `firstPublishedAt` | `publishedDate` |
| --- | --- | --- |
| 2026-11-06 | 2026-11-05T23:20:13Z | 2026-11-07T02:20:11Z |
| 2026-11-07 | 2026-11-07T02:20:19Z | 2026-11-07T20:20:12Z |

These are article metadata, not verified per-game quote timestamps. The
November 6 article was first published before that slate, but its current
`publishedDate` is after the early games began. Retrieving its current body
afterward cannot establish what exact numbers were available before tipoff.
Label a November 6 backfill **retrospective article odds**, never archived
pregame predictions, opening odds, closing odds, or live market prices.

The article's schema.org `dateModified` repeated `firstPublishedAt` in both
samples, despite the later `article.publishedDate`. Preserve both article
fields, the actual retrieval time, URL, game date, and quote source label;
do not replace retrieval time with the earlier publication time. There was no
per-game odds-update time in either article body. The observed November 7
schedule already marked DEN–IND `in` at retrieval; it cannot receive a newly
collected pregame forecast even though its article originated earlier.

For future evidence, save the paired DARKO forecast and article odds while
the event is still pregame and its scheduled start is later than observation.
Continue to call the values article odds: refreshing an article every 15
minutes does not establish that its moneylines changed every 15 minutes.

For American odds `a`, implied probability is `100/(a+100)` when `a > 0`,
or `abs(a)/(abs(a)+100)` when `a < 0`. Divide each team's implied probability
by the pair's sum to remove the vig proportionally. The display difference is
`100 * (DARKO_probability - FanDuel_no_vig_probability)` percentage points.
This calculation establishes disagreement, not forecast accuracy or a betting
return. Historical winner comparisons remain descriptive and must not tune
the frozen experiment.

No documented free feed contract, source update guarantee, complete historical
archive, or bulk redistribution permission was established. A small cached
daily-article request with visible attribution and preserved successes is the
smallest verified source path; missing or malformed data must fail visibly.

## ESPN does not supply FanDuel for the requested nine games

The correct core path includes `leagues/nba`, for example
[event 401909287 odds](https://sports.core.api.espn.com/v2/sports/basketball/leagues/nba/events/401909287/competitions/401909287/odds?limit=100).
All nine lists for IDs 401909287 through 401909295 returned `count == 1` and
provider `{id: "100", name: "DraftKings"}`. No FanDuel row appeared in those
event lists. The [summary](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909287)
also identifies `pickcenter[].provider` as DraftKings, with paired opening and
closing moneylines. These are **not** a FanDuel substitute.

The core schema exposes
`homeTeamOdds.{open,close,current}.moneyLine.american` and the corresponding
`awayTeamOdds` fields. Provider metadata is linked from each odds row; the
[provider registry](https://sports.core.api.espn.com/v2/sports/basketball/leagues/nba/providers?limit=100)
returned 72 references, but that does not imply all providers cover an event.
No FanDuel provider ID or FanDuel historical quote was established from ESPN.

## Direct sportsbook access was not verified

[FanDuel's NBA sportsbook page](https://sportsbook.fanduel.com/navigation/nba)
returned HTTP 403 in a direct account-free request; web extraction only saw a
JavaScript-required shell. No bypass was attempted. A stable public FanDuel
sportsbook JSON API was not established, and none is required for the bounded
article route above.

## Follow-up: DraftKings via ESPN, after broader sportsbook approval

The user subsequently permitted DraftKings, Caesars, Fanatics, or equivalent
books and prioritized the most recently available pregame odds. The earlier
DraftKings exclusion above records the original FanDuel-only scope; it does
not disqualify DraftKings under this expanded instruction. The verified free
route is ESPN's explicitly provider-labeled data, retaining **DraftKings via
ESPN** attribution. No direct DraftKings API contract was established.

### November 6: nine ESPN-reported closing pairs

Nine bounded summary requests completed successfully at approximately
**2026-11-07T22:55:16Z**. Every summary had a matching `header.id` and competition
ID, `STATUS_FINAL` with `completed: true`, exactly one home and one away
competitor, and a `pickcenter` row explicitly identifying
`provider.id == "100"` and `provider.name == "DraftKings"`.

For each row the selected fields are
`pickcenter[].moneyline.home.close.odds` and
`pickcenter[].moneyline.away.close.odds`, parsed as signed American integers.
Both were present in **all nine games**. A separate assert check verified each
side's `homeTeamOdds.teamId` / `awayTeamOdds.teamId` against the competition
competitor with that `homeAway` value. Their numeric `moneyLine` values also
agreed with the corresponding explicit `close.odds` fields in all nine.

| ESPN summary | Away | Away close | Home | Home close |
| --- | --- | ---: | --- | ---: |
| [401909287](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909287) | WSH | +261 | ATL | -324 |
| [401909288](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909288) | BOS | -424 | CHA | +331 |
| [401909289](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909289) | PHI | -152 | CLE | +128 |
| [401909290](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909290) | UTAH | +211 | DAL | -257 |
| [401909291](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909291) | OKC | -174 | MEM | +146 |
| [401909292](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909292) | TOR | -162 | MIL | +136 |
| [401909293](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909293) | MIN | -166 | NO | +140 |
| [401909294](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909294) | POR | +130 | LAL | -154 |
| [401909295](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909295) | SA | -1340 | SAC | +810 |

These are **ESPN-reported DraftKings closing odds, retrieved after the games**.
The inspected quote fields supplied no exact closing observation timestamp or
certification that this was the final executable price at DraftKings. Do not
invent such a timestamp, call this the application's own pregame capture, or
claim independent verification of the sportsbook's final transaction prices.
Keep the historical backfill retrospective even when the source labels its
field `close`. Previously captured pregame forecast/odds pairs should retain
their original timestamps and identities; a later reported closing benchmark
needs its own source/provenance rather than rewriting that capture.

### Current scheduled prices use the same `close`-shaped fields

The [November 7 scoreboard](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard?dates=20261107&limit=100),
read at approximately **2026-11-07T22:55:33Z**, exposed six scheduled games with
DraftKings provider 100 and both
`events[].competitions[].odds[].moneyline.{home,away}.close.odds` values:

| ESPN event | Home | Home published price | Away | Away published price |
| --- | --- | ---: | --- | ---: |
| 401909939 | ATL | -283 | BKN | +231 |
| 401909940 | CLE | +164 | NY | -197 |
| 401909941 | OKC | -546 | WSH | +411 |
| 401909942 | GS | -284 | ORL | +231 |
| 401909943 | PHX | +217 | HOU | -264 |
| 401909944 | POR | +171 | SA | -205 |

All six had `STATUS_SCHEDULED`, state `pre`, `completed: false`, and scheduled
starts later than retrieval. These are current published pregame snapshots;
the word `close` in their JSON path does **not** mean they were already final
closing prices. The scoreboard's `homeTeamOdds.team` / `awayTeamOdds.team`
objects contain matching ESPN IDs. Unlike the completed-game summaries, these
scoreboard team-odds objects did not themselves contain numeric `moneyLine`
fields, so use the explicit two-sided `moneyline` fields and validate the IDs.

At that retrieval, DEN–IND (401909938) was already in progress and its
scoreboard competition had no odds array. Do not infer that summaries are safe
pregame sources simply because that particular scoreboard omitted prices.

### Explicit evidence that live and closing fields are distinct

A bounded [in-progress summary probe for 401909938](https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=401909938)
returned `STATUS_IN_PROGRESS`, state `in`, and simultaneous DraftKings fields:

| Side | `moneyline.*.close.odds` | Separate `moneyline.*.live.odds` |
| --- | ---: | ---: |
| Home IND | +261 | +700 |
| Away DEN | -324 | -1100 |

The separate live links also carried a `draftkings---live-odds` relation.
This directly establishes that live fields exist and must never be selected
for a pregame comparison. It also establishes that a `close` field can remain
available after tipoff; finding that field does not prove pregame collection.

Safe selection therefore requires **both** a verified pregame event state and
an actual observation time before its matched scheduled start. Recheck the
clock after network retrieval, accounting for earlier work in the refresh job;
a request started before tipoff may finish afterward. Once a game starts,
retain the last eligible captured pair. A later final-summary `close` may be
stored separately as an ESPN-reported historical closing benchmark, with its
real after-game retrieval time. Never replace missing pregame evidence with
live, post-start `current`, or newly retrieved `close` odds labeled pregame.

Polling every five minutes can provide the latest successful local pregame
capture at that cadence. It cannot establish second-by-second freshness, an
uninterrupted upstream feed, or the exact final quote before tipoff. No public
rate-limit contract, service guarantee, or bulk license was verified. This
follow-up did not investigate Caesars or Fanatics because the free verified
DraftKings path covered all requested historical games and current pregame
matches.

## Hosted collection adjustment

A production request on November 7 returned HTTP 403 for the Research article
from Cloudflare, although the same public article loaded from the development
machine. Direct Worker retrieval therefore was not a working hosted source.
The existing hourly GitHub DARKO updater now collects the public article and
passes its limited body fields and acquisition timestamp through the existing
workflow-authenticated publication route. The server repeats all article,
team, price and timing validation; acquisition older than five minutes is
rejected. There is no new schedule, dependency, credential or paid feed.
