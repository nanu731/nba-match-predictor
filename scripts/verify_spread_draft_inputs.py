"""Verify frozen spread draft inputs. Pass --fetch to restore missing public JSONs."""
import argparse
import hashlib
import json
import os
import re
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "data/spread_draft_manifest.json"
ODDS_URL = "https://sports.core.api.espn.com/v2/sports/basketball/leagues/nba/events/{game_id}/competitions/{game_id}/odds?limit=100"
ARCHIVE_URL = "https://nbapredictions.happybuddha1008.workers.dev/api/archive?month={month}"
FIRST, LAST = "2026-11-06", "2026-12-04"
DEVELOPMENT_COUNTS = {"2023": 1230, "2024": 1230}
REPLAY_COUNTS = {"2026-11": 180, "2026-12": 24}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def json_hash(value):
    return sha(json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False).encode())


def odds_hash(payload):
    if not isinstance(payload.get("items"), list) or payload.get("count") != len(payload["items"]):
        raise ValueError("Incomplete sportsbook response")
    return json_hash(payload)


def replay_hashes(archive, month):
    if archive.get("month") != month or not isinstance(archive.get("games"), list):
        raise ValueError("Wrong monthly archive")
    hashes = {}
    for game in archive["games"]:
        if not FIRST <= game["date"] <= LAST:
            continue
        gid = game["game_id"]
        if not re.fullmatch(r"[0-9]+", gid) or gid in hashes or game["date"][:7] != month:
            raise ValueError("Unexpected or duplicate archive game")
        row = {k: game[k] for k in ("game_id", "date", "tipoff", "status", "home_id", "away_id",
                                    "season_type", "cup_final", "final")}
        for name, record in (("team", game.get("score")), ("darko", (game.get("darko") or {}).get("score"))):
            row[name] = None if record is None else {
                k: record.get(k) for k in ("kind", "target", "model_id", "deployment_id", "horizon", "issued",
                                            "tipoff", "home_id", "away_id", "margin", "source_times")}
        hashes[gid] = json_hash(row)
    return hashes


def check_json(path, url, digest, expected, fetch):
    def validate(raw):
        actual = digest(json.loads(raw))
        if actual != expected:
            changed = ""
            if isinstance(actual, dict) and isinstance(expected, dict):
                changed = " (game IDs " + ", ".join(sorted(k for k in expected.keys() | actual.keys()
                                                       if expected.get(k) != actual.get(k))) + ")"
            raise ValueError(f"Frozen input differs: {path}{changed}")

    if path.is_file():
        validate(path.read_bytes())
        return
    if not fetch:
        raise FileNotFoundError(f"Missing {path}. Use --fetch to retrieve and verify the public source.")
    request = Request(url, headers={"User-Agent": "NBA spread research input verification"})
    with urlopen(request, timeout=30) as response:
        raw = response.read()
    validate(raw)
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent) as candidate:
        candidate.write(raw)
        candidate.flush()
        try:
            # Publish only complete, verified inputs, without replacing another writer's cache.
            os.link(candidate.name, path)
        except FileExistsError:
            validate(path.read_bytes())


def check_list(mapping, count):
    if len(mapping) != count or any(not re.fullmatch(r"[0-9]+", k) or not re.fullmatch(r"[0-9a-f]{64}", v)
                                    for k, v in mapping.items()):
        raise ValueError("Invalid frozen game count, identity or checksum")


def verify(dev_odds, replay_cache, fetch=False):
    manifest = json.loads(MANIFEST.read_bytes())
    if (manifest["version"] != 1 or manifest["odds_url"] != ODDS_URL or manifest["archive_url"] != ARCHIVE_URL
            or manifest["replay_window"] != [FIRST, LAST]
            or manifest["development_provider"] != {"id": 58, "name": "ESPN BET"}
            or manifest["replay_provider"] != {"id": 100, "name": "DraftKings"}
            or set(manifest["development_odds"]) != DEVELOPMENT_COUNTS.keys()
            or set(manifest["replay"]) != REPLAY_COUNTS.keys()):
        raise ValueError("Unexpected manifest version, source or coverage")
    inputs = ("data/history.csv", "data/score_predictions.csv")
    if set(manifest["source_files_sha256"]) != set(inputs):
        raise ValueError("Missing frozen development source")
    for relative in inputs:
        if sha((ROOT / relative).read_bytes()) != manifest["source_files_sha256"][relative]:
            raise ValueError("Changed development input: " + relative)

    work, ids = [], set()
    def add_odds(directory, mapping):
        for gid, expected in mapping.items():
            if gid in ids:
                raise ValueError("Duplicate event across frozen inputs: " + gid)
            ids.add(gid)
            work.append((directory / (gid + ".json"), ODDS_URL.format(game_id=gid), expected))

    for season, count in DEVELOPMENT_COUNTS.items():
        mapping = manifest["development_odds"][season]
        check_list(mapping, count)
        add_odds(dev_odds, mapping)
    for month, count in REPLAY_COUNTS.items():
        block = manifest["replay"][month]
        check_list(block["odds"], count)
        check_list(block["fixtures"], count)
        if block["odds"].keys() != block["fixtures"].keys():
            raise ValueError("Replay fixture and odds IDs differ for " + month)
        check_json(replay_cache / (month + ".json"), ARCHIVE_URL.format(month=month),
                   lambda payload: replay_hashes(payload, month), block["fixtures"], fetch)
        add_odds(replay_cache / "odds", block["odds"])

    def check(item):
        path, url, expected = item
        check_json(path, url, odds_hash, expected, fetch)
    with ThreadPoolExecutor(max_workers=4) as pool:
        for _ in pool.map(check, work):
            pass
    return {"development_odds": DEVELOPMENT_COUNTS, "replay_odds_and_fixtures": REPLAY_COUNTS,
            "verified_source_files": list(inputs), "manifest_sha256": sha(MANIFEST.read_bytes())}


def self_check():
    game = dict(game_id="12", date=LAST, tipoff="2026-12-05T00:00Z", status="STATUS_FINAL",
                home_id="1", away_id="2", season_type=2, cup_final=False, final={"home": 100, "away": 90})
    archive = {"month": "2026-12", "games": [game]}
    project = lambda payload: replay_hashes(payload, archive["month"])
    expected = project(archive)
    archive.update(today="2026-12-20", games=[game, {"date": "2026-12-09"}])
    assert project(archive) == expected
    with tempfile.TemporaryDirectory() as temporary:
        # Local file URL exercises the missing-input fetch path without a network request.
        source = Path(temporary) / "source.json"
        destination = Path(temporary) / "cache.json"
        source.write_text(json.dumps(archive))
        check_json(destination, source.as_uri(), project, expected, True)
        original = destination.read_bytes()
        game["final"]["home"] += 1
        changed = json.dumps(archive).encode()
        source.write_bytes(changed)
        check_json(destination, source.as_uri(), project, expected, True)
        assert destination.read_bytes() == original
        destination.write_bytes(changed)
        try:
            check_json(destination, source.as_uri(), project, expected, True)
        except ValueError:
            assert destination.read_bytes() == changed
        else:
            raise AssertionError("Changed frozen result accepted")
        try:
            check_json(destination.with_name("missing.json"), source.as_uri(), project, expected, True)
        except ValueError:
            assert not destination.with_name("missing.json").exists()
        else:
            raise AssertionError("Unverified download published")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dev-odds", type=Path, default=ROOT / "data/cache/spread_draft_inputs/odds")
    parser.add_argument("--replay-cache", type=Path, default=ROOT / "data/cache/spread_draft_replay")
    parser.add_argument("--fetch", action="store_true", help="Fetch missing public inputs and verify before saving")
    parser.add_argument("--self-check", action="store_true", help="Test archive-window and cache protections")
    args = parser.parse_args()
    if args.self_check:
        self_check()
    print(json.dumps(verify(args.dev_odds, args.replay_cache, args.fetch), indent=2))
