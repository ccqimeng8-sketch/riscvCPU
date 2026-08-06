// ============================================================================
// Module : if_id_reg
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: IF/ID 流水线寄存器。
//              - 存储 64-bit 指令对 {inst1, inst0}
//              - 存储 pc, pc_plus4, pc_plus8（供 ID 级计算链接地址）
//              - stall：保持（Load-Use 暂停）
//              - flush：清零（分支/跳转冲刷，插入气泡）
// ============================================================================

module if_id_reg (
    input         clk,
    input         rst_n,
    input         stall,
    input         flush,
    input  [31:0] pc_in,
    input  [63:0] inst_data_in,              // {inst1, inst0}
    input  [31:0] pc_plus4_in,
    input  [31:0] pc_plus8_in,
    output reg [31:0] pc,
    output reg [31:0] inst0,                 // 低地址指令
    output reg [31:0] inst1,                 // 高地址指令
    output reg [31:0] pc_plus4,
    output reg [31:0] pc_plus8
);

    always @(posedge clk) begin
        if (!rst_n) begin
            pc       <= 32'b0;
            inst0    <= 32'b0;
            inst1    <= 32'b0;
            pc_plus4 <= 32'b0;
            pc_plus8 <= 32'b0;
        end else if (flush) begin
            // 分支冲刷：清为 NOP 气泡
            pc       <= 32'b0;
            inst0    <= 32'b0;
            inst1    <= 32'b0;
            pc_plus4 <= 32'b0;
            pc_plus8 <= 32'b0;
        end else if (!stall) begin
            // 正常锁存
            pc       <= pc_in;
            inst0    <= inst_data_in[31:0];
            inst1    <= inst_data_in[63:32];
            pc_plus4 <= pc_plus4_in;
            pc_plus8 <= pc_plus8_in;
        end
        // stall 时保持原值
    end

endmodule
