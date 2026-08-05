// ============================================================================
// Module : ex_mem_reg
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: EX/MEM 流水线寄存器。
// ============================================================================

module ex_mem_reg (
    input         clk,
    input         rst_n,
    input  [31:0] pc_in,
    input  [31:0] alu_result_in,
    input  [31:0] rs2_in,               // 存储数据（已前递）
    input  [4:0]  rd_in,
    input         reg_write_in,
    input         mem_read_in,
    input         mem_write_in,
    input  [1:0]  mem_to_reg_in,
    input  [1:0]  mem_size_in,
    input         mem_sign_in,
    input         jump_link_in,
    output reg [31:0] pc,
    output reg [31:0] alu_result,
    output reg [31:0] rs2,
    output reg [4:0]  rd,
    output reg reg_write,
    output reg mem_read,
    output reg mem_write,
    output reg [1:0] mem_to_reg,
    output reg [1:0] mem_size,
    output reg mem_sign,
    output reg jump_link
);

    always @(posedge clk) begin
        if (!rst_n) begin
            pc        <= 32'b0;
            alu_result <= 32'b0;
            rs2       <= 32'b0;
            rd        <= 5'b0;
            reg_write <= 1'b0;
            mem_read  <= 1'b0;
            mem_write <= 1'b0;
            mem_to_reg <= 2'b0;
            mem_size  <= 2'b0;
            mem_sign  <= 1'b0;
            jump_link <= 1'b0;
        end else begin
            pc         <= pc_in;
            alu_result <= alu_result_in;
            rs2        <= rs2_in;
            rd         <= rd_in;
            reg_write  <= reg_write_in;
            mem_read   <= mem_read_in;
            mem_write  <= mem_write_in;
            mem_to_reg <= mem_to_reg_in;
            mem_size   <= mem_size_in;
            mem_sign   <= mem_sign_in;
            jump_link  <= jump_link_in;
        end
    end

endmodule
