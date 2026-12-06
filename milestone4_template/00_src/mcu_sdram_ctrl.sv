// =============================================================================
// Module Name: mcu_sdram_ctrl
// Description: Conservative 50 MHz SDR SDRAM x16 controller for DE10-Standard.
// Geometry: 4 banks x 8192 rows x 1024 halfwords = 64 MiB.
// One outstanding aligned 32-bit request, two BL1 halfword commands, closed row.
// SDRAM samples commands on inverted i_clk; DQ is sampled on i_clk fall.
// READ_CAPTURE transfers the sampled halfword into o_rdata on the next rise.
// =============================================================================
`timescale 1ns/1ps
module mcu_sdram_ctrl #(
    parameter integer CLOCK_HZ = 50000000,
    parameter integer POWERUP_CYCLES = CLOCK_HZ / 5000, // >= 200 us
    parameter integer REFRESH_CYCLES = CLOCK_HZ / 166667, // <= 6 us
    parameter integer CAS_LATENCY = 2,
    parameter integer TRCD_CYCLES = 2,
    parameter integer TRP_CYCLES = 2,
    parameter integer TRFC_CYCLES = 5,
    parameter integer TWR_CYCLES = 2,
    parameter integer TMRD_CYCLES = 2
)(
    input  logic        i_clk, i_rstn,
    input  logic        i_request,
    input  logic [25:0] i_addr, // byte address, lower two bits ignored
    input  logic [31:0] i_wdata,
    input  logic [3:0]  i_bmsk,
    input  logic        i_wren,
    output logic [31:0] o_rdata,
    output wire         o_ack,
    output logic        o_init_done,
    output logic [12:0] DRAM_ADDR,
    output logic [1:0]  DRAM_BA,
    inout  wire  [15:0] DRAM_DQ,
    output wire         DRAM_CLK,
    output wire         DRAM_CKE,
    output wire         DRAM_CS_N,
    output logic        DRAM_RAS_N, DRAM_CAS_N, DRAM_WE_N,
    output logic        DRAM_LDQM, DRAM_UDQM
);
    typedef enum logic [4:0] {
        POWERUP, INIT_PRE, INIT_RP, INIT_REF, INIT_RFC, INIT_MRS, INIT_MRD,
        IDLE, ACTIVATE, ACT_WAIT, READ_CMD, READ_WAIT, READ_CAPTURE, WRITE_CMD, WRITE_WAIT,
        CLOSE_ROW, CLOSE_WAIT, REFRESH_CMD, REFRESH_WAIT, COMPLETE
    } state_t;
    state_t state;
    integer unsigned delay_count;
    integer unsigned refresh_count;
    logic [3:0] init_refreshes;
    logic [25:0] address;
    logic [31:0] write_data;
    logic [3:0] byte_mask;
    logic write_request, high_half;
    logic drive_data;
    logic [15:0] dq_sample;

    // Unconditional, reset-free input register permits I/O-register placement.
    // Capture the previous CAS response before SDRAM releases it at this edge;
    // the READ_CAPTURE state transfers it to the rising-edge logic afterwards.
    always_ff @(negedge i_clk) begin
        dq_sample <= DRAM_DQ;
    end

    // Commands retain a half-cycle setup window. DQ uses a full-cycle
    // input path followed by a half-cycle register-to-register transfer.
    // This generated clock and the external I/O delays must be constrained.
    assign DRAM_CLK = ~i_clk;
    assign DRAM_CKE = i_rstn;
    assign DRAM_CS_N = 1'b0;
    assign DRAM_DQ = drive_data ?
        (high_half ? write_data[31:16] : write_data[15:0]) : 16'bz;
    assign o_ack = i_rstn && state == COMPLETE;

    always_comb begin
        DRAM_ADDR = '0;
        DRAM_BA = address[25:24];
        DRAM_RAS_N = 1'b1;
        DRAM_CAS_N = 1'b1;
        DRAM_WE_N = 1'b1;
        DRAM_LDQM = 1'b0;
        DRAM_UDQM = 1'b0;
        drive_data = 1'b0;
        if (i_rstn) begin
            case (state)
                INIT_PRE, CLOSE_ROW: begin
                    DRAM_RAS_N = 1'b0;
                    DRAM_WE_N = 1'b0;
                    DRAM_ADDR[10] = 1'b1; // PRECHARGE ALL
                end
                INIT_REF, REFRESH_CMD: begin
                    DRAM_RAS_N = 1'b0;
                    DRAM_CAS_N = 1'b0;
                end
                INIT_MRS: begin
                    DRAM_RAS_N = 1'b0;
                    DRAM_CAS_N = 1'b0;
                    DRAM_WE_N = 1'b0;
                    DRAM_BA = 2'b00;
                    // Sequential BL=1, programmed CAS, single-location writes.
                    DRAM_ADDR = 13'h200 | (13'(CAS_LATENCY) << 4);
                end
                ACTIVATE: begin
                    DRAM_RAS_N = 1'b0;
                    DRAM_ADDR = address[23:11];
                end
                READ_CMD, WRITE_CMD: begin
                    DRAM_CAS_N = 1'b0;
                    DRAM_ADDR[9:0] = {address[10:2], high_half};
                    // Explicit precharge after both halfwords, A10 stays zero.
                    if (state == WRITE_CMD) begin
                        DRAM_WE_N = 1'b0;
                        drive_data = 1'b1;
                        DRAM_LDQM = high_half ? ~byte_mask[2] : ~byte_mask[0];
                        DRAM_UDQM = high_half ? ~byte_mask[3] : ~byte_mask[1];
                    end
                end
                default: begin end
            endcase
        end
    end

    always_ff @(posedge i_clk or negedge i_rstn) begin
        if (!i_rstn) begin
            state <= POWERUP;
            delay_count <= POWERUP_CYCLES - 1;
            refresh_count <= 0;
            init_refreshes <= 0;
            o_init_done <= 1'b0;
            address <= 0;
            write_data <= 0;
            byte_mask <= 0;
            write_request <= 0;
            high_half <= 0;
            o_rdata <= 0;
        end else begin
            // Saturate instead of wrapping: pending refresh has priority in IDLE.
            if (o_init_done && refresh_count < REFRESH_CYCLES)
                refresh_count <= refresh_count + 1;
            case (state)
                POWERUP: begin
                    if (delay_count == 0) state <= INIT_PRE;
                    else delay_count <= delay_count - 1;
                end
                INIT_PRE: begin
                    delay_count <= TRP_CYCLES - 1;
                    state <= INIT_RP;
                end
                INIT_RP: begin
                    if (delay_count == 0) state <= INIT_REF;
                    else delay_count <= delay_count - 1;
                end
                INIT_REF: begin
                    init_refreshes <= init_refreshes + 1'b1;
                    delay_count <= TRFC_CYCLES - 1;
                    state <= INIT_RFC;
                end
                INIT_RFC: begin
                    if (delay_count != 0) delay_count <= delay_count - 1;
                    else if (init_refreshes < 8) state <= INIT_REF;
                    else state <= INIT_MRS;
                end
                INIT_MRS: begin
                    delay_count <= TMRD_CYCLES - 1;
                    state <= INIT_MRD;
                end
                INIT_MRD: begin
                    if (delay_count != 0) delay_count <= delay_count - 1;
                    else begin
                        o_init_done <= 1'b1;
                        refresh_count <= 0;
                        state <= IDLE;
                    end
                end
                IDLE: begin
                    if (refresh_count >= REFRESH_CYCLES) state <= REFRESH_CMD;
                    else if (i_request) begin
                        address <= {i_addr[25:2], 2'b00};
                        write_data <= i_wdata;
                        byte_mask <= i_bmsk;
                        write_request <= i_wren;
                        high_half <= 1'b0;
                        state <= ACTIVATE;
                    end
                end
                ACTIVATE: begin
                    delay_count <= TRCD_CYCLES - 1;
                    state <= ACT_WAIT;
                end
                ACT_WAIT: begin
                    if (delay_count != 0) delay_count <= delay_count - 1;
                    else state <= write_request ? WRITE_CMD : READ_CMD;
                end
                READ_CMD: begin
                    delay_count <= CAS_LATENCY - 1;
                    state <= READ_WAIT;
                end
                READ_WAIT: begin
                    if (delay_count != 0) delay_count <= delay_count - 1;
                    else state <= READ_CAPTURE;
                end
                READ_CAPTURE: begin
                    // dq_sample was captured on the intervening falling edge.
                    if (high_half) begin
                        o_rdata[31:16] <= dq_sample;
                        state <= CLOSE_ROW;
                    end else begin
                        o_rdata[15:0] <= dq_sample;
                        high_half <= 1'b1;
                        state <= READ_CMD;
                    end
                end
                WRITE_CMD: begin
                    delay_count <= TWR_CYCLES - 1;
                    state <= WRITE_WAIT;
                end
                WRITE_WAIT: begin
                    if (delay_count != 0) delay_count <= delay_count - 1;
                    else if (!high_half) begin
                        high_half <= 1'b1;
                        state <= WRITE_CMD;
                    end else state <= CLOSE_ROW;
                end
                CLOSE_ROW: begin
                    delay_count <= TRP_CYCLES - 1;
                    state <= CLOSE_WAIT;
                end
                CLOSE_WAIT: begin
                    if (delay_count != 0) delay_count <= delay_count - 1;
                    else state <= COMPLETE;
                end
                COMPLETE: state <= IDLE; // Request accepted by CPU at this edge.
                REFRESH_CMD: begin
                    refresh_count <= 0;
                    delay_count <= TRFC_CYCLES - 1;
                    state <= REFRESH_WAIT;
                end
                REFRESH_WAIT: begin
                    if (delay_count != 0) delay_count <= delay_count - 1;
                    else state <= IDLE;
                end
                default: state <= POWERUP;
            endcase
        end
    end
endmodule
