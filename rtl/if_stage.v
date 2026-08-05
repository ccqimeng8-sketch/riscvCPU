// ============================================================================
// Module : if_stage
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: IF 级（取指）：PC 寄存器 + 指令存储器。
//              - pc 复位为 0，顺序取指 pc+4
//              - 分支/跳转（flush）：pc 更新为 pc_target
//              - 暂停（stall）：pc 冻结
// ============================================================================

module if_stage #(
    parameter IMEM_ADDR_WIDTH = 12,          // 指令存储器字节地址宽度
    parameter IMEM_FILE       = "sim/asm/inst.mem"
)(
    input         clk,
    input         rst_n,                     // 同步复位，低有效
    input         stall,                     // 暂停：PC 冻结
    input         flush,                     // 分支/跳转成立：PC = pc_target
    input  [31:0] pc_target,                 // 分支/跳转目标地址（EX 级回传）
    output reg [31:0] pc,                    // 程序计数器
    output [31:0] inst,                      // 取出的指令
    output [31:0] pc_plus4                   // pc + 4
);

    wire [31:0] pc_next;

    assign pc_plus4 = pc + 32'd4;

    // flush 优先于 stall
    assign pc_next = flush ? pc_target : (stall ? pc : pc_plus4);

    always @(posedge clk) begin
        if (!rst_n)
            pc <= 32'b0;
        else
            pc <= pc_next;
    end

    // 指令存储器
    inst_rom #(
        .ADDR_WIDTH (IMEM_ADDR_WIDTH),
        .MEM_FILE   (IMEM_FILE)
    ) u_inst_rom (
        .addr (pc[IMEM_ADDR_WIDTH-1:0]),
        .inst (inst)
    );

endmodule
