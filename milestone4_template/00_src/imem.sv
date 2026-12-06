`timescale 1ns/1ps
module imem #(
    parameter logic [31:0] START_ADDR = 32'h8000_0000,
    parameter int unsigned ADDR_WIDTH = 16,
    parameter PROGRAMFILE = ""
)(
    input logic i_clk, i_rden,
    input logic [31:0] i_addr,
    output logic [31:0] o_data
);
    localparam int N_WORDS = 2**(ADDR_WIDTH-2);
    logic [31:0] mem [0:N_WORDS-1];
    wire selected = i_addr[31:ADDR_WIDTH] == START_ADDR[31:ADDR_WIDTH];
    logic [31:0] memory_data;
    logic selected_q;
    always_ff @(posedge i_clk) begin
        if (i_rden) begin
            memory_data <= mem[i_addr[ADDR_WIDTH-1:2]];
            selected_q <= selected;
        end
    end
    assign o_data = selected_q ? memory_data : 32'b0;
`ifdef M4_RUNTIME_IMAGE
    // Simulation-only image selection for the README regression harness.
    string simulation_image;
    initial begin
        if ($value$plusargs("M4_PROG=%s", simulation_image)) begin
            $readmemh(simulation_image, mem);
        end else if (PROGRAMFILE != "") begin
            $readmemh(PROGRAMFILE, mem);
        end
    end
`else
    initial if (PROGRAMFILE != "") $readmemh(PROGRAMFILE, mem);
`endif
endmodule
