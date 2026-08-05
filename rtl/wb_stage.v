// ============================================================================
// Module : wb_stage
// Project: RISC-V 五级流水线 CPU (RV32I)
// Description: WB 级（写回）：选择写回数据并写入寄存器堆。
//              - jump_link：pc+4（JAL/JALR 链接）
//              - mem_to_reg[0]：加载数据（字节/半字/字，含符号/零扩展）
//              - 其余：ALU 结果
// ============================================================================

module wb_stage (
    input  [31:0] pc,
    input  [31:0] alu_result,               // 也是访存地址（用于字节选择）
    input  [31:0] mem_rdata,                // 原始存储器读出数据
    input  [4:0]  rd,
    input         reg_write,
    input  [1:0]  mem_to_reg,
    input  [1:0]  mem_size,
    input         mem_sign,
    input         jump_link,
    output reg [31:0] wb_data,
    output reg [4:0]  wb_rd,
    output reg        wb_we
);

    reg [31:0] loaded_data;

    // ---------------- 加载数据扩展（字节/半字选择 + 符号/零扩展） ----------------
    always @(*) begin
        loaded_data = mem_rdata;
        case (mem_size)
            2'b00: begin
                case (alu_result[1:0])
                    2'b00:   loaded_data = {24'b0, mem_rdata[7:0]};
                    2'b01:   loaded_data = {24'b0, mem_rdata[15:8]};
                    2'b10:   loaded_data = {24'b0, mem_rdata[23:16]};
                    default: loaded_data = {24'b0, mem_rdata[31:24]};
                endcase
                if (mem_sign)
                    loaded_data = {{24{loaded_data[7]}}, loaded_data[7:0]};
            end
            2'b01: begin
                loaded_data = alu_result[1] ? {16'b0, mem_rdata[31:16]}
                                            : {16'b0, mem_rdata[15:0]};
                if (mem_sign)
                    loaded_data = {{16{loaded_data[15]}}, loaded_data[15:0]};
            end
            default: loaded_data = mem_rdata;      // LW
        endcase
    end

    // ---------------- 写回数据选择 ----------------
    always @(*) begin
        wb_we  = reg_write;
        wb_rd  = rd;
        if (jump_link)
            wb_data = pc + 32'd4;                  // JAL/JALR 链接地址
        else if (mem_to_reg[0])
            wb_data = loaded_data;                 // 加载
        else
            wb_data = alu_result;                  // ALU 结果 / 立即数
    end

endmodule
