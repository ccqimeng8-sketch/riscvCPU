# RISC-V RV32I 五级流水线 CPU

基于 Verilog 实现的 **RISC-V RV32I** 指令集五级流水线 CPU，支持完整的 40 条 RV32I 基础指令集与数据冒险/控制冒险处理，并已通过 ModelSim 仿真与 Xilinx Spartan-6 FPGA 上板验证（LED 显示 PASS 标记 + 74HC595 数码管显示执行指令数）。

- **架构**：IF → ID → EX → MEM → WB 五级流水线，哈佛结构（指令/数据存储器分离）
- **冒险控制**：数据前递（Forwarding）、Load-Use 暂停（Stall）、分支冲刷（Flush）
- **目标器件**：Xilinx Spartan-6 XC6SLX9（FTG256）
- **工具链**：ISE Design Suite 14.7 + ModelSim SE
- **时钟**：50 MHz

---

## 目录结构

```
riscvCPU/
├── README.md                      ← 本说明
├── PROJECT_INDEX.md               ← 项目文件索引（查找/维护用）
├── riscv_cpu_architecture.md      ← 设计规范与里程碑（P1-P5）
├── riscv_soc_top.prj              ← ISE 综合工程（源文件列表）
├── riscv_soc_top.bit              ← 已生成的比特流（可直接上板）
├── rtl/                           ← RTL 源码
│   ├── riscv_soc_top.v            ← SoC 顶层（CPU + LED + 数码管）
│   ├── riscv_core.v               ← CPU 核心（流水线与冒险控制）
│   ├── if_stage.v / inst_rom.v    ← IF 取指
│   ├── if_id_reg.v                ← IF/ID 流水线寄存器
│   ├── id_stage.v / regfile.v / imm_gen.v ← ID 译码
│   ├── id_ex_reg.v                ← ID/EX 流水线寄存器
│   ├── ex_stage.v / alu.v         ← EX 执行
│   ├── ex_mem_reg.v               ← EX/MEM 流水线寄存器
│   ├── mem_stage.v / data_ram.v   ← MEM 访存
│   ├── mem_wb_reg.v               ← MEM/WB 流水线寄存器
│   ├── wb_stage.v                 ← WB 写回
│   ├── hazard_unit.v              ← 冒险控制单元
│   └── seg_595.v                  ← 74HC595 数码管动态扫描驱动
├── sim/                           ← 仿真与测试
│   ├── asm/                       ← 测试程序生成器 + 存储器镜像
│   │   ├── gen_test.py            ← RV32I 解释器 + 测试程序生成器（40 条指令全覆盖）
│   │   ├── inst.mem               ← 指令存储器镜像
│   │   ├── data.mem               ← 数据存储器初值
│   │   └── expect.mem             ← 寄存器最终期望值（自动比对用）
│   ├── tb_riscv_core.v            ← CPU 核心 Testbench
│   ├── tb_riscv_soc_top.v         ← SoC 顶层 Testbench
│   ├── tb_seg_595.v               ← 数码管驱动自检 Testbench
│   ├── run_sim.do                 ← 批处理仿真（导出 WLF）
│   ├── run_vcd.do                 ← 仿真 + 导出 VCD
│   ├── run_wave.do                ← GUI 波形查看
│   └── wave_ascii.py              ← VCD 转 ASCII 周期波形图
└── ucf/
    └── riscvCPU.ucf               ← 引脚与时序约束
```

---

## 快速开始

### 1. 仿真验证 CPU 核心

```bash
# 在项目根目录启动 ModelSim（必须，保证能找到 sim/asm/*.mem 与 modelsim.ini）
vsim -c -do sim/run_sim.do      # 批处理仿真，输出 sim/wave_core.wlf
vsim -c -do sim/run_vcd.do      # 导出 VCD（内部信号需 -voptargs="+acc"）
vsim -gui -do sim/run_wave.do   # 打开波形窗口查看
```

Testbench 会自动读取 `sim/asm/expect.mem` 并比对全部 32 个寄存器最终值，仿真结束打印 **PASS/FAIL**。

### 2. 查看 ASCII 周期波形

```bash
python sim/wave_ascii.py 0 160   # 每列 = 1 个时钟周期
```

### 3. 重新生成测试程序与存储器镜像

```bash
python sim/asm/gen_test.py       # 生成 inst.mem / data.mem / expect.mem
```

### 4. 综合与上板（ISE 14.7）

```bash
xst -ifn riscv_soc_top.prj            # 1. 综合
ngdbuild -uc ucf/riscvCPU.ucf riscv_soc_top.ngc   # 2. 布局约束
map -w riscv_soc_top.ngd              # 3. 映射
par -w riscv_soc_top_map.ncd riscv_soc_top.ncd    # 4. 布局布线
bitgen riscv_soc_top.ncd              # 5. 生成比特流
```

通过 iMPACT 下载 `riscv_soc_top.bit` 后，按复位键重跑程序，板级现象应为：

| 外设 | 预期现象 |
|------|---------|
| LED[3:0] | 显示 `0101`（测试程序写 x31=0x5A5 PASS 标记的低 4 位） |
| 74HC595 数码管 | 右侧两位显示 `74`（执行完成的指令数） |

---

## 设计要点

### 五级流水线

```
       ┌─────┐   ┌─────┐   ┌─────┐   ┌─────┐   ┌─────┐
  PC → │ IF  │ → │ ID  │ → │ EX  │ → │ MEM │ → │ WB  │ → RegFile
       └─────┘   └─────┘   └─────┘   └─────┘   └─────┘
        inst_rom   regfile    alu      数据RAM   写回选择
```

- **IF**：指令存储器组合读出，PC 顺序 +4，跳转目标由 EX 级回传
- **ID**：指令译码、立即数扩展（I/S/B/U/J 型）、寄存器堆读出
- **EX**：数据前递、ALU 运算、分支判定、跳转地址计算
- **MEM**：按字节使能读写数据 RAM（支持 lb/lbu/lh/lhu/lw 与 sb/sh/sw）
- **WB**：ALU 结果 / 访存数据选择写回

### 冒险处理

- **数据冒险**：EX/MEM、MEM/WB 两级前递；Load-Use 冲突自动暂停一拍
- **控制冒险**：分支在 EX 级判定，命中时冲刷 IF/ID 与 ID/EX 两级流水线

### 板级外设（riscv_soc_top）

- **LED**：锁存 x31 写回值，低 4 位驱动 4 个 LED（PASS 标记 = 0101）
- **数码管**：`debug_wb_we` 计数（= 实际执行完成的指令数）→ BCD 拆分 → 74HC595 动态扫描显示
- **74HC595 驱动**（对齐正点原子 X9 参考示例）：
  - 段码 **共阳**（低电平点亮），位选 **高有效**，个位 = bit5（6 位管右端）
  - 16 位数据帧 `{位选, 段码}`，MSB first，STCP 上升沿一次锁存（避免扫描鬼影）

---

## 验证结果

- **功能仿真**：40 条 RV32I 指令全覆盖，32 个寄存器最终值与解释器期望值一致 → **PASS**
- **数码管驱动**：4 种参数组合（共阳/共阴/顺序/极性）全部通过帧数据比对
- **时序收敛**（ISE trce）：SETUP slack +3.028 ns，HOLD slack +0.403 ns，Timing Score = 0
- **上板验证**：LED = 0101，数码管显示执行指令数

---

## 说明与致谢

- 数码管引脚与驱动时序参考【正点原子】超越者 PRO 开发板资料盘 `16_seg_led` 示例
- 本项目仅供学习研究使用
