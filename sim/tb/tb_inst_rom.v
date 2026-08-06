`timescale 1ns/1ps
// ============================================================================
// tb_inst_rom — 64-bit 取指测试
// 检查: 拼接方向 {inst@P+4, inst@P} / 程序头 / 程序尾 X 边界
// inst.mem 共 88 字 (word 0x00..0x57), 0xFFC 处 inst1 越界为 X
// ============================================================================
module tb_inst_rom;
    reg  [11:0] addr;
    wire [63:0] inst_data;
    integer err = 0;

    inst_rom #(.ADDR_WIDTH(12), .MEM_FILE("sim/asm/inst.mem")) dut (
        .addr(addr), .inst_data(inst_data)
    );

    task check_pair;
        input [31:0] exp0, exp1;
        begin
            if (inst_data[31:0] !== exp0 || inst_data[63:32] !== exp1) begin
                $display("[FAIL] addr=%h => inst0=%h inst1=%h expect inst0=%h inst1=%h",
                         addr, inst_data[31:0], inst_data[63:32], exp0, exp1);
                err = err + 1;
            end else
                $display("[PASS] addr=%h => inst0=%h inst1=%h", addr, inst_data[31:0], inst_data[63:32]);
        end
    endtask

    initial begin
        // 程序头: 0x000 = LUI x2,1 ; 0x004 = ADDI x2,x2,-2048
        addr = 12'h000; #1 check_pair(32'h00001137, 32'h80010113);
        // 0x004 = ADDI x2 ; 0x008 = ADDI x3,x0,30
        addr = 12'h004; #1 check_pair(32'h80010113, 32'h01E00193);
        // 0x158 = ADDI x31,x0,0x5A5 ; 0x15C = BEQ x0,x0,0 (程序尾)
        addr = 12'h158; #1 check_pair(32'h5A500F93, 32'h00000063);
        // 边界观察: 0x15C 处 inst1 = mem[0x58] 未初始化
        addr = 12'h15C; #1
            $display("[INFO] addr=15C inst0=%h inst1=%h (inst1 应为 X: 未初始化)", inst_data[31:0], inst_data[63:32]);
        // 越界观察: 0xFFC 处 inst1 = mem[0x400] 越界 X
        addr = 12'hFFC; #1
            $display("[INFO] addr=FFC inst0=%h inst1=%h (inst1 应为 X: 越界)", inst_data[31:0], inst_data[63:32]);
        $display("=== INST_ROM: %0d ERRORS ===", err);
        $finish;
    end
endmodule
