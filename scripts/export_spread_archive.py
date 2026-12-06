"""Export only the public per-game lines and selected payouts from the frozen 204-game replay."""
import json
from pathlib import Path

from replay_spread_draft import replay_inputs
from spread_cover import coefficients, fair_margin, spread_selection
from verify_spread_draft_inputs import verify


def main():
    data = Path(__file__).resolve().parents[1] / "data"
    cache = data / "cache/spread_draft_replay"
    verify(data / "cache/spread_draft_inputs/odds", cache)
    games = {g["game_id"]: g for month in ("2026-11", "2026-12")
             for g in json.loads((cache / (month + ".json")).read_text())["games"]}
    _, _, rows = replay_inputs(cache, False)
    output = {}
    for gid, day, _, estimates, market_midpoint, payouts, _ in rows:
        game = games[gid]
        book = estimates["opening"]
        model = fair_margin(estimates["team"], 2 * market_midpoint - book, coefficients())
        pick = spread_selection(model, -book, coefficients(), dict(zip(("home", "away"), payouts)) if payouts else {})
        output[gid] = {k: game[k] for k in ("date", "tipoff", "home_id", "away_id")}
        output[gid].update(model_home_handicap=-model, book_home_handicap=-book, side=pick["side"], price=pick.get("price"))
    assert len(output) == 204
    print("{\n" + ",\n".join("  " + json.dumps(gid) + ": " + json.dumps(row) for gid, row in output.items()) + "\n}")


if __name__ == "__main__":
    main()
