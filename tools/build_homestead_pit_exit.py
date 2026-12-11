"""Add Homestead's pit entry/exit and inner wall without needing Miami.dat.

Also called by build_homestead.py so rebuilding preserves the authored layout.
"""
import bisect
import json
import math
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1] / 'content/tracks/homestead'
INNER = 9.7536
APRON = INNER + 5
WIDTH = 7.0
VERGE = 12.0
TURN_START = 268.45384
TURN_END = 960.3111
MERGE_START = TURN_END - 90
MERGE_END = TURN_END + 60
BACKSTRAIGHT_END = 1491.0532536
TURN_FOUR_END = 2168.184386
INNER_WALL_VERGE = 20.0
PIT_INNER_WALL = INNER+27.0
# Infield face of the frontstretch separator, as built by pit_wall.gd.
PIT_OUTER_WALL = INNER-22.86+30.0+.45
AI_STRAIGHT_RIGHT_OFFSET = 1.8


def smooth(t):
    t = max(0, min(1, t))
    return t*t*t*(t*(t*6-15)+10)


def ai_pit_travel_path(route, entry_seam, exit_seam):
    distances = [0.0]
    for a, b in zip(route, route[1:]):
        distances.append(distances[-1]+math.dist(a, b))
    entry = distances[entry_seam]
    exit_ = distances[exit_seam]
    travel_path = []
    for i, (position, distance) in enumerate(zip(route, distances)):
        # Pick up the offset through the Turn 4 connector and ease out through
        # the Turn 1 connector. Leave the approach and backstretch merge alone.
        enter = smooth((distance-(entry-36.0))/42.0)
        leave = smooth(((exit_+38.0)-distance)/54.0)
        offset = AI_STRAIGHT_RIGHT_OFFSET*enter*leave
        if offset == 0:
            travel_path.append(position)
            continue
        a, b = route[i-1], route[i+1]
        dx, dz = b[0]-a[0], b[2]-a[2]
        length = math.hypot(dx, dz)
        travel_path.append([round(position[0]-dz/length*offset, 5),
                            position[1], round(position[2]+dx/length*offset, 5)])
    return travel_path


def build(package=PACKAGE):
    def read(name):
        return json.loads((package / name).read_text())

    def write(name, data):
        (package / name).write_text(json.dumps(data, separators=(',', ':'))+'\n')

    geometry = read('geometry.json')
    # Retain the original imported lane for repeatable standalone rebuilds.
    original = package / 'pit_exit_source.json'
    if not original.exists():
        reference = read('ai/reference_paths.json')
        write('pit_exit_source.json', {
            'strips': [s for s in geometry['strips'] if s['name'] in ('PitRoad', 'PitGuide')],
            'pit_path': reference['pit_path']})
    source = read('pit_exit_source.json')
    banking = read('banking.json')['samples']
    distances = [s['distance_m'] for s in banking]
    lap = read('ai/reference_paths.json')['reference_length_m']

    def point(s, lateral, lift=0):
        s %= lap
        i = max(0, min(len(banking)-2, bisect.bisect_right(distances, s)-1))
        t = (s-distances[i])/(distances[i+1]-distances[i])
        a, b = banking[i], banking[i+1]
        inside = [a['inner'][k]*(1-t)+b['inner'][k]*t for k in range(3)]
        outside = [a['outer'][k]*(1-t)+b['outer'][k]*t for k in range(3)]
        dx, dz = inside[0]-outside[0], inside[2]-outside[2]
        length = math.hypot(dx, dz)
        return [round(inside[0]+dx/length*(lateral-INNER), 5),
                round(inside[1]+lift, 5),
                round(inside[2]+dz/length*(lateral-INNER), 5)]

    # Project onto the imported frontstraight; choose an existing lane row so
    # the connector shares its seam exactly with the retained pit paving.
    index = min(range(len(source['pit_path'])),
                key=lambda i: math.dist(source['pit_path'][i], point(180, INNER+17)))
    endpoint = source['pit_path'][index]
    origin = point(0, 0)
    forward = point(10, 0)
    tx, tz = forward[0]-origin[0], forward[2]-origin[2]
    length = math.hypot(tx, tz)
    start = ((endpoint[0]-origin[0])*tx+(endpoint[2]-origin[2])*tz)/length
    inside = point(start, INNER)
    start_center = INNER + math.hypot(endpoint[0]-inside[0], endpoint[2]-inside[2])

    entry_index = min(range(index), key=lambda i: math.dist(
        source['pit_path'][i], point(lap-180, INNER+17)))
    entry_endpoint = source['pit_path'][entry_index]
    entry_join = lap + ((entry_endpoint[0]-origin[0])*tx
                        +(entry_endpoint[2]-origin[2])*tz)/length
    inside = point(entry_join, INNER)
    entry_center = INNER + math.hypot(entry_endpoint[0]-inside[0], entry_endpoint[2]-inside[2])
    entry_separation = BACKSTRAIGHT_END+90
    wall_end = lap+220

    def entry_edge(s):
        blend = smooth((s-TURN_FOUR_END)/(entry_join-TURN_FOUR_END))
        return (APRON+VERGE)*(1-blend)+(entry_center-WIDTH/2)*blend

    def edge(s):
        return (start_center-WIDTH/2)*(1-smooth((s-start)/(TURN_START-start))) + (APRON+VERGE)*smooth((s-start)/(TURN_START-start))

    def exit_inner(s):
        # The retained pit paving extends 6 m inward of its reference path,
        # whereas the exit road extends only half its 7 m width. Carry that
        # extra paving through the join, then taper it out over 20 m.
        return edge(s)+WIDTH+(6-WIDTH/2)*(1-smooth((s-start)/20.0))

    def samples(a, b):
        count = math.ceil((b-a)/2)
        return [a+(b-a)*i/count for i in range(count+1)]

    retained = []
    for strip in geometry['strips']:
        if strip['name'].startswith(('PitExit', 'PitEntry')) or strip['name'] in (
                'GroundPitExitVerge', 'GroundPitEntryVerge',
                'GroundInnerWallVerge', 'PitLaneInnerApron', 'InnerWall', 'InnerWallCaps',
                'PitBoxMark', 'PitSpeedStartLine', 'PitSpeedEndLine', 'PitCanopyPad'):
            continue
        if strip['name'] in ('PitRoad', 'PitGuide'):
            strip = next(s.copy() for s in source['strips'] if s['name'] == strip['name'])
            strip['rows'] = strip['rows'][entry_index:index+1]
        retained.append(strip)
    geometry['strips'] = retained

    def strip(name, ss, laterals, colour, lift=0, collision=True):
        geometry['strips'].append({'name': name, 'rows': [
            [point(s, d(s) if callable(d) else d, lift) for d in laterals] for s in ss],
            'colour': colour, 'collision': collision})

    exit_ss = sorted(set(samples(start, TURN_END)+[start+20]))
    strip('PitExitRoad', exit_ss, [edge, exit_inner], '#535451')
    strip('PitExitConnector', samples(start, TURN_START), [APRON, edge], '#535451')
    strip('GroundPitExitVerge', samples(TURN_START, MERGE_START), [APRON, APRON+VERGE], '#657c43')
    # A full paved gap for the last 90 m of T2, narrowing on the backstraight.
    def merge_inner(s):
        return APRON+(VERGE+WIDTH)*(1-smooth((s-TURN_END)/(MERGE_END-TURN_END)))
    strip('PitExitMerge', sorted(set(samples(MERGE_START, TURN_END)+samples(TURN_END, MERGE_END))),
          [APRON, merge_inner], '#535451')
    # Merge paving replaces the road band after T2, avoiding coplanar surfaces.
    strip('PitExitInnerLine', exit_ss,
          [lambda s: exit_inner(s)-.16, lambda s: exit_inner(s)-.04], '#eee6cd', .018, False)

    # Matching 7 m entry road starts exactly at T3, with an open paved
    # approach for its first 90 m before the 12 m separating grass begins.
    entry_ss = sorted(set(samples(BACKSTRAIGHT_END, entry_separation)
                          +samples(entry_separation, TURN_FOUR_END)
                          +samples(TURN_FOUR_END, entry_join)))
    strip('PitEntryRoad', entry_ss, [entry_edge, lambda s: entry_edge(s)+WIDTH], '#535451')
    strip('PitEntryApproach', samples(BACKSTRAIGHT_END, entry_separation),
          [APRON, entry_edge], '#535451')
    strip('GroundPitEntryVerge', samples(entry_separation, TURN_FOUR_END),
          [APRON, APRON+VERGE], '#657c43')
    strip('PitEntryConnector', samples(TURN_FOUR_END, entry_join), [APRON, entry_edge], '#535451')
    strip('PitEntryInnerLine', entry_ss,
          [lambda s: entry_edge(s)+WIDTH-.16, lambda s: entry_edge(s)+WIDTH-.04], '#eee6cd', .018, False)

    # One simple continuous inner barrier: 20 m inside the pit-out paving at
    # its widest separation, blending onto a 20 m clear grass verge measured
    # from the paved apron edge on the backstraight. Keep the full merge open.
    wall_start = 220.0

    def wall_edge(s):
        if s >= TURN_FOUR_END: return PIT_INNER_WALL
        if s >= BACKSTRAIGHT_END:
            gap = 1+(INNER_WALL_VERGE-1)*smooth((s-BACKSTRAIGHT_END)/90)
            corner = entry_edge(s)+WIDTH+gap
            blend = smooth((s-(TURN_FOUR_END-120))/120)
            return corner*(1-blend)+PIT_INNER_WALL*blend
        blend = smooth((s-wall_start)/(TURN_START-wall_start))
        corner = PIT_INNER_WALL*(1-blend)+(APRON+VERGE+WIDTH+INNER_WALL_VERGE)*blend
        blend = smooth((s-MERGE_START)/(MERGE_END-MERGE_START))
        return corner*(1-blend)+(APRON+INNER_WALL_VERGE)*blend

    def grass_edge(s):
        if s >= BACKSTRAIGHT_END: return entry_edge(s)+WIDTH
        return edge(s)+WIDTH if s <= TURN_END else merge_inner(s) if s < MERGE_END else APRON

    wall_ss = sorted(set(samples(wall_start, TURN_START)+samples(TURN_START, MERGE_START)
                         +samples(MERGE_START, TURN_END)+samples(TURN_END, MERGE_END)
                         +samples(MERGE_END, BACKSTRAIGHT_END)
                         +samples(BACKSTRAIGHT_END, entry_separation)
                         +samples(entry_separation, TURN_FOUR_END)
                         +samples(TURN_FOUR_END, entry_join)
                         +samples(entry_join, lap+start)+samples(lap+start, wall_end)
                         +[lap+s for s in exit_ss if lap+s <= wall_end]))
    strip('GroundInnerWallVerge', [s for s in wall_ss if s <= TURN_FOUR_END],
          [grass_edge, wall_edge], '#657c43')

    def pit_paving_edge(s):
        if s < entry_join: return entry_edge(s)+WIDTH
        if s <= lap+start: return INNER+23.0
        return exit_inner(s-lap)

    # The straight infield-side barrier is outside the stalls and lane paving.
    # Fill to its foot with tarmac; do not overlay grass on the service area.
    strip('PitLaneInnerApron', [s for s in wall_ss if s >= TURN_FOUR_END],
          [pit_paving_edge, PIT_INNER_WALL], '#535451')
    wall_rows = []
    for s in wall_ss:
        a, b = point(s, wall_edge(s)), point(s, wall_edge(s)+.45)
        # Half-height concrete along pit lane; blend back to the taller
        # painted barrier at the two ends of the straight.
        height = .55 if s >= TURN_FOUR_END else .55+.55*smooth((s-wall_start)/(TURN_START-wall_start))
        if TURN_FOUR_END-30 < s < TURN_FOUR_END:
            height = 1.10-.55*smooth((s-(TURN_FOUR_END-30))/30)
        wall_rows.append([a, [a[0], a[1]+height, a[2]],
                          [b[0], b[1]+height, b[2]], b, a])
    geometry['strips'].append({'name': 'InnerWall', 'rows': wall_rows,
                              'sample_distances_m': wall_ss,
                              'colour': '#6b9694', 'collision': True, 'double_sided': True})
    # The frontstraight now closes the inner barrier into one continuous loop.
    assert wall_rows[0] == wall_rows[-1], 'Inner wall seam must close exactly'
    geometry['inner_wall'] = {'start_m': wall_start, 'end_m': wall_end,
                              'max_pit_road_gap_m': INNER_WALL_VERGE,
                              'backstraight_grass_width_m': INNER_WALL_VERGE,
                              'backstraight_offset_reference': 'inner edge of paved apron',
                              'closed': True, 'pit_lane_lateral_m': PIT_INNER_WALL,
                              'straight_start_m': TURN_FOUR_END,
                              'straight_end_m': wall_end,
                              'approach_blend_start_m': TURN_FOUR_END-120,
                              'height_m': 1.10, 'pit_lane_height_m': .55,
                              'pit_lane_finish': 'weathered_unpainted_concrete', 'thickness_m': .45}

    reference = read('ai/reference_paths.json')
    route = []
    for s in entry_ss:
        lateral = entry_edge(s)+WIDTH/2
        lateral = (INNER+2.5)*(1-smooth((s-BACKSTRAIGHT_END)/90))+lateral*smooth((s-BACKSTRAIGHT_END)/90)
        route.append(point(s, lateral, .008))
    # Use the retained source point exactly at the frontstraight lane seam.
    route[-1] = entry_endpoint
    entry_seam = len(route)-1
    route.extend(source['pit_path'][entry_index+1:index+1])
    exit_seam = len(route)-1
    for s in sorted(set(samples(start, MERGE_START)[1:]+samples(MERGE_START, MERGE_END))):
        lateral = edge(s)+WIDTH/2
        lateral += (INNER+2.5-lateral)*smooth((s-MERGE_START)/(MERGE_END-MERGE_START))
        route.append(point(s, lateral, .008))
    for s in samples(MERGE_END, MERGE_END+40)[1:]:
        lateral = (INNER+2.5)*(1-smooth((s-MERGE_END)/40))
        # Interpolate the banked surface as the route enters the race lane.
        p = point(s, lateral, .008)
        if lateral < INNER:
            i = min(len(banking)-1, bisect.bisect_left(distances, s))
            p[1] += (INNER-lateral)*math.tan(math.radians(banking[i]['banking_deg']))
        route.append(p)
    reference['pit_path'] = route
    reference['ai_pit_path'] = ai_pit_travel_path(route, entry_seam, exit_seam)
    # The 30 Nov player pit-in uses a shallow approach from the inside of
    # the backstretch, then crosses the paved Turn 3 opening in one arc.
    approach = [(1350, -6.2, .055), (1460, .9, .095),
                (1491, 3.8, .125), (1550, 12.7, .173),
                (1585, 18.9, .085)]
    join_index = bisect.bisect_left(entry_ss, entry_separation+28)
    join_station = entry_ss[join_index]
    approach.append((join_station, APRON+VERGE+WIDTH/2-INNER, 0))
    approach_points = []
    for (a, offset_a, slope_a), (b, offset_b, slope_b) in zip(approach, approach[1:]):
        for s in samples(a, b)[:-1]:
            t = (s-a)/(b-a)
            offset = ((2*t**3-3*t*t+1)*offset_a+(t**3-2*t*t+t)*(b-a)*slope_a
                      +(-2*t**3+3*t*t)*offset_b+(t**3-t*t)*(b-a)*slope_b)
            p = point(s, INNER+offset, .008)
            if offset < 0:
                i = min(len(banking)-1, bisect.bisect_left(distances, s))
                p[1] += round(-offset*math.tan(math.radians(banking[i]['banking_deg'])), 5)
            approach_points.append(p)
    reference['ai_pit_entry_approach'] = {'points': approach_points, 'join_index': join_index}
    session = read('session.json')
    session['pit_lane']['half_width_m'] = WIDTH/2
    session['pit_lane']['exclude_racing_surface'] = True

    # Number downstream-to-upstream so the player keeps the first assigned bay.
    stall_distances = [lap+150-i*320/26 for i in range(27)]
    pace_station = lap+178

    def pit_box(box_id, s, lateral):
        a, b = point(s-.25, 0), point(s+.25, 0)
        return {'id': box_id, 'position': point(s, lateral, .025),
                'heading_deg': math.degrees(math.atan2(-(b[0]-a[0]), -(b[2]-a[2])))}

    boxes = [pit_box('player_pit_01' if i == 0 else f'pit_{i+1:02d}', s, INNER+20)
             for i, s in enumerate(stall_distances)]
    session['pit_boxes'] = boxes
    # Reserve a bay on the infield side, downstream of the numbered stalls.
    session['pace_car_box'] = pit_box('pace_car_pit', pace_station, INNER+22)
    area = [point(s, d) for s, d in [(stall_distances[-1]-5, INNER+15.5),
            (pace_station+5, INNER+15.5), (pace_station+5, INNER+23.5),
            (stall_distances[-1]-5, INNER+23.5)]]
    session['pit_lane']['pit_box_area_xz'] = [[p[0], p[2]] for p in area]
    geometry['pit_stalls'] = {'count': 27, 'length_m': 9.0, 'width_m': 4.8,
                               'spacing_m': 320/26, 'canopy_lateral_m': INNER+29.75}
    strip('PitCanopyPad', samples(stall_distances[-1]-5, stall_distances[0]+5),
          [PIT_INNER_WALL+.45, INNER+32], '#888a80')
    geometry['pit_focus'] = boxes[0]['position']

    # Keep the original entry and exit stations, but cover the whole width
    # between the frontstretch separator and the infield wall.
    def zone_edge(lateral):
        offset = lateral-(INNER+17.0)
        return [[round(x+tz/length*offset, 5), round(z-tx/length*offset, 5)]
                for x, _, z in source['pit_path'][30:-30]]

    polygon = zone_edge(PIT_OUTER_WALL)+zone_edge(PIT_INNER_WALL)[::-1]
    half = len(polygon)//2
    # The runtime marker is 10 m wide and its sign is offset to the outside.
    exit_marker = zone_edge(PIT_OUTER_WALL+5.0)[-1]
    session['pit_speed_zone'].update(
        polygon_xz=polygon, exit_line_x=exit_marker[0],
        exit_pose={'position': [exit_marker[0], .275, exit_marker[1]],
                   'heading_deg': math.degrees(math.atan2(-tx, -tz))})
    # Draw the two transverse edges of the actual enforcement polygon.
    for name, a, b in [('PitSpeedStartLine', polygon[0], polygon[-1]),
                       ('PitSpeedEndLine', polygon[half-1], polygon[half])]:
        dx, dz = b[0]-a[0], b[1]-a[1]
        length = math.hypot(dx, dz)
        along = [-dz/length*.18, dx/length*.18]
        geometry['strips'].append({'name': name, 'rows': [
            [[p[0]+sign*along[0], .275, p[1]+sign*along[1]] for p in [a,b]]
            for sign in [-1,1]], 'colour': '#ffffff', 'collision': False})
    geometry['pit_exit'] = {'width_m': WIDTH, 'verge_width_m': VERGE,
                            'start_m': start, 'turn_start_m': TURN_START, 'turn_end_m': TURN_END,
                            'verge_end_m': MERGE_START, 'merge_end_m': MERGE_END}
    geometry['pit_entry'] = {'width_m': WIDTH, 'verge_width_m': VERGE,
                             'start_m': BACKSTRAIGHT_END, 'verge_start_m': entry_separation,
                             'turn_end_m': TURN_FOUR_END, 'join_m': entry_join}
    write('geometry.json', geometry)
    write('ai/reference_paths.json', reference)
    write('session.json', session)
    # Cover the full width between the walls, including the grass beyond
    # the pit access roads.
    timing = read('ai/timing_gates.json')
    corner_width = math.ceil(APRON + VERGE + WIDTH + INNER_WALL_VERGE)
    race_inner_widths = {'StartFinish': math.ceil(PIT_INNER_WALL),
                         'Turns12': corner_width,
                         'Backstraight': math.ceil(APRON + INNER_WALL_VERGE),
                         'Turns34': corner_width}
    for gate in timing['gates']:
        if gate['name'] in race_inner_widths:
            gate['race_inner_half_width_m'] = race_inner_widths[gate['name']]
    write('ai/timing_gates.json', timing)
    manifest = read('manifest.json')
    manifest['pit_boxes'] = len(boxes)
    write('manifest.json', manifest)
    print(f'Homestead pit access: {WIDTH:g} m roads, {VERGE:g} m verges; '
          f'entry at T3 ({BACKSTRAIGHT_END:.3f} m), exit merge from {MERGE_START:.3f} m')


if __name__ == '__main__':
    build()
