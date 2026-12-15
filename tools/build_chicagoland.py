"""Build a solo-practice Chicagoland placeholder from Chicagln.dat (no LP required).

Usage: python tools/build_chicagoland.py PATH_TO_Chicagln.dat
Retains TRK plan geometry and cubic cross-section elevations at native scale.
Cached NR2003 pit geometry is reapplied when pit_source.json exists.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path

from icr2_track import Track, UNIT, dat_member

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'content/tracks/chicagoland'


def build(source):
    raw = source.read_bytes()
    track = Track(dat_member(raw, 'Chicagln.trk'))
    lap = track.length * UNIT
    inner, outer = 8.2296, -8.2296
    road_laterals = sorted(set([outer+(inner-outer)*i/8 for i in range(9)] + [d*UNIT for d in track.dlats if outer < d*UNIT < inner]))
    count = math.ceil(lap / 2)
    ss = sorted(set([lap * i / count for i in range(count)] + [s*UNIT for s in track.starts]))
    samples = [track.xy(s / UNIT) for s in ss]
    center = [(min(p[k] for p in samples) + max(p[k] for p in samples)) / 2 for k in range(2)]
    starts = [s[1] * UNIT for s in track.sections]

    # One vertical translation preserves every source slope and elevation change
    # while keeping the lowest pavement above the placeholder ground plane.
    extrema = []
    for section in track.elevations:
        for row in section:
            a, b, c, d = row[:4]
            fractions = [0, 1]
            if a != 0:
                discriminant = 4*b*b-12*a*c
                if discriminant >= 0:
                    fractions += [(-2*b+sign*math.sqrt(discriminant))/(6*a) for sign in [-1, 1]]
            elif b != 0:
                fractions.append(-c/(2*b))
            extrema += [((a*t+b)*t+c)*t+d for t in fractions if 0 <= t <= 1]
    height_offset = .25-min(extrema)*UNIT
    min_height, max_height = min(extrema)*UNIT+height_offset, max(extrema)*UNIT+height_offset

    def smooth(t):
        t = max(0, min(1, t))
        return t*t*t*(t*(t*6-15)+10)

    def bank(s):
        rise = (track.height(s/UNIT, outer/UNIT)-track.height(s/UNIT, inner/UNIT))*UNIT
        return math.degrees(math.atan2(rise, inner-outer))

    def point(s, lateral=0, lift=0):
        x, y = track.xy((s % lap)/UNIT, lateral/UNIT)
        return [round(-(x-center[0])*UNIT, 5),
                round(track.height(s/UNIT, lateral/UNIT)*UNIT+height_offset+lift, 5),
                round((y-center[1])*UNIT, 5)]

    def tangent(s):
        a, b = point(s-.25), point(s+.25)
        length = math.hypot(b[0]-a[0], b[2]-a[2])
        return [(b[0]-a[0])/length, 0, (b[2]-a[2])/length]

    def pose(s, d):
        t = tangent(s)
        return {'position': point(s, d, .025), 'heading_deg': math.degrees(math.atan2(-t[0], -t[2]))}

    def write(name, data):
        path = PACKAGE/name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data, separators=(',', ':'))+'\n', encoding='utf-8')

    loop = ss+[lap]
    strips = []

    def strip(name, distances, laterals, colour, collision=True, lift=0):
        strips.append({'name': name, 'rows': [[point(s, d(s) if callable(d) else d, lift)
                       for d in laterals] for s in distances], 'colour': colour, 'collision': collision})

    strip('RacingSurface', loop, road_laterals, '#414447')
    strip('Apron', loop, [inner, track.dlats[-1]*UNIT, inner+7.5], '#62615c')
    strip('InnerEdge', loop, [inner-.08, inner+.08], '#eee6cd', False, .025)
    strip('OuterEdge', loop, [outer+.35, outer+.5], '#eee6cd', False, .025)
    wall = []
    for s in loop:
        a, b = point(s, outer-.5), point(s, outer)
        wall.append([a, b, [b[0], b[1]+1.2, b[2]], [a[0], a[1]+1.2, a[2]], a])
    strips.append({'name': 'OuterWall', 'rows': wall, 'colour': '#d6cec0', 'collision': True, 'double_sided': True})

    # Simple frontstraight pit lane: smooth entry after T4, exit before T1.
    pit_start, pit_end = starts[13], lap+starts[3]-10
    pit_ss = [pit_start+(pit_end-pit_start)*i/220 for i in range(221)]

    def pit_d(s):
        return inner+2+15*smooth((s-pit_start)/80)*smooth((pit_end-s)/80)

    # Pit pavement starts beyond the final lateral control line and holds its
    # source height. The apron above includes the cross-slope break explicitly.
    strip('PitRoad', pit_ss, [inner+7.5, lambda s: pit_d(s)+6], '#535451')
    strip('PitGuide', pit_ss, [lambda s: pit_d(s)-.08, lambda s: pit_d(s)+.08], '#ddbd57', False, .03)
    box = dict(id='player_pit_01', **pose(lap-45, pit_d(lap-45)+3))
    pace_box = dict(id='pace_car_pit', **pose(lap-65, pit_d(lap-65)+3))
    strip('PitBoxMark', [lap-49, lap-48.8], [pit_d(lap-45), pit_d(lap-45)+6], '#ddbd57', False, .04)
    for row in range(2):
        for col in range(20):
            if (row+col) % 2 == 0:
                strip('Finish', [-.8+row*.8, row*.8],
                      [outer+(inner-outer)*col/20, outer+(inner-outer)*(col+1)/20], '#eee6cd', False, .04)

    def polygon(distances):
        return [[p[0], p[2]] for p in [point(s, pit_d(s)-5) for s in distances]
                + [point(s, pit_d(s)+6) for s in reversed(distances)]]

    exit_pose = pose(pit_end-50, pit_d(pit_end-50))
    write('session.json', {'schema_version': 1, 'units': 'metres', 'path_based_pits': True, 'full_tank_range_laps': 47.0,
          'race': {'full_distance_laps': 200, 'laps': 10, 'pace_speed_kph': 80, 'grid': {'origin': point(30, 0, .025),
                   'heading_deg': pose(30, 0)['heading_deg'], 'row_spacing_m': 9, 'lane_spacing_m': 5},
                   'green_point': point(0), 'green_normal': tangent(0)},
          'pit_boxes': [box], 'pace_car_box': pace_box,
          'pit_lane': {'path_file': 'ai/reference_paths.json', 'half_width_m': 5, 'min_height_m': -.5,
                       'max_height_m': max_height+2, 'pit_box_area_xz': polygon([lap-65, lap-25])},
          'pit_speed_zone': {'limit_kph': 96.56064, 'polygon_xz': polygon(pit_ss[30:-30]),
                             'exit_line_x': exit_pose['position'][0], 'exit_pose': exit_pose}})
    write('ai/reference_paths.json', {'units': 'metres', 'reference_length_m': lap,
          'reference_path': [point(s) for s in loop], 'pit_path': [point(s, pit_d(s), .008) for s in pit_ss],
          'start_finish_position': point(0), 'max_banking_deg': max(bank(s) for s in ss)})
    write('ai/timing_gates.json', {'schema_version': 1, 'units': 'metres', 'gates': [
          {'name': name, 'point': point(s), 'normal': tangent(s), 'half_width_m': 18,
           'min_height_m': min_height-1, 'max_height_m': max_height+2}
          for name, s in [('StartFinish', 0), ('Turns12', 650), ('Backstraight', 1200), ('Turns34', 1800)]]})
    write('geometry.json', {'strips': strips, 'cameras': [point(s, 35, 20) for s in range(0, 2400, 300)],
          'bank_focus': point(650), 'pit_focus': box['position'], 'overview_distance': 1100})
    write('manifest.json', {'schema_version': 1, 'type': 'track', 'id': 'chicagoland',
          'display_name': 'Chicagoland Speedway (Placeholder)', 'scene': 'scenes/track.tscn',
          'description': 'ICR2-derived Chicagoland layout with first-pass early-2000s grandstands, fencing, four-garage infield and grass camping banks. Private Testing only.',
          'units': 'metres', 'length_m': lap, 'direction': 'counterclockwise',
          'supported_session_modes': ['private_testing'], 'development_status': 'placeholder',
          'road_outer_lateral_m': outer, 'road_inner_lateral_m': inner, 'racing_width_m': inner-outer, 'pit_boxes': 1})
    write('source.json', {'source_file': source.name, 'sha256': hashlib.sha256(raw).hexdigest(),
          'geometry_member': 'Chicagln.trk', 'source_reference_length_m': lap, 'scale': 1,
          'elevation_method': 'TRK cubic per section/control line; linear lateral interpolation; nearest-line clamp beyond source coverage',
          'height_offset_m': height_offset, 'road_laterals_m': road_laterals, 'source_control_laterals_m': [d*UNIT for d in track.dlats],
          'banking_range_deg': [min(bank(s) for s in ss), max(bank(s) for s in ss)],
          'changes': 'Native TRK plan and elevations including banking transitions and longitudinal undulations. Uniform vertical translation only. Authored constant-width road, outer wall, pit access and timing. Placeholder pits extend beyond source lateral coverage at the innermost source height. No source textures, scenery or LP AI imported.'})
    write('banking.json', {'units': 'metres', 'source': 'Chicagln.trk cubic elevations',
          'samples': [{'distance_m': s, 'banking_deg': bank(s), 'outer': point(s, outer),
                       'inner': point(s, inner), 'bands': [
                       {'outer': point(s, a), 'inner': point(s, b),
                        'banking_deg': math.degrees(math.atan2((track.height(s/UNIT,a/UNIT)-track.height(s/UNIT,b/UNIT))*UNIT,b-a))}
                       for a,b in zip(road_laterals,road_laterals[1:])]} for s in ss]})
    print(f'Built Chicagoland: {lap:.3f} m, {len(track.sections)} source sections, {len(ss)} mesh segments; '
          f'DAT banking {min(bank(s) for s in ss):.3f} to {max(bank(s) for s in ss):.3f} degrees.')

    if (PACKAGE/'pit_source.json').exists():
        from build_chicagoland_pits import build as build_pits
        build_pits()
        if (PACKAGE/'ai/nr2003_lines.json').exists():
            from build_chicagoland_ai import build as build_ai
            build_ai()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    build(parser.parse_args().source)
