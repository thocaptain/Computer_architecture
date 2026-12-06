// =============================================================================
// Module Name:   tournament_branch_predictor
// Project:       Milestone 4 - Pipelined MCU
// Description:   Bimodal/G-share predictors with a PC-indexed three-bit chooser.
// =============================================================================

`timescale 1ns / 1ps

// Adapted from 00_src/tournament.sv. Preserve both IF predictions and both
// table indices until EX instead of recomputing the global hash at update.
module tournament_branch_predictor #(
    parameter int unsigned BTB_INDEX_WIDTH = 6,
    parameter int unsigned PHT_INDEX_WIDTH = 7,
    parameter int unsigned LOCAL_INDEX_WIDTH = 7
)(
    // Clock & Reset
    input  logic                         i_clk,
    input  logic                         i_rstn,

    // Fetch Lookup
    input  logic [31:0]                  i_pc,
    output logic                         o_hit,
    output logic                         o_taken,
    output logic [31:0]                  o_target,
    output logic [1:0]                   o_count,
    output logic [PHT_INDEX_WIDTH-1:0]   o_index,
    output logic [1:0]                   o_local_count,
    output logic [LOCAL_INDEX_WIDTH-1:0] o_local_index,
    output logic                         o_global_taken,
    output logic                         o_local_taken,
    output logic [2:0]                   o_chooser_count,

    // Execute Update (Metadata Saved at Fetch)
    input  logic                         i_update,
    input  logic [31:0]                  i_update_pc,
    input  logic [31:0]                  i_update_target,
    input  logic [PHT_INDEX_WIDTH-1:0]   i_update_index,
    input  logic [1:0]                   i_update_count,
    input  logic [1:0]                   i_update_old_count,
    input  logic                         i_update_conditional,
    input  logic                         i_update_hit,
    input  logic [LOCAL_INDEX_WIDTH-1:0] i_update_local_index,
    input  logic [1:0]                   i_update_local_count,
    input  logic                         i_update_global_taken,
    input  logic                         i_update_local_taken
);

    // =========================================================================
    // Shared BTB and G-share Component
    // =========================================================================
    // Global count/index always feed BRU for counter training, even when the
    // chooser selects local direction. The chosen PC alone drives recovery.
    gshare_branch_predictor #(
        .BTB_INDEX_WIDTH (BTB_INDEX_WIDTH),
        .PHT_INDEX_WIDTH (PHT_INDEX_WIDTH)
    ) global_predictor (
        .i_clk                (i_clk),
        .i_rstn               (i_rstn),
        .i_pc                 (i_pc),
        .o_hit                (o_hit),
        .o_taken              (o_global_taken),
        .o_target             (o_target),
        .o_count              (o_count),
        .o_index              (o_index),
        .i_update             (i_update),
        .i_update_pc          (i_update_pc),
        .i_update_target      (i_update_target),
        .i_update_index       (i_update_index),
        .i_update_count       (i_update_count),
        .i_update_old_count   (i_update_old_count),
        .i_update_conditional (i_update_conditional)
    );

    // =========================================================================
    // Bimodal Component
    // =========================================================================
    localparam int LOCAL_ENTRY_COUNT = 2**LOCAL_INDEX_WIDTH;
    logic [1:0] local_counters [0:LOCAL_ENTRY_COUNT-1];
    logic [1:0] local_next_count;
    logic resolved_taken;

    assign o_local_index = i_pc[LOCAL_INDEX_WIDTH+1:2];
    assign o_local_count = local_counters[o_local_index];
    assign o_local_taken = o_hit & o_local_count[1];
    // Decode the BRU's valid saturated global-counter transition (Table 7).
    assign resolved_taken = (i_update_old_count[1] ^ i_update_old_count[0])
        ? i_update_count[1] : i_update_count[0];

    always_comb begin
        case (i_update_local_count)
            2'b00: local_next_count = resolved_taken ? 2'b01 : 2'b00;
            2'b01: local_next_count = resolved_taken ? 2'b10 : 2'b00;
            2'b10: local_next_count = resolved_taken ? 2'b11 : 2'b01;
            2'b11: local_next_count = resolved_taken ? 2'b11 : 2'b10;
            default: local_next_count = i_update_local_count;
        endcase
    end

    genvar local_entry;
    generate
    for (local_entry = 0; local_entry < LOCAL_ENTRY_COUNT; local_entry = local_entry + 1) begin : g_local
        always_ff @(posedge i_clk or negedge i_rstn) begin
            if (!i_rstn) begin
                local_counters[local_entry] <= 2'b01;
            end else if (i_update & (i_update_local_index == LOCAL_INDEX_WIDTH'(local_entry))) begin
                local_counters[local_entry] <= local_next_count;
            end
        end
    end
    endgenerate

    // =========================================================================
    // Three-Bit Tournament Chooser
    // =========================================================================
    localparam int CHOOSER_ENTRY_COUNT = 2**BTB_INDEX_WIDTH;
    logic [2:0] chooser [0:CHOOSER_ENTRY_COUNT-1];
    logic [2:0] chooser_next;
    logic prefer_global;
    logic prefer_local;
    logic chooser_update;
    wire [BTB_INDEX_WIDTH-1:0] chooser_index = i_pc[BTB_INDEX_WIDTH+1:2];
    wire [BTB_INDEX_WIDTH-1:0] chooser_update_index = i_update_pc[BTB_INDEX_WIDTH+1:2];

    assign o_chooser_count = chooser[chooser_index];
    assign o_taken = o_chooser_count[2] ? o_global_taken : o_local_taken;
    assign prefer_global = (i_update_global_taken == resolved_taken) &
        (i_update_local_taken != resolved_taken);
    assign prefer_local = (i_update_local_taken == resolved_taken) &
        (i_update_global_taken != resolved_taken);
    // Score the predictions made at IF, never new predictions after training.
    // Cold misses, jumps, bubbles and agreement do not move the chooser.
    assign chooser_update = i_update & i_update_conditional & i_update_hit;

    always_comb begin
        chooser_next = chooser[chooser_update_index];
        if (prefer_global) begin
            case (chooser[chooser_update_index])
                3'b000: chooser_next = 3'b001;
                3'b001: chooser_next = 3'b010;
                3'b010: chooser_next = 3'b011;
                3'b011: chooser_next = 3'b100;
                3'b100: chooser_next = 3'b101;
                3'b101: chooser_next = 3'b110;
                3'b110: chooser_next = 3'b111;
                default: chooser_next = 3'b111;
            endcase
        end else if (prefer_local) begin
            case (chooser[chooser_update_index])
                3'b001: chooser_next = 3'b000;
                3'b010: chooser_next = 3'b001;
                3'b011: chooser_next = 3'b010;
                3'b100: chooser_next = 3'b011;
                3'b101: chooser_next = 3'b100;
                3'b110: chooser_next = 3'b101;
                3'b111: chooser_next = 3'b110;
                default: chooser_next = 3'b000;
            endcase
        end
    end

    genvar chooser_entry;
    generate
    for (chooser_entry = 0; chooser_entry < CHOOSER_ENTRY_COUNT; chooser_entry = chooser_entry + 1) begin : g_chooser
        always_ff @(posedge i_clk or negedge i_rstn) begin
            if (!i_rstn) begin
                // Match the original tournament policy: favor global at reset.
                chooser[chooser_entry] <= 3'b111;
            end else if (chooser_update & (chooser_update_index == BTB_INDEX_WIDTH'(chooser_entry))) begin
                chooser[chooser_entry] <= chooser_next;
            end
        end
    end
    endgenerate
endmodule: tournament_branch_predictor
