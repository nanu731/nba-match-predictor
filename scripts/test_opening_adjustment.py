"""Chronologically test how far to move a sportsbook opener toward its moneyline margin."""
from collections import defaultdict
from pathlib import Path
from statistics import mean

from backtest_spread_draft import development_inputs
from replay_spread_draft import replay_inputs
from verify_spread_draft_inputs import verify


def fit(rows):
    # Absolute margin error is minimized by a weighted median of residual/signal.
    ratios = sorted(((actual-book)/signal, abs(signal)) for _, actual, book, signal in rows if signal)
    half = sum(weight for _, weight in ratios)/2
    cumulative = 0
    for ratio, weight in ratios:
        cumulative += weight
        if cumulative >= half:
            return min(1, max(0, ratio))
    return 0


def grade(rows, weight):
    return [(abs(actual-book), abs(actual-book-weight*signal)) for _, actual, book, signal in rows]


def report(label, errors):
    print(label, len(errors), 'opener / adjusted MAE:', *(round(mean(col), 4) for col in zip(*errors)))


if __name__ == '__main__':
    data = Path(__file__).resolve().parents[1]/'data'
    odds, replay = data/'cache/spread_draft_inputs/odds', data/'cache/spread_draft_replay'
    verify(odds, replay)
    development, *_ = development_inputs(data, odds)
    folds = defaultdict(list)
    for row in development.values():
        e = row.estimates
        folds[row.fold].append((row.day, row.actual, e['opening'], e['moneyline']-e['opening']))
    past, forward = [], []
    for fold, rows in sorted(folds.items()):
        if past:
            assert max(r[0] for r in past) < min(r[0] for r in rows)
            weight = fit(past)
            errors = grade(rows, weight)
            report(f'{fold}, weight {weight:.3f}', errors)
            forward.extend(errors)
        past.extend(rows)
    report('All forward games', forward)
    recent = [(day, actual, e['opening'], 2*(mid-e['opening']))
              for _, day, actual, e, mid, _, _ in replay_inputs(replay, False)[2]]
    assert max(r[0] for r in past) < min(r[0] for r in recent)
    report(f'Replay, frozen weight {fit(past):.3f}', grade(recent, fit(past)))
