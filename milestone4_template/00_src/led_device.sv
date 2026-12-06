// =============================================================================
// Module Name:   led_device
// Project:       Milestone 3 - Simple MCU
// Description:   Independent red, green and blue LED registers with byte-mask writes.
// =============================================================================

`timescale 1ns / 1ps

module led_device (
    input logic i_rden,
    // Clock & Reset
    input  logic        i_clk,
    input  logic        i_rstn,

    // Bus Interface
    input  logic        i_wren,
    input  logic [11:0] i_addr,
    input  logic [31:0] i_wdata,
    input  logic [3:0]  i_bmsk,
    output logic [31:0] o_rdata,

    // LED Outputs
    output logic [31:0] o_ledr,
    output logic [31:0] o_ledg,
    output logic [31:0] o_ledb
);
    logic [31:0] read_value;


    // =========================================================================
    // Register Address Selection
    // =========================================================================
    wire [9:0] word_offset = i_addr[11:2];

    // =========================================================================
    // LED Register Storage
    // =========================================================================
    mmio_register #(
        .WRITE_MASK (32'h0003_ffff)
    ) red (
        .i_clk   (i_clk),
        .i_rstn  (i_rstn),
        .i_wren  (i_wren & (word_offset == 10'd0)),
        .i_wdata (i_wdata),
        .i_bmsk  (i_bmsk),
        .o_value (o_ledr)
    );

    mmio_register #(
        .WRITE_MASK (32'h0000_00ff)
    ) green (
        .i_clk   (i_clk),
        .i_rstn  (i_rstn),
        .i_wren  (i_wren & (word_offset == 10'd1)),
        .i_wdata (i_wdata),
        .i_bmsk  (i_bmsk),
        .o_value (o_ledg)
    );

    mmio_register #(
        .WRITE_MASK (32'h0000_0001)
    ) blue (
        .i_clk   (i_clk),
        .i_rstn  (i_rstn),
        .i_wren  (i_wren & (word_offset == 10'd2)),
        .i_wdata (i_wdata),
        .i_bmsk  (i_bmsk),
        .o_value (o_ledb)
    );

    // =========================================================================
    // Register Readback
    // =========================================================================
    always_comb begin
        case (word_offset)
            10'd0: read_value = o_ledr;
            10'd1: read_value = o_ledg;
            10'd2: read_value = o_ledb;
            default: read_value = '0;
        endcase
    end
    // Synchronous response; hold the last result when read enable is low.
    always_ff @(posedge i_clk or negedge i_rstn) begin
        if (!i_rstn) o_rdata <= '0;
        else if (i_rden) o_rdata <= read_value;
    end
endmodule: led_device
