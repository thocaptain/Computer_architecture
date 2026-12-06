# DE10 50 MHz / M4 SDRAM backend: exercise the currently mapped 16 KiB.
# LEDR[7:0] (virtual green LEDs): 01 running, 55 PASS, AA FAIL.
.option norvc
.option norelax
.section .text
.globl _start
_start:
    lui s0, 0x84000
    li s1, 0x84004000
    lui s2, 0x40000
    li t0, 1
    sw t0, 4(s2)
restart:
    li s3, 0x55aa33cc
pattern_pass:
    mv t0, s0
fill:
    xor t1, t0, s3
    sw t1, 0(t0)
    addi t0, t0, 4
    bltu t0, s1, fill
    mv t0, s0
verify:
    lw t1, 0(t0)
    xor t2, t0, s3
    bne t1, t2, fail
    addi t0, t0, 4
    bltu t0, s1, verify
    li t0, 0x55aa33cc
    bne s3, t0, byte_test
    not s3, s3
    j pattern_pass
byte_test:
    # Preserve untouched bytes, signed and unsigned loads, and load-use paths.
    li t0, 0x12345678
    sw t0, 0(s0)
    li t1, 0x80
    sb t1, 1(s0)
    li t2, 0x12348078
    lw t3, 0(s0)
    bne t2, t3, fail
    lb t2, 1(s0)
    li t3, -128
    bne t2, t3, fail
    lbu t2, 1(s0)
    bne t2, t1, fail
    li t1, 0x8001
    sh t1, 2(s0)
    lw t2, 0(s0)
    li t3, 0x80018078
    bne t2, t3, fail
    lh t2, 2(s0)
    li t3, -32767
    bne t2, t3, fail
    lhu t2, 2(s0)
    bne t2, t1, fail
    li t0, 0x55
    sw t0, 4(s2)
    j restart
fail:
    li t0, 0xaa
    sw t0, 4(s2)
hang:
    j hang
