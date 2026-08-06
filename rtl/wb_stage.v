// ============================================================================
// Module : wb_stage
// Project: RISC-V 双发射五级流水线 CPU (RV32I)
// Description: WB 级（双写回）：两路独立的写回数据选择逻辑。
//              - jump_link：pc+4 / pc+8（inst0 链接 PC+4，inst1 链接 PC+8）
//              - mem_to_reg[0]：加载数据（含字节/半字/字扩展）
//              - 其余：ALU 结果
//              - WAW 冲突：双口写同一 rd 时，wdata1（较新指令）覆盖 wdata0
// ============================================================================

module wb_stage (
    // ---- Pipe 0 ----
    input  [31:0] pc_0, alu_result_0,
    input  [31:0] mem_rdata_0,
    input  [4:0]  rd_0,
    input         reg_write_0,
    input  [1:0]  mem_to_reg_0, mem_size_0,
    input         mem_sign_0, jump_link_0,
    // ---- Pipe 1 ----
    input  [31:0] pc_1, alu_result_1,
    input  [31:0] mem_rdata_1,
    input  [4:0]  rd_1,
    input         reg_write_1,
    input  [1:0]  mem_to_reg_1, mem_size_1,
    input         mem_sign_1, jump_link_1,
    input         pair_valid,
    // ---- 写回输出 ----
    output [31:0] wb_data_0, wb_data_1,
    output [4:0]  wb_rd_0, wb_rd_1,
    output        wb_we_0, wb_we_1
);

    // ======================================================================
    // 加载数据扩展（字节/半字 + 符号/零扩展）
    // ======================================================================
    function [31:0] ext_load;
        input [31:0] mem_rdata;
        input [1:0]  mem_size;
        input        mem_sign;
        input [31:0] alu_result;
        reg   [31:0] ld;
        begin
            ld = mem_rdata;
            case (mem_size)
                2'b00: begin  // LB / LBU
                    case (alu_result[1:0])
                        2'b00:   ld = {24'b0, mem_rdata[7:0]};
                        2'b01:   ld = {24'b0, mem_rdata[15:8]};
                        2'b10:   ld = {24'b0, mem_rdata[23:16]};
                        default: ld = {24'b0, mem_rdata[31:24]};
                    endcase
                    if (mem_sign)
                        ld = {{24{ld[7]}}, ld[7:0]};
                end
                2'b01: begin  // LH / LHU
                    ld = alu_result[1] ? {16'b0, mem_rdata[31:16]}
                                       : {16'b0, mem_rdata[15:0]};
                    if (mem_sign)
                        ld = {{16{ld[15]}}, ld[15:0]};
                end
                default: ld = mem_rdata;  // LW
            endcase
            ext_load = ld;
        end
    endfunction

    // ======================================================================
    // 写回数据选择
    // ======================================================================
    function [31:0] wb_data_sel;
        input [31:0] pc, alu_result, mem_rdata;
        input [1:0]  mem_to_reg, mem_size;
        input        mem_sign, jump_link;
        begin
            if (jump_link)
                wb_data_sel = pc + 32'd4;            // JAL/JALR 链接地址
            else if (mem_to_reg[0])
                wb_data_sel = ext_load(mem_rdata, mem_size, mem_sign, alu_result);
            else
                wb_data_sel = alu_result;            // ALU / 立即数
        end
    endfunction

    // ---- Pipe 0 ----
    wire [31:0] data_0 = wb_data_sel(pc_0, alu_result_0, mem_rdata_0,
                                     mem_to_reg_0, mem_size_0,
                                     mem_sign_0, jump_link_0);

    // ---- Pipe 1 ----
    wire [31:0] data_1 = pair_valid ?
        wb_data_sel(pc_1, alu_result_1, mem_rdata_1,
                    mem_to_reg_1, mem_size_1,
                    mem_sign_1, jump_link_1) : 32'b0;

    // ======================================================================
    // 写回输出（含 WAW 处理）
    // ======================================================================
    // WAW 冲突：同一 rd 非零时，pipe1（较新）覆盖 pipe0
    wire waw_conflict = reg_write_0 && reg_write_1 && pair_valid &&
                        (rd_0 != 5'b0) && (rd_0 == rd_1);

    assign wb_we_0   = reg_write_0 && !waw_conflict;
    assign wb_rd_0   = rd_0;
    assign wb_data_0 = data_0;

    assign wb_we_1   = reg_write_1 && pair_valid;
    assign wb_rd_1   = rd_1;
    assign wb_data_1 = data_1;

endmodule
