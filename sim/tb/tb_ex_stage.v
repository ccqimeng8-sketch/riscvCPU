`timescale 1ns/1ps
// ============================================================================
// tb_ex_stage — EX 级测试：双 ALU + 前递 5 选 1 + 分支判定 + 跳转目标
// ============================================================================
module tb_ex_stage;
    // Pipe 0 输入
    reg  [31:0] pc_0, rs1_0, rs2_0, imm_0;
    reg  [4:0]  rd_0;
    reg  [2:0]  funct3_0;
    reg  reg_write_0, alu_src_0, alu_src1_pc_0, jalr_0;
    reg  [3:0]  alu_ctrl_0;
    reg  mem_read_0, mem_write_0, branch_0, jump_0, jump_link_0;
    reg  [1:0]  mem_to_reg_0, mem_size_0;
    reg  mem_sign_0;
    // Pipe 1 输入
    reg  [31:0] pc_1, rs1_1, rs2_1, imm_1;
    reg  [4:0]  rd_1;
    reg  [2:0]  funct3_1;
    reg  reg_write_1, alu_src_1, alu_src1_pc_1;
    reg  [3:0]  alu_ctrl_1;
    reg  mem_read_1, mem_write_1;
    reg  [1:0]  mem_to_reg_1, mem_size_1;
    reg  mem_sign_1;
    reg  pair_valid;
    reg  [2:0]  fwd_a0, fwd_b0, fwd_a1, fwd_b1;
    reg  [31:0] ex_mem_r0, ex_mem_r1, mem_wb_d0, mem_wb_d1;
    // 输出
    wire [31:0] alu_r0, s1f0, s2f0, pc_target, alu_r1, s1f1, s2f1;
    wire [31:0] rs2_o1;
    wire [4:0]  rd_o1;
    wire        rw_o1;
    wire branch_taken;
    integer err = 0;

    ex_stage dut (
        .pc_0(pc_0), .rs1_0(rs1_0), .rs2_0(rs2_0), .imm_0(imm_0), .rd_0(rd_0), .funct3_0(funct3_0),
        .reg_write_0(reg_write_0), .alu_src_0(alu_src_0), .alu_src1_pc_0(alu_src1_pc_0), .jalr_0(jalr_0),
        .alu_ctrl_0(alu_ctrl_0), .mem_read_0(mem_read_0), .mem_write_0(mem_write_0),
        .mem_to_reg_0(mem_to_reg_0), .mem_size_0(mem_size_0), .mem_sign_0(mem_sign_0),
        .branch_0(branch_0), .jump_0(jump_0), .jump_link_0(jump_link_0),
        .pc_1(pc_1), .rs1_1(rs1_1), .rs2_1(rs2_1), .imm_1(imm_1), .rd_1(rd_1), .funct3_1(funct3_1),
        .reg_write_1(reg_write_1), .alu_src_1(alu_src_1), .alu_src1_pc_1(alu_src1_pc_1), .jalr_1(1'b0),
        .alu_ctrl_1(alu_ctrl_1), .mem_read_1(mem_read_1), .mem_write_1(mem_write_1),
        .mem_to_reg_1(mem_to_reg_1), .mem_size_1(mem_size_1), .mem_sign_1(mem_sign_1),
        .branch_1(1'b0), .jump_1(1'b0), .jump_link_1(1'b0),
        .pair_valid(pair_valid),
        .forward_a0(fwd_a0), .forward_b0(fwd_b0), .forward_a1(fwd_a1), .forward_b1(fwd_b1),
        .ex_mem_alu_result_0(ex_mem_r0), .ex_mem_alu_result_1(ex_mem_r1),
        .mem_wb_wdata_0(mem_wb_d0), .mem_wb_wdata_1(mem_wb_d1),
        .alu_result_0(alu_r0), .src1_fwd_0(s1f0), .src2_fwd_0(s2f0),
        .pc_target(pc_target), .branch_taken(branch_taken),
        .rs2_out_0(), .rd_out_0(), .reg_write_out_0(), .mem_read_out_0(), .mem_write_out_0(),
        .mem_to_reg_out_0(), .mem_size_out_0(), .mem_sign_out_0(), .jump_link_out_0(), .pc_out_0(),
        .alu_result_1(alu_r1), .src1_fwd_1(s1f1), .src2_fwd_1(s2f1),
        .rs2_out_1(rs2_o1), .rd_out_1(rd_o1), .reg_write_out_1(rw_o1), .mem_read_out_1(), .mem_write_out_1(),
        .mem_to_reg_out_1(), .mem_size_out_1(), .mem_sign_out_1(), .jump_link_out_1(), .pc_out_1(),
        .pair_valid_out()
    );

    task ck32;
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
        // 默认清空
        pair_valid=1; fwd_a0=0; fwd_b0=0; fwd_a1=0; fwd_b1=0;
        pc_0=0; rs1_0=0; rs2_0=0; imm_0=0; rd_0=0; funct3_0=0;
        reg_write_0=0; alu_src_0=0; alu_src1_pc_0=0; jalr_0=0; alu_ctrl_0=0;
        mem_read_0=0; mem_write_0=0; branch_0=0; jump_0=0; jump_link_0=0;
        pc_1=0; rs1_1=0; rs2_1=0; imm_1=0; rd_1=0;
        reg_write_1=0; alu_src_1=0; alu_src1_pc_1=0; alu_ctrl_1=0;
        mem_read_1=0; mem_write_1=0;
        ex_mem_r0=0; ex_mem_r1=0; mem_wb_d0=0; mem_wb_d1=0;
        #1;

        // ---- 前递 5 选 1 ----
        rs1_0 = 32'h99999999;
        fwd_a0 = 3'b000; #1 ck32(s1f0, 32'h99999999, "fwd-none");
        fwd_a0 = 3'b001; mem_wb_d0 = 32'h11111111; #1 ck32(s1f0, 32'h11111111, "fwd-mwb0");
        fwd_a0 = 3'b010; mem_wb_d1 = 32'h22222222; #1 ck32(s1f0, 32'h22222222, "fwd-mwb1");
        fwd_a0 = 3'b011; ex_mem_r0 = 32'h33333333; #1 ck32(s1f0, 32'h33333333, "fwd-xm0");
        fwd_a0 = 3'b100; ex_mem_r1 = 32'h44444444; #1 ck32(s1f0, 32'h44444444, "fwd-xm1");

        // ---- ALU pipe0: ADDI x=10+5 ----
        fwd_a0=0; fwd_b0=0; rs1_0=32'd10; imm_0=32'd5; alu_src_0=1; alu_ctrl_0=4'b0000;
        #1 ck32(alu_r0, 32'd15, "alu0-add");

        // ---- 分支: BEQ 相等 → taken ----
        branch_0=1; funct3_0=3'b000; rs1_0=32'd7; rs2_0=32'd7; alu_src_0=0; pc_0=32'h100; imm_0=32'd8;
        #1 if (branch_taken!==1) begin $display("[FAIL] beq-equal"); err=err+1; end
           else $display("[PASS] beq-equal taken");
        // BEQ 不等 → not taken
        rs2_0=32'd8; #1 if (branch_taken!==0) begin $display("[FAIL] beq-ne"); err=err+1; end
           else $display("[PASS] beq-ne not taken");
        // BLT 有符号: -3 < 2 → taken
        funct3_0=3'b100; rs1_0=32'hFFFFFFFD; rs2_0=32'd2;
        #1 if (branch_taken!==1) begin $display("[FAIL] blt-signed"); err=err+1; end
           else $display("[PASS] blt-signed taken");
        // BLTU 无符号: 0xFFFFFFFD < 2 → not taken
        funct3_0=3'b110; #1 if (branch_taken!==0) begin $display("[FAIL] bltu"); err=err+1; end
           else $display("[PASS] bltu not taken");
        branch_0=0;

        // ---- 跳转目标: JAL pc+imm ----
        jump_0=1; pc_0=32'h12C; imm_0=32'd8; alu_src1_pc_0=1; alu_src_0=1;
        #1 ck32(pc_target, 32'h134, "jal-target");
        if (branch_taken!==1) begin $display("[FAIL] jump forces taken"); err=err+1; end
        else $display("[PASS] jump forces taken");
        jump_0=0; jalr_0=0; alu_src1_pc_0=0;

        // ---- JALR: (rs1_fwd + imm) & ~1 ----
        jalr_0=1; rs1_0=32'h13F; imm_0=32'd3; fwd_a0=3'b000;
        #1 ck32(pc_target, (32'h13F + 32'd3) & 32'hFFFFFFFE, "jalr-target");
        jalr_0=0;

        // ---- pipe1 ALU: SUB ----
        rs1_1=32'd30; rs2_1=32'd12; alu_src_1=0; alu_ctrl_1=4'b0001; pair_valid=1;
        #1 ck32(alu_r1, 32'd18, "alu1-sub");

        // ---- pair_valid=0 → pipe1 控制/数据输出清零 ----
        // (alu_result_1 是纯组合结果, 不随 pair_valid 门控, 属正常设计; 副作用由控制输出门控)
        pair_valid=0;
        #1 ck32(alu_r1, 32'd18, "pair0-alu1");
        if (rw_o1 !== 1'b0) begin $display("[FAIL] pair0-rw1 => %b", rw_o1); err=err+1; end
        else $display("[PASS] pair0-rw1");
        if (rs2_o1 !== 32'h0) begin $display("[FAIL] pair0-rs2o1 => %h", rs2_o1); err=err+1; end
        else $display("[PASS] pair0-rs2o1");
        if (rd_o1 !== 5'b0) begin $display("[FAIL] pair0-rdo1 => %0d", rd_o1); err=err+1; end
        else $display("[PASS] pair0-rdo1");
        pair_valid=1;

        $display("=== EX_STAGE: %0d ERRORS ===", err);
        $finish;
    end
endmodule
