# -*- coding: utf-8 -*-
"""第三十七批：更新 M15 的锚点（跟随 patch73 的实现改动）。

【背景】patch73 把 `analytics_toggle` 的上报从「临时改 DB.analytics」改成「`opts.force` 旁路」，
    M15 的 `from` 串指向的正是**旧实现** → 锚点失配。
    ⚠️ 变异闸把「锚点失配」记成「漏网」（两种问题混在一起，看不出是哪种）→ 必须同批修。

【M15 的语义要保留】它测的是「先置位再上报 → 关闭动作被自己的开关掐掉」
    —— 这是 DoD 57 的核心场景，与 M53（临时改 DB）**不是同一件事**：
      M15：置位**在前** → 上报被 `analytics === false` 的门掐掉 → 关闭动作丢失；
      M53：置位**在中途**（先 true 后 next）→ 上报发出去了，但用户状态被动过。
    → M15 改到新实现上：把「先上报」改成「先置位」。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

OLD = (
    '    from: "    DB.analytics = true;\\n'
    '    track(\\"analytics_toggle\\", { enabled: String(next) }, { omitItemCount: true });'
    '   // 不带台账件数（DoD 51）\\n'
    '    DB.analytics = next;",\n'
    '    to:   "    DB.analytics = next;\\n'
    '    track(\\"analytics_toggle\\", { enabled: String(next) }, { omitItemCount: true });"'
)

NEW = (
    '    from: "    track(\\"analytics_toggle\\", { enabled: String(next) },\\n'
    '          { omitItemCount: true, force: true });'
    '   // 不带台账件数（DoD 51）+ 旁路开关不受限制\\n'
    '    DB.analytics = next;",\n'
    '    to:   "    DB.analytics = next;\\n'
    '    track(\\"analytics_toggle\\", { enabled: String(next) }, { omitItemCount: true, force: true });"'
)

MUT_REPS = [
    (OLD, NEW),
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
    apply(MUT, MUT_REPS, "MUT")
