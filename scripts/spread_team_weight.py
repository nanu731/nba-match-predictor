"""Offline sensitivity of home-margin MAE to the Team share of a fixed sportsbook blend."""
import json
import math
from collections import defaultdict
from pathlib import Path
from statistics import mean

from backtest_spread_draft import development_inputs
from replay_spread_draft import replay_inputs
from spread_opening_benchmark import date_interval
from verify_spread_draft_inputs import verify

WEIGHTS = (0, 0.10, 1 / 6, 0.25, 1 / 3)


def group_summary(effects):
    return {key: {"games": len(values), "total_change_in_absolute_error": round(sum(values), 3)}
            for key, values in effects.items()}


def analyze(rows):
    """Each row gives date, final home margin, Team, market midpoint and frozen draft."""
    changes = defaultdict(list)
    by_direction = defaultdict(list)
    by_favorite = defaultdict(list)
    by_disagreement = defaultdict(list)
    adjustments = []
    for _, actual, team, market, draft in rows:
        shift = draft - market
        assert math.isclose(shift, (team - market) / 3, abs_tol=1e-10)
        adjustments.append(abs(shift))
        effect = abs(actual - draft) - abs(actual - market)
        changes["helped" if effect < -1e-10 else "hurt" if effect > 1e-10 else "tied"].append(effect)
        by_direction["toward_home" if shift > 0 else "toward_away" if shift < 0 else "none"].append(effect)
        favorite_move = market * shift
        by_favorite["toward_favorite" if favorite_move > 0 else "toward_underdog" if favorite_move < 0 else "neutral"].append(effect)
        gap = abs(team - market)
        band = "under_3" if gap < 3 else "3_to_under_6" if gap < 6 else "at_least_6"
        by_disagreement[band].append(effect)
    weights = {}
    for weight in WEIGHTS:
        errors = []
        daily = defaultdict(list)
        for day, actual, team, market, draft in rows:
            prediction = draft if weight == WEIGHTS[-1] else market + weight * (team - market)
            error = abs(actual - prediction)
            errors.append(error)
            daily[day].append(error - abs(draft - actual))
        weights[str(round(weight, 6))] = {
            "mae": round(mean(errors), 4),
            "difference_from_draft": round(sum(map(sum, daily.values())) / len(rows), 4),
            "paired_date_95pct": date_interval(daily) if weight != WEIGHTS[-1] else [0, 0]}
    return {"games": len(rows), "dates": len({r[0] for r in rows}), "team_weights": weights,
            "mean_absolute_draft_shift": round(mean(adjustments), 4),
            "adding_team_at_one_third": group_summary(changes),
            "by_direction_of_draft_shift": group_summary(by_direction),
            "by_market_favorite": group_summary(by_favorite),
            "by_absolute_team_market_gap": group_summary(by_disagreement)}


def main():
    data = Path(__file__).resolve().parents[1] / "data"
    odds, replay = data / "cache/spread_draft_inputs/odds", data / "cache/spread_draft_replay"
    manifest = verify(odds, replay)
    validation, *_ = development_inputs(data, odds)
    _, _, recent = replay_inputs(replay, False)
    earlier = [(r.day, r.actual, r.estimates["team"], r.estimates["market_midpoint"], r.estimates["draft"])
               for r in validation.values()]
    later = [(day, actual, est["team"], market, est["draft"]) for _, day, actual, est, market, _, _ in recent]
    previous = json.loads((data / "spread_draft_evaluation.json").read_text())
    results = {"manifest_sha256": manifest["manifest_sha256"]}
    for name, rows, reference in (("development", earlier, previous["development"]["all"]),
                                  ("recent", later, previous["replay"]["all_draft_eligible"])):
        assert len(rows) == reference["games"]
        for pos, key in ((2, "team"), (3, "market_midpoint"), (4, "draft")):
            assert round(mean(abs(r[pos] - r[1]) for r in rows), 3) == reference["mae_points"][key]
        results[name] = analyze(rows)
    print(json.dumps(results, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
