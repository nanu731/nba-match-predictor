"""Fit on past ATS outcomes and evaluate frozen selections at archived spread prices."""
import argparse
import csv
import io
import json
import math
import subprocess
from collections import defaultdict
from pathlib import Path
from statistics import mean

from backtest_spread_draft import development_inputs, moneyline_margin, valid_price
from replay_spread_draft import replay_inputs
from spread_cover import coefficients, fair_margin, spread_selection
from spread_opening_benchmark import date_interval
from upset_pregame_research_market import home_probability
from verify_spread_draft_inputs import verify

ROOT = Path(__file__).resolve().parents[1]


def fit_weights(rows):
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(("team_gap", "moneyline_gap", "covered"))
    for day, actual, book, team, ml, prices in rows:
        if actual != book:
            writer.writerow((team - book, ml - book, int(actual > book)))
    fit = subprocess.run(["Rscript", "--vanilla", ROOT / "scripts/fit_spread_cover.R"], input=buf.getvalue(),
                         text=True, capture_output=True, check=True)
    team, ml = map(float, fit.stdout.split())
    return {"team": team, "moneyline": ml}


def evaluate(rows_and_fits, minimum_gap=0):
    records = {"every_lean": [], "above_break_even": [], "original_draft": []}
    paired_brier = []
    for row, fit in rows_and_fits:
        day, actual, book, team, ml, prices = row
        fair = fair_margin(team, ml, fit)
        prices = dict(zip(("home", "away"), prices)) if prices else {}
        pick = spread_selection(fair if fair is not None else book, -book, fit, prices)
        if actual != book and prices:
            target = int(actual > book)
            market = home_probability(prices["home"], prices["away"])
            paired_brier.append(((pick["home_cover_probability"] - target)**2, (market - target)**2))
        original = spread_selection((team + ml + book) / 3, -book, fit, prices)
        for name, choice in (("every_lean", pick), ("above_break_even", pick), ("original_draft", original)):
            if not choice["side"] or (name == "above_break_even" and choice["decision"] != "Paper pick"):
                continue
            if choice["edge_points"] < minimum_gap:
                continue
            covered_by = (actual - book) * (1 if choice["side"] == "home" else -1)
            outcome = "win" if covered_by > 0 else "loss" if covered_by < 0 else "push"
            price = choice["price"]
            units = None
            if price is not None:
                payout = price / 100 if price > 0 else 100 / abs(price)
                units = payout if outcome == "win" else -1 if outcome == "loss" else 0
            records[name].append((day, outcome, covered_by, units))
    report = {"eligible_games": len(rows_and_fits), "priced_decisions_for_brier": len(paired_brier),
              "brier_model_and_devigged_spread_price": [round(mean(v), 5) for v in zip(*paired_brier)]}
    for name, picks in records.items():
        wins, losses, pushes = (sum(r[1] == k for r in picks) for k in ("win", "loss", "push"))
        pnl = defaultdict(list)
        for day, _, _, units in picks:
            if units is not None:
                pnl[day].append(units)
        stakes = sum(map(len, pnl.values()))
        net = sum(map(sum, pnl.values()))
        report[name] = {"wins": wins, "losses": losses, "pushes": pushes, "passes": len(rows_and_fits) - len(picks),
                        "cover_pct": round(100 * wins / (wins + losses), 2) if wins + losses else None,
                        "mean_points_above_handicap": round(mean(r[2] for r in picks), 3) if picks else None,
                        "priced_stakes": stakes, "net_units": round(net, 3),
                        "roi_pct": round(100 * net / stakes, 2) if stakes else None,
                        "unit_return_date_95pct": date_interval(pnl)}
    return report


def prospective():
    db = ROOT / "cloudflare"
    sql = (db / "scripts/evaluate-spreads.sql").read_text()
    query = "\n".join(line for line in sql.splitlines() if not line.startswith("--"))
    output = subprocess.check_output([db / "node_modules/.bin/wrangler", "d1", "execute", "nba-predictor",
                                      "--remote", "--command", query, "--json"], cwd=db)
    response, = json.loads(output)
    if not response["success"]:
        raise RuntimeError("Unable to read saved quotes")
    market = next(r for r in response["results"] if r["name"] == "Sportsbook")
    captures = json.loads(market["draft_tracking_games"])
    eligible = []
    fit = coefficients()
    for day, gid, tip, actual, team, h, home_ml, away_ml, hp, ap in captures:
        if (type(h) not in (int, float) or abs(h) > 60 or h * 2 % 1
                or type(team) not in (int, float) or not math.isfinite(team)
                or not all(valid_price(x) for x in (home_ml, away_ml))):
            continue
        prices = (hp, ap) if all(valid_price(x) for x in (hp, ap)) else None
        eligible.append(((day, actual, -h, team, moneyline_margin(home_ml, away_ml), prices), fit))
    return {"tracked_finals": len(captures), **evaluate(eligible)}


def gap_comparison(rows_and_fits):
    results = {}
    for gap in (0, 1, 2, 3):
        scores = evaluate(rows_and_fits, minimum_gap=gap)
        results[gap] = {name: scores[name] for name in ("every_lean", "above_break_even")}
    return {"eligible_games": len(rows_and_fits), "minimum_gap_points": results}


def main(gap_test=False):
    data = ROOT / "data"
    odds, replay = data / "cache/spread_draft_inputs/odds", data / "cache/spread_draft_replay"
    manifest = verify(odds, replay)
    development, *_ = development_inputs(data, odds)
    folds = defaultdict(list)
    for r in development.values():
        e = r.estimates
        folds[r.fold].append((r.day, r.actual, e["opening"], e["team"], e["moneyline"], r.spread_prices))
    past, forward = [], []
    for fold in sorted(folds):
        if past:
            assert max(r[0] for r in past) < min(r[0] for r in folds[fold])
            fit = fit_weights(past)
            forward.extend((row, fit) for row in folds[fold])
        past.extend(folds[fold])
    frozen = fit_weights(past)
    _, _, replay_games = replay_inputs(replay, False)
    recent = [(day, actual, e["opening"], e["team"], 2 * midpoint - e["opening"], prices)
              for _, day, actual, e, midpoint, prices, _ in replay_games]
    assert max(r[0] for r in past) < min(r[0] for r in recent)
    recent_fits = [(r, frozen) for r in recent]
    if gap_test:
        print(json.dumps({"manifest_sha256": manifest["manifest_sha256"], "development_forward": gap_comparison(forward),
                          "recent_replay": gap_comparison(recent_fits)}, indent=2, allow_nan=False))
        return
    print(json.dumps({"manifest_sha256": manifest["manifest_sha256"], "training_games": len(past),
                      "training_decisions": sum(r[1] != r[2] for r in past), "coefficients": frozen,
                      "development_forward": evaluate(forward), "recent_replay": evaluate(recent_fits)},
                     indent=2, allow_nan=False))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--gap-test", action="store_true", help="Compare 0, 1, 2 and 3 point cutoffs offline")
    mode.add_argument("--prospective", action="store_true", help="Grade frozen pregame captures read-only")
    args = parser.parse_args()
    if args.prospective:
        print(json.dumps(prospective(), indent=2, allow_nan=False))
    else:
        main(args.gap_test)
