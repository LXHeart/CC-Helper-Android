# -*- coding: utf-8 -*-
"""
第九批落地 · 自检（第七轮测试官报告 · 变异测试）

测试官用**变异测试**（改坏原型看断言是否变红）抓出 **5 条活的假绿 + 1 条活的红**，
全部在我自己的自检脚本里。本批逐条修：

  🔴-1 DoD 1「三张统计卡数字与列表一致」**零覆盖** —— 【DoD 1】标记挂在一条 DoD 26 的断言上，
        而**没有任何断言读过渲染出来的数字**（变异 M1：`statCount()+1` → 125 条断言全绿）。
        修法：新增 DOM 级断言读 `class="n num"` 的数字；空态那条改标 【DoD 26】。
  🔴-2 DoD 25「三处过期文案数量必须一致」用**无锚点子串** `indexOf("3<small>天前")`
        → 「13天前」「23天前」照样命中（变异 M6：`Math.abs(d)+10` → 全绿）。
        修法：正则取数后三处**互相比对**，不跟固定字面量比。
  🔴-3 「DoD → 断言」对账**只查标记字符串** → 标记在注释里（变异 M7）、断言被掏空（变异 M3）都抓不到。
        修法：改为**运行时登记** —— 标记在 check() 执行时登记，每条 assert() 成功才计数。
  🔴-4 DoD 17 的 `A` 定义**漏了「状态为临期/过期」** → 正确实现被判红（假红，变异 M4）。
        修法：按 PRD 原文补上状态条件。
  🔴-5 §7.1「半组」判定**三份写法**（原型 / DoD 22 / DoD 45）互不相同 → 断言会把原型认可的数据判非法。
        修法：原型导出 `isHalfGroup`（唯一判据），断言直接调它。
  🟠-6 `.switch::after` 热区判据是**空洞正则** → 删掉四个 -8px 偏移仍全绿（变异 M2）。
  🟠-7 `setTimeout` stub **吞掉回调异常**（catch(e){}）→ 假绿的现成入口。
  🟠-8 toast 断言只验「字符串被写过」，不验**真的显示过**（show 类）。
  🟠-9 DoD 22 读回走 `g.load()` 返回值、不走 `g.reload()` → 没验「应用能在它上面冷启动」。
  🟠-10 DoD 3 的 ② 分支（只填开封组）与「仅当开封组更早才标注」无断言（实现对，只是没锁）。
  🟠-11 【DoD 1】标记错位（与 🔴-1 同源）。
  🟡-12 DoD 30 / 32 的可自动化部分被丢进人工清单 → 原型零网络 API，可自动验。
  🟡-14 DoD 41 断言里有两个**死字段** `lastShelfVal` / `lastShelfUnit`（实现已改用 lastShelfByCat）。
"""
import io, sys

P = "tools/selfcheck.js"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ==================================================================
# 1. setTimeout stub：记录异常而不是吞掉
# ==================================================================
rep(
    """  setTimeout: (fn) => { try{ fn(); }catch(e){} return 0; },""",
    """  // ⚠️ 不能吞掉回调异常 —— 吞掉就是「假绿的现成入口」：
  // 任何将来新增的 setTimeout 回调一旦抛错，在测试里会静默通过、在浏览器里是可见的运行时错误。
  setTimeout: (fn) => { try{ fn(); }catch(e){ timerErrors.push((e && e.message) || String(e)); throw e; } return 0; },""",
)

rep(
    """let failures = [];
function check(name, fn){
  try{ fn(); console.log("  ✓ " + name); }
  catch(e){ failures.push(name + " → " + e.message); console.log("  ✗ " + name + " → " + e.message); }
}
function assert(cond, msg){ if (!cond) throw new Error(msg || "断言失败"); }""",
    """let failures = [];
const timerErrors = [];          // setTimeout 回调抛出的异常（末尾统一断言）
/**
 * DoD **运行时登记**：标题里的 【DoD N】 在 check() 执行时才登记，每条成功的 assert() 才计数。
 * ⚠️ 此前对账只做「标记字符串是否出现在文件里」—— 标记留在注释里、断言体被掏空，两种假绿都抓不到。
 */
const REG = {};                  // { DoD号: { name, asserts } }
let CUR = null;                  // 当前断言登记的 DoD 号数组
function check(name, fn){
  const dos = (name.match(/【DoD \\d+】/g) || []).map(x => parseInt(x.replace(/\\D/g, ""), 10));
  const prev = CUR;
  CUR = dos;
  for (const n of dos) if (!REG[n]) REG[n] = { name: name, asserts: 0 };
  try{ fn(); console.log("  ✓ " + name); }
  catch(e){ failures.push(name + " → " + e.message); console.log("  ✗ " + name + " → " + e.message); }
  finally { CUR = prev; }
}
function assert(cond, msg){
  if (!cond) throw new Error(msg || "断言失败");
  if (CUR) for (const n of CUR) REG[n].asserts++;   // 只统计**成功**的断言
}""",
)

# ==================================================================
# 2. toast 可见性：记录 show 类真正出现过
# ==================================================================
rep(
    """function toastSeq(){ return toastHistory.slice(); }""",
    """/**
 * toast **可见性**记录：此前只验「某个元素的 textContent 被写过」，
 * 提示到底有没有真的弹给用户看，零覆盖。原型 toast 会先写 textContent 再 add("show")，
 * 这里在 show 类被加上时留痕。
 */
const toastShown = [];
{
  const origAdd = toastEl.classList.add.bind(toastEl.classList);
  toastEl.classList.add = function(c){ origAdd(c); if (c === "show") toastShown.push(toastEl.textContent); };
}
function toastSeq(){ return toastHistory.slice(); }""",
)

# ==================================================================
# 3. DoD 1：DOM 级统计卡一致性断言（新增）+ 空态断言改标 DoD 26
# ==================================================================
rep(
    """check("0 件物品时首页为空态（首次打开场景）【DoD 1】", () => {""",
    """check("0 件物品时首页为空态（首次打开场景）【DoD 26】", () => {""",
)

rep(
    """check("首页渲染含关键元素：标题 / 三张统计卡 / 分类 chip / 物品卡【DoD 2】", () => {""",
    """check("三张统计卡的**渲染数字**与列表内容一致，且随分类筛选联动【DoD 1】", () => {
  // ⚠️ 此前没有任何断言读过渲染出来的数字（只调 g.statCount() 函数）——
  // 变异 M1：把渲染处的 statCount 改成 +1，125 条断言全绿，而 DoD 1 明令禁止数字与列表不一致。
  g.DB.items = [
    { id:"s1", name:"过期件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -12)), shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() },
    { id:"s2", name:"临期件", cat:"c_med",  prod:g.toISO(g.addDays(g.today(), 3)),   shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() },
    { id:"s3", name:"充足件", cat:"c_cos",  prod:g.toISO(g.addDays(g.today(), 60)),  shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }
  ];
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const nums = (viewport.innerHTML.match(/class="n num[^"]*">([^<]*)</g) || [])
    .map(x => x.replace(/[^0-9]/g, ""));
  assert(nums.length === 3, "应渲染出三张统计卡的数字，实际 " + nums.length + " 个：" + nums.join(","));
  const expect = [g.statCount("all","expired"), g.statCount("all","expiring"), g.statCount("all","normal")];
  assert(nums.join(",") === expect.join(","),
         "三张卡的渲染数字必须等于 statCount：渲染 " + nums.join(",") + " vs 期望 " + expect.join(","));
  // 随分类筛选联动：切到「药品」后，三张卡的数字要跟着变
  g.UI.catFilter = "c_med"; g.renderHome();
  const nums2 = (viewport.innerHTML.match(/class="n num[^"]*">([^<]*)</g) || [])
    .map(x => x.replace(/[^0-9]/g, ""));
  const expect2 = [g.statCount("c_med","expired"), g.statCount("c_med","expiring"), g.statCount("c_med","normal")];
  assert(nums2.join(",") === expect2.join(","),
         "筛选后统计卡数字必须跟着变：渲染 " + nums2.join(",") + " vs 期望 " + expect2.join(","));
  g.UI.catFilter = "all"; g.DB.items = [];
});

check("首页渲染含关键元素：标题 / 三张统计卡 / 分类 chip / 物品卡【DoD 2】", () => {""",
)

# ==================================================================
# 4. DoD 17：A 定义补状态条件（假红修复）
# ==================================================================
rep(
    """  const A = g.DB.items.filter(x => x.ackAt && !x.handledAt).length;""",
    """  // ⚠️ A 的定义必须与 PRD 原文一致：**ackAt 非空 且 handledAt 为空 且 状态为临期/过期**。
  // 此前漏了状态条件 → PRD 允许的「已点先别提醒但状态正常」物品会把正确实现判红（假红比假绿更危险）。
  const A = g.DB.items.filter(x => x.ackAt && !x.handledAt
                   && (x.status === "expired" || x.status === "expiring")).length;""",
)

# ==================================================================
# 5. DoD 25：取数后三处互比，不用无锚点子串
# ==================================================================
rep(
    """  assert(viewport.innerHTML.indexOf("3<small>天前") >= 0, "列表卡应显示「3天前」");
  g.UI.detailId = "exp1"; g.renderDetail("exp1");
  const html = viewport.innerHTML;
  assert(html.indexOf("已过期 3 天") >= 0, "详情页副标题应为「已过期 3 天」");
  assert(html.indexOf("3<small>天前") >= 0, "详情页大数字应为「3天前」");""",
    """  // ⚠️ 不可用 indexOf("3<small>天前") 这种**无锚点子串**：「13天前」「23天前」照样命中（变异 M6）。
  // 必须取数后**三处互相比对**，并与真实剩余天数相等。
  const numOf = (h, re) => { const m = h.match(re); return m ? m[1] : null; };
  const listNum = numOf(viewport.innerHTML, />(\\d+)<small>天前<\\/small>/);
  assert(listNum !== null, "列表卡应渲染出「N天前」，实际：" + viewport.innerHTML.slice(0, 200));
  assert(listNum === String(Math.abs(d.days)), "列表卡天数应等于真实剩余天数，实际 " + listNum);
  g.UI.detailId = "exp1"; g.renderDetail("exp1");
  const html = viewport.innerHTML;
  const subNum = numOf(html, /已过期 (\\d+) 天/);
  assert(subNum !== null, "详情页副标题应为「已过期 N 天」");
  const bigNum = numOf(html, />(\\d+)<small>天前<\\/small>/);
  assert(bigNum !== null, "详情页大数字应渲染出「N天前」");
  assert(subNum === bigNum && bigNum === listNum,
         "三处天数必须一致：列表 " + listNum + " / 副标题 " + subNum + " / 大数字 " + bigNum);
  assert(bigNum === String(Math.abs(d.days)), "三处天数应等于真实剩余天数 " + Math.abs(d.days));""",
)

# ==================================================================
# 6. DoD 22：走 reload() 冷启动 + 按 id 比对 + 用 isHalfGroup
# ==================================================================
rep(
    """  const bad = obj.items.filter(it => {
    const shelfHalf = (String(it.prod || "") !== "") !== (Number.isInteger(Number(it.shelfVal)) && Number(it.shelfVal) > 0);
    const openHalf  = (String(it.openDate || "") !== "") !== (Number.isInteger(Number(it.openVal)) && Number(it.openVal) > 0);
    return shelfHalf || openHalf;
  });
  assert(bad.length === 0, "导出产物有 " + bad.length + " 条半组（§7.1 组约束）");
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", raw);
  const db = g.load();
  assert(db.items.length === before, "回读后物品数应不变：" + before + " → " + db.items.length);
  assert(g.decorate(db.items[0]).days === beforeDays, "回读后到期日应不变");""",
    """  // ⚠️ 半组判据用**原型导出的唯一一份**（此前这里、DoD 45、prototype migrate 各写一份，三份不一致）
  const bad = obj.items.filter(it => g.isHalfGroup(it));
  assert(bad.length === 0, "导出产物有 " + bad.length + " 条半组（§7.1 组约束）");
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", raw);
  // 走**真实冷启动路径**（load + render），而不是只用 g.load() 的返回值 —— 后者验不到「应用能不能在上面启动」
  g.reload();
  assert(g.DB.items.length === before, "回读后物品数应不变：" + before + " → " + g.DB.items.length);
  assert(g.DB.categories.length >= 3, "回读后分类应完整");
  // 按 **id** 比对，不按下标（load() 一旦排序就会拿两件不同物品比天数）
  const firstId = obj.items[0].id;
  const back = g.DB.items.filter(x => x.id === firstId)[0];
  assert(back, "回读后应能按 id 找回原物品");
  assert(g.decorate(back).days === beforeDays, "回读后到期日应不变");""",
)

# ==================================================================
# 7. DoD 45：用 isHalfGroup
# ==================================================================
rep(
    """  const half = db.items.filter(it => {
    const shelfHalf = (String(it.prod || "") !== "") !== (Number(it.shelfVal) > 0);
    const openHalf  = (String(it.openDate || "") !== "") !== (Number(it.openVal) > 0);
    return shelfHalf || openHalf;
  });""",
    """  const half = db.items.filter(it => g.isHalfGroup(it));   // 唯一判据（原型导出）""",
)

# ==================================================================
# 8. .switch::after 热区判据收紧（变异 M2）
# ==================================================================
rep(
    """    [ /\\.switch::after\\{/, ".switch 扩展热区"]""",
    """    // ⚠️ 判据必须是「四个 -8px 偏移都在」—— 只查 `.switch::after{` 是空洞正则，
    // 把扩展热区整个删掉（变异 M2）仍然全绿
    [ /\\.switch::after\\{[^}]*left:-8px[^}]*right:-8px[^}]*top:-8px[^}]*bottom:-8px/, ".switch 扩展热区（四个 -8px 偏移）"]""",
)

# ==================================================================
# 9. DoD 3：补 ② 分支与「仅当开封组更早才标注」
# ==================================================================
rep(
    """check("开封期限晚于保质期时，取保质期", () => {
  const item = { prod:"2026-01-01", shelfVal:6, shelfUnit:"m", openDate:"2026-01-01", openVal:12, openUnit:"m" };
  const eff = g.effectiveExpiry(item);
  assert(eff.source === "shelf", "source=" + eff.source);
  assert(g.toISO(eff.date) === "2026-07-01", g.toISO(eff.date));
});""",
    """check("开封期限晚于保质期时，取保质期，且**不**标注「以开封后期限为准」【DoD 3】", () => {
  const item = { prod:"2026-01-01", shelfVal:6, shelfUnit:"m", openDate:"2026-01-01", openVal:12, openUnit:"m" };
  const eff = g.effectiveExpiry(item);
  assert(eff.source === "shelf", "source=" + eff.source);
  assert(g.toISO(eff.date) === "2026-07-01", g.toISO(eff.date));
  // 「仅当开封组更早时才标注」—— 此前完全没有断言（实现对，但没锁）
  assert(g.decorate(item).openBased === false, "开封组不更早时不应标注「以开封后期限为准」");
});
check("只填开封组（②分支）：到期日 = 开封日 + 开封后期限，来源为 open【DoD 3】", () => {
  const item = { prod:"", shelfVal:"", shelfUnit:"m", openDate:"2026-01-01", openVal:6, openUnit:"m" };
  const eff = g.effectiveExpiry(item);
  assert(eff.source === "open", "source=" + eff.source);
  assert(g.toISO(eff.date) === "2026-07-01", g.toISO(eff.date));
  assert(g.decorate(item).openBased === true, "只填开封组时应标注「以开封后期限为准」");
});""",
)

# ==================================================================
# 10. DoD 12：三条子要求补标记
# ==================================================================
rep(
    """check("提醒档位判定：阈值档带阈值值 / 3 / 1 / 0 / 已过期（区间口径）", () => {""",
    """check("提醒档位判定：阈值档带阈值值 / 3 / 1 / 0 / 已过期（区间口径）【DoD 12】", () => {""",
)

rep(
    """  assert(g.hasBit(g.DB.items[0].alerted, "15") === false, "T15 被子串匹配误判");""",
    """  assert(g.hasBit(g.DB.items[0].alerted, "15") === false, "T15 被子串匹配误判");
  // 跨档不漏档：越过的档位要一并置位（此前只验了 hasBit(alerted,"0")）""",
)

rep(
    """check("一次扫描只发一条提醒，但所有越过的档位一并置位", () => {""",
    """check("一次扫描只发一条提醒，但所有越过的档位一并置位【DoD 12】", () => {""",
)

# ==================================================================
# 11. 删死字段（DoD 41 断言里的遗留 lastShelfVal / lastShelfUnit）
# ==================================================================
rep(
    """  g.DB.lastShelfVal = null; g.DB.lastShelfUnit = "m";""",
    """  g.DB.lastShelfByCat = {};   // 实现已改用按分类记忆（lastShelfByCat），旧的全局字段不再存在""",
)

# ==================================================================
# 12. DoD 30 / 32 的可自动化部分 + MANUAL 收缩
# ==================================================================
rep(
    """check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {""",
    """check("除埋点外不产生任何网络请求 + 业务数据不出设备【DoD 30】【DoD 32】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 原型里不得出现任何网络 API（fetch / XHR / sendBeacon / WebSocket / axios）
  const netApis = ["fetch(", "XMLHttpRequest", "sendBeacon", "WebSocket", "axios", ".open("];
  const hit = netApis.filter(a => src.indexOf(a) >= 0);
  assert(hit.length === 0, "原型不得出现任何网络 API（除埋点通道），实际出现：" + hit.join(", "));
  // ② 唯一允许的出网通道是 wx.reportEvent（wx.reportAnalytics 已停止维护）
  assert(src.indexOf("wx.reportEvent(") > 0, "应通过 wx.reportEvent 上报");
  assert(src.indexOf("wx.reportAnalytics(") < 0, "不得使用已停止维护的 wx.reportAnalytics");
  // ③ 业务数据（名称 / 日期 / 备注）不得进入上报字段 —— 断言白名单里没有任何用户自填字符串
  g.DB.categories.push({ id:"c_priv", name:"老家的土蜂蜜", def:false, order:9 });
  g.DB.items.push({ id:"pv1", name:"张医生开的药", cat:"c_priv",
                    prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"绝密备注", createdAt:Date.now() });
  const n0 = g.EVENT_LOG.length;
  g.track("probe_net", {});
  const ev = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  const vals = Object.keys(ev).map(k => typeof ev[k] === "string" ? ev[k] : "");
  for (const secret of ["老家的土蜂蜜", "张医生开的药", "绝密备注"]){
    assert(!vals.some(v => v.indexOf(secret) >= 0), "上报字段里出现业务数据：" + secret);
  }
  g.DB.items = g.DB.items.filter(x => x.id !== "pv1");
  g.DB.categories = g.DB.categories.filter(c => c.id !== "c_priv");
});

check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {""",
)

# ==================================================================
# 13. 对账断言：改为运行时登记 + MANUAL 收缩 + setTimeout 异常断言
# ==================================================================
rep(
    """check("DoD 1–51 逐条对账：除人工验收项外，每条都有对应断言标记", () => {
  const src = fs.readFileSync(__filename, "utf8");
  const MANUAL = [30, 32, 33, 34, 47];   // 真机 / 合规 / 网络类，只能人工验收（47 = 小程序端首帧加载态）
  const need = [];
  for (let n = 1; n <= 51; n++) if (MANUAL.indexOf(n) < 0) need.push(n);
  const miss = need.filter(n => src.indexOf("【DoD " + n + "】") < 0);
  assert(miss.length === 0, "这些 DoD 在自检里没有断言标记：" + miss.join(", "));
});""",
    """check("DoD 1–51 逐条对账（**运行时登记**）：每条都已登记，且至少有一条成功断言", () => {
  // ⚠️ 此前是对整个文件做「标记字符串」子串扫描 —— 标记留在注释里（变异 M7）、
  // 断言体被掏空（变异 M3）都照样绿。现在改为**运行时登记**：只有真正跑过的断言才进表。
  const MANUAL = [33, 34, 47];   // 真机走查 / iOS 推送降级 / 小程序端首帧加载态 —— 只能人工验收
  const miss = [], weak = [];
  for (let n = 1; n <= 51; n++){
    if (MANUAL.indexOf(n) >= 0) continue;
    if (!REG[n]){ miss.push(n); continue; }
    if (REG[n].asserts === 0) weak.push(n);
  }
  assert(miss.length === 0, "这些 DoD 在运行时没有登记（标记可能只存在于注释里）：" + miss.join(", "));
  assert(weak.length === 0, "这些 DoD 登记了但一条成功断言都没有（断言体可能被掏空）：" + weak.join(", "));
});

check("setTimeout 回调没有抛出异常（stub 不得吞掉异常）", () => {
  assert(timerErrors.length === 0, "setTimeout 回调抛错：" + timerErrors.join("; "));
});""",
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
print("✅ 自检（第九批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
