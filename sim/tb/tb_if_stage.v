`timescale 1ns/1ps
// ============================================================================
// tb_if_stage — PC 更新逻辑测试
// 验证: 复位 / 双发射+8 / 单发射+4 / stall 冻结 / flush 跳转
// ============================================================================
module tb_if_stage;
    reg clk = 0;
    always #10 clk = ~clk;

    reg rst_n, stall, flush, pair_valid;
    reg  [31:0] pc_target;
    wire [31:0] pc, pc_plus4, pc_plus8;
    wire [63:0] inst_data;
    integer err = 0;

    if_stage dut (
        .clk(clk), .rst_n(rst_n), .stall(stall), .flush(flush),
        .pair_valid(pair_valid), .pc_target(pc_target),
        .pc(pc), .inst_data(inst_data), .pc_plus4(pc_plus4), .pc_plus8(pc_plus8)
    );

    task check_pc;
        input [31:0] exp;
        begin
            if (pc !== exp) begin
                $display("[FAIL] pc=%h expect %h", pc, exp);
                err = err + 1;
            end else
                $display("[PASS] pc=%h", pc);
        end
    endtask

    initial begin
        rst_n = 0; stall = 0; flush = 0; pair_valid = 0; pc_target = 0;
        @(posedge clk); #1 check_pc(32'h0);       // 复位
        rst_n = 1;

        // 双发射连续 2 拍: 0 → 8 → 16
        pair_valid = 1;
        @(posedge clk); #1 check_pc(32'h8);
        @(posedge clk); #1 check_pc(32'h10);
        // 单发射: 16 → 20
        pair_valid = 0;
        @(posedge clk); #1 check_pc(32'h14);
        // stall 冻结
        stall = 1;
        @(posedge clk); #1 check_pc(32'h14);
        stall = 0;
        // flush 优先: pc = pc_target
        flush = 1; pc_target = 32'h400;
        @(posedge clk); #1 check_pc(32'h400);
        flush = 0;
        // 恢复
        pair_valid = 1;
        @(posedge clk); #1 check_pc(32'h408);
        // pc_plus4 / pc_plus8
        if (pc_plus4 !== 32'h40C) begin $display("[FAIL] pc_plus4=%h", pc_plus4); err = err + 1; end
        else $display("[PASS] pc_plus4=%h", pc_plus4);
        if (pc_plus8 !== 32'h410) begin $display("[FAIL] pc_plus8=%h", pc_plus8); err = err + 1; end
        else $display("[PASS] pc_plus8=%h", pc_plus8);

        $display("=== IF_STAGE: %0d ERRORS ===", err);
        $finish;
    end
endmodule
