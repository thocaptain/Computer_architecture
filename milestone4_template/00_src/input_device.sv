// =============================================================================
// Module Name:   input_device
// Project:       Milestone 3 - Simple MCU
// Description:   Read-only memory-mapped register for switch or button input values.
// =============================================================================

`timescale 1ns / 1ps

module input_device (
    input logic i_rden,
    input logic i_clk,
    input logic i_rstn,
    // Bus Interface
    input  logic [11:0] i_addr,

    // Register Value
    input  logic [31:0] i_value,

    // Bus Interface
    output logic [31:0] o_rdata
);
    logic [31:0] read_value;


    // =========================================================================
    // Input Register Readback
    // =========================================================================
    assign read_value = (i_addr[11:2] == 10'b0) ? i_value : 32'b0;
    // Synchronous response; hold the last result when read enable is low.
    always_ff @(posedge i_clk or negedge i_rstn) begin
        if (!i_rstn) o_rdata <= '0;
        else if (i_rden) o_rdata <= read_value;
    end
endmodule: input_device
