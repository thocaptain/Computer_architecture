// =============================================================================
// Module Name:   milestone4_board_wrapper
// Project:       Milestone 4 - Pipelined MCU
// Description:   MCU board adapter with clock division, synchronized reset and
//                inputs, direct LED/HEX outputs and 32 bidirectional GPIO pins.
// =============================================================================

`timescale 1ns / 1ps
`include "mcu_config.svh"

module milestone4_board_wrapper #(
    parameter int unsigned CONFIG          = `MILESTONE4_CONFIG,
    parameter PROGRAMFILE                  = `IMEM_FILE,
    parameter int unsigned CLOCK_DIV_LOG2  = 0,
    parameter int unsigned IMEM_ADDR_WIDTH = `IMEM_ADDR_WIDTH,
    parameter int unsigned DMEM_ADDR_WIDTH = `DMEM_ADDR_WIDTH,
    parameter bit GPIO_INPUT_ENABLE       = 1'b1
)(
    // Board Clock & Active-Low Push Buttons
    input  logic        CLOCK_50,
    input  logic [3:0]  KEY,

    // Slide Switches
    input  logic [17:0] SW,

    // LED Outputs
    output wire  [17:0] LEDR,
    output wire  [7:0]  LEDG,

    // Active-Low Seven-Segment Outputs
    output wire  [6:0]  HEX0,
    output wire  [6:0]  HEX1,
    output wire  [6:0]  HEX2,
    output wire  [6:0]  HEX3,
    output wire  [6:0]  HEX4,
    output wire  [6:0]  HEX5,
    output wire  [6:0]  HEX6,
    output wire  [6:0]  HEX7,


`ifdef M4_USE_SDRAM
    output wire [12:0] DRAM_ADDR,
    output wire [1:0] DRAM_BA,
    inout wire [15:0] DRAM_DQ,
    output wire DRAM_CLK, DRAM_CKE, DRAM_CS_N,
    output wire DRAM_RAS_N, DRAM_CAS_N, DRAM_WE_N,
    output wire DRAM_LDQM, DRAM_UDQM,
`endif

    // Bidirectional GPIO Header Pins
    inout  wire  [31:0] GPIO
);

    // =========================================================================
    // Board Build Configuration
    // =========================================================================
    // Clock frequency is 50 MHz / 2**CLOCK_DIV_LOG2. A value of 0 bypasses
    // the divider. The default is 50 MHz (divider bypassed). IMEM defaults to 64 KiB and
    // synchronous internal DMEM defaults to 16 KiB (Milestone 4 minimum).
    // PROGRAMFILE selects the application image in 32-bit-word hex format.
    // Define the input and generated clocks in the board project's SDC file,
    // and check setup/hold timing at the actual MCU clock after compilation.
    // KEY[0] is reserved for reset. Software receives KEY[3:1] in bits [3:1],
    // with bit 0 tied inactive. Button debouncing can be handled in software.
    // Use the pin assignments for the actual board and GPIO header in use.
    // DE10 uses no GPIO in this project: GPIO_INPUT_ENABLE=0 ties its MCU
    // GPIO input to zero instead of sampling an unconnected header.
    // Leave SIM_ONLY and M4_RUNTIME_IMAGE undefined in FPGA builds.

    // =========================================================================
    // Internal Clock, Reset and Device Signals
    // =========================================================================
    wire         mcu_clk;
    wire         mcu_rstn;
    wire [31:0]  ledr;
    wire [31:0]  ledg;
    wire [31:0]  gpio_out;
    wire [31:0]  gpio_dir;

    (* async_reg = "true" *) logic [1:0]  reset_sync;
    (* async_reg = "true" *) logic [17:0] sw_meta;
    (* async_reg = "true" *) logic [17:0] sw_sync;
    (* async_reg = "true" *) logic [2:0]  key_meta;
    (* async_reg = "true" *) logic [2:0]  key_sync;
    (* async_reg = "true" *) logic [31:0] gpio_meta;
    (* async_reg = "true" *) logic [31:0] gpio_sync;

    // =========================================================================
    // Optional Clock Divider
    // =========================================================================
    generate
        if (CLOCK_DIV_LOG2 == 0) begin : g_board_clock
            assign mcu_clk = CLOCK_50;
        end else begin : g_divided_clock
            logic [CLOCK_DIV_LOG2-1:0] clock_count;
            wire  [CLOCK_DIV_LOG2-1:0] next_clock_count;
            wire                       divider_rstn;
            (* async_reg = "true" *) logic [1:0] divider_reset_sync;

            // Release the divider's reset in the board-clock domain.
            always_ff @(posedge CLOCK_50 or negedge KEY[0]) begin
                if (!KEY[0]) begin
                    divider_reset_sync <= 2'b00;
                end else begin
                    divider_reset_sync <= {divider_reset_sync[0], 1'b1};
                end
            end

            assign divider_rstn = divider_reset_sync[1];

            bit_adder #(
                .WIDTH (CLOCK_DIV_LOG2)
            ) divider_increment (
                .i_a     (clock_count),
                .i_b     (CLOCK_DIV_LOG2'(1)),
                .i_carry (1'b0),
                .o_sum   (next_clock_count),
                .o_carry ()
            );

            always_ff @(posedge CLOCK_50 or negedge divider_rstn) begin
                if (!divider_rstn) begin
                    clock_count <= '0;
                end else begin
                    clock_count <= next_clock_count;
                end
            end

            assign mcu_clk = clock_count[CLOCK_DIV_LOG2-1];
        end
    endgenerate

    // =========================================================================
    // Asynchronous Reset Assertion and Synchronous Release
    // =========================================================================
    always_ff @(posedge mcu_clk or negedge KEY[0]) begin
        if (!KEY[0]) begin
            reset_sync <= 2'b00;
        end else begin
            reset_sync <= {reset_sync[0], 1'b1};
        end
    end

    assign mcu_rstn = reset_sync[1];

    // =========================================================================
    // Two-Stage Input Synchronizers
    // =========================================================================
    always_ff @(posedge mcu_clk or negedge mcu_rstn) begin
        if (!mcu_rstn) begin
            sw_meta   <= '0;
            sw_sync   <= '0;
            key_meta  <= '1;
            key_sync  <= '1;
            gpio_meta <= '0;
            gpio_sync <= '0;
        end else begin
            sw_meta   <= SW;
            sw_sync   <= sw_meta;
            key_meta  <= KEY[3:1];
            key_sync  <= key_meta;
            gpio_meta <= GPIO_INPUT_ENABLE ? GPIO : 32'b0;
            gpio_sync <= gpio_meta;
        end
    end

    // =========================================================================
    // GPIO Tri-State Buffers
    // =========================================================================
    // DIR=1 drives the output value. DIR=0 releases the pin for external input.
    genvar pin_index;
    generate
        for (pin_index = 0; pin_index < 32; pin_index = pin_index + 1) begin : g_gpio
            assign GPIO[pin_index] = gpio_dir[pin_index]
                ? gpio_out[pin_index]
                : 1'bz;
        end
    endgenerate

    // =========================================================================
    // Board LED Pin Mapping
    // =========================================================================
    assign LEDR = ledr[17:0];
    assign LEDG = ledg[7:0];

`ifdef M4_USE_SDRAM
    wire ext_request, ext_wren, ext_ack, ext_init_done;
    wire [31:0] ext_addr, ext_wdata, ext_rdata;
    wire [3:0] ext_bmsk;
    mcu_sdram_backend #(
        .USE_CACHE (CONFIG == 7),
        .CLOCK_HZ (50000000 / (2**CLOCK_DIV_LOG2))
    ) external_sdram (
        .i_clk(mcu_clk), .i_rstn(mcu_rstn),
        .i_request(ext_request), .i_addr(ext_addr[25:0]),
        .i_wdata(ext_wdata), .i_bmsk(ext_bmsk), .i_wren(ext_wren),
        .o_rdata(ext_rdata), .o_ack(ext_ack), .o_init_done(ext_init_done),
        .DRAM_ADDR(DRAM_ADDR), .DRAM_BA(DRAM_BA), .DRAM_DQ(DRAM_DQ),
        .DRAM_CLK(DRAM_CLK), .DRAM_CKE(DRAM_CKE), .DRAM_CS_N(DRAM_CS_N),
        .DRAM_RAS_N(DRAM_RAS_N), .DRAM_CAS_N(DRAM_CAS_N),
        .DRAM_WE_N(DRAM_WE_N), .DRAM_LDQM(DRAM_LDQM), .DRAM_UDQM(DRAM_UDQM)
    );
`endif

    // =========================================================================
    // MCU Instance
    // =========================================================================
    milestone4 #(
        .CONFIG          (CONFIG),
        .PROGRAMFILE     (PROGRAMFILE),
        .IMEM_ADDR_WIDTH (IMEM_ADDR_WIDTH),
        .DMEM_ADDR_WIDTH (DMEM_ADDR_WIDTH)
    ) mcu (
        .i_clk         (mcu_clk),
        .i_rstn        (mcu_rstn),
`ifdef M4_USE_SDRAM
        .i_ext_init_done(ext_init_done), .i_ext_ack(ext_ack),
        .i_ext_rdata(ext_rdata), .o_ext_request(ext_request),
        .o_ext_addr(ext_addr), .o_ext_wdata(ext_wdata),
        .o_ext_bmsk(ext_bmsk), .o_ext_wren(ext_wren),
`endif
        .i_sw          (sw_sync),
        .i_key         ({key_sync, 1'b1}),
        .o_ledr        (ledr),
        .o_ledg        (ledg),
        .o_ledb        (),
        .o_hex0        (HEX0),
        .o_hex1        (HEX1),
        .o_hex2        (HEX2),
        .o_hex3        (HEX3),
        .o_hex4        (HEX4),
        .o_hex5        (HEX5),
        .o_hex6        (HEX6),
        .o_hex7        (HEX7),
        .i_gpio_in     (gpio_sync),
        .o_gpio_out    (gpio_out),
        .o_gpio_dir    (gpio_dir),
        .o_event_valid (), //unused
        .o_event_data  (), //unused
        .o_print_valid (), //unused
        .o_print_char  (), //unused
        .o_halt        (), //unused
        .o_db_valid    (), //unused
        .o_db_branch   (), //unused
        .o_db_mispred  ()  //unused
    );
endmodule: milestone4_board_wrapper
