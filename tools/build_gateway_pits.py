"""Adapt NR2003 Gateway pit geometry to the retained ICR2 racing surface.

Run with --source pointing to the user-supplied gateway_js folder to refresh
pit_source.json; subsequent builds need only that compact numeric source file.
No original textures, objects, opponent speeds or game binaries are imported.
"""
import argparse
import bisect
import configparser
import hashlib
import json
import math
import struct
from pathlib import Path

from nr2003_track import read_ptf

PACKAGE = Path(__file__).resolve().parents[1] / 'content/tracks/gateway'
GAME_INNER = 9.144
REFERENCE_LATERAL = 13.198746681213379-GAME_INNER
PIT_DATUM = .25
HEIGHT_BLEND = 12.0


def smooth(t):
    t = max(0, min(1, t))
    return t*t*t*(t*(t*6-15)+10)


def mix(a, b, t):
    return [x+(y-x)*t for x, y in zip(a, b)]


def samples(a, b, step=2):
    n = math.ceil((b-a)/step)
    return [a+(b-a)*i/n for i in range(n+1)]


def read(name):
    return json.loads((PACKAGE/name).read_text(encoding='utf-8'))


def write(name, data):
    (PACKAGE/name).write_text(json.dumps(data, separators=(',', ':'))+'\n', encoding='utf-8')


def import_source(folder):
    track, ptf_hash = read_ptf(folder/'gateway_js.dat', 'gateway_js.ptf')
    lp = (folder/'pit0.lp').read_bytes()
    version, count = struct.unpack_from('<II',lp)
    if version != 0x10003 or count < 2 or len(lp) != 8+count*24:
        raise ValueError('Unsupported NR2003 PIT0')
    laterals = [row[2] for row in struct.iter_unpack('<6f',lp[8:])]
    if not all(math.isfinite(d) for d in laterals):
        raise ValueError('Non-finite NR2003 PIT0 lateral')
    segments, distance = [], 0.0
    for raw in track['segments']:
        a, b, h, c, d, j = raw['parameters']
        turn = (j-h+math.pi) % math.tau-math.pi
        chord = math.hypot(c-a, d-b)
        length = chord if raw['kind'] == 0 else chord*abs(turn)/(2*math.sin(abs(turn)/2))
        surfaces = []
        for f in raw['f']:
            textures = [x.get('texture', '').lower() for x in
                        (f['appearance'] or {}).get('textures', []) if x]
            surfaces.append({'laterals': list(f['laterals']), 'mode': f['mode'],
                             'surface': f['surface'], 'infield_mask': False,
                             'textured': bool(textures),
                             'grass': any('grass_' in x or 'dirt_' in x for x in textures),
                             'concrete': any('concrete' in x for x in textures),
                             'paint': any('paint' in x for x in textures),
                             'yellow': any('yellow' in x for x in textures),
                             'stall_line': False})
        # Keep the pit perimeter and its first grass fringe, excluding the
        # disconnected paddock/roval paving deeper into the infield. PIT0
        # selects the relevant band; all actual edges remain PTF measurements.
        lateral = laterals[min(count-1,int((distance+length/2)/3))]
        inner = (raw['x'][-2]['values'][0]+raw['x'][-2]['values'][3])/2
        grass = next((i for i,f in enumerate(surfaces)
                      if f['grass'] and sum(f['laterals'])/2 > max(inner,lateral)+1.2),None)
        if grass is None:
            grass = max(i for i,f in enumerate(surfaces) if f['textured'])
        edge = [x+3 for x in surfaces[grass]['laterals']]
        surfaces = surfaces[:grass+1]+[dict(surfaces[grass],laterals=edge,infield_mask=True)]
        walls = [{'laterals': w['laterals'], 'mode': w['mode'],
                  'heights': w['profile'][:2], 'surface': w['surface']}
                 for w in raw['w'] if w['height_mode'] == 1 and min(w['laterals']) > 0
                 and max(w['profile'][:2]) <= 1.5 and max(w['laterals']) <= max(edge)]
        segments.append({'start_m': distance, 'length_m': length, 'kind': raw['kind'],
                         'parameters': raw['parameters'],
                         'cross_sections': [x['values'] for x in raw['x']],
                         'surfaces': surfaces, 'walls': walls})
        distance += length
    lines = {'pit0': laterals}
    if not (3*(count-1) < distance <= 3*count):
        raise ValueError('LP sample count does not match the 3 m PTF lattice')
    ini = configparser.ConfigParser(strict=False)
    ini.read(folder/'track.ini', encoding='latin1')
    lane = ini[next(s for s in ini.sections() if s.strip() == 'pit_lane_0')]
    stalls = [list(map(float, lane[f'stall_{i}'].split(';')[0].split())) for i in range(43)]
    scalar = lambda key: float(lane[key].split(';')[0])
    source = {'schema_version': 1, 'units': 'metres', 'geometry_member': 'gateway_js.ptf',
              'ptf_sha256': ptf_hash, 'reference_length_m': distance, 'segments': segments,
              'lp_spacing_m': 3, 'lp_laterals_m': lines, 'stalls': stalls,
              'pace_stall': list(map(float, lane['stall_pace'].split(';')[0].split())),
              'speed_limit_kph': scalar('speed_limit_MPH')*1.609344,
              'events': {k: scalar(k) for k in ['merge_to_pit_line_dlong', 'merge_to_pit_line_length',
                         'pit_lane_start_dlong', 'pit_lane_end_dlong', 'lane_merge_dlong',
                         'merge_from_pit_line_dlong']},
              'source_sha256': {name: hashlib.sha256((folder/name).read_bytes()).hexdigest()
                                for name in ['gateway_js.dat', 'track.ini', 'pit0.lp']},
              'notes': 'Numeric pit geometry only. PIT0 uses the 3 m lattice, consistent with 689 samples and decoded lap length. Pavement edges come from PTF surface descriptors; LP speeds are excluded.'}
    write('pit_source.json', source)
    return source


class Layout:
    def __init__(self, source, geometry, paths):
        self.source, self.segments = source, source['segments']
        self.nr_length = source['reference_length_m']
        self.lap = paths['reference_length_m']
        self.distances = [s['distance_m'] for s in read('banking.json')['samples']]+[self.lap]
        self.reference = paths['reference_path']
        self.source_road_laterals = read('source.json')['road_laterals_m']
        self.road = next(s['rows'] for s in geometry['strips'] if s['name'] == 'RacingSurface')
        self.starts = [s['start_m'] for s in self.segments]
        # Rigid registration in the game's reflected X/Z plane. No scale fit.
        nr, icr = [], []
        for i in range(1000):
            s = i*self.nr_length/1000
            nr.append(self.native(s, REFERENCE_LATERAL))
            p = self.existing(s, self.reference)
            icr.append([-p[0], p[2]])
        self.nc = [sum(p[k] for p in nr)/len(nr) for k in range(2)]
        self.ic = [sum(p[k] for p in icr)/len(icr) for k in range(2)]
        dot = cross = 0.0
        for n, p in zip(nr, icr):
            x, y = n[0]-self.nc[0], n[1]-self.nc[1]
            a, b = p[0]-self.ic[0], p[1]-self.ic[1]
            dot += x*a+y*b
            cross += x*b-y*a
        self.angle = math.atan2(cross, dot)
        errors = [math.dist(self.aligned(n), p) for n, p in zip(nr, icr)]
        self.fit_rms = math.sqrt(sum(e*e for e in errors)/len(errors))
        self.fit_max = max(errors)

    def section(self, s):
        s %= self.nr_length
        i = max(0, bisect.bisect_right(self.starts, s)-1)
        sec = self.segments[i]
        return sec, (s-sec['start_m'])/sec['length_m']

    def existing(self, s, points):
        s = (s % self.nr_length)*self.lap/self.nr_length
        i = min(len(points)-2, max(0, bisect.bisect_right(self.distances, s)-1))
        t = (s-self.distances[i])/(self.distances[i+1]-self.distances[i])
        return mix(points[i], points[i+1], t)

    def native(self, s, lateral):
        sec, t = self.section(s)
        a, b, h, c, d, j = sec['parameters']
        turn = (j-h+math.pi) % math.tau-math.pi
        heading = h+turn*t
        if sec['kind'] == 0:
            x, y = a+(c-a)*t, b+(d-b)*t
        else:
            radius = math.hypot(c-a, d-b)/(2*math.sin(abs(turn)/2))*(1 if turn >= 0 else -1)
            x = a+radius*(math.sin(heading)-math.sin(h))
            y = b-radius*(math.cos(heading)-math.cos(h))
        return [x-lateral*math.sin(heading), y+lateral*math.cos(heading)]

    def aligned(self, p):
        x, y = p[0]-self.nc[0], p[1]-self.nc[1]
        c, s = math.cos(self.angle), math.sin(self.angle)
        return [x*c-y*s+self.ic[0], x*s+y*c+self.ic[1]]

    def native_height(self, s, d):
        sec, t = self.section(s)
        heights = []
        for a, h0, slope0, b, h1, slope1 in sec['cross_sections']:
            # Longitudinal Hermite, with derivatives at the offset curve.
            length = sec['length_m']
            if sec['kind'] == 1:
                _, _, h, _, _, j = sec['parameters']
                turn = (j-h+math.pi) % math.tau-math.pi
                l0, l1 = length-turn*a, length-turn*b
            else:
                l0 = l1 = length
            height = (2*t**3-3*t*t+1)*h0+(t**3-2*t*t+t)*l0*math.tan(slope0)
            height += (-2*t**3+3*t*t)*h1+(t**3-t*t)*l1*math.tan(slope1)
            heights.append((a+(b-a)*t, height))
        i = min(len(heights)-2, max(0, bisect.bisect_right([x[0] for x in heights], d)-1))
        a, b = heights[i:i+2]
        t = max(0, min(1, (d-a[0])/(b[0]-a[0])))
        return a[1]+(b[1]-a[1])*t

    def inner_edge(self, s):
        sec, t = self.section(s)
        a, _, _, b, _, _ = sec['cross_sections'][-2]
        return a+(b-a)*t

    def point(self, s, d, lift=0):
        # Weld the decoded inner road edge to the retained ICR2 road. Source
        # ovals differ by 54 m per lap; preserve lateral metre widths locally.
        edge = self.inner_edge(s)
        inner = self.existing(s, [row[-1] for row in self.road])
        ref = self.existing(s, self.reference)
        if d <= edge:
            lateral = GAME_INNER+d-edge
            road_laterals = self.source_road_laterals
            i = min(len(self.road)-2, max(0, bisect.bisect_right(self.distances, (s % self.nr_length)*self.lap/self.nr_length)-1))
            at = (s % self.nr_length)*self.lap/self.nr_length
            t = (at-self.distances[i])/(self.distances[i+1]-self.distances[i])
            row = [mix(a,b,t) for a,b in zip(self.road[i],self.road[i+1])]
            j = min(len(row)-2,max(0,bisect.bisect_right(road_laterals,lateral)-1))
            p = mix(row[j],row[j+1],(lateral-road_laterals[j])/(road_laterals[j+1]-road_laterals[j]))
            return [round(p[0],5),round(p[1]+lift,5),round(p[2],5)]
        origin = self.aligned(self.native(s,edge))
        native = self.aligned(self.native(s,d))
        # Fade tangent differences at the join so the first paving band is
        # normal to the actual road edge and cannot overlap the racing mesh.
        width = d-edge
        nx, nz = (inner[0]-ref[0])/GAME_INNER, (inner[2]-ref[2])/GAME_INNER
        amount = smooth(width/6)
        dx = nx*width*(1-amount)-(native[0]-origin[0])*amount
        dz = nz*width*(1-amount)+(native[1]-origin[1])*amount
        blend = smooth(width/HEIGHT_BLEND)
        y = inner[1]*(1-blend)+(PIT_DATUM+self.native_height(s,d))*blend
        return [round(inner[0]+dx,5),round(y+lift,5),round(inner[2]+dz,5)]

    def boundary(self, s, a, b, mode=0):
        sec, t = self.section(s)
        if sec['kind'] == 0 or mode:
            start = self.native(sec['start_m'],a)
            end = self.native(sec['start_m']+sec['length_m']-1e-7,b)
            target = mix(start,end,t)
            origin = self.native(s,0)
            _, _, h, _, _, j = sec['parameters']
            heading = h+((j-h+math.pi)%math.tau-math.pi)*t
            return -(target[0]-origin[0])*math.sin(heading)+(target[1]-origin[1])*math.cos(heading)
        return a+(b-a)*t

    def line(self, s, name='pit0'):
        values = self.source['lp_laterals_m'][name]
        at = (s % self.nr_length)/self.source['lp_spacing_m']
        i = min(len(values)-1,int(at))
        if i == len(values)-1:
            t = (s % self.nr_length-i*3)/(self.nr_length-i*3)
            return values[i]+(values[0]-values[i])*t
        return values[i]+(values[i+1]-values[i])*(at-i)

    def pose(self, s, d, relative_angle=0):
        a, b = self.point(s-.25,d), self.point(s+.25,d)
        dx, dz = b[0]-a[0], b[2]-a[2]
        c, t = math.cos(relative_angle), math.sin(relative_angle)
        dx, dz = c*dx+t*dz, -t*dx+c*dz
        return {'position':self.point(s,d,.025), 'heading_deg':math.degrees(math.atan2(-dx,-dz))}

    def surface_height(self, x, z, s, d):
        # Invert the adapted plan locally for rotated bay-marking corners.
        for _ in range(6):
            p,a,b=self.point(s,d),self.point(s+.1,d),self.point(s,d+.1)
            ax,az=(a[0]-p[0])*10,(a[2]-p[2])*10
            bx,bz=(b[0]-p[0])*10,(b[2]-p[2])*10
            dx,dz=x-p[0],z-p[2];det=ax*bz-az*bx
            s+=(dx*bz-dz*bx)/det;d+=(ax*dz-az*dx)/det
        return self.point(s,d)[1]


def build(source_folder=None):
    source = import_source(source_folder) if source_folder else read('pit_source.json')
    geometry, paths, session = read('geometry.json'), read('ai/reference_paths.json'), read('session.json')
    layout = Layout(source,geometry,paths)
    # Remove only this builder's own outputs and the original placeholder pits.
    geometry['strips'] = [s for s in geometry['strips'] if not s.get('nr2003_pits')
                          and s['name'] not in ['PitRoad','PitGuide','PitBoxMark','Apron']]
    strips = geometry['strips']

    def strip(name, stations, lateral_functions, colour, collision=True, lift=0, drivable=False):
        rows = [[layout.point(s, f(s) if callable(f) else f,lift) for f in lateral_functions] for s in stations]
        strips.append({'name':name,'rows':rows,'colour':colour,'collision':collision,
                       'drivable':drivable,'nr2003_pits':True})
        return rows

    infield = []
    source_seams = [s*layout.nr_length/layout.lap for s in layout.distances]
    for s, row in zip(source_seams, layout.road):
        if math.dist(layout.point(s, layout.inner_edge(s)), row[-1]) > .00002:
            raise ValueError(f'Pit/road seam does not match retained mesh at {s:.3f} m')
    for index, sec in enumerate(layout.segments):
        start, end = sec['start_m'], sec['start_m']+sec['length_m']
        # Evaluate the left-hand limit at section ends; adjacent descriptors
        # can change topology abruptly at a merge opening.
        stations = sorted(set(samples(start,end)+[s for s in source_seams if start<s<end]))
        def value(boundary, s):
            return layout.boundary(min(end-1e-7,max(start,s)),*boundary['laterals'],boundary.get('mode',0))
        last = next(f for f in reversed(sec['surfaces']) if f['infield_mask'])
        edges = [f for f in sec['surfaces'] if max(f['laterals'])>min(sec['cross_sections'][-2][0],sec['cross_sections'][-2][3]) and f is not last
                 and min(f['laterals'])<max(last['laterals'])]
        def edge_at(s):return max(layout.inner_edge(s)+.1,value(last,s))
        boundaries = [layout.inner_edge]+[lambda s,f=f:max(layout.inner_edge(s),min(edge_at(s),value(f,s))) for f in edges]+[edge_at]
        # Material bands use PTF boundaries; PIT0 selects the driving corridor.
        for j,(a,b) in enumerate(zip(boundaries,boundaries[1:])):
            mid = (start+end)/2
            if b(mid)-a(mid)<.015:continue
            d = (a(mid)+b(mid))/2
            active = max((f for f in sec['surfaces'] if value(f,mid)<=d+.001),key=lambda f:value(f,mid))
            grass = active['grass']
            stripe = active['paint']
            # Grass fringes use the same collision skin as their neighbours.
            colour = ('#d8bd60' if active['yellow'] else '#eee6cd') if stripe else '#647b43' if grass else '#a3a398' if active['concrete'] else '#535451'
            subdivisions = max(1,math.ceil(max(b(s)-a(s) for s in stations)/3))
            functions = [lambda s,f=k/subdivisions,a=a,b=b:a(s)+(b(s)-a(s))*f for k in range(subdivisions+1)]
            strip(f'PitSurface_{index:02d}_{j:02d}',stations,functions,colour,drivable=stripe or not grass)
        for s in stations[:-1]:
            infield.append(layout.point(s,edge_at(s)))
        infield.append(layout.point(end,edge_at(end)))
        for j,w in enumerate(sec['walls']):
            rows=[]
            h0,h1 = w['heights']
            # Follow the outer pit divider across start/finish and its entry taper.
            if j == 0 and index in (48,49,50,51,52,53,54,0,1) and (h0,h1) == (1.0,1.0):
                h0 = h1 = .55
            for s in stations:
                d=value(w,s);t=(s-start)/sec['length_m'];height=h0+(h1-h0)*t
                a,b=layout.point(s,d-.15),layout.point(s,d+.15)
                rows.append([a,[a[0],a[1]+height,a[2]],[b[0],b[1]+height,b[2]],b,a])
            strips.append({'name':f'PitWall_{index:02d}_{j:02d}','rows':rows,'colour':'#c6c5ba',
                           'collision':True,'double_sided':True,'nr2003_pits':True})
            for tip,row in enumerate([rows[0],rows[-1]]):
                strips.append({'name':f'PitWallCap_{index:02d}_{j:02d}_{tip}',
                               'rows':[[row[0],row[3]],[row[1],row[2]]],
                               'colour':'#c6c5ba','collision':True,'double_sided':True,'nr2003_pits':True})

    events=source['events'];lap=layout.nr_length
    begin=events['merge_to_pit_line_dlong'];finish=lap+events['merge_from_pit_line_dlong']
    stations=sorted(set(samples(begin,finish)+[lap,events['pit_lane_start_dlong'],lap+events['pit_lane_end_dlong']]
                        +[s for s in source_seams if begin<s<lap]
                        +[lap+s for s in source_seams if lap+s<finish]))
    # Smooth hand-offs to the existing reference groove at both route ends.
    def driving_line(s):
        weight=smooth((s-begin)/events['merge_to_pit_line_length'])*smooth((finish-s)/(finish-lap-events['lane_merge_dlong']))
        reference = layout.inner_edge(s)-GAME_INNER
        return reference+(layout.line(s)-reference)*weight
    paths['pit_path']=[layout.point(s,driving_line(s),.008) for s in stations]
    paths['pit_source_distance_m']=stations
    paths['pit_source']='NR2003 PIT0 lateral path, local reference alignment; smooth hand-offs to ICR2 road. Heights follow adapted surface.'

    boxes=[]
    for i,(s,d,h) in enumerate(source['stalls']):
        box=dict(id='player_pit_01' if i==0 else f'pit_{i+1:02d}',**layout.pose(s,d,h))
        boxes.append(box)
        angle=math.radians(box['heading_deg']);forward=[-math.sin(angle),-math.cos(angle)];right=[math.cos(angle),-math.sin(angle)]
        # Newly authored bay outlines follow the decoded stall poses.
        def corner(along,across):
            p=box['position'];x=round(p[0]+forward[0]*along+right[0]*across,5);z=round(p[2]+forward[1]*along+right[1]*across,5)
            return [x,round(layout.surface_height(x,z,s,d)+.018,5),z]
        for side in [-1,1]:
            rows=[[corner(a,side*2.25-.055),corner(a,side*2.25+.055)] for a in [-4.2,4.2]]
            strips.append({'name':f'PitBox_{i+1:02d}_{side}','rows':rows,'colour':'#d8bd60','collision':False,'nr2003_pits':True})
    session['pit_boxes']=boxes
    session['pace_car_box']=dict(id='pace_car_pit',**layout.pose(*source['pace_stall']))
    # Ordered source stall centres wrap once across start/finish.
    stalls=sorted([(s if s>=begin else lap+s,d) for s,d,h in source['stalls']])
    def stall_lateral(s):
        i=min(len(stalls)-2,max(0,bisect.bisect_right([p[0] for p in stalls],s)-1))
        a,b=stalls[i:i+2];t=max(0,min(1,(s-a[0])/(b[0]-a[0])))
        return a[1]+(b[1]-a[1])*t
    bay_ss=samples(stalls[0][0]-5,stalls[-1][0]+5)
    def polygon(ss,lo,hi):
        points=[layout.point(s,lo(s)) for s in ss]+[layout.point(s,hi(s)) for s in reversed(ss)]
        return [[p[0],p[2]] for p in points]
    session['pit_lane'].update({'half_width_m':4.0,'exclude_racing_surface':True,
                               'min_height_m':-.5,'max_height_m':12,
                               'pit_box_area_xz':polygon(bay_ss,lambda s:stall_lateral(s)-3,lambda s:stall_lateral(s)+3)})
    speed_start,speed_end=events['pit_lane_start_dlong'],lap+events['pit_lane_end_dlong']
    speed_ss=samples(speed_start,speed_end)
    zone=polygon(speed_ss,lambda s:layout.line(s)-4.0,lambda s:max(layout.line(s)+4.0,stall_lateral(s)+3) if bay_ss[0]<=s<=bay_ss[-1] else layout.line(s)+4.0)
    exit_pose=layout.pose(speed_end,layout.line(speed_end))
    session['pit_speed_zone'].update({'limit_kph':source['speed_limit_kph'],'polygon_xz':zone,'exit_pose':exit_pose,'exit_line_x':exit_pose['position'][0]})
    for name,s in [('PitSpeedStartLine',speed_start),('PitSpeedEndLine',speed_end)]:
        strip(name,[s-.15,s+.15],[lambda s:max(layout.inner_edge(s)+1.0,layout.line(s)-3.6),lambda s:layout.line(s)+3.6],'#eee6cd',False,.026)
    geometry['pit_focus']=boxes[0]['position']
    boundary=[]
    for p in infield:
        if not boundary or math.hypot(p[0]-boundary[-1][0],p[2]-boundary[-1][2])>.01:boundary.append(p)
    if math.hypot(boundary[-1][0]-boundary[0][0],boundary[-1][2]-boundary[0][2])<.01:boundary.pop()
    geometry['infield_boundary']=boundary
    geometry['nr2003_pits']={'source_file':'pit_source.json','source_length_m':lap,
                            'rigid_fit_rms_m':layout.fit_rms,'rigid_fit_max_m':layout.fit_max,
                            'registration_rotation_deg':math.degrees(layout.angle),
                            'local_reference_correction':True,'apron_plan_blend_width_m':6,'pit_height_offset_m':PIT_DATUM,'registration_reference_lateral_m':REFERENCE_LATERAL,
                            'apron_height_blend_width_m':HEIGHT_BLEND,'replaced_placeholder_apron':True,'stalls':len(boxes),
                            'entry_start_m':begin,'entry_end_m':speed_start,'exit_start_m':events['pit_lane_end_dlong'],
                            'apron_merge_marker_m':events['lane_merge_dlong'],'exit_end_m':events['merge_from_pit_line_dlong']}
    manifest=read('manifest.json');manifest['pit_boxes']=len(boxes)
    if not (PACKAGE/'ai/race.lp.json').exists():
        manifest['description']='ICR2-derived Gateway oval with NR2003-derived pit lane, 43 stalls and early-2000s scenery. Private Testing only; AI to follow.'
    provenance=read('source.json')
    provenance['changes']='Native TRK plan and elevations including banking transitions and longitudinal undulations. Uniform vertical translation only on the oval. Authored constant-width road, outer wall and timing; NR2003-adapted pit geometry and access, detailed in pit_geometry. Original textures, scenery and stock-car speed profiles excluded.'
    provenance['pit_geometry']={'source':'pit_source.json','sha256':hashlib.sha256((PACKAGE/'pit_source.json').read_bytes()).hexdigest(),
                                'changes':'NR2003 PTF pit surface boundaries, grass islands and low ground walls; PIT0 lateral route and 43 track.ini stalls, 40 mph limit and merge markers. Source inner road edge welded to retained ICR2 road; plan tangent correction over 6 m and height blend over 12 m to NR heights plus 0.25 m. Placeholder apron replaced by decoded bands. Source longitudinal distances normalized to the retained 2011.662 m lap. Original art and LP speeds excluded.'}
    for name,data in [('geometry.json',geometry),('ai/reference_paths.json',paths),('session.json',session),('manifest.json',manifest),('source.json',provenance)]:write(name,data)
    print(f'Gateway NR2003 pits: {len(boxes)} stalls; {len(paths["pit_path"])} route samples; rigid fit RMS {layout.fit_rms:.3f} m; retained ICR2 racing surface.')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path)
    build(parser.parse_args().source)
