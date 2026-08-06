#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================================
# gen_test.py — RV32I 五级流水线 CPU 测试程序生成器
# ----------------------------------------------------------------------------
# 功能:
#   1) 以指令列表形式描述测试程序（覆盖全部 40 条 RV32I 指令 + 冒险场景）
#   2) 汇编生成 sim/asm/inst.mem（指令机器码）
#   3) 生成 sim/asm/data.mem（数据存储器初值）
#   4) 用一个轻量 RV32I 解释器"解释执行"测试程序，
#      生成 sim/asm/expect.mem（最终寄存器期望值，供 Testbench 自动比对）
#
# 用法:  python gen_test.py
# 依赖: Python 3.x（无第三方库）
# ============================================================================

import os

# ============================ 工具函数 ======================================
def sxt(v, bits):
    """有符号扩展：把低 bits 位当作有符号数"""
    v &= (1 << bits) - 1
    return v - (1 << bits) if v & (1 << (bits - 1)) else v

def u32(v):
    return v & 0xFFFFFFFF

def xnum(r):
    """'x5' -> 5, 'x0' -> 0"""
    return int(r[1:])

# ============================ 指令编码 ======================================
OP_R      = 0x33
OP_OPIMM  = 0x13
OP_LOAD   = 0x03
OP_STORE  = 0x23
OP_BRANCH = 0x63
OP_JAL    = 0x6F
OP_JALR   = 0x67
OP_LUI    = 0x37
OP_AUIPC  = 0x17
OP_FENCE  = 0x0F
OP_SYSTEM = 0x73

def enc_r(f7, rs2, rs1, f3, rd):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | OP_R

def enc_i(f3, rd, rs1, imm, op):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op

def enc_s(f3, rs2, rs1, imm):
    imm &= 0xFFF
    return ((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 0x1F) << 7) | OP_STORE

def enc_b(f3, rs2, rs1, imm):
    imm &= 0x1FFF                      # imm 13 位（12..0, 最低位恒 0）
    return ((imm >> 12) << 31) | (((imm >> 5) & 0x3F) << 25) | (rs2 << 20) | (rs1 << 15) | \
           (f3 << 12) | (((imm >> 1) & 0xF) << 8) | (((imm >> 11) & 1) << 7) | OP_BRANCH

def enc_jal(rd, imm):
    imm &= 0x1FFFFF                   # imm 21 位
    return ((imm >> 20) << 31) | (((imm >> 1) & 0x3FF) << 21) | (((imm >> 11) & 1) << 20) | \
           (((imm >> 12) & 0xFF) << 12) | (rd << 7) | OP_JAL

# ============================ 测试程序 ======================================
# 每项: ('label', name) 定义标签；其余为 (mnemonic, ...args)
prog = []

def L(name):
    prog.append(('label', name))

def I(*args):
    prog.append(args)

# ---------------------------------------------------------------------------
# 段 0：初始化
# ---------------------------------------------------------------------------
L('init')
I('lui',  'x2', 0x1)              # x2 = 0x1000
I('addi', 'x2', 'x2', -0x800)     # x2 = 0x800（数据区基址）
I('addi', 'x3', 'x0', 30)         # 常量 30
I('addi', 'x4', 'x0', 12)         # 常量 12
I('addi', 'x5', 'x0', -5)         # 常量 -5

# ---------------------------------------------------------------------------
# 段 1：R 型指令（10 条）
# ---------------------------------------------------------------------------
I('add',  'x8',  'x3', 'x4')      # x8  = 30+12 = 42
I('sub',  'x9',  'x3', 'x4')      # x9  = 30-12 = 18
I('sll',  'x10', 'x3', 'x4')      # x10 = 30<<12 = 122880
I('slt',  'x11', 'x5', 'x3')      # x11 = -5<30 = 1
I('sltu', 'x12', 'x5', 'x3')      # x12 = (0xFFFFFFFB<30)?0:1 = 0
I('xor',  'x13', 'x3', 'x5')      # x13 = 30 ^ 0xFFFFFFFB
I('srl',  'x14', 'x3', 'x4')      # x14 = 30>>12 = 0
I('sra',  'x15', 'x5', 'x4')      # x15 = -5>>12 = -1
I('or',   'x16', 'x3', 'x4')      # x16 = 30|12 = 30
I('and',  'x17', 'x3', 'x4')      # x17 = 30&12 = 12

# ---------------------------------------------------------------------------
# 段 2：I 型算术指令（9 条）
# ---------------------------------------------------------------------------
I('addi', 'x20', 'x3', 100)       # x20 = 130
I('slti', 'x21', 'x5', 0)         # x21 = -5<0 = 1
I('sltiu','x22', 'x5', 10)        # x22 = (0xFFFFFFFB<10)?0:1 = 0
I('xori', 'x23', 'x3', 0x0F)      # x23 = 30^15 = 17
I('ori',  'x24', 'x3', 0x0F)      # x24 = 30|15 = 31
I('andi', 'x25', 'x3', 0x0F)      # x25 = 30&15 = 14
I('slli', 'x26', 'x3', 4)         # x26 = 480
I('srli', 'x27', 'x3', 2)         # x27 = 7
I('srai', 'x28', 'x5', 2)         # x28 = -5>>2 = -2

# ---------------------------------------------------------------------------
# 段 3：LUI / AUIPC
# ---------------------------------------------------------------------------
I('lui',  'x29', 0x12345)         # x29 = 0x12345000
L('auipc_lbl')
I('auipc','x30', 0x00002)         # x30 = (auipc 指令地址) + 0x2000

# ---------------------------------------------------------------------------
# 段 4：Load/Store（基址 x2=0x800；data.mem 初值见下方）
#      0x800=0x11223344 0x804=0xAABBCCDD 0x808=0x55667788 0x80C=0x00FF00FF
# ---------------------------------------------------------------------------
I('lw',   'x6',  'x2', 0)         # x6  = 0x11223344
I('lh',   'x7',  'x2', 0)         # x7  = 0x3344（符号扩展，正）
I('lhu',  'x8',  'x2', 0)         # x8  = 0x00003344
I('lb',   'x9',  'x2', 1)         # x9  = 0x22（符号扩展，正）
I('lbu',  'x10', 'x2', 3)         # x10 = 0x11
I('lb',   'x11', 'x2', 4)         # x11 = 0xDD 符号扩展 = 0xFFFFFFDD
I('lh',   'x12', 'x2', 4)         # x12 = 0xCCDD 符号扩展 = 0xFFFFCCDD
I('lb',   'x13', 'x2', 0)         # x13 = 0x44

# 存储 + 读回验证
I('sw',   'x6',  'x2', 16)        # 0x810 = 0x11223344
I('sh',   'x7',  'x2', 20)        # 0x814 = 0x00003344
I('sb',   'x9',  'x2', 24)        # 0x818 = 0x22
I('lw',   'x14', 'x2', 16)        # x14 = 0x11223344
I('lw',   'x15', 'x2', 20)        # x15 = 0x00003344
I('lw',   'x16', 'x2', 24)        # x16 = 0x00000022

# ---------------------------------------------------------------------------
# 段 5：数据冒险 —— 前递（RAW，连续依赖）
# ---------------------------------------------------------------------------
I('addi', 'x17', 'x0', 7)         # x17 = 7
I('addi', 'x18', 'x17', 1)        # 依赖上一条（EX/MEM 前递）x18 = 8
I('addi', 'x19', 'x18', 1)        # 依赖（EX/MEM 前递）x19 = 9
I('add',  'x20', 'x18', 'x19')    # 双源前递 x20 = 8+9 = 17

# ---------------------------------------------------------------------------
# 段 6：数据冒险 —— Load-Use 暂停
# ---------------------------------------------------------------------------
I('lw',   'x21', 'x2', 0)         # x21 = 0x11223344
I('addi', 'x22', 'x21', 1)        # Load-Use：暂停 1 拍后 x22 = 0x11223345
I('sw',   'x22', 'x2', 28)        # 0x81C = 0x11223345
I('lw',   'x23', 'x2', 28)        # x23 = 0x11223345（读回验证）

# ---------------------------------------------------------------------------
# 段 7：条件分支（6 条）
# ---------------------------------------------------------------------------
I('addi', 'x24', 'x0', 5)         # x24 = 5
I('addi', 'x25', 'x0', 5)         # x25 = 5
L('b1')
I('beq',  'x24', 'x25', 'L_BEQ')  # 成立 → 跳转
I('addi', 'x26', 'x0', 0x111)    # 不应执行
L('L_BEQ')
I('addi', 'x26', 'x0', 1)         # x26 = 1

I('bne',  'x24', 'x25', 'L_BNE')  # 不成立 → 顺序
I('addi', 'x27', 'x0', 2)         # x27 = 2
L('L_BNE')

I('addi', 'x28', 'x0', -3)        # x28 = -3
I('addi', 'x29', 'x0', 2)         # x29 = 2
L('b3')
I('blt',  'x28', 'x29', 'L_BLT')  # -3<2 成立 → 跳转
I('addi', 'x30', 'x0', 0x111)    # 不应执行
L('L_BLT')
I('addi', 'x30', 'x0', 3)         # x30 = 3

I('bge',  'x29', 'x28', 'L_BGE')  # 2>=-3 成立 → 跳转
I('addi', 'x31', 'x0', 0x111)    # 不应执行
L('L_BGE')

I('bltu', 'x28', 'x29', 'L_BLTU') # 0xFFFFFFFD<2? 否 → 顺序
I('addi', 'x6',  'x0', 5)         # x6 = 5
L('L_BLTU')

I('bgeu', 'x29', 'x28', 'L_BGEU') # 2>=0xFFFFFFFD? 否 → 顺序
I('addi', 'x7',  'x0', 6)         # x7 = 6
L('L_BGEU')

I('addi', 'x8',  'x0', 7)         # x8 = 7
I('addi', 'x9',  'x0', 9)         # x9 = 9
I('beq',  'x8',  'x9', 'L_BEQ2')  # 不成立 → 顺序
I('addi', 'x10', 'x0', 8)         # x10 = 8
L('L_BEQ2')
I('addi', 'x11', 'x0', 9)         # x11 = 9

# 反向分支（往前跳）
L('bck')
I('addi', 'x12', 'x0', 0)         # x12 = 0
L('bck2')
I('addi', 'x12', 'x12', 1)        # x12 += 1
I('blt',  'x12', 'x10', 'bck2')   # x12<8 时回跳（验证 EX 级循环分支冲刷）
I('addi', 'x13', 'x0', 100)       # 循环结束后 x13 = 100

# ---------------------------------------------------------------------------
# 段 8：JAL / JALR（链接）
# ---------------------------------------------------------------------------
L('jal_lbl')
I('jal',  'x1', 'L_JAL')          # x1 = jal 下一条地址；跳转 L_JAL
I('addi', 'x14', 'x0', 0x111)    # 不应执行
L('L_JAL')
I('addi', 'x15', 'x0', 10)        # x15 = 10

# JALR：x16 = 当前 PC，跳到 16 字节后（即 L_JALR2）
L('jalr_lbl')
I('auipc','x16', 0)               # x16 = 本条指令地址
I('addi', 'x16', 'x16', 16)       # x16 += 16 → L_JALR2
I('jalr', 'x1', 'x16', 0)         # 跳转，x1 = 本条下一条地址
I('addi', 'x17', 'x0', 0x111)    # 不应执行
L('L_JALR2')
I('addi', 'x18', 'x0', 11)        # x18 = 11

# ---------------------------------------------------------------------------
# 段 9：FENCE / ECALL / EBREAK（本实现为 NOP）
# ---------------------------------------------------------------------------
I('fence',)
I('ecall',)
I('ebreak',)

# ---------------------------------------------------------------------------
# 段 10：结束标记 + 死循环
# ---------------------------------------------------------------------------
I('addi', 'x31', 'x0', 0x5A5)    # PASS 标记（12 位立即数范围内）
L('end_loop')
I('beq',  'x0', 'x0', 'end_loop') # 无限循环，供 Testbench 采样

# ============================ 汇编：两遍扫描 ================================
labels = {}
code = []                          # (addr, mnemonic, args, raw)

addr = 0
for item in prog:
    if item[0] == 'label':
        labels[item[1]] = addr
    else:
        code.append((addr, item[0], item[1:]))
        addr += 4

# 收集所有分支/JAL 目标（第二遍需要）
branch_targets = {}
for a, m, args in code:
    if m in ('beq','bne','blt','bge','bltu','bgeu','jal') and isinstance(args[-1], str):
        branch_targets[a] = labels[args[-1]]

# ============================ 机器码编码 =====================================
F3 = {'addi':0,'slti':2,'sltiu':3,'xori':4,'ori':6,'andi':7,'slli':1,'srli':5,'srai':5}
LOAD_F3 = {'lb':0,'lh':1,'lw':2,'lbu':4,'lhu':5}
STORE_F3 = {'sb':0,'sh':1,'sw':2}
B_F3 = {'beq':0,'bne':1,'blt':4,'bge':5,'bltu':6,'bgeu':7}
R_F3 = {'add':0,'sub':0,'sll':1,'slt':2,'sltu':3,'xor':4,'srl':5,'sra':5,'or':6,'and':7}
R_F7 = {'sub':0x20,'sra':0x20}

insts = {}                         # addr -> 机器码
for a, m, args in code:
    if m == 'lui':
        rd, imm = xnum(args[0]), args[1]
        insts[a] = ((imm & 0xFFFFF) << 12) | (rd << 7) | OP_LUI
    elif m == 'auipc':
        rd, imm = xnum(args[0]), args[1]
        insts[a] = ((imm & 0xFFFFF) << 12) | (rd << 7) | OP_AUIPC
    elif m == 'jal':
        rd = xnum(args[0])
        insts[a] = enc_jal(rd, branch_targets[a] - a)
    elif m == 'jalr':
        rd, rs1, imm = xnum(args[0]), xnum(args[1]), args[2]
        insts[a] = enc_i(0, rd, rs1, imm, OP_JALR)
    elif m in B_F3:
        rs1, rs2 = xnum(args[0]), xnum(args[1])   # B 型格式: bcc rs1, rs2, offset
        insts[a] = enc_b(B_F3[m], rs2, rs1, branch_targets[a] - a)
    elif m in LOAD_F3:
        rd, rs1, imm = xnum(args[0]), xnum(args[1]), args[2]
        insts[a] = enc_i(LOAD_F3[m], rd, rs1, imm, OP_LOAD)
    elif m in STORE_F3:
        rs2, rs1, imm = xnum(args[0]), xnum(args[1]), args[2]
        insts[a] = enc_s(STORE_F3[m], rs2, rs1, imm)
    elif m in F3:
        rd, rs1, imm = xnum(args[0]), xnum(args[1]), args[2]
        if m in ('slli','srli','srai'):
            shamt = imm & 0x1F
            if m == 'srai':
                imm_c = 0x400 | shamt
            else:
                imm_c = shamt
        else:
            imm_c = imm & 0xFFF
        insts[a] = enc_i(F3[m], rd, rs1, imm_c, OP_OPIMM)
    elif m in R_F3:
        rd, rs1, rs2 = xnum(args[0]), xnum(args[1]), xnum(args[2])
        insts[a] = enc_r(R_F7.get(m, 0), rs2, rs1, R_F3[m], rd)
    elif m == 'fence':
        insts[a] = 0x0000000F
    elif m == 'ecall':
        insts[a] = 0x00000073
    elif m == 'ebreak':
        insts[a] = 0x00100073
    else:
        raise ValueError('unknown mnemonic: %s @ 0x%X' % (m, a))

# ============================ 解释执行（期望值） =============================
mem = {}
init_words = {0x800: 0x11223344, 0x804: 0xAABBCCDD, 0x808: 0x55667788, 0x80C: 0x00FF00FF}
for base, w in init_words.items():
    for i in range(4):
        mem[base + i] = (w >> (8 * i)) & 0xFF

regs = [0] * 32
written = set()

def ld(addr, size, sign):
    v = 0
    for i in range(size):
        v |= (mem.get(addr + i, 0) << (8 * i))
    if sign and size < 4:
        v = sxt(v, size * 8)
    return u32(v)

def st(addr, size, val):
    for i in range(size):
        mem[addr + i] = (val >> (8 * i)) & 0xFF

pc = 0
step = 0
MAX_STEPS = 20000
while step < MAX_STEPS:
    step += 1
    m, args = None, None
    for a, mm, aa in code:
        if a == pc:
            m, args = mm, aa
            break
    if m is None:
        break
    npc = pc + 4
    # ---- 运算类 ----
    if m in R_F3 or m in F3 or m == 'lui' or m == 'auipc':
        rd = xnum(args[0])
        if m == 'lui':
            res = (args[1] & 0xFFFFF) << 12
        elif m == 'auipc':
            res = pc + ((args[1] & 0xFFFFF) << 12)
        else:
            if m in R_F3:
                v1, v2 = regs[xnum(args[1])], regs[xnum(args[2])]
            else:  # I 型
                v1 = regs[xnum(args[1])]
                if m in ('slli','srli','srai'):
                    v2 = args[2] & 0x1F
                else:
                    v2 = sxt(args[2] & 0xFFF, 12)   # 12 位有符号立即数扩展
            if m in ('add','addi'):
                res = v1 + v2
            elif m in ('sub',):
                res = v1 - v2
            elif m in ('sll','slli'):
                res = v1 << (v2 & 0x1F)
            elif m in ('srl','srli'):
                res = (v1 & 0xFFFFFFFF) >> (v2 & 0x1F)
            elif m in ('sra','srai'):
                res = sxt(v1, 32) >> (v2 & 0x1F)
            elif m in ('slt','slti'):
                res = 1 if sxt(v1, 32) < sxt(v2, 32) else 0
            elif m in ('sltu','sltiu'):
                res = 1 if u32(v1) < u32(v2) else 0
            elif m in ('xor','xori'):
                res = v1 ^ v2
            elif m in ('or','ori'):
                res = v1 | v2
            elif m in ('and','andi'):
                res = v1 & v2
        regs[rd] = u32(res)
        written.add(rd)
    # ---- Load ----
    elif m in LOAD_F3:
        rd, rs1, imm = xnum(args[0]), xnum(args[1]), args[2]
        addr = u32(regs[rs1] + imm)
        sign = m in ('lb', 'lh')
        size = 1 if m in ('lb', 'lbu') else (2 if m in ('lh', 'lhu') else 4)
        regs[rd] = ld(addr, size, sign)
        written.add(rd)
    # ---- Store ----
    elif m in STORE_F3:
        rs2, rs1, imm = xnum(args[0]), xnum(args[1]), args[2]
        addr = u32(regs[rs1] + imm)
        size = 1 if m == 'sb' else (2 if m == 'sh' else 4)
        st(addr, size, regs[rs2])
    # ---- Branch ----
    elif m in B_F3:
        rs1, rs2 = xnum(args[0]), xnum(args[1])
        a, b = regs[rs1], regs[rs2]
        taken = False
        if m == 'beq':   taken = (a == b)
        elif m == 'bne': taken = (a != b)
        elif m == 'blt': taken = sxt(a, 32) < sxt(b, 32)
        elif m == 'bge': taken = sxt(a, 32) >= sxt(b, 32)
        elif m == 'bltu': taken = u32(a) < u32(b)
        elif m == 'bgeu': taken = u32(a) >= u32(b)
        if taken:
            npc = branch_targets[pc]
    # ---- JAL / JALR ----
    elif m == 'jal':
        rd = xnum(args[0])
        regs[rd] = u32(pc + 4)
        written.add(rd)
        npc = branch_targets[pc]
    elif m == 'jalr':
        rd, rs1, imm = xnum(args[0]), xnum(args[1]), args[2]
        regs[rd] = u32(pc + 4)
        written.add(rd)
        npc = (regs[rs1] + imm) & ~1
    # ---- FENCE / ECALL / EBREAK：NOP ----
    elif m in ('fence', 'ecall', 'ebreak'):
        pass
    else:
        raise ValueError('interpreter: unknown %s @ 0x%X' % (m, pc))
    pc = u32(npc)
    # 进入 end_loop 死循环后停止
    if pc == labels['end_loop']:
        break

if step >= MAX_STEPS:
    raise RuntimeError('interpreter reached MAX_STEPS')

# ============================ 输出文件 =======================================
base = os.path.dirname(os.path.abspath(__file__))

# ---- inst.mem：指令机器码（零填充到 256 词，避免 ROM 尾部未初始化 X）----
with open(os.path.join(base, 'inst.mem'), 'w') as f:
    for a, m, args in code:
        f.write('%08X\n' % insts[a])
    pad = ((len(code) + 0xFF) & ~0xFF) - len(code)   # 补齐到 0x100 词
    for _ in range(pad):
        f.write('00000000\n')

# ---- data.mem：数据初值（$readmemh 支持 @addr 定位）----
with open(os.path.join(base, 'data.mem'), 'w') as f:
    for base_addr in sorted(init_words):
        f.write('@%X\n' % (base_addr >> 2))
        f.write('%08X\n' % init_words[base_addr])

# ---- expect.mem：最终寄存器期望值（未写过的为 x，便于 === 比对）----
with open(os.path.join(base, 'expect.mem'), 'w') as f:
    for i in range(32):
        if i in written:
            f.write('%08X\n' % regs[i])
        else:
            f.write('xxxxxxxx\n')

# ============================ 自检：打印摘要 ==================================
print('总指令数: %d  (程序结束地址 0x%X)' % (len(code), code[-1][0] + 4))
print('解释执行步数: %d' % step)
print('最终 PC: 0x%X' % pc)
print('x31 (PASS 标记): 0x%08X' % regs[31])
print('已写寄存器: %s' % sorted(written))
print('生成完成: inst.mem / data.mem / expect.mem')