"""Development comparison of 2024–25 Team forecasts and archived ESPN BET spreads."""
import argparse
import csv
import json
import math
import random
from collections import Counter, defaultdict
from pathlib import Path
from statistics import mean
from urllib.parse import urlsplit


def book_sides(payload, game, provider_id="58", provider_name="ESPN BET"):
    items = payload["items"]
    if payload["count"] != len(items):
        raise ValueError("Incomplete odds response")
    book = [i for i in items if str(i["provider"]["id"]) == provider_id
            and i["provider"]["name"].casefold() == provider_name.casefold()]
    if len(book) != 1:
        return None
    item = book[0]
    game_id = game["game_id"]
    if not urlsplit(item.get("$ref", "")).path.endswith(f"/events/{game_id}/competitions/{game_id}/odds/{provider_id}"):
        raise ValueError("Odds belong to a different game")
    sides = [item.get(side + "TeamOdds", {}) for side in ("home", "away")]
    for side, odds in zip(("home", "away"), sides):
        team_path = urlsplit(odds.get("team", {}).get("$ref", "")).path
        if not team_path.endswith("/teams/" + game[side + "_id"]):
            raise ValueError("Odds belong to a different team")

    return sides


def phase_margin(sides, phase):
    numbers = []
    for odds in sides:
        # ESPN's pointSpread.american is the signed handicap. spread.american is the payout.
        line = odds.get(phase, {}).get("pointSpread", {})
        try:
            value = float(line["american"])
            if float(line.get("alternateDisplayValue", value)) != value:
                return None
        except (KeyError, TypeError, ValueError):
            return None
        if not math.isfinite(value) or abs(value) > 60 or not (2 * value).is_integer():
            return None
        numbers.append(value)
    return -numbers[0] if numbers[0] == -numbers[1] else None


def book_margins(payload, game):
    sides = book_sides(payload, game)
    return (phase_margin(sides, "open"), phase_margin(sides, "close")) if sides else (None, None)


def evaluate(predictions, history, odds_dir):
    games = {g["game_id"]: g for g in history if g["season"] == "2024" and g["season_type"] == "2"
             and g["status"] == "STATUS_FINAL" and g["completed"] == "TRUE" and g["cup_final"] == "FALSE"}
    matched, seen, missing = [], set(), Counter()
    daily = defaultdict(list)
    for p in predictions:
        gid = p["game_id"]
        if p["model"] != "ols" or p["available"] != "TRUE" or gid not in games:
            continue
        g = games[gid]
        if gid in seen or any(p[key] != g[key] for key in ("game_date", "home_score", "away_score")):
            raise ValueError(f"Duplicate or mismatched prediction {gid}")
        seen.add(gid)
        try:
            opening, closing = book_margins(json.loads((odds_dir / (gid + ".json")).read_text()), g)
        except FileNotFoundError:
            missing["missing_file"] += 1
            continue
        if opening is None:
            missing["no_verified_open"] += 1
            continue
        team = float(p["home_points"]) - float(p["away_points"])
        if not math.isfinite(team):
            raise ValueError(f"Invalid Team margin {gid}")
        actual = int(p["home_score"]) - int(p["away_score"])
        matched.append((p["fold"], actual, team, opening, closing))
        daily[g["game_date"]].append(abs((team + opening) / 2 - actual) - abs(opening - actual))

    def score(rows):
        if not rows:
            return {"games": 0}
        errors, ats = defaultdict(list), Counter()
        for _, actual, team, opening, closing in rows:
            for name, estimate in (("team", team), ("opening", opening), ("blend", (opening + team) / 2)):
                errors[name].append(abs(estimate - actual))
            # Shrinking halfway to the line leaves the chosen side the same.
            direction = (team - opening) * (actual - opening)
            outcome = ("push" if actual == opening else "no_pick" if team == opening
                       else "correct" if direction > 0 else "wrong")
            ats[outcome] += 1
            if closing is not None:
                errors["opening_on_paired_closes"].append(abs(opening - actual))
                errors["closing_on_paired_closes"].append(abs(closing - actual))
        return {"games": len(rows), "paired_closes": len(errors.get("closing_on_paired_closes", [])),
                "mae_points": {k: round(mean(v), 3) for k, v in errors.items()}, "ats_vs_open": dict(ats)}

    return {"eligible_team_forecasts": len(seen), "exclusions": dict(missing), "all": score(matched),
            "date_bootstrap_95pct_blend_minus_open_mae": date_interval(daily),
            "by_validation_fold": {fold: score([r for r in matched if r[0] == fold])
                                   for fold in sorted({r[0] for r in matched})}}


def date_interval(daily):
    # Give each game equal weight while keeping a date's slate together on resampling.
    if len(daily) < 2:
        return None
    blocks = [(sum(daily[day]), len(daily[day])) for day in sorted(daily)]
    rng = random.Random(20261205)
    samples = []
    for _ in range(10000):
        draw = rng.choices(blocks, k=len(blocks))
        samples.append(sum(error for error, _ in draw) / sum(n for _, n in draw))
    samples.sort()
    return [round(samples[i], 3) for i in (249, 9749)]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, default=Path("data"))
    parser.add_argument("--odds", type=Path, default=Path("data/cache/upset_pregame/odds"))
    args = parser.parse_args()
    with (args.data / "score_predictions.csv").open() as predictions, (args.data / "history.csv").open() as history:
        print(json.dumps(evaluate(csv.DictReader(predictions), csv.DictReader(history), args.odds), indent=2))
