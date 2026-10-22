# -*- coding: utf-8 -*-
"""第四十二批：让 DoD 53 自身带上**显式分母定义**（配合 patch81 的按编号定位断言）。

【为什么改 DoD 53 而不是放宽断言】
  patch81 的新断言按编号定位后暴露了真实问题：**DoD 53 里没有「分母 = …」的显式定义**，
  它写的是「必须从分子分母中同时剔除」—— 这是**剔除规则**，不是**分母定义**。
  → 而 DoD 53 自己要求「§1.5 与本条的分母定义必须逐字一致」→
    **它要求自己有一份分母定义，自己却没有** → 这条规则**字面上不成立**。
  → 修法（改文档而不是放宽断言）：给 DoD 53 补上**与 §1.5 逐字一致的分母定义**。
  ⚠️ 教训：断言变严后报红，可能是**文档本身不自洽**，而不是断言写错了。
    「放宽断言让它过」是掩盖问题的做法。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")

OLD = r"""53. **北极星分母排除「关闭过埋点的设备」**（§1.5 / §12）：**在 D+7 观察窗内任一时点关闭过「使用数据」的设备，必须从分子分母中同时剔除**；
    §1.5 与本条的**分母定义必须逐字一致**，且都写明「**观察窗内关闭过埋点的设备不计入分母**」。"""

NEW = r"""53. **北极星分母排除「关闭过埋点的设备」**（§1.5 / §12）：**在 D+7 观察窗内任一时点关闭过「使用数据」的设备，必须从分子分母中同时剔除**；
    §1.5 与本条的**分母定义必须逐字一致**，且都写明「**观察窗内关闭过埋点的设备不计入分母**」——
    本条的分母定义为：**分母 = 首次成功录入的设备数（观察窗内关闭过埋点的设备不计入分母）**。
    > ⚠️ **本条此前只写了「剔除规则」而没有「分母定义」**——
    > 它一边要求「与 §1.5 的分母定义逐字一致」，一边自己没有分母定义 → **这条规则字面上不成立**。
    > 架构师第十轮 🟠-2 指出：断言若用「取 §13 第一处『分母 = 』」的写法，
    > 取到的是 DoD 50 而不是本条 → **本条的口径从未被真正比对过** → 写错了也照样全绿。
    > → 现在断言按 **DoD 编号**定位（§1.5 / DoD 50 / DoD 53 三处都验）。"""

PRD_REPS = [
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
    apply(PRD, PRD_REPS, "PRD")
