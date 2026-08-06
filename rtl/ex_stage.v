// ============================================================================
// Module : ex_stage
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: EX 级（执行）：双 ALU + 4 源前递 + 分支判定。
//              - Pipe0：ALU0 + 分支/跳转判定与目标计算（仅 pipe0 处理控制转移）
//              - Pipe1：ALU1（纯运算，无分支）
//              - 前递：每操作数 5 选 1（regfile + 4 个前递源）
//                3'b000: regfile
//                3'b001: MEM/WB_0    3'b010: MEM/WB_1
//                3'b011: EX/MEM_0    3'b100: EX/MEM_1
// ============================================================================

module ex_stage (
    // ---- Pipe 0 输入 ----
    input  [31:0] pc_0, rs1_0, rs2_0, imm_0,
    input  [4:0]  rd_0,
    input  [2:0]  funct3_0,
    input         reg_write_0, alu_src_0, alu_src1_pc_0, jalr_0,
    input  [3:0]  alu_ctrl_0,
    input         mem_read_0, mem_write_0,
    input  [1:0]  mem_to_reg_0, mem_size_0,
    input         mem_sign_0, branch_0, jump_0, jump_link_0,
    // ---- Pipe 1 输入 ----
    input  [31:0] pc_1, rs1_1, rs2_1, imm_1,
    input  [4:0]  rd_1,
    input  [2:0]  funct3_1,
    input         reg_write_1, alu_src_1, alu_src1_pc_1, jalr_1,
    input  [3:0]  alu_ctrl_1,
    input         mem_read_1, mem_write_1,
    input  [1:0]  mem_to_reg_1, mem_size_1,
    input         mem_sign_1, branch_1, jump_1, jump_link_1,
    input         pair_valid,
    // ---- 前递控制（3-bit） ----
    input  [2:0]  forward_a0, forward_b0,
    input  [2:0]  forward_a1, forward_b1,
    // ---- 前递数据（4 源） ----
    input  [31:0] ex_mem_alu_result_0, ex_mem_alu_result_1,
    input  [31:0] mem_wb_wdata_0, mem_wb_wdata_1,
    // ---- 输出 ----
    // Pipe 0
    output [31:0] alu_result_0, src1_fwd_0, src2_fwd_0,
    output [31:0] pc_target,
    output        branch_taken,
    output [31:0] rs2_out_0,
    output [4:0]  rd_out_0,
    output        reg_write_out_0, mem_read_out_0, mem_write_out_0,
    output [1:0]  mem_to_reg_out_0, mem_size_out_0,
    output        mem_sign_out_0, jump_link_out_0,
    output [31:0] pc_out_0,
    // Pipe 1
    output [31:0] alu_result_1, src1_fwd_1, src2_fwd_1,
    output [31:0] rs2_out_1,
    output [4:0]  rd_out_1,
    output        reg_write_out_1, mem_read_out_1, mem_write_out_1,
    output [1:0]  mem_to_reg_out_1, mem_size_out_1,
    output        mem_sign_out_1, jump_link_out_1,
    output [31:0] pc_out_1,
    output        pair_valid_out
);

    // ======================================================================
    // 前递多路选择函数（5 选 1）
    // ======================================================================
    function [31:0] fwd_mux;
        input [2:0]  sel;
        input [31:0] rf_data;
        begin
            case (sel)
                3'b001:  fwd_mux = mem_wb_wdata_0;         // MEM/WB_0
                3'b010:  fwd_mux = mem_wb_wdata_1;         // MEM/WB_1
                3'b011:  fwd_mux = ex_mem_alu_result_0;    // EX/MEM_0
                3'b100:  fwd_mux = ex_mem_alu_result_1;    // EX/MEM_1
                default: fwd_mux = rf_data;                // regfile
            endcase
        end
    endfunction

    wire [31:0] alu_src1_0, alu_src2_0;
    wire [31:0] alu_src1_1, alu_src2_1;

    // ======================================================================
    // Pipe 0：前递 + ALU 源选择
    // ======================================================================
    assign src1_fwd_0 = fwd_mux(forward_a0, rs1_0);
    assign src2_fwd_0 = fwd_mux(forward_b0, rs2_0);

    assign alu_src1_0 = alu_src1_pc_0 ? pc_0 : src1_fwd_0;
    assign alu_src2_0 = alu_src_0      ? imm_0 : src2_fwd_0;

    alu u_alu0 (
        .alu_src1  (alu_src1_0),
        .alu_src2  (alu_src2_0),
        .alu_ctrl  (alu_ctrl_0),
        .alu_result(alu_result_0)
    );

    // ======================================================================
    // Pipe 1：前递 + ALU 源选择
    // ======================================================================
    assign src1_fwd_1 = fwd_mux(forward_a1, rs1_1);
    assign src2_fwd_1 = fwd_mux(forward_b1, rs2_1);

    assign alu_src1_1 = alu_src1_pc_1 ? pc_1 : src1_fwd_1;
    assign alu_src2_1 = alu_src_1      ? imm_1 : src2_fwd_1;

    alu u_alu1 (
        .alu_src1  (alu_src1_1),
        .alu_src2  (alu_src2_1),
        .alu_ctrl  (alu_ctrl_1),
        .alu_result(alu_result_1)
    );

    // ======================================================================
    // Pipe 0：跳转目标与分支判定（仅 pipe0）
    // ======================================================================
    assign pc_target = jalr_0 ? ((src1_fwd_0 + imm_0) & 32'hFFFFFFFE) : (pc_0 + imm_0);

    reg branch_taken_reg;
    always @(*) begin
        branch_taken_reg = 1'b0;
        if (branch_0) begin
            case (funct3_0)
                3'b000: branch_taken_reg = (src1_fwd_0 == src2_fwd_0);
                3'b001: branch_taken_reg = (src1_fwd_0 != src2_fwd_0);
                3'b100: branch_taken_reg = ($signed(src1_fwd_0) <  $signed(src2_fwd_0));
                3'b101: branch_taken_reg = ($signed(src1_fwd_0) >= $signed(src2_fwd_0));
                3'b110: branch_taken_reg = (src1_fwd_0 <  src2_fwd_0);
                3'b111: branch_taken_reg = (src1_fwd_0 >= src2_fwd_0);
                default: branch_taken_reg = 1'b0;
            endcase
        end
        if (jump_0)
            branch_taken_reg = 1'b1;
    end
    assign branch_taken = branch_taken_reg;

    // ======================================================================
    // 透传 Pipe 0
    // ======================================================================
    assign rs2_out_0        = src2_fwd_0;
    assign rd_out_0         = rd_0;
    assign reg_write_out_0  = reg_write_0;
    assign mem_read_out_0   = mem_read_0;
    assign mem_write_out_0  = mem_write_0;
    assign mem_to_reg_out_0 = mem_to_reg_0;
    assign mem_size_out_0   = mem_size_0;
    assign mem_sign_out_0   = mem_sign_0;
    assign jump_link_out_0  = jump_link_0;
    assign pc_out_0         = pc_0;

    // ======================================================================
    // 透传 Pipe 1（仅 pair_valid 时有效，否则全 0）
    // ======================================================================
    assign rs2_out_1        = pair_valid ? src2_fwd_1        : 32'b0;
    assign rd_out_1         = pair_valid ? rd_1              : 5'b0;
    assign reg_write_out_1  = pair_valid ? reg_write_1       : 1'b0;
    assign mem_read_out_1   = pair_valid ? mem_read_1        : 1'b0;
    assign mem_write_out_1  = pair_valid ? mem_write_1       : 1'b0;
    assign mem_to_reg_out_1 = pair_valid ? mem_to_reg_1      : 2'b0;
    assign mem_size_out_1   = pair_valid ? mem_size_1        : 2'b0;
    assign mem_sign_out_1   = pair_valid ? mem_sign_1        : 1'b0;
    assign jump_link_out_1  = pair_valid ? jump_link_1       : 1'b0;
    assign pc_out_1         = pair_valid ? pc_1              : 32'b0;

    assign pair_valid_out = pair_valid;

endmodule
