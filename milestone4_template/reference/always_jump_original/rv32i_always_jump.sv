// Static taken prediction: every BTB hit predicts the saved branch target.
// A BTB miss follows PC + 4 until decode can populate the target entry.
module rv32i_always_jump
    import rv32i_pkg::*;
#(
    parameter INST_MEM_ADDR_W = 10,
    parameter MEM_TYPE = MEM_FLOP,
    parameter CACHE = 1,
    parameter DDR3_MEM = 0
)
(
      input  logic        i_clk
    , input  logic        i_rst_n
    , output logic [31:0] o_pc_debug
    , output logic        o_insn_vld
    , output logic [31:0] o_io_ledr
    , output logic [31:0] o_io_ledg
    , output logic [6:0]  o_io_hex0
    , output logic [6:0]  o_io_hex1
    , output logic [6:0]  o_io_hex2
    , output logic [6:0]  o_io_hex3
    , output logic [6:0]  o_io_hex4
    , output logic [6:0]  o_io_hex5
    , output logic [6:0]  o_io_hex6
    , output logic [6:0]  o_io_hex7
    , output logic [31:0] o_io_lcd
    , input  logic [31:0] i_io_sw
    , input  logic [3:0]  i_io_btn
    , output logic        o_lcd_vld
    , output logic [17:0] SRAM_ADDR
    , inout  wire  [15:0] SRAM_DQ
    , output logic        SRAM_CE_N
    , output logic        SRAM_WE_N
    , output logic        SRAM_LB_N
    , output logic        SRAM_UB_N
    , output logic        SRAM_OE_N

    // DDR3 backend: shared AXI clock is i_clk; PHY clocks are supplied by the board.
    /* verilator lint_off UNUSEDSIGNAL */
    , input  logic        i_ddr_clk
    , input  logic        i_ddr_clk90
    , input  logic        i_ddr_ref_clk
    /* verilator lint_on UNUSEDSIGNAL */
    , output logic        o_ddr_error
    , output wire        ddr3_reset_n
    , output wire [ 0:0] ddr3_cke
    , output wire [ 0:0] ddr3_ck_p
    , output wire [ 0:0] ddr3_ck_n
    , output wire [ 0:0] ddr3_cs_n
    , output wire        ddr3_ras_n
    , output wire        ddr3_cas_n
    , output wire        ddr3_we_n
    , output wire [ 2:0] ddr3_ba
    , output wire [13:0] ddr3_addr
    , output wire [ 0:0] ddr3_odt
    , output wire [ 1:0] ddr3_dm
    , inout  wire [ 1:0] ddr3_dqs_p
    , inout  wire [ 1:0] ddr3_dqs_n
    , inout  wire [15:0] ddr3_dq
);
    rv32i #(
        .INST_MEM_ADDR_W(INST_MEM_ADDR_W),
        .MEM_TYPE(MEM_TYPE),
        .DDR3_MEM(DDR3_MEM),
        .CACHE(CACHE),
        .ENABLE_FORWARDING(1),
        .ENABLE_BRANCH_PREDICTION(1),
        .BRANCH_PRED_STRATEGY(PRED_NONE)
    ) core (.*);
endmodule
