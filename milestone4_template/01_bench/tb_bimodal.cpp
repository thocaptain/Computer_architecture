#include "Vbimodal_branch_predictor.h"
#include "verilated.h"
#include <cstdint>
#include <cstdio>
int main(int argc,char **argv) {
    Verilated::commandArgs(argc,argv);
    Vbimodal_branch_predictor dut;
    unsigned checks=0;bool ok=true;
    auto check=[&](const char *name,bool condition){
        ++checks;if(!condition){ok=false;std::fprintf(stderr,"BIMODAL FAIL %s\n",name);}
    };
    auto tick=[&](){dut.i_clk=0;dut.eval();dut.i_clk=1;dut.eval();dut.i_clk=0;dut.eval();};
    auto lookup=[&](uint32_t pc){dut.i_pc=pc;dut.eval();};
    auto update=[&](uint32_t pc,uint32_t target,unsigned index,unsigned count){
        dut.i_update=1;dut.i_update_pc=pc;dut.i_update_target=target;
        dut.i_update_index=index;dut.i_update_count=count;tick();dut.i_update=0;dut.eval();
    };
    const uint32_t A=0x80000100u,B=0x80000200u,C=0x80000300u;
    // A/B collide in the 64-entry BTB but use distinct counters in the
    // 128-entry BHT. A/C alias in both tables, with distinct full PC tags.
    dut.i_clk=0;dut.i_rstn=0;dut.i_update=0;dut.i_update_pc=0;
    dut.i_update_target=0;dut.i_update_index=0;dut.i_update_count=0;
    lookup(A);tick();dut.i_rstn=1;dut.eval();
    check("cold miss and weak-not-taken initialization",!dut.o_hit && !dut.o_taken && dut.o_count==1 && dut.o_index==64);
    update(A,0x80000500u,64,2);lookup(A);
    check("one taken learns weak taken",dut.o_hit && dut.o_taken && dut.o_count==2 && dut.o_target==0x80000500u);
    update(A,0x80000500u,64,3);lookup(A);
    check("strong taken",dut.o_hit && dut.o_taken && dut.o_count==3);
    update(A,0x80000500u,64,2);lookup(A);
    check("one not-taken preserves taken direction",dut.o_taken && dut.o_count==2);
    update(A,0x80000500u,64,1);lookup(A);
    check("BTB hit may predict not taken",dut.o_hit && !dut.o_taken && dut.o_target==0x80000500u && dut.o_count==1);
    update(A,0x80000500u,64,0);lookup(A);
    check("strong not taken",dut.o_hit && !dut.o_taken && dut.o_count==0);
    dut.i_update_count=3;dut.i_update_index=64;tick();lookup(A);
    check("disabled update holds state",dut.o_count==0 && !dut.o_taken);
    lookup(B);
    update(A,0x80000500u,64,2);
    check("write uses carried fetch index, not current lookup PC",dut.o_index==0 && dut.o_count==1 && !dut.o_hit);
    lookup(A);check("carried-index destination updated",dut.o_count==2 && dut.o_hit && dut.o_taken);
    update(B,0x80000600u,0,3);lookup(B);
    check("colliding BTB entry replaced",dut.o_hit && dut.o_taken && dut.o_target==0x80000600u && dut.o_count==3);
    lookup(A);check("tag mismatch suppresses taken despite strong BHT",!dut.o_hit && !dut.o_taken && dut.o_count==2);
    lookup(C);check("untagged BHT shares history but BTB remains tagged",!dut.o_hit && dut.o_count==2 && !dut.o_taken);
    update(C,0x80000700u,64,1);lookup(C);
    check("replacement can predict not taken",dut.o_hit && !dut.o_taken && dut.o_target==0x80000700u);
    lookup(A);check("history alias visible with no false BTB hit",!dut.o_hit && !dut.o_taken && dut.o_count==1);
    lookup(A+4);check("other BHT entries are independent",dut.o_count==1 && dut.o_index==65 && !dut.o_hit);
    dut.i_rstn=0;tick();dut.i_rstn=1;lookup(B);
    check("reset invalidates BTB and resets trained history",!dut.o_hit && !dut.o_taken && dut.o_count==1);
    std::printf("BIMODAL %s checks=%u\n",ok?"PASS":"FAIL",checks);dut.final();return ok?0:1;
}
