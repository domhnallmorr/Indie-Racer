"""Map NR2003 racing paths to a retained ICR2 oval and generate open-wheel AI."""
import json
import math
import struct

from build_richmond_ai import Road, curvature, envelope, sha


LINE_NAMES = ('race', 'minrace', 'maxrace')
ROAD_CLEARANCE_M = 1.7
PASS_SEPARATION_M = 3.4
MINIMUM_GROOVE_WIDTH_M = 5.2
MAX_SPEED_MPS = 94.0
LATERAL_ACCELERATION_MPS2 = 26.0


def import_lines(folder, pit, archive, track_name):
    if sha(folder/archive) != pit['source_sha256'][archive]:
        raise ValueError(f'{track_name} LP archive does not match the retained NR2003 pit geometry')
    spacing = pit['lp_spacing_m']
    length = pit['reference_length_m']
    expected_count = math.ceil(length/spacing)
    laterals, sources = {}, {}
    for name in LINE_NAMES:
        path = folder/(name+'.lp')
        data = path.read_bytes()
        version, count = struct.unpack_from('<II', data)
        if version != 0x10003 or count != expected_count or len(data) != 8+24*count:
            raise ValueError(f'Unsupported {track_name} LP format: {path}')
        values = [row[2] for row in struct.iter_unpack('<6f', data[8:])]
        if not all(map(math.isfinite, values)):
            raise ValueError(f'Nonfinite lateral position: {path}')
        laterals[name] = values
        sources[name] = {'file': path.name, 'sha256': sha(path), 'samples': count}
    if any(lo > hi for lo, hi in zip(laterals['minrace'], laterals['maxrace'])):
        raise ValueError(f'{track_name} MINRACE/MAXRACE corridor is inverted')
    source = {'schema_version': 1, 'units': 'metres', 'spacing_m': spacing,
              'reference_length_m': length, 'ptf_sha256': pit['ptf_sha256'],
              'laterals': laterals, 'sources': sources}
    return source


def line_at(values, position, length, spacing):
    position %= length
    index = min(int(position/spacing), len(values)-1)
    end = length if index == len(values)-1 else (index+1)*spacing
    blend = (position-index*spacing)/(end-index*spacing)
    return values[index]+(values[(index+1)%len(values)]-values[index])*blend


def build(package, track_name, archive, reference_lateral, corners, lp_dir=None, *,
          driver_pace_spread=0.45, inside_lane_width_m=0.0, outside_lane_width_m=0.0,
          max_speed_mps=MAX_SPEED_MPS, lateral_acceleration_mps2=LATERAL_ACCELERATION_MPS2):
    def read(name):
        return json.loads((package/name).read_text(encoding='utf-8'))

    def write(name, data):
        (package/name).write_text(json.dumps(data, separators=(',', ':'))+'\n', encoding='utf-8')

    pit = read('pit_source.json')
    source = import_lines(lp_dir, pit, archive, track_name) if lp_dir else read('ai/nr2003_lines.json')
    if lp_dir:
        write('ai/nr2003_lines.json', source)
    if source['ptf_sha256'] != pit['ptf_sha256']:
        raise ValueError(f'Cached {track_name} lines belong to a different NR2003 layout')

    manifest = read('manifest.json')
    outer = manifest['road_outer_lateral_m']
    inner = manifest['road_inner_lateral_m']
    road = Road(package, outer, inner)
    count = math.ceil(road.lap/2)
    stations = [road.lap*i/count for i in range(count)]
    safe_outer, safe_inner = outer+ROAD_CLEARANCE_M, inner-ROAD_CLEARANCE_M
    nr_length = source['reference_length_m']
    weights = [(offset, 1+math.cos(math.pi*offset/28)) for offset in range(-28, 29, 2)]
    weight_sum = sum(weight for _, weight in weights)
    sample_windows = [
        [((station+offset)*nr_length/road.lap, weight) for offset, weight in weights]
        for station in stations
    ]
    if callable(reference_lateral):
        datum = [sum(weight*reference_lateral(position) for position, weight in window)/weight_sum
                 for window in sample_windows]
    else:
        datum = [reference_lateral]*count

    def mapped_line(name):
        values = source['laterals'][name]
        result = []
        for window, offset in zip(sample_windows, datum):
            lateral = sum(weight*line_at(values, position, nr_length, source['spacing_m'])
                          for position, weight in window)/weight_sum - offset
            result.append(max(safe_outer, min(safe_inner, lateral)))
        return result

    def closed_path(laterals):
        points = [road.point(s, d) for s, d in zip(stations, laterals)]
        return points+[points[0]]

    outside = mapped_line('minrace')
    inside = mapped_line('maxrace')
    # Keep both imported limits wherever they leave room for two AI lanes.
    # Widen only pinches that are too narrow for the shared corridor loader.
    for i, (lo, hi) in enumerate(zip(outside, inside)):
        if hi-lo < MINIMUM_GROOVE_WIDTH_M:
            centre = (lo+hi)/2
            outside[i] = max(safe_outer, min(safe_inner-MINIMUM_GROOVE_WIDTH_M,
                                            centre-MINIMUM_GROOVE_WIDTH_M/2))
            inside[i] = outside[i]+MINIMUM_GROOVE_WIDTH_M
    groove = [max(lo, min(hi, d)) for lo, hi, d in zip(outside, inside, mapped_line('race'))]
    if outside_lane_width_m > 0:
        # Keep the imported turn-in and apex locations, but compress the
        # lateral sweep into the space left between two passing grooves.
        width = safe_inner-safe_outer
        available = width-inside_lane_width_m-outside_lane_width_m
        if available <= 0 or min(inside_lane_width_m, outside_lane_width_m) < PASS_SEPARATION_M:
            raise ValueError(f'{track_name} cannot fit three separate grooves')
        groove = [safe_outer+outside_lane_width_m+(d-safe_outer)*available/width for d in groove]
        inside = [d+inside_lane_width_m for d in groove]
        outside = [d-outside_lane_width_m for d in groove]
    elif inside_lane_width_m > 0:
        # Where RACE touches MAXRACE, leave space to carry an inside move
        # through the apex. Smooth only the displacement across an 80 m
        # radius, wrapping at the finish line. Keep both imported limits.
        shift = [max(0, d-limit+inside_lane_width_m) for d, limit in zip(groove, inside)]
        radius = max(1, round(80*count/road.lap))
        kernel = [(j, 1+math.cos(math.pi*j/radius)) for j in range(-radius, radius+1)]
        total = sum(w for _, w in kernel)
        for i, d in enumerate(groove):
            displacement = sum(w*shift[(i+j)%count] for j, w in kernel)/total
            groove[i] = max(outside[i], d-displacement)
    race = closed_path(groove)
    corridor = {'schema_version': 1, 'units': 'metres', 'physical_corridor_width': True,
                'minimum_passing_separation_m': PASS_SEPARATION_M, 'reference_points': race,
                'outer': closed_path([safe_outer]*count), 'inner': closed_path([safe_inner]*count),
                'outside': closed_path(outside), 'inside': closed_path(inside)}
    for side, target in [('inside', inside_lane_width_m), ('outside', outside_lane_width_m)]:
        if target > 0 and any(math.hypot(a[0]-b[0], a[2]-b[2]) < PASS_SEPARATION_M
                              for a, b in zip(race, corridor[side])):
            raise ValueError(f'{track_name} {side} lane pinches below {PASS_SEPARATION_M} m')
    if outside_lane_width_m > 0:
        corridor['continuous_outside_lane'] = True
    lengths = [math.dist(a, b) for a, b in zip(race, race[1:])]

    def speed_for_path(points, laterals, limits):
        loop = points[:-1]
        return envelope([
            min(limits[i], math.sqrt((lateral_acceleration_mps2+9.81*math.sin(road.bank(s, laterals[i]))) /
                                     max(0.00001, curvature(loop, i))))
            for i, s in enumerate(stations)
        ], lengths, braking=10, acceleration=4)

    speeds = speed_for_path(race, groove, [max_speed_mps]*count)
    lane_speeds = {'inside': speed_for_path(corridor['inside'], inside, speeds),
                   'outside': speed_for_path(corridor['outside'], outside, speeds)}
    tactical = envelope([min(values) for values in zip(speeds, *lane_speeds.values())], lengths)
    lap_s = sum(2*d/(speeds[i]+speeds[(i+1)%count]) for i, d in enumerate(lengths))
    profile = {'schema_version': 1, 'method': 'ICR2', 'units': 'metres, seconds',
               'reference_points': race, 'speed_mps': speeds, 'tactical_speed_mps': tactical,
               'lane_speed_mps': lane_speeds, 'reference_lap_s': lap_s,
               'roster_reference_lap_s': 21.097133, 'driver_pace_spread': driver_pace_spread,
               'driver_speed_weighting': 'profile_range',
               'pace_status': 'provisional_geometry_envelope',
               'source': f'NR2003 {track_name} RACE/MINRACE/MAXRACE laterals on the retained ICR2 road. '
                         'Initial open-wheel speed envelope from current curvature and banking.',
               'geometry_sha256': sha(package/'banking.json')}
    regions = []
    for name, entry, exit_ in corners:
        i, j = (round(s/road.lap*count) for s in (entry, exit_))
        regions.append({'id': name, 'entry_index': i, 'exit_index': j,
                        'entry_point': race[i], 'exit_point': race[j]})

    write('ai/race_line.json', {'schema_version': 1, 'units': 'metres', 'points': race})
    write('ai/racing_corridor.json', corridor)
    write('ai/race.lp.json', profile)
    write('ai/corner_regions.json', {'schema_version': 1, 'units': 'metres',
                                    'reference_point_count': count, 'regions': regions})
    for name in ('profiles.json', 'racecraft.json'):
        if not (package/'ai'/name).exists():
            defaults = package.parent/'pikes_peak/ai'/name
            write('ai/'+name, json.loads(defaults.read_text(encoding='utf-8')))
    if not (package/'ai/pit_out.lp.json').exists():
        write('ai/pit_out.lp.json', {'schema_version': 1, 'departure_kph': 30,
                                    'cruise_kph': 150, 'merge_acceleration_m': 160})

    session = read('session.json')
    session['pit_lane'].update({'stall_turn_in_m': 8, 'departure_distance_m': 8,
                                'merge_gate_before_path_end_m': 160, 'merge_inside_groove': True})
    session['race']['grid'].update({'follow_reference_path': True, 'reference_distance_m': 150,
                                   'row_spacing_m': 12})
    write('session.json', session)
    manifest.update({'supported_session_modes': ['private_testing', 'practice', 'qualifying', 'race'],
                     'limit_roster_to_pit_boxes': True,
                     'description': f'ICR2-derived {track_name} with NR2003 racing lines and 43 pit stalls. '
                                    'Initial open-wheel AI pace is provisional.'})
    write('manifest.json', manifest)
    provenance = read('source.json')
    provenance['ai_geometry'] = {'source': 'ai/nr2003_lines.json',
                                 'sha256': sha(package/'ai/nr2003_lines.json'),
                                 'mapping': 'Normalized lap stations and the shared NR2003 pit road datum; '
                                            'smoothed laterals with 1.7 m car-body clearance.',
                                 'pace_status': profile['pace_status']}
    if inside_lane_width_m > 0:
        provenance['ai_geometry']['inside_lane_target_m'] = inside_lane_width_m
    if outside_lane_width_m > 0:
        provenance['ai_geometry']['outside_lane_target_m'] = outside_lane_width_m
        provenance['ai_geometry']['mapping'] += ' Racing line compressed between two parallel passing grooves.'
    write('source.json', provenance)
    print(f'{track_name} AI: {count} stations, {min(speeds)*3.6:.1f}â€“{max(speeds)*3.6:.1f} km/h, '
          f'{lap_s:.3f} s reference lap')

