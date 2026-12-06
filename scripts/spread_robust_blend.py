"""Bound a large game error's influence when fitting Team versus moneyline margin weights."""
import csv
import json
import subprocess
from io import StringIO
from math import hypot
from statistics import mean, median

from backtest_spread_draft import development_inputs, moneyline_margin, opening_moneylines
from replay_spread_2025 import ROOT, TEAM_REPLAY
from spread_cover import coefficients, fair_margin
from spread_opening_benchmark import book_sides, phase_margin


def fit(rows, scale=None):
    # Both convex losses use the same bounded one-dimensional search.
    low, high = 0., 1.
    for _ in range(60):
        weight = (low + high)/2
        slope = 0.
        for team, ml, actual in rows:
            error = ml + weight*(team-ml) - actual
            influence = error if scale is None else scale*error/hypot(scale, error)
            slope += (team-ml)*influence
        if slope > 0:
            high = weight
        else:
            low = weight
    return (low+high)/2


def main():
    data = ROOT/'data'
    earlier, *_ = development_inputs(data, data/'cache/spread_draft_inputs/odds')
    rows = [(r.estimates['team'], r.estimates['moneyline'], r.actual) for r in earlier.values()]
    errors = [actual-fair_margin(team, ml, coefficients()) for team, ml, actual in rows]
    center = median(errors)
    scale = 1.4826*median(abs(e-center) for e in errors)
    assert scale > 0 and max(r.day for r in earlier.values()) < '2025-07-01'
    ordinary, robust = fit(rows), fit(rows, scale)
    print('Development games, robust scale, ordinary and robust Team weights:',len(rows),scale,ordinary,robust)
    replay = subprocess.check_output(['Rscript','-'],cwd=ROOT,input=TEAM_REPLAY,text=True)
    teams = {r['game_id']:float(r['margin']) for r in csv.DictReader(StringIO(replay))}
    losses = []
    counts = [0]*4
    with (data/'history.csv').open() as f:
        for g in csv.DictReader(f):
            gid = g['game_id']
            if gid not in teams:
                continue
            payload = json.loads((data/f'cache/upset_pregame/odds/{gid}.json').read_text())
            sides = book_sides(payload,g,'100','DraftKings')
            if not sides or phase_margin(sides,'open') is None:
                continue
            prices = opening_moneylines(sides)
            if not prices:
                continue
            team, ml = teams[gid], moneyline_margin(*prices)
            actual = int(g['home_score'])-int(g['away_score'])
            estimates = [phase_margin(sides,'open'),fair_margin(team,ml,coefficients()),
                         ml+ordinary*(team-ml), ml+robust*(team-ml)]
            misses = [abs(x-actual) for x in estimates]
            losses.append(misses)
            counts[min(3,int(misses[1]/scale))] += 1
    print('DK later-season games, unmodified MAE (book/current/ordinary/robust):',len(losses),list(map(mean,zip(*losses))))
    print('Current blend absolute-error bands (0–1, 1–2, 2–3, 3+ scale units):',counts)


if __name__ == '__main__':
    main()
