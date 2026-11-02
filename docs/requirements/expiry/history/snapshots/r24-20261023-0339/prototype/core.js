/* ============================================================================
 * core.js — 保质期管家「L1 纯逻辑层」（PRD §14.5 L1 / DoD 88）
 * ----------------------------------------------------------------------------
 * **这个文件是给 M1 小程序骨架直接搬走的产物**，不是给浏览器看的。
 *
 * 搬法（M1 骨架阶段的第 1 步，§14.5 L1）：
 *   1. 整个文件复制到小程序的 `utils/`（或 `core/`）目录；
 *   2. `require` 引入即可 —— **不需要任何小程序环境、不需要 DOM**；
 *   3. 用 jest / uvu 直接 `require` 跑单元测试（§14.5 L1 层的验收方式）。
 *
 * 边界（**搬之前先读这段**）：
 *   - ✅ 本文件里**不出现** `document` / `window` / `localStorage` / `wx` / 定时器
 *     → 所以它能在 Node 里裸 `require`，不依赖任何宿主环境（这是 L1 的核心承诺）。
 *   - ✅ 本文件持有**数据层状态 `DB`**（台账本体）；**视图层状态 `UI` 不在这里**
 *     → 小程序端 `UI` 对应各 Page 的 `data`。
 *   - ❌ 本文件**不含**任何 HTML 字符串生成器（`render*`）—— 小程序端由 WXML 取代。
 *   - ❌ 本文件**不含**存储读写（`load` / `save`）与埋点落库 —— 那是小程序端
 *     `wx.setStorage` / `wx.reportEvent` 的事（§14.4 ①②③⑤）。
 *   - ❌ **提醒档位扫描的入口** `scanAlerts` / `scanFinals` 也**不在**这里 ——
 *     它们内含 `save()`（扫描时会置位提醒去重位 → 要写盘）→ 属存储层。
 *     **判定部分**（`reachedBuckets` / `alertBucket` / `hasBit` / `addBit`）已在本文件。
 *
 * ⚠️ 本文件与 `index.html` 里的调用点**零改动**：同名函数在浏览器里仍是全局函数
 *    （classic script 的全局词法环境跨文件共享）→ 页面行为与抽出前完全一致。
 * ============================================================================ */

const DAY_MS = 86400000;
const TOOLS = [
  { id:"expiry",    name:"保质期管家", desc:"记下家里东西的到期日，之后自动帮你倒计时", status:"live" },
  { id:"ledger",    name:"记账",       desc:"随手记一笔，月底知道钱都去哪了",             status:"planned" },
  { id:"countdown", name:"倒计时",     desc:"给重要的日子倒数",                            status:"planned" }
];
function findTool(id){ return TOOLS.find(t => t.id === id) || null; }
/**
 * 解析「默认工具」—— **必须容错**（PRD §4.4.2 末行 / DoD 68②）：
 * 值不存在 / 指向占位工具 → 一律按「未设默认」处理（返回 null）。
 * ⚠️ 这条容错是**规格要求**，不是防御性编程 —— 脏值若被当成有效默认，
 *   冷启动就会跳到一个**不存在或不可用**的工具上（用户看到空白页 = 以为 App 坏了）。
 */
function resolveDefaultTool(id){
  const t = findTool(id);
  return (t && t.status === "live") ? t.id : null;
}
/* ==================== 日期计算（纯函数） ==================== */
const pad = n => String(n).padStart(2, "0");
const toISO = d => d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
const fromISO = s => { const [y,m,d] = s.split("-").map(Number); return new Date(y, m-1, d); };
const today = () => { const d = new Date(); return new Date(d.getFullYear(), d.getMonth(), d.getDate()); };
const addDays = (d, n) => { const r = new Date(d.getFullYear(), d.getMonth(), d.getDate()); r.setDate(r.getDate() + n); return r; };
const daysBetween = (a, b) => Math.round((fromISO(toISO(b)) - fromISO(toISO(a))) / DAY_MS);
function addMonths(d, m){
  const day = d.getDate();
  const r = new Date(d.getFullYear(), d.getMonth() + m, 1);
  const last = new Date(r.getFullYear(), r.getMonth() + 1, 0).getDate();
  r.setDate(Math.min(day, last));
  return r;
}
function addYears(d, y){
  const day = d.getDate();
  const r = new Date(d.getFullYear() + y, d.getMonth(), 1);
  const last = new Date(r.getFullYear(), r.getMonth() + 1, 0).getDate();
  r.setDate(Math.min(day, last));
  return r;
}
/** 按保质期单位计算到期日（月末对齐） */
function calcExpiry(prodISO, value, unit){
  const d = fromISO(prodISO);
  if (!value || value <= 0) return null;
  let r = null;
  if (unit === "y") r = addYears(d, value);
  else if (unit === "m") r = addMonths(d, value);
  else r = addDays(d, value);
  // 防御：超大值会越界成 Invalid Date，进而 toISO 出 "NaN-NaN-NaN" 并被持久化
  if (!r || isNaN(r.getTime())) return null;
  return r;
}
/** 开封后可用至 */
function calcOpenExpiry(openISO, months){
  if (!openISO || !months || months <= 0) return null;
  return addMonths(fromISO(openISO), months);
}
/** 统一取开封后可用至（支持"月"与"天"两种单位） */
function openExpiryOf(item){
  if (!item.openDate) return null;
  const n = Number(item.openVal || 0);
  if (!n || n <= 0) return null;
  if (item.openUnit === "d") return addDays(fromISO(item.openDate), n);
  return calcOpenExpiry(item.openDate, n);
}
/**
 * 直填到期日的合法性判读（§6.1.6 / DoD 92）—— 输入层之外**只信这份判读**。
 * ⚠️ v1.0 表单里的值来自有界自绘日历，天然合法；这里防的是**导入 / 旧数据路径**：
 * 脏值（非日期串 / "2026-02-30" 被 JS 滚成 03-02 / 年份越界）若被当真 →
 * 到期日**静默算错**（§16.1 底线）→ 一律按「未填」处理，不猜、不规范化。
 */
function validDirectExpiry(s){
  if (typeof s !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(s)) return null;
  const d = fromISO(s);
  if (isNaN(d.getTime()) || toISO(d) !== s) return null;   // 2 月 30 日会滚到 3 月 → 拒绝
  const y = d.getFullYear();
  if (y < 1900 || y > 9999) return null;                   // §6.4：年下界 1900；到期日年上界 9999
  return d;
}
/** 最终到期日 = min(生产日期+保质期, 开封后可用至, 直填到期日)——只对已填组取较早者（§6.1.4 / §6.1.6） */
function effectiveExpiry(item){
  const shelf = item.prod ? calcExpiry(item.prod, Number(item.shelfVal||0), item.shelfUnit || "d") : null;
  const open  = openExpiryOf(item);
  const direct = validDirectExpiry(item.directExpiry);   // §6.1.6：单字段成组，直接参与取 min
  // 同日并列时的来源标注优先级：open > direct > shelf（保持 r24 之前 open/shelf 的并列语义不变）
  let date = null, source = "";
  if (shelf){ date = shelf; source = "shelf"; }
  if (direct && (!date || direct <= date)){ date = direct; source = "direct"; }
  if (open && (!date || open <= date)){ date = open; source = "open"; }
  return date ? { date: date, source: source } : null;
}
const statusOf = (days, threshold) => days < 0 ? "expired" : days <= threshold ? "expiring" : "normal";
/**
 * 提醒档位（PRD §5.6 / §7.4）：同一物品同一档位只提醒一次
 *   T{阈值} = 阈值档（阈值可调，故必须带值：T7 / T15 / T30）
 *   3 / 1 / 0 = 倒计时里程碑      E = 已过期
 * 判据用「区间」而非「点集」：剩余天数 ≤ 档位值即视为到达该档位，
 * 跨档打开（5 天 → 1 天）不再漏掉中间档位。
 * 返回顺序为「最紧迫在前」。
 */
function reachedBuckets(days, threshold){
  const list = [];
  if (days < 0){ list.push("E"); return list; }
  if (days <= 0) list.push("0");
  if (days <= 1) list.push("1");
  if (days <= 3) list.push("3");
  if (days <= threshold) list.push("T" + threshold);
  return list;
}
/** 当前档位 = 最紧迫的已到达档位；空串 = 未到任何提醒档位 */
const alertBucket = (days, threshold) => reachedBuckets(days, threshold)[0] || "";
/**
 * 位集合判读：**必须用分隔符集合匹配，不能用 indexOf 子串匹配**。
 * 子串匹配会让 "T15" 命中 "1"、"T30" 命中 "3" 与 "0"，
 * 导致 1/3/0 里程碑提醒被静默吞掉——一次修改废掉三个功能，
 * 且症状是「提醒不出现」而非报错，验收阶段极难归因。
 */
const hasBit = (bits, ch) => {
  if (bits == null || bits === "") return false;
  return String(bits).split("|").includes(ch);
};
/** 往位集合追加一个位（幂等） */
const addBit = (bits, ch) => hasBit(bits, ch) ? (bits || "") : (bits ? bits + "|" + ch : ch);
function fmtRemain(days){
  if (days === null || days === undefined) return "日期无效";
  if (days < 0) return "已过期 " + Math.abs(days) + " 天";
  if (days === 0) return "今天到期";
  if (days >= 365){ const y = Math.floor(days / 365); const r = days % 365; return r ? y + " 年 " + r + " 天" : y + " 年"; }
  return days + " 天";
}
function fmtShelf(v, u){ return v + (u === "y" ? " 年" : u === "m" ? " 月" : " 天"); }
const DEFAULTS = {
  schemaVersion: 2,
  threshold: 7,
  notify: true,
  dnd: false,
  analytics: true,
  continuousMode: true,
  /** 默认工具 id（PRD §4.4.4）：null = 未设默认 → 冷启动进工具箱页 */
  defaultTool: null,
  categories: [
    { id:"c_cos", name:"化妆品", def:true,  order:1 },
    { id:"c_food",name:"食品",   def:true,  order:2 },
    { id:"c_med", name:"药品",   def:true,  order:3 }
  ],
  items: []
};
let DB = null;
/**
 * 数据版本迁移（PRD §5.7 v1 → v2）。
 * ⚠️ **迁移脚本的触发条件就是版本号变化** —— 不 bump schemaVersion，它就是死代码，
 * 老用户会静默降级（老 alerted="T" 认不出新档位、老 ack="0" 让「先别提醒」全部失效、角标全亮）。
 */
/**
 * §7.1 组判据 —— **唯一一份**（原型 / 迁移 / 自检都调它）。
 * ⚠️ 此前有三份互不相同的写法（migrate 一份、自检 DoD 22 一份、DoD 45 一份），
 * 判据一不一致就会出现「原型没错、断言变红」。规则只应该存在一份。
 */
function groupComplete(dateStr, val){
  if (!dateStr) return false;
  const n = Number(val);
  return Number.isFinite(n) && Number.isInteger(n) && n > 0;   // §7.1：正整数
}
/**
 * 半组 = 语义歧义（有日期无期限 / 有期限无日期），必须拒绝。
 * ⚠️ 判据不是「日期有无 XOR 组是否完整」—— 那样会漏掉「有期限无日期」（两边都是 false，异或为 false）。
 * 正确判据：**一组是半组 ⟺ 它不完整，且它的两个字段里至少有一个携带信息**。
 *   {prod:"2026-01-01", shelfVal:1.5} → 不完整（1.5 非正整数）但有日期 → 半组 ✓
 *   {prod:"", shelfVal:10}           → 不完整但有期限        → 半组 ✓
 *   {prod:"", shelfVal:""}           → 两字段皆空            → **不是半组**（惰性记录，合法）✓
 */
function groupHasValue(val){
  if (val === "" || val === null || val === undefined) return false;
  const n = Number(val);
  return Number.isFinite(n) && n > 0;
}
function isHalfGroup(it){
  const shelfHasDate = String(it.prod || "") !== "";
  const shelfHasVal  = groupHasValue(it.shelfVal);
  const shelfHalf = !groupComplete(it.prod, it.shelfVal) && (shelfHasDate || shelfHasVal);
  const openHasDate = String(it.openDate || "") !== "";
  const openHasVal  = groupHasValue(it.openVal);
  const openHalf = !groupComplete(it.openDate, it.openVal) && (openHasDate || openHasVal);
  return shelfHalf || openHalf;
}
/**
 * 导出产物（PRD §5.7 / §7.3）：顶层键集合**恰好**是 8 键
 * {schemaVersion, exportedAt, threshold, notify, dnd, analytics, categories, items}，与本地存储同构 → 可直接回导。
 * ⚠️ 别把 `analytics` 漏掉（DoD 43）：漏了 → 备份恢复会把用户关闭的「使用数据」静默复位为开启。
 * 紧凑 JSON（不加缩进）：剪贴板方案下体积直接可感知。
 */
function exportPayload(){
  return JSON.stringify({
    schemaVersion: DB.schemaVersion || DEFAULTS.schemaVersion,
    exportedAt: new Date().toISOString(),
    threshold: DB.threshold, notify: DB.notify, dnd: DB.dnd,
    analytics: DB.analytics !== false,   // 必须导出：否则备份恢复会把用户的「关闭埋点」静默复位
    categories: DB.categories, items: DB.items
  });
}
/* ---------- 种子数据：与参考图对齐（22 药品 / 10 化妆品，剩余天数精确） ---------- */
/**
 * 反解起始日期 d，使 calcExpiry(d, val, unit) === target。
 * 到期日关于生产日期是"非递减"的（月末 clamp 会造成平台期），
 * 因此用线性扫描找第一个精确命中，避免迭代修正时来回震荡。
 */
function solveBack(target, val, unit){
  const t = fromISO(toISO(target));
  const base = unit === "y" ? addYears(t, -val) : unit === "m" ? addMonths(t, -val) : addDays(t, -val);
  for (let k = 0; k <= 60; k++){
    const cand = addDays(base, -k);
    const ex = calcExpiry(toISO(cand), val, unit);
    if (toISO(ex) === toISO(t)) return toISO(cand);
  }
  return toISO(base);
}
function solveProd(targetDays, shelfVal, shelfUnit){
  return solveBack(addDays(today(), targetDays), shelfVal, shelfUnit);
}
function buildSeed(){
  const specs = [
    // [名称, 分类, 目标剩余天数, 保质期数值, 保质期单位]
    ["藿香正气口服液","c_med",135,2,"y"],["糠酸莫米松乳膏","c_med",187,2,"y"],["复方甘草酸苷片","c_med",221,3,"y"],
    ["阿莫西林胶囊","c_med",96,2,"y"],["布洛芬缓释胶囊","c_med",168,3,"y"],["蒙脱石散","c_med",240,2,"y"],
    ["奥美拉唑肠溶胶囊","c_med",305,3,"y"],["维生素C片","c_med",420,2,"y"],["连花清瘟胶囊","c_med",30,3,"y"],
    ["双黄连口服液","c_med",88,2,"y"],["开塞露","c_med",500,3,"y"],["碘伏消毒液","c_med",260,2,"y"],
    ["医用棉签","c_med",120,3,"y"],["云南白药膏","c_med",700,3,"y"],["藿香正气水","c_med",15,2,"y"],
    ["清热解毒颗粒","c_med",200,2,"y"],["氯雷他定片","c_med",360,2,"y"],["板蓝根颗粒","c_med",450,3,"y"],
    ["人工泪液","c_med",75,1,"y"],["医用口罩(盒)","c_med",290,3,"y"],["创可贴","c_med",600,5,"y"],
    ["云南白药气雾剂","c_med",180,2,"y"],
    ["珂润面霜","c_cos",60,3,"y"],["欧莱雅眼霜","c_cos",97,3,"y"],["欧莱雅面霜","c_cos",278,3,"y"],
    ["兰蔻小黑瓶","c_cos",120,3,"y"],["雅诗兰黛小棕瓶","c_cos",90,3,"y"],["资生堂红腰子","c_cos",45,3,"y"],
    ["玉兰油身体乳","c_cos",200,2,"y"],["碧欧泉爽肤水","c_cos",150,3,"y"],["完美日记粉底液","c_cos",80,3,"y"],
    ["自然堂面膜","c_cos",310,3,"y"],
    ["纯牛奶","c_food",5,6,"m"],["酸奶","c_food",3,21,"d"],["鲜牛奶","c_food",6,7,"d"],
    ["全麦面包","c_food",8,15,"d"],["切片面包","c_food",5,7,"d"],["沙拉酱","c_food",-3,6,"m"],
    ["鲜鸡蛋","c_food",-8,30,"d"],["大米","c_food",365,1,"y"],["食用油","c_food",400,18,"m"],
    ["坚果礼盒","c_food",240,1,"y"],["冷冻披萨","c_food",90,6,"m"],["鸡蛋","c_food",20,30,"d"],
    ["奶粉","c_food",500,2,"y"]
  ];
  // ⚠️ **id 必须每批唯一**（PRD §7.1：`id` 是 PK，全库唯一）：
  // 种子 id 原为固定的 `seed_<i>` → 「载入示例数据」可点多次（**追加**语义，DoD 26），
  // 第 2 次载入就产出**与第 1 批完全相同的 45 个 id** →
  //   ① 删除按 id 过滤（`filter(x => x.id !== id)`）→ **一次删掉 N 件**，而 toast 写死「已删除 1 件物品」；
  //   ② 详情页按 id 查找 → 永远命中第 1 件，用户点第 3 件却看到第 1 件；
  //   ③ 导出产物里出现重复主键 → 回导后 id 仍重复（DoD 22 往返不变量被破坏）。
  // → 批次号 + 序号：同一批内唯一，跨批也不撞。
  const batch = "b" + Date.now().toString(36) + Math.random().toString(36).slice(2,6);
  const out = specs.map(([name,cat,days,val,unit], i) => ({
    id:"seed_" + batch + "_" + i,
    name, cat,
    prod: solveProd(days, val, unit),
    shelfVal: val, shelfUnit: unit,
    openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
    createdAt: Date.now() - (specs.length - i) * 3600000
  }));
  // §1.1 / §6.1.6 示例：复方甘草酸苷片（参考图药品样本）改用「直填到期日」形态 ——
  // 药盒只印「有效期至」的典型场景。到期日本身不变（today + 221 天），
  // 只是来源从「生产日期 + 保质期」换成 directExpiry → 首页/统计/提醒全部照旧，
  // 用户第一次见到直填态就是在参考图那件药品上。
  const ffx = out.find(x => x.name === "复方甘草酸苷片");
  if (ffx){ ffx.directExpiry = toISO(addDays(today(), 221)); ffx.prod = ""; ffx.shelfVal = ""; }
  return out;
}
/**
 * 珂润面霜演示「开封后期限优先」：生产于 2 年前 + 保质期 3 年，开封于 12 个月前 + 开封后 12 月。
 * 只在载入示例数据时生效。
 */
function applySeedDemo(){
  const it = DB.items.find(x => x.name === "珂润面霜");
  if (!it) return;
  const target = addDays(today(), 60);
  it.prod = solveBack(target, 2, "y");
  it.shelfVal = 3; it.shelfUnit = "y";
  it.openDate = solveBack(target, 12, "m");
  it.openVal = 12; it.openUnit = "m";
}
function decorate(it){
  const eff = effectiveExpiry(it);
  // ⚠️ **到期日年份 > 9999 → invalid**（PRD §6.2 写死的硬判据，架构师第十二轮 🔴2）——
  //   原实现只看「有没有算出日期」→ 输入 2026 年 + 保质期 **9999 年**（§6.4 **允许**的合法输入）
  //   会得到到期日 12025 年、剩余 **3,652,060** 天、状态 **normal** → 计入「时间充足」统计卡
  //   → 与 §6.2 写的判据**正好相反**，而且**没有任何断言守得住**（此前只有「§6.2 文本含这句话」）。
  const outOfRange = !!(eff && eff.date && eff.date.getFullYear() > 9999);
  const expiryISO = (eff && !outOfRange) ? toISO(eff.date) : null;
  // 无有效到期日 → status = "invalid"：不计入任何统计卡、不参与排序、不进提醒中心（PRD §7.1）
  const days = expiryISO ? daysBetween(today(), fromISO(expiryISO)) : null;
  const status = expiryISO ? statusOf(days, DB.threshold) : "invalid";
  const catName = (DB.categories.find(c=>c.id===it.cat)||{name:"未分类"}).name;
  return Object.assign({}, it, { expiryISO, days, status, catName,
    openBased: eff && eff.source === "open", directBased: eff && eff.source === "direct" });
}
function statCount(cat, status, noDemo){
  // 「已处理」（handledAt 非空）= 终局归档，不计入任何统计卡（PRD §5.6 / §6.2）
  // noDemo=true → 埋点口径剔除示例物品（§1.5 北极星 / §12 home_view「四个计数均已剔除 demo」）
  return DB.items.map(decorate).filter(it => !it.handledAt && (cat === "all" || it.cat === cat) && it.status === status
                                       && !(noDemo && it.demo === true)).length;
}
/**
 * 未读提醒 = 需要用户处理、且尚未点「已知晓」的临期/过期物品。
 * 角标与提醒中心都以此为准（PRD §5.6），两者同源、同口径。
 * **全局口径**：不跟随分类筛选——角标是「提醒中心」的入口，语义是
 * 「不管你看哪个分类，还有 N 件要处理」；统计卡才是当前视图的状态概览。
 * 提醒总开关关闭时不产生任何提醒（PRD §5.5）。
 */
function unreadAlerts(){
  if (!DB.notify) return [];
  return DB.items.map(decorate).filter(it => {
    if (it.status === "normal" || it.status === "invalid") return false;
    if (it.handledAt) return false;          // 已处理（终局归档）：不再打扰
    if (it.ackAt) return false;              // 「先别提醒」：物品级临时抑制 → 到期前不再打扰
    const ch = alertBucket(it.days, DB.threshold);
    if (!ch) return false;                 // 还在临期区间，但未到提醒档位
    return true;
  });
}
/** 是否处于免打扰时段（22:00–08:00） */
function inDND(){
  if (!DB.dnd) return false;
  const h = new Date().getHours();
  return h >= 22 || h < 8;
}
/** 分类能否删除：默认分类不可删；分类下有物品时不可删 */
function canDeleteCategory(id){
  const c = DB.categories.find(x => x.id === id);
  if (!c) return { ok:false, reason:"分类不存在" };
  if (c.def) return { ok:false, reason:"默认分类不可删除" };
  const n = DB.items.filter(i => i.cat === id).length;
  if (n > 0) return { ok:false, reason:`该分类下还有 ${n} 件物品，无法删除` };
  return { ok:true, reason:"" };
}
function cdClass(st){ return st === "expired" ? "dg" : st === "expiring" ? "warn" : ""; }
/**
 * 剩余天数的呈现分支 —— **列表卡与详情大数字共用**（PRD §6.3 要求两处语义一致）。
 * 此前详情页另写了一套：0 天→「0天」、≥365→「420天」、过期→「12天前到期」，
 * 与列表卡和 PRD §6.3 的表都不一致（同一件物品列表显示「2年45天」、详情显示「420天」）。
 */
function daysParts(d){
  if (d === null || d === undefined) return { num:"—", unit:"日期无效" };
  if (d < 0) return { num:String(Math.abs(d)), unit:"天前" };
  if (d === 0) return { num:"今天", unit:"到期" };
  if (d >= 365){ const y = Math.floor(d/365), r = d % 365; return { num:String(y), unit: r ? ("年"+r+"天") : "年" }; }
  return { num:String(d), unit:"天" };
}
function blankForm(){
  // ⚠️ `fromVoice` 记录「哪些字段是语音填的」→ 界面上标「来自语音」（PRD §5.2 F2.7.4 ③）
  // ⚠️ `directExpiry` 是第三组「直填到期日」的唯一字段（§6.1.6：单字段成组，无半组形态）
  return { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m",
           directExpiry:"", note:"", mode:"shelf", errors:{}, fromVoice:{} };
}
/**
 * 连续录入模式的预填（PRD §3.1 / DoD 41）：
 * - **分类**可以预填（猜错代价小：不影响到期日计算）；
 * - **保质期不预填成真值**，只给「来源可见、可一键采用」的建议 —— 盲填进输入框的默认值用户分不清是系统猜的，
 *   会直接采纳，到期日算错比不录入更糟（§16.1 已裁决「不提供保质期默认值」）。
 */
/**
 * 取「该分类上次用过的保质期」。
 * ⚠️ **必须按分类取**，不能取全局最近一次 —— 先录牛奶 6 个月、再录药品时，
 * 全局值会让「药品」拿到「6 个月」的建议，而「来源可见」只解决了「看得见来源」、
 * 没解决「来源对不对」（§16.1「不提供保质期默认值」这条防线会被绕开一半）。
 */
const SUGGEST_MAX_AGE = 30 * 86400000;   // 超过 30 天不再展示建议（那一件可能早被处理掉了）
function relDays(ts){
  const d = Math.floor((Date.now() - ts) / 86400000);
  if (d <= 0) return "今天";
  if (d === 1) return "昨天";
  return d + " 天前";
}
function lastShelfOf(catId){
  if (!DB || !catId) return null;
  const m = DB.lastShelfByCat;
  if (!m || !m[catId]) return null;
  const v = Number(m[catId].v);
  if (!Number.isFinite(v) || v <= 0) return null;
  if (m[catId].at && (Date.now() - m[catId].at) > SUGGEST_MAX_AGE) return null;   // 过期不展示
  return { v: v, u: m[catId].u || "m", name: m[catId].name || "", at: m[catId].at || 0 };
}
function applyBatchDefaults(f){
  if (!f) return f;
  if (DB && DB.continuousMode === false) return f;
  if (!f.cat && DB && DB.lastCategory) f.cat = DB.lastCategory;
  const ls = lastShelfOf(f.cat);
  if (ls){
    const cn = (DB.categories.find(c => c.id === f.cat) || {}).name || "该分类";
    // ⚠️ 建议要带**来源物品名 + 距今天数** —— 只说「上次用」时，批量录 5 种商品时「上次」指向不明
    const src = ls.name ? (" · 来自「" + ls.name + "」" + (ls.at ? (" · " + relDays(ls.at)) : "")) : "";
    f.lastShelfText = "上次用（" + cn + "）：" + fmtShelf(ls.v, ls.u) + src + "（点击采用）";
    // ⚠️ 单位必须与分段控件选中态一致 —— 建议说「1 年」而控件选着「月」，来源可见只落实了一半
    //（只改单位选中态，不写数值，不违反 §3.1「保质期不做默认值预填」）
    f.shelfUnit = ls.u;
  } else {
    f.lastShelfText = "";
  }
  return f;
}
const CN_DIGIT = { "零":0, "〇":0, "一":1, "二":2, "两":2, "三":3, "四":4, "五":5, "六":6, "七":7, "八":8, "九":9 };
/**
 * 中文数字 → 阿拉伯数字（DoD 75）。两种读法都要支持：
 * ① **逐位读**（年份）：「二零二六」→ 2026、「二六」→ 26；
 * ② **算术读**（十位）：「十」→ 10、「十二」→ 12、「二十六」→ 26。
 * ⚠️ 「两」按 2 处理（「两个月」）。
 */
function cnToNum(s){
  if (s == null) return null;
  s = String(s).trim();
  if (!s) return null;
  if (/^[0-9]+$/.test(s)) return parseInt(s, 10);
  // ① **千 / 百位**（r22 实测补）：「二千零二十六」→ 2026、「三百五十」→ 350
  //    ⚠️ **之前没有这一支** → 「二千零二十六」会被日期正则**截尾**成「零二十六」→ 26 → 2000+26 = 2026
  //    （**侥幸命中**）→ 而「三千零二十六」会被同样当成 2026（**静默算错**，§16.1 底线）。
  if (/[千百]/.test(s)){
    if (!/^[零〇一二三四五六七八九两百千万十]+$/.test(s)) return null;
    let total = 0, section = 0, num = 0;
    for (const ch of s){
      if (ch === "零" || ch === "〇"){ num = 0; continue; }
      if (ch === "十" || ch === "百" || ch === "千"){
        const unit = (ch === "十") ? 10 : ((ch === "百") ? 100 : 1000);
        section += (num || (unit === 10 ? 1 : 0)) * unit;
        num = 0;
        if (ch === "千"){ total += section; section = 0; }
        continue;
      }
      const d = CN_DIGIT[ch];
      if (d == null) return null;
      num = d;
    }
    return total + section + num;
  }
  // ② 逐位读（年份）：「二零二六」→ 2026、「二六」→ 26
  if (/^[零〇一二三四五六七八九两]+$/.test(s)){
    let out = "";
    for (const ch of s) out += String(ch === "两" ? 2 : CN_DIGIT[ch]);
    return parseInt(out, 10);
  }
  const i = s.indexOf("十");
  if (i >= 0){
    const tens = (i === 0) ? 1 : CN_DIGIT[s[i-1]];
    const ones = (i === s.length - 1) ? 0 : CN_DIGIT[s[i+1]];
    if (tens == null || ones == null) return null;
    return tens * 10 + ones;
  }
  return null;
}
/** 中文数字日期 → `YYYY-MM-DD`；**不合法就返回空串**（宁可留空也不填一个假日期） */
function isoFromCn(ys, ms, ds){
  let y = cnToNum(ys), mo = cnToNum(ms), da = cnToNum(ds);
  if (y == null || mo == null || da == null) return "";
  if (y < 100) y = 2000 + y;                       // 「二六年」→ 2026
  // ⚠️ **年份必须落在合理区间**（r22 补）：「三千零二十六」= 3026 → **非法 → 留空**；
  //   绝不「截尾成 26 再 +2000」当成 2026 —— 那会让到期日**静默算错**（§16.1 底线）。
  if (y < 1900 || y > 2100) return "";
  if (mo < 1 || mo > 12 || da < 1 || da > 31) return "";
  return y + "-" + pad(mo) + "-" + pad(da);
}
/**
 * **组合期限检测**（PRD §5.2 F2.7.4 / §16.2 #4 / DoD 83）
 *
 * 「保质期**两年三个月**」「开封后能放**六个月三天**」= 两个单位连说 = **组合期限**。
 * v1.0 只支持单一单位（年/月/天）→ 命中组合时**整组留空**，**不许只取首段**：
 * 「两年三个月」取「两年」→ 到期日**静默少算 3 个月**，不报错、不提示 ——
 * 正是「到期日算错比不录入更糟」（§16.1）那条底线被违反。
 *
 * ⚠️ **只看紧邻的下一段**：后面跟的是**日期**（如「2026 年 10 月 1 日」）时**不算**组合期限 →
 * 否则「保质期 6 个月，生产日期 2026 年 10 月 1 日」会被白白留空。
 */
function compoundTail(text, m){
  if (!m) return false;
  const tail = text.slice(m.index + m[0].length);
  // 「2026年10月1日」是**日期**不是组合期限 → 先排除
  if (/^\s*[零〇一二三四五六七八九十两0-9]{1,4}\s*个?\s*年\s*[零〇一二三四五六七八九十两0-9]{1,3}\s*个?\s*月/.test(tail)) return false;
  return /^\s*[零〇一二三四五六七八九十两0-9]{1,4}\s*个?\s*(年|月|天|日)/.test(tail);
}
/**
 * 语音文本 → 结构化字段（**纯函数**，PRD §5.2 F2.7.4 / DoD 75）。
 * ⚠️ 返回的每个字段都可能是空串 —— 空串表示「没识别出来」，**不是**「填了默认值」。
 * ⚠️ `compoundShelf` / `compoundOpen` = **留空的原因**（组合期限），不是「没听懂」。
 */
function parseVoiceText(raw){
  const out = { name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m",
                compoundShelf:false, compoundOpen:false };
  if (!raw) return out;
  const t = String(raw)
    .replace(/[！-～]/g, ch => String.fromCharCode(ch.charCodeAt(0) - 0xFEE0))   // 全角 → 半角
    .replace(/[，,。.、；;：:！!？?]/g, " ")                                       // 标点 → 空格
    .replace(/\s+/g, " ").trim();
  if (!t) return out;

  // ① 日期（必须带关键词才采纳）
  // ⚠️ **字符集含「千 / 百」、年份组放宽到 2–8 位**（r22）：ASR 会转出「**二千零二十六**年」
  //   —— 旧正则（无「千」）只能截尾取「零二十六」→ 靠「26 → 2000+26」**侥幸**命中。
  const dateRe = /([零〇一二三四五六七八九十两百千万0-9]{2,8})\s*年\s*([零〇一二三四五六七八九十两百千万0-9]{1,3})\s*月\s*([零〇一二三四五六七八九十两百千万0-9]{1,3})\s*日/g;
  let m;
  while ((m = dateRe.exec(t)) !== null){
    const iso = isoFromCn(m[1], m[2], m[3]);
    if (!iso) continue;
    const before = t.slice(Math.max(0, m.index - 8), m.index);
    if (/开封/.test(before)){ if (!out.openDate) out.openDate = iso; }
    else if (/生产/.test(before)){ if (!out.prod) out.prod = iso; }
    // 没有关键词 → **不分配到任何组**（不猜）
  }

  // ② 保质期
  const shelfRe = /(保质期|保质|有效期)\s*(是|为|有)?\s*([零〇一二三四五六七八九十两0-9]{1,4})\s*个?\s*(年|月|天|日)/;
  const sm = shelfRe.exec(t);
  if (sm){
    // ⚠️ **组合期限整组留空**（§5.2 F2.7.4 / §16.2 #4 / DoD 83）：不取首段、不擅自换算
    if (compoundTail(t, sm)){ out.compoundShelf = true; }
    else{
      const v = cnToNum(sm[3]);
      const u = sm[4] === "年" ? "y" : (sm[4] === "月" ? "m" : "d");
      if (v && v > 0 && v <= 9999){ out.shelfVal = v; out.shelfUnit = u; }
    }
  }

  // ③ 开封后期限（⚠️ `openUnit` 只允许 m/d —— 说「开封后能放一年」**不填**，不擅自换算）
  const openRe = /(开封后|开封以后|开封之后|开封)\s*(期限)?\s*(能放|可放|可以放|还能用|能使用)?\s*(是|为|有)?\s*([零〇一二三四五六七八九十两0-9]{1,4})\s*个?\s*(年|月|天|日)/;
  const om = openRe.exec(t);
  if (om){
    if (compoundTail(t, om)){ out.compoundOpen = true; }     // ← 同上：组合期限整组留空
    else{
      const v = cnToNum(om[5]);
      const u = om[6] === "年" ? "y" : (om[6] === "月" ? "m" : "d");
      if (v && v > 0 && v <= 9999 && u !== "y"){ out.openVal = v; out.openUnit = u; }
    }
  }

  // ④ 名称 = 第一个「不是关键词、也不是纯数字」的片段
  const KEYWORDS = /生产日期|生产日|开封日期|开封日|开封后|开封|保质期|保质|有效期|日期|期限|到期|个月|年|天/;
  for (const seg of t.split(/\s+/)){
    if (!seg) continue;
    if (KEYWORDS.test(seg)) continue;
    if (/^[零〇一二三四五六七八九十两0-9年月日天个]+$/.test(seg)) continue;
    out.name = seg.replace(/^(是|有)/, "").replace(/(的|了)$/, "").slice(0, 30);
    break;
  }
  return out;
}
/**
 * 把解析结果**只填空字段**地回填到表单（PRD §5.2 F2.7.4 ① / DoD 74）。
 * ⚠️ **绝不覆盖用户已手填的内容** —— 语音是辅助，不是覆盖。
 * ⚠️ 识别不出就留空（**不猜**）；只填空字段后**另一组的值保留**（F2.4 切换零破坏）。
 */
function applyVoiceToForm(f, parsed){
  const filled = [];
  if (!f || !parsed) return filled;
  f.fromVoice = f.fromVoice || {};
  if (!f.name && parsed.name){ f.name = parsed.name; filled.push("name"); }
  if (!f.prod && parsed.prod){ f.prod = parsed.prod; filled.push("prod"); }
  if (!f.shelfVal && parsed.shelfVal){ f.shelfVal = String(parsed.shelfVal); f.shelfUnit = parsed.shelfUnit; filled.push("shelf"); }
  if (!f.openDate && parsed.openDate){ f.openDate = parsed.openDate; filled.push("openDate"); }
  if (!f.openVal && parsed.openVal){ f.openVal = String(parsed.openVal); f.openUnit = parsed.openUnit; filled.push("openVal"); }
  filled.forEach(k => { f.fromVoice[k] = true; });
  // 录入方式分组随识别结果切换（§5.2 F2.7.4 ③）—— **只控制渲染哪一组**，另一组的值保留
  if (parsed.openDate || parsed.openVal) f.mode = "open";
  else if (parsed.prod || parsed.shelfVal) f.mode = "shelf";
  return filled;
}
function escapeHTML(s){ return String(s == null ? "" : s).replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c])); }

/* ============================================================================
 * 导出：给 Node 侧（jest / uvu / tools/*）用
 * ----------------------------------------------------------------------------
 * 浏览器里不需要这一段（函数已经是全局的）；Node 里 `require` 进来才有意义。
 * ⚠️ 导出清单由**实际成员自动生成** —— 少一个名字都会在 §14.5 L1 的对账断言里报出来。
 * ============================================================================ */
if (typeof module !== "undefined" && module.exports){
  module.exports = {
    // —— 数据（台账本体）——
    getDB: function(){ return DB; },
    setDB: function(v){ DB = v; return DB; },
    // —— 纯逻辑成员 ——
    addBit, addDays, addMonths, addYears, alertBucket,
    applyBatchDefaults, applySeedDemo, applyVoiceToForm, blankForm, buildSeed,
    calcExpiry, calcOpenExpiry, canDeleteCategory, cdClass, cnToNum,
    compoundTail, daysBetween, daysParts, decorate, effectiveExpiry,
    escapeHTML, exportPayload, findTool, fmtRemain, fmtShelf,
    fromISO, groupComplete, groupHasValue, hasBit, inDND,
    isHalfGroup, isoFromCn, lastShelfOf, openExpiryOf, pad,
    parseVoiceText, reachedBuckets, relDays, resolveDefaultTool, solveBack,
    solveProd, statCount, statusOf, toISO, today,
    unreadAlerts, validDirectExpiry,
    // —— 随附常量 ——
    CN_DIGIT: CN_DIGIT,
    DAY_MS: DAY_MS,
    DEFAULTS: DEFAULTS,
    SUGGEST_MAX_AGE: SUGGEST_MAX_AGE,
    TOOLS: TOOLS,
  };
}
