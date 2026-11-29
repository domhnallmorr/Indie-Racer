"""Apply the user-authored 2-degree backstraight to the package, without the DAT.

Run after the base geometry/pit builder. Keeps the inner racing edge fixed and
updates pavement, walls and existing AI paths without changing their XZ layout.
"""
import hashlib
import json
import math
from pathlib import Path

PROFILE = dict(start_m=450.0, full_start_m=610.0, full_end_m=985.0,
               end_m=1120.0, banking_deg=2.0, anchor='inner racing edge',
               method='Quintic blend of source crossfall to 2 degrees; C2 blend weights')


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t*t*t*(10+t*(-15+6*t))


def target_slope(s, native_bank):
    p = PROFILE
    weight = smooth((s-p['start_m'])/(p['full_start_m']-p['start_m']))
    weight *= smooth((p['end_m']-s)/(p['end_m']-p['full_end_m']))
    native = math.tan(math.radians(native_bank))
    return native+(math.tan(math.radians(p['banking_deg']))-native)*weight


def apply(package):
    def read(name): return json.loads((package/name).read_text())
    def write(name, data):
        (package/name).write_text(json.dumps(data, separators=(',', ':'))+'\n')

    geometry, banking, source = [read(n+'.json') for n in ('geometry', 'banking', 'source')]
    samples = banking['samples']
    stations = [s['distance_m'] for s in samples]+[source['source_reference_length_m']]
    road = next(s['rows'] for s in geometry['strips'] if s['name'] == 'RacingSurface')
    # Snapshot before editing: the correction must be identical for shared edges.
    original = json.loads(json.dumps(road))
    deltas = []
    for sample in samples:
        native = sample.setdefault('source_banking_deg', sample['banking_deg'])
        deltas.append(target_slope(sample['distance_m'], native)-math.tan(math.radians(sample['banking_deg'])))
    deltas.append(deltas[0])

    def correction(p, i, t=0.0):
        row = [[a+(b-a)*t for a,b in zip(u,v)] for u,v in zip(original[i], original[i+1])]
        outer, inner = row[0], row[-1]
        dx, dz = inner[0]-outer[0], inner[2]-outer[2]
        width = math.hypot(dx, dz)
        inward = ((p[0]-inner[0])*dx+(p[2]-inner[2])*dz)/width
        delta = deltas[i]+(deltas[i+1]-deltas[i])*t
        s = stations[i]+(stations[i+1]-stations[i])*t
        apron = 5.-1.7*smooth(s/100.)*(1.-smooth((s-620.)/100.))
        # The apron matches the new road tangent and flattens at its far edge.
        factor = (1-inward/apron)**2 if inward > 0 else 1.0
        return -delta*inward*factor if inward < apron else 0.0

    def update(p, i=None, road_path=False):
        t = 0.0
        if i is None:
            # Project arbitrary AI/pit vertices onto the sampled inner edge.
            best = (math.inf, 0, 0.0)
            for j, (a,b) in enumerate(zip(original, original[1:])):
                a,b = a[-1],b[-1]
                dx,dz = b[0]-a[0],b[2]-a[2]
                f = max(0., min(1., ((p[0]-a[0])*dx+(p[2]-a[2])*dz)/(dx*dx+dz*dz)))
                error = (p[0]-a[0]-f*dx)**2+(p[2]-a[2]-f*dz)**2
                if error < best[0]: best = error,j,f
            _,i,t = best
        elif i == len(samples):
            i = 0
        station = stations[i]+(stations[i+1]-stations[i])*t
        if road_path and PROFILE['start_m'] < station < PROFILE['end_m']:
            # Absolute road heights also support rebuilding from the DAT while
            # retaining an AI line that already had the banking correction.
            outer,inner = [[a+(b-a)*t for a,b in zip(u,v)]
                           for u,v in zip((road[i][0],road[i][-1]),(road[i+1][0],road[i+1][-1]))]
            dx,dz = inner[0]-outer[0],inner[2]-outer[2]
            fraction = ((p[0]-outer[0])*dx+(p[2]-outer[2])*dz)/(dx*dx+dz*dz)
            p[1] = round(outer[1]+(inner[1]-outer[1])*fraction,5)
            return
        dy = correction(p, i, t)
        if abs(dy) > 1e-10: p[1] = round(p[1]+dy, 5)

    for strip in geometry['strips']:
        aligned = strip['name'] in ('RacingSurface', 'Apron', 'InnerEdge', 'OuterEdge', 'OuterWall')
        # Other strips are away from the dogleg except the pit merge and guides.
        if not aligned and strip['name'] not in ('PitRoad', 'PitGuide', 'PitOutInfieldGrass', 'PitOutOuterLine', 'PitOutInnerLine'):
            continue
        for i,row in enumerate(strip['rows']):
            for p in row: update(p, i if aligned else None)
    for i,sample in enumerate(samples):
        s = sample['distance_m']
        if PROFILE['start_m'] < s < PROFILE['end_m']:
            # Reconstruct the road plane to avoid accumulating rounding error
            # when changing an already-authored banking profile.
            row = road[i]
            width = math.hypot(row[-1][0]-row[0][0], row[-1][2]-row[0][2])
            slope = target_slope(s, sample['source_banking_deg'])
            for j,p in enumerate(row):
                p[1] = round(row[-1][1]+width*(1-j/(len(row)-1))*slope,5)
        sample['outer'], sample['inner'] = road[i][0][:],road[i][-1][:]
        sample['banking_deg'] = math.degrees(math.atan(target_slope(sample['distance_m'], sample['source_banking_deg'])))
    # Cached source apron is used only if the pit builder runs again. Leave it
    # native; the banking pass always follows that builder.
    write('geometry.json', geometry)
    banking['source'] = 'PHOENIX.TRK cubic elevations with user-authored 2-degree backstraight'
    write('banking.json', banking)
    source.pop('dogleg_banking', None)
    source['backstraight_banking'] = PROFILE
    previous = 'Native TRK outer outline and banking except the authored historical dogleg: 9 degrees through both arcs, with quintic blends from 500 to 1000 m anchored at the inner road edge.'
    description = ('Native TRK outer outline and banking except the user-authored backstraight: '
                   '2 degrees from 610 to 985 m including the dogleg, with quintic blends '
                   'from 450 to 610 m and 985 to 1120 m anchored at the inner road edge.')
    source['changes'] = source['changes'].replace(previous, description).replace('Native TRK outer outline and banking.', description)
    source['banking_range_deg'] = [min(s['banking_deg'] for s in samples), max(s['banking_deg'] for s in samples)]
    write('source.json', source)
    for name, keys in [('ai/reference_paths.json', ['reference_path', 'pit_path']),
                       ('ai/race_line.json', ['points']), ('ai/race.lp.json', ['reference_points']),
                       ('ai/racing_corridor.json', ['reference_points', 'outer', 'inner', 'outside', 'inside'])]:
        if not (package/name).exists(): continue
        data = read(name)
        for key in keys:
            for p in data[key]: update(p, road_path=key != 'pit_path')
        if name == 'ai/race.lp.json':
            data['geometry_sha256'] = hashlib.sha256((package/'geometry.json').read_bytes()).hexdigest()
            points, speeds = data['reference_points'], data['speed_mps']
            data['reference_lap_s'] = sum(math.dist(a,b)/((speeds[i]+speeds[(i+1)%len(speeds)])/2)
                                          for i,(a,b) in enumerate(zip(points,points[1:])))
        write(name, data)
    gates = read('ai/timing_gates.json')
    for gate in gates['gates']: update(gate['point'])
    write('ai/timing_gates.json', gates)


if __name__ == '__main__':
    apply(Path(__file__).resolve().parents[1]/'content/tracks/phoenix')
    print('Phoenix backstraight: 2 degrees from 610 to 985 m; smooth blends from 450 to 1120 m')
