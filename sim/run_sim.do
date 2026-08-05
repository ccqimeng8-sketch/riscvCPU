# ============================================================================
# run_sim.do — 批处理仿真 + 保存波形 WLF + 导出文本波形
# 用法:  vsim -c -do sim/run_sim.do
# 输出:  sim/wave_core.wlf (ModelSim 波形，可 GUI 打开)
#        sim/wave_core.txt (文本波形，可直接查看)
# ============================================================================
onerror {resume}

# ---- 重新编译（保证最新） ----
if {[file exists work]} { vdel -all -lib work }
vlib work
vlog -work work rtl/alu.v rtl/imm_gen.v rtl/regfile.v rtl/inst_rom.v rtl/data_ram.v rtl/if_stage.v rtl/if_id_reg.v rtl/id_stage.v rtl/id_ex_reg.v rtl/ex_stage.v rtl/ex_mem_reg.v rtl/mem_stage.v rtl/mem_wb_reg.v rtl/wb_stage.v rtl/hazard_unit.v rtl/riscv_core.v rtl/riscv_soc_top.v sim/tb_riscv_core.v sim/tb_riscv_soc_top.v

# ---- 启动仿真（保存 WLF） ----
vsim -wlf sim/wave_core.wlf work.tb_riscv_core

# ---- 加入波形窗口信号（供 write list 导出） ----
add wave -hex -label clk        /tb_riscv_core/clk
add wave -hex -label pc         /tb_riscv_core/u_core/if_pc
add wave -hex -label inst       /tb_riscv_core/u_core/if_inst
add wave -hex -label fwdA       /tb_riscv_core/u_core/forward_a
add wave -hex -label fwdB       /tb_riscv_core/u_core/forward_b
add wave -label stall           /tb_riscv_core/u_core/stall
add wave -label branch_taken    /tb_riscv_core/u_core/ex_branch_taken
add wave -hex -label alu_result /tb_riscv_core/u_core/ex_alu_result
add wave -hex -label dmem_addr  /tb_riscv_core/u_core/dmem_addr
add wave -hex -label dmem_be    /tb_riscv_core/u_core/dmem_be
add wave -hex -label wb_rd      /tb_riscv_core/u_core/wb_rd
add wave -hex -label wb_wdata   /tb_riscv_core/u_core/wb_wdata

# ---- 记录全部核心信号到 WLF ----
log -r /tb_riscv_core/u_core/*

# ---- 运行全部（600 周期后 Testbench 自动 $finish） ----
run -all

# ---- 导出文本波形 ----
write list -format tcl sim/wave_core.txt

echo "=== 波形已保存: sim/wave_core.wlf ==="
echo "=== 文本波形已保存: sim/wave_core.txt ==="
quit -f
