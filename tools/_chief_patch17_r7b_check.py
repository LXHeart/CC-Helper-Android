# -*- coding: utf-8 -*-
"""
第五批落地 · 自检补漏（修正上一版写反的判据）

上一版（patch15）新增的断言「迁移：半组四种组合都整组清空，结果逐条满足 §7.1 组约束」
把「两组皆空」判成非法 —— 这正是 PRD §5.7 与 §7.1 自相矛盾的地方（详见 _chief_patch16_r7b_prd.py 抬头）。
本次按裁决改写：

  - DoD 22 断言：导入侧判据从「至少一组完整」改成「**不得有半组**」
    （只填开封组合法；迁移产生的「两组皆空」惰性记录也合法 —— 否则自己的备份会被自己拒绝）
  - 半组迁移断言改写为正确判据：【DoD 45】
    ① 不残留半组 ② 不删物品 ③ 两组皆空 → invalid 态（不计卡 / 不进提醒中心 / 详情页「日期无效」）
  - DoD 对账从 1–44 扩到 **1–45**
"""
import io, sys

P = "tools/selfcheck.js"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 1. DoD 22 断言：判据改成「不得有半组」
# ------------------------------------------------------------------
rep(
    """  // 用 §7.1 的判据自检：组完整 ⇔ prod 非空且 shelfVal 为正整数 / openDate 非空且 openVal 为正整数
  const bad = obj.items.filter(it => {
    const shelfOK = it.prod !== "" && it.prod != null && Number.isInteger(Number(it.shelfVal)) && Number(it.shelfVal) > 0;
    const openOK  = it.openDate !== "" && it.openDate != null && Number.isInteger(Number(it.openVal)) && Number(it.openVal) > 0;
    return !(shelfOK || openOK);
  });
  assert(bad.length === 0, "导出产物有 " + bad.length + " 条不满足 §7.1 组约束");""",
    """  // §7.1 导入侧判据 = **禁止半组**（不是「至少一组完整」）：
  // 半组 = 语义歧义（有日期无期限 / 有期限无日期），必须拒绝；
  // 「两组皆空」= 惰性记录（迁移产生），合法 —— 否则自己的备份会被自己的导入校验拒绝（自伤）。
  const bad = obj.items.filter(it => {
    const shelfHalf = (String(it.prod || "") !== "") !== (Number.isInteger(Number(it.shelfVal)) && Number(it.shelfVal) > 0);
    const openHalf  = (String(it.openDate || "") !== "") !== (Number.isInteger(Number(it.openVal)) && Number(it.openVal) > 0);
    return shelfHalf || openHalf;
  });
  assert(bad.length === 0, "导出产物有 " + bad.length + " 条半组（§7.1 组约束）");""",
)

# ------------------------------------------------------------------
# 2. 半组迁移断言：改写为正确判据
# ------------------------------------------------------------------
rep(
    """check("迁移：半组四种组合都整组清空，结果逐条满足 §7.1 组约束【DoD 27】", () => {""",
    """check("迁移：半组四种组合都整组清空、不残留半组；两组皆空落 invalid 态且不删物品【DoD 45】", () => {""",
)

rep(
    """  const db = g.migrate(JSON.parse(JSON.stringify(old)));
  const bad = db.items.filter(it => {
    const shelfOK = it.prod !== "" && Number(it.shelfVal) > 0;
    const openOK = it.openDate !== "" && Number(it.openVal) > 0;
    return !(shelfOK || openOK);
  });
  assert(bad.length === 0, "迁移后仍存在非法半组：" + bad.map(x => x.name).join(","));
});""",
    """  const db = g.migrate(JSON.parse(JSON.stringify(old)));
  // 判据一：每组要么「完整」、要么「整组为空」，绝不能残留半组
  const half = db.items.filter(it => {
    const shelfHalf = (String(it.prod || "") !== "") !== (Number(it.shelfVal) > 0);
    const openHalf  = (String(it.openDate || "") !== "") !== (Number(it.openVal) > 0);
    return shelfHalf || openHalf;
  });
  assert(half.length === 0, "迁移后仍残留半组：" + half.map(x => x.name).join(","));
  // 判据二：迁移不得删物品（保留名称与分类，避免静默丢用户数据）
  assert(db.items.length === 4, "迁移不得删除物品（期望 4 件），实际 " + db.items.length);
  // 判据三：清空后「两组皆空」的物品落 invalid 态 —— 不计入任何统计卡、不进提醒中心、详情页显示「日期无效」
  const backupItems = g.DB.items;
  g.DB.items = db.items;
  const stats = g.statCount("all","expired") + g.statCount("all","expiring") + g.statCount("all","normal");
  assert(stats === 0, "两组皆空的物品不得计入任何统计卡，实际 " + stats);
  assert(g.unreadAlerts().length === 0, "两组皆空的物品不得进提醒中心");
  g.UI.detailId = "h1"; g.renderDetail("h1");
  assert(viewport.innerHTML.includes("日期无效"), "详情页应显示「日期无效」");
  g.UI.page = "home"; g.UI.detailId = null;
  g.DB.items = backupItems;
});""",
)

# ------------------------------------------------------------------
# 3. DoD 对账扩到 1–45
# ------------------------------------------------------------------
rep(
    """check("DoD 1–44 逐条对账：除人工验收项外，每条都有对应断言标记", () => {""",
    """check("DoD 1–45 逐条对账：除人工验收项外，每条都有对应断言标记", () => {""",
)

rep(
    """  for (let n = 1; n <= 44; n++) if (MANUAL.indexOf(n) < 0) need.push(n);""",
    """  for (let n = 1; n <= 45; n++) if (MANUAL.indexOf(n) < 0) need.push(n);""",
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
print("✅ 自检（第五批补漏）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
