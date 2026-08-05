// ============================================================================
// Module : regfile
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: 32x32 位寄存器堆。
//              - x0 恒为 0（写入被忽略）
//              - 异步读（组合逻辑读出）
//              - 同步写（时钟上升沿写入）
// ============================================================================

module regfile (
    input         clk,
    input         we,            // 写使能
    input  [4:0]  raddr1,        // 读口 1 地址
    input  [4:0]  raddr2,        // 读口 2 地址
    input  [4:0]  waddr,         // 写口地址
    input  [31:0] wdata,         // 写数据
    output [31:0] rdata1,        // 读口 1 数据
    output [31:0] rdata2         // 读口 2 数据
);

    reg [31:0] mem [0:31];

    // x0 恒为 0
    assign rdata1 = (raddr1 == 5'b0) ? 32'b0 : mem[raddr1];
    assign rdata2 = (raddr2 == 5'b0) ? 32'b0 : mem[raddr2];

    // 同步写，x0 写入忽略
    always @(posedge clk) begin
        if (we && (waddr != 5'b0))
            mem[waddr] <= wdata;
    end

endmodule
