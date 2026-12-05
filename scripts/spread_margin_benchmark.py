"""Compare saved score margins on matched games in public /api/archive monthly JSON files.

Example: python3 scripts/spread_margin_benchmark.py --through 2026-12-04 nov.json dec.json
All errors are projected home-minus-away margin less the actual final margin.
"""
import argparse
import json
import math
from collections import defaultdict
from datetime import date, datetime
from pathlib import Path
from statistics import mean


def timestamp(value):
    if not isinstance(value, str):
        return None
    try:
        stamp = datetime.fromisoformat(value.replace("Z", "+00:00"))
        return stamp if stamp.tzinfo else None
    except ValueError:
        return None


def saved_score(score, game):
    if not score or score.get("kind") != "saved" or score.get("target") != "score":
        return None
    if any(score.get(key) != game[key] for key in ("tipoff", "home_id", "away_id")):
        return None
    issued, tip = timestamp(score.get("issued")), timestamp(game["tipoff"])
    margin = score.get("margin")
    if (issued is None or tip is None or issued >= tip or
            type(margin) not in (int, float) or not math.isfinite(margin)):
        return None
    return margin, issued


def summarize(games):
    paired = []
    for game in games:
        team = saved_score(game.get("score"), game)
        darko = saved_score((game.get("darko") or {}).get("score"), game)
        if team and darko:
            actual = game["final"]["home"] - game["final"]["away"]
            paired.append((team[0] - actual, darko[0] - actual, team[1] == darko[1]))
    out = {"finals": len(games), "different_issue_times": sum(not r[2] for r in paired)}
    for label, rows in (("same_issue_time", [r for r in paired if r[2]]), ("all_paired", paired)):
        metrics = {"games": len(rows)}
        if rows:
            for model, errors in (("team", [r[0] for r in rows]),
                                  ("darko", [r[1] for r in rows]),
                                  ("equal_blend", [(r[0] + r[1]) / 2 for r in rows])):
                metrics[model] = dict(mae=round(mean(map(abs, errors)), 3),
                                      bias=round(mean(errors), 3),
                                      rmse=round(math.sqrt(mean(e * e for e in errors)), 3))
        out[label] = metrics
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--through", type=date.fromisoformat, required=True)
    parser.add_argument("archives", type=Path, nargs="+")
    args = parser.parse_args()
    months = defaultdict(list)
    seen = set()
    for path in args.archives:
        archive = json.loads(path.read_text())
        for game in archive["games"]:
            if game["date"][:7] != archive["month"]:
                raise ValueError(f"Unexpected game month in {path}")
            if date.fromisoformat(game["date"]) > args.through:
                continue
            game_id = game["game_id"]
            if game_id in seen:
                raise ValueError(f"Repeated game {game_id} across input archives")
            seen.add(game_id)
            final = game.get("final") or {}
            if (game.get("status") == "STATUS_FINAL" and game.get("season_type") == 2
                    and game.get("cup_final") is False and
                    all(type(final.get(side)) is int and final[side] > 0 for side in ("home", "away"))
                    and final["home"] != final["away"]):
                months[archive["month"]].append(game)
    output = {month: summarize(games) for month, games in sorted(months.items())}
    output["combined"] = summarize([game for games in months.values() for game in games])
    print(json.dumps(output, indent=2))


if __name__ == "__main__":
    main()
