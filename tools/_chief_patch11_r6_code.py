# -*- coding: utf-8 -*-
"""
第三批落地 · C（第四批原型）：第六轮评审交互/技术意见
  1. reload() 测试缝（__APP__.DB 只有 getter → 无法断言「冷启动后界面长什么样」）
  2. 标记类信息与实体内容分层：.tagmark 虚线描边（示例 / 已停止提醒 / 已处理）
  3. 「已处理」只保留一个标记（右侧胶囊）+ 中性灰（归档 ≠ 安全，不用 --ok 绿）
  4. 首页「已停止提醒」物品数字弱化（.cd.muted），与角标不亮不矛盾
  5. 「已停止提醒」分区补回倒计时数字 + 状态胶囊（否则无法判断哪件更紧急）
  6. 首页默认折叠「已处理」（次级开关展开）
  7. 设置页隐私文案改准 + 新增「使用数据」开关（track() 尊重开关）
  8. 可点区域统一 ≥ 44×44（PRD §11）
"""
import io, sys

P = "prototype/index.html"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []

def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# CSS
# ------------------------------------------------------------------
rep(
""".iconbtn{
  width:40px;height:40px;border-radius:50%;border:none;background:rgba(255,255,255,.75);""",
""".iconbtn{
  width:44px;height:44px;border-radius:50%;border:none;background:rgba(255,255,255,.75);"""
)
rep(
""".bell{position:relative;width:40px;height:40px;""",
""".bell{position:relative;width:44px;height:44px;"""
)
rep(
""".cal-nav{
  width:30px;height:30px;border-radius:50%;border:none;background:#fff;color:var(--primary-deep);
  font-size:18px;line-height:1;cursor:pointer;font-family:inherit;box-shadow:0 1px 4px rgba(31,58,45,.08);
}""",
""".cal-nav{
  width:44px;height:44px;border-radius:50%;border:none;background:#fff;color:var(--primary-deep);
  font-size:20px;line-height:1;cursor:pointer;font-family:inherit;box-shadow:0 1px 4px rgba(31,58,45,.08);
}"""
)
rep(
""".seg button{
  border:none;background:transparent;font-family:inherit;font-size:14px;color:var(--text-2);
  padding:7px 16px;border-radius:999px;cursor:pointer;transition:all .16s ease;
}""",
""".seg button{
  border:none;background:transparent;font-family:inherit;font-size:14px;color:var(--text-2);
  padding:11px 16px;border-radius:999px;cursor:pointer;transition:all .16s ease;
}"""
)
rep(
""".emptytxt .go{
  display:inline-flex;align-items:center;gap:6px;height:40px;padding:0 20px;border-radius:var(--r-pill);""",
""".emptytxt .go{
  display:inline-flex;align-items:center;gap:6px;height:44px;padding:0 20px;border-radius:var(--r-pill);"""
)
rep(
""".textbtn{
  border:none;background:transparent;color:var(--primary-deep);font-size:16px;font-weight:600;
  cursor:pointer;padding:8px 4px;font-family:inherit;
}""",
""".textbtn{
  border:none;background:transparent;color:var(--primary-deep);font-size:16px;font-weight:600;
  cursor:pointer;padding:12px 8px;font-family:inherit;
}"""
)
rep(
""".switch{width:48px;height:28px;border-radius:999px;background:#DCE3DE;position:relative;cursor:pointer;border:none;flex:0 0 auto;transition:background .2s}""",
""".switch{width:48px;height:28px;border-radius:999px;background:#DCE3DE;position:relative;cursor:pointer;border:none;flex:0 0 auto;transition:background .2s}
/* 开关本体 28px 高 < 44px：用伪元素把热区撑到 44px（不改视觉尺寸） */
.switch::after{content:"";position:absolute;left:-8px;right:-8px;top:-8px;bottom:-8px}"""
)
rep(
""".pill-cnt{background:#fff;border:1px solid var(--line-2);border-radius:var(--r-pill);padding:7px 16px;font-size:13.5px;color:var(--text-2);font-family:inherit;cursor:pointer}""",
""".pill-cnt{background:#fff;border:1px solid var(--line-2);border-radius:var(--r-pill);padding:11px 18px;font-size:13.5px;color:var(--text-2);font-family:inherit;cursor:pointer}"""
)
rep(
""".ackbtn{margin-top:9px;padding:6px 14px;font-size:13px}""",
""".ackbtn{margin-top:9px;padding:11px 14px;font-size:13px}"""
)
rep(
""".tag{background:var(--label-bg);color:var(--label-fg);font-size:12px;padding:3px 10px;border-radius:8px;font-weight:500;display:inline-block}""",
""".tag{background:var(--label-bg);color:var(--label-fg);font-size:12px;padding:3px 10px;border-radius:8px;font-weight:500;display:inline-block}
/* 标记类信息（示例 / 已停止提醒 / 已处理）与「实体内容」（分类标签）语义相反 → 用虚线描边区分形状，
   不新增色值、不影响对比度达标（PRD §5.1 / §8.2） */
.tagmark{background:transparent;border:1px dashed var(--line-2);color:var(--text-sub);font-size:12px;padding:3px 10px;border-radius:8px;font-weight:500;display:inline-block}"""
)
rep(
""".item .cd.warn{color:var(--warn)}.item .cd.dg{color:var(--danger)}""",
""".item .cd.warn{color:var(--warn)}.item .cd.dg{color:var(--danger)}
.item .cd.muted{color:var(--text-sub)}"""
)
rep(
""".badge.dg{background:var(--danger-bg);color:var(--danger)}""",
""".badge.dg{background:var(--danger-bg);color:var(--danger)}
/* 「已处理」= 归档，不是「还新鲜/还安全」→ 中性灰，不复用 --ok 绿 */
.badge.handled{background:#F1F3F2;color:#5E6E65}"""
)

# ------------------------------------------------------------------
# cdHTML：支持弱化（已停止提醒的物品：角标不亮，数字也不该是绿的）
# ------------------------------------------------------------------
rep(
"""function cdHTML(d, st){
  if (d === null || d === undefined) return `<div class="cd dg num">无效</div>`;
  if (d < 0) return `<div class="cd ${cdClass(st)} num">${Math.abs(d)}<small>天前</small></div>`;
  if (d === 0) return `<div class="cd ${cdClass(st)} num">今天<small>到期</small></div>`;
  if (d >= 365){ const y = Math.floor(d/365), r = d % 365; return `<div class="cd ${cdClass(st)} num">${y}<small>年</small>${r?`<small>${r}天</small>`:""}</div>`; }
  return `<div class="cd ${cdClass(st)} num">${d}<small>天</small></div>`;
}""",
"""function cdHTML(d, st, muted){
  const mc = muted ? " muted" : "";
  if (d === null || d === undefined) return `<div class="cd dg num">无效</div>`;
  if (d < 0) return `<div class="cd ${cdClass(st)} num${mc}">${Math.abs(d)}<small>天前</small></div>`;
  if (d === 0) return `<div class="cd ${cdClass(st)} num${mc}">今天<small>到期</small></div>`;
  if (d >= 365){ const y = Math.floor(d/365), r = d % 365; return `<div class="cd ${cdClass(st)} num${mc}">${y}<small>年</small>${r?`<small>${r}天</small>`:""}</div>`; }
  return `<div class="cd ${cdClass(st)} num${mc}">${d}<small>天</small></div>`;
}"""
)

# ------------------------------------------------------------------
# DEFAULTS：新增 analytics（使用数据开关，默认开）
# ------------------------------------------------------------------
rep(
"""const DEFAULTS = {
  schemaVersion: 2,
  threshold: 7,
  notify: true,
  dnd: false,""",
"""const DEFAULTS = {
  schemaVersion: 2,
  threshold: 7,
  notify: true,
  dnd: false,
  analytics: true,"""
)

# ------------------------------------------------------------------
# track()：尊重「使用数据」开关
# ------------------------------------------------------------------
rep(
"""function track(name, data){
  const payload = Object.assign({""",
"""function track(name, data){
  // 用户关闭「使用数据」→ 不上报任何事件（设置页可开关，隐私透明度的实质手段）
  if (DB && DB.analytics === false) return;
  const payload = Object.assign({"""
)

# ------------------------------------------------------------------
# visibleItems：首页默认折叠「已处理」
# ------------------------------------------------------------------
rep(
"""const UI = { page:"home", catFilter:"all", statusFilter:"all", editingId:null, form:null, categoryId:null,
             calOpen:null, cal:{} };""",
"""const UI = { page:"home", catFilter:"all", statusFilter:"all", editingId:null, form:null, categoryId:null,
             calOpen:null, cal:{}, showHandled:false };"""
)
rep(
"""  return DB.items.map(decorate)
    .filter(it => UI.catFilter === "all" || it.cat === UI.catFilter)
    .filter(it => st === "all" || it.status === st)
    .sort((a,b) => {""",
"""  return DB.items.map(decorate)
    .filter(it => UI.catFilter === "all" || it.cat === UI.catFilter)
    .filter(it => st === "all" || it.status === st)
    .filter(it => UI.showHandled || !it.handledAt)   // 「已处理」默认折叠（归档不是"要管的东西"）
    .sort((a,b) => {"""
)

# ------------------------------------------------------------------
# 首页卡片：标记分层 + 已停止提醒弱化 + 已处理只保留一个标记
# ------------------------------------------------------------------
rep(
"""  const cards = list.length ? list.map(it => `
    <button class="item ${it.handledAt?"muted":""}" data-act="detail" data-id="${it.id}">
      <div class="body">
        <p class="nm">${escapeHTML(it.name)}</p>
        <div class="meta"><span class="tag">${escapeHTML(it.catName)}</span>${it.demo?'<span class="tag">示例</span>':""}${it.handledAt?'<span class="tag">已处理</span>':""}</div>
        <p class="cap">${it.handledAt ? "已处理，不再提醒" : (it.openBased ? "开封后倒计时" : "保质期倒计时")}</p>
      </div>
      <div class="right">
        ${cdHTML(it.days, it.status)}
        ${it.handledAt ? '<span class="badge ok">已处理</span>' : statusBadge(it.status)}
      </div>
    </button>`).join("")""",
"""  const cards = list.length ? list.map(it => `
    <button class="item ${it.handledAt?"muted":""}" data-act="detail" data-id="${it.id}">
      <div class="body">
        <p class="nm">${escapeHTML(it.name)}</p>
        <div class="meta"><span class="tag">${escapeHTML(it.catName)}</span>${it.demo?'<span class="tagmark">示例</span>':""}${it.ackAt&&!it.handledAt?'<span class="tagmark">已停止提醒</span>':""}</div>
        <p class="cap">${it.openBased ? "开封后倒计时" : "保质期倒计时"}</p>
      </div>
      <div class="right">
        ${cdHTML(it.days, it.status, !!(it.ackAt && !it.handledAt))}
        ${it.handledAt ? '<span class="badge handled">已处理</span>' : statusBadge(it.status)}
      </div>
    </button>`).join("")"""
)

# ------------------------------------------------------------------
# 首页：「显示已处理」次级开关
# ------------------------------------------------------------------
rep(
"""    <div class="sec" style="padding-bottom:14px">
      <div class="sechead"><h2>物品倒计时</h2><span class="hint">当前筛选：${statusFilterText}</span></div>
      <div class="items">${cards}</div>
    </div>`;
  TAB.innerHTML = tabbar("home");
}""",
"""    <div class="sec" style="padding-bottom:14px">
      <div class="sechead"><h2>物品倒计时</h2><span class="hint">当前筛选：${statusFilterText}</span></div>
      <div class="items">${cards}</div>
      ${handledCount ? `<button class="textbtn" data-act="toggle-handled" style="color:var(--text-sub);font-size:12.5px;font-weight:500;display:block;margin:8px 0 0 auto">${UI.showHandled ? "隐藏已处理" : "显示已处理"}（${handledCount}）</button>` : ""}
    </div>`;
  TAB.innerHTML = tabbar("home");
}"""
)
rep(
"""  const filtered = !(UI.catFilter==="all" && UI.statusFilter==="all");""",
"""  const filtered = !(UI.catFilter==="all" && UI.statusFilter==="all");
  const handledCount = DB.items.filter(it => it.handledAt).length;"""
)
rep(
"""  if (act === "bell"){ track("bell_click", { unread_count: unreadAlerts().length }); go("alerts"); return; }""",
"""  if (act === "bell"){ track("bell_click", { unread_count: unreadAlerts().length }); go("alerts"); return; }
  if (act === "toggle-handled"){ UI.showHandled = !UI.showHandled; render(); return; }"""
)

# ------------------------------------------------------------------
# 「已停止提醒」分区：补回倒计时数字 + 状态胶囊
# ------------------------------------------------------------------
rep(
"""        <div class="right"><button class="pill-cnt" data-act="restore-item" data-id="${it.id}">恢复提醒</button></div></div>`).join("")}""",
"""        <div class="right">${cdHTML(it.days, it.status, true)}${statusBadge(it.status)}
          <button class="pill-cnt" data-act="restore-item" data-id="${it.id}">恢复提醒</button></div></div>`).join("")}"""
)

# ------------------------------------------------------------------
# 设置页：隐私文案改准 + 「使用数据」开关
# ------------------------------------------------------------------
rep(
"""      <div class="kv"><span class="k">隐私</span><span class="v">数据仅存本地，不上传</span></div>""",
"""      <div class="kv"><span class="k">隐私</span><span class="v">物品信息仅存本机，不上传；只统计功能使用次数</span></div>
      <div class="setrow"><div class="t"><div class="n">使用数据</div><div class="d">关闭后不再上报功能使用统计，不影响其他功能</div></div>
        <button class="switch ${DB.analytics!==false?"on":""}" data-act="toggle-analytics"><i></i></button></div>"""
)
rep(
"""  if (act === "toggle-dnd"){ DB.dnd = !DB.dnd; save(DB); render(); toast(DB.dnd?"已开启免打扰（22:00–08:00 静默）":"已关闭免打扰"); return; }""",
"""  if (act === "toggle-dnd"){ DB.dnd = !DB.dnd; save(DB); render(); toast(DB.dnd?"已开启免打扰（22:00–08:00 静默）":"已关闭免打扰"); return; }
  if (act === "toggle-analytics"){ DB.analytics = !(DB.analytics !== false); save(DB); render(); track("analytics_toggle", { enabled: DB.analytics !== false }); toast(DB.analytics!==false?"已开启使用数据统计":"已关闭使用数据统计"); return; }"""
)

# ------------------------------------------------------------------
# __APP__：reload() 测试缝
# ------------------------------------------------------------------
rep(
"""    migrate, exportPayload, newDeviceId, track, trackHomeView, EVENT_LOG, SESSION_ID, DEMO_ENABLED,""",
"""    migrate, exportPayload, newDeviceId, track, trackHomeView, EVENT_LOG, SESSION_ID, DEMO_ENABLED,
    /** 测试缝：模拟冷启动（重新 load + 重渲染），用于断言「冷启动后界面长什么样」 */
    reload(){ DB = load(); render(); return DB; },"""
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
print("✅ 原型（第四批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
