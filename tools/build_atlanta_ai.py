"""Build Atlanta AI from current road geometry and a clean F11 recording.

python tools/build_atlanta_ai.py --telemetry PATH [--speeds-only]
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
from quad_oval import shape_quad_oval, quad_oval_tuning

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'content/tracks/atlanta'


def curvature(points, i):
    n = len(points)-1
    a,b,c = points[(i-3)%n],points[i],points[(i+3)%n]
    ab,bc = math.dist(a,b),math.dist(b,c)
    return math.sqrt(sum(((z-y)/bc-(y-x)/ab)**2 for x,y,z in zip(a,b,c)))/((ab+bc)*.5)


def straight_weight(points, i):
    """Match the curvature mask in icr2_driver.gd::_tow_straight_weight."""
    t = min(1.0,max(0.0,(curvature(points,i)-.0005)/.0035))
    return 1-t*t*(3-2*t)


def build(telemetry, speeds_only=False):
    def read(name):
        return json.loads((PACKAGE / name).read_text())

    def write(name, data):
        (PACKAGE / name).write_text(json.dumps(data, separators=(',', ':'))+'\n')

    cfg = telemetry.with_suffix('.cfg')
    if not cfg.exists() or 'res://content/tracks/atlanta/session.json' not in cfg.read_text():
        raise ValueError('Recording metadata must identify Atlanta')
    fields = ('time_s', 'track_x_m', 'track_y_m', 'track_z_m', 'speed_kph',
              'surface', 'pit_limit', 'grounded', 'wall_delta_v_mps', 'fuel_gal',
              'wind_forward_mps', 'slipstream_strength', 'dirty_air_strength')
    with telemetry.open(newline='') as handle:
        rows = [{k: row[k] for k in fields} for row in csv.DictReader(handle)]
    laps = clean_laps(rows, read('ai/timing_gates.json')['gates'])
    laps = [(s,i,j) for s,i,j in laps if all(max(float(r['slipstream_strength']),
            float(r['dirty_air_strength'])) < .001 for r in rows[i:j+1])]
    if not laps:
        raise ValueError('No clean-air lap without tow or dirty air')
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
        trace.append((s, fraction, float(row['speed_kph'])/3.6, float(row['wind_forward_mps'])))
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
    # Smooth over +/-20 m at the profile's two-metre spacing.
    weights = [(d, 1+math.cos(math.pi*d/20)) for d in range(-20,21,2)]
    weight_sum = sum(w for _,w in weights)
    speeds = [sum(interpolate(s+d,2) for d in (-2,0,2))/3 for s in ss]

    def point(s, fraction=None, inset=None):
        i = min(bisect.bisect_right(stations,s)-1,len(samples)-2)
        f = (s-stations[i])/(stations[i+1]-stations[i])
        outer,inner = [[a+(b-a)*f for a,b in zip(samples[i][edge],samples[i+1][edge])]
                       for edge in ('outer','inner')]
        width = math.hypot(inner[0]-outer[0],inner[2]-outer[2])
        if inset is not None:
            fraction = inset/width if inset > 0 else 1+inset/width
        fraction = max(1.7/width,min(1-1.7/width,fraction))
        return [round(a+(b-a)*fraction,5) for a,b in zip(outer,inner)]

    def closed(points):
        return points+[points[0]]

    if speeds_only:
        corridor = read('ai/racing_corridor.json')
        race = corridor['reference_points']
        if len(race) != count+1 or race != read('ai/race_line.json')['points']:
            raise ValueError('Rebuild Atlanta geometry before updating speeds')
    else:
        # Leave passing clearance on either side of the main line.
        fractions = [sum(interpolate(s+d,1)*w for d,w in weights)/weight_sum for s in ss]
        fractions = [.5+.08*(f-.5) for f in fractions]
        race = closed([point(s,f) for s,f in zip(ss,fractions)])
        corridor = dict(schema_version=1,units='metres',physical_corridor_width=True,reference_points=race)
        for name,inset in [('outer',1.7),('inner',-1.7),('outside',3.5),('inside',-3.5)]:
            corridor[name] = closed([point(s,inset=inset) for s in ss])
        shape_quad_oval(corridor, lap)

    # Remove the planner's first-order wind term before live session wind is
    # applied. Smooth across curvature changes and the lap timing seam.
    neutral = [v-(2/3)*interpolate(s,3)*straight_weight(race,i)
               for i,(v,s) in enumerate(zip(speeds,ss))]
    speeds = [sum(neutral[(i+d//2)%count]*w for d,w in weights)/weight_sum
              for i in range(count)]
    # Bound alternate grooves by the existing kinematic controller's turn limits.
    tactical = speeds.copy()
    for path in [race,corridor['inside'],corridor['outside']]:
        for i in range(count):
            bend = curvature(path,i)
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
        roster_reference_lap_s=21.097133,driver_pace_spread=2.0,driver_speed_weighting='profile_range',
        source=f'Player telemetry {telemetry.name}. Fastest clean-air lap mapped by track distance with the AI straight-line wind term removed.',
        source_sha256=hashlib.sha256(telemetry.read_bytes()).hexdigest(),
        source_metadata_sha256=hashlib.sha256(cfg.read_bytes()).hexdigest(),
        geometry_sha256=hashlib.sha256((PACKAGE/'banking.json').read_bytes()).hexdigest(),
        source_rows=[start+2,end+2],source_lap_s=seconds,clean_laps_s=[s for s,_,_ in laps],
        source_fuel_gal=[float(rows[i]['fuel_gal']) for i in [start,end]])
    # The trace already includes its fuel load. Offset the runtime's absolute
    # fuel penalty at that load, retaining its fuel differences between stints.
    fuel_penalty = sum(profile['source_fuel_gal'])/2*.0218
    # Atlanta's 2001 field at strength 100, benchmarked with 30.9 gal and
    # warm tyres. Aim for 24.8-24.95 s for the front five and 25.1 s midfield.
    roster_scale = 1.014
    profile['baseline_speed_scale'] = (1+fuel_penalty/profile['reference_lap_s'])*roster_scale
    profile['pace_calibration'] = dict(basis='Recorded fuel load, shared ICR2 0.0218 s/gal model',
        source_fuel_penalty_s=fuel_penalty,roster_scale=roster_scale,
        method='Compensate source fuel once and calibrate the Atlanta field at strength 100.')
    write('ai/race.lp.json',profile)
    print(json.dumps({k:profile[k] for k in ['source_lap_s','reference_lap_s','source_fuel_gal','clean_laps_s']},indent=2))
    print(f'Built {count} Atlanta samples: {min(speeds)*3.6:.1f}-{max(speeds)*3.6:.1f} km/h')
    if speeds_only:
        return
    write('ai/race_line.json',dict(schema_version=1,units='metres',points=race))
    write('ai/racing_corridor.json',corridor)
    regions=[]
    for name,a,b in [('turns_1_2',300,1069),('turns_3_4',1384,2152)]:
        i,j=[round(s/lap*count)%count for s in (a,b)]
        regions.append(dict(id=name,entry_index=i,exit_index=j,entry_point=race[i],exit_point=race[j]))
    write('ai/corner_regions.json',dict(schema_version=1,units='metres',reference_point_count=count,
        notes='Hold the chosen lane through each banked complex.',regions=regions))
    if not (PACKAGE/'ai/profiles.json').exists():
        profiles = json.loads((ROOT/'content/tracks/mile_oval/ai/profiles.json').read_text())
        profiles['classes']['open_wheel'].update(ai_max_dirty_air_speed_loss=.015, cold_tyre_penalty_scale=.60)
        write('ai/profiles.json',profiles)
    write('ai/pit_out.lp.json',dict(schema_version=1,departure_kph=30,cruise_kph=175,merge_acceleration_m=320,
        exit_speed_by_remaining_m=[[1,285],[57,271],[215,242],[339,217],[486,204],
                                   [635,195],[782,184],[930,150],[1036,96.56064],[1100,96.56064]],
        speed_curve_source='Player Atlanta practice pit exit on 11 Dec 2026, 68.14-86.54 s. '
                           'Speeds rounded at apron landmarks, with the final 57 m carried forward to the AI join.'))
    write('ai/racecraft.json',dict(schema_version=1,overrides=dict(quad_oval_tuning(110, 12, 9, 33),
        green_launch_row_delay_s=.3,green_launch_lane_hold_s=8.0)))
    manifest=read('manifest.json')
    manifest['supported_session_modes']=['private_testing','practice','qualifying','race']
    manifest['limit_roster_to_pit_boxes']=True
    manifest['description']='ICR2-derived Atlanta layout with player-reference AI, 28 pit stalls and representative scenery.'
    write('manifest.json',manifest)


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--telemetry',type=Path,required=True)
    parser.add_argument('--speeds-only',action='store_true',help='Keep existing lines, pit data and racecraft settings')
    args = parser.parse_args()
    build(args.telemetry,args.speeds_only)
