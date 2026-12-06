import unittest

from scripts.spread_cover import fair_margin, spread_selection


class SpreadCoverTest(unittest.TestCase):
    fit = {"team": 0.04, "moneyline": 0.07}

    def test_posted_handicap_and_price_follow_the_side(self):
        prices = {"home": -110, "away": -180}
        favorite = spread_selection(8.3, -6.5, self.fit, prices)
        dog = spread_selection(4.6, -6.5, self.fit, prices)
        self.assertEqual((favorite["side"], favorite["handicap"], favorite["decision"]), ("home", -6.5, "Paper pick"))
        self.assertEqual((dog["side"], dog["handicap"], dog["price"], dog["decision"]), ("away", 6.5, -180, "Pass at this price"))
        self.assertAlmostEqual(favorite["edge_points"], 1.8)
        self.assertAlmostEqual(dog["edge_points"], 1.9)

    def test_symmetric_line_and_missing_prices(self):
        price = spread_selection(-4.6, 6.5, self.fit)
        self.assertEqual((price["side"], price["handicap"], price["decision"]), ("home", 6.5, "Price unavailable"))
        even = spread_selection(6.5, -6.5, self.fit)
        self.assertIsNone(even["side"])
        self.assertAlmostEqual(fair_margin(8, 8, self.fit), 8)
        with self.assertRaises(ValueError):
            spread_selection(8, -6.3, self.fit)
