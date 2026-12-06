"""Evaluate the fixed cover blend on 2025–26 using only earlier seasons to fit Team."""
import csv
import json
import subprocess
from collections import defaultdict
from io import StringIO
from pathlib import Path
from statistics import mean

from backtest_spread_draft import moneyline_margin, opening_moneylines
from spread_cover import coefficients, fair_margin
from spread_opening_benchmark import book_sides, phase_margin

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


def main():
    replay = subprocess.check_output(["Rscript", "-"], cwd=ROOT, input=TEAM_REPLAY, text=True)
    team = {r["game_id"]: float(r["margin"]) for r in csv.DictReader(StringIO(replay))}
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
                forecasts = (opening, team[gid], ml, fair_margin(team[gid], ml, coefficients()))
                scores[provider["name"]].append([abs(actual-x) for x in forecasts])
    for book, rows in scores.items():
        print(book, len(rows), "opener / Team / moneyline / cover blend MAE:",
              *(round(mean(col), 3) for col in zip(*rows)))


if __name__ == "__main__":
    main()
