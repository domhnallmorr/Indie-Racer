"""Build the Atlanta track geometry from atlan99.dat (no LP required).

Usage: python tools/build_atlanta.py PATH_TO_atlan99.dat
Retains TRK plan geometry and cubic cross-section elevations at native scale.
Pit access and scenery remain authored approximations. Existing AI availability
and user-tuned track grip are preserved.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path

from icr2_track import Track, UNIT, dat_member

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'content/tracks/atlanta'


def build(source):
    existing_session = json.loads((PACKAGE/"session.json").read_text()) if (PACKAGE/"session.json").exists() else {}
    has_ai = (PACKAGE/"ai/race.lp.json").exists()
    raw = source.read_bytes()
    track = Track(dat_member(raw, 'atlan99.trk'))
    lap = track.length * UNIT
    inner, outer = 9.144, -6.096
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

    strip('RacingSurface', loop, [outer+(inner-outer)*i/8 for i in range(9)], '#414447')
    back_start, back_end = starts[8], starts[9]

    turn_verge_start = starts[3]-10 # Pit-out merge, just before Turn 1.
    turn_verge_peak = (starts[3]+back_start)*.5
    turn_verge_end = back_start-130

    turn34_start, turn34_finish = back_end, starts[14]
    turn34_peak = (turn34_start+turn34_finish)*.5
    turn34_end = turn34_finish-130

    def apron_width(s):
        if s <= back_start:
            return (5+5*smooth((s-turn_verge_start+60)/60)
                    +8*smooth((s-turn_verge_end)/130))
        return (5+5*smooth((turn34_finish+60-s)/60)
                +8*(1-smooth((s-turn34_start)/60)))

    def turn_verge_width(s):
        if s <= turn_verge_peak:
            return 20*smooth((s-turn_verge_start)/(turn_verge_peak-turn_verge_start))
        return 20*(1-smooth((s-turn_verge_peak)/(turn_verge_end-turn_verge_peak)))

    def turn34_verge_width(s):
        if s <= turn34_start:
            return 0
        if s <= turn34_peak:
            # Keep the wall on one smooth inward sweep as the 18 m apron
            # narrows to 10 m. Grass replaces the removed asphalt immediately,
            # avoiding an outward dogleg before the verge starts widening.
            wall_offset = 18+12*smooth((s-turn34_start)/(turn34_peak-turn34_start))
            return wall_offset-apron_width(s)
        return 20*(1-smooth((s-turn34_peak)/(turn34_end-turn34_peak)))

    turn34_ss = sorted(set([turn34_start, turn34_peak, turn34_end, turn34_finish]
                           +[s for s in ss if turn34_start < s < turn34_finish]))
    strip('Turns34GrassVerge', [s for s in turn34_ss if s <= turn34_end],
          [lambda s: inner+apron_width(s),
           lambda s: inner+apron_width(s)+turn34_verge_width(s)], '#697648')

    turn_ss = sorted(set([turn_verge_start, turn_verge_peak, turn_verge_end]
                         +[s for s in ss if turn_verge_start < s < turn_verge_end]))
    strip('Turns12GrassVerge', turn_ss,
          [lambda s: inner+apron_width(s),
           lambda s: inner+apron_width(s)+turn_verge_width(s)], '#697648')

    strip('Apron', loop, [inner, lambda s: inner+apron_width(s)], '#62615c')
    strip('InnerEdge', loop, [inner-.08, inner+.08], '#eee6cd', False, .025)
    strip('OuterEdge', loop, [outer+.35, outer+.5], '#eee6cd', False, .025)
    wall = []
    for s in loop:
        a, b = point(s, outer-.5), point(s, outer)
        wall.append([a, b, [b[0], b[1]+1.2, b[2]], [a[0], a[1]+1.2, a[2]], a])
    strips.append({'name': 'OuterWall', 'rows': wall, 'colour': '#d6cec0', 'collision': True, 'double_sided': True})
    back_ss = sorted(set(turn_ss+turn34_ss+[back_start, back_end]
                         +[s for s in ss if turn_verge_end < s < back_end]))
    inner_wall = []
    for s in back_ss:
        d = inner+apron_width(s)+turn_verge_width(s)+turn34_verge_width(s)
        a, b = point(s, d), point(s, d+.5)
        inner_wall.append([a,b,[b[0],b[1]+1.2,b[2]],
                           [a[0],a[1]+1.2,a[2]],a])
    strips.append({'name': 'InnerWall', 'rows': inner_wall, 'colour': '#eeeDE7',
                   'collision': True, 'double_sided': True})

    # Satellite-reference layout: a straight service lane behind the bowed
    # frontstretch, with smooth apron connections. Dimensions remain authored.
    pit_start, pit_end = starts[14], lap+starts[3]-10
    pit_ss = [pit_start+(pit_end-pit_start)*i/320 for i in range(321)]
    pit_half_width = 7.0
    # Measure the 35 m clearance from racing edge to nearest pit pavement edge.
    pit_z = point(0, inner)[2]-35-pit_half_width
    exit_start = pit_end-110
    exit_z = point(pit_end, inner+2)[2]
    exit_slope = (point(pit_end+.1, inner+2)[2]-point(pit_end-.1, inner+2)[2])/.2

    def pit_point(s, offset=0, lift=0):
        p = point(s, inner+2)
        blend = smooth((s-pit_start)/110)*smooth((pit_end-s)/110)
        p[2] += (pit_z-p[2])*blend
        if s >= exit_start:
            # A single tangent-matched curve avoids the old blend's rightward
            # dip before the merge. The exit line sits at its straight end.
            t = (s-exit_start)/110
            p[2] = pit_z+(exit_z-pit_z)*(3*t*t-2*t*t*t)+110*exit_slope*(t*t*t-t*t)
        if offset:
            a, b = pit_point(s-.05), pit_point(s+.05)
            dx, dz = b[0]-a[0], b[2]-a[2]
            length = math.hypot(dx, dz)
            p[0] += offset*dz/length
            p[2] -= offset*dx/length
        p[1] += lift
        return [round(v, 5) for v in p]

    def pit_pose(s, offset=0):
        a, b = pit_point(s-.25), pit_point(s+.25)
        return {'position': pit_point(s, offset, .025),
                'heading_deg': math.degrees(math.atan2(a[0]-b[0], a[2]-b[2]))}

    def pit_strip(name, distances, offsets, colour, collision=True, lift=0):
        strips.append({'name': name, 'rows': [[pit_point(s, d, lift) for d in offsets]
                       for s in distances], 'colour': colour, 'collision': collision})

    assert all(section[1][:4] == section[2][:4] for section in track.elevations)
    pit_strip('PitRoad', pit_ss, [-pit_half_width, pit_half_width], '#535451')
    pit_strip('PitGuide', pit_ss, [-.08, .08], '#ddbd57', False, .03)
    # Infield pit wall follows the straight lane, then joins the exact end
    # cross-sections of the circuit inner wall at both apron connections.
    pit_wall = []
    for s in pit_ss:
        blend = smooth((s-pit_start)/80)*smooth((pit_end-s)/80)
        road_s = s % lap
        d = inner+apron_width(road_s)+turn_verge_width(road_s)+turn34_verge_width(road_s)
        edges = []
        for extra in [0, .5]:
            track_edge = point(road_s, d+extra)
            pit_edge = pit_point(s, pit_half_width+extra)
            edges.append([round(a+(b-a)*blend, 5) for a,b in zip(track_edge,pit_edge)])
        a, b = edges
        pit_wall.append([a,b,[b[0],b[1]+1.2,b[2]],
                         [a[0],a[1]+1.2,a[2]],a])
    strips.append({'name': 'InnerPitWall', 'rows': pit_wall, 'colour': '#eeede7',
                   'collision': True, 'double_sided': True})
    # The grass follows source apron height and meets the pit pavement exactly.
    # Clamp its inner boundary to the apron at the overlapping merge ends.
    verge = []
    for s in pit_ss:
        edge, pit_edge = point(s, inner+5), pit_point(s, -pit_half_width)
        if pit_edge[2] > edge[2]:
            pit_edge = edge[:]
        verge.append([edge, pit_edge])
    strips.append({'name': 'PitGrassVerge', 'rows': verge,
                   'colour': '#697648', 'collision': True})
    box_start, box_end = pit_start+130, exit_start-20
    box_x_start, box_x_end = pit_point(box_start)[0], pit_point(box_end)[0]
    box_ss = []
    for i in range(28):
        target_x = box_x_start+(box_x_end-box_x_start)*i/27
        lo, hi = box_start, box_end
        for _ in range(40):
            mid = (lo+hi)*.5
            if pit_point(mid)[0] < target_x: lo = mid
            else: hi = mid
        box_ss.append((lo+hi)*.5)
    boxes = [dict(id='player_pit_01' if i == 0 else 'ai_pit_%02d' % (i+1),
                  **pit_pose(s, 4.8)) for i,s in enumerate(box_ss)]
    box = boxes[0]
    pace_box = dict(id='pace_car_pit', **pit_pose(pit_start+118, 4.8))
    for i,s in enumerate(box_ss):
        for end in [s-5, s+5]:
            pit_strip('PitBoxMark%02d' % (i+1), [end-.1,end+.1],
                      [0,6], '#ddbd57', False, .04)
        pit_strip('PitBoxEdge%02d' % (i+1), [s-5,s+5],
                  [-.08,.08], '#ddbd57', False, .04)
    for row in range(2):
        for col in range(20):
            if (row+col) % 2 == 0:
                strip('Finish', [-.8+row*.8, row*.8],
                      [outer+(inner-outer)*col/20, outer+(inner-outer)*(col+1)/20], '#eee6cd', False, .04)

    def polygon(distances):
        return [[p[0], p[2]] for p in [pit_point(s, -pit_half_width) for s in distances]
                + [pit_point(s, pit_half_width) for s in reversed(distances)]]

    speed_zone_ss = [s for s in pit_ss[30:] if s < exit_start]+[exit_start]
    # Paint shares the exact boundary cross-sections used by speed enforcement.
    for name, s in [('PitSpeedStart', speed_zone_ss[0]),
                    ('PitSpeedEnd', speed_zone_ss[-1])]:
        pit_strip(name, [s-.2, s+.2], [-pit_half_width, pit_half_width],
                  '#f5f5ef', False, .045)

    exit_pose = pit_pose(exit_start)
    write('session.json', {'schema_version': 1, 'units': 'metres', 'path_based_pits': True,
          'grip_multiplier': existing_session.get('grip_multiplier', .95),
          'race': {'laps': 10, 'pace_speed_kph': 80, 'grid': {'origin': point(30, 0, .025),
                   'heading_deg': pose(30, 0)['heading_deg'], 'row_spacing_m': 9, 'lane_spacing_m': 5},
                   'green_point': point(0), 'green_normal': tangent(0)},
          'pit_boxes': boxes, 'pace_car_box': pace_box,
          'pit_lane': {'path_file': 'ai/reference_paths.json', 'half_width_m': pit_half_width, 'min_height_m': -.5,
                       'exclude_racing_surface': True,
                       'max_height_m': max_height+2, 'pit_box_area_xz': polygon([box_ss[0]-6, box_ss[-1]+6])},
          'pit_speed_zone': {'limit_kph': 96.56064, 'polygon_xz': polygon(speed_zone_ss),
                             'exit_line_x': exit_pose['position'][0], 'exit_pose': exit_pose}})
    write('ai/reference_paths.json', {'units': 'metres', 'reference_length_m': lap,
          'reference_path': [point(s) for s in loop], 'pit_path': [pit_point(s, 0, .008) for s in pit_ss],
          'start_finish_position': point(0), 'max_banking_deg': max(bank(s) for s in ss)})
    write('ai/timing_gates.json', {'schema_version': 1, 'units': 'metres', 'gates': [
          {'name': name, 'point': point(s), 'normal': tangent(s), 'half_width_m': 14,
           'min_height_m': min_height-1, 'max_height_m': max_height+2}
          for name, s in [('StartFinish', 0), ('Turns12', 600), ('Backstraight', 1200), ('Turns34', 1800)]]})
    write('geometry.json', {'strips': strips, 'cameras': [point(s, 35, 20) for s in range(0, 2400, 300)],
          'bank_focus': point(600), 'pit_focus': box['position'], 'overview_distance': 1100})
    write('manifest.json', {'schema_version': 1, 'type': 'track', 'id': 'atlanta',
          'display_name': 'Atlanta Motor Speedway (Placeholder)', 'scene': 'scenes/track.tscn',
          'description': 'ICR2-derived Atlanta layout with telemetry-reference AI and 28 pit stalls.' if has_ai else 'ICR2-derived Atlanta layout. Private Testing only; scenery and AI to follow.',
          'units': 'metres', 'length_m': lap, 'direction': 'counterclockwise',
          'supported_session_modes': ['private_testing','practice','qualifying','race'] if has_ai else ['private_testing'],
          'limit_roster_to_pit_boxes': has_ai, 'development_status': 'placeholder',
          'road_outer_lateral_m': outer, 'road_inner_lateral_m': inner, 'racing_width_m': inner-outer, 'pit_boxes': 28})
    write('source.json', {'source_file': source.name, 'sha256': hashlib.sha256(raw).hexdigest(),
          'geometry_member': 'atlan99.trk', 'source_reference_length_m': lap, 'scale': 1,
          'elevation_method': 'TRK cubic per section/control line; linear lateral interpolation; nearest-line clamp beyond source coverage',
          'height_offset_m': height_offset, 'source_control_laterals_m': [d*UNIT for d in track.dlats],
          'banking_range_deg': [min(bank(s) for s in ss), max(bank(s) for s in ss)],
          'changes': 'Native TRK plan and elevations including banking transitions and longitudinal undulations. Uniform vertical translation only. Authored constant-width road, outer wall, pit access and timing. Authored straight pit road with smooth apron connections and a grass verge, visually guided by Google Maps satellite imagery; dimensions are approximate. Pit heights retain the innermost source height. No source textures, scenery or LP AI imported.'})
    write('banking.json', {'units': 'metres', 'source': 'atlan99.trk cubic elevations',
          'samples': [{'distance_m': s, 'banking_deg': bank(s), 'outer': point(s, outer),
                       'inner': point(s, inner)} for s in ss]})
    print(f'Built Atlanta: {lap:.3f} m, {len(track.sections)} source sections, {len(ss)} mesh segments; '
          f'DAT banking {min(bank(s) for s in ss):.3f} to {max(bank(s) for s in ss):.3f} degrees.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    build(parser.parse_args().source)
