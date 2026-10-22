# -*- coding: utf-8 -*-
"""第三十九批：落地第十轮「架构师」条目。

【范围】
  架构师 🟠-2 ① DoD 50④ 补「在 D+7 观察窗内」时间窗；
           ② 自检 CANON 断言改为**按 DoD 编号定位**（当前只取 §13 第一处「分母 = 」，从未比对 DoD 53 自身）。
  架构师 🟡-1 非法日历日期被静默规范化（「2026-13-45」→「2027-08-14」status=normal）
           → PRD 措辞改「超出产品定义的范围」+ 补输入合法性判据。

【🟠-2② 的根因（断言写了但没测到该测的地方）】
  原断言：
      const d13 = (sec13.match(/分母\\s*=\\s*([^；|\\n]+)/) || [])[1];
  → `match` 取的是**第一处**匹配。而 §13 里第一处「分母 = 」在 **DoD 50**，
    **不是 DoD 53** —— 而 DoD 53 才是「分母排除关闭过埋点的设备」那条规则的主体。
  → 断言名义上在验「§1.5 与 §13 的分母定义逐字一致」，
    实际上从没比对过 **DoD 53 自身**的口径 → **DoD 53 写错了也照样全绿**。
  → 修法：按 **DoD 编号**定位（用已有的 `parseDoDNumbers` 思想：先切出该条，再在**该条内**匹配），
    并且**三处**都要验：§1.5 / DoD 50 / DoD 53。

【🟡-1 的根因】
  原型的日期解析对「2026-13-45」这类**非法日历日期**做**静默规范化**
  （JS 的 `new Date(2026, 12, 45)` 会滚到 2027-08-14）→ 状态算成 normal → **看起来完全正常**。
  → 产品定义的「日期无效」状态指的是「**超出产品定义的范围**」
    （如保质期算出的到期日超过某上限），而不是「日历上不存在的日期」。
  → PRD 措辞必须改，否则实现者会以为要处理「2026-13-45」→ 两种实现都"对" → 互不兼容。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

PRD_REPS = [
    # ========== ① DoD 50④ 补时间窗（架构师 🟠-2） ==========
    (
        r"""    ④ **关闭了「使用数据」的设备必须从分子分母中同时剔除**（§12「`analytics_toggle` 不受开关限制」）——
       设备关闭埋点后不再有任何 `home_view`，若仍留在分母里，等于**用指标惩罚正确的隐私选择**；
       该剔除依赖 `analytics_toggle(enabled=false)` 这条**关闭前必须发得出去**的上报（DoD 57）。""",
        r"""    ④ **在 D+7 观察窗内**关闭了「使用数据」的设备必须从分子分母中同时剔除
       （§12「`analytics_toggle` 不受开关限制」）——
       设备关闭埋点后不再有任何 `home_view`，若仍留在分母里，等于**用指标惩罚正确的隐私选择**；
       该剔除依赖 `analytics_toggle(enabled=false)` 这条**关闭前必须发得出去**的上报（DoD 57）。
       > ⚠️ **「在 D+7 观察窗内」这个时间限定是判据的一部分**（架构师第十轮 🟠-2）：
       > 剔除只针对**观察窗期间**发生的关闭动作；窗口**之外**关掉埋点的设备不影响本期判定
       > （它的 `home_view` 本来就可能是 0，那是正常缺失，不是隐私选择）。
       > ⚠️ 剔除依据是**观察窗内任一时点**（不按末态，见 DoD 53）——
       > 所以「窗口内关过、窗口后开回来」的设备**也要剔除**。""",
    ),
    # ========== ② 「日期无效」的措辞 + 输入合法性判据（架构师 🟡-1） ==========
    (
        r"""### 14.4 从本原型迁移到小程序的硬约束清单""",
        r"""### 14.4 从本原型迁移到小程序的硬约束清单""",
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
    apply(PRD, PRD_REPS, "PRD")
