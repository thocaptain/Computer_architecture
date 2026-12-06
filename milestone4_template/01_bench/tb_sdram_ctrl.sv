`timescale 1ns/1ps
module tb_sdram_ctrl;
    logic clk=0, rstn=0;
    always #10ns clk=~clk;
    logic request=0, wren=0;
    logic [25:0] address=0;
    logic [31:0] wdata=0;
    logic [3:0] mask=0;
    wire [31:0] rdata;
    wire ack, init_done;
    wire [12:0] a;
    wire [1:0] ba;
    wire [15:0] dq;
    wire sdclk,cke,cs,ras,cas,we,ldqm,udqm;
    integer reads,writes,refreshes;
    mcu_sdram_ctrl #(.POWERUP_CYCLES(32)) dut (
        .i_clk(clk),.i_rstn(rstn),.i_request(request),.i_addr(address),
        .i_wdata(wdata),.i_bmsk(mask),.i_wren(wren),.o_rdata(rdata),
        .o_ack(ack),.o_init_done(init_done),.DRAM_ADDR(a),.DRAM_BA(ba),
        .DRAM_DQ(dq),.DRAM_CLK(sdclk),.DRAM_CKE(cke),.DRAM_CS_N(cs),
        .DRAM_RAS_N(ras),.DRAM_CAS_N(cas),.DRAM_WE_N(we),
        .DRAM_LDQM(ldqm),.DRAM_UDQM(udqm)
    );
    sdram_model #(.MIN_POWERUP(32)) memory (
        .clk(sdclk),.rstn(rstn),.cke(cke),.cs_n(cs),.ras_n(ras),
        .cas_n(cas),.we_n(we),.addr(a),.ba(ba),.ldqm(ldqm),.udqm(udqm),
        .dq(dq),.read_commands(reads),.write_commands(writes),.refresh_commands(refreshes)
    );
    task automatic transact(input bit wr,input logic[25:0] addr,
                            input logic[31:0] data,input logic[3:0] bm,
                            output logic[31:0] result);
        @(negedge clk);
        request=1; wren=wr; address=addr; wdata=data; mask=bm;
        for(integer n=0;n<200;n++) begin
            @(posedge clk);
            if(ack) begin
                result=rdata;
                @(negedge clk); request=0;
                return;
            end
        end
        $fatal(1,"SDRAM transaction timed out");
    endtask
    logic[31:0] result,expected,value;
    logic[25:0] location;
    initial begin
        #45ns; rstn=1;
        wait(init_done);
        // Bank, row, column and last-word boundaries; all 16 byte masks.
        for(integer bank=0;bank<4;bank++) begin
            for(integer rowcase=0;rowcase<3;rowcase++) begin
                location=(26'(bank)<<24) | (26'(rowcase==2 ? 8191 : rowcase)<<11) | 26'h7fc;
                transact(1,location,32'h12345678,4'hf,result);
                expected=32'h12345678;
                for(integer m=0;m<16;m++) begin
                    value=32'hf0e1d2c3 ^ (32'(m)*32'h01020408);
                    transact(1,location,value,4'(m),result);
                    for(integer b=0;b<4;b++)
                        if(((m>>b)&1)!=0) expected[b*8+:8]=value[b*8+:8];
                    transact(0,location,0,0,result);
                    if(result!==expected) $fatal(1,"Read mismatch addr=%h mask=%h got=%h want=%h",location,m,result,expected);
                end
            end
        end
        repeat(1000) @(posedge clk);
        if(refreshes<=8 || reads!=384 || writes!=408) $fatal(1,"Command count mismatch");
        // Reset must rerun initialization and suppress ACK.
        @(negedge clk); rstn=0;
        repeat(3) @(posedge clk);
        if(ack || init_done) $fatal(1,"Reset did not clear completion");
        @(negedge clk); rstn=1; wait(init_done);
        $display("PASS SDRAM controller: four banks, row/column boundaries, all byte masks, refresh and reset");
        $finish;
    end
    initial begin #2ms; $fatal(1,"Test timeout"); end
endmodule
