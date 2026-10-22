# -*- coding: utf-8 -*-
"""
第三批落地 · B：原型代码
对应 PRD 补丁（_chief_patch8_r5_dod.py）：
  - schemaVersion bump 到 2 + v1→v2 迁移（迁移脚本的触发条件就是版本号变化）
  - 「合法 JSON ≠ 合法数据库」：结构错也要留副本 + 提示，不能静默清空
  - 「先别提醒」= 物品级临时抑制（ackAt）/ 「已处理」= 终局归档（handledAt）二分 + 到期终局提示
  - 三层口径：统计卡 − 提醒中心 = A − F；角标 = 提醒中心条目数
  - 提醒中心空态按原因分叉 + 「已停止提醒」分区可撤销
  - 切换录入方式不清空已填值
  - 导出产物提取为 exportPayload()（可被自检断言）
  - 示例数据：构建期常量 DEMO_ENABLED + 「移除示例数据」+ 卡片「示例」标签
  - 埋点 track() + 匿名设备标识 deviceId
"""
import io, sys

P = "prototype/index.html"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1

REPS = []

def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 1. 匿名设备标识 + 埋点通道 + DEMO_ENABLED 构建常量 + schemaVersion 2
# ------------------------------------------------------------------
rep(
"""/* ==================== 数据 ==================== */
const DEFAULTS = {
  schemaVersion: 1,
  threshold: 7,""",
"""/* ==================== 数据 ==================== */
/**
 * 构建期常量：示例数据入口。评审/演示包 = true；**正式包编译期改为 false**（入口根本不渲染）。
 * 这是 PRD §5.5「示例数据靠构建期隔离，不靠运行时过滤」的落地方式 —— 正式用户不可能存在示例物品。
 */
const DEMO_ENABLED = true;
/**
 * 匿名设备标识（PRD §12）：首次启动本地生成的随机串。
 * 只存本地、不关联任何个人信息、不采集任何其他数据 —— 作用是**去重**，不是识别。
 */
function newDeviceId(){
  let s = "";
  try{
    if (typeof crypto !== "undefined" && crypto.getRandomValues){
      s = Array.from(crypto.getRandomValues(new Uint8Array(4))).map(b => b.toString(16).padStart(2,"0")).join("");
    } else { s = Math.random().toString(16).slice(2,10); }
  }catch(e){ s = Math.random().toString(16).slice(2,10); }
  return "d-" + String(s).slice(0,8).padEnd(8,"0");
}
/** 埋点事件日志：原型侧留痕供自检断言，小程序端转发给 wx.reportAnalytics（无需自建后端） */
const EVENT_LOG = [];
const SESSION_ID = "s-" + Math.random().toString(16).slice(2,10);
function track(name, data){
  const payload = Object.assign({
    session_id: SESSION_ID,
    device_id: (DB && DB.deviceId) || null,
    item_count: DB ? DB.items.length : 0
  }, data || {});
  EVENT_LOG.push(Object.assign({ name:name, ts:Date.now() }, payload));
  try{ if (typeof wx !== "undefined" && wx && wx.reportAnalytics) wx.reportAnalytics(name, payload); }catch(e){}
}
const DEFAULTS = {
  schemaVersion: 2,
  threshold: 7,"""
)

# ------------------------------------------------------------------
# 2. load() 重写：结构损坏分支 + 迁移
# ------------------------------------------------------------------
rep(
"""function load(){
  let parsed = null, raw = null, corrupted = false;
  try{
    raw = localStorage.getItem(LS_KEY);
    if (raw) parsed = JSON.parse(raw);
  }catch(e){ console.warn("读取本地数据失败:", e && e.message); corrupted = true; }
  if (parsed && Array.isArray(parsed.items)){
    return Object.assign({}, DEFAULTS, parsed, {
      categories: parsed.categories && parsed.categories.length ? parsed.categories : DEFAULTS.categories.map(c=>Object.assign({},c)),
      items: parsed.items
    });
  }
  const fresh = {
    schemaVersion: DEFAULTS.schemaVersion,
    threshold: DEFAULTS.threshold,
    notify: DEFAULTS.notify,
    dnd: DEFAULTS.dnd,
    categories: DEFAULTS.categories.map(c=>Object.assign({},c)),
    items: []
  };
  // 读取失败：损坏内容另存一份供事后诊断，再重置为空白，**且必须让用户知道**（PRD §6.5 / §11）
  if (corrupted){
    try{ localStorage.setItem(LS_KEY + "_corrupted", raw || ""); }catch(e){}
  }
  try{ localStorage.setItem(LS_KEY, JSON.stringify(fresh)); }catch(e){}
  if (corrupted) setTimeout(() => toast("数据读取异常，已重置"), 0);
  return fresh;
}""",
"""/**
 * 数据版本迁移（PRD §5.7 v1 → v2）。
 * ⚠️ **迁移脚本的触发条件就是版本号变化** —— 不 bump schemaVersion，它就是死代码，
 * 老用户会静默降级（老 alerted="T" 认不出新档位、老 ack="0" 让「先别提醒」全部失效、角标全亮）。
 */
function migrate(db){
  const v = Number(db.schemaVersion) || 1;
  if (v < 2){
    const th = Number(db.threshold) || DEFAULTS.threshold;
    for (const it of db.items){
      // 旧档位编码是裸 "T"（不带阈值值）→ 换成带阈值值的 "T{threshold}"
      if (typeof it.alerted === "string" && it.alerted){
        it.alerted = it.alerted.split("|").map(tok => tok === "T" ? ("T" + th) : tok).join("|");
      }
      // 旧 ack（档位集合字符串）→ 新 ackAt（物品级时间戳）；缺失则不写 = 未确认
      if (!("ackAt" in it)){
        if (it.ack) it.ackAt = Date.now();
        delete it.ack;
      }
      if (typeof it.demo !== "boolean") it.demo = false;
      if (it.prod && !it.shelfVal) it.shelfVal = "";
      if (!it.shelfUnit) it.shelfUnit = "m";
      if (!it.openUnit) it.openUnit = "m";
    }
    db.schemaVersion = 2;
  }
  if (!db.deviceId) db.deviceId = newDeviceId();
  return db;
}
function load(){
  let parsed = null, raw = null, corrupted = false;
  try{
    raw = localStorage.getItem(LS_KEY);
    if (raw) parsed = JSON.parse(raw);
  }catch(e){ console.warn("读取本地数据失败:", e && e.message); corrupted = true; }
  // ⚠️ **合法 JSON ≠ 合法数据库**：结构错（items 不是数组等）同样是「数据损坏」，
  // 必须走同一条兜底路径（留副本 + 提示），不能静默清空用户真实台账（PRD §6.5 / DoD 20）
  if (!corrupted && raw){
    const structurallyBad = !(parsed && typeof parsed === "object" && !Array.isArray(parsed)
      && Array.isArray(parsed.items)
      && (parsed.categories === undefined || Array.isArray(parsed.categories)));
    if (structurallyBad) corrupted = true;
  }
  if (!corrupted && parsed && Array.isArray(parsed.items)){
    const db = Object.assign({}, DEFAULTS, parsed, {
      categories: parsed.categories && parsed.categories.length ? parsed.categories : DEFAULTS.categories.map(c=>Object.assign({},c)),
      items: parsed.items
    });
    const before = db.schemaVersion;
    migrate(db);
    if (db.schemaVersion !== before){ try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); }catch(e){} }
    return db;
  }
  const fresh = {
    schemaVersion: DEFAULTS.schemaVersion,
    threshold: DEFAULTS.threshold,
    notify: DEFAULTS.notify,
    dnd: DEFAULTS.dnd,
    deviceId: newDeviceId(),
    categories: DEFAULTS.categories.map(c=>Object.assign({},c)),
    items: []
  };
  // 读取失败或结构不合法：损坏内容另存一份供事后诊断，再重置为空白，**且必须让用户知道**（PRD §6.5 / §11）
  if (corrupted){
    try{ localStorage.setItem(LS_KEY + "_corrupted", raw || ""); }catch(e){}
  }
  try{ localStorage.setItem(LS_KEY, JSON.stringify(fresh)); }catch(e){}
  if (corrupted) setTimeout(() => toast("数据读取异常，已重置"), 0);
  return fresh;
}"""
)

# ------------------------------------------------------------------
# 3. 导出产物提取为可断言函数
# ------------------------------------------------------------------
rep(
"""function save(db){
  DB = db;
  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); return true; }
  catch(e){
    console.warn("保存失败:", e && e.message);
    toast("保存失败，请重试");   // 写盘失败不能静默：否则界面显示已保存、重启数据消失
    return false;
  }
}""",
"""function save(db){
  DB = db;
  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); return true; }
  catch(e){
    console.warn("保存失败:", e && e.message);
    toast("保存失败，请重试");   // 写盘失败不能静默：否则界面显示已保存、重启数据消失
    return false;
  }
}
/**
 * 导出产物（PRD §5.7 / §7.3）：顶层键集合**恰好**是
 * {schemaVersion, exportedAt, threshold, notify, dnd, categories, items}，与本地存储同构 → 可直接回导。
 * 紧凑 JSON（不加缩进）：剪贴板方案下体积直接可感知。
 */
function exportPayload(){
  return JSON.stringify({
    schemaVersion: DB.schemaVersion || DEFAULTS.schemaVersion,
    exportedAt: new Date().toISOString(),
    threshold: DB.threshold, notify: DB.notify, dnd: DB.dnd,
    categories: DB.categories, items: DB.items
  });
}"""
)

# ------------------------------------------------------------------
# 4. 统计卡排除「已处理」
# ------------------------------------------------------------------
rep(
"""function statCount(cat, status){
  return DB.items.map(decorate).filter(it => (cat === "all" || it.cat === cat) && it.status === status).length;
}""",
"""function statCount(cat, status){
  // 「已处理」（handledAt 非空）= 终局归档，不计入任何统计卡（PRD §5.6 / §6.2）
  return DB.items.map(decorate).filter(it => !it.handledAt && (cat === "all" || it.cat === cat) && it.status === status).length;
}"""
)

# ------------------------------------------------------------------
# 5. 角标排除「已处理」
# ------------------------------------------------------------------
rep(
"""    if (it.status === "normal" || it.status === "invalid") return false;
    if (it.ackAt) return false;            // 物品级确认：点一次「已知晓」→ 到期前不再打扰""",
"""    if (it.status === "normal" || it.status === "invalid") return false;
    if (it.handledAt) return false;          // 已处理（终局归档）：不再打扰
    if (it.ackAt) return false;              // 「先别提醒」：物品级临时抑制 → 到期前不再打扰"""
)

# ------------------------------------------------------------------
# 6. 到期终局提示 scanFinals()
# ------------------------------------------------------------------
rep(
"""  if (changed) save(DB);
  return fresh;
}
/** 是否处于免打扰时段（22:00–08:00） */""",
"""  if (changed) save(DB);
  return fresh;
}
/**
 * 到期终局提示（PRD §5.6）：被「先别提醒」的物品到期后，**给且只给一次**终局提示，
 * 随后写入 handledAt 归档（不再计入任何统计卡、不进提醒中心）。
 * ⚠️ 若「先别提醒」直接等于永久静音，产品唯一要解决的问题（东西过期了）就被静默关掉了。
 * 提醒总开关关闭时既不提示也不归档 —— 与「不补发历史提示」一致。
 */
function scanFinals(){
  const finals = [];
  if (!DB.notify) return finals;
  let changed = false;
  for (const it of DB.items){
    if (!it.ackAt) continue;            // 只对「先别提醒」过的物品做终局提示
    if (it.handledAt) continue;         // 已提示过 → 不再提示
    const d = decorate(it);
    if (d.status !== "expired") continue;   // 还没到期 → 等到期那天
    it.handledAt = Date.now();
    changed = true;
    finals.push(d);
  }
  if (changed) save(DB);
  return finals;
}
/** 是否处于免打扰时段（22:00–08:00） */"""
)

# ------------------------------------------------------------------
# 7. 提醒中心：空态分叉 + 「已停止提醒」分区 + 文案
# ------------------------------------------------------------------
rep(
"""  const list = (DB.notify ? DB.items.map(decorate) : [])
    .filter(i => i.status !== "invalid" && !i.ackAt && !!alertBucket(i.days, DB.threshold))
    .sort((a,b)=>a.days-b.days);
  const exp = list.filter(i=>i.status==="expiring"), expired = list.filter(i=>i.status==="expired");""",
"""  const list = (DB.notify ? DB.items.map(decorate) : [])
    .filter(i => i.status !== "invalid" && !i.handledAt && !i.ackAt && !!alertBucket(i.days, DB.threshold))
    .sort((a,b)=>a.days-b.days);
  // 「已停止提醒」分区：用户点过「先别提醒」的物品 —— 必须看得见、可撤销，
  // 否则「点一下就消失」会被用户读成「被删了」（PRD §5.6）
  const muted = DB.items.map(decorate)
    .filter(i => i.ackAt && !i.handledAt && i.status !== "invalid")
    .sort((a,b)=>a.days-b.days);
  const exp = list.filter(i=>i.status==="expiring"), expired = list.filter(i=>i.status==="expired");"""
)
rep(
"""          <button class="pill-cnt ackbtn" data-act="ack-item" data-id="${it.id}">已知晓</button>
        </div></div>`;}).join("")}
    </div></div>` : "";
  VP.innerHTML = `
    ${appbar("提醒中心")}
    ${list.length ? block("即将到期", exp) + block("已过期", expired)
      : `<div class="emptytxt"><div class="big">${ICON.checkBig}</div><p class="t1">暂无需要处理的物品</p><p class="t2">${DB.notify ? "所有物品都在保质期内，安心" : "已关闭到期提醒"}</p></div>`}
    ${list.length?`<button class="btn-primary" data-act="read-all">全部标记已知晓</button>`:""}`;
  TAB.innerHTML = tabbar("home");""",
"""          <button class="pill-cnt ackbtn" data-act="ack-item" data-id="${it.id}">先别提醒</button>
        </div></div>`;}).join("")}
    </div></div>` : "";
  const mutedBlock = muted.length ? `
    <div class="sectitle" style="padding-top:12px">已停止提醒（${muted.length}）</div>
    <div class="sec" style="padding-bottom:10px"><div class="items">
      ${muted.map(it=>`
        <div class="item alertrow">
        <button class="abody" data-act="detail" data-id="${it.id}">
          <p class="nm">${escapeHTML(it.name)}</p>
          <div class="meta"><span class="tag">${escapeHTML(it.catName)}</span><span class="tag">已停止提醒</span></div>
          <p class="cap">${it.days<0 ? "已过期 "+Math.abs(it.days)+" 天" : (it.days===0 ? "今天到期" : "还有 "+it.days+" 天到期")}</p>
        </button>
        <div class="right"><button class="pill-cnt" data-act="restore-item" data-id="${it.id}">恢复提醒</button></div></div>`).join("")}
    </div></div>` : "";
  // 空态文案按原因分叉：三种原因共用一句「都在保质期内，安心」在「已先别提醒」之后是彻头彻尾的谎话
  let emptyTip;
  if (!DB.notify) emptyTip = `<p class="t2">已关闭到期提醒</p>`;
  else if (muted.length) emptyTip = `<p class="t2">${muted.length} 件物品已停止提醒，可在上方恢复</p>`;
  else emptyTip = `<p class="t2">所有物品都在保质期内，安心</p>`;
  VP.innerHTML = `
    ${appbar("提醒中心")}
    ${list.length ? block("即将到期", exp) + block("已过期", expired)
      : `<div class="emptytxt"><div class="big">${ICON.checkBig}</div><p class="t1">暂无需要处理的物品</p>${emptyTip}</div>`}
    ${mutedBlock}
    ${list.length?`<button class="btn-primary" data-act="read-all">全部停止提醒</button>`:""}`;
  TAB.innerHTML = tabbar("home");"""
)

# ------------------------------------------------------------------
# 8. 首页卡片：示例标签 + 已处理弱化
# ------------------------------------------------------------------
rep(
"""  const cards = list.length ? list.map(it => `
    <button class="item" data-act="detail" data-id="${it.id}">
      <div class="body">
        <p class="nm">${escapeHTML(it.name)}</p>
        <div class="meta"><span class="tag">${escapeHTML(it.catName)}</span></div>
        <p class="cap">${it.openBased ? "开封后倒计时" : "保质期倒计时"}</p>
      </div>
      <div class="right">
        ${cdHTML(it.days, it.status)}
        ${statusBadge(it.status)}
      </div>
    </button>`).join("")""",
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
    </button>`).join("")"""
)
rep(
""".item .cap{font-size:12.5px;color:var(--text-sub);margin:0}""",
""".item .cap{font-size:12.5px;color:var(--text-sub);margin:0}
.item.muted{opacity:.55}"""
)

# ------------------------------------------------------------------
# 9. 设置页：示例数据入口由构建常量控制 + 「移除示例数据」
# ------------------------------------------------------------------
rep(
"""      <div class="setrow"><div class="t"><div class="n">载入示例数据</div><div class="d">演示用，追加 45 件示例物品（不覆盖现有数据）</div></div>
        <button class="pill-cnt" data-act="load-demo" style="color:var(--text-2)">载入</button></div>""",
"""      ${DEMO_ENABLED ? `<div class="setrow"><div class="t"><div class="n">载入示例数据</div><div class="d">演示用，追加 45 件示例物品（不覆盖现有数据）</div></div>
        <button class="pill-cnt" data-act="load-demo" style="color:var(--text-2)">载入</button></div>
      <div class="setrow"><div class="t"><div class="n">移除示例数据</div><div class="d">只删除示例物品，不动你自己的数据</div></div>
        <button class="pill-cnt" data-act="remove-demo" style="color:var(--text-2)">移除</button></div>` : ""}"""
)

# ------------------------------------------------------------------
# 10. go()：页面级埋点
# ------------------------------------------------------------------
rep(
"""function go(page){
  UI.page = page;
  if (page !== "add") UI.calOpen = null;
  if (page === "add" && !UI.editingId){ UI.form = blankForm(); UI.cal = {}; }
  render();
}""",
"""function go(page){
  UI.page = page;
  if (page !== "add") UI.calOpen = null;
  if (page === "add" && !UI.editingId){ UI.form = blankForm(); UI.cal = {}; }
  if (page === "home") trackHomeView();
  else if (page === "add") track("add_start", { from: UI.editingId ? "edit" : "fab", last_category: UI.form ? UI.form.cat : "" });
  else if (page === "alerts") track("alert_center_view", { unread_count: unreadAlerts().length });
  render();
}
/** 首页曝光埋点（PRD §12）：口径 = 当前筛选下的三态统计 */
function trackHomeView(){
  track("home_view", {
    filter: UI.catFilter,
    expired: statCount(UI.catFilter,"expired"),
    expiring: statCount(UI.catFilter,"expiring"),
    normal: statCount(UI.catFilter,"normal")
  });
}"""
)

# ------------------------------------------------------------------
# 11. 铃铛 = 独立事件
# ------------------------------------------------------------------
rep(
"""      <button class="bell" data-act="go" data-page="alerts">""",
"""      <button class="bell" data-act="bell">"""
)
rep(
"""  if (act === "filter-cat"){ UI.catFilter = t.dataset.id; render(); return; }""",
"""  if (act === "bell"){ track("bell_click", { unread_count: unreadAlerts().length }); go("alerts"); return; }
  if (act === "filter-cat"){ UI.catFilter = t.dataset.id; track("filter_tap", { filter_type:"cat", filter_value:t.dataset.id }); render(); return; }"""
)

# ------------------------------------------------------------------
# 12. 详情 / 删除 / 阈值 / 提醒开关 / 清空 埋点
# ------------------------------------------------------------------
rep(
"""  if (act === "detail"){ UI.detailId = t.dataset.id; go("detail"); return; }""",
"""  if (act === "detail"){
    UI.detailId = t.dataset.id;
    const dit = DB.items.find(x=>x.id===t.dataset.id);
    if (dit){ const dd = decorate(dit); track("detail_view", { item_id: dit.id, remaining_days: dd.days, status: dd.status }); }
    go("detail"); return;
  }"""
)
rep(
"""    DB.items = DB.items.filter(x=>x.id!==id);
    save(DB); closeModal(); UI.page = "home"; UI.catFilter="all"; UI.statusFilter="all";
    render(); toast("已删除 1 件物品"); return;""",
"""    const del = DB.items.find(x=>x.id===id);
    DB.items = DB.items.filter(x=>x.id!==id);
    save(DB); closeModal(); UI.page = "home"; UI.catFilter="all"; UI.statusFilter="all";
    render();
    track("item_delete", { item_id: id, status: del ? del.status : null, age_days: del && del.createdAt ? Math.round((Date.now()-del.createdAt)/86400000) : 0 });
    toast("已删除 1 件物品"); return;"""
)
rep(
"""  if (act === "toggle-notify"){ DB.notify = !DB.notify; save(DB); render(); toast(DB.notify?"已开启到期提醒":"已关闭到期提醒"); return; }""",
"""  if (act === "toggle-notify"){ DB.notify = !DB.notify; save(DB); render(); track("notify_toggle", { enabled: DB.notify }); toast(DB.notify?"已开启到期提醒":"已关闭到期提醒"); return; }"""
)
rep(
"""  if (act === "threshold"){
    DB.threshold = Number(t.dataset.v); save(DB); render();
    toast("阈值已改为 " + DB.threshold + " 天，状态已重算"); return;
  }""",
"""  if (act === "threshold"){
    const from = DB.threshold;
    DB.threshold = Number(t.dataset.v); save(DB); render();
    track("threshold_change", { from: from, to: DB.threshold });
    toast("阈值已改为 " + DB.threshold + " 天，状态已重算"); return;
  }"""
)
rep(
"""    DB.items = []; DB.categories = DB.categories.filter(c=>c.def);
    save(DB); closeModal(); UI.page="home"; UI.catFilter="all"; UI.statusFilter="all"; render(); toast("已清空全部数据"); return;""",
"""    const n = DB.items.length;
    DB.items = []; DB.categories = DB.categories.filter(c=>c.def);
    save(DB); closeModal(); UI.page="home"; UI.catFilter="all"; UI.statusFilter="all"; render();
    track("data_clear", { count: n });
    toast("已清空全部数据"); return;"""
)

# ------------------------------------------------------------------
# 13. 导出：走 exportPayload() + 埋点
# ------------------------------------------------------------------
rep(
"""    const blob = new Blob([JSON.stringify({ schemaVersion:1, exportedAt:new Date().toISOString(), threshold:DB.threshold, notify:DB.notify, dnd:DB.dnd, categories:DB.categories, items:DB.items })], { type:"application/json" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = "shelf-life-export-" + toISO(today()) + ".json";
    a.click(); URL.revokeObjectURL(a.href);
    toast("已导出 JSON 文件"); return;""",
"""    const blob = new Blob([exportPayload()], { type:"application/json" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = "shelf-life-export-" + toISO(today()) + ".json";
    a.click(); URL.revokeObjectURL(a.href);
    track("data_export", { count: DB.items.length });
    toast("已导出 JSON 文件"); return;"""
)

# ------------------------------------------------------------------
# 14. 载入 / 移除示例数据
# ------------------------------------------------------------------
rep(
"""  if (act === "confirm-load-demo"){ closeModal(); loadDemo(); return; }""",
"""  if (act === "confirm-load-demo"){ closeModal(); loadDemo(); return; }
  if (act === "remove-demo"){
    const dn = DB.items.filter(x=>x.demo === true).length;
    if (!dn){ toast("当前没有示例数据"); return; }
    openModal(`<h3>移除示例数据</h3><p>将删除 <b>${dn}</b> 件示例物品，<b>不会删除</b>你自己的数据。确认移除？</p>
      <div class="acts"><button class="m-cancel" data-act="cancel">取消</button><button class="m-ok" data-act="confirm-remove-demo">确认移除</button></div>`);
    return;
  }
  if (act === "confirm-remove-demo"){
    const before = DB.items.length;
    DB.items = DB.items.filter(x => x.demo !== true);
    save(DB); closeModal(); render();
    toast("已移除 " + (before - DB.items.length) + " 件示例数据");
    return;
  }"""
)

# ------------------------------------------------------------------
# 15. 「先别提醒」/「恢复提醒」/「全部停止提醒」
# ------------------------------------------------------------------
rep(
"""    // 物品级确认：点一次「已知晓」→ 该物品到期前不再计入角标，也不再出现在提醒中心（PRD §7.4）
    it.ackAt = Date.now();
    save(DB); render(); toast("已标记已知晓"); return;
  }""",
"""    // 「先别提醒」= 物品级**临时抑制**：到期前不再计入角标，也不再出现在提醒中心的待处理列表。
    // 它仍留在首页列表与统计卡里；到期后会收到一次终局提示（PRD §5.6 / §7.4）。
    it.ackAt = Date.now();
    it.handledAt = undefined;
    save(DB); render();
    track("ack_item", { item_id: it.id, bucket: ch });
    toast("已停止提醒这件物品，可在「已停止提醒」里恢复"); return;
  }
  if (act === "restore-item"){
    const id = t.dataset.id;
    const it = DB.items.find(x=>x.id===id); if (!it) return;
    it.ackAt = undefined; it.handledAt = undefined;
    save(DB); render(); toast("已恢复提醒"); return;
  }"""
)
rep(
"""      if (d.status === "normal" || d.status === "invalid") continue;
      if (it.ackAt) continue;
      const ch = alertBucket(d.days, DB.threshold);
      if (!ch) continue;
      it.ackAt = Date.now(); n++;
    }
    save(DB); render();
    toast(n ? ("已标记 " + n + " 件已知晓") : "没有需要标记的提醒");
    return;""",
"""      if (d.status === "normal" || d.status === "invalid" || it.handledAt) continue;
      if (it.ackAt) continue;
      const ch = alertBucket(d.days, DB.threshold);
      if (!ch) continue;
      it.ackAt = Date.now(); n++;
    }
    save(DB); render();
    track("ack_all", { count: n });
    toast(n ? ("已停止提醒 " + n + " 件物品") : "没有需要停止提醒的物品");
    return;"""
)

# ------------------------------------------------------------------
# 16. 切换录入方式：不清空
# ------------------------------------------------------------------
rep(
"""    // 切换录入方式时清空另一组，避免出现「看不见的半组」造成困惑（PRD §5.2 F2.4）
    if (m === "open"){ UI.form.prod = ""; UI.form.shelfVal = ""; }
    else { UI.form.openDate = ""; UI.form.openVal = ""; }
    UI.form.mode = m;
    UI.form.errors = {};
    UI.calOpen = null;
    render();
    toast(m === "open" ? "已切换到「按开封日期」" : "已切换到「按生产日期」");
    return;""",
"""    // 切换**不清空**另一组的已填值：两组都保留在表单状态里，切换只控制渲染哪一组；
    // 保存时两组都落盘，到期日按 §6.1.4 取较早者。
    // （清空会堵死化妆品用户「先填开封、翻到批号再补生产日期」这条最自然的路径，
    //   还制造了「误触即丢数据」的隐形陷阱 —— PRD §5.2 F2.4）
    UI.form.mode = m;
    UI.form.errors = {};
    UI.calOpen = null;
    render();
    toast(m === "open" ? "已切换到「按开封日期」，另一组已填内容会保留" : "已切换到「按生产日期」，另一组已填内容会保留");
    return;"""
)

# ------------------------------------------------------------------
# 17. doSave：埋点 + 编辑时清 handledAt
# ------------------------------------------------------------------
rep(
"""  f.errors = errs;
  if (Object.keys(errs).length){ render(); toast("请完善必填信息"); return; }""",
"""  f.errors = errs;
  if (Object.keys(errs).length){ render(); toast("请完善必填信息"); track("add_fail", { fail_field: Object.keys(errs)[0] }); return; }"""
)
rep(
"""        alerted: expiryChanged ? "" : (old.alerted || ""),
        ackAt: expiryChanged ? null : (old.ackAt || null)
      });""",
"""        alerted: expiryChanged ? "" : (old.alerted || ""),
        ackAt: expiryChanged ? null : (old.ackAt || null),
        handledAt: expiryChanged ? null : (old.handledAt || null)
      });"""
)
rep(
"""    UI.editingId = null; UI.form = blankForm();
    UI.page="home"; UI.catFilter="all"; UI.statusFilter="all"; render(); toast("已保存修改"); return;""",
"""    UI.editingId = null; UI.form = blankForm();
    UI.page="home"; UI.catFilter="all"; UI.statusFilter="all"; render();
    track("add_success", { category: payload.cat, has_open_date: !!payload.openDate, shelf_unit: payload.shelfUnit, is_expiring: false, editing: true });
    toast("已保存修改"); return;"""
)
rep(
"""  render();
  const d = decorate(DB.items[0]);
  if (DB.items.length > 1000){""",
"""  render();
  const d = decorate(DB.items[0]);
  track("add_success", { category: payload.cat, has_open_date: !!payload.openDate, shelf_unit: payload.shelfUnit, is_expiring: d.status !== "normal", editing: false });
  if (DB.items.length > 1000){"""
)

# ------------------------------------------------------------------
# 18. 启动：终局提示 + home_view
# ------------------------------------------------------------------
rep(
"""const freshAlerts = scanAlerts();
render();
if (freshAlerts.length && DB.notify && !inDND()){
  const hasExpired = freshAlerts.some(f=>f.status === "expired");
  toast(freshAlerts.length + " 件物品" + (hasExpired ? "已过期或即将到期" : "即将到期") + "，点右上角铃铛查看");
}""",
"""const freshAlerts = scanAlerts();
const freshFinals = scanFinals();
render();
trackHomeView();
if (freshFinals.length){
  // 终局提示优先：用户曾「先别提醒」的物品真的过期了 —— 这是产品存在的理由，必须说出来
  const f0 = freshFinals[0];
  toast("「" + f0.name + "」已过期" + (freshFinals.length > 1 ? "，另有 " + (freshFinals.length - 1) + " 件也已过期" : ""));
} else if (freshAlerts.length && DB.notify && !inDND()){
  const hasExpired = freshAlerts.some(f=>f.status === "expired");
  toast(freshAlerts.length + " 件物品" + (hasExpired ? "已过期或即将到期" : "即将到期") + "，点右上角铃铛查看");
}"""
)

# ------------------------------------------------------------------
# 19. __APP__ 导出
# ------------------------------------------------------------------
rep(
"""    alertBucket, hasBit, addBit, reachedBuckets, scanAlerts, inDND, loadDemo, applySeedDemo,""",
"""    alertBucket, hasBit, addBit, reachedBuckets, scanAlerts, scanFinals, inDND, loadDemo, applySeedDemo,
    migrate, exportPayload, newDeviceId, track, trackHomeView, EVENT_LOG, SESSION_ID, DEMO_ENABLED,"""
)

# ------------------------------------------------------------------
# 应用
# ------------------------------------------------------------------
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
print("✅ 原型已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
