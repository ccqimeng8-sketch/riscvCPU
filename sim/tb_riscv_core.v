// ============================================================================
// Module : tb_riscv_core
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: CPU 核心 Testbench —— 自动比对全部 32 个寄存器最终值。
//              期望值从 sim/asm/expect.mem 读取（由 gen_test.py 的解释器生成）。
//              仿真结束后打印 PASS/FAIL 与出错明细。
// ============================================================================

`timescale 1ns / 1ps

module tb_riscv_core;

    reg         clk;
    reg         rst_n;
    wire [31:0] debug_pc;
    wire        debug_wb_we_0, debug_wb_we_1;
    wire [4:0]  debug_wb_rd_0, debug_wb_rd_1;
    wire [31:0] debug_wb_wdata_0, debug_wb_wdata_1;

    // 期望值数组（来自解释器）
    reg [31:0] expect [0:31];
    integer    i;
    integer    errors;
    reg [31:0] act;

    // ---------------- 时钟：50MHz ----------------
    initial clk = 1'b0;
    always #10 clk = ~clk;

    // ---------------- 例化 DUT（双发射） ----------------
    riscv_core u_core (
        .clk             (clk),
        .rst_n           (rst_n),
        .debug_pc        (debug_pc),
        .debug_wb_we_0   (debug_wb_we_0),
        .debug_wb_rd_0   (debug_wb_rd_0),
        .debug_wb_wdata_0(debug_wb_wdata_0),
        .debug_wb_we_1   (debug_wb_we_1),
        .debug_wb_rd_1   (debug_wb_rd_1),
        .debug_wb_wdata_1(debug_wb_wdata_1)
    );

    // ---------------- 监控写回（双路） ----------------
    reg [7:0] exec_cnt;
    always @(posedge clk) begin
        if (!rst_n)
            exec_cnt <= 8'd0;
        else begin
            if (debug_wb_we_0)
                exec_cnt <= exec_cnt + 8'd1;
            if (debug_wb_we_1)
                exec_cnt <= exec_cnt + 8'd1;
        end
        if (rst_n && debug_wb_we_0)
            $display("WB0: rd=%0d pc=%08h wdata=%08h", debug_wb_rd_0, debug_pc, debug_wb_wdata_0);
        if (rst_n && debug_wb_we_1)
            $display("WB1: rd=%0d pc=%08h wdata=%08h", debug_wb_rd_1, debug_pc, debug_wb_wdata_1);
    end

    // ---------------- 测试主流程 ----------------
    initial begin
        $readmemh("sim/asm/expect.mem", expect);
        expect[0] = 32'h0;                       // x0 恒为 0

        rst_n = 1'b0;
        repeat (10) @(posedge clk);              // 复位 10 周期
        rst_n = 1'b1;

        // 双发射 IPC 更高，同等指令数需更少周期；保持 600 周期余量
        repeat (600) @(posedge clk);

        errors = 0;
        $display("");
        $display("================ 仿真结果 ================");
        for (i = 1; i < 32; i = i + 1) begin       // x0 恒 0 由硬件读端口保证，跳过
            act = u_core.u_regfile.bank0[i];       // 双银行一致，读 bank0 即可
            if (act !== expect[i]) begin
                $display("  FAIL x%0d: expect=%08h, actual=%08h", i, expect[i], act);
                errors = errors + 1;
            end
        end

        if (errors == 0) begin
            $display("  ==== ALL TESTS PASSED ====");
        end else begin
            $display("  ==== %0d ERRORS ====", errors);
        end
        $display("  EXEC_CNT = %0d", exec_cnt);  // 实际执行的指令数（含双发射双倍计数）
        $display("=========================================");
        $finish;
    end

endmodule
