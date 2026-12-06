"""Read the live D1 spread trial and apply its frozen, paired uncertainty test."""
import json
import math
import random
import subprocess
from collections import defaultdict
from pathlib import Path
from statistics import mean

if __package__:
    from .backtest_spread_draft import Observation, ats, draft_margin, moneyline_margin, score, valid_price
else:
    from backtest_spread_draft import Observation, ats, draft_margin, moneyline_margin, score, valid_price


CLOUDFLARE = Path(__file__).resolve().parents[1] / "cloudflare"
BASELINES = ("Sportsbook", "Team", "DARKO")
CHALLENGER = "Market + models"


def draft_comparison(games):
    """Grade the research draft and its benchmarks on the same DraftKings quotes."""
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


def paired_errors(differences, sizes):
    """Resample whole game dates, weighting each sampled game equally."""
    samples = {name: [] for name in differences}
    rng = random.Random(20261205)
    for _ in range(10000):
        draw = rng.choices(range(len(sizes)), k=len(sizes))
        games = sum(sizes[i] for i in draw)
        for name, values in differences.items():
            samples[name].append(sum(values[i] for i in draw) / games)
    return {name: {"mean_difference": sum(values) / sum(sizes), "upper_95pct": sorted(samples[name])[9499]}
            for name, values in differences.items()}


def prospective_draft(games):
    """Use the first 300 eligible finals ordered by tipoff then game ID in the query."""
    names = {"opening": "DraftKings", "team": "Team", "midpoint": "Team/DraftKings midpoint",
             "market_midpoint": "DraftKings spread/moneyline midpoint", "draft": "Equal-thirds draft"}
    rows, last_game = [], None
    eligible = with_team = with_line = with_markets = 0
    for day, game_id, tipoff, actual, team, handicap, home_ml, away_ml, home_price, away_price in games:
        has_team = type(team) in (int, float) and math.isfinite(team)
        with_team += has_team
        if type(handicap) not in (int, float) or abs(handicap) > 60 or handicap * 2 % 1 != 0:
            continue
        with_line += 1
        if not all(valid_price(p) for p in (home_ml, away_ml)):
            continue
        with_markets += 1
        if not has_team:
            continue
        eligible += 1
        if eligible > 300:
            continue
        book = -handicap
        estimates = dict(opening=book, team=team, midpoint=(team + book) / 2,
                         market_midpoint=(book + moneyline_margin(home_ml, away_ml)) / 2,
                         draft=draft_margin(team, book, home_ml, away_ml))
        prices = (home_price, away_price) if all(valid_price(p) for p in (home_price, away_price)) else None
        rows.append(Observation(day, "prospective", actual, estimates, None, prices))
        last_game = {"game_id": game_id, "tipoff_utc": tipoff}

    scores = score(rows)
    models = {name: {"mae_points": scores["mae_points"].get(key),
                     "home_bias_points": scores["home_bias_points"].get(key),
                     "ats_vs_captured_dk": scores["ats_vs_opening"].get(key, dict(correct=0, wrong=0, no_pick=0, push=0)),
                     "paper_one_unit_per_pick": scores["paper_one_unit_per_pick"].get(key, dict(stakes=0, net_units=0, roi_percent=None))}
              for key, name in names.items()}
    sizes, daily = defaultdict(int), defaultdict(lambda: defaultdict(float))
    for row in rows:
        sizes[row.day] += 1
        draft_loss = abs(row.estimates["draft"] - row.actual)
        for key, estimate in row.estimates.items():
            if key != "draft":
                daily[names[key]][row.day] += draft_loss - abs(estimate - row.actual)
    days = sorted(sizes)
    differences = {name: [loss[day] for day in days] for name, loss in daily.items()}
    bounds = paired_errors(differences, [sizes[day] for day in days]) if len(days) >= 2 else {}
    decision = "Awaiting 300 draft-eligible games"
    if len(rows) == 300:
        if len(days) < 2:
            decision = "Insufficient game dates to measure uncertainty"
        elif all(b["upper_95pct"] < 0 for b in bounds.values()):
            decision = "Accuracy criterion met; eligible for manual review only"
        else:
            decision = "Keep draft in research"
    return {"coverage": {"tracked_finals": len(games), "with_team_margin": with_team,
                         "with_fresh_draftkings_spread": with_line, "with_paired_draftkings_markets": with_markets,
                         "draft_eligible_finals": eligible, "evaluated_finals": len(rows),
                         "evaluated_with_paired_spread_payouts": scores["games_with_paired_opening_spread_payouts"]},
            "last_evaluated_game": last_game, "game_dates": len(days), "models": models,
            "paired_draft_minus_baseline_mae": bounds, "decision": decision,
            "paper_basis": "Hypothetical one unit risked at the chosen side's captured DraftKings spread payout."}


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
    if "draft_tracking_games" in models["Sportsbook"]:
        report["all_draft_eligible"] = prospective_draft(json.loads(models["Sportsbook"]["draft_tracking_games"]))
    if len(dates) < 2:
        if n >= 300:
            report["decision"] = "Insufficient game dates to measure uncertainty"
        return report

    differences = {name: [blocks[CHALLENGER][day][1] - blocks[name][day][1] for day in dates]
                   for name in BASELINES}
    report["paired_errors"] = paired_errors(differences, sizes)
    if n == 300:
        report["decision"] = ("Accuracy criterion met; review coverage before promotion"
                              if all(v["upper_95pct"] < 0 for v in report["paired_errors"].values()) else "Retain current forecasts")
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
