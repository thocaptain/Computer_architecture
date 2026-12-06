// =============================================================================
// Module Name:   gpio_device
// Project:       Milestone 3 - Simple MCU
// Description:   Memory-mapped output, direction and input registers for 32 GPIO pins.
// =============================================================================

`timescale 1ns / 1ps

module gpio_device (
    input logic i_rden,
    // Clock & Reset
    input  logic        i_clk,
    input  logic        i_rstn,

    // Bus Interface
    input  logic        i_wren,
    input  logic [11:0] i_addr,
    input  logic [31:0] i_wdata,

    // GPIO Signals
    input  logic [31:0] i_gpio_in,

    // Bus Interface
    input  logic [3:0]  i_bmsk,
    output logic [31:0] o_rdata,

    // GPIO Signals
    output logic [31:0] o_gpio_out,
    output logic [31:0] o_gpio_dir
);
    logic [31:0] read_value;


    // =========================================================================
    // GPIO Output Register
    // =========================================================================
    mmio_register output_value (
        .i_clk   (i_clk),
        .i_rstn  (i_rstn),
        .i_wren  (i_wren & (i_addr[11:2] == 10'd0)),
        .i_wdata (i_wdata),
        .i_bmsk  (i_bmsk),
        .o_value (o_gpio_out)
    );

    // =========================================================================
    // GPIO Direction Register
    // =========================================================================
    mmio_register direction (
        .i_clk   (i_clk),
        .i_rstn  (i_rstn),
        .i_wren  (i_wren & (i_addr[11:2] == 10'd1)),
        .i_wdata (i_wdata),
        .i_bmsk  (i_bmsk),
        .o_value (o_gpio_dir)
    );

    // =========================================================================
    // Register Readback and Pin Input Selection
    // =========================================================================
    always_comb begin
        case (i_addr[11:2])
            10'd0: read_value = o_gpio_out;
            10'd1: read_value = o_gpio_dir;
            10'd2: read_value = (o_gpio_out & o_gpio_dir) | (i_gpio_in & ~o_gpio_dir);
            default: read_value = '0;
        endcase
    end
    // Synchronous response; hold the last result when read enable is low.
    always_ff @(posedge i_clk or negedge i_rstn) begin
        if (!i_rstn) o_rdata <= '0;
        else if (i_rden) o_rdata <= read_value;
    end
endmodule: gpio_device
