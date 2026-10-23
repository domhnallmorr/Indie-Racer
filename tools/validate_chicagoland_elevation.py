"""Verify source elevation continuity and generated road vertices against DAT.

Usage: python tools/validate_chicagoland_elevation.py PATH_TO_Chicagln.dat
"""
import bisect
import json
import math
import sys
from pathlib import Path
from icr2_track import Track, UNIT, dat_member

package = Path(__file__).resolve().parents[1]/'content/tracks/chicagoland'
track = Track(dat_member(Path(sys.argv[1]).read_bytes(), 'Chicagln.trk'))
source = json.loads((package/'source.json').read_text())
banking = json.loads((package/'banking.json').read_text())['samples']
geometry = json.loads((package/'geometry.json').read_text())
road = next(strip['rows'] for strip in geometry['strips'] if strip['name'] == 'RacingSurface')

# Independently evaluate the source cubic through its equivalent Bezier control
# points (rather than the decoder's Horner evaluation), including section joins.
def bezier(row, t):
    a, b, c, d = row[:4]
    controls = [d, d+c/3, d+2*c/3+b/3, a+b+c+d]
    while len(controls) > 1:
        controls = [(1-t)*u+t*v for u, v in zip(controls, controls[1:])]
    return controls[0]

largest_join = 0
for i, rows in enumerate(track.elevations):
    for j, row in enumerate(rows):
        largest_join = max(largest_join, abs(sum(row[:4])-track.elevations[(i+1)%len(track.sections)][j][3])*UNIT)
        for t in [0, .17, .5, .83, .999999]:
            distance = track.starts[i]+t*track.sections[i][2]
            assert abs(track.height(distance, track.dlats[j])-bezier(row, t))*UNIT < 1e-8
assert largest_join < .0002, largest_join
assert road[0] == road[-1], 'Open mesh seam'
assert len(road) == len(banking)+1
largest_error = 0
for sample, vertices in zip(banking, road):
    section, t = track.section_at(sample['distance_m']/UNIT)
    heights = [bezier(row, t)*UNIT for row in track.elevations[section]]
    for j, vertex in enumerate(vertices):
        d = source['road_laterals_m'][j]
        at = min(len(track.dlats)-2, max(0, bisect.bisect_right([v*UNIT for v in track.dlats],d)-1))
        fraction = (d-track.dlats[at]*UNIT)/((track.dlats[at+1]-track.dlats[at])*UNIT)
        expected = heights[at]*(1-fraction)+heights[at+1]*fraction+source['height_offset_m']
        largest_error = max(largest_error, abs(vertex[1]-expected))
assert largest_error <= .0000051, largest_error
# Known source banking range guards against an authored-angle replacement.
assert 18 < max(s['banking_deg'] for s in banking) < 19
assert 5 < min(s['banking_deg'] for s in banking) < 5.2
for label, start, end in [('Turns 1-2', 365, 1031), ('Turns 3-4', 1381, 2045)]:
    angles = [s['banking_deg'] for s in banking if start <= s['distance_m'] <= end]
    print(f'{label}: peak source bank {max(angles):.4f} degrees')
print(f'PASS: source cubics, all road vertices, closed seam; max vertex error {largest_error:.8f} m, source join {largest_join:.8f} m')
