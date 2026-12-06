// =============================================================================
// Module Name:   pipeline_stall_ctrl
// Project:       Milestone 4 - Pipelined MCU
// Description:   RAW hazard detection with redirect priority for stall-only mode.
// =============================================================================

`timescale 1ns / 1ps

// Adapted from 00_src/rv32i.sv with ENABLE_FORWARDING = 0.
module pipeline_stall_ctrl (
    // Decode Stage Sources
    input  logic       i_id_valid,
    input  logic       i_uses_rs1,
    input  logic       i_uses_rs2,
    input  logic [4:0] i_rs1,
    input  logic [4:0] i_rs2,

    // Pending Register Writes
    input  logic       i_ex_write,
    input  logic       i_mem_write,
    input  logic       i_wb_write,
    input  logic [4:0] i_ex_rd,
    input  logic [4:0] i_mem_rd,
    input  logic [4:0] i_wb_rd,

    // Branch Redirect
    input  logic       i_redirect,

    // Stall Control
    output logic       o_stall
);

    // =========================================================================
    // Internal Hazard Signal
    // =========================================================================
    logic raw_hazard;

    // =========================================================================
    // RAW Dependency Detection
    // =========================================================================
    // Without bypass, ID waits for producers in EX, MEM and WB.
    assign raw_hazard = i_id_valid & (
        (i_ex_write & (|i_ex_rd) &
            ((i_uses_rs1 & (i_rs1 == i_ex_rd)) | (i_uses_rs2 & (i_rs2 == i_ex_rd)))) |
        (i_mem_write & (|i_mem_rd) &
            ((i_uses_rs1 & (i_rs1 == i_mem_rd)) | (i_uses_rs2 & (i_rs2 == i_mem_rd)))) |
        (i_wb_write & (|i_wb_rd) &
            ((i_uses_rs1 & (i_rs1 == i_wb_rd)) | (i_uses_rs2 & (i_rs2 == i_wb_rd)))));

    // =========================================================================
    // Redirect Priority
    // =========================================================================
    // ID is discarded on a redirect; its RAW dependency must not hold the PC.
    // Older instructions continue retiring.
    assign o_stall = raw_hazard & ~i_redirect;
endmodule: pipeline_stall_ctrl
