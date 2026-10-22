# -*- coding: utf-8 -*-
"""第三十八批：修正 M15 的变异设计（在新实现下它失效了）。

【问题】M15 变异把「先上报」改成「先置位再上报」→ 但新实现用了 `opts.force` 旁路，
    **旁路会绕过「analytics 关闭则不上报」的门** → 事件照样发出去 → 自检不红 → 变异无效。
    ⚠️ 变异本身是坏的（不是断言写漏了）→ **变异无效**和**断言缺失**在输出里长得一样
    （都记成「漏网」）→ 必须靠「看变异逻辑」区分。

【修法】M15 必须**同时移除 force 旁路**，才能还原「先置位 → 被自己的开关掐掉」这个场景：
    from: 先上报(force) + 后置位
    to:   先置位 + 再上报(无 force)
    → 此时 `analytics === false` 的门生效 → 关闭动作被掐掉 → DoD 57 的断言变红。

【同时】M54 已经测「删掉 force 旁路」（关闭埋点时不再上报）——
    M15 测的是「顺序颠倒 + 无 force」（关闭动作被掐掉），两者**不是同一件事**，保留两条。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

with io.open(MUT, encoding="utf-8") as f:
    src = f.read()

# ---- M15 的 to 行：加上「先置位」且**去掉 force** ----
blk_start = src.find('    id: "M15",')
if blk_start < 0:
    sys.stderr.write("MISS: 未找到 M15 块\n"); sys.exit(1)
blk_end = src.find("  },", blk_start)
block = src[blk_start:blk_end]

to_start = block.find("\n    to:   ")
if to_start < 0:
    sys.stderr.write("MISS: M15 块内未找到 to 行\n"); sys.exit(1)
to_start += 1
to_end = block.index("\n", to_start)
old_to = block[to_start:to_end]

new_to = (
    '    to:   "    DB.analytics = next;\\n'
    '    track(\\"analytics_toggle\\", { enabled: String(next) }, { omitItemCount: true });"'
)
src = src.replace(old_to, new_to, 1)

# ---- M15 的 desc 补一句「为什么要同时去掉 force」 ----
old_desc = '    desc: "toggle-analytics 改回「先置位再上报」（关闭动作被自己的开关掐掉，DoD 57）",'
new_desc = ('    desc: "toggle-analytics 改回「先置位再上报」且去掉 force 旁路'
            '（关闭动作被自己的开关掐掉，DoD 57）",')
if old_desc in src:
    src = src.replace(old_desc, new_desc, 1)

with io.open(MUT, "w", encoding="utf-8") as f:
    f.write(src)
print("OK MUT   M15 fixed")
print("   new to:", new_to[:130])
