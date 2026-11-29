"""Fit provisional pit access to the generated Pikes Peak oval geometry.

Runs independently of the private source archive, and after the main builder.
"""
import bisect
import json
import math
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1] / 'content/tracks/pikes_peak'
INFIELD_WIDENING_M = 3.0
LANE_WIDTH_M = 10.0 + INFIELD_WIDENING_M


def build():
    def read(name):
        return json.loads((PACKAGE / name).read_text(encoding='utf-8'))

    def write(name, data):
        (PACKAGE / name).write_text(json.dumps(data, separators=(',', ':')) + '\n', encoding='utf-8')

    geometry = read('geometry.json')
    session = read('session.json')
    paths = read('ai/reference_paths.json')
    banking = read('banking.json')['samples']
    apron = next(s['rows'] for s in geometry['strips'] if s['name'] == 'Apron')
    lap = paths['reference_length_m']
    distances = [row['distance_m'] for row in banking] + [lap]

    def apron_point(s):
        s %= lap
        i = min(bisect.bisect_right(distances, s) - 1, len(apron) - 2)
        t = (s - distances[i]) / (distances[i+1] - distances[i])
        return [apron[i][-1][k] * (1-t) + apron[i+1][-1][k] * t for k in range(3)]

    def smooth(t):
        t = max(0, min(1, t))
        return t*t*(3-2*t)

    start, end = -804.0, 744.0

    def taper(s):
        # Narrow the added pavement to the apron edge with a tangent join.
        # Keep a gap between entry and exit on the shared backstretch.
        return smooth((s-start)/64)*smooth((end-s)/89)

    def center(s):
        p = apron_point(s)
        a, b = apron_point(s-1), apron_point(s+1)
        dx, dz = b[0]-a[0], b[2]-a[2]
        length = math.hypot(dx, dz)
        # Infield is to the right of the direction of travel in this frame.
        nx, nz = dz/length, -dx/length
        # The exit leaves the apron near the middle of turns 1/2, runs
        # behind a grass island, then rejoins it approaching the backstretch.
        exit_island = 14*smooth((s-320)/100)*(1-smooth((s-545)/110))
        # Satellite-reference entry: a short taper at turn 3, a paved break,
        # then a longer island around turns 3/4. Distances follow the imported
        # oval; these are fitted landmarks rather than surveyed coordinates.
        # Use one continuous departure from the apron. The paved crossing
        # between the grass islands must not pull the driving line back out
        # towards the track and create a second turn-in.
        entry_island = 14*smooth((s+740)/183)*(1-smooth((s+385)/85))
        offset = 4*taper(s)+exit_island+entry_island
        base = [p[0]+nx*offset, p[1], p[2]+nz*offset]
        # A true straight across the central frontstretch, smoothly joining
        # the apron-following access roads in turns 3/4 and 1/2.
        blend = 1-smooth((abs(s)-95)/120)
        return [base[0]*(1-blend)+p[0]*blend, base[1], base[2]*(1-blend)+132.0*blend]

    count = round((end-start)/2)
    ss = [start+(end-start)*i/count for i in range(count+1)]
    centers = [center(s) for s in ss]
    rows = []
    for i, p in enumerate(centers):
        a, b = centers[max(0, i-1)], centers[min(count, i+1)]
        dx, dz = b[0]-a[0], b[2]-a[2]
        length = math.hypot(dx, dz)
        nx, nz = dz/length, -dx/length
        half_width = 5*taper(ss[i])
        # Hold the track-side edge fixed. Add width only towards the infield,
        # fading it with the existing tangent tapers at both apron joins.
        inner_width = half_width + INFIELD_WIDENING_M*taper(ss[i])
        rows.append([[round(p[0]-nx*half_width, 5), round(p[1], 5), round(p[2]-nz*half_width, 5)],
                     [round(p[0]+nx*inner_width, 5), round(p[1], 5), round(p[2]+nz*inner_width, 5)]])
    centers = [[(a[k]+b[k])/2 for k in range(3)] for a, b in rows]

    def strip(name, rows_, colour, collision=True):
        return {'name': name, 'rows': rows_, 'colour': colour, 'collision': collision}

    geometry['strips'] = [s for s in geometry['strips'] if s['name'] not in
                          ('PitRoad', 'PitGuide', 'PitBoxMark', 'PitEntryCrossing', 'InnerWall') and not s['name'].startswith('PitVerge') and not s['name'].startswith('PitStallMark')]
    geometry['strips'].append(strip('PitRoad', rows, '#535451'))
    # The verge joins the apron and pit lane without covering either pavement.
    verges, verge, crossing = [], [], []
    for i, s in enumerate(ss):
        p, edge = apron_point(s), rows[i][0]
        before, after = apron_point(s-1), apron_point(s+1)
        dx, dz = after[0]-before[0], after[2]-before[2]
        length = math.hypot(dx, dz)
        gap = (edge[0]-p[0])*dz/length - (edge[2]-p[2])*dx/length
        verge_row = [[p[0], p[1]+.004, p[2]], [edge[0], edge[1]+.004, edge[2]]]
        if -666 <= s <= -642:
            crossing.append([p, edge])
        if gap > 0 and not -666 < s < -642:
            verge.append(verge_row)
        elif verge:
            if len(verge) > 1:
                verges.append(verge)
            verge = []
    if len(verge) > 1:
        verges.append(verge)
    verge_names = ['PitVergeEntryTriangle', 'PitVergeEntry', 'PitVergeFront', 'PitVergeExit']
    assert len(verges) == len(verge_names), 'Expected four distinct grass islands'
    for name, verge in zip(verge_names, verges):
        geometry['strips'].append(strip(name, verge, '#777d45'))
    geometry['strips'].append(strip('PitEntryCrossing', crossing, '#535451'))
    guide = []
    for s, row in zip(ss, rows):
        a, b = row
        # Keep the straight passing line in place as the lane expands behind it.
        passing_offset = 2.5 + INFIELD_WIDENING_M/2
        t = .5-passing_offset/LANE_WIDTH_M*(1-smooth((abs(s)-95)/85))
        guide.append([[a[k]*(1-t+.015)+b[k]*(t-.015)+(0.025 if k == 1 else 0) for k in range(3)],
                      [a[k]*(1-t-.015)+b[k]*(t+.015)+(0.025 if k == 1 else 0) for k in range(3)]])
    geometry['strips'].append(strip('PitGuide', guide, '#ddbd57', False))

    # Follow the infield side of the access roads, then the remaining apron
    # across the backstretch. Keeping the wall behind the pit pavement leaves
    # both tapered merges and the crossing between the entry islands open.
    boundary = [row[-1] for row in rows]
    wall_ss = ss[:]
    remaining = lap+start-end
    steps = math.ceil(remaining/2)
    for i in range(1, steps):
        s = end+remaining*i/steps
        boundary.append(apron_point(s))
        wall_ss.append(s)
    wall_rows = []
    for i, p in enumerate(boundary):
        a, b = boundary[i-1], boundary[(i+1) % len(boundary)]
        dx, dz = b[0]-a[0], b[2]-a[2]
        length = math.hypot(dx, dz)
        nx, nz = dz/length, -dx/length
        # Match the outer wall's 1.2 m height; pit servicing uses 0.6 m.
        height = .6+.6*smooth((abs(wall_ss[i])-95)/30)
        # Set the near face just beyond the pavement and bury the footing.
        near = [p[0]+nx*.35, p[1]-.1, p[2]+nz*.35]
        far = [p[0]+nx*.85, p[1]-.1, p[2]+nz*.85]
        top_near = [near[0], p[1]+height, near[2]]
        top_far = [far[0], p[1]+height, far[2]]
        wall_rows.append([near, far, top_far, top_near, near])
    wall_rows.append(wall_rows[0])
    wall = strip('InnerWall', wall_rows, '#d6cec0')
    wall['double_sided'] = True
    geometry['strips'].append(wall)

    def at(s):
        return centers[round((s-start)/(end-start)*count)]

    def pose(s, lateral=0):
        p, a, b = at(s), at(s-2), at(s+2)
        dx, dz = b[0]-a[0], b[2]-a[2]
        length = math.hypot(dx, dz)
        return {'position': [p[0]+dz/length*lateral, p[1]+.025, p[2]-dx/length*lateral],
                'heading_deg': math.degrees(math.atan2(-dx, -dz))}

    # Twenty-two 6 m service boxes at 8 m pitch fit the straight section,
    # moving the servicing row infield with the back of the widened lane.
    session['pit_boxes'] = [dict(id=f'player_pit_{i+1:02d}',
                                position=[-84.0+i*8, .275, 130.0-INFIELD_WIDENING_M], heading_deg=-90.0)
                            for i in range(22)]
    session['pace_car_box'].update(pose(-116, 2+INFIELD_WIDENING_M/2))
    for i, box in enumerate(session['pit_boxes']):
        x = box['position'][0]
        for j, (x0, x1, z0, z1) in enumerate([
                (x-3, x-2.88, 128, 131.6),
                (x+2.88, x+3, 128, 131.6),
                (x-3, x+3, 128, 128.12)]):
            geometry['strips'].append(strip(f'PitStallMark{i+1:02d}_{j}',
                [[[x0,.28,z1-INFIELD_WIDENING_M],[x0,.28,z0-INFIELD_WIDENING_M]],
                 [[x1,.28,z1-INFIELD_WIDENING_M],[x1,.28,z0-INFIELD_WIDENING_M]]], '#e3d49b', False))
    geometry['pit_focus'] = session['pit_boxes'][0]['position']
    # Keep path endpoints inside the mesh, avoiding edge-only ray contacts.
    paths['pit_path'] = [[(a[k]+b[k])/2 + (.008 if k == 1 else 0) for k in range(3)]
                         for a, b in zip(centers[2:-3], centers[3:-2])]
    for i, point in enumerate(paths['pit_path']):
        s = ss[i+2]+1
        point[2] += (2.5+INFIELD_WIDENING_M/2)*(1-smooth((abs(s)-95)/85))
    def polygon(first, last):
        selected = rows[round((first-start)/2):round((last-start)/2)+1]
        return [[p[0], p[2]] for p in [r[0] for r in selected] + [r[1] for r in reversed(selected)]]
    session['pit_lane']['half_width_m'] = LANE_WIDTH_M/2
    session['pit_lane']['stall_turn_in_m'] = 8
    session['pit_lane']['pit_box_area_xz'] = polygon(-94, 94)
    session['pit_speed_zone']['polygon_xz'] = polygon(-300, 300)
    exit_pose = pose(300)
    session['pit_speed_zone']['exit_pose'] = exit_pose
    session['pit_speed_zone']['exit_line_x'] = exit_pose['position'][0]
    for name, data in [('geometry.json', geometry), ('session.json', session), ('ai/reference_paths.json', paths)]:
        write(name, data)
    manifest = read('manifest.json')
    manifest['pit_boxes'] = len(session['pit_boxes'])
    if (PACKAGE/'ai/race.lp.json').exists():
        manifest['supported_session_modes'] = ['private_testing','practice','qualifying','race']
        manifest['limit_roster_to_pit_boxes'] = True
        manifest['description'] = 'ICR2-derived Pikes Peak layout with player-reference AI, 22 pit stalls and representative scenery.'
    write('manifest.json', manifest)


if __name__ == '__main__':
    build()
