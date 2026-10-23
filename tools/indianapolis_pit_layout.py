"""Apply 33 Indianapolis race stalls plus a separate pace-car bay to built data."""
import json
import math
from pathlib import Path

LAP = 4023.36
COUNT = 33
LENGTH = 14.3
FIRST = LAP+105-(COUNT-1)*LENGTH
PACE = FIRST+COUNT*LENGTH
ENTRY_BEFORE_WALL = 6.0


def apply(geometry, session, manifest):
    road = next(s['rows'] for s in geometry['strips'] if s['name'] == 'PitRoad')
    start, end = 3410.0, LAP+1550.0

    def point(s, lateral, height=0.0):
        at = (s-start)/(end-start)*(len(road)-1)
        i = min(int(at),len(road)-2)
        f = at-i
        across = (lateral+5)/17
        points = [[a+(b-a)*across for a,b in zip(*row)] for row in road[i:i+2]]
        p = [round(a+(b-a)*f,5) for a,b in zip(*points)]
        p[1] = height
        return p

    def pose(s, identifier):
        a,b = point(s-.25,8),point(s+.25,8)
        return dict(id=identifier,position=point(s,8,.025),
                    heading_deg=math.degrees(math.atan2(-(b[0]-a[0]),-(b[2]-a[2]))))

    def polygon(a,b):
        n = math.ceil((b-a)/3)
        samples = [a+(b-a)*i/n for i in range(n+1)]
        return [[p[0],p[2]] for p in [point(s,-5) for s in samples]+[point(s,12) for s in reversed(samples)]]

    # Project the actual wall nose onto the uniformly sampled pit road. Keep
    # paint and enforcement tied to the shortened wall when it is rebuilt.
    wall = next(s['rows'] for s in geometry['strips'] if s['name'] == 'PitWall')
    nose = wall[0][0]
    best = (float('inf'), 0.0)
    for i,(a,b) in enumerate(zip(road,road[1:])):
        a,b = a[0],b[0]
        dx,dz = b[0]-a[0],b[2]-a[2]
        fraction = max(0.,min(1.,((nose[0]-a[0])*dx+(nose[2]-a[2])*dz)/(dx*dx+dz*dz)))
        distance = (nose[0]-a[0]-fraction*dx)**2+(nose[2]-a[2]-fraction*dz)**2
        best = min(best,(distance,i+fraction))
    wall_s = start+best[1]*(end-start)/(len(road)-1)
    entry_s = wall_s-ENTRY_BEFORE_WALL

    session['pit_boxes'] = [pose(FIRST+i*LENGTH,'player_pit_01' if i == 0 else 'ai_pit_%02d'%(i+1)) for i in range(COUNT)]
    session['pace_car_box'] = pose(PACE,'pace_car_pit')
    session['pit_lane']['pit_box_area_xz'] = polygon(FIRST-LENGTH/2-15,PACE+LENGTH/2+15)
    session['pit_lane']['stall_length_m'] = LENGTH
    session['pit_lane']['stall_width_m'] = 6.0
    session['pit_speed_zone']['polygon_xz'] = polygon(entry_s,LAP+210)
    session['pit_speed_zone']['entry_pose'] = dict(position=point(entry_s,0,.025),
                                                  heading_deg=pose(entry_s,'')['heading_deg'])
    session['pit_speed_zone']['entry_before_wall_m'] = ENTRY_BEFORE_WALL
    manifest['pit_boxes'] = COUNT
    manifest['pit_box_length_m'] = LENGTH
    manifest['pit_box_width_m'] = 6.0
    geometry['strips'] = [s for s in geometry['strips'] if s['name'] not in ('PitBoxMark','PitBoxSide','PitSpeedEntryLine')]
    # The old long wall's pale footing otherwise reads as a broad white line
    # all the way down the approach. Retain the supporting pavement skin.
    next(s for s in geometry['strips'] if s['name'] == 'PitDividerBase')['colour'] = '#4b4c4b'
    geometry['strips'].append(dict(name='PitSpeedEntryLine',colour='#e9e4d5',collision=False,
        rows=[[point(s,d,.04) for d in (-5,12)] for s in (entry_s-.15,entry_s+.15)]))
    # Shared boundary lines enclose all 33 race bays and the pace-car bay.
    for i in range(COUNT+2):
        s = FIRST-LENGTH/2+i*LENGTH
        geometry['strips'].append(dict(name='PitBoxMark',colour='#d7b344',collision=False,
            rows=[[point(t,d,.04) for d in (5,11)] for t in (s-.075,s+.075)]))
    for d in (5,11):
        geometry['strips'].append(dict(name='PitBoxSide',colour='#d7b344',collision=False,
            rows=[[point(s,l,.04) for l in (d-.075,d+.075)]
                  for s in (FIRST-LENGTH/2,PACE+LENGTH/2)]))


def update_package(package):
    names = ('geometry.json','session.json','manifest.json')
    data = [json.loads((package/name).read_text()) for name in names]
    apply(*data)
    for name,value in zip(names,data):
        (package/name).write_text(json.dumps(value,separators=(',',':'))+'\n')


if __name__ == '__main__':
    update_package(Path(__file__).resolve().parents[1]/'content/tracks/indianapolis')
    print('Indianapolis: 33 race stalls at 14.3 m, separate pace bay, matched markings/service/speed zones')
