# -*- coding: utf-8 -*-
"""诊断：DoD 53 与 §1.5 的分母定义捕获值到底差在哪。"""
import io, os, re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
prd = io.open(os.path.join(ROOT, "docs", "PRD.md"), encoding="utf-8").read()

sec15 = prd[prd.index("### 1.5"):prd.index("### 1.6")]
sec13 = prd[prd.index("## 13."):prd.index("## 14.")]

def dod_of(no):
    m = re.search(r"^" + str(no) + r"\.\s", sec13, re.M)
    start = m.start()
    rest = sec13[start + m.end():]
    nxt = re.search(r"^\d+\.\s", rest, re.M)
    return sec13[start:start + m.end() + (nxt.start() if nxt else len(rest))]

d50 = dod_of(50)
d53 = dod_of(53)
pat = r"分母\s*=\s*([^；|\n]+)"

for name, txt in (("§1.5", sec15), ("DoD50", d50), ("DoD53", d53)):
    m = re.search(pat, txt)
    v = m.group(1) if m else None
    print(name, "->", repr(v))
    if v:
        print("   norm:", repr(re.sub(r"[*_`]", "", re.sub(r"\s", "", v))))
