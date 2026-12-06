"""Compare fixed DARKO weights with the production Team blend on matched replay games."""
from pathlib import Path

from replay_spread_draft import replay_inputs
from spread_cover import coefficients, fair_margin
from verify_spread_draft_inputs import verify


def side(gap):
    return 0 if abs(gap) < 1e-9 else (1 if gap > 0 else -1)


def record(bets):
    wins = sum(result > 0 for result, _ in bets)
    losses = sum(result < 0 for result, _ in bets)
    net = sum((price / 100 if price > 0 else 100 / -price) if result > 0 else -int(result < 0)
              for result, price in bets)
    if not bets:
        return '—'
    rate = f'{100*wins/(wins+losses):.1f}%' if wins+losses else '—'
    return f'{wins}–{losses}–{len(bets)-wins-losses} / {rate} / {100*net/len(bets):+.2f}% / {net:+.3f} units'


def main():
    data = Path(__file__).resolve().parents[1] / 'data/cache'
    cache = data / 'spread_draft_replay'
    verify(data / 'spread_draft_inputs/odds', cache)
    _, _, rows = replay_inputs(cache, False)
    matched = [row for row in rows if 'darko' in row[3] and row[5]]
    print(f'{len(matched)} matched games out of {len(rows)} replay games')
    print('| Model | All sides | Opposite sides | Team on those games |')
    print('|---|---|---|---|')
    bands = [([], []) for _ in range(4)]
    cutoffs = {gap: [] for gap in (1, 2, 3)}
    for weight in [None, 0, .25, .35, .5, .75, 1]:
        bets, opposite, baseline = [], [], []
        for _, _, actual, estimates, midpoint, prices, _ in matched:
            line = estimates['opening']
            moneyline = 2*midpoint-line
            team = fair_margin(estimates['team'], moneyline, coefficients())
            model = team if weight is None else weight*estimates['darko']+(1-weight)*moneyline
            pick, reference = side(model-line), side(team-line)
            if not pick:
                continue
            bet = (pick*(actual-line), prices[0 if pick==1 else 1])
            bets.append(bet)
            if weight == .25:
                darko_bets, team_bets = bands[min(3, int(abs(model-line)))]
                darko_bets.append(bet)
                if reference:
                    team_bets.append((reference*(actual-line), prices[0 if reference==1 else 1]))
                for gap, eligible in cutoffs.items():
                    if abs(model-line) >= gap:
                        eligible.append(bet)
            if pick*reference == -1:
                opposite.append(bet)
                baseline.append((-bet[0], prices[0 if reference==1 else 1]))
        label = 'Current Team blend' if weight is None else f'{weight:.0%} DARKO'
        print(f'| {label} | {record(bets)} | {record(opposite)} | {record(baseline)} |')

    print('25% DARKO / 75% moneyline by minimum gap:')
    for gap, eligible in cutoffs.items():
        print(f'{gap} points: {len(eligible)} bets; {record(eligible)}')

    assert sum(len(darko) for darko, _ in bands) == len(matched)
    for lower, (darko, team) in enumerate(bands):
        print(f'Band {lower}: DARKO {len(darko)} bets, {record(darko)}; Team {len(team)} bets, {record(team)}')


if __name__ == '__main__':
    main()
