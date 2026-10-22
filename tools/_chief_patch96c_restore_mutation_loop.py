# -*- coding: utf-8 -*-
"""patch96c —— 恢复被 patch96 截断删除的 mutation 主循环

【问题】patch96 的 post_mut 用了 `src[:idx]`（idx = `rfind("];")`），
    而文件末尾的 `let caught = 0, missed = [];` 里也有 `];` →
    **整个主循环 + 结尾统计被截断删掉**（文件从 638 行掉到 582 行，且仍能通过 `node --check`
    —— 因为被删掉的是**运行时**代码，不是语法错误 → 脚本静默少跑一半）。
    ⚠️ 这正是「断言/工具自身被改坏但工具不报错」的典型：自检不会发现它。

【修法】从 **r11 只读快照**（`docs/snapshots/r11-20261022-1200/tools/mutation-check.js`）
    取回主循环原文（快照是评审时的只读基线，主循环自 r11 起未变），追加到 `let caught = 0, missed = [];` 之后。
    并加**自检**：`tools/mutation-check.js` 必须包含结尾统计行，否则报错退出。
"""
import io
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MUT = os.path.join(ROOT, "tools", "mutation-check.js")
SNAP = os.path.join(ROOT, "docs", "snapshots", "r11-20261022-1200", "tools", "mutation-check.js")

TAIL_MARK = 'console.log("变异 " + MUTATIONS.length + " 条 | 抓到 " + caught + " 条 | 漏网 " + missed.length + " 条");'


def post_mut(src):
    # 已经在就不用补
    if TAIL_MARK in src:
        return src
    if not os.path.exists(SNAP):
        sys.stderr.write("MISS mutation：找不到 r11 快照里的原始主循环，无法自动恢复\n")
        sys.exit(1)
    snap = io.open(SNAP, encoding="utf-8").read()
    i = snap.find("let caught = 0, missed = [];")
    if i < 0:
        sys.stderr.write("MISS mutation：快照里找不到主循环起点\n")
        sys.exit(1)
    j = snap.find(TAIL_MARK, i)
    if j < 0:
        sys.stderr.write("MISS mutation：快照里找不到主循环结尾统计\n")
        sys.exit(1)
    k = snap.find("\n", j)
    tail = snap[i + len("let caught = 0, missed = [];"):k + 1]
    if "for (const m of MUTATIONS)" not in tail:
        sys.stderr.write("MISS mutation：快照里取到的主循环不完整\n")
        sys.exit(1)
    anchor = "let caught = 0, missed = [];\n"
    if src.count(anchor) != 1:
        sys.stderr.write("MISS mutation：主循环起点锚点命中 %d 次\n" % src.count(anchor))
        sys.exit(1)
    return src.replace(anchor, anchor + tail, 1)


if __name__ == "__main__":
    apply_with_dep(MUT, [], "patch96c-mut", post=post_mut)
    print("--- patch96c done ---")
