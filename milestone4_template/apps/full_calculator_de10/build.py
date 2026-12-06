#!/usr/bin/env python3
"""Assemble the M3 calculator for M4 DE10 at 50 MHz; no simulation is run."""
from pathlib import Path
import subprocess,struct,hashlib
r=Path(__file__).resolve().parent
base=r/'full_calculator_50mhz'
def run(*args):subprocess.run(args,check=True)
run('riscv64-unknown-elf-as','-march=rv32i','-mabi=ilp32','-mno-relax','-o',str(base.with_suffix('.o')),str(base.with_suffix('.s')))
run('riscv64-unknown-elf-ld','-m','elf32lriscv','--no-relax','-Ttext=0x80000000','-e','_start','-o',str(base.with_suffix('.elf')),str(base.with_suffix('.o')))
run('riscv64-unknown-elf-objcopy','-O','binary','-j','.text',str(base.with_suffix('.elf')),str(base.with_suffix('.bin')))
data=base.with_suffix('.bin').read_bytes();assert len(data)%4==0 and len(data)<=65536
words=list(struct.unpack('<'+'I'*(len(data)//4),data))
image=''.join(f'{w:08x}\n' for w in words)+('00000013\n'*(16384-len(words)))
base.with_suffix('.mem').write_text(image)
listing=subprocess.check_output(['riscv64-unknown-elf-objdump','-d','-M','no-aliases',str(base.with_suffix('.elf'))])
base.with_suffix('.dis').write_bytes(listing)
print('Program bytes:',len(data),'IMEM image words:',16384,'entry: 0x80000000')
print('Image SHA256:',hashlib.sha256(image.encode()).hexdigest())
