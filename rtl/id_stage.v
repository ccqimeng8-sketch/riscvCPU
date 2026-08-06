// ============================================================================
// Module : id_stage
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: ID 级（译码）：按 opcode/funct3/funct7 译码，产生全部控制信号；
//              例化立即数生成器 imm_gen；rs1/rs2 数据由寄存器堆（组合读出）
//              直接提供，本模块透传。
//
// 控制信号约定（见架构文档 4.6 节）:
//   reg_write    : 寄存器写使能
//   alu_src      : ALU 源2选择（0=rs2，1=imm）
//   alu_src1_pc  : ALU 源1选择（1=pc，用于 AUIPC/JAL/分支目标）
//   jalr         : JALR 指令（跳转目标 = (rs1+imm) & ~1）
//   alu_ctrl     : ALU 功能码
//   mem_read/mem_write : 数据存储器读写使能
//   mem_to_reg   : 写回源（00=ALU，01=存储器，10=PC+4 链接）
//   mem_size     : 访存宽度（00=字节，01=半字，10=字）
//   mem_sign     : 加载符号扩展
//   branch/jump  : 分支/跳转
//   jump_link    : 需写回 PC+4（JAL/JALR）
// ============================================================================

module id_stage (
    input  [31:0] inst,                     // IF/ID 指令
    input  [31:0] rs1_data,                 // 寄存器堆 rs1 读出
    input  [31:0] rs2_data,                 // 寄存器堆 rs2 读出
    output reg [31:0] rs1_out,                  // 透传 rs1 数据
    output reg [31:0] rs2_out,                  // 透传 rs2 数据
    output [31:0] imm,                      // 立即数
    output reg [4:0] rs1,                   // rs1 地址（未使用则置 0，避免误判冒险）
    output reg [4:0] rs2,                   // rs2 地址
    output reg [4:0] rd,
    output reg [2:0] funct3,
    output reg reg_write,
    output reg alu_src,
    output reg alu_src1_pc,
    output reg jalr,
    output reg [3:0] alu_ctrl,
    output reg mem_read,
    output reg mem_write,
    output reg [1:0] mem_to_reg,
    output reg [1:0] mem_size,
    output reg mem_sign,
    output reg branch,
    output reg jump,
    output reg jump_link
);

    // opcode 定义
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

    // 立即数生成
    imm_gen u_imm_gen (
        .inst (inst),
        .imm  (imm)
    );

    always @(*) begin
        // 默认：NOP（非法指令/ECALL/EBREAK/FENCE）
        rs1       = inst[19:15];
        rs2       = inst[24:20];
        rd        = inst[11:7];
        funct3    = inst[14:12];
        reg_write = 1'b0;
        alu_src   = 1'b0;
        alu_src1_pc = 1'b0;
        jalr      = 1'b0;
        alu_ctrl  = 4'b0000;                        // ADD
        mem_read  = 1'b0;
        mem_write = 1'b0;
        mem_to_reg = 2'b00;
        mem_size  = 2'b10;
        mem_sign  = 1'b0;
        branch    = 1'b0;
        jump      = 1'b0;
        jump_link = 1'b0;
        rs1_out   = rs1_data;
        rs2_out   = rs2_data;

        case (inst[6:0])
            // ---------------- R 型 ----------------
            OP_R: begin
                reg_write = 1'b1;
                case (inst[14:12])
                    3'b000: alu_ctrl = inst[30] ? 4'b0001 : 4'b0000;  // SUB / ADD
                    3'b001: alu_ctrl = 4'b0010;                        // SLL
                    3'b010: alu_ctrl = 4'b0011;                        // SLT
                    3'b011: alu_ctrl = 4'b0100;                        // SLTU
                    3'b100: alu_ctrl = 4'b0101;                        // XOR
                    3'b101: alu_ctrl = inst[30] ? 4'b0111 : 4'b0110;   // SRA / SRL
                    3'b110: alu_ctrl = 4'b1000;                        // OR
                    3'b111: alu_ctrl = 4'b1001;                        // AND
                endcase
            end

            // ---------------- I 型（算术） ----------------
            OP_OPIMM: begin
                reg_write = 1'b1;
                alu_src   = 1'b1;
                rs2       = 5'b0;                       // I 型不使用 rs2，清零避免误判冒险
                case (inst[14:12])
                    3'b000: alu_ctrl = 4'b0000;                        // ADDI
                    3'b001: alu_ctrl = 4'b0010;                        // SLLI
                    3'b010: alu_ctrl = 4'b0011;                        // SLTI
                    3'b011: alu_ctrl = 4'b0100;                        // SLTIU
                    3'b100: alu_ctrl = 4'b0101;                        // XORI
                    3'b101: alu_ctrl = inst[30] ? 4'b0111 : 4'b0110;   // SRAI / SRLI
                    3'b110: alu_ctrl = 4'b1000;                        // ORI
                    3'b111: alu_ctrl = 4'b1001;                        // ANDI
                endcase
            end

            // ---------------- I 型（加载） ----------------
            OP_LOAD: begin
                reg_write = 1'b1;
                alu_src   = 1'b1;
                rs2       = 5'b0;                       // Load 不使用 rs2，清零避免误判冒险
                alu_ctrl  = 4'b0000;                // 地址 = rs1 + imm
                mem_read  = 1'b1;
                mem_to_reg = 2'b01;
                case (inst[14:12])
                    3'b000: begin mem_size = 2'b00; mem_sign = 1'b1; end  // LB
                    3'b001: begin mem_size = 2'b01; mem_sign = 1'b1; end  // LH
                    3'b010: begin mem_size = 2'b10; mem_sign = 1'b0; end  // LW
                    3'b100: begin mem_size = 2'b00; mem_sign = 1'b0; end  // LBU
                    3'b101: begin mem_size = 2'b01; mem_sign = 1'b0; end  // LHU
                    default: mem_size = 2'b10;
                endcase
            end

            // ---------------- S 型 ----------------
            OP_STORE: begin
                alu_src   = 1'b1;
                alu_ctrl  = 4'b0000;                // 地址 = rs1 + imm
                mem_write = 1'b1;
                rd        = 5'b0;                    // Store 不写寄存器，清零避免误判冒险
                case (inst[14:12])
                    3'b000: mem_size = 2'b00;       // SB
                    3'b001: mem_size = 2'b01;       // SH
                    3'b010: mem_size = 2'b10;       // SW
                    default: mem_size = 2'b10;
                endcase
            end

            // ---------------- B 型 ----------------
            OP_BRANCH: begin
                alu_src     = 1'b1;
                alu_src1_pc = 1'b1;                 // 目标 = pc + imm
                alu_ctrl    = 4'b0000;
                branch      = 1'b1;
                rd          = 5'b0;                 // Branch 不写寄存器，清零避免误判冒险
            end

            // ---------------- UJ 型（JAL） ----------------
            OP_JAL: begin
                reg_write   = 1'b1;
                alu_src     = 1'b1;
                alu_src1_pc = 1'b1;                 // 目标 = pc + imm
                alu_ctrl    = 4'b0000;
                jump        = 1'b1;
                jump_link   = 1'b1;
                mem_to_reg  = 2'b10;
                rs1         = 5'b0;                 // 不使用，避免误判冒险
                rs2         = 5'b0;
            end

            // ---------------- I 型（JALR） ----------------
            OP_JALR: begin
                reg_write   = 1'b1;
                alu_src     = 1'b1;
                alu_ctrl    = 4'b0000;              // 目标 = (rs1+imm) & ~1
                jump        = 1'b1;
                jump_link   = 1'b1;
                jalr        = 1'b1;
                mem_to_reg  = 2'b10;
                rs2         = 5'b0;
            end

            // ---------------- U 型（LUI） ----------------
            OP_LUI: begin
                reg_write  = 1'b1;
                alu_src    = 1'b1;
                alu_ctrl   = 4'b0000;               // 结果 = 0 + imm = imm
                rs1        = 5'b0;
                rs2        = 5'b0;
            end

            // ---------------- U 型（AUIPC） ----------------
            OP_AUIPC: begin
                reg_write   = 1'b1;
                alu_src     = 1'b1;
                alu_src1_pc = 1'b1;                 // 结果 = pc + imm
                alu_ctrl    = 4'b0000;
                rs1         = 5'b0;
                rs2         = 5'b0;
            end

            // ---------------- FENCE / ECALL / EBREAK：实现为 NOP ----------------
            OP_FENCE, OP_SYSTEM: begin
                rs1 = 5'b0;
                rs2 = 5'b0;
            end

            default: begin
                rs1 = 5'b0;
                rs2 = 5'b0;
            end
        endcase
    end

endmodule
