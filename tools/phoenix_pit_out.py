"""Author the approximate 2001 Phoenix pit exit using imported cross-sections.

Run after build_phoenix.py, or directly against the existing package. Racing
surface, pit stalls and speed-limit zone remain unchanged.
"""
import bisect
import json
import math
from pathlib import Path

# Keep aligned with scenery.gd PIT_WALL_END: pavement up to the wall nose.
PIT_WALL_END = 190.


def smooth(t):
    t = max(0., min(1., t))
    return t*t*t*(10+t*(-15+6*t))


def apply(package):
    path = package/'geometry.json'
    geometry = json.loads(path.read_text())
    geometry['strips'] = [s for s in geometry['strips'] if not s['name'].startswith('PitOut')]
    reference_path = package/'ai/reference_paths.json'
    reference = json.loads(reference_path.read_text())
    banking = json.loads((package/'banking.json').read_text())['samples']
    lap = reference['reference_length_m']
    stations = [b['distance_m'] for b in banking]+[lap]
    strips = {s['name']: s for s in geometry['strips']}
    road = strips['RacingSurface']['rows']
    original_apron = strips['Apron']['rows']
    restore = geometry.setdefault('pit_out_apron_restore', {
        str(i): row for i,row in enumerate(original_apron) if 720 < stations[i] < 800})

    def resample(row, count):
        result = []
        for j in range(count):
            u = j*(len(row)-1)/(count-1)
            i = min(int(u), len(row)-2)
            result.append([a+(b-a)*(u-i) for a,b in zip(row[i],row[i+1])])
        return result

    def cross(s):
        s %= lap
        i = min(bisect.bisect_right(stations, s)-1, len(road)-2)
        t = (s-stations[i])/(stations[i+1]-stations[i])
        return [[a+(b-a)*t for a,b in zip(p,q)] for p,q in zip(road[i], road[i+1])]

    def width(s):
        return 5.-1.7*smooth(s/100.)*(1.-smooth((s-620.)/100.))

    def point(s, d, lift=0.):
        row = cross(s)
        edge = row[-1]
        w = math.hypot(edge[0]-row[0][0], edge[2]-row[0][2])
        dx, dz = (edge[0]-row[0][0])/w, (edge[2]-row[0][2])/w
        slope = (row[-2][1]-edge[1])/(w/8.)
        apron = width(s)
        # Match road tangent, then flatten continuously at the grass edge.
        y = edge[1]-slope*d*(1.-max(0., d)/apron)**2 if d < apron else edge[1]
        if d < 0.: y = edge[1]-slope*d
        return [round(edge[0]+dx*d,5), round(y+lift,5), round(edge[2]+dz*d,5)]

    def station(p):
        i = min(range(len(banking)), key=lambda j: (banking[j]['inner'][0]-p[0])**2+(banking[j]['inner'][2]-p[2])**2)
        s = stations[i]
        return s-lap if s > lap/2 else s

    # Preserve the full pit-entry/frontstraight portion and its original heights.
    pit = strips['PitRoad']
    pit['rows'] = [resample(row,7) for row in pit['rows'] if station(row[0]) < -1.]
    guide = strips['PitGuide']
    guide['rows'] = [row for row in guide['rows'] if station(row[0]) < -1.]
    prefix = [p for p in reference['pit_path'] if station(p) < -1.]
    strips['Apron']['rows'] = [
        [point(s, width(s)*j/24.) for j in range(25)] if 0 <= s <= 720 else resample(original_apron[i],25)
        for i,s in enumerate(stations)]
    # Ease back to the source apron after the merge instead of a height step.
    for key, baseline in restore.items():
        i = int(key)
        s = stations[i]
        blend = smooth((s-720.)/80.)
        strips['Apron']['rows'][i] = [
            [a+(b-a)*blend for a,b in zip(point(s,5.*j/24.), old)]
            for j,old in enumerate(resample(baseline,25))]
    ribbons = {}
    for name, colour, collision in [('PitOutGrass','#52663a',True),
            ('PitOutPaved','#535451',True),
            ('PitOutInfieldGrass','#52663a',True),
            ('PitOutOuterLine','#e5dfbd',False), ('PitOutInnerLine','#e5dfbd',False)]:
        ribbons[name] = dict(name=name,colour=colour,collision=collision,rows=[])
    wall_boundary = [row[-1] for row in pit['rows']]
    for s in range(0, 701, 2):
        fade = 1.-smooth((s-430.)/270.)
        grass = 5.*smooth(s/100.)*(1.-smooth((s-370.)/90.))
        outer = width(s)+grass
        original_inner = width(s)+(23.-5.-3.0*smooth(s/100.))*fade
        inner = 23.*(1.-smooth((s-190.)/140.))+original_inner*smooth((s-190.)/140.)
        # Shared boundaries: grass, lane and infield never overlap.
        pit['rows'].append([point(s,outer+(inner-outer)*j/6.) for j in range(7)])
        if s <= 460:
            if s <= PIT_WALL_END:
                ribbons['PitOutPaved']['rows'].append([point(s,width(s)),point(s,outer)])
            if s >= PIT_WALL_END:
                ribbons['PitOutGrass']['rows'].append([point(s,width(s)),point(s,outer)])
        wall = inner if s <= 330 else 18.3+(width(s)+13.-18.3)*smooth((s-430.)/270.)
        wall = max(inner, wall)
        wall_boundary.append(point(s,wall))
        if s >= 430:
            ribbons['PitOutInfieldGrass']['rows'].append([point(s,inner),point(s,wall)])
        for name,d in [('PitOutOuterLine',outer),('PitOutInnerLine',inner)]:
            ribbons[name]['rows'].append([point(s,d-.06,.025),point(s,d+.06,.025)])
        center = 17.*(1.-smooth(s/100.))+13.3*smooth(s/100.)
        center = center*(1.-smooth((s-430.)/270.))-3.*smooth((s-430.)/270.)
        prefix.append(point(s,center,.008))
        # Centre guide follows the actual merge onto the apron and race surface.
        guide['rows'].append([point(s,center-.07,.03),point(s,center+.07,.03)])
    reference['pit_path'] = prefix
    geometry['pit_inner_boundary'] = wall_boundary
    geometry['strips'].extend(ribbons.values())
    geometry['pit_out_2001'] = dict(apron_width_m=3.3, grass_width_m=5., lane_width_m=10.,
        merge_start_m=430., merge_end_m=700., separator_start_m=PIT_WALL_END, separator_end_m=460., apron_transition='cubic tangent blend',
        reference='User supplied 2001 race screenshot; dimensions approximate')
    path.write_text(json.dumps(geometry,separators=(',',':'))+'\n')
    reference_path.write_text(json.dumps(reference,separators=(',',':'))+'\n')
    from phoenix_pit_stalls import apply as add_stalls
    add_stalls(package)


if __name__ == '__main__':
    apply(Path(__file__).resolve().parents[1]/'content/tracks/phoenix')
    print('Phoenix 2001 pit exit and rounded apron applied')
