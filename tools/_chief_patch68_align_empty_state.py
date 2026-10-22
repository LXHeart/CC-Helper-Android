# -*- coding: utf-8 -*-
"""第二十八批：空态第 ② 种的文案收窄 —— 规格 / PRD / 断言 **同批** 落地。

【背景】
  patch66 改了 DoD 55（改成「你删掉 N 件物品了」），patch67 改了原型
  （进一步收窄为**不显示历史累计 N** → 「你删掉物品了」）。
  于是自检 DoD 55 断言红了 —— 这正是「规则改了断言没同批改」在起作用（红得对）。
  本批把三处一次性对齐。

【为什么彻底去掉 N（不只是改措辞）】
  用户之声第十轮 🟠B：`everAdded` 是**只增不减的历史累计**。
  用户改名、重录、删了又加 → N 都会虚高 → 「你删掉了 23 件」与用户记忆不符 →
  用户的反应不是「哦是这样」，而是「**我什么时候删了 23 件**」→ **怀疑数据错乱** ——
  恰好是这个分叉想消除的困惑。
  而这个数字在纯本地产品里**不告诉用户任何能行动的事** → 只增加疑虑。
  → 用户可见文案不带 N；N 只留在埋点（`item_delete` / `data_clear`）。
  ⚠️ 「已处理掉 N 件」**保留** N —— 那个 N 是 `handledCount`（**当前仍处于已处理状态的件数**），
     它随用户操作实时变化、用户能对得上账 → 不存在「无从核对」的问题。
     → **两个 N 的语义不同，不能一刀切。**

【断言怎么改才算「可证伪」】
  ① 断言「不显示『台账空了』」 —— 这是回归防线（防止有人把内部术语加回来）；
  ② 断言「不显示任何『你删掉了 N 件物品』式数字」 —— 这条必须写成**模式匹配**而不是查某个字面量，
     否则把 3 改成 23 就能绕过（与 DoD 54 同型的坑）；
  ③ 断言「仍显示『还没有物品』/『你已经处理掉』的分叉」 —— 防止把分叉改成单一文案。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

PRD_REPS = [
    # ---- ① §1.7 空态说明 ----
    (
        r"""  - 「**台账空了**」= 用户**手动删光**了所有物品（最常见的一种，v1.0 无「标记已用完」）→ 引导「你删掉了 N 件物品，要不要记点新的？」。""",
        r"""  - 「**你删掉物品了**」= 用户**手动删光**了所有物品（最常见的一种，v1.0 无「标记已用完」）→ 引导「要不要记点新的？」。
    > ⚠️ **用户可见文案不带件数**（用户之声第十轮 🟠B）：`everAdded` 是**只增不减的历史累计**，
    > 用户改名重录都会让它虚高 → 数字与用户记忆不符 → 用户会怀疑数据错乱。
    > 数字只留在埋点（`item_delete` / `data_clear`）。而「已处理掉 N 件」的 N 是 `handledCount`
    > （**当前仍处于已处理状态的件数**），随操作实时变化、用户对得上账 → **保留**。""",
    ),
    # ---- ② §5.1 空态分叉表 ----
    (
        r"""  | 台账为空、**曾录入过但被删光**（`handledCount === 0` 且 `everAdded > 0`） | 「台账空了」 | 「你删掉了 N 件物品」/「要不要记点新的？」 |""",
        r"""  | 台账为空、**曾录入过但被删光**（`handledCount === 0` 且 `everAdded > 0`） | 「你删掉物品了」 | 「要不要记点新的？」/「记下家里东西的到期日，之后自动帮你倒计时」（**不带件数**，见 §1.7 注） |""",
    ),
]

SELF_REPS = [
    # ---- ③ 自检 DoD 55 断言：改「台账空了」→「你删掉物品了」，并加模式匹配 ----
    (
        r"""  assert(sec516.indexOf("台账空了") >= 0, "§5.1 必须写明第二种空态文案");""",
        r"""  assert(sec516.indexOf("你删掉物品了") >= 0, "§5.1 必须写明第二种空态文案");
  // ⚠️ **「台账」是内部术语**（ledger）→ 用户可见文案不得出现它（交互师第十轮 🟡-1）
  assert(sec516.indexOf("台账空了") < 0, "§5.1 不得再用「台账空了」作第二种空态文案（内部术语）");""",
    ),
    (
        r"""  assert(visibleHTML().indexOf("台账空了") < 0, "从未有过物品时不应显示「台账空了」");""",
        r"""  assert(visibleHTML().indexOf("台账空了") < 0, "从未有过物品时不应显示「台账空了」");
  assert(visibleHTML().indexOf("你删掉物品了") < 0, "从未有过物品时不应显示「你删掉物品了」");""",
    ),
    (
        r"""  // ② 曾录入过、但被删光 -> 「台账空了 / 你删掉了 N 件物品」
  g.DB.items = [];
  g.everAdded = 3;
  g.renderHome();
  assert(visibleHTML().indexOf("台账空了") >= 0, "曾录入过但删光时应显示「台账空了」");
  assert(visibleHTML().indexOf("你删掉了 3 件物品") >= 0, "应显示「你删掉了 3 件物品」");
  assert(visibleHTML().indexOf("还没有物品") < 0, "曾录入过但删光时不应显示「还没有物品」");
  assert(visibleHTML().indexOf("你已经处理掉") < 0, "曾录入过但删光时不应显示「你已经处理掉」");
  resetEmptyLedger();""",
        r"""  // ② 曾录入过、但被删光 -> 「你删掉物品了」（**不带件数**，见 DoD 55 注）
  g.DB.items = [];
  g.everAdded = 3;
  g.renderHome();
  assert(visibleHTML().indexOf("你删掉物品了") >= 0, "曾录入过但删光时应显示「你删掉物品了」");
  // ⚠️ **不得显示历史累计的件数**（用户之声第十轮 🟠B）：`everAdded` 只增不减，用户无从核对。
  //   判据写成**模式匹配**（`你删掉了\s*\d+\s*件`），否则把 3 改成 23 就能绕过（DoD 54 同型坑）。
  assert(!/你删掉了\s*\d+\s*件/.test(visibleHTML()),
         "第二种空态**不得显示历史累计的件数**（everAdded 只增不减，用户无从核对）");
  assert(visibleHTML().indexOf("还没有物品") < 0, "曾录入过但删光时不应显示「还没有物品」");
  assert(visibleHTML().indexOf("你已经处理掉") < 0, "曾录入过但删光时不应显示「你已经处理掉」");
  resetEmptyLedger();""",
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
    apply(SELF, SELF_REPS, "SELF")
