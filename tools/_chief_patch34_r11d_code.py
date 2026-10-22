# -*- coding: utf-8 -*-
"""
第九批补漏 ③ · 原型：修正 §7.1 半组判定

我上一版用「日期有无 XOR 组是否完整」判断半组，结果漏掉了一种情况：
**有期限、无日期**（`prod:"" , shelfVal:10`）——
  日期存在？否（false）  XOR  组完整？否（false）  → false → 判成「不是半组」✗
它明明是半组（有期限无日期 = 语义歧义）。

新定义：**一组是半组 ⟺ 它不完整，且它的两个字段里至少有一个携带信息**。
  · `{prod:"2026-01-01", shelfVal:1.5}` → 不完整（1.5 非正整数）但有日期 → 半组 ✓
  · `{prod:"", shelfVal:10}`            → 不完整但有期限 → 半组 ✓
  · `{prod:"2026-01-01", shelfVal:""}`  → 不完整但有日期 → 半组 ✓
  · `{prod:"", shelfVal:""}`            → 两字段皆空 → **不是半组**（惰性记录，合法）✓
"""
import io, sys

P = "prototype/index.html"
s = io.open(P, encoding="utf-8").read()
orig = s.count("\n") + 1
REPS = []

REPS.append((
    """/** 半组 = 语义歧义（有日期无期限 / 有期限无日期），必须拒绝 */
function isHalfGroup(it){
  const shelfHalf = (String(it.prod || "") !== "") !== groupComplete(it.prod, it.shelfVal);
  const openHalf  = (String(it.openDate || "") !== "") !== groupComplete(it.openDate, it.openVal);
  return shelfHalf || openHalf;
}""",
    """/**
 * 半组 = 语义歧义（有日期无期限 / 有期限无日期），必须拒绝。
 * ⚠️ 判据不是「日期有无 XOR 组是否完整」—— 那样会漏掉「有期限无日期」（两边都是 false，异或为 false）。
 * 正确判据：**一组是半组 ⟺ 它不完整，且它的两个字段里至少有一个携带信息**。
 *   {prod:"2026-01-01", shelfVal:1.5} → 不完整（1.5 非正整数）但有日期 → 半组 ✓
 *   {prod:"", shelfVal:10}           → 不完整但有期限        → 半组 ✓
 *   {prod:"", shelfVal:""}           → 两字段皆空            → **不是半组**（惰性记录，合法）✓
 */
function groupHasValue(val){
  if (val === "" || val === null || val === undefined) return false;
  const n = Number(val);
  return Number.isFinite(n) && n > 0;
}
function isHalfGroup(it){
  const shelfHasDate = String(it.prod || "") !== "";
  const shelfHasVal  = groupHasValue(it.shelfVal);
  const shelfHalf = !groupComplete(it.prod, it.shelfVal) && (shelfHasDate || shelfHasVal);
  const openHasDate = String(it.openDate || "") !== "";
  const openHasVal  = groupHasValue(it.openVal);
  const openHalf = !groupComplete(it.openDate, it.openVal) && (openHasDate || openHasVal);
  return shelfHalf || openHalf;
}""",
))

REPS.append((
    """    groupComplete, isHalfGroup,""",
    """    groupComplete, isHalfGroup, groupHasValue,""",
))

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
print("✅ 原型 已更新：%d 处精确替换（行数 %d → %d）" % (len(REPS), orig, s.count("\n") + 1))
