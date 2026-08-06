// ============================================================================
// Module : mem_wb_reg
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: MEM/WB 流水线寄存器（双份字段 + pair_valid）。
// ============================================================================

module mem_wb_reg (
    input         clk,
    input         rst_n,
    // ---- 公用 ----
    input         pair_valid_in,
    // ---- Pipe 0 ----
    input  [31:0] pc_in_0, alu_result_in_0, mem_rdata_in_0,
    input  [4:0]  rd_in_0,
    input         reg_write_in_0,
    input  [1:0]  mem_to_reg_in_0, mem_size_in_0,
    input         mem_sign_in_0, jump_link_in_0,
    // ---- Pipe 1 ----
    input  [31:0] pc_in_1, alu_result_in_1, mem_rdata_in_1,
    input  [4:0]  rd_in_1,
    input         reg_write_in_1,
    input  [1:0]  mem_to_reg_in_1, mem_size_in_1,
    input         mem_sign_in_1, jump_link_in_1,
    // ---- 输出 ----
    output reg        pair_valid,
    // Pipe 0
    output reg [31:0] pc_0, alu_result_0, mem_rdata_0,
    output reg [4:0]  rd_0,
    output reg        reg_write_0,
    output reg [1:0]  mem_to_reg_0, mem_size_0,
    output reg        mem_sign_0, jump_link_0,
    // Pipe 1
    output reg [31:0] pc_1, alu_result_1, mem_rdata_1,
    output reg [4:0]  rd_1,
    output reg        reg_write_1,
    output reg [1:0]  mem_to_reg_1, mem_size_1,
    output reg        mem_sign_1, jump_link_1
);

    always @(posedge clk) begin
        if (!rst_n) begin
            pair_valid    <= 1'b0;
            // Pipe 0
            pc_0          <= 32'b0;
            alu_result_0  <= 32'b0;
            mem_rdata_0   <= 32'b0;
            rd_0          <= 5'b0;
            reg_write_0   <= 1'b0;
            mem_to_reg_0  <= 2'b0;
            mem_size_0    <= 2'b0;
            mem_sign_0    <= 1'b0;
            jump_link_0   <= 1'b0;
            // Pipe 1
            pc_1          <= 32'b0;
            alu_result_1  <= 32'b0;
            mem_rdata_1   <= 32'b0;
            rd_1          <= 5'b0;
            reg_write_1   <= 1'b0;
            mem_to_reg_1  <= 2'b0;
            mem_size_1    <= 2'b0;
            mem_sign_1    <= 1'b0;
            jump_link_1   <= 1'b0;
        end else begin
            pair_valid    <= pair_valid_in;
            // Pipe 0
            pc_0          <= pc_in_0;
            alu_result_0  <= alu_result_in_0;
            mem_rdata_0   <= mem_rdata_in_0;
            rd_0          <= rd_in_0;
            reg_write_0   <= reg_write_in_0;
            mem_to_reg_0  <= mem_to_reg_in_0;
            mem_size_0    <= mem_size_in_0;
            mem_sign_0    <= mem_sign_in_0;
            jump_link_0   <= jump_link_in_0;
            // Pipe 1
            pc_1          <= pc_in_1;
            alu_result_1  <= alu_result_in_1;
            mem_rdata_1   <= mem_rdata_in_1;
            rd_1          <= rd_in_1;
            reg_write_1   <= reg_write_in_1;
            mem_to_reg_1  <= mem_to_reg_in_1;
            mem_size_1    <= mem_size_in_1;
            mem_sign_1    <= mem_sign_in_1;
            jump_link_1   <= jump_link_in_1;
        end
    end

endmodule
