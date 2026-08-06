`timescale 1ns/1ps
// ============================================================================
// tb_if_pair_check — IF 级组合配对检查测试
// 验证: 与 issue_logic 一致的配对条件，且 rs1/rs2/rd 清零规则复刻 id_stage
//      - 双写不同寄存器 → 配对
//      - inst0/inst1 为控制转移（branch/jump/jalr）→ 不配对
//      - RAW / WAW within pair → 不配对
//      - OPIMM/Load 的 rs2、JAL/LUI/AUIPC/FENCE/非法 的 rs1/rs2、Store/Branch 的 rd 清零
// ============================================================================
module tb_if_pair_check;
    reg  [63:0] inst_data;
    wire pair_valid;
    integer err = 0;

    if_pair_check dut (
        .inst_data (inst_data),
        .pair_valid(pair_valid)
    );

    task ck;
        input [63:0] data;
        input        exp;
        input [15:0] tag;
        begin
            inst_data = data;
            #1;
            if (pair_valid !== exp) begin
                $display("[FAIL] %0s: inst_data=%016h pair_valid=%b expect %b",
                         tag, data, pair_valid, exp);
                err = err + 1;
            end else
                $display("[PASS] %0s: pair_valid=%b", tag, pair_valid);
        end
    endtask

    initial begin
        // 指令编码参考（inst_data = {inst1, inst0}）
        // addi x3,x0,30=01e00193  addi x4,x0,12=00c00213  lui x2,0x1=00001137
        // addi x2,x2,-0x800=80010113  addi x7,x0,7=00700393  addi x8,x0,8=00800413
        // addi x10,x0,8=00800513  beq x24,x25,8=019c0463   beq x24,x25,0=019c0063
        // jal x1,0=000000ef  jalr x1,x0,0=000000e7  jalr x2,x1,0=000090e7
        // addi x5,x0,1=00100293  addi x5,x0,2=00200293  addi x5,x0,7=00700293
        // sw x5,0(x2)=00512023  sw x1,0(x2)=00112023  addi x6,x5,1=00128313
        // addi x1,x0,1=00100093  addi x2,x0,5=00500113  lui x1,0x1=000010b7
        // lui x5,0x1=000012b7  auipc x16,0=00000817  lw x2,0(x1)=0000a103
        // lw x2,5(x0)=00502203  addi x6,x0,5=00500313  fence=0000000f

        // 1) 双写不同寄存器，无依赖 → 配对
        ck(64'h00c0021301e00193, 1'b1, "no-hazard");
        ck(64'h0080041300700393, 1'b1, "addi-addi");

        // 2) RAW within pair：lui x2 写 x2，addi x2,x2 读 x2 → 不配对
        ck(64'h8001011300001137, 1'b0, "raw-x2");

        // 3) inst0 是控制转移 → 不配对
        ck(64'h01e00193019c0063, 1'b0, "inst0-beq");
        ck(64'h01e00193000000ef, 1'b0, "inst0-jal");
        ck(64'h01e00193000000e7, 1'b0, "inst0-jalr");

        // 4) inst1 是控制转移 → 不配对
        ck(64'h019c006301e00193, 1'b0, "inst1-beq");
        ck(64'h000000ef01e00193, 1'b0, "inst1-jal");
        ck(64'h000090e700100093, 1'b0, "inst1-jalr");

        // 5) RAW：inst0 写 x5 被 inst1（sw）用作 rs2 → 不配对
        ck(64'h0051202300700293, 1'b0, "raw-store-rs2");
        // RAW：inst0 写 x5 被 inst1（addi）用作 rs1 → 不配对
        ck(64'h0012831300700293, 1'b0, "raw-opimm-rs1");

        // 6) WAW：同 rd x5 → 不配对
        ck(64'h0020029300100293, 1'b0, "waw");

        // 7) inst0 为 STORE（rd 清零）→ 不构成 RAW/WAW，可配对
        ck(64'h0010019300112023, 1'b1, "store-rd0");

        // 8) OPIMM 作为 inst1：rs2 清零，即使原始位域 rs2 字段 = x5 也不误判 RAW
        ck(64'h0050031300700293, 1'b1, "opimm-rs2-zero");
        // LOAD 作为 inst1：rs2 清零
        ck(64'h0050220300700293, 1'b1, "load-rs2-zero");
        // LUI 作为 inst1：rs1/rs2 清零
        ck(64'h000012b700100093, 1'b1, "lui-rs-zero");
        // FENCE 作为 inst1：rs1/rs2 清零
        ck(64'h0000000f00100093, 1'b1, "fence-rs-zero");
        // 非法指令作为 inst1：rs1/rs2 清零（默认分支）
        ck(64'h0000007f00100093, 1'b1, "illegal-rs-zero");

        // 9) inst1 读 x1，inst0 写 x1 → RAW（LOAD 保留 rs1）
        ck(64'h0000a10300100093, 1'b0, "raw-load-rs1");
        // 无依赖（inst1 只读 x0）→ 配对
        ck(64'h00500113000010b7, 1'b1, "lui-no-raw");
        ck(64'h0050011300000817, 1'b1, "auipc-no-raw");

        // 10) 全零（NOP/NOP）→ 配对
        ck(64'h0000000000000000, 1'b1, "zeros");

        // 11) 回归场景：beq（ctrl）与 addi x10 同对 → 不配对（PC 只 +4）
        ck(64'h00800513019c0463, 1'b0, "regr-beq-addi");

        $display("=== IF_PAIR_CHECK: %0d ERRORS ===", err);
        $finish;
    end
endmodule
