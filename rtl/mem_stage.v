// ============================================================================
// Module : mem_stage
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: MEM 级（访存）：生成字节选通 be[3:0] 与写数据对齐（小端），
//              例化数据存储器 data_ram（组合读出、同步写入）。
//              符号/零扩展在 WB 级完成。
// ============================================================================

module mem_stage #(
    parameter DMEM_ADDR_WIDTH = 12,          // 数据存储器字节地址宽度
    parameter DMEM_FILE       = "sim/asm/data.mem"
)(
    input         clk,
    input  [31:0] alu_result,               // 访存地址（ALU 结果）
    input  [31:0] rs2_data,                 // 存储数据
    input         mem_write,                // 写使能
    input  [1:0]  mem_size,                 // 00=字节 01=半字 10=字
    output [31:0] mem_rdata,                // 原始 32 位读出数据
    output [3:0]  dmem_be,                  // 字节选通（观测）
    output [31:0] dmem_addr,                // 存储器字节地址（观测）
    output [31:0] dmem_wdata                // 存储器写数据（观测）
);

    wire [3:0]  be;
    wire [31:0] wdata;

    // ---------------- 字节选通 ----------------
    assign be = mem_write ? (
        (mem_size == 2'b10) ? 4'b1111 :                              // SW
        (mem_size == 2'b01) ? (alu_result[1] ? 4'b1100 : 4'b0011) :  // SH
        (4'b0001 << alu_result[1:0])                                 // SB
    ) : 4'b0000;

    // ---------------- 写数据对齐（小端） ----------------
    assign wdata = (mem_size == 2'b10) ? rs2_data :
                   (mem_size == 2'b01) ? (alu_result[1] ? {rs2_data[15:0], 16'b0}
                                                        : {16'b0, rs2_data[15:0]}) :
                   {4{rs2_data[7:0]}};                                // SB：字节复制，由 be 选通

    assign dmem_be   = be;
    assign dmem_addr = alu_result;
    assign dmem_wdata = wdata;

    // ---------------- 数据存储器 ----------------
    data_ram #(
        .ADDR_WIDTH (DMEM_ADDR_WIDTH),
        .MEM_FILE   (DMEM_FILE)
    ) u_data_ram (
        .clk   (clk),
        .we    (mem_write),
        .be    (be),
        .addr  (alu_result[DMEM_ADDR_WIDTH-1:0]),
        .wdata (wdata),
        .rdata (mem_rdata)
    );

endmodule
