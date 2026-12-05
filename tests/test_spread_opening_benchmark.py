import unittest

from scripts.spread_opening_benchmark import book_margins


class BookMarginsTest(unittest.TestCase):
    def test_signed_handicap_comes_from_matching_game_teams_provider_and_phase(self):
        def side(team, open_line, close_line):
            return {"team": {"$ref": f"https://example.org/teams/{team}"},
                    "open": {"pointSpread": {"american": open_line}, "spread": {"american": "-110"}},
                    "close": {"pointSpread": {"american": close_line}}}

        game = {"game_id": "123", "home_id": "1", "away_id": "2"}
        item = {"provider": {"id": "58", "name": "ESPN BET"},
                "$ref": "https://example.org/events/123/competitions/123/odds/58",
                "homeTeamOdds": side(1, "-5.5", "+2"), "awayTeamOdds": side(2, "+5.5", "-2")}
        payload = {"count": 1, "items": [item]}
        self.assertEqual(book_margins(payload, game), (5.5, -2))
        del item["homeTeamOdds"]["open"]["pointSpread"]
        self.assertEqual(book_margins(payload, game), (None, -2))
        item["awayTeamOdds"]["close"]["pointSpread"]["american"] = "+2"
        self.assertEqual(book_margins(payload, game), (None, None))
        with self.assertRaises(ValueError):
            book_margins(payload, {**game, "home_id": "2"})
        item["provider"]["name"] = "ESPN Bet - Live Odds"
        self.assertEqual(book_margins(payload, game), (None, None))
