"""Prepare Phoenix's 28 straight pit boxes, markings and clear traffic route.

Called by phoenix_pit_out after its road/exit geometry is built. No AI is enabled.
"""
import bisect
import json
import math

STALL_COUNT = 28
STALL_SPACING = 10.5
LAST_STATION = -110.0
FIRST_STATION = LAST_STATION+(STALL_COUNT-1)*STALL_SPACING
MARK_HALF_LENGTH = (STALL_SPACING-.5)/2


def apply(package):
    def read(name):
        return json.loads((package/name).read_text())

    def write(name, data):
        (package/name).write_text(json.dumps(data,separators=(',',':'))+'\n')

    geometry, reference, session = [read(name) for name in
                                    ['geometry.json','ai/reference_paths.json','session.json']]
    samples = read('banking.json')['samples']
    lap = reference['reference_length_m']
    stations = [p['distance_m'] for p in samples]+[lap]
    road = next(s['rows'] for s in geometry['strips'] if s['name']=='RacingSurface')
    pits = next(s['rows'] for s in geometry['strips'] if s['name']=='PitRoad')

    def smooth(t):
        t = max(0.,min(1.,t))
        return t*t*t*(10+t*(-15+6*t))

    def plan(s,d):
        s %= lap
        i = min(bisect.bisect_right(stations,s)-1,len(road)-2)
        t = (s-stations[i])/(stations[i+1]-stations[i])
        row = [[a+(b-a)*t for a,b in zip(p,q)] for p,q in zip(road[i],road[i+1])]
        dx,dz = row[-1][0]-row[0][0],row[-1][2]-row[0][2]
        w = math.hypot(dx,dz)
        return [row[-1][0]+dx*d/w,row[-1][1],row[-1][2]+dz*d/w]

    def surface(s,d,lift=0):
        p = plan(s,d)
        # Match the actual collision triangles, including the source/frontstraight
        # height transition. A source lateral clamp is not sufficient here.
        for row,nxt in zip(pits,pits[1:]):
            if not min(row[0][0],row[-1][0],nxt[0][0],nxt[-1][0])-.01 <= p[0] <= max(row[0][0],row[-1][0],nxt[0][0],nxt[-1][0])+.01:
                continue
            for j in range(len(row)-1):
                for a,b,c in [(row[j],nxt[j+1],nxt[j]),(row[j],row[j+1],nxt[j+1])]:
                    ux,uz,vx,vz = b[0]-a[0],b[2]-a[2],c[0]-a[0],c[2]-a[2]
                    den = ux*vz-uz*vx
                    if abs(den)<1e-10: continue
                    qx,qz = p[0]-a[0],p[2]-a[2]
                    u,v = (qx*vz-qz*vx)/den,(ux*qz-uz*qx)/den
                    if min(u,v,1-u-v)>=-1e-5:
                        return [round(p[0],5),round(a[1]+u*(b[1]-a[1])+v*(c[1]-a[1])+lift,5),round(p[2],5)]
        raise ValueError(f'Phoenix pit point outside pavement: {s}, {d}')

    def pose(s,d):
        a,b = plan(s-.2,d),plan(s+.2,d)
        return dict(position=surface(s,d,.025),heading_deg=math.degrees(math.atan2(-(b[0]-a[0]),-(b[2]-a[2]))))

    boxes = [dict(id='player_pit_01' if i==0 else f'pit_{i+1:02d}',
                  station_m=round(FIRST_STATION-i*STALL_SPACING,5),
                  **pose(FIRST_STATION-i*STALL_SPACING,19.)) for i in range(STALL_COUNT)]
    session['pit_boxes'] = boxes
    session['pace_car_box'] = dict(id='pace_car_pit',**pose(-140.,17.))
    zone_s = [float(s) for s in range(-170,221,2)]
    def polygon(ss,outer,inner):
        return [[p[0],p[2]] for p in [plan(s,outer) for s in ss]+[plan(s,inner) for s in reversed(ss)]]
    # Follow the slight bend at the exit end instead of cutting across it with
    # a rectangle. Include the longer box markings in the stall-service area.
    area_start = LAST_STATION-MARK_HALF_LENGTH-.75
    area_end = FIRST_STATION+MARK_HALF_LENGTH+.75
    area_stations = [area_start]+list(range(math.ceil(area_start),math.floor(area_end)+1,2))+[area_end]
    session['pit_lane']['pit_box_area_xz'] = polygon(area_stations,15.8,22.5)
    session['pit_speed_zone']['polygon_xz'] = polygon(zone_s,.8,23.)

    def traffic(s):
        if s<0:
            # Retain a gentle approach from the original pit-entry centre.
            original = 2.+15.*smooth((s+202.75)/80.)
            blend = smooth((s+180.)/70.)
            return original*(1-blend)+10.5*blend
        if s<300:
            return 10.5+2.8*smooth((s-160.)/140.)
        fade = smooth((s-430.)/270.)
        return 13.3*(1-fade)-3.*fade

    # Reshape only the driving line within existing pavement; keep the approach
    # before -170 m and the exit after 300 m supplied by the exit builder.
    before = [p for p in reference['pit_path'] if p[0]<plan(-170.,0)[0] and p[2]>100]
    after_index = min(range(len(reference['pit_path'])),key=lambda i:sum((reference['pit_path'][i][k]-plan(300,13.3)[k])**2 for k in (0,2)))
    route = [surface(s,traffic(s),.008) for s in range(-170,301,2)]
    reference['pit_path'] = before+route+reference['pit_path'][after_index+1:]
    session['pit_speed_zone']['exit_pose'] = pose(220.,traffic(220.))
    session['pit_speed_zone']['exit_line_x'] = session['pit_speed_zone']['exit_pose']['position'][0]

    geometry['strips'] = [s for s in geometry['strips'] if not s['name'].startswith('PitBoxMark') and s['name']!='PitGuide']
    guide_rows = []
    for i,p in enumerate(reference['pit_path']):
        a,b = reference['pit_path'][max(0,i-1)],reference['pit_path'][min(len(reference['pit_path'])-1,i+1)]
        dx,dz = b[0]-a[0],b[2]-a[2]
        w = math.hypot(dx,dz)
        guide_rows.append([[p[0]+sign*(-dz/w)*.07,p[1]+.022,p[2]+sign*(dx/w)*.07] for sign in [-1,1]])
    geometry['strips'].append(dict(name='PitGuide',rows=guide_rows,colour='#ddbd57',collision=False))
    for i,box in enumerate(boxes):
        s = box['station_m']
        for side,at in [('Front',s+MARK_HALF_LENGTH),('Rear',s-MARK_HALF_LENGTH)]:
            rows = [[surface(x,d,.03) for d in [16.5,22.]] for x in [at-.06,at+.06]]
            geometry['strips'].append(dict(name=f'PitBoxMark{i+1:02d}{side}',rows=rows,colour='#eee6cd',collision=False))
    geometry['pit_focus'] = boxes[0]['position']
    geometry['pit_stalls'] = dict(count=STALL_COUNT,spacing_m=STALL_SPACING,first_station_m=FIRST_STATION,last_station_m=LAST_STATION,car_lateral_m=19.,rear_wall_lateral_m=23.)
    manifest = read('manifest.json')
    manifest['pit_boxes'] = STALL_COUNT
    write('manifest.json',manifest)
    write('geometry.json',geometry)
    write('session.json',session)
    write('ai/reference_paths.json',reference)
