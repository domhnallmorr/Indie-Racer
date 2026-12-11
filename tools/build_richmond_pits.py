"""Adapt NR2003 Richmond pit geometry to the retained ICR2 road and apron.

Run with --source pointing to the user-supplied richmond_night folder to refresh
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

PACKAGE = Path(__file__).resolve().parents[1] / 'content/tracks/richmond'
APRON_EDGE = 15.7456
PIT_DATUM = .25
HEIGHT_BLEND = 28.0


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


def roster_stalls(layout):
    roster = json.loads((PACKAGE.parents[1]/'rosters/irl_2001_richmond/manifest.json').read_text(encoding='utf-8'))
    count = len(roster['entries'])+1
    anchors = [list(stall) for stall in layout.source['stalls']]
    for i in range(1,len(anchors)):
        if anchors[i][0] > anchors[i-1][0]:
            anchors[i][0] -= layout.nr_length
    points = [layout.point(s,d) for s,d,_ in anchors]
    distances = [0.0]
    for a,b in zip(points,points[1:]):
        distances.append(distances[-1]+math.hypot(b[0]-a[0],b[2]-a[2]))
    for index in range(count):
        distance = distances[-1]*index/max(1,count-1)
        i = min(len(anchors)-2,bisect.bisect_right(distances,distance)-1)
        fraction = (distance-distances[i])/(distances[i+1]-distances[i])
        yield mix(anchors[i],anchors[i+1],fraction)


def paddock_height(point, boundary):
    # Match the two triangles across each beveled edge of Scenery/Infield.
    plateau = [[x*.89,.12,z*.89] for x,_,z in boundary]
    for i,a in enumerate(boundary):
        j = (i+1)%len(boundary)
        for b,c in [(boundary[j],plateau[j]),(plateau[j],plateau[i])]:
            ux,uz = b[0]-a[0],b[2]-a[2]
            vx,vz = c[0]-a[0],c[2]-a[2]
            px,pz = point[0]-a[0],point[2]-a[2]
            det = ux*vz-uz*vx
            if abs(det) < 1e-8:
                continue
            u,v = (px*vz-pz*vx)/det,(ux*pz-uz*px)/det
            if min(u,v,1-u-v) >= -1e-6:
                return a[1]+u*(b[1]-a[1])+v*(c[1]-a[1])
    return .12


def import_source(folder):
    track, ptf_hash = read_ptf(folder/'richmond_night.dat', 'richmond_night.ptf')
    segments, distance = [], 0.0
    for raw in track['segments']:
        a, b, h, c, d, j = raw['parameters']
        turn = (j-h+math.pi) % math.tau-math.pi
        chord = math.hypot(c-a, d-b)
        length = chord if raw['kind'] == 0 else chord*abs(turn)/(2*math.sin(abs(turn)/2))
        surfaces = []
        for f in raw['f']:
            app = f['appearance'] or {}
            textures = [x.get('texture', '') for x in app.get('textures', []) if x]
            surfaces.append({'laterals': f['laterals'], 'mode': f['mode'], 'surface': f['surface'],
                             'infield_mask': any(x.endswith('\\3.mip') for x in textures),
                             'stall_line': any('paint_02' in x for x in textures)})
        segments.append({'start_m': distance, 'length_m': length, 'kind': raw['kind'],
                         'parameters': raw['parameters'],
                         'cross_sections': [x['values'] for x in raw['x']], 'surfaces': surfaces,
                         'walls': [{'laterals': w['laterals'], 'mode': w['mode'],
                                    'heights': w['profile'][:2], 'surface': w['surface']}
                                   for w in raw['w'] if w['height_mode'] == 0 and min(w['laterals']) > 0]})
        distance += length
    lines = {}
    for name in ['pit0', 'minpit0', 'maxpit0', 'race']:
        data = (folder/(name+'.lp')).read_bytes()
        version, count = struct.unpack_from('<II', data)
        if version != 0x10003 or len(data) != 8+count*24:
            raise ValueError('Unsupported NR2003 LP: '+name)
        lines[name] = [row[2] for row in struct.iter_unpack('<6f', data[8:])]
    if not all(len(v) == len(lines['pit0']) for v in lines.values()):
        raise ValueError('Unaligned LP sample counts')
    ini = configparser.ConfigParser(strict=False)
    ini.read(folder/'track.ini', encoding='latin1')
    lane = ini[next(s for s in ini.sections() if s.strip() == 'pit_lane_0')]
    stalls = [list(map(float, lane[f'stall_{i}'].split(';')[0].split())) for i in range(40)]
    scalar = lambda key: float(lane[key].split(';')[0])
    source = {'schema_version': 1, 'units': 'metres', 'geometry_member': 'richmond_night.ptf',
              'ptf_sha256': ptf_hash, 'reference_length_m': distance, 'segments': segments,
              'lp_spacing_m': 3, 'lp_laterals_m': lines, 'stalls': stalls,
              'pace_stall': list(map(float, lane['stall_pace'].split(';')[0].split())),
              'events': {k: scalar(k) for k in ['merge_to_pit_line_dlong', 'merge_to_pit_line_length',
                         'pit_lane_start_dlong', 'pit_lane_end_dlong', 'lane_merge_dlong',
                         'merge_from_pit_line_dlong']},
              'source_sha256': {name: hashlib.sha256((folder/name).read_bytes()).hexdigest()
                                for name in ['richmond_night.dat', 'track.ini', 'pit0.lp',
                                             'minpit0.lp', 'maxpit0.lp', 'race.lp']},
              'notes': 'Numeric pit geometry only. LP lattice assumes 3 m spacing, consistent with 403 samples and decoded lap length. MIN/MAXPIT are vehicle-path bounds, not pavement edges.'}
    write('pit_source.json', source)
    return source


class Layout:
    def __init__(self, source, geometry, paths):
        self.source, self.segments = source, source['segments']
        self.nr_length = source['reference_length_m']
        self.lap = paths['reference_length_m']
        self.distances = [s['distance_m'] for s in read('banking.json')['samples']]+[self.lap]
        self.reference = paths['reference_path']
        self.apron = next(s['rows'] for s in geometry['strips'] if s['name'] == 'Apron')
        self.road = next(s['rows'] for s in geometry['strips'] if s['name'] == 'RacingSurface')
        self.starts = [s['start_m'] for s in self.segments]
        # Rigid registration in the game's reflected X/Z plane. No scale fit.
        nr, icr = [], []
        for i in range(1000):
            s = i*self.nr_length/1000
            nr.append(self.native(s, 0))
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

    def point(self, s, d, lift=0):
        # Correct the small registration residual locally at equal normalized
        # source station, preserving NR lateral dimensions and ICR2 road plan.
        ref = self.existing(s, self.reference)
        origin = self.aligned(self.native(s, 0))
        native = self.aligned(self.native(s, d))
        x, z = ref[0]-(native[0]-origin[0]), ref[2]+native[1]-origin[1]
        apron = self.existing(s, [row[-1] for row in self.apron])
        edge = self.aligned(self.native(s, APRON_EDGE))
        seam = [ref[0]-(edge[0]-origin[0]), ref[2]+edge[1]-origin[1]]
        correction = d/APRON_EDGE if d <= APRON_EDGE else 1-smooth((d-APRON_EDGE)/6)
        x += (apron[0]-seam[0])*correction
        z += (apron[2]-seam[1])*correction
        if d <= APRON_EDGE:
            # Read the retained cross-section; mesh ray validation checks the
            # tiny interpolation error against the actual triangulated skin.
            s0 = (s % self.nr_length)*self.lap/self.nr_length
            i = min(len(self.road)-2, max(0, bisect.bisect_right(self.distances, s0)-1))
            t = (s0-self.distances[i])/(self.distances[i+1]-self.distances[i])
            rows = [mix(a,b,t) for a,b in zip(self.road[i]+self.apron[i][1:], self.road[i+1]+self.apron[i+1][1:])]
            ds = [-15.0368+24.2824*j/8 for j in range(9)]+[15.24,APRON_EDGE]
            j = min(len(ds)-2, max(0,bisect.bisect_right(ds,d)-1))
            f = (d-ds[j])/(ds[j+1]-ds[j])
            y = rows[j][1]+(rows[j+1][1]-rows[j][1])*f
        else:
            blend = smooth((d-APRON_EDGE)/HEIGHT_BLEND)
            y = apron[1]*(1-blend)+(PIT_DATUM+self.native_height(s,d))*blend
        return [round(x,5),round(y+lift,5),round(z,5)]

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

    def pit_edges(self, s):
        """Paved pit-road limits, inside the nearest walls bracketing PIT0."""
        sec, _ = self.section(s)
        line = self.line(s)
        walls = [self.boundary(s,*w['laterals'],w['mode']) for w in sec['walls']]
        infield = next(f for f in reversed(sec['surfaces']) if f['infield_mask'])
        edge = self.boundary(s,*infield['laterals'],infield['mode'])
        # Wall meshes extend 15 cm either side of the source centreline.
        lo = max([APRON_EDGE]+[d+.16 for d in walls if d<line])
        hi = min([edge-.01]+[d-.16 for d in walls if d>line])
        if not lo<line<hi:
            raise ValueError(f'PIT0 is outside the paved pit-road bounds at {s}')
        return lo,hi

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
                          and s['name'] not in ['PitRoad','PitGuide','PitBoxMark']]
    strips = geometry['strips']

    def strip(name, stations, lateral_functions, colour, collision=True, lift=0, drivable=False):
        rows = [[layout.point(s, f(s) if callable(f) else f,lift) for f in lateral_functions] for s in stations]
        strips.append({'name':name,'rows':rows,'colour':colour,'collision':collision,
                       'drivable':drivable,'nr2003_pits':True})
        return rows

    infield = []
    source_seams = [s*layout.nr_length/layout.lap for s in layout.distances]
    for index, sec in enumerate(layout.segments):
        start, end = sec['start_m'], sec['start_m']+sec['length_m']
        # Evaluate the left-hand limit at section ends; adjacent descriptors
        # can change topology abruptly at a merge opening.
        stations = sorted(set(samples(start,end)+[s for s in source_seams if start<s<end]))
        def value(boundary, s):
            return layout.boundary(min(end-1e-7,max(start,s)),*boundary['laterals'],boundary.get('mode',0))
        last = next(f for f in reversed(sec['surfaces']) if f['infield_mask'])
        edges = [f for f in sec['surfaces'] if max(f['laterals'])>APRON_EDGE and f is not last
                 and min(f['laterals'])<max(last['laterals'])]
        def edge_at(s):return max(APRON_EDGE+.1,value(last,s))
        boundaries = [lambda s:APRON_EDGE]+[lambda s,f=f:max(APRON_EDGE,min(edge_at(s),value(f,s))) for f in edges]+[edge_at]
        # Material bands use PTF boundaries; MIN/MAXPIT never size the paving.
        for j,(a,b) in enumerate(zip(boundaries,boundaries[1:])):
            mid = (start+end)/2
            if b(mid)-a(mid)<.015:continue
            d = (a(mid)+b(mid))/2
            active = max((f for f in sec['surfaces'] if value(f,mid)<=d+.001),key=lambda f:value(f,mid))
            grass = active['surface'] in [4,5]
            stripe = active['surface']==3
            # Grass fringes use the same collision skin as their neighbours.
            colour = '#647b43' if grass else '#d8bd60' if stripe and active['stall_line'] else '#eee6cd' if stripe else '#535451'
            subdivisions = max(1,math.ceil(max(b(s)-a(s) for s in stations)/3))
            functions = [lambda s,f=k/subdivisions,a=a,b=b:a(s)+(b(s)-a(s))*f for k in range(subdivisions+1)]
            strip(f'PitSurface_{index:02d}_{j:02d}',stations,functions,colour,drivable=not grass)
        for s in stations[:-1]:
            infield.append(layout.point(s,edge_at(s)))
        infield.append(layout.point(end,edge_at(end)))
        for j,w in enumerate(sec['walls']):
            rows=[]
            # The continuous 1.22 m source wall separates pit road from the track.
            h0,h1 = w['heights']
            if math.isclose(h0,1.22,abs_tol=1e-5) and math.isclose(h1,1.22,abs_tol=1e-5):
                h0 = h1 = .61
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
        weight=smooth((s-begin)/events['merge_to_pit_line_length'])*smooth((finish-s)/60)
        return layout.line(s)*weight
    paths['pit_path']=[layout.point(s,driving_line(s),.008) for s in stations]
    paths['pit_source_distance_m']=stations
    paths['pit_source']='NR2003 PIT0 lateral path, local reference alignment; smooth hand-offs to ICR2 road. Heights follow adapted surface.'

    boundary=[]
    for p in infield:
        if not boundary or math.hypot(p[0]-boundary[-1][0],p[2]-boundary[-1][2])>.01:boundary.append(p)
    if math.hypot(boundary[-1][0]-boundary[0][0],boundary[-1][2]-boundary[0][2])<.01:boundary.pop()
    geometry['infield_boundary']=boundary

    boxes=[]
    for i,(s,d,h) in enumerate(roster_stalls(layout)):
        box=dict(id='player_pit_01' if i==0 else f'pit_{i+1:02d}',**layout.pose(s,d,h))
        def wall_point(station):
            return layout.point(station,layout.pit_edges(station)[1]+.16)
        before,after = wall_point(s-.5),wall_point(s+.5)
        canopy = layout.point(s,layout.pit_edges(s)[1]+3.3)
        canopy[1] = round(paddock_height(canopy,boundary),5)
        box['canopy_position'] = canopy
        box['canopy_heading_deg'] = math.degrees(math.atan2(before[2]-after[2],after[0]-before[0]))
        boxes.append(box)
        angle=math.radians(box['heading_deg']);forward=[-math.sin(angle),-math.cos(angle)];right=[math.cos(angle),-math.sin(angle)]
        # Follow the re-spaced stall poses and leave room between the outlines.
        def corner(along,across):
            p=box['position'];x=round(p[0]+forward[0]*along+right[0]*across,5);z=round(p[2]+forward[1]*along+right[1]*across,5)
            return [x,round(layout.surface_height(x,z,s,d)+.018,5),z]
        for side in [-1,1]:
            rows=[[corner(a,side*2.25-.055),corner(a,side*2.25+.055)] for a in [-5.7,5.7]]
            strips.append({'name':f'PitBox_{i+1:02d}_{side}','rows':rows,'colour':'#d8bd60','collision':False,'nr2003_pits':True})
    session['pit_boxes']=boxes
    session['pace_car_box']=dict(id='pace_car_pit',**layout.pose(*source['pace_stall']))
    def polygon(ss,lo,hi):
        points=[layout.point(s,lo(s)) for s in ss]+[layout.point(s,hi(s)) for s in reversed(ss)]
        return [[p[0],p[2]] for p in points]
    speed_start,speed_end=events['pit_lane_start_dlong'],lap+events['pit_lane_end_dlong']
    # Include both sides of descriptor changes where a divider wall starts or
    # ends. A +/-4 m PIT0 band left the inside entry uncapped past stall 40.
    seams=[n*lap+sec['start_m'] for n in [0,1] for sec in layout.segments]
    speed_ss=sorted(set(samples(speed_start,speed_end)+[x+d for x in seams for d in [-.001,0,.001] if speed_start<x+d<speed_end]))
    lo=lambda s:layout.pit_edges(s)[0]
    hi=lambda s:layout.pit_edges(s)[1]
    zone=polygon(speed_ss,lo,hi)
    # This legacy field accepts a polygon for the service area as well as bays.
    # Use the whole paved width so contains_pit_lane does not clip the limiter.
    session['pit_lane'].update({'half_width_m':4.0,'exclude_racing_surface':True,
                               'min_height_m':-.5,'max_height_m':12,
                               'pit_box_area_xz':zone})
    exit_pose=layout.pose(speed_end,layout.line(speed_end))
    session['pit_speed_zone'].update({'polygon_xz':zone,'exit_pose':exit_pose,'exit_line_x':exit_pose['position'][0]})
    for name,s in [('PitSpeedStartLine',speed_start),('PitSpeedEndLine',speed_end)]:
        count=math.ceil(hi(s)-lo(s))
        lateral=[lambda s,f=i/count:lo(s)+(hi(s)-lo(s))*f for i in range(count+1)]
        strip(name,[s-.15,s,s+.15],lateral,'#eee6cd',False,.026)
    geometry['pit_focus']=boxes[0]['position']
    geometry['nr2003_pits']={'source_file':'pit_source.json','source_length_m':lap,
                            'rigid_fit_rms_m':layout.fit_rms,'rigid_fit_max_m':layout.fit_max,
                            'registration_rotation_deg':math.degrees(layout.angle),
                            'local_reference_correction':True,'pit_floor_datum_m':PIT_DATUM,
                            'apron_height_blend_width_m':HEIGHT_BLEND,'stalls':len(boxes),
                            'entry_start_m':begin,'entry_end_m':speed_start,'exit_start_m':events['pit_lane_end_dlong'],
                            'limiter_width_method':'Full paved pit road between source walls/apron edge, including service bays; paint and trigger share boundaries.',
                            'apron_merge_marker_m':events['lane_merge_dlong'],'exit_end_m':events['merge_from_pit_line_dlong']}
    manifest=read('manifest.json');manifest['pit_boxes']=len(boxes)
    if not (PACKAGE/'ai/race.lp.json').exists():
        manifest['description']='ICR2-derived Richmond oval with NR2003-derived pit lane/access roads and early-2000s scenery. Private Testing only; AI to follow.'
    else:
        manifest['description']=f'ICR2 Richmond oval with NR2003-derived racing lines and pits, shared profile AI and {len(boxes)} stalls.'
        manifest['description']+=' Richmond player-telemetry pace.' if read('ai/pace_source.json')['method']=='player_telemetry' else ' Initial AI pace is provisional.'
    provenance=read('source.json')
    provenance['changes']='Native TRK plan and elevations including banking transitions and longitudinal undulations. Uniform vertical translation only on the oval. Authored constant-width road, outer wall and timing; NR2003-adapted pit geometry and access, detailed in pit_geometry. No source textures, scenery or opponent speed profiles imported.'
    provenance['pit_geometry']={'source':'pit_source.json','sha256':hashlib.sha256((PACKAGE/'pit_source.json').read_bytes()).hexdigest(),
                                'changes':f'NR2003 PTF pit surface/material boundaries, grass islands and positive-lateral ground walls; PIT0 route and {len(boxes)} stalls spaced along the 40 source track.ini anchors. Rigid fit plus local reference correction to retained ICR2 oval; 28 m lateral height blend into NR pit heights at +0.25 m datum. Original art and LP speeds excluded.'}
    for name,data in [('geometry.json',geometry),('ai/reference_paths.json',paths),('session.json',session),('manifest.json',manifest),('source.json',provenance)]:write(name,data)
    print(f'Richmond NR2003 pits: {len(boxes)} stalls; {len(paths["pit_path"])} route samples; rigid fit RMS {layout.fit_rms:.3f} m; retained ICR2 road/apron.')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path)
    build(parser.parse_args().source)
