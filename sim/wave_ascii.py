#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================================
# wave_ascii.py — 把 ModelSim 导出的 VCD 转成 ASCII 周期波形图
# 用法:  python sim/wave_ascii.py <起始周期> <结束周期>
# 数据源: sim/wave_core.vcd  (由 sim/run_vcd.do 生成)
# 说明:   每列 = 1 个时钟周期（采样于 clk 上升沿）
# ============================================================================

import re
import sys

VCD = r"c:\Users\cqm87\Desktop\fpga\riscvCPU\sim\wave_core.vcd"
WANTED = ['clk', 'rst_n', 'if_pc', 'if_inst', 'stall', 'ex_branch_taken',
          'forward_a', 'forward_b', 'ex_alu_result', 'wb_rd', 'wb_wdata']

# ---------------- 解析 $var 声明 ----------------
scope_stack = []
var_bit = {}     # (path,name) -> {bit: id}     1-bit 拆开（注意: 同一网络可能被多次声明, id 相同, 值共享）
var_bus = {}     # (path,name) -> id            bus 形式 (reg 32 等)

with open(VCD, 'r') as f:
    for line in f:
        line = line.strip()
        if not line:
            continue
        if line.startswith('$scope'):
            scope_stack.append(line.split()[2])
        elif line.startswith('$upscope'):
            scope_stack.pop()
        elif line.startswith('$var'):
            # 1) $var wire 1 i if_pc [31] $end          —— 1-bit 拆开
            # 2) $var reg 32 E, pc [31:0] $end          —— bus
            toks = line.split()
            path = '.'.join(scope_stack)
            wid = toks[3]
            name = toks[4]
            if len(toks) > 5 and '[' in toks[5]:
                if ':' in toks[5]:
                    # bus: [hi:lo]
                    m = re.search(r'\[(\d+):(\d+)\]', toks[5])
                    if m:
                        var_bus.setdefault((path, name), wid)
                else:
                    m = re.search(r'\[(\d+)\]', toks[5])
                    if m:
                        var_bit.setdefault((path, name), {})[int(m.group(1))] = wid
            else:
                # 无下标: 1-bit 信号 (clk / rst_n / stall ...)
                var_bit.setdefault((path, name), {})[0] = wid

# 组装目标信号 (只保留 u_core 顶层)
bit_targets = {k: v for k, v in var_bit.items() if k[1] in WANTED and k[0] == 'tb_riscv_core.u_core'}
bus_targets = {k: v for k, v in var_bus.items() if k[1] in WANTED and k[0] == 'tb_riscv_core.u_core'}

# ---------------- 解析值变化 ----------------
changes = {}        # id -> [(time, value)], value 为字符('0'/'1'/'x')或 int
cur_t = 0
with open(VCD, 'r') as f:
    for line in f:
        line = line.strip()
        if not line:
            continue
        c = line[0]
        if c == '#':
            cur_t = int(line[1:])
        elif c in '01xXzZ':
            val, wid = line[0].lower(), line[1:]
            changes.setdefault(wid, []).append((cur_t, val))
        elif c in 'bB':
            m = re.match(r'[bB]([01xzXZ]+)(\S+)', line)
            if m:
                bits_str, wid = m.group(1).lower(), m.group(2)
                if wid in var_bus:
                    # VCD bus 值: 左起为 MSB
                    v = 0
                    has_x = False
                    for ch in bits_str:
                        v <<= 1
                        if ch in 'x':
                            has_x = True
                        elif ch == '1':
                            v |= 1
                    changes.setdefault(wid, []).append((cur_t, 'x' if has_x else v))

def sample_at(wid, t):
    for tt, v in reversed(changes.get(wid, [])):
        if tt <= t:
            return v
    return 'x'

def get_value(name, t):
    """按 (path,name) 取 t 时刻整数值; 若含 x/z 返回 None"""
    # bus 优先
    for key in list(bus_targets):
        if key[1] == name:
            v = sample_at(bus_targets[key], t)
            return None if v == 'x' else v
    for key in list(bit_targets):
        if key[1] == name:
            bits = bit_targets[key]
            val = 0
            ok = True
            for bi in range(max(bits) + 1):
                wid = bits.get(bi)
                if wid is None:
                    continue
                v = sample_at(wid, t)
                if v in ('x', 'z'):
                    ok = False
                    break
                if v == '1':
                    val |= (1 << bi)
            return val if ok else None
    return None

# ---------------- 时钟上升沿（采样点） ----------------
clk_key = ('tb_riscv_core.u_core', 'clk')
clk_wid = bit_targets[clk_key][0]
posedges = []
prev = 'x'
for tt, v in changes[clk_wid]:
    if v == '1' and prev == '0':
        posedges.append(tt)
    prev = v

# ---------------- 渲染 ----------------
def render(start_cycle, end_cycle):
    st = posedges[start_cycle:end_cycle]
    if not st:
        print('无可用周期（超出仿真长度）')
        return
    cyc = list(range(start_cycle, start_cycle + len(st)))
    w = 5
    def row(label, cells):
        print(label.ljust(13) + '| ' + ' '.join(str(x).rjust(w) for x in cells))
    print('采样: clk 上升沿 %d~%d ps' % (st[0], st[-1]))
    print('=' * (15 + len(st) * (w + 1)))
    row('周期', cyc)
    row('clk', ['-|'] * len(st))
    row('rst_n', [get_value('rst_n', t) for t in st])
    row('pc(IF)', ['%03x' % (get_value('if_pc', t) or 0) for t in st])
    row('inst(IF)', ['%08x' % (get_value('if_inst', t) or 0) for t in st])
    row('stall', [get_value('stall', t) for t in st])
    row('fwdA', [get_value('forward_a', t) for t in st])
    row('fwdB', [get_value('forward_b', t) for t in st])
    row('br_taken', [get_value('ex_branch_taken', t) for t in st])
    row('alu_out', ['%08x' % (get_value('ex_alu_result', t) or 0) for t in st])
    row('wb_rd', [get_value('wb_rd', t) for t in st])
    row('wb_data', ['%08x' % (get_value('wb_wdata', t) or 0) for t in st])
    print('=' * (15 + len(st) * (w + 1)))

if __name__ == '__main__':
    args = [a for a in sys.argv[1:]]
    if len(args) >= 2:
        render(int(args[0]), int(args[1]))
    else:
        for s, e in [(0, 16), (50, 88)]:
            render(s, e)
            print()
