# -*- coding: utf-8 -*-
"""Chief 第四批：提醒关闭时的 alerted 语义收敛 + 提醒中心随开关 + §1.5 措辞 + README 同步。"""
import io, sys

def patch(path, repl):
    s = io.open(path, encoding="utf-8").read()
    bad = []
    for i, (old, new) in enumerate(repl, 1):
        n = s.count(old)
        if n != 1:
            bad.append("%s 替换 %d 命中 %d 次" % (path, i, n)); continue
        s = s.replace(old, new, 1)
    if bad:
        for b in bad: print("   - " + b)
        return s, False
    return s, True

P_PROTO = "prototype/index.html"
P_PRD = "docs/PRD.md"
P_README = "README.md"

proto, ok1 = patch(P_PROTO, [
    ("""  if (!DB.notify) return fresh;            // 提醒关闭时不再生成任何提醒记录""",
     """  // 提醒关闭时：照常记录 alerted（保证重新开启后**不补发历史提醒**），但不产生任何提示"""),
    ("""    if (fire) fresh.push(d);                // 其余越过的档位静默置位，不补发""",
     """    if (fire && DB.notify) fresh.push(d);   // 其余越过的档位静默置位，不补发；提醒关闭时不弹提示"""),
    ("""  const list = DB.items.map(decorate)
    .filter(i => !!alertBucket(i.days, DB.threshold))
    .sort((a,b)=>a.days-b.days);""",
     """  const list = (DB.notify ? DB.items.map(decorate) : [])
    .filter(i => !!alertBucket(i.days, DB.threshold))
    .sort((a,b)=>a.days-b.days);"""),
])

prd, ok2 = patch(P_PRD, [
    ("""分子=点击铃铛进入提醒中心的会话数；分母=存在未读提醒的会话数；**需新增 `alert_center_open` 事件**""",
     """分子=点击铃铛进入提醒中心的会话数；分母=存在未读提醒的会话数；由 §12 的 `alert_center_open` 事件支撑"""),
])

check, ok3 = patch("tools/selfcheck.js", [
    ("""check("提醒总开关关闭 → 不生成提醒记录且角标归零", () => {""",
     """check("提醒总开关关闭 → 不弹提示、角标归零，但 alerted 照常记录（重开不补发）", () => {"""),
    ("""  assert(g.scanAlerts().length === 0, "关闭提醒后不应触发");
  assert(g.unreadAlerts().length === 0, "关闭提醒后角标应为 0");
  assert(!(g.DB.items[0].alerted || ""), "关闭提醒后不应写入提醒记录");
  g.DB.notify = true;
});""",
     """  assert(g.scanAlerts().length === 0, "关闭提醒后不应弹出提示");
  assert(g.unreadAlerts().length === 0, "关闭提醒后角标应为 0");
  assert(g.hasBit(g.DB.items[0].alerted, "0"), "关闭期间 alerted 应照常记录，避免重开后补发历史提醒");
  g.DB.notify = true;
  assert(g.scanAlerts().length === 0, "重新开启后不应补发历史提醒");
});"""),
])

readme, ok4 = patch(P_README, [
    ("    └── selfcheck.js        # 自动化自检脚本（72 项断言）",
     "    └── selfcheck.js        # 自动化自检脚本（81 项断言）"),
    ("输出 72 项断言结果。",
     "输出 81 项断言结果。"),
])

if not (ok1 and ok2 and ok3 and ok4):
    print("❌ 有替换未命中，未写入")
    sys.exit(1)

io.open(P_PROTO, "w", encoding="utf-8").write(proto)
io.open(P_PRD, "w", encoding="utf-8").write(prd)
io.open("tools/selfcheck.js", "w", encoding="utf-8").write(check)
io.open(P_README, "w", encoding="utf-8").write(readme)
print("✅ 第四批已应用：原型 3 + PRD 1 + 自检 2 + README 2")
