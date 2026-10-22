# -*- coding: utf-8 -*-
"""诊断：M46 变异锚点为何失配。逐字节打印 from 与文件实际内容的 repr。"""
import io, os, re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

src = io.open(SELF, encoding="utf-8").read()
mut = io.open(MUT, encoding="utf-8").read()

# 从 mutation-check.js 里抽出 M46 块的 from/to 字面量（是 JS 字符串字面量）
i = mut.find('id: "M46"')
blk = mut[i:i+400]
print("=== M46 块原文 ===")
print(blk[:300])

# JS 字符串字面量 → Python 值：把 \" \" 和 \\ 转义还原
m_from = re.search(r'from: "((?:[^"\\]|\\.)*)"', blk)
m_to = re.search(r'to:   "((?:[^"\\]|\\.)*)"', blk)
if not m_from:
    print("!! 没能抽出 from"); raise SystemExit(1)


def js_unescape(s):
    out = []
    i = 0
    while i < len(s):
        if s[i] == "\\" and i + 1 < len(s):
            nxt = s[i+1]
            if nxt == "n":
                out.append("\n"); i += 2; continue
            if nxt == "t":
                out.append("\t"); i += 2; continue
            if nxt == "r":
                out.append("\r"); i += 2; continue
            if nxt == "\\":
                out.append("\\"); i += 2; continue
            if nxt == '"':
                out.append('"'); i += 2; continue
            if nxt == "'":
                out.append("'"); i += 2; continue
            out.append("\\" + nxt); i += 2; continue
        out.append(s[i]); i += 1
    return "".join(out)


frm = js_unescape(m_from.group(1))
to = js_unescape(m_to.group(1)) if m_to else None
print("=== JS 解码后的 from ===")
print(repr(frm))
print("=== 在 selfcheck.js 中的出现次数 ===")
print(src.count(frm))
print("=== 文件中第 179 行 repr ===")
lines = src.split("\n")
for idx, ln in enumerate(lines):
    if "replace(/<!--" in ln:
        print(idx+1, repr(ln))
