import math
import unittest

from scripts.backtest_spread_draft import SIGMA, ats, draft_margin, moneyline_margin, opening_moneylines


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
        self.assertEqual([ats(estimate, 2, actual) for estimate, actual in [(1, 1), (1, 3), (2, 3), (1, 2)]],
                         ["correct", "wrong", "no_pick", "push"])
