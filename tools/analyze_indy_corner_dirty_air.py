import json
import statistics as st
from pathlib import Path
from collections import defaultdict

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'builds/indy_dirty_corner'

def at_position(trial, car, distance):
    frames=trial['frames']
    for a,b in zip(frames,frames[1:]):
        pa,pb=a['cars'][car][0],b['cars'][car][0]
        if pa <= distance < pb:
            frac=(distance-pa)/(pb-pa)
            row=[x+(y-x)*frac if isinstance(x,(float,int)) else x for x,y in zip(a['cars'][car],b['cars'][car])]
            t=a['t']+(b['t']-a['t'])*frac
            ahead=None
            if car:
                ahead=a['cars'][car-1][0]+(b['cars'][car-1][0]-a['cars'][car-1][0])*frac-distance
            return {'t':t,'speed_kph':row[1]*3.6,'gap_m':ahead,'tow':row[4],'dirty':row[5],
                'tow_mask':row[7],'planner_dirty_cost_kph':(row[9]-row[8])*3.6,
                'traffic_cost_kph':max(0,row[2]-row[3])*3.6,'reason':row[11],
                'wake_lateral_m':row[12] if len(row)>12 else None,
                'wake_half_width_m':row[13] if len(row)>13 else None}
    raise ValueError((trial['cars'],trial['gap_m'],trial['corner'],trial['dirty'],car,distance))

def main():
    data=json.loads((OUT/'trace.json').read_text())
    paired=defaultdict(dict)
    for t in data['trials']:
        paired[t['cars'],t['gap_m'],t['corner']][t['dirty']]=t
    rows=[]
    for (count,gap,corner),pair in paired.items():
        for i in range(1,count):
            row={'cars':count,'spacing_m':gap,'corner':corner,'car':i}
            for dirty,trial in pair.items():
                markers={k:at_position(trial,i,trial[k+'_m']) for k in ['entry','middle','exit','post_exit']}
                interior=[f['cars'][i] for f in trial['frames'] if trial['entry_m']<=f['cars'][i][0]<=trial['exit_m']]
                markers.update(corner_time_s=markers['exit']['t']-markers['entry']['t'],
                    gap_change_m=markers['exit']['gap_m']-markers['entry']['gap_m'],
                    minimum_speed_kph=min(r[1]*3.6 for r in interior),
                    mean_dirty_strength=st.mean(r[5] for r in interior),
                    maximum_planner_cost_kph=max((r[9]-r[8])*3.6 for r in interior),
                    mean_planner_cost_kph=st.mean((r[9]-r[8])*3.6 for r in interior),
                    traffic_limited_s=sum(r[2]-r[3]>.5 for r in interior)/data['sample_hz'])
                row['on' if dirty else 'off']=markers
            row['dirty_extra_corner_time_s']=row['on']['corner_time_s']-row['off']['corner_time_s']
            rows.append(row)
    summary=[]
    for count,gap in sorted(set((r['cars'],r['spacing_m']) for r in rows)):
        for car in range(1,count):
            group=[r for r in rows if (r['cars'],r['spacing_m'],r['car'])==(count,gap,car)]
            s={'cars':count,'spacing_m':gap,'car':car,
               'dirty_extra_corner_time_ms':1000*st.mean(r['dirty_extra_corner_time_s'] for r in group)}
            for mode in ['off','on']:
                s[mode]={k:st.mean(r[mode][k] for r in group) for k in ['gap_change_m','mean_dirty_strength','maximum_planner_cost_kph','mean_planner_cost_kph','traffic_limited_s']}
                for marker in ['entry','middle','exit','post_exit']:
                    s[mode][marker]={k:st.mean(r[mode][marker][k] for r in group) for k in ['gap_m','speed_kph','dirty','tow','tow_mask','planner_dirty_cost_kph','wake_lateral_m','wake_half_width_m'] if group[0][mode][marker][k] is not None}
            summary.append(s)
    leader_errors=[]
    for pair in paired.values():
        for marker in ['entry','middle','exit']:
            a=at_position(pair[False],0,pair[False][marker+'_m'])
            b=at_position(pair[True],0,pair[True][marker+'_m'])
            leader_errors.append(abs(a['t']-b['t']))
    result={'conditions':data['setup'],'summary':summary,'corners':rows,
        'contact_car_steps':sum(t['contact_car_steps'] for t in data['trials']),
        'wall_car_steps':sum(t['wall_car_steps'] for t in data['trials']),
        'max_lane':max(t['max_lane'] for t in data['trials']),
        'max_clean_leader_on_off_marker_time_difference_s':max(leader_errors)}
    (OUT/'analysis.json').write_text(json.dumps(result,indent=2))
    baseline_path=OUT/'before_path_wake/analysis.json'
    if baseline_path.exists():
        baseline=json.loads(baseline_path.read_text())
        comparison=[]
        for s in summary:
            old=next(x for x in baseline['summary'] if (x['cars'],x['spacing_m'],x['car'])==(s['cars'],s['spacing_m'],s['car']))
            comparison.append({'cars':s['cars'],'spacing_m':s['spacing_m'],'car':s['car'],
                'before_extra_corner_ms':old['dirty_extra_corner_time_ms'],
                'after_extra_corner_ms':s['dirty_extra_corner_time_ms'],
                'before_gap_change_m':old['on']['gap_change_m'],'after_gap_change_m':s['on']['gap_change_m'],
                'before_middle_exposure':old['on']['middle']['dirty'],'after_middle_exposure':s['on']['middle']['dirty']})
        old_trace=json.loads((OUT/'before_path_wake/trace.json').read_text())
        off_errors={}
        for a,b in zip(old_trace['trials'],data['trials']):
            assert (a['cars'],a['gap_m'],a['corner'],a['dirty'])==(b['cars'],b['gap_m'],b['corner'],b['dirty'])
            if a['dirty']:continue
            for fa,fb in zip(a['frames'],b['frames']):
                for ca,cb in zip(fa['cars'],fb['cars']):
                    for k,i in [('progress_m',0),('speed_mps',1),('tow_strength',4),('tow_speed_fraction',6)]:
                        off_errors[k]=max(off_errors.get(k,0),abs(ca[i]-cb[i]))
        (OUT/'comparison.json').write_text(json.dumps({'summary':comparison,'max_dirty_off_trace_difference':off_errors},indent=2))
    for s in summary:
        print(f"{s['cars']} cars spacing {s['spacing_m']} car {s['car']} extra corner ms {s['dirty_extra_corner_time_ms']:.2f}")
        for mode in ['off','on']:
            v=s[mode]
            print(mode,'gap delta',round(v['gap_change_m'],3),'dirty',round(v['mean_dirty_strength'],3),
                'planner mean/max kph',round(v['mean_planner_cost_kph'],3),round(v['maximum_planner_cost_kph'],3),
                'traffic seconds',round(v['traffic_limited_s'],3))
            print('entry/mid/exit',[(m,round(v[m]['gap_m'],3),round(v[m]['speed_kph'],3),round(v[m]['dirty'],3),round(v[m]['planner_dirty_cost_kph'],3)) for m in ['entry','middle','exit']])
        print('midcorner geometry',s['on']['middle'].get('wake_lateral_m'),s['on']['middle'].get('wake_half_width_m'))
    print('checks',{k:result[k] for k in result if k not in ['conditions','summary','corners']})
    import matplotlib
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    fig,axes=plt.subplots(1,2,figsize=(11,4.6))
    for label,count,car,colour in [('Pair follower',2,1,'#2378ad'),('Train middle',3,1,'#d26937'),('Train rear',3,2,'#348b58')]:
        ss=[s for s in summary if s['cars']==count and s['car']==car]
        axes[0].plot([s['spacing_m'] for s in ss],[s['dirty_extra_corner_time_ms'] for s in ss],'o-',label=label,color=colour)
        axes[1].plot([s['spacing_m'] for s in ss],[s['on']['middle']['dirty'] for s in ss],'o-',label=label,color=colour)
    axes[0].set(title='Extra corner time with dirty air',xlabel='Initial spacing (m)',ylabel='Milliseconds (on − off)')
    axes[1].set(title='Actual dirty-air exposure at mid-corner',xlabel='Initial spacing (m)',ylabel='Wake strength (0–1)',ylim=(-.02,1.02))
    for ax in axes: ax.grid(alpha=.2);ax.legend(fontsize=8);ax.set_xticks([20,40,60])
    fig.suptitle('Equal-pace AI · mean of Indy’s four turns · tow unchanged')
    fig.tight_layout();fig.savefig(OUT/'corner_dirty_air.png',dpi=160)
    if baseline_path.exists():
        fig,axes=plt.subplots(1,2,figsize=(11,4.6))
        pair=[x for x in comparison if x['cars']==2]
        xs=[x['spacing_m'] for x in pair]
        for prefix,label,colour in [('before','Original straight wake','#888888'),('after','New path wake','#2678ad')]:
            axes[0].plot(xs,[x[prefix+'_extra_corner_ms'] for x in pair],'o-',label=label,color=colour)
            axes[1].plot(xs,[x[prefix+'_gap_change_m'] for x in pair],'o-',label=label,color=colour)
        axes[0].set(title='Dirty-air cost: pair follower',xlabel='Initial spacing (m)',ylabel='Extra corner time (milliseconds)')
        axes[1].set(title='Follower gap change through corner',xlabel='Initial spacing (m)',ylabel='Metres (+ loses ground, − gains)')
        for ax in axes:ax.set_xticks(xs);ax.grid(alpha=.2);ax.legend(fontsize=8)
        axes[1].axhline(0,color='#333333',linewidth=.8)
        fig.suptitle('Same equal-pace encounters · mean of four Indy turns · tow unchanged')
        fig.tight_layout();fig.savefig(OUT/'before_after.png',dpi=160)

if __name__=='__main__':main()
