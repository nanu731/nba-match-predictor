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

## Hosted collection adjustment

A production request on November 7 returned HTTP 403 for the Research article
from Cloudflare, although the same public article loaded from the development
machine. Direct Worker retrieval therefore was not a working hosted source.
The existing hourly GitHub DARKO updater now collects the public article and
passes its limited body fields and acquisition timestamp through the existing
workflow-authenticated publication route. The server repeats all article,
team, price and timing validation; acquisition older than five minutes is
rejected. There is no new schedule, dependency, credential or paid feed.
