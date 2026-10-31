"""Read-only line comparison; does not import NR2003 geometry into the game.

Plots use approximate normalized lap alignment, not shared world coordinates.
NR side files are interpolation bases, not assumed road edges/fixed pass lanes.
"""
import argparse,collections,csv,hashlib,json,math,statistics,struct
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]


def stats(values):
    ordered=sorted(values)
    return dict(min=min(values),p10=ordered[int((len(values)-1)*.1)],
                median=statistics.median(values),p90=ordered[int((len(values)-1)*.9)],max=max(values))


def read_lp(path):
    raw=path.read_bytes()
    version,count=struct.unpack_from('<II',raw)
    if version!=0x10003 or len(raw)!=8+24*count: raise ValueError('unexpected LP layout: '+str(path))
    rows=list(struct.iter_unpack('<6f',raw[8:]))
    if not all(math.isfinite(v) for row in rows for v in row): raise ValueError('nonfinite LP')
    return rows,hashlib.sha256(raw).hexdigest()


def summarize_logs(directory,output):
    latest={}
    for f in directory.glob('*.jsonl'):
        car=f.stem.rsplit('_',1)[0]
        if car not in latest or f.stat().st_mtime>latest[car].stat().st_mtime: latest[car]=f
    chosen=collections.Counter();rejections=collections.Counter();states=collections.Counter();modes=collections.Counter()
    count=0;gaps=[]
    for f in latest.values():
        for line in f.read_text().splitlines():
            try: row=json.loads(line)
            except ValueError: continue # A currently open log can end mid-row.
            if row.get('type')!='decision': continue
            count+=1; modes[row.get('mode','unknown')]+=1
            chosen[str(row['decision']['chosen_lane'])]+=1
            states[row['legacy_state']]+=1
            for candidate in row['decision']['candidates']:
                if candidate['rejection']: rejections[str(candidate['lane'])+'|'+candidate['rejection']]+=1
            positive=[e['gap_m'] for e in row['encounters'] if e['gap_m']>0]
            if positive: gaps.append(min(positive))
    result=dict(source_files=[str(f) for f in latest.values()],decision_rows=count,modes=modes,
                proposed_lanes=chosen,candidate_rejections=rejections,legacy_states=states,
                median_nearest_ahead_any_lane_m=statistics.median(gaps) if gaps else None,
                limitations='Latest file per car, all available decision rows. Proposed choices are not confirmed applied choices; final viability/clearance can veto. Nearest-ahead gaps mix all lanes; no causal race-quality claim.')
    (output/'run_decisions.json').write_text(json.dumps(result,indent=2)+'\n')
    print('RUN SUMMARY',json.dumps({k:v for k,v in result.items() if k!='source_files'},indent=2))


def compare(source,output):
    output.mkdir(parents=True,exist_ok=True)
    nr={};hashes={}
    for name in ('race','minrace','maxrace'): nr[name],hashes[name]=read_lp(source/(name+'.lp'))
    n=len(nr['race'])
    if not all(len(v)==n for v in nr.values()): raise ValueError('unaligned NR files')
    lower=[x[2] for x in nr['minrace']];upper=[x[2] for x in nr['maxrace']];race=[x[2] for x in nr['race']]
    spans=[b-a for a,b in zip(lower,upper)]
    if min(spans)<=0: raise ValueError('nonpositive NR interpolation width')
    fraction=[(r-a)/w for r,a,w in zip(race,lower,spans)]
    folder=ROOT/'content/tracks/indianapolis/ai'
    corridor=json.loads((folder/'racing_corridor.json').read_text())
    count=len(corridor['reference_points'])-1
    ours={name:[] for name in ('race','inside','outside')};widths=[];gaps={name:[] for name in ('inside','outside')}
    for i in range(count):
        a,b=corridor['inner'][i],corridor['outer'][i]
        dx,dz=b[0]-a[0],b[2]-a[2];square=dx*dx+dz*dz
        widths.append(math.sqrt(square))
        for name,key in [('race','reference_points'),('inside','inside'),('outside','outside')]:
            p=corridor[key][i]
            outward=((p[0]-a[0])*dx+(p[2]-a[2])*dz)/square
            ours[name].append(1-outward)
        for name in gaps: gaps[name].append(math.dist(corridor['reference_points'][i],corridor[name][i]))
    span_godot=[math.dist(corridor['inside'][i],corridor['outside'][i]) for i in range(count)]
    report=dict(nr_samples=n,godot_unique_stations=count,nr_sha256=hashes,
        alignment='Approximate normalized lap; NR min-to-max compared with Godot outer-to-inner; no decoded shared NR circuit geometry',
        nr_lateral_unit='native file units; not fitted to Godot metres',
        nr_race_position_fraction=stats(fraction),godot_race_position_fraction=stats(ours['race']),
        nr_race_outside_basis=sum(not 0<=f<=1 for f in fraction),
        nr_basis_span_native=stats(spans),godot_bounds_width_m=stats(widths),
        godot_pass_groove_separation_m=stats(span_godot),
        godot_race_to_inside_m=stats(gaps['inside']),godot_race_to_outside_m=stats(gaps['outside']),
        groove_speed_configuration=json.loads((folder/'groove_speed.json').read_text()))
    (output/'comparison.json').write_text(json.dumps(report,indent=2)+'\n')
    with (output/'nr_lateral.csv').open('w',newline='') as f:
        writer=csv.writer(f);writer.writerow(['lap_fraction','minrace_native','race_native','maxrace_native','race_basis_fraction'])
        writer.writerows((i/(n-1),lower[i],race[i],upper[i],fraction[i]) for i in range(n))
    with (output/'godot_lateral.csv').open('w',newline='') as f:
        writer=csv.writer(f);writer.writerow(['lap_fraction','race_inward_fraction','inside_inward_fraction','outside_inward_fraction','bounds_width_m'])
        writer.writerows((i/count,ours['race'][i],ours['inside'][i],ours['outside'][i],widths[i]) for i in range(count))
    import matplotlib
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    fig,axes=plt.subplots(3,1,figsize=(12,10),sharex=True,layout='constrained')
    x=[100*i/(n-1) for i in range(n)];gx=[100*i/count for i in range(count)]
    axes[0].plot(x,fraction,label='NR2003 RACE within MIN/MAX',lw=1.6)
    axes[0].plot(gx,ours['race'],label='Godot RACE within corridor',lw=1.6)
    axes[0].axhline(.78,color='green',ls=':',label='Godot inside passing groove')
    axes[0].axhline(.22,color='red',ls=':',label='Godot outside passing groove')
    axes[0].set_ylabel('Relative position\n0 outer / 1 inner')
    axes[0].set_title('Indianapolis AI line comparison — approximate lap alignment')
    for name,values in [('MINRACE',lower),('RACE',race),('MAXRACE',upper)]: axes[1].plot(x,values,label=name,lw=1.4)
    axes[1].set_ylabel('NR2003 lateral\n(native file units)')
    for name,values in ours.items(): axes[2].plot(gx,[(v-.5)*w for v,w in zip(values,widths)],label=name.upper(),lw=1.4)
    axes[2].set_ylabel('Godot inward position\nfrom corridor midpoint (m)')
    axes[2].set_xlabel('Normalized lap (%) — not a surveyed common coordinate system')
    for ax in axes:
        ax.grid(alpha=.25);ax.legend(loc='upper right',fontsize=8);ax.set_xlim(0,100)
    fig.savefig(output/'line_comparison.png',dpi=140);plt.close(fig)
    print(json.dumps(report,indent=2))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path,default=Path(r'C:\Papyrus\NASCAR Racing 2003 Season\tracks\indianapolis'))
    parser.add_argument('--output',type=Path,default=ROOT/'builds/indy_line_comparison')
    parser.add_argument('--logs',type=Path,help='Optional live experiment log folder; analyze latest file per car')
    args=parser.parse_args();compare(args.source,args.output)
    if args.logs: summarize_logs(args.logs,args.output)
