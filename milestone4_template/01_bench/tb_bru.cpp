#include "Vbru.h"
#include "verilated.h"
#include <cstdint>
#include <cstdio>
#include <utility>
#include <vector>
int main(int argc,char **argv) {
    Verilated::commandArgs(argc,argv);
    Vbru dut;
    dut.i_pc=0x80000100u;dut.i_alu_data=0x80000200u;
    dut.i_prd_hit=0;dut.i_prd_pc=0x80000104u;
    dut.i_prd_count=1;dut.i_prd_index=37;
    unsigned checks=0;bool ok=true;
    auto check=[&](const char *name,bool condition) {
        ++checks;
        if(!condition) {std::fprintf(stderr,"BRU FAIL: %s op=%u\n",name,dut.i_bru_op);ok=false;}
    };
    std::vector<std::pair<uint32_t,uint32_t>> operands={
        {0xffffffffu,1u},{0x80000000u,0x7fffffffu},{1u,0xffffffffu},{7u,7u},{0u,1u}};
    // Table 8 codes 1..6 are beq,bne,blt,bge,bltu,bgeu.
    for (unsigned op=1;op<=6;++op) for(auto pair:operands) {
        dut.i_bru_op=op;dut.i_rs1_data=pair.first;dut.i_rs2_data=pair.second;
        uint32_t a=pair.first,b=pair.second;
        bool conditions[]={a==b,a!=b,int32_t(a)<int32_t(b),int32_t(a)>=int32_t(b),a<b,a>=b};
        bool taken=conditions[op-1];dut.eval();
        check("branch condition/redirect",dut.o_redirect_pc==(taken?0x80000200u:0x80000104u));
        check("BTB miss prediction",dut.o_mispredict==taken);
        check("branch metadata",dut.o_upd_valid && dut.o_upd_pc==dut.i_pc &&
              dut.o_upd_btb==dut.i_alu_data && dut.o_upd_index==37);
    }
    dut.i_bru_op=1;dut.i_rs1_data=7;dut.i_rs2_data=7;
    // Explicit expected transitions, independent of RTL counter arithmetic.
    unsigned inc[]={1,2,3,3},dec[]={0,0,1,2};
    for(unsigned c=0;c<4;++c) {
        dut.i_prd_count=c;dut.i_rs2_data=7;dut.eval();
        check("taken saturating counter",dut.o_upd_bht==inc[c]);
        dut.i_rs2_data=8;dut.eval();
        check("not-taken saturating counter",dut.o_upd_bht==dec[c]);
    }
    dut.i_prd_count=1;dut.i_rs2_data=7;
    dut.i_prd_hit=1;dut.i_prd_pc=0x80000200u;dut.eval();
    check("correct taken prediction",!dut.o_mispredict);
    dut.i_prd_pc=0x80000204u;dut.eval();
    check("right direction wrong target",dut.o_mispredict && dut.o_redirect_pc==0x80000200u);
    dut.i_prd_pc=0x80000200u;dut.i_rs2_data=8;dut.eval();
    check("taken prediction recovered to PC+4",dut.o_mispredict && dut.o_redirect_pc==0x80000104u);
    check("not-taken branch still stores fixed target",dut.o_upd_valid && dut.o_upd_btb==0x80000200u);
    dut.i_bru_op=7;dut.i_prd_hit=0;dut.i_prd_pc=0x80000104u;dut.eval();
    check("jal cold prediction/update",dut.o_mispredict && dut.o_upd_valid && dut.o_redirect_pc==0x80000200u);
    dut.i_prd_hit=1;dut.i_prd_pc=0x80000200u;dut.eval();
    check("jal correct prediction",!dut.o_mispredict && dut.o_upd_valid);
    dut.i_bru_op=8;dut.i_prd_hit=0;dut.i_prd_pc=0x80000104u;dut.i_alu_data=0x80000201u;dut.eval();
    check("jalr bit zero cleared",dut.o_redirect_pc==0x80000200u && dut.o_mispredict);
    check("jalr never updates BTB/counter",!dut.o_upd_valid && dut.o_upd_bht==dut.i_prd_count);
    dut.i_bru_op=0;dut.i_prd_hit=1;dut.i_prd_pc=0x80000200u;dut.eval();
    check("NONE is bubble/nonbranch",!dut.o_mispredict && !dut.o_upd_valid && dut.o_upd_bht==dut.i_prd_count);
    dut.i_bru_op=15;dut.eval();
    check("reserved op has no effects",!dut.o_mispredict && !dut.o_upd_valid);
    dut.i_bru_op=1;dut.i_rs2_data=7;dut.i_alu_data=0x80000104u;
    dut.i_prd_hit=0;dut.i_prd_pc=0x80000104u;dut.eval();
    check("taken to PC+4 has correct next-PC prediction",!dut.o_mispredict && dut.o_redirect_pc==0x80000104u);
    dut.i_rs2_data=8;dut.i_pc=0xfffffffcu;dut.i_prd_pc=0;dut.eval();
    check("PC+4 wraps at 32 bits",!dut.o_mispredict && dut.o_redirect_pc==0);
    std::printf("BRU Table7/Table8 %s checks=%u\n",ok?"PASS":"FAIL",checks);
    dut.final();return ok?0:1;
}
