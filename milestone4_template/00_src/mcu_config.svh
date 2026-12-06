`ifndef MCU_CONFIG_SVH
`define MCU_CONFIG_SVH
// Select 1: stall only, 2: forwarding, 3: static taken (BTB), 4: bimodal, 5: G-share, 6: tournament (extra), 7: tournament + D-cache + SDRAM (board).
// Override at compile time with +define+MILESTONE4_CONFIG=3.
`ifndef MILESTONE4_CONFIG
`define MILESTONE4_CONFIG 5
`endif
`ifndef IMEM_ADDR_WIDTH
`define IMEM_ADDR_WIDTH 16
`endif
`ifndef DMEM_ADDR_WIDTH
`define DMEM_ADDR_WIDTH 14
`endif
`ifndef IMEM_FILE
`define IMEM_FILE "F:/master/CTMT/milestone4_de10/full_calculator_50mhz.mem"
`endif
`ifndef M4_USE_SDRAM
`define M4_USE_SDRAM
`endif
// SIM_ONLY enables the inherited local testbench device (not the TA device).
`endif
