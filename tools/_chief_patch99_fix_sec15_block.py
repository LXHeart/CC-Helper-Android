# -*- coding: utf-8 -*-
"""patch99 —— 修 patch98 引出的两处：DoD 51 折叠态断言措辞 + §1.5 引用块搬离表格

【问题】
1. **DoD 51 的断言钉死了旧措辞**「关掉开关这个动作本身会记录一次」，
   而 patch98 已按用户之声第十一轮 🟠G 改成用户词「你关掉过这个开关这件事会记一次」→
   断言变红。
   ⚠️ 这是**判据自身过时**（不是实现错）—— 假红比假绿更危险，会诱导下一个人把措辞改回去。
   → 修法：判据改为「**例外必须被说到**」的同义集合，不再钉死某一句；
     但**集合之外任何措辞都不放过**（新增措辞必须同步进集合）。
2. **§1.5 的 13 行 `>` 引用块仍在表格中间**（patch98 的断言先把它抓出来了）→
   它会**终止前面的表格**，让后 5 行（护栏/守护/结果/结果/诊断）脱离表格结构。
   → 修法：把整块**移到表格之后**（用户之声第十一轮 🟠H）。
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRD = os.path.join(ROOT, "docs", "PRD.md")
SC = os.path.join(ROOT, "tools", "selfcheck.js")


def rep1(src, old, new, tag):
    c = src.count(old)
    if c == 0:
        return src
    if c > 1:
        sys.stderr.write("MISS %s：命中 %d 次（歧义）→ %s\n" % (tag, c, old[:60]))
        sys.exit(1)
    return src.replace(old, new, 1)


# ======================================================================
# 1. selfcheck：DoD 51 折叠态断言改同义集合
# ======================================================================
def post_sc(src):
    old = ('  assert(closedHtml.indexOf("关掉开关这个动作本身会记录一次") >= 0,\n'
           '         "折叠态摘要必须提到「关掉开关这个动作本身会记录一次」—— 例外是决策必需信息，不该只藏在展开区");\n')
    new = ('  // ⚠️ **措辞要求随用户之声第十一轮 🟠G 调整**：原措辞「关掉开关这个动作本身会记录一次」\n'
           '  //   是**内部口径**（普通用户不知道什么叫「动作本身」）→ 改成用户词「你关掉过这个开关」。\n'
           '  //   → 判据改为「**例外必须被说到**」的**同义集合**，不再钉死某一句；\n'
           '  //     但集合之外任何措辞都不放过（新增措辞必须同步进集合，否则会假绿）。\n'
           '  const closedHasException =\n'
           '    closedHtml.indexOf("关掉开关这个动作本身会记录一次") >= 0 ||\n'
           '    closedHtml.indexOf("你关掉过这个开关") >= 0;\n'
           '  assert(closedHasException,\n'
           '         "折叠态摘要必须提到「关掉这个动作本身会被记录一次」—— 例外是决策必需信息，不该只藏在展开区");\n')
    return rep1(src, old, new, "SC-DoD51折叠态")


# ======================================================================
# 2. PRD：把 §1.5 的引用块整体移到表格之后
# ======================================================================
def post_prd(src):
    # 幂等守卫：块已经搬走就不动
    if "§1.5 指标表**下方**的注释块" in src:
        return src
    lines = src.split("\n")
    # 定位 §1.5 区间
    try:
        i15 = next(i for i, l in enumerate(lines) if l.startswith("### 1.5"))
        i16 = next(i for i, l in enumerate(lines) if l.startswith("### 1.6") and i > i15)
    except StopIteration:
        sys.stderr.write("MISS PRD：找不到 §1.5 区间\n")
        sys.exit(1)
    seg = lines[i15:i16]
    # 北极星行之后的第一行 `> ` 开头 → 引用块起点
    start = None
    for i, l in enumerate(seg):
        if l.startswith("| **北极星**"):
            start = i + 1
            break
    if start is None:
        sys.stderr.write("MISS PRD：找不到北极星行\n")
        sys.exit(1)
    while start < len(seg) and not seg[start].startswith(">"):
        start += 1
    end = start
    while end < len(seg) and seg[end].startswith(">"):
        end += 1
    if end <= start:
        sys.stderr.write("MISS PRD：§1.5 里没找到 `> ` 引用块\n")
        sys.exit(1)
    block = seg[start:end]
    rest = seg[:start] + seg[end:]
    # 表格最后一行 = rest 里最后一个以 `| 诊断 |` 开头的行
    last_idx = None
    for i, l in enumerate(rest):
        if l.startswith("| 诊断 |"):
            last_idx = i
    if last_idx is None:
        sys.stderr.write("MISS PRD：找不到 §1.5 指标表最后一行\n")
        sys.exit(1)
    note = ([
        "",
        "> ⚠️ **以下为 §1.5 指标表**下方**的注释块**（不属于表格）：",
        "> Markdown 渲染时 `>` 块会**终止**前面的表格 —— 注释块必须放在表格**之后**，",
        "> 否则它后面的行会脱离表格结构（口径最密的 5 行最难读）。",
    ] + block)
    new_seg = rest[:last_idx + 1] + note + rest[last_idx + 1:]
    out = lines[:i15] + new_seg + lines[i16:]
    return "\n".join(out)


if __name__ == "__main__":
    apply_with_dep(PRD, [], "patch99-prd", post=post_prd)
    apply_with_dep(SC, [], "patch99-self", post=post_sc)
    print("--- patch99 done ---")
