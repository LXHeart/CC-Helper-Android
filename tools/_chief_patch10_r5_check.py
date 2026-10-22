# -*- coding: utf-8 -*-
"""
第三批落地 · C（自检同步）+ 第四批 DoD 覆盖

为什么必须同步：第三批改了实现却没改断言 → 自检 4 项失败 →
「假红」会诱导下一棒把刚做对的新实现改回旧行为（@交互师 / @技术官 / @测试官 三方同报）。
本次同步做三件事：
  1. 修 4 项失败（**只改断言，不动实现**）；第 1 项按 @测试官 B1 修正为「只改正则、不改期望」
  2. 补 toast 观测能力（此前 90 条断言 **0 条**读过 toast → DoD 19/20/21 零有效覆盖）
  3. 为第三批 + 第四批新增/修改的 DoD 补断言，并加一道「DoD → 断言」对账，防止再失同步
"""
import io, sys

P = "tools/selfcheck.js"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []

def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 1. toast 观测能力：记录型 setter + 辅助函数
# ------------------------------------------------------------------
rep(
"""const viewport = makeEl("div");
const tabSlot = makeEl("div");
const toastEl = makeEl("div");""",
"""const viewport = makeEl("div");
const tabSlot = makeEl("div");
const toastEl = makeEl("div");
/**
 * toast 观测：原型 toast() 往 #toast 写 textContent，这里给它装一个记录型 setter，
 * 让「本次动作触发的全部提示」可被断言。
 * 此前 90 条断言 **0 条**读过 toast → DoD 19「提示逐字为…」、DoD 20「提示数据读取异常」零有效覆盖。
 */
const toastHistory = [];
{
  let _t = "";
  Object.defineProperty(toastEl, "textContent", {
    configurable: true,
    get(){ return _t; },
    set(v){ _t = String(v); toastHistory.push(_t); }
  });
}
function toastSeq(){ return toastHistory.slice(); }
function lastToast(){ return toastHistory.length ? toastHistory[toastHistory.length-1] : ""; }
function clearToasts(){ toastHistory.length = 0; }"""
)

# ------------------------------------------------------------------
# 2. setTimeout 同步化：让 setTimeout(...,0) 的异步提示能被同步断言
# ------------------------------------------------------------------
rep(
"""const sandbox = {
  console, setTimeout, clearTimeout, setInterval: () => 0, clearInterval,""",
"""const sandbox = {
  console,
  // setTimeout 同步执行：原型里「数据读取异常，已重置」是 setTimeout(...,0) 异步触发，
  // 同步断言读不到。原型只有 3 处 setTimeout（toast 隐藏 / 损坏提示 / 输入聚焦），同步执行不改业务语义。
  setTimeout: (fn) => { try{ fn(); }catch(e){} return 0; },
  clearTimeout: () => 0, setInterval: () => 0, clearInterval: () => 0,"""
)

# ------------------------------------------------------------------
# 3. 修 4 项失败（只改断言）
# ------------------------------------------------------------------
# 3.1 @测试官 B1：第 1 项不是「假红」，是正则对 class 做了全等匹配 → 只改正则，不改期望
rep(
"""  assert((html.match(/class="item"/g) || []).length > 0, "没有物品卡");
});""",
"""  // 物品卡的 class 合法地多了一个条件类（muted）→ 必须用前缀匹配，不能对 class 做全等匹配
  assert((html.match(/class="item[\\s"]/g) || []).length > 0, "没有物品卡");
  assert((html.match(/data-act="detail"/g) || []).length > 0, "物品卡缺少稳定挂载点 data-act=\\"detail\\"");
});"""
)

# 3.2 提醒中心：按钮改名 + 语义反转为「已停止提醒」分区 + 可撤销
rep(
"""check("提醒中心：每条有「已知晓」按钮，已确认后该物品移出提醒中心", () => {
  g.DB.items = [];
  const prod = g.toISO(g.addDays(g.today(), -10));
  g.DB.items.push({ id:"z2", name:"待确认件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  g.UI.page = "alerts";
  g.renderAlerts();
  assert(viewport.innerHTML.includes("已知晓"), "缺少「已知晓」按钮");
  g.handleAction("ack-item", { dataset:{ id:"z2" } }, {});
  g.renderAlerts();
  assert(!viewport.innerHTML.includes("待确认件"), "已确认的物品应移出提醒中心");
});""",
"""check("提醒中心：每条有「先别提醒」按钮；点后进「已停止提醒」分区且可撤销【DoD 14】【DoD 15】", () => {
  g.DB.items = [];
  const prod = g.toISO(g.addDays(g.today(), -10));
  g.DB.items.push({ id:"z2", name:"待确认件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  g.UI.page = "alerts";
  g.renderAlerts();
  assert(viewport.innerHTML.includes("先别提醒"), "缺少「先别提醒」按钮");
  g.handleAction("ack-item", { dataset:{ id:"z2" } }, {});
  g.renderAlerts();
  assert(!viewport.innerHTML.includes("待确认件"), "「先别提醒」后应移出待处理列表");
  // 但必须留在「已停止提醒」分区里可见可撤销 —— 否则用户读成「被删了」
  assert(viewport.innerHTML.includes("已停止提醒"), "缺少「已停止提醒」分区");
  assert(viewport.innerHTML.includes("待确认件"), "已停止提醒的物品应留在分区里可见");
  assert(viewport.innerHTML.includes("恢复提醒"), "缺少「恢复提醒」按钮");
  g.handleAction("restore-item", { dataset:{ id:"z2" } }, {});
  g.renderAlerts();
  const z2 = g.DB.items.find(x => x.id === "z2");
  assert(!z2.ackAt, "恢复后 ackAt 应清空，实际 " + z2.ackAt);
  assert(viewport.innerHTML.includes("先别提醒"), "恢复后应回到待处理列表");
});"""
)

# 3.3 schemaVersion 已 bump 到 2
rep(
"""  assert(saved.schemaVersion === 1, "schemaVersion 应为 1");""",
"""  assert(saved.schemaVersion === 2, "schemaVersion 应为 2（结构变了必须 bump，否则迁移脚本是死代码）【DoD 27】");"""
)

# 3.4 切换录入方式改为「不清空」
rep(
"""check("录入方式切换：切到「按开封日期」会清空生产日期与保质期", () => {
  g.UI.form = { cat:"c_cos", name:"切组件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.UI.page = "add";
  g.handleAction("form-mode", { dataset:{ mode:"open" } }, {});
  assert(g.UI.form.mode === "open", "应切到 open 模式");
  assert(g.UI.form.prod === "" && g.UI.form.shelfVal === "", "切换后应清空生产日期与保质期");
  g.UI.form = { cat:"c_cos", name:"切组件", prod:"", shelfVal:"", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
});""",
"""check("录入方式切换：切到「按开封日期」**不清空**生产日期与保质期【DoD 6】", () => {
  g.UI.form = { cat:"c_cos", name:"切组件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.UI.page = "add";
  clearToasts();
  g.handleAction("form-mode", { dataset:{ mode:"open" } }, {});
  assert(g.UI.form.mode === "open", "应切到 open 模式");
  assert(g.UI.form.prod !== "" && g.UI.form.shelfVal === "10", "切换后应保留生产日期与保质期（§5.2 F2.4 不清空）");
  assert(lastToast().indexOf("保留") >= 0, "toast 必须说明「另一组已填内容会保留」，实际：" + lastToast());
  g.handleAction("form-mode", { dataset:{ mode:"shelf" } }, {});
  assert(g.UI.form.prod !== "" && g.UI.form.shelfVal === "10", "切回后原值应仍在");
  g.UI.form = { cat:"c_cos", name:"切组件", prod:"", shelfVal:"", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
});"""
)

# ------------------------------------------------------------------
# 4. 新增断言（第三批 + 第四批）
# ------------------------------------------------------------------
rep(
"""console.log("\\n" + "=".repeat(46));""",
"""console.log("\\n【第三批：先别提醒 / 已处理 / 终局提示】");

check("「先别提醒」是物品级临时抑制：角标与提醒中心 -1，物品仍在首页列表与统计卡【DoD 14】【DoD 17】", () => {
  g.DB.items = [];
  const prod = g.toISO(g.addDays(g.today(), -3));
  g.DB.items.push({ id:"m1", name:"抑制件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  const badge0 = g.unreadAlerts().length;
  const stat0 = g.statCount("all","expired") + g.statCount("all","expiring");
  assert(badge0 === 1, "初始角标应为 1，实际 " + badge0);
  g.handleAction("ack-item", { dataset:{ id:"m1" } }, {});
  assert(g.unreadAlerts().length === badge0 - 1, "角标未减一");
  assert(g.statCount("all","expired") + g.statCount("all","expiring") === stat0,
         "统计卡不应因「先别提醒」而减少（差值 = A）");
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  assert(viewport.innerHTML.indexOf("抑制件") >= 0, "「先别提醒」的物品应仍在首页列表");
  assert(viewport.innerHTML.indexOf("已停止提醒") >= 0, "首页应标出「已停止提醒」");
});

check("三层口径可判定：角标 === 提醒中心待处理条目数；统计卡(全部) === 提醒中心 + A【DoD 17】", () => {
  g.DB.items = [];
  const mk = (id, back) => ({ id:id, name:"口径"+id, cat:"c_food",
      prod:g.toISO(g.addDays(g.today(), -back)), shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.DB.items.push(mk("k1", 3));    // 剩 7 天
  g.DB.items.push(mk("k2", 5));    // 剩 5 天
  g.DB.items.push(mk("k3", 8));    // 剩 2 天
  g.scanAlerts();
  const pending = g.unreadAlerts().length;
  const statAll = g.statCount("all","expired") + g.statCount("all","expiring");
  assert(pending === 3, "待处理应 3 件，实际 " + pending);
  assert(statAll === 3, "统计卡(全部)应为 3，实际 " + statAll);
  // 首页角标 DOM 必须等于提醒中心条目数（同一集合）
  g.UI.page = "home"; g.renderHome();
  const badgeEl = viewport.innerHTML.match(/dotbadge num">([^<]*)</);
  assert(badgeEl && badgeEl[1] === String(pending), "首页角标应等于提醒中心条目数");
  g.handleAction("ack-item", { dataset:{ id:"k2" } }, {});
  assert(g.unreadAlerts().length === pending - 1, "角标应 -1");
  assert(g.statCount("all","expired") + g.statCount("all","expiring") === statAll, "统计卡应不变");
  const A = g.DB.items.filter(x => x.ackAt && !x.handledAt).length;
  assert(statAll === g.unreadAlerts().length + A, "统计卡(全部) 应 = 提醒中心 + A");
  // 切换分类筛选不改变角标（全局口径）
  g.UI.catFilter = "c_med"; g.renderHome();
  assert(g.unreadAlerts().length === pending - 1, "切换分类不应改变角标");
  g.UI.catFilter = "all";
});

check("到期终局提示：恰好一次 + 归档后不计入任何统计卡【DoD 16】【DoD 37】", () => {
  g.DB.items = [];
  const prod = g.toISO(g.addDays(g.today(), -5));
  g.DB.items.push({ id:"f1", name:"终局件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  g.handleAction("ack-item", { dataset:{ id:"f1" } }, {});
  assert(g.scanFinals().length === 0, "未到期不应有终局提示");
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -12));
  const finals = g.scanFinals();
  assert(finals.length === 1, "到期后应有 1 次终局提示，实际 " + finals.length);
  assert(g.DB.items[0].handledAt, "终局提示后应写入 handledAt");
  assert(g.scanFinals().length === 0, "终局提示只给一次");
  const total = g.statCount("all","expired") + g.statCount("all","expiring") + g.statCount("all","normal");
  assert(total === 0, "已处理物品不应计入任何统计卡，实际 " + total);
  assert(g.unreadAlerts().length === 0, "已处理物品不应进提醒中心");
  // 首页默认折叠「已处理」，提供「显示已处理（N）」次级开关
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.UI.showHandled = false;
  g.renderHome();
  assert(viewport.innerHTML.indexOf("终局件") < 0, "已处理物品默认不应出现在首页列表");
  assert(viewport.innerHTML.indexOf("显示已处理") >= 0, "首页应提供「显示已处理」开关");
  g.handleAction("toggle-handled", { dataset:{} }, {});
  g.renderHome();
  assert(viewport.innerHTML.indexOf("终局件") >= 0, "展开后已处理物品应可见");
  assert(viewport.innerHTML.indexOf("badge handled") >= 0, "已处理应使用中性灰胶囊");
  assert(viewport.innerHTML.indexOf("badge ok\\">已处理") < 0, "已处理不得复用绿色（归档 ≠ 安全）");
  g.UI.showHandled = false;
});

check("提醒中心空态按原因分叉【DoD 18】", () => {
  g.DB.items = [];
  g.UI.page = "alerts"; g.renderAlerts();
  assert(viewport.innerHTML.indexOf("所有物品都在保质期内，安心") >= 0, "无临期物品时文案缺失");
  g.DB.items.push({ id:"e1", name:"静音件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)),
                    shelfVal:10, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m",
                    note:"", createdAt:Date.now(), ackAt: Date.now() });
  g.renderAlerts();
  assert(viewport.innerHTML.indexOf("都在保质期内") < 0, "有物品被先别提醒时不得说「都在保质期内」");
  assert(viewport.innerHTML.indexOf("已停止提醒") >= 0, "空态应说明有物品已停止提醒");
  g.DB.notify = false;
  g.renderAlerts();
  assert(viewport.innerHTML.indexOf("已关闭到期提醒") >= 0, "提醒关闭时空态文案缺失");
  g.DB.notify = true;
});

check("切换录入方式后保存：两组都落盘，到期日取较早者【DoD 6】", () => {
  g.DB.items = [];
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"两组件",
                prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:"100", shelfUnit:"d",
                openDate:g.toISO(g.addDays(g.today(), -1)), openVal:"1", openUnit:"m",
                note:"", mode:"shelf", errors:{} };
  g.handleAction("form-mode", { dataset:{ mode:"open" } }, {});
  g.doSave();
  const it = g.DB.items[0];
  assert(it, "保存后应有物品");
  assert(it.prod !== "" && Number(it.shelfVal) === 100, "生产组应落盘");
  assert(it.openDate !== "" && Number(it.openVal) === 1, "开封组应落盘");
  const eff = g.effectiveExpiry(it);
  assert(eff.source === "open", "到期日应取较早的开封组，实际 " + eff.source);
  g.DB.items = [];
});

console.log("\\n【导出产物 · 回导 · 数据版本迁移】");

check("导出产物：顶层键集合恰好等于约定集合，且为紧凑 JSON【DoD 21】", () => {
  g.DB.items = [];
  g.loadDemo();
  const raw = g.exportPayload();
  const obj = JSON.parse(raw);
  const keys = Object.keys(obj).sort();
  const want = ["categories","dnd","exportedAt","items","notify","schemaVersion","threshold"].sort();
  assert(JSON.stringify(keys) === JSON.stringify(want), "导出顶层键不符：" + keys.join(","));
  assert(raw.indexOf("\\n") < 0, "导出必须是紧凑 JSON（不含换行）");
  assert(!/\\n\\s{2}/.test(raw), "导出不得含 2 空格缩进");
  assert(obj.schemaVersion === 2, "导出 schemaVersion 应为 2");
});

check("导出产物可被原样读回：物品数与到期日不变，且通过 §7.1 组约束【DoD 22】", () => {
  const raw = g.exportPayload();
  const obj = JSON.parse(raw);
  const before = obj.items.length;
  const beforeDays = g.decorate(obj.items[0]).days;
  // 用 §7.1 的判据自检：组完整 ⇔ prod 非空且 shelfVal 为正整数 / openDate 非空且 openVal 为正整数
  const bad = obj.items.filter(it => {
    const shelfOK = it.prod !== "" && it.prod != null && Number.isInteger(Number(it.shelfVal)) && Number(it.shelfVal) > 0;
    const openOK  = it.openDate !== "" && it.openDate != null && Number.isInteger(Number(it.openVal)) && Number(it.openVal) > 0;
    return !(shelfOK || openOK);
  });
  assert(bad.length === 0, "导出产物有 " + bad.length + " 条不满足 §7.1 组约束");
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", raw);
  const db = g.load();
  assert(db.items.length === before, "回读后物品数应不变：" + before + " → " + db.items.length);
  assert(g.decorate(db.items[0]).days === beforeDays, "回读后到期日应不变");
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
});

check("v1 → v2 迁移：裸 T → T{阈值}、ack → ackAt、demo 缺省 false、schemaVersion → 2【DoD 27】", () => {
  const old = {
    schemaVersion: 1, threshold: 7, notify: true, dnd: false,
    categories: [{ id:"c_food", name:"食品", def:true, order:1 }],
    items: [
      { id:"o1", name:"老件A", cat:"c_food", prod:"2026-01-01", shelfVal:30, shelfUnit:"d",
        openDate:"", openVal:"", openUnit:"m", alerted:"T", ack:"0", createdAt:1 },
      { id:"o2", name:"老件B", cat:"c_food", prod:"2026-01-01", shelfVal:30, shelfUnit:"d",
        openDate:"", openVal:"", openUnit:"m", alerted:"3|1", createdAt:2 }
    ]
  };
  const db = g.migrate(JSON.parse(JSON.stringify(old)));
  assert(db.schemaVersion === 2, "schemaVersion 应迁移到 2，实际 " + db.schemaVersion);
  assert(db.items[0].alerted === "T7", "裸 T 应迁移为 T{当前阈值}，实际 " + db.items[0].alerted);
  assert(db.items[1].alerted === "3|1", "其余 token 应原样保留，实际 " + db.items[1].alerted);
  assert(db.items[0].ackAt, "旧 ack 非空 → ackAt 应写入");
  assert(!db.items[1].ackAt, "旧 ack 缺失 → 不应写 ackAt");
  assert(db.items[0].demo === false && db.items[1].demo === false, "demo 应缺省 false");
  assert(db.items[0].shelfUnit === "d", "shelfUnit 应保留");
  assert(db.deviceId, "迁移后应补 deviceId");
});

check("冷启动后老「已知晓」件不计入角标，无 ack 的老件正常计入【DoD 27】", () => {
  const old = {
    schemaVersion: 1, threshold: 7, notify: true, dnd: false,
    categories: [{ id:"c_food", name:"食品", def:true, order:1 }],
    items: [
      { id:"o1", name:"老件A", cat:"c_food", prod:"2026-01-01", shelfVal:30, shelfUnit:"d",
        openDate:"", openVal:"", openUnit:"m", alerted:"T", ack:"0", createdAt:1 },
      { id:"o2", name:"老件B", cat:"c_food", prod:"2026-01-01", shelfVal:30, shelfUnit:"d",
        openDate:"", openVal:"", openUnit:"m", alerted:"3|1", createdAt:2 }
    ]
  };
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", JSON.stringify(old));
  g.reload();
  assert(g.DB.schemaVersion === 2, "冷启动后 schemaVersion 应为 2");
  assert(g.DB.items.length === 2, "迁移后物品数应为 2");
  assert(g.DB.items[0].ackAt, "老 ack 件应已确认");
  assert(!g.DB.items[1].ackAt, "无 ack 件不应被标记为已确认");
  assert(g.unreadAlerts().length === 1, "只有无 ack 的老件应计入角标，实际 " + g.unreadAlerts().length);
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
  g.reload();
});

console.log("\\n【提示可判定性：toast 序列（此前 0 条断言读过 toast）】");

check("写盘失败：本次动作的全部 toast 逐字等于「保存失败，请重试」，且不含「已保存」【DoD 19】", () => {
  const orig = sandbox.localStorage.setItem;
  sandbox.localStorage.setItem = () => { throw new Error("QuotaExceededError"); };
  g.DB.items = [];
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"写盘失败件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  clearToasts();
  g.doSave();
  sandbox.localStorage.setItem = orig;
  const seq = toastSeq();
  assert(seq.length > 0, "写盘失败应至少产生一条 toast");
  assert(seq.join("|") === "保存失败，请重试", "提示序列应逐字等于「保存失败，请重试」，实际：" + seq.join("|"));
  assert(seq.join("|").indexOf("已保存") < 0, "提示序列中不得出现「已保存」");
});

check("数据损坏两分支都兜住：非法 JSON 与「合法 JSON 但 items 不是数组」【DoD 20】", () => {
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  const branches = [
    "{坏掉的 JSON",
    JSON.stringify({ schemaVersion:1, threshold:7, notify:true, dnd:false, items:"这不是数组" })
  ];
  for (const bad of branches){
    sandbox.localStorage.setItem("shelf-life-manager-v1", bad);
    clearToasts();
    const db = g.load();
    assert(db.items.length === 0, "损坏数据应降级为空列表");
    assert(sandbox.localStorage.getItem("shelf-life-manager-v1_corrupted") !== null, "应保留损坏副本");
    assert(lastToast() === "数据读取异常，已重置", "应提示「数据读取异常，已重置」，实际：" + lastToast());
  }
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
});

console.log("\\n【埋点与隐私】");

check("埋点：事件进入日志且带 session_id / device_id【DoD 28】", () => {
  g.DB.items = [];
  g.loadDemo();
  const n0 = g.EVENT_LOG.length;
  g.handleAction("bell", { dataset:{} }, {});
  const names = g.EVENT_LOG.slice(n0).map(e => e.name);
  assert(names.indexOf("bell_click") >= 0, "应上报 bell_click，实际 " + names.join(","));
  assert(names.indexOf("alert_center_view") >= 0, "应上报 alert_center_view");
  const ev = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(ev.session_id && ev.session_id.indexOf("s-") === 0, "事件应带 session_id");
  assert(ev.device_id && ev.device_id.indexOf("d-") === 0, "事件应带 device_id");
});

check("上报字段白名单：payload 不含任何用户自填字符串，分类参数必须是 ID【DoD 35】", () => {
  g.DB.categories.push({ id:"c_user", name:"老家的土蜂蜜", def:false, order:9 });
  g.DB.items.push({ id:"priv1", name:"张医生开的药", cat:"c_user",
                    prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const n0 = g.EVENT_LOG.length;
  g.handleAction("filter-cat", { dataset:{ id:"c_user" } }, {});
  g.handleAction("detail", { dataset:{ id:"priv1" } }, {});
  g.handleAction("ack-item", { dataset:{ id:"priv1" } }, {});
  const events = g.EVENT_LOG.slice(n0);
  assert(events.length > 0, "应产生上报事件");
  const forbidden = ["老家的土蜂蜜", "张医生开的药"];
  for (const ev of events){
    const vals = Object.keys(ev).map(k => typeof ev[k] === "string" ? ev[k] : "");
    for (const f of forbidden){
      assert(!vals.some(v => v.indexOf(f) >= 0), "事件 " + ev.name + " 的上报值里出现用户自填文本：" + f);
    }
    if (ev.name === "filter_tap"){
      assert(ev.filter_value === "c_user", "filter_value 应为分类 ID，实际 " + ev.filter_value);
    }
  }
});

check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {
  g.DB.analytics = true;
  const n0 = g.EVENT_LOG.length;
  g.track("probe_on", {});
  assert(g.EVENT_LOG.length === n0 + 1, "开启时应上报");
  g.DB.analytics = false;
  g.track("probe_off", {});
  assert(g.EVENT_LOG.length === n0 + 1, "关闭后不应再上报");
  g.DB.analytics = true;
  g.UI.page = "settings"; g.renderSettings();
  assert(viewport.innerHTML.indexOf("使用数据") >= 0, "设置页应有「使用数据」开关");
});

console.log("\\n【视觉分层与可点区域】");

check("标记类信息用虚线描边，与分类标签形状不同；已停止提醒的数字为中性色【DoD 38】", () => {
  g.DB.items = [];
  g.DB.items.push({ id:"mk1", name:"标记件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)),
                    shelfVal:10, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m",
                    note:"", createdAt:Date.now(), demo:true, ackAt: Date.now() });
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const html = viewport.innerHTML;
  assert(html.indexOf("tagmark\\">示例") >= 0, "示例标记应使用 .tagmark（虚线描边）");
  assert(html.indexOf("tagmark\\">已停止提醒") >= 0, "已停止提醒应使用 .tagmark");
  assert(html.indexOf("num muted") >= 0, "已停止提醒的倒计时数字应为中性色");
});

check("可点区域 ≥ 44×44【DoD 39】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  const need = [
    [ /\\.iconbtn\\{\\s*width:44px;height:44px/, ".iconbtn 44×44"],
    [ /\\.bell\\{position:relative;width:44px;height:44px/, ".bell 44×44"],
    [ /\\.cal-nav\\{\\s*width:44px;height:44px/, ".cal-nav 44×44"],
    [ /\\.seg button\\{[^}]*padding:11px 16px/, ".seg button 热区"],
    [ /\\.pill-cnt\\{[^}]*padding:11px 18px/, ".pill-cnt 热区"],
    [ /\\.ackbtn\\{[^}]*padding:11px 14px/, ".ackbtn 热区"],
    [ /\\.emptytxt \\.go\\{[^}]*height:44px/, ".emptytxt .go 44px"],
    [ /\\.switch::after\\{/, ".switch 扩展热区"]
  ];
  const miss = need.filter(([re]) => !re.test(src)).map(([, name]) => name);
  assert(miss.length === 0, "热区不达标：" + miss.join(" / "));
});

check("示例数据双向门：「移除示例数据」只删示例件【DoD 26】", () => {
  g.DB.items = [{ id:"keep", name:"用户自己的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.loadDemo();
  assert(g.DB.items.filter(x => x.demo === true).length === 45, "示例物品应打 demo 标记");
  g.handleAction("confirm-remove-demo", { dataset:{} }, {});
  assert(g.DB.items.filter(x => x.demo === true).length === 0, "示例物品应被移除");
  assert(g.DB.items.some(x => x.id === "keep"), "用户自己的物品不得被删");
});

console.log("\\n【冷启动空态】");

check("冷启动（load）首次打开为空态：0 件、3 个默认分类、schemaVersion=2、有 deviceId【DoD 11】【DoD 26】", () => {
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.removeItem("shelf-life-manager-v1");
  const db = g.load();
  assert(db.items.length === 0, "首启应 0 件物品");
  assert(db.categories.length === 3, "应保留 3 个默认分类，实际 " + db.categories.length);
  assert(db.schemaVersion === 2, "schemaVersion 应为 2");
  assert(db.deviceId && db.deviceId.indexOf("d-") === 0, "首启应生成本地随机设备内标识");
  g.reload();
  assert(viewport.innerHTML.indexOf("还没有物品") >= 0, "首启首页应显示空态引导");
  assert(viewport.innerHTML.indexOf("藿香正气口服液") < 0, "首启不应出现任何演示物品");
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
  g.reload();
});

console.log("\\n【DoD → 断言 对账（防止「规则写了、验收没跟上」）】");

check("第三批 + 第四批的新增/修改 DoD 在自检里都有对应断言", () => {
  const src = fs.readFileSync(__filename, "utf8");
  const need = [6,11,14,15,16,17,18,19,20,21,22,26,27,28,35,36,37,38,39];
  const miss = need.filter(n => src.indexOf("【DoD " + n + "】") < 0);
  assert(miss.length === 0, "这些 DoD 在自检里没有断言标记：" + miss.join(", "));
});

console.log("\\n" + "=".repeat(46));"""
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
print("✅ 自检已同步：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
