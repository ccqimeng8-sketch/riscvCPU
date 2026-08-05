// ============================================================================
// Module : tb_seg_595
// Description: seg_595 全组合自检 Testbench（对齐正点原子 X9 数码管：共阳、
//              位选高有效、bit5=个位、先发位选后段码）。
//              软件模拟 74HC595 移位链（SHCP 上升沿移入 DS），STCP 锁存时比对
//              16 位数据。同时例化 4 种参数组合，验证参数化逻辑均正确。
// ============================================================================
`timescale 1ns / 1ps

module tb_seg_595;

    reg         clk;
    reg         rst_n;
    reg  [7:0]  disp;                  // {十位, 个位} BCD = 0x57 → 显示 57

    initial clk = 1'b0;
    always #10 clk = ~clk;             // 50MHz

    // ---------- DUT1：默认（共阳/位选高/先位选/bit5=个位） ----------
    wire d1_ds, d1_shcp, d1_stcp;
    seg_595 #(.SCAN_CNT(50), .SEG_ACTIVE_HIGH(0), .SEL_ACTIVE_HIGH(1), .SEL_FIRST(1), .SEL_BASE(5)) u_d1 (
        .clk(clk), .rst_n(rst_n), .disp(disp), .ds(d1_ds), .shcp(d1_shcp), .stcp(d1_stcp));

    // ---------- DUT2：共阴（段码反相） ----------
    wire d2_ds, d2_shcp, d2_stcp;
    seg_595 #(.SCAN_CNT(50), .SEG_ACTIVE_HIGH(1), .SEL_ACTIVE_HIGH(1), .SEL_FIRST(1), .SEL_BASE(5)) u_d2 (
        .clk(clk), .rst_n(rst_n), .disp(disp), .ds(d2_ds), .shcp(d2_shcp), .stcp(d2_stcp));

    // ---------- DUT3：级联顺序相反（先段码后位选） ----------
    wire d3_ds, d3_shcp, d3_stcp;
    seg_595 #(.SCAN_CNT(50), .SEG_ACTIVE_HIGH(0), .SEL_ACTIVE_HIGH(1), .SEL_FIRST(0), .SEL_BASE(5)) u_d3 (
        .clk(clk), .rst_n(rst_n), .disp(disp), .ds(d3_ds), .shcp(d3_shcp), .stcp(d3_stcp));

    // ---------- DUT4：位选反相（低选通） ----------
    wire d4_ds, d4_shcp, d4_stcp;
    seg_595 #(.SCAN_CNT(50), .SEG_ACTIVE_HIGH(0), .SEL_ACTIVE_HIGH(0), .SEL_FIRST(1), .SEL_BASE(5)) u_d4 (
        .clk(clk), .rst_n(rst_n), .disp(disp), .ds(d4_ds), .shcp(d4_shcp), .stcp(d4_stcp));

    // ---------- 移位链模型 + 锁存校验（逐 DUT） ----------
    // 发送顺序 sel[7..0],seg[7..0]（SEL_FIRST=1）→ model = {sel, seg}
    // disp=0x57：个位7、十位5；共阳段码：7→~0x07=0xF8，5→~0x6D=0x92
    // 位选：个位 bit5=0x20，十位 bit4=0x10

    reg [15:0] m1, m2, m3, m4;
    integer    fc1, fc2, fc3, fc4;
    integer    err1, err2, err3, err4;

    always @(posedge d1_shcp) m1 <= {m1[14:0], d1_ds};
    always @(posedge d1_stcp) begin
        fc1 = fc1 + 1;
        case (fc1 % 2)
            1: if (m1 !== 16'h20F8) begin $display("D1 FAIL f%0d: %04h exp 20F8", fc1, m1); err1 = err1 + 1; end
            0: if (m1 !== 16'h1092) begin $display("D1 FAIL f%0d: %04h exp 1092", fc1, m1); err1 = err1 + 1; end
        endcase
    end

    always @(posedge d2_shcp) m2 <= {m2[14:0], d2_ds};
    always @(posedge d2_stcp) begin
        fc2 = fc2 + 1;
        case (fc2 % 2)
            1: if (m2 !== 16'h2007) begin $display("D2 FAIL f%0d: %04h exp 2007", fc2, m2); err2 = err2 + 1; end
            0: if (m2 !== 16'h106D) begin $display("D2 FAIL f%0d: %04h exp 106D", fc2, m2); err2 = err2 + 1; end
        endcase
    end

    always @(posedge d3_shcp) m3 <= {m3[14:0], d3_ds};
    always @(posedge d3_stcp) begin
        fc3 = fc3 + 1;
        case (fc3 % 2)
            1: if (m3 !== 16'hF820) begin $display("D3 FAIL f%0d: %04h exp F820", fc3, m3); err3 = err3 + 1; end
            0: if (m3 !== 16'h9210) begin $display("D3 FAIL f%0d: %04h exp 9210", fc3, m3); err3 = err3 + 1; end
        endcase
    end

    always @(posedge d4_shcp) m4 <= {m4[14:0], d4_ds};
    always @(posedge d4_stcp) begin
        fc4 = fc4 + 1;
        case (fc4 % 2)
            1: if (m4 !== 16'hDFF8) begin $display("D4 FAIL f%0d: %04h exp DFF8", fc4, m4); err4 = err4 + 1; end
            0: if (m4 !== 16'hEF92) begin $display("D4 FAIL f%0d: %04h exp EF92", fc4, m4); err4 = err4 + 1; end
        endcase
    end

    // ---------- 驱动与结束 ----------
    initial begin
        rst_n = 1'b0;
        disp  = 8'h57;
        m1 = 16'h0; m2 = 16'h0; m3 = 16'h0; m4 = 16'h0;
        fc1 = 0; fc2 = 0; fc3 = 0; fc4 = 0;
        err1 = 0; err2 = 0; err3 = 0; err4 = 0;
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        #100_000;                        // 约 50 帧
        if (err1 + err2 + err3 + err4 == 0)
            $display("  ==== seg_595 全组合 ALL TESTS PASSED (D1:%0d D2:%0d D3:%0d D4:%0d) ====", fc1, fc2, fc3, fc4);
        else
            $display("  ==== seg_595 ERRORS: D1:%0d D2:%0d D3:%0d D4:%0d ====", err1, err2, err3, err4);
        $finish;
    end

endmodule
