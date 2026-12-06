// =============================================================================
// Module Name:   static_branch_predictor
// Project:       Milestone 4 - Pipelined MCU
// Description:   Direct-mapped BTB; predict taken on a valid full-tag match.
// =============================================================================

`timescale 1ns / 1ps

// Adapted from the BTB and PRED_NONE policy in 00_src/tournament.sv.
module static_branch_predictor #(
    parameter int unsigned INDEX_WIDTH = 6
)(
    // Clock & Reset
    input  logic        i_clk,
    input  logic        i_rstn,

    // Fetch Lookup
    input  logic [31:0] i_pc,
    output logic        o_hit,
    output logic [31:0] o_target,

    // Execute Update (Conditional Branches and Direct Jumps Only)
    input  logic        i_update,
    input  logic [31:0] i_update_pc,
    input  logic [31:0] i_update_target
);

    // =========================================================================
    // Branch Target Buffer
    // =========================================================================
    localparam int ENTRY_COUNT = 2**INDEX_WIDTH;
    localparam int TAG_WIDTH = 30-INDEX_WIDTH;
    logic [ENTRY_COUNT-1:0] valid;
    logic [TAG_WIDTH-1:0] tags [0:ENTRY_COUNT-1];
    logic [31:0] targets [0:ENTRY_COUNT-1];
    wire [INDEX_WIDTH-1:0] lookup_index = i_pc[INDEX_WIDTH+1:2];
    wire [INDEX_WIDTH-1:0] update_index = i_update_pc[INDEX_WIDTH+1:2];

    // =========================================================================
    // Fetch Prediction
    // =========================================================================
    assign o_hit = valid[lookup_index] &
        (tags[lookup_index] == i_pc[31:INDEX_WIDTH+2]);
    assign o_target = targets[lookup_index];

    // =========================================================================
    // Resolved Branch Target Update
    // =========================================================================
    // Only validity requires reset; invalid entries never predict taken.
    always_ff @(posedge i_clk or negedge i_rstn) begin
        if (!i_rstn) begin
            valid <= '0;
        end else if (i_update) begin
            valid[update_index] <= 1'b1;
        end
    end
    always_ff @(posedge i_clk) begin
        if (i_rstn & i_update) begin
            tags[update_index] <= i_update_pc[31:INDEX_WIDTH+2];
            targets[update_index] <= i_update_target;
        end
    end
endmodule: static_branch_predictor
