// =============================================================================
// Module Name:   rv32i_pipeline
// Project:       Milestone 4 - Pipelined MCU
// Description:   Select stall-only or forwarding RV32I pipeline configurations.
// =============================================================================

`timescale 1ns / 1ps
`include "mcu_config.svh"

// Configurations 1 and 2 fetch sequentially and resolve branches/jumps in EX.
module rv32i_pipeline
    import rv32i_pkg::*;
#(
    parameter int unsigned CONFIG = `MILESTONE4_CONFIG,
    parameter logic [31:0] RESET_PC = 32'h8000_0000
)(
    // Clock & Reset
    input  logic        i_clk,
    input  logic        i_rstn,

    // Instruction Memory Interface
    output logic [31:0] o_imem_addr,
    output logic        o_imem_rden,
    input  logic [31:0] i_imem_rdata,

    // Load/Store Bus Interface
    output logic [31:0] o_dmem_addr,
    output logic [31:0] o_dmem_wdata,
    output logic [3:0]  o_dmem_bmsk,
    output logic        o_dmem_rden,
    output logic        o_dmem_wren,
    input  logic [31:0] i_dmem_rdata,

    // Simulation & Debug Outputs
    output logic        o_db_valid,
    output logic        o_db_branch,
    output logic        o_db_mispred
);

    // =========================================================================
    // Processor Configuration
    // =========================================================================
    generate
        if (CONFIG == 1) begin : g_stall
            rv32i_pipeline_stall #(
                .RESET_PC (RESET_PC)
            ) core (.i_mem_wait(1'b0), .*);
        end else if (CONFIG == 2) begin : g_forwarding
            rv32i_pipeline_forwarding #(
                .RESET_PC (RESET_PC)
            ) core (.i_mem_wait(1'b0), .*);
        end else if (CONFIG == 3) begin : g_static_taken
            rv32i_always_jump #(
                .RESET_PC (RESET_PC)
            ) core (.i_mem_wait(1'b0), .*);
        end else if (CONFIG == 4) begin : g_bimodal
            rv32i_bimodal #(
                .RESET_PC (RESET_PC)
            ) core (.i_mem_wait(1'b0), .*);
        end else if (CONFIG == 5) begin : g_gshare
            rv32i_gshare #(
                .RESET_PC (RESET_PC)
            ) core (.i_mem_wait(1'b0), .*);
        end else if (CONFIG == 6) begin : g_tournament
            rv32i_tournament #(
                .RESET_PC (RESET_PC)
            ) core (.i_mem_wait(1'b0), .*);
        end else if (CONFIG == 7) begin : g_cached_cpu
            rv32i_cached #(.SUPPORT_WAIT(1'b0),.RESET_PC(RESET_PC)) core (.i_mem_wait(1'b0), .*);
        end else begin : g_unimplemented
            initial $fatal(1, "CONFIG must be 1 through 7");
            assign o_imem_addr  = RESET_PC;
            assign o_imem_rden  = 1'b0;
            assign o_dmem_addr  = '0;
            assign o_dmem_wdata = '0;
            assign o_dmem_bmsk  = '0;
            assign o_dmem_rden  = 1'b0;
            assign o_dmem_wren  = 1'b0;
            assign o_db_valid   = 1'b0;
            assign o_db_branch  = 1'b0;
            assign o_db_mispred = 1'b0;
        end
    endgenerate
endmodule: rv32i_pipeline
