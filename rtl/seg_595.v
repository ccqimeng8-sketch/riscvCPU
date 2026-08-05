// ============================================================================
// Module : seg_595
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: 双 74HC595 动态扫描驱动 2 位共阴极数码管。
//              级联方式：DS → 段码片(输出 a~g/dp) → 位选片(输出 2 位位选)。
//              发送顺序：先移入 8 位位选，再移入 8 位段码，最后 STCP 上升沿
//              一次锁存，避免扫描鬼影。
//   DS   : Serial Data        —— 串行数据输入（FPGA → 595 的 SER）
//   SHCP : Shift Clock        —— 移位时钟，上升沿移入 1 位（FPGA → SRCLK）
//   STCP : Storage Clock      —— 锁存时钟，上升沿把移位结果锁存到输出（FPGA → RCLK）
// 动态扫描：个位/十位轮流点亮，每位点亮约 1ms（刷新率 2kHz，人眼无闪烁）。
// ============================================================================

module seg_595 #(
    parameter SCAN_CNT       = 50000,   // 每位刷新间隔（clk 数），50MHz 下约 1ms
    parameter SEG_ACTIVE_HIGH = 0,      // 段码极性：0=共阳(低电平点亮，正点原子)；1=共阴(高电平点亮)
    parameter SEL_ACTIVE_HIGH = 1,      // 位选极性：1=高电平选通；0=低电平选通
    parameter SEL_FIRST       = 1,      // 级联顺序：1=先发位选后段码(DS→段码片→位选片)；0=先段码后位选
    parameter SEL_BASE        = 5       // 位选最低有效位：个位所在位（6位数码管=5；仅2管接Q0/Q1 则改 0）
) (
    input         clk,                // 系统时钟 50 MHz
    input         rst_n,              // 同步复位，低有效
    input  [7:0]  disp,               // 显示内容：disp[7:4]=十位 BCD，disp[3:0]=个位 BCD
    output reg    ds,                 // 串行数据  → 595 SER
    output reg    shcp,               // 移位时钟  → 595 SRCLK
    output reg    stcp                // 锁存时钟  → 595 RCLK
);

    localparam [7:0] SEL_ONE = (SEL_BASE == 0) ? 8'd2      : (8'd1 << SEL_BASE);
    localparam [7:0] SEL_TEN = (SEL_BASE <= 1) ? 8'd1      : (8'd1 << (SEL_BASE - 1));

    // ------------------------------------------------------------------
    // 共阴极段码表（段 a~g + dp，高电平点亮）
    // ------------------------------------------------------------------
    function [7:0] seg_code;
        input [3:0] d;
        begin
            case (d)
                4'd0: seg_code = 8'h3F;
                4'd1: seg_code = 8'h06;
                4'd2: seg_code = 8'h5B;
                4'd3: seg_code = 8'h4F;
                4'd4: seg_code = 8'h66;
                4'd5: seg_code = 8'h6D;
                4'd6: seg_code = 8'h7D;
                4'd7: seg_code = 8'h07;
                4'd8: seg_code = 8'h7F;
                4'd9: seg_code = 8'h6F;
                default: seg_code = 8'h00;
            endcase
        end
    endfunction

    reg [15:0] scan_cnt;              // 扫描间隔计数
    reg [4:0]  bit_cnt;               // 发送位计数 0..31（每 bit 2 拍）
    reg        phase;                 // 0=个位 1=十位
    reg [15:0] shift;                 // 待发送数据 {位选8位, 段码8位}
    reg [1:0]  state;

    // 位选：个位=bit(SEL_BASE)，十位=bit(SEL_BASE-1)（SEL_ACTIVE_HIGH=1 高选通，=0 低选通）
    wire [7:0] sel_raw  = (phase == 1'b0) ? SEL_ONE : SEL_TEN;
    wire [7:0] sel_code = SEL_ACTIVE_HIGH ? sel_raw : ~sel_raw;
    wire [7:0] seg_raw  = (phase == 1'b0) ? seg_code(disp[3:0]) : seg_code(disp[7:4]);
    wire [7:0] seg_cur  = SEG_ACTIVE_HIGH ? seg_raw : ~seg_raw;
    // 级联顺序：SEL_FIRST=1 时先发位选（数据流 DS→段码片→位选片）；=0 时先发段码
    wire [15:0] shift_w = SEL_FIRST ? {sel_code, seg_cur} : {seg_cur, sel_code};

    localparam IDLE  = 2'd0;
    localparam SEND  = 2'd1;
    localparam LATCH = 2'd2;

    always @(posedge clk) begin
        if (!rst_n) begin
            scan_cnt <= 16'd0;
            bit_cnt  <= 5'd0;
            phase    <= 1'b0;
            shift    <= 16'd0;
            state    <= IDLE;
            ds       <= 1'b0;
            shcp     <= 1'b0;
            stcp     <= 1'b0;
        end
        else begin
            case (state)
                IDLE: begin
                    shcp <= 1'b0;
                    stcp <= 1'b0;
                    if (scan_cnt == SCAN_CNT[15:0] - 16'd1) begin
                        scan_cnt <= 16'd0;
                        shift    <= shift_w;               // 数据 = {位选, 段码}（顺序由 SEL_FIRST 决定）
                        bit_cnt  <= 5'd0;
                        state    <= SEND;
                    end
                    else begin
                        scan_cnt <= scan_cnt + 16'd1;
                    end
                end

                SEND: begin
                    if (bit_cnt[0] == 1'b0) begin          // 偶数拍：数据就绪，SHCP 低
                        ds     <= shift[15 - (bit_cnt >> 1)];
                        shcp   <= 1'b0;
                        bit_cnt <= bit_cnt + 5'd1;
                    end
                    else begin                             // 奇数拍：SHCP 高 → 上升沿移入
                        shcp <= 1'b1;
                        if (bit_cnt == 5'd31) begin        // 16 位发完
                            bit_cnt <= 5'd0;
                            state   <= LATCH;
                        end
                        else begin
                            bit_cnt <= bit_cnt + 5'd1;
                        end
                    end
                end

                LATCH: begin                               // STCP 上升沿锁存，切换显示位
                    shcp  <= 1'b0;
                    stcp  <= 1'b1;
                    phase <= ~phase;
                    state <= IDLE;
                end
            endcase
        end
    end

endmodule
