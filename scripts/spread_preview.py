"""Local, read-only browser preview for the spread research draft."""
import argparse
from datetime import datetime, timezone
from html import escape
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.error import URLError
from urllib.parse import parse_qs, urlsplit

from spread_cover import coefficients, spread_selection, valid_price
from predict_spread import NY, forecast, from_game, read_today, timestamp

LABELS = {"home": "Home team", "away": "Away team", "team": "Team model home margin",
          "handicap": "Sportsbook home handicap", "home_ml": "Home moneyline", "away_ml": "Away moneyline"}
# Rounded Team input from the Nov 30 archive, with DraftKings opening lines on ESPN game 401910067.
EXAMPLE = dict(home="Sacramento Kings", away="New Orleans Pelicans", team="-0.64",
               handicap="+1.5", home_ml="+101", away_ml="-120")

STYLE = """
:root{color-scheme:light;--ink:#16293c;--muted:#4b5a63;--rule:#c5c8c4;--paper:#f7f5ef;--accent:#8c3e16}
*{box-sizing:border-box}body{margin:0;background:var(--paper);color:var(--ink);font:1rem/1.5 system-ui,sans-serif}
main,nav{max-width:62rem;margin:auto;padding:1.15rem clamp(1rem,4vw,2.75rem)}header{border-bottom:1px solid var(--rule)}
nav{display:flex;align-items:center;gap:1.3rem;flex-wrap:wrap}nav b{margin-right:auto;letter-spacing:-.035em}
a{color:var(--accent);text-underline-offset:.2em}a:focus-visible,input:focus-visible,button:focus-visible{outline:3px solid #a24816;outline-offset:2px}
h1,h2{font-family:Georgia,serif;line-height:1.12;text-wrap:balance}h1{font-size:clamp(2rem,5vw,3.15rem);margin:1.1rem 0 .6rem}
h2{font-size:1.45rem;margin:0 0 1rem}.lede,small{color:var(--muted)}.lede{margin:0 0 1.5rem;max-width:43rem}
.layout{display:grid;grid-template-columns:1fr 1fr;gap:1rem}section,form{background:#fffefa;border:1px solid var(--rule);border-radius:.6rem;padding:1.3rem}
.fields{display:grid;grid-template-columns:1fr 1fr;gap:1rem}label{font-size:.9rem;font-weight:600;display:block}
input{width:100%;padding:.55rem;margin:.3rem 0 0;border:1px solid #74808a;border-radius:.3rem;font:inherit}
button{background:var(--ink);color:white;padding:.65rem 1.3rem;border:0;border-radius:.35rem;font:inherit;font-weight:650;cursor:pointer}
button:hover{background:#284865}button:active{transform:translateY(1px)}.result{font: bold 2rem/1.15 Georgia,serif;margin:.5rem 0}
.teams{color:var(--muted);font-size:.95rem}dl{margin:1rem 0 0}dl div{display:flex;justify-content:space-between;gap:.5rem;border-top:1px solid var(--rule);padding:.5rem 0}
dd{margin:0;font-variant-numeric:tabular-nums;text-align:right}form small{display:block;margin:1rem 0}section+section{margin-top:1rem}
details{margin:1rem 0}summary{cursor:pointer;font-weight:600}.error{color:#912e25}p{overflow-wrap:anywhere}
@media(max-width:700px){.layout{grid-template-columns:1fr}.layout section{grid-row:1}nav{gap:.75rem}.fields{gap:.75rem}}
"""


def page(title, body):
    return f"""<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} · NBA Match Predictor</title><style>{STYLE}</style><header><nav aria-label="Spread preview">
<b>NBA Match Predictor</b><a href="/cover">Compare a spread</a><a href="/">Model inputs</a><a href="/today">Today’s games</a></nav></header>
<main><h1>{title}</h1>{body}</main></html>"""


def margin_text(margin, home, away):
    if abs(margin) < 0.05:
        return "Even to 0.1 points"
    return f"{escape(home if margin > 0 else away)} by {abs(margin):.1f}"


def cover_card(pick, home, away):
    if not pick["side"]:
        return '<section><h2>No lean</h2><p>The model matches the posted spread.</p></section>'
    team = home if pick["side"] == "home" else away
    price = pick["price"]
    price_label = f" at {price:+.0f}" if price is not None else ""
    needed = f' · {pick["break_even"]:.1%} needed at this price' if price is not None else ""
    return (f'<section><div class="teams">Against the spread · Research</div>'
            f'<p class="result">{escape(team)} {pick["handicap"]:+g}{price_label}</p>'
            f'<p>Model line {escape(home)} {-pick["model_home_margin"]:+.1f}. '
            f'The posted line gives {escape(team)} {pick["edge_points"]:.2f} points of cushion.</p>'
            f'<p>{pick["probability"]:.1%} estimated chance to cover on a decided bet{needed}.</p>'
            f'<b>{escape(pick["decision"])}</b></section>')


def compare_line(query):
    defaults = {"model": "-8.3", "book": "-6.5", "home_price": "-110", "away_price": "-110"}
    labels = ("Model line for Team A", "Posted line for Team A", "Team A spread price", "Team B spread price")
    values = {key: query.get(key, [value])[0] for key, value in defaults.items()}
    fields = "".join(f'<label>{label}<input name="{key}" value="{escape(values[key], quote=True)}" maxlength="16"></label>'
                     for key, label in zip(defaults, labels))
    try:
        model = float(values["model"])
        if abs(model) > 100:
            raise ValueError("Invalid model spread")
        prices = {side: int(values[side + "_price"]) for side in ("home", "away") if values[side + "_price"].strip()}
        if any(not valid_price(price) for price in prices.values()):
            raise ValueError("Invalid American price")
        card = cover_card(spread_selection(-model, float(values["book"]), coefficients(), prices), "Team A", "Team B")
    except ValueError:
        card = '<section class="error">Enter a valid model line, a whole or half-point posted line, and American prices or blanks.</section>'
    return page("Compare a spread", '<p class="lede">Enter both lines from Team A’s perspective. Negative numbers favor Team A. '
                'The cover percentage assumes your model line behaves like this research model.</p>'
                f'<div class="layout"><form action="/cover" method="get"><h2>Matchup lines</h2><div class="fields">{fields}</div>'
                '<p><button>Compare sides</button></p></form>' + card + '</div>'
                '<p><a href="/today">See today’s model-generated spread sides</a></p>'
                '<p><small>On the 204-game replay, 52 of 104 paper picks covered. One unit per pick lost 4.53 units.</small></p>')


def result_card(result, home, away):
    margins = result.get("home_margins", {})
    draft = margins.get("Equal-thirds draft")
    headline = margin_text(draft, home, away) if draft is not None else "Forecast unavailable"
    details = escape(result.get("draft_withheld", ""))
    if draft is not None:
        side = result["cover_side"]
        gap = abs(result["difference_from_line_points"])
        details = ("The draft matches the posted handicap." if side == "no pick" else
                   f"The draft leans {escape(home if side == 'home' else away)} by {gap:.2f} points against the spread.")
    rivals = [("Sportsbook", "Posted line"), ("Team", "Team model"), ("DARKO", "DARKO"),
              ("Moneyline-implied margin", "Moneyline estimate")]
    rows = "".join(f"<div><dt>{label}</dt><dd>{margin_text(margins[k], home, away)}</dd></div>"
                   for k, label in rivals if margins.get(k) is not None)
    times = []
    quote = result.get("quote") or {}
    if quote.get("source") and result.get("cover_side") in ("home", "away"):
        price = quote.get("lean_spread_price")
        details += f" Spread price {price:+.0f}." if price is not None else " Spread price unavailable."
    for label, value in (("Tipoff", result.get("tipoff_utc")), ("ESPN quote checked", quote.get("schedule_retrieved_at"))):
        stamp = timestamp(value)
        if stamp is not None:
            times.append(f'{label} {datetime.fromtimestamp(stamp, NY):%b %d, %I:%M %p %Z}')
    if quote.get("source"):
        times.append("Sportsbook update time unknown")
    timing = '<p><small>' + ' · '.join(times) + '</small></p>' if times else ''
    cover = cover_card(result["spread_cover"], home, away) if result.get("spread_cover") else ""
    return cover + f'<section><div class="teams">Margin trial · {escape(away)} at {escape(home)}</div><p class="result">{headline}</p><p>{details}</p><dl>{rows}</dl>{timing}</section>'


def calculator(query):
    values = {k: query.get(k, [""])[0].strip() for k in LABELS} if query else EXAMPLE
    home, away = values["home"], values["away"]
    try:
        if not home or not away or home.casefold() == away.casefold():
            raise ValueError("Enter two different team names.")
        estimate = forecast(float(values["team"]), float(values["handicap"]), int(values["home_ml"]), int(values["away_ml"]), None)
        card = result_card(estimate, home, away)
    except ValueError:
        card = '<section class="error">Enter two different teams, a numerical margin, a valid handicap and two American moneylines.</section>'
    inputs = "".join(f'<label>{label}<input name="{key}" value="{escape(values[key], quote=True)}" maxlength="80" required></label>'
                     for key, label in LABELS.items())
    intro = ("Try the saved Team projection and DraftKings opener for New Orleans at Sacramento, November 30, 2026. "
             "The Team input is rounded to two decimals." if not query else "Your scenario uses the numbers entered below.")
    return page("Spread calculator", f'<p class="lede">{intro}</p><div class="layout"><form action="/" method="get"><h2>Matchup inputs</h2>'
                f'<div class="fields">{inputs}</div><small>A negative home handicap means the home team is favored. Use both moneylines from the same book and quote.</small>'
                f'<button>Calculate spread</button></form><div>{card}</div></div><details><summary>How the draft works</summary>'
                '<p>The Team margin, sportsbook margin and margin implied by the moneylines each get one-third of the weight. '
                'A lean is the difference from the line in points. It does not give a probability of covering.</p></details>'
                '<details><summary>How accurate was it?</summary><p>On 1,151 games in 2024–25, the draft missed by 10.78 points on average and the opener by 10.94. '
                'On all 204 eligible games in the later replay, the draft missed by 10.51 points and DraftKings by 10.44. The draft picked 95 covering sides and missed 109. '
                'At the archived payouts, risking one simulated unit per game lost 22.56 units. The opener may have moved before the Team forecast was issued.</p></details>')


def today():
    try:
        payload = read_today()
        now = datetime.now(timezone.utc)
        cards = "".join(result_card(from_game(payload, g, now), g["home_team"], g["away_team"]) for g in payload["schedule"]["data"])
        return page("Today’s games", '<p class="lede">Pregame spread estimates using the current DraftKings quote.</p>' +
                    (cards or "<p>No games on the schedule.</p>"))
    except (OSError, URLError, KeyError, ValueError, TypeError):
        return page("Today’s games", '<p>The schedule is unavailable. Try the <a href="/">spread calculator</a>.</p>')


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlsplit(self.path)
        if url.path == "/today":
            body = today()
        elif url.path == "/cover" and len(url.query) <= 2048:
            body = compare_line(parse_qs(url.query, keep_blank_values=True))
        elif url.path == "/" and len(url.query) <= 2048:
            body = calculator(parse_qs(url.query, keep_blank_values=True))
        else:
            self.send_error(404)
            return
        encoded = body.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(encoded)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'")
        self.end_headers()
        self.wfile.write(encoded)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=3852)
    port = parser.parse_args().port
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
