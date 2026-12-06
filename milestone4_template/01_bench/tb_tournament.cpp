#include "Vtournament_branch_predictor.h"
#include "verilated.h"
#include <array>
#include <cstdint>
#include <cstdio>
#include <random>
struct Target {bool valid=false;uint32_t tag=0,target=0;};
struct Snapshot {uint32_t pc;unsigned gi,gc,li,lc;bool hit,gp,lp;};
int main(int argc,char **argv) {
    Verilated::commandArgs(argc,argv);
    Vtournament_branch_predictor dut;
    std::array<unsigned,128> global,local;
    std::array<unsigned,64> chooser;
    std::array<Target,64> targets{};
    unsigned history=0,checks=0;bool ok=true;
    auto check=[&](const char *name,bool condition){
        ++checks;if(!condition){ok=false;std::fprintf(stderr,"TOURNAMENT FAIL %s history=%u\n",name,history);}
    };
    auto tick=[&](){dut.i_clk=0;dut.eval();dut.i_clk=1;dut.eval();dut.i_clk=0;dut.eval();};
    auto lookup=[&](uint32_t pc){
        dut.i_pc=pc;dut.eval();unsigned li=(pc>>2)&127,gi=li^history,ci=(pc>>2)&63;
        auto t=targets[ci];bool hit=t.valid && t.tag==(pc>>8);
        bool gp=hit && global[gi]>=2,lp=hit && local[li]>=2;
        check("global hash/count",dut.o_index==gi && dut.o_count==global[gi]);
        check("local PC index/count",dut.o_local_index==li && dut.o_local_count==local[li]);
        check("BTB target/hit",dut.o_hit==hit && (!hit || dut.o_target==t.target));
        check("both predictions",dut.o_global_taken==gp && dut.o_local_taken==lp);
        check("chooser value and chosen direction",dut.o_chooser_count==chooser[ci] && dut.o_taken==(chooser[ci]>=4?gp:lp));
        return Snapshot{pc,gi,global[gi],li,local[li],hit,gp,lp};
    };
    auto transition=[](unsigned count,bool taken){return taken?(count==3?3:count+1):(count==0?0:count-1);};
    auto update=[&](Snapshot s,bool taken,bool conditional,bool enable,uint32_t fetch_pc){
        unsigned gn=transition(s.gc,taken),ln=transition(s.lc,taken);
        dut.i_pc=fetch_pc;dut.i_update=enable;dut.i_update_pc=s.pc;dut.i_update_target=s.pc+64;
        dut.i_update_index=s.gi;dut.i_update_count=gn;dut.i_update_old_count=s.gc;
        dut.i_update_conditional=conditional;dut.i_update_hit=s.hit;
        dut.i_update_local_index=s.li;dut.i_update_local_count=s.lc;
        dut.i_update_global_taken=s.gp;dut.i_update_local_taken=s.lp;
        tick();
        if(enable){
            global[s.gi]=gn;local[s.li]=ln;
            unsigned ci=(s.pc>>2)&63;targets[ci]={true,s.pc>>8,s.pc+64};
            if(conditional){
                history=((history<<1)|unsigned(taken))&127;
                if(s.hit){
                    if(s.gp==taken && s.lp!=taken)chooser[ci]=chooser[ci]==7?7:chooser[ci]+1;
                    else if(s.lp==taken && s.gp!=taken)chooser[ci]=chooser[ci]==0?0:chooser[ci]-1;
                }
            }
        }
        dut.i_update=0;dut.eval();lookup(fetch_pc);lookup(s.pc);
    };
    auto reset=[&](){
        dut.i_update=0;dut.i_rstn=0;tick();dut.i_rstn=1;
        global.fill(1);local.fill(1);chooser.fill(7);targets={};history=0;
    };
    dut.i_clk=0;dut.i_pc=0x80000100u;dut.i_update_pc=0;dut.i_update_target=0;
    dut.i_update_index=0;dut.i_update_count=1;dut.i_update_old_count=1;
    dut.i_update_conditional=0;dut.i_update_hit=0;dut.i_update_local_index=0;
    dut.i_update_local_count=1;dut.i_update_global_taken=0;dut.i_update_local_taken=0;
    reset();auto a=lookup(0x80000100u);
    check("reset favors global",dut.o_chooser_count==7);
    // Explicit saved IF records isolate every chooser transition. The EX
    // records intentionally differ from current table reads to ensure that
    // training scores saved predictions, not newly recomputed predictions.
    Snapshot local_wins{a.pc,7,1,64,3,true,false,true};
    for(unsigned i=0;i<10;++i)update(local_wins,true,true,true,0x80000200u);
    lookup(a.pc);check("chooser saturates locally",dut.o_chooser_count==0);
    for(unsigned i=0;i<10;++i)update(local_wins,false,true,true,0x80000300u);
    lookup(a.pc);check("chooser saturates globally",dut.o_chooser_count==7);
    // Agreement must hold even if both predictors are wrong.
    auto both_wrong=local_wins;both_wrong.gp=false;both_wrong.lp=false;
    for(unsigned i=0;i<10;++i)update(both_wrong,true,true,true,a.pc);
    lookup(a.pc);check("both wrong hold chooser",dut.o_chooser_count==7);
    auto both_right=local_wins;both_right.gp=true;both_right.lp=true;
    update(both_right,true,true,true,a.pc);
    update(local_wins,true,true,false,a.pc); // invalid/wrong-path EX slot
    auto cold=local_wins;cold.hit=false;update(cold,true,true,true,a.pc);
    update(local_wins,true,false,true,a.pc); // direct jump: tables only
    lookup(a.pc);check("disabled, cold and jump updates hold chooser",dut.o_chooser_count==7);
    // An unrelated chooser entry is independent; same low PC bits alias.
    auto b=local_wins;b.pc=a.pc+4;b.li=65;b.gi=11;
    for(unsigned i=0;i<5;++i)update(b,true,true,true,a.pc);
    lookup(a.pc);check("chooser per-PC independence",dut.o_chooser_count==7);
    lookup(b.pc);check("other branch favors local",dut.o_chooser_count==2);
    lookup(b.pc+256);check("untagged chooser alias",dut.o_chooser_count==2);
    // Snapshots stay valid for update after intervening branches change GHR.
    auto delayed=lookup(a.pc);
    auto other=lookup(0x80000424u);update(other,true,true,true,0x80000780u);
    update(delayed,false,true,true,0x80000600u);
    // Actual fetched metadata, delayed updates and mixed conditional/jump
    // traffic exercise both component training and target replacement.
    std::mt19937 rng(6101);
    for(unsigned i=0;i<300;++i){
        uint32_t pc=0x80000000u+4*(rng()%256);auto record=lookup(pc);
        bool taken=(rng()&1)!=0,conditional=i%5!=0,enable=i%13!=0;
        update(record,taken,conditional,enable,0x80000000u+4*(rng()%256));
    }
    reset();for(unsigned i=0;i<128;++i)lookup(0x80000000u+4*i);
    std::printf("TOURNAMENT %s checks=%u\n",ok?"PASS":"FAIL",checks);dut.final();return ok?0:1;
}
