"""Compare AI cadence without treating headless throughput as displayed FPS."""
import json
import statistics as st
from pathlib import Path
from analyze_indy_field_spread import analyse
from analyze_indy_corner_dirty_air import at_position

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'builds/ai_30hz_trial'

def main():
    result={'render':{},'behaviour':{},'corner':{},'checks':{}}
    for rate in [60,30]:
        path=OUT/f'render_{rate}.json'
        if path.exists():
            d=json.loads(path.read_text())
            result['render'][rate]={k:d[k] for k in ['ai_update_hz','ai_update_counts','mean_fps','mean_frame_ms','p95_frame_ms','p99_frame_ms','frames_over_33ms','median_physics_monitor_ms','median_process_monitor_ms']}
        for scenario in ['pack','clean']:
            path=OUT/f'{scenario}_{rate}.json'
            if not path.exists():continue
            trace=json.loads(path.read_text())
            d=analyse(path)
            d['ai_update_hz']=trace['ai_update_hz']
            d['ai_update_counts']=trace['ai_update_counts']
            d['contact_ai_updates']=sum(trace['contact_ai_updates'])
            d['wall_ai_updates']=sum(trace['wall_ai_updates'])
            d['edge_world_steps']=sum(trace['edge_steps'])
            d['max_offset_m']=max(trace['max_offsets_m'])
            d['unsupported_world_steps']=sum(trace['support_loss_steps'])
            startup=OUT/f'startup_{rate}.json'
            if startup.exists():
                early=json.loads(startup.read_text())
                d['support_flags_match_startup_control']=trace['support_loss_steps']==early['support_loss_steps']
            result['behaviour'][f'{scenario}_{rate}']=d
            print(scenario,rate,{k:d[k] for k in ['contact_ai_updates','wall_ai_updates','edge_world_steps','max_offset_m','unsupported_world_steps']})
            print('attempts/passes/aborts',*[sum(v[k] for v in d['drivers']) for k in ['attempts','passes','aborts']])
            print('lead changes',len(d['leader_changes']),'final gaps',d['gaps'][-1])
    for scenario in ['clean','pack']:
        before=result['behaviour'].get(f'{scenario}_60')
        after=result['behaviour'].get(f'{scenario}_30')
        if not before or not after:continue
        old={d['id']:d for d in before['drivers']}
        diffs=[]
        for d in after['drivers']:
            a,b=old[d['id']]['mean_lap_s'],d['mean_lap_s']
            if a is not None and b is not None:diffs.append({'id':d['id'],'lap_60_s':a,'lap_30_s':b,'delta_s':b-a})
        result[scenario+'_lap_comparison']=diffs
        print(scenario,'lap delta mean/median/max abs',st.mean(d['delta_s'] for d in diffs),st.median(d['delta_s'] for d in diffs),max(abs(d['delta_s']) for d in diffs))
    for k,v in result['render'].items():print('RENDER',k,v)
    for rate in [60,30]:
        path=OUT/f'corners_{rate}.json'
        if not path.exists():continue
        trace=json.loads(path.read_text())
        pairs={}
        for t in trace['trials']:pairs.setdefault((t['cars'],t['gap_m'],t['corner']),{})[t['dirty']]=t
        groups={}
        for (count,gap,corner),pair in pairs.items():
            for i in range(1,count):
                timings={}; gaps={}; exposure={}
                for dirty,t in pair.items():
                    a=at_position(t,i,t['entry_m']); b=at_position(t,i,t['exit_m']); m=at_position(t,i,t['middle_m'])
                    timings[dirty]=b['t']-a['t'];gaps[dirty]=b['gap_m']-a['gap_m'];exposure[dirty]=m['dirty']
                groups.setdefault((count,gap,i),[]).append({'cost_ms':(timings[True]-timings[False])*1000,'gap_change_m':gaps[True],'mid_exposure':exposure[True]})
        result['corner'][rate]=[{ 'cars':k[0],'initial_gap_m':k[1],'car':k[2],**{metric:st.mean(x[metric] for x in v) for metric in ['cost_ms','gap_change_m','mid_exposure']}} for k,v in groups.items()]
        print('CORNERS',rate,result['corner'][rate])
    for rate in [60,30]:
        checks={}
        for name,log,marker in [('formation',f'ai{rate}_start.log','INDY FIELD PASSED'),('pit_entry_quick',f'ai{rate}_pit_corrected.log','failures=[]')]:
            path=ROOT/'tmp'/log
            if path.exists():checks[name]=marker in path.read_text(errors='replace')
        result['checks'][rate]=checks
    (OUT/'analysis.json').write_text(json.dumps(result,indent=2))

if __name__=='__main__':main()
