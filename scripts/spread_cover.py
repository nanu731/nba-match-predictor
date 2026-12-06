"""Research model for the side of an NBA full-game point spread."""
import json
import math
from functools import lru_cache
from pathlib import Path

if __package__:
    from .backtest_spread_draft import valid_price
    from .upset_pregame_research_market import implied_probability
else:
    from backtest_spread_draft import valid_price
    from upset_pregame_research_market import implied_probability

ARTIFACT = Path(__file__).resolve().parents[1] / "data/spread_cover_evaluation.json"


@lru_cache(maxsize=1)
def coefficients():
    return json.loads(ARTIFACT.read_text())["coefficients"]


def fair_margin(team, moneyline, fit):
    scale = fit["team"] + fit["moneyline"]
    if scale == 0:
        return None
    return (fit["team"] * team + fit["moneyline"] * moneyline) / scale


def spread_selection(model_margin, home_handicap, fit, prices=None):
    """Margins are home minus away. Handicaps use the sportsbook's sign."""
    if not all(type(x) in (float, int) and math.isfinite(x) for x in (model_margin, home_handicap)):
        raise ValueError("Enter finite margins")
    if abs(home_handicap) > 60 or home_handicap * 2 % 1:
        raise ValueError("Enter a whole or half-point sportsbook handicap within ±60")
    gap = model_margin + home_handicap
    if abs(gap) < 1e-9:
        return {"side": None, "model_home_margin": model_margin, "home_cover_probability": 0.5, "decision": "No lean"}
    side = "home" if gap > 0 else "away"
    scale = fit["team"] + fit["moneyline"]
    chance = 1 / (1 + math.exp(-scale * abs(gap)))
    price = (prices or {}).get(side)
    threshold = implied_probability(price) if valid_price(price) else None
    return {"side": side, "model_home_margin": model_margin, "handicap": home_handicap if gap > 0 else -home_handicap,
            "edge_points": abs(gap), "probability": chance, "home_cover_probability": chance if gap > 0 else 1 - chance,
            "price": price if threshold is not None else None, "break_even": threshold,
            "decision": "Price unavailable" if threshold is None else
                        "Paper pick" if chance > threshold + 1e-12 else "Pass at this price"}
