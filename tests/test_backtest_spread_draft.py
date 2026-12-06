import csv
import json
import math
import tempfile
import unittest
from pathlib import Path

from scripts.backtest_spread_draft import (
    SIGMA, Observation, ats, draft_margin, evaluate, moneyline_margin, opening_moneylines, score,
)


class DraftBacktestTest(unittest.TestCase):
    def test_devig_home_sign_weight_and_valid_domain(self):
        # A fair −200 / +200 pair gives P(home win) = 2/3 and z = 0.4307272993...
        self.assertAlmostEqual(moneyline_margin(-200, 200), SIGMA * 0.4307272992954574)
        self.assertAlmostEqual(draft_margin(3, 6, -200, 200), (9 + moneyline_margin(-200, 200)) / 3)
        self.assertAlmostEqual(draft_margin(-3, -6, 200, -200), -draft_margin(3, 6, -200, 200))
        self.assertEqual(draft_margin(3, 6, -110, -110), 3)
        for bad in (None, False, math.inf, 99, 100.5, -100001):
            with self.assertRaises(ValueError):
                draft_margin(1, 0, bad, -110)

    def test_opening_moneyline_pair_requires_matching_fields_and_phase(self):
        side = {"open": {"moneyLine": {"american": "-150", "alternateDisplayValue": "-150"},
                         "spread": {"american": "-110"}}, "close": {"moneyLine": {"american": "+130"}}}
        self.assertEqual(opening_moneylines([side, side]), (-150, -150))
        self.assertIsNone(opening_moneylines([side, {"close": side["close"]}]))
        self.assertIsNone(opening_moneylines([side, {"open": {"spread": side["open"]["spread"]}}]))
        side["open"]["moneyLine"]["alternateDisplayValue"] = "+130"
        self.assertIsNone(opening_moneylines([side, side]))

    def test_agreement_and_push_are_separate_from_side_results(self):
        self.assertEqual([ats(estimate, 2, actual) for estimate, actual in [(1, 1), (1, 3), (2, 3), (1, 2), (2, 2)]],
                         ["correct", "wrong", "no_pick", "push", "no_pick"])


    def test_side_payouts_charge_one_unit_and_handle_pushes_and_agreements(self):
        def row(estimate, actual, prices):
            return Observation("2024-11-01", "1", actual, {"draft": estimate, "opening": 0}, None, prices)

        rows = [row(1, 5, (150, -200)), row(-2, -3, (150, -200)), row(1, -1, (150, -200)),
                row(-2, 0, (150, -200)), row(0, 1, (150, -200)), row(1, 5, None)]
        report = score(rows)
        self.assertEqual(report["paper_one_unit_per_pick"]["draft"],
                         {"stakes": 4, "net_units": 1.0, "roi_percent": 25.0})
        self.assertEqual(report["paper_one_unit_per_pick"]["opening"]["stakes"], 0)
        self.assertEqual(report["paired_closing_reference"]["games"], 0)
        self.assertEqual(report["games_with_paired_opening_spread_payouts"], 5)

    def test_missing_close_preserves_forecast_and_partial_payouts_stay_unpriced(self):
        def write_csv(file, row):
            with file.open("w") as output:
                writer = csv.DictWriter(output, fieldnames=row)
                writer.writeheader()
                writer.writerow(row)

        game = dict(game_id="123", game_date="2025-01-02", season="2024", season_type="2", cup_final="FALSE",
                    status="STATUS_FINAL", completed="TRUE", home_score="101", away_score="99", home_id="1", away_id="2")
        def side(team, line, ml):
            return {"team": {"$ref": f"https://example.org/teams/{team}"},
                    "open": {"pointSpread": {"american": line}, "moneyLine": {"american": ml}}}

        item = {"provider": {"id": "58", "name": "ESPN BET"},
                "$ref": "https://example.org/events/123/competitions/123/odds/58",
                "homeTeamOdds": side(1, "-2.5", "-150"), "awayTeamOdds": side(2, "+2.5", "+130")}
        item["homeTeamOdds"]["open"]["spread"] = {"american": "-100"}
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary)
            write_csv(path / "history.csv", game)
            write_csv(path / "score_predictions.csv", dict(game, fold="2", model="ols", available="TRUE",
                                                           home_points=104, away_points=100))
            (path / "123.json").write_text(json.dumps({"items": [item], "count": 1}))
            report = evaluate(path, path)
        self.assertEqual(report["all"]["games"], 1)
        self.assertEqual(report["all"]["paired_closing_reference"]["games"], 0)
        self.assertEqual(report["all"]["paper_one_unit_per_pick"]["draft"]["stakes"], 0)
        self.assertEqual(report["later_two_folds"]["games"], 1)
        self.assertEqual(report["opening_spread_payout_sensitivity"]["missing_paired_payouts"]["games"], 1)
