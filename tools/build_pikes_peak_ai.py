"""Build Pikes Peak AI from supplied ICR2 LP lines and a clean F11 recording.

python tools/build_pikes_peak_ai.py --telemetry PATH --lp-dir DIRECTORY
Re-run after road edits using Race.lp, Minrace.lp and Maxrace.lp.
"""
import argparse
import bisect
import csv
import hashlib
import json
import math
import struct
from icr2_track import UNIT
from pathlib import Path

from build_icr2_profile import clean_laps

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'content/tracks/pikes_peak'


def build(telemetry, lp_dir):
    def read(name):
        return json.loads((PACKAGE / name).read_text())

    def write(name, data):
        (PACKAGE / name).write_text(json.dumps(data, separators=(',', ':'))+'\n')

    cfg = telemetry.with_suffix('.cfg')
    if not cfg.exists() or 'res://content/tracks/pikes_peak/session.json' not in cfg.read_text():
        raise ValueError('Recording metadata must identify Pikes Peak')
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
    # Decode the supplied Papyrus RACE and corridor boundaries. Native LP
    # sample spacing is 65536 source units, matching the imported TRK stations.
    lines, provenance = {}, {}
    for name in ('Race', 'Minrace', 'Maxrace'):
        path = lp_dir / (name+'.lp')
        raw = path.read_bytes()
        n, = struct.unpack_from('<i', raw)
        if len(raw) != 4+12*n or n < 2:
            raise ValueError('Invalid LP: '+str(path))
        lines[name] = list(struct.iter_unpack('<iii', raw[4:]))
        if (n-1)*65536*UNIT < lap:
            raise ValueError('LP does not cover source lap')
        provenance[name] = dict(file=path.name, sha256=hashlib.sha256(raw).hexdigest(), samples=n)

    def lateral(name, s):
        at = (s % lap)/(65536*UNIT)
        i = min(int(at),len(lines[name])-2)
        f = at-i
        return (lines[name][i][2]*(1-f)+lines[name][i+1][2]*f)*UNIT

    # Smooth the imported groove before projecting it onto the current road.
    weights = [(d, 1+math.cos(math.pi*d/20)) for d in range(-20,21,2)]
    imported = [sum(lateral('Race',s+d)*w for d,w in weights)/sum(w for _,w in weights) for s in ss]
    outer_bound = [max(-12.192+1.7,lateral('Minrace',s)) for s in ss]
    inner_bound = [min(9.144-1.7,lateral('Maxrace',s)) for s in ss]
    outside = [d+1.8 for d in outer_bound]
    inside = [d-1.8 for d in inner_bound]
    groove = [max(lo+3.4,min(hi-3.4,d)) for lo,hi,d in zip(outside,inside,imported)]
    groove = [sum(groove[(i+d)%count] for d in range(-5,6))/11 for i in range(count)]
    groove = [max(lo+3.4,min(hi-3.4,d)) for lo,hi,d in zip(outside,inside,groove)]
    fractions = [(d+12.192)/21.336 for d in groove]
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

    race = closed([point(s,f) for s,f in zip(ss,fractions)])
    corridor = dict(schema_version=1,units='metres',physical_corridor_width=True,reference_points=race)
    for name,values in [('outer',outer_bound),('inner',inner_bound),('outside',outside),('inside',inside)]:
        corridor[name] = closed([point(s,(d+12.192)/21.336) for s,d in zip(ss,values)])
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
    # Optional per-lane caps: transfer the measured groove's acceleration
    # budget across parallel radii on the same banked road. Derive the road
    # radius from its centre, not from lateral LP movement/inflection points.
    def curvature(path, i):
        a,b,c = path[(i-8)%count],path[i],path[(i+8)%count]
        u,v = (b[0]-a[0],b[2]-a[2]),(c[0]-b[0],c[2]-b[2])
        ab,bc = math.hypot(*u),math.hypot(*v)
        angle = abs(math.atan2(u[0]*v[1]-u[1]*v[0],u[0]*v[0]+u[1]*v[1]))
        return angle/max((ab+bc)*.5,1e-6)
    lane_speeds = {}
    road_center = closed([point(s,.5) for s in ss])
    for name in ('inside','outside'):
        caps = []
        for i,s in enumerate(ss):
            outer,inner = point(s,0),point(s,1)
            width = math.hypot(outer[0]-inner[0],outer[2]-inner[2])
            outward = [(outer[k]-inner[k])/width for k in (0,2)]
            def outward_offset(a,b):
                return sum((a[k]-b[k])*outward[j] for j,k in enumerate((0,2)))
            radius = 1/max(.00001,curvature(road_center,i))
            race_radius = max(30,radius+outward_offset(race[i],road_center[i]))
            lane_radius = max(30,race_radius+outward_offset(corridor[name][i],race[i]))
            caps.append(speeds[i]*min(1,math.sqrt(lane_radius/race_radius)))
        for _ in range(3):
            for i in reversed(range(count)):
                caps[i] = min(caps[i],math.sqrt(caps[(i+1)%count]**2+24*distances[i]))
            for i in range(count):
                j=(i+1)%count
                caps[j] = min(caps[j],math.sqrt(caps[i]**2+10*distances[i]))
        lane_speeds[name] = caps
    profile = dict(schema_version=1,method='ICR2',units='metres, seconds',reference_points=race,
        speed_mps=speeds,tactical_speed_mps=tactical,lane_speed_mps=lane_speeds,
        reference_lap_s=sum(2*d/(speeds[i]+speeds[(i+1)%count]) for i,d in enumerate(distances)),
        roster_reference_lap_s=seconds,driver_pace_spread=.45,driver_speed_weighting='profile_range',
        source=f'Player telemetry {telemetry.name}; fastest clean ordered lap, measured speed samples without lap-time normalization. Supplied ICR2 Race.lp groove smoothed and constrained for 3.4 m passing clearance; Minrace/Maxrace bound the current-road corridor. LP speeds are not used.',
        icr2_sources=provenance,
        source_sha256=hashlib.sha256(telemetry.read_bytes()).hexdigest(),
        source_metadata_sha256=hashlib.sha256(cfg.read_bytes()).hexdigest(),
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
    for name,a,b in [('turns_1_2',220,690),('turns_3_4',915,1390)]:
        i,j=[round(s/lap*count)%count for s in (a,b)]
        regions.append(dict(id=name,entry_index=i,exit_index=j,entry_point=race[i],exit_point=race[j]))
    write('ai/corner_regions.json',dict(schema_version=1,units='metres',reference_point_count=count,
        notes='Hold the chosen lane through each banked complex and the adjoining frontstretch bend.',regions=regions))
    write('ai/race.lp.json',profile)
    write('ai/profiles.json',json.loads((ROOT/'content/tracks/mile_oval/ai/profiles.json').read_text()))
    write('ai/pit_out.lp.json',dict(schema_version=1,departure_kph=30,cruise_kph=150,merge_acceleration_m=160))
    write('ai/racecraft.json',dict(schema_version=1,overrides=dict(passing_speed_factor=1.0,
        lane_blend_distance_m=110,collision_guard_gap_m=20,green_launch_row_delay_s=.3,green_launch_lane_hold_s=8.0)))
    manifest=read('manifest.json')
    manifest['supported_session_modes']=['private_testing','practice','qualifying','race']
    manifest['limit_roster_to_pit_boxes']=True
    manifest['description']='ICR2-derived Pikes Peak layout with player-reference AI, 22 pit stalls and representative scenery.'
    write('manifest.json',manifest)
    print(json.dumps({k:profile[k] for k in ['source_lap_s','reference_lap_s','source_fuel_gal','clean_laps_s']},indent=2))
    print(f'Built {count} Pikes Peak samples: {min(speeds)*3.6:.1f}-{max(speeds)*3.6:.1f} km/h')


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--telemetry',type=Path,required=True)
    parser.add_argument('--lp-dir',type=Path,required=True)
    args=parser.parse_args()
    build(args.telemetry,args.lp_dir)
