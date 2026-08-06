`timescale 1ns/1ps
// ============================================================================
// tb_alu — 全功能码组合测试（10 种 RISC-V 运算）
// ============================================================================
module tb_alu;
    reg  [31:0] a, b;
    reg  [3:0]  ctrl;
    wire [31:0] y;
    integer err = 0;

    alu #(.WIDTH(32)) dut (.alu_src1(a), .alu_src2(b), .alu_ctrl(ctrl), .alu_result(y));

    task check;
        input [31:0] exp;
        begin
            if (y !== exp) begin
                $display("[FAIL] ctrl=%h a=%h b=%h => %h expect %h", ctrl, a, b, y, exp);
                err = err + 1;
            end else
                $display("[PASS] ctrl=%h a=%h b=%h => %h", ctrl, a, b, y);
        end
    endtask

    initial begin
        // ADD/SUB
        a = 32'd30; b = 32'd12;
        ctrl = 4'b0000; #10 check(32'd42);
        ctrl = 4'b0001; #10 check(32'd18);
        // SLL 30<<12
        ctrl = 4'b0010; #10 check(32'd30 << 12);
        // SLT  30<12 (signed) => 0 ; SLTU 30<12 => 0
        ctrl = 4'b0011; #10 check(32'd0);
        ctrl = 4'b0100; #10 check(32'd0);
        // XOR -5^30 = 0xFFFFFFE5
        a = 32'hFFFFFFFB; b = 32'd30;
        ctrl = 4'b0101; #10 check(32'hFFFFFFE5);
        // SRL 30>>12 = 0
        a = 32'd30; b = 32'd12;
        ctrl = 4'b0110; #10 check(32'd0);
        // SRA -5>>12 = -1
        a = 32'hFFFFFFFB; b = 32'd12;
        ctrl = 4'b0111; #10 check(32'hFFFFFFFF);
        // OR 30|12 = 30 ; AND 30&12 = 12
        a = 32'd30; b = 32'd12;
        ctrl = 4'b1000; #10 check(32'd30);
        ctrl = 4'b1001; #10 check(32'd12);
        // 负比较
        a = 32'hFFFFFFFB; b = 32'd30;
        ctrl = 4'b0011; #10 check(32'd1);   // -5<30 => 1
        ctrl = 4'b0100; #10 check(32'd0);   // 0xFFFFFFFB < 30 (unsigned) => 0
        $display("=== ALU: %0d ERRORS ===", err);
        $finish;
    end
endmodule
