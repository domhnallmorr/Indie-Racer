"""Richmond NR2003 lines adapted to the shared Pikes Peak/Homestead AI.

--lp-dir imports the three supplied NR2003 LP files as numeric lateral data.
--telemetry optionally replaces the provisional pace with a clean Richmond lap.
Cached numeric sources make later geometry rebuilds independent of private files.
"""
import argparse
import bisect
import csv
import hashlib
import json
import math
import statistics
import struct
from pathlib import Path

from build_icr2_profile import clean_laps

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT/'content/tracks/richmond'
OUTER, INNER = -15.0368, 9.2456


def read(name):
    return json.loads((PACKAGE/name).read_text(encoding='utf-8'))


def write(name, data):
    (PACKAGE/name).write_text(json.dumps(data,separators=(',',':'))+'\n',encoding='utf-8')


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def curvature(points, i, window=8):
    n=len(points);a,b,c=[points[(i+j)%n] for j in [-window,0,window]]
    u,v=(b[0]-a[0],b[2]-a[2]),(c[0]-b[0],c[2]-b[2])
    angle=abs(math.atan2(u[0]*v[1]-u[1]*v[0],u[0]*v[0]+u[1]*v[1]))
    return angle/max((math.hypot(*u)+math.hypot(*v))*.5,1e-6)


def envelope(speeds, lengths, braking=12, acceleration=5):
    speeds=list(speeds);n=len(speeds)
    for _ in range(3):
        for i in reversed(range(n)):
            speeds[i]=min(speeds[i],math.sqrt(speeds[(i+1)%n]**2+2*braking*lengths[i]))
        for i in range(n):
            j=(i+1)%n
            speeds[j]=min(speeds[j],math.sqrt(speeds[i]**2+2*acceleration*lengths[i]))
    return speeds


class Road:
    def __init__(self, package=PACKAGE, outer=OUTER, inner=INNER):
        self.outer, self.inner = outer, inner
        self.lap=json.loads((package/'ai/reference_paths.json').read_text(encoding='utf-8'))['reference_length_m']
        self.samples=json.loads((package/'banking.json').read_text(encoding='utf-8'))['samples']
        self.samples.append(dict(self.samples[0],distance_m=self.lap))
        self.stations=[p['distance_m'] for p in self.samples]
        self.band_edges = []
        if 'bands' in self.samples[0]:
            source = json.loads((package/'source.json').read_text(encoding='utf-8'))
            self.band_edges = source['road_laterals_m']

    def sample(self,s):
        s%=self.lap;i=min(len(self.samples)-2,max(0,bisect.bisect_right(self.stations,s)-1))
        return self.samples[i],self.samples[i+1],(s-self.stations[i])/(self.stations[i+1]-self.stations[i])

    def point(self,s,d):
        a,b,t=self.sample(s);f=(d-self.outer)/(self.inner-self.outer)
        if self.band_edges:
            i = self.band_index(d)
            a,b = a['bands'][i],b['bands'][i]
            f = (d-self.band_edges[i])/(self.band_edges[i+1]-self.band_edges[i])
        outer=[x+(y-x)*t for x,y in zip(a['outer'],b['outer'])]
        inner=[x+(y-x)*t for x,y in zip(a['inner'],b['inner'])]
        return [round(x+(y-x)*f,5) for x,y in zip(outer,inner)]

    def band_index(self,d):
        return min(len(self.band_edges)-2,max(0,bisect.bisect_right(self.band_edges,d)-1))

    def bank(self,s,d=None):
        a,b,t=self.sample(s)
        if self.band_edges and d is not None:
            i = self.band_index(d)
            a,b = a['bands'][i],b['bands'][i]
        return math.radians(a['banking_deg']+(b['banking_deg']-a['banking_deg'])*t)


def import_lines(folder):
    pit=read('pit_source.json')
    archive=folder/'richmond_night.dat'
    if archive.exists() and sha(archive)!=pit['source_sha256']['richmond_night.dat']:
        raise ValueError('NR2003 archive does not match the imported Richmond pit geometry')
    lines,provenance={},{}
    for name in ['race','minrace','maxrace']:
        path=folder/(name+'.lp');raw=path.read_bytes()
        version,count=struct.unpack_from('<II',raw)
        if version!=0x10003 or len(raw)!=8+24*count or count!=403:
            raise ValueError('Unsupported Richmond NR2003 LP: '+str(path))
        values=[r[2] for r in struct.iter_unpack('<6f',raw[8:])]
        if not all(math.isfinite(v) for v in values):raise ValueError('Nonfinite NR2003 lateral')
        lines[name]=values
        provenance[name]={'file':path.name,'sha256':sha(path),'samples':count}
    if any(lo>hi for lo,hi in zip(lines['minrace'],lines['maxrace'])):
        raise ValueError('Inverted NR2003 corridor')
    result={'schema_version':1,'units':'metres','spacing_m':3,
            'reference_length_m':pit['reference_length_m'],'laterals':lines,'sources':provenance,
            'ptf_sha256':pit['ptf_sha256'],
            'notes':'Lateral samples only. NR2003 stock-car speeds and controls are excluded. Three-metre lattice agrees with the decoded track length.'}
    write('ai/nr2003_lines.json',result)
    return result


def provisional_pace():
    folder=ROOT/'content/tracks/pikes_peak';profile=json.loads((folder/'ai/race.lp.json').read_text())
    points=profile['reference_points'][:-1];scale=profile.get('baseline_speed_scale',1)
    # A lower-quartile validated cornering budget gives a conservative initial
    # open-wheel reference. This is a transfer estimate, not Richmond telemetry.
    budgets=sorted((v*scale)**2*curvature(points,i) for i,v in enumerate(profile['speed_mps'])
                   if curvature(points,i)>.004)
    banking=json.loads((folder/'banking.json').read_text())['samples']
    return {'schema_version':1,'method':'provisional_geometry_envelope',
            'lateral_acceleration_mps2':budgets[int((len(budgets)-1)*.25)],
            'reference_bank_rad':math.radians(max(s['banking_deg'] for s in banking)),
            'maximum_speed_mps':max(profile['speed_mps'])*scale,
            'braking_mps2':12,'acceleration_mps2':5,
            'reference_profile':'pikes_peak/ai/race.lp.json','reference_sha256':sha(folder/'ai/race.lp.json'),
            'reference_geometry_sha256':sha(folder/'banking.json'),
            'notes':'Provisional transfer of the validated Pikes Peak cornering budget, corrected for banking by the gravity component. No historical lap-time normalization. Replace with a clean Richmond player recording for pace calibration.'}


def telemetry_pace(path,road,stations):
    cfg=path.with_suffix('.cfg')
    if not cfg.exists() or 'res://content/tracks/richmond/session.json' not in cfg.read_text():
        raise ValueError('Telemetry metadata must identify Richmond')
    fields=('time_s','track_x_m','track_y_m','track_z_m','speed_kph','surface','pit_limit','grounded','wall_delta_v_mps','fuel_gal')
    with path.open(newline='') as handle:
        rows=[{k:r[k] for k in fields} for r in csv.DictReader(handle)]
    laps=clean_laps(rows,read('ai/timing_gates.json')['gates']);seconds,start,end=min(laps)
    centres=[road.point(s,(OUTER+INNER)/2) for s in road.stations]
    trace=[]
    for r in rows[start:end+1]:
        x,z=float(r['track_x_m']),float(r['track_z_m']);best=(math.inf,0,0)
        for i,(a,b) in enumerate(zip(centres,centres[1:])):
            dx,dz=b[0]-a[0],b[2]-a[2];t=max(0,min(1,((x-a[0])*dx+(z-a[2])*dz)/(dx*dx+dz*dz)))
            error=(x-a[0]-t*dx)**2+(z-a[2]-t*dz)**2
            if error<best[0]:best=(error,i,t)
        _,i,t=best;s=(road.stations[i]+t*(road.stations[i+1]-road.stations[i]))%road.lap
        outer,inner=road.point(s,OUTER),road.point(s,INNER)
        dx,dz=inner[0]-outer[0],inner[2]-outer[2]
        f=((x-outer[0])*dx+(z-outer[2])*dz)/(dx*dx+dz*dz)
        if not 0<=f<=1:raise ValueError('Reference lap leaves the current racing surface')
        trace.append((s,float(r['speed_kph'])/3.6))
    trace.sort();trace=[(trace[-1][0]-road.lap,trace[-1][1])]+trace+[(trace[0][0]+road.lap,trace[0][1])]
    keys=[p[0] for p in trace]
    if max(b-a for a,b in zip(keys,keys[1:]))>10:raise ValueError('Telemetry spatial gap exceeds 10 m')
    def speed(s):
        s%=road.lap;i=bisect.bisect_right(keys,s);a,b=trace[i-1:i+1]
        return a[1]+(b[1]-a[1])*(s-a[0])/max(1e-9,b[0]-a[0])
    return {'schema_version':1,'method':'player_telemetry','file':path.name,'sha256':sha(path),
            'metadata_sha256':sha(cfg),'banking_sha256':sha(PACKAGE/'banking.json'),
            'speed_mps':[sum(speed(s+d) for d in [-2,0,2])/3 for s in stations],
            'source_lap_s':seconds,'clean_laps_s':[v for v,_,_ in laps],
            'source_rows':[start+2,end+2],'source_fuel_gal':[float(rows[i]['fuel_gal']) for i in [start,end]],
            'notes':'Fastest clean grounded tarmac-only ordered Richmond lap, spatially mapped without lap-time normalization.'}


def build(lp_dir=None,telemetry=None):
    source=import_lines(lp_dir) if lp_dir else read('ai/nr2003_lines.json')
    road=Road();count=math.ceil(road.lap/2);ss=[road.lap*i/count for i in range(count)]
    nr_lap=source['reference_length_m'];segments=read('pit_source.json')['segments']
    starts=[s['start_m'] for s in segments]
    def lateral(name,s):
        nr_s=(s%road.lap)*nr_lap/road.lap;at=nr_s/3;i=int(at)
        values=source['laterals'][name]
        if i>=len(values)-1:
            raw=values[-1]+(values[0]-values[-1])*(nr_s-(len(values)-1)*3)/(nr_lap-(len(values)-1)*3)
        else:raw=values[i]+(values[i+1]-values[i])*(at-i)
        seg=segments[max(0,bisect.bisect_right(starts,nr_s)-1)];t=(nr_s-seg['start_m'])/seg['length_m']
        edges=seg['surfaces'];outside=max((f for f in edges if max(f['laterals'])<0),key=lambda f:max(f['laterals']))
        inside=min((f for f in edges if f['surface']==3 and not f['stall_line']),key=lambda f:min(f['laterals']))
        lo=outside['laterals'][0]+(outside['laterals'][1]-outside['laterals'][0])*t
        hi=inside['laterals'][0]+(inside['laterals'][1]-inside['laterals'][0])*t
        return OUTER+(raw-lo)/(hi-lo)*(INNER-OUTER)
    outside=[max(OUTER+1.7,min(INNER-1.7,lateral('minrace',s))) for s in ss]
    inside=[max(OUTER+1.7,min(INNER-1.7,lateral('maxrace',s))) for s in ss]
    if min(hi-lo for lo,hi in zip(outside,inside))<3.4:raise ValueError('NR racing corridor too narrow for a car')
    # The NR MIN/MAX lines constrain preferred vehicle paths. The physical
    # corridor is the current wider ICR2 road, inset for full body clearance.
    outer=[OUTER+1.7]*count
    inner=[INNER-1.7]*count
    weights=[(d,1+math.cos(math.pi*d/20)) for d in range(-20,21,2)]
    groove=[max(lo,min(hi,sum(lateral('race',s+d)*w for d,w in weights)/sum(w for _,w in weights)))
            for s,lo,hi in zip(ss,outside,inside)]
    groove=[max(lo,min(hi,sum(groove[(i+d)%count] for d in range(-5,6))/11)) for i,(lo,hi) in enumerate(zip(outside,inside))]
    closed=lambda points:points+[points[0]]
    race=closed([road.point(s,d) for s,d in zip(ss,groove)])
    corridor={'schema_version':1,'units':'metres','physical_corridor_width':True,
              'minimum_passing_separation_m':3.4,'reference_points':race}
    for name,values in [('outer',outer),('inner',inner),('outside',outside),('inside',inside)]:
        corridor[name]=closed([road.point(s,d) for s,d in zip(ss,values)])
    lengths=[math.dist(a,b) for a,b in zip(race,race[1:])]
    if telemetry:
        pace=telemetry_pace(telemetry,road,ss);write('ai/pace_source.json',pace)
    elif (PACKAGE/'ai/pace_source.json').exists():pace=read('ai/pace_source.json')
    else:
        pace=provisional_pace();write('ai/pace_source.json',pace)
    if pace['method']=='player_telemetry':
        if pace['banking_sha256']!=sha(PACKAGE/'banking.json') or len(pace['speed_mps'])!=count:
            raise ValueError('Telemetry pace is stale for this Richmond geometry')
        speeds=pace['speed_mps']
    else:
        speeds=[]
        for i,s in enumerate(ss):
            budget=pace['lateral_acceleration_mps2']+9.81*(math.sin(road.bank(s))-math.sin(pace['reference_bank_rad']))
            speeds.append(min(pace['maximum_speed_mps'],math.sqrt(max(1,budget)/max(.00001,curvature(race[:-1],i)))))
        speeds=envelope(speeds,lengths,pace['braking_mps2'],pace['acceleration_mps2'])
    tactical=speeds.copy()
    for points in [race,corridor['inside'],corridor['outside']]:
        for i in range(count):
            k=curvature(points[:-1],i,3)
            tactical[i]=min(tactical[i],math.sqrt(45/max(.00001,k)),1.2/max(.00001,k))
    tactical=envelope(tactical,lengths)
    centre=[road.point(s,(OUTER+INNER)/2) for s in ss]
    lane_speeds={}
    for side in ['inside','outside']:
        caps=[]
        for i,s in enumerate(ss):
            a,b=road.point(s,OUTER),road.point(s,INNER);width=math.hypot(b[0]-a[0],b[2]-a[2])
            out=[(a[k]-b[k])/width for k in [0,2]]
            offset=lambda p,q:sum((p[k]-q[k])*out[j] for j,k in enumerate([0,2]))
            radius=1/max(.00001,curvature(centre,i));r=max(30,radius+offset(race[i],centre[i]))
            side_r=max(30,r+offset(corridor[side][i],race[i]))
            caps.append(speeds[i]*min(1,math.sqrt(side_r/r)))
        lane_speeds[side]=envelope(caps,lengths)
    lap_s=sum(2*d/(speeds[i]+speeds[(i+1)%count]) for i,d in enumerate(lengths))
    profile={'schema_version':1,'method':'ICR2','units':'metres, seconds','reference_points':race,
             'speed_mps':speeds,'tactical_speed_mps':tactical,'lane_speed_mps':lane_speeds,
             'reference_lap_s':lap_s,'roster_reference_lap_s':21.097133,'driver_pace_spread':.45,
             'driver_speed_weighting':'profile_range','baseline_speed_scale':1,
             'source':'NR2003 Richmond RACE/MINRACE/MAXRACE remapped between source and current road edges, smoothed and clipped for 1.7 m road clearance. Passing requires 3.4 m separation. Pace: '+pace['method']+'.',
             'nr2003_sources':source['sources'],'geometry_sha256':sha(PACKAGE/'banking.json'),
             'pace_source_sha256':sha(PACKAGE/'ai/pace_source.json'),'pace_status':pace['method']}
    if pace['method']=='player_telemetry':
        fuel_penalty=statistics.mean(pace['source_fuel_gal'])*.0218
        profile['baseline_speed_scale']=1+fuel_penalty/lap_s
        profile['source_lap_s']=pace['source_lap_s'];profile['source_fuel_gal']=pace['source_fuel_gal']
    regions=[]
    for name,a,b in [('turns_1_2',200,550),('turns_3_4',765,1130)]:
        i,j=[round(s/road.lap*count)%count for s in [a,b]]
        regions.append({'id':name,'entry_index':i,'exit_index':j,'entry_point':race[i],'exit_point':race[j]})
    write('ai/race_line.json',{'schema_version':1,'units':'metres','points':race})
    write('ai/racing_corridor.json',corridor)
    write('ai/race.lp.json',profile)
    write('ai/corner_regions.json',{'schema_version':1,'units':'metres','reference_point_count':count,
                                   'notes':'Hold passing commitments through each banked corner complex.', 'regions':regions})
    for name in ['profiles.json','racecraft.json']:
        if not (PACKAGE/'ai'/name).exists():
            write('ai/'+name,json.loads((ROOT/'content/tracks/pikes_peak/ai'/name).read_text()))
    if not (PACKAGE/'ai/pit_out.lp.json').exists():
        write('ai/pit_out.lp.json',{'schema_version':1,'departure_kph':30,'cruise_kph':150,'merge_acceleration_m':160})
    session=read('session.json')
    session['pit_lane'].update({'stall_turn_in_m':8,'departure_distance_m':8,'merge_gate_before_path_end_m':160,'merge_inside_groove':True})
    session['race']['grid'].update({'follow_reference_path':True,'reference_distance_m':150})
    write('session.json',session)
    description=f'ICR2 Richmond oval with NR2003-derived racing lines and pits, shared profile AI and {len(session["pit_boxes"])} stalls.'
    description+=' Richmond player-telemetry pace.' if pace['method']=='player_telemetry' else ' Initial AI pace is provisional.'
    manifest=read('manifest.json');manifest.update({'supported_session_modes':['private_testing','practice','qualifying','race'],
        'limit_roster_to_pit_boxes':True,'description':description})
    write('manifest.json',manifest)
    provenance=read('source.json')
    provenance['ai_geometry']={'source':'ai/nr2003_lines.json','sha256':sha(PACKAGE/'ai/nr2003_lines.json'),
                               'mapping':'NR RACE/MINRACE/MAXRACE mapped by fraction between PTF racing-road edges to ICR2 road edges; smoothed groove, 1.7 m physical edge clearance, 3.4 m minimum passing separation.',
                               'pace_source':'ai/pace_source.json','pace_status':pace['method']}
    write('source.json',provenance)
    print(f'Richmond AI: {count} stations; {min(speeds)*3.6:.1f}–{max(speeds)*3.6:.1f} km/h; reference {lap_s:.3f} s; {pace["method"]}')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--lp-dir',type=Path)
    parser.add_argument('--telemetry',type=Path)
    args=parser.parse_args();build(args.lp_dir,args.telemetry)
