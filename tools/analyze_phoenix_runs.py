"""Compare recent clean Phoenix laps with the installed AI reference."""
import argparse
from datetime import date
import json
from pathlib import Path

import numpy as np
import pandas as pd

from build_icr2_profile import clean_laps

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'content/tracks/phoenix'
FIELDS = ['time_s', 'track_x_m', 'track_y_m', 'track_z_m', 'speed_kph',
          'surface', 'pit_limit', 'grounded', 'wall_delta_v_mps', 'fuel_gal']
SECTORS = [('turns_1_2', 140, 450), ('turn_2_exit', 450, 610),
           ('dogleg', 610, 920), ('turns_3_4', 950, 1450)]


def project(xz):
    samples = json.loads((PACKAGE / 'banking.json').read_text())['samples']
    lap = json.loads((PACKAGE / 'ai/reference_paths.json').read_text())['reference_length_m']
    samples.append(dict(samples[0], distance_m=lap))
    edges = [np.array([p[key] for p in samples])[:, [0, 2]] for key in ('outer', 'inner')]
    centre = sum(edges) / 2
    a, delta = centre[:-1], np.diff(centre, axis=0)
    stations = np.array([p['distance_m'] for p in samples])
    result = []
    for chunk in np.array_split(xz, max(1, len(xz)//1000)):
        f = np.clip(np.sum((chunk[:, None] - a)*delta, axis=2)/np.sum(delta**2, axis=1), 0, 1)
        error = np.sum((chunk[:, None] - a - f[:, :, None]*delta)**2, axis=2)
        idx = error.argmin(axis=1)
        f = f[np.arange(len(chunk)), idx]
        outer, inner = [edge[idx]+f[:, None]*(edge[idx+1]-edge[idx]) for edge in edges]
        width = np.linalg.norm(inner-outer, axis=1)
        fraction = np.sum((chunk-outer)*(inner-outer), axis=1)/width**2
        s = stations[idx]+f*(stations[idx+1]-stations[idx])
        result.append(np.column_stack((s, fraction, width)))
    return np.vstack(result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--profile', type=Path, default=PACKAGE / 'ai/race.lp.json')
    parser.add_argument('--date', default=date.today().isoformat())
    args = parser.parse_args()
    directory = Path.home() / 'AppData/Roaming/Godot/app_userdata/Oval Racer/telemetry'
    profile = json.loads(args.profile.read_text())
    gates = json.loads((PACKAGE / 'ai/timing_gates.json').read_text())['gates']
    ai_s = project(np.array(profile['reference_points'][:-1])[:, [0, 2]])[:, 0]
    reports = []
    ai_order = np.argsort(ai_s)
    for path in sorted(directory.glob('practice_'+args.date+'*.csv')):
        cfg = path.with_suffix('.cfg')
        if not cfg.exists() or 'res://content/tracks/phoenix/session.json' not in cfg.read_text():
            continue
        frame = pd.read_csv(path, usecols=FIELDS, dtype=str)
        rows = frame.to_dict('records')
        try:
            laps = clean_laps(rows, gates)
        except ValueError:
            continue
        best = min(laps)
        seconds, start, end = best
        lap = frame.iloc[start:end+1]
        spatial = project(lap[['track_x_m', 'track_z_m']].to_numpy(float))
        speed = lap.speed_kph.to_numpy(float)
        sectors = {}
        for name, a, b in SECTORS:
            mask = (spatial[:, 0] >= a) & (spatial[:, 0] < b)
            # Compare at the same player stations/time samples, rather than
            # comparing a time-weighted player mean with a spatial AI mean.
            ai_speed = np.interp(spatial[mask, 0], ai_s[ai_order],
                                 np.array(profile['speed_mps'])[ai_order])*3.6
            sectors[name] = dict(player_mean_kph=float(speed[mask].mean()),
                ai_mean_kph=float(ai_speed.mean()),
                player_inner_clearance_m=float(((1-spatial[mask, 1])*spatial[mask, 2]).mean()))
        report = dict(file=path.name, clean_laps_s=[s for s, _, _ in laps],
                      best_s=seconds, source_rows=[start+2, end+2],
                      fuel_gal=lap.fuel_gal.iloc[[0, -1]].astype(float).tolist(), sectors=sectors)
        reports.append(report)
        np.savez(ROOT / ('builds/phoenix_'+path.stem+'.npz'), spatial=spatial, speed_kph=speed)
    target = ROOT / 'builds/phoenix_run_analysis.json'
    target.write_text(json.dumps(dict(profile=str(args.profile), runs=reports), indent=2)+'\n')
    print(target.read_text())
    if reports:
        import matplotlib
        matplotlib.use('Agg')
        import matplotlib.pyplot as plt
        current = json.loads((PACKAGE / 'ai/race.lp.json').read_text())
        best = min(reports, key=lambda report: report['best_s'])
        trace = np.load(ROOT / ('builds/phoenix_'+Path(best['file']).stem+'.npz'))
        fig, axes = plt.subplots(2, 1, figsize=(13, 9), layout='constrained')
        samples = json.loads((PACKAGE / 'banking.json').read_text())['samples']
        for edge in ('outer', 'inner'):
            points = np.array([p[edge] for p in samples]+[samples[0][edge]])
            axes[0].plot(points[:, 0], points[:, 2], color='#94a3b8', lw=1)
        for data, label, color in [(profile, 'Previous AI', '#64748b'),
                                    (current, 'Updated AI', '#dc2626')]:
            points = np.array(data['reference_points'])
            axes[0].plot(points[:, 0], points[:, 2], label=label, color=color)
            s = project(points[:-1, [0, 2]])[:, 0]
            order = np.argsort(s)
            axes[1].plot(s[order], np.array(data['speed_mps'])[order]*3.6,
                         label=label, color=color)
        order = np.argsort(trace['spatial'][:, 0])
        axes[1].plot(trace['spatial'][order, 0], trace['speed_kph'][order],
                     label=f"Player {best['best_s']:.3f} s", color='#16a34a', ls='--', lw=1)
        axes[0].set(title='Phoenix racing line: corner entry, apex and exit',
                    aspect='equal', xlabel='X (m)', ylabel='Z (m)')
        axes[0].invert_yaxis()
        axes[1].set(title='Measured speed reference (before runtime fuel, driver and traffic effects)',
                    xlabel='Track station from start / finish (m)', ylabel='Speed (km/h)')
        axes[1].axvspan(450, 610, alpha=.1, color='#2563eb', label='Turn 2 exit')
        for ax in axes:
            ax.legend()
            ax.grid(alpha=.2)
        fig.savefig(ROOT / 'builds/phoenix_run_comparison.png', dpi=160)


if __name__ == '__main__':
    main()
