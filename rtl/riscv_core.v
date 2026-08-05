// ============================================================================
// Module : riscv_core
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: CPU 核心，集成 IF → ID → EX → MEM → WB 五级流水线、
//              流水线寄存器与冒险控制单元（前递/暂停/冲刷）。
//              哈佛结构：指令存储器在 IF 级，数据存储器在 MEM 级。
// ============================================================================

module riscv_core (
    input         clk,
    input         rst_n,                     // 同步复位，低有效
    // 调试输出
    output [31:0] debug_pc,                  // 当前 PC（IF 级）
    output        debug_wb_we,               // WB 写使能
    output [4:0]  debug_wb_rd,               // WB 写寄存器号
    output [31:0] debug_wb_wdata             // WB 写数据
);

    // ==========================================================================
    // IF 级
    // ==========================================================================
    wire [31:0] if_pc, if_inst, if_pc_plus4;

    // ==========================================================================
    // IF/ID 寄存器
    // ==========================================================================
    wire [31:0] ifid_pc, ifid_inst;

    // ==========================================================================
    // ID 级
    // ==========================================================================
    wire [31:0] id_rs1_data, id_rs2_data;    // 寄存器堆读出
    wire [31:0] id_rs1_out, id_rs2_out;      // 译码后透传
    wire [31:0] id_imm;
    wire [4:0]  id_rs1, id_rs2, id_rd;
    wire [2:0]  id_funct3;
    wire        id_reg_write, id_alu_src, id_alu_src1_pc, id_jalr;
    wire [3:0]  id_alu_ctrl;
    wire        id_mem_read, id_mem_write;
    wire [1:0]  id_mem_to_reg, id_mem_size;
    wire        id_mem_sign, id_branch, id_jump, id_jump_link;

    // ==========================================================================
    // ID/EX 寄存器
    // ==========================================================================
    wire [31:0] idex_pc, idex_rs1, idex_rs2, idex_imm;
    wire [4:0]  idex_rs1_addr, idex_rs2_addr, idex_rd;
    wire [2:0]  idex_funct3;
    wire        idex_reg_write, idex_alu_src, idex_alu_src1_pc, idex_jalr;
    wire [3:0]  idex_alu_ctrl;
    wire        idex_mem_read, idex_mem_write;
    wire [1:0]  idex_mem_to_reg, idex_mem_size;
    wire        idex_mem_sign, idex_branch, idex_jump, idex_jump_link;

    // ==========================================================================
    // EX 级
    // ==========================================================================
    wire [31:0] ex_alu_result, ex_pc_target, ex_rs2_out, ex_pc_out;
    wire [31:0] ex_src1_fwd, ex_src2_fwd;
    wire        ex_branch_taken;
    wire [4:0]  ex_rd_out;
    wire        ex_reg_write_out, ex_mem_read_out, ex_mem_write_out;
    wire [1:0]  ex_mem_to_reg_out, ex_mem_size_out;
    wire        ex_mem_sign_out, ex_jump_link_out;

    // ==========================================================================
    // EX/MEM 寄存器
    // ==========================================================================
    wire [31:0] exmem_pc, exmem_alu_result, exmem_rs2;
    wire [4:0]  exmem_rd;
    wire        exmem_reg_write, exmem_mem_read, exmem_mem_write;
    wire [1:0]  exmem_mem_to_reg, exmem_mem_size;
    wire        exmem_mem_sign, exmem_jump_link;

    // ==========================================================================
    // MEM 级
    // ==========================================================================
    wire [31:0] mem_rdata;
    wire [3:0]  dmem_be;
    wire [31:0] dmem_addr, dmem_wdata;

    // ==========================================================================
    // MEM/WB 寄存器
    // ==========================================================================
    wire [31:0] memwb_pc, memwb_alu_result, memwb_mem_rdata;
    wire [4:0]  memwb_rd;
    wire        memwb_reg_write;
    wire [1:0]  memwb_mem_to_reg, memwb_mem_size;
    wire        memwb_mem_sign, memwb_jump_link;

    // ==========================================================================
    // WB 级
    // ==========================================================================
    wire [31:0] wb_wdata;
    wire [4:0]  wb_rd;
    wire        wb_we;

    // ==========================================================================
    // 冒险控制
    // ==========================================================================
    wire [1:0] forward_a, forward_b;
    wire stall, flush_ifid, flush_idex;

    // ==========================================================================
    // IF 级：PC + 指令存储器
    // ==========================================================================
    if_stage u_if_stage (
        .clk       (clk),
        .rst_n     (rst_n),
        .stall     (stall),
        .flush     (ex_branch_taken),
        .pc_target (ex_pc_target),
        .pc        (if_pc),
        .inst      (if_inst),
        .pc_plus4  (if_pc_plus4)
    );

    // ==========================================================================
    // IF/ID 流水线寄存器
    // ==========================================================================
    if_id_reg u_if_id_reg (
        .clk     (clk),
        .rst_n   (rst_n),
        .stall   (stall),
        .flush   (flush_ifid),
        .pc_in   (if_pc),
        .inst_in (if_inst),
        .pc      (ifid_pc),
        .inst    (ifid_inst)
    );

    // ==========================================================================
    // 寄存器堆（异步读、同步写）
    // ==========================================================================
    regfile u_regfile (
        .clk    (clk),
        .we     (wb_we),
        .raddr1 (id_rs1),
        .raddr2 (id_rs2),
        .waddr  (wb_rd),
        .wdata  (wb_wdata),
        .rdata1 (id_rs1_data),
        .rdata2 (id_rs2_data)
    );

    // ==========================================================================
    // ID 级：译码 + 立即数生成
    // ==========================================================================
    id_stage u_id_stage (
        .inst        (ifid_inst),
        .rs1_data    (id_rs1_data),
        .rs2_data    (id_rs2_data),
        .rs1_out     (id_rs1_out),
        .rs2_out     (id_rs2_out),
        .imm         (id_imm),
        .rs1         (id_rs1),
        .rs2         (id_rs2),
        .rd          (id_rd),
        .funct3      (id_funct3),
        .reg_write   (id_reg_write),
        .alu_src     (id_alu_src),
        .alu_src1_pc (id_alu_src1_pc),
        .jalr        (id_jalr),
        .alu_ctrl    (id_alu_ctrl),
        .mem_read    (id_mem_read),
        .mem_write   (id_mem_write),
        .mem_to_reg  (id_mem_to_reg),
        .mem_size    (id_mem_size),
        .mem_sign    (id_mem_sign),
        .branch      (id_branch),
        .jump        (id_jump),
        .jump_link   (id_jump_link)
    );

    // ==========================================================================
    // ID/EX 流水线寄存器
    // ==========================================================================
    id_ex_reg u_id_ex_reg (
        .clk            (clk),
        .rst_n          (rst_n),
        .flush          (flush_idex),
        .pc_in          (ifid_pc),
        .rs1_in         (id_rs1_out),
        .rs2_in         (id_rs2_out),
        .imm_in         (id_imm),
        .rs1_addr_in    (id_rs1),
        .rs2_addr_in    (id_rs2),
        .rd_in          (id_rd),
        .funct3_in      (id_funct3),
        .reg_write_in   (id_reg_write),
        .alu_src_in     (id_alu_src),
        .alu_src1_pc_in (id_alu_src1_pc),
        .jalr_in        (id_jalr),
        .alu_ctrl_in    (id_alu_ctrl),
        .mem_read_in    (id_mem_read),
        .mem_write_in   (id_mem_write),
        .mem_to_reg_in  (id_mem_to_reg),
        .mem_size_in    (id_mem_size),
        .mem_sign_in    (id_mem_sign),
        .branch_in      (id_branch),
        .jump_in        (id_jump),
        .jump_link_in   (id_jump_link),
        .pc             (idex_pc),
        .rs1            (idex_rs1),
        .rs2            (idex_rs2),
        .imm            (idex_imm),
        .rs1_addr       (idex_rs1_addr),
        .rs2_addr       (idex_rs2_addr),
        .rd             (idex_rd),
        .funct3         (idex_funct3),
        .reg_write      (idex_reg_write),
        .alu_src        (idex_alu_src),
        .alu_src1_pc    (idex_alu_src1_pc),
        .jalr           (idex_jalr),
        .alu_ctrl       (idex_alu_ctrl),
        .mem_read       (idex_mem_read),
        .mem_write      (idex_mem_write),
        .mem_to_reg     (idex_mem_to_reg),
        .mem_size       (idex_mem_size),
        .mem_sign       (idex_mem_sign),
        .branch         (idex_branch),
        .jump           (idex_jump),
        .jump_link      (idex_jump_link)
    );

    // ==========================================================================
    // EX 级：前递选择 + ALU + 分支判定
    // ==========================================================================
    ex_stage u_ex_stage (
        .pc                (idex_pc),
        .rs1               (idex_rs1),
        .rs2               (idex_rs2),
        .imm               (idex_imm),
        .rd                (idex_rd),
        .funct3            (idex_funct3),
        .reg_write         (idex_reg_write),
        .alu_src           (idex_alu_src),
        .alu_src1_pc       (idex_alu_src1_pc),
        .jalr              (idex_jalr),
        .alu_ctrl          (idex_alu_ctrl),
        .mem_read          (idex_mem_read),
        .mem_write         (idex_mem_write),
        .mem_to_reg        (idex_mem_to_reg),
        .mem_size          (idex_mem_size),
        .mem_sign          (idex_mem_sign),
        .branch            (idex_branch),
        .jump              (idex_jump),
        .jump_link         (idex_jump_link),
        .forward_a         (forward_a),
        .forward_b         (forward_b),
        .ex_mem_alu_result (exmem_alu_result),
        .mem_wb_wdata      (wb_wdata),
        .alu_result        (ex_alu_result),
        .src1_fwd          (ex_src1_fwd),
        .src2_fwd          (ex_src2_fwd),
        .pc_target         (ex_pc_target),
        .branch_taken      (ex_branch_taken),
        .rs2_out           (ex_rs2_out),
        .rd_out            (ex_rd_out),
        .reg_write_out     (ex_reg_write_out),
        .mem_read_out      (ex_mem_read_out),
        .mem_write_out     (ex_mem_write_out),
        .mem_to_reg_out    (ex_mem_to_reg_out),
        .mem_size_out      (ex_mem_size_out),
        .mem_sign_out      (ex_mem_sign_out),
        .jump_link_out     (ex_jump_link_out),
        .pc_out            (ex_pc_out)
    );

    // ==========================================================================
    // EX/MEM 流水线寄存器
    // ==========================================================================
    ex_mem_reg u_ex_mem_reg (
        .clk           (clk),
        .rst_n         (rst_n),
        .pc_in         (ex_pc_out),
        .alu_result_in (ex_alu_result),
        .rs2_in        (ex_rs2_out),
        .rd_in         (ex_rd_out),
        .reg_write_in  (ex_reg_write_out),
        .mem_read_in   (ex_mem_read_out),
        .mem_write_in  (ex_mem_write_out),
        .mem_to_reg_in (ex_mem_to_reg_out),
        .mem_size_in   (ex_mem_size_out),
        .mem_sign_in   (ex_mem_sign_out),
        .jump_link_in  (ex_jump_link_out),
        .pc            (exmem_pc),
        .alu_result    (exmem_alu_result),
        .rs2           (exmem_rs2),
        .rd            (exmem_rd),
        .reg_write     (exmem_reg_write),
        .mem_read      (exmem_mem_read),
        .mem_write     (exmem_mem_write),
        .mem_to_reg    (exmem_mem_to_reg),
        .mem_size      (exmem_mem_size),
        .mem_sign      (exmem_mem_sign),
        .jump_link     (exmem_jump_link)
    );

    // ==========================================================================
    // MEM 级：访存（字节选通 + 数据存储器）
    // ==========================================================================
    mem_stage u_mem_stage (
        .clk        (clk),
        .alu_result (exmem_alu_result),
        .rs2_data   (exmem_rs2),
        .mem_write  (exmem_mem_write),
        .mem_size   (exmem_mem_size),
        .mem_rdata  (mem_rdata),
        .dmem_be    (dmem_be),
        .dmem_addr  (dmem_addr),
        .dmem_wdata (dmem_wdata)
    );

    // ==========================================================================
    // MEM/WB 流水线寄存器
    // ==========================================================================
    mem_wb_reg u_mem_wb_reg (
        .clk           (clk),
        .rst_n         (rst_n),
        .pc_in         (exmem_pc),
        .alu_result_in (exmem_alu_result),
        .mem_rdata_in  (mem_rdata),
        .rd_in         (exmem_rd),
        .reg_write_in  (exmem_reg_write),
        .mem_to_reg_in (exmem_mem_to_reg),
        .mem_size_in   (exmem_mem_size),
        .mem_sign_in   (exmem_mem_sign),
        .jump_link_in  (exmem_jump_link),
        .pc            (memwb_pc),
        .alu_result    (memwb_alu_result),
        .mem_rdata     (memwb_mem_rdata),
        .rd            (memwb_rd),
        .reg_write     (memwb_reg_write),
        .mem_to_reg    (memwb_mem_to_reg),
        .mem_size      (memwb_mem_size),
        .mem_sign      (memwb_mem_sign),
        .jump_link     (memwb_jump_link)
    );

    // ==========================================================================
    // WB 级：写回数据选择
    // ==========================================================================
    wb_stage u_wb_stage (
        .pc         (memwb_pc),
        .alu_result (memwb_alu_result),
        .mem_rdata  (memwb_mem_rdata),
        .rd         (memwb_rd),
        .reg_write  (memwb_reg_write),
        .mem_to_reg (memwb_mem_to_reg),
        .mem_size   (memwb_mem_size),
        .mem_sign   (memwb_mem_sign),
        .jump_link  (memwb_jump_link),
        .wb_data    (wb_wdata),
        .wb_rd      (wb_rd),
        .wb_we      (wb_we)
    );

    // ==========================================================================
    // 冒险控制单元
    // ==========================================================================
    hazard_unit u_hazard_unit (
        .idex_rs1        (idex_rs1_addr),
        .idex_rs2        (idex_rs2_addr),
        .idex_rd         (idex_rd),
        .idex_mem_read   (idex_mem_read),
        .ifid_rs1        (id_rs1),
        .ifid_rs2        (id_rs2),
        .exmem_reg_write (exmem_reg_write),
        .exmem_mem_read  (exmem_mem_read),
        .exmem_rd        (exmem_rd),
        .memwb_reg_write (memwb_reg_write),
        .memwb_rd        (memwb_rd),
        .branch_taken    (ex_branch_taken),
        .forward_a       (forward_a),
        .forward_b       (forward_b),
        .stall           (stall),
        .flush_ifid      (flush_ifid),
        .flush_idex      (flush_idex)
    );

    // ==========================================================================
    // 调试输出
    // ==========================================================================
    assign debug_pc       = if_pc;
    assign debug_wb_we    = wb_we;
    assign debug_wb_rd    = wb_rd;
    assign debug_wb_wdata = wb_wdata;

endmodule
