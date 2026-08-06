// ============================================================================
// Module : data_ram
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: True Dual-Port 数据存储器。
//              端口 A 服务于 pipe0，端口 B 服务于 pipe1。
//              每端口独立：we / be / addr / wdata / rdata。
//              组合读出，同步写入；$readmemh 从 MEM_FILE 加载初始内容。
//              Spartan-6 Block RAM 原生支持 True Dual-Port 模式。
//
//  地址冲突处理（由 mem_stage 负责）：
//    - 双 Store 同一地址：仅 pipe1 写入
//    - Store(0) + Load(1) 同地址：mem_stage 做 Store-to-Load 前递
//    - 本模块不做冲突处理，仅按端口独立读写
// ============================================================================

module data_ram #(
    parameter ADDR_WIDTH = 12,                 // 字节地址宽度，默认 4KB
    parameter MEM_FILE   = "sim/asm/data.mem"
)(
    input                clk,
    // 端口 A（pipe0）
    input                we_a,
    input  [3:0]         be_a,
    input  [ADDR_WIDTH-1:0] addr_a,
    input  [31:0]        wdata_a,
    output [31:0]        rdata_a,
    // 端口 B（pipe1）
    input                we_b,
    input  [3:0]         be_b,
    input  [ADDR_WIDTH-1:0] addr_b,
    input  [31:0]        wdata_b,
    output [31:0]        rdata_b
);

    localparam DEPTH = 1 << (ADDR_WIDTH - 2);  // 32-bit 字数

    reg [31:0] mem [0:DEPTH-1];

    initial begin
        $readmemh(MEM_FILE, mem);
    end

    // ---- 端口 A 组合读出 ----
    assign rdata_a = mem[addr_a[ADDR_WIDTH-1:2]];

    // ---- 端口 B 组合读出 ----
    assign rdata_b = mem[addr_b[ADDR_WIDTH-1:2]];

    // ---- 端口 A 同步写入 ----
    always @(posedge clk) begin
        if (we_a) begin
            if (be_a[0]) mem[addr_a[ADDR_WIDTH-1:2]][7:0]   <= wdata_a[7:0];
            if (be_a[1]) mem[addr_a[ADDR_WIDTH-1:2]][15:8]  <= wdata_a[15:8];
            if (be_a[2]) mem[addr_a[ADDR_WIDTH-1:2]][23:16] <= wdata_a[23:16];
            if (be_a[3]) mem[addr_a[ADDR_WIDTH-1:2]][31:24] <= wdata_a[31:24];
        end
    end

    // ---- 端口 B 同步写入 ----
    always @(posedge clk) begin
        if (we_b) begin
            if (be_b[0]) mem[addr_b[ADDR_WIDTH-1:2]][7:0]   <= wdata_b[7:0];
            if (be_b[1]) mem[addr_b[ADDR_WIDTH-1:2]][15:8]  <= wdata_b[15:8];
            if (be_b[2]) mem[addr_b[ADDR_WIDTH-1:2]][23:16] <= wdata_b[23:16];
            if (be_b[3]) mem[addr_b[ADDR_WIDTH-1:2]][31:24] <= wdata_b[31:24];
        end
    end

endmodule
