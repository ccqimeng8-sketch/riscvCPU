// ============================================================================
// Module : inst_rom
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: 指令存储器（只读），64-bit 宽输出，每周期读出两条指令。
//              内部仍以 32-bit 字存储（兼容 $readmemh 加载），读出时拼接
//              连续两字为 64-bit：inst_data = {mem[addr_word+1], mem[addr_word]}。
//              组合读出；Spartan-6 上综合为分布式 RAM，或 2 块 BRAM 级联。
// ============================================================================

module inst_rom #(
    parameter ADDR_WIDTH = 12,                 // 字节地址宽度，默认 4KB
    parameter MEM_FILE   = "sim/asm/inst.mem"
)(
    input  [ADDR_WIDTH-1:0] addr,              // 字节地址（按字对齐）
    output [63:0]           inst_data           // {PC+4 指令, PC 指令}
);

    localparam DEPTH = 1 << (ADDR_WIDTH - 2);  // 32-bit 字数

    reg [31:0] mem [0:DEPTH-1];

    initial begin
        $readmemh(MEM_FILE, mem);
    end

    // 字地址（忽略低 2 位）
    wire [ADDR_WIDTH-3:0] word_addr = addr[ADDR_WIDTH-1:2];

    // 拼接连续两字输出 64-bit
    assign inst_data = {mem[word_addr + 1'b1], mem[word_addr]};

endmodule
