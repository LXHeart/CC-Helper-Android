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
/**
 * ⚠️ **r62 · 记账与待办转正**（模块 PRD §9.6 · ADR-003）：
 *   - `ledger` 由占位转 **live**；`todo` 新增为 **live**（工具箱页可进入）。
 *   - ⚠️ **`page` 字段是「工具自己的首页路由」**（工具箱页进入它时用它导航）：
 *     每条 live 工具都必须声明自己的首页路由。⚠️ **占位工具不得有 `page`**（它不可进入 → 没有落点）。
 *   - ⚠️ **`multi: true` = 多页工具**（记账 6 页 / 待办 5 页）：
 *     工具箱页进入它必须走 **`navigateTo`** 而不是 `reLaunch` ——
 *     `reLaunch` 会把页面栈清掉 → 用户在「记一笔」里返回时**回不到工具箱页**（同「瘦了么」）。
 *
 * ⚠️ **D-187 · 默认工具功能全量移除**（2026-11-03 产品决定）：
 *   - 「默认工具」= 冷启动直达某个工具 → 该功能连同**默认工具字段**整体删除，
 *     **默认工具的容错解析函数**一并删除 → **注册表里不再有默认工具的语义**。
 *   - 冷启动落点改为**恒定**（过渡期落工具箱页；新 IA 落今日总览）→ 由 `app.js` 决定，
 *     **不再由 L1 注册表推导**（`page` 字段只服务「工具箱页进入该工具」的导航）。
 *   - 存储根对象随之从 **15 键变 14 键**、`schemaVersion` 4 → 5（见 `DEFAULTS`）。
 */
/* ============================================================================
 * 严格日历日校验（2026-10-25 审查 CR-003 · PRD §6.4「日期输入合法性」表）
 * ----------------------------------------------------------------------------
 * ⚠️ **为什么必须有这一份**：JS 的 `new Date(2026, 1, 30)` 不报错、**滚成 3 月 2 日**
 *   → 识别回填 / 脏值若只查「日 ≤ 31」，非法日期会**静默变成另一天**后照常保存
 *   （到期日算错比不录入更糟，§16.1 底线）。
 * **唯一一份实现**：模型 ISO 归一（`normalizeExtracted`）、中文规则解析（`isoFromCn`）、
 *   直填判读（`validDirectExpiry`，两端保存入口也复用它）全部调它 —— 各写一份 = 判据必然漂。
 * 年份界（[1900,2100] / [1900,9999]）是**各字段自己的另一条规则**，由调用方在调它前后另判。
 * ⚠️ 本函数**不导出**：L1 导出集合与 PRD §14.5.1 成员清单逐名互锁（DoD 88③）→
 *   页面侧经已导出的 `validDirectExpiry`（同一份严格判读）使用。
 * ============================================================================ */
/** 年月日是否为**真实存在**的日历日（月 1–12；日 1–该月实际天数，2 月按闰年规则）。 */
function isRealCalendarDate(y, mo, da){
  if (!Number.isInteger(y) || !Number.isInteger(mo) || !Number.isInteger(da)) return false;
  if (mo < 1 || mo > 12 || da < 1) return false;
  const last = new Date(y, mo, 0).getDate();      // 当月最后一天（闰年由 Date 按公历算出）
  return da <= last;
}
const TOOLS = [
  { id:"expiry",    name:"保质期管家", desc:"记下家里东西的到期日，之后自动帮你倒计时", status:"live", page:"/pages/home/index" },
  { id:"ledger",    name:"记账",       desc:"随手记一笔，月底知道钱都去哪了",             status:"live", page:"/pages/ledger/index", multi:true },
  { id:"todo",      name:"待办",       desc:"记下要做的事，打开就知道今天该做什么",       status:"live", page:"/pages/todo/index", multi:true }
];
function findTool(id){ return TOOLS.find(t => t.id === id) || null; }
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
  // ⚠️ **r36 防御：`value` 可能是字符串**（语音抽取路径把期限值归一成字符串）。
  //   旧写法 `value <= 0` 对字符串 `"1"` 判 false → 放行 → `addMonths(d, "1")` 里
  //   `getMonth() + "1"` 变成**字符串拼接**（`"10" + "1" = "101"`）→ 算出 2033 年（实测）→ **到期日静默算错**。
  //   → **一律先转数字再算**（`Number("1")` = 1；非数字 → NaN → 下面 `isFinite` 拦掉）。
  const n = Number(value);
  if (!isFinite(n) || n <= 0) return null;
  let r = null;
  if (unit === "y") r = addYears(d, n);
  else if (unit === "m") r = addMonths(d, n);
  else r = addDays(d, n);
  // 防御：超大值会越界成 Invalid Date，进而 toISO 出 "NaN-NaN-NaN" 并被持久化
  if (!r || isNaN(r.getTime())) return null;
  return r;
}
/** 开封后可用至 */
function calcOpenExpiry(openISO, months){
  // ⚠️ **r36 防御：同 `calcExpiry`** —— `months` 传字符串会触发 `getMonth() + "12"` 的**字符串拼接**。
  const n = Number(months);
  if (!openISO || !isFinite(n) || n <= 0) return null;
  return addMonths(fromISO(openISO), n);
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
  // ⚠️ **严格日历日**（CR-003 统一到唯一一份实现）：旧写法是 `toISO(fromISO(s)) !== s`
  //   的往返比较，判据等价（2 月 30 日滚到 3 月 → 往返不等 → 拒）——
  //   现与 `isoFromCn` / `normDate` 同调 `isRealCalendarDate`，三处不可能漂。
  const m = s.match(/^(\d{4})-(\d{2})-(\d{2})$/);
  const y = Number(m[1]), mo = Number(m[2]), da = Number(m[3]);
  if (!isRealCalendarDate(y, mo, da)) return null;
  if (y < 1900 || y > 9999) return null;                   // §6.4：年下界 1900；到期日年上界 9999
  return fromISO(s);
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
  /**
   * ⚠️ **v5 · D-187（2026-11-03 产品决定）**：删除「默认工具」功能
   *   → 存储根对象从 **15 键变 14 键**（少了「默认工具」那个键）。
   *   ⚠️ **`schemaVersion` 必须一起 bump（4 → 5）** —— 理由与下面 r55 / r62 两处**完全同款**：
   *     ① **迁移脚本的触发条件就是版本号变化**（见 `storage.js` 的 `migrate()`）→ 不 bump 它
   *        就是死代码，老用户（v4 库）永远拿不到 v5 形状；
   *     ② **导出产物的形状变了**（14 键 → 14 键但键名不同）→ 版本号是导入方判断形状的唯一依据。
   *   ⚠️ **这是声明**：真正落库的是 `storage.load()` 的**白名单合并**（v5 恒 14 键），不是这里。
   */
  schemaVersion: 5,
  threshold: 7,
  notify: true,
  dnd: false,
  analytics: true,
  continuousMode: true,
  categories: [
    { id:"c_cos", name:"化妆品", def:true,  order:1 },
    { id:"c_food",name:"食品",   def:true,  order:2 },
    { id:"c_med", name:"药品",   def:true,  order:3 }
  ],
  items: [],
  /**
   * ⚠️ **r55 · 瘦了么（体重记录）**（PRD §5.7 / §7.5 · 模块 PRD B6.1~B6.3）：
   *   `weights` 是**新增的顶层数组** → 存储根对象由 **12 键变 14 键**，
   *   导出产物顶层由 **8 键变 10 键**（DoD 21 / DoD 22 同步改）。
   *   ⚠️ **`schemaVersion` 必须一起 bump（2 → 3）** —— 两条理由，缺一不可：
   *     ① **迁移脚本的触发条件就是版本号变化**（见下方注释）→ 不 bump 它就是死代码，
   *        老用户（v2 库）永远拿不到 `weights` 键；
   *     ② **导出产物的形状变了**（8 键 → 10 键）→ 版本号是导入方判断形状的唯一依据 →
   *        形状变了而版本号不变 = **版本号在说谎**（导入方无法分辨 8 键 / 10 键）。
   *   ⚠️ **这里只是声明**：真正落库时**必须新建数组**（字面量 `[]` / `slice()`），
   *     **不得**把本字段直接交给调用方去 push（共享引用 → 改一处污染全局）。
   */
  weights: [],
  /**
   * ⚠️ **r55 · 瘦了么（体重记录）的「工具设置」默认形状**（模块 PRD §6.6 / F-05 / F-07）：
   *   `{unit, heightCm, targetWeightG, targetDate, onboarded}`。
   *   - `unit`：显示单位（kg / jin / lb）—— **显示层偏好**，切换**不重算历史数据**（B1.7 / F07-B5）
   *   - `heightCm`：身高（cm，**可空**）—— 只用于算 BMI（F07-B6）
   *   - `targetWeightG`：目标体重（**整数克**，可空）—— F05-B3：> 0 且 ≤ 500 kg，**不套记录区间**
   *   - `targetDate`：目标日期（`YYYY-MM-DD`，可空）—— F05：**允许过去**
   *   - `onboarded`：首启引导是否已看过（布尔）
   *   ⚠️ **目标/身高/单位必须随备份导出**（F07-B8）→ 所以它们**在存储根对象里**、
   *     **不是**藏在某个别的存储键里（藏起来 = 备份恢复后静默清空 = 用户白设了一次）。
   *   ⚠️ **这是共享对象引用** —— 落库时**必须克隆**（`Object.assign({}, DEFAULTS.weightSettings)`），
   *     **不得**把它直接交给写入路径去改（改了就是污染全局默认值）。
   *     归一化（脏值收敛）由 `utils/weight.js` 的 `normSettings()` 负责（**唯一一份**）。
   */
  weightSettings: { unit: "kg", heightCm: null, targetWeightG: null, targetDate: "", onboarded: false },
  /**
   * ⚠️ **r62 · 记账（ledger）的账目**（模块 PRD B5.1~B5.6 · F-01 / F-02 / F-05）：
   *   `ledgerEntries` 是**新增的顶层数组** → 存储根对象由 **14 键变 15 键**（r62 当时；
   *   D-187 删掉「默认工具」那个键后 **v5 回到 14 键**），
   *   导出产物顶层由 **10 键变 11 键**（DoD 21 / DoD 22 / DoD 43 同步改）。
   *   ⚠️ **`schemaVersion` 必须一起 bump（3 → 4）** —— 两条理由，缺一不可：
   *     ① **迁移脚本的触发条件就是版本号变化**（见 `storage.js` 的 `migrate()`）→ 不 bump 它就是死代码，
   *        老用户（v3 库）永远拿不到 `ledgerEntries` 键；
   *     ② **导出产物的形状变了**（10 键 → 11 键）→ 版本号是导入方判断形状的唯一依据 →
   *        形状变了而版本号不变 = **版本号在说谎**。
   *   ⚠️ **记账与保质期台账共用同一个存储根对象**（B5.6：清空全部数据时一并清空）→
   *     但**记账设置页的「清空账目」只清账目**，台账不受影响（F-06-AC-07）。
   *   ⚠️ **待办（todo）不在这个根对象里** —— 它用**独立存储键**
   *     （模块 PRD §6.1：不同 storage key、不并进保质期管家导出）。
   *   ⚠️ **这里只是声明**：真正落库时**必须新建数组**（字面量 `[]` / `slice()`），
   *     **不得**把本字段直接交给调用方去 push（共享引用 → 改一处污染全局）。
   */
  ledgerEntries: []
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
 * 导出产物（PRD §5.7 / §7.3）：顶层键集合**恰好**是 11 键
 * {schemaVersion, exportedAt, threshold, notify, dnd, analytics, categories, items, weights, weightSettings, ledgerEntries}，与本地存储同构 → 可直接回导。
 * ⚠️ 别把 `analytics` 漏掉（DoD 43）：漏了 → 备份恢复会把用户关闭的「使用数据」静默复位为开启。
 * ⚠️ **别把 `weights` 漏掉**（r55 · DoD 21/22 同款口径）：漏了 → 瘦了么的体重记录
 *   **不会被备份带走**（模块 PRD B6.2「体重随现有导出备份一起带走」落空 = 静默失败）。
 *   ⚠️ `DB.weights || []`：`weights` 缺失时**也要有这个键** ——
 *   `JSON.stringify` 会**丢掉值为 undefined 的键** → 顶层就变成 10 键 → 「恰好 11 键」这条不变量按路径而异。
 * ⚠️ **别把 `weightSettings` 漏掉**（r55 · F07-B8）：目标体重 / 身高 / 显示单位**属于工具设置**，
 *   **随备份导出**（漏了 → 备份恢复后目标与身高静默清空 = 用户白设了一次）。
 * 紧凑 JSON（不加缩进）：剪贴板方案下体积直接可感知。
 */
function exportPayload(){
  return JSON.stringify({
    schemaVersion: DB.schemaVersion || DEFAULTS.schemaVersion,
    exportedAt: new Date().toISOString(),
    threshold: DB.threshold, notify: DB.notify, dnd: DB.dnd,
    analytics: DB.analytics !== false,   // 必须导出：否则备份恢复会把用户的「关闭埋点」静默复位
    categories: DB.categories, items: DB.items,
    weights: DB.weights || [],            // 体重记录随备份一起带走（B6.2）
    // ⚠️ **必须克隆**（DEFAULTS.weightSettings 是共享引用）→ 直接写出去会把全局默认值改掉
    weightSettings: DB.weightSettings || Object.assign({}, DEFAULTS.weightSettings),
    // ⚠️ **r62 · 账目随备份一起带走**（记账模块 PRD B5.5 / S8）：
    //   漏了 → 用户备份恢复后**账目全部消失**（用户以为备份了，其实没带走）= 静默失败。
    //   ⚠️ `DB.ledgerEntries || []`：`ledgerEntries` 缺失时**也要有这个键** ——
    //   `JSON.stringify` 会**丢掉值为 undefined 的键** → 顶层就变成 10 键 → 「恰好 11 键」这条不变量按路径而异。
    ledgerEntries: DB.ledgerEntries || []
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
/** 分类 id 是否仍存在（CR-010：`lastCategory` 等引用的防御判据 —— 唯一一份）。
 *  ⚠️ 不导出（DoD 88③ 导出集合互锁）：页面侧自判时用同一语义的 `categories.some`。 */
function categoryExists(id){
  return !!(DB && Array.isArray(DB.categories) && id &&
            DB.categories.some(c => c.id === id));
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
  // ⚠️ **预填前必须确认分类仍存在**（CR-010）：分类删除后 `lastCategory` 成悬空引用，
  //   直接采用 → 新物品挂一个已删分类（界面显示「未分类」、筛选对不上）→ 必须防御。
  if (!f.cat && DB && DB.lastCategory && categoryExists(DB.lastCategory)) f.cat = DB.lastCategory;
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
  // ⚠️ **严格日历日校验**（CR-003）：只查「日 ≤ 31」会放行 2 月 30 日 / 4 月 31 日 /
  //   非闰年 2 月 29 日 → 回填后到期计算把日期滚成另一天（静默算错）→ 必须按月实际天数拒。
  if (!isRealCalendarDate(y, mo, da)) return "";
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
 * **数「抽到了几个可用字段」**（PRD §5.2 F2.7.3 / F2.7.4 / DoD 106④）。
 *
 * ⚠️ **必须是唯一的一份实现**（r36 踩坑）：`parseVoiceText`（规则兜底）、
 *   `normalizeExtracted`（大模型归一）、`mergeExtracted`（合并）三个产出者
 *   **各数各的** → 同一个结果在不同路径上得到不同的数 → 五类判定开始漂。
 *   → 三处**全调这一个**。
 *
 * ⚠️ **数的是「可用字段」，不是「听到的字段」**：组合期限那一组**整组留空**
 *   （`shelfVal` / `openVal` 都是空串）→ **不计数** —— 它没被采纳，不能算「抽到了」。
 * ⚠️ **相对日期被拒的字段同样不计数**（留空 = 没抽到）。
 */
function countExtracted(o){
  if (!o || typeof o !== "object") return 0;
  let n = 0;
  if (o.name) n++;
  if (o.prod) n++;
  if (o.shelfVal) n++;
  if (o.openDate) n++;
  if (o.openVal) n++;
  if (o.direct) n++;
  return n;
}
/**
 * 语音文本 → 结构化字段（**纯函数**，PRD §5.2 F2.7.4 / DoD 75）。
 * ⚠️ 返回的每个字段都可能是空串 —— 空串表示「没识别出来」，**不是**「填了默认值」。
 * ⚠️ `compoundShelf` / `compoundOpen` = **留空的原因**（组合期限），不是「没听懂」。
 * ⚠️ **`extracted` = 抽到了几个可用字段**（`countExtracted`）——
 *   五类判定（`classifyVoiceResult`）**靠它区分 `no_field` 与 `not_extracted`**：
 *   规则兜底路径若不产出这个计数 → 「抽到了但表单里已有值」会被误判成
 *   「一个都没抽到」→ 谎报「没听出物品信息」（r36 实测真 bug）。
 */
function parseVoiceText(raw){
  const out = { name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m",
                compoundShelf:false, compoundOpen:false, extracted:0 };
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

  // ④ 名称 = 第一个「不是关键词、也不是纯数字、也不是规格词」的片段
  //    ⚠️ **r27 修正（实测抓到的真实现缺口）**：
  //    MiniMax ASR 的真实转写是「纯牛奶**生产日期是**二千零二十六年十月一日，保质期六个月。」
  //    —— 名称与「生产日期」之间**没有标点** → 整段命中关键字 → **旧规则把整段跳过 → 名称抽不出来**
  //    → 而**名称是保存的必填项** → 语音通道等于白录（用户还得手打名字）。
  //    → 新规则：**片段命中关键字时，取「首个关键字之前」的部分**作为候选（可能为空 → 跳过该片段）。
  const KEYWORDS = /生产日期|生产日|开封日期|开封日|开封后|开封|保质期|保质|有效期|日期|期限|到期|个月|年|天/;
  // ⚠️ **规格类词**：包装上印的规格行**不是物品名**（「净含量：250mL」不是「纯牛奶」）—— OCR 通道尤其容易踩。
  const SPEC_WORDS = /净含量|净重|毛重|规格|容量|重量|体积|产地|储存|贮存|配料|营养|条形码|许可证|执行标准/;
  for (const seg of t.split(/\s+/)){
    if (!seg) continue;
    // ① 命中关键字 → 取**首个关键字之前**的部分（r27）
    let cand = seg;
    const km = seg.match(KEYWORDS);
    if (km) cand = seg.slice(0, km.index);
    if (!cand) continue;
    // ② 纯数字 / 纯数字单位（2026、6、2026年10月1日）→ 不是名称
    if (/^[零〇一二三四五六七八九十两0-9年月日天个]+$/.test(cand)) continue;
    // ③ **必须含至少一个汉字** → 排除 "m" / "L" / "250mL" 这类片段（r27）
    if (!/[一-龥]/.test(cand)) continue;
    // ④ 规格类片段 → 不是名称（r27）
    if (SPEC_WORDS.test(cand)) continue;
    out.name = cand.replace(/^(是|有)/, "").replace(/(的|了)$/, "").slice(0, 30);
    if (out.name) break;
  }
  // ⚠️ **产出「抽到了几个」**（`countExtracted`）—— 五类判定靠它区分
  //   「抽到了但表单里已有值」（`no_field`）与「一个都没抽到」（`not_extracted`）。
  out.extracted = countExtracted(out);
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
  // ⚠️ **r36：直填到期日组**（§5.2 F2.7.4 / §6.1.6）——
  //   「有效期到 2027 年 3 月 31 号」必须能进**直填组**（旧规则解析器不支持，只有大模型抽得出）。
  //   ⚠️ **直填组是单字段成组**（无半组形态）→ 只填 `directExpiry` 一个字段。
  if (!f.directExpiry && parsed.direct){ f.directExpiry = parsed.direct; filled.push("directExpiry"); }
  filled.forEach(k => { f.fromVoice[k] = true; });
  // 录入方式分组随识别结果切换（§5.2 F2.7.4 ③）—— **只控制渲染哪一组**，另一组的值保留
  // ⚠️ **r36：按 F2.7.8 ③ 的规格决定切哪一组**：
  //   - 只识别到开封组 → `open`；只识别到生产组 → `shelf`；只识别到直填组 → `direct`；
  //   - **两组都识别到 → 切到「到期更早」的那一组**（§6.1.6「多组同填取最早者」）。
  //   ⚠️ **只切渲染、不动值**（§6.4「切换不清空另一组」）→ 用户仍能看到两组都被填上了。
  //   ⚠️ **到期日算不出来时**（如只有生产日期、还没填保质期）→ **退回优先级**（开封 > 生产 > 直填）。
  const shelfDate = (parsed.prod && parsed.shelfVal)
    ? (calcExpiry(parsed.prod, Number(parsed.shelfVal), parsed.shelfUnit) ? toISO(calcExpiry(parsed.prod, Number(parsed.shelfVal), parsed.shelfUnit)) : "")
    : "";
  const openDate = (parsed.openDate && parsed.openVal)
    ? (calcExpiry(parsed.openDate, Number(parsed.openVal), parsed.openUnit) ? toISO(calcExpiry(parsed.openDate, Number(parsed.openVal), parsed.openUnit)) : "")
    : "";
  const directDate = parsed.direct || "";
  const hasShelf = !!(parsed.prod || parsed.shelfVal);
  const hasOpen  = !!(parsed.openDate || parsed.openVal);
  const hasDirect = !!directDate;
  if (hasShelf && hasOpen && shelfDate && openDate){
    f.mode = (openDate <= shelfDate) ? "open" : "shelf";     // 取**更早**者
  } else if (hasShelf && hasDirect && shelfDate && directDate){
    f.mode = (directDate <= shelfDate) ? "direct" : "shelf";
  } else if (hasOpen && hasDirect && openDate && directDate){
    f.mode = (directDate <= openDate) ? "direct" : "open";
  } else if (hasOpen){
    f.mode = "open";
  } else if (hasShelf){
    f.mode = "shelf";
  } else if (hasDirect){
    f.mode = "direct";
  }
  return filled;
}
/**
 * **大模型语义抽取结果的校验与归一**（PRD §5.2 F2.7.4 / §16.2 #23 已决 A / DoD 106）。
 *
 * ⚠️ **为什么模型输出必须在这里再校验一遍**（F2.7.4 三条底线）：
 *   模型说「二零二六年」也得自己判年份区间；模型说「保质期两年三个月」也得自己判组合期限；
 *   模型说「还有 3 天」**必须被拒**（基准是设备本地日期 → 不许交给模型算）。
 *   → **模型说什么都不能直接填进表单**（§16.1：错值比空值危险）。
 *
 * @param {Object} raw 大模型返回的结构化对象（字段名见下）
 * @returns {Object} 与 `parseVoiceText` **同构**的结果对象（空串 = 没抽出来）
 */
function normalizeExtracted(raw){
  const out = { name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m",
                direct:"", compoundShelf:false, compoundOpen:false, extracted:0 };
  if (!raw || typeof raw !== "object") return out;

  // ① 名称：必须是字符串、去空白、限长；**必须含汉字**（排除 "m" / "250mL"）
  if (typeof raw.name === "string"){
    const nm = raw.name.replace(/^\s+|\s+$/g, "").slice(0, 30);
    if (nm && /[一-龥]/.test(nm)) out.name = nm;
  }

  // ② 日期：模型给 ISO 串（`YYYY-MM-DD`）或中文年月日 → **一律过客户端校验**
  //    ⚠️ 年份区间用 `isoFromCn` 同款（1900–2100；到期日年上界 9999 由 §6.4 另管）
  function normDate(v){
    if (typeof v !== "string") return "";
    const s = v.trim();
    if (!s) return "";
    let m = s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/);
    if (m){
      const y = Number(m[1]), mo = Number(m[2]), da = Number(m[3]);
      // ⚠️ **年份区间必须与 `isoFromCn` 同源（1900–2100）** —— 口径不一致 = 模型可绕过上限
      //   （r36 实测：写成 9999 时 `3026-10-24` 被放行 → 底线① 漏了 → 已修）
      if (y < 1900 || y > 2100) return "";
      // ⚠️ **严格日历日校验**（CR-003）：模型说 `2026-02-30` 也必须拒 ——
      //   只查「日 ≤ 31」会让到期日静默滚成 3 月（§16.1：错值比空值危险）。
      if (!isRealCalendarDate(y, mo, da)) return "";
      return y + "-" + pad(mo) + "-" + pad(da);
    }
    // 中文年月日 → 走 `isoFromCn`（自带 1900–2100 与「不合法返回空串」）
    m = s.match(/([零〇一二三四五六七八九十两百千万0-9]{2,8})年\s*([零〇一二三四五六七八九十两百千万0-9]{1,3})月\s*([零〇一二三四五六七八九十两百千万0-9]{1,3})[日号]/);
    if (m) return isoFromCn(m[1], m[2], m[3]);
    return "";
  }
  out.prod = normDate(raw.prodDate || raw.prod);
  out.openDate = normDate(raw.openDate);
  out.direct = normDate(raw.directDate || raw.direct);

  // ③ 期限：数字 + 单位；**组合期限整组留空**（DoD 83-84 不变）
  //    ⚠️ 「有效期至 X」是**一个**到期日（年+月是完整写法）→ **不是**组合期限
  function normDur(v, u){
    if (v == null || v === "") return "";
    const n = Number(v);
    if (!isFinite(n) || n <= 0 || n > 9999) return "";
    if (u === "y" || u === "m" || u === "d") return String(n);
    return "";
  }
  if (raw.compoundShelf === true || raw.shelfCompound === true){ out.compoundShelf = true; }
  else{
    const sv = normDur(raw.shelfVal, raw.shelfUnit);
    if (sv){ out.shelfVal = sv; out.shelfUnit = raw.shelfUnit; }
  }
  if (raw.compoundOpen === true || raw.openCompound === true){ out.compoundOpen = true; }
  else{
    const ov = normDur(raw.openVal, raw.openUnit);
    // ⚠️ 开封后期限**只允许 m/d**（与规则解析器同口径；「开封后能放一年」不擅自换算）
    if (ov && raw.openUnit !== "y"){ out.openVal = ov; out.openUnit = raw.openUnit; }
  }

  // ④ **相对日期必须被拒**（F2.7.4 底线②）：模型若给了「还有 3 天 / 下周三」之类 → **留空**
  if (typeof raw.relative === "string" && raw.relative.trim()){
    // 显式带相对语义的字段 → 一律丢弃（不猜基准）
    out.prod = ""; out.openDate = ""; out.direct = "";
  }

  // ⑤ **抽出计数**（`extracted`）—— ⚠️ **这是 `not_extracted` 判定的依据**
  //    （判「抽到了几个」，**不是**判「填进去了几个」—— 判据方向错了会把成功当成失败）
  //    ⚠️ **计数只有一份实现**（`countExtracted`）—— 三个产出者各数各的必然漂（r36）。
  out.extracted = countExtracted(out);
  return out;
}
/**
 * **合并大模型抽取结果与规则解析器兜底结果**（PRD §5.2 F2.7.4 / §16.2 #23 / DoD 106）。
 *
 * ⚠️ **主路径优先、兜底补空**：
 *   大模型抽到的字段**优先**；它没抽到的字段 → 用规则解析器的结果**补上**
 *   → 自由表达在主路径成功，句式表达在兜底路径也能成 → **两者都不浪费**。
 * ⚠️ **绝不用兜底结果覆盖主路径**（主路径更准）。
 *
 * @param {Object} llm      `normalizeExtracted` 的产物（可能为 null = 大模型不可用）
 * @param {Object} fallback `parseVoiceText` 的产物（规则兜底）
 * @returns {Object} 合并后的同构结果
 */
function mergeExtracted(llm, fallback){
  const a = llm && typeof llm === "object" ? llm : null;
  const b = fallback && typeof fallback === "object" ? fallback : null;
  const out = { name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m",
                direct:"", compoundShelf:false, compoundOpen:false, extracted:0,
                usedFallback:false, usedLlm:false };
  // ① 逐字段：主路径优先，兜底补空
  // ⚠️ **期限的「值 + 单位」必须成对取** —— 只取值不取单位会把「6 个月」变成「6 年」
  // ⚠️ **值一律归一成字符串** —— 规则解析器给数字、归一器给字符串，类型不一致会让
  //   下游的 `if (!f.shelfVal)` 在 `0` 与 `"0"` 上判断不同（r36 实测）
  const pick = (k, fbKey)=>{
    if (a && a[k]) { out[k] = a[k]; return true; }
    if (b && b[fbKey || k]) { out[k] = b[fbKey || k]; out.usedFallback = true; return true; }
    return false;
  };
  pick("name"); pick("prod"); pick("openDate");
  if (a && a.shelfVal){ out.shelfVal = String(a.shelfVal); out.shelfUnit = a.shelfUnit; out.usedLlm = true; }
  else if (b && b.shelfVal){ out.shelfVal = String(b.shelfVal); out.shelfUnit = b.shelfUnit; out.usedFallback = true; }
  if (a && a.openVal){ out.openVal = String(a.openVal); out.openUnit = a.openUnit; out.usedLlm = true; }
  else if (b && b.openVal){ out.openVal = String(b.openVal); out.openUnit = b.openUnit; out.usedFallback = true; }
  // 直填到期日：只有大模型会给（规则解析器 v1.0 不支持）
  if (a && a.direct){ out.direct = a.direct; out.usedLlm = true; }
  // 组合期限：任一路标了 → 整组留空（**不得**被另一路覆盖掉）
  out.compoundShelf = !!(a && a.compoundShelf) || !!(b && b.compoundShelf);
  out.compoundOpen  = !!(a && a.compoundOpen)  || !!(b && b.compoundOpen);
  if (out.compoundShelf){ out.shelfVal = ""; }
  if (out.compoundOpen){ out.openVal = ""; }
  // 抽出计数（合并后的实际抽出数）—— ⚠️ **同一个 `countExtracted`**（不另数一遍）
  out.extracted = countExtracted(out);
  return out;
}
/**
 * **识别结果分类（五类）**（PRD §5.2 F2.7.3 / §12 / DoD 106）。
 *
 * ⚠️ **`no_field` 与 `not_extracted` 必须分开**（r36）：
 *   - `no_field`      = **抽到了**字段，但表单里那些字段**已有值** → 一个都没填进去；
 *   - `not_extracted` = **一个字段都没抽到** → 必须告诉用户「换个说法或手填」。
 *   旧写法把两者混成 `no_field` 且文案固定「识别到的内容表单里已经有了」→ 对后者是**谎报**。
 *
 * ⚠️ **判定顺序不可颠倒**：
 *   先看「抽到了几个」→ 再看「填进去几个」。
 *   **绝不能**用「填进去几个」倒推「抽到了几个」（表单已填满时，抽取可能完全成功）。
 *
 * @param {Object} parsed 抽取结果（**必须**带 `extracted` 计数 —— 三个产出者都有）
 * @param {Array}  filled 实际填入的字段名数组
 * @param {boolean} hasText 上游是否返回了非空文本
 * @returns {string} `filled` / `no_field` / `not_extracted` / `empty`
 */
function classifyVoiceResult(parsed, filled, hasText){
  if (!hasText) return "empty";
  // ⚠️ **只认 `parsed.extracted`** —— 抽取结果的**契约**：
  //   每个产出者（`parseVoiceText` / `normalizeExtracted` / `mergeExtracted`）
  //   **必须**带这个计数，且都用**同一个** `countExtracted` 产出它。
  // ⚠️ **不得在此处现数**（r36 踩坑）：那会是**第二份计数实现** → 两处必然漂；
  //   也**不得**把「缺计数」当成 0（= 一个都没抽到）→ 谎报「没听出物品信息」。
  const extracted = (parsed && typeof parsed.extracted === "number") ? parsed.extracted : 0;
  const n = filled && filled.length ? filled.length : 0;
  if (n > 0) return "filled";
  // ⚠️ **先判「抽到了没」** —— 一个都没抽到 → `not_extracted`（不是「表单里已经有了」）
  if (extracted <= 0) return "not_extracted";
  // 抽到了、但一个都没填进去 → 表单里那些字段**已有值**
  return "no_field";
}
function escapeHTML(s){ return String(s == null ? "" : s).replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c])); }

/* ============================================================================
 * 识别通道的错误分类（PRD §5.2 F2.7.3 / F2.8.4 · r33 · DoD 104）
 * ----------------------------------------------------------------------------
 * ⚠️ **为什么要有这一层**：识别失败的原因**必须能被区分**，
 *   否则用户只会看到「识别失败，请手填」——
 *   他不知道该重录、该查网络、还是该查密钥，
 *   **更不知道自己是撞上了「后台没配 request 合法域名」的那个版本**（§14.5 L3 #15）。
 *   → 后台看到的失败率是**同一个数字**，定位不了问题；用户看到的是**同一句话**，解决不了问题。
 *
 * ⚠️ **必须是纯函数、且两端共用这一份**（物理同源的 `core.js`）——
 *   两端各写一份 = 两套映射 = 迟早分叉（r30 白名单下沉共享层踩过同一个坑）。
 *
 * ⚠️ **闭集就是 §12 `err` 字段的枚举来源**（`AI_ERROR_KINDS`）——
 *   白名单里 `err` 的取值闭集**直接引用这个常量**，
 *   → 「分类函数能返回的值」与「埋点允许上报的值」**结构上不可能分叉**。
 * ============================================================================ */
const AI_ERROR_KINDS = ["no_key","domain_blocked","network","auth","rate_limit","server","client","bad_response","upstream","no_image","unknown"];

/**
 * 底层错误码 → 用户可诊断的分类（r33 · DoD 104③）。
 *
 * @param {string} code 底层错误码（`no_key` / `domain_blocked` / `network` / `http_<status>` /
 *                       `bad_json` / `bad_shape` / `upstream_<code>` / `no_image` …）
 * @returns {string} `AI_ERROR_KINDS` 里的一个分类（**永远**是闭集内的值 → 不会产出白名单外的枚举）
 */
function classifyAiError(code){
  const c = (typeof code === "string") ? code : "";
  if (!c) return "unknown";
  if (c === "no_key") return "no_key";
  if (c === "domain_blocked") return "domain_blocked";
  if (c === "network") return "network";
  if (c === "no_image") return "no_image";
  if (c === "bad_json" || c === "bad_shape") return "bad_response";
  if (c.indexOf("upstream_") === 0) return "upstream";
  if (c.indexOf("http_") === 0){
    const st = parseInt(c.slice(5), 10);
    if (st === 401 || st === 403) return "auth";      // 密钥无效 / 无权限
    if (st === 429) return "rate_limit";              // 被限流
    if (st >= 500) return "server";                   // 上游服务异常
    if (st >= 400) return "client";                   // 其余 4xx：请求被拒绝
  }
  return "unknown";
}

/* ============================================================================
 * 导出：给 Node 侧（jest / uvu / tools/*）用
 * ----------------------------------------------------------------------------
 * 浏览器里不需要这一段（函数已经是全局的）；Node 里 `require` 进来才有意义。
 * ⚠️ 导出清单由**实际成员自动生成** —— 少一个名字都会在 §14.5 L1 的对账断言里报出来。
 * ============================================================================ */
/* ============================================================================
 * 埋点上报白名单（PRD §12 / DoD 102 · r30）
 * ----------------------------------------------------------------------------
 * ⚠️ **这份表是「共享层」的单一事实源 —— 两端必须共用同一份**：
 *   原型（`prototype/index.html` 的 `track()`）与小程序端（`miniprogram/utils/track.js`）
 *   **都从本文件取**，**不得**各写一份。
 *   → 两份表 = 两套真相 → 改 §12 时漏改一端 → 两端上报字段**悄悄分叉**（r29 修的正是这一类病）。
 *   → **物理同源**（同一份 `core.js`，两端逐字节一致）才是根治。
 * ⚠️ **它只回答「什么能报」** —— **上报动作本身留在页面层**（见文件头「边界」一节）。
 *   本文件**只放纯数据**，不得出现任何宿主 API（文件头已逐条列明）。
 * ⚠️ **落点是数据、不是纪律**：不在白名单里的字段**直接丢弃**，而不是「应该没人传错」。
 * ============================================================================ */
const TRACK_ALLOWED = {
  home_view:          ["item_count", "filter", "expired", "expiring", "normal", "unread_count"],
  filter_tap:        ["filter_type", "filter_value"],
  filter_clear:      ["from_filter"],
  bell_click:        ["unread_count"],
  alert_center_view: ["unread_count", "expired", "expiring"],
  ack_item:          ["item_id", "bucket"],
  ack_all:           ["count"],
  add_start:         ["from", "last_category"],
  add_success:       ["category", "has_open_date", "has_direct_expiry", "shelf_unit", "is_expiring", "editing"],
  add_fail:          ["fail_field"],
  voice_example_view:[],
  voice_record:      ["skipped_example"],
  voice_result:      ["result", "text_len", "duration_ms", "filled", "err"],
  // ⚠️ **r27：图片识别事件**（§12）——
  //   与 `voice_result` 同构，但**少一个字段**：图片识别**没有音频时长**
  //   → **不得**补一个 `duration_ms: 0`（那是**假字段**，后台会读成「时长 0 毫秒」）。
  //   **绝不报图片本身，也绝不报识别文本**（只报长度与枚举）。
  // ⚠️ **r33：新增 `err`**（失败原因分类）—— **只报分类**，不报上游返回体 / 错误堆栈 / 密钥。
  ocr_result:        ["result", "text_len", "filled", "err"],
  detail_view:       ["item_id", "remaining_days", "status"],
  item_delete:       ["item_id", "status", "age_days"],
  category_create:   ["name_len"],
  threshold_change:  ["from", "to"],
  notify_toggle:     ["enabled"],
  analytics_toggle:  ["enabled"],
  data_export:       ["count"],
  data_clear:        ["count"],
  // ⚠️ **r55 · 瘦了么（体重记录）事件**（§12 · 模块 PRD §6.7）——
  //   ⚠️ **绝不报体重数值**：体重是**敏感个人信息**（§5.8 隐私 / 模块 PRD B6.4）
  //   → 一期只报**笔数、单位枚举与来源枚举**。
  weight_home_view:      ["entry_count"],
  weight_record_create:  ["source", "unit"],
  weight_record_edit:    ["source"],
  weight_record_delete:  ["source"],
  weight_stats_view:     [],
  weight_target_set:     [],
  // ⚠️ **r59 · 瘦了么语音三事件**（阶段三 S3 · 模块 PRD §6.7 / §9.2.6）——
  //   ⚠️ **登记了 = 必须真的有人调**：阶段二**故意不登记**（登记了却没人调 = 后台建了事件却永远没数据），
  //     阶段三**通道真的实现了**才补上。
  //   ⚠️ **`weight_voice_record` 没有字段**：示例是否被跳过由 `weight_voice_example_view` 单独表达，
  //     **不再抄保质期管家的 `skipped_example`**（本模块没有「跳过示例」这个动作）。
  //   ⚠️ **只报长度与枚举**：识别原文与体重数值**一律不上报**（F03-B15 / §5.8 隐私）。
  weight_voice_example_view: [],
  weight_voice_record:      [],
  weight_voice_result:      ["result", "text_len"],
  // ⚠️ **r62 · 记账（ledger）事件**（记账模块 PRD §6.7）——
  //   ⚠️ **绝不报金额**：金额是财务明细，与项目「业务数据不出设备」的口径不合
  //     → 一期只报**笔数、分类 ID 与来源枚举**。
  //   ⚠️ **绝不报 `rawText` / `note`**（识别原文与用户自填字符串一律不上报）。
  ledger_home_view:         ["entry_count"],
  ledger_entry_create:      ["type", "category_id", "source"],
  ledger_entry_edit:        ["category_id", "source"],
  ledger_entry_delete:      ["source"],
  ledger_voice_example_view:[],
  ledger_voice_record:      [],
  ledger_voice_result:      ["result", "text_len"],
  ledger_image_result:      ["result", "kind"],
  ledger_stats_view:        [],
  // ⚠️ **r62 · 待办（todo）事件**（待办模块 PRD §2.1 / §5.2）——
  //   ⚠️ **绝不报标题 / 备注 / 到期日**（业务数据不出设备）。
  //   ⚠️ **`repeat` 报的是「重复规则」**：无重复时页面报 `"none"`
  //     （数据模型里是空字符串 → 直接上报 `""` 会不在枚举闭集里 → 被**直接丢弃**）。
  todo_home_view:        ["task_count"],
  todo_task_create:      ["source", "repeat"],
  todo_task_edit:        ["repeat"],
  todo_task_delete:      [],
  todo_task_complete:    ["repeat"],
  todo_task_undo:        ["repeat"],
  todo_voice_example_view:[],
  todo_voice_record:      [],
  todo_voice_result:      ["result", "text_len"],
  todo_export:           ["count"]
};

const TRACK_ENUMS = {
  "filter_tap.filter_type": ["cat", "status"],
  "filter_clear.from_filter": ["cat", "status"],
  "add_start.from": ["fab", "edit"],
  "add_success.shelf_unit": ["y", "m", "d"],
  "add_fail.fail_field": ["cat", "name", "prod", "shelf", "open", "form"],
  "voice_result.result": ["filled", "no_field", "not_extracted", "empty", "error"],
  "ocr_result.result":   ["filled", "no_field", "not_extracted", "empty", "error"],
  // ⚠️ **r33：`err` 的闭集直接引用 `AI_ERROR_KINDS`**（不是另抄一份）——
  //   → 「分类函数能返回的值」与「埋点允许上报的值」**结构上不可能分叉**（DoD 104③⑥）。
  "voice_result.err": AI_ERROR_KINDS,
  "ocr_result.err":   AI_ERROR_KINDS,
  "ack_item.bucket": ["T3", "T7", "T15", "T30", "3", "1", "0", "E"],
  "detail_view.status": ["expired", "expiring", "normal", "invalid"],
  "item_delete.status": ["expired", "expiring", "normal", "invalid"],
  // ⚠️ **r55 · 瘦了么的枚举闭集**（模块 PRD §6.7）——
  //   ⚠️ **这里是字面量，不是引用 `utils/weight.js`**：本文件是**两端共享层**，
  //     `prototype/core.js` 在浏览器里裸加载，**不能 require** 小程序端的模块。
  //   → 代价是「两处字面量可能漂移」→ 补偿：**`miniprogram/tests/weight.test.js` 有一条
  //     第三方参照断言**，把本表与 `weight.js` 的 `WT_UNITS` / `WT_SOURCE_*` **逐项对账**。
  "weight_record_create.source": ["manual", "voice"],
  "weight_record_create.unit":   ["kg", "jin", "lb"],
  "weight_record_edit.source":   ["manual", "voice"],
  "weight_record_delete.source": ["manual", "voice"],
  // ⚠️ **r59 · 瘦了么语音的结果闭集**（阶段三 S3 · 模块 PRD §9.2.6）——
  //   ⚠️ **`fallback` 不是失败**（F03-B12）：大模型抽不出、**规则兜底抽出来了** →
  //     识别是成功的 → **不得**报 `error`。
  //   ⚠️ `error` **只**表示「识别通道本身失败」（ASR 失败）。
  //   ⚠️ 与保质期管家的 `voice_result.result`（5 值）**故意不同** → 单开一条闭集。
  "weight_voice_result.result": ["ok", "fallback", "empty", "error"],
  // ⚠️ **r62 · 记账（ledger）的枚举闭集**（记账模块 PRD §6.7）——
  //   ⚠️ **`fallback` 不是失败**：大模型抽不出、**规则兜底抽出来了** → 识别是成功的
  //     → **不得**报 `error`；`error` **只**表示「识别通道本身失败」。
  //   ⚠️ `kind` 是**素材类型**：账单截图 / 纸质小票 / 分不清（三值闭集）。
  //   ⚠️ **绝不报金额** → 金额压根不在白名单里（白名单外的字段会被**直接丢弃**）。
  "ledger_entry_create.type":   ["expense", "income"],
  "ledger_entry_create.source": ["manual", "voice", "image"],
  "ledger_entry_edit.source":   ["manual", "voice", "image"],
  "ledger_entry_delete.source": ["manual", "voice", "image"],
  "ledger_voice_result.result": ["ok", "fallback", "empty", "error"],
  "ledger_image_result.result": ["ok", "fallback", "empty", "error"],
  "ledger_image_result.kind":   ["screenshot", "receipt", "unknown"],
  // ⚠️ **r62 · 待办（todo）的枚举闭集**（待办模块 PRD §2.1 / §5.2）——
  //   ⚠️ **`repeat` 无重复时上报 `"none"`**（数据模型里是空字符串 → 上报 `""` 会落在闭集外 → 被丢弃）。
  "todo_task_create.source":   ["manual", "voice", "repeat"],
  "todo_task_create.repeat":   ["none", "daily", "weekly", "monthly", "yearly"],
  "todo_task_edit.repeat":     ["none", "daily", "weekly", "monthly", "yearly"],
  "todo_task_complete.repeat": ["none", "daily", "weekly", "monthly", "yearly"],
  "todo_task_undo.repeat":     ["none", "daily", "weekly", "monthly", "yearly"],
  "todo_voice_result.result":  ["ok", "fallback", "empty", "error"]
};

if (typeof module !== "undefined" && module.exports){
  module.exports = {
    // —— 数据（台账本体）——
    getDB: function(){ return DB; },
    setDB: function(v){ DB = v; return DB; },
    // —— 纯逻辑成员 ——
    addBit, addDays, addMonths, addYears, alertBucket,
    applyBatchDefaults, applySeedDemo, applyVoiceToForm, blankForm, buildSeed,
    calcExpiry, calcOpenExpiry, canDeleteCategory, cdClass, classifyAiError, classifyVoiceResult, cnToNum,
    compoundTail, daysBetween, daysParts, decorate, effectiveExpiry,
    escapeHTML, exportPayload, findTool, fmtRemain, fmtShelf,
    fromISO, groupComplete, groupHasValue, hasBit, inDND,
    isHalfGroup, isoFromCn, lastShelfOf, mergeExtracted, normalizeExtracted, openExpiryOf, pad,
    parseVoiceText, reachedBuckets, relDays, solveBack,
    solveProd, statCount, statusOf, toISO, today,
    unreadAlerts, validDirectExpiry,
    // —— 随附常量 ——
    AI_ERROR_KINDS: AI_ERROR_KINDS,
    CN_DIGIT: CN_DIGIT,
    DAY_MS: DAY_MS,
    DEFAULTS: DEFAULTS,
    SUGGEST_MAX_AGE: SUGGEST_MAX_AGE,
    TOOLS: TOOLS,
    // —— 上报字段白名单（§12 · r30 · **两端共用同一份**）——
    TRACK_ALLOWED: TRACK_ALLOWED,
    TRACK_ENUMS: TRACK_ENUMS,
  };
}
