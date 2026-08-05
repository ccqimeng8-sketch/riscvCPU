// ============================================================================
// Module : id_ex_reg
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: ID/EX 流水线寄存器。
//              flush：清零（Load-Use 暂停插入气泡 或 分支冲刷）
// ============================================================================

module id_ex_reg (
    input         clk,
    input         rst_n,
    input         flush,
    // 数据
    input  [31:0] pc_in,
    input  [31:0] rs1_in,
    input  [31:0] rs2_in,
    input  [31:0] imm_in,
    input  [4:0]  rs1_addr_in,
    input  [4:0]  rs2_addr_in,
    input  [4:0]  rd_in,
    input  [2:0]  funct3_in,
    // 控制
    input         reg_write_in,
    input         alu_src_in,
    input         alu_src1_pc_in,
    input         jalr_in,
    input  [3:0]  alu_ctrl_in,
    input         mem_read_in,
    input         mem_write_in,
    input  [1:0]  mem_to_reg_in,
    input  [1:0]  mem_size_in,
    input         mem_sign_in,
    input         branch_in,
    input         jump_in,
    input         jump_link_in,
    // 输出
    output reg [31:0] pc,
    output reg [31:0] rs1,
    output reg [31:0] rs2,
    output reg [31:0] imm,
    output reg [4:0]  rs1_addr,
    output reg [4:0]  rs2_addr,
    output reg [4:0]  rd,
    output reg [2:0]  funct3,
    output reg reg_write,
    output reg alu_src,
    output reg alu_src1_pc,
    output reg jalr,
    output reg [3:0] alu_ctrl,
    output reg mem_read,
    output reg mem_write,
    output reg [1:0] mem_to_reg,
    output reg [1:0] mem_size,
    output reg mem_sign,
    output reg branch,
    output reg jump,
    output reg jump_link
);

    always @(posedge clk) begin
        if (!rst_n || flush) begin
            // 清空：气泡
            pc        <= 32'b0;
            rs1       <= 32'b0;
            rs2       <= 32'b0;
            imm       <= 32'b0;
            rs1_addr  <= 5'b0;
            rs2_addr  <= 5'b0;
            rd        <= 5'b0;
            funct3    <= 3'b0;
            reg_write <= 1'b0;
            alu_src   <= 1'b0;
            alu_src1_pc <= 1'b0;
            jalr      <= 1'b0;
            alu_ctrl  <= 4'b0;
            mem_read  <= 1'b0;
            mem_write <= 1'b0;
            mem_to_reg <= 2'b0;
            mem_size  <= 2'b0;
            mem_sign  <= 1'b0;
            branch    <= 1'b0;
            jump      <= 1'b0;
            jump_link <= 1'b0;
        end else begin
            pc        <= pc_in;
            rs1       <= rs1_in;
            rs2       <= rs2_in;
            imm       <= imm_in;
            rs1_addr  <= rs1_addr_in;
            rs2_addr  <= rs2_addr_in;
            rd        <= rd_in;
            funct3    <= funct3_in;
            reg_write <= reg_write_in;
            alu_src   <= alu_src_in;
            alu_src1_pc <= alu_src1_pc_in;
            jalr      <= jalr_in;
            alu_ctrl  <= alu_ctrl_in;
            mem_read  <= mem_read_in;
            mem_write <= mem_write_in;
            mem_to_reg <= mem_to_reg_in;
            mem_size  <= mem_size_in;
            mem_sign  <= mem_sign_in;
            branch    <= branch_in;
            jump      <= jump_in;
            jump_link <= jump_link_in;
        end
    end

endmodule
