# -*- coding: utf-8 -*-
"""
第五批落地 · 自检同步（第七轮架构师报告）

  - DoD 21：导出顶层键集合加 analytics
  - 新增断言：连续录入模式(41) / item_count 剔 demo(42) / analytics 往返(43) /
             提醒总开关口径(44) / 半组整组清空(27) / 4 句逐字提示(5) /
             分类删除 toast 逐字(8) / 过期文案第三处(25) / 环形取舍(40) /
             埋点次数与新事件(28) / 备注收口(31)
  - 给既有等价断言补 【DoD N】 标记，把「DoD → 断言」对账从 19 条扩到 **DoD 1–44 逐条**
    （30/32/33/34 为真机 / 合规 / 网络类，列 MANUAL 白名单）
"""
import io, sys

P = "tools/selfcheck.js"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []

def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 1. 给既有等价断言补 DoD 标记
# ------------------------------------------------------------------
MARKERS = [
    ("check(\"0 件物品时首页为空态（首次打开场景）\"", "check(\"0 件物品时首页为空态（首次打开场景）【DoD 1】\""),
    ("check(\"首页渲染含关键元素：标题 / 三张统计卡 / 分类 chip / 物品卡\"", "check(\"首页渲染含关键元素：标题 / 三张统计卡 / 分类 chip / 物品卡【DoD 2】\""),
    ("check(\"开封后期限优先：最终到期日取较早者\"", "check(\"开封后期限优先：最终到期日取较早者【DoD 3】\""),
    ("check(\"生产日期不能晚于今天\"", "check(\"生产日期不能晚于今天【DoD 4】\""),
    ("check(\"录入路径二选一：半组数据被拦截（只填生产日期不填保质期）\"", "check(\"录入路径二选一：半组数据被拦截（只填生产日期不填保质期）【DoD 5】\""),
    ("check(\"保质期上限校验：>9999 与非整数均被拦截\"", "check(\"保质期上限校验：>9999 与非整数均被拦截【DoD 7】\""),
    ("check(\"分类删除守卫：默认分类不可删 / 有物品的自定义分类不可删 / 空分类可删\"", "check(\"分类删除守卫：默认分类不可删 / 有物品的自定义分类不可删 / 空分类可删【DoD 8】\""),
    ("check(\"阈值联动：阈值改 30 后 8 天变即将到期\"", "check(\"阈值联动：阈值改 30 后 8 天变即将到期【DoD 9】\""),
    ("check(\"删除物品 → 走产品删除流程，列表与统计同步减少\"", "check(\"删除物品 → 走产品删除流程，列表与统计同步减少【DoD 10】\""),
    ("check(\"扫描：同一物品同一档位只触发一次\"", "check(\"扫描：同一物品同一档位只触发一次【DoD 12】\""),
    ("check(\"提醒总开关关闭 → 不弹提示、角标归零，但 alerted 照常记录（重开不补发）\"", "check(\"提醒总开关关闭 → 不弹提示、角标归零，但 alerted 照常记录（重开不补发）【DoD 13】\""),
    ("check(\"清空数据后 items 归零、默认分类保留\"", "check(\"清空数据后 items 归零、默认分类保留【DoD 23】\""),
    ("check(\"「日期无效」的物品不计入任何统计卡、列表不出现超大天数、详情页显示日期无效\"", "check(\"「日期无效」的物品不计入任何统计卡、列表不出现超大天数、详情页显示日期无效【DoD 24】\""),
    ("check(\"过期文案两处语义一致：列表「N天前」/ 详情「已过期 N 天」\"", "check(\"过期文案两处语义一致：列表「N天前」/ 详情「已过期 N 天」【DoD 25】\""),
    ("check(\"添加页不渲染 TabBar（避免误触中央 FAB 清空已填表单）\"", "check(\"添加页不渲染 TabBar（避免误触中央 FAB 清空已填表单）【DoD 29】\""),
    ("check(\"save 后 localStorage 中存在可解析的完整数据\"", "check(\"save 后 localStorage 中存在可解析的完整数据【DoD 11】【DoD 31】\""),
]
for old, new in MARKERS:
    rep(old, new)

# ------------------------------------------------------------------
# 2. DoD 21：导出顶层键集合加 analytics
# ------------------------------------------------------------------
rep(
"""  const want = ["categories","dnd","exportedAt","items","notify","schemaVersion","threshold"].sort();""",
"""  const want = ["analytics","categories","dnd","exportedAt","items","notify","schemaVersion","threshold"].sort();"""
)

# ------------------------------------------------------------------
# 3. 新增断言 + 对账扩到 DoD 1–44
# ------------------------------------------------------------------
rep(
"""console.log("\\n【DoD → 断言 对账（防止「规则写了、验收没跟上」）】");

check("第三批 + 第四批的新增/修改 DoD 在自检里都有对应断言", () => {
  const src = fs.readFileSync(__filename, "utf8");
  const need = [6,11,14,15,16,17,18,19,20,21,22,26,27,28,35,36,37,38,39];
  const miss = need.filter(n => src.indexOf("【DoD " + n + "】") < 0);
  assert(miss.length === 0, "这些 DoD 在自检里没有断言标记：" + miss.join(", "));
});""",
"""console.log("\\n【第五批：连续录入模式 · 埋点口径 · 备份往返 · 半组迁移】");

check("连续录入模式：保存后停留添加页、分类预填、保质期只给建议不自动填【DoD 41】", () => {
  g.DB.items = [];
  g.DB.continuousMode = true;
  g.DB.lastCategory = "c_food";
  g.DB.lastShelfVal = null; g.DB.lastShelfUnit = "m";
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"第一件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  clearToasts();
  g.doSave();
  assert(g.UI.page === "add", "连续录入时应停留在添加页，实际 " + g.UI.page);
  assert(g.DB.items.length === 1, "物品应已保存");
  assert(g.UI.form.name === "", "连续录入应清空名称");
  assert(g.UI.form.prod === "" && g.UI.form.shelfVal === "", "连续录入应清空生产日期与保质期");
  assert(g.UI.form.cat === "c_food", "应预填上次的分类，实际 " + g.UI.form.cat);
  assert(g.UI.form.shelfVal === "", "保质期不得自动写入（只能给建议）");
  assert(g.UI.form.lastShelfText && g.UI.form.lastShelfText.indexOf("上次用") >= 0, "应给出来源可见的建议");
  assert(lastToast().indexOf("继续录入") >= 0, "toast 应说明继续录入，实际：" + lastToast());
  // 添加页应渲染出建议 + 「完成并返回首页」出口
  g.UI.page = "add";
  g.renderAdd();
  assert(viewport.innerHTML.indexOf("上次用") >= 0, "添加页应显示保质期建议");
  assert(viewport.innerHTML.indexOf("use-last-shelf") >= 0, "建议应可点击采用");
  assert(viewport.innerHTML.indexOf("完成并返回首页") >= 0, "缺少「完成并返回首页」出口");
  g.handleAction("finish-batch", { dataset:{} }, {});
  assert(g.UI.page === "home", "「完成并返回首页」应回到首页");
  // 建议要点击才填入
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"d", openDate:"", openVal:"",
                openUnit:"m", note:"", mode:"shelf", errors:{}, lastShelfText:"上次用：10 天（点击采用）" };
  g.handleAction("use-last-shelf", { dataset:{} }, {});
  assert(g.UI.form.shelfVal === "10", "点击建议后应填入保质期，实际 " + g.UI.form.shelfVal);
  // 关闭连续录入 → 保存回首页
  g.DB.continuousMode = false;
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"第二件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.doSave();
  assert(g.UI.page === "home", "关闭连续录入后应回首页");
  g.DB.continuousMode = true;
  g.DB.items = [];
});

check("埋点口径剔除示例数据：45 件示例不计入 item_count【DoD 42】", () => {
  g.DB.items = [{ id:"mine", name:"我的一件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.loadDemo();
  assert(g.DB.items.filter(x => x.demo === true).length === 45, "应有 45 件示例");
  g.track("probe_count", {});
  const last = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(last.item_count === 1, "item_count 应剔除 demo（期望 1），实际 " + last.item_count);
  g.DB.items = [];
});

check("「使用数据」开关可随备份往返：关闭后导出 → 读回仍为 false【DoD 43】", () => {
  g.DB.analytics = false;
  const raw = g.exportPayload();
  assert(JSON.parse(raw).analytics === false, "导出产物应含 analytics:false");
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", raw);
  const db = g.load();
  assert(db.analytics === false, "读回后 analytics 不应被默认值复位，实际 " + db.analytics);
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
  g.DB.analytics = true;
});

check("提醒总开关关闭：角标归零、提醒中心显示「已关闭到期提醒」、统计卡仍显示临期数【DoD 44】", () => {
  g.DB.items = [];
  g.DB.items.push({ id:"sw1", name:"开关件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -3)),
                    shelfVal:10, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  const stat = g.statCount("all","expiring") + g.statCount("all","expired");
  assert(stat === 1, "关闭前统计卡应有 1 件，实际 " + stat);
  g.DB.notify = false;
  assert(g.unreadAlerts().length === 0, "提醒关闭时角标应归零");
  g.UI.page = "alerts"; g.renderAlerts();
  assert(viewport.innerHTML.indexOf("已关闭到期提醒") >= 0, "提醒中心应显示「已关闭到期提醒」");
  assert(g.statCount("all","expiring") + g.statCount("all","expired") === 1, "统计卡不应受提醒开关影响");
  g.DB.notify = true;
  g.DB.items = [];
});

check("迁移：半组四种组合都整组清空，结果逐条满足 §7.1 组约束【DoD 27】", () => {
  const old = {
    schemaVersion: 1, threshold: 7, notify: true, dnd: false,
    categories: [{ id:"c_food", name:"食品", def:true, order:1 }],
    items: [
      { id:"h1", name:"半组A", cat:"c_food", prod:"2026-01-01", shelfVal:"", shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", createdAt:1 },
      { id:"h2", name:"半组B", cat:"c_food", prod:"", shelfVal:6, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", createdAt:2 },
      { id:"h3", name:"半组C", cat:"c_food", prod:"", shelfVal:"", shelfUnit:"d", openDate:"2026-01-01", openVal:"", openUnit:"m", createdAt:3 },
      { id:"h4", name:"半组D", cat:"c_food", prod:"", shelfVal:"", shelfUnit:"d", openDate:"", openVal:6, openUnit:"m", createdAt:4 }
    ]
  };
  const db = g.migrate(JSON.parse(JSON.stringify(old)));
  const bad = db.items.filter(it => {
    const shelfOK = it.prod !== "" && Number(it.shelfVal) > 0;
    const openOK = it.openDate !== "" && Number(it.openVal) > 0;
    return !(shelfOK || openOK);
  });
  assert(bad.length === 0, "迁移后仍存在非法半组：" + bad.map(x => x.name).join(","));
});

check("录入组半组拦截：4 句行内提示逐字一致【DoD 5】", () => {
  const cases = [
    { key:"shelf", expect:"已选生产日期，请同时填写保质期",
      form:{ prod:g.toISO(g.today()), shelfVal:"", openDate:"", openVal:"", mode:"shelf" } },
    { key:"prod",  expect:"已填写保质期，请同时选择生产日期",
      form:{ prod:"", shelfVal:"10", openDate:"", openVal:"", mode:"shelf" } },
    { key:"open",  expect:"已选开封日期，请同时填写开封后期限",
      form:{ prod:"", shelfVal:"", openDate:g.toISO(g.today()), openVal:"", mode:"open" } },
    { key:"open",  expect:"已填写开封后期限，请同时选择开封日期",
      form:{ prod:"", shelfVal:"", openDate:"", openVal:"12", mode:"open" } }
  ];
  for (const c of cases){
    g.DB.items = [];
    g.UI.page = "add"; g.UI.editingId = null;
    g.UI.form = Object.assign({ cat:"c_food", name:"X", shelfUnit:"d", openUnit:"m", note:"", errors:{} }, c.form);
    g.doSave();
    const msg = g.UI.form.errors[c.key];
    assert(msg === c.expect, "提示应为「" + c.expect + "」，实际「" + msg + "」");
    assert(g.DB.items.length === 0, "半组应被拦截，不得保存");
  }
});

check("分类删除守卫的 toast 逐字：某分类下还有 N 件物品，无法删除【DoD 8】", () => {
  g.DB.items = [{ id:"cat1", name:"有归属", cat:"c_user", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  if (!g.DB.categories.some(c => c.id === "c_user")) g.DB.categories.push({ id:"c_user", name:"自定义", def:false, order:9 });
  clearToasts();
  g.handleAction("del-cat", { dataset:{ id:"c_user" } }, {});
  assert(lastToast() === "该分类下还有 1 件物品，无法删除", "toast 逐字不符，实际：" + lastToast());
  assert(g.DB.items.length === 1, "不应删除任何物品");
  g.DB.items = [];
});

check("过期文案三处一致：列表「3天前」/ 详情副标题「已过期 3 天」/ 详情大数字「3天前」【DoD 25】", () => {
  g.DB.items = [{ id:"exp1", name:"过期件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -13)), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  const d = g.decorate(g.DB.items[0]);
  assert(d.days === -3, "剩余天数应为 -3，实际 " + d.days);
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  assert(viewport.innerHTML.indexOf("3<small>天前") >= 0, "列表卡应显示「3天前」");
  g.UI.detailId = "exp1"; g.renderDetail("exp1");
  const html = viewport.innerHTML;
  assert(html.indexOf("已过期 3 天") >= 0, "详情页副标题应为「已过期 3 天」");
  assert(html.indexOf("3<small>天前") >= 0, "详情页大数字应为「3天前」");
  g.UI.page = "home"; g.UI.detailId = null; g.DB.items = [];
});

check("详情页环形进度：剩余 ≥ 365 天 → 满环绿；已过期 → 0% 空环且环色红【DoD 40】", () => {
  g.DB.items = [{ id:"r1", name:"长保质期", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:1000, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.UI.detailId = "r1"; g.renderDetail("r1");
  assert(viewport.innerHTML.indexOf("#2E6B4E") >= 0, "长保质期物品应为绿色环（满环）");
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -1010));
  g.UI.detailId = "r1"; g.renderDetail("r1");
  assert(viewport.innerHTML.indexOf("#C0392B") >= 0, "已过期物品应为红色环（0% 空环）");
  assert(viewport.innerHTML.indexOf("已过期") >= 0, "中心/胶囊应标明已过期");
  g.UI.page = "home"; g.UI.detailId = null; g.DB.items = [];
});

check("埋点：此前从未上报的 filter_clear / category_create 现在会报，且各一次【DoD 28】", () => {
  const n0 = g.EVENT_LOG.length;
  g.handleAction("filter-cat", { dataset:{ id:"c_food" } }, {});
  g.handleAction("clear-filter", { dataset:{} }, {});
  const names = g.EVENT_LOG.slice(n0).map(e => e.name);
  assert(names.filter(n => n === "filter_tap").length === 1, "filter_tap 应恰好 1 次");
  assert(names.filter(n => n === "filter_clear").length === 1, "filter_clear 应恰好 1 次（规格有、原型从未上报）");
  sandbox.document.getElementById("newCatInput").value = "测试分类";
  const m0 = g.EVENT_LOG.length;
  g.handleAction("confirm-new-cat", { dataset:{} }, {});
  const mnames = g.EVENT_LOG.slice(m0).map(e => e.name);
  assert(mnames.filter(n => n === "category_create").length === 1, "category_create 应恰好 1 次");
  g.DB.categories = g.DB.categories.filter(c => c.name !== "测试分类");
});

check("备注字段收口：界面无备注输入框，落盘仍保留 note 键【DoD 31】", () => {
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"备注件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.renderAdd();
  assert(viewport.innerHTML.indexOf('id="noteInput"') < 0, "v1.0 不应出现备注输入框");
  g.doSave();
  const saved = JSON.parse(sandbox.localStorage.getItem("shelf-life-manager-v1"));
  assert("note" in saved.items[0], "落盘应保留 note 键");
  g.DB.items = [];
});

console.log("\\n【DoD → 断言 对账（防止「规则写了、验收没跟上」）】");

check("DoD 1–44 逐条对账：除人工验收项外，每条都有对应断言标记", () => {
  const src = fs.readFileSync(__filename, "utf8");
  const MANUAL = [30, 32, 33, 34];   // 真机 / 合规 / 网络类，只能人工验收
  const need = [];
  for (let n = 1; n <= 44; n++) if (MANUAL.indexOf(n) < 0) need.push(n);
  const miss = need.filter(n => src.indexOf("【DoD " + n + "】") < 0);
  assert(miss.length === 0, "这些 DoD 在自检里没有断言标记：" + miss.join(", "));
});"""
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
print("✅ 自检（第五批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
