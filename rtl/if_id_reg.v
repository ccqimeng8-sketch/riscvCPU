// ============================================================================
// Module : if_id_reg
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: IF/ID 流水线寄存器。
//              - stall：保持（Load-Use 暂停）
//              - flush：清零（分支/跳转冲刷，插入气泡）
// ============================================================================

module if_id_reg (
    input         clk,
    input         rst_n,
    input         stall,
    input         flush,
    input  [31:0] pc_in,
    input  [31:0] inst_in,
    output reg [31:0] pc,
    output reg [31:0] inst
);

    always @(posedge clk) begin
        if (!rst_n) begin
            pc   <= 32'b0;
            inst <= 32'b0;
        end else if (flush) begin
            // 分支冲刷：清为 NOP 气泡
            pc   <= 32'b0;
            inst <= 32'b0;
        end else if (!stall) begin
            // 正常锁存
            pc   <= pc_in;
            inst <= inst_in;
        end
        // stall 时保持原值
    end

endmodule
