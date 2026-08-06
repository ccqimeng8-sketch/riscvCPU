# RISC-V CPU 双发射（Dual-Issue）五级流水线架构设计文档

> 平台：Xilinx ISE 14.7 / Spartan-6 FPGA（dfs6lxxx 开发板）
> 时钟：50 MHz 系统时钟（20 ns）；复位：低电平有效 `sys_rst_n`
> 语言：Verilog HDL
> 版本：v0.2（双发射架构升级版；v0.1 为单发射经典五级流水线）

---

## 1. 项目概述

本设计在 FPGA 上实现一个 **RV32I 双发射（2-way in-order superscalar）五级流水线 RISC-V 处理器**，采用经典的

```
IF（取指）→ ID（译码）→ EX（执行）→ MEM（访存）→ WB（写回）
```

结构，在五级流水线内**每周期至多取指、发射、执行、写回 2 条指令**，支持完整 RV32I 基础指令集，通过**指令配对（Instruction Pairing）**、**数据前递（Forwarding）**、**载入-使用暂停（Load-Use Stall）**和**分支冲刷（Flush）**解决流水线冒险。

### 1.1 设计目标

| 目标 | 说明 |
|------|------|
| 指令集 | RV32I 全集（40 条指令） |
| 微架构 | 双发射（2-way）五级流水线，顺序发射/执行/写回 |
| 发射宽度 | 每周期至多 2 条指令（inst0 + inst1） |
| 存储器 | Harvard 结构：独立指令存储器（64-bit 宽）+ 数据存储器（True Dual-Port BRAM） |
| 冒险处理 | 指令配对 + 数据前递（4 源）/ Load-Use 暂停 / 分支冲刷 / 访存地址冲突处理 |
| 性能 | 理想 IPC = 2，分支跳转有 2 拍延迟 |
| 验证 | 模块级 Testbench + 指令级程序测试，最终板级验证 |

### 1.2 名词约定

- **双发射（Dual-Issue）**：每周期同时发射两条指令（inst0/inst1）的微架构，即 2-way 顺序超标量。
- **配对（Pairing）**：判定 inst0 与 inst1 能否在同一周期发射的组合逻辑检查。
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
                  ┌──────────────────────────────────────────────────────┐
                  │                     riscv_soc_top                    │
                  │                                                      │
  sys_clk ──────▶ │  ┌────────────────────────────────────────────────┐  │
  sys_rst_n ────▶ │  │          riscv_core（双发射五级流水线）          │  │
                  │  │                                                │  │
                  │  │   IF           ID           EX          MEM   │  │
                  │  │ ┌─────────┐  ┌─────────┐  ┌─────────┐ ┌─────┐ │  │
                  │  │ │ pc_reg   │  │译码×2    │  │ ALU×2   │ │双端 │ │  │
                  │  │ │ 指令存储器│──▶│ 立即数×2 │──▶│ 前递×2  │─▶│ 口  │ │  │
                  │  │ │ (64-bit) │  │ 寄存器堆  │  │ 分支判定 │ │数据 │ │  │
                  │  │ │ PC+4/+8 │  │ (4R2W)  │  │ 配对检查 │ │存储器│ │  │
                  │  │ └────┬────┘  └────┬────┘  └────┬────┘ └──┬──┘ │  │
                  │  │      └──────┬──────┘      └─────┬───────┘    │  │
                  │  │        IF/ID           ID/EX   EX/MEM   MEM/WB│  │
                  │  │             └── 冒险控制单元（前递/暂停/冲刷）┘  │  │
                  │  │                     │  WB×2（双路写回）         │  │
                  │  └────────────────────┴──────────────────────────┘  │
                  │                                                      │
                  │  ┌────────────┐        ┌────────────┐                │
                  │  │  inst_rom  │        │  data_ram  │                │
                  │  │ (64-bit)   │        │ (双端口)    │                │
                  │  │ Block RAM  │        │ Block RAM  │                │
                  │  └────────────┘        └────────────┘                │
                  │                                                      │
                  │  led / key / uart 等调试与演示外设                  │
                  └──────────────────────────────────────────────────────┘
```

### 3.2 流水线视图

双发射下，每周期最多 2 条指令同时前进：

```
  周期:    C1     C2     C3     C4     C5     C6     C7     C8
  I0       IF     ID     EX     MEM    WB
  I1       IF     ID     EX     MEM    WB
  I2              IF     ID     EX     MEM    WB
  I3              IF     ID     EX     MEM    WB
  I4                     IF     ID     EX     MEM    WB
  I5                     IF     ID     EX     MEM    WB
  ...
```

每相邻两条指令（I0/I1、I2/I3、I4/I5 …）作为一个发射组（pair）同时流过流水线。

---

## 4. 五级流水线详细设计

> 双发射版本中，每个流水级内部均扩展为双路（槽位 0 / 槽位 1），
> 槽位 0 承载 inst0（程序序靠前），槽位 1 承载 inst1（程序序靠后）。
> 控制转移（分支/跳转）仅在槽位 0 中出现（配对规则保证）。

### 4.1 IF 级（取指）

**职责**：产生 PC、读取一对指令、计算顺序 PC。

| 信号 | 方向 | 说明 |
|------|------|------|
| `pc` | 内部 | 32 位程序计数器，复位为 0x0000_0000，按 4 字节对齐 |
| `inst_data[63:0]` | 输出 | 指令存储器读出的 64-bit 指令对 |
| `inst0` | 输出 | `inst_data[31:0]`（地址 pc 处指令） |
| `inst1` | 输出 | `inst_data[63:32]`（地址 pc+4 处指令） |
| `pc_plus4` | 输出 | `pc + 4`，供链接指令写回（槽位 1 的链接地址） |
| `pc_plus8` | 输出 | `pc + 8`，双发射组的顺序后继地址 |
| `pc_next` | 输入 | 下一周期 PC（双发射为 pc+8；单发射为 pc+4；分支/跳转为目标地址；暂停时保持） |
| `stall` | 输入 | 来自冒险控制单元，暂停时 PC 冻结 |
| `flush` | 输入 | 来自冒险控制单元，分支/跳转后清零 IF/ID |

**要点**：
- PC 低 2 位恒为 0（指令按字对齐）；低 3 位决定取指对齐方式：
  - `pc[2]==0`：inst0 = 地址 pc 处指令，inst1 = 地址 pc+4 处指令；
  - `pc[2]==1`（分支目标落在奇数槽）：仅 inst0 有效（地址 pc 处指令，即 64-bit 块的上半字），inst1 无效——由配对逻辑抑制 inst1，且 **PC 下一次按 +4 前进**，取回 inst0 的后继指令后自动恢复 8 字节对齐。
- `pc_next = flush ? pc_target : (stall ? pc : (pair_valid ? pc_plus8 : pc_plus4))`，其中 `pair_valid` 由 ID 级配对检查反馈：
  - 配对成功（双发射）→ `+8`，跳过本组两条指令；
  - 配对失败（inst1 被抑制：组内依赖 / inst0 为控制转移 / 奇数槽 / 程序边界）→ `+4`，下一周期将 inst1 重新取为 inst0，保证不丢指令。

**存储扩容**：`inst_rom` 数据宽度 32→64-bit（每地址存储 2 条指令），深度减半（地址按 8 字节对齐），2 块 Block RAM 级联实现。

### 4.2 ID 级（译码）

**职责**：双路译码、读寄存器堆、双立即数生成、指令配对检查、产生双份控制信号。

**子模块**：

1. **双译码器**：`id_stage` 例化两次（槽位 0 / 槽位 1），分别对 `inst0` / `inst1` 按 `opcode / funct3 / funct7` 译码，产生各自的控制信号组 `{ctrl}_0`、`{ctrl}_1`。
2. **寄存器堆 `regfile`**（4 读口 + 2 写口）：
   - 32 × 32 位；`x0` 恒为 0（写入被忽略）；
   - 读口 1/2 → 槽位 0 的 rs1/rs2；读口 3/4 → 槽位 1 的 rs1/rs2；
   - 写口 0 ← 槽位 0 写回；写口 1 ← 槽位 1 写回；
   - 异步读（组合逻辑读出）、同步双写（时钟上升沿写入）；
   - 双口实现采用**双银行（bank0/bank1）复制**策略：每个寄存器存两份，每 bank 2 读口 1 写口，写操作同时更新两 bank 保持一致。Spartan-6 上使用 LUT RAM（分布式 RAM），无需 BRAM。
   - WAW 写冲突：两写口同周期写同一寄存器时，写口 1（inst1，较新）优先，写口 0 被抑制。
3. **双立即数生成**：`imm_gen` 例化两次，并行生成两路 32 位立即数。
4. **指令配对检查 `issue_logic`**（新增模块）：按 §14.1 配对规则判定本组是否双发射，输出 `pair_valid`；不满足时抑制 inst1（插入气泡到槽位 1），仅发射 inst0。
5. **控制信号产生**：每槽位独立产生全部控制信号（见 4.6），新增 `pair_valid` 贯穿流水线。

**关键输出**：`rs1_data_0/1`、`rs2_data_0/1`、`imm_0/1`、`rs1/rs2/rd`（双份）、全部控制信号（双份）、`pair_valid`。

### 4.3 EX 级（执行）

**职责**：双 ALU 运算、分支/跳转判定（槽位 0）、扩展前递选择。

1. **双对称全功能 ALU**：`alu` 例化两次（ALU0/ALU1），功能完全相同，均支持全部 10 种操作（ADD/SUB/SLL/SLT/SLTU/XOR/SRL/SRA/OR/AND）。
2. **扩展前递选择**（每槽位每源操作数 5 选 1）：

   ```
   src1_0 = ForwardA0[2:0] 编码选择（见 §14.3 前递编码表）
   src2_0 = ForwardB0[2:0] 编码选择，或 imm（alu_src_0）
   src1_1 = ForwardA1[2:0] 编码选择
   src2_1 = ForwardB1[2:0] 编码选择，或 imm（alu_src_1）
   ```

3. **分支判定**（仅槽位 0）：比较前递后的 `src1_0`、`src2_0`，结合 `branch_0` 与 `funct3_0` 判断是否跳转；`JALR` 目标 = `(src1_0 + imm_0) & ~1`；`JAL/AUIPC` 目标 = `pc + imm_0`。
   - `branch_taken = branch_0 & 比较结果` 或 `jump_0`
   - 跳转时输出 `pc_target`，并通知冒险控制单元冲刷 IF/ID、ID/EX（两条同时清空）。
4. **链接地址**：`link_addr_0 = pc + 4`（槽位 0 的 JAL/JALR 写回），`link_addr_1 = pc_plus4 + 4 = pc + 8`（槽位 1 的 JAL 写回）。

### 4.4 MEM 级（访存）

**职责**：双端口数据存储器读写，支持字节/半字/字访问，处理地址冲突。

| 控制 | 功能 |
|------|------|
| `mem_read_0/1` | 读使能（`LB/LH/LW/LBU/LHU`），每槽位独立 |
| `mem_write_0/1` | 写使能（`SB/SH/SW`），每槽位独立，配合字节选通 `be_0[3:0]` / `be_1[3:0]` |
| `mem_size_0/1` | 2 位：00=字节、01=半字、10=字 |
| `mem_sign_0/1` | 1 位：是否符号扩展（LB/LH 为 1，LBU/LHU 为 0） |

**输出**：`mem_rdata_0` / `mem_rdata_1`（双端口各自读出的 32 位原始数据），符号/零扩展在 MEM/WB 之后或 WB 级完成。

**访存组合**（True Dual-Port BRAM，端口 A=槽位 0、端口 B=槽位 1）：

| 组合 | 支持 | 处理 |
|------|------|------|
| 双 Load | ✓ | 两端口同时读，互不干扰 |
| 双 Store | ✓ | 两端口同时写；**同地址时仅槽位 1 生效**（后写覆盖先写） |
| Load(0) + Store(1) | ✓ | 一读一写；同地址时语义正确（读在写之前），无需处理 |
| Store(0) + Load(1) | ✓ | 一写一读；**同地址时 Store-to-Load 前递**（见 §6.5），避免停顿 |
| 单 Load / 单 Store | ✓ | 单槽位访问，另一端口空闲 |

### 4.5 WB 级（写回）

**职责**：双路选择写回数据并写入寄存器堆。

```
wb_data_0 = mem_to_reg_0 ? mem_loaded_data_0(扩展后) : alu_result_0
wb_data_1 = mem_to_reg_1 ? mem_loaded_data_1(扩展后) : alu_result_1
```

同时处理 JAL/JALR 的链接写回：`mem_to_reg` 编码选通 `pc_plus4`（槽位 0）/ `pc_plus8`（槽位 1）。两路写回分别驱动寄存器堆写口 0/写口 1；若两路同周期写同一寄存器，写口 1（较新的 inst1）覆盖写口 0。

### 4.6 控制信号汇总（双份）

| 信号 | 位宽 | 含义 |
|------|------|------|
| `pair_valid` | 1 | 本发射组是否双发射（0=仅 inst0 有效） |
| `reg_write_{0,1}` | 1 | 寄存器写使能 |
| `alu_src_{0,1}` | 1 | ALU 第二源选择（0=rs2，1=imm） |
| `alu_src1_pc_{0,1}` | 1 | ALU 第一源取 PC（AUIPC/JAL，仅槽位 0 使用） |
| `alu_ctrl_{0,1}` | 4 | ALU 功能码（ADD/SUB/AND/OR/XOR/SLL/SRL/SRA/SLT/SLTU） |
| `mem_read_{0,1}` | 1 | 数据存储器读使能 |
| `mem_write_{0,1}` | 1 | 数据存储器写使能 |
| `mem_to_reg_{0,1}` | 2 | 写回源（0=ALU，1=存储器，2=PC+4/PC+8 链接） |
| `mem_size_{0,1}` | 2 | 访存宽度 |
| `mem_sign_{0,1}` | 1 | 加载符号扩展 |
| `branch_0` | 1 | B 型分支指令（仅槽位 0） |
| `jump_0` | 1 | JAL/JALR 跳转指令（仅槽位 0） |
| `jump_link_{0,1}` | 1 | 需写回链接地址 |

> 双发射版本中 `branch/jump` 仅槽位 0 有效；槽位 1 恒无控制转移。

---

## 5. 模块划分与文件结构

```
riscvCPU/
├── rtl/
│   ├── riscv_soc_top.v        // 顶层 SoC：例化 core + 存储器 + 外设
│   ├── riscv_core.v           // CPU 核心：双发射流水线 + 冒险控制（重大修改）
│   ├── pc_reg.v               // IF：PC 寄存器（可并入 if_stage）
│   ├── if_stage.v             // IF：PC + 64-bit 指令存储器接口（重大修改）
│   ├── if_id_reg.v            // IF/ID 流水线寄存器（64-bit 指令对）
│   ├── id_stage.v             // ID：译码 + 控制信号生成（例化×2，复用）
│   ├── imm_gen.v              // 立即数生成器（例化×2，复用）
│   ├── regfile.v              // 32×32 寄存器堆，4R2W（重大修改）
│   ├── issue_logic.v          // 指令配对检查（新增）
│   ├── id_ex_reg.v            // ID/EX 流水线寄存器（双份字段，重大修改）
│   ├── ex_stage.v             // EX：前递选择 + 双 ALU + 分支判定（重大修改）
│   ├── alu.v                  // 算术逻辑单元（例化×2，复用）
│   ├── ex_mem_reg.v           // EX/MEM 流水线寄存器（双份字段）
│   ├── mem_stage.v            // MEM：双端口数据存储器接口（重大修改）
│   ├── mem_wb_reg.v           // MEM/WB 流水线寄存器（双份字段）
│   ├── wb_stage.v             // WB：双路写回数据选择
│   ├── hazard_unit.v          // 冒险控制：4 源前递 + 暂停 + 冲刷 + 地址冲突（重大修改）
│   ├── inst_rom.v             // 指令存储器（64-bit 宽，Block RAM，$readmemh 加载）
│   └── data_ram.v             // 数据存储器（True Dual-Port，字节写使能）
├── sim/
│   ├── tb_riscv_core.v        // 核心级 Testbench
│   ├── tb_riscv_soc_top.v     // 顶层 Testbench
│   └── asm/                   // 汇编测试程序（.hex/.mem）
├── ucf/
│   └── riscvCPU.ucf           // 引脚与时钟约束
└── riscv_cpu_architecture.md  // 本文档
```

**模块变更状态汇总**：

| 状态 | 模块 |
|------|------|
| 新增 | `issue_logic` |
| 重大修改 | `riscv_core`、`if_stage`、`regfile`、`id_ex_reg`、`ex_stage`、`mem_stage`、`data_ram`、`hazard_unit` |
| 修改 | `inst_rom`、`if_id_reg`、`ex_mem_reg`、`mem_wb_reg`、`wb_stage`、`riscv_soc_top` |
| 复用（例化×2） | `id_stage`、`imm_gen`、`alu` |
| 不变 | `seg_595`、`pc_reg` |

---

## 6. 冒险检测与处理

### 6.1 指令配对依赖检测（发射级）

配对检查在 ID 级完成（见 §14.1），其中**组内依赖（within-pair）**是核心：

| 场景 | 组内指令 | 处理方式 |
|------|----------|----------|
| A | `inst0: add x1,x2,x3` / `inst1: sub x4,x1,x5` | **不配对**：inst1 需要 inst0 的结果，inst1 被抑制，下一周期单独发射 |
| B | `inst0: add x1,x2,x3` / `inst1: sub x4,x6,x7`（无依赖） | 配对发射，IPC=2 |
| C | `inst0: lw x1,0(x2)` / `inst1: add x3,x1,x4` | **不配对**：RAW within-pair |
| D | `inst0: add x1,x2,x3` / `inst1: addi x1,x1,1`（WAW） | **不配对**：写后写冲突 |

### 6.2 数据前递（Forwarding）判定条件

定义每槽位的 ID/EX.rs1/rs2、EX/MEM.rd、MEM/WB.rd，并令 `R1x = reg_write_x && rd_x≠0`：

```
// 槽位 0 源 1（src1_0）：优先级从近到远
ForwardA0 = 3'b100  ←  EX/MEM_1 有写回 && rd_1==ID/EX_0.rs1
            3'b011  ←  EX/MEM_0 有写回 && rd_0==ID/EX_0.rs1
            3'b010  ←  MEM/WB_1 有写回 && rd_1==ID/EX_0.rs1
            3'b001  ←  MEM/WB_0 有写回 && rd_0==ID/EX_0.rs1
            3'b000  ←  寄存器堆直读
// 槽位 0 源 2、槽位 1 源 1/2 同理（替换对应 rs 与 编码）
```

> 优先级规则：EX/MEM 级先于 MEM/WB 级；同 级内槽位 1（较新）先于槽位 0；每级判定需排除更近级已命中的情况（近端优先于远端）。
> 注意：EX/MEM 级若同时是 `lw`（`mem_read`），其数据尚未从存储器读出，**不能前递**，此时由 6.3 的 Load-Use 暂停机制处理。

### 6.3 Load-Use 暂停

当 EX 级任一路是加载、且 ID 级任一路使用其目标寄存器时，暂停 1 拍：

```
stall_lduse = (ID/EX_0.mem_read && ID/EX_0.rd != 0 &&
                 (ID/EX_0.rd==IF/ID_0.rs1 || ID/EX_0.rd==IF/ID_0.rs2 ||
                  ID/EX_0.rd==IF/ID_1.rs1 || ID/EX_0.rd==IF/ID_1.rs2))
           || (ID/EX_1.mem_read && ID/EX_1.rd != 0 &&
                 (ID/EX_1.rd==IF/ID_0.rs1 || ID/EX_1.rd==IF/ID_0.rs2 ||
                  ID/EX_1.rd==IF/ID_1.rs1 || ID/EX_1.rd==IF/ID_1.rs2))
```

暂停动作：
- PC 与 IF/ID 寄存器**冻结**；
- ID/EX 寄存器**清空**（插入气泡）；
- 1 拍后加载数据进入 MEM/WB，通过前递（Forward=001/010）供 EX 使用。

### 6.4 控制冒险（分支/跳转）

- 分支与跳转统一在 **EX 级槽位 0** 判定与计算目标地址；
- **分支/跳转成立**时：
  - PC 更新为 `pc_target`；
  - **冲刷 IF/ID、ID/EX** 两个寄存器（每组清除 2 条指令，共最多 4 条错误指令路径）；
  - 代价：每次跳转损失 **2 个周期**（含本组内未发射的 inst1）。
- 初版采用**静态不预测（Always Not-Taken）**，不引入分支预测器。

### 6.5 结构冒险与访存地址冲突

Harvard 结构下指令存储与数据存储相互独立，指令侧**不存在结构冒险**。

数据侧 True Dual-Port BRAM 支持每周期 1 读 + 1 写（每端口）并发，但需处理**端口间地址冲突**：

```
mem_addr_conflict = mem_write_0 && mem_read_1 && (dmem_addr_0 == dmem_addr_1)
                    // Store(槽位0) 与 Load(槽位1) 访问同一地址
```

- **Store(0) + Load(1) 同地址**：Load 数据由 **Store-to-Load 前递**提供——将槽位 0 的写入数据（含字节对齐与符号扩展）直接旁路到槽位 1 的读数据，无需停顿；
- **Store(0) + Store(1) 同地址**：仅槽位 1 写入生效（后写覆盖），BRAM 端口冲突由写使能仲裁解决；
- **Load(0) + Store(1) 同地址**：读在写之前完成，语义天然正确。
- 由于前递组合逻辑可在同周期完成，本设计**无需因地址冲突而暂停**（初版可先实现 stall 兜底，再优化为前递）。

### 6.6 冒险控制单元接口（扩展）

```
hazard_unit:
  输入: ID/EX_0.mem_read,  ID/EX_1.mem_read, ID/EX_0.rd, ID/EX_1.rd,
        IF/ID_0.rs1, IF/ID_0.rs2, IF/ID_1.rs1, IF/ID_1.rs2,
        EX/MEM_0.reg_write, EX/MEM_0.rd, EX/MEM_1.reg_write, EX/MEM_1.rd,
        EX/MEM_0.mem_read, EX/MEM_1.mem_read,
        MEM/WB_0.reg_write, MEM/WB_0.rd, MEM/WB_1.reg_write, MEM/WB_1.rd,
        MEM 级端口地址与读/写使能（地址冲突检测），
        ex_branch_taken
  输出: forward_a0[2:0], forward_b0[2:0], forward_a1[2:0], forward_b1[2:0],
        stall（冻结 PC 与 IF/ID）, flush_ifid, flush_idex,
        dmem_conflict_handling（写仲裁 / Store-to-Load 选通）
```

---

## 7. 流水线寄存器内容

| 寄存器 | 主要字段 |
|--------|----------|
| IF/ID | `pc`（当前指令对地址）、`inst0`、`inst1`、`pc_plus4`、`pc_plus8` |
| ID/EX | `pc`、`rs1_data_0/1`、`rs2_data_0/1`、`imm_0/1`、`rs1/rs2/rd`（双份）、全部控制信号（双份）、`pair_valid` |
| EX/MEM | `pc`、`alu_result_0/1`、`rs2_data_0/1`（存储数据）、`rd_0/1`、访存与写回控制信号（双份）、`pair_valid` |
| MEM/WB | `pc`、`alu_result_0/1`、`mem_rdata_0/1`、`rd_0/1`、写回控制信号（双份）、`pair_valid` |

> 流水线寄存器均带 `stall`（冻结）与 `flush`（清零）使能；flush 时槽位 0/1 同时清空。

---

## 8. 存储器设计

| 存储器 | 实例 | 容量 | 说明 |
|--------|------|------|------|
| 指令存储器 `inst_rom` | Block RAM ×2（级联） | 64-bit 宽，建议 8 KB（4096 条指令，可调） | 只读，复位后经 `$readmemh` 从 `inst.mem` 初始化；每地址读出一对指令 |
| 数据存储器 `data_ram` | Block RAM ×1（True Dual-Port） | 建议 8 KB（可调） | 读写，双端口各带 `be[3:0]` 字节选通，支持双 Load/双 Store/Load+Store 并发 |

- 基地址：程序从 `0x0000_0000` 开始；数据区建议从 `0x2000_0000` 映射（便于后续扩展外设）。
- `inst_rom` 寻址：地址按 8 字节对齐（`addr[2:0]==0`），`inst0 = data[31:0]`、`inst1 = data[63:32]`；分支目标为奇数槽时仅取 inst0。
- 两片存储器地址总线各自独立；`data_ram` 双端口地址分别来自槽位 0/1。

---

## 9. 时钟与复位

- **时钟**：外部 50 MHz `sys_clk` → BUFG 全局时钟网络，全设计单时钟域。
- **复位**：低电平有效 `sys_rst_n`，**同步复位**（`always @(posedge clk)`）。
  - 复位 PC = 0；
  - 所有流水线寄存器清零（含双槽位，等效于全流水线冲刷）；
  - 存储器内容在复位释放后由初始化文件加载。
- 时序约束：`TIMESPEC TS_sys_clk = PERIOD "sys_clk" 20 ns HIGH 50%`（已在 UCF 中）。
- **时序注意**：双发射版 EX 级组合逻辑（双 ALU + 4 源前递 + 分支判定）与 ID 级（双译码 + 配对检查）路径更长，综合后需重新确认时序收敛；若 50 MHz 紧张，可降频至 40 MHz 或对关键路径进行流水化拆分（见 §13）。

---

## 10. 顶层集成与外设

`riscv_soc_top` 例化 CPU 核心与存储器，并为板级演示预留：

| 外设 | 用途 |
|------|------|
| `led[3:0]` | 运行状态/调试输出 |
| `key[3:0]` | 单步/复位/运行控制 |
| `uart_txd/rxd` | 打印运行结果（后续扩展） |

> 双发射版 `debug_wb_we` 变为双路（`debug_wb_we_0/1`），SoC 的指令计数与 PASS 检测需按两路写回分别累计。

---

## 11. 验证与测试方案

### 11.1 仿真验证（ISim / ModelSim）

1. **模块级 Testbench**：依次验证 `alu`、`imm_gen`、`regfile`（4R2W 双写冲突）、`data_ram`（双端口并发）、`issue_logic`（配对规则）。
2. **核心级 Testbench**：加载汇编测试程序，逐步比对：
   - 顺序指令：算术/逻辑/移位正确性；
   - **双发射**：无依赖指令对（IPC=2 验证）；
   - **配对抑制**：组内 RAW/WAW 依赖、inst0 为分支、奇数槽取指等场景，验证 inst1 被正确抑制；
   - **跨槽前递**：inst0 结果跨槽供 inst1 使用（EX/MEM、MEM/WB 两级 × 双槽）；
   - 访存：LB/LH/LW/LBU/LHU/SB/SH/SW 及符号扩展；
   - **访存并发**：双 Load、双 Store、Load+Store（含同地址 Store-to-Load 前递）；
   - 数据冒险：相邻指令依赖（前递正确）；
   - Load-Use：连续依赖（暂停 1 拍，含跨槽场景）；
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
| P1 | 架构文档更新（本文档 v0.2） | 双发射设计定稿 |
| P2 | 基础模块扩展：regfile 4R2W、inst_rom 64-bit、data_ram 双端口、双份流水线寄存器 | 模块仿真通过 |
| P3 | 双译码 + issue_logic 配对检查 + ID/EX 双路 | 配对发射仿真通过 |
| P4 | 双 ALU + 4 源前递 + 双写回 + hazard_unit 重写 | 全指令仿真通过 |
| P5 | 访存并发与地址冲突处理（Store-to-Load 前递） | 访存并发仿真通过 |
| P6 | 顶层 SoC 集成 + UCF 约束，综合实现 | 无时序违例 |
| P7 | 板级验证与调试（按键/LED/UART） | 板上运行通过 |

---

## 13. 扩展方向（后续可选）

| 扩展 | 说明 |
|------|------|
| M 扩展 | 乘法/除法指令（mult/div 单元） |
| 中断/异常 | CSR、`MTVEC`、`MEPC`、`ECALL/EBREAK` 支持 |
| 分支预测 | 静态预测 → 动态（BHT/BTB），降低跳转损失（双发射下收益更大） |
| 流水线加深 | 六/七级，降低单级组合逻辑延迟（缓解双发射时序压力） |
| 发射宽度扩展 | 3/4-way 超标量（需 6/8 读口寄存器堆与更多 ALU，Spartan-6 资源受限） |
| 乱序执行 | 保留站（Reservation Station）+ 重排序缓冲（ROB），突破顺序发射限制 |
| 总线化 | 挂载 AXI4-Lite 总线，访问 DDR3、外设 |
| 调试接口 | JTAG/自定义调试端口，单步与断点 |

---

## 14. 双发射专用设计

### 14.1 指令配对规则

**激进配对策略**（允许双 Load/双 Store，通过双端口 BRAM 支持）：

| 条件 | 处理 |
|------|------|
| `inst0` 是分支/跳转（B 型/JAL/JALR） | **不配对**：inst1 属于错误路径 |
| `inst1` 的任一源寄存器依赖 `inst0` 的 `rd`（RAW within-pair） | **不配对** |
| `inst0` 写入 `x0` 以外寄存器且 `inst1` 写入同一寄存器（WAW） | **不配对** |
| 取指对中 `inst1` 位于程序流边界（跳转目标奇数槽、程序结尾） | **不配对**（inst1 无效） |
| 其余所有组合（含双 Load、双 Store、Load+Store） | **配对发射** |

配对检查伪代码：

```
pair_valid = !inst0_is_ctrl_transfer
          && !raw_within_pair
          && !waw_within_pair
          && inst1_valid;

raw_within_pair = (inst0_reg_write && inst0_rd != 0) &&
    (inst0_rd == inst1_rs1 || inst0_rd == inst1_rs2);
waw_within_pair = (inst0_reg_write && inst1_reg_write &&
    inst0_rd != 0 && inst0_rd == inst1_rd);
inst1_valid     = !(取指对中 inst1 无效，如奇数槽/程序边界);
```

`pair_valid=0` 时：`inst1` 被抑制（槽位 1 插入气泡），PC 按 +4 前进；下一周期取指对重新对齐。

### 14.2 发射数据通路

```
IF:   inst_data[63:0] ──► IF/ID（64-bit）──► ID
ID:   inst0 ──► 译码器0 ──► {ctrl}_0 ──► issue_logic（配对判定）──► pair_valid
      inst1 ──► 译码器1 ──► {ctrl}_1 ──►          │
      regfile 4R2W（读口1/2→槽0，读口3/4→槽1）      ▼
ID/EX: {ctrl}_0 + {ctrl}_1 + pair_valid ──► EX（双 ALU，槽0 做分支）
EX:    alu_result_0/1 ──► EX/MEM ──► MEM（双端口访存 + 地址冲突处理）
MEM:   mem_rdata_0/1 ──► MEM/WB ──► WB（双写回到写口0/写口1）
```

### 14.3 前递编码表（3-bit）

| 编码 | 前递源 |
|------|--------|
| `3'b000` | 寄存器堆直读 |
| `3'b001` | MEM/WB_0 结果 |
| `3'b010` | MEM/WB_1 结果 |
| `3'b011` | EX/MEM_0 结果 |
| `3'b100` | EX/MEM_1 结果 |

优先级（近端优先）：`EX/MEM_1 > EX/MEM_0 > MEM/WB_1 > MEM/WB_0 > 寄存器堆`。
对每个执行槽位的每个源操作数（src1_0/src2_0/src1_1/src2_1）独立生成前递编码（`forward_a0/b0/a1/b1`）。

### 14.4 资源开销估算（Spartan-6 xc6slx9）

| 资源 | 单发射（v0.1） | 双发射（v0.2 预估） | 芯片总量 | 占用率 |
|------|----------------|---------------------|----------|--------|
| Slice LUT | ~1,400 | ~2,500 | 5,720 | ~44% |
| Slice Register | ~900 | ~1,600 | 11,440 | ~14% |
| Block RAM | 2 | 3~5 | 16 | ~31% |
| DSP48A1 | 0 | 0 | 16 | 0% |
| 理想 IPC | 1.0 | 2.0 | — | — |
| 实际 IPC（典型） | ~0.7-0.9 | ~1.4-1.7 | — | — |

> 双 ALU（对称全功能）+ 双译码 + 4 源前递网络为主要逻辑开销；BRAM 用于 64-bit 指令 ROM（2 块级联）与双端口数据 RAM（1 块 True Dual-Port），余量充足。
