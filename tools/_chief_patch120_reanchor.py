#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""重定折叠态相关的三条变异锚点（文案改过两轮 → 锚点失配，不是漏网）"""
import os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
P = os.path.join(ROOT, "tools", "mutation-check.js")

REPS = [
    # M43：删掉例外句
    ('    from: "另外「你关掉过这个开关」会记一次（只记设备标识，不记台账件数和物品内容）。 ",\n'
     '    to:   ""',
     '    from: "如果你关掉「使用数据」开关，那一次会记一条（只记设备标识，不记台账件数和物品内容）。 ",\n'
     '    to:   ""'),
    # M85：改回「没有别的内容」
    ('    from: "另外「你关掉过这个开关」会记一次（只记设备标识，不记台账件数和物品内容）。",\n'
     '    to:   "另外「你关掉过这个开关」这件事会记一次，没有别的内容。"',
     '    from: "如果你关掉「使用数据」开关，那一次会记一条（只记设备标识，不记台账件数和物品内容）。",\n'
     '    to:   "另外「你关掉过这个开关」这件事会记一次，没有别的内容。"'),
    # M94：改回过去时
    ('    from: "如果你关掉「使用数据」开关，那一次会记一条（只记这台设备的标识，不记台账件数和物品内容）。",\n'
     '    to:   "另外「你关掉过这个开关」会记一次（只记这台设备的标识，不记台账件数和物品内容）。"',
     '    from: "如果你关掉「使用数据」开关，那一次会记一条（只记设备标识，不记台账件数和物品内容）。",\n'
     '    to:   "另外「你关掉过这个开关」会记一次（只记设备标识，不记台账件数和物品内容）。"'),
]

src = open(P, encoding="utf8").read()
for i, (old, new) in enumerate(REPS):
    c = src.count(old)
    if c != 1:
        print("  [ERROR] rep%d：命中 %d 次（应为 1）→ 拒绝写盘" % (i, c))
        sys.exit(1)
    src = src.replace(old, new, 1)
open(P, "w", encoding="utf8").write(src)
print("  变异锚点已重定（%d 条）" % len(REPS))
