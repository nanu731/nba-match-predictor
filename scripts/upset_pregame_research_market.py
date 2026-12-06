"""Extract same-provider explicit open/close pairs from existing ESPN caches only."""
import csv
import json
import math
import sys
from collections import Counter


def implied_probability(price):
    assert math.isfinite(price) and abs(price) >= 100, "Invalid American moneyline"
    return -price / (-price + 100) if price < 0 else 100 / (price + 100)


def home_probability(home, away):
    home_raw = implied_probability(home)
    away_raw = implied_probability(away)
    return home_raw / (home_raw + away_raw)


def self_check():
    assert math.isclose(implied_probability(-200), 2 / 3)
    assert math.isclose(implied_probability(200), 1 / 3)
    assert home_probability(-110, -110) == 0.5
    assert math.isclose(home_probability(-200, 200), 2 / 3)
    assert math.isclose(home_probability(-150, 130) + home_probability(130, -150), 1)
    opening = home_probability(-200, 200)
    closing = home_probability(-150, 150)
    assert math.isclose((1 - closing) - (1 - opening), 1 / 15), "Away underdog support must be positive"
    try:
        implied_probability(0)
    except AssertionError:
        return
    raise AssertionError("Invalid price accepted")


def main():
    sys.dont_write_bytecode = True
    import upset_pregame_research_collect as source

    self_check()
    games = list(csv.DictReader((source.CACHE / "games_odds.csv").open()))
    rows = []
    for game in games:
        if game["odds_phase"] != "close":
            continue
        payload = json.loads((source.ROOT / game["odds_cache"]).read_text())
        source.odds_valid(payload)
        selected = source.choose_odds(payload, game)
        assert selected["odds_phase"] == "close" and str(selected["provider_id"]) == game["provider_id"]
        assert selected["home_moneyline"] == float(game["home_moneyline"])
        assert selected["away_moneyline"] == float(game["away_moneyline"])
        items = [item for item in payload["items"] if str(item.get("provider", {}).get("id")) == game["provider_id"]]
        assert len(items) == 1, "Ambiguous provider record"
        item = items[0]
        # Reusing the collector validates event, competition, teams and non-live provenance.
        assert source.choose_odds({"items": [item]}, game)["odds_phase"] == "close"
        home_open = source.moneyline(item["homeTeamOdds"], "open")
        away_open = source.moneyline(item["awayTeamOdds"], "open")
        has_open = home_open is not None and away_open is not None
        rows.append(dict(game_id=game["game_id"], season=game["season"], provider_id=game["provider_id"],
                         provider=game["provider_name"],
                         open_home_probability=home_probability(home_open, away_open) if has_open else "",
                         close_home_probability=home_probability(float(game["home_moneyline"]), float(game["away_moneyline"])),
                         open_home_moneyline=home_open if has_open else "",
                         open_away_moneyline=away_open if has_open else "",
                         missing_reason="" if has_open else "selected_provider_lacks_explicit_paired_open",
                         odds_cache=game["odds_cache"], quote_timestamp=""))
    assert len({row["game_id"] for row in rows}) == len(rows)
    source.write_csv(source.CACHE / "market_features.csv", rows)
    for season in range(2021, 2026):
        subset = [r for r in rows if r["season"] == str(season)]
        print(season, "close games", len(subset), "same-provider open/close", sum(not r["missing_reason"] for r in subset))
    print("Matched providers:", dict(Counter(r["provider"] for r in rows if not r["missing_reason"])))


if __name__ == "__main__":
    main()
