"""Apply the approximate 2001 pit-out surfaces and a rounded apron crossfall.

Uses existing cross-sections; leaves racing geometry, AI paths and stalls intact.
Can be reapplied to a built package without the original ICR2 source files.
"""
import json
import math
from pathlib import Path

LAP = 4023.36
APRON = 3.6576
LINE_SHIFT = .6


def smooth(t):
    t = max(0., min(1., t))
    return t*t*t*(t*(t*6-15)+10)


def apply(geometry, turns):
    strips = geometry['strips']
    road = next(s['rows'] for s in strips if s['name'] == 'RacingSurface')
    apron = next(s for s in strips if s['name'] == 'Apron')
    line = next(s for s in strips if s['name'] == 'TrackInnerEdge')
    apron['rows'], line['rows'] = [], []
    for row in road:
        edge = row[-1]
        width = math.hypot(edge[0]-row[0][0], edge[2]-row[0][2])
        dx, dz = (edge[0]-row[0][0])/width, (edge[2]-row[0][2])/width
        slope = (row[0][1]-edge[1])/width

        def point(d, y):
            return [round(edge[0]+d*dx, 5), round(y, 5), round(edge[2]+d*dz, 5)]

        # Cubic matches the banking tangent at the road and the level tangent
        # at the infield edge. Maximum dip is only 8.9 cm at full banking.
        apron['rows'].append([point(d, edge[1]-slope*d*(1-d/APRON)**2)
                              for d in [APRON*j/24 for j in range(25)]])
        line['rows'].append([point(d, edge[1]-slope*d+.025)
                             for d in (-LINE_SHIFT-.08, -LINE_SHIFT+.08)])

    start = turns[0][0]-25.
    end = turns[1][1]+150.
    t2_grass = (turns[1][0]+turns[1][1])/2-45.
    pit = next(s for s in strips if s['name'] == 'PitRoad')
    # PitRoad retains its original uniform sampling for the pit-layout tool.
    samples = [3410.+(LAP+1550.-3410.)*i/(len(pit['rows'])-1)
               for i in range(len(pit['rows']))]
    step = LAP/(len(road)-1)

    def point(s, d, lift=0.):
        u = (s % LAP)/step
        index = min(int(u), len(road)-2)
        f = u-index
        points = []
        for row in road[index:index+2]:
            edge = row[-1]
            length = math.hypot(edge[0]-row[0][0], edge[2]-row[0][2])
            points.append([edge[0]+d*(edge[0]-row[0][0])/length,
                           lift, edge[2]+d*(edge[2]-row[0][2])/length])
        return [round(a+(b-a)*f, 5) for a,b in zip(*points)]

    # Reuse original frontstretch points exactly; reconstruct only pit-out.
    original_rows = pit['rows']
    def lane(s):
        u = s-LAP
        blend = smooth((u-start)/70.)*(1-smooth((u-end)/(1550.-end)))
        return 4.5+3.5*blend, 21.5-3.5*blend

    def grass(s):
        u = s-LAP
        t1 = smooth((u-start)/70.)*(1-smooth((u-(turns[0][1]-40.))/40.))
        t2 = smooth((u-t2_grass)/45.)*(1-smooth((u-(end-40.))/40.))
        return max(t1, t2)

    generated = {'PitOutGrass', 'PitOutPavedSeparation', 'PitOutInfieldGrass',
                 'PitOutOuterYellow', 'PitOutInnerYellow', 'PitOutWhiteGuide',
                 'PitOutInfieldAccess', 'PitExitAccess'}
    geometry['strips'] = [s for s in strips if s['name'] not in generated]
    # Build every surface from the same rows so there are no overlapping skins
    # or cracks at the grass/paving boundaries.
    divider = next(s for s in strips if s['name'] == 'PitDividerBase')
    old_divider = divider['rows']
    divider['rows'] = []
    pit['rows'] = []
    ribbons = {}
    for name, colour, collision in [('PitOutGrass', '#50643a', True),
            ('PitOutPavedSeparation', '#555653', True),
            ('PitOutInfieldGrass', '#50643a', True),
            ('PitOutInfieldAccess', '#555653', True),
            ('PitOutOuterYellow', '#d7b344', False),
            ('PitOutInnerYellow', '#d7b344', False)]:
        ribbons[name] = dict(name=name, colour=colour, collision=collision, rows=[])
    for i,s in enumerate(samples):
        if s-LAP <= start:
            pit['rows'].append(original_rows[i])
            divider['rows'].append(old_divider[i])
            # Last unchanged row is the shared start of the new ribbons.
            continue
        outer, inner = lane(s)
        verge = APRON+(outer-APRON)*grass(s)
        pit['rows'].append([point(s,outer), point(s,inner)])
        if not ribbons['PitOutGrass']['rows']:
            previous = samples[i-1]
            for name, offsets in [('PitOutGrass',(APRON,APRON)),
                    ('PitOutPavedSeparation',(APRON,4.5)),
                    ('PitOutInfieldGrass',(21.5,21.5)),
                    ('PitOutInfieldAccess',(21.5,21.5)),
                    ('PitOutOuterYellow',(4.5,4.5)),
                    ('PitOutInnerYellow',(21.5,21.5))]:
                ribbons[name]['rows'].append([point(previous,d,.025 if 'Yellow' in name else 0.) for d in offsets])
        u = s-LAP
        chute = turns[1][0]-turns[0][1]
        access_weight = max(smooth((u-a)/3.)*(1-smooth((u-a-15.)/3.))
                            for a in (turns[0][1]+chute*.2, turns[0][1]+chute*.7))
        infield = inner+(21.5-inner)*(1-access_weight)
        offsets = {'PitOutGrass': (APRON,verge),
                   'PitOutPavedSeparation': (verge,outer),
                   'PitOutInfieldGrass': (inner,infield),
                   'PitOutInfieldAccess': (infield,21.5),
                   'PitOutOuterYellow': (outer,outer+.12),
                   'PitOutInnerYellow': (inner-.12,inner)}
        for name, ds in offsets.items():
            ribbons[name]['rows'].append([point(s,d,.025 if 'Yellow' in name else 0.) for d in ds])
    geometry['strips'].extend(ribbons.values())
    # PavedSeparation now supplies exit access; remove the old overlapping skin.
    guide = next(s for s in strips if s['name'] == 'PitGuide')
    split = next(i for i,s in enumerate(samples) if s-LAP > start)
    guide['rows'] = guide['rows'][:split]
    geometry['strips'].append(dict(name='PitOutWhiteGuide', colour='#e9e4d5', collision=False,
        rows=[[point(s,lane(s)[0]+5.+d,.03) for d in (-.08,.08)]
              for s in samples[split-1:]]))
    geometry['pit_out_2001'] = dict(grass_end_m=end, grass_end_after_turn2_m=150.,
        turn1_grass_start_m=start, turn1_grass_end_m=turns[0][1],
        turn2_grass_start_m=t2_grass, lane_width_m=10.,
        reference='User-supplied 2001 race screenshots; widths and transitions approximate')
    geometry['apron_transition'] = dict(width_m=APRON, cross_section='cubic tangent blend',
                                         inner_white_line_outward_shift_m=LINE_SHIFT)
    return geometry


if __name__ == '__main__':
    package = Path(__file__).resolve().parents[1]/'content/tracks/indianapolis'
    path = package/'geometry.json'
    geometry = json.loads(path.read_text())
    turns = json.loads((package/'ai/reference_paths.json').read_text())['bank_turn_sections']
    path.write_text(json.dumps(apply(geometry, turns), separators=(',',':'))+'\n')
    print('Updated 2001 Indianapolis pit-out and apron transition')
