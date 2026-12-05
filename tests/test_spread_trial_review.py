import json
import unittest

from scripts.review_spread_trial import BASELINES, CHALLENGER, review


def trial(total):
    rows = []
    for name in (*BASELINES, CHALLENGER, "Team + DARKO"):
        # Unequal slate sizes make an average of daily averages incorrect.
        losses = [10.0, 0.0] if name == CHALLENGER else [12.0, 3.0]
        blocks = {"2026-12-06": [1, losses[0]], "2026-12-07": [total-1, (total-1)*losses[1]]}
        rows.append(dict(name=name, day_blocks=json.dumps(blocks), matched_finals=total,
                         regular_season_finals=total, captured_finals=total, missing_line=0,
                         missing_team=0, missing_darko=0, mean_absolute_error_points=0,
                         home_margin_bias_points=0, covers_correct=0, covers_wrong=0,
                         market_pushes=0, no_side_on_decisive_lines=0))
    return rows


class SpreadTrialReviewTest(unittest.TestCase):
    def test_date_resampling_and_promotion_threshold(self):
        rows = trial(300)
        report = review(rows)
        for comparison in report["paired_errors"].values():
            self.assertAlmostEqual(comparison["mean_difference"], (-2-299*3)/300)
            self.assertEqual(comparison["upper_95pct"], -2)
        self.assertIn("criterion met", report["decision"])
        self.assertIn("Awaiting", review(trial(299))["decision"])
        rows[0]["day_blocks"] = rows[3]["day_blocks"]
        self.assertIn("Retain", review(rows)["decision"])

    def test_unmatched_dates_fail_closed(self):
        rows = trial(2)
        rows[0]["day_blocks"] = "{}"
        with self.assertRaises(ValueError):
            review(rows)
