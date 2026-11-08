"""Collect public historical ESPN schedules/explicit pregame odds using stdlib I/O.

Analysis lives in R. No current/live price is treated as a historical close.
Run with --fetch to permit missing downloads; otherwise use saved responses only.
Cache mtime records an acquisition estimate, never a sportsbook quote timestamp.
"""
import argparse
import concurrent.futures
import csv
import datetime as dt
import json
import io
import hashlib
import math
import os
from pathlib import Path
import re
import tempfile
import time
import urllib.request
from collections import Counter
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / "data/cache/upset_pregame"
ET = ZoneInfo("America/New_York")


def atomic_text(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as f:
        temporary = Path(f.name)
        f.write(text)
    try:
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def get_json(url, path, fetch, validate):
    if path.exists():
        payload = json.loads(path.read_text())
        validate(payload)
        return payload
    if not fetch:
        raise ValueError(f"Missing cache: {path.name}")
    for attempt in range(3):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "NBA historical research"})
            with urllib.request.urlopen(request, timeout=30) as response:
                payload = json.load(response)
            validate(payload)
            atomic_text(path, json.dumps(payload))
            time.sleep(0.12)
            return payload
        except Exception:
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)


def schedule_valid(payload):
    assert isinstance(payload.get("events"), list), "Missing events collection"
    assert 0 < len(payload["events"]) < 1000, "Empty/truncated month"


def odds_valid(payload):
    assert isinstance(payload.get("items"), list), "Missing odds collection"
    assert payload.get("count") == len(payload["items"]), "Truncated odds"


def schedules(fetch):
    games = {}
    excluded_cup = {}
    for season in range(2021, 2026):
        for offset in range(7):
            month = (9 + offset) % 12 + 1
            year = season + (month < 10)
            stamp = f"{year}{month:02d}"
            existing = ROOT / f"data/cache/espn_{stamp}.json"
            path = existing if existing.exists() else CACHE / f"schedule_{stamp}.json"
            url = f"https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard?dates={stamp}&limit=1000"
            payload = get_json(url, path, fetch, schedule_valid)
            for event in payload["events"]:
                competition = event["competitions"][0]
                status = event.get("status", competition.get("status", {}))
                if event["season"]["type"] != 2 or not status.get("type", {}).get("completed"):
                    continue
                cup_final = any(re.search(r"(NBA Cup|In-Season Tournament).*Championship", n.get("headline", ""), re.I) for n in competition.get("notes", []))
                sides = {x["homeAway"]: x for x in competition["competitors"]}
                assert set(sides) == {"home", "away"}, "Invalid competitors"
                if any(str(c["team"]["id"]) not in {str(i) for i in range(1, 31)} for c in sides.values()):
                    continue
                assert isinstance(competition.get("neutralSite"), bool), "Missing neutral-site flag"
                tipoff = dt.datetime.fromisoformat(event["date"].replace("Z", "+00:00"))
                row = dict(game_id=event["id"], season=event["season"]["year"] - 1,
                           tipoff_utc=event["date"], game_date=tipoff.astimezone(ET).date().isoformat(),
                           period=status.get("period", competition.get("status", {}).get("period", "")),
                           neutral_site=competition["neutralSite"])
                for side, competitor in sides.items():
                    row.update({f"{side}_id": str(competitor["team"]["id"]),
                                f"{side}_team": competitor["team"]["displayName"],
                                f"{side}_score": int(competitor["score"])})
                assert row["home_id"] != row["away_id"] and row["home_score"] != row["away_score"]
                if cup_final:
                    excluded_cup[row["game_id"]] = row
                    continue
                if row["game_id"] in games:
                    assert games[row["game_id"]] == row, "Conflicting duplicate game"
                games[row["game_id"]] = row
            print(f"schedule {stamp}: {len(games)} cumulative games", flush=True)
    rows = sorted(games.values(), key=lambda x: (x["tipoff_utc"], x["game_id"]))
    for season in range(2021, 2026):
        subset = [r for r in rows if r["season"] == season]
        counts = Counter(r[s] for r in subset for s in ("home_id", "away_id"))
        assert len(subset) == 1230 and len(counts) == 30 and set(counts.values()) == {82}, f"Incomplete season {season}: {len(subset)} games, {dict(counts)}"
    write_csv(CACHE / "schedule.csv", rows)
    if excluded_cup:
        write_csv(CACHE / "excluded_cup_finals.csv", list(excluded_cup.values()))
    return rows


def write_csv(path, rows):
    buffer = io.StringIO()
    writer = csv.DictWriter(buffer, fieldnames=list(rows[0]))
    writer.writeheader()
    writer.writerows(rows)
    atomic_text(path, buffer.getvalue())


def moneyline(side, phase):
    value = side.get(phase, {}).get("moneyLine", {}).get("american")
    try:
        value = float(value)
        return value if math.isfinite(value) and abs(value) >= 100 else None
    except (TypeError, ValueError):
        return None


def provider_rank(name, provider_id):
    name = name.lower()
    rank = next((i for i, s in enumerate(("fanduel", "draftkings", "caesars", "espn bet", "betmgm", "mgm")) if s in name), 6)
    return rank, name, provider_id


def choose_odds(payload, game):
    candidates = []
    rejected = 0
    for item in payload["items"]:
        provider = item.get("provider", {})
        name = provider.get("name", "")
        if not name or "live" in name.lower() or name.lower() in ("accuscore", "teamrankings"):
            continue
        sides = [item.get(side + "TeamOdds", {}) for side in ("home", "away")]
        identity_valid = bool(re.search(r"/events/" + re.escape(game["game_id"]) + r"/competitions/" + re.escape(game["game_id"]) + r"/odds/", item.get("$ref", "")))
        for side, data in zip(("home", "away"), sides):
            ref = data.get("team", {}).get("$ref", "")
            match = re.search(r"/teams/(\d+)(?:\?|$)", ref)
            if not match or match.group(1) != game[side + "_id"]:
                identity_valid = False
        if not identity_valid:
            rejected += 1
            continue
        for phase in ("close", "open"):
            home, away = (moneyline(s, phase) for s in sides)
            if home is not None and away is not None:
                candidates.append((0 if phase == "close" else 1, provider_rank(name, str(provider["id"])),
                                   dict(odds_phase=phase, provider_id=provider["id"], provider_name=name,
                                        home_moneyline=home, away_moneyline=away)))
    if not candidates:
        return dict(odds_phase="unavailable", provider_id="", provider_name="", home_moneyline="", away_moneyline="", rejected_provider_count=rejected, odds_missing_reason="no_valid_explicit_close_or_open_pair")
    return dict(min(candidates, key=lambda x: x[:2])[2], rejected_provider_count=rejected, odds_missing_reason="")


def collect_game(game, fetch):
    eid = game["game_id"]
    url = f"https://sports.core.api.espn.com/v2/sports/basketball/leagues/nba/events/{eid}/competitions/{eid}/odds?limit=100"
    path = CACHE / "odds" / f"{eid}.json"
    try:
        payload = get_json(url, path, fetch, odds_valid)
        chosen = choose_odds(payload, game)
        return dict(game, **chosen, odds_url=url, odds_cache=str(path.relative_to(ROOT)),
                    quote_timestamp="", odds_acquired_at_estimate=dt.datetime.fromtimestamp(path.stat().st_mtime, dt.timezone.utc).isoformat(), fetch_error="")
    except Exception as error:
        return dict(game, odds_phase="fetch_error", provider_id="", provider_name="", home_moneyline="",
                    away_moneyline="", rejected_provider_count="", odds_missing_reason="fetch_or_cache_validation_error", odds_url=url, odds_cache=str(path.relative_to(ROOT)),
                    quote_timestamp="", odds_acquired_at_estimate="", fetch_error=str(error))


def self_check():
    game = {"game_id": "1", "home_id": "2", "away_id": "3"}
    def item(name, phase="close", h="-150", a="+130"):
        return {"$ref": "https://example/events/1/competitions/1/odds/40", "provider": {"name": name, "id": "40"}, "homeTeamOdds": {"team": {"$ref": "https://example/teams/2"}, phase: {"moneyLine": {"american": h}}}, "awayTeamOdds": {"team": {"$ref": "https://example/teams/3"}, phase: {"moneyLine": {"american": a}}}}
    assert choose_odds({"items": [item("DraftKings - Live Odds"), item("DraftKings", "current")]}, game)["odds_phase"] == "unavailable"
    assert choose_odds({"items": [item("FanDuel", "open"), item("DraftKings")]}, game)["provider_name"] == "DraftKings"
    assert choose_odds({"items": [item("FanDuel", h="-110"), item("DraftKings")]}, game)["provider_name"] == "FanDuel"
    assert choose_odds({"items": [item("DraftKings", h="0")]}, game)["odds_phase"] == "unavailable"
    assert choose_odds({"items": [item("DraftKings")]}, dict(game, home_id="9"))["rejected_provider_count"] == 1
    global CACHE
    original_cache = CACHE
    with tempfile.TemporaryDirectory() as temporary:
        try:
            CACHE = Path(temporary)
            raw = "date_utc,home_team,away_team,home_score,away_score,home_no_vig_close_prob,n_books\n2021-10-19,Los Angeles Clippers,Example,100,90,0.6,3\n"
            (CACHE / "consensus_closing_prices.csv").write_text(raw)
            (CACHE / "consensus_provenance.json").write_text(json.dumps(dict(source=CONSENSUS_URL, sha256=hashlib.sha256(raw.encode()).hexdigest(), retrieved_at="test")))
            base = dict(game_date="2021-10-19", home_team="LA Clippers", away_team="Example", home_score=100, away_score=90, odds_phase="unavailable")
            checked = add_consensus([base, dict(base, home_score=99), dict(base, odds_phase="close"), dict(base, odds_phase="open")], False)
            assert [r["consensus_home_probability"] for r in checked] == [0.6, "", "", 0.6]
        finally:
            CACHE = original_cache


CONSENSUS_URL = "https://raw.githubusercontent.com/edushinka/sports-closing-price-studies/main/data/nba_2021_2026_closing_prices_vs_results.csv"


def add_consensus(rows, fetch):
    path = CACHE / "consensus_closing_prices.csv"
    metadata_path = CACHE / "consensus_provenance.json"
    if not path.exists():
        if not fetch:
            raise ValueError("Consensus cache missing; use --fetch")
        with urllib.request.urlopen(CONSENSUS_URL, timeout=30) as response:
            raw = response.read()
        source_rows = list(csv.DictReader(io.StringIO(raw.decode())))
        assert len(source_rows) > 0 and "home_no_vig_close_prob" in source_rows[0]
        atomic_text(path, raw.decode())
        atomic_text(metadata_path, json.dumps(dict(source=CONSENSUS_URL,
                    retrieved_at=dt.datetime.now(dt.timezone.utc).isoformat(),
                    sha256=hashlib.sha256(raw).hexdigest()), indent=2))
    metadata = json.loads(metadata_path.read_text())
    assert metadata["source"] == CONSENSUS_URL, "Consensus source mismatch"
    assert metadata["sha256"] == hashlib.sha256(path.read_bytes()).hexdigest(), "Consensus cache hash mismatch"
    source_rows = list(csv.DictReader(io.StringIO(path.read_text())))
    alias = lambda name: "LA Clippers" if name == "Los Angeles Clippers" else name
    source = {}
    for row in source_rows:
        key = (row["date_utc"], alias(row["home_team"]), alias(row["away_team"]))
        assert key not in source, "Duplicate consensus game"
        assert 0 < float(row["home_no_vig_close_prob"]) < 1
        assert int(row["n_books"]) >= 3, "Insufficient consensus books"
        source[key] = row
    audit = Counter()
    for row in rows:
        row.update(consensus_home_probability="", consensus_source="", consensus_type="",
                   consensus_sha256="", consensus_retrieved_at="", consensus_n_books="")
        if row["odds_phase"] == "close":
            continue
        match = source.get((row["game_date"], alias(row["home_team"]), alias(row["away_team"])))
        if not match:
            audit["no_match"] += 1
            continue
        if int(match["home_score"]) != int(row["home_score"]) or int(match["away_score"]) != int(row["away_score"]):
            audit["score_mismatch"] += 1
            continue
        row.update(consensus_home_probability=float(match["home_no_vig_close_prob"]),
                   consensus_source=CONSENSUS_URL, consensus_type="consensus_approx_30min",
                   consensus_sha256=metadata["sha256"], consensus_retrieved_at=metadata["retrieved_at"],
                   consensus_n_books=int(match["n_books"]))
        audit["matched"] += 1
    print("Consensus supplementation: " + json.dumps(dict(audit)), flush=True)
    return rows


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--fetch", action="store_true")
    parser.add_argument("--self-check", action="store_true")
    args = parser.parse_args()
    self_check()
    if args.self_check:
        print("collector self-check passed")
        return
    games = schedules(args.fetch)
    rows = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        for row in pool.map(lambda game: collect_game(game, args.fetch), games):
            rows.append(row)
            if len(rows) % 100 == 0:
                print(f"odds {len(rows)}/{len(games)}: {dict(Counter(r['odds_phase'] for r in rows))}", flush=True)
    rows = add_consensus(rows, args.fetch)
    write_csv(CACHE / "games_odds.csv", rows)
    audit = {str(s): dict(Counter(r["odds_phase"] for r in rows if r["season"] == s)) for s in range(2021, 2026)}
    consensus_counts = {str(s): sum(r["season"] == s and bool(r["consensus_type"]) for r in rows) for s in range(2021, 2026)}
    atomic_text(CACHE / "collection_audit.json", json.dumps(dict(created_at=dt.datetime.now(dt.timezone.utc).isoformat(), seasons=audit,
                consensus_supplement=consensus_counts,
                odds_timestamp_note="Explicit phase labels; exact quote time unavailable. Acquisition estimate is cache file mtime.",
                consensus_timestamp_note="Publisher reports approximately 30 minutes before tipoff; no row-level timestamps or raw book pairs."), indent=2))
    print(json.dumps(audit), flush=True)


if __name__ == "__main__":
    main()
