from pathlib import Path
import subprocess,json,time
r=Path(__file__).resolve().parents[1]
out=r/'90_doc/config6_regression';out.mkdir(exist_ok=True)
commands=[['make','-s','test-bru','test-bimodal','test-gshare','test-tournament']]
commands += [['make','-s','lint',f'CONFIG={c}'] for c in range(1,7)]
commands += [['make','-s','test-all'],['make','-s','test-readme-all']]
rows=[]
for args in commands:
    name=' '.join(args[2:]);print('RUN',name,flush=True);start=time.monotonic()
    with (out/(str(len(rows))+'.log')).open('w') as log:
        code=subprocess.run(args,cwd=r/'03_sim',stdout=log,stderr=subprocess.STDOUT).returncode
    rows.append(dict(command=args,exit_code=code,seconds=round(time.monotonic()-start,2)))
    (out/'results.json').write_text(json.dumps(rows,indent=2))
    print('PASS' if not code else 'FAIL',name,flush=True)
    if code:raise SystemExit(code)
