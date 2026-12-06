"""Read the live D1 spread trial and apply its frozen, paired uncertainty test."""
import json
import math
import random
import subprocess
from pathlib import Path


CLOUDFLARE = Path(__file__).resolve().parents[1] / "cloudflare"
BASELINES = ("Sportsbook", "Team", "DARKO")
CHALLENGER = "Market + models"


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
