// ============================================================================
// Module : riscv_core
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: CPU 核心，2-way in-order superscalar。
//              集成 IF → ID(×2) → EX(×2) → MEM(×2) → WB(×2) 五级流水线、
//              流水线寄存器（双份字段）与冒险控制单元（4 源前递/暂停/冲刷）。
//              哈佛结构：64-bit 指令存储器 + True Dual-Port 数据存储器。
// ============================================================================

module riscv_core (
    input         clk,
    input         rst_n,                     // 同步复位，低有效
    // 调试输出
    output [31:0] debug_pc,                  // 当前 PC（IF 级）
    output        debug_wb_we_0,             // WB pipe0 写使能
    output [4:0]  debug_wb_rd_0,             // WB pipe0 写寄存器号
    output [31:0] debug_wb_wdata_0,          // WB pipe0 写数据
    output        debug_wb_we_1,             // WB pipe1 写使能
    output [4:0]  debug_wb_rd_1,             // WB pipe1 写寄存器号
    output [31:0] debug_wb_wdata_1           // WB pipe1 写数据
);

    // ==========================================================================
    // IF 级
    // ==========================================================================
    wire [31:0] if_pc, if_pc_plus4, if_pc_plus8;
    wire [63:0] if_inst_data;
    wire if_pair_valid;                     // IF 级组合配对检查（决定 PC 增量）

    // ==========================================================================
    // IF/ID 寄存器
    // ==========================================================================
    wire [31:0] ifid_pc, ifid_inst0, ifid_inst1, ifid_pc_plus4, ifid_pc_plus8;

    // ==========================================================================
    // ID 级 —— inst0 译码
    // ==========================================================================
    wire [31:0] id_rs1_data_0, id_rs2_data_0;
    wire [31:0] id_rs1_out_0, id_rs2_out_0;
    wire [31:0] id_imm_0;
    wire [4:0]  id_rs1_0, id_rs2_0, id_rd_0;
    wire [2:0]  id_funct3_0;
    wire        id_reg_write_0, id_alu_src_0, id_alu_src1_pc_0, id_jalr_0;
    wire [3:0]  id_alu_ctrl_0;
    wire        id_mem_read_0, id_mem_write_0;
    wire [1:0]  id_mem_to_reg_0, id_mem_size_0;
    wire        id_mem_sign_0, id_branch_0, id_jump_0, id_jump_link_0;

    // ==========================================================================
    // ID 级 —— inst1 译码
    // ==========================================================================
    wire [31:0] id_rs1_data_1, id_rs2_data_1;
    wire [31:0] id_rs1_out_1, id_rs2_out_1;
    wire [31:0] id_imm_1;
    wire [4:0]  id_rs1_1, id_rs2_1, id_rd_1;
    wire [2:0]  id_funct3_1;
    wire        id_reg_write_1, id_alu_src_1, id_alu_src1_pc_1, id_jalr_1;
    wire [3:0]  id_alu_ctrl_1;
    wire        id_mem_read_1, id_mem_write_1;
    wire [1:0]  id_mem_to_reg_1, id_mem_size_1;
    wire        id_mem_sign_1, id_branch_1, id_jump_1, id_jump_link_1;

    // ==========================================================================
    // 指令配对
    // ==========================================================================
    wire id_pair_valid;

    // ==========================================================================
    // ID/EX 寄存器
    // ==========================================================================
    wire        idex_pair_valid;
    // inst0
    wire [31:0] idex_pc_0, idex_rs1_0, idex_rs2_0, idex_imm_0;
    wire [4:0]  idex_rs1_addr_0, idex_rs2_addr_0, idex_rd_0;
    wire [2:0]  idex_funct3_0;
    wire        idex_reg_write_0, idex_alu_src_0, idex_alu_src1_pc_0, idex_jalr_0;
    wire [3:0]  idex_alu_ctrl_0;
    wire        idex_mem_read_0, idex_mem_write_0;
    wire [1:0]  idex_mem_to_reg_0, idex_mem_size_0;
    wire        idex_mem_sign_0, idex_branch_0, idex_jump_0, idex_jump_link_0;
    // inst1
    wire [31:0] idex_pc_1, idex_rs1_1, idex_rs2_1, idex_imm_1;
    wire [4:0]  idex_rs1_addr_1, idex_rs2_addr_1, idex_rd_1;
    wire [2:0]  idex_funct3_1;
    wire        idex_reg_write_1, idex_alu_src_1, idex_alu_src1_pc_1, idex_jalr_1;
    wire [3:0]  idex_alu_ctrl_1;
    wire        idex_mem_read_1, idex_mem_write_1;
    wire [1:0]  idex_mem_to_reg_1, idex_mem_size_1;
    wire        idex_mem_sign_1, idex_branch_1, idex_jump_1, idex_jump_link_1;

    // ==========================================================================
    // EX 级
    // ==========================================================================
    wire [31:0] ex_alu_result_0, ex_src1_fwd_0, ex_src2_fwd_0;
    wire [31:0] ex_rs2_out_0, ex_pc_out_0;
    wire [4:0]  ex_rd_out_0;
    wire        ex_reg_write_out_0, ex_mem_read_out_0, ex_mem_write_out_0;
    wire [1:0]  ex_mem_to_reg_out_0, ex_mem_size_out_0;
    wire        ex_mem_sign_out_0, ex_jump_link_out_0;
    wire [31:0] ex_alu_result_1, ex_src1_fwd_1, ex_src2_fwd_1;
    wire [31:0] ex_rs2_out_1, ex_pc_out_1;
    wire [4:0]  ex_rd_out_1;
    wire        ex_reg_write_out_1, ex_mem_read_out_1, ex_mem_write_out_1;
    wire [1:0]  ex_mem_to_reg_out_1, ex_mem_size_out_1;
    wire        ex_mem_sign_out_1, ex_jump_link_out_1;
    wire        ex_pair_valid;
    wire [31:0] ex_pc_target;
    wire        ex_branch_taken;

    // ==========================================================================
    // EX/MEM 寄存器
    // ==========================================================================
    wire        exmem_pair_valid;
    wire [31:0] exmem_pc_0, exmem_alu_result_0, exmem_rs2_0;
    wire [4:0]  exmem_rd_0;
    wire        exmem_reg_write_0, exmem_mem_read_0, exmem_mem_write_0;
    wire [1:0]  exmem_mem_to_reg_0, exmem_mem_size_0;
    wire        exmem_mem_sign_0, exmem_jump_link_0;
    wire [31:0] exmem_pc_1, exmem_alu_result_1, exmem_rs2_1;
    wire [4:0]  exmem_rd_1;
    wire        exmem_reg_write_1, exmem_mem_read_1, exmem_mem_write_1;
    wire [1:0]  exmem_mem_to_reg_1, exmem_mem_size_1;
    wire        exmem_mem_sign_1, exmem_jump_link_1;

    // ==========================================================================
    // MEM 级
    // ==========================================================================
    wire [31:0] mem_rdata_0, mem_rdata_1;
    wire [3:0]  dmem_be_0, dmem_be_1;
    wire [31:0] dmem_addr_0, dmem_addr_1;
    wire [31:0] dmem_wdata_0, dmem_wdata_1;

    // ==========================================================================
    // MEM/WB 寄存器
    // ==========================================================================
    wire        memwb_pair_valid;
    wire [31:0] memwb_pc_0, memwb_alu_result_0, memwb_mem_rdata_0;
    wire [4:0]  memwb_rd_0;
    wire        memwb_reg_write_0;
    wire [1:0]  memwb_mem_to_reg_0, memwb_mem_size_0;
    wire        memwb_mem_sign_0, memwb_jump_link_0;
    wire [31:0] memwb_pc_1, memwb_alu_result_1, memwb_mem_rdata_1;
    wire [4:0]  memwb_rd_1;
    wire        memwb_reg_write_1;
    wire [1:0]  memwb_mem_to_reg_1, memwb_mem_size_1;
    wire        memwb_mem_sign_1, memwb_jump_link_1;

    // ==========================================================================
    // WB 级
    // ==========================================================================
    wire [31:0] wb_wdata_0, wb_wdata_1;
    wire [4:0]  wb_rd_0, wb_rd_1;
    wire        wb_we_0, wb_we_1;

    // ==========================================================================
    // 冒险控制
    // ==========================================================================
    wire [2:0] forward_a0, forward_b0;
    wire [2:0] forward_a1, forward_b1;
    wire stall, flush_ifid, flush_idex;

    // ==========================================================================
    // IF 级：PC + 64-bit 指令存储器
    // ==========================================================================
    if_stage u_if_stage (
        .clk        (clk),
        .rst_n      (rst_n),
        .stall      (stall),
        .flush      (ex_branch_taken),
        .pair_valid (if_pair_valid),          // IF 级组合配对结果，非滞后一拍
        .pc_target  (ex_pc_target),
        .pc         (if_pc),
        .inst_data  (if_inst_data),
        .pc_plus4   (if_pc_plus4),
        .pc_plus8   (if_pc_plus8)
    );

    // ==========================================================================
    // IF 级组合配对检查：用当前取指数据直接判定 PC 增量（+8 / +4）
    // 与 ID 级 issue_logic 的译码规则严格一致（纯组合函数）
    // ==========================================================================
    if_pair_check u_if_pair_check (
        .inst_data  (if_inst_data),
        .pair_valid (if_pair_valid)
    );

    // ==========================================================================
    // IF/ID 流水线寄存器
    // ==========================================================================
    if_id_reg u_if_id_reg (
        .clk          (clk),
        .rst_n        (rst_n),
        .stall        (stall),
        .flush        (flush_ifid),
        .pc_in        (if_pc),
        .inst_data_in (if_inst_data),
        .pc_plus4_in  (if_pc_plus4),
        .pc_plus8_in  (if_pc_plus8),
        .pc           (ifid_pc),
        .inst0        (ifid_inst0),
        .inst1        (ifid_inst1),
        .pc_plus4     (ifid_pc_plus4),
        .pc_plus8     (ifid_pc_plus8)
    );

    // ==========================================================================
    // 寄存器堆（4R2W）
    // ==========================================================================
    regfile u_regfile (
        .clk      (clk),
        // 读口 —— inst0
        .raddr1_0 (id_rs1_0),
        .rdata1_0 (id_rs1_data_0),
        .raddr2_0 (id_rs2_0),
        .rdata2_0 (id_rs2_data_0),
        // 读口 —— inst1
        .raddr1_1 (id_rs1_1),
        .rdata1_1 (id_rs1_data_1),
        .raddr2_1 (id_rs2_1),
        .rdata2_1 (id_rs2_data_1),
        // 写口 0 —— inst0 写回
        .we0      (wb_we_0),
        .waddr0   (wb_rd_0),
        .wdata0   (wb_wdata_0),
        // 写口 1 —— inst1 写回
        .we1      (wb_we_1),
        .waddr1   (wb_rd_1),
        .wdata1   (wb_wdata_1)
    );

    // ==========================================================================
    // ID 级：inst0 译码
    // ==========================================================================
    id_stage u_id_stage0 (
        .inst        (ifid_inst0),
        .rs1_data    (id_rs1_data_0),
        .rs2_data    (id_rs2_data_0),
        .rs1_out     (id_rs1_out_0),
        .rs2_out     (id_rs2_out_0),
        .imm         (id_imm_0),
        .rs1         (id_rs1_0),
        .rs2         (id_rs2_0),
        .rd          (id_rd_0),
        .funct3      (id_funct3_0),
        .reg_write   (id_reg_write_0),
        .alu_src     (id_alu_src_0),
        .alu_src1_pc (id_alu_src1_pc_0),
        .jalr        (id_jalr_0),
        .alu_ctrl    (id_alu_ctrl_0),
        .mem_read    (id_mem_read_0),
        .mem_write   (id_mem_write_0),
        .mem_to_reg  (id_mem_to_reg_0),
        .mem_size    (id_mem_size_0),
        .mem_sign    (id_mem_sign_0),
        .branch      (id_branch_0),
        .jump        (id_jump_0),
        .jump_link   (id_jump_link_0)
    );

    // ==========================================================================
    // ID 级：inst1 译码
    // ==========================================================================
    id_stage u_id_stage1 (
        .inst        (ifid_inst1),
        .rs1_data    (id_rs1_data_1),
        .rs2_data    (id_rs2_data_1),
        .rs1_out     (id_rs1_out_1),
        .rs2_out     (id_rs2_out_1),
        .imm         (id_imm_1),
        .rs1         (id_rs1_1),
        .rs2         (id_rs2_1),
        .rd          (id_rd_1),
        .funct3      (id_funct3_1),
        .reg_write   (id_reg_write_1),
        .alu_src     (id_alu_src_1),
        .alu_src1_pc (id_alu_src1_pc_1),
        .jalr        (id_jalr_1),
        .alu_ctrl    (id_alu_ctrl_1),
        .mem_read    (id_mem_read_1),
        .mem_write   (id_mem_write_1),
        .mem_to_reg  (id_mem_to_reg_1),
        .mem_size    (id_mem_size_1),
        .mem_sign    (id_mem_sign_1),
        .branch      (id_branch_1),
        .jump        (id_jump_1),
        .jump_link   (id_jump_link_1)
    );

    // ==========================================================================
    // 指令配对检查
    // ==========================================================================
    issue_logic u_issue_logic (
        .reg_write_0 (id_reg_write_0),
        .rd_0        (id_rd_0),
        .branch_0    (id_branch_0),
        .jump_0      (id_jump_0),
        .jalr_0      (id_jalr_0),
        .reg_write_1 (id_reg_write_1),
        .rd_1        (id_rd_1),
        .rs1_1       (id_rs1_1),
        .rs2_1       (id_rs2_1),
        .branch_1    (id_branch_1),
        .jump_1      (id_jump_1),
        .jalr_1      (id_jalr_1),
        .pair_valid  (id_pair_valid)
    );

    // ==========================================================================
    // ID/EX 流水线寄存器
    // ==========================================================================
    id_ex_reg u_id_ex_reg (
        .clk              (clk),
        .rst_n            (rst_n),
        .flush            (flush_idex),
        .pair_valid_in    (id_pair_valid),
        // inst0
        .pc_in_0          (ifid_pc),
        .rs1_in_0         (id_rs1_out_0),
        .rs2_in_0         (id_rs2_out_0),
        .imm_in_0         (id_imm_0),
        .rs1_addr_in_0    (id_rs1_0),
        .rs2_addr_in_0    (id_rs2_0),
        .rd_in_0          (id_rd_0),
        .funct3_in_0      (id_funct3_0),
        .reg_write_in_0   (id_reg_write_0),
        .alu_src_in_0     (id_alu_src_0),
        .alu_src1_pc_in_0 (id_alu_src1_pc_0),
        .jalr_in_0        (id_jalr_0),
        .alu_ctrl_in_0    (id_alu_ctrl_0),
        .mem_read_in_0    (id_mem_read_0),
        .mem_write_in_0   (id_mem_write_0),
        .mem_to_reg_in_0  (id_mem_to_reg_0),
        .mem_size_in_0    (id_mem_size_0),
        .mem_sign_in_0    (id_mem_sign_0),
        .branch_in_0      (id_branch_0),
        .jump_in_0        (id_jump_0),
        .jump_link_in_0   (id_jump_link_0),
        // inst1
        .pc_in_1          (ifid_pc_plus4),
        .rs1_in_1         (id_rs1_out_1),
        .rs2_in_1         (id_rs2_out_1),
        .imm_in_1         (id_imm_1),
        .rs1_addr_in_1    (id_rs1_1),
        .rs2_addr_in_1    (id_rs2_1),
        .rd_in_1          (id_rd_1),
        .funct3_in_1      (id_funct3_1),
        .reg_write_in_1   (id_reg_write_1),
        .alu_src_in_1     (id_alu_src_1),
        .alu_src1_pc_in_1 (id_alu_src1_pc_1),
        .jalr_in_1        (id_jalr_1),
        .alu_ctrl_in_1    (id_alu_ctrl_1),
        .mem_read_in_1    (id_mem_read_1),
        .mem_write_in_1   (id_mem_write_1),
        .mem_to_reg_in_1  (id_mem_to_reg_1),
        .mem_size_in_1    (id_mem_size_1),
        .mem_sign_in_1    (id_mem_sign_1),
        .branch_in_1      (id_branch_1),
        .jump_in_1        (id_jump_1),
        .jump_link_in_1   (id_jump_link_1),
        // 输出
        .pair_valid       (idex_pair_valid),
        .pc_0             (idex_pc_0),
        .rs1_0            (idex_rs1_0),
        .rs2_0            (idex_rs2_0),
        .imm_0            (idex_imm_0),
        .rs1_addr_0       (idex_rs1_addr_0),
        .rs2_addr_0       (idex_rs2_addr_0),
        .rd_0             (idex_rd_0),
        .funct3_0         (idex_funct3_0),
        .reg_write_0      (idex_reg_write_0),
        .alu_src_0        (idex_alu_src_0),
        .alu_src1_pc_0    (idex_alu_src1_pc_0),
        .jalr_0           (idex_jalr_0),
        .alu_ctrl_0       (idex_alu_ctrl_0),
        .mem_read_0       (idex_mem_read_0),
        .mem_write_0      (idex_mem_write_0),
        .mem_to_reg_0     (idex_mem_to_reg_0),
        .mem_size_0       (idex_mem_size_0),
        .mem_sign_0       (idex_mem_sign_0),
        .branch_0         (idex_branch_0),
        .jump_0           (idex_jump_0),
        .jump_link_0      (idex_jump_link_0),
        .pc_1             (idex_pc_1),
        .rs1_1            (idex_rs1_1),
        .rs2_1            (idex_rs2_1),
        .imm_1            (idex_imm_1),
        .rs1_addr_1       (idex_rs1_addr_1),
        .rs2_addr_1       (idex_rs2_addr_1),
        .rd_1             (idex_rd_1),
        .funct3_1         (idex_funct3_1),
        .reg_write_1      (idex_reg_write_1),
        .alu_src_1        (idex_alu_src_1),
        .alu_src1_pc_1    (idex_alu_src1_pc_1),
        .jalr_1           (idex_jalr_1),
        .alu_ctrl_1       (idex_alu_ctrl_1),
        .mem_read_1       (idex_mem_read_1),
        .mem_write_1      (idex_mem_write_1),
        .mem_to_reg_1     (idex_mem_to_reg_1),
        .mem_size_1       (idex_mem_size_1),
        .mem_sign_1       (idex_mem_sign_1),
        .branch_1         (idex_branch_1),
        .jump_1           (idex_jump_1),
        .jump_link_1      (idex_jump_link_1)
    );

    // ==========================================================================
    // EX 级：双 ALU + 4 源前递 + 分支判定
    // ==========================================================================
    ex_stage u_ex_stage (
        // Pipe 0
        .pc_0            (idex_pc_0),
        .rs1_0           (idex_rs1_0),
        .rs2_0           (idex_rs2_0),
        .imm_0           (idex_imm_0),
        .rd_0            (idex_rd_0),
        .funct3_0        (idex_funct3_0),
        .reg_write_0     (idex_reg_write_0),
        .alu_src_0       (idex_alu_src_0),
        .alu_src1_pc_0   (idex_alu_src1_pc_0),
        .jalr_0          (idex_jalr_0),
        .alu_ctrl_0      (idex_alu_ctrl_0),
        .mem_read_0      (idex_mem_read_0),
        .mem_write_0     (idex_mem_write_0),
        .mem_to_reg_0    (idex_mem_to_reg_0),
        .mem_size_0      (idex_mem_size_0),
        .mem_sign_0      (idex_mem_sign_0),
        .branch_0        (idex_branch_0),
        .jump_0          (idex_jump_0),
        .jump_link_0     (idex_jump_link_0),
        // Pipe 1
        .pc_1            (idex_pc_1),
        .rs1_1           (idex_rs1_1),
        .rs2_1           (idex_rs2_1),
        .imm_1           (idex_imm_1),
        .rd_1            (idex_rd_1),
        .funct3_1        (idex_funct3_1),
        .reg_write_1     (idex_reg_write_1),
        .alu_src_1       (idex_alu_src_1),
        .alu_src1_pc_1   (idex_alu_src1_pc_1),
        .jalr_1          (idex_jalr_1),
        .alu_ctrl_1      (idex_alu_ctrl_1),
        .mem_read_1      (idex_mem_read_1),
        .mem_write_1     (idex_mem_write_1),
        .mem_to_reg_1    (idex_mem_to_reg_1),
        .mem_size_1      (idex_mem_size_1),
        .mem_sign_1      (idex_mem_sign_1),
        .branch_1        (idex_branch_1),
        .jump_1          (idex_jump_1),
        .jump_link_1     (idex_jump_link_1),
        .pair_valid      (idex_pair_valid),
        // 前递
        .forward_a0      (forward_a0),
        .forward_b0      (forward_b0),
        .forward_a1      (forward_a1),
        .forward_b1      (forward_b1),
        .ex_mem_alu_result_0 (exmem_alu_result_0),
        .ex_mem_alu_result_1 (exmem_alu_result_1),
        .mem_wb_wdata_0  (wb_wdata_0),
        .mem_wb_wdata_1  (wb_wdata_1),
        // 输出
        .alu_result_0    (ex_alu_result_0),
        .src1_fwd_0      (ex_src1_fwd_0),
        .src2_fwd_0      (ex_src2_fwd_0),
        .pc_target       (ex_pc_target),
        .branch_taken    (ex_branch_taken),
        .rs2_out_0       (ex_rs2_out_0),
        .rd_out_0        (ex_rd_out_0),
        .reg_write_out_0 (ex_reg_write_out_0),
        .mem_read_out_0  (ex_mem_read_out_0),
        .mem_write_out_0 (ex_mem_write_out_0),
        .mem_to_reg_out_0(ex_mem_to_reg_out_0),
        .mem_size_out_0  (ex_mem_size_out_0),
        .mem_sign_out_0  (ex_mem_sign_out_0),
        .jump_link_out_0 (ex_jump_link_out_0),
        .pc_out_0        (ex_pc_out_0),
        .alu_result_1    (ex_alu_result_1),
        .src1_fwd_1      (ex_src1_fwd_1),
        .src2_fwd_1      (ex_src2_fwd_1),
        .rs2_out_1       (ex_rs2_out_1),
        .rd_out_1        (ex_rd_out_1),
        .reg_write_out_1 (ex_reg_write_out_1),
        .mem_read_out_1  (ex_mem_read_out_1),
        .mem_write_out_1 (ex_mem_write_out_1),
        .mem_to_reg_out_1(ex_mem_to_reg_out_1),
        .mem_size_out_1  (ex_mem_size_out_1),
        .mem_sign_out_1  (ex_mem_sign_out_1),
        .jump_link_out_1 (ex_jump_link_out_1),
        .pc_out_1        (ex_pc_out_1),
        .pair_valid_out  (ex_pair_valid)
    );

    // ==========================================================================
    // EX/MEM 流水线寄存器
    // ==========================================================================
    ex_mem_reg u_ex_mem_reg (
        .clk             (clk),
        .rst_n           (rst_n),
        .pair_valid_in   (ex_pair_valid),
        // Pipe 0
        .pc_in_0         (ex_pc_out_0),
        .alu_result_in_0 (ex_alu_result_0),
        .rs2_in_0        (ex_rs2_out_0),
        .rd_in_0         (ex_rd_out_0),
        .reg_write_in_0  (ex_reg_write_out_0),
        .mem_read_in_0   (ex_mem_read_out_0),
        .mem_write_in_0  (ex_mem_write_out_0),
        .mem_to_reg_in_0 (ex_mem_to_reg_out_0),
        .mem_size_in_0   (ex_mem_size_out_0),
        .mem_sign_in_0   (ex_mem_sign_out_0),
        .jump_link_in_0  (ex_jump_link_out_0),
        // Pipe 1
        .pc_in_1         (ex_pc_out_1),
        .alu_result_in_1 (ex_alu_result_1),
        .rs2_in_1        (ex_rs2_out_1),
        .rd_in_1         (ex_rd_out_1),
        .reg_write_in_1  (ex_reg_write_out_1),
        .mem_read_in_1   (ex_mem_read_out_1),
        .mem_write_in_1  (ex_mem_write_out_1),
        .mem_to_reg_in_1 (ex_mem_to_reg_out_1),
        .mem_size_in_1   (ex_mem_size_out_1),
        .mem_sign_in_1   (ex_mem_sign_out_1),
        .jump_link_in_1  (ex_jump_link_out_1),
        // 输出
        .pair_valid      (exmem_pair_valid),
        .pc_0            (exmem_pc_0),
        .alu_result_0    (exmem_alu_result_0),
        .rs2_0           (exmem_rs2_0),
        .rd_0            (exmem_rd_0),
        .reg_write_0     (exmem_reg_write_0),
        .mem_read_0      (exmem_mem_read_0),
        .mem_write_0     (exmem_mem_write_0),
        .mem_to_reg_0    (exmem_mem_to_reg_0),
        .mem_size_0      (exmem_mem_size_0),
        .mem_sign_0      (exmem_mem_sign_0),
        .jump_link_0     (exmem_jump_link_0),
        .pc_1            (exmem_pc_1),
        .alu_result_1    (exmem_alu_result_1),
        .rs2_1           (exmem_rs2_1),
        .rd_1            (exmem_rd_1),
        .reg_write_1     (exmem_reg_write_1),
        .mem_read_1      (exmem_mem_read_1),
        .mem_write_1     (exmem_mem_write_1),
        .mem_to_reg_1    (exmem_mem_to_reg_1),
        .mem_size_1      (exmem_mem_size_1),
        .mem_sign_1      (exmem_mem_sign_1),
        .jump_link_1     (exmem_jump_link_1)
    );

    // ==========================================================================
    // MEM 级：双端口访存
    // ==========================================================================
    mem_stage u_mem_stage (
        .clk          (clk),
        .alu_result_0 (exmem_alu_result_0),
        .rs2_data_0   (exmem_rs2_0),
        .mem_write_0  (exmem_mem_write_0),
        .mem_read_0   (exmem_mem_read_0),
        .mem_size_0   (exmem_mem_size_0),
        .alu_result_1 (exmem_alu_result_1),
        .rs2_data_1   (exmem_rs2_1),
        .mem_write_1  (exmem_mem_write_1),
        .mem_read_1   (exmem_mem_read_1),
        .mem_size_1   (exmem_mem_size_1),
        .pair_valid   (exmem_pair_valid),
        .mem_rdata_0  (mem_rdata_0),
        .mem_rdata_1  (mem_rdata_1),
        .dmem_be_0    (dmem_be_0),
        .dmem_addr_0  (dmem_addr_0),
        .dmem_wdata_0 (dmem_wdata_0),
        .dmem_be_1    (dmem_be_1),
        .dmem_addr_1  (dmem_addr_1),
        .dmem_wdata_1 (dmem_wdata_1)
    );

    // ==========================================================================
    // MEM/WB 流水线寄存器
    // ==========================================================================
    mem_wb_reg u_mem_wb_reg (
        .clk             (clk),
        .rst_n           (rst_n),
        .pair_valid_in   (exmem_pair_valid),
        // Pipe 0
        .pc_in_0         (exmem_pc_0),
        .alu_result_in_0 (exmem_alu_result_0),
        .mem_rdata_in_0  (mem_rdata_0),
        .rd_in_0         (exmem_rd_0),
        .reg_write_in_0  (exmem_reg_write_0),
        .mem_to_reg_in_0 (exmem_mem_to_reg_0),
        .mem_size_in_0   (exmem_mem_size_0),
        .mem_sign_in_0   (exmem_mem_sign_0),
        .jump_link_in_0  (exmem_jump_link_0),
        // Pipe 1
        .pc_in_1         (exmem_pc_1),
        .alu_result_in_1 (exmem_alu_result_1),
        .mem_rdata_in_1  (mem_rdata_1),
        .rd_in_1         (exmem_rd_1),
        .reg_write_in_1  (exmem_reg_write_1),
        .mem_to_reg_in_1 (exmem_mem_to_reg_1),
        .mem_size_in_1   (exmem_mem_size_1),
        .mem_sign_in_1   (exmem_mem_sign_1),
        .jump_link_in_1  (exmem_jump_link_1),
        // 输出
        .pair_valid      (memwb_pair_valid),
        .pc_0            (memwb_pc_0),
        .alu_result_0    (memwb_alu_result_0),
        .mem_rdata_0     (memwb_mem_rdata_0),
        .rd_0            (memwb_rd_0),
        .reg_write_0     (memwb_reg_write_0),
        .mem_to_reg_0    (memwb_mem_to_reg_0),
        .mem_size_0      (memwb_mem_size_0),
        .mem_sign_0      (memwb_mem_sign_0),
        .jump_link_0     (memwb_jump_link_0),
        .pc_1            (memwb_pc_1),
        .alu_result_1    (memwb_alu_result_1),
        .mem_rdata_1     (memwb_mem_rdata_1),
        .rd_1            (memwb_rd_1),
        .reg_write_1     (memwb_reg_write_1),
        .mem_to_reg_1    (memwb_mem_to_reg_1),
        .mem_size_1      (memwb_mem_size_1),
        .mem_sign_1      (memwb_mem_sign_1),
        .jump_link_1     (memwb_jump_link_1)
    );

    // ==========================================================================
    // WB 级：双写回
    // ==========================================================================
    wb_stage u_wb_stage (
        .pc_0         (memwb_pc_0),
        .alu_result_0 (memwb_alu_result_0),
        .mem_rdata_0  (memwb_mem_rdata_0),
        .rd_0         (memwb_rd_0),
        .reg_write_0  (memwb_reg_write_0),
        .mem_to_reg_0 (memwb_mem_to_reg_0),
        .mem_size_0   (memwb_mem_size_0),
        .mem_sign_0   (memwb_mem_sign_0),
        .jump_link_0  (memwb_jump_link_0),
        .pc_1         (memwb_pc_1),
        .alu_result_1 (memwb_alu_result_1),
        .mem_rdata_1  (memwb_mem_rdata_1),
        .rd_1         (memwb_rd_1),
        .reg_write_1  (memwb_reg_write_1),
        .mem_to_reg_1 (memwb_mem_to_reg_1),
        .mem_size_1   (memwb_mem_size_1),
        .mem_sign_1   (memwb_mem_sign_1),
        .jump_link_1  (memwb_jump_link_1),
        .pair_valid   (memwb_pair_valid),
        .wb_data_0    (wb_wdata_0),
        .wb_data_1    (wb_wdata_1),
        .wb_rd_0      (wb_rd_0),
        .wb_rd_1      (wb_rd_1),
        .wb_we_0      (wb_we_0),
        .wb_we_1      (wb_we_1)
    );

    // ==========================================================================
    // 冒险控制单元
    // ==========================================================================
    hazard_unit u_hazard_unit (
        // ID/EX 级
        .idex_rs1_0      (idex_rs1_addr_0),
        .idex_rs2_0      (idex_rs2_addr_0),
        .idex_rd_0       (idex_rd_0),
        .idex_mem_read_0 (idex_mem_read_0),
        .idex_rs1_1      (idex_rs1_addr_1),
        .idex_rs2_1      (idex_rs2_addr_1),
        .idex_rd_1       (idex_rd_1),
        .idex_mem_read_1 (idex_mem_read_1),
        // IF/ID 级
        .ifid_rs1_0      (id_rs1_0),
        .ifid_rs2_0      (id_rs2_0),
        .ifid_rs1_1      (id_rs1_1),
        .ifid_rs2_1      (id_rs2_1),
        // EX/MEM 级
        .exmem_reg_write_0 (exmem_reg_write_0),
        .exmem_mem_read_0  (exmem_mem_read_0),
        .exmem_rd_0        (exmem_rd_0),
        .exmem_reg_write_1 (exmem_reg_write_1),
        .exmem_mem_read_1  (exmem_mem_read_1),
        .exmem_rd_1        (exmem_rd_1),
        // MEM/WB 级
        .memwb_reg_write_0 (memwb_reg_write_0),
        .memwb_rd_0        (memwb_rd_0),
        .memwb_reg_write_1 (memwb_reg_write_1),
        .memwb_rd_1        (memwb_rd_1),
        // 分支
        .branch_taken      (ex_branch_taken),
        // 输出
        .forward_a0  (forward_a0),
        .forward_b0  (forward_b0),
        .forward_a1  (forward_a1),
        .forward_b1  (forward_b1),
        .stall       (stall),
        .flush_ifid  (flush_ifid),
        .flush_idex  (flush_idex)
    );

    // ==========================================================================
    // 调试输出
    // ==========================================================================
    assign debug_pc        = if_pc;
    assign debug_wb_we_0   = wb_we_0;
    assign debug_wb_rd_0   = wb_rd_0;
    assign debug_wb_wdata_0 = wb_wdata_0;
    assign debug_wb_we_1   = wb_we_1;
    assign debug_wb_rd_1   = wb_rd_1;
    assign debug_wb_wdata_1 = wb_wdata_1;

endmodule
