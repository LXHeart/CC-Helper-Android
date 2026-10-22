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
const { execFileSync } = require("child_process");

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
    desc: "布尔上报改回真 boolean（后台属性类型只有字符/整数，DoD 46）",
    file: "prototype/index.html",
    from: "enabled: String(!!DB.notify)",
    to:   "enabled: DB.notify"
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
    file: "docs/PRD.md",
    from: "**分母 = 首次成功录入的设备数（观察窗内关闭过埋点的设备不计入分母）**；**分子 =",
    to:   "**分母 = 首次成功录入的设备数**；**分子 ="
  },
  {
    id: "M18",
    desc: "PRD §14.3 隐私回调只写 agree、不写 disagree（用户点不同意时弹窗永远挂着，DoD 52）",
    file: "docs/PRD.md",
    from: "或 `resolve({ event: 'disagree' })`",
    to:   "或 `resolve({ event: 'ignore' })`" 
  },
  {
    id: "M19",
    desc: "PRD §11 基础库门槛改回 2.20（隐私能力自 2.32.3 起才有，DoD 52）",
    file: "docs/PRD.md",
    from: "基础库 **≥ 2.32.3**",
    to:   "基础库 **≥ 2.20**"
  },
  {
    id: "M20",
    desc: "PRD §14.5 删掉 packNpmManually（npm 三步前置缺失，上线直接失败，DoD 56）",
    file: "docs/PRD.md",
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
    file: "docs/PRD.md",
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
    file: "docs/PRD.md",
    from: "resolve({ buttonId: 'agree-btn', event: 'agree' })` 或",
    to:   "resolve({ event: 'agree' })` 或"
  },
  {
    id: "M25",
    desc: "虚线 chip 描边改回 #9FC8B2（1.85:1，控件边界看不见，DoD 59）",
    file: "prototype/index.html",
    from: ".chip.dashed{border:1.5px dashed #7E9A8C;",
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
    file: "docs/PRD.md",
    from: "  > **你的台账当前件数**与**一个本地随机设备内标识**（**三类，缺一不可**）；",
    to:   "  > **一个本地随机设备内标识**（**两类**）；"
  },
  {
    id: "M32",
    desc: "PRD §11 出网口径漏掉「台账件数」（DoD 51）",
    file: "docs/PRD.md",
    from: "只上报**不含内容的交互计数、你的台账当前件数、一个本地随机设备内标识**（**三类**）用于改进产品",
    to:   "只上报**不含内容的交互计数**（**一类**）用于改进产品"
  },
  {
    id: "M33",
    desc: "PRD §14.1 出网口径漏掉「台账件数」（DoD 51）",
    file: "docs/PRD.md",
    from: "仅埋点计数出网：交互计数 + 台账件数 + 设备内标识，§12",
    to:   "仅埋点计数出网：交互计数 + 设备内标识，§12"
  },
  {
    id: "M34",
    desc: "PRD §1.5 失败线 15% → 5%（判据只查字符串就发现不了，DoD 50）",
    file: "docs/PRD.md",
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
    desc: "load() 改回整体搬 parsed（导出回读后根对象变 12 键，「恒为 11 键」成伪不变量，DoD 58）",
    file: "prototype/index.html",
    from: "    const db = {\n      schemaVersion: parsed.schemaVersion !== undefined ? parsed.schemaVersion : DEFAULTS.schemaVersion,",
    to:   "    const db = Object.assign({}, DEFAULTS, parsed, {\n      schemaVersion: parsed.schemaVersion !== undefined ? parsed.schemaVersion : DEFAULTS.schemaVersion,"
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
    file: "docs/PRD.md",
    from: "本条的分母定义为：**分母 = 首次成功录入的设备数（观察窗内关闭过埋点的设备不计入分母）**。",
    to:   "本条的分母定义为：**分母 = 首次成功录入的设备数**。"
  },
  {
    id: "M56",
    desc: "【机制侧】DoD 50④ 删掉「在 D+7 观察窗内」的时间限定（时间限定是判据的一部分）",
    file: "docs/PRD.md",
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
    file: "docs/PRD.md",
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
    desc: "【机制侧】表单下划线色改回压深前的 #7D9B8B（白底达标但 .row.active 底色只有 2.94:1）",
    file: "prototype/index.html",
    from: "  --line-input:#789686;",
    to:   "  --line-input:#7D9B8B;"
  },
  {
    id: "M27",
    desc: "PRD §14.4 迁移清单改回已废弃的 .cal-cell（照抄会写错选择器，DoD 59）",
    file: "docs/PRD.md",
    from: "`.modal input:focus` / `.cd-cell:hover`",
    to:   "`.modal input:focus` / `.cal-cell:hover`"
  },
  {
    id: "M64",
    desc: "DoD 52：v1.0 段把「不注册」改回「必须注册 + 全局只注册一次」（方案 B 约束漏回 v1.0 段）",
    file: "docs/PRD.md",
    from: "    ① **`wx.onNeedPrivacyAuthorization` 在 v1.0【不注册】**（方案 A）——",
    to:   "    ① **`wx.onNeedPrivacyAuthorization` 在 v1.0【必须注册】**，且须**全局只注册一次**（方案 B）——"
  },
  {
    id: "M65",
    desc: "DoD 52：删掉 §14.3 的「v1.0（方案 A）实现者照抄清单」标题（实现者照抄清单就会注册监听）",
    file: "docs/PRD.md",
    from: "  > ✅ **v1.0（方案 A）实现者照抄清单** —— **只做这三件，缺一件就静默失效**：",
    to:   "  > ✅ **实现清单** —— **只做这三件，缺一件就静默失效**："
  },
  {
    id: "M66",
    desc: "DoD 52：§14.3 裁决表把「需注册的监听」改回「必须注册」（方案 A 裁决被推翻）",
    file: "docs/PRD.md",
    from: "| 需注册的监听 | **不注册**（官方明确：用户已轻触过同意按钮时不需要） | 必须注册，且**全局只注册一次** |",
    to:   "| 需注册的监听 | **必须注册**（并保证全局只注册一次） | 必须注册，且**全局只注册一次** |"
  },
  {
    id: "M67",
    desc: "DoD 52：§11 兼容行把「不注册」改回「必须注册」（三处不同义）",
    file: "docs/PRD.md",
    from: "`wx.onNeedPrivacyAuthorization` 在 v1.0 方案 A 下**不注册**，见 §14.3「方案 A / B 裁决」）；",
    to:   "`wx.onNeedPrivacyAuthorization` 在 v1.0 **必须注册**，见 §14.3「方案 A / B 裁决」）；"
  },
  {
    id: "M68",
    desc: "DoD 23：confirm-clear 把默认分类也一起清掉（清空后应保留 3 个默认分类）",
    file: "prototype/index.html",
    from: "const ok = commit(() => { DB.items = []; DB.categories = DB.categories.filter(c=>c.def); return save(DB); },",
    to:   "const ok = commit(() => { DB.items = []; DB.categories = []; return save(DB); },"
  },
  {
    id: "M69",
    desc: "DoD 61：§5.5 规格表「导出数据」行删掉「暂不支持导回本应用」（规格表落后原型）",
    file: "docs/PRD.md",
    from: "含物品 + 分类 + 设置；**目前只能导出，暂不支持导回本应用（v1.1 计划支持）** |",
    to:   "含物品 + 分类 + 设置 |"
  },
  {
    id: "M70",
    desc: "DoD 61：§16.1 风险表删掉「v1.0 导出也导不回来」（风险对策自欺欺人）",
    file: "docs/PRD.md",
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
    file: "docs/PRD.md",
    from: "，且**只带设备内标识、不含台账件数与物品内容** —— ",
    to:   " —— "
  },
  {
    id: "M73",
    desc: "DoD 57：§12 事件表行改回「关闭这一次恰恰报了台账件数」（与「唯一不带 item_count」自相矛盾）",
    file: "docs/PRD.md",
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
    file: "docs/PRD.md",
    from: "→ **全部 `save(DB)` 调用点都必须重写为 success/fail 双分支**，不得沿用 `if (!save())`：",
    to:   "→ **两处回滚必须整体重写为 success/fail 双分支**，不得沿用 `if (!save())`："
  },
  {
    id: "M78",
    desc: "DoD 63：PRD 的 DoD 63① 删掉「落盘成功后」（顺序不得反的约束消失）",
    file: "docs/PRD.md",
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
    from: 'errs.shelf = "保质期需为整数";',
    to:   'errs.shelf = "保质期需为 1–9999 的整数";'
  },
  {
    id: "M83",
    desc: "§6.5 把保质期提示改回另写的一套（不再引用 §6.4 的原文）",
    file: "docs/PRD.md",
    from: "保存时拦截，行内提示（**文案以 §6.4 表的「失败提示」列为准**，此处不得另写一套）：「保质期需为整数」/「保质期不能超过 9999」 |",
    to:   "保存时拦截，行内提示「保质期需为 1–9999 的整数」 |"
  },
  {
    id: "M84",
    desc: "§7.5 影子键写回「每次 save 都同步写」（照抄实现 = 影子键先写 → 两侧不一致）",
    file: "docs/PRD.md",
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
    file: "docs/PRD.md",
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
    desc: "§14.4 ① 把「实测是 22 处」改回「20 处」（漏算 2 处写盘调用点 → 迁移清单照抄即漏改）",
    file: "docs/PRD.md",
    from: "   ⚠️ **实测是 23 处，不是「两处」**（技术官第十一轮 🔴-3；架构师第十二轮 🟠-3 修正为 20；工具箱改造后修正为 22；**r24 引导条关闭位再 +1 → 23**）：",
    to:   "   ⚠️ **实测是 20 处，不是「两处」**（技术官第十一轮 🔴-3；架构师第十二轮 🟠-3 修正为 20）："
  },
  {
    id: "M91",
    desc: "§5.5 把上报口径改回「先上报、后置位」（与 DoD 57 矛盾 → 写盘失败时后台误判设备已关埋点）",
    file: "docs/PRD.md",
    from: "**必须照发**（**先落盘成功、再强制上报** —— 见 DoD 57）—— 否则后台无法区分",
    to:   "**必须照发**（先上报、后置位）—— 否则后台无法区分"
  },
  {
    id: "M92",
    desc: "§12 的 analytics_toggle 事件行删掉「上报时机」（实现者读事件契约的第一站 → 回到错位写法）",
    file: "docs/PRD.md",
    from: "<br>⚠️ **上报时机：先落盘成功、再强制上报**（落盘失败则**根本不上报** —— 见 DoD 57 / DoD 60④）：",
    to:   "<br>⚠️（上报时机见 DoD 57）："
  },
  {
    id: "M93",
    desc: "PRD 注入一段 4 行重复段落（补丁重复应用的活实例 —— 原来要等下一轮评审才发现）",
    file: "docs/PRD.md",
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
    file: "docs/PRD.md",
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
    desc: "冷启动落点反了：有默认工具也进工具箱页（§4.4.2 / DoD 67③）",
    file: "prototype/index.html",
    from: '  UI.page = def ? (TOOL_PAGE[def] || "tools") : "tools";',
    to:   '  UI.page = "tools";'
  },
  {
    id: "M99",
    desc: "占位工具变成可点（记账/倒计时能点开 + 不再标注开发中，DoD 66②）",
    file: "prototype/index.html",
    from: '    const planned = t.status !== "live";',
    to:   '    const planned = false;'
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
    desc: "工具首页的返回回到首页而不是工具箱页（用户在工具里出不去，DoD 69②）",
    file: "prototype/index.html",
    from: '    else if (UI.page === "home") go("tools");',
    to:   '    else if (UI.page === "home") go("home");'
  },
  {
    id: "M102",
    desc: "defaultTool 脏值不归一化（指向占位工具也当有效默认 → 冷启动跳进不可用工具，DoD 68②）",
    file: "prototype/index.html",
    from: "      defaultTool: resolveDefaultTool(parsed.defaultTool)",
    to:   "      defaultTool: parsed.defaultTool"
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
    from: "--primary:#3F8265;",
    to:   "--primary:#4F9A76;"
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
    desc: "识别文本被写进埋点字段（用户口述内容外传，DoD 78）",
    file: "prototype/index.html",
    from: '    text_len: (text || "").length,',
    to:   '    text_len: (text || "").length, text: text,'
  },
  {
    id: "M111",
    desc: "密钥被写进原型源码（前端包可反编译 = 密钥公开，DoD 77①）",
    file: "prototype/index.html",
    from: 'const VOICE_EXAMPLE_TEXT = "纯牛奶，生产日期是 2026 年 10 月 1 日，保质期 6 个月";',
    to:   'const VOICE_EXAMPLE_TEXT = "纯牛奶，生产日期是 2026 年 10 月 1 日，保质期 6 个月"; const LEAKED_KEY = ' + JSON.stringify(FAKE_KEY) + ';'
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
    from: '         : ((v.result === "no_field") ? "识别到的内容表单里已经有了，请核对后手填剩下的字段。"',
    to:   '         : ((v.result === "no_field") ? "没听清，请手填。"'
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
    from: '"检测到组合期限（如「两年三个月」）：v1.0 不自动换算 → 已留空，请手填。"',
    to:   '"没听清，请手填。"'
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
    from: "      const rank = { expired:0, expiring:1, normal:2, invalid:3 };\n      if (rank[a.status] !== rank[b.status]) return rank[a.status] - rank[b.status];\n",
    to:   ""
  },
  {
    id: "M124",
    desc: "PRD §14.4 的 save(DB) 调用点数改成 23（规格数字与实现脱节 → 迁移清单照错规模改）",
    file: "docs/PRD.md",
    from: "原型 `save(DB)` 共 **23** 个调用点",
    to:   "原型 `save(DB)` 共 **24** 个调用点"
  },
  {
    id: "M125",
    desc: "PRD §14.4 的 escapeHTML 调用数写成 16（把「grep 命中数」当「调用数」）",
    file: "docs/PRD.md",
    from: "| `escapeHTML`（15 处调用） |",
    to:   "| `escapeHTML`（16 处调用） |"
  },
  {
    id: "M126",
    desc: "PRD §7.5 的根对象键名列表漏掉 defaultTool（工具箱改造时漏加 → 照抄会漏存默认工具）",
    file: "docs/PRD.md",
    from: "  `{schemaVersion, threshold, notify, dnd, analytics, continuousMode, categories, items, deviceId, lastCategory, lastShelfByCat, defaultTool}`，\n  与 §7.3 / §5.7 的导入导出结构",
    to:   "  `{schemaVersion, threshold, notify, dnd, analytics, continuousMode, categories, items, deviceId, lastCategory, lastShelfByCat}`，\n  与 §7.3 / §5.7 的导入导出结构"
  },
  {
    id: "M127",
    desc: "PRD §7.5 的根对象键数写成 11（工具箱改造前的旧数 → 缺键 = 开关被静默复位）",
    file: "docs/PRD.md",
    from: "根对象键集合必须恒为 12 键",
    to:   "根对象键集合必须恒为 11 键"
  },
  {
    id: "M128",
    desc: "PRD §14.4 删掉「svg data URI 不保证生效」这句（原型里明明有 CSS 背景里的 svg data URI → 实施者不知道要换 base64）",
    file: "docs/PRD.md",
    from: "但 **svg data URI 不保证生效**",
    to:   "但 **本机显示正常**"
  },
  {
    id: "M129",
    desc: "PRD §14.4 把 `vw` 改回「不可用」（与官方 WXSS 文档冲突 → 凭印象写错事实）",
    file: "docs/PRD.md",
    from: "| CSS `vh` / `vw` | ⚠️ **这两者必须分开说**：官方 WXSS 文档**明确支持 `vw`**",
    to:   "| CSS `vh` / `vw` | **不可用**"
  },
  {
    id: "M130",
    desc: "PRD §14.4 删掉 env(safe-area) 行的「原型未用」标注（幽灵行 → 实施者去找一段不存在的代码）",
    file: "docs/PRD.md",
    from: "| ⚠️ **原型未用**（前瞻项）：`env(safe-area-inset-bottom)` |",
    to:   "| `env(safe-area-inset-bottom)` |"
  },
  {
    id: "M131",
    desc: "PRD §14.4 整行删掉 `:nth-child(n)` 那一条（漏掉一条迁移做法 → 真机上动画延迟静默失效）",
    file: "docs/PRD.md",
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
    file: "docs/PRD.md",
    from: "| 示例数据 | `buildSeed` `solveBack` `solveProd` `applySeedDemo` `lastShelfOf` |",
    to:   "| 示例数据 | `buildSeed` `solveBack` `solveProd` `applySeedDemo` |"
  },
  {
    id: "M135",
    desc: "core.js 少导出一个成员（清单里有、导出里没有 → 小程序端 require 不到它）",
    file: "prototype/core.js",
    from: "    parseVoiceText, reachedBuckets, relDays, resolveDefaultTool, solveBack,",
    to:   "    reachedBuckets, relDays, resolveDefaultTool, solveBack,"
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
    file: "docs/PRD.md",
    from: "时 title **最多 7 个汉字**，`icon:'none'` **最多两行**〔OF-08〕",
    to:   "时 title **最多 9 个汉字**，`icon:'none'` **最多两行**〔OF-08〕"
  },
  {
    id: "M138",
    desc: "官方口径台账把 OF-08 的一手官方链接换成非官方站点（核实状态与证据脱节 → 底账失去意义）",
    file: "docs/官方口径台账.md",
    from: "### OF-08 `wx.showToast` 的 title 长度上限\n- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.showToast.html",
    to:   "### OF-08 `wx.showToast` 的 title 长度上限\n- **官方文档**：https://blog.example.com/wx.showToast.html"
  },
  {
    id: "M139",
    desc: "官方口径台账删掉整条 OF-09（noConflict）（台账被瘦身 → §14.4 的引用悬空）",
    file: "docs/官方口径台账.md",
    from: "### OF-09 `noConflict` 可取消 toast / loading 的互斥特性（基础库 2.22.1）\n- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.hideToast.html ；https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.hideLoading.html\n- **核实日期**：2026-10-22\n- **核实状态**：一手正文\n- **官方口径**：`noConflict` boolean，默认 `false`，说明「目前 toast 和 loading 相关接口可以相互混用，**此参数可用于取消混用特性**」，最低版本 **2.22.1**。\n- **PRD 落点**：表格行「自绘 toast（可叠加、可长文案）」\n- **关键值**：noConflict、基础库 ≥ 2.22.1\n\n",
    to:   ""
  },
  {
    id: "M140",
    desc: "PRD §14.4 把 〔OF-09〕 改成不存在的 〔OF-99〕（规格引用了底账里没有的条目）",
    file: "docs/PRD.md",
    from: "〔OF-09〕",
    to:   "〔OF-99〕"
  },
  {
    id: "M141",
    desc: "官方口径台账把 OF-04 的关键值「2–5 项」改成「2–9 项」（数字漂移 → 底账与 PRD 对不上）",
    file: "docs/官方口径台账.md",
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
    file: "docs/PRD.md",
    from: "| **本地代理默认端口** | 默认 **18788**（`ASR_PROXY_PORT` 可改） |",
    to:   "| **本地代理默认端口** | 默认 **18799**（`ASR_PROXY_PORT` 可改） |"
  },
  {
    id: "M147",
    desc: "原型删掉「模拟识别」标注（把演示结果说成用户说的话 → 界面说谎）",
    file: "prototype/index.html",
    from: "      ${(v.source === \"simulate\") ? '<p class=\"voicehint\">⚠️ 这是**模拟识别**的结果 —— 原型**不录音、不联网**（真机端由云函数转发 ASR，见 §14.6）；这段话不是你说的。</p>' : \"\"}",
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
    from: "  if (y < 1900 || y > 2100) return \"\";\n",
    to:   ""
  },
  {
    id: "M150",
    desc: "交接文档的实测基线表把 PRD 行数的口径指向错文件（声称值与实测值脱节 → 数字失准无人发现）",
    file: "docs/现状梳理.md",
    from: "`wc:docs/PRD.md`",
    to:   "`wc:docs/GLOSSARY.md`"
  },
  {
    id: "M151",
    desc: "交接文档的已决表少了 #13 主色一条（漏登记已拍板项 → 实施者去重开一个已经拍完的板）",
    file: "docs/现状梳理.md",
    from: "| #13 | 压暗，保留 `#3F8265` | §16.2 #13 |\n",
    to:   ""
  },
  {
    id: "M152",
    desc: "交接文档的已决表把 #16 同名重复的编号写成 #99（凭空多一项 + 漏掉一条 → 双向对账必须两侧都抓）",
    file: "docs/现状梳理.md",
    from: "| #16 | 照常各录一条 —— 不做合并、不加数量字段 | §16.2 #16 |",
    to:   "| #99 | 照常各录一条 —— 不做合并、不加数量字段 | §16.2 #99 |"
  },
  {
    id: "M153",
    desc: "自检里折叠态摘要的字数守卫被放宽到 120 字，而 PRD §5.7 仍写 95 字（规格与守卫分叉 = 一条没人实现的假承诺）",
    file: "tools/selfcheck.js",
    from: "折叠态摘要必须压到 ≤ 95 字（交互师第十一轮",
    to:   "折叠态摘要必须压到 ≤ 120 字（交互师第十一轮"
  },
  {
    id: "M155",
    desc: "交接文档的实测基线表里 PRD 行数漂成一个错数（交接文档数字失准 → 实施者按错行号去改文件）",
    file: "docs/现状梳理.md",
    from: "| PRD 行数 | 3022 | `wc:docs/PRD.md` |",
    to:   "| PRD 行数 | 9999 | `wc:docs/PRD.md` |"
  },
  {
    id: "M154",
    desc: "交接文档的「归属 v1.1」表少了 #21 一条（漏登记未拍板项 → 实施者以为这条还没定，去等一个不会来的拍板）",
    file: "docs/现状梳理.md",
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
    desc: "工具箱页头丢了「设为默认」引导文案（§5.8 F8.1：新用户不知道「设为默认可跳过工具箱」→ 每次冷启动都多一跳，不报错、极难发现）",
    file: "prototype/index.html",
    from: "      <p class=\"sub\">挑一个开始用。设为默认后，下次打开就直接进它。</p>",
    to:   "      <p class=\"sub\">挑一个开始用。</p>"
  },
  {
    id: "M165",
    desc: "toast 文案里渗进内部术语「台账」（§8.4 文案纪律：用户不知道自己的物品列表叫「台账」→ DoD 95 守卫必须抓出来）",
    file: "prototype/index.html",
    from: "    toast(\"已保存，继续录入下一件\");",
    to:   "    toast(\"已保存到台账，继续录入下一件\");"
  }
];

/* ============ 跑起来 ============ */
function copyTree(src, dst){
  fs.mkdirSync(dst, { recursive: true });
  for (const e of fs.readdirSync(src, { withFileTypes: true })){
    const s = path.join(src, e.name), d = path.join(dst, e.name);
    if (e.isDirectory()){
      if (e.name === "node_modules" || e.name === ".git") continue;
      copyTree(s, d);
    } else {
      fs.copyFileSync(s, d);
    }
  }
}
function runSelfcheck(dir){
  try{
    execFileSync(process.execPath, [path.join(dir, "tools", "selfcheck.js")],
                 { cwd: dir, stdio: "pipe", timeout: 60000 });
    return { ok: true, out: "" };
  }catch(e){
    return { ok: false, out: (e.stdout || "") + (e.stderr || "") };
  }
}

// ⚠️ **清单内不得存在 (file, from, to) 完全相同的两条**（测试官第十一轮 🟠R-5）——
//   重复条目 = **覆盖条数虚高**（实际互异变异比清单条数少），
//   且会让「本轮新增 N 条变异」的口径失真（实测 M60 与 M5 逐字节相同）。
{
  const seen = new Map();
  const dups = [];
  for (const m of MUTATIONS){
    const key = m.file + "\u0000" + m.from + "\u0000" + m.to;
    if (seen.has(key)) dups.push(m.id + " 与 " + seen.get(key));
    else seen.set(key, m.id);
  }
  if (dups.length){
    console.log("✗ 变异清单存在**完全重复**的条目（覆盖条数虚高）：" + dups.join(" / "));
    process.exit(1);
  }
}

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "expiry-mutation-"));
console.log("变异检查器   " + new Date().toISOString().slice(0, 19).replace("T", " "));
console.log("工作副本     " + tmp + "\n");

// 0. 基线：未变异时必须全绿（否则下面的「变异后变红」没有意义）
copyTree(ROOT, path.join(tmp, "base"));
const base = runSelfcheck(path.join(tmp, "base"));
console.log(base.ok
  ? "✓ 基线自检全绿（未变异）"
  : "✗ 基线自检就是红的 —— 变异检查无意义，先修基线\n" + base.out.split("\n").slice(-8).join("\n"));
if (!base.ok) process.exit(1);

console.log("");
let caught = 0, missed = [];

for (const m of MUTATIONS){
  const dir = path.join(tmp, m.id);
  copyTree(ROOT, dir);
  const f = path.join(dir, m.file);
  const src = fs.readFileSync(f, "utf8");
  if (src.indexOf(m.from) < 0){
    console.log("✗ " + m.id + " 变异没打上（源码已变，锚点失配）：" + m.desc);
    missed.push(m.id + "（锚点失配）");
    continue;
  }
  // ⚠️ **锚点必须唯一** —— 同一串在文件里出现两次时，String.replace 只改第一处，
  //   变异会「打在被验章节之外的地方」，于是失败原因被误报成「断言没抓到」。
  //   实测 M18/M20 就是这样打歪的（PRD 里 DoD 文案与被验章节各有一份同串）。
  const hits = src.split(m.from).length - 1;
  if (hits > 1 && !m.all){
    console.log("✗ " + m.id + " 锚点不唯一（出现 " + hits + " 次，变异可能打在了错误位置）：" + m.desc);
    missed.push(m.id + "（锚点不唯一）");
    continue;
  }
  fs.writeFileSync(f, m.all ? src.split(m.from).join(m.to) : src.replace(m.from, m.to));
  const r = runSelfcheck(dir);
  if (!r.ok){
    caught++;
    const line = (r.out.split("\n").filter(l => l.trim().startsWith("✗"))[0] || "").trim();
    console.log("✓ " + m.id + " 变异被抓到：" + m.desc);
    if (line) console.log("    " + line.replace(/^✗\s*/, "").slice(0, 110));
  } else {
    console.log("✗ " + m.id + " 变异**没被抓到**（= 一条还活着的假绿）：" + m.desc);
    missed.push(m.id);
  }
}

console.log("\n" + "=".repeat(56));
console.log("变异 " + MUTATIONS.length + " 条 | 抓到 " + caught + " 条 | 漏网 " + missed.length + " 条");
