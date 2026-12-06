// =============================================================================
// Module Name:   bru
// Project:       Milestone 4 - Pipelined MCU
// Description:   EX branch resolution with the Table 7 I/O and Table 8 opcodes.
// =============================================================================

`timescale 1ns / 1ps

module bru
    import rv32i_pkg::*;
#(
    parameter int unsigned INDEX_WIDTH = 6
)(
    // Execute Branch Operation
    input  logic [3:0]             i_bru_op,

    // Execute Operands (After Forwarding When Enabled)
    input  logic [31:0]            i_rs1_data,
    input  logic [31:0]            i_rs2_data,
    input  logic [31:0]            i_pc,
    input  logic [31:0]            i_alu_data,

    // Fetch Prediction Carried to Execute
    input  logic                   i_prd_hit,
    input  logic [31:0]            i_prd_pc,
    input  logic [1:0]             i_prd_count,
    input  logic [INDEX_WIDTH-1:0] i_prd_index,

    // Misprediction Recovery
    output logic                   o_mispredict,
    output logic [31:0]            o_redirect_pc,

    // Predictor Update
    output logic [31:0]            o_upd_pc,
    output logic [INDEX_WIDTH-1:0] o_upd_index,
    output logic [31:0]            o_upd_btb,
    output logic [1:0]             o_upd_bht,
    output logic                   o_upd_valid
);

    // =========================================================================
    // Branch Comparison
    // =========================================================================
    logic br_eq;
    logic br_lt;
    logic br_unsigned;
    logic is_control_flow;
    logic actual_taken;
    logic [31:0] pc4;
    logic [31:0] target_pc;
    logic [31:0] predicted_pc;

    assign br_unsigned = (i_bru_op == BRU_BLTU) | (i_bru_op == BRU_BGEU);
    branch_comp compare (
        .i_rs1_data (i_rs1_data),
        .i_rs2_data (i_rs2_data),
        .i_br_un    (br_unsigned),
        .o_br_eq    (br_eq),
        .o_br_lt    (br_lt)
    );

    // BRU_NONE represents ordinary instructions, bubbles and flushed slots.
    always_comb begin
        actual_taken   = 1'b0;
        is_control_flow = 1'b1;
        case (i_bru_op)
            BRU_BEQ:  actual_taken = br_eq;
            BRU_BNE:  actual_taken = ~br_eq;
            BRU_BLT:  actual_taken = br_lt;
            BRU_BGE:  actual_taken = ~br_lt;
            BRU_BLTU: actual_taken = br_lt;
            BRU_BGEU: actual_taken = ~br_lt;
            BRU_JAL:  actual_taken = 1'b1;
            BRU_JALR: actual_taken = 1'b1;
            default:  is_control_flow = 1'b0;
        endcase
    end

    // =========================================================================
    // Actual and Predicted Next PC
    // =========================================================================
    bit_adder fallthrough_increment (
        .i_a     (i_pc),
        .i_b     (32'd4),
        .i_carry (1'b0),
        .o_sum   (pc4),
        .o_carry ()
    );

    assign target_pc     = (i_bru_op == BRU_JALR)
        ? {i_alu_data[31:1], 1'b0} : i_alu_data;
    assign o_redirect_pc = actual_taken ? target_pc : pc4;
    // The fetch contract is PC+4 on a BTB miss (Table 7).
    assign predicted_pc  = i_prd_hit ? i_prd_pc : pc4;
    assign o_mispredict  = is_control_flow & (o_redirect_pc != predicted_pc);

    // =========================================================================
    // Predictor Update Metadata
    // =========================================================================
    // Conditional branches update even when not taken; jalr is not recorded.
    assign o_upd_valid = is_control_flow & (i_bru_op != BRU_JALR);
    assign o_upd_pc    = i_pc;
    assign o_upd_index = i_prd_index;
    assign o_upd_btb   = target_pc;

    // =========================================================================
    // Two-Bit Saturating Counter Update
    // =========================================================================
    // Explicit state transitions avoid restricted arithmetic operators.
    // Configurations 1-3 do not consume this output; it is ready for BHT/PHT.
    always_comb begin
        o_upd_bht = i_prd_count;
        if (o_upd_valid) begin
            case (i_prd_count)
                2'b00: o_upd_bht = actual_taken ? 2'b01 : 2'b00;
                2'b01: o_upd_bht = actual_taken ? 2'b10 : 2'b00;
                2'b10: o_upd_bht = actual_taken ? 2'b11 : 2'b01;
                2'b11: o_upd_bht = actual_taken ? 2'b11 : 2'b10;
                default: o_upd_bht = i_prd_count;
            endcase
        end
    end
endmodule: bru
