"""Replay the fixed draft on saved 2026–27 forecasts and explicit DraftKings openers."""
import argparse
import hashlib
import json
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from statistics import mean

from spread_margin_benchmark import saved_score
from spread_opening_benchmark import book_sides, date_interval, phase_margin
from upset_pregame_research_collect import get_json, odds_valid


def run(cache, fetch):
    from backtest_spread_draft import draft_margin, opening_moneylines

    games = {}
    excludes = Counter()
    for month in ("2026-11", "2026-12"):
        def validate_archive(data):
            if data.get("month") != month or not isinstance(data.get("games"), list):
                raise ValueError("Unexpected monthly archive")
        archive = get_json("https://nbapredictions.happybuddha1008.workers.dev/api/archive?month=" + month,
                           cache / (month + ".json"), fetch, validate_archive)
        for g in archive["games"]:
            if not "2026-11-06" <= g["date"] <= "2026-12-04":
                continue
            if g["date"][:7] != month or not g["game_id"].isascii() or not g["game_id"].isdigit():
                raise ValueError("Invalid archive game identity")
            if g["game_id"] in games:
                raise ValueError("Duplicate archive game")
            games[g["game_id"]] = g

    paired = []
    for g in games.values():
        final = g.get("final") or {}
        if (g.get("season_type") != 2 or g.get("cup_final") is not False or g.get("status") != "STATUS_FINAL"
                or not all(type(final.get(k)) is int and final[k] > 0 for k in ("home", "away"))
                or final["home"] == final["away"]):
            excludes["ineligible_final"] += 1
            continue
        team = saved_score(g.get("score"), g)
        darko = saved_score((g.get("darko") or {}).get("score"), g)
        if not team or not darko or team[1] != darko[1]:
            excludes["no_same_time_saved_team_and_darko"] += 1
            continue
        paired.append((g, team[0], darko[0]))

    def load(row):
        g, team, darko = row
        gid = g["game_id"]
        url = f"https://sports.core.api.espn.com/v2/sports/basketball/leagues/nba/events/{gid}/competitions/{gid}/odds?limit=100"
        data = get_json(url, cache / "odds" / (gid + ".json"), fetch, odds_valid)
        sides = book_sides(data, g, "100", "DraftKings")
        if not sides:
            return None
        opening, close = phase_margin(sides, "open"), phase_margin(sides, "close")
        ml = opening_moneylines(sides)
        if opening is None or ml is None:
            return None
        estimates = {"draft": draft_margin(team, opening, *ml), "opening": opening, "team": team, "darko": darko,
                     "team_open_midpoint": (team + opening)/2, "trial_at_open": (team + darko + 2*opening)/4}
        if close is not None:
            estimates["close"] = close
        return (gid, g["date"], g["final"]["home"] - g["final"]["away"], estimates)

    errors, bias, ats, daily = defaultdict(list), defaultdict(list), defaultdict(Counter), defaultdict(list)
    digest = hashlib.sha256()
    with ThreadPoolExecutor(max_workers=4) as pool:
        for row in pool.map(load, sorted(paired, key=lambda r: r[0]["game_id"])):
            if row is None:
                excludes["no_verified_draftkings_open_pair"] += 1
                continue
            gid, day, actual, estimates = row
            digest.update((json.dumps(row, sort_keys=True, separators=(",", ":")) + "\n").encode())
            opening = estimates["opening"]
            for k, estimate in estimates.items():
                error = estimate - actual
                errors[k].append(abs(error))
                bias[k].append(error)
                if k == "close":
                    continue
                delta = estimate - opening
                outcome = ("push" if actual == opening else "no_pick" if abs(delta) < 1e-9 else
                           "correct" if delta * (actual-opening) > 0 else "wrong")
                ats[k][outcome] += 1
            daily[day].append(abs(estimates["draft"]-actual) - abs(opening-actual))
    return {"archive_games": len(games), "exclusions": dict(excludes),
            "matched": len(errors["draft"]), "paired_values_sha256": digest.hexdigest(),
            "models": {k: {"n": len(v), "mae": round(mean(v), 3), "home_bias": round(mean(bias[k]), 3),
                           "ats_vs_opener": dict(ats[k])} for k, v in errors.items() if v},
            "paired_95pct_draft_minus_open": date_interval(daily)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, default=Path("data/cache/spread_draft_replay"))
    parser.add_argument("--fetch", action="store_true", help="Download missing public archives and odds")
    args = parser.parse_args()
    print(json.dumps(run(args.cache, args.fetch), indent=2, allow_nan=False))
