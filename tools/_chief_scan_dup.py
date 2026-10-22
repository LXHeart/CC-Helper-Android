#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""扫描 PRD / 原型里的重复块（r11 补丁「old ⊂ new 重复应用」留下的痕迹）"""
import sys, collections

def scan(path, minlen=30, mincount=2):
    txt = open(path, encoding="utf8").read()
    lines = txt.split("\n")
    print("=" * 70)
    print("文件:", path, "总行数:", len(lines))
    # ① 整行重复
    c = collections.Counter()
    for l in lines:
        s = l.strip()
        if len(s) >= minlen and not set(s) <= set("-|: "):
            c[s] += 1
    print("--- 重复整行 ---")
    for l, n in c.most_common():
        if n >= mincount:
            print("  %2d× %s" % (n, l[:120]))
    # ② 连续重复块（窗口 8 行）
    print("--- 连续重复块（窗口 8 行）---")
    W = 8
    seen = {}
    for i in range(len(lines) - W):
        blk = tuple(x.strip() for x in lines[i:i + W])
        if not any(blk):
            continue
        seen.setdefault(blk, []).append(i + 1)
    for blk, pos in seen.items():
        if len(pos) >= 2:
            print("  块重复 %d× 起始行 %s" % (len(pos), pos))
            for x in blk[:3]:
                print("      |", x[:110])
            print("      | ...")

for p in sys.argv[1:]:
    scan(p)
