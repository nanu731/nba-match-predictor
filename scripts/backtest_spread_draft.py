"""Development-only backtest of the equal-thirds Team, spread and moneyline draft."""
import argparse
import csv
import io
import json
import math
import subprocess
from collections import Counter, defaultdict
from pathlib import Path
from statistics import NormalDist, mean, stdev

if __package__:
    from .spread_opening_benchmark import book_sides, date_interval, phase_margin
    from .upset_pregame_research_market import home_probability
else:
    from spread_opening_benchmark import book_sides, date_interval, phase_margin
    from upset_pregame_research_market import home_probability


# Sample SD of actual minus opening margin on 1,212 half-point openers in 2023–24.
SIGMA = 13.898734942708304


def valid_price(price):
    return (type(price) in (int, float) and 100 <= abs(price) <= 100000
            and float(price).is_integer())


def moneyline_margin(home_moneyline, away_moneyline):
    if not all(valid_price(price) for price in (home_moneyline, away_moneyline)):
        raise ValueError("Expected a matched pair of valid American moneylines")
    return SIGMA * NormalDist().inv_cdf(home_probability(home_moneyline, away_moneyline))


def draft_margin(team_margin, opening_margin, home_moneyline, away_moneyline):
    if not all(type(x) in (int, float) and math.isfinite(x) for x in (team_margin, opening_margin)):
        raise ValueError("Expected finite Team and sportsbook home margins")
    return (team_margin + opening_margin + moneyline_margin(home_moneyline, away_moneyline)) / 3


def opening_moneylines(sides):
    if not sides or len(sides) != 2:
        return None
    prices = []
    for side in sides:
        field = side.get("open", {}).get("moneyLine", {})
        try:
            price = float(field["american"])
            if not valid_price(price) or float(field.get("alternateDisplayValue", price)) != price:
                return None
        except (TypeError, ValueError, KeyError):
            return None
        prices.append(int(price))
    return tuple(prices)


def ats(estimate, opening, actual):
    if actual == opening:
        return "push"
    if estimate == opening:
        return "no_pick"
    return "correct" if (estimate > opening) == (actual > opening) else "wrong"


def score(rows, intervals=False):
    errors, picks, daily = defaultdict(list), defaultdict(Counter), defaultdict(lambda: defaultdict(list))
    for day, fold, actual, estimates in rows:
        for name, estimate in estimates.items():
            errors[name].append(abs(estimate - actual))
            picks[name][ats(estimate, estimates["opening"], actual)] += 1
        for baseline in ("opening", "midpoint"):
            daily[baseline][day].append(errors["draft"][-1] - errors[baseline][-1])
    report = {
        "games": len(rows),
        "mae_points": {name: round(mean(loss), 3) for name, loss in errors.items()},
        "ats_vs_opening": {name: {k: counter[k] for k in ("correct", "wrong", "no_pick", "push")}
                           for name, counter in picks.items()},
    }
    if intervals:
        report["draft_minus_baseline_mae"] = {
            baseline: {"difference": round(mean(x for slate in days.values() for x in slate), 3),
                       "paired_date_95pct": date_interval(days)}
            for baseline, days in daily.items()
        }
    return report


def compare_prior_ratings(fixtures, validation):
    # R uses the same home/away design matrix and ridge penalties as the opponent benchmark.
    table = io.StringIO()
    writer = csv.writer(table)
    writer.writerow(("game_id", "game_date", "home_id", "away_id", "home_advantage", "closing", "actual"))
    writer.writerows(fixtures)
    result = subprocess.run(["Rscript", "--vanilla", "scripts/spread_prior_ratings.R"],
                            cwd=Path(__file__).resolve().parents[1], input=table.getvalue(),
                            capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(result.stderr)
    ratings = {r["game_id"]: r for r in csv.DictReader(result.stdout.splitlines())}
    if set(ratings) != {row[0] for row in fixtures}:
        raise ValueError("Missing or repeated rating predictions")
    paired = []
    for gid, (day, fold, actual, estimates) in validation.items():
        models = {name: estimates[name] for name in ("opening", "team", "draft")}
        models.update({name: float(ratings[gid][name]) for name in ("prior_closes", "prior_scores")})
        paired.append((day, fold, actual, models))

    def summarize(rows, intervals=False):
        errors, daily = defaultdict(list), defaultdict(lambda: defaultdict(list))
        for day, fold, actual, models in rows:
            for name, margin in models.items():
                errors[name].append(margin - actual)
                if intervals and name != "prior_closes":
                    daily[name][day].append(abs(models["prior_closes"] - actual) - abs(margin - actual))
        summary = {"games": len(rows),
                   "mae_points": {k: round(mean(map(abs, v)), 3) for k, v in errors.items()},
                   "home_bias_points": {k: round(mean(v), 3) for k, v in errors.items()}}
        if intervals:
            summary["paired_date_95pct_prior_closes_minus_baseline_mae"] = {
                name: date_interval(days) for name, days in daily.items()}
        return summary

    return {"development_games": len(fixtures),
            "finals_with_both_training_targets": sum(row[-2] is not None for row in fixtures),
            "all": summarize(paired, intervals=True),
            "by_fold": {fold: summarize([r for r in paired if r[1] == fold])
                        for fold in sorted({r[1] for r in paired})}}


def evaluate(data, odds_dir, prior_ratings=False):
    with (data / "history.csv").open() as history:
        games = {}
        for g in csv.DictReader(history):
            if (g["season"] not in ("2023", "2024") or g["season_type"] != "2" or g["cup_final"] != "FALSE"
                    or g["status"] != "STATUS_FINAL" or g["completed"] != "TRUE"):
                continue
            if g["game_id"] in games:
                raise ValueError("Duplicate fixture " + g["game_id"])
            games[g["game_id"]] = g
    forecasts = {}
    with (data / "score_predictions.csv").open() as predictions:
        for p in csv.DictReader(predictions):
            gid = p["game_id"]
            if p["model"] != "ols" or p["available"] != "TRUE" or gid not in games or games[gid]["season"] != "2024":
                continue
            if gid in forecasts or any(p[k] != games[gid][k] for k in ("game_date", "home_score", "away_score")):
                raise ValueError("Duplicate or mismatched Team prediction " + gid)
            forecasts[gid] = p

    residuals, fixtures, no_conflict = [], [], []
    validation = {}
    missing = defaultdict(Counter)
    for gid, g in games.items():
        training = g["season"] == "2023"
        group = "2023_training" if training else "2024_validation"
        eligible = training or gid in forecasts
        if not eligible:
            missing[group]["no_eligible_team_forecast"] += 1
            if not prior_ratings:
                continue
        path = odds_dir / (gid + ".json")
        has_file = path.is_file()
        sides = book_sides(json.loads(path.read_text()), g) if has_file else None
        closing = phase_margin(sides, "close") if sides else None
        actual = int(g["home_score"]) - int(g["away_score"])
        if prior_ratings:
            if g["neutral_site"] not in ("TRUE", "FALSE"):
                raise ValueError("Unknown venue for " + gid)
            fixtures.append((gid, g["game_date"], g["home_id"], g["away_id"],
                             int(g["neutral_site"] == "FALSE"), closing, actual))
        if not eligible:
            continue
        if not has_file:
            missing[group]["missing_file"] += 1
            continue
        opening = phase_margin(sides, "open") if sides else None
        if opening is None or (training and opening.is_integer()):
            missing[group]["no_eligible_opener"] += 1
            continue
        if training:
            residuals.append(actual - opening)
            continue
        prices = opening_moneylines(sides)
        if prices is None:
            missing[group]["no_opening_moneyline_pair"] += 1
            continue
        if closing is None:
            missing[group]["no_closing_comparison"] += 1
            continue
        p = forecasts[gid]
        team = float(p["home_points"]) - float(p["away_points"])
        ml = moneyline_margin(*prices)
        estimates = dict(team=team, opening=opening, midpoint=(team + opening) / 2,
                         moneyline=ml, draft=draft_margin(team, opening, *prices), closing=closing)
        row = (g["game_date"], p["fold"], actual, estimates)
        validation[gid] = row
        if opening * ml >= 0:
            no_conflict.append(row)

    if prior_ratings:
        return compare_prior_ratings(fixtures, validation)
    rows = validation.values()
    measured_sigma = stdev(residuals) if len(residuals) > 1 else None
    return {
        "training": {"verified_half_point_openers": len(residuals), "measured_sigma": measured_sigma,
                     "frozen_sigma": SIGMA, "reproduces_frozen_scale": measured_sigma == SIGMA},
        "eligible_2024_team_forecasts": len(forecasts),
        "exclusions": dict(missing),
        "all": score(rows, intervals=True),
        "by_fold": {fold: score([r for r in rows if r[1] == fold]) for fold in sorted({p["fold"] for p in forecasts.values()})},
        "sensitivity_excluding_opposite_market_favorites": score(no_conflict, intervals=True),
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, default=Path("data"))
    parser.add_argument("--odds", type=Path, help="Per-game ESPN cache directory")
    parser.add_argument("--prior-ratings", action="store_true",
                        help="Compare ratings fitted to earlier dates' closing margins and final scores")
    args = parser.parse_args()
    print(json.dumps(evaluate(args.data, args.odds or args.data / "cache/upset_pregame/odds",
                              args.prior_ratings), indent=2))
