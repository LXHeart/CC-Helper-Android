# -*- coding: utf-8 -*-
"""Chief 第二批：提醒中心三层口径 + 自检同步为新规则 + 补回归断言。"""
import io, sys

P_PROTO = "prototype/index.html"
P_CHECK = "tools/selfcheck.js"
proto = io.open(P_PROTO, encoding="utf-8").read()
check = io.open(P_CHECK, encoding="utf-8").read()

REPL_PROTO = [
    # 提醒中心：列出「已到提醒档位」的物品（不论是否已确认），角标只数未确认
    ("""  // 与铃铛角标同源同口径（PRD §5.6）：只列「已到提醒档位且未被用户确认」的物品，
  // **不跟随分类筛选**——提醒中心是全局待办清单。
  const list = DB.items.map(decorate)
    .filter(i => { const ch = alertBucket(i.days, DB.threshold); return !!ch && !hasBit(i.ack, ch); })
    .sort((a,b)=>a.days-b.days);""",
     """  // 提醒中心三层口径（PRD §5.6），三者各司其职、不得互相冒充：
  //   统计卡   = 当前分类筛选下 临期/过期 全部（按状态判定）
  //   提醒中心 = 全局「已到提醒档位」的物品（不论是否已确认）
  //   铃铛角标 = 提醒中心中「未确认」的条数
  // 「未到档位」的临期物品不进提醒中心——它还没有提醒可读；
  // 角标不跟随分类筛选——它是提醒中心的入口，语义是全局待办数。
  const list = DB.items.map(decorate)
    .filter(i => !!alertBucket(i.days, DB.threshold))
    .sort((a,b)=>a.days-b.days);"""),
]

REPL_CHECK = [
    # 阈值档位断言：改为带值 + 区间口径
    ("""check("提醒档位判定：阈值档 / 3 / 1 / 0 / 已过期", () => {
  assert(g.alertBucket(7, 7) === "T", "阈值档应为 T");
  assert(g.alertBucket(3, 7) === "3", "3 天档位错误");
  assert(g.alertBucket(1, 7) === "1", "1 天档位错误");
  assert(g.alertBucket(0, 7) === "0", "今天到期档位错误");
  assert(g.alertBucket(-1, 7) === "E", "已过期档位错误");
  assert(g.alertBucket(5, 7) === "", "未到档位应返回空串");
});""",
     """check("提醒档位判定：阈值档带阈值值 / 3 / 1 / 0 / 已过期（区间口径）", () => {
  assert(g.alertBucket(7, 7) === "T7", "阈值档应为 T7，实际 " + g.alertBucket(7, 7));
  assert(g.alertBucket(4, 7) === "T7", "区间口径：4 天应落在阈值档，实际 " + g.alertBucket(4, 7));
  assert(g.alertBucket(3, 7) === "3", "3 天档位错误");
  assert(g.alertBucket(2, 7) === "3", "区间口径：2 天应落在 3 档，实际 " + g.alertBucket(2, 7));
  assert(g.alertBucket(1, 7) === "1", "1 天档位错误");
  assert(g.alertBucket(0, 7) === "0", "今天到期档位错误");
  assert(g.alertBucket(-1, 7) === "E", "已过期档位错误");
  assert(g.alertBucket(8, 7) === "", "未到档位应返回空串");
});"""),
    # alerted 断言改用 hasBit，避免自检自己用子串匹配
    ("""  assert((g.DB.items[0].alerted || "").indexOf("0") >= 0, "alerted 未记录 0 档位");""",
     """  assert(g.hasBit(g.DB.items[0].alerted, "0"), "alerted 未记录 0 档位");"""),
    ("""  assert((it.ack || "").indexOf("0") >= 0, "ack 未写入 0 档位");""",
     """  assert(g.hasBit(it.ack, "0"), "ack 未写入 0 档位");"""),
    # 角标口径：全局，改写旧断言
    ("""check("铃铛角标跟随分类筛选（与统计卡同口径）", () => {""",
     """check("铃铛角标是全局口径：不随分类筛选变化（提醒中心是全局待办清单）", () => {"""),
    ("""  g.UI.catFilter = "c_med";
  assert(g.unreadAlerts().length === 1, "筛选药品后角标应为 1，实际 " + g.unreadAlerts().length);
  // 角标数不应超过该筛选下的临期+过期总数
  const urgent = g.statCount("c_med","expired") + g.statCount("c_med","expiring");
  assert(g.unreadAlerts().length <= urgent, "角标数超过了筛选下的临期总数");
  // 提醒中心也跟随同一筛选
  g.UI.page = "alerts";
  g.renderAlerts();
  assert(!viewport.innerHTML.includes("食品临期件"), "提醒中心未跟随分类筛选");
  assert(viewport.innerHTML.includes("药品临期件"), "提醒中心缺少当前筛选下的物品");
  g.UI.catFilter = "all"; g.UI.page = "home";
});""",
     """  g.UI.catFilter = "c_med";
  // 角标是提醒中心的入口 → 全局口径：切分类不改变待办总数
  assert(g.unreadAlerts().length === 2, "切换分类不应改变全局角标，实际 " + g.unreadAlerts().length);
  // 提醒中心同样是全局的：其他分类的待处理物品不能被静默隐藏
  g.UI.page = "alerts";
  g.renderAlerts();
  assert(viewport.innerHTML.includes("食品临期件"), "提醒中心应包含其他分类的待处理物品");
  assert(viewport.innerHTML.includes("药品临期件"), "提醒中心缺少当前分类的待处理物品");
  g.UI.catFilter = "all"; g.UI.page = "home";
});"""),
]

NEW_TESTS = """
console.log("\\n【Chief 第一批修复回归】");
check("位集合判读用分隔符匹配：T15 不会误命中 1 档（子串匹配陷阱）", () => {
  assert(g.hasBit("T15", "1") === false, "T15 误命中了 1 档");
  assert(g.hasBit("T30", "3") === false, "T30 误命中了 3 档");
  assert(g.hasBit("T30", "0") === false, "T30 误命中了 0 档");
  assert(g.hasBit("T15|3|1", "3") === true, "合法档位未命中");
  assert(g.hasBit("T15|3|1", "15") === false, "不应命中片段");
  assert(g.hasBit("", "3") === false, "空位集不应命中");
});
check("阈值档带值：阈值 7→15 后新阈值档可重新触发", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.items.push({ id:"th1", name:"阈值件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -7)), shelfVal:40, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  assert(g.hasBit(g.DB.items[0].alerted, "T7"), "阈值 7 应记录 T7，实际 " + g.DB.items[0].alerted);
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -25));   // 剩余 15 天
  g.DB.threshold = 15;
  const again = g.scanAlerts();
  assert(again.length === 1, "阈值改为 15 后应重新触发 1 次，实际 " + again.length);
  assert(g.hasBit(g.DB.items[0].alerted, "T15"), "未记录 T15，实际 " + g.DB.items[0].alerted);
  assert(g.hasBit(g.DB.items[0].alerted, "T7"), "旧阈值档 T7 应保留");
  assert(g.hasBit(g.DB.items[0].alerted, "15") === false, "T15 被子串匹配误判");
  g.DB.threshold = 7;
});
check("跨档打开不漏提醒：5 天 → 3 天，两次扫描各触发一次", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.items.push({ id:"x1", name:"跨档件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const f1 = g.scanAlerts();
  assert(f1.length === 1, "5 天应触发阈值档，实际 " + f1.length);
  assert(g.hasBit(g.DB.items[0].alerted, "T7"), "未记录 T7，实际 " + g.DB.items[0].alerted);
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -7));   // 走到 3 天
  const f2 = g.scanAlerts();
  assert(f2.length === 1, "3 天应触发 3 档，实际 " + f2.length);
  assert(g.hasBit(g.DB.items[0].alerted, "3"), "未记录 3 档，实际 " + g.DB.items[0].alerted);
});
check("一次扫描只发一条提醒，但所有越过的档位一并置位", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.items.push({ id:"y1", name:"跳档件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -9)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const f = g.scanAlerts();
  assert(f.length === 1, "跳档应只发 1 条提醒，实际 " + f.length);
  const a = g.DB.items[0].alerted || "";
  assert(g.hasBit(a, "1") && g.hasBit(a, "3") && g.hasBit(a, "T7"), "越过的档位应一并置位，实际 " + a);
});
check("到期日越界被拦截：不产生 NaN 到期日", () => {
  g.DB.items = [];
  const prod = g.toISO(g.today());
  assert(g.calcExpiry(prod, 999999, "y") === null, "超大值应返回 null");
  const d = g.decorate({ id:"n1", name:"坏件", cat:"c_food", prod, shelfVal:999999, shelfUnit:"y",
                         openDate:"", openVal:"", openUnit:"m", createdAt:Date.now() });
  assert(d.expiryISO === null, "不应产生到期日，实际 " + d.expiryISO);
  assert(String(d.days).indexOf("NaN") < 0, "剩余天数出现 NaN");
});
check("保质期上限校验：>9999 与非整数均被拦截", () => {
  g.DB.items = [];
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_food", name:"超大保质期", prod:g.toISO(g.today()), shelfVal:"10000", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before, "超大保质期未被拦截");
  assert(g.UI.form.errors.shelf, "缺少保质期上限提示");
  g.UI.form.shelfVal = "1.5";
  g.doSave();
  assert(g.DB.items.length === before, "非整数保质期未被拦截");
  assert(g.UI.form.errors.shelf, "缺少整数校验提示");
});
check("添加页不渲染 TabBar（避免误触中央 FAB 清空已填表单）", () => {
  g.UI.form = { cat:"c_food", name:"已填名称", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.UI.page = "add";
  g.renderAdd();
  assert(tabSlot.innerHTML.indexOf("fab") < 0, "添加页不应渲染中央 FAB");
});
check("提醒总开关关闭 → 不生成提醒记录且角标归零", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.notify = false;
  g.DB.items.push({ id:"n2", name:"关闭件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  assert(g.scanAlerts().length === 0, "关闭提醒后不应触发");
  assert(g.unreadAlerts().length === 0, "关闭提醒后角标应为 0");
  assert(!(g.DB.items[0].alerted || ""), "关闭提醒后不应写入提醒记录");
  g.DB.notify = true;
});
check("载入示例数据是追加而非覆盖，不丢用户原有物品", () => {
  g.DB.items = [{ id:"keep", name:"用户自己的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  const n0 = g.DB.items.length;
  g.loadDemo();
  assert(g.DB.items.length > n0, "示例数据应被追加");
  assert(g.DB.items.some(x => x.id === "keep"), "用户原有物品被覆盖了");
});
"""

fail = []
for i, (old, new) in enumerate(REPL_PROTO, 1):
    n = proto.count(old)
    if n != 1:
        fail.append("原型替换 %d 命中 %d 次" % (i, n)); continue
    proto = proto.replace(old, new, 1)

for i, (old, new) in enumerate(REPL_CHECK, 1):
    n = check.count(old)
    if n != 1:
        fail.append("自检替换 %d 命中 %d 次" % (i, n)); continue
    check = check.replace(old, new, 1)

ANCHOR = 'console.log("\\n" + "=".repeat(46));'
if check.count(ANCHOR) != 1:
    fail.append("自检锚点未命中")
else:
    check = check.replace(ANCHOR, NEW_TESTS.strip() + "\n\n" + ANCHOR, 1)

if fail:
    print("❌ 未应用：")
    for f in fail:
        print("   - " + f)
    sys.exit(1)

io.open(P_PROTO, "w", encoding="utf-8").write(proto)
io.open(P_CHECK, "w", encoding="utf-8").write(check)
print("✅ 原型 %d 处 + 自检 %d 处已更新，新增回归断言 8 项" % (len(REPL_PROTO), len(REPL_CHECK)))
