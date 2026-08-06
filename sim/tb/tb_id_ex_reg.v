`timescale 1ns/1ps
// ============================================================================
// tb_id_ex_reg — ID/EX 流水线寄存器测试
// 验证: 复位 / 双路锁存 / pair_valid=0 时 inst1 置 NOP / flush 清空
// ============================================================================
module tb_id_ex_reg;
    reg clk = 0;
    always #10 clk = ~clk;

    reg rst_n, flush, pair_valid_in;
    reg  [31:0] pc_in_0, rs1_in_0, rs2_in_0, imm_in_0;
    reg  [4:0]  rs1a_in_0, rs2a_in_0, rd_in_0;
    reg  reg_write_in_0, alu_src_in_0, mem_read_in_0, mem_write_in_0;
    reg  [31:0] pc_in_1, rs1_in_1, rs2_in_1, imm_in_1;
    reg  [4:0]  rs1a_in_1, rs2a_in_1, rd_in_1;
    reg  reg_write_in_1, alu_src_in_1, mem_read_in_1, mem_write_in_1;
    wire pair_valid;
    wire [31:0] pc_0, rs1_0, rs2_0, imm_0, pc_1, rs1_1, rs2_1, imm_1;
    wire [4:0]  rd_0, rd_1;
    wire        reg_write_0, mem_read_0, reg_write_1, mem_read_1;
    integer err = 0;

    id_ex_reg dut (
        .clk(clk), .rst_n(rst_n), .flush(flush), .pair_valid_in(pair_valid_in),
        .pc_in_0(pc_in_0), .rs1_in_0(rs1_in_0), .rs2_in_0(rs2_in_0), .imm_in_0(imm_in_0),
        .rs1_addr_in_0(rs1a_in_0), .rs2_addr_in_0(rs2a_in_0), .rd_in_0(rd_in_0),
        .funct3_in_0(3'b0), .reg_write_in_0(reg_write_in_0), .alu_src_in_0(alu_src_in_0),
        .alu_src1_pc_in_0(1'b0), .jalr_in_0(1'b0), .alu_ctrl_in_0(4'b0),
        .mem_read_in_0(mem_read_in_0), .mem_write_in_0(mem_write_in_0),
        .mem_to_reg_in_0(2'b0), .mem_size_in_0(2'b0), .mem_sign_in_0(1'b0),
        .branch_in_0(1'b0), .jump_in_0(1'b0), .jump_link_in_0(1'b0),
        .pc_in_1(pc_in_1), .rs1_in_1(rs1_in_1), .rs2_in_1(rs2_in_1), .imm_in_1(imm_in_1),
        .rs1_addr_in_1(rs1a_in_1), .rs2_addr_in_1(rs2a_in_1), .rd_in_1(rd_in_1),
        .funct3_in_1(3'b0), .reg_write_in_1(reg_write_in_1), .alu_src_in_1(alu_src_in_1),
        .alu_src1_pc_in_1(1'b0), .jalr_in_1(1'b0), .alu_ctrl_in_1(4'b0),
        .mem_read_in_1(mem_read_in_1), .mem_write_in_1(mem_write_in_1),
        .mem_to_reg_in_1(2'b0), .mem_size_in_1(2'b0), .mem_sign_in_1(1'b0),
        .branch_in_1(1'b0), .jump_in_1(1'b0), .jump_link_in_1(1'b0),
        .pair_valid(pair_valid),
        .pc_0(pc_0), .rs1_0(rs1_0), .rs2_0(rs2_0), .imm_0(imm_0),
        .rs1_addr_0(), .rs2_addr_0(), .rd_0(rd_0),
        .funct3_0(), .reg_write_0(reg_write_0), .alu_src_0(), .alu_src1_pc_0(), .jalr_0(),
        .alu_ctrl_0(), .mem_read_0(mem_read_0), .mem_write_0(), .mem_to_reg_0(), .mem_size_0(),
        .mem_sign_0(), .branch_0(), .jump_0(), .jump_link_0(),
        .pc_1(pc_1), .rs1_1(rs1_1), .rs2_1(rs2_1), .imm_1(imm_1),
        .rs1_addr_1(), .rs2_addr_1(), .rd_1(rd_1),
        .funct3_1(), .reg_write_1(reg_write_1), .alu_src_1(), .alu_src1_pc_1(), .jalr_1(),
        .alu_ctrl_1(), .mem_read_1(mem_read_1), .mem_write_1(), .mem_to_reg_1(), .mem_size_1(),
        .mem_sign_1(), .branch_1(), .jump_1(), .jump_link_1()
    );

    initial begin
        rst_n = 0; flush = 0; pair_valid_in = 0;
        pc_in_0=0; rs1_in_0=0; rs2_in_0=0; imm_in_0=0; rs1a_in_0=0; rs2a_in_0=0; rd_in_0=0;
        reg_write_in_0=0; alu_src_in_0=0; mem_read_in_0=0; mem_write_in_0=0;
        pc_in_1=0; rs1_in_1=0; rs2_in_1=0; imm_in_1=0; rs1a_in_1=0; rs2a_in_1=0; rd_in_1=0;
        reg_write_in_1=0; alu_src_in_1=0; mem_read_in_1=0; mem_write_in_1=0;
        @(posedge clk); #1
            if (pair_valid!==0 || reg_write_0!==0 || reg_write_1!==0)
                begin $display("[FAIL] reset"); err=err+1; end
            else $display("[PASS] reset");
        rst_n = 1;

        // 正常双锁存
        pair_valid_in = 1;
        pc_in_0=32'h100; rs1_in_0=32'hA; rs2_in_0=32'hB; imm_in_0=32'hC; rd_in_0=5'd1; reg_write_in_0=1; mem_read_in_0=1;
        pc_in_1=32'h104; rs1_in_1=32'hD; rs2_in_1=32'hE; imm_in_1=32'hF; rd_in_1=5'd2; reg_write_in_1=1; mem_read_in_1=0;
        @(posedge clk); #1
            if (pc_0!==32'h100 || rd_0!==5'd1 || reg_write_0!==1 || mem_read_0!==1 ||
                pc_1!==32'h104 || rd_1!==5'd2 || reg_write_1!==1 || mem_read_1!==0)
                begin $display("[FAIL] dual latch pc0=%h pc1=%h", pc_0, pc_1); err=err+1; end
            else $display("[PASS] dual latch pc0=%h pc1=%h", pc_0, pc_1);

        // pair_valid=0: inst0 锁存, inst1 置 NOP
        pair_valid_in = 0;
        pc_in_0=32'h200; rd_in_0=5'd3; reg_write_in_0=1;
        pc_in_1=32'h204; rd_in_1=5'd4; reg_write_in_1=1;
        @(posedge clk); #1
            if (pc_0!==32'h200 || reg_write_0!==1) begin $display("[FAIL] inst0 latch"); err=err+1; end
            else if (pc_1!==0 || rd_1!==0 || reg_write_1!==0) begin $display("[FAIL] inst1 should NOP pc1=%h rw1=%b", pc_1, reg_write_1); err=err+1; end
            else $display("[PASS] inst0 latched, inst1 NOPed");

        // flush: 全清
        flush = 1; pair_valid_in = 1;
        @(posedge clk); #1
            if (pair_valid!==0 || pc_0!==0 || reg_write_0!==0 || pc_1!==0)
                begin $display("[FAIL] flush pc0=%h pv=%b", pc_0, pair_valid); err=err+1; end
            else $display("[PASS] flush clears all");

        $display("=== ID_EX_REG: %0d ERRORS ===", err);
        $finish;
    end
endmodule
