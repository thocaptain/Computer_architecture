.option norvc
.option norelax
.section .text
.globl _start
_start:
    lui s0, 0x84000
    lui s1, 0x4000f
    lui s2, 0x40000
    # Immediate RAW and dependent store data/address.
    addi t0, zero, 17
    add t1, t0, t0
    sub t2, t1, t0
    sw t2, 0(s1)
    # Producer in MEM and WB, plus independent instructions between.
    addi t0, zero, 23
    addi t3, zero, 9
    add t1, t0, t3
    sw t1, 0(s1)
    addi t0, zero, 31
    addi t3, zero, 7
    addi t4, zero, 8
    add t1, t0, t4
    sw t1, 0(s1)
    addi zero, zero, 99
    addi t0, zero, 5
    sw t0, 0(s1)
    addi t0, s0, 16
    sw t1, 0(t0)
    lw t2, 0(t0)
    add t3, t2, t2
    sw t3, 0(s1)
    # Byte/half/word selection, signed/unsigned load-use.
    li t0, 0x80ff7f01
    sw t0, 0(s0)
    lb t1, 3(s0)
    addi t2, t1, 1
    sw t2, 0(s1)
    lbu t1, 3(s0)
    sw t1, 0(s1)
    lh t1, 2(s0)
    sw t1, 0(s1)
    lhu t1, 2(s0)
    sw t1, 0(s1)
    lb t1, 0(s0)
    lb t2, 1(s0)
    lb t3, 2(s0)
    add t4, t1, t2
    add t4, t4, t3
    sw t4, 0(s1)
    addi t0, zero, -1
    sb t0, 1(s0)
    sh t0, 2(s0)
    lw t1, 0(s0)
    sw t1, 0(s1)
    # Store-load dependency and response selection across devices.
    addi t0, zero, 85
    sw t0, 0(s2)
    lw t1, 0(s2)
    lw t2, 0(s0)
    lw t3, 0(s2)
    sw t1, 0(s1)
    sw t2, 0(s1)
    sw t3, 0(s1)
    lui t0, 0x40002
    lw t1, 0(t0)
    sw t1, 0(s1)
    lui t0, 0x50000
    lw t1, 0(t0)
    sw t1, 0(s1)
    # Taken branch: both younger stores must be killed.
    addi t0, zero, 1
    beq t0, t0, taken
    sw zero, 0(s1)
    sw zero, 0(s2)
taken:
    bne t0, t0, bad
    addi t0, zero, -1
    blt t0, zero, signed_taken
    sw zero, 0(s1)
    sw zero, 0(s2)
signed_taken:
    bge t0, zero, bad
    bltu t0, zero, bad
    bgeu t0, zero, unsigned_taken
    sw zero, 0(s1)
    sw zero, 0(s2)
unsigned_taken:
    # Every branch condition, both outcomes.
    beq zero, t0, bad
    bne t0, zero, bne_taken
    sw zero, 0(s1)
    sw zero, 0(s2)
bne_taken:
    blt zero, t0, bad
    bge zero, t0, bge_taken
    sw zero, 0(s1)
    sw zero, 0(s2)
bge_taken:
    bltu zero, t0, bltu_taken
    sw zero, 0(s1)
    sw zero, 0(s2)
bltu_taken:
    bgeu zero, t0, bad
    addi t0, zero, 7
loop:
    addi t0, t0, -1
    bne t0, zero, loop
    sw t0, 0(s1)
    # Redirect overlaps RAW in wrong-path ID: redirect must win.
    jal t0, direct_target
    add t1, t0, t0
    sw zero, 0(s1)
direct_target:
    sw t0, 0(s1)
    auipc t2, 0
    sw t2, 0(s1)
    la t0, indirect_target
    ori t0, t0, 1
    jalr t1, 0(t0)
    add t2, t1, t1
    sw zero, 0(s1)
indirect_target:
    sw t1, 0(s1)
    jal zero, random_start
bad:
    sw zero, 0(s1)
    jal zero, bad
random_start:
