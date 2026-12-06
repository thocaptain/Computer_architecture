#!/usr/bin/env python3
"""Rerun README.md commands on ORIGINAL workspace cores; keep logs separate.
These are legacy regressions, not evidence for Milestone 4 RTL.
"""
from pathlib import Path
import json, os, subprocess, time
repo=Path(__file__).resolve().parents[2]
out=repo/'milestone4_template/90_doc/readme_regression'
out.mkdir(parents=True,exist_ok=True)
verilator='/home/lqhau/tools/oss-cad-suite/bin/verilator'
commands=[]
for mode in range(6):
    for test in ['all_suit','riscv_card']:
        commands.append((f'mode{mode}_{test}',repo/'bench_CPU',
            ['make','-s','test',f'VERILATOR={verilator}',f'CORE_MODE={mode}',f'TEST={test}']))
for target in ['test-static-branch','test-control-redirect','test-cache-dirty',
               'test-cache-benchmark','test-lsu-axi-adapter','test-lsu-ddr3']:
    commands.append((target,repo/'bench_CPU',['make','-s',target,f'VERILATOR={verilator}']))
for target in ['sim','run']:
    commands.append((f'10_sim_{target}',repo/'10_sim',['make','-s',target]))
results=[]; env=os.environ.copy();env['PATH']=str(Path(verilator).parent)+':'+env['PATH']
for name,cwd,args in commands:
    start=time.monotonic()
    if name=='10_sim_run' and results[-1]['exit_code']:
        results.append(dict(name=name,exit_code=125,status='SKIPPED',seconds=0,
                            command=args,reason='10_sim build failed; do not run stale binary'))
        (out/'results.json').write_text(json.dumps(results,indent=2))
        continue
    print('RUN',name,flush=True)
    try:
        with (out/(name+'.log')).open('w') as log:
            proc=subprocess.run(args,cwd=cwd,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=1200)
        code=proc.returncode
    except subprocess.TimeoutExpired: code=124
    row=dict(name=name,exit_code=code,status='PASS' if code==0 else 'FAIL',
             seconds=round(time.monotonic()-start,2),command=args)
    results.append(row)
    (out/'results.json').write_text(json.dumps(results,indent=2))
    print(row['status'],name,row['seconds'],'seconds',flush=True)
raise SystemExit(int(any(row['exit_code'] for row in results)))
