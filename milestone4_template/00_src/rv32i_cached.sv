// Configuration 7: tournament pipeline CPU; paired with cached SDRAM backend.
`timescale 1ns/1ps
module rv32i_cached
    import rv32i_pkg::*;
#(
    parameter bit SUPPORT_WAIT = 1'b1,
    parameter logic [31:0] RESET_PC = 32'h8000_0000
)(
    // Clock & Reset
    input  logic        i_clk,
    input  logic        i_rstn,
    input  logic        i_mem_wait,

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

    rv32i_tournament #(.SUPPORT_WAIT(SUPPORT_WAIT),.RESET_PC(RESET_PC)) core (.*);
endmodule: rv32i_cached
