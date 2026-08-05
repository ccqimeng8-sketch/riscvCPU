// ============================================================================
// Module : ex_stage
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: EX 级（执行）：前递选择 + ALU 运算 + 分支/跳转判定与目标计算。
//              - 前递选择：src1/src2 三选一（寄存器堆 / EX/MEM / MEM/WB）
//              - ALU 源：src1 可选取 pc（AUIPC/JAL），src2 可选取 imm
//              - 跳转目标：JALR = (rs1+imm)&~1；JAL/分支 = pc+imm
//              - 分支判定：按 funct3 比较前递后的 src1/src2
// ============================================================================

module ex_stage (
    // ID/EX 输入
    input  [31:0] pc,
    input  [31:0] rs1,
    input  [31:0] rs2,
    input  [31:0] imm,
    input  [4:0]  rd,
    input  [2:0]  funct3,
    input         reg_write,
    input         alu_src,
    input         alu_src1_pc,
    input         jalr,
    input  [3:0]  alu_ctrl,
    input         mem_read,
    input         mem_write,
    input  [1:0]  mem_to_reg,
    input  [1:0]  mem_size,
    input         mem_sign,
    input         branch,
    input         jump,
    input         jump_link,
    // 前递输入
    input  [1:0]  forward_a,
    input  [1:0]  forward_b,
    input  [31:0] ex_mem_alu_result,      // EX/MEM 转发数据
    input  [31:0] mem_wb_wdata,           // MEM/WB 转发数据
    // 输出
    output [31:0] alu_result,             // ALU 结果（兼作访存地址）
    output [31:0] src1_fwd,               // 前递后的源 1（分支/JALR 判定用）
    output [31:0] src2_fwd,               // 前递后的源 2
    output [31:0] pc_target,              // 跳转目标
    output        branch_taken,           // 分支/跳转是否成立
    output [31:0] rs2_out,                // 转发后的 rs2（存储数据）
    output [4:0]  rd_out,
    output        reg_write_out,
    output        mem_read_out,
    output        mem_write_out,
    output [1:0]  mem_to_reg_out,
    output [1:0]  mem_size_out,
    output        mem_sign_out,
    output        jump_link_out,
    output [31:0] pc_out
);

    wire [31:0] alu_src1, alu_src2;

    // ---------------- 前递选择 ----------------
    // 2'b10: EX/MEM 结果旁路；2'b01: MEM/WB 结果旁路；默认: 寄存器堆数据
    assign src1_fwd = (forward_a == 2'b10) ? ex_mem_alu_result :
                      (forward_a == 2'b01) ? mem_wb_wdata    : rs1;
    assign src2_fwd = (forward_b == 2'b10) ? ex_mem_alu_result :
                      (forward_b == 2'b01) ? mem_wb_wdata    : rs2;

    // ---------------- ALU 源选择 ----------------
    assign alu_src1 = alu_src1_pc ? pc : src1_fwd;
    assign alu_src2 = alu_src      ? imm : src2_fwd;

    alu u_alu (
        .alu_src1  (alu_src1),
        .alu_src2  (alu_src2),
        .alu_ctrl  (alu_ctrl),
        .alu_result(alu_result)
    );

    // ---------------- 跳转目标 ----------------
    // JALR: (rs1 + imm) & ~1；JAL/AUIPC/分支: pc + imm
    assign pc_target = jalr ? ((src1_fwd + imm) & 32'hFFFFFFFE) : (pc + imm);

    // ---------------- 分支判定 ----------------
    reg branch_taken_reg;
    always @(*) begin
        branch_taken_reg = 1'b0;
        if (branch) begin
            case (funct3)
                3'b000: branch_taken_reg = (src1_fwd == src2_fwd);            // BEQ
                3'b001: branch_taken_reg = (src1_fwd != src2_fwd);            // BNE
                3'b100: branch_taken_reg = ($signed(src1_fwd) <  $signed(src2_fwd));  // BLT
                3'b101: branch_taken_reg = ($signed(src1_fwd) >= $signed(src2_fwd));  // BGE
                3'b110: branch_taken_reg = (src1_fwd <  src2_fwd);            // BLTU
                3'b111: branch_taken_reg = (src1_fwd >= src2_fwd);            // BGEU
                default: branch_taken_reg = 1'b0;
            endcase
        end
        if (jump)
            branch_taken_reg = 1'b1;                                          // JAL/JALR 必跳
    end
    assign branch_taken = branch_taken_reg;

    // ---------------- 透传 ----------------
    assign rs2_out         = src2_fwd;        // 存储数据使用前递后的 rs2
    assign rd_out          = rd;
    assign reg_write_out   = reg_write;
    assign mem_read_out    = mem_read;
    assign mem_write_out   = mem_write;
    assign mem_to_reg_out  = mem_to_reg;
    assign mem_size_out    = mem_size;
    assign mem_sign_out    = mem_sign;
    assign jump_link_out   = jump_link;
    assign pc_out          = pc;

endmodule
