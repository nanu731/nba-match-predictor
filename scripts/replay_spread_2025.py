"""Evaluate the fixed cover blend on 2025–26 using only earlier seasons to fit Team."""
import csv
import json
import subprocess
from collections import defaultdict
from io import StringIO
from pathlib import Path

from backtest_spread_draft import SIGMA, Observation, development_inputs, moneyline_margin, opening_moneylines, opening_prices, score
from spread_cover import coefficients, fair_margin
from spread_opening_benchmark import book_sides, date_interval, phase_margin
from spread_price_benchmark import margin_shift
from statistics import mean, median

ROOT = Path(__file__).resolve().parents[1]
TEAM_REPLAY = """
source("R/model.R")
source("R/score_model.R")
games <- model_games(read.csv("data/history.csv"))
features <- build_score_features(subset(games, completed & !cup_final))
train <- subset(features, score_eligible & game_date < as.Date("2025-07-01"))
test <- subset(features, score_eligible & game_date > as.Date("2025-07-01"))
stopifnot(max(train$game_date) < min(test$game_date))
points <- predict_score_candidate(fit_score_candidate("ols", train), test)
write.csv(data.frame(game_id=test$game_id, margin=points[,1]-points[,2]), row.names=FALSE)
"""


def price_adjustment(rows):
    groups = defaultdict(list)
    for r in rows:
        opening = r.estimates["opening"]
        if not r.spread_prices or opening.is_integer():
            continue
        adjusted = opening + margin_shift(*r.spread_prices, SIGMA)
        errors = (r.day, abs(opening-r.actual), abs(adjusted-r.actual))
        groups["all"].append(errors)
        groups["plus-money" if max(r.spread_prices) > 100 else "even-or-shorter"].append(errors)
    for label, games in groups.items():
        daily = defaultdict(list)
        for day, original, adjusted in games:
            daily[day].append(adjusted-original)
        print(label, len(games), "opening / price-adjusted MAE:",
              *(round(mean(col), 3) for col in list(zip(*games))[1:]),
              "paired difference 95% interval:", date_interval(daily))


def main():
    replay = subprocess.check_output(["Rscript", "-"], cwd=ROOT, input=TEAM_REPLAY, text=True)
    team = {r["game_id"]: float(r["margin"]) for r in csv.DictReader(StringIO(replay))}
    data = ROOT / "data"
    earlier, *_ = development_inputs(data, data / "cache/spread_draft_inputs/odds")
    assert max(r.day for r in earlier.values()) < "2025-07-01"
    offset = median(r.actual - fair_margin(r.estimates["team"], r.estimates["moneyline"], coefficients())
                    for r in earlier.values())
    print("Earlier games and frozen home-margin offset:", len(earlier), offset)
    scores = defaultdict(list)
    with (ROOT / "data/history.csv").open() as history:
        for game in csv.DictReader(history):
            gid = game["game_id"]
            if gid not in team:
                continue
            payload = json.loads((ROOT / f"data/cache/upset_pregame/odds/{gid}.json").read_text())
            for item in payload["items"]:
                provider = item["provider"]
                if provider["name"] not in ("ESPN BET", "DraftKings"):
                    continue
                sides = book_sides(payload, game, str(provider["id"]), provider["name"])
                opening, prices = phase_margin(sides, "open"), opening_moneylines(sides)
                if opening is None or prices is None:
                    continue
                ml = moneyline_margin(*prices)
                actual = int(game["home_score"]) - int(game["away_score"])
                forecasts = dict(opening=opening, team=team[gid], moneyline=ml, blend=fair_margin(team[gid], ml, coefficients()))
                forecasts["corrected_blend"] = forecasts["blend"] + offset
                scores[provider["name"]].append(Observation(game["game_date"], "2025", actual, forecasts, phase_margin(sides, "close"), opening_prices(sides, "spread")))
    for book, rows in scores.items():
        report = score(rows)
        print(book, len(rows), "MAE:", report["mae_points"])
        differences = defaultdict(list)
        for r in rows:
            differences[r.day].append(abs(r.estimates["corrected_blend"]-r.actual)-abs(r.estimates["blend"]-r.actual))
        print("Corrected minus original MAE, paired 95% interval:", date_interval(differences))
        matched = [r for r in rows if r.closing is not None]
        if matched:
            daily = defaultdict(list)
            for r in matched:
                daily[r.day].append(abs(r.closing-r.actual)-abs(r.estimates["opening"]-r.actual))
            print("Matched closing comparison:", report["paired_closing_reference"],
                  "mean absolute line movement:", round(mean(abs(r.closing-r.estimates["opening"]) for r in matched), 3),
                  "close minus open error 95% interval:", date_interval(daily))
        price_adjustment(rows)
        for gap in (0, 1, 2, 3):
            priced = [r for r in rows if r.spread_prices and abs(r.estimates["blend"] - r.estimates["opening"]) >= gap]
            if priced:
                grouped = score(priced)
                print("Minimum gap", gap, grouped["ats_vs_opening"]["blend"], grouped["paper_one_unit_per_pick"]["blend"])


if __name__ == "__main__":
    main()
