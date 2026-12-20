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


def ease(t):
    t = max(0, min(1, t))
    return t*t*t*(10+t*(-15+6*t))


def frontstretch_weight(s, lap):
    s = s if s >= 1300 else s+lap
    return ease((s-1380)/70)*(1-ease((s-(lap+190))/70))


def dogleg_weight(s):
    return ease((s-640)/75)*(1-ease((s-810)/80))


def turn12_weight(s):
    return ease((s-120)/60)*(1-ease((s-560)/120))


def inside_reserve(s, lap):
    baseline = 1.7+1.8*frontstretch_weight(s,lap)-5*dogleg_weight(s)
    # Hold a usable corner radius instead of diving from the frontstretch
    # reserve to the inner paint. Unwind outward as Turn 2 opens.
    target = 4.2+2.3*ease((s-380)/120)
    return baseline+(target-baseline)*turn12_weight(s)


def quintic(a, b, t):
    """Position, tangent and curvature continuous Hermite segment (XZ)."""
    span = b[0]-a[0]
    result = []
    for k in range(2):
        p, v, acc = a[1][k], a[2][k]*span, a[3][k]*span*span/2
        q = b[1][k]-p-v-acc
        r = b[2][k]*span-v-2*acc
        u = b[3][k]*span*span-2*acc
        coefficients = [p,v,acc,10*q-4*r+u/2,-15*q+7*r-u,6*q-3*r+u/2]
        result.append(sum(c*t**j for j,c in enumerate(coefficients)))
    return result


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
    # Retain the recorded corner entry/apex/exit movement. Reserve 5.3 m
    # from each edge for RACE and use the physical 1.7 m edge reserve for
    # passing centres: at least 3.6 m separation without flattening the line
    # into the central quarter of the road.
    fractions = [.5+.75*(f-.5) for f in fractions]
    widths = []
    for s in ss:
        i = min(bisect.bisect_right(stations,s)-1,len(samples)-2)
        t = (s-stations[i])/(stations[i+1]-stations[i])
        edges = [[a+(b-a)*t for a,b in zip(samples[i][edge],samples[i+1][edge])]
                 for edge in ('outer','inner')]
        widths.append(math.hypot(edges[1][0]-edges[0][0],edges[1][2]-edges[0][2]))
    fractions = [max(5.3/w,min(1-5.3/w,f)) for f,w in zip(fractions,widths)]
    # Ease the clipping joins as well as the recorded steering trace.
    clip_weights = [(j,1+math.cos(math.pi*j/6)) for j in range(-5,6)]
    fractions = [sum(fractions[(i+d)%count]*w for d,w in clip_weights)/sum(w for _,w in clip_weights)
                 for i in range(count)]
    speeds = [sum(interpolate(s+d,2) for d in (-2,0,2))/3 for s in ss]

    apron = next(strip['rows'] for strip in read('geometry.json')['strips'] if strip['name'] == 'Apron')

    def frame(s):
        s %= lap
        i = min(bisect.bisect_right(stations,s)-1,len(samples)-2)
        t = (s-stations[i])/(stations[i+1]-stations[i])
        edges = [[a+(b-a)*t for a,b in zip(samples[i][edge],samples[i+1][edge])]
                 for edge in ('outer','inner')]
        return i,t,*edges

    def point(s, fraction=None, inset=None):
        i,t,outer,inner = frame(s)
        width = math.hypot(inner[0]-outer[0],inner[2]-outer[2])
        if inset is not None:
            fraction = inset/width if inset > 0 else 1+inset/width
        p = [a+(b-a)*fraction for a,b in zip(outer,inner)]
        if fraction > 1:
            # Follow the real apron crossfall rather than extrapolating bank.
            row = [[a+(b-a)*t for a,b in zip(x,y)] for x,y in zip(apron[i],apron[i+1])]
            inward = (fraction-1)*width
            distances = [math.hypot(q[0]-inner[0],q[2]-inner[2]) for q in row]
            j = max(0,min(bisect.bisect_right(distances,inward)-1,len(row)-2))
            f = (inward-distances[j])/max(1e-9,distances[j+1]-distances[j])
            if f > 1.0001: raise ValueError('AI line extends beyond paved apron')
            p[1] = row[j][1]+f*(row[j+1][1]-row[j][1])
        return [round(v,5) for v in p]

    # Give the inside passing car 3.5 m from the pit wall, while moving RACE
    # out enough to retain a full passing lane on the frontstretch.
    fractions = [min(f,1-(5.3+1.8*frontstretch_weight(s,lap))/w)
                 for s,f,w in zip(ss,fractions,widths)]
    def passing_point(s):
        _,_,outer,inner = frame(s)
        w = math.hypot(inner[0]-outer[0],inner[2]-outer[2])
        return point(s,fraction=1-inside_reserve(s,lap)/w)[::2]

    def passing_node(s):
        p,before,after = passing_point(s),passing_point(s-2),passing_point(s+2)
        return s,p,[(b-a)/4 for a,b in zip(before,after)],[(a-2*c+b)/4 for a,c,b in zip(before,p,after)]

    exit_sweep = [passing_node(350),passing_node(610)]

    def base(s):
        at = (s%lap)/lap*count
        i = int(at)
        f = fractions[i]+(fractions[(i+1)%count]-fractions[i])*(at-i)
        return point(s,f)[::2]

    def node(s, inset=None, velocity=None, acceleration=None):
        p = base(s) if inset is None else point(s,inset=inset)[::2]
        before, after = base(s-2), base(s+2)
        v = velocity if velocity is not None else [(b-a)/4 for a,b in zip(before,after)]
        acc = acceleration if acceleration is not None else [(a-2*c+b)/4 for a,c,b in zip(before,p,after)]
        return s,p,v,acc

    def sweep_fraction(nodes, s):
        def sweep(at):
            j = min(bisect.bisect_right([p[0] for p in nodes],at)-1,len(nodes)-2)
            a,b = nodes[j],nodes[j+1]
            return quintic(a,b,(at-a[0])/(b[0]-a[0]))
        _,_,outer,inner = frame(s)
        dx,dz = inner[0]-outer[0],inner[2]-outer[2]
        normal = [-dz,dx]
        lo,hi = nodes[0][0],nodes[-1][0]
        def side(t):
            p = sweep(t)
            return (p[0]-outer[0])*normal[0]+(p[1]-outer[2])*normal[1]
        sign = side(lo)
        for _ in range(40):
            mid = (lo+hi)/2
            if side(mid)*sign > 0: lo = mid
            else: hi = mid
        p = sweep((lo+hi)/2)
        return ((p[0]-outer[0])*dx+(p[1]-outer[2])*dz)/(dx*dx+dz*dz)

    inside_fractions = [sweep_fraction(exit_sweep,s) if 350 < s < 610 else 1-inside_reserve(s,lap)/w
                        for s,w in zip(ss,widths)]
    fractions = [min(f,inside_fractions[i]-3.9/w) if 120 < s < 580 else f
                 for i,(s,f,w) in enumerate(zip(ss,fractions,widths))]
    fractions = [sum(fractions[(i+d)%count]*w for d,w in clip_weights)/sum(w for _,w in clip_weights)
                 if 120 < ss[i] < 580 else fractions[i] for i in range(count)]

    # Keep the normal line on the road and leave an outside lane into Turn 3.
    _,_,oa,ia = frame(940)
    _,_,ob,ib = frame(942)
    exit_tangent = [(b-a)/2 for a,b in zip(oa[::2],ob[::2])]
    nodes = [node(580),node(765,inset=-2.2,velocity=[-1,0],acceleration=[0,.004]),
             node(940,inset=5.8,velocity=exit_tangent,acceleration=[0,0]),node(1040)]

    for i,s in enumerate(ss):
        if nodes[0][0] < s < nodes[-1][0]: fractions[i] = sweep_fraction(nodes,s)


    def closed(points):
        return points+[points[0]]

    race = closed([point(s,f) for s,f in zip(ss,fractions)])
    corridor = dict(schema_version=1,units='metres',physical_corridor_width=True,
                    minimum_passing_separation_m=3.4,reference_points=race)
    for name,inset in [('outer',1.7),('inner',-1.7),('outside',1.7),('inside',-1.7)]:
        corridor[name] = closed([point(s,fraction=f) if name == 'inside'
                                else point(s,fraction=1-(1.7+1.8*frontstretch_weight(s,lap)-5*dogleg_weight(s))/w)
                                if name == 'inner' else point(s,inset=inset) for s,w,f in zip(ss,widths,inside_fractions)])
    # Follow the same sweep in traffic instead of following the edges as
    # the road widens and narrows. Keep the physical limits independent.
    for i,s in enumerate(ss):
        if not 560 < s < 1040:
            continue
        blend = ease((s-560)/150)*ease((1040-s)/160)
        for side,sign in [('inside',1),('outside',-1)]:
            edge = inside_fractions[i] if side == 'inside' else 1.7/widths[i]
            parallel = fractions[i]+sign*3.6/widths[i]
            f = edge+(parallel-edge)*blend
            limit = 1-(1.7-5*dogleg_weight(s))/widths[i] if side == 'inside' else edge
            if sign*(f-fractions[i])*widths[i] < 3.4 or sign*(f-limit) > 1e-6:
                raise ValueError(f'Invalid dogleg {side} clearance at {s:.1f} m')
            corridor[side][i] = point(s,f)
    for i in range(count):
        a,b = corridor['outer'][i],corridor['inner'][i]
        f = sum((race[i][k]-a[k])*(b[k]-a[k]) for k in [0,2])/sum((b[k]-a[k])**2 for k in [0,2])
        if not 0 <= f <= 1: raise ValueError(f'Racing groove outside physical corridor at {ss[i]:.1f} m')
        if 180 <= ss[i] <= 560:
            if (1-inside_fractions[i])*widths[i] < 3.3 or math.dist(race[i],corridor['inside'][i]) < 3.4:
                raise ValueError(f'Turns 1-2 inside passing path lacks clearance at {ss[i]:.1f} m')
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
    # Each occupied passing groove gets its own cap. A neighbour alone must
    # not activate the tightest curvature/braking restriction of every lane.
    lane_speeds = {}
    for side in ['inside','outside']:
        path = corridor[side]
        caps = speeds.copy()
        for i in range(count):
            a,b,c = path[(i-3)%count],path[i],path[(i+3)%count]
            ab,bc = math.dist(a,b),math.dist(b,c)
            u,v = [[(q[k]-p[k])/length for k in range(3)] for p,q,length in [(a,b,ab),(b,c,bc)]]
            bend = math.dist(u,v)/((ab+bc)*.5)
            caps[i] = min(caps[i],math.sqrt(45/max(1e-5,bend)),1.2/max(1e-5,bend))
        for _ in range(3):
            for i in reversed(range(count)):
                caps[i] = min(caps[i],math.sqrt(caps[(i+1)%count]**2+24*distances[i]))
            for i in range(count):
                j=(i+1)%count
                caps[j] = min(caps[j],math.sqrt(caps[i]**2+10*distances[i]))
        lane_speeds[side] = caps
    for _ in range(3):
        for i in reversed(range(count)):
            tactical[i] = min(tactical[i],math.sqrt(tactical[(i+1)%count]**2+24*distances[i]))
        for i in range(count):
            j=(i+1)%count
            tactical[j] = min(tactical[j],math.sqrt(tactical[i]**2+10*distances[i]))
    profile = dict(schema_version=1,method='ICR2',units='metres, seconds',reference_points=race,
        speed_mps=speeds,tactical_speed_mps=tactical,lane_speed_mps=lane_speeds,
        reference_lap_s=sum(2*d/(speeds[i]+speeds[(i+1)%count]) for i,d in enumerate(distances)),
        roster_reference_lap_s=21.097133,driver_pace_spread=.45,driver_speed_weighting='profile_range',
        source=f'Player telemetry {telemetry.name}; fastest clean ordered lap; measured speeds without lap-time normalization. Smoothed lateral trace retaining 75% movement. Frontstretch inside reserve 3.5 m; Turns 1-2 passing groove 4.2 m from inner edge at entry/apex, with C2 exit sweep over 350-610 m. RACE leaves at least 3.4 m passing separation. Authored C2 plan-view dogleg sweep from 580-1040 m, apex 2.2 m off the inner paint at 765 m, exit 5.8 m from outer wall at 940 m. Parallel passing lines 3.6 m either side through the dogleg. Separate occupied-lane speed envelopes.',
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
    # Geometry/telemetry rebuilds must preserve separately tuned behaviour.
    defaults = {
        'profiles.json': json.loads((ROOT/'content/tracks/mile_oval/ai/profiles.json').read_text()),
        'pit_out.lp.json': dict(schema_version=1,departure_kph=55,cruise_kph=150,merge_acceleration_m=240),
        'racecraft.json': dict(schema_version=1,overrides=dict(passing_speed_factor=1.0,
            lane_blend_distance_m=110,collision_guard_gap_m=12,green_launch_row_delay_s=.3,
            green_launch_lane_hold_s=8.0,green_launch_acceleration_mps2=8.0))}
    for name,data in defaults.items():
        if not (PACKAGE/'ai'/name).exists():
            write('ai/'+name,data)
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
