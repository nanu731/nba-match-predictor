"""Score the fixed DARKO challenger on all paired prospective finals, including exact agreements."""
import json
import subprocess
from collections import Counter, defaultdict
from datetime import datetime
from statistics import mean
from zoneinfo import ZoneInfo

from review_spread_trial import CLOUDFLARE, moneyline_margin, paired_errors, valid_price
from spread_cover import coefficients, fair_margin


def summarize(rows, as_of):
    sizes = Counter()
    daily = defaultdict(Counter)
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
        day = row["game_date"]
        sizes[day] += 1
        for baseline in ("DraftKings", "Current Team blend"):
            daily[baseline][day] += errors["25% DARKO blend"][-1] - errors[baseline][-1]
        close = row.get("closing_handicap")
        if type(close) in (int, float) and abs(close) <= 60 and close * 2 % 1 == 0:
            for name in errors:
                at_close[name].append(errors[name][-1])
            at_close["DraftKings closing"].append(abs(-close - row["actual"]))
    decision = "Collecting regular-season finals"
    bounds = {}
    if as_of >= "2027-04-19":
        decision = "Insufficient paired dates"
        if len(sizes) >= 2:
            dates = sorted(sizes)
            bounds = paired_errors({k: [v[d] for d in dates] for k, v in daily.items()}, [sizes[d] for d in dates])
            decision = ("Qualifies for accuracy review" if all(b["upper_95pct"] < 0 for b in bounds.values())
                        else "Retain current model")
    return {"season_review": decision, "paired_error_bounds": bounds, "game_dates": len(sizes),
            "with_closing_spread": len(at_close["DraftKings closing"]),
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
    SELECT game_date, actual, team, darko, dk_handicap AS handicap, dk_home_ml AS home_ml, dk_away_ml AS away_ml,
      c.payload->>'$.closing_home_handicap' AS closing_handicap
    FROM inputs LEFT JOIN cache c ON c.key='market-close:'||game_date||':'||game_id
      AND c.payload->>'$.bookmaker'='DraftKings' AND c.payload->>'$.closing'=1
      AND c.payload->>'$.game_id'=game_id AND c.payload->>'$.tipoff'=tipoff
      AND c.payload->>'$.home_id'=snapshot->>'$.home_id' AND c.payload->>'$.away_id'=snapshot->>'$.away_id'
    WHERE game_date BETWEEN '2026-12-06' AND '2027-04-11' AND team IS NOT NULL AND dk_handicap IS NOT NULL
      AND json_type(snapshot,'$.darko_margin') IN ('integer','real')"""
    query = "\n".join(line for line in query.splitlines() if not line.startswith("--"))
    response = subprocess.check_output([CLOUDFLARE / "node_modules/.bin/wrangler", "d1", "execute",
        "nba-predictor", "--remote", "--command", query, "--json"], cwd=CLOUDFLARE)
    result, = json.loads(response)
    if not result["success"]:
        raise RuntimeError("Could not read prospective spread inputs")
    print(json.dumps(summarize(result["results"], datetime.now(ZoneInfo("America/New_York")).date().isoformat()), indent=2))
