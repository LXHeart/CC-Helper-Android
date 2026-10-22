# -*- coding: utf-8 -*-
"""第四十五批：为「按 DoD 编号定位」的分母断言补变异（验证可证伪）。

【为什么必须补】
  patch81 把 CANON 断言从「取 §13 第一处『分母 = 』」改成「按 DoD 编号定位」。
  这是**判据本身的强化** —— 若不补变异，无法证明它真的能抓住「DoD 53 写错」。

【两条变异】
  M55：把 **DoD 53** 的分母定义改错（去掉「观察窗内关闭过埋点的设备不计入分母」）→ 应变红
       ⚠️ 这一条正是**旧判据抓不到**的：旧判据取的是 DoD 50 的定义，DoD 53 写错也照样全绿。
  M56：把 **DoD 50④** 的「D+7 观察窗内」时间限定删掉 → 应变红
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

MUT_REPS = [
    (
        r"""  {
    id: "M27",""",
        r"""  {
    id: "M55",
    desc: "【机制侧】DoD 53 的分母定义写错（去掉「观察窗内关闭过埋点的设备不计入分母」）",
    file: "docs/PRD.md",
    from: "本条的分母定义为：**分母 = 首次成功录入的设备数（观察窗内关闭过埋点的设备不计入分母）**。",
    to:   "本条的分母定义为：**分母 = 首次成功录入的设备数**。"
  },
  {
    id: "M56",
    desc: "【机制侧】DoD 50④ 删掉「在 D+7 观察窗内」的时间限定（时间限定是判据的一部分）",
    file: "docs/PRD.md",
    from: "    ④ **在 D+7 观察窗内**关闭了「使用数据」的设备必须从分子分母中同时剔除",
    to:   "    ④ 关闭了「使用数据」的设备必须从分子分母中同时剔除"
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
