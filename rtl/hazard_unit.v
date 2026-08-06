// ============================================================================
// Module : hazard_unit
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: 冒险控制单元：4 源数据前递 + Load-Use 暂停 + 分支冲刷。
//
//  1) 前递（Forwarding）3-bit 编码：
//     3'b000 = regfile
//     3'b001 = MEM/WB_0      3'b010 = MEM/WB_1
//     3'b011 = EX/MEM_0      3'b100 = EX/MEM_1
//     优先序：EX/MEM_1 > EX/MEM_0 > MEM/WB_1 > MEM/WB_0
//     EX/MEM 级仅非 Load 指令可前递（Load 数据在 MEM 后才可用）
//
//  2) Load-Use 暂停：EX 级任一 Load 的目标寄存器被 ID 级任一指令
//     用作源操作数 → stall 1 拍（冻结 PC/IFID，ID/EX 插气泡）
//
//  3) 分支/跳转冲刷：branch_taken → flush_ifid / flush_idex
// ============================================================================

module hazard_unit (
    // ---- ID/EX 级信息（EX 指令） ----
    input  [4:0] idex_rs1_0, idex_rs2_0, idex_rd_0,
    input        idex_mem_read_0,
    input  [4:0] idex_rs1_1, idex_rs2_1, idex_rd_1,
    input        idex_mem_read_1,
    // ---- IF/ID 级信息（ID 指令） ----
    input  [4:0] ifid_rs1_0, ifid_rs2_0,
    input  [4:0] ifid_rs1_1, ifid_rs2_1,
    // ---- EX/MEM 级信息 ----
    input        exmem_reg_write_0,
    input        exmem_mem_read_0,
    input  [4:0] exmem_rd_0,
    input        exmem_reg_write_1,
    input        exmem_mem_read_1,
    input  [4:0] exmem_rd_1,
    // ---- MEM/WB 级信息 ----
    input        memwb_reg_write_0,
    input  [4:0] memwb_rd_0,
    input        memwb_reg_write_1,
    input  [4:0] memwb_rd_1,
    // ---- 分支/跳转 ----
    input        branch_taken,
    // ---- 前递输出（3-bit） ----
    output [2:0] forward_a0, forward_b0,
    output [2:0] forward_a1, forward_b1,
    // ---- 暂停 / 冲刷 ----
    output reg   stall,
    output reg   flush_ifid,
    output reg   flush_idex
);

    // ======================================================================
    // 前递选择函数（3-bit 优先级编码）
    // 所有依赖信号均作为显式参数传入：
    //   - 保证 always @(*) 调用处对全部信号敏感（ModelSim 对函数体内部的
    //     模块级信号引用不加入隐式敏感表，只有显式实参才被跟踪）
    //   - 与综合结果一致（纯组合 mux）
    // ======================================================================
    function [2:0] fwd_sel;
        input [4:0] rs;
        input       xm1_rw, xm1_mr; input [4:0] xm1_rd;
        input       xm0_rw, xm0_mr; input [4:0] xm0_rd;
        input       mwb1_rw; input [4:0] mwb1_rd;
        input       mwb0_rw; input [4:0] mwb0_rd;
        begin
            // EX/MEM_1（最近，最高优先）：非 Load 且 rd 匹配
            if (xm1_rw && (xm1_rd != 5'b0) && (xm1_rd == rs) && !xm1_mr)
                fwd_sel = 3'b100;
            // EX/MEM_0
            else if (xm0_rw && (xm0_rd != 5'b0) && (xm0_rd == rs) && !xm0_mr)
                fwd_sel = 3'b011;
            // MEM/WB_1
            else if (mwb1_rw && (mwb1_rd != 5'b0) && (mwb1_rd == rs))
                fwd_sel = 3'b010;
            // MEM/WB_0
            else if (mwb0_rw && (mwb0_rd != 5'b0) && (mwb0_rd == rs))
                fwd_sel = 3'b001;
            // 寄存器堆直读
            else
                fwd_sel = 3'b000;
        end
    endfunction

    reg [2:0] forward_a0_r, forward_b0_r, forward_a1_r, forward_b1_r;
    always @(*) begin
        forward_a0_r = fwd_sel(idex_rs1_0,
            exmem_reg_write_1, exmem_mem_read_1, exmem_rd_1,
            exmem_reg_write_0, exmem_mem_read_0, exmem_rd_0,
            memwb_reg_write_1, memwb_rd_1,
            memwb_reg_write_0, memwb_rd_0);
        forward_b0_r = fwd_sel(idex_rs2_0,
            exmem_reg_write_1, exmem_mem_read_1, exmem_rd_1,
            exmem_reg_write_0, exmem_mem_read_0, exmem_rd_0,
            memwb_reg_write_1, memwb_rd_1,
            memwb_reg_write_0, memwb_rd_0);
        forward_a1_r = fwd_sel(idex_rs1_1,
            exmem_reg_write_1, exmem_mem_read_1, exmem_rd_1,
            exmem_reg_write_0, exmem_mem_read_0, exmem_rd_0,
            memwb_reg_write_1, memwb_rd_1,
            memwb_reg_write_0, memwb_rd_0);
        forward_b1_r = fwd_sel(idex_rs2_1,
            exmem_reg_write_1, exmem_mem_read_1, exmem_rd_1,
            exmem_reg_write_0, exmem_mem_read_0, exmem_rd_0,
            memwb_reg_write_1, memwb_rd_1,
            memwb_reg_write_0, memwb_rd_0);
    end
    assign forward_a0 = forward_a0_r;
    assign forward_b0 = forward_b0_r;
    assign forward_a1 = forward_a1_r;
    assign forward_b1 = forward_b1_r;

    // ======================================================================
    // Load-Use 暂停检测
    // ======================================================================
    // EX 级 Load 的 rd 被 ID 级任一源寄存器使用时，需暂停 1 拍
    always @(*) begin
        stall = 1'b0;
        // EX pipe0 是 Load
        if (idex_mem_read_0 && (idex_rd_0 != 5'b0)) begin
            if (idex_rd_0 == ifid_rs1_0 || idex_rd_0 == ifid_rs2_0 ||
                idex_rd_0 == ifid_rs1_1 || idex_rd_0 == ifid_rs2_1)
                stall = 1'b1;
        end
        // EX pipe1 是 Load
        if (idex_mem_read_1 && (idex_rd_1 != 5'b0)) begin
            if (idex_rd_1 == ifid_rs1_0 || idex_rd_1 == ifid_rs2_0 ||
                idex_rd_1 == ifid_rs1_1 || idex_rd_1 == ifid_rs2_1)
                stall = 1'b1;
        end
    end

    // ======================================================================
    // 分支/跳转冲刷
    // ======================================================================
    always @(*) begin
        flush_ifid = branch_taken;
        flush_idex = branch_taken || stall;
    end

endmodule
