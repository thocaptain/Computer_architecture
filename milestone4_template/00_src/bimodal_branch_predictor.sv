// =============================================================================
// Module Name:   bimodal_branch_predictor
// Project:       Milestone 4 - Pipelined MCU
// Description:   Full-tag BTB plus a PC-indexed two-bit branch history table.
// =============================================================================

`timescale 1ns / 1ps

module bimodal_branch_predictor #(
    parameter int unsigned BTB_INDEX_WIDTH = 6,
    parameter int unsigned BHT_INDEX_WIDTH = 7
)(
    // Clock & Reset
    input  logic                       i_clk,
    input  logic                       i_rstn,

    // Fetch Lookup
    input  logic [31:0]                i_pc,
    output logic                       o_hit,
    output logic                       o_taken,
    output logic [31:0]                o_target,
    output logic [1:0]                 o_count,
    output logic [BHT_INDEX_WIDTH-1:0] o_index,

    // Execute Update (Index/Counter Carried from Fetch Through BRU)
    input  logic                       i_update,
    input  logic [31:0]                i_update_pc,
    input  logic [31:0]                i_update_target,
    input  logic [BHT_INDEX_WIDTH-1:0] i_update_index,
    input  logic [1:0]                 i_update_count
);

    // =========================================================================
    // Branch Target Buffer
    // =========================================================================
    static_branch_predictor #(
        .INDEX_WIDTH (BTB_INDEX_WIDTH)
    ) target_buffer (
        .i_clk           (i_clk),
        .i_rstn          (i_rstn),
        .i_pc            (i_pc),
        .o_hit           (o_hit),
        .o_target        (o_target),
        .i_update        (i_update),
        .i_update_pc     (i_update_pc),
        .i_update_target (i_update_target)
    );

    // =========================================================================
    // Branch History Table and Fetch Prediction
    // =========================================================================
    localparam int ENTRY_COUNT = 2**BHT_INDEX_WIDTH;
    logic [1:0] counters [0:ENTRY_COUNT-1];

    // BHT has no tags; unrelated branches may share a history counter.
    assign o_index = i_pc[BHT_INDEX_WIDTH+1:2];
    assign o_count = counters[o_index];
    assign o_taken = o_hit & o_count[1];

    // =========================================================================
    // History Initialization and Resolved Update
    // =========================================================================
    // Initialize weakly not taken: one taken outcome moves 01 -> 10.
    // BRU provides the saturated next counter and its original fetch index.
    genvar entry;
    generate
    for (entry = 0; entry < ENTRY_COUNT; entry = entry + 1) begin : g_counter
        always_ff @(posedge i_clk or negedge i_rstn) begin
            if (!i_rstn) begin
                counters[entry] <= 2'b01;
            end else if (i_update & (i_update_index == BHT_INDEX_WIDTH'(entry))) begin
                counters[entry] <= i_update_count;
            end
        end
    end
    endgenerate
endmodule: bimodal_branch_predictor
