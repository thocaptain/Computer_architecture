#!/usr/bin/env python3
"""Test the edited server reporter with an isolated mock, then lint its real-DUT wiring.
The original server bench_defines/tlib/programs are not present locally.
"""
from pathlib import Path
import subprocess,re,json,os
r=Path(__file__).resolve().parents[1]
f=r/'01_bench/branch_stats_fixture';out=r/'90_doc/branch_stats_validation';out.mkdir(exist_ok=True)
verilator='/home/lqhau/tools/oss-cad-suite/bin/verilator'
rows=[]
build_env=os.environ.copy();build_env['MAKEFLAGS']='CXX=g++-10'
for name,branches,misses,accuracy in [('normal',3,1,'66.67'),('zero',0,0,'0.00')]:
    work=r/'03_sim'/('obj_dir_branch_stats_'+name);work.mkdir(exist_ok=True)
    args=[verilator,'--binary','--timing','-Wno-fatal','-CFLAGS','-std=gnu++20','--top-module','tb_milestone3',
          '-I'+str(f),'-I'+str(r/'00_src'),str(f/'mock_milestone4.sv'),
          str(r/'00_src/tb_milestone3.sv'),'--Mdir',str(work)]
    if name=='zero':args.append('+define+BRANCH_STATS_ZERO')
    with (out/(name+'_build.log')).open('w') as log:
        subprocess.run(args,env=build_env,check=True,stdout=log,stderr=subprocess.STDOUT)
    proc=subprocess.run([str(work/'Vtb_milestone3')],cwd=work,text=True,capture_output=True,check=True)
    (out/(name+'_console.log')).write_text(proc.stdout+proc.stderr)
    report=(work/'test_report.txt').read_text()
    (out/(name+'_test_report.txt')).write_text(report)
    for label,value in [('Total instructions',5),('Total branches/jumps',branches),('Mispredictions',misses)]:
        assert re.search(re.escape(label)+r'\s*=\s*'+str(value)+r'\b',report),report
    assert re.search(r'Prediction accuracy\s*=\s*'+re.escape(accuracy)+r'\s*%',report),report
    assert 'RESULT = PASS' in report
    for line in report.splitlines():
        if any(key in line for key in ['Total branches/jumps','Mispredictions','Prediction accuracy']):
            assert line in proc.stdout
    rows.append(dict(case=name,status='PASS',instructions=5,branches=branches,mispredictions=misses,accuracy=accuracy))
    print(name,'PASS',branches,misses,accuracy,flush=True)
# Exact edited testbench + actual milestone4 RTL, using local include fixtures
# only to elaborate. This does not execute the unavailable official programs.
args=[verilator,'--lint-only','--timing','-Wno-fatal','--top-module','tb_milestone3',
      '-I'+str(f),'-f','filelist.f',str(r/'00_src/tb_milestone3.sv')]
with (out/'real_dut_lint.log').open('w') as log:
    subprocess.run(args,cwd=r/'03_sim',check=True,stdout=log,stderr=subprocess.STDOUT)
rows.append(dict(case='real_milestone4_wiring_lint',status='PASS'))
(out/'results.json').write_text(json.dumps(rows,indent=2))
print('real milestone4 wiring lint PASS',flush=True)
