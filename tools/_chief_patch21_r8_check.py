# -*- coding: utf-8 -*-
"""
第六批落地 · 自检同步（第七轮技术官报告）

新增/加强：
  · DoD 42 断言加强：home_view 的**三态计数也必须剔 demo**（§12 事件表写死「四个计数均已剔除」）
  · DoD 35 断言加强：**字段名集合**（每个事件的 payload key 必须在 §12 事件表登记）+ **禁上报 null**
  · 新增断言【DoD 46】：上报通道只用 `wx.reportEvent`（不得再出现已停止维护的 `wx.reportAnalytics`）
    + **布尔必须是字符型**（后台属性类型只有「字符、整数」，没有布尔型）
  · DoD 对账扩到 **1–47 逐条**
"""
import io, sys

P = "tools/selfcheck.js"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 1. DoD 42 断言加强：三态计数也剔 demo
# ------------------------------------------------------------------
rep(
    """check("埋点口径剔除示例数据：45 件示例不计入 item_count【DoD 42】", () => {
  g.DB.items = [{ id:"mine", name:"我的一件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.loadDemo();
  assert(g.DB.items.filter(x => x.demo === true).length === 45, "应有 45 件示例");
  g.track("probe_count", {});
  const last = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(last.item_count === 1, "item_count 应剔除 demo（期望 1），实际 " + last.item_count);
  g.DB.items = [];
});""",
    """check("埋点口径剔除示例数据：45 件示例不计入 item_count 与三态计数【DoD 42】", () => {
  g.DB.items = [{ id:"mine", name:"我的一件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.loadDemo();
  assert(g.DB.items.filter(x => x.demo === true).length === 45, "应有 45 件示例");
  g.track("probe_count", {});
  const last = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(last.item_count === 1, "item_count 应剔除 demo（期望 1），实际 " + last.item_count);
  // §12 home_view：item_count / expired / expiring / normal **四个计数均剔除 demo**
  // 示例数据里确有过期件与临期件（沙拉酱 -3 / 鲜鸡蛋 -8；纯牛奶 5 / 酸奶 3 等），故这条不是恒真
  const demoExpired = g.DB.items.filter(x => x.demo === true && g.decorate(x).status === "expired").length;
  const demoExpiring = g.DB.items.filter(x => x.demo === true && g.decorate(x).status === "expiring").length;
  assert(demoExpired > 0 && demoExpiring > 0, "示例数据应含过期件与临期件，否则本断言恒真");
  g.UI.catFilter = "all";
  g.trackHomeView();
  const hv = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(hv.expired === 0, "home_view.expired 应剔除 demo（期望 0），实际 " + hv.expired);
  assert(hv.expiring === 0, "home_view.expiring 应剔除 demo（期望 0），实际 " + hv.expiring);
  assert(hv.normal === 1, "home_view.normal 应剔除 demo（期望 1），实际 " + hv.normal);
  g.DB.items = [];
});""",
)

# ------------------------------------------------------------------
# 2. DoD 35 断言加强：字段名集合 + 禁 null
# ------------------------------------------------------------------
rep(
    """check("上报字段白名单：payload 不含任何用户自填字符串，分类参数必须是 ID【DoD 35】", () => {""",
    """check("上报字段白名单：payload 不含任何用户自填字符串，分类参数必须是 ID，字段名在 §12 表内且无 null【DoD 35】", () => {
  // §12 事件表登记的字段名（每个事件的 payload key 必须在表内，多一个少一个都算不合规）
  const ALLOWED_FIELDS = {
    home_view:         ["filter","expired","expiring","normal"],
    filter_tap:        ["filter_type","filter_value"],
    filter_clear:      ["from_filter"],
    bell_click:        ["unread_count"],
    alert_center_view: ["unread_count","expired","expiring"],
    ack_item:          ["item_id","bucket"],
    ack_all:           ["count"],
    add_start:         ["from","last_category"],
    add_success:       ["category","has_open_date","shelf_unit","is_expiring","editing"],
    add_fail:          ["fail_field"],
    detail_view:       ["item_id","remaining_days","status"],
    item_delete:       ["item_id","status","age_days"],
    category_create:   ["name_len"],
    threshold_change:  ["from","to"],
    notify_toggle:     ["enabled"],
    analytics_toggle:  ["enabled"],
    data_export:       ["count"],
    data_clear:        ["count"]
  };
  const COMMON_FIELDS = ["name","ts","session_id","device_id","item_count"];""",
)

rep(
    """    if (ev.name === "filter_tap"){
      assert(ev.filter_value === "c_user", "filter_value 应为分类 ID，实际 " + ev.filter_value);
    }
  }
});""",
    """    if (ev.name === "filter_tap"){
      assert(ev.filter_value === "c_user", "filter_value 应为分类 ID，实际 " + ev.filter_value);
    }
    // 禁上报 null：后台属性类型只有「字符、整数」，字段无值时应「不上报该字段」而不是上报 null
    for (const k of Object.keys(ev)){
      assert(ev[k] !== null, "事件 " + ev.name + " 的字段 " + k + " 上报了 null（应不上报该字段）");
    }
    // 字段名集合：不得出现 §12 事件表之外的字段
    const allowed = ALLOWED_FIELDS[ev.name];
    assert(allowed !== undefined, "事件 " + ev.name + " 不在 §12 事件表内");
    for (const k of Object.keys(ev)){
      assert(COMMON_FIELDS.indexOf(k) >= 0 || allowed.indexOf(k) >= 0,
             "事件 " + ev.name + " 出现 §12 事件表未登记的字段：" + k);
    }
  }
});""",
)

# ------------------------------------------------------------------
# 3. 新增断言【DoD 46】：上报通道与布尔形态
# ------------------------------------------------------------------
rep(
    """check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {""",
    """check("上报通道与形态：只用 wx.reportEvent，布尔必须是字符型【DoD 46】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // 注意：判据是「**没有调用**」——注释里可以、也应该出现这个接口名（说明它已废弃）
  assert(src.indexOf("wx.reportAnalytics(") < 0, "原型不得再调用已停止维护的 wx.reportAnalytics（基础库 2.31.1 起停维护）");
  assert(src.indexOf("wx.reportEvent(") > 0, "原型应调用 wx.reportEvent");
  // 触发一次真实的保存 + 一次开关切换，覆盖全部布尔字段的调用点
  const wasNotify = g.DB.notify;
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"布尔形态件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.doSave();
  g.handleAction("toggle-notify", { dataset:{} }, {});
  g.DB.notify = wasNotify;
  const BOOL_FIELDS = ["enabled","has_open_date","is_expiring","editing"];
  let checked = 0;
  for (const ev of g.EVENT_LOG){
    for (const k of Object.keys(ev)){
      const v = ev[k];
      assert(typeof v !== "boolean", "事件 " + ev.name + "." + k + " 上报了真 boolean（后台属性类型无布尔型）");
      if (BOOL_FIELDS.indexOf(k) >= 0){
        assert(v === "true" || v === "false", "事件 " + ev.name + "." + k + " 应为字符型布尔，实际 " + JSON.stringify(v));
        checked++;
      }
    }
  }
  assert(checked > 0, "应至少检查到一个布尔字段（否则本断言恒真）");
  g.DB.items = g.DB.items.filter(x => x.name !== "布尔形态件");
});

check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {""",
)

# ------------------------------------------------------------------
# 4. DoD 对账扩到 1–47
# ------------------------------------------------------------------
rep(
    """check("DoD 1–45 逐条对账：除人工验收项外，每条都有对应断言标记", () => {""",
    """check("DoD 1–47 逐条对账：除人工验收项外，每条都有对应断言标记", () => {""",
)

rep(
    """  for (let n = 1; n <= 45; n++) if (MANUAL.indexOf(n) < 0) need.push(n);""",
    """  for (let n = 1; n <= 47; n++) if (MANUAL.indexOf(n) < 0) need.push(n);""",
)

# DoD 47 = 小程序端首帧「加载态 ≠ 空态」—— H5 原型是同步读 localStorage，没有加载态，只能人工/真机验收
rep(
    """  const MANUAL = [30, 32, 33, 34];   // 真机 / 合规 / 网络类，只能人工验收""",
    """  const MANUAL = [30, 32, 33, 34, 47];   // 真机 / 合规 / 网络类，只能人工验收（47 = 小程序端首帧加载态）""",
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
print("✅ 自检（第六批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
