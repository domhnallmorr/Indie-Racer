"""Verify authored Indianapolis dimensions, seams, AI clearance and smooth banking."""
import json
import math
import bisect
import csv
import hashlib
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]/'content/tracks/indianapolis'
def read(name): return json.loads((PACKAGE/name).read_text())
strips = read('geometry.json')['strips']
road = next(s['rows'] for s in strips if s['name']=='RacingSurface')
apron = next(s['rows'] for s in strips if s['name']=='Apron')
race = read('ai/race_line.json')['points']
corridor = read('ai/racing_corridor.json')
def horizontal(a,b): return math.hypot(a[0]-b[0],a[2]-b[2])
widths = [horizontal(r[0],r[-1]) for r in road]
aprons = [horizontal(r[0],r[-1]) for r in apron]
banks = [math.degrees(math.atan2(r[0][1]-r[-1][1],horizontal(r[0],r[-1]))) for r in road]
assert road[0] == road[-1] and apron[0] == apron[-1] and race[0] == race[-1]
for measured, expected in [(min(widths),50*.3048),(max(widths),60*.3048),
                           (min(aprons),12*.3048),(max(aprons),12*.3048),
                           (max(banks),9.266607240759202),(banks[0],0)]:
    assert abs(measured-expected) < .001, (measured,expected)
max_gradient = max(abs(b-a)/(4023.36/(len(road)-1)) for a,b in zip(banks,banks[1:]))
assert max_gradient < .15, max_gradient
# Compare every built cross-section directly with the supplied CSV, independently
# of the generator's interpolation helper. Preserve signed negative entry camber.
with (PACKAGE/'banking_profile.csv').open(newline='') as handle:
    profile = list(csv.DictReader(handle))
profile_s = [float(row['distance_ft']) for row in profile]
profile_bank = [float(row['banking_degrees']) for row in profile]
profile_s = [s/profile_s[-1]*4023.36 for s in profile_s]
def expected_bank(s):
    j = max(0,min(bisect.bisect_right(profile_s,s)-1,len(profile_s)-2))
    f = (s-profile_s[j])/(profile_s[j+1]-profile_s[j])
    return profile_bank[j]+f*(profile_bank[j+1]-profile_bank[j])
errors = [abs(b-expected_bank(i*4023.36/(len(road)-1))) for i,b in enumerate(banks)]
assert max(errors) < .0001, max(errors)
assert min(banks) < -.15, 'Negative entry camber was lost'
reference = read('ai/reference_paths.json')
assert read('source.json')['banking_profile']['sha256'] == hashlib.sha256((PACKAGE/'banking_profile.csv').read_bytes()).hexdigest()
for first,second in [(0,1),(2,3)]:
    midpoint = (reference['bank_turn_sections'][first][1]+reference['bank_turn_sections'][second][0])/2
    assert abs(expected_bank(midpoint)-4.21418) < .001, 'Short chute is not banked'
for i,(r,p) in enumerate(zip(road,reference['reference_path'])):
    assert abs(p[1]-horizontal(p,r[-1])*math.tan(math.radians(banks[i]))) < .001
for i,(r,p) in enumerate(zip(road,race)):
    assert horizontal(p,r[0]) >= 1.699 and horizontal(p,r[-1]) >= 1.699
    assert abs(p[1]-(horizontal(p,r[-1])*math.tan(math.radians(banks[i])))) < .001
    for key in ['inside','outside','inner','outer']:
        p = corridor[key][i]
        assert horizontal(p,r[0]) >= 1.699 and horizontal(p,r[-1]) >= 1.699
    assert math.dist(corridor['inside'][i],corridor['outside'][i]) >= 5
    assert math.dist(corridor['inner'][i],corridor['outer'][i]) >= 10
assert read('ai/race.lp.json')['reference_points'] == race
corners = read('ai/corner_regions.json')
assert corners['reference_point_count'] == len(race)-1
for region in corners['regions']:
    for marker in ('entry','exit'):
        assert region[marker+'_point'] == race[region[marker+'_index']], 'Stale corner region height'
assert len(read('ai/race.lp.json')['speed_mps']) == len(race)-1
pit_road = next(s['rows'] for s in strips if s['name']=='PitRoad')
divider = next(s['rows'] for s in strips if s['name']=='PitDividerBase')
for lane, base in zip(pit_road, divider):
    assert base[-1] == lane[0], 'Grass gap beside pit lane'
    assert abs(horizontal(lane[0], lane[-1])-17) < .001
for name, height in [('PitWall', .525), ('InnerWall', 1.05)]:
    wall = next(s for s in strips if s['name']==name)
    assert wall['collision'] and wall['double_sided']
    assert abs(wall['rows'][1][2][1]-wall['rows'][1][1][1]-height) < .001
inner_wall = next(s['rows'] for s in strips if s['name']=='InnerWall')
assert inner_wall[1] == inner_wall[-2], 'Inner wall seam'
pylon = read('geometry.json')['scoring_pylon']
assert pylon['distance_after_finish_m'] == 75
assert abs(horizontal(pylon['position'],read('ai/reference_paths.json')['start_finish_position'])-75.9) < .2
print('Indianapolis pits PASS: continuous paving, 17 m pit road, collidable walls, closed inner boundary, pylon 75 m after finish')
session = read('session.json')
entry_line = next(s for s in strips if s['name']=='PitSpeedEntryLine')
assert not entry_line['collision'], 'Speed-limit paint must not add a physical bump'
assert abs(horizontal(*entry_line['rows'][0])-17) < .001
assert abs(horizontal(entry_line['rows'][0][0],entry_line['rows'][1][0])-.3) < .001
line_start = [(a+b)/2 for a,b in zip(entry_line['rows'][0][0],entry_line['rows'][1][0])]
forward = [(b-a)/.3 for a,b in zip(entry_line['rows'][0][0],entry_line['rows'][1][0])]
nose = next(s['rows'][0][0] for s in strips if s['name']=='PitWall')
assert abs(sum((a-b)*d for a,b,d in zip(nose,line_start,forward))-6) < .001
zone_start = session['pit_speed_zone']['polygon_xz'][0]
assert horizontal(line_start,[zone_start[0],0,zone_start[1]]) < .001
assert next(s for s in strips if s['name']=='PitDividerBase')['colour'] == '#4b4c4b'
print('Indianapolis pit entry PASS: 17 m marker, 6 m before wall, matching speed-zone boundary, asphalt divider base')
boxes = session['pit_boxes']
assert len(boxes) == 34 and read('manifest.json')['pit_boxes'] == 34
assert len({box['id'] for box in boxes}) == 34
for a,b in zip(boxes,boxes[1:]+[session['pace_car_box']]):
    assert abs(horizontal(a['position'],b['position'])-14.3) < .001
marks = [s for s in strips if s['name'] == 'PitBoxMark']
assert len(marks) == 36, '35 complete bays including the pace car need 36 boundaries'
for i,box in enumerate(boxes+[session['pace_car_box']]):
    ends = [[sum(row[j][k] for row in mark['rows'] for j in (0,1))/4 for k in range(3)]
            for mark in marks[i:i+2]]
    assert abs(horizontal(*ends)-14.3) < .001
    midpoint = [(a+b)/2 for a,b in zip(*ends)]
    assert horizontal(midpoint,box['position']) < .001, 'Paint and stopping target disagree'
    assert abs(horizontal(*marks[i]['rows'][0])-6) < .001
print('Indianapolis stall layout PASS: 34 race bays plus pace bay, 14.3 m x 6 m, centred stop targets and shared boundaries')
slow_lane = next(s for s in strips if s['name']=='NorthSlowLane')
verge = next(s for s in strips if s['name']=='NorthGrassVerge')
infield = next(s for s in strips if s['name']=='NorthLaneInfield')
assert slow_lane['collision'] and verge['collision'] and infield['collision']
for lane_row, grass_row, inside_row in zip(slow_lane['rows'],verge['rows'],infield['rows']):
    assert lane_row[0] == grass_row[-1] and lane_row[-1] == inside_row[0], 'North surface seam'
    assert all(p[1] == 0 for p in lane_row+grass_row+inside_row), 'North surface step'
assert abs(horizontal(*slow_lane['rows'][250])-8) < .001
assert abs(horizontal(*verge['rows'][250])-9.8424) < .001
assert horizontal(*slow_lane['rows'][0]) == 0, 'Slow lane entry must taper from apron'
assert horizontal(*verge['rows'][-1]) == 0, 'Verge must end at pit entry'
entry = next(s for s in strips if s['name']=='PitEntryApproach')['rows'][0]
assert all(math.dist(a,b) < .005 for a,b in zip(slow_lane['rows'][-1],entry)), 'Pit entry join'
for i,row in enumerate(road):
    s = i*4023.36/(len(road)-1)
    if reference['bank_turn_sections'][2][0] <= s <= reference['bank_turn_sections'][3][1]:
        assert abs(horizontal(row[-1],inner_wall[i+1][0])-21.5) < .001, 'North wall pinches lane'
print('Indianapolis north lane PASS: 8 m paving, grass verge, continuous surfaces, pit entry join, wall setback through T3/T4')
# Verify actual apron facet slopes, not just the height of its two boundaries.
for r,a in zip(road,apron):
    assert r[-1] == a[0], 'Apron/road seam'
    assert a[-1][1] == 0 and min(p[1] for p in a) > -.09
    angles = [math.atan2(r[-1][1]-r[-2][1],horizontal(r[-2],r[-1]))]
    angles += [math.atan2(q[1]-p[1],horizontal(p,q)) for p,q in zip(a,a[1:])]
    angles.append(0.)
    assert max(abs(x-y) for x,y in zip(angles,angles[1:])) < math.radians(1.6), 'Abrupt apron facet'
inner_line = next(s['rows'] for s in strips if s['name']=='TrackInnerEdge')
for r,line in zip(road,inner_line):
    midpoint = [(a+b)/2 for a,b in zip(*line)]
    assert abs(horizontal(r[-1],midpoint)-.6) < .001
    expected_height = .6*(r[0][1]-r[-1][1])/horizontal(r[0],r[-1])+.025
    assert abs(midpoint[1]-expected_height) < .0001, 'Floating inner white line'
south = {s['name']:s['rows'] for s in strips if s['name'].startswith('PitOut')}
for g,p,l,inside,access in zip(south['PitOutGrass'],south['PitOutPavedSeparation'],
        pit_road[-len(south['PitOutGrass']):],south['PitOutInfieldGrass'],south['PitOutInfieldAccess']):
    assert g[-1] == p[0]
    assert math.dist(p[-1],l[0]) < .002
    assert math.dist(l[-1],inside[0]) < .002
    assert inside[-1] == access[0]
for distance,has_grass in [(500,True),(805,False),(1190,True),(1480,False)]:
    i = round((4023.36+distance-3410)/(4023.36+1550-3410)*(len(pit_road)-1))
    row = south['PitOutGrass'][i-(len(pit_road)-len(south['PitOutGrass']))]
    assert (horizontal(*row) > 4.) == has_grass, ('Pit-out grass placement',distance)
layout = read('geometry.json')['pit_out_2001']
assert abs(layout['grass_end_m']-reference['bank_turn_sections'][1][1]-150.) < .001
assert not any(s['name']=='PitExitAccess' for s in strips), 'Overlapping exit paving'
print('Indianapolis pit-out PASS: grass/paving sequence, shared seams, 150 m endpoint, rounded apron and 0.6 m white-line shift')
bricks = next(s for s in strips if s['name']=='YardOfBricks')
assert not any(s['name']=='Finish' for s in strips), 'Old checkered finish still present'
assert not bricks['collision'], 'Brick overlay must not add a physical bump'
assert abs(horizontal(bricks['rows'][0][0],bricks['rows'][1][0])-.9144) < .0001
assert abs(horizontal(bricks['rows'][0][0],bricks['rows'][0][-1])-(15.24+21.5)) < .001
finish = read('ai/reference_paths.json')['start_finish_position']
brick_center = [(bricks['rows'][0][0][i]+bricks['rows'][1][-1][i])/2 for i in range(3)]
assert abs(horizontal(finish,brick_center)-10.75) < .001, 'Bricks misaligned with timing line'
pagoda = read('geometry.json')['pagoda']['position']
assert abs(horizontal(pagoda,finish)-(51+15.24/2)) < .001
print('Indianapolis landmarks PASS: yard-wide brick strip across track and pits; Pagoda aligned with finish')
print('Indianapolis geometry PASS: exact widths/aprons, CSV banking at every row, banked short chutes, signed entry camber, closed seams, AI edge clearance; max bank error',max(errors),'deg; max bank gradient',round(max_gradient,5),'deg/m')
