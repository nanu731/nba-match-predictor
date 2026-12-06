import json
import unittest

from scripts.review_spread_trial import BASELINES, CHALLENGER, draft_comparison, prospective_draft, review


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
    def test_draft_gate_uses_first_300_and_its_own_four_paired_baselines(self):
        def game(i):
            day = "2026-12-06" if i < 150 else "2026-12-07"
            return [day, str(i), day + "T23:00:00Z", 4, 9, -3, -110, -110, 135, -120]

        games = [game(i) for i in range(301)]
        games[0][4] = None
        games[1][8] = None
        games[2][3:6] = [-4, -9, 3]
        self.assertEqual(prospective_draft(games[:300])["decision"], "Awaiting 300 draft-eligible games")
        excluded = game(301)
        excluded[3] = -90
        result = prospective_draft(games + [excluded])
        self.assertEqual(result["coverage"], dict(tracked_finals=302, with_team_margin=301,
                         with_fresh_draftkings_spread=302, with_paired_draftkings_markets=302,
                         draft_eligible_finals=301, evaluated_finals=300, evaluated_with_paired_spread_payouts=299))
        self.assertEqual(result["last_evaluated_game"]["game_id"], "300")
        draft = result["models"]["Equal-thirds draft"]
        self.assertEqual((draft["mae_points"], draft["home_bias_points"]), (0, 0))
        self.assertEqual(draft["paper_one_unit_per_pick"]["stakes"], 299)
        self.assertAlmostEqual(draft["paper_one_unit_per_pick"]["net_units"], 298 * 1.35 + 100/120, places=3)
        self.assertEqual(result["models"]["DraftKings"]["paper_one_unit_per_pick"]["stakes"], 0)
        bounds = result["paired_draft_minus_baseline_mae"]
        self.assertEqual({k: v["upper_95pct"] for k, v in bounds.items()},
                         {"DraftKings": -1, "Team": -5, "Team/DraftKings midpoint": -2,
                          "DraftKings spread/moneyline midpoint": -2.5})
        self.assertIn("manual review only", result["decision"])
        for g in games:
            g[3] = 3
        self.assertEqual(prospective_draft(games)["decision"], "Keep draft in research")

    def test_secondary_draft_grades_all_methods_on_one_paired_subset(self):
        rows = trial(300)
        fixtures = [[6, 3, 5, 1, -3, -110, -110], [-3, 0, 2, 1, 3, -110, -110],
                    [90, 3, 5, 1, -3, None, -110], [90, 3, 5, 1, None, -110, -110]]
        rows[0]["draft_games"] = json.dumps(fixtures + [[90, 3, 5, 0, None, None, None]] * 296)
        result = review(rows)
        self.assertIn("criterion met", result["decision"])
        draft = result["cross_market_draft"]
        self.assertEqual((draft["primary_matched_finals"], draft["snapshots_with_tracking"],
                          draft["fresh_draftkings_handicaps"], draft["paired_finals"]), (300, 4, 3, 2))
        self.assertEqual(draft["mean_absolute_error_points"], {"Equal-thirds draft": 3, "DraftKings": 1.5,
                         "Team": 3, "DARKO": 3, "Original trial blend at DraftKings": 2.25,
                         "Team/DraftKings midpoint": 2.25})
        self.assertEqual(draft["ats_against_draftkings"]["Equal-thirds draft"],
                         dict(correct=0, wrong=1, no_pick=0, push=1))
        self.assertIsNone(draft_comparison([])["mean_absolute_error_points"]["Equal-thirds draft"])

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
