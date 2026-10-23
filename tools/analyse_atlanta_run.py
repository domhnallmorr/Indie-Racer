"""Inspect a player telemetry CSV without changing game or saved setup data.

Usage: python tools/analyse_atlanta_run.py PATH_TO_CSV
Outputs a JSON summary and a plot under builds/atlanta_analysis/.
"""
import csv
import json
import math
import sys
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt


def peak(load, front=False, grip=.9):
    native = max(0, load) * .469078 * (1.1 if front else 1)
    efficiency = max(5000, 64554 - 2.95 * native - .0004915 * native**2)
    return load * 1.7495093867182732 * grip * efficiency / 64554


def analyse(path):
    text_fields = {'surface', 'aero_body_package', 'handling_model'}
    with path.open() as file:
        rows = [{k: v if k in text_fields else float(v)
                 for k, v in row.items()} for row in csv.DictReader(file)]
    output = Path(__file__).resolve().parents[1] / 'builds/atlanta_analysis'
    output.mkdir(parents=True, exist_ok=True)
    events = []
    last = -100
    for i, row in enumerate(rows):
        beta = abs(math.degrees(math.atan2(row['v_left_mps'], row['u_mps'])))
        if row['u_mps'] <= 20 or beta <= 10 or row['time_s'] - last <= 6:
            continue
        last = row['time_s']
        before = [r for r in rows[max(0, i-240):i+1]]
        first_rear_peak = next((r['time_s'] for r in before
                                if max(r['rl_demand'], r['rr_demand']) >= 1), None)
        events.append({
            'sideslip_10deg_time_s': last,
            'speed_kph': row['speed_kph'],
            'corner': 'Turns 3-4' if row['track_x_m'] < 0 else 'Turns 1-2',
            'wings_front_rear_deg': [row['front_wing_deg'], row['rear_wing_deg']],
            'rear_peak_first_reached_in_previous_2s': first_rear_peak,
            'min_wheels_in_contact_previous_2s': min(sum(r[w+'_contact'] for w in ['fl','fr','rl','rr']) for r in before),
            'wall_delta_v_max_previous_2s': max(r['wall_delta_v_mps'] for r in before),
            'surfaces_previous_2s': sorted({r['surface'] for r in before}),
            'max_bank_deg_previous_2s': max(math.degrees(math.acos(max(-1,min(1,r['normal_y'])))) for r in before),
            'max_abs_roll_deg_previous_2s': max(abs(r['body_roll_deg']) for r in before),
            'max_abs_pitch_deg_previous_2s': max(abs(r['body_pitch_deg']) for r in before),
            'outside_rear_load_max_n_previous_2s': max(r['rr_load_n'] for r in before),
            'temperature_grip': row['tyre_temperature_grip'],
            'minimum_tyre_condition': min(row[w+'_condition'] for w in ['fl','fr','rl','rr']),
            'brake_max_previous_2s': max(r['brake_input'] for r in before),
        })
    summary = {
        'source': str(path), 'duration_s': rows[-1]['time_s'],
        'spin_definition': 'First sideslip above 10 degrees at forward speed >20 m/s; separated by >6 seconds. This is an event marker, not the initial loss of grip.',
        'events': events,
        'rear_tyre_peak_force_at_cold_grip': {str(load): peak(load) for load in [8000,10000,12000,14000,16000]},
        'temperature_grip_values': sorted({r['tyre_temperature_grip'] for r in rows}),
        'limitations': 'Telemetry and geometry checks do not establish a measured real-world tyre curve or a validated alternative setup. Wing changes, speed, temperature and driver inputs are not independent experiments.',
    }
    (output/'summary.json').write_text(json.dumps(summary, indent=2))
    fig, axes = plt.subplots(4, 1, figsize=(11, 10), sharex=True, constrained_layout=True)
    first = events[0]['sideslip_10deg_time_s']
    window = [r for r in rows if first-4 <= r['time_s'] <= first+1]
    ts = [r['time_s'] for r in window]
    def line(ax, key, label):
        ax.plot(ts, [r[key] for r in window], label=label)
    line(axes[0], 'speed_kph', 'Speed')
    axes[0].set_ylabel('km/h')
    line(axes[1], 'front_slip_deg', 'Front slip')
    line(axes[1], 'rear_slip_deg', 'Rear slip')
    line(axes[1], 'steer_deg', 'Road-wheel steering')
    axes[1].set_ylabel('degrees')
    for wheel in ['fl','fr','rl','rr']:
        line(axes[2], wheel+'_demand', wheel.upper())
    axes[2].axhline(1, color='black', linestyle='--', linewidth=1, label='Tyre peak')
    axes[2].set_ylim(0, 2.5)
    axes[2].set_ylabel('Grip demand / peak')
    axes[3].plot(ts, [r['rr_load_n']/1000 for r in window], label='Outside rear load')
    axes[3].plot(ts, [r['rr_peak_n']/1000 for r in window], label='Outside rear force capacity')
    axes[3].set_ylabel('kN')
    axes[3].set_xlabel('Recorded session time (s)')
    for ax in axes:
        ax.axvline(first, color='firebrick', linestyle=':', label='10-degree sideslip' if ax is axes[0] else None)
        ax.grid(alpha=.2)
        ax.legend(loc='upper left', ncol=3, fontsize=8)
    fig.suptitle('Atlanta: first high-speed spin, 7° front / 6° rear wings\nRear tyres pass peak grip before the large slide; no preceding wall impact')
    fig.savefig(output/'first_spin.png', dpi=150)
    plt.close(fig)
    print(json.dumps(summary, indent=2))


if __name__ == '__main__':
    analyse(Path(sys.argv[1]))
