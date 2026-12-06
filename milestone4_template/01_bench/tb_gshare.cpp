#include "Vgshare_branch_predictor.h"
#include "verilated.h"
#include <array>
#include <cstdint>
#include <cstdio>
#include <random>
struct Target { bool valid=false;uint32_t tag=0,pc=0; };
int main(int argc,char **argv) {
    Verilated::commandArgs(argc,argv);
    Vgshare_branch_predictor dut;
    std::array<unsigned,128> counts;counts.fill(1);
    std::array<Target,64> targets{};
    unsigned history=0,checks=0;bool ok=true;
    auto check=[&](const char *name,bool condition){
        ++checks;if(!condition){ok=false;std::fprintf(stderr,"GSHARE FAIL %s history=%u\n",name,history);}
    };
    auto tick=[&](){dut.i_clk=0;dut.eval();dut.i_clk=1;dut.eval();dut.i_clk=0;dut.eval();};
    auto lookup=[&](uint32_t pc){
        dut.i_pc=pc;dut.eval();
        unsigned index=((pc>>2)&127)^history;auto target=targets[(pc>>2)&63];
        bool hit=target.valid && target.tag==(pc>>8);
        check("PC XOR resolved history index",dut.o_index==index);
        check("pattern counter",dut.o_count==counts[index]);
        check("full-tag BTB hit",dut.o_hit==hit);
        check("target/direction",dut.o_taken==(hit && counts[index]>=2) && (!hit || dut.o_target==target.pc));
    };
    auto update=[&](uint32_t fetch_pc,uint32_t branch_pc,uint32_t target,unsigned saved_index,
                    unsigned old_count,bool taken,bool conditional,bool enable){
        unsigned next=taken?(old_count==3?3:old_count+1):(old_count==0?0:old_count-1);
        dut.i_pc=fetch_pc;dut.i_update=enable;dut.i_update_pc=branch_pc;
        dut.i_update_target=target;dut.i_update_index=saved_index;
        dut.i_update_count=next;dut.i_update_old_count=old_count;dut.i_update_conditional=conditional;
        tick();
        if(enable){
            counts[saved_index]=next;targets[(branch_pc>>2)&63]={true,branch_pc>>8,target};
            if(conditional)history=((history<<1)|unsigned(taken))&127;
        }
        dut.i_update=0;dut.eval();lookup(fetch_pc);lookup(branch_pc);
    };
    auto reset=[&](){
        dut.i_update=0;dut.i_rstn=0;tick();dut.i_rstn=1;
        counts.fill(1);targets={};history=0;
    };
    dut.i_clk=0;dut.i_pc=0x80000100u;dut.i_update_pc=0;dut.i_update_target=0;
    dut.i_update_index=0;dut.i_update_count=1;dut.i_update_old_count=1;dut.i_update_conditional=0;
    reset();lookup(0x80000100u);
    // Exercise every counter transition, including saturated 00->00 and
    // 11->11. The observed hash proves the actual outcome entered the GHR.
    for(unsigned old=0;old<4;++old) for(unsigned taken=0;taken<2;++taken)
        update(0x80000200u,0x80000100u,0x80000500u,(old*11+taken*3)&127,old,taken,true,true);
    // Non-conditional JAL trains target/counter without changing GHR.
    unsigned saved_history=history;
    update(0x80000104u,0x80000100u,0x80000500u,17,1,true,false,true);
    check("direct jump leaves history unchanged",history==saved_history &&
          (dut.o_index^((dut.i_pc>>2)&127))==saved_history);
    // A disabled/wrong-path update must change neither tables nor history.
    update(0x80000200u,0x80000300u,0x80000900u,9,2,false,true,false);
    // Even when target == fallthrough, the counter transition distinguishes
    // actual taken from actual not taken; PC comparison alone cannot do this.
    update(0x80000104u,0x80000100u,0x80000104u,31,2,true,true,true);
    update(0x80000104u,0x80000100u,0x80000104u,47,2,false,true,true);
    // The IF index is captured, then other outcomes move history before EX.
    uint32_t delayed_pc=0x80000420u;
    unsigned delayed_index=((delayed_pc>>2)&127)^history;
    unsigned delayed_count=counts[delayed_index];
    update(0x80000700u,0x80000600u,0x80000680u,5,1,true,true,true);
    update(0x80000800u,delayed_pc,0x80000480u,delayed_index,delayed_count,false,true,true);
    // Long deterministic outcome stream verifies shift direction, discarded
    // old bits, independently tagged BTB collisions and untagged PHT aliases.
    std::mt19937 rng(5101);
    for(unsigned i=0;i<128;++i){
        uint32_t pc=0x80000000u+4*(rng()%256);
        unsigned index=((pc>>2)&127)^history,old=counts[index];
        bool conditional=i%5!=0,enable=i%11!=0,taken=(rng()&1)!=0;
        update(0x80000000u+4*(rng()%256),pc,pc+64,index,old,taken,conditional,enable);
    }
    reset();for(unsigned i=0;i<128;++i)lookup(0x80000000u+4*i);
    // A trained counter cannot bypass a BTB tag mismatch.
    update(0x80000100u,0x80000100u,0x80000500u,64,2,true,false,true);
    update(0x80000200u,0x80000200u,0x80000600u,0,2,true,false,true);
    lookup(0x80000100u);check("BTB miss suppresses strong PHT",!dut.o_hit && !dut.o_taken && dut.o_count==3);
    std::printf("GSHARE %s checks=%u\n",ok?"PASS":"FAIL",checks);dut.final();return ok?0:1;
}
