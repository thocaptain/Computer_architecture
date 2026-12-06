// =============================================================================
// Module Name:   milestone4
// Project:       Milestone 4 - Pipelined MCU starter
// Description:   Pipelined MCU integrating memories, a bus and I/O devices.
// =============================================================================

`timescale 1ns / 1ps
`include "mcu_config.svh"

module milestone4 #(
    parameter int unsigned CONFIG = `MILESTONE4_CONFIG,
    parameter PROGRAMFILE                  = `IMEM_FILE,
    parameter int unsigned IMEM_ADDR_WIDTH = `IMEM_ADDR_WIDTH,
    parameter int unsigned DMEM_ADDR_WIDTH = `DMEM_ADDR_WIDTH
)(
    // Clock & Reset
    input  logic        i_clk,
    input  logic        i_rstn,

`ifdef M4_USE_SDRAM
    // Board-only variable-latency DMEM backend; absent from the server top.
    input  logic        i_ext_init_done,
    input  logic        i_ext_ack,
    input  logic [31:0] i_ext_rdata,
    output wire         o_ext_request,
    output wire [31:0] o_ext_addr,
    output wire [31:0] o_ext_wdata,
    output wire [3:0]  o_ext_bmsk,
    output wire         o_ext_wren,
`endif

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

    // =========================================================================
    // Internal Bus and Device Signals
    // =========================================================================
    wire imem_rden, bus_rden;
    wire [7:0] device_rden;
    wire [31:0]      imem_addr;
    wire [31:0]      instruction;
    wire [31:0]      bus_addr;
    wire [31:0]      bus_wdata;
    wire [31:0]      bus_rdata;
    wire [3:0]       bus_bmsk;
    wire             bus_wren;
    wire [7:0]       device_wren;
    wire [7:0][31:0] device_rdata;
    wire [7:0][6:0]  hex_pins;

`ifndef M4_USE_SDRAM
    generate if (CONFIG == 7) begin : g_cache_requires_sdram
        initial $fatal(1,"CONFIG=7 requires M4_USE_SDRAM and the cached SDRAM board backend");
    end endgenerate
`endif
    wire cpu_wait;
    wire cpu_enable = !cpu_wait;
`ifdef M4_USE_SDRAM
    wire external_selected = bus_addr[31:14] == 18'h21000;
    assign cpu_wait = !i_ext_init_done ||
        ((bus_rden || bus_wren) && external_selected && !i_ext_ack);
    assign o_ext_request = i_rstn && i_ext_init_done && external_selected &&
        (bus_rden || bus_wren);
    assign o_ext_addr = bus_addr - 32'h8400_0000;
    assign o_ext_wdata = bus_wdata;
    assign o_ext_bmsk = bus_bmsk;
    assign o_ext_wren = bus_wren;
`else
    assign cpu_wait = 1'b0;
`endif

    // =========================================================================
    // Seven-Segment Pin Mapping
    // =========================================================================
    assign {o_hex7, o_hex6, o_hex5, o_hex4, o_hex3, o_hex2, o_hex1, o_hex0} =
        hex_pins;

    // =========================================================================
    // Pipeline Processor Selection (Default: `MILESTONE4_CONFIG)
    // =========================================================================
    generate
        if (CONFIG == 1) begin : g_stall
            rv32i_pipeline_stall #(.SUPPORT_WAIT(1'b1)) cpu (
                .i_mem_wait   (cpu_wait),
                .i_clk        (i_clk),
                .i_rstn       (i_rstn),
                .o_imem_addr  (imem_addr),
                .o_imem_rden  (imem_rden),
                .i_imem_rdata (instruction),
                .o_dmem_addr  (bus_addr),
                .o_dmem_wdata (bus_wdata),
                .o_dmem_bmsk  (bus_bmsk),
                .o_dmem_rden  (bus_rden),
                .o_dmem_wren  (bus_wren),
                .i_dmem_rdata (bus_rdata),
                .o_db_valid   (o_db_valid),
                .o_db_branch  (o_db_branch),
                .o_db_mispred (o_db_mispred)
            );
        end else if (CONFIG == 2) begin : g_forwarding
            rv32i_pipeline_forwarding #(.SUPPORT_WAIT(1'b1)) cpu (
                .i_mem_wait   (cpu_wait),
                .i_clk        (i_clk),
                .i_rstn       (i_rstn),
                .o_imem_addr  (imem_addr),
                .o_imem_rden  (imem_rden),
                .i_imem_rdata (instruction),
                .o_dmem_addr  (bus_addr),
                .o_dmem_wdata (bus_wdata),
                .o_dmem_bmsk  (bus_bmsk),
                .o_dmem_rden  (bus_rden),
                .o_dmem_wren  (bus_wren),
                .i_dmem_rdata (bus_rdata),
                .o_db_valid   (o_db_valid),
                .o_db_branch  (o_db_branch),
                .o_db_mispred (o_db_mispred)
            );
        end else if (CONFIG == 3) begin : g_static_taken
            rv32i_always_jump #(.SUPPORT_WAIT(1'b1)) cpu (
                .i_mem_wait   (cpu_wait),
                .i_clk        (i_clk),
                .i_rstn       (i_rstn),
                .o_imem_addr  (imem_addr),
                .o_imem_rden  (imem_rden),
                .i_imem_rdata (instruction),
                .o_dmem_addr  (bus_addr),
                .o_dmem_wdata (bus_wdata),
                .o_dmem_bmsk  (bus_bmsk),
                .o_dmem_rden  (bus_rden),
                .o_dmem_wren  (bus_wren),
                .i_dmem_rdata (bus_rdata),
                .o_db_valid   (o_db_valid),
                .o_db_branch  (o_db_branch),
                .o_db_mispred (o_db_mispred)
            );
        end else if (CONFIG == 4) begin : g_bimodal
            rv32i_bimodal #(.SUPPORT_WAIT(1'b1)) cpu (
                .i_mem_wait   (cpu_wait),
                .i_clk        (i_clk),
                .i_rstn       (i_rstn),
                .o_imem_addr  (imem_addr),
                .o_imem_rden  (imem_rden),
                .i_imem_rdata (instruction),
                .o_dmem_addr  (bus_addr),
                .o_dmem_wdata (bus_wdata),
                .o_dmem_bmsk  (bus_bmsk),
                .o_dmem_rden  (bus_rden),
                .o_dmem_wren  (bus_wren),
                .i_dmem_rdata (bus_rdata),
                .o_db_valid   (o_db_valid),
                .o_db_branch  (o_db_branch),
                .o_db_mispred (o_db_mispred)
            );
        end else if (CONFIG == 5) begin : g_gshare
            rv32i_gshare #(.SUPPORT_WAIT(1'b1)) cpu (
                .i_mem_wait   (cpu_wait),
                .i_clk        (i_clk),
                .i_rstn       (i_rstn),
                .o_imem_addr  (imem_addr),
                .o_imem_rden  (imem_rden),
                .i_imem_rdata (instruction),
                .o_dmem_addr  (bus_addr),
                .o_dmem_wdata (bus_wdata),
                .o_dmem_bmsk  (bus_bmsk),
                .o_dmem_rden  (bus_rden),
                .o_dmem_wren  (bus_wren),
                .i_dmem_rdata (bus_rdata),
                .o_db_valid   (o_db_valid),
                .o_db_branch  (o_db_branch),
                .o_db_mispred (o_db_mispred)
            );
        end else if (CONFIG == 6) begin : g_tournament
            rv32i_tournament #(.SUPPORT_WAIT(1'b1)) cpu (
                .i_mem_wait   (cpu_wait),
                .i_clk        (i_clk),
                .i_rstn       (i_rstn),
                .o_imem_addr  (imem_addr),
                .o_imem_rden  (imem_rden),
                .i_imem_rdata (instruction),
                .o_dmem_addr  (bus_addr),
                .o_dmem_wdata (bus_wdata),
                .o_dmem_bmsk  (bus_bmsk),
                .o_dmem_rden  (bus_rden),
                .o_dmem_wren  (bus_wren),
                .i_dmem_rdata (bus_rdata),
                .o_db_valid   (o_db_valid),
                .o_db_branch  (o_db_branch),
                .o_db_mispred (o_db_mispred)
            );
        end else if (CONFIG == 7) begin : g_cached
            rv32i_cached #(.SUPPORT_WAIT(1'b1)) cpu (
                .i_mem_wait   (cpu_wait),
                .i_clk        (i_clk),
                .i_rstn       (i_rstn),
                .o_imem_addr  (imem_addr),
                .o_imem_rden  (imem_rden),
                .i_imem_rdata (instruction),
                .o_dmem_addr  (bus_addr),
                .o_dmem_wdata (bus_wdata),
                .o_dmem_bmsk  (bus_bmsk),
                .o_dmem_rden  (bus_rden),
                .o_dmem_wren  (bus_wren),
                .i_dmem_rdata (bus_rdata),
                .o_db_valid   (o_db_valid),
                .o_db_branch  (o_db_branch),
                .o_db_mispred (o_db_mispred)
            );
        end else begin : g_invalid_config
            initial $fatal(1, "MILESTONE4_CONFIG must be 1 through 7");
        end
    endgenerate

    // =========================================================================
    // Instruction Memory
    // =========================================================================
    imem #(
        .ADDR_WIDTH  (IMEM_ADDR_WIDTH),
        .PROGRAMFILE (PROGRAMFILE)
    ) imem (
        .i_rden(imem_rden),
        .i_clk  (i_clk),
        .i_addr (imem_addr),
        .o_data (instruction)
    );

    // =========================================================================
    // Single-Master Bus
    // =========================================================================
    simple_bus bus (
        .i_clk(i_clk),
        .i_rstn(i_rstn),
        .i_rden(bus_rden & cpu_enable),
        .o_rden(device_rden),
        .i_addr  (bus_addr),
        .i_wren  (bus_wren & cpu_enable),
        .i_rdata (device_rdata),
        .o_wren  (device_wren),
        .o_rdata (bus_rdata)
    );

    // =========================================================================
    // Data Memory
    // =========================================================================
`ifdef M4_USE_SDRAM
    // Capture the response alongside MEM/WB metadata. Hold a preceding WB load
    // throughout the next pending request; raw SDRAM data must not feed WB.
    logic [31:0] external_read_data;
    always_ff @(posedge i_clk) begin
        if (device_rden[0]) external_read_data <= i_ext_rdata;
    end
    assign device_rdata[0] = external_read_data;
`else
    dmem #(
        .ADDR_WIDTH (DMEM_ADDR_WIDTH)
    ) dmem (
        .i_rden(device_rden[0]),
        .i_clk   (i_clk),
        .i_addr  (bus_addr),
        .i_wdata (bus_wdata),
        .i_bmsk  (bus_bmsk),
        .i_wren  (device_wren[0]),
        .o_rdata (device_rdata[0])
    );

`endif

    // =========================================================================
    // LED and Seven-Segment Devices
    // =========================================================================
    led_device led (
        .i_rden(device_rden[1]),
        .i_clk   (i_clk),
        .i_rstn  (i_rstn),
        .i_addr  (bus_addr[11:0]),
        .i_wdata (bus_wdata),
        .i_bmsk  (bus_bmsk),
        .i_wren  (device_wren[1]),
        .o_rdata (device_rdata[1]),
        .o_ledr  (o_ledr),
        .o_ledg  (o_ledg),
        .o_ledb  (o_ledb)
    );

    hex_device hex_display (
        .i_rden(device_rden[2]),
        .i_clk   (i_clk),
        .i_rstn  (i_rstn),
        .i_addr  (bus_addr[11:0]),
        .i_wdata (bus_wdata),
        .i_bmsk  (bus_bmsk),
        .i_wren  (device_wren[2]),
        .o_rdata (device_rdata[2]),
        .o_hex   (hex_pins)
    );

    // =========================================================================
    // Switch and Button Inputs
    // =========================================================================
    input_device switches (
        .i_rden(device_rden[3]),
        .i_clk(i_clk),
        .i_rstn(i_rstn),
        .i_addr  (bus_addr[11:0]),
        .i_value ({14'b0, i_sw}),
        .o_rdata (device_rdata[3])
    );

    input_device keys (
        .i_rden(device_rden[4]),
        .i_clk(i_clk),
        .i_rstn(i_rstn),
        .i_addr  (bus_addr[11:0]),
        .i_value ({28'b0, ~i_key}),
        .o_rdata (device_rdata[4])
    );

    // =========================================================================
    // Timer Device
    // =========================================================================
    timer_device timer (
        .i_rden(device_rden[5]),
        .i_clk   (i_clk),
        .i_rstn  (i_rstn),
        .i_addr  (bus_addr[11:0]),
        .i_wdata (bus_wdata),
        .i_bmsk  (bus_bmsk),
        .i_wren  (device_wren[5]),
        .o_rdata (device_rdata[5])
    );

    // =========================================================================
    // GPIO Device
    // =========================================================================
    gpio_device gpio (
        .i_rden(device_rden[6]),
        .i_clk      (i_clk),
        .i_rstn     (i_rstn),
        .i_addr     (bus_addr[11:0]),
        .i_wdata    (bus_wdata),
        .i_bmsk     (bus_bmsk),
        .i_wren     (device_wren[6]),
        .o_rdata    (device_rdata[6]),
        .i_gpio_in  (i_gpio_in),
        .o_gpio_out (o_gpio_out),
        .o_gpio_dir (o_gpio_dir)
    );

    // =========================================================================
    // Simulation Testbench Device
    // =========================================================================
    // Enable with +define+SIM_ONLY when compiling simulation sources.
    // The testbench device is write-only and has no read-data port.
    assign device_rdata[7] = 32'b0;

`ifdef SIM_ONLY
    tb_device_local simulation_device (
        .i_rstn(i_rstn),
        .i_bmsk(bus_bmsk),
        .o_rdata(),
        .i_addr        (bus_addr[11:0]),
        .i_wdata       (bus_wdata),
        .i_wren        (device_wren[7]),
        .o_event_valid (o_event_valid),
        .o_event_data  (o_event_data),
        .o_print_valid (o_print_valid),
        .o_print_char  (o_print_char),
        .o_halt        (o_halt)
    );
`else
    assign o_event_valid = 1'b0;
    assign o_event_data  = 32'b0;
    assign o_print_valid = 1'b0;
    assign o_print_char = 8'b0;
    assign o_halt = 1'b0;
`endif
endmodule: milestone4
