// ============================================================================
// Module : tb_riscv_soc_top
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: SoC 顶层 Testbench —— 验证顶层连接、复位行为、LED PASS 标记
//              与 74HC595 数码管驱动（seg_stcp 应周期性产生锁存脉冲）。
// ============================================================================
`timescale 1ns / 1ps

module tb_riscv_soc_top;

    reg        sys_clk;
    reg        sys_rst_n;
    wire [3:0] led;
    reg  [3:0] key;
    wire       uart_txd;
    reg        uart_rxd;
    wire       seg_ds, seg_shcp, seg_stcp;

    reg        stcp_rise;

    // ---------------- 时钟：50MHz ----------------
    initial sys_clk = 1'b0;
    always #10 sys_clk = ~sys_clk;

    // 记录 STCP 是否出现过上升沿（数码管刷新活动指示）
    always @(posedge seg_stcp)
        stcp_rise = 1'b1;

    // ---------------- 输入驱动 ----------------
    initial begin
        key       = 4'b1111;
        uart_rxd  = 1'b1;
        sys_rst_n = 1'b0;
        stcp_rise = 1'b0;
        repeat (10) @(posedge sys_clk);
        sys_rst_n = 1'b1;
        repeat (80000) @(posedge sys_clk);      // 1.6ms：程序约 600 周期跑完，覆盖 595 首次刷新(1ms)
        $display("=== SoC 仿真结束：led=%b, uart_txd=%b, stcp_rise=%b ===", led, uart_txd, stcp_rise);
        if (led === 4'b0101 && uart_txd === 1'b1 && stcp_rise === 1'b1)
            $display("=== SoC 顶层连接正常：LED PASS + 数码管刷新 ===");
        else
            $display("=== SoC 顶层连接异常 ===");
        $finish;
    end

    // ---------------- 例化 DUT ----------------
    riscv_soc_top u_soc (
        .sys_clk   (sys_clk),
        .sys_rst_n (sys_rst_n),
        .led       (led),
        .key       (key),
        .uart_txd  (uart_txd),
        .uart_rxd  (uart_rxd),
        .seg_ds    (seg_ds),
        .seg_shcp  (seg_shcp),
        .seg_stcp  (seg_stcp)
    );

endmodule
