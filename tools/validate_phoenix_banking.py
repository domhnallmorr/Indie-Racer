"""Archive-free checks of the authored dogleg mesh, joins and AI heights."""
import json
import math
from pathlib import Path

from phoenix_banking import PROFILE, smooth, target_slope

package = Path(__file__).resolve().parents[1]/'content/tracks/phoenix'
def read(name): return json.loads((package/name).read_text())
samples = read('banking.json')['samples']
geometry = read('geometry.json')
road = next(s['rows'] for s in geometry['strips'] if s['name'] == 'RacingSurface')
apron = next(s['rows'] for s in geometry['strips'] if s['name'] == 'Apron')
stations = [s['distance_m'] for s in samples]+[read('source.json')['source_reference_length_m']]
assert road[0] == road[-1], 'Open lap seam'
errors = []
for i,(sample,row) in enumerate(zip(samples,road)):
    width = math.hypot(row[-1][0]-row[0][0], row[-1][2]-row[0][2])
    angle = math.degrees(math.atan2(row[0][1]-row[-1][1], width))
    target = math.degrees(math.atan(target_slope(sample['distance_m'],sample['source_banking_deg'])))
    errors.append(abs(angle-target))
    assert abs(angle-target) < .0001, (sample['distance_m'],angle,target)
    assert row[0] == sample['outer'] and row[-1] == sample['inner']
    assert all(abs(p[1]-(row[0][1]+(row[-1][1]-row[0][1])*j/8)) < .00002 for j,p in enumerate(row))
    assert math.dist(row[-1],apron[i][0]) < .00002, 'Road/apron seam'
    if PROFILE['full_start_m'] <= sample['distance_m'] <= PROFILE['full_end_m']:
        assert abs(angle-2) < .0001

# Verify zero slope and curvature of both quintic endpoint weights numerically.
h = .0001
for u in (0.,1.):
    assert abs((smooth(u+h)-smooth(u-h))/(2*h)) < 1e-6
    assert abs((smooth(u+h)-2*smooth(u)+smooth(u-h))/h**2) < .002
angles = [s['banking_deg'] for s in samples]
rates = [(b-a)/(stations[i+1]-stations[i]) for i,(a,b) in enumerate(zip(angles,angles[1:]))
         if PROFILE['start_m'] <= stations[i] <= PROFILE['end_m']]
assert max(abs(r) for r in rates) < .15, max(abs(r) for r in rates)

# Independently intersect each AI point's XZ with road triangles using barycentric
# coordinates, then compare the height of the actual piecewise-planar mesh.
def road_height(p):
    best = (math.inf,0)
    for i,(a,b) in enumerate(zip(road,road[1:])):
        a,b = a[4],b[4]
        dx,dz = b[0]-a[0],b[2]-a[2]
        t = max(0.,min(1.,((p[0]-a[0])*dx+(p[2]-a[2])*dz)/(dx*dx+dz*dz)))
        d = (p[0]-a[0]-t*dx)**2+(p[2]-a[2]-t*dz)**2
        if d < best[0]: best = d,i
    # The dogleg RACE line intentionally clips the white line onto the paved
    # apron. Both surfaces must support it at the generated mesh height.
    for surface in [road,apron]:
        for offset in range(-2,3):
            i = (best[1]+offset) % (len(surface)-1)
            for j in range(len(surface[i])-1):
                for a,b,c in [(surface[i][j],surface[i+1][j+1],surface[i+1][j]),
                              (surface[i][j],surface[i][j+1],surface[i+1][j+1])]:
                    dx,dz = p[0]-a[0],p[2]-a[2]
                    bx,bz,cx,cz = b[0]-a[0],b[2]-a[2],c[0]-a[0],c[2]-a[2]
                    det = bx*cz-bz*cx
                    if abs(det)<1e-12: continue
                    u,v = (dx*cz-dz*cx)/det,(bx*dz-bz*dx)/det
                    if u >= -1e-6 and v >= -1e-6 and u+v <= 1.000001:
                        return a[1]+u*(b[1]-a[1])+v*(c[1]-a[1])
    raise AssertionError(('AI point outside road',p))

max_ai_error = 0.
for name,key in [('reference_paths.json','reference_path'),('race_line.json','points'),('race.lp.json','reference_points')]:
    for p in read('ai/'+name)[key]:
        max_ai_error = max(max_ai_error,abs(p[1]-road_height(p)))
# Paths interpolate cross-sections; collision triangulates the roughly 2 m
# longitudinal spans. Their bilinear/planar difference must stay below 3 cm.
assert max_ai_error < .03, max_ai_error
print(f'PASS: 2-degree backstraight and dogleg, closed mesh, apron seams, C2 blend weights; max bank error {max(errors):.6f} degrees')
print(f'PASS: peak banking transition {max(abs(r) for r in rates):.4f} degrees/m; AI mesh height error {max_ai_error:.5f} m')
