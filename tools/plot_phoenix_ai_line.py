"""Plot Phoenix's AI racing and passing lines against its physical road edges."""
import argparse
import json
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=ROOT / 'builds/phoenix_ai_line')
    args = parser.parse_args()
    package = ROOT / 'content/tracks/phoenix'
    samples = json.loads((package / 'banking.json').read_text())['samples']
    race = np.array(json.loads((package / 'ai/race_line.json').read_text())['points'])
    corridor = json.loads((package / 'ai/racing_corridor.json').read_text())
    passing = {key: np.array(corridor[key])[:, [0, 2]] for key in ('inside', 'outside')}
    # banking.json supplies the same outer/inner vertices used by RacingSurface.
    outer, inner = [np.array([s[key] for s in samples]) for key in ('outer', 'inner')]
    outer, inner = [np.vstack([edge, edge[0]])[:, [0, 2]] for edge in (outer, inner)]
    line = race[:, [0, 2]]
    centre = (outer + inner) / 2
    a, delta = centre[:-1], np.diff(centre, axis=0)
    lengths = np.linalg.norm(delta, axis=1)
    stations = np.r_[0, np.cumsum(lengths)]
    projected_s, outer_gap, inner_gap = [], [], []
    for point in line:
        fraction = np.clip(np.sum((point - a) * delta, axis=1) / lengths**2, 0, 1)
        nearest = a + fraction[:, None] * delta
        i = np.argmin(np.sum((point - nearest)**2, axis=1))
        f = fraction[i]
        o, n = [edge[i] + f * (edge[i+1] - edge[i]) for edge in (outer, inner)]
        width = np.linalg.norm(n - o)
        lateral = np.dot(point - o, n - o) / width
        projected_s.append(stations[i] + f * lengths[i])
        outer_gap.append(lateral)
        inner_gap.append(width - lateral)
    # The repeated closing point should appear at the end of the lower panel.
    projected_s[-1] = stations[-1]
    s = np.array(projected_s)
    order = np.argsort(s)
    plt.rcParams.update({'font.family': 'DejaVu Sans', 'font.size': 11,
                         'axes.spines.top': False, 'axes.spines.right': False,
                         'svg.fonttype': 'none'})
    fig, (ax, gap) = plt.subplots(2, 1, figsize=(14, 10),
                                  gridspec_kw={'height_ratios': [2.5, 1]})
    fig.suptitle('Phoenix | AI racing / passing lines and track limits', fontsize=21, weight='bold', y=.98)
    fig.text(.5, .94, 'Current project geometry • top view in Godot X/Z coordinates • metres',
             ha='center', color='#64748b')
    ax.fill(outer[:, 0], outer[:, 1], color='#e2e8f0')
    ax.fill(inner[:, 0], inner[:, 1], color='white')
    for points, color, label, width in [(outer, '#2563eb', 'Outer road edge', 1.8),
                                       (inner, '#d97706', 'Inner road edge', 1.8),
                                       (line, '#dc2626', 'AI base racing line', 1.9)]:
        ax.plot(points[:, 0], points[:, 1], color=color, label=label, lw=width)
    for key, color, label in [('inside', '#059669', 'Inside AI passing line'),
                               ('outside', '#9333ea', 'Outside AI passing line')]:
        points = passing[key]
        ax.plot(points[:, 0], points[:, 1], color=color, label=label,
                lw=1.5, ls=(0, (5, 3)))
    ax.plot([outer[0, 0], inner[0, 0]], [outer[0, 1], inner[0, 1]], color='#0f172a', lw=2)
    ax.annotate('Start / finish', line[0], xytext=(15, 20), textcoords='offset points', fontsize=10)
    for index in (80, 325, 560, 740):
        ax.annotate('', xy=line[index+12], xytext=line[index],
                    arrowprops={'arrowstyle': '->', 'color': '#dc2626', 'lw': 2})
    ax.text(245, 10, 'Turns 1–2', ha='center', color='#475569')
    ax.text(-245, 10, 'Turns 3–4', ha='center', color='#475569')
    ax.text(-10, -105, 'Dogleg', ha='center', color='#475569')
    ax.set(aspect='equal', xlabel='X (m)', ylabel='Z (m)')
    ax.invert_yaxis()
    ax.legend(loc='upper center', bbox_to_anchor=(.5, 1.19), ncol=3, frameon=False)
    for values, color, label in [(outer_gap, '#2563eb', 'To outer road edge'),
                                  (inner_gap, '#d97706', 'To inner road edge')]:
        values = np.array(values)
        gap.plot(s[order], values[order], color=color, label=label, lw=1.7)
        i = np.argmin(values)
        gap.scatter(s[i], values[i], color=color, s=28, zorder=3)
        gap.annotate(f'Min {values[i]:.2f} m', (s[i], values[i]),
                     xytext=(7, -17 if color == '#2563eb' else 10), textcoords='offset points', color=color)
    gap.set(xlabel='Distance around road centreline from start / finish (m)',
            ylabel='Base line clearance (m)', ylim=(0, max(outer_gap + inner_gap) + 2))
    gap.legend(loc='upper right', frameon=False)
    for axes in (ax, gap):
        axes.grid(color='#cbd5e1', alpha=.4, lw=.6)
        axes.set_axisbelow(True)
    fig.text(.08, .025, 'Lower panel: clearance from the base racing line (car centre); car width is not subtracted.\n'
             'Dashed paths show the stored inside / outside passing lines; runtime manoeuvres may blend between paths.',
             color='#64748b', fontsize=10)
    fig.subplots_adjust(left=.08, right=.97, top=.83, bottom=.12, hspace=.34)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    for extension in ('png', 'svg'):
        fig.savefig(args.output.with_suffix('.' + extension), dpi=180, facecolor='white')
    # A close view makes metre-scale changes at the dogleg easy to inspect.
    detail, zoom = plt.subplots(figsize=(13, 5))
    for points, color, label, style in [
            (outer, '#2563eb', 'Outer road edge', '-'),
            (inner, '#d97706', 'Inner road edge', '-'),
            (line, '#dc2626', 'AI base racing line', '-'),
            (passing['inside'], '#059669', 'Inside AI passing line', '--'),
            (passing['outside'], '#9333ea', 'Outside AI passing line', '--')]:
        zoom.plot(points[:, 0], points[:, 1], color=color, label=label, ls=style, lw=2)
    zoom.set(xlim=(-205, 170), ylim=(-95, -195), aspect='equal',
             xlabel='X (m)', ylabel='Z (m)', title='Phoenix | dogleg apex detail')
    zoom.grid(color='#cbd5e1', alpha=.4, lw=.6)
    zoom.legend(loc='lower center', ncol=3, frameon=False, fontsize=10)
    detail.tight_layout()
    for extension in ('png', 'svg'):
        detail.savefig(args.output.with_name(args.output.name + '_dogleg').with_suffix('.' + extension),
                       dpi=180, facecolor='white')
    permitted_inner = np.array(corridor['inner'])[:, [0,2]]
    permitted_outer = np.array(corridor['outer'])[:, [0,2]]
    span = permitted_inner-permitted_outer
    lateral = np.sum((line-permitted_outer)*span,axis=1)/np.sum(span**2,axis=1)
    summary = {'ai_points': len(line)-1, 'boundary_samples': len(samples),
               'min_outer_clearance_m': min(outer_gap), 'min_inner_clearance_m': min(inner_gap),
               'over_inner_paint_samples': int(sum(i < 0 for i in inner_gap)),
               'outside_permitted_corridor_samples': int(sum((lateral < 0) | (lateral > 1)))}
    args.output.with_suffix('.json').write_text(json.dumps(summary, indent=2) + '\n')
    print(json.dumps(summary, indent=2))
    print(args.output.with_suffix('.png'))


if __name__ == '__main__':
    main()
