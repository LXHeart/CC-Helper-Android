# -*- coding: utf-8 -*-
"""
第六批落地 · 原型（第七轮技术官报告）

  🔴/🟡-1  `wx.reportAnalytics` **官方已停止维护**（基础库 2.31.1 起）→ 一律改 `wx.reportEvent`
  🟡-1     后台属性类型只有「字符、整数」→ **布尔一律转字符串**（`'true'`/`'false'`）
  🟡-1     **禁上报 `null`**（字段无值时不上报该字段）
  🟠-4     `home_view` 的三态计数**未剔 demo** → 四个计数全部剔（§12 事件表已写死）
  🟠-5     事件字段与 §12 表不一致 → `alert_center_view` 补 expired/expiring；
           `detail_view.remaining_days` / `item_delete.status` 的 null 改为「不上报该字段」

原型侧的 H5 差异保留（§14.4 已写明小程序端要改）：`crypto.getRandomValues` 有、`escapeHTML` 需要、
自绘 toast 可叠加 —— 这些是 H5 侧的合理实现，迁移清单里已逐条给出小程序改法。
"""
import io, sys

P = "prototype/index.html"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 1. 上报通道：reportAnalytics → reportEvent
# ------------------------------------------------------------------
rep(
    """/** 埋点事件日志：原型侧留痕供自检断言，小程序端转发给 wx.reportAnalytics（无需自建后端） */""",
    """/** 埋点事件日志：原型侧留痕供自检断言，小程序端转发给 wx.reportEvent（无需自建后端）
 *  ⚠️ 官方 `wx.reportAnalytics` 自基础库 2.31.1 起**停止维护** → 一律用 `wx.reportEvent`（PRD §12） */""",
)

rep(
    """    device_id: (DB && DB.deviceId) || null,""",
    """    device_id: (DB && DB.deviceId) || "d-unknown",   // ⚠️ 禁上报 null（后台属性类型只有字符/整数，§12）""",
)

rep(
    """  try{ if (typeof wx !== "undefined" && wx && wx.reportAnalytics) wx.reportAnalytics(name, payload); }catch(e){}""",
    """  // ⚠️ `wx.reportEvent` 无 success/fail/complete 回调（fire-and-forget，失败零通知）——
  // 这个 try/catch 只挡得住「接口不存在 / 基础库过低」，**挡不住真实上报失败**（§12）
  try{ if (typeof wx !== "undefined" && wx && wx.reportEvent) wx.reportEvent(name, payload); }catch(e){}""",
)

# ------------------------------------------------------------------
# 2. statCount 支持剔除 demo（埋点口径）
# ------------------------------------------------------------------
rep(
    """function statCount(cat, status){
  // 「已处理」（handledAt 非空）= 终局归档，不计入任何统计卡（PRD §5.6 / §6.2）
  return DB.items.map(decorate).filter(it => !it.handledAt && (cat === "all" || it.cat === cat) && it.status === status).length;
}""",
    """function statCount(cat, status, noDemo){
  // 「已处理」（handledAt 非空）= 终局归档，不计入任何统计卡（PRD §5.6 / §6.2）
  // noDemo=true → 埋点口径剔除示例物品（§1.5 北极星 / §12 home_view「四个计数均已剔除 demo」）
  return DB.items.map(decorate).filter(it => !it.handledAt && (cat === "all" || it.cat === cat) && it.status === status
                                       && !(noDemo && it.demo === true)).length;
}""",
)

# ------------------------------------------------------------------
# 3. home_view 三态计数剔 demo
# ------------------------------------------------------------------
rep(
    """function trackHomeView(){
  track("home_view", {
    filter: UI.catFilter,
    expired: statCount(UI.catFilter,"expired"),
    expiring: statCount(UI.catFilter,"expiring"),
    normal: statCount(UI.catFilter,"normal")
  });
}""",
    """function trackHomeView(){
  track("home_view", {
    filter: UI.catFilter,
    // ⚠️ 四个计数均剔除 demo:true（§12 home_view 事件表写死，评审包不能被 45 件示例虚高）
    expired: statCount(UI.catFilter,"expired",true),
    expiring: statCount(UI.catFilter,"expiring",true),
    normal: statCount(UI.catFilter,"normal",true)
  });
}""",
)

# ------------------------------------------------------------------
# 4. alert_center_view 补 expired/expiring（§12 事件表已列）
# ------------------------------------------------------------------
rep(
    """  else if (page === "alerts") track("alert_center_view", { unread_count: unreadAlerts().length });""",
    """  else if (page === "alerts") track("alert_center_view", { unread_count: unreadAlerts().length,
                                                          expired: statCount("all","expired",true),
                                                          expiring: statCount("all","expiring",true) });""",
)

# ------------------------------------------------------------------
# 5. detail_view：remaining_days 为 null 时不上报该字段
# ------------------------------------------------------------------
rep(
    """    if (dit){ const dd = decorate(dit); track("detail_view", { item_id: dit.id, remaining_days: dd.days, status: dd.status }); }""",
    """    if (dit){ const dd = decorate(dit);
      // ⚠️ 禁上报 null：日期无效的物品没有剩余天数 → 不上报该字段，而不是上报 null（§12）
      const dp = { item_id: dit.id, status: dd.status };
      if (dd.days !== null && dd.days !== undefined) dp.remaining_days = dd.days;
      track("detail_view", dp); }""",
)

# ------------------------------------------------------------------
# 6. item_delete：删除失败时不上报 status
# ------------------------------------------------------------------
rep(
    """    track("item_delete", { item_id: id, status: del ? del.status : null, age_days: del && del.createdAt ? Math.round((Date.now()-del.createdAt)/86400000) : 0 });""",
    """    // ⚠️ 禁上报 null：找不到该物品（删除失败）时不上报 status 字段，而不是上报 null（§12）
    const delp = { item_id: id, age_days: del && del.createdAt ? Math.round((Date.now()-del.createdAt)/86400000) : 0 };
    if (del) delp.status = del.status;
    track("item_delete", delp);""",
)

# ------------------------------------------------------------------
# 7. 布尔 → 字符型布尔（后台属性类型只有「字符、整数」）
# ------------------------------------------------------------------
rep(
    """  if (act === "toggle-notify"){ DB.notify = !DB.notify; save(DB); render(); track("notify_toggle", { enabled: DB.notify }); toast(DB.notify?"已开启到期提醒":"已关闭到期提醒"); return; }""",
    """  if (act === "toggle-notify"){ DB.notify = !DB.notify; save(DB); render(); track("notify_toggle", { enabled: String(!!DB.notify) }); toast(DB.notify?"已开启到期提醒":"已关闭到期提醒"); return; }""",
)

rep(
    """  if (act === "toggle-analytics"){ DB.analytics = !(DB.analytics !== false); save(DB); render(); track("analytics_toggle", { enabled: DB.analytics !== false }); toast(DB.analytics!==false?"已开启使用数据统计":"已关闭使用数据统计"); return; }""",
    """  if (act === "toggle-analytics"){ DB.analytics = !(DB.analytics !== false); save(DB); render(); track("analytics_toggle", { enabled: String(DB.analytics !== false) }); toast(DB.analytics!==false?"已开启使用数据统计":"已关闭使用数据统计"); return; }""",
)

rep(
    """    track("add_success", { category: payload.cat, has_open_date: !!payload.openDate, shelf_unit: payload.shelfUnit, is_expiring: false, editing: true });""",
    """    track("add_success", { category: payload.cat, has_open_date: String(!!payload.openDate), shelf_unit: payload.shelfUnit, is_expiring: "false", editing: "true" });""",
)

rep(
    """  track("add_success", { category: payload.cat, has_open_date: !!payload.openDate, shelf_unit: payload.shelfUnit, is_expiring: d.status !== "normal", editing: false });""",
    """  track("add_success", { category: payload.cat, has_open_date: String(!!payload.openDate), shelf_unit: payload.shelfUnit, is_expiring: String(d.status !== "normal"), editing: "false" });""",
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
print("✅ 原型（第六批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
