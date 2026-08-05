// ============================================================================
// Module : inst_rom
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: 指令存储器（只读）。组合读出，$readmemh 从 MEM_FILE 加载。
//              Spartan-6 上综合为分布式 RAM 或 ROM 逻辑；
//              如需 Block RAM（同步读），需在 IF 级补偿一拍。
// ============================================================================

module inst_rom #(
    parameter ADDR_WIDTH = 12,                 // 字节地址宽度，默认 4KB
    parameter MEM_FILE   = "sim/asm/inst.mem"
)(
    input  [ADDR_WIDTH-1:0] addr,              // 字节地址（按字对齐）
    output [31:0]           inst               // 读出指令
);

    localparam DEPTH = 1 << (ADDR_WIDTH - 2);  // 字数

    reg [31:0] mem [0:DEPTH-1];

    initial begin
        $readmemh(MEM_FILE, mem);
    end

    // 组合读出
    assign inst = mem[addr[ADDR_WIDTH-1:2]];

endmodule
