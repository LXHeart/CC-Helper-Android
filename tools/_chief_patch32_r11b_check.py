# -*- coding: utf-8 -*-
"""
第九批补漏 · 自检（修上一版引入的 3 处回归）

  ① 新增的 DoD 1 断言把 `g.DB.items` 覆盖成 3 件后又置空 → **销毁了种子数据**，
     导致后面 4 条断言（物品卡 / 到期日 / 分类筛选 / items 未持久化）连锁失败。
     修法：进出自检前先备份、退出时还原。
  ② DoD 17 的 A 定义用了 `x.status` —— 但 `g.DB.items` 里是**未装饰的原始物品**，
     `status` 是 `decorate()` 才算出来的派生字段 → 永远 undefined → A 恒为 0。
     修法：用 `g.decorate(x).status`。
  ③ DoD 25 的详情大数字渲染的是「**天前到期**」（列表卡才是「天前」），
     正则写成了 `>(\\d+)<small>天前<\\/small>` → 匹配不到。
     修法：详情用 `天前到期`，列表用 `天前`，分别取数后互比。
"""
import io, sys

P = "tools/selfcheck.js"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# ① DoD 1 断言：备份 / 还原状态
# ------------------------------------------------------------------
rep(
    """  g.DB.items = [
    { id:"s1", name:"过期件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -12)), shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() },
    { id:"s2", name:"临期件", cat:"c_med",  prod:g.toISO(g.addDays(g.today(), 3)),   shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() },
    { id:"s3", name:"充足件", cat:"c_cos",  prod:g.toISO(g.addDays(g.today(), 60)),  shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }
  ];""",
    """  // ⚠️ 进出自检前必须备份并还原 —— 覆盖 g.DB.items 会**销毁种子数据**，让后面几十条断言连锁失败
  const backupItems = g.DB.items;
  g.DB.items = [
    { id:"s1", name:"过期件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -12)), shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() },
    { id:"s2", name:"临期件", cat:"c_med",  prod:g.toISO(g.addDays(g.today(), 3)),   shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() },
    { id:"s3", name:"充足件", cat:"c_cos",  prod:g.toISO(g.addDays(g.today(), 60)),  shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }
  ];""",
)

rep(
    """  g.UI.catFilter = "all"; g.DB.items = [];
});""",
    """  g.UI.catFilter = "all"; g.DB.items = backupItems;   // 还原种子数据
});""",
)

# ------------------------------------------------------------------
# ② DoD 17：A 用 decorate() 的派生 status
# ------------------------------------------------------------------
rep(
    """  const A = g.DB.items.filter(x => x.ackAt && !x.handledAt
                   && (x.status === "expired" || x.status === "expiring")).length;""",
    """  // ⚠️ `g.DB.items` 里是**未装饰的原始物品**，`status` 是 decorate() 才算出来的派生字段 ——
  // 直接读 x.status 永远是 undefined → A 恒为 0（这正是假红的一种形态）
  const A = g.DB.items.filter(x => {
    if (!x.ackAt || x.handledAt) return false;
    const st = g.decorate(x).status;
    return st === "expired" || st === "expiring";
  }).length;""",
)

# ------------------------------------------------------------------
# ③ DoD 25：详情大数字是「天前到期」
# ------------------------------------------------------------------
rep(
    """  const bigNum = numOf(html, />(\\d+)<small>天前<\\/small>/);
  assert(bigNum !== null, "详情页大数字应渲染出「N天前」");""",
    """  const bigNum = numOf(html, />(\\d+)<small>天前到期<\\/small>/);   // 详情大数字是「天前到期」，列表卡才是「天前」
  assert(bigNum !== null, "详情页大数字应渲染出「N天前到期」");""",
)

missing = []
for old, new in REPS:
    c = s.count(old)
    if c != 1:
        missing.append("x%d :: %s" % (c, old[:78].replace("\n", "\\n")))
    else:
        s = s.replace(old, new, 1)

if missing:
    print("❌ 未命中 %d 项，未写盘：" % len(missing))
    for m in missing:
        print("   - " + m)
    sys.exit(1)

io.open(P, "w", encoding="utf-8").write(s)
print("✅ 自检（第九批补漏）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
