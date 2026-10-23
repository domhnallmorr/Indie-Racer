"""Compare two complete measured Indy runs, using matched axes and stint metrics."""
import argparse
import itertools
import json
from pathlib import Path
import statistics

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.ticker import MultipleLocator, MaxNLocator

NAMES = {'Hornish': 'S. Hornish', 'Lazier': 'B. Lazier', 'Sharpe': 'S. Sharp',
         'GregRay': 'G. Ray', 'Castroneves': 'H. Castroneves', 'DeFerran': 'G. de Ferran',
         'Cheever': 'E. Cheever', 'JaquesLazier': 'J. Lazier', 'Buhl': 'R. Buhl',
         'MichaelAndretti': 'M. Andretti'}


def stint_metrics(data):
    result = []
    for start, end in [(range(3, 8), range(21, 26)), (range(26, 31), range(46, 51))]:
        slowdowns = {}
        for identity, driver in data['drivers'].items():
            times = {r['lap']: r['lap_s'] for r in driver['laps']}
            slowdowns[identity] = statistics.mean(times[x] for x in end)-statistics.mean(times[x] for x in start)
        pairs = sorted([{'gain_s': abs(slowdowns[a]-slowdowns[b]),
                         'gaining_driver': a if slowdowns[a] < slowdowns[b] else b,
                         'losing_driver': b if slowdowns[a] < slowdowns[b] else a}
                        for a, b in itertools.combinations(slowdowns, 2)],
                       key=lambda r: r['gain_s'], reverse=True)
        result.append({'start_laps': list(start), 'end_laps': list(end),
                       'individual_slowdown_s': slowdowns,
                       'median_relative_change_s': statistics.median(r['gain_s'] for r in pairs),
                       'pairs_0_2_to_0_4': sum(.2 <= r['gain_s'] <= .4 for r in pairs),
                       'pairs_above_0_4': sum(r['gain_s'] > .4 for r in pairs),
                       'largest_relative_change': pairs[0], 'pairs': pairs})
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before', type=Path)
    parser.add_argument('after', type=Path)
    parser.add_argument('--output', type=Path, default=Path('builds/indy_stint_comparison'))
    args = parser.parse_args()
    runs = [json.loads(p.read_text(encoding='utf-8')) for p in [args.before, args.after]]
    assert all(r['complete'] and r['race_laps'] == 50 and r['tyre_wear_enabled'] for r in runs)
    assert runs[0]['seed'] == runs[1]['seed']
    assert set(runs[0]['drivers']) == set(runs[1]['drivers']) == set(NAMES)
    metrics = {'method': 'Absolute change in the gap between two drivers, from five-lap start/end averages; 45 pairs per stint',
               'before': stint_metrics(runs[0]), 'after': stint_metrics(runs[1])}
    plt.rcParams.update({'font.family': 'DejaVu Sans', 'font.size': 13,
                         'axes.spines.top': False, 'axes.spines.right': False,
                         'axes.edgecolor': '#cbd5e1', 'text.color': '#172033',
                         'axes.labelcolor': '#334155', 'svg.fonttype': 'none'})
    fig, axes = plt.subplots(2, 1, figsize=(15, 10), sharex=True, sharey=True,
                             gridspec_kw={'hspace': .30})
    fig.subplots_adjust(left=.09, right=.98, top=.75, bottom=.12)
    fig.suptitle('Indianapolis | stint tuning before and after', x=.09, y=.975,
                 ha='left', fontsize=23, fontweight='bold')
    fig.text(.09, .927, f"10 drivers  /  50 laps  /  seed {runs[0]['seed']}  /  AI strength 100", fontsize=14, color='#475569')
    fig.text(.09, .895, 'Measured laps on identical axes. Tyre wear active; fuel fixed; tyres warm; no traffic or drafting.',
             fontsize=12, color='#64748b')
    colors = plt.get_cmap('tab10').colors
    for ax, run, label in zip(axes, runs, ['Before: mostly parallel degradation', 'After: stronger stint trends and individual tyre-set curves']):
        for i, identity in enumerate(NAMES):
            rows = run['drivers'][identity]['laps'][2:]
            assert len(rows) == 48
            ax.plot([r['lap'] for r in rows], [r['lap_s'] for r in rows],
                    color=colors[i], lw=1.8, ls='-' if i < 6 else (0, (5, 2)), label=NAMES[identity])
        ax.set_title(label, loc='left', fontsize=14, pad=12)
        ax.set_ylabel('Lap time (seconds)')
        ax.grid(axis='y', color='#e2e8f0', lw=.7)
        ax.set_axisbelow(True)
        ax.axvline(25.5, color='#64748b', ls=(0, (3, 3)), lw=1.1)
        ax.xaxis.set_major_locator(MultipleLocator(5))
        ax.yaxis.set_major_locator(MaxNLocator(6))
        ax.margins(x=.015, y=.1)
    handles, labels = axes[0].get_legend_handles_labels()
    fig.legend(handles, labels, loc='upper left', bbox_to_anchor=(.083, .865), ncol=5,
               frameon=False, fontsize=12, columnspacing=1.7, handlelength=2.5)
    axes[1].set_xlabel('Completed lap')
    fig.text(.09, .047, 'Laps 1-2 excluded. Dashed vertical line: fresh tyre sets after lap 25, without pit-lane travel.', fontsize=11, color='#64748b')
    fig.text(.09, .023, 'Season baseline, qualifying, fuel and temperature settings match. Changes are in stint character and tyre pace degradation.', fontsize=11, color='#64748b')
    for suffix in ['.png', '.svg']:
        fig.savefig(args.output.with_suffix(suffix), dpi=150, facecolor='white')
    plt.close(fig)
    args.output.with_suffix('.json').write_text(json.dumps(metrics, indent=2)+'\n', encoding='utf-8')
    for label in ['before', 'after']:
        print(label, [{k: v for k, v in s.items() if k not in ['pairs', 'individual_slowdown_s']}
                      for s in metrics[label]])


if __name__ == '__main__':
    main()
