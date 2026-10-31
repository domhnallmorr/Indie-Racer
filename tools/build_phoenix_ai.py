"""Build Phoenix AI from current road geometry and a clean F11 recording.

python tools/build_phoenix_ai.py --telemetry PATH
Re-run after road edits; no source DAT or original ICR2 LP files are needed.
"""
import argparse
import bisect
import csv
import hashlib
import json
import math
from pathlib import Path

from build_icr2_profile import clean_laps

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'content/tracks/phoenix'


def dogleg_apex_weight(s):
    """Smooth local apex bias, with zero slope/curvature at each join."""
    entry, apex, exit = 610.0, 765.0, 920.0
    if not entry < s < exit:
        return 0.0
    t = (s-entry)/(apex-entry) if s <= apex else (exit-s)/(exit-apex)
    return t*t*t*(10+t*(-15+6*t))


def build(telemetry):
    def read(name):
        return json.loads((PACKAGE / name).read_text())

    def write(name, data):
        (PACKAGE / name).write_text(json.dumps(data, separators=(',', ':'))+'\n')

    cfg = telemetry.with_suffix('.cfg')
    if not cfg.exists() or 'res://content/tracks/phoenix/session.json' not in cfg.read_text():
        raise ValueError('Recording metadata must identify Phoenix')
    fields = ('time_s', 'track_x_m', 'track_y_m', 'track_z_m', 'speed_kph',
              'surface', 'pit_limit', 'grounded', 'wall_delta_v_mps', 'fuel_gal')
    with telemetry.open(newline='') as handle:
        rows = [{k: row[k] for k in fields} for row in csv.DictReader(handle)]
    laps = clean_laps(rows, read('ai/timing_gates.json')['gates'])
    seconds, start, end = min(laps)
    samples = read('banking.json')['samples']
    lap = read('ai/reference_paths.json')['reference_length_m']
    stations = [p['distance_m'] for p in samples]
    if stations[-1] < lap-.01:
        samples.append(dict(samples[0], distance_m=lap))
        stations.append(lap)
    centres = [[(a+b)/2 for a,b in zip(p['outer'], p['inner'])] for p in samples]
    trace = []
    for row in rows[start:end+1]:
        x, z = [float(row['track_'+k+'_m']) for k in 'xz']
        best = (math.inf, 0, 0)
        for i, (a,b) in enumerate(zip(centres, centres[1:])):
            dx, dz = b[0]-a[0], b[2]-a[2]
            f = max(0, min(1, ((x-a[0])*dx+(z-a[2])*dz)/(dx*dx+dz*dz)))
            error = (x-a[0]-f*dx)**2+(z-a[2]-f*dz)**2
            if error < best[0]:
                best = error, i, f
        _, i, f = best
        outer, inner = [[a+(b-a)*f for a,b in zip(samples[i][edge], samples[i+1][edge])]
                        for edge in ('outer', 'inner')]
        dx,dz = inner[0]-outer[0], inner[2]-outer[2]
        fraction = ((x-outer[0])*dx+(z-outer[2])*dz)/(dx*dx+dz*dz)
        width = math.hypot(dx,dz)
        if not -.5/width <= fraction <= 1+.5/width:
            raise ValueError('Reference lap lies outside the current racing surface')
        s = (stations[i]+(stations[i+1]-stations[i])*f) % lap
        trace.append((s, fraction, float(row['speed_kph'])/3.6))
    trace.sort()
    wrapped = [(trace[-1][0]-lap, *trace[-1][1:])]+trace+[(trace[0][0]+lap, *trace[0][1:])]
    keys = [p[0] for p in wrapped]
    if max(b-a for a,b in zip(keys, keys[1:])) > 10:
        raise ValueError('Reference lap has a spatial gap exceeding 10 m')

    def interpolate(s, field):
        i = bisect.bisect_right(keys, s % lap)
        a,b = wrapped[i-1],wrapped[i]
        f = ((s % lap)-a[0])/max(1e-9,b[0]-a[0])
        return a[field]+(b[field]-a[field])*f

    count = math.ceil(lap/2)
    ss = [lap*i/count for i in range(count)]
    # Smooth measured lateral movement over +/-20 m, retaining the dogleg line.
    weights = [(d, 1+math.cos(math.pi*d/20)) for d in range(-20,21,2)]
    fractions = [sum(interpolate(s+d,1)*w for d,w in weights)/sum(w for _,w in weights) for s in ss]
    # A human can use both road edges in clean air. Keep RACE between PASS1
    # and PASS2 with at least a car's passing clearance on either side.
    fractions = [.5+.25*(f-.5) for f in fractions]
    speeds = [sum(interpolate(s+d,2) for d in (-2,0,2))/3 for s in ss]

    def point(s, fraction=None, inset=None):
        i = min(bisect.bisect_right(stations,s)-1,len(samples)-2)
        f = (s-stations[i])/(stations[i+1]-stations[i])
        outer,inner = [[a+(b-a)*f for a,b in zip(samples[i][edge],samples[i+1][edge])]
                       for edge in ('outer','inner')]
        width = math.hypot(inner[0]-outer[0],inner[2]-outer[2])
        if inset is not None:
            fraction = inset/width if inset > 0 else 1+inset/width
        else:
            # Cut the dogleg apex while leaving 3.6 m to the inside passing
            # centre (1.7 m from the road edge at the apex). Interpolate in
            # road cross-sections so height follows the banking as well.
            weight = dogleg_apex_weight(s)
            fraction += weight*((1-5.3/width)-fraction)
        fraction = max(1.7/width,min(1-1.7/width,fraction))
        return [round(a+(b-a)*fraction,5) for a,b in zip(outer,inner)]

    def closed(points):
        return points+[points[0]]

    race = closed([point(s,f) for s,f in zip(ss,fractions)])
    corridor = dict(schema_version=1,units='metres',physical_corridor_width=True,reference_points=race)
    for name,inset in [('outer',1.7),('inner',-1.7),('outside',3.5),('inside',-3.5)]:
        corridor[name] = closed([point(s,inset=inset+1.8*dogleg_apex_weight(s)
                                      if name == 'inside' else inset) for s in ss])
    for i in range(count):
        if min(math.dist(race[i],corridor[key][i]) for key in ('inside','outside')) < 3.4:
            raise ValueError('Racing groove must leave 3.4 m clearance to each passing path')
    # Bound alternate grooves by the existing kinematic controller's turn limits.
    tactical = speeds.copy()
    for path in [race,corridor['inside'],corridor['outside']]:
        for i in range(count):
            a,b,c = path[(i-3)%count],path[i],path[(i+3)%count]
            ab,bc = math.dist(a,b),math.dist(b,c)
            u,v = [[(q[k]-p[k])/length for k in range(3)] for p,q,length in [(a,b,ab),(b,c,bc)]]
            bend = math.dist(u,v)/((ab+bc)*.5)
            tactical[i] = min(tactical[i],math.sqrt(45/max(1e-5,bend)),1.2/max(1e-5,bend))
    distances = [math.dist(race[i],race[i+1]) for i in range(count)]
    for _ in range(3):
        for i in reversed(range(count)):
            tactical[i] = min(tactical[i],math.sqrt(tactical[(i+1)%count]**2+24*distances[i]))
        for i in range(count):
            j=(i+1)%count
            tactical[j] = min(tactical[j],math.sqrt(tactical[i]**2+10*distances[i]))
    profile = dict(schema_version=1,method='ICR2',units='metres, seconds',reference_points=race,
        speed_mps=speeds,tactical_speed_mps=tactical,
        reference_lap_s=sum(2*d/(speeds[i]+speeds[(i+1)%count]) for i,d in enumerate(distances)),
        roster_reference_lap_s=21.097133,driver_pace_spread=.45,driver_speed_weighting='profile_range',
        source=f'Player telemetry {telemetry.name}; fastest clean ordered lap; measured speeds without lap-time normalization. Lateral trace smoothed over +/-20 m, compressed to the central quarter for passing clearance, and projected onto current road. Authored dogleg apex bias over stations 610-920 m; racing centre 5.3 m and inside passing centre 1.7 m from inner edge at station 765 m.',
        source_sha256=hashlib.sha256(telemetry.read_bytes()).hexdigest(),
        geometry_sha256=hashlib.sha256((PACKAGE/'banking.json').read_bytes()).hexdigest(),
        source_rows=[start+2,end+2],source_lap_s=seconds,clean_laps_s=[s for s,_,_ in laps],
        source_fuel_gal=[float(rows[i]['fuel_gal']) for i in [start,end]])
    # The trace already includes its fuel load. Offset the runtime's absolute
    # fuel penalty at that load, retaining its fuel differences between stints.
    fuel_penalty = sum(profile['source_fuel_gal'])/2*.0218
    profile['baseline_speed_scale'] = 1+fuel_penalty/profile['reference_lap_s']
    profile['pace_calibration'] = dict(basis='Recorded fuel load, shared ICR2 0.0218 s/gal model',
        source_fuel_penalty_s=fuel_penalty,
        method='Compensate source fuel once via baseline_speed_scale; raw measured speed samples stay unchanged.')
    write('ai/race_line.json',dict(schema_version=1,units='metres',points=race))
    write('ai/racing_corridor.json',corridor)
    regions=[]
    for name,a,b in [('turns_1_2',140,560),('dogleg',600,920),('turns_3_4',950,1450)]:
        i,j=[round(s/lap*count)%count for s in (a,b)]
        regions.append(dict(id=name,entry_index=i,exit_index=j,entry_point=race[i],exit_point=race[j]))
    write('ai/corner_regions.json',dict(schema_version=1,units='metres',reference_point_count=count,
        notes='Hold the chosen lane through each turn complex and the revised backstretch dogleg.',regions=regions))
    write('ai/race.lp.json',profile)
    write('ai/profiles.json',json.loads((ROOT/'content/tracks/mile_oval/ai/profiles.json').read_text()))
    write('ai/pit_out.lp.json',dict(schema_version=1,departure_kph=55,cruise_kph=150,merge_acceleration_m=240))
    write('ai/racecraft.json',dict(schema_version=1,overrides=dict(passing_speed_factor=1.0,
        lane_blend_distance_m=110,collision_guard_gap_m=12,green_launch_row_delay_s=.3,green_launch_lane_hold_s=8.0)))
    manifest=read('manifest.json')
    manifest['supported_session_modes']=['private_testing','practice','qualifying','race']
    manifest['limit_roster_to_pit_boxes']=True
    manifest['description']='ICR2-derived Phoenix layout with player-reference AI and 28 pit stalls. Placeholder scenery.'
    write('manifest.json',manifest)
    print(json.dumps({k:profile[k] for k in ['source_lap_s','reference_lap_s','source_fuel_gal','clean_laps_s']},indent=2))
    print(f'Built {count} Phoenix samples: {min(speeds)*3.6:.1f}-{max(speeds)*3.6:.1f} km/h')


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--telemetry',type=Path,required=True)
    build(parser.parse_args().telemetry)
