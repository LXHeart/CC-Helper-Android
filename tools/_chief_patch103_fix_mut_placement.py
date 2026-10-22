# -*- coding: utf-8 -*-
"""patch103 —— 把错位的 M75–M78 搬回 MUTATIONS 数组 + 给 patch102 的插入锚点换成可靠锚点

【问题】patch102 的 post_mut 用 `src.rfind("];", 0, src.index(TAIL))` 找数组结尾，
    而 `let caught = 0, missed = [];` 里也有 `];` 且**在 TAIL 之前** →
    rfind 命中的是它 → M75–M78 被插到了**运行时代码区**（不是数组里）→
    变异器仍然报「74 条」（新条目根本没进数组，覆盖**静默消失**）。
    ⚠️ 这与 patch96 的截断是**同一个根因**：`];` 在 JS 里不是数组结尾的可靠标记。

【修法】
1. 把 M75–M78 从运行时代码区搬回 MUTATIONS 数组（插在数组结尾的 `];` 之前）；
2. 插入锚点改成**内容锚点**：`];` + 紧跟的「跑起来」注释块 —— 它唯一。
"""
import io
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MUT = os.path.join(ROOT, "tools", "mutation-check.js")
P102 = os.path.join(ROOT, "tools", "_chief_patch102_sec144_assert.py")

ARR_END = "];\n\n/* ============ 跑起来 ============ */"


def post_mut(src):
    if "id: \"M75\"" not in src:
        return src
    # ① 取出错位块
    i = src.find('  {\n    id: "M75",')
    if i < 0:
        sys.stderr.write("MISS mutation：找不到 M75 块\n")
        sys.exit(1)
    # 找到该块结束：其后第一个单独成行的 `];`
    j = src.find("\n];", i)
    if j < 0:
        sys.stderr.write("MISS mutation：找不到错位块的结尾\n")
        sys.exit(1)
    j += len("\n];")
    block = src[i:j]
    # 去掉块尾的 `];`（数组结尾由原数组的 `];` 承担）
    if block.endswith("\n];"):
        block = block[: -len("\n];")]
    src = src[:i] + src[j:]
    # ② 插回数组：数组结尾的 `];` 之前
    k = src.find(ARR_END)
    if k < 0:
        sys.stderr.write("MISS mutation：找不到 MUTATIONS 数组结尾锚点\n")
        sys.exit(1)
    src = src[:k] + block + "\n" + src[k:]
    return src


def post_p102(src):
    old = '    idx = src.rfind("];", 0, src.index(TAIL))\n'
    new = ('    # ⚠️ **`];` 不是数组结尾的可靠标记** —— 运行时代码里也有（`let caught = 0, missed = [];`）\n'
           '    #   → 用**内容锚点**：`];` + 紧跟的「跑起来」注释块（唯一）。\n'
           '    ARR_END = "];\\n\\n/* ============ 跑起来 ============ */"\n'
           '    idx = src.find(ARR_END)\n')
    if old in src:
        src = src.replace(old, new, 1)
    old2 = '    out = src[:idx].rstrip("\\n") + "\\n" + MUTATIONS + "\\n" + src[idx:]'
    new2 = '    out = src[:idx].rstrip("\\n") + "\\n" + MUTATIONS + "\\n" + src[idx:]'
    return src


if __name__ == "__main__":
    apply_with_dep(MUT, [], "patch103-mut", post=post_mut)
    apply_with_dep(P102, [], "patch103-p102", post=post_p102)
    print("--- patch103 done ---")
