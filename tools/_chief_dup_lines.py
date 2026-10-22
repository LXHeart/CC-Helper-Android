#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""列出重复行的**出现行号**，供精确清理"""
import sys, collections

path = sys.argv[1]
minlen = int(sys.argv[2]) if len(sys.argv) > 2 else 30
lines = open(path, encoding="utf8").read().split("\n")
pos = collections.defaultdict(list)
for i, l in enumerate(lines):
    s = l.strip()
    if len(s) >= minlen and not set(s) <= set("-|: "):
        pos[s].append(i + 1)
print("文件:", path, "行数:", len(lines))
for s, ps in sorted(pos.items(), key=lambda kv: -len(kv[1])):
    if len(ps) >= 2:
        print("%2d× 行 %s" % (len(ps), ps))
        print("     |", s[:118])
