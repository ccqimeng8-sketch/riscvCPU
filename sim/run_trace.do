# cycle-by-cycle examine trace for debugging
onerror {resume}

if {[file exists work]} { vdel -all -lib work }
vlib work
vlog -work work rtl/alu.v rtl/imm_gen.v rtl/regfile.v rtl/inst_rom.v rtl/data_ram.v rtl/if_stage.v rtl/if_pair_check.v rtl/if_id_reg.v rtl/id_stage.v rtl/issue_logic.v rtl/id_ex_reg.v rtl/ex_stage.v rtl/ex_mem_reg.v rtl/mem_stage.v rtl/mem_wb_reg.v rtl/wb_stage.v rtl/hazard_unit.v rtl/riscv_core.v rtl/riscv_soc_top.v sim/tb_riscv_core.v sim/tb_riscv_soc_top.v

vsim -voptargs="+acc" work.tb_riscv_core
onfinish stop

set sigs {
    {if_pc   /tb_riscv_core/u_core/if_pc}
    {fpc     /tb_riscv_core/u_core/ifid_pc}
    {i0      /tb_riscv_core/u_core/ifid_inst0}
    {i1      /tb_riscv_core/u_core/ifid_inst1}
    {pv      /tb_riscv_core/u_core/id_pair_valid}
    {st      /tb_riscv_core/u_core/stall}
    {ff      /tb_riscv_core/u_core/flush_ifid}
    {fx      /tb_riscv_core/u_core/flush_idex}
    {epc     /tb_riscv_core/u_core/idex_pc_0}
    {erd     /tb_riscv_core/u_core/idex_rd_0}
    {ers1    /tb_riscv_core/u_core/idex_rs1_addr_0}
    {ed1     /tb_riscv_core/u_core/idex_rs1_0}
    {ejp     /tb_riscv_core/u_core/idex_jump_0}
    {ejr     /tb_riscv_core/u_core/idex_jalr_0}
    {ebr     /tb_riscv_core/u_core/idex_branch_0}
    {ef3     /tb_riscv_core/u_core/idex_funct3_0}
    {ev      /tb_riscv_core/u_core/idex_pair_valid}
    {bt      /tb_riscv_core/u_core/ex_branch_taken}
    {tgt     /tb_riscv_core/u_core/ex_pc_target}
    {a0      /tb_riscv_core/u_core/ex_alu_result_0}
    {a1      /tb_riscv_core/u_core/ex_alu_result_1}
    {fa0     /tb_riscv_core/u_core/forward_a0}
    {fb0     /tb_riscv_core/u_core/forward_b0}
    {s1      /tb_riscv_core/u_core/ex_src1_fwd_0}
    {s2      /tb_riscv_core/u_core/ex_src2_fwd_0}
    {mr0     /tb_riscv_core/u_core/exmem_rd_0}
    {mr1     /tb_riscv_core/u_core/exmem_rd_1}
    {mw0     /tb_riscv_core/u_core/exmem_reg_write_0}
    {mw1     /tb_riscv_core/u_core/exmem_reg_write_1}
    {ma0     /tb_riscv_core/u_core/exmem_alu_result_0}
    {ma1     /tb_riscv_core/u_core/exmem_alu_result_1}
    {w0      /tb_riscv_core/u_core/wb_we_0}
    {w1      /tb_riscv_core/u_core/wb_we_1}
    {wr0     /tb_riscv_core/u_core/wb_rd_0}
    {wr1     /tb_riscv_core/u_core/wb_rd_1}
    {wd0     /tb_riscv_core/u_core/wb_wdata_0}
    {wd1     /tb_riscv_core/u_core/wb_wdata_1}
    {hmw0    /tb_riscv_core/u_core/u_hazard_unit/memwb_reg_write_0}
    {hmd0    /tb_riscv_core/u_core/u_hazard_unit/memwb_rd_0}
    {hmw1    /tb_riscv_core/u_core/u_hazard_unit/memwb_reg_write_1}
    {hmd1    /tb_riscv_core/u_core/u_hazard_unit/memwb_rd_1}
    {hex0    /tb_riscv_core/u_core/u_hazard_unit/exmem_reg_write_0}
    {hed0    /tb_riscv_core/u_core/u_hazard_unit/exmem_rd_0}
    {hex1    /tb_riscv_core/u_core/u_hazard_unit/exmem_reg_write_1}
    {hed1    /tb_riscv_core/u_core/u_hazard_unit/exmem_rd_1}
    {hxmr0   /tb_riscv_core/u_core/u_hazard_unit/exmem_mem_read_0}
    {hxmr1   /tb_riscv_core/u_core/u_hazard_unit/exmem_mem_read_1}
    {far0    /tb_riscv_core/u_core/u_hazard_unit/forward_a0_r}
    {fbr0    /tb_riscv_core/u_core/u_hazard_unit/forward_b0_r}
}

run 190000 ps
set cyc 0
set fp [open sim/cycle_trace.txt w]
while {[expr {$cyc < 595}]} {
    run 10000 ps          ;# 采样点：时钟周期中点，避开沿上组合逻辑竞争
    set row [format "%4d" $cyc]
    foreach s $sigs {
        set name [lindex $s 0]
        set path [lindex $s 1]
        set v [examine -radix hex $path]
        append row "\t" $v
    }
    puts $fp $row
    incr cyc
    run 10000 ps
}
close $fp
quit -f
