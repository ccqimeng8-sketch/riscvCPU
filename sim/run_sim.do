# ============================================================================
# run_sim.do — 批处理仿真 + 保存波形 WLF + 导出文本波形 (双发射版)
# 用法:  vsim -c -do sim/run_sim.do
# 输出:  sim/wave_core.wlf (ModelSim 波形，可 GUI 打开)
#        sim/wave_core.txt (文本波形，可直接查看)
# ============================================================================
onerror {resume}

# ---- 重新编译（保证最新） ----
if {[file exists work]} { vdel -all -lib work }
vlib work
vlog -work work rtl/alu.v rtl/imm_gen.v rtl/regfile.v rtl/inst_rom.v rtl/data_ram.v rtl/if_stage.v rtl/if_pair_check.v rtl/if_id_reg.v rtl/id_stage.v rtl/issue_logic.v rtl/id_ex_reg.v rtl/ex_stage.v rtl/ex_mem_reg.v rtl/mem_stage.v rtl/mem_wb_reg.v rtl/wb_stage.v rtl/hazard_unit.v rtl/riscv_core.v rtl/riscv_soc_top.v sim/tb_riscv_core.v sim/tb_riscv_soc_top.v

# ---- 启动仿真（保存 WLF） ----
vsim -voptargs="+acc" -wlf sim/wave_core.wlf work.tb_riscv_core
onfinish stop

# ---- 加入波形窗口信号（双发射版） ----
add wave -hex -label clk          /tb_riscv_core/clk
add wave -hex -label pc           /tb_riscv_core/u_core/if_pc
add wave -hex -label inst_data    /tb_riscv_core/u_core/if_inst_data
add wave -hex -label inst0        /tb_riscv_core/u_core/ifid_inst0
add wave -hex -label inst1        /tb_riscv_core/u_core/ifid_inst1
add wave -label pair_valid        /tb_riscv_core/u_core/id_pair_valid
add wave -label stall             /tb_riscv_core/u_core/stall
add wave -label branch_taken      /tb_riscv_core/u_core/ex_branch_taken
add wave -hex -label alu0_result  /tb_riscv_core/u_core/ex_alu_result_0
add wave -hex -label alu1_result  /tb_riscv_core/u_core/ex_alu_result_1
add wave -hex -label fwd_a0       /tb_riscv_core/u_core/forward_a0
add wave -hex -label fwd_b0       /tb_riscv_core/u_core/forward_b0
add wave -hex -label fwd_a1       /tb_riscv_core/u_core/forward_a1
add wave -hex -label fwd_b1       /tb_riscv_core/u_core/forward_b1
add wave -hex -label wb_we_0      /tb_riscv_core/u_core/wb_we_0
add wave -hex -label wb_rd_0      /tb_riscv_core/u_core/wb_rd_0
add wave -hex -label wb_data_0    /tb_riscv_core/u_core/wb_wdata_0
add wave -hex -label wb_we_1      /tb_riscv_core/u_core/wb_we_1
add wave -hex -label wb_rd_1      /tb_riscv_core/u_core/wb_rd_1
add wave -hex -label wb_data_1    /tb_riscv_core/u_core/wb_wdata_1

# ---- 加入列表窗口信号（用于导出文本波形） ----
add list -hex /tb_riscv_core/clk /tb_riscv_core/u_core/if_pc \
    /tb_riscv_core/u_core/if_inst_data /tb_riscv_core/u_core/ifid_inst0 \
    /tb_riscv_core/u_core/ifid_inst1 /tb_riscv_core/u_core/id_pair_valid \
    /tb_riscv_core/u_core/stall /tb_riscv_core/u_core/ex_branch_taken \
    /tb_riscv_core/u_core/ex_alu_result_0 /tb_riscv_core/u_core/ex_alu_result_1 \
    /tb_riscv_core/u_core/forward_a0 /tb_riscv_core/u_core/forward_b0 \
    /tb_riscv_core/u_core/forward_a1 /tb_riscv_core/u_core/forward_b1 \
    /tb_riscv_core/u_core/wb_we_0 /tb_riscv_core/u_core/wb_rd_0 \
    /tb_riscv_core/u_core/wb_wdata_0 /tb_riscv_core/u_core/wb_we_1 \
    /tb_riscv_core/u_core/wb_rd_1 /tb_riscv_core/u_core/wb_wdata_1 \
    /tb_riscv_core/u_core/flush_ifid /tb_riscv_core/u_core/flush_idex \
    /tb_riscv_core/u_core/idex_pc_0 /tb_riscv_core/u_core/idex_rd_0 \
    /tb_riscv_core/u_core/idex_rs1_addr_0 /tb_riscv_core/u_core/idex_rs2_addr_0 \
    /tb_riscv_core/u_core/idex_jump_0 /tb_riscv_core/u_core/idex_jalr_0 \
    /tb_riscv_core/u_core/idex_branch_0 /tb_riscv_core/u_core/idex_funct3_0 \
    /tb_riscv_core/u_core/idex_reg_write_0 /tb_riscv_core/u_core/idex_pair_valid \
    /tb_riscv_core/u_core/ex_pair_valid /tb_riscv_core/u_core/ex_pc_target \
    /tb_riscv_core/u_core/ex_src1_fwd_0 /tb_riscv_core/u_core/ex_src2_fwd_0 \
    /tb_riscv_core/u_core/exmem_rd_0 /tb_riscv_core/u_core/exmem_rd_1 \
    /tb_riscv_core/u_core/exmem_reg_write_0 /tb_riscv_core/u_core/exmem_reg_write_1 \
    /tb_riscv_core/u_core/exmem_alu_result_0 /tb_riscv_core/u_core/exmem_alu_result_1

# ---- 记录全部核心信号到 WLF ----
log -r /tb_riscv_core/u_core/*

# ---- 运行全部（600 周期后 Testbench 自动 $finish） ----
run -all

# ---- 导出文本波形 ----
write list sim/wave_core.txt

echo "=== 波形已保存: sim/wave_core.wlf ==="
echo "=== 文本波形已保存: sim/wave_core.txt ==="
quit -f
