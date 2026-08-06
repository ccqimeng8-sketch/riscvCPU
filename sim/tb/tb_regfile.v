`timescale 1ns/1ps
// ============================================================================
// tb_regfile — 4R2W 双银行寄存器堆测试
// 验证: x0 恒 0 / 写读 / 双银行一致性 / WAW 覆盖 / 双写不同寄存器
// ============================================================================
module tb_regfile;
    reg clk = 0;
    always #10 clk = ~clk;

    reg  [4:0] ra1_0, ra2_0, ra1_1, ra2_1;
    wire [31:0] rd1_0, rd2_0, rd1_1, rd2_1;
    reg  we0, we1;
    reg  [4:0] wa0, wa1;
    reg  [31:0] wd0, wd1;
    integer err = 0;

    regfile dut (
        .clk(clk),
        .raddr1_0(ra1_0), .rdata1_0(rd1_0),
        .raddr2_0(ra2_0), .rdata2_0(rd2_0),
        .raddr1_1(ra1_1), .rdata1_1(rd1_1),
        .raddr2_1(ra2_1), .rdata2_1(rd2_1),
        .we0(we0), .waddr0(wa0), .wdata0(wd0),
        .we1(we1), .waddr1(wa1), .wdata1(wd1)
    );

    task check;
        input [31:0] got, exp;
        input [4:0]  r;
        input [7:0]  tag;
        begin
            if (got !== exp) begin
                $display("[FAIL] %0s x%0d => %h expect %h", tag, r, got, exp);
                err = err + 1;
            end else
                $display("[PASS] %0s x%0d => %h", tag, r, got);
        end
    endtask

    initial begin
        we0 = 0; we1 = 0; wa0 = 0; wa1 = 0; wd0 = 0; wd1 = 0;
        ra1_0 = 0; ra2_0 = 0; ra1_1 = 0; ra2_1 = 0;
        #30;
        // x0 恒 0
        ra1_0 = 5'd0; #1 check(rd1_0, 32'h0, 0, "read0");

        // 写 x1 = 0x1000 (we0)
        we0 = 1; wa0 = 5'd1; wd0 = 32'h00001000; we1 = 0;
        @(posedge clk); #1 we0 = 0;
        ra1_0 = 5'd1; #1 check(rd1_0, 32'h00001000, 1, "wb0");
        // 双银行: inst1 读口也能读到
        ra1_1 = 5'd1; #1 check(rd1_1, 32'h00001000, 1, "bank1");

        // 写 x2 = 0x2000 (we1)
        we1 = 1; wa1 = 5'd2; wd1 = 32'h00002000; we0 = 0;
        @(posedge clk); #1 we1 = 0;
        ra1_1 = 5'd2; #1 check(rd1_1, 32'h00002000, 2, "wb1");
        ra1_0 = 5'd2; #1 check(rd1_0, 32'h00002000, 2, "bank0");

        // 同周期双写不同寄存器 x3=0x33 / x4=0x44
        we0 = 1; wa0 = 5'd3; wd0 = 32'h33;
        we1 = 1; wa1 = 5'd4; wd1 = 32'h44;
        @(posedge clk); #1 we0 = 0; we1 = 0;
        ra1_0 = 5'd3; #1 check(rd1_0, 32'h33, 3, "dual0");
        ra1_1 = 5'd4; #1 check(rd1_1, 32'h44, 4, "dual1");

        // WAW: 同周期写同一 x5, we1 覆盖 we0
        we0 = 1; wa0 = 5'd5; wd0 = 32'hAAAAAAAA;
        we1 = 1; wa1 = 5'd5; wd1 = 32'hBBBBBBBB;
        @(posedge clk); #1 we0 = 0; we1 = 0;
        ra1_0 = 5'd5; #1 check(rd1_0, 32'hBBBBBBBB, 5, "waw");

        // =============================================================
        // 写优先（write-through）：写读同拍，组合读直接看到本拍写数据
        // =============================================================
        // we0 写 x6=0x7777，同一拍（沿前）组合读 x6 → 应直通 wdata0
        we0 = 1; wa0 = 5'd6; wd0 = 32'h00007777; we1 = 0;
        ra1_0 = 5'd6;
        #1 check(rd1_0, 32'h00007777, 6, "wt0");     // bank0 直通
        ra1_1 = 5'd6;
        #1 check(rd1_1, 32'h00007777, 6, "wt0b");    // bank1 直通
        @(posedge clk); #1 we0 = 0;                   // 提交写入
        ra1_0 = 5'd6; #1 check(rd1_0, 32'h00007777, 6, "wt0c"); // 沿后 bank 已更新

        // WAW + 写读同拍：we0/we1 写同一 x7，同拍读应得 wdata1（较新）
        we0 = 1; wa0 = 5'd7; wd0 = 32'hAAAAAAAA;
        we1 = 1; wa1 = 5'd7; wd1 = 32'hBBBBBBBB;
        ra1_0 = 5'd7;
        #1 check(rd1_0, 32'hBBBBBBBB, 7, "wtwaw");   // we1 优先直通
        @(posedge clk); #1 we0 = 0; we1 = 0;
        ra1_1 = 5'd7; #1 check(rd1_1, 32'hBBBBBBBB, 7, "wtwaw2");

        // 写 x0 被忽略 + 写读同拍：读 x0 恒 0（不直通写数据）
        we0 = 1; wa0 = 5'd0; wd0 = 32'hDEADBEEF; we1 = 0;
        ra1_0 = 5'd0;
        #1 check(rd1_0, 32'h0, 0, "wt0");            // x0 恒 0
        @(posedge clk); #1 we0 = 0;
        ra1_0 = 5'd0; #1 check(rd1_0, 32'h0, 0, "w0");

        $display("=== REGFILE: %0d ERRORS ===", err);
        $finish;
    end
endmodule
