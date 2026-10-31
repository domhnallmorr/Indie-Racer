import json
import statistics as st
from pathlib import Path
from analyze_indy_field_spread import analyse
from analyze_indy_corner_dirty_air import at_position

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'builds/ai_planning_30hz_trial'
BASE=ROOT/'builds/ai_30hz_trial'

def main():
    result={'render':{},'behaviour':{},'lap_comparison':{}}
    for mode in ['baseline','strict','guarded']:
        path=OUT/f'render_{mode}.json'
        if path.exists():
            d=json.loads(path.read_text())
            result['render'][mode]={k:d[k] for k in ['mean_fps','mean_frame_ms','p95_frame_ms','p99_frame_ms','frames_over_33ms','ai_update_hz','ai_update_counts','speed_plan_hz','steering_plan_hz','speed_plan_updates','steering_plan_updates','planning_full_rate_safety']}
            print('RENDER',mode,result['render'][mode])
        for scenario in ['pack','clean']:
            path=OUT/f'{scenario}_{mode}.json'
            if mode=='baseline' and not path.exists():path=BASE/f'{scenario}_60.json'
            if not path.exists():continue
            trace=json.loads(path.read_text());d=analyse(path)
            for key in ['ai_update_hz','ai_update_counts','speed_plan_updates','steering_plan_updates','planning_full_rate_safety','speed_plan_hz','steering_plan_hz']:
                if key in trace:d[key]=trace[key]
            d['contact_ai_updates']=sum(trace['contact_ai_updates']);d['wall_ai_updates']=sum(trace['wall_ai_updates'])
            d['edge_world_steps']=sum(trace['edge_steps']);d['maximum_offset_m']=max(trace['max_offsets_m'])
            d['unsupported_world_steps']=sum(trace['support_loss_steps'])
            result['behaviour'][f'{scenario}_{mode}']=d
            print('BEHAVIOUR',scenario,mode,{k:d[k] for k in ['contact_ai_updates','wall_ai_updates','edge_world_steps','maximum_offset_m','unsupported_world_steps']})
            print('attempts/passes/aborts',*[sum(v[k] for v in d['drivers']) for k in ['attempts','passes','aborts']])
            if 'speed_plan_updates' in d:print('speed/steering rates',*[round(st.mean(d[k])/trace['seconds'],3) for k in ['speed_plan_updates','steering_plan_updates']])
    for scenario in ['clean','pack']:
        baseline=result['behaviour'].get(f'{scenario}_baseline')
        if not baseline:continue
        before={d['id']:d['mean_lap_s'] for d in baseline['drivers']}
        for mode in ['strict','guarded']:
            after=result['behaviour'].get(f'{scenario}_{mode}')
            if not after:continue
            diffs=[{'id':d['id'],'baseline_lap_s':before[d['id']],'trial_lap_s':d['mean_lap_s'],'delta_s':d['mean_lap_s']-before[d['id']]} for d in after['drivers'] if d['mean_lap_s'] and before[d['id']]]
            result['lap_comparison'][f'{scenario}_{mode}']=diffs
            print('LAP DELTA',scenario,mode, 'mean',st.mean(d['delta_s'] for d in diffs),'max abs',max(abs(d['delta_s']) for d in diffs))
    result['corner']={}
    baseline_corner=OUT/'corners_baseline.json'
    if not baseline_corner.exists():baseline_corner=BASE/'corners_60.json'
    for mode,path in [('baseline',baseline_corner),('strict',OUT/'corners_strict.json')]:
        if not path.exists():continue
        trace=json.loads(path.read_text());groups={}
        for t in trace['trials']:
            if t['cars']==2:groups.setdefault(t['gap_m'],{}).setdefault(t['corner'],{})[t['dirty']]=t
        summary=[]
        for gap,corners in groups.items():
            costs=[];changes=[]
            for pair in corners.values():
                times={}
                for dirty,t in pair.items():
                    a=at_position(t,1,t['entry_m']);b=at_position(t,1,t['exit_m'])
                    times[dirty]=b['t']-a['t']
                    if dirty:changes.append(b['gap_m']-a['gap_m'])
                costs.append((times[True]-times[False])*1000)
            summary.append({'initial_gap_m':gap,'extra_corner_ms':st.mean(costs),'gap_change_m':st.mean(changes)})
        result['corner'][mode]={'pair_summary':summary,'contact_car_steps':sum(t['contact_car_steps'] for t in trace['trials']),'wall_car_steps':sum(t['wall_car_steps'] for t in trace['trials'])}
        print('CORNER',mode,result['corner'][mode])
    result['checks']={}
    for name,log,marker in [('pit_entry_quick','plan_strict_pit.log','failures=[]'),('formation','plan_strict_start.log','INDY FIELD PASSED')]:
        path=ROOT/'tmp'/log
        if path.exists():result['checks'][name]=marker in path.read_text(errors='replace')
    (OUT/'analysis.json').write_text(json.dumps(result,indent=2))

if __name__=='__main__':main()
