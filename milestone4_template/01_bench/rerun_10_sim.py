from pathlib import Path
import json,os,subprocess,time,shutil
r=Path(__file__).resolve().parents[2];out=r/'milestone4_template/90_doc/readme_regression'
rows=json.loads((out/'results.json').read_text())
env=os.environ.copy();env['PATH']='/home/lqhau/tools/oss-cad-suite/bin:'+env['PATH']
for target in ['sim','run']:
    name='10_sim_'+target
    old=out/(name+'.log');saved=out/(name+'_initial.log')
    if not saved.exists():shutil.copy2(old,saved)
    start=time.monotonic()
    print('RERUN',name,flush=True)
    with old.open('w') as log:
        code=subprocess.run(['make','-s',target],cwd=r/'10_sim',env=env,stdout=log,stderr=subprocess.STDOUT).returncode
    row=next(x for x in rows if x['name']==name)
    row.update(exit_code=code,status='PASS' if code==0 else 'FAIL',seconds=round(time.monotonic()-start,2),
               note='Rebuilt with explicit Verilator compatibility-warning flags; initial logs retained')
    (out/'results.json').write_text(json.dumps(rows,indent=2))
    print(row['status'],name,flush=True)
    if code:raise SystemExit(code)
