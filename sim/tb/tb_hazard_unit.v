`timescale 1ns/1ps
// ============================================================================
// tb_hazard_unit — 冒险单元测试：4 源前递优先级 / Load-Use 暂停 / 冲刷
// ============================================================================
module tb_hazard_unit;
    reg  [4:0] idex_rs1_0, idex_rs2_0, idex_rd_0;
    reg        idex_mem_read_0;
    reg  [4:0] idex_rs1_1, idex_rs2_1, idex_rd_1;
    reg        idex_mem_read_1;
    reg  [4:0] ifid_rs1_0, ifid_rs2_0, ifid_rs1_1, ifid_rs2_1;
    reg        exmem_reg_write_0, exmem_mem_read_0;
    reg  [4:0] exmem_rd_0;
    reg        exmem_reg_write_1, exmem_mem_read_1;
    reg  [4:0] exmem_rd_1;
    reg        memwb_reg_write_0; reg [4:0] memwb_rd_0;
    reg        memwb_reg_write_1; reg [4:0] memwb_rd_1;
    reg        branch_taken;
    wire [2:0] fwd_a0, fwd_b0, fwd_a1, fwd_b1;
    wire stall, flush_ifid, flush_idex;

    // ---- 参考实现：直接内联引用全部信号（不用函数，避免 ModelSim
    //      对函数体内模块级信号不敏感的问题）----
    reg [2:0] ref_a0;
    always @(*) begin
        if (exmem_reg_write_1 && (exmem_rd_1 != 5'b0) && (exmem_rd_1 == idex_rs1_0) && !exmem_mem_read_1)
            ref_a0 = 3'b100;
        else if (exmem_reg_write_0 && (exmem_rd_0 != 5'b0) && (exmem_rd_0 == idex_rs1_0) && !exmem_mem_read_0)
            ref_a0 = 3'b011;
        else if (memwb_reg_write_1 && (memwb_rd_1 != 5'b0) && (memwb_rd_1 == idex_rs1_0))
            ref_a0 = 3'b010;
        else if (memwb_reg_write_0 && (memwb_rd_0 != 5'b0) && (memwb_rd_0 == idex_rs1_0))
            ref_a0 = 3'b001;
        else
            ref_a0 = 3'b000;
    end
    integer err = 0;

    hazard_unit dut (
        .idex_rs1_0(idex_rs1_0), .idex_rs2_0(idex_rs2_0), .idex_rd_0(idex_rd_0), .idex_mem_read_0(idex_mem_read_0),
        .idex_rs1_1(idex_rs1_1), .idex_rs2_1(idex_rs2_1), .idex_rd_1(idex_rd_1), .idex_mem_read_1(idex_mem_read_1),
        .ifid_rs1_0(ifid_rs1_0), .ifid_rs2_0(ifid_rs2_0), .ifid_rs1_1(ifid_rs1_1), .ifid_rs2_1(ifid_rs2_1),
        .exmem_reg_write_0(exmem_reg_write_0), .exmem_mem_read_0(exmem_mem_read_0), .exmem_rd_0(exmem_rd_0),
        .exmem_reg_write_1(exmem_reg_write_1), .exmem_mem_read_1(exmem_mem_read_1), .exmem_rd_1(exmem_rd_1),
        .memwb_reg_write_0(memwb_reg_write_0), .memwb_rd_0(memwb_rd_0),
        .memwb_reg_write_1(memwb_reg_write_1), .memwb_rd_1(memwb_rd_1),
        .branch_taken(branch_taken),
        .forward_a0(fwd_a0), .forward_b0(fwd_b0), .forward_a1(fwd_a1), .forward_b1(fwd_b1),
        .stall(stall), .flush_ifid(flush_ifid), .flush_idex(flush_idex)
    );

    task ck3;
        input [2:0] got, exp; input [7:0] tag;
        begin
            if (got !== exp || ref_a0 !== got) begin
                $display("[FAIL] %0s => %b expect %b ref=%b (rs1=%0d xm1:w=%b r=%0d m=%b xm0:w=%b r=%0d m=%b mwb1:w=%b r=%0d mwb0:w=%b r=%0d)",
                         tag, got, exp, ref_a0,
                         idex_rs1_0,
                         exmem_reg_write_1, exmem_rd_1, exmem_mem_read_1,
                         exmem_reg_write_0, exmem_rd_0, exmem_mem_read_0,
                         memwb_reg_write_1, memwb_rd_1,
                         memwb_reg_write_0, memwb_rd_0);
                err = err + 1;
            end else
                $display("[PASS] %0s => %b", tag, got);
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
        // 清空
        idex_rs1_0=5'd0; idex_rs2_0=5'd0; idex_rd_0=5'd0; idex_mem_read_0=0;
        idex_rs1_1=5'd0; idex_rs2_1=5'd0; idex_rd_1=5'd0; idex_mem_read_1=0;
        ifid_rs1_0=0; ifid_rs2_0=0; ifid_rs1_1=0; ifid_rs2_1=0;
        exmem_reg_write_0=0; exmem_mem_read_0=0; exmem_rd_0=0;
        exmem_reg_write_1=0; exmem_mem_read_1=0; exmem_rd_1=0;
        memwb_reg_write_0=0; memwb_rd_0=0; memwb_reg_write_1=0; memwb_rd_1=0;
        branch_taken=0;
        #1;

        // ---- 前递优先级 ----
        // 无匹配 → 000
        idex_rs1_0=5'd5; exmem_rd_1=5'd1; exmem_rd_0=5'd2; memwb_rd_1=5'd3; memwb_rd_0=5'd4;
        #1 ck3(fwd_a0, 3'b000, "fwd-none");
        // 仅 MEM/WB_0
        memwb_reg_write_0=1; memwb_rd_0=5'd5; #1 ck3(fwd_a0, 3'b001, "fwd-mwb0");
        // MEM/WB_1 优先于 MEM/WB_0
        memwb_reg_write_1=1; memwb_rd_1=5'd5; #1 ck3(fwd_a0, 3'b010, "fwd-mwb1");
        // EX/MEM_0 优先
        exmem_reg_write_0=1; exmem_rd_0=5'd5; #1 ck3(fwd_a0, 3'b011, "fwd-xm0");
        // EX/MEM_1 最优先
        exmem_reg_write_1=1; exmem_rd_1=5'd5; #1 ck3(fwd_a0, 3'b100, "fwd-xm1");

        // ---- EX/MEM Load 不参与前递 → 落到 MEM/WB_1 ----
        // （先清 exmem_0，隔离仅测 exmem_1 是 Load 的情形）
        exmem_reg_write_0=0; exmem_rd_0=5'd2;
        exmem_mem_read_1=1; #1 ck3(fwd_a0, 3'b010, "fwd-load-excl");
        exmem_mem_read_1=0; exmem_reg_write_1=0; exmem_rd_1=5'd1;
        memwb_reg_write_1=0; memwb_rd_1=5'd3;

        // ---- EX/MEM_0 是 Load → 该源被排除, 回落到 MEM/WB_0 ----
        exmem_reg_write_0=1; exmem_mem_read_0=1; exmem_rd_0=5'd5;
        #1 ck3(fwd_a0, 3'b001, "fwd-xm0-load-excl");
        exmem_mem_read_0=0; exmem_reg_write_0=0; exmem_rd_0=5'd2;

        // ---- rd=0 不匹配 ----
        memwb_rd_0=5'd0; memwb_reg_write_0=1; #1 ck3(fwd_a0, 3'b000, "fwd-rd0");

        // ---- Load-Use 暂停 ----
        // EX pipe0 Load rd=8, ID 用 rs1=8
        idex_mem_read_0=1; idex_rd_0=5'd8; ifid_rs1_0=5'd8; ifid_rs2_0=5'd0; ifid_rs1_1=5'd0; ifid_rs2_1=5'd0;
        #1 ck1(stall, 1'b1, "loaduse-p0-rs1");
        ifid_rs1_0=5'd0; ifid_rs2_0=5'd8; #1 ck1(stall, 1'b1, "loaduse-p0-rs2");
        // EX pipe1 Load rd=9, ID 任一路使用
        ifid_rs2_0=5'd0; idex_mem_read_0=0; idex_rd_0=0;
        idex_mem_read_1=1; idex_rd_1=5'd9; ifid_rs1_1=5'd9; #1 ck1(stall, 1'b1, "loaduse-p1-rs1");
        // 无匹配 → 0
        ifid_rs1_1=5'd0; idex_mem_read_1=0; #1 ck1(stall, 1'b0, "loaduse-none");

        // ---- 冲刷 ----
        branch_taken=1;
        #1 ck1(flush_ifid, 1'b1, "flush-ifid"); ck1(flush_idex, 1'b1, "flush-idex");
        branch_taken=0;
        // stall 时 flush_idex 置位, flush_ifid 不置位
        idex_mem_read_0=1; idex_rd_0=5'd8; ifid_rs2_0=5'd8;
        #1 ck1(stall, 1'b1, "stall-set"); ck1(flush_ifid, 1'b0, "stall-no-flush-ifid"); ck1(flush_idex, 1'b1, "stall-flush-idex");
        $display("=== HAZARD_UNIT: %0d ERRORS ===", err);
        $finish;
    end
endmodule
