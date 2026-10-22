# -*- coding: utf-8 -*-
"""
第七批落地 · 原型（第七轮交互师报告）

交互师报告基线 = 08:08:22 / PRD 1394 行（第五批落地后、第六批落地前），
结论已逐条对照**当前**原型复核，全部属实：

  🔴-1 **日历格子类名脱钩 → 整块日历样式是死代码**
       CSS 写 `.cal-cell`（226-234），HTML 输出 `cd-cell`（984/989）→ 命中 0 条规则。
       后果：未来日期不置灰、选中日无绿底、空白格不隐藏、日历格非 1:1 —— PRD §8.2「未来日期置灰」与 DoD 39 全部不成立。
       修法：CSS 改 `.cd-cell`（与 HTML 对齐），并补 `min-height:44px`。
  🔴-2 **统计卡「0 值」对比度只有 1.86–1.95:1**（`opacity:.45` 打在已混合的背景上）
       违反 PRD §11「正文对比度 ≥ 4.5:1」，且 §8.1「26 项组合全部达标」在这 3 项上是假的。
       修法：`opacity:1;color:var(--text-sub)`（#5E6E65 → 三种卡底 4.68/4.87/4.74，全部达标）。
  🔴-3 **`.seg button`/`.pill-cnt`/`.ackbtn` 三类热区实测 < 44px**
       「44×44 批量整改」只把 padding 加到 11px（≈38px），而 DoD 39 写的是「均 ≥ 44×44」。
       修法：三处统一 `min-height:44px` + flex 居中。
  🟠-4 提醒中心「已停止提醒」误用实心 `.tag`（与分类标签同形）→ 改 `.tagmark`（DoD 38）
  🟠-5 `.tagmark` 描边色 `--line-2 #E6ECE8` 在白底仅 1.20:1，虚线几乎看不见 → 改 #7E9A8C（3.05:1）
  🟠-6 物品名称 PRD 承诺 19px/最多 2 行，原型是 18px/`nowrap` 单行 → 改 19px + 两行截断
  🟠-7 `.appbar` 左键 44px / 右槽 40px → 标题整体右偏 2px → 右槽改 44px
  🟠-8 连续录入的保质期建议是**全局**上次值，跨分类会给错建议
       （先录牛奶 6 个月、再录药品，会建议 6 个月）→ 改为**按分类记忆** `lastShelfByCat`
"""
import io, sys

P = "prototype/index.html"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 🔴-1 日历格子类名脱钩
# ------------------------------------------------------------------
rep(
    """.cal-cell{
  aspect-ratio:1;border:none;background:transparent;font-family:inherit;font-size:13.5px;color:var(--text);
  border-radius:50%;cursor:pointer;display:flex;align-items:center;justify-content:center;
}
.cal-cell:hover{background:var(--tag-bg)}
.cal-cell.blank{visibility:hidden}
.cal-cell.dis{color:#CBD5CF;cursor:not-allowed}
.cal-cell.dis:hover{background:transparent}
.cal-cell.on{background:var(--primary);color:#fff;font-weight:700}""",
    """/* ⚠️ 类名必须与 HTML 输出一致（HTML 用 `cd-cell`）。
   此前这里写的是 `.cal-cell` → 与 HTML 的 `cd-cell` 脱钩，**整块日历样式是死代码**：
   未来日期不置灰、选中日无绿底、空白格不隐藏、格子非 1:1 —— PRD §8.2 与 DoD 39 全部不成立。
   自检新增断言：CSS 选择器与 HTML 类名必须对得上（只查「HTML 里有这个类名」会漏）。 */
.cd-cell{
  aspect-ratio:1;min-height:44px;border:none;background:transparent;font-family:inherit;font-size:13.5px;color:var(--text);
  border-radius:50%;cursor:pointer;display:flex;align-items:center;justify-content:center;
}
.cd-cell:hover{background:var(--tag-bg)}
.cd-cell.blank{visibility:hidden}
.cd-cell.dis{color:#CBD5CF;cursor:not-allowed}
.cd-cell.dis:hover{background:transparent}
.cd-cell.on{background:var(--primary);color:#fff;font-weight:700}""",
)

# ------------------------------------------------------------------
# 🔴-2 统计卡 0 值对比度
# ------------------------------------------------------------------
rep(
    """.stat .n.zero{opacity:.45}""",
    """/* ⚠️ 0 值数字**不要用 opacity 降透明** —— opacity 作用在「已与卡底混合」的元素上，
   4.7:1 会被打到 1.9:1（PRD §11 要求正文 ≥ 4.5:1）。改为中性灰换色：
   #5E6E65 在三种卡底上的对比度 = 4.68 / 4.87 / 4.74，全部达标。 */
.stat .n.zero{opacity:1;color:var(--text-sub)}""",
)

# ------------------------------------------------------------------
# 🔴-3 三类热区 min-height:44px
# ------------------------------------------------------------------
rep(
    """.ackbtn{margin-top:9px;padding:11px 14px;font-size:13px}""",
    """.ackbtn{margin-top:9px;padding:11px 14px;font-size:13px;min-height:44px;display:flex;align-items:center;justify-content:center}""",
)

rep(
    """.seg button{
  border:none;background:transparent;font-family:inherit;font-size:14px;color:var(--text-2);
  padding:11px 16px;border-radius:999px;cursor:pointer;transition:all .16s ease;
}""",
    """.seg button{
  border:none;background:transparent;font-family:inherit;font-size:14px;color:var(--text-2);
  padding:11px 16px;border-radius:999px;cursor:pointer;transition:all .16s ease;
  min-height:44px;display:flex;align-items:center;justify-content:center;
}""",
)

rep(
    """.pill-cnt{background:#fff;border:1px solid var(--line-2);border-radius:var(--r-pill);padding:11px 18px;font-size:13.5px;color:var(--text-2);font-family:inherit;cursor:pointer}""",
    """.pill-cnt{background:#fff;border:1px solid var(--line-2);border-radius:var(--r-pill);padding:11px 18px;font-size:13.5px;color:var(--text-2);font-family:inherit;cursor:pointer;min-height:44px;display:flex;align-items:center;justify-content:center}""",
)

# ------------------------------------------------------------------
# 🟠-4 提醒中心的「已停止提醒」改用 .tagmark（DoD 38）
# ------------------------------------------------------------------
rep(
    """          <div class="meta"><span class="tag">${escapeHTML(it.catName)}</span><span class="tag">已停止提醒</span></div>""",
    """          <div class="meta"><span class="tag">${escapeHTML(it.catName)}</span><span class="tagmark">已停止提醒</span></div>""",
)

# ------------------------------------------------------------------
# 🟠-5 .tagmark 描边色提对比度
# ------------------------------------------------------------------
rep(
    """.tagmark{background:transparent;border:1px dashed var(--line-2);color:var(--text-sub);font-size:12px;padding:3px 10px;border-radius:8px;font-weight:500;display:inline-block}""",
    """/* 描边色 #7E9A8C：白底对比度 3.05:1（图形元素 ≥ 3:1）——
   原用 --line-2 #E6ECE8 只有 1.20:1，虚线框几乎看不见，「形状差异」等于没有 */
.tagmark{background:transparent;border:1px dashed #7E9A8C;color:var(--text-sub);font-size:12px;padding:3px 10px;border-radius:8px;font-weight:500;display:inline-block}""",
)

# ------------------------------------------------------------------
# 🟠-6 物品名称 19px + 两行截断
# ------------------------------------------------------------------
rep(
    """.item .nm{font-size:18px;font-weight:700;margin:0 0 9px;letter-spacing:.01em;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}""",
    """/* PRD §5.1 F1.4：19px / 700 / **最多 2 行**，超出省略。
   原实现是 18px + `nowrap` 单行 → 30 字商品名必然被截成「云南白药膏复方云南白药…」，后半段永远看不到。 */
.item .nm{font-size:19px;font-weight:700;margin:0 0 9px;letter-spacing:.01em;line-height:1.35;
  display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;word-break:break-word}""",
)

# ------------------------------------------------------------------
# 🟠-7 appbar 右槽 40px → 44px（与左侧 iconbtn 等宽）
# ------------------------------------------------------------------
rep(
    """    ${opts.right || "<span style='width:40px'></span>"}""",
    """    ${opts.right || "<span style='width:44px'></span>"}""",
)

# ------------------------------------------------------------------
# 🟠-8 连续录入的保质期建议改为「按分类记忆」
# ------------------------------------------------------------------
rep(
    """function applyBatchDefaults(f){
  if (!f) return f;
  if (DB && DB.continuousMode === false) return f;
  if (!f.cat && DB && DB.lastCategory) f.cat = DB.lastCategory;
  if (DB && DB.lastShelfVal) f.lastShelfText = "上次用：" + fmtShelf(DB.lastShelfVal, DB.lastShelfUnit) + "（点击采用）";
  return f;
}""",
    """/**
 * 取「该分类上次用过的保质期」。
 * ⚠️ **必须按分类取**，不能取全局最近一次 —— 先录牛奶 6 个月、再录药品时，
 * 全局值会让「药品」拿到「6 个月」的建议，而「来源可见」只解决了「看得见来源」、
 * 没解决「来源对不对」（§16.1「不提供保质期默认值」这条防线会被绕开一半）。
 */
function lastShelfOf(catId){
  if (!DB || !catId) return null;
  const m = DB.lastShelfByCat;
  if (!m || !m[catId]) return null;
  const v = Number(m[catId].v);
  if (!Number.isFinite(v) || v <= 0) return null;
  return { v: v, u: m[catId].u || "m" };
}
function applyBatchDefaults(f){
  if (!f) return f;
  if (DB && DB.continuousMode === false) return f;
  if (!f.cat && DB && DB.lastCategory) f.cat = DB.lastCategory;
  const ls = lastShelfOf(f.cat);
  if (ls){
    const cn = (DB.categories.find(c => c.id === f.cat) || {}).name || "该分类";
    f.lastShelfText = "上次用（" + cn + "）：" + fmtShelf(ls.v, ls.u) + "（点击采用）";
  } else {
    f.lastShelfText = "";
  }
  return f;
}""",
)

rep(
    """  if (act === "use-last-shelf"){
    if (DB.lastShelfVal){ UI.form.shelfVal = String(DB.lastShelfVal); UI.form.shelfUnit = DB.lastShelfUnit || "m"; }
    UI.form.errors = {};
    render(); return;
  }""",
    """  if (act === "use-last-shelf"){
    const ls = lastShelfOf(UI.form.cat);   // 按**当前分类**取，不是全局值（DoD 49）
    if (ls){ UI.form.shelfVal = String(ls.v); UI.form.shelfUnit = ls.u; }
    UI.form.errors = {};
    render(); return;
  }""",
)

rep(
    """    DB.lastCategory = payload.cat;
    if (hasShelfVal){ DB.lastShelfVal = sv; DB.lastShelfUnit = payload.shelfUnit; }""",
    """    DB.lastCategory = payload.cat;
    if (hasShelfVal){
      DB.lastShelfByCat = DB.lastShelfByCat || {};
      DB.lastShelfByCat[payload.cat] = { v: sv, u: payload.shelfUnit };   // 按分类记住（DoD 49）
    }""",
)

rep(
    """  if (act === "pick-cat"){ UI.form.cat = t.dataset.id; UI.form.errors = {}; render(); return; }""",
    """  if (act === "pick-cat"){
    UI.form.cat = t.dataset.id; UI.form.errors = {};
    applyBatchDefaults(UI.form);   // 换分类后建议要跟着换（否则会显示别的分类的保质期）
    render(); return;
  }""",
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
print("✅ 原型（第七批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
