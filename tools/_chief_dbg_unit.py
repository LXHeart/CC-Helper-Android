#!/usr/bin/env python3
# -*- coding: utf-8 -*-
import os
import sys
# ⚠️ 路径必须**相对脚本位置**推导，不能写死绝对路径：
#   原写法 `/Users/LXH/claude/expiry-manage/docs/PRD.md` 在项目改名（→ CC Helper）
#   与换机后**都指向不存在的路径** → 一行就报错，且没人知道它原来指向哪。
# → 用 `__file__` 上溯两级到仓库根，再进 docs/。
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRD = os.path.join(ROOT, "docs", "PRD.md")
if not os.path.exists(PRD):
    sys.exit("找不到 PRD：%s" % PRD)
lines = open(PRD, encoding="utf8").read().split("\n")
M = "> ⚠️ **「输入年上限」与「到期日年上限」是两个量**（架构师第十一轮 🟠-2）："
hits = [i for i, l in enumerate(lines) if l.strip() == M.strip()]
print("hits(0-based):", hits)
for k in range(len(hits) - 1):
    a = lines[hits[k]:hits[k] + 11]
    b = lines[hits[k + 1]:hits[k + 1] + 11]
    if a != b:
        print("差异在第 %d/%d 份之间（1-based %d vs %d）" % (k + 1, k + 2, k + 1, k + 2))
        for x in range(11):
            if a[x] != b[x]:
                print("  [%d] A: %r" % (x, a[x]))
                print("      B: %r" % (b[x],))
        break
else:
    print("11 行窗口全部一致")
print("--- 最后一份尾部 ---")
for i in range(hits[-1], min(len(lines), hits[-1] + 14)):
    print("%d|%s" % (i + 1, lines[i]))
