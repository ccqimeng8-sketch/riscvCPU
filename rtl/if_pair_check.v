// ============================================================================
// Module : if_pair_check
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: IF 级组合配对检查。
//              直接用当前取指数据（64-bit，{inst1, inst0}）的原始指令位域，
//              组合复算与 ID 级 issue_logic 完全一致的配对条件，用于决定
//              PC 增量（+8 双发射 / +4 单发射）。
//
// 设计动机：若 PC 增量沿用 ID 级回传的 id_pair_valid，该信号是"上一拍
// 取值对"的译码结果（滞后一拍），会导致取指 PC 与真正发射的指令错位
// （双发射对只 +4、单发射对却 +8，PC 漂移甚至 X 传播）。
// 由于配对规则（!ctrl0 && !ctrl1 && !RAW && !WAW）以及 rs1/rs2/rd 的
// 清零规则（复刻 id_stage.v）都是指令位域的纯组合函数，本模块在 IF 级
// 组合计算的结果与下一拍 issue_logic 的输出严格一致。
// ============================================================================

module if_pair_check (
    input  [63:0] inst_data,               // {inst1, inst0}
    output        pair_valid
);

    // ---- opcode 定义（与 id_stage.v 一致） ----
    localparam OP_LOAD   = 7'b0000011;
    localparam OP_STORE  = 7'b0100011;
    localparam OP_BRANCH = 7'b1100011;
    localparam OP_JAL    = 7'b1101111;
    localparam OP_JALR   = 7'b1100111;
    localparam OP_OPIMM  = 7'b0010011;
    localparam OP_R      = 7'b0110011;
    localparam OP_LUI    = 7'b0110111;
    localparam OP_AUIPC  = 7'b0010111;
    localparam OP_FENCE  = 7'b0001111;
    localparam OP_SYSTEM = 7'b1110011;

    wire [6:0] op0 = inst_data[6:0];
    wire [6:0] op1 = inst_data[38:32];

    // ---- inst0 属性（复刻 id_stage0 译码） ----
    // reg_write：R / OPIMM / LOAD / JAL / JALR / LUI / AUIPC
    wire rw0   = (op0==OP_R)   || (op0==OP_OPIMM) || (op0==OP_LOAD) ||
                 (op0==OP_JAL) || (op0==OP_JALR)  || (op0==OP_LUI)  ||
                 (op0==OP_AUIPC);
    // 控制转移：branch / jump(JAL) / jalr —— 仅 pipe0 可处理
    wire ctrl0 = (op0==OP_BRANCH) || (op0==OP_JAL) || (op0==OP_JALR);
    // rd 清零规则：STORE / BRANCH 不写寄存器
    wire [4:0] rd0 = (op0==OP_STORE || op0==OP_BRANCH) ? 5'b0 : inst_data[11:7];

    // ---- inst1 属性（复刻 id_stage1 译码） ----
    wire rw1   = (op1==OP_R)   || (op1==OP_OPIMM) || (op1==OP_LOAD) ||
                 (op1==OP_JAL) || (op1==OP_JALR)  || (op1==OP_LUI)  ||
                 (op1==OP_AUIPC);
    wire ctrl1 = (op1==OP_BRANCH) || (op1==OP_JAL) || (op1==OP_JALR);
    wire [4:0] rd1 = (op1==OP_STORE || op1==OP_BRANCH) ? 5'b0 : inst_data[43:39];
    // rs1 保留：R / OPIMM / LOAD / STORE / BRANCH / JALR（其余清零避免误判冒险）
    wire rs1_keep_1 = (op1==OP_R) || (op1==OP_OPIMM) || (op1==OP_LOAD) ||
                      (op1==OP_STORE) || (op1==OP_BRANCH) || (op1==OP_JALR);
    // rs2 保留：R / STORE / BRANCH
    wire rs2_keep_1 = (op1==OP_R) || (op1==OP_STORE) || (op1==OP_BRANCH);
    wire [4:0] rs1_eff_1 = rs1_keep_1 ? inst_data[51:47] : 5'b0;
    wire [4:0] rs2_eff_1 = rs2_keep_1 ? inst_data[56:52] : 5'b0;

    // ---- 配对条件（与 issue_logic 完全一致） ----
    // RAW within pair：inst0 写入的寄存器被 inst1 用作源
    wire raw_hazard = rw0 && (rd0 != 5'b0) &&
                      ((rd0 == rs1_eff_1) || (rd0 == rs2_eff_1));
    // WAW within pair：两条指令写同一非零寄存器
    wire waw_hazard = rw0 && rw1 && (rd0 != 5'b0) && (rd0 == rd1);

    assign pair_valid = !ctrl0 && !ctrl1 && !raw_hazard && !waw_hazard;

endmodule
