// =============================================================================
// Module Name:   hex_device
// Project:       Milestone 3 - Simple MCU
// Description:   Eight memory-mapped seven-segment registers with active-low outputs.
// =============================================================================

`timescale 1ns / 1ps

module hex_device (
    input logic i_rden,
    // Clock & Reset
    input  logic            i_clk,
    input  logic            i_rstn,

    // Bus Interface
    input  logic            i_wren,
    input  logic [11:0]     i_addr,
    input  logic [31:0]     i_wdata,
    input  logic [3:0]      i_bmsk,
    output logic [31:0]     o_rdata,

    // Seven-Segment Outputs
    output wire  [7:0][6:0] o_hex
);
    logic [31:0] read_value;


    // =========================================================================
    // Digit Register Signals
    // =========================================================================
    wire [31:0] digit [0:7];

    // =========================================================================
    // Digit Storage and Segment Outputs
    // =========================================================================
    genvar index;
    generate
    for (index = 0; index < 8; index = index + 1) begin : g_digit
        mmio_register #(
            .WRITE_MASK (32'h0000_007f)
        ) storage (
            .i_clk   (i_clk),
            .i_rstn  (i_rstn),
            .i_wren  (i_wren & (i_addr[11:2] == 10'(index))),
            .i_wdata (i_wdata),
            .i_bmsk  (i_bmsk),
            .o_value (digit[index])
        );
        assign o_hex[index] = ~digit[index][6:0];
    end
    endgenerate

    // =========================================================================
    // Register Readback
    // =========================================================================
    assign read_value = (i_addr[11:5] == 7'b0) ? digit[i_addr[4:2]] : 32'b0;
    // Synchronous response; hold the last result when read enable is low.
    always_ff @(posedge i_clk or negedge i_rstn) begin
        if (!i_rstn) o_rdata <= '0;
        else if (i_rden) o_rdata <= read_value;
    end
endmodule: hex_device
