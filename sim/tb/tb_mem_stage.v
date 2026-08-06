`timescale 1ns/1ps
// ============================================================================
// tb_mem_stage — MEM 级测试：双端口访存 + 冲突处理 + Store-to-Load 前递
// data.mem 初值: 0x800=11223344 0x804=AABBCCDD 0x808=55667788 0x80C=00FF00FF
// ============================================================================
module tb_mem_stage;
    reg clk = 0;
    always #10 clk = ~clk;

    reg  [31:0] ar0, rs20; reg mw0, mr0; reg [1:0] msz0;
    reg  [31:0] ar1, rs21; reg mw1, mr1; reg [1:0] msz1;
    reg  pair_valid;
    wire [31:0] mr0_out, mr1_out;
    integer err = 0;

    mem_stage #(.DMEM_ADDR_WIDTH(12), .DMEM_FILE("sim/asm/data.mem")) dut (
        .clk(clk),
        .alu_result_0(ar0), .rs2_data_0(rs20), .mem_write_0(mw0), .mem_read_0(mr0), .mem_size_0(msz0),
        .alu_result_1(ar1), .rs2_data_1(rs21), .mem_write_1(mw1), .mem_read_1(mr1), .mem_size_1(msz1),
        .pair_valid(pair_valid),
        .mem_rdata_0(mr0_out), .mem_rdata_1(mr1_out),
        .dmem_be_0(), .dmem_addr_0(), .dmem_wdata_0(), .dmem_be_1(), .dmem_addr_1(), .dmem_wdata_1()
    );

    task ck32;
        input [31:0] got, exp; input [7:0] tag;
        begin
            if (got !== exp) begin $display("[FAIL] %0s => %h expect %h", tag, got, exp); err=err+1; end
            else $display("[PASS] %0s => %h", tag, got);
        end
    endtask

    initial begin
        pair_valid=1; mw0=0; mr0=0; mw1=0; mr1=0; msz0=2'b10; msz1=2'b10;
        ar0=12'h800; ar1=12'h800; rs20=0; rs21=0;
        #30;
        // 初值读
        mr0=1; #1 ck32(mr0_out, 32'h11223344, "rd0@800");
        mr0=0; ar0=12'h804; mr0=1; #1 ck32(mr0_out, 32'hAABBCCDD, "rd0@804");
        mr0=0;

        // ---- pipe0 SW 写入, 下周期读回 ----
        mw0=1; ar0=12'h810; rs20=32'h12345678;
        @(posedge clk); #1 mw0=0;
        mr0=1; ar0=12'h810; #1 ck32(mr0_out, 32'h12345678, "sw+ld0@810");
        mr0=0;

        // ---- pipe1 SW 写入, 下周期 pipe0 读 ----
        mw1=1; ar1=12'h814; rs21=32'h0A0B0C0D;
        @(posedge clk); #1 mw1=0;
        mr0=1; ar0=12'h814; #1 ck32(mr0_out, 32'h0A0B0C0D, "sw1+ld0@814");
        mr0=0;

        // ---- Double Store 冲突: 同地址仅 pipe1 写 ----
        mw0=1; ar0=12'h820; rs20=32'hAAAAAAAA;
        mw1=1; ar1=12'h820; rs21=32'hBBBBBBBB;
        @(posedge clk); #1 mw0=0; mw1=0;
        mr0=1; ar0=12'h820; #1 ck32(mr0_out, 32'hBBBBBBBB, "dbl-store@820");
        mr0=0;

        // ---- Store-to-Load 前递 (SW→LW 同地址) ----
        mw0=1; ar0=12'h824; rs20=32'hCAFEBABE; mr0=0;
        mr1=1; ar1=12'h824;
        #1 ck32(mr1_out, 32'hCAFEBABE, "fwd-sw-lw@824");
        mw0=0; mr1=0;

        // ---- Store-to-Load 不同宽度 (SB→LW): 应为 0xAABBCCEE, 若零扩展则 0xEE (BUG) ----
        mw0=1; ar0=12'h804; rs20=32'h000000EE; msz0=2'b00;
        mr1=1; ar1=12'h804; msz1=2'b10;
        #1
            if (mr1_out === 32'hAABBCCEE) $display("[PASS] fwd-sb-lw diff-width => %h", mr1_out);
            else if (mr1_out === 32'h000000EE) begin
                $display("[FAIL] fwd-sb-lw diff-width => %h (零扩展, 应为 AABBCCEE)", mr1_out);
                err = err + 1;
            end else begin
                $display("[FAIL] fwd-sb-lw diff-width => %h", mr1_out); err = err + 1;
            end
        mw0=0; mr1=0; msz0=2'b10;

        // ---- SH→LW 不同宽度 (半字写 0x804 低半字=0xBBBB) ----
        mw0=1; ar0=12'h804; rs20=32'h0000BBBB; msz0=2'b01;
        mr1=1; ar1=12'h804; msz1=2'b10;
        #1
            if (mr1_out === 32'hAABB_BBBB) $display("[PASS] fwd-sh-lw diff-width => %h", mr1_out);
            else begin
                $display("[FAIL] fwd-sh-lw diff-width => %h (应为 AABBBBBB)", mr1_out); err = err + 1;
            end
        mw0=0; mr1=0; msz0=2'b10;

        // ---- Load(0)+Store(1) 同地址: pipe0 读旧值, 无冲突 ----
        mr0=1; ar0=12'h800; mw1=1; ar1=12'h800; rs21=32'hDEADBEEF;
        #1 ck32(mr0_out, 32'h11223344, "ld0+sw1@800");
        mr0=0; mw1=0;

        $display("=== MEM_STAGE: %0d ERRORS ===", err);
        $finish;
    end
endmodule
