// ============================================================================
// Module : id_ex_reg
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: ID/EX 流水线寄存器（双份字段）。
//              - _0 槽：inst0 的数据与控制信号
//              - _1 槽：inst1 的数据与控制信号（pair_valid=0 时清为气泡）
//              - pair_valid：标记本组是否为双发射
//              - flush：清零（Load-Use 暂停插入气泡 / 分支冲刷）
// ============================================================================

module id_ex_reg (
    input         clk,
    input         rst_n,
    input         flush,
    // ---- 公用 ----
    input         pair_valid_in,
    // ---- inst0 数据 ----
    input  [31:0] pc_in_0, rs1_in_0, rs2_in_0, imm_in_0,
    input  [4:0]  rs1_addr_in_0, rs2_addr_in_0, rd_in_0,
    input  [2:0]  funct3_in_0,
    // ---- inst0 控制 ----
    input         reg_write_in_0, alu_src_in_0, alu_src1_pc_in_0, jalr_in_0,
    input  [3:0]  alu_ctrl_in_0,
    input         mem_read_in_0, mem_write_in_0,
    input  [1:0]  mem_to_reg_in_0, mem_size_in_0,
    input         mem_sign_in_0, branch_in_0, jump_in_0, jump_link_in_0,
    // ---- inst1 数据 ----
    input  [31:0] pc_in_1, rs1_in_1, rs2_in_1, imm_in_1,
    input  [4:0]  rs1_addr_in_1, rs2_addr_in_1, rd_in_1,
    input  [2:0]  funct3_in_1,
    // ---- inst1 控制 ----
    input         reg_write_in_1, alu_src_in_1, alu_src1_pc_in_1, jalr_in_1,
    input  [3:0]  alu_ctrl_in_1,
    input         mem_read_in_1, mem_write_in_1,
    input  [1:0]  mem_to_reg_in_1, mem_size_in_1,
    input         mem_sign_in_1, branch_in_1, jump_in_1, jump_link_in_1,
    // ---- 输出 ----
    output reg        pair_valid,
    // inst0 输出
    output reg [31:0] pc_0, rs1_0, rs2_0, imm_0,
    output reg [4:0]  rs1_addr_0, rs2_addr_0, rd_0,
    output reg [2:0]  funct3_0,
    output reg        reg_write_0, alu_src_0, alu_src1_pc_0, jalr_0,
    output reg [3:0]  alu_ctrl_0,
    output reg        mem_read_0, mem_write_0,
    output reg [1:0]  mem_to_reg_0, mem_size_0,
    output reg        mem_sign_0, branch_0, jump_0, jump_link_0,
    // inst1 输出
    output reg [31:0] pc_1, rs1_1, rs2_1, imm_1,
    output reg [4:0]  rs1_addr_1, rs2_addr_1, rd_1,
    output reg [2:0]  funct3_1,
    output reg        reg_write_1, alu_src_1, alu_src1_pc_1, jalr_1,
    output reg [3:0]  alu_ctrl_1,
    output reg        mem_read_1, mem_write_1,
    output reg [1:0]  mem_to_reg_1, mem_size_1,
    output reg        mem_sign_1, branch_1, jump_1, jump_link_1
);

    // 内部信号：pair_valid=0 时 inst1 清为 NOP
    wire valid_1 = pair_valid_in;

    always @(posedge clk) begin
        if (!rst_n || flush) begin
            // 全部清空为气泡
            pair_valid     <= 1'b0;
            // inst0
            pc_0           <= 32'b0;
            rs1_0          <= 32'b0;
            rs2_0          <= 32'b0;
            imm_0          <= 32'b0;
            rs1_addr_0     <= 5'b0;
            rs2_addr_0     <= 5'b0;
            rd_0           <= 5'b0;
            funct3_0       <= 3'b0;
            reg_write_0    <= 1'b0;
            alu_src_0      <= 1'b0;
            alu_src1_pc_0  <= 1'b0;
            jalr_0         <= 1'b0;
            alu_ctrl_0     <= 4'b0;
            mem_read_0     <= 1'b0;
            mem_write_0    <= 1'b0;
            mem_to_reg_0   <= 2'b0;
            mem_size_0     <= 2'b0;
            mem_sign_0     <= 1'b0;
            branch_0       <= 1'b0;
            jump_0         <= 1'b0;
            jump_link_0    <= 1'b0;
            // inst1
            pc_1           <= 32'b0;
            rs1_1          <= 32'b0;
            rs2_1          <= 32'b0;
            imm_1          <= 32'b0;
            rs1_addr_1     <= 5'b0;
            rs2_addr_1     <= 5'b0;
            rd_1           <= 5'b0;
            funct3_1       <= 3'b0;
            reg_write_1    <= 1'b0;
            alu_src_1      <= 1'b0;
            alu_src1_pc_1  <= 1'b0;
            jalr_1         <= 1'b0;
            alu_ctrl_1     <= 4'b0;
            mem_read_1     <= 1'b0;
            mem_write_1    <= 1'b0;
            mem_to_reg_1   <= 2'b0;
            mem_size_1     <= 2'b0;
            mem_sign_1     <= 1'b0;
            branch_1       <= 1'b0;
            jump_1         <= 1'b0;
            jump_link_1    <= 1'b0;
        end else begin
            pair_valid <= pair_valid_in;
            // ---- inst0 始终锁存 ----
            pc_0           <= pc_in_0;
            rs1_0          <= rs1_in_0;
            rs2_0          <= rs2_in_0;
            imm_0          <= imm_in_0;
            rs1_addr_0     <= rs1_addr_in_0;
            rs2_addr_0     <= rs2_addr_in_0;
            rd_0           <= rd_in_0;
            funct3_0       <= funct3_in_0;
            reg_write_0    <= reg_write_in_0;
            alu_src_0      <= alu_src_in_0;
            alu_src1_pc_0  <= alu_src1_pc_in_0;
            jalr_0         <= jalr_in_0;
            alu_ctrl_0     <= alu_ctrl_in_0;
            mem_read_0     <= mem_read_in_0;
            mem_write_0    <= mem_write_in_0;
            mem_to_reg_0   <= mem_to_reg_in_0;
            mem_size_0     <= mem_size_in_0;
            mem_sign_0     <= mem_sign_in_0;
            branch_0       <= branch_in_0;
            jump_0         <= jump_in_0;
            jump_link_0    <= jump_link_in_0;
            // ---- inst1：仅 pair_valid 时锁存，否则 NOP ----
            if (valid_1) begin
                pc_1           <= pc_in_1;
                rs1_1          <= rs1_in_1;
                rs2_1          <= rs2_in_1;
                imm_1          <= imm_in_1;
                rs1_addr_1     <= rs1_addr_in_1;
                rs2_addr_1     <= rs2_addr_in_1;
                rd_1           <= rd_in_1;
                funct3_1       <= funct3_in_1;
                reg_write_1    <= reg_write_in_1;
                alu_src_1      <= alu_src_in_1;
                alu_src1_pc_1  <= alu_src1_pc_in_1;
                jalr_1         <= jalr_in_1;
                alu_ctrl_1     <= alu_ctrl_in_1;
                mem_read_1     <= mem_read_in_1;
                mem_write_1    <= mem_write_in_1;
                mem_to_reg_1   <= mem_to_reg_in_1;
                mem_size_1     <= mem_size_in_1;
                mem_sign_1     <= mem_sign_in_1;
                branch_1       <= branch_in_1;
                jump_1         <= jump_in_1;
                jump_link_1    <= jump_link_in_1;
            end else begin
                pc_1           <= 32'b0;
                rs1_1          <= 32'b0;
                rs2_1          <= 32'b0;
                imm_1          <= 32'b0;
                rs1_addr_1     <= 5'b0;
                rs2_addr_1     <= 5'b0;
                rd_1           <= 5'b0;
                funct3_1       <= 3'b0;
                reg_write_1    <= 1'b0;
                alu_src_1      <= 1'b0;
                alu_src1_pc_1  <= 1'b0;
                jalr_1         <= 1'b0;
                alu_ctrl_1     <= 4'b0;
                mem_read_1     <= 1'b0;
                mem_write_1    <= 1'b0;
                mem_to_reg_1   <= 2'b0;
                mem_size_1     <= 2'b0;
                mem_sign_1     <= 1'b0;
                branch_1       <= 1'b0;
                jump_1         <= 1'b0;
                jump_link_1    <= 1'b0;
            end
        end
    end

endmodule
