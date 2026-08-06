// ============================================================================
// Module : alu
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: 算术逻辑单元，支持 ADD/SUB/AND/OR/XOR/SLL/SRL/SRA/SLT/SLTU。
//              纯组合逻辑，功能码见 alu_ctrl 编码。
//
// alu_ctrl 编码:
//   4'b0000  ADD     4'b0001  SUB
//   4'b0010  SLL     4'b0011  SLT
//   4'b0100  SLTU    4'b0101  XOR
//   4'b0110  SRL     4'b0111  SRA
//   4'b1000  OR      4'b1001  AND
// ============================================================================

module alu #(
    parameter WIDTH = 32
)(
    input  [WIDTH-1:0] alu_src1,   // 源操作数 1
    input  [WIDTH-1:0] alu_src2,   // 源操作数 2
    input  [3:0]       alu_ctrl,   // ALU 功能码
    output reg [WIDTH-1:0] alu_result
);

    always @(*) begin
        case (alu_ctrl)
            4'b0000: alu_result = alu_src1 +  alu_src2;               // ADD
            4'b0001: alu_result = alu_src1 -  alu_src2;               // SUB
            4'b0010: alu_result = alu_src1 <<  alu_src2[4:0];         // SLL
            4'b0011: alu_result = ($signed(alu_src1) < $signed(alu_src2)) ? 32'h1 : 32'h0;  // SLT
            4'b0100: alu_result = (alu_src1 < alu_src2) ? 32'h1 : 32'h0;                     // SLTU
            4'b0101: alu_result = alu_src1 ^  alu_src2;               // XOR
            4'b0110: alu_result = alu_src1 >>  alu_src2[4:0];         // SRL
            4'b0111: alu_result = $signed(alu_src1) >>> alu_src2[4:0]; // SRA（必须显式有符号，否则 >>> 退化为逻辑移位）
            4'b1000: alu_result = alu_src1 |  alu_src2;               // OR
            4'b1001: alu_result = alu_src1 &  alu_src2;               // AND
            default: alu_result = alu_src1 +  alu_src2;
        endcase
    end

endmodule
