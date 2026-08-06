`timescale 1ns/1ps
// ============================================================================
// tb_wb_stage — 双写回测试：ALU/Load扩展/Jump Link/WAW
// ============================================================================
module tb_wb_stage;
    reg [31:0] pc_0, ar_0, mrd_0; reg [4:0] rd_0;
    reg rw_0; reg [1:0] mtr_0, msz_0; reg ms_0, jl_0;
    reg [31:0] pc_1, ar_1, mrd_1; reg [4:0] rd_1;
    reg rw_1; reg [1:0] mtr_1, msz_1; reg ms_1, jl_1;
    reg pair_valid;
    wire [31:0] d0, d1; wire [4:0] r0, r1; wire we0, we1;
    integer err = 0;

    wb_stage dut (
        .pc_0(pc_0), .alu_result_0(ar_0), .mem_rdata_0(mrd_0), .rd_0(rd_0), .reg_write_0(rw_0),
        .mem_to_reg_0(mtr_0), .mem_size_0(msz_0), .mem_sign_0(ms_0), .jump_link_0(jl_0),
        .pc_1(pc_1), .alu_result_1(ar_1), .mem_rdata_1(mrd_1), .rd_1(rd_1), .reg_write_1(rw_1),
        .mem_to_reg_1(mtr_1), .mem_size_1(msz_1), .mem_sign_1(ms_1), .jump_link_1(jl_1),
        .pair_valid(pair_valid),
        .wb_data_0(d0), .wb_data_1(d1), .wb_rd_0(r0), .wb_rd_1(r1), .wb_we_0(we0), .wb_we_1(we1)
    );

    task ck32;
        input [31:0] got, exp; input [7:0] tag;
        begin
            if (got !== exp) begin $display("[FAIL] %0s => %h expect %h", tag, got, exp); err=err+1; end
            else $display("[PASS] %0s => %h", tag, got);
        end
    endtask
    task ck1;
        input got, exp; input [7:0] tag;
        begin
            if (got !== exp) begin $display("[FAIL] %0s => %b expect %b", tag, got, exp); err=err+1; end
            else $display("[PASS] %0s => %b", tag, got);
        end
    endtask

    initial begin
        pair_valid=1; rw_0=1; rw_1=1;
        // ALU 结果写回
        pc_0=32'h0; ar_0=32'h2A; mrd_0=0; mtr_0=0; msz_0=2'b10; ms_0=0; jl_0=0;
        ar_1=32'h12; mtr_1=0;
        #1 ck32(d0, 32'h2A, "alu0"); ck32(d1, 32'h12, "alu1");

        // LW 字
        mtr_0=2'b01; mrd_0=32'h11223344;
        #1 ck32(d0, 32'h11223344, "lw");
        // LBU: 取低字节零扩展
        msz_0=2'b00; ms_0=0; ar_0=32'h0; mrd_0=32'h11223344;
        #1 ck32(d0, 32'h44, "lbu@0");
        // LB: 符号扩展
        ms_0=1;
        #1 ck32(d0, 32'h00000044, "lb@0");
        // LB 取 4th 字节 0x11
        ar_0=32'h3; mrd_0=32'h11223344; ms_0=0;
        #1 ck32(d0, 32'h11, "lbu@3");
        // LH 半字: addr=2 → 字节2-3 = 0x1122 (0x11223344 小端: addr0=0x44 addr1=0x33 addr2=0x22 addr3=0x11)
        msz_0=2'b01; ar_0=32'h2;
        #1 ck32(d0, 32'h00001122, "lhu@2");
        // LH 符号: addr=0 → 半字 0x3344, 符号位(bit15)=0 → 0x00003344
        msz_0=2'b01; ms_0=1; ar_0=32'h0; mrd_0=32'h11223344;
        #1 ck32(d0, 32'h00003344, "lh@0");

        // Jump Link: pipe0 pc+4 ; pipe1 pc+4 (pc_1 实为 ifid_pc_plus4)
        mtr_0=2'b10; jl_0=1; pc_0=32'h12C;
        mtr_1=2'b10; jl_1=1; pc_1=32'h130;
        #1 ck32(d0, 32'h130, "link0"); ck32(d1, 32'h134, "link1");

        // WAW: 同 rd=7 → we0 灭
        jl_0=0; jl_1=0; mtr_0=0; mtr_1=0;
        rd_0=5'd7; rd_1=5'd7;
        #1 ck1(we0, 1'b0, "waw-we0"); ck1(we1, 1'b1, "waw-we1");
        // 不同 rd → 双写
        rd_0=5'd7; rd_1=5'd8;
        #1 ck1(we0, 1'b1, "no-waw-we0"); ck1(we1, 1'b1, "no-waw-we1");

        // pair_valid=0 → pipe1 全灭
        pair_valid=0;
        #1 ck32(d1, 32'h0, "pair0-d1"); ck1(we1, 1'b0, "pair0-we1");
        $display("=== WB_STAGE: %0d ERRORS ===", err);
        $finish;
    end
endmodule
