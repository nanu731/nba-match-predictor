"""Read the live D1 spread trial and apply its frozen, paired uncertainty test."""
import json
import math
import random
import subprocess
from pathlib import Path
from statistics import mean


CLOUDFLARE = Path(__file__).resolve().parents[1] / "cloudflare"
BASELINES = ("Sportsbook", "Team", "DARKO")
CHALLENGER = "Market + models"


def draft_comparison(games):
    """Grade the research draft and its benchmarks on the same DraftKings quotes."""
    if __package__:
        from .backtest_spread_draft import ats, draft_margin, valid_price
    else:
        from backtest_spread_draft import ats, draft_margin, valid_price

    losses = {name: [] for name in ("Equal-thirds draft", "DraftKings", "Team", "DARKO",
                                     "Original trial blend at DraftKings", "Team/DraftKings midpoint")}
    covers = {name: dict(correct=0, wrong=0, no_pick=0, push=0) for name in losses}
    tracked = with_handicap = 0
    for actual, team, darko, captured, handicap, home_ml, away_ml in games:
        tracked += captured
        if not captured or type(handicap) not in (int, float) or abs(handicap) > 60 or handicap * 2 % 1 != 0:
            continue
        with_handicap += 1
        if not all(valid_price(p) for p in (home_ml, away_ml)):
            continue
        book = -handicap
        estimates = {"Equal-thirds draft": draft_margin(team, book, home_ml, away_ml),
                     "DraftKings": book, "Team": team, "DARKO": darko,
                     "Original trial blend at DraftKings": 0.5 * book + 0.25 * team + 0.25 * darko,
                     "Team/DraftKings midpoint": (team + book) / 2}
        for name, estimate in estimates.items():
            losses[name].append(abs(estimate - actual))
            covers[name][ats(estimate, book, actual)] += 1
    return {"use": "Descriptive secondary comparison",
            "primary_matched_finals": len(games), "snapshots_with_tracking": tracked,
            "fresh_draftkings_handicaps": with_handicap, "paired_finals": len(losses["Equal-thirds draft"]),
            "ats_against_draftkings": covers,
            "mean_absolute_error_points": {name: round(mean(errors), 3) if errors else None
                                           for name, errors in losses.items()}}


def review(rows):
    models = {row["name"]: row for row in rows}
    reference = models[CHALLENGER]
    n = reference["matched_finals"]
    blocks = {name: json.loads(models[name]["day_blocks"]) for name in (*BASELINES, CHALLENGER)}
    dates = sorted(blocks[CHALLENGER])
    sizes = [blocks[CHALLENGER][day][0] for day in dates]
    for name, daily in blocks.items():
        if (set(daily) != set(dates) or models[name]["matched_finals"] != n or sum(sizes) != n
                or [daily[d][0] for d in dates] != sizes
                or any(count < 1 or not math.isfinite(loss) or loss < 0 for count, loss in daily.values())):
            raise ValueError("Inconsistent paired date totals")

    report = {"matched_games": n, "game_dates": len(dates),
              "coverage": {k: reference[k] for k in ("regular_season_finals", "captured_finals",
                                                       "missing_line", "missing_team", "missing_darko")},
              "models": {row["name"]: {key: row[key] for key in ("mean_absolute_error_points",
                         "home_margin_bias_points", "covers_correct", "covers_wrong", "market_pushes",
                         "no_side_on_decisive_lines")} for row in rows},
              "paired_errors": {}, "decision": "Awaiting 300 matched games"}
    if "draft_games" in models["Sportsbook"]:
        report["cross_market_draft"] = draft_comparison(json.loads(models["Sportsbook"]["draft_games"]))
    if len(dates) < 2:
        if n >= 300:
            report["decision"] = "Insufficient game dates to measure uncertainty"
        return report

    differences = {name: [blocks[CHALLENGER][day][1] - blocks[name][day][1] for day in dates]
                   for name in BASELINES}
    samples = {name: [] for name in BASELINES}
    rng = random.Random(20261205)
    for _ in range(10000):
        draw = rng.choices(range(len(dates)), k=len(dates))
        games = sum(sizes[i] for i in draw)
        for name, values in differences.items():
            samples[name].append(sum(values[i] for i in draw) / games)
    bounds = {name: sorted(values)[9499] for name, values in samples.items()}
    report["paired_errors"] = {name: {"mean_difference": sum(values) / n, "upper_95pct": bounds[name]}
                               for name, values in differences.items()}
    if n == 300:
        report["decision"] = ("Accuracy criterion met; review coverage before promotion"
                              if all(v < 0 for v in bounds.values()) else "Retain current forecasts")
    return report


if __name__ == "__main__":
    from spread_price_benchmark import trial_price_errors

    sql = (CLOUDFLARE / "scripts/evaluate-spreads.sql").read_text()
    query = "\n".join(line for line in sql.splitlines() if not line.startswith("--"))
    response = subprocess.check_output([CLOUDFLARE / "node_modules/.bin/wrangler", "d1", "execute",
                                       "nba-predictor", "--remote", "--command", query, "--json"], cwd=CLOUDFLARE)
    result, = json.loads(response)
    if not result["success"]:
        raise RuntimeError("Spread trial query failed")
    rows = result["results"]
    report = review(rows)
    market = next(row for row in rows if row["name"] == "Sportsbook")
    report["spread_price_comparison"] = trial_price_errors(json.loads(market["draftkings_half_points"]))
    print(json.dumps(report, indent=2, allow_nan=False))
