// ============================================================================
// Module : imm_gen
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: 立即数生成器。按指令格式（I/S/B/U/J）从 inst 中提取并
//              符号扩展为 32 位立即数（规则见架构文档 2.2 节）。
// ============================================================================

module imm_gen (
    input  [31:0] inst,   // 32 位指令
    output reg [31:0] imm  // 32 位立即数
);

    // 指令 6 种格式，按 opcode 区分
    localparam OP_LOAD   = 7'b0000011;
    localparam OP_STORE  = 7'b0100011;
    localparam OP_BRANCH = 7'b1100011;
    localparam OP_JAL    = 7'b1101111;
    localparam OP_JALR   = 7'b1100111;
    localparam OP_OPIMM  = 7'b0010011;
    localparam OP_LUI    = 7'b0110111;
    localparam OP_AUIPC  = 7'b0010111;

    always @(*) begin
        case (inst[6:0])
            OP_LOAD, OP_JALR, OP_OPIMM: begin
                // I 型：12 位符号扩展
                imm = {{20{inst[31]}}, inst[31:20]};
            end
            OP_STORE: begin
                // S 型：{inst[31:25], inst[11:7]} 12 位符号扩展
                imm = {{20{inst[31]}}, inst[31:25], inst[11:7]};
            end
            OP_BRANCH: begin
                // B 型：13 位符号扩展，bit0 恒为 0（偶数地址对齐）
                imm = {{19{inst[31]}}, inst[31], inst[7], inst[30:25], inst[11:8], 1'b0};
            end
            OP_LUI, OP_AUIPC: begin
                // U 型：20 位立即数左移 12 位
                imm = {inst[31:12], 12'b0};
            end
            OP_JAL: begin
                // J 型：21 位符号扩展，bit0 恒为 0
                imm = {{11{inst[31]}}, inst[31], inst[19:12], inst[20], inst[30:21], 1'b0};
            end
            default: imm = 32'b0;
        endcase
    end

endmodule
