// ============================================================================
// Module : riscv_soc_top
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: SoC 顶层：例化 CPU 核心，为板级演示预留 LED / 按键 / UART。
//              初版仅保证 CPU 核心正确性，外设逐步添加。
// ============================================================================

module riscv_soc_top (
    input         sys_clk,       // 50 MHz 系统时钟
    input         sys_rst_n,     // 同步复位，低有效
    output [3:0]  led,           // LED 指示
    input  [3:0]  key,           // 按键（预留）
    output        uart_txd,      // UART 发送（预留）
    input         uart_rxd,      // UART 接收（预留）
    output        seg_ds,        // 74HC595 串行数据
    output        seg_shcp,      // 74HC595 移位时钟
    output        seg_stcp       // 74HC595 锁存时钟
);

    wire [31:0] debug_pc;
    wire        debug_wb_we;
    wire [4:0]  debug_wb_rd;
    wire [31:0] debug_wb_wdata;

    // ---------------- CPU 核心 ----------------
    riscv_core u_riscv_core (
        .clk           (sys_clk),
        .rst_n         (sys_rst_n),
        .debug_pc      (debug_pc),
        .debug_wb_we   (debug_wb_we),
        .debug_wb_rd   (debug_wb_rd),
        .debug_wb_wdata(debug_wb_wdata)
    );

    // ---------------- 上板验证：LED 显示 PASS 标记 ----------------
    // 测试程序结束时写 x31 = 0x5A5（PASS 标记）。
    // 在顶层锁存该写回值，将其低 4 位显示到 LED：
    //   通过 → LED 显示 0101（0x5）；失败/未跑完 → 其他值或全灭。
    // 按键复位（sys_rst_n 拉低）后 LED 清零，松开重跑即可再次观察。
    reg [31:0] pass_reg;
    always @(posedge sys_clk) begin
        if (!sys_rst_n)
            pass_reg <= 32'h0;
        else if (debug_wb_we && (debug_wb_rd == 5'd31))
            pass_reg <= debug_wb_wdata;
    end

    // ---------------- 板级演示 ----------------
    assign led = pass_reg[3:0];

    // UART 预留：空闲电平为高
    assign uart_txd = 1'b1;

    // ---------------- 上板验证：数码管显示通过的指令数 ----------------
    // debug_wb_we 在每条非分支指令完成写回（WB 级）时置 1 一拍，
    // 被分支冲刷的指令不会到达 WB 级，因此该计数 = 实际执行完成的指令数。
    reg [7:0] inst_cnt;
    always @(posedge sys_clk) begin
        if (!sys_rst_n)
            inst_cnt <= 8'd0;
        else if (debug_wb_we && (inst_cnt < 8'd99))
            inst_cnt <= inst_cnt + 8'd1;
    end

    // 二进制 → 2 位 BCD（十位/个位）
    wire [3:0] disp_ten = inst_cnt / 8'd10;
    wire [3:0] disp_one = inst_cnt % 8'd10;

    seg_595 u_seg_595 (
        .clk   (sys_clk),
        .rst_n (sys_rst_n),
        .disp  ({disp_ten, disp_one}),
        .ds    (seg_ds),
        .shcp  (seg_shcp),
        .stcp  (seg_stcp)
    );

endmodule
