// =============================================================================
// Module Name:   gshare_branch_predictor
// Project:       Milestone 4 - Pipelined MCU
// Description:   Full-tag BTB plus a PC-XOR-global-history pattern table.
// =============================================================================

`timescale 1ns / 1ps

module gshare_branch_predictor #(
    parameter int unsigned BTB_INDEX_WIDTH = 6,
    parameter int unsigned PHT_INDEX_WIDTH = 7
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
    output logic [PHT_INDEX_WIDTH-1:0] o_index,

    // Execute Update (Index/Counter Carried from Fetch Through BRU)
    input  logic                       i_update,
    input  logic [31:0]                i_update_pc,
    input  logic [31:0]                i_update_target,
    input  logic [PHT_INDEX_WIDTH-1:0] i_update_index,
    input  logic [1:0]                 i_update_count,
    input  logic [1:0]                 i_update_old_count,
    input  logic                       i_update_conditional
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
    // Global History, Pattern History Table and Fetch Prediction
    // =========================================================================
    localparam int ENTRY_COUNT = 2**PHT_INDEX_WIDTH;
    logic [1:0] counters [0:ENTRY_COUNT-1];
    logic [PHT_INDEX_WIDTH-1:0] global_history;
    logic resolved_taken;

    // Equal PC/history pairs use the same counter; unrelated pairs may alias.
    assign o_index = i_pc[PHT_INDEX_WIDTH+1:2] ^ global_history;
    assign o_count = counters[o_index];
    assign o_taken = o_hit & o_count[1];

    // =========================================================================
    // Pattern History Initialization and Resolved Update
    // =========================================================================
    // Initialize weakly not taken: one taken outcome moves 01 -> 10.
    // BRU provides the saturated next counter and its original fetch index.
    genvar entry;
    generate
    for (entry = 0; entry < ENTRY_COUNT; entry = entry + 1) begin : g_counter
        always_ff @(posedge i_clk or negedge i_rstn) begin
            if (!i_rstn) begin
                counters[entry] <= 2'b01;
            end else if (i_update & (i_update_index == PHT_INDEX_WIDTH'(entry))) begin
                counters[entry] <= i_update_count;
            end
        end
    end
    endgenerate

    // =========================================================================
    // Resolved Conditional Branch History
    // =========================================================================
    // Preserve the exact Table 7 BRU interface. A valid saturated transition
    // encodes the actual outcome: old 00/11 -> new bit 0; old 01/10 -> new bit 1.
    // This also distinguishes taken/not-taken when the target equals PC+4.
    assign resolved_taken = (i_update_old_count[1] ^ i_update_old_count[0])
        ? i_update_count[1] : i_update_count[0];

    // Update only at EX resolution, never speculatively at IF. JAL/JALR and
    // flushed instructions do not enter global history; flush needs no rollback.
    generate
        if (PHT_INDEX_WIDTH == 1) begin : g_single_history_bit
            always_ff @(posedge i_clk or negedge i_rstn) begin
                if (!i_rstn) begin
                    global_history <= '0;
                end else if (i_update & i_update_conditional) begin
                    global_history <= resolved_taken;
                end
            end
        end else begin : g_history_shift
            always_ff @(posedge i_clk or negedge i_rstn) begin
                if (!i_rstn) begin
                    global_history <= '0;
                end else if (i_update & i_update_conditional) begin
                    global_history <= {global_history[PHT_INDEX_WIDTH-2:0], resolved_taken};
                end
            end
        end
    endgenerate
endmodule: gshare_branch_predictor
