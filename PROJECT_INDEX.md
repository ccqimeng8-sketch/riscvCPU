# RISC-V RV32I 五级流水线 CPU 项目索引

> 本文件是项目的**总索引**，用于快速定位 RTL / 仿真 / 测试 / 综合 / 板级验证相关文件。
> 修改代码或新增文件后，请同步更新本索引。

---

## 1. 项目概览

| 项目 | 说明 |
|------|------|
| 架构 | RISC-V RV32I 五级流水线 CPU（IF → ID → EX → MEM → WB），哈佛结构 |
| 目标器件 | Xilinx Spartan-6 XC6SLX9（TQG144/FTG256，实际使用 FTG256） |
| 工具链 | ISE Design Suite 14.7（xst/ngdbuild/map/par/bitgen）+ ModelSim SE |
| 时钟 | 50 MHz 系统时钟（UCF 约束 20 ns） |
| 验证范围 | 40 条 RV32I 指令全覆盖 + 冒险场景 + 74HC595 数码管显示 |

### 顶层层次结构

```
riscv_soc_top (rtl/riscv_soc_top.v)          —— 板级 SoC 顶层
├── riscv_core (rtl/riscv_core.v)            —— CPU 核心
│   ├── if_stage + inst_rom                  —— IF 取指（组合读 inst.mem）
│   ├── if_id_reg                            —— IF/ID 流水线寄存器
│   ├── id_stage + regfile + imm_gen + control—— ID 译码
│   ├── id_ex_reg                            —— ID/EX 流水线寄存器
│   ├── ex_stage + alu                       —— EX 执行
│   ├── ex_mem_reg                           —— EX/MEM 流水线寄存器
│   ├── mem_stage + data_ram                 —— MEM 访存（读 data.mem）
│   ├── mem_wb_reg                           —— MEM/WB 流水线寄存器
│   ├── wb_stage                             —— WB 写回
│   └── hazard_unit                          —— 冒险控制（前递/暂停/冲刷）
└── seg_595 (rtl/seg_595.v)                  —— 双 74HC595 数码管动态扫描驱动
```

---

## 2. 目录总览

```
riscvCPU/
├── PROJECT_INDEX.md        ← 本索引
├── riscv_cpu_architecture.md  —— 设计规范（P1-P5 里程碑）
├── riscv_soc_top.prj       —— ISE 工程文件（XST 综合源文件列表）
├── riscv_soc_top.bit       —— 最新比特流（可下载到板卡）
├── rtl/                    —— RTL 源码（全部 Verilog）
├── sim/                    —— 仿真与测试
│   ├── asm/                —— 测试程序生成器 + 存储器镜像
│   ├── work/               —— ModelSim 编译库（可删）
│   ├── *.do                —— ModelSim 批处理脚本
│   └── tb_*.v              —— Testbench
├── ucf/riscvCPU.ucf        —— 引脚与时序约束
├── xst/ work/ _ngo/ ...    —— ISE 中间产物（可删，重建即可）
└── *.log / *_xst.xrpt ...  —— ISE 实现日志与报告
```

---

## 3. RTL 源码索引（rtl/）

### 3.1 CPU 核心

| 文件 | 模块 | 作用 | 备注 |
|------|------|------|------|
| riscv_core.v | `riscv_core` | 核心：连接五级流水线与冒险控制，导出 debug_* 调试口 | 4 个 debug 输出：`debug_pc`(32)/`debug_wb_we`(1)/`debug_wb_rd`(5)/`debug_wb_wdata`(32) |
| if_stage.v | `if_stage` | IF 取指：PC 生成（顺序+跳转），例化 inst_rom | 跳转目标来自 EX 级回传 |
| inst_rom.v | `inst_rom` | 指令 ROM，组合读出，`$readmemh` 从 `sim/asm/inst.mem` 加载 | 参数 `MEM_FILE`/`ADDR_WIDTH`(默认12,4KB) |
| if_id_reg.v | `if_id_reg` | IF/ID 寄存器，支持 stall/flush | 冒险控制输入 |
| id_stage.v | `id_stage` | ID 译码：指令分解、控制信号生成、立即数扩展 | 内部例化 regfile / imm_gen / control |
| regfile.v | `regfile` | 32×32 寄存器堆，2 读 1 写 | 写 x0 无效 |
| imm_gen.v | `imm_gen` | 立即数扩展（I/S/B/U/J 型） | |
| id_ex_reg.v | `id_ex_reg` | ID/EX 寄存器，支持 stall/flush | |
| ex_stage.v | `ex_stage` | EX 执行：前递选择、ALU、分支判定、跳转目标计算 | 输出 `ex_branch_taken` |
| alu.v | `alu` | ALU：加减/逻辑/移位/比较（SLT/SLTU） | |
| ex_mem_reg.v | `ex_mem_reg` | EX/MEM 寄存器 | |
| mem_stage.v | `mem_stage` | MEM 访存：地址/字节使能生成，例化 data_ram | 支持 lb/lbu/lh/lhu/lw + sb/sh/sw |
| data_ram.v | `data_ram` | 数据 RAM，`$readmemh` 从 `sim/asm/data.mem` 加载 | 参数 `MEM_FILE` |
| mem_wb_reg.v | `mem_wb_reg` | MEM/WB 寄存器 | |
| wb_stage.v | `wb_stage` | WB 写回：ALU 结果 / 访存数据选择 | 输出 `wb_we/wb_rd/wb_wdata` |
| hazard_unit.v | `hazard_unit` | 冒险控制：load-use 暂停、EX/MEM、MEM/WB 前递、分支冲刷 | 输出 forward_a/b、stall、flush_* |

### 3.2 板级外设

| 文件 | 模块 | 作用 | 备注 |
|------|------|------|------|
| riscv_soc_top.v | `riscv_soc_top` | SoC 顶层：例化 CPU + LED PASS 锁存 + 指令计数 + 数码管 | 见 §5 |
| seg_595.v | `seg_595` | 双 74HC595 动态扫描驱动（2 位数码管） | 关键参数见 §5.3 |

---

## 4. 仿真与测试索引（sim/）

### 4.1 Testbench

| 文件 | DUT | 验证内容 | 结果判定 |
|------|-----|---------|---------|
| tb_riscv_core.v | riscv_core | CPU 核心：自动比对 32 个寄存器最终值与 expect.mem | 打印 PASS/FAIL + 出错明细；含 `exec_cnt` 计数（期望 74） |
| tb_riscv_soc_top.v | riscv_soc_top | 顶层连接：LED=PASS(0101)、UART 高、seg_stcp 有上升沿 | 跑 80000 周期(1.6ms) 覆盖 595 首次刷新 |
| tb_seg_595.v | seg_595 | 4 种参数组合（默认/共阴/顺序反转/位选反相），软件模拟 595 移位链比对帧数据 | 期望帧见 §5.3，全组合 ALL PASSED |

### 4.2 ModelSim 脚本（必须从项目根目录启动 vsim）

| 脚本 | 用途 | 关键点 |
|------|------|--------|
| run_sim.do | 核心批处理仿真：编译→vsim→log→run→导出 WLF | 输出 sim/wave_core.wlf |
| run_vcd.do | 仿真并导出 VCD（供 ASCII 波形） | **必须 `-voptargs="+acc"`**，否则内部信号为 X |
| run_wave.do | GUI 波形查看（vsim -gui） | 分组添加各流水级信号 + 关键寄存器 |

常用命令：
```
vsim -c -do sim/run_sim.do      # 批处理仿真（核心）
vsim -c -do sim/run_vcd.do      # 导出 VCD
vsim -gui -do sim/run_wave.do   # 打开波形
python sim/wave_ascii.py 0 160  # VCD 转 ASCII 周期图（在项目根目录执行）
```

### 4.3 波形工具

| 文件 | 用途 |
|------|------|
| wave_ascii.py | 把 wave_core.vcd 转成 ASCII 周期波形图；`python sim/wave_ascii.py <起始周期> <结束周期>` |

---

## 5. 板级验证（riscv_soc_top + UCF）

### 5.1 顶层功能

- **LED**：测试程序结束时写 `x31=0x5A5`（PASS），顶层锁存低 4 位 → LED 显示 `0101`
- **数码管**：`inst_cnt` 对 `debug_wb_we` 计数（= 执行完成指令数），BCD 拆十位/个位 → seg_595 显示；期望显示 **74**
- **UART**：预留，恒输出高电平

### 5.2 引脚约束（ucf/riscvCPU.ucf）

| 端口 | 引脚 | 说明 |
|------|------|------|
| sys_clk | M9 | 50MHz 系统时钟（PERIOD 20ns） |
| sys_rst_n | P11 | 复位（低有效） |
| led[3:0] | R5/M6/M7/T3 | LED（0101 = 低2位R5/M6亮） |
| key[3:0] | R3/N6/N5/P5 | 按键（预留） |
| uart_rxd/txd | M12/N11 | UART 预留 |
| seg_stcp | G12 | 74HC595 RCLK（存储时钟） |
| seg_shcp | H11 | 74HC595 SRCLK（移位时钟） |
| seg_ds | N14 | 74HC595 SER（串行数据） |

### 5.3 seg_595 关键参数（对齐正点原子 X9 示例）

| 参数 | 默认 | 含义 |
|------|------|------|
| SCAN_CNT | 50000 | 每位刷新间隔（50MHz≈1ms） |
| SEG_ACTIVE_HIGH | 0 | 段码极性：0=共阳（低点亮，正点原子）；1=共阴 |
| SEL_ACTIVE_HIGH | 1 | 位选极性：1=高选通 |
| SEL_FIRST | 1 | 级联顺序：1=先发位选后段码 |
| SEL_BASE | 5 | 位选最低有效位：个位=bit5，十位=bit4（6 位管右端两位） |

**发送帧格式**（16 bit，MSB first）：`{sel[7:0], seg[7:0]}`，STCP 上升沿锁存。
共阳段码 = ~共阴段码（0→0xF8, 1→0xF9, ..., 7→0xF8 等按 `~seg_code`）。
仿真期望帧（disp=0x57）：默认组合 0x20F8 / 0x1092（个位7→0xF8，十位5→0x92）。

---

## 6. 测试程序（sim/asm/）

| 文件 | 用途 | 备注 |
|------|------|------|
| gen_test.py | RV32I 解释器 + 测试程序生成器 | 88 条指令，40 条 ISA 全覆盖 + 冒险场景；`python gen_test.py` 重新生成 |
| inst.mem | 指令存储器镜像（88 条机器码） | 末条 `00000063` = beq x0,x0,0（死循环停机） |
| data.mem | 数据存储器初值 | |
| expect.mem | 最终寄存器期望值（解释器生成） | tb_riscv_core 自动比对 |

---

## 7. 综合/实现/下载

### 7.1 ISE 命令链（依次执行）

```
xst -ifn riscv_soc_top.prj            # 综合（.prj 中按序列出全部 rtl/*.v）
ngdbuild -uc ucf/riscvCPU.ucf riscv_soc_top.ngc
map -w riscv_soc_top.ngd
par -w riscv_soc_top_map.ncd riscv_soc_top.ncd
bitgen riscv_soc_top.ncd
```

> 注意：`.prj` 必须包含全部 RTL 文件（含 seg_595.v、riscv_soc_top.v）；
> UCF 只约束顶层实际使用端口。

### 7.2 实现报告（当前收敛）

- **SETUP slack: +3.028 ns，HOLD slack: +0.403 ns，Timing Score = 0**（时序满足）
- 历史教训：LITERAL 约束必须放 UCF 正确语法，否则约束不生效（map/trce 报无时序约束）

### 7.3 下载（iMPACT）

1. 加载 `riscv_soc_top.bit`
2. 检查器件：xc6slx9-ftg256（TQG144 P 编号无效，需用 FTG256 引脚）
3. Program → 完成后按复位键重跑；预期 **LED=0101，数码管显示 74**

---

## 8. 常见问题与注意事项（经验教训）

1. **仿真必须先建 work 库**：do 脚本已含 `vlib work` / `vdel -all`。
2. **波形内部信号为 X**：必须 `-voptargs="+acc"`（run_vcd.do 已加；run_sim.do 未加，只能看已 add 的信号）。
3. **readmemh 路径**：vsim 必须在项目根目录（modelsim.ini 所在处）启动，才能找到 `sim/asm/*.mem`。
4. **引脚定位**：正点原子超越者 PRO 的 FTG256 封装，不能直接套用 TQG144 的 P 编号；查 `.pkg` 或用户提供。
5. **数码管极性**：板子为**共阳 + 位选高有效 + 个位=bit5 + 先位选后段码**（正点原子 X9 示例），与常见共阴例程相反，务必用默认参数。
6. **Verilog-2001 声明顺序**：ISE 工具要求先声明 wire/reg 再使用 localparam/function，注意书写顺序。
7. **数码管显示"74/75 抖动"**：涉及扫描刷新与 inst_cnt 更新时机，排查时先确认程序是否真正停机（beq 死循环后再无 wb_we），再检查段码/位选极性。

---

## 9. 可删除的中间产物（重新生成）

- `sim/work/`、根目录 `work/`：ModelSim 编译库
- `xst/`、`_ngo/`、`_xmsgs/`、`planAhead_run_*/`、`xlnx_auto_0_xdb/`：ISE 中间产物
- `riscv_soc_top.{ncd,ngd,ngc,pcf,par,syr,xdl,...}` 等实现中间文件
- 各类 `*.log`、`*.xrpt`、`*.twr`

**保留**：`rtl/`、`sim/`（含 asm）、`ucf/`、`riscv_soc_top.prj`、`.xise/.gise`、`riscv_soc_top.bit`、`PROJECT_INDEX.md`、`riscv_cpu_architecture.md`
