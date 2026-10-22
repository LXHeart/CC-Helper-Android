# -*- coding: utf-8 -*-
"""
第九批补漏 ② · 变异检查器 + 自检

变异检查器首跑就抓出 3 条漏网：

  M9  连续录入建议改回全局最近一次 → **变异本身没打准**（我只是多写了一条记录，
      代码仍然按分类取，什么都没坏）→ 改成真的把 `lastShelfOf(f.cat)` 换成 `lastShelfOf(DB.lastCategory)`
  M10 半组判定放宽（非整数也当完整组）→ **真漏网**：没有任何断言验「shelfVal 必须是正整数」
      → 新增断言（DoD 22）
  M11 角标不再等于提醒中心条目数 → **变异本身没打准**（加了个空操作）→ 改成真的把角标 +1
"""
import io, sys

# ==================================================================
# 1. 自检：补 §7.1「正整数」断言（M10 漏网）
# ==================================================================
P1 = "tools/selfcheck.js"
s = io.open(P1, encoding="utf-8").read()
orig1 = s.count("\n") + 1
REPS = []

REPS.append((
    """check("导出产物可被原样读回：物品数与到期日不变，且通过 §7.1 组约束【DoD 22】", () => {""",
    """check("§7.1 组判据唯一且正确：正整数才算完整的一组，半组才判非法【DoD 22】", () => {
  // 变异 M10 漏网：此前没有任何断言验「shelfVal 必须是**正整数**」——
  // 把 groupComplete 放宽成「> 0 即可」，自检照样全绿。
  // 判据只存在一份（原型导出的 g.isHalfGroup），这里验的是**判据本身**。
  assert(g.isHalfGroup({ prod:"2026-01-01", shelfVal:1.5 }) === true, "非整数保质期（1.5）不得算完整的一组");
  assert(g.isHalfGroup({ prod:"2026-01-01", shelfVal:10 }) === false, "正整数保质期应算完整的一组");
  assert(g.isHalfGroup({ prod:"", shelfVal:10 }) === true, "有期限无日期 = 半组");
  assert(g.isHalfGroup({ prod:"2026-01-01", shelfVal:"" }) === true, "有日期无期限 = 半组");
  assert(g.isHalfGroup({ prod:"", shelfVal:"" }) === false, "两组皆空**不是**半组（是惰性记录，合法）");
  assert(g.isHalfGroup({ openDate:"2026-01-01", openVal:6 }) === false, "只填开封组 = 完整");
  assert(g.isHalfGroup({ openDate:"2026-01-01", openVal:1.5 }) === true, "非整数开封后期限不得算完整");
});

check("导出产物可被原样读回：物品数与到期日不变，且通过 §7.1 组约束【DoD 22】", () => {""",
))

missing = []
for old, new in REPS:
    c = s.count(old)
    if c != 1:
        missing.append("x%d :: %s" % (c, old[:78].replace("\n", "\\n")))
    else:
        s = s.replace(old, new, 1)

if missing:
    print("❌ 自检 未命中 %d 项，未写盘：" % len(missing))
    for m in missing:
        print("   - " + m)
    sys.exit(1)

io.open(P1, "w", encoding="utf-8").write(s)
print("✅ 自检 已更新：%d 处精确替换（行数 %d → %d）" % (len(REPS), orig1, s.count("\n") + 1))

# ==================================================================
# 2. 变异检查器：修正 M9 / M11 的变异（原来没真改坏东西）
# ==================================================================
P2 = "tools/mutation-check.js"
m = io.open(P2, encoding="utf-8").read()
orig2 = m.count("\n") + 1
MREPS = []

MREPS.append((
    """    id: "M9",
    desc: "连续录入建议改回全局最近一次（跨分类给错建议，DoD 49）",
    file: "prototype/index.html",
    from: "DB.lastShelfByCat[payload.cat] = { v: sv, u: payload.shelfUnit, name: payload.name, at: Date.now() };",
    to:   "DB.lastShelfByCat[payload.cat] = { v: sv, u: payload.shelfUnit, name: payload.name, at: Date.now() };\\n      DB.lastShelfByCat[\\"__all__\\"] = { v: sv, u: payload.shelfUnit, name: payload.name, at: Date.now() };"
  },""",
    """    id: "M9",
    desc: "连续录入建议改回「全局最近一次」（跨分类给错建议，DoD 49）",
    file: "prototype/index.html",
    from: "const ls = lastShelfOf(f.cat);",
    to:   "const ls = lastShelfOf(DB.lastCategory);"   // 不再按当前分类取
  },""",
))

MREPS.append((
    """    id: "M11",
    desc: "首页角标不再等于提醒中心条目数（DoD 17 恒等式）",
    file: "prototype/index.html",
    from: "function unreadAlerts(){\\n  if (!DB.notify) return [];",
    to:   "function unreadAlerts(){\\n  if (!DB.notify) return [];\\n  if (DB.items.length) DB.items[0].__mutated = true;   // MUT"
  }""",
    """    id: "M11",
    desc: "首页角标不再等于提醒中心条目数（DoD 17 恒等式）",
    file: "prototype/index.html",
    from: '${un>99?"99+":un}',
    to:   '${un>99?"99+":un+1}'   // 角标 +1 → 与提醒中心条目数不再恒等
  }""",
))

missing2 = []
for old, new in MREPS:
    c = m.count(old)
    if c != 1:
        missing2.append("x%d :: %s" % (c, old[:78].replace("\n", "\\n")))
    else:
        m = m.replace(old, new, 1)

if missing2:
    print("❌ 变异检查器 未命中 %d 项，未写盘：" % len(missing2))
    for x in missing2:
        print("   - " + x)
    sys.exit(1)

io.open(P2, "w", encoding="utf-8").write(m)
print("✅ 变异检查器 已更新：%d 处精确替换（行数 %d → %d）" % (len(MREPS), orig2, m.count("\n") + 1))
