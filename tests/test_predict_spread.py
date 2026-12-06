import unittest
from datetime import datetime, timezone

from scripts.predict_spread import forecast, from_game


class SpreadDraftTest(unittest.TestCase):
    def setUp(self):
        self.now = datetime(2026, 12, 5, 23, tzinfo=timezone.utc)
        self.expires = (self.now.timestamp() + 500) * 1000
        self.payload = {"date": "2026-12-05", "server_time": "2026-12-05T22:59:59Z",
                        "predictions_ready": True, "inputs_updated_at": "2026-12-05T22:54:00Z",
                        "team_valid_until": self.expires,
                        "schedule": {"retrieved_at": "2026-12-05T22:55:00Z", "stale": False, "error": None}}
        self.game = {"game_id": "abc", "game_date": "2026-12-05", "tipoff_utc": "2026-12-06T00:30:00Z",
                     "home_id": "8", "away_id": "2", "home_team": "Home", "away_team": "Away",
                     "status": "STATUS_SCHEDULED", "completed": False, "neutral_site": False,
                     "season_type": 2, "cup_final": False,
                     "market": {"bookmaker": "DraftKings", "home_moneyline": -110, "away_moneyline": -110},
                     "betting_lines": {"bookmaker": "DraftKings", "home_spread": -4.5,
                                      "spread_moneylines": {"home": -110, "away": -110}, "spread_prices": {"home": -105, "away": -115}},
                     "prediction": {"available": True, "score": {"available": True, "margin": 1.23456}},
                     "darko_prediction": {"available": True, "valid_until": self.expires,
                                          "score": {"available": True, "margin": 2.25}}}

    def run_game(self):
        return from_game(self.payload, self.game, self.now)

    def test_current_paired_quote_and_comparators_keep_sign_and_precision(self):
        result = self.run_game()
        margins = result["home_margins"]
        self.assertAlmostEqual(margins["Equal-thirds draft"], (1.23456 + 4.5) / 3)
        self.assertAlmostEqual(margins["Team/sportsbook midpoint"], (1.23456 + 4.5) / 2)
        self.assertAlmostEqual(margins["Existing trial formula at this quote"], 4.5 / 2 + (1.23456 + 2.25) / 4)
        self.assertEqual(result["cover_side"], "away")
        self.assertEqual((result["spread_cover"]["side"], result["spread_cover"]["handicap"],
                          result["spread_cover"]["price"]), ("away", 4.5, -115))
        self.assertIsNone(result["quote"]["book_quote_time"])
        self.assertEqual(result["quote"]["lean_spread_price"], -115)
        del self.game["betting_lines"]["spread_prices"]
        self.assertIsNone(self.run_game()["quote"]["lean_spread_price"])

    def test_missing_moneyline_or_other_book_uses_named_midpoint_fallback(self):
        del self.game["betting_lines"]["spread_moneylines"]["home"]
        self.assertEqual(self.run_game()["available_fallback"], "Team/sportsbook midpoint")
        self.game["betting_lines"].update(bookmaker="FanDuel", spread_moneylines={"home": -110, "away": -110})
        result = self.run_game()
        self.assertIsNone(result["cover_side"])
        self.assertIn("moneyline", result["draft_withheld"])
        self.game["betting_lines"].update(bookmaker="DraftKings", spread_moneylines={"home": False, "away": -110})
        self.assertIn("draft_withheld", self.run_game())

    def test_tipoff_and_stale_inputs_withhold_forecast(self):
        self.payload["schedule"]["retrieved_at"] = "2026-12-05T22:49:00Z"
        self.assertEqual(self.run_game()["available_fallback"], "Team")
        self.payload["schedule"]["retrieved_at"] = "2026-12-05T22:55:00Z"
        self.payload["team_valid_until"] = self.now.timestamp() * 1000
        self.assertEqual(self.run_game()["available_fallback"], "Sportsbook")
        self.game["tipoff_utc"] = self.now.isoformat()
        self.assertNotIn("home_margins", self.run_game())

    def test_agreement_is_neutral_and_invalid_handicap_is_rejected(self):
        self.assertEqual(forecast(0, 0, -110, -110, None)["cover_side"], "no pick")
        with self.assertRaises(ValueError):
            forecast(1, -4.25, -110, -110, None)
