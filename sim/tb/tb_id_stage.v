`timescale 1ns/1ps
// ============================================================================
// tb_id_stage — 译码器测试（使用 inst.mem 真实指令）
// 验证: 各指令的控制信号 / rs1/rs2/rd / 立即数
// ============================================================================
module tb_id_stage;
    reg  [31:0] inst;
    reg  [31:0] rs1_data, rs2_data;
    wire [31:0] rs1_out, rs2_out, imm;
    wire [4:0]  rs1, rs2, rd;
    wire [2:0]  funct3;
    wire        reg_write, alu_src, alu_src1_pc, jalr, mem_read, mem_write, mem_sign, branch, jump, jump_link;
    wire [3:0]  alu_ctrl;
    wire [1:0]  mem_to_reg, mem_size;
    integer err = 0;

    id_stage dut (
        .inst(inst), .rs1_data(rs1_data), .rs2_data(rs2_data),
        .rs1_out(rs1_out), .rs2_out(rs2_out), .imm(imm),
        .rs1(rs1), .rs2(rs2), .rd(rd), .funct3(funct3),
        .reg_write(reg_write), .alu_src(alu_src), .alu_src1_pc(alu_src1_pc),
        .jalr(jalr), .alu_ctrl(alu_ctrl),
        .mem_read(mem_read), .mem_write(mem_write),
        .mem_to_reg(mem_to_reg), .mem_size(mem_size), .mem_sign(mem_sign),
        .branch(branch), .jump(jump), .jump_link(jump_link)
    );

    task ck;
        input [31:0] ei; input [4:0] ers1, ers2, erd; input eregw, ealu, epc;
        input ebranch, ejump, ejalr, ejl; input [3:0] ectrl; input emr, emw;
        input [1:0] emtr, emsz; input [31:0] eimm;
        begin
            if (rs1!==ers1 || rs2!==ers2 || rd!==erd || reg_write!==eregw ||
                alu_src!==ealu || alu_src1_pc!==epc || branch!==ebranch ||
                jump!==ejump || jalr!==ejalr || jump_link!==ejl ||
                alu_ctrl!==ectrl || mem_read!==emr || mem_write!==emw ||
                mem_to_reg!==emtr || mem_size!==emsz || imm!==eimm) begin
                $display("[FAIL] inst=%h rd=%0d rs1=%0d rs2=%0d rw=%b as=%b pc=%b br=%b jp=%b jalr=%b jl=%b ac=%h mr=%b mw=%b mtr=%b msz=%b imm=%h",
                         inst, rd, rs1, rs2, reg_write, alu_src, alu_src1_pc, branch, jump, jalr, jump_link,
                         alu_ctrl, mem_read, mem_write, mem_to_reg, mem_size, imm);
                err = err + 1;
            end else
                $display("[PASS] inst=%h rd=%0d rw=%b", inst, rd, reg_write);
        end
    endtask

    initial begin
        rs1_data = 32'h11111111; rs2_data = 32'h22222222;
        // ADDI x3,x0,30 : rw=1 as=1 imm=30
        inst = 32'h01E00193; #1 ck(inst, 5'd0, 5'd0, 5'd3, 1,1,0, 0,0,0,0, 4'b0000, 0,0, 2'b00,2'b10, 32'd30);
        // ADD x8,x3,x4 : rw=1 as=0 rs1=3 rs2=4
        inst = 32'h00418433; #1 ck(inst, 5'd3, 5'd4, 5'd8, 1,0,0, 0,0,0,0, 4'b0000, 0,0, 2'b00,2'b10, 32'h0);
        // SUB x9,x3,x4 : alu_ctrl=SUB
        inst = 32'h404184B3; #1 ck(inst, 5'd3, 5'd4, 5'd9, 1,0,0, 0,0,0,0, 4'b0001, 0,0, 2'b00,2'b10, 32'h0);
        // LW x6,0(x2) : rw=1 as=1 mr=1 mtr=01 msz=10
        inst = 32'h00012303; #1 ck(inst, 5'd2, 5'd0, 5'd6, 1,1,0, 0,0,0,0, 4'b0000, 1,0, 2'b01,2'b10, 32'h0);
        // LB x9,1(x2) : msz=00 msign=1
        inst = 32'h00110483; #1 ck(inst, 5'd2, 5'd0, 5'd9, 1,1,0, 0,0,0,0, 4'b0000, 1,0, 2'b01,2'b00, 32'd1);
        // SW x6,16(x2) : mw=1 as=1
        inst = 32'h00612823; #1 ck(inst, 5'd2, 5'd6, 5'b0, 0,1,0, 0,0,0,0, 4'b0000, 0,1, 2'b00,2'b10, 32'd16);
        // BEQ x24,x25,+8 : br=1 src1_pc=1
        inst = 32'h019C0463; #1 ck(inst, 5'd24, 5'd25, 5'b0, 0,1,1, 1,0,0,0, 4'b0000, 0,0, 2'b00,2'b10, 32'd8);
        // JAL x1,+8 : jump=1 jl=1 rw=1 mtr=10 rs1=0
        inst = 32'h008000EF; #1 ck(inst, 5'd0, 5'd0, 5'd1, 1,1,1, 0,1,0,1, 4'b0000, 0,0, 2'b10,2'b10, 32'd8);
        // JALR x1,x16,0 : jalr=1 jump=1 jl=1
        inst = 32'h000800E7; #1 ck(inst, 5'd16, 5'd0, 5'd1, 1,1,0, 0,1,1,1, 4'b0000, 0,0, 2'b10,2'b10, 32'h0);
        // LUI x2,1 : rw=1 as=1 imm=0x1000
        inst = 32'h00001137; #1 ck(inst, 5'd0, 5'd0, 5'd2, 1,1,0, 0,0,0,0, 4'b0000, 0,0, 2'b00,2'b10, 32'h00001000);
        // AUIPC x30,2 : src1_pc=1 rw=1
        inst = 32'h00002F17; #1 ck(inst, 5'd0, 5'd0, 5'd30, 1,1,1, 0,0,0,0, 4'b0000, 0,0, 2'b00,2'b10, 32'h00002000);
        $display("=== ID_STAGE: %0d ERRORS ===", err);
        $finish;
    end
endmodule
