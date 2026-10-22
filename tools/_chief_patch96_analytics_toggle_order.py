# -*- coding: utf-8 -*-
"""patch96 —— 技术官第十一轮 🔴-2：DoD 57 与 DoD 60④ 互斥 + 原型顺序错

【问题】
原型 `toggle-analytics` 的顺序是「**先上报 → 再置位 → 最后落盘**」：
    track("analytics_toggle", …, {force:true});   // ← 先上报
    DB.analytics = next;                            // ← 再置位
    const ok = commit(() => save(DB), …, snap);     // ← 最后落盘（失败则回滚）

落盘失败时 `commit()` 会 `DB = JSON.parse(snap)` 回滚 → **开关实际还是旧值**，
而那条 `analytics_toggle(enabled=false)` **已经发出去**了：
  ① 违反 DoD 60④「落盘失败时不得上报该动作的埋点事件」；
  ② 后台按 DoD 53「任一 `enabled=false` 即剔除」把这台设备**剔出北极星分母** →
     它继续上报却不被计入；
  ③ 用户界面显示「保存失败，请重试」+ 回滚后的「已开启使用数据统计」
     → **用户以为关掉了、埋点其实还开着** → **隐私承诺被自己弄假**。

**DoD 57 与 DoD 60④ 在「落盘失败」这一情形下无法同时满足** → 必须改其中一条口径。
→ 裁决：**改 DoD 57**，从「先上报、后置位」改为「**先落盘成功、再强制上报**」。
  这一条同时满足 DoD 60④ 与 DoD 57 的原始目的（「我关掉了」这条必须发得出去）。

【改什么】
1. `docs/PRD.md` DoD 57 —— 口径改写 + 写明「为什么不能先上报再落盘」。
2. `prototype/index.html` toggle-analytics —— 改成「落盘成功 → 再 `opts.force` 上报」。
3. `tools/selfcheck.js`
   ① DoD 60① 补断言「**写盘失败时不得上报 analytics_toggle**」；
   ② DoD 57② 的注释措辞同步（注释里还写着「先上报后置位」）。
4. `tools/mutation-check.js` 加 M74 —— 把顺序改回「先上报后置位」，必须被抓到。
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRD = os.path.join(ROOT, "docs", "PRD.md")
PROTO = os.path.join(ROOT, "prototype", "index.html")
SC = os.path.join(ROOT, "tools", "selfcheck.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")


def rep1(src, old, new, tag):
    c = src.count(old)
    if c == 0:
        return src
    if c > 1:
        sys.stderr.write("MISS %s：命中 %d 次（歧义）→ %s\n" % (tag, c, old[:60]))
        sys.exit(1)
    return src.replace(old, new, 1)


# ======================================================================
# 1. PRD：DoD 57 口径
# ======================================================================
def post_prd(src):
    old = ("57. **`analytics_toggle` 不受「使用数据」开关限制**（§12 / §1.5）：关闭埋点时**这条上报必须照发**\n"
           "    （**先上报、后置位**）；其余事件在开关关闭后一律不发。\n"
           "    > ⚠️ 顺序不能反：**先置位再上报**会让这条记录被自己的开关掐掉 —— 「我关掉了」这条记录恰恰是**最该发出去**的一条。\n")
    new = ("57. **`analytics_toggle` 不受「使用数据」开关限制**（§12 / §1.5）：关闭埋点时**这条上报必须照发**\n"
           "    （**先落盘成功、再强制上报**）；其余事件在开关关闭后一律不发。\n"
           "    > ⚠️ 顺序不能反：**先置位再上报**会让这条记录被自己的开关掐掉 —— 「我关掉了」这条记录恰恰是**最该发出去**的一条。\n"
           "    > ⚠️ **但也不能「先上报、再落盘」**（技术官第十一轮 🔴-2）：落盘失败时内存会回滚 →\n"
           "    >   开关**实际仍是旧值**，而那条 `analytics_toggle` **已经发出去** →\n"
           "    >   ① 违反 **DoD 60④**（落盘失败不得上报该动作的埋点事件）；\n"
           "    >   ② 后台按 DoD 53「任一 `enabled=false` 即剔除」把这台设备**剔出北极星分母** → 它继续上报却不被计入；\n"
           "    >   ③ 用户界面显示「保存失败，请重试」+ 回滚后的「已开启使用数据统计」\n"
           "    >      → **用户以为关掉了、埋点其实还开着** → **隐私承诺被自己弄假**。\n"
           "    > → 正确顺序：**置位 → 落盘 → 落盘成功后再用 `opts.force` 旁路上报**\n"
           "    >   （`opts.force` 保证「落盘后 `analytics=false`」不会把这条掐掉，且**不修改 `DB.analytics`**）。\n")
    return rep1(src, old, new, "PRD-DoD57")


# ======================================================================
# 2. 原型：toggle-analytics 顺序
# ======================================================================
def post_proto(src):
    old = ('    const snap = JSON.stringify(DB);\n'
           '    track("analytics_toggle", { enabled: String(next) },\n'
           '          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制\n'
           '    DB.analytics = next;\n'
           '    const ok = commit(() => save(DB), next?"已开启使用数据统计":"已关闭使用数据统计", snap);\n')
    new = ('    const snap = JSON.stringify(DB);\n'
           '    DB.analytics = next;\n'
           '    // ⚠️ **必须「先落盘成功、再强制上报」**（技术官第十一轮 🔴-2）：\n'
           '    //   原写法是「先上报 → 再置位 → 最后落盘」→ 落盘失败时内存回滚 → **开关实际还是旧值**，\n'
           '    //   而那条 analytics_toggle **已经发出去** → 后台据此把这台设备剔出北极星分母，\n'
           '    //   用户界面却显示「保存失败，请重试」+「已开启使用数据统计」\n'
           '    //   → **用户以为关掉了、埋点其实还开着** → 隐私承诺被自己弄假（且违反 DoD 60④）。\n'
           '    //   `opts.force` 旁路保证「落盘后 analytics=false」不会把这条掐掉，且**不改写 DB.analytics**。\n'
           '    const ok = commit(() => save(DB), next?"已开启使用数据统计":"已关闭使用数据统计", snap);\n'
           '    if (ok) track("analytics_toggle", { enabled: String(next) },\n'
           '          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制\n')
    return rep1(src, old, new, "PROTO-toggle-analytics顺序")


# ======================================================================
# 3. selfcheck
# ======================================================================
def post_sc(src):
    # --- ① DoD 60① 补「写盘失败时不得上报 analytics_toggle」 ---
    old = ('  failMain(); clearToasts();\n'
           '  g.handleAction("toggle-analytics", { dataset:{} }, {});\n'
           '  sandbox.localStorage.setItem = orig;\n')
    new = ('  const nTog = g.EVENT_LOG.filter(e => e.name === "analytics_toggle").length;\n'
           '  failMain(); clearToasts();\n'
           '  g.handleAction("toggle-analytics", { dataset:{} }, {});\n'
           '  sandbox.localStorage.setItem = orig;\n'
           '  // ⚠️ **写盘失败时不得上报 analytics_toggle**（技术官第十一轮 🔴-2）——\n'
           '  //   落盘失败 → 开关回滚成旧值 → 用户其实**没关掉**；\n'
           '  //   而若这条已经发出去，后台会按 DoD 53「任一 enabled=false 即剔除」把这台设备剔出分母，\n'
           '  //   且用户界面显示「已开启使用数据统计」→ **用户以为关掉了、埋点其实还开着**。\n'
           '  assert(g.EVENT_LOG.filter(e => e.name === "analytics_toggle").length === nTog,\n'
           '         "写盘失败时不得上报 analytics_toggle（开关实际回滚成旧值，用户并没有关掉）");\n')
    src = rep1(src, old, new, "SC-DoD60补analytics_toggle")

    # --- ② DoD 57② 的注释措辞同步 ---
    old2 = ('  // ② 开启方向：关着 -> 开（此时 track() 首行会 return，必须靠「先上报后置位」绕开）\n')
    new2 = ('  // ② 开启方向：关着 -> 开（此时 track() 首行会 return，必须靠 `opts.force` 旁路绕开）\n'
            '  //    ⚠️ 顺序是「**置位 → 落盘成功 → 再强制上报**」（DoD 57 / 技术官第十一轮 🔴-2）：\n'
            '  //       「先上报再落盘」在落盘失败时会让后台误判设备已退出埋点（用户其实没关掉）。\n')
    src = rep1(src, old2, new2, "SC-DoD57注释")
    return src


# ======================================================================
# 4. mutation-check.js：M74
# ======================================================================
MUTATION = '''  {
    id: "M74",
    desc: "DoD 57/60④：把 toggle-analytics 顺序改回「先上报后置位」（写盘失败时后台误判设备已关埋点）",
    file: "prototype/index.html",
    from: "    const ok = commit(() => save(DB), next?\\"已开启使用数据统计\\":\\"已关闭使用数据统计\\", snap);\\n    if (ok) track(\\"analytics_toggle\\", { enabled: String(next) },\\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制",
    to:   "    track(\\"analytics_toggle\\", { enabled: String(next) },\\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制\\n    const ok = commit(() => save(DB), next?\\"已开启使用数据统计\\":\\"已关闭使用数据统计\\", snap);"
  }
];'''


def post_mut(src):
    if 'id: "M74"' in src:
        return src
    # 找到数组末尾
    # ⚠️ **不能用 `rfind("];")` 找数组结尾** —— 文件末尾的运行时代码里也有 `];`
    #   （`let caught = 0, missed = [];`）→ rfind 命中它 → `src[:idx]` 会**把文件后半段整个删掉**，
    #   而且 `node --check` 仍然通过（删的是运行时语句，不是语法错误）→ 脚本**静默少跑一半**。
    #   → 改用**内容锚点**：MUTATIONS 数组的结尾是「最后一个 Mxx 条目 + `];`」。
    TAIL = 'console.log("变异 " + MUTATIONS.length + " 条 | 抓到 " + caught + " 条 | 漏网 " + missed.length + " 条");'
    if TAIL not in src:
        sys.stderr.write("MISS mutation：文件缺少结尾统计行（主循环可能已被截断）\n")
        sys.exit(1)
    idx = src.rfind("];", 0, src.index(TAIL))
    if idx < 0:
        sys.stderr.write("MISS mutation：找不到 MUTATIONS 数组结尾\n")
        sys.exit(1)
    out = src[:idx].rstrip("\n") + "\n" + MUTATION + "\n" + src[idx:]
    if TAIL not in out:
        sys.stderr.write("MISS mutation：拼接后结尾统计行丢失 → 拒绝写盘\n")
        sys.exit(1)
    return out


if __name__ == "__main__":
    apply_with_dep(PRD, [], "patch96-prd", post=post_prd)
    apply_with_dep(PROTO, [], "patch96-proto", post=post_proto)
    apply_with_dep(SC, [], "patch96-self", post=post_sc)
    apply_with_dep(MUT, [], "patch96-mut", post=post_mut)
    print("--- patch96 done ---")
