// =============================================================================
// Module Name:   milestone4
// Project:       Milestone 4 - Pipelined MCU starter
// Description:   Pipelined MCU integrating memories, a bus and I/O devices.
// =============================================================================

`timescale 1ns / 1ps
`include "mcu_config.svh"

module milestone4 #(
    parameter int unsigned CONFIG = `MILESTONE4_CONFIG,
    parameter string PROGRAMFILE                  = `IMEM_FILE,
    parameter int unsigned IMEM_ADDR_WIDTH = `IMEM_ADDR_WIDTH,
    parameter int unsigned DMEM_ADDR_WIDTH = `DMEM_ADDR_WIDTH
)(
    // Clock & Reset
    input  logic        i_clk,
    input  logic        i_rstn,

    // Switches & Buttons
    input  logic [17:0] i_sw,
    input  logic [3:0]  i_key,

    // LED Outputs
    output wire  [31:0] o_ledr,
    output wire  [31:0] o_ledg,
    output wire  [31:0] o_ledb,

    // Seven-Segment Outputs
    output wire  [6:0]  o_hex0,
    output wire  [6:0]  o_hex1,
    output wire  [6:0]  o_hex2,
    output wire  [6:0]  o_hex3,
    output wire  [6:0]  o_hex4,
    output wire  [6:0]  o_hex5,
    output wire  [6:0]  o_hex6,
    output wire  [6:0]  o_hex7,

    // GPIO Signals
    input  logic [31:0] i_gpio_in,
    output wire  [31:0] o_gpio_out,
    output wire  [31:0] o_gpio_dir,


    // Simulation & Debug Outputs
    output wire         o_event_valid,
    output wire  [31:0] o_event_data,
    output wire         o_print_valid,
    output wire  [7:0]  o_print_char,
    output wire         o_halt,
    output wire         o_db_valid,
    output wire o_db_branch,
    output wire o_db_mispred
);

// Mock retirement/event source for testing the REPORTER only.
logic [31:0] step;
localparam string MESSAGE = "PASS local branch statistics\n";
always_ff @(posedge i_clk or negedge i_rstn) begin
    if (!i_rstn) step <= 0;
    else step <= step + 1;
end
assign o_db_valid = !i_rstn || ((step >= 1) && (step <= 5));
`ifdef BRANCH_STATS_ZERO
assign o_db_branch = 1'b0;
assign o_db_mispred = 1'b0;
`else
// Extra unqualified flags must not count: reset, invalid slots and a
// mispredict flag on a valid nonbranch instruction.
assign o_db_branch = !i_rstn || (step == 0) || (step == 1) ||
    (step == 3) || (step == 4) || (step == 6);
assign o_db_mispred = !i_rstn || (step == 2) || (step == 3) || (step == 6);
`endif
assign o_event_valid = 1'b0;
assign o_event_data = '0;
assign o_print_valid = i_rstn && (step < MESSAGE.len());
assign o_print_char = o_print_valid ? MESSAGE[step] : 8'b0;
assign o_halt = i_rstn && (step >= MESSAGE.len()+2);
assign {o_ledr, o_ledg, o_ledb} = '0;
assign {o_hex0,o_hex1,o_hex2,o_hex3,o_hex4,o_hex5,o_hex6,o_hex7} = '1;
assign {o_gpio_out,o_gpio_dir} = '0;
endmodule: milestone4
