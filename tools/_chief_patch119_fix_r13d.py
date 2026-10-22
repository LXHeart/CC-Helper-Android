#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r13d 收尾：修三处自检红"""
import os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
P_PRD = os.path.join(ROOT, "docs", "PRD.md")
P_PROTO = os.path.join(ROOT, "prototype", "index.html")
P_CHECK = os.path.join(ROOT, "tools", "selfcheck.js")


def apply_reps(path, reps, label):
    src = open(path, encoding="utf8").read()
    n = 0
    for i, (old, new) in enumerate(reps):
        c = src.count(old)
        if c != 1:
            print("  [ERROR] %s rep%d：命中 %d 次（应为 1）→ 拒绝写盘" % (label, i, c))
            sys.exit(1)
        src = src.replace(old, new, 1)
        n += 1
    open(path, "w", encoding="utf8").write(src)
    print("  %s：应用 %d 条" % (label, n))


apply_reps(P_PRD, [
    # DoD 55 的**注释**里也写着「你删掉 N 件物品了」→ 与正文一样改成不带 N
    ('    > 主文案直接说「你删掉 N 件物品了」，「要不要记点新的？」作为价值补充。',
     '    > 主文案直接说「**你删掉物品了**」，「要不要记点新的？」作为价值补充（**不带件数**）。'),
], "PRD")

apply_reps(P_PROTO, [
    # 折叠态超 1 字（96 > 95）→ 压缩
    ('（只记这台设备的标识，不记台账件数和物品内容）。',
     '（只记设备标识，不记台账件数和物品内容）。'),
], "原型")

apply_reps(P_CHECK, [
    # 空态② 的 t2 要**按内容选**，不能取第一个 `<p class="t2">`（那是「还没有物品」那个空态）
    ('  const m = proto.match(/<p class="t2">([\\s\\S]*?)<\\/p>/);\n'
     '  assert(m, "找不到空态第二段的 t2 文本");\n'
     '  const t2 = m[1];',
     '  // ⚠️ **不能取第一个 `<p class="t2">`** —— 那是「还没有物品」那个空态（第三种），\n'
     '  //   必须**按内容选**：含「删掉的物品无法恢复」的那一段。\n'
     '  const allT2 = Array.from(proto.matchAll(/<p class="t2">([\\s\\S]*?)<\\/p>/g)).map(x => x[1]);\n'
     '  const t2 = allT2.find(x => x.indexOf("删掉的物品无法恢复") >= 0) || "";\n'
     '  assert(t2, "找不到空态②（你删掉物品了）那一段的 t2 文本");\n'
     '  assert(t2.indexOf("你删掉物品了") < 0, "空态② 的 t2 不应重复「你删掉物品了」（那是 t1）");'),
], "自检")
print("完成")
