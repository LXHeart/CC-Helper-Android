# -*- coding: utf-8 -*-
"""第三十六批：为 DoD 62 的三条断言补变异（验证可证伪）。

【为什么必须补】
  DoD 62 的三条断言是**本轮新增**的，若不补变异，就无法证明它们**真的能抓住问题**
  （而不是恰好恒真）。本批给每条加一条变异：
    M52 device_id 兜底回来（`if (!devId) return;` → 兜底成 `"d-unknown"`）→ 应变红
    M53 `analytics_toggle` 改回「临时改 DB.analytics」（旁路 → 先置 true 再置回）→ 应变红
    M54 `opts.force` 旁路被删（关闭埋点时 analytics_toggle 不再上报）→ 应变红

【M53 是本批最有价值的一条】
  「临时改 DB.analytics 再改回来」与「旁路开关」在**最终状态上完全一样** ——
  只看最终状态的断言永远抓不到它 → 必须**监视赋值序列**。
  → 这条变异就是用来证明「赋值序列监视」这个判据确实有效。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

MUT_REPS = [
    (
        r"""  {
    id: "M27",""",
        r"""  {
    id: "M52",
    desc: "【机制侧】device_id 未就绪时改回兜底值「d-unknown」（所有设备聚合成一台 → 污染北极星分母）",
    file: "prototype/index.html",
    from: "  const devId = DB && DB.deviceId;\n  if (!devId) return;",
    to:   "  const devId = (DB && DB.deviceId) || \"d-unknown\";"
  },
  {
    id: "M53",
    desc: "【机制侧】analytics_toggle 改回「临时改 DB.analytics 再改回来」（改用户状态去凑上报）",
    file: "prototype/index.html",
    from: "    track(\"analytics_toggle\", { enabled: String(next) },\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制\n    DB.analytics = next;",
    to:   "    DB.analytics = true;\n    track(\"analytics_toggle\", { enabled: String(next) }, { omitItemCount: true });\n    DB.analytics = next;"
  },
  {
    id: "M54",
    desc: "【机制侧】删掉 opts.force 旁路（关闭埋点时 analytics_toggle 不再上报 → 后台判成「没回来」）",
    file: "prototype/index.html",
    from: "  if (!(opts && opts.force) && DB && DB.analytics === false) return;",
    to:   "  if (DB && DB.analytics === false) return;"
  },
  {
    id: "M27",""",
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
    apply(MUT, MUT_REPS, "MUT")
