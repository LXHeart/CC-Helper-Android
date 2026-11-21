/**
 * 变异检查器（mutation check）—— 断言本身是否**可证伪**
 *
 * 背景：第七轮技术/测试评审用「把原型改坏，看自检会不会变红」的方式，
 * 抓出了 5 条**活的假绿**（断言全绿但实现是坏的）和 1 条**活的假红**（实现是对的但断言判红）。
 * 光靠人工写反例，下一轮还会重犯 —— 所以把变异固化成脚本：
 *
 *   **每个变异都必须让自检变红**。任何「变异后仍然全绿」的变异 = 一条还活着的假绿。
 *
 * 用法：node tools/mutation-check.js
 * 只读主目录：所有变异都在临时副本上做，不碰项目文件。
 */
const fs = require("fs");
const os = require("os");
const path = require("path");
const { execFileSync, spawnSync, spawn } = require("child_process");
/**
 * ⚠️ **文档数字登记表**（r31）—— 只用来解析锚点里的**数字占位符**，
 *   让「文档里的数字」类锚点**不写死数字**（每轮加断言 / 加变异 → 数字就变 → 写死必然锚点失配）。
 *   口径**与守卫共用同一份实现** → 不会出现「锚点用一套口径、守卫用另一套」。
 */
const docnums = require("./docnums.js");

const ROOT = path.join(__dirname, "..");

/* ============ 变异清单 ============
 * 每条：id / 描述 / 目标文件 / 旧串 / 新串
 * 旧串必须**精确匹配**当前源码（否则视为「变异没打上」，算失败而不是静默跳过）。
 */
/* ⚠️ **M111 的假密钥必须拼接出来，不能写字面量**——
 *   写字面量的话，这个文件自己就会命中 DoD 77 的「疑似真实密钥」扫描 →
 *   **基线自检直接变红**（变异闸第一关就过不去），而且报的还是一条完全看不懂的错。
 *   （实测踩过：字面量版让基线自检红在「tools/mutation-check.js 出现疑似真实密钥」上。）
 *   拼接后：本文件里只有 `"sk-" + "cp-" + "A".repeat(60)` → 扫描不命中；
 *   真正被写进原型的仍然是**完整字面量** → 扫描照样能抓到（这才是 M111 要验的）。 */
const FAKE_KEY = "sk-" + "cp-" + "A".repeat(60);

const MUTATIONS = [
  {
    id: "M1",
    desc: "统计卡渲染数字 +1（数字与列表不一致，DoD 1）",
    file: "prototype/index.html",
    from: 'const nE = statCount(UI.catFilter,"expired")',
    to:   'const nE = statCount(UI.catFilter,"expired")+1'
  },
  {
    id: "M2",
    desc: "开关扩展热区四个 -8px 偏移删光（DoD 39）",
    file: "prototype/index.html",
    from: '.switch::after{content:"";position:absolute;left:-8px;right:-8px;top:-8px;bottom:-8px}',
    to:   '.switch::after{content:"";position:absolute}'
  },
  {
    id: "M3",
    desc: "统计卡 0 值改回 opacity:.45（对比度掉到 1.9:1）",
    file: "prototype/index.html",
    from: '.stat .n.zero{opacity:1;color:var(--text-sub)}',
    to:   '.stat .n.zero{opacity:.45}'
  },
  {
    id: "M4",
    desc: "日历类名改回 .cal-cell（与 HTML 的 cd-cell 脱钩 → 整块样式成死代码）",
    file: "prototype/index.html",
    from: ".cd-cell{\n  width:100%;min-height:44px;",
    to:   ".cal-cell{\n  width:100%;min-height:44px;",
  },
  {
    id: "M5",
    desc: "档位判读改回子串匹配 indexOf（T15 会误命中 1 档）",
    file: "prototype/core.js",
    from: 'return String(bits).split("|").includes(ch);',
    to:   'return String(bits).indexOf(ch) >= 0;'
  },
  {
    id: "M6",
    desc: "详情大数字 +10（三处过期文案数量不一致，DoD 25）",
    file: "prototype/core.js",
    from: 'if (d < 0) return { num:String(Math.abs(d)), unit:"天前" };',
    to:   'if (d < 0) return { num:String(Math.abs(d)+10), unit:"天前" };'
  },
  {
    id: "M7",
    desc: "上报通道改回已停止维护的 wx.reportAnalytics（DoD 46）",
    file: "prototype/index.html",
    from: "wx.reportEvent(name, payload)",
    to:   "wx.reportAnalytics(name, payload)"
  },
  {
    id: "M8",
    // ⚠️ **r30 换靶（死变异修复）**：
    //   原靶 = 原型调用点 `enabled: String(!!DB.notify)` → 改成 `enabled: DB.notify`（传真 boolean）。
    //   ⚠️ **r30 后它成了死变异**：原型 `track()` 内部**新增了布尔→字符型的转换**（DoD 102）
    //     → 就算调用点传真 boolean，payload 里落下的仍是字符串 `"true"` → **变异打上了却没有任何后果**
    //     → 闸门只能报「没被抓到」，看不出「是变异坏了」。
    //   → **那个不变量现在由谁守**：`M325`（打 `prototype/index.html` 的 `track()` 转换行）—— 同一不变量已有专属变异。
    //   → 本条改验**另一个尚未被覆盖的靶**：**枚举闭集表本身缺一条**（数据层）。
    //     M328 打的是「闭集**检查**失效」（机制层）→ 本条打的是「闭集**表**里没有这一项」（数据层）→ 不同层面。
    desc: "共享层的枚举闭集**缺一条**（`add_start.from`）→ 闭集外的值不再被丢弃（分类名 / 任意字符串可能被塞进枚举字段）",
    file: "prototype/core.js",
    from: "  \"add_start.from\": [\"fab\", \"edit\"],",
    to:   "  // 变异：删掉 add_start.from 的枚举闭集 → 闭集外的值不再被丢弃"
  },
  {
    id: "M9",
    desc: "连续录入建议改回「全局最近一次」（跨分类给错建议，DoD 49）",
    file: "prototype/core.js",
    from: "const ls = lastShelfOf(f.cat);",
    to:   "const ls = lastShelfOf(DB.lastCategory);"   // 不再按当前分类取
  },
  {
    id: "M10",
    desc: "半组判定放宽：非整数也当完整组（§7.1 单一判据）",
    file: "prototype/core.js",
    from: "return Number.isFinite(n) && Number.isInteger(n) && n > 0;   // §7.1：正整数",
    to:   "return Number.isFinite(n) && n > 0;"
  },
  {
    id: "M11",
    desc: "首页角标不再等于提醒中心条目数（DoD 17 恒等式）",
    file: "prototype/index.html",
    from: '${un>99?"99+":un}',
    to:   '${un>99?"99+":un+1}'   // 角标 +1 → 与提醒中心条目数不再恒等
  },
  {
    id: "M12",
    desc: "折叠态隐私摘要改回「只上报」（用户不展开就看不到「会上报」，DoD 51）",
    file: "prototype/index.html",
    from: "我们会上报使用次数、你的物品件数",
    to:   "我们只上报使用次数、你的物品件数"
  },
  {
    id: "M13",
    desc: "统计卡 .stat 去掉 min-height:44px（内容撑高但无显式声明，热区判据失守，DoD 39）",
    file: "prototype/index.html",
    from: "flex:1;min-height:44px;border-radius:18px;padding:16px 10px;",
    to:   "flex:1;border-radius:18px;padding:16px 10px;"
  },
  {
    id: "M14",
    desc: "handledCount 恒为 0（空态第二分叉消失，用户清完台账就说「你什么都没有」，DoD 55）",
    file: "prototype/index.html",
    from: "const handledCount = DB.items.filter(it => it.handledAt).length;",
    to:   "const handledCount = 0;"
  },
  {
    id: "M15",
    desc: "toggle-analytics 改回「先置位再上报」且去掉 force 旁路（关闭动作被自己的开关掐掉，DoD 57）",
    file: "prototype/index.html",
    from: "    if (ok) track(\"analytics_toggle\", { enabled: String(next) },\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制",
    to:   "    if (ok) track(\"analytics_toggle\", { enabled: String(next) },\n          { omitItemCount: true });   // 变异：去掉 force 旁路 → 关闭动作被自己的开关掐掉"
  },
  {
    id: "M16",
    desc: "首屏空态文案改回「30 秒」（用户可见第一句话变成没兑现的承诺，DoD 54）",
    file: "prototype/index.html",
    from: "点下方 + 添加第一件<br>记下家里东西的到期日",
    to:   "点下方 + 添加第一件<br>包装在手边时 30 秒录完"
  },
  {
    id: "M17",
    desc: "PRD §1.5 分母去掉「关闭埋点的设备不计入分母」（正确隐私选择被算成流失，DoD 53）",
    file: "docs/requirements/expiry/prd.md",
    from: "**分母 = 首次成功录入的设备数（观察窗内关闭过埋点的设备不计入分母）**；**分子 =",
    to:   "**分母 = 首次成功录入的设备数**；**分子 ="
  },
  {
    id: "M18",
    desc: "PRD §14.3 隐私回调只写 agree、不写 disagree（用户点不同意时弹窗永远挂着，DoD 52）",
    file: "docs/requirements/expiry/prd.md",
    from: "或 `resolve({ event: 'disagree' })`",
    to:   "或 `resolve({ event: 'ignore' })`" 
  },
  {
    id: "M19",
    desc: "PRD §11 基础库门槛改回 2.20（隐私能力自 2.32.3 起才有，DoD 52）",
    file: "docs/requirements/expiry/prd.md",
    from: "基础库 **≥ 2.32.3**",
    to:   "基础库 **≥ 2.20**"
  },
  {
    id: "M20",
    desc: "PRD §14.5 删掉 packNpmManually（npm 三步前置缺失，上线直接失败，DoD 56）",
    file: "docs/requirements/expiry/prd.md",
    from: "setting.packNpmManually",
    to:   "setting.packNpmDisabled"
  },
  {
    id: "M21",
    desc: "损坏重置时不再从偏好影子键恢复 analytics（用户的关闭埋点选择被静默复位，DoD 58）",
    file: "prototype/index.html",
    from: "analytics: prefs.analytics !== undefined ? prefs.analytics : DEFAULTS.analytics,",
    to:   "analytics: DEFAULTS.analytics,"
  },
  {
    id: "M22",
    desc: "PRD §7.3 删掉 lastShelfByCat 的 name/at（来源可见只剩一个数字，DoD 49）",
    file: "docs/requirements/expiry/prd.md",
    from: "name: 来源物品名, at: 记录时间戳",
    to:   "name: 来源物品名"
  },
  {
    id: "M23",
    desc: "原型 fresh 补齐 lastShelfByCat / lastCategory（根对象键集合不再是 §7.5 的 11 键，DoD 58）",
    file: "prototype/index.html",
    from: "    lastCategory: null,\n    lastShelfByCat: {},",
    to:   "    // 变异：去掉这两个设备状态键"
  },
  {
    id: "M24",
    desc: "PRD §14.3 的 agree 写法去掉 buttonId（用户点了同意导出依然失败，DoD 52）",
    file: "docs/requirements/expiry/prd.md",
    from: "resolve({ buttonId: 'agree-btn', event: 'agree' })` 或",
    to:   "resolve({ event: 'agree' })` 或"
  },
  {
    id: "M25",
    desc: "虚线 chip 描边改回 #9FC8B2（1.85:1，控件边界看不见，DoD 59）",
    file: "prototype/index.html",
    from: ".chip.dashed{border:1.5px dashed #917d6d;",
    to:   ".chip.dashed{border:1.5px dashed #9FC8B2;"
  },
  {
    id: "M26",
    desc: "删掉主表单 :focus 焦点环（焦点不可见，DoD 59）",
    file: "prototype/index.html",
    from: ".row .val input:focus{outline:2px solid var(--primary);outline-offset:2px;border-radius:6px}",
    to:   ".row .val input:focus{outline:none}"
  },
  {
    id: "M28",
    desc: "设置页可点行去掉 min-height（内联 cursor:pointer 的元素热区不达标，DoD 39）",
    file: "prototype/index.html",
    from: "font-size:14.5px;min-height:44px}",
    to:   "font-size:14.5px}"
  },
  {
    id: "M29",
    desc: "空态第三态文案改回「还没有物品」（删光台账与全新台账无法区分，DoD 55）",
    file: "prototype/index.html",
    from: '<p class="t1">你删掉物品了</p>',
    to:   '<p class="t1">还没有物品</p>'
  },
  {
    id: "M30",
    desc: "损坏重置时不把 everAdded 归零（把用户没做过的删除说成他做过，DoD 55）",
    file: "prototype/index.html",
    from: "  // 损坏重置 / 首次启动：都不是「用户删光了」→ 第三种空态不适用\n  EVER_ADDED = 0;",
    to:   "  // 损坏重置 / 首次启动：都不是「用户删光了」→ 第三种空态不适用"
  },
  {
    id: "M31",
    desc: "PRD §5.7 出网口径漏掉「台账件数」（实现者会漏掉 item_count，DoD 51）",
    file: "docs/requirements/expiry/requirements/F-07-数据持久化.md",
    from: "  > **你的台账当前件数**与**一个本地随机设备内标识**（**三类，缺一不可**）；",
    to:   "  > **一个本地随机设备内标识**（**两类**）；"
  },
  {
    id: "M32",
    desc: "PRD §11 出网口径漏掉「台账件数」（DoD 51）",
    file: "docs/requirements/expiry/prd.md",
    from: "只上报**不含内容的交互计数、你的台账当前件数、一个本地随机设备内标识**（**三类**）用于改进产品",
    to:   "只上报**不含内容的交互计数**（**一类**）用于改进产品"
  },
  {
    id: "M33",
    desc: "PRD §14.1 出网口径漏掉「台账件数」（DoD 51）",
    file: "docs/requirements/expiry/prd.md",
    from: "仅埋点计数出网：交互计数 + 台账件数 + 设备内标识，§12",
    to:   "仅埋点计数出网：交互计数 + 设备内标识，§12"
  },
  {
    id: "M34",
    desc: "PRD §1.5 失败线 15% → 5%（判据只查字符串就发现不了，DoD 50）",
    file: "docs/requirements/expiry/prd.md",
    from: "**失败线：D+7 活跃率 < 15% 且当期样本 ≥ 100 台设备**",
    to:   "**失败线：D+7 活跃率 < 5% 且当期样本 ≥ 100 台设备**"
  },
  {
    id: "M35",
    desc: "原型「怎么关」删掉例外说明（用户最敏感的那句承诺变成假的，DoD 51）",
    file: "prototype/index.html",
    from: "<b>唯一的例外</b>：你这次「关闭」这个动作本身会被记录一次",
    to:   "（没有例外）"
  },
  {
    id: "M36",
    desc: "影子键改回「先写」→ 主键写盘失败时影子键留下新值（everAdded 虚高 / 隐私选择被静默丢弃，DoD 60）",
    file: "prototype/index.html",
    from: "  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); }\n  catch(e){\n    console.warn(\"保存失败:\", e && e.message);",
    to:   "  try{ localStorage.setItem(LS_KEY + \"_prefs\", JSON.stringify({ analytics: db.analytics !== false, continuousMode: db.continuousMode !== false, notify: db.notify !== false, dnd: !!db.dnd, threshold: db.threshold, everAdded: EVER_ADDED })); }catch(e){}\n  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); }\n  catch(e){\n    console.warn(\"保存失败:\", e && e.message);"
  },
  {
    id: "M37",
    desc: "写盘失败时仍然弹成功提示（谎报「已关闭使用数据统计」，DoD 60）",
    file: "prototype/index.html",
    from: "  if (!apply()){ DB = JSON.parse(s); EVER_ADDED = everBefore; return false; }   // 回滚 → 界面与落盘保持一致",
    to:   "  if (!apply()){ DB = JSON.parse(s); EVER_ADDED = everBefore; if (okMsg) toast(typeof okMsg === \"function\" ? okMsg() : okMsg); return false; }"
  },  {
    id: "M38",
    desc: "写盘失败时**不**回滚内存（用户再点一次变成撤销而不是重试，DoD 60）",
    file: "prototype/index.html",
    from: "  if (!apply()){ DB = JSON.parse(s); EVER_ADDED = everBefore; return false; }   // 回滚 → 界面与落盘保持一致",
    to:   "  if (!apply()){ return false; }"
  },
  {
    id: "M39",
    desc: "load() 改回整体搬 parsed（导出回读后根对象多出 `exportedAt` 等键，「恒为 14 键」成伪不变量，DoD 58）",
    file: "prototype/index.html",
    // ⚠️ **r58 改锚点**：原 `to` 少了 `Object.assign(...)` 的**收尾 `)`** → 产物**语法错误**
    //   → 原型沙箱加载失败 → 闸门是**靠崩溃**抓到的 → 对目标守卫**零区分力**（假绿）。
    //   ⚠️ 闸门的「变异坏了」计数**查不出**这种坏法：它只查 JSON / .js 的语法，查不出 **HTML 内嵌 JS**。
    //   → 现在 from / to 覆盖**整个对象字面量**，`to` 补上收尾 → 语法合法 ✓ 语义不变 ✓（等行数）。
    //   → 归属回到 DoD 58 的「导出回读路径也必须是 14 键」那条断言。
    from: "    const db = {\n      schemaVersion: parsed.schemaVersion !== undefined ? parsed.schemaVersion : DEFAULTS.schemaVersion,\n      threshold: THRESHOLD_SET.indexOf(parsed.threshold) >= 0 ? parsed.threshold : DEFAULTS.threshold,\n      notify: parsed.notify !== undefined ? parsed.notify : DEFAULTS.notify,\n      dnd: !!parsed.dnd,\n      analytics: parsed.analytics !== undefined ? parsed.analytics : DEFAULTS.analytics,\n      continuousMode: parsed.continuousMode !== undefined ? parsed.continuousMode : DEFAULTS.continuousMode,\n      categories: parsed.categories && parsed.categories.length ? parsed.categories : DEFAULTS.categories.map(c=>Object.assign({},c)),\n      items: parsed.items,\n      // ⚠️ **r55 · 瘦了么体重记录**：白名单合并必须**显式带出** `weights`\n      //   （漏了 → 体重记录在冷启动后凭空消失）。\n      weights: Array.isArray(parsed.weights) ? parsed.weights : [],\n      // ⚠ **r55 · 瘦了么的工具设置**（F07-B8：目标/身高/单位随备份导出 → 必须在根对象里）。\n      //   ⚠ **原型侧不做归一化**：它裸加载 core.js、**不能 require** 小程序端的 `utils/weight.js`，\n      //   且**原型没有瘦了么界面** → 这里只做「有就用、没有就用默认值」的兜底。\n      weightSettings: (parsed.weightSettings && typeof parsed.weightSettings === \"object\" && !Array.isArray(parsed.weightSettings))\n        ? parsed.weightSettings : Object.assign({}, DEFAULTS.weightSettings),\n      // ⚠️ **r62 · 记账（ledger）账目**：白名单合并必须**显式带出** `ledgerEntries`\n      //   （漏了 → 账目在冷启动后凭空消失 = 静默失败）。\n      //   ⚠️ **原型侧只做「有就用、没有就用空数组」的兜底**：它裸加载 core.js、**不能 require**\n      //     小程序端的 `utils/ledger.js`，且**原型没有记账界面** → 归一化由小程序端负责。\n      ledgerEntries: Array.isArray(parsed.ledgerEntries) ? parsed.ledgerEntries : [],\n      // ⚠️ 这三个是**设备状态**、不在 DEFAULTS 里 → 不显式补齐就会缺键（§7.5 的根对象键数不变量）\n      deviceId: parsed.deviceId || newDeviceId(),\n      lastCategory: parsed.lastCategory !== undefined ? parsed.lastCategory : null,\n      lastShelfByCat: (parsed.lastShelfByCat && typeof parsed.lastShelfByCat === \"object\") ? parsed.lastShelfByCat : {},\n      // ⚠️ **D-187（2026-11-03）**：「默认工具」那个字段**已从根对象移除**\n      //   （默认工具设置功能全量移除 → 冷启动恒定落今日总览 → 该字段没有语义了）。\n      //   → 白名单**不再带出**它：老盘里的那个键被自然丢弃（读盘时不在白名单 = 不进根对象）。\n      //   ⚠️ 生产端 schema 的同步移除与 schemaVersion bump 交 ②（循 D-010 纪律）。\n      //   ⚠️ 移除后根对象 = **14 键**（原 15 键含「默认工具」那个键）。\n    };",
    to:   "    const db = Object.assign({}, DEFAULTS, parsed, {\n      schemaVersion: parsed.schemaVersion !== undefined ? parsed.schemaVersion : DEFAULTS.schemaVersion,\n      threshold: THRESHOLD_SET.indexOf(parsed.threshold) >= 0 ? parsed.threshold : DEFAULTS.threshold,\n      notify: parsed.notify !== undefined ? parsed.notify : DEFAULTS.notify,\n      dnd: !!parsed.dnd,\n      analytics: parsed.analytics !== undefined ? parsed.analytics : DEFAULTS.analytics,\n      continuousMode: parsed.continuousMode !== undefined ? parsed.continuousMode : DEFAULTS.continuousMode,\n      categories: parsed.categories && parsed.categories.length ? parsed.categories : DEFAULTS.categories.map(c=>Object.assign({},c)),\n      items: parsed.items,\n      // ⚠️ **r55 · 瘦了么体重记录**：白名单合并必须**显式带出** `weights`\n      //   （漏了 → 体重记录在冷启动后凭空消失）。\n      weights: Array.isArray(parsed.weights) ? parsed.weights : [],\n      // ⚠ **r55 · 瘦了么的工具设置**（F07-B8：目标/身高/单位随备份导出 → 必须在根对象里）。\n      //   ⚠ **原型侧不做归一化**：它裸加载 core.js、**不能 require** 小程序端的 `utils/weight.js`，\n      //   且**原型没有瘦了么界面** → 这里只做「有就用、没有就用默认值」的兜底。\n      weightSettings: (parsed.weightSettings && typeof parsed.weightSettings === \"object\" && !Array.isArray(parsed.weightSettings))\n        ? parsed.weightSettings : Object.assign({}, DEFAULTS.weightSettings),\n      // ⚠️ **r62 · 记账（ledger）账目**：白名单合并必须**显式带出** `ledgerEntries`\n      //   （漏了 → 账目在冷启动后凭空消失 = 静默失败）。\n      //   ⚠️ **原型侧只做「有就用、没有就用空数组」的兜底**：它裸加载 core.js、**不能 require**\n      //     小程序端的 `utils/ledger.js`，且**原型没有记账界面** → 归一化由小程序端负责。\n      ledgerEntries: Array.isArray(parsed.ledgerEntries) ? parsed.ledgerEntries : [],\n      // ⚠️ 这三个是**设备状态**、不在 DEFAULTS 里 → 不显式补齐就会缺键（§7.5 的根对象键数不变量）\n      deviceId: parsed.deviceId || newDeviceId(),\n      lastCategory: parsed.lastCategory !== undefined ? parsed.lastCategory : null,\n      lastShelfByCat: (parsed.lastShelfByCat && typeof parsed.lastShelfByCat === \"object\") ? parsed.lastShelfByCat : {},\n      // ⚠️ **D-187（2026-11-03）**：「默认工具」那个字段**已从根对象移除**\n      //   （默认工具设置功能全量移除 → 冷启动恒定落今日总览 → 该字段没有语义了）。\n      //   → 白名单**不再带出**它：老盘里的那个键被自然丢弃（读盘时不在白名单 = 不进根对象）。\n      //   ⚠️ 生产端 schema 的同步移除与 schemaVersion bump 交 ②（循 D-010 纪律）。\n      //   ⚠️ 移除后根对象 = **14 键**（原 15 键含「默认工具」那个键）。\n    });"
  },
  {
    id: "M40",
    desc: "影子键恢复 threshold 不做闭集校验（脏值固化进主键 → 统计卡与台账对不上，DoD 60）",
    file: "prototype/index.html",
    from: "    threshold: THRESHOLD_SET.indexOf(prefs.threshold) >= 0 ? prefs.threshold : DEFAULTS.threshold,",
    to:   "    threshold: prefs.threshold !== undefined ? prefs.threshold : DEFAULTS.threshold,"
  },
  {
    id: "M41",
    desc: "analytics_toggle 改回带台账件数（「关闭后不再上报台账件数」变成假话，DoD 51）",
    file: "prototype/index.html",
    from: "  if (opts && opts.omitItemCount) delete payload.item_count;",
    to:   "  // （变异：不再去掉 item_count）"
  },
  {
    id: "M42",
    desc: "开关旁文案改回「关闭后不再上报任何使用统计（含台账件数与设备内标识）」（假话，DoD 51）",
    file: "prototype/index.html",
    from: "关闭后不再上报任何使用统计；唯一例外：关闭这一次会记录一条（仅含设备内标识，用于把你从统计里排除），不含物品件数与物品内容",
    to:   "关闭后不再上报任何使用统计（含物品件数与设备内标识）"
  },
  {
    id: "M43",
    desc: "折叠态摘要删掉例外（决策时读不到，DoD 51）",
    file: "prototype/index.html",
    from: "如果你关掉「使用数据」开关，那一次会记一条（只记设备标识，不记物品件数和物品内容）。 ",
    to:   ""
  },
  {
    id: "M44",
    desc: "隐私详情写回「（不含任何内容）」（假话，DoD 51）",
    file: "prototype/index.html",
    from: "（<b>仅含设备内标识</b>，用于把你的设备从统计里排除出去），<b>不含</b>物品件数与物品内容",
    to:   "（<b>不含任何内容</b>）"
  },
  {
    id: "M45",
    desc: "【机制侧】恒真正则只认 true（放行 assert(1) 与 assert(\"占位\")，DoD 覆盖被掏空）",
    file: "tools/selfcheck.js",
    from: "    if (/assert\\s*\\(\\s*\\(?\\s*(?:true|1)\\s*(?=[),])/.test(out)) taut.push(i + 1);",
    to:   "    if (/assert\\s*\\(\\s*\\(?\\s*true\\s*(?=[),])/.test(out)) taut.push(i + 1);"
  },
  {
    id: "M46",
    desc: "【机制侧】visibleHTML 改成不剥注释（注释里的字面量能骗过渲染层断言）",
    file: "tools/selfcheck.js",
    from: "    .replace(/<!--[\\s\\S]*?-->/g, \"\")",
    to:   "    .replace(/NOTHING/g, \"\")"
  },
  {
    id: "M47",
    desc: "【机制侧】恒真扫描的字符串形态判据被删（assert(\"占位\") 能骗过对账）",
    file: "tools/selfcheck.js",
    from: "    else if (/assert\\s*\\(\\s*\\(?\\s*[\"'][^\"']+[\"']\\s*\\)?\\s*[,)]/.test(out)) taut.push(i + 1);",
    to:   "    // （变异：字符串形态不再判恒真）"
  },
  {
    id: "M48",
    desc: "【机制侧】覆盖对账器不再检出「零成功断言」的 DoD（掏空断言也能算已覆盖）",
    file: "tools/selfcheck.js",
    from: "    if (registry[n].asserts === 0) weak.push(n);",
    to:   "    if (registry[n].asserts === -1) weak.push(n);"
  },
  {
    id: "M49",
    desc: "【机制侧】热区 EXEMPT 改回前缀匹配（借豁免类名即可逃逸）",
    file: "tools/selfcheck.js",
    from: "  return exempt.some(x => sel === x || sel.indexOf(x + \" \") === 0);",
    to:   "  return exempt.some(x => sel === x || sel.indexOf(x) === 0);"
  },
  {
    id: "M50",
    desc: "【机制侧】DoD 54 的区间切片改回章级（§1.6 的秒数被算进禁止区 → 判据形同虚设）",
    // ⚠️ 锚点唯一性靠 selfcheck 侧给新增块换变量名（sec13 → sec13p）保证
    file: "tools/selfcheck.js",
    from: "  const sec13 = prd.slice(prd.indexOf(\"### 1.3\"), prd.indexOf(\"### 1.4\"));",
    to:   "  const sec13 = prd.slice(prd.indexOf(\"## 1. 产品概述\"), prd.indexOf(\"## 2.\"));"
  },
  {
    id: "M51",
    desc: "【机制侧】DoD 61 的 device_id 表述改回「把同一次上报归到一台设备」（语义是反的）",
    file: "prototype/index.html",
    from: "用来把你这台设备的多次使用记在一起，不关联你的任何个人信息",
    to:   "用于把同一次上报归到一台设备"
  },
  {
    id: "M52",
    desc: "【机制侧】device_id 未就绪时改回兜底值「d-unknown」（所有设备聚合成一台 → 污染北极星分母）",
    file: "prototype/index.html",
    from: "  const devId = DB && DB.deviceId;\n  if (!devId) return;",
    to:   "  const devId = (DB && DB.deviceId) || \"d-unknown\";"
  },
  {
    id: "M53",
    desc: "【机制侧】analytics_toggle 改回「临时改 DB.analytics 再改回来」（改用户状态去凑上报）",
    file: "prototype/index.html",
    from: "    if (ok) track(\"analytics_toggle\", { enabled: String(next) },\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制",
    to:   "    if (ok) { DB.analytics = true; track(\"analytics_toggle\", { enabled: String(next) }, { omitItemCount: true }); DB.analytics = next; }   // 变异：临时改 DB.analytics 再改回来"
  },
  {
    id: "M54",
    desc: "【机制侧】删掉 opts.force 旁路（关闭埋点时 analytics_toggle 不再上报 → 后台判成「没回来」）",
    file: "prototype/index.html",
    from: "  if (!(opts && opts.force) && DB && DB.analytics === false) return;",
    to:   "  if (DB && DB.analytics === false) return;"
  },
  {
    id: "M55",
    desc: "【机制侧】DoD 53 的分母定义写错（去掉「观察窗内关闭过埋点的设备不计入分母」）",
    file: "docs/requirements/expiry/prd.md",
    from: "本条的分母定义为：**分母 = 首次成功录入的设备数（观察窗内关闭过埋点的设备不计入分母）**。",
    to:   "本条的分母定义为：**分母 = 首次成功录入的设备数**。"
  },
  {
    id: "M56",
    desc: "【机制侧】DoD 50④ 删掉「在 D+7 观察窗内」的时间限定（时间限定是判据的一部分）",
    file: "docs/requirements/expiry/prd.md",
    from: "    ④ **在 D+7 观察窗内**关闭了「使用数据」的设备必须从分子分母中同时剔除",
    to:   "    ④ 关闭了「使用数据」的设备必须从分子分母中同时剔除"
  },
  {
    id: "M57",
    desc: "DoD 30：断网状态下多出一个 fetch( 请求（网络约束被破）",
    file: "prototype/index.html",
    from: "  try{ if (typeof wx !== \"undefined\" && wx && wx.reportEvent) wx.reportEvent(name, payload); }catch(e){}",
    to:   "  try{ if (typeof wx !== \"undefined\" && wx && wx.reportEvent) wx.reportEvent(name, payload); fetch(\"/probe\"); }catch(e){}"
  },
  {
    id: "M58",
    desc: "DoD 35：上报 payload 里塞进用户自填的分类名（字段白名单被破）",
    file: "prototype/index.html",
    from: "  EVENT_LOG.push(Object.assign({ name:name, ts:Date.now() }, payload));",
    to:   "  EVENT_LOG.push(Object.assign({ name:name, ts:Date.now() }, payload, { category_name: (DB.categories[0]||{}).name }));"
  },
  {
    id: "M59",
    desc: "DoD 7：保质期上限校验从 9999 放宽到 99999（上限失效）",
    file: "prototype/index.html",
    from: "sv > 9999",
    to:   "sv > 99999"
  },
  {
    id: "M60",
    desc: "DoD 54：§2.2 重新出现秒数（DoD 54 的扫区间补了 §2.1/§2.2，这条守住它）",
    file: "docs/requirements/expiry/prd.md",
    from: "| S1 | 超市买回一堆酸奶，临睡前集中录入（**前提是包装都还在手边**） |",
    to:   "| S1 | 超市买回一堆酸奶，临睡前花 2 分钟录入（≈ 8 件 × 15 秒，**前提是包装都还在手边**） |"
  },
  {
    id: "M61",
    desc: "DoD 21：导出产物多带一个键（与本地存储不再同构 → 回导失败）",
    file: "prototype/core.js",
    from: "  return JSON.stringify({",
    to:   "  return JSON.stringify({\n    extraKey: 1,"
  },
  {
    id: "M62",
    desc: "DoD 2：首页标题改掉（首页渲染含关键元素被破）",
    file: "prototype/index.html",
    from: "<h1>保质期管家</h1>",
    to:   "<h1>到期日提醒</h1>"
  },
  {
    id: "M63",
    desc: "【机制侧】表单下划线色改回暖纸调性之前的压深绿 #789686（暖纸底上与 --line-input 同族却不同值，且只有 2.94:1）",
    file: "prototype/index.html",
    // ⚠️ **D-188（2026-11-04）· 重锚**：四模块的 `:root` 也并进了本文件（各带一份同名令牌）
    //   → 短锚点「  --line-input:#917d6d;」**不再唯一**（7 处）→ 锚点不唯一 = 变异可能打错位置。
    //   → 改为**主原型 `:root` 那一整行**（模块的令牌行文本不同）→ 唯一。
    from: "  --line-input:#917d6d; --line-check:#917d6d;",
    to:   "  --line-input:#789686; --line-check:#917d6d;"
  },
  {
    id: "M27",
    desc: "PRD §14.4 迁移清单改回已废弃的 .cal-cell（照抄会写错选择器，DoD 59）",
    file: "docs/requirements/expiry/prd.md",
    from: "`.modal input:focus` / `.cd-cell:hover`",
    to:   "`.modal input:focus` / `.cal-cell:hover`"
  },
  {
    id: "M64",
    desc: "DoD 52：v1.0 段把「不注册」改回「必须注册 + 全局只注册一次」（方案 B 约束漏回 v1.0 段）",
    file: "docs/requirements/expiry/prd.md",
    from: "    ① **`wx.onNeedPrivacyAuthorization` 在 v1.0【不注册】**（方案 A）——",
    to:   "    ① **`wx.onNeedPrivacyAuthorization` 在 v1.0【必须注册】**，且须**全局只注册一次**（方案 B）——"
  },
  {
    id: "M65",
    desc: "DoD 52：删掉 §14.3 的「v1.0（方案 A）实现者照抄清单」标题（实现者照抄清单就会注册监听）",
    file: "docs/requirements/expiry/prd.md",
    from: "  > ✅ **v1.0（方案 A）实现者照抄清单** —— **只做这三件，缺一件就静默失效**：",
    to:   "  > ✅ **实现清单** —— **只做这三件，缺一件就静默失效**："
  },
  {
    id: "M66",
    desc: "DoD 52：§14.3 裁决表把「需注册的监听」改回「必须注册」（方案 A 裁决被推翻）",
    file: "docs/requirements/expiry/prd.md",
    from: "| 需注册的监听 | **不注册**（官方明确：用户已轻触过同意按钮时不需要） | 必须注册，且**全局只注册一次** |",
    to:   "| 需注册的监听 | **必须注册**（并保证全局只注册一次） | 必须注册，且**全局只注册一次** |"
  },
  {
    id: "M67",
    desc: "DoD 52：§11 兼容行把「不注册」改回「必须注册」（三处不同义）",
    file: "docs/requirements/expiry/prd.md",
    from: "`wx.onNeedPrivacyAuthorization` 在 v1.0 方案 A 下**不注册**，见 §14.3「方案 A / B 裁决」）；",
    to:   "`wx.onNeedPrivacyAuthorization` 在 v1.0 **必须注册**，见 §14.3「方案 A / B 裁决」）；"
  },
  {
    id: "M68",
    desc: "DoD 23：confirm-clear 把默认分类也一起清掉（清空后应保留 3 个默认分类）",
    file: "prototype/index.html",
    from: "const ok = commit(() => { DB.items = []; DB.categories = DB.categories.filter(c=>c.def); DB.ledgerEntries=[]; DB.todo={schemaVersion:1,tasks:[]}; DB.weights=[]; DB.weightSettings=Object.assign({},DEFAULTS.weightSettings); DB.lastCategory=null; DB.lastShelfByCat={}; return save(DB); },",
    to:   "const ok = commit(() => { DB.items = []; DB.categories = []; DB.ledgerEntries=[]; DB.todo={schemaVersion:1,tasks:[]}; DB.weights=[]; DB.weightSettings=Object.assign({},DEFAULTS.weightSettings); DB.lastCategory=null; DB.lastShelfByCat={}; return save(DB); },"
  },
  {
    id: "M69",
    desc: "DoD 61：§5.5 规格表「导出数据」行删掉「暂不支持导回本应用」（规格表落后原型）",
    file: "docs/requirements/expiry/requirements/F-05-设置.md",
    from: "导出四模块 JSON 备份，字段见[F-07](F-07-数据持久化.md)；**目前只能导出，暂不支持导回本应用（v1.1 计划支持）** |",
    to:   "导出四模块 JSON 备份，字段见[F-07](F-07-数据持久化.md) |"
  },
  {
    id: "M70",
    desc: "DoD 61：§16.1 风险表删掉「v1.0 导出也导不回来」（风险对策自欺欺人）",
    file: "docs/requirements/expiry/prd.md",
    from: "⚠️ **v1.0 无云端备份，导出也导不回来** —— 导出的 JSON 只能由用户自行留存，v1.1 起才支持导回；",
    to:   "⚠️ "
  },
  {
    id: "M71",
    desc: "DoD 61：两个确认框把「导出的文件」改回「备份」（v1.0 没有备份功能）",
    file: "prototype/index.html",
    from: "暂时无法从导出的文件找回",
    to:   "暂时无法从备份找回",
    all: true
  },
  {
    id: "M72",
    desc: "DoD 57：§12 备注行删掉「只带设备内标识、不含台账件数与物品内容」（两处口径不再一致）",
    file: "docs/requirements/expiry/prd.md",
    from: "，且**只带设备内标识、不含台账件数与物品内容** —— ",
    to:   " —— "
  },
  {
    id: "M73",
    desc: "DoD 57：§12 事件表行改回「关闭这一次恰恰报了台账件数」（与「唯一不带 item_count」自相矛盾）",
    file: "docs/requirements/expiry/prd.md",
    from: "—— 关闭这一次**必须不带台账件数**，否则「关闭后不再上报台账件数」这句对外承诺就是**假的**（例外会从「记录了这一次」扩大到「还多报了一个字段」）。",
    to:   "—— 否则「关闭后不再上报台账件数」这句对外承诺是**假的**：**关闭这一次恰恰报了台账件数**"
  },
  {
    id: "M74",
    desc: "DoD 57/60④：把 toggle-analytics 顺序改回「先上报后置位」（写盘失败时后台误判设备已关埋点）",
    file: "prototype/index.html",
    from: "    const ok = commit(() => save(DB), next?\"已开启使用数据统计\":\"已关闭使用数据统计\", snap);\n    if (ok) track(\"analytics_toggle\", { enabled: String(next) },\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制",
    to:   "    track(\"analytics_toggle\", { enabled: String(next) },\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制\n    const ok = commit(() => save(DB), next?\"已开启使用数据统计\":\"已关闭使用数据统计\", snap);"
  },
  {
    id: "M75",
    desc: "DoD 63：原型「清空全部数据」成功后不删 _corrupted 副本（隐私承诺的漏洞）",
    file: "prototype/index.html",
    from: "    if (ok){ try{ localStorage.removeItem(LS_KEY + \"_corrupted\"); }catch(e){} }",
    to:   "    // 变异：不删损坏副本"
  },
  {
    id: "M76",
    desc: "DoD 64：原型损坏重置改回重新生成 deviceId（同一台设备在后台变成新设备）",
    file: "prototype/index.html",
    from: "    deviceId: prefs.deviceId || newDeviceId(),",
    to:   "    deviceId: newDeviceId(),"
  },
  {
    id: "M77",
    desc: "DoD 60：§14.4 ① 把「全部 18 处调用点」改回「两处回滚」",
    file: "docs/requirements/expiry/prd.md",
    from: "→ **全部 `save(DB)` 调用点都必须重写为 success/fail 双分支**，不得沿用 `if (!save())`：",
    to:   "→ **两处回滚必须整体重写为 success/fail 双分支**，不得沿用 `if (!save())`："
  },
  {
    id: "M78",
    desc: "DoD 63：PRD 的 DoD 63① 删掉「落盘成功后」（顺序不得反的约束消失）",
    file: "docs/requirements/expiry/prd.md",
    from: "    ① 用户执行「清空全部数据」并**落盘成功后**，`shelf-life-manager-v1_corrupted` 必须**不存在**；",
    to:   "    ① 用户执行「清空全部数据」后，`shelf-life-manager-v1_corrupted` 必须**不存在**；"
  },
  {
    id: "M79",
    desc: "commit() 落盘失败时不再回滚「曾录入件数」（EVER_ADDED 不在根对象快照内，DoD 60）",
    file: "prototype/index.html",
    from: "  if (!apply()){ DB = JSON.parse(s); EVER_ADDED = everBefore; return false; }   // 回滚 → 界面与落盘保持一致",
    to:   "  if (!apply()){ DB = JSON.parse(s); return false; }   // 变异：不回滚 EVER_ADDED"
  },
  {
    id: "M80",
    desc: "track() 删掉「上报时观测到的埋点开关状态」记录（DoD 62 的身份无关判据失去观测源）",
    file: "prototype/index.html",
    from: "  TRACK_OBS.push({ name: name, analytics: DB ? DB.analytics : undefined });",
    to:   "  // 变异：删掉观测记录"
  },
  {
    id: "M81",
    desc: "toggle-analytics 用「整体替换 DB 对象」临时放开开关再改回（绕过只监视单个对象属性的判据，DoD 62）",
    file: "prototype/index.html",
    from: "    if (ok) track(\"analytics_toggle\", { enabled: String(next) },\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制",
    to:   "    if (ok){ const keep = DB; DB = Object.assign({}, DB, { analytics: true });\n      track(\"analytics_toggle\", { enabled: String(next) },\n          { omitItemCount: true, force: true });\n      DB = keep; }   // 变异：整体替换 DB 对象来临时放开开关"
  },
  {
    id: "M82",
    desc: "原型的一条错误文案改成另一套说法（PRD 与原型两套提示词，§6.4 统一口径失效）",
    file: "prototype/index.html",
    // ⚠️ **r29 归属更新**：这句「保质期需为 1–9999 的整数」r29 已登记进 §6.4（区间下界提示）→
    //   → 变异后的原型**不再有未登记文案** → 原先那条**单向**断言查不出来 → r29 实测**漏网**。
    //   → r29 给 §6.4 断言补了**反向**检查（登记了却没用 = PRD 与原型两套说法）→ 本条由那条**先**红。
    //   ⚠️ 归属核对：selfcheck 先跑 → 先红的是 selfcheck 的
    //     「§6.4 的『保质期 / 开封后期限』两行必须与原型双向对应」。
    //     （minicheck 的「小程序端文案 ↔ 原型逐字一致」也会红，那是**副红**，不是归属。）
    from: 'errs.shelf = "保质期需为整数";',
    to:   'errs.shelf = "保质期需为 1–9999 的整数";'
  },
  {
    id: "M83",
    desc: "§6.5 把保质期提示改回另写的一套（不再引用 §6.4 的原文）",
    file: "docs/requirements/expiry/prd.md",
    from: "保存时拦截，行内提示（**文案以 §6.4 表的「失败提示」列为准**，此处不得另写一套）：「保质期需为整数」/「保质期不能超过 9999」 |",
    to:   "保存时拦截，行内提示「保质期需为 1–9999 的整数」 |"
  },
  {
    id: "M84",
    desc: "§7.5 影子键写回「每次 save 都同步写」（照抄实现 = 影子键先写 → 两侧不一致）",
    file: "docs/requirements/expiry/prd.md",
    from: "    **只在主键写成功之后才写**（⚠️ **不是「每次 save 都同步写」** —— 主键写盘失败时影子键**保持旧值**；",
    to:   "    **每次 save 都同步写**（主键写盘失败时影子键也保持旧值；"
  },
  {
    id: "M85",
    desc: "折叠态摘要改回「没有别的内容」（= 不含任何内容，DoD 51 明令禁止）",
    file: "prototype/index.html",
    from: "如果你关掉「使用数据」开关，那一次会记一条（只记设备标识，不记物品件数和物品内容）。",
    to:   "另外「你关掉过这个开关」这件事会记一次，没有别的内容。"
  },
  {
    id: "M86",
    desc: "设置页导出行删掉「不要发到聊天里」（导出内容含物品名称与日期，验收脚本在教用户外传）",
    file: "prototype/index.html",
    from: "<br>⚠️ <b>复制后请存到备忘录或收藏，不要发到聊天里</b> —— 发到聊天里就等于分享给别人了",
    to:   ""
  },
  {
    id: "M87",
    desc: "§14.4 验收清单把「粘贴到备忘录」改回「粘贴到聊天」（验收脚本示范外传动作）",
    file: "docs/requirements/expiry/prd.md",
    from: "真机导出 → 粘贴到**备忘录 / 文件传输助手（私聊）** → 内容完整、字段齐全",
    to:   "真机导出 → 粘贴到聊天 → 内容完整、字段齐全"
  },
  {
    id: "M88",
    desc: "原型去掉「到期日年份 > 9999 → invalid」判断（合法输入算出 12025 年 → 计入时间充足统计卡，DoD 24）",
    file: "prototype/core.js",
    from: "  const outOfRange = !!(eff && eff.date && eff.date.getFullYear() > 9999);",
    to:   "  const outOfRange = false;   // 变异：不判年份上限"
  },
  {
    id: "M89",
    desc: "【机制侧】DoD 52 的「必须注册」判据去掉否定词识别（等价的「不注册」写法会被判红 = 假红）",
    file: "tools/selfcheck.js",
    from: "    return !/不|勿|无需|不得|不会|不做|不要求/.test(before);",
    to:   "    return true;   // 变异：否定词不参与判定"
  },
  {
    id: "M90",
    desc: "PRD §14.4 的 save(DB) 调用点数改成 20（规格数字与实现脱节 → 迁移清单照错规模改）",
    file: "docs/requirements/expiry/prd.md",
    from: "   ⚠️ **实测是 21 处，不是「两处」**（技术官第十一轮 🔴-3；架构师第十二轮 🟠-3 修正为 20；工具箱改造后修正为 22；r24 引导条关闭位再 +1 → 23；**D-186/D-187 后 −2（原工具箱「设为默认 / 取消默认」2 处随设默认移除与 P7 退役消失）→ 21，2026-11-03 原型实测**）：",
    to:   "   ⚠️ **实测是 20 处，不是「两处」**（技术官第十一轮 🔴-3；架构师第十二轮 🟠-3 修正为 20）："
  },
  {
    id: "M91",
    desc: "§5.5 把上报口径改回「先上报、后置位」（与 DoD 57 矛盾 → 写盘失败时后台误判设备已关埋点）",
    file: "docs/requirements/expiry/requirements/F-05-设置.md",
    from: "**必须照发**（**先落盘成功、再强制上报** —— 见 DoD 57）—— 否则后台无法区分",
    to:   "**必须照发**（先上报、后置位）—— 否则后台无法区分"
  },
  {
    id: "M92",
    desc: "§12 的 analytics_toggle 事件行删掉「上报时机」（实现者读事件契约的第一站 → 回到错位写法）",
    file: "docs/requirements/expiry/prd.md",
    from: "<br>⚠️ **上报时机：先落盘成功、再强制上报**（落盘失败则**根本不上报** —— 见 DoD 57 / DoD 60④）：",
    to:   "<br>⚠️（上报时机见 DoD 57）："
  },
  {
    id: "M93",
    desc: "PRD 注入一段 4 行重复段落（补丁重复应用的活实例 —— 原来要等下一轮评审才发现）",
    file: "docs/requirements/expiry/prd.md",
    from: "### 6.5 边界与异常",
    to:   "### 6.5 边界与异常\n\n| 重复块自检样本 | 这是第一份 |\n| 重复块自检样本 | 这是第一份 |\n| 重复块自检样本 | 这是第一份 |\n| 重复块自检样本 | 这是第一份 |\n| 重复块自检样本 | 这是第一份 |\n| 重复块自检样本 | 这是第一份 |\n| 重复块自检样本 | 这是第一份 |\n| 重复块自检样本 | 这是第一份 |"
  },
  {
    id: "M94",
    desc: "折叠态末句改回过去时「你关掉过这个开关」（对从未关过开关的用户说了一件没发生的事）",
    file: "prototype/index.html",
    from: "如果你关掉「使用数据」开关，那一次会记一条（只记设备标识，不记物品件数和物品内容）。",
    to:   "另外「你关掉过这个开关」会记一次（只记设备标识，不记物品件数和物品内容）。"
  },
  {
    id: "M95",
    desc: "DoD 55 正文改回「你删掉 N 件物品了」（按验收正文实现 → 复活「我什么时候删了 23 件」）",
    file: "docs/requirements/expiry/prd.md",
    from: "       「**你删掉物品了**」+「要不要记点新的？」（**不带件数**，见下注）；",
    to:   "       「**你删掉 N 件物品了**」+「要不要记点新的？」；"
  },
  {
    id: "M96",
    desc: "空态② 把「删掉的物品无法恢复」放回引导句之前（视线先落在坏消息上）",
    file: "prototype/index.html",
    from: "<p class=\"t2\">要不要记点新的？<br>删掉的物品无法恢复<br>",
    to:   "<p class=\"t2\">删掉的物品无法恢复<br>要不要记点新的？<br>"
  },
  {
    id: "M97",
    desc: "示例物品 id 改回固定序号（连续载入两次 → id 撞车 → 删除一次删多件，DoD 65）",
    file: "prototype/core.js",
    from: '    id:"seed_" + batch + "_" + i,',
    to:   '    id:"seed_" + i,'
  },
  /* ---------- 工具箱架构（DoD 66–70）---------- */
  {
    id: "M98",
    desc: "冷启动落点被改到别的页（今日总览 = 冷启动第一页的**固定**落点被改掉 → 用户一进来看到的是工具页，DoD 68① / D-186）",
    file: "prototype/index.html",
    from: "  UI.page = \"overview\";\n  return UI.page;",
    to:   "  UI.page = \"home\";\n  return UI.page;"
  },
  {
    id: "M99",
    desc: "入口表里某个模块的 id 写错（注册表里有、入口区里点不到 = 用户看不到该模块，DoD 66 防漂移）",
    file: "prototype/index.html",
    from: "  { id:\"todo\",   name:\"待办\",       desc:\"查看待办与日程提醒\" },",
    to:   "  { id:\"todoX\",  name:\"待办\",       desc:\"查看待办与日程提醒\" },",
  },
  {
    id: "M100",
    desc: "落盘时丢掉 defaultTool（界面说设了、下次冷启动又没了，DoD 67②）",
    file: "prototype/index.html",
    from: "function save(db, quiet){\n  DB = db;",
    to:   "function save(db, quiet){\n  DB = db;\n  db = Object.assign({}, db); delete db.defaultTool;"
  },
  {
    id: "M101",
    desc: "工具首页的返回不回今日总览（用户在工具里出不去，DoD 69②）",
    file: "prototype/index.html",
    from: "    else if (UI.page === \"home\"){ if(OVERVIEW_RETURN) restoreOverview(); else go(\"overview\"); }",
    to:   "    else if (UI.page === \"home\") go(\"home\");"
  },
  {
    id: "M102",
    desc: "load() 把老盘里的 defaultTool 残留带进根对象（D-187 过渡期清理失效 → 根对象多一个键 = 按路径而异的伪不变量，DoD 58）",
    file: "prototype/index.html",
    from: "      lastShelfByCat: (parsed.lastShelfByCat && typeof parsed.lastShelfByCat === \"object\") ? parsed.lastShelfByCat : {},",
    to:   "      lastShelfByCat: (parsed.lastShelfByCat && typeof parsed.lastShelfByCat === \"object\") ? parsed.lastShelfByCat : {},\n      defaultTool: parsed.defaultTool !== undefined ? parsed.defaultTool : null,"
  },
  {
    id: "M103",
    desc: "defaultTool 被写进导出产物（设备状态混进业务数据，DoD 70①）",
    file: "prototype/core.js",
    from: "    categories: DB.categories, items: DB.items",
    to:   "    categories: DB.categories, items: DB.items, defaultTool: DB.defaultTool"
  },
  {
    id: "M104",
    desc: "语音入口绕过示例浮层，直接进录音态（DoD 73①）",
    file: "prototype/index.html",
    from: '  if (act === "voice-open"){ voiceOpenExample(); return; }',
    to:   '  if (act === "voice-open"){ UI.voice = { stage:"recording", exampleShown:true, skippedExample:true, text:"", parsed:null, filled:0, seconds:0, startedAt:0 }; renderVoiceSheet(); return; }'
  },
  {
    id: "M105",
    desc: "语音结果覆盖已手填的字段（DoD 74①）",
    file: "prototype/core.js",
    from: '  if (!f.name && parsed.name){ f.name = parsed.name; filled.push("name"); }',
    to:   '  if (parsed.name){ f.name = parsed.name; filled.push("name"); }'
  },
  {
    id: "M106",
    desc: "解析不出生产日期就填今天（到期日被静默算错，DoD 74②）",
    file: "prototype/core.js",
    from: '  if (!f.prod && parsed.prod){ f.prod = parsed.prod; filled.push("prod"); }',
    to:   '  if (!f.prod){ f.prod = parsed.prod || toISO(today()); filled.push("prod"); }'
  },
  {
    id: "M107",
    desc: "主色改回参考图原色 #4F9A76（白字对比度静默掉到 3.38:1，DoD 71①）",
    file: "prototype/index.html",
    // ⚠️ **D-188（2026-11-04）· 重锚**：同上（模块的 `:root` 令牌也进了本文件 → 短锚点 9 处不唯一）
    //   → 改为**主原型 `:root` 那一整行** → 唯一。
    //   → 仍不唯一（模块的令牌行文本与主原型**逐字相同**）→ 再加**主原型独有的那行注释**做锚。
    from: "/* —— 主色（梅子紫） —— */\n  --primary:#4d3045; --primary-deep:#3d2537; --primary-grad:linear-gradient(135deg,#4d3045,#3d2537);",
    to:   "/* —— 主色（梅子紫） —— */\n  --primary:#4F9A76; --primary-deep:#3d2537; --primary-grad:linear-gradient(135deg,#4d3045,#3d2537);"
  },
  {
    id: "M108",
    desc: "删除物品改成按 name 过滤（删一条会删光所有同名物品，DoD 72③）",
    file: "prototype/index.html",
    from: "    const kept = DB.items.filter(x=>x.id!==id);",
    to:   "    const kept = DB.items.filter(x=>x.name!==((del&&del.name)||\"\"));"
  },
  {
    id: "M109",
    desc: "中文数字解析失效（ASR 转成中文数字时永远解析不出日期，DoD 75①）",
    file: "prototype/core.js",
    from: "  if (/^[零〇一二三四五六七八九两]+$/.test(s)){",
    to:   "  if (false){"
  },
  {
    id: "M110",
    // ⚠️ **r30 换靶（死变异修复）**：
    //   原靶 = 原型调用点多传一个 `text: text`（把识别文本塞进上报载荷）。
    //   ⚠️ **r30 后它成了死变异**：`voice_result` 的白名单里**没有** `text`
    //     → 原型 `track()` 的运行时守卫**直接把 `text` 丢弃**（DoD 102②）→ **变异打上了却没有任何后果**。
    //   → **那个不变量现在由谁守**：**共享层白名单表**（`core.js` 的 `TRACK_ALLOWED`）
    //     + 「原型 `track()` 必须运行时丢弃白名单外的字段」那条断言（`M324` 打的就是那个机制）。
    //   → 本条改打**表本身**：让 `text` **进白名单** → 此时「§12 未登记的字段进了白名单」→ 由 §12 双向对账抓。
    desc: "识别文本被写进**白名单**（`voice_result.text`）→ 用户口述内容外传（DoD 78 / DoD 102）",
    file: "prototype/core.js",
    from: '  voice_result:      ["result", "text_len", "duration_ms", "filled", "err"],',
    to:   '  voice_result:      ["result", "text", "text_len", "duration_ms", "filled", "err"],   // 变异：识别文本进了白名单'
  },
  {
    id: "M111",
    desc: "密钥被写进原型源码（前端包可反编译 = 密钥公开，DoD 77①）",
    file: "prototype/index.html",
    from: "  + \"牛奶，有效期到 2027 年 3 月 31 号。\";",
    to:   "  + \"牛奶，有效期到 2027 年 3 月 31 号。\"; const LEAKED_KEY = " + JSON.stringify(FAKE_KEY) + ";"
  },
  {
    id: "M112",
    desc: "示例浮层删掉「跳过示例」出口（示例的第二个出口消失，DoD 73③）",
    file: "prototype/index.html",
    from: '<button class="m-cancel" data-act="voice-skip">跳过示例，直接录</button>',
    to:   '<button class="m-cancel" data-act="voice-cancel">取消</button>'
  },
  {
    id: "M113",
    desc: "识别成功但没填进去时谎报「没听清」（用户以为要重录一遍，DoD 74⑤）",
    file: "prototype/index.html",
    from: '         : ((v.result === "no_field") ? "识别到的内容表单里已经有了，请核对"',
    to:   '         : ((v.result === "no_field") ? "没听清，请手填"'
  },
  {
    id: "M114",
    desc: "临期阈值默认值 7 → 3（一夜之间所有物品变「即将到期」，DoD 79①）",
    file: "prototype/core.js",
    from: "  threshold: 7,",
    to:   "  threshold: 3,"
  },
  {
    id: "M115",
    desc: "阈值闭集少了 30（可选值不再恰为 {3,7,15,30}，DoD 79②③）",
    file: "prototype/index.html",
    from: "const THRESHOLD_SET = [3,7,15,30];",
    to:   "const THRESHOLD_SET = [3,7,15];"
  },
  {
    id: "M116",
    desc: "导出文件改成 .csv（v1.0 只做 JSON，DoD 80①）",
    file: "prototype/index.html",
    from: 'a.download = "shelf-life-export-" + toISO(today()) + ".json";',
    to:   'a.download = "shelf-life-export-" + toISO(today()) + ".csv";'
  },
  {
    id: "M117",
    desc: "保存时把台账再写一份分片 key（存储分片，DoD 81）",
    file: "prototype/index.html",
    from: '  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); }\n  catch(e){',
    to:   '  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); localStorage.setItem(LS_KEY + "_part1", JSON.stringify(db)); }\n  catch(e){'
  },
  {
    id: "M118",
    desc: "物品记录被塞进数量字段（模型前提「一件=一个到期日」被改掉，DoD 82①）",
    file: "prototype/index.html",
    from: "DB.items = [Object.assign({ id, createdAt:Date.now() }, payload)].concat(prevItems);",
    to:   "DB.items = [Object.assign({ id, createdAt:Date.now(), qty:1 }, payload)].concat(prevItems);"
  },
  {
    id: "M119",
    desc: "组合期限不再检测（「保质期两年三个月」又只取首段 → 到期日少算 3 个月，DoD 83②）",
    file: "prototype/core.js",
    from: '  return /^\\s*[零〇一二三四五六七八九十两0-9]{1,4}\\s*个?\\s*(年|月|天|日)/.test(tail);',
    to:   '  return false;'
  },
  {
    id: "M120",
    desc: "组合期限留空时谎报「没听清」（识别其实是成功的，DoD 84②）",
    file: "prototype/index.html",
    from: '    const compound = !!(v.parsed && (v.parsed.compoundShelf || v.parsed.compoundOpen));\n    const msg = compound\n      ? ((v.result === "filled" ? ("已填入 " + n + " 项。") : "")\n         + "检测到组合期限（如「两年三个月」）：v1.0 不自动换算 → 已留空，请手填。")',
    to:   '    const compound = !!(v.parsed && (v.parsed.compoundShelf || v.parsed.compoundOpen));\n    const msg = compound\n      ? ((v.result === "filled" ? ("已填入 " + n + " 项。") : "")\n         + "没听清，请手填。")'
  },
  {
    id: "M121",
    desc: "首页「其中 N 件按开封后期限计算」恒不显示（解释消失，DoD 85①）",
    file: "prototype/index.html",
    from: '    .filter(it => !it.handledAt && (UI.catFilter === "all" || it.cat === UI.catFilter) && it.openBased).length;',
    to:   '    .filter(it => false).length;'
  },
  {
    id: "M122",
    desc: "首页「其中 N 件」的 N 与列表实际数量对不上（DoD 85②）",
    file: "prototype/index.html",
    from: 'const openBasedCount = DB.items.map(decorate)\n    .filter(it => !it.handledAt && (UI.catFilter === "all" || it.cat === UI.catFilter) && it.openBased).length;',
    to:   'const openBasedCount = DB.items.map(decorate)\n    .filter(it => !it.handledAt && (UI.catFilter === "all" || it.cat === UI.catFilter) && it.openBased).length + 1;'
  },
  {
    id: "M123",
    desc: "首页排序去掉状态分组（退化成全局按天数混排 → 「日期无效」插进有效物品中间，DoD 86①③）",
    file: "prototype/index.html",
    from: "    .filter(it => UI.showHandled || !it.handledAt)   // 「已处理」默认折叠（归档不是\"要管的东西\"）\n    .sort((a,b) => {\n      const rank = { expired:0, expiring:1, normal:2, invalid:3 };\n      if (rank[a.status] !== rank[b.status]) return rank[a.status] - rank[b.status];\n",
    to:   "    .filter(it => UI.showHandled || !it.handledAt)   // 「已处理」默认折叠（归档不是\"要管的东西\"）\n    .sort((a,b) => {\n"
  },
  {
    id: "M124",
    desc: "PRD §14.4 的 save(DB) 调用点数写成旧数 23（规格数字与实现脱节 → 迁移清单照错规模改）",
    file: "docs/requirements/expiry/prd.md",
    from: "   原型 `save(DB)` 共 **21** 个调用点 —— 走 `commit()` 的 15 处 + 裸 `if (!save())` **2 处**",
    to:   "   原型 `save(DB)` 共 **23** 个调用点 —— 走 `commit()` 的 15 处 + 裸 `if (!save())` **2 处**"
  },
  {
    id: "M125",
    desc: "PRD §14.4 的 escapeHTML 调用数写成 26（把「grep 命中数」当「调用数」）",
    file: "docs/requirements/expiry/prd.md",
    from: "| `escapeHTML`（25 处调用）（2026-11-06-3 统一设置与来源反馈新增转义；主理人selfcheck实测，来源：expiry/history/walkthroughs/2026-11-06-navigation-settings-chief-selfcheck-final.log） | WXML `{{}}` 插值**自带转义**，无 `innerHTML` 就没有施加点 | v1.0 **直接删掉**（备注不开放编辑，见 DoD 31）；v1.1 若用 `<rich-text>` 渲染备注才需自行转义 |",
    to:   "| `escapeHTML`（26 处调用） | WXML `{{}}` 插值**自带转义**，无 `innerHTML` 就没有施加点 | v1.0 **直接删掉**（备注不开放编辑，见 DoD 31）；v1.1 若用 `<rich-text>` 渲染备注才需自行转义 |"
  },
  {
    id: "M126",
    desc: "PRD §7.5 的根对象键名列表漏掉 weights（r55 新增的瘦了么顶层键 → 照抄会漏存体重记录）",
    file: "docs/requirements/expiry/prd.md",
    from: "  `{schemaVersion, threshold, notify, dnd, analytics, continuousMode, categories, items, deviceId, lastCategory, lastShelfByCat, weights, weightSettings, ledgerEntries}`，\n  与 §7.3 / §5.7 的导入导出结构**字段名与业务结构一致**（存储侧多 `deviceId` 与 `lastCategory`/`lastShelfByCat`",
    to:   "  `{schemaVersion, threshold, notify, dnd, analytics, continuousMode, categories, items, deviceId, lastCategory, lastShelfByCat, weightSettings, ledgerEntries}`，\n  与 §7.3 / §5.7 的导入导出结构**字段名与业务结构一致**（存储侧多 `deviceId` 与 `lastCategory`/`lastShelfByCat`"
  },
  {
    id: "M127",
    desc: "PRD §7.5 的根对象键数写成 13（r55 之前的旧数 → 缺键 = 开关被静默复位）",
    file: "docs/requirements/expiry/prd.md",
    from: "根对象键集合必须恒为 14 键",
    to:   "根对象键集合必须恒为 13 键"
  },
  {
    id: "M128",
    desc: "PRD §14.4 删掉「svg data URI 不保证生效」这句（原型里明明有 CSS 背景里的 svg data URI → 实施者不知道要换 base64）",
    file: "docs/requirements/expiry/prd.md",
    from: "但 **svg data URI 不保证生效**",
    to:   "但 **本机显示正常**"
  },
  {
    id: "M129",
    desc: "PRD §14.4 把 `vw` 改回「不可用」（与官方 WXSS 文档冲突 → 凭印象写错事实）",
    file: "docs/requirements/expiry/prd.md",
    from: "| CSS `vh` / `vw` | ⚠️ **这两者必须分开说**：官方 WXSS 文档**明确支持 `vw`**",
    to:   "| CSS `vh` / `vw` | **不可用**"
  },
  {
    id: "M130",
    desc: "PRD §14.4 删掉 env(safe-area) 行的「原型未用」标注（幽灵行 → 实施者去找一段不存在的代码）",
    file: "docs/requirements/expiry/prd.md",
    from: "| ⚠️ **原型未用**（前瞻项）：`env(safe-area-inset-bottom)` |",
    to:   "| `env(safe-area-inset-bottom)` |"
  },
  {
    id: "M131",
    desc: "PRD §14.4 整行删掉 `:nth-child(n)` 那一条（漏掉一条迁移做法 → 真机上动画延迟静默失效）",
    file: "docs/requirements/expiry/prd.md",
    from: "| `:nth-child(n)`（**6 处**：`.wave i:nth-child(2)…(7)`，语音「识别中…」波纹动画） | 官方 WXSS 文档明确：「**不支持带参数的伪类和伪元素选择器**」→ `:nth-child(2)` **整条规则不生效**、**不报错** | 6 个波纹会**同时起伏**（延迟全丢）→ 改用 WXML `wx:for` + `index` 生成 `style=\"animation-delay:{{index*0.1}}s\"`，或给 6 个元素加显式 class（`.wave-i2`…`.wave-i7`） |\n",
    to:   ""
  },
  /* ---------- r20 批次：L1 纯逻辑层（DoD 88）---------- */
  {
    id: "M132",
    desc: "core.js 里插入顶层 DOM 访问（L1 必须能裸 require → 这一行让 require 直接抛错）",
    file: "prototype/core.js",
    from: 'const DAY_MS = 86400000;',
    to:   'const DAY_MS = 86400000;\nvar __l1DomProbe = document.getElementById("viewport");'
  },
  {
    id: "M133",
    desc: "core.js 里藏一个 localStorage 探针（L1 不得依赖宿主存储 → 藏在函数里不会影响 require，只能靠扫源码抓）",
    file: "prototype/core.js",
    from: 'const SUGGEST_MAX_AGE = 30 * 86400000;   // 超过 30 天不再展示建议（那一件可能早被处理掉了）',
    to:   'const SUGGEST_MAX_AGE = 30 * 86400000;   // 超过 30 天不再展示建议（那一件可能早被处理掉了）\nfunction __l1StorageProbe(){ return localStorage.getItem("shelf-life-manager-v1"); }'
  },
  {
    id: "M134",
    desc: "PRD §14.5.1 的成员清单删掉一个（清单 ↔ 导出集合脱节 → 实施者照清单搬会漏）",
    file: "docs/requirements/expiry/prd.md",
    from: "| 示例数据 | `buildSeed` `solveBack` `solveProd` `applySeedDemo` `lastShelfOf` |",
    to:   "| 示例数据 | `buildSeed` `solveBack` `solveProd` `applySeedDemo` |"
  },
  {
    id: "M135",
    desc: "core.js 少导出一个成员（清单里有、导出里没有 → 小程序端 require 不到它）",
    file: "prototype/core.js",
    from: "    parseVoiceText, reachedBuckets, relDays, solveBack,",
    to:   "    reachedBuckets, relDays, solveBack,"
  },
  {
    id: "M136",
    desc: "把 L1 成员 cdClass 抄回页面层（抽了又抄回去 → 两份实现迟早漂移）",
    file: "prototype/index.html",
    from: '/* ==================== 渲染：通用 ==================== */',
    to:   '/* ==================== 渲染：通用 ==================== */\nfunction cdClass(st){ return st === "expired" ? "dg" : st === "expiring" ? "warn" : ""; }'
  },
  /* ---------- r21 批次：§14.4 官方口径台账（DoD 89）---------- */
  {
    id: "M137",
    desc: "PRD §14.4 把 toast 的「最多 7 个汉字」改成「最多 9 个汉字」（官方口径漂移 → 实施者照抄会写超长提示）",
    file: "docs/requirements/expiry/prd.md",
    from: "时 title **最多 7 个汉字**，`icon:'none'` **最多两行**〔OF-08〕",
    to:   "时 title **最多 9 个汉字**，`icon:'none'` **最多两行**〔OF-08〕"
  },
  {
    id: "M138",
    desc: "官方口径台账把 OF-08 的一手官方链接换成非官方站点（核实状态与证据脱节 → 底账失去意义）",
    file: "docs/requirements/expiry/platform-risks.md",
    from: "### OF-08 `wx.showToast` 的 title 长度上限\n- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.showToast.html",
    to:   "### OF-08 `wx.showToast` 的 title 长度上限\n- **官方文档**：https://blog.example.com/wx.showToast.html"
  },
  {
    id: "M139",
    desc: "官方口径台账删掉整条 OF-09（noConflict）（台账被瘦身 → §14.4 的引用悬空）",
    file: "docs/requirements/expiry/platform-risks.md",
    from: "### OF-09 `noConflict` 可取消 toast / loading 的互斥特性（基础库 2.22.1）\n- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.hideToast.html ；https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.hideLoading.html\n- **核实日期**：2026-10-22\n- **核实状态**：一手正文\n- **官方口径**：`noConflict` boolean，默认 `false`，说明「目前 toast 和 loading 相关接口可以相互混用，**此参数可用于取消混用特性**」，最低版本 **2.22.1**。\n- **PRD 落点**：表格行「自绘 toast（可叠加、可长文案）」\n- **关键值**：noConflict、基础库 ≥ 2.22.1\n\n",
    to:   ""
  },
  {
    id: "M140",
    desc: "PRD §14.4 把 〔OF-09〕 改成不存在的 〔OF-99〕（规格引用了底账里没有的条目）",
    file: "docs/requirements/expiry/prd.md",
    from: "〔OF-09〕",
    to:   "〔OF-99〕"
  },
  {
    id: "M141",
    desc: "官方口径台账把 OF-04 的关键值「2–5 项」改成「2–9 项」（数字漂移 → 底账与 PRD 对不上）",
    file: "docs/requirements/expiry/platform-risks.md",
    from: "- **关键值**：2–5 项、最少 2 个、最多 5 个",
    to:   "- **关键值**：2–9 项、最少 2 个、最多 5 个"
  },
  /* ---------- r22 批次：本地 ASR 代理的密钥边界（DoD 90）---------- */
  {
    id: "M142",
    desc: "本地 ASR 代理改成监听 0.0.0.0（带密钥的转发服务暴露到局域网）",
    file: "tools/asr-proxy.js",
    from: "const HOST = \"127.0.0.1\";",
    to:   "const HOST = \"0.0.0.0\";"
  },
  {
    id: "M143",
    desc: "本地 ASR 代理把音频落盘（§14.6「不存音频」被破坏 → 隐私承诺失守）",
    file: "tools/asr-proxy.js",
    from: "const fs = require(\"fs\");\nconst path = require(\"path\");",
    to:   "const fs = require(\"fs\");\nconst path = require(\"path\");\nfs.writeFileSync(\"/tmp/asr-proxy-leak.wav\", Buffer.from(\"x\"));"
  },
  {
    id: "M144",
    desc: "本地 ASR 代理里硬编码一把密钥（密钥只能从本地私有配置读）",
    file: "tools/asr-proxy.js",
    from: "const ROOT = path.join(__dirname, \"..\");",
    to:   "const ROOT = path.join(__dirname, \"..\");\nconst HARDCODED_KEY = \"sk-\" + \"cp-\" + \"A\".repeat(24);"
  },
  {
    id: "M145",
    desc: "原型主体里出现 apiKey 标识（密钥绝不能进前端包，DoD 77/90）",
    file: "prototype/index.html",
    from: "const VOICE_SAMPLE_ASR   = \"纯牛奶，生产日期是二零二六年十月一日，保质期六个月。\";",
    to:   "const VOICE_SAMPLE_ASR   = \"纯牛奶，生产日期是二零二六年十月一日，保质期六个月。\";\nconst apiKey = \"local-only\";"
  },
  {
    id: "M146",
    desc: "PRD §14.6 把本地代理端口写错（文档与代码各写各的 → 实施者照文档做连不上）",
    file: "docs/requirements/expiry/prd.md",
    from: "| **本地代理默认端口** | 默认 **18788**（`ASR_PROXY_PORT` 可改） |",
    to:   "| **本地代理默认端口** | 默认 **18799**（`ASR_PROXY_PORT` 可改） |"
  },
  {
    id: "M147",
    desc: "原型删掉「模拟识别」标注（把演示结果说成用户说的话 → 界面说谎）",
    file: "prototype/index.html",
    from: "      ${(v.source === \"simulate\") ? '<p class=\"voicehint\">⚠️ 这是**模拟识别**的结果 —— 原型**不录音、不联网**（真机端由设备直连 MiniMax ASR，见 §14.6）；这段话不是你说的。</p>' : \"\"}",
    to:   "      ${\"\"}"
  },
  /* ---------- r22 批次：中文数字千位解析（DoD 75）---------- */
  {
    id: "M148",
    desc: "core.js 的中文数字千/百位解析被改坏（「二千零二十六」再也解析不出 2026 → 语音日期静默为空）",
    file: "prototype/core.js",
    from: "      const d = CN_DIGIT[ch];\n      if (d == null) return null;\n      num = d;",
    to:   "      const d = CN_DIGIT[ch];\n      if (d == null) return null;\n      num = 0;"
  },
  {
    id: "M149",
    desc: "core.js 去掉年份合法区间检查（「三千零二十六年」= 3026 被当成 2026 → 到期日静默算错）",
    file: "prototype/core.js",
    from: "  if (y < 1900 || y > 2100) return \"\";\n  // ⚠️ **严格日历日校验**（CR-003）：只查「日 ≤ 31」会放行 2 月 30 日 / 4 月 31 日 /",
    to:   "  // ⚠️ **严格日历日校验**（CR-003）：只查「日 ≤ 31」会放行 2 月 30 日 / 4 月 31 日 /"
  },
  {
    id: "M150",
    desc: "交接文档的实测基线表把 PRD 行数的口径指向错文件（声称值与实测值脱节 → 数字失准无人发现）",
    file: "docs/requirements/handoff.md",
    // 2026-11-02 迁移：file 由 docs/现状梳理.md 平移；from/to 的口径串随 §3.3 基线表 wc: 同批改新路径
    from: "`wc:docs/requirements/expiry/prd.md`",
    to:   "`wc:docs/requirements/GLOSSARY.md`"
  },
  {
    id: "M151",
    desc: "交接文档的已决表少了 #13 主色一条（漏登记已拍板项 → 实施者去重开一个已经拍完的板）",
    file: "docs/requirements/handoff.md",
    from: "| #13 | 改「暖纸调性」，主色取梅子紫 `#4d3045`（r65 修订，取代原「压暗保留绿 `#3F8265`」） | §16.2 #13 |\n",
    to:   ""
  },
  {
    id: "M152",
    desc: "交接文档的已决表把 #16 同名重复的编号写成 #99（凭空多一项 + 漏掉一条 → 双向对账必须两侧都抓）",
    file: "docs/requirements/handoff.md",
    from: "| #16 | 照常各录一条 —— 不做合并、不加数量字段 | §16.2 #16 |",
    to:   "| #99 | 照常各录一条 —— 不做合并、不加数量字段 | §16.2 #99 |"
  },
  {
    id: "M153",
    desc: "自检里折叠态摘要的字数守卫被放宽到 120 字，而 PRD §5.7 仍写 95 字（规格与守卫分叉 = 一条没人实现的假承诺）",
    file: "tools/selfcheck.js",
    from: "折叠态摘要必须压到 ≤ 140 字（r23 原为 95 字",
    to:   "折叠态摘要必须压到 ≤ 160 字（r23 原为 95 字"
  },
  {
    id: "M155",
    desc: "交接文档的实测基线表里 PRD 行数漂成一个错数（交接文档数字失准 → 实施者按错行号去改文件）",
    file: "docs/requirements/handoff.md",
    // ⚠️ **锚点里不能写死规格数字** —— 写死「3041」时，PRD 一改、表一回填 → 锚点失配 →
    //   闸门把「变异没打上」记成「漏网」（两件事混在一起，看起来像有假绿，其实是变异坏了）。
    //   → 用 `__PRD_LINES__` 占位符，运行时按**当前实测**的 PRD 行数解析（口径与 selfcheck 的 `wc:` 一致）。
    // 2026-11-02 迁移：file 由 docs/现状梳理.md 平移；口径串随 §3.3 基线表同批改新路径。
    from: "| PRD 行数 | __PRD_LINES__ | `wc:docs/requirements/expiry/prd.md` |",
    to:   "| PRD 行数 | 9999 | `wc:docs/requirements/expiry/prd.md` |"
  },
  {
    id: "M154",
    desc: "交接文档的「归属 v1.1」表少了 #21 一条（漏登记未拍板项 → 实施者以为这条还没定，去等一个不会来的拍板）",
    file: "docs/requirements/handoff.md",
    from: "| #21 | 详情页「恢复提醒」入口 | v1.0 **不做**：v1.0 的「先别提醒」本来就**可撤销**（提醒中心有「恢复提醒」分区），详情页再加一个是重复 → **等 v1.1 决定提醒中心是否并入详情页时再统一处理** |\n",
    to:   ""
  },
  {
    id: "M156",
    desc: "直填到期日被从三组取 min 里剔除（§6.1.6：直填组静默失效 → 用户直填的到期日被无视，回到硬凑生产日期的老路）",
    file: "prototype/core.js",
    from: "  const direct = validDirectExpiry(item.directExpiry);   // §6.1.6：单字段成组，直接参与取 min",
    to:   "  const direct = null;   // §6.1.6：单字段成组，直接参与取 min"
  },
  {
    id: "M157",
    desc: "decorate 的 directBased 来源标注被写死为 false（§6.1.6：详情页/首页永远不标「到期日为直接填写」→ 来源不可见）",
    file: "prototype/core.js",
    from: "    openBased: eff && eff.source === \"open\", directBased: eff && eff.source === \"direct\" });",
    to:   "    openBased: eff && eff.source === \"open\", directBased: false });"
  },
  {
    id: "M158",
    desc: "blankForm 漏掉 directExpiry 字段（§6.1.6：连续录入的第二件起表单缺直填字段 → 保存时读 undefined 被当未填）",
    file: "prototype/core.js",
    from: "           directExpiry:\"\", note:\"\", mode:\"shelf\", errors:{}, fromVoice:{} };",
    to:   "           note:\"\", mode:\"shelf\", errors:{}, fromVoice:{} };"
  },
  {
    id: "M159",
    desc: "直填目标的日历也拒绝未来日期（§6.1.6：到期日本来就常是未来 → 用户选不了真实的「有效期至」）",
    file: "prototype/index.html",
    from: "    if (tgt !== \"expiryDate\" && iso > toISO(today())){ toast(\"不能选择未来日期\"); return; }",
    to:   "    if (iso > toISO(today())){ toast(\"不能选择未来日期\"); return; }"
  },
  {
    id: "M160",
    desc: "自绘日历 ‹ › 翻页的年份下界从 1900 被放宽到 1800（§6.4：规格写死 1900 下界 → 翻到 1900 之前 = 可表示范围外的日期）",
    file: "prototype/index.html",
    from: "    if (nd.getFullYear() < 1900) nd = new Date(1900, 0, 1);",
    to:   "    if (nd.getFullYear() < 1800) nd = new Date(1800, 0, 1);"
  },
  {
    id: "M161",
    desc: "doSave 的直填组成组判据被写死为 false（§6.1.6：仅直填的保存被「三组皆空」拦截 → 直填路径整体死掉，用户被迫硬凑生产日期）",
    file: "prototype/index.html",
    from: "  const hasDirect = !!(f.directExpiry && validDirectExpiry(f.directExpiry));",
    to:   "  const hasDirect = false;"
  },
  {
    id: "M162",
    desc: "回访引导条的显示门槛从「曾录入 ≥ 1 件」抬到「≥ 2 件」（§5.1 F1.8：只录过 1 件就走的用户 —— 恰是最需要回访的那批 —— 看不到引导）",
    file: "prototype/index.html",
    from: "    ${EVER_ADDED > 0 && !FAV_HINT_OFF ? `",
    to:   "    ${EVER_ADDED > 1 && !FAV_HINT_OFF ? `"
  },
  {
    id: "M163",
    desc: "引导条关闭位不落 true（§5.1 F1.8：点 × 后引导条仍反复出现 → 一次性引导变成永久骚扰，用户会当作 bug）",
    file: "prototype/index.html",
    from: "    FAV_HINT_OFF = true;",
    to:   "    FAV_HINT_OFF = false;"
  },
  {
    id: "M164",
    desc: "抽屉五模块行丢失真实导航事件（D-198：模块按钮虽可展开，行点击无去处）",
    file: "prototype/index.html",
    from: 'class="toolcard ov-module-row" data-act="open-module"',
    to:   'class="toolcard ov-module-row" data-act="noop-module"'
  },
  {
    id: "M165",
    desc: "toast 文案里渗进内部术语「台账」（§8.4 文案纪律：用户不知道自己的物品列表叫「台账」→ DoD 95 守卫必须抓出来）",
    file: "prototype/index.html",
    from: "    toast(\"已保存，继续录入下一件\");",
    to:   "    toast(\"已保存到台账，继续录入下一件\");"
  },
  {
    id: "M166",
    desc: "PRD §14.5 正文的 L3 条数与表格脱节（正文写 7 条、表格 12 行 → 实施者按正文办事 → 5 条真机项被静默漏验）",
    file: "docs/requirements/expiry/prd.md",
    from: "**这 16 条只能人工验**",
    to:   "**这 7 条只能人工验**"
  },
  {
    id: "M167",
    desc: "交接文档 §4.2 的 L3 条数与 PRD 同源口径脱节（交接文档写 7 条、PRD 表格 12 行 → 实施者读交接文档排期 → 漏验）",
    file: "docs/requirements/handoff.md",
    from: "**L3 真机清单 16 条只能人工验**",
    to:   "**L3 真机清单 7 条只能人工验**"
  },
  {
    id: "M168",
    desc: "PRD §14.5 的「v1.0 实际需人工验条数」与「v1.1 不适用 2 条」脱节（写 12 条 → 读者按 12 条排期，实际只有 10 条可验）",
    file: "docs/requirements/expiry/prd.md",
    from: "v1.0 实际需人工验的是 14 条",
    to:   "v1.0 实际需人工验的是 12 条"
  },

  /* ---------- 小程序端（r25）：A3 存储层 / A4 迁移清单 / A5 禁止项 ---------- */
  {
    id: "M169",
    desc: "影子键改成异步 wx.setStorage（两个都异步 → 「主键落盘成功 → 影子键写入」变成竞态，§14.4 ③）",
    file: "miniprogram/utils/storage.js",
    // ⚠️ **锚点换到 writePrefs 里的独立影子键写**（不是 success 分支里那次）：
    //   ① 那个调用点的文本**跨版本逐字节稳定** —— success 分支那次跟着「统一写队列」重构在缩进，
    //      锚点就得跟着漂（r38 已漂过一次）；
    //   ② writePrefs 的注释原文就是「写影子键（**同步**）：只在主键成功之后调用」
    //      → 把它改成异步，正是本条要表达的语义。
    // ⚠️ **产物必须仍是合法 JS** —— 原来的写法（把 setStorageSync 换成 setStorage({ ... })
    //   却不动收尾的 `}));`）会让 options 对象的花括号**闭合不上**
    //   → 闸门是**靠 SyntaxError 崩溃**抓到的，不是靠第四闸那条守卫
    //   → 守卫坏了这条变异照样「被抓到」= 对该守卫没有区分力的假绿。
    //   → 这里的写法**自带完整闭合** → 产物合法 → 只能靠守卫抓到它。
    // ⚠️ **归属核对**：第四闸「主键用 wx.setStorage（异步）、影子键用 wx.setStorageSync（同步）」
    //   里的**反向断言**（影子键不得用异步 wx.setStorage 写）→ 这条就是它的靶。
    from: "  try{ wx.setStorageSync(PREFS_KEY, JSON.stringify(payload)); }",
    to:   "  try{ wx.setStorage({ key: PREFS_KEY, data: JSON.stringify(payload) }); }"
  },
  {
    id: "M170",
    desc: "写盘失败时不再区分 quiet（静默写也会弹「保存失败，请重试」→ 用户被一条与操作无关的提示打断）",
    file: "miniprogram/utils/storage.js",
    from: "          if (!quiet) toastFail();",
    to:   "          toastFail();"
  },
  {
    id: "M171",
    desc: "写盘失败的 console.warn 被删（quiet 写失败后完全无痕 → 影子键长期陈旧且无人知晓，§14.4 ①）",
    file: "miniprogram/utils/storage.js",
    from: "          console.warn(\"保存失败: storageWriteFailed\");",
    to:   ""
  },
  {
    id: "M172",
    desc: "commit() 回滚时不再还原模块级 EVER_ADDED（内存计数变了、磁盘影子键还是旧值 → 空态分叉错误，DoD 60）",
    file: "miniprogram/utils/storage.js",
    from: "        EVER_ADDED = everBefore;           // 模块级计数一并回滚",
    to:   "        // 不还原 EVER_ADDED"
  },
  {
    id: "M173",
    desc: "commit() 在**失败分支**也弹成功提示（写盘失败却告诉用户「已保存」→ 界面说谎，DoD 60）",
    file: "miniprogram/utils/storage.js",
    from: "        core.setDB(JSON.parse(s));         // 快照式回滚（不是自减）\n        EVER_ADDED = everBefore;           // 模块级计数一并回滚\n        return false;",
    to:   "        core.setDB(JSON.parse(s));\n        EVER_ADDED = everBefore;\n        if (okMsg) wx.showToast({ title: okMsg, icon: \"none\" });\n        return false;"
  },
  {
    id: "M174",
    desc: "「清空全部数据」不再删 _corrupted 副本（用户以为清干净了，设备上还留着完整台账的副本 → 隐私漏洞，DoD 63）",
    file: "miniprogram/utils/storage.js",
    // D-221：清空的备份、删除和回滚共用 CLEAR_SLOTS。
    // 漏掉这一个槽，清空仍报告成功，但设备上的损坏副本还在。
    from: "  { slot: \"corrupted\", key: CORRUPTED_KEY }",
    to:   ""
  },
  {
    id: "M175",
    desc: "commit() 里出现同步布尔回滚形态（if (!save(db)) → 小程序端 wx.setStorage 异步，布尔恒真 → 永不回滚，§14.4 ①）",
    file: "miniprogram/utils/storage.js",
    from: "    const everBefore = EVER_ADDED;        // ⚠️ 模块级计数单独快照（不在 DB 里）",
    to:   "    const everBefore = EVER_ADDED;\n    if (!save(core.getDB())) { return Promise.resolve(false); }   // ⚠️ 同步布尔回滚"
  },
  {
    id: "M176",
    desc: "主键改用 wx.getStorageSync 同步读（同步读拖慢启动 + 违反 A5「零全量读」）",
    file: "miniprogram/utils/storage.js",
    from: "function readMain(){ return runtime.readRaw(LS_KEY); }",
    to:   "function readMain(){ const raw = wx.getStorageSync(LS_KEY); return raw ? Promise.resolve({ state: runtime.PRESENT, raw: raw }) : runtime.readRaw(LS_KEY); }"
  },
  {
    id: "M177",
    desc: "app.json 里重新出现 tabBar 块（原生底栏机制复活 → 平台重新挂载底栏 → 全仓重新出现 tab 页 → 导航语义分叉 · AS-1 方案 A · D-213）",
    file: "miniprogram/app.json",
    from: "  \"pages\": [",
    to:   "  \"tabBar\": { \"custom\": true, \"list\": [ { \"pagePath\": \"pages/home/index\", \"text\": \"home\" } ] },\n  \"pages\": ["
  },
  {
    id: "M178",
    desc: "app.js 里重新引入「按启动参数决定落点」（那是页面路径、不是工具路由 → 落点随启动参数漂 → 用户看到没预期的页面，且不报错 · D-186）",
    file: "miniprogram/app.js",
    from: "    return this.reloadData({ readOnly: false });",
    to:   "    const entry = wx.getLaunchOptionsSync().path;\n    if (entry && entry !== \"pages/overview/index\") wx.reLaunch({ url: \"/\" + entry });\n    return this.reloadData({ readOnly: false });"
  },
  {
    id: "M179",
    desc: "总览的模块抽屉改用「切 tab」的 API（切 tab 只能跳 tab 页 → 全仓已无 tab 页 → 必失败 · 用户点了毫无反应 · AS-1 方案 A · D-213）",
    file: "miniprogram/pages/overview/index.js",
    from: "    wx.navigateTo({ url: hit.page });",
    to:   "    wx.switchTab({ url: hit.page });"
  },
  {
    id: "M180",
    desc: "首页列表分片从 20 改成 1000（一次性 setData 千条 → 超过 1024kB 上限直接失败，§14.4）",
    file: "miniprogram/pages/home/index.js",
    from: "const CHUNK = 20;",
    to:   "const CHUNK = 1000;"
  },
  {
    id: "M181",
    desc: "埋点改回 wx.reportAnalytics（官方已停止维护 → 后台数据可能不再进新统计口径，§14.4 / OF-13）",
    file: "miniprogram/utils/track.js",
    from: "    if (typeof wx !== \"undefined\" && wx && wx.reportEvent) wx.reportEvent(name, payload);",
    to:   "    if (typeof wx !== \"undefined\" && wx && wx.reportAnalytics) wx.reportAnalytics(name, payload);"
  },
  {
    id: "M182",
    desc: "语音波纹改回 :nth-child(n) 写法（WXSS 不支持带参数的伪类 → 6 个波纹同时起伏、延迟全丢，§14.4）",
    file: "miniprogram/pages/add/index.wxss",
    from: ".wave-i{",
    to:   ".wave i:nth-child(2){animation-delay:.1s}.wave i:nth-child(3){animation-delay:.2s}.wave-i{"
  },
  {
    id: "M183",
    desc: "i18n 字典里渗进内部术语「台账」（用户可见文案出现内部术语 → DoD 95 的守卫在两端都要守）",
    file: "miniprogram/i18n/index.js",
    from: "    saved: \"已保存\",",
    to:   "    saved: \"已保存到台账\","
  },
  {
    id: "M184",
    desc: "小程序端的 L1 副本被改写（不再是 prototype/core.js 的逐字节副本，还引入了 wx 平台 API → A2 的「逐字节一致」与「裸 require」两条同时红）",
    file: "miniprogram/utils/core.js",
    from: "const DAY_MS = 86400000;",
    to:   "const DAY_MS = 86400000;\nconst __probe = typeof wx !== \"undefined\" ? wx : null;"
  },
  {
    id: "M185",
    desc: "app.js 里重新引入「按库里有没有物品决定落点」（落点必须**恒定** = pages[0] → 改成按库内容推导 = 用户一有物品就被塞进另一个页面；PRD §4.4.2 / D-186）",
    file: "miniprogram/app.js",
    from: "    return this.reloadData({ readOnly: false });",
    to:   "    return this.reloadData({ readOnly: false }).then(function(res){\n      if (res.db && res.db.items && res.db.items.length) wx.reLaunch({ url: \"/pages/home/index\" });\n      return res;\n    });"
  },
  {
    id: "M186",
    desc: "app.js 里重新引入「动态拼出来的详情页路径」（落点必须**恒定** = pages[0] → 冷启动直接弹进某件物品的详情页，用户既看不到总览、也看不到自己的物品列表 · D-186）",
    file: "miniprogram/app.js",
    from: "    return this.reloadData({ readOnly: false });",
    to:   "    return this.reloadData({ readOnly: false }).then(function(res){\n      const item = res.db && res.db.items && res.db.items[0];\n      if (item) wx.navigateTo({ url: \"/pages/detail/index?id=\" + encodeURIComponent(item.id) });\n      return res;\n    });"
  },
  {
    id: "M187",
    desc: "i18n 字典删掉 home 的「全部」键（首页的「全部」分类 chip 渲染成空白 + setData 收到 undefined → 框架抛 MiniProgramError → 整条 Promise 链断掉 → **保存后的 toast 被吞掉**；实测 L2 抓到的真 bug）",
    file: "miniprogram/i18n/index.js",
    from: "    /** 「全部」分类 chip 的标签 **兼** 筛选说明里的分类名（原型：`chips = [{id:\"all\",name:\"全部\"}]`）。 */\n    all: \"全部\",\n",
    to:   "    /** 「全部」分类 chip 的标签 **兼** 筛选说明里的分类名（原型：`chips = [{id:\"all\",name:\"全部\"}]`）。 */\n"
  },
  {
    id: "M188",
    desc: "i18n 字典的名称长度提示改回「物品名称不能超过 20 个字」（PRD §6.4 表钉死的是「物品名称最多 30 字」，且实际阈值就是 30 → 两套文案，用户看到的提示词随实现而变）",
    file: "miniprogram/i18n/index.js",
    from: "    errNameLong: \"物品名称最多 30 字\"",
    to:   "    errNameLong: \"物品名称不能超过 20 个字\""
  },
  {
    id: "M189",
    desc: "首页删掉 `this.showHandled = false` 的初始化（render() 里 setData({showHandled: this.showHandled}) 收到 undefined → 框架抛 MiniProgramError → 保存后的 toast 被吞掉，用户以为没保存成功）",
    file: "miniprogram/pages/home/index.js",
    from: "    this.showHandled = false;\n",
    to:   ""
  },
  {
    id: "M190",
    desc: "PRD §6.4 分类名称行的失败提示改成「请填写分类名称」（与原型 / 小程序端字典的「请输入分类名称」不一致 → PRD ↔ 原型 ↔ 实现三处各写一套）",
    file: "docs/requirements/expiry/prd.md",
    from: "| 分类名称 | 1–10 字，不可与已有重名 | 请输入分类名称 / 分类名称不能超过 10 个字 / 分类名称已存在 |",
    to:   "| 分类名称 | 1–10 字，不可与已有重名 | 请填写分类名称 / 分类名称不能超过 10 个字 / 分类名称已存在 |"
  },
  {
    id: "M191",
    desc: "提醒扫描入口 scanAll() 改回返回 Promise（页面把它当同步对象用 → scan.finals 是 undefined → .map/.length 直接崩 → 提醒中心页整页渲染不出来、首页扫描提示抛异常）",
    file: "miniprogram/utils/alerts.js",
    from: "function scanAll(){\n  const freshAlerts = scanAlerts();\n  const freshFinals = scanFinals();\n  return { alerts: freshAlerts, finals: freshFinals };\n}",
    to:   "function scanAll(){\n  return Promise.resolve().then(function(){\n    const freshAlerts = scanAlerts();\n    const freshFinals = scanFinals();\n    return { alerts: freshAlerts, finals: freshFinals };\n  });\n}"
  },
  {
    id: "M192",
    desc: "变异锚点里写死 PRD 行数（锚点与规格数字绑死 → PRD 一改、交接文档同批回填 → 锚点失配 → 闸门把「变异没打上」误报成「漏网」，看起来像有一条假绿断言，其实是变异坏了）",
    file: "tools/mutation-check.js",
    // ⚠️ **`raw: true` 必须写** —— 本条的锚点**就是源码里的字面量**（含 `__PRD_LINES__` 原文），
    //   如果也去解析，锚点会变成「当前实测的 PRD 行数」→ **打不到它要改的那一行**（锚点失配）。
    raw: true,
    // ⚠️ **本条的 `to` 刻意把「3041」用拼接拆开** ——
    //   否则 `to` 的文本里就会**出现**「PRD 行数 | 3041 |」这个形态 →
    //   自检那条「锚点不得写死 PRD 行数」的守卫会**把它自己判红**（守卫扫的是所有 from/to 行）。
    //   → 这就是「守卫的自指」：同一个坑的两种形态 —— 真事故（写死数字的锚点）与假红（守卫扫到自己）。
    // 2026-11-02 迁移：raw 锚定的字面量随 M155 的 from 同批改新路径（本条锚的就是那行源码）。
    from: "    from: \"| PRD 行数 | __PRD_LINES__ | `wc:docs/requirements/expiry/prd.md` |\",",
    to:   "    from: \"| PRD 行数 | " + "3041" + " | `wc:docs/requirements/expiry/prd.md` |\","
  },
  {
    id: "M193",
    desc: "设置页漏 require utils/format.js（onShow 里调 fmt.setNavTitle → 运行时报「fmt is not defined」→ **设置页整页渲染不出来**，且开发者工具不报错）",
    file: "miniprogram/pages/settings/index.js",
    from: "const fmt = require(\"../../utils/format.js\");\nconst i18n = require(\"../../i18n/index.js\");",
    to:   "const i18n = require(\"../../i18n/index.js\");"
  },
  {
    id: "M194",
    desc: "分类管理页漏 require utils/format.js（同 M193：onShow 抛异常 → **分类管理页整页渲染不出来**）",
    file: "miniprogram/pages/category/index.js",
    from: "const fmt = require(\"../../utils/format.js\");\nconst i18n = require(\"../../i18n/index.js\");",
    to:   "const i18n = require(\"../../i18n/index.js\");"
  },
  {
    id: "M195",
    desc: "写盘失败后**跳回上一页**（PRD §11 稳定性行：写盘失败要「停留在当前页、表单不清空、不跳回首页」）→ 用户以为没保存成功就离开了，写盘其实已经失败",
    file: "miniprogram/pages/add/index.js",
    from: "          // ⚠️ **写盘失败：提示已由 storage 内部弹出；这里不跳页、不清空表单**\n          track.track(\"add_fail\", { fail_field: \"form\" });",
    to:   "          // ⚠️ **写盘失败：提示已由 storage 内部弹出；这里不跳页、不清空表单**\n          wx.navigateBack();\n          track.track(\"add_fail\", { fail_field: \"form\" });"
  },
  {
    id: "M196",
    desc: "首页列表分片被改坏（每次一片取 1000 条 → **一次性 setData 千条**，PRD §14.4「不可一次性 setData 1000 条」+ §11「单次 ≤1024kB」）",
    file: "miniprogram/pages/home/index.js",
    from: "    const to = Math.min(from + CHUNK, this.allItems.length);",
    to:   "    const to = Math.min(from + 1000, this.allItems.length);"
  },
  {
    id: "M197",
    desc: "写盘失败后**又弹了一条 toast**（PRD DoD 19：同一保存动作只允许一条 toast）→ `wx.showToast` 是单实例，后一条**顶掉**「保存失败，请重试」→ 用户根本看不出保存失败",
    file: "miniprogram/pages/add/index.js",
    from: "          track.track(\"add_fail\", { fail_field: \"form\" });",
    // ⚠️ **文案必须走 i18n 字典**：写中文字面量会被「用户可见文案全走 i18n」那条断言**抢先**判红
    //   → 失败点就不是本条要验的「只弹一条 toast」了（变异被抓到 ≠ 证伪了目标那条）。
    //   → 用 `i18n.t("toast.saveFailed")`（重复弹同一条失败提示）—— 既是真实缺陷形态，又不引入新字面量。
    to:   "          track.track(\"add_fail\", { fail_field: \"form\" });\n          wx.showToast({ title: i18n.t(\"toast.saveFailed\"), icon: \"none\" });"
  },
  {
    id: "M198",
    desc: "首页 chip 的热区被改回 36px（PRD DoD 39 明确点名 `.chip` 分类筛选，热区 ≥44×44 = 88rpx）→ 移动端够不到筛选 chip",
    file: "miniprogram/app.wxss",
    // ⚠️ **r34 改锚点**（不改断言、不删变异）：`.chip` 的内边距本轮按 PRD §8.2 改了
    //   （`0 36rpx` → `18rpx 34rpx`）→ 旧锚点里的 `padding:0 36rpx` 失配。
    //   → 锚点跟着改成当前真实文本，**变异目标不变**（热区 88rpx → 72rpx）。
    from: "  min-height:44px; padding:18rpx 34rpx; margin:0 20rpx 20rpx 0;",
    to:   "  min-height:36px; padding:18rpx 34rpx; margin:0 20rpx 20rpx 0;"
  },
  {
    id: "M199",
    desc: "基础库被下调到 2.20.0（PRD §11 兼容行：**≥ 2.32.3** —— `wx.requirePrivacyAuthorize` / `wx.onNeedPrivacyAuthorization` 自 2.32.3 起提供）→ 隐私授权兜底拿不到，导出功能不可用",
    file: "project.config.json",
    from: "\"libVersion\": \"3.7.0\",",
    to:   "\"libVersion\": \"2.20.0\","
  },
  {
    id: "M200",
    desc: "辅助文字色被调浅（PRD §8.1：正文对比度 ≥ 4.5:1；--text-sub 在白底上实测 5.83:1）→ 调浅后跌破阈值，且与 PRD §8.1 表里的实测值对不上",
    file: "miniprogram/app.wxss",
    from: "--text-sub:#6a635a;",
    to:   "--text-sub:#A8B0AC;"
  },
  {
    id: "M201",
    desc: ".gitignore 不再排除 `miniprogram_npm/`（PRD §14.5：它是开发者工具「构建 npm」的产物，**不是源码**）→ 构建产物会被提交进仓库",
    file: ".gitignore",
    from: "miniprogram_npm/\nnode_modules/",
    to:   "node_modules/"
  },
  {
    id: "M202",
    // ⚠️ **r30 改锚点**：白名单表 r30 起住在**共享层 `core.js`**（两端逐字节一致）→
    //   原锚点（`miniprogram/utils/track.js` 里的字面量表）**已不存在** → 闸门报「锚点失配」。
    //   ⚠️ **必须打在「源头」（`prototype/core.js`）** —— 打在小程序端副本上会被第四闸的
    //     「两端逐字节副本」那条**先**抓走（它在第 289 行，早于 §12 对账）→ **归属被抢占**。
    desc: "埋点白名单被放宽：`add_success` 竟允许上报物品**名称**（PRD §12 / 不变量 7：物品名 / 备注 / 日期 / 语音文本一律不得上报）",
    file: "prototype/core.js",
    from: "  add_success:       [\"category\", \"has_open_date\", \"has_direct_expiry\", \"shelf_unit\", \"is_expiring\", \"editing\"],",
    to:   "  add_success:       [\"category\", \"name\", \"has_open_date\", \"has_direct_expiry\", \"shelf_unit\", \"is_expiring\", \"editing\"],   // 变异：物品名进了白名单"
  },
  {
    id: "M203",
    // ⚠️ **r30 改锚点**：同 M202 —— 白名单表已搬进共享层 `core.js`，旧锚点不存在了。
    desc: "埋点白名单多登记了 PRD §12 没有的字段（`add_success.note_len`）—— 白名单**不得比规格多**（多出来的字段 = 有人在没被批准的情况下放行了一条上报通道）",
    file: "prototype/core.js",
    from: "  add_success:       [\"category\", \"has_open_date\", \"has_direct_expiry\", \"shelf_unit\", \"is_expiring\", \"editing\"],",
    to:   "  add_success:       [\"category\", \"note_len\", \"has_open_date\", \"has_direct_expiry\", \"shelf_unit\", \"is_expiring\", \"editing\"],   // 变异：备注长度进了白名单"
  },
  {
    id: "M204",
    desc: "埋点的**枚举闭集失效**（闭集外的值不再被丢弃）→ 分类名 / 任意字符串可能被塞进 `filter_value` / `bucket` 这类枚举字段 → 上报口径被污染（PRD §12）",
    file: "miniprogram/utils/track.js",
    from: "      if (ENUMS[enumKey].indexOf(v) < 0) continue;",
    to:   "      if (false) continue;"
  },
  {
    id: "M205",
    desc: "布尔不再转字符型（`true` → 真 boolean 进 payload）→ 后台属性类型只有「字符 / 整数」，真 boolean 会被拒收或静默丢字段（PRD §12 / DoD 35）",
    file: "miniprogram/utils/track.js",
    from: "    if (typeof v === \"boolean\"){ payload[key] = v ? \"true\" : \"false\"; continue; }",
    to:   "    if (typeof v === \"boolean\"){ payload[key] = v; continue; }"
  },
  {
    id: "M206",
    desc: "null 不再被丢弃（`null` 被 `String()` 成字符串 \"null\" 上报出去）→ 后台会收到一条本不该存在的脏属性（PRD §12 / DoD 35：字段无值时不上报该字段）",
    file: "miniprogram/utils/track.js",
    from: "    if (v === null || v === undefined) continue;        // ⚠️ 禁止上报 null → 不报该字段",
    to:   "    if (false) continue;        // ⚠️ 禁止上报 null → 不报该字段"
  },
  {
    id: "M207",
    desc: "「使用数据」开关失效（关掉后仍然出网）→ 用户明确拒绝后业务数据仍在上报 = **隐私承诺作废**（DoD 36 / 不变量 5：唯一出网是埋点计数且**可随时关闭**）",
    file: "miniprogram/utils/track.js",
    from: "  if (!o.force && db && db.analytics === false) return false;",
    to:   "  if (false) return false;"
  },
  {
    id: "M208",
    desc: "`analytics_toggle` 的 force 旁路被删（关掉埋点后**这一条也不发了**）→ 后台无从知道该设备已退出 → 北极星把它判成「没回来」（DoD 36 / DoD 53）",
    file: "miniprogram/utils/track.js",
    from: "  if (!o.force && db && db.analytics === false) return false;",
    to:   "  if (db && db.analytics === false) return false;"
  },
  {
    id: "M209",
    desc: "`analytics_toggle` 带了 `item_count`（omitItemCount 失效）→ 「关闭后不再上报台账件数」这句对外承诺是**假的**（DoD 51）",
    file: "miniprogram/utils/track.js",
    from: "  if (o.omitItemCount) delete payload.item_count;",
    to:   "  if (false) delete payload.item_count;"
  },
  {
    id: "M210",
    desc: "`device_id` 未就绪时仍然上报（永远不旁路的那道门失效）→ 一堆未就绪的设备会被后台聚合成同一台 = **北极星分母被污染**（DoD 62）",
    file: "miniprogram/utils/track.js",
    from: "  if (!devId) return false;",
    to:   "  if (false) return false;"
  },
  {
    id: "M211",
    // ⚠️ **r30 改锚点**：同 M202 —— 白名单表已搬进共享层 `core.js`，旧锚点不存在了。
    // ⚠️ **r30 实测：这条会同时点亮两条断言**（如实记录，不掩饰）：
    //   ① 「直填到期日的表单路径…埋点带 has_direct_expiry【DoD 92】」—— **先**红（运行时层：原型确实没带这个字段了）；
    //   ② 「PRD §12 与**共享层 core.js 的 TRACK_ALLOWED** 必须**双向**一致【DoD 102】」—— 也红（规格层：§12 声明了、实现没了）。
    //   → **为什么不去抢归属**：① 正是「DoD 92 的埋点断言」**唯一**的变异覆盖
    //     （去掉它 → 那条断言就成了没人打过的断言 = 潜在假绿）。
    //   → 「§12 对账的『**不少**』那一侧」另有**专属**变异（M331）→ 那一侧不靠本条背书。
    desc: "埋点白名单**漏掉**了 PRD §12 已登记的字段（`add_success.has_direct_expiry`）→ 这条 v1.0 指标（§6.1.6 直填到期日通道采用率）**永远上报不出来** = 规格里那半边是**假承诺**（DoD 35「不多不少」的「不少」那一侧）",
    file: "prototype/core.js",
    from: "  add_success:       [\"category\", \"has_open_date\", \"has_direct_expiry\", \"shelf_unit\", \"is_expiring\", \"editing\"],",
    to:   "  add_success:       [\"category\", \"has_open_date\", \"shelf_unit\", \"is_expiring\", \"editing\"],   // 变异：漏掉 has_direct_expiry"
  },
  {
    id: "M212",
    desc: "`home_view` 被挪到**加载态**上报（从 ready 回调里提到 onShow 的同步路径）→ 北极星被一批假 0 污染（DoD 47 / 不变量 9：`home_view` 只在数据就绪并完成首次渲染后上报一次）",
    file: "miniprogram/pages/home/index.js",
    from: "    app.globalData.ready.then(() => {\n      // ⚠️ **打开时全量扫描**（§5.6）：置位提醒去重位 + 终局提示。",
    to:   "    track.track(\"home_view\", { filter: this.catFilter, expired: 0, expiring: 0, normal: 0 });\n    app.globalData.ready.then(() => {\n      // ⚠️ **打开时全量扫描**（§5.6）：置位提醒去重位 + 终局提示。"
  },
  {
    id: "M213",
    desc: "提醒中心空态的「已关闭到期提醒」分叉被删（`!db.notify` 判断失效）→ 用户关了提醒却看到「都在保质期内，安心」= **口径骗人**（DoD 18③ / DoD 44）",
    file: "miniprogram/pages/alert/index.js",
    from: "      if (!db.notify){\n        emptyKind = \"notifyOff\";",
    to:   "      if (false){\n        emptyKind = \"notifyOff\";"
  },
  {
    id: "M214",
    desc: "app.json 里重新出现 tabBar 且把添加页塞进去 → 添加页会渲染 TabBar → 误触中央「+」会再 `navigateTo` 一次（**已填表单丢失**，DoD 29 · AS-1 方案 A）",
    file: "miniprogram/app.json",
    from: "  \"pages\": [",
    to:   "  \"tabBar\": { \"custom\": true, \"list\": [ { \"pagePath\": \"pages/add/index\", \"text\": \"add\" }, { \"pagePath\": \"pages/home/index\", \"text\": \"home\" } ] },\n  \"pages\": ["
  },
  {
    id: "M215",
    desc: "提醒扫描**一次发多条**（push 被挪进档位循环）→ 剩 1 天的物品一次弹 4 条提醒 = **提醒轰炸**（§5.6：一次扫描只发一条，取最紧迫档位）",
    file: "miniprogram/utils/alerts.js",
    from: "      fire = true;                             // 到达了从未记录过的档位\n    }\n    if (fire && !silenced && db.notify) freshOut.push(d);  // 其余越过的档位静默置位，不补发",
    to:   "      fire = true;                             // 到达了从未记录过的档位\n      if (!silenced && db.notify) freshOut.push(d);\n    }\n    if (fire && !silenced && db.notify) freshOut.push(d);  // 其余越过的档位静默置位，不补发"
  },
  {
    id: "M216",
    desc: "提醒总开关关闭时**不再记录 `alerted`** → 重新开启后会**补发**历史提醒（DoD 13：关闭时照常记录，重开不补发）",
    file: "miniprogram/utils/alerts.js",
    from: "      it.alerted = core.addBit(it.alerted, ch);",
    to:   "      if (db.notify) it.alerted = core.addBit(it.alerted, ch);"
  },
  {
    id: "M217",
    desc: "终局提示**不写 `handledAt`**（没归档）→ 下次打开**又提示一遍**（DoD 16：终局提示恰好出现 1 次）",
    file: "miniprogram/utils/alerts.js",
    from: "    it.handledAt = Date.now();",
    to:   "    it.handledAt = 0;"
  },
  {
    id: "M218",
    desc: "「清空全部数据」把**默认分类也清掉** → 用户清一次数据就得把分类重建一遍（DoD 23：items 归零、默认分类保留）",
    file: "miniprogram/utils/storage.js",
    // D-221：finishCleared 在清空提交后发布默认分类。
    // 带上后续空集合以区分迁移或损坏恢复时的初始化。
    // 只改变分类；items、weights 和 ledgerEntries 仍按原样清空。
    from: "    categories: core.DEFAULTS.categories.map(function(c){ return Object.assign({}, c); }),\n    items: [], weights: [], weightSettings: weight.normSettings(null), ledgerEntries: []",
    to:   "    categories: [],\n    items: [], weights: [], weightSettings: weight.normSettings(null), ledgerEntries: []"
  },
  {
    id: "M219",
    desc: "总览的快捷「记物品」改指模块首页（→ 点快捷先进入列表而不是新增表单 · F9.7「一次点击直接到新增表单」）",
    file: "miniprogram/pages/overview/index.js",
    from: "  add: \"/pages/add/index\",",
    to:   "  add: \"/pages/home/index\","
  },
  {
    id: "M220",
    desc: "总览的「查看物品」按钮改指到一个不存在的路由（→ 点下去进不去 · F9.4「查看物品」必须进 P1 的完整未处理列表）",
    file: "miniprogram/pages/overview/index.js",
    from: "  items: \"/pages/home/index\",",
    to:   "  items: \"/pages/nope/index\","
  },
  {
    id: "M221",
    desc: "回访引导条**关不掉**（显示条件里少了 `getFavHintOff()`）→ 用户点过 × 之后每次冷启动都被横幅打扰（DoD 93②）",
    file: "miniprogram/pages/home/index.js",
    from: "      showFav: storage.getEverAdded() >= 1 && !storage.getFavHintOff(),",
    to:   "      showFav: storage.getEverAdded() >= 1,"
  },
  {
    id: "M222",
    desc: "导出行**不再说明「暂不支持导回」** → 用户以为导出的文件能导回来，删了数据才发现找不回（DoD 61①）",
    file: "miniprogram/i18n/index.js",
    from: "目前只能导出，暂不支持导回本应用（v1.1 计划支持）",
    to:   "目前只能导出"
  },
  {
    id: "M223",
    desc: "删除物品的确认框**不再说明「无法从导出的文件找回」** → 删除是单向门这件事没告诉用户（DoD 61③）",
    file: "miniprogram/i18n/index.js",
    from: "    confirmDeleteBody: \"删除后不可恢复，也暂时无法从导出的文件找回（v1.0 不支持导入）。确定要删除吗？\",",
    to:   "    confirmDeleteBody: \"删除后不可恢复，确定要删除吗？\","
  },
  {
    id: "M224",
    desc: "清空确认框**改用行内提示**（`clearHint`）顶替 `confirmClearBody` → 弹给用户的是「清除缓存不会删数据」那一句，**「单向门」的告知根本没弹出来**（DoD 61③）",
    file: "miniprogram/pages/settings/index.js",
    from: "      content: i18n.ns(\"common\").confirmClearBody,",
    to:   "      content: L.clearHint,"
  },
  {
    id: "M225",
    desc: "保质期上限从 9999 放宽到 99999 → 保质期填「10000」**不再被拦**（PRD DoD 7 / §6.4：1–9999 的整数）",
    file: "miniprogram/pages/add/index.js",
    from: "      if (!Number.isInteger(n)) err.shelf = L.errShelfInt;\n      else if (n <= 0) err.shelf = L.errShelfRangeLow;\n      else if (n > 9999) err.shelf = L.errShelfRange;",
    to:   "      if (!Number.isInteger(n)) err.shelf = L.errShelfInt;\n      else if (n <= 0) err.shelf = L.errShelfRangeLow;\n      else if (n > 99999) err.shelf = L.errShelfRange;"
  },
  {
    id: "M226",
    // ⚠️ **CR-003 换靶（诚实说明，同 M227 的 r29 先例）**：原靶是「直填**落盘不再归一化**」——
    //   但 CR-003 起三组日期在校验层就走共享严格判读，脏值「2026-02-30」**到不了落盘层**
    //   （minicheck ⑪ 的注释已写明这条路径「不存在了」）→ 原靶成了**死变异**：改它没有可观测后果。
    //   → 换到**新规则里可达且有后果**的点：校验层的「直填非法日历日 → 该日期不存在」。
    //   ⚠️ 「脏值不得入库」这个不变量**没有丢**：minicheck ⑪' 驱动真实保存路径断言「直填脏值必须在校验层被拦」。
    desc: "直填到期日**校验层不再拦非法日历日** → 脏值「2026-02-30」经保存入口入库（CR-003 / §6.4「日期输入合法性」：闰 2/29 可过、2/30 必拒）",
    file: "miniprogram/pages/add/index.js",
    from: "    if (f.directExpiry && !core.validDirectExpiry(f.directExpiry)) err.direct = L.errDirectInvalid;",
    to:   "    if (false && f.directExpiry && !core.validDirectExpiry(f.directExpiry)) err.direct = L.errDirectInvalid;   // 变异：不拦非法日历日"
  },
  {
    id: "M227",
    desc: "小程序端把「0 / 负数」退回「需为整数」→ 用户填了 0 却被告知「要整数」（§6.4 的「1–9999 的整数」区间提示失效）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **r29 换靶（诚实说明）**：原靶是「开封后期限**落盘不再归一化**」，
    //   但 r29 把「0 / 负数」**前移到了校验层**（§6.4 的 1–9999 区间 + DoD 7「均被拦截」）→
    //   用户自己填的 0 **根本到不了落盘层**（minicheck ⑪ 的注释已写明这条路径「不存在了」）→
    //   → 原靶成了**死变异**：改它没有任何可观测后果 → 闸门报「漏网」（r29 实测）。
    //   → 换到**新规格里可达且有后果**的点：校验层的「0 / 负数 → 区间提示」。
    //   ⚠️ 「落盘归一化」这个不变量**没有丢**：唯一能穿过校验的脏值路径是**直填到期日**
    //     （v1.0 直填不做校验，§6.4 明写）→ 由 **M226** 守着。
    // ⚠️ **归属核对**：谁会先抓到它？——minicheck 的「开封后期限填 0 → 区间提示」那条（校验层）。
    //   selfcheck 守的是 H5 原型，本变异打在 `miniprogram/**` → selfcheck 不会红。
    from: "      else if (n <= 0) err.open = L.errOpenRangeLow;",
    to:   "      else if (n <= 0) err.open = L.errOpenInt;"
  },
  {
    id: "M228",
    desc: "「已填写保质期，请同时选择生产日期」**改挂保质期行** → 提示出现在错误的行下（原型挂在**生产日期行** err.prod）",
    file: "miniprogram/pages/add/index.js",
    from: "    else if (!f.prod && shelfHasVal) err.prod = L.errShelfHalf2;",
    to:   "    else if (!f.prod && shelfHasVal) err.shelf = L.errShelfHalf2;"
  },
  {
    id: "M229",
    desc: "生产组的 else-if 链**拆成独立 if** → 「生产日期为未来」与半组提示**同时报两条**（原型同一组只报一条，未来日期优先）",
    file: "miniprogram/pages/add/index.js",
    from: "    if (f.prod && !core.validDirectExpiry(f.prod)) err.prod = L.errProdInvalid;\n    else if (f.prod && f.prod > todayISO) err.prod = L.errProdFuture;\n    else if (f.prod && !shelfHasVal) err.shelf = L.errShelfHalf;\n    else if (!f.prod && shelfHasVal) err.prod = L.errShelfHalf2;",
    to:   "    if (f.prod && !core.validDirectExpiry(f.prod)) err.prod = L.errProdInvalid;\n    if (f.prod && f.prod > todayISO) err.prod = L.errProdFuture;\n    if (f.prod && !shelfHasVal) err.shelf = L.errShelfHalf;\n    if (!f.prod && shelfHasVal) err.prod = L.errShelfHalf2;"
  },
  {
    id: "M230",
    desc: "开封组的判定**被生产组的错误压制** → 两组都错时只报第一条（原型两组**各自独立**，两条都报）",
    file: "miniprogram/pages/add/index.js",
    from: "    if (f.openDate && !core.validDirectExpiry(f.openDate)) err.open = L.errOpenInvalid;\n    else if (f.openDate && f.openDate > todayISO) err.open = L.errOpenFuture;\n    else if (f.openDate && !openHasVal) err.open = L.errOpenHalf;\n    else if (!f.openDate && openHasVal) err.open = L.errOpenHalf2;",
    to:   "    if (!err.shelf && !err.prod && f.openDate && !core.validDirectExpiry(f.openDate)) err.open = L.errOpenInvalid;\n    else if (!err.shelf && !err.prod && f.openDate && f.openDate > todayISO) err.open = L.errOpenFuture;\n    else if (!err.shelf && !err.prod && f.openDate && !openHasVal) err.open = L.errOpenHalf;\n    else if (!err.shelf && !err.prod && !f.openDate && openHasVal) err.open = L.errOpenHalf2;"
  },
  {
    id: "M231",
    desc: "「删光了」的空态标题**带上件数** → 用户看到「你删掉 N 件物品了」（DoD 55②：删光了的空态**不带件数**）",
    file: "miniprogram/i18n/index.js",
    from: "    emptyDeletedTitle: \"你删掉物品了\",",
    to:   "    emptyDeletedTitle: \"你删掉 {n} 件物品了\","
  },
  {
    id: "M232",
    desc: "「完成并返回首页」出口**不再受连续录入模式控制** → 模式关着时仍显示一个「唯一的离开路径」按钮（§3.1 / DoD 41）",
    file: "miniprogram/pages/add/index.wxml",
    from: "    <view class=\"btn-ghost finish\" wx:if=\"{{!editing && continuousMode}}\" bindtap=\"onFinish\">{{L.finishBtn}}</view>",
    to:   "    <view class=\"btn-ghost finish\" wx:if=\"{{!editing}}\" bindtap=\"onFinish\">{{L.finishBtn}}</view>"
  },
  {
    id: "M233",
    desc: "连续录入保存后**不清空表单**（名称被留着）→ 下一件物品会沿用上一件的名字（§3.1：名称是「这一件」的属性，必须清空）",
    file: "miniprogram/pages/add/index.js",
    from: "          const nf = Object.assign({}, core.blankForm());\n          nf.cat = item.cat;",
    to:   "          const nf = Object.assign({}, core.blankForm());\n          nf.name = item.name;\n          nf.cat = item.cat;"
  },
  {
    id: "M234",
    desc: "保质期建议**退化成取全局最近一次** → 在别的分类下也会拿到不相干的建议（DoD 49 / §3.1：建议必须按分类取）",
    file: "miniprogram/pages/add/index.js",
    from: "    const s = core.lastShelfOf(catId);",
    to:   "    const s = core.lastShelfOf(catId) || (function(){ const m = core.getDB().lastShelfByCat || {}; const k = Object.keys(m)[0]; if (!k) return null; return { v: Number(m[k].v), u: m[k].u || \"m\", name: m[k].name || \"\", at: m[k].at || 0 }; })();"
  },
  {
    id: "M235",
    desc: "保质期建议**绕过共享层的 30 天上限**（页面自己查 lastShelfByCat、不走 `core.lastShelfOf`）→ 一个月前录的东西还会被拿来当建议（§5.2 F2.5：超过 30 天不再展示）",
    // ⚠️ **打在页面侧、不能打在 `miniprogram/utils/core.js`**：
    //   小程序的 core.js 是原型 core.js 的**逐字节副本** → 改它会先被「逐字节副本」那条断言抓住，
    //   证明不了「行为断言」本身能咬（实测踩过：首个失败断言是副本断言，不是本条规则）。
    //   → 打在页面侧 = 真实的「页面绕过共享守卫」这一类缺陷。
    file: "miniprogram/pages/add/index.js",
    from: "    const s = core.lastShelfOf(catId);",
    to:   "    const s = (function(){ const m = core.getDB().lastShelfByCat || {}; const e = m[catId]; if (!e) return null; return { v: Number(e.v), u: e.u || \"m\", name: e.name || \"\", at: e.at || 0 }; })();"
  },
  {
    id: "M236",
    desc: "共享 L1 层的「建议 30 天上限」被去掉 → 原型侧「超过 30 天不再展示」那条断言的**可证伪性**（DoD 49 / §5.2 F2.5）",
    // ⚠️ 打在**源头**（`prototype/core.js`）：小程序的 core.js 是它的逐字节副本 → 改副本会被
    //   「逐字节副本」断言先抓住；打源头才能证明**原型侧**那条 30 天断言真的会红（此前无任何变异覆盖它）。
    file: "prototype/core.js",
    from: "  if (m[catId].at && (Date.now() - m[catId].at) > SUGGEST_MAX_AGE) return null;   // 过期不展示",
    to:   "  // 过期不展示（变异：去掉 30 天上限）"
  },
  {
    id: "M237",
    desc: "首页**不渲染**「其中 N 件按开封后期限计算」→ 用户看不到这个统计口径说明（DoD 85 / §16.2 #18）",
    file: "miniprogram/pages/home/index.wxml",
    from: "    <view class=\"statnote\" wx:if=\"{{openNote}}\">{{openNote}}</view>",
    to:   "    <!-- 变异：删掉「其中 N 件按开封后期限计算」 -->"
  },
  {
    id: "M238",
    desc: "「其中 N 件」的 N **不按分类筛选** → 切到别的分类还报着全局的数（DoD 85④：口径与三张统计卡一致）",
    file: "miniprogram/pages/home/index.js",
    from: "      return !it.handledAt && (this.catFilter === \"all\" || it.cat === this.catFilter) && it.openBased;",
    to:   "      return !it.handledAt && it.openBased;   // 变异：不按分类筛选"
  },
  {
    id: "M239",
    desc: "「其中 N 件」的 N **写死成 1** → 件数不对时这行字就在骗人（DoD 85②：N 必须等于列表里「开封后倒计时」的卡片数）",
    file: "miniprogram/pages/home/index.js",
    from: "      openNote: openBasedCount ? i18n.fmt(L.statNoteOpen, { n: openBasedCount }) : \"\",",
    to:   "      openNote: openBasedCount ? i18n.fmt(L.statNoteOpen, { n: 1 }) : \"\",   // 变异：N 写死"
  },
  {
    id: "M240",
    desc: "详情页**不渲染**过期副标题 → 用户看不到「已过期 N 天」（DoD 25② / §5.3 中心文案）",
    file: "miniprogram/pages/detail/index.wxml",
    from: "          <view class=\"ring-sub\">{{sub}}</view>",
    to:   "          <!-- 变异：删掉副标题 -->"
  },
  {
    id: "M241",
    desc: "副标题过期文案改成「过期 N 天」→ 出现**第四种措辞**（DoD 25：三处措辞必须一致）",
    file: "miniprogram/i18n/index.js",
    from: "    subExpired: \"已过期 {n} 天\",",
    to:   "    subExpired: \"过期 {n} 天\",   // 变异：少一个「已」"
  },
  {
    id: "M242",
    desc: "副标题今天到期文案改成「今日到期」→ 出现**第四种措辞**（DoD 25 / §5.3）",
    file: "miniprogram/i18n/index.js",
    from: "    subToday: \"今天到期\",",
    to:   "    subToday: \"今日到期\",   // 变异：改字"
  },
  {
    id: "M243",
    desc: "副标题**丢掉空格**（「N天」≠「N 天」）→ 出现**第四种措辞**（DoD 25：措辞逐字；原型 fmtRemain 带空格）",
    file: "miniprogram/i18n/index.js",
    from: "    subDays: \"{n} 天\",",
    to:   "    subDays: \"{n}天\",   // 变异：少一个空格"
  },
  {
    id: "M244",
    desc: "详情页**大数字单位**不再取 remainParts → 过期时显示「3天」而不是「3天前」（DoD 25③：大数字 = 3天前）",
    file: "miniprogram/pages/detail/index.js",
    from: "      unit: dp.unit,",
    to:   "      unit: U.day,   // 变异：大数字单位不再取 remainParts"
  },
  {
    id: "M245",
    desc: "副标题对 ≥365 天**不拆年** → 与原型 L1 `fmtRemain` 不等价（DoD 25：措辞逐字一致）",
    file: "miniprogram/utils/format.js",
    from: "    return r ? i18n.fmt(u.subYears, { y: y, d: r }) : i18n.fmt(u.subYearsOnly, { y: y });",
    to:   "    return i18n.fmt(u.subDays, { n: d });   // 变异：不拆年"
  },
  {
    id: "M246",
    desc: "副标题模板键打错（`u.subExpired` → `u.subExpiredX`）→ **按作用域绑定命名空间**那条断言必须抓到（否则 unit 命名空间里的键谁都不管）",
    file: "miniprogram/utils/format.js",
    from: "  if (d < 0) return i18n.fmt(u.subExpired, { n: Math.abs(d) });",
    to:   "  if (d < 0) return i18n.fmt(u.subExpiredX, { n: Math.abs(d) });   // 变异：键名打错"
  },
  {
    id: "M247",
    desc: "环形进度**画成满环**（弧长不再按 pct）→ 数据对但**画出来是错的**（§5.3 / DoD 40 环形语义）",
    file: "miniprogram/pages/detail/index.js",
    from: "      ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * pct);",
    to:   "      ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2);   // 变异：画成满环"
  },
  {
    id: "M248",
    desc: "环形**颜色**不按状态分 → 已过期物品显示绿环（用户看不出过期；§5.3：靠**环形色（红）**区分）",
    file: "miniprogram/pages/detail/index.js",
    from: "    if (it.status === \"expired\") color = \"#a5463d\";",
    to:   "    if (it.status === \"expiring\") color = \"#a5463d\";   // 变异：颜色不按状态分"
  },
  {
    id: "M249",
    desc: "环形 pct **不 clamp** → 剩余 1000 天时环形超过满环（§5.3：pct = clamp(…, 0, 1)）",
    file: "miniprogram/pages/detail/index.js",
    from: "    const pct = Math.max(0, Math.min(1, days / 365));",
    to:   "    const pct = days / 365;   // 变异：不 clamp"
  },
  {
    id: "M250",
    desc: "canvas **硬编码画成绿色** → `ringColor` 只是个没人看的字段（颜色必须真的用到画布上）",
    file: "miniprogram/pages/detail/index.js",
    from: "      ctx.strokeStyle = color;",
    to:   "      ctx.strokeStyle = \"#2E6B4E\";   // 变异：硬编码颜色"
  },
  {
    id: "M251",
    desc: "统计卡「已到期」**不跟随分类筛选** → 切到别的分类还报着全局的数（DoD 1②：随分类筛选联动）",
    file: "miniprogram/pages/home/index.js",
    from: "      mkStat(\"expired\", L.statExpired, core.statCount(this.catFilter, \"expired\")),",
    to:   "      mkStat(\"expired\", L.statExpired, core.statCount(\"all\", \"expired\")),   // 变异：不跟随分类筛选"
  },
  {
    id: "M252",
    desc: "统计卡渲染处**数字 +1** → 卡片数字与列表内容不一致（DoD 1①；原型 M1 同款）",
    file: "miniprogram/pages/home/index.js",
    from: "      mkStat(\"expiring\", L.statExpiring, core.statCount(this.catFilter, \"expiring\")),",
    to:   "      mkStat(\"expiring\", L.statExpiring, core.statCount(this.catFilter, \"expiring\") + 1),   // 变异：+1"
  },
  {
    id: "M253",
    desc: "统计卡「时间充足」**算错状态**（取 expiring 的数）→ 三张卡与列表口径对不上（DoD 1①）",
    file: "miniprogram/pages/home/index.js",
    from: "      mkStat(\"normal\", L.statNormal, core.statCount(this.catFilter, \"normal\"))",
    to:   "      mkStat(\"normal\", L.statNormal, core.statCount(this.catFilter, \"expiring\"))   // 变异：算错状态"
  },
  {
    id: "M254",
    desc: "载入示例数据改成**覆盖**（不追加）→ 用户自己录入的物品**当场全没了**（DoD 26：绝不覆盖用户数据）",
    file: "miniprogram/pages/settings/index.js",
    from: "          db.items = added.concat(db.items);",
    to:   "          db.items = added;   // 变异：覆盖而非追加"
  },
  {
    id: "M255",
    desc: "移除示例数据**连用户的一起删** → 用户数据丢失（DoD 26：只删示例物品）",
    file: "miniprogram/pages/settings/index.js",
    from: "          db.items = db.items.filter(function(x){ return x.demo !== true; });",
    to:   "          db.items = db.items.filter(function(x){ return false; });   // 变异：连用户的一起删"
  },
  {
    id: "M256",
    desc: "新增示例件**不打 `demo` 标记** → 移除示例删不掉、且示例件被当成用户自己的物品（DoD 26）",
    file: "miniprogram/pages/settings/index.js",
    from: "        const added = core.buildSeed().map(function(it){ return Object.assign({}, it, { demo: true }); });",
    to:   "        const added = core.buildSeed().map(function(it){ return Object.assign({}, it); });   // 变异：不打 demo 标记"
  },
  {
    id: "M257",
    desc: "「先别提醒」**不写 ackAt** → 角标与提醒中心都不减（DoD 14 / 17：物品级临时抑制）",
    file: "miniprogram/pages/alert/index.js",
    from: "      d.items = d.items.map(function(x){ return x.id === id ? Object.assign({}, x, { ackAt: Date.now() }) : x; });",
    to:   "      d.items = d.items.map(function(x){ return x.id === id ? Object.assign({}, x, { ackAt: null }) : x; });   // 变异：不写 ackAt"
  },
  {
    id: "M258",
    desc: "提醒中心「已停止提醒」分区**收不到被抑制的件** → 用户抑制完就找不到它了（DoD 14）",
    file: "miniprogram/pages/alert/index.js",
    from: "    const muted = all.filter(function(it){ return !!it.ackAt && !it.handledAt; }).map(function(it){",
    to:   "    const muted = all.filter(function(it){ return false; }).map(function(it){   // 变异：分区为空"
  },
  {
    id: "M259",
    desc: "「恢复提醒」**不清 ackAt** → 撤销失效，物品永久静音（DoD 15：可撤销）",
    file: "miniprogram/pages/alert/index.js",
    from: "      d.items = d.items.map(function(x){ return x.id === id ? Object.assign({}, x, { ackAt: null }) : x; });",
    to:   "      d.items = d.items.map(function(x){ return x.id === id ? Object.assign({}, x, { ackAt: Date.now() }) : x; });   // 变异：不清 ackAt"
  },
  {
    id: "M260",
    desc: "分类删除守卫**条件反了** → 默认分类/有物品的分类都能被删（DoD 8）",
    file: "miniprogram/pages/category/index.js",
    from: "    if (!chk.ok){",
    to:   "    if (chk.ok){   // 变异：守卫条件反了"
  },
  {
    id: "M261",
    desc: "分类删除 toast 的**件数写死成 1** → 「该分类下还有 N 件」的 N 不准（DoD 8②）",
    file: "miniprogram/pages/category/index.js",
    from: "      const msg = n > 0 ? i18n.fmt(L.hasItems, { n: n }) : L.defCannotDelete;",
    to:   "      const msg = n > 0 ? i18n.fmt(L.hasItems, { n: 1 }) : L.defCannotDelete;   // 变异：件数写死"
  },
  {
    id: "M262",
    desc: "切换录入方式时**清空生产组** → 用户填好的生产日期与保质期被抹掉（DoD 6）",
    file: "miniprogram/pages/add/index.js",
    from: "    this.setData({ mode: m, \"form.mode\": m });",
    to:   "    this.setData({ mode: m, \"form.prod\": \"\", \"form.shelfVal\": \"\", \"form.shelfUnit\": \"m\" });   // 变异：清空生产组"
  },
  {
    id: "M263",
    desc: "埋点 `item_count` **不剔除示例件** → 北极星口径把 45 件示例算成用户的物品（DoD 42 / §1.5）",
    file: "miniprogram/utils/track.js",
    from: "    item_count: db.items.filter(function(x){ return x.demo !== true; }).length",
    to:   "    item_count: db.items.filter(function(x){ return true; }).length   // 变异：不剔除 demo"
  },
  {
    id: "M264",
    desc: "`home_view` 的**三态计数不剔除示例件** → 过期/临期计数被示例数据污染（DoD 42 / §12 四个计数均剔除 demo）",
    file: "miniprogram/pages/home/index.js",
    from: "        expired: core.statCount(this.catFilter, \"expired\", true),",
    to:   "        expired: core.statCount(this.catFilter, \"expired\"),   // 变异：不剔除 demo"
  },
  {
    id: "M265",
    desc: "终局提示**不写 `handledAt`**（写成 0 → falsy）→ 归档失效，终局提示会**反复弹**（DoD 37：恰好一次）",
    file: "miniprogram/utils/alerts.js",
    from: "    it.handledAt = Date.now();",
    to:   "    it.handledAt = 0;   // 变异：不归档（0 是 falsy → 当成未处理）"
  },
  {
    id: "M266",
    desc: "首页**默认显示已处理物品** → 归档件混在待处理列表里（§5.6：默认折叠「已处理」）",
    file: "miniprogram/pages/home/index.js",
    from: "    const visible = this.showHandled ? shown : shown.filter(function(it){ return !it.handledAt; });",
    to:   "    const visible = shown;   // 变异：默认不折叠已处理"
  },
  {
    id: "M267",
    desc: "语音入口**不展示示例浮层** → 用户没看到示例句就开始录（DoD 73：入口只能到示例浮层）",
    file: "miniprogram/pages/add/index.js",
    from: "    this.setData({ voiceSheet: true });",
    to:   "    this.setData({ voiceSheet: false });   // 变异：不展示示例"
  },
  {
    id: "M268",
    desc: "语音回填**先清空整个表单** → 用户手填的内容被语音抹掉（DoD 74：只填空字段、不覆盖已手填内容）",
    file: "miniprogram/pages/add/index.js",
    from: "    const settle = function(parsed){\n      if (!self.isRecogCurrent(st)) return;\n      const before = self.data.form;\n      const form = Object.assign({}, before);\n      const filled = core.applyVoiceToForm(form, parsed);\n      // ⚠️ **五类判定**（r36）：`no_field`（抽到了但表单已有）与 `not_extracted`（一个都没抽到）**必须分开**",
    to:   "    const settle = function(parsed){\n      if (!self.isRecogCurrent(st)) return;\n      const before = self.data.form;\n      const form = core.blankForm();   // 变异：清空手填内容\n      const filled = core.applyVoiceToForm(form, parsed);\n      // ⚠️ **五类判定**（r36）：`no_field`（抽到了但表单已有）与 `not_extracted`（一个都没抽到）**必须分开**"
  },
  {
    id: "M269",
    desc: "组合期限**不置 compound 标记** → 浮层不说「组合期限」，用户不知道为何留空（DoD 84）",
    file: "miniprogram/pages/add/index.js",
    from: "        voiceResult: { kind: result, n: filled.length, compound: !!(parsed.compoundShelf || parsed.compoundOpen),\n                       text: text || \"\",\n                       rows: review.rows, groupKey: review.groupKey, groupLabel: review.groupLabel,\n                       groupChanged: review.groupChanged }",
    to:   "        voiceResult: { kind: result, n: filled.length, compound: false,\n                       text: text || \"\",\n                       rows: review.rows, groupKey: review.groupKey, groupLabel: review.groupLabel,\n                       groupChanged: review.groupChanged }   // 变异：不标组合期限"
  },
  {
    id: "M270",
    desc: "麦克风被拒时**清空表单** → 用户已填的内容被抹掉（DoD 76：不得清空已填内容、不得阻塞手填）",
    file: "miniprogram/pages/add/index.js",
    from: "        fail: function(){\n          // ⚠️ **拒绝路径**：提示 + 引导去设置，**不阻断手填**\n          wx.showModal({",
    to:   "        fail: function(){\n          self.setData({ form: core.blankForm() });   // 变异：拒绝时清空表单\n          wx.showModal({"
  },
  {
    id: "M271",
    desc: "WXML 引用了**别的命名空间**里的键（该页面的 ns 里没有）→ 渲染成空白；**只有「按页面 ns 判」那条守卫能抓到**",
    file: "miniprogram/pages/add/index.wxml",
    from: "{{L.unitYear}}",
    to:   "{{L.demoBadge}}   <!-- 变异：借用了 home/detail 的键 -->"
  },
  {
    id: "M272",
    desc: "首页列表卡**不渲染「已停止提醒」标记** → 用户看不出哪件被静音了（DoD 38）",
    file: "miniprogram/pages/home/index.wxml",
    from: "            <text class=\"tagmark\" wx:if=\"{{item.muted}}\">{{L.mutedBadge}}</text>",
    to:   "            <!-- 变异：删掉「已停止提醒」标记 -->"
  },
  {
    id: "M273",
    desc: "标记类信息改成**实线描边** → 与分类标签同形状，DoD 38 的「形状不同」等于没有",
    file: "miniprogram/app.wxss",
    from: "  display:inline-block; background:transparent; border:2rpx dashed #917d6d;",
    to:   "  display:inline-block; background:transparent; border:2rpx solid #917d6d;   // 变异：实线"
  },
  {
    id: "M274",
    desc: "静音物品的**数字不转中性色** → 用户仍看到醒目的状态色，看不出它已被静音（DoD 38）",
    // ⚠️ **`to` 里不能留中文尾注**（2026-10-23 · 批次⑳⑥ 实测）：WXML 里的 `//` **不是注释** →
    //   它是**可见文本** → 会被「用户可见文案全走 i18n 字典」那条**先抓到** → 本条的归属就错了。
    //   （WXML 注释要写成 `<!-- -->`，但那样又会被判成「文本节点里出现中文」——两条都会抢先。）
    //   → 结论：**WXML 上的变异一律不带任何中文尾注**，说明写在 `desc` 里。
    file: "miniprogram/pages/home/index.wxml",
    from: "          <view class=\"num {{item.cls}} {{item.muted ? 'muted' : ''}}\">{{item.num}}</view>",
    to:   "          <view class=\"num {{item.cls}}\">{{item.num}}</view>"
  },
  {
    id: "M275",
    desc: "单位选择器文案改成「年度」→ 与「月 / 天」不同形，用户看不懂（逐字口径）",
    file: "miniprogram/i18n/index.js",
    from: "    unitYear: \"年\",",
    to:   "    unitYear: \"年度\",   // 变异：改字"
  },
  {
    id: "M276",
    desc: "首页列表排序的**同天数并列项**改成「先录入的在前」→ 组内次序反了（DoD 86）",
    file: "miniprogram/utils/format.js",
    from: "    return (b.createdAt || 0) - (a.createdAt || 0);",
    to:   "    return (a.createdAt || 0) - (b.createdAt || 0);"
  },
  {
    id: "M277",
    desc: "日期无效的物品**不再排最后** → 混在已到期里，用户先看到「日期无效」（DoD 86）",
    file: "miniprogram/utils/format.js",
    from: "  const rank = { expired: 0, expiring: 1, normal: 2, invalid: 3 };",
    to:   "  const rank = { expired: 0, expiring: 1, normal: 2, invalid: 0 };"
  },
  {
    id: "M278",
    desc: "改阈值后**不落盘** → 首页永远按旧阈值算，用户改了没反应（DoD 9）",
    file: "miniprogram/pages/settings/index.js",
    from: "      db.threshold = n;",
    to:   "      db.threshold = db.threshold;"
  },
  {
    id: "M279",
    desc: "改阈值后**设置页不重绘** → 阈值选中态不动，用户以为没改成（DoD 9）",
    file: "miniprogram/pages/settings/index.js",
    from: "        track.track(\"threshold_change\", { from: from, to: n });\n        self.render();",
    to:   "        track.track(\"threshold_change\", { from: from, to: n });"
  },
  {
    id: "M280",
    desc: "首页 **onShow 不重算** → 改完阈值回到首页，统计卡 / 状态胶囊 / 列表全是旧的（DoD 9）",
    file: "miniprogram/pages/home/index.js",
    from: "      const scan = alerts.scanAll();\n      this.render();",
    to:   "      const scan = alerts.scanAll();"
  },
  {
    id: "M281",
    desc: "日历格类名改成 `cal-cell` → 与 WXSS 的 `.cd-cell` **脱钩** → 整块样式失效（DoD 48）",
    file: "miniprogram/utils/calendar.js",
    from: "      cls: \"cd-cell\" + (o.selectedISO === iso ? \" on\" : \"\") + (disabled ? \" disabled\" : \"\") +",
    to:   "      cls: \"cal-cell\" + (o.selectedISO === iso ? \" on\" : \"\") + (disabled ? \" disabled\" : \"\") +"
  },
  {
    id: "M282",
    desc: "WXSS 里选中态改名 `.cd-cell.sel` → JS 产的 `on` 类**没有定义** → 选中绿底失效（DoD 48）",
    file: "miniprogram/pages/add/index.wxss",
    from: ".cd-cell.on{",
    to:   ".cd-cell.sel{"
  },
  {
    id: "M283",
    desc: "日历格**不再带 `disabled`** → 未来日期不再置灰，用户能选到不能选的日期（DoD 48）",
    file: "miniprogram/utils/calendar.js",
    from: " + (disabled ? \" disabled\" : \"\") +",
    to:   " + \"\" +"
  },
  {
    id: "M284",
    desc: "总览的模块抽屉改用 `navigateBack` 进模块（→ 那是「返回上一层」，不是「进入模块」→ 点模块会退回上一个页面 = 界面说谎 · architecture.md §3.1）",
    file: "miniprogram/pages/overview/index.js",
    from: "    wx.navigateTo({ url: hit.page });",
    to:   "    wx.navigateBack({ delta: 1 });"
  },
  {
    id: "M285",
    desc: "设置页跳去**工具箱页** → 工具内部的返回跳出了工具（DoD 69①）",
    file: "miniprogram/pages/settings/index.js",
    from: "    wx.navigateTo({ url: \"/pages/category/index\" });",
    to:   "    wx.navigateTo({ url: \"/pages/tools/index\" });"
  },
  {
    id: "M286",
    desc: "首页列表**拿到排序结果后又被反转** → 页面层不再按「状态分组 + 天数升序」展示（DoD 86）",
    file: "miniprogram/pages/home/index.js",
    from: "    const shown = fmt.visibleItems(decorated, this.catFilter, this.statusFilter);",
    to:   "    const shown = fmt.visibleItems(decorated, this.catFilter, this.statusFilter).reverse();"
  },
  {
    id: "M287",
    desc: "同意按钮**去掉 `open-type=\"agreePrivacyAuthorization\"`** → 「已轻触即免注册」例外不成立，导出走不通（DoD 52②）",
    file: "miniprogram/pages/settings/index.wxml",
    from: "<button class=\"row tap export-row\" id=\"agree-btn\" open-type=\"agreePrivacyAuthorization\"",
    to:   "<button class=\"row tap export-row\" id=\"agree-btn\""
  },
  {
    id: "M288",
    desc: "同意按钮**去掉 `id=\"agree-btn\"`** → 基础库找不到同意按钮，授权不成立（DoD 52②）",
    file: "miniprogram/pages/settings/index.wxml",
    from: "<button class=\"row tap export-row\" id=\"agree-btn\" open-type=\"agreePrivacyAuthorization\"",
    to:   "<button class=\"row tap export-row\" open-type=\"agreePrivacyAuthorization\""
  },
  {
    id: "M289",
    desc: "同意按钮**去掉 `bindagreeprivacyauthorization`** → 用户的选择没人接，拒绝时静默（DoD 52②）",
    file: "miniprogram/pages/settings/index.wxml",
    from: "              bindagreeprivacyauthorization=\"onAgreePrivacy\" bindtap=\"onExport\">",
    to:   "              bindtap=\"onExport\">"
  },
  {
    id: "M290",
    desc: "导出**不经过隐私授权**直接写剪贴板 → 未获授权时 `wx.setClipboardData` fail（errno 112），导出静默失败（DoD 52①'）",
    file: "miniprogram/pages/settings/index.js",
    from: "    wx.requirePrivacyAuthorize({\n      success: function(){ self.copyExport(); },\n      fail: function(){ self.toastPrivacyRejected(); }\n    });",
    to:   "    self.copyExport();"
  },
  {
    id: "M291",
    desc: "隐私授权被拒时**静默失败**（不给任何提示）→ 用户点了导出，什么都没发生（DoD 52①'）",
    file: "miniprogram/pages/settings/index.js",
    from: "      fail: function(){ self.toastPrivacyRejected(); }",
    to:   "      fail: function(){ }"
  },
  {
    id: "M292",
    desc: "**注册了 `wx.onNeedPrivacyAuthorization`** → 那是 v1.1 方案 B；v1.0 方案 A 不注册（DoD 52①）",
    file: "miniprogram/pages/settings/index.js",
    from: "  onLoad(query){",
    to:   "  onLoad(query){\n    wx.onNeedPrivacyAuthorization(function(resolve){ resolve({ event: \"agree\" }); });"
  },
  {
    id: "M293",
    desc: "PRD **§14.5 那一格的成员数量与 §14.5.1 不一致** → 同一份规格自相矛盾，实施者照 §14.5 搬模块会少搬一个（DoD 88③）",
    file: "docs/requirements/expiry/prd.md",
    from: "**50 个纯逻辑函数**",
    to:   "**51 个纯逻辑函数**"
  },
  {
    id: "M294",
    desc: "变异闸启动时**只判遗留、不真删** → 上一轮被中断留下的整仓副本永远堆积在磁盘上",
    file: "tools/mutation-check.js",
    from: "      rmDir(full);\n      continue;",
    to:   "      continue;"
  },
  {
    id: "M295",
    desc: "变异闸启动回收遗留时**不判归属**（不问那个 PID 是否还活着）→ 会误删另一个**正在跑**的变异闸的目录",
    file: "tools/mutation-check.js",
    // ⚠️ **锚点必须跨行** —— 本文件**自己**就存着这条变异的 `from` 字面量：
    //   单行锚点会在「源码实现」和「下面这张清单」里**各出现一次** → 判成「锚点不唯一」→ 变异根本没打上。
    //   跨行锚点里的换行在清单里是 **\\n 两个字符**，与源码里的**真换行**不是一回事 → 只可能命中实现。
    from: "      if (isAlive(pid)) continue;                     // ⚠ 另一个正在跑的 → 不动\n      rmDir(full);",
    to:   "      // 变异：去掉归属判定 → 会误删另一个正在跑的变异闸的目录\n      rmDir(full);"
  },
  {
    id: "M296",
    desc: "语音通道**不走 `wx.uploadFile`**（退回成 JSON 请求）→ 音频二进制在 JSON 里会被毁掉 → **语音永远失败**（DoD 97 / §14.6）",
    file: "miniprogram/utils/ai.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「语音通道：**设备直连** `wx.uploadFile`」那条（判 `wx.uploadFile` 在场）**先**红，
    //   它的报错正是「语音通道必须用 wx.uploadFile 直传音频」→ **归属正确**。
    from: "    wx.uploadFile({\n      url: ASR_URL,",
    to:   "    wx.request({\n      url: ASR_URL,"
  },
  {
    id: "M297",
    desc: "小程序端**又调起 `wx.cloud.init`** → 本项目**零云函数**（DoD 97）：有云环境 = 有一整套后端依赖被重新引入",
    file: "miniprogram/app.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「零云函数：全仓不得出现 `wx.cloud`」那条**先**红 → **归属正确**。
    from: "  onLaunch(){",
    to:   "  onLaunch(){\n    wx.cloud.init();"
  },
  {
    id: "M298",
    desc: "识别通道**不判「未配置密钥」** → 没配密钥时照样申请麦克风、照样发请求 → 用户点了录音却等不到结果（DoD 98）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「识别通道**未配置密钥**时：不得申请麦克风…」那条**先**红；
    //   更早的 DoD 73/76 守卫用的是「麦克风被拒」分支（`opts.authorize="deny"`），**不受本变异影响** → 不会抢归属。
    from: "    if (!this.aiEnabled()){\n      // ⚠️ **r33（DoD 104⑤）：这次尝试也必须上报** ——\n      //   「点了语音却用不了」是最需要被看见的一种失败（用户不会查后台，只会说「这功能点不动」）→\n      //   后台必须能数出「多少设备点了语音但没配密钥」。\n      this.reportVoice(\"error\", \"no_key\", \"\", 0);\n      this.showVoiceResult(\"disabled\");\n      return;\n    }",
    to:   "    if (false){\n      // ⚠️ **r33（DoD 104⑤）：这次尝试也必须上报** ——\n      //   「点了语音却用不了」是最需要被看见的一种失败（用户不会查后台，只会说「这功能点不动」）→\n      //   后台必须能数出「多少设备点了语音但没配密钥」。\n      this.reportVoice(\"error\", \"no_key\", \"\", 0);\n      this.showVoiceResult(\"disabled\");\n      return;\n    }"
  },
  {
    id: "M299",
    desc: "语音模型**不写死 `asr-1.0`**（拿 M3.1-Flash 去调语音端点）→ 端点**只接受** asr-1.0 → 实测返 400 → 语音永远失败（DoD 101 / §14.6）",
    file: "miniprogram/utils/ai.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「识别通道：**配了密钥才发请求**」那条**先**红
    //   （它断言上传必须带 model=asr-1.0，报错直接点出「该端点只接受 asr-1.0」）→ **归属正确**。
    from: "const ASR_MODEL = \"asr-1.0\";",
    to:   "const ASR_MODEL = \"MiniMax-M3.1-Flash\";"
  },
  {
    id: "M300",
    desc: "图片识别**不带 `reasoning_split`** → M3.1-Flash 的思维链混进正文 → 待解析文本被污染（DoD 101 / §14.6 实测）",
    file: "miniprogram/utils/ai.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「识别通道：**配了密钥才发请求**」那条**先**红
    //   （它断言图片请求必须带 reasoning_split=true）→ **归属正确**。
    from: "const OCR_REASONING_SPLIT = true;",
    to:   "const OCR_REASONING_SPLIT = false;"
  },
  {
    id: "M301",
    desc: "读取密钥**不校验 `sk-` 前缀** → 脏值被当成「已配置」→ 拿脏值去发请求（DoD 98 / §14.6）",
    file: "miniprogram/utils/ai.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「识别密钥：独立 storage key…读取容错」那条**先**红
    //   （它断言非 sk- 开头的值必须按「未配置」处理）→ **归属正确**。
    from: "  if (!k || !/^sk-/.test(k)) return \"\";",
    to:   "  if (!k) return \"\";"
  },
  {
    id: "M302",
    desc: "图片识别**不抽名称** → 用户拍完照还得自己手打名称（DoD 100 / §5.2 F2.8.3）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **锚点必须唯一**：applyVoice 与 applyOcr 前三行**完全一样** → 必须带到 applyOcr 独有的那行
    //   （`track.track("ocr_result"`）才唯一。
    // ⚠️ **归属核对**：谁会先抓到它？——「图片识别（OCR）：…**复用语音那套解析器**回填」那条**先**红
    //   （它断言 OCR 必须抽出名称「纯牛奶」）→ **归属正确**。
    from: "    const settle = function(parsed){\n      if (!self.isRecogCurrent(st)) return;\n      const before = self.data.form;\n      const form = Object.assign({}, before);\n      const filled = core.applyVoiceToForm(form, parsed);\n      // ⚠️ **五类判定**（r36）：与语音同一口径",
    to:   "    const settle = function(parsed){\n      if (!self.isRecogCurrent(st)) return;\n      const before = self.data.form;\n      parsed.name = \"\"; const form = Object.assign({}, before);   // 变异：OCR 不抽名称\n      const filled = core.applyVoiceToForm(form, parsed);\n      // ⚠️ **五类判定**（r36）：与语音同一口径"
  },
  {
    id: "M303",
    desc: "语音回填**不抽名称** → 名称是保存必填项 → 用户录完还是得自己手打（DoD 100 / §14.6 实测）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「语音识别（ASR）：…**无标点**也能抽出名称」那条**先**红；
    //   更早的 DoD 74 守卫**预填了名称**（只填空字段，不覆盖手填）→ 不受本变异影响 → **不会抢归属**。
    from: "    const settle = function(parsed){\n      if (!self.isRecogCurrent(st)) return;\n      const before = self.data.form;\n      const form = Object.assign({}, before);\n      const filled = core.applyVoiceToForm(form, parsed);\n      // ⚠️ **五类判定**（r36）：`no_field`（抽到了但表单已有）与 `not_extracted`（一个都没抽到）**必须分开**",
    to:   "    const settle = function(parsed){\n      if (!self.isRecogCurrent(st)) return;\n      const before = self.data.form;\n      parsed.name = \"\"; const form = Object.assign({}, before);   // 变异：语音不抽名称\n      const filled = core.applyVoiceToForm(form, parsed);\n      // ⚠️ **五类判定**（r36）：`no_field`（抽到了但表单已有）与 `not_extracted`（一个都没抽到）**必须分开**"
  },
  {
    id: "M304",
    desc: "原型删掉 **OCR** 结果区的「模拟识别」标注 → 把演示结果说成包装上印的字（界面说谎，DoD 99⑥）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「图片识别（OCR）：…**模拟结果必须标注为模拟**」那条**先**红
    //   （它判的是 **OCR 专属**的那句「这段字不是包装上印的」）→ **归属正确**。
    from: "      ${(o.source === \"simulate\") ? '<p class=\"voicehint\">⚠️ 这是**模拟识别**的结果 —— 原型**不联网**（真机端由设备直连 MiniMax M3.1-Flash，见 §14.6）；这段字不是包装上印的。</p>' : \"\"}",
    to:   "      ${\"\"}"
  },
  {
    id: "M305",
    desc: "L3 清单第 4 行的**适用性列**退回「v1.0 不适用」→ 读起来像「v1.1 会做」→ 半句假话（r28：订阅消息已按 §16.2 #24 **整个放弃**）",
    file: "docs/testing/L3真机验收清单.md",
    // ⚠️ **锚点必须唯一**：#4 与 #5 的「怎么验」列结构相似，但**验收项名不同** → 整行锚点唯一。
    // ⚠️ **归属核对**：谁会先抓到它？——「L3 清单的 #4 / #5 必须标「已放弃」：PRD §14.5 表与
    //   `docs/testing/L3真机验收清单.md`（2026-11-02 迁移新路径）两处同口径【DoD 96】」那条**先**红
    //   （它判的是**适用性列**的值 → 「v1.0 不适用」不含「已放弃」→ 红）。
    //   更早的 DoD 96 那条只读 **PRD §14.5 的表**（本变异打的是清单文件，PRD 不变）→ 绿 → **不会抢归属**。
    //   ⚠️ 清单文件此前**没有任何断言**守着 → 这是 r28 新补上的第一道。
    from: "| 4 | **订阅授权弹窗** | 本条**已放弃**（订阅消息已按 §16.2 #24 整个不做）→ **无可验对象**；<br>（**若将来恢复**，必须由用户点击直接触发） | DoD 33 | **不适用（已放弃）** | — | — |",
    to:   "| 4 | **订阅授权弹窗** | 本条**已放弃**（订阅消息已按 §16.2 #24 整个不做）→ **无可验对象**；<br>（**若将来恢复**，必须由用户点击直接触发） | DoD 33 | **v1.0 不适用** | — | — |"
  },
  {
    id: "M306",
    desc: "PRD §14.2 的方案 B 退回「v1.1 可选」→ 订阅消息又被写成活计划 → 半年后有人照着把云函数加回来（零云函数被架空）",
    file: "docs/requirements/expiry/prd.md",
    // ⚠️ **归属核对**：谁会先抓到它？——「「放弃订阅消息」必须被规格钉死：§16.2 #24 已决且写明守
    //   「零云函数」，§16.2 #8 仍是唯一未决项【DoD 97】」那条**先**红
    //   （它判 §14.2 的「B. 纯本地 + 订阅消息」那一行必须含「已否决」）。
    //   更早的 DoD 91 只比 §16.2 的**编号归属集**（本变异不动编号）→ 绿；DoD 96 只看 L3 表 → 绿 → **不抢归属**。
    from: "| B. 纯本地 + 订阅消息 | 一个云函数（微信云开发即可，无需自建服务器） | 无 | Android **有机会**准点（需用户在线且一次性订阅授权未失效），iOS 仍受限 | 云开发免费额度内基本为 0 | **❌ 已否决**（§16.2 #24 **已决**：与「本项目不要云函数」冲突 → **放弃**；v1.1 是否恢复见 #8，须**显式授权**打破零云函数） |",
    to:   "| B. 纯本地 + 订阅消息 | 一个云函数（微信云开发即可，无需自建服务器） | 无 | Android **有机会**准点（需用户在线且一次性订阅授权未失效），iOS 仍受限 | 云开发免费额度内基本为 0 | v1.1 可选<br>⚠️ **r27：与「本项目不要云函数」冲突** —— 若 v1.1 走 B，就**要把云函数加回来** |"
  },
  {
    id: "M307",
    desc: "原型的 filter_clear 又把**真实筛选值**当 from_filter 上报（闭集外 → 后台静默丢字段）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · filter_clear 的 from_filter 必须落在 §12 的枚举闭集
    //   {cat,status} 内」那条**先**红（它判 from_filter 的取值）。
    //   更早的 DoD 35 白名单断言只判「字段名在 §12 表内」→ from_filter 在表内 → 绿 → **不抢归属**。
    from: "    const from = UI.statusFilter !== \"all\" ? \"status\" : \"cat\";",
    to:   "    const from = UI.statusFilter !== \"all\" ? UI.statusFilter : UI.catFilter;"
  },
  {
    id: "M308",
    desc: "「清空全部数据」不再连带清除识别密钥（清了台账却留了一把能花钱的钥匙）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 「清空全部数据」必须连带清除识别密钥」那条**先**红。
    from: "    if (ok){ UI.aiKey = \"\"; UI.aiKeyDraft = \"\"; }",
    to:   "    if (ok){ /* 密钥不清 */ }"
  },
  {
    id: "M309",
    desc: "语音结果浮层把「识别失败」说成「没听清」（用户分不清该重录还是查网络/密钥）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 语音 / OCR 结果文案必须逐字等于 PRD §5.2 F2.7.4 ④」那条
    //   **先**红（它把判据绑在**浮层分支本身**上，不是「文件里出现过这句话」）。
    from: "         : ((v.result === \"error\") ? \"识别失败，请手填\"\n                                    : \"没听清，请手填\"))));",
    to:   "         : ((v.result === \"error\") ? \"没听清，请手填\"\n                                    : \"没听清，请手填\"))));"
  },
  {
    id: "M310",
    desc: "编辑态录入方式推断退回「只看 openDate 非空」（多组同填时选错默认页签，与 PRD 相反）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 编辑态录入方式推断：多组同填 → 默认「按生产日期」」那条**先**红。
    from: "                mode: (hasDirectG && !hasShelfG && !hasOpenG) ? \"direct\"\n" +
          "                    : (hasOpenG && !hasShelfG && !hasDirectG) ? \"open\" : \"shelf\",",
    to:   "                mode: (it.openDate && !it.prod) ? \"open\"\n" +
          "                    : (hasDirectG && !hasShelfG && !hasOpenG) ? \"direct\" : \"shelf\","
  },
  {
    id: "M311",
    desc: "聚合提醒提示不再封顶 5 条（载入 45 件示例后一次弹「22 件物品…」→ 用户不知道要点哪里）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 聚合提醒提示一次最多 5 条」那条**先**红。
    from: "    const shownAlerts = Math.min(freshAlerts.length, 5);",
    to:   "    const shownAlerts = freshAlerts.length;"
  },
  {
    id: "M312",
    desc: "home_view 不再带 unread_count（§1.5「提醒中心点击率」的分母**算不出来**）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · home_view 必须带 unread_count」那条**先**红。
    //   DoD 35 白名单断言只判「**多报**字段」→ 少报不红 → **不抢归属**。
    from: "    unread_count: unreadAlerts().length\n",
    to:   ""
  },
  {
    id: "M313",
    desc: "详情页主卡下方那行「到期日全称」被去掉（§5.3 明文要求的一行不见了）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 详情页倒计时主卡下方必须有「到期日全称」一行」那条**先**红。
    //   ⚠️ 特意**只删「到期」二字**（不动 escapeHTML 调用）→ 不会连带触发 §14.4 的 escapeHTML 数字断言。
    from: "      <p class=\"expiryfull\">${it.expiryISO ? escapeHTML(it.expiryISO) + \" 到期\" : \"日期无效\"}</p>",
    to:   "      <p class=\"expiryfull\">${it.expiryISO ? escapeHTML(it.expiryISO) : \"日期无效\"}</p>"
  },
  {
    id: "M314",
    desc: "保质期填 0 / 负数时退回「保质期需为整数」（不说清区间 → 用户填了 0 却找不到原因）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 保质期填 0 / 负数 → 必须给区间提示」那条**先**红。
    from: "  else if (shelfRaw && sv <= 0) errs.shelf = \"保质期需为 1\u20139999 的整数\";",
    to:   "  else if (shelfRaw && sv <= 0) errs.shelf = \"保质期需为整数\";"
  },
  {
    id: "M315",
    desc: "小程序端 voice_result 的 duration_ms 又被写死 0（假字段：后台读成「时长 0 毫秒」）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · voice_result 的 duration_ms 必须是真实采集值」那条**先**红。
    from: "      duration_ms: Number(duration) || 0,",
    to:   "      duration_ms: 0,"
  },
  {
    id: "M316",
    desc: "小程序端 add_fail 的 fail_field 退回恒为 \"form\"（枚举里 5 个取值全是死值）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 校验失败必须上报 add_fail，且 fail_field = 具体出错字段」那条**先**红。
    from: "      const ff = [\"cat\", \"name\", \"prod\", \"shelf\", \"open\"].indexOf(first) >= 0 ? first : \"form\";",
    to:   "      const ff = \"form\";"
  },
  {
    id: "M317",
    desc: "小程序端 detail_view 又恒报 remaining_days: 0（日期无效被读成「剩余 0 天」）",
    file: "miniprogram/pages/detail/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · detail_view：日期无效时不上报 remaining_days」那条**先**红。
    from: "    if (it.days !== null && it.days !== undefined) dpayload.remaining_days = it.days;",
    to:   "    dpayload.remaining_days = (it.days === null || it.days === undefined) ? 0 : it.days;"
  },
  {
    id: "M318",
    desc: "小程序端语音结果文案退回「没听出可填的内容」（把识别**成功**谎报成没听清 → 用户以为要重录）",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 小程序端语音 / OCR 结果文案必须逐字等于 PRD §5.2 F2.7.4 ④」那条**先**红。
    from: "    voiceResultNoField: \"识别到的内容表单里已经有了，请核对\",",
    to:   "    voiceResultNoField: \"没听出可填的内容，请手动填写\","
  },
  {
    id: "M319",
    desc: "小程序端「清除密钥」去掉「未配置」分支（界面报一件没发生的事）",
    file: "miniprogram/pages/settings/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 未配置密钥时点「清除」不得谎报「已清除识别密钥」」那条**先**红。
    from: "    if (!ai.hasKey()){",
    to:   "    if (false){"
  },
  {
    id: "M320",
    desc: "原型「未选分类/未填名称时保存按钮置灰」被去掉（点了才报错 → 用户以为按钮坏了）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「未选分类时保存按钮置灰（§5.2 F2.1）」那条**先**红。
    // C-014 修订1：页头/主保存键共用有效分类 + 名称判定；变异去掉二者的禁用条件。
    from: "  const canSave=DB.categories.some(c=>c.id===f.cat)&&!!(f.name||'').trim();",
    to:   "  const canSave=true;"
  },
  {
    id: "M321",
    desc: "小程序端编辑时**任何**编辑都清确认态（到期日没变也清 → 「先别提醒」被静默重置）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 编辑时只有到期日真的变了才清 alerted/ackAt/handledAt」那条**先**红。
    from: "      if (oldDate === newDate){",
    to:   "      if (true){"
  },
  {
    id: "M322",
    desc: "小程序端关闭识别结果浮层不再弹「请核对后再保存」（用户收不到核对信号）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 关闭识别结果浮层必须给一条反馈」那条**先**红。
    from: "    if (r.kind === \"filled\") wx.showToast({ title: i18n.fmt(i18n.t(\"toast.voiceFilledToast\"), { n: r.n }), icon: \"none\" });",
    to:   "    if (r.kind === \"filled\") { /* 不给反馈 */ }"
  },
  {
    id: "M323",
    desc: "小程序端识别结果浮层的「再拍一张 / 再录一次」重试入口被去掉（结果不对只能退出重来）",
    file: "miniprogram/pages/add/index.wxml",
    // ⚠️ **归属核对**：谁会先抓到它？——「r29 · 识别结果浮层：标题按结果分 + 必须有重试入口」那条**先**红。
    from: "      <view class=\"v-retry\" catchtap=\"onOcrAgain\">{{L.ocrAgain}}</view>",
    to:   ""
  },

  /* ============================================================
   * r30：PRD §12「上报字段白名单」下沉共享层（DoD 102）
   * ------------------------------------------------------------
   * ⚠️ **这批变异的判别力来自「白名单是单一事实源」这个结构**：
   *   白名单表（`TRACK_ALLOWED`）现在住在**共享层 `core.js`**（两端逐字节一致），
   *   两端都在**运行时**强制它（丢弃白名单外字段 / 布尔转字符型 / null 不报 /
   *   枚举闭集丢弃 / 未登记事件不发）。
   *   → 变异分两类打：
   *     ① **打原型的运行时强制**（M324–M328）→ 由 selfcheck 侧的 5 条原型守卫抓；
   *     ② **打「单一事实源」这个结构本身**（M329–M330）→ 由防分叉 / 双向对账抓。
   * ⚠️ **M330 打在 `prototype/core.js`（白名单表的源头）** ——
   *   变异闸**只在打 `miniprogram/**` / `tools/minicheck.js` / `docs/requirements/expiry/prd.md` 等时才加跑 minicheck**
   *   （2026-11-02 迁移：原 docs/PRD.md，见本文件的 `needMini` 白名单）
   *   （见本文件的 `needMini` 白名单）→ 打 `prototype/core.js` 时**只有 selfcheck 跑**
   *   → minicheck 那条「§12 ↔ 白名单双向对账」在原型侧**验不到**
   *   → 所以 selfcheck 侧必须**自己**有一条（r30 新增）→ 它抓 M330。
   * ============================================================ */
  {
    id: "M324",
    desc: "原型 track() 不再丢弃白名单外的字段（用户自填内容会静默出网，DoD 102②）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r30 · 原型 track() 必须**运行时丢弃**白名单外的字段」那条红。
    //   ⚠️ 锚点缩进**照抄真实源码**（4 空格 + 注释对齐）——凭印象写会失配 → 闸门误报成「漏网」。
    from: "    if (allow.indexOf(key) < 0) continue;            // ⚠️ 不在白名单 → 丢弃",
    to:   "    // 变异：去掉白名单丢弃检查"
  },
  {
    id: "M325",
    desc: "原型 track() 的布尔不再转字符型（真 boolean 会被后台判为无效数据，DoD 102）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r30 · 原型 track() 的布尔必须转**字符型**」那条红。
    //   ⚠️ **既有 DoD 46 布尔守卫对原型侧是空转的**（原型调用点自己就 `String(...)` 了，从未传过真 boolean）
    //   → 只有这条新守卫有真判别力。
    from: "    if (typeof v === \"boolean\"){ payload[key] = v ? \"true\" : \"false\"; continue; }   // 布尔 → 字符型",
    to:   "    if (typeof v === \"boolean\"){ payload[key] = v; continue; }   // 变异：布尔不转字符型"
  },
  {
    id: "M326",
    desc: "原型 track() 对未在 §12 登记的事件也照发（拼错事件名会静默出网，DoD 102③）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r30 · 原型 track() **未在 §12 登记的事件不得发出**」那条红。
    from: "  const allow = TRACK_ALLOWED[name];",
    to:   "  const allow = TRACK_ALLOWED[name] || [];   // 变异：未登记的事件也照发"
  },
  {
    id: "M327",
    desc: "原型 track() 把 null 也上报（字段无值时必须不上报该字段，DoD 102）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r30 · 原型 track() 的 null / undefined **不得**上报该字段」那条红。
    from: "    if (v === null || v === undefined) continue;       // ⚠️ 禁止上报 null → 不报该字段",
    to:   "    if (v === undefined) continue;       // 变异：null 也上报"
  },
  {
    id: "M328",
    desc: "原型 track() 的枚举闭集不生效（闭集外的值被原样上报，DoD 102④）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——「r30 · 原型 track() 的**枚举闭集**必须生效」那条红。
    from: "      if (TRACK_ENUMS[enumKey].indexOf(v) < 0) continue;   // ⚠️ 枚举闭集外 → 丢弃该字段",
    to:   "      if (false) continue;   // 变异：枚举闭集不生效"
  },
  {
    id: "M329",
    desc: "小程序端 track.js 深拷贝了一份白名单（内容同源但**对象同一性**失配 → 改表时两端会分叉）",
    file: "miniprogram/utils/track.js",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「埋点白名单必须来自共享层 core.js」那条红。
    //   ⚠️ **这条验的是「物理同源」而不是「内容一样」**：
    //     内容一样时「§12 ↔ 白名单双向对账」照样绿 → 只有**对象同一性**判据能抓到这一种分叉。
    from: "const ALLOWED = core.TRACK_ALLOWED;",
    to:   "const ALLOWED = JSON.parse(JSON.stringify(core.TRACK_ALLOWED));   // 变异：深拷贝 → 对象同一性失配"
  },
  {
    id: "M330",
    desc: "共享层白名单多出一个 §12 未登记的字段（voice_example_view 夹带 name → 用户自填内容会出网）",
    file: "prototype/core.js",
    // ⚠️ **归属核对**：谁会先抓到它？——selfcheck「r30 · PRD §12 与**共享层 core.js 的 TRACK_ALLOWED**
    //   必须**双向**一致」那条红。
    //   ⚠️ **必须打在 `prototype/core.js`（表的源头）** —— 打在副本上会先被「两端逐字节一致」那条抓走，
    //     归属被抢占（minicheck 那条「逐字节副本」断言在第 289 行，早于 §12 对账）。
    from: "  voice_example_view:[],",
    to:   "  voice_example_view:[\"name\"],   // 变异：§12 未登记的字段"
  },
  {
    id: "M331",
    // ⚠️ **归属核对**：谁会先抓到它？——**只有**「r30 · PRD §12 与**共享层 core.js 的 TRACK_ALLOWED**
    //   必须**双向**一致」那条红（**唯一**红）→ 归属干净。
    //   ⚠️ **为什么需要这一条**：M211 打的是 `add_success.has_direct_expiry`，而它会**同时**点亮
    //     「DoD 92 的埋点断言」（那条先红）→ 「§12 对账的『**不少**』那一侧」就**没有专属**变异了。
    //   → 本条专门验那一侧，且挑一个**运行时没有任何断言覆盖**的字段（`threshold_change.from`）
    //     → 保证「只有 §12 对账能抓到它」。
    desc: "共享层白名单**漏掉**了 PRD §12 已登记的字段（`threshold_change.from`）→ 阈值改动的「从多少改到多少」**前半边永远上报不出来** = 规格里那半边是**假承诺**（DoD 35「不多不少」的「不少」那一侧）",
    file: "prototype/core.js",
    from: "  threshold_change:  [\"from\", \"to\"],",
    to:   "  threshold_change:  [\"to\"],   // 变异：漏掉 from"
  },
  /* ============================================================
   * r31：文档里的「实测规模数字」必须有人守（DoD 103）
   * ------------------------------------------------------------
   * ⚠️ **这批变异验的是「散文里的数字」这一层**：
   *   DoD 91 守的是 `docs/requirements/handoff.md` §3.3 那张**基线表**（2026-11-02 迁移：
   *   原 `docs/现状梳理.md`；11 行，其中快照目录行已拆 expiry / 开发档案两行）；
   *   README 的目录树注释 / 命令说明 / 术语表 / handoff §3.1-§3.2 **全都没人守**
   *   （实测：r29 同一份 README 漂了 9 处；r30 又手工回填了十几处 → **下一轮还会漂**）。
   * ⚠️ **覆盖的层面要分开**（否则归属会被抢占）：
   *   - **自检侧能实测的**（变异条数 / 导出成员数 / 文件数 / 令牌数…）→ selfcheck 抓；
   *   - **只有第四闸能实测的**（第四闸自己的断言数 / 自检的断言数）
   *     → 第四闸抓（自检侧起子进程会**递归**）→ **必须让变异闸把第四闸也跑起来**。
   * ============================================================ */
  {
    id: "M332",
    desc: "README 目录树里的「变异条数」被改小（文档声称的规模数字与实测对不上 = 散文里的数字漂了，DoD 103）",
    file: "README.md",
    // ⚠️ **归属核对**：谁会先抓到它？——**自检侧**「r31 · 文档里的**实测规模数字**必须与实测一致」那条红。
    //   ⚠️ **锚点里的数字用占位符**（`__M_COUNT__`）—— 变异条数每轮都会变 → 写死必然锚点失配。
    // ⚠️ `to` 用「1」而不是「比实测小 1」：小 1 在某一轮会**碰巧等于实测值** → 变异变成空转（永远抓不到）。
    from: "断言必须变红（__M_COUNT__ 条变异）",
    to:   "断言必须变红（1 条变异）"
  },
  {
    id: "M333",
    desc: "README 目录树里的「第四闸断言数」被改小（第四闸的规模数字与实测对不上，DoD 103）",
    file: "README.md",
    // ⚠️ **归属核对**：谁会先抓到它？——**第四闸侧**「r31 · 文档里的实测规模数字必须与实测一致」那条红。
    //   ⚠️ **自检侧抓不到这一条**：自检对「第四闸断言数」只做「唯一可定位」校验（数值比对在第四闸做，
    //     因为第四闸的断言总数只有第四闸自己知道；自检里起第四闸子进程会**递归**）。
    //   → 所以 `README.md` **必须在变异闸的 needMini 白名单里** → 否则第四闸不跑 → 恒真的假绿。
    from: "**第四闸**：小程序端结构与合规守卫（__MINICHECK_COUNT__ 项断言）",
    to:   "**第四闸**：小程序端结构与合规守卫（1 项断言）"
  },
  {
    id: "M334",
    desc: "README 命令说明里的「自检断言数」被改小（自检的规模数字与实测对不上，DoD 103）",
    file: "README.md",
    // ⚠️ **归属核对**：谁会先抓到它？——**第四闸侧**那条红（同 M333：自检侧只做定位校验）。
    //   ⚠️ **这一条验的是「起子进程数运行时断言行数」这个口径** —— 自检的断言总数**不是**静态 `check(` 调用点数
    //     （实测：静态 237 / 运行时 242，有一处 `check()` 写在 `PAGES.forEach` 里）→ 口径错了就会抓错。
    from: "① 自检：__SELFCHECK_COUNT__ 项断言",
    to:   "① 自检：1 项断言"
  },
  {
    id: "M335",
    desc: "术语表里 core.js 的「导出集合共 N 个成员」被改小（成员数与实测对不上 → 交接文档会误导实施者，DoD 103）",
    file: "docs/requirements/GLOSSARY.md",
    // ⚠️ **归属核对**：谁会先抓到它？——**自检侧**那条红（`countCoreExports` 是就地实测，不需要起子进程）。
    //   ⚠️ 术语表里这一句带 `**`（README 目录树那处不带）→ 锚点**只在术语表里唯一命中 1 次** ✓
    from: "**导出集合共 __CORE_EXPORTS__ 个成员**",
    to:   "**导出集合共 1 个成员**"
  },
  {
    id: "M336",
    desc: "交接文档 §3.2 四闸表里的「变异条数」被改小（§3.3 基线表有人守、§3.2 没人守 → 漂了，DoD 103）",
    file: "docs/requirements/handoff.md",
    // ⚠️ **归属核对**：谁会先抓到它？——**自检侧**那条红。
    //   ⚠️ **锚点必须与 §3.3 基线表那行区分开**：基线表那行是「| 变异条数 | 331 |」，
    //     这里打的是 §3.2 的「✅ **N 条全抓 / 漏网 0**」→ 两处互不影响 ✓
    // ⚠️ **r45 修锚点**：r44 给这行加了「/ 变异坏了 0」的后缀，却没同步本条的锚点
    //   → 锚点从此失配 → **这条变异自 r44 起就一直是死的**（打不上 = 零区分力 = 一条没人抓的假绿）
    //   → 闸门把它记成「漏网」，但它其实不是「没抓到」，是「压根没打上」
    //   → 修法：锚点跟着后缀一起走（数字仍用占位符 → 下轮加变异不会再次失配）。
    from: "✅ **__M_COUNT__ 条全抓 / 漏网 0 / 变异坏了 0**",
    to:   "✅ **1 条全抓 / 漏网 0 / 变异坏了 0**"
  },
  {
    id: "M337",
    desc: "文档数字登记表里某条的定位正则被改坏（那句声称再也定位不到 → 登记项形同虚设，DoD 103②）",
    file: "tools/docnums.js",
    // ⚠️ **归属核对**：谁会先抓到它？——**自检侧**那条红（登记项的定位命中 0 处 → 判红）。
    //   ⚠️ 这一条验的是「定位必须唯一」那**一半**：只比对数值的话，
    //     把正则改坏 → 声称值取不到 → 守卫**必须**报「找不到」而不是默默放过。
    //   ⚠️ 正则本身只加一个字（`条变异` → `条变异x`）→ 不会破坏模块语法 ✓
    from: "re:/断言必须变红（(\\d+) 条变异）/, measure:\"countM\" }",
    to:   "re:/断言必须变红（(\\d+) 条变异x）/, measure:\"countM\" }"
  },
  {
    id: "M338",
    desc: "README 目录树里的「L1 单测条数」被改小（断言数与实测对不上 → 实施者以为只有 1 条单测，DoD 103）",
    file: "README.md",
    // ⚠️ **归属核对**：谁会先抓到它？——**自检侧**那条红（`countL1Tests` 是就地实测：起 `node --test` 数它报的 `# tests N`）。
    //   ⚠️ **为什么要有这一条**：L1 单测条数这个口径**原先没有任何专属变异**
    //     → 断言一旦被掏空（成恒真），变异闸**抓不到** = 潜在假绿。
    //     ⚠️ 锚点里的数字用占位符 `__L1_TESTS__`（L1 条数会随单测增删而变 → 写死必然锚点失配）。
    from: "零依赖 · __L1_TESTS__ 条断言）",
    to:   "零依赖 · 1 条断言）"
  },
  {
    id: "M339",
    desc: "恒真扫描器不认正则字面量（正则里的引号被当成**字符串起点** → 该行后半段被整段抹掉 → 紧跟其后的**恒真断言就此隐身** = 假绿的最深一层，r32）",
    file: "tools/selfcheck.js",
    // ⚠️ **归属核对**：谁会先抓到它？——「【检测器负向对照】恒真扫描器必须识破「正则字面量里的引号」造成的扫描失步（r32）」那条红。
    //   ⚠️ **归属不会被抢占**：那条负向对照在自检文件里**靠前**（恒真扫描器那一段），
    //     而「DoD 103 文档数字对账」在文件**最末尾** → 负向对照先红 ✓
    //   ⚠️ **变异前后行数不变**（一行换一行）→ 不会连带触发 DoD 103 的行数对账 → 归属更干净 ✓
    //   ⚠️ **这条变异打的是「守卫的守卫」**：恒真扫描器漏检 = 恒真断言可长期混进自检 →
    //     它会被「每条 DoD 至少一条成功断言」的对账计成成功 → 变异闸打它时抓不到 → 闸门只报「漏网」，
    //     **看不出是判据坏了还是变异坏了**（项目最怕的那一类）。
    from: "      if (c === \"/\" && line[j+1] !== \"/\" && line[j+1] !== \"*\" && isRegexStart(lastSig, lastWord)){",
    to:   "      if (false){   // 变异：不认正则字面量 → 正则里的引号被当成字符串起点"
  },
  /* ===================================================================================
   * 【DoD 104】识别结果分类收口 + 失败可诊断（r33）
   * ---------------------------------------------------------------------------------
   * ⚠️ **r33 之前的三条活缺陷**（都长得像「实现了」，实则不可用）：
   *   ① `voice_result` / `ocr_result` 的 `result: "error"` 是**死枚举** —— 失败路径压根不上报；
   *   ② 失败原因**全塌缩**成「识别失败，请手填」→ 用户分不清该重录 / 查网络 / 查密钥，
   *      更不知道自己撞上了「后台没配 request 合法域名」的那个版本（§14.5 L3 #15）；
   *   ③ 语音通道把「上游返回空文本」判成 `error`，而**同一页面**的 OCR 通道判成 `empty`。
   * =================================================================================== */
  {
    id: "M340",
    desc: "识别失败分类里「域名未配置」被并进「网络不通」（用户再也分不清自己撞上了没配域名的版本，DoD 104④）",
    file: "prototype/core.js",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧「r33 · classifyAiError 必须把底层错误码映射成**闭集内**的分类」那条红。
    //   ⚠️ **归属不会被抢占**：自检里没有「两端 core.js 逐字节一致」那条（它在**第四闸**），
    //     而本变异打的是 `prototype/core.js` → 第四闸**不跑**（`needMini` 白名单不含它）→ 只有自检会跑 ✓
    //   ⚠️ **变异前后行数不变**（一行换一行）→ 不会连带触发 DoD 103 的行数对账 ✓
    from: "  if (c === \"domain_blocked\") return \"domain_blocked\";",
    to:   "  if (c === \"domain_blocked\") return \"network\";"
  },
  {
    id: "M341",
    desc: "密钥失效（http_401）被说成「请求被拒绝」（用户去设置页改半天也没用，DoD 104③）",
    file: "prototype/core.js",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧同 M340 那条「classifyAiError 必须把底层错误码映射成闭集内的分类」。
    from: "    if (st === 401 || st === 403) return \"auth\";",
    to:   "    if (st === 401 || st === 403) return \"client\";"
  },
  {
    id: "M342",
    desc: "埋点枚举的 `err` 闭集**另抄一份**字面量（不再引用 AI_ERROR_KINDS → 两套真相，DoD 104③⑥）",
    file: "prototype/core.js",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧「r33 · 识别错误分类闭集必须是**单一事实源**」那条红
    //   （它比的是**同一引用**，不是内容相同 → 另抄一份必然红 ✓）。
    //   ⚠️ **归属不会被抢占**：DoD 102 只对账**字段名**（`TRACK_ALLOWED` ↔ PRD §12），不看枚举闭集 → 不受影响 ✓
    from: "  \"voice_result.err\": AI_ERROR_KINDS,",
    to:   "  \"voice_result.err\": [\"no_key\",\"domain_blocked\",\"network\",\"auth\",\"rate_limit\",\"server\",\"client\",\"bad_response\",\"upstream\",\"no_image\",\"unknown\"],"
  },
  {
    id: "M343",
    desc: "PRD 错误分类表里少了一种失败（规格 ↔ 代码不再逐名一致 → 实施者照规格做会漏一种，DoD 104③）",
    file: "docs/requirements/expiry/requirements/F-02-添加与识别.md",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧「r33 · PRD §5.2 F2.7.3 的错误分类表必须与 AI_ERROR_KINDS **逐名一致**」那条红。
    //   ⚠️ **只改一个字、不删行** → 子文档行数不变 → 不会连带触发 DoD 91 / DoD 103 的行数对账 → 归属干净 ✓
    //   ⚠️ 打的是 **F-02 子文档**（2026-11-02 迁移：原 docs/PRD.md，锚句随拆分逐字平移）→
    //   第四闸也会跑（needMini 白名单含全部 F 子文档）→ 但第四闸自己那条「PRD §6.4 逐字一致」与本条无关 ✓
    from: "    | 本地没读到图片（`no_image`） | `no_image` | 重新拍一张 |",
    to:   "    | 本地没读到图片（`no_image`） | `noimage` | 重新拍一张 |"
  },
  {
    id: "M344",
    desc: "小程序端识别失败**谎报成功路径**（result 报成 empty → 后台看不到失败率，DoD 104⑤）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「r33 · 识别失败**必须上报**（result=error + err=原因分类）」那条红。
    //   ⚠️ **归属不会被抢占**：自检跑的是**原型**侧（不碰小程序端页面）✓
    //   ⚠️ **变异前后行数不变** ✓
    from: "      self.reportVoice(\"error\", kind, \"\", duration);",
    to:   "      self.reportVoice(\"empty\", \"\", \"\", duration);"
  },
  {
    id: "M345",
    desc: "小程序端语音通道把「上游返回空文本」判成 `error`（与同页 OCR 通道自相矛盾复活，DoD 104①②）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「r33 · 上游返回空文本必须判成 `empty`」那条红。
    //   ⚠️ **锚点必须够大**：单独 `self.showVoiceResult(\"empty\");` 在文件里出现**两次**
    //     （录音器 onError 那条路径也调它）→ 用整块锚点区分 ✓
    from: "      if (!text){\n        self.reportVoice(\"empty\", \"\", \"\", duration);\n        self.showVoiceResult(\"empty\");\n        return;\n      }",
    to:   "      if (!text){\n        self.reportVoice(\"empty\", \"\", \"\", duration);\n        self.showVoiceResult(\"error\");\n        return;\n      }"
  },
  {
    id: "M346",
    desc: "识别通道不再区分「域名未配置」与「网络不通」（发布前置没做时用户只会看到「网络不通」，DoD 104④）",
    file: "miniprogram/utils/ai.js",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「r33 · 域名未配置必须能与「网络不通」区分开」那条红
    //   （纯函数断言先红；同一条里还有「真实 asr() 必须 reject 成 domain_blocked」的子进程端到端断言兜底）✓
    from: "  return msg.indexOf(\"not in domain list\") >= 0 ? \"domain_blocked\" : \"network\";",
    to:   "  return \"network\";"
  },
  {
    id: "M347",
    desc: "失败原因少了一条文案（i18n 缺一个原因 → 该原因落回兜底 = 又变回「不可诊断」，DoD 104③）",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「r33 · 识别失败的**文案闭环**」那条红。
    //   ⚠️ **归属不会被抢占**：「i18n 字典覆盖」那条只判**键名存在**（`aiErrTitle` 这个对象键仍在）→
    //     「i18n 键完整性」那条只判 `m[2] in dict`（`aiErrTitle` 仍在）→ 都不受影响 ✓
    //   ⚠️ **只改键名、不删行** → i18n 行数不变 ✓
    from: "      no_image: \"没读到图片\",",
    to:   "      noimage: \"没读到图片\","
  },
  {
    id: "M348",
    desc: "小程序端主按钮高度回退成 108rpx（= 54px，与 PRD §8.2 的 56px 不符 → 按钮比设计矮一档）",
    file: "miniprogram/app.wxss",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧「r34 · §8.2 组件规格必须三方对账」那条红
    //   （期望值从 PRD 抽：主按钮高 56px；原型 56 ✓、小程序 54 ✗）。
    //   ⚠️ **归属不会被抢占**：第四闸的 `.btn-primary` 那条只判热区 ≥88rpx（108rpx ✓ 仍过）→ 不抢 ✓
    //   ⚠️ **变异前后行数不变**（一行换一行）→ 不会连带触发 DoD 103 的行数对账 ✓
    from: "  height:56px; line-height:56px; border-radius:999rpx;",
    to:   "  height:108rpx; line-height:108rpx; border-radius:999rpx;"
  },
  {
    id: "M349",
    desc: "危险按钮的红边被删掉（只剩红字 → 看不出这是危险操作，且 §8.1 的 3.14:1 对比度要求整条落空）",
    file: "miniprogram/app.wxss",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧「r34 · §8.2 组件规格必须三方对账」那条红
    //   （危险按钮描边：PRD 要 1px #D4786B；原型 ✓、小程序「没有声明 border」✗）。
    //   ⚠️ 第四闸「危险按钮必须有红边」那条也会红 → **副红**；自检先跑 → 归属正确 ✓
    //   ⚠️ **变异前后行数不变** ✓
    from: "  background:#fffdfa; border:2rpx solid #b96c5c;",
    to:   "  background:#fffdfa;"
  },
  {
    id: "M350",
    desc: "PRD §8.2 的主按钮高度被改成一个错数（规格自己漂了 → 实施者照着做就做错）",
    file: "docs/requirements/expiry/prd.md",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧「r34 · §8.2 组件规格必须三方对账」那条红
    //   （期望值**从 PRD 抽** → PRD 改成 54px 后期望变 54，而原型是 56 → 立刻红 ✓
    //     ——这正是「期望值不写死」的意义：规格漂了守卫自己就会发现）。
    //   ⚠️ **归属不会被抢占**：PRD 行数不变 → DoD 91/103 的数字对账不受影响 ✓
    //   ⚠️ **变异前后行数不变** ✓
    from: "| 主按钮 | 高 **56px**，圆角 999，主色渐变，白字 17px/700，禁用态 40% 透明 |",
    to:   "| 主按钮 | 高 **54px**，圆角 999，主色渐变，白字 17px/700，禁用态 40% 透明 |"
  },
  {
    id: "M351",
    desc: "首页 Chip 的圆角退回 12rpx（= 6px，只有原型 12px 的一半 → px/rpx 混用差一倍的老坑）",
    file: "miniprogram/pages/home/index.wxss",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧「r34 · §8.2 组件规格必须三方对账」那条红
    //   （Chip（筛选）圆角：PRD 12px；原型 12 ✓、首页这份 6 ✗）。
    //   ⚠️ **这条专治「只看合并后最终值」的漏网**：全局 `.chip` 那份仍是 24rpx（12px）→
    //     只比「同名类合并后的最后一个」就抓不到 → 守卫必须**逐文件逐条**查 ✓
    //   ⚠️ **变异前后行数不变** ✓
    from: "  border-radius:24rpx; border:2rpx solid #e8dfd1; background:#fffdfa;",
    to:   "  border-radius:12rpx; border:2rpx solid #e8dfd1; background:#fffdfa;"
  },
  {
    id: "M352",
    desc: "设置页表单行的分割线降级成装饰色 #EEF2EF（对比度 1.13:1 → 表单行看起来没有分隔，§8.1 明写 ≥3:1）",
    file: "miniprogram/pages/settings/index.wxss",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧「r34 · §8.2 组件规格必须三方对账」那条红
    //   （表单行分割线：PRD `#789686`（受管项 ≥3:1）；原型 ✓、这份 ✗）。
    //   ⚠️ **同样专治「逐文件逐条」**：另外 3 个页面的 `.row` 仍是对的 → 只比合并值就漏了 ✓
    //   ⚠️ **变异前后行数不变** ✓
    from: "  min-height:52px; border-bottom:2rpx solid #917d6d;",
    to:   "  min-height:52px; border-bottom:2rpx solid #ded5c8;"
  },
  {
    id: "M353",
    desc: "PRD §8.2.1 的换算口径被改掉（1px = 2rpx / 375pt 基准屏没了 → 跨端对账失去依据）",
    file: "docs/requirements/expiry/prd.md",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧「r34 · §8.2 组件规格必须三方对账」那条红
    //   （它开头有一条独立断言：§8.2.1 必须写明「1px = 2rpx」与 375pt 基准屏）。
    //   ⚠️ **变异前后行数不变**（一行换一行）✓
    from: "1. **基准换算**：`1px = 2rpx`，基准屏 **375pt 宽**（750rpx = 375px）。",
    to:   "1. **基准换算**：按各端自己写的单位算。"
  },
  {
    id: "M354",
    desc: "分类标签的圆角变成 999rpx（胶囊形状 → 与状态胶囊同形状，用户分不清哪个是分类、哪个是状态）",
    file: "miniprogram/app.wxss",
    // ⚠️ **归属核对**：谁会先抓到它？——自检侧「r34 · §8.2 组件规格必须三方对账」那条红
    //   （分类标签圆角：PRD 8px；原型 8 ✓、小程序 999 ✗）。
    //   ⚠️ 第四闸「分类标签必须是独立类别 `.tag`」那条也会红 → **副红**；自检先跑 → 归属正确 ✓
    //   ⚠️ **变异前后行数不变** ✓
    from: "  font-size:24rpx; padding:6rpx 20rpx; border-radius:16rpx; font-weight:500;",
    to:   "  font-size:24rpx; padding:6rpx 20rpx; border-radius:999rpx; font-weight:500;"
  },
  {
    id: "M355",
    desc: "首页分类标签改回 `.pill label`（分类标签与状态胶囊共用一个类 → 形状与语义一起塌回原样）",
    file: "miniprogram/pages/home/index.wxml",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「r34 · 分类标签必须是**独立类别** `.tag`」那条红。
    //   ⚠️ **归属不会被抢占**：自检的三方对账只读 WXSS 的 `.tag` 规则（样式没动）→ 不红 ✓
    //     → 归属落在第四闸 ✓（这类「渲染层用哪个类」的错只有 WXML 层的断言能抓）
    //   ⚠️ **变异前后行数不变** ✓
    from: "<text class=\"tag\">{{item.catName}}</text>",
    to:   "<text class=\"pill label\">{{item.catName}}</text>"
  },
  {
    id: "M356",
    desc: "提醒中心的条目行改叫 `.row`（与表单行同名不同义 → 「表单行」规格从此张冠李戴）",
    file: "miniprogram/pages/alert/index.wxml",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「r34 · 提醒中心的条目行不得叫 `.row`」那条红。
    //   ⚠️ **归属不会被抢占**：自检的三方对账查的是 WXSS 的 `.row` 规则（提醒中心的 `.row` 本来就没有
    //     分割线声明 → 也不红）→ 只有 WXML 层的断言能抓到 ✓
    //   ⚠️ **变异前后行数不变**（2 行换 2 行）✓
    from: "    <view class=\"card\" wx:for=\"{{expiring}}\" wx:key=\"id\">\n      <view class=\"alertrow tap\" bindtap=\"onTapItem\" data-id=\"{{item.id}}\">",
    to:   "    <view class=\"card\" wx:for=\"{{expiring}}\" wx:key=\"id\">\n      <view class=\"row tap\" bindtap=\"onTapItem\" data-id=\"{{item.id}}\">"
  },
  {
    id: "M357",
    desc: "详情页「编辑物品」从主按钮降级成次级按钮（PRD §5.3 明写「绿色「编辑物品」」→ 视觉层级被拆掉）",
    file: "miniprogram/pages/detail/index.wxml",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「r34 · 详情页「编辑物品」必须是**主按钮**」那条红。
    //   ⚠️ **归属不会被抢占**：自检的三方对账只比 WXSS 的尺寸（`.btn-ghost` / `.btn-primary` 的声明没动）→
    //     不红 ✓ → 归属落在第四闸 ✓
    //   ⚠️ **变异前后行数不变** ✓
    from: "<view class=\"btn-primary op\" bindtap=\"onEdit\">{{L.editBtn}}</view>",
    to:   "<view class=\"btn-ghost op\" bindtap=\"onEdit\">{{L.editBtn}}</view>"
  },
  {
    id: "M358",
    desc: ".gitignore 不再忽略 `miniprogram/project.config.json`（微信开发者工具的本地产物，**含真 AppID** → 会被提交进仓库）",
    file: ".gitignore",
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r35 · 微信开发者工具的本地产物必须被排除」那条红
    //   （它第一条断言就是查 .gitignore 有没有这两条规则）。
    //   ⚠️ **归属不会被抢占**：第四闸也有 DoD 103 守卫，但它判的是「文档数字 vs 实测」——
    //   本变异**不改任何数字**（口径本身没变）→ 第四闸不红 ✓ → 归属落在自检那条 ✓
    // ⚠️ **变异前后行数不变** ✓（把规则行改成**注释掉**的形态 → 规则同样失效，但行数不变）
    from: "miniprogram/project.config.json\nminiprogram/project.private.config.json",
    to:   "#miniprogram/project.config.json\nminiprogram/project.private.config.json"
  },
  {
    id: "M359",
    desc: "口径的排除名单被改坏（`project.private.config.json` 拼错 → 工具产物不再被排除 → 「小程序源码文件数」随本机开没开 IDE 漂移）",
    file: "tools/docnums.js",
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r35 · 微信开发者工具的本地产物必须被排除」那条红
    //   （它断言 TOOL_ARTIFACTS 必须含这两个文件名）。
    //   ⚠️ **归属不会被抢占**：DoD 103 守卫判「文档数字 vs 实测」——
    //   本变异**在副本里**不改变实测值（副本里本来就没那文件 → 仍是 66）→ DoD 103 不红 ✓
    // ⚠️ **变异前后行数不变** ✓（只改一个数组元素里的**字符串**，不增删行）
    from: "  \"project.private.config.json\",",
    to:   "  \"project.private.config.jsonx\","
  },
  {
    id: "M360",
    desc: "**唯一那份** `countFiles` 口径**另写一份排除名单**（不再用 TOOL_ARTIFACTS）→ 两处口径不同源 → 「声称 vs 实测」变成两套口径互相比（假绿）",
    file: "tools/docnums.js",
    // ⚠️ **r36 换靶（实现搬家）**：`countFiles` 的唯一实现已从 `tools/selfcheck.js` 搬进
    //   `tools/docnums.js`（基线表口径执行器 `measureSpec` 委托给它）→ 原靶已不存在。
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r35 · 微信开发者工具的本地产物必须被排除」那条红
    //   （它把 `countFiles` 实现**单独截出来**再查排除表达式有没有用共享的 TOOL_ARTIFACTS）。
    //   ⚠️ **归属不会被抢占**：DoD 103 守卫判「文档数字 vs 实测」——本变异**不改变副本里的实测值**
    //   （副本里本来就没那文件）→ DoD 103 不红 ✓
    // ⚠️ **变异前后行数不变** ✓（替换表达式，不增删行）
    from: "      else if (!TOOL_ARTIFACTS.has(e.name)) n++;",
    to:   "      else if (!new Set([\"project.config.json\",\"project.private.config.json\"]).has(e.name)) n++;"
  },
  {
    id: "M361",
    desc: "共享层的**抽出计数**漏掉直填组（`direct`）→ 只说了「有效期到 2027 年 3 月 31 号」时判成「一个都没抽到」→ 谎报「没听出物品信息，请重录」",
    file: "prototype/core.js",
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r36 · 共享层的抽取器三件套」③（直填组抽出必须计入 `extracted`）
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "  if (o.direct) n++;",
    to:   "  // 变异：漏数直填组"
  },
  {
    id: "M362",
    desc: "规则兜底路径**不产出 `extracted` 计数** → 「抽到了但表单里已有值」被误判成「一个都没抽到」→ 谎报「没听出物品信息」（r36 实测真 bug）",
    file: "prototype/core.js",
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r36 · 原型侧的结果分类必须是五类」②（兜底路径抽到了 → 必须 `no_field`）
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "  // ⚠️ **产出「抽到了几个」**（`countExtracted`）—— 五类判定靠它区分\n  //   「抽到了但表单里已有值」（`no_field`）与「一个都没抽到」（`not_extracted`）。\n  out.extracted = countExtracted(out);",
    to:   "  // ⚠️ **产出「抽到了几个」**（`countExtracted`）—— 五类判定靠它区分\n  //   「抽到了但表单里已有值」（`no_field`）与「一个都没抽到」（`not_extracted`）。\n  out.extracted = 0;   // 变异：规则兜底不产出计数"
  },
  {
    id: "M363",
    desc: "大模型归一器**不产出 `extracted` 计数** → 主路径抽到字段也被判成「一个都没抽到」",
    file: "prototype/core.js",
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r36 · 共享层的抽取器三件套」①（归一器必须产出 `extracted` 计数 = 3）
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "  //    ⚠️ **计数只有一份实现**（`countExtracted`）—— 三个产出者各数各的必然漂（r36）。\n  out.extracted = countExtracted(out);",
    to:   "  //    ⚠️ **计数只有一份实现**（`countExtracted`）—— 三个产出者各数各的必然漂（r36）。\n  out.extracted = 0;   // 变异：归一器不产出计数"
  },
  {
    id: "M364",
    desc: "合并器**不产出 `extracted` 计数** → 合并结果（五类判定的输入）没有计数 → 恒判成「一个都没抽到」",
    file: "prototype/core.js",
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r36 · 共享层的抽取器三件套」①（合并器必须产出 `extracted` 计数 = 3）
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "  // 抽出计数（合并后的实际抽出数）—— ⚠️ **同一个 `countExtracted`**（不另数一遍）\n  out.extracted = countExtracted(out);",
    to:   "  // 抽出计数（合并后的实际抽出数）—— ⚠️ **同一个 `countExtracted`**（不另数一遍）\n  out.extracted = 0;   // 变异：合并器不产出计数"
  },
  {
    id: "M365",
    desc: "五类判定**用「填进去几个」倒推「抽到了没」**（`no_field` 变成不可达）→ 表单已填满时谎报「没听出物品信息」",
    file: "prototype/core.js",
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r36 · 共享层的抽取器三件套」⑤ + 「r36 · 原型侧的结果分类必须是五类」②
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "  if (n > 0) return \"filled\";\n  // ⚠️ **先判「抽到了没」** —— 一个都没抽到 → `not_extracted`（不是「表单里已经有了」）\n  if (extracted <= 0) return \"not_extracted\";",
    to:   "  if (n > 0) return \"filled\";\n  // ⚠️ **先判「抽到了没」** —— 一个都没抽到 → `not_extracted`（不是「表单里已经有了」）\n  if (n === 0) return \"not_extracted\";   // 变异：用「填进去几个」倒推「抽到了没」"
  },
  {
    id: "M366",
    desc: "五类判定把「一个都没抽到」判成 `no_field` → 谎报「识别到的内容表单里已经有了」→ 用户以为重复录入 → **不会重录**（字段还是空的）",
    file: "prototype/core.js",
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r36 · 共享层的抽取器三件套」⑤ + 「r36 · 原型侧的结果分类必须是五类」③
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "  if (extracted <= 0) return \"not_extracted\";",
    to:   "  if (extracted <= 0) return \"no_field\";   // 变异：谎报「表单里已经有了」"
  },
  {
    id: "M367",
    desc: "抽取成功后**上报两次**（先按兜底结算一次、再按合并结算一次）→ 后台看到**两条 `result` 不同的同一次尝试**，且第二条的 `filled` 只数「第二次新填的」→ 计数偏小（r36 实测真 bug）",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「r36 · 一次尝试只上报 1 次 + 抽取失败静默兜底」①（恰好 1 次）
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "      settle(core.mergeExtracted(core.normalizeExtracted(r && r.raw), fallback));\n    }).catch(function(err){\n      // ⚠️ **静默兜底**（r36）：抽取失败**不上报 error**（ASR 已成功，识别没失败）",
    to:   "      settle(fallback); settle(core.mergeExtracted(core.normalizeExtracted(r && r.raw), fallback));\n    }).catch(function(err){\n      // ⚠️ **静默兜底**（r36）：抽取失败**不上报 error**（ASR 已成功，识别没失败）"
  },
  {
    id: "M368",
    desc: "抽取失败时**多报一次 `error`** → 两次上报，且谎报「识别失败」（ASR 已成功 → 识别没失败）→ 用户以为服务坏了、放弃语音通道",
    file: "miniprogram/pages/add/index.js",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「r36 · 一次尝试只上报 1 次 + 抽取失败静默兜底」①②（恰好 1 次 + 不得上报 error）
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "      // ⚠️ **静默兜底**（r36）：抽取失败**不上报 error**（ASR 已成功，识别没失败）\n      //   → 回落规则解析器的结果并**上报 1 次**（分类按兜底结果算，不谎报）。\n      //   保留 `err` 变量引用是为了将来加诊断埋点时不被 lint 判为未使用。\n      void err;\n      settle(fallback);",
    to:   "      // ⚠️ **静默兜底**（r36）：抽取失败**不上报 error**（ASR 已成功，识别没失败）\n      //   → 回落规则解析器的结果并**上报 1 次**（分类按兜底结果算，不谎报）。\n      //   保留 `err` 变量引用是为了将来加诊断埋点时不被 lint 判为未使用。\n      void err;\n      self.reportVoice(\"error\", \"unknown\", text, duration, 0); settle(fallback);"
  },
  {
    id: "M369",
    desc: "语义抽取请求**去掉超时上限** → wx.request 默认等 60 秒 → 网络不通时用户干等一分钟才看到回填（兜底迟迟不接管）",
    file: "miniprogram/utils/ai.js",
    // ⚠️ **归属核对**：谁会先抓到它？——第四闸「r36 · 抽取请求必须带超时上限」（静态守卫，绑在**抽取那一次请求**上）
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "      timeout: EXTRACT_TIMEOUT,",
    to:   "      // 变异：去掉超时上限"
  },
  {
    id: "M370",
    desc: "原型的语音结果浮层把 `not_extracted` 说成「**没听清**」→ 谎报失败（识别是成功的）→ 用户以为要重录一遍",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r29 · 语音 / OCR 结果文案必须逐字等于 PRD §5.2 F2.7.4 ④ 的写死文案」（原型侧，绑在浮层分支上）
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "         : ((v.result === \"not_extracted\") ? \"没听出物品信息，请换个说法或手填\"",
    to:   "         : ((v.result === \"not_extracted\") ? \"没听清，请手填\"   // 变异：谎报「没听清」"
  },
  {
    id: "M371",
    desc: "原型的语音识别**退回旧的三值判定**（`filled` / `no_field` / `empty`）→ 第五类 `not_extracted` 落进「没听清」→ 走查看到的现象与真机不一样",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：谁会先抓到它？——自检「r36 · 原型侧的结果分类必须是五类」③（一个都没抽到 → 必须 `not_extracted`）
    //   ⚠️ **归属不会被抢占**：该断言判的是**行为/文案**，不判行数、不判文档数字 → 别的断言不抢。
    // ⚠️ **变异前后行数不变** ✓
    from: "  const result = classifyVoiceResult(parsed, filled, !!text);\n  if (s){ s.stage = \"done\"; s.text = text; s.parsed = parsed; s.filled = filled.length; s.result = result; }",
    to:   "  const result = filled.length ? \"filled\" : (text ? \"no_field\" : \"empty\");   // 变异：退回旧三值判定\n  if (s){ s.stage = \"done\"; s.text = text; s.parsed = parsed; s.filled = filled.length; s.result = result; }"
  },
  /* =====================================================================================
   * r41 · **百宝箱模块的第一批变异覆盖**（此前 kit 模块**一条变异都没有** ——
   *   r39 把百宝箱落地时只加了 L1 单测 + 对拍，**没进变异清单** →
   *   变异闸是本项目**专治假绿**的主机制，模块不在清单里 = 该模块的「假绿」没人抓。
   *   ⚠️ **每条都必须有明确的「谁会抓到它」**（否则就是一条自己都抓不到自己的变异 = 恒真）。
   *   ⚠️ **变异前后行数不变** ✓（kit.js / calc.js / calc.wxml 的行数都不是登记项，
   *      但改行数会让「文档数字对账」那条**因错误的理由**变红 → 归属会被抢占）。
   * ===================================================================================== */
  {
    id: "M373",
    desc: "定投**退回 r/12 的线性近似**（不用几何月率）→ 系统性高估收益（12%/1 年：12682.50 vs 12646.50）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 108①（几何月率的终值必须**明显低于**线性近似，差 > 30 元）
    from: "  // ⚠️ **几何月率**（(1+r)^(1/12) − 1），不是 r/12 的线性近似 —— 后者会系统性高估收益\n  const i = Math.pow(1 + r / 100, 1 / 12) - 1;",
    to:   "  // 变异：退回 r/12 的线性近似（系统性高估收益）\n  const i = (r / 100) / 12;"
  },
  {
    id: "M374",
    desc: "房贷**末期不再一次结清尾差**（每期都还固定月供）→ 期末剩余本金不为 0（实测残差 1e-9~1e-8）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 108②（期末剩余本金必须**精确为 0**，阈值 1e-12）
    //   ⚠️ **松阈值抓不到它** —— 残差是 1e-9~1e-8 量级，用 1e-6 照样绿 → 判据必须够严。
    from: "      const pay = (k === n) ? (remain + interest) : monthly;",
    to:   "      const pay = monthly;   // 变异：末期不结清尾差"
  },
  {
    id: "M375",
    desc: "房贷**越界不拦**（贷款额 ≤ 0 也出方案）→ 界面给出一份「0 元贷款」的月供 = 用户以为是自己的错",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 108②c（越界必须返回 null）
    from: "  if (P <= 0 || y < MORTGAGE_MIN_YEARS || y > MORTGAGE_MAX_YEARS) return null;",
    to:   "  if (y < MORTGAGE_MIN_YEARS || y > MORTGAGE_MAX_YEARS) return null;   // 变异：贷款额 ≤ 0 不拦"
  },
  {
    id: "M376",
    desc: "房贷目录项的 **mode 指错**（指向 bmi）→ 点「房贷计算」进去是 BMI 界面 = 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：第四闸 DoD 108①（目录项必须 route=calc 且 mode=自身 id）
    from: "  { id:\"mortgage\",  cat:\"calc\",    route:\"calc\",    mode:\"mortgage\",  status:\"live\" },",
    to:   "  { id:\"mortgage\",  cat:\"calc\",    route:\"calc\",    mode:\"bmi\",       status:\"live\" },   // 变异：mode 指错"
  },
  {
    id: "M377",
    desc: "房贷**去掉 0% 利率的退化分支**（i=0 不再退化成 P/n）→ 除零 → 月供变成 NaN",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 108②b（0% 利率必须退化成 P/n，总利息 0）
    from: "    const monthly = (i === 0) ? P / n : P * i * Math.pow(1 + i, n) / (Math.pow(1 + i, n) - 1);",
    to:   "    const monthly = P * i * Math.pow(1 + i, n) / (Math.pow(1 + i, n) - 1);   // 变异：去掉 0% 退化分支"
  },
  {
    id: "M378",
    desc: "计算页**房贷分支的条件写错** → 目录里点「房贷计算」进去是**空白页**（页面看起来有了、其实没接上）",
    file: "miniprogram/pages/kit/calc.wxml",
    // ⚠️ **归属核对**：第四闸 DoD 108②（WXML 必须有 mortgage / invest 两个分支）
    from: "  <block wx:if=\"{{mode === 'mortgage'}}\">",
    to:   "  <block wx:if=\"{{mode === 'mortgageXYZ'}}\">   <!-- 变异：分支条件写错 → 点进去是空白页 -->"
  },
  {
    id: "M379",
    desc: "计算页的越界提示**写死另一套边界数**（30）→ L1 改了边界，提示与实际校验对不上 → 用户照着提示改还是被拒",
    file: "miniprogram/pages/kit/calc.js",
    // ⚠️ **归属核对**：第四闸 DoD 108③ + 自检侧 DoD 108③（提示必须由 **L1 的边界常量**拼）
    from: "          min: kit.MORTGAGE_MIN_YEARS, max: kit.MORTGAGE_MAX_YEARS, rate: kit.MORTGAGE_MAX_RATE",
    to:   "          min: 1, max: 50, rate: 30   // 变异：写死另一套边界数"
  },
  /* ---------- r42 · 二期第二批（证件照族） ----------
   * ⚠️ **为什么这批必须有**：证件照族的判据（像素换算 / 裁切 / 替换 / 排版）全在 L1 →
   *   **关键公式 / 边界要在自检或第四闸里也有一份**，不能只活在单测里。
   *   ⚠️ **口径要说准（2026-10-25 更正）**：变异闸对**打到小程序端 / PRD / 文档数字类文件**的变异
   *   会跑**第四闸**，而**第四闸里有一条断言会跑 `node --test miniprogram/tests/`**（minicheck.js 第 325 行）
   *   → L1 单测对**这类**变异**有效**；
   *   但对**只打到原型侧**（`prototype/**`、非 PRD 的 `docs/**`）的变异**只跑自检**
   *   → **跑不到 L1 单测** → 只活在单测里的判据对那类变异**无效**。
   *   → 所以下面每条都写了「谁会抓到它」，且尽量落在**自检或第四闸**能验到的地方。 */
  {
    id: "M380",
    desc: "证件照 mm→px **偷偷用 150dpi 冒充 300dpi** → 尺寸表算出的像素全错（25mm 变 148px）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 109②（mmToPx(25) 必须精确等于 295）
    from: "  return mmToPxAt(mm, PHOTO_DPI);",
    to:   "  return mmToPxAt(mm, PHOTO_SHEET_DPI);   // 变异：偷偷换成 150dpi"
  },
  {
    id: "M381",
    desc: "cover 裁切**退化成拉伸**（直接返回整张源图）→ 人被拉变形 = 证件照作废",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 109①（裁切区宽必须精确等于 714.2857142857143，且 ≠ 源宽 1000）
    from: "  const cw = dw / scale, ch = dh / scale;     // 裁切区在源图上的尺寸",
    to:   "  const cw = sw, ch = sh;   // 变异：退化成拉伸（不裁切）"
  },
  {
    id: "M382",
    desc: "底色替换**去掉容差判定**（无条件全替换）→ 连人像一起换掉 = 证件照报废",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 109③（与背景色相差过大的像素不得被误改：replaced 必须为 0）
    from: "    if (d <= tol){",
    to:   "    if (d <= 9999){   // 变异：去掉容差判定，全替换"
  },
  {
    id: "M383",
    desc: "底色替换**去掉羽化带**（混合分支永不执行）→ 人像边缘出现硬锯齿",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 109④（羽化带必须线性过渡：像素 12 → 134，blended = 1）
    from: "    } else if (d <= tol + feather){",
    to:   "    } else if (false){   // 变异：去掉羽化带"
  },
  {
    id: "M384",
    desc: "背景色估计**从「中位色」改成「均值」** → 边缘压着人像时把背景估偏 → 换底色换不干净",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 109⑤（左边一整列压深色时，估出来必须精确等于 200；
    //   均值会得 (6×20+10×200)/16 = 133）
    from: "  const med = function(arr){\n    const s = arr.slice().sort(function(a, b){ return a - b; });\n    return s[Math.floor(s.length / 2)];\n  };",
    to:   "  const med = function(arr){\n    let t = 0; for (const v of arr) t += v;\n    return Math.round(t / arr.length);   // 变异：均值代替中位色\n  };"
  },
  {
    id: "M385",
    desc: "相纸排版**用 300dpi 算相纸**（A4 → 2480×3508）→ 画布内存 ≈70MB → 小程序端白屏",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 109⑥（A4 导出画布必须精确 1240×1754；300dpi 会得 2480×3508）
    from: "  const sheetW = mmToPxAt(paper.mmW, PHOTO_SHEET_DPI);",
    to:   "  const sheetW = mmToPxAt(paper.mmW, PHOTO_DPI);   // 变异：相纸用 300dpi"
  },
  {
    id: "M386",
    desc: "相纸排版的列数**用 ceil 代替 floor**（多排一列）→ 张数算错 → 白跑一趟打印",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 109⑥（五寸排一寸必须 5×2 = 10 张；ceil 会得 6 列 = 12 张）
    from: "  const cols = Math.max(0, Math.floor((W + gap) / (pw + gap)));",
    to:   "  const cols = Math.max(0, Math.ceil((W + gap) / (pw + gap)));   // 变异：ceil 代替 floor"
  },
  {
    id: "M387",
    desc: "证件照目录项的 **mode 指错**（指向 print）→ 点「证件照换底色」进去是排版界面 = 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：第四闸 DoD 109①（两个目录项的 mode 必须是 bgcolor / print）
    from: "  { id:\"photo\",     cat:\"image\",   route:\"photo\",   mode:\"bgcolor\",   status:\"live\" },",
    to:   "  { id:\"photo\",     cat:\"image\",   route:\"photo\",   mode:\"print\",     status:\"live\" },   // 变异：mode 指错"
  },
  {
    id: "M388",
    desc: "证件照页把「背景可能不是纯色」的判据**写死 0.3**（不用 L1 常量）→ L1 改阈值页面没改 → 提示与实际对不上",
    file: "miniprogram/pages/kit/photo.js",
    // ⚠️ **归属核对**：第四闸 DoD 109④（必须用 L1 的 PHOTO_BG_MIN_RATIO 判「比例过低」）
    from: "    const low = res.ratio < kit.PHOTO_BG_MIN_RATIO;",
    to:   "    const low = res.ratio < 0.3;   // 变异：写死另一个阈值"
  },
  {
    id: "M389",
    desc: "羽化带边缘（k=0）的像素**计了分却没改** → 报出来的替换比例被高估 = 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检侧 DoD 109④（羽化带边缘 k=0 → blended 必须为 0、ratio 必须为 0）
    from: "      if (k <= 0) continue;\n      data[p] = Math.round(data[p] + (to.r - data[p]) * k);",
    to:   "      data[p] = Math.round(data[p] + (to.r - data[p]) * k);   // 变异：k=0 也计分"
  },
  {
    id: "M390",
    desc: "图片页**回到「initCanvas 后直接 return」** → 首次选图时解码不执行 → **预览一片空白**",
    file: "miniprogram/pages/kit/img.js",
    // ⚠️ **归属核对**：第四闸 DoD 109⑨（三张图片页都不得用这个写法；必须把解码放进 initCanvas 的回调）
    from: "      this.initCanvas(function(ok){ if (ok) decode(); else failed(); });\n      return;",
    to:   "      this.initCanvas();\n      return;"
  },
  {
    id: "M391",
    desc: "证件照页的输入框**删掉热区声明**（`height:88rpx` 只剩注释里那一句）→ 渲染只有 ≈29px → 点不中",
    file: "miniprogram/pages/kit/photo.wxss",
    // ⚠️ **归属核对**：第四闸 DoD 109⑦（`.input` 规则里必须显式声明 height:88rpx）
    //   ⚠️ **这条专治「整份 WXSS 里搜 height:88rpx」** —— 同一份 WXSS 里 `.chip.sm` 写着
    //   `min-height:88rpx`（**子串命中**）→ 旧判据下把 `.input` 的热区声明删掉**照样绿**
    //   （恒真的假绿）→ 现在判据限定在 `.input` 规则内、且 `min-` 前缀不算数。
    from: "  flex:1; height:44px; text-align:right; font-size:30rpx; color:#29251f;",
    to:   "  flex:1; text-align:right; font-size:30rpx; color:#29251f;   // 变异：删掉热区声明（注释里还留着）"
  },
  /* ---------------- r43 · 二期第三批（拼豆图纸）---------------- */
  {
    id: "M392",
    desc: "拼豆色卡**少一色**（A 系删掉最后一个 hex）→ 220 色 → 色卡与一手来源对不上",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110①（色卡必须 221 条 + 各系色数 A26… + 校验和 1644299012）
    from: "FFE395,F4F57D,E6C9B7,F7F8A2,FFD67D,FFC830",
    to:   "FFE395,F4F57D,E6C9B7,F7F8A2,FFD67D"
  },
  {
    id: "M393",
    desc: "色卡里 A1 的 hex **转录错一个字符**（FAF4C8 → FAF4C9）→ 用户拼出来的浅黄对不上色卡",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110①（FNV-1a 校验和 1644299012 + A1/H7/M15/C5/F15 抽查）
    from: "FAF4C8,FFFFD5",
    to:   "FAF4C9,FFFFD5"
  },
  {
    id: "M394",
    desc: "最近色匹配**退化成「永远返回第一个色」** → 整张图纸只有一个颜色",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110⑩（221 个色必须各自匹配回自己）
    from: "if (d < bd){ bd = d; best = i; }",
    to:   "if (d < bd){ bd = d; best = 0; }   // 变异：永远返回第一个色"
  },
  {
    id: "M395",
    desc: "色差**退化成只比亮度分量**（ΔE76 → |ΔL|）→ 亮度几乎相同的红与绿被当成同一个色",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110⑫（B8 绿 / F2 红：|ΔL| ≈ 0.11 但 ΔE 必须 > 50）
    from: "return Math.sqrt(dl * dl + da * da + db * db);",
    to:   "return Math.abs(dl);   // 变异：只比亮度"
  },
  {
    id: "M396",
    desc: "用色收敛的合并上限**放宽到 200** → 明显不同的两种色被硬并成一种 → 拼出来颜色不对",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110⑫（A1 浅黄 / H7 黑 + 上限 1 → 必须 excess=1，不许硬并）
    from: "const BEAD_MERGE_DELTA = 10;",
    to:   "const BEAD_MERGE_DELTA = 200;   // 变异：放宽到什么都并"
  },
  {
    id: "M397",
    desc: "用色超限且合并不了时**不上报 excess** → 界面说「共 8 色」而实际要 30 色 = 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110⑫（excess 必须为 1）
    from: "excess: Math.max(0, legend.length - limit)",
    to:   "excess: 0   // 变异：超限也不说"
  },
  {
    id: "M398",
    desc: "图纸短边格数**用 floor 代替 round** → 1000×500 的图从 15 格变成 14 格 → 图纸比例不对",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110⑩（1000×500@29 → {cols:29, rows:15}）
    from: "if (w >= h) return { cols: mi, rows: Math.max(1, Math.round(mi * h / w)) };",
    to:   "if (w >= h) return { cols: mi, rows: Math.max(1, Math.floor(mi * h / w)) };   // 变异：floor 代替 round"
  },
  {
    id: "M399",
    desc: "sRGB → Lab 的换算**退化成直接返回 RGB** → 算的不是色差 → 配色整体失真",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110⑩（221 个色必须各自匹配回自己）
    from: "return [116 * y - 16, 500 * (x - y), 200 * (y - z)];",
    to:   "return [r, g, b];   // 变异：Lab 退化成原始 RGB"
  },
  {
    id: "M400",
    desc: "图例**同用量时的排序反了** → 同一张图两次生成的色号顺序不一致 → 用户对不上哪一行",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110⑫（等用量时 A1 必须先于 H7）
    from: "legend.sort(function(x, y){ return (y.count - x.count) || (x.i - y.i); });",
    to:   "legend.sort(function(x, y){ return (y.count - x.count) || (y.i - x.i); });   // 变异：同用量按色卡下标降序"
  },
  {
    id: "M401",
    desc: "拼豆页**自带一份色卡表**（复制几个 hex 到页面）→ 与 L1 两套真相 → 色号迟早对不上",
    file: "miniprogram/pages/kit/beads.js",
    // ⚠️ **归属核对**：第四闸 DoD 110③（页面不得自带色卡表）
    from: "const PREVIEW_MAX_W = 320;",
    to:   "const PREVIEW_MAX_W = 320;\n/** 变异：页面自带一份色卡表 */\nconst PAGE_PALETTE = [\"FAF4C8\", \"FFFFD5\"];"
  },
  {
    id: "M402",
    desc: "拼豆页**不按采样块缩放**（block 写死 1）→ 原图千万像素逐像素处理 → 界面卡死",
    file: "miniprogram/pages/kit/beads.js",
    // ⚠️ **归属核对**：第四闸 DoD 110④（必须用 L1 的 BEAD_SAMPLE_BLOCK 缩放）
    from: "const block = kit.BEAD_SAMPLE_BLOCK;",
    to:   "const block = 1;   // 变异：不按采样块缩放"
  },
  {
    id: "M403",
    desc: "拼豆页**不把 L1 的 excess 显示出来** → 超限也不说 = 界面说谎",
    file: "miniprogram/pages/kit/beads.js",
    // ⚠️ **归属核对**：第四闸 DoD 110⑤（判据是 `\\.excess\\b` —— 不能被属性名 excessText 顶替）
    from: "excessText: pat.excess ? i18n.fmt(L.beads.excessText, { n: pat.excess }) : \"\",",
    to:   "excessText: \"\",   // 变异：超限也不上报"
  },
  {
    id: "M404",
    desc: "拼豆页文案**不说清是哪一家的色号**（删掉 Mard）→ 用户拿 Perler 豆子照着 Mard 色号去买 → 买不到",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：自检 DoD 110② + 第四闸 DoD 110⑥（brandNote 必须含 Mard）
    from: "brandNote: \"色号是 Mard 的（A~M 九系共 221 色）。Perler / Hama 是另一套色号，别照着这个买。\",",
    to:   "brandNote: \"色号共 221 色。Perler / Hama 是另一套色号，别照着这个买。\","
  },
  {
    id: "M405",
    desc: "拼豆页文案**不写明配色用的是 ΔE76** → 用户不知道拿到的是什么（ΔE76 与 CIEDE2000 会选到不同色号）",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：自检 DoD 110⑦ + 第四闸 DoD 110⑦（deltaNote 必须含 ΔE76）
    from: "deltaNote: \"配色按 Lab ΔE76 取最近色（不是 CIEDE2000）—— 两种算法会选到不同色号。\",",
    to:   "deltaNote: \"配色按最近色取（不是 CIEDE2000）—— 两种算法会选到不同色号。\","
  },
  {
    id: "M406",
    desc: "拼豆页文案**报出成品物理尺寸**（14.5cm）→ 珠径归属各来源说法不一 → 尺寸可能直接是错的",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：自检 DoD 110③ + 第四闸 DoD 110⑧（不得出现毫米/厘米/mm/cm）
    from: "sizeText: \"图纸 {cols} × {rows} 格 · 共 {total} 颗\",",
    to:   "sizeText: \"图纸 {cols} × {rows} 格 · 共 {total} 颗（约 14.5cm）\","
  },
  {
    id: "M407",
    desc: "拼豆目录项的 **mode 指错**（pattern → preview）→ 目录项与页面行为对不上",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110⑨ + 第四闸 DoD 110①（mode 必须是 pattern）
    from: "{ id:\"beads\",     cat:\"image\",   route:\"beads\",   mode:\"pattern\",   status:\"live\" },",
    to:   "{ id:\"beads\",     cat:\"image\",   route:\"beads\",   mode:\"preview\",   status:\"live\" },   // 变异：mode 指错"
  },
  {
    id: "M408",
    desc: "拼豆页**不用 L1 的色卡**（自己造一个色号对象）→ 色号与色卡对不上 = 界面说谎",
    file: "miniprogram/pages/kit/beads.js",
    // ⚠️ **归属核对**：自检 DoD 110④ + 第四闸 DoD 110②（页面必须走 kit.BEAD_PALETTE）
    //   ⚠️ **两处都要改**（预览图例 + 导出图例）→ 用 `all: true` 一次替换两处。
    all: true,
    from: "const p = kit.BEAD_PALETTE[idx];",
    to:   "const p = { id:\"X\", s:\"X\", hex:\"#FFFFFF\" };   // 变异：页面自建色号"
  },
  {
    id: "M409",
    desc: "拼豆页 WXML **删掉导出按钮的 bindtap** → 按钮点了没反应（JS 里的 onSave 还在 → 旧判据照样绿）",
    file: "miniprogram/pages/kit/beads.wxml",
    // ⚠️ **归属核对**：第四闸 DoD 110⑩（WXML 里必须有 onSave —— 不能只看 JS）
    from: "<view class=\"btn-primary\" bindtap=\"onSave\">{{L.beads.save}}</view>",
    to:   "<view class=\"btn-primary\">{{L.beads.save}}</view>   <!-- 变异：删掉 bindtap -->"
  },
  {
    id: "M410",
    desc: "拼豆页输入框**删掉热区声明**（height:88rpx）→ 渲染只有 ≈29px → 点不中",
    file: "miniprogram/pages/kit/beads.wxss",
    // ⚠️ **归属核对**：第四闸 DoD 110⑪（`.input` 规则内必须显式声明 height:88rpx）
    from: "  flex:1; height:44px; text-align:right; font-size:30rpx; color:#29251f;",
    to:   "  flex:1; text-align:right; font-size:30rpx; color:#29251f;   /* 变异：删掉热区声明 */"
  },
  {
    id: "M411",
    desc: "拼豆页**引入识别/模型模块**（ai.js）→ 破坏「零后端零模型」铁律",
    file: "miniprogram/pages/kit/beads.js",
    // ⚠️ **归属核对**：第四闸 DoD 110⑬（不得引入 ai.js）
    from: "const kitimg = require(\"../../utils/kit-img.js\");",
    to:   "const kitimg = require(\"../../utils/kit-img.js\");\nconst ai = require(\"../../utils/ai.js\");   // 变异：引入模型依赖"
  },
  {
    id: "M412",
    desc: "app.json **删掉拼豆页路由** → 目录项点进去就是「页面不存在」",
    file: "miniprogram/app.json",
    // ⚠️ **归属核对**：自检 DoD 110⑨ + 第四闸 DoD 110⑫（A1 也会红）
    // ⚠️ **必须连前一项的尾逗号一起删** —— 只删 beads 那一行 → photo 变成数组末项却还留着逗号
    //   → app.json 直接**不是合法 JSON** → 闸门是**靠 JSON.parse 崩溃**抓到的，
    //   **不是**靠 A1 / DoD 110⑨ 守卫抓到的 → 目标守卫被删掉或写坏时，这条变异照样「被抓到」
    //   → 闸门照样绿 = **对该守卫没有区分力的假绿**（实测：r43 权威轮就是这样混进去的）。
    //   → 改成「删 beads + 删 photo 的尾逗号」→ JSON 仍然合法 → 只剩守卫能抓到它。
    // ⚠️ **r47 / r56 更新锚点**：后面新增了 `pages/kit/kinship` → 尾项又变了；
    //   r56 再新增 6 条瘦了么路由 → 尾项变成 `pages/weight/settings` → 锚点再变一次。
    //   → from 必须带上 kinship 那一行，to 也要把 kinship 留在末尾（JSON 仍合法）。
    from: "    \"pages/kit/photo\",\n    \"pages/kit/beads\",\n    \"pages/kit/devtool\",\n    \"pages/kit/qrcode\",\n    \"pages/kit/kinship\",\n    \"pages/kit/lunar\",\n    \"pages/weight/index\",\n    \"pages/weight/add\",\n    \"pages/weight/stats\",\n    \"pages/weight/list\",\n    \"pages/weight/detail\",\n    \"pages/weight/settings\",\n    \"pages/weight/voice\",\n",
    to:   "    \"pages/kit/photo\",\n    \"pages/kit/devtool\",\n    \"pages/kit/qrcode\",\n    \"pages/kit/kinship\",\n    \"pages/kit/lunar\",\n    \"pages/weight/index\",\n    \"pages/weight/add\",\n    \"pages/weight/stats\",\n    \"pages/weight/list\",\n    \"pages/weight/detail\",\n    \"pages/weight/settings\",\n    \"pages/weight/voice\",\n"
  },
  {
    id: "M413",
    desc: "拼豆页文案**少一个色系名**（大地色没了）→ 那一系的色块没有名字 → 界面缺一块",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：自检 DoD 110⑧ + 第四闸 DoD 110⑨（9 个色系名必须给全）
    from: "        F: \"红\", G: \"棕肤\", H: \"黑白\", M: \"大地\"",
    to:   "        F: \"红\", G: \"棕肤\", H: \"黑白\""
  },
  {
    id: "M414",
    desc: "拼豆页**自己写死用色上限区间**（不用 L1 的 beadColorLimit）→ 两套真相；且清空输入按 0 色跑 → 整张图塌成 1 色",
    file: "miniprogram/pages/kit/beads.js",
    // ⚠️ **归属核对**：自检 DoD 110⑬ + 第四闸 DoD 110⑭（页面必须走 kit.beadColorLimit，
    //   且不得自己出现 BEAD_MIN_COLORS / BEAD_MAX_COLORS）
    from: "    const limit = kit.beadColorLimit(this.data.maxColors);",
    to:   "    const limit = Math.min(60, Math.max(4, Number(this.data.maxColors) || 20));   // 变异：页面自己写死区间"
  },
  {
    id: "M415",
    desc: "用色上限归一化**不把 0 当作「清空输入」**（不回落默认）→ 清空后按 4 色跑（而不是默认 20 色）= 界面说的和跑的不是一回事",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 110⑬（beadColorLimit(0) 必须等于默认上限）+ L1 单测
    from: "  if (!isFinite(n) || n < 1) return BEAD_DEFAULT_MAX_COLORS;",
    to:   "  if (!isFinite(n)) return BEAD_DEFAULT_MAX_COLORS;   // 变异：0 不回落默认"
  },

  /* ========================================================================
   * r45 · 二期第四批：开发者工具族（DoD 111）
   * ========================================================================
   * ⚠️ **每条都必须写明「谁会抓到它」** —— 写不出这句话 = 这条变异自己都抓不到自己。
   * ⚠️ **产物必须仍是合法语法 / 合法 JSON** —— 否则闸门是**靠崩溃**抓到的
   *   （= 对目标守卫零区分力的假绿，r44 已把这类单列成「变异坏了」账）。
   * ⚠️ **判据必须能区分两种实现** —— 例如 M425（日/周取「或」改成「且」）：
   *   首命中会从「周五 11-17」变成「13 号」→ 断言必须会红。
   */

  /* ---------------- L1 语义层（miniprogram/utils/kit.js） ---------------- */
  {
    id: "M416",
    desc: "JSON **压缩失效**（spaces=0 也按 2 空格展开）→ 用户点了「压成一行」却拿到一坨带缩进的文本",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111②（spaces:0 → 一行）+ L1 单测「JSON 格式化：2 空格（缺省）/ 0 空格（压缩）/ 4 空格」
    from: "    out = (sp === 0) ? JSON.stringify(val) : JSON.stringify(val, null, sp);",
    to:   "    out = JSON.stringify(val, null, sp === 0 ? 2 : sp);   // 变异：压缩失效"
  },
  {
    id: "M417",
    desc: "JSON 解析失败**不给位置**（pos 恒 -1 → 行列恒 0）→ 界面只说「格式有误」，用户自己数行",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111②（line>0 且 col>0）+ L1 单测「JSON 错误行列 == V8 自己报的」
    from: "    const pos = devJsonPos(e && e.message);",
    to:   "    const pos = -1;   // 变异：不给位置"
  },
  {
    id: "M418",
    desc: "Base64 编码**不把孤立代理换成 U+FFFD** → 产出 CESU-8（非法 UTF-8）→ 解码端认不出 = 跨端不一致",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1 单测「Base64：孤立代理 → U+FFFD（不能产出 CESU-8）」（== Buffer.from(\"\\uFFFD\")）
    //   ⚠️ 自检 DoD 111③ **抓不到这条**（它没测孤立代理）→ 只有 L1 单测有区分力
    from: "    if (cp >= 0xD800 && cp <= 0xDFFF) cp = 0xFFFD;          // 孤立代理 → 替换字符",
    to:   "    // 变异：孤立代理不替换（→ CESU-8，非法 UTF-8）"
  },
  {
    id: "M419",
    desc: "Base64 解码**遇到非法 UTF-8 不报错**（返回空串当成功）→ 界面显示「解码成功但结果是空的」= 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111③（`//79` 必须报 E_B64_UTF8）+ L1 单测
    from: "  if (out === null) return { ok: false, err: DEV_B64_UTF8_ERR, out: \"\" };",
    to:   "  if (out === null) return { ok: true, out: \"\" };   // 变异：非法 UTF-8 不报错"
  },
  {
    id: "M420",
    desc: "URL 解码**遇到非法百分号序列不报错**（原样返回）→ 界面显示「解码成功」，其实根本没解",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111④（`%ZZ` 必须 ok:false）+ L1 单测
    from: "  try{ return { ok: true, out: decodeURIComponent(String(text == null ? \"\" : text)) }; }\n  catch(e){ return { ok: false, err: DEV_URL_ERR, out: \"\" }; }",
    to:   "  try{ return { ok: true, out: decodeURIComponent(String(text == null ? \"\" : text)) }; }\n  catch(e){ return { ok: true, out: String(text == null ? \"\" : text) }; }   // 变异：非法百分号不报错"
  },
  {
    id: "M421",
    desc: "query 解析**只取第一个参数**（其余的丢了）→ 界面显示的参数不完整 = 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111④（q45.items.length === 3）+ L1 单测「URL query：保序 + 重复键保留」
    from: "    const parts = qs.split(\"&\");",
    to:   "    const parts = qs.split(\"&\").slice(0, 1);   // 变异：只取第一个参数"
  },
  {
    id: "M422",
    desc: "时间戳**位数规则反了**（≤10 位按毫秒、>10 位按秒）→ 10 位秒戳被当成毫秒 → 显示成 1970 年",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111⑤（10 位按秒 / 13 位按毫秒）+ L1 单测
    from: "  else unit = (s.length <= 10) ? \"s\" : \"ms\";",
    to:   "  else unit = (s.length <= 10) ? \"ms\" : \"s\";   // 变异：位数规则反了"
  },
  {
    id: "M423",
    desc: "日期时间**不校验是否真实存在的日历日** → 2026-02-30 被静默滚到 3 月 2 日 = 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111⑤（2026-02-30 必须报错）+ L1 单测「不存在的日历日如实报错」
    from: "  if (probe.getUTCFullYear() !== y || probe.getUTCMonth() + 1 !== mo || probe.getUTCDate() !== da){\n    return { ok: false, err: DEV_TS_ERR, ms: 0, tzOffsetMinutes: tz };   // 2026-02-30 这类\n  }",
    to:   "  // 变异：不校验真实日历日（2026-02-30 静默滚到 3 月 2 日）"
  },
  {
    id: "M424",
    desc: "时间戳 → 墙上时间**忽略时区偏移** → 同一枚时间戳显示成别的时间（而且是不对的那个）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111⑤（UTC+8 → 2023-11-15 06:13:20）+ L1 单测
    from: "  const wall = new Date(n + tz * 60000);",
    to:   "  const wall = new Date(n);   // 变异：忽略时区偏移"
  },
  {
    id: "M425",
    desc: "Cron **日/周同时限定时取「且」**（crontab 标准语义是「或」）→ 算出来的下次运行时间不是用户要的那个",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111⑥（`0 0 13 * 5` → 11-17 周五）+ L1 单测「Cron：日/周同时限定取「或」」
    //   ⚠️ 这条是**最能区分两种实现**的变异：「或」→「且」→ 首命中从 11-17 变成 12-13 → 断言必红
    from: "    const dayOk = (p.domRestricted && p.dowRestricted) ? (domOk || dowOk) : (domOk && dowOk);",
    to:   "    const dayOk = domOk && dowOk;   // 变异：日/周取「且」（crontab 标准语义是「或」）"
  },
  {
    id: "M426",
    desc: "Cron 字段**越界不拦**（分钟 60 被接受）→ 算出乱七八糟的时间还不报错",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111⑥（`60 * * * *` 必须报错）+ L1 单测「Cron 解析：只支持 5 段 + 越界…」
    from: "    if (lo < def.min || hi > def.max || lo > hi) return null;",
    to:   "    if (lo > hi) return null;   // 变异：越界不拦"
  },
  {
    id: "M427",
    desc: "Cron **只支持 5 段的限制失效**（6 段也放行）→ 第 6 段被静默忽略 → 用户以为算的是带秒的 cron",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1 单测「Cron 解析：只支持 5 段 + 越界/反向区间/步长 0 一律报错」
    from: "  if (parts.length !== 5) return { ok: false, err: DEV_CRON_ERR, field: -1 };",
    to:   "  if (parts.length < 5) return { ok: false, err: DEV_CRON_ERR, field: -1 };   // 变异：6 段也放行"
  },
  {
    id: "M428",
    desc: "Cron **周 7 不归一到周日 0** → 写「每周日」永远算不出下次运行",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1 单测「Cron：取 N 次 + 周 7 == 周日（都归一到 0）」
    from: "    if (i === 4) arr = arr.map(function(v){ return (v === 7) ? 0 : v; });   // 7 = 周日 = 0",
    to:   "    // 变异：周 7 不归一（→ 写「周日」永远匹配不上）"
  },
  {
    id: "M429",
    desc: "颜色 **3 位 hex 不展开成 6 位**（#f00 → #F00）→ 取色器给的短写法定然解析不出来",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111⑦（`#f00` → `#FF0000`）+ L1 单测
    from: "    hex = (t.length === 3)\n      ? (\"#\" + t.charAt(0) + t.charAt(0) + t.charAt(1) + t.charAt(1) + t.charAt(2) + t.charAt(2))\n      : (\"#\" + t);",
    to:   "    hex = \"#\" + t;   // 变异：3 位 hex 不展开"
  },
  {
    id: "M430",
    desc: "颜色 **hex 不大写**（#ff0000）→ 同色在页面上一会儿大写一会儿小写 = 两套真相",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111⑦（`#f00` → `#FF0000`）+ L1 单测
    from: "  return { ok: true, hex: hex.toUpperCase(), rgb: rgb3, hsl: devRgbToHsl(rgb3[0], rgb3[1], rgb3[2]) };",
    to:   "  return { ok: true, hex: hex, rgb: rgb3, hsl: devRgbToHsl(rgb3[0], rgb3[1], rgb3[2]) };   // 变异：hex 不大写"
  },
  {
    id: "M431",
    desc: "颜色 → Mard 色号的 **ΔE76 写死 0** → 界面永远显示「色差 0.00」= 说谎（用户以为颜色完全一样）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111⑦（delta 必须 **> 0**）+ L1 单测「两个不同的非色卡色 → delta 必须互不相同」
    //   ⚠️ 判据写成 `delta >= 0` 的话这条会**漏网**（0 也满足）→ 必须用 `> 0`
    from: "  const delta = Math.sqrt(dl * dl + da * da + db * db);",
    to:   "  const delta = 0;   // 变异：ΔE76 写死 0"
  },
  {
    id: "M432",
    desc: "颜色**解析失败时猜一个黑色**（不报错）→ 用户输错却拿到一个「合法」结果 = 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111⑦（`zzz` 必须 ok:false）+ L1 单测
    from: "    } else {\n      return { ok: false, err: DEV_COLOR_ERR, hex: \"\", rgb: null, hsl: null };\n    }",
    to:   "    } else {\n      hex = \"#000000\";   // 变异：非法颜色猜一个黑色\n    }"
  },
  {
    id: "M433",
    desc: "颜色 → Mard 色号**总是返回第一个色号** → 用户看到的色号和颜色对不上 = 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1 单测「221 色逐色匹配回自己」（每色都要匹配回自己 → 只有第 1 个色能过）
    from: "  const idx = nearestBead(c.rgb[0], c.rgb[1], c.rgb[2]);",
    to:   "  const idx = 0;   // 变异：总是返回第一个色号"
  },
  {
    id: "M445",
    desc: "目录项 **colorconv 的 mode 写错**（color → colour）→ 目录页点进去落到错误的子工具",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 111① + 第四闸 DoD 111① + L1 单测（目录项 21 个 + 六个 dev 项在册）
    from: "  { id:\"colorconv\", cat:\"dev\",     route:\"devtool\", mode:\"color\",     status:\"live\" },",
    to:   "  { id:\"colorconv\", cat:\"dev\",     route:\"devtool\", mode:\"colour\",    status:\"live\" },"
  },

  /* ---------------- 页面层（miniprogram/pages/kit/devtool.js） ---------------- */
  {
    id: "M434",
    desc: "开发者工具页**自己 JSON.parse** → 页面与 L1 两套解析规则 → 同一份 JSON 两处结论不一致",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 111③（页面不得自己 JSON.parse）+ 自检 DoD 111⑧
    from: "    const r = kit.devJsonFormat(this.data.jsonText, { spaces: this.data.jsonSpaceValues[this.data.jsonSpaceIdx] });",
    to:   "    const r = (function(){ try{ var v = JSON.parse(this.data.jsonText); return { ok:true, out: JSON.stringify(v, null, 2) }; }catch(e){ return { ok:false, err:\"E_JSON\", out:\"\", line:1, col:1 }; } }).call(this);   // 变异：页面自己 JSON.parse"
  },
  {
    id: "M435",
    desc: "开发者工具页**直接用 btoa** → 跨端不一致（基础库 / Node / 浏览器三处给出不同答案）",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 111③（不得用 atob / btoa / TextEncoder）+ 自检 DoD 111⑧
    from: "    const r = kit.devBase64Encode(this.data.b64Text, { urlSafe: this.data.b64UrlSafe });",
    to:   "    const r = (function(){ try{ return { ok:true, out: btoa(this.data.b64Text) }; }catch(e){ return { ok:false, err:\"E_B64\", out:\"\" }; } }).call(this);   // 变异：页面自己用 btoa"
  },
  {
    id: "M436",
    desc: "开发者工具页**自己取设备时区** → 时间不可测、不可复现（换个设备结果就变）",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 111④（页面不得自己取设备时区）
    // ⚠️ **r45 修锚点**：页面后来把 `tz.opts` 显式传进去了 → 原锚点（`devFormatDateTime(r.ms)`）已不存在
    //   → 锚点失配 → 这条变异自 r45 起就是**死的**（零区分力）→ 修回真实调用形态。
    from: "      const f = kit.devFormatDateTime(r.ms, tz.opts);",
    to:   "      const f = kit.devFormatDateTime(r.ms, { tzOffsetMinutes: -new Date().getTimezoneOffset() });   // 变异：页面自己取设备时区"
  },
  {
    id: "M437",
    desc: "开发者工具页**不显示 Cron 的「或」语义** → 日与星期同时限定时用户以为算错了",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 111⑥（页面必须**用上** orNote；字典里有不算）
    // ⚠️ **r45 更新锚点**：说明位与错误位拆开后，这行变成了 `cronErr: "", cronNote: ...`
    // ⚠️ **r45 再修锚点**：后来这行又续上了 `, tzErr: tz.err,`（setData 拆成两行）
    //   → 原锚点（含行尾 `});`）已不存在 → **锚点失配 → 这条变异是死的**（零区分力）
    //   → 改成只锚住「cronNote 绑 orNote」这一小段（与行尾布局解耦 → 下轮再改 setData 也不会失配）
    from: "cronNote: both ? L.devtool.cron.orNote : \"\",",
    to:   "cronNote: \"\",   // 变异：不写明「或」语义"
  },
  {
    id: "M438",
    desc: "开发者工具页**不显示 JSON 出错的行列** → 用户只看到「格式有误」，得自己数行",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：占位符纪律守卫（`errPos` 的 {line}/{col} 占位符会没有调用点 → 守卫自己判红）
    from: "        jsonErrDetail: (r.line > 0) ? i18n.fmt(this.data.L.devtool.errPos, { line: r.line, col: r.col }) : \"\"",
    to:   "        jsonErrDetail: \"\"   // 变异：不显示行列"
  },
  {
    id: "M439",
    desc: "开发者工具页**引入识别/模型模块**（ai.js）→ 破坏「零后端零模型」铁律",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 111⑩（不得引入 ai.js）
    from: "const fmt = require(\"../../utils/format.js\");",
    to:   "const fmt = require(\"../../utils/format.js\");\nconst ai = require(\"../../utils/ai.js\");   // 变异：引入模型依赖"
  },

  /* ---------------- 样式 / 结构 / 路由 / 文案 ---------------- */
  {
    id: "M440",
    desc: "开发者工具页 **.input 删掉热区声明**（height:88rpx）→ 渲染只有 ≈29px → 点不中",
    file: "miniprogram/pages/kit/devtool.wxss",
    // ⚠️ **归属核对**：第四闸 DoD 111⑧（.input 规则内必须**显式** height:88rpx；min-height 不算）
    from: ".input{\n  flex:1; height:44px; text-align:right; font-size:30rpx; color:#29251f;",
    to:   ".input{\n  flex:1; text-align:right; font-size:30rpx; color:#29251f;   // 变异：删掉热区声明"
  },
  {
    id: "M441",
    desc: "开发者工具页 **.tab 删掉热区声明**（height:88rpx）→ 六个切换按钮点不中",
    file: "miniprogram/pages/kit/devtool.wxss",
    // ⚠️ **归属核对**：第四闸 DoD 111⑧（.tab 规则内必须**显式** height:88rpx）
    from: "  flex:0 0 auto; height:44px; line-height:44px; padding:0 24rpx; margin:0 16rpx 16rpx 0;",
    to:   "  flex:0 0 auto; line-height:44px; padding:0 24rpx; margin:0 16rpx 16rpx 0;   // 变异：删掉热区声明"
  },
  {
    id: "M442",
    desc: "开发者工具页 WXML **删掉 Cron 输入框的 bindinput** → 改了表达式没反应（JS 里的 onCronExpr 还在 → 旧判据照样绿）",
    file: "miniprogram/pages/kit/devtool.wxml",
    // ⚠️ **归属核对**：第四闸 DoD 111⑦（WXML 里必须真的接上 onCronExpr）
    from: "        <input class=\"input\" value=\"{{cronExpr}}\" bindinput=\"onCronExpr\"\n               placeholder=\"{{L.devtool.cron.exprLabel}}\" focus-class=\"input-focus\" />",
    to:   "        <input class=\"input\" value=\"{{cronExpr}}\"\n               placeholder=\"{{L.devtool.cron.exprLabel}}\" focus-class=\"input-focus\" />   <!-- 变异：删掉 bindinput -->"
  },
  {
    id: "M443",
    desc: "app.json **删掉开发者工具页路由** → 目录项点进去就是「页面不存在」",
    file: "miniprogram/app.json",
    // ⚠️ **归属核对**：自检 DoD 111① + 第四闸 DoD 111⑨（A1 也会红）
    // ⚠️ **必须连前一项的尾逗号一起删** —— 否则 JSON 非法 → 闸门靠**崩溃**抓到
    //   → 对目标守卫零区分力 = 假绿（r44 已把这类单列成「变异坏了」账）
    // ⚠️ **r47 / r56 更新锚点**：后面新增了 `pages/kit/kinship` → 尾项变了（JSON 仍合法）；
    //   r56 再新增 6 条瘦了么路由 → 尾项变成 `pages/weight/settings` → 锚点再变一次。
    from: "    \"pages/kit/beads\",\n    \"pages/kit/devtool\",\n    \"pages/kit/qrcode\",\n    \"pages/kit/kinship\",\n    \"pages/kit/lunar\",\n    \"pages/weight/index\",\n    \"pages/weight/add\",\n    \"pages/weight/stats\",\n    \"pages/weight/list\",\n    \"pages/weight/detail\",\n    \"pages/weight/settings\",\n    \"pages/weight/voice\",\n",
    to:   "    \"pages/kit/beads\",\n    \"pages/kit/qrcode\",\n    \"pages/kit/kinship\",\n    \"pages/kit/lunar\",\n    \"pages/weight/index\",\n    \"pages/weight/add\",\n    \"pages/weight/stats\",\n    \"pages/weight/list\",\n    \"pages/weight/detail\",\n    \"pages/weight/settings\",\n    \"pages/weight/voice\",\n"
  },
  {
    id: "M444",
    desc: "i18n **少一个错误码文案**（E_CRON_NONE）→ 那个错误显示成空白（用户什么也看不懂）",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：自检 DoD 111⑨ + 第四闸 DoD 111⑤（8 个错误码必须都有文案）
    from: "        E_CRON_NONE: \"四年内没有匹配的时间\",\n",
    to:   ""
  },
  {
    id: "M446",
    desc: "日期时间转时间戳**失败时把错误文案塞进结果框** → 用户以为那是一个算出来的值 = 界面说谎",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 111⑥-2 的**反向判据**
    //   （结果位 dtOut 不得接到 errText —— 错误必须走错误位 dtErr）
    // ⚠️ **r45 补强**：原判据只查「文件里出现过 dtErr」→ 恒真的假绿 → 错误挪进 dtOut 也照样绿
    from: "      if (d.ok){ dtOut = String(d.ms); } else { dtErr = this.errText(d.err); }",
    to:   "      dtOut = d.ok ? String(d.ms) : this.errText(d.err);   // 变异：错误塞进结果位"
  },
  {
    id: "M447",
    desc: "Cron 的「或」语义说明**塞回错误框** → 一句口径说明渲染成红色报错（说明不是报错）",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 111⑥-2（cronNote 必须存在 → 说明走说明位）
    // ⚠️ **r45 修锚点**：同 M437 —— 原锚点含行尾 `});`，页面把 setData 拆成两行后已失配
    //   → 这条变异自 r45 起是**死的** → 改成只锚住「cronErr 与 cronNote 绑谁」这一小段
    from: "cronErr: \"\", cronNote: both ? L.devtool.cron.orNote : \"\",",
    to:   "cronErr: both ? L.devtool.cron.orNote : \"\", cronNote: \"\",   // 变异：说明塞进错误位"
  },
  {
    id: "M448",
    desc: "相对时间的整月差**不按时间排序**（进位方向随参数顺序变）→ 「目标在过去」时被夸大（昨天 → 1 个月）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1 单测「相对时间：过去方向与未来方向必须对称」+ 原型断言「交换参数结果不变」
    //   ⚠️ **这条是 r45 真缺陷的回归钉子** —— 实测：旧写法把「昨天」「29 天前」都算成「1 个月」
    from: "  const aFirst = (a.getTime() <= b.getTime());",
    to:   "  const aFirst = false;   // 变异：不按时间排序（整月差随参数顺序变）"
  },
  {
    id: "M449",
    desc: "Cron **不传显式时区偏移** → 悄悄用设备时区算「下次运行」→ 换个设备结果就变（不可测、不可复现）",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 111⑥-3 的**调用点判据**
    //   （devCronNext 必须收到第 4 个参数，且该参数必须来自页面的时区状态）
    // ⚠️ **r45 补强**：原判据只查「文件里出现过 tzOffsetMinutes」→ 恒真的假绿 → 页面不传也照样绿
    from: "    const r = kit.devCronNext(this.data.cronExpr, Date.now(), this.data.cronCount, tz.opts);",
    to:   "    const r = kit.devCronNext(this.data.cronExpr, Date.now(), this.data.cronCount);   // 变异：不传显式时区"
  },
  {
    id: "M450",
    desc: "Cron 传给 devCronNext 的时区选项**被换成空对象** → 页面「以为传了」、其实没传 → 用户填的时区被静默忽略（与 M449 同病、不同路）",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 111⑥-3 的**调用点判据**（第 4 个参数必须来自页面的时区状态）
    // ⚠️ **为什么要有这一条**（M449 只钉住「少传一个参数」那半句）：第 4 个参数**在、但不是时区**
    //   → L1 照样退回设备时区 → 同一个缺陷、另一条路 → 必须单独钉住
    from: "kit.devCronNext(this.data.cronExpr, Date.now(), this.data.cronCount, tz.opts)",
    // ⚠️ **分号必须留在语句里**（r45 实测）：`to` 若写成「...{})  // 注释」，
    //   原来那行的 `;` 会被**吞进注释** → 语句少一个终止符 → 靠 ASI 续命
    //   → 下游判据若用正则 `[^;]*` 取调用边界，会一路跨到**后面语句**（取错边界 → 假绿）。
    //   → `to` 带上 `;`，让变异后的语句结构与原文一致。
    to:   "kit.devCronNext(this.data.cronExpr, Date.now(), this.data.cronCount, {});   // 变异：时区选项换成空对象"
  },
  {
    id: "M451",
    desc: "L1 的**静默区从 4 改成 2** → 二维码四周的空白只剩一半 → 画得出来但**扫不出**（比没有更糟）",
    file: "miniprogram/utils/kit.js",
    from: "const DEV_QR_QUIET = 4;",
    to:   "const DEV_QR_QUIET = 2;   // 变异：静默区写小了"
  },
  {
    id: "M452",
    desc: "L1 的**导出模块宽从 10 改成 4** → 导出的图分辨率太低 → 打印出来扫不出",
    file: "miniprogram/utils/kit.js",
    from: "const DEV_QR_EXPORT_CELL = 10;",
    to:   "const DEV_QR_EXPORT_CELL = 4;   // 变异：导出模块宽太小"
  },
  {
    id: "M453",
    desc: "布局的模块宽**向上取整**（ceil）→ 矩阵装不下台面 → 边缘被裁 → 扫不出",
    file: "miniprogram/utils/kit.js",
    from: "  const cell = Math.floor(g / total);                   // 预览：**取整**",
    to:   "  const cell = Math.ceil(g / total);                    // 变异：向上取整（装不下台面）"
  },
  {
    id: "M454",
    desc: "布局的模块宽**四舍五入**（round）→ 有时取到**非最大**的整数（v10: round(300/65)=5 → 装不下）",
    file: "miniprogram/utils/kit.js",
    from: "  const cell = Math.floor(g / total);                   // 预览：**取整**",
    to:   "  const cell = Math.round(g / total);                   // 变异：四舍五入（取到非最大整数）"
  },
  {
    id: "M455",
    desc: "二维码**偷偷升纠错等级**（选 L 出来的码标成 M）→ 界面显示的等级与码里用的不是一回事",
    file: "miniprogram/utils/kit.js",
    from: "  const ecc = (o.ecc === \"M\") ? \"M\" : \"L\";",
    to:   "  const ecc = (o.ecc === \"M\") ? \"M\" : \"M\";   // 变异：把 L 偷偷升成 M"
  },
  {
    id: "M456",
    desc: "版本选择**不 break** → 总是挑最后一个能装下的版本（v10）→ 明明一行字却画出一张 57×57 的巨码",
    file: "miniprogram/utils/kit.js",
    from: "      version = v; ccbits = bits; break;",
    to:   "      version = v; ccbits = bits;   // 变异：不 break（总是挑最后一个版本）"
  },
  {
    id: "M457",
    desc: "**容量判断恒真** → 超长内容被硬塞进去 → 返回「成功」但码是**坏的**（界面说谎；扫出来是乱码）",
    file: "miniprogram/utils/kit.js",
    from: "    if (4 + bits + bytes.length * 8 <= qrDataCodewords(v, ecc) * 8){",
    to:   "    if (true){   // 变异：容量判断恒真（超长内容硬塞 → 码坏但说成功）"
  },
  {
    id: "M458",
    desc: "掩模**只试第 0 种** → 不选惩罚分最低的 → 某些内容会选错掩模 → 码变难扫（也过不了裁判比对）",
    file: "miniprogram/utils/kit.js",
    from: "  for (let i3 = 0; i3 < 8; i3++){",
    to:   "  for (let i3 = 0; i3 < 1; i3++){   // 变异：只试掩模 0（不选最优）"
  },
  {
    id: "M459",
    desc: "二维码页**把口径说明塞进错误位** → 一句说明渲染成红色报错（说明不是报错）",
    file: "miniprogram/pages/kit/qrcode.js",
    from: "      info: i18n.fmt(this.data.L.qrcode.infoText, {",
    to:   "      err: i18n.fmt(this.data.L.qrcode.infoText, {   // 变异：说明塞进错误位"
  },
  {
    id: "M460",
    desc: "二维码页**不喂掩模这个占位符** → 界面显示出 `{mask}` 这种花括号 = 界面说谎",
    file: "miniprogram/pages/kit/qrcode.js",
    from: "        version: r.version, size: r.size, mask: r.mask, bytes: bytes, cap: cap",
    to:   "        version: r.version, size: r.size, bytes: bytes, cap: cap   // 变异：不喂 mask"
  },
  {
    id: "M461",
    desc: "二维码页 **.pick 删掉热区声明**（height:88rpx）→ 纠错等级选择器渲染只有 ≈29px → 点不中",
    file: "miniprogram/pages/kit/qrcode.wxss",
    from: "  flex:1; min-width:0; height:44px; text-align:right; font-size:30rpx; color:#29251f;",
    to:   "  flex:1; min-width:0; text-align:right; font-size:30rpx; color:#29251f;   // 变异：删掉热区声明"
  },
  {
    id: "M462",
    desc: "app.json **删掉二维码页路由** → 目录项点进去就是「页面不存在」",
    file: "miniprogram/app.json",
    from: "    \"pages/kit/devtool\",\n    \"pages/kit/qrcode\",\n    \"pages/kit/kinship\",\n    \"pages/kit/lunar\",\n    \"pages/weight/index\",\n    \"pages/weight/add\",\n    \"pages/weight/stats\",\n    \"pages/weight/list\",\n    \"pages/weight/detail\",\n    \"pages/weight/settings\",\n    \"pages/weight/voice\",\n",
    to:   "    \"pages/kit/devtool\",\n    \"pages/kit/kinship\",\n    \"pages/kit/lunar\",\n    \"pages/weight/index\",\n    \"pages/weight/add\",\n    \"pages/weight/stats\",\n    \"pages/weight/list\",\n    \"pages/weight/detail\",\n    \"pages/weight/settings\",\n    \"pages/weight/voice\",\n"
  },
  {
    id: "M463",
    desc: "i18n **少一个二维码错误码文案**（E_QR_TOO_LONG）→ 那个错误显示成空白（用户什么也看不懂）",
    file: "miniprogram/i18n/index.js",
    from: "        E_QR_TOO_LONG: \"内容太长，这一版放不下\"\n",
    to:   ""
  },
  {
    id: "M464",
    desc: "目录项 `qr` **退回占位**（status=planned / route 空）→ 目录页点进去只提示「开发中」→ 功能形同没做",
    file: "miniprogram/utils/kit.js",
    from: "  { id:\"qr\",        cat:\"other\",   route:\"qrcode\",  mode:\"qr\",        status:\"live\" }",
    to:   "  { id:\"qr\",        cat:\"other\",   route:\"\",        mode:\"qr\",        status:\"planned\" }"
  },
  {
    id: "M465",
    desc: "二维码页**不再走 L1 的 devQrEncode**（自己编一个返回值）→ 判据分裂成两套真相",
    file: "miniprogram/pages/kit/qrcode.js",
    from: "    const r = kit.devQrEncode(text, { ecc: ecc });",
    to:   "    const r = { ok:false, err:\"E_QR_EMPTY\" };   // 变异：不再走 L1（页面自己编判据）"
  },
  {
    id: "M466",
    desc: "二维码页**自己定义一份静默区**（还写小了）→ 规格被页面悄悄改掉 → 扫不出",
    file: "miniprogram/pages/kit/qrcode.js",
    from: "const STAGE = 300;",
    to:   "const STAGE = 300;\nconst QUIET = 2;   // 变异：页面自己写静默区（还写小了）"
  },
  {
    id: "M467",
    desc: "RS 纠错的**生成多项式的根写错**（0x02 → 0x03）→ 纠错码字全错 → 码扫出来是乱码",
    file: "miniprogram/utils/kit.js",
    from: "    root = qrMul(root, 0x02);",
    to:   "    root = qrMul(root, 0x03);   // 变异：RS 生成多项式的根写错"
  },
  {
    id: "M468",
    desc: "**格式信息的掩码写错**（0x5412 → 0x5413）→ 扫码器读不出纠错等级 → 整张码扫不出",
    file: "miniprogram/utils/kit.js",
    from: "  return ((data << 10) | rem) ^ 0x5412;",
    to:   "  return ((data << 10) | rem) ^ 0x5413;   // 变异：格式信息的掩码写错"
  },
  {
    id: "M469",
    desc: "字节模式的**模式指示符写错**（0100 → 0001）→ 扫码器按别的模式解 → 解出乱码",
    file: "miniprogram/utils/kit.js",
    from: "  push(0x4, 4);",
    to:   "  push(0x1, 4);   // 变异：字节模式的模式指示符写错"
  },
  {
    id: "M470",
    desc: "二维码页**把错误码直接当文案显示**（不翻成 i18n）→ 用户看到 `E_QR_TOO_LONG` 这种机器码",
    file: "miniprogram/pages/kit/qrcode.js",
    from: "      this.setData({ hasQr: false, err: this.errText(r.err), info: \"\" });",
    to:   "      this.setData({ hasQr: false, err: r.err, info: \"\" });   // 变异：直接显示错误码"
  },
  {
    id: "M471",
    desc: "L1 的「外」标记规则被改坏（直系祖先只取前两环）→ 曾祖父/曾外祖父/外曾祖父/外曾外祖父**全都塌成祖辈**（曾祖辈算错 = 界面说谎）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "  return \"K.ANC_\" + ups.join(\"\").toUpperCase();",
    to:   "  return \"K.ANC_\" + ups.slice(0, 2).join(\"\").toUpperCase();   // 变异：曾祖辈塌成祖辈"
  },
  {
    id: "M472",
    desc: "L1 的**归并规则**被改坏（[长辈, 兄弟姐妹, 长辈] 不再归并成直系祖辈）→ 「爸爸的哥哥的妈妈」算成「伯奶奶」而不是「奶奶」",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "        const ups = [a0, a2];",
    to:   "        const ups = [a0, a1, a2];   // 变异：不再归并（兄弟姐妹这一环留着）"
  },
  {
    id: "M473",
    desc: "L1 把**姑系**（父亲的姐妹）算成了舅系 → 父亲的姐姐被叫成「舅舅」（叫错人 = 界面说谎）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "  if (line === \"gu\") return [\"K.PAT_AUNT\"];",
    to:   "  if (line === \"gu\") return [\"K.JIU_UNCLE\"];   // 变异：姑系当成舅系"
  },
  {
    id: "M474",
    desc: "L1 把**姑表**当成**堂表** → 父亲的姐妹的孩子被叫成「堂哥」（堂 = 父亲的兄弟的孩子；叫错 = 界面说谎）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "  const pre = line === \"pat\" ? \"K.C_PAT\" : line === \"gu\" ? \"K.C_GU\" : line === \"jiu\" ? \"K.C_JIU\" : \"K.C_YI\";",
    to:   "  const pre = line === \"pat\" ? \"K.C_PAT\" : line === \"gu\" ? \"K.C_PAT\" : line === \"jiu\" ? \"K.C_JIU\" : \"K.C_YI\";   // 变异：姑表当成堂表"
  },
  {
    id: "M475",
    desc: "L1 的**反向称呼**没把性别换成我方 → 「我的姐姐」的反向答成「姐姐/妹妹」而不是「弟弟/妹妹」（叫错人 = 界面说谎）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "        : [{ gen:0, line:\"self\", sub:\"sib\", sex: me, ord: invOrd(desc.ord) }];",
    to:   "        : [{ gen:0, line:\"self\", sub:\"sib\", sex: desc.sex, ord: invOrd(desc.ord) }];   // 变异：性别没换成我方"
  },
  {
    id: "M476",
    desc: "L1 的**反向称呼**只算主答案那一档（长幼未知时不列全）→ 「兄弟」的反向只答「弟弟」，漏掉「哥哥」（漏解 = 界面说谎）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "      return desc.ord === null\n        ? [{ gen:0, line:\"self\", sub:\"sib\", sex: me, ord:\"y\" },\n           { gen:0, line:\"self\", sub:\"sib\", sex: me, ord:\"e\" }]\n        : [{ gen:0, line:\"self\", sub:\"sib\", sex: me, ord: invOrd(desc.ord) }];",
    to:   "      return desc.ord === null\n        ? [{ gen:0, line:\"self\", sub:\"sib\", sex: me, ord:\"y\" }]\n        : [{ gen:0, line:\"self\", sub:\"sib\", sex: me, ord: invOrd(desc.ord) }];   // 变异：只算主答案那一档"
  },
  {
    id: "M477",
    desc: "L1 给**曾祖辈的反向**编了一个答案（两份独立实现在「外」挂「曾」前还是后互相矛盾 → 本轮明确不猜）→ 编一个就是界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "      return null; // 曾祖辈：反向**本轮不支持**（两份独立实现对「外」挂在「曾」前还是后互相矛盾 → 如实留空，不猜）",
    to:   "      return [{ gen:-1, line:\"self\", sub:\"child\", sex: me, ord:null }];   // 变异：给曾祖辈编了一个反向答案"
  },
  {
    id: "M478",
    desc: "L1 把**关系链深度上限**从 4 放宽到 6 → 算不出来的关系链不再报错（超深度硬算 = 算出来的名字是错的）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "const KIN_MAX_DEPTH = 4;",
    to:   "const KIN_MAX_DEPTH = 6;   // 变异：偷偷放宽深度上限"
  },
  {
    id: "M479",
    desc: "L1 把**不认识的关系**错报成「关系格式不对」→ 用户看到的原因跟真实原因不符（诊断失真）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "    if (!KIN_ATOMS[chain[i]]) return { ok:false, err:KIN_ERR.E_KIN_ATOM };",
    to:   "    if (!KIN_ATOMS[chain[i]]) return { ok:false, err:KIN_ERR.E_KIN_CHAIN };   // 变异：错误码错报"
  },
  {
    id: "M480",
    desc: "词表把「伯父」改成「伯伯」→ 界面显示的称呼与词条 id 不符（同一个 id 两套中文 = 两套真相）",
    file: "miniprogram/i18n/kinship-data.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "  \"K.PAT_UNCLE_E\": \"伯父\",",
    to:   "  \"K.PAT_UNCLE_E\": \"伯伯\",   // 变异：改了词条的中文"
  },
  {
    id: "M481",
    desc: "词表**少一条**词条（K.PAT_AUNT）→ 那个称谓渲染成空白（L1 明明算得出来，界面却什么都没有）",
    file: "miniprogram/i18n/kinship-data.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "  \"K.PAT_AUNT\": \"姑姑\",\n",
    to:   ""
  },
  {
    id: "M482",
    desc: "别名**撞上正式词条**（别名「伯父」= 正式词条「伯父」）→ 反查会命中两个 id → 结果打架",
    file: "miniprogram/i18n/kinship-data.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    // ⚠️ **r47 变异闸首跑漏网的就是它**（504/505 抓到）→ 查出**守卫本身恒真**：
    //   守卫原写成「拿别名键去查 `terms`（它以**词条 id** 为键）」→ 必然查不到 → 恒真。
    //   → 守卫已改成同口径（比 `Object.values(terms)`）→ **这条变异现在能把它打红**。
    from: "  \"伯伯\": \"K.PAT_UNCLE_E\", \"伯\": \"K.PAT_UNCLE_E\",",
    to:   "  \"伯父\": \"K.PAT_UNCLE_E\", \"伯\": \"K.PAT_UNCLE_E\",   // 变异：别名撞名"
  },
  {
    id: "M483",
    desc: "亲戚关系页把**错误码直接当文案显示**（不翻成 i18n）→ 用户看到 E_KIN_UNSUPPORTED 这种机器码",
    file: "miniprogram/pages/kit/kinship.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "        err: L.kinship.err[res.err] || L.kinship.errUnsupported,",
    to:   "        err: res.err,   // 变异：直接显示错误码"
  },
  {
    id: "M484",
    desc: "亲戚关系页**硬编码词条 id**（绕过 L1）→ 改 L1 的词表时这一条不跟着变 → 界面说谎",
    file: "miniprogram/pages/kit/kinship.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "    const terms = res.termIds.map(function(id){ return L.kinship.terms[id]; }).filter(Boolean);",
    to:   "    const terms = [\"K.FATHER\"];   // 变异：硬编码词条 id"
  },
  {
    id: "M485",
    desc: "按称呼反查**不走 L1 的规范链**（页面自己编）→ 反查出来的链与 L1 的口径不一致 → 两套真相",
    file: "miniprogram/pages/kit/kinship.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "    const chainStr = kit.kinshipChainOfTerm(termId);",
    to:   "    const chainStr = \"f,ob\";   // 变异：页面自己编链"
  },
  {
    id: "M486",
    desc: "亲戚关系页**删掉了「反向不支持」的出口** → 曾祖辈那层的反向是空白（空白 = 界面说谎）",
    file: "miniprogram/pages/kit/kinship.wxml",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "        <view wx:if=\"{{reverseNone}}\" class=\"hint\">{{L.kinship.reverseNone}}</view>\n",
    to:   ""
  },
  {
    id: "M487",
    desc: "目录项「亲戚关系」的 **mode 写错**（kin → kins）→ 目录页点进去落到错误的子工具",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：见 desc 后半句 → 对应的那条守卫会红
    from: "  { id:\"kinship\",   cat:\"other\",   route:\"kinship\", mode:\"kin\",       status:\"live\" }",
    to:   "  { id:\"kinship\",   cat:\"other\",   route:\"kinship\", mode:\"kins\",      status:\"live\" }"
  },
  {
    id: "M488",
    desc: "app.json **删掉亲戚关系页路由** → 目录项点进去就是「页面不存在」",
    file: "miniprogram/app.json",
    // ⚠️ **归属核对**：自检 DoD 113① + 第四闸 DoD 113⑨（A1 也会红）
    // ⚠️ **r56 修正**：r48 加 `pages/kit/lunar` 时**只补了 `from`、没改 `to`** →
    //   这条变异**实际删掉的是农历**、与 desc 说的「亲戚关系」不符（描述与行为不一致）。
    //   → r56 改对：`to` 现在**真的删 kinship** → desc 与行为一致。
    from: "    \"pages/kit/qrcode\",\n    \"pages/kit/kinship\",\n    \"pages/kit/lunar\",\n    \"pages/weight/index\",\n    \"pages/weight/add\",\n    \"pages/weight/stats\",\n    \"pages/weight/list\",\n    \"pages/weight/detail\",\n    \"pages/weight/settings\",\n    \"pages/weight/voice\",\n",
    to:   "    \"pages/kit/qrcode\",\n    \"pages/kit/lunar\",\n    \"pages/weight/index\",\n    \"pages/weight/add\",\n    \"pages/weight/stats\",\n    \"pages/weight/list\",\n    \"pages/weight/detail\",\n    \"pages/weight/settings\",\n    \"pages/weight/voice\",\n"
  },
  {
    id: "M489",
    desc: "L1 的反向**丢掉了中间那代的长幼**（baseOrd 不带）→ 「哥哥的儿子」的反向退回「伯父+叔叔」两个都列 → **多列了一个不可能的那个**（r47 实测踩到：裁判给的是「叔叔」）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「反向**不许多列一个不可能的那个**」→ 那条专测会红
    from: "               sex: KIN_ATOMS[a1].sex, ord:null, baseOrd: sib.ord };",
    to:   "               sex: KIN_ATOMS[a1].sex, ord:null };   // 变异：丢掉了中间那代的长幼"
  },
  {
    id: "M490",
    desc: "L1 的反向**性别维度没收拢**（我是女的时，侄子仍叫我「叔叔」）→ 叫错辈分 = 界面说谎（正确是「姑姑」）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「反向**不许多列一个不可能的那个**」→ 「我是女的 → 侄子叫我姑姑」那行会红
    from: "        if (me === 0) return [{ gen:1, line:\"pat\", sub:\"collateral\", sex:0, ord:null }];",
    to:   "        if (me === 0) return [{ gen:1, line:\"pat\", sub:\"collateral\", sex:1, ord:null }];   // 变异：性别维度没收拢"
  },
  {
    id: "M491",
    desc: "L1 的反向**外甥辈的性别维度没收拢**（我是女的时，外甥仍叫我「舅舅」）→ 叫错辈分 = 界面说谎（正确是「姨妈」）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「反向**不许多列一个不可能的那个**」→ 「我是女的 → 外甥叫我姨妈」那行会红
    from: "      if (me === 0) return [{ gen:1, line:\"yi\", sub:\"collateral\", sex:0, ord:null }];",
    to:   "      if (me === 0) return [{ gen:1, line:\"jiu\", sub:\"collateral\", sex:1, ord:null }];   // 变异：性别维度没收拢"
  },
  {
    id: "M492",
    desc: "L1 的反向**性别未知时只列一档** → 漏解（我可能是女的 → 「姑姑」这一档没了）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1 反向表 `["ob","s"], -1` 那条用例会红
    from: "          { gen:1, line:\"pat\", sub:\"collateral\", sex:0, ord:null }\n        ];",
    to:   "        ];   // 变异：性别未知时漏掉了一档"
  },
  {
    id: "M493",
    desc: "L1 的反向**长幼没取反**（哥哥的儿子被叫成「伯父」）→ 长幼取反是规格的一部分（中间那代是哥哥 → 我是小的 → 叔叔）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「反向**不许多列一个不可能的那个**」→ 「哥哥的儿子只可能叫我叔叔」那行会红
    from: "        const patOrd = desc.baseOrd ? invOrd(desc.baseOrd) : null;",
    to:   "        const patOrd = desc.baseOrd ? desc.baseOrd : null;   // 变异：长幼没取反"
  },
  {
    id: "M494",
    desc: "L1 的**兄弟姐妹反向**在「性别未知」时塌回女性那一档 → 只给「妹妹+姐姐」，漏掉「弟弟+哥哥」= 漏解（裁判实测：应给四档）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1 反向表 `["xb"], -1` 那条用例会红
    from: "  if (sex === 0) return female;\n  return male.concat(female);",
    to:   "  if (sex === 0) return female;\n  return female;   // 变异：性别未知塌回女性档"
  },
  {
    id: "M495",
    desc: "L1 的**表兄弟姐妹反向**在「性别未知」时塌回女性那一档 → 漏掉男性那一档 = 漏解",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1 反向表 `[\"f\",\"xb\",\"s\"], -1` 那条用例会红
    from: "  if (sex === 0) return one(\"F\");\n  return one(\"M\").concat(one(\"F\"));",
    to:   "  if (sex === 0) return one(\"F\");\n  return one(\"F\");   // 变异：性别未知塌回女性档"
  },
  {
    id: "M496",
    desc: "L1 的**姻亲兄弟姐妹反向**在「性别未知」时只给一套 → 漏掉「小姑子/大姑子」那一套 = 漏解",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1 反向表 `[\"xb\",\"w\"], -1` 那条用例会红
    from: "      const pick = function(m, f){ return fem ? f : (unk ? m.concat(f) : m); };",
    to:   "      const pick = function(m, f){ return fem ? f : m; };   // 变异：性别未知只给一套"
  },
  {
    id: "M497",
    desc: "L1 **去掉了「词表里没有这个称呼 → 如实报错」的守卫** → 「爸爸的爸爸的爸爸的爸爸」算得出 id `K.ANC_FFFF` 但词表里没有 → **页面渲染成一片空白**（比报错更糟）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「**算得出 id ≠ 算得出称呼**」那条**穷举不变量**测试会红
    from: "    if (KIN_ROLE_CHAINS[termIds[i]] === undefined) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };",
    to:   "    if (false) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };   // 变异：去掉「词表缺 → 报错」守卫"
  },
  {
    id: "M498",
    desc: "L1 的「词表缺 → 报错」判据**用 falsy 代替「键不存在」** → 「自己」（`K.SELF`）的规范链是**空串** → 空链与「兄弟姐妹的兄弟姐妹」被**误报成算不了**（r47 实测踩过：原型侧跟着一起错 → 对拍照样绿）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1 单测「空链必须仍算得出自己」那行会红
    from: "    // ⚠️ **必须判「键不存在」，不能判「值为假」** —— 「自己」（`K.SELF`）的规范链是**空串**\n    //   → 用 falsy 判断会把**自己**误判成「词表里没有」→ 空链 /「兄弟姐妹的兄弟姐妹」被误报算不了。\n    if (KIN_ROLE_CHAINS[termIds[i]] === undefined) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };",
    to:   "    // 变异：用 falsy 代替「键不存在」\n    if (!KIN_ROLE_CHAINS[termIds[i]]) return { ok:false, err:KIN_ERR.E_KIN_UNSUPPORTED };"
  },
  {
    id: "M499",
    desc: "L1 的**「链必须被完整消费」检查被删**（旁系长辈的配偶分支）→ 「爸爸的哥哥的老婆的父亲」这种长链**只答前缀** → 用户叠了 4 层，拿到的是 3 层的称呼 = **界面说谎**",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「**长链不许被静默截断**」→ 那条专测会红
    from: "        //   链更长时**不许只答前缀**（那等于给了一个不对应的称呼 = 界面说谎）→ 如实算不了。\n        if (c.length > 3) return null;",
    to:   "        // 变异：删掉了「链必须被完整消费」的检查 → 长链只答前缀"
  },
  {
    id: "M500",
    desc: "L1 的**「链必须被完整消费」检查被删**（表兄弟姐妹分支）→ 「爸爸的哥哥的儿子的父亲」**只答前缀**（答成「堂哥」而不是「伯父」）= 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「长链不许被静默截断」→ 那条专测会红
    from: "        // ⚠️ **链必须被完整消费**（同上）：本分支只认 3 段（up, sibling, down）\n        if (c.length > 3) return null;",
    to:   "        // 变异：删掉了「链必须被完整消费」的检查"
  },
  {
    id: "M501",
    desc: "L1 的**「链必须被完整消费」检查被删**（侄 / 外甥分支）→ 「哥哥→儿子→父亲」**只答前缀**（答成「侄子」）= 界面说谎（r47 实测：修复前 864/932 条长度 3 的链都这样）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「长链不许被静默截断」→ 那条专测会红
    from: "      //   更长的链**不许只答前缀**（「哥哥→儿子→父亲」答成「侄子」= 给了一个不对应的称呼 = 界面说谎）。\n      if (rest.length > 1) return null;",
    to:   "      // 变异：删掉了「链必须被完整消费」的检查 → 长链只答前缀"
  },
  {
    id: "M502",
    desc: "L1 的**「链必须被完整消费」检查被删**（兄弟姐妹的配偶分支）→「哥哥的老婆的父亲」**只答前缀**（答成「嫂子」）= 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「长链不许被静默截断」→ 那条专测会红
    from: "      // ⚠️ **链必须被完整消费**（同上）：本分支只认 2 段（sibling, spouse）\n      if (rest.length > 1) return null;",
    to:   "      // 变异：删掉了「链必须被完整消费」的检查"
  },
  {
    id: "M503",
    desc: "L1 的**「链必须被完整消费」检查被删**（兄弟姐妹的兄弟姐妹分支）→「哥哥的哥哥的爸爸」**只答前缀** = 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「长链不许被静默截断」→ 那条专测会红
    from: "      // ⚠️ **链必须被完整消费**（同上）：本分支只认 2 段（sibling, sibling）\n      if (rest.length > 1) return null;",
    to:   "      // 变异：删掉了「链必须被完整消费」的检查"
  },
  {
    id: "M504",
    desc: "L1 的**「链必须被完整消费」检查被删**（孙子 / 孙女分支）→「儿子→儿子→父亲」**只答前缀**（答成「孙子」）= 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「长链不许被静默截断」→ 那条专测会红
    from: "      // ⚠️ **链必须被完整消费**（r47 实测踩到）：本分支只认 2 段（down, down）\n      if (rest.length > 1) return null;",
    to:   "      // 变异：删掉了「链必须被完整消费」的检查"
  },
  {
    id: "M505",
    desc: "L1 的**「链必须被完整消费」检查被删**（儿媳 / 女婿分支）→「儿子→儿媳→父亲」**只答前缀** = 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「长链不许被静默截断」→ 那条专测会红
    from: "      // ⚠️ **链必须被完整消费**（同上）：本分支只认 2 段（down, spouse）\n      if (rest.length > 1) return null;",
    to:   "      // 变异：删掉了「链必须被完整消费」的检查"
  },
  {
    id: "M506",
    desc: "L1 的**「链必须被完整消费」检查被删**（公公 / 岳父分支）→「丈夫→父亲→父亲」**只答前缀**（答成「公公」而不是「爷爷」）= 界面说谎",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：L1「长链不许被静默截断」→ 那条专测会红
    from: "      // ⚠️ **链必须被完整消费**（同上）：本分支只认 2 段（spouse, up）\n      if (rest.length > 1) return null;",
    to:   "      // 变异：删掉了「链必须被完整消费」的检查"
  },
  {
    id: "M507",
    desc: "别名**撞上正式词条**且**指向另一个 id**（别名「伯母」→ K.PAT_UNCLE_E，而正式词条「伯母」= K.PAT_UNCLE_W_E）→ 反查「伯母」时**别名先命中** → 给出**伯父**的关系 = **界面说谎**（这条比 M482 更危险：M482 撞的是同一个 id，只是冗余）",
    file: "miniprogram/i18n/kinship-data.js",
    // ⚠️ **归属核对**：L1 单测 + 第四闸的「别名不得与正式词条撞名」→ 那两条会红
    // ⚠️ **口径**：判据必须是「别名键 ∈ 词条的**中文**」——
    //   写成「别名键 ∈ `terms` 的**键**」就恒真（terms 以词条 id 为键）→ M482 首跑就是这么漏网的。
    from: "  \"伯伯\": \"K.PAT_UNCLE_E\", \"伯\": \"K.PAT_UNCLE_E\",",
    to:   "  \"伯母\": \"K.PAT_UNCLE_E\", \"伯\": \"K.PAT_UNCLE_E\",   // 变异：别名撞名且指向另一个 id"
  },
  {
    id: "M508",
    desc: "别名**指向一个不存在的词条 id**（「伯伯」→ K.PAT_UNCLE_X）→ 反查「伯伯」拿到空链 → 界面**查不出结果**",
    file: "miniprogram/i18n/kinship-data.js",
    // ⚠️ **归属核对**：L1 单测 + 第四闸的「别名指向的词条 id 必须存在」→ 那两条会红
    // ⚠️ **这条守卫生来就没有专属变异**（r47 新写的守卫却没被钉住）→ 本轮补上。
    from: "  \"伯伯\": \"K.PAT_UNCLE_E\", \"伯\": \"K.PAT_UNCLE_E\",",
    to:   "  \"伯伯\": \"K.PAT_UNCLE_X\", \"伯\": \"K.PAT_UNCLE_E\",   // 变异：别名指向不存在的 id"
  },
  /* ======================================================================================
   * r48 · 二期第七批：农历 / 干支生肖 / 节气 / 星座（DoD 114）
   * --------------------------------------------------------------------------------------
   * ⚠️ **每条都要有专属变异**（r47 的教训：新写的守卫若没被钉住，就等于没人验证过它能红）。
   * ⚠️ **变异产物必须仍是合法语法**（r44 的教训：产物解析不了 → 闸门靠 SyntaxError 变红
   *   → 那是「崩溃式抓到」，对目标守卫**零区分力**）。
   * ⚠️ **锚点必须唯一且精确**（r45 的教训：锚点失配会被混进「漏网」，看起来像假绿，
   *   其实是变异坏了）。
   * ====================================================================================== */
  {
    id: "M509",
    desc: "星座分界的比较**差一位**（`d >= b[1]` 改成 `d > b[1]`）→ 分界当天还挂在**上一个**星座（3/21 不是白羊）→ 用户查星座日查错",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「星座分界」+ 第四闸的「3/21 必须是 3/20 的下一个星座」→ 那两条会红
    from: "    if (m > b[0] || (m === b[0] && d >= b[1])) res = b[2];",
    to:   "    if (m > b[0] || (m === b[0] && d > b[1])) res = b[2];   // 变异：分界差一位"
  },
  {
    id: "M510",
    desc: "五虎遁的映射从「年干 % 5」改成「floor(年干 / 2)」→ **年干为乙丁己辛癸的 5 年全错**（甲年该起丙却起了戊）→ 月柱整体错",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「五虎遁映射是年干 % 5」+ 第四闸的 firstMonthGan 断言 → 那两条会红
    // ⚠️ **这条是 r48 实测踩到的真 bug**（原型化阶段才发现引擎里写的是 floor(g/2)）
    from: "function firstMonthGan(yearGan){ return [2, 4, 6, 8, 0][yearGan % 5]; }",
    to:   "function firstMonthGan(yearGan){ return [2, 4, 6, 8, 0][Math.floor(yearGan / 2) % 5]; }"
  },
  {
    id: "M511",
    desc: "年干支公式 `(LY - 4) mod 60` 改成 `(LY + 4) mod 60` → 年干支整体错 8 位（1984 不再是甲子年）→ 生肖跟着错",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「年干支」+ 第四闸的 1984/2024 断言 → 那两条会红
    from: "function ganzhiYearIndex(lunarYear){ return (((lunarYear - 4) % 60) + 60) % 60; }",
    to:   "function ganzhiYearIndex(lunarYear){ return (((lunarYear + 4) % 60) + 60) % 60; }"
  },
  {
    id: "M512",
    desc: "日干支的基准从「1900-01-01 = 甲戌(10)」改成 0 → 日干支整体错 → 每天的日柱都是错的",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「日干支基准」+ 第四闸的 1900-01-01 断言 → 那两条会红
    from: "function ganzhiDayIndex(days){ return (((days + 10) % 60) + 60) % 60; }",
    to:   "function ganzhiDayIndex(days){ return (((days + 0) % 60) + 60) % 60; }"
  },
  {
    id: "M513",
    desc: "干支序号公式 `(g - z) * 6 + z` 改成 `g * 6 + z` → 序号与天干地支**脱钩** → 干支全表串位",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「60 干支必须与序号一一对应」+ 第四闸的逐位反查 → 那两条会红
    from: "  return (((g - z) * 6 + z) % 60 + 60) % 60;",
    to:   "  return (((g * 6 + z) % 60 + 60) % 60);"
  },
  {
    id: "M514",
    desc: "闰月槽位的 `isLeap` 被改成 false → 闰月被当成平月 → 闰月那个月的月号错位（闰六月变成七月）",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测的穷举「闰槽位数与 leap 字段不符」+ 已知答案（2025-07-25 闰六月初一）→ 那两条会红
    from: "      map.push({ month: month, isLeap: true });   // 闰 M 月（月号与 M 相同）",
    to:   "      map.push({ month: month, isLeap: false });  // 变异：闰月被当成平月"
  },
  {
    id: "M515",
    desc: "i18n 的**节气表顺序**从「公历年内时间序」改成「立春起」（小寒/大寒被挪到中间）→ **整表串位** → 界面显示的节气与实际差好几个月",
    file: "miniprogram/i18n/lunar-data.js",
    // ⚠️ **归属核对**：第四闸的「节气逐位比对（公历年内时间序）」→ 那条会红
    // ⚠️ **口径**：L1 的表序是**公历年内时间序**（0 小寒 · 2 立春 … 23 冬至），差一位就全错
    from: "  \"小寒\",\"大寒\",\"立春\",\"雨水\",\"惊蛰\",\"春分\",",
    to:   "  \"立春\",\"雨水\",\"惊蛰\",\"春分\",\"小寒\",\"大寒\",   // 变异：改成立春起"
  },
  {
    id: "M516",
    desc: "i18n 的**干支表**第 20 位错一个字（癸未 → 癸申）→ 那一年的干支显示错（干支是 60 甲子循环里的位置）",
    file: "miniprogram/i18n/lunar-data.js",
    // ⚠️ **归属核对**：第四闸的「干支逐位比对」→ 那条会红
    from: "  \"甲申\",\"乙酉\",\"丙戌\",\"丁亥\",\"戊子\",\"己丑\",\"庚寅\",\"辛卯\",\"壬辰\",\"癸巳\",",
    to:   "  \"甲申\",\"乙酉\",\"丙戌\",\"丁亥\",\"戊子\",\"己丑\",\"庚寅\",\"辛卯\",\"壬辰\",\"癸亥\",   // 变异：癸巳写错"
  },
  {
    id: "M517",
    desc: "覆盖范围的**上界**从 2100-12-31 放到 9999-12-31 → 表外**不再报不支持** → 越界日期会返回**乱算**的农历（表里没有 → 静默错）",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「覆盖范围」+ 第四闸的 2101-01-01 断言 → 那两条会红
    from: "  if (days < daysFromEpoch(1900, 1, 31) || days > daysFromEpoch(2100, 12, 31)){",
    to:   "  if (days < daysFromEpoch(1900, 1, 31) || days > daysFromEpoch(9999, 12, 31)){"
  },
  {
    id: "M518",
    desc: "公历日期合法性校验被废掉（`d <= daysInMonth` 恒真）→ **2026-02-30 这种不存在的日期**不再报错 → 界面显示一个编出来的农历",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「非法公历日期」+ 第四闸的 2026-02-30 断言 → 那两条会红
    from: "  return d <= daysInMonth(y, m);",
    to:   "  return true;   // 变异：不再校验日期是否真实存在"
  },
  {
    id: "M519",
    desc: "五虎遁的起年从**立春年**改成**农历年** → 每年立春~正月初一之间的月柱错（2025-01-30：丁丑 → 己丑）",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「五虎遁必须起于立春年」+ 第四闸的 2025-01-30 断言 → 那两条会红
    from: "  var lichunYear = today >= terms[2] ? gy : gy - 1; // 立春为界（五虎遁用立春年）",
    to:   "  var lichunYear = gy;   // 变异：误用农历年起五虎遁"
  },
  {
    id: "M520",
    desc: "星座索引**整体错一位**（白羊的索引改成金牛）→ 界面显示的星座全错一位（白羊变金牛）",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「星座分界」（用独立的一份星座名表逐个对）→ 那条会红
    from: "  [3, 21, 0],    // 3/21 白羊",
    to:   "  [3, 21, 1],    // 变异：白羊的索引错成金牛"
  },
  {
    id: "M521",
    desc: "节气日从 **2 字节**改成只读 1 字节 → 年内第几天最大 366 被截断（366 % 256 = 110）→ 冬至等节气**静默错位**",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「2024 年 24 个节气日」+ 第四闸的同款断言 → 那两条会红
    // ⚠️ **这条是 r48 实测踩到的真 bug**（最初写成 1 字节 → 366 被截断成 110）
    from: "    out.push(LUNAR_TERMS[off + 1 + i * 2] | (LUNAR_TERMS[off + 2 + i * 2] << 8));",
    to:   "    out.push(LUNAR_TERMS[off + 1 + i * 2]);   // 变异：只读 1 字节 → 节气日被截断"
  },
  {
    id: "M522",
    desc: "纯 JS 的 Base64 解码**取字节的位窗口算错**（`(buf >> bits)` 改成 `(buf >> (bits + 8))`）→ 第一个字节之后全错 → 整张农历表变成垃圾（引擎仍然「有输出」，全是错的）",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测的已知答案 + 穷举不变量 → 那几条会红
    // ⚠️ **r48 复核实测（这条变异自己被返工过一次）**：
    //   上一版打的是「清位」那行 `buf &= (1 << bits) - 1;` → 但那行**实测不是承重件**
    //   （本实现是**窗口式读取**：`bits` 只记未消费位数，取字节靠 `(buf >> bits) & 0xFF`，
    //     而 push 时 bits ∈ {0,2,4} → 窗口上沿 ≤ 11 → 陈旧位永远进不了窗口；
    //     3 张表逐字节相同 + 4000 组随机样本 0 组不一致）→ **变异打上去什么都不改**
    //     → 被闸门报成「漏网」，看起来像「守卫没区分力」，其实是**这条变异本身是惰性的**。
    //   → 教训：**「变异没打上」/「变异打了但没改行为」/「守卫真没区分力」是三件事，必须分开看。**
    //   → 现在打的是**真正承重**的那一行（取字节的位窗口）。
    from: "      out.push((buf >> bits) & 0xFF);",
    to:   "      out.push((buf >> (bits + 8)) & 0xFF);   // 变异：位窗口算错 → 取到的字节全错"
  },
  {
    id: "M523",
    desc: "农历日号少加 1（`+ 1` 被删）→ 每天的农历日都差一天（初一变成三十）",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测的已知答案 + 穷举的「农历日必须逐日 +1 / 跨月回到 1」→ 那几条会红
    from: "    lunarDay: days - slots[idx].start + 1,",
    to:   "    lunarDay: days - slots[idx].start,   // 变异：日号少 1"
  },
  {
    id: "M524",
    desc: "星座的兜底（1/1 ~ 1/19 属摩羯）被改成白羊 → 元旦到小寒这段时间的星座全错",
    file: "miniprogram/utils/lunar.js",
    // ⚠️ **归属核对**：L1 单测「星座分界」（12 个分界日 + 前一天）→ 那条会红
    from: "  var res = 9;                       // 1/1 ~ 1/19 → 摩羯",
    to:   "  var res = 0;                       // 变异：1/1 ~ 1/19 兜底改成白羊"
  },
  {
    id: "M525",
    desc: "页面**不再走 L1**（自己编一个结果）→ 页面与 L1 两套真相 → 改 L1 时页面不跟着变 → 用户看到的是编出来的农历",
    file: "miniprogram/pages/kit/lunar.js",
    // ⚠️ **归属核对**：第四闸的「农历页必须调 L1 的 lunarFromDate」→ 那条会红
    from: "    const res = lunar.lunarFromDate(y, m, d);",
    to:   "    const res = { ok:false, err:\"E_LUNAR_DATE\" };   // 变异：页面不再走 L1"
  },
  {
    id: "M526",
    desc: "i18n 的**月名**把「冬月」写成「十一月」→ 农历十一月显示成「十一月」（口径与界面说明不符）",
    file: "miniprogram/i18n/lunar-data.js",
    // ⚠️ **归属核对**：第四闸的「月名表必须是 正月…十月 / 冬月 / 腊月」→ 那条会红
    from: "  \"七月\",\"八月\",\"九月\",\"十月\",\"冬月\",\"腊月\"",
    to:   "  \"七月\",\"八月\",\"九月\",\"十月\",\"十一月\",\"腊月\"   // 变异：冬月写成十一月"
  },
  {
    id: "M527",
    desc: "i18n 的**日名表**把「廿一」写成「廿二」→ 农历廿一显示成廿二（而且与廿二撞名 → 两天显示同一个）",
    file: "miniprogram/i18n/lunar-data.js",
    // ⚠️ **归属核对**：第四闸的「日名表必须是 初一…三十」→ 那条会红
    from: "  \"廿一\",\"廿二\",\"廿三\",\"廿四\",\"廿五\",\"廿六\",\"廿七\",\"廿八\",\"廿九\",\"三十\"",
    to:   "  \"廿二\",\"廿二\",\"廿三\",\"廿四\",\"廿五\",\"廿六\",\"廿七\",\"廿八\",\"廿九\",\"三十\"   // 变异：廿一写成廿二"
  },
  {
    id: "M528",
    desc: "i18n 的**生肖表**把「龙」写成「蛇」→ 龙年的用户看到自己是蛇（生肖整列串位）",
    file: "miniprogram/i18n/lunar-data.js",
    // ⚠️ **归属核对**：第四闸的「生肖逐位比对」→ 那条会红
    from: "var ZODIAC = [\"鼠\",\"牛\",\"虎\",\"兔\",\"龙\",\"蛇\",\"马\",\"羊\",\"猴\",\"鸡\",\"狗\",\"猪\"];",
    to:   "var ZODIAC = [\"鼠\",\"牛\",\"虎\",\"兔\",\"蛇\",\"蛇\",\"马\",\"羊\",\"猴\",\"鸡\",\"狗\",\"猪\"];   // 变异：龙写成蛇"
  },

  /* ---- r49 · 二期第八批（选择困难做实 · DoD 115）----
   * ⚠️ **每条新守卫都得有专属变异** —— 没有专属变异的守卫 = 没人验证过它能红。
   * ⚠️ **归属核对**：每条都写明「哪条断言会红」，免得被别的断言抢走归属。 */
  {
    id: "M529",
    desc: "L1 的「换一个」不再保证换得掉（next 直接取 cur）→ n=2 时有一半概率换不掉（违反 F05-AC-04）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 115②（换不掉）+ 第四闸 DoD 115③ → 那两条会红
    from: "  const next = (cur + 1 + off) % n;                     // 恒 ≠ cur",
    to:   "  const next = cur;                                    // 变异：不再保证换得掉"
  },
  {
    id: "M530",
    desc: "「换一个」的新种子**不按落点反解**（随便取）→ 用户把界面显示的种子填回去，复现的不是同一项",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 115④（种子回填复现同一项）+ 第四闸 DoD 115④ → 那两条会红
    // ⚠️ **锚点必须唯一**：`const s = lcgInv(v);` 在 `seedForIndex` 里**出现两次**
    //   （主路径 + 桶首兜底扫描）→ 单行锚点会被判「锚点不唯一」→ 闸门拒收
    //   → 锚点带上**下一行的注释**（「双射 → …」只有主路径有）→ 唯一。
    from: "    const s = lcgInv(v);\n    if (s !== 0) return s;                 // 双射 → LCG(s) === v 恒成立",
    to:   "    const s = v;                                       // 变异：不反解了\n    if (s !== 0) return s;                 // 双射 → LCG(s) === v 恒成立"
  },
  {
    id: "M531",
    desc: "计算页的「换一个」**不走 L1 的 pickNext**（自己拿同一个种子重抽）→ 两套真相 + 点了不起换",
    file: "miniprogram/pages/kit/calc.js",
    // ⚠️ **归属核对**：自检 DoD 115⑧（页面必须走 L1）+ 第四闸 DoD 115⑥ → 那两条会红
    from: "    const nx = kit.pickNext(items, p.seed, p.index);",
    to:   "    const nx = kit.pickBySeed(items, p.seed);          // 变异：不用 pickNext 了"
  },
  {
    id: "M532",
    desc: "计算页的「换一个」**不把新种子写回状态** → 点「换一个」种子不变 → 用户看到的结果也不变",
    file: "miniprogram/pages/kit/calc.js",
    // ⚠️ **归属核对**：自检 DoD 115⑧（必须用 nx.seed）+ 第四闸 DoD 115⑥ → 那两条会红
    from: "    this.setData({ seed: nx.seed, seedText: String(nx.seed) });",
    to:   "    this.setData({ seed: this.data.seed, seedText: String(this.data.seed) });  // 变异：不更新种子"
  },
  {
    id: "M533",
    desc: "**删掉种子输入框** → PRD 输入表写明的「种子（可留空）」没了 → 「同种子同结果」对用户不可达",
    file: "miniprogram/pages/kit/calc.wxml",
    // ⚠️ **归属核对**：第四闸 DoD 115⑦（WXML 必须接上）+ 自检 DoD 115⑨ → 那两条会红
    from: "        <input class=\"input seed-input\" type=\"number\" placeholder=\"{{L.calc.seedPlaceholder}}\"",
    to:   "        <input class=\"input\" type=\"number\" placeholder=\"{{L.calc.seedPlaceholder}}\""
  },
  {
    id: "M534",
    desc: "**候选上限 20 不强制** → 默默丢掉用户写的候选（界面说谎）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 115⑥（上限与去重）→ 那条会红
    from: "  const capped = uniq.length > MAX_PICK_CANDIDATES;",
    to:   "  const capped = false;                                // 变异：上限不强制了"
  },
  {
    id: "M535",
    desc: "候选**不去重**（去重先于上限的口径被破坏）→ 重复项占名额、落点分布也变了",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 115⑥（去重先于上限）→ 那条会红
    from: "  const uniq = uniqItems(raw);",
    to:   "  const uniq = (raw || []).slice();                     // 变异：不去重了"
  },
  {
    id: "M536",
    desc: "种子输入**不判越界** → 填一个越界种子会被当成合法（用户拿到一个说不清的结果）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 115⑦（种子解析）→ 那条会红
    from: "  if (!(n >= 0) || n % 1 !== 0 || n > 4294967295) return { ok: false, empty: false, seed: 0 };",
    to:   "  if (!(n >= 0) || n % 1 !== 0) return { ok: false, empty: false, seed: 0 };   // 变异：不判越界"
  },
  {
    id: "M537",
    desc: "把**旧的错误实现 nextSeed 复活**（种子 +1）→ n=2 时 48.71% 的概率换不掉，且留着第二套真相",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 115②（nextSeed 必须已删）+ 第四闸 DoD 115② → 那两条会红
    from: "  pickNext: pickNext,",
    to:   "  nextSeed: function(seed){ return ((seed >>> 0) + 1) >>> 0; },\n  pickNext: pickNext,"
  },
  {
    id: "M538",
    desc: "i18n 的第三条口径**去掉「防作弊」** → 用户把「可复现」当成「防作弊」（该说清的话没说清）",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：自检 DoD 115⑨（三条口径关键词）+ 第四闸 DoD 115⑧ → 那两条会红
    from: "      pickNote3: \"可复现 ≠ 防作弊：种子就写在上面，谁都能算出同一个结果。\",",
    to:   "      pickNote3: \"同种子 + 同一批候选 → 同一个结果。\","
  },
  {
    id: "M539",
    desc: "i18n 的**种子非法提示清空** → 用户填错种子时界面什么都不说（不知道该怎么改）",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：自检 DoD 115⑨（i18n 文案必须齐全）+ 第四闸 DoD 115⑧ → 那两条会红
    from: "      seedInvalid: \"种子得是 0 ~ 4294967295 的数字。\",",
    to:   "      seedInvalid: \"\","
  },
  {
    id: "M540",
    desc: "候选上限从 20 改成 30 → 与 PRD 输入表写死的「≤ 20 个」脱节（规格漂移）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 115② + 第四闸 DoD 115② → 那两条会红
    from: "const MAX_PICK_CANDIDATES = 20;",
    to:   "const MAX_PICK_CANDIDATES = 30;                        // 变异：上限漂了"
  },
  /* ========================================================================
   * r50 · 二期第九批（开发者工具族扩容：哈希族 / UUID v4 / 进制转换）
   * ⚠️ **每条变异都必须有「专属断言」守着**（否则没人验证过它能红）——
   *   本批的断言来自三处：① 自检 DoD 116（常数表独立推导 + RFC 向量 + Node crypto / BigInt 裁判）
   *   ② 第四闸 DoD 116（页面必须走 L1 / WXML 必须接上 / i18n 必须齐全 / 边界必须如实）
   *   ③ `miniprogram/tests/{hash,uuid,radix}.test.js`（RFC 向量 + 独立裁判 + 边界）
   * ======================================================================== */
  {
    id: "M541",
    desc: "MD5 的 T 表**抄错一个常量**（T[0]）→ MD5 对任何输入都错（**RFC 向量与 Node crypto 立刻抓到**）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 116①（T 表必须逐项等于 floor(2³²×|sin(i+1)|)）+ 第四闸 DoD 116⑤ + RFC 向量 → 会红
    // ⚠️ **为什么这条重要**：MD5 的 T 表**没有抄错的机会** —— RFC 1321 §3 给的是**定义**
    //   （T[i] = floor(2³²×|sin i|)）→ 断言可以**现场推导**出来逐项比 → 抄错一个字当场被抓。
    from: "  0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee,",
    to:   "  0xd76aa479, 0xe8c7b756, 0x242070db, 0xc1bdceee,        // 变异：T 表抄错一个字"
  },
  {
    id: "M542",
    desc: "SHA-256 的 K 表**抄错一个常量**（K[0]）→ SHA-256 对任何输入都错",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 116①（K 表必须逐项等于「第 n 个质数立方根的分数部分 ×2³²」）+ 第四闸 DoD 116⑤ + RFC 向量 → 会红
    from: "  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5,",
    to:   "  0x428a2f99, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5,        // 变异：K 表抄错一个字"
  },
  {
    id: "M543",
    desc: "MD5 第二轮的轮函数写错（`~D` 写成 `D`）→ MD5 错（**只有 RFC 向量 / Node crypto 能抓**）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：RFC MD5 向量 + Node crypto 对拍 → 会红
    from: "      else if (i < 32){ F = (D & B) | (~D & C); g = (5 * i + 1) % 16; }",
    to:   "      else if (i < 32){ F = (D & B) | (D & C);  g = (5 * i + 1) % 16; }   // 变异：轮函数写错"
  },
  {
    id: "M544",
    desc: "SHA-1 的 K 常数写错（0x5A827999 → 0x5A827998）→ SHA-1 错",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：RFC SHA-1 向量 + Node crypto 对拍 → 会红
    from: "      if (i < 20){ f = (b & c) | (~b & d); k = 0x5a827999; }",
    to:   "      if (i < 20){ f = (b & c) | (~b & d); k = 0x5a827998; }   // 变异：K 常数写错"
  },
  {
    id: "M545",
    desc: "SHA-256 的 CH 函数写错（`~e & g` 写成 `e & g`）→ SHA-256 错",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：RFC SHA-256 向量 + Node crypto 对拍 → 会红
    from: "      const ch = ((e & f) ^ (~e & g)) >>> 0;",
    to:   "      const ch = ((e & f) ^ (e & g)) >>> 0;             // 变异：CH 函数写错"
  },
  {
    id: "M546",
    desc: "填充里的**长度字段字节序写反**（MD5 应小端 / SHA 应大端）→ MD5 全错",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：RFC MD5 向量 + Node crypto 对拍 → 会红
    // ⚠️ **这条专打「三个算法共用一套填充」的坑**：长度字节序 MD5=小端、**SHA-1/SHA-256=大端**
    //   （RFC 3174 §4.c 的例子 `00000000 00000028`）→ 写死成一种 = 三个里错两个。
    from: "    out.push(lo & 255, (lo >>> 8) & 255, (lo >>> 16) & 255, (lo >>> 24) & 255);",
    to:   "    out.push((lo >>> 24) & 255, (lo >>> 16) & 255, (lo >>> 8) & 255, lo & 255);  // 变异：长度字节序写反"
  },
  {
    id: "M547",
    desc: "UUID 的**版本位**写成 5（`0x40` → `0x50`）→ 生成的不是 v4（结构校验立刻抓到）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：第四闸 DoD 116⑥（版本位 / 变体位必须被钉死）+ `uuid.test.js` → 会红
    from: "  b[6] = (b[6] & 0x0f) | 0x40;      // version = 4",
    to:   "  b[6] = (b[6] & 0x0f) | 0x50;      // 变异：版本位写成 5"
  },
  {
    id: "M548",
    desc: "UUID 的**变体位**不钉死（`0x80` → `0x00`）→ 变体位不是 10xx（结构校验立刻抓到）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：第四闸 DoD 116⑥ + `uuid.test.js` → 会红
    from: "  b[8] = (b[8] & 0x3f) | 0x80;      // variant = 10xx（RFC 4122 §4.1.1）",
    to:   "  b[8] = (b[8] & 0x3f) | 0x00;      // 变异：变体位不钉死"
  },
  {
    id: "M549",
    desc: "十进制数组的**去零剪错方向**（低位优先数组却从低位往前剪）→ 数值静默错（**r50 实测真缺陷的复现**）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：第四闸 DoD 116④（BigInt 裁判 500 组往返）+ `radix.test.js`（2000 组）→ 会红
    // ⚠️ **这条是本轮抓到的那条真缺陷**：初版 `devDecTrim` 剪的是**数组开头**（= 最低几位）→
    //   数值直接错，而**小数值完全看不出错** → 最阴的一类假绿。
    from: "  while (n > 1 && d[n - 1] === 0) n--;",
    to:   "  while (n > 1 && d[0] === 0) { d = d.slice(1); n--; }    // 变异：剪错方向（剪掉最低几位）"
  },
  {
    id: "M550",
    desc: "十进制乘加的**进位没跟着乘**（`d[i]*m + carry` → `d[i] + carry`）→ 进制换算全错",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：第四闸 DoD 116④（BigInt 裁判）+ `radix.test.js` → 会红
    from: "    const v = d[i] * m + carry;",
    to:   "    const v = d[i] + carry;                              // 变异：进位没跟着乘"
  },
  {
    id: "M551",
    desc: "进制解析**不剥离 0x / 0b / 0o 前缀** → `0xFF` 认不出来（用户最常见的输入）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：第四闸 DoD 116④ + `radix.test.js`（"0xFF" → 255）→ 会红
    from: "  if (base === 16 && (p2 === \"0x\" || p2 === \"0X\")) s = s.slice(2);",
    to:   "  if (false) s = s.slice(2);                             // 变异：不剥前缀"
  },
  {
    id: "M552",
    desc: "进制的**非法数位当成 0**（而不是报错）→ `12.5` 被悄悄当成 `1205`（界面说谎）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：第四闸 DoD 116⑦（边界必须如实）+ `radix.test.js` → 会红
    from: "  return (v >= 0 && v < base) ? v : -1;",
    to:   "  return (v >= 0 && v < base) ? v : 0;                   // 变异：非法数位当 0"
  },
  {
    id: "M553",
    desc: "进制的**输入长度上限形同虚设**（上限 + 1000）→ 超长输入不再报错（会卡住界面）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：第四闸 DoD 116⑦（>512 字符必须报 E_RADIX）+ `radix.test.js` → 会红
    from: "  if (s.length > DEV_RADIX_MAX_INPUT) return null;",
    to:   "  if (s.length > DEV_RADIX_MAX_INPUT + 1000) return null;   // 变异：上限放宽"
  },
  {
    id: "M554",
    desc: "开发者工具页的哈希**不走 L1**（自己摆个空结果）→ 页面与真机两套真相",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：自检 DoD 116④ + 第四闸 DoD 116⑧（页面必须走 L1）→ 会红
    from: "    const r = kit.devHashAll(this.data.hashText);",
    to:   "    const r = { md5:\"\", sha1:\"\", sha256:\"\", bytes:0 };   // 变异：不走 L1"
  },
  {
    id: "M555",
    desc: "开发者工具页的 UUID **不走 L1**（自己返回固定串）→ 版本位 / 变体位不再被钉死",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：自检 DoD 116④ + 第四闸 DoD 116⑧ → 会红
    //   ⚠️ **r50 首跑时这条「漏网」了** → 查出来是**判据太粗**：
    //   「页面上出现过 kit.devUuidV4」在**只改 apply() 那条路径**时照样成立
    //   （uuidFallback 里对 L1 的调用还在）→ **一条活着的假绿**。
    //   → 已补两条判据：**禁止任何 UUID 字面量** + **逐条生成路径都要走 L1**。
    from: "        const r = kit.devUuidV4(Array.prototype.slice.call(bytes, i * 16, i * 16 + 16));",
    to:   "        const r = { ok:true, uuid:\"00000000-0000-4000-8000-000000000000\" };   // 变异：不走 L1"
  },
  {
    id: "M556",
    desc: "i18n 的**进制口径说明被清空** → 界面不再告诉用户「只做整数 / 超过 2^53 也一位不差」",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：自检 DoD 116② + 第四闸 DoD 116⑨（三条口径必须写在文案里）→ 会红
    from: "        note: \"只做整数；超过 2^53 也一位不差（内部按十进制字符串算，不走 Number）。字母一律大写。\"",
    to:   "        note: \"\""
  },
  {
    id: "M557",
    desc: "WXML **删掉哈希这个子模式** → 目录里点「哈希校验」进的是半残页面",
    file: "miniprogram/pages/kit/devtool.wxml",
    // ⚠️ **归属核对**：第四闸 DoD 116⑧（WXML 必须真的有 hash 这个子模式）→ 会红
    from: "  <block wx:if=\"{{mode === 'hash'}}\">",
    to:   "  <block wx:if=\"{{mode === 'hashx'}}\">"
  },
  {
    id: "M558",
    desc: "**删掉 renderUuid 的定义**（只留 render() 里的调用）→ 切到 UUID 子模式就抛 TypeError",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 116⑫②（每个 mode 必须有**真实存在**的方法）→ 会红
    //   ⚠️ **这条变异就是 r50 的真缺陷原样**（L2 C13 实测：切到 UUID 子模式 → TypeError）
    from: "  renderUuid(){\n    this.setData({\n      uuidSourceHint: this.uuidSourceText(this.data.uuidRan, this.data.uuidWeak)\n    });\n  },\n",
    to:   "  /* 变异：renderUuid 的定义被删掉了 —— 只剩 render() 里的调用 */\n"
  },
  {
    id: "M559",
    desc: "renderUuid 里顺手生成一批 UUID → 切一下 tab 就凭空产出随机值",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 116⑫③（切到 UUID 子模式不得自动生成）→ 会红
    from: "  renderUuid(){\n    this.setData({",
    to:   "  renderUuid(){\n    this.onUuidGenerate();\n    this.setData({"
  },
  {
    id: "M560",
    desc: "**uuidFallback 这条生成路径**不走 L1（改成调一个本地函数）→ 弱随机源那一路**版本位/变体位不再被钉死**",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：第四闸 DoD 116⑧「**每条生成路径都要走 L1**」→ 会红
    //   ⚠️ **这条是 M555 的「专属补充」**：M555 顺手带了一个 UUID 字面量 →
    //   「禁止 UUID 字面量」那条判据就能抓到它；
    //   本条**故意不带字面量** → **只有「逐条路径」那条判据能红** → 证明它自己有区分力。
    from: "      const r = kit.devUuidV4(bytes.slice(i * 16, i * 16 + 16));",
    to:   "      const r = makeUuidLocally(bytes.slice(i * 16, i * 16 + 16));   // 变异：不走 L1"
  },
  /* ================================================================================
   * r51 · 二期第十批：文本工具族（全角半角 / 去重排序 / 字数统计）
   * ----------------------------------------------------------------------------
   * ⚠️ **每条守卫都得有专属变异**（否则那条守卫是「恒真的假绿」）。
   * ⚠️ **判据来自「与本仓完全不同源」的裁判** → 所以变异也打在这些**判据能区分**的地方：
   *   - 全角半角 → **Unicode NFKC**（94 个码位逐个比）
   *   - 排序 → **UTF-8 字节序**（== 码位序；与 JS 默认 sort 的**码元序**不同 → 有区分力）
   *   - 字数统计 → **Node 运行时**（`[...s].length` / `s.length` / `Buffer.byteLength`）
   *     + **Unicode 官方 PropList-18.0.0** 的汉字区间表（逐段抄录）
   * ================================================================================ */
  {
    id: "M561",
    desc: "全角→半角的偏移量写错（0xFEE0 → 0xFEE1）→ 全角标点全变成「差一位」的怪字符",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 118④ + 第四闸 DoD 118⑥（**NFKC 逐码位 94 个**）+
    //   `miniprogram/tests/fullwidth.test.js`（算术不变量 + NFKC 逐码位）→ 会红
    from: "    if (cp >= DEV_FULL_START && cp <= DEV_FULL_END){ cp -= DEV_FULL_OFFSET; changed++; }",
    to:   "    if (cp >= DEV_FULL_START && cp <= DEV_FULL_END){ cp -= DEV_FULL_OFFSET + 1; changed++; }   // 变异：偏移量写错"
  },
  {
    id: "M562",
    desc: "**表意空格那条规则被删掉**（只剩区间判断）→ 全角空格压根不会被转（中文里最常见的那个字符）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：`miniprogram/tests/fullwidth.test.js`（NFKC 逐码位含 U+3000）+
    //   自检 DoD 118④ → 会红
    //   ⚠️ **这条专打「表意空格必须单独一条」那个坑**（U+3000 不在 U+FF01–U+FF5E 区间内）。
    from: "    else if (cp === DEV_IDEO_SPACE){ cp = DEV_ASCII_SPACE; changed++; }",
    to:   "    // 变异：表意空格这条规则被删掉了（U+3000 不在区间内 → 压根不会被转）"
  },
  {
    id: "M563",
    desc: "半角→全角的偏移**方向写反**（+0xFEE0 → −0xFEE0）→ 半角字母变成负码位（乱码）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：`miniprogram/tests/fullwidth.test.js`（算术不变量 + 往返恒等）→ 会红
    from: "    if (cp >= DEV_HALF_START && cp <= DEV_HALF_END){ cp += DEV_FULL_OFFSET; changed++; }",
    to:   "    if (cp >= DEV_HALF_START && cp <= DEV_HALF_END){ cp -= DEV_FULL_OFFSET; changed++; }   // 变异：方向写反"
  },
  {
    id: "M564",
    desc: "**汉字区间表抄错一段**（基本区上界 0x9FFF → 0x9FEF）→ 表与 Unicode 18.0.0 官方数据不一致",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 118② + 第四闸 DoD 118⑤（**逐段比对官方区间表**）+
    //   `miniprogram/tests/charcount.test.js` → 会红
    from: "  [0x3400, 0x4DBF], [0x4E00, 0x9FFF], [0xF900, 0xFA6D], [0xFA70, 0xFAD9],",
    to:   "  [0x3400, 0x4DBF], [0x4E00, 0x9FEF], [0xF900, 0xFA6D], [0xFA70, 0xFAD9],   // 变异：抄错一段"
  },
  {
    id: "M565",
    desc: "**CJK 部首被算成汉字**（区间表多出 0x2E80–0x2EF3）→ 「部首」被当成「汉字」计数",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：`miniprogram/tests/charcount.test.js`（**反例**：部首不算汉字）+
    //   自检 DoD 118② → 会红
    //   ⚠️ **这条专打「部首是部件、不是表意文字」那个口径**（Node 的 `\p{Script=Han}` **会**算它 → 不能拿它当裁判）。
    from: "const DEV_HAN_RANGES = [\n  [0x3400, 0x4DBF],",
    to:   "const DEV_HAN_RANGES = [\n  [0x2E80, 0x2EF3],   // 变异：把 CJK 部首也算成汉字\n  [0x3400, 0x4DBF],"
  },
  {
    id: "M566",
    desc: "**空白码位表漏掉全角空格**（U+3000）→ 「空行」判定与「空格数」统计对不上",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 118③ + 第四闸 DoD 118⑤（**空白表逐码位核对 `\s`**）+
    //   `miniprogram/tests/charcount.test.js` → 会红
    from: "  0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF",
    to:   "  0x2028, 0x2029, 0x202F, 0x205F, 0xFEFF   // 变异：漏掉了全角空格 U+3000"
  },
  {
    id: "M567",
    desc: "去重排序**改成 UTF-16 码元序**（用字符串 `<` 比较）→ emoji 的位置与码位序不同（跨端漂）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 118⑤（**UTF-8 字节序裁判**）+ 第四闸 DoD 118⑥ +
    //   `miniprogram/tests/dedupe.test.js`（**码元序反例**：emoji 必须在 U+FFFD 之后）→ 会红
    from: "  order.sort(function(a, b){ return devCmpCodePoints(keys[a], keys[b]); });",
    to:   "  order.sort(function(a, b){ return (kept[a] < kept[b]) ? -1 : ((kept[a] > kept[b]) ? 1 : 0); });   // 变异：码元序"
  },
  {
    id: "M568",
    desc: "去重排序**忽略大小写失效**（比较键不用小写化）→ 「Apple」与「apple」不再被去重",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：`miniprogram/tests/dedupe.test.js`（开关行为 + 保留第一次出现）→ 会红
    from: "    const key = ignoreCase ? devToLower(line) : line;",
    to:   "    const key = line;   // 变异：忽略大小写失效"
  },
  {
    id: "M569",
    desc: "**空行不再丢弃**（trim 后为空的行也算内容）→ 「共 N 行」的 N 与用户看到的对不上",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：`miniprogram/tests/dedupe.test.js`（空行数 + 保留行数）→ 会红
    from: "    if (line === \"\"){ blank++; continue; }           // 空行不算内容",
    to:   "    // 变异：空行不再丢弃"
  },
  {
    id: "M570",
    desc: "字数统计的「字数」**改成 UTF-16 长度** → emoji 算 2 个字（与界面上写的口径不符）",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 118⑥ + 第四闸 DoD 118⑥（**Node 运行时裁判**：`[...s].length`）+
    //   `miniprogram/tests/charcount.test.js` → 会红
    from: "    codePoints: cps.length,",
    to:   "    codePoints: s.length,   // 变异：字数改成 UTF-16 长度"
  },
  {
    id: "M571",
    desc: "字数统计的 **UTF-8 字节数**改成码点数 → 中文文本的字节数少报一半",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：`miniprogram/tests/charcount.test.js`（**`Buffer.byteLength` 裁判**）→ 会红
    from: "    bytes: devUtf8Bytes(s).length",
    to:   "    bytes: cps.length   // 变异：字节数改成码点数"
  },
  {
    id: "M572",
    desc: "字数统计的**行数口径**写错（空串算 1 行）→ 空文本也报「1 行」",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：`miniprogram/tests/charcount.test.js`（行数口径）+ 自检 DoD 118⑥ → 会红
    from: "  const lines = (s.length === 0) ? 0 : norm.split(\"\\n\").length;",
    to:   "  const lines = norm.split(\"\\n\").length;   // 变异：空串也算 1 行"
  },
  {
    id: "M573",
    desc: "**码位比较器改用 localeCompare** → 按本地化规则排（中文按拼音）→ 跨端跨语言不一致",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 118⑤（**UTF-8 字节序裁判**）+
    //   `miniprogram/tests/dedupe.test.js`（码元序反例）→ 会红
    //   ⚠️ **这条专打「不许用 localeCompare」那个口径**（页面层那条守卫扫不到 L1 → 必须靠判据抓）。
    from: "function devCmpCodePoints(a, b){\n  const n = (a.length < b.length) ? a.length : b.length;",
    to:   "function devCmpCodePoints(a, b){\n  const sa = String.fromCodePoint.apply(null, a);\n  const sb = String.fromCodePoint.apply(null, b);\n  return sa.localeCompare(sb);   // 变异：本地化排序\n  const n = (a.length < b.length) ? a.length : b.length;"
  },
  {
    id: "M574",
    desc: "**输入上限被放大**（10 万 → 1000 万码元）→ 超长输入不再报错 → 页面被撑住",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：`miniprogram/tests/fullwidth.test.js` / `dedupe.test.js` / `charcount.test.js`
    //   （超长输入 → E_TEXT）+ 自检 DoD 118⑧ + 第四闸 DoD 118⑦ → 会红
    //   ⚠️ **r51 修过的关键点**：超长输入的构造长度**必须写死成字面量**（100001 / 100000），
    //   **不许写成 `kit.DEV_TEXT_MAX_INPUT + 1`** —— 那样就是**拿被测常量自己当期望值**：
    //   本条把上限从 10 万放大到 1000 万 → 构造的输入也跟着变长 → 相对关系不变 → 断言照样绿
    //   → **对上限值零区分力**（首轮 579 条里它就是这么漏过去的）。
    //   → 现在额外有一条「上限值本身必须 === 100000」→ 本条必红。
    from: "const DEV_TEXT_MAX_INPUT = 100000;",
    to:   "const DEV_TEXT_MAX_INPUT = 10000000;   // 变异：上限被放大"
  },
  {
    id: "M575",
    desc: "**汉字区间表用 Python 16.0 的旧上界**（扩展 H 0x33479 → 0x323AF）→ 与 Unicode 18.0.0 不一致",
    file: "miniprogram/utils/kit.js",
    // ⚠️ **归属核对**：自检 DoD 118② + 第四闸 DoD 118⑤（逐段比对官方区间表）→ 会红
    //   ⚠️ **这条专打「版本边界」那条口径**（Unicode 18 比 Python 16.0 多出一段扩展 H）。
    from: "  [0x2EBF0, 0x2EE5D], [0x2F800, 0x2FA1D], [0x30000, 0x3134A], [0x31350, 0x33479]",
    to:   "  [0x2EBF0, 0x2EE5D], [0x2F800, 0x2FA1D], [0x30000, 0x3134A], [0x31350, 0x323AF]   // 变异：用了旧版上界"
  },
  {
    id: "M576",
    desc: "页面层**自己写判据**（去重排序不走 L1）→ 两套真相（页面显示的和 L1 算的不是一回事）",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：自检 DoD 118⑦ + 第四闸 DoD 118③（页面必须**真正使用** L1 的 devDedupeSort）→ 会红
    //   ⚠️ **r51 修过的关键点**：判据**不能**只是「页面上出现过 `kit.devDedupeSort(`」——
    //   那样本条变异（**把 L1 的结果丢弃、页面另造一份假的**）**照样绿** → 对该守卫零区分力
    //   （首轮 579 条里它就是这么漏过去的）。
    //   → 现在判据是「**返回值被赋给了一个变量，且该变量真被读取**」→ 本条把结果丢给 `_x` → 必红。
    from: "    const r = kit.devDedupeSort(this.data.ddText, {",
    to:   "    const r = { ok:true, lines:[], total:0, blank:0, dup:0, unique:0 };   // 变异：页面自己写判据\n    const _x = kit.devDedupeSort(this.data.ddText, {"
  },
  {
    id: "M577",
    desc: "页面的**全角半角方向语义硬编码**（不用 L1 的 DEV_FW_DIRS）→ i18n 的顺序一改，界面就反了",
    file: "miniprogram/pages/kit/devtool.js",
    // ⚠️ **归属核对**：自检 DoD 118⑦ + 第四闸 DoD 118③（方向必须取自 L1 的 DEV_FW_DIRS）→ 会红
    from: "    const dir = kit.DEV_FW_DIRS[this.data.fwDirIdx] || kit.DEV_FW_DIRS[0];",
    to:   "    const dir = (this.data.fwDirIdx === 1) ? \"toFull\" : \"toHalf\";   // 变异：方向语义硬编码"
  },
  {
    id: "M578",
    desc: "WXML **删掉「去重排序」这个子模式块** → 目录里点「去重排序」进去是半残页面",
    file: "miniprogram/pages/kit/devtool.wxml",
    // ⚠️ **归属核对**：第四闸 DoD 118②（WXML 必须真的有这三个子模式的块）→ 会红
    from: "  <block wx:if=\"{{mode === 'dedupe'}}\">",
    to:   "  <block wx:if=\"{{mode === 'dedupeX'}}\">"
  },
  {
    id: "M579",
    desc: "i18n 的**「汉字数」标签被清空** → 界面上那一行是空的（用户看不懂那是什么口径）",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：第四闸 DoD 118④（八个口径标签必须都有）→ 会红
    from: "        han: \"汉字数\",",
    to:   "        han: \"\","
  },
  {
    id: "M580",
    desc: "i18n 的 **E_TEXT 文案被删掉** → 超长输入时报错但界面显示空白",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：自检 DoD 118⑧ + 第四闸 DoD 118④（错误码必须有文案）→ 会红
    from: "        E_TEXT: \"文本太长，处理不了\"",
    to:   "        // 变异：E_TEXT 的文案被删掉了"
  },

  /* ============================================================
   * r52 · 二期第十一批（瘦了么 = 体重记录）：L1 纯逻辑层 `utils/weight.js`
   * ------------------------------------------------------------
   * ⚠️ **每条都对应一个已写死的口径**（PRD §6.1 / §6.2 / §6.3 / §6.5 / F03 / F05 / F06）
   *    → 变异打上去 → 对应断言必须变红；**不变红 = 那条断言没有区分力**。
   * ⚠️ **归属核对**：全部落在 `miniprogram/tests/weight.test.js`（30 条断言）
   *    （第四闸会跑 `node --test` → 这些断言就是本组变异的**归属判据**）。
   * ⚠️ **期望值一律独立手算**（不抄实现输出）→ 否则变异改了实现，断言跟着改 → 一起绿。
   */
  {
    id: "M581",
    desc: "**磅→克的系数被改错**（453.59237 → 453.6）→ 148 磅落库值不是 67132",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「磅按 B1.3 四舍五入到克（F-02-AC-05 = 67132）」→ 会红
    from: "const WT_G_PER_LB_NUM = 45359237;",
    to:   "const WT_G_PER_LB_NUM = 45360000;   // 变异：磅的系数被改错"
  },
  {
    id: "M582",
    desc: "**斤→克的系数被改错**（500 → 501）→ 135 斤不再等于 67.5 kg（差 100 g）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「换算：公斤 / 斤 / 磅 → 整数克」→ 会红
    from: "const WT_G_PER_JIN = 500;",
    to:   "const WT_G_PER_JIN = 501;   // 变异：斤的系数被改错"
  },
  {
    id: "M583",
    desc: "**记录区间下界被放宽**（10.0 kg → 1.0 kg）→ 9 kg 不再被拒（越界值落库）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「区间：10.0 ~ 500.0 kg 含端点，越界拒绝」→ 会红
    from: "const WT_MIN_G = 10000;",
    to:   "const WT_MIN_G = 1000;   // 变异：下界被放宽"
  },
  {
    id: "M584",
    desc: "**记录区间上界被放宽**（500.0 kg → 5000 kg）→ 600 kg 不再被拒",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「区间：… 越界拒绝（F-02-AC-07）」→ 会红
    from: "const WT_MAX_G = 500000;",
    to:   "const WT_MAX_G = 5000000;   // 变异：上界被放宽"
  },
  {
    id: "M585",
    desc: "**精度取整从「四舍五入」改成「截断」** → 67.55 kg 变成 67.5（与 F-02-AC-08 的 67.6 不符 · D-164）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「精度取整：**四舍五入**到 0.1 kg（67.55 → 67.6）」→ 会红
    // ⚠️ **这条专打取整口径的歧义**：规格只写「取整」，四舍五入与截断都能自圆其说 → 必须有专属变异钉住
    //   （r52 曾定截断，2026-11-03 用户拍板改四舍五入，D-164）。
    from: "if (rounded) grams = Math.round(grams / WT_PRECISION_G) * WT_PRECISION_G;",
    to:   "if (rounded) grams = Math.floor(grams / WT_PRECISION_G) * WT_PRECISION_G;   // 变异：改成截断"
  },
  {
    id: "M586",
    desc: "**精度取整无条件生效**（无小数输入也截断）→ 148 磅落库 67100 而不是 67132",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「磅按 B1.3 四舍五入到克」+「无小数输入不触发取整」→ 会红
    from: "const rounded = p.decimals > 1;",
    to:   "const rounded = true;   // 变异：无小数也取整"
  },
  {
    id: "M587",
    desc: "**未来日期不再被拒** → 可以记录明天的体重（界面却写着「不能记录未来的体重」）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「日期校验：未来拒绝（B2.3 / F-02-AC-13）」→ 会红
    from: "if (todayISO && s > String(todayISO)) return { ok:false, code:WT_ERR.FUTURE };",
    to:   "if (false && todayISO && s > String(todayISO)) return { ok:false, code:WT_ERR.FUTURE };   // 变异：未来日期放行"
  },
  {
    id: "M588",
    desc: "**非法日历日不再被拒**（2 月 30 日放行）→ 落库一个不存在的日期",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「日期校验：非法日历日拒绝」→ 会红
    from: "if (!isRealDate(y, mo, d)) return { ok:false, code:WT_ERR.DATE };",
    to:   "if (false) return { ok:false, code:WT_ERR.DATE };   // 变异：非法日历日放行"
  },
  {
    id: "M589",
    desc: "**编辑记录时把来源抹成 manual** → 语音记录被改成手填的（来源标记说谎）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「编辑：source 保留、edited 置真（B3.4 / F-06-AC-05）」→ 会红
    from: "  out.edited = true;",
    to:   "  out.source = \"manual\";   // 变异：编辑后把来源抹掉\n  out.edited = true;"
  },
  {
    id: "M590",
    desc: "**MA7 改成「全部记录的平均」** → 只看最近 7 条的口径被破坏（趋势的\"近 7 条均值\"名不副实）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「MA7 = 最近 7 条均值（B5.4 / F-04-AC-04）」→ 会红
    from: "const tail = ord.slice(-7);",
    to:   "const tail = ord;   // 变异：不是最近 7 条，是全部"
  },
  {
    id: "M591",
    desc: "**变化量 Δ 拿「第一条」当基准**（而不是上一条）→ 界面上的「较上次」变成「较第一次」",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「变化量 Δ = 最近一条 − 上一条（B5.3）」→ 会红
    from: "const to = ord[ord.length - 1], from = ord[ord.length - 2];",
    to:   "const to = ord[ord.length - 1], from = ord[0];   // 变异：基准取第一条"
  },
  {
    id: "M592",
    desc: "**区间内只有 1 条时返回 0 而不是 null** → 界面显示「区间变化 0」（规格要求**整块不显示**）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「区间变化：只含 1 条时整块不显示（B5.5 / F-04-AC-05）」→ 会红
    from: "if (inr.length < 2) return null;",
    to:   "if (inr.length < 2) return { grams:0, first:null, last:null, count:inr.length };   // 变异：返回 0 而不是 null"
  },
  {
    id: "M593",
    desc: "**未设身高时 BMI 返回 0** → 界面出现「BMI 0」这个假值（规格要求**整块不出现**）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「BMI：未设身高整块不出现（B5.6 / F-04-AC-06）」→ 会红
    from: "  if (heightCm == null) return null;",
    to:   "  if (heightCm == null) return { value:0, band:0 };   // 变异：返回一个假值"
  },
  {
    id: "M594",
    desc: "**目标进度不封顶** → 达到目标后显示 120%（规格要求**达 100% 即止**，不显示「超出 2 kg」）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「目标进度：达 100% 即止（F-05-AC-04）」→ 会红
    from: "  if (pct > 100) pct = 100;",
    to:   "  if (false) pct = 100;   // 变异：不封顶"
  },
  {
    id: "M595",
    desc: "**双单位展示的括注单位写死成「公斤」** → 显示单位是「斤」时括注也是公斤（用户看到两个一样的数）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「双单位显示（F06-B3 / F-06-AC-02）」→ 会红
    // ⚠️ **这条是 r52 实测真缺陷的复现**（三元写错 → 恒等于 kg）→ 证明那条断言真的有区分力。
    from: "const other = u === WT_UNIT_KG ? WT_UNIT_JIN : WT_UNIT_KG;",
    to:   "const other = WT_UNIT_KG;   // 变异：括注单位写死"
  },
  {
    id: "M596",
    desc: "**「磅」字的 Unicode 转义打错一个码位**（U+78C5 → U+78D5 = 「磕」）→ 语音说「磅」永远抽不出来",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「L1 的中文转义必须与仓库既有字典逐字相同」→ 会红
    // ⚠️ **这条是 r52 实测真缺陷的复现**：手写 `\uXXXX` 抄错一个码位，
    //    而**两边都写错时单测会一起绿** → 只能用**第三方参照**（既有 i18n 字典）钉死。
    from: "{ key: WT_UNIT_LB, word: \"\\u78c5\" },",
    to:   "{ key: WT_UNIT_LB, word: \"\\u78d5\" },   // 变异：磅 → 磕（码位错）"
  },
  {
    id: "M597",
    desc: "**趋势补零**（在没记录的日期补一个 0 点）→ 曲线造出不存在的趋势",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「趋势点：**缺测不补零**（B5.2 / F-04-AC-03）」→ 会红
    from: "  return inRange(records, days, todayISO).map(function(r){",
    to:   "  const __pts = inRange(records, days, todayISO); if (__pts.length === 2) __pts.push({ id:\"__gap\", date:\"2026-10-15\", createdAt:0, grams:0 });   // 变异：缺测补零\n  return __pts.map(function(r){"
  },
  {
    id: "M598",
    desc: "**今日体重取当日最早一条**（而不是最新一条）→ 今天记了两次时首页显示的是第一次",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「今日卡片：今日体重 = 当日最新一条（F01-B1 / F-01-AC-03）」→ 会红
    from: "  return { latest: sorted.length ? sorted[0] : null, countToday: sorted.length };",
    to:   "  return { latest: sorted.length ? sorted[sorted.length - 1] : null, countToday: sorted.length };   // 变异：取当日最早一条"
  },
  {
    id: "M599",
    desc: "**列表排序方向反了**（按记录时间升序）→ 列表里最新的一条排在最下面",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「排序：列表口径 = 记录时间倒序（B3.1 / F06-B1）」→ 会红
    from: "    if ((b.createdAt || 0) !== (a.createdAt || 0)) return (b.createdAt || 0) - (a.createdAt || 0);",
    to:   "    if ((b.createdAt || 0) !== (a.createdAt || 0)) return (a.createdAt || 0) - (b.createdAt || 0);   // 变异：方向反了"
  },
  {
    id: "M600",
    desc: "**跨年的分组不再带年份** → 2026-12-31 与 2027-12-31 两组长得一模一样",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「分组：跨年的组必须用带年份的键（F06-B2 / F-06-AC-03）」→ 会红
    from: "    else if (thisYear && date.slice(0, 4) !== thisYear) key = \"dateWithYear\";",
    to:   "    else if (false) key = \"dateWithYear\";   // 变异：跨年不带年份"
  },
  {
    id: "M601",
    desc: "**目标体重的上界不校验**（只查 > 0）→ 目标填 600 kg 也被接受（规格上限 500 kg）",
    file: "miniprogram/utils/weight.js",
    // ⚠️ **归属核对**：`weight.test.js`「目标体重：> 0 且 ≤ 500 kg（F-05-AC-09）」→ 会红
    from: "  if (t <= 0 || t > WT_TARGET_MAX_G) return { ok:false, code:WT_ERR.TARGET };",
    to:   "  if (t <= 0) return { ok:false, code:WT_ERR.TARGET };   // 变异：上界不校验"
  },
  {
    id: "M602",
    desc: "PRD §7.5 的根对象键名列表漏掉 weightSettings（瘦了么的工具设置 → 照抄会漏存目标 / 身高 / 单位）",
    file: "docs/requirements/expiry/prd.md",
    from: "  `{schemaVersion, threshold, notify, dnd, analytics, continuousMode, categories, items, deviceId, lastCategory, lastShelfByCat, weights, weightSettings, ledgerEntries}`，\n  与 §7.3 / §5.7 的导入导出结构**字段名与业务结构一致**（存储侧多 `deviceId` 与 `lastCategory`/`lastShelfByCat`",
    to:   "  `{schemaVersion, threshold, notify, dnd, analytics, continuousMode, categories, items, deviceId, lastCategory, lastShelfByCat, weights, ledgerEntries}`，\n  与 §7.3 / §5.7 的导入导出结构**字段名与业务结构一致**（存储侧多 `deviceId` 与 `lastCategory`/`lastShelfByCat`"
  },
  {
    id: "M603",
    desc: "原型的 migrate 不补 weightSettings（老库 v2 迁移后根对象少一个键 → 键集合按路径而异）",
    file: "prototype/index.html",
    // ⚠️ **r58 改锚点**：**等行数替换**（2 行 → 2 行）——
    //   原先换成 1 行注释 → prototype/index.html 行数 -1 → **DoD 91 的行数对账先红**
    //   → 归属被「行数漂移」抢占（那条断言与本条要验的「migrate 补不补 weightSettings」无关）。
    //   → 现在**行数不变** → 行数漂移不红 → 归属回到**迁移语义**那条断言（DoD 119①）。
    from: "    db.weightSettings = (db.weightSettings && typeof db.weightSettings === \"object\" && !Array.isArray(db.weightSettings))\n      ? db.weightSettings : Object.assign({}, DEFAULTS.weightSettings);\n",
    to:   "    // ⚠️ 变异：不补 weightSettings（老库迁移后根对象少一个键）\n    // ⚠️ 变异：第二行仅用于保持行数不变（归属不被行数漂移抢占）\n"
  },
  {
    id: "M604",
    desc: "原型的 migrate 不把 schemaVersion bump 到 **5**（当前版本）→ v4 库永远拿不到 v5 形状",
    file: "prototype/index.html",
    // ⚠️ **r62 修正锚点**（变异闸实测报的**漏网** → 自审发现）：
    //   原锚点打的是 **v<3 那一步**（`= 3` → `= 2`）→ **r62 加了 v→4 迁移步骤**，
    //   而 v<4 分支在最后又写回 `= 4` → **这条变异变得没有任何可观测效果**（死变异）
    //   → 任何断言都抓不到它 → 闸门如实报「漏网 2 条」（M604 / M606）。
    //   → 改打**最后那一跳**（v4）→「迁移后版本号停在 3」→ 断言「必须是 4」立刻变红 ✓。
    // ⚠️ **r73 再修一次（T-weight-001 实跑复现同样 2 条漏网）**：
    //   **D-187 又把链拉长到 v5**（v4→v5 删「默认工具」键）→ 「打 v→4 那一跳」又变成了
    //   **中间跳**（后面的 v<5 分支照样写回 `= 5`）→ **再次零可观测效果** → 再次漏网。
    //   → **锚点必须永远打在「最后一跳」**（`= 5` → `= 4`）→ 断言「必须是 5」立刻变红 ✓。
    //   ⚠️ **下次再加版本时**：这两条锚点要**跟着最后一跳再挪一次**（否则又漏网）。
    from: "    db.schemaVersion = 5;\n",
    to:   "    db.schemaVersion = 4;\n"
  },
  {
    id: "M605",
    desc: "小程序端 migrate 不补 weightSettings（脏值不得进库 → 不补 = 页面层拿到的永远是脏设置）",
    file: "miniprogram/utils/storage.js",
    from: "    db.weightSettings = weight.normSettings(db.weightSettings);\n",
    to:   "    // ⚠️ 变异：不补 weightSettings\n"
  },
  {
    id: "M606",
    desc: "小程序端 migrate 不把 schemaVersion bump 到 **5**（当前版本）→ v4 库永远拿不到 v5 形状",
    file: "miniprogram/utils/storage.js",
    // ⚠️ **r62 修正锚点**（变异闸实测报的**漏网** → 自审发现）：同 M604 的理由 ——
    //   原锚点打 v<3 那一步，而 **r62 加的 v<4 分支最后又写回 `= 4`** → 变异变成死变异（零可观测效果）。
    // ⚠️ **r73 再修一次（T-weight-001 实跑复现同样 2 条漏网）**：D-187 把链拉长到 v5 →
    //   「打 v→4 那一跳」又成中间跳 → 再次零可观测效果 → 再次漏网 → **改打最后一跳**。
    from: "    db.schemaVersion = 5;\n",
    to:   "    db.schemaVersion = 4;\n"
  },
  {
    id: "M607",
    // ⚠️ **r58 改靶**：改打 prototype/core.js **源头**（与 M202/M203 同款约定）——
    //   打在小程序端副本上会被第四闸的 A2「两端逐字节副本」那条**先**抓走 → 归属被抢占。
    //   ⚠️ 打在源头 → needMini 白名单不含它 → **只跑自检** → 捕获断言是自检 3884 行
    //   「导出产物顶层键集合」那条（键集合写死含 weightSettings + weights）→ 归属干净。
    desc: "导出产物不带 weightSettings（目标 / 身高 / 单位不随备份走 = 备份恢复后静默清空 = 用户白设了一次）",
    file: "prototype/core.js",
    // ⚠️ **r58 改锚点**：**等行数替换**（1 行 → 1 行）——
    //   原先 3 行换 1 行 → prototype/core.js 行数 -2 → **DoD 91 的行数对账先红**
    //   → 归属被「行数漂移」抢占（那条断言与本条要验的「导出带不带 weightSettings」无关）。
    //   → 现在只换 weightSettings 那一行 → 行数不变 → 归属回到「导出结构与存储同构」那条。
    from: "    weightSettings: DB.weightSettings || Object.assign({}, DEFAULTS.weightSettings),\n",
    to:   "    // ⚠️ 变异：导出产物不带 weightSettings（目标 / 身高 / 单位不随备份走 = 用户白设了一次）\n"
  },
  {
    id: "M608",
    // ⚠️ **r58 改靶**：同 M607（core.js 的变异打在源头 → 归属不被 A2 抢占）。
    desc: "导出产物不带 weights（体重记录不随备份走 = 静默失败 · 模块 PRD B6.2）",
    file: "prototype/core.js",
    from: "    weights: DB.weights || [],            // 体重记录随备份一起带走（B6.2）\n",
    to:   "    // ⚠️ 变异：不带 weights\n"
  },
  {
    id: "M609",
    // ⚠️ **r58 改靶**：同 M607（core.js 的变异打在源头 → 归属不被 A2 抢占）。
    //   ⚠️ 捕获断言 = r58 新增的自检守卫「DEFAULTS.weightSettings 的默认形状必须钉死」。
    desc: "DEFAULTS 里没有 weightSettings（工具设置的默认形状缺失 → 页面层拿到 undefined）",
    file: "prototype/core.js",
    from: "  weightSettings: { unit: \"kg\", heightCm: null, targetWeightG: null, targetDate: \"\", onboarded: false },\n",
    to:   "  // ⚠️ 变异：DEFAULTS 里没有 weightSettings\n"
  },
  {
    id: "M610",
    // ⚠️ **r58 改靶**：同 M607（core.js 的变异打在源头 → 归属不被 A2 抢占）。
    //   ⚠️ 捕获断言 = 自检 6276 行「PRD §12 ↔ 共享层 TRACK_ALLOWED 双向一致」的「不多」那侧。
    desc: "埋点事件 weight_record_create 带上体重数值字段（体重是敏感个人信息 → 绝不进上报）",
    file: "prototype/core.js",
    from: "  weight_record_create:  [\"source\", \"unit\"],",
    to:   "  weight_record_create:  [\"source\", \"unit\", \"weight\"],"
  },
  {
    id: "M611",
    // ⚠️ **r58 改靶**：同 M607（core.js 的变异打在源头 → 归属不被 A2 抢占）。
    //   ⚠️ 捕获断言 = 自检 6276 行「PRD §12 ↔ 共享层 TRACK_ALLOWED 双向一致」的「不多」那侧
    //   （白名单里多出 §12 未登记的语音事件 → 正是「提前登记」这件事本身）。
    // ⚠️ **r59 改锚点**：阶段三落地后 `weight_target_set` **不再是最后一项**
    //   （后面接了三个语音事件，它自己多了一个逗号）→ 旧锚点 `weight_target_set:     []\n`
    //   **再也打不上**（锚点失配 = 闸门把「变异没打上」误报成「漏网」）。
    //   → 改锚到 `weight_voice_record` 那一行：**同一行内**多登记一个没人调的事件 →
    //     行数不变 → 归属不被「行数漂移」守卫抢走。
    desc: "埋点表里**多登记一个没人调的语音事件**（后台建了事件却永远收不到数据 = 阶段三的核心链路在后台是瞎的）",
    file: "prototype/core.js",
    from: "  weight_voice_record:      [],",
    to:   "  weight_voice_record:      [], weight_voice_extra:       [],"
  },
  {
    id: "M612",
    desc: "语音入口的**置灰 class 被摘掉**（未配密钥时入口看起来是亮的 → 用户点了才知道用不了 = 界面说谎 · F03-B1）",
    file: "miniprogram/pages/weight/index.wxml",
    from: "      <view class=\"quick-item quick-off\" bindtap=\"onVoice\" wx:if=\"{{voiceOff}}\">",
    to:   "      <view class=\"quick-item\" bindtap=\"onVoice\" wx:if=\"{{voiceOff}}\">"
  },
  {
    id: "M613",
    desc: "未配密钥时语音入口**照样跳页**（F03-B1：通道不启动 → 没配密钥也把人带进语音页 = 用户白走一趟）",
    file: "miniprogram/pages/weight/index.js",
    from: "    wx.showToast({ title: i18n.ns(\"weight\").home.voiceUnavailable, icon: \"none\", duration: 2000 });",
    to:   "    wx.navigateTo({ url: \"/pages/weight/add\" });"
  },
  {
    id: "M614",
    desc: "BMI 色阶标签里出现评价词「超重」（只给色阶 + 数值区间，不给「偏瘦 / 标准 / 超重 / 肥胖」这类标签）",
    file: "miniprogram/i18n/weight-data.js",
    from: "    bmiBand2: \"24 ~ 27.9\",",
    to:   "    bmiBand2: \"24 ~ 27.9（超重）\","
  },
  {
    id: "M615",
    desc: "瘦了么的工具描述里被塞回「可否设为默认」的标记（该机制已随 D-187 整体删除 → 这个残留标记会让人以为它还能用 = 界面说谎）",
    file: "miniprogram/utils/weight.js",
    from: "const WT_TOOL = {\n  id: \"weight\",\n  page: \"/pages/weight/index\",\n  status: \"live\"\n};",
    to:   "const WT_TOOL = {\n  id: \"weight\",\n  page: \"/pages/weight/index\",\n  status: \"live\",\n  defaultable: true\n};"
  },
  {
    id: "M616",
    desc: "i18n 不合并 weight 命名空间（六个页面的文案**全部取不到** → 界面一片空白）",
    file: "miniprogram/i18n/index.js",
    from: "DICT.weight = WEIGHT_DATA;\n",
    to:   "// ⚠️ 变异：不合并 weight 命名空间\n"
  },
  {
    id: "M617",
    desc: "app.json 删掉瘦了么的趋势页路由（目录点进去就是「页面不存在」）",
    file: "miniprogram/app.json",
    from: "    \"pages/weight/stats\",\n",
    to:   ""
  },
  {
    id: "M618",
    desc: "埋点白名单**不登记**瘦了么语音的示例事件（后台建了事件却永远收不到 → 阶段三的核心链路在后台是瞎的）",
    file: "prototype/core.js",
    from: "  weight_voice_example_view: [],",
    to:   "  weight_voice_example_view_X: [],"
  },
  {
    id: "M619",
    desc: "语音结果事件**允许上报识别原文**（`text`）→ 体重是敏感个人信息，原文里可能还有别的内容（§5.8 隐私 / F03-B15）",
    file: "prototype/core.js",
    from: "  weight_voice_result:      [\"result\", \"text_len\"]",
    to:   "  weight_voice_result:      [\"result\", \"text_len\", \"text\"]"
  },
  {
    id: "M620",
    desc: "语音结果闭集**删掉 `fallback`** → 页面报 `result: \"fallback\"` 时**被白名单直接丢弃**（后台永远看不到兜底占比，且不报错）",
    file: "prototype/core.js",
    from: "  \"weight_voice_result.result\": [\"ok\", \"fallback\", \"empty\", \"error\"]",
    to:   "  \"weight_voice_result.result\": [\"ok\", \"empty\", \"error\"]"
  },
  {
    id: "M621",
    desc: "语音录音事件**带上 `skipped_example`** → 抄了保质期管家的字段，但瘦了么**没有「跳过示例」这个动作** → 后台多出一个永远为假的维度",
    file: "prototype/core.js",
    from: "  weight_voice_record:      [],",
    to:   "  weight_voice_record:      [\"skipped_example\"],"
  },
  {
    id: "M622",
    desc: "语音体重**不校验上界**（只查下界）→ 说「六百公斤」会被当成合法体重记下来（F03-B13：越界必须丢弃）",
    file: "miniprogram/utils/weight.js",
    from: "    } else if (grams < WT_MIN_G || grams > WT_MAX_G){",
    to:   "    } else if (grams < WT_MIN_G){"
  },
  {
    id: "M623",
    desc: "相对日期词表里「昨天」的**码位打错一个** → 语音说「昨天」永远解析不出来（日期字段留空 = 静默错）",
    file: "miniprogram/utils/weight.js",
    from: "  \"\\u6628\\u5929\",   // 昨天",
    to:   "  \"\\u6628\\u5928\",   // 变异：码位打错"
  },
  {
    id: "M624",
    desc: "语音里「克」不再按克换算 → 说「67500 克」抽不出体重（克不是录入单位，但**允许被听到**）",
    file: "miniprogram/utils/weight.js",
    from: "  if (u === \"g\") return Math.round(n);",
    to:   "  if (u === \"g\") return null;"
  },
  {
    id: "M625",
    desc: "兜底抽取**取最后一个单位词**（而不是第一个）→ 「135 斤，2 公斤」抽成 2 公斤（**差 2 倍**）",
    file: "miniprogram/utils/weight.js",
    from: "  for (let i = 0; i < s.length && !hit; i++){",
    to:   "  for (let i = 0; i < s.length; i++){"
  },
  {
    id: "M626",
    desc: "语音录音上限从 30 秒放宽到 60 秒（ADR-002 成本闸门 + F03-B3）",
    file: "miniprogram/utils/weight.js",
    from: "const WT_VOICE_MAX_MS = 30000;",
    to:   "const WT_VOICE_MAX_MS = 60000;"
  },
  {
    id: "M627",
    desc: "语义抽取**忽略调用方传入的提示词**（永远用保质期管家那份）→ 瘦了么抽的是保质期字段（体重永远抽不出来）",
    file: "miniprogram/utils/ai.js",
    from: "        messages: [{ role: \"user\", content: (prompt || EXTRACT_PROMPT) + \"\\n\\n用户说的原话：\" + String(text) }],",
    to:   "        messages: [{ role: \"user\", content: EXTRACT_PROMPT + \"\\n\\n用户说的原话：\" + String(text) }],"
  },
  {
    id: "M628",
    desc: "瘦了么的抽取提示词**删掉「相对日期不要换算」那条** → 模型开始自己算「昨天」→ 日期静默算错（F03-B8）",
    file: "miniprogram/utils/weight-ai.js",
    from: "  \"相对日期不要换算成具体日期，原样写进 relDate；\",",
    to:   "  \"相对日期请换算成具体日期；\","
  },
  {
    id: "M629",
    desc: "瘦了么的抽取提示词**不带设备当前日期** → 模型不知道今天是几号 → 「10 月 25 日」补不出年份 → 日期字段白抽",
    file: "miniprogram/utils/weight-ai.js",
    from: "  const ctx = WEIGHT_EXTRACT_PROMPT + \"\\n\\n当前日期：\" + String(todayISO || \"\");",
    to:   "  const ctx = WEIGHT_EXTRACT_PROMPT;"
  },
  {
    id: "M630",
    desc: "跨页交接**取出后不清空** → 同一条语音结果会被回填两次（F03-B10：一次性回填）",
    file: "miniprogram/utils/weight-handoff.js",
    from: "  pending = null;",
    to:   "  pending = pending;"
  },
  {
    id: "M631",
    desc: "跨页交接**不存结果** → 语音确认后录入页收不到任何东西（回填永远不发生）",
    file: "miniprogram/utils/weight-handoff.js",
    from: "  pending = (payload && typeof payload === \"object\") ? payload : null;",
    to:   "  pending = null;"
  },
  {
    id: "M632",
    desc: "跨页交接**把还没保存的体重写进持久化存储** → 用户取消录入后那条体重还躺在库里 → 导出备份里带出一条**用户没确认过的记录**",
    file: "miniprogram/utils/weight-handoff.js",
    from: "  pending = (payload && typeof payload === \"object\") ? payload : null;",
    to:   "  pending = (payload && typeof payload === \"object\") ? payload : null; if (typeof wx !== \"undefined\" && wx && wx.setStorageSync) wx.setStorageSync(\"__wt_voice_handoff\", pending);"
  },
  {
    id: "M633",
    desc: "语音页**不判密钥**（没配密钥也申请麦克风）→ 用户白授权一次却用不了（F03-B1：通道不启动）",
    file: "miniprogram/pages/weight/voice.js",
    from: "    if (!ai.hasKey()){",
    to:   "    if (false){"
  },
  {
    id: "M634",
    desc: "语音结算**上报两次** `weight_voice_result` → 后台看到同一次尝试的两条记录（F03-B10：恰好 1 次）",
    file: "miniprogram/pages/weight/voice.js",
    from: "      text_len: String(text || \"\").length\n    });",
    to:   "      text_len: String(text || \"\").length\n    }); track.track(\"weight_voice_result\", { result: r.result, text_len: 0 });"
  },
  {
    id: "M635",
    desc: "核对浮层**不显示识别原文** → 用户只看到「理解成」，证明不了「听到了什么」（F-03-AC-04）",
    file: "miniprogram/pages/weight/voice.js",
    from: "      heard: text || \"\",",
    to:   "      heard: \"\","
  },
  {
    id: "M636",
    desc: "核对浮层**永远不显示换算说明** → 用户只看到 67.5 公斤，不知道「135 斤」被换算过（F03-B7）",
    file: "miniprogram/pages/weight/voice.js",
    from: "    if (r.heardUnit && r.heardUnit !== \"kg\" && r.heardValue != null && r.weightG != null){",
    to:   "    if (false && r.heardUnit){"
  },
  {
    id: "M637",
    desc: "录音时长**写死 60 秒**（不用 L1 的常量）→ 成本闸门被架空（F03-B3 / ADR-002）",
    file: "miniprogram/pages/weight/voice.js",
    from: "      duration: weight.WT_VOICE_MAX_MS,",
    to:   "      duration: 60000,"
  },
  {
    id: "M638",
    // ⚠️ **r59 改锚点**：原锚点打在 `data` 的**初始值**上 → 那一行会被 `onLoad` 的 setData
    //   **整个覆盖** → 变异**什么都不会变**（零区分力）→ 闸门如实报「没被抓到」（漏网）。
    //   → 改锚到**真正决定首屏的那个 setData**（`showExample(true)` 的首个分支）：
    //     `onLoad` 先设 stage，再调 showExample → **后者才是生效值** → 改它首屏就变。
    desc: "语音页**首屏直接进录音态**（示例前置是硬前置 → 用户没看过示例就能开始录音 · F03-B2）",
    file: "miniprogram/pages/weight/voice.js",
    from: "      this.setData({ stage: \"example\" });",
    to:   "      this.setData({ stage: \"recording\" });"
  },
  {
    id: "M639",
    desc: "识别通道失败时**不报 error**（报成 empty）→ 后台看不到失败率（`error` 是死枚举）",
    file: "miniprogram/pages/weight/voice.js",
    from: "    track.track(\"weight_voice_result\", { result: weight.WT_VOICE_RESULT.ERROR, text_len: 0 });",
    to:   "    track.track(\"weight_voice_result\", { result: weight.WT_VOICE_RESULT.EMPTY, text_len: 0 });"
  },
  {
    id: "M640",
    desc: "语音页**不把结果交回录入页** → from=add 时录入页收不到任何东西（回填永远不发生）",
    file: "miniprogram/pages/weight/voice.js",
    from: "      handoff.setPending({ text: text, unit: \"kg\", date: date, note: note });",
    to:   "      handoff.setPending(null);"
  },
  {
    id: "M641",
    desc: "语音记的记录**来源被写成 manual** → 「哪些是语音记的」这条数据丢了（B3.3）",
    file: "miniprogram/pages/weight/voice.js",
    from: "      source: weight.WT_SOURCE_VOICE, note: note,",
    to:   "      source: weight.WT_SOURCE_MANUAL, note: note,"
  },
  {
    id: "M642",
    desc: "瘦了么首页的语音入口**不判密钥就跳页** → 没配密钥也跳进语音页（通道不启动却把人带进去）",
    file: "miniprogram/pages/weight/index.js",
    from: "    if (!ai.hasKey()){",
    to:   "    if (false){"
  },
  {
    id: "M643",
    desc: "录入页**不消费语音交接结果** → 语音确认后录入页永远收不到回填（F-03-AC-10）",
    file: "miniprogram/pages/weight/add.js",
    from: "    const p = handoff.takePending();",
    to:   "    const p = null;"
  },
  {
    id: "M644",
    desc: "录入页的语音回填**覆盖已手填的备注** → 用户写的东西被悄悄换掉（F03-B9：只填空字段）",
    file: "miniprogram/pages/weight/add.js",
    from: "    if (!this.noteTouched && !String(form.note || \"\").trim() && p.note){",
    to:   "    if (p.note){"
  },
  {
    id: "M645",
    desc: "瘦了么首页的「设置」入口改回用「切 tab」的 API 去设置中心（切 tab 只能跳 tab 页 → 全仓已无 tab 页 → 必失败、用户点了毫无反应 · AS-1 方案 A · D-213 · T-project-004 入口改向 `?focus=weight`）",
    file: "miniprogram/pages/weight/index.js",
    from: "  onSettings(){ wx.navigateTo({ url: \"/pages/settings/index?focus=weight\" }); },",
    to:   "  onSettings(){ wx.switchTab({ url: \"/pages/settings/index\" }); },"
  },
  {
    id: "M646",
    desc: "记账首页的「设置」入口改回用「切 tab」的 API 去设置中心（同上 → 必失败 · AS-1 方案 A · D-213 · T-project-004 入口改向 `?focus=ledger`）",
    file: "miniprogram/pages/ledger/index.js",
    from: "  onSettings(){ wx.navigateTo({ url: \"/pages/settings/index?focus=ledger\" }); },",
    to:   "  onSettings(){ wx.switchTab({ url: \"/pages/settings/index\" }); },"
  },
  /* ==================================================================================
   * r62 · 记账（ledger）与待办（todo）落地（DoD 121 / 122）
   * ----------------------------------------------------------------------------------
   * ⚠️ **归属纪律**：每条都注明「谁会先抓到它」——
   *   **被别的守卫抓到不是错**（闸门照样红），但**归属错位**会让「这条变异证明了什么」说不清。
   *   → 下面每条的归属都对着**本轮新增/修改的那条断言**写。
   * ================================================================================== */
  {
    id: "M647",
    desc: "app.json 删掉记账首页路由 → 点「记账」进不去（目录项点进去就是「页面不存在」）",
    file: "miniprogram/app.json",
    // ⚠️ **归属核对**：**第四闸侧**（A1：app.json 的 pages 逐条等于主 PRD §4.1 → 少一条即红）。
    from: "    \"pages/ledger/index\",\n",
    to:   ""
  },
  {
    id: "M648",
    desc: "app.json 删掉待办首页路由 → 点「待办」进不去（目录项点进去就是「页面不存在」）",
    file: "miniprogram/app.json",
    // ⚠️ **归属核对**：**第四闸侧**（A1）。
    from: "    \"pages/todo/index\",\n",
    to:   ""
  },
  {
    id: "M649",
    desc: "i18n 不再合并记账命名空间 → 记账全部页面文案渲染成空白（「记账」/「餐饮」/金额等全空）",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：**第四闸侧**（i18n 字典覆盖 + 每页 `{{L.xxx}}` 必须在该页命名空间里）。
    //   ⚠️ **必须一起删掉「待办那行」** → 否则 `DICT.todo = TODO_DATA;` 会被孤零零留下（语法仍合法，不影响判读）。
    from: "DICT.ledger = LEDGER_DATA;\nDICT.todo = TODO_DATA;",
    to:   "DICT.todo = TODO_DATA;"
  },
  {
    id: "M650",
    desc: "i18n 不再合并待办命名空间 → 待办全部页面文案渲染成空白（「今天 / 逾期 / 重复」等全空）",
    file: "miniprogram/i18n/index.js",
    // ⚠️ **归属核对**：**第四闸侧**（同 M649）。
    from: "DICT.ledger = LEDGER_DATA;\nDICT.todo = TODO_DATA;",
    to:   "DICT.ledger = LEDGER_DATA;"
  },
  {
    id: "M651",
    desc: "存储层不做 v3 → v4 迁移（不补 `ledgerEntries` 键）→ 老用户升级后第一次记账就炸",
    file: "miniprogram/utils/storage.js",
    // ⚠️ **归属核对**：**自检侧**（DoD 119①：v2 库迁移后 `schemaVersion` 必须是 4；
    //   顺带 DoD 58「根对象恒为 15 键」也会红 → 归属落在 DoD 119 那条）。
    //   ⚠️ **整块删**（不是只删一行）→ 剩下的 `if (v < 4){…}` 壳子会变成语法错 → 那就是「靠崩溃抓到」，零区分力。
    from: "  if (v < 4){\n    db.ledgerEntries = Array.isArray(db.ledgerEntries) ? db.ledgerEntries : [];\n    db.schemaVersion = 4;\n  }\n",
    to:   ""
  },
  {
    id: "M652",
    desc: "待办改用台账主键存（不再用独立键）→ 待办混进台账：导出备份会带走它、清空全部数据会连带清掉它",
    file: "miniprogram/utils/todo-store.js",
    // ⚠️ **归属核对**：**自检侧**（r62 新守卫「待办用独立存储键」：键必须与台账主键不同、
    //   且不得出现在台账根对象 / 导出产物里）。
    from: "const TODO_KEY = \"shelf-life-manager-v1_todo\";",
    to:   "const TODO_KEY = \"shelf-life-manager-v1\";"
  },
  {
    id: "M653",
    desc: "模块入口的容器被改坏（点「记账」进去是空的 = 界面说谎；D-188 真导航，DoD 66② / 原型诚实性）",
    file: "prototype/index.html",
    // ⚠️ **归属核对**：**自检侧**（r62「入口卡可点 → 点进去真有模块页」）。
    //   ⚠️ **只改这一个 id**（不改渲染结构）→ 产物仍是合法 JS → **不是靠崩溃抓到**。
    from: "<div id=\"pg-ledger\" class=\"pgroup\" data-module=\"ledger\" hidden>",
    to:   "<div id=\"pg-ledgerX\" class=\"pgroup\" data-module=\"ledger\" hidden>"
  },
  {
    id: "M654",
    desc: "工具注册表里「记账」不再是 live 工具 → 记账不可设为默认、冷启动落点失效",
    file: "miniprogram/utils/core.js",
    // ⚠️ **归属核对**：**A2 先红**（`miniprogram/utils/core.js` 与 `prototype/core.js` 必须逐字节一致
    //   → 只改一份 → A2 立刻判红）→ **这条归属给 A2**，不归 r62 的注册表守卫。
    //   → 诚实记录：r62 的「注册表里两个工具都是 live」那条断言**由 M178 / M185 / M186**（落点三条）间接钉住，
    //   本条只额外证明「**注册表被改动时副本一致性也立刻断**」。
    from: "  { id:\"ledger\",    name:\"记账\",       desc:\"随手记一笔，月底知道钱都去哪了\",             status:\"live\", page:\"/pages/ledger/index\", multi:true },",
    to:   "  { id:\"ledger\",    name:\"记账\",       desc:\"随手记一笔，月底知道钱都去哪了\",             status:\"planned\", page:\"/pages/ledger/index\", multi:true },"
  },
  {
    id: "M655",
    desc: "待办存储层把「读坏了」当成「没有待办」→ 用户的数据还在设备上，界面却显示「还没有待办」（F-07 异常表：不静默清空）",
    file: "miniprogram/utils/todo-store.js",
    // ⚠️ **归属核对**：**L1 单测侧**（`miniprogram/tests/todo-store.test.js`
    //   「JSON 解析失败 → corrupted（绝不能落到 empty）」那条）。
    //   ⚠️ 第四闸那条文本守卫**咬不住它**（`READ_CORRUPTED` 常量还在文件里 → 文本匹配照样绿）
    //   → 所以**必须有这条行为级单测**，否则「损坏被当成空」就是一条活的假绿。
    from: "    if (broken) return { state: READ_CORRUPTED, tasks: [], envelope: null };",
    to:   "    if (broken) return { state: READ_EMPTY, tasks: [], envelope: null };"
  },
  {
    id: "M656",
    desc: "待办列表页改用宽容版 `load()` 读盘 → 「读不出来」被吞成空数组 → 显示成「还没有待办」（F-07 异常表 / F-08 异常表）",
    file: "miniprogram/pages/todo/index.js",
    // ⚠️ **归属核对**：**第四闸侧**（r62 新守卫「列表页不许用宽容版 todoStore.load() 读盘」）。
    //   ⚠️ 语义要对准：不是「页面永远报错」，而是**读不出来被当成没有**。
    from: "    todoStore.loadState().then(function(res){\n      const st = res.state;",
    to:   "    todoStore.load().then(function(res){\n      const st = todoStore.READ_OK;"
  },
  {
    id: "M657",
    desc: "记账首页的「主库损坏」判据写成恒假 → 读坏了的账目被显示成「还没有账目」（F-01-AC-09：不许显示空态）",
    file: "miniprogram/pages/ledger/index.js",
    // ⚠️ **归属核对**：**第四闸侧**（r62 新守卫「dbBroken() 必须读 app.globalData.corrupted」）。
    //   ⚠️ **锚点只打这一行**：满文件搜 `globalData.corrupted` 会被「重试时写回标志」那行骗过去
    //   → 守卫必须盯住**函数体**（守卫里就是这么写的）。
    from: "  return !!(app && app.globalData && (app.globalData.corrupted || app.globalData.loadError));",
    to:   "  return false;"
  },
  {
    id: "M658",
    desc: "待办写路径在「读不出来」时**仍然写盘** → 用户只是删了**一条**待办，结果**其余全被覆盖掉**（静默数据丢失）",
    file: "miniprogram/utils/todo-store.js",
    // ⚠️ **归属核对**：**L1 单测侧**（`miniprogram/tests/todo-store.test.js`
    //   「存储坏了 → 一条都不许写」那条：断言「改写函数根本不该被调用」+「一次写入都不许发生」）。
    //   ⚠️ 第四闸那条文本守卫**咬不住它**（`mutate()` 还在、页面也还在用它 → 文本匹配照样绿）
    //   → **必须有这条行为级单测**，否则「读不出来也照写」就是一条活的假绿。
    // ⚠️ **r63 改锚点**：判据从 `state !== READ_OK` 换成了 **`isReadError(res.state)`**
    //   （因为 `READ_EMPTY` 必须允许写）→ 锚点跟着改，否则这条变异会**静默退化成死变异**。
    from: "      if (isReadError(res.state)) return { ok: false, reason: \"readFailed\", tasks: [] };",
    to:   ""
  },
  {
    id: "M659",
    desc: "「读不出来」的判据**恒为真** → `empty`（本机没有待办）也被当成「读取失败」→ 新用户看到「读取失败」、**且写路径一律拒绝 → 一条待办都存不进去**（r63 实测的 P0）",
    file: "miniprogram/utils/todo-store.js",
    // ⚠️ **归属核对**：**L1 单测侧**（`miniprogram/tests/todo-store.test.js`
    //   「`isReadError()`：只有 corrupted / badVersion 算「读不出来」」+
    //   「`mutate`：空库（键不存在）→ 必须能写」两条）。
    // ⚠️ 第四闸那条文本守卫**咬不住它**（`isReadError` 函数还在、页面也还在用它 → 文本匹配照样绿）
    // → **必须有行为级单测**，否则「空态塌回错误态」就是一条活的假绿。
    from: "  return !(state === READ_OK || state === READ_EMPTY);",
    to:   "  return true;"
  },
  {
    id: "M660",
    desc: "「读不出来」的判据**恒为假** → 损坏 / 版本不认识被当成「没坏」→ 写路径**照写** → 静默覆盖掉用户其余待办（r63 的另一侧）",
    file: "miniprogram/utils/todo-store.js",
    // ⚠️ **归属核对**：**L1 单测侧**（`miniprogram/tests/todo-store.test.js`
    //   「存储坏了 → 一条都不许写」+「版本不认识 → 一条都不许写」两条：
    //   断言「改写函数根本不该被调用」+「一次写入都不许发生」）。
    from: "  return !(state === READ_OK || state === READ_EMPTY);",
    to:   "  return false;"
  },
  {
    id: "M661",
    desc: "证件照页**换底色分支的条件写错** → 目录里点「证件照换底色」进去是**空白页**（页面看起来有了、其实没接上）",
    file: "miniprogram/pages/kit/photo.wxml",
    // ⚠️ **归属核对**：第四闸 DoD 109②（WXML 必须有以 bgcolor / print 为条件的**分支块**）
    // ⚠️ **r71 · 第五轮新增**：此前 `miniprogram/pages/kit/photo.wxml` **一条变异都没有**
    //   → 那条判据**从未被证伪测试过**（= 活着的假绿）→ 本轮补上。
    //   同源教训见 M378（DoD 108② 的判据曾因为「字符串出现过」而漏网）。
    from: "    <view class=\"card\" wx:if=\"{{mode === 'bgcolor'}}\">",
    to:   "    <view class=\"card\" wx:if=\"{{mode === 'bgcolorXYZ'}}\">   <!-- 变异：分支条件写错 → 点进去是空白页 -->"
  },
  {
    id: "M662",
    desc: "证件照页**排版打印分支的条件写错** → 目录里点「排版打印」进去是**空白页**（页面看起来有了、其实没接上）",
    file: "miniprogram/pages/kit/photo.wxml",
    // ⚠️ **归属核对**：第四闸 DoD 109②（WXML 必须有以 bgcolor / print 为条件的**分支块**）
    // ⚠️ **r71 · 第五轮新增**：同 M661 —— photo.wxml 此前零变异覆盖。
    from: "    <view class=\"card\" wx:if=\"{{mode === 'print'}}\">",
    to:   "    <view class=\"card\" wx:if=\"{{mode === 'printXYZ'}}\">   <!-- 变异：分支条件写错 → 点进去是空白页 -->"
  }
];

/* ============================================================
 * ⚠️ **r70 · 清单导出模式** —— `MUTATION_EXPORT=1` 时**只导出变异清单 JSON 后退出**。
 *
 * 🔴 **为什么需要它**（实测踩到的坑）：
 *   变异清单的**书写格式不统一**（有的 `from:` 用单引号、有的用双引号；
 *   有的 `desc` 里带转义引号；行距也不统一）→ **任何基于正则的清单抽取都会漏条目**。
 *   实测：用正则抽只拿到 **146 / 659** 条。
 *   → 所以清单必须**由脚本自己导出**（直接读内存里的 `MUTATIONS` 数组），
 *     **不靠正则二次解析** → 口径与实际执行完全一致，零漏条。
 *
 * ⚠️ **导出的是「原始条目」**（未解析占位符）→ 由 worker 用**同一套 resolveAnchor** 解析
 *   → 保证与串行路径**逐字一致**。
 * ============================================================ */
if (process.env.MUTATION_EXPORT === "1"){
  const out = process.stdout;
  out.write("__MUTATION_EXPORT__" + JSON.stringify(MUTATIONS) + "\n");
  process.exit(0);
}

/**
 * ⚠️ **r71 · 子集调试模式** —— 只跑一部分变异。
 *
 * 🔴 **为什么需要**（本轮的教训）：
 *   全量 659 条按实测 ≈ **2.9 小时**（并行 6 路）。
 *   → 「改一行代码 → 验证链路通不通」如果每次都要等 3 小时，**迭代效率归零**。
 *   → 必须能**小批量反复验证**（12 条 / 2 路 ≈ 3 分钟），
 *     确认「链路通 + 结果能解析 + 状态分类正确」之后，再开全量。
 *
 * 用法：
 *   MUTATION_ONLY=M1,M5,M7      只跑这三条
 *   MUTATION_ONLY=M1-M10        只跑 M1 到 M10（闭区间）
 *   MUTATION_MAX=20             只跑清单前 20 条
 */
function subsetFilter(list){
  const only = process.env.MUTATION_ONLY;
  const max = Number(process.env.MUTATION_MAX || 0);
  let out = list;
  if (only){
    const want = new Set();
    for (const part of String(only).split(",")){
      const s = part.trim();
      if (!s) continue;
      const m = /^([A-Za-z]+\d+)\s*-\s*([A-Za-z]+\d+)$/.exec(s);
      if (m){
        const pre = m[1].replace(/\d+$/, "");
        const a = Number(m[1].replace(/\D+/g, ""));
        const b = Number(m[2].replace(/\D+/g, ""));
        for (let i = a; i <= b; i++) want.add(pre + i);
      }else{
        want.add(s);
      }
    }
    out = out.filter(m => want.has(String(m.id)));
  }
  if (max > 0) out = out.slice(0, max);
  return out;
}
const MUTATION_LIST = subsetFilter(MUTATIONS);
if (process.env.MUTATION_ONLY || process.env.MUTATION_MAX){
  console.log("⚙️ 子集模式：本次只跑 " + MUTATION_LIST.length + " / " + MUTATIONS.length + " 条");
}

/* ============ 跑起来 ============ */
/**
 * ⚠️ **r70 · 性能改造：拷贝从「逐文件复制」换成「APFS 写时复制克隆」**
 *
 * 🔴 **为什么必须改**（实测数据，2026-10-31）：
 *   - 旧实现（逐文件 `fs.copyFileSync`）：**单次整仓拷贝 77 秒**
 *   - 新实现（`cp -Rc` 克隆）：**单次 1.7 秒** → **快 45 倍**
 *   - 变异清单 **659 条** → 旧实现单条成本 ≈ 77s（拷贝）+ 214s（minicheck）= **291 秒**
 *     → 串行总耗时 ≈ **53 小时**（实测跑到第 25 条时已用 49 分钟，与此推算吻合）
 *   - 新实现单条成本 ≈ 1.7s + 214s ≈ **216 秒** → 串行 ≈ **40 小时**
 *
 * ⚠️ **为什么 `cp -Rc` 是安全的**（APFS 写时复制 = clonefile）：
 *   - 克隆出来的副本与源**逻辑独立**：副本里写文件**不会**回写源目录；
 *   - 源目录**不被修改**（变异只写在副本里）→ 与原实现的语义完全一致；
 *   - ⚠️ **必须有回退**：`cp -Rc` 在不支持 clonefile 的文件系统上会失败
 *     → **必须保留 `copyTree` 逐文件回退路径**（不能只留快路径）。
 */
/**
 * ⚠️ **r71 · 克隆排除清单** —— 哪些目录**不拷进副本**。
 *
 * 🔴 **为什么必须有**（实测踩过）：
 *   上一轮在仓库里留了探针目录 `.probe-mini`（97M，含 `.git` pack + `node_modules/jsdom`），
 *   → 变异闸克隆工作区时把它**又克隆进去**（还套了一层 `.probe-hang/.probe-mini/`）→
 *   → 工作区文件数 **20670**（真实只有 833）→ 基线从 **1 分 20 秒** 劣化到 **10 分钟+**，
 *   → 副本里 minicheck 卡死（只跑出 14 条断言）→ **所有测量数据全部失真**。
 *   → **教训：任何在仓库里跑的探针/临时产物，必须排除，否则它会把自己复制成 N 份。**
 *
 * ⚠️ **排除标准只有一条：不被任何闸门判据引用**。
 *   - ✅ `node_modules`（52M）—— 变异闸零外部依赖
 *   - ✅ `.git`（18M）—— 不需要版本信息
 *   - ✅ `.zcode` / `.workbuddy` —— 全部闸门脚本里 **grep 零命中** → 不被引用
 *   - ✅ `.e2e` —— **目录已迁 `docs/testing/`（2026-11-02 迁移），键保留防回归**
 *     （防将来 fullstack-e2e 重建 `.e2e/` 时漏排除；两文件逐字一致约束下不单侧删除）
 *   - ✅ `docs/testing/cycles`（多段路径）—— 2026-11-02 迁移新增：884K PNG+fixtures 的测试周期资产，
 *     全部闸门判据只引用 `docs/testing/L3真机验收清单.md` 一份（minicheck 四文件对账 + M305 变异），
 *     它在 `docs/testing/` 根下 → **只能排除 cycles/，不能排除整个 docs/testing**
 *     （2026-11-02 实测：整目录排除让副本缺 L3 清单 → 基线自检红在 DoD 96/103）
 *   - ✅ `.probe-*` / `.mut*` / `expiry-mutation-*` —— 探针与变异闸自己的残留
 *   - ❌ **快照目录必须保留**（15M）—— 2026-11-02 迁移后位置：
 *     `docs/requirements/expiry/history/snapshots/`（r8–r24）+ `docs/development/project/history/snapshots/`（r61/r62）。
 *     `tools/selfcheck.js` 的 DoD 91 判据是
 *     `fs.existsSync(ROOT + "/docs/requirements/expiry/history/snapshots")`
 *     → 副本里没有它 → 被判为「快照或副本」→ **仓库级指标全部跳过**（降级作用域）
 *     → 变异闸在副本里跑的**不是同一套判据** → 覆盖度静默下降 = **假绿**。
 *     ⚠️ 这是「排除清单」最容易造成假绿的地方：**排除之前必须 grep 判据引用**。
 *
 * ⚠️ **主进程与 worker 的排除清单必须逐字一致** —— 两边各自克隆，
 *   清单不一致 → 主进程基线副本与 worker 变体副本的**判据作用域不同** → 结论不可比。
 */
const CLONE_EXCLUDE = [
  "node_modules", ".git", ".e2e", ".zcode", ".workbuddy",
  "docs/testing/cycles",
  ".probe-mini", ".probe-hang", ".mutwork", ".mutbase"
];
// 2026-11-02 迁移（S3）：CLONE_EXCLUDE 出现多段路径（"docs/testing/cycles"）后，
// 原单段目录名匹配在 copyTree 慢路径永不命中（快路径 rmSync(path.join(dst, junk)) 不受影响）
// → isExcluded 接受第二参数 rel（相对仓库根的完整路径，copyTree 递归传入），
//   先整段精确匹配，再做「排除项是当前路径的祖先目录」的前缀匹配（x + "/"）。
// ⚠️ 与 mutation-worker.js 的同名函数逐字一致（见顶部清单一致性约束）。
function isExcluded(name, rel){
  const p = rel || name;
  for (const x of CLONE_EXCLUDE){
    if (p === x || p.startsWith(x + "/")) return true;
  }
  return /^\.(probe|mut)[-.]/.test(name) || /^expiry-mutation-/.test(name);
}
function copyTree(src, dst, rel){
  fs.mkdirSync(dst, { recursive: true });
  for (const e of fs.readdirSync(src, { withFileTypes: true })){
    const r = rel ? rel + "/" + e.name : e.name;
    const s = path.join(src, e.name), d = path.join(dst, e.name);
    if (e.isDirectory()){
      if (isExcluded(e.name, r)) continue;
      copyTree(s, d, r);
    } else {
      fs.copyFileSync(s, d);
    }
  }
}
/**
 * ⚠️ **r70 · 新增：克隆式整仓拷贝（快路径）+ 逐文件回退（慢路径）**
 *
 * 快路径用 macOS 的 `cp -Rc`（`--clone` = APFS 写时复制）：
 *   - **写时复制** = 只复制「目录项」不复制「文件内容」→ 克隆 97MB 只要 ~1.7s；
 *   - 副本与源**逻辑独立**（在副本里写文件不影响源）→ 语义与逐文件复制一致。
 *
 * ⚠️ **为什么必须保留回退**：`cp -Rc` 依赖 APFS clonefile；
 *   在不支持的文件系统（网络盘 / 非 APFS 卷）上会直接失败 →
 *   → **回退到逐文件复制**，否则变异闸在那些环境里直接跑不起来。
 */
function cloneTree(src, dst){
  // ⚠️ **`cp -Rc src dst` 在 dst 已存在时会把 src 拷成 `dst/src`**（嵌套！）→
  //   → 现象是「闸门报 MODULE_NOT_FOUND」而不是「报出目标断言失败」（实测踩过，很难一眼看出）。
  //   → **必须先把 dst 删干净**；删不掉就**换一个新目录名**，绝不能让它嵌套。
  try{
    if (fs.existsSync(dst)) fs.rmSync(dst, { recursive: true, force: true });
  }catch(e){
    // ⚠️ **删不掉就用「带随机后缀」的新目录** → 绝不复用可能已存在的路径。
    const alt = dst + "-" + Date.now() + "-" + Math.floor(Math.random()*1e6);
    return cloneTree(src, alt);
  }
  // ⚠️ **`src + "/."`** —— 拷贝「src 的内容」而不是「src 这个目录」→ 不会多出一层同名目录。
  const r = spawnSync("cp", ["-Rc", src + "/.", dst], { stdio: "pipe" });
  if (r.status === 0 && fs.existsSync(dst)){
    // 克隆成功后删掉用不上的目录（**只删副本里的，不碰源**）
    // ⚠️ `node_modules`（52MB）+ `.git`（18MB）占整仓 70% → 变异闸零外部依赖，纯拷贝浪费
    // ⚠️ **排除清单必须与 worker 逐字一致**（见上方 CLONE_EXCLUDE 的说明）。
    for (const junk of CLONE_EXCLUDE){
      try{ fs.rmSync(path.join(dst, junk), { recursive: true, force: true }); }catch(e){}
    }
    return dst;
  }
  try{ copyTree(src, dst); return dst; }
  catch(e){ return null; }
}
/**
 * 递归删目录（**只用于本检查器自己建的临时目录**）。
 * ⚠️ 为什么需要它：每个变体都要整仓拷贝一份（≈17MB），
 *   N 个变体全留着 = 峰值 N×17MB → 实测 168 条时一次跑要 2.4GB，
 *   机器上再留几个历史目录就 **ENOSPC**，变异闸**跑到一半崩掉**、结果无处可查。
 *   → 用完即删，峰值占用 = 1 份整仓。
 */
function rmDir(dir){
  try{
    fs.rmSync(dir, { recursive: true, force: true });
  }catch(e){}
}
/**
 * 🔴 **r71 · 第五轮：等 stdout flush 完再退出**
 *
 * **为什么需要**：stdout 被重定向到**文件 / 管道**时是**异步写**；
 * `main()` 返回 → 进程自然退出 → **未 flush 的缓冲被丢弃**。
 * 实测：并行跑时**整段汇总（抓到/漏网/变异坏了/锚点质量）消失**，退出码却是 0
 *      → 跑完**看不到四本账** → 结论不可信。
 * ⚠️ stderr 是**同步**写 → 所以在汇总前插一行 `console.error` 就能「治好」这个现象
 *    —— 那只是**把时序拖长**，不是真的修好。
 *
 * **修法**：写一个空串触发 flush，再等它的回调（回调在数据真正落盘后触发）。
 * ⚠️ **必须有超时兜底** —— 万一 flush 永不回调（极端情况），不能把闸门挂死。
 */
function flushStdout(){
  return new Promise(function(resolve){
    let done = false;
    const finish = function(){ if (!done){ done = true; resolve(); } };
    try{
      // ⚠️ `write("")` 在 Node 里**不保证**触发一次实际写入 → 用 "\n" 保险
      const ok = process.stdout.write("\n", function(){ finish(); });
      // ⚠️ `write` 返回 false = 内部缓冲已满 → 必须等 'drain'，否则还是可能丢
      if (ok === false && process.stdout.once){
        process.stdout.once("drain", function(){ finish(); });
      }
    }catch(e){ finish(); return; }
    // ⚠️ **超时兜底**：flush 永不回调时不能挂死闸门（5 秒足够写完几十 KB）
    const t = setTimeout(finish, 5000);
    if (t && t.unref) t.unref();
  });
}
/**
 * 跑闸门：selfcheck（前三闸的原型侧）+ minicheck（小程序侧）。
 *
 * ⚠️ **为什么要分两段跑**：
 *   `tools/selfcheck.js` 守的是 **H5 原型**；`tools/minicheck.js` 守的是 **小程序端**。
 *   变异打到 `miniprogram/**` 或 `tools/minicheck.js` 上时，**只有 minicheck 能抓到** →
 *   → 这两类变异必须**同时**跑 minicheck，否则会出现「小程序端的断言是恒真的假绿」。
 *   → 打到 prototype/PRD/docs 上的变异，selfcheck 就够了（不必多花一倍时间）。
 *
 * ⚠️ minicheck 里的 A6 组会**再跑一遍** selfcheck / dod → 变异循环里会慢一倍。
 *   → 用 `MINICHECK_NO_SUBGATES=1` 让它**跳过那两条**（外层已经跑过 selfcheck 了），
 *      **跳过是显式的、且会打印原因**，不静默放过。
 */
function runGates(dir, m){
  const out = [];
  let ok = true;
  const s = runSelfcheck(dir);
  if (!s.ok) ok = false;
  out.push(s.out);
  // ⚠️ **哪些变异要加跑 minicheck**：
  //   打到 `miniprogram/**` / `tools/minicheck.js` → 只有 minicheck 能抓到；
  //   打到 `docs/requirements/expiry/prd.md`（原 docs/PRD.md）→ **也要加跑** ——
  //   minicheck 里有「PRD §6.4 校验表的失败提示 ↔ i18n 字典逐字一致」等 12 处读 PRD 的断言，
  //   只跑 selfcheck 的话，这些断言在 PRD 变异下**不会被验到**（恒真的假绿）。
  // ⚠️ **r26 补**：规则化成「**凡 minicheck 读到的文件，打在它上面的变异都必须跑 minicheck**」——
  //   此前 `project.config.json` / `.gitignore` / `docs/现状梳理.md`（现 handoff.md）都不在名单里，
  //   而 minicheck 明明读了这三个（miniprogramRoot / 基础库 libVersion / `miniprogram_npm/` / 变异条数）→
  //   **打在这些文件上的变异根本不会被验到**（潜伏缺口：清单里恰好还没有变异打它们，所以一直没暴露）。
  // ⚠️ **r31 补充**：第四闸的 DoD 103 守卫会读 `README.md` / `docs/requirements/GLOSSARY.md` /
  //   `tools/docnums.js`（文档数字登记表）→ **打在它们上面的变异必须跑第四闸**，
  //   否则第四闸那几条断言在副本里根本不会被验到 = **恒真的假绿**。
  // ⚠️ **2026-11-02 迁移（T11）**：原 docs/PRD.md 拆分后，minicheck 的读取面变为
  //   `expiry/prd.md`（12 处）+ `project/prd.md`（:358 路由对账）+ F-02 子文档（语音/OCR 文案）+
  //   `ux-spec` + `handoff` → 白名单同步纳入 expiry/prd.md、**全部 7 份 F 子文档**（保守全集：
  //   变异 from 句在 F 子文档间按拆分平移，selfcheck 改为直接读子文档，minicheck 后续也可能读）、
  //   project/prd.md、GLOSSARY、handoff 新路径；**另补两条迁移前就漏的**：
  //   `docs/testing/L3真机验收清单.md`（minicheck 四文件对账 + r61 守卫**直读**它 → r26 规则必须纳入，
  //   原 docs/L3真机验收清单.md 从未在名单里 = M305 一直只跑 selfcheck）与
  //   `docs/requirements/expiry/platform-risks.md`（minicheck 不读，按 T11「文档变异 needMini 全真」保守纳入，
  //   M138/M139/M141 多跑一次第四闸无假绿风险）。
  //   ⚠️ 此数组与 costOf 里的副本、mutation-worker.js:184 共三文件六处**逐字一致**，
  //   漏改任何一处 = 该文件上的变异**静默漏跑第四闸**（不红、不进四本账）→ 用
  //   `.zcode/doc-migration/t11-check.js` 收口验证。
  const MINI_READS = ["project.config.json", ".gitignore", "docs/requirements/handoff.md",
                      "README.md", "docs/requirements/GLOSSARY.md", "tools/docnums.js",
                      "docs/requirements/expiry/prd.md", "docs/requirements/project/prd.md",
                      "docs/requirements/project/prototypes/ux-spec.md",
                      "docs/requirements/expiry/platform-risks.md", "docs/testing/L3真机验收清单.md",
                      "docs/requirements/expiry/requirements/F-01-首页.md",
                      "docs/requirements/expiry/requirements/F-02-添加与识别.md",
                      "docs/requirements/expiry/requirements/F-03-详情.md",
                      "docs/requirements/expiry/requirements/F-04-分类.md",
                      "docs/requirements/expiry/requirements/F-05-设置.md",
                      "docs/requirements/expiry/requirements/F-06-提醒.md",
                      "docs/requirements/expiry/requirements/F-07-数据持久化.md"];
  const needMini = m && (m.file === "*"
    || String(m.file).indexOf("miniprogram/") === 0
    || m.file === "tools/minicheck.js"
    || m.file === "docs/requirements/expiry/prd.md"
    || MINI_READS.indexOf(m.file) >= 0);
  if (needMini){
    const mc = runMinicheck(dir);
    if (!mc.ok) ok = false;
    out.push(mc.out);
  }
  return { ok: ok, out: out.join("\n") };
}
function runMinicheck(dir){
  try{
    // ⚠️ **r71 · timeout 必须 ≥ 实测耗时** —— `tools/minicheck.js` 实测 **214 秒**（本机 IO 慢），
    //   在**临时副本**里更慢 → 原来的 **120 秒**必然超时 → 报「基线自检就是红的」
    //   → 那是**假红**（闸门其实全绿，只是慢）。→ 提到 **600 秒**。
    // ⚠️ **必须显式 `encoding:"utf8"`** —— 否则 `e.stdout` 是 **Buffer** →
    //   `Buffer + Buffer` = `"[object Object]"` → **失败原因全丢**（看不出红在哪条断言）。
    execFileSync(process.execPath, [path.join(dir, "tools", "minicheck.js")],
                 { cwd: dir, stdio: "pipe", timeout: 600000, encoding: "utf8",
                   env: Object.assign({}, process.env, { MINICHECK_NO_SUBGATES: "1" }) });
    return { ok: true, out: "" };
  }catch(e){
    return { ok: false, out: String(e.stdout || "") + String(e.stderr || "") };
  }
}
function runSelfcheck(dir){
  try{
    // ⚠️ **r71**：实测 **27 秒**，副本里更慢 → 60 秒偏紧 → 提到 **300 秒**。
    execFileSync(process.execPath, [path.join(dir, "tools", "selfcheck.js")],
                 { cwd: dir, stdio: "pipe", timeout: 300000, encoding: "utf8" });
    return { ok: true, out: "" };
  }catch(e){
    return { ok: false, out: String(e.stdout || "") + String(e.stderr || "") };
  }
}

// ⚠️ **清单内不得存在 (file, from, to) 完全相同的两条**（测试官第十一轮 🟠R-5）——
//   重复条目 = **覆盖条数虚高**（实际互异变异比清单条数少），
//   且会让「本轮新增 N 条变异」的口径失真（实测 M60 与 M5 逐字节相同）。
{
  const seen = new Map();
  const dups = [];
  for (const m of MUTATION_LIST){
    const key = m.file + "\u0000" + m.from + "\u0000" + m.to;
    if (seen.has(key)) dups.push(m.id + " 与 " + seen.get(key));
    else seen.set(key, m.id);
  }
  if (dups.length){
    console.log("✗ 变异清单存在**完全重复**的条目（覆盖条数虚高）：" + dups.join(" / "));
    process.exit(1);
  }
}

/**
 * ⚠ **进程还活着吗**（给「上一轮遗留目录」的归属判定用）。
 *   `process.kill(pid, 0)` = 发 0 号信号 = **只探测、不投递** → 目标活着就返回，死了就抛 ESRCH。
 * ⚠️ **只有 ESRCH 才算「不在了」** —— **EPERM 是「进程在、只是我们没权限」**
 *   （比如别人的 root 进程）→ 必须**当活着** → 否则会误删一个正在跑的变异闸的目录。
 * ⚠️ 方向是安全的：PID 回收导致「把活的判成死的」不会发生（只会把死的判成活的 → 少删，不误删）。
 */
function isAlive(pid){
  try{ process.kill(pid, 0); return true; }
  catch(e){ return !(e && e.code === "ESRCH"); }
}

/**
 * ⚠ **启动时回收「上一轮遗留」的临时目录**（r26 批次⑳⑩）。
 *
 *   每个变体末尾的 `finally { rmDir(dir) }` 覆盖的是**正常跑完一条变体**；
 *   进程被 **SIGINT / SIGTERM**（Ctrl-C / `kill` / CI 超时）**硬杀**时，`finally` 不执行
 *   → 临时目录里的整仓副本会留在磁盘上（实测：一次中断留 1 份 ≈17–34MB；更早的版本没做「用完即删」时是 ≈2.4GB）。
 *
 * ⚠️ **为什么不在主进程里注册信号监听来清理**（2026-10-23 实测踩到的坑，**差点当成修复发出去**）：
 *   ① Node 里**一旦给 SIGINT 注册了 JS 监听**，就**顶掉**了默认的「收到信号即终止」行为；
 *   ② 而本脚本的主循环是**全同步**的（`spawnSync` 占死事件循环）→ **事件循环永远不转**
 *      → 信号回调**永远等不到执行** → 后果不是「清理没做」，而是「**Ctrl-C 直接失效**」
 *      （实测：发整组 SIGINT 后进程继续跑了 90 秒不停）。
 *   → 所以：**主进程保持默认信号语义**（Ctrl-C 立即终止），清理改由**启动时清遗留**承担。
 *
 * ⚠️ **删之前必须判归属**：
 *   ① 有归属标记（`.owner-pid`）→ 判那个 PID 是否还活着；**活着就不动**
 *      （两个终端并发跑变异闸是常见场景 → 不判就会误删别人正在跑的那份）；
 *   ② 没有归属标记（更早的命名 / 被打断在写标记之前）→ 只能靠「是不是很旧」判
 *      （正在跑的旧版闸门会持续建删变体目录 → **mtime 是新的** → 不会被误删）。
 */
function pruneStaleTmp(){
  let names = [];
  try{ names = fs.readdirSync(os.tmpdir()); }catch(e){ return; }
  const now = Date.now();
  for (const n of names){
    if (n.indexOf("expiry-mutation-") !== 0) continue;
    const full = path.join(os.tmpdir(), n);
    let pid = 0;
    try{ pid = Number(String(fs.readFileSync(path.join(full, ".owner-pid"), "utf8")).trim()); }catch(e){ pid = 0; }
    if (pid > 0){
      if (isAlive(pid)) continue;                     // ⚠ 另一个正在跑的 → 不动
      rmDir(full);
      continue;
    }
    try{
      if (now - fs.statSync(full).mtimeMs > 3600 * 1000) rmDir(full);
    }catch(e){}
  }
}
// ⚠️ **必须先清遗留、再建本次的** —— 顺序反了会把「自己这一轮」当成遗留删掉。
pruneStaleTmp();

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "expiry-mutation-"));
/** ⚠️ 归属标记：这一份临时目录属于哪个进程 → 下一轮据此判断能不能删 */
try{ fs.writeFileSync(path.join(tmp, ".owner-pid"), String(process.pid)); }catch(e){}

console.log("变异检查器   " + new Date().toISOString().slice(0, 19).replace("T", " "));
console.log("工作副本     " + tmp + "\n");

/**
 * ⚠️ **r70**：并行分支用了顶层 `await` → 整个主流程必须包在 async IIFE 里。
 *   ⚠️ **不能直接用顶层 await** —— 这个文件是 CommonJS（`require`）→ 顶层 await 非法。
 */
async function main(){

/**
 * **变异锚点占位符** —— 解决「锚点里写死规格数字 → 必然锚点失配」这一类必然发生的坑。
 *
 * ⚠️ 实测事故（M155，r25）：锚点写成 `| PRD 行数 | 3041 |` →
 *   PRD 一改（3048）、交接文档同批回填 → **锚点失配** → 闸门记成「漏网」→
 *   看起来像「有一条断言是假绿」，其实**变异本身坏了**（两件事不能混为一谈）。
 *   → 每次回填基线表都要同步改锚点 = **迟早会忘**（文档里那行注记就是在描述这个坑）。
 * → 正确做法：**锚点里不放规格数字**，改用占位符，运行时按**当前实测值**解析。
 *
 * ⚠️ 口径必须与 `tools/selfcheck.js` 的 `wc:` 口径**完全一致**（`split("\n").length - 1`），
 *   否则「锚点解析出的数」与「表里写的数」会差 1 → 又变成锚点失配。
 */
const ANCHOR_PLACEHOLDERS = {
  __PRD_LINES__: function(){
    // 2026-11-02 迁移：docs/PRD.md → docs/requirements/expiry/prd.md（口径与 selfcheck 的 wc: 一致）
    const p = path.join(ROOT, "docs/requirements/expiry/prd.md");
    return String(fs.readFileSync(p, "utf8").split("\n").length - 1);
  },
  /* ⚠️ r31：**文档数字**类锚点的占位符 ——
     文档里那些「实测规模数字」每轮都会变（加了断言 → 自检数变了；加了变异 → 变异数变了）
     → 锚点里写死数字 = **必然锚点失配**（闸门会把「变异没打上」误报成「漏网」）。
     ⚠️ 口径**直接取 `tools/docnums.js`**（守卫用的同一份）→ 锚点与守卫不可能各用一套口径。 */
  __M_COUNT__:         function(){ return String(docnums.MEASURES.countM()); },
  __SELFCHECK_COUNT__: function(){ return String(docnums.MEASURES.countSelfcheck()); },
  __MINICHECK_COUNT__: function(){ return String(docnums.MEASURES.countMinicheckSubprocess()); },
  __CORE_EXPORTS__:    function(){ return String(docnums.MEASURES.countCoreExports()); },
  __L1_TESTS__:        function(){ return String(docnums.MEASURES.countL1Tests()); }
};
function resolveAnchor(s){
  return String(s).replace(/__[A-Z0-9_]+__/g, function(tok){
    return Object.prototype.hasOwnProperty.call(ANCHOR_PLACEHOLDERS, tok)
      ? ANCHOR_PLACEHOLDERS[tok]()
      : tok;                                   // 未知占位符**原样保留**（→ 匹配不上 → 锚点失配，可被发现）
  });
}

/**
 * ⚠️ **变异产物可解析性体检**（r44 加）——
 *   变异必须**只改语义**，不能把源文件改成语法 / JSON 非法。
 *   非法产物的后果：闸门是**靠崩溃**抓到的（JSON.parse 抛错 / require 抛 SyntaxError），
 *   **不是**靠目标守卫的断言抓到的
 *   → 目标守卫被删掉或写坏时，这条变异照样「被抓到」→ 闸门照样绿
 *   → **对目标守卫没有区分力 = 假绿**（实测：M169「影子键改异步」与 M412「删 app.json 路由」两条）。
 *   → 这类变异必须被**单独报出来**，不能混进「抓到」里充数。
 * @returns {string|null} 解析不了时返回原因；能解析返回 null
 */
function syntaxBroken(file, code){
  if (/\.json$/.test(file)){
    try { JSON.parse(code); } catch(e){ return "JSON 非法（" + String(e.message).slice(0, 60) + "）"; }
  } else if (/\.js$/.test(file)){
    try { new (require("vm").Script)(code, { filename: file }); }
    catch(e){ return "JS 语法错误（" + String(e.message).slice(0, 60) + "）"; }
  }
  return null;   // html / md / wxml / wxss：没有解析器概念，不判
}

// 0. 基线：未变异时必须全绿（否则下面的「变异后变红」没有意义）
cloneTree(path.resolve(ROOT), path.join(path.resolve(tmp), "base"));
let base = runGates(path.join(path.resolve(tmp), "base"), { file: "*" });

/**
 * ⚠️ **r71 · 基线自校准** —— 基线红在「文档数字漂移」上时，**先自动回填再重判**。
 *
 * 🔴 **为什么必须做**（实测的自我锁死链）：
 *   改 `tools/mutation-check.js`（或任何被 DoD 103 数字守卫盯着的文件）
 *     → 行数变 → `docs/requirements/handoff.md`（2026-11-02 迁移：原 docs/现状梳理.md）里的行数过期
 *     → 第四闸基线红（「文档里的实测规模数字必须与实测一致」）
 *     → 变异闸判定「基线恒红 → 变异检查无意义」→ **直接 exit(1)**
 *     → **变异闸自己改不动自己**（改一行 → 闸门就锁死 → 只能手工跑 sync_docnums 才能解锁）
 *   → 这是 r71 最初要解决的那个问题（基线恒红无意义），只是**对象换成了变异闸自己**。
 *
 * ✅ **修法**：基线红时，**先在副本里跑一次 `sync_docnums.js`**（它会把过期数字自动改对），
 *   再重跑基线 → 通常就绿了。
 *   → 闸门变成**自校准**的：改代码不用再手工同步文档数字。
 *
 * ⚠️ **只在「失败原因确实是文档数字漂移」时才自校准** ——
 *   别的红项（真缺陷）不能被顺手改掉，必须照实报出来。
 *   → 判据：基线输出里出现 DoD 103 / 「实测规模数字」字样。
 */
function isDocNumberDrift(out){
  return /实测规模数字|DoD 103/.test(String(out || ""));
}
if (!base.ok && isDocNumberDrift(base.out)){
  console.log("ℹ️ 基线红在「文档数字漂移」上 → 自动回填后重判（闸门自校准）…");
  const baseDir = path.join(path.resolve(tmp), "base");
  try{
    execFileSync(process.execPath, [path.join(baseDir, "tools", "sync_docnums.js")],
      { cwd: baseDir, stdio: "pipe", timeout: 600000, encoding: "utf8" });
    console.log("  ✓ 已在副本里回填文档数字");
  }catch(e){
    console.log("  ⚠️ 回填失败：" + String(e.message || e).slice(0, 120));
  }
  base = runGates(baseDir, { file: "*" });
  console.log(base.ok
    ? "✓ 基线自检全绿（自动回填文档数字后）"
    : "✗ 基线自检就是红的 —— 变异检查无意义，先修基线\n" + (base.out.match(/^[^\n]*✗[^\n]*$/gm) || []).slice(0, 10).join("\n") + "\n[输出末尾]\n" + base.out.split("\n").slice(-6).join("\n"));
} else {
  console.log(base.ok
    ? "✓ 基线自检全绿（未变异）"
    : "✗ 基线自检就是红的 —— 变异检查无意义，先修基线\n" + (base.out.match(/^[^\n]*✗[^\n]*$/gm) || []).slice(0, 10).join("\n") + "\n[输出末尾]\n" + base.out.split("\n").slice(-6).join("\n"));
}
if (!base.ok) process.exit(1);

console.log("");
// ⚠️ **r45：把「变异质量」与「守卫失效」分成两本账** ——
//   「漏网」= 变异**打上了**、但目标守卫没红 → **守卫真的没区分力**（要修守卫）；
//   「锚点失配 / 锚点不唯一」= 变异**压根没打上** → 这条变异是**死的**（零区分力）→ 要修**锚点**。
//   ⚠️ **两件事混在一起会掩盖真相**（r43 的教训：M155 锚点失配被报成「漏网」，看起来像有一条假绿断言，
//   其实是自己写的锚点过期了）→ 现在**分桶单列**，且**都必须为 0**。
//   ⚠️ 实测（r45）：**M336 从 r44 起就一直打不上**（r44 给 §3.2 那行加了「/ 变异坏了 0」却没同步锚点）
//   → 它在每一轮都被混进「漏网」，而那一轮的现象是「多了一条漏网」，没人往「锚点过期」上想 → **藏了一年**。
let caught = 0, missed = [], broken = [], mismatch = [];

/**
 * ⚠️ **r70 · 并行化**：把变异清单分片派给 N 个 worker 子进程。
 *
 * 🔴 **为什么必须并行**（实测，2026-10-31）：
 *   - 单条变异成本 = 拷贝 **1.7s**（`cp -Rc` 克隆后）+ minicheck **214s** + selfcheck **27s**
 *   - 659 条串行 ≈ **40 小时** → 实测跑到第 25 条时已用 49 分钟（与推算吻合）
 *   - 本机 **8 核** → 并行 6 路 ≈ **6.7 小时**
 *
 * ⚠️ **为什么 worker 走独立文件 `tools/mutation-worker.js`**：
 *   主进程顶层会**立即跑基线自检 + 建临时目录 + pruneStaleTmp** →
 *   子进程 require 主脚本会**重复跑基线**（浪费 4 分钟 × N），
 *   而且会和主进程抢 `pruneStaleTmp`（互删对方的临时目录）。
 *   → worker 用 `MUTATION_WORKER=1` 环境变量跳过这些副作用。
 *
 * ⚠️ **为什么结果走 stdout 最后一行 JSON**：
 *   并行时各 worker 的自由文本输出会交错 → 必须有**结构化边界**才能合并。
 *
 * ⚠️ **为什么按「代价」分片而不是按条数均分**：
 *   需跑 minicheck 的变异 ≈ 240s，只需跑 selfcheck 的 ≈ 30s（差 8 倍）→
 *   均分会让某一片全是重变异 → **尾部长尾**（最后一片拖到天亮）。
 *   → 先按 file 分组（**同 file 归同片 → 吃文件系统 page cache**），再贪心装箱。
 */
const PARALLEL = Math.max(1, Math.min(8, Number(process.env.MUTATION_PARALLEL) || 6));
if (MUTATION_LIST.length > 1 && PARALLEL > 1){
  console.log("并行度 " + PARALLEL + " 路（变异 " + MUTATION_LIST.length + " 条）\n");

  // ⚠️ 2026-11-02 迁移（T11）：与 runGates 里的 MINI_READS / needMini 同步改（三文件六处逐字一致）。
  const MINI_READS = ["project.config.json", ".gitignore", "docs/requirements/handoff.md",
                      "README.md", "docs/requirements/GLOSSARY.md", "tools/docnums.js",
                      "docs/requirements/expiry/prd.md", "docs/requirements/project/prd.md",
                      "docs/requirements/project/prototypes/ux-spec.md",
                      "docs/requirements/expiry/platform-risks.md", "docs/testing/L3真机验收清单.md",
                      "docs/requirements/expiry/requirements/F-01-首页.md",
                      "docs/requirements/expiry/requirements/F-02-添加与识别.md",
                      "docs/requirements/expiry/requirements/F-03-详情.md",
                      "docs/requirements/expiry/requirements/F-04-分类.md",
                      "docs/requirements/expiry/requirements/F-05-设置.md",
                      "docs/requirements/expiry/requirements/F-06-提醒.md",
                      "docs/requirements/expiry/requirements/F-07-数据持久化.md"];
  const costOf = function(m){
    const f = String(m.file);
    const needMini = f === "*" || f.indexOf("miniprogram/") === 0
      || f === "tools/minicheck.js" || f === "docs/requirements/expiry/prd.md" || MINI_READS.indexOf(f) >= 0;
    return needMini ? 8 : 1;                    // 相对代价（minicheck ≈ selfcheck 的 8 倍）
  };
  const byFile = new Map();
  for (const m of MUTATION_LIST){
    const k = String(m.file);
    if (!byFile.has(k)) byFile.set(k, []);
    byFile.get(k).push(m);
  }
  const shards = [];
  for (let i = 0; i < PARALLEL; i++) shards.push({ cost: 0, items: [] });
  const groups = [...byFile.values()].map(g => ({ cost: g.reduce((s, m) => s + costOf(m), 0), items: g }));
  groups.sort((a, b) => b.cost - a.cost);
  /**
   * ⚠️ **r71 · 分片策略：经典 LPT（最长处理时间优先 → 放进当前最轻的片）**
   *
   * 🔴 **我一度把它改错成「放进最重的片」，结果并行度形同虚设**（务必记住）：
   *   - 经典 LPT（最小化 makespan）：**组按代价降序，每个组放进当前代价最小的片**。
   *   - ❌「放进最重的片」＝把工作**堆到同一片** → 其余片全空 → 并行度 = 1。
   *     实测（12 条 / 2 路）：分片代价 `33 / 0`（条数 `12 / 0`）→ 一半算力闲置。
   *
   * ⚠️ **r71 · 超大文件组必须二次拆分（消除长尾）**：
   *   分组键是「目标文件」→ `miniprogram/utils/kit.js` 一组就 **120 条重变异**（代价 960）。
   *   → 组不可拆时，P=6 最重片 = 202min（1.39×）、P=8 最重片 = 202min（**1.86×**）→
   *     → 墙钟被**一个文件组**卡死 → 并行度再高也没用。
   *   → **实测每条变异都是独立 `cloneTree` 整个仓库**（副本用完即删）→
   *     **组内拆开没有任何技术障碍**；「同 file 归同片吃 page cache」的收益
   *     本来就存在（源目录是同一个，克隆走 APFS clonefile）。
   *   → 因此：**代价超过「单片目标预算」的组，按条数均分成若干块再装箱**。
   *   实测（659 条全量，代价函数 = 重 8 / 轻 1）：
   *     组不可拆：P=6 最重 202min（1.39×）、P=8 最重 202min（1.86×）
   *     可拆分  ：P=6 最重 145min（1.00×）、P=8 最重 109min（1.01×）
   */
  const SHARD_BUDGET = Math.max(1, Math.ceil(groups.reduce((s, g) => s + g.cost, 0) / PARALLEL));
  const chunks = [];
  for (const g of groups){
    if (g.cost <= SHARD_BUDGET){
      chunks.push(g);                       // 小组：整块装箱
    }else{
      // 大组：按条数均分成若干块，每块代价尽量接近预算
      const n = Math.ceil(g.cost / SHARD_BUDGET);
      const per = Math.ceil(g.items.length / n);
      for (let i = 0; i < g.items.length; i += per){
        const part = g.items.slice(i, i + per);
        chunks.push({ cost: part.reduce((s, m) => s + costOf(m), 0), items: part });
      }
    }
  }
  chunks.sort((a, b) => b.cost - a.cost);
  for (const g of chunks){
    let min = shards[0];
    for (const s of shards) if (s.cost < min.cost) min = s;
    min.items.push(...g.items);
    min.cost += g.cost;
  }
  console.log("分片代价：" + shards.map(s => s.cost).join(" / ") + "（条数：" +
              shards.map(s => s.items.length).join(" / ") + "）");
  {
    const costs = shards.map(s => s.cost);
    const avg = costs.reduce((a, b) => a + b, 0) / costs.length;
    console.log("  策略：LPT（代价降序 → 放进当前最轻的片）| 最重片/均价 = " +
                (Math.max.apply(null, costs) / avg).toFixed(2) +
                "×（> 1.30 说明仍有长尾）");
  }
  console.log("");

  const workerPath = path.join(__dirname, "mutation-worker.js");
  if (!fs.existsSync(workerPath)){
    console.log("✗ 找不到 tools/mutation-worker.js → 无法并行");
    process.exit(1);
  }
  const workerProcs = [];
  for (let i = 0; i < shards.length; i++){
    const s = shards[i];
    if (!s.items.length) continue;
    const workRoot = path.join(tmp, "w" + i);
    const child = spawn(process.execPath, [workerPath], {
      stdio: ["pipe", "pipe", "pipe"],
      env: Object.assign({}, process.env, { MUTATION_WORKER: "1" })
    });
    const bufs = [];
    child.stdout.on("data", d => bufs.push(d));
    // ⚠️ **worker 的进度走 stderr** → 必须让它进主进程的 stdout，
    //   否则主进程 stdout 被重定向到日志文件时，**跑完之前看不到任何进度**
    //   → 无法测速率、无法判断「是不是卡住了」（本轮实测踩过：以为卡死，其实是看不到）。
    // ⚠️ 用 `inherit` 而不是 pipe → 子进程直接继承主进程的 stdout fd → 进度自然进日志文件。
    child.stderr.on("data", function(d){ process.stdout.write(String(d)); });
    // 🔴 **r71 · 第七轮：close 的 promise 必须在 spawn 的当场就建好** ——
    //   原因见下面「为什么不能顺序 await」的长注释。
    //   → `child.on("close", ...)` 现在就注册 → **不会漏掉已经触发过的 close 事件**。
    const done = new Promise(resolve => {
      child.on("close", function(c){ resolve(c); });
    });
    workerProcs.push({ child: child, buf: bufs, idx: i, done: done });
    child.stdin.write(JSON.stringify({ mutations: s.items, workRoot: workRoot }));
    child.stdin.end();
  }
  /**
   * 🔴 **r71 · 第七轮：必须 `Promise.all` 并行等，不能顺序 `await`** ——
   * ---------------------------------------------------------------------------
   * **症状（实测，2026-10-31）**：并行跑时
   *   - ✅ worker 的逐条进度（stderr）**全部到达**（661 条一条不少）
   *   - ❌ 主进程的 `✓ Mxxx 变异被抓到` **一条都没有**
   *   - ❌ 四本账汇总段**整段缺失**
   *   - ⚠️ **退出码是 0**（看起来「跑完了、没发现问题」→ **这是最危险的一种假绿**）
   *
   * **根因（决定性实验，不是猜的）**：
   *   老代码是**顺序 await**：
   *     ```js
   *     for (const w of workerProcs){
   *       w.exitCode = await new Promise(resolve => w.child.on("close", resolve));
   *     }
   *     ```
   *   → **监听器是在 `await` 的那一刻才注册的**（不是 spawn 时）。
   *   → 而**快的 worker 早就退出了** → 它的 `close` 事件**在监听器注册之前就触发过了**
   *     → 那个 Promise **永远等不到** → **永远挂起**。
   *   → 主进程事件循环里只剩这一个挂着的 Promise（Promise 本身**不保持事件循环存活**）
   *     → 事件循环耗尽 → **自然退出（码 0）** → 后面的结果合并循环**从未执行**。
   *
   *   **决定性实验**（慢 worker 3s + 快 worker 0.5s，顺序 await）：
   *     ```
   *     [开始等] worker0 用时 0 s
   *     [close] worker0 用时 3 s
   *     [开始等] worker1 用时 3 s      ← worker1 早退出，close 已触发过 → 永远等不到
   *     （进程在这里自然退出，码 0）
   *     ```
   *
   * ⚠️ **为什么小规模跑没事**（M1-M2 / M1-M4 都能正常出汇总）：
   *   那种规模下**每个 worker 都很快**，`await` 到它时 close 还没触发 → 恰好赶上。
   *   → **规模一大就必挂** → **「小批量能跑通」不能证明「大批量也能跑通」**。
   *
   * ✅ **修法**（两条一起）：
   *   ① **promise 在 spawn 当场就建**（`child.on("close", ...)` 立刻注册）→ 不漏事件；
   *   ② **`Promise.all` 并行等所有 worker** → 墙钟 = **最慢那片**，不是各片之和。
   *      （顺带修掉「并行效率只有理论值 1/5」：老写法把 8 片的耗时**串起来了**。）
   */
  const exitCodes = await Promise.all(workerProcs.map(function(w){ return w.done; }));
  workerProcs.forEach(function(w, i){ w.exitCode = exitCodes[i]; });
  const byId = new Map();
  for (const w of workerProcs){
    const text = Buffer.concat(w.buf).toString("utf8");
    const line = text.split("\n").filter(l => l.indexOf("__MUTATION_RESULT__") === 0).pop();
    if (!line){ console.log("✗ worker " + w.idx + " 没有回传结果（exit=" + w.exitCode + "）"); continue; }
    let payload = null;
    try{ payload = JSON.parse(line.slice("__MUTATION_RESULT__".length)); }catch(e){}
    if (!payload || !payload.results){ console.log("✗ worker " + w.idx + " 回传结果无法解析"); continue; }
    for (const r of payload.results) byId.set(r.id, r);
  }
  for (const m of MUTATION_LIST){
    const r = byId.get(m.id);
    if (!r){ missed.push(m.id); continue; }
    if (r.state === "caught"){
      caught++;
      console.log("✓ " + m.id + " 变异被抓到：" + m.desc);
      if (r.detail) console.log("    " + r.detail);
    } else if (r.state === "caught-broken"){
      caught++;
      broken.push(m.id + "（" + r.brokenWhy + "）");
      console.log("⚠ " + m.id + " 变异被抓到，但**产物无法解析**（" + r.brokenWhy +
        "）→ 是**崩溃式抓到**，不是目标守卫抓到（对该守卫没有区分力 = 假绿）: " + m.desc);
    } else if (r.state === "mismatch"){
      console.log("✗ " + m.id + " " + r.detail + "：" + m.desc);
      mismatch.push(m.id + "（" + r.detail + "）");
    } else if (r.state === "error"){
      console.log("✗ " + m.id + " 变异执行异常：" + r.detail);
      missed.push(m.id);
    } else {
      console.log("✗ " + m.id + " 变异**没被抓到**（= 一条还活着的假绿）：" + m.desc);
      missed.push(m.id);
    }
  }
} else {
for (const m of MUTATION_LIST){
  const dir = path.join(tmp, m.id);
    cloneTree(path.resolve(ROOT), dir);
  try{
    const f = path.join(dir, m.file);
    const src = fs.readFileSync(f, "utf8");
    const from = m.raw ? m.from : resolveAnchor(m.from);
    const to = m.raw ? m.to : resolveAnchor(m.to);
    if (src.indexOf(from) < 0){
      console.log("✗ " + m.id + " 变异没打上（源码已变，锚点失配）：" + m.desc);
      mismatch.push(m.id + "（锚点失配）");
      continue;
    }
    const hits = src.split(from).length - 1;
    if (hits > 1 && !m.all){
      console.log("✗ " + m.id + " 锚点不唯一（出现 " + hits + " 次，变异可能打在了错误位置）：" + m.desc);
      mismatch.push(m.id + "（锚点不唯一）");
      continue;
    }
    fs.writeFileSync(f, m.all ? src.split(from).join(to) : src.replace(from, to));
    const brokenWhy = syntaxBroken(m.file, fs.readFileSync(f, "utf8"));
    const r = runGates(dir, m);
    if (!r.ok){
      caught++;
      const line = (r.out.split("\n").filter(l => l.trim().startsWith("✗"))[0] || "").trim();
      if (brokenWhy){
        broken.push(m.id + "（" + brokenWhy + "）");
        console.log("⚠ " + m.id + " 变异被抓到，但**产物无法解析**（" + brokenWhy +
          "）→ 是**崩溃式抓到**，不是目标守卫抓到（对该守卫没有区分力 = 假绿）: " + m.desc);
      } else {
        console.log("✓ " + m.id + " 变异被抓到：" + m.desc);
        if (line) console.log("    " + line.replace(/^✗\s*/, "").slice(0, 110));
      }
    } else {
      console.log("✗ " + m.id + " 变异**没被抓到**（= 一条还活着的假绿）：" + m.desc);
      missed.push(m.id);
    }
  } finally {
    rmDir(dir);
  }
}
}
/**
 * 🔴 **r71 · 第五轮：四本账汇总必须用「同步写」**
 *
 * **实测症状（并行跑必现）**：日志里**只有逐条进度**，**汇总段整段消失**，退出码还是 0。
 *   → 串行跑（`PARALLEL=1`）正常，并行跑必丢。
 *
 * **根因（用探针定位到，不是猜的）**：
 *   1. 插 `console.error` 探针 → 显示**汇总代码确实执行了**（caught/missed 数值都对）
 *      → 排除「代码没执行」；
 *   2. 探针里 `process.stdout.writableLength === 0` → 数据**没进 stdout 的用户态缓冲**
 *      → 说明 stdout 在**管道/文件 fd** 上是**异步写**；
 *   3. **决定性实验**：只在汇总前加**一行 `console.error`**（stderr 是**同步**写）
 *      → 汇总就出现了 → 印证「**退出时序 vs stdout flush**」：
 *      stderr 的同步写拖住了退出 → stdout 趁机 flush 掉了。
 *
 * **为什么 `console.log` + `await flushStdout()` 不够**：
 *   `process.stdout.write()` 在 fd 模式下**可能已经交给内核**就返回，
 *   回调不一定触发、`writableLength` 也不代表「已落盘」→ 靠它判断不可靠。
 *
 * **修法**：`fs.writeSync(1, ...)` —— **真正的同步写**（写进 fd 1），
 *   返回前数据已交给操作系统 → **绝不丢**。
 * ⚠️ 只用于**汇总**（要 100% 可靠的那几行）；逐条进度仍走 `console.log`（量大、可丢）。
 */
function outSync(s){
  try{ fs.writeSync(1, String(s) + "\n"); }
  catch(e){ try{ console.log(s); }catch(e2){} }
}
outSync("");
outSync("=".repeat(56));
outSync("变异 " + MUTATION_LIST.length + " 条 | 抓到 " + caught + " 条 | 漏网 " + missed.length + " 条");
// ⚠️ **「变异坏了」必须单列，且必须是 0**（r44 加）——
//   「抓到」里混着**崩溃式抓到**的条目时，汇总行是**好看但没用**的：
//   它只说明「文件坏了闸门会红」，不说明「目标守卫还活着」。
//   → 目标守卫被写坏时，这批变异照样全绿 → 闸门对守卫失效**完全看不见**。
outSync("变异产物可解析性：坏了 " + broken.length + " 条（崩溃式抓到 = 对目标守卫没有区分力，必须为 0）");
if (broken.length){
  outSync("变异坏了条目：" + broken.join("、"));
}
// ⚠️ **r45 新增第三本账：「锚点失配 / 锚点不唯一」** ——
//   这类是**变异压根没打上**（死变异 = 零区分力），**不是**「守卫没抓到」。
//   ⚠️ 混进「漏网」会掩盖真相：现象看起来是「守卫失效」，真因却是「自己写的锚点过期了」→ 修错地方。
//   ⚠️ 实测（r45）：**M336 从 r44 起就一直打不上**（r44 改了 §3.2 那行却没同步锚点）
//   → 每一轮都被混进「漏网」，而没人往「锚点过期」上想 → **藏了一年没人发现**。
//   → 现在单列，**且必须为 0**。
outSync("锚点质量：失配/不唯一 " + mismatch.length + " 条（变异没打上 = 这条变异是死的，零区分力，必须为 0）");
if (mismatch.length){
  outSync("锚点问题条目：" + mismatch.join("、"));
}
// ⚠️ **汇总行必须点名漏网的条目** —— 只报「漏网 1 条」等于没报：
//   191 条的输出流很长，人不可能靠肉眼翻到中间那一条 ✗，
//   而「哪条漏网」恰恰是唯一要动手修的东西（实测：首跑漏网 1 条，汇总行不说它是哪条）。
if (missed.length){
  outSync("漏网条目：" + missed.join("、"));
}
// ⚠️ **跑完把整个临时目录删掉** —— 否则每次跑都留下 ≈17MB 的整仓副本，
//   跑几次就把机器的临时盘塞满（实测踩过 ENOSPC，闸门跑到一半崩掉）。
rmDir(tmp);
// 🔴 **r71 · 第五轮：退出前必须等 stdout flush —— 否则「四本账汇总」会随机丢失**
//   **实测症状**：并行跑（`MUTATION_PARALLEL>1`）时，日志里**只有逐条进度**，
//     **汇总段（抓到/漏网/变异坏了/锚点质量）整段消失** —— 而退出码还是 0。
//     串行跑（`PARALLEL=1`）则**正常打印**汇总段。
//   **根因**：主进程的 stdout 被重定向到**文件/管道**时是**异步写**；
//     `main()` 返回后进程自然退出 → **尚未 flush 的 stdout 缓冲被丢弃**。
//     为什么只有并行时丢？—— 并行分支里 worker 的输出经 `process.stdout.write`
//     塞进了同一个流，**缓冲区更大、退出更早** → 丢得更多。
//     （实测：在汇总前插一行 `console.error`（stderr 是**同步**写）就能让汇总出现
//       → 印证了「时序 / flush」而非「代码没执行」—— 探针显示汇总代码**确实执行了**。）
//   ⚠️ **为什么这很严重**：没有汇总段 → **四本账无法自动核对** →
//     「抓到 661 / 漏网 0 / 变异坏了 0 / 锚点失配 0」这四行**根本不存在** →
//     跑完只能靠人肉数进度行 → **结论不可信**。
//   **修法**：退出前显式等 stdout 的 drain（`write("")` 触发一次 flush，再等回调）。
if (missed.length || broken.length || mismatch.length){
  await flushStdout();
  process.exit(1);
}
// ⚠️ **正常路径也要 flush** —— 否则「四本账汇总」同样会丢（只是丢的时机不同）。
//   → 跑完正常退出时，日志里必须有那四行，否则结论不可信。
await flushStdout();


/** ⚠️ **r70**：并行分支需要顶层 await → 主流程包在 async IIFE 里 → 这里调用它。 */
}

main().catch(function(e){
  try{ require("fs").writeSync(1, "✗ 变异闸异常：" + String(e && e.stack ? e.stack : e) + "\n"); }catch(e2){}
  console.log("✗ 变异闸异常：" + String(e && e.stack ? e.stack : e));
  process.exit(1);
});
