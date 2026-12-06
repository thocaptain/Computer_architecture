// =============================================================================
// Module Name:   mcu_sdram_backend
// Project:       Milestone 4 - Pipelined MCU
// Description:   Selectable direct or cached external SDRAM data-memory backend.
// =============================================================================

`timescale 1ns / 1ps

module mcu_sdram_backend #(
    parameter bit     USE_CACHE      = 1'b0,
    parameter integer CLOCK_HZ       = 50000000,
    parameter integer POWERUP_CYCLES = CLOCK_HZ / 5000
)(
    // Clock & Reset
    input  wire        i_clk,
    input  wire        i_rstn,

    // CPU Request Interface
    input  wire        i_request,
    input  wire [25:0] i_addr,
    input  wire [31:0] i_wdata,
    input  wire [3:0]  i_bmsk,
    input  wire        i_wren,
    output wire [31:0] o_rdata,
    output wire        o_ack,
    output wire        o_init_done,

    // External SDRAM Pins
    output wire [12:0] DRAM_ADDR,
    output wire [1:0]  DRAM_BA,
    inout  wire [15:0] DRAM_DQ,
    output wire        DRAM_CLK,
    output wire        DRAM_CKE,
    output wire        DRAM_CS_N,
    output wire        DRAM_RAS_N,
    output wire        DRAM_CAS_N,
    output wire        DRAM_WE_N,
    output wire        DRAM_LDQM,
    output wire        DRAM_UDQM
);

    // =========================================================================
    // SDRAM Controller Request and Response Signals
    // =========================================================================
    wire        mem_request;
    wire        mem_write;
    wire        mem_ack;
    wire [25:0] mem_addr;
    wire [31:0] mem_wdata;
    wire [31:0] mem_rdata;
    wire [3:0]  mem_bmsk;

    // =========================================================================
    // Data-Memory Backend Selection
    // =========================================================================
    // Configurations 1..6 bypass the cache; configuration 7 enables it.
    // Only the CPU DMEM region reaches this backend. MMIO bypasses it.
    generate
        if (USE_CACHE) begin : g_cache
            wire cache_ready;

            // 32 lines x 16 words x 4 bytes = 2 KiB, 64-byte lines.
            m4_dcache #(
                .TOTAL_ADDR_W  (26),
                .OFFSET_ADDR_W (4),
                .IDX_ADDR_W    (5)
            ) dcache (
                .i_clk       (i_clk),
                .i_rst_n     (i_rstn && o_init_done),
                .i_ADDR      (i_addr),
                .i_WDATA     (i_wdata),
                .i_BMASK     (i_bmsk),
                .i_WREN      (i_wren),
                .i_VALID     (i_request && o_init_done),
                .o_READY     (cache_ready),
                .o_RDATA     (o_rdata),
                .o_mem_ADDR  (mem_addr),
                .o_mem_WDATA (mem_wdata),
                .o_mem_BMASK (mem_bmsk),
                .o_mem_WREN  (mem_write),
                .i_mem_RDATA (mem_rdata),
                .o_mem_VALID (mem_request),
                .i_mem_READY (mem_ack)
            );

            assign o_ack = i_request && o_init_done && cache_ready;
        end else begin : g_direct
            assign mem_request = i_request;
            assign mem_addr    = i_addr;
            assign mem_wdata   = i_wdata;
            assign mem_bmsk    = i_bmsk;
            assign mem_write   = i_wren;
            assign o_rdata     = mem_rdata;
            assign o_ack       = mem_ack;
        end
    endgenerate

    // =========================================================================
    // External SDRAM Controller
    // =========================================================================
    mcu_sdram_ctrl #(
        .CLOCK_HZ       (CLOCK_HZ),
        .POWERUP_CYCLES (POWERUP_CYCLES)
    ) controller (
        .i_clk        (i_clk),
        .i_rstn       (i_rstn),
        .i_request    (mem_request && o_init_done),
        .i_addr       (mem_addr),
        .i_wdata      (mem_wdata),
        .i_bmsk       (mem_bmsk),
        .i_wren       (mem_write),
        .o_rdata      (mem_rdata),
        .o_ack        (mem_ack),
        .o_init_done  (o_init_done),
        .DRAM_ADDR    (DRAM_ADDR),
        .DRAM_BA      (DRAM_BA),
        .DRAM_DQ      (DRAM_DQ),
        .DRAM_CLK     (DRAM_CLK),
        .DRAM_CKE     (DRAM_CKE),
        .DRAM_CS_N    (DRAM_CS_N),
        .DRAM_RAS_N   (DRAM_RAS_N),
        .DRAM_CAS_N   (DRAM_CAS_N),
        .DRAM_WE_N    (DRAM_WE_N),
        .DRAM_LDQM    (DRAM_LDQM),
        .DRAM_UDQM    (DRAM_UDQM)
    );
endmodule: mcu_sdram_backend
