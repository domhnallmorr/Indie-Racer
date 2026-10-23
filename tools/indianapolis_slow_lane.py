"""Author the north-end grass verge, slow lane and matching inner barrier.

Works on existing road cross-sections so rebuilding scenery never changes the
racing surface, banking, AI paths or session settings. Dimensions are approximate.
"""
import json
import math
from pathlib import Path

LAP = 4023.36
APRON = 3.6576
WALL_OFFSET = 21.5  # From the inner racing edge; matches the pit infield wall.
LANE_WIDTH = 8.0
NAMES = {'NorthGrassVerge', 'NorthSlowLane', 'NorthLaneInfield',
         'NorthSlowLaneOuterLine', 'NorthSlowLaneInnerLine'}


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t*t*t*(t*(t*6-15)+10)


def apply(geometry, turns):
    strips = geometry['strips']
    road = next(s['rows'] for s in strips if s['name'] == 'RacingSurface')
    step = LAP/(len(road)-1)
    start = turns[2][0]-220.0
    end = 3290.0  # Existing PitEntryApproach starts here.

    def point(s, offset, lift=0.0):
        index = min(int(s/step), len(road)-2)
        fraction = s/step-index
        points = []
        for row in road[index:index+2]:
            edge = row[-1]
            length = math.hypot(edge[0]-row[0][0], edge[2]-row[0][2])
            points.append([edge[0]+offset*(edge[0]-row[0][0])/length,
                           lift, edge[2]+offset*(edge[2]-row[0][2])/length])
        return [round(a+(b-a)*fraction, 5) for a,b in zip(*points)]

    def bounds(s):
        entry = smooth((s-start)/160.0)
        exit_blend = smooth((s-(end-100.0))/100.0)
        inner = APRON+(WALL_OFFSET-APRON)*entry
        outer = APRON+(WALL_OFFSET-LANE_WIDTH-APRON)*entry*(1-exit_blend)
        return outer, inner

    # Use the same samples as the apron, with exact endpoints for the joins.
    samples = [start]+[i*step for i in range(len(road)) if start < i*step < end]+[end]
    geometry['strips'] = [s for s in strips if s['name'] not in NAMES]

    def ribbon(name, offsets, colour, collision=True, lift=0.0):
        geometry['strips'].append(dict(name=name, colour=colour, collision=collision,
            rows=[[point(s,d,lift) for d in offsets(s)] for s in samples]))

    ribbon('NorthGrassVerge', lambda s: (APRON,bounds(s)[0]), '#50643a')
    ribbon('NorthSlowLane', bounds, '#4b4c4b')
    ribbon('NorthLaneInfield', lambda s: (bounds(s)[1],WALL_OFFSET), '#50643a')
    for name, side in [('NorthSlowLaneOuterLine',0), ('NorthSlowLaneInnerLine',1)]:
        ribbon(name, lambda s,side=side: (
            bounds(s)[side], bounds(s)[side]+(.12 if side == 0 else -.12)
            *smooth((s-start)/160.0)), '#e9e4d5', False, .018)

    wall = next(s for s in strips if s['name'] == 'InnerWall')
    # Retain the existing south-end geometry. Extend the infield alignment
    # through the north turns and the full pit-entry transition to pit road.
    for i in range(len(road)):
        s = i*step
        if start <= s <= 3410.0:
            a,b = point(s,WALL_OFFSET),point(s,WALL_OFFSET+.55)
            wall['rows'][i+1] = [a,b,[b[0],1.05,b[2]],[a[0],1.05,a[2]],a]
    geometry['north_slow_lane'] = dict(start_m=start, end_m=end,
        lane_width_m=LANE_WIDTH, grass_verge_width_m=WALL_OFFSET-LANE_WIDTH-APRON,
        wall_offset_from_racing_edge_m=WALL_OFFSET, entry_taper_m=160.0,
        pit_entry_blend_m=100.0, reference='User-supplied Google Maps screenshot; approximate dimensions')
    return geometry


if __name__ == '__main__':
    package = Path(__file__).resolve().parents[1]/'content/tracks/indianapolis'
    path = package/'geometry.json'
    geometry = json.loads(path.read_text())
    turns = json.loads((package/'ai/reference_paths.json').read_text())['bank_turn_sections']
    path.write_text(json.dumps(apply(geometry,turns),separators=(',',':'))+'\n')
    print('Updated Indianapolis north slow lane and inner wall')
