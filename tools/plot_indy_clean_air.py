"""Plot measured Indy race-mode laps; requires matplotlib. No synthetic laps."""
import argparse
import csv
import json
from pathlib import Path
import statistics

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.ticker import MaxNLocator, MultipleLocator


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('input', type=Path)
    parser.add_argument('--output', type=Path, default=Path('builds/indy_clean_air'))
    args = parser.parse_args()
    data = json.loads(args.input.read_text(encoding='utf-8'))
    wear_enabled = data.get('tyre_wear_enabled', False)
    assert data['complete'], 'Simulation must finish before plotting'
    args.output.parent.mkdir(parents=True, exist_ok=True)
    names = {'Hornish': 'S. Hornish', 'Lazier': 'B. Lazier', 'Sharpe': 'S. Sharp',
             'GregRay': 'G. Ray', 'Castroneves': 'H. Castroneves', 'DeFerran': 'G. de Ferran',
             'Cheever': 'E. Cheever', 'JaquesLazier': 'J. Lazier', 'Buhl': 'R. Buhl',
             'MichaelAndretti': 'M. Andretti'}
    order = list(names)
    plt.rcParams.update({'font.family': 'DejaVu Sans', 'font.size': 13,
                         'axes.spines.top': False, 'axes.spines.right': False,
                         'axes.labelcolor': '#334155', 'text.color': '#172033',
                         'xtick.color': '#475569', 'ytick.color': '#475569',
                         'axes.edgecolor': '#cbd5e1', 'svg.fonttype': 'none'})
    fig, axes = plt.subplots(2, 1, figsize=(15, 10), sharex=True,
                             gridspec_kw={'height_ratios': [1.35, 1], 'hspace': .30})
    fig.patch.set_facecolor('#ffffff')
    fig.subplots_adjust(left=.09, right=.98, top=.75, bottom=.12)
    title = ('Indianapolis | clean air with tyre wear' if wear_enabled
             else 'Indianapolis | clean-air lap time variation')
    fig.suptitle(title, x=.09, y=.975,
                 ha='left', fontsize=23, fontweight='bold')
    fig.text(.09, .927, f"10 drivers  /  {data['race_laps']} laps  /  seed {data['seed']}  /  AI strength {data['strength']}",
             fontsize=14, color='#475569')
    condition_label = ('Actual timed laps. Tyre wear enabled; fixed fuel and warm tyres; no traffic or drafting.'
                       if wear_enabled else 'Actual timed laps. Fixed fuel and tyre condition; no traffic, drafting or cautions.')
    fig.text(.09, .895, condition_label,
             fontsize=12, color='#64748b')
    summary = {}
    table = []
    colors = plt.get_cmap('tab10').colors
    for index, identity in enumerate(order):
        driver = data['drivers'][identity]
        rows = driver['laps']
        assert len(rows) == data['race_laps'], identity
        assert [r['lap'] for r in rows] == list(range(1, data['race_laps']+1))
        # Initial two laps remain in CSV/JSON but are excluded from the figure.
        measured = rows[2:]
        times = [r['lap_s'] for r in measured]
        mean = statistics.mean(times)
        summary[identity] = {'name': driver['name'], 'mean_s': mean,
                             'best_s': min(times), 'worst_s': max(times),
                             'range_ms': (max(times)-min(times))*1000,
                             'race_shape': driver['race_shape'],
                             'tyre_wear_rate': driver.get('tyre_wear_rate')}
        x = [r['lap'] for r in measured]
        style = '-' if index < 6 else (0, (5, 2))
        axes[0].plot(x, times, color=colors[index], lw=1.9, ls=style, label=names[identity])
        axes[1].plot(x, [(t-mean)*1000 for t in times], color=colors[index], lw=1.6, ls=style)
        for row in rows:
            table.append({'driver_id': identity, 'driver_name': driver['name'],
                          'race_shape': driver['race_shape'],
                          'tyre_wear_rate': driver.get('tyre_wear_rate'), **row})
    for ax in axes:
        ax.set_facecolor('#ffffff')
        ax.grid(axis='y', color='#e2e8f0', lw=.7)
        ax.set_axisbelow(True)
        ax.xaxis.set_major_locator(MultipleLocator(5))
        ax.yaxis.set_major_locator(MaxNLocator(6))
        ax.axvline(data['race_laps']//2+.5, color='#64748b', ls=(0, (3, 3)), lw=1.1, alpha=.75)
        ax.margins(x=.015, y=.12)
    axes[0].set_ylabel('Lap time (seconds)')
    axes[0].set_title('Measured lap times  |  lower is faster', loc='left', fontsize=14, pad=12)
    axes[1].set_ylabel('Change from driver mean (ms)')
    axes[1].set_title('Each driver relative to their own mean  |  isolates the size of variation',
                      loc='left', fontsize=14, pad=12)
    axes[1].axhline(0, color='#94a3b8', lw=.8)
    axes[1].set_xlabel('Completed lap')
    handles, labels = axes[0].get_legend_handles_labels()
    fig.legend(handles, labels, loc='upper left', bbox_to_anchor=(.083, .865), ncol=5,
               frameon=False, fontsize=12, columnspacing=1.7, handlelength=2.5)
    fig.text(.09, .047, f"Laps 1-2 excluded from plots and means. Dashed vertical line: fresh tyre set after lap {data['race_laps']//2}, without a pit stop.",
             fontsize=11, color='#64748b')
    footer = ('Fuel held at 20 gallons; tyres fully warm. Normal seeded wear rates, stint/form changes and race-distance trends remain active.'
              if wear_enabled else 'Fuel held at 20 gallons; tyres fully warm and fresh. Weekend, stint, smooth form and race-distance trends remain active.')
    fig.text(.09, .023, footer,
             fontsize=11, color='#64748b')
    for suffix in ['.png', '.svg']:
        fig.savefig(args.output.with_suffix(suffix), dpi=150, facecolor=fig.get_facecolor())
    plt.close(fig)
    with args.output.with_suffix('.csv').open('w', newline='', encoding='utf-8') as stream:
        writer = csv.DictWriter(stream, fieldnames=list(table[0]))
        writer.writeheader()
        writer.writerows(table)
    summary_path = args.output.with_name(args.output.name+'_summary.json')
    summary_path.write_text(json.dumps(summary, indent=2)+'\n', encoding='utf-8')
    print(json.dumps(summary, indent=2))


if __name__ == '__main__':
    main()
