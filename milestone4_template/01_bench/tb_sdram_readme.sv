`timescale 1ns/1ps
`include "mcu_config.svh"
module tb_sdram_readme;
    logic clk=0,rstn=0;
    always #10ns clk=~clk;
    wire request,wren,ack,init_done;
    wire[31:0] addr,wdata,rdata;
    wire[3:0] bmsk;
    wire[12:0] a;
    wire[1:0] ba;
    wire[15:0] dq;
    wire sdclk,cke,cs,ras,cas,we,ldqm,udqm;
    wire[31:0] ledr,ledg,event_data;
    wire event_valid,halt,dbvalid,dbbranch,dbmiss;
    integer reads,writes,refreshes;
    milestone4 #(.CONFIG(`MILESTONE4_CONFIG),.PROGRAMFILE("")) dut (
        .i_clk(clk),.i_rstn(rstn),.i_sw(18'h12345),.i_key(4'hf),.i_gpio_in(32'b0),
        .i_ext_init_done(init_done),.i_ext_ack(ack),.i_ext_rdata(rdata),
        .o_ext_request(request),.o_ext_addr(addr),.o_ext_wdata(wdata),
        .o_ext_bmsk(bmsk),.o_ext_wren(wren),.o_ledr(ledr),
        .o_event_valid(event_valid),.o_event_data(event_data),.o_halt(halt),
        .o_db_valid(dbvalid),.o_db_branch(dbbranch),.o_db_mispred(dbmiss),
        .o_ledg(ledg),.o_ledb(),.o_hex0(),.o_hex1(),.o_hex2(),.o_hex3(),
        .o_hex4(),.o_hex5(),.o_hex6(),.o_hex7(),.o_gpio_out(),.o_gpio_dir(),
        .o_print_valid(),.o_print_char()
    );
    mcu_sdram_backend #(.USE_CACHE(`MILESTONE4_CONFIG==7),.POWERUP_CYCLES(32)) controller (
        .i_clk(clk),.i_rstn(rstn),.i_request(request),.i_addr(addr[25:0]),
        .i_wdata(wdata),.i_bmsk(bmsk),.i_wren(wren),.o_rdata(rdata),
        .o_ack(ack),.o_init_done(init_done),.DRAM_ADDR(a),.DRAM_BA(ba),
        .DRAM_DQ(dq),.DRAM_CLK(sdclk),.DRAM_CKE(cke),.DRAM_CS_N(cs),
        .DRAM_RAS_N(ras),.DRAM_CAS_N(cas),.DRAM_WE_N(we),.DRAM_LDQM(ldqm),.DRAM_UDQM(udqm)
    );
    sdram_model #(.MIN_POWERUP(32),.ALLOW_UNINITIALIZED(`MILESTONE4_CONFIG==7)) memory (
        .clk(sdclk),.rstn(rstn),.cke(cke),.cs_n(cs),.ras_n(ras),
        .cas_n(cas),.we_n(we),.addr(a),.ba(ba),.ldqm(ldqm),.udqm(udqm),.dq(dq),
        .read_commands(reads),.write_commands(writes),.refresh_commands(refreshes)
    );
    integer cycles=0,retired=0,branches=0,misses=0;
    integer expected_led=16383,cycle_limit=40000000;
    integer checked_loads,checked_stores;
    generate
    if (`MILESTONE4_CONFIG == 7) begin : g_cached_route
        // Cache hits intentionally do not emit SDRAM commands. Count CPU
        // completions independently; the SDRAM model still validates pin timing.
        always @(posedge clk or negedge rstn) begin
            if (!rstn) begin checked_loads=0; checked_stores=0; end
            else begin
                if (dut.device_rden[0]) checked_loads++;
                if (dut.device_wren[0]) checked_stores++;
                if ((dut.device_rden[0] || dut.device_wren[0]) && !dut.i_ext_ack)
                    $fatal(1,"CPU accepted DMEM before cache completion");
            end
        end
    end else begin : g_direct_route
    sdram_path_checker route_check (
        .clk(clk),.rstn(rstn),.init_done(init_done),
        .cpu_read(dut.bus_rden),.cpu_write(dut.bus_wren),
        .cpu_addr(dut.bus_addr),.cpu_wdata(dut.bus_wdata),.cpu_bmsk(dut.bus_bmsk),
        .cpu_enable(dut.cpu_enable),.accepted_read(dut.device_rden[0]),
        .accepted_write(dut.device_wren[0]),
        .request(request),.ack(ack),.write_request(wren),
        .address(addr),.write_data(wdata),.byte_mask(bmsk),
        .sdclk(sdclk),.cs_n(cs),.ras_n(ras),.cas_n(cas),.we_n(we),
        .sdaddr(a),.bank(ba),.dq(dq),.ldqm(ldqm),.udqm(udqm),
        .completed_loads(checked_loads),.completed_stores(checked_stores)
    );
    end
    endgenerate
    initial begin
        if ($value$plusargs("M4_EXPECT=%d",expected_led)) begin end
        if ($value$plusargs("M4_LIMIT=%d",cycle_limit)) begin end
        #45ns; rstn=1;
        forever begin
            @(posedge clk);
            cycles++;
            if (dbvalid) retired++;
            if (dbbranch) branches++;
            if (dbmiss) misses++;
            if (dbbranch && !dbvalid || dbmiss && !dbbranch)
                $fatal(1,"Invalid retirement signals");
            if (cycles>=cycle_limit) $fatal(1,"SDRAM README timeout LEDR=%h LEDG=%h",ledr,ledg);
            if (ledg!=0) begin
                if (ledr!=32'(expected_led) || ledg!=32'h0d)
                    $fatal(1,"SDRAM README failed LEDR=%h expected=%h LEDG=%h",ledr,expected_led,ledg);
                if (`MILESTONE4_CONFIG != 7 &&
                    (reads!=2*checked_loads || writes!=2*checked_stores))
                    $fatal(1,"SDRAM route count mismatch");
                $display("SDRAM_CASE PASS config=%0d cycles=%0d instructions=%0d branches=%0d mispredictions=%0d loads=%0d stores=%0d reads=%0d writes=%0d refreshes=%0d",`MILESTONE4_CONFIG,cycles,retired,branches,misses,checked_loads,checked_stores,reads,writes,refreshes);
                $finish;
            end
        end
    end
endmodule
