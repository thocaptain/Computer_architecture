// =============================================================================
// Module Name:   forwarding_ctrl
// Project:       Milestone 4 - Pipelined MCU
// Description:   Load-use stalls, EX forwarding selection and redirect flushes.
// =============================================================================

`timescale 1ns / 1ps

// Adapted from 00_src/hazard_ctrl.sv and the forwarding logic in 00_src/rv32i.sv.
// Fixed one-cycle memory responses need no LSU ready/hold-all handshake.
// Branches and jumps resolve in EX; prediction and ID-stage jal are unused.
module forwarding_ctrl
    import rv32i_pkg::*;
(
    // Decode Stage Sources
    input  logic        i_id_valid,
    input  logic        i_id_uses_rs1,
    input  logic        i_id_uses_rs2,
    input  logic [4:0]  i_id_rs1,
    input  logic [4:0]  i_id_rs2,

    // Execute Stage Load and Sources
    input  logic        i_ex_load,
    input  logic [4:0]  i_ex_rd,
    input  logic        i_ex_uses_rs1,
    input  logic        i_ex_uses_rs2,
    input  logic [4:0]  i_ex_rs1,
    input  logic [4:0]  i_ex_rs2,

    // Pending Register Writes
    input  logic        i_mem_write,
    input  logic        i_mem_load,
    input  logic [4:0]  i_mem_rd,
    input  logic        i_wb_write,
    input  logic [4:0]  i_wb_rd,

    // Branch Redirect
    input  logic        i_redirect,

    // Stall and Flush Control
    output logic        o_stall,
    output logic        o_if_id_flush,
    output logic        o_id_ex_flush,

    // Execute Forwarding Selectors
    output EXFwdSel_e    o_rs1_sel,
    output EXFwdSel_e    o_rs2_sel
);

    // =========================================================================
    // Internal Hazard Signal
    // =========================================================================
    logic load_use;

    // =========================================================================
    // Load-Use Dependency Detection
    // =========================================================================
    // The next instruction waits one cycle for load data to reach WB.
    assign load_use = i_id_valid & i_ex_load & (|i_ex_rd) &
        ((i_id_uses_rs1 & (i_id_rs1 == i_ex_rd)) |
         (i_id_uses_rs2 & (i_id_rs2 == i_ex_rd)));

    // =========================================================================
    // Redirect Priority and Pipeline Bubbles
    // =========================================================================
    // Redirect discards ID, so its load-use dependency must not hold the PC.
    // A stall holds PC/IF-ID and inserts a bubble only into ID/EX.
    assign o_stall       = load_use & ~i_redirect;
    assign o_if_id_flush = i_redirect;
    assign o_id_ex_flush = i_redirect | o_stall;

    // =========================================================================
    // Execute Forwarding Selection
    // =========================================================================
    // MEM contains the newer result and wins if both MEM and WB match.
    // A matching load in MEM cannot supply data; do not fall back to an older
    // WB writer to that register. Load-use stalls prevent this case in EX.
    always_comb begin
        o_rs1_sel = EX_FWD_NA;
        o_rs2_sel = EX_FWD_NA;

        if (i_ex_uses_rs1) begin
            if (i_mem_write & (|i_mem_rd) & (i_ex_rs1 == i_mem_rd)) begin
                if (!i_mem_load) begin
                    o_rs1_sel = EX_FWD_EX_MEM;
                end
            end else if (i_wb_write & (|i_wb_rd) & (i_ex_rs1 == i_wb_rd)) begin
                o_rs1_sel = EX_FWD_MEM_WB;
            end
        end

        if (i_ex_uses_rs2) begin
            if (i_mem_write & (|i_mem_rd) & (i_ex_rs2 == i_mem_rd)) begin
                if (!i_mem_load) begin
                    o_rs2_sel = EX_FWD_EX_MEM;
                end
            end else if (i_wb_write & (|i_wb_rd) & (i_ex_rs2 == i_wb_rd)) begin
                o_rs2_sel = EX_FWD_MEM_WB;
            end
        end
    end
endmodule: forwarding_ctrl
