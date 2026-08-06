// ============================================================================
// Module : riscv_soc_top
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: SoC 顶层：例化双发射 CPU 核心，上板验证外设（LED / 数码管）。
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
    wire        debug_wb_we_0, debug_wb_we_1;
    wire [4:0]  debug_wb_rd_0, debug_wb_rd_1;
    wire [31:0] debug_wb_wdata_0, debug_wb_wdata_1;

    // ---------------- CPU 核心（双发射） ----------------
    riscv_core u_riscv_core (
        .clk            (sys_clk),
        .rst_n          (sys_rst_n),
        .debug_pc       (debug_pc),
        .debug_wb_we_0  (debug_wb_we_0),
        .debug_wb_rd_0  (debug_wb_rd_0),
        .debug_wb_wdata_0(debug_wb_wdata_0),
        .debug_wb_we_1  (debug_wb_we_1),
        .debug_wb_rd_1  (debug_wb_rd_1),
        .debug_wb_wdata_1(debug_wb_wdata_1)
    );

    // ---------------- PASS 标记检测（两路写回均检查 x31） ----------------
    reg [31:0] pass_reg;
    always @(posedge sys_clk) begin
        if (!sys_rst_n)
            pass_reg <= 32'h0;
        else begin
            if (debug_wb_we_0 && (debug_wb_rd_0 == 5'd31))
                pass_reg <= debug_wb_wdata_0;
            if (debug_wb_we_1 && (debug_wb_rd_1 == 5'd31))
                pass_reg <= debug_wb_wdata_1;
        end
    end

    assign led = pass_reg[3:0];

    // UART 预留
    assign uart_txd = 1'b1;

    // ---------------- 指令计数（双路写回均计数） ----------------
    reg [7:0] inst_cnt;
    always @(posedge sys_clk) begin
        if (!sys_rst_n)
            inst_cnt <= 8'd0;
        else begin
            if (debug_wb_we_0 && (inst_cnt < 8'd99))
                inst_cnt <= inst_cnt + 8'd1;
            if (debug_wb_we_1 && (inst_cnt < 8'd99))
                inst_cnt <= inst_cnt + 8'd1;
        end
    end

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
