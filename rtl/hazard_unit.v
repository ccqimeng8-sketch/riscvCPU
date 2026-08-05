// ============================================================================
// Module : hazard_unit
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: 冒险控制单元：数据前递 + Load-Use 暂停 + 分支/跳转冲刷。
//
//  1) 前递（Forwarding）：
//     ForwardA/B = 2'b10  ← EX/MEM 有写回 && rd!=0 && rd==ID/EX.rs，且 EX/MEM 非加载
//     ForwardA/B = 2'b01  ← MEM/WB 有写回 && rd!=0 && rd==ID/EX.rs，
//                           且 EX/MEM 无同名更近的写回（远端优先给近端）
//     默认 2'b00          ← 寄存器堆直读
//
//  2) Load-Use 暂停：EX 级是加载 && ID 级指令使用其目标寄存器 → 暂停 1 拍
//     （PC 与 IF/ID 冻结，ID/EX 插入气泡）
//
//  3) 分支/跳转冲刷：EX 级分支/跳转成立 → 冲刷 IF/ID 与 ID/EX
// ============================================================================

module hazard_unit (
    // ID/EX 级信息（EX 指令）
    input  [4:0] idex_rs1,                 // ID/EX.rs1
    input  [4:0] idex_rs2,                 // ID/EX.rs2
    input  [4:0] idex_rd,                  // ID/EX.rd
    input        idex_mem_read,            // ID/EX 是否加载
    // IF/ID 级信息（ID 指令）
    input  [4:0] ifid_rs1,                 // IF/ID.rs1
    input  [4:0] ifid_rs2,                 // IF/ID.rs2
    // EX/MEM 级信息
    input        exmem_reg_write,
    input        exmem_mem_read,
    input  [4:0] exmem_rd,
    // MEM/WB 级信息
    input        memwb_reg_write,
    input  [4:0] memwb_rd,
    // 分支/跳转
    input        branch_taken,             // EX 级分支/跳转成立
    // 输出
    output reg [1:0] forward_a,            // 源 1 前递选择
    output reg [1:0] forward_b,            // 源 2 前递选择
    output reg stall,                      // 暂停（冻结 PC 与 IF/ID）
    output reg flush_ifid,                 // 冲刷 IF/ID
    output reg flush_idex                  // 冲刷 ID/EX
);

    // ---------------- Load-Use 暂停 ----------------
    always @(*) begin
        stall = idex_mem_read
             && (idex_rd != 5'b0)
             && (idex_rd == ifid_rs1 || idex_rd == ifid_rs2);
    end

    // ---------------- 分支/跳转冲刷 ----------------
    always @(*) begin
        flush_ifid = branch_taken;
        flush_idex = branch_taken || stall;
    end

    // ---------------- 数据前递 ----------------
    always @(*) begin
        // ---- 源 1 ----
        if (exmem_reg_write && (exmem_rd != 5'b0) && (exmem_rd == idex_rs1) && !exmem_mem_read)
            forward_a = 2'b10;
        else if (memwb_reg_write && (memwb_rd != 5'b0) && (memwb_rd == idex_rs1) &&
                 !(exmem_reg_write && (exmem_rd != 5'b0) && (exmem_rd == idex_rs1) && !exmem_mem_read))
            forward_a = 2'b01;
        else
            forward_a = 2'b00;

        // ---- 源 2 ----
        if (exmem_reg_write && (exmem_rd != 5'b0) && (exmem_rd == idex_rs2) && !exmem_mem_read)
            forward_b = 2'b10;
        else if (memwb_reg_write && (memwb_rd != 5'b0) && (memwb_rd == idex_rs2) &&
                 !(exmem_reg_write && (exmem_rd != 5'b0) && (exmem_rd == idex_rs2) && !exmem_mem_read))
            forward_b = 2'b01;
        else
            forward_b = 2'b00;
    end

endmodule
