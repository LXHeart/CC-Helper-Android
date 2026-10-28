/**
 * 第四闸：minicheck —— **小程序端**的结构与合规守卫
 * ============================================================================
 * 前三闸（`selfcheck` / `mutation-check` / `dod_coverage_check`）**全部跑在 H5 原型上**：
 *   它们在 Node 里 stub `document` / `localStorage`，依赖 `window.__APP__` 的测试缝
 *   → **小程序端没有 `window`、也无法从 Node 直接 require 一个小程序包** → **这些断言在小程序端没有等价物**。
 *   照搬 PRD 就等于「默许 40+ 条 DoD 迁到小程序后全靠人工点」（§14.5）。
 *
 * **本闸管的是「小程序端自己」**（A1–A6 八组验收依据的前六组）：
 *   A1 骨架齐全 / A2 L1 等价且可测 / A3 存储层合规 / A4 迁移清单逐行落地 / A5 禁止项守卫 / A6 三闸不退步
 *
 * ⚠️ **本闸的判据必须能被证伪** —— 每个断言都要有对应的变异（`tools/mutation-check.js` 的 M16x+）。
 *   **「看起来没问题」不算验收**。
 *
 * ⚠️ **作用域按「内容」判断，不按「路径」判断**（§14.5）：
 *   变异闸会把代码复制到临时目录跑 → 用「我在哪个目录」切换口径会误判。
 */
"use strict";

const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const ROOT = path.join(__dirname, "..");
const MINI = path.join(ROOT, "miniprogram");
/**
 * 识别密钥的**独立** storage key（r27 / DoD 98）—— **不并进 `DB`** → 结构上进不了导出。
 * ⚠️ **从实现里取**，不手抄 —— 手抄的值会与实现漂移（判据自己有洞 = 活着的假绿）。
 */
const AI_KEY_STORAGE = require(path.join(MINI, "utils", "ai.js")).KEY_STORAGE;

/* ============================================================ 工具函数 */

let failures = [];
/**
 * 已**开始执行**的断言数（**总数**，含失败项）。
 * ⚠️ **为什么数「总数」而不是「通过数」**：只数通过数的话，别的断言一红，这个数就跟着变小
 *   → 「文档里声称的第四闸断言数」会被误报成「对不上」，更糟的是它会**抢占**那条变异的归属
 *   （变异本该被别的断言抓，却先撞上这条）。
 * ⚠️ **为什么在 `check()` 入口 ++**：DoD 103 的守卫是**最后一条**断言 →
 *   它读到的这个数 = 第四闸的断言总数（含它自己）✓
 */
let CHECKS = 0;
function check(name, fn){
  CHECKS++;
  try{ fn(); console.log("  ✓ " + name); }
  catch(e){ failures.push(name + " → " + e.message); console.log("  ✗ " + name + " → " + e.message); }
}
function assert(cond, msg){
  if (!cond) throw new Error(msg || "断言失败");
}

/** 读文件（不存在返回 ""，便于「文件缺失」也是一条可读的错误）。 */
function read(rel){
  const p = path.join(ROOT, rel);
  try{ return fs.readFileSync(p, "utf8"); }catch(e){ return ""; }
}
function exists(rel){
  return fs.existsSync(path.join(ROOT, rel));
}

/** 递归列出目录下的文件（相对仓库根）。 */
function listFiles(rel){
  const out = [];
  const base = path.join(ROOT, rel);
  if (!fs.existsSync(base)) return out;
  (function walk(dir){
    for (const e of fs.readdirSync(dir, { withFileTypes: true })){
      const p = path.join(dir, e.name);
      if (e.isDirectory()) walk(p);
      else out.push(path.relative(ROOT, p).split(path.sep).join("/"));
    }
  })(base);
  return out.sort();
}

/**
 * **剥注释**（保留字符串内容）—— 判据扫源码时，注释里的 `document` 不算真依赖。
 * ⚠️ 字符串里的 `document` **要算**（模板字符串里真的可能藏 DOM 依赖）。
 *
 * ⚠️ **WXML / WXSS 的注释也要剥**（`<!-- -->` 与块注释）：
 *   迁移说明经常把「原型怎么写的」写进注释（如「用 wx:for 而不是 :nth-child(n)」）
 *   → 不剥注释的话，反向判据会把**注释里提到的 H5 写法**当成残留 → **假红**。
 */
function stripComments(src){
  let out = "";
  let i = 0;
  const n = src.length;
  let mode = null;      // null | "line" | "block" | "wxml" | "regex" | "'" | '"' | "`"
  // ⚠️ **r30：加「正则字面量」模式** —— 此前**不认识正则**，
  //   而正则里可以合法出现引号（如 `replace(/[&<>"']/g, …)`）→
  //   剥注释器把它当字符串起点 → **从那行起模式失步** → 后面的注释**没被剥掉** →
  //   注释里写的 `document` / `wx` / `localStorage` 被当成真宿主 API → **假红**
  //   （r30 实测：原型 core.js 新增一段注释就踩中了）。
  // ⚠️ **正则内容照常输出**（与字符串模式同策）→ **不可能造成假绿**（内容仍在扫描文本里），
  //   这里只修「模式失步」这一个方向。
  // ⚠️ **怎么区分「正则」与「除法」**：靠**前一个有效字符** ——
  //   `(`/`,`/`=`/`[`/`:`/`!`/`&`/`|`/`?`/`{`/`;` 之后、以及关键字之后 → 正则；否则 → 除法。
  let lastSig = "";     // 最近一个**非空白**的有效字符（判断「正则 vs 除法」用）
  let lastWord = "";    // 最近一个标识符/关键字（判断「关键字后 → 正则」用）
  const KEYWORDS = ["return","typeof","case","in","of","new","delete","void","do","else","yield","await","instanceof"];
  while (i < n){
    const c = src[i], c2 = src.substr(i, 2);
    if (mode === null){
      if (c2 === "//"){ mode = "line"; i += 2; continue; }
      if (c2 === "/*"){ mode = "block"; i += 2; continue; }
      if (c2 === "<!"){                       // WXML 注释 <!-- … -->
        const end = src.indexOf("-->", i);
        i = (end < 0) ? n : end + 3;
        continue;
      }
      if (c === "/" && c2 !== "/" && c2 !== "*"){
        // —— 可能是正则字面量，也可能是除法 ——
        const isRegex = lastSig === "" || "(,=:[!&|?{;".indexOf(lastSig) >= 0 || KEYWORDS.indexOf(lastWord) >= 0;
        if (isRegex){ mode = "regex"; out += c; i++; continue; }
        out += c; i++; lastSig = "/"; continue;
      }
      if (c === "'" || c === '"' || c === "`"){ mode = c; out += c; i++; continue; }
      if (!/\s/.test(c)){ lastSig = c; }
      if (/[A-Za-z0-9_$]/.test(c)) lastWord += c;
      else lastWord = "";
      out += c; i++; continue;
    }
    if (mode === "line"){
      if (c === "\n"){ mode = null; out += c; }
      i++; continue;
    }
    if (mode === "block"){
      if (c2 === "*/"){ mode = null; i += 2; continue; }
      i++; continue;
    }
    if (mode === "regex"){
      // ⚠️ **字符类 `[...]` 里的 `/` 不结束正则**；`\/` 是转义的斜杠
      if (c === "\\"){ out += src.substr(i, 2); i += 2; continue; }
      if (c === "["){ mode = "regex-class"; out += c; i++; continue; }
      if (c === "/"){ mode = null; out += c; i++; lastSig = "/"; continue; }
      out += c; i++; continue;
    }
    if (mode === "regex-class"){
      if (c === "\\"){ out += src.substr(i, 2); i += 2; continue; }
      if (c === "]"){ mode = "regex"; out += c; i++; continue; }
      out += c; i++; continue;
    }
    // 字符串模式
    if (c === "\\"){ out += src.substr(i, 2); i += 2; continue; }
    if (c === mode){ mode = null; }
    out += c; i++;
  }
  return out;
}

/**
 * 把一段**调用实参**按顶层逗号切开（括号 / 方括号 / 花括号里的逗号不算）。
 * ⚠️ **为什么要它**（r45）：判「某个调用有没有传第 4 个参数」时，
 *   正则 `[^,]*` 会把**嵌套调用里的逗号**也当成顶层逗号
 *   （如 `f(a, g(b, c))` → 看起来像 4 个参数）→ 判据会数错 → **假绿**。
 *   → 必须按**括号深度**切（深度 0 的逗号才是顶层逗号）。
 */
function splitTopArgs(body){
  const args = [];
  let depth = 0, cur = "";
  for (let i = 0; i < body.length; i++){
    const ch = body[i];
    if (ch === "(" || ch === "[" || ch === "{") depth++;
    else if (ch === ")" || ch === "]" || ch === "}") depth--;
    if (ch === "," && depth === 0){ args.push(cur); cur = ""; continue; }
    cur += ch;
  }
  args.push(cur);
  return args;
}

/**
 * 取出 `fname(` 调用的**参数列表**（按**括号配平**取边界）。
 * ⚠️ **为什么不能用正则 `fname\([^;]*\)`**（r45 实测踩过）：
 *   当**分号被注释吃掉**时（变异把 `;` 写进 `// 注释` 里），`[^;]*` 会一路跨到
 *   **后面另一个语句的右括号** → 取出来的「调用」根本不是那一句调用
 *   → 参数个数算错（第 4 个参数里混进了后面语句的文本）→ **判据恒真 = 假绿**。
 *   → 必须**按括号配平**取到真正的调用边界。
 */
function callArgsOf(src, fname){
  const i = src.indexOf(fname + "(");
  if (i < 0) return null;
  const open = i + fname.length;              // 指向 "("
  let depth = 0, j = open;
  for (; j < src.length; j++){
    const ch = src[j];
    if (ch === "(") depth++;
    else if (ch === ")"){ depth--; if (depth === 0) break; }
  }
  if (depth !== 0) return null;               // 没配平 → 不是完整调用
  return splitTopArgs(src.slice(open + 1, j));
}

/** 取出某个函数体的源码（按大括号配平）。 */
function fnBody(src, name){
  const i = src.indexOf("function " + name);
  if (i < 0) return "";
  let depth = 0, started = false;
  for (let k = i; k < src.length; k++){
    if (src[k] === "{"){ depth++; started = true; }
    else if (src[k] === "}"){ depth--; if (started && depth === 0) return src.slice(i, k + 1); }
  }
  return src.slice(i);
}

/** 收集小程序的源码文件（排除云函数与测试夹具 —— 那两处按 A5 豁免）。 */
function miniSources(){
  return listFiles("miniprogram").filter(function(f){
    if (f.indexOf("miniprogram/cloudfunctions/") === 0) return false;   // 云函数：按 A5 豁免
    if (f.indexOf("miniprogram/tests/") === 0) return false;            // 测试夹具：按 A5 豁免
    return /\.(js|wxml|wxss|json)$/.test(f);
  });
}

console.log("小程序守卫（minicheck）  " + new Date().toISOString().slice(0, 19).replace("T", " "));
console.log("仓库根     " + ROOT + "\n");

/* ============================================================ A1 骨架齐全 */

console.log("【A1 骨架齐全】");

check("app.json 存在，且 pages 数组逐条等于 PRD §4.1 的 35 条路由（顺序按导航层级）", () => {
  assert(exists("miniprogram/app.json"), "缺少 miniprogram/app.json");
  const app = JSON.parse(read("miniprogram/app.json"));
  const expected = [
    "pages/tools/index",     // P7 工具箱（**逻辑上的最外层** → 首位）
    "pages/home/index",      // P1 首页
    "pages/add/index",       // P2 添加物品
    "pages/detail/index",    // P3 物品详情
    "pages/settings/index",  // P4 设置
    "pages/category/index",  // P5 分类管理
    "pages/alert/index",     // P6 提醒中心
    // —— 百宝箱（第三个工具 · 不进 core.TOOLS，见 PRD §4.1 注）——
    "pages/kit/index",       // P8 百宝箱 · 目录
    "pages/kit/calc",        // P9 百宝箱 · 计算
    "pages/kit/img",         // P10 百宝箱 · 图片
    "pages/kit/collage",     // P11 百宝箱 · 拼图
    "pages/kit/photo",       // P12 百宝箱 · 证件照（r42 新增）
    "pages/kit/beads",       // P13 百宝箱 · 拼豆（r43 新增）
    "pages/kit/devtool",     // P14 百宝箱 · 开发者工具（r45 新增）
    "pages/kit/qrcode",      // P15 百宝箱 · 二维码（r46 新增）
    "pages/kit/kinship",     // P16 百宝箱 · 亲戚关系（r47 新增）
    "pages/kit/lunar",       // P17 百宝箱 · 农历干支（r48 新增）
    // —— 瘦了么（r55 · 第 4 个工具 · 不进 core.TOOLS，见 PRD §4.1 注）——
    "pages/weight/index",   // P18 瘦了么 · 首页
    "pages/weight/add",     // P19 瘦了么 · 记一笔
    "pages/weight/stats",   // P20 瘦了么 · 趋势
    "pages/weight/list",    // P21 瘦了么 · 全部记录
    "pages/weight/detail",  // P22 瘦了么 · 详情
    "pages/weight/settings", // P23 瘦了么 · 设置
    "pages/weight/voice",   // P24 瘦了么 · 语音记一次（r59 · 阶段三 S3）
    // —— 记账（r62 · 第 5 个工具 · **进 core.TOOLS** → 有冷启动落点、可设为默认）——
    "pages/ledger/index",    // P25 记账 · 首页
    "pages/ledger/add",      // P26 记账 · 记一笔
    "pages/ledger/capture",  // P27 记账 · 采集（语音 / 识图共用）
    "pages/ledger/stats",    // P28 记账 · 统计
    "pages/ledger/detail",   // P29 记账 · 详情
    "pages/ledger/settings", // P30 记账 · 设置
    // —— 待办（r62 · 第 6 个工具 · **进 core.TOOLS** → 有冷启动落点、可设为默认）——
    "pages/todo/index",      // P31 待办 · 列表
    "pages/todo/add",        // P32 待办 · 录入
    "pages/todo/capture",    // P33 待办 · 语音抽取与核对
    "pages/todo/detail",     // P34 待办 · 详情
    "pages/todo/export"      // P35 待办 · 导出与清理
  ];
  assert(Array.isArray(app.pages), "app.json 缺 pages 数组");
  assert(app.pages.length === expected.length,
         "pages 应有 " + expected.length + " 条，实际 " + app.pages.length + " 条：" + JSON.stringify(app.pages));
  for (let i = 0; i < expected.length; i++){
    assert(app.pages[i] === expected[i],
           "pages[" + i + "] 应为 " + expected[i] + "，实际 " + app.pages[i] +
           "（顺序按导航层级：tools → home → add → detail → settings → category → alert → kit）");
  }
});

check("app.json 的路由必须与 PRD §4.1 的表格逐条一致（文档 ↔ 实现对账）", () => {
  const prd = read("docs/PRD.md");
  assert(prd.length > 0, "读不到 docs/PRD.md");
  const sec = prd.slice(prd.indexOf("### 4.1 "), prd.indexOf("### 4.2 "));
  assert(sec.length > 0, "PRD 里未找到 §4.1 页面清单");
  const routes = [];
  for (const line of sec.split("\n")){
    // ⚠️ **行首的 P 编号可能带粗体也可能不带**（`**P7**` / `P1`）→ 粗体标记要可选
    // ⚠️ **页号可能有两位数**（P10 / P11 —— 百宝箱的 4 个页面）→ `\d+`，不是 `\d`
    //    （用 `\d` 时 P10 会被解析成 "P1" + 多出来的 "0" → 整行解析失败 → 路由少算）
    const m = line.match(/^\|\s*\*{0,2}P\d+\*{0,2}\s*\|[^|]*\|\s*`([^`]+)`/);
    if (m) routes.push(m[1]);
  }
  assert(routes.length === 35, "PRD §4.1 解析到 " + routes.length + " 条路由（应 35 条 · r62 记账 6 页 + 待办 5 页）");
  const app = JSON.parse(read("miniprogram/app.json"));
  for (let i = 0; i < routes.length; i++){
    // ⚠️ **PRD 的路由带前导 `/`，app.json 的不带** → 比较时统一去掉前导斜杠
    // ⚠️ **详情页路由带查询串**（`/pages/detail/index?id=`）→ app.json 里不能带查询串 → 一并去掉
    const norm = function(s){ return String(s).replace(/^\//, "").replace(/\?.*$/, ""); };
    const a = norm(app.pages[i]);
    const b = norm(routes[i]);
    assert(a === b,
           "app.json pages[" + i + "] = " + app.pages[i] + "，PRD §4.1 第 " + (i + 1) + " 条是 " + routes[i]);
  }
});

check("app.json.tabBar.custom === true，且 tabBar.list 长度 2–5（平台硬要求）", () => {
  const app = JSON.parse(read("miniprogram/app.json"));
  assert(app.tabBar, "app.json 缺 tabBar");
  assert(app.tabBar.custom === true, "tabBar.custom 必须为 true（原生 tabBar → 自绘，§14.4）");
  assert(Array.isArray(app.tabBar.list), "tabBar 缺 list 数组");
  assert(app.tabBar.list.length >= 2 && app.tabBar.list.length <= 5,
         "tabBar.list 长度必须 2–5（平台硬要求），实际 " + app.tabBar.list.length);
  for (const it of app.tabBar.list){
    assert(app.pages.indexOf(it.pagePath) >= 0,
           "tabBar.list 的 pagePath " + it.pagePath + " 不在 pages 里");
  }
});

check("根 project.config.json 的 miniprogramRoot === \"miniprogram/\"", () => {
  assert(exists("project.config.json"), "缺少根 project.config.json");
  const cfg = JSON.parse(read("project.config.json"));
  assert(cfg.miniprogramRoot === "miniprogram/",
         "miniprogramRoot 应为 \"miniprogram/\"，实际 " + JSON.stringify(cfg.miniprogramRoot));
});

check("页面目录 + custom-tab-bar/ 的 .js/.json/.wxml/.wxss 四件套齐全", () => {
  const dirs = [
    "miniprogram/pages/tools", "miniprogram/pages/home", "miniprogram/pages/add",
    "miniprogram/pages/detail", "miniprogram/pages/settings", "miniprogram/pages/category",
    "miniprogram/pages/alert", "miniprogram/pages/kit",
    "miniprogram/custom-tab-bar"
  ];
  for (const d of dirs){
    for (const ext of ["js", "json", "wxml", "wxss"]){
      const f = d + "/index." + ext;
      assert(exists(f), "缺文件：" + f);
      assert(read(f).length > 0, "文件为空：" + f);
    }
  }
});

check(".gitignore 含 miniprogram_npm/（构建产物不入库，§14.4）", () => {
  const gi = read(".gitignore");
  assert(gi.length > 0, "读不到 .gitignore");
  assert(/^miniprogram_npm\/$/m.test(gi), ".gitignore 缺 miniprogram_npm/ 规则");
});

/* ============================================================ A2 L1 等价且可测 */

console.log("\n【A2 L1 等价且可测】");

check("miniprogram/utils/core.js 的导出集合与 prototype/core.js **逐名一致**（不多不少）", () => {
  const p = path.join(MINI, "utils", "core.js");
  assert(fs.existsSync(p), "缺少 miniprogram/utils/core.js");
  const proto = require(path.join(ROOT, "prototype", "core.js"));
  const mini = require(p);
  const a = Object.keys(proto).sort();
  const b = Object.keys(mini).sort();
  assert(a.length === b.length,
         "导出成员数不同：prototype " + a.length + " 个，miniprogram " + b.length + " 个");
  for (let i = 0; i < a.length; i++){
    assert(a[i] === b[i], "第 " + (i + 1) + " 个导出成员不同：" + a[i] + " vs " + b[i]);
  }
  // ⚠️ **r30：成员数量口径改为「从 PRD §14.5.1 现读现比」**，不再写死数字 ——
  //   此前写死「47 函数 + 5 常量」→ 往 L1 加一个常量就必红 → **数字自己会漂**
  //   （与 selfcheck DoD 88③ 的同款教训，这里是同一件事的第二处）。
  const prdL1 = read("docs/PRD.md");
  const mL1 = prdL1.match(/成员清单（(\d+) 个函数 \+ (\d+) 个常量）/);
  assert(mL1, "PRD §14.5.1 必须写明成员数量（「成员清单（N 个函数 + M 个常量）」）");
  const names = Object.keys(mini).filter(function(k){ return k !== "getDB" && k !== "setDB"; });
  const fns = names.filter(function(k){ return typeof mini[k] === "function"; });
  const consts = names.filter(function(k){ return typeof mini[k] !== "function"; });
  assert(fns.length === Number(mL1[1]),
         "L1 函数应为 " + mL1[1] + " 个（PRD §14.5.1），实际 " + fns.length);
  assert(consts.length === Number(mL1[2]),
         "L1 常量应为 " + mL1[2] + " 个（PRD §14.5.1），实际 " + consts.length);
  for (const k of names) assert(mini[k] !== undefined, "导出成员 " + k + " 是 undefined");
});

check("miniprogram/utils/core.js 是 prototype/core.js 的**逐字节副本**（零改动）", () => {
  const a = read("prototype/core.js");
  const b = read("miniprogram/utils/core.js");
  assert(a.length > 0 && b.length > 0, "读不到 core.js");
  assert(a === b, "miniprogram/utils/core.js 与 prototype/core.js 不是逐字节一致（L1 层必须是零改动副本）");
});

check("L1 层**不含** document / window / localStorage / wx / 定时器 → 可裸 require", () => {
  const code = stripComments(read("miniprogram/utils/core.js"));
  const FORBIDDEN = ["document", "window", "localStorage", "wx", "setTimeout", "setInterval",
                     "requestAnimationFrame", "navigator", "fetch", "XMLHttpRequest",
                     "innerHTML", "addEventListener", "getElementById"];
  const hit = FORBIDDEN.filter(function(w){ return new RegExp("\\b" + w + "\\b").test(code); });
  assert(hit.length === 0, "core.js 里出现了宿主 API：" + hit.join(", ") + " → 裸 require 会崩");
});

check("node --test miniprogram/tests/ 全绿（零依赖，Node 内置 node:test）", () => {
  const files = listFiles("miniprogram/tests").filter(function(f){ return /\.test\.js$/.test(f); });
  assert(files.length > 0, "miniprogram/tests/ 下没有 *.test.js");
  try{
    const out = execFileSync(process.execPath, ["--test", "miniprogram/tests/*.test.js"],
                             { cwd: ROOT, encoding: "utf8", timeout: 120000 });
    assert(/^# fail 0$/m.test(out), "L1 单测有失败项");
  }catch(e){
    const out = (e.stdout || "") + (e.stderr || "");
    throw new Error("L1 单测未通过：" + out.split("\n").filter(function(l){ return l.indexOf("not ok") >= 0; }).slice(0, 5).join(" | "));
  }
});

check("L1 单测**至少覆盖七组口径**（日期引擎 / 三组取 min / 组约束 / 档位去重 / 导出往返 / 默认工具容错 / 提醒扫描）", () => {
  const files = listFiles("miniprogram/tests").filter(function(f){ return /\.test\.js$/.test(f); });
  const src = files.map(function(f){ return read(f); }).join("\n");
  const MUST = [
    ["日期引擎 · 月末 clamp", /addMonths[\s\S]{0,200}2026-02-28/],
    ["日期引擎 · 闰年", /addYears[\s\S]{0,200}2025-02-28/],
    ["到期日 · 三组取 min", /effectiveExpiry/],
    ["组约束（§7.1）", /groupComplete[\s\S]{0,200}isHalfGroup|isHalfGroup[\s\S]{0,200}groupComplete/],
    ["提醒档位去重（§7.4）", /hasBit[\s\S]{0,400}addBit/],
    ["导出 / 回导往返（DoD 22）", /exportPayload/],
    ["默认工具容错（§4.4.2）", /resolveDefaultTool/],
    // ⚠️ **提醒扫描（DoD 12 / 13 / 16）**：`alerts.js` 是**小程序端自己重写的模块**
    //   （原型那边是 inline 的）→ **原型侧的 selfcheck 结构上覆盖不到它** →
    //   这组单测在小程序端一度**一条守卫都没有**。
    ["提醒扫描 · 扫描 + 置位 + 落盘（DoD 12 / 13 / 16）", /alerts\.scanAlerts[\s\S]{0,4000}alerts\.scanAll/]
  ];
  for (const [label, re] of MUST){
    assert(re.test(src), "L1 单测缺少这一组口径：" + label);
  }
});

/* ============================================================ A3 存储层合规 */

console.log("\n【A3 存储层合规（§14.4 ①③④⑤）】");

const MINI_SRC = miniSources();

check("miniprogram/ 全量源码**零同步布尔回滚**（不得出现 if (!save / if (!apply / if(!commit）", () => {
  const BAD = [/if\s*\(\s*!\s*save\s*\(/, /if\s*\(\s*!\s*apply\s*\(/, /if\s*\(\s*!\s*commit\s*\(/,
               /if\s*\(\s*!\s*storage\.save\s*\(/, /if\s*\(\s*!\s*storage\.commit\s*\(/];
  for (const f of MINI_SRC){
    if (!/\.js$/.test(f)) continue;
    const code = stripComments(read(f));
    for (const re of BAD){
      const m = code.match(re);
      assert(!m, f + " 出现同步布尔回滚「" + m + "」—— 小程序端 wx.setStorage 是异步的，布尔恒真 → 永不回滚（DoD 60）");
    }
  }
});

check("每处写盘都有 success / fail **双分支**（wx.setStorage 必须成对出现）", () => {
  const f = "miniprogram/utils/storage.js";
  const code = stripComments(read(f));
  const sets = code.match(/wx\.setStorage\s*\(/g) || [];
  assert(sets.length > 0, "storage.js 里没有 wx.setStorage 调用");
  const succ = code.match(/success\s*:\s*function/g) || [];
  const fail = code.match(/fail\s*:\s*function/g) || [];
  assert(succ.length >= sets.length,
         "wx.setStorage 有 " + sets.length + " 处，但 success 分支只有 " + succ.length + " 个");
  assert(fail.length >= sets.length,
         "wx.setStorage 有 " + sets.length + " 处，但 fail 分支只有 " + fail.length + " 个");
  // 删除类 API 同样要双分支
  const removes = code.match(/wx\.removeStorage\s*\(/g) || [];
  const rSucc = code.match(/success\s*:\s*function/g) || [];
  assert(rSucc.length >= sets.length + removes.length - 1,
         "removeStorage 的 success 分支缺失");
});

check("fail 分支才提示「保存失败，请重试」，且**不出现「已保存」**（DoD 60）", () => {
  const code = stripComments(read("miniprogram/utils/storage.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  // ⚠️ **失败提示走 i18n 字典**（不是硬编码字面量）→ 判据查**字典里的逐字文案**
  assert(i18n.FLAT["toast.saveFailed"] === "保存失败，请重试",
         "i18n 字典里的 toast.saveFailed 必须逐字等于「保存失败，请重试」，实际 " +
         JSON.stringify(i18n.FLAT["toast.saveFailed"]));
  // 「已保存」不得出现在存储层（它是页面层的成功提示）
  assert(code.indexOf("已保存") < 0, "存储层里出现「已保存」→ 写盘失败也可能弹它（界面说谎）");
  // 失败提示必须由 fail 分支触发（quiet 时不弹）
  const saveBody = fnBody(code, "save");
  const failIdx = saveBody.indexOf("fail: function");
  assert(failIdx >= 0, "save() 里找不到 fail 分支");
  const failBody = saveBody.slice(failIdx, failBodyEnd(saveBody, failIdx));
  assert(/toastFail\s*\(\s*\)/.test(failBody), "fail 分支里没有提示失败");
  assert(/if\s*\(\s*!\s*quiet\s*\)/.test(failBody), "fail 分支没有区分 quiet");
});

/** 从 `from` 起到下一个 `});` 之前的一段源码（用于截取回调体）。 */
function failBodyEnd(src, from){
  const end = src.indexOf("});", from);
  return end < 0 ? from + 600 : end;
}

check("commit() 已 Promise 化，且 okMsg **只在 success 分支**弹", () => {
  const code = stripComments(read("miniprogram/utils/storage.js"));
  const body = fnBody(code, "commit");
  assert(body.length > 0, "storage.js 里没有 commit()");
  assert(/Promise\.resolve\s*\(/.test(body), "commit() 没有 Promise 化");
  // okMsg 的弹窗必须落在 `ok` 为真的分支里（失败分支之后）
  const okIdx = body.indexOf("if (!ok)");
  assert(okIdx >= 0, "commit() 里找不到失败分支");
  const after = body.slice(okIdx);
  // ⚠️ **失败分支的边界 = `if (!ok){ … return false; }`** ——
  //   往后一路切到 `return true` 会把**成功分支的 toast 一起切进来** → 误判「失败分支弹了 toast」。
  const failEnd = after.indexOf("return false");
  assert(failEnd >= 0, "commit() 的失败分支里没有 return false");
  const failBranch = after.slice(0, failEnd);
  assert(failBranch.indexOf("wx.showToast") < 0, "失败分支里弹了 toast（成功提示只能在 success 分支）");
  const msgIdx = after.slice(failEnd).search(/okMsg|msg/);
  assert(msgIdx >= 0, "commit() 里找不到 okMsg 的处理");
  // 成功分支里必须有弹提示的动作
  assert(/wx\.showToast/.test(after.slice(failEnd)), "成功分支里没有弹 okMsg");
});

check("计数回滚是**快照式**（取操作前值，不是自减）；EVER_ADDED 已纳入快照范围", () => {
  const code = stripComments(read("miniprogram/utils/storage.js"));
  assert(/everBefore\s*=/.test(code), "commit() 没有单独快照 EVER_ADDED");
  assert(/EVER_ADDED\s*=\s*everBefore/.test(code), "回滚时没有把 EVER_ADDED 还原回快照值");
  assert(!/EVER_ADDED\s*[-+]=\s*1/.test(code), "EVER_ADDED 出现了自增/自减 → 回滚不能靠自减");
  assert(!/EVER_ADDED\s*--/.test(code), "EVER_ADDED 出现了自减");
});

check("主键用 wx.setStorage（异步）、影子键用 wx.setStorageSync（同步）—— 顺序可保证", () => {
  const code = stripComments(read("miniprogram/utils/storage.js"));
  assert(/wx\.setStorage\s*\(/.test(code), "主键没有用 wx.setStorage");
  assert(/wx\.setStorageSync\s*\(/.test(code), "影子键没有用 wx.setStorageSync");
  // 影子键写入必须在主键的 success 分支里
  const syncIdx = code.indexOf("wx.setStorageSync");
  const succIdx = code.indexOf("success: function");
  assert(syncIdx > succIdx, "影子键写入不在主键的 success 分支里 → 「主键成功 → 影子键写入」不成立");
  // ⚠️ **反向断言**（r44 加）：影子键**不得**用异步 wx.setStorage 写（§14.4 ③「禁止两个都异步」）。
  //   **为什么上面三条正向断言抓不到它**（实测 M169 就是这么混过去的）：
  //   storage.js 里**另有一处** `wx.setStorageSync(PREFS_KEY, ...)`（writePrefs 里的独立影子键写）
  //   → 影子键改成异步之后，那一处**仍在**
  //   → 「出现过 wx.setStorageSync」照样过，「第一次 setStorageSync 在 success 分支之后」也照样过
  //   → **三条正向断言对「影子键改成异步」完全没有区分力**（= 假绿）。
  //   → 必须**反向**断言：影子键**没有**异步写。
  //   ⚠️ **只认 setStorage，不认 getStorage**：读影子键本来就该用异步读（readPrefs）→ 不能误伤。
  assert(!/wx\.setStorage\s*\(\s*\{\s*key\s*:\s*PREFS_KEY/.test(code),
    "影子键用了异步 wx.setStorage 写 → 与主键并发发起 → 「主键落盘成功 → 影子键写入」不再可保证（§14.4 ③）");
  // 且整个存储层**不得**用 wx.getStorageSync 全量读
  // ⚠️ **r27 精确豁免**：`miniprogram/utils/ai.js` 要读**一个标量**（识别密钥）→ 允许**同步**读那一个键。
  //   但**只允许**读那一个键 —— 读 DB / 读别的键 = 违反 A5「零全量读」，照样判红。
  //   ⚠️ **豁免必须收窄**：豁免写成「这个文件随便同步读」→ 以后有人往里塞一次全量读也没人管。
  for (const f of MINI_SRC){
    if (!/\.js$/.test(f)) continue;
    const c = stripComments(read(f));
    if (f === "miniprogram/utils/ai.js"){
      const reads = c.match(/wx\.getStorageSync\s*\([^)]*\)/g) || [];
      for (const r of reads){
        assert(/KEY_STORAGE/.test(r),
          "utils/ai.js 的同步读**只允许**读 KEY_STORAGE 这一个标量键（实得 " + r + "）—— "
          + "读 DB / 读别的键 = 违反 A5「零全量读」");
      }
      continue;
    }
    const m = c.match(/wx\.getStorageSync\s*\(/);
    assert(!m, f + " 出现 wx.getStorageSync（同步读）→ 启动耗时受影响，且违反 A5「零全量读」");
  }
});

/* ⚠️ **r58 新增**：小程序端 storage.js 的 migrate **真跑**（v2 → v3）。
 *
 *   ⚠️ **为什么必须有这条**（r57 的 M605 / M606 **漏网**实测）：
 *     本仓库有**两份** migrate —— 原型的在 `prototype/index.html`（页面层），
 *     小程序端的在 `miniprogram/utils/storage.js`（L1）。
 *     r57 的 DoD 119 断言只守了**原型那一侧**（`g.migrate` 跑在原型沙箱里），
 *     而本闸**零条**断言真的 require 小程序端 storage.js 并跑它的 migrate
 *     → 小程序端那份 migrate **改了没人知道** = **一条活着的假绿**。
 *     → 「同一件事的两份实现，只守一份」是最隐蔽的一类覆盖缺口。
 *
 *   ⚠️ **判据必须「真跑」而不是「扫源码」**：扫源码只能证明「那行字还在」，
 *     证明不了「跑起来对不对」。M605 把补齐那行换成注释、M606 把版本号改成 2，
 *     两者**源码文本都还在文件里**（M605 那行变成了注释）→ 静态扫法照样绿。
 *
 *   ⚠️ **为什么能在 Node 里 require**：storage.js 顶层**只 require 本地模块**、
 *     **不碰 wx**（wx 只在函数体内用）→ 顶层安全；`migrate()` 是**同步纯函数**
 *     （只改传入的 db 对象，不读写存储）→ 可直接调。
 */
check("小程序端 storage.js 的 migrate 真跑：v2 库必须升到 v4（补 weights / weightSettings / ledgerEntries + bump 版本号）【DoD 27 / 119】", () => {
  const storage = require(path.join(MINI, "utils", "storage.js"));
  const v2 = {
    schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: false, defaultTool: null, deviceId: "d-mini-mig-00000",
    categories: [{ id: "c_food", name: "食品", def: true, order: 1 }], items: [],
    lastCategory: null, lastShelfByCat: {}
  };
  const db = storage.migrate(JSON.parse(JSON.stringify(v2)));

  // ① **必须 bump 到 4**（迁移脚本的触发条件就是版本号变化 → 不 bump 这段就是死代码）
  //    ⚠️ **r62 · 迁移链现在到 v4**（v2 → v3 加 weights → v4 加 ledgerEntries）
  assert(db.schemaVersion === 4,
    "小程序端 migrate 后 schemaVersion 必须是 4（不 bump → 迁移脚本是死代码，老用户永远拿不到 weights / ledgerEntries 键），实得 " + db.schemaVersion);
  // ② **必须补 weights 数组**（老用户第一次记体重就靠它）
  assert(Array.isArray(db.weights),
    "小程序端 migrate 后必须有 weights 数组（老用户第一次记体重就靠它），实得 " + JSON.stringify(db.weights));
  assert(db.weights.length === 0,
    "v2 库没有历史体重 → migrate 后 weights 必须是空数组，实得 " + db.weights.length + " 条");
  // ③ **必须补 weightSettings 且是归一化后的对象**（不补 → 页面层拿到的永远是脏设置）
  assert(db.weightSettings && typeof db.weightSettings === "object" && !Array.isArray(db.weightSettings),
    "小程序端 migrate 后必须有 weightSettings 对象（不补 → 页面层拿到的永远是脏设置），实得 " + JSON.stringify(db.weightSettings));
  const wantKeys = ["heightCm", "onboarded", "targetDate", "targetWeightG", "unit"];
  const gotKeys = Object.keys(db.weightSettings).sort();
  assert(gotKeys.join(",") === wantKeys.join(","),
    "小程序端 migrate 后 weightSettings 的键集合必须是 " + wantKeys.join(",") + "（DoD 119），实得 " + gotKeys.join(","));
  assert(db.weightSettings.unit === "kg",
    "小程序端 migrate 后 weightSettings.unit 必须是 kg（归一化的默认单位），实得 " + JSON.stringify(db.weightSettings.unit));
  // ③ **必须补 ledgerEntries**（r62 · 记账模块 PRD B5.1~B5.6：老用户第一次记账就靠它）
  assert(Array.isArray(db.ledgerEntries),
    "小程序端 migrate 后必须有 ledgerEntries 数组（老用户第一次记账就靠它），实得 " + JSON.stringify(db.ledgerEntries));
  assert(db.ledgerEntries.length === 0,
    "v2 库没有历史账目 → migrate 后 ledgerEntries 必须是空数组，实得 " + db.ledgerEntries.length + " 条");
  // ④ **根对象恒为 15 键**（原型侧那条在 selfcheck 的 DoD 119③ 里 → 这里守**小程序端**那一份）
  assert(Object.keys(db).length === 15,
    "小程序端 migrate 后根对象必须恒为 15 键（PRD §7.5），实得 " + Object.keys(db).length + " 键：" + Object.keys(db).sort().join(","));
});

check("「清空全部数据」**同时删除 _corrupted 副本**（DoD 63 / §14.4 ④）", () => {
  const code = stripComments(read("miniprogram/utils/storage.js"));
  assert(/CORRUPTED_KEY/.test(code), "storage.js 里没有 _corrupted 副本的常量");
  const clearBody = code.slice(code.indexOf("function clearAll("));
  assert(clearBody.indexOf("CORRUPTED_KEY") >= 0,
         "clearAll() 没有删 _corrupted 副本 → 用户以为清干净了，设备上还留着完整台账的副本");
});

check("save(DB, quiet) 的 fail 分支**不弹 toast** 但**必须 console.warn**", () => {
  const code = stripComments(read("miniprogram/utils/storage.js"));
  const saveBody = fnBody(code, "save");
  const failIdx = saveBody.indexOf("fail: function");
  assert(failIdx >= 0, "save() 里找不到 fail 分支");
  const failBody = saveBody.slice(failIdx, failBodyEnd(saveBody, failIdx));
  assert(/console\.warn/.test(failBody), "fail 分支里没有 console.warn（quiet 写失败必须留痕）");
  assert(/if\s*\(\s*!\s*quiet\s*\)/.test(failBody), "fail 分支没有区分 quiet → quiet 写也会弹 toast");
  // quiet 写必须走 console.warn（不能静默）—— **调用点在页面层**（storage.js 里没有自调用）
  const quietCall = MINI_SRC.filter(function(f){ return /\.js$/.test(f); }).map(function(f){
    return stripComments(read(f));
  }).join("\n").match(/\.save\s*\([^,)]*,\s*true\s*\)/g);
  assert(quietCall && quietCall.length > 0, "全项目找不到 quiet 写（save(db, true)）的调用点 → quiet 语义无处落地");
});

/* ============================================================ A4 迁移清单逐行落地 */

console.log("\n【A4 迁移清单逐行落地（§14.4）】");

check("`:root` → `page{}`：27 个 token 全部落地，**不得运行时降级**", () => {
  const wxssFiles = listFiles("miniprogram").filter(function(f){ return /\.wxss$/.test(f); });
  for (const f of wxssFiles){
    const c = stripComments(read(f));
    assert(c.indexOf(":root") < 0, f + " 出现了 :root（小程序没有根选择器）");
  }
  const app = stripComments(read("miniprogram/app.wxss"));
  assert(/page\s*\{/.test(app), "WXSS 里没有 page{}（令牌必须落在 page 上）");
  const block = app.slice(app.indexOf("page{"), app.indexOf("}", app.indexOf("page{")));
  const tokens = (block.match(/--[a-z0-9-]+\s*:/g) || []).map(function(s){ return s.replace(/\s*:$/, ""); });
  const uniq = Array.from(new Set(tokens));
  assert(uniq.length === 27, "page{} 里应落地 27 个令牌，实际 " + uniq.length + " 个：" + uniq.join(","));
  // 不得有运行时降级（小程序没有 document.documentElement / setProperty）
  for (const f of MINI_SRC){
    if (!/\.js$/.test(f)) continue;
    const c = stripComments(read(f));
    assert(c.indexOf("setProperty") < 0, f + " 出现 setProperty（运行时降级，小程序没有这个 API）");
  }
});

check("`:nth-child(n)` 零残留（6 处波纹 → wx:for + animation-delay）", () => {
  for (const f of MINI_SRC){
    const c = stripComments(read(f));
    const m = c.match(/:nth-child\s*\(/);
    assert(!m, f + " 出现 :nth-child(" + (m ? m[0] : "") + ")（WXSS 不支持带参数的伪类）");
  }
  // 波纹动画必须用 animation-delay（6 个）
  const add = stripComments(read("miniprogram/pages/add/index.js"));
  const addWxml = stripComments(read("miniprogram/pages/add/index.wxml"));
  const addWxss = stripComments(read("miniprogram/pages/add/index.wxss"));
  assert(/animation-delay/.test(add) || /animation-delay/.test(addWxml) || /animation-delay/.test(addWxss),
         "语音「识别中…」波纹没有用 animation-delay 表达逐个延迟");
  // 且波纹必须是 wx:for 生成的 6 个（不是写死 6 个标签）
  assert(/wx:for/.test(addWxml), "波纹没有用 wx:for 生成");
});

check("innerHTML 整页渲染 → WXML + setData；**不得**一次性 setData 千条（列表分片 20/20）", () => {
  for (const f of MINI_SRC){
    const c = stripComments(read(f));
    assert(c.indexOf("innerHTML") < 0, f + " 出现 innerHTML（小程序没有 DOM）");
  }
  const home = read("miniprogram/pages/home/index.js");
  assert(/CHUNK\s*=\s*20/.test(home), "首页列表没有 20 条分片常量");
  assert(/onReachBottom/.test(home), "首页没有 onReachBottom 追加逻辑");
  assert(/appendChunk/.test(home), "首页没有分片追加函数");
});

check("原生 tabBar → custom:true + 自绘；跨工具切换用 reLaunch，不用 switchTab", () => {
  const app = JSON.parse(read("miniprogram/app.json"));
  assert(app.tabBar.custom === true, "tabBar.custom 不为 true");
  const tools = stripComments(read("miniprogram/pages/tools/index.js"));
  assert(/wx\.reLaunch/.test(tools), "工具箱页没有用 reLaunch");
  assert(!/wx\.switchTab/.test(tools), "工具箱页用了 switchTab（工具箱不是 tabBar 页面）");
});

/**
 * **冷启动落点：判据绑「语义」，不绑「一个字面量」**。
 *
 * ⚠️ **踩坑实录（2026-10-22 · 变异 M178 漏网）**：
 *   原判据只有一句 `app.indexOf("entryPagePath") < 0` —— **只禁了这一个字面量**。
 *   变异把 reLaunch 的 url 换成 `wx.getLaunchOptionsSync().path || "/pages/home/index"`：
 *   那**语义完全等价**（都是「小程序页面路径」，都不是「工具路由」）
 *   → 判据照样绿 → **一条活着的假绿**。
 *   → 教训：**「启动路径」有一族等价写法**
 *     （`entryPagePath` / `getLaunchOptionsSync().path` / `getEnterOptionsSync().path` /
 *      `getCurrentPages()[0].route`）→ **要禁就得禁一族**，禁一个词等于没禁。
 *
 * 下面三条子判据**各配一条变异**证明可证伪：
 *   ① 禁族（M178） / ② url 必须是字面量（M186） / ③ 落点由 defaultTool 二选一（M185）
 */
check("冷启动落点由 defaultTool 决定，不得用启动路径（entryPagePath 一族）", () => {
  const app = stripComments(read("miniprogram/app.js"));
  assert(/onLaunch/.test(app), "app.js 里没有 onLaunch");
  assert(/wx\.reLaunch/.test(app), "onLaunch 没有 reLaunch");

  // —— ① 禁「启动路径」这一**族**来源（不只 entryPagePath 这一个字面量）——
  const banned = [
    ["entryPagePath", "小程序页面路径（不是工具路由）"],
    ["getLaunchOptionsSync", "启动参数里的 path（页面路径）"],
    ["getEnterOptionsSync", "进入参数里的 path（页面路径）"],
    ["getCurrentPages", "页面栈首个路由（页面路径）"]
  ];
  for (const b of banned){
    assert(app.indexOf(b[0]) < 0,
      "用了 " + b[0] + "（" + b[1] + "）→ 冷启动落点永远进工具箱页，「设为默认」形同虚设");
  }

  // —— ② reLaunch 的 url 必须是**字面量**页面路径（落点只有两个固定页面）——
  //    任何「动态拼 url」的写法都红 —— 哪怕它没用上面族里的 API 名。
  const urls = [];
  const re = /wx\.reLaunch\(\s*\{([\s\S]*?)\}/g;
  let mm;
  while ((mm = re.exec(app))){
    const u = /url\s*:\s*([^,}]+)/.exec(mm[1]);
    if (u) urls.push(u[1].trim());
  }
  assert(urls.length > 0, "找不到 wx.reLaunch 的 url 参数");
  for (const u of urls){
    // ⚠️ **r62 · 落点不再硬编码**：多页工具（记账 / 待办）各有自己的首页 →
    //   落点由**注册表条目的 `page`** 决定 → reLaunch 的 url 允许是**落点变量**。
    //   但**只允许两种形态**：① 字面量页面路径 ② 名为 `landing` 的变量。
    //   其它动态写法（拼字符串 / 调函数）一律红 —— 那正是「冷启动弹进某个详情页」的老坑。
    const isLiteral = /^["'`]\/pages\/[a-z-]+\/index(\?[^"'`]*)?["'`]$/.test(u);
    const isLanding = /^(r\.)?landing$/.test(u);
    assert(isLiteral || isLanding,
      "reLaunch 的 url 既不是字面量页面路径、也不是落点变量，而是 " + u +
      "（落点必须是注册表 `page` 或 /pages/tools/index，由 defaultTool 决定）");
  }

  // —— ③ 落点必须**由 defaultTool 二选一**（同一条语句里三者同时出现）——
  //    ⚠️ 绑定「决策语句」而不是「全文出现过 defaultTool」：
  //    全文出现过 defaultTool（读盘、脏值归零都要读）**不代表**落点由它决定。
  // ⚠️ **r62 · 落点由「注册表条目的 `page`」决定**（不再二选一硬编码路径）：
  //   默认工具 = 冷启动直达那个工具的首页 → 落点取 `core.findTool(defaultTool).page`，
  //   兜底才是工具箱页 → 判据拆成两半，各管一件事：
  //   ③a `defaultTool` 必须**喂给注册表查表**（`findTool`）—— 否则落点与默认工具脱钩；
  //   ③b 落点语句必须**同时**出现 `.page`（工具自己的首页）与 `/pages/tools/index`（兜底工具箱页）。
  //   ⚠️ **为什么拆成两半**：r62 起「查表」与「取落点」是**两条语句**（`defTool` 是中间变量）→
  //   早先那种「一条语句里同时出现三个关键词」的判据会**永远失配**（= 假绿）。
  const foundLookup = /defaultTool[^;]*findTool|findTool[^;]*defaultTool/.test(app);
  assert(foundLookup,
    "找不到「用 defaultTool 查注册表」的语句 → 落点可能被别的东西（物品数、启动参数）决定，" +
    "「设为默认」会失效（PRD §4.4.2 / DoD 68）");
  const landingStmt = /const\s+landing\s*=[^;]*;/.exec(app);
  assert(landingStmt && /\.page/.test(landingStmt[0]) && /\/pages\/tools\/index/.test(landingStmt[0]),
    "落点语句必须同时出现注册表的 `.page`（工具自己的首页）与 `/pages/tools/index`（兜底工具箱页），实得：" +
    (landingStmt ? landingStmt[0] : "（找不到落点语句）"));
});

check("内联 <svg> 零残留；图标走 PNG 资源；环形进度用 <canvas type=\"2d\">", () => {
  for (const f of MINI_SRC){
    const c = stripComments(read(f));
    assert(c.indexOf("<svg") < 0, f + " 出现内联 <svg>（小程序不支持内联 SVG）");
    assert(c.indexOf("svg+xml") < 0, f + " 出现 svg data URI（WXSS 不保证生效）");
  }
  const detail = read("miniprogram/pages/detail/index.wxml");
  assert(/<canvas[^>]*type="2d"/.test(detail), "详情页的环形进度没用 <canvas type=\"2d\">");
  // 图标资源必须真实存在
  const icons = listFiles("miniprogram/assets/icons").filter(function(f){ return /\.png$/.test(f); });
  assert(icons.length > 0, "没有 PNG 图标资源");
  // WXML 里引用的每个图标路径都必须存在
  for (const f of MINI_SRC.filter(function(x){ return /\.wxml$/.test(x); })){
    const c = read(f);
    for (const m of c.matchAll(/src="(\/[^"]+)"/g)){
      const p = "miniprogram" + m[1];
      assert(exists(p), f + " 引用的图标 " + m[1] + " 不存在（assets 里没有这个文件）");
    }
  }
});

check("escapeHTML 的调用零残留（WXML {{}} 自带转义，§14.4）", () => {
  // ⚠️ **L1 层豁免**：`prototype/core.js` 是**零改动的逐字节副本**，
  //   它**定义** escapeHTML（§14.5.1 成员清单里的一项）→ 不能删、也不该改。
  //   判据只查**页面层**（小程序端不得调用它 —— WXML 插值自带转义）。
  for (const f of MINI_SRC){
    if (!/\.js$/.test(f)) continue;
    if (f === "miniprogram/utils/core.js") continue;         // L1 零改动副本
    const c = stripComments(read(f));
    const m = c.match(/escapeHTML\s*\(/);
    assert(!m, f + " 仍在调用 escapeHTML（WXML 插值自带转义，v1.0 直接删掉）");
  }
});

check("wx.reportAnalytics 零残留；埋点走 wx.reportEvent，**布尔转字符型**，28 事件口径不变", () => {
  for (const f of MINI_SRC){
    const c = stripComments(read(f));
    assert(c.indexOf("wx.reportAnalytics") < 0, f + " 出现 wx.reportAnalytics（官方已停止维护）");
  }
  const tr = stripComments(read("miniprogram/utils/track.js"));
  assert(/wx\.reportEvent/.test(tr), "埋点层没有用 wx.reportEvent");
  assert(/typeof v === "boolean"/.test(tr), "埋点没有把布尔转成字符型（后台属性类型只有字符/整数）");
  const prd = read("docs/PRD.md");
  const sec = prd.slice(prd.indexOf("## 12. 埋点与数据指标"), prd.indexOf("### 12.1"));
  const prdEvents = new Set();
  for (const m of sec.matchAll(/^\|\s*`([a-z_]+)`\s*\|/gm)) prdEvents.add(m[1]);
  assert(prdEvents.size === 50, "PRD §12 解析到 " + prdEvents.size + " 个事件（应 50 个 · r62 记账 13 + 待办 6 新增）");
  const mini = require(path.join(MINI, "utils", "track.js"));
  const miniEvents = new Set(mini.EVENT_IDS);
  assert(miniEvents.size === 50, "小程序端埋点有 " + miniEvents.size + " 个事件（应 50 个 · r62 记账 13 + 待办 6 新增）");
  for (const e of prdEvents) assert(miniEvents.has(e), "小程序端缺埋点事件：" + e);
  for (const e of miniEvents) assert(prdEvents.has(e), "小程序端多了 PRD 没登记的埋点事件：" + e);
});

check("迁移清单逐行对账：§14.4 每一行「原型用法 → 迁移做法」在小程序端都有落点", () => {
  const prd = read("docs/PRD.md");
  const i0 = prd.indexOf("### 14.4 ");
  const i1 = prd.indexOf("### 14.5 ");
  assert(i0 >= 0 && i1 > i0, "PRD 里未找到 §14.4");
  const sec = prd.slice(i0, i1);
  const rows = [];
  for (const line of sec.split("\n")){
    if (!line.trim().startsWith("|")) continue;
    const cells = line.split("|").slice(1, -1).map(function(s){ return s.trim(); });
    if (cells.length < 3) continue;
    if (cells[0].indexOf("原型用法") >= 0) continue;
    if (/^-+$/.test(cells[0])) continue;
    rows.push(cells);
  }
  assert(rows.length >= 20, "§14.4 表格解析到 " + rows.length + " 行（应 ≥20 行）");

  // 每行 → 小程序端的**机器可查落点**（关键词 → 必须在 miniprogram/ 里出现）
  // ⚠️ **L1 零改动副本（core.js）豁免反向判据** —— 它**定义** escapeHTML（§14.5.1 成员），
  //   那不是「残留的 H5 写法」，是 L1 的公开 API；反向判据只查**页面层**。
  const allMini = MINI_SRC.filter(function(f){ return f !== "miniprogram/utils/core.js"; })
    .map(function(f){ return stripComments(read(f)); }).join("\n");
  const LANDING = [
    ["内联 <svg> 图标", "<canvas", /<canvas[^>]*type="2d"/],
    ["CSS 自定义属性", ":root", null],                       // 反向：page{} 里有 27 个 token
    [":nth-child(n)", ":nth-child", null],                   // 反向：零残留
    ["escapeHTML", "escapeHTML", null],                       // 反向：零调用（L1 的**定义**豁免）
    ["wx.reportAnalytics", "wx.reportAnalytics", null],       // 反向：零残留
    ["localStorage.setItem", "localStorage", null],           // 反向：零残留
    ["localStorage.getItem", "localStorage", null],           // 反向
    ["crypto.getRandomValues", "crypto.getRandomValues", null], // 反向
    ["document.addEventListener", "document.", null],          // 反向
    ["setInterval", "setInterval", null],                      // 反向
    ["innerHTML", "innerHTML", null],                         // 反向
    ["window.__APP__", "window.", null],                       // 反向
    ["speechSynthesis", "speechSynthesis", null],             // 反向
    ["navigator.", "navigator.", null],                        // 反向
    ["Blob", "Blob", null],                                   // 反向
    ["createObjectURL", "createObjectURL", null],             // 反向
    ["new Date().toLocaleString", "toLocaleString", null],    // 反向
    ["<input type=\"number\" min max step>", "min=", null],    // 反向：不得靠属性做范围校验
    [":hover", ":hover", null],                               // 反向
    ["position: sticky", "position: sticky", null],           // 反向
    ["backdrop-filter", "backdrop-filter", null],             // 反向
    ["aspect-ratio", "aspect-ratio", null],                   // 反向
    ["gap:", "gap:", null],                                   // 反向：flex gap 支持度不明 → 改 margin
    ["grid", "display: grid", null],                          // 反向
    ["overflow: auto", "overflow: auto", null],               // 反向：不要造滚动层
    ["<scroll-view scroll-x>", "scroll-view", /<scroll-view/], // 正向
    ["wx.setStorage", "wx.setStorage", /wx\.setStorage/],     // 正向
    ["wx.setStorageSync", "wx.setStorageSync", /wx\.setStorageSync/], // 正向
    ["wx.getRecorderManager", "wx.getRecorderManager", /wx\.getRecorderManager/], // 正向
    ["wx.authorize", "wx.authorize", /wx\.authorize/],         // 正向
    ["wx.reportEvent", "wx.reportEvent", /wx\.reportEvent/],   // 正向
    ["Math.random()", "Math.random", /Math\.random/],          // 正向（无 Web Crypto）
    ["require('node_modules", "node_modules", null]            // 反向：不得直接 require node_modules
  ];
  for (const [label, token, mustMatch] of LANDING){
    if (mustMatch === null){
      // 反向判据：miniprogram/ 里不得出现这个 H5 专属写法
      const hit = allMini.indexOf(token);
      assert(hit < 0, "miniprogram/ 仍残留 H5 专属写法「" + token + "」（§14.4 的「" + label + "」行）");
    } else {
      assert(mustMatch.test(allMini), "miniprogram/ 缺「" + label + "」的落点（未匹配 " + mustMatch + "）");
    }
  }
});

/* ============================================================ A5 禁止项守卫 */

console.log("\n【A5 禁止项守卫】");

check("miniprogram/ 零 H5 专属 API（localStorage / document. / window. / innerHTML / Blob / createObjectURL / crypto.getRandomValues / navigator.）", () => {
  const BAD = ["localStorage", "document.", "window.", "innerHTML", "Blob", "createObjectURL",
               "crypto.getRandomValues", "navigator.", "wx.reportAnalytics"];
  for (const f of MINI_SRC){
    const c = stripComments(read(f));
    for (const w of BAD){
      assert(c.indexOf(w) < 0, f + " 出现禁用写法「" + w + "」");
    }
  }
});

check("miniprogram/ 零 apiKey / sk- 字面量（DoD 77 扫描口径）", () => {
  for (const f of MINI_SRC){
    const c = stripComments(read(f));
    assert(c.indexOf("apiKey") < 0, f + " 出现 apiKey 标识（密钥绝不能进前端包，§14.6）");
    assert(!/sk-[A-Za-z0-9_\-]{10,}/.test(c), f + " 出现疑似密钥字面量（sk-…）");
  }
});

check("核心业务数据**零出网**；识别通道是**唯一**例外，且只允许出现在 `utils/ai.js`（DoD 97 / §14.6）", () => {
  // ⚠️ **r27 口径变了**：零云函数后，识别请求由**设备直连 MiniMax**（§14.6）→
  //   `wx.request` / `wx.uploadFile` 合法，但**只允许**出现在 `utils/ai.js` 这**一个**模块里；
  //   其余任何文件出现网络调用 = 业务数据出网 = 违反「核心功能离线可用」（A5）。
  for (const f of MINI_SRC){
    if (!/\.js$/.test(f)) continue;
    if (f === "miniprogram/utils/ai.js") continue;
    const c = stripComments(read(f));
    assert(!/wx\.request\s*\(/.test(c),
      f + " 出现 wx.request（核心功能必须离线可用；识别通道只允许在 utils/ai.js）");
    assert(!/wx\.uploadFile\s*\(/.test(c),
      f + " 出现 wx.uploadFile（识别通道只允许在 utils/ai.js）");
    assert(!/wx\.connectSocket\s*\(/.test(c), f + " 出现 wx.connectSocket（本项目零 WebSocket）");
  }
  // 识别模块里的端点必须写死成 MiniMax 官方域名（**不给用户自己填 URL**）
  const ai = stripComments(read("miniprogram/utils/ai.js"));
  const urls = ai.match(/https?:\/\/[^"'\s)]+/g) || [];
  assert(urls.length > 0, "utils/ai.js 里没有端点 URL");
  for (const u of urls){
    assert(u.indexOf("https://api.minimaxi.com/") === 0,
      "识别端点必须是 MiniMax 官方域名（实得 " + u + "）—— 端点写死，不给用户改入口");
  }
});

check("用户可见文案全走 i18n 字典（页面层零中文字面量），且**不出现「台账」**", () => {
  const pageFiles = MINI_SRC.filter(function(f){
    if (f.indexOf("miniprogram/i18n/") === 0) return false;     // 字典本体豁免
    if (f.indexOf("miniprogram/utils/core.js") === 0) return false; // L1 零改动副本豁免（中文在 L1 层）
    if (f.indexOf("miniprogram/tests/") === 0) return false;
    // ⚠️ **r27 精确豁免**：`miniprogram/utils/ai.js` 里**唯一**那条中文是 `OCR_PROMPT`
    //   （**发给模型的机器指令**，不是用户可见文案）→ 由下面那条**配套断言**单独守。
    if (f === "miniprogram/utils/ai.js") return false;
    // ⚠️ **r59 精确豁免**：`miniprogram/utils/weight-ai.js` 里唯一那几条中文是**瘦了么的抽取提示词**
    //   （**发给模型的机器指令**，不是用户可见文案）→ 由下面那条**配套断言**单独守。
    //   ⚠️ **豁免必须精确到内容**：任何**别的**中文（= 用户可见文案漏进实现层）照样判红。
    if (f === "miniprogram/utils/weight-ai.js") return false;
    // ⚠️ **r62 精确豁免**：`utils/ledger-ai.js` 与 `utils/todo-ai.js` 里唯一那几条中文是
    //   **记账 / 待办的抽取提示词**（**发给模型的机器指令**，不是用户可见文案）
    //   → 由下面那两条**配套断言**单独守（豁免必须精确到内容）。
    if (f === "miniprogram/utils/ledger-ai.js") return false;
    if (f === "miniprogram/utils/todo-ai.js") return false;
    // ⚠️ **平台清单豁免**（`app.json` 与各页 `.json`）：静态 JSON **调不了函数** →
    //   里面的 `navigationBarTitleText` / tabBar `text` 只能是硬编码**默认值**，
    //   运行时由页面用 i18n 覆盖（**由下一条断言守着**：每个页面都必须设 i18n 标题）。
    if (/\.json$/.test(f)) return false;
    return true;
  });
  const CJK = /[一-龥]/;
  for (const f of pageFiles){
    const c = stripComments(read(f));
    const lines = c.split("\n");
    for (const line of lines){
      // ⚠️ **`console.*` 的参数不是用户可见文案** —— 它进的是开发者控制台，
      //   拿它去 i18n 化没有意义、还会把真正的用户文案检查淹没在噪音里。
      if (/console\.\w+\s*\(/.test(line)) continue;
      for (const m of line.matchAll(/"([^"\\]*)"/g)){
        if (CJK.test(m[1])){
          throw new Error(f + " 的字符串字面量里出现中文「" + m[1].slice(0, 30) + "」→ 用户可见文案必须走 i18n 字典");
        }
      }
      for (const m of line.matchAll(/'([^'\\]*)'/g)){
        if (CJK.test(m[1])){
          throw new Error(f + " 的字符串字面量里出现中文「" + m[1].slice(0, 30) + "」→ 用户可见文案必须走 i18n 字典");
        }
      }
    }
  }
  // ⚠️ **r27 精确豁免的配套断言**：`utils/ai.js` 里**只允许两条**中文 ——
  //   `OCR_PROMPT`（发给模型的机器指令，用户永远看不到它）与
  //   `EXTRACT_PROMPT`（**r36 新增**：语义抽取的机器指令，同理用户看不到）。
  //   任何**别的**中文（= 用户可见文案漏进实现层）照样判红 → 豁免没有把门开大。
  // ⚠️ **豁免必须「精确到内容」**，不能只数条数（否则塞进第 3 条用户可见文案也照样绿）。
  const aiSrc = stripComments(read("miniprogram/utils/ai.js"));
  const aiCjk = [];
  for (const m of aiSrc.matchAll(/"([^"\\]*)"/g)){ if (CJK.test(m[1])) aiCjk.push(m[1]); }
  for (const m of aiSrc.matchAll(/'([^'\\]*)'/g)){ if (CJK.test(m[1])) aiCjk.push(m[1]); }
  // ⚠️ **机器指令是「一段提示词」**，源码里由多个字符串字面量拼成 → 按「拼接后是否只含那两段」判
  const aiJoined = aiCjk.join("");
  assert(aiCjk.length > 0 && /只输出图片里印刷的文字/.test(aiJoined) && /你从一段中文口语里抽取保质期信息/.test(aiJoined),
    "utils/ai.js 的中文必须**只有**那两条机器指令（OCR_PROMPT / EXTRACT_PROMPT），实得 " + aiCjk.length + " 条：" + aiCjk.join(" | "));
  assert(!/识别|失败|请手填|没听清/.test(aiJoined),
    "utils/ai.js 里出现了**用户可见文案**（如「请手填」「没听清」）→ 必须走 i18n 字典，不得埋在实现层");
  // ⚠️ **r59 配套断言**：瘦了么的抽取提示词同样豁免，但**豁免必须精确到内容**。
  //   → 只允许那**一段**抽取提示词里的中文；任何别的中文照样判红。
  {
    const waiSrc = stripComments(read("miniprogram/utils/weight-ai.js"));
    const waiCjk = [];
    for (const m of waiSrc.matchAll(/"([^"\\]*)"/g)){ if (CJK.test(m[1])) waiCjk.push(m[1]); }
    for (const m of waiSrc.matchAll(/'([^'\\]*)'/g)){ if (CJK.test(m[1])) waiCjk.push(m[1]); }
    const waiJoined = waiCjk.join("");
    assert(waiCjk.length > 0 && /你从一段中文口语里抽取体重记录信息/.test(waiJoined),
      "utils/weight-ai.js 的中文必须**只有**瘦了么那段抽取提示词（机器指令），实得 " + waiCjk.length + " 条：" + waiCjk.join(" | "));
    assert(!/请手填|没听清|保存失败|语音识别还没上线/.test(waiJoined),
      "utils/weight-ai.js 里出现了**用户可见文案** → 必须走 i18n 字典，不得埋在实现层");
  }
  // ⚠️ **r62 配套断言**：记账 / 待办的抽取提示词同样豁免，但**豁免必须精确到内容**。
  //   → 只允许那**几段**抽取提示词里的中文；任何别的中文照样判红。
  {
    const laiSrc = stripComments(read("miniprogram/utils/ledger-ai.js"));
    const laiCjk = [];
    for (const m of laiSrc.matchAll(/"([^"\\]*)"/g)){ if (CJK.test(m[1])) laiCjk.push(m[1]); }
    for (const m of laiSrc.matchAll(/'([^'\\]*)'/g)){ if (CJK.test(m[1])) laiCjk.push(m[1]); }
    const laiJoined = laiCjk.join("");
    assert(laiCjk.length > 0 && /你从一段中文口语里抽取记账信息/.test(laiJoined) && /你从一张账单图片里抽取记账信息/.test(laiJoined),
      "utils/ledger-ai.js 的中文必须**只有**记账那两段抽取提示词（机器指令），实得 " + laiCjk.length + " 条：" + laiCjk.join(" | "));
    assert(!/请手填|没听清|保存失败|请重试|请输入|未识别/.test(laiJoined),
      "utils/ledger-ai.js 里出现了**用户可见文案** → 必须走 i18n 字典，不得埋在实现层");
  }
  {
    const taiSrc = stripComments(read("miniprogram/utils/todo-ai.js"));
    const taiCjk = [];
    for (const m of taiSrc.matchAll(/"([^"\\]*)"/g)){ if (CJK.test(m[1])) taiCjk.push(m[1]); }
    for (const m of taiSrc.matchAll(/'([^'\\]*)'/g)){ if (CJK.test(m[1])) taiCjk.push(m[1]); }
    const taiJoined = taiCjk.join("");
    assert(taiCjk.length > 0 && /你从一段中文口语里抽取待办信息/.test(taiJoined),
      "utils/todo-ai.js 的中文必须**只有**待办那段抽取提示词（机器指令），实得 " + taiCjk.length + " 条：" + taiCjk.join(" | "));
    assert(!/请手填|没听清|保存失败|请重试|请输入|未识别/.test(taiJoined),
      "utils/todo-ai.js 里出现了**用户可见文案** → 必须走 i18n 字典，不得埋在实现层");
  }
  // WXML 的文本节点也要查（排除注释与属性值里的中文注释）
  for (const f of MINI_SRC.filter(function(x){ return /\.wxml$/.test(x); })){
    const c = read(f).replace(/<!--[\s\S]*?-->/g, "");
    const text = c.replace(/<[^>]*>/g, "");     // 去掉标签 → 剩下的就是可见文本
    const hit = text.match(/[一-龥]+/g);
    assert(!hit, f + " 的可见文本里出现中文「" + (hit ? hit.join(",") : "") + "」→ 必须走 i18n 字典");
  }
  // 字典里不得出现「台账」
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  for (const k of i18n.KEYS){
    assert(String(i18n.FLAT[k]).indexOf("台账") < 0, "i18n 文案「" + k + "」出现内部术语「台账」（DoD 95）");
  }
});

check("app.json 的文案只是**默认值**，运行时由 i18n 覆盖（每个页面都要设导航标题）", () => {
  // ⚠️ **app.json 是静态 JSON，调不了函数** → 它的 `navigationBarTitleText` / tabBar `text`
  //   只能写死。那是**默认值**；真实标题由页面在运行时用 i18n 覆盖。
  //   → 判据：**每个页面都必须有一次 i18n 来源的导航标题设置**，否则用户看到的是 app.json 的硬编码。
  const PAGES = [
    ["tools", "tools.title"], ["home", "home.title"], ["add", "add.title"],
    ["detail", "detail.title"], ["settings", "settings.title"],
    ["category", "category.title"], ["alert", "alert.title"]
  ];
  for (const [p, key] of PAGES){
    const src = stripComments(read("miniprogram/pages/" + p + "/index.js"));
    assert(/setNavTitle\s*\(\s*"([^"]+)"/.test(src) || /setNavigationBarTitle\s*\(/.test(src),
           "页面 " + p + " 没有设置导航标题 → 用户看到的是 app.json 里硬编码的文案（未走 i18n）");
    if (/setNavTitle\s*\(\s*"([^"]+)"/.test(src)){
      const used = /setNavTitle\s*\(\s*"([^"]+)"/.exec(src)[1];
      assert(used === key || used === "add.titleEdit",
             "页面 " + p + " 的导航标题键是 " + used + "，应为 " + key);
    }
  }
  // 自定义 TabBar 的两个标签也必须来自 i18n（app.json 的 tabBar.text 只是默认值）
  const tab = stripComments(read("miniprogram/custom-tab-bar/index.js"));
  assert(/i18n\.ns\("tab"\)/.test(tab), "自定义 TabBar 的标签没有走 i18n");
});

check("i18n 字典覆盖：页面里引用的每个文案键都必须在字典里存在", () => {
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const keys = new Set(i18n.KEYS);
  // ⚠️ **r33：字典里允许「对象型键」**（如 `add.aiErrTitle` = 一组按失败原因取值的文案）——
  //   `KEYS` / `FLAT` 只收录**叶子字符串** → 对象键不在里面，但它**确实存在于字典**。
  //   → 判据要同时认「叶子键」与「对象键」，否则这种新形态的文案一律**假红**。
  const objKeys = new Set();
  (function walk(ns, prefix){
    for (const k in ns){
      if (!Object.prototype.hasOwnProperty.call(ns, k)) continue;
      const key = prefix ? prefix + "." + k : k;
      if (ns[k] && typeof ns[k] === "object"){ objKeys.add(key); walk(ns[k], key); }
    }
  })(i18n.DICT, "");
  // ⚠️ **r62 · 记账与待办的命名空间也在这份手写清单里**：
  //   不加 → 页面层写 `{{L.cat.food}}`（记账）与 `{{L.list.banner}}`（待办）
  //   → 这些键**在字典里真实存在**，但因为前缀没进 NS 清单 → 判红 = **假红**。
  const NS = ["home", "add", "settings", "category", "alert", "detail", "tools", "tab", "common", "unit", "builtin", "kit", "weight", "ledger", "todo"];
  // ⚠️ **真实命名空间清单取自 DICT 顶层键**（而不是上面那份手写 NS）：
  //   字典里还有 `toast` 等命名空间，手写清单会漏 → 判据必须按**实际字典**来认键。
  const NS_ALL = Object.keys(i18n.DICT);
  const files = MINI_SRC.filter(function(f){ return /\.(wxml|js)$/.test(f); });
  for (const f of files){
    const c = read(f);
    for (const m of c.matchAll(/\bL\.([A-Za-z0-9_]+)/g)){
      const hit = NS.some(function(ns){
        return keys.has(ns + "." + m[1]) || objKeys.has(ns + "." + m[1]);
      });
      assert(hit, f + " 引用了字典里不存在的文案键 L." + m[1]);
    }
    for (const m of c.matchAll(/i18n\.t\(\s*"([^"]+)"/g)){
      assert(keys.has(m[1]), f + " 引用了字典里不存在的文案键 " + m[1]);
    }
    for (const m of c.matchAll(/i18n\.fmt\(\s*(?:i18n\.t\("([^"]+)"\)|([A-Za-z_$][\w$.]*))/g)){
      const k = m[1] || m[2];
      // ⚠️ **只有「前缀是真命名空间」时才算字典键**（2026-10-23 · 批次⑲ 实测踩到）：
      //   `i18n.fmt(u.subExpired, …)` 里的 `u` 是**局部变量**（`const u = L || i18n.ns("unit")`），
      //   不是命名空间 → 旧口径（只看「小写 + 带点」）把它当成字典键 `u.subExpired` → **假红**。
      //   → 判据改成「**前缀 ∈ 真实命名空间清单**（取自 DICT 的顶层键）」才认它是字典键；
      //     局部变量上的键改由下面那条「**按作用域绑定命名空间**」的断言负责（那边的绑定已加严）。
      const ns0 = k ? k.split(".")[0] : "";
      if (k && NS_ALL.indexOf(ns0) >= 0) assert(keys.has(k), f + " 引用了字典里不存在的文案键 " + k);
    }
  }
});

check("i18n 键完整性（**按作用域**绑定命名空间：L 到底指哪个 ns 要判出来）", () => {
  // ⚠️ **为什么不能只判「键在某个命名空间里存在」**（2026-10-22 · L2 实测抓到的真 bug）：
  //   那条并查口径放走过真 bug —— `L.all`（home 命名空间）因为 `common.all` 也存在而「通过」，
  //   于是首页的「全部」分类 chip **渲染成空白**，`setData` 还收到了 **undefined** →
  //   框架报「Setting data field "filterText" to undefined is invalid」并**抛 MiniProgramError**
  //   → **整条 Promise 链断掉** → 保存物品后**首页渲染崩掉、toast 不弹**（用户以为没保存成功）。
  //   → 这里必须**先算出 L 绑的是哪个命名空间**，再查**那个**命名空间里有没有这个键。
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const bad = [];
  for (const f of MINI_SRC.filter(function(x){ return /\.js$/.test(x); })){
    if (f.indexOf("miniprogram/i18n/") === 0) continue;      // 字典本体
    if (f.indexOf("miniprogram/utils/core.js") === 0) continue; // L1 零改动副本
    const src = stripComments(read(f));   // ⚠️ 剥注释：注释里写的 `L.xxx` 不是真调用
    // ⚠️ **必须用 `Object.create(null)`** —— 普通对象会从 `Object.prototype` **继承**属性：
    //   `bind["hasOwnProperty"]` 会返回**函数**（不是 undefined）→ 判据把
    //   `Object.prototype.hasOwnProperty.call(...)` 里的 `hasOwnProperty.call` 当成
    //   「用了字典键 call」→ **假红**。这是判据自身的坑，不是实现的问题。
    let bind = Object.create(null);                 // 变量 → 命名空间（**当前作用域**）
    // ⚠️ **r51 修正**：`const DEF = A || B` 是**错的** —— `A` 是正则字面量（恒真）→
    //   `DEF` 只会等于 `A`，**第二条（Page/Component 方法，2 空格缩进）整条是死代码** →
    //   方法开头**不会重置作用域** → 上一方法里绑的命名空间会**漏到**下一个方法。
    //   （r51 实测：页面在方法内把 `L` 重新绑成「非命名空间的对象」→ 被误判成 `ns(kit).xxx` 缺键。）
    //   → 改成**一个正则字面量、两条分支都生效**。
    //   ⚠️ 改前实测过影响面：全仓**零新增**红项（只有修好后才暴露的那一处）。
    const DEF = /^\s*(?:function\s+[A-Za-z_$][\w$]*\s*\(|async\s+function\s+[A-Za-z_$][\w$]*\s*\()|^\s{2}[A-Za-z_$][\w$]*\s*\([^)]*\)\s*\{/;
    // ⚠️ **绑定式样必须能吃下 `const u = L || i18n.ns("unit")`**（2026-10-23 · 批次⑲ 实测）：
    //   `utils/format.js` 里的模板键（`u.subExpired` 等）是**可注入命名空间**的局部变量 →
    //   旧正则只认 `= i18n.ns(...)` → `u` **绑不上** → 这些键**谁都不管**（活的假绿）。
    //   → 正则放宽成「可带 `X || ` 前缀」，让 `u` 真的绑到 `unit`。
    const bindRe = /(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(?:[A-Za-z_$][\w$]*\s*\|\|\s*)?i18n\.ns\(\s*["']([^"']+)["']\s*\)/g;
    const useRe = /\b([A-Za-z_$][\w$]*)\.([A-Za-z_$][\w$]*)/g;
    for (const line of src.split("\n")){
      // —— 作用域边界：函数 / 方法开头 → 绑定清零 ——
      if (DEF.test(line)) bind = Object.create(null);
      let m;
      bindRe.lastIndex = 0;
      while ((m = bindRe.exec(line))) bind[m[1]] = m[2];
      useRe.lastIndex = 0;
      while ((m = useRe.exec(line))){
        const ns = bind[m[1]];
        if (!ns) continue;                    // 本作用域没绑定 → 判不了（宁弱不误报）
        const dict = i18n.ns(ns);
        if (!dict){ bad.push(f + " → 命名空间 " + ns + " 不存在"); continue; }
        if (!(m[2] in dict)) bad.push(f + " → ns(" + ns + ")." + m[2] + "（字典里没有这个键）");
      }
    }
  }
  assert(bad.length === 0, "i18n 键缺失（键存在但不在它所属的命名空间里）：\n      - " + bad.join("\n      - "));
});

check("PRD §6.4 校验表的「失败提示」↔ i18n 字典**逐字一致**（规格↔实现防漂移）", () => {
  // ⚠️ **PRD §6.4 明写「§6.4（本表）/ §6.5 / 原型实现三处必须逐字一致，不得各写一套」**。
  //   实测小程序端的字典有 7 处漂移（名称长度说「20 个字」而规则是 30 字、
  //   生产/开封日期共用一条文案、整数提示两套说法、分类重名文案两套说法……）。
  //   → 这条断言把 **PRD 表里的每条失败提示**和**字典里的值**钉在一起。
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const prd = read("docs/PRD.md");
  const sec = prd.slice(prd.indexOf("### 6.4 校验规则汇总"));
  const end = sec.indexOf("\n### ", 10);
  const body = end > 0 ? sec.slice(0, end) : sec;
  // 行 → 命名空间（分类名那行走 category 命名空间，其余走 add）
  const NS_OF = { "分类名称": "category" };
  let checked = 0;
  for (const line of body.split("\n")){
    if (!/^\|/.test(line)) continue;
    const cells = line.split("|").slice(1, -1).map(s => s.trim());
    if (cells.length < 3) continue;
    const field = cells[0].replace(/\*\*/g, "");
    if (field === "字段" || /^-+$/.test(field)) continue;
    const ns = NS_OF[field] || "add";
    const dict = i18n.ns(ns) || {};
    const values = Object.keys(dict).map(k => String(dict[k]));
    for (const raw of cells[2].split(" / ")){
      if (/v1\.1/.test(raw)) continue;                       // v1.1 才可达 → v1.0 不要求
      let t = raw.replace(/\*\*/g, "").replace(/（[^）]*）/g, "").trim();
      if (!t || t === "—") continue;
      assert(values.indexOf(t) >= 0,
        "PRD §6.4「" + field + "」的失败提示「" + t + "」在 i18n 的 " + ns + " 命名空间里**没有逐字对应**" +
        "（字典里的是：" + values.filter(v => v.indexOf(t.slice(0, 4)) >= 0).join(" / ") + "）→ 三处必须逐字一致");
      checked++;
    }
  }
  assert(checked >= 12, "PRD §6.4 只解析出 " + checked + " 条失败提示（应 ≥12）→ 解析器可能失效");
});

check("页面 setData 的字段不得是 undefined（`this.X` 必须先有赋值）", () => {
  // ⚠️ **实测踩坑（L2 抓到的真 bug）**：首页 `render()` 里 `setData({ showHandled: this.showHandled })`，
  //   而 `this.showHandled` **从没在 onLoad 里初始化** → 值是 `undefined` →
  //   框架报「Setting data field "showHandled" to undefined is invalid」并**抛 MiniProgramError**
  //   → **整条 Promise 链断掉** → 用户点了保存却**看不到任何提示**（界面像死了）。
  //   ⚠️ **这不是「undefined 不显示」的小事** —— 它会把「保存成功」的 toast 一起吞掉。
  for (const f of MINI_SRC.filter(function(x){ return /pages\/[^/]+\/index\.js$/.test(x); })){
    const src = stripComments(read(f));   // ⚠️ 必须剥注释：注释里写着 `setData({ showHandled: this.showHandled })` 会被当成真代码
    // setData 的**实参**里出现的 this.X
    for (const m of src.matchAll(/setData\(\s*\{([\s\S]{0,1200}?)\}\s*\)/g)){
      for (const t of m[1].matchAll(/this\.([A-Za-z_$][\w$]*)\b(\s*\()?/g)){
        const name = t[1];
        if (name === "data" || name === "setData") continue;
        if (t[2]) continue;      // ⚠️ `this.xxx(` 是**方法调用**，不是字段 → 跳过
        // ⚠️ **必须「先赋值、后使用」** —— 只查「文件里有没有赋过值」会漏：
        //   `this.showHandled` 在 onToggleHandled 里也赋过值（但那是在 render **之后**），
        //   而真正的 bug 是 **onLoad 里没初始化** → 首次 render 时值还是 undefined。
        //   → 判据：赋值语句的**文本位置必须早于**这次 setData。
        const assigned = /this\.([A-Za-z_$][\w$]*)\s*=(?!=)/g;
        let a, ok = false;
        while ((a = assigned.exec(src))){
          if (a[1] === name && a.index < m.index){ ok = true; break; }
        }
        assert(ok,
          f + " 的 setData 里有 this." + name + "，但**在它之前**从没给 this." + name + " 赋过值" +
          "（后面临近的赋值不算 —— 首次渲染时它仍是 undefined）→ 框架抛 MiniProgramError → **保存后的 toast 会被吞掉**");
      }
    }
  }
});

check("页面用到的模块别名必须在本文件里 **require 过**（漏 require → 该页整页渲染不出来）", () => {
  // ⚠️ **实测踩坑（L2 抓到的真 bug）**：设置页与分类管理页在 `onShow` 里调 `fmt.setNavTitle()`，
  //   却**从没 require 过 `utils/format.js`** → 运行时报 `fmt is not defined`
  //   → **onShow 抛异常 → 整页渲染不出来**（设置页 / 分类管理页直接是白的）。
  //   ⚠️ 这类 bug **不报错、不崩溃、开发者工具也不弹红框**（只有真机/自动化里才炸），
  //   而它让**两个页面完全不可用** —— 属于「静态看不出来、跑一下才知道」的那一类。
  //
  // ⚠️ **别名表不能写死** —— 约定是 `fmt`=format.js、`cal`=calendar.js，但那是约定不是硬规则。
  //   → 做法：先扫**全部**小程序源码，收集出现过的 `const X = require(...)` 别名集合，
  //     再回头查每个文件「用了别名却没在本文件声明」。
  const pageFiles = MINI_SRC.filter(function(f){
    return /pages\/[^/]+\/index\.js$/.test(f) || /custom-tab-bar\/index\.js$/.test(f) || /(^|\/)app\.js$/.test(f);
  });
  assert(pageFiles.length >= 8, "只解析出 " + pageFiles.length + " 个页面/组件源文件（应 ≥8）→ 判据本身失效");

  // —— 第一遍：全局别名表（所有文件里声明过的 require 别名）——
  const aliases = new Set();
  for (const f of pageFiles){
    const src = stripComments(read(f));
    for (const m of src.matchAll(/const\s+([A-Za-z_$][\w$]*)\s*=\s*require\s*\(/g)) aliases.add(m[1]);
  }
  assert(aliases.size >= 4, "全局只解析出 " + aliases.size + " 个 require 别名 → 判据本身失效");

  // —— 第二遍：逐文件核对「用了别名必须在本文件声明」——
  for (const f of pageFiles){
    const src = stripComments(read(f));
    // ⚠️ **先去掉 require 行** —— 否则 `require("../../utils/format.js")` 里的
    //   `format.js` 会被当成「用了 format 这个别名」→ 假红。
    const body = src.split("\n").filter(function(l){ return !/\brequire\s*\(/.test(l); }).join("\n");
    const declared = new Set();
    for (const m of src.matchAll(/const\s+([A-Za-z_$][\w$]*)\s*=\s*require\s*\(/g)) declared.add(m[1]);
    const used = new Set();
    for (const m of body.matchAll(/(^|[^\w$.])([A-Za-z_$][\w$]*)\s*\.\s*[A-Za-z_$][\w$]*/g)){
      const name = m[2];
      if (aliases.has(name)) used.add(name);
    }
    for (const name of used){
      assert(declared.has(name),
        f + " 里用了「" + name + ".xxx」，但**本文件没有 require 它**" +
        "（漏 require → 运行时报「" + name + " is not defined」→ onShow 抛异常 → **整页渲染不出来**）");
    }
  }
});

check("提醒扫描入口 `scanAll()` 必须**同步**（页面把它当同步对象用）", () => {
  // ⚠️ **实测踩坑（L2 抓到的真 bug）**：`alerts.scanAll()` 曾经把结果包成 **Promise** 返回，
  //   而首页与提醒中心页都**当同步对象**用（`scan.finals.length` / `scan.finals.map(...)`）
  //   → `scan.finals` 是 **undefined** → `.map` / `.length` 直接抛
  //   → **提醒中心页整页渲染不出来**（页面卡在加载态）、首页的扫描提示也抛异常。
  //   ⚠️ 原型 `enterExpiryTool()` 就是**同步**的（`scanAlerts()` → `scanFinals()`）→ 同口径。
  const src = stripComments(read("miniprogram/utils/alerts.js"));
  const body = fnBody(src, "scanAll");
  assert(body, "utils/alerts.js 里找不到 scanAll()");
  assert(!/Promise/.test(body),
    "scanAll() 里出现了 Promise → 它返回的是 Promise，而页面当**同步对象**用" +
    "（scan.finals 是 undefined → .map/.length 直接崩 → 提醒中心页整页渲染不出来）");
  assert(/return\s*\{/.test(body), "scanAll() 必须直接返回对象字面量 {alerts, finals}");
});

check("占位符纪律：字典里的每个 {n} 占位符都必须有对应文案使用它（防拼写漂移）", () => {
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const used = new Set();
  const files = MINI_SRC.filter(function(f){ return /\.(wxml|js)$/.test(f); });
  for (const f of files){
    const c = read(f);
    for (const m of c.matchAll(/i18n\.fmt\(\s*[^,)]+,\s*\{([^}]*)\}/g)){
      for (const k of m[1].matchAll(/([A-Za-z_$][\w$]*)\s*:/g)) used.add(k[1]);
    }
  }
  for (const k of i18n.KEYS){
    const v = String(i18n.FLAT[k]);
    const ph = (v.match(/\{(\w+)\}/g) || []).map(function(s){ return s.slice(1, -1); });
    for (const p of ph){
      assert(used.has(p), "i18n 文案「" + k + "」的占位符 {" + p + "} 没有任何调用点使用它 → 拼写漂移");
    }
  }
});

/* ============================================================ A6 三闸不退步 */

console.log("\n【A6 三闸不退步】");

check("node tools/selfcheck.js ≥213 项全绿", () => {
  // ⚠️ **变异闸循环里会跳过这两条**（外层已经跑过 selfcheck / dod，再跑一遍慢一倍）：
  //   跳过是**显式**的（这里打印原因），**不静默放过**。
  if (process.env.MINICHECK_NO_SUBGATES === "1"){
    console.log("  ℹ️ [A6] MINICHECK_NO_SUBGATES=1 → 跳过「selfcheck 全绿」与「dod 0 阻塞」两条（外层已跑过）");
    return;
  }
  let out = "";
  try{ out = execFileSync(process.execPath, [path.join(ROOT, "tools", "selfcheck.js")],
                           { cwd: ROOT, encoding: "utf8", timeout: 180000 }); }
  catch(e){ throw new Error("selfcheck 未通过：" + ((e.stdout || "") + (e.stderr || "")).split("\n").slice(-6).join(" | ")); }
  const n = (out.match(/^\s+✓ /gm) || []).length;
  assert(n >= 213, "selfcheck 只跑了 " + n + " 项（基线 ≥213）");
  assert(out.indexOf("全部自检通过") >= 0, "selfcheck 没有输出「全部自检通过」");
});

check("node tools/dod_coverage_check.js 0 阻塞", () => {
  if (process.env.MINICHECK_NO_SUBGATES === "1"){
    console.log("  ℹ️ [A6] MINICHECK_NO_SUBGATES=1 → 跳过「dod 0 阻塞」（外层已跑过）");
    return;
  }
  let out = "";
  try{ out = execFileSync(process.execPath, [path.join(ROOT, "tools", "dod_coverage_check.js")],
                           { cwd: ROOT, encoding: "utf8", timeout: 120000 }); }
  catch(e){ throw new Error("dod_coverage_check 未通过：" + ((e.stdout || "") + (e.stderr || "")).split("\n").slice(-6).join(" | ")); }
  assert(out.indexOf("无阻塞问题") >= 0, "dod_coverage_check 有阻塞项");
});

check("DoD 编号升序且连续（PRD §13）", () => {
  const prd = read("docs/PRD.md");
  const sec = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const nos = [];
  for (const line of sec.split("\n")){
    const m = line.match(/^(\d+)\.\s+\S/);
    if (m) nos.push(Number(m[1]));
  }
  assert(nos.length > 0, "§13 解析不到 DoD 编号");
  for (let i = 1; i < nos.length; i++){
    assert(nos[i] > nos[i - 1], "DoD 编号必须升序：" + nos[i - 1] + " 之后是 " + nos[i]);
  }
  for (let i = 0; i < nos.length; i++){
    assert(nos[i] === i + 1, "DoD 编号必须连续（1.." + nos.length + "），第 " + (i + 1) + " 条是 " + nos[i]);
  }
});

check("三闸数字只增不减（变异 ≥165 / DoD ≥95）", () => {
  const cur = read("docs/现状梳理.md");
  const row = function(label){
    const m = cur.match(new RegExp("\\| " + label + " \\| (\\d+) \\|"));
    assert(m, "交接文档里找不到「" + label + "」这一行");
    return Number(m[1]);
  };
  assert(row("变异条数") >= 165, "变异条数 " + row("变异条数") + " < 165（只增不减）");
  assert(row("DoD 条数") >= 95, "DoD 条数 " + row("DoD 条数") + " < 95（只增不减）");
  // 变异条数与实际清单一致
  const mut = read("tools/mutation-check.js");
  const n = new Set();
  for (const m of mut.matchAll(/id:\s*"(M\d+)"/g)) n.add(m[1]);
  assert(n.size === row("变异条数"), "变异清单实有 " + n.size + " 条，交接文档写 " + row("变异条数") + " 条");
  // 小程序侧指标必须**已回填**（交接文档不漂：新指标要同批回填）
  assert(row("小程序源码文件数") > 0, "交接文档没回填小程序侧的实测指标（新增指标要同批回填）");
});

/* ============================================================ A3/A4 补缺（r26）
 *
 * ⚠️ **为什么补这两条**：PRD 里**明文**写了两个此前**没有任何断言守住**的要求 ——
 *   ① §11 稳定性行：「写盘失败时弹提示「保存失败，请重试」并**停留在当前页、表单不清空、不跳回首页**、
 *      不得出现「已保存」字样」
 *      → r25 的断言只判了「不出现『已保存』」，**没判「不跳页」和「不清空表单」**。
 *   ② §14.4：给分片写了「**分片的可执行判据**：用页面 `onReachBottom` 追加，首屏 **N=20**、每片 **N=20**；
 *      **不要一次性 `setData` 1000 条**（1024kB 是硬上限…）」+ §11「`wx.setData` 单次 ≤ 1024kB」
 *      → r25 的断言只判了「有 CHUNK 常量 / 有 onReachBottom / 有 appendChunk」，
 *         **「单次 ≤1024kB」「不可一次性 setData 1000 条」这两句本身没有任何数字上限在守**。
 *
 * ⚠️ **位置放在最后**：变异闸只报**第一条**失败的断言 →
 *   新断言放最后 → 既有变异的失败点不会被本节抢先 → **归属不串**（见 MEMORY「变异被抓到 ≠ 证伪了目标那条」）。
 * ============================================================ */

/**
 * 取 `if (!ok)` 的**失败分支源码**。
 * ⚠️ **两种写法都要认**：
 *   ① `if (!ok){ … }`    —— 带花括号块
 *   ② `if (!ok) return;` —— 单语句（无花括号）
 * 只认 ① 会漏掉「`if (!ok) wx.navigateBack();`」这种**无花括号却跳页**的写法。
 */
function failBranchSrc(src, from){
  const rest = src.slice(from);
  const i = rest.search(/\S/);
  if (i < 0) return "";
  if (rest[i] === "{"){
    // 花括号块：**跳过字符串字面量**里的括号（否则文案里一个 "{" 就把配对数错开）
    let depth = 0;
    for (let k = i; k < rest.length; k++){
      const c = rest[k];
      if (c === '"' || c === "'" || c === "`"){
        const q = c; k++;
        while (k < rest.length){
          if (rest[k] === "\\"){ k += 2; continue; }
          if (rest[k] === q) break;
          k++;
        }
        continue;
      }
      if (c === "{") depth++;
      else if (c === "}"){ depth--; if (depth === 0) return rest.slice(i, k + 1); }
    }
    return rest.slice(i);
  }
  // 单语句：到第一个分号为止
  const semi = rest.indexOf(";", i);
  return semi < 0 ? rest.slice(i) : rest.slice(i, semi + 1);
}

check("写盘失败分支**不跳页、不清空表单**（PRD §11 稳定性行）", () => {
  const NAV    = /\bwx\.(navigateTo|redirectTo|reLaunch|switchTab|navigateBack)\s*\(/;
  const FIELD  = /"form\.[A-Za-z0-9_]+"\s*:\s*""/;
  const WHOLE  = /setData\(\s*\{[^}]*\bform\s*:/;
  const RESET  = /\b(clearForm|resetForm)\s*\(/;
  const hits = [];
  for (const f of MINI_SRC.filter(function(x){ return /\.js$/.test(x); })){
    const c = stripComments(read(f));
    const re = /if\s*\(\s*!\s*ok\s*\)/g;
    let m;
    while ((m = re.exec(c))){
      const br = failBranchSrc(c, m.index + m[0].length);
      hits.push({ f: f });
      const nav = NAV.exec(br);
      assert(!nav, f + " 的写盘失败分支里出现了页面跳转（" + (nav ? nav[0] : "") +
        "）→ 写盘失败却跳页，用户以为没保存成功就离开了");
      const fd = FIELD.exec(br);
      assert(!fd, f + " 的写盘失败分支里清空了表单字段（" + (fd ? fd[0] : "") +
        "）→ 用户填的内容被抹掉，还得重填一遍");
      assert(!WHOLE.test(br), f + " 的写盘失败分支里整体重置了表单（setData 写 form）");
      assert(!RESET.test(br), f + " 的写盘失败分支里调用了清空表单的函数");
    }
  }
  // ⚠️ **覆盖度（防「判据恒真」）**：一处失败分支都没匹配到 → 上面的断言全是空转 → 活着的假绿。
  //   所以必须同时钉住「匹配到几处」和「分布在哪些页面」—— 页面改了写法，判据必须**显式报红**。
  assert(hits.length >= 8, "只找到 " + hits.length + " 处 `if (!ok)` 失败分支（应 ≥8）→ 判据可能已经恒真（页面换了写法？）");
  for (const dir of ["pages/add", "pages/detail", "pages/settings", "pages/alert"]){
    assert(hits.some(function(h){ return h.f.indexOf(dir) >= 0; }),
      dir + " 里一处写盘失败分支都没匹配到 → 该页面的失败路径没有守卫");
  }
});

check("写盘失败**只弹一条 toast**（PRD DoD 19：失败后不得再弹任何其他提示）", () => {
  // ⚠️ **为什么 H5 侧有、小程序侧此前没有**：原型侧 selfcheck 早就断言
  //   「提示序列逐字等于『保存失败，请重试』」（= 恰好一条），
  //   而小程序侧只判了「有失败提示、无成功提示」→ **多弹一条照样绿**。
  //   → `wx.showToast` 是**单实例**（后一条覆盖前一条），多弹的那条会把
  //     「保存失败，请重试」**顶掉** → 用户看到的是另一句话，看不出保存失败。
  //
  // ⚠️ **这条静态规则只能挡住「失败分支里再弹」**；
  //   「写盘之前先弹了一条 + 写盘又失败」这种**顺序性**重复，静态看不出来
  //   → 由 L2 的 C6 在运行时断言「toast 恰好一条」兜底（两边互补）。
  const hits = [];
  for (const f of MINI_SRC.filter(function(x){ return /\.js$/.test(x); })){
    const c = stripComments(read(f));
    const re = /if\s*\(\s*!\s*ok\s*\)/g;
    let m;
    while ((m = re.exec(c))){
      const br = failBranchSrc(c, m.index + m[0].length);
      hits.push({ f: f });
      const t = /wx\.showToast\s*\(/.exec(br);
      assert(!t, f + " 的写盘失败分支里又弹了一条 toast（" + (t ? t[0] : "") +
        "）→ 存储层已经弹过「保存失败，请重试」→ 多弹的那条会**顶掉**它（PRD DoD 19）");
    }
  }
  assert(hits.length >= 8, "只找到 " + hits.length + " 处 `if (!ok)` 失败分支（应 ≥8）→ 判据可能已经恒真");
});

/**
 * 在 Node 里加载**真实的**首页页面（stub 掉 `wx` / `Page` / `getApp`），
 * 按 1000 件上限（PRD §11「单用户物品上限 1000 件」）实测**每一次 setData 的载荷**。
 *
 * ⚠️ **为什么必须实测而不是静态看代码**：
 *   「单次 ≤1024kB」是一个**字节数**判据，静态看不出来；
 *   而载荷里每条视图的字段是页面内联构造的 → 判据若自己复制一份字段结构，**实现一改就脱钩**。
 *   → 直接驱动**真实页面代码**，量它真实吐出来的载荷。
 */
function measureHomeSetData(nameMax){
  const saved = { wx: global.wx, Page: global.Page, getApp: global.getApp,
                  warn: console.warn, error: console.error };
  const payloads = [];
  let captured = null;
  try{
    // ⚠️ **静音 storage 模块自己的告警**：本 stub 的 `getStorage` 返回空串 →
    //   storage 会走「读取失败」的兜底路径并 console.warn（**预期内**，本测量与存储无关）。
    //   不静音 → 闸门输出与变异闸日志里全是这些噪音（实测刷了十几行）。
    //   ⚠️ **只静音日志，不吞异常**：真异常照样抛 → 断言照样红。
    console.warn = function(){};
    console.error = function(){};
    global.wx = new Proxy({}, { get(t, k){
      if (k === "getStorageSync") return function(){ return ""; };
      if (k === "getStorage") return function(o){ if (o && o.success) o.success({ data: "" }); };
      if (k === "setStorage") return function(o){ if (o && o.success) o.success({}); };
      if (k === "setStorageSync") return function(){};
      if (k === "removeStorageSync") return function(){};
      if (k === "showToast") return function(){};
      if (k === "reportEvent") return function(){};
      if (k === "setNavigationBarTitle") return function(){};
      return function(){};
    }});
    global.Page = function(o){ captured = o; };
    global.getApp = function(){ return { globalData: { ready: Promise.resolve() } }; };

    const pagePath = path.join(MINI, "pages", "home", "index.js");
    delete require.cache[require.resolve(pagePath)];
    require(pagePath);
    assert(captured, "首页页面没有调用 Page()");
    assert(typeof captured.appendChunk === "function", "首页没有 appendChunk() → 没有分片追加");

    const core = require(path.join(MINI, "utils", "core.js"));
    const db = {
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null,
      categories: [{ id: "c_med", name: "药品", def: true, order: 3 }],
      items: []
    };
    const pad = new Array(nameMax + 1).join("x");     // 名称取 PRD 的上限 → 真实最坏情况
    for (let i = 0; i < 1000; i++){
      db.items.push({
        id: "i" + i, name: "物品" + i + pad, cat: "c_med", prod: "2025-03-07",
        shelfVal: 2, shelfUnit: "y", openDate: "", openVal: "", openUnit: "m",
        directExpiry: "", note: "", createdAt: 1792563514377
      });
    }
    core.setDB(db);
    const decorated = db.items.map(core.decorate);

    const page = Object.assign({}, captured);
    page.data = Object.assign({}, captured.data);
    page.setData = function(d){ payloads.push(d); Object.assign(this.data, d); };
    page.allItems = decorated;
    page.chunkAt = 0;
    page.appendChunk(true);
    let guard = 0;
    while (page.data.hasMore && guard++ < 200) page.appendChunk(false);

    let prev = 0, maxBytes = 0, maxAdded = 0;
    for (const p of payloads){
      const bytes = Buffer.byteLength(JSON.stringify(p), "utf8");
      if (bytes > maxBytes) maxBytes = bytes;
      if (p.list && p.list.length){ maxAdded = Math.max(maxAdded, p.list.length - prev); prev = p.list.length; }
    }
    return { calls: payloads.length, maxBytes: maxBytes, maxAdded: maxAdded, total: prev };
  } finally {
    global.wx = saved.wx; global.Page = saved.Page; global.getApp = saved.getApp;
    console.warn = saved.warn; console.error = saved.error;
  }
}

check("分片的**可执行判据**（PRD §14.4：首屏 N=20 / 每片 N=20 / 不可一次性 setData 1000 条 / 单次 ≤1024kB）", () => {
  // —— ① 单条载荷必须**有界**：名称输入长度上限**绑 PRD §6.4**（不是拍脑袋的数字）——
  const prd = read("docs/PRD.md");
  const row = /^\|\s*物品名称\s*\|[^\n]*$/m.exec(prd);
  assert(row, "PRD §6.4 表里找不到「物品名称」这一行");
  const mm = /(\d+)\s*[–\-—~]\s*(\d+)\s*字/.exec(row[0]);
  assert(mm, "PRD 物品名称行里解析不到「N–M 字」的长度上限");
  const nameMax = Number(mm[2]);
  const tag = /<input[^>]*onNameInput[^>]*>/.exec(read("miniprogram/pages/add/index.wxml"));
  assert(tag, "找不到名称输入框（bindinput=\"onNameInput\"）");
  const ml = /maxlength="(\d+)"/.exec(tag[0]);
  assert(ml, "名称输入框没有 maxlength → 单条载荷无界 → 「单次 ≤1024kB」失去依据");
  assert(Number(ml[1]) === nameMax,
    "名称输入框 maxlength=" + ml[1] + "，但 PRD §6.4 写的是 1–" + nameMax + " 字 → 规格 ↔ 实现脱节");

  // —— ② 分片大小绑 PRD §14.4 写死的 N=20 ——
  const cm = /const\s+CHUNK\s*=\s*(\d+)/.exec(read("miniprogram/pages/home/index.js"));
  assert(cm, "首页读不到 CHUNK 常量");
  const CHUNK = Number(cm[1]);
  assert(CHUNK === 20, "首页 CHUNK=" + CHUNK + "，但 PRD §14.4 写死「首屏 N=20、每片 N=20」");

  // —— ③ 实测 1000 件（PRD §11「单用户物品上限 1000 件」）下每一次 setData 的载荷 ——
  const r = measureHomeSetData(nameMax);
  assert(r.maxAdded <= CHUNK,
    "有一次 setData **新增了 " + r.maxAdded + " 条**（应 ≤ " + CHUNK + "）→ 「不可一次性 setData 1000 条」被破坏");
  assert(r.maxBytes <= 1024 * 1024,
    "有一次 setData 载荷 " + r.maxBytes + " 字节 > 1024kB（PRD §11 硬上限）");
  assert(r.calls >= Math.ceil(1000 / CHUNK),
    "渲染 1000 条只用了 " + r.calls + " 次 setData（应 ≥ " + Math.ceil(1000 / CHUNK) + "）→ 没有真正分片");
  assert(r.total === 1000,
    "最终只渲染了 " + r.total + " 条（应 1000）→ 分片追加会丢数据");
});

/* ============================================================ 不变量守卫（r26 补缺）
 *
 * ⚠️ **为什么补**：用户的 13 条不变量里，有三条在**小程序侧完全没有任何守卫**（H5 侧有）：
 *   ① **热区 ≥ 44×44**（PRD §11 / DoD 39 / §8.2）→ 原型侧 selfcheck 守着 `min-height:44px`，
 *      小程序侧**一条断言都没有** → r26 实测查出**11 处可点元素热区不足 44px**（已修）。
 *   ② **基础库 ≥ 2.32.3**（PRD §11 兼容行）→ `project.config.json` 的 `libVersion` 从没被断言过。
 *   ③ **正文对比度 ≥ 4.5:1**（PRD §8.1）→ 原型侧有 WCAG 实算，小程序侧的 27 个令牌**没被算过**。
 *
 * ⚠️ **热区的口径**：小程序端 **88rpx = 44px**（750rpx = 375px 基准）——
 *   与本仓库既有写法一致（`app.wxss` 的 `.btn-ghost{height:88rpx}`，
 *   `pages/add/index.wxss` 的 `.cd-cell{height:88rpx}`（格高 44×44，§11））。
 * ============================================================ */

/** 小程序端热区下限：88rpx = 44px。 */
const HOTZONE_MIN_RPX = 88;

/**
 * 收集小程序端**可点元素**的 class 名。
 * ⚠️ 「可点」= ① 带 `bindtap` / `catchtap` 的元素 ② 表单控件（`input`/`textarea`/`switch`/`picker`）
 *   —— 表单控件没有 `bindtap`，但**它本身就是热区**（点它聚焦），漏了就等于没测。
 */
function tapClasses(){
  const set = new Set();
  for (const f of MINI_SRC.filter(function(x){ return /\.wxml$/.test(x); })){
    const src = read(f);
    for (const m of src.matchAll(/<[a-z][^>]*>/g)){
      const tag = m[0];
      const tappable = /\b(bindtap|catchtap)\s*=/.test(tag)
        || /<(input|textarea|switch|picker)\b/.test(tag);
      if (!tappable) continue;
      const cm = /\bclass\s*=\s*"([^"]*)"/.exec(tag);
      if (!cm) continue;
      for (const tok of cm[1].split(/\s+/)){
        // ⚠️ **动态 class（`{{...}}`）解析不出静态名** → 只收纯静态 token，
        //   否则会收进 `'on'` / `''}}` 这类碎片 → 判据恒真。
        if (!/^[A-Za-z][\w-]*$/.test(tok)) continue;
        set.add(tok);
      }
    }
  }
  return set;
}

/** 从选择器里抽出**类名**（`.chip` / `.btn-ghost.sm` → ["chip"] / ["btn-ghost","sm"]）。
 *  ⚠️ **不能按「非字母数字」切分** —— 那会把 `.` 也切掉（`.chip` → "chip"，前缀点没了）→ 永远匹配不上。 */
function selectorClasses(sel){
  const out = [];
  for (const m of sel.matchAll(/\.([A-Za-z][\w-]*)/g)) out.push(m[1]);
  return out;
}

/** 选择器里是否**精确**含某个 class（`.chip` 不能被 `.chips` 误命中）。 */
function selectorHasClass(sel, cls){
  return selectorClasses(sel).indexOf(cls) >= 0;
}

check("可点元素热区 ≥ 44×44（=88rpx）：声明了更小高度的可点元素一律判红（PRD DoD 39 + §8.2）", () => {
  const taps = tapClasses();
  assert(taps.size >= 20,
    "只识别出 " + taps.size + " 个可点 class（应 ≥20）→ 判据可能已经恒真（WXML 结构变了？）");
  const bad = new Set();
  for (const f of MINI_SRC.filter(function(x){ return /\.wxss$/.test(x); })){
    const src = stripComments(read(f));
    for (const m of src.matchAll(/([^{}]+)\{([^{}]*)\}/g)){
      const sel = m[1].trim();
      if (!sel) continue;
      const hm = m[2].match(/(?:^|;)\s*(min-)?height\s*:\s*([0-9.]+)rpx/);
      if (!hm) continue;
      const v = Number(hm[2]);
      if (v >= HOTZONE_MIN_RPX) continue;
      for (const cls of selectorClasses(sel)){
        if (taps.has(cls)){
          bad.add(f + " 的 ." + cls + " 声明 " + (hm[1] ? "min-height:" : "height:") + hm[2] + "rpx（= " + (v / 2) + "px）");
        }
      }
    }
  }
  assert(bad.size === 0,
    "以下可点元素的热区小于 44×44（=88rpx，PRD §11 / DoD 39）：\n    - " + [...bad].join("\n    - "));
});

check("PRD DoD 39 / §8.2 点名的可点类，热区必须**声明** ≥88rpx（不能只靠 padding 凑）", () => {
  const REQUIRED = [
    ["chip",           "DoD 39 `.chip` 分类筛选"],
    ["cselect",        "DoD 39 `.cselect` 分类选择"],
    ["date",           "DoD 39 `.datebtn` 日期按钮"],
    ["suggest",        "DoD 39 `.hintlink` 建议链接（录入建议）"],
    ["handled-toggle", "DoD 39 `.hintlink` 建议链接（首页「显示已处理」）"],
    ["seg-item",       "DoD 39 分段控件（录入方式）"],
    ["unit",           "DoD 39 分段控件（单位 / 阈值）"],
    ["ack-btn",        "DoD 39 胶囊按钮（先别提醒 / 恢复提醒）"],
    ["iconbtn",        "DoD 39 图标按钮 / 铃铛"],
    ["cal-nav",        "DoD 39 日历翻页"],
    ["fav-close",      "PRD §5.1 引导条关闭按钮"],
    ["switch-wrap",    "DoD 39 开关（扩展热区）"],
    ["op-btn",         "分类管理页操作按钮"],
    ["num-in",         "数字输入框（原型输入框 ≈46px）"],
    ["btn-primary",    "§8.2 主按钮 56px"],
    ["btn-ghost",      "§8.2 次级按钮 44px"]
  ];
  const files = MINI_SRC.filter(function(x){ return /\.wxss$/.test(x); })
    .map(function(f){ return { f: f, src: stripComments(read(f)) }; });
  const missing = [];
  for (const pair of REQUIRED){
    const cls = pair[0], why = pair[1];
    let ok = false;
    for (const w of files){
      for (const m of w.src.matchAll(/([^{}]+)\{([^{}]*)\}/g)){
        if (!selectorHasClass(m[1], cls)) continue;
        const hm = m[2].match(/(?:^|;)\s*(min-)?height\s*:\s*([0-9.]+)rpx/);
        if (hm && Number(hm[2]) >= HOTZONE_MIN_RPX){ ok = true; break; }
      }
      if (ok) break;
    }
    if (!ok) missing.push("." + cls + "（" + why + "）");
  }
  assert(missing.length === 0,
    "这些可点类没有声明 ≥88rpx 的热区（PRD §8.2：padding 凑到 ≈38px **不构成达标**）：\n    - " +
    missing.join("\n    - "));
});

check("基础库 ≥ 2.32.3（PRD §11 兼容行：隐私能力自 2.32.3 起提供）", () => {
  const cfg = JSON.parse(read("project.config.json"));
  const v = String(cfg.libVersion || "");
  const m = /^(\d+)\.(\d+)\.(\d+)/.exec(v);
  assert(m, "project.config.json 的 libVersion 解析不了（实际：" + v + "）");
  const num = Number(m[1]) * 1e6 + Number(m[2]) * 1e3 + Number(m[3]);
  assert(num >= 2023203,
    "libVersion = " + v + " < 2.32.3 → `wx.requirePrivacyAuthorize` / `wx.onNeedPrivacyAuthorization` 不可用（PRD §11）");
});

check("小程序端令牌对比度 ≥ 4.5:1（实算，PRD §8.1；并与 PRD 表里的实测值对账）", () => {
  const wxss = read("miniprogram/app.wxss");
  const tok = {};
  for (const m of wxss.matchAll(/(--[\w-]+)\s*:\s*(#[0-9A-Fa-f]{6})\s*;/g)) tok[m[1]] = m[2];
  const lum = function(h){
    const c = [1, 3, 5].map(function(i){ return parseInt(h.substr(i, 2), 16) / 255; })
      .map(function(x){ return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); });
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
  };
  const ratio = function(a, b){
    const l1 = lum(a), l2 = lum(b);
    return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
  };
  // [标签, 前景, 背景, PRD §8.1 表里的实测值]
  // ⚠️ **第四列是「文档 ↔ 实现」的对账值** —— 令牌一旦漂了，这里会同时报「超阈值」和「与 PRD 对不上」。
  const PAIRS = [
    ["主文字 on 卡片",     "--text",     "--surface",  14.37],
    ["次文字 on 卡片",     "--text-sub", "--surface",   5.39],
    ["提示绿 on 卡片",     "--hint",     "--surface",   5.22],
    ["分类标签 字/底",     "--label-fg", "--label-bg",  6.05],
    ["统计卡 已到期",      "--danger",   "--danger-bg", 4.72],
    ["统计卡 即将到期",    "--warn",     "--warn-bg",   4.76],
    ["统计卡 时间充足",    "--ok",       "--ok-bg",     5.55],
    ["白字 on 主色按钮",   "#FFFFFF",   "--primary",   4.57]
  ];
  const bad = [];
  for (const p of PAIRS){
    const label = p[0];
    const a = p[1][0] === "#" ? p[1] : tok[p[1]];
    const b = p[2][0] === "#" ? p[2] : tok[p[2]];
    assert(a && b, "令牌缺失：" + p[1] + " / " + p[2] + "（app.wxss 的 27 个令牌是否还在？）");
    const r = ratio(a, b);
    if (r < 4.5) bad.push(label + " = " + r.toFixed(2) + ":1（< 4.5:1）");
    if (p[3] && Math.abs(r - p[3]) > 0.02){
      bad.push(label + " = " + r.toFixed(2) + ":1，与 PRD §8.1 表里的 " + p[3] + " 对不上（令牌漂了）");
    }
  }
  assert(bad.length === 0, "对比度不合规：\n    - " + bad.join("\n    - "));
});

/* ============================================================ DoD 35 全子句守卫（r26 续）
 *
 * ⚠️ **为什么拆成两条 check**：变异闸只报**第一条**失败的断言 →
 *   「载荷守卫」与「字段名守卫」必须各自成条 → **变异归属不串**。
 *
 * ⚠️ **DoD 35 一共四个子句，本节把它们逐条变成可执行判据**（此前**一条都没被守住** ——
 *   只有一条静态正则 `typeof v === "boolean"`，那是**源码形状**、不是**载荷事实**）：
 *   ① value ∈ {分类 ID} ∪ {物品 ID} ∪ {固定枚举} ∪ {number} ∪ {字符型布尔}
 *   ② 不含任何用户自填字符串的字面量（不变量 7）
 *   ③ 不得出现真 boolean、不得出现 null
 *   ④ 每个事件的 payload key 与 §12 事件表所列字段**一致（不多不少）**
 * ============================================================ */

/* ⚠️ **r30：§12 的解析口径改用共享模块 `tools/prd12.js`** ——
 *   此前这份解析只住在 minicheck.js 里；r30 要在 **selfcheck 侧**也做一遍
 *   「§12 ↔ 共享层白名单」的双向对账（因为变异打到 `prototype/core.js` 时**不跑 minicheck**，
 *   minicheck 那条对账在原型侧**验不到** → 原型侧会留一条恒真的假绿）。
 *   → 两端各写一份解析 = 两套口径迟早漂移 → 对账变成「两套口径互相比」= 恒真的假绿。
 *   → 现在**只有一份实现**（`tools/prd12.js`），两端 require 同一个文件。
 */
const { prd12Fields, prd12Table } = require("./prd12.js");

check("埋点上报**载荷**守卫：用户自填内容零泄漏 + 值域闭集 + 不得出现真 boolean / null（PRD §12 / DoD 35）", () => {
  const track = require(path.join(MINI, "utils", "track.js"));
  const core = require(path.join(MINI, "utils", "core.js"));

  const CAT_ID = "c_priv";
  const ITEM_ID = "pv1";
  const SECRETS = ["张医生开的药", "绝密备注", "2026-01-01", "我买了三盒感冒药", "老家的土蜂蜜"];
  const db = {
    schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
    categories: [{ id: CAT_ID, name: SECRETS[4], def: false, order: 9 }],
    items: [{ id: ITEM_ID, name: SECRETS[0], cat: CAT_ID, prod: SECRETS[2],
              shelfVal: 10, shelfUnit: "d", openDate: "", openVal: "", openUnit: "m",
              note: SECRETS[1], createdAt: Date.now() }]
  };
  core.setDB(db);

  // —— ① 用户自填内容零泄漏：**用敏感值去撞白名单**（而不是查字段名）——
  //   ⚠️ **为什么要用值而不是字段名**：字段名可以随便起（`item_title` / `label` …），
  //   靠「禁用词根」去查字段名**必然误报**（如 `has_open_date` 含 "date" 却是 PRD 认可的布尔）。
  //   → 直接把用户自填内容塞进**每个事件**，看 payload 里有没有出现这些值。
  //   → 白名单一旦被放宽（有人加了 `name` / `note` / `text`），这里立刻红。
  const probe = {
    name: SECRETS[0], item_name: SECRETS[0], title: SECRETS[0],
    note: SECRETS[1], remark: SECRETS[1], memo: SECRETS[1],
    prod: SECRETS[2], prod_date: SECRETS[2], date: SECRETS[2], open_date: SECRETS[2],
    text: SECRETS[3], voice_text: SECRETS[3], content: SECRETS[3],
    category_name: SECRETS[4], cat_name: SECRETS[4]
  };
  const n0 = track.EVENT_LOG.length;
  for (const ev of track.EVENT_IDS) track.track(ev, Object.assign({}, probe));
  const logged = track.EVENT_LOG.slice(n0);
  assert(logged.length > 0, "埋点探针没有产生任何事件 → 白名单机制可能已经变了（判据恒真？）");
  const leaked = [];
  for (const e of logged){
    for (const k of Object.keys(e)){
      const v = typeof e[k] === "string" ? e[k] : "";
      for (const s of SECRETS){
        if (v.indexOf(s) >= 0) leaked.push((e.name || "?") + "." + k + " = " + v);
      }
    }
  }
  assert(leaked.length === 0,
    "用户自填内容进了上报字段（PRD §12 / 不变量 7：物品名 / 备注 / 日期 / 语音文本一律不得上报）：\n    - " +
    leaked.join("\n    - "));

  // —— ② 枚举闭集必须生效：闭集外的值必须被**丢弃**，不得进 payload ——
  const ILLEGAL = "___not_in_closure___";
  const n1 = track.EVENT_LOG.length;
  for (const ev of track.EVENT_IDS){
    for (const f of track.ALLOWED[ev]){
      if (!track.ENUMS[ev + "." + f]) continue;
      const one = {};
      one[f] = ILLEGAL;
      track.track(ev, one);
    }
  }
  const illegalIn = [];
  for (const e of track.EVENT_LOG.slice(n1)){
    for (const k of Object.keys(e)){
      if (typeof e[k] === "string" && e[k].indexOf(ILLEGAL) >= 0) illegalIn.push((e.name || "?") + "." + k);
    }
  }
  assert(illegalIn.length === 0,
    "枚举闭集外的值进了上报（PRD §12：闭集外的值必须丢弃）：\n    - " + illegalIn.join("\n    - "));

  // —— ③ 值域闭集 + 不得出现真 boolean / null（DoD 35 第一、三子句）——
  //   **按每个事件的字段表造一份「合法值」**，驱动真实 track() → 检查它吐出来的每个 value。
  //   ⚠️ 合法值集合 = {字符型布尔} ∪ {全部枚举闭集取值} ∪ {分类 ID} ∪ {物品 ID}。
  const NUM_FIELDS = { item_count:1, count:1, name_len:1, text_len:1, duration_ms:1, filled:1,
                       unread_count:1, expired:1, expiring:1, normal:1, remaining_days:1,
                       age_days:1, from:1, to:1 };
  const BOOL_FIELDS = { has_open_date:1, has_direct_expiry:1, is_expiring:1, skipped_example:1,
                        enabled:1, editing:1 };
  const ID_FIELDS = { category:1, last_category:1, filter_value:1, item_id:1 };
  const legalStrings = new Set(["true", "false", ""]);
  for (const k of Object.keys(track.ENUMS)){
    for (const v of track.ENUMS[k]) legalStrings.add(String(v));
  }
  legalStrings.add(CAT_ID);
  legalStrings.add(ITEM_ID);
  for (const ev of track.EVENT_IDS) legalStrings.add(ev);   // EVENT_LOG 的 meta 字段（事件 id）
  const pick = function(ev, f){
    if (track.ENUMS[ev + "." + f]) return track.ENUMS[ev + "." + f][0];
    if (NUM_FIELDS[f]) return 3;
    // ⚠️ **这里必须送「真 boolean」** —— 送字符串 "true" 的话，
    //   `typeof v === "boolean"` 那条分支**根本不会被走到** → 「布尔转字符型」失效也照样绿（M205 的教训）。
    if (BOOL_FIELDS[f]) return (pick._i = (pick._i || 0) + 1) % 2 === 1;
    if (ID_FIELDS[f]) return CAT_ID;
    return ITEM_ID;
  };
  const n2 = track.EVENT_LOG.length;
  for (const ev of track.EVENT_IDS){
    const legal = {};
    for (const f of track.ALLOWED[ev]) legal[f] = pick(ev, f);
    track.track(ev, legal);
  }
  const badVals = [];
  let checked = 0;
  for (const e of track.EVENT_LOG.slice(n2)){
    for (const k of Object.keys(e)){
      if (k === "ts") continue;                      // 时间戳（meta，不是上报字段）
      const v = e[k];
      checked++;
      if (v === null || v === undefined){
        badVals.push((e.name || "?") + "." + k + " = null/undefined（PRD §12：字段无值时不上报该字段）");
        continue;
      }
      if (typeof v === "boolean"){
        badVals.push((e.name || "?") + "." + k + " = 真 boolean（后台属性类型只有字符 / 整数）");
        continue;
      }
      if (typeof v === "number") continue;
      if (typeof v === "string"){
        if (k === "session_id"){
          if (!/^s-[0-9a-f]+$/.test(v)) badVals.push((e.name || "?") + "." + k + " = " + v + "（session id 格式不对）");
          continue;
        }
        if (k === "device_id"){
          if (v !== db.deviceId) badVals.push((e.name || "?") + "." + k + " = " + v + "（device id 与 DB 不一致）");
          continue;
        }
        if (!legalStrings.has(v)){
          badVals.push((e.name || "?") + "." + k + " = " + v +
            "（不在 {分类 ID / 物品 ID / 固定枚举 / number / 字符型布尔} 里）");
        }
        continue;
      }
      badVals.push((e.name || "?") + "." + k + " = " + typeof v + "（只允许字符型 / 整数型）");
    }
  }
  assert(checked > 50, "值域探针只检查了 " + checked + " 个字段 → 判据可能已经空转（防恒真）");
  assert(badVals.length === 0,
    "上报载荷的值域不合规（PRD §12 / DoD 35）：\n    - " + badVals.join("\n    - "));

  // —— ③b null / undefined **不得上报**（DoD 35 第三子句：字段无值时不上报该字段）——
  //   ⚠️ **为什么要单独一个探针**：③a 送的是「合法值」，**压根没送过 null** →
  //   「null 被当成字符串 "null" 上报出去」这种缺陷，③a 永远看不见。
  //   ⚠️ **三个元字段必须排除**：`session_id` / `device_id` / `item_count` 是 track 自己注入的
  //   （且**显式拒收调用方传入的值**）→ 它们永远在场，拿它们试「null 不上报」是判据自身的误报。
  const META_FIELDS = { session_id:1, device_id:1, item_count:1 };
  const nullLeak = [];
  for (const ev of track.EVENT_IDS){
    for (const f of track.ALLOWED[ev]){
      if (META_FIELDS[f]) continue;
      for (const nv of [null, undefined]){
        const one = {};
        one[f] = nv;
        track.track(ev, one);
        const last = track.EVENT_LOG[track.EVENT_LOG.length - 1];
        if (last && Object.prototype.hasOwnProperty.call(last, f)){
          nullLeak.push(ev + "." + f + " 的 " + (nv === null ? "null" : "undefined") +
                        " 被上报成了 " + JSON.stringify(last[f]));
        }
      }
    }
  }
  assert(nullLeak.length === 0,
    "null / undefined 被上报了（PRD §12 / DoD 35：字段无值时**不上报该字段**）：\n    - " +
    nullLeak.slice(0, 20).join("\n    - "));
});

check("埋点上报**字段名**白名单与 PRD §12 逐事件**双向**对账（不多不少，DoD 35）", () => {
  const track = require(path.join(MINI, "utils", "track.js"));
  const table = prd12Table();
  const diff = [];
  for (const ev of Object.keys(track.ALLOWED)){
    const spec = table[ev];
    assert(spec, "PRD §12 的事件表里找不到 `" + ev + "` 这一行");
    const impl = new Set(track.ALLOWED[ev]);
    for (const f of impl){
      if (!spec.has(f)) diff.push("`" + ev + "` 白名单多出字段 `" + f + "`（PRD §12 未登记 → 有人在没被批准的情况下放行了一条上报通道）");
    }
    for (const f of spec){
      if (!impl.has(f)) diff.push("`" + ev + "` 白名单**缺**字段 `" + f + "`（PRD §12 声明了 → 白名单漏掉 = 这条指标永远上报不出来 = 假承诺）");
    }
  }
  assert(Object.keys(table).length >= 21,
    "PRD §12 只解析出 " + Object.keys(table).length + " 个事件行（应 ≥21）→ 解析口径坏了");
  assert(diff.length === 0,
    "上报字段白名单与 PRD §12 不一致（DoD 35：字段集合必须一致，不多不少）：\n    - " + diff.join("\n    - "));
});

/* ============================================================ 埋点的「不上报」三道门（r26 续）
 *
 * ⚠️ **为什么补这一条**：**原型侧（selfcheck）早有 DoD 36 / 51 / 62 的守卫**，
 *   **小程序侧一条都没有** → 「守卫在 A 侧有、B 侧没有」= 最危险的组合
 *   （规格写了、没人查、而且改坏了不会有人知道）。
 *   这三条全是**隐私承诺**：用户关了「使用数据」就必须真的不再出网。
 * ============================================================ */
check("埋点的**「使用数据」开关 / 数据未就绪**必须真的不上报（DoD 36 / DoD 51 / DoD 62 · 不变量 5）", () => {
  const track = require(path.join(MINI, "utils", "track.js"));
  const core = require(path.join(MINI, "utils", "core.js"));
  const base = function(patch){
    return Object.assign({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [], items: []
    }, patch || {});
  };

  // —— ① 用户关了「使用数据」→ **任何事件都不许产生上报** ——
  //   ⚠️ 连 `analytics_toggle` 也不例外 —— 它必须**显式 force** 才照发。
  core.setDB(base({ analytics: false }));
  const n0 = track.EVENT_LOG.length;
  for (const ev of track.EVENT_IDS) track.track(ev, {});
  const afterOff = track.EVENT_LOG.length - n0;
  assert(afterOff === 0,
    "埋点已关闭却仍然产生了 " + afterOff + " 条上报（用户关了『使用数据』= 隐私承诺作废，DoD 36 / 不变量 5）");

  // —— ② 唯一例外：`analytics_toggle` 靠 `opts.force` 旁路（**必须照发，且不带件数**）——
  //   ⚠️ 照抄设置页的真实调用（`pages/settings/index.js` 的 `onToggleAnalytics`）：
  //   **先落盘关掉开关、再 force 上报** → 上报时 `analytics` 已经是 false。
  //   后台靠这一条知道「这台设备已经退出」→ 少这一条 = 北极星把退出设备算成「没回来」（DoD 53）。
  const n1 = track.EVENT_LOG.length;
  track.track("analytics_toggle", { enabled: false }, { force: true, omitItemCount: true });
  const forced = track.EVENT_LOG.slice(n1);
  assert(forced.length === 1,
    "关闭状态下 `analytics_toggle` 应当**照发一条**（唯一例外），实得 " + forced.length + " 条（DoD 36 / DoD 53）");
  assert(forced.length === 1 && !Object.prototype.hasOwnProperty.call(forced[0], "item_count"),
    "`analytics_toggle` 带了 `item_count` → 「关闭后不再上报台账件数」这句对外承诺是**假的**（DoD 51）");
  assert(forced.length === 1 && forced[0].enabled === "false",
    "`analytics_toggle` 的 `enabled` 应为字符型 \"false\"（用户刚关掉），实得 " +
    (forced.length === 1 ? JSON.stringify(forced[0].enabled) : "（无事件）"));

  // —— ③ `device_id` 未就绪 → **一律不上报**（**永远不旁路**）——
  //   「数据没就绪就上报 = 污染北极星口径」（DoD 62）：device_id 为空时上报 = 一堆设备被聚合成一台。
  core.setDB(base({ analytics: true, deviceId: "" }));
  const n2 = track.EVENT_LOG.length;
  for (const ev of track.EVENT_IDS) track.track(ev, {});
  for (const ev of track.EVENT_IDS) track.track(ev, {}, { force: true });
  const afterNoDev = track.EVENT_LOG.length - n2;
  assert(afterNoDev === 0,
    "`device_id` 未就绪仍然上报了 " + afterNoDev + " 条（数据没就绪就上报 = 污染口径，DoD 62）");

  // —— ④ 未在 §12 登记的事件 → 不发（防止拼错事件名静默发出去）——
  core.setDB(base({ analytics: true }));
  const n3 = track.EVENT_LOG.length;
  track.track("definitely_not_registered_event", { anything: "x" });
  assert(track.EVENT_LOG.length - n3 === 0,
    "未在 §12 登记的事件被发出去了（拼错事件名会静默出网）");
});

/* ============================================================ 页面层行为守卫（r26 续）
 *
 * ⚠️ **为什么补这一段**：**页面层的行为（上报时机 / 空态分叉 / TabBar 显隐）
 *   原型侧 selfcheck 覆盖不到** —— 它跑的是 H5 那一套渲染栈。
 *   → 小程序端若不自己守，就是**没人守**（规格写了、没人查、改坏了不会有人知道）。
 *   而这几条恰恰是 PRD **写死**的行为：
 *   - **DoD 47**：加载态**不得**上报 `home_view`（不变量 9 明文点名）
 *   - **DoD 18 / 44**：提醒中心空态**按原因分叉** / 总开关关闭显示「已关闭到期提醒」
 *   - **DoD 29**：添加页**不渲染 TabBar**（误触中央 FAB 会清空已填表单）
 * ============================================================ */

/**
 * 在 Node 里加载**真实的**页面（stub `wx` / `Page` / `getApp`），返回可驱动的句柄。
 *
 * ⚠️ **为什么用「同步 thenable」而不是真 Promise**：`check()` 是**同步**的（`try/catch` 不接 promise），
 *   而页面的 `globalData.ready.then(...)` 天然是异步的 → 用一个**可手动 flush 的同步 thenable**，
 *   才能在**同一个断言**里对比「未就绪」与「已就绪」两种状态（DoD 47 的核心判据）。
 * ⚠️ **globals 必须一直装到断言结束**（页面方法在**调用时**才查全局 `wx`）→ 调用方必须 `dispose()`。
 * ⚠️ **页面与它的依赖都要全新加载** → 否则拿到的是上一条断言留下的 DB / EVENT_LOG。
 */
function loadMiniPage(rel, opts){
  const saved = { wx: global.wx, Page: global.Page, getApp: global.getApp,
                  getCurrentPages: global.getCurrentPages,
                  warn: console.warn, error: console.error };
  const actions = [];          // 动作序列（setData / report / toast / modal）→ 用来判「先后顺序」
  const store = {};            // 桩里的同步存储（r27：写/删必须**真的**生效，否则密钥链路验不到）
  const touched = {};          // 「这个键被写过」→ 写过又被删 → 读成空，而不是回落默认假密钥
  let captured = null;
  let readyCb = null, readyDone = false;
  // ⚠️ **r59：`then` 必须返回自身 + 必须有 `catch`** —— 真 Promise 两者都有，
  //   页面层的「读盘失败也不白屏」写法就是 `ready.then(...).catch(...)`（瘦了么语音页 onLoad）。
  //   旧桩的 `then` 返回 undefined → 页面一链 `.catch` 就抛「reading 'catch'」→
  //   **整条守卫在 onLoad 就炸了**（看起来像页面有 bug，其实是桩没建模 Promise 语义）。
  const ready = {
    then: function(fn){ if (readyDone) fn(); else readyCb = fn; return ready; },
    catch: function(){ return ready; }
  };
  // ⚠️ **r27：识别通道「可用」现在取决于「用户有没有配密钥」**（零云函数 → 没有云环境了）
  //   → 桩默认给一个**假密钥**，让「走识别流程」的守卫（如 DoD 73/76）能跑起来；
  //   `opts.noKey = true` = 模拟「用户还没配密钥」→ 走**未配置**分支（不申请麦克风、不发请求）。
  const app = { globalData: { ready: ready } };
  /**
   * ⚠️ **录音机必须是单例**（r27 修）—— 真实 `wx.getRecorderManager()` 返回**同一个**实例。
   *   旧桩每次返回**新对象** → 页面 `startRecording()` 注册的 `onStop` 挂在 A 实例上，
   *   而 `onStopRecording()` 里 `wx.getRecorderManager().stop()` 打到 B 实例 → **onStop 永远不触发** →
   *   「录完音会不会去识别」这条链路**根本没被驱动过**（活的假绿）。
   */
  const recorder = {
    start: function(){ actions.push({ kind: "recorder", act: "start" }); },
    stop: function(){
      actions.push({ kind: "recorder", act: "stop" });
      if (recorder._onStop) recorder._onStop({ tempFilePath: "/tmp/stub-voice.aac" });
    },
    onStart: function(f){ recorder._onStart = f; },
    onError: function(f){ recorder._onError = f; },
    onStop: function(f){ recorder._onStop = f; }
  };
  // ⚠️ **r36**：`ai.extract` 是**单例模块**上的方法 → 打桩必须在 `dispose` 时还原，
  //   否则会污染后面的用例（模块是 require 缓存里的同一份）。
  let aiMod = null, origExtract = null;
  const restore = function(){
    global.wx = saved.wx; global.Page = saved.Page; global.getApp = saved.getApp;
    global.getCurrentPages = saved.getCurrentPages;
    console.warn = saved.warn; console.error = saved.error;
    if (aiMod && origExtract) aiMod.extract = origExtract;
  };
  try{
    // ⚠️ **只静音日志，不吞异常**：真异常照样抛 → 断言照样红。
    console.warn = function(){};
    console.error = function(){};
    global.wx = new Proxy({}, { get(t, k){
      // ⚠️ **r27：识别密钥** —— 默认返回一个**假密钥**（形似真 key，但不是真 key）→
      //   「走识别流程」的守卫能跑起来；`opts.noKey` = 模拟「用户还没配密钥」。
      //   ⚠️ **只对 AI 密钥那一个键返回假值**，其余键仍返回 ""（别把别的存储语义带偏）。
      // ⚠️ **桩必须真的存/删**（r27 修）—— 旧的 `setStorageSync`/`removeStorageSync` 是**空函数** →
      //   「保存密钥 → 掩码显示 → 清除密钥 → 回到未配置」这条链路在桩里**根本没生效** →
      //   守卫只能验到「第一次保存」，后面两步全靠源码阅读（活的假绿）。
      //   `touched` 记录「这个键被写过」→ 写过又被删 → 必须读成「空」而不是回落到默认假密钥。
      if (k === "getStorageSync") return function(key){
        if (key === AI_KEY_STORAGE){
          if (touched[key]) return store[key] === undefined ? "" : store[key];
          // ⚠️ **`opts.badKey`** = 模拟「设备上存着一个不是 key 的脏值」→ 必须按「未配置」处理（DoD 98）
          if (opts && opts.badKey) return "not-a-real-key";
          return (opts && opts.noKey) ? "" : "sk-stubkey00000000";
        }
        return "";
      };
      if (k === "getStorage") return function(o){ if (o && o.success) o.success({ data: "" }); };
      if (k === "setStorage") return function(o){ if (o && o.success) o.success({}); };
      if (k === "setStorageSync") return function(key, val){ touched[key] = true; store[key] = val; };
      if (k === "removeStorageSync") return function(key){ touched[key] = true; delete store[key]; };
      // ⚠️ **麦克风授权 + 录音机**（批次㉕ · 2026-10-23）：
      //   语音链路的「权限被拒」与「识别失败」两条分支**没人验过** → 桩必须能驱动它们。
      //   `opts.authorize = "deny"` → 走 `fail` 分支；否则走 `success` 分支（= 已授权）。
      if (k === "authorize") return function(o){
        actions.push({ kind: "authorize", scope: o && o.scope });
        if (opts && opts.authorize === "deny"){
          if (o && o.fail) o.fail({ errMsg: "authorize:fail" });
          return;
        }
        if (o && o.success) o.success({});
      };
      // ⚠️ **调用约定必须是「函数返回 manager」** —— 真实 API 是 `wx.getRecorderManager()`（**函数**）。
      //   桩若直接返回 manager 对象 → 页面一调就抛「wx.getRecorderManager is not a function」
      //   （实测：这条桩错了很久都没被发现，因为**没有一条守卫真的走到 `startRecording()`**）。
      if (k === "getRecorderManager") return function(){ return recorder; };
      if (k === "openSetting") return function(o){ if (o && o.complete) o.complete({}); };
      // ⚠️ **r27：图片识别（OCR）链路**（PRD §5.2 F2.8）
      //   `opts.chooseMedia = "ok"` = 模拟用户选了一张图；否则走「用户取消」（**静默**，不报错不弹 toast）。
      if (k === "chooseMedia") return function(o){
        actions.push({ kind: "chooseMedia" });
        if (opts && opts.chooseMedia === "ok"){
          if (o && o.success) o.success({ tempFiles: [{ tempFilePath: "/tmp/stub-photo.jpg" }] });
          return;
        }
        if (o && o.fail) o.fail({ errMsg: "chooseMedia:fail" });
      };
      if (k === "compressImage") return function(o){
        actions.push({ kind: "compressImage", src: o && o.src });
        if (o && o.success) o.success({ compressedFilePath: "/tmp/stub-photo-c.jpg" });
      };
      if (k === "getFileSystemManager") return function(){
        return { readFile: function(o){
          actions.push({ kind: "readFile", filePath: o && o.filePath });
          if (o && o.success) o.success({ data: new ArrayBuffer(16) });
        } };
      };
      if (k === "arrayBufferToBase64") return function(){ return "c3R1YnBocm90bw=="; };
      // ⚠️ **r27：识别通道的网络桩** —— `opts.asrText` / `opts.ocrText` = 上游返回的文本
      //   （模拟真实识别结果；空串 = 「上游没识别出文字」）。
      // ⚠️ **r33：失败分支必须能被驱动** —— 此前桩**只走成功分支** →
      //   「识别失败时到底上报了什么、用户看到什么」这条链路**一次都没被跑过**（活的假绿）。
      //   `opts.asrFail` = `{ errMsg }`（网络层失败）或 `{ status }`（HTTP 层失败）。
      if (k === "uploadFile") return function(o){
        actions.push({ kind: "uploadFile", url: o && o.url, filePath: o && o.filePath,
                       formData: o && o.formData, header: o && o.header });
        const fail = opts && opts.asrFail;
        if (fail){
          if (fail.status){
            if (o && o.success) o.success({ statusCode: fail.status, data: fail.data || "" });
            return;
          }
          if (o && o.fail) o.fail({ errMsg: fail.errMsg || "request:fail" });
          return;
        }
        if (o && o.success) o.success({ statusCode: 200, data: JSON.stringify({
          text: (opts && opts.asrText) || "", duration: 1200 }) });
      };
      if (k === "request") return function(o){
        actions.push({ kind: "request", url: o && o.url, method: o && o.method, payload: o && o.data });
        const fail = opts && opts.ocrFail;
        if (fail){
          if (fail.status){
            if (o && o.success) o.success({ statusCode: fail.status, data: fail.data || "" });
            return;
          }
          if (o && o.fail) o.fail({ errMsg: fail.errMsg || "request:fail" });
          return;
        }
        if (o && o.success) o.success({ statusCode: 200, data: { choices: [{ message: {
          content: (opts && opts.ocrText) || "" } }] } });
      };
      if (k === "showToast") return function(o){ actions.push({ kind: "toast", payload: o }); };
      // ⚠️ **隐私接口**（DoD 52 v1.0 方案 A · 批次⑳⑧ 实测）：
      //   `wx.requirePrivacyAuthorize` 是剪贴板的**前置闸门**，
      //   `wx.setClipboardData` **必须在它 resolve 之后**才调 → **调用顺序本身就是规格**
      //   → 桩必须**记录顺序**（actions 序列）才能判「先授权、后剪贴板」。
      //   `opts.privacy = "deny"` → 走 reject 分支（用户拒绝 / 后台未声明「剪切板」）。
      if (k === "requirePrivacyAuthorize") return function(o){
        actions.push({ kind: "requirePrivacyAuthorize" });
        if (opts && opts.privacy === "deny"){
          if (o && o.fail) o.fail({ errMsg: "requirePrivacyAuthorize:fail" });
          return;
        }
        if (o && o.success) o.success({});
      };
      if (k === "setClipboardData") return function(o){
        actions.push({ kind: "setClipboardData", payload: o });
        if (o && o.success) o.success({});
      };
      // ⚠️ **二次确认弹窗**（批次⑵ · 2026-10-23）：
      //   **默认不自动回灌** —— 原来的桩是空函数，`success` 永不回调 →
      //   「点了确定会怎样」「点了取消会怎样」两条分支**都没人验过**。
      //   → 现在**记录**每一次弹窗，并让调用方用 `{ modal: "confirm" | "cancel" }` 显式选一条分支。
      if (k === "showModal") return function(o){
        actions.push({ kind: "modal", payload: o });
        const mode = opts && opts.modal;
        if (o && o.success && (mode === "confirm" || mode === "cancel")){
          o.success(mode === "confirm" ? { confirm: true, cancel: false }
                                       : { confirm: false, cancel: true });
        }
      };
      if (k === "reportEvent") return function(n, p){ actions.push({ kind: "report", name: n, payload: p }); };
      // ⚠️ **页面跳转也要记录** —— 否则判不了「保存后**不跳回首页**」这类规格（DoD 41 连续录入）
      if (k === "switchTab") return function(o){ actions.push({ kind: "switchTab", url: o && o.url }); };
      if (k === "reLaunch") return function(o){ actions.push({ kind: "reLaunch", url: o && o.url }); };
      if (k === "navigateTo") return function(o){ actions.push({ kind: "navigateTo", url: o && o.url }); };
      // ⚠️ **r59**：返回上一页也必须记下来（语音页「确认并保存」后回录入页 / 回首页）
      if (k === "navigateBack") return function(o){ actions.push({ kind: "navigateBack", delta: o && o.delta }); };
      // ⚠️ **详情页要画环形进度**（`wx.createSelectorQuery().in(this).select("#ring").fields().exec()`）
      //   → 不给桩的话，默认的「返回空函数」会在 `.in(...)` 上抛 TypeError → 整个渲染断掉。
      // ⚠️ **桩必须真的把 canvas 画一遍、并记下画了什么**（批次⑳ · 2026-10-23）：
      //   原型侧的环形断言跑的是 **SVG 的 `stroke-dashoffset`**，
      //   小程序端是 **`<canvas type="2d">`**（§14.4 硬要求）→
      //   **源端的断言结构上就覆盖不到这一侧** → 「pct 对不对 / 环色对不对 / 到底画没画」
      //   只能在小程序端做**运行时守卫**：stub 宿主 → 驱动真实页面代码 → 看它真画了什么。
      if (k === "getWindowInfo") return function(){ return { pixelRatio: 2 }; };
      if (k === "createSelectorQuery") return function(){
        return { in: function(){
          return { select: function(){
            return { fields: function(){
              return { exec: function(cb){
                // ⚠️ **每次 arc 都要记下「画它时的 strokeStyle」** ——
                //   否则判据只能看到「画了几段弧」，看不到「用的是什么颜色」。
                const ctx = {
                  scale: function(){},
                  beginPath: function(){},
                  arc: function(cx, cy, r, from, to){
                    actions.push({ kind: "arc", cx: cx, cy: cy, r: r, from: from, to: to,
                                   strokeStyle: ctx.strokeStyle });
                  },
                  stroke: function(){}
                };
                const node = { width: 0, height: 0, getContext: function(){ return ctx; } };
                if (cb) cb([{ node: node, width: 172, height: 172 }]);
              } };
            } };
          } };
        } };
      };
      return function(){};
    }});
    global.Page = function(o){ captured = o; };
    global.getApp = function(){ return app; };
    // ⚠️ **r59：补 `getCurrentPages` 全局** —— 页面层用它判断「能不能 `navigateBack`」
    //   （瘦了么语音页 `backHome()`、瘦了么录入页/详情页的返回都这么写）。
    // ⚠️ **不补会怎样**：桩里没有这个全局 → 页面一调就抛 `ReferenceError` →
    //   第四闸**所有断言都跑完了**却在最后**崩溃退出（退出码非 0）→
    //   **变异闸会把每一次变异都判成「被抓到」**（其实是被崩溃抓的）→ **全线假归属**。
    //   → 桩必须把页面用到的宿主全局**建模齐**，不能只建模 `wx.*`。
    global.getCurrentPages = function(){
      // ⚠️ **返回两层**：让 `getCurrentPages().length > 1` 成立 → 页面走 `wx.navigateBack()`
      //   （这才是「从语音页回来源页」的真实路径）。
      return [{ route: rel }, { route: "pages/weight/index" }];
    };
    for (const k of Object.keys(require.cache)){
      if (k.indexOf(MINI) === 0) delete require.cache[k];
    }
    require(path.join(MINI, rel));
    assert(captured, rel + " 没有调用 Page()");
    // ⚠️ **r36：语义抽取的桩**（`ai.extract`）——
    //   ⚠️ **必须打在「页面 require 之后」**：上面清过 `require.cache`，
    //     页面拿到的是**新实例** → 在清缓存之前打的桩会被丢掉（页面上还是真实现）。
    //   ⚠️ **必须是「同步假 thenable」**：`ai.extract` 的真实现返回**真 Promise** →
    //     回调在**微任务**里 → 第四闸的 `check()` 是**同步**的 → 断言会看到「还没上报」，
    //     整条「识别 → 抽取 → 回填 → 上报」链路在闸里**一次都验不到**（活的假绿）。
    //   默认 = **大模型不可用**（reject → 静默回落规则解析器 = 兜底路径）；
    //   `opts.extractRaw` = 大模型返回的结构化对象；`opts.extractFail` = 强制失败。
    aiMod = require(path.join(MINI, "utils", "ai.js"));
    origExtract = aiMod.extract;
    aiMod.extract = function(){
      const raw = opts && opts.extractRaw;
      const fail = opts && opts.extractFail;
      return { then: function(fn){
        if (fail || raw === undefined){
          return { catch: function(cf){ cf(new Error(String(fail || "no_key"))); } };
        }
        fn({ raw: raw });
        return { catch: function(){} };
      } };
    };
    const page = Object.assign({}, captured);
    page.data = Object.assign({}, captured.data);
    page.setData = function(d){
      actions.push({ kind: "setData", keys: Object.keys(d) });
      // ⚠️ **必须支持路径写法**（`"form.prod": x`）—— 真实框架就是这么更新的，
      //   而小程序端**大量**在用（`pages/add/index.js` 里十几处）。
      //   旧桩是**浅拷贝**（`Object.assign(this.data, d)`）→ 路径键会变成字面键
      //   （`data["form.prod"]`）→ **页面行为变了，但断言一个字都看不见** → **活的假绿**。
      //   实测踩到：变异 M262（切录入方式时清空生产组）打的就是路径写法 → 变异闸报「没被抓到」。
      for (const k of Object.keys(d)){
        const parts = k.split(".");
        let target = this.data;
        for (let i = 0; i < parts.length - 1; i++){
          if (!target[parts[i]] || typeof target[parts[i]] !== "object") target[parts[i]] = {};
          target = target[parts[i]];
        }
        target[parts[parts.length - 1]] = d[k];
      }
    };
    page.getTabBar = function(){ return null; };
    return {
      page: page, actions: actions, app: app,
      /** 让 `globalData.ready` 就绪（同步触发页面注册的回调）。 */
      resolveReady: function(){ readyDone = true; if (readyCb) readyCb(); },
      /** 页面当前用的 core 实例（与页面 require 到的是同一个）。 */
      core: require(path.join(MINI, "utils", "core.js")),
      trackLog: function(){ return require(path.join(MINI, "utils", "track.js")).EVENT_LOG; },
      dispose: restore
    };
  } catch(e){
    restore();
    throw e;
  }
}

check("首页 `home_view` **只在数据就绪并完成首次渲染后上报一次**（DoD 47 / 不变量 9：加载态 ≠ 空态）", () => {
  const h = loadMiniPage("pages/home/index.js");
  try{
    h.core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_med", name: "药品", def: true, order: 3 }], items: []
    });
    // ① **加载态**：数据未就绪 → 不得有任何上报、也不得渲染列表
    h.page.onShow();
    const early = h.trackLog().filter(function(e){ return e.name === "home_view"; });
    assert(early.length === 0,
      "数据未就绪（加载态）就上报了 home_view " + early.length + " 次（DoD 47：加载态不得上报）");
    assert(!h.actions.some(function(a){ return a.kind === "report" && a.name === "home_view"; }),
      "加载态就发出了 home_view 上报（DoD 47）");

    // ② **就绪后**：必须**恰好一次**，且**在首次渲染之后**
    h.resolveReady();
    const late = h.trackLog().filter(function(e){ return e.name === "home_view"; });
    assert(late.length === 1,
      "数据就绪后 home_view 应上报**恰好 1 次**，实得 " + late.length + " 次（DoD 47 / DoD 28）");
    const repIdx = h.actions.findIndex(function(a){ return a.kind === "report" && a.name === "home_view"; });
    const listIdx = h.actions.findIndex(function(a){
      return a.kind === "setData" && a.keys.indexOf("list") >= 0;
    });
    assert(listIdx >= 0, "首页没有渲染出列表（setData 里没有 `list`）→ 判据可能已经空转（防恒真）");
    assert(repIdx > listIdx,
      "home_view 在首次渲染**之前**就上报了（DoD 47：只在数据就绪并完成首次渲染后上报一次）");
  } finally { h.dispose(); }
});

check("提醒中心空态**按原因分叉**：已关闭提醒 / 全部已静音 / 真的没有（DoD 18 / DoD 44）", () => {
  const a = loadMiniPage("pages/alert/index.js");
  try{
    const base = function(patch){
      return Object.assign({
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_med", name: "药品", def: true, order: 3 }], items: []
      }, patch || {});
    };
    // ① 提醒总开关关闭 → 「已关闭到期提醒」（DoD 44 / DoD 18③）
    a.core.setDB(base({ notify: false }));
    a.page.onShow();
    a.resolveReady();
    assert(a.page.data.emptyKind === "notifyOff",
      "提醒总开关关闭时空态应为 `notifyOff`，实得 " + JSON.stringify(a.page.data.emptyKind) +
      "（DoD 44：提醒中心显示「已关闭到期提醒」空态）");
    assert(a.page.data.emptyText && a.page.data.emptyText.indexOf("已关闭到期提醒") >= 0,
      "「已关闭到期提醒」空态文案不对，实得 " + JSON.stringify(a.page.data.emptyText) + "（DoD 44）");

    // ② 开着，但临期/过期物品都被「先别提醒」静音 → 「N 件已停止提醒」
    //   ⚠️ **不得出现「都在保质期内」**（DoD 18② 明文要求）
    a.core.setDB(base({ notify: true, items: [{
      id: "m1", name: "牛奶", cat: "c_med", prod: "2030-01-01", shelfVal: 10, shelfUnit: "y",
      openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
      createdAt: 1792563514377, ackAt: 1792563514377
    }] }));
    a.page.render();
    assert(a.page.data.emptyKind === "muted",
      "全部被「先别提醒」静音时空态应为 `muted`，实得 " + JSON.stringify(a.page.data.emptyKind) +
      "（DoD 18②：文案应说明「N 件物品已停止提醒」）");
    assert(a.page.data.emptyText && a.page.data.emptyText.indexOf("都在保质期内") < 0,
      "静音分叉里出现了「都在保质期内」（DoD 18②：不得出现）");
    assert(a.page.data.emptyText && a.page.data.emptyText.indexOf("1") >= 0,
      "静音分叉文案里应带件数 N（DoD 18②），实得 " + JSON.stringify(a.page.data.emptyText));

    // ③ 开着、真的什么都没有 → 「所有物品都在保质期内，安心」
    a.core.setDB(base({ notify: true }));
    a.page.render();
    assert(a.page.data.emptyKind === "normal",
      "真的没有临期/过期物品时空态应为 `normal`，实得 " + JSON.stringify(a.page.data.emptyKind) +
      "（DoD 18①）");
    assert(a.page.data.emptyText && a.page.data.emptyText.indexOf("都在保质期内") >= 0,
      "普通空态文案应为「所有物品都在保质期内，安心」，实得 " + JSON.stringify(a.page.data.emptyText) +
      "（DoD 18①）");
  } finally { a.dispose(); }
});

check("添加页与工具箱页**不渲染 TabBar**（DoD 29 / §4.3）+ TabBar 只含真实 tab 页", () => {
  const app = JSON.parse(read("miniprogram/app.json"));
  const list = ((app.tabBar && app.tabBar.list) || []).map(function(x){ return x.pagePath; });
  const tabs = new Set(list);
  assert(app.pages.indexOf("pages/add/index") >= 0, "app.json 的 pages 里没有添加页路由");
  assert(app.pages.indexOf("pages/tools/index") >= 0, "app.json 的 pages 里没有工具箱页路由");
  assert(!tabs.has("pages/add/index"),
    "添加页在 tabBar.list 里 → 添加页会渲染 TabBar → 误触中央「+」会再 navigateTo 一次（**已填表单丢失**，DoD 29）");
  assert(!tabs.has("pages/tools/index"),
    "工具箱页在 tabBar.list 里 → 工具箱里会渲染本应用的 TabBar（§4.3：工具箱是工具之外的外层壳）");
  assert(list.length >= 2 && list.length <= 5,
    "tabBar.list 长度 " + list.length + " 越界（平台硬要求 2–5）");
  for (const p of list){
    assert(app.pages.indexOf(p) >= 0, "tabBar 路由 " + p + " 不在 app.json 的 pages 里");
    assert(exists("miniprogram/" + p + ".js") && exists("miniprogram/" + p + ".wxml"),
      "tabBar 路由 " + p + " 缺 .js / .wxml");
  }
  // ⚠️ **中央「+」不是 tab**（§4.3：它是悬浮按钮，走 `navigateTo` 不是 `switchTab`）
  const bar = read("miniprogram/custom-tab-bar/index.js");
  assert(/navigateTo\(\{\s*url:\s*"\/pages\/add\/index/.test(bar),
    "自定义 TabBar 的中央「+」应当用 `navigateTo` 进添加页（它不是 tab，§4.3）");
  assert(!/switchTab\(\{\s*url:\s*"\/pages\/add\/index/.test(bar),
    "中央「+」用了 `switchTab` 进添加页 → 添加页不是 tab 页，`switchTab` 会失败（§4.3 / §14.4）");
});
/* ============================================================ tabBar 跳转纪律（r59 补）
 *
 * ⚠️ **为什么补这一条**：瘦了么设置页（`pages/weight/settings.js`）里两个「去设置页」的按钮
 *   写的是 `wx.navigateTo({ url: "/pages/settings/index" })` ——
 *   而 `/pages/settings/index` **是 tabBar 页**（app.json 的 `tabBar.list`）→
 *   **微信平台规定 `navigateTo` / `redirectTo` 不能跳 tabBar 页**（必失败、不报错、就是不动）
 *   → 用户点「去设置页」**毫无反应**（典型的用户眼中的故障）。
 *   ⚠️ 这类缺陷**没有任何既有断言会报红**（语法合法、路由存在、URL 正确）→
 *   → 必须**显式立一条守卫**：跳 tabBar 页**只能用 `wx.switchTab`**。
 * ============================================================ */
check("跳 tabBar 页**必须用 `wx.switchTab`**（`navigateTo` / `redirectTo` 跳 tabBar 页必失败 · 微信平台限制）", () => {
  const app = JSON.parse(read("miniprogram/app.json"));
  const list = ((app.tabBar && app.tabBar.list) || []).map(function(x){ return x.pagePath; });
  // ⚠️ **防空转**：一条 tab 页都没解析到 → 下面的循环一次都不跑 → 断言恒绿（活着的假绿）。
  assert(list.length > 0, "app.json 的 tabBar.list 解析到 0 条 → 本条断言会空转（判据恒真）");
  const hits = [];
  for (const f of MINI_SRC.filter(function(x){ return /\.js$/.test(x); })){
    const c = stripComments(read(f));
    // ⚠️ **抓 url 的真实取值**：不能只搜字符串字面量（拼出来的 url 会漏）→ 取到值再比路径。
    const re = /wx\.(navigateTo|redirectTo)\s*\(\s*\{[^}]*?url\s*:\s*["']([^"']+)["']/g;
    let m;
    while ((m = re.exec(c))){
      const u = m[2];
      const p = u.split("?")[0].split("#")[0];
      for (const t of list){
        if (p === "/" + t) hits.push(f + " → " + u + "（用 " + m[1] + "）");
      }
    }
  }
  assert(hits.length === 0,
    "用 `wx.navigateTo` / `wx.redirectTo` 跳 tabBar 页（tabBar 页**只能用 `wx.switchTab`**）：\n        - " +
    hits.join("\n        - "));
});



/* ============================================================ 页面渲染契约（r26 续 ②）
 *
 * ⚠️ **为什么补这一段**：上面三条是「运行时行为」，这一段是**渲染契约**——
 *   同样是「原型侧守不到、小程序侧一度没人守」的那类规格（原型侧的断言跑的是 H5 那套 DOM）。
 *   - **DoD 66**：占位工具**不可点 / 不可设为默认**（§4.4.3）
 *   - **DoD 94**：工具箱页「设为默认」引导文案**恒显**（不随「设/未设默认」变化）
 *   - **DoD 93**：「添加到我的小程序」回访引导条的门控与关闭位落盘位置
 * ============================================================ */

/** 取出「方法简写」形式的函数体（`onEnter(e){ … }`）—— 页面层用的是这种写法，不是 `function name`。 */
function methodBody(src, name){
  const m = new RegExp("(^|\\n)[ \\t]*" + name + "\\s*\\([^)]*\\)\\s*\\{").exec(src);
  if (!m) return "";
  let depth = 0, started = false;
  for (let k = m.index + m[0].length - 1; k < src.length; k++){
    if (src[k] === "{"){ depth++; started = true; }
    else if (src[k] === "}"){ depth--; if (started && depth === 0) return src.slice(m.index + m[0].length - 1, k + 1); }
  }
  return "";
}

check("工具箱页：占位工具**不可点 / 不可设为默认**（DoD 66）+ 引导文案**恒显**（DoD 94）", () => {
  const js = stripComments(read("miniprogram/pages/tools/index.js"));
  const wxml = read("miniprogram/pages/tools/index.wxml");
  const i18n = require(path.join(MINI, "i18n", "index.js"));

  // —— DoD 94：引导文案**恒显**（不随「设 / 未设默认」变化）——
  const HINT = "挑一个开始用。设为默认后，下次打开就直接进它。";
  assert(i18n.ns("tools").hint === HINT,
    "i18n 字典里 tools.hint 必须逐字等于 PRD §5.8 F8.1 的「" + HINT + "」，实际 " +
    JSON.stringify(i18n.ns("tools").hint));
  assert(wxml.indexOf("{{L.hint}}") >= 0,
    "工具箱页 WXML 里没有渲染 `{{L.hint}}` → 「设为默认」引导文案丢了（DoD 94）");
  assert(wxml.indexOf("defaultId") < 0,
    "工具箱页 WXML 里出现了 `defaultId` → 引导文案被包进「是否已设默认」的条件里 → " +
    "设了默认之后用户就看不到这行引导（DoD 94 要求**两种状态下都显示**）");

  // —— DoD 66：占位工具不可点 / 不可设为默认 ——
  // ① WXML：占位工具的按钮**不得**有 bindtap
  const lines = wxml.split("\n");
  let iPlanned = -1;
  for (let i = 0; i < lines.length; i++){
    if (lines[i].indexOf('wx:if="{{item.planned}}"') >= 0){ iPlanned = i; break; }
  }
  assert(iPlanned >= 0, "工具箱页 WXML 里找不到 `wx:if=\"{{item.planned}}\"` 分支（DoD 66）");
  let iEnd = -1;
  for (let i = iPlanned + 1; i < lines.length; i++){
    if (lines[i].indexOf("</block>") >= 0){ iEnd = i; break; }
  }
  assert(iEnd > iPlanned, "工具箱页 WXML 的占位工具分支没有闭合（DoD 66）");
  for (let i = iPlanned; i <= iEnd; i++){
    assert(lines[i].indexOf("bindtap") < 0,
      "占位工具的分支里出现了 bindtap（第 " + (i + 1) + " 行）→ 占位工具**变得可点** → " +
      "用户点「进入」会进一个没有业务规则的空工具页（DoD 66）");
  }
  // ② JS：`onEnter` / `onSetDefault` 都必须先判「非 live 工具」就 return
  for (const fn of ["onEnter", "onSetDefault"]){
    const body = methodBody(js, fn);
    assert(body, "工具箱页里找不到方法 " + fn + "（DoD 66）");
    assert(/status\s*!==\s*["']live["']/.test(body),
      fn + "() 里没有「非 live 工具直接 return」的守卫 → 占位工具可点 / 可被设为默认（DoD 66）");
  }
});

check("回访引导条：`everAdded ≥ 1` 且未关闭才显示 + 关闭位落**影子键** + 不进台账（DoD 93）", () => {
  const home = stripComments(read("miniprogram/pages/home/index.js"));
  const storageJs = stripComments(read("miniprogram/utils/storage.js"));

  // ① 显示门控：两个条件都要在（缺一个 = 关不掉的横幅 / 从没录入过也来打扰）
  //   ⚠️ **`showFav` 有两处**：data 里的初值（`false`）+ render 里的真实条件 →
  //   必须取**带 `getEverAdded()` 的那次**，否则会拿初值当条件。
  const conds = [];
  const re = /showFav\s*:\s*([^,\n]+)/g;
  let mm;
  while ((mm = re.exec(home))) conds.push(mm[1]);
  assert(conds.some(function(c){ return c.trim() === "false"; }),
    "首页 data 里 `showFav` 的初值应为 false（首帧不显示引导条），实得：" + conds.join(" / "));
  const cond = conds.find(function(c){ return c.indexOf("getEverAdded") >= 0; });
  assert(cond, "首页里找不到带 `getEverAdded()` 的 `showFav` 条件（回访引导条显示门控，DoD 93①）");
  assert(/getEverAdded\(\)\s*>=\s*1/.test(cond),
    "回访引导条的显示条件里缺 `getEverAdded() >= 1`（曾录入过才提示），实际：" + cond);
  assert(cond.indexOf("getFavHintOff()") >= 0,
    "回访引导条的显示条件里缺 `getFavHintOff()`（用户点过 × 就不该再出现），实际：" + cond);

  // ② 点「×」→ 关闭位必须落**偏好影子键**（quiet 写），不写主键
  assert(/favHintOff\s*:\s*true/.test(home),
    "首页里找不到 `favHintOff: true` 的写入（点 × 关闭引导条，DoD 93②）");
  assert(/savePrefsQuiet/.test(home),
    "关闭引导条必须走 `savePrefsQuiet`（影子键 quiet 写）→ 否则会凭空弹「保存失败，请重试」（DoD 93②）");

  // ③ `favHintOff` 是**设备状态**，不得挂到台账对象上（挂上去就会被导出，DoD 93④）
  const onObject = [];
  for (const f of listFiles("miniprogram")){
    if (f.indexOf("miniprogram/cloudfunctions/") === 0) continue;
    if (f.indexOf("miniprogram/tests/") === 0) continue;
    const code = stripComments(read(f));
    if (/\.\s*favHintOff\s*=/.test(code)) onObject.push(f);
  }
  assert(onObject.length === 0,
    "以下文件把 `favHintOff` 挂到了某个对象上 → 它会跟着台账一起被导出（DoD 93④：设备状态不进导出）：\n    - " +
    onObject.join("\n    - "));

  // ④ 影子键里必须有它（否则关闭位存不住，重启后又冒出来）
  assert(/favHintOff/.test(storageJs),
    "storage.js 里没有 `favHintOff` → 关闭位存不住，重启后引导条会重现（DoD 93②）");
});

check("本地数据可恢复性**如实告知**（DoD 61：三件用户必须知道的事都得在**用户可见文案**里）", () => {
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const S = i18n.ns("settings");
  const C = i18n.ns("common");
  const settingsWxml = read("miniprogram/pages/settings/index.wxml");

  // —— ① 导出**只能导出、暂不支持导回** → 设置页「导出数据」行必须写明 ——
  //   ⚠️ **用户对「数据在本地」的唯一安全感来源是导出**；
  //   而「导出不等于能导回」这个事实从没出现在用户可见文案里 → 用户以为「换手机能用」。
  assert(typeof S.exportHint === "string" && S.exportHint.length > 0,
    "i18n 字典里缺 `settings.exportHint`（DoD 61①：导出行必须写明「暂不支持导回」）");
  assert(S.exportHint.indexOf("暂不支持导回") >= 0,
    "`settings.exportHint` 里必须写明「暂不支持导回本应用」，实际：" + JSON.stringify(S.exportHint));
  // ⚠️ **写进字典 ≠ 告知了用户** → 必须真的渲染在导出行下面
  assert(settingsWxml.indexOf("{{L.exportHint}}") >= 0,
    "设置页 WXML 里没有渲染 `{{L.exportHint}}` → 导出行仍然没有如实告知（DoD 61①）");

  // —— ② 微信的「清除缓存」**不会**删除这里的数据（否则用户以为清了其实没清）——
  assert(S.clearHint.indexOf("清除缓存") >= 0 && S.clearHint.indexOf("不会删除") >= 0,
    "`settings.clearHint` 必须写明「微信的『清除缓存』不会删除这里的数据」（DoD 61②），实际：" +
    JSON.stringify(S.clearHint));

  // —— ③ 删除是**单向门**：两个确认框都要写明「不可恢复，也暂时无法从导出的文件找回」——
  for (const pair of [["删除物品的确认框", C.confirmDeleteBody], ["清空全部数据的确认框", C.confirmClearBody]]){
    const label = pair[0], body = pair[1];
    assert(body.indexOf("不可恢复") >= 0,
      label + "必须写明「不可恢复」（DoD 61③），实际：" + JSON.stringify(body));
    assert(body.indexOf("无法从导出的文件找回") >= 0,
      label + "必须写明「也暂时无法从导出的文件找回（v1.0 不支持导入）」（DoD 61③），实际：" +
      JSON.stringify(body));
  }
  // ⚠️ **字典里写了 ≠ 弹给用户了** → 确认框必须真的用那两句
  const detailJs = stripComments(read("miniprogram/pages/detail/index.js"));
  const settingsJs = stripComments(read("miniprogram/pages/settings/index.js"));
  assert(detailJs.indexOf("confirmDeleteBody") >= 0,
    "详情页的删除确认框没有用 `confirmDeleteBody`（DoD 61③：告知文案得真的弹给用户）");
  assert(settingsJs.indexOf("confirmClearBody") >= 0,
    "设置页的清空确认框没有用 `confirmClearBody`（DoD 61③）");

  // ⚠️ **不得用「备份」一词**（PRD DoD 61 注）：v1.0 没有备份功能，用户会以为有。
  //   （只扫**去注释后**的源码 —— `core.js` 的注释里就写着「备份恢复会…」，那是给维护者看的，不是给用户的。）
  const hit = [];
  for (const f of listFiles("miniprogram")){
    if (f.indexOf("miniprogram/cloudfunctions/") === 0) continue;
    if (f.indexOf("miniprogram/tests/") === 0) continue;
    if (stripComments(read(f)).indexOf("备份") >= 0) hit.push(f);
  }
  assert(hit.length === 0,
    "以下文件出现了「备份」一词（v1.0 没有备份功能，用户会以为有，DoD 61 注）：\n    - " +
    hit.join("\n    - "));
});

check("空态三叉文案**逐字对得上**（DoD 55：①带件数 / ②**不带件数** / ③「还没有物品」）", () => {
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const H = i18n.ns("home");

  // ① 「你已经处理掉 N 件物品了」→ **必须带件数**
  assert(H.emptyHandledTitle.indexOf("{n}") >= 0 && H.emptyHandledTitle.indexOf("件") >= 0,
    "「已处理」空态标题必须**带件数**（DoD 55①），实际：" + JSON.stringify(H.emptyHandledTitle));
  // ② 「你删掉物品了」→ **不得带件数**（PRD 注：不得说「你删掉 N 件物品了」）
  assert(H.emptyDeletedTitle.indexOf("{n}") < 0,
    "「你删掉物品了」的标题**不得带件数**（DoD 55②），实际：" + JSON.stringify(H.emptyDeletedTitle));
  assert(H.emptyDeletedTitle.indexOf("删掉") >= 0,
    "「删光了」的空态标题应写明「删掉」，实际：" + JSON.stringify(H.emptyDeletedTitle));
  // ③ 「还没有物品」→ **逐字**（DoD 55③；这句话是「加载态 ≠ 空态」之外最容易被误改的一句）
  assert(H.emptyTitle === "还没有物品",
    "「从未有过物品」的空态标题必须逐字等于「还没有物品」（DoD 55③），实际：" +
    JSON.stringify(H.emptyTitle));
  // ⚠️ **全字典扫一遍**：任何一处出现「删掉 … {n} 件」都是违规措辞
  const bad = [];
  for (const k of Object.keys(i18n.FLAT)){
    const v = String(i18n.FLAT[k]);
    if (/删掉[^，。；]{0,6}\{[^}]+\}/.test(v)) bad.push(k + " = " + v);
  }
  assert(bad.length === 0,
    "以下文案出现了「你删掉 N 件物品了」式的措辞（DoD 55②：删光了的空态**不带件数**）：\n    - " +
    bad.join("\n    - "));
});

check("添加页的录入校验：与原型 doSave() **逐条等价**（归属行 / 优先级 / 同时报错数）+ 文案逐字一致（DoD 4 / 7 / §6.4 · L3 #12）", () => {
  const a = loadMiniPage("pages/add/index.js");
  try{
    const core = require(path.join(MINI, "utils", "core.js"));
    const L = require(path.join(MINI, "i18n", "index.js")).ns("add");
    const today = core.toISO(core.today());
    const tomorrow = core.toISO(core.addDays(core.today(), 1));
    const base = function(patch){
      return Object.assign({
        cat: "c_med", name: "牛奶",
        prod: "", shelfVal: "", shelfUnit: "m",
        openDate: "", openVal: "", openUnit: "m", directExpiry: ""
      }, patch || {});
    };
    const run = function(form){
      a.page.data.form = form;
      a.page.validate();
      return a.page.data.err;
    };

    // ① 一份**合法**的表单必须通过（否则下面的「被拦」就没有对照）
    const okErr = run(base({ prod: today, shelfVal: "6" }));
    assert(Object.keys(okErr).length === 0,
      "合法的「生产日期 + 保质期」应当**通过校验**，实得错误：" + JSON.stringify(okErr));

    // ② 数字范围：0 / -1 / 小数 / >9999 **四个都必须被拦**（PRD DoD 7 / §6.4 / L3 #12）
    //   ⚠️ **提示文案必须按原型逐条对齐**（§6.4 表的「失败提示」列 = 原型 doSave() 的逐条文案）。
    //   ⚠️ **r29 修正判据**（不是改松）：PRD §6.4 要求保质期是「**1–9999 的整数**」，
    //     DoD 7 要求「0 / 负数 / 小数 / >9999 **均被拦截**」——
    //     此前把「0 / -1」判成「**没填**」→ 走半组提示「已选生产日期，请同时填写保质期」→
    //     **用户明明填了 0，界面却说「请填写」** → 反复点输入框也找不到原因。
    //     → 现在 0 / 负数 → 明确的**区间提示**（§6.4 表已登记该文案）；
    //       仍然**必须被拦**（一条都没少拦），只是「为什么被拦」说清楚了。
    const shelfCases = [
      ["0",     L.errShelfRangeLow, "「0」超出 1–9999 区间 → 区间提示"],
      ["-1",    L.errShelfRangeLow, "「-1」超出 1–9999 区间 → 区间提示"],
      ["12.5",  L.errShelfInt,   "小数 → 非整数提示"],
      ["10000", L.errShelfRange, "超上限 → 超范围提示"]
    ];
    for (const c of shelfCases){
      const err = run(base({ prod: today, shelfVal: c[0] }));
      assert(err.shelf === c[1],
        "保质期填「" + c[0] + "」的失败提示不对（" + c[2] + "）：应为 " + c[1] +
        "，实得 " + JSON.stringify(err.shelf) + "（完整 err=" + JSON.stringify(err) + "）");
    }
    // 开封组同理（它是**另一组**，键名不同）
    const openRangeErr = run(base({ openDate: today, openVal: "10000" }));
    assert(openRangeErr.open === L.errOpenRange,
      "开封后期限填「10000」的失败提示应为 " + L.errOpenRange + "，实得 " + JSON.stringify(openRangeErr.open));
    // ⚠️ r29 同上：0 → 区间提示（PRD §6.4 的「1–9999 的整数」），仍然**必须被拦**。
    const openZeroErr = run(base({ openDate: today, openVal: "0" }));
    assert(openZeroErr.open === L.errOpenRangeLow,
      "开封后期限填「0」超出 1–9999 区间 → 区间提示 " + L.errOpenRangeLow + "，实得 " + JSON.stringify(openZeroErr.open));

    // ③ 生产日期不得晚于今天（DoD 4）；且**不得**同时再报「至少填一组」（原型口径，见 ⑤）
    const prodErr = run(base({ prod: tomorrow, shelfVal: "6" }));
    assert(prodErr.prod === L.errProdFuture,
      "生产日期填明天必须被拦且提示「" + L.errProdFuture + "」，实得 " + JSON.stringify(prodErr));
    assert(prodErr.form === undefined,
      "生产日期为未来 + 保质期已填（这一组其实是完整的）→ **不得**再提示「至少填一组」（假报错），实得 " +
      JSON.stringify(prodErr));

    // ③b **同一组只报一条**：「生产日期为未来」**优先于**半组提示（原型是 else-if 链）
    const prodFutureHalf = run(base({ prod: tomorrow }));
    assert(Object.keys(prodFutureHalf).length === 1 && prodFutureHalf.prod === L.errProdFuture,
      "生产日期为未来 + 保质期没填 → **只报一条**（未来日期优先，原型 else-if 链），实得 " +
      JSON.stringify(prodFutureHalf));

    // ④ **归属行**：只填保质期、不填生产日期 → 提示挂在**生产日期行**（err.prod），不是保质期行
    //   ⚠️ 原型 doSave() 是 `errs.prod = "已填写保质期，请同时选择生产日期"`（index.html:2087），
    //   PRD §6.4 表也把它列在**生产日期**行的失败提示里 → 小程序端必须同样挂在 err.prod。
    const half2Err = run(base({ shelfVal: "6" }));
    assert(half2Err.prod === L.errShelfHalf2,
      "只填保质期不填生产日期 → 应提示在**生产日期行**：「" + L.errShelfHalf2 + "」，实得 " +
      JSON.stringify(half2Err));
    assert(half2Err.shelf === undefined,
      "「已填写保质期，请同时选择生产日期」**不得**挂在保质期行（原型挂在生产日期行），实得 " +
      JSON.stringify(half2Err));

    // ⑤ 半组（有日期无期限）→ 提示挂在**保质期行**（原型 errs.shelf）
    const halfErr = run(base({ prod: today }));
    assert(halfErr.shelf === L.errShelfHalf,
      "只填生产日期必须提示「" + L.errShelfHalf + "」（保质期行），实得 " + JSON.stringify(halfErr));

    // ⑥ **两组各自独立** → 生产组与开封组都错时**两条都报**（原型是两条，不是一条）
    const bothErr = run(base({ prod: today, openDate: today }));
    assert(bothErr.shelf === L.errShelfHalf && bothErr.open === L.errOpenHalf,
      "生产组与开封组同时半组时**两条都要报**（原型 doSave() 两组各自独立），实得 " + JSON.stringify(bothErr));

    // ⑦ 三组皆空 → 必须拦（§6.4③）
    const emptyErr = run(base({}));
    assert(emptyErr.form === L.errAllEmpty,
      "三组皆空必须提示「" + L.errAllEmpty + "」，实得 " + JSON.stringify(emptyErr));

    // ⑧ 直填到期日：v1.0 **不做校验**（§6.4 表：输入只能来自有界自绘日历 → 天然合法；
    //    PRD §6.4 注：「该日期不存在」在 v1.0 不可达，不要为它写校验；原型 `doSave()` 也没有这一条）
    //    → 脏值按「**未填**」处理（原型口径）→ 报的是**组级**提示，不是直填专属提示。
    const directErr = run(base({ directExpiry: "2026-02-30" }));
    assert(directErr.direct === undefined,
      "直填到期日在 v1.0 **不得**有专属失败提示（§6.4：输入只能来自自绘日历 → 天然合法），实得 " +
      JSON.stringify(directErr));
    assert(directErr.form === L.errAllEmpty,
      "直填到期日是脏值 → 按「未填」处理 → 应报「至少填一组」（原型口径），实得 " + JSON.stringify(directErr));

    // ⑨ 名称 1–30 字（§6.4）
    const longName = new Array(31 + 1).join("字");
    const nameErr = run(base({ prod: today, shelfVal: "6", name: longName }));
    assert(nameErr.name === L.errNameLong,
      "名称 31 字必须提示「" + L.errNameLong + "」，实得 " + JSON.stringify(nameErr));

    // ⑩ **文案逐字对齐原型**：§6.4 表的「失败提示」列 = 原型 doSave() 里逐条的错误文案，
    //   三处必须逐字一致（PRD §6.4 注）→ 小程序端每一条都要能在原型里**找到同一句**。
    //   ⚠️ `errDirectInvalid` 不在其中：原型侧直填值只能来自自绘日历 → **没有**这条提示（v1.0 不可达），
    //   §6.4 表也明写「该日期不存在」在 v1.0 不要写校验 → 小程序端同样**不弹**它（见 ⑧）。
    const proto = fs.readFileSync(path.join(ROOT, "prototype", "index.html"), "utf8");
    const pairs = [
      ["errCat", L.errCat], ["errName", L.errName], ["errNameLong", L.errNameLong],
      ["errProdFuture", L.errProdFuture], ["errShelfHalf", L.errShelfHalf],
      ["errShelfHalf2", L.errShelfHalf2], ["errShelfInt", L.errShelfInt],
      ["errShelfRange", L.errShelfRange], ["errOpenFuture", L.errOpenFuture],
      ["errOpenHalf", L.errOpenHalf], ["errOpenHalf2", L.errOpenHalf2],
      ["errOpenInt", L.errOpenInt], ["errOpenRange", L.errOpenRange],
      // ⚠️ r29 新增两条（区间下界提示：0 / 负数）—— 必须同样受「三处逐字一致」守卫。
      ["errShelfRangeLow", L.errShelfRangeLow], ["errOpenRangeLow", L.errOpenRangeLow],
      ["errAllEmpty", L.errAllEmpty]
    ];
    for (const p of pairs){
      assert(proto.indexOf('"' + p[1] + '"') >= 0,
        "小程序端的「" + p[0] + "」文案与原型 doSave() **不逐字一致**：" + JSON.stringify(p[1]) +
        "（§6.4：三处必须逐字一致）");
    }

    // ⑪ **落盘归一化**：非法值一律按「未填」落盘（原型 `doSave()`：
    //     `shelfVal: hasShelfVal ? sv : ""` / `openVal: hasOpenVal ? ov : ""` /
    //     `directExpiry: hasDirect ? f.directExpiry : ""`）
    //   ⚠️ **必须驱动真实保存路径再回读台账** —— 只读源码不算数（改了落盘那一行，源码里照样"看着对"）。
    //   ⚠️ **`storage.commit` 真实实现返回 Promise** → `onSave` 的 `.then` 在**微任务**里才跑 →
    //      同步断言结束时 `dispose()` 已把全局还原 → 那条微任务再跑就会撞上「wx 未定义」而**崩掉整个闸门**
    //      （实测踩过：变异闸基线直接红，堆栈指向 add/index.js 的 `wx.showToast`）。
    //      → 这里把 `commit` 换成**同步 thenable**（`apply` 体照旧真实执行），让保存链在断言内跑完。
    const storageMod = require(path.join(MINI, "utils", "storage.js"));
    const realCommit = storageMod.commit;
    storageMod.commit = function(apply, okMsg){
      const r = apply();                       // ⚠️ 真实执行（改内存 + 落盘）
      return { then: function(fn){ fn(r); return this; } };
    };
    try{
      a.core.setDB({
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: false, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_med", name: "药品", def: true, order: 3 }], items: []
      });
      // ⚠️ **r29 修正路径**（意图不变，断言更准）：「0 / 负数」现在在**校验层**就被拦
      //    （PRD §6.4 的「1–9999 的整数」+ DoD 7「0 / 负数 / 小数 / >9999 均被拦截」）→
      //    用户自己填的 0 **到不了落盘层** → 原来的「填 0 → 落盘为空」这条路径**不存在了**。
      //    → 拆成两条：① 填 0 → **必须被拦**（台账不得新增物品）；
      //           ② 落盘归一化 → 改用**能穿过校验的脏值**（直填非法日期 `2026-02-30`：
      //              直填组 v1.0 **不做校验** → 它是唯一能到达落盘层的脏值路径）。
      a.page.data.form = base({ prod: today, shelfVal: "6", openVal: "0", directExpiry: "2026-02-30" });
      a.page.onSave();
      assert(!(a.core.getDB().items || [])[0],
        "开封后期限填「0」必须在校验层被拦（§6.4：1–9999 的整数）→ 台账**不得**新增物品");
      a.page.data.form = base({ prod: today, shelfVal: "6", openVal: "", directExpiry: "2026-02-30" });
      a.page.onSave();
      const saved = (a.core.getDB().items || [])[0];
      assert(saved, "保存后台账里应当有一件物品（判据可能空转 → 防恒真）");
      assert(saved.directExpiry === "",
        "直填脏值「2026-02-30」**不得落盘**（原型：按「未填」存空串），实得 " +
        JSON.stringify(saved.directExpiry));
      assert(saved.openVal === "",
        "未填的开封后期限不得落盘任何值（原型：`hasOpenVal ? ov : \"\"`），实得 " +
        JSON.stringify(saved.openVal));
      assert(saved.shelfVal === 6,
        "合法的保质期应当原样落盘，实得 " + JSON.stringify(saved.shelfVal));
    } finally {
      storageMod.commit = realCommit;     // ⚠️ 必须还原：后面的断言要跑真实的 commit
    }
  } finally { a.dispose(); }
});

/* ============================================================ 连续录入模式（DoD 41 / 49）
 *
 * ⚠️ **为什么补这一段**：**连续录入模式**是 PRD §3.1 写死的行为（默认开）——
 *   保存后停留添加页 / 预填上次分类 / **保质期只给建议不自动填** / 建议**按分类取** /
 *   超过 30 天不展示 / 提供「完成并返回首页」出口 / **编辑态不走连续录入**。
 *   原型侧有守卫，但原型跑的是 **H5 那套渲染栈** → **结构上守不到小程序端**
 *   （小程序端是另一套 Page 生命周期 + WXML 渲染）→ 目标端必须自己守。
 *   ⚠️ 实测抓到的**真实缺口**：「完成并返回首页」出口在小程序端只判了 `!editing`，
 *   **没判连续录入模式** → 模式关着时仍显示一个「唯一的离开路径」按钮（原型不显示）。
 * ============================================================ */
check("连续录入模式：保存后**停留添加页** / 预填分类 / **只给建议不自动填** / 建议**按分类取** / 出口显隐（DoD 41 / 49 · §3.1 / §5.2 F2.5）", () => {
  const core = require(path.join(MINI, "utils", "core.js"));
  const DAY = 86400000;
  const baseDb = function(over){
    return Object.assign({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_med", name: "药品", def: true, order: 3 },
                   { id: "c_cos", name: "化妆品", def: true, order: 1 }],
      lastCategory: "c_cos", lastShelfByCat: {}, items: []
    }, over || {});
  };
  const formOf = function(patch){
    return Object.assign({
      cat: "c_med", name: "牛奶",
      prod: "", shelfVal: "", shelfUnit: "m",
      openDate: "", openVal: "", openUnit: "m", directExpiry: ""
    }, patch || {});
  };
  /**
   * 起一个添加页实例 → `init()` → 交给 `fn` 驱动 → 返回结果。
   * ⚠️ `loadMiniPage` 的 `ready` 是**可手动 flush 的同步 thenable** → `resolveReady()` 才跑 `init()`。
   */
  const openAdd = function(db, query, fn){
    const a = loadMiniPage("pages/add/index.js");
    try{
      a.core.setDB(db);
      a.page.onLoad(query || {});
      a.resolveReady();
      return fn ? fn(a) : { data: a.page.data, actions: a.actions };
    } finally { a.dispose(); }
  };
  /**
   * 走一遍真实保存路径，返回「跳了哪 / 弹了什么 / 表单剩什么」。
   * ⚠️ `storage.commit` 真实实现返回 **Promise** → 页面的 `.then` 在**微任务**里跑 →
   *    同步断言结束时 globals 已还原 → 那条微任务会撞上「wx 未定义」而**崩掉整个闸门**
   *    → 换成**同步 thenable**（`apply` 体照旧真实执行 → 台账与 `lastShelfByCat` 都会真更新）。
   */
  const saveFlow = function(db, query, form){
    const a = loadMiniPage("pages/add/index.js");
    const storageMod = require(path.join(MINI, "utils", "storage.js"));
    const realCommit = storageMod.commit;
    storageMod.commit = function(apply, okMsg){
      const r = apply();
      return { then: function(fn){ fn(r); return this; } };
    };
    try{
      a.core.setDB(db);
      a.page.onLoad(query || {});
      a.resolveReady();
      a.page.data.form = form;
      a.page.onSave();
      return {
        data: a.page.data,
        toasts: a.actions.filter(function(x){ return x.kind === "toast"; })
                        .map(function(x){ return x.payload && x.payload.title; }),
        tabs: a.actions.filter(function(x){ return x.kind === "switchTab"; })
                       .map(function(x){ return x.url; })
      };
    } finally {
      storageMod.commit = realCommit;
      a.dispose();
    }
  };

  const today = core.toISO(core.today());

  // ① 连续录入模式**开** + 非编辑态 → 停留添加页 + 预填分类 + 清空「这一件」的字段 + 只给建议
  const r1 = saveFlow(baseDb({ continuousMode: true }), {}, formOf({ prod: today, shelfVal: "6" }));
  assert(r1.tabs.length === 0,
    "连续录入模式开启时保存后**不得跳回首页**（§3.1 / DoD 41），实得跳转到 " + JSON.stringify(r1.tabs));
  assert(r1.toasts.indexOf("已保存，继续录入下一件") >= 0,
    "连续录入模式下的成功提示应为「已保存，继续录入下一件」（§5.2 F2.5），实得 " + JSON.stringify(r1.toasts));
  assert(r1.data.form.name === "" && r1.data.form.prod === "" && r1.data.form.shelfVal === "" &&
         r1.data.form.openDate === "" && r1.data.form.openVal === "",
    "连续录入保存后必须**清空名称 / 生产日期 / 保质期 / 开封信息**（§3.1），实得 " + JSON.stringify(r1.data.form));
  assert(r1.data.form.cat === "c_med",
    "连续录入保存后必须**预填上次的分类**（§3.1），实得 " + JSON.stringify(r1.data.form.cat));
  assert(r1.data.form.shelfVal === "",
    "**保质期不得自动填入**（§16.1「不提供保质期默认值」）—— 只给来源可见的建议");
  assert(r1.data.suggestText && r1.data.suggestText.indexOf("牛奶") >= 0,
    "连续录入后的保质期建议必须**来源可见**（含来源物品名「牛奶」），实得 " + JSON.stringify(r1.data.suggestText));

  // ② 连续录入模式**关** → 照常回首页
  const r2 = saveFlow(baseDb({ continuousMode: false }), {}, formOf({ prod: today, shelfVal: "6" }));
  assert(r2.tabs.length === 1 && r2.tabs[0] === "/pages/home/index",
    "连续录入模式关闭时保存后必须**回到首页**，实得 " + JSON.stringify(r2.tabs));
  assert(r2.toasts.indexOf("已保存") >= 0,
    "连续录入模式关闭时的提示应为「已保存」，实得 " + JSON.stringify(r2.toasts));

  // ③ **编辑态不走连续录入**（§3.1 注：编辑保存后照常返回首页）
  const db3 = baseDb({ continuousMode: true, items: [{
    id: "i_edit", name: "牛奶", cat: "c_med", prod: today, shelfVal: 6, shelfUnit: "m",
    openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
    createdAt: 1792563514377, ackAt: null, handledAt: null, alerted: ""
  }] });
  const r3 = saveFlow(db3, { id: "i_edit" }, formOf({ prod: today, shelfVal: "6" }));
  assert(r3.tabs.length === 1 && r3.tabs[0] === "/pages/home/index",
    "**编辑态不走连续录入**（§3.1 注）—— 编辑保存后照常返回首页，实得 " + JSON.stringify(r3.tabs));

  // ④ 建议**必须按分类取**（DoD 49）：c_cos 下不得拿到 c_med 的建议
  const db4 = baseDb({ lastShelfByCat: { c_med: { v: 6, u: "m", at: Date.now(), name: "牛奶" } } });
  const sOther = openAdd(db4, {}, function(a){
    a.page.data.form.cat = "c_cos";
    a.page.renderSuggest();
    return a.page.data.suggestText;
  });
  assert(sOther === "",
    "建议**必须按分类取**（DoD 49 / §3.1）：在 c_cos 下不得给出 c_med 的建议，实得 " + JSON.stringify(sOther));
  const sSame = openAdd(db4, {}, function(a){
    a.page.data.form.cat = "c_med";
    a.page.renderSuggest();
    return a.page.data.suggestText;
  });
  assert(sSame && sSame.indexOf("牛奶") >= 0,
    "同一分类下必须给出建议（来源可见），实得 " + JSON.stringify(sSame));

  // ⑤ 建议**超过 30 天不再展示**（§5.2 F2.5）
  const db5 = baseDb({ lastShelfByCat: { c_med: { v: 6, u: "m", at: Date.now() - 31 * DAY, name: "牛奶" } } });
  const sOld = openAdd(db5, {}, function(a){
    a.page.data.form.cat = "c_med";
    a.page.renderSuggest();
    return a.page.data.suggestText;
  });
  assert(sOld === "",
    "超过 30 天的建议**不得展示**（§5.2 F2.5），实得 " + JSON.stringify(sOld));

  // ⑥ 「完成并返回首页」出口的**显隐**：模式关着时不得显示（原型：`!editing && DB.continuousMode !== false`）
  const cmOn = openAdd(baseDb({ continuousMode: true }), {}, function(a){ return a.page.data.continuousMode; });
  const cmOff = openAdd(baseDb({ continuousMode: false }), {}, function(a){ return a.page.data.continuousMode; });
  assert(cmOn === true && cmOff === false,
    "页面的连续录入模式状态必须与 DB 一致（出口显隐的依据），实得 on=" + JSON.stringify(cmOn) +
    " off=" + JSON.stringify(cmOff));
  const wxml = read("miniprogram/pages/add/index.wxml");
  assert(/wx:if="\{\{!editing && continuousMode\}\}"/.test(wxml),
    "「完成并返回首页」出口必须**同时**受 `!editing` 与 `continuousMode` 控制" +
    "（§3.1：它是**连续录入时唯一的离开路径**，模式关着时不该出现）");
});

/* ============================================================ 首页的「其中 N 件按开封后期限计算」（DoD 85）
 *
 * ⚠️ **这是本轮抓到的第二个真实实现缺口**：PRD §16.2 #18 / §8.3 / DoD 85 写死
 *   「存在按开封后期限计的物品时，首页统计区下方**必须**出现「其中 N 件按**开封后期限**计算」」，
 *   原型有（`.statnote`），**小程序端既没有字典也没有渲染** → 用户看不到这个口径说明。
 * ⚠️ **DoD 85② 是数字判据**：写死一个 N 只能验「这行字存在」，验不了「它说的是不是真的那个数」
 *   → 断言必须把 N 与**列表里「开封后倒计时」的卡片数**对上。
 * ============================================================ */
check("首页必须说明「按开封后期限计算」的件数，且 N 与列表口径一致（DoD 85 · §16.2 #18 / §8.3）", () => {
  const h = loadMiniPage("pages/home/index.js");
  try{
    const core = require(path.join(MINI, "utils", "core.js"));
    const L = require(path.join(MINI, "i18n", "index.js")).ns("home");
    const base = function(items){
      return {
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_med", name: "药品", def: true, order: 3 },
                     { id: "c_cos", name: "化妆品", def: true, order: 1 },
                     { id: "c_food", name: "食品", def: true, order: 2 }],
        lastCategory: null, lastShelfByCat: {}, items: items || []
      };
    };
    const days = function(n){ return core.toISO(core.addDays(core.today(), n)); };
    // ⚠️ **必须造出「N = 3 / 2 / 1 / 0」四种情形** —— 写死一个 N 的话，
    //   「这行字存在」能验过、但「它说的是不是真的那个数」验不了（DoD 85②）。
    //   开封组更早 → 算开封后倒计时；保质期更早 → 不算；没有期限 → 日期无效。
    const openBased = function(id, name, cat){
      return { id: id, name: name, cat: cat, prod: days(-700), shelfVal:3, shelfUnit:"y",
               openDate: days(-30), openVal:6, openUnit:"m", directExpiry:"", note:"",
               createdAt: 1792563514377 };
    };
    const shelfBased = function(id, name, cat){
      return { id: id, name: name, cat: cat, prod: days(-1), shelfVal:30, shelfUnit:"d",
               openDate: days(-1), openVal:6, openUnit:"m", directExpiry:"", note:"",
               createdAt: 1792563514378 };
    };
    const lazy = function(id, name, cat){
      return { id: id, name: name, cat: cat, prod:"", shelfVal:"", shelfUnit:"m", openDate:"",
               openVal:"", openUnit:"m", directExpiry:"", note:"", createdAt: 1792563514379 };
    };
    const items = [
      openBased("ob1", "面霜A", "c_cos"), openBased("ob2", "面霜B", "c_cos"),
      openBased("ob3", "面霜C", "c_med"), shelfBased("sb1", "牛奶D", "c_med"),
      shelfBased("sb2", "牛奶E", "c_food"), lazy("lz1", "惰性F", "c_food")
    ];
    h.page.onLoad();
    h.core.setDB(base(items));
    h.page.render();

    /** 这行的 N（从渲染出来的文字里抠出来）与列表卡片数。 */
    const readNote = function(){
      const note = String(h.page.data.openNote || "");
      const m = /其中\s*(\d+)\s*件按/.exec(note);
      const cards = (h.page.data.list || []).filter(function(x){ return x.source === L.sourceOpen; }).length;
      return { note: note, n: m ? Number(m[1]) : null, cards: cards };
    };
    /** 断言当前这行：N 必须是真数字、且等于卡片数（可选再钉一个期望值）。 */
    const checkNote = function(want){
      const r = readNote();
      assert(r.n !== null, "「其中 N 件」里的 N 必须是渲染出来的数字，实得 " + JSON.stringify(r.note));
      assert(r.n === r.cards,
        "N(" + r.n + ") 必须等于列表里「开封后倒计时」的卡片数(" + r.cards + ")，实得 " + JSON.stringify(r.note));
      if (want !== undefined) assert(r.n === want,
        "该场景下 N 必须是 " + want + "，实得 " + JSON.stringify(r.note));
      return r;
    };

    // ① 「全部」：3 件按开封后期限算 → N=3
    const r1 = checkNote(3);
    assert(r1.note === "其中 3 件按开封后期限计算",
      "首页必须出现「其中 N 件按开封后期限计算」，实得 " + JSON.stringify(r1.note));

    // ② 分类筛选联动：切到 c_cos → N=2（**N 必须跟着筛选变** → 写死一个 N 骗不过去）
    h.page.catFilter = "c_cos";
    h.page.render();
    checkNote(2);

    // ③ 再切到 c_med → N=1
    h.page.catFilter = "c_med";
    h.page.render();
    checkNote(1);

    // ④ N=0 时不得出现这行（切到 c_food：两件都不是开封后算的）
    h.page.catFilter = "c_food";
    h.page.render();
    assert(!h.page.data.openNote,
      "N=0 时不得出现「其中 N 件按开封后期限计算」，实得 " + JSON.stringify(h.page.data.openNote));

    // ⑤ WXML 必须真的渲染它（**字典里有 ≠ 用户看得见**）
    const wxml = read("miniprogram/pages/home/index.wxml");
    assert(/class="statnote"[^>]*wx:if="\{\{openNote\}\}"/.test(wxml),
      "首页 WXML 必须渲染「其中 N 件按开封后期限计算」（字典里有 ≠ 用户看得见）");
  } finally { h.dispose(); }
});

/* ============================================================ 详情页过期文案「三处一致」（DoD 25 / §5.3）
 *
 * ⚠️ **这是本轮抓到的第三个真实实现缺口**：PRD DoD 25② 明写「详情页**副标题** = `已过期 3 天`」，
 *   §5.3 还写「靠**中心文案**『已过期 N 天』区分（已过期 = 0% 空环）」，
 *   原型有（`renderDetail` 的 `.in .cap` = L1 `fmtRemain(it.days)`），
 *   **小程序端整行缺失**（既没有字典、也没有渲染）→ 用户看不到这句口径说明。
 *
 * ⚠️ **DoD 25 是「三处数量必须一致」**（列表卡 / 详情页副标题 / 详情页大数字，都是 3），
 *   并且写死「**出现第四种措辞即判不通过**」→ 断言必须**逐字**比，
 *   只判「有一行字存在」等于没判。
 * ⚠️ **等价判据照抄参照实现（L1 `fmtRemain`）**：页面层**不渲染 L1 的中文字符串**
 *   （页面层不 require L1 的中文字面量）→ 只能用 i18n 字典重建 → 于是必须**逐条比对**才算数。
 *   ⚠️ **空格也在规格里**（原型 = `"已过期 " + n + " 天"`）→ 少一个空格就是「第四种措辞」。
 * ============================================================ */
check("详情页副标题与原型 L1 `fmtRemain` 逐条等价，且过期文案三处数量一致（DoD 25 / §5.3）", () => {
  const core = require(path.join(MINI, "utils", "core.js"));
  const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
  const dbWith = function(item){
    return {
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_med", name: "药品", def: true, order: 3 }],
      lastCategory: null, lastShelfByCat: {}, items: [item]
    };
  };
  /** 生产日期 = 今天 + prodOffset、保质期 shelfVal 天 → 到期日 = 今天 + (prodOffset + shelfVal)。 */
  const mkItem = function(id, name, prodOffset, shelfVal){
    return { id: id, name: name, cat: "c_med", prod: dayISO(prodOffset), shelfVal: shelfVal,
             shelfUnit: "d", openDate: "", openVal: "", openUnit: "m", directExpiry: "",
             note: "", createdAt: 1792563514377 };
  };
  const expiredItem = mkItem("x1", "过期牛奶", -30, 27);        // 到期日 = 今天 -3 天
  const dueTodayItem = mkItem("x2", "今天到期牛奶", -10, 10);   // 到期日 = 今天
  const invalidItem = { id: "x3", name: "惰性物品", cat: "c_med", prod: "", shelfVal: "",
                        shelfUnit: "d", openDate: "", openVal: "", openUnit: "m",
                        directExpiry: "", note: "", createdAt: 1792563514377 };

  // ① 列表卡（首页）必须是「3天前」（DoD 25①）
  const hm = loadMiniPage("pages/home/index.js");
  let card = null;
  try{
    hm.page.onLoad();
    hm.core.setDB(dbWith(expiredItem));
    hm.page.render();
    const list = hm.page.data.list || [];
    assert(list.length === 1, "首页列表应恰好有 1 件，实得 " + list.length + "（判据可能已空转）");
    card = list[0];
    assert(card.num === "3" && card.unit === "天前",
      "列表卡过期文案必须是「3天前」，实得 " + card.num + card.unit + "（DoD 25①）");
  } finally { hm.dispose(); }

  // ② 详情页：副标题 + 大数字（DoD 25②③）
  const dm = loadMiniPage("pages/detail/index.js");
  try{
    dm.page.onLoad({ id: "x1" });
    dm.core.setDB(dbWith(expiredItem));
    dm.resolveReady();
    assert(dm.page.data.sub === "已过期 3 天",
      "详情页副标题必须是「已过期 3 天」，实得 " + JSON.stringify(dm.page.data.sub) + "（DoD 25②）");
    assert(dm.page.data.num === "3" && dm.page.data.unit === "天前",
      "详情页大数字必须是「3天前」，实得 " + dm.page.data.num + dm.page.data.unit + "（DoD 25③）");

    // ③ 三处数量必须一致（都是 3）
    const m = /(\d+)/.exec(dm.page.data.sub || "");
    assert(m && Number(m[1]) === Number(card.num) && Number(card.num) === 3,
      "DoD 25：三处数量必须一致（列表卡 " + card.num + " / 大数字 " + dm.page.data.num +
      " / 副标题 " + dm.page.data.sub + "）");

    // ④ **逐条等价**：副标题口径必须与原型 L1 `fmtRemain` 相同（出现第四种措辞即判不通过）
    const fmt = require(path.join(MINI, "utils", "format.js"));
    const U = require(path.join(MINI, "i18n", "index.js")).ns("unit");
    for (const d of [-3, -1, 0, 1, 2, 29, 30, 364, 365, 366, 375, 400, 730, 1095, null, undefined]){
      const mine = fmt.remainSub(d, U);
      const ref = core.fmtRemain(d);
      assert(mine === ref,
        "详情页副标题口径必须与原型 L1 `fmtRemain` 逐条一致：剩余 " + d + " 天时，小程序端=" +
        JSON.stringify(mine) + "、原型=" + JSON.stringify(ref) + "（DoD 25）");
    }

    // ⑤ 今天到期：中心文案必须是「今天到期」，环形 0%（§5.3）
    dm.page.itemId = "x2";
    dm.core.setDB(dbWith(dueTodayItem));
    dm.page.render();
    assert(dm.page.data.sub === "今天到期",
      "今天到期时中心文案必须是「今天到期」，实得 " + JSON.stringify(dm.page.data.sub) + "（§5.3）");
    assert(dm.page.data.pct === 0,
      "今天到期时环形必须是 0%，实得 " + dm.page.data.pct + "（§5.3）");

    // ⑥ 日期无效：详情页显示「日期无效」（DoD 24）
    dm.page.itemId = "x3";
    dm.core.setDB(dbWith(invalidItem));
    dm.page.render();
    assert(dm.page.data.sub === "日期无效",
      "到期日无效时详情页必须显示「日期无效」，实得 " + JSON.stringify(dm.page.data.sub) + "（DoD 24）");
  } finally { dm.dispose(); }

  // ⑦ WXML 必须真的渲染它（**字典里有 ≠ 用户看得见**）
  const wxml = read("miniprogram/pages/detail/index.wxml");
  assert(/class="ring-sub"[^>]*>\{\{sub\}\}/.test(wxml),
    "详情页 WXML 必须渲染副标题（字典里有 ≠ 用户看得见）");
});

/* ============================================================ 详情页环形进度语义（DoD 40 / §5.3）
 *
 * ⚠️ **为什么必须是「运行时守卫」**：原型侧的环形断言跑的是 **SVG 的 `stroke-dashoffset`**，
 *   小程序端是 **`<canvas type="2d">`**（§14.4 硬要求）→
 *   **源端的断言结构上就覆盖不到这一侧** → 只能 stub 宿主 → 驱动真实页面代码 →
 *   看它**真的画出了什么**（弧的角度 + 画的颜色 + 轨道在不在）。
 *
 * ⚠️ **规格（§5.3 / DoD 40）**：
 *   - 环形语义 = `pct = clamp(remainingDays / 365, 0, 1)`；
 *   - **已过期 = 0% 空环**，靠**环形色（红）**区分（**不靠弧长**）；
 *   - **剩余 ≥ 365 天 = 一律满环**（1 年与 5 年视觉等价 —— v1.0 已知取舍，§16.2 #11）；
 *   - 环色随状态：已到期红 `#C0392B` / 即将到期琥珀 `#96601C` / 时间充足绿 `#2E6B4E`。
 * ============================================================ */
check("详情页环形进度：pct 口径 / 环色随状态 / 真的画出来了（DoD 40 / §5.3 环形语义）", () => {
  const dm = loadMiniPage("pages/detail/index.js");
  try{
    const core = dm.core;
    const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
    const dbWith = function(item){
      return {
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_med", name: "药品", def: true, order: 3 }],
        lastCategory: null, lastShelfByCat: {}, items: [item]
      };
    };
    const mkItem = function(id, name, prodOffset, shelfVal){
      return { id: id, name: name, cat: "c_med", prod: dayISO(prodOffset), shelfVal: shelfVal,
               shelfUnit: "d", openDate: "", openVal: "", openUnit: "m", directExpiry: "",
               note: "", createdAt: 1792563514377 };
    };
    const TAU = Math.PI * 2;
    /** 渲染一件物品 → 返回 {pct, color, 轨道弧, 进度弧}。 */
    const draw = function(id, item){
      dm.page.itemId = id;
      dm.core.setDB(dbWith(item));
      dm.page.render();
      const arcs = dm.actions.filter(function(a){ return a.kind === "arc"; });
      return { pct: dm.page.data.pct, color: dm.page.data.ringColor,
               track: arcs[arcs.length - 2], progress: arcs[arcs.length - 1], n: arcs.length };
    };
    /** 弧的「可见比例」= 扫过角 / 2π。 */
    const frac = function(a){ return a ? (a.to - a.from) / TAU : null; };
    /** 断言「画出来的进度弧」必须与 pct 一致，且用的就是 ringColor。 */
    const assertDrawn = function(r, wantPct, label){
      assert(r.progress, label + "：根本没有画进度弧（canvas 桩里一段 arc 都没有）→ 判据已空转");
      assert(Math.abs(frac(r.progress) - wantPct) < 1e-9,
        label + "：画出来的弧是 " + frac(r.progress) + " 圈，与口径 " + wantPct + " 不一致" +
        "（**数据对 ≠ 画出来对**：环形语义必须真的画对，§5.3）");
      assert(r.progress.strokeStyle === r.color,
        label + "：画出来的弧用的是 " + r.progress.strokeStyle + "，而环色是 " + r.color +
        "（颜色必须真的用到画布上，不能只 setData 一个没人看的字段）");
    };

    // ① **已过期 = 0% 空环 + 环色红**（§5.3①：靠**环形色（红）**区分，**不靠弧长**）
    const e = draw("r1", mkItem("r1", "过期牛奶", -30, 27));       // 剩余 -3 天
    assert(e.pct === 0, "已过期物品的环形必须是 0%（空环），实得 " + e.pct + "（§5.3）");
    assert(e.color === "#C0392B", "已过期物品的环色必须是红 #C0392B，实得 " + e.color + "（DoD 40）");
    assertDrawn(e, 0, "已过期物品");

    // ② **即将到期**（剩余 3 天 ≤ 阈值 7）→ 琥珀环 + pct = 3/365
    const x = draw("r2", mkItem("r2", "临期牛奶", -10, 13));       // 剩余 3 天
    assert(x.pct === 3 / 365, "即将到期物品的环形必须是 3/365，实得 " + x.pct + "（§5.3：pct = 剩余/365）");
    assert(x.color === "#96601C", "即将到期物品的环色必须是琥珀 #96601C，实得 " + x.color + "（DoD 40）");
    assertDrawn(x, 3 / 365, "即将到期物品");

    // ③ **时间充足**（剩余 30 天）→ 绿环 + pct = 30/365
    const n = draw("r3", mkItem("r3", "牛奶", -10, 40));           // 剩余 30 天
    assert(n.pct === 30 / 365, "时间充足物品的环形必须是 30/365，实得 " + n.pct + "（§5.3）");
    assert(n.color === "#2E6B4E", "时间充足物品的环色必须是绿 #2E6B4E，实得 " + n.color + "（DoD 40）");
    assertDrawn(n, 30 / 365, "时间充足物品");

    // ④ **剩余 ≥ 365 天 = 一律满环**（v1.0 已知取舍，§16.2 #11）
    const y = draw("r4", mkItem("r4", "陈年蜂蜜", -10, 410));       // 剩余 400 天
    assert(y.pct === 1, "剩余 ≥365 天的物品必须是满环（pct = 1），实得 " + y.pct + "（§5.3②）");
    assertDrawn(y, 1, "剩余 400 天");

    // ⑤ **必须 clamp**：剩余 1000 天也不许超过满环（pct ≤ 1）
    const z = draw("r5", mkItem("r5", "老陈醋", -10, 1010));       // 剩余 1000 天
    assert(z.pct === 1, "剩余 1000 天的环形仍必须 clamp 到 1，实得 " + z.pct + "（§5.3：pct = clamp(…, 0, 1)）");
    assertDrawn(z, 1, "剩余 1000 天");

    // ⑥ **日期无效** → 0% 空环 + 中性灰
    //   ⚠️ **这里与原型有一处「有意分歧」**：原型的环色是 `expired ? 红 : expiring ? 琥珀 : 绿`
    //   —— `invalid` 落到 fallthrough 的**绿**；但 PRD §5.2 把「日期无效」定为
    //   **「不是状态枚举值的叠加标记」**（不属于已到期/即将到期/时间充足任一态）→
    //   绿色会读成「时间充足」→ 小程序端用**中性灰 #5E6E65**（与列表卡 `.num.invalid` 同色）。
    //   ⚠️ **这条分歧必须被断言钉住**，否则它就是「没人管的口径漂移」。
    const inv = { id: "r6", name: "惰性物品", cat: "c_med", prod: "", shelfVal: "",
                  shelfUnit: "d", openDate: "", openVal: "", openUnit: "m",
                  directExpiry: "", note: "", createdAt: 1792563514377 };
    const v = draw("r6", inv);
    assert(v.pct === 0, "日期无效的物品环形必须是 0%，实得 " + v.pct + "（DoD 24）");
    assert(v.color === "#5E6E65",
      "日期无效的物品环色必须是中性灰 #5E6E65（**有意分歧**：原型 fallthrough 成绿，"+
      "而 PRD §5.2 把 invalid 定为「非状态枚举值」），实得 " + v.color);
    assertDrawn(v, 0, "日期无效物品");

    // ⑦ **轨道必须画出来**（满环参照）→ 没有轨道就没有「余量」的可视基准
    assert(e.track && Math.abs(frac(e.track) - 1) < 1e-9,
      "环形必须先画一条满环轨道（参照底），实得 " + (e.track ? frac(e.track) : null) + " 圈");
    assert(e.track.strokeStyle === "#EEF2EF",
      "轨道色必须是中性底 #EEF2EF（不得与进度弧同色，否则看不出余量），实得 " + e.track.strokeStyle);
  } finally { dm.dispose(); }
});

/* ============================================================ 首页三张统计卡：数字 ≡ 口径 + 随分类筛选联动（DoD 1）
 *
 * ⚠️ **为什么原型侧那条断言覆盖不到这一侧**：原型读的是 **H5 渲染出来的 DOM 文本**
 *   （`class="n num…"` 里的数字）；小程序端是 **setData 出来的 `stats` 数组** →
 *   **源端结构上就覆盖不到** → 必须在目标端另配**运行时守卫**（stub 宿主 → 驱动真实页面代码）。
 *
 * ⚠️ **口径照抄参照实现**（原型 `renderHome` 的 `statCount(UI.catFilter, status)`
 *   + selfcheck 里 DoD 1 那条的三段判据）：
 *   ① 三张卡的**渲染数字**必须等于 `statCount(catFilter, status)`；
 *   ② **随分类筛选联动**（切分类 → 三张卡跟着变）；
 *   ③ 筛选后「三张卡之和 === 该分类下的物品数」（与列表口径一致）。
 *   ⚠️ **点状态卡（状态筛选）不得改变三张卡的数字** —— 原型的卡片只吃 `catFilter`，
 *      状态筛选只筛列表；卡片数字不变，用户才能拿卡片当对照。
 * ============================================================ */
check("首页三张统计卡：渲染数字 ≡ 口径，且随分类筛选联动（DoD 1）", () => {
  const hm = loadMiniPage("pages/home/index.js");
  try{
    const core = hm.core;
    const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
    const baseDb = function(items){
      return {
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_med", name: "药品", def: true, order: 3 },
                     { id: "c_cos", name: "化妆品", def: true, order: 1 },
                     { id: "c_food", name: "食品", def: true, order: 2 }],
        lastCategory: null, lastShelfByCat: {}, items: items || []
      };
    };
    /** 生产日期 = 今天 -30、保质期 shelfVal 天 → 到期日 = 今天 + (shelfVal - 30)。 */
    const mkItem = function(id, name, cat, shelfVal){
      return { id: id, name: name, cat: cat, prod: dayISO(-30), shelfVal: shelfVal,
               shelfUnit: "d", openDate: "", openVal: "", openUnit: "m", directExpiry: "",
               note: "", createdAt: 1792563514377 };
    };
    /** 渲染后的三张卡数字（顺序固定：已到期 / 即将到期 / 时间充足）。 */
    const cardNums = function(){ return (hm.page.data.stats || []).map(function(s){ return Number(s.n); }); };
    /** 断言三张卡 ≡ statCount 口径；可选再钉一个期望值。 */
    const checkCards = function(cat, want, label){
      const nums = cardNums();
      assert(nums.length === 3, label + "：应渲染出三张统计卡，实得 " + nums.length + " 张（判据可能已空转）");
      const expect = ["expired", "expiring", "normal"].map(function(s){ return core.statCount(cat, s); });
      assert(nums.join(",") === expect.join(","),
        label + "：三张卡的渲染数字必须等于 statCount 口径，渲染 " + nums.join(",") +
        " vs 期望 " + expect.join(",") + "（DoD 1：数字与列表内容一致）");
      if (want) assert(nums.join(",") === want.join(","),
        label + "：该场景下三张卡必须是 " + want.join(",") + "，实得 " + nums.join(","));
      return nums;
    };
    /** 点分类 chip（走真实处理函数，不直接改字段）。 */
    const tapCat = function(id){ hm.page.onTapChip({ currentTarget: { dataset: { id: id } } }); };

    // ① 「全部」：过期 2（食品）/ 临期 1（药品）/ 充足 3（化妆品）
    hm.page.onLoad();
    hm.core.setDB(baseDb([
      mkItem("a1", "过期牛奶", "c_food", 25), mkItem("a2", "过期面包", "c_food", 25),
      mkItem("b1", "临期药品", "c_med", 33),
      mkItem("c1", "面霜A", "c_cos", 90), mkItem("c2", "面霜B", "c_cos", 90),
      mkItem("c3", "面霜C", "c_cos", 90)
    ]));
    hm.page.render();
    checkCards("all", [2, 1, 3], "「全部」");
    assert(hm.page.data.total === 6,
      "「全部」时列表应显示 6 件（与三张卡之和一致），实得 " + hm.page.data.total +
      "（DoD 1：数字与列表内容一致）");

    // ② 切到「食品」→ [2,0,0]，列表只剩 2 件
    tapCat("c_food");
    checkCards("c_food", [2, 0, 0], "切到「食品」");
    assert(hm.page.data.total === 2, "切到「食品」后列表应只剩 2 件，实得 " + hm.page.data.total);

    // ③ 切到「药品」→ [0,1,0]，列表只剩 1 件
    tapCat("c_med");
    checkCards("c_med", [0, 1, 0], "切到「药品」");
    assert(hm.page.data.total === 1, "切到「药品」后列表应只剩 1 件，实得 " + hm.page.data.total);

    // ④ 切到「化妆品」→ [0,0,3]，列表只剩 3 件
    tapCat("c_cos");
    checkCards("c_cos", [0, 0, 3], "切到「化妆品」");
    assert(hm.page.data.total === 3, "切到「化妆品」后列表应只剩 3 件，实得 " + hm.page.data.total);

    // ⑤ 回到「全部」→ 数字复原
    tapCat("all");
    checkCards("all", [2, 1, 3], "回到「全部」");

    // ⑥ **点状态卡不得改变三张卡的数字**（原型口径：卡片只吃分类筛选；状态筛选只筛列表）
    const before = cardNums().join(",");
    hm.page.onTapStat({ currentTarget: { dataset: { key: "expired" } } });
    assert(cardNums().join(",") === before,
      "点状态卡只应筛列表，**不得改变三张统计卡的数字**，实得 " + cardNums().join(",") +
      "（原型口径：statCount(catFilter, …) 不吃 statusFilter）");
    assert(hm.page.data.total === 2,
      "点「已到期」卡后列表应只剩 2 件（过期件），实得 " + hm.page.data.total);
    hm.page.onTapStat({ currentTarget: { dataset: { key: "expired" } } });   // 再点取消

    // ⑦ **换一组数据 → 数字必须跟着变**（写死一个 N 骗不过去）
    hm.core.setDB(baseDb([
      mkItem("d1", "充足药品", "c_med", 90),
      mkItem("d2", "临期面霜", "c_cos", 33)
    ]));
    hm.page.render();
    checkCards("all", [0, 1, 1], "换一组数据后");
    assert(hm.page.data.total === 2, "换一组数据后列表应有 2 件，实得 " + hm.page.data.total);

    // ⑧ WXML 必须真的渲染这个数字（**字典里有 ≠ 用户看得见**）
    const wxml = read("miniprogram/pages/home/index.wxml");
    assert(/wx:for="\{\{stats\}\}"[\s\S]{0,240}class="n">\{\{item\.n\}\}/.test(wxml),
      "首页 WXML 必须把统计卡数字渲染出来（`{{item.n}}`）");
  } finally { hm.dispose(); }
});

/* ============================================================ 示例数据双向门（DoD 26 / 65）
 *
 * ⚠️ **为什么原型侧的断言覆盖不到这一侧**：原型那条断言读的是 **H5 的 `DB` 与 toast 文本**；
 *   小程序端是 **自己的存储层 + 自己的 toast** → 源端结构上覆盖不到 → 目标端另配运行时守卫。
 *
 * ⚠️ **这是「用户数据丢失」风险最高的一条**：
 *   「载入示例数据」一旦从**追加**写成**覆盖**，用户录入的物品**当场全没了**（不可找回，DoD 61）。
 *   → 断言必须验「用户的物品**原样还在**」，而不只是验「示例件出现了」。
 *
 * ⚠️ **同步 thenable**（批次⑯ 的教训）：真实 `storage.commit` 返回 Promise →
 *   页面 `.then(...)` 跑在**微任务**里 → 断言结束后 globals 已还原 → **崩的是闸门、不是被测代码**
 *   → 这里把那层换成**同步实现**（apply 照旧真实执行）。
 * ============================================================ */
check("示例数据双向门：载入只追加不覆盖 / 移除只删示例件 / id 全库唯一（DoD 26 / 65）", () => {
  // ⚠️ **弹窗分支必须能在运行时切换** —— 「取消」与「确定」是**两条不同分支**，
  //   一条断言里要同时验两条 → 桩的模式由 `opts.modal` 在调用时读（可中途改）。
  const opts = { modal: "cancel" };
  const sm = loadMiniPage("pages/settings/index.js", opts);
  try{
    const core = sm.core;
    const storage = require(path.join(MINI, "utils", "storage.js"));
    const realCommit = storage.commit;
    // ⚠️ **同步实现**：`apply` 照旧真实执行（含真的 `storage.save`），只是把「结果」同步交给页面。
    storage.commit = function(apply, okMsg){
      const ok = apply();
      const msg = (typeof okMsg === "function") ? okMsg() : okMsg;
      if (msg) wx.showToast({ title: msg, icon: "none", duration: 2000 });
      return { then: function(f){ f(ok); return this; } };
    };
    const userItems = function(){
      return { id: "u1", name: "我的面霜", cat: "c_cos", prod: "2030-01-01", shelfVal: 2, shelfUnit: "y",
               openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
               createdAt: 1792563514377 };
    };
    const seedDb = function(items){
      return {
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_med", name: "药品", def: true, order: 3 },
                     { id: "c_cos", name: "化妆品", def: true, order: 1 },
                     { id: "c_food", name: "食品", def: true, order: 2 }],
        lastCategory: null, lastShelfByCat: {}, items: items || []
      };
    };
    /** 当前库里最后一个 toast 的标题。 */
    const lastToast = function(){
      const ts = sm.actions.filter(function(a){ return a.kind === "toast"; });
      return ts.length ? ts[ts.length - 1].payload.title : "";
    };
    const ids = function(){ return core.getDB().items.map(function(x){ return x.id; }); };
    try{
      // ① **取消二次确认 → 不得落盘**
      core.setDB(seedDb([userItems()]));
      sm.page.onLoadDemo();
      assert(core.getDB().items.length === 1,
        "点了「取消」就追加了示例数据（用户没确认就落盘），实得 " + core.getDB().items.length + " 件");
      assert(sm.actions.some(function(a){ return a.kind === "modal"; }),
        "载入示例数据必须先弹二次确认（DoD 26）");

      // ② **确认 → 追加**（45 件），且**用户自己的物品原样还在**
      opts.modal = "confirm";                       // ← 后续弹窗走「确定」分支
      const seedN = core.buildSeed().length;
      assert(seedN === 45, "示例数据应为 45 件，实得 " + seedN + "（PRD / DoD 26 写死的数）");
      sm.page.onLoadDemo();
      const after = core.getDB().items;
      assert(after.length === 1 + seedN,
        "载入示例数据必须是**追加**（1 + " + seedN + " = " + (1 + seedN) + "），实得 " + after.length + " 件");
      assert(after.some(function(x){ return x.id === "u1"; }),
        "用户自己录入的物品在载入示例数据后**不见了**（DoD 26：绝不覆盖用户数据）");
      assert(after.filter(function(x){ return x.demo === true; }).length === seedN,
        "新增的 " + seedN + " 件示例必须都带 `demo: true` 标记（否则移除示例会删不掉）");
      assert(lastToast().indexOf(String(seedN)) >= 0,
        "toast 的件数必须是新增示例数（" + seedN + "），实得 " + JSON.stringify(lastToast()) +
        "（DoD 26：toast 数量 = 新增示例数）");

      // ③ **再载一次 → id 仍全库唯一**（DoD 65）
      sm.page.onLoadDemo();
      const ids2 = ids();
      assert(ids2.length === 2 * seedN + 1, "第二次载入后件数不对，实得 " + ids2.length);
      assert(new Set(ids2).size === ids2.length,
        "连续载入两次示例数据后 **id 出现重复**（DoD 65：id 是主键，全库唯一）");

      // ④ **移除示例 → 只删示例件**，用户自己的物品原样还在
      sm.page.onRemoveDemo();
      const left = core.getDB().items;
      assert(left.length === 1, "移除示例数据后应只剩用户自己的 1 件，实得 " + left.length +
        "（DoD 26：只删示例物品，不删用户自己的）");
      assert(left[0] && left[0].id === "u1",
        "移除示例数据把**用户自己的物品**也删了（DoD 26）");

      // ⑤ **没有示例件时**点移除 → 只提示、不弹二次确认、更不删东西
      const modalsBefore = sm.actions.filter(function(a){ return a.kind === "modal"; }).length;
      sm.page.onRemoveDemo();
      assert(core.getDB().items.length === 1, "没有示例件时点移除却删了东西");
      assert(sm.actions.filter(function(a){ return a.kind === "modal"; }).length === modalsBefore,
        "没有示例件时不该再弹二次确认（DoD 26）");
      assert(lastToast().indexOf("示例") >= 0,
        "没有示例件时应提示「没有可移除的示例数据」，实得 " + JSON.stringify(lastToast()));
    } finally { storage.commit = realCommit; }
  } finally { sm.dispose(); }
});

/* ============================================================ 页面层行为补缺（批次㉓）
 *
 * ⚠️ **这三条的共同点**：**实现都在，但没有任何断言守着**（自检守的是 H5 那套渲染栈，
 *   结构上覆盖不到小程序端；L1 单测守不到页面层；L2 冒烟也没覆盖）。
 *   → 用「运行时守卫」补上：stub 宿主 → 驱动**真实页面代码** → 观察它真实吐出来的行为。
 *
 * ⚠️ **同步 thenable（批次⑯ 的教训，这里复用成公共 helper）**：
 *   真实 `storage.commit` 返回 Promise → 页面 `.then(...)` 跑在**微任务**里 →
 *   断言结束后 globals 已还原 → **崩的是闸门、不是被测代码** → 那层换成同步实现。
 *   ⚠️ `apply` 照旧**真实执行**（真的改 DB、真的落盘），只把「结果」同步交给页面。
 * @param {Object} storage `require("miniprogram/utils/storage.js")` 的导出对象
 * @returns {Function} 还原函数（调用它恢复真实实现）
 */
function syncCommit(storage){
  const real = storage.commit;
  storage.commit = function(apply, okMsg){
    const ok = apply();
    if (!ok) return { then: function(f){ f(false); return this; } };
    const msg = (typeof okMsg === "function") ? okMsg() : okMsg;
    if (msg) wx.showToast({ title: msg, icon: "none", duration: 2000 });
    return { then: function(f){ f(ok); return this; } };
  };
  return function(){ storage.commit = real; };
}

/** 抽一个页面宿主里「最后一个 toast 的标题」。 */
function lastToastOf(actions){
  const ts = actions.filter(function(a){ return a.kind === "toast"; });
  return ts.length ? String(ts[ts.length - 1].payload.title) : "";
}

check("「先别提醒」是物品级临时抑制：角标与提醒中心 −1，物品仍在列表与统计卡，且**可撤销**（DoD 14 / 15 / 17）", () => {
  // ⚠️ **先加载首页、再加载提醒中心** —— `loadMiniPage` 每次都会清 `require.cache` →
  //   **后加载的那个页面拿到的是「最新」那套 core/storage**（`require()` 能拿到它）。
  //   → 两个页面实例**共用同一个 DB 对象**（`core.setDB` 是**引用赋值**）→
  //     提醒中心点完「先别提醒」，首页读到的必须是**同一份**数据。
  const opts = { modal: "confirm" };
  const hm = loadMiniPage("pages/home/index.js", opts);
  const am = loadMiniPage("pages/alert/index.js", opts);
  try{
    const core = am.core;
    const storage = require(path.join(MINI, "utils", "storage.js"));
    const restoreCommit = syncCommit(storage);
    try{
      const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
      const db = {
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_med", name: "药品", def: true, order: 3 },
                     { id: "c_food", name: "食品", def: true, order: 2 }],
        lastCategory: null, lastShelfByCat: {},
        items: [{ id: "m1", name: "抑制件", cat: "c_food", prod: dayISO(-3), shelfVal: 10, shelfUnit: "d",
                  openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
                  createdAt: 1792563514377 }]
      };
      core.setDB(db);
      hm.core.setDB(db);
      const renderBoth = function(){ hm.page.render(); am.page.render(); };
      const pending = function(){
        return (am.page.data.expiring || []).length + (am.page.data.expired || []).length;
      };

      // ① 初始：角标 1 / 提醒中心待处理 1 / 统计卡 1
      renderBoth();
      assert(hm.page.data.badge === 1, "初始角标应为 1，实得 " + hm.page.data.badge + "（DoD 14）");
      assert(pending() === 1, "初始提醒中心待处理应为 1 条，实得 " + pending());
      const stat0 = core.statCount("all", "expired") + core.statCount("all", "expiring");
      assert(stat0 === 1, "初始统计卡（已到期+即将到期）应为 1，实得 " + stat0);

      // ② 点「先别提醒」→ 角标 −1、提醒中心 −1、进「已停止提醒」分区
      am.page.onAck({ currentTarget: { dataset: { id: "m1" } } });
      renderBoth();
      assert(hm.page.data.badge === 0,
        "点了「先别提醒」后角标应减到 0，实得 " + hm.page.data.badge + "（DoD 14 / 17）");
      assert(pending() === 0, "点了「先别提醒」后提醒中心待处理应为 0 条，实得 " + pending());
      assert((am.page.data.muted || []).length === 1,
        "该物品应进「已停止提醒」分区（DoD 14），实得 " + (am.page.data.muted || []).length + " 条");

      // ③ **物品仍在首页列表与统计卡** —— 抑制的是「提醒」，不是「物品」（DoD 17）
      const stat1 = core.statCount("all", "expired") + core.statCount("all", "expiring");
      assert(stat1 === stat0,
        "「先别提醒」**不得**让统计卡减少（DoD 17），实得 " + stat1 + "（原 " + stat0 + "）");
      const card = (hm.page.data.list || []).filter(function(x){ return x.id === "m1"; })[0];
      assert(card, "「先别提醒」的物品应仍在首页列表（DoD 17）");
      assert(card.muted === true,
        "首页卡片应标出「已停止提醒」（DoD 17），实得 muted=" + card.muted);

      // ④ **可撤销**（DoD 15）：恢复提醒 → 角标回到 1、分区清空
      am.page.onRestore({ currentTarget: { dataset: { id: "m1" } } });
      renderBoth();
      assert(hm.page.data.badge === 1,
        "「恢复提醒」后角标应回到 1，实得 " + hm.page.data.badge + "（DoD 15）");
      assert((am.page.data.muted || []).length === 0,
        "「恢复提醒」后「已停止提醒」分区应清空（DoD 15）");
      assert(pending() === 1, "「恢复提醒」后提醒中心应重新有 1 条待处理，实得 " + pending());
    } finally { restoreCommit(); }
  } finally { am.dispose(); hm.dispose(); }
});

check("分类删除守卫：默认分类不可删 / 有物品的自定义分类不可删 / 空分类可删 + toast **逐字**（DoD 8）", () => {
  const opts = { modal: "confirm" };
  const cm = loadMiniPage("pages/category/index.js", opts);
  try{
    const core = cm.core;
    const storage = require(path.join(MINI, "utils", "storage.js"));
    const restoreCommit = syncCommit(storage);
    try{
      const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
      const db = {
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_med", name: "药品", def: true, order: 3 },
                     { id: "c_cos", name: "化妆品", def: true, order: 1 },
                     { id: "c_test", name: "测试分类", def: false, order: 9 }],
        lastCategory: null, lastShelfByCat: {},
        items: [
          { id: "t1", name: "测试物A", cat: "c_test", prod: dayISO(0), shelfVal: 10, shelfUnit: "d",
            openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "", createdAt: 1792563514377 },
          { id: "t2", name: "测试物B", cat: "c_test", prod: dayISO(0), shelfVal: 10, shelfUnit: "d",
            openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "", createdAt: 1792563514378 }
        ]
      };
      core.setDB(db);
      cm.page.render();
      const cats = function(){ return core.getDB().categories.length; };
      const n0 = cats();

      // ① **默认分类不可删**
      cm.page.onDelete({ currentTarget: { dataset: { id: "c_med" } } });
      assert(cats() === n0, "默认分类被删了（DoD 8）");
      assert(lastToastOf(cm.actions).indexOf("默认分类") >= 0,
        "默认分类不可删的提示不对，实得 " + JSON.stringify(lastToastOf(cm.actions)));

      // ② **有物品的自定义分类不可删** + toast **逐字**带件数（此处有 **2** 件 → 写死 1 会露馅）
      cm.page.onDelete({ currentTarget: { dataset: { id: "c_test" } } });
      assert(cats() === n0, "有物品的自定义分类被删了（DoD 8）");
      assert(lastToastOf(cm.actions) === "该分类下还有 2 件物品，无法删除",
        "分类删除守卫的 toast 必须逐字为「该分类下还有 2 件物品，无法删除」，实得 " +
        JSON.stringify(lastToastOf(cm.actions)) + "（DoD 8②）");

      // ③ **空分类可删**（二次确认之后）
      db.items = db.items.filter(function(x){ return x.cat !== "c_test"; });
      cm.page.onDelete({ currentTarget: { dataset: { id: "c_test" } } });
      assert(cats() === n0 - 1,
        "空分类应可删，实得 " + cats() + " 个分类（应为 " + (n0 - 1) + "）（DoD 8）");
      assert(!core.getDB().categories.some(function(c){ return c.id === "c_test"; }),
        "空分类仍在库里（DoD 8）");
    } finally { restoreCommit(); }
  } finally { cm.dispose(); }
});

check("切换录入方式**不清空**另一组已填内容（DoD 6）", () => {
  const am = loadMiniPage("pages/add/index.js");
  try{
    const core = am.core;
    const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
    core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: []
    });
    am.page.onLoad({});
    const prod = dayISO(-10);
    // ⚠️ **整体替换 `form` 对象**（而不是 `setData({ "form.prod": x })`）——
    //   真实框架支持路径写法（桩现在也支持了），但**直接替换整个对象**更直白，
    //   也不会因为「桩与框架的路径语义有细微差别」而误判。
    am.page.data.form = Object.assign({}, am.page.data.form,
      { name: "测试牛奶", cat: "c_food", prod: prod, shelfVal: 30, shelfUnit: "d" });

    // ① 切到「按开封日期」→ **生产日期与保质期一个字都不能少**
    am.page.onTapMode({ currentTarget: { dataset: { mode: "open" } } });
    assert(am.page.data.mode === "open",
      "录入方式应切到「按开封日期」，实得 " + am.page.data.mode);
    assert(am.page.data.form.prod === prod,
      "切换录入方式**不得清空生产日期**，实得 " + JSON.stringify(am.page.data.form.prod) + "（DoD 6）");
    assert(Number(am.page.data.form.shelfVal) === 30,
      "切换录入方式**不得清空保质期**，实得 " + JSON.stringify(am.page.data.form.shelfVal) + "（DoD 6）");

    // ② 再切回「按生产日期」→ 生产组的值仍然在
    am.page.onTapMode({ currentTarget: { dataset: { mode: "shelf" } } });
    assert(am.page.data.mode === "shelf", "录入方式应切回「按生产日期」，实得 " + am.page.data.mode);
    assert(am.page.data.form.prod === prod,
      "切回后生产日期应还在，实得 " + JSON.stringify(am.page.data.form.prod) + "（DoD 6）");
    assert(Number(am.page.data.form.shelfVal) === 30,
      "切回后保质期应还在，实得 " + JSON.stringify(am.page.data.form.shelfVal) + "（DoD 6）");
  } finally { am.dispose(); }
});

check("到期终局提示：**恰好一次** + 归档后不计入任何统计卡、默认折叠「已处理」（DoD 16 / 37）", () => {
  const hm = loadMiniPage("pages/home/index.js");
  try{
    const core = hm.core;
    const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
    core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {},
      items: [{ id: "f1", name: "终局件", cat: "c_food", prod: dayISO(-12), shelfVal: 10, shelfUnit: "d",
                openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
                createdAt: 1792563514377, ackAt: 1792563514377 }]   // ← 曾「先别提醒」
    });
    hm.page.onLoad();
    /** 弹出的「终局提示」toast（按物品名认，不按总数认 —— 别的一次普通提醒不该算进来）。 */
    const finalToasts = function(){
      return hm.actions.filter(function(a){
        return a.kind === "toast" && String(a.payload.title).indexOf("终局件") >= 0;
      });
    };

    // ① 第一次进入 → 弹**恰好一条**终局提示（带物品名）
    hm.page.onShow();
    hm.resolveReady();
    assert(finalToasts().length === 1,
      "到期应弹**恰好一条**终局提示，实得 " + finalToasts().length + " 条（DoD 37）");
    assert(String(finalToasts()[0].payload.title).indexOf("终局件") >= 0,
      "终局提示必须带物品名，实得 " + JSON.stringify(finalToasts()[0].payload.title));

    // ② **归档**（写 handledAt）→ 不计入任何统计卡、不进提醒中心
    assert(core.getDB().items[0].handledAt,
      "终局提示后必须写 `handledAt`（归档），实得 " + JSON.stringify(core.getDB().items[0].handledAt));
    const stat = core.statCount("all", "expired") + core.statCount("all", "expiring") + core.statCount("all", "normal");
    assert(stat === 0, "归档后的物品不得计入任何统计卡，实得 " + stat + "（DoD 37）");
    assert(core.unreadAlerts().length === 0, "归档后的物品不得进提醒中心（DoD 37）");

    // ③ 首页**默认折叠**「已处理」（§5.6），并给出「显示已处理（N）」开关
    assert(hm.page.data.handledCount === 1,
      "已处理件数应为 1，实得 " + hm.page.data.handledCount);
    assert(!(hm.page.data.list || []).some(function(x){ return x.id === "f1"; }),
      "已处理物品默认不得出现在首页列表（§5.6）");
    assert(hm.page.data.showHandled === false, "「显示已处理」默认应为关，实得 " + hm.page.data.showHandled);

    // ④ **恰好一次**：再进一次首页 → 不得再弹终局提示
    hm.page.onShow();
    hm.resolveReady();
    assert(finalToasts().length === 1,
      "终局提示**只给一次**，却又弹了 " + (finalToasts().length - 1) + " 条（DoD 37）");
  } finally { hm.dispose(); }
});

check("埋点口径剔除示例数据：`item_count` 与 `home_view` 三态计数都不含示例件（DoD 42）", () => {
  const hm = loadMiniPage("pages/home/index.js");
  try{
    const core = hm.core;
    const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
    const items = [
      { id: "mine", name: "我的一件", cat: "c_food", prod: dayISO(0), shelfVal: 10, shelfUnit: "d",
        openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
        createdAt: 1792563514377, demo: false },
      { id: "d1", name: "示例过期件", cat: "c_food", prod: dayISO(-12), shelfVal: 10, shelfUnit: "d",
        openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
        createdAt: 1792563514378, demo: true },
      { id: "d2", name: "示例临期件", cat: "c_food", prod: dayISO(-3), shelfVal: 10, shelfUnit: "d",
        openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
        createdAt: 1792563514379, demo: true }
    ];
    core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: items
    });
    hm.page.onLoad();
    hm.page.onShow();
    hm.resolveReady();
    const log = hm.trackLog();
    const hv = log.filter(function(e){ return e.name === "home_view"; })[0];
    assert(hv, "没有 home_view 上报（判据可能已空转）");

    // ① **示例件必须真的会影响口径** —— 否则下面两条断言恒真
    const demoExpired = items.filter(function(x){
      return x.demo === true && core.decorate(x).status === "expired"; }).length;
    const demoExpiring = items.filter(function(x){
      return x.demo === true && core.decorate(x).status === "expiring"; }).length;
    assert(demoExpired > 0 && demoExpiring > 0,
      "示例件里必须有过期件与临期件，否则本断言恒真（实得 expired=" + demoExpired +
      " expiring=" + demoExpiring + "）");

    // ② `item_count` 剔除示例件（§1.5 北极星口径 / §12）
    //    ⚠️ **EVENT_LOG 的条目把载荷「摊平」进条目本身**（`Object.assign({name, ts}, payload)`）→
    //    取值是 `hv.item_count`，**不是** `hv.payload.item_count`。
    assert(hv.item_count === 1,
      "`item_count` 应剔除示例件（期望 1），实得 " + hv.item_count + "（DoD 42）");

    // ③ `home_view` 的**三态计数也剔除示例件**（§12：四个计数均剔除 demo）
    assert(hv.expired === 0 && hv.expiring === 0 && hv.normal === 1,
      "home_view 的三态计数必须剔除示例件，实得 expired=" + hv.expired +
      " expiring=" + hv.expiring + " normal=" + hv.normal + "（DoD 42）");
  } finally { hm.dispose(); }
});

check("语音录入：入口**先展示示例**才录音；麦克风被拒**不阻塞手填**、不丢已填内容（DoD 73 / 76）", () => {
  const opts = { modal: "cancel", authorize: "deny" };
  const am = loadMiniPage("pages/add/index.js", opts);
  try{
    const core = am.core;
    const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
    core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: []
    });
    am.page.onLoad({});
    // 手填一件**完整**的东西（拒绝路径下它必须原样还在，且保存仍可用）
    const prod = dayISO(-10);
    am.page.data.form = Object.assign({}, am.page.data.form,
      { cat: "c_food", name: "我填的牛奶", prod: prod, shelfVal: 30, shelfUnit: "d" });

    // ① 点入口 → **必须先出现示例浮层**，且**不得**开始录音
    am.page.onVoiceEntry();
    assert(am.page.data.voiceSheet === true,
      "点语音入口后必须**先展示示例浮层**（DoD 73 硬前置），实得 voiceSheet=" + am.page.data.voiceSheet);
    assert(!am.actions.some(function(a){ return a.kind === "recorder"; }),
      "点语音入口就**开始录音**了 → 用户还没看到示例（DoD 73：入口只能到示例浮层）");

    // ② 点「开始录音」→ 浮层关掉 → 申请麦克风权限 → **被拒**
    am.page.onStartRecording({ currentTarget: { dataset: { skipped: "0" } } });
    assert(am.page.data.voiceSheet === false, "开始录音后示例浮层应关闭，实得 " + am.page.data.voiceSheet);
    assert(am.actions.some(function(a){ return a.kind === "authorize" && a.scope === "scope.record"; }),
      "开始录音前必须申请麦克风权限（scope.record）");
    assert(!am.actions.some(function(a){ return a.kind === "recorder"; }),
      "麦克风被拒后**不得**开始录音");

    // ③ **拒绝不阻塞手填**：给出「去设置」引导 + 已填内容一个都不丢 + 保存仍可用
    assert(am.actions.some(function(a){ return a.kind === "modal"; }),
      "麦克风被拒必须给「去设置」引导（DoD 76）");
    const f = am.page.data.form;
    assert(f.name === "我填的牛奶" && f.prod === prod && Number(f.shelfVal) === 30,
      "麦克风被拒后**已填内容被丢了**（DoD 76：不得清空已填内容），实得 " + JSON.stringify(f));
    assert(am.page.data.recording === false, "拒绝后不应处于录音态，实得 " + am.page.data.recording);
    assert(am.page.validate() === true,
      "拒绝后表单仍应**可保存**（DoD 76：不得禁用保存），实得错误位 " + JSON.stringify(am.page.data.err));
  } finally { am.dispose(); }
});

check("语音回填：**只填空字段**不覆盖手填内容；组合期限**整组留空**并如实说明（DoD 74 / 83 / 84）", () => {
  const am = loadMiniPage("pages/add/index.js");
  try{
    const core = am.core;
    core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: []
    });
    am.page.onLoad({});

    // ① 已手填的名称**不得被语音覆盖**（DoD 74：只填空字段、不覆盖已手填内容）
    am.page.data.form = Object.assign({}, am.page.data.form, { cat: "c_food", name: "我填的牛奶" });
    am.page.applyVoice("纯牛奶 生产日期 2026年10月1日 保质期 6 个月");
    const f = am.page.data.form;
    assert(f.name === "我填的牛奶",
      "语音结果**覆盖了已手填的字段**（DoD 74：只填空字段），实得 name=" + JSON.stringify(f.name));
    assert(f.prod === "2026-10-01" && String(f.shelfVal) === "6" && f.shelfUnit === "m",
      "语音应把**空字段**填上，实得 prod=" + JSON.stringify(f.prod) +
      " shelfVal=" + JSON.stringify(f.shelfVal) + " shelfUnit=" + JSON.stringify(f.shelfUnit));
    assert(f.fromVoice && f.fromVoice.prod === true && f.fromVoice.shelf === true,
      "语音填的字段必须标出「来自语音」（来源可见），实得 " + JSON.stringify(f.fromVoice));

    // ② **组合期限整组留空**（DoD 83：不得取首段、不得擅自换算）
    am.page.data.form = Object.assign({}, am.page.data.form, { prod: "", shelfVal: "", shelfUnit: "m" });
    am.page.applyVoice("纯牛奶 保质期 两年三个月");
    const g = am.page.data.form;
    assert(g.shelfVal === "" && g.prod === "",
      "组合期限（两年三个月）必须**整组留空**，实得 shelfVal=" + JSON.stringify(g.shelfVal) +
      " prod=" + JSON.stringify(g.prod) + "（DoD 83：不得取首段、不得擅自换算）");
    assert(am.page.data.voiceResult && am.page.data.voiceResult.compound === true,
      "组合期限必须在结果浮层里**标出来**，实得 " + JSON.stringify(am.page.data.voiceResult));

    // ③ 浮层文案**如实说明**（DoD 84：说「组合期限」，不得说「没听清」或「表单里已经有了」）
    const i18n = require(path.join(MINI, "i18n", "index.js"));
    const text = i18n.ns("add").voiceCompound;
    assert(text.indexOf("组合期限") >= 0,
      "组合期限提示必须说「组合期限」，实得 " + JSON.stringify(text));
    assert(text.indexOf("没听清") < 0 && text.indexOf("表单里已经有了") < 0,
      "组合期限提示不得说「没听清」或「表单里已经有了」，实得 " + JSON.stringify(text));
    const wxml = read("miniprogram/pages/add/index.wxml");
    assert(/voiceResult\.compound/.test(wxml) && /L\.voiceCompound/.test(wxml),
      "结果浮层必须真的渲染组合期限提示（字典里有 ≠ 用户看得见）");
  } finally { am.dispose(); }
});

check("WXML 里的每个 `{{L.xxx}}` 必须存在于**该页面的 L 命名空间**（一次覆盖 14 个页面）", () => {
  // ⚠️ **为什么必须是「按页面命名空间」判**，而不是「键在任意命名空间里存在」（2026-10-23 · 批次㉖）：
  //   旧口径是 `NS.some(ns => keys.has(ns + "." + key))` → **只看键在不在**，
  //   **不看这个页面用的是哪个 ns** → 详情页用 `{{L.demoBadge}}`，而 `demoBadge` 只在 **home** ns 里
  //   → 旧口径**放行**（home 里有）→ 详情页的「示例」标记**渲染成空白**，却没人报错。
  //   → 现在按「该页面的 L 绑到哪个 ns」逐键判（.js 里两种写法都要认）。
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const PAGES = [
    ["pages/add", "add"], ["pages/alert", "alert"], ["pages/category", "category"],
    ["pages/detail", "detail"], ["pages/home", "home"], ["pages/settings", "settings"],
    ["pages/tools", "tools"], ["custom-tab-bar", "tab"],
    // —— 百宝箱 4 页（r39）—— 全部绑 `kit` 命名空间。
    // ⚠️ **百宝箱的页面不是「目录/页面名」结构**（没有 `pages/kit/calc/calc.js`，
    //   而是 `pages/kit/calc.js`）→ 下面按「带 .js 后缀 = 直接给文件基名」处理。
    ["pages/kit/index.js", "kit"], ["pages/kit/calc.js", "kit"],
    ["pages/kit/img.js", "kit"], ["pages/kit/collage.js", "kit"],
    // —— 百宝箱第 5 页（r42 · 证件照族）——
    ["pages/kit/photo.js", "kit"],
    // —— 百宝箱第 6 页（r43 · 拼豆族）—— ⚠️ **必须列进来**：
    //   这一页的文案键是**两层**（`L.beads.pickOne`）→ 不列 → 两层扫描**扫不到它**
    //   → 键名写错时**没有任何断言会报错** → 那一处**渲染成空白**（同 ② 的 r41 教训）。
    ["pages/kit/beads.js", "kit"],
    // —— 百宝箱第 8 页（r47 · 亲戚关系族）——
    ["pages/kit/kinship.js", "kit"],
    // —— 瘦了么 6 页（r55）—— 全部绑 `weight` 命名空间。
    // ⚠️ **必须逐页列进来**：键名写错时**没有任何断言会报错** → 那一处渲染成空白。
    ["pages/weight/index.js", "weight"], ["pages/weight/add.js", "weight"],
    ["pages/weight/stats.js", "weight"], ["pages/weight/list.js", "weight"],
    ["pages/weight/detail.js", "weight"], ["pages/weight/settings.js", "weight"],
    // —— 瘦了么语音页（r59 · 阶段三 S3）—— 同样绑 `weight` 命名空间。
    ["pages/weight/voice.js", "weight"],
    // —— 记账 6 页（r62）—— 全部绑 `ledger` 命名空间。
    // ⚠️ **必须逐页列进来**：键名写错时**没有任何断言会报错** → 那一处渲染成空白（空白 = 界面说谎）。
    ["pages/ledger/index.js", "ledger"], ["pages/ledger/add.js", "ledger"],
    ["pages/ledger/capture.js", "ledger"], ["pages/ledger/stats.js", "ledger"],
    ["pages/ledger/detail.js", "ledger"], ["pages/ledger/settings.js", "ledger"],
    // —— 待办 5 页（r62）—— 全部绑 `todo` 命名空间。
    ["pages/todo/index.js", "todo"], ["pages/todo/add.js", "todo"],
    ["pages/todo/capture.js", "todo"], ["pages/todo/detail.js", "todo"],
    ["pages/todo/export.js", "todo"]
  ];
  const bad = [];
  let checked = 0;
  const nsByDir = {};
  for (const p of PAGES){
    const dir = p[0], fallback = p[1];
    const base = /\.js$/.test(dir) ? dir.slice(0, -3) : dir + "/index";
    const js = read("miniprogram/" + base + ".js");
    const wxml = read("miniprogram/" + base + ".wxml");
    const m = /L:\s*i18n\.ns\("([^"]+)"\)/.exec(js) || /const L = i18n\.ns\("([^"]+)"\)/.exec(js);
    const ns = m ? m[1] : fallback;
    nsByDir[dir] = ns;
    const dict = i18n.ns(ns);
    assert(dict, "命名空间 " + ns + " 不存在（" + dir + "）");
    const keys = new Set();
    for (const mm of wxml.matchAll(/\bL\.([A-Za-z0-9_]+)/g)) keys.add(mm[1]);
    assert(keys.size > 0, dir + " 的 WXML 里一个 L.xxx 都没扫到（判据可能已空转）");
    for (const k of keys){
      checked++;
      if (!(k in dict)) bad.push(dir + " → ns(" + ns + ")." + k + "（字典里没有 → **渲染成空白**）");
    }
  }
  assert(checked >= 50, "扫到的键太少（" + checked + "），判据可能已空转（防恒真）");
  assert(bad.length === 0,
    "WXML 引用了**本页面命名空间**里不存在的文案键（会渲染成空白）：\n      - " + bad.join("\n      - "));

  // ② ⚠️ **两层键**（`L.xxx.yyy`）也必须在该页面的 ns 里存在 ——
  //   **为什么单层不够**：上面只扫 `L.calc`（存在）→ **查不到叶子** → 键名写错时
  //   **没有任何断言会报错**，而那一处**渲染成空白**（或 toast 标题是 `undefined`）。
  //   **实测抓到**（r41）：r39 遗留的 `L.collage.export` —— 字典里没有 `collage.export`
  //   → 拼图页导出后弹的 toast 标题是 `undefined` → **用户看到空 toast**，
  //   而单层扫描**全绿**（`L.collage` 确实存在）。
  //   → 这里补一次**两层**扫描（每个页面的 .js + .wxml 一起扫）。
  const deepBad = [];
  let deepChecked = 0;
  for (const dir in nsByDir){
    const ns = nsByDir[dir];
    const d = i18n.ns(ns);
    const base = /\.js$/.test(dir) ? dir.slice(0, -3) : dir + "/index";
    for (const ext of [".js", ".wxml"]){
      const f = "miniprogram/" + base + ext;
      if (!exists(f)) continue;
      // ⚠️ **必须先剥注释** —— 否则「注释里写的 `L.collage.export`」会被当成真调用点
      //   → **假红**（r41 实测：修复说明的注释里写了旧键名 → 扫描把它算成缺失）。
      const src = stripComments(read(f));
      for (const m of src.matchAll(/\bL\.([A-Za-z0-9_]+)\.([A-Za-z0-9_]+)/g)){
        deepChecked++;
        const mid = d ? d[m[1]] : undefined;
        if (!mid || typeof mid !== "object" || !(m[2] in mid)){
          deepBad.push(f + " → ns(" + ns + ")." + m[1] + "." + m[2] + "（字典里没有 → **那一处渲染成空白**）");
        }
      }
    }
  }
  assert(deepChecked >= 80, "两层键扫得太少（" + deepChecked + "），判据可能已空转（防恒真）");
  assert(deepBad.length === 0,
    "页面引用的两层文案键（L.xxx.yyy）必须存在于该页面的 L 命名空间：\n      - " + deepBad.join("\n      - "));

  // ② **保质期 / 开封后期限的单位选择器**：三个键必须在、文案逐字为「年 / 月 / 天」
  //   ⚠️ 这三个键曾经**整组缺席** → 单位选择器**整排空白** → 用户无法选择单位 → 录入主流程不可用。
  const add = i18n.ns("add");
  for (const k of ["unitYear", "unitMonth", "unitDay"]){
    assert(k in add, "add 命名空间缺少 " + k + "（单位选择器会渲染成空白）");
  }
  assert(add.unitYear === "年" && add.unitMonth === "月" && add.unitDay === "天",
    "单位选择器文案必须逐字为「年 / 月 / 天」，实得 " +
    JSON.stringify([add.unitYear, add.unitMonth, add.unitDay]));
});

check("标记类信息（示例 / 已停止提醒）用**虚线描边**、与分类标签形状不同；已停止提醒的**数字为中性色**（DoD 38 / §8.2）", () => {
  // ① 首页列表卡：被静音的物品必须有「已停止提醒」标记，且数字走中性色
  const hm = loadMiniPage("pages/home/index.js");
  try{
    const core = hm.core;
    const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
    core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {},
      items: [{ id: "m1", name: "静音件", cat: "c_food", prod: dayISO(-3), shelfVal: 10, shelfUnit: "d",
                openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
                createdAt: 1792563514377, ackAt: 1792563514377 }]
    });
    hm.page.onLoad();
    hm.page.render();
    const card = (hm.page.data.list || [])[0];
    assert(card && card.muted === true,
      "被「先别提醒」的物品必须在列表里带 muted 标记（否则首页看不出它被静音了）");
    const wxml = read("miniprogram/pages/home/index.wxml");
    assert(/class="tagmark"[^>]*wx:if="\{\{item\.muted\}\}"/.test(wxml),
      "首页列表卡必须渲染「已停止提醒」标记（DoD 38：标记类信息必须**看得见**）");
    assert(/class="num \{\{item\.cls\}\}[^"]*muted/.test(wxml),
      "静音物品的数字必须带 muted 类（DoD 38：已停止提醒的数字为**中性色**）");
  } finally { hm.dispose(); }

  // ② 标记类必须是**虚线描边**，且与分类标签形状不同
  const app = read("miniprogram/app.wxss");
  const tm = /\.tagmark\s*\{([^}]*)\}/.exec(app);
  assert(tm, "缺少 `.tagmark` 样式（标记类信息必须与分类标签**形状不同**，DoD 38）");
  assert(/border[^;]*dashed/.test(tm[1]),
    "标记类信息必须用**虚线描边**（原型 `.tagmark`），实得 " + tm[1]);
  const lb = /\.pill\.label\s*\{([^}]*)\}/.exec(app);
  assert(lb && !/dashed/.test(lb[1]),
    "标记类（`.pill.label`：计划提醒 / 默认）不该也是虚线（否则与分类标签 `.tag` **同形状**，DoD 38 的「形状不同」等于没有）");

  // ③ 描边色 ≥ 3:1（**图形元素**门槛，DoD 59；文字才是 4.5:1）
  const lum = function(h){
    const c = [1, 3, 5].map(function(i){ return parseInt(h.substr(i, 2), 16) / 255; })
      .map(function(x){ return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); });
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
  };
  const ratio = function(a, b){
    const l1 = lum(a), l2 = lum(b);
    return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
  };
  const bc = /border[^;]*dashed\s*(#[0-9A-Fa-f]{6})/.exec(tm[1]);
  assert(bc, "虚线描边必须写死一个颜色（否则没法算对比度），实得 " + tm[1]);
  const r = ratio(bc[1], "#FFFFFF");
  assert(r >= 3, "描边色 " + bc[1] + " 对白底的对比度只有 " + r.toFixed(2) +
    ":1（< 3:1，DoD 59：图形元素 ≥ 3:1）");

  // ④ 静音数字的中性色 = 令牌 `--text-sub`
  const home = read("miniprogram/pages/home/index.wxss");
  const nm = /\.num\.muted\s*\{([^}]*)\}/.exec(home);
  assert(nm && /#5E6E65/.test(nm[1]),
    "静音数字必须用中性色 #5E6E65（DoD 38），实得 " + (nm ? nm[1] : "（没有 .num.muted 规则）"));
});

/* ============================================================ 批次㉗（2026-10-23 · **收敛批**）
 *
 * ⚠️ **这一批不是「又想到几条」，而是一次收敛盘点的结论**：
 *   把 PRD §13 的 DoD 按「四个来源归账」（原型自检 / 第四闸 / L1 单测 / L2 冒烟）核过一遍后，
 *   剩下的只有这四条 —— **规格已写、目标端已实现，但一行断言都没有**。
 *   四条里 **两条是行为类**（排序 / 阈值联动）、**两条是渲染类**（日历类名 / 返回层级）
 *   → 原型侧的断言跑的是 **H5 那套渲染栈**，**结构上就覆盖不到小程序端** → 目标端必须自己守。
 *
 * ⚠️ **本批不改 PRD、不改实现** —— 规格与实现都已就位，缺的是**守卫**。
 *   → 按「同批加断言 + 同批加变异」的顺序，只做这两件事。
 * ============================================================ */

check("首页列表排序：**状态分组（已到期→即将到期→时间充足→日期无效）+ 组内剩余天数升序**，同天数按录入时间降序（DoD 86 / §5.1）", () => {
  // ⚠️ **为什么原型侧的断言覆盖不到这一侧**：原型那条断言读的是 **H5 DOM 的子节点顺序**；
  //   小程序端是 **setData 数组** → 源端结构上覆盖不到 → 目标端另配运行时守卫。
  // ⚠️ **期望值必须照抄参照实现的完整口径**（原型 `visibleItems()`，prototype/index.html:869-874）：
  //   ① rank{expired:0, expiring:1, normal:2, invalid:3} → 状态分组
  //   ② 同组内按 `days` 升序（**invalid 的 days = null** → 排最后）
  //   ③ 同状态同天数 → `createdAt` 降序（后录入的在前）
  // ⚠️ **只写「按天数升序」判力不足** —— 状态是 days 的**单调函数**，
  //   「分组」与「天数升序」在 days 上**等价** → 真正能咬住的只有 **invalid 排最后** 与 **createdAt 降序**。
  const hm = loadMiniPage("pages/home/index.js");
  try{
    const core = hm.core;
    const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
    /** 生产日期 = 今天 -30、保质期 shelfVal 天 → 到期日 = 今天 + (shelfVal - 30) → days = shelfVal - 30。 */
    const mk = function(id, shelfVal, createdAt){
      return { id: id, name: id, cat: "c_food", prod: dayISO(-30), shelfVal: shelfVal, shelfUnit: "d",
               openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "", createdAt: createdAt };
    };
    /** 日期无效态：三个日期组都不填 → decorate 给 days = null、status = "invalid"。 */
    const mkInvalid = function(id, createdAt){
      return { id: id, name: id, cat: "c_food", prod: "", shelfVal: "", shelfUnit: "d",
               openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "", createdAt: createdAt };
    };
    const db = {
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 1 }],
      lastCategory: null, lastShelfByCat: {},
      items: [
        mk("e_d1", 29, 100),          // days = -1（已到期）
        mk("e_d5", 25, 200),          // days = -5（已到期，更急 → 排前面）
        mk("x_d1", 31, 300),          // days = 1（即将到期）
        mk("x_d3", 33, 400),          // days = 3（即将到期）
        mk("n_d10", 40, 500),         // days = 10（时间充足）
        mk("n_d15_a", 45, 800),       // days = 15（同天数）
        mk("n_d15_b", 45, 900),       // days = 15（同天数，录入更晚 → 排前面）
        mk("n_d20", 50, 600),         // days = 20（时间充足）
        mkInvalid("i_1", 700)         // 日期无效 → days = null
      ]
    };
    hm.core.setDB(db);
    hm.page.onLoad();
    hm.page.render();

    // —— 期望顺序：**照抄参照实现的比较器**（不是调用被测实现，否则是恒真）——
    const rank = { expired: 0, expiring: 1, normal: 2, invalid: 3 };
    const cmp = function(a, b){
      if (rank[a.status] !== rank[b.status]) return rank[a.status] - rank[b.status];
      if (a.days !== b.days) return a.days - b.days;
      return b.createdAt - a.createdAt;
    };
    const expected = db.items.map(core.decorate).sort(cmp).map(function(it){ return it.id; });
    const actual = (hm.page.data.list || []).map(function(c){ return c.id; });

    assert(actual.length === db.items.length,
      "首页列表应渲染出全部 " + db.items.length + " 件，实得 " + actual.length +
      " 件（判据可能已空转：分片 / 折叠把件吞了）");
    assert(actual.join(",") === expected.join(","),
      "首页列表顺序必须是「状态分组 + 组内剩余天数升序（同天数按录入时间降序）」：\n" +
      "      实际 " + actual.join(" → ") + "\n" +
      "      期望 " + expected.join(" → ") + "\n" +
      "      （DoD 86 / §5.1：已到期 → 即将到期 → 时间充足，日期无效排最后）");

    // ② **invalid 必须排最后** —— 唯一能咬住「分组」这个口径的地方
    assert(actual[actual.length - 1] === "i_1",
      "日期无效的物品必须排在**最后**（DoD 86：日期无效排最后），实得末位是 " + actual[actual.length - 1]);
    // ③ **同天数按录入时间降序** —— 唯一能咬住「组内次序」这个口径的地方
    const ia = actual.indexOf("n_d15_b"), ib = actual.indexOf("n_d15_a");
    assert(ia !== -1 && ib !== -1 && ia < ib,
      "同状态同天数的两件，**后录入的必须在前**（DoD 86 的组内次序），实得 " + actual.join(","));
    // ④ 卡片上的状态胶囊必须与排序用的状态**一致**（排序对了但胶囊错了 → 用户看到的还是乱的）
    for (const c of (hm.page.data.list || [])){
      const want = core.decorate(db.items.filter(function(x){ return x.id === c.id; })[0]).status;
      assert(c.status === want,
        "卡片「" + c.id + "」的状态胶囊与实际状态不一致：胶囊 " + c.status + " vs 实际 " + want);
    }
  } finally { hm.dispose(); }
});

check("修改阈值后：**统计卡 / 状态胶囊 / 列表内容**同步重算（DoD 9 / §5.1）", () => {
  // ⚠️ **跨页驱动**（用户真实路径）：设置页改阈值 → 回首页 → `onShow` 重算（§5.1 F1.7）。
  // ⚠️ **加载顺序很关键 —— 这是判据自身的坑，不是实现的 bug**（2026-10-23 · 批次㉗ 实测）：
  //   `loadMiniPage` 会把 `global.getApp` 指向**最后加载**的那个页面 →
  //   首页的 `onShow` 用的是**全局** `getApp()` → **首页必须最后加载**，
  //   否则它拿到的是设置页的 app → `globalData.ready` 永远不 resolve →
  //   **重算根本不发生** → 判据空转（第一版就是这么写的，红得莫名其妙）。
  // ⚠️ **设置页的 `storage` / `core` 实例要在首页加载之前抓住**（之后 cache 被清 → 拿不到同一个实例）。
  // ⚠️ **`storage.commit` 返回真 Promise** → 页面 `.then` 在**微任务**里跑 →
  //   断言结束时 globals 已还原 → **崩的是闸门、不是被测代码** → 换成**同步 thenable**（syncCommit）。
  const sm = loadMiniPage("pages/settings/index.js");
  const storage = require(path.join(MINI, "utils", "storage.js"));   // 设置页用的就是这一个实例
  const core = sm.core;
  const hm = loadMiniPage("pages/home/index.js");                     // ⚠️ 必须**最后**加载（见上）
  try{
    const restoreCommit = syncCommit(storage);
    try{
      const dayISO = function(n){ return core.toISO(core.addDays(core.today(), n)); };
      /** 生产日期 = 今天 -30、保质期 shelfVal 天 → days = shelfVal - 30。 */
      const mk = function(id, shelfVal){
        return { id: id, name: id, cat: "c_food", prod: dayISO(-30), shelfVal: shelfVal, shelfUnit: "d",
                 openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "",
                 createdAt: 1792563514377 };
      };
      const db = {
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_food", name: "食品", def: true, order: 1 }],
        lastCategory: null, lastShelfByCat: {},
        items: [ mk("m10", 40), mk("m30", 60) ]          // days = 10 / 30
      };
      core.setDB(db);
      hm.core.setDB(db);                                // ⚠️ 两页的 DB 必须是**同一个对象**
      sm.page.onLoad();

      const stats = function(){ return (hm.page.data.stats || []).map(function(s){ return Number(s.n); }); };
      const cardOf = function(id){
        return (hm.page.data.list || []).filter(function(c){ return c.id === id; })[0];
      };

      // ① 阈值 7：days=10 与 days=30 **都是时间充足**
      hm.page.onLoad();
      hm.page.render();
      assert(stats().join(",") === "0,0,2",
        "阈值 7 时三张统计卡应为「已到期 0 / 即将到期 0 / 时间充足 2」，实得 " + stats().join(","));
      assert(cardOf("m10") && cardOf("m10").status === "normal",
        "阈值 7 时 days=10 的物品状态应为 normal（10 > 7），实得 " +
        (cardOf("m10") ? cardOf("m10").status : "（不在列表里）"));

      // ② **改阈值 7 → 15**（走真实的设置页处理函数，不直接改字段）
      sm.page.onTapThreshold({ currentTarget: { dataset: { n: 15 } } });
      assert(db.threshold === 15,
        "改阈值后必须真的落盘（db.threshold 应为 15），实得 " + db.threshold +
        "（DoD 9：同步重算的前提是阈值真的改了）");
      // ②' **设置页自己也要重绘**（用户要看到阈值选中态跟着动）
      assert(sm.page.data.threshold === 15,
        "设置页改完阈值后必须**重绘**（页面上的阈值要变成 15），实得仍是 " + sm.page.data.threshold);
      const chip15 = (sm.page.data.thresholds || []).filter(function(t){ return t.n === 15; })[0];
      assert(chip15 && chip15.on === true,
        "阈值 15 的选中态必须点亮（设置页重绘的直接证据），实得 " + JSON.stringify(chip15));

      // ③ **回首页 → onShow 重算**（用户真实路径）
      hm.page.onShow();
      hm.resolveReady();

      assert(stats().join(",") === "0,1,1",
        "阈值改成 15 后统计卡必须**同步重算**为「已到期 0 / 即将到期 1 / 时间充足 1」，实得 " +
        stats().join(",") + "（DoD 9：改阈值后统计卡同步重算）");
      assert(cardOf("m10") && cardOf("m10").status === "expiring",
        "阈值改成 15 后，days=10 的物品**状态胶囊**必须同步重算为 expiring（10 ≤ 15），实得 " +
        (cardOf("m10") ? cardOf("m10").status : "（不在列表里）"));
      assert(cardOf("m30") && cardOf("m30").status === "normal",
        "阈值改成 15 后，days=30 的物品**不该**变成临期（30 > 15），实得 " +
        (cardOf("m30") ? cardOf("m30").status : "（不在列表里）"));
      assert((hm.page.data.list || []).length === 2,
        "列表件数不应因改阈值而变（阈值只改状态，不改件数），实得 " + (hm.page.data.list || []).length);

      // ④ **列表内容跟着重算**：把状态筛选停在「即将到期」→ 再把阈值调回 7 →
      //    days=10 那件不再是临期 → **必须掉出筛选结果**（否则列表内容是旧的）
      hm.page.onTapStat({ currentTarget: { dataset: { key: "expiring" } } });
      assert((hm.page.data.list || []).length === 1 && cardOf("m10"),
        "筛选「即将到期」时（阈值 15）应当只剩 days=10 那件，实得 " + (hm.page.data.list || []).length + " 件");
      sm.page.onTapThreshold({ currentTarget: { dataset: { n: 7 } } });
      hm.page.onShow();                       // ready 已就绪 → 这次直接同步重算
      assert((hm.page.data.list || []).length === 0,
        "阈值调回 7 后，days=10 那件不再是临期 → **必须掉出「即将到期」筛选结果**" +
        "（DoD 9：列表内容同步重算），实得仍有 " + (hm.page.data.list || []).length + " 件");
      assert(hm.page.data.emptyKind === "filtered",
        "筛选结果空掉时应显示「筛选无结果」空态（emptyKind=filtered），实得 " + hm.page.data.emptyKind);
    } finally { restoreCommit(); }
  } finally { sm.dispose(); hm.dispose(); }
});

check("日历格子：**类名与 WXSS 定义必须一致**，三个状态类齐全（DoD 48：脱钩 → 未来日期置灰 / 选中绿底 / 空白格隐藏整块失效）", () => {
  // ⚠️ **为什么原型侧的断言覆盖不到这一侧**：原型那条断言读的是 **HTML 输出里的类名**（`cd-cell`）；
  //   小程序端是 **JS 里拼类名 + WXSS 定义** → 源端结构上覆盖不到 → 目标端另配守卫。
  const cal = require(path.join(MINI, "utils", "calendar.js"));
  const core = require(path.join(MINI, "utils", "core.js"));
  const wxss = read("miniprogram/pages/add/index.wxss");
  const wxml = read("miniprogram/pages/add/index.wxml");
  const now = new Date();
  const y = now.getFullYear(), m = now.getMonth();
  const selected = core.toISO(new Date(y, m, 15));
  const cells = cal.monthCells(y, m, { selectedISO: selected, allowFuture: false, allowPast: true });
  assert(cells.length === 42, "一个月应渲染 42 格（7 列 × 6 行），实得 " + cells.length + "（判据可能已空转）");

  // ① **运行时产出的类名集合**（这才是真正上画布的东西）
  const used = new Set();
  for (const c of cells) String(c.cls).split(/\s+/).filter(Boolean).forEach(function(x){ used.add(x); });
  assert(used.has("cd-cell"),
    "日历格的基础类名必须是 `cd-cell`（原型同名），实得 " + JSON.stringify([...used]) +
    "（DoD 48：类名脱钩 → 整块样式失效）");

  // ② **每个用到的类，WXSS 里都得有定义**（否则那个格子就是「没有样式的裸格」）
  for (const cls of used){
    assert(new RegExp("\\." + cls + "(?![\\w-])").test(wxss),
      "日历格用了类 `" + cls + "`，但 `miniprogram/pages/add/index.wxss` 里没有对应定义" +
      "（DoD 48：类名与样式脱钩 → 该格整块失效）");
  }

  // ③ **三个状态类必须在 WXSS 里有组合选择器**（`.cd-cell.on` / `.cd-cell.disabled` / `.cd-cell.out`）
  //   ⚠️ **不能用「`.on` 出现过」判** —— `.unit.on{…}` 这种**别的**选择器也会命中 → **假绿**。
  for (const st of ["on", "disabled", "out"]){
    assert(new RegExp("\\.cd-cell\\." + st + "(?![\\w-])").test(wxss),
      "WXSS 里缺少 `.cd-cell." + st + "{…}` 规则（DoD 48：选中 / 未来日期置灰 / 非本月格淡化会整块失效）");
  }

  // ④ **未来日期必须被禁用**（allowFuture=false → 置灰）
  const future = cells.filter(function(c){ return c.iso > core.toISO(core.today()); });
  assert(future.length > 0, "本月里应当有未来日期（判据可能已空转）");
  assert(future.every(function(c){ return /(^|\s)disabled(\s|$)/.test(c.cls); }),
    "未来日期的格子必须带 `disabled` 类（未来日期置灰，§8.2），实得 " +
    JSON.stringify(future.slice(0, 2).map(function(c){ return c.cls; })));

  // ⑤ **非本月格必须带 `out`**（补位格淡化）
  const outCells = cells.filter(function(c){ return !c.inMonth; });
  assert(outCells.length > 0, "本月里应当有补位格（判据可能已空转）");
  assert(outCells.every(function(c){ return /(^|\s)out(\s|$)/.test(c.cls); }),
    "非本月的补位格必须带 `out` 类（补位格淡化，§8.2）");

  // ⑥ **选中格必须带 `on`**（选中绿底）
  const sel = cells.filter(function(c){ return c.iso === selected; });
  assert(sel.length === 1 && /(^|\s)on(\s|$)/.test(sel[0].cls),
    "选中的格子必须带 `on` 类（选中绿底），实得 " + JSON.stringify(sel.map(function(c){ return c.cls; })));

  // ⑦ **WXML 必须真的用这个类名**（字典里有 ≠ 用户看得见）
  assert(/class="\{\{item\.cls\}\}"/.test(wxml),
    "添加页 WXML 必须用 `class=\"{{item.cls}}\"` 渲染日历格（否则上面的类名根本没上画布）");
});

check("返回必须分两层：工具**内部**返回留在工具内，工具**首页**返回 → 工具箱页，工具箱页**没有**返回按钮（DoD 69 / §4.3 / §4.4）", () => {
  // ① 行为：首页的「返回工具箱」→ 必须 reLaunch 到 /pages/tools/index
  const hm = loadMiniPage("pages/home/index.js");
  try{
    hm.page.onBackToTools();
    const rl = hm.actions.filter(function(a){ return a.kind === "reLaunch"; });
    assert(rl.length === 1, "点「返回工具箱」应恰好触发一次 reLaunch，实得 " + rl.length + " 次");
    assert(/^\/pages\/tools\/index/.test(rl[0].url),
      "首页的返回必须跳到**工具箱页**，实得 " + rl[0].url + "（DoD 69②）");
    assert(!hm.actions.some(function(a){ return a.kind === "navigateBack"; }),
      "首页返回工具箱**不得用 navigateBack**（首页是 tab 页 → navigateBack 会退到别的 tab，而不是工具箱）");
  } finally { hm.dispose(); }

  // ② 工具箱页**没有返回按钮**（它是外层壳，无上一层）
  const toolsJs = read("miniprogram/pages/tools/index.js");
  const toolsWxml = read("miniprogram/pages/tools/index.wxml");
  assert(!/navigateBack/.test(toolsJs), "工具箱页**不得有返回**（DoD 69③：它是外层壳，无上一层）");
  assert(!/返回/.test(toolsWxml), "工具箱页 WXML 不得出现「返回」入口（DoD 69③）");

  // ③ 工具**内部**的页面不得跳去工具箱（跳了就等于「工具内部返回没留在工具内」）
  for (const p of ["add", "detail", "category", "settings", "alert"]){
    const js = read("miniprogram/pages/" + p + "/index.js");
    assert(!/pages\/tools\/index/.test(js),
      p + " 页**不得**跳到工具箱页（DoD 69①：工具内部的返回要留在工具内）");
  }

  // ④ 首页的返回入口必须真的绑在 WXML 上（源码里有函数 ≠ 用户点得到）
  const homeWxml = read("miniprogram/pages/home/index.wxml");
  assert(/bindtap="onBackToTools"/.test(homeWxml),
    "首页必须真的把返回入口绑到 `onBackToTools`（DoD 69②：工具首页的上一层是工具箱页）");
});

/* ============================================================ 批次⑳⑧（2026-10-23）：**DoD 52 v1.0 方案 A 隐私链路 —— 真实实现缺口**
 *
 * ⚠️ **这是收敛盘点抓到的唯一一条「真实现缺口」**：规格（DoD 52 / §14.3 / §11）写得清清楚楚，
 *   小程序端却**一个环节都没实现**：
 *   - 导出按钮是普通 `<view>` → **没有** `open-type="agreePrivacyAuthorization"` /
 *     `id="agree-btn"` / `bindagreeprivacyauthorization`；
 *   - `onExport` **直接**调 `wx.setClipboardData` → **没有** `wx.requirePrivacyAuthorize` 兜底。
 *   → 真机上的症状：后台《小程序用户隐私保护指引》未声明「剪切板」时，`wx.setClipboardData` fail（errno 112）
 *     → **导出静默失败**（用户点了没反应、也没提示）→ 正是 L3 #2 / #3 要验的那条链路。
 * ⚠️ **规格已写明 → 本批不需要改 PRD**，只改实现 + 同批加断言 + 同批加变异。
 * ============================================================ */

check("隐私链路（DoD 52 v1.0 方案 A）：**导出按钮就是同意按钮** + `requirePrivacyAuthorize` **兜底** + reject **必须可读提示**", () => {
  // ① **静态**：同意按钮三件套（逐条照抄 DoD 52②）
  const wxml = read("miniprogram/pages/settings/index.wxml");
  const btn = /<button[^>]*\bid="agree-btn"[^>]*>/.exec(wxml);
  assert(btn, "设置页必须有 `<button id=\"agree-btn\">` —— **导出按钮就是隐私同意按钮**（DoD 52②）");
  assert(/open-type="agreePrivacyAuthorization"/.test(btn[0]),
    "同意按钮必须带 `open-type=\"agreePrivacyAuthorization\"`（DoD 52②），实得 " + btn[0]);
  assert(/bindagreeprivacyauthorization="[A-Za-z_$][\w$]*"/.test(btn[0]),
    "同意按钮必须带 `bindagreeprivacyauthorization`（**全小写、无横线**，DoD 52②），实得 " + btn[0]);
  assert(!/bindagree-privacy-authorization/i.test(wxml),
    "`bindagreeprivacyauthorization` 必须**全小写、无横线**（带横线的写法官方不认，DoD 52②）");
  // ⚠️ **`open-type` 只在 `<button>` 上生效** → 用 `<view>` 冒充等于没写
  assert(/<button[^>]*open-type="agreePrivacyAuthorization"/.test(wxml),
    "`open-type` **只在 `<button>` 上生效** → 同意按钮不能用 `<view>` 冒充（DoD 52②）");

  // ② **v1.0 不得注册 `wx.onNeedPrivacyAuthorization`**（那是 v1.1 方案 B）
  //   ⚠️ **必须剥注释再扫**（2026-10-23 · 批次⑳⑧ 实测）：规格禁止的是「**注册监听**」，
  //   不是「**提到它**」→ 实现里写一句「v1.0 不注册 `wx.onNeedPrivacyAuthorization`」的注释
  //   会被**裸扫**当成注册 → **假红**。
  //   → 剥掉注释后再扫（比裸扫更强：连 `const f = wx.onNeedPrivacyAuthorization` 这种别名写法也抓得到）。
  for (const f of MINI_SRC.filter(function(x){ return !/tests\//.test(x); })){
    assert(!/onNeedPrivacyAuthorization/.test(stripComments(read(f))),
      f + " 不得**注册** `wx.onNeedPrivacyAuthorization`（v1.0 方案 A 不注册监听，DoD 52①）");
  }

  // ③ **运行时 · 授权通过**：必须**先授权、后剪贴板**
  const sm = loadMiniPage("pages/settings/index.js");
  try{
    const core = sm.core;
    core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 1 }],
      lastCategory: null, lastShelfByCat: {},
      items: [{ id: "x1", name: "测试件", cat: "c_food", prod: "2026-01-01", shelfVal: 30, shelfUnit: "d",
                openDate: "", openVal: "", openUnit: "m", directExpiry: "", note: "", createdAt: 1 }]
    });
    sm.page.onLoad();
    sm.page.onExport();
    const acts = sm.actions.map(function(a){ return a.kind; });
    const iAuth = acts.indexOf("requirePrivacyAuthorize");
    const iClip = acts.indexOf("setClipboardData");
    assert(iAuth >= 0,
      "导出前必须先调 `wx.requirePrivacyAuthorize`（DoD 52①'：剪贴板是隐私接口），实得动作序列 " + acts.join(" → "));
    assert(iClip >= 0, "授权通过后必须真的调 `wx.setClipboardData`，实得动作序列 " + acts.join(" → "));
    assert(iAuth < iClip,
      "**必须先过隐私授权、再调剪贴板**（DoD 52①'：等 resolve 之后才调），实得顺序 " + acts.join(" → "));
    const toasts = sm.actions.filter(function(a){ return a.kind === "toast"; });
    assert(toasts.length === 1,
      "导出成功应**恰好一条** toast（不变量 10：同一动作只允许一条），实得 " + toasts.length + " 条");
  } finally { sm.dispose(); }

  // ④ **运行时 · 授权被拒**：**不得调剪贴板**，且**必须给可读提示**
  const sm2 = loadMiniPage("pages/settings/index.js", { privacy: "deny" });
  try{
    const core2 = sm2.core;
    core2.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 1 }],
      lastCategory: null, lastShelfByCat: {},
      items: []
    });
    sm2.page.onLoad();
    sm2.page.onExport();
    const acts2 = sm2.actions.map(function(a){ return a.kind; });
    assert(acts2.indexOf("setClipboardData") < 0,
      "隐私授权被拒时**不得调剪贴板接口**（DoD 52①'），实得动作序列 " + acts2.join(" → "));
    const toasts2 = sm2.actions.filter(function(a){ return a.kind === "toast"; });
    assert(toasts2.length === 1,
      "隐私授权被拒必须**恰好一条可读提示**（**不得静默失败**，DoD 52①'），实得 " + toasts2.length + " 条 toast");
    const title = String((toasts2[0] && toasts2[0].payload && toasts2[0].payload.title) || "");
    assert(title.length > 0, "隐私拒绝的提示文案不得为空");
    assert(!/重试/.test(title),
      "隐私拒绝的提示**不得写「请重试」**（真实原因是后台指引未声明「剪切板」，errno 112，重试没用，§14.3），实得「" + title + "」");
  } finally { sm2.dispose(); }
});

/* ============================================================ 批次⑳⑪（2026-10-23）：**语音通道的两个真机必失败缺口 + 未启用的诚实降级**
 *
 * ⚠️ **这三个缺口都是实测核出来的**（不是推测）：
 *   ① 音频是 **ArrayBuffer**，而云函数的 `data` 走 **JSON 序列化** → ArrayBuffer 变成 `{}`
 *      → 云函数收到 `event.audio === undefined` → 返回 `missing_audio` → **语音永远失败**；
 *      而云函数那端明确按 **base64 字符串** 解（`Buffer.from(audioB64, "base64")`）→ 前端必须转。
 *   ② 全仓**没有 `wx.cloud.init`** → `wx.cloud.callFunction` 在真机上必然失败。
 *   ③ 「未启用」与「识别失败」混成同一句文案 → 用户以为是自己说错了，实则功能没接通。
 *
 * ⚠️ **为什么允许「未启用」这个状态存在**：PRD §14.2 把「纯本地（无后端、0 成本）」列为 **✅ v1.0 推荐**，
 *   §5.2 F2.7 也写明「原型用模拟识别」→ 所以「没配云环境」是一个**合法状态**，不是缺陷 ——
 *   但它必须**如实告诉用户**，并且**不阻塞手填**（DoD 76）。
 * ============================================================ */

/* ============================================================ 批次㉗（r27 · 2026-10-24）：**零云函数 + 设备直连 + OCR 通道**
 *
 * ⚠️ **这三条旧守卫是按「云函数架构」写的，必须整体改写**（照抄旧口径 = 逼着实现回到云函数）：
 *   ① 「音频必须先转 base64」—— 云函数时代的老做法（`wx.request` 的 JSON 序列化会毁掉二进制）。
 *      零云函数后走 `wx.uploadFile`（multipart，**原文件直传**）→ base64 反而是**多余的一次编解码**。
 *   ② 「必须先 `wx.cloud.init`」—— 零云函数后**根本不该有** `wx.cloud` → 改成「**零云函数**」的禁止项守卫。
 *   ③ 「语音通道未启用时…」—— 「未启用」的判据从「云环境已配置」改成「**用户配没配密钥**」（DoD 98）。
 * ============================================================ */

check("语音通道：**设备直连** `wx.uploadFile`（multipart），**不得**再走 base64 / 云函数（DoD 97 / §14.6）", () => {
  const ai = stripComments(read("miniprogram/utils/ai.js"));
  assert(/wx\.uploadFile\s*\(/.test(ai), "语音通道必须用 wx.uploadFile 直传音频（multipart）");
  assert(/filePath\s*:/.test(ai), "wx.uploadFile 必须传 filePath（本地临时文件路径）");
  assert(!/arrayBufferToBase64/.test(ai),
    "语音通道**不得**再转 base64 —— wx.uploadFile 走 multipart，原文件直传（少一次编解码）");
  const add = stripComments(read("miniprogram/pages/add/index.js"));
  assert(!/wx\.cloud\.callFunction/.test(add), "添加页**不得**再调云函数（DoD 97：零云函数）");
  assert(/ai\.asr\s*\(/.test(add), "添加页的语音识别必须走 ai.asr（设备直连）");
});

check("零云函数：全仓**不得**出现 `wx.cloud` / 云环境常量 / cloudfunctions 目录（DoD 97）", () => {
  for (const f of MINI_SRC){
    if (!/\.js$/.test(f)) continue;
    const c = stripComments(read(f));
    assert(!/wx\.cloud\b/.test(c), f + " 出现 wx.cloud —— 本项目**零云函数**（DoD 97）");
    assert(!/CLOUD_ENV_ID/.test(c), f + " 出现 CLOUD_ENV_ID —— 本项目**零云函数**（DoD 97）");
  }
  const app = stripComments(read("miniprogram/app.js"));
  assert(!/cloud/i.test(app), "app.js 里还有 cloud 相关内容 —— 零云函数（DoD 97）");
  // ⚠️ **目录必须真的不存在**（源码删了但目录留着 = 后来人以为还能部署）
  assert(!fs.existsSync(path.join(MINI, "cloudfunctions")),
    "miniprogram/cloudfunctions/ 目录还在 —— 零云函数（DoD 97）");
});

check("识别通道**未配置密钥**时：不得申请麦克风、不得让用户选图、更不得发请求（DoD 98 / §5.2 F2.7.6）", () => {
  const am = loadMiniPage("pages/add/index.js", { noKey: true });
  try{
    am.page.onLoad({});
    am.page.onStartRecording({ currentTarget: { dataset: { skipped: "0" } } });
    // ① 不得申请麦克风（用户会以为马上要录音了）
    assert(!am.actions.some(function(a){ return a.kind === "authorize"; }),
      "未配置密钥时**不得申请麦克风权限**（点完录音却什么都不发生 = 「看起来有、实则不可用」）");
    assert(!am.actions.some(function(a){ return a.kind === "recorder"; }),
      "未配置密钥时**不得**开始录音");
    // ② 必须给「未配置」的独立结果浮层
    const vr = am.page.data.voiceResult;
    assert(vr && vr.kind === "disabled",
      "未配置密钥时必须给 kind=\"disabled\" 的结果浮层（实得 " + JSON.stringify(vr) + "）");
    // ③ 文案必须与「识别失败」不是同一条（混成一条 = 用户以为是自己说错了）
    const dict = stripComments(read("miniprogram/i18n/index.js"));
    const mErr = /voiceResultError\s*:\s*"([^"]*)"/.exec(dict);
    const mDis = /voiceResultDisabled\s*:\s*"([^"]*)"/.exec(dict);
    assert(mErr, "i18n 字典必须有 voiceResultError（识别失败）");
    assert(mDis, "i18n 字典必须有 voiceResultDisabled（识别未配置）");
    assert(mErr[1] !== mDis[1],
      "「识别未配置」与「识别失败」必须是**两条不同的文案**（实得同一条：「" + mErr[1] + "」）");
    // ④ 未配置的判断必须在发请求之前（源码序）
    const add = stripComments(read("miniprogram/pages/add/index.js"));
    const iCheck = add.indexOf("if (!this.aiEnabled())");
    const iCall = add.indexOf("ai.asr(");
    assert(iCheck >= 0, "开始录音前必须判「识别通道是否可用」（密钥是否已配）");
    assert(iCheck < iCall, "「未配置」的判断必须在发请求**之前**（否则未配置时照样发请求）");
    // ⑤ **一个请求都不许发**（发了 = 把「没配密钥」当成「能识别」）
    assert(!am.actions.some(function(a){ return a.kind === "uploadFile" || a.kind === "request"; }),
      "未配置密钥时**不得**发出任何识别请求");
    // ⑥ OCR 入口同理：**选图之前**就拦（免得用户白拍一张照片才发现用不了）
    am.page.onOcrEntry();
    assert(!am.actions.some(function(a){ return a.kind === "chooseMedia"; }),
      "未配置密钥时**不得**让用户去选图（白拍一张照片才发现用不了）");
    const or = am.page.data.ocrResult;
    assert(or && or.kind === "disabled",
      "未配置密钥时图片识别必须给 kind=\"disabled\" 的结果浮层（实得 " + JSON.stringify(or) + "）");
  } finally { am.dispose(); }
});

check("识别通道：**配了密钥才发请求**，且端点 / 模型 / 头都对（DoD 98 / 101 / §14.6 实测）", () => {
  const aiMod = require(path.join(MINI, "utils", "ai.js"));
  // ① 未配置 → **一个请求都不发**（真发出去 = 把「没配密钥」当成「能识别」）
  const am1 = loadMiniPage("pages/add/index.js", { noKey: true });
  try{
    aiMod.asr("/tmp/x.aac").catch(function(){});
    aiMod.ocr("c3R1Yg==").catch(function(){});
    assert(!am1.actions.some(function(a){ return a.kind === "uploadFile" || a.kind === "request"; }),
      "未配置密钥时**不得**发出任何识别请求（DoD 98）");
  } finally { am1.dispose(); }
  // ② 配了 → 发，且**带 Authorization 头**、带对模型
  const am2 = loadMiniPage("pages/add/index.js");
  try{
    aiMod.asr("/tmp/x.aac").catch(function(){});
    const up = am2.actions.filter(function(a){ return a.kind === "uploadFile"; });
    assert(up.length === 1, "配了密钥后语音通道必须发 1 次上传，实得 " + up.length);
    assert(up[0].url === aiMod.ASR_URL, "语音上传端点不对，实得 " + up[0].url);
    assert(up[0].formData && up[0].formData.model === "asr-1.0",
      "语音上传必须带 model=asr-1.0（实测：该端点只接受 asr-1.0）");
    assert(up[0].header && /Bearer sk-/.test(up[0].header.Authorization || ""),
      "语音上传必须带 Bearer 密钥头");
    aiMod.ocr("c3R1Yg==").catch(function(){});
    const rq = am2.actions.filter(function(a){ return a.kind === "request"; });
    assert(rq.length === 1, "配了密钥后图片通道必须发 1 次请求，实得 " + rq.length);
    assert(rq[0].url === aiMod.CHAT_URL, "图片请求端点不对，实得 " + rq[0].url);
    assert(rq[0].payload && rq[0].payload.model === "MiniMax-M3.1-Flash",
      "图片请求必须带 model=MiniMax-M3.1-Flash");
    assert(rq[0].payload && rq[0].payload.reasoning_split === true,
      "图片请求必须带 reasoning_split=true（否则思维链混进正文，§14.6 实测）");
    assert(rq[0].payload && rq[0].payload.max_tokens >= 1024,
      "图片请求的 max_tokens 必须 ≥1024（实测：思维链吃光预算 → 正文为空），实得 "
      + (rq[0].payload && rq[0].payload.max_tokens));
  } finally { am2.dispose(); }
});

check("识别端点与模型**写死**（DoD 101 / §14.6 实测）：语音 `asr-1.0`、图片 `MiniMax-M3.1-Flash`", () => {
  const aiMod = require(path.join(MINI, "utils", "ai.js"));
  assert(aiMod.ASR_MODEL === "asr-1.0",
    "语音模型必须是 asr-1.0（实测：传别的模型返 400），实得 " + aiMod.ASR_MODEL);
  assert(aiMod.OCR_MODEL === "MiniMax-M3.1-Flash",
    "图片模型必须是 MiniMax-M3.1-Flash（用户指令），实得 " + aiMod.OCR_MODEL);
  assert(aiMod.ASR_URL === "https://api.minimaxi.com/v1/speech_to_text",
    "语音端点必须是 /v1/speech_to_text，实得 " + aiMod.ASR_URL);
  assert(aiMod.CHAT_URL === "https://api.minimaxi.com/v1/chat/completions",
    "图片端点必须是 /v1/chat/completions，实得 " + aiMod.CHAT_URL);
  assert(aiMod.OCR_REASONING_SPLIT === true,
    "OCR 必须 reasoning_split=true（否则 <think> 混进正文，§14.6 实测）");
  assert(aiMod.OCR_MAX_TOKENS >= 1024,
    "OCR 的 max_tokens 必须 ≥1024（实测：思维链吃光预算 → 正文为空），实得 " + aiMod.OCR_MAX_TOKENS);
  // ⚠️ **图片必须走 data URL** —— `image_url` 不接受普通 https URL（§14.6 实测）
  const aiSrc = stripComments(read("miniprogram/utils/ai.js"));
  assert(/data:/.test(aiSrc) && /;base64,/.test(aiSrc),
    "OCR 的图片必须用 data URL（实测：image_url 不接受普通 https URL）");
});

check("识别密钥：**独立** storage key、不并进 `DB`、不进导出、不进埋点、清空数据连带清（DoD 98 / §7.3）", () => {
  const aiMod = require(path.join(MINI, "utils", "ai.js"));
  const store = stripComments(read("miniprogram/utils/storage.js"));
  // ① 密钥的 key 必须**独立**（不是 DB 主键），且 storage 层**不得**把密钥并进 DB
  assert(aiMod.KEY_STORAGE && aiMod.KEY_STORAGE !== "shelf-life-manager-v1",
    "识别密钥必须用**独立**的 storage key（实得 " + aiMod.KEY_STORAGE + "）");
  assert(!/aiKey|aikey/.test(store),
    "storage.js 里出现了 aiKey 字段 —— 密钥**不得**并进 DB（否则会被导出）");
  // ② 导出**不得**带上密钥（**运行时验**：往 DB 里塞一个假密钥字段，看导出产物带不带）
  const core = require(path.join(MINI, "utils", "core.js"));
  const prev = core.getDB ? core.getDB() : null;
  try{
    // ⚠️ **运行时验**：往 DB 里塞一个假密钥字段，看导出产物带不带（白名单结构上就带不了）
    core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [], items: [], aiKey: "sk-should-never-be-exported"
    });
    const payload = core.exportPayload();
    assert(payload.indexOf("aiKey") < 0 && payload.indexOf("sk-should-never-be-exported") < 0,
      "导出产物**带上了**密钥 —— 密钥绝不能进导出（DoD 98 / §7.3）");
  } finally { core.setDB(prev); }
  // ③ 埋点白名单**不得**出现密钥字段
  const trackSrc = stripComments(read("miniprogram/utils/track.js"));
  assert(!/aiKey|aikey|apiKey/.test(trackSrc), "埋点层**不得**出现识别密钥相关字段（DoD 98 / §12）");
  // ④ 「清空全部数据」必须**连带清掉**密钥
  // ⚠️ `fnBody` 的参数是**函数名**（它自己拼 "function "）—— 传 "function clearAll" 会找不到
  const clearBody = fnBody(store, "clearAll");
  assert(clearBody && /ai\.KEY_STORAGE/.test(clearBody),
    "clearAll() 必须连带清掉识别密钥（DoD 98 / §5.5）");
  // ⑤ 掩码显示：**绝不明文回显**，但保留末 4 位
  const masked = aiMod.maskKey("sk-abcdefghijklmnop");
  assert(masked.indexOf("abcdefghijklmnop") < 0, "掩码**不得**回显完整密钥，实得 " + masked);
  assert(masked.indexOf("mnop") >= 0, "掩码应保留末 4 位（便于用户确认是哪个密钥），实得 " + masked);
  // ⑥ 读取容错：非 `sk-` 开头 → 一律按「未配置」（**不得**拿脏值去发请求，DoD 98）
  const amb = loadMiniPage("pages/add/index.js", { badKey: true });
  try{
    //    ⚠️ **必须重新 require** —— loadMiniPage 会清掉 MINI 下的 require 缓存 → 旧引用是**别的实例**
    const ambAi = require(path.join(MINI, "utils", "ai.js"));
    assert(ambAi.getKey() === "",
      "非 `sk-` 开头的密钥必须按「未配置」处理（实得 " + ambAi.getKey() + "）");
    assert(ambAi.hasKey() === false,
      "非 `sk-` 开头的密钥**不得**被当成「已配置」（否则会拿脏值去发请求）");
    assert(!amb.actions.some(function(a){ return a.kind === "uploadFile" || a.kind === "request"; }),
      "脏值不得被拿去发请求");
  } finally { amb.dispose(); }
});

check("图片识别（OCR）：选图 → 压缩 → 识别 → **复用语音那套解析器**回填；埋点只报长度与枚举（DoD 99 / 100 / §5.2 F2.8）", () => {
  const am = loadMiniPage("pages/add/index.js", { chooseMedia: "ok" });
  try{
    const aiMod = require(path.join(MINI, "utils", "ai.js"));
    // ⚠️ **同步 thenable** —— `check()` 是同步的（try/catch 不接 promise）→
    //   把 `ai.ocr` 换成**同步兑现**的 thenable，才能在同一个断言里看到回填与埋点结果。
    //   （`globalData.ready` 用的也是这招 → 本闸的老传统。）
    const orig = aiMod.ocr;
    aiMod.ocr = function(){
      return {
        then: function(fn){
          fn({ text: "纯牛奶 生产日期 2026年10月1日 保质期 6 个月" });
          return { catch: function(){} };
        },
        catch: function(){}
      };
    };
    try{
      am.core.setDB({
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
        lastCategory: null, lastShelfByCat: {}, items: []
      });
      am.page.onLoad({});
      am.page.onOcrEntry();
      // ① 链路必须走完「选图 → 压缩 → 读文件」
      assert(am.actions.some(function(a){ return a.kind === "chooseMedia"; }),
        "图片识别入口必须调 wx.chooseMedia");
      assert(am.actions.some(function(a){ return a.kind === "compressImage"; }),
        "识别前必须**先压缩**（手机随手一张 3–5MB → base64 再涨 1/3 → 请求体过大且极慢）");
      assert(am.actions.some(function(a){ return a.kind === "readFile"; }),
        "压缩后必须读文件（读出 base64 才能发请求）");
      // ② 回填：名称 + 生产日期 + 保质期（**复用** `parseVoiceText`，不是第二套抽取）
      const f = am.page.data.form;
      assert(f.name === "纯牛奶", "OCR 必须能抽出**名称**（DoD 100），实得 " + JSON.stringify(f.name));
      assert(f.prod === "2026-10-01", "OCR 必须能抽出生产日期，实得 " + JSON.stringify(f.prod));
      assert(String(f.shelfVal) === "6" && f.shelfUnit === "m",
        "OCR 必须能抽出保质期，实得 shelfVal=" + JSON.stringify(f.shelfVal) + " unit=" + JSON.stringify(f.shelfUnit));
      // ③ 来源标记 = ocr（这次动作的属性，不是字段的属性）
      assert(am.page.data.fromSource === "ocr",
        "图片识别后来源必须标成 ocr，实得 " + JSON.stringify(am.page.data.fromSource));
      // ④ 埋点 ocr_result：**恰好一次**，只报 result / text_len / filled
      const ev = am.trackLog().filter(function(e){ return e.name === "ocr_result"; });
      assert(ev.length === 1, "ocr_result 必须**恰好**上报 1 次，实得 " + ev.length);
      // ⚠️ EVENT_LOG 是**平铺**结构：{name, ts, session_id, device_id, item_count, ...载荷} →
      //   前几个是**埋点层自己补的**框架字段（不是用户载荷）→ 白名单只看真正的载荷字段
      const p = ev[0].payload || ev[0];
      const FRAME = ["name", "ts", "session_id", "device_id", "item_count"];
      const keys = Object.keys(p).filter(function(k){ return FRAME.indexOf(k) < 0; });
      for (const k of keys){
        assert(["result", "text_len", "filled"].indexOf(k) >= 0,
          "ocr_result 带了不在白名单里的字段「" + k + "」（§12）");
      }
      assert(Number(p.text_len) > 0, "ocr_result 必须报 text_len");
      assert(Number(p.filled) >= 1, "ocr_result 必须报 filled");
    } finally { aiMod.ocr = orig; }
  } finally { am.dispose(); }
});

check("语音识别（ASR）：**设备直连**后回填，且**无标点**也能抽出名称（DoD 100 / §14.6 实测）", () => {
  const am = loadMiniPage("pages/add/index.js");
  try{
    const aiMod = require(path.join(MINI, "utils", "ai.js"));
    const orig = aiMod.asr;
    aiMod.asr = function(){
      return {
        then: function(fn){
          // ⚠️ **这一句就是实测复现**：ASR 转写**没有标点**（「生产日期是」而不是「生产日期：」）
          fn({ text: "纯牛奶生产日期是二千零二十六年十月一日保质期六个月", duration: 1200 });
          return { catch: function(){} };
        },
        catch: function(){}
      };
    };
    try{
      am.core.setDB({
        schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
        continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
        categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
        lastCategory: null, lastShelfByCat: {}, items: []
      });
      am.page.onLoad({});
      am.page.onStartRecording({ currentTarget: { dataset: { skipped: "0" } } });
      am.page.onStopRecording();
      const f = am.page.data.form;
      assert(f.name === "纯牛奶",
        "语音**无标点**时也必须抽出名称（DoD 100；实测：抽不出 = 名称是保存必填项 → 整条语音通道白录），实得 "
        + JSON.stringify(f.name));
      assert(f.prod === "2026-10-01",
        "语音必须能抽出生产日期（中文数字 → 2026-10-01，DoD 75），实得 " + JSON.stringify(f.prod));
      assert(am.page.data.fromSource === "voice",
        "语音回填后来源必须标成 voice，实得 " + JSON.stringify(am.page.data.fromSource));
      // 识别原文必须**展示**给用户（PRD §5.2 F2.7.4 ⑤）
      const vr = am.page.data.voiceResult;
      assert(vr && typeof vr.text === "string" && vr.text.length > 0,
        "语音结果浮层必须带上**识别原文**（用户要能自己核对），实得 " + JSON.stringify(vr));
    } finally { aiMod.asr = orig; }
  } finally { am.dispose(); }
});

check("识别密钥由**用户在设置页自配**：能保存、能清除、能掩码回显，且**绝不明文**回显（DoD 98 / §5.5）", () => {
  const am = loadMiniPage("pages/settings/index.js");
  try{
    // ① 设置页必须有「保存 / 清除」两个入口
    const src = stripComments(read("miniprogram/pages/settings/index.js"));
    assert(/onSaveAiKey/.test(src), "设置页必须有保存密钥的入口");
    assert(/onClearAiKey/.test(src), "设置页必须有清除密钥的入口");
    // ② 输入框必须是**密码型**（明文回显 = 密钥暴露在屏幕上）
    const wxml = read("miniprogram/pages/settings/index.wxml");
    assert(/password/.test(wxml), "密钥输入框必须是 password 型（不得明文回显）");
    // ③ 保存 → 状态显示掩码，明文不出现
    //    ⚠️ **必须先备好 DB** —— 设置页的 render 读 DB.notify / DB.analytics，DB 为 null 直接崩
    am.core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [], items: []
    });
    am.page.onLoad({});
    am.page.onAiKeyInput({ detail: { value: "sk-abcdefghijklmnop" } });
    am.page.onSaveAiKey();
    const masked = am.page.data.aiKeyStatus || "";
    assert(masked.indexOf("sk-abcdefghijklmnop") < 0, "保存后状态里**不得**出现明文密钥，实得 " + masked);
    assert(/•|…|\*{2,}/.test(masked), "保存后状态必须显示**掩码**，实得 " + masked);
    // ④ 清除 → 状态回到「未配置」
    am.page.onClearAiKey();
    assert(!/•/.test(am.page.data.aiKeyStatus || ""),
      "清除后状态仍显示掩码，实得 " + am.page.data.aiKeyStatus);
    // ⑤ 页面层**不得**自己存密钥（只能交给 ai.js）→ 不出现 setStorage 的密钥写入
    assert(!/setStorageSync\s*\(\s*["']shelf-life-manager-v1_aikey/.test(src),
      "设置页**不得**自己写密钥的 storage key（只能走 ai.setKey，密钥口径要唯一）");
  } finally { am.dispose(); }
});


/* ============================================================
 * 批次 r29（2026-10-24）：**一致性复核**后的修复 —— 小程序端守卫
 * ============================================================ */
check("r29 · 编辑时只有到期日**真的变了**才清 alerted/ackAt/handledAt【§7.4】", () => {
  // ⚠️ **r29 前**：小程序端**无条件沿用**旧值 → 改了到期日也不清 → 档位不会重走
  //   （与原型**方向相反**的两个 bug：原型是「任何编辑都清」）。
  const a = loadMiniPage("pages/add/index.js");
  const core = require(path.join(MINI, "utils", "core.js"));
  const storageMod = require(path.join(MINI, "utils", "storage.js"));
  const realCommit = storageMod.commit;
  storageMod.commit = function(apply){ const r = apply(); return { then: function(fn){ fn(r); return this; } }; };
  try{
    const prod = core.toISO(core.addDays(core.today(), -10));
    const mkItem = function(){
      return { id:"e1", name:"测试件", cat:"c_med", prod:prod, shelfVal:10, shelfUnit:"d",
               openDate:"", openVal:"", openUnit:"m", directExpiry:"", note:"", createdAt:Date.now(),
               alerted:"d3", ackAt:123, handledAt:456, demo:false };
    };
    const formOf = function(patch){
      return Object.assign({ cat:"c_med", name:"测试件", prod:prod, shelfVal:"10", shelfUnit:"d",
                             openDate:"", openVal:"", openUnit:"m", directExpiry:"", note:"" }, patch || {});
    };
    const run = function(form, item){
      a.core.setDB({ schemaVersion:2, threshold:7, notify:true, dnd:false, analytics:true,
        continuousMode:false, defaultTool:null, deviceId:"d-probe-00000000",
        categories:[{ id:"c_med", name:"药品", def:true, order:3 }], items:[item] });
      a.page.editingId = item.id;
      a.page.data.form = form;
      a.page.onSave();
      return a.core.getDB().items[0];
    };
    // ① 只改名字（到期日没变）→ 确认态必须**保留**
    let it = run(formOf({ name:"改名了" }), mkItem());
    assert(it.alerted === "d3" && it.ackAt === 123 && it.handledAt === 456,
      "只改名字（到期日没变）→ alerted/ackAt/handledAt 必须**保留**，实际：" + JSON.stringify(it));
    // ② 改了生产日期（到期日变了）→ 必须**清空**
    const prod2 = core.toISO(core.addDays(core.today(), -5));
    it = run(formOf({ prod:prod2 }), mkItem());
    assert(it.alerted === "" && it.ackAt === null && it.handledAt === null,
      "改了生产日期（到期日变了）→ alerted/ackAt/handledAt 必须**清空**，实际：" + JSON.stringify(it));
  } finally { storageMod.commit = realCommit; a.dispose(); }
});

check("r29 · 校验失败必须上报 add_fail，且 fail_field = **具体出错字段**【§12】", () => {
  // ⚠️ **r29 前**：小程序端**只在写盘失败时报**（恒为 "form"）→ 枚举里 5 个取值全是**死值**。
  const a = loadMiniPage("pages/add/index.js");
  try{
    const core = require(path.join(MINI, "utils", "core.js"));
    const today = core.toISO(core.today());
    a.core.setDB({ schemaVersion:2, threshold:7, notify:true, dnd:false, analytics:true,
      continuousMode:false, defaultTool:null, deviceId:"d-probe-00000000",
      categories:[{ id:"c_med", name:"药品", def:true, order:3 }], items:[] });
    a.page.data.form = { cat:"c_med", name:"", prod:today, shelfVal:"6", shelfUnit:"d",
                          openDate:"", openVal:"", openUnit:"m", directExpiry:"", note:"" };
    a.page.onSave();
    const reps = a.actions.filter(x => x.kind === "report" && x.name === "add_fail");
    assert(reps.length === 1, "校验失败应上报 1 次 add_fail，实际 " + reps.length);
    const ff = reps[0].payload.fail_field;
    assert(ff === "name", "fail_field 必须是**具体出错字段**（此处 name），实际：" + JSON.stringify(ff));
    assert(["cat","name","prod","shelf","open","form"].indexOf(ff) >= 0,
      "fail_field 必须落在 §12 的枚举闭集 {cat,name,prod,shelf,open,form} 内");
  } finally { a.dispose(); }
});

check("r29 · detail_view：日期无效时**不上报 remaining_days**【§12 总则】", () => {
  // ⚠️ **r29 前**：小程序端恒报 `remaining_days: 0` → 后台会读成「剩余 0 天」（原型一直是不报的）。
  const dm = loadMiniPage("pages/detail/index.js");
  try{
    const bad = { id:"inv1", name:"无效件", cat:"c_med", prod:"", shelfVal:"", shelfUnit:"m",
                  openDate:"", openVal:"", openUnit:"m", directExpiry:"", note:"", createdAt:Date.now() };
    dm.page.onLoad({ id:"inv1" });
    dm.core.setDB({ schemaVersion:2, threshold:7, notify:true, dnd:false, analytics:true,
      continuousMode:false, defaultTool:null, deviceId:"d-probe-00000000",
      categories:[{ id:"c_med", name:"药品", def:true, order:3 }], items:[bad] });
    dm.resolveReady();
    const reps = dm.actions.filter(x => x.kind === "report" && x.name === "detail_view");
    assert(reps.length === 1, "应上报 1 次 detail_view，实际 " + reps.length);
    assert(!("remaining_days" in reps[0].payload),
      "日期无效时**不得**上报 remaining_days（上报 0 会被后台读成「剩余 0 天」），实际：" +
      JSON.stringify(reps[0].payload));
  } finally { dm.dispose(); }
});

check("r29 · 小程序端语音 / OCR 结果文案必须逐字等于 PRD §5.2 F2.7.4 ④", () => {
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const prd = fs.readFileSync(path.join(ROOT, "docs", "PRD.md"), "utf8");
  const L = i18n.ns("add");
  const pairs = [
    ["voiceResultFilled", "已填入 {n} 项，未识别到的字段请手填"],
    ["voiceResultNoField", "识别到的内容表单里已经有了，请核对"],
    ["voiceResultEmpty", "没听清，请手填"],
    ["voiceResultError", "识别失败，请手填"],
    ["ocrResultFilled", "已填入 {n} 项，未识别到的字段请手填"],
    ["ocrResultNoField", "识别到的内容表单里已经有了，请核对"]
  ];
  for (const p of pairs){
    assert(L[p[0]] === p[1],
      "i18n 的 " + p[0] + " 必须逐字等于 PRD §5.2 F2.7.4 ④：" + JSON.stringify(p[1]) +
      "，实际：" + JSON.stringify(L[p[0]]));
    assert(prd.indexOf(p[1].replace("{n}", "N")) >= 0, "PRD §5.2 F2.7.4 ④ 必须写死：" + p[1]);
  }
  // ⚠️ **不得**把「识别成功但没抽出字段」（no_field）说成「没听出 / 没识别出」——
  //   那是 empty（没听清）的语义 → 谎报失败会让用户以为要重录一遍（DoD 74⑤ / DoD 84）。
  assert(L.voiceResultNoField.indexOf("没听") < 0, "no_field（识别成功）不得说成「没听…」");
  assert(L.ocrResultNoField.indexOf("没识别出") < 0, "no_field（识别成功）不得说成「没识别出…」");
});

check("r29 · 关闭识别结果浮层必须给一条反馈（含「请核对后再保存」）【§5.2 F2.7.4 ④】", () => {
  // ⚠️ **r29 前**：小程序端 `onCloseVoiceResult` / `onCloseOcrResult` **什么都不弹** →
  //   用户关掉浮层后收不到「请核对」这个信号（原型一直有）。
  const a = loadMiniPage("pages/add/index.js");
  try{
    a.page.data.voiceResult = { kind:"filled", n:3, compound:false, text:"纯牛奶 生产日期…" };
    a.page.onCloseVoiceResult();
    const ts = a.actions.filter(x => x.kind === "toast");
    assert(ts.length === 1, "关闭 filled 浮层应弹 1 条 toast，实际 " + ts.length);
    assert(ts[0].payload.title === "已填入 3 项，请核对后再保存",
      "关闭浮层的 toast 必须逐字等于原型口径（含「请核对后再保存」），实际：" +
      JSON.stringify(ts[0].payload.title));
    a.page.data.voiceResult = { kind:"no_field", n:0, compound:false, text:"" };
    a.page.onCloseVoiceResult();
    const ts2 = a.actions.filter(x => x.kind === "toast");
    assert(ts2.length === 2 && ts2[1].payload.title === "识别到的内容表单里已经有了",
      "关闭 no_field 浮层也必须有反馈，实际：" + JSON.stringify(ts2.map(x => x.payload.title)));
  } finally { a.dispose(); }
});

check("r29 · 识别结果浮层：标题按结果分 + 必须有重试入口【§5.2 F2.7.4 ④】", () => {
  const wxml = fs.readFileSync(path.join(MINI, "pages", "add", "index.wxml"), "utf8");
  const js = fs.readFileSync(path.join(MINI, "pages", "add", "index.js"), "utf8");
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const L = i18n.ns("add");
  assert(wxml.indexOf("wx:if=\"{{ocrResult.kind === 'empty'}}\"") >= 0, "OCR 浮层标题必须按结果分（empty）");
  assert(wxml.indexOf("wx:elif=\"{{ocrResult.kind === 'error'}}\"") >= 0, "OCR 浮层标题必须按结果分（error）");
  assert(wxml.indexOf("wx:if=\"{{voiceResult.kind === 'empty'}}\"") >= 0, "语音浮层标题必须按结果分（empty）");
  assert(wxml.indexOf("catchtap=\"onOcrAgain\"") >= 0, "OCR 浮层必须有「再拍一张」重试入口");
  assert(wxml.indexOf("catchtap=\"onVoiceAgain\"") >= 0, "语音浮层必须有「再录一次」重试入口");
  assert(L.ocrAgain === "再拍一张" && L.voiceAgain === "再录一次", "重试入口文案必须与原型一致");
  assert(/onOcrAgain\s*\(\s*\)\s*\{/.test(js), "页面层必须实现 onOcrAgain（不能只有 WXML 没有实现）");
  assert(/onVoiceAgain\s*\(\s*\)\s*\{/.test(js), "页面层必须实现 onVoiceAgain（不能只有 WXML 没有实现）");
});

/* =====================================================================================
 * 【DoD 104】识别结果分类收口 + 失败可诊断（r33）
 * -------------------------------------------------------------------------------------
 * ⚠️ **r33 之前的三个活缺陷**（都是「看起来有、实则不可用」）：
 *   ① `voice_result` / `ocr_result` 的 `result` 枚举里 **"error" 是死枚举** ——
 *      失败路径**根本不上报** → 后台永远看不到失败率；
 *   ② 失败原因**全塌缩**成「识别失败，请手填」→ 用户分不清该重录 / 查网络 / 查密钥，
 *      更**不知道自己撞上了「后台没配 request 合法域名」的那个版本**（§14.5 L3 #15）；
 *   ③ 语音通道把「上游返回空文本」判成 `error`，而**同一页面的 OCR 通道判成 `empty`**
 *      → 点两次得到两套说法。
 * ===================================================================================== */

check("r33 · 域名未配置必须能与「网络不通」区分开（发布前置的唯一信号）【DoD 104】", () => {
  const ai = require(path.join(MINI, "utils", "ai.js"));
  assert(typeof ai.networkFailCode === "function",
    "ai.js 必须导出 networkFailCode（域名拦截判定）");
  assert(ai.networkFailCode({ errMsg: "request:fail url not in domain list" }) === "domain_blocked",
    "errMsg 含 `not in domain list` → 必须判成 domain_blocked（后台没配 request 合法域名）");
  assert(ai.networkFailCode({ errMsg: "request:fail timeout" }) === "network",
    "普通网络失败 → network（不得一律 domain_blocked）");
  assert(ai.networkFailCode(undefined) === "network", "没有 errMsg → network（不得抛异常）");
  assert(ai.networkFailCode({}) === "network", "空 err 对象 → network（不得抛异常）");
  // ⚠️ **端到端**：真实的 asr() 在 wx 桩的 fail 分支里必须 reject 成 domain_blocked ——
  //   第四闸的 check() 是**同步**的 → 用子进程跑真 Promise
  //   （否则这条链路又退化成「只验了纯函数，没验接线」）。
  const script = [
    "const ai = require(" + JSON.stringify(path.join(MINI, "utils", "ai.js")) + ");",
    "global.wx = {",
    "  getStorageSync: function(){ return 'sk-stubkey00000000'; },",
    "  uploadFile: function(o){ o.fail({ errMsg: 'request:fail url not in domain list' }); }",
    "};",
    "ai.asr('/tmp/stub-voice.aac').then(",
    "  function(){ console.log('RESOLVED'); },",
    "  function(e){ console.log('REJECT:' + e.message); });"
  ].join("\n");
  const out = execFileSync(process.execPath, ["-e", script], { encoding: "utf8" });
  assert(out.indexOf("REJECT:domain_blocked") >= 0,
    "真实的 ai.asr() 在「域名不在白名单」时必须 reject 成 domain_blocked，实得：" + out.trim());
});

check("r33 · 识别失败**必须上报**（result=error + err=原因分类）且浮层**按原因给因**【DoD 104】", () => {
  const am = loadMiniPage("pages/add/index.js");
  const aiMod = require(path.join(MINI, "utils", "ai.js"));
  const orig = aiMod.asr;
  try{
    // ⚠️ **假 thenable**：第四闸的 check() 是**同步**的 → 用同步的 then/catch 驱动失败分支。
    aiMod.asr = function(){
      return { then: function(){ return { catch: function(fn){ fn(new Error("domain_blocked")); } }; } };
    };
    am.core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: []
    });
    am.page.onLoad({});
    am.page.onStartRecording({ currentTarget: { dataset: { skipped: "0" } } });
    am.page.onStopRecording();
    // ① 浮层：kind="error" + err 分类 + **指名域名白名单**
    const vr = am.page.data.voiceResult;
    assert(vr && vr.kind === "error",
      "识别失败必须给 kind=\"error\" 的浮层，实得 " + JSON.stringify(vr && vr.kind));
    assert(vr.err === "domain_blocked",
      "浮层必须带上失败原因分类（实得 " + JSON.stringify(vr.err) + "）");
    assert(vr.errTitle && String(vr.errTitle).length > 0, "失败浮层必须有标题（不得空白）");
    assert(/域名|白名单/.test(String(vr.errTitle) + String(vr.errHint || "")),
      "域名被拦时文案必须**指名**「域名白名单」——否则用户不知道自己撞上了没配域名的版本");
    // ② 埋点：**必须**上报一次 voice_result，result="error" + err=分类
    const evs = am.trackLog().filter(function(e){ return e.name === "voice_result"; });
    assert(evs.length === 1,
      "识别失败**必须上报** 1 次 voice_result（此前失败路径根本不上报 → error 是死枚举），实得 " + evs.length);
    const p = evs[0].payload || evs[0];
    assert(p.result === "error", "失败上报的 result 必须是 error，实得 " + JSON.stringify(p.result));
    assert(p.err === "domain_blocked",
      "失败上报必须带 err=原因分类（只报分类，不报上游返回体），实得 " + JSON.stringify(p.err));
    // ③ 不得泄露识别文本 / 密钥 / 上游返回体（§12 白名单硬约束）
    const FRAME = ["name", "ts", "session_id", "device_id", "item_count"];
    for (const k of Object.keys(p)){
      if (FRAME.indexOf(k) >= 0) continue;
      assert(["result", "text_len", "duration_ms", "filled", "err"].indexOf(k) >= 0,
        "失败上报带了不在白名单里的字段「" + k + "」（§12）");
    }
    assert(String(p.text_len) === "0", "失败时没有识别文本 → text_len 必须是 0，实得 " + JSON.stringify(p.text_len));
  } finally { aiMod.asr = orig; am.dispose(); }
});

check("r33 · 上游返回空文本必须判成 `empty`（「没听清」），不得判成 `error`【DoD 104】", () => {
  const am = loadMiniPage("pages/add/index.js");
  const aiMod = require(path.join(MINI, "utils", "ai.js"));
  const orig = aiMod.asr;
  try{
    aiMod.asr = function(){
      return { then: function(fn){ fn({ text: "", duration: 1000 }); return { catch: function(){} }; } };
    };
    am.core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: []
    });
    am.page.onLoad({});
    am.page.onStartRecording({ currentTarget: { dataset: { skipped: "0" } } });
    am.page.onStopRecording();
    // ① 分类：上游**成功返回**了（只是没给字）→ empty，不是 error
    const vr = am.page.data.voiceResult;
    assert(vr && vr.kind === "empty",
      "上游返回空文本 → 必须判成 empty（「没听清」），实得 " + JSON.stringify(vr && vr.kind));
    // ② 上报：`empty` 此前也是**死枚举**（语音端空文本被判成 error → 压根没上报过）
    const evs = am.trackLog().filter(function(e){ return e.name === "voice_result"; });
    assert(evs.length === 1, "空文本也必须上报 1 次 voice_result，实得 " + evs.length);
    const p = evs[0].payload || evs[0];
    assert(p.result === "empty", "空文本上报的 result 必须是 empty，实得 " + JSON.stringify(p.result));
    assert(!p.err, "空文本**不是失败** → 不得带 err，实得 " + JSON.stringify(p.err));
  } finally { aiMod.asr = orig; am.dispose(); }
});

check("r33 · 图片通道的空文本**也必须上报**（此前 OCR 的 empty 是死枚举）【DoD 104】", () => {
  const am = loadMiniPage("pages/add/index.js", { chooseMedia: "ok" });
  const aiMod = require(path.join(MINI, "utils", "ai.js"));
  const orig = aiMod.ocr;
  try{
    // ⚠️ **假 thenable**：真实 `ai.ocr` 返回的是 Promise → `.then` 回调在**微任务**里跑，
    //   而第四闸的 check() 是**同步**的 → 必须用同步 thenable 才能在断言里看到结果。
    aiMod.ocr = function(){
      return { then: function(fn){ fn({ text: "" }); return { catch: function(){} }; } };
    };
    am.core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: []
    });
    am.page.onLoad({});
    am.page.onOcrEntry();
    const or = am.page.data.ocrResult;
    assert(or && or.kind === "empty",
      "上游没识别出文字 → 必须判成 empty，实得 " + JSON.stringify(or && or.kind));
    const evs = am.trackLog().filter(function(e){ return e.name === "ocr_result"; });
    assert(evs.length === 1,
      "图片通道空文本**必须上报** 1 次 ocr_result（此前是死枚举 → 后台看不到「拍了但没认出来」），实得 " + evs.length);
    const p = evs[0].payload || evs[0];
    assert(p.result === "empty", "空文本上报的 result 必须是 empty，实得 " + JSON.stringify(p.result));
  } finally { aiMod.ocr = orig; am.dispose(); }
});

check("r33 · 未配置密钥时这次尝试**也必须上报**（err=no_key）【DoD 104】", () => {
  const am = loadMiniPage("pages/add/index.js", { noKey: true });
  try{
    am.core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: []
    });
    am.page.onLoad({});
    am.page.onStartRecording({ currentTarget: { dataset: { skipped: "0" } } });
    const evs = am.trackLog().filter(function(e){ return e.name === "voice_result"; });
    assert(evs.length === 1,
      "未配置密钥时这次尝试也必须上报（用户只会说「这功能点不动」，不查后台），实得 " + evs.length);
    const p = evs[0].payload || evs[0];
    assert(p.result === "error", "未配置密钥 → result=error，实得 " + JSON.stringify(p.result));
    assert(p.err === "no_key", "未配置密钥 → err=no_key，实得 " + JSON.stringify(p.err));
    // 不得申请麦克风（DoD 76 的既有口径，不能被这次上报改坏）
    assert(!am.actions.some(function(a){ return a.kind === "authorize"; }),
      "未配置密钥时**不得**申请麦克风权限");
  } finally { am.dispose(); }
});

check("r33 · 识别失败的**文案闭环**：每个失败原因都必须有一句人话 + 一个合法动作【DoD 104】", () => {
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const core = require(path.join(MINI, "utils", "core.js"));
  const L = i18n.ns("add");
  const KINDS = core.AI_ERROR_KINDS;
  assert(Array.isArray(KINDS) && KINDS.length === 11,
    "AI_ERROR_KINDS 必须是 11 个分类，实得 " + JSON.stringify(KINDS));
  const tKeys = Object.keys(L.aiErrTitle || {});
  const hKeys = Object.keys(L.aiErrHint || {});
  assert(tKeys.length === KINDS.length && hKeys.length === KINDS.length,
    "i18n 的 aiErrTitle / aiErrHint 必须**逐个**覆盖 11 个原因（少一个 → 该原因落回兜底 = 又变回不可诊断）" +
    "，实得 title " + tKeys.length + " / hint " + hKeys.length);
  for (const k of KINDS){
    assert(tKeys.indexOf(k) >= 0, "i18n aiErrTitle 缺少原因「" + k + "」");
    assert(hKeys.indexOf(k) >= 0, "i18n aiErrHint 缺少原因「" + k + "」");
    assert(String(L.aiErrTitle[k]).trim().length > 0, "原因「" + k + "」必须有标题（不得空白）");
    assert(String(L.aiErrHint[k]).trim().length > 0, "原因「" + k + "」必须有下一步说明（不得空白）");
    // ⚠️ **每条都得说清「手填一直可用」**（识别是可选通道，它的失败不该让人以为功能坏了）
    assert(String(L.aiErrHint[k]).indexOf("手填") >= 0,
      "原因「" + k + "」的说明必须提到「手填一直可用」（§5.2 F2.7.6）");
  }
  // 需要带到设置页的原因必须是闭集的子集
  for (const k of (L.aiErrNeedSetting || [])){
    assert(KINDS.indexOf(k) >= 0, "aiErrNeedSetting 里有不在闭集内的原因「" + k + "」");
  }
  // ⚠️ **域名被拦**必须指名（发布前置的唯一信号）
  assert(/域名|白名单/.test(String(L.aiErrTitle.domain_blocked) + String(L.aiErrHint.domain_blocked)),
    "domain_blocked 的文案必须**指名**「域名白名单」");
  // ⚠️ **不得**出现「台账」（术语纪律 DoD 95）
  for (const k of KINDS){
    assert(String(L.aiErrTitle[k]).indexOf("台账") < 0 && String(L.aiErrHint[k]).indexOf("台账") < 0,
      "原因「" + k + "」的文案里不得出现「台账」（DoD 95）");
  }
});

check("r33 · 语音与图片两个通道的失败分类**必须同源**（不得各写一份映射）【DoD 104】", () => {
  const js = fs.readFileSync(path.join(MINI, "pages", "add", "index.js"), "utf8");
  const uses = (js.match(/core\.classifyAiError\(/g) || []).length;
  assert(uses >= 2,
    "两条通道的失败分类都必须走 `core.classifyAiError`（共用同一份映射），实得 " + uses + " 处调用");
  // ⚠️ **不得**在页面层自己写死映射表（各写一份 = 两套真相）
  assert(!/domain_blocked\s*:\s*"/.test(js),
    "页面层**不得**私藏一份错误码 → 分类的映射表（必须用 core.classifyAiError）");
  const coreSrc = fs.readFileSync(path.join(MINI, "utils", "core.js"), "utf8");
  assert(coreSrc.indexOf("AI_ERROR_KINDS") >= 0, "core.js 必须持有分类闭集（两端共用的单一事实源）");
});

check("r29 · 小程序端 home_view 必须带 unread_count【§12 / §1.5 分母】", () => {
  const h = loadMiniPage("pages/home/index.js");
  try{
    h.core.setDB({ schemaVersion:2, threshold:7, notify:true, dnd:false, analytics:true,
      continuousMode:true, defaultTool:null, deviceId:"d-probe-00000000",
      categories:[{ id:"c_med", name:"药品", def:true, order:3 }], items:[] });
    h.page.onShow();
    h.resolveReady();
    const reps = h.actions.filter(x => x.kind === "report" && x.name === "home_view");
    assert(reps.length === 1, "应上报 1 次 home_view，实际 " + reps.length);
    assert(typeof reps[0].payload.unread_count === "number",
      "home_view 必须带 unread_count（§1.5 点击率分母的唯一来源），实际：" +
      JSON.stringify(reps[0].payload));
  } finally { h.dispose(); }
});


check("r29 · voice_result 的 duration_ms 必须是**真实采集值**，不得恒为 0【§12】", () => {
  // ⚠️ §12 对 `ocr_result` 明写「**不得**补一个 `duration_ms: 0`」（那是假字段）——
  //   小程序端在**语音**通道上做的正是同一件事（恒报 0 → 后台读成「时长 0 毫秒」），
  //   而原型报的是真实时长 → 两端对同一字段的值**不可比**。
  const js = fs.readFileSync(path.join(MINI, "pages", "add", "index.js"), "utf8");
  assert(!/duration_ms:\s*0\s*,/.test(js),
    "小程序端**不得**把 duration_ms 写死 0（假字段：后台会读成「时长 0 毫秒」）");
  assert(/duration_ms:\s*Number\(duration\)\s*\|\|\s*0/.test(js),
    "小程序端必须上报 `RecorderManager.onStop` 回调里的真实时长");
});

check("r29 · 未配置密钥时点「清除」不得谎报「已清除识别密钥」【§5.5】", () => {
  // ⚠️ **r29 前**：小程序端 `onClearAiKey` 没有「未配置」分支 → 界面报一件**没发生**的事。
  const am = loadMiniPage("pages/settings/index.js", { noKey:true });
  try{
    am.page.onClearAiKey();
    const ts = am.actions.filter(x => x.kind === "toast");
    assert(ts.length === 1, "未配置时点清除应弹 1 条 toast，实际 " + ts.length);
    assert(ts[0].payload.title === "还没有配置密钥",
      "未配置密钥时必须提示「还没有配置密钥」，不得谎报「已清除识别密钥」，实际：" +
      JSON.stringify(ts[0].payload.title));
  } finally { am.dispose(); }
});


/* =====================================================================================
 * 【DoD 106⑦】一次尝试只回填一次、只上报 1 次（r36）
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么要有这三条**：r36 实测抓到两个真 bug ——
 *   ① **双上报**：此前「兜底回填报一次 + 合并后再报一次」→ 后台看到**两条 `result` 不同的
 *      同一次尝试**（且第二条的 `filled` 只数「第二次新填的」→ 计数偏小）；
 *   ② **兜底占位**：此前「兜底先行 → 再覆盖」→ 兜底先把字段占住 → 大模型的更准值**再也填不进去**
 *      （与 PRD「主路径优先、兜底补空」正好相反）。
 * ⚠️ **灵敏度**：每条都要能区分真实现与假实现 —— 喂「已知坏样本」必须红。
 * ===================================================================================== */
check("r36 · 一次尝试只上报 1 次 + 抽取失败静默兜底（不得上报 error）【DoD 106】", () => {
  const am = loadMiniPage("pages/add/index.js");     // ⚠️ 默认桩 = 大模型不可用（reject）
  const aiMod = require(path.join(MINI, "utils", "ai.js"));
  const origAsr = aiMod.asr;
  try{
    aiMod.asr = function(){
      return { then: function(fn){
        fn({ text: "纯牛奶，生产日期是二零二六年十月二十四日，保质期六个月。", duration: 1200 });
        return { catch: function(){} };
      } };
    };
    am.core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: []
    });
    am.page.onLoad({});
    am.page.onStartRecording({ currentTarget: { dataset: { skipped: "0" } } });
    am.page.onStopRecording();
    // ① **恰好一次**（r36 实测的 bug：这里曾是 2 次）
    const evs = am.trackLog().filter(function(e){ return e.name === "voice_result"; });
    assert(evs.length === 1,
      "一次尝试必须**恰好上报 1 次** voice_result（r36 实测：兜底 + 合并各报一次 → 后台看到两条 result 不同的同一次尝试），实得 " + evs.length);
    const p = evs[0].payload || evs[0];
    // ② **抽取失败 ≠ 识别失败**：ASR 已成功 → 抽取失败只是退回兜底 → 不得报 error
    assert(p.result !== "error",
      "抽取失败**不得**判成 `error`（ASR 已成功 → 识别没失败；报 error = 谎报失败 → 用户以为服务坏了），实得 " + p.result);
    assert(!p.err, "抽取失败**不得**上报 err（那是「请求或服务失败」的语义），实得 " + JSON.stringify(p.err));
    assert(p.result === "filled",
      "抽取失败后必须按**兜底结果**分类（规则解析器抽到了 → `filled`），实得 " + p.result);
    // ③ `filled` 必须是**本次实际填入的字段数**（不是「第二次新填的」）
    assert(Number(p.filled) === 3,
      "filled 必须是本次实际填入的字段数（r36 实测：只数第二次新填的 → 偏小），实得 " + p.filled);
    // ⚠️ **duration_ms 不在这里断言** —— 它来自 `RecorderManager.onStop` 的回调（录音机桩不提供时长），
    //   那条守卫是 r29 的**静态**断言（`duration_ms` 不得写死 0）。
  } finally { aiMod.asr = origAsr; am.dispose(); }
});

check("r36 · 主路径优先 + 结算后**一次性**回填（兜底不得占住字段）【DoD 106】", () => {
  // ⚠️ **灵敏度样本**：规则解析器从这句里抽出生产日期 2026-10-24；
  //   大模型给的是 **2026-10-25** → 若实现是「兜底先行 → 再覆盖」，
  //   兜底先把 `prod` 占住 → 大模型的值**填不进去** → 实得 2026-10-24（错）。
  const am = loadMiniPage("pages/add/index.js", {
    extractRaw: { name: "纯牛奶", prodDate: "2026-10-25", shelfVal: 6, shelfUnit: "m" }
  });
  const aiMod = require(path.join(MINI, "utils", "ai.js"));
  const origAsr = aiMod.asr;
  try{
    aiMod.asr = function(){
      return { then: function(fn){
        fn({ text: "纯牛奶，生产日期是二零二六年十月二十四日，保质期六个月。", duration: 1200 });
        return { catch: function(){} };
      } };
    };
    am.core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: []
    });
    am.page.onLoad({});
    am.page.onStartRecording({ currentTarget: { dataset: { skipped: "0" } } });
    am.page.onStopRecording();
    // ① **主路径的值必须赢**（主路径优先、兜底补空）
    const f = am.page.data.form;
    assert(f.prod === "2026-10-25",
      "主路径（大模型）的生产日期必须优先（r36 实测：兜底先行会把字段占住 → 更准的值再也填不进去），实得 " +
      JSON.stringify(f.prod));
    assert(f.name === "纯牛奶" && String(f.shelfVal) === "6" && f.shelfUnit === "m",
      "合并结果的字段必须都落进表单，实得 " + JSON.stringify({ n: f.name, v: f.shelfVal, u: f.shelfUnit }));
    // ② 仍然**恰好上报 1 次**
    const evs = am.trackLog().filter(function(e){ return e.name === "voice_result"; });
    assert(evs.length === 1, "抽取成功时也必须**恰好上报 1 次** voice_result，实得 " + evs.length);
    const p = evs[0].payload || evs[0];
    assert(p.result === "filled" && Number(p.filled) === 3,
      "抽取成功 → `filled` 且 filled=3（本次实际填入的字段数），实得 " + p.result + "/" + p.filled);
  } finally { aiMod.asr = origAsr; am.dispose(); }
});

check("r36 · 规则兜底路径也必须能判出 `no_field`（**不是** `not_extracted`）【DoD 106】", () => {
  const am = loadMiniPage("pages/add/index.js");
  const aiMod = require(path.join(MINI, "utils", "ai.js"));
  const origAsr = aiMod.asr;
  try{
    aiMod.asr = function(){
      return { then: function(fn){
        fn({ text: "纯牛奶，生产日期是二零二六年十月二十四日，保质期六个月。", duration: 1200 });
        return { catch: function(){} };
      } };
    };
    am.core.setDB({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true, defaultTool: null, deviceId: "d-probe-00000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 2 }],
      lastCategory: null, lastShelfByCat: {}, items: []
    });
    am.page.onLoad({});
    // ⚠️ **表单已满**（用户手填过）→ 识别抽到了字段、但一个都填不进去
    const form = Object.assign({}, am.page.data.form);
    form.name = "我手写的名字"; form.prod = "2026-10-01"; form.shelfVal = 3; form.shelfUnit = "d";
    am.page.setData({ form: form });
    am.page.onStartRecording({ currentTarget: { dataset: { skipped: "0" } } });
    am.page.onStopRecording();
    // ① **必须判成 `no_field`** —— 规则解析器**确实抽到了字段**
    //    ⚠️ r36 实测真 bug：规则解析器原先**不产出 `extracted` 计数** →
    //      「抽到了但填不进去」被误判成 `not_extracted` → 谎报「没听出物品信息，请重录」。
    const vr = am.page.data.voiceResult;
    assert(vr && vr.kind === "no_field",
      "兜底路径抽到了字段但表单里已有 → 必须 `no_field`（**不是** `not_extracted`），实得 " + JSON.stringify(vr && vr.kind));
    // ② 不得覆盖用户手填的内容
    const f2 = am.page.data.form;
    assert(f2.name === "我手写的名字" && f2.prod === "2026-10-01",
      "不得覆盖用户已手填的内容，实得 " + JSON.stringify(f2.name) + "/" + JSON.stringify(f2.prod));
    // ③ 上报也必须是 `no_field` + 恰好一次
    const evs = am.trackLog().filter(function(e){ return e.name === "voice_result"; });
    assert(evs.length === 1, "兜底路径也必须**恰好上报 1 次** voice_result，实得 " + evs.length);
    const p = evs[0].payload || evs[0];
    assert(p.result === "no_field",
      "上报的 result 必须是 `no_field`（与浮层同一口径），实得 " + p.result);
  } finally { aiMod.asr = origAsr; am.dispose(); }
});

check("r36 · 抽取请求必须带**超时上限**（否则网络不通时用户干等 60 秒）【DoD 106】", () => {
  const js = fs.readFileSync(path.join(MINI, "utils", "ai.js"), "utf8");
  assert(/EXTRACT_TIMEOUT\s*=\s*8000/.test(js),
    "抽取的超时上限必须写死 8000 毫秒（§5.2 F2.7.4）—— wx.request 的默认超时是 60 秒");
  // ⚠️ **必须绑到「抽取那一次请求」** —— 只判「文件里出现过 timeout」会被**图片识别**那次请求喂饱
  const i = js.indexOf("model: EXTRACT_MODEL");
  assert(i > 0, "ai.js 必须有语义抽取请求（model: EXTRACT_MODEL）");
  const reqStart = js.lastIndexOf("wx.request({", i);
  const req = js.slice(reqStart, i);
  assert(/timeout:\s*EXTRACT_TIMEOUT/.test(req),
    "抽取请求必须带 `timeout: EXTRACT_TIMEOUT`（否则抽取迟迟不回 → 用户干等 → 兜底迟迟不接管）");
});

/* ============================================================ 汇总 */
/* ============================================================
 * 埋点白名单的**单一事实源**（PRD §12 / DoD 102 · r30）
 * ------------------------------------------------------------
 * ⚠️ **白名单表必须住在共享层 `core.js` 里，两端共用同一份**：
 *   原型与小程序端各写一份 → 两套真相 → 改 §12 时漏改一端 → **两端上报字段悄悄分叉**
 *   （r29 修的正是这一类病；它是在「两端各有一份」的结构下发生的）。
 * → 断言要守的是**物理同源**，不是「两边内容恰好一样」——
 *   「内容一样」允许有人把表**复制**一份再改 → 下一轮又分叉。
 * ============================================================ */
check("埋点白名单必须来自共享层 core.js（track.js **不得私藏**副本）—— 两端物理同源【DoD 102】", () => {
  const core = require(path.join(MINI, "utils", "core.js"));
  const track = require(path.join(MINI, "utils", "track.js"));
  // ① 运行时**对象同一性**：track 用的必须就是 core 那一份（不是拷贝）
  assert(track.ALLOWED === core.TRACK_ALLOWED,
    "miniprogram/utils/track.js 的白名单**不是** core.TRACK_ALLOWED 本身（像是复制了一份）→ 两端会分叉");
  assert(track.ENUMS === core.TRACK_ENUMS,
    "miniprogram/utils/track.js 的枚举闭集**不是** core.TRACK_ENUMS 本身（像是复制了一份）→ 两端会分叉");
  // ② 源码层：**不得**再出现字面量表（防止有人绕过 core 重新写一份）
  const src = stripComments(read("miniprogram/utils/track.js"));
  assert(src.indexOf("const ALLOWED = {") < 0,
    "track.js 里又出现了一份 ALLOWED 字面量 —— 白名单必须只有 core.js 那**一份**（PRD §12 / DoD 102）");
  assert(src.indexOf("const ENUMS = {") < 0,
    "track.js 里又出现了一份 ENUMS 字面量 —— 枚举闭集必须只有 core.js 那**一份**（PRD §12 / DoD 102）");
  assert(src.indexOf("core.TRACK_ALLOWED") >= 0,
    "track.js 根本没有引用 core.TRACK_ALLOWED —— 白名单必须来自共享层");
  // ③ 共享层里必须真的有这两张表（否则上面两条是空转）
  assert(core.TRACK_ALLOWED && typeof core.TRACK_ALLOWED === "object",
    "core.js 没有导出 TRACK_ALLOWED（共享层缺表）");
  assert(core.TRACK_ENUMS && typeof core.TRACK_ENUMS === "object",
    "core.js 没有导出 TRACK_ENUMS（共享层缺表）");
  assert(Object.keys(core.TRACK_ALLOWED).length >= 21,
    "core.TRACK_ALLOWED 只登记了 " + Object.keys(core.TRACK_ALLOWED).length + " 个事件（应 ≥21）→ 解析口径坏了");
});

/* ============================================================
 * 文档里的「实测规模数字」必须与实测一致（PRD §13 DoD 103 · r31）
 * ------------------------------------------------------------
 * ⚠️ **为什么守卫放在第四闸（本闸）而不是自检**：
 *   ① 「第四闸自己的断言数」只有本闸知道（自检里拿不到，且起子进程会**递归**）；
 *   ② 「自检的断言数」要起一个 selfcheck 子进程来数 → 放在**自检**里会无限递归
 *      （自检 → 自检 → …）→ 只能放在**别的**闸里起。
 *   → 所以**全量核对在本闸**，自检那边只做「能就地实测的那部分 + 定位唯一性」。
 * ⚠️ **本守卫必须是本闸的**最后一条**断言** —— 它读 `CHECKS`（已开始执行的断言数），
 *   只有排在最后，`CHECKS` 才等于第四闸的断言总数（含它自己）。
 * ⚠️ **口径与断言共用同一份实现**（`tools/docnums.js`）→ 自检侧与本闸侧**不会各写一套口径互相比**。
 * ============================================================ */
/* =====================================================================================
 * 【DoD 105】§8.2 组件规格的**语义层**守卫（r34）
 * -------------------------------------------------------------------------------------
 * ⚠️ **与自检那条的分工**：
 *   自检的「三方对账」比的是**尺寸数值**（PRD ↔ 原型 CSS ↔ 小程序 WXSS）；
 *   这三条比的是**尺寸比不出来的东西** —— 类别归属、形状分层、类名语义。
 *   ⚠️ 这类问题正是 §8.2 尺寸对账**抓不到**的：尺寸全对，但「分类标签」和「状态胶囊」
 *   用了同一个类（形状就撞了）→ 用户分不清哪个是分类、哪个是状态。
 * ===================================================================================== */

check("r34 · 分类标签必须是**独立类别** `.tag`，与状态胶囊形状不同（§8.2「分类标签」行 / DoD 38）【DoD 105】", () => {
  const app = read("miniprogram/app.wxss");
  const tm = /\.tag\s*\{([^}]*)\}/.exec(app);
  assert(tm, "小程序端缺少 `.tag` 样式 —— 分类标签不得沿用状态胶囊的 `.pill`（形状必须不同）");
  assert(/border-radius:16rpx/.test(tm[1]),
    "`.tag` 圆角必须是 16rpx（= 8px，原型 `.tag` 实测），实得 " + tm[1]);
  assert(/background:#EFF3F0/.test(tm[1]),
    "`.tag` 底色必须是 #EFF3F0（中性底，不占用状态色通道），实得 " + tm[1]);
  assert(/color:#4E5F57/.test(tm[1]),
    "`.tag` 字色必须是 #4E5F57（同上），实得 " + tm[1]);
  const pm = /\.pill\s*\{([^}]*)\}/.exec(app);
  assert(pm && /border-radius:999rpx/.test(pm[1]),
    "状态胶囊 `.pill` 必须是 999rpx 胶囊 —— 与 `.tag` 形状不同才叫「形状分层」（DoD 38）");
  const hw = read("miniprogram/pages/home/index.wxml");
  assert(/class="tag"/.test(hw),
    "首页物品卡的分类标签必须渲染成 `.tag`（原型 `.tag` = 分类标签）");
  assert(!/class="pill label"/.test(hw),
    "首页物品卡不得再用 `.pill.label` —— 那是「计划提醒 / 默认」标记类，分类标签归 `.tag`");
});

check("r34 · 详情页「编辑物品」必须是**主按钮**、「删除物品」必须是**带红边的危险按钮**（PRD §5.3 / §8.2）【DoD 105】", () => {
  const wxml = read("miniprogram/pages/detail/index.wxml");
  assert(/class="btn-primary op"[^>]*onEdit/.test(wxml),
    "详情页「编辑物品」必须是 `.btn-primary` —— PRD §5.3 明写「绿色「编辑物品」」，原型也是 `.btn-primary`");
  assert(/class="btn-danger op"[^>]*onDelete/.test(wxml),
    "详情页「删除物品」必须是 `.btn-danger`（原型 `.btn-ghost` = 危险按钮）");
  const app = read("miniprogram/app.wxss");
  const dm = /\.btn-danger\s*\{([^}]*)\}/.exec(app);
  assert(dm && /border:2rpx solid #D4786B/.test(dm[1]),
    "危险按钮必须有红边 #D4786B（§8.1：白底 3.14:1）—— 缺了描边就看不出这是危险操作，实得 " + (dm ? dm[1] : "(无)"));
  assert(dm && /height:100rpx/.test(dm[1]),
    "危险按钮高度必须是 100rpx（= 50px，与原型 `.btn-ghost` 一致），实得 " + (dm ? dm[1] : "(无)"));
});

check("r34 · 提醒中心的条目行不得叫 `.row`（与「表单行」同名不同义）【DoD 105】", () => {
  const wxml = read("miniprogram/pages/alert/index.wxml");
  assert(!/class="row[\s"]/.test(wxml),
    "提醒中心的条目行不得用 `.row` —— 它不是表单行（无分割线）→ 与表单行同名不同义（原型用 `.item.alertrow`）");
  assert(/class="alertrow/.test(wxml),
    "提醒中心的条目行必须用 `.alertrow`（对齐原型 `.item.alertrow`）");
});

/* =====================================================================================
 * 【DoD 106】语音抽取按「语义抽取 + 规则保底」实现，三条底线与五类结果不可破（r36）
 * -------------------------------------------------------------------------------------
 * ⚠️ **本闸守「实现侧」**（spec 侧在 `tools/selfcheck.js` 的 DoD 106 断言）：
 *   抽取器真存在 / 兜底真生效 / 三条底线真守住 / 五类结果真分开 / 埋点闭集真匹配 / 语音不碰分类。
 * ⚠️ **每条都要能区分真实现与假实现**（灵敏度）→ 喂「已知坏样本」必须红。
 * ===================================================================================== */
check("r36 · 抽取器必须存在且三条底线守住（客户端校验 / 拒相对日期 / 组合期限整组留空）【DoD 106】", () => {
  const core = require(path.join(ROOT, "miniprogram", "utils", "core.js"));
  assert(typeof core.normalizeExtracted === "function",
    "共享层必须导出 normalizeExtracted（大模型输出的**校验与归一**必须放在客户端）");
  assert(typeof core.mergeExtracted === "function",
    "共享层必须导出 mergeExtracted（主路径 + 规则保底的**合并**，§16.2 #23 已决 A）");
  assert(typeof core.classifyVoiceResult === "function",
    "共享层必须导出 classifyVoiceResult（五类结果的判定）");

  // 底线① 年份区间必须与 `isoFromCn` 同源（1900–2100）—— 实测踩过：写成 9999 时 3026 被放行
  const badYear = core.normalizeExtracted({ prodDate: "3026-10-24" });
  assert(badYear.prod === "",
    "3026 年（超出 1900–2100）必须**留空** —— 模型说 3026 年不等于 2026 年（底线①），实得 " + badYear.prod);
  const okYear = core.normalizeExtracted({ prodDate: "2026-10-24" });
  assert(okYear.prod === "2026-10-24",
    "合法日期必须被接受，实得 " + JSON.stringify(okYear.prod));

  // 底线② 相对日期必须被拒（基准是设备本地日期 → 不许交给模型算）
  const rel = core.normalizeExtracted({ relative: "还有 3 天", prodDate: "2026-10-24" });
  assert(rel.prod === "" && rel.openDate === "" && rel.direct === "",
    "模型若给出相对日期（「还有 3 天」），相关日期必须**全部留空**（底线②：不许交给模型算），实得 " +
    JSON.stringify({ prod: rel.prod, openDate: rel.openDate, direct: rel.direct }));

  // 底线③ 组合期限整组留空（DoD 83-84 不变）
  const comp = core.normalizeExtracted({ compoundShelf: true, shelfVal: 2, shelfUnit: "y" });
  assert(comp.shelfVal === "" && comp.compoundShelf === true,
    "组合期限必须**整组留空**且标记 compoundShelf（底线③ / DoD 83-84），实得 " + JSON.stringify(comp.shelfVal));

  // ⚠️ **「有效期至 X」不是组合期限**（年+月是一个到期日的完整写法）→ 直填组必须能被抽出来
  const dir = core.normalizeExtracted({ directDate: "2027-03-31" });
  assert(dir.direct === "2027-03-31",
    "「有效期到 2027 年 3 月 31 号」必须能抽出**直填组**到期日（§5.2 F2.7.4 / DoD 106③），实得 " + JSON.stringify(dir.direct));
  assert(dir.extracted === 1, "直填组抽出必须计入 extracted 计数，实得 " + dir.extracted);
});

check("r36 · 大模型不可用时**必须回落规则解析器**（保底路径不得被删）【DoD 106】", () => {
  const core = require(path.join(ROOT, "miniprogram", "utils", "core.js"));
  const fb = core.parseVoiceText("纯牛奶生产日期是二零二六年十月二十四日保质期六个月");
  // ⚠️ **灵敏度**：大模型完全不可用（llm = null）→ 合并结果**必须仍然有值**（兜底生效）
  const m = core.mergeExtracted(null, fb);
  assert(m.name === "纯牛奶",
    "大模型不可用时必须**回落规则解析器**（§16.2 #23 已决 A 的「规则保底」），实得 name=" + JSON.stringify(m.name));
  assert(m.shelfVal === "6",
    "兜底路径必须把保质期也抽出来，实得 " + JSON.stringify(m.shelfVal));
  assert(m.usedFallback === true,
    "兜底路径必须被标记（usedFallback）—— 否则无法区分「走了大模型」与「走了兜底」");
  // ⚠️ **主路径优先**：大模型有值时**不得**被兜底覆盖
  const llm = core.normalizeExtracted({ name: "伊利纯牛奶", prodDate: "2026-10-24" });
  const m2 = core.mergeExtracted(llm, fb);
  assert(m2.name === "伊利纯牛奶",
    "主路径（大模型）的结果**优先**，不得被兜底覆盖，实得 " + JSON.stringify(m2.name));
  // ⚠️ **兜底补空**：大模型没抽到的字段 → 用兜底补上（两条路径都不浪费）
  const llm2 = core.normalizeExtracted({ name: "纯牛奶" });
  const m3 = core.mergeExtracted(llm2, fb);
  assert(m3.prod === "2026-10-24",
    "大模型没抽到的字段必须用**兜底结果补空**（主路径优先、兜底补空），实得 " + JSON.stringify(m3.prod));
});

check("r36 · 五类结果必须真分开（`not_extracted` ≠ `no_field`）【DoD 106】", () => {
  const core = require(path.join(ROOT, "miniprogram", "utils", "core.js"));
  // ① 填进去了 → filled
  assert(core.classifyVoiceResult({ extracted: 3 }, ["name", "prod"], true) === "filled",
    "填入 ≥1 项 → `filled`");
  // ② **抽到了但表单里已有** → no_field（不是 not_extracted）
  assert(core.classifyVoiceResult({ extracted: 3 }, [], true) === "no_field",
    "抽到了字段但一个都没填进去（表单里已有）→ `no_field`");
  // ③ **一个都没抽到** → not_extracted（**不得**报 no_field）
  assert(core.classifyVoiceResult({ extracted: 0 }, [], true) === "not_extracted",
    "一个字段都没抽到 → `not_extracted`（**不得**报 `no_field` —— 那会让用户以为重复录入 → 不重录）");
  // ④ 没文本 → empty
  assert(core.classifyVoiceResult({ extracted: 0 }, [], false) === "empty",
    "上游返回空文本 → `empty`（没听清）");
  // ⚠️ **灵敏度（判据方向）**：表单已填满时，抽取可能**完全成功** →
  //   此时 `extracted > 0` → `no_field`；**绝不能**用「填进去几个」倒推「抽到了没」。
  const full = core.classifyVoiceResult({ extracted: 4 }, [], true);
  assert(full === "no_field",
    "「填进去几个」不得倒推「抽到了没」—— 抽取成功但表单已满 → `no_field`，实得 " + full);
});

check("r36 · `result` 埋点闭集必须是**五类**且两端同源【DoD 106】", () => {
  const core = require(path.join(ROOT, "miniprogram", "utils", "core.js"));
  const track = require(path.join(ROOT, "miniprogram", "utils", "track.js"));
  const KINDS5 = ["filled", "no_field", "not_extracted", "empty", "error"];
  // ① 共享层的闭集必须含五类
  const vr = core.TRACK_ENUMS["voice_result.result"];
  const or = core.TRACK_ENUMS["ocr_result.result"];
  assert(vr && vr.length === 5, "core.js 的 voice_result.result 闭集必须是**五类**，实得 " + JSON.stringify(vr));
  assert(or && or.length === 5, "core.js 的 ocr_result.result 闭集必须是**五类**，实得 " + JSON.stringify(or));
  for (const k of KINDS5){
    assert(vr.indexOf(k) >= 0, "voice_result.result 闭集必须含 " + k);
    assert(or.indexOf(k) >= 0, "ocr_result.result 闭集必须含 " + k);
  }
  // ② 小程序端的埋点层必须**物理同源**（不是复制一份）→ 两端不可能分叉
  assert(track.ENUMS === core.TRACK_ENUMS,
    "miniprogram/utils/track.js 的枚举闭集必须**就是** core.TRACK_ENUMS 本身（像是复制了一份）→ 两端会分叉");
  // ③ PRD §12 的两个埋点事件必须逐名含五类（规格 ↔ 实现对账）
  const prd = read("docs/PRD.md");
  const sec12 = (prd.split("## 12. ")[1] || "").split("## 13. ")[0];
  const rowOf = (name)=> (sec12.split("\n").find(l => l.indexOf("`" + name + "`") >= 0 && l.indexOf("|") >= 0) || "");
  for (const ev of ["voice_result", "ocr_result"]){
    const row = rowOf(ev);
    assert(row, "PRD §12 必须有 `" + ev + "` 那一行埋点定义");
    for (const k of KINDS5){
      assert(row.indexOf("**`" + k + "`**") >= 0,
        "PRD §12 `" + ev + "` 的 result 枚举必须含 **" + k + "**（五类闭集 ↔ 实现对账）");
    }
  }
});

check("r36 · 语音通道**不得填、也不得建议**分类（r36 用户明确「这个不做」）【DoD 106】", () => {
  const core = require(path.join(ROOT, "miniprogram", "utils", "core.js"));
  // ① 抽取器**不得**产出分类字段
  const r = core.normalizeExtracted({ name: "纯牛奶", category: "食品", cat: "食品" });
  assert(!("category" in r) && !("cat" in r),
    "抽取结果**不得含分类字段** —— r36 用户明确：分类由用户自行选择，语音不碰分类");
  // ② 回填**不得**动表单的分类
  const form = { name: "", category: "", prod: "", shelfVal: "", openDate: "", openVal: "",
                 directExpiry: "", mode: "shelf", fromVoice: {} };
  const parsed = core.normalizeExtracted({ name: "纯牛奶", prodDate: "2026-10-24", shelfVal: 6, shelfUnit: "m" });
  core.applyVoiceToForm(form, parsed);
  assert(form.category === "",
    "语音回填**不得**填写分类（用户自行选择），实得 " + JSON.stringify(form.category));
  // ③ 页面层**不得**有「建议分类」的痕迹
  const add = read("miniprogram/pages/add/index.js");
  assert(!/catSuggest|suggestCategory|categorySuggest/.test(add),
    "小程序端**不得**有「建议分类」的实现（r36 用户明确不做）");
});

/* =====================================================================================
 * 【DoD 107】百宝箱（第三个工具）：目录项 ≠ 工具注册项 + 不可设为默认 + 占位项只提示（r39）
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么这三条要单独守**：它们是**结构性**约束 —— **功能跑通了也测不出来**：
 *   ① 进 `core.TOOLS` → 工具箱页多出 10 张「点了没反应」的死卡片（目录项 ≠ 工具注册项）；
 *   ② 当默认工具 → 冷启动**落到别的工具**（落点规则硬编码在 `app.js`）→ 界面说谎；
 *   ③ 占位项跳页 → 点了没反应 → 用户眼中的故障。
 * ⚠️ **热区 / i18n / 路由**那几条由本闸的通用断言覆盖（DoD 39 / A1 / A5 / 每页命名空间）。
 * ===================================================================================== */
check("r39 · 百宝箱：目录项与工具注册表分离 + 不可设为默认 + 占位项只提示不跳页【DoD 107】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const core = require(path.join(MINI, "utils", "core.js"));
  // ① 目录项 ≠ 工具注册项：百宝箱与 10 个目录项都不得出现在 `core.TOOLS`
  const toolIds = core.TOOLS.map(function(t){ return t.id; });
  assert(toolIds.indexOf("kit") < 0,
    "百宝箱不得进 core.TOOLS（A2 钉死 core.js 是 prototype/core.js 的逐字节副本）→ 工具箱页只能合并渲染一张卡；实得：" + toolIds.join(","));
  assert(kit.KIT_ITEMS.length === 29,
    "目录项应为 29 个（v1.0 的 10 个 —— 含占位「二维码」，r46 已转上线 + 二期增量 19 个，见 DoD 108~118），实得 " + kit.KIT_ITEMS.length);
  for (const it of kit.KIT_ITEMS){
    assert(toolIds.indexOf(it.id) < 0,
      "目录项「" + it.id + "」不得进 core.TOOLS（会多出一张点了没反应的死卡片）");
  }
  // ② 不可设为默认（默认工具 = 冷启动直达某工具，而落点规则只认 /pages/home/index）
  assert(kit.TOOL.defaultable === false,
    "百宝箱必须**不可**设为默认工具（落点规则硬编码在 app.js：已设默认 → /pages/home/index）");
  const toolsWxml = read("miniprogram/pages/tools/index.wxml");
  assert(/item\.defaultable/.test(toolsWxml),
    "工具箱页的「设为默认 / 取消默认」按钮必须受 defaultable 门控（否则百宝箱会给出一个点了没反应的按钮）");
  // ③ 占位项只提示、不跳页（r46 更新：二维码占位**已转上线** → 当前占位项 0 个；
  //   **机制本身保留** → 任何占位项都不得带 route）
  const planned = kit.KIT_ITEMS.filter(function(i){ return i.status !== "live"; });
  assert(planned.length === 0,
    "r46 起目录项**全部上线**（二维码占位已转 DoD 112 的二维码页），实得占位项 " +
    planned.map(function(p){ return p.id; }).join(","));
  // ⚠️ **正向判据**（不能只靠「占位项 0 个」这种近乎恒真的断言）：
  //   二维码条目**必须**已上线并挂到 qrcode 页 —— 否则「占位转上线」这件事没人守。
  const qrItem = kit.findItem("qr");
  assert(qrItem && qrItem.status === "live" && qrItem.route === "qrcode" && qrItem.mode === "qr",
    "目录项「qr」（二维码）r46 起必须已上线并挂在 qrcode 页（route=qrcode / mode=qr / status=live），实得 " +
    JSON.stringify(qrItem));
  for (const p of planned){
    assert(!p.route,
      "占位项「" + p.id + "」**不得**带 route（带了就可能跳到一个不存在的页面 = 界面说谎）");
  }
  const kitIndexJs = read("miniprogram/pages/kit/index.js");
  assert(/status\s*!==\s*"live"/.test(kitIndexJs),
    "目录页必须按 status 拦掉占位项（只提示、不跳页）");
});

/* =====================================================================================
 * 【DoD 108】二期第一批（房贷 / 复利定投）：两个模式挂在既有计算页 + 提示用 L1 常量 + 不新增路由（r41）
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么这些要单独守**：它们都是**「页面看起来有了、其实没接上」**那一类 ——
 *   ① 目录项指向了 `mode=mortgage`，但计算页**没有这个分支** → 点进去是**空白页**；
 *   ② 越界提示在页面里**写死了一套边界数**，L1 那边改了 → 提示与实际校验**对不上**；
 *   ③ 顺手给两个计算器**各开了一个新页面** → PRD §4.1 的路由表被动过 → 规格与实现漂移。
 * ===================================================================================== */
check("r41 · 二期第一批（房贷 / 复利定投）：两个模式挂在既有计算页 + 越界提示用 L1 常量 + 不新增路由【DoD 108】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const calcJs = read("miniprogram/pages/kit/calc.js");
  const calcWxml = read("miniprogram/pages/kit/calc.wxml");

  // ① 两个目录项都挂在**既有计算页**的两个 mode（不新增路由 → 不新增页面文件）
  for (const id of ["mortgage", "invest"]){
    const it = kit.findItem(id);
    assert(it && it.route === "calc" && it.mode === id,
      "目录项「" + id + "」必须挂在既有计算页（route=calc, mode=" + id + "）");
    assert(it.status === "live", "目录项「" + id + "」应为已上线（live）");
  }
  // ② 计算页**真的实现了**这两个 mode（JS 有渲染函数 + WXML 有分支）
  assert(/mode === 'mortgage'/.test(calcWxml) && /mode === 'invest'/.test(calcWxml),
    "计算页的 WXML 必须有 mortgage / invest 两个分支（没有分支 → 点进去是空白页）");
  assert(/renderMortgage/.test(calcJs) && /renderInvest/.test(calcJs),
    "计算页必须有 renderMortgage / renderInvest（判据在 L1，页面只负责渲染）");
  // ⚠️ 页面**不得**自己另算一遍公式（两份真相 → 迟早不一致）
  assert(!/Math\.pow\(1\s*\+\s*rate/.test(calcJs) && !/Math\.pow\(1\s*\+\s*r\s*\//.test(calcJs),
    "计算页**不得**自己写复利/房贷公式（判据一律走 L1 的 utils/kit.js → 两份 = 两套真相）");
  // ③ 越界提示必须用 L1 的边界常量拼（写死另一套数 → 提示与实际校验对不上）
  assert(/MORTGAGE_MAX_RATE/.test(calcJs) && /INVEST_MAX_RATE/.test(calcJs),
    "越界提示必须用 L1 的边界常量拼（写死另一套数 → 用户照着提示改还是被拒）");
  // ④ i18n 字典必须有这两个目录项的 name / desc / kw（漏了 → 目录页空白或搜不到）
  const L = i18n.ns("kit");
  for (const id of ["mortgage", "invest"]){
    assert(L.items && L.items[id] && L.items[id].name && L.items[id].desc,
      "kit.items." + id + " 必须有 name 与 desc（漏了 → 目录页渲染空白）");
    assert(Array.isArray(L.items[id].kw) && L.items[id].kw.length > 0,
      "kit.items." + id + " 必须有搜索关键词 kw（漏了 → 搜不到）");
  }
  // ⑤ **不得新增路由**（PRD §4.1 的路由表不动）
  //   ⚠️ **不能写死 pages.length**（r42 起百宝箱新增了 `pages/kit/photo` → 总数会变）
  //   → 改判「**r41 这两个计算器没有自己的页面**」＝ 本条判据的真正意图；
  //     路由总数由 A1 那两条（app.json ↔ PRD §4.1 逐条对账）守着。
  const app = JSON.parse(read("miniprogram/app.json"));
  for (const p of app.pages){
    assert(!/mortgage|invest/.test(p),
      "两个计算器共用既有计算页 → 不得为它们单开页面（app.json 里出现了 " + p + "）");
  }
});

/* =====================================================================================
 * 【DoD 109】二期第二批（证件照族：换底色 / 相纸排版）：页面两个 mode 真的接上了 + 判据走 L1（r42）
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么这些要单独守**：它们都是**「页面看起来有了、其实没接上」**那一类 ——
 *   ① 目录项指向了 `mode=bgcolor`，但证件照页**没有这个分支** → 点进去是**空白页**；
 *   ② 页面**自己写了一套**毫米换算 / 排版公式 → 与 L1 两份真相 → 迟早不一致；
 *   ③ 替换比例的判据写死在页面里 → L1 改了阈值页面没改 → 提示与实际对不上；
 *   ④ **不许引入抠图/模型**（人像分割要模型 → 与零后端铁律 DoD 97 冲突）。
 * ===================================================================================== */
check("r42 · 二期第二批（证件照族）：页面两个 mode 真的接上了 + 判据一律走 L1 + 不引入模型【DoD 109】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const photoJs = read("miniprogram/pages/kit/photo.js");
  const photoWxml = read("miniprogram/pages/kit/photo.wxml");
  const photoWxss = read("miniprogram/pages/kit/photo.wxss");
  // ⚠️ **r42 实测：下面所有「代码形态」判据都必须剥注释后判** ——
  //   「字符串出现过就算通过」是**恒真的假绿**：修复说明的注释里恰好写着
  //   `PHOTO_BG_MIN_RATIO`（实测 **M388 漏网**：把判据改成 `res.ratio < 0.3`，
  //   页面里仍然「出现过」这个常量 → 断言照样绿 → 一条活着的假绿）。
  //   → 统一用**剥掉注释的代码**判形态。
  const photoCode = stripComments(photoJs);
  const photoWxssCode = stripComments(photoWxss);

  // ① 两个目录项都挂在**同一张证件照页**的两个 mode（不新增第二个页面）
  for (const id of ["photo", "printsheet"]){
    const it = kit.findItem(id);
    assert(it && it.route === "photo",
      "目录项「" + id + "」必须挂在证件照页（route=photo）");
    assert(it.status === "live", "目录项「" + id + "」应为已上线（live）");
  }
  assert(kit.findItem("photo").mode === "bgcolor" && kit.findItem("printsheet").mode === "print",
    "两个目录项的 mode 必须是 bgcolor / print");
  // ② 页面**真的实现了**这两个 mode（WXML 有分支 + JS 有渲染函数）
  assert(/mode === 'bgcolor'/.test(photoWxml) && /mode === 'print'/.test(photoWxml),
    "证件照页的 WXML 必须有 bgcolor / print 两个分支（没有分支 → 点进去是空白页）");
  assert(/renderPhoto/.test(photoJs) && /renderSheet/.test(photoJs),
    "证件照页必须有 renderPhoto / renderSheet（判据在 L1，页面只负责渲染）");
  // ③ **页面不得自己算判据**：换算 / 排版 / 背景色 / 替换一律走 L1
  //   ⚠️ **mm→px 走 `kit.photoSizePx`**（它内部就是 mmToPx）→ 页面直接调 `kit.mmToPx` 反而是
  //   **绕过尺寸表**（拿不到「这个尺寸是几毫米」）→ 判据查 `photoSizePx`。
  for (const fn of ["photoSizePx", "coverRect", "replaceBackground", "estimateBackground", "photoSheetPlan"]){
    assert(new RegExp("kit\\." + fn + "\\s*\\(").test(photoCode),
      "证件照页的 " + fn + " 必须走 L1（页面自己写一份 = 两套真相 → 迟早不一致）");
  }
  // ⚠️ **页面不得自带毫米换算公式**（写死 300/25.4 = 另一份真相）
  assert(!/25\.4/.test(photoCode),
    "证件照页**不得**自己写 mm→px 换算公式（25.4 = 另一份真相 → 页面只负责渲染）");
  assert(!/PHOTO_SIZES\s*=\s*\[/.test(photoCode) && !/PHOTO_PAPERS\s*=\s*\[/.test(photoCode) && !/PHOTO_COLORS\s*=\s*\[/.test(photoCode),
    "证件照页**不得**自带尺寸/相纸/色板表（表在 L1 → 页面复制一份 = 两套真相）");
  // ④ 替换比例的判据必须用 L1 常量（写死另一个数 → 提示与实际对不上）
  //   ⚠️ **两条断言缺一不可**（r42 实测 M388 漏网）：只判「出现过 PHOTO_BG_MIN_RATIO」
  //   会被**注释**满足 → 恒真的假绿；所以额外判「**不得写死数字阈值**」。
  assert(/kit\.PHOTO_BG_MIN_RATIO/.test(photoCode),
    "证件照页判断「背景可能不是纯色」必须用 L1 的 PHOTO_BG_MIN_RATIO（不得写死另一个数）");
  assert(!/ratio\s*<\s*0?\.\d+/.test(photoCode),
    "证件照页**不得**把「背景可能不是纯色」的阈值写死成数字（必须用 L1 的 PHOTO_BG_MIN_RATIO）");
  // ⑤ **不得引入抠图 / 模型依赖**（人像分割要模型 → 与零后端铁律 DoD 97 冲突）
  assert(!/ai\.js/.test(photoCode) && !/require\([^)]*ai\.js/.test(photoCode),
    "证件照页不得引入识别/模型模块（人像抠图要模型 → 与零后端铁律 DoD 97 冲突）");
  // ⑥ **i18n 必须给全名字**（漏一个 id → 那一项渲染成空白）
  const L = i18n.ns("kit");
  assert(L.photo, "i18n 的 kit 命名空间缺少 photo（证件照页的文案会整片空白）");
  for (const s of kit.PHOTO_SIZES){
    assert(L.photo.sizes && L.photo.sizes[s.id], "kit.photo.sizes." + s.id + " 缺失（尺寸名会渲染成空白）");
  }
  for (const p of kit.PHOTO_PAPERS){
    assert(L.photo.papers && L.photo.papers[p.id], "kit.photo.papers." + p.id + " 缺失（相纸名会渲染成空白）");
  }
  for (const c of kit.PHOTO_COLORS){
    assert(L.photo.colors && L.photo.colors[c.id], "kit.photo.colors." + c.id + " 缺失（底色名会渲染成空白）");
  }
  // ⑦ **输入框必须显式声明热区**（不声明 → 渲染 ≈29px；闸门只查声明值 → 假绿）
  //   ⚠️ **这里有两个坑（r42 实测）**：
  //     ① **必须剥注释** —— WXSS 的说明注释里就写着 `height:88rpx`；
  //     ② **必须限定在 `.input` 规则里、且不能是 `min-height`** ——
  //        整份 WXSS 里 `.chip.sm` 写着 `min-height:88rpx`（**子串命中**）→
  //        拿「整份文件里有没有 height:88rpx」当判据 → **把输入框的热区声明删了也照样绿**。
  const inputRule = (photoWxssCode.match(/\.input\s*\{[^}]*\}/) || [""])[0];
  assert(/(?:^|[;{\s])height:88rpx/.test(inputRule),
    "证件照页的 .input 必须显式声明 height:88rpx（PRD DoD 39 热区 ≥44px；min-height 不算）");
  assert(!/gap:/.test(photoWxssCode),
    "证件照页的 WXSS 不得出现 gap:（H5 专属写法，小程序不认）");
  assert(!/overflow\s*:\s*auto/.test(photoWxssCode),
    "小程序端不得写 overflow:auto（PRD §14.4）");
  // ⑧ 路由表必须多出且只多出这一页（PRD §4.1 与 app.json 由 A1 逐条对账）
  const app = JSON.parse(read("miniprogram/app.json"));
  assert(app.pages.indexOf("pages/kit/photo") >= 0,
    "app.json 里必须有 pages/kit/photo（缺了 → 目录项点进去就是「页面不存在」）");
  // ⑨ ⚠️ **画布在条件分支里 → 首次选图时解码不执行 → 预览一片空白**（r42 实测发现）
  //   旧写法 `if (!this.canvas){ this.initCanvas(); return; }` —— `createSelectorQuery` 是**异步**的，
  //   `return` 之后**解码根本没跑** → 用户选完图看到**一片空白**（第二次选才正常）。
  //   ⚠️ **三张图片页同构**（img / collage / photo）→ 一条断言一起守。
  for (const f of ["miniprogram/pages/kit/img.js", "miniprogram/pages/kit/collage.js",
                   "miniprogram/pages/kit/photo.js", "miniprogram/pages/kit/beads.js"]){
    // ⚠️ **必须先剥注释** —— 修复说明的注释里**写着旧写法**（r42 实测：直接扫会把注释当成代码 → 假红）
    const src = stripComments(read(f));
    assert(!/if\s*\(\s*!this\.canvas\s*\)\s*\{\s*this\.initCanvas\(\s*\)\s*;\s*return\s*;\s*\}/.test(src),
      f + " 仍用「initCanvas 后直接 return」的旧写法 → **首次选图时解码不执行 → 预览一片空白**（r42 实测）");
    assert(/initCanvas\s*\(\s*function\s*\(/.test(src),
      f + " 必须把解码放进 initCanvas 的回调里（画布就绪后再解码），不能 initCanvas 完就返回");
  }
});

/* =====================================================================================
 * 【DoD 110】二期第三批（拼豆图纸）：色号真实 / 说清品牌 / 不编尺寸 / 判据走 L1 / 如实上报（r43）
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么这些要单独守**：拼豆的失败模式**全是「看起来有了、其实没接上」**——
 *   ① 目录项指向了 beads 页，但页面没接上 → 点进去是**空白页**；
 *   ② 页面**自带一份色卡表**（复制 221 个 hex）→ 与 L1 迟早漂 → **色号对不上**；
 *   ③ 页面**自己算 Lab / 自己匹配颜色** → 与 L1 两套真相；
 *   ④ 页面**不缩放就逐像素处理原图** → 千万像素卡死界面；
 *   ⑤ 用色超限且合并不了，却**不说** → 界面说谎（用户以为只要 8 色，结果 30 色）。
 * ===================================================================================== */
check("r43 · 二期第三批（拼豆图纸）：色号真实 / 说清品牌 / 判据走 L1 / 如实上报【DoD 110】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const beadsJs = read("miniprogram/pages/kit/beads.js");
  const beadsWxml = read("miniprogram/pages/kit/beads.wxml");
  const beadsWxss = read("miniprogram/pages/kit/beads.wxss");
  // ⚠️ **判「代码形态」一律剥注释后**（r42 实测：注释会满足「字符串出现过」→ 恒真的假绿）
  const beadsCode = stripComments(beadsJs);

  // ① 目录项真的挂在拼豆页上
  const it = kit.findItem("beads");
  assert(it && it.route === "beads",
    "目录项「beads」必须挂在拼豆页（route=beads）");
  assert(it && it.mode === "pattern" && it.status === "live",
    "目录项「beads」应为 mode=pattern / status=live");
  // ② **判据一律走 L1**（页面自己写一份 = 两套真相）
  for (const fn of ["beadGridSize", "beadPattern", "BEAD_PALETTE", "BEAD_SAMPLE_BLOCK"]){
    assert(new RegExp("kit\\." + fn).test(beadsCode),
      "拼豆页的 " + fn + " 必须走 L1（页面自己写一份 = 两套真相 → 迟早不一致）");
  }
  // ③ **页面不得自带色卡表 / 不得自带色差算法**（两处都是「复制一份」的典型）
  assert(!/FAF4C8|FFFFD5|FE8B4C|01ACEB/.test(beadsCode),
    "拼豆页**不得自带色卡表**（221 色在 L1；页面复制一份 = 色号迟早对不上）");
  assert(!/rgbToLab|deltaE|CIEDE/i.test(beadsCode),
    "拼豆页**不得自带色差算法**（Lab / ΔE 的计算在 L1；页面另算一份 = 配色迟早对不上）");
  assert(!/25\.4/.test(beadsCode),
    "拼豆页**不得自己写 mm→px 换算公式**（25.4 = 另一份真相）");
  // ④ **必须先缩放到采样尺寸再逐像素处理**（r42 教训：原图千万像素 → 会卡住界面）
  assert(/BEAD_SAMPLE_BLOCK/.test(beadsCode),
    "拼豆页必须用 L1 的采样块常量缩放后再逐像素处理（不缩放 → 千万像素卡死界面）");
  // ⑤ **合并不了必须如实上报**（不许假装成功）
  //   ⚠️ **判据必须限定到「真的读了 L1 的 excess」**：用 `/excess/` 会被数据属性名
  //   `excessText` 顶替（子串命中）→ 把整行上报逻辑删掉**照样绿**（恒真的假绿）。
  //   → 用 `\.excess\b`：`.excessText` 里 "excess" 后面跟的是字母 T → **不算命中**。
  assert(/\.excess\b/.test(beadsCode),
    "拼豆页必须把「用色超限且合并不了」如实上报（excess → 界面说「还有 N 种没法并」）");
  // ⑥ **必须说清是哪一家的色号**（拼豆色号跟品牌走）
  const L = i18n.ns("kit");
  assert(L.beads, "i18n 的 kit 命名空间缺少 beads（拼豆页的文案会整片空白）");
  assert(/Mard/.test(L.beads.brandNote || ""),
    "拼豆页必须说明「色号是 Mard 的」（不说清 → 用户拿 Perler 豆子照着 Mard 色号去买，买不到）");
  // ⑦ **色差算法必须写明是哪一个**（ΔE76 ≠ CIEDE2000 → 会选到不同色号）
  assert(/ΔE76/.test(L.beads.deltaNote || ""),
    "拼豆页必须写明配色用的是 Lab ΔE76（两种算法会选到不同色号 → 写不清 = 用户不知道拿到的是什么）");
  // ⑧ **不得报成品物理尺寸**（珠径三档且归属说法不一 → 只报格数与颗数）
  const flat = [];
  (function walk(v){
    if (typeof v === "string"){ flat.push(v); return; }
    if (v && typeof v === "object"){ for (const k of Object.keys(v)){ walk(v[k]); } }
  })(L.beads);
  const mm = flat.filter(function(s){ return /毫米|厘米|\d\s*mm|\d\s*cm/i.test(s); });
  assert(mm.length === 0,
    "拼豆页**不得报成品物理尺寸**（只报格数与颗数），实得含尺寸的文案：" + JSON.stringify(mm));
  // ⑨ **色系名必须给全**（9 个；221 个色名不进字典 → 界面显示色号 + 色块）
  for (const s of ["A", "B", "C", "D", "E", "F", "G", "H", "M"]){
    assert(L.beads.series && L.beads.series[s],
      "kit.beads.series." + s + " 缺失（色系名会渲染成空白）");
  }
  // ⑩ **WXML 必须真的接上**：画布 + 板型选择 + 图例 + 导出
  //   ⚠️ **必须在 WXML 里出现**（不能「WXML 或 JS 里有就算」）——
  //   JS 里保留着 `onSave` 方法、WXML 里把 `bindtap="onSave"` 删掉 →
  //   按钮**点了没反应**（半残页面），而旧的 `||` 判据照样绿（恒真的假绿）。
  for (const id of ["cv", "onBoard", "onMaxColors", "onRun", "onSave", "legend"]){
    assert(beadsWxml.indexOf(id) >= 0,
      "拼豆页的 WXML 必须真的接上「" + id + "」（WXML 里找不到 → 点进去是半残页面）");
  }
  // ⑪ **WXSS：输入框热区 + 禁 gap: + 禁 overflow:auto**
  const wxssCode = stripComments(beadsWxss);
  const inputRule = (wxssCode.match(/\.input\s*\{[^}]*\}/) || [""])[0];
  assert(/(?:^|[;{\s])height:88rpx/.test(inputRule),
    "拼豆页的 .input 必须显式声明 height:88rpx（PRD DoD 39 热区 ≥44px；min-height 不算）");
  assert(!/gap:/.test(wxssCode),
    "拼豆页的 WXSS 不得出现 gap:（H5 专属写法，小程序不认）");
  assert(!/overflow\s*:\s*auto/.test(wxssCode),
    "小程序端不得写 overflow:auto（PRD §14.4）");
  // ⑫ 路由表必须有这一页（PRD §4.1 与 app.json 由 A1 逐条对账）
  const app = JSON.parse(read("miniprogram/app.json"));
  assert(app.pages.indexOf("pages/kit/beads") >= 0,
    "app.json 里必须有 pages/kit/beads（缺了 → 目录项点进去就是「页面不存在」）");
  // ⑬ **不得引入抠图 / 模型依赖**
  assert(!/ai\.js/.test(beadsCode),
    "拼豆页不得引入识别/模型模块（与零后端铁律 DoD 97 冲突）");
  // ⑭ **用色上限必须走 L1 的归一化判据**（页面自己夹 = 两套真相）
  //   ⚠️ **为什么这条重要**：输入框被清空 → `Number("")` = 0 → 若按 0 色跑 →
  //   L1 只能夹到 1 色 → **整张图塌成一个色**（界面说谎）；越界值也必须按区间处理。
  assert(/kit\.beadColorLimit\(/.test(beadsCode),
    "拼豆页的用色上限必须走 L1 的 beadColorLimit（页面自己夹 = 两套真相；清空输入按 0 色跑 → 整张图塌成 1 色）");
  assert(!/BEAD_(MIN|MAX)_COLORS/.test(beadsCode),
    "拼豆页**不得自己写用色上限的区间**（4 / 60 与归一化都在 L1 的 beadColorLimit 里）");
});

/* ============================================================================
 * 【DoD 111】二期第四批（开发者工具族）：不猜 / 跨端一致 / 语义写明（r45）
 * ============================================================================
 * ⚠️ 本闸守的是**实现侧**（自检守 L1 行为）：页面有没有把判据写在自己那份上、
 *   有没有把「解析失败」吞掉、有没有把 Cron 的「或」语义漏写给用户。
 */
check("r45 · 二期第四批（开发者工具族）：不猜 / 判据走 L1 / 语义写明【DoD 111】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const devJs = read("miniprogram/pages/kit/devtool.js");
  const devWxml = read("miniprogram/pages/kit/devtool.wxml");
  const devWxss = read("miniprogram/pages/kit/devtool.wxss");
  // ⚠️ **判「代码形态」一律剥注释后**（注释会满足「字符串出现过」→ 恒真的假绿）
  const devCode = stripComments(devJs);

  // ① **六个目录项必须挂在开发者工具页上**
  const DEV = [["jsonfmt", "json"], ["base64", "base64"], ["urlcode", "url"],
               ["timestamp", "time"], ["cron", "cron"], ["colorconv", "color"]];
  for (const d of DEV){
    const it = kit.findItem(d[0]);
    assert(it && it.route === "devtool" && it.mode === d[1] && it.status === "live",
      "目录项「" + d[0] + "」必须挂在开发者工具页（route=devtool / mode=" + d[1] + " / status=live），实得 " +
      JSON.stringify(it));
  }
  // ② **判据一律走 L1**（页面自己写一份 = 两套真相）
  for (const fn of ["devJsonFormat", "devBase64Encode", "devBase64Decode", "devUrlEncode",
                    "devUrlDecode", "devUrlQuery", "devTimestampToMs", "devDateTimeToMs",
                    "devFormatDateTime", "devRelativeTime", "devCronNext", "devCronParse",
                    "devColorParse", "devColorComplement", "devColorNearestBead"]){
    assert(new RegExp("kit\\." + fn).test(devCode),
      "开发者工具页的 " + fn + " 必须走 L1（页面自己写一份 = 两套真相 → 迟早不一致）");
  }
  // ③ **页面不得自己解析**（页面自己 JSON.parse / atob / btoa / TextEncoder
  //   → 跨端不一致：基础库 / Node / 浏览器三处给出不同答案）
  assert(!/JSON\.parse\s*\(/.test(devCode),
    "开发者工具页**不得自己 JSON.parse**（解析规则必须走 L1 的 devJsonFormat）");
  assert(!/atob\s*\(|btoa\s*\(|TextEncoder|TextDecoder/.test(devCode),
    "开发者工具页**不得直接用 atob / btoa / TextEncoder**（跨端不一致 → 必须走 L1 的手写实现）");
  // ④ **页面不得自己算时区 / 自己写 Cron 语义**
  assert(!/getTimezoneOffset/.test(devCode),
    "开发者工具页**不得自己取设备时区**（时间必须按 L1 的显式偏移算 → 可测、可复现）");
  // ⚠️ **判据要收得住**：裸正则 `/dom|dow/` 会把 L1 提供的**标志名** `domRestricted` / `dowRestricted`
  //   也命中 → 那是**读 L1 的结论**（允许），不是「自己算日/星期」→ 误报。
  //   → 改用**词边界**（`\bdom\b` 不会命中 `domRestricted`）+ **另加真正要拦的日历 API**。
  assert(!/\bdom\b|\bdow\b/.test(devCode),
    "开发者工具页**不得自己判断日/星期**（Cron 的「或」语义在 L1；读 L1 给的 domRestricted/dowRestricted 标志是允许的）");
  assert(!/getDay\s*\(|getDate\s*\(|getUTCDay\s*\(|getUTCDate\s*\(|getMonth\s*\(|getUTCMonth\s*\(/.test(devCode),
    "开发者工具页**不得自己算日历字段**（日/星期/月一律走 L1 的 devCronNext → 否则跨端不一致）");
  // ⑤ **错误必须显示 L1 的错误码对应的文案**（不得自己编错误原因）
  const L = i18n.ns("kit");
  assert(L.devtool && L.devtool.err, "i18n 的 kit 命名空间缺少 devtool.err（错误提示会整片空白）");
  for (const code of ["E_JSON", "E_B64", "E_B64_UTF8", "E_URL", "E_TS", "E_CRON", "E_CRON_NONE", "E_COLOR"]){
    assert(L.devtool.err[code], "错误码「" + code + "」必须在 i18n 的 kit.devtool.err 里有文案（漏了 → 界面显示空白）");
  }
  assert(/errText\(/.test(devCode),
    "开发者工具页必须用统一的 errText() 把错误码翻成文案（自己编错误原因 = 说得跟 L1 不一样）");
  // ⑥ **Cron 的「或」语义必须写给用户**（不说 → 用户以为算错了）
  assert(/或/.test((L.devtool.cron && L.devtool.cron.orNote) || ""),
    "开发者工具页必须写明「日和星期同时限定时按「或」算」（crontab 标准语义；不说 → 用户以为算错了）");
  // ⚠️ **字典里有还不够 —— 页面必须真的用上它**（否则是「写了但没显示」= 白写）
  assert(/orNote/.test(devCode),
    "开发者工具页必须**用上** orNote（字典里有但页面不显示 = 用户还是以为算错了）");
  // ⑥-2 ⚠️ **说明位与错误位必须分开** —— 把「说明」塞进错误框 → 渲染成红色报错（说明不是报错）；
  //   把「错误」塞进结果框 → 用户以为那是一个算出来的值 → **两种都是界面说谎**。
  // ⚠️ **r45 修守卫强度**：原判据只查「文件里出现过 cronNote / dtErr」→
  //   **恒真的假绿**：把 orNote 挪进 cronErr（M447）、把 errText 挪进 dtOut（M446），
  //   这两个**标识符仍然出现在文件里** → 守卫照样绿 → 变异闸报「漏网」。
  //   → 必须看**「这两个位各自绑的是谁」**，而不是「这两个名字在不在」。
  const cronNoteVals = (devCode.match(/cronNote:\s*([^,\n}]+)/g) || []).map(function(s){ return s.replace(/^cronNote:\s*/, ""); });
  const cronErrVals  = (devCode.match(/cronErr:\s*([^,\n}]+)/g)  || []).map(function(s){ return s.replace(/^cronErr:\s*/, ""); });
  assert(cronNoteVals.some(function(v){ return /orNote/.test(v); }),
    "Cron 的「或」语义说明必须挂在**说明位** cronNote 上（cronNote: … orNote …）—— 说明不是报错");
  assert(!cronErrVals.some(function(v){ return /orNote/.test(v); }),
    "Cron 的「或」语义说明**不得**挂在错误位 cronErr 上（说明被渲染成红色报错 = 界面说谎）");
  assert(/dtErr/.test(devCode) && /dtErr/.test(devWxml),
    "日期时间转时间戳的失败必须走**错误位**（dtErr），不得把错误文案塞进结果框（界面会把它当成算出来的值）");
  // ⚠️ **反向判据**（必须能区分两种实现）：结果位**一旦**接到错误文案 → 界面说谎
  assert(!/dtOut\s*=\s*[^;]*errText/.test(devCode),
    "结果位 dtOut **不得**接到错误文案（dtOut = … errText(…)）—— 用户会把一句报错当成算出来的值 = 界面说谎");
  // ⑥-3 ⚠️ **时区必须显式且可见**（DoD 111③ / F09-B8）—— 时间戳与「下次运行时间」都是**墙上时间**
  assert(/tzOffsetMinutes/.test(devCode),
    "开发者工具页必须**显式传 tzOffsetMinutes**（时间戳与 Cron 都按显式偏移算 → 可测、可复现；不传 = 悄悄用设备时区）");
  // ⚠️ **r45 修守卫强度**：光看「文件里出现过 tzOffsetMinutes」不够 ——
  //   页面在**别处**建了这个对象、却**不把它传给** devCronNext，同样是「悄悄用设备时区」（M449）。
  //   → 必须盯住 **devCronNext 的调用点**：第 4 个参数必须是页面的时区状态。
  // ⚠️ **r45 再修（实测踩到）**：取调用边界**不能靠正则 `[^;]*`** ——
  //   变异把 `;` 写进注释后，正理会一路跨到**后面语句的右括号** → 取出来的「调用」不是那一句
  //   → 参数个数算错 → 判据恒真（假绿）→ 改用**按括号配平**取参数（callArgsOf）。
  const cronArgs = callArgsOf(devCode, "kit.devCronNext");
  assert(cronArgs, "开发者工具页必须调用 kit.devCronNext（不调用 → Cron 页是半残的）");
  const tzArg = (cronArgs[3] || "").trim();
  assert(cronArgs.length >= 4 && tzArg !== "" && !/^(\{\s*\}|null|undefined)\s*$/.test(tzArg),
    "Cron 的 devCronNext 必须**显式传时区选项**（第 4 个参数必须是一个真实的时区状态表达式，" +
    "不能是空对象 {} / null / undefined）—— 那等于没传 = 悄悄用设备时区算，用户填的时区被静默忽略（不可测、不可复现）");
  assert(/tzText/.test(devWxml) && /tzUsed/.test(devWxml) && /cronTz/.test(devWxml),
    "开发者工具页必须**显示实际用的时区偏移**（tzUsed / cronTz）并提供输入（tzText）—— 不显示 = 用户拿别处的答案一对就对不上");
  // ⑦ **WXML 必须真的接上**（六个模式的输入与输出 + 六个切换 tab）
  for (const id of ["onMode", "onJsonText", "onB64Text", "onUrlText", "onTsText",
                    "onCronExpr", "onColorText", "onCopy", "onUrlQuery"]){
    assert(devWxml.indexOf(id) >= 0,
      "开发者工具页的 WXML 必须真的接上「" + id + "」（WXML 里找不到 → 点进去是半残页面）");
  }
  // ⑧ **WXSS：输入框热区 + 禁 gap: + 禁 overflow:auto**
  const wxssCode = stripComments(devWxss);
  const inputRule = (wxssCode.match(/\.input\s*\{[^}]*\}/) || [""])[0];
  assert(/(?:^|[;{\s])height:88rpx/.test(inputRule),
    "开发者工具页的 .input 必须显式声明 height:88rpx（PRD DoD 39 热区 ≥44px；min-height 不算）");
  const tabRule = (wxssCode.match(/\.tab\s*\{[^}]*\}/) || [""])[0];
  assert(/(?:^|[;{\s])height:88rpx/.test(tabRule),
    "开发者工具页的 .tab（可点切换）必须显式声明 height:88rpx（热区 ≥44px）");
  assert(!/gap:/.test(wxssCode),
    "开发者工具页的 WXSS 不得出现 gap:（H5 专属写法，小程序不认）");
  assert(!/overflow\s*:\s*auto/.test(wxssCode),
    "小程序端不得写 overflow:auto（PRD §14.4）");
  // ⑨ **路由表必须有这一页**（PRD §4.1 与 app.json 由 A1 逐条对账）
  const app = JSON.parse(read("miniprogram/app.json"));
  assert(app.pages.indexOf("pages/kit/devtool") >= 0,
    "app.json 里必须有 pages/kit/devtool（缺了 → 目录项点进去就是「页面不存在」）");
  // ⑩ **不得引入识别 / 模型依赖**（零后端铁律 DoD 97）
  assert(!/ai\.js/.test(devCode),
    "开发者工具页不得引入识别/模型模块（与零后端铁律 DoD 97 冲突）");
});

/* ============================================================================
 * 【DoD 112】二期第五批（二维码生成）：只生成 / 可扫 / 不截断 / 判据走 L1（r46）
 * ============================================================================
 * ⚠️ 本闸守的是**「界面说谎」那一类**：
 *   ① 把 QR 算法抄到页面里 → 两套真相（且抄错就扫不出）；
 *   ② 静默区写小 / 模块宽缩成小数倍 → **画得出来但扫不出**（比没有更糟）；
 *   ③ 超容量悄悄截断 → 扫出来是**另一段话**；
 *   ④ 偷偷升纠错等级 → 界面显示的等级与码里用的不是一回事。
 */
check("r46 · 二期第五批（二维码生成）：只生成 / 可扫 / 不截断 / 判据走 L1【DoD 112】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const qrJs = read("miniprogram/pages/kit/qrcode.js");
  const qrWxml = read("miniprogram/pages/kit/qrcode.wxml");
  const qrWxss = read("miniprogram/pages/kit/qrcode.wxss");
  // ⚠️ **判「代码形态」一律剥注释后**（注释会满足「字符串出现过」→ 恒真的假绿）
  const qrCode = stripComments(qrJs);

  // ① **目录项必须挂在二维码页上**
  const qrItem = kit.findItem("qr");
  assert(qrItem && qrItem.route === "qrcode" && qrItem.mode === "qr" && qrItem.status === "live",
    "目录项「qr」（二维码）必须挂在二维码页（route=qrcode / mode=qr / status=live），实得 " + JSON.stringify(qrItem));

  // ② **判据一律走 L1**（页面自己算矩阵 = 两套真相）
  assert(/kit\.devQrEncode\s*\(/.test(qrCode),
    "二维码页必须调 L1 的 devQrEncode（编码 / 版本 / 掩模 / 错误判定都在 L1）");
  assert(/kit\.devQrLayout\s*\(/.test(qrCode),
    "二维码页的绘制几何必须走 L1 的 devQrLayout（模块宽 / 静默区 / 居中余量 —— 自己算就可能缩成小数倍 → 扫不出）");

  // ③ ⚠️ **反向判据：QR 专属常量只许出现在 L1**（页面抄一份算法 = 两套真相，且抄错就扫不出）
  const QR_CONSTS = ["0x11D", "0x537", "0x5412", "0x1F25"];
  for (const f of MINI_SRC.filter(function(x){ return /\.js$/.test(x); })){
    if (f === "miniprogram/utils/kit.js") continue;      // L1 本体：唯一允许出现的地方
    const c = stripComments(read(f));
    for (const k of QR_CONSTS){
      assert(c.indexOf(k) < 0,
        f + " 出现 QR 专属常量 " + k + "（RS 纠错 / 格式信息 / 版本信息的常量只许在 L1 的 utils/kit.js 里）");
    }
  }

  // ④ **静默区与导出模块宽必须达标**（ISO/IEC 18004：四周 ≥ 4 个模块）
  assert(kit.DEV_QR_QUIET >= 4,
    "L1 的静默区 DEV_QR_QUIET 必须 ≥ 4 个模块（ISO/IEC 18004）—— 少了会显著掉识别率，实得 " + kit.DEV_QR_QUIET);
  assert(kit.DEV_QR_EXPORT_CELL >= 10,
    "L1 的导出模块宽 DEV_QR_EXPORT_CELL 必须 ≥ 10px —— 印出来也要扫得出，实得 " + kit.DEV_QR_EXPORT_CELL);
  // ⚠️ **页面不得自己定义一份静默区 / 模块宽**（写小了没人知道）
  assert(!/\bQUIET\s*=/.test(qrCode),
    "二维码页**不得自己定义静默区**（必须用 L1 的 DEV_QR_QUIET —— 页面写小了就静默扫不出）");
  assert(!/\bEXPORT_CELL\s*=/.test(qrCode),
    "二维码页**不得自己定义导出模块宽**（必须用 L1 的 DEV_QR_EXPORT_CELL）");

  // ⑤ **错误必须走错误位，且文案来自 L1 的错误码**
  const L = i18n.ns("kit");
  assert(L.qrcode && L.qrcode.err, "i18n 的 kit 命名空间缺少 qrcode.err（错误提示会整片空白）");
  for (const code of ["E_QR_EMPTY", "E_QR_TOO_LONG"]){
    assert(L.qrcode.err[code], "错误码「" + code + "」必须在 i18n 的 kit.qrcode.err 里有文案（漏了 → 界面显示空白）");
  }
  assert(/errText\s*\(/.test(qrCode),
    "二维码页必须用统一的 errText() 把错误码翻成文案（自己编错误原因 = 说得跟 L1 不一样）");
  // ⚠️ **说明位与错误位必须分开**（r45 教训：只看「标识符出现过」= 恒真的假绿 → 必须看「绑的是谁」）
  const qrErrVals  = (qrCode.match(/\berr:\s*([^,\n}]+)/g)  || []).map(function(s){ return s.replace(/^err:\s*/, ""); });
  const qrInfoVals = (qrCode.match(/\binfo:\s*([^,\n}]+)/g) || []).map(function(s){ return s.replace(/^info:\s*/, ""); });
  assert(qrInfoVals.some(function(v){ return /infoText/.test(v); }),
    "二维码的口径说明必须挂在**说明位** info 上（info: … infoText …）—— 说明不是报错");
  assert(!qrErrVals.some(function(v){ return /infoText/.test(v); }),
    "二维码的口径说明**不得**挂在错误位 err 上（说明被渲染成红色报错 = 界面说谎）");
  assert(qrErrVals.some(function(v){ return /errText/.test(v); }),
    "错误位 err 必须接到 errText(...)（直接把错误码当文案显示 → 用户看到 E_QR_TOO_LONG 这种机器码）");

  // ⑥ ⚠️ **口径说明的每个占位符都必须真的被喂上**
  //    （字典里有占位符、页面没喂 → 界面显示 {mask} 这种花括号 = 界面说谎）
  const infoText = (L.qrcode && L.qrcode.infoText) || "";
  const infoPhs = (infoText.match(/\{(\w+)\}/g) || []).map(function(s){ return s.slice(1, -1); });
  assert(infoPhs.length >= 5,
    "二维码的口径说明至少要写清版本 / 尺寸 / 掩模 / 已用字节 / 该版上限（DoD 112④），实得占位符 " + JSON.stringify(infoPhs));
  // ⚠️ **取实参按括号配平**（r45 教训：不能用正则 `[^;]*` —— 变异把 `;` 写进注释就会取错边界）
  //    ⚠️ **配平起点是那次 `i18n.fmt(` 的左括号**，不是「文案后面的第一个 (」——
  //    文案是**第一个实参**（已经在括号里了）→ 往后找 `(` 会找到**收尾那个**右括号。
  const infoAt = qrCode.indexOf("qrcode.infoText");
  assert(infoAt >= 0, "二维码页必须用 i18n 的 qrcode.infoText 渲染口径说明");
  const fmtAt = qrCode.lastIndexOf("i18n.fmt(", infoAt);
  let infoArgs = null;
  if (fmtAt >= 0){
    const open = fmtAt + "i18n.fmt".length;
    let depth = 0;
    for (let j = open; j < qrCode.length; j++){
      if (qrCode[j] === "(") depth++;
      else if (qrCode[j] === ")"){ depth--; if (depth === 0){ infoArgs = splitTopArgs(qrCode.slice(open + 1, j)); break; } }
    }
  }
  assert(infoArgs && infoArgs.length >= 2,
    "二维码页的口径说明必须走 i18n.fmt(文案, 实参) —— 实参取不到 = 口径说明渲染不出来");
  const infoKeys = (infoArgs[1].match(/([A-Za-z_$][\w$]*)\s*:/g) || []).map(function(s){ return s.replace(/\s*:$/, ""); });
  for (const p of infoPhs){
    assert(infoKeys.indexOf(p) >= 0,
      "口径说明的占位符 {" + p + "} 必须真的被喂上（实参里没有它 → 界面显示 {p} 这种花括号 = 界面说谎）");
  }

  // ⑦ **L1 行为：不升等级 / 不截断 / 空内容报错**
  const qL = kit.devQrEncode("A", { ecc: "L" });
  assert(qL.ok && qL.ecc === "L",
    "选 L 就必须是 L（参考实现默认会升 boostecl → 我方不许升；界面显示的等级必须就是码里用的等级）");
  const qM = kit.devQrEncode("A", { ecc: "M" });
  assert(qM.ok && qM.ecc === "M", "选 M 就必须是 M（同上）");
  const qEmpty = kit.devQrEncode("", { ecc: "L" });
  assert(!qEmpty.ok && qEmpty.err === "E_QR_EMPTY",
    "空内容必须报 E_QR_EMPTY（实得 " + JSON.stringify(qEmpty) + "）");
  const qLong = kit.devQrEncode(new Array(273).join("x"), { ecc: "L" });
  assert(!qLong.ok && qLong.err === "E_QR_TOO_LONG",
    "272 字节必须报 E_QR_TOO_LONG（截断 = 扫出来是另一段话 = 界面说谎；实得 " + JSON.stringify(qLong) + "）");

  // ⑧ **容量登记表必须在**（页面要显示「这一版最多能放多少字节」）
  assert(kit.DEV_QR_CAPACITY && kit.DEV_QR_CAPACITY.L && kit.DEV_QR_CAPACITY.M,
    "L1 必须导出 DEV_QR_CAPACITY（容量登记表；页面要显示该版上限）");

  // ⑨ **WXML 必须真的接上**
  for (const id of ["onText", "onEcc", "onSave"]){
    assert(qrWxml.indexOf(id) >= 0,
      "二维码页的 WXML 必须真的接上「" + id + "」（WXML 里找不到 → 点进去是半残页面）");
  }
  assert(qrWxml.indexOf("{{info}}") >= 0,
    "二维码页必须把口径说明渲染出来（{{info}}）—— 不显示 = 用户无从判断这个码对不对");

  // ⑩ **WXSS：选择器热区 + 禁 gap: + 禁 overflow:auto**
  const wxssCode = stripComments(qrWxss);
  const pickRule = (wxssCode.match(/\.pick\s*\{[^}]*\}/) || [""])[0];
  assert(/(?:^|[;{\s])height:88rpx/.test(pickRule),
    "二维码页的 .pick（纠错等级选择器）必须显式声明 height:88rpx（热区 ≥44px；min-height 不算）");
  assert(!/gap:/.test(wxssCode),
    "二维码页的 WXSS 不得出现 gap:（H5 专属写法，小程序不认）");
  assert(!/overflow\s*:\s*auto/.test(wxssCode),
    "小程序端不得写 overflow:auto（PRD §14.4）");

  // ⑪ **路由表必须有这一页**（PRD §4.1 与 app.json 由 A1 逐条对账）
  const app = JSON.parse(read("miniprogram/app.json"));
  assert(app.pages.indexOf("pages/kit/qrcode") >= 0,
    "app.json 里必须有 pages/kit/qrcode（缺了 → 目录项点进去就是「页面不存在」）");

  // ⑫ **不得引入识别 / 模型依赖**（零后端铁律 DoD 97）
  assert(!/ai\.js/.test(qrCode),
    "二维码页不得引入识别/模型模块（与零后端铁律 DoD 97 冲突）");
});

/* ============================================================================
 * 【DoD 113】二期第六批（亲戚关系计算器）：生成式 / 零中文 / 通称优先 / 不猜（r47）
 * ============================================================================
 * ⚠️ 本闸守的是**「两套真相」与「自己编称谓」**那一类：
 *   ① 页面自己判伯/叔/堂/表 → 与 L1 不一致 → 两个页两个答案；
 *   ② 页面硬编码词条 id → 绕过 L1 → 改 L1 时那一条不跟着变；
 *   ③ 页面自己编错误原因 → 说得跟 L1 不一样；
 *   ④ **词表散落到页面** → 中文跑到 L1 之外 → A5 断言的豁免范围被撑大。
 * ========================================================================== */
check("r47 · 二期第六批（亲戚关系）：判据走 L1 / 词表在 i18n / 不猜【DoD 113】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const kinJs = read("miniprogram/pages/kit/kinship.js");
  const kinWxml = read("miniprogram/pages/kit/kinship.wxml");
  const kinWxss = read("miniprogram/pages/kit/kinship.wxss");
  // ⚠️ **判「代码形态」一律剥注释后**（注释会满足「字符串出现过」→ 恒真的假绿）
  const kinCode = stripComments(kinJs);

  // ① **目录项必须挂在亲戚关系页上**
  const kinItem = kit.findItem("kinship");
  assert(kinItem && kinItem.route === "kinship" && kinItem.mode === "kin" && kinItem.status === "live",
    "目录项「kinship」（亲戚关系）必须挂在 kinship 页（route=kinship / mode=kin / status=live），实得 " +
    JSON.stringify(kinItem));

  // ② **判据一律走 L1**（页面自己算称谓 = 两套真相）
  assert(/kit\.kinshipResolve\s*\(/.test(kinCode),
    "亲戚关系页必须调 L1 的 kinshipResolve（归并 / 辈分 / 血缘线 / 角色 → 词条 id 都在 L1）");
  // ⚠️ **反向判据**：页面**不得硬编码任何词条 id**（如 "K.FATHER"）——
  //   硬编码 = 绕过 L1 → 改 L1 的词表时那一条不跟着变 → 界面说谎。
  const hardIds = kinCode.match(/["']K\.[A-Z0-9_]+["']/g) || [];
  assert(hardIds.length === 0,
    "亲戚关系页不得硬编码词条 id（发现 " + JSON.stringify(hardIds) +
    "）—— 词条 id 必须**从 L1 的返回值里来**（硬编码 = 绕过 L1 = 两套真相）");

  // ③ **词表必须住在 i18n**（中文只能落在 `miniprogram/i18n/` 目录里）
  assert(exists("miniprogram/i18n/kinship-data.js"),
    "亲属称谓词表必须在 miniprogram/i18n/kinship-data.js（A5 的豁免目录；词表散落 → 中文跑到 L1 之外）");
  const kinData = require(path.join(MINI, "i18n", "kinship-data.js"));
  assert(kinData && kinData.terms && Object.keys(kinData.terms).length >= 60,
    "词表条目不足 60 条（实得 " + (kinData && kinData.terms ? Object.keys(kinData.terms).length : 0) +
    "）—— 亲属称谓少一条就有一层关系渲染成空白");
  const L = i18n.ns("kit");
  assert(L.kinship && L.kinship.terms && L.kinship.atoms && L.kinship.aliases && L.kinship.err,
    "i18n 的 kit 命名空间缺少 kinship 的 terms / atoms / aliases / err（页面会整片空白）");

  // ③' **别名不得与正式词条撞名**（F10-AC13「别名不与词条撞名」在第四闸的落点）
  // ⚠️ **r47 变异闸实测修掉的「恒真的假绿」**：判据必须是「别名键 ∈ 词条的**中文**」，
  //   **不能**写成「别名键 ∈ `terms` 的**键**」—— `terms` 是**以词条 id 为键**的表，
  //   拿中文别名去查它**必然查不到** → 恒真 → 谁也抓不到（M482 实测漏网）。
  const kin47TermTexts = new Set(Object.values(L.kinship.terms));
  for (const alias of Object.keys(L.kinship.aliases)){
    assert(!kin47TermTexts.has(alias),
      "别名「" + alias + "」与正式词条撞名了（反查会命中两个 id → 结果打架）");
    assert(L.kinship.terms[L.kinship.aliases[alias]],
      "别名「" + alias + "」指向的词条 id 不在词表里（指向了不存在的词条 = 反查会拿到空链）");
  }

  // ④ **错误必须走 L1 的错误码**（页面自己编错误原因 = 说得跟 L1 不一样）
  assert(/kinship\.err\[/.test(kinCode) || /\.err\[res\.err\]/.test(kinCode),
    "亲戚关系页必须用 i18n 的 kinship.err[错误码] 翻文案（自己编错误原因 = 说得跟 L1 不一样）");
  assert(/\.err\b/.test(kinCode),
    "亲戚关系页必须处理 L1 返回的错误码（res.err 不处理 → 算不了时界面一片空白）");

  // ⑤ **反查必须走 L1 的规范链**（页面自己编链 = 两套真相）
  assert(/kit\.kinshipChainOfTerm\s*\(/.test(kinCode),
    "按称呼反查必须走 L1 的 kinshipChainOfTerm（词条 id → 关系链的映射只有 L1 有一份）");

  // ⑥ **页面不得出网 / 落盘**（零后端铁律 DoD 97 + 本轮「零存储」）
  for (const bad of ["wx.request", "wx.uploadFile", "wx.downloadFile", "wx.setStorage", "wx.setStorageSync", "wx.getStorage"]){
    assert(kinCode.indexOf(bad) < 0,
      "亲戚关系页不得调用 " + bad + "（本工具纯计算 / 零出网 / 零存储）");
  }

  // ⑦ **WXML 必须真的接上**（WXML 里找不到 → 点进去是半残页面）
  for (const id of ["onStep", "onDel", "onUndo", "onReset", "onSex", "onSearch"]){
    assert(kinWxml.indexOf(id) >= 0,
      "亲戚关系页的 WXML 必须真的接上「" + id + "」（WXML 里找不到 → 点进去是半残页面）");
  }
  for (const key of ["{{terms}}", "{{reverseTerms}}", "{{chainText}}", "{{err}}"]){
    assert(kinWxml.indexOf(key) >= 0,
      "亲戚关系页必须渲染 " + key + "（不渲染 = 用户看不到结果）");
  }
  // ⚠️ **反向称呼必须有「不支持」的出口**（曾祖辈那层本轮明确不做 → 不给出口 = 空白 = 界面说谎）
  assert(kinWxml.indexOf("reverseNone") >= 0,
    "亲戚关系页必须处理「反向不支持」的情形（reverseNone）—— 否则曾祖辈那层是空白 = 界面说谎");

  // ⑧ **WXSS：热区 + 禁 gap: + 禁 overflow:auto**
  const kinWxssCode = stripComments(kinWxss);
  for (const cls of [".chip", ".chain-item"]){
    const rule = (kinWxssCode.match(new RegExp(cls.replace(".", "\\.") + "\\s*\\{[^}]*\\}")) || [""])[0];
    assert(/(?:^|[;{\s])height:88rpx/.test(rule),
      "亲戚关系页的 " + cls + " 必须显式声明 height:88rpx（热区 ≥44px；min-height 不算）");
  }
  assert(!/gap:/.test(kinWxssCode),
    "亲戚关系页的 WXSS 不得出现 gap:（H5 专属写法，小程序不认）");
  assert(!/overflow\s*:\s*auto/.test(kinWxssCode),
    "小程序端不得写 overflow:auto（PRD §14.4）");

  // ⑨ **路由表必须有这一页**（PRD §4.1 与 app.json 由 A1 逐条对账）
  const app = JSON.parse(read("miniprogram/app.json"));
  assert(app.pages.indexOf("pages/kit/kinship") >= 0,
    "app.json 里必须有 pages/kit/kinship（缺了 → 目录项点进去就是「页面不存在」）");

  // ⑩ **家族假设必须写在界面上**（DoD 113④：不许藏着）
  assert(/noteAssumption/.test(kinWxml),
    "亲戚关系页必须把「同一父母的兄弟姐妹共享父母」这个假设写出来（noteAssumption）—— 藏着 = 算错了还不知道");
});

/* ============================================================================
 * 【DoD 114】二期第七批（农历 / 干支生肖 / 节气 / 星座）：查表不自己算天文 / 零中文 / 口径写明（r48）
 * ============================================================================
 * ⚠️ 本闸守的是**「两套真相」与「自己算天文」**那一类：
 *   ① 页面自己推月首 / 排干支 / 判节气 → 与 L1 不一致 → 用户换个入口就看到不同答案；
 *   ② **农历的「数据源」与「裁判」是同一个实现** → 系统性错误一起传给两边 → 对拍再绿也不代表对
 *      （r48 实际踩过：lunar-javascript 既是数据源又是第一裁判 → 它的 12 处偏差会被自己判绿）；
 *   ③ **索引与中文表错位** → 干支/节气整表串位（差一位 = 全错）；
 *   ④ **口径不写在界面上** → 用户拿别家 App 的结果来对 → 判定本工具「算错了」。
 * ========================================================================== */
check("r48 · 二期第七批（农历干支）：判据走 L1 / 中文表在 i18n / 口径写明【DoD 114】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const lunar = require(path.join(MINI, "utils", "lunar.js"));
  const lunJs = read("miniprogram/pages/kit/lunar.js");
  const lunWxml = read("miniprogram/pages/kit/lunar.wxml");
  const lunWxss = read("miniprogram/pages/kit/lunar.wxss");
  // ⚠️ **判「代码形态」一律剥注释后**（注释会满足「字符串出现过」→ 恒真的假绿）
  const lunCode = stripComments(lunJs);
  const lunWxmlCode = stripComments(lunWxml);

  // ① **目录项必须挂在农历页上**
  const lunItem = kit.findItem("lunar");
  assert(lunItem && lunItem.route === "lunar" && lunItem.mode === "lunar" && lunItem.status === "live",
    "目录项「lunar」（农历干支）必须挂在 lunar 页（route=lunar / mode=lunar / status=live），实得 " +
    JSON.stringify(lunItem));

  // ② **判据一律走 L1**（页面自己算农历 = 两套真相）
  assert(/lunar\.lunarFromDate\s*\(/.test(lunCode),
    "农历页必须调 L1 的 lunarFromDate（农历日期 / 干支 / 生肖 / 节气 / 星座全在 L1）");
  // ⚠️ **反向判据**：页面**不得自己算星期**（自己写 Date 算星期 = 与 L1 的算法各算各的 → 时区一偏就错）
  assert(!/getDay\s*\(/.test(lunCode),
    "农历页不得自己调 getDay() 算星期（必须走 L1 的 daysFromUnix + 1970-01-01=星期四 的纯算术）");
  // ⚠️ **反向判据**：页面**不得硬编码表下标**（如 `ganzhi[0]` / `terms[5]`）——
  //   硬编码 = 绕开 L1 的索引口径 → L1 改了索引而页面没改 → 整列串位。
  //   ⚠️ 判据只查「**数字下标**」——按 L1 返回值查表（`D.ganzhi[res.ganzhiYear]`）是**必须**的写法。
  for (const tbl of ["ganzhi", "zodiac", "terms", "monthNames", "dayNames", "constellations", "weekdays"]){
    const hard = lunCode.match(new RegExp("\\b" + tbl + "\\s*\\[\\s*\\d", "g")) || [];
    assert(hard.length === 0,
      "农历页不得硬编码 " + tbl + " 的数字下标（发现 " + JSON.stringify(hard) +
      "）—— 必须用 L1 返回的索引去查（硬编码 = 绕过 L1 = 两套真相）");
  }
  // ⚠️ **正向判据**：必须真的用 L1 返回的**索引**去查表（少了 → 页面显示空白）
  for (const f of ["res.ganzhiYear", "res.ganzhiMonth", "res.ganzhiDay", "res.zodiac",
                   "res.constellation", "res.termIndex", "res.lunarMonth", "res.lunarDay"]){
    assert(lunCode.indexOf(f) >= 0,
      "农历页必须用 L1 返回的「" + f + "」这个索引去查表（不用 = 显示空白或串位）");
  }

  // ③ **中文表必须住在 i18n**（中文只能落在 `miniprogram/i18n/` 目录里）
  assert(exists("miniprogram/i18n/lunar-data.js"),
    "农历中文表必须在 miniprogram/i18n/lunar-data.js（A5 的豁免目录；词表散落 → 中文跑到 L1 之外）");
  const lunData = require(path.join(MINI, "i18n", "lunar-data.js"));
  assert(lunData && lunData.ganzhi && lunData.zodiac && lunData.terms &&
         lunData.monthNames && lunData.dayNames && lunData.constellations && lunData.weekdays,
    "农历中文表缺了字段（干支/生肖/节气/月名/日名/星座/星期）—— 缺一项就有一处渲染成空白");
  assert(lunData.ganzhi.length === 60 && lunData.zodiac.length === 12 && lunData.terms.length === 24 &&
         lunData.monthNames.length === 13 && lunData.dayNames.length === 31 &&
         lunData.constellations.length === 12 && lunData.weekdays.length === 7,
    "农历中文表的长度必须逐项对齐（干支 60 / 生肖 12 / 节气 24 / 月名 13 / 日名 31 / 星座 12 / 星期 7）");
  const L = i18n.ns("kit");
  assert(L.lunar && L.lunar.ganzhi && L.lunar.err && L.lunar.terms,
    "i18n 的 kit 命名空间缺少 lunar 的 ganzhi / err / terms（页面会整片空白）");

  // ③' **索引与中文表必须逐位对齐**（差一位 = 整表串位）
  //    ⚠️ 判据是「**逐位比对**」而不是「某个字符串出现过」→ 后者恒真。
  const GAN = "甲乙丙丁戊己庚辛壬癸", ZHI = "子丑寅卯辰巳午未申酉戌亥";
  for (let n = 0; n < 60; n++){
    assert(L.lunar.ganzhi[n] === GAN[n % 10] + ZHI[n % 12],
      "干支第 " + n + " 位必须是 " + GAN[n % 10] + ZHI[n % 12] + "，实得 " + L.lunar.ganzhi[n]);
  }
  const SX = ["鼠","牛","虎","兔","龙","蛇","马","羊","猴","鸡","狗","猪"];
  for (let n = 0; n < 12; n++){
    assert(L.lunar.zodiac[n] === SX[n], "生肖第 " + n + " 位必须是 " + SX[n] + "，实得 " + L.lunar.zodiac[n]);
  }
  const TERM_ORDER = ["小寒","大寒","立春","雨水","惊蛰","春分","清明","谷雨","立夏","小满","芒种","夏至",
                      "小暑","大暑","立秋","处暑","白露","秋分","寒露","霜降","立冬","小雪","大雪","冬至"];
  for (let n = 0; n < 24; n++){
    assert(L.lunar.terms[n] === TERM_ORDER[n],
      "节气第 " + n + " 位必须是 " + TERM_ORDER[n] + "（公历年内时间序），实得 " + L.lunar.terms[n]);
  }

  // ④ **错误必须走 L1 的错误码**（页面自己编错误原因 = 说得跟 L1 不一样）
  assert(/L\.lunar\.err\[/.test(lunCode) || /\.err\[res\.err\]/.test(lunCode),
    "农历页必须用 i18n 的 lunar.err[错误码] 翻文案（自己编错误原因 = 说得跟 L1 不一样）");
  assert(/\.err\b/.test(lunCode),
    "农历页必须处理 L1 返回的错误码（res.err 不处理 → 超范围时界面一片空白）");

  // ⑤ **页面不得出网 / 落盘**（零后端铁律 DoD 97 + 本轮「零存储」）
  for (const bad of ["wx.request", "wx.uploadFile", "wx.downloadFile", "wx.setStorage", "wx.setStorageSync", "wx.getStorage"]){
    assert(lunCode.indexOf(bad) < 0,
      "农历页不得调用 " + bad + "（本工具纯查表 / 零出网 / 零存储）");
  }

  // ⑥ **WXML 必须真的接上**（WXML 里找不到 → 点进去是半残页面）
  for (const id of ["onPick", "onPrev", "onNext", "onToday"]){
    assert(lunWxml.indexOf(id) >= 0,
      "农历页的 WXML 必须真的接上「" + id + "」（WXML 里找不到 → 点进去是半残页面）");
  }
  for (const key of ["{{lunarText}}", "{{ganzhiYear}}", "{{ganzhiMonth}}", "{{ganzhiDay}}",
                     "{{zodiac}}", "{{constellation}}", "{{termToday}}", "{{nextTermText}}", "{{err}}"]){
    assert(lunWxml.indexOf(key) >= 0,
      "农历页必须渲染 " + key + "（不渲染 = 用户看不到结果）");
  }
  // ⚠️ **三处口径必须在界面上写明**（不写明 → 用户拿别家 App 的结果来对 → 判定本工具算错了）
  for (const key of ["{{L.lunar.noteScope}}", "{{L.lunar.noteSource}}", "{{L.lunar.noteNoYiJi}}"]){
    assert(lunWxml.indexOf(key) >= 0,
      "农历页必须渲染 " + key + "（口径不写明 = 用户无从判断对错）");
  }
  // ⚠️ **口径文案必须真的写清三件事**（年界 / 月柱 / 不做宜忌）
  assert(/正月初一/.test(L.lunar.noteScope) && /节气/.test(L.lunar.noteScope),
    "口径说明必须写明「年界按正月初一」与「月柱按节气」两件事");
  assert(/宜忌/.test(L.lunar.noteNoYiJi),
    "必须写明「不做宜忌 / 八字 / 择日」（民俗内容没有权威依据）");

  // ⑦ **WXSS：热区 + 禁 gap: + 禁 overflow:auto**
  const lunWxssCode = stripComments(lunWxss);
  for (const cls of [".date-btn"]){
    const rule = (lunWxssCode.match(new RegExp(cls.replace(".", "\\.") + "\\s*\\{[^}]*\\}")) || [""])[0];
    assert(/(?:^|[;{\s])height:88rpx/.test(rule),
      "农历页的 " + cls + " 必须显式声明 height:88rpx（热区 ≥44px；min-height 不算）");
  }
  assert(!/gap:/.test(lunWxssCode),
    "农历页的 WXSS 不得出现 gap:（H5 专属写法，小程序不认）");
  assert(!/overflow\s*:\s*auto/.test(lunWxssCode),
    "小程序端不得写 overflow:auto（PRD §14.4）");

  // ⑧ **路由表必须有这一页**（PRD §4.1 与 app.json 由 A1 逐条对账）
  const app = JSON.parse(read("miniprogram/app.json"));
  assert(app.pages.indexOf("pages/kit/lunar") >= 0,
    "app.json 里必须有 pages/kit/lunar（缺了 → 目录项点进去就是「页面不存在」）");

  // ⑨ **L1 层零中文**（A5 的兜底：i18n 豁免目录之外的模块一律零中文）
  const lunSrc = read("miniprogram/utils/lunar.js");
  const lunStripped = stripComments(lunSrc);
  assert(!/[\u4e00-\u9fff]/.test(lunStripped),
    "L1 层（utils/lunar.js）不得出现中文字面量（干支/生肖/节气的中文在 i18n/lunar-data.js）");

  // ⑩ **覆盖范围如实报错**（表外不外推、不猜）
  assert(lunar.lunarFromDate(1900, 1, 30).err === "E_LUNAR_RANGE", "1900-01-30 必须报 E_LUNAR_RANGE");
  assert(lunar.lunarFromDate(2101, 1, 1).err === "E_LUNAR_RANGE", "2101-01-01 必须报 E_LUNAR_RANGE");
  assert(lunar.lunarFromDate(2026, 2, 30).err === "E_LUNAR_DATE", "2026-02-30 必须报 E_LUNAR_DATE");
});

/* ============================================================================
 * 【DoD 115】二期第八批（选择困难助手「做实」）：必换得掉 / 种子可填回 / 口径写明 / 上限如实（r49）
 * ============================================================================
 * ⚠️ 本闸守的是**「自己另写一份」与「旧缺陷复活」**那一类：
 *   ① **旧的错误实现 `nextSeed`（种子 +1）复活** → n=2 时 48.71% 的概率「换一个」换不掉
 *      → **直接违反 F05-AC-04**（这条欠账从 v1.0 就有，而 AC-04 从来没被写成自动断言）；
 *   ② **页面自己写「换一个」**（不走 L1 的 pickNext）→ 两套真相 → 换个入口看到不同结果；
 *   ③ **种子只有显示、没有输入框** → 「同种子同结果」对用户**不可达**（种子看得见、填不回去）；
 *   ④ **三条口径不写在界面上** → 用户把「可复现」当成「防作弊」；
 *   ⑤ **「≤ 20 个」不强制** → 默默丢掉用户写的候选 = 界面说谎。
 * ========================================================================== */
check("r49 · 二期第八批（选择困难做实）：换一个必换得掉 / 种子可填回 / 口径写明 / 上限如实【DoD 115】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const calcJs = read("miniprogram/pages/kit/calc.js");
  const calcWxml = read("miniprogram/pages/kit/calc.wxml");
  const calcWxss = read("miniprogram/pages/kit/calc.wxss");
  const calcCode = stripComments(calcJs);
  const calcWxmlCode = stripComments(calcWxml);
  const L = i18n.ns("kit");

  // ① **目录项不得变**（r49 不是新工具）
  const chooseItem = kit.findItem("choose");
  assert(chooseItem && chooseItem.route === "calc" && chooseItem.mode === "choose" && chooseItem.status === "live",
    "目录项「choose」（选择困难）必须仍在计算页上（route=calc / mode=choose / status=live），实得 " +
    JSON.stringify(chooseItem));

  // ② **旧的错误实现必须已经删掉**（留着 = 留着第二套真相 → 以后有人又会拿它实现「换一个」）
  assert(kit.nextSeed === undefined,
    "L1 里的 nextSeed（种子 +1）必须删掉 —— 它就是「换不掉」的根源（n=2 时 48.71% 换不掉）");
  assert(typeof kit.pickNext === "function", "L1 必须导出 pickNext（保证换得掉的「换一个」）");
  assert(typeof kit.prepareCandidates === "function", "L1 必须导出 prepareCandidates（去重 + ≤20 上限）");
  assert(typeof kit.parseSeed === "function", "L1 必须导出 parseSeed（种子输入解析）");
  assert(kit.MAX_PICK_CANDIDATES === 20, "候选上限必须是 20（F05 输入表），实得 " + kit.MAX_PICK_CANDIDATES);

  // ③ **「换一个」必须换得掉**（F05-AC-04）—— n = 2/3/5/10/20 各 2000 次，**零例外**
  for (const n of [2, 3, 5, 10, 20]){
    const items = Array.from({ length: n }, (_, i) => "opt" + i);
    for (let t = 0; t < 2000; t++){
      const p = kit.pickBySeed(items, kit.seedOf("s" + t));
      const nx = kit.pickNext(items, p.seed, p.index);
      assert(nx, "n=" + n + "：候选 ≥ 2 却没给出下一个");
      assert(nx.index !== p.index, "n=" + n + "：点「换一个」没换掉（F05-AC-04）");
    }
  }
  // ④ **「显示的种子填回去必然复现同一项」**（否则「可复现」只是一句空话）
  const itemsB = ["甲", "乙", "丙", "丁", "戊"];
  let pB = kit.pickBySeed(itemsB, 2024);
  for (let k = 0; k < 20; k++){
    const nx = kit.pickNext(itemsB, pB.seed, pB.index);
    assert(nx, "第 " + k + " 步没有给出下一个");
    assert(kit.pickBySeed(itemsB, nx.seed).index === nx.index,
      "第 " + k + " 步：种子填回去复现的不是同一项");
    pB = nx;
  }
  // ⑤ **候选不足 2 个 → 如实返回 null**（不假装换一个）
  assert(kit.pickNext(["只有一项"], 7, 0) === null, "候选只有一个时 pickNext 必须返回 null");

  // ⑥ **页面必须走 L1**（DoD 108：页面不得另写一份公式）
  assert(/kit\.pickNext\s*\(/.test(calcCode), "计算页的「换一个」必须走 L1 的 pickNext");
  assert(/kit\.prepareCandidates\s*\(/.test(calcCode), "计算页的候选项管线必须走 L1 的 prepareCandidates");
  assert(/kit\.parseSeed\s*\(/.test(calcCode), "计算页的种子输入解析必须走 L1 的 parseSeed");
  // ⚠️ **反向判据**：页面**不得**再调 nextSeed（旧缺陷复活）
  assert(!/kit\.nextSeed\s*\(/.test(calcCode), "计算页不得再调用 nextSeed（那是旧的错误实现）");
  // ⚠️ **必须把 L1 返回的新种子写回状态** —— 不写 → 点「换一个」种子不变 → 用户看到的结果也不变
  assert(calcCode.indexOf("nx.seed") >= 0,
    "计算页的「换一个」必须把 L1 返回的新种子写回状态（用了 nx.seed）");

  // ⑦ **WXML 必须真的接上**（WXML 里找不到 → 点进去是半残页面）
  for (const id of ["onSeedText", "onSeedBlur", "onRandomSeed", "onRepick"]){
    assert(calcWxml.indexOf(id) >= 0,
      "计算页的 WXML 必须真的接上「" + id + "」（WXML 里找不到 → 用户点不动 = 半残页面）");
  }
  assert(/class="input seed-input"/.test(calcWxmlCode),
    "计算页必须有种子输入框（PRD 输入表：「候选列表（≤ 20 个）+ 种子（可留空）」→ 没有输入框 = 「可复现」对用户不可达）");
  // ⚠️ **三条口径必须在界面上写明**（缺任何一条都不算过）
  const noteKeys = (calcWxmlCode.match(/\{\{L\.calc\.pickNote\d\}\}/g) || []);
  assert(noteKeys.length === 3, "必须渲染三条口径说明（可复现 / 换得掉 / 可复现 ≠ 防作弊），实得 " + noteKeys.length + " 条");

  // ⑧ **i18n 文案必须齐全**（漏一个 → 界面渲染成空白）
  for (const k of ["seedLabel", "seedPlaceholder", "seedInvalid", "randomSeed", "pickOnlyOne", "pickCapped",
                   "pickNote1", "pickNote2", "pickNote3"]){
    assert(L.calc && typeof L.calc[k] === "string" && L.calc[k].length > 0,
      "i18n 的 kit.calc." + k + " 缺失（漏了 → 界面渲染成空白）");
  }
  assert(/可复现/.test(L.calc.pickNote1) && /换得掉/.test(L.calc.pickNote2) && /防作弊/.test(L.calc.pickNote3),
    "三条口径必须分别说清「可复现」「换得掉」「可复现 ≠ 防作弊」，实得：" +
    [L.calc.pickNote1, L.calc.pickNote2, L.calc.pickNote3].join(" | "));
  assert(/\{n\}/.test(L.calc.pickCapped),
    "「已按前 20 个抽取」的文案必须带 {n}（去重后共几个）—— 不带 = 用户不知道自己写丢了几项");

  // ⑨ **WXSS：热区 + 禁 gap: + 禁 overflow:auto**
  const calcWxssCode = stripComments(calcWxss);
  const seedRule = (calcWxssCode.match(/\.seed-input\s*\{[^}]*\}/) || [""])[0];
  assert(/(?:^|[;{\s])height:88rpx/.test(seedRule),
    "计算页的 .seed-input（种子输入框）必须显式声明 height:88rpx（热区 ≥44px；min-height 不算）");
  assert(!/gap:/.test(calcWxssCode), "计算页的 WXSS 不得出现 gap:（H5 专属写法，小程序不认）");
  assert(!/overflow\s*:\s*auto/.test(calcWxssCode), "小程序端不得写 overflow:auto（PRD §14.4）");

  // ⑩ **不得出网 / 落盘**（零后端铁律 DoD 97 + 本工具零存储）
  for (const bad of ["wx.request", "wx.uploadFile", "wx.downloadFile", "wx.setStorage", "wx.setStorageSync", "wx.getStorage"]){
    assert(calcCode.indexOf(bad) < 0, "计算页不得调用 " + bad + "（本工具纯本地计算 / 零出网 / 零存储）");
  }
});

check("r50 · 二期第九批（开发者工具族扩容）：参照物是一手标准文本 / 与独立裁判对拍 / 口径写明 / 边界如实【DoD 116】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const crypto = require("crypto");
  const devJs = read("miniprogram/pages/kit/devtool.js");
  const devWxml = read("miniprogram/pages/kit/devtool.wxml");
  const devWxss = read("miniprogram/pages/kit/devtool.wxss");
  const devCode = stripComments(devJs);
  const devWxmlCode = stripComments(devWxml);
  const kitJs = read("miniprogram/utils/kit.js");
  const L = i18n.ns("kit");

  // ① **三个新目录项必须在册**（不新增页面 / 不新增路由 → 同一路由、三个 mode）
  for (const [id, mode] of [["hash", "hash"], ["uuid", "uuid"], ["radix", "radix"]]){
    const it = kit.findItem(id);
    assert(it, "目录项「" + id + "」缺失（不进目录表 = 用户找不到 = 白做）");
    assert(it.route === "devtool", "目录项「" + id + "」必须仍在开发者工具页上（route=devtool），实得 " + it.route);
    assert(it.mode === mode, "目录项「" + id + "」的 mode 必须是 " + mode + "，实得 " + it.mode);
    assert(it.cat === "dev", "目录项「" + id + "」必须在 dev 分类，实得 " + it.cat);
    assert(it.status === "live", "目录项「" + id + "」必须已上线（status=live）");
  }
  assert(kit.KIT_ITEMS.length === 29, "目录项应为 29 条（23 + r50 的 3 + r51 的 3），实得 " + kit.KIT_ITEMS.length);
  assert(kit.itemsOfCat("dev").length === 12, "dev 分类应为 12 项（6 + r50 的 3 + r51 的 3），实得 " + kit.itemsOfCat("dev").length);
  //   ⚠️ **不得新增路由**（app.json 逐条等于 PRD §4.1 → 加路由会与 PRD 打架）
  const appJson = JSON.parse(read("miniprogram/app.json"));
  assert(appJson.pages.indexOf("pages/kit/devtool") >= 0, "开发者工具页必须在 app.json 里");
  assert(appJson.pages.filter(p => p.indexOf("pages/kit/") === 0).length === 10,
    "百宝箱应仍是 10 个页面（r50 不新增页面），实得 " + appJson.pages.filter(p => p.indexOf("pages/kit/") === 0).length);

  // ② **L1 必须导出本批的判据函数**（页面不得另写一份）
  for (const fn of ["devHash", "devHashAll", "devUuidV4", "devUuidIsV4", "devRadixConvert", "devRadixConvertTo"]){
    assert(typeof kit[fn] === "function", "L1 必须导出 " + fn);
  }

  // ③ **参照物是一手标准文本**：RFC 向量逐条命中
  {
    const V = [
      ["", "d41d8cd98f00b204e9800998ecf8427e", "da39a3ee5e6b4b0d3255bfef95601890afd80709",
        "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"],
      ["a", "0cc175b9c0f1b6a831c399e269772661", "86f7e437faa5a7fce15d1ddcb9eaeaea377667b8",
        "ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb"],
      ["abc", "900150983cd24fb0d6963f7d28e17f72", "a9993e364706816aba3e25717850c26c9cd0d89d",
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"],
      ["message digest", "f96b697d7cb7938d525a2f31aaf161d0", "", ""]
    ];
    for (const [input, md5, sha1, sha256] of V){
      const r = kit.devHashAll(input);
      if (md5)    assert(r.md5 === md5, "RFC MD5 向量（" + JSON.stringify(input) + "）不符");
      if (sha1)   assert(r.sha1 === sha1, "RFC SHA-1 向量（" + JSON.stringify(input) + "）不符");
      if (sha256) assert(r.sha256 === sha256, "RFC SHA-256 向量（" + JSON.stringify(input) + "）不符");
    }
  }
  // ④ **与独立裁判（Node crypto / BigInt）逐字节对拍** —— 不许只跟原型对拍（两边可能同时错）
  {
    for (const s of ["", "abc", "中文测试😀", "x".repeat(63), "x".repeat(64), "x".repeat(65), "x".repeat(119), "x".repeat(120)]){
      const r = kit.devHashAll(s);
      assert(r.md5 === crypto.createHash("md5").update(s, "utf8").digest("hex"), "MD5 与 Node crypto 不符（" + s.length + " 字节）");
      assert(r.sha1 === crypto.createHash("sha1").update(s, "utf8").digest("hex"), "SHA-1 与 Node crypto 不符（" + s.length + " 字节）");
      assert(r.sha256 === crypto.createHash("sha256").update(s, "utf8").digest("hex"), "SHA-256 与 Node crypto 不符（" + s.length + " 字节）");
    }
    // 进制：BigInt 裁判（往返 500 组）
    let bad = 0;
    for (let t = 0; t < 500; t++){
      const bits = 1 + Math.floor(Math.random() * 200);
      const x = BigInt("0x" + crypto.randomBytes(Math.ceil(bits / 4)).toString("hex")) % (1n << BigInt(bits));
      const from = [2, 8, 10, 16, 32, 36][t % 6];
      const r = kit.devRadixConvertTo(x.toString(from).toUpperCase(), from, 10);
      if (!r.ok || r.value !== x.toString(10)) bad++;
    }
    assert(bad === 0, "进制大整数往返（BigInt 裁判）500 组必须全对，不符 " + bad + " 组");
  }
  // ⑤ **两张常数表必须能被独立推导**（MD5 的 T 表 / SHA-256 的 K 表）
  {
    const mT = kitJs.match(/const MD5_T = \[([\s\S]*?)\];/);
    assert(!!mT, "源码里应能找到 MD5_T 表");
    const tT = mT[1].split(",").map(s => s.trim()).filter(Boolean).map(s => parseInt(s, 16));
    assert(tT.length === 64, "MD5 T 表必须 64 项，实得 " + tT.length);
    for (let i = 0; i < 64; i++){
      const want = Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) >>> 0;
      assert(tT[i] === want, "MD5_T[" + i + "] 必须等于 floor(2³²×|sin(i+1)|)（RFC 1321 §3）");
    }
    const isPrime = (n) => { if (n < 2) return false; for (let i = 2; i * i <= n; i++) if (n % i === 0) return false; return true; };
    const primes = [];
    for (let n = 2; primes.length < 64; n++) if (isPrime(n)) primes.push(n);
    const mK = kitJs.match(/const SHA256_K = \[([\s\S]*?)\];/);
    assert(!!mK, "源码里应能找到 SHA256_K 表");
    const tK = mK[1].split(",").map(s => s.trim()).filter(Boolean).map(s => parseInt(s, 16));
    assert(tK.length === 64, "SHA-256 K 表必须 64 项，实得 " + tK.length);
    for (let i = 0; i < 64; i++){
      const c = Math.cbrt(primes[i]);
      const want = Math.floor((c - Math.floor(c)) * 4294967296) >>> 0;
      assert(tK[i] === want, "SHA256_K[" + i + "] 必须等于「第 " + (i + 1) + " 个质数立方根的分数部分 ×2³²」（RFC 6234 §6.1）");
    }
  }
  // ⑥ **UUID：版本位与变体位必须被钉死**（不靠随机字节碰巧对）+ 非法字节如实报错
  {
    assert(kit.devUuidV4(new Array(16).fill(255)).uuid === "ffffffff-ffff-4fff-bfff-ffffffffffff",
      "UUID 的版本位 / 变体位必须被钉死（随机字节全 FF 时也必须对）");
    assert(kit.devUuidV4(new Array(16).fill(0)).uuid === "00000000-0000-4000-8000-000000000000",
      "UUID 字节全 0 时的确定值不对");
    for (const bad of [[], [1], new Array(17).fill(0), new Array(16).fill(256), new Array(16).fill(1.5)]){
      const r = kit.devUuidV4(bad);
      assert(r.ok === false && r.err === "E_UUID" && r.uuid === "",
        "非法随机字节必须报 E_UUID 且不得给出半个 UUID");
    }
    assert(kit.devUuidIsV4("00000000-0000-1000-8000-000000000000") === false, "版本位不是 4 必须判否");
    assert(kit.devUuidIsV4("00000000-0000-4000-c000-000000000000") === false, "变体位不是 10xx 必须判否");
  }
  // ⑦ **边界必须如实**（不许近似、不许给半个结果）
  {
    for (const [input, from] of [["12.5", 10], ["abc", 10], ["9", 8], ["", 10], ["-", 10], ["1".repeat(513), 10]]){
      const r = kit.devRadixConvert(input, from);
      assert(r.ok === false && r.err === "E_RADIX" && r.list.length === 0,
        "非法输入 " + JSON.stringify(String(input).slice(0, 12)) + " 必须报 E_RADIX 且不得给出结果");
    }
    assert(kit.devRadixConvert("1".repeat(512), 10).ok === true, "恰好 512 字符应合法（上限是 >512）");
    assert(kit.devRadixConvertTo("9007199254740993", 10, 16).value === "20000000000001",
      "2^53+1 必须一位不差（走 Number 会静默丢精度 = 界面说谎）");
    assert(kit.devHash("abc", "sha512").err === "E_HASH_ALG" && kit.devHash("abc", "sha512").hex === "",
      "不认识的算法必须报 E_HASH_ALG 且不得给出半个摘要");
  }

  // ⑧ **页面必须走 L1 + WXML 必须真的接上**
  assert(/kit\.devHashAll\s*\(/.test(devCode), "开发者工具页的哈希必须走 L1 的 devHashAll");
  assert(/kit\.devUuidV4\s*\(/.test(devCode), "开发者工具页的 UUID 必须走 L1 的 devUuidV4");
  assert(/kit\.devRadixConvert\s*\(/.test(devCode), "开发者工具页的进制必须走 L1 的 devRadixConvert");
  // ⚠️ **反向判据**：页面**不得**自己拼 UUID 字符串（版本位 / 变体位必须由 L1 钉）
  assert(!/uuid\s*=\s*[a-zA-Z0-9_\[\]]*\s*\+\s*"-"/.test(devCode), "页面不得自己拼 UUID 字符串（版本位/变体位由 L1 钉）");
  // ⚠️ **r50 变异闸实测（M555 漏网）**：上面「页面上出现过 kit.devUuidV4」**太粗** ——
  //   页面有**两条** UUID 生成路径（`onUuidGenerate` 里的 `apply` / `uuidFallback`），
  //   只改其中一条 → 粗判据照样成立 → **一条活着的假绿**。
  //   → 所以必须**逐条路径**判（`methodBody` 取方法体），并且**禁止任何 UUID 字面量**。
  assert(!/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/.test(devCode),
    "开发者工具页不得出现 UUID 字面量（自己写死一个 UUID = 版本位 / 变体位没被 L1 钉死）");
  for (const gen of ["onUuidGenerate", "uuidFallback"]){
    const gb = methodBody(devCode, gen);
    assert(gb && gb.indexOf("kit.devUuidV4(") >= 0,
      "开发者工具页的 " + gen + " 必须走 L1 的 devUuidV4（**每条生成路径都要走**，不能只走一条）");
  }
  for (const id of ["onHashText", "onUuidGenerate", "onUuidCount", "onRadixText", "onRadixFrom"]){
    assert(devWxml.indexOf(id) >= 0, "开发者工具页的 WXML 必须接上「" + id + "」（接不上 = 半残页面）");
  }
  for (const mode of ["hash", "uuid", "radix"]){
    assert(devWxml.indexOf("mode === '" + mode + "'") >= 0, "WXML 必须真的有 " + mode + " 这个子模式");
    assert(devCode.indexOf('"' + mode + '"') >= 0, "页面的 MODES 表里必须有 " + mode);
  }

  // ⑨ **i18n 文案必须齐全**（漏一个 → 界面渲染成空白）
  for (const k of ["hash", "uuid", "radix"]){
    assert(L.devtool && L.devtool[k], "i18n 的 kit.devtool 缺少 " + k + "（这一族的界面会整片空白）");
  }
  for (const k of ["inputLabel", "md5Label", "sha1Label", "sha256Label", "bytesLabel", "note"]){
    assert(typeof L.devtool.hash[k] === "string" && L.devtool.hash[k].length > 0, "i18n 的 kit.devtool.hash." + k + " 缺失");
  }
  for (const k of ["countLabel", "generateLabel", "copyLabel", "sourcePending", "sourceStrong", "sourceWeak", "note"]){
    assert(typeof L.devtool.uuid[k] === "string" && L.devtool.uuid[k].length > 0, "i18n 的 kit.devtool.uuid." + k + " 缺失");
  }
  // ⚠️ **`countNames` 是数组**（不是文案串）→ 单独判（页面按**下标**取个数 → 顺序变了会取错个数）
  assert(Array.isArray(L.devtool.uuid.countNames) && L.devtool.uuid.countNames.length === 3,
    "i18n 的 kit.devtool.uuid.countNames 必须是 3 项（下标与页面的 UUID_COUNTS 同序）");
  for (const t of L.devtool.uuid.countNames){
    assert(typeof t === "string" && t.length > 0, "i18n 的 kit.devtool.uuid.countNames 里有一项是空的");
  }
  assert(Array.isArray(L.devtool.uuid.countNames) && L.devtool.uuid.countNames.length === 3,
    "i18n 的 kit.devtool.uuid.countNames 必须是 3 项（下标与页面的 UUID_COUNTS 同序）");
  for (const k of ["inputLabel", "fromLabel", "digitsLabel", "note"]){
    assert(typeof L.devtool.radix[k] === "string" && L.devtool.radix[k].length > 0, "i18n 的 kit.devtool.radix." + k + " 缺失");
  }
  // ⚠️ **`bases` 是数组**（不是文案串）→ 单独判（页面按**下标**取进制名 → 顺序变了会串名）
  assert(Array.isArray(L.devtool.radix.bases) && L.devtool.radix.bases.length === 6,
    "i18n 的 kit.devtool.radix.bases 必须是 6 项（**与 L1 的 DEV_RADIX_BASES 同序**）");
  for (const t of L.devtool.radix.bases){
    assert(typeof t === "string" && t.length > 0, "i18n 的 kit.devtool.radix.bases 里有一项是空的");
  }
  assert(Array.isArray(L.devtool.radix.bases) && L.devtool.radix.bases.length === 6,
    "i18n 的 kit.devtool.radix.bases 必须是 6 项（**与 L1 的 DEV_RADIX_BASES 同序**）");
  assert(L.devtool.radix.bases.length === kit.DEV_RADIX_BASES.length,
    "进制名表与 L1 的进制表必须等长（否则进制名会串位）");
  //   ⚠️ **三条口径必须写在文案里**（缺一条用户就会误用）
  assert(/碰撞/.test(L.devtool.hash.note), "哈希说明必须写明「可被造出碰撞」");
  assert(/只做整数/.test(L.devtool.radix.note), "进制说明必须写明「只做整数」");
  assert(/密码学/.test(L.devtool.uuid.sourceWeak), "UUID 的弱随机源说明必须写明「不是密码学强度」");
  for (const code of ["E_HASH_ALG", "E_UUID", "E_RADIX"]){
    assert(typeof L.devtool.err[code] === "string" && L.devtool.err[code].length > 0,
      "错误码「" + code + "」必须在 i18n 的 kit.devtool.err 里有文案");
  }

  // ⑩ **WXSS：热区 + 禁 gap: + 禁 overflow:auto**
  const devWxssCode = stripComments(devWxss);
  assert(!/gap:/.test(devWxssCode), "开发者工具页的 WXSS 不得出现 gap:（H5 专属写法，小程序不认）");
  assert(!/overflow\s*:\s*auto/.test(devWxssCode), "小程序端不得写 overflow:auto（PRD §14.4）");
  const inputRule = (devWxssCode.match(/\.input\s*\{[^}]*\}/) || [""])[0];
  assert(/(?:^|[;{\s])height:88rpx/.test(inputRule),
    "开发者工具页的 .input 必须显式声明 height:88rpx（热区 ≥44px；min-height 不算）");

  // ⑪ **不得出网 / 落盘**（零后端铁律 + 本工具族零存储）
  for (const bad of ["wx.request", "wx.uploadFile", "wx.downloadFile", "wx.setStorage", "wx.setStorageSync", "wx.getStorage"]){
    assert(devCode.indexOf(bad) < 0, "开发者工具页不得调用 " + bad + "（本工具族纯本地计算 / 零出网 / 零存储）");
  }
  //   ⚠️ **原型侧必须同步**（原型是评审物；两边算法必须一致 → 对拍器也在跑）
  const proto = require(path.join(MINI, "..", "docs", "requirements", "kit", "prototypes", "core.js"));
  for (const fn of ["devHashAll", "devUuidV4", "devRadixConvert"]){
    assert(typeof proto[fn] === "function", "原型侧 core.js 也必须导出 " + fn + "（否则原型与实现会漂）");
  }
});

/**
 * 【DoD 117】r50 的 L2 实测补加：**页面层的子模式分发** + **界面不许提前宣称**
 * ============================================================================
 * ⚠️ **这条 DoD 是被 L2 逼出来的**：r50 的四闸 / L1 单测 / 原型对拍当时**全绿**，
 *   但 L2 一进「UUID」子模式就崩 —— `render()` 调了 `this.renderUuid()`，
 *   而**文件里没有 `renderUuid` 的定义**（只调用不定义）。
 *   → 原因：**四闸 / L1 单测 / 对拍器都不跑页面层** → 这类缺陷**天然逃逸**。
 *   → 所以必须落成**静态守卫**：页面每个 mode 都要有对应的、且**真的被定义**的方法。
 */
check("r50 · 页面层子模式分发 / 界面不提前宣称【DoD 117】", () => {
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const devJs = read("miniprogram/pages/kit/devtool.js");
  const devWxml = read("miniprogram/pages/kit/devtool.wxml");
  const devCode = stripComments(devJs);
  const devWxmlCode = stripComments(devWxml);
  const L = i18n.ns("kit");

  // ① **页面 render() 分发的每个子模式，都必须有一个「真实存在」的方法**
  //   ⚠️ **只调用不定义 = 切到该子模式就抛 TypeError** → 整个页面半残（后面所有交互全废）。
  const modesSrc = (devCode.match(/const MODES = \[([^\]]*)\]/) || [])[1] || "";
  const modeList = modesSrc.split(",")
    .map(function(s){ return s.trim().replace(/^["']/, "").replace(/["']$/, ""); })
    .filter(Boolean);
  assert(modeList.length === 12, "页面的 MODES 表应有 12 个子模式（r45 的 6 个 + r50 的 3 个 + r51 的 3 个），实得 " + modeList.length);
  for (const m of modeList){
    const fn = "render" + m.charAt(0).toUpperCase() + m.slice(1);
    // ①-1 render() 必须分发到它
    assert(new RegExp("this\\." + fn + "\\s*\\(").test(devCode),
      "页面的 render() 必须分发到 " + fn + "（mode=" + m + "）");
    // ①-2 **且它必须有真实定义**（行首锚定 → 只认「定义」，不认「调用」）
    assert(new RegExp("^\\s*" + fn + "\\s*\\(", "m").test(devCode),
      "开发者工具页的 " + fn + " **必须真的被定义**（只调用不定义 = 切到「" + m +
      "」子模式就抛 TypeError → 整个页面半残）");
  }
  // ② **切到某个子模式不得顺手做「副作用动作」** ——
  //   切到 UUID 子模式**不得自动生成一批随机值**
  //   （随机值没法逐字节对拍 → 用户分辨不出「刚生成」还是「上次的残留」）。
  const devLines = devCode.split("\n");
  const uuidStart = devLines.findIndex(function(l){ return /^\s*renderUuid\s*\(\)\s*\{/.test(l); });
  assert(uuidStart >= 0, "开发者工具页必须有 renderUuid 方法");
  let uuidEnd = devLines.length;
  for (let i = uuidStart + 1; i < devLines.length; i++){
    //   ⚠️ **按「两格缩进 + 方法名」切下一个方法**（本文件的写法固定）→ 取到本方法的完整方法体
    if (/^ {2}[A-Za-z_$][\w$]*\s*\(/.test(devLines[i])){ uuidEnd = i; break; }
  }
  const uuidBody = devLines.slice(uuidStart, uuidEnd).join("\n");
  assert(uuidBody.indexOf("onUuidGenerate") < 0 && uuidBody.indexOf("uuidFallback") < 0,
    "renderUuid 不得触发生成（切一下 tab 就凭空产出随机值 = 用户分辨不出是刚生成还是残留）");
  // ③ **界面不许提前宣称尚未发生的事实** ——
  //   UUID 的随机源说明**必须三态**：还没生成 / 用了强随机源 / 回落了弱随机源。
  //   ⚠️ **还没生成过就写「随机源：平台的密码学安全随机」= 界面说谎**
  //   （在**没有** wx.getRandomValues 的环境里，它会先说「密码学安全」，生成后才翻成「已回落」）。
  assert(typeof L.devtool.uuid.sourcePending === "string" && L.devtool.uuid.sourcePending.length > 0,
    "i18n 的 kit.devtool.uuid.sourcePending 缺失（「还没生成」那一态的文案）");
  assert(/uuidSourceHint/.test(devCode), "页面必须算出 uuidSourceHint（随机源说明的三态由页面选文案）");
  assert(/uuidSourceHint/.test(devWxmlCode), "WXML 必须摆 uuidSourceHint（不许自己内联选文案）");
  assert(!/sourceWeak\s*\?/.test(devWxmlCode),
    "WXML 不得内联选随机源文案（内联 = 还没生成时也会宣称用了强随机源 = 界面说谎）");
  assert(/uuidRan/.test(devCode), "页面必须有 uuidRan（有没有真的生成过 → 决定随机源说明怎么说）");
});

/**
 * 【DoD 118】r51 · 文本工具族（全角半角 / 去重排序 / 字数统计）
 * ============================================================================
 * ⚠️ **判据必须与「独立裁判」对拍，不许只跟原型对拍**（本仓原型侧与实现侧是两份实现，
 *   可能同时错）→ 本闸用 **Unicode NFKC / UTF-8 字节序 / Node 运行时 / Unicode 官方区间表**。
 * ⚠️ **本闸守的是「小程序端的结构与纪律」**：判据的实现细节由 L1 单测 + 原型断言器守，
 *   本闸盯的是**页面层不许自己写一份判据**、**WXML 真的接上了**、**文案齐全**。
 */
/**
 * 【DoD 119】r57 · 瘦了么阶段二（体重记录 · 手动闭环）
 * ⚠️ **这里守的是「页面层做没做、页面层有没有自己算」** —— 存储层归 `tools/selfcheck.js` 守。
 */
check("r57 · 瘦了么阶段二（六个页面齐备 / 一切走 L1 / 语音恒置灰 / 埋点不报体重 / BMI 不给标签）【DoD 119】", () => {
  const MINI_SRC = listFiles("miniprogram");
  const read = function(rel){ return fs.readFileSync(path.join(ROOT, rel), "utf8"); };

  // ① **六个页面齐备**（缺一个 → 那条路进不去）
  const PAGES = ["index", "add", "stats", "list", "detail", "settings"];
  for (const p of PAGES){
    for (const ext of [".js", ".wxml", ".wxss", ".json"]){
      const rel = "miniprogram/pages/weight/" + p + ext;
      assert(MINI_SRC.indexOf(rel) >= 0, "缺页面文件：" + rel + "（六个页面各 4 件，一个都不能少）");
    }
  }

  // ② **页面层的判定 / 换算 / 统计一律走 L1** —— 页面层**不自己算**
  {
    const weight55 = require(path.join(MINI, "utils", "weight.js"));
    const MUST = ["parseNumber", "toGrams", "fromGrams", "normalizeWeightInput", "validateDate",
                 "validateNote", "validateTarget", "validateHeight", "makeRecord", "editRecord",
                 "listOrder", "groupByDate", "todayCard", "delta", "rangeChange", "trendPoints",
                 "bmi", "goalProgress", "normSettings"];
    for (const fn of MUST){
      assert(typeof weight55[fn] === "function", "L1 必须导出 " + fn + "（页面层不自己算 → 口径只有一份）");
    }
    // ⚠️ **页面层不得出现第二套换算**：出现「* 1000」「/ 1000」这类自己写的换算 → 口径漂了
    for (const p of PAGES){
      const code = stripComments(read("miniprogram/pages/weight/" + p + ".js"));
      assert(!/\*\s*1000|\/\s*1000|\*\s*2\.20462|\/\s*2\.20462/.test(code),
        p + ".js 里出现自己写的换算（×1000 / ÷1000 / 磅换算）→ 换算口径必须走 L1 的 toGrams / fromGrams");
    }
  }

  // ③ **语音入口恒置灰**（阶段三未实现 → 不给会动的按钮）
  {
    const home = stripComments(read("miniprogram/pages/weight/index.js"));
    assert(!/getRecorderManager|wx\.authorize/.test(home),
      "瘦了么首页不得申请麦克风 / 授权（语音属阶段三；一个点了没反应的按钮 = 用户眼中的故障）");
    const wxml = read("miniprogram/pages/weight/index.wxml");
    assert(/voiceEntry/.test(wxml), "首页必须有「语音入口」元素（阶段三的占位入口要看得见，但恒置灰）");
    // ⚠️ **置灰要按语义判，不能押一个具体类名**（`disabled` / `quick-off` / `grayed` 都可能）→
    //   ① 找到承载语音文案的**可点元素** → ② 它必须带一个置灰类名 →
    //   ③ 该类名必须在 WXSS 里有定义（**否则「置灰」只是类名、界面根本没变化**）。
    // ⚠️ **判据要抓「可点元素」，不是「最近的标签」** —— 语音文案在**内层文字节点**里，
    //   从文案往前找最近的 `<view` 找到的是那个内层节点（class="quick-t"）→ **抓错对象**。
    //   → 改成：在**所有带 bindtap 的可点元素**里找「内容包含语音文案」的那一个。
    let clickTag = null;
    const tagRe = /<view\b[^>]*>/g;
    let tm = null;
    while ((tm = tagRe.exec(wxml))){
      if (!/bindtap=/.test(tm[0])) continue;
      const seg = wxml.slice(tm.index, tm.index + 400);
      if (seg.indexOf("{{L.home.voiceEntry}}") >= 0){ clickTag = tm[0]; break; }
    }
    assert(!!clickTag, "语音入口必须挂在一个**可点元素**上（找不到带 bindtap 且含语音文案的元素）");
    const cls = (clickTag.match(/class="([^"]*)"/) || ["", ""])[1];
    const offCls = cls.split(/\s+/).filter(function(c){ return /(off|disabled|grey|gray)/i.test(c); });
    assert(offCls.length > 0,
      "语音入口所在的元素必须带置灰 class（实得 class=\"" + cls + "\"）—— 阶段三未实现 → 置灰不是可选的");
    const wxss55 = read("miniprogram/pages/weight/index.wxss");
    for (const c of offCls){
      const re = new RegExp("\\." + c.replace(/-/g, "\\-") + "\\s*\\{[^}]*\\}");
      assert(re.test(wxss55),
        "置灰 class「" + c + "」必须在 WXSS 里有定义（否则只是类名、界面没变化 → 用户看不出它点不了）");
    }
    // ③ **r59 改判**：阶段三语音已落地 → 入口**按密钥状态分叉**：
    //   ① 未配置密钥 → **不得跳页**（通道不启动，F03-B1）；
    //   ② 已配置密钥 → **必须跳到语音页**（否则配了密钥也点不动 = 功能没上线）；
    //   ③ **两种状态都不得申请麦克风**（首页只负责跳转，申请麦克风是语音页的事 · F03-B2）。
    const home55 = read("miniprogram/pages/weight/index.js");
    const h = home55.match(/onVoice\(\)\s*\{([\s\S]*?)\n  \}/);
    assert(!!h, "首页必须有 onVoice 处理函数（语音入口要有个能接住的处理）");
    assert(/hasKey/.test(h[1]),
      "语音入口必须**先判密钥状态**（未配密钥 = 通道不启动，F03-B1）");
    const keyIdx = h[1].indexOf("hasKey");
    const navIdx = h[1].search(/navigateTo|reLaunch|redirectTo/);
    assert(navIdx > keyIdx,
      "密钥判定必须**排在跳页之前**（否则没配密钥也会跳进语音页 = 用户白走一趟）");
    assert(!/getRecorderManager|wx\.authorize/.test(h[1]),
      "语音入口**不得申请麦克风 / 录音**（首页只负责跳转 · F03-B2）");
    // ④ **置灰必须由密钥状态驱动**（写死的置灰 = 配了密钥也点不动）
    assert(/voiceOff|hasKey/.test(wxml),
      "语音入口的置灰必须**由密钥状态驱动**（WXML 里要有对应的条件绑定；写死 = 配了密钥也点不动）");
    assert(/voiceOff|hasKey/.test(home55),
      "瘦了么首页必须有「按密钥状态切换置灰」的字段（由 `ai.hasKey()` 驱动）");
  }

  // ④ **埋点绝不报体重数值**
  {
    const core55 = require(path.join(MINI, "utils", "core.js"));
    for (const ev of ["weight_home_view", "weight_record_create", "weight_record_edit",
                     "weight_record_delete", "weight_stats_view", "weight_target_set"]){
      assert(core55.TRACK_ALLOWED[ev], "埋点白名单必须登记 " + ev + "（§12）");
    }
    for (const ev of Object.keys(core55.TRACK_ALLOWED)){
      if (ev.indexOf("weight_") !== 0) continue;
      const fields = core55.TRACK_ALLOWED[ev];
      for (const f of fields){
        assert(!/^(weight|grams|value|target|g)$/i.test(f),
          "埋点事件 " + ev + " 不得携带体重数值字段（体重是敏感个人信息）→ 字段 " + f + " 非法");
      }
    }
    // ⚠️ **r59 改判**：阶段三语音已落地 → 语音三事件**必须登记**（不登记 = 页面上报了被白名单**静默丢弃**）。
    //   旧判据是「不得提前登记」（阶段二时通道还没实现，登记了后台永远没数据）→ 现在**恰好相反**。
    const VOICE_EVS = ["weight_voice_example_view", "weight_voice_record", "weight_voice_result"];
    for (const ev of Object.keys(core55.TRACK_ALLOWED)){
      // ⚠️ **只查语音事件**（否则 `home_view` 这类非语音事件会被误判成「多出来的」）
      if (ev.indexOf("weight_voice_") !== 0) continue;
      assert(VOICE_EVS.indexOf(ev) >= 0,
        "语音事件**恰好只能是**这三个（" + VOICE_EVS.join(" / ") + "），实得多出：" + ev +
        "（多登记一个没人调的事件 = 后台建了却永远没数据）");
    }
    for (const ev of VOICE_EVS){
      assert(core55.TRACK_ALLOWED[ev] !== undefined,
        "语音事件 " + ev + " 必须登记在白名单里（阶段三已落地 → 不登记 = 上报被静默丢弃）");
    }
  }

  // ⑤ **BMI 只给色阶，不给评价标签；全站中性**
  {
    // ⚠️ **只扫「实际文案值」**，不扫文件全文：文件里的**注释**在解释这条规则
    //   （注释里就写着「超重 / 肥胖…」）→ 扫全文 = 自己抓自己。
    const data55 = require(path.join(MINI, "i18n", "weight-data.js"));
    const vals55 = [];
    (function walk55(o){
      for (const k in o){
        const v = o[k];
        if (typeof v === "string") vals55.push(v);
        else if (v && typeof v === "object") walk55(v);
      }
    })(data55);
    for (const bad of ["超重", "肥胖", "反弹", "变胖", "减掉"]){
      for (const v of vals55){
        assert(v.indexOf(bad) < 0,
          "瘦了么文案「" + v + "」含评价性结论「" + bad + "」（全站中性：只给数值 + 方向，不下评价）");
      }
    }
    // ⚠️ **BMI 标签另有一组禁词**（这组只禁在**色阶标签**上 ——
    //   「中国成人标准 WS/T 428-2013」里的「标准」是**国标**，不是评价标签 → 不能一刀切禁）
    const band55 = data55.stats || {};
    for (let i = 0; i <= 4; i++){
      const label = band55["bmiBand" + i];
      assert(typeof label === "string" && label.length > 0, "BMI 色阶标签 bmiBand" + i + " 必须存在");
      for (const bad of ["偏瘦", "标准", "超重", "肥胖", "消瘦", "偏胖", "理想"]){
        assert(label.indexOf(bad) < 0,
          "BMI 色阶标签 bmiBand" + i + " 不得含评价标签「" + bad + "」（B5.7：只给色阶 + 数值区间）");
      }
    }
  }

  // ⑥ **不可设为默认工具**
  {
    const weight55 = require(path.join(MINI, "utils", "weight.js"));
    assert(weight55.WT_TOOL && weight55.WT_TOOL.defaultable === false,
      "瘦了么不可设为默认工具（落点规则在 app.js 里是硬编码的 → 让它当默认会落到别的工具 = 界面说谎）");
    const tools55 = read("miniprogram/pages/tools/index.js");
    assert(tools55.indexOf("WT_TOOL.defaultable === false") >= 0 ||
           tools55.indexOf("!!wt.defaultable") >= 0,
      "工具箱页渲染瘦了么卡片时必须读 WT_TOOL.defaultable（不可写死）");
  }
});

/* =============================================================================
 * 【DoD 120】r59 · 瘦了么阶段三（体重记录 · 语音记一次 S3）
 * -----------------------------------------------------------------------------
 * ⚠️ **为什么这一整条住在第四闸（`tools/minicheck.js`）而不是自检**：
 *   ① **变异闸不跑 L1 单测**（`node --test` 不在变异闸的执行清单里）
 *      → 打在 `miniprogram/utils/*` 的变异**必须有第四闸的守卫**才抓得住；
 *      → 否则「L1 单测全绿」对变异闸**毫无意义**（单测根本没跑）。
 *   ② 本条守的是**小程序端**（页面层 / L1 / 通道 / 交接）；**共享层**（埋点白名单与结果闭集）
 *      由 `tools/selfcheck.js` 的 DoD 120 断言守。
 *
 * ⚠️ **期望值一律独立手算**（135 斤 = 135 × 500 g = 67500 g），不抄实现输出。
 * ========================================================================== */

check("r59 · 瘦了么语音（DoD 120）：**换算 / 相对日期 / 区间 / 未来日期在客户端**（L1 唯一一份）", () => {
  const w = require(path.join(MINI, "utils", "weight.js"));
  const core = require(path.join(MINI, "utils", "core.js"));
  const O = { todayISO: "2026-10-26", cnToNum: core.cnToNum, defaultUnit: "kg" };

  // ① **单位换算在客户端**（F03-B6 · F-03-AC-05）：135 斤 = 135 × 500 = 67500 g = 67.5 kg
  {
    const r = w.settleWeightVoice("今天早上称了 135 斤", Object.assign({}, O, {
      model: { value: 135, unit: "斤", relDate: "今天" }
    }));
    assert(r.result === "ok", "模型主路径抽到字段 → result 必须是 ok，实得 " + r.result);
    assert(r.weightG === 67500, "135 斤必须在**客户端**换算成 67500 克（模型算换算 = 差 2 倍），实得 " + r.weightG);
    assert(r.storeValue === 67.5, "换算后按公斤展示必须是 67.5，实得 " + r.storeValue);
    assert(r.heardUnit === "jin", "听到的单位必须原样保留（核对浮层要显示「听到 135 斤」），实得 " + r.heardUnit);
  }

  // ② **兜底 ≠ 识别失败**（F03-B12）：模型失败 → 规则兜底 → **fallback**，**不得 error**
  {
    const r = w.settleWeightVoice("今天早上称了 135 斤", O);
    assert(r.result === "fallback",
      "模型不可用时规则兜底抽到了体重 → result 必须是 fallback（**不得**是 error：ASR 已成功，识别没失败），实得 " + r.result);
    assert(r.weightG === 67500, "兜底路径也必须换算成 67500 克，实得 " + r.weightG);
  }

  // ③ **兜底按文本先后找单位词**：「135 斤，2 公斤」取 135 斤（按固定顺序会抽成 2 公斤 → 差 2 倍）
  {
    const r = w.settleWeightVoice("135 斤，2 公斤", O);
    assert(r.weightG === 67500, "「135 斤，2 公斤」必须取**先说的** 135 斤（67500 克），实得 " + r.weightG);
  }

  // ④ **越界丢弃并说明**（F03-B13 · F-03-AC-07）：600 kg = 600000 g > 500000 g
  {
    const r = w.settleWeightVoice("六百公斤", O);
    assert(r.weightG === null, "越界的体重必须**丢弃留空**（不填看起来很合理的错值），实得 " + r.weightG);
    assert(r.dropped.length === 1 && r.dropped[0].field === "weight" && r.dropped[0].code === "E_WT_RANGE",
      "越界必须给出可说明的原因（E_WT_RANGE），实得 " + JSON.stringify(r.dropped));
  }

  // ⑤ **区间含端点**（B1.4）：500.0 kg = 500000 g 是**合法上界**
  {
    const r = w.settleWeightVoice("五百公斤", O);
    assert(r.weightG === 500000, "500.0 kg 是合法上界（含端点），实得 " + r.weightG);
  }

  // ⑥ **相对日期在客户端**（F03-B8 · F-03-AC-06）：今天 = 2026-10-26 → 昨天 = 2026-10-25
  {
    const r = w.settleWeightVoice("昨天 135 斤", O);
    assert(r.dateISO === "2026-10-25",
      "「昨天」必须按**设备本地日期**在客户端解析成 2026-10-25（交给模型算 = 静默算错），实得 " + r.dateISO);
    assert(r.dateToken === "昨天", "相对日期词必须原样保留（核对浮层要显示「昨天」），实得 " + r.dateToken);
    // ⚠️ **相对日期词压过模型换算出来的 ISO 日期**（模型算错了也不采信）
    const r2 = w.settleWeightVoice("昨天 135 斤", Object.assign({}, O, {
      model: { value: 135, unit: "斤", date: "2026-10-26" }
    }));
    assert(r2.dateISO === "2026-10-25",
      "原文里的相对日期词必须压过模型自己换算出来的 ISO 日期（客户端读到的才算数），实得 " + r2.dateISO);
  }

  // ⑦ **未来日期丢弃并说明**（F03-B14 · F-03-AC-08）：明天 = 2026-10-27 > 今天
  {
    const r = w.settleWeightVoice("明天 135 斤", O);
    assert(r.dateISO === null, "未来日期必须**丢弃留空**，实得 " + r.dateISO);
    assert(r.dropped.length === 1 && r.dropped[0].field === "date" && r.dropped[0].code === "E_WT_FUTURE",
      "未来日期必须给出可说明的原因（E_WT_FUTURE），实得 " + JSON.stringify(r.dropped));
    assert(r.weightG === 67500, "**只丢日期字段**，体重仍要保留（丢整条 = 白录一次），实得 " + r.weightG);
  }

  // ⑧ **克不是录入单位但允许被听到**
  {
    const r = w.settleWeightVoice("67500 克", O);
    assert(r.weightG === 67500, "67500 克必须换算成 67500 克，实得 " + r.weightG);
  }

  // ⑨ **什么都没抽到 → empty**（不是 error）
  {
    const r = w.settleWeightVoice("今天天气不错", O);
    assert(r.result === "empty", "一个字段都没抽到 → result 必须是 empty，实得 " + r.result);
  }

  // ⑩ **录音上限 30 秒**（F03-B3 · ADR-002 成本闸门）
  {
    assert(w.WT_VOICE_MAX_MS === 30000, "录音上限必须是 30000 毫秒（30 秒），实得 " + w.WT_VOICE_MAX_MS);
  }

  // ⑪ **枚举闭集与埋点白名单逐字一致**（跨源对账：两份真相漂了 = 上报被静默丢弃）
  {
    const core59 = require(path.join(MINI, "utils", "core.js"));
    assert(JSON.stringify(core59.TRACK_ENUMS["weight_voice_result.result"]) ===
           JSON.stringify(w.WT_VOICE_RESULT_VALUES),
      "语音结果闭集必须与埋点白名单逐字一致（漂了 = 页面上报的值被**静默丢弃**，后台永远没数据）");
  }
});

check("r59 · 瘦了么语音（DoD 120）：**通道提示词三硬要求** + `ai.extract` 的可选提示词必须真的进请求体", () => {
  // ① **提示词必须含三条硬要求**（缺一条就出现一类静默错误）
  const wa = require(path.join(MINI, "utils", "weight-ai.js"));
  const P = String(wa.WEIGHT_EXTRACT_PROMPT || "");
  assert(P.length > 0, "瘦了么必须有**自己的**抽取提示词（不能复用保质期管家的那份 —— 字段完全不同）");
  for (const [need, why] of [["单位不要换算", "模型算换算 = 差 2 倍（F03-B6）"],
                             ["相对日期不要换算", "模型算日期 = 静默算错（F03-B8）"],
                             ["一律留空", "抽不到就留空，不要猜（F03-B9）"]]){
    assert(P.indexOf(need) >= 0,
      "瘦了么的抽取提示词必须写明「" + need + "」—— " + why + "；实得提示词：" + P);
  }
  for (const field of ["value", "unit", "relDate", "note"]){
    assert(P.indexOf(field) >= 0,
      "瘦了么的抽取提示词必须声明字段 " + field + "（少一个字段 = 那一项永远抽不到）；实得提示词：" + P);
  }

  // ② **`ai.extract(text, prompt)` 的第二参必须真的进到请求体**
  //   ⚠️ **不能只看函数签名**：签名收了参数却不用它 → 瘦了么抽的是保质期字段（体重永远抽不出来），
  //     而**界面看起来一切正常**（这是典型的活着的假绿）。
  const savedWx = global.wx;
  let captured = null;
  global.wx = {
    getStorageSync: function(){ return "sk-stubkey00000000"; },
    request: function(o){ captured = o; if (o && o.success) o.success({ statusCode: 200, data: { choices: [{ message: { content: "{}" } }] } }); }
  };
  try{
    const ai = require(path.join(MINI, "utils", "ai.js"));
    ai.extract("今天 135 斤", "CUSTOM_PROMPT_MARKER");
    assert(captured && captured.data && captured.data.messages && captured.data.messages[0],
      "自定义提示词必须进到请求体里（`ai.extract` 的第二参被收了却不用 = 瘦了么永远抽不出体重）");
    const content = String(captured.data.messages[0].content || "");
    assert(content.indexOf("CUSTOM_PROMPT_MARKER") >= 0,
      "自定义提示词必须真的被发出去（请求体里没有它 → 模型收到的是保质期管家的提示词）；实得请求体：" + content.slice(0, 120));
    // ⚠️ **缺省行为必须逐字不变**（保质期管家已实测的抽取口径不能被动到）
    captured = null;
    ai.extract("纯牛奶 保质期 6 个月");
    assert(captured && captured.data.messages[0].content.indexOf(ai.EXTRACT_PROMPT) >= 0,
      "`ai.extract` **不传第二参**时必须用保质期管家的原提示词（缺省行为逐字不变 → 老口径零变化）");
    // ③ **瘦了么的通道必须把设备当前日期带进提示词**
    //   （模型不知道今天是几号 → 「10 月 25 日」补不出年份 → 日期字段白抽）
    captured = null;
    wa.extractWeight("10月25日称的 67 公斤", "2026-10-26");
    assert(captured && captured.data.messages[0].content.indexOf("2026-10-26") >= 0,
      "瘦了么的抽取请求必须带上**设备当前日期**（模型不知道今天几号 → 补不出年份）；实得请求体：" +
      String(captured && captured.data.messages[0].content).slice(0, 160));
  } finally {
    global.wx = savedWx;
  }
});

check("r59 · 瘦了么语音（DoD 120）：**跨页交接只在进程内内存**（未保存的体重绝不落盘）", () => {
  const handoff = require(path.join(MINI, "utils", "weight-handoff.js"));
  // ① **存取成对**
  handoff.setPending({ text: "67.5", unit: "kg", date: "2026-10-26", note: "" });
  const got = handoff.takePending();
  assert(got && got.text === "67.5", "交接必须能传出结果（传不出 = 语音确认后录入页收不到东西），实得 " + JSON.stringify(got));
  // ② **取出即消费**（同一条结果不会被回填两次）
  const again = handoff.takePending();
  assert(again === null, "交接结果取出后必须清空（不消费 = 同一条语音会被回填两次），实得 " + JSON.stringify(again));

  // ③ **绝不落盘**（用户还没确认的体重写进持久化存储 → 导出备份里带出一条用户没确认过的记录）
  const savedWx = global.wx;
  const writes = [];
  global.wx = {
    setStorageSync: function(k, v){ writes.push([k, v]); },
    getStorageSync: function(){ return ""; }
  };
  try{
    handoff.setPending({ text: "70", unit: "kg", date: "2026-10-26", note: "" });
  } finally {
    global.wx = savedWx;
  }
  assert(writes.length === 0,
    "语音交接结果**绝不能写进持久化存储**（用户还没保存的体重会被导出备份带走）：实得写入 " + JSON.stringify(writes));
});

/* =============================================================================
 * 【DoD 120】r59 · 瘦了么阶段三 · **页面层**（语音记一次）
 * -----------------------------------------------------------------------------
 * ⚠️ **这一条守的是「页面层做没做、有没有自己算」** —— L1 判定与通道守卫在前面两条。
 * ⚠️ **期望值独立手算**（135 斤 = 135 × 500 g = 67500 g = 67.5 kg）。
 * ========================================================================== */

check("r59 · 瘦了么语音页面（DoD 120）：**示例前置是硬前置** + **未配密钥 = 通道不启动**", () => {
  // ① **首页入口：有密钥才解灰、才跳页；没密钥不跳页**
  {
    const h = loadMiniPage("pages/weight/index.js", { noKey: true });
    try{
      h.page.onVoice();
      assert(!h.actions.some(function(a){ return a.kind === "navigateTo"; }),
        "未配置密钥时点语音入口**不得跳页**（F03-B1：通道不启动）");
      assert(h.actions.some(function(a){ return a.kind === "toast"; }),
        "未配置密钥时点语音入口必须给一句可读说明（不能毫无反应）");
      // ⚠️ **首页绝不申请麦克风**（申请麦克风是语音页的事）
      assert(!h.actions.some(function(a){ return a.kind === "authorize" || a.kind === "recorder"; }),
        "瘦了么首页**不得**申请麦克风 / 开始录音（首页只负责跳转）");
    } finally { h.dispose(); }
  }
  {
    const h = loadMiniPage("pages/weight/index.js");   // 默认给假密钥 = 已配置
    try{
      h.page.onVoice();
      const nav = h.actions.filter(function(a){ return a.kind === "navigateTo"; });
      assert(nav.length === 1, "已配置密钥时点语音入口必须跳到语音页一次，实得 " + nav.length + " 次");
      assert(/pages\/weight\/voice\?from=home/.test(nav[0].url),
        "语音入口必须跳到 /pages/weight/voice?from=home（from 决定「确认并保存」是落库还是回填），实得 " + nav[0].url);
    } finally { h.dispose(); }
  }

  // ② **语音页：进页面先展示示例，绝不直接开录**（F03-B2）
  {
    const v = loadMiniPage("pages/weight/voice.js", { noKey: true });
    try{
      v.core.setDB({ schemaVersion: 3, analytics: true, deviceId: "d-probe-00000000", items: [], weights: [], weightSettings: null });
      v.page.onLoad({ from: "home" });
      assert(v.page.data.stage === "example",
        "语音页进页面必须是**示例态**（示例前置是硬前置，F03-B2），实得 " + v.page.data.stage);
      assert(!v.actions.some(function(a){ return a.kind === "recorder"; }),
        "语音页进页面**不得**已经开始录音（用户还没看过示例）");
      assert(!v.actions.some(function(a){ return a.kind === "authorize"; }),
        "语音页进页面**不得**申请麦克风权限（要申请也得等用户点「开始录音」）");
      // 示例曝光事件**恰好 1 次**
      const ev = v.trackLog().filter(function(e){ return e.name === "weight_voice_example_view"; });
      assert(ev.length === 1, "展示示例时必须上报 weight_voice_example_view 恰好 1 次，实得 " + ev.length + " 次");
      // ③ **未配密钥 → 点「开始录音」也不申请麦克风、不录音**（F03-B1）
      v.page.onStart();
      assert(!v.actions.some(function(a){ return a.kind === "authorize"; }),
        "未配置密钥时点「开始录音」**不得申请麦克风**（F03-B1：用户白授权了一次却用不了）");
      assert(!v.actions.some(function(a){ return a.kind === "recorder"; }),
        "未配置密钥时点「开始录音」**不得开始录音**（F03-B1）");
    } finally { v.dispose(); }
  }

  // ④ **麦克风权限被拒 → 提示 + 不开始录音**（F03-B11 / 异常表）
  {
    const v = loadMiniPage("pages/weight/voice.js", { authorize: "deny" });
    try{
      v.core.setDB({ schemaVersion: 3, analytics: true, deviceId: "d-probe-00000000", items: [], weights: [], weightSettings: null });
      v.page.onLoad({ from: "home" });
      v.page.onStart();
      assert(v.actions.some(function(a){ return a.kind === "authorize"; }), "点「开始录音」必须申请麦克风权限");
      assert(v.actions.some(function(a){ return a.kind === "modal"; }),
        "麦克风被拒必须弹一个说明 + 给「改用手动填」的出口（不能毫无反馈）");
      assert(!v.actions.some(function(a){ return a.kind === "recorder"; }),
        "麦克风被拒**不得**开始录音（没权限录不出东西）");
    } finally { v.dispose(); }
  }
});

check("r59 · 瘦了么语音页面（DoD 120）：**核对浮层同时给「听到的」与「理解成的」** + **恰好上报 1 次**", () => {
  const TEXT = "今天早上称了 135 斤";

  // ① **模型主路径**：浮层必须同时有原文与字段清单；换算说明必须显示
  {
    const v = loadMiniPage("pages/weight/voice.js", {
      asrText: TEXT,
      extractRaw: { value: 135, unit: "斤", relDate: "今天", date: "", note: "" }
    });
    try{
      v.core.setDB({ schemaVersion: 3, analytics: true, deviceId: "d-probe-00000000", items: [], weights: [], weightSettings: null });
      v.page.onLoad({ from: "home" });
      v.page.extractAndSettle(TEXT, v.page.stampRecog());
      const rv = v.page.data.review;
      assert(v.page.data.stage === "review", "抽取成功必须进核对浮层，实得 stage=" + v.page.data.stage);
      assert(rv && rv.heard === TEXT,
        "核对浮层必须显示**识别原文**（只显示字段 = 证明不了「理解成了什么」），实得 " + JSON.stringify(rv && rv.heard));
      assert(rv && rv.weightText === "67.5",
        "核对浮层的体重必须是**换算后**的公斤值 67.5（135 斤 = 67500 g = 67.5 kg），实得 " + JSON.stringify(rv && rv.weightText));
      assert(rv && rv.convText && rv.convText.indexOf("135") >= 0 && rv.convText.indexOf("67.5") >= 0,
        "听到的单位不是公斤时**必须显示换算说明**（听到 135 斤 → 记为 67.5 公斤 · F03-B7），实得 " + JSON.stringify(rv && rv.convText));
      assert(rv && rv.canSave === true, "抽到体重时「确认并保存」必须可用");
      // ② **恰好上报 1 次**，且只报枚举与长度
      const ev = v.trackLog().filter(function(e){ return e.name === "weight_voice_result"; });
      assert(ev.length === 1, "一次语音尝试必须**恰好上报 1 次** weight_voice_result，实得 " + ev.length + " 次");
      assert(ev[0] && ev[0].result === "ok",
        "模型主路径抽到字段 → result 必须是 ok，实得 " + JSON.stringify(ev[0]));
      assert(ev[0] && ev[0].text_len === TEXT.length,
        "只报识别原文的**长度**（绝不报原文），实得 text_len=" + JSON.stringify(ev[0] && ev[0].text_len));
      assert(!("text" in (ev[0] || {})) && !("heard" in (ev[0] || {})),
        "上报里**绝不允许**出现识别原文（F03-B15）");
    } finally { v.dispose(); }
  }

  // ③ **模型失败 → 规则兜底 → result = fallback（**不是 error**）**（F03-B12）
  {
    const v = loadMiniPage("pages/weight/voice.js", { asrText: TEXT, extractFail: true });
    try{
      v.core.setDB({ schemaVersion: 3, analytics: true, deviceId: "d-probe-00000000", items: [], weights: [], weightSettings: null });
      v.page.onLoad({ from: "home" });
      v.page.extractAndSettle(TEXT, v.page.stampRecog());
      const ev = v.trackLog().filter(function(e){ return e.name === "weight_voice_result"; });
      assert(ev.length === 1, "兜底路径也必须恰好上报 1 次，实得 " + ev.length + " 次");
      assert(ev[0] && ev[0].result === "fallback",
        "模型失败但规则兜底抽到了 → result 必须是 fallback（**不得**是 error：ASR 已成功，识别没失败 · F03-B12），实得 " +
        JSON.stringify(ev[0]));
      assert(v.page.data.stage === "review",
        "兜底抽到字段后仍要进核对浮层（用户照样得看见「理解成了什么」），实得 " + v.page.data.stage);
    } finally { v.dispose(); }
  }

  // ④ **识别通道失败（ASR 失败）→ result = error**（这是**唯一**报 error 的地方）
  {
    const v = loadMiniPage("pages/weight/voice.js", { asrText: TEXT });
    try{
      v.core.setDB({ schemaVersion: 3, analytics: true, deviceId: "d-probe-00000000", items: [], weights: [], weightSettings: null });
      v.page.onLoad({ from: "home" });
      v.page.finishError("network");
      assert(v.page.data.stage === "error", "识别失败必须进失败态（给可读原因 + 重试），实得 " + v.page.data.stage);
      const ev = v.trackLog().filter(function(e){ return e.name === "weight_voice_result"; });
      assert(ev.length === 1, "识别失败也必须上报 1 次（否则后台看不到失败率），实得 " + ev.length + " 次");
      assert(ev[0] && ev[0].result === "error",
        "识别通道失败 → result 必须是 error，实得 " + JSON.stringify(ev[0]));
    } finally { v.dispose(); }
  }

  // ⑤ **越界 / 未来日期：丢弃该字段并说明原因**（F03-B13 / B14）
  {
    const v = loadMiniPage("pages/weight/voice.js", {
      asrText: "六百公斤",
      extractRaw: { value: 600, unit: "公斤", relDate: "", date: "", note: "" }
    });
    try{
      v.core.setDB({ schemaVersion: 3, analytics: true, deviceId: "d-probe-00000000", items: [], weights: [], weightSettings: null });
      v.page.onLoad({ from: "home" });
      v.page.extractAndSettle("六百公斤", v.page.stampRecog());
      const rv = v.page.data.review;
      assert(rv && !rv.weightText,
        "越界的体重必须**丢弃留空**（不填看起来很合理的错值），实得 " + JSON.stringify(rv && rv.weightText));
      assert(rv && rv.dropWeight,
        "越界必须**说明原因**（用户要知道为什么不填），实得 " + JSON.stringify(rv && rv.dropWeight));
      assert(rv && rv.canSave === false, "没有体重时「确认并保存」必须不可用");
    } finally { v.dispose(); }
  }
});

check("r59 · 瘦了么语音页面（DoD 120）：**两个入口两种保存** + **录入页只填空字段** + **录音上限走 L1**", () => {
  // ① **from=add → 只交接、不落库**（F03-B9 / F-03-AC-10）
  {
    const v = loadMiniPage("pages/weight/voice.js", {
      asrText: "今天 67 公斤",
      extractRaw: { value: 67, unit: "公斤", relDate: "今天", date: "", note: "" }
    });
    try{
      v.core.setDB({ schemaVersion: 3, analytics: true, deviceId: "d-probe-00000000", items: [], weights: [], weightSettings: null });
      v.page.onLoad({ from: "add" });
      v.page.extractAndSettle("今天 67 公斤", v.page.stampRecog());
      v.page.onConfirm();
      const handoff = require(path.join(MINI, "utils", "weight-handoff.js"));
      const p = handoff.takePending();
      assert(p && p.text === "67",
        "from=add 时「确认并保存」必须把结果**交回录入页**（text 用公斤值 67），实得 " + JSON.stringify(p));
      assert(p && p.unit === "kg", "回填的体重单位必须是公斤（页面层一律以 kg 编辑），实得 " + JSON.stringify(p));
      assert(v.actions.some(function(a){ return a.kind === "navigateBack"; }),
        "from=add 确认后必须**返回录入页**（不是直接落库）");
      const w = v.core.getDB();
      assert(!Array.isArray(w.weights) || w.weights.length === 0,
        "from=add 时语音页**不得直接落库**（保存权在录入页，否则会记两条）");
    } finally { v.dispose(); }
  }

  // ② **from=home → 不走交接，且记录的来源是 voice**
  {
    const v = loadMiniPage("pages/weight/voice.js", {
      asrText: "今天 67 公斤",
      extractRaw: { value: 67, unit: "公斤", relDate: "今天", date: "", note: "" }
    });
    const weightMod = require(path.join(MINI, "utils", "weight.js"));
    const origMake = weightMod.makeRecord;
    let made = null;
    weightMod.makeRecord = function(p){ made = p; return origMake(p); };
    try{
      v.core.setDB({ schemaVersion: 3, analytics: true, deviceId: "d-probe-00000000", items: [], weights: [], weightSettings: null });
      v.page.onLoad({ from: "home" });
      v.page.extractAndSettle("今天 67 公斤", v.page.stampRecog());
      v.page.onConfirm();
      assert(made, "确认并保存时必须构造记录（走 L1 的 makeRecord）");
      assert(made.source === "voice",
        "语音记的记录来源必须是 voice（否则「哪些是语音记的」这条数据丢了），实得 " + made.source);
      assert(made.unit === "kg",
        "语音记录的录入单位必须记 kg（核对浮层以公斤编辑），实得 " + made.unit);
      assert(made.text === "67",
        "落库值必须是换算后的公斤值 67（67 公斤 = 67000 克），实得 " + made.text);
      const handoff = require(path.join(MINI, "utils", "weight-handoff.js"));
      assert(handoff.takePending() === null,
        "from=home 必须**直接落库**，不得走跨页交接（那是 from=add 的路）");
    } finally {
      weightMod.makeRecord = origMake;
      v.dispose();
    }
  }

  // ③ **录入页：只填空字段，不覆盖已手填**（F03-B9 · F-03-AC-10）
  {
    const a = loadMiniPage("pages/weight/add.js");
    try{
      a.core.setDB({ schemaVersion: 3, analytics: true, deviceId: "d-probe-00000000", items: [], weights: [], weightSettings: null });
      a.page.onLoad({});
      a.resolveReady();
      // 手填：体重 + 备注（**不得被语音回填覆盖**）
      a.page.setData({ "form.text": "70", "form.note": "早餐后" });
      a.page.valueDraft = "70";
      const handoff = require(path.join(MINI, "utils", "weight-handoff.js"));
      handoff.setPending({ text: "67", unit: "kg", date: "2026-10-26", note: "模型抽的备注" });
      a.page.onShow();
      assert(a.page.data.form.text === "70",
        "语音回填**不得覆盖已手填的体重**，实得 " + JSON.stringify(a.page.data.form.text));
      assert(a.page.data.form.note === "早餐后",
        "语音抽到的备注**不得覆盖已手填的备注**，实得 " + JSON.stringify(a.page.data.form.note));
      assert(a.page.voiceSource === "voice",
        "语音回填过的记录落库来源必须是 voice，实得 " + a.page.voiceSource);
    } finally { a.dispose(); }
  }

  // ④ **录音上限必须走 L1 的常量**（页面层不自己写死秒数）
  {
    const src = read("miniprogram/pages/weight/voice.js");
    assert(src.indexOf("weight.WT_VOICE_MAX_MS") >= 0,
      "录音上限必须用 L1 的常量 weight.WT_VOICE_MAX_MS（页面层写死秒数 = 第二份真相）");
    assert(!/duration:\s*60000/.test(src), "录音时长不得写死成 60000（上限是 30 秒 · F03-B3）");
  }
});

/**
 * 【DoD 120】r59 · 瘦了么阶段三 · **取消路径**（语音记一次）
 * -----------------------------------------------------------------------------
 * ⚠️ **为什么单独一条**：DoD 120⑧ 明文承诺「**取消不产生记录、不上报**」——
 *   但前面三条守卫都只覆盖「正常路径」，**取消这一条路当时没人守**。
 *   → 这类「DoD 里写了、但没有断言兜住」的子句 = **零有效覆盖**（看着全绿，实际没人验）。
 *
 * ⚠️ **取消不是一次「语音尝试」**：所以**不得**报 `weight_voice_result`
 *   （那会让后台的失败率被用户的「随手取消」拉高 → 指标失真）；
 *   也没录成 → **不得**报 `weight_voice_record`（用户根本没录音）。
 * ========================================================================== */
check("r59 · 瘦了么语音页面（DoD 120）：**取消不产生记录、不上报**（取消不是一次语音尝试）", () => {
  const v = loadMiniPage("pages/weight/voice.js", { asrText: "今天 67 公斤" });
  try{
    v.core.setDB({ schemaVersion: 3, analytics: true, deviceId: "d-probe-00000000", items: [], weights: [], weightSettings: null });
    v.page.onLoad({ from: "home" });
    v.page.onCancel();

    // ① **回到示例态 + 回上一屏**（不能停在录音态）
    assert(v.page.data.stage === "example",
      "取消后必须回到示例态（不能停在录音态等用户），实得 " + v.page.data.stage);
    assert(v.actions.some(function(a){ return a.kind === "navigateBack"; }),
      "取消必须回上一屏（留在语音页 = 用户被卡住）");

    // ② **取消后即使录音器的回调回来 → 也不得发起识别**（取消先置标志 → onStop 不发请求）
    v.page.recognize({ tempFilePath: "/tmp/stub-voice.aac" });

    // ③ **不得报结果类事件**（`weight_voice_example_view` 是示例曝光，与取消无关，不在此列）
    const evs = v.trackLog().filter(function(e){ return e.name.indexOf("weight_voice_") === 0; });
    const results = evs.filter(function(e){ return e.name === "weight_voice_result"; });
    assert(results.length === 0,
      "取消后不得上报 weight_voice_result（取消不是一次语音尝试 → 会把失败率拉高），实得 " + results.length + " 次");
    const recs = evs.filter(function(e){ return e.name === "weight_voice_record"; });
    assert(recs.length === 0,
      "取消后不得上报 weight_voice_record（用户根本没录成），实得 " + recs.length + " 次");

    // ④ **不得落库**
    const w = v.core.getDB();
    assert(!Array.isArray(w.weights) || w.weights.length === 0,
      "取消后不得产生任何体重记录（用户没确认的东西不许进台账）");

    // ⑤ **不得弹任何提示**（用户是自己主动取消的 → 不需要「已取消」这类噪音）
    assert(!v.actions.some(function(a){ return a.kind === "toast" || a.kind === "modal"; }),
      "取消不得弹任何提示（用户自己取消的，不需要额外告知）");
  } finally { v.dispose(); }
});

check("r51 · 文本工具族（映射表钉死 / 码位序 / 多口径字数 / 独立裁判）【DoD 118】", () => {
  const kit = require(path.join(MINI, "utils", "kit.js"));
  const i18n = require(path.join(MINI, "i18n", "index.js"));
  const devJs = read("miniprogram/pages/kit/devtool.js");
  const devWxml = read("miniprogram/pages/kit/devtool.wxml");
  const devCode = stripComments(devJs);
  const devWxmlCode = stripComments(devWxml);
  const L = i18n.ns("kit");

  // ① **三个新目录项**（同 dev 分类 / 同一路由 devtool / 三个 mode / 已上线）
  for (const [id, mode] of [["fullwidth", "fullwidth"], ["dedupe", "dedupe"], ["charcount", "charcount"]]){
    const it = kit.findItem(id);
    assert(!!it, "目录项「" + id + "」必须存在");
    assert(it.cat === "dev", "目录项「" + id + "」必须在 dev 分类，实得 " + (it && it.cat));
    assert(it.route === "devtool", "目录项「" + id + "」必须仍在开发者工具页上（route=devtool），实得 " + (it && it.route));
    assert(it.mode === mode, "目录项「" + id + "」的 mode 必须是 " + mode + "，实得 " + (it && it.mode));
    assert(it.status === "live", "目录项「" + id + "」必须已上线（status=live）");
  }
  // ② **WXML 必须真的有这三个子模式的块**（只在 JS 里定义 = 界面切过去是空白）
  for (const mode of ["fullwidth", "dedupe", "charcount"]){
    assert(new RegExp("mode === '" + mode + "'").test(devWxmlCode),
      "WXML 必须真的有「" + mode + "」子模式的块（只定义不渲染 = 切过去一片空白）");
  }
  assert(/fwOut/.test(devWxmlCode) && /ddLines/.test(devWxmlCode) && /ccStats/.test(devWxmlCode),
    "WXML 必须摆全角半角的结果、去重后的行、字数统计的八行结果");

  // ③ **页面层不得自己写判据**（DoD 111② 的同一条纪律，本族照抄）
  // ⚠️⚠️ **「页面上出现过 kit.devXxx(」是不够的** —— 变异可以把 L1 的结果**丢弃**、
  //   页面另造一份假的（实测 M576：`const r = {ok:true, lines:[], ...}; const _x = kit.devDedupeSort(...)`
  //   → **调用还在** → 粗判据照样绿 → 那条变异**根本没在测「页面用不用 L1」**）。
  //   → 判据必须是「**L1 的返回值被赋给了一个变量，且该变量真被读取**」。
  //   ⚠️ `devCode` 已 stripComments → `[^;]*` 不会跨到下一条语句（语句里没有真 `;` 可跨）。
  for (const fn of ["devFullToHalf", "devHalfToFull", "devDedupeSort", "devCharCount"]){
    // 赋值形态容许三元：`const r = (dir === "toFull") ? kit.devHalfToFull(...) : ...`
    const m = devCode.match(new RegExp("const\\s+(\\w+)\\s*=\\s*[^;]*?kit\\." + fn + "\\("));
    assert(m, "页面必须把 L1 的 " + fn + " 返回值赋给变量（不许丢弃后另造一份假的）");
    assert(new RegExp("\\b" + m[1] + "\\s*\\.").test(devCode),
      "L1 的 " + fn + " 返回值必须真被读取（变量 " + m[1] + " 不得被丢弃后另造一份）");
  }
  // ⚠️ **排序不许用 localeCompare**（依赖 locale → 跨端跨语言不一致）
  assert(!/localeCompare/.test(devCode),
    "页面层不得用 localeCompare（按本地化规则排 → 依赖运行环境的 locale → 跨端不一致）");
  // ⚠️ **排序不许用无比较器的 sort()**（那是 UTF-16 码元序 → 非 BMP 字符位置与码位序不同 = 跨端漂）
  assert(!/\.sort\(\s*\)/.test(devCode),
    "页面层不得用无比较器的 sort()（那是 UTF-16 码元序 → 跨端漂）");
  // ⚠️ **方向语义必须取自 L1**（不许按「0 就是转半角」硬编码）
  assert(/DEV_FW_DIRS/.test(devCode), "页面的全角半角方向必须取自 L1 的 DEV_FW_DIRS（不许按下标硬编码）");
  assert(Array.isArray(kit.DEV_FW_DIRS) && kit.DEV_FW_DIRS.length === 2, "L1 的方向表应有 2 项");
  assert(L.devtool.fullwidth && Array.isArray(L.devtool.fullwidth.dirs) &&
         L.devtool.fullwidth.dirs.length === 2,
    "i18n 的方向名数组必须有 2 项（顺序反了界面就反了）");

  // ④ **i18n 文案必须齐全**（漏一个 → 界面显示空白）
  for (const k of ["codePoints", "utf16", "chars", "spaces", "words", "han", "lines", "bytes"]){
    assert(typeof L.devtool.charcount[k] === "string" && L.devtool.charcount[k].length > 0,
      "i18n 的 kit.devtool.charcount." + k + " 缺失（字数统计的八个口径必须都有标签）");
  }
  assert(typeof L.devtool.dedupe.statLabel === "string" && L.devtool.dedupe.statLabel.length > 0,
    "i18n 的 kit.devtool.dedupe.statLabel 缺失");
  assert(typeof L.devtool.fullwidth.changedLabel === "string" && L.devtool.fullwidth.changedLabel.length > 0,
    "i18n 的 kit.devtool.fullwidth.changedLabel 缺失");
  assert(L.devtool.err && L.devtool.err.E_TEXT, "错误码「E_TEXT」必须有文案（漏了 → 界面显示空白）");
  // ⚠️ **口径说明必须写在界面上**（缺一条用户就会误用）
  for (const p of ["fullwidth", "dedupe", "charcount"]){
    assert(typeof L.devtool[p].note === "string" && L.devtool[p].note.length > 0,
      "i18n 的 kit.devtool." + p + ".note 缺失（口径必须写在界面上）");
  }

  // ⑤ **两张表必须与官方一致**（Unicode 18.0.0 官方区间 / JavaScript `\s`）
  assert(JSON.stringify(kit.DEV_HAN_RANGES) === JSON.stringify([
    [0x3400, 0x4DBF], [0x4E00, 0x9FFF], [0xF900, 0xFA6D], [0xFA70, 0xFAD9],
    [0x20000, 0x2A6DF], [0x2A700, 0x2B81E], [0x2B820, 0x2CEAD], [0x2CEB0, 0x2EBE0],
    [0x2EBF0, 0x2EE5D], [0x2F800, 0x2FA1D], [0x30000, 0x3134A], [0x31350, 0x33479]
  ]), "汉字区间表必须与 Unicode 18.0.0 官方 PropList 逐段一致");
  {
    const ws = new Set(kit.DEV_WS_CP);
    let bad = 0;
    for (let cp = 0; cp <= 0xFFFF; cp++){
      if (ws.has(cp) !== /\s/.test(String.fromCodePoint(cp))) bad++;
    }
    assert(bad === 0, "空白码位表必须与 JavaScript `\\s` 一致，实得 " + bad + " 处不一致");
  }

  // ⑥ **独立裁判**（与本仓完全不同源）：NFKC 逐码位 + UTF-8 字节序 + Node 运行时
  {
    let bad = 0;
    for (let cp = 0xFF01; cp <= 0xFF5E; cp++){
      const ch = String.fromCodePoint(cp);
      if (kit.devFullToHalf(ch).text !== ch.normalize("NFKC")) bad++;
    }
    assert(bad === 0, "全角→半角必须逐码位等于 NFKC（94 个全角码位），实得 " + bad + " 处不一致");
    const byBytes = (a, b) => Buffer.compare(Buffer.from(a, "utf8"), Buffer.from(b, "utf8"));
    let bad2 = 0;
    for (const s of ["b\nA\na\nZ", "😀\n\uFFFD\n𠀀", "  Apple\nbanana\napple\n\n  Cherry  \nbanana"]){
      for (const ignoreCase of [true, false]){
        for (const trim of [true, false]){
          const r = kit.devDedupeSort(s, { ignoreCase, trim });
          const keys = r.lines.map(l => (ignoreCase ? l.toLowerCase() : l));
          for (let i = 1; i < keys.length; i++) if (byBytes(keys[i - 1], keys[i]) > 0) bad2++;
        }
      }
    }
    assert(bad2 === 0, "去重结果必须按 UTF-8 字节序（== 码位序）递增，实得 " + bad2 + " 处逆序");
    let bad3 = 0;
    for (const s of ["", "中文", "中文abc 123 ！", "a😀b", "a\nb\r\nc"]){
      const r = kit.devCharCount(s);
      if (r.codePoints !== [...s].length) bad3++;
      if (r.utf16 !== s.length) bad3++;
      if (r.bytes !== Buffer.byteLength(s, "utf8")) bad3++;
    }
    assert(bad3 === 0, "字数统计的码点数 / UTF-16 / UTF-8 字节数必须与 Node 运行时一致");
  }

  // ⑦ **边界如实**（超限报 E_TEXT，不截断）
  // ⚠️ **长度必须写死成字面量** —— 写成 `kit.DEV_TEXT_MAX_INPUT + 1` 就是**拿被测常量自己当期望值**：
  //   变异把上限从 10 万放大到 1000 万 → 这里构造的输入也跟着变长 → 相对关系不变 → 断言照样绿
  //   → **对上限值完全没有区分力**（实测 M574 漏网）。
  assert(kit.devFullToHalf("a".repeat(100001)).err === "E_TEXT", "超长输入应报 E_TEXT");
  assert(kit.devDedupeSort("a\n".repeat(100000)).err === "E_TEXT", "超长输入应报 E_TEXT");
  assert(kit.devCharCount("a".repeat(100001)).err === "E_TEXT", "超长输入应报 E_TEXT");
  // ⚠️ **上限值本身要钉死**（PRD 写死是 10 万码元）—— 上面三条只保证「超长会报错」，
  //   上限被改成 20 万时它们仍绿 → 必须有一条直接钉住规格值的断言。
  assert(kit.DEV_TEXT_MAX_INPUT === 100000,
    "输入上限必须是 10 万码元（实测 " + kit.DEV_TEXT_MAX_INPUT + "）");
});

/**
 * L3 真机清单的「实需人工验 N 条」声称必须与**清单实际条目数**一致（r61）
 * ----------------------------------------------------------------------------
 * ⚠️ **为什么要有这条**：r60 把这个数写成 **51 条** → **是错的** → 真值 **74 条**。
 *   错因：数条目时用「ID 前缀正则」→ 只认 `1-15` / `L\d+-\d+` / `P\d+` 三种格式
 *   → **§5~§8 的 Q1–Q6 与 R1–R12 共 23 条被静默丢弃** → 少算了 23 条。
 *   ⚠️ **教训**：清单类文档的条数**不能靠 ID 格式猜** → 必须**逐节穷举 + 按列位解析**。
 * ⚠️ **口径**（本条就是唯一那份口径）：
 *   验收项总数 = `docs/L3真机验收清单.md` 里**全部 7 列「验收项」表**的行数
 *              （表头 = `# | 验收项 | 怎么验 | 相关 DoD | 状态 | 结论 | 证据`；
 *                §1「验收前的前置条件」是 **4 列表** → **不是验收项** → 不计）
 *   实需人工真机验 = 验收项总数 − 状态列标「不适用（已放弃）」的行数
 * ⚠️ **「合计声称」≠「基线声称」**：正文里还有「v1.0 实际需人工验 **13** 条」（§0 基线表的范围，
 *   合法值就是 13）→ **不能**拿它跟 74 比 → 所以匹配必须带「合计 / 全部」限定词。
 */
check("L3 真机清单的「实需人工验 N 条」声称必须与清单实际条目数一致（r61 · 防再漏数）", () => {
  // —— ① 实测：逐节穷举 7 列验收项表 ——
  const l3 = read("docs/L3真机验收清单.md");
  assert(l3.length > 0, "docs/L3真机验收清单.md 不存在或读不到");
  let items = 0, abandoned = 0, inTable = false, cols = 0;
  for (const ln of l3.split("\n")){
    if (!ln.trim().startsWith("|")){ inTable = false; cols = 0; continue; }
    const body = ln.split("|").map(function(x){ return x.trim(); }).slice(1, -1);
    if (body.length < 3) continue;
    if (body[0] === "#" || body[0] === "编号"){
      // ⚠️ **只认 7 列且第 2 列是「验收项」的表** → §1 的 4 列前置条件表不算
      cols = (body.length === 7 && body[1] === "验收项") ? 7 : 0;
      inTable = cols > 0;
      continue;
    }
    if (/^[-: ]+$/.test(body[0])) continue;
    if (!inTable) continue;
    items++;
    if (body[4] && /不适用（已放弃）/.test(body[4])) abandoned++;
  }
  assert(items > 0, "L3 真机验收清单里一条「验收项」表行都没解析到 —— 解析口径坏了");
  const real = items - abandoned;
  // —— ② 四份正文里的「合计 N 条」声称必须逐处等于实测 ——
  // ⚠️ **必须先剥掉 markdown 强调符**（r61 负向测试实测：不剥 → README 那两处 `**74**` 看不见
  //   → 守卫对 r60 的原始错误**零区分力** → 假绿守卫）。
  // ⚠️ **数字前允许 ≤12 个非数字字符**（容忍「合计 74 条」「合计：74」「合计**74**」）。
  // ⚠️ **不能放宽到「实需人工验」裸词** —— 那是**基线 13 条**的声称（合法值 13）→ 会误判。
  const CLAIM = /(?:实需人工验合计|全部实需人工验)[^\d]{0,12}(\d+)/g;
  const norm = function(t){ return t.replace(/[*`]/g, ""); };
  const files = ["README.md", "docs/现状梳理.md", "docs/PRD.md", "docs/L3真机验收清单.md"];
  let seen = 0;
  for (const f of files){
    const raw = read(f);
    assert(raw.length > 0, "读不到 " + f);
    const txt = norm(raw);
    let m; CLAIM.lastIndex = 0;
    while ((m = CLAIM.exec(txt)) !== null){
      seen++;
      const n = parseInt(m[1], 10);
      assert(n === real,
        f + " 声称「实需人工验 " + n + " 条」，但 L3 清单实际是 " + real +
        " 条（验收项 " + items + " − 已放弃 " + abandoned + "）—— 声称与清单脱节");
    }
  }
  // ⚠️ **不许「零声称」时恒真**：声称被删光 → 检查会空跑 → 必须仍红
  assert(seen >= 8, "只找到 " + seen + " 处「实需人工验 N 条」合计声称（至少应有 8 处）—— 声称被删光或写法变了");
});

check("r62 · 待办读盘必须区分「空 / 损坏 / 版本不认识」（F-07 异常表 / F-08 异常表：**不静默清空**）", () => {
  // ⚠️ **为什么必须有这条守卫**（r62 自审实测抓到的真缺陷）：
  //   原实现只有一个 `load()`，**读失败**与**读出来是空**都返回 `[]` →
  //   页面据此显示「还没有待办」→ 用户的待办其实还在设备上 → **界面说谎**
  //   （PRD 原文：「存储损坏 / 版本不认识 → 提示「数据读取失败」并给「重试 / 清空」出口；**不静默清空**」）。
  const store = read("miniprogram/utils/todo-store.js");
  assert(/function\s+loadState\s*\(/.test(store),
    "utils/todo-store.js 必须提供 loadState()（四态读盘：空 / 正常 / 损坏 / 版本不认识）");
  assert(/READ_CORRUPTED/.test(store) && /READ_BAD_VERSION/.test(store),
    "todo-store 必须有「损坏」与「版本不认识」两个状态（只有「空 / 非空」= 分不出来）");
  // ⚠️ **页面必须真的用四态那一版**（用宽容版 `load()` = 又把两者混回去了）
  for (const p of ["miniprogram/pages/todo/index.js", "miniprogram/pages/todo/export.js"]){
    const c = read(p);
    assert(/todoStore\.loadState\s*\(/.test(c),
      p + " 必须用 todoStore.loadState() 读盘（用 load() 会把「读不出来」显示成「没有待办」）");
  }
  // ⚠️ **列表页一条都不许用宽容版**（它只有「列表」这一件事 → 没有任何需要「不区分」的场合）
  const listPage = read("miniprogram/pages/todo/index.js");
  assert(!/todoStore\.load\s*\(/.test(listPage),
    "pages/todo/index.js 不许用宽容版 todoStore.load() 读盘（列表页必须能区分「读不出来」）");
  // ⚠️ **待办的四个页面一律不许用宽容版**：宽容版把「读不出来」吞成 `[]` →
  //   写路径会把它**原样写回去**（= 覆盖掉用户其余待办），读路径会显示成「没有」。
  for (const p of ["miniprogram/pages/todo/index.js", "miniprogram/pages/todo/add.js",
                   "miniprogram/pages/todo/detail.js", "miniprogram/pages/todo/export.js"]){
    const c = read(p);
    assert(!/todoStore\.load\s*\(/.test(c),
      p + " 不许用宽容版 todoStore.load()（读不出来会被吞成空数组 → 写回去就覆盖掉用户其余待办）");
  }
  // ⚠️ **错误态必须真的渲染出来**（有判据、没出口 = 用户照样没路走）
  for (const p of ["miniprogram/pages/todo/index.wxml", "miniprogram/pages/todo/export.wxml"]){
    const c = read(p);
    assert(/loadError/.test(c), p + " 必须渲染错误态（loadError）—— 读不出来不许显示成空态");
  }
  const idx = listPage;
  assert(/onRetry/.test(idx) && /onClearBroken/.test(idx),
    "待办列表页必须有「重试」与「清空待办」两个出口（F-07 异常表明写「重试 / 清空」）");
  // ⚠️ **写路径必须走 `mutate()`**（r62 自审抓到的**数据丢失**缺陷）：
  //   宽容版 `load()` 在读不出来时返回 `[]` → 再 `save()` 回去
  //   = **把用户其余的待办整份覆盖掉**（用户只是删了**一条** → 结果全没了）。
  assert(/function\s+mutate\s*\(/.test(store),
    "utils/todo-store.js 必须提供 mutate()（读不出来时**一律不写**）");
  for (const p of ["miniprogram/pages/todo/add.js", "miniprogram/pages/todo/detail.js", "miniprogram/pages/todo/export.js"]){
    const c = read(p);
    assert(/todoStore\.mutate\s*\(/.test(c),
      p + " 的写路径必须走 todoStore.mutate()（宽容版 load() + save() 会覆盖掉用户其余待办）");
  }
});

/**
 * r63 · 待办四态的**消费端**不许把「空」塌回「错误」
 * ============================================================================
 * ⚠️ **为什么要有这条守卫**（r63 用 L2 页面级冒烟实测抓到的 **P0 缺陷**）：
 *   r62 把存储层改成四态（`empty` / `ok` / `corrupted` / `badVersion`），
 *   **但消费端又用 `state !== READ_OK` 把它塌回了两态** →
 *   `empty`（本机没有待办 = 新设备首访的**正常态**）被当成「读取失败」→
 *   ① 列表页 / 导出页显示的是**错误态**而不是空态；
 *   ② `mutate()` **一律不写** → **新用户一条待办都存不进去**；
 *   ③ 录入页弹「读取失败」并**把用户弹回上一页** → **新建入口根本走不通**
 *      （L2 实测：打开 `/pages/todo/add` 会让 automator 通道卡死 —— 页面自己在 onLoad 里导航走了）。
 *
 * ⚠️ **为什么静态闸之前没抓到**：r62 的 L1 只测了**存储层**的四态，**没测消费端**，
 *   也没测**空库能不能写**（最要命的那条路径恰好没人守）→
 *   → 这条守卫 + L1 行为级单测 + 三条专属变异（M658 / M659 / M660）三件套一起钉死。
 */
check("r63 · 待办四态的消费端不许把「空」塌回「错误」（DoD 122⑪）", () => {
  const store = read("miniprogram/utils/todo-store.js");
  assert(/function\s+isReadError\s*\(/.test(store),
    "utils/todo-store.js 必须提供 isReadError()（判「读不出来」的**唯一口径**）");
  assert(/isReadError\s*:\s*isReadError/.test(store),
    "utils/todo-store.js 必须把 isReadError 导出（页面层不许自己写判据）");

  const pages = ["miniprogram/pages/todo/index.js", "miniprogram/pages/todo/add.js",
                 "miniprogram/pages/todo/detail.js", "miniprogram/pages/todo/export.js"];
  for (const p of pages){
    // ⚠️ **必须剥注释** —— 注释里会写「不许写 `state !== READ_OK`」这句话本身（那是**说明**不是**代码**）
    const c = stripComments(read(p));
    assert(!/!==\s*todoStore\.READ_OK/.test(c),
      p + " 不许用 `state !== READ_OK` 判「读不出来」" +
      "（那会把 `READ_EMPTY`（本机没有待办）当错误 → 新用户看到「读取失败」、写路径一律拒绝 → 待办整个不可用）");
    assert(!/!==\s*todoStore\.READ_OK/.test(stripComments(read("miniprogram/utils/todo-store.js"))),
      "utils/todo-store.js 里也不许用 `state !== READ_OK`（mutate 必须走 isReadError()）");
    if (/todoStore\.loadState\s*\(/.test(c)){
      assert(/todoStore\.isReadError\s*\(/.test(c),
        p + " 调了 todoStore.loadState() 就**必须**用 todoStore.isReadError() 判「读不出来」（唯一口径）");
    }
  }
  // ⚠️ **`mutate()` 的判据必须允许 `empty`**：空库里没有任何东西可覆盖 → 必须能写
  //   （r63 P0：旧判据让新用户一条待办都存不进去）
  const storeCode = stripComments(store);
  assert(/isReadError\s*\(\s*res\.state\s*\)/.test(storeCode),
    "utils/todo-store.js 的 mutate() 必须用 isReadError(res.state) 判（不许用 `state !== READ_OK`）");
});

check("r64 · 记账 / 待办各必须有一条**页面级核心闭环**检查（空库 → 录入一条 → 真落盘 → 列表出现 → 不是错误态）", () => {
  // ⚠️ **为什么要有这条守卫**：r62 落地记账与待办后，**两个工具的业务链路一次都没在真实运行时跑过**
  //   —— C1 只证「页面能打开 + 渲染得出来」（**页面能开 ≠ 点得动 ≠ 存得进去 ≠ 存完看得见**）。
  //   → r63 抓到的那个 P0（空库被当成「读不出来」→ **新用户一条待办都存不进去**）就是
  //     **静态闸与 L1 单测全都看不见**的（它们只测存储层，不测消费端，更不测页面流程）。
  //   → **L2 页面级闭环是唯一能抓到这一类缺陷的闸门** → 它不许被悄悄删掉。
  const l2 = read("tools/l2-smoke.js");
  assert(/C17 待办核心闭环/.test(l2),
    "tools/l2-smoke.js 缺「C17 待办核心闭环」检查（待办的页面级流程没有闸门 → 走不通都没人知道）");
  assert(/C18 记账核心闭环/.test(l2),
    "tools/l2-smoke.js 缺「C18 记账核心闭环」检查（记账的页面级流程没有闸门 → 走不通都没人知道）");

  const i17 = l2.indexOf("C17 待办核心闭环");
  const i18 = l2.indexOf("C18 记账核心闭环");
  assert(i17 >= 0 && i18 > i17,
    "tools/l2-smoke.js 里 C17 / C18 的位置不对（静态守卫取不到各自的检查块）");
  const c17 = l2.slice(i17, i18);
  const c18 = l2.slice(i18);

  // ② **必须读回存储核对**（只看界面 = 界面可能说谎：提示「已保存」但其实什么都没存）
  // ⚠️ **按「读回机制」判，不按某个 API 名判**：C17 直接 `getStorageSync` 读待办键，
  //   C18 走 `readDb()` 助手读主库 → 两者都是「读回存储」，写死一个 API 名会把正确写法判红
  //   （实测：守卫第一次跑就是这么把自己判红的 → **守卫自己也会有错判**）。
  assert(/getStorageSync|readDb\s*\(/.test(c17) && /TODO_KEY/.test(c17),
    "C17 必须读回待办的存储键核对（只看界面 = 界面可能说谎）");
  assert(/getStorageSync|readDb\s*\(/.test(c18) && /ledgerEntries/.test(c18),
    "C18 必须读回主库里的账目核对（只看界面 = 界面可能说谎）");

  // ③ **必须断言「不是错误态」**（读不出来 ≠ 没有 → 显示成空态就是在说谎 · DoD 122⑪）
  assert(/loadError/.test(c17) && /loadError/.test(c18),
    "C17 / C18 必须断言列表页「不是错误态」（读不出来不许显示成「没有」）");
});

check("r62 · 记账首页必须在**主库损坏**时显示错误态，不许显示成「还没有账目」（F-01-AC-09）", () => {
  // ⚠️ **这条守的是「可达性」**：主库损坏时 `app.js` 会留副本并把库**重置成空白**（DoD 20）→
  //   `core.getDB()` 拿到的那份空库**结构完全合法** → 只看结构的错误态**永远不可达** →
  //   「读坏了」被显示成「还没有账目」= **界面说谎**（用户以为账没了）。
  // ⚠️ **判据必须落在 `dbBroken()` 这一处函数体里** —— 满文件搜 `globalData.corrupted`
  //   会被「重试时写回标志」那行骗过去（文件里还有这个词 → 断言照样绿 → 守卫是空的）。
  const c = read("miniprogram/pages/ledger/index.js");
  const m = /function\s+dbBroken\s*\(\)\s*\{([\s\S]*?)\n\}/.exec(c);
  assert(m, "记账首页必须有 dbBroken()（主库损坏判据的唯一出口）");
  assert(/globalData\.corrupted/.test(m[1]),
    "dbBroken() 必须读 app.globalData.corrupted（否则「读坏了」会被显示成「还没有账目」）");
  assert(/storage\.load\s*\(/.test(c),
    "记账首页的「重试」必须真的重新读盘（storage.load()）—— 重渲染内存里那份不算重试");
});

check("r31 · 文档里的**实测规模数字**必须与实测一致（含第四闸自己的断言数）【DoD 103】", () => {
  const { REGISTRY, compareEntry, isOutsideGatesOnly, locateEntry } = require("./docnums.js");
  const bad = [];
  for (const e of REGISTRY){
    // ⚠️ 「闸外专属」的口径**不能在本闸实测**（会再起一个第四闸 → 无限递归）→ 只校验定位唯一性
    if (isOutsideGatesOnly(e)){
      const loc = locateEntry(e);
      if (!loc.ok) bad.push("「" + e.label + "」（" + e.doc + "）：" + loc.why);
      continue;
    }
    const cmp = compareEntry(e, { minicheckTotal: CHECKS });
    if (!cmp.ok) bad.push("「" + cmp.label + "」（" + e.doc + "）：" + cmp.why);
  }
  assert(bad.length === 0,
    "以下文档数字与实测对不上（散文里的数字也必须有人守）：\n   - " + bad.join("\n   - "));
});
console.log("\n" + "=".repeat(46));
if (failures.length){
  console.log("❌ 小程序守卫失败 " + failures.length + " 项：");
  failures.forEach(function(f){ console.log("   - " + f); });
  process.exit(1);
}
console.log("✅ 小程序守卫全部通过");
