// ============================================================================
// Module : mem_stage
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: MEM 级（双端口访存）。
//              两套独立的字节选通与写数据对齐逻辑，分别驱动 data_ram 的
//              端口 A（pipe0）和端口 B（pipe1）。
//
//  地址冲突处理：
//    - Store(0) + Store(1) 同一地址：仅 pipe1 写入（后一指令覆盖前一指令）
//    - Store(0) + Load(1) 同一地址且数据宽度一致：Store-to-Load 前递
//    - Load(0) + Store(1) 同一地址：无需特殊处理（读在写之前）
//    - 其他冲突（如 Load+Load 同一地址）：无需处理
// ============================================================================

module mem_stage #(
    parameter DMEM_ADDR_WIDTH = 12,          // 数据存储器字节地址宽度
    parameter DMEM_FILE       = "sim/asm/data.mem"
)(
    input         clk,
    // ---- Pipe 0 ----
    input  [31:0] alu_result_0,               // 访存地址
    input  [31:0] rs2_data_0,                 // 存储数据
    input         mem_write_0,                // 写使能
    input         mem_read_0,                 // 读使能
    input  [1:0]  mem_size_0,                 // 00=字节 01=半字 10=字
    // ---- Pipe 1 ----
    input  [31:0] alu_result_1,
    input  [31:0] rs2_data_1,
    input         mem_write_1,
    input         mem_read_1,
    input  [1:0]  mem_size_1,
    input         pair_valid,
    // ---- 输出 ----
    output [31:0] mem_rdata_0,                // pipe0 读数据
    output [31:0] mem_rdata_1,                // pipe1 读数据
    // 观测信号
    output [3:0]  dmem_be_0, dmem_be_1,
    output [31:0] dmem_addr_0, dmem_addr_1,
    output [31:0] dmem_wdata_0, dmem_wdata_1
);

    // ======================================================================
    // 字节选通生成
    // ======================================================================
    function [3:0] gen_be;
        input mem_write;
        input [1:0] mem_size;
        input [31:0] addr;
        begin
            if (!mem_write)
                gen_be = 4'b0000;
            else begin
                case (mem_size)
                    2'b10: gen_be = 4'b1111;                              // SW
                    2'b01: gen_be = addr[1] ? 4'b1100 : 4'b0011;          // SH
                    default: gen_be = (4'b0001 << addr[1:0]);             // SB
                endcase
            end
        end
    endfunction

    // ======================================================================
    // 写数据对齐（小端）
    // ======================================================================
    function [31:0] align_wdata;
        input [31:0] rs2_data;
        input [1:0] mem_size;
        input [31:0] addr;
        begin
            case (mem_size)
                2'b10: align_wdata = rs2_data;                            // SW
                2'b01: align_wdata = addr[1] ? {rs2_data[15:0], 16'b0}    // SH
                                              : {16'b0, rs2_data[15:0]};
                default: align_wdata = {4{rs2_data[7:0]}};                // SB
            endcase
        end
    endfunction

    // ---- Pipe 0 ----
    wire [3:0]  be_0  = gen_be(mem_write_0, mem_size_0, alu_result_0);
    wire [31:0] wdata_0 = align_wdata(rs2_data_0, mem_size_0, alu_result_0);

    // ---- Pipe 1 ----
    wire        we_1_eff  = pair_valid && mem_write_1;
    wire        re_1_eff  = pair_valid && mem_read_1;
    wire [1:0]  size_1_eff = pair_valid ? mem_size_1 : 2'b10;
    wire [3:0]  be_1  = gen_be(we_1_eff, size_1_eff, alu_result_1);
    wire [31:0] wdata_1 = align_wdata(rs2_data_1, size_1_eff, alu_result_1);

    // ======================================================================
    // 地址冲突检测与处理
    // ======================================================================
    // 同地址检测（按字地址比较）
    wire addr_match = (alu_result_0[DMEM_ADDR_WIDTH-1:2] == alu_result_1[DMEM_ADDR_WIDTH-1:2]);

    // Store(0) + Store(1) 同地址：仅 pipe1 写入
    wire double_store_conflict = mem_write_0 && we_1_eff && addr_match;

    // Store(0) + Load(1) 同地址：需做 Store-to-Load 前递
    wire store_load_conflict = mem_write_0 && re_1_eff && addr_match;

    // 实际驱动到 data_ram 端口 A 的写使能（冲突时灭掉 pipe0 的写）
    wire we_a_eff = mem_write_0 && !double_store_conflict;

    // ======================================================================
    // data_ram 例化
    // ======================================================================
    wire [31:0] rdata_a, rdata_b;

    data_ram #(
        .ADDR_WIDTH (DMEM_ADDR_WIDTH),
        .MEM_FILE   (DMEM_FILE)
    ) u_data_ram (
        .clk     (clk),
        .we_a    (we_a_eff),
        .be_a    (be_0),
        .addr_a  (alu_result_0[DMEM_ADDR_WIDTH-1:0]),
        .wdata_a (wdata_0),
        .rdata_a (rdata_a),
        .we_b    (we_1_eff),
        .be_b    (be_1),
        .addr_b  (alu_result_1[DMEM_ADDR_WIDTH-1:0]),
        .wdata_b (wdata_1),
        .rdata_b (rdata_b)
    );

    // ======================================================================
    // 读数据输出（含 Store-to-Load 前递）
    // ======================================================================
    // Pipe 0 读数据：直接来自端口 A
    assign mem_rdata_0 = rdata_a;

    // Pipe 1 读数据：
    //   Store(0)+Load(1) 同地址冲突 → 将 pipe0 的存储字节按掩码合并进读出字
    //     （load 在 store 之前组合读出，应看到"存储后"的字，而不是只看到存储字节）
    //   否则 → 端口 B 读出
    reg [31:0] merged_store;
    always @(*) begin
        merged_store = rdata_b;
        if (be_0[0]) merged_store[7:0]   = wdata_0[7:0];
        if (be_0[1]) merged_store[15:8]  = wdata_0[15:8];
        if (be_0[2]) merged_store[23:16] = wdata_0[23:16];
        if (be_0[3]) merged_store[31:24] = wdata_0[31:24];
    end

    assign mem_rdata_1 = store_load_conflict ? merged_store : rdata_b;

    // ======================================================================
    // 观测信号
    // ======================================================================
    assign dmem_be_0   = be_0;
    assign dmem_addr_0 = alu_result_0;
    assign dmem_wdata_0 = wdata_0;
    assign dmem_be_1   = be_1;
    assign dmem_addr_1 = alu_result_1;
    assign dmem_wdata_1 = wdata_1;

endmodule
