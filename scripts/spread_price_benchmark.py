"""Does the price on each side improve an opening spread? Development seasons only."""
import argparse
import csv
import json
import math
from collections import Counter, defaultdict
from pathlib import Path
from statistics import NormalDist, mean, stdev

from spread_opening_benchmark import book_sides, date_interval, phase_margin
from upset_pregame_research_market import home_probability


def margin_shift(home, away, sigma):
    return sigma * NormalDist().inv_cdf(home_probability(home, away))


def price_shift(sides, sigma):
    prices = []
    for side in sides:
        field = side.get("open", {}).get("spread", {})
        try:
            price = float(field["american"])
            if float(field.get("alternateDisplayValue", price)) != price:
                return None
        except (KeyError, TypeError, ValueError):
            return None
        if not math.isfinite(price) or abs(price) < 100:
            return None
        prices.append(price)
    return margin_shift(*prices, sigma)


def trial_price_errors(games):
    # Scale fixed from 2023–24 opening errors before the first live price capture.
    sigma = 13.898734942708304
    original, adjusted = [], []
    for market, actual, home, away in games:
        if not all(type(p) is int and 100 <= abs(p) <= 100000 for p in (home, away)):
            continue
        original.append(abs(market - actual))
        adjusted.append(abs(market + margin_shift(home, away, sigma) - actual))
    return {"draftkings_half_point_games": len(games), "paired_price_games": len(adjusted),
            "sportsbook_mae_points": round(mean(original), 3) if original else None,
            "adjusted_mae_points": round(mean(adjusted), 3) if adjusted else None}


def evaluate(data):
    with (data / "score_predictions.csv").open() as f:
        team = {r["game_id"]: r for r in csv.DictReader(f) if r["model"] == "ols" and r["available"] == "TRUE"}
    with (data / "history.csv").open() as f:
        games = list(csv.DictReader(f))
    residuals, validation = [], []
    exclusions = Counter()
    for g in games:
        season, gid = g["season"], g["game_id"]
        if (season not in ("2023", "2024") or g["season_type"] != "2" or g["cup_final"] != "FALSE"
                or g["status"] != "STATUS_FINAL" or g["completed"] != "TRUE" or (season == "2024" and gid not in team)):
            continue
        path = data / "cache/upset_pregame/odds" / (gid + ".json")
        sides = book_sides(json.loads(path.read_text()), g) if path.exists() else None
        opening = phase_margin(sides, "open") if sides else None
        if opening is None or opening.is_integer():
            exclusions[season + "_no_paired_half_point_opener"] += 1
            continue
        actual = int(g["home_score"]) - int(g["away_score"])
        if season == "2023":
            residuals.append(actual - opening)
        else:
            validation.append((g, actual, opening, sides, team[gid]))

    sigma = stdev(residuals)
    groups, daily = defaultdict(list), defaultdict(list)
    for g, actual, opening, sides, p in validation:
        shift = price_shift(sides, sigma)
        if shift is None:
            exclusions["2024_missing_paired_prices"] += 1
            continue
        if any(p[key] != g[key] for key in ("game_date", "home_score", "away_score")):
            raise ValueError("Mismatched Team forecast " + g["game_id"])
        model = float(p["home_points"]) - float(p["away_points"])
        adjusted = opening + shift
        row = dict(opening=abs(opening-actual), adjusted=abs(adjusted-actual), team=abs(model-actual),
                   blend=abs((opening+model)/2-actual), adjusted_blend=abs((adjusted+model)/2-actual))
        daily[g["game_date"]].append(row["adjusted"] - row["opening"])
        both_at_most_even = all(float(side["open"]["spread"]["american"]) <= 100 for side in sides)
        for key in ("all", p["fold"], "both_pay_at_most_even" if both_at_most_even else "one_pays_plus_money"):
            groups[key].append((row, shift))
    return {"training_games": len(residuals), "training_sigma": sigma, "exclusions": dict(exclusions),
            "date_bootstrap_95pct_adjusted_minus_open_mae": date_interval(daily),
            "validation": {k: {"games": len(rows), "unequal_prices": sum(s != 0 for _, s in rows),
                               "mae": {m: round(mean(r[m] for r, _ in rows), 3) for m in rows[0][0]}}
                           for k, rows in groups.items()}}


if __name__ == "__main__":
    def price(value):
        return {"open": {"spread": {"american": value}}}

    home, away = price(-115), price(-105)
    assert price_shift([home, home], 13) == 0
    assert price_shift([home, away], 13) > 0
    assert math.isclose(price_shift([home, away], 13), -price_shift([away, home], 13))
    assert price_shift([home, {}], 13) is None
    sample = trial_price_errors([(4.5, 6, -116, -104), (-2.5, -3, -110, -110), (5.5, 10, None, -110)])
    assert sample["paired_price_games"] == 2 and sample["sportsbook_mae_points"] == 1
    assert sample["adjusted_mae_points"] < 1 and trial_price_errors([])["adjusted_mae_points"] is None
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, default=Path("data"))
    print(json.dumps(evaluate(parser.parse_args().data), indent=2))
