# -*- coding: utf-8 -*-
"""patch97 —— 修 M15 / M50 / M53 三条变异 + 给 patch96 加防截断守卫

【问题】
1. **M15 / M53 锚点失配** —— patch96 改了 `toggle-analytics` 的结构（先落盘后上报），
   这两条变异的 `from` 指向的是**旧结构** → 「变异没打上」→ 它们的覆盖面**静默消失**。
   ⚠️ 这类「锚点失配」在变异器里被记成漏网，但它**不是**断言漏网，而是**变异本身失效**——
   必须**修变异**，否则那两条覆盖就是假的。
2. **M50 锚点不唯一** —— patch95 新增的检查块里也有一行
   `const sec13 = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));`
   → 与 DoD 54 块里的那行撞成 2 次 → 变异器拒绝执行（打歪防护生效了，但覆盖也没了）。
   → 修法：给新增块换个变量名（`sec13` → `sec13p`），**不改** M50 的锚点。
3. **patch96 的 post_mut 会截断文件** —— 用 `src[:idx]` 拼接时若 `rfind("];")` 命中的是
   运行时代码里的 `];`，**文件后半段会被删掉**，而且 `node --check` 仍然通过
   （删的是运行时语句，不是语法错误）→ 脚本**静默少跑一半**。
   → 修法：post_mut 加守卫 —— 拼完之后**必须**仍含结尾统计行，否则报错退出。
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SC = os.path.join(ROOT, "tools", "selfcheck.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")
P96 = os.path.join(ROOT, "tools", "_chief_patch96_analytics_toggle_order.py")

TAIL_MARK = 'console.log("变异 " + MUTATIONS.length + " 条 | 抓到 " + caught + " 条 | 漏网 " + missed.length + " 条");'


def rep1(src, old, new, tag):
    c = src.count(old)
    if c == 0:
        return src
    if c > 1:
        sys.stderr.write("MISS %s：命中 %d 次（歧义）→ %s\n" % (tag, c, old[:60]))
        sys.exit(1)
    return src.replace(old, new, 1)


# ======================================================================
# 1. selfcheck：给新增块换变量名
# ======================================================================
def post_sc(src):
    old = ('  const sec13 = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));\n'
           '  assert(sec13.indexOf("被提醒才知道") < 0, "§1.3 不得写「被提醒才知道」");\n'
           '  assert(sec13.indexOf("打开就被提醒") >= 0,\n')
    new = ('  // ⚠️ **变量名必须与 DoD 54 块里的 `sec13` 区分开** ——\n'
           '  //   同名同值的声明会让**变异锚点撞车**（M50 的 from 命中 2 次 → 变异器拒绝执行 → 覆盖静默消失）。\n'
           '  const sec13p = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));\n'
           '  assert(sec13p.indexOf("被提醒才知道") < 0, "§1.3 不得写「被提醒才知道」");\n'
           '  assert(sec13p.indexOf("打开就被提醒") >= 0,\n')
    return rep1(src, old, new, "SC-sec13重命名")


# ======================================================================
# 2. mutation-check：修 M15 / M50 / M53
# ======================================================================
NEW_M15_FROM = ('    if (ok) track("analytics_toggle", { enabled: String(next) },\n'
                '          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制')
NEW_M15_TO = ('    if (ok) track("analytics_toggle", { enabled: String(next) },\n'
              '          { omitItemCount: true });   // 变异：去掉 force 旁路 → 关闭动作被自己的开关掐掉')
NEW_M53_TO = ('    if (ok) { DB.analytics = true; track("analytics_toggle", { enabled: String(next) },'
              ' { omitItemCount: true }); DB.analytics = next; }   // 变异：临时改 DB.analytics 再改回来')
M50_OLD_FROM = ('  const sec13 = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));')
M50_OLD_TO = ('  const sec13 = prd.slice(prd.indexOf("## 1. 产品概述"), prd.indexOf("## 2."));')


def post_mut(src):
    # --- M15：改锚点 + 改变异内容 ---
    old_m15 = ('    from: "    track(\\"analytics_toggle\\", { enabled: String(next) },\\n'
               '          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制\\n'
               '    DB.analytics = next;",\n'
               '    to:   "    DB.analytics = next;\\n'
               '    track(\\"analytics_toggle\\", { enabled: String(next) }, { omitItemCount: true });"')
    new_m15 = ('    from: "    if (ok) track(\\"analytics_toggle\\", { enabled: String(next) },\\n'
               '          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制",\n'
               '    to:   "    if (ok) track(\\"analytics_toggle\\", { enabled: String(next) },\\n'
               '          { omitItemCount: true });   // 变异：去掉 force 旁路 → 关闭动作被自己的开关掐掉"')
    src = rep1(src, old_m15, new_m15, "MUT-M15")

    # --- M53：改锚点 + 改变异内容 ---
    old_m53 = ('    from: "    track(\\"analytics_toggle\\", { enabled: String(next) },\\n'
               '          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制\\n'
               '    DB.analytics = next;",\n'
               '    to:   "    DB.analytics = true;\\n'
               '    track(\\"analytics_toggle\\", { enabled: String(next) }, { omitItemCount: true });\\n'
               '    DB.analytics = next;"')
    new_m53 = ('    from: "    if (ok) track(\\"analytics_toggle\\", { enabled: String(next) },\\n'
               '          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制",\n'
               '    to:   "    if (ok) { DB.analytics = true; track(\\"analytics_toggle\\", { enabled: String(next) },'
               ' { omitItemCount: true }); DB.analytics = next; }   // 变异：临时改 DB.analytics 再改回来"')
    src = rep1(src, old_m53, new_m53, "MUT-M53")

    # --- M50：改描述（锚点靠 selfcheck 换变量名解决） ---
    src = rep1(
        src,
        'desc: "【机制侧】DoD 54 的区间切片改回章级（§1.6 的秒数被算进禁止区 → 判据形同虚设）"',
        'desc: "【机制侧】DoD 54 的区间切片改回章级（§1.6 的秒数被算进禁止区 → 判据形同虚设）"' +
        "\n    // ⚠️ 锚点唯一性靠 selfcheck 侧给新增块换变量名（sec13 → sec13p）保证",
        "MUT-M50描述",
    )
    return src


# ======================================================================
# 3. patch96：加防截断守卫
# ======================================================================
def post_p96(src):
    old = """    idx = src.rstrip().rfind("];")
    if idx < 0:
        sys.stderr.write("MISS mutation：找不到 MUTATIONS 数组结尾\\n")
        sys.exit(1)
    return src[:idx].rstrip("\\n") + "\\n" + MUTATION + "\\n"
"""
    new = """    # ⚠️ **不能用 `rfind("];")` 找数组结尾** —— 文件末尾的运行时代码里也有 `];`
    #   （`let caught = 0, missed = [];`）→ rfind 命中它 → `src[:idx]` 会**把文件后半段整个删掉**，
    #   而且 `node --check` 仍然通过（删的是运行时语句，不是语法错误）→ 脚本**静默少跑一半**。
    #   → 改用**内容锚点**：MUTATIONS 数组的结尾是「最后一个 Mxx 条目 + `];`」。
    TAIL = 'console.log("变异 " + MUTATIONS.length + " 条 | 抓到 " + caught + " 条 | 漏网 " + missed.length + " 条");'
    if TAIL not in src:
        sys.stderr.write("MISS mutation：文件缺少结尾统计行（主循环可能已被截断）\\n")
        sys.exit(1)
    idx = src.rfind("];", 0, src.index(TAIL))
    if idx < 0:
        sys.stderr.write("MISS mutation：找不到 MUTATIONS 数组结尾\\n")
        sys.exit(1)
    out = src[:idx].rstrip("\\n") + "\\n" + MUTATION + "\\n" + src[idx:]
    if TAIL not in out:
        sys.stderr.write("MISS mutation：拼接后结尾统计行丢失 → 拒绝写盘\\n")
        sys.exit(1)
    return out
"""
    return rep1(src, old, new, "P96-守卫")


if __name__ == "__main__":
    apply_with_dep(SC, [], "patch97-self", post=post_sc)
    apply_with_dep(MUT, [], "patch97-mut", post=post_mut)
    apply_with_dep(P96, [], "patch97-p96guard", post=post_p96)
    print("--- patch97 done ---")
