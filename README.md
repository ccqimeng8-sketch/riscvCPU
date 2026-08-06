# RISC-V 双发射五级流水线 CPU (RV32I)

基于 FPGA 的 RV32I 双发射（2-way in-order superscalar）五级流水线处理器，完整支持 RISC-V 基础整数指令集 **RV32I 全部 40 条指令**，配套模块级 / 核心级 Testbench 自动比对验证，并已在 Spartan-6 上板（LED + 74HC595 数码管）通过。

## 特性

- **流水线架构**：IF → ID(×2) → EX(×2) → MEM(×2) → WB(×2) 五级双发射流水线
- **指令集**：RV32I 全 40 条（R 型 10、I 型算术 9、加载 5、存储 3、分支 6、JAL/JALR、LUI/AUIPC、FENCE/ECALL/EBREAK）
- **指令配对**：激进配对策略，IF 级组合配对检查（`if_pair_check`）与本拍取指对严格一致，杜绝 PC 漂移
- **冒险控制**：
  - 4 源前递（EX/MEM ×2、MEM/WB ×2），EX/MEM 级 Load 不参与前递
  - Load-Use 暂停、分支/跳转冲刷（flush）
  - regfile 写优先（write-through）读口，4R2W 双银行寄存器堆
- **存储**：哈佛结构；64-bit 指令 ROM（每拍取两指令）、True Dual-Port 数据 RAM（字节使能，支持 LB/LH/LW/LBU/LHU/SB/SH/SW）
- **上板外设**：PASS 标记检测（x31 = 0x5A5 → LED 指示）、双 74HC595 驱动数码管动态扫描

## 目录结构

```
rtl/           RTL 源码（20 个模块）
  ├─ riscv_core.v        核心顶层（流水线集成）
  ├─ riscv_soc_top.v     SoC 顶层（LED / 数码管上板）
  ├─ if_stage / if_pair_check / if_id_reg
  ├─ id_stage(×2) / issue_logic / id_ex_reg
  ├─ ex_stage / ex_mem_reg
  ├─ mem_stage / mem_wb_reg
  ├─ wb_stage / hazard_unit / regfile / alu / imm_gen
  └─ inst_rom / data_ram / seg_595
sim/           仿真环境
  ├─ tb/                 17 个模块级 Testbench
  ├─ tb_riscv_core.v     核心级 Testbench（自动比对 32 个寄存器）
  ├─ run_all_tbs.py      模块级批量回归脚本（ModelSim）
  ├─ run_sim.do / run_trace.do / run_vcd.do
  └─ asm/gen_test.py     测试程序生成器（汇编 + 解释器生成期望值）
riscv_cpu_architecture.md   架构设计文档
ucf/ / riscvCPU.gise / riscvCPU.xise   ISE 工程
```

## 仿真验证

**运行环境**：ModelSim SE-64（2020.4），`vsim` 在 PATH 中。

1. **模块级回归**（17 个 TB，覆盖全部 RTL 模块）：

   ```bash
   python sim/run_all_tbs.py
   ```

   期望输出：`ALL MODULE TBS PASSED`（0 FAIL / 0 ERRORS）。

2. **核心级验证**（加载 `sim/asm/inst.mem` 测试程序，600 周期后比对寄存器堆）：

   ```bash
   vsim -c -do sim/run_sim.do
   ```

   期望输出：`==== ALL TESTS PASSED ====`。测试程序覆盖 RV32I 全部 40 条指令以及 RAW 前递、Load-Use 暂停、双发射配对、分支冲刷等冒险场景。

3. **逐周期调试**：`vsim -c -do sim/run_trace.do` 导出 `sim/cycle_trace.txt`。

测试向量由 `sim/asm/gen_test.py` 生成：汇编测试程序 → `inst.mem` / `data.mem`，并用内置 RV32I 解释器生成寄存器期望值 `expect.mem` 供 Testbench 自动比对。

## 上板验证

- 目标：Spartan-6（ISE 工程 `riscvCPU.xise` / `.gise`）
- 约束：`ucf/riscvCPU.ucf`
- 现象：程序执行结束写 x31 = 0x5A5，PASS 标记映射到 LED；数码管显示指令计数等调试信息

## 版本历史

### v1.1.0（当前）
- **修复 IF 级配对反馈时序缺陷**：PC 增量改用当前取指对的组合配对检查（新增 `if_pair_check`），消除取指错位、PC 漂移与 X 传播
- regfile 写优先（write-through）读口，修复同步写 + 异步读的 RAW 断链
- ALU SRA 改为符号右移；`mem_stage` 双 Store 冲突与 Store-Load 字节掩码合并处理
- `id_stage` 译码清零规则（避免 RAW/WAW 误判）；`hazard_unit` 依赖信号显式参数化
- 新增 17 个模块级 Testbench 与批量回归脚本 `run_all_tbs.py`
- 指令存储器零填充，仿真全程无 X；核心级 RV32I 40 条指令验证全部通过

### v1.0.0（初始）
- RISC-V RV32I 双发射五级流水线 CPU 完整项目源码、仿真与上板验证文件
