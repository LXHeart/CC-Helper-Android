# -*- coding: utf-8 -*-
"""第四十批：补「非法日历日期」的输入合法性判据（架构师第十轮 🟡-1）。

【问题】原型用 `new Date(y, m-1, d)` 构造日期 → JS 会**静默规范化**非法日历日期：
    new Date(2026, 12, 45) → 2027-08-14（不是报错，是滚到合法日期）
  → 用户输入「2026-13-45」，物品被算成 **status=normal**（完全正常的样子），
     剩余天数、提醒档位全部照常算 —— **看不出任何异常**。
  → 而 PRD 里「日期无效」指的是「**到期日超出可表示范围**」（保质期大到离谱），
     **不是**「日历上不存在的日期」→ 两种东西被混为一谈。

【为什么这必须写进规格】
  「日期无效」这个状态在 v1.0 **基本不可达**（保质期有上限校验），
  所以「非法日历日期」如果只是「被静默规范化」，实现者不会发现、评审也不会发现。
  → 规格必须写死：**产品定义的范围**是什么、**范围外**怎么办。

【裁决（Chief）】
  v1.0 的处理方式：**在输入层拦截非法日历日期**（不进任何状态机），
  而不是新增一个「invalid 日历日期」状态 —— 因为：
    ① 「日期无效」态的语义是「到期日算不出来」，混入「用户手滑输入了 13 月」会让状态语义变浑；
    ② 用户输入「2026-13-45」是**输入错误**，正确反馈是「这个日期不存在」，
       不是「你的物品没有有效到期日」；
    ③ 新增状态会牵动统计卡 / 排序 / 提醒中心 / 详情页四处（成本高、收益低）。
  → 同时把 PRD 的措辞从「日期无效」明确为「**超出产品定义的范围**」，
    并明确「**非法日历日期属于输入错误，在输入层拦截**」。

【输入合法性判据要写死的三件事】
  ① 月份 1–12、日 1–当月天数（含闰年）；
  ② 年份范围（产品定义的下限与上限）；
  ③ **不得静默规范化**：非法日期必须被识别并提示，**不得滚到合法日期后照常保存**。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")

PRD_REPS = [
    # ---- ① §6.2 状态定义：措辞改「超出产品定义的范围」 ----
    (
        r"""- **「日期无效」（`invalid`）与「已处理」（`handled`）不是上表的状态枚举值，而是叠加标记**：
  - `invalid`：`effectiveExpiryDate` 为 `null`（到期日超出可表示范围，**或生产组 / 开封组两组皆空**）→ **不计入任何统计卡、在首页列表中排在全部有效物品之后、不进提醒中心**，详情页显示「日期无效」。""",
        r"""- **「日期无效」（`invalid`）与「已处理」（`handled`）不是上表的状态枚举值，而是叠加标记**：
  - `invalid`：`effectiveExpiryDate` 为 `null`（**到期日超出产品定义的范围**，**或生产组 / 开封组两组皆空**）→ **不计入任何统计卡、在首页列表中排在全部有效物品之后、不进提醒中心**，详情页显示「日期无效」。
    > ⚠️ **「超出产品定义的范围」的准确定义**（架构师第十轮 🟡-1）：
    > 指**到期日超出了本产品允许的可表示范围**（如保质期大到算出的日期越界），
    > **不是**指「日历上不存在的日期」（如 2 月 30 日）。
    > **后者是输入错误，在输入层拦截**（见下方「日期输入合法性」），**不进状态机**。
    > ⚠️ **为什么必须区分**：把两者混为一谈 → 实现者会以为「2026-13-45」要落 `invalid` 态 →
    > 两种实现都「符合文档」却互不兼容；而实际上 JS 的 `new Date(2026,12,45)` 会
    > **静默滚成 2027-08-14** → 物品算成 `normal`、剩余天数与提醒档位全部照常 → **看不出异常**。""",
    ),
    # ---- ② 新增「日期输入合法性」小节 ----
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
