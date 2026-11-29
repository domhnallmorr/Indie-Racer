"""Build a solo-practice Phoenix placeholder from PHOENIX.DAT (no LP required).

Usage: python tools/build_phoenix.py PATH_TO_PHOENIX.DAT
Retains the TRK outer outline and banking, with smoothed main-straight and
Turn 1 elevations and a locally widened inner edge through the backstraight dogleg.
Pit access and scenery remain authored placeholders.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path

from icr2_track import Track, UNIT, dat_member

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'content/tracks/phoenix'

# Full widening through both source dogleg arcs; C2 blends on the straights.
DOGLEG_PROFILE = {'start_m': 610.0, 'full_start_m': 676.45,
                  'full_end_m': 806.79, 'end_m': 900.0, 'inward_m': 2.5}


def dogleg_offset(s):
    def ease(t):
        t = max(0.0, min(1.0, t))
        return t*t*t*(10+t*(-15+6*t))
    p = DOGLEG_PROFILE
    return p['inward_m']*ease((s-p['start_m'])/(p['full_start_m']-p['start_m']))*ease((p['end_m']-s)/(p['end_m']-p['full_end_m']))


def elevation_profile(track, start, end, lateral):
    """Quintic reference-line profile matching source height, grade and curvature.

    Translate each entire cross-section equally: source crossfall is preserved.
    An end beyond the lap length supports a continuous start/finish crossing.
    """
    span = end-start

    def boundary(s):
        section, t = track.section_at(s/UNIT)
        fraction = (lateral/UNIT-track.dlats[0])/(track.dlats[1]-track.dlats[0])
        a, b, c, d = [u+(v-u)*fraction for u, v in
                      zip(track.elevations[section][0][:4], track.elevations[section][1][:4])]
        length = track.sections[section][2]*UNIT
        return (((a*t+b)*t+c)*t+d)*UNIT, (3*a*t*t+2*b*t+c)*UNIT/length, (6*a*t+2*b)*UNIT/length**2

    y0, v0, a0 = boundary(start)
    y1, v1, a1 = boundary(end)
    c0, c1, c2 = y0, v0*span, a0*span**2/2
    dy, dv, da = y1-c0-c1-c2, v1*span-c1-2*c2, a1*span**2-2*c2
    coefficients = [c0, c1, c2, 10*dy-4*dv+da/2, -15*dy+7*dv-da, 6*dy-3*dv+da/2]

    def correction(s):
        s %= track.length*UNIT
        if end > track.length*UNIT and s < start:
            s += track.length*UNIT
        if s <= start or s >= end:
            return 0.0
        t = (s-start)/span
        target = sum(c*t**i for i, c in enumerate(coefficients))
        return target-track.height(s/UNIT, lateral/UNIT)*UNIT

    return correction, {'start_m': start, 'end_m': end, 'reference_lateral_m': lateral,
                        'method': 'Quintic reference-line profile matching source height, grade and curvature at both ends; uniform cross-section translation',
                        'coefficients_m': coefficients}


def build(source):
    raw = source.read_bytes()
    track = Track(dat_member(raw, 'phoenix.trk'))
    lap = track.length * UNIT
    inner, outer = 7.62, -10.668
    count = math.ceil(lap / 2)
    ss = sorted(set([lap * i / count for i in range(count)] + [s*UNIT for s in track.starts]))
    samples = [track.xy(s / UNIT) for s in ss]
    center = [(min(p[k] for p in samples) + max(p[k] for p in samples)) / 2 for k in range(2)]
    starts = [s[1] * UNIT for s in track.sections]
    turn1_correction, smoothing = elevation_profile(track, 160.0, 410.0, -1.524)
    straight_correction, straight_smoothing = elevation_profile(track, 1380.0, lap+142.0, outer)

    def elevation_correction(s):
        return turn1_correction(s)+straight_correction(s)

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
    corrected_heights = [track.height(s/UNIT, d)*UNIT+height_offset+elevation_correction(s)
                         for s in ss for d in track.dlats]
    min_height = min(min_height, min(corrected_heights))
    max_height = max(max_height, max(corrected_heights))

    def smooth(t):
        t = max(0, min(1, t))
        return t*t*t*(t*(t*6-15)+10)

    def bank(s):
        rise = (track.height(s/UNIT, outer/UNIT)-track.height(s/UNIT, inner/UNIT))*UNIT
        return math.degrees(math.atan2(rise, inner-outer))

    def point(s, lateral=0, lift=0):
        # Widen from the fixed outer edge. Move apron/infield offsets with the
        # inner edge and extend the road's existing crossfall over the added width.
        extra = dogleg_offset(s % lap)*max(0.0, min(1.0, (lateral-outer)/(inner-outer)))
        x, y = track.xy((s % lap)/UNIT, (lateral+extra)/UNIT)
        crossfall = (track.height(s/UNIT, inner/UNIT)-track.height(s/UNIT, outer/UNIT))*UNIT/(inner-outer)
        return [round(-(x-center[0])*UNIT, 5),
                round(track.height(s/UNIT, lateral/UNIT)*UNIT+height_offset+elevation_correction(s)+crossfall*extra+lift, 5),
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

    strip('RacingSurface', loop, [outer+(inner-outer)*i/8 for i in range(9)], '#414447')
    strip('Apron', loop, [inner, inner+5], '#62615c')
    strip('InnerEdge', loop, [inner-.08, inner+.08], '#eee6cd', False, .025)
    strip('OuterEdge', loop, [outer+.35, outer+.5], '#eee6cd', False, .025)
    wall = []
    for s in loop:
        a, b = point(s, outer-.5), point(s, outer)
        wall.append([a, b, [b[0], b[1]+1.2, b[2]], [a[0], a[1]+1.2, a[2]], a])
    strips.append({'name': 'OuterWall', 'rows': wall, 'colour': '#d6cec0', 'collision': True, 'double_sided': True})

    # Simple frontstraight pit lane: smooth entry after T4, exit before T1.
    pit_start, pit_end = starts[19], lap+starts[2]-10
    pit_ss = [pit_start+(pit_end-pit_start)*i/220 for i in range(221)]

    def pit_d(s):
        return inner+2+15*smooth((s-pit_start)/80)*smooth((pit_end-s)/80)

    # Include the final TRK lateral control line so triangles retain its slope
    # break instead of smoothing it across the entire pit pavement.
    strip('PitRoad', pit_ss, [inner+5, track.dlats[-1]*UNIT, lambda s: pit_d(s)+6], '#535451')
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
    write('session.json', {'schema_version': 1, 'units': 'metres', 'path_based_pits': True,
          'race': {'laps': 10, 'pace_speed_kph': 80, 'grid': {'origin': point(30, 0, .025),
                   'heading_deg': pose(30, 0)['heading_deg'], 'row_spacing_m': 9, 'lane_spacing_m': 5},
                   'green_point': point(0), 'green_normal': tangent(0)},
          'pit_boxes': [box], 'pace_car_box': pace_box,
          'pit_lane': {'exclude_racing_surface': True, 'exit_taper_m': 60, 'path_file': 'ai/reference_paths.json', 'half_width_m': 5, 'min_height_m': -.5,
                       'max_height_m': max_height+2, 'pit_box_area_xz': polygon([lap-65, lap-25])},
          'pit_speed_zone': {'limit_kph': 96.56064, 'polygon_xz': polygon(pit_ss[30:-30]),
                             'exit_line_x': exit_pose['position'][0], 'exit_pose': exit_pose}})
    write('ai/reference_paths.json', {'units': 'metres', 'reference_length_m': lap,
          'reference_path': [point(s) for s in loop], 'pit_path': [point(s, pit_d(s), .008) for s in pit_ss],
          'start_finish_position': point(0), 'max_banking_deg': max(bank(s) for s in ss)})
    write('ai/timing_gates.json', {'schema_version': 1, 'units': 'metres', 'gates': [
          {'name': name, 'point': point(s), 'normal': tangent(s), 'half_width_m': 14,
           'min_height_m': min_height-1, 'max_height_m': max_height+2}
          for name, s in [('StartFinish', 0), ('Turns12', 350), ('Dogleg', 800), ('Turns34', 1200)]]})
    write('geometry.json', {'strips': strips, 'cameras': [point(s, 35, 20) for s in range(0, 1600, 200)],
          'bank_focus': point(320), 'pit_focus': box['position'], 'overview_distance': 800})
    write('manifest.json', {'schema_version': 1, 'type': 'track', 'id': 'phoenix',
          'display_name': 'Phoenix International Raceway (Placeholder)', 'scene': 'scenes/track.tscn',
          'description': 'ICR2-derived Phoenix layout. Private Testing only; scenery and AI to follow.',
          'units': 'metres', 'length_m': lap, 'direction': 'counterclockwise',
          'supported_session_modes': ['private_testing'], 'development_status': 'placeholder',
          'racing_width_m': inner-outer, 'max_racing_width_m': inner-outer+DOGLEG_PROFILE['inward_m'], 'pit_boxes': 1})
    write('source.json', {'source_file': source.name, 'sha256': hashlib.sha256(raw).hexdigest(),
          'geometry_member': 'phoenix.trk', 'source_reference_length_m': lap, 'scale': 1,
          'elevation_method': 'TRK cubic per section/control line; linear lateral interpolation; nearest-line clamp beyond source coverage',
          'height_offset_m': height_offset, 'source_control_laterals_m': [d*UNIT for d in track.dlats],
          'turn1_elevation_smoothing': smoothing,
          'main_straight_elevation_smoothing': straight_smoothing,
          'dogleg_inner_widening': dict(DOGLEG_PROFILE, method='Quintic inward widening from fixed outer edge; source banking preserved; apron, verge and inner wall follow revised edge'),
          'banking_range_deg': [min(bank(s) for s in ss), max(bank(s) for s in ss)],
          'changes': 'Native TRK outer outline and banking. Dogleg inner edge widened inward by 2.5 m with smooth blends from 610 to 900 m. Main-straight outer-edge elevation smoothed from 1380 m through start/finish to 142 m. Turn 1 midpoint elevation smoothed from 160 to 410 m. Both use uniform cross-section translations; source banking preserved. Global vertical offset keeps pavement above ground. Authored road, outer wall, pit access and timing. Beyond source lateral coverage the placeholder pits use the nearest source elevation plus the same smoothing correction. No source textures, scenery or LP AI imported.'})
    write('banking.json', {'units': 'metres', 'source': 'PHOENIX.TRK cubic elevations',
          'samples': [{'distance_m': s, 'banking_deg': bank(s), 'outer': point(s, outer),
                       'inner': point(s, inner)} for s in ss]})
    from phoenix_pit_out import apply
    apply(PACKAGE)
    from phoenix_banking import apply as apply_banking
    apply_banking(PACKAGE)
    print(f'Built Phoenix: {lap:.3f} m, {len(track.sections)} source sections, {len(ss)} mesh segments; '
          f'DAT banking {min(bank(s) for s in ss):.3f} to {max(bank(s) for s in ss):.3f} degrees.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    build(parser.parse_args().source)
