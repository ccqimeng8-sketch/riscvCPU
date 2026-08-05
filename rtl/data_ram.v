// ============================================================================
// Module : data_ram
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: 数据存储器（读写），支持字节写使能 be[3:0]（SB/SH/SW）。
//              组合读出，同步写入；$readmemh 从 MEM_FILE 加载初始内容。
// ============================================================================

module data_ram #(
    parameter ADDR_WIDTH = 12,                 // 字节地址宽度，默认 4KB
    parameter MEM_FILE   = "sim/asm/data.mem"
)(
    input                clk,
    input                we,                   // 写使能
    input  [3:0]         be,                   // 字节写选通 be[0]=低字节
    input  [ADDR_WIDTH-1:0] addr,              // 字节地址（按字对齐）
    input  [31:0]        wdata,                // 写数据
    output [31:0]        rdata                 // 读数据
);

    localparam DEPTH = 1 << (ADDR_WIDTH - 2);  // 字数

    reg [31:0] mem [0:DEPTH-1];

    initial begin
        $readmemh(MEM_FILE, mem);
    end

    // 组合读出
    assign rdata = mem[addr[ADDR_WIDTH-1:2]];

    // 同步写入，按字节选通
    always @(posedge clk) begin
        if (we) begin
            if (be[0]) mem[addr[ADDR_WIDTH-1:2]][7:0]   <= wdata[7:0];
            if (be[1]) mem[addr[ADDR_WIDTH-1:2]][15:8]  <= wdata[15:8];
            if (be[2]) mem[addr[ADDR_WIDTH-1:2]][23:16] <= wdata[23:16];
            if (be[3]) mem[addr[ADDR_WIDTH-1:2]][31:24] <= wdata[31:24];
        end
    end

endmodule
