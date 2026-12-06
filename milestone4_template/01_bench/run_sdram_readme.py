#!/usr/bin/env python3
"""Run existing README ISA/all_suit images through the physical SDRAM model."""
from pathlib import Path
import argparse,csv,re,subprocess,time
p=argparse.ArgumentParser();p.add_argument('--config',type=int,default=1);a=p.parse_args()
r=Path(__file__).resolve().parents[1];sim=r/'03_sim'
exe=sim/f'obj_dir_sdram_readme{a.config}/Vtb_sdram_readme'
out=r/'90_doc'/f'sdram_readme_config{a.config}';out.mkdir(exist_ok=True)
with (r/'02_test/readme/generated/manifest.tsv').open() as f:
    rows=list(csv.reader(f,delimiter='\t'))[1:]
cases=[['all_suit','algorithms','TEST','../02_test/readme/generated/all_suit.mem','16383','2000000','']]+rows
results=[];passed=failed=unsupported=0
for row in cases:
    name,group,status,image,expected,limit=row[:6]
    if status=='UNSUPPORTED':
        unsupported+=1;results.append(dict(case=name,status='UNSUPPORTED'));continue
    log=out/(name+'.log');start=time.monotonic()
    try:
        with log.open('w') as f:
            proc=subprocess.run([str(exe),'+M4_PROG='+image,'+M4_EXPECT='+expected,
                '+M4_LIMIT='+str(max(1000000,int(limit)*50))],cwd=sim,stdout=f,stderr=subprocess.STDOUT,timeout=180)
        code=proc.returncode
    except subprocess.TimeoutExpired:code=124
    text=log.read_text();match=re.search(r'SDRAM_CASE PASS (.+)',text)
    result=dict(case=name,status='PASS' if code==0 and match else 'FAIL')
    if match:
        result.update({k:int(v) for k,v in re.findall(r'(\w+)=(\d+)',match.group(1))})
    result['seconds']=round(time.monotonic()-start,3);results.append(result)
    if result['status']=='PASS':passed+=1
    else:failed+=1
    print(name,result['status'],flush=True)
    if code!=0:print('\n'.join(text.splitlines()[-8:]),flush=True)
fields=['case','status','config','cycles','instructions','branches','mispredictions','loads','stores','reads','writes','refreshes','seconds']
with (out/'results.csv').open('w',newline='') as f:
    writer=csv.DictWriter(f,fieldnames=fields);writer.writeheader();writer.writerows(results)
summary=f'SDRAM README CONFIG={a.config} PASS={passed} FAIL={failed} UNSUPPORTED={unsupported}'
(out/'summary.txt').write_text(summary+'\n');print(summary,flush=True)
raise SystemExit(int(failed!=0))
