# ============================================================================
# run_wave.do — 编译 + 仿真 + 波形显示（tb_riscv_core）
# 用法:  vsim -gui -do sim/run_wave.do
# ============================================================================
onerror {resume}

# ---- 重新编译（保证最新） ----
if {[file exists work]} { vdel -all -lib work }
vlib work
vlog -work work rtl/alu.v rtl/imm_gen.v rtl/regfile.v rtl/inst_rom.v rtl/data_ram.v rtl/if_stage.v rtl/if_id_reg.v rtl/id_stage.v rtl/id_ex_reg.v rtl/ex_stage.v rtl/ex_mem_reg.v rtl/mem_stage.v rtl/mem_wb_reg.v rtl/wb_stage.v rtl/hazard_unit.v rtl/riscv_core.v rtl/riscv_soc_top.v sim/tb_riscv_core.v sim/tb_riscv_soc_top.v

# ---- 启动仿真 ----
vsim work.tb_riscv_core

# ---- 波形窗口与信号 ----
if {[llength [wl list]] > 0} { wl clear }

add wave -divider "时钟/复位"
add wave -hex -label clk        /tb_riscv_core/clk
add wave -hex -label rst_n      /tb_riscv_core/rst_n

add wave -divider "IF 级（取指）"
add wave -hex -label pc         /tb_riscv_core/u_core/if_pc
add wave -hex -label inst       /tb_riscv_core/u_core/if_inst
add wave -label stall           /tb_riscv_core/u_core/stall
add wave -label flush           /tb_riscv_core/u_core/ex_branch_taken

add wave -divider "ID 级（译码）"
add wave -hex -label rs1_addr   /tb_riscv_core/u_core/id_rs1
add wave -hex -label rs2_addr   /tb_riscv_core/u_core/id_rs2
add wave -hex -label rd_addr    /tb_riscv_core/u_core/id_rd
add wave -hex -label imm        /tb_riscv_core/u_core/id_imm
add wave -label reg_write       /tb_riscv_core/u_core/id_reg_write
add wave -label mem_read        /tb_riscv_core/u_core/id_mem_read
add wave -label mem_write       /tb_riscv_core/u_core/id_mem_write
add wave -label branch          /tb_riscv_core/u_core/id_branch
add wave -label jump            /tb_riscv_core/u_core/id_jump

add wave -divider "EX 级（执行/冒险）"
add wave -hex -label fwdA       /tb_riscv_core/u_core/forward_a
add wave -hex -label fwdB       /tb_riscv_core/u_core/forward_b
add wave -hex -label src1_fwd   /tb_riscv_core/u_core/ex_src1_fwd
add wave -hex -label src2_fwd   /tb_riscv_core/u_core/ex_src2_fwd
add wave -hex -label alu_result /tb_riscv_core/u_core/ex_alu_result
add wave -hex -label pc_target  /tb_riscv_core/u_core/ex_pc_target
add wave -label branch_taken    /tb_riscv_core/u_core/ex_branch_taken

add wave -divider "MEM 级（访存）"
add wave -hex -label dmem_addr  /tb_riscv_core/u_core/dmem_addr
add wave -hex -label dmem_be    /tb_riscv_core/u_core/dmem_be
add wave -hex -label dmem_wdata /tb_riscv_core/u_core/dmem_wdata
add wave -hex -label mem_rdata  /tb_riscv_core/u_core/mem_rdata

add wave -divider "WB 级（写回）"
add wave -label wb_we           /tb_riscv_core/u_core/wb_we
add wave -hex -label wb_rd      /tb_riscv_core/u_core/wb_rd
add wave -hex -label wb_wdata   /tb_riscv_core/u_core/wb_wdata

add wave -divider "关键寄存器"
add wave -hex -label x1  /tb_riscv_core/u_core/u_regfile/mem[1]
add wave -hex -label x6  /tb_riscv_core/u_core/u_regfile/mem[6]
add wave -hex -label x8  /tb_riscv_core/u_core/u_regfile/mem[8]
add wave -hex -label x20 /tb_riscv_core/u_core/u_regfile/mem[20]
add wave -hex -label x22 /tb_riscv_core/u_core/u_regfile/mem[22]
add wave -hex -label x31 /tb_riscv_core/u_core/u_regfile/mem[31]

# ---- 运行全部（600 周期后 Testbench 自动 $finish） ----
run -all

# ---- 显示全部波形 ----
wave zoom full
echo "仿真完成，可拖动波形查看，或 File -> Save 保存波形"
