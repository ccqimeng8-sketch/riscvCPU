# ============================================================================
# run_vcd.do — 批处理仿真 + 导出 VCD 波形（文本格式，可转 ASCII 图）
# 用法:  vsim -c -do sim/run_vcd.do
# 输出:  sim/wave_core.vcd
# ============================================================================
onerror {resume}

# ---- 重新编译（保证最新） ----
if {[file exists work]} { vdel -all -lib work }
vlib work
vlog -work work rtl/alu.v rtl/imm_gen.v rtl/regfile.v rtl/inst_rom.v rtl/data_ram.v rtl/if_stage.v rtl/if_id_reg.v rtl/id_stage.v rtl/issue_logic.v rtl/id_ex_reg.v rtl/ex_stage.v rtl/ex_mem_reg.v rtl/mem_stage.v rtl/mem_wb_reg.v rtl/wb_stage.v rtl/hazard_unit.v rtl/riscv_core.v rtl/riscv_soc_top.v sim/tb_riscv_core.v sim/tb_riscv_soc_top.v

# ---- 启动仿真（保留全部内部信号可见性） ----
vsim -voptargs="+acc" work.tb_riscv_core
onfinish stop

# ---- VCD 波形导出（文本格式，可查看） ----
vcd file sim/wave_core.vcd
vcd add -r /tb_riscv_core/u_core/*
vcd add -r /tb_riscv_core/debug_*

# ---- 运行全部（600 周期后 Testbench 自动 $finish） ----
run -all

vcd flush
vcd off

echo "=== VCD 波形已保存: sim/wave_core.vcd ==="
quit -f
