# -*- coding: utf-8 -*-
"""patch96b —— 修 patch96 的 mutation 插入位置错误

【问题】patch96 的 post_mut 用 `src.rfind("];")` 找 MUTATIONS 数组结尾，
    但文件**末尾**还有 `let caught = 0, missed = [];` → rfind 命中的是它 →
    M74 被插到运行时代码里，把 `missed = []` 改成了 `missed = [ {...} ]` → 脚本语法变了。

【修法】
1. 把被插坏的那段还原成 `let caught = 0, missed = [];`；
2. 用**可靠锚点**（M73 条目的结尾）把 M74 插进 MUTATIONS 数组。
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

M74 = '''  {
    id: "M74",
    desc: "DoD 57/60④：把 toggle-analytics 顺序改回「先上报后置位」（写盘失败时后台误判设备已关埋点）",
    file: "prototype/index.html",
    from: "    const ok = commit(() => save(DB), next?\\"已开启使用数据统计\\":\\"已关闭使用数据统计\\", snap);\\n    if (ok) track(\\"analytics_toggle\\", { enabled: String(next) },\\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制",
    to:   "    track(\\"analytics_toggle\\", { enabled: String(next) },\\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制\\n    const ok = commit(() => save(DB), next?\\"已开启使用数据统计\\":\\"已关闭使用数据统计\\", snap);"
  }'''


def post_mut(src):
    # --- ① 还原被插坏的那段 ---
    broken = "let caught = 0, missed = [\n" + M74 + "\n];"
    if broken in src:
        src = src.replace(broken, "let caught = 0, missed = [];", 1)
    # --- ② 用可靠锚点插进 MUTATIONS 数组 ---
    if 'id: "M74"' not in src:
        anchor = ('    to:   "—— 否则「关闭后不再上报台账件数」这句对外承诺是**假的**：'
                  '**关闭这一次恰恰报了台账件数** |"\n  }\n];')
        if src.count(anchor) != 1:
            sys.stderr.write("MISS mutation：M73 锚点命中 %d 次\n" % src.count(anchor))
            sys.exit(1)
        src = src.replace(anchor, anchor[:-3] + M74 + "\n];", 1)
    return src


if __name__ == "__main__":
    apply_with_dep(MUT, [], "patch96b-mut", post=post_mut)
    print("--- patch96b done ---")
