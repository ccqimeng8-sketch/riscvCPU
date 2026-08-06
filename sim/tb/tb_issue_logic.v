`timescale 1ns/1ps
// ============================================================================
// tb_issue_logic — 指令配对检查测试
// 验证: 双非控制配对 / inst0 或 inst1 为控制 → 不配对 / RAW / WAW
// ============================================================================
module tb_issue_logic;
    reg  reg_write_0, branch_0, jump_0, jalr_0;
    reg  [4:0] rd_0;
    reg  reg_write_1, branch_1, jump_1, jalr_1;
    reg  [4:0] rd_1, rs1_1, rs2_1;
    wire pair_valid;
    integer err = 0;

    issue_logic dut (
        .reg_write_0(reg_write_0), .rd_0(rd_0), .branch_0(branch_0), .jump_0(jump_0), .jalr_0(jalr_0),
        .reg_write_1(reg_write_1), .rd_1(rd_1), .rs1_1(rs1_1), .rs2_1(rs2_1),
        .branch_1(branch_1), .jump_1(jump_1), .jalr_1(jalr_1),
        .pair_valid(pair_valid)
    );

    task ck;
        input exp;
        input [7:0] tag;
        begin
            if (pair_valid !== exp) begin
                $display("[FAIL] %0s: pair_valid=%b expect %b", tag, pair_valid, exp);
                err = err + 1;
            end else
                $display("[PASS] %0s: pair_valid=%b", tag, pair_valid);
        end
    endtask

    initial begin
        // 1) 普通双写指令, 无依赖 → 可配对
        reg_write_0=1; rd_0=5'd1; branch_0=0; jump_0=0; jalr_0=0;
        reg_write_1=1; rd_1=5'd2; rs1_1=5'd3; rs2_1=5'd4; branch_1=0; jump_1=0; jalr_1=0;
        #1 ck(1'b1, "no-hazard");

        // 2) inst0 是控制转移 → 不配对
        branch_0=1; #1 ck(1'b0, "inst0-branch");
        branch_0=0; jump_0=1; #1 ck(1'b0, "inst0-jump");
        jump_0=0; jalr_0=1; #1 ck(1'b0, "inst0-jalr");
        jalr_0=0;

        // 3) inst1 是控制转移 → 不配对 (inst1 将被丢弃, 仅发 inst0)
        branch_1=1; #1 ck(1'b0, "inst1-branch");
        branch_1=0; jump_1=1; #1 ck(1'b0, "inst1-jump");
        jump_1=0; jalr_1=1; #1 ck(1'b0, "inst1-jalr");
        jalr_1=0;

        // 4) RAW: inst0 写 rd_1=5 被 inst1 用作 rs1 → 不配对
        reg_write_0=1; rd_0=5'd5; rs1_1=5'd5; rs2_1=5'd4;
        #1 ck(1'b0, "raw-rs1");
        // rs2 依赖
        rs1_1=5'd3; rs2_1=5'd5; #1 ck(1'b0, "raw-rs2");
        // 无依赖
        rs1_1=5'd3; rs2_1=5'd4; rd_0=5'd5; #1 ck(1'b1, "no-raw");

        // 5) WAW: 同 rd 非零 → 不配对
        rd_1=5'd5; #1 ck(1'b0, "waw");
        rd_1=5'd6; #1 ck(1'b1, "no-waw");

        // 6) rd_0 = 0 不构成 RAW/WAW
        rd_0=5'd0; rs1_1=5'd0; rs2_1=5'd6; rd_1=5'd6;
        #1 ck(1'b1, "rd0-ignore");

        $display("=== ISSUE_LOGIC: %0d ERRORS ===", err);
        $finish;
    end
endmodule
