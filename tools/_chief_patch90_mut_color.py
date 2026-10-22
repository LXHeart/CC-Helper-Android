# -*- coding: utf-8 -*-
"""第五十批：为「逐底色」对比度断言补变异（验证它真的能抓住非白底上的不达标）。

【为什么必须补】
  旧断言只验白底 → `--line-input:#7D9B8B` 在白底上 3.03 达标 → 放行 →
  但它在 `.row.active` 底色 `#FAFCFB` 上只有 2.94（不达标）。
  → 若不补变异，无法证明「逐底色」这个改动**真的抓得住**旧色值。

【M63】把 `--line-input` 改回压深前的 `#7D9B8B`
  → 在白底上仍是 3.03（**旧断言会放行**）→ 在 `#FAFCFB` 上 2.94 → 新断言必须变红。
  → 这条变异正是**旧断言漏网、新断言抓住**的直接对照。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

MUT_REPS = [
    (
        r"""  {
    id: "M27",""",
        r"""  {
    id: "M63",
    desc: "【机制侧】表单下划线色改回压深前的 #7D9B8B（白底达标但 .row.active 底色只有 2.94:1）",
    file: "prototype/index.html",
    from: "  --line-input:#789686;",
    to:   "  --line-input:#7D9B8B;"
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
