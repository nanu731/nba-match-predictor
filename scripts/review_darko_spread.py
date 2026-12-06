"""Score the fixed DARKO challenger on all paired prospective finals, including exact agreements."""
import json
import subprocess
from statistics import mean

from review_spread_trial import CLOUDFLARE, moneyline_margin, valid_price
from spread_cover import coefficients, fair_margin


def summarize(rows):
    errors = {name: [] for name in ("DraftKings", "Current Team blend", "25% DARKO blend")}
    at_close = {name: [] for name in (*errors, "DraftKings closing")}
    for row in rows:
        if not all(valid_price(row[key]) for key in ("home_ml", "away_ml")):
            continue
        book = -row["handicap"]
        if abs(book) > 60 or (2 * book) % 1:
            continue
        ml = moneyline_margin(row["home_ml"], row["away_ml"])
        estimates = [book, fair_margin(row["team"], ml, coefficients()), .25 * row["darko"] + .75 * ml]
        for losses, estimate in zip(errors.values(), estimates):
            losses.append(abs(estimate - row["actual"]))
        close = row.get("closing_handicap")
        if type(close) in (int, float) and abs(close) <= 60 and close * 2 % 1 == 0:
            for name in errors:
                at_close[name].append(errors[name][-1])
            at_close["DraftKings closing"].append(abs(-close - row["actual"]))
    return {"with_closing_spread": len(at_close["DraftKings closing"]),
            "matched_closing_mae": {k: round(mean(v), 3) if v else None for k, v in at_close.items()},
            "paired_finals": len(errors["DraftKings"]), "mean_absolute_error_points": {
        name: round(mean(losses), 3) if losses else None for name, losses in errors.items()}}


if __name__ == "__main__":
    # Reuse the trial's verified final and snapshot joins before its cohort limit.
    sql = (CLOUDFLARE / "scripts/evaluate-spreads.sql").read_text()
    inputs, boundary, _ = sql.partition("), matched AS (")
    if not boundary:
        raise ValueError("Review the frozen trial's inputs query before grading")
    query = inputs + """)
    SELECT actual, team, darko, dk_handicap AS handicap, dk_home_ml AS home_ml, dk_away_ml AS away_ml,
      c.payload->>'$.closing_home_handicap' AS closing_handicap
    FROM inputs LEFT JOIN cache c ON c.key='market-close:'||game_date||':'||game_id
      AND c.payload->>'$.bookmaker'='DraftKings' AND c.payload->>'$.closing'=1
      AND c.payload->>'$.game_id'=game_id AND c.payload->>'$.tipoff'=tipoff
      AND c.payload->>'$.home_id'=snapshot->>'$.home_id' AND c.payload->>'$.away_id'=snapshot->>'$.away_id'
    WHERE game_date >= '2026-12-06' AND team IS NOT NULL AND dk_handicap IS NOT NULL
      AND json_type(snapshot,'$.darko_margin') IN ('integer','real')"""
    query = "\n".join(line for line in query.splitlines() if not line.startswith("--"))
    response = subprocess.check_output([CLOUDFLARE / "node_modules/.bin/wrangler", "d1", "execute",
        "nba-predictor", "--remote", "--command", query, "--json"], cwd=CLOUDFLARE)
    result, = json.loads(response)
    if not result["success"]:
        raise RuntimeError("Could not read prospective spread inputs")
    print(json.dumps(summarize(result["results"]), indent=2))
