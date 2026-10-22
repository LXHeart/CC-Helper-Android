# -*- coding: utf-8 -*-
"""
第五批落地 · 原型（第七轮架构师报告）

  🔴-1 连续录入模式实现（规格 + 实现同批落地；DoD 41 见自检补丁）
  🔴-5 track() 的 item_count 剔除 demo
  🟠-6 exportPayload 补 analytics（备份往返不丢用户的「关闭埋点」意图）
  🟠-7 migrate 半组改为**整组清空**（只清数值会留下非法半组）
  🟠-11 补 category_create / filter_clear 两个 track（规格有、原型从未上报）
  🟡-15 提醒中心空态文案指错方向（分区在下方）
"""
import io, sys

P = "prototype/index.html"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []

def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 🔴-5 item_count 剔除 demo
# ------------------------------------------------------------------
rep(
"""    item_count: DB ? DB.items.length : 0
  }, data || {});""",
"""    item_count: DB ? DB.items.filter(x => x.demo !== true).length : 0   // 剔除 demo（§1.5 北极星口径）
  }, data || {});"""
)

# ------------------------------------------------------------------
# 🟠-7 migrate：半组整组清空
# ------------------------------------------------------------------
rep(
"""      if (it.prod && !it.shelfVal) it.shelfVal = "";""",
"""      // 半组必须**整组清空**，不能只清数值 —— 否则仍是「有日期无期限」的非法半组，违反 §7.1 组约束
      if (!(it.prod && Number(it.shelfVal) > 0)){ it.prod = ""; it.shelfVal = ""; }
      if (!(it.openDate && Number(it.openVal) > 0)){ it.openDate = ""; it.openVal = ""; }"""
)

# ------------------------------------------------------------------
# 🟠-6 exportPayload 补 analytics
# ------------------------------------------------------------------
rep(
"""    threshold: DB.threshold, notify: DB.notify, dnd: DB.dnd,
    categories: DB.categories, items: DB.items""",
"""    threshold: DB.threshold, notify: DB.notify, dnd: DB.dnd,
    analytics: DB.analytics !== false,   // 必须导出：否则备份恢复会把用户的「关闭埋点」静默复位
    categories: DB.categories, items: DB.items"""
)

# ------------------------------------------------------------------
# 🔴-1 连续录入模式：DEFAULTS + 预填 + 保存分支 + 建议 + 出口 + 设置开关
# ------------------------------------------------------------------
rep(
"""const DEFAULTS = {
  schemaVersion: 2,
  threshold: 7,
  notify: true,
  dnd: false,
  analytics: true,""",
"""const DEFAULTS = {
  schemaVersion: 2,
  threshold: 7,
  notify: true,
  dnd: false,
  analytics: true,
  continuousMode: true,"""
)
rep(
"""function blankForm(){
  return { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
}""",
"""function blankForm(){
  return { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
}
/**
 * 连续录入模式的预填（PRD §3.1 / DoD 41）：
 * - **分类**可以预填（猜错代价小：不影响到期日计算）；
 * - **保质期不预填成真值**，只给「来源可见、可一键采用」的建议 —— 盲填进输入框的默认值用户分不清是系统猜的，
 *   会直接采纳，到期日算错比不录入更糟（§16.1 已裁决「不提供保质期默认值」）。
 */
function applyBatchDefaults(f){
  if (!f) return f;
  if (DB && DB.continuousMode === false) return f;
  if (!f.cat && DB && DB.lastCategory) f.cat = DB.lastCategory;
  if (DB && DB.lastShelfVal) f.lastShelfText = "上次用：" + fmtShelf(DB.lastShelfVal, DB.lastShelfUnit) + "（点击采用）";
  return f;
}"""
)
rep(
"""  if (page === "add" && !UI.editingId){ UI.form = blankForm(); UI.cal = {}; }""",
"""  if (page === "add" && !UI.editingId){ UI.form = applyBatchDefaults(blankForm()); UI.cal = {}; }"""
)
rep(
"""    if (p === "add"){ UI.editingId = null; UI.form = blankForm(); }""",
"""    if (p === "add"){ UI.editingId = null; UI.form = applyBatchDefaults(blankForm()); }"""
)

# doSave：连续录入分支
rep(
"""  UI.form = blankForm();
  UI.page = "home"; UI.catFilter = "all"; UI.statusFilter = "all";
  render();
  const d = decorate(DB.items[0]);
  track("add_success", { category: payload.cat, has_open_date: !!payload.openDate, shelf_unit: payload.shelfUnit, is_expiring: d.status !== "normal", editing: false });
  if (DB.items.length > 1000){
    toast("物品已达 " + DB.items.length + " 件，建议清理过期物品");
    return;
  }
  toast(d.days < 0 ? "已保存，该物品已过期" : (d.status !== "normal" ? "已保存，已加入提醒" : "已保存"));""",
"""  const d = decorate(DB.items[0]);
  track("add_success", { category: payload.cat, has_open_date: !!payload.openDate, shelf_unit: payload.shelfUnit, is_expiring: d.status !== "normal", editing: false });
  // 连续录入模式：保存后**不跳回首页**，停留在添加页预填下一件（PRD §3.1 / DoD 41）
  if (DB.continuousMode !== false){
    DB.lastCategory = payload.cat;
    if (hasShelfVal){ DB.lastShelfVal = sv; DB.lastShelfUnit = payload.shelfUnit; }
    save(DB);
    UI.form = applyBatchDefaults(blankForm());
    UI.page = "add";
    render();
    toast("已保存，继续录入下一件");
    return;
  }
  UI.form = blankForm();
  UI.page = "home"; UI.catFilter = "all"; UI.statusFilter = "all";
  render();
  if (DB.items.length > 1000){
    toast("物品已达 " + DB.items.length + " 件，建议清理过期物品");
    return;
  }
  toast(d.days < 0 ? "已保存，该物品已过期" : (d.status !== "normal" ? "已保存，已加入提醒" : "已保存"));"""
)

# 添加页：保质期来源可见的建议 + 「完成并返回首页」出口
rep(
"""      </div>
      ${f.errors.shelf ? `<div class="err show">${f.errors.shelf}</div>` : ""}`;""",
"""      </div>
      ${f.lastShelfText && !f.shelfVal ? `<button class="hintlink" data-act="use-last-shelf">${f.lastShelfText}</button>` : ""}
      ${f.errors.shelf ? `<div class="err show">${f.errors.shelf}</div>` : ""}`;"""
)
rep(
"""    <button class="btn-primary" data-act="save">${editing?"保存修改":"保存物品"}</button>`;""",
"""    <button class="btn-primary" data-act="save">${editing?"保存修改":"保存物品"}</button>
    ${(!editing && DB.continuousMode !== false) ? `<button class="btn-ghost" data-act="finish-batch">完成并返回首页</button>` : ""}`;"""
)

# 动作处理器
rep(
"""  if (act === "save"){ doSave(); return; }""",
"""  if (act === "use-last-shelf"){
    if (DB.lastShelfVal){ UI.form.shelfVal = String(DB.lastShelfVal); UI.form.shelfUnit = DB.lastShelfUnit || "m"; }
    UI.form.errors = {};
    render(); return;
  }
  if (act === "finish-batch"){
    UI.form = blankForm(); UI.page = "home"; UI.catFilter = "all"; UI.statusFilter = "all";
    render(); toast("已结束连续录入"); return;
  }
  if (act === "toggle-continuous"){
    DB.continuousMode = !(DB.continuousMode !== false); save(DB); render();
    toast(DB.continuousMode !== false ? "已开启连续录入模式" : "已关闭连续录入模式"); return;
  }
  if (act === "save"){ doSave(); return; }"""
)

# 设置页：连续录入模式开关
rep(
"""    <div class="sectitle">数据</div>
    <div class="setgroup">
      <div class="setrow"><div class="t"><div class="n">分类管理</div>""",
"""    <div class="sectitle">录入</div>
    <div class="setgroup">
      <div class="setrow"><div class="t"><div class="n">连续录入模式</div><div class="d">${DB.continuousMode!==false?"开启：保存后停留在添加页，直接录下一件":"关闭：保存后回到首页"}</div></div>
        <button class="switch ${DB.continuousMode!==false?"on":""}" data-act="toggle-continuous"><i></i></button></div>
    </div>
    <div class="sectitle">数据</div>
    <div class="setgroup">
      <div class="setrow"><div class="t"><div class="n">分类管理</div>"""
)

# CSS：hintlink / btn-ghost
rep(
""".item.muted{opacity:.55}""",
""".item.muted{opacity:.55}
.hintlink{display:block;background:transparent;border:none;padding:0 0 10px;font-family:inherit;font-size:12.5px;
  color:var(--primary-deep);cursor:pointer;text-align:left;text-decoration:underline}
.btn-ghost{display:block;width:calc(100% - 40px);margin:-14px 20px 26px;height:48px;border:none;background:transparent;
  color:var(--text-2);font-family:inherit;font-size:15px;font-weight:600;cursor:pointer}"""
)

# ------------------------------------------------------------------
# 🟠-11 补 category_create / filter_clear 两个 track
# ------------------------------------------------------------------
rep(
"""    DB.categories.push({ id, name:v, def:false, order: DB.categories.length+1 });
    save(DB);""",
"""    DB.categories.push({ id, name:v, def:false, order: DB.categories.length+1 });
    save(DB);
    track("category_create", { name_len: v.length });   // 只报长度不报名字（§12 上报白名单）"""
)
rep(
"""  if (act === "clear-filter"){ UI.catFilter = "all"; UI.statusFilter = "all"; render(); return; }""",
"""  if (act === "clear-filter"){
    const from = UI.statusFilter !== "all" ? UI.statusFilter : UI.catFilter;
    UI.catFilter = "all"; UI.statusFilter = "all";
    track("filter_clear", { from_filter: from });
    render(); return;
  }"""
)

# ------------------------------------------------------------------
# 🟡-15 空态文案指错方向
# ------------------------------------------------------------------
rep(
"""  else if (muted.length) emptyTip = `<p class="t2">${muted.length} 件物品已停止提醒，可在上方恢复</p>`;""",
"""  else if (muted.length) emptyTip = `<p class="t2">没有需要提醒的物品（${muted.length} 件已停止提醒，可在下方恢复）</p>`;"""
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
print("✅ 原型（第五批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
