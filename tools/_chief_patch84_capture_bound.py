# -*- coding: utf-8 -*-
"""第四十四批：修分母定义的捕获边界（`。` 与 `；` 的差异造成假红）。

【诊断结果】
    §1.5  捕获 → '首次成功录入的设备数（…不计入分母）**'          （后接 `；`）
    DoD 53 捕获 → '首次成功录入的设备数（…不计入分母）**。'        （后接 `。`）
    → norm 去掉 `*` 后仍差一个 `。` → 假红。

【根因】捕获正则 `([^；|\\n]+)` 只排除了 `；`，没排除 `。`（和其他中文标点）。
    而**同一个定义写在不同上下文里，后面跟的标点本来就不一样**
    （表格单元格里是 `；`，句子里是 `。`）→ 用「抓字符直到标点」的方式取定义，
    必然把标点差异也抓进来。

【修法】捕获边界改为「排除所有中文/英文句读」：
    `([^；。|、\\n]+)` —— 定义内部不含这些标点，所以截断点是可靠的。
    ⚠️ 归一化仍保留去 `*`/`_`（markdown 强调）。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

SELF_REPS = [
    (
        r"""  const d15 = (sec15.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];
  const m50 = (d50.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];
  const m53 = (d53.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];""",
        r"""  // ⚠️ 捕获边界必须排除**所有句读**（`；。、`）—— 只排除 `；` 会把句末的 `。` 抓进来，
  //   而同一个定义写在表格单元格里后接 `；`、写在句子里后接 `。` → 标点差异造成**假红**。
  const D = /分母\s*=\s*([^；。、|\n]+)/;
  const d15 = (sec15.match(D) || [])[1];
  const m50 = (d50.match(D) || [])[1];
  const m53 = (d53.match(D) || [])[1];""",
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
