#include "Vmilestone4.h"
#include "verilated.h"
#include <cstdio>
#include <fstream>
#include <vector>
#include <cstdint>
#ifndef TEST_CONFIG
#define TEST_CONFIG 1
#endif
int main(int argc, char **argv) {
    Verilated::commandArgs(argc, argv);
    std::ifstream expected("../02_test/local/config1.expected");
    unsigned want_inst, want_br, want_miss, want_led;
    if (!(expected >> want_inst >> want_br >> want_miss >> want_led)) return 2;
    std::vector<uint32_t> events;
    uint32_t v;
    while (expected >> v) events.push_back(v);
    Vmilestone4 dut;
    dut.i_clk = 0; dut.i_rstn = 0;
    dut.i_sw = 0x12345; dut.i_key = 15; dut.i_gpio_in = 0;
    unsigned retired=0, branches=0, misses=0, event_index=0;
    bool halted=false;
    for (unsigned cycle=0; cycle<20000; ++cycle) {
        dut.i_clk=0; dut.i_rstn=cycle>=3; dut.eval();
        // Sample all transaction/debug signals BEFORE the rising edge.
        if (dut.i_rstn) {
            retired+=dut.o_db_valid;
            branches+=dut.o_db_branch;
            misses+=dut.o_db_mispred;
            if ((dut.o_db_branch && !dut.o_db_valid) ||
                (dut.o_db_mispred && !dut.o_db_branch)) return 3;
            if (dut.o_event_valid) {
                if (event_index>=events.size() || dut.o_event_data!=events[event_index]) {
                    std::fprintf(stderr,"FAIL event %u at cycle %u: got %08x expected %08x\n",
                        event_index,cycle,dut.o_event_data,event_index<events.size()?events[event_index]:0);
                    return 1;
                }
                ++event_index;
            }
            halted=halted || dut.o_halt;
        } else if (dut.o_db_valid || dut.o_db_branch || dut.o_db_mispred || dut.o_halt || dut.o_event_valid) {
            std::fprintf(stderr,"FAIL: side effect during reset\n"); return 1;
        }
        dut.i_clk=1; dut.eval();
        if (halted && retired>=want_inst) {
            if (retired!=want_inst || branches!=want_br || (TEST_CONFIG<=2 && misses!=want_miss) ||
                event_index!=events.size() || dut.o_ledr!=want_led) {
                std::fprintf(stderr,"FAIL summary: inst %u/%u br %u/%u miss %u/%u events %u/%zu led %u/%u\n",
                    retired,want_inst,branches,want_br,misses,want_miss,event_index,events.size(),dut.o_ledr,want_led);
                return 1;
            }
            std::printf("CONFIG%d PASS: %u instructions, %u branches/jumps, %u mispredictions, %u events, %u cycles\n",
                TEST_CONFIG,retired,branches,misses,event_index,cycle-2);
            std::ofstream report("config" + std::to_string(TEST_CONFIG) + "_local_result.txt");
            report << "config=" << TEST_CONFIG << "\nretired=" << retired
                   << "\nbranches=" << branches << "\nmispredictions=" << misses
                   << "\nevents=" << event_index << "\ncycles=" << cycle-2 << "\n";
            dut.final(); return 0;
        }
    }
    std::fprintf(stderr,"FAIL: timeout, retired=%u events=%u\n",retired,event_index); return 1;
}
