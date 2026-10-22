# -*- coding: utf-8 -*-
"""
第九批落地 · 原型（第七轮测试官报告 · 变异测试）

**§7.1「半组」判定原来有三份互不相同的写法**（原型 migrate / 自检 DoD 22 / 自检 DoD 45），
判据一不一致就会「原型没错、断言变红」：

  | 位置 | 原判据 | 差异 |
  | --- | --- | --- |
  | prototype migrate | `it.prod && Number(it.shelfVal) > 0` | 接受 `1.5`（非整数） |
  | selfcheck DoD 22 | `Number.isInteger(...) && > 0` | 拒绝 `1.5` |
  | selfcheck DoD 45 | `Number(...) > 0` | 接受 `1.5` |

裁决：**§7.1 写的是「正整数」**（表单也校验整数），所以 `1.5` **不是**完整的一组。
→ 判据收敛成原型里的**单一函数** `groupComplete` / `isHalfGroup`，并从 `__APP__` 导出，
  自检的 DoD 22 / DoD 45 直接调它 —— **规则只存在一份**。
"""
import io, sys

P = "prototype/index.html"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 1. 单一判据函数
# ------------------------------------------------------------------
rep(
    """function migrate(db){""",
    """/**
 * §7.1 组判据 —— **唯一一份**（原型 / 迁移 / 自检都调它）。
 * ⚠️ 此前有三份互不相同的写法（migrate 一份、自检 DoD 22 一份、DoD 45 一份），
 * 判据一不一致就会出现「原型没错、断言变红」。规则只应该存在一份。
 */
function groupComplete(dateStr, val){
  if (!dateStr) return false;
  const n = Number(val);
  return Number.isFinite(n) && Number.isInteger(n) && n > 0;   // §7.1：正整数
}
/** 半组 = 语义歧义（有日期无期限 / 有期限无日期），必须拒绝 */
function isHalfGroup(it){
  const shelfHalf = (String(it.prod || "") !== "") !== groupComplete(it.prod, it.shelfVal);
  const openHalf  = (String(it.openDate || "") !== "") !== groupComplete(it.openDate, it.openVal);
  return shelfHalf || openHalf;
}
function migrate(db){""",
)

# ------------------------------------------------------------------
# 2. migrate 改用 groupComplete
# ------------------------------------------------------------------
rep(
    """      if (!(it.prod && Number(it.shelfVal) > 0)){ it.prod = ""; it.shelfVal = ""; }
      if (!(it.openDate && Number(it.openVal) > 0)){ it.openDate = ""; it.openVal = ""; }""",
    """      if (!groupComplete(it.prod, it.shelfVal)){ it.prod = ""; it.shelfVal = ""; }
      if (!groupComplete(it.openDate, it.openVal)){ it.openDate = ""; it.openVal = ""; }""",
)

# ------------------------------------------------------------------
# 3. 导出
# ------------------------------------------------------------------
rep(
    """    alertBucket, hasBit, addBit, reachedBuckets, scanAlerts, scanFinals, inDND, loadDemo, applySeedDemo,""",
    """    alertBucket, hasBit, addBit, reachedBuckets, scanAlerts, scanFinals, inDND, loadDemo, applySeedDemo,
    groupComplete, isHalfGroup,""",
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
print("✅ 原型（第九批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
