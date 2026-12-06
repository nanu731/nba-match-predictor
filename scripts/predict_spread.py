"""Read-only NBA home-margin research draft. All projections are home minus away, in points."""
import argparse
import json
import math
from datetime import datetime, timezone
from urllib.error import URLError
from urllib.request import Request, urlopen
from zoneinfo import ZoneInfo

if __package__:
    from .spread_cover import coefficients, fair_margin, spread_selection
    from .backtest_spread_draft import draft_margin, moneyline_margin, valid_price
else:
    from spread_cover import coefficients, fair_margin, spread_selection
    from backtest_spread_draft import draft_margin, moneyline_margin, valid_price


TODAY = "https://nbapredictions.happybuddha1008.workers.dev/api/today"
NY = ZoneInfo("America/New_York")


def number(value):
    return type(value) in (int, float) and math.isfinite(value)


def timestamp(value):
    if isinstance(value, str):
        try:
            stamp = datetime.fromisoformat(value.replace("Z", "+00:00"))
            if stamp.tzinfo is not None:
                return stamp.timestamp()
        except (ValueError, OverflowError):
            pass
    return None


def forecast(team, handicap, home_ml, away_ml, darko, spread_prices=None):
    if any(v is not None and not number(v) for v in (team, handicap, darko)):
        raise ValueError("Margins and handicap must be finite")
    if handicap is not None and (abs(handicap) > 60 or (2 * handicap) % 1 != 0):
        raise ValueError("Home handicap must be a whole or half point within ±60")
    book = -handicap if handicap is not None else None
    estimates = {"Team": team, "Sportsbook": book, "DARKO": darko}
    if team is not None and book is not None:
        estimates["Team/sportsbook midpoint"] = (team + book) / 2
        if darko is not None:
            estimates["Existing trial formula at this quote"] = 0.5 * book + 0.25 * team + 0.25 * darko
    required = [(team, "Team margin"), (book, "home handicap"), (home_ml, "same-book home moneyline"),
                (away_ml, "same-book away moneyline")]
    missing = [name for value, name in required if value is None]
    if missing:
        reason = "Missing " + ", ".join(missing)
    else:
        try:
            ml = moneyline_margin(home_ml, away_ml)
            margin = draft_margin(team, book, home_ml, away_ml)
        except ValueError as error:
            reason = str(error)
        else:
            estimates["Moneyline-implied margin"] = ml
            estimates["Equal-thirds draft"] = margin
            gap = margin - book
            fit = coefficients()
            fair = fair_margin(team, ml, fit)
            cover = spread_selection(fair if fair is not None else book, handicap, fit, spread_prices)
            return {"spread_cover": cover, "home_margins": estimates, "cover_side": "no pick" if gap == 0 else
                    ("home" if gap > 0 else "away"), "difference_from_line_points": gap}
    fallback = next((key for key in ("Team/sportsbook midpoint", "Sportsbook", "Team", "DARKO")
                     if estimates.get(key) is not None), None)
    return {"home_margins": estimates, "draft_withheld": reason, "available_fallback": fallback,
            "cover_side": None}


def score_margin(pred):
    if isinstance(pred, dict):
        score = pred.get("score") or {}
        if isinstance(score, dict) and score.get("available") is True and number(score.get("margin")):
            return score["margin"]
    return None


def from_game(payload, game, now):
    schedule = payload["schedule"]
    result = {k: game.get(k) for k in ("game_id", "home_team", "away_team", "tipoff_utc", "status")}
    now_s = now.timestamp()
    tip = timestamp(game.get("tipoff_utc"))
    if (game.get("status") != "STATUS_SCHEDULED" or game.get("completed") is not False
            or tip is None or tip <= now_s):
        return {**result, "draft_withheld": "Game has started or its pregame status is unconfirmed."}
    if (game.get("game_date") != payload.get("date") or payload.get("date") != now.astimezone(NY).date().isoformat()
            or datetime.fromtimestamp(tip, NY).date().isoformat() != game["game_date"]
            or game.get("season_type") != 2 or game.get("cup_final") is not False
            or type(game.get("neutral_site")) is not bool or not game.get("home_id")
            or not game.get("away_id") or game["home_id"] == game["away_id"]):
        return {**result, "draft_withheld": "Regular-season matchup, venue or slate date is unverified."}
    retrieved = timestamp(schedule.get("retrieved_at"))
    served = timestamp(payload.get("server_time"))
    if (schedule.get("stale") is not False or schedule.get("error") or retrieved is None or served is None
            or not retrieved <= served <= now_s or now_s - retrieved >= 1200):
        return {**result, "draft_withheld": "Fresh pregame schedule unavailable."}
    lines = game.get("betting_lines") or {}
    line = lines.get("home_spread") if isinstance(lines, dict) else None
    handicap = None
    if (now_s - retrieved < 600 and number(line) and lines.get("bookmaker") == "DraftKings"
            and abs(line) <= 60 and (line * 2) % 1 == 0):
        handicap = line
    # The generic game.market may pull a missing side from a different phase.
    prices = lines.get("spread_moneylines") if handicap is not None else None
    home_ml, away_ml = (prices.get("home"), prices.get("away")) if isinstance(prices, dict) else (None, None)
    team = darko = None
    inputs = timestamp(payload.get("inputs_updated_at"))
    # The API exports both validity deadlines in JavaScript milliseconds since epoch.
    until = payload.get("team_valid_until")
    if (payload.get("predictions_ready") is True and number(until) and until > now_s * 1000
            and inputs is not None and inputs <= served and now_s - inputs < 1200):
        team = score_margin(game.get("prediction"))
    player = game.get("darko_prediction") or {}
    if (isinstance(player, dict) and player.get("available") is True and number(player.get("valid_until"))
            and player["valid_until"] > now_s * 1000):
        darko = score_margin(player)
    payouts = lines.get("spread_prices") if handicap is not None else None
    if not isinstance(payouts, dict):
        payouts = None
    prediction = forecast(team, handicap, home_ml, away_ml, darko, payouts)
    side_price = payouts.get(prediction["cover_side"]) if isinstance(payouts, dict) else None
    return {**result, "quote": {"source": "DraftKings via ESPN" if handicap is not None else None,
            "phase": "current pregame", "schedule_retrieved_at": schedule["retrieved_at"],
            "book_quote_time": None, "lean_spread_price": side_price if valid_price(side_price) else None,
            "home_handicap": handicap, "home_moneyline": home_ml, "away_moneyline": away_ml},
            **prediction}


def read_today():
    with urlopen(Request(TODAY, headers={"User-Agent": "NBA-spread-research/1"}), timeout=15) as response:
        payload = json.load(response)
    if not isinstance(payload, dict) or not isinstance(payload.get("schedule"), dict):
        raise ValueError("Schedule unavailable")
    games = payload["schedule"].get("data")
    if not isinstance(games, list):
        raise ValueError("Schedule unavailable")
    if any(not isinstance(game, dict) or not isinstance(game.get("game_id"), str) or not game["game_id"]
           for game in games) or len({game["game_id"] for game in games}) != len(games):
        raise ValueError("Ambiguous schedule game IDs")
    return payload


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="mode", required=True)
    today = commands.add_parser("today", help="Read the public pregame slate")
    today.add_argument("--game", help="Select an ESPN game ID")
    manual = commands.add_parser("manual", help="Calculate a user-supplied research scenario")
    for side in ("home", "away"):
        manual.add_argument("--" + side, required=True, help=side.title() + " team name")
        manual.add_argument("--" + side + "-spread-price", type=int, help="American payout on that side of the handicap")
        manual.add_argument("--" + side + "-moneyline", type=int, help="Same-observation American odds")
    manual.add_argument("--team-margin", type=float, help="Unrounded original Team home-minus-away margin")
    manual.add_argument("--darko-margin", type=float, help="Optional unrounded DARKO home-minus-away margin")
    manual.add_argument("--home-handicap", type=float, help="Signed handicap, e.g. -4.5 when home gives 4.5")
    manual.add_argument("--book", help="Sportsbook supplying all prices in this observation")
    manual.add_argument("--tipoff", help="Known tipoff with UTC offset, e.g. 2026-12-06T00:30:00Z")
    args = parser.parse_args()
    if args.mode == "today":
        try:
            payload = read_today()
            games = payload["schedule"]["data"]
            if args.game:
                games = [g for g in games if g.get("game_id") == args.game]
                if len(games) != 1:
                    parser.error("Game ID is missing or ambiguous on today's slate")
            now = datetime.now(timezone.utc)
            result = {"date": payload["date"], "games": [from_game(payload, g, now) for g in games]}
        except (URLError, OSError, ValueError, KeyError, TypeError) as error:
            parser.exit(1, f"Today's pregame data is unavailable: {error}\n")
    else:
        if not args.home.strip() or not args.away.strip() or args.home.strip().casefold() == args.away.strip().casefold():
            parser.error("Supply two different home and away teams")
        if any(v is not None for v in (args.home_moneyline, args.away_moneyline, args.home_handicap, args.home_spread_price, args.away_spread_price)) and not (args.book or "").strip():
            parser.error("Name the single sportsbook supplying this game's line and moneylines with --book")
        if args.tipoff and (timestamp(args.tipoff) or 0) <= datetime.now(timezone.utc).timestamp():
            parser.error("Known tipoff must be a future timestamp with a UTC offset")
        try:
            draft = forecast(args.team_margin, args.home_handicap, args.home_moneyline, args.away_moneyline, args.darko_margin,
                             {"home": args.home_spread_price, "away": args.away_spread_price})
        except ValueError as error:
            parser.error(str(error))
        result = {"home_team": args.home, "away_team": args.away, "tipoff": args.tipoff,
                  "source": "User-supplied scenario (game status and quote timing unverified)",
                  "bookmaker": args.book, "home_handicap": args.home_handicap,
                  "home_moneyline": args.home_moneyline, "away_moneyline": args.away_moneyline,
                  **draft}
    print(json.dumps({"use": "Research draft only", **result}, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
