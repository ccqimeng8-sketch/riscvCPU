`timescale 1ns/1ps
// ============================================================================
// tb_imm_gen — 6 种立即数格式测试（使用 inst.mem 中真实指令）
// ============================================================================
module tb_imm_gen;
    reg  [31:0] inst;
    wire [31:0] imm;
    integer err = 0;

    imm_gen dut (.inst(inst), .imm(imm));

    task check;
        input [31:0] exp;
        begin
            if (imm !== exp) begin
                $display("[FAIL] inst=%h => imm=%h expect %h", inst, imm, exp);
                err = err + 1;
            end else
                $display("[PASS] inst=%h => imm=%h", inst, imm);
        end
    endtask

    initial begin
        // U 型 LUI x2,1            → 0x00001000
        inst = 32'h00001137; #10 check(32'h00001000);
        // I 型 ADDI x2,x2,-2048    → 0xFFFFF800
        inst = 32'h80010113; #10 check(32'hFFFFF800);
        // I 型 LW x6,0(x2)         → 0
        inst = 32'h00012303; #10 check(32'h0);
        // I 型 JALR x1,x16,0       → 0
        inst = 32'h000800E7; #10 check(32'h0);
        // S 型 SW x6,16(x2)        → 16
        inst = 32'h00612823; #10 check(32'd16);
        // B 型 BEQ x24,x25,+8      → 8
        inst = 32'h019C0463; #10 check(32'd8);
        // B 型 BLT x12,x10,-4      → -4
        inst = 32'hFEA64EE3; #10 check(32'hFFFFFFFC);
        // U 型 LUI x29,0x12345     → 0x12345000
        inst = 32'h12345EB7; #10 check(32'h12345000);
        // U 型 AUIPC x30,2         → 0x2000
        inst = 32'h00002F17; #10 check(32'h00002000);
        // J 型 JAL x1,+8           → 8
        inst = 32'h008000EF; #10 check(32'd8);
        // J 型 JAL x1,-? 回跳      → (bck2) FEA64EE3 是 B 型, 无 J 负例; 用 JALR
        $display("=== IMM_GEN: %0d ERRORS ===", err);
        $finish;
    end
endmodule
