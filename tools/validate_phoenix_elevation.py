"""Verify source banking, smoothed Turn 1 profile and generated road vertices.

Usage: python tools/validate_phoenix_elevation.py PATH_TO_PHOENIX.DAT
"""
import json
import math
import sys
from pathlib import Path
from icr2_track import Track, UNIT, dat_member
from phoenix_banking import target_slope

package = Path(__file__).resolve().parents[1]/'content/tracks/phoenix'
track = Track(dat_member(Path(sys.argv[1]).read_bytes(), 'phoenix.trk'))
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
largest_bank_error = 0
profile = source['turn1_elevation_smoothing']
start, end = profile['start_m'], profile['end_m']
coefficients = profile['coefficients_m']
for sample, vertices in zip(banking, road):
    distance = sample['distance_m']
    section, t = track.section_at(distance/UNIT)
    heights = [bezier(row, t)*UNIT for row in track.elevations[section]]
    correction = 0.0
    for smoothing in [profile, source['main_straight_elevation_smoothing']]:
        unwrapped = distance
        if smoothing['end_m'] > track.length*UNIT and unwrapped < smoothing['start_m']:
            unwrapped += track.length*UNIT
        if smoothing['start_m'] < unwrapped < smoothing['end_m']:
            u = (unwrapped-smoothing['start_m'])/(smoothing['end_m']-smoothing['start_m'])
            target = sum(c*u**i for i,c in enumerate(smoothing['coefficients_m']))
            blend = (smoothing['reference_lateral_m']/UNIT-track.dlats[0])/(track.dlats[1]-track.dlats[0])
            correction += target-(heights[0]*(1-blend)+heights[1]*blend)
    for j, vertex in enumerate(vertices):
        d = -10.668+(7.62+10.668)*j/8
        width = math.hypot(vertices[-1][0]-vertices[0][0], vertices[-1][2]-vertices[0][2])
        extra = (width-18.288)*j/8
        fraction = (d-track.dlats[0]*UNIT)/((track.dlats[1]-track.dlats[0])*UNIT)
        expected = heights[0]*(1-fraction)+heights[1]*fraction+source['height_offset_m']+correction
        expected += extra*(heights[1]-heights[0])/((track.dlats[1]-track.dlats[0])*UNIT)
        native_bank = math.degrees(math.atan2(heights[0]-heights[1], (track.dlats[1]-track.dlats[0])*UNIT))
        expected += (width*(1-j/8))*(target_slope(distance, native_bank)-math.tan(math.radians(native_bank)))
        largest_error = max(largest_error, abs(vertex[1]-expected))
    source_bank = math.degrees(math.atan2(
        (heights[0]-heights[1])*18.288/((track.dlats[1]-track.dlats[0])*UNIT), 18.288))
    mesh_bank = math.degrees(math.atan2(vertices[0][1]-vertices[-1][1], width))
    authored_bank = math.degrees(math.atan(target_slope(distance, source_bank)))
    largest_bank_error = max(largest_bank_error, abs(mesh_bank-authored_bank))
    assert vertices[0] == sample['outer'] and vertices[-1] == sample['inner']
# XYZ vertices are independently rounded to 10 microns; measuring width from
# rounded XZ adds up to two microns to the bank-derived expected height.
assert largest_error <= .00002, largest_error
assert largest_bank_error < .0001, largest_bank_error

# Check the authored width against the source outline, independently of builder.
dogleg = source['dogleg_inner_widening']
for sample, vertices in zip(banking, road):
    s = sample['distance_m']
    width = math.hypot(vertices[-1][0]-vertices[0][0], vertices[-1][2]-vertices[0][2])
    assert 18.28798 <= width <= 20.78802, (s, width)
    if dogleg['full_start_m'] <= s <= dogleg['full_end_m']:
        assert abs(width-20.788) < .00002, (s, width)
    if s <= dogleg['start_m'] or s >= dogleg['end_m']:
        assert abs(width-18.288) < .00002, (s, width)
print('PASS: dogleg widened by 2.5 m through both arcs; original width outside blends')

# Verify both joins preserve height, grade and curvature independently of the builder.
def check_profile_joins(profile):
    start, end = profile['start_m'], profile['end_m']
    coefficients = profile['coefficients_m']
    for distance, u in [(start, 0), (end, 1)]:
        section, t = track.section_at(distance/UNIT)
        blend = (profile['reference_lateral_m']/UNIT-track.dlats[0])/(track.dlats[1]-track.dlats[0])
        a, b, c, d = [x*(1-blend)+y*blend for x, y in
                      zip(track.elevations[section][0][:4], track.elevations[section][1][:4])]
        length = track.sections[section][2]*UNIT
        expected = [bezier([a,b,c,d],t)*UNIT, (3*a*t*t+2*b*t+c)*UNIT/length, (6*a*t+2*b)*UNIT/length**2]
        actual = [sum(v*u**i for i,v in enumerate(coefficients)),
                  sum(i*coefficients[i]*u**(i-1) for i in range(1,6))/(end-start),
                  sum(i*(i-1)*coefficients[i]*u**(i-2) for i in range(2,6))/(end-start)**2]
        assert all(abs(x-y)<1e-9 for x,y in zip(actual,expected)), (actual,expected)

check_profile_joins(profile)
check_profile_joins(source['main_straight_elevation_smoothing'])
straight = source['main_straight_elevation_smoothing']
ordered = sorted((sample['distance_m']+(track.length*UNIT if sample['distance_m']<straight['start_m'] else 0),road[i][0][1]) for i,sample in enumerate(banking))
ordered = [(s,y) for s,y in ordered if straight['start_m']<=s<=straight['end_m']]
straight_grades = [(b[1]-a[1])/(b[0]-a[0]) for a,b in zip(ordered,ordered[1:])]
assert min(straight_grades) >= -.000006, 'Main-straight outer-edge dip remains'
assert max(straight_grades) < .002, 'Main-straight rise too steep'
print(f'PASS: main-straight outer edge rises without dip; maximum grade {max(straight_grades)*100:.4f}%')

grades = [(road[i+1][4][1]-road[i][4][1])/(banking[i+1]['distance_m']-sample['distance_m'])
          for i,sample in enumerate(banking[:-1]) if start <= sample['distance_m'] <= end]
assert max(abs(g) for g in grades) < .012, max(abs(g) for g in grades)
assert max(g for g in grades) < .00001, 'Turn 1 midpoint still drops and rebounds'
# Prevent accidentally reverting to either authored plateau.
assert max(s['banking_deg'] for s in banking) > 11.45
assert all(abs(s['banking_deg']-2) < .0001 for s in banking if 610 <= s['distance_m'] <= 985)
for label, start, end in [('Turns 1-2', 173, 468), ('Turns 3-4', 1008, 1407)]:
    angles = [s['banking_deg'] for s in banking if start <= s['distance_m'] <= end]
    print(f'{label}: peak source bank {max(angles):.4f} degrees')
print(f'PASS: source cubics, smoothed road vertices, C2 profile joins, closed seam; max vertex error {largest_error:.8f} m')
print(f'Banking error {largest_bank_error:.8f} degrees; steepest Turn 1 midpoint grade {max(abs(g) for g in grades)*100:.4f}%')
