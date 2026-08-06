`timescale 1ns/1ps
// ============================================================================
// tb_ex_mem_reg / tb_mem_wb_reg — 透传流水线寄存器测试
// ============================================================================
module tb_ex_mem_reg;
    reg clk = 0;
    always #10 clk = ~clk;
    reg rst_n, pv_in;
    reg  [31:0] pc0, ar0, rs20; reg [4:0] rd0;
    reg  rw0, mr0, mw0; reg [1:0] mtr0, msz0; reg ms0, jl0;
    reg  [31:0] pc1, ar1, rs21; reg [4:0] rd1;
    reg  rw1, mr1, mw1; reg [1:0] mtr1, msz1; reg ms1, jl1;
    wire pv, o_rw0, o_rw1;
    integer err = 0;

    ex_mem_reg dut (
        .clk(clk), .rst_n(rst_n), .pair_valid_in(pv_in),
        .pc_in_0(pc0), .alu_result_in_0(ar0), .rs2_in_0(rs20), .rd_in_0(rd0),
        .reg_write_in_0(rw0), .mem_read_in_0(mr0), .mem_write_in_0(mw0),
        .mem_to_reg_in_0(mtr0), .mem_size_in_0(msz0), .mem_sign_in_0(ms0), .jump_link_in_0(jl0),
        .pc_in_1(pc1), .alu_result_in_1(ar1), .rs2_in_1(rs21), .rd_in_1(rd1),
        .reg_write_in_1(rw1), .mem_read_in_1(mr1), .mem_write_in_1(mw1),
        .mem_to_reg_in_1(mtr1), .mem_size_in_1(msz1), .mem_sign_in_1(ms1), .jump_link_in_1(jl1),
        .pair_valid(pv),
        .pc_0(), .alu_result_0(), .rs2_0(), .rd_0(),
        .reg_write_0(o_rw0), .mem_read_0(), .mem_write_0(), .mem_to_reg_0(), .mem_size_0(), .mem_sign_0(), .jump_link_0(),
        .pc_1(), .alu_result_1(), .rs2_1(), .rd_1(),
        .reg_write_1(o_rw1), .mem_read_1(), .mem_write_1(), .mem_to_reg_1(), .mem_size_1(), .mem_sign_1(), .jump_link_1()
    );

    initial begin
        rst_n=0; @(posedge clk); #1
            if (pv!==0 || o_rw0!==0 || o_rw1!==0) begin $display("[FAIL] exmem reset"); err=err+1; end
            else $display("[PASS] exmem reset");
        rst_n=1;
        pv_in=1; rw0=1; rw1=1;
        @(posedge clk); #1
            if (pv!==1 || o_rw0!==1 || o_rw1!==1) begin $display("[FAIL] exmem latch"); err=err+1; end
            else $display("[PASS] exmem latch");
        $display("=== EX_MEM_REG: %0d ERRORS ===", err);
        $finish;
    end
endmodule
