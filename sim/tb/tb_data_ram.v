`timescale 1ns/1ps
// ============================================================================
// tb_data_ram — True Dual-Port 数据存储器测试
// data.mem: 0x800=11223344 0x804=AABBCCDD 0x808=55667788 0x80C=00FF00FF
// 验证: 初值 / 端口A写读 / 端口B写读 / 字节使能 / 双口同地址
// ============================================================================
module tb_data_ram;
    reg clk = 0;
    always #10 clk = ~clk;

    reg  we_a, we_b;
    reg  [3:0] be_a, be_b;
    reg  [11:0] addr_a, addr_b;
    reg  [31:0] wd_a, wd_b;
    wire [31:0] rd_a, rd_b;
    integer err = 0;

    data_ram #(.ADDR_WIDTH(12), .MEM_FILE("sim/asm/data.mem")) dut (
        .clk(clk),
        .we_a(we_a), .be_a(be_a), .addr_a(addr_a), .wdata_a(wd_a), .rdata_a(rd_a),
        .we_b(we_b), .be_b(be_b), .addr_b(addr_b), .wdata_b(wd_b), .rdata_b(rd_b)
    );

    task check;
        input [31:0] got, exp;
        input [7:0] tag;
        begin
            if (got !== exp) begin
                $display("[FAIL] %0s => %h expect %h", tag, got, exp);
                err = err + 1;
            end else
                $display("[PASS] %0s => %h", tag, got);
        end
    endtask

    initial begin
        we_a = 0; we_b = 0; be_a = 4'hF; be_b = 4'hF;
        addr_a = 12'h800; addr_b = 12'h800; wd_a = 0; wd_b = 0;
        #30;
        // 初值读 (组合)
        #1 check(rd_a, 32'h11223344, "initA@800");
        addr_b = 12'h804; #1 check(rd_b, 32'hAABBCCDD, "initB@804");

        // 端口 A 写 SW: 0x810 = 0x5566_7788
        we_a = 1; addr_a = 12'h810; wd_a = 32'h55667788;
        @(posedge clk); #1 we_a = 0;
        #1 check(rd_a, 32'h55667788, "wrA@810");

        // 端口 B 写 SW: 0x814 = 0x1234_5678
        we_b = 1; addr_b = 12'h814; wd_b = 32'h12345678;
        @(posedge clk); #1 we_b = 0;
        addr_a = 12'h814; #1 check(rd_a, 32'h12345678, "wrB@814");

        // 端口 A 整字写清零 0x818（该地址无初值，先清 0 便于字节/半字测试）
        we_a = 1; addr_a = 12'h818; wd_a = 32'h0; be_a = 4'hF;
        @(posedge clk); #1 we_a = 0;
        #1 check(rd_a, 32'h00000000, "clr@818");

        // 端口 A 字节写 SB: 0x818 仅低字节 0xAB
        we_a = 1; addr_a = 12'h818; wd_a = 32'h000000AB; be_a = 4'b0001;
        @(posedge clk); #1 we_a = 0; be_a = 4'hF;
        #1 check(rd_a, 32'h000000AB, "sbA@818");
        // 半字写: 0x818 高半字(字节2-3)写 0xCDCD → 0xCDCD00AB
        we_a = 1; addr_a = 12'h818; wd_a = 32'hCDCDCDCD; be_a = 4'b1100;
        @(posedge clk); #1 we_a = 0; be_a = 4'hF;
        #1 check(rd_a, 32'hCDCD00AB, "shA@818");

        // 双口同地址同时写 (行为不确定, 仅记录)
        we_a = 1; addr_a = 12'h81C; wd_a = 32'hAAAAAAAA;
        we_b = 1; addr_b = 12'h81C; wd_b = 32'hBBBBBBBB;
        @(posedge clk); #1 we_a = 0; we_b = 0;
        addr_a = 12'h81C; #1
            $display("[INFO] dual same-addr write => %h (A=AAAAAAA, B=BBBBBBBB 谁赢取决于执行序)", rd_a);

        $display("=== DATA_RAM: %0d ERRORS ===", err);
        $finish;
    end
endmodule
