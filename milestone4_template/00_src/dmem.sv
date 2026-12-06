`timescale 1ns/1ps
module dmem #(
    parameter logic [31:0] START_ADDR = 32'h8400_0000,
    parameter int unsigned ADDR_WIDTH = 14
)(
    input logic i_clk, i_rden, i_wren,
    input logic [31:0] i_addr, i_wdata,
    input logic [3:0] i_bmsk,
    output logic [31:0] o_rdata
);
    localparam int N_WORDS = 2**(ADDR_WIDTH-2);
    logic [31:0] mem [0:N_WORDS-1];
    wire selected = i_addr[31:ADDR_WIDTH] == START_ADDR[31:ADDR_WIDTH];
    always_ff @(posedge i_clk) begin
        if (i_rden) o_rdata <= selected ? mem[i_addr[ADDR_WIDTH-1:2]] : 32'b0;
        if (selected && i_wren) begin
            if (i_bmsk[0]) mem[i_addr[ADDR_WIDTH-1:2]][7:0] <= i_wdata[7:0];
            if (i_bmsk[1]) mem[i_addr[ADDR_WIDTH-1:2]][15:8] <= i_wdata[15:8];
            if (i_bmsk[2]) mem[i_addr[ADDR_WIDTH-1:2]][23:16] <= i_wdata[23:16];
            if (i_bmsk[3]) mem[i_addr[ADDR_WIDTH-1:2]][31:24] <= i_wdata[31:24];
        end
    end
endmodule
