"""Replay the fixed draft on saved 2026–27 forecasts and explicit DraftKings openers."""
import argparse
import hashlib
import json
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from spread_margin_benchmark import saved_score, timestamp
from spread_opening_benchmark import book_sides, phase_margin
from upset_pregame_research_collect import get_json, odds_valid


def replay_inputs(cache, fetch):
    from backtest_spread_draft import draft_margin, moneyline_margin, opening_moneylines, opening_prices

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
        if not team:
            excludes["no_pregame_team"] += 1
            continue
        if not darko or darko[1] != team[1]:
            excludes["darko_missing" if not darko else "different_issue_times"] += 1
            darko = None
        paired.append((g, team, darko))

    def load(row):
        g, (team, issued), darko = row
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
        estimates = {"draft": draft_margin(team, opening, *ml), "opening": opening, "team": team,
                     "team_open_midpoint": (team + opening)/2}
        if darko is not None:
            estimates["darko"] = darko[0]
            estimates["trial_at_open"] = (team + darko[0] + 2*opening)/4
        if close is not None:
            estimates["close"] = close
        market_midpoint = (opening + moneyline_margin(*ml))/2
        return (gid, g["date"], g["final"]["home"] - g["final"]["away"], estimates,
                market_midpoint, opening_prices(sides, "spread"),
                (timestamp(g["tipoff"]) - issued).total_seconds()/60)

    with ThreadPoolExecutor(max_workers=4) as pool:
        rows = list(pool.map(load, sorted(paired, key=lambda r: r[0]["game_id"])))
    excludes["no_verified_draftkings_open_pair"] += rows.count(None)
    eligible = [r for r in rows if r is not None]
    return len(games), dict(excludes), eligible


def run(cache, fetch):
    count, excludes, eligible = replay_inputs(cache, fetch)
    return {"archive_games": count, "exclusions": excludes,
            "common": summarize([r for r in eligible if "darko" in r[3]], include_darko=True),
            "all_draft_eligible": summarize(eligible)}


def summarize(rows, include_darko=False):
    from backtest_spread_draft import Observation, handicap_diagnostics, score

    digest = hashlib.sha256()
    observations, horizons = [], []
    for gid, day, actual, estimates, market_midpoint, prices, horizon in rows:
        digest.update((json.dumps((gid, day, actual, estimates), sort_keys=True, separators=(",", ":")) + "\n").encode())
        horizons.append(horizon)
        methods = {k: v for k, v in estimates.items() if k not in ("close", "team_open_midpoint")}
        if not include_darko:
            methods.pop("darko", None)
            methods.pop("trial_at_open", None)
        methods.update(midpoint=estimates["team_open_midpoint"], market_midpoint=market_midpoint)
        observations.append(Observation(day, "replay", actual, methods, estimates.get("close"), prices))
    return {**score(observations, intervals=True), "preregistered_values_sha256": digest.hexdigest(),
            "exploratory_by_opening_handicap": handicap_diagnostics(observations),
            "team_minutes_before_tip": [round(min(horizons), 2), round(max(horizons), 2)] if horizons else None}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, default=Path("data/cache/spread_draft_replay"))
    parser.add_argument("--fetch", action="store_true", help="Download missing public archives and odds")
    args = parser.parse_args()
    print(json.dumps(run(args.cache, args.fetch), indent=2, allow_nan=False))
