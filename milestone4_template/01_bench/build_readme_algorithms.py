#!/usr/bin/env python3
from pathlib import Path
import re,struct,subprocess
repo=Path(__file__).resolve().parents[2]
out=repo/'milestone4_template/02_test/readme/generated'
out.mkdir(parents=True,exist_ok=True)
s=(repo/'02_test/asm/all_suit.s').read_text()
s='.option norvc\n.option norelax\n.text\n.globl main\n'+s
s=re.sub(r'(lui\s+(?:sp|t0),\s*)0x4\b',r'\g<1>0x84002',s)
s=re.sub(r'(lui\s+s0,\s*)0x2\b',r'\g<1>0x84000',s)
s=re.sub(r'(lui\s+t0,\s*)0x7\b',r'\g<1>0x40000',s)
s=s.replace('sw   t1, 16(t0)','sw   t1, 4(t0)')
base=out/'all_suit'
base.with_suffix('.s').write_text(s)
def run(*args):subprocess.run(args,check=True)
run('riscv64-unknown-elf-as','-march=rv32i','-mabi=ilp32','-o',str(base.with_suffix('.o')),str(base.with_suffix('.s')))
run('riscv64-unknown-elf-ld','-m','elf32lriscv','--no-relax','-Ttext=0x80000000','-e','main','-o',str(base.with_suffix('.elf')),str(base.with_suffix('.o')))
run('riscv64-unknown-elf-objcopy','-O','binary','-j','.text',str(base.with_suffix('.elf')),str(base.with_suffix('.bin')))
data=base.with_suffix('.bin').read_bytes();words=struct.unpack('<'+'I'*(len(data)//4),data)
base.with_suffix('.mem').write_text('\n'.join(f'{v:08x}' for v in words)+'\n@3fff\n00000000\n')
print('Adapted all_suit to M4 IMEM/DMEM/MMIO addresses; algorithm/checks unchanged.')
