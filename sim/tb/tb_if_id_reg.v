`timescale 1ns/1ps
// ============================================================================
// tb_if_id_reg — IF/ID 流水线寄存器测试
// 验证: 复位 / 正常锁存 / stall 保持 / flush 清空
// ============================================================================
module tb_if_id_reg;
    reg clk = 0;
    always #10 clk = ~clk;

    reg rst_n, stall, flush;
    reg  [31:0] pc_in;
    reg  [63:0] inst_data_in;
    reg  [31:0] pc_plus4_in, pc_plus8_in;
    wire [31:0] pc, inst0, inst1, pc_plus4, pc_plus8;
    integer err = 0;

    if_id_reg dut (
        .clk(clk), .rst_n(rst_n), .stall(stall), .flush(flush),
        .pc_in(pc_in), .inst_data_in(inst_data_in),
        .pc_plus4_in(pc_plus4_in), .pc_plus8_in(pc_plus8_in),
        .pc(pc), .inst0(inst0), .inst1(inst1),
        .pc_plus4(pc_plus4), .pc_plus8(pc_plus8)
    );

    task check_all;
        input [31:0] epc, e0, e1;
        begin
            if (pc !== epc || inst0 !== e0 || inst1 !== e1) begin
                $display("[FAIL] pc=%h i0=%h i1=%h expect pc=%h i0=%h i1=%h", pc, inst0, inst1, epc, e0, e1);
                err = err + 1;
            end else
                $display("[PASS] pc=%h i0=%h i1=%h", pc, inst0, inst1);
        end
    endtask

    initial begin
        rst_n = 0; stall = 0; flush = 0;
        pc_in = 0; inst_data_in = 0; pc_plus4_in = 0; pc_plus8_in = 0;
        @(posedge clk); #1 check_all(32'h0, 32'h0, 32'h0);   // 复位清空
        rst_n = 1;

        // 正常锁存 {instB, instA}
        pc_in = 32'h8; inst_data_in = {32'hBBBBBBBB, 32'hAAAAAAAA}; pc_plus4_in = 32'hC; pc_plus8_in = 32'h10;
        @(posedge clk); #1 check_all(32'h8, 32'hAAAAAAAA, 32'hBBBBBBBB);

        // stall: 保持
        stall = 1;
        pc_in = 32'hDEADBEEF; inst_data_in = 64'h0; pc_plus4_in = 0; pc_plus8_in = 0;
        @(posedge clk); #1 check_all(32'h8, 32'hAAAAAAAA, 32'hBBBBBBBB);
        stall = 0;

        // flush: 清空
        flush = 1;
        @(posedge clk); #1 check_all(32'h0, 32'h0, 32'h0);
        flush = 0;

        $display("=== IF_ID_REG: %0d ERRORS ===", err);
        $finish;
    end
endmodule
