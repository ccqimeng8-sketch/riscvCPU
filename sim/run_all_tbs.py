#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================================
# run_all_tbs.py — 批量运行 sim/tb/ 下全部模块 testbench
# 流程:
#   1) 对每个 tb_*.v 生成独立 .do (编译全部 RTL + 该 tb, vsim -c 运行)
#   2) 输出重定向到 sim/tb_result/tb_*.txt
#   3) 解析 [FAIL] 数量与 "=== XXX: N ERRORS ===", 打印汇总表
# 用法:  python sim/run_all_tbs.py
#         (仅运行指定模块) python sim/run_all_tbs.py tb_ex_stage tb_hazard_unit
# ============================================================================
import subprocess, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RTL_DIR = os.path.join(ROOT, "rtl")
TB_DIR  = os.path.join(ROOT, "sim", "tb")
RES_DIR = os.path.join(ROOT, "sim", "tb_result")
os.makedirs(RES_DIR, exist_ok=True)

RTL = ["rtl/" + f for f in sorted(os.listdir(RTL_DIR)) if f.endswith(".v")]

def run_one(tb):
    tbname = tb[:-2]                       # 去掉 .v
    dofile = os.path.join(ROOT, "sim", "run_%s.do" % tbname)
    do_content = (
        "onerror {quit -f}\n"
        "if {[file exists work]} { vdel -all -lib work }\n"
        "vlib work\n"
        "vlog -work work %s sim/tb/%s\n"
        "vsim -c -voptargs=\"+acc\" work.%s\n"
        "run -all\n"
        "quit -f\n" % (" ".join(RTL), tb, tbname)
    )
    with open(dofile, "w") as f:
        f.write(do_content)

    outfile = os.path.join(RES_DIR, tb.replace(".v", ".txt"))
    with open(outfile, "w", encoding="utf-8", errors="replace") as f:
        subprocess.run(["vsim", "-c", "-do", dofile], cwd=ROOT,
                       stdout=f, stderr=subprocess.STDOUT)

    text = open(outfile, encoding="utf-8", errors="replace").read()
    fails = text.count("[FAIL]")
    m = re.search(r"=== (\w+): (\d+) ERRORS ===", text)
    errs = int(m.group(2)) if m else -1      # -1 = 未正常结束(编译错误/无输出)
    compile_err = 1 if re.search(r"\*\* Error", text) else 0
    return tbname, fails, errs, compile_err

def main():
    args = sys.argv[1:]
    if args:
        tbs = [a + ".v" if not a.endswith(".v") else a for a in args]
    else:
        tbs = sorted(f for f in os.listdir(TB_DIR) if f.endswith(".v"))

    print("RTL files: %d" % len(RTL))
    print("TB files : %d" % len(tbs))
    print("=" * 72)
    print("%-18s %8s %8s %8s" % ("module", "FAIL_cnt", "ERRORS", "compile"))
    print("-" * 72)
    summary = {}
    for tb in tbs:
        tbname, fails, errs, ce = run_one(tb)
        summary[tbname] = (fails, errs, ce)
        print("%-18s %8d %8s %8s" % (tbname, fails, str(errs), "Y" if ce else "-"))
    print("=" * 72)
    bad = [k for k, v in summary.items() if v[0] > 0 or v[1] != 0 or v[2]]
    if bad:
        print("FAILED modules: %s" % ", ".join(bad))
    else:
        print("ALL MODULE TBS PASSED")
    print("详细输出: sim/tb_result/*.txt")

if __name__ == "__main__":
    main()
