#include "Vmilestone4.h"
#include "verilated.h"
#include <fstream>
#include <iostream>
#include <string>
#include <vector>
#include <sstream>
#include <memory>
#ifndef TEST_CONFIG
#define TEST_CONFIG 1
#endif
int main(int argc,char **argv) {
    std::ifstream manifest("../02_test/readme/generated/manifest.tsv");
    if (!manifest) return 2;
    std::ofstream report("../90_doc/readme_m4_config"+std::to_string(TEST_CONFIG)+".csv");
    report<<"case,status,cycles,instructions,branches,mispredictions,ledr,ledg\n";
    std::vector<std::vector<std::string>> cases;
    cases.push_back({"all_suit","algorithms","TEST","../02_test/readme/generated/all_suit.mem","16383","2000000",""});
    std::string line;std::getline(manifest,line);
    while (std::getline(manifest,line)) {
        std::vector<std::string> row;std::stringstream stream(line);std::string field;
        while (std::getline(stream,field,'\t')) row.push_back(field);
        cases.push_back(row);
    }
    unsigned pass=0,fail=0,unsupported=0;
    for (auto &row:cases) {
        if (row.size()<6) return 2;
        if (row[2]=="UNSUPPORTED") {++unsupported;report<<row[0]<<",UNSUPPORTED,0,0,0,0,0,0\n";continue;}
        auto context=std::make_unique<VerilatedContext>();
        std::string image="+M4_PROG="+row[3];const char *args[]={argv[0],image.c_str()};
        context->commandArgs(2,args);
        auto dut=std::make_unique<Vmilestone4>(context.get());
        dut->i_clk=0;dut->i_rstn=0;dut->i_sw=0;dut->i_key=15;dut->i_gpio_in=0;
        dut->eval();
        unsigned limit=std::stoul(row[5]),cycles=0,instructions=0,branches=0,misses=0;
        for (;cycles<limit && !dut->o_ledg;++cycles) {
            dut->i_clk=0;dut->i_rstn=cycles>=3;dut->eval();
            if (dut->i_rstn) {
                instructions+=dut->o_db_valid;branches+=dut->o_db_branch;misses+=dut->o_db_mispred;
            }
            dut->i_clk=1;dut->eval();
        }
        bool ok=dut->o_ledr==std::stoul(row[4]) && dut->o_ledg==0x0d;
        if(ok)++pass;else ++fail;
        std::cout<<"CONFIG"<<TEST_CONFIG<<" "<<row[0]<<" "<<(ok?"PASS":"FAIL")<<" cycles="<<cycles
                 <<" LEDR="<<std::hex<<dut->o_ledr<<" LEDG="<<dut->o_ledg<<std::dec<<"\n";
        report<<row[0]<<","<<(ok?"PASS":"FAIL")<<","<<cycles<<","<<instructions<<","<<branches<<","<<misses<<","<<dut->o_ledr<<","<<dut->o_ledg<<"\n";
        dut->final();
    }
    std::cout<<"README_M4 CONFIG="<<TEST_CONFIG<<" PASS="<<pass<<" FAIL="<<fail<<" UNSUPPORTED="<<unsupported<<"\n";
    return fail?1:0;
}
