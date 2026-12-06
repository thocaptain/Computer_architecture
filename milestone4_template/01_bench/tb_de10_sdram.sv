`timescale 1ns/1ps
`include "mcu_config.svh"
module tb_de10_sdram;
    logic clk=0;
    always #10ns clk=~clk;
    logic[3:0] key=4'b1110;
    wire[9:0] led;
    wire[12:0] a;
    wire[1:0] ba;
    wire[15:0] dq;
    wire sdclk,cke,cs,ras,cas,we,ldqm,udqm;
    integer reads,writes,refreshes;
    example_de10_wrapper #(
        .CONFIG(`MILESTONE4_CONFIG), .CLOCK_DIV_LOG2(0),
        .PROGRAMFILE("../apps/sdram_selftest/sdram_selftest.mem")
    ) board (
        .CLOCK_50(clk),.CLOCK2_50(clk),.CLOCK3_50(clk),.CLOCK4_50(clk),
        .KEY(key),.SW(10'b0),.LEDR(led),
        .HEX0(),.HEX1(),.HEX2(),.HEX3(),.HEX4(),.HEX5(),
        .DRAM_ADDR(a),.DRAM_BA(ba),.DRAM_DQ(dq),.DRAM_CLK(sdclk),
        .DRAM_CKE(cke),.DRAM_CS_N(cs),.DRAM_RAS_N(ras),.DRAM_CAS_N(cas),
        .DRAM_WE_N(we),.DRAM_LDQM(ldqm),.DRAM_UDQM(udqm)
    );
    sdram_model #(.ALLOW_UNINITIALIZED(`MILESTONE4_CONFIG==7)) memory (
        .clk(sdclk),.rstn(cke),.cke(cke),.cs_n(cs),.ras_n(ras),
        .cas_n(cas),.we_n(we),.addr(a),.ba(ba),.ldqm(ldqm),.udqm(udqm),.dq(dq),
        .read_commands(reads),.write_commands(writes),.refresh_commands(refreshes)
    );
    integer checked_loads,checked_stores;
    generate
    if (`MILESTONE4_CONFIG == 7) begin : g_cached_route
        // Cache hits intentionally do not emit SDRAM commands. Count CPU
        // completions independently; the SDRAM model still validates pin timing.
        always @(posedge clk or negedge cke) begin
            if (!cke) begin checked_loads=0; checked_stores=0; end
            else begin
                if (board.mcu_board.mcu.device_rden[0]) checked_loads++;
                if (board.mcu_board.mcu.device_wren[0]) checked_stores++;
                if ((board.mcu_board.mcu.device_rden[0] || board.mcu_board.mcu.device_wren[0]) && !board.mcu_board.mcu.i_ext_ack)
                    $fatal(1,"CPU accepted DMEM before cache completion");
            end
        end
    end else begin : g_direct_route
    sdram_path_checker route_check (
        .clk(clk),.rstn(cke),.init_done(board.mcu_board.ext_init_done),
        .cpu_read(board.mcu_board.mcu.bus_rden),.cpu_write(board.mcu_board.mcu.bus_wren),
        .cpu_addr(board.mcu_board.mcu.bus_addr),.cpu_wdata(board.mcu_board.mcu.bus_wdata),.cpu_bmsk(board.mcu_board.mcu.bus_bmsk),
        .cpu_enable(board.mcu_board.mcu.cpu_enable),.accepted_read(board.mcu_board.mcu.device_rden[0]),
        .accepted_write(board.mcu_board.mcu.device_wren[0]),
        .request(board.mcu_board.ext_request),.ack(board.mcu_board.ext_ack),.write_request(board.mcu_board.ext_wren),
        .address(board.mcu_board.ext_addr),.write_data(board.mcu_board.ext_wdata),.byte_mask(board.mcu_board.ext_bmsk),
        .sdclk(sdclk),.cs_n(cs),.ras_n(ras),.cas_n(cas),.we_n(we),
        .sdaddr(a),.bank(ba),.dq(dq),.ldqm(ldqm),.udqm(udqm),
        .completed_loads(checked_loads),.completed_stores(checked_stores)
    );
    end
    endgenerate
    initial begin
        #105ns; key[0]=1;
        forever begin
            @(posedge clk);
            if(led[7:0]==8'haa) $fatal(1,"DE10 SDRAM self-test reported FAIL");
            if(led[7:0]==8'h55) begin
                if((`MILESTONE4_CONFIG!=7 && (reads<16384 || writes<16384)) || reads==0 || writes==0 || refreshes<=8)
                    $fatal(1,"Self-test completed without expected SDRAM traffic");
                if(checked_loads==0 || checked_stores==0)
                    $fatal(1,"No completed CPU memory operations");
                if (`MILESTONE4_CONFIG == 7) begin
                    // Each line refill/writeback transfers 16 x32-bit words.
                    if (reads==0 || reads%32!=0 || writes%32!=0)
                        $fatal(1,"Incomplete cache-line SDRAM transfer");
                    $display("PASS cached SDRAM route: CPU loads=%0d stores=%0d; line refills=%0d dirty writebacks=%0d",checked_loads,checked_stores,reads/32,writes/32);
                end else begin
                    if(reads!=2*checked_loads || writes!=2*checked_stores)
                        $fatal(1,"CPU-to-SDRAM transaction coverage mismatch");
                    $display("PASS SDRAM route: CPU loads=%0d stores=%0d; physical READ=%0d WRITE=%0d; exactly 2 commands per request",checked_loads,checked_stores,reads,writes);
                end
                $display("PASS DE10 SDRAM wrapper config=%0d 50MHz full mapped 16KiB pattern/byte/sign test",`MILESTONE4_CONFIG);
                $finish;
            end
        end
    end
    initial begin #30ms; $fatal(1,"DE10 SDRAM self-test timeout"); end
endmodule
