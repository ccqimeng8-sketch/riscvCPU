// ============================================================================
// Module : issue_logic
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: 指令配对检查逻辑（ID 级组合逻辑）。
//              按激进配对策略判定 inst0 与 inst1 是否可在本周期双发射。
//
// 不能配对的条件（任一满足则 pair_valid=0，仅发射 inst0）：
//   1) inst0 是控制转移指令（branch / jump / jalr）
//   2) inst1 是控制转移指令（仅 pipe0 处理分支）
//   3) RAW within pair：inst1 的源寄存器依赖 inst0 的目标寄存器
//   4) WAW within pair：两条指令写同一非零寄存器
//
// 输入信号由 id_stage0/id_stage1 的译码输出提供。
// ============================================================================

module issue_logic (
    // ---- inst0 译码信息 ----
    input        reg_write_0,
    input  [4:0] rd_0,
    input        branch_0,
    input        jump_0,
    input        jalr_0,
    // ---- inst1 译码信息 ----
    input        reg_write_1,
    input  [4:0] rd_1,
    input  [4:0] rs1_1,
    input  [4:0] rs2_1,
    input        branch_1,
    input        jump_1,
    input        jalr_1,
    // ---- 输出 ----
    output       pair_valid
);

    // 控制转移：仅 pipe0 可处理
    wire inst0_is_ctrl = branch_0 || jump_0 || jalr_0;
    wire inst1_is_ctrl = branch_1 || jump_1 || jalr_1;

    // RAW within pair：inst0 写入的寄存器在 inst1 的源寄存器中被使用
    wire raw_hazard = reg_write_0 && (rd_0 != 5'b0) &&
                      ((rd_0 == rs1_1) || (rd_0 == rs2_1));

    // WAW within pair：两条指令写同一非零寄存器
    wire waw_hazard = reg_write_0 && reg_write_1 &&
                      (rd_0 != 5'b0) && (rd_0 == rd_1);

    // 配对有效条件
    assign pair_valid = !inst0_is_ctrl && !inst1_is_ctrl &&
                        !raw_hazard && !waw_hazard;

endmodule
