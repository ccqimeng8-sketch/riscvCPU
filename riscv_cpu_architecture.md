# RISC-V CPU 五级流水线架构设计文档

> 平台：Xilinx ISE 14.7 / Spartan-6 FPGA（dfs6lxxx 开发板）
> 时钟：50 MHz 系统时钟（20 ns）；复位：低电平有效 `sys_rst_n`
> 语言：Verilog HDL
> 版本：v0.1（架构草案）

---

## 1. 项目概述

本设计在 FPGA 上实现一个 **RV32I 五级流水线 RISC-V 处理器**，采用经典的

```
IF（取指）→ ID（译码）→ EX（执行）→ MEM（访存）→ WB（写回）
```

结构，支持完整 RV32I 基础指令集，通过**数据前递（Forwarding）**、**载入-使用暂停（Load-Use Stall）**和**分支冲刷（Flush）**解决流水线冒险。

### 1.1 设计目标

| 目标 | 说明 |
|------|------|
| 指令集 | RV32I 全集（40 条指令） |
| 微架构 | 经典五级流水线 |
| 存储器 | Harvard 结构：独立指令存储器 + 数据存储器（Block RAM） |
| 冒险处理 | 数据前递 / Load-Use 暂停 / 分支冲刷 |
| 性能 | 理想 IPC = 1，分支跳转有 2 拍延迟 |
| 验证 | 模块级 Testbench + 指令级程序测试，最终板级验证 |

### 1.2 名词约定

- **前递（Forwarding/Bypass）**：将尚未写回的结果直接旁路到 EX 级，消除部分数据冒险。
- **暂停（Stall）**：冻结流水线一拍，插入气泡（Bubble）。
- **冲刷（Flush）**：清除流水线寄存器内容，插入气泡。

---

## 2. RISC-V ISA 支持范围（RV32I）

### 2.1 指令列表

| 类型 | 指令 | 数量 |
|------|------|------|
| R 型 | `ADD SUB SLL SLT SLTU XOR SRL SRA OR AND` | 10 |
| I 型（算术） | `ADDI SLTI SLTIU XORI ORI ANDI SLLI SRLI SRAI` | 9 |
| I 型（加载） | `LB LH LW LBU LHU` | 5 |
| I 型（跳转） | `JALR` | 1 |
| I 型（杂项） | `FENCE ECALL EBREAK`（FENCE 实现为 NOP） | 3 |
| S 型 | `SB SH SW` | 3 |
| B 型 | `BEQ BNE BLT BGE BLTU BGEU` | 6 |
| U 型 | `LUI AUIPC` | 2 |
| UJ 型 | `JAL` | 1 |
| **合计** | | **40** |

> `ECALL/EBREAK` 在无异常处理的初版中实现为 NOP，后续扩展中断/异常时再实现。

### 2.2 指令格式与立即数

RISC-V 共 6 种指令格式，立即数扩展规则如下（符号位均位于第 31 位）：

| 格式 | 立即数 | 扩展方式 |
|------|--------|----------|
| I | `inst[31:20]` | 12 位符号扩展 |
| S | `{inst[31:25], inst[11:7]}` | 12 位符号扩展 |
| B | `{inst[31], inst[7], inst[30:25], inst[11:8], 1'b0}` | 13 位符号扩展（对齐到偶数地址） |
| U | `{inst[31:12], 12'b0}` | 20 位高位置零（左移 12 位） |
| J | `{inst[31], inst[19:12], inst[20], inst[30:21], 1'b0}` | 21 位符号扩展（对齐到偶数地址） |

---

## 3. 总体架构

### 3.1 顶层框图

```
                  ┌──────────────────────────────────────────────────┐
                  │                   riscv_soc_top                  │
                  │                                                    │
  sys_clk ──────▶ │  ┌──────────────────────────────────────────────┐  │
  sys_rst_n ────▶ │  │                riscv_core（五级流水线）        │  │
                  │  │                                                │  │
                  │  │   IF           ID           EX          MEM   │  │
                  │  │ ┌─────────┐  ┌─────────┐  ┌─────────┐ ┌─────┐ │  │
                  │  │ │ pc_reg   │  │ 译码控制  │  │  ALU    │ │数据 │ │  │
                  │  │ │ 指令存储器│──▶│ 立即数生成│──▶│ 分支判定 │─▶│存储器│ │  │
                  │  │ │  PC+4   │  │ 寄存器堆  │  │ 前递选择 │ │接口 │ │  │
                  │  │ └────┬────┘  └────┬────┘  └────┬────┘ └──┬──┘ │  │
                  │  │      └──────┬──────┘      └─────┬───────┘    │  │
                  │  │        IF/ID           ID/EX   EX/MEM   MEM/WB│  │
                  │  │             └── 冒险控制单元（转发/暂停/冲刷）┘  │  │
                  │  │                     │  WB（写回选择）           │  │
                  │  └────────────────────┴──────────────────────────┘  │
                  │                                                    │
                  │  ┌────────────┐        ┌────────────┐              │
                  │  │  inst_rom  │        │  data_ram  │              │
                  │  │ (Block RAM)│        │ (Block RAM)│              │
                  │  └────────────┘        └────────────┘              │
                  │                                                    │
                  │  led / key / uart 等调试与演示外设                  │
                  └──────────────────────────────────────────────────┘
```

### 3.2 流水线视图

```
  周期:    C1     C2     C3     C4     C5     C6     C7
  I1       IF     ID     EX     MEM    WB
  I2              IF     ID     EX     MEM    WB
  I3                     IF     ID     EX     MEM    WB
  I4                            IF     ID     EX     MEM    WB
```

---

## 4. 五级流水线详细设计

### 4.1 IF 级（取指）

**职责**：产生 PC、读取指令、计算顺序 PC。

| 信号 | 方向 | 说明 |
|------|------|------|
| `pc` | 内部 | 32 位程序计数器，复位为 0x0000_0000 |
| `inst` | 输出 | 指令存储器读出指令（32 位） |
| `pc_plus4` | 输出 | `pc + 4`，供链接指令写回与顺序取指 |
| `pc_next` | 输入 | 下一周期 PC（正常为 pc+4；分支/跳转为目标地址；暂停时保持） |
| `stall` | 输入 | 来自冒险控制单元，暂停时 PC 冻结 |
| `flush` | 输入 | 来自冒险控制单元，分支/跳转后清零 IF/ID |

**要点**：PC 低 2 位恒为 0（指令按字对齐）；分支与跳转目标在 EX 级计算后回传。

### 4.2 ID 级（译码）

**职责**：译码、读寄存器堆、立即数生成、产生控制信号。

**子模块**：

1. **译码逻辑**：按 `opcode / funct3 / funct7` 译码，产生控制信号（见 4.6）。
2. **寄存器堆 `regfile`**：32 × 32 位，两个读口、一个写口。
   - `x0` 恒为 0（写入被忽略）；
   - **异步读**（组合逻辑读出）、**同步写**（时钟上升沿写入）。
3. **立即数生成 `imm_gen`**：按 2.2 规则生成 32 位立即数。

**关键输出**：`rs1_data`、`rs2_data`、`imm`、`rs1/rs2/rd` 地址、全部控制信号。

### 4.3 EX 级（执行）

**职责**：ALU 运算、分支/跳转判定、前递选择。

1. **前递选择**：`alu_src1/alu_src2` 三选一（寄存器堆数据 / 转发数据 / 立即数）。

   ```
   src1 = ForwardA==2'b10 ? alu_result_EX   (EX/MEM 转发)
        | ForwardA==2'b01 ? wb_data         (MEM/WB 转发)
        |                  rs1_data
   src2 = ForwardB==2'b10 ? alu_result_EX
        | ForwardB==2'b01 ? wb_data
        | alu_src==1      ? imm
        |                  rs2_data
   ```

2. **ALU**：支持加减、逻辑、移位、比较（SLT/SLTU），输出 `alu_result` 与 `zero`、`lt` 等标志。
3. **分支判定**：比较 `src1`、`src2`，结合 `branch` 与 `funct3` 判断是否跳转；`JALR` 目标 = `(src1 + imm) & ~1`；`JAL/AUIPC` 目标 = `pc + imm`。
   - `branch_taken = branch & 比较结果` 或 `jump`
   - 跳转时输出 `pc_target`，并通知冒险控制单元冲刷 IF/ID、ID/EX。
4. **链接地址**：`link_addr = pc_cur + 4`（供 JAL/JALR 写回）。

### 4.4 MEM 级（访存）

**职责**：数据存储器读写，支持字节/半字/字访问。

| 控制 | 功能 |
|------|------|
| `mem_read` | 读使能（`LB/LH/LW/LBU/LHU`） |
| `mem_write` | 写使能（`SB/SH/SW`），配合字节选通 `be[3:0]` |
| `mem_size` | 2 位：00=字节、01=半字、10=字 |
| `mem_sign` | 1 位：是否符号扩展（LB/LH 为 1，LBU/LHU 为 0） |

**输出**：`mem_rdata`（原始 32 位读出数据），符号/零扩展在 MEM/WB 之后或 WB 级完成。

### 4.5 WB 级（写回）

**职责**：选择写回数据并写入寄存器堆。

```
wb_data = mem_to_reg ? mem_loaded_data(扩展后) : alu_result
```

同时处理 JAL/JALR 的链接写回：`mem_to_reg` 增加 `LINK` 编码或由 `jump_link` 信号选通 `pc_plus4`。

### 4.6 控制信号汇总

| 信号 | 位宽 | 含义 |
|------|------|------|
| `reg_write` | 1 | 寄存器写使能 |
| `alu_src` | 1 | ALU 第二源选择（0=rs2，1=imm） |
| `alu_ctrl` | 4 | ALU 功能码（ADD/SUB/AND/OR/XOR/SLL/SRL/SRA/SLT/SLTU） |
| `mem_read` | 1 | 数据存储器读使能 |
| `mem_write` | 1 | 数据存储器写使能 |
| `mem_to_reg` | 2 | 写回源（0=ALU，1=存储器，2=PC+4 链接） |
| `mem_size` | 2 | 访存宽度 |
| `mem_sign` | 1 | 加载符号扩展 |
| `branch` | 1 | B 型分支指令 |
| `jump` | 1 | JAL/JALR 跳转指令 |
| `jump_link` | 1 | 需写回 PC+4 |

---

## 5. 模块划分与文件结构

```
riscvCPU/
├── rtl/
│   ├── riscv_soc_top.v        // 顶层 SoC：例化 core + 存储器 + 外设
│   ├── riscv_core.v           // CPU 核心：流水线五级 + 冒险控制
│   ├── pc_reg.v               // IF：PC 寄存器（可并入 if_stage）
│   ├── if_stage.v             // IF：PC + 指令存储器接口
│   ├── if_id_reg.v            // IF/ID 流水线寄存器
│   ├── id_stage.v             // ID：译码 + 控制信号生成
│   ├── imm_gen.v              // 立即数生成器
│   ├── regfile.v              // 32×32 寄存器堆
│   ├── id_ex_reg.v            // ID/EX 流水线寄存器
│   ├── ex_stage.v             // EX：前递选择 + 分支判定
│   ├── alu.v                  // 算术逻辑单元
│   ├── ex_mem_reg.v           // EX/MEM 流水线寄存器
│   ├── mem_stage.v            // MEM：数据存储器接口（字节选通/扩展）
│   ├── mem_wb_reg.v           // MEM/WB 流水线寄存器
│   ├── wb_stage.v             // WB：写回数据选择
│   ├── hazard_unit.v          // 冒险控制：前递 + 暂停 + 冲刷
│   ├── inst_rom.v             // 指令存储器（Block RAM，$readmemh 加载）
│   └── data_ram.v             // 数据存储器（Block RAM，字节写使能）
├── sim/
│   ├── tb_riscv_core.v        // 核心级 Testbench
│   ├── tb_riscv_soc_top.v     // 顶层 Testbench
│   └── asm/                   // 汇编测试程序（.hex/.mem）
├── ucf/
│   └── riscvCPU.ucf           // 引脚与时钟约束
└── riscv_cpu_architecture.md  // 本文档
```

---

## 6. 冒险检测与处理

### 6.1 数据冒险

典型场景（假设顺序执行两条指令 I1、I2）：

| 场景 | I1 | I2 | 处理方式 |
|------|----|----|----------|
| A | `add x1,x2,x3` | `sub x4,x1,x5` | 前递：EX/MEM 的 ALU 结果旁路到 EX |
| B | `lw x1,0(x2)` | `sub x4,x1,x5` | **Load-Use 暂停 1 拍**后再前递（MEM/WB→EX） |
| C | `add x1,x2,x3` | `or x6,x1,x7`（隔 1 条） | 前递：MEM/WB 的结果旁路到 EX |

### 6.2 前递（Forwarding）判定条件

定义 `ID/EX.rs1/rs2`、`EX/MEM.rd`、`MEM/WB.rd`，并令 `R1=reg_write && rd≠0`：

```
// 源1（src1）：
ForwardA = 2'b10  ←  EX/MEM.R1 && EX/MEM.rd == ID/EX.rs1
ForwardA = 2'b01  ←  MEM/WB.R1 && MEM/WB.rd == ID/EX.rs1
                     && !(EX/MEM.R1 && EX/MEM.rd == ID/EX.rs1)   // 远端优先给近端
默认         2'b00  ←  寄存器堆直读

// 源2（src2）：条件相同，替换为 ID/EX.rs2
```

> 注意：EX/MEM 级若同时是 `lw`（`mem_read`），其数据尚未从存储器读出，**不能前递**，此时由 6.3 的 Load-Use 暂停机制处理。

### 6.3 Load-Use 暂停

当 EX 级指令是加载、且 ID 级指令使用其目标寄存器时，暂停 1 拍：

```
stall_lduse = ID/EX.mem_read
           && (ID/EX.rd == IF/ID.rs1 || ID/EX.rd == IF/ID.rs2)
```

暂停动作：
- PC 与 IF/ID 寄存器**冻结**；
- ID/EX 寄存器**清空**（插入气泡）；
- 1 拍后加载数据进入 MEM/WB，通过前递（ForwardA/B=01）供 EX 使用。

### 6.4 控制冒险（分支/跳转）

- 分支与跳转统一在 **EX 级**判定与计算目标地址；
- **分支/跳转成立**时：
  - PC 更新为 `pc_target`；
  - **冲刷 IF/ID、ID/EX** 两个寄存器（清除两条错误指令）；
  - 代价：每次跳转损失 **2 个周期**。
- 初版采用**静态不预测（Always Not-Taken）**，不引入分支预测器。

### 6.5 结构冒险

Harvard 结构下指令存储与数据存储相互独立，**不存在结构冒险**。

### 6.6 冒险控制单元接口

```
hazard_unit:
  输入: ID/EX.mem_read, ID/EX.rd, IF/ID.rs1, IF/ID.rs2,
        EX/MEM.reg_write, EX/MEM.rd,
        MEM/WB.reg_write, MEM/WB.rd,
        ex_branch_taken
  输出: forward_a[1:0], forward_b[1:0],
        stall (冻结 PC 与 IF/ID),
        flush_ifid, flush_idex
```

---

## 7. 流水线寄存器内容

| 寄存器 | 主要字段 |
|--------|----------|
| IF/ID | `pc`（当前指令地址）、`inst` |
| ID/EX | `pc`、`rs1_data`、`rs2_data`、`imm`、`rs1/rs2/rd`、全部控制信号 |
| EX/MEM | `pc`、`alu_result`、`rs2_data`（存储数据）、`rd`、访存与写回控制信号 |
| MEM/WB | `pc`、`alu_result`、`mem_rdata`、`rd`、写回控制信号 |

> 流水线寄存器均带 `stall`（冻结）与 `flush`（清零）使能。

---

## 8. 存储器设计

| 存储器 | 实例 | 容量 | 说明 |
|--------|------|------|------|
| 指令存储器 `inst_rom` | Block RAM | 建议 8 KB（2048 条指令，可调） | 只读，复位后经 `$readmemh` 从 `inst.mem` 初始化 |
| 数据存储器 `data_ram` | Block RAM | 建议 8 KB（可调） | 读写，`be[3:0]` 字节选通，支持 SB/SH/SW |

- 基地址：程序从 `0x0000_0000` 开始；数据区建议从 `0x2000_0000` 映射（便于后续扩展外设）。
- 两片存储器地址总线各自独立，不产生总线冲突。

---

## 9. 时钟与复位

- **时钟**：外部 50 MHz `sys_clk` → BUFG 全局时钟网络，全设计单时钟域。
- **复位**：低电平有效 `sys_rst_n`，**同步复位**（`always @(posedge clk)`）。
  - 复位 PC = 0；
  - 所有流水线寄存器清零（等效于全流水线冲刷）；
  - 存储器内容在复位释放后由初始化文件加载。
- 时序约束：`TIMESPEC TS_sys_clk = PERIOD "sys_clk" 20 ns HIGH 50%`（已在 UCF 中）。

---

## 10. 顶层集成与外设

`riscv_soc_top` 例化 CPU 核心与存储器，并为板级演示预留：

| 外设 | 用途 |
|------|------|
| `led[3:0]` | 运行状态/调试输出 |
| `key[3:0]` | 单步/复位/运行控制 |
| `uart_txd/rxd` | 打印运行结果（后续扩展） |

> 初版仅保证 CPU 核心正确性，外设逐步添加。

---

## 11. 验证与测试方案

### 11.1 仿真验证（ISim / ModelSim）

1. **模块级 Testbench**：依次验证 `alu`、`imm_gen`、`regfile`、`data_ram`。
2. **核心级 Testbench**：加载汇编测试程序，逐步比对：
   - 顺序指令：算术/逻辑/移位正确性；
   - 访存：LB/LH/LW/LBU/LHU/SB/SH/SW 及符号扩展；
   - 数据冒险：相邻指令依赖（前递正确）；
   - Load-Use：连续依赖（暂停 1 拍）；
   - 控制冒险：条件分支（成立/不成立）、JAL、JALR（链接写回）。
3. **标准测试**：移植 RISC-V 官方 `riscv-tests`（RV32I）子集，仿真全通过为准。

### 11.2 板级验证

1. 综合实现（ISE 14.7），确保无时序违例；
2. 上板：按键复位 → 运行 → LED 指示状态；
3. 通过 UART 回传通用寄存器/内存内容做最终确认。

---

## 12. 实现计划（里程碑）

| 阶段 | 内容 | 产出 |
|------|------|------|
| P1 | 搭建工程，编写基础模块（alu/imm_gen/regfile/存储器） | 模块仿真通过 |
| P2 | 五级流水线集成（无冒险处理），顺序程序运行正确 | 核心仿真通过 |
| P3 | 冒险控制单元：前递 + Load-Use 暂停 + 分支冲刷 | 全指令仿真通过 |
| P4 | 顶层 SoC 集成 + UCF 约束，综合实现 | 无时序违例 |
| P5 | 板级验证与调试（按键/LED/UART） | 板上运行通过 |

---

## 13. 扩展方向（后续可选）

| 扩展 | 说明 |
|------|------|
| M 扩展 | 乘法/除法指令（mult/div 单元） |
| 中断/异常 | CSR、`MTVEC`、`MEPC`、`ECALL/EBREAK` 支持 |
| 分支预测 | 静态预测 → 动态（BHT/BTB），降低跳转损失 |
| 流水线加深 | 六/七级，降低单级组合逻辑延迟 |
| 总线化 | 挂载 AXI4-Lite 总线，访问 DDR3、外设 |
| 调试接口 | JTAG/自定义调试端口，单步与断点 |
