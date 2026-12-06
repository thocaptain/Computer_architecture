#include "Vrv32i_pipeline.h"
#include "verilated.h"
#include <cstdint>
#include <cstdio>
#include <vector>
#include <utility>
#include <map>
#ifndef TEST_CONFIG
#define TEST_CONFIG 1
#endif
// Architectural encoders and a synchronous external-memory model. Assertions
// check visible results and cycle stalls, without reading internal RTL signals.
static uint32_t addi(unsigned d, unsigned a, int n) {
    return (uint32_t(n)&4095)<<20 | a<<15 | d<<7 | 0x13;
}
static uint32_t add(unsigned d, unsigned a, unsigned b) {
    return b<<20 | a<<15 | d<<7 | 0x33;
}
static uint32_t load(unsigned d, unsigned a, int n, unsigned f=2) {
    return (uint32_t(n)&4095)<<20 | a<<15 | f<<12 | d<<7 | 3;
}
static uint32_t store(unsigned b, unsigned a, int n) {
    unsigned imm=unsigned(n)&4095;
    return (imm>>5)<<25 | b<<20 | a<<15 | 2<<12 | (imm&31)<<7 | 0x23;
}
static uint32_t beq(unsigned a, unsigned b, unsigned n) {
    return ((n>>12)&1)<<31 | ((n>>5)&63)<<25 | b<<20 | a<<15 |
           ((n>>1)&15)<<8 | ((n>>11)&1)<<7 | 0x63;
}
static uint32_t jal(unsigned d, unsigned n) {
    return ((n>>20)&1)<<31 | ((n>>1)&1023)<<21 | ((n>>11)&1)<<20 |
           ((n>>12)&255)<<12 | d<<7 | 0x6f;
}
static bool check(const char *name, std::vector<uint32_t> code,
                  unsigned instructions, unsigned stall1, unsigned stall2,
                  std::vector<std::pair<uint32_t,uint32_t>> writes,
                  unsigned branches=0, unsigned misses=0) {
    Vrv32i_pipeline dut;
    dut.i_clk=0; dut.i_rstn=0; dut.i_imem_rdata=0; dut.i_dmem_rdata=0;
    std::map<uint32_t,uint32_t> memory;
    memory[0]=11;
    unsigned retired=0, stalls=0, br=0, mis=0, wi=0;
    for (unsigned cycle=0;cycle<200;++cycle) {
        dut.i_clk=0; dut.i_rstn=cycle>=3; dut.eval();
        uint32_t next_inst=dut.i_imem_rdata, next_data=dut.i_dmem_rdata;
        if (dut.i_rstn) {
            stalls+=!dut.o_imem_rden;
            retired+=dut.o_db_valid; br+=dut.o_db_branch; mis+=dut.o_db_mispred;
            if (dut.o_imem_rden) {
                uint32_t index=(dut.o_imem_addr-0x80000000u)/4;
                next_inst=index<code.size()?code[index]:0;
            }
            if (dut.o_dmem_rden) next_data=memory[dut.o_dmem_addr&~3u];
            if (dut.o_dmem_wren) {
                if (wi>=writes.size() || dut.o_dmem_addr!=writes[wi].first ||
                    dut.o_dmem_wdata!=writes[wi].second || dut.o_dmem_bmsk!=15) {
                    std::fprintf(stderr,"FAIL %s: store %u got [%08x]=%08x\n",
                        name,wi,dut.o_dmem_addr,dut.o_dmem_wdata); return false;
                }
                memory[dut.o_dmem_addr]=dut.o_dmem_wdata; ++wi;
            }
        }
        // The core captures the OLD response at this edge; memories update
        // their outputs after it, just like nonblocking synchronous RAM reads.
        dut.i_clk=1; dut.eval();
        dut.i_imem_rdata=next_inst; dut.i_dmem_rdata=next_data; dut.eval();
        if (retired>=instructions) {
            unsigned want_stalls=TEST_CONFIG==1?stall1:stall2;
            if (retired!=instructions || stalls!=want_stalls || wi!=writes.size() ||
                br!=branches || mis!=misses) {
                std::fprintf(stderr,"FAIL %s: retired=%u stalls=%u/%u stores=%u br=%u mis=%u\n",
                    name,retired,stalls,want_stalls,wi,br,mis); return false;
            }
            std::printf("CONFIG%d %s PASS: %u stalls\n",TEST_CONFIG,name,stalls);
            dut.final(); return true;
        }
    }
    std::fprintf(stderr,"FAIL %s: timeout\n",name); return false;
}
int main(int argc,char **argv) {
    Verilated::commandArgs(argc,argv);
    bool ok=true;
    ok &= check("ALU-use/store-data", {addi(1,0,5),add(2,1,1),store(2,0,4)},
                3,6,0,{{4,10}});
    ok &= check("load-use", {load(1,0,0),add(2,1,1),store(2,0,4)},
                3,6,1,{{4,22}});
    ok &= check("MEM-over-WB-priority", {addi(1,0,3),addi(1,0,7),add(2,1,1),store(2,0,4)},
                4,6,0,{{4,14}});
    ok &= check("WB-to-ID", {addi(1,0,5),addi(3,0,1),addi(4,0,2),add(2,1,1),store(2,0,4)},
                5,4,0,{{4,10}});
    ok &= check("load-overwrites-older-result", {addi(1,0,3),load(1,0,0),add(2,1,1),store(2,0,4)},
                4,6,1,{{4,22}});
    ok &= check("load-to-store-address", {load(1,0,0),store(0,1,1)},
                2,3,1,{{12,0}});
    ok &= check("load-to-store-data", {load(1,0,0),store(1,0,4)},
                2,3,1,{{4,11}});
    ok &= check("load-to-branch", {load(1,0,0),beq(1,1,12),store(0,0,8),store(0,0,12),store(1,0,4)},
                3,3,1,{{4,11}},1,1);
    ok &= check("x0-not-a-dependency", {load(0,0,0),add(2,0,0),store(2,0,4)},
                3,3,0,{{4,0}});
    // Immediate 1 overlaps the rs2 field but is not a source register.
    ok &= check("immediate-not-a-source", {load(1,0,0),addi(2,0,1),store(2,0,4)},
                3,3,0,{{4,1}});
    ok &= check("dual-source-MEM-and-WB", {addi(1,0,5),addi(2,0,9),add(3,1,2),store(3,0,4)},
                4,6,0,{{4,14}});
    // In CONFIG=1 the correct-target store waits one cycle for the link in WB.
    ok &= check("redirect-over-wrong-path-RAW", {jal(1,12),add(2,1,1),store(0,0,8),store(1,0,4)},
                2,1,0,{{4,0x80000004u}},1,1);
    // Repeated backward branch warms the BTB; loop exit is a taken-prediction
    // miss. CONFIG3/4 see 2 misses; G-share trains separate histories and sees 3.
    ok &= check("BTB-cold-warm-and-loop-exit",
                {addi(1,0,4),addi(1,1,-1),beq(1,0,unsigned(-4)) | (1u<<12),store(1,0,4)},
                10,15,0,{{4,0}},4,TEST_CONFIG>=5?3:(TEST_CONFIG>=3?2:3));
    if (TEST_CONFIG >= 3) {
        // Repeated not-taken BEQ becomes a BTB hit. Static taken keeps getting
        // it wrong; bimodal learns not taken while the loop's JAL stays taken.
        ok &= check("learn-mostly-not-taken",
            {addi(1,0,4),beq(1,0,16),addi(1,1,-1),jal(0,unsigned(-8)),store(0,0,8),store(1,0,4)},
            15,0,0,{{4,0}},9,TEST_CONFIG>=4?2:4);
    }
    return ok?0:1;
}
