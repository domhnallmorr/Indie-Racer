"""Summarise paired Indy traces; time/gap costs are observations, not a physics fit."""
import json
import math
import statistics as st
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'builds/indy_spread_diagnosis'

def crossing_times(rows, column, threshold):
    result = []
    for (ta, a), (tb, b) in zip(rows, rows[1:]):
        if a[column] < threshold <= b[column]:
            result.append(ta + (tb-ta)*(threshold-a[column])/(b[column]-a[column]))
    return result

def analyse(path):
    d = json.loads(path.read_text())
    frames, length = d['frames'], d['length_m']
    drivers = []
    by_id = {x['id']: i for i, x in enumerate(d['drivers'])}
    for i, meta in enumerate(d['drivers']):
        rows = [(f['t'], f['cars'][i]) for f in frames]
        measured = [(t,r) for t,r in rows if t >= 40]
        laps = []
        crossings = []
        for k in range(math.floor(rows[0][1][0]/length)+1, math.ceil(rows[-1][1][0]/length)):
            crossings += crossing_times(rows, 0, k*length)
        for a,b in zip(crossings,crossings[1:]):
            if a >= 40: laps.append(b-a)
        states = Counter(r[11] for _,r in measured)
        wait = Counter(r[13] for _,r in measured if r[13])
        attempts = []
        episode = None
        for f in frames:
            t,r = f['t'],f['cars'][i]
            opponent = r[17]
            attacking = opponent in by_id and abs(r[10]) > .01
            if episode and (not attacking or opponent != episode['opponent']):
                episode['end_s'] = t
                episode['duration_s'] = t-episode['start_s']
                episode['gain_m'] = episode['initial_gap_m']-episode['final_gap_m']
                attempts.append(episode)
                episode = None
            if attacking:
                gap = f['cars'][by_id[opponent]][0]-r[0]
                if episode is None:
                    episode = {'start_s':t,'opponent':opponent,'lane':r[10], 'initial_gap_m':gap,'final_gap_m':gap,'sample_count':0,'profile_shortfall_m':0.,'traffic_shortfall_m':0.}
                episode['final_gap_m'] = gap
                episode['sample_count'] += 1
                episode['profile_shortfall_m'] += max(0,r[6]-r[4])*.1
                episode['traffic_shortfall_m'] += max(0,r[4]-r[5])*.1
        if episode:
            episode.update(end_s=frames[-1]['t'],duration_s=frames[-1]['t']-episode['start_s'],gain_m=episode['initial_gap_m']-episode['final_gap_m'],unfinished=True)
            attempts.append(episode)
        drivers.append({**meta,'mean_lap_s':st.mean(laps) if laps else None,'laps_s':laps,
            'states_s':{k:v*.1 for k,v in states.items()},'wait_s':{k:v*.1 for k,v in wait.items()},
            'tow_fraction':sum(r[7]>.1 for _,r in measured)/len(measured),
            'traffic_limited_s':sum(r[4]-r[5]>.5 for _,r in measured)*.1,
            'off_line_s':sum(abs(r[9])>.1 for _,r in measured)*.1,
            'profile_shortfall_distance_m':sum(max(0,r[6]-r[4])*.1 for _,r in measured),
            'traffic_shortfall_distance_m':sum(max(0,r[4]-r[5])*.1 for _,r in measured),
            'attempts':rows[-1][1][14],'passes':rows[-1][1][15],'aborts':rows[-1][1][16], 'episodes':attempts})
    gaps = []
    leader_changes = []
    previous_leader = None
    for f in frames:
        order=sorted(range(len(drivers)),key=lambda i:f['cars'][i][0],reverse=True)
        if previous_leader is not None and order[0]!=previous_leader:
            leader_changes.append({'t':f['t'],'from':drivers[previous_leader]['id'],'to':drivers[order[0]]['id']})
        previous_leader=order[0]
        if abs(f['t'] % 40) < .01:
            p=f['cars'][order[0]][0]
            gaps.append({'t':f['t'],'leader':drivers[order[0]]['id'],'first_second_m':p-f['cars'][order[1]][0], 'first_tenth_m':p-f['cars'][order[9]][0],'first_twentieth_m':p-f['cars'][order[19]][0],'first_last_m':p-f['cars'][order[-1]][0]})
    # Gap to the nearest longitudinal car ahead at each authored corner entry/exit.
    corners=[]
    for i,meta in enumerate(d['drivers']):
        prev=frames[0]
        for f in frames[1:]:
            a,b=prev['cars'][i],f['cars'][i]
            if f['t']>=40 and 0<(b[2]-a[2])%2012<30:
                for region in d['corners']['regions']:
                    for kind in ['entry','exit']:
                        idx=region[kind+'_index']
                        if (idx-a[2])%2012 <= (b[2]-a[2])%2012 and (idx-a[2])%2012>0:
                            ahead=[(r[0]-b[0],j) for j,r in enumerate(f['cars']) if r[0]>b[0] and j!=i]
                            gap,j=min(ahead) if ahead else (None,None)
                            corners.append({'t':f['t'],'driver':meta['id'],'corner':region['id'],'kind':kind,'ahead':d['drivers'][j]['id'] if j is not None else None,'gap_m':gap,'speed_kph':b[3]*3.6,'tow':b[7],'lane':b[9]})
            prev=f
    return {'variant':d['variant'],'seed':d['seed'],'contacts':sum(d['contact_steps']),'walls':sum(d['wall_steps']),'gaps':gaps,'leader_changes':leader_changes,'drivers':drivers,'corner_observations':corners}

if __name__=='__main__':
    reports = [analyse(p) for p in OUT.glob('*.json') if p.name not in ['analysis.json'] and not p.name.endswith('_summary.json')]
    (OUT/'analysis.json').write_text(json.dumps(reports,indent=2))
    for r in reports:
        print(r['variant'], 'contacts',r['contacts'],'walls',r['walls'],'leader changes',len(r['leader_changes']))
        print('gaps:',json.dumps(r['gaps']))
        print('attempts/passes/aborts:',*[sum(d[k] for d in r['drivers']) for k in ['attempts','passes','aborts']])
        timed=sorted((d for d in r['drivers'] if d['mean_lap_s']),key=lambda d:d['mean_lap_s'])
        print('lap range:',[(d['id'],round(d['mean_lap_s'],3)) for d in timed])
        print('largest profile shortfall:',[(d['id'],round(d['profile_shortfall_distance_m']),round(d['traffic_limited_s'],1)) for d in sorted(r['drivers'],key=lambda d:d['profile_shortfall_distance_m'],reverse=True)[:5]])
    clean = next((r for r in reports if r['variant']=='clean'),None)
    if clean:
        clean_times={d['id']:d['mean_lap_s'] for d in clean['drivers']}
        for r in reports:
            if r is clean: continue
            print('\nCOMPARISON',r['variant'])
            costs=[]
            for d in r['drivers']:
                if d['mean_lap_s'] and clean_times[d['id']]:
                    costs.append((d['id'],round(d['mean_lap_s']-clean_times[d['id']],3),d['attempts'],d['passes']))
            print('lap delta / attempts / passes:',costs)
            corner_gain=[]
            straight_gain=[]
            for ident in clean_times:
                obs=sorted((o for o in r['corner_observations'] if o['driver']==ident),key=lambda o:o['t'])
                for a,b in zip(obs,obs[1:]):
                    if a['ahead'] is None or a['ahead']!=b['ahead'] or a['gap_m']>75 or b['gap_m']>100: continue
                    if a['kind']=='entry' and b['kind']=='exit' and a['corner']==b['corner']:
                        corner_gain.append(b['gap_m']-a['gap_m'])
                    if a['kind']=='exit' and b['kind']=='entry':
                        straight_gain.append(b['gap_m']-a['gap_m'])
            print('stable-neighbour corner gap delta median/mean/count:',(st.median(corner_gain),st.mean(corner_gain),len(corner_gain)) if corner_gain else None)
            print('stable-neighbour straight gap delta median/mean/count:',(st.median(straight_gain),st.mean(straight_gain),len(straight_gain)) if straight_gain else None)
    # A compact exported figure for reviewing the observed field separation.
    import matplotlib
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    fig,axes=plt.subplots(1,2,figsize=(12,4.5))
    colours={'pack':'#d65f3f','clean':'#2676ac','no_groove':'#36875a'}
    labels={'pack':'Current AI','clean':'Isolated cars','no_groove':'Groove system disabled'}
    for r in reports:
        trace=json.loads((OUT/(r['variant']+'.json')).read_text())
        ts=[];g2=[];g20=[]
        for f in trace['frames'][::10]:
            ps=sorted((x[0] for x in f['cars']),reverse=True)
            ts.append(f['t']);g2.append(ps[0]-ps[1]);g20.append(ps[0]-ps[19])
        axes[0].plot(ts,g2,label=labels[r['variant']],color=colours[r['variant']])
        axes[1].plot(ts,g20,label=labels[r['variant']],color=colours[r['variant']])
    for ax,title in zip(axes,['Gap: first to second','Gap: first to twentieth']):
        ax.set(title=title,xlabel='Simulated seconds',ylabel='Metres');ax.grid(alpha=.2);ax.legend(fontsize=8)
    fig.suptitle('Indianapolis · same +50% tow setting · seed 42 · flying start')
    fig.tight_layout()
    fig.savefig(OUT/'field_spread.png',dpi=160)
