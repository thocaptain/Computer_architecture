#!/usr/bin/env python3
"""Local directed/random RV32I program + independent sequential golden model.
Not an official TA ISA_TEST/MCU_TEST. Requires GNU RISC-V binutils.
"""
from pathlib import Path
import random, struct, subprocess
r = Path(__file__).resolve().parents[1]
p = r / '02_test/local'
rng = random.Random(4101)
source = (p / 'config1.S').read_text()
# Keep x8/x9/x18 as data/event/LED pointers. Write results through the event port.
regs = [1,2,3,4,5,6,7,10,11,12,13,14,15,16,17,19,20,21,22,23,24,25,26,27,28,29,30,31]
lines = []
for i in range(300):
    rd, a, b = (rng.choice(regs) for _ in range(3))
    op = rng.choice(['add','sub','xor','or','and','sll','srl','sra','slt','sltu',
                     'addi','xori','ori','andi','slti','sltiu','slli','srli','srai',
                     'lui','auipc','loadstore'])
    if op in ['add','sub','xor','or','and','sll','srl','sra','slt','sltu']:
        lines.append(f'{op} x{rd}, x{a}, x{b}')
    elif op in ['slli','srli','srai']:
        lines.append(f'{op} x{rd}, x{a}, {rng.randrange(32)}')
    elif op in ['lui','auipc']:
        lines.append(f'{op} x{rd}, {rng.randrange(1 << 20)}')
    elif op == 'loadstore':
        offset = rng.randrange(8) * 4 + 32
        lines += [f'sw x{a}, {offset}(s0)', f'lw x{rd}, {offset}(s0)']
    else:
        lines.append(f'{op} x{rd}, x{a}, {rng.randrange(-2048,2048)}')
    lines.append(f'sw x{rd}, 0(s1)')
lines += [f'sw x{i}, 0(s1)' for i in range(32)]
lines += ['sw zero, 8(s1)', '.word 0', '.word 0', '.word 0']
(p / 'config1_generated.S').write_text(source + '\n'.join(lines) + '\n')
def run(*args): subprocess.run(args, check=True)
run('riscv64-unknown-elf-as','-march=rv32i','-mabi=ilp32','-o',str(p/'config1.o'),str(p/'config1_generated.S'))
run('riscv64-unknown-elf-ld','-m','elf32lriscv','--no-relax','-Ttext=0x80000000','-e','_start','-o',str(p/'config1.elf'),str(p/'config1.o'))
run('riscv64-unknown-elf-objcopy','-O','binary',str(p/'config1.elf'),str(p/'config1.bin'))
raw=(p/'config1.bin').read_bytes()
words=struct.unpack('<'+'I'*(len(raw)//4),raw)
# Fill remainder with invalid encodings so a drained pipeline retires no extras.
(p/'config1.mem').write_text('\n'.join(f'{w:08x}' for w in words)+'\n@3fff\n00000000\n')
def sx(n,b): return n-(1<<b) if n & (1<<(b-1)) else n
def signed(n): return sx(n,32)
x=[0]*32; mem={}; events=[]; pc=0x80000000; count=branches=misses=0; ledr=0
for step in range(10000):
    ins=words[(pc-0x80000000)//4]
    op=ins&127; rd=(ins>>7)&31; f3=(ins>>12)&7; a=x[(ins>>15)&31]; b=x[(ins>>20)&31]; f7=ins>>25
    imm=sx(ins>>20,12); nxt=(pc+4)&0xffffffff; value=None; taken=False; halt=False
    if op == 0x37: value=ins&0xfffff000
    elif op == 0x17: value=pc+(ins&0xfffff000)
    elif op in (0x13,0x33):
        rhs=(imm&0xffffffff) if op==0x13 else b; shift=rhs&31
        if f3==0: value=a-rhs if op==0x33 and f7==32 else a+rhs
        elif f3==1: value=a<<shift
        elif f3==2: value=int(signed(a)<signed(rhs))
        elif f3==3: value=int(a<rhs)
        elif f3==4: value=a^rhs
        elif f3==5: value=signed(a)>>shift if f7==32 else a>>shift
        elif f3==6: value=a|rhs
        elif f3==7: value=a&rhs
    elif op == 0x03:
        addr=(a+imm)&0xffffffff; base=addr&~3
        word=mem.get(base,0)
        if base==0x40000000: word=ledr
        if base==0x40002000: word=0x12345
        width={0:8,1:16,2:32,4:8,5:16}[f3]
        value=(word>>((addr&3)*8))&((1<<width)-1)
        if f3 in (0,1): value=sx(value,width)
    elif op == 0x23:
        addr=(a+sx(((ins>>25)<<5)|((ins>>7)&31),12))&0xffffffff
        width={0:8,1:16,2:32}[f3]; mask=((1<<width)-1)<<((addr&3)*8)
        base=addr&~3; word=(mem.get(base,0)&~mask)|((b<<((addr&3)*8))&mask)
        mem[base]=word
        if base==0x40000000: ledr=word&0x3ffff
        if addr==0x4000f000: events.append(b)
        if addr==0x4000f008: halt=True
    elif op == 0x63:
        disp=sx(((ins>>31)<<12)|(((ins>>7)&1)<<11)|(((ins>>25)&63)<<5)|(((ins>>8)&15)<<1),13)
        taken={0:a==b,1:a!=b,4:signed(a)<signed(b),5:signed(a)>=signed(b),6:a<b,7:a>=b}[f3]
        if taken: nxt=(pc+disp)&0xffffffff
        branches+=1; misses+=int(taken)
    elif op == 0x6f:
        disp=sx(((ins>>31)<<20)|(((ins>>12)&255)<<12)|(((ins>>20)&1)<<11)|(((ins>>21)&1023)<<1),21)
        value=nxt; nxt=(pc+disp)&0xffffffff; branches+=1; misses+=1
    elif op == 0x67:
        value=nxt; nxt=((a+imm)&0xffffffff)&~1; branches+=1; misses+=1
    else: raise RuntimeError(f'Unsupported instruction {ins:08x} at {pc:08x}')
    if value is not None and rd: x[rd]=value&0xffffffff
    count+=1; pc=nxt
    if halt: break
else: raise RuntimeError('Reference program did not finish')
(p/'config1.expected').write_text(f'{count} {branches} {misses} {ledr}\n'+'\n'.join(str(v) for v in events)+'\n')
print(f'Golden model: {count} retired instructions, {branches} branches/jumps, {misses} mispredictions, {len(events)} events')
