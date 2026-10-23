"""Summarize an uninterrupted tyre stint and replay rolling/scrub tuning.

Usage: python tools/analyse_tyre_stint.py path/to/practice.csv
Replay uses recorded contact states, not a new driving simulation.
"""
import argparse
import csv
import json
import math
import re
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("csv", type=Path)
parser.add_argument("--output", type=Path)
args = parser.parse_args()
metadata = args.csv.with_suffix(".cfg").read_text(encoding="utf-8")

def parameter(name):
    match = re.search(r'"' + re.escape(name) + r'": ([0-9.eE+-]+)', metadata)
    if not match:
        raise ValueError("Missing physics parameter: " + name)
    return float(match[1])

corners = ["fl", "fr", "rl", "rr"]
front_fraction = parameter("front_weight_fraction")
wheelbase = parameter("wheelbase_m")
front_track = parameter("front_track_m")
rear_track = parameter("rear_track_m")
reference_speed = parameter("slip_reference_speed_mps")
rolling = [0.0] * 4
plain = [0.0] * 4
scrub = [0.0] * 4
post_peak_scrub = [0.0] * 4
post_peak_seconds = [0.0] * 4
first_zero = {}
first = last = None
previous = None
with args.csv.open(encoding="utf-8", newline="") as handle:
    for row in csv.DictReader(handle):
        # Ignore a partially flushed last row in a running game's file.
        if any(row.get(c + "_condition") is None for c in corners):
            continue
        conditions = [float(row[c + "_condition"]) for c in corners]
        fuel = float(row["fuel_gal"])
        if first is None:
            first = {"fuel_gal": fuel, "conditions": conditions}
        if previous and (fuel > previous[0] + .01 or any(a > b + .01 for a, b in zip(conditions, previous[1]))):
            raise ValueError("Select a single stint; telemetry contains refuelling or tyre replacement")
        previous = fuel, conditions
        last = {"time_s": float(row["time_s"]), "fuel_gal": fuel, "conditions": conditions}
        for corner, condition in zip(corners, conditions):
            if condition <= 0 and corner not in first_zero:
                first_zero[corner] = last.copy()
        if float(row["pit_limit"]) or fuel >= first["fuel_gal"] - .001:
            continue
        dt = float(row["dt_s"])
        u, v = float(row["u_mps"]), float(row["v_left_mps"])
        yaw, steer = math.radians(float(row["yaw_deg_s"])), math.radians(float(row["steer_deg"]))
        mass = float(row["vehicle_mass_kg"])
        loads = [float(row[c + "_load_n"]) for c in corners]
        total_load = sum(loads)
        for i, corner in enumerate(corners):
            if loads[i] <= 0 or total_load <= 0:
                continue
            front = i < 2
            fraction = front_fraction if front else 1 - front_fraction
            x = wheelbase * (1 - front_fraction) if front else -wheelbase * front_fraction
            y = (1 if i % 2 == 0 else -1) * (front_track if front else rear_track) * .5
            ux, vy = u - yaw * y, v + yaw * x
            longitudinal = ux * math.cos(steer) + vy * math.sin(steer) if front else ux
            lateral = -ux * math.sin(steer) + vy * math.cos(steer) if front else vy
            distance = dt * math.hypot(longitudinal, lateral)
            plain[i] += distance
            rolling[i] += distance * 4 * loads[i] / total_load
            slip_speed = float(row[corner + "_slip_ratio"]) * max(abs(longitudinal), reference_speed)
            work = abs(float(row[corner + "_fx_n"]) * slip_speed) + abs(float(row[corner + "_fy_n"]) * lateral)
            equivalent = dt * work / max(mass * 9.81 * fraction * .5, 1)
            scrub[i] += equivalent
            demand = float(row[corner + "_demand"])
            excess = min(max(demand - 1, 0), 1)
            # Mirrors load_scrub_v3; these integrals replay that tuning explicitly.
            post_peak_scrub[i] += equivalent * min(9, 1 + 8 * excess * excess)
            if demand > 1:
                post_peak_seconds[i] += dt

result = {"source": args.csv.name, "first": first, "last": last, "first_zero": first_zero,
          "plain_contact_m": plain, "load_weighted_contact_m": rolling, "scrub_work_equivalent_m": scrub,
          "fuel_used_gal": first["fuel_gal"] - last["fuel_gal"],
          "post_peak_scrub_equivalent_m": post_peak_scrub, "post_peak_seconds": post_peak_seconds,
          "post_peak_replay": {"gain": 8.0, "max_multiplier": 9.0}}
encoded = json.dumps(result, indent=2)
print(encoded)
if args.output:
    args.output.write_text(encoded + "\n", encoding="utf-8")
