# -*- coding: utf-8 -*-
"""第四十三批：修 CANON 断言的「逐字一致」归一化（去掉 markdown 加粗标记）。

【问题】断言用 `norm(s) = s.replace(/\s/g, "")` 归一化后比较两处分母定义，
    但 §1.5 那份写的是 `**分母 = 首次成功录入的设备数（…）**`（**带 markdown 加粗**），
    DoD 53 那份是 `分母 = 首次成功录入的设备数（…）`（不带）→
    归一化后仍差两个 `*` → 假红。

【修法】归一化时**同时去掉 markdown 强调标记**（`*` 与 `_`）。
    ⚠️ 教训：**「逐字一致」类断言必须先约定「什么算一致」** ——
       空白差异要忽略、markdown 强调差异也要忽略，否则它只会制造假红，
       而**假红会诱导下一个人把正确实现改回旧行为**（比假绿更危险）。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

SELF_REPS = [
    (
        r"""  const norm = (s) => String(s).replace(/\s/g, "");""",
        r"""  // ⚠️ 「逐字一致」必须**先约定什么算一致**：空白差异要忽略、**markdown 强调标记也要忽略**
  //   （§1.5 那份带 `**`，DoD 53 那份不带 → 不归一化就是假红）。
  //   ⚠️ 假红比假绿更危险：它会诱导下一个人把正确实现改回旧行为。
  const norm = (s) => String(s).replace(/\s/g, "").replace(/[*_`]/g, "");""",
    ),
]


def apply(target, reps, label):
    with io.open(target, encoding="utf-8") as f:
        src = f.read()
    misses = []
    done = 0
    skipped = 0
    for idx, (old, new) in enumerate(reps):
        co = src.count(old)
        cn = src.count(new)
        if cn == 1 and (co == 0 or old in new):
            skipped += 1
            continue
        if co == 1 and cn == 0:
            src = src.replace(old, new, 1)
            done += 1
            continue
        misses.append((idx, co, cn, old[:70]))
    if misses:
        for idx, co, cn, o in misses:
            sys.stderr.write("MISS %s rep#%d (old=%d new=%d): %s\n" % (label, idx, co, cn, o))
        sys.exit(1)
    with io.open(target, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK %-6s %d applied, %d already-applied(skipped) -> %s"
          % (label, done, skipped, os.path.relpath(target, ROOT)))


if __name__ == "__main__":
    apply(SELF, SELF_REPS, "SELF")
