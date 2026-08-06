// ============================================================================
// Module : regfile
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: 32x32 位寄存器堆，4 读口 + 2 写口。
//              采用双银行（bank0/bank1）复制策略：
//              - bank0 提供 inst0 的 2 个读口
//              - bank1 提供 inst1 的 2 个读口
//              - 写操作同时广播到两个 bank，保持一致性
//              - x0 恒为 0（写入被忽略）
//              - WAW 冲突：写口 1（inst1，较新）覆盖写口 0（inst0）
//              - 异步读（组合逻辑读出），同步写（时钟上升沿写入）
//              - 写优先（write-through）读口：当读地址与本拍写地址相同
//                且写使能有效时，直接输出写数据（不依赖 bank 更新）。
//                这保证生产者在 WB 级写回的那一拍，ID 级同拍读操作数
//                能读到新值，避免"同步写 + 异步读"导致的 RAW 断链
//                （间隔 3 条指令的依赖，EX 级时生产者已离开前递窗口）。
// ============================================================================

module regfile (
    input         clk,
    // 读口 0 —— inst0 rs1
    input  [4:0]  raddr1_0,
    output [31:0] rdata1_0,
    // 读口 1 —— inst0 rs2
    input  [4:0]  raddr2_0,
    output [31:0] rdata2_0,
    // 读口 2 —— inst1 rs1
    input  [4:0]  raddr1_1,
    output [31:0] rdata1_1,
    // 读口 3 —— inst1 rs2
    input  [4:0]  raddr2_1,
    output [31:0] rdata2_1,
    // 写口 0 —— inst0 写回
    input         we0,
    input  [4:0]  waddr0,
    input  [31:0] wdata0,
    // 写口 1 —— inst1 写回
    input         we1,
    input  [4:0]  waddr1,
    input  [31:0] wdata1
);

    // 双银行：各 32×32 位
    reg [31:0] bank0 [0:31];
    reg [31:0] bank1 [0:31];

    // ---- inst0 读口（bank0）：写优先（write-through）----
    // 同拍写读同地址：we1（较新）优先于 we0；x0 恒 0
    assign rdata1_0 = (raddr1_0 == 5'b0) ? 32'b0 :
                      (we1 && (waddr1 == raddr1_0)) ? wdata1 :
                      (we0 && (waddr0 == raddr1_0)) ? wdata0 :
                      bank0[raddr1_0];
    assign rdata2_0 = (raddr2_0 == 5'b0) ? 32'b0 :
                      (we1 && (waddr1 == raddr2_0)) ? wdata1 :
                      (we0 && (waddr0 == raddr2_0)) ? wdata0 :
                      bank0[raddr2_0];

    // ---- inst1 读口（bank1）：写优先（write-through）----
    assign rdata1_1 = (raddr1_1 == 5'b0) ? 32'b0 :
                      (we1 && (waddr1 == raddr1_1)) ? wdata1 :
                      (we0 && (waddr0 == raddr1_1)) ? wdata0 :
                      bank1[raddr1_1];
    assign rdata2_1 = (raddr2_1 == 5'b0) ? 32'b0 :
                      (we1 && (waddr1 == raddr2_1)) ? wdata1 :
                      (we0 && (waddr0 == raddr2_1)) ? wdata0 :
                      bank1[raddr2_1];

    // ---- 同步写：广播到双银行 ----
    // 若 we0 与 we1 写同一寄存器（WAW），两者在同一 always 中，
    // we1 的 NBA 后执行，最终值 = wdata1（较新指令胜出）。
    always @(posedge clk) begin
        if (we0 && (waddr0 != 5'b0)) begin
            bank0[waddr0] <= wdata0;
            bank1[waddr0] <= wdata0;
        end
        if (we1 && (waddr1 != 5'b0)) begin
            bank0[waddr1] <= wdata1;
            bank1[waddr1] <= wdata1;
        end
    end

endmodule
