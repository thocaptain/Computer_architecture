// =============================================================================
// Module Name:   rv32i_tournament
// Project:       Milestone 4 - Pipelined MCU
// Description:   Forwarding RV32I pipeline with adaptive bimodal/G-share selection.
// =============================================================================

`timescale 1ns / 1ps

// Adapted from 00_src/rv32i_tournament.sv and tournament.sv (PRED_NONE).
// Learn conditional branches and jal in EX; jalr is not recorded in the BTB.
module rv32i_tournament
    import rv32i_pkg::*;
#(
    parameter bit SUPPORT_WAIT = 1'b0,
    parameter logic [31:0] RESET_PC = 32'h8000_0000,
    parameter int unsigned BTB_INDEX_WIDTH = 6,
    parameter int unsigned PHT_INDEX_WIDTH = 7,
    parameter int unsigned LOCAL_INDEX_WIDTH = 7
)(
    // Clock & Reset
    input  logic        i_clk,
    input  logic        i_rstn,
    input  logic        i_mem_wait, // Used only when SUPPORT_WAIT=1.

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

    wire cpu_enable = !SUPPORT_WAIT || !i_mem_wait;

    // =========================================================================
    // Pipeline and Decode Signals
    // =========================================================================
    IF_ID_DReg_s if_id;
    ID_EX_DReg_s id_ex;
    ID_EX_CReg_s ex_ctrl;
    logic        fetch_valid;
    logic        id_valid;
    logic [31:0] fetch_pc;
    logic [31:0] fetch_pc4;
    logic [31:0] rs1_data;
    logic [31:0] rs2_data;
    logic [31:0] imm;
    logic [4:0]  rs1;
    logic [4:0]  rs2;
    logic [4:0]  rd;
    logic        decoded_valid;
    logic        reg_wen;
    logic        is_br;
    logic        is_jp;
    logic        br_un;
    logic        st_mem;
    logic        mem_request;
    logic        uses_rs1;
    logic        uses_rs2;
    logic        stall;
    logic        redirect;
    logic        flush_if_id;
    logic        flush_id_ex;
    logic        ex_uses_rs1;
    logic        ex_uses_rs2;
    logic [31:0] ex_rs1_data;
    logic [31:0] ex_rs2_data;
    logic [31:0] mem_forward_value;
    EXFwdSel_e   rs1_forward_sel;
    EXFwdSel_e   rs2_forward_sel;
    BRUOp_e      bru_op;
    BRUOp_e      ex_bru_op;
    ImmSel_e     imm_sel;
    ASel_e       a_sel;
    BSel_e       b_sel;
    ALUSel_e     alu_sel;
    WBSel_e      wb_sel;

    // =========================================================================
    // Memory and Write-Back Pipeline Types
    // =========================================================================
    typedef struct packed {
        logic        valid;
        logic        reg_wen;
        logic        load;
        logic        store;
        logic        branch;
        logic        mispred;
        WBSel_e      wb_sel;
        logic [31:0] pc4;
        logic [31:0] result;
        logic [31:0] store_data;
        logic [4:0]  rd;
        logic [2:0]  funct3;
    } mem_stage_t;

    typedef struct packed {
        logic        valid;
        logic        reg_wen;
        logic        branch;
        logic        mispred;
        WBSel_e      wb_sel;
        logic [31:0] pc4;
        logic [31:0] result;
        logic [4:0]  rd;
        logic [2:0]  funct3;
        logic [1:0]  offset;
    } wb_stage_t;

    // =========================================================================
    // Memory, Execute and Write-Back Signals
    // =========================================================================
    mem_stage_t  mem;
    wb_stage_t   wb;
    logic [31:0] operand_a;
    logic [31:0] operand_b;
    logic [31:0] alu_result;
    logic [31:0] ex_pc4;
    logic        bru_branch;
    logic [31:0] target_pc;
    logic [31:0] wb_value;
    logic [31:0] load_value;
    logic        id_pred_hit;
    logic        ex_pred_hit;
    logic [PHT_INDEX_WIDTH-1:0] id_pred_index;
    logic [PHT_INDEX_WIDTH-1:0] ex_pred_index;
    logic [1:0]  id_pred_count;
    logic [1:0]  ex_pred_count;
    logic [1:0]  predictor_count;
    logic [1:0]  predictor_update_count;
    logic [PHT_INDEX_WIDTH-1:0] predictor_index;
    logic [PHT_INDEX_WIDTH-1:0] predictor_update_index;
    logic [1:0]  predictor_local_count;
    logic [LOCAL_INDEX_WIDTH-1:0] predictor_local_index;
    logic        predictor_global_taken;
    logic        predictor_local_taken;
    logic [1:0]  id_local_count;
    logic [1:0]  ex_local_count;
    logic [LOCAL_INDEX_WIDTH-1:0] id_local_index;
    logic [LOCAL_INDEX_WIDTH-1:0] ex_local_index;
    logic        id_global_taken;
    logic        ex_global_taken;
    logic        id_local_taken;
    logic        ex_local_taken;
    logic        predictor_taken;
    logic        predictor_hit;
    logic        predictor_update;
    logic [31:0] predictor_target;
    logic [31:0] fetch_predicted_pc;
    logic [31:0] id_predicted_pc;
    logic [31:0] ex_predicted_pc;
    logic [31:0] actual_next_pc;
    logic [31:0] predictor_update_pc;

    // =========================================================================
    // Instruction Fetch and Next PC
    // =========================================================================
    bit_adder fetch_increment (
        .i_a     (fetch_pc),
        .i_b     (32'd4),
        .i_carry (1'b0),
        .o_sum   (fetch_pc4),
        .o_carry ()
    );

    // Next-PC addressing aligns synchronous instruction data with fetch_pc.
    assign fetch_predicted_pc = predictor_taken ? predictor_target : fetch_pc4;
    assign o_imem_addr = redirect ? actual_next_pc :
        (fetch_valid ? fetch_predicted_pc : RESET_PC);
    assign o_imem_rden = i_rstn & cpu_enable & ~stall;

    always_ff @(posedge i_clk or negedge i_rstn) begin
        if (!i_rstn) begin
            fetch_pc        <= RESET_PC;
            fetch_valid     <= 1'b0;
            if_id           <= '0;
            id_valid        <= 1'b0;
            id_predicted_pc <= '0;
            id_pred_hit     <= 1'b0;
            id_pred_index   <= '0;
            id_pred_count   <= 2'b01;
            id_local_count  <= 2'b01;
            id_local_index  <= '0;
            id_global_taken <= 1'b0;
            id_local_taken  <= 1'b0;
        end else if (!cpu_enable) begin
            // Hold the complete pipeline during an external memory transaction.
        end else if (!stall) begin
            fetch_pc    <= o_imem_addr;
            fetch_valid <= 1'b1;
            if (flush_if_id) begin
                if_id           <= '0;
                id_valid        <= 1'b0;
                id_predicted_pc <= '0;
                id_pred_hit     <= 1'b0;
                id_pred_index   <= '0;
                id_pred_count   <= 2'b01;
                id_local_count  <= 2'b01;
                id_local_index  <= '0;
                id_global_taken <= 1'b0;
                id_local_taken  <= 1'b0;
            end else begin
                if_id.pc        <= fetch_pc;
                if_id.inst      <= i_imem_rdata;
                id_valid        <= fetch_valid;
                id_predicted_pc <= fetch_predicted_pc;
                id_pred_hit     <= predictor_hit;
                id_pred_index   <= predictor_index;
                id_pred_count   <= predictor_count;
                id_local_count  <= predictor_local_count;
                id_local_index  <= predictor_local_index;
                id_global_taken <= predictor_global_taken;
                id_local_taken  <= predictor_local_taken;
            end
        end
    end

    // =========================================================================
    // Instruction Decode
    // =========================================================================
    control decode (
        .i_inst     (if_id.inst),
        .o_imm_sel  (imm_sel),
        .o_reg_wen  (reg_wen),
        .o_is_br    (is_br),
        .o_is_jp    (is_jp),
        .o_br_un    (br_un),
        .o_b_sel    (b_sel),
        .o_a_sel    (a_sel),
        .o_alu_sel  (alu_sel),
        .o_st_mem   (st_mem),
        .o_wb_sel   (wb_sel),
        .o_bru_op   (bru_op),
        .o_insn_vld (decoded_valid),
        .lsu_VALID  (mem_request)
    );

    assign rs1      = if_id.inst[19:15];
    assign rs2      = if_id.inst[24:20];
    assign rd       = if_id.inst[11:7];
    assign uses_rs1 = (a_sel == A_REG) | is_br;
    assign uses_rs2 = (b_sel == B_REG) | is_br | st_mem;

    // =========================================================================
    // Register File
    // =========================================================================
    regfile #(
        .BYPASS (1)
    ) registers (
        .i_clk      (i_clk),
        .i_rst_n    (i_rstn),
        .i_rs1_addr (rs1),
        .i_rs2_addr (rs2),
        .i_rd_addr  (wb.rd),
        .i_rd_wen   (i_rstn & cpu_enable & wb.valid & wb.reg_wen),
        .i_rd_data  (wb_value),
        .o_rs1_data (rs1_data),
        .o_rs2_data (rs2_data)
    );

    // =========================================================================
    // Load-Use Hazard Detection and Forwarding Selection
    // =========================================================================
    assign ex_uses_rs1 = ex_ctrl.is_inst_vld &
        ((ex_ctrl.a_sel == A_REG) | ex_ctrl.is_br_inst);
    assign ex_uses_rs2 = ex_ctrl.is_inst_vld &
        ((ex_ctrl.b_sel == B_REG) | ex_ctrl.is_br_inst | ex_ctrl.st_mem);

    forwarding_ctrl hazards (
        .i_id_valid    (id_valid & decoded_valid),
        .i_id_uses_rs1 (uses_rs1),
        .i_id_uses_rs2 (uses_rs2),
        .i_id_rs1      (rs1),
        .i_id_rs2      (rs2),
        .i_ex_load     (ex_ctrl.is_inst_vld & ex_ctrl.lsu_VALID & ~ex_ctrl.st_mem),
        .i_ex_rd       (id_ex.rd_addr),
        .i_ex_uses_rs1 (ex_uses_rs1),
        .i_ex_uses_rs2 (ex_uses_rs2),
        .i_ex_rs1      (id_ex.rs1_addr),
        .i_ex_rs2      (id_ex.rs2_addr),
        .i_mem_write   (mem.valid & mem.reg_wen),
        .i_mem_load    (mem.load),
        .i_mem_rd      (mem.rd),
        .i_wb_write    (wb.valid & wb.reg_wen),
        .i_wb_rd       (wb.rd),
        .i_redirect    (redirect),
        .o_stall       (stall),
        .o_if_id_flush (flush_if_id),
        .o_id_ex_flush (flush_id_ex),
        .o_rs1_sel     (rs1_forward_sel),
        .o_rs2_sel     (rs2_forward_sel)
    );

    // =========================================================================
    // Immediate Generation
    // =========================================================================
    always_comb begin
        case (imm_sel)
            IMM_I: imm = {{20{if_id.inst[31]}}, if_id.inst[31:20]};
            IMM_S: imm = {{20{if_id.inst[31]}}, if_id.inst[31:25], if_id.inst[11:7]};
            IMM_B: imm = {{19{if_id.inst[31]}}, if_id.inst[31], if_id.inst[7],
                if_id.inst[30:25], if_id.inst[11:8], 1'b0};
            IMM_U: imm = {if_id.inst[31:12], 12'b0};
            IMM_J: imm = {{11{if_id.inst[31]}}, if_id.inst[31], if_id.inst[19:12],
                if_id.inst[20], if_id.inst[30:21], 1'b0};
            default: imm = '0;
        endcase
    end

    // =========================================================================
    // ID/EX Pipeline Register
    // =========================================================================
    always_ff @(posedge i_clk or negedge i_rstn) begin
        if (!i_rstn) begin
            id_ex           <= '0;
            ex_ctrl         <= '0;
            ex_predicted_pc <= '0;
            ex_pred_hit     <= 1'b0;
            ex_pred_index   <= '0;
            ex_pred_count   <= 2'b01;
            ex_local_count  <= 2'b01;
            ex_local_index  <= '0;
            ex_global_taken <= 1'b0;
            ex_local_taken  <= 1'b0;
        end else if (!cpu_enable) begin
            // Hold the complete pipeline during an external memory transaction.
        end else if (flush_id_ex) begin
            // Synchronous bubbles, never use asynchronous reset for flush.
            id_ex           <= '0;
            ex_ctrl         <= '0;
            ex_predicted_pc <= '0;
            ex_pred_hit     <= 1'b0;
            ex_pred_index   <= '0;
            ex_pred_count   <= 2'b01;
            ex_local_count  <= 2'b01;
            ex_local_index  <= '0;
            ex_global_taken <= 1'b0;
            ex_local_taken  <= 1'b0;
        end else begin
            ex_predicted_pc     <= id_predicted_pc;
            ex_pred_hit         <= id_pred_hit;
            ex_pred_index       <= id_pred_index;
            ex_pred_count       <= id_pred_count;
            ex_local_count      <= id_local_count;
            ex_local_index      <= id_local_index;
            ex_global_taken     <= id_global_taken;
            ex_local_taken      <= id_local_taken;
            id_ex.pc            <= if_id.pc;
            id_ex.inst          <= if_id.inst;
            id_ex.rs1_data      <= rs1_data;
            id_ex.rs2_data      <= rs2_data;
            id_ex.rs1_addr      <= rs1;
            id_ex.rs2_addr      <= rs2;
            id_ex.rd_addr       <= rd;
            id_ex.imm           <= imm;
            ex_ctrl             <= '0;
            ex_ctrl.is_inst_vld <= id_valid & decoded_valid;
            ex_ctrl.bru_op      <= bru_op;
            ex_ctrl.reg_wen     <= reg_wen;
            ex_ctrl.lsu_VALID   <= mem_request;
            ex_ctrl.is_br_inst  <= is_br;
            ex_ctrl.is_jp_inst  <= is_jp;
            ex_ctrl.st_mem      <= st_mem;
            ex_ctrl.br_un       <= br_un;
            ex_ctrl.a_sel       <= a_sel;
            ex_ctrl.b_sel       <= b_sel;
            ex_ctrl.alu_sel     <= alu_sel;
            ex_ctrl.wb_sel      <= wb_sel;
        end
    end

    // =========================================================================
    // Execute Forwarding
    // =========================================================================
    // Forward the value to be written, not the branch/jump target address.
    // Load data is available only in WB and must never forward from MEM.
    assign mem_forward_value = (mem.wb_sel == WB_PC) ? mem.pc4 : mem.result;
    always_comb begin
        case (rs1_forward_sel)
            EX_FWD_EX_MEM: ex_rs1_data = mem_forward_value;
            EX_FWD_MEM_WB: ex_rs1_data = wb_value;
            default:       ex_rs1_data = id_ex.rs1_data;
        endcase
        case (rs2_forward_sel)
            EX_FWD_EX_MEM: ex_rs2_data = mem_forward_value;
            EX_FWD_MEM_WB: ex_rs2_data = wb_value;
            default:       ex_rs2_data = id_ex.rs2_data;
        endcase
    end

    // =========================================================================
    // Execute Operands
    // =========================================================================
    always_comb begin
        case (ex_ctrl.a_sel)
            A_REG: operand_a = ex_rs1_data;
            A_PC: operand_a = id_ex.pc;
            default: operand_a = '0;
        endcase
        operand_b    = (ex_ctrl.b_sel == B_IMM) ? id_ex.imm : ex_rs2_data;
    end

    // =========================================================================
    // ALU
    // =========================================================================
    alu execute (
        .i_operand_a (operand_a),
        .i_operand_b (operand_b),
        .i_alu_op    (ex_ctrl.alu_sel),
        .o_alu_res   (alu_result)
    );

    // =========================================================================
    // Shared Branch Resolution Unit (EX)
    // =========================================================================
    // Map invalid pipeline slots to Table 8's no-operation code.
    assign ex_bru_op = ex_ctrl.is_inst_vld ? ex_ctrl.bru_op : BRU_NONE;
    assign bru_branch = (ex_bru_op != BRU_NONE);

    // The link address is datapath state, outside the Table 7 BRU interface.
    bit_adder link_increment (
        .i_a     (id_ex.pc),
        .i_b     (32'd4),
        .i_carry (1'b0),
        .o_sum   (ex_pc4),
        .o_carry ()
    );

    bru #(
        .INDEX_WIDTH (PHT_INDEX_WIDTH)
    ) branch_unit (
        .i_bru_op      (ex_bru_op),
        .i_rs1_data    (ex_rs1_data),
        .i_rs2_data    (ex_rs2_data),
        .i_pc          (id_ex.pc),
        .i_alu_data    (alu_result),
        .i_prd_hit     (ex_pred_hit),
        .i_prd_pc      (ex_predicted_pc),
        .i_prd_count   (ex_pred_count),
        .i_prd_index   (ex_pred_index),
        .o_mispredict  (redirect),
        .o_redirect_pc (actual_next_pc),
        .o_upd_pc      (predictor_update_pc),
        .o_upd_index   (predictor_update_index),
        .o_upd_btb     (target_pc),
        .o_upd_bht     (predictor_update_count),
        .o_upd_valid   (predictor_update)
    );

    // =========================================================================
    // Tournament Branch Predictor
    // =========================================================================
    tournament_branch_predictor #(
        .BTB_INDEX_WIDTH (BTB_INDEX_WIDTH),
        .PHT_INDEX_WIDTH (PHT_INDEX_WIDTH),
        .LOCAL_INDEX_WIDTH (LOCAL_INDEX_WIDTH)
    ) predictor (
        .i_clk                 (i_clk),
        .i_rstn                (i_rstn),
        .i_pc                  (fetch_pc),
        .o_hit                 (predictor_hit),
        .o_taken               (predictor_taken),
        .o_target              (predictor_target),
        .o_count               (predictor_count),
        .o_index               (predictor_index),
        .i_update              (predictor_update & cpu_enable),
        .i_update_pc           (predictor_update_pc),
        .i_update_target       (target_pc),
        .i_update_index        (predictor_update_index),
        .i_update_count        (predictor_update_count),
        .i_update_old_count    (ex_pred_count),
        .i_update_conditional  (ex_ctrl.is_inst_vld & ex_ctrl.is_br_inst),
        .o_local_count         (predictor_local_count),
        .o_local_index         (predictor_local_index),
        .o_global_taken        (predictor_global_taken),
        .o_local_taken         (predictor_local_taken),
        .o_chooser_count       (),
        .i_update_hit          (ex_pred_hit),
        .i_update_local_index  (ex_local_index),
        .i_update_local_count  (ex_local_count),
        .i_update_global_taken (ex_global_taken),
        .i_update_local_taken  (ex_local_taken)
    );

    // =========================================================================
    // EX/MEM Pipeline Register
    // =========================================================================
    always_ff @(posedge i_clk or negedge i_rstn) begin
        if (!i_rstn) begin
            mem <= '0;
        end else if (!cpu_enable) begin
            // Hold the complete pipeline during an external memory transaction.
        end else begin
            mem.valid      <= ex_ctrl.is_inst_vld;
            mem.reg_wen    <= ex_ctrl.reg_wen;
            mem.load       <= ex_ctrl.lsu_VALID & ~ex_ctrl.st_mem;
            mem.store      <= ex_ctrl.st_mem;
            mem.branch     <= bru_branch;
            mem.mispred    <= redirect;
            mem.wb_sel     <= ex_ctrl.wb_sel;
            mem.pc4        <= ex_pc4;
            mem.result     <= alu_result;
            mem.store_data <= ex_rs2_data;
            mem.rd         <= id_ex.rd_addr;
            mem.funct3     <= id_ex.inst[14:12];
        end
    end

    // =========================================================================
    // Memory Request and Store Formatting
    // =========================================================================
    assign o_dmem_addr = mem.result;
    assign o_dmem_rden = i_rstn & mem.valid & mem.load;
    assign o_dmem_wren = i_rstn & mem.valid & mem.store;
    lsu_dat_handler store_format (
        .i_funct3   (mem.funct3),
        .i_lsb_addr (mem.result[1:0]),
        .i_st_data  (mem.store_data),
        .o_st_data  (o_dmem_wdata),
        .o_st_strb  (o_dmem_bmsk),
        .i_ld_data  (32'b0),
        .o_ld_data  ()
    );

    // =========================================================================
    // MEM/WB Pipeline Register
    // =========================================================================
    always_ff @(posedge i_clk or negedge i_rstn) begin
        if (!i_rstn) begin
            wb <= '0;
        end else if (!cpu_enable) begin
            // Hold the complete pipeline during an external memory transaction.
        end else begin
            wb.valid   <= mem.valid;
            wb.reg_wen <= mem.reg_wen;
            wb.branch  <= mem.branch;
            wb.mispred <= mem.mispred;
            wb.wb_sel  <= mem.wb_sel;
            wb.pc4     <= mem.pc4;
            wb.result  <= mem.result;
            wb.rd      <= mem.rd;
            wb.funct3  <= mem.funct3;
            wb.offset  <= mem.result[1:0];
        end
    end

    // =========================================================================
    // Load Formatting and Write-Back
    // =========================================================================
    // The bus response and WB metadata arrive after the SAME edge. Format
    // loads here, not in MEM and not through another data register.
    lsu_dat_handler load_format (
        .i_funct3   (wb.funct3),
        .i_lsb_addr (wb.offset),
        .i_st_data  (32'b0),
        .o_st_data  (),
        .o_st_strb  (),
        .i_ld_data  (i_dmem_rdata),
        .o_ld_data  (load_value)
    );

    always_comb begin
        case (wb.wb_sel)
            WB_PC: wb_value = wb.pc4;
            WB_MEM: wb_value = load_value;
            default: wb_value = wb.result;
        endcase
    end

    // =========================================================================
    // Retirement Debug Outputs
    // =========================================================================
    assign o_db_valid   = i_rstn & cpu_enable & wb.valid;
    assign o_db_branch  = o_db_valid & wb.branch;
    assign o_db_mispred = o_db_branch & wb.mispred;
endmodule: rv32i_tournament
