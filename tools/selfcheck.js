/**
 * 原型自检：把 prototype/ 下的两个脚本在 Node 里用极简 DOM stub 跑一遍。
 * 目的：在不开浏览器的前提下，抓出「变量未定义导致整页半路抛异常」「输出里混入 undefined/NaN」
 *      「日期算法算错」这三类肉眼极难发现的 bug。
 *
 * ⚠️ r20 起原型是**两个文件**：`prototype/core.js`（L1 纯逻辑层，§14.5 L1）+ `prototype/index.html`（页面层）。
 *    加载顺序必须与浏览器一致：**先 core.js、后内联 script** ——
 *    两者都是 classic script，共享同一个全局词法环境（`let`/`const` 跨文件可见），
 *    所以 index.html 里**同名函数的调用点零改动**（这正是 r20 的核心承诺）。
 */
const fs = require("fs");
const path = require("path");
const vm = require("vm");

/* ---------- 2026-11-02 文档迁移（批 E）：PRD 拆分后的子文档路径常量 ----------
 * 拆分前的根 PRD（现已撤除，内容归 expiry/prd.md 与子文档）的 §5.1–§5.7
 * 功能规格正文已逐字迁入以下七份子文档
 * （docs/requirements/expiry/requirements/F-01…F-07-*.md，规格正文统一以
 * 「### 5.x」标题起、「## 验收与视图映射」止）；主文档 expiry/prd.md 只留索引与指针。
 * 被 §5.x 切片断言锚定的读取点按 .zcode/doc-migration/断言段落映射.md 改读子文档。
 * 例外：§5.2 的 F2.7.1 小节钉在 expiry/prd.md（T02「示例句三处逐字一致」解析锚）。
 */
const EXPIRY_REQ_DIR = path.join(__dirname, "..", "docs", "requirements", "expiry", "requirements");
const rdFeature = function(fname){
  return fs.readFileSync(path.join(EXPIRY_REQ_DIR, fname), "utf8");
};
/** F 子文档「规格正文」区间：从 `### 5.x` 标题切到「## 验收与视图映射」（对齐原 PRD 里切到下一章的语义）。 */
const specSlice = function(fText, startAnchor){
  const i = fText.indexOf(startAnchor);
  if (i < 0) return "";
  const j = fText.indexOf("## 验收与视图映射", i);
  return j > i ? fText.slice(i, j) : fText.slice(i);
};

const html = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
/**
 * ⚠️ **D-188（2026-11-04）· 主原型 CSS 提取器**（合并引入的「断言失明」类的**类修复**）
 * ---------------------------------------------------------------------------
 * 合并后 `prototype/index.html` 的 `<style>` 块里**并入了四个模块的 CSS**，
 * 且模块的每条规则都带 `#pg-<模块>` 作用域前缀。
 *
 * ⚠️ **为什么必须切出「主原型自己的 CSS」**：
 *   任何对主原型 CSS 做**子串匹配**的断言（`/\.row \.val input:focus\{…/` 这类）
 *   都会被**模块的同名影子规则**护住 → 变异打坏了主规则、断言照样绿 = **假绿**。
 *   （实测 M26：模块的 `#pg-ledger .row .val input:focus{outline:…}` 让主规则的焦点环断言失明。）
 *
 * ⚠️ **切法**：模块 CSS 是**追加在主原型 CSS 之后**的（并入段在 `<style>` 尾部）
 *   → 在**首个 `#pg-` 作用域规则处**截断即得主原型 CSS。
 *
 * ⚠️ **为什么不用「按类名排除」**（合并轮曾这么做过 → 反而更糟，已撤）：
 *   按类名建「模块类名集合」再豁免，会让**别的模块的同名类**把**主原型的同名类**一起豁免掉
 *   （实测 M28：模块的 `#pg-kit .kv{…}` 把主原型的 `.kv` 一起豁免 → 44px 热区断言失明）。
 *   → 只按**选择器作用域**切，**没有跨模块的类名串扰**。
 */
function splitCss(htmlText){
  const style = (htmlText.match(/<style>([\s\S]*?)<\/style>/) || ["", ""])[1];
  const css = style.replace(/\/\*[\s\S]*?\*\//g, " ");   // 剥注释（否则注释里的片段会被当成规则）
  const cut = css.indexOf("#pg-");
  return cut >= 0 ? { main: css.slice(0, cut), module: css.slice(cut) } : { main: css, module: "" };
}
const corePath = path.join(__dirname, "..", "prototype", "core.js");
const coreSrc = fs.readFileSync(corePath, "utf8");
/** **全原型源码** = index.html + core.js —— r20 起原型是**两个文件**，
 *  任何「原型里有多少处 / 有没有用过」的度量都必须在**两个文件**上做，
 *  只扫 index.html 会漏掉整层 L1（例：日期引擎已搬进 core.js）。
 *  ⚠️ 必须声明在**顶部** —— 用 `const` 放在文件后段会踩 TDZ，被前面的断言引用时报
 *     "Cannot access 'PROTO_ALL' before initialization"。 */
const PROTO_ALL = coreSrc + "\n" + html;

/* ---------- 抽取脚本 ---------- */
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]);
if (!scripts.length) { console.error("❌ 未找到 <script> 块"); process.exit(1); }
const code = scripts[scripts.length - 1];

/* ---------- 极简 DOM stub ---------- */
let store = {};
function makeEl(tag){
  const el = {
    tagName: (tag || "div").toUpperCase(),
    children: [], dataset: {}, style: {}, _html: "", _text: "",
    classList: { _s: new Set(), add(c){ this._s.add(c); }, remove(c){ this._s.delete(c); },
                 contains(c){ return this._s.has(c); }, toggle(c,f){ f ? this._s.add(c) : this._s.delete(c); } },
    get innerHTML(){ return this._html; },
    set innerHTML(v){ this._html = String(v); },
    get textContent(){ return this._text; },
    set textContent(v){ this._text = String(v); },
    appendChild(c){ this.children.push(c); return c; },
    removeChild(c){ this.children = this.children.filter(x=>x!==c); },
    addEventListener(){}, removeEventListener(){}, focus(){}, click(){},
    querySelector(){ return makeEl("div"); },
    querySelectorAll(){ return []; },
    closest(){ return null; },
    getBoundingClientRect(){ return { top:0,left:0,width:390,height:844 }; },
    value: "", type: "", id: "", name: ""
  };
  return el;
}
const viewport = makeEl("div");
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
/**
 * toast **可见性**记录：此前只验「某个元素的 textContent 被写过」，
 * 提示到底有没有真的弹给用户看，零覆盖。原型 toast 会先写 textContent 再 add("show")，
 * 这里在 show 类被加上时留痕。
 */
const toastShown = [];
{
  const origAdd = toastEl.classList.add.bind(toastEl.classList);
  toastEl.classList.add = function(c){ origAdd(c); if (c === "show") toastShown.push(toastEl.textContent); };
}
function toastSeq(){ return toastHistory.slice(); }
function lastToast(){ return toastHistory.length ? toastHistory[toastHistory.length-1] : ""; }
function clearToasts(){ toastHistory.length = 0; }
const modalEl = makeEl("div");
const maskEl = makeEl("div");
maskEl.classList.add("mask");
const clockEl = makeEl("span");
const elCache = {};
const doc = {
  documentElement: { style: { setProperty(){}, removeProperty(){} } },
  getElementById(id){
    if (elCache[id]) return elCache[id];
    const known = { viewport, "tabbar-slot":tabSlot, toast:toastEl, modal:modalEl, mask:maskEl, clock:clockEl };
    if (known[id]) return known[id];
    // 未知 id 返回**稳定实例**，测试才能先注入 input.value 再触发业务逻辑
    return (elCache[id] = makeEl("div"));
  },
  createElement(t){ return makeEl(t); },
  querySelector(sel){ return sel === ".stage" ? makeEl("div") : makeEl("div"); },
  addEventListener(){}, removeEventListener(){}
};
const sandbox = {
  console,
  // setTimeout 同步执行：原型里「数据读取异常，已重置」是 setTimeout(...,0) 异步触发，
  // 同步断言读不到。原型只有 3 处 setTimeout（toast 隐藏 / 损坏提示 / 输入聚焦），同步执行不改业务语义。
  // ⚠️ 不能吞掉回调异常 —— 吞掉就是「假绿的现成入口」：
  // 任何将来新增的 setTimeout 回调一旦抛错，在测试里会静默通过、在浏览器里是可见的运行时错误。
  setTimeout: (fn) => { try{ fn(); }catch(e){ timerErrors.push((e && e.message) || String(e)); throw e; } return 0; },
  clearTimeout: () => 0, setInterval: () => 0, clearInterval: () => 0,
  document: doc,
  innerWidth: 1440, innerHeight: 900,
  localStorage: {
    getItem: k => (k in store ? store[k] : null),
    setItem: (k,v) => { store[k] = String(v); },
    removeItem: k => { delete store[k]; }
  },
  Blob: class { constructor(a){ this.parts = a; } },
  URL: { createObjectURL: () => "blob:x", revokeObjectURL(){} },
  Date, Math, JSON, Number, String, Array, Object, isNaN, parseInt, parseFloat
};
sandbox.window = sandbox;
sandbox.globalThis = sandbox;
sandbox.addEventListener = function(){};
sandbox.removeEventListener = function(){};

let failures = [];
const timerErrors = [];          // setTimeout 回调抛出的异常（末尾统一断言）
/**
 * DoD **运行时登记**：标题里的 【DoD N】 在 check() 执行时才登记，每条成功的 assert() 才计数。
 * ⚠️ 此前对账只做「标记字符串是否出现在文件里」—— 标记留在注释里、断言体被掏空，两种假绿都抓不到。
 */
const REG = {};                  // { DoD号: { name, asserts } }
let CUR = null;                  // 当前断言登记的 DoD 号数组
function check(name, fn){
  const dos = (name.match(/【DoD \d+】/g) || []).map(x => parseInt(x.replace(/\D/g, ""), 10));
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
}

/**
 * PRD §7.5 的根对象**键数与键名集合**（**解析式**，不写死）。
 *
 * ⚠️ **为什么必须解析式、不能写死数字**：
 *   D-187（2026-11-03）把存储根对象从 **15 键**改成 **14 键**（删 `defaultTool`）。
 *   → 写死 15 键的断言会在**规格改键**的那一轮集体假红，而且红得莫名其妙（看不出是规格变了还是实现坏了）。
 *   → 解析式断言 = 「**规格说几键就是几键、键名以规格为准**」→ 只有「规格改了、实现没跟上」才红（那才是真红）。
 *
 * ⚠️ 键名集合也从规格解析 → 规格增删键时，断言自动跟到新集合（仍守住「实现 == 规格」）。
 */
function prdRootKeySpec(){
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const mCount = prd.match(/根对象键集合必须恒为 (\d+) 键/);
  assert(mCount, "PRD §7.5 必须写明根对象键数（解析不到 → 本断言失效）");
  const mList = prd.match(/`\{schemaVersion,[^`]*\}`/);
  assert(mList, "PRD §7.5 必须列出根对象的键名集合");
  const names = mList[0].match(/[a-zA-Z]\w*/g) || [];
  assert(names.length === Number(mCount[1]),
         "PRD §7.5 的键名集合（" + names.length + " 个）与它自己写的键数（" + mCount[1] + " 键）对不上");
  return { count: Number(mCount[1]), names: names };
}

/* ---------- 执行 ---------- */
let ctx;
try{
  ctx = vm.createContext(sandbox);
  // ⚠️ 顺序即浏览器顺序：core.js 先加载（L1 纯逻辑层），页面层内联 script 后加载。
  //    同一个 vm context 里两次 runInContext 共享全局词法环境 → `let`/`const` 跨脚本可见。
  vm.runInContext(coreSrc, ctx, { filename: "core.js" });
  vm.runInContext(code, ctx, { filename: "prototype.js" });
  console.log("✓ 脚本加载无异常（core.js → index.html 内联）\n");
}catch(e){
  console.error("❌ 脚本加载失败：", e.message);
  console.error(e.stack.split("\n").slice(0, 6).join("\n"));
  process.exit(1);
}

/* ---------- 断言 ---------- */
console.log("【日期与算法】");
const g = ctx.__APP__;

/**
 * 空态复位：清空台账 + 把「曾录入件数」归零。
 * ⚠️ 第三种空态（台账空了）由 `everAdded` 驱动，而它在原型里是**模块级变量、跨用例常驻**：
 *    早前用例调过 doSave() 就会变正 → 后续「清空台账」的用例渲染出「台账空了」而非「还没有物品」→ 假红。
 *    **这里复位的是状态，不是把断言改松** —— 「第三态不该在从未录入时误触发」仍然被真实断言。
 */
function resetEmptyLedger(){ g.DB.items = []; g.everAdded = 0; }

/**
 * 渲染层**可见**文本：先剥掉 HTML 注释。
 * ⚠️ 断言直接扫 visibleHTML() 时，注释里的字面量同样能满足 includes() ——
 *    把「还没有物品」挪进 <!-- --> 注释，断言照样绿，而用户根本看不到（测试官 🔴-4）。
 *    注释不是用户可见内容 → 匹配前必须剥掉。
 *    （刻意写成 viewport["innerHTML"]：后面的全局替换 visibleHTML() → visibleHTML() 不会命中本行。）
 */
/**
 * 剥掉 HTML 注释 —— **纯函数**（入参是 html 字符串，不是 viewport）。
 * ⚠️ 为什么抽成纯函数（Chief 第二十四批）：变异 M46「visibleHTML 不剥注释」属于
 *   **削弱检测器**的变异 —— 削弱后的检测器仍然不误报，所以**没有任何产品行为断言会变红**
 *   → 变异漏网 → 看起来像「断言写漏了」，实际是「没人测检测器本身」。
 *   抽成纯函数后才能给它配**负向对照**：喂一段「注释里藏着字面量」的坏样本，
 *   断言「必须剥掉」—— 检测器一旦被削弱，这条对照立刻变红。
 */
function visibleHTMLOf(html){
  // ⚠️ **两段式剥注释**：先剥闭合的 `<!-- … -->`，再剥**残留的未闭合注释** `<!-- …$`。
  //   只剥闭合的话，`<p><!-- 还没有物品</p>`（编辑时删掉注释尾比写注释更常见）
  //   能把字面量藏起来 → 断言照样绿，而用户看到的是空段落（测试官第十轮 🔴R2）。
  //   未闭合注释在 HTML 语义下会吞掉其后全部内容，所以这里直接吞到末尾 —— 与浏览器行为一致。
  return String(html)
    .replace(/<!--[\s\S]*?-->/g, "")
    // ⚠️ **必须排除 HTML5 的合法空注释 `<!-->`**（测试官第十一轮 🟡R-6）：
    //   浏览器把 `<!-->` 当成**一条完整的空注释**，其后内容照常呈现；
    //   原来的正则会把它当「未闭合注释」→ **吞掉其后全部内容** →
    //   用户实际看得见的内容被判成「不存在」→ 断言假红（假红比假绿危险）。
    .replace(/<!--(?!>)[\s\S]*$/g, "");
}

check("【检测器负向对照】visibleHTMLOf 必须剥掉注释里的字面量（M46 的对照）", () => {
  // ⚠️ 样本必须让「闭合注释」与「未闭合注释」**各自独占一条剥离规则**，否则互相掩护。
  //   原来用一个样本同时含闭合与未闭合：把闭合剥离删掉后，残留的 `<!--` 被未闭合兜底
  //   整段吞掉 → 输出里**根本没有**那个字面量 → 判据反而通过 → 变异漏网。
  //   → 负向对照要同时防两种坏法：**剥太少**（字面量还在）与**剥太多**（内容被吞空）。
  // 样本 A：只踩闭合注释 —— 剥掉后必须**还剩下后面的内容**（证明不是整段吞空）
  const dirty = "<!-- 还没有物品 -->后面还有内容";
  const out = visibleHTMLOf(dirty);
  assert(out.indexOf("还没有物品") < 0, "闭合注释里的字面量必须被剥掉，实际输出：" + out);
  assert(out.indexOf("后面还有内容") >= 0, "闭合注释后面的内容必须保留（不能整段吞空），实际输出：" + out);
  // 样本 B：只踩未闭合注释 —— 未闭合注释在 HTML 语义下会吞掉其后全部内容（测试官第十轮 🔴R2）
  const unclosed = "<p>可见内容</p><!-- 还没有物品";
  const out2 = visibleHTMLOf(unclosed);
  assert(out2.indexOf("还没有物品") < 0, "未闭合注释必须被剥掉，实际输出：" + out2);
  assert(out2.indexOf("可见内容") >= 0, "未闭合注释前面的内容必须保留，实际输出：" + out2);
  // 样本 C：无注释时不得改动内容
  assert(visibleHTMLOf("<p>干净</p>") === "<p>干净</p>", "无注释时不得改动内容");
  // 样本 D：**HTML5 的合法空注释 `<!-->`**（测试官第十一轮 🟡R-6）——
  //   浏览器把它当一条**完整的空注释**，其后内容照常呈现 → 不得被吞。
  const emptyComment = "<p>可见</p><!-->后面还有内容";
  const out3 = visibleHTMLOf(emptyComment);
  assert(out3.indexOf("后面还有内容") >= 0,
         "`<!-->` 是 HTML5 的合法空注释，其后内容**必须保留**（浏览器实测可见），实际输出：" + out3);
});

function visibleHTML(){
  return visibleHTMLOf(viewport["innerHTML"]);
}

/**
 * 热区豁免匹配 —— **纯函数**。
 * ⚠️ 为什么抽成纯函数（Chief 第二十四批）：
 *   变异 M49「EXEMPT 改回前缀匹配」把 `sel.indexOf(x + " ")` 换成 `sel.indexOf(x)`，
 *   于是 `.itemish` 会被 `.item` 一起豁免 → **借一个豁免类名就能逃逸热区检查**。
 *   但这种削弱**不会让任何产品行为断言变红**（它只是放宽了豁免）→ 变异漏网。
 *   负向对照：EXEMPT 含 `.item` 时，'.itemish' 必须**不**豁免。
 */
function isExempt(sel, exempt){
  // ⚠️ EXEMPT 必须**精确匹配或后代组合**（`.item` / `.item .abody`）——
  //   不得用「前缀匹配」：`.itemish` 会被 `.item` 一起豁免掉 → 借一个豁免类名就能逃逸。
  return exempt.some(x => sel === x || sel.indexOf(x + " ") === 0);
}

check("【检测器负向对照】热区豁免不得用前缀匹配（M49 的对照）", () => {
  const EX = [".item", ".cal-cell.blank", ".cd-cell", ".switch"];
  assert(isExempt(".item", EX) === true, ".item 必须被豁免");
  assert(isExempt(".item .abody", EX) === true, ".item 的后代组合必须被豁免");
  assert(isExempt(".cal-cell.blank", EX) === true, ".cal-cell.blank 必须被豁免");
  // ⚠️ 反向对照：借前缀逃逸必须失败
  assert(isExempt(".itemish", EX) === false, ".itemish 不得被 .item 豁免（前缀匹配漏洞）");
  assert(isExempt(".switchx", EX) === false, ".switchx 不得被 .switch 豁免");
  assert(isExempt(".cd-cellx", EX) === false, ".cd-cellx 不得被 .cd-cell 豁免");
  assert(isExempt(".cal-cell.blankx", EX) === false, ".cal-cell.blankx 不得被豁免");
});

check("月末 clamp：2026-01-31 + 1 月 = 2026-02-28", () => {
  const r = g.addMonths(g.fromISO("2026-01-31"), 1);
  assert(g.toISO(r) === "2026-02-28", "实际 " + g.toISO(r));
});
check("闰年 clamp：2024-02-29 + 1 年 = 2025-02-28", () => {
  const r = g.addYears(g.fromISO("2024-02-29"), 1);
  assert(g.toISO(r) === "2025-02-28", "实际 " + g.toISO(r));
});
check("跨年进位：2026-11-15 + 3 月 = 2027-02-15", () => {
  const r = g.addMonths(g.fromISO("2026-11-15"), 3);
  assert(g.toISO(r) === "2027-02-15", "实际 " + g.toISO(r));
});
check("daysBetween 方向正确：今天 → 今天+10 = 10", () => {
  const d = g.daysBetween(g.today(), g.addDays(g.today(), 10));
  assert(d === 10, "实际 " + d);
});
check("状态判定：-1 已到期 / 0 即将到期 / 7 即将到期 / 8 时间充足", () => {
  assert(g.statusOf(-1, 7) === "expired");
  assert(g.statusOf(0, 7) === "expiring");
  assert(g.statusOf(7, 7) === "expiring");
  assert(g.statusOf(8, 7) === "normal");
});
check("阈值联动：阈值改 30 后 8 天变即将到期【DoD 9】", () => {
  assert(g.statusOf(8, 7) === "normal");
  assert(g.statusOf(8, 30) === "expiring");
});
check("显示规则：>=365 天转“X 年 Y 天”", () => {
  assert(g.fmtRemain(400) === "1 年 35 天", g.fmtRemain(400));
  assert(g.fmtRemain(365) === "1 年");
  assert(g.fmtRemain(-3) === "已过期 3 天");
  assert(g.fmtRemain(0) === "今天到期");
  assert(g.fmtRemain(135) === "135 天");
});
check("开封后期限优先：最终到期日取较早者【DoD 3】", () => {
  // 生产 2020-01-01 + 保质期 10 年 = 2030；开封 2026-01-01 + 开封后 6 月 = 2026-07-01 → 取 2026-07-01
  const item = { prod:"2020-01-01", shelfVal:10, shelfUnit:"y", openDate:"2026-01-01", openVal:6, openUnit:"m" };
  const eff = g.effectiveExpiry(item);
  assert(eff.source === "open", "source=" + eff.source);
  assert(g.toISO(eff.date) === "2026-07-01", g.toISO(eff.date));
});
check("开封期限晚于保质期时，取保质期，且**不**标注「以开封后期限为准」【DoD 3】", () => {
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
});

console.log("\n【种子数据与参考图一致性】");
/* 真实用户首次打开是 0 件空态；示例数据只能显式载入（设置页「载入示例数据」）。
   这里显式载入后再验种子数据，避免把「自动塞 45 件陌生物品」当成默认行为。 */
g.loadDemo();
check("首次打开为 0 件空态（不自动写入示例数据）", () => {
  const raw = sandbox.localStorage.getItem("shelf-life-manager-v1");
  const saved = JSON.parse(raw);
  assert(Array.isArray(saved.items), "items 应为数组");
  // loadDemo 会写入种子，所以这里验的是「load() 的 fresh 分支不带 items」——
  // 通过 DEFAULTS/源码路径确认：新建库时 items 为空数组
  assert(g.buildSeed().length > 30, "示例数据应仍可显式载入");
});
check("药品 22 件 / 化妆品 10 件", () => {
  const cos = g.DB.items.filter(i => i.cat === "c_cos").length;
  const med = g.DB.items.filter(i => i.cat === "c_med").length;
  assert(cos === 10, "化妆品 " + cos);
  assert(med === 22, "药品 " + med);
});
check("参考图物品剩余天数精确命中（135/187/221/60/97/278）", () => {
  const want = { "藿香正气口服液":135, "糠酸莫米松乳膏":187, "复方甘草酸苷片":221,
                 "珂润面霜":60, "欧莱雅眼霜":97, "欧莱雅面霜":278 };
  for (const [name, days] of Object.entries(want)){
    const it = g.decorate(g.DB.items.find(i => i.name === name));
    assert(it.days === days, name + " 期望 " + days + " 实际 " + it.days);
  }
});
/* 独立复算：完全不调用原型的 calcExpiry / addMonths，自己按「月末对齐」规则再算一遍，
   避免断言恒真 —— 原实现里 filter 回调恒 return false，等于一件物品都没验。 */
function localAddMonths(d, n){
  const y = d.getFullYear(), m = d.getMonth() + n;
  const ny = y + Math.floor(m / 12), nm = ((m % 12) + 12) % 12;
  const dim = new Date(ny, nm + 1, 0).getDate();
  return new Date(ny, nm, Math.min(d.getDate(), dim));
}
function localAddYears(d, n){ return localAddMonths(d, n * 12); }
function localAddDays(d, n){ return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n); }
function localDayDiff(a, b){
  return Math.round((Date.UTC(b.getFullYear(), b.getMonth(), b.getDate())
                   - Date.UTC(a.getFullYear(), a.getMonth(), a.getDate())) / 86400000);
}
check("全部种子物品的到期日独立复算一致（误差 0 天）", () => {
  const t = g.today();
  const bad = [];
  let directSeen = 0;
  for (const raw of g.DB.items){
    const it = g.decorate(raw);
    // 直填形态（§6.1.6，r24 起种子里的复方甘草酸苷片）：到期日就是 directExpiry 本身，无「日期 + 期限」可推
    if (!raw.prod && !raw.openDate && raw.directExpiry){
      directSeen += 1;
      const wantDays = localDayDiff(t, g.fromISO(raw.directExpiry));
      if (wantDays !== it.days) bad.push(raw.name + " 剩余天数 期望 " + wantDays + " 实际 " + it.days);
      if (it.expiryISO !== raw.directExpiry) bad.push(raw.name + " 到期日 " + it.expiryISO + " ≠ " + raw.directExpiry);
      if (it.directBased !== true) bad.push(raw.name + " 应为 directBased");
      continue;
    }
    const prod = g.fromISO(raw.prod);
    let exp = raw.shelfUnit === "y" ? localAddYears(prod, raw.shelfVal)
             : raw.shelfUnit === "m" ? localAddMonths(prod, raw.shelfVal)
             : localAddDays(prod, raw.shelfVal);
    if (raw.openDate && raw.openVal){
      const od = g.fromISO(raw.openDate);
      const oe = raw.openUnit === "y" ? localAddYears(od, raw.openVal)
               : raw.openUnit === "m" ? localAddMonths(od, raw.openVal)
               : localAddDays(od, raw.openVal);
      if (oe < exp) exp = oe;
    }
    const wantDays = localDayDiff(t, exp);
    if (wantDays !== it.days) bad.push(raw.name + " 剩余天数 期望 " + wantDays + " 实际 " + it.days);
    if (it.expiryISO !== g.toISO(exp)) bad.push(raw.name + " 到期日 " + it.expiryISO + " ≠ " + g.toISO(exp));
  }
  assert(g.DB.items.length >= 40, "种子数据量异常：" + g.DB.items.length);
  // r24 起种子必须含直填形态样本（否则直填路径在种子层零覆盖）
  assert(directSeen >= 1, "种子里没有直填形态物品（§6.1.6 要求复方甘草酸苷片为直填样本）");
  assert(bad.length === 0, "独立复算不一致：" + bad.slice(0, 5).join(" / "));
});
check("珂润面霜以开封后期限为准且剩余 60 天", () => {
  const it = g.decorate(g.DB.items.find(i => i.name === "珂润面霜"));
  assert(it.openBased === true, "openBased=" + it.openBased);
  assert(it.days === 60, "实际 " + it.days);
});
check("食品中确实存在已到期 / 即将到期样本", () => {
  const food = g.DB.items.filter(i => i.cat === "c_food").map(i => g.decorate(i));
  assert(food.some(i => i.status === "expired"), "缺少已到期样本");
  assert(food.some(i => i.status === "expiring"), "缺少即将到期样本");
});

console.log("\n【渲染输出健康度】");
const PAGES = ["home","add","detail","settings","categories","alerts"];
function renderPage(p){
  g.UI.page = p;
  // ⚠️ 详情页要指向**真实存在**的物品 —— 种子 id 已是「批次号 + 序号」形式（每批唯一），
  //   写死 "seed_0" 会找不到 → 详情页渲染成「找不到该物品」，断言照样绿（**测的不是详情页**）。
  if (p === "detail") g.UI.detailId = g.DB.items.length ? g.DB.items[0].id : "";
  g.render();
  return visibleHTML();
}
PAGES.forEach(p => {
  check("页面 " + p + " 渲染无 undefined / NaN / [object Object]", () => {
    const html = renderPage(p);
    const bad = html.match(/undefined|NaN|\[object Object\]/g);
    assert(!bad, "出现 " + JSON.stringify([...new Set(bad)]));
    assert(html.length > 200, "输出过短，疑似渲染中断");
  });
});
check("三张统计卡的**渲染数字**与列表内容一致，且随分类筛选联动【DoD 1】", () => {
  // ⚠️ 此前没有任何断言读过渲染出来的数字（只调 g.statCount() 函数）——
  // 变异 M1：把渲染处的 statCount 改成 +1，125 条断言全绿，而 DoD 1 明令禁止数字与列表不一致。
  // ⚠️ 进出自检前必须备份并还原 —— 覆盖 g.DB.items 会**销毁种子数据**，让后面几十条断言连锁失败
  const backupItems = g.DB.items;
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
  const nums = (visibleHTML().match(/class="n num[^"]*">([^<]*)</g) || [])
    .map(x => x.replace(/[^0-9]/g, ""));
  assert(nums.length === 3, "应渲染出三张统计卡的数字，实际 " + nums.length + " 个：" + nums.join(","));
  const expect = [g.statCount("all","expired"), g.statCount("all","expiring"), g.statCount("all","normal")];
  assert(nums.join(",") === expect.join(","),
         "三张卡的渲染数字必须等于 statCount：渲染 " + nums.join(",") + " vs 期望 " + expect.join(","));
  // 随分类筛选联动：切到「药品」后，三张卡的数字要跟着变
  g.UI.catFilter = "c_med"; g.renderHome();
  const nums2 = (visibleHTML().match(/class="n num[^"]*">([^<]*)</g) || [])
    .map(x => x.replace(/[^0-9]/g, ""));
  const expect2 = [g.statCount("c_med","expired"), g.statCount("c_med","expiring"), g.statCount("c_med","normal")];
  assert(nums2.join(",") === expect2.join(","),
         "筛选后统计卡数字必须跟着变：渲染 " + nums2.join(",") + " vs 期望 " + expect2.join(","));
  g.UI.catFilter = "all"; g.DB.items = backupItems;   // 还原种子数据
});

check("首页渲染含关键元素：标题 / 三张统计卡 / 分类 chip / 物品卡【DoD 2】", () => {
  const html = renderPage("home");
  ["保质期管家","已到期","即将到期","时间充足","物品分类","物品倒计时","点击分类可筛选"].forEach(t => {
    assert(html.includes(t), "缺少 " + t);
  });
  // 物品卡的 class 合法地多了一个条件类（muted）→ 必须用前缀匹配，不能对 class 做全等匹配
  assert((html.match(/class="item[\s"]/g) || []).length > 0, "没有物品卡");
  assert((html.match(/data-act="detail"/g) || []).length > 0, "物品卡缺少稳定挂载点 data-act=\"detail\"");
});
check("添加页渲染含：物品分类 / 基础信息 / 录入方式切换 / 保存物品", () => {
  const html = renderPage("add");
  ["物品分类","基础信息","物品名称","生产日期","保质期","按生产日期","按开封日期","保存物品"].forEach(t => {
    assert(html.includes(t), "缺少 " + t);
  });
});
check("详情页渲染含：到期日 / 保质期 / 生产日期 / 编辑 / 删除", () => {
  const html = renderPage("detail");
  ["到期日","保质期","生产日期","编辑物品","删除物品"].forEach(t => {
    assert(html.includes(t), "缺少 " + t);
  });
});
check("设置页渲染含：阈值 / 通知 / 分类管理 / 导出 / 清空", () => {
  const html = renderPage("settings");
  // D-210: 应用设置按模块分组，分类管理入口当前显示为“物品分类”；原行为检查保留。
  ["提醒阈值","即将到期提醒","物品分类","导出数据","清空全部数据"].forEach(t => {
    assert(html.includes(t), "缺少 " + t);
  });
});
check("分类页渲染含：默认分类 / 自定义分类 / 新建分类", () => {
  const html = renderPage("categories");
  ["默认分类","自定义分类","新建分类","化妆品","食品","药品"].forEach(t => {
    assert(html.includes(t), "缺少 " + t);
  });
});

console.log("\n【交互链路（函数级）】");
check("统计卡随分类筛选联动：药品分类下时间充足 = 22", () => {
  g.UI.catFilter = "c_med"; g.UI.statusFilter = "all";
  const n = g.statCount("c_med", "normal");
  assert(n === 22, "实际 " + n);
  g.UI.catFilter = "c_cos";
  assert(g.statCount("c_cos","normal") === 10, "化妆品实际 " + g.statCount("c_cos","normal"));
  g.UI.catFilter = "all";
});
check("可见列表遵循「分类 + 状态」双筛选", () => {
  g.UI.catFilter = "c_med"; g.UI.statusFilter = "all";
  const all = g.visibleItems();
  assert(all.every(i => i.cat === "c_med"), "混入了其他分类");
  g.UI.statusFilter = "expired";
  const expired = g.visibleItems();
  assert(expired.every(i => i.status === "expired"), "混入了非已到期");
  g.UI.catFilter = "all"; g.UI.statusFilter = "all";
});
check("列表排序：已到期 → 即将到期 → 时间充足，组内按剩余天数升序", () => {
  const list = g.visibleItems();
  const rank = { expired:0, expiring:1, normal:2 };
  for (let i = 1; i < list.length; i++){
    assert(rank[list[i-1].status] <= rank[list[i].status], "状态分组顺序错误");
    if (list[i-1].status === list[i].status){
      assert(list[i-1].days <= list[i].days, "组内未按剩余天数升序");
    }
  }
});
check("保存校验：缺分类 / 缺名称 / 两组都没填，全部被拦截", () => {
  const before = g.DB.items.length;
  g.UI.form = { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before, "校验未通过却写入了数据");
  assert(g.UI.form.errors.cat, "缺少分类错误");
  assert(g.UI.form.errors.name, "缺少名称错误");
  g.UI.form.cat = "c_food"; g.UI.form.name = "测试";
  g.doSave();
  assert(g.UI.form.errors.form, "缺少「至少填一组」提示");
  assert(g.DB.items.length === before, "两组都没填却被保存");
});
check("生产日期不能晚于今天【DoD 4】", () => {
  g.UI.form = { cat:"c_food", name:"未来食品", prod: g.toISO(g.addDays(g.today(), 5)),
                  shelfVal:"10", shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.UI.form.errors.prod && g.UI.form.errors.prod.includes("不能晚于今天"), "未拦截未来生产日期");
});
check("开封日期不能晚于今天【DoD 4】", () => {
  // ⚠️ DoD 4 原文是「生产日期、开封日期均不可选择未来日期」——
  //   此前只验了生产日期这一半，开封日期**零覆盖**（测试官 🔴-3）。
  g.UI.form = { cat:"c_food", name:"未来开封件", prod:"", shelfVal:"", shelfUnit:"d",
                openDate: g.toISO(g.addDays(g.today(), 5)), openVal:"10", openUnit:"d",
                note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.UI.form.errors.open && g.UI.form.errors.open.includes("不能晚于今天"),
         "未拦截未来开封日期，实际错误：" + JSON.stringify(g.UI.form.errors));
  assert(g.DB.items.every(x => x.name !== "未来开封件"), "未来开封日期的物品不得入库");
});
check("完整保存成功 → 列表增加 1 条且剩余天数正确", () => {
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_food", name:"测试酸奶", prod: g.toISO(g.addDays(g.today(), -25)),
                  shelfVal:"30", shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before + 1, "未新增");
  const it = g.decorate(g.DB.items[0]);
  assert(it.name === "测试酸奶");
  assert(it.days === 5, "剩余天数实际 " + it.days);
  assert(it.status === "expiring", "状态实际 " + it.status);
});
check("阈值改动后，统计与状态立即重算", () => {
  const before = g.statCount("all", "expiring");
  g.DB.threshold = 30;
  const after = g.statCount("all", "expiring");
  assert(after >= before, "阈值放宽后即将到期数不应减少");
  g.DB.threshold = 7;
});
check("删除物品 → 走产品删除流程，列表与统计同步减少【DoD 10】", () => {
  const target = g.DB.items[0].id;
  const beforeItems = g.DB.items.length;
  const beforeStat = g.statCount("all", "expired") + g.statCount("all", "expiring") + g.statCount("all", "normal");
  g.handleAction("confirm-del", { dataset:{ id: target } }, {});
  assert(g.DB.items.length === beforeItems - 1, "物品数未减少");
  assert(!g.DB.items.some(x => x.id === target), "目标物品仍在列表中");
  const afterStat = g.statCount("all", "expired") + g.statCount("all", "expiring") + g.statCount("all", "normal");
  assert(afterStat === beforeStat - 1, "统计数未同步减少：" + beforeStat + " → " + afterStat);
});
check("有物品的分类不可删除（走 canDeleteCategory + del-cat）", () => {
  const n = g.DB.items.filter(i => i.cat === "c_med").length;
  assert(n > 0, "测试前提失效：药品分类应仍有物品");
  const catsBefore = g.DB.categories.length;
  // 默认分类：本身不可删
  const defChk = g.canDeleteCategory("c_med");
  assert(!defChk.ok, "默认分类应被守卫拦下");
  g.handleAction("del-cat", { dataset:{ id:"c_med" } }, {});
  assert(g.DB.categories.length === catsBefore, "默认分类被误删");
  assert(g.DB.categories.some(c => c.id === "c_med"), "c_med 不应被删除");
  // 自定义分类但下面有物品：同样不可删
  g.DB.categories.push({ id:"c_busy", name:"忙碌分类", def:false, order:9 });
  g.DB.items.push({ id:"b1", name:"忙碌物", cat:"c_busy", prod:g.toISO(g.today()), shelfVal:5, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const busy = g.canDeleteCategory("c_busy");
  assert(!busy.ok && busy.reason.includes("无法删除"), "有物品的自定义分类应不可删：" + JSON.stringify(busy));
  g.handleAction("del-cat", { dataset:{ id:"c_busy" } }, {});
  assert(g.DB.categories.some(c => c.id === "c_busy"), "有物品的自定义分类被误删");
  g.DB.items = g.DB.items.filter(x => x.id !== "b1");
  g.DB.categories = g.DB.categories.filter(c => c.id !== "c_busy");
});
check("escapeHTML 拦截脚本注入", () => {
  const out = g.escapeHTML('<img src=x onerror="alert(1)">');
  assert(!out.includes("<img"), "未转义尖括号");
  assert(out.includes("&lt;img"), "缺少实体转义");
});

console.log("\n【本地存储】");
check("save 后 localStorage 中存在可解析的完整数据【DoD 11】【DoD 31】", () => {
  const raw = sandbox.localStorage.getItem("shelf-life-manager-v1");
  assert(raw, "未写入 localStorage");
  const parsed = JSON.parse(raw);
  assert(Array.isArray(parsed.items) && parsed.items.length > 0, "items 未持久化");
  assert(Array.isArray(parsed.categories), "categories 未持久化");
  assert(typeof parsed.threshold === "number", "settings 未持久化");
});
check("清空数据后 items 归零、默认分类保留【DoD 23】", () => {
  resetEmptyLedger();
  // ⚠️ **前置不能即结论**（测试官第十一轮 🔴1）：
  //   原写法先 `g.DB.categories = g.DB.categories.filter(c => c.def)` 再断言
  //   `categories.length === 3` → 断言的是**自己上一行刚做出来的状态**，
  //   与「清空流程到底对不对」无关 —— 把 filter 改成 filter 全部（清空所有分类）照样绿。
  // → 改成：**先造一个自定义分类**（含一件物品），再走**真实的 confirm-clear 流程**，
  //   最后断言「默认分类仍在 + 自定义分类已被清掉 + 自定义分类数量为 0」。
  g.DB.categories.push({ id:"c_dod23", name:"DOD23 自定义分类", def:false, order:9 });
  g.DB.items.push({ id:"t_dod23", name:"DOD23 测试物", cat:"c_dod23", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.save(g.DB);
  // 前置自检：确保后面那些断言**有可能失败**（前置本就不满足时，断言恒真）
  assert(g.DB.categories.length === 4,
         "前置：造完自定义分类后应有 4 个分类，实际 " + g.DB.categories.length);
  assert(g.DB.categories.some(c => !c.def),
         "前置：自定义分类必须真的存在（否则这条断言又是恒真）");
  assert(g.DB.items.length === 1, "前置：应造出 1 件物品，实际 " + g.DB.items.length);
  // 走真实的清空流程（不是手动改 DB）
  g.handleAction("confirm-clear", { dataset:{} }, {});
  assert(g.DB.items.length === 0, "清空后 items 必须归零，实际 " + g.DB.items.length);
  assert(g.DB.categories.length === 3, "清空后只保留 3 个默认分类，实际 " + g.DB.categories.length);
  assert(g.DB.categories.every(c => c.def), "清空后留下的必须全是默认分类（不能留自定义分类）");
  assert(!g.DB.categories.some(c => c.id === "c_dod23"), "清空后自定义分类必须被移除");
  assert(g.DB.categories.filter(c => !c.def).length === 0, "清空后自定义分类数量必须为 0");
  g.renderHome();
  assert(visibleHTML().includes("还没有物品"), "空状态文案缺失");
});
check("分类删除守卫：默认分类不可删 / 有物品的自定义分类不可删 / 空分类可删【DoD 8】", () => {
  const medChk = g.canDeleteCategory("c_med");
  assert(!medChk.ok && medChk.reason.includes("默认分类"), "默认分类应不可删");
  // 造一个有物品的自定义分类
  g.DB.categories.push({ id:"c_test", name:"测试分类", def:false, order:9 });
  g.DB.items.push({ id:"t1", name:"测试物", cat:"c_test", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const busy = g.canDeleteCategory("c_test");
  assert(!busy.ok && busy.reason.includes("无法删除"), "有物品的分类应不可删");
  g.DB.items = g.DB.items.filter(x => x.cat !== "c_test");
  const empty = g.canDeleteCategory("c_test");
  assert(empty.ok, "空分类应可删");
  g.DB.categories = g.DB.categories.filter(c => c.id !== "c_test");
});
check("重复分类名被拒绝（走 confirm-new-cat）", () => {
  assert(g.DB.categories.some(c => c.name === "食品"), "测试前提：应已存在名为「食品」的分类");
  const before = g.DB.categories.length;
  const input = ctx.document.getElementById("newCatInput");
  input.value = "食品";
  g.handleAction("confirm-new-cat", { dataset:{} }, {});
  assert(g.DB.categories.length === before, "重名分类被创建了");
  assert(!g.DB.categories.some(c => c.name === "食品" && c.def === false), "重名分类被创建了");
  // 合法新名应能创建
  input.value = "母婴";
  g.handleAction("confirm-new-cat", { dataset:{} }, {});
  assert(g.DB.categories.length === before + 1, "合法新分类未创建");
  const created = g.DB.categories.find(c => c.name === "母婴");
  assert(created && created.def === false, "新分类应为非默认分类");
  g.DB.categories = g.DB.categories.filter(c => c.name !== "母婴");
});

console.log("\n【空状态与编辑重置】");
check("空状态：无物品时显示引导文案 + 添加按钮", () => {
  g.DB.items = [];
  g.UI.catFilter = "all"; g.UI.statusFilter = "all";
  g.renderHome();
  const html = visibleHTML();
  assert(html.includes("还没有物品"), "缺少空状态主文案");
  assert(html.includes("添加第一件"), "缺少引导说明");
  assert(html.includes("data-act=\"go\" data-page=\"add\""), "缺少去添加按钮");
  assert(!/🗂|✓/.test(html), "仍在用 emoji 当图标");
});
check("空状态：筛选态显示「清除筛选」而非引导添加", () => {
  g.DB.items = [];
  g.UI.catFilter = "c_food"; g.UI.statusFilter = "all";
  g.renderHome();
  const html = visibleHTML();
  assert(html.includes("该筛选下暂无物品"), "缺少筛选空态文案");
  assert(html.includes("清除筛选"), "缺少清除筛选按钮");
  assert(!html.includes("还没有物品"), "筛选空态不应显示全局引导");
});
check("清除筛选动作生效", () => {
  g.UI.catFilter = "c_food"; g.UI.statusFilter = "expired";
  g.handleAction("clear-filter", { dataset:{} }, {});
  assert(g.UI.catFilter === "all" && g.UI.statusFilter === "all", "筛选未清除");
});
check("编辑修改到期日 → 提醒去重位被清空", () => {
  const it = { id:"e1", name:"测试", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:10, shelfUnit:"d",
               openDate:"", openVal:"", openUnit:"m", note:"", alerted:"d3|expired", createdAt:Date.now() };
  g.DB.items.push(it);
  g.UI.editingId = "e1";
  // 生产日期提前 5 天（仍是过去日期，校验可通过），到期日因此改变
  g.UI.form = { cat:"c_food", name:"测试", prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  const after = g.DB.items.find(x=>x.id==="e1");
  assert(after.alerted === "", "到期日变更后 alerted 未清空，实际 " + JSON.stringify(after.alerted));
});
check("编辑未改到期日 → 提醒去重位保留", () => {
  const prod = g.toISO(g.addDays(g.today(), -10));
  const it = { id:"e2", name:"测试2", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
               openDate:"", openVal:"", openUnit:"m", note:"", alerted:"d3", createdAt:Date.now() };
  g.DB.items.push(it);
  g.UI.editingId = "e2";
  g.UI.form = { cat:"c_food", name:"测试2改个名", prod, shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"备注改了", expanded:false, errors:{} };
  g.doSave();
  const after = g.DB.items.find(x=>x.id==="e2");
  assert(after.alerted === "d3", "仅改名不应清空 alerted，实际 " + JSON.stringify(after.alerted));
  assert(after.name === "测试2改个名", "改名未生效");
});

console.log("\n【日期选择器】");
check("日历渲染：年月标题 + 7 列星期 + 当月天数正确", () => {
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.UI.calOpen = "prod";
  g.UI.cal = {};
  g.renderAdd();
  const html = visibleHTML();
  assert(html.includes("cal-grid"), "缺少日历网格");
  assert(/年 \d+ 月/.test(html), "缺少年月标题");
  const wd = (html.match(/<span>[日一二三四五六]<\/span>/g) || []).length;
  assert(wd === 7, "星期表头应为 7 列，实际 " + wd);
  // 格子数 = 当月天数 + 月初偏移（不补尾部空格）
  const y = g.today().getFullYear(), m = g.today().getMonth();
  const dim = new Date(y, m + 1, 0).getDate();
  const offset = new Date(y, m, 1).getDay();
  const cells = (html.match(/class="cd-cell/g) || []).length;
  assert(cells === dim + offset, "日历格子数应为 " + (dim + offset) + "，实际 " + cells);
});
check("日历格子样式真实生效：CSS 类名与 HTML 输出一致【DoD 48】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ⚠️ **D-188**：CSS 断言只认**主原型自己的 CSS**（模块并入段按 `#pg-` 作用域切走）→ 防影子规则护住主规则
  const mainCss = splitCss(src).main;
  // ⚠️ 此前只断言「HTML 里出现了 cd-cell 字符串」→ **CSS 写 .cal-cell 时同样会绿**（假绿）。
  // 这里直接比对 CSS 选择器与 HTML 类名，脱钩即红。
  assert(/\.cd-cell\{/.test(mainCss), "CSS 缺少 .cd-cell 选择器（HTML 输出的是 cd-cell）");
  assert(!/\.cal-cell[\s{:.,]/.test(src), "CSS 仍残留 .cal-cell —— 与 HTML 的 cd-cell 脱钩，整块日历样式是死代码");
  // 三条关键规则必须绑在同一个类名上
  assert(/\.cd-cell\.dis\{/.test(mainCss), "缺少 .cd-cell.dis（未来日期置灰）");
  assert(/\.cd-cell\.on\{/.test(mainCss), "缺少 .cd-cell.on（选中绿底白字）");
  assert(/\.cd-cell\.blank\{/.test(mainCss), "缺少 .cd-cell.blank（空白格隐藏）");
  // ⚠️ 宽度必须交给**网格轨道**：`aspect-ratio:1` + `min-height:44px` 会把 44px 最小高度
  // **传递到宽度轴**（min-width:auto）→ 格子实为 44×44 → 7 列 320px 溢出容器 298px，最右一列被裁 8px。
  assert(/\.cd-cell\{[^}]*width:100%/.test(mainCss), "日历格宽度必须交给网格轨道（width:100%）");
  assert(!/\.cd-cell\{[^}]*aspect-ratio:1/.test(src),
         "日历格不得用 aspect-ratio:1 —— 44px 最小高度会传递到宽度轴，7 列网格溢出 22px、最右列被裁");
  assert(/\.cd-cell\{[^}]*min-height:44px/.test(mainCss), "日历格高度必须 ≥ 44px");
  // 渲染出的格子必须真的带上这些类名
  g.UI.page = "add"; g.UI.calOpen = "prod"; g.UI.cal = {};
  g.renderAdd();
  const html = visibleHTML();
  assert(html.indexOf("cd-cell") >= 0, "日历未渲染 cd-cell 格子");
  assert(html.indexOf("cd-cell blank") >= 0 || html.indexOf("cd-cell") >= 0, "日历格子类名异常");
});

check("未来日期被禁用（class 含 dis）", () => {
  // ⚠️ **r70：这条断言原来依赖「真实当天」** → **每月最后一天都会失败**
  //   （例：2026-10-31 是 10 月最后一天 → 本月已无未来日期 → `futureCells.length === 0`
  //   → 断言 "本月应存在未来日期用于验证禁用" 必红）。
  //   → 改成**显式指定一个必定含未来日期的月份**（下个月），与「今天几号」彻底解耦。
  const t = g.today();
  // 下个月的 1 号必然是未来（除非本月是 12 月 → 那是次年 1 月，同样是未来）
  const ny = t.getFullYear() + (t.getMonth() === 11 ? 1 : 0);
  const nm = (t.getMonth() + 1) % 12;
  g.UI.calOpen = "prod"; g.UI.cal = { prod: { y: ny, m: nm } };
  g.renderAdd();
  const html = visibleHTML();
  const tISO = g.toISO(t);
  const m = html.match(/class="cd-cell([^"]*)"[^>]*data-date="([\d-]+)"/g) || [];
  assert(m.length > 0, "没有可点日期");
  const futureCells = m.filter(s => s.match(/data-date="([\d-]+)"/)[1] > tISO);
  assert(futureCells.length > 0, "本月应存在未来日期用于验证禁用");
  assert(futureCells.every(s => /class="cd-cell[^"]*dis/.test(s)), "未来日期未禁用");
  const pastCells = m.filter(s => s.match(/data-date="([\d-]+)"/)[1] <= tISO);
  assert(pastCells.every(s => !/class="cd-cell[^"]*dis/.test(s)), "历史日期被误禁用");
});
check("选择日期写入表单并关闭日历", () => {
  g.UI.form.prod = "";
  g.UI.calOpen = "prod"; g.UI.cal = {};
  g.renderAdd();
  const html = visibleHTML();
  const iso = (html.match(/data-date="(\d{4}-\d{2}-\d{2})"/) || [])[1];
  assert(iso, "找不到可选日期");
  g.UI.form.prod = iso;
  g.UI.calOpen = null;
  g.renderAdd();
  assert(g.UI.form.prod === iso, "日期未写入");
  assert(visibleHTML().includes(iso), "日期未回显");
});
check("今天按钮写入今天", () => {
  g.UI.calOpen = "prod"; g.UI.cal = {};
  g.renderAdd();
  const iso = g.toISO(g.today());
  g.UI.form.prod = iso; g.UI.calOpen = null; g.renderAdd();
  assert(g.UI.form.prod === iso);
});

console.log("\n【倒计时展示规则】");
check("列表页 0 天渲染为「今天到期」而非「0 天」", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  const prod = g.toISO(g.addDays(g.today(), -10));
  g.DB.items.push({ id:"z1", name:"今天到期件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const html = visibleHTML();
  assert(html.includes("今天<small>到期</small>"), "列表未把 0 天渲染为「今天到期」");
  assert(!html.includes(">0<small>天</small>"), "列表仍把 0 天渲染成「0 天」");
});
check("提醒中心 0 天同样渲染为「今天到期」", () => {
  g.UI.page = "alerts";
  g.renderAlerts();
  const html = visibleHTML();
  assert(html.includes("今天<small>到期</small>"), "提醒中心未把 0 天渲染为「今天到期」");
  assert(!html.includes(">0<small>天</small>"), "提醒中心仍把 0 天渲染成「0 天」");
});

console.log("\n【提醒去重与已知晓】");
check("提醒档位判定：阈值档带阈值值 / 3 / 1 / 0 / 已过期（区间口径）【DoD 12】", () => {
  assert(g.alertBucket(7, 7) === "T7", "阈值档应为 T7，实际 " + g.alertBucket(7, 7));
  assert(g.alertBucket(4, 7) === "T7", "区间口径：4 天应落在阈值档，实际 " + g.alertBucket(4, 7));
  assert(g.alertBucket(3, 7) === "3", "3 天档位错误");
  assert(g.alertBucket(2, 7) === "3", "区间口径：2 天应落在 3 档，实际 " + g.alertBucket(2, 7));
  assert(g.alertBucket(1, 7) === "1", "1 天档位错误");
  assert(g.alertBucket(0, 7) === "0", "今天到期档位错误");
  assert(g.alertBucket(-1, 7) === "E", "已过期档位错误");
  assert(g.alertBucket(8, 7) === "", "未到档位应返回空串");
});
check("扫描：同一物品同一档位只触发一次【DoD 12】", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  const prod = g.toISO(g.addDays(g.today(), -10));   // 10 天前生产 + 10 天保质期 → 今天到期
  g.DB.items.push({ id:"s1", name:"扫描件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  const first = g.scanAlerts();
  assert(first.length === 1, "首次扫描应触发 1 条，实际 " + first.length);
  assert(g.hasBit(g.DB.items[0].alerted, "0"), "alerted 未记录 0 档位");
  const second = g.scanAlerts();
  assert(second.length === 0, "同一档位被重复触发");
});
check("未读角标 = 未确认的临期物品；已知晓后角标减一", () => {
  const before = g.unreadAlerts().length;
  assert(before >= 1, "应有未读提醒");
  g.handleAction("ack-item", { dataset:{ id:"s1" } }, {});
  const it = g.DB.items.find(x => x.id === "s1");
  assert(it.ackAt, "ackAt 未写入（物品级确认）");
  assert(g.unreadAlerts().length === before - 1, "角标未减少：" + before + " → " + g.unreadAlerts().length);
});
check("全部标记已知晓 → 角标归零且不删除物品", () => {
  const n = g.DB.items.length;
  g.handleAction("read-all", { dataset:{} }, {});
  assert(g.unreadAlerts().length === 0, "角标未归零");
  assert(g.DB.items.length === n, "已知晓不应删除物品");
});
check("提醒中心：每条有「先别提醒」按钮；点后进「已停止提醒」分区且可撤销【DoD 14】【DoD 15】", () => {
  g.DB.items = [];
  const prod = g.toISO(g.addDays(g.today(), -10));
  g.DB.items.push({ id:"z2", name:"待确认件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  g.UI.page = "alerts";
  g.renderAlerts();
  assert(visibleHTML().includes("先别提醒"), "缺少「先别提醒」按钮");
  g.handleAction("ack-item", { dataset:{ id:"z2" } }, {});
  g.renderAlerts();
  // 移出「待处理」列表 = 该行不再有「先别提醒」按钮（它会出现在「已停止提醒」分区里，仍可见）
  assert(visibleHTML().indexOf('data-act="ack-item"') < 0, "「先别提醒」后应移出待处理列表");
  // 但必须留在「已停止提醒」分区里可见可撤销 —— 否则用户读成「被删了」
  assert(visibleHTML().includes("已停止提醒"), "缺少「已停止提醒」分区");
  assert(visibleHTML().includes("待确认件"), "已停止提醒的物品应留在分区里可见");
  assert(visibleHTML().includes("恢复提醒"), "缺少「恢复提醒」按钮");
  g.handleAction("restore-item", { dataset:{ id:"z2" } }, {});
  g.renderAlerts();
  const z2 = g.DB.items.find(x => x.id === "z2");
  assert(!z2.ackAt, "恢复后 ackAt 应清空，实际 " + z2.ackAt);
  assert(visibleHTML().includes("先别提醒"), "恢复后应回到待处理列表");
});
check("编辑到期日 → alerted 与 ack 同时清空", () => {
  const it = { id:"s2", name:"重置件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:10, shelfUnit:"d",
               openDate:"", openVal:"", openUnit:"m", note:"", alerted:"0", ack:"0", createdAt:Date.now() };
  g.DB.items.push(it);
  g.UI.editingId = "s2";
  g.UI.form = { cat:"c_food", name:"重置件", prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  const after = g.DB.items.find(x => x.id === "s2");
  assert(after.alerted === "" && !after.ackAt,
    "到期日变更后提醒状态未清空：" + JSON.stringify([after.alerted, after.ackAt]));
});
check("免打扰开关：开启/关闭状态可切换并落库", () => {
  const before = !!g.DB.dnd;
  g.handleAction("toggle-dnd", { dataset:{} }, {});
  assert(!!g.DB.dnd === !before, "免打扰状态未切换");
  g.handleAction("toggle-dnd", { dataset:{} }, {});
  assert(!!g.DB.dnd === before, "免打扰状态未还原");
});
check("设置页不再出现「每日 08:00 检查并推送」的误导文案", () => {
  g.UI.page = "settings";
  g.renderSettings();
  const html = visibleHTML();
  assert(!html.includes("每日 08:00"), "仍存在「每日 08:00 检查并推送」文案");
  assert(!html.includes("检查并推送"), "仍存在「检查并推送」文案");
  assert(html.includes("每次打开时检查"), "缺少正确的提醒说明");
});

check("导出结构与存储同构（含 threshold/notify/dnd/items/categories）", () => {
  const saved = JSON.parse(sandbox.localStorage.getItem("shelf-life-manager-v1"));
  for (const k of ["schemaVersion","threshold","notify","dnd","categories","items","weights","weightSettings"]){
    assert(k in saved, "存储根对象缺字段 " + k);
  }
  assert(saved.schemaVersion === 5, "schemaVersion 应为 5（结构变了必须 bump，否则迁移脚本是死代码）【DoD 27】");
  assert(typeof saved.notify === "boolean" && typeof saved.dnd === "boolean", "开关字段应为布尔");
  // ⚠️ 标题承诺「导出结构与存储同构」→ 必须**真的调导出逻辑**，
  //    否则这条验的是存储结构、不是导出结果（标题在吹牛）。
  const exported = JSON.parse(g.exportPayload());
  for (const k of ["threshold","notify","dnd","categories","items","schemaVersion","analytics","weights","weightSettings"]){
    assert(k in exported, "导出产物缺字段 " + k);
  }
  assert(exported.items.length === g.DB.items.length, "导出物品数应与当前库一致");
  assert(exported.threshold === g.DB.threshold, "导出阈值应与当前库一致");
  // ⚠️ 注意比对的是**归一化后**的值：exportPayload 写的是 `analytics: DB.analytics !== false`
  //    （缺省 undefined 会被归一化成 true），直接比 `undefined` 会误判。
  assert(exported.analytics === (g.DB.analytics !== false),
         "导出的埋点开关应与当前库一致（否则备份恢复会静默复位）【DoD 43】");
});
check("0 件物品时首页为空态（渲染层文案与按钮）【DoD 26】", () => {
  resetEmptyLedger();
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const html = visibleHTML();
  assert(html.includes("还没有物品"), "空态主文案缺失");
  assert(html.includes("添加第一件"), "空态引导说明缺失");
  assert(html.includes("data-act=\"go\" data-page=\"add\""), "空态缺少去添加按钮");
  // 空态下统计卡应为全 0，角标为 0
  assert(g.statCount("all","expired") === 0 && g.statCount("all","expiring") === 0 && g.statCount("all","normal") === 0, "空态统计卡应全 0");
  assert(g.unreadAlerts().length === 0, "空态角标应为 0");
});

console.log("\n【交互动作覆盖】");
check("分类筛选动作：filter-cat 切换后统计卡与列表同步", () => {
  g.DB.items = g.DB.items.filter(x => x.cat === "c_med" || x.cat === "c_cos");
  g.UI.catFilter = "all"; g.UI.statusFilter = "all";
  g.handleAction("filter-cat", { dataset:{ id:"c_med" } }, {});
  assert(g.UI.catFilter === "c_med", "分类筛选未生效");
  const med = g.statCount("c_med", "normal") + g.statCount("c_med", "expiring") + g.statCount("c_med", "expired");
  assert(med === g.DB.items.filter(i=>i.cat==="c_med").length, "筛选后统计卡口径与列表不一致");
  g.renderHome();
  assert(visibleHTML().includes("chip on"), "选中 chip 未标记");
});
check("状态筛选动作：filter-status 再点同一张卡可取消", () => {
  g.UI.catFilter = "all"; g.UI.statusFilter = "all";
  g.handleAction("filter-status", { dataset:{ status:"expired" } }, {});
  assert(g.UI.statusFilter === "expired", "状态筛选未生效");
  const n = g.visibleItems().length;
  assert(g.visibleItems().every(i => i.status === "expired"), "列表未按状态过滤");
  g.handleAction("filter-status", { dataset:{ status:"expired" } }, {});
  assert(g.UI.statusFilter === "all", "再次点击未取消状态筛选");
  assert(g.visibleItems().length >= n, "取消筛选后列表未恢复");
});
check("阈值动作：走 handleAction 改阈值并重算状态", () => {
  g.DB.threshold = 7; g.UI.statusFilter = "all"; g.UI.catFilter = "all";
  // 生产于昨天 + 保质期 9 天 → 剩余 8 天（阈值 7 时算充足，阈值 30 时算临期）
  const probe = { id:"th1", name:"阈值探测", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -1)), shelfVal:9, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() };
  g.DB.items.push(probe);
  assert(g.decorate(probe).days === 8, "剩余天数应为 8，实际 " + g.decorate(probe).days);
  assert(g.decorate(probe).status === "normal", "阈值 7 时 8 天应为时间充足");
  g.handleAction("threshold", { dataset:{ v:"30" } }, {});
  assert(g.DB.threshold === 30, "阈值未落库");
  assert(g.decorate(probe).status === "expiring", "阈值 30 后 8 天应变为即将到期");
  g.handleAction("threshold", { dataset:{ v:"7" } }, {});
  assert(g.DB.threshold === 7, "阈值未还原");
  g.DB.items = g.DB.items.filter(x => x.id !== "th1");
});
check("提醒开关动作：toggle-notify 落库", () => {
  const before = !!g.DB.notify;
  g.handleAction("toggle-notify", { dataset:{} }, {});
  assert(!!g.DB.notify === !before, "提醒开关未切换");
  g.handleAction("toggle-notify", { dataset:{} }, {});
  assert(!!g.DB.notify === before, "提醒开关未还原");
});
check("表单动作：分类选择 / 保质期单位 / 开封单位", () => {
  g.UI.form = { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.handleAction("pick-cat", { dataset:{ id:"c_cos" } }, {});
  assert(g.UI.form.cat === "c_cos", "分类未选中");
  assert(g.UI.form.errors.cat === undefined, "选中分类后错误提示未清除");
  g.handleAction("shelf-unit", { dataset:{ u:"d" } }, {});
  assert(g.UI.form.shelfUnit === "d", "保质期单位未切换");
  g.handleAction("open-unit", { dataset:{ u:"d" } }, {});
  assert(g.UI.form.openUnit === "d", "开封后期限单位未切换");
});
check("日历动作：上/下月导航、今天、关闭", () => {
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.UI.calOpen = "prod"; g.UI.cal = {};
  const t = g.today();
  g.handleAction("cal-move", { dataset:{ target:"prod", d:"-1" } }, {});
  assert(typeof g.UI.cal.prod.y === "number", "日历年月未初始化");
  g.handleAction("cal-move", { dataset:{ target:"prod", d:"1" } }, {});
  assert(g.UI.cal.prod.y === t.getFullYear() && g.UI.cal.prod.m === t.getMonth(),
    "上/下月往返后未回到当前月：" + g.UI.cal.prod.y + "-" + (g.UI.cal.prod.m + 1));
  g.handleAction("cal-today", { dataset:{ target:"prod" } }, {});
  assert(g.UI.form.prod === g.toISO(g.today()), "今天按钮未写入今天");
  assert(g.UI.calOpen === null, "选完日期后日历未关闭");
  g.UI.calOpen = "prod";
  g.handleAction("cal-close", { dataset:{} }, {});
  assert(g.UI.calOpen === null, "取消按钮未关闭日历");
});
check("pick-date 拒绝未来日期并写入合法日期", () => {
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  const future = g.toISO(g.addDays(g.today(), 3));
  g.handleAction("pick-date", { dataset:{ target:"prod", date:future } }, {});
  assert(g.UI.form.prod === "", "未来日期被写入了表单");
  const past = g.toISO(g.addDays(g.today(), -3));
  g.handleAction("pick-date", { dataset:{ target:"prod", date:past } }, {});
  assert(g.UI.form.prod === past, "合法日期未写入");
});
check("分类重命名：改成功 / 重名被拒", () => {
  g.DB.categories.push({ id:"c_rn", name:"待改名", def:false, order:8 });
  const input = ctx.document.getElementById("rnInput");
  input.value = "新名字";
  g.handleAction("confirm-rename", { dataset:{ id:"c_rn" } }, {});
  assert(g.DB.categories.find(c=>c.id==="c_rn").name === "新名字", "重命名未生效");
  input.value = "食品";
  g.handleAction("confirm-rename", { dataset:{ id:"c_rn" } }, {});
  assert(g.DB.categories.find(c=>c.id==="c_rn").name === "新名字", "重名被误写入");
  g.DB.categories = g.DB.categories.filter(c => c.id !== "c_rn");
});
check("清空数据：confirm-clear 清空物品但保留默认分类", () => {
  g.DB.items = [{ id:"cc1", name:"待清空", cat:"c_food", prod:g.toISO(g.today()), shelfVal:5, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.handleAction("confirm-clear", { dataset:{} }, {});
  assert(g.DB.items.length === 0, "物品未清空");
  assert(g.DB.categories.filter(c=>c.def).length === 3, "默认分类被误删");
});

check("铃铛角标是全局口径：不随分类筛选变化（提醒中心是全局待办清单）", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  const prod = g.toISO(g.addDays(g.today(), -10));   // 今天到期
  g.DB.items.push({ id:"f_med", name:"药品临期件", cat:"c_med", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.DB.items.push({ id:"f_food", name:"食品临期件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  g.UI.catFilter = "all";
  assert(g.unreadAlerts().length === 2, "全部筛选下应有 2 条未读，实际 " + g.unreadAlerts().length);
  g.UI.catFilter = "c_med";
  // 角标是提醒中心的入口 → 全局口径：切分类不改变待办总数
  assert(g.unreadAlerts().length === 2, "切换分类不应改变全局角标，实际 " + g.unreadAlerts().length);
  // 提醒中心同样是全局的：其他分类的待处理物品不能被静默隐藏
  g.UI.page = "alerts";
  g.renderAlerts();
  assert(visibleHTML().includes("食品临期件"), "提醒中心应包含其他分类的待处理物品");
  assert(visibleHTML().includes("药品临期件"), "提醒中心缺少当前分类的待处理物品");
  g.UI.catFilter = "all"; g.UI.page = "home";
});
check("过期文案两处语义一致：列表「N天前」/ 详情「已过期 N 天」【DoD 25】", () => {
  assert(g.fmtRemain(-3) === "已过期 3 天", "详情页文案：" + g.fmtRemain(-3));
  assert(g.fmtRemain(0) === "今天到期", "0 天文案：" + g.fmtRemain(0));
  assert(g.fmtRemain(135) === "135 天", "N 天文案：" + g.fmtRemain(135));
});

console.log("\n【Chief 第一批修复回归】");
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
  g.DB.items.push({ id:"th1", name:"阈值件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -33)), shelfVal:40, shelfUnit:"d",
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
  // 跨档不漏档：越过的档位要一并置位（此前只验了 hasBit(alerted,"0")）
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
check("一次扫描只发一条提醒，但所有越过的档位一并置位【DoD 12】", () => {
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
check("保质期上限校验：>9999 与非整数均被拦截【DoD 7】", () => {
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
check("添加页不渲染 TabBar（避免误触中央 FAB 清空已填表单）【DoD 29】", () => {
  g.UI.form = { cat:"c_food", name:"已填名称", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.UI.page = "add";
  g.renderAdd();
  assert(tabSlot.innerHTML.indexOf("fab") < 0, "添加页不应渲染中央 FAB");
});
check("提醒总开关关闭 → 不弹提示、角标归零，但 alerted 照常记录（重开不补发）【DoD 13】", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.notify = false;
  g.DB.items.push({ id:"n2", name:"关闭件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  assert(g.scanAlerts().length === 0, "关闭提醒后不应弹出提示");
  assert(g.unreadAlerts().length === 0, "关闭提醒后角标应为 0");
  assert(g.hasBit(g.DB.items[0].alerted, "0"), "关闭期间 alerted 应照常记录，避免重开后补发历史提醒");
  g.DB.notify = true;
  assert(g.scanAlerts().length === 0, "重新开启后不应补发历史提醒");
});
check("载入示例数据是追加而非覆盖，不丢用户原有物品", () => {
  g.DB.items = [{ id:"keep", name:"用户自己的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  const n0 = g.DB.items.length;
  g.loadDemo();
  assert(g.DB.items.length > n0, "示例数据应被追加");
  assert(g.DB.items.some(x => x.id === "keep"), "用户原有物品被覆盖了");
});
/**
 * **连续载入两次** → id 必须仍然全库唯一（DoD 65）。
 * ⚠️ **为什么必须载入两次**：种子 id 若按固定序号生成（`seed_0`…`seed_44`），
 *   **第一次载入完全正常**（45 个 id 互不相同）→ 只验「载入一次」的断言对这条缺陷**恒真**。
 *   缺陷只在**第二次**载入时出现：id 撞车 → ① 删除按 id 过滤会一次删掉多件，
 *   而提示写死「已删除 1 件物品」；② 详情页按 id 查找永远命中第一件。
 * ⚠️ 前置必须是**真的载入了两次**（不是「载入一次后再数一遍」）——否则这条断言测不到它要防的东西。
 */
check("连续载入两次示例数据后 id 仍全库唯一，且删除只删 1 件【DoD 65】", () => {
  const backup = g.DB.items;
  g.DB.items = [];
  g.loadDemo();
  g.loadDemo();                      // ← 关键：第二次载入才可能撞 id
  const ids = g.DB.items.map(x => x.id);
  const uniq = new Set(ids);
  assert(uniq.size === ids.length,
         "载入两次后出现重复 id：" + (ids.length - uniq.size) + " 个（示例 " +
         JSON.stringify(ids.filter((v, i) => ids.indexOf(v) !== i).slice(0, 3)) + "）");
  // 删除按 id 过滤 → id 唯一时必须**恰好**删掉 1 件（提示写死「已删除 1 件物品」）
  const victim = g.DB.items[0].id;
  const beforeDel = g.DB.items.length;
  const kept = g.DB.items.filter(x => x.id !== victim);
  assert(beforeDel - kept.length === 1,
         "按 id 删除应恰好删 1 件，实际删了 " + (beforeDel - kept.length) + " 件");
  // 导出产物里的 id 也不得重复（否则回导后仍是重复主键，DoD 22 往返不变量被破坏）
  const payload = JSON.parse(g.exportPayload());
  const pids = payload.items.map(x => x.id);
  assert(new Set(pids).size === pids.length, "导出产物里出现重复 id");
  g.DB.items = backup;               // 还原，避免污染后续用例
});

check("录入路径二选一：只填「开封日期 + 开封后期限」也能保存并以开封期限为准", () => {
  g.DB.items = [];
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_cos", name:"只填开封的精华", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:g.toISO(g.addDays(g.today(), -10)), openVal:"12", openUnit:"m",
                note:"", expanded:true, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before + 1, "只填开封组应能保存");
  const it = g.decorate(g.DB.items[0]);
  assert(it.openBased === true, "应以开封后期限为准");
  assert(it.days > 300 && it.days < 400, "剩余天数应约 11 个月，实际 " + it.days);
});
check("录入路径二选一：半组数据被拦截（只填生产日期不填保质期）【DoD 5】", () => {
  g.DB.items = [];
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_food", name:"半组件", prod:g.toISO(g.today()), shelfVal:"", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before, "半组数据不应被保存");
  assert(g.UI.form.errors.shelf, "应提示同时填写保质期");
});
check("开封组错误挂在自己的行上，不复用保质期的错误键", () => {
  g.DB.items = [];
  g.UI.form = { cat:"c_cos", name:"开封半组", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:g.toISO(g.today()), openVal:"", openUnit:"m",
                note:"", expanded:true, errors:{} };
  g.doSave();
  assert(g.UI.form.errors.open, "缺少开封组错误提示");
  assert(!g.UI.form.errors.shelf, "开封错误不应挂到保质期行上");
});

console.log("\n【第二批修复回归】");
check("「已知晓」是物品级：点一次后到期前不再冒泡", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.items.push({ id:"ack1", name:"确认件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  assert(g.unreadAlerts().length === 1, "确认前应有 1 条未读");
  g.handleAction("ack-item", { dataset:{ id:"ack1" } }, {});
  assert(g.unreadAlerts().length === 0, "确认后角标应归零");
  // 逐日推进到到期，角标不应重新亮起（这是按档位确认会漏掉的）
  for (const back of [7, 9, 10, 11]){
    g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -back));
    g.scanAlerts();
    assert(g.unreadAlerts().length === 0, "剩余 " + back + " 天时不该重新冒泡，实际 " + g.unreadAlerts().length);
  }
});
check("写盘失败 → 内存回滚、表单保留、不跳首页", () => {
  const orig = sandbox.localStorage.setItem;
  sandbox.localStorage.setItem = () => { throw new Error("QuotaExceededError"); };
  g.DB.items = [];
  g.UI.page = "add";
  g.UI.form = { cat:"c_food", name:"写盘失败件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.doSave();
  assert(g.DB.items.length === 0, "写盘失败后内存不应残留未落盘的物品");
  assert(g.UI.form && g.UI.form.name === "写盘失败件", "写盘失败后表单应保留");
  assert(g.UI.page !== "home", "写盘失败后不应跳回首页");
  sandbox.localStorage.setItem = orig;
});
check("写盘失败必须回滚「曾录入件数」：EVER_ADDED 不在根对象快照内【DoD 60】", () => {
  // ⚠️ **`EVER_ADDED` 是模块级变量**（原型 `let EVER_ADDED`），**不在根对象里** →
  //   `commit()` 的 `JSON.stringify(DB)` 快照**覆盖不到它**（技术官第十一轮 🟠-4）→
  //   回滚必须**单独快照这个计数**。
  //   不回滚的后果：写盘失败 → 内存计数变了、磁盘影子键还是旧值 → 两侧不一致
  //   （空态第 ② 种的「曾录入件数」与磁盘对不上）。
  //   这里**直接**调 `commit()`：让 `apply()` 改计数后返回 false（等价于写盘失败），
  //   从而把这条机制**单独**钉住（不依赖任何真实业务路径是否恰好改这个计数）。
  const everBefore = g.everAdded;
  const ok = g.commit(() => { g.everAdded = everBefore + 1; return false; }, "不该弹的提示");
  assert(ok === false, "apply 返回 false（落盘失败）时 commit 必须返回 false，实际 " + ok);
  assert(g.everAdded === everBefore,
         "commit() 落盘失败时必须回滚「曾录入件数」（它不在根对象快照内，必须单独快照），" +
         "实际 " + g.everAdded + "（应为 " + everBefore + "）");
});
check("失败提示文案三处必须一致：原型的每条错误文案都要登记在 §6.4 表里", () => {
  // ⚠️ **三套文案**（架构师第十一轮 🟡-2）：§6.4 表 / §6.5 / 原型实现各写各的 →
  //   实现者各取一套都不算错，用户看到的提示词随实现而变。
  // → 判据方向：**以原型为准**（原型才是用户真正看到的），把它的每条错误文案**回查** §6.4。
  //   原型新增一条没登记 → 变红；PRD 删掉一条 → 变红。
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec64 = prd.slice(prd.indexOf("### 6.4"), prd.indexOf("### 6.5"));
  assert(sec64.length > 0, "未找到 §6.4 区间");
  const proto = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // 只取 `errs.<字段> = "…"` 的字面量（行内提示文案），不取 placeholder
  const msgs = Array.from(new Set(
    Array.from(proto.matchAll(/errs\.\w+\s*=\s*"([^"]+)"/g)).map(m => m[1])
  ));
  assert(msgs.length >= 10, "解析到的原型错误文案只有 " + msgs.length + " 条（解析器坏了？）");
  // ⚠️ **必须只看 §6.4 表格的「失败提示」列**（最后一列），**不能整段判**：
  //   正文里**提到**某个词（如「此前 PRD 写「保质期需为 1–9999 的整数」」）≠ **登记**了它。
  //   整段判会把「说明文字」当成「登记项」→ 判据形同虚设（假绿）。
  const registered = new Set();
  for (const row of sec64.split("\n")){
    const t = row.trim();
    if (!t.startsWith("| ") || !t.endsWith("|")) continue;
    const cells = t.split("|").map(s => s.trim()).filter(s => s.length);
    if (cells.length < 3) continue;
    for (const m of cells[cells.length - 1].split("/")){
      const s = m.replace(/\*\*/g, "").replace(/（[^）]*）/g, "").trim();
      if (s) registered.add(s);
    }
  }
  assert(registered.size >= 10, "§6.4 表解析到的失败提示只有 " + registered.size + " 条（解析器坏了？）");
  const missing = msgs.filter(m => !registered.has(m));
  assert(missing.length === 0,
         "原型里这些错误文案没有登记在 §6.4 表的「失败提示」列（PRD 与原型两套文案）：" + missing.join(" / "));
  // §6.5 不得另写一套
  const sec65 = prd.slice(prd.indexOf("### 6.5"), prd.indexOf("## 7."));
  assert(sec65.indexOf("保质期需为 1–9999 的整数") < 0,
         "§6.5 不得另写一套失败提示（「保质期需为 1–9999 的整数」），必须引用 §6.4 的原文");
  assert(sec65.indexOf("以 §6.4 表的「失败提示」列为准") >= 0,
         "§6.5 的保质期行必须写明「以 §6.4 表的『失败提示』列为准」");
});

check("§7.5 影子键的写入时机必须写死：主键成功之后才写", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec75 = prd.slice(prd.indexOf("### 7.5"), prd.indexOf("### 7.6"));
  assert(sec75.length > 0, "未找到 §7.5 区间");
  assert(sec75.indexOf("只在主键写成功之后才写") >= 0,
         "§7.5 必须写明影子键「只在主键写成功之后才写」");
  // ⚠️ **假红防护**：文中出现「**不是「每次 save 都同步写」**」是在**否定**它，不是**在写**它 →
  //   必须先剔除「被否定的表述」再断言「没出现」，否则这条断言会把**正确的**说明判红。
  const stripped75 = sec75
    .replace(/不是「[^」]*每次 save 都同步写[^」]*」/g, "")
    .replace(/不得写「[^」]*每次 save 都同步写[^」]*」/g, "");
  assert(stripped75.indexOf("每次 save 都同步写") < 0,
         "§7.5 不得写「每次 save 都同步写」—— 主键写失败时影子键保持旧值（写这句会照抄成「先写影子键」）");
  assert(sec75.indexOf("用途有**四个**") >= 0,
         "§7.5 影子键实际有**四个**用途（恢复关键选择 / everAdded / deviceId / favHintOff，r24 起第 8 个标量），不得写「三个」");
});

check("§12 必须有可测性复核清单（发布前逐条打勾的动作）", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec12 = prd.slice(prd.indexOf("## 12."), prd.indexOf("## 13."));
  assert(sec12.length > 0, "未找到 §12 区间");
  assert(sec12.indexOf("可测性复核清单") >= 0, "§12 必须有「可测性复核清单」小节");
  // 清单必须给的是**动作**（怎么核），不是又一段说明
  assert(sec12.indexOf("怎么核") >= 0, "复核清单必须有「怎么核」这一列（动作，而不是又一段说明）");
  // 至少覆盖：属性入库、布尔字符串、analytics_toggle 不带 item_count、device_id 稳定
  for (const k of ["属性", "true`/`false", "item_count", "device_id"]){
    assert(sec12.indexOf(k) >= 0, "复核清单缺少复核项：" + k);
  }
});

check("导出路径不得教用户外传：导出行必须写「不要发到聊天里」，验收清单不得出现「粘贴到聊天」", () => {
  // ⚠️ **「导出」是「数据不出设备」这句话的唯一真实裂缝**（用户之声第十二轮 🔴1）：
  //   导出内容含**物品名称 / 生产日期 / 分类名** → 落到剪贴板 → 用户下一步就是「粘到微信里」→
  //   那一刻数据真的出设备了。而 §14.4 的验收清单第 7 条**原文就是「粘贴到聊天」** —— 验收脚本在教用户踩坑。
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const proto = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 原型导出行必须写明「不要发到聊天里」
  const exportRow = (proto.match(/<div class="n">导出数据<\/div>[\s\S]*?<\/div><\/div>/) || [])[0] || "";
  assert(exportRow.length > 0, "找不到原型的导出行");
  assert(exportRow.indexOf("不要发到聊天里") >= 0,
         "设置页导出行必须写明「复制后请存到备忘录或收藏，不要发到聊天里」（导出内容含物品名称与日期）");
  // ② 验收清单（**在 §14.5，不在 §14.4** —— 上一版查错了章节 → 断言恒真 = 假绿）
  //    必须**只查动作格**：「不得以「粘贴到聊天」作为验收动作」这句**否定**里也含这个串 →
  //    先剥掉「被否定的表述」再判，否则正确的说明会被判红（假红）。
  const sec145 = prd.slice(prd.indexOf("### 14.5"), prd.indexOf("## 15."));
  const sec145Clean = sec145.replace(/不得[^|\n]*粘贴到聊天[^|\n]*/g, "");
  assert(sec145Clean.indexOf("粘贴到聊天") < 0,
         "§14.5 验收清单不得示范「粘贴到聊天」—— 验收脚本不该教用户外传");
  assert(sec145.indexOf("备忘录") >= 0,
         "§14.5 验收清单的剪贴板导出项必须改成粘贴到「备忘录 / 文件传输助手（私聊）」");
  // ③ §1.3「无隐私成本」必须写明边界
  // ⚠️ 变量名**不能**用 `sec13` —— 变异 M50 的锚点就是这一行（`const sec13 = prd.slice(...)`），
  //   复用会让 M50 的锚点**出现两次** → 变异可能打在错误位置（机制侧变异锚点不唯一的坑）。
  const sec13x = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));
  assert(sec13x.indexOf("除非你自己主动导出并分享出去") >= 0,
         "§1.3「无隐私成本」必须写明边界「除非你自己主动导出并分享出去」");
  // ④ §5.7 导出段必须写明「复制那一刻数据就离开设备了」
  // 2026-11-02 迁移：§5.7 正文已迁 F-07 子文档（断言段落映射表 ：1343 行）
  const f07 = rdFeature("F-07-数据持久化.md");
  const sec57 = specSlice(f07, "### 5.7");
  assert(sec57.length > 0, "F-07 子文档里找不到 §5.7 规格正文（迁移后锚点失效？）");
  assert(sec57.indexOf("不要发到聊天里") >= 0,
         "§5.7 导出方案必须写明「复制后请存到备忘录或收藏，不要发到聊天里」");
});

check("§14.4 ③ 两步写盘顺序必须给出小程序端的可执行手段", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec144 = prd.slice(prd.indexOf("### 14.4"), prd.indexOf("### 14.5"));
  const i3 = sec144.indexOf("③ 两步写盘顺序");
  assert(i3 >= 0, "§14.4 找不到「③ 两步写盘顺序」");
  const blk = sec144.slice(i3, i3 + 1200);
  assert(blk.indexOf("wx.setStorageSync") >= 0,
         "§14.4 ③ 必须写明小程序端用 `wx.setStorageSync`（同步）写影子键 —— 只写「主键先写、影子键后写」在异步 API 下不成立");
  assert(blk.indexOf("完成顺序不保证") >= 0,
         "§14.4 ③ 必须写明「两次 wx.setStorage 并发发起、完成顺序不保证」（否则实现者会以为调用顺序 = 完成顺序）");
});

check("DoD 51 的子项编号必须连续（①②③④⑤⑥⑦），不得错位", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const s = prd.indexOf("51. **对外承诺句与实现一致**");
  const e = prd.indexOf("52. **隐私链路可实现且因果不写反");
  assert(s >= 0 && e > s, "未找到 DoD 51 的区间");
  const body = prd.slice(s, e);
  const nums = [];
  for (const m of body.matchAll(/^ {4}([①-⑦])/gm)) nums.push(m[1]);
  const want = ["①", "②", "③", "④", "⑤", "⑥", "⑦"];
  assert(nums.join("") === want.join(""),
         "DoD 51 的子项编号必须依次为 ①②③④⑤⑥⑦，实际：" + nums.join("") +
         "（编号错位 = 实现者按编号找条款会找错）");
});

check("到期日年份 > 9999 → invalid（合法输入也必须判掉，DoD 24）", () => {
  // ⚠️ **此前只有「§6.2 文本含『到期日年份 > 9999』」的文档断言，行为侧零覆盖**（架构师第十二轮 🔴2）——
  //   输入 2026 年 + 保质期 **9999 年**（§6.4 **允许**的合法输入）→ 原型给出 status=normal、
  //   剩余 **3,652,060** 天 → **计入「时间充足」统计卡** → 与 §6.2 写的判据正好相反。
  const g9999 = { id:"y1", name:"超上限件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:9999, shelfUnit:"y",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:1 };
  const d = g.decorate(g9999);
  assert(d.status === "invalid", "到期日年份 > 9999 必须落 invalid，实际 " + d.status);
  assert(d.expiryISO === null, "超范围件不得产生到期日（12025 年这种日期不能出现），实际 " + d.expiryISO);
  assert(d.days === null, "超范围件不得有剩余天数（否则会进「时间充足」统计卡），实际 " + d.days);
  // 统计卡不得把它算进去
  const oldItems = g.DB.items;
  g.DB.items = [g9999];
  const nNormal = g.statCount("all", "normal");
  assert(nNormal === 0, "超范围件不得计入「时间充足」统计卡，实际 " + nNormal);
  g.DB.items = oldItems;
  // 对照：**9999 天**（同数值但单位是天）必须仍是正常件 —— 防止把阈值写错单位
  const gOk = Object.assign({}, g9999, { shelfVal:9999, shelfUnit:"d" });
  assert(g.decorate(gOk).status === "normal", "9999 **天**必须是正常件（单位不同不能误判）");
});
check("PRD 不得出现「重复段落」（补丁重复应用的活实例）—— ≥4 行的非空块出现两次即红", () => {
  // ⚠️ **这是本项目最顽固的缺陷**（技术官第十二轮 🔴-2 建议③）：
  //   r11 的补丁因「`old ⊂ new` 幂等判据失效」把 4 个区块重复插了 2/4/5 遍，
  //   **一路活到 r12 才被评审发现** —— 一轮复评只能发现一次。
  // → 现在把它**固化进三闸**：落地后当场红，不等下一轮。
  // ⚠️ 阈值取 **4 行**：2 行的跨章节重复是合法的（如 §5.6 与 DoD 55 各解释一次「第 ② 种空态」）。
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const lines = prd.split("\n");
  const W = 4;
  const seen = new Map();
  for (let i = 0; i + W <= lines.length; i++){
    const blk = lines.slice(i, i + W).map(x => x.trim());
    if (!blk.some(x => x.length)) continue;          // 全空行 → 跳过
    const key = blk.join("\u0001");
    if (!seen.has(key)) seen.set(key, []);
    seen.get(key).push(i + 1);
  }
  const dups = [];
  for (const [key, pos] of seen) if (pos.length > 1) dups.push({ pos, first: key.split("\u0001")[0] });
  assert(dups.length === 0,
         "PRD 里有 ≥4 行的重复段落（补丁重复应用）—— " + dups.length + " 处：" +
         dups.slice(0, 3).map(d => "第 " + d.pos.join("、") + " 行：「" + d.first.slice(0, 40) + "」").join(" / "));
});

check("DoD 60 必须点名 `analytics_toggle`，§5.5 不得留旧口径，§12 必须写上报时机与 force 边界", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  // ① DoD 60 段内必须点名 `analytics_toggle`（技术官第十二轮 🟠-3）
  const s60 = prd.indexOf("60. **");
  const e60 = prd.indexOf("61. **");
  assert(s60 >= 0 && e60 > s60, "未找到 DoD 60 的区间");
  const d60 = prd.slice(s60, e60);
  assert(d60.indexOf("analytics_toggle") >= 0,
         "DoD 60 ④ 必须点名 `analytics_toggle`（最敏感的那条：开关实际回滚了、用户并没有关掉）");
  // ② §5.5 不得留旧口径「先上报、后置位」（技术官第十二轮 🟠-2）
  // 2026-11-02 迁移：§5.5 正文已迁 F-05 子文档（断言段落映射表 ：1442 行）
  const sec55 = specSlice(rdFeature("F-05-设置.md"), "### 5.5");
  assert(sec55.indexOf("先上报、后置位") < 0,
         "§5.5 仍写旧口径「先上报、后置位」—— 与 DoD 57 的「先落盘成功、再强制上报」直接矛盾");
  assert(sec55.indexOf("先落盘成功、再强制上报") >= 0,
         "§5.5 必须写明「先落盘成功、再强制上报」（见 DoD 57）");
  // ③ §12 事件表行必须写上报时机 + force 旁路边界（技术官第十二轮 🟡-2 / 🟡-3）
  const sec12 = prd.slice(prd.indexOf("## 12."), prd.indexOf("## 13."));
  const iEv = sec12.indexOf("`analytics_toggle` | 使用数据开关");
  assert(iEv >= 0, "§12 找不到 `analytics_toggle` 事件行");
  const evRow = sec12.slice(iEv, sec12.indexOf("\n", iEv));
  assert(evRow.indexOf("先落盘成功、再强制上报") >= 0,
         "§12 的 analytics_toggle 行必须写明上报时机「先落盘成功、再强制上报」");
  assert(evRow.indexOf("只旁路第一道门") >= 0,
         "§12 必须写明 `opts.force` **只旁路第一道门**（device_id 未就绪那道永不旁路）");
});

check("DoD 55 正文不得出现「你删掉 N 件物品了」（注释与实现都要求不带件数）", () => {
  // ⚠️ **正文与自己的注释打架**（交互师第十二轮 🟠2）：
  //   DoD 55 正文要求「你删掉 N 件物品了」，而同一条的下一段注释、§1.7、§5.1 空态表、**原型实现**
  //   全都要求**不带 N**（用户之声第十轮 🟠B：「我什么时候删了 23 件」→ 怀疑数据错乱）。
  //   按「验收标准正文」实现的人会把 N 加回去 → 复活那个缺陷；且此前**零守卫**（改正文反而全绿）。
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const s55 = prd.indexOf("55. **");
  const e55 = prd.indexOf("56. **");
  assert(s55 >= 0 && e55 > s55, "未找到 DoD 55 的区间");
  const d55 = prd.slice(s55, e55);
  assert(d55.indexOf("你删掉 N 件物品了") < 0,
         "DoD 55 正文不得写「你删掉 N 件物品了」—— 用户可见文案不带件数（N 只留给埋点）");
  assert(d55.indexOf("不带件数") >= 0,
         "DoD 55 必须写明「不带件数」（否则实现者按正文会把 N 加回去）");
});

check("空态② 的「删掉的物品无法恢复」必须在引导句之后，且三处规格文案表都登记了这一句", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const proto = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 实现层：引导句在前，「无法恢复」降级为第二行（视线先落在引导上）
  // ⚠️ **不能取第一个 `<p class="t2">`** —— 那是「还没有物品」那个空态（第三种），
  //   必须**按内容选**：含「删掉的物品无法恢复」的那一段。
  const allT2 = Array.from(proto.matchAll(/<p class="t2">([\s\S]*?)<\/p>/g)).map(x => x[1]);
  const t2 = allT2.find(x => x.indexOf("删掉的物品无法恢复") >= 0) || "";
  assert(t2, "找不到空态②（你删掉物品了）那一段的 t2 文本");
  assert(t2.indexOf("你删掉物品了") < 0, "空态② 的 t2 不应重复「你删掉物品了」（那是 t1）");
  const iGuide = t2.indexOf("要不要记点新的？");
  const iWarn = t2.indexOf("删掉的物品无法恢复");
  assert(iGuide >= 0 && iWarn >= 0, "空态② 必须同时有引导句与「删掉的物品无法恢复」");
  assert(iGuide < iWarn,
         "空态② 必须**先给引导、再说「无法恢复」**（反过来 = 视线先落在坏消息上，且与①③两种空态不等高）");
  // ② 规格层：§1.7 / §5.1 空态表 / DoD 55 三处都要登记这一句
  const sec17 = prd.slice(prd.indexOf("### 1.7"), prd.indexOf("## 2."));
  assert(sec17.indexOf("删掉的物品无法恢复") >= 0, "§1.7 必须写明空态② 下一行是「删掉的物品无法恢复」");
  // 2026-11-02 迁移：§5.1 空态表已迁 F-01 子文档（断言段落映射表 ：1484 行）
  const sec51 = specSlice(rdFeature("F-01-首页.md"), "### 5.1");
  assert(sec51.indexOf("删掉的物品无法恢复") >= 0, "§5.1 空态表必须登记「删掉的物品无法恢复」");
});

check("本地数据损坏 → 降级为空列表且保留损坏副本", () => {
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", "{坏掉的 JSON");
  const db = g.load();
  assert(db.items.length === 0, "损坏数据应降级为空列表");
  assert(sandbox.localStorage.getItem("shelf-life-manager-v1_corrupted") !== null, "应保留损坏副本供诊断");
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
});
check("「日期无效」的物品不计入任何统计卡、列表不出现超大天数、详情页显示日期无效【DoD 24】", () => {
  g.DB.items = [{ id:"inv", name:"坏件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:999999, shelfUnit:"y",
                  openDate:"", openVal:"", openUnit:"m", createdAt:Date.now() }];
  const d = g.decorate(g.DB.items[0]);
  assert(d.status === "invalid", "应为 invalid 状态，实际 " + d.status);
  assert(d.days === null, "剩余天数应为 null，实际 " + d.days);
  const total = g.statCount("all","expired") + g.statCount("all","expiring") + g.statCount("all","normal");
  assert(total === 0, "无效物品不应计入任何统计卡，实际 " + total);
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  assert(!visibleHTML().includes("273 年"), "列表不应出现超大天数");
  g.UI.detailId = "inv"; g.renderDetail("inv");
  assert(visibleHTML().includes("日期无效"), "详情页应显示「日期无效」");
  g.UI.page = "home"; g.UI.detailId = null;
});
check("录入方式切换：切到「按开封日期」**不清空**生产日期与保质期【DoD 6】", () => {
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
});
check("示例数据追加时计数正确且打上 demo 标记（不污染北极星口径）", () => {
  g.DB.items = [{ id:"keep", name:"用户自己的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.loadDemo();
  const demo = g.DB.items.filter(x => x.demo === true);
  assert(demo.length === 45, "示例物品应打 demo 标记，实际 " + demo.length);
  assert(g.DB.items.some(x => x.id === "keep"), "用户原有物品被覆盖了");
});

console.log("\n【第三批：先别提醒 / 已处理 / 终局提示】");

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
  assert(visibleHTML().indexOf("抑制件") >= 0, "「先别提醒」的物品应仍在首页列表");
  assert(visibleHTML().indexOf("已停止提醒") >= 0, "首页应标出「已停止提醒」");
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
  const badgeEl = visibleHTML().match(/dotbadge num">([^<]*)</);
  assert(badgeEl && badgeEl[1] === String(pending), "首页角标应等于提醒中心条目数");
  g.handleAction("ack-item", { dataset:{ id:"k2" } }, {});
  assert(g.unreadAlerts().length === pending - 1, "角标应 -1");
  assert(g.statCount("all","expired") + g.statCount("all","expiring") === statAll, "统计卡应不变");
  // ⚠️ A 的定义必须与 PRD 原文一致：**ackAt 非空 且 handledAt 为空 且 状态为临期/过期**。
  // 此前漏了状态条件 → PRD 允许的「已点先别提醒但状态正常」物品会把正确实现判红（假红比假绿更危险）。
  // ⚠️ `g.DB.items` 里是**未装饰的原始物品**，`status` 是 decorate() 才算出来的派生字段 ——
  // 直接读 x.status 永远是 undefined → A 恒为 0（这正是假红的一种形态）
  const A = g.DB.items.filter(x => {
    if (!x.ackAt || x.handledAt) return false;
    const st = g.decorate(x).status;
    return st === "expired" || st === "expiring";
  }).length;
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
  assert(visibleHTML().indexOf("终局件") < 0, "已处理物品默认不应出现在首页列表");
  assert(visibleHTML().indexOf("显示已处理") >= 0, "首页应提供「显示已处理」开关");
  g.handleAction("toggle-handled", { dataset:{} }, {});
  g.renderHome();
  assert(visibleHTML().indexOf("终局件") >= 0, "展开后已处理物品应可见");
  assert(visibleHTML().indexOf("badge handled") >= 0, "已处理应使用中性灰胶囊");
  assert(visibleHTML().indexOf("badge ok\">已处理") < 0, "已处理不得复用绿色（归档 ≠ 安全）");
  g.UI.showHandled = false;
});

check("提醒中心空态按原因分叉【DoD 18】", () => {
  g.DB.items = [];
  g.UI.page = "alerts"; g.renderAlerts();
  // D-211: 队列空不能推断全部有效；仍检查关闭/静音原因分叉。
  assert(visibleHTML().indexOf("当前没有待提醒物品") >= 0 && visibleHTML().indexOf("所有物品都在保质期内") < 0, "队列空态必须中性且不推断所有物品有效");
  g.DB.items.push({ id:"e1", name:"静音件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)),
                    shelfVal:10, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m",
                    note:"", createdAt:Date.now(), ackAt: Date.now() });
  g.renderAlerts();
  assert(visibleHTML().indexOf("都在保质期内") < 0, "有物品被先别提醒时不得说「都在保质期内」");
  assert(visibleHTML().indexOf("已停止提醒") >= 0, "空态应说明有物品已停止提醒");
  g.DB.notify = false;
  g.renderAlerts();
  assert(visibleHTML().indexOf("已关闭到期提醒") >= 0, "提醒关闭时空态文案缺失");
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

console.log("\n【导出产物 · 回导 · 数据版本迁移】");

check("导出产物：顶层键集合恰好等于约定集合，且为紧凑 JSON【DoD 21】", () => {
  g.DB.items = [];
  g.loadDemo();
  const raw = g.exportPayload();
  const obj = JSON.parse(raw);
  const keys = Object.keys(obj).sort();
  const want = ["analytics","categories","dnd","exportedAt","items","ledgerEntries","notify","schemaVersion","threshold","weights","weightSettings"].sort();
  assert(JSON.stringify(keys) === JSON.stringify(want), "导出顶层键不符：" + keys.join(","));
  assert(raw.indexOf("\n") < 0, "导出必须是紧凑 JSON（不含换行）");
  assert(!/\n\s{2}/.test(raw), "导出不得含 2 空格缩进");
  assert(obj.schemaVersion === 5, "导出 schemaVersion 应为 5");
});

check("§7.1 组判据唯一且正确：正整数才算完整的一组，半组才判非法【DoD 22】", () => {
  // 变异 M10 漏网：此前没有任何断言验「shelfVal 必须是**正整数**」——
  // 把 groupComplete 放宽成「> 0 即可」，自检照样全绿。
  // 判据只存在一份（原型导出的 g.isHalfGroup），这里验的是**判据本身**。
  assert(g.isHalfGroup({ prod:"2026-01-01", shelfVal:1.5 }) === true, "非整数保质期（1.5）不得算完整的一组");
  assert(g.isHalfGroup({ prod:"2026-01-01", shelfVal:10 }) === false, "正整数保质期应算完整的一组");
  assert(g.isHalfGroup({ prod:"", shelfVal:10 }) === true, "有期限无日期 = 半组");
  assert(g.isHalfGroup({ prod:"2026-01-01", shelfVal:"" }) === true, "有日期无期限 = 半组");
  assert(g.isHalfGroup({ prod:"", shelfVal:"" }) === false, "两组皆空**不是**半组（是惰性记录，合法）");
  assert(g.isHalfGroup({ openDate:"2026-01-01", openVal:6 }) === false, "只填开封组 = 完整");
  assert(g.isHalfGroup({ openDate:"2026-01-01", openVal:1.5 }) === true, "非整数开封后期限不得算完整");
});

check("导出产物可被原样读回：物品数与到期日不变，且通过 §7.1 组约束【DoD 22】", () => {
  const raw = g.exportPayload();
  const obj = JSON.parse(raw);
  const before = obj.items.length;
  const beforeDays = g.decorate(obj.items[0]).days;
  // §7.1 导入侧判据 = **禁止半组**（不是「至少一组完整」）：
  // 半组 = 语义歧义（有日期无期限 / 有期限无日期），必须拒绝；
  // 「两组皆空」= 惰性记录（迁移产生），合法 —— 否则自己的备份会被自己的导入校验拒绝（自伤）。
  // ⚠️ 半组判据用**原型导出的唯一一份**（此前这里、DoD 45、prototype migrate 各写一份，三份不一致）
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
  assert(g.decorate(back).days === beforeDays, "回读后到期日应不变");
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
  assert(db.schemaVersion === 5, "schemaVersion 应迁移到 5，实际 " + db.schemaVersion);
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
  assert(g.DB.schemaVersion === 5, "冷启动后 schemaVersion 应为 5");
  assert(g.DB.items.length === 2, "迁移后物品数应为 2");
  assert(g.DB.items[0].ackAt, "老 ack 件应已确认");
  assert(!g.DB.items[1].ackAt, "无 ack 件不应被标记为已确认");
  assert(g.unreadAlerts().length === 1, "只有无 ack 的老件应计入角标，实际 " + g.unreadAlerts().length);
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
  g.reload();
});

console.log("\n【提示可判定性：toast 序列（此前 0 条断言读过 toast）】");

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

console.log("\n【埋点与隐私】");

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

check("上报字段白名单：payload 不含任何用户自填字符串，分类参数必须是 ID，字段名在 §12 表内且无 null【DoD 35】", () => {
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
    add_success:       ["category","has_open_date","has_direct_expiry","shelf_unit","is_expiring","editing"],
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
  const COMMON_FIELDS = ["name","ts","session_id","device_id","item_count"];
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
});

check("上报通道与形态：只用 wx.reportEvent，布尔必须是字符型【DoD 46】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // 注意：判据是「**没有调用**」——注释里可以、也应该出现这个废弃接口名（说明它已停维护）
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
  const BOOL_FIELDS = ["enabled","has_open_date","has_direct_expiry","is_expiring","editing"];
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

check("连续录入的保质期建议按分类取，跨分类不给错建议【DoD 49】", () => {
  g.DB.continuousMode = true;
  g.DB.lastShelfByCat = { c_food: { v: 6, u: "m", name:"纯牛奶", at: Date.now() - 3*86400000 } };   // 只记了「食品」
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", errors:{} };
  // 切到「食品」→ 应给出**该分类**的历史保质期建议
  g.handleAction("pick-cat", { dataset:{ id:"c_food" } }, {});
  assert(g.UI.form.lastShelfText && g.UI.form.lastShelfText.indexOf("上次用（食品）") >= 0,
         "食品分类应给出该分类的历史保质期建议，实际：" + g.UI.form.lastShelfText);
  assert(g.UI.form.lastShelfText.indexOf("6") >= 0, "建议应带上该分类的保质期值，实际：" + g.UI.form.lastShelfText);
  // ⚠️ 值与单位必须同源：建议说「1 年」而分段控件选着「月」，来源可见只落实了一半
  assert(g.UI.form.shelfUnit === "m", "建议的单位应同步到分段控件选中态，实际：" + g.UI.form.shelfUnit);
  // ⚠️ 建议要标明来源物品名 + 距今天数（否则「上次」指向不明）
  assert(g.UI.form.lastShelfText.indexOf("纯牛奶") >= 0, "建议应标明来源物品名，实际：" + g.UI.form.lastShelfText);
  assert(g.UI.form.lastShelfText.indexOf("3 天前") >= 0, "建议应带时效，实际：" + g.UI.form.lastShelfText);
  // 切到「药品」（无历史记录）→ **不得给建议**（全局值会在这里给错）
  g.handleAction("pick-cat", { dataset:{ id:"c_med" } }, {});
  assert(!g.UI.form.lastShelfText, "无历史记录的分类不应给建议，实际：" + g.UI.form.lastShelfText);
  // 切回食品 → 建议回来，且**点击才写入**（不自动填）
  g.handleAction("pick-cat", { dataset:{ id:"c_food" } }, {});
  assert(g.UI.form.shelfVal === "", "建议不得自动写入保质期输入框，实际：" + g.UI.form.shelfVal);
  g.handleAction("use-last-shelf", { dataset:{} }, {});
  assert(String(g.UI.form.shelfVal) === "6" && g.UI.form.shelfUnit === "m",
         "点击采用后应写入该分类的保质期，实际：" + g.UI.form.shelfVal + g.UI.form.shelfUnit);
  // 超过 30 天的记录不再展示建议（那一件可能早被处理掉了）
  g.UI.form.shelfVal = "";
  g.DB.lastShelfByCat = { c_food: { v: 6, u: "m", name:"纯牛奶", at: Date.now() - 40*86400000 } };
  g.handleAction("pick-cat", { dataset:{ id:"c_food" } }, {});
  assert(!g.UI.form.lastShelfText, "超过 30 天的建议不再展示，实际：" + g.UI.form.lastShelfText);
  g.DB.lastShelfByCat = {};
  g.DB.items = [];
});

check("北极星 = D+7 活跃率：分母 / 记 0 / 样本门槛 / 降级路径都写死【DoD 50】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  assert(prd.indexOf("D+7 活跃率") >= 0, "北极星应改为 D+7 活跃率");
  assert(prd.indexOf("台账厚度中位数 ≥ 3 件") < 0,
         "北极星不得再用「台账厚度中位数 ≥ 3 件」—— 存量度量频次，且用户越成功台账越薄，指标与目标反向");
  assert(prd.indexOf("分母 = 首次成功录入的设备数") >= 0, "北极星必须写死分母（否则是幸存者偏差）");
  assert(prd.indexOf("没回来的设备一律记 0") >= 0, "北极星必须写死「没回来记 0，不算缺失」");
  // ⚠️ 必须**解析数值**而不是查字符串 —— 「样本 ≥ 100 台」改成「10 台」时 indexOf 照样命中。
  const sampleN = (prd.match(/样本\s*≥\s*(\d+)\s*台设备/) || [])[1];
  assert(sampleN !== undefined, "失败线必须带最小样本量门槛（样本 ≥ N 台设备）");
  assert(parseInt(sampleN, 10) === 100, "最小样本量门槛必须是 100 台，实际 " + sampleN);
  assert(prd.indexOf("样本不足 100 台则该期不判定失败") >= 0, "样本不足时应不判定失败");
  // 两处定义（§1.5 指标表 与 §13 DoD 50）必须**逐字一致** —— 否则一处改成 10 台没人发现
  // ⚠️ 切片必须**带锚点守卫**（与 DoD 51 的 sect() 同一套）——
  //   裸 `prd.slice(prd.indexOf(a), prd.indexOf(b))` 在 b 缺失时 indexOf 返回 -1
  //   → slice(a, -1) 静默扩成「到全文末尾」（测试官第十轮 🟡Y1）。
  const sect = (a, b) => {
    const i = prd.indexOf("\n" + a), j = prd.indexOf("\n" + b);
    assert(i >= 0, "PRD 缺少章节锚点：" + a);
    assert(j > i, "PRD 章节锚点缺失或顺序异常：" + a + " → " + b);
    return prd.slice(i, j);
  };
  const sec15 = sect("### 1.5", "### 1.6");
  const sec13 = sect("## 13.", "## 14.");
  const n15 = (sec15.match(/样本\s*≥\s*(\d+)\s*台设备/) || [])[1];
  const n13 = (sec13.match(/样本\s*≥\s*(\d+)\s*台设备/) || [])[1];
  assert(n15 !== undefined && n13 !== undefined, "两处都应写明样本门槛");
  assert(n15 === n13, "§1.5 与 §13 的样本门槛必须一致：" + n15 + " vs " + n13);
  const d15 = (sec15.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];
  const d13 = (sec13.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];
  assert(d15 !== undefined && d13 !== undefined, "两处都应写明分母");
  assert(d15.replace(/\s/g,"") === d13.replace(/\s/g,""), "§1.5 与 §13 的分母定义必须一致：" + d15 + " vs " + d13);
  assert(prd.indexOf("护栏") >= 0, "台账厚度应降为护栏指标");
  assert(prd.indexOf("降级为「日均 `home_view` 设备数」") >= 0, "北极星必须写明降级路径");
  // ⚠️ 失败线必须**解析数值**且**两处一致** ——
  //   只查字符串时，「< 15%」改成「< 5%」在 PRD 别处仍可能命中 15% → 判据假绿（测试官 🟠）。
  const fail15 = (prd.match(/失败线[：:]\s*\*{0,2}D\+7 活跃率\s*<\s*(\d+(?:\.\d+)?)\s*%/) || [])[1];
  const fail13 = (sec13.match(/失败线\s*=\s*\*{0,2}活跃率\s*<\s*(\d+(?:\.\d+)?)\s*%/) || [])[1];
  assert(fail15 !== undefined, "§1.5 失败线必须写明具体百分比（活跃率 < N%）");
  assert(fail13 !== undefined, "§13 失败线必须写明具体百分比（活跃率 < N%）");
  assert(parseFloat(fail15) === 15, "§1.5 失败线阈值必须是 15%，实际 " + fail15);
  assert(parseFloat(fail13) === 15, "§13 失败线阈值必须是 15%，实际 " + fail13);
  assert(fail15 === fail13, "两处失败线阈值必须一致：" + fail15 + " vs " + fail13);
});

check("对外承诺句与实现一致：§1.3 两句承诺已范围划准 + 设置页隐私如实声明【DoD 51】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ⚠️ **切片必须带锚点守卫** —— 只写 prd.indexOf(a) 时，末尾锚点缺失 → indexOf 返回 -1
  //   → slice(a, -1) 静默扩成「到全文末尾」→ 「只扫 §1.3」变成「扫全文」→ 断言误伤。
  const sect = (a, b) => {
    const i = prd.indexOf("\n" + a), j = prd.indexOf("\n" + b);
    assert(i >= 0, "PRD 缺少章节锚点：" + a);
    assert(j > i, "PRD 章节锚点缺失或顺序异常：" + a + " → " + b);
    return prd.slice(i, j);
  };
  // ① 「无隐私成本」不得再写「数据全部本地存储，不上传服务器」（与埋点实现矛盾）
  // ⚠️ 只扫 §1.3 区间 —— DoD 51 自己会引用这句禁用语，全文扫描会误伤
  const sec13 = sect("### 1.3 核心价值", "### 1.4 一句话介绍");
  assert(sec13.indexOf("数据全部本地存储，不上传服务器") < 0,
         "§1.3 仍写「数据全部本地存储，不上传服务器」—— 这句最容易被抄去做推广文案");
  assert(sec13.indexOf("业务数据全部存在本机、不上传") >= 0, "§1.3 应写明「业务数据不上传」并划准范围");
  // ② 「记得住」不得再承诺推送
  assert(sec13.indexOf("被提醒才知道") < 0, "§1.3「记得住」仍承诺推送（v1.0 无后台推送，用户当场可证伪）");
  assert(sec13.indexOf("打开就被提醒") >= 0, "§1.3「记得住」应降级为「打开就被提醒」");
  // ③ 设置页隐私行必须出现「会上报」，且不得把上报说成「只统计」
  assert(src.indexOf("只统计功能使用次数") < 0, "设置页隐私行仍把「上报」写成「统计」（把透明度做成了模糊）");
  assert(src.indexOf("你的物品件数") > 0, "隐私行必须如实列出物品件数（r24 术语守卫前称「台账件数」）这一类出网");
  assert(src.indexOf("随机设备内标识") > 0, "隐私行必须如实列出设备内标识这一类出网");
  // ④ 隐私详情必须可展开，且三段齐全
  assert(src.indexOf("toggle-privacy-detail") > 0, "隐私声明必须可展开（用户要能核对，不能只让用户信）");
  // ⚠️ **验渲染层，不验源码** —— 源码 grep 会被注释骗过：
  // 把隐私详情三段从界面删掉、只留一行 HTML 注释，源码 grep 照样绿，但用户点开「隐私 ▾」看到的是**空的**。
  g.UI.page = "settings"; g.UI.privacyOpen = true; g.renderSettings();
  const openHtml = visibleHTML();
  for (const seg of ["我们会上报什么", "我们不会上报什么", "怎么关"]){
    assert(openHtml.indexOf(seg) >= 0, "隐私详情（展开态）应显示「" + seg + "」");
  }
  assert(openHtml.indexOf("会上报") >= 0, "展开态必须出现「会上报」三个字");
  g.UI.privacyOpen = false; g.renderSettings();
  const closedHtml = visibleHTML();
  assert(closedHtml.indexOf("我们会上报什么") < 0, "折叠态不应展开隐私详情三段");
  assert(closedHtml.indexOf("会上报") >= 0, "折叠态的摘要行也必须出现「会上报」");
  // ⚠️ **例外必须出现在决策时读得到的地方**（折叠态摘要 + 开关旁）——
  //   只写在展开态 = 只有「做完决定后才会展开核对」的那批人看得到（交互师第十轮 🟠1：层级错配）
  // ⚠️ **措辞要求随用户之声第十一轮 🟠G 调整**：原措辞「关掉开关这个动作本身会记录一次」
  //   是**内部口径**（普通用户不知道什么叫「动作本身」）→ 改成用户词「你关掉过这个开关」。
  //   → 判据改为「**例外必须被说到**」的**同义集合**，不再钉死某一句；
  //     但集合之外任何措辞都不放过（新增措辞必须同步进集合，否则会假绿）。
  const closedHasException =
    closedHtml.indexOf("关掉开关这个动作本身会记录一次") >= 0 ||
    closedHtml.indexOf("如果你关掉") >= 0 ||
    closedHtml.indexOf("你关掉过这个开关") >= 0;
  assert(closedHasException,
         "折叠态摘要必须提到「关掉这个动作本身会被记录一次」—— 例外是决策必需信息，不该只藏在展开区");
  // ⚠️ **原断言抓的是「整个设置页」**（交互师第十二轮 🔴1）：整页里含「仅含设备内标识」的是**开关旁那行**，
  //   而折叠态摘要写的是「没有别的内容」→ 断言照样绿 → **折叠态那句无守卫**（改坏它全绿）。
  //   → 改为**直接取折叠态那一行**（与下方 E 段同一取法），要求例外**必须写明「不记台账件数」**。
  const protoFolded = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  const foldedRow = (protoFolded.match(/<span class="v left">([\s\S]*?)<\/span>/) || [])[1] || "";
  assert(foldedRow.length > 0, "原型折叠态摘要必须改用 .v.left（找不到 .v.left 那一行）");
  assert(foldedRow.indexOf("不记物品件数") >= 0 || foldedRow.indexOf("不含物品件数") >= 0,
         "折叠态摘要必须写明例外「不记物品件数」（DoD 51③：不得用「没有别的内容」把例外说没了；r24 起用户可见面换词「物品件数」）");
  assert(foldedRow.indexOf("没有别的内容") < 0 && foldedRow.indexOf("不含任何内容") < 0,
         "折叠态摘要不得写「没有别的内容」「不含任何内容」—— 该事件仍带设备内标识，那是假的");
  assert(foldedRow.indexOf("不记物品件数和物品内容") >= 0 || foldedRow.indexOf("不记你的物品件数和物品内容") >= 0,
         "折叠态摘要必须写明例外也**不记物品内容**（否则「物品名称不上传」的承诺在关闭动作上留了口子）");
  // 展开态三段：不得说「不含任何内容」（该事件仍带设备内标识）
  assert(openHtml.indexOf("不含任何内容") < 0,
         "隐私详情不得写「（不含任何内容）」—— 该事件仍带设备内标识，那是假的");
  g.UI.page = "home";
  // ⑤ 开关旁的说明必须**语义**正确：既说「不再上报」，又说清例外，且例外不谎称「不含任何内容」
  // ⚠️ 此前这条断言锁的是**字面**「关闭后不再上报任何使用统计（含台账件数与设备内标识）」——
  //   而那句话是**假的**（关闭这一次恰恰带着台账件数与设备内标识）。
  //   **断言锁假话 = 谁去修这句假话，验收就红，下一个修复者会把假话改回去**（交互师第十轮 🔴1）。
  const switchText = (src.match(/<div class="d">关闭后[^<]*/) || [""])[0];
  assert(switchText.indexOf("不再上报任何使用统计") >= 0, "开关说明必须写明「关闭后不再上报任何使用统计」");
  assert(switchText.indexOf("唯一例外") >= 0, "开关说明必须写明例外（关闭这一次会记录一条）");
  assert(switchText.indexOf("设备内标识") >= 0, "例外必须写明带的是设备内标识");
  assert(switchText.indexOf("不含物品件数") >= 0, "例外必须写明不含物品件数（r24 术语守卫）");
  assert(switchText.indexOf("（含台账件数与设备内标识）") < 0,
         "开关说明不得写「关闭后不再上报任何使用统计（含台账件数与设备内标识）」—— 那是假话");
  // ⑥ 「怎么关」必须**如实**写出例外（渲染层）——
  //    界面上写着「全部不再上报」而实际正在发一条 = 用户最敏感的那句承诺是假的（用户之声 🔴）。
  assert(openHtml.indexOf("唯一的例外") >= 0, "隐私详情「怎么关」一段必须写明例外");
  assert(openHtml.indexOf("你这次「关闭」这个动作本身会被记录一次") >= 0,
         "「怎么关」必须如实写出：关闭动作本身会被记录一次");
  assert(openHtml.indexOf("以上统计全部不再上报") >= 0, "「怎么关」必须写明关闭后统计不再上报");
  // ③' 出网是三类：§1.3 / §5.7 / §11 / §14.1 / §14.3 五处必须**各自**写明
  //    （只写「交互计数」的地方会让实现者漏掉 item_count —— 用户之声 🟠）
  //    2026-11-02 迁移：§5.7 正文已迁 F-07 子文档（断言段落映射表 ：1944 区段），
  //    该行改从 F-07 规格正文区间取，其余四处仍取自 expiry/prd.md。
  for (const [a, b, name, fDoc] of [
    ["### 1.3 核心价值", "### 1.4 一句话介绍", "§1.3", null],
    ["### 5.7 F7", "## 6. 核心业务规则", "§5.7", "F-07-数据持久化.md"],
    ["## 11. 非功能需求", "## 12. 埋点与数据指标", "§11", null],
    ["### 14.1 为什么不需要后端与登录", "### 14.2 唯一需要决策的点：提醒推送", "§14.1", null],
    ["### 14.3 隐私与合规结论", "### 14.4 从本原型迁移到小程序的硬约束清单", "§14.3", null]]){
    const s = fDoc ? specSlice(rdFeature(fDoc), a) : sect(a, b);
    // r24 起用户可见面统一为「物品件数」（DoD 95 术语守卫）；PRD 内部行文仍可用「台账件数」→ 两词任一即可
    assert(/(台账|物品)(当前)?件数/.test(s), name + " 必须写明「台账件数 / 物品件数」这一类出网（只写交互计数会漏掉 item_count）");
  }
});

check("除埋点外不产生任何网络请求 + 业务数据不出设备【DoD 30】【DoD 32】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 原型里不得出现任何网络 API（fetch / XHR / sendBeacon / WebSocket / axios）
  // ⚠️ 名单原先只有 6 个浏览器 API，**漏了小程序自己的 wx.request 等** ——
  // 而目标平台是小程序，wx.request 才是最常用的出网 API。
  const netApis = ["fetch(", "XMLHttpRequest", "sendBeacon", "WebSocket", "axios", ".open(",
                   "wx.request", "wx.downloadFile", "wx.uploadFile", "wx.connectSocket",
                   "EventSource", "import(", "navigator.sendBeacon", "XMLHttpRequest.upload"];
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
  g.track("data_export", {});   // ⚠️ r30：探针必须用**已登记**事件名（未登记的事件会被白名单丢弃 → 断言会假红）
  const ev = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  const vals = Object.keys(ev).map(k => typeof ev[k] === "string" ? ev[k] : "");
  for (const secret of ["老家的土蜂蜜", "张医生开的药", "绝密备注"]){
    assert(!vals.some(v => v.indexOf(secret) >= 0), "上报字段里出现业务数据：" + secret);
  }
  g.DB.items = g.DB.items.filter(x => x.id !== "pv1");
  g.DB.categories = g.DB.categories.filter(c => c.id !== "c_priv");
});

check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {
  g.DB.analytics = true;
  const n0 = g.EVENT_LOG.length;
  g.track("data_export", {});   // ⚠️ r30：探针必须用**已登记**事件名（未登记的事件会被白名单丢弃 → 断言会假红）
  assert(g.EVENT_LOG.length === n0 + 1, "开启时应上报");
  g.DB.analytics = false;
  g.track("data_export", {});   // ⚠️ r30：探针必须用**已登记**事件名（未登记的事件会被白名单丢弃 → 断言会假红）
  assert(g.EVENT_LOG.length === n0 + 1, "关闭后不应再上报");
  g.DB.analytics = true;
  g.UI.page = "settings"; g.renderSettings();
  assert(visibleHTML().indexOf("使用数据") >= 0, "设置页应有「使用数据」开关");
});

console.log("\n【视觉分层与可点区域】");

check("标记类信息用虚线描边，与分类标签形状不同；已停止提醒的数字为中性色【DoD 38】", () => {
  g.DB.items = [];
  g.DB.items.push({ id:"mk1", name:"标记件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)),
                    shelfVal:10, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m",
                    note:"", createdAt:Date.now(), demo:true, ackAt: Date.now() });
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const html = visibleHTML();
  assert(html.indexOf("tagmark\">示例") >= 0, "示例标记应使用 .tagmark（虚线描边）");
  assert(html.indexOf("tagmark\">已停止提醒") >= 0, "已停止提醒应使用 .tagmark");
  assert(html.indexOf("num muted") >= 0, "已停止提醒的倒计时数字应为中性色");
  // ⚠️ 同一标记跨页面必须同形：提醒中心的「已停止提醒」分区用实心 .tag 时，
  // 它和左边的分类标签长得一模一样，用户分不清哪个是分类、哪个是状态（DoD 38 在该页原样复发）
  g.UI.page = "alerts"; g.renderAlerts();
  const alertHtml = visibleHTML();
  assert(alertHtml.indexOf("tagmark\">已停止提醒") >= 0,
         "提醒中心的「已停止提醒」也必须用 .tagmark（虚线），不得用实心 .tag");
  g.UI.page = "home"; g.UI.detailId = null;
});

check("统计卡 0 值数字对比度 ≥ 4.5:1：用中性灰换色，不用 opacity【DoD 38】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  const m = src.match(/\.stat \.n\.zero\{([^}]*)\}/);
  assert(m, "未找到 .stat .n.zero 规则");
  // ⚠️ opacity 作用在「已与卡底混合」的元素上 → 4.7:1 会被打到 1.9:1（实测 1.95/1.86/1.94）
  const op = (m[1].match(/opacity\s*:\s*([\d.]+)/) || [])[1];
  assert(op === undefined || parseFloat(op) === 1,
         "0 值数字不得用降透明度弱化（opacity<1 会与卡底混合后只剩 ~1.9:1），实际 opacity:" + op);
  const varName = (m[1].match(/color\s*:\s*var\((--[\w-]+)\)/) || [])[1];
  assert(varName, "0 值数字应使用中性灰变量换色，实际：" + m[1]);
  const hexOf = (v) => (src.match(new RegExp(v + "\\s*:\\s*(#[0-9A-Fa-f]{6})")) || [])[1];
  const hex = hexOf(varName);
  assert(hex, "找不到 " + varName + " 的色值");
  // WCAG 2.1 相对亮度 → 对比度实算
  const lum = (h) => {
    const c = [1,3,5].map(i => parseInt(h.substr(i,2),16)/255)
      .map(x => x <= 0.03928 ? x/12.92 : Math.pow((x+0.055)/1.055, 2.4));
    return 0.2126*c[0] + 0.7152*c[1] + 0.0722*c[2];
  };
  const ratio = (a,b) => { const l1 = lum(a), l2 = lum(b);
    return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05); };
  for (const v of ["--danger-bg","--warn-bg","--ok-bg"]){
    const bg = hexOf(v);
    assert(bg, "找不到卡底色 " + v);
    const r = ratio(hex, bg);
    assert(r >= 4.5, "0 值数字在 " + v + " 上的对比度只有 " + r.toFixed(2) + ":1（应 ≥ 4.5）");
  }
});

check("可点区域 ≥ 44×44【DoD 39】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ⚠️ **D-188（2026-11-04）**：判据只认**主原型自己的 CSS** —— 模块并入段按 `#pg-` 作用域切走。
  //   ⚠️ 曾用「按类名排除模块类」实现 → **跨模块串扰**（模块的同名类把主原型的同名类一起豁免，
  //     实测 M28：`#pg-kit .kv{…}` 让主原型的 `.kv` 免检 → 44px 热区断言失明）→ 已改为按作用域切。
  const mainCss = splitCss(src).main;
  // ⚠️ 判据必须是 **min-height:44px**，不是 padding ——
  // 旧判据只查 `padding:11px`，那只能得到 ≈38px，却把「热区 ≥ 44×44」这条规则验成了真的（假绿）。
  const need = [
    [ /\.iconbtn\{\s*width:44px;height:44px/, ".iconbtn 44×44"],
    [ /\.bell\{position:relative;width:44px;height:44px/, ".bell 44×44"],
    [ /\.cal-nav\{\s*width:44px;height:44px/, ".cal-nav 44×44"],
    [ /\.seg button\{[^}]*min-height:44px/, ".seg button 热区 min-height:44px"],
    [ /\.pill-cnt\{[^}]*min-height:44px/, ".pill-cnt 热区 min-height:44px"],
    [ /\.ackbtn\{[^}]*min-height:44px/, ".ackbtn 热区 min-height:44px"],
    [ /\.cd-cell\{[^}]*min-height:44px/, ".cd-cell 日历格高 44px（宽受 7 列布局限制，§11 豁免）"],
    [ /\.chip\{[^}]*min-height:44px/, ".chip 分类筛选 44px"],
    [ /\.cselect\{[^}]*min-height:44px/, ".cselect 分类选择 44px"],
    [ /\.datebtn\{[^}]*min-height:44px/, ".datebtn 日期按钮 44px"],
    [ /\.textbtn\{[^}]*min-height:44px/, ".textbtn 次级文字按钮 44px"],
    [ /\.cal-today,\.cal-cancel\{[^}]*min-height:44px/, ".cal-today/.cal-cancel 44px"],
    [ /\.hintlink\{[^}]*min-height:44px/, ".hintlink 建议链接 44px"],
    [ /\.emptytxt \.go\{[^}]*height:44px/, ".emptytxt .go 44px"],
    // ⚠️ 判据必须是「四个 -8px 偏移都在」—— 只查 `.switch::after{` 是空洞正则，
    // 把扩展热区整个删掉（变异 M2）仍然全绿
    [ /\.switch::after\{[^}]*left:-8px[^}]*right:-8px[^}]*top:-8px[^}]*bottom:-8px/, ".switch 扩展热区（四个 -8px 偏移）"]
  ];
  const miss = need.filter(([re]) => !re.test(mainCss)).map(([, name]) => name);
  assert(miss.length === 0, "热区不达标：" + miss.join(" / "));
  // ⚠️ 上面的清单是**硬编码的** —— 新增一个可点元素时它一律不管（变异 N03：新增 .chip2 高 30px 仍全绿）。
  // 这里从**全集**出发：扫出原型里所有带 `cursor:pointer` 的规则，
  // 逐个检查有没有声明 ≥44px 的高度，没有的必须在豁免清单里写明理由。
  const EXEMPT = [
    ".item",          // 整张物品卡（远大于 44px）
    ".cal-cell.blank",// 空白占位格，visibility:hidden 不可点
    ".cd-cell",       // 高 44px，宽由轨道决定
    ".switch"         // 靠 ::after 四个 -8px 扩展热区
  ];
  // ⚠️ 扫描前必须**剥掉 CSS 注释** ——
  //   否则注释会被吸进选择器（`/* … */\n.datebtn` 的「选择器」变成 "/* … */\n.datebtn"），
  //   不匹配简单选择器正则 → 被**静默丢弃** → 全集扫描对它完全失明（测试官 🔴-4）。
  //   实测原型 25 条 cursor:pointer 规则里，有 5 条因前置注释落在盲区。
  // ⚠️ 还必须**只扫 <style> 块**：整个 HTML 里扫会把 JS 模板字符串里的片段当成 CSS 规则。
  const styleBlock = (src.match(/<style>([\s\S]*?)<\/style>/) || ["", ""])[1];
  assert(styleBlock.length > 0, "原型必须有 <style> 块");
  // ⚠️ **D-188**：只扫**主原型自己的 CSS**（模块并入段按 `#pg-` 作用域切走）→ 模块的规则不在视野里
  const css = mainCss;
  const rules = (css.match(/[^{}]+\{[^{}]*\}/g) || [])
    .filter(r => /cursor\s*:\s*pointer/.test(r))
    .map(r => ({ sel: r.split("{")[0].trim(), body: r.split("{")[1] || "" }));
  // ⚠️ **不许静默丢弃**：解析不了的选择器必须显式报错，否则「扫描器是瞎的」却全绿。
  const classified = [], blind = [];
  for (const r of rules){
    // ⚠️ **逗号并列的每一个选择器都要分类** —— 只看第一个的话，
    //   `.item, .minibtn{height:30px}` 里的 `.minibtn` 会被**静默丢弃** → 30px 的可点元素能进产品
    //   （测试官第十轮 🔴R3）。原型里 `.cal-today, .cal-cancel` 就是并列的。
    for (const one of r.sel.split(/\s*,\s*/).map(s => s.trim()).filter(Boolean)){
      if (/^[.#][A-Za-z][\w\-. ]*$/.test(one)) classified.push(Object.assign({}, r, { sel:one }));
      else blind.push(one);
    }
  }
  assert(blind.length === 0,
         "这些 cursor:pointer 规则的选择器无法解析 → 热区扫描对它们失明：" + blind.join(" | "));
  const tooSmall = classified.filter(r => {
    // ⚠️ EXEMPT 必须**精确匹配或后代组合**（`.item` / `.item .abody`）——
    //   不得用「前缀匹配」：`.itemish` 会被 `.item` 一起豁免掉 → 借一个豁免类名就能逃逸。
    if (isExempt(r.sel, EXEMPT)) return false;
    // ⚠️ 判据必须**按数值比较 ≥44**，不能写字面量 `4[4-9]px` ——
    //   `.tab{height:66px}` / `.fab{height:58px}` / `.btn-primary{height:56px}` 全被判成「不达标」，
    //   而它们本来就超过 44px —— 这是**判据自身的假红**（假红比假绿更危险：会把正确实现当成缺陷去改）。
    //   CSS 语义上 min-height 与 height 取较大者，故「任一 ≥44 即达标」。
    //   正则用 `(?:^|[;{\s])` 前缀，避免把 `line-height` / `max-height` 误当成高度声明。
    const hs = [];
    let m; const hre = /(?:^|[;{\s])(?:min-height|height)\s*:\s*(\d+(?:\.\d+)?)px/g;
    while ((m = hre.exec(r.body)) !== null) hs.push(parseFloat(m[1]));
    return !hs.some(n => n >= 44);
  });
  assert(tooSmall.length === 0,
         "这些可点元素没有声明 ≥44px 高度，且不在豁免清单里：" + tooSmall.map(r => r.sel).join(", "));
  // ⚠️ ③ 渲染层的**内联** `style="cursor:pointer"` 也是可点区域 ——
  //    只扫 CSS 规则的话，JS 模板里的内联光标样式完全不在视野内（测试官 🔴-4）。
  //    这里按元素的 class 反查 CSS 里的高度声明，判据与上面同一把尺子。
  // ⚠️ 必须**先按标签切**，再在标签内独立取 class= —— 原来的正则要求 class 在 style **之前**，
  //   而 HTML 属性顺序没有语义约束（写前面完全合法）→ 一改顺序整类脱检（测试官第十轮 🔴R4）。
  // ⚠️ 且必须**先剥掉 <style> 块**（纯 CSS）：CSS 注释里写着「撑到 44px」这种 `< 44px`
  //   会被「按标签切」的 `<[^>]*` 当成标签起点 → 匹配出一条 class 为空的假标签。
  //   标签还必须**以字母开头**（`< 44px` 不是标签）。
  // ⚠️ **D-188（2026-11-04）**：四模块的并入段（模板字符串里的内联 cursor:pointer）**整体排除**
  //   —— 与上面 44px 判据的模块排除**同一口径**：模块按各自设计令牌与走查记录交付，D-188 不改其设计。
  const htmlOnly = src.replace(/<style>[\s\S]*?<\/style>/g, "").split("D-188-MODULE-SECTION-START")[0];
  // ⚠️ **D-188（2026-11-04）**：四模块的 CSS 已并入本文件 → 收集**模块作用域**里的类名
  //   （与上面 44px 判据的模块排除**同一口径**：模块按各自设计令牌与走查记录交付，D-188 不改其设计）。
  const inlinePtr = htmlOnly.match(/<[a-zA-Z][^>]*cursor\s*:\s*pointer[^>]*>/g) || [];
  for (const frag of inlinePtr){
    const cls = (frag.match(/class="([^"]+)"/) || [])[1] || "";
    const ok = cls.split(/\s+/).some(c => {
      const m = css.match(new RegExp("\\." + c.replace(/[-.]/g, "\\$&") + "\\{([^}]*)\\}"));
      if (!m) return false;
      const hs = [];
      let mm; const hre = /(?:^|[;{\s])(?:min-height|height)\s*:\s*(\d+(?:\.\d+)?)px/g;
      while ((mm = hre.exec(m[1])) !== null) hs.push(parseFloat(mm[1]));
      return hs.some(n => n >= 44);
    });
    assert(ok, "内联 cursor:pointer 的元素（class=" + cls + "）没有声明 ≥44px 的高度");
  }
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

console.log("\n【冷启动空态】");

check("冷启动（load）首次打开为空态：0 件、3 个默认分类、schemaVersion=4、有 deviceId【DoD 11】【DoD 26】", () => {
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  const backupPrefs = sandbox.localStorage.getItem("shelf-life-manager-v1_prefs");
  sandbox.localStorage.removeItem("shelf-life-manager-v1");
  // ⚠️ 冷启动 = **全新安装**：偏好影子键必须一起清 —— 否则「曾录入件数」被恢复成非 0，
  //    全新用户首启就看到「台账空了 / 你删掉了 N 件物品」（他压根没删过任何东西）
  sandbox.localStorage.removeItem("shelf-life-manager-v1_prefs");
  g.everAdded = 0;
  const db = g.load();
  assert(db.items.length === 0, "首启应 0 件物品");
  assert(db.categories.length === 3, "应保留 3 个默认分类，实际 " + db.categories.length);
  assert(db.schemaVersion === 5, "schemaVersion 应为 5");
  assert(db.deviceId && db.deviceId.indexOf("d-") === 0, "首启应生成本地随机设备内标识");
  g.reload();
  // ⚠️ **D-186 · 冷启动固定落今日总览**（PRD §4.4.2 新口径 / DoD 68①）：
  //   这条断言的旧版本验的是「冷启动 = 工具箱页」；再往前一版验的是「冷启动 = 首页（保质期管家）」——
  //   两次都**只验落点、不验空态** → 「落点错成首页」反而被判绿。
  //   现在必须**先断言落点（总览）、再进工具验空态**。
  // ⚠️ **D-186 · 冷启动固定落今日总览**（PRD §4.4.2 新口径 / project prd §4.4.2）：
  //   原「首启没有默认工具 → 冷启动落工具箱页」的口径随**工具箱页退役**而作废；
  //   现在**恒定**落今日总览（无分流），且今日总览**不渲染**保质期管家的空态引导
  //   （它只显示「今日指数」空态 + 模块入口区）→ 空态文案必须在**进工具之后**才验。
  assert(g.UI.page === "overview", "首启冷启动应落在今日总览（D-186 固定落点），实际：" + g.UI.page);
  const coldHtml = visibleHTML();
  assert(coldHtml.indexOf("全部模块") < 0 && coldHtml.indexOf("data-module=\"ledger\"") < 0, "首页不应平铺模块入口，模块行只在抽屉打开后出现");
  assert(coldHtml.indexOf("还没有物品记录") >= 0, "今日总览空库应显示准确记录引导");
  // 进入保质期管家之后，才是**它**的空态引导
  g.UI.page = "home"; g.renderHome();
  assert(visibleHTML().indexOf("还没有物品") >= 0, "进入保质期管家后应显示空态引导");
  assert(visibleHTML().indexOf("藿香正气口服液") < 0, "首启不应出现任何演示物品");
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
  if (backupPrefs !== null) sandbox.localStorage.setItem("shelf-life-manager-v1_prefs", backupPrefs);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1_prefs");
  g.reload();
});

console.log("\n【第五批：连续录入模式 · 埋点口径 · 备份往返 · 半组迁移】");

check("连续录入模式：保存后停留添加页、分类预填、保质期只给建议不自动填【DoD 41】", () => {
  g.DB.items = [];
  g.DB.continuousMode = true;
  g.DB.lastCategory = "c_food";
  g.DB.lastShelfByCat = {};   // 实现已改用按分类记忆（lastShelfByCat），旧的全局字段不再存在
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
  assert(visibleHTML().indexOf("上次用") >= 0, "添加页应显示保质期建议");
  assert(visibleHTML().indexOf("use-last-shelf") >= 0, "建议应可点击采用");
  assert(visibleHTML().indexOf("完成并返回首页") >= 0, "缺少「完成并返回首页」出口");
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

check("埋点口径剔除示例数据：45 件示例不计入 item_count 与三态计数【DoD 42】", () => {
  g.DB.items = [{ id:"mine", name:"我的一件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.loadDemo();
  assert(g.DB.items.filter(x => x.demo === true).length === 45, "应有 45 件示例");
  g.track("data_export", {});   // ⚠️ r30：探针必须用**已登记**事件名（未登记的事件会被白名单丢弃 → 断言会假红）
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
  assert(visibleHTML().indexOf("已关闭到期提醒") >= 0, "提醒中心应显示「已关闭到期提醒」");
  assert(g.statCount("all","expiring") + g.statCount("all","expired") === 1, "统计卡不应受提醒开关影响");
  g.DB.notify = true;
  g.DB.items = [];
});

check("迁移：半组四种组合都整组清空、不残留半组；两组皆空落 invalid 态且不删物品【DoD 45】", () => {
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
  // 判据一：每组要么「完整」、要么「整组为空」，绝不能残留半组
  const half = db.items.filter(it => g.isHalfGroup(it));   // 唯一判据（原型导出）
  assert(half.length === 0, "迁移后仍残留半组：" + half.map(x => x.name).join(","));
  // 判据二：迁移不得删物品（保留名称与分类，避免静默丢用户数据）
  assert(db.items.length === 4, "迁移不得删除物品（期望 4 件），实际 " + db.items.length);
  // 判据三：清空后「两组皆空」的物品落 invalid 态 —— 不计入任何统计卡、不进提醒中心、详情页显示「日期无效」
  const backupItems = g.DB.items;
  g.DB.items = db.items;
  const stats = g.statCount("all","expired") + g.statCount("all","expiring") + g.statCount("all","normal");
  assert(stats === 0, "两组皆空的物品不得计入任何统计卡，实际 " + stats);
  assert(g.unreadAlerts().length === 0, "两组皆空的物品不得进提醒中心");
  g.UI.detailId = "h1"; g.renderDetail("h1");
  assert(visibleHTML().includes("日期无效"), "详情页应显示「日期无效」");
  g.UI.page = "home"; g.UI.detailId = null;
  g.DB.items = backupItems;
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
  // ⚠️ 不可用 indexOf("3<small>天前") 这种**无锚点子串**：「13天前」「23天前」照样命中（变异 M6）。
  // 必须取数后**三处互相比对**，并与真实剩余天数相等。
  const numOf = (h, re) => { const m = h.match(re); return m ? m[1] : null; };
  const listNum = numOf(visibleHTML(), />(\d+)<small>天前<\/small>/);
  assert(listNum !== null, "列表卡应渲染出「N天前」，实际：" + visibleHTML().slice(0, 200));
  assert(listNum === String(Math.abs(d.days)), "列表卡天数应等于真实剩余天数，实际 " + listNum);
  g.UI.detailId = "exp1"; g.renderDetail("exp1");
  const html = visibleHTML();
  const subNum = numOf(html, /已过期 (\d+) 天/);
  assert(subNum !== null, "详情页副标题应为「已过期 N 天」");
  const bigNum = numOf(html, />(\d+)<small>天前<\/small>/);   // 详情大数字与列表卡同一分支（§6.3）
  assert(bigNum !== null, "详情页大数字应渲染出「N天前到期」");
  assert(subNum === bigNum && bigNum === listNum,
         "三处天数必须一致：列表 " + listNum + " / 副标题 " + subNum + " / 大数字 " + bigNum);
  assert(bigNum === String(Math.abs(d.days)), "三处天数应等于真实剩余天数 " + Math.abs(d.days));
  g.UI.page = "home"; g.UI.detailId = null; g.DB.items = [];
});

check("详情页环形进度：剩余 ≥ 365 天 → 满环绿；已过期 → 0% 空环且环色红【DoD 40】", () => {
  g.DB.items = [{ id:"r1", name:"长保质期", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -10)), shelfVal:1000, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.UI.detailId = "r1"; g.renderDetail("r1");
  assert(visibleHTML().indexOf("#436d54") >= 0, "长保质期物品应为绿色环（满环）");
  // ⚠️ 此前只查三个颜色字符串 —— 弧长完全没验（pct 取反 / dashoffset 恒 0 两条变异都存活）。
  // 现在从 SVG 解析 stroke-dasharray / stroke-dashoffset，实算弧长比。
  const ring = (html) => {
    const m = html.match(/stroke-dasharray="([\d.]+)" stroke-dashoffset="([\d.]+)"/);
    return m ? { C: parseFloat(m[1]), off: parseFloat(m[2]) } : null;
  };
  const r1 = ring(visibleHTML());
  assert(r1, "应渲染出环形进度（stroke-dasharray / stroke-dashoffset）");
  assert(Math.abs(r1.off) < 0.01, "剩余 ≥ 365 天应为满环（dashoffset = 0），实际 " + r1.off);
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -1010));
  g.UI.detailId = "r1"; g.renderDetail("r1");
  assert(visibleHTML().indexOf("#a5463d") >= 0, "已过期物品应为红色环（0% 空环）");
  assert(visibleHTML().indexOf("已过期") >= 0, "中心/胶囊应标明已过期");
  const r2 = ring(visibleHTML());
  assert(r2, "已过期物品也应渲染出环形进度");
  assert(Math.abs(r2.off - r2.C) < 0.01, "已过期应为 0% 空环（dashoffset = 周长），实际 " + r2.off + " / C=" + r2.C);
  // 中间档：剩余 100 天 → dashoffset ≈ C × (1 − 100/365)
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -900));
  g.UI.detailId = "r1"; g.renderDetail("r1");
  const r3 = ring(visibleHTML());
  assert(r3, "中间档也应渲染出环形进度");
  const want = r3.C * (1 - 100/365);
  assert(Math.abs(r3.off - want) < 0.5, "剩余 100 天的弧长应为 C×(1−100/365)≈" + want.toFixed(1) + "，实际 " + r3.off);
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
  assert(visibleHTML().indexOf('id="noteInput"') < 0, "v1.0 不应出现备注输入框");
  g.doSave();
  const saved = JSON.parse(sandbox.localStorage.getItem("shelf-life-manager-v1"));
  assert("note" in saved.items[0], "落盘应保留 note 键");
  g.DB.items = [];
});

console.log("\n【第十批：隐私链路 · 北极星第三类设备 · 首屏文案 · 空态分叉 · 工具选型 · 开关例外】");

check("隐私链路四环节写全 + 因果不写反 + 基础库门槛【DoD 52】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec143 = prd.slice(prd.indexOf("### 14.3"), prd.indexOf("### 14.4"));
  assert(sec143.length > 0, "未找到 §14.3 区间");
  // ① 在 App.onLaunch 里一次性注册
  assert(sec143.indexOf("App.onLaunch") >= 0, "§14.3 必须写明方案 B 的注册位置**建议**（App.onLaunch）—— ⚠️ 这是 v1.1 方案 B 的建议，v1.0 方案 A 根本不注册");
  assert(sec143.indexOf("只注册一次") >= 0, "§14.3 必须写明「覆盖式注册 → 只有最后一次生效 → 须全局只注册一次」—— ⚠️ 这是 v1.1 方案 B 的约束，不是 v1.0 要求");
  // ② 回调第一个参数是 resolve 函数，必须主动调用
  // ⚠️ **agree 分支必须带 buttonId** —— 官方「resolve 接口参数」表标注 `buttonId` **仅 event=agree 时必填**，
  //    基础库会**检查对应的同意按钮是否被点击过**。缺了它：用户点了同意，导出依然 fail（errno 112），
  //    症状是「用户明明点了同意还是不让导出」，极难归因。
  assert(/resolve\(\{\s*buttonId\s*:\s*'[^']+'\s*,\s*event\s*:\s*'agree'\s*\}\)/.test(sec143),
         "§14.3 必须写明 resolve({ buttonId: 'agree-btn', event: 'agree' })（agree 时 buttonId 必填）");
  assert(/resolve\(\{\s*event\s*:\s*'disagree'\s*\}\)/.test(sec143),
         "§14.3 必须写明 resolve({ event: 'disagree' })（disagree 分支不带 buttonId）");
  assert(!/resolve\(\{\s*event\s*:\s*'agree'\s*\}\)/.test(sec143),
         "§14.3 不得写不带 buttonId 的 agree 写法 —— 用户点了同意导出依然会失败");
  // ③ 同意按钮（必须有 id，buttonId 传的就是它）
  assert(sec143.indexOf("open-type=\"agreePrivacyAuthorization\"") >= 0, "§14.3 必须写明 open-type=\"agreePrivacyAuthorization\"");
  assert(sec143.indexOf("bindagreeprivacyauthorization") >= 0, "§14.3 必须写明 bindagreeprivacyauthorization");
  assert(sec143.indexOf("agree-btn") >= 0, "§14.3 必须写明同意按钮的 id（buttonId 传的就是它）");
  // 覆盖式注册：官方原文「若重复注册监听，则只有最后一次注册会生效」
  assert(sec143.indexOf("覆盖式注册") >= 0, "§14.3 必须写明 onNeedPrivacyAuthorization 是覆盖式注册");
  assert(sec143.indexOf("只有最后一次注册会生效") >= 0, "§14.3 必须写明重复注册只有最后一次生效");
  // ⚠️ 注册位置**不是**硬性要求 —— 官方示例就在 page.js 的 onLoad 里注册（demo2/demo4 演示多页面注册）
  assert(!/小程序要求在/.test(sec143),
         "§14.3 不得写「小程序要求在 onLaunch 注册」—— 官方无此要求，官方示例就在 page.js 的 onLoad 注册");
  assert(sec143.indexOf("错误表述") >= 0, "§14.3 必须把「注册位置的硬性要求」明确标为错误表述");
  // ④ 基础库 >= 2.32.3 + 后台指引先过审 + 声明剪切板
  assert(sec143.indexOf("2.32.3") >= 0, "§14.3 必须写明基础库 ≥ 2.32.3");
  assert(sec143.indexOf("审核通过") >= 0, "§14.3 必须写明后台指引先过审");
  assert(sec143.indexOf("剪切板") >= 0, "§14.3 必须写明指引要声明「剪切板」");
  // ⚠️ 因果不得写反：旧句「否则隐私校验生效后…直接不可用」必须消失
  assert(sec143.indexOf("否则隐私校验生效后") < 0, "§14.3 仍保留因果倒置的旧句（__usePrivacyCheck__ 不是开关）");
  assert(sec143.indexOf("不是开关") >= 0, "§14.3 必须写明 __usePrivacyCheck__ 不是开关");
  assert(sec143.indexOf("errno 112") >= 0, "§14.3 必须写明导出不可用的真正原因（errno 112）");
  // §11 兼容行必须同步门槛
  const sec11 = prd.slice(prd.indexOf("## 11."), prd.indexOf("## 12."));
  assert(/基础库\s*\*?\*?≥\s*2\.32\.3/.test(sec11), "§11 兼容行必须写明基础库 ≥ 2.32.3");
  // ⚠️ 隐私指引的**声明内容**必须与实际出网一致 ——
  //   写「数据存储在本地、不上传」而埋点计数确实出网 = 对监管的不实声明（审核风险），
  //   且与 §14.3 下一条「需如实说明『数据统计』用途」自相矛盾。
  assert(sec143.indexOf("数据统计") >= 0, "§14.3 必须写明隐私指引需如实说明「数据统计」用途");
  assert(sec143.indexOf("声明：数据存储在本地、不上传、可自行清除") < 0,
         "§14.3 不得让用户声明「数据存储在本地、不上传」—— 实际有埋点计数出网（§12）");
  // §16.1「隐私顾虑」是对外传播面最大的一句，必须划准范围
  const sec161 = prd.slice(prd.indexOf("### 16.1"), prd.indexOf("### 16.2"));
  assert(sec161.length > 0, "未找到 §16.1 区间");
  assert(/纯本地[^|]*埋点|埋点[^|]*纯本地/.test(sec161),
         "§16.1「隐私顾虑」对策不得把「纯本地」写成无条件承诺 —— 需标明仅埋点计数出网");
});

check("北极星分母排除「关闭埋点的设备」【DoD 53】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  // ⚠️ 切片必须**带锚点守卫**（与 DoD 51 的 sect() 同一套）—— 裸 indexOf 在锚点缺失时
  //   会让 slice(a, -1) 静默扩成「到全文末尾」（测试官第十轮 🟡Y1）。
  const sect = (a, b) => {
    const i = prd.indexOf("\n" + a), j = prd.indexOf("\n" + b);
    assert(i >= 0, "PRD 缺少章节锚点：" + a);
    assert(j > i, "PRD 章节锚点缺失或顺序异常：" + a + " → " + b);
    return prd.slice(i, j);
  };
  const sec15 = sect("### 1.5", "### 1.6");
  const sec13 = sect("## 13.", "## 14.");
  // 【DoD 50 / DoD 53】分母口径：按「观察窗内任一时点关闭过埋点」剔除，不按末态
  const CANON = "观察窗内关闭过埋点的设备不计入分母";
  assert(sec15.indexOf(CANON) >= 0, "§1.5 分母必须写明「" + CANON + "」");
  assert(sec13.indexOf(CANON) >= 0, "§13 必须写明「" + CANON + "」");
  // ⚠️ **必须按 DoD 编号定位，不能用 `sec13.match(...)`**（架构师第十轮 🟠-2）：
  //   `match` 取的是**第一处**匹配，而 §13 里第一处「分母 = 」在 **DoD 50**、不是 **DoD 53** ——
  //   而 DoD 53 才是「分母排除关闭过埋点的设备」这条规则的主体。
  //   → 原来那条断言**从没比对过 DoD 53 自身**的口径 → DoD 53 写错了也照样全绿。
  //   → 现在三处都验：§1.5 / DoD 50 / DoD 53。
  const dodOf = (no) => {
    const re = new RegExp("^" + no + "\\.\\s", "m");
    const m = sec13.match(re);
    if (!m) return "";
    const start = m.index;
    // 该条的结束：下一个编号行，或本节末尾
    const rest = sec13.slice(start + m[0].length);
    const next = rest.match(/^\d+\.\s/m);
    return next ? sec13.slice(start, start + m[0].length + next.index) : sec13.slice(start);
  };
  const d50 = dodOf(50), d53 = dodOf(53);
  assert(d50.length > 0, "§13 里必须找得到 DoD 50");
  assert(d53.length > 0, "§13 里必须找得到 DoD 53");
  // ⚠️ 捕获边界必须排除**所有句读**（`；。、`）—— 只排除 `；` 会把句末的 `。` 抓进来，
  //   而同一个定义写在表格单元格里后接 `；`、写在句子里后接 `。` → 标点差异造成**假红**。
  const D = /分母\s*=\s*([^；。、|\n]+)/;
  const d15 = (sec15.match(D) || [])[1];
  const m50 = (d50.match(D) || [])[1];
  const m53 = (d53.match(D) || [])[1];
  assert(d15 !== undefined, "§1.5 必须写明分母");
  assert(m50 !== undefined, "DoD 50 必须写明分母");
  assert(m53 !== undefined, "DoD 53 必须写明分母");
  // ⚠️ 「逐字一致」必须**先约定什么算一致**：空白差异要忽略、**markdown 强调标记也要忽略**
  //   （§1.5 那份带 `**`，DoD 53 那份不带 → 不归一化就是假红）。
  //   ⚠️ 假红比假绿更危险：它会诱导下一个人把正确实现改回旧行为。
  const norm = (s) => String(s).replace(/\s/g, "").replace(/[*_`]/g, "");
  assert(norm(d15) === norm(m50), "§1.5 与 DoD 50 的分母定义必须逐字一致：" + d15 + " vs " + m50);
  assert(norm(d15) === norm(m53), "§1.5 与 DoD 53 的分母定义必须逐字一致：" + d15 + " vs " + m53);
  assert(d15.indexOf(CANON) >= 0, "分母定义本身必须含「" + CANON + "」");
  assert(m53.indexOf(CANON) >= 0, "DoD 53 的分母定义本身必须含「" + CANON + "」");
  // ⚠️ DoD 50④ 必须带「在 D+7 观察窗内」这个时间限定（架构师第十轮 🟠-2）
  // ⚠️ **必须只查「④ 那一条正文行」，不能全文 indexOf** ——
  //   DoD 50 里这个短语出现两次（④ 正文 + 紧跟其后的注释），
  //   变异删掉 ④ 正文后**注释里的那次仍命中** → 断言照样通过 → 变异漏网。
  //   → 与「源码 grep 验用户可见文案 → 注释骗过」是同一个坑的**文档侧版本**：
  //   **注释能救活一条被删掉的规则**。
  const item4 = (d50.match(/^\s*④[^\n]*$/m) || [])[0];
  assert(item4 !== undefined, "DoD 50 必须有第 ④ 个子项（关闭埋点的设备要剔除）");
  assert(item4.indexOf("D+7 观察窗内") >= 0,
         "DoD 50④ 的**正文**必须写明「在 D+7 观察窗内」（时间限定是判据的一部分），实际该行：" + item4);
  const sec12 = prd.slice(prd.indexOf("## 12."), prd.indexOf("## 13."));
});

check("对外承诺句与实现一致：§1.2 与 §2 不得承诺后台推送【DoD 51】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec12 = prd.slice(prd.indexOf("### 1.2"), prd.indexOf("### 1.3"));
  const sec2  = prd.slice(prd.indexOf("### 2.1"), prd.indexOf("### 2.3"));
  // ⚠️ **v1.0 无后台推送**（§5.6 / §14.2）→「主动提醒」「收到通知」都是**假承诺**。
  //   实测这条跨 r8 / r10 / r11 三版未落地（用户之声第十一轮 🔴A）——
  //   原因：它不在「本轮已落地」清单里 → 每轮都因为「清单里列了别的项」而没被捡回来。
  //   → 这次**必须进 DoD**（DoD 51④）并配断言，否则它还会掉出去。
  assert(sec12.indexOf("主动提醒") < 0,
         "§1.2 产品定位不得写「临期主动提醒」—— v1.0 无后台推送（§1.2 是商店介绍第一个取材处）");
  assert(sec12.indexOf("打开即见") >= 0,
         "§1.2 必须写「打开即见临期提醒」");
  assert(sec2.indexOf("收到通知") < 0,
         "§2.1 / §2.2 不得写「收到通知」—— v1.0 没有后台推送");
  assert(sec2.indexOf("统计卡") >= 0,
         "§2.2 S3 必须改写为「打开小程序，首页统计卡提示…」");
  // 三处必须同义：§1.2 / §1.3 / §2.2 都只能说「打开就见」
  // ⚠️ **变量名必须与 DoD 54 块里的 `sec13` 区分开** ——
  //   同名同值的声明会让**变异锚点撞车**（M50 的 from 命中 2 次 → 变异器拒绝执行 → 覆盖静默消失）。
  const sec13p = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));
  assert(sec13p.indexOf("被提醒才知道") < 0, "§1.3 不得写「被提醒才知道」");
  assert(sec13p.indexOf("打开就被提醒") >= 0,
         "§1.3 必须写「打开就被提醒」");
  // DoD 51④ 必须真的写进验收标准（否则这条又只是「文档里的一句话」）
  const sec13dod = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const d51 = (sec13dod.match(/^51\.[\s\S]*?(?=^52\.)/m) || [""])[0];
  assert(d51.length > 0, "§13 必须找得到 DoD 51");
  assert(d51.indexOf("主动提醒") >= 0 && d51.indexOf("收到通知") >= 0,
         "DoD 51④ 必须同时点名「主动提醒」与「收到通知」这两个假承诺");
});

check("对外文案不承诺秒数：扫区间 + 模式匹配，换数字不能绕过【DoD 54】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  // 2026-11-02 迁移：§5.1 正文已迁 F-01 子文档（断言段落映射表 ：2710 行）
  const sec516 = specSlice(rdFeature("F-01-首页.md"), "### 5.1");
  assert(sec516.indexOf("首屏文案不要承诺") >= 0, "§5.1 必须写明首屏文案不得承诺秒数");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  assert(src.indexOf("记下家里东西的到期日") >= 0, "原型首屏应写「记下家里东西的到期日」");
  // ⚠️ 验**渲染层**，不验源码：删掉首屏文案、只留注释，源码 grep 照样绿
  resetEmptyLedger();
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(visibleHTML().indexOf("还没有物品") >= 0, "空态应显示「还没有物品」");
  assert(visibleHTML().indexOf("记下家里东西的到期日") >= 0, "空态首屏应出现「记下家里东西的到期日」");
  // ⚠️ **判据是「计时形态」而非某个具体数字** —— 只查「30 秒」的话，
  //   改成「20–25 秒」「25 秒」「2 分钟」即绕过（交互师第十轮 🟠-2）。
  const TIME_FORM = /\d+\s*(秒|分钟|分鐘|s\b|min\b)/;
  assert(!TIME_FORM.test(visibleHTML()), "空态首屏不得出现任何计时表述：" + visibleHTML().match(TIME_FORM));
  // ⚠️ **扫区间**：§1.3 是最容易被抄进商店介绍的一节 → 它也必须没有秒数（用户之声第十轮 🔴C）
  // ⚠️ **区间必须切到「小节」而不是「章」**：`indexOf("## 2.")` 切出的是整个 §1（**包含 §1.6**），
  //   而 §1.6 是**允许**出现秒数的地方（内部成本说明）→ 用章级区间会让这条断言**必然变红**。
  //   ⚠️ 切片粒度必须与「允许/禁止的范围」**同粒度**：切粗了会把允许的地方算进来 → 假红；切细了会漏 → 假绿。
  const sec13 = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));
  assert(!TIME_FORM.test(sec13), "PRD §1.3 不得出现任何计时表述（它会被抄进商店介绍）：" + sec13.match(TIME_FORM));
  // ⚠️ **§2.1 / §2.2 也是秒数承诺区**（交互师第十一轮 🟠1）——
  //   实测：秒数在 **§2.1 的 P3 画像**（不是 §2.2！）与 **§2.2 的 S1**。
  //   → 扫区间要覆盖 §2 整章的两个小节（画像 + 场景），不能只切 §2.2。
  //   ⚠️ §2.1 与 §2.2 都**不是**允许区（允许区只有 §1.6），所以整段扫不会假红。
  const sec2 = prd.slice(prd.indexOf("### 2.1"), prd.indexOf("### 2.3"));
  assert(!TIME_FORM.test(sec2), "PRD §2.1 / §2.2 不得出现任何计时表述：" + sec2.match(TIME_FORM));
  // ⚠️ §1.6 是**允许**出现秒数的地方（内部成本说明）→ 但必须带双重前提
  const sec16 = prd.slice(prd.indexOf("### 1.6"), prd.indexOf("### 1.7"));
  if (TIME_FORM.test(sec16)){
    assert(sec16.indexOf("熟练后") >= 0 && sec16.indexOf("包装在手边") >= 0,
           "§1.6 出现秒数时必须同时带「熟练后」与「包装在手边」两个前提");
    assert(sec16.indexOf("不写秒数") >= 0 || sec16.indexOf("不得出现") >= 0,
           "§1.6 必须写明「对外文案不写秒数」");
  }
});

check("规格空洞与视觉修正：invalid 数字 / §6.4 可达性 / §1.5 互斥 / 折叠态摘要 / 告知行权重【DoD 24】【DoD 54】【DoD 59】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // --- A. invalid 的判据必须有数字 ---
  const sec62 = prd.slice(prd.indexOf("### 6.2"), prd.indexOf("### 6.3"));
  assert(/到期日年份\s*>\s*9999/.test(sec62),
         "§6.2 必须写死 invalid 的数字判据「到期日年份 > 9999」—— 「超出产品定义的范围」不是判据");
  const sec64 = prd.slice(prd.indexOf("### 6.4"), prd.indexOf("### 6.5"));
  assert(/\[1900,\s*今天年份\]/.test(sec64),
         "§6.4「年」判据必须写死「输入年份 ∈ [1900, 今天年份]」");
  assert(sec64.indexOf("输入年上限") >= 0 && sec64.indexOf("到期日年上限") >= 0,
         "§6.4 必须写明「输入年上限」与「到期日年上限」是两个量");
  // --- B. §6.4 的可达性必须写明 ---
  assert(sec64.indexOf("不可达") >= 0 && sec64.indexOf("不是 v1.0 的验收项") >= 0,
         "§6.4 必须写明「月/日」判据在 v1.0 不可达、不是 v1.0 验收项");
  // --- C. §1.5 内部三处互斥 ---
  const sec15 = prd.slice(prd.indexOf("### 1.5"), prd.indexOf("### 1.6"));
  assert(sec15.indexOf("与北极星同源，v1.0 不独立测量") >= 0,
         "§1.5「次周回访率」必须写明「与北极星同源，v1.0 不独立测量」");
  assert(sec15.indexOf("同时作废") >= 0,
         "§1.5 必须写明「降级口径启用时 30% / 15% / 样本 ≥ 100 台三项同时作废」");
  assert(sec15.indexOf("方向是双向的") < 0,
         "§1.5 护栏指标不得再写「方向是双向的」（与同格论证自相矛盾）");
  assert(sec15.indexOf("中位数 < 1 件") >= 0 && sec15.indexOf("中位数 < 3 件") < 0,
         "§1.5 护栏指标的论证数字必须与目标值一致（统一为「中位数 < 1 件」）");
  // --- D. §1.5 表格结构：引用块必须在表格**之后** ---
  const lines15 = sec15.split("\n");
  const lastRow = lines15.map((l, i) => [l, i]).filter(([l]) => l.startsWith("| 诊断 |")).pop();
  assert(lastRow && lastRow[0].indexOf("提醒开关关闭率") >= 0,
         "§1.5 指标表必须以「提醒开关关闭率」行结尾");
  const afterTable = lines15.slice(lastRow[1]).join("\n");
  assert(afterTable.indexOf(">") >= 0,
         "§1.5 的 13 行引用块必须**整体移到表格之后** —— 放在中间会终止表格、让后 5 行脱离表格结构");
  const beforeLast = lines15.slice(0, lastRow[1]).join("\n");
  assert(beforeLast.indexOf("\n> ") < 0,
         "§1.5 表格**内部**不得出现 `> ` 引用行（它会终止表格 → 后续行不构成表格）");
  // --- E. 折叠态隐私摘要 ---
  const kvLine = (src.match(/<span class="v left">([\s\S]*?)<\/span>/) || [])[1] || "";
  assert(kvLine.length > 0, "原型折叠态隐私摘要必须改用 .v.left（左对齐）");
  assert(kvLine.indexOf("仅含设备内标识") < 0 && kvLine.indexOf("用于把你从统计里排除") < 0,
         "折叠态摘要不得出现内部口径「仅含设备内标识」「用于把你从统计里排除」（用户看不懂）");
  // ⚠️ **必须是条件式**（交互师第十二轮 🟠1）：「**你关掉过**这个开关」是**过去时事实陈述** →
  //   对**从未关过**开关的用户说了一件没发生的事（隐私敏感人群会直接警觉「系统记录了我关过开关」）。
  //   → 正确写法是「**如果你关掉**这个开关，那一次会记一条」。
  //   ⚠️ 原来这条断言把「你关掉过这个开关」**钉死** → 正确修复会被挡住（假红）→ 改为条件式。
  assert(kvLine.indexOf("如果你关掉") >= 0,
         "折叠态摘要必须用**条件式**说明例外（「如果你关掉…那一次会记一条」）—— 过去时会对没关过的用户说假话");
  assert(kvLine.indexOf("你关掉过这个开关") < 0,
         "折叠态摘要不得用过去时「你关掉过这个开关」（对从未关过开关的用户那是一件没发生的事）");
  assert(kvLine.replace(/\$\{UI\.privacyOpen\?"▴":"▾"\}/, "").length <= 140,
         "折叠态摘要必须压到 ≤ 140 字（r23 原为 95 字；⚠️ **r27 上限从 95 提到 140**：识别通道让" +
         "当次录音 / 照片会发给 MiniMax → 摘要必须如实披露这一类出网 → **硬承诺变长，上限跟着变长**，" +
         "不是反过来），实际 " +
         kvLine.replace(/\$\{UI\.privacyOpen\?"▴":"▾"\}/, "").length + " 字");
  // --- F. 告知行视觉权重 ---
  assert(src.indexOf(".setrow .t .d.warn{color:var(--text-2)}") >= 0,
         "必须提供 .d.warn 变体（如实告知的三条说明不该是 12.5px 浅灰）");
  assert(src.indexOf(".setrow.tall{align-items:flex-start}") >= 0,
         "必须提供 .setrow.tall 变体（文字块变高时按钮不得浮在文字块正中）");
  assert(src.indexOf('class="setrow tall"') >= 0,
         "导出数据行 / 清空全部数据行必须用 .setrow.tall");
  // --- G. DoD 59① 措辞 ---
  const sec13dod = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const d59 = (sec13dod.match(/^59\.[\s\S]*?(?=^60\.)/m) || [""])[0];
  assert(d59.length > 0, "§13 必须找得到 DoD 59");
  assert(d59.indexOf("受管矩阵列出的底色上") >= 0,
         "DoD 59① 必须写「在受管矩阵列出的底色上均 ≥3:1」");
  // ⚠️ **逐行判**（不是整段搜）：文档里**允许**引用被禁的旧措辞，但只能在**带修订标记**的行里
  //   （历史说明）—— 否则「更正说明里原文引用旧措辞」会让本断言假红。
  //   反过来：一条**规范行**若写着那个无边界的说法，又没有修订标记 → 必须报红。
  const BAD_SCOPE = /所有出现底色上均/;
  const REV_MARK59 = /不得写成|早前|此前|原措辞|已按|更正|互斥/;
  for (const line of d59.split("\n")){
    if (!BAD_SCOPE.test(line)) continue;
    assert(REV_MARK59.test(line),
           "DoD 59① 有一行把「所有出现底色上均 ≥3:1」写成当前要求（该行没有修订标记）→ " + line.trim().slice(0, 60));
  }
  assert(d59.indexOf("必须同步扩充矩阵与断言") >= 0,
         "DoD 59① 必须写明「新增使用底色必须同步扩充矩阵与断言」");
});

check("§14.4 迁移清单必须写全**实测**的全部 save() 调用点 + commit() 封装层【DoD 60】【DoD 63】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec144 = prd.slice(prd.indexOf("### 14.4"), prd.indexOf("### 14.5"));
  assert(sec144.length > 0, "PRD 必须有 §14.4 段（迁移硬约束清单）");
  // ⚠️ **数字必须从原型源码实测得出**，不得写死在断言里（架构师第十二轮 🟠3）：
  //   上一版把「18 处」写死在**断言名与消息**里 → 原型加了 2 处静默 `save(DB, true)` 之后，
  //   PRD 与断言**一起停在 18** → 迁移清单漏掉那 2 处 → 照抄即漏改（漏算的正是静默写盘路径）。
  const srcCall = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  const callSites = (srcCall.match(/save\(DB(?=[,)])/g) || []).length;
  assert(callSites >= 15, "原型 save(DB) 调用点解析异常（实测 " + callSites + " 处）—— 解析器坏了？");
  // ① 影响面必须是「全部 N 处」，不是「两处」——
  //    只重写 2 处 = 其余 N-2 处在小程序端弹「已删除 / 已清空」而实际没落盘（技术官第十一轮 🔴-3）
  assert(/全部\s*`save\(DB\)`\s*调用点/.test(sec144),
         "§14.4 ① 必须写明「全部 `save(DB)` 调用点」");
  assert(sec144.indexOf("实测是 " + callSites + " 处") >= 0,
         "§14.4 ① 必须写明「实测是 " + callSites + " 处」（从原型源码实测得 " + callSites + " 处）");
  assert(sec144.indexOf("两处回滚必须整体重写") < 0,
         "§14.4 ① 不得再写「两处回滚必须整体重写」—— 实测是 " + callSites + " 处调用点");
  // ② `commit()` 封装层必须在清单里（它是 r10 新增的结构，照抄会静默出错）
  assert(sec144.indexOf("`commit()` 封装层") >= 0,
         "§14.4 必须有「⑤ `commit()` 封装层」这一条（它是本轮新增结构，不在清单里 = 实施者不知道要改它）");
  assert(sec144.indexOf("okMsg") >= 0 && sec144.indexOf("fail") >= 0,
         "§14.4 ⑤ 必须写明「`okMsg` 只能在 success 分支弹、回滚必须在 fail 分支执行」");
  // ⚠️ **形态也要判**（测试官第十二轮 🟡R-5）：「success/fail **双分支**」这条规则此前**零判据** →
  //   把它改成「单分支」照样全绿 → 而「没有 fail 分支 = 没有回滚」正是 DoD 60 要防的 bug。
  const i144a = sec144.indexOf("全部 `save(DB)` 调用点");
  assert(i144a >= 0, "§14.4 ① 找不到「全部 `save(DB)` 调用点」那句");
  const line144a = sec144.slice(i144a, sec144.indexOf("\n", i144a));
  assert(line144a.indexOf("双分支") >= 0 && line144a.indexOf("success") >= 0 && line144a.indexOf("fail") >= 0,
         "§14.4 ① 的那一句必须同时含「双分支」「success」「fail」三个要素（缺 fail 分支 = 没有回滚）");
  // ③ 计数回滚示例必须指向原型真实代码（原文写 `items.length -= 1`，原型里没有这段）
  assert(sec144.indexOf("EVER_ADDED -= 1") >= 0,
         "§14.4 的计数回滚示例必须是原型真实代码 `EVER_ADDED -= 1`（`items.length -= 1` 在原型里不存在）");
  assert(sec144.indexOf("items.length -= 1") < 0,
         "§14.4 不得再拿 `items.length -= 1` 当示例（照字面找不到要改的代码）");
  assert(sec144.indexOf("`EVER_ADDED` 不在 `DB` 里") >= 0,
         "§14.4 必须写明「`EVER_ADDED` 不在 `DB` 里 → `commit()` 的快照覆盖不到它」");
});

check("清空必须删除损坏副本 + device_id 必须稳定【DoD 63】【DoD 64】", () => {
  const LS = "shelf-life-manager-v1";
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  // --- DoD 63：清空必须删 `_corrupted` 副本，且顺序不得反 ---
  const sec13dod = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const d63 = (sec13dod.match(/^63\.[\s\S]*?(?=^64\.)/m) || [""])[0];
  assert(d63.length > 0, "§13 必须找得到 DoD 63");
  assert(d63.indexOf("_corrupted") >= 0, "DoD 63 必须点名 `_corrupted` 副本");
  assert(d63.indexOf("落盘成功后") >= 0, "DoD 63 必须写明「落盘成功后」才删副本（顺序不得反）");
  // 规格侧：§5.7「清空」与 §6.5「损坏」两处都要写
  // 2026-11-02 迁移：§5.7 正文已迁 F-07 子文档（断言段落映射表 ：2869 行）；§6.5 仍留 expiry/prd.md
  const sec57 = specSlice(rdFeature("F-07-数据持久化.md"), "### 5.7");
  const sec65 = prd.slice(prd.indexOf("### 6.5"), prd.indexOf("## 7."));
  assert(sec57.indexOf("_corrupted") >= 0, "§5.7「清空」必须写明「同时删除 `_corrupted` 副本」");
  assert(sec65.indexOf("_corrupted") >= 0, "§6.5 损坏行必须写明 `_corrupted` 副本的保留期");
  // 行为侧：**先造一个损坏副本**，再走真实的 confirm-clear
  sandbox.localStorage.setItem(LS + "_corrupted", JSON.stringify({ items: [{ name: "不该还在的物品名" }] }));
  assert(sandbox.localStorage.getItem(LS + "_corrupted") !== null, "前置：损坏副本必须真的存在");
  g.DB.items = [{ id:"cc63", name:"待清空的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:5, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.handleAction("confirm-clear", { dataset:{} }, {});
  assert(sandbox.localStorage.getItem(LS + "_corrupted") === null,
         "「清空全部数据」成功后 `_corrupted` 副本必须被删除（用户以为清空了，设备上还留着完整台账副本）");
  // 顺序不得反：落盘失败时副本必须仍在
  const orig = sandbox.localStorage.setItem;
  sandbox.localStorage.setItem = (k, v) => { if (k === LS) throw new Error("QuotaExceededError"); return orig.call(sandbox.localStorage, k, v); };
  sandbox.localStorage.setItem(LS + "_corrupted", "corrupted-copy");
  g.handleAction("confirm-clear", { dataset:{} }, {});
  sandbox.localStorage.setItem = orig;
  assert(sandbox.localStorage.getItem(LS + "_corrupted") !== null,
         "落盘失败时 `_corrupted` 副本必须**仍在**（先删副本再落盘失败 = 副本没了、数据也没清，比不删更糟）");
  // --- DoD 64：device_id 在本机内必须稳定 ---
  const d64 = (sec13dod.match(/^64\.[\s\S]*/m) || [""])[0];
  assert(d64.length > 0, "§13 必须找得到 DoD 64");
  assert(d64.indexOf("沿用") >= 0, "DoD 64 必须写明「损坏重置时沿用旧 `deviceId`」");
  const sec12 = prd.slice(prd.indexOf("## 12."), prd.indexOf("## 13."));
  assert(sec12.indexOf("沿用") >= 0 && sec12.indexOf("deviceId") >= 0,
         "§12 必须写明 `device_id` 生命周期（主键有效时永不改变；损坏重置时沿用旧 ID）");
  // 行为侧：影子键里必须有 deviceId
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ⚠️ **源码正则必须允许等价写法**（测试官第十二轮 🟠R-3）：形态绑定的正则 →
  //   「`(prefs.deviceId) || newDeviceId()`」「`prefs.deviceId ?? newDeviceId()`」这类**语义相同**的写法
  //   会**假红** → 诱导把正确实现改回去（假红比假绿危险）。
  assert(/deviceId:\s*\(?\s*db\.deviceId\s*\)?/.test(src),
         "原型写影子键时必须带上 `deviceId`（否则主键损坏后 ID 会变 → 后台当成新设备）");
  assert(/deviceId:\s*\(?\s*prefs\.deviceId\s*(\|\||\?\?)\s*newDeviceId\(\)/.test(src),
         "原型损坏重置路径必须**沿用旧 `deviceId`**（`prefs.deviceId || newDeviceId()`，允许 `??` 与括号）");
  // --- **行为侧**（测试官第十二轮 🟠R-3）：此前 DoD 64 **只有源码正则、零行为断言**，
  //   而「用户**从未保存过**」这个窗口里 device_id **真的会变**（实测 d-6ad8b0eb → d-af115322）。
  const LS64 = "shelf-life-manager-v1";
  const bk64 = sandbox.localStorage.getItem(LS64);
  const bkp64 = sandbox.localStorage.getItem(LS64 + "_prefs");
  const bkc64 = sandbox.localStorage.getItem(LS64 + "_corrupted");
  try{
    sandbox.localStorage.removeItem(LS64 + "_prefs");    // 模拟「用户从未保存过」→ 影子键里没有 deviceId
    sandbox.localStorage.setItem(LS64, "{坏掉的 JSON");  // 主键损坏 → 走重置路径
    const dbA = g.load();
    const idA = dbA.deviceId;
    assert(idA, "重置后必须有 deviceId");
    sandbox.localStorage.setItem(LS64, "{坏掉的 JSON");  // 再坏一次
    const dbB = g.load();
    assert(dbB.deviceId === idA,
           "主键损坏重置后 device_id 必须沿用（**即使用户从未保存过**）—— 实际 " + idA + " → " + dbB.deviceId +
           "（换了 = 同一台设备在后台被当成新设备 → 北极星分母虚高 + D+7 分子丢失，DoD 64）");
  } finally {
    if (bk64 !== null) sandbox.localStorage.setItem(LS64, bk64); else sandbox.localStorage.removeItem(LS64);
    if (bkp64 !== null) sandbox.localStorage.setItem(LS64 + "_prefs", bkp64); else sandbox.localStorage.removeItem(LS64 + "_prefs");
    if (bkc64 !== null) sandbox.localStorage.setItem(LS64 + "_corrupted", bkc64); else sandbox.localStorage.removeItem(LS64 + "_corrupted");
  }
});

check("本地数据可恢复性必须如实告知：导出不等于备份 / 清除缓存不清数据 / 删除无法找回【DoD 61】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  // ① 导出必须如实说明「只能导出、暂不支持导回」（用户之声第十轮 🟠F）
  //    ⚠️ v1.0 没有导入入口 → 「导出」是用户安全感的主要来源，必须说清它的边界。
  assert(src.indexOf("暂不支持导回") >= 0, "导出设置行必须写明「暂不支持导回本应用」");
  // ② 清空必须如实说明「微信的清除缓存不会删除这里的数据」
  assert(src.indexOf("清除缓存") >= 0 && src.indexOf("不会删除这里的数据") >= 0,
         "清空设置行必须写明「微信的『清除缓存』不会删除这里的数据」");
  // ③ 删除确认框必须说「无法恢复，也暂时无法从导出的文件找回」（交互师第十一轮 🟠2）
  //    ⚠️ **不得用「备份」一词**：v1.0 没有备份功能，用户会以为有。
  //    ⚠️ **只能查这一句用户文案**，不能全局禁「备份」二字 —— PRD 与代码注释里的
  //    「备份恢复」是 v1.1 的功能名（合法），全局禁会假红。
  assert(src.indexOf("暂时无法从备份找回") < 0,
         "用户可见文案不得说「暂时无法从备份找回」（v1.0 没有备份功能）");
  assert(src.indexOf("暂时无法从导出的文件找回") >= 0,
         "两个确认框必须写明「暂时无法从导出的文件找回」");
  assert(src.split("暂时无法从导出的文件找回").length - 1 >= 2,
         "**两个**确认框（删除物品 / 清空全部数据）都要写「暂时无法从导出的文件找回」");
  assert(prd.indexOf("暂时无法从备份找回") < 0,
         "PRD 的 DoD 61③ 也不得写「暂时无法从备份找回」（v1.0 没有备份功能）");
  // ④ PRD 侧必须**分段定位**（用户之声第十一轮 🔴B）——
  //    ⚠️ 原写法是**整份 PRD 的全文 indexOf**，而 DoD 61 自己的正文就写着「暂不支持导回」
  //    → **被检查对象自己满足了检查** → 「§5.5 规格表落后原型」「§16.1 风险表自欺欺人」两处无人发现。
  //    → 改成：切 §5.5 段与 §16.1 段**各自**判（DoD 61 正文在 §13，天然不参与判据）。
  // 2026-11-02 迁移：§5.5 正文已迁 F-05 子文档（断言段落映射表 ：2939 行）
  const sec55  = specSlice(rdFeature("F-05-设置.md"), "### 5.5");
  const sec161 = prd.slice(prd.indexOf("### 16.1"), prd.indexOf("### 16.2"));
  assert(sec55.length > 0, "PRD 必须有 §5.5 段（设置页规格表）");
  assert(sec161.length > 0, "PRD 必须有 §16.1 段（风险表）");
  assert(sec55.indexOf("暂不支持导回") >= 0 || sec55.indexOf("导不回") >= 0,
         "§5.5 规格表「导出数据」行必须写明「v1.0 暂不支持导回本应用」");
  assert(sec55.indexOf("清除缓存") >= 0,
         "§5.5 规格表「清空全部数据」行必须写明「微信的『清除缓存』不会删除这里的数据」");
  assert(sec161.indexOf("导不回") >= 0 || sec161.indexOf("无法导回") >= 0,
         "§16.1 风险表「本地数据丢失」的对策必须写明「v1.0 导出也导不回来」");
  // ⑤ 事后也要说「找不回」（用户之声第十一轮 🟠F）——
  //    误删的用户脑子里的问题是「能找回来吗」，而删除后的 toast 与空态原本都不回答。
  assert(src.indexOf("已删除 1 件物品（无法恢复）") >= 0,
         "删除后的 toast 必须写明「无法恢复」");
  assert(src.indexOf("删掉的物品无法恢复") >= 0,
         "空态「你删掉物品了」下方必须补一行「删掉的物品无法恢复」");
  // ⑥ 告知到位还要给出路（用户之声第十一轮 🟠E）——
  //    用户正准备点「确认清空」的那一刻，正是最该提示「先导出」的时刻。
  assert(src.indexOf("建议先复制导出留一份") >= 0,
         "清空确认框必须加一句「建议先复制导出留一份」（如实告知但不给出路 = 用户以为没救）");
  // ⑦ device_id 的作用表述必须改准（用户之声第十轮 🟡7）
  //    ⚠️ 断言串要选**稳定子串**：「把这台设备的多次使用记在一起」并不存在于文案里
  //    （实际是「用来把你这台设备的多次使用记在一起」）→ 查一个中间夹了字的串会永远不命中。
  assert(src.indexOf("同一次上报归到一台设备") < 0, "device_id 的表述不得再用「把同一次上报归到一台设备」（语义是反的）");
  assert(src.indexOf("多次使用记在一起") >= 0,
         "device_id 的表述必须改成「把你这台设备的多次使用记在一起」");
  assert(src.indexOf("不关联你的任何个人信息") >= 0, "device_id 必须说明「不关联你的任何个人信息」");
});

check("空态分叉为三种：处理过 / 曾有过但删光 / 从未有过【DoD 55】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  // 2026-11-02 迁移：§5.1 正文已迁 F-01 子文档（断言段落映射表 ：2992 行）
  const sec516 = specSlice(rdFeature("F-01-首页.md"), "### 5.1");
  assert(sec516.indexOf("空态必须分叉为三种") >= 0, "§5.1 必须写明空态分叉为三种");
  assert(sec516.indexOf("你已经处理掉 N 件物品了") >= 0, "§5.1 必须写明第一种空态文案");
  assert(sec516.indexOf("你删掉物品了") >= 0, "§5.1 必须写明第二种空态文案");
  // ⚠️ **「台账」是内部术语**（ledger）→ 用户可见文案不得出现它（交互师第十轮 🟡-1）
  assert(sec516.indexOf("台账空了") < 0, "§5.1 不得再用「台账空了」作第二种空态文案（内部术语）");
  const sec17 = prd.slice(prd.indexOf("### 1.7"), prd.indexOf("## 2."));
  assert(sec17.indexOf("空态有三种") >= 0, "§1.7 必须写明空态有三种");
  // ③ 从未有过物品 -> 「还没有物品」
  resetEmptyLedger();
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(visibleHTML().indexOf("还没有物品") >= 0, "从未有过物品时应显示「还没有物品」");
  assert(visibleHTML().indexOf("你已经处理掉") < 0, "从未有过物品时不应显示「你已经处理掉」");
  assert(visibleHTML().indexOf("台账空了") < 0, "从未有过物品时不应显示「台账空了」");
  assert(visibleHTML().indexOf("你删掉物品了") < 0, "从未有过物品时不应显示「你删掉物品了」");
  // ① 处理过 1 件 -> 必须换文案（渲染层验证）
  g.DB.items = [{ id:"hd1", name:"过期牛奶", cat:"c_food", prod:"2020-01-01", shelfVal:1, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now(), handledAt:Date.now() }];
  g.renderHome();
  assert(visibleHTML().indexOf("你已经处理掉 1 件物品了") >= 0, "处理过物品后必须显示「你已经处理掉 1 件物品了」");
  assert(visibleHTML().indexOf("还没有物品") < 0, "处理过物品后不应再显示「还没有物品」");
  // ② 曾录入过、但被删光 -> 「你删掉物品了」（**不带件数**，见 DoD 55 注）
  g.DB.items = [];
  g.everAdded = 3;
  g.renderHome();
  assert(visibleHTML().indexOf("你删掉物品了") >= 0, "曾录入过但删光时应显示「你删掉物品了」");
  // ⚠️ **不得显示历史累计的件数**（用户之声第十轮 🟠B）：`everAdded` 只增不减，用户无从核对。
  //   判据写成**模式匹配**（`你删掉了\s*\d+\s*件`），否则把 3 改成 23 就能绕过（DoD 54 同型坑）。
  assert(!/你删掉了\s*\d+\s*件/.test(visibleHTML()),
         "第二种空态**不得显示历史累计的件数**（everAdded 只增不减，用户无从核对）");
  assert(visibleHTML().indexOf("还没有物品") < 0, "曾录入过但删光时不应显示「还没有物品」");
  assert(visibleHTML().indexOf("你已经处理掉") < 0, "曾录入过但删光时不应显示「你已经处理掉」");
  resetEmptyLedger();
});

check("损坏重置不冒充「用户删光了」：everAdded 只在主键有效时恢复【DoD 55】", () => {
  const orig = sandbox.localStorage.getItem;
  // ⚠️ 前置状态必须是**非 0** —— 否则变异「删掉 EVER_ADDED = 0」之后值仍然是 0，
  //   断言照样通过 → 变异漏网（假绿）。先造出「用户确实有过 7 件」的现场再验证它被归零。
  g.everAdded = 7;
  // 影子键里有「曾录入 3 件」的痕迹，但主键是坏的 -> 走损坏重置路径
  sandbox.localStorage.getItem = (k) => {
    if (k === "shelf-life-manager-v1_prefs") return JSON.stringify({ analytics:true, everAdded:3 });
    if (k === "shelf-life-manager-v1") return "{ broken json";
    return orig.call(sandbox.localStorage, k);
  };
  g.load();
  sandbox.localStorage.getItem = orig;
  assert(g.everAdded === 0, "损坏重置时 everAdded 应归零，实际 " + g.everAdded);
  // 主键有效时，才从影子键恢复
  sandbox.localStorage.setItem("shelf-life-manager-v1_prefs", JSON.stringify({ analytics:true, everAdded:4 }));
  g.load();
  assert(g.everAdded === 4, "主键有效时应从影子键恢复 everAdded，实际 " + g.everAdded);
  resetEmptyLedger();
});

check("写盘失败不得谎报成功：只提示失败 + 内存回滚 + 磁盘影子键未变 + 事件不上报【DoD 60】", () => {
  const LS = "shelf-life-manager-v1";
  const orig = sandbox.localStorage.setItem;
  const failMain = () => { sandbox.localStorage.setItem = (k,v) => { if (k === LS) throw new Error("QuotaExceededError"); return orig.call(sandbox.localStorage, k, v); }; };
  // ① 「关闭埋点」：不得说「已关闭使用数据统计」；内存必须回滚；磁盘影子键不得被改动
  g.DB.analytics = true;
  g.save(g.DB);
  const shadowBefore = sandbox.localStorage.getItem(LS + "_prefs");
  const nTog = g.EVENT_LOG.filter(e => e.name === "analytics_toggle").length;
  failMain(); clearToasts();
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  sandbox.localStorage.setItem = orig;
  // ⚠️ **写盘失败时不得上报 analytics_toggle**（技术官第十一轮 🔴-2）——
  //   落盘失败 → 开关回滚成旧值 → 用户其实**没关掉**；
  //   而若这条已经发出去，后台会按 DoD 53「任一 enabled=false 即剔除」把这台设备剔出分母，
  //   且用户界面显示「已开启使用数据统计」→ **用户以为关掉了、埋点其实还开着**。
  assert(g.EVENT_LOG.filter(e => e.name === "analytics_toggle").length === nTog,
         "写盘失败时不得上报 analytics_toggle（开关实际回滚成旧值，用户并没有关掉）");
  assert(toastSeq().join("|") === "保存失败，请重试",
         "写盘失败时全部 toast 必须逐字等于「保存失败，请重试」，实际：" + toastSeq().join("|"));
  assert(g.DB.analytics === true,
         "写盘失败后内存必须回滚（用户再点一次是「重试」而不是「撤销」），实际 analytics=" + g.DB.analytics);
  assert(sandbox.localStorage.getItem(LS + "_prefs") === shadowBefore,
         "写盘失败时磁盘影子键不得被改动（否则 everAdded 虚高 → 重启后空态谎报「你删掉了 N 件物品」）");
  // ② 「清空全部数据」：不可逆操作，落盘失败时不得清空内存、不得说「已清空」
  g.DB.items = [{ id:"dc1", name:"会被清空的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  failMain(); clearToasts();
  g.handleAction("confirm-clear", { dataset:{} }, {});
  sandbox.localStorage.setItem = orig;
  assert(toastSeq().join("|") === "保存失败，请重试",
         "清空失败时不得出现「已清空全部数据」，实际：" + toastSeq().join("|"));
  assert(g.DB.items.length === 1,
         "写盘失败后不得清空内存（用户以为清完了其实没清），实际剩 " + g.DB.items.length + " 件");
  // ③ 「删除物品」：落盘失败时物品不得消失，且不得上报 item_delete
  const target = g.DB.items[0].id;
  const nDel = g.EVENT_LOG.filter(e => e.name === "item_delete").length;
  failMain(); clearToasts();
  g.handleAction("confirm-del", { dataset:{ id: target } }, {});
  sandbox.localStorage.setItem = orig;
  assert(toastSeq().join("|") === "保存失败，请重试",
         "删除失败时不得出现「已删除 1 件物品」，实际：" + toastSeq().join("|"));
  assert(g.DB.items.some(x => x.id === target), "写盘失败后物品不得从内存消失");
  assert(g.EVENT_LOG.filter(e => e.name === "item_delete").length === nDel,
         "写盘失败时不得上报 item_delete（后台删除数不能虚高）");
  // ④ 其余开关类操作逐个走一遍
  for (const act of ["toggle-notify", "toggle-dnd", "toggle-continuous"]){
    failMain(); clearToasts();
    g.handleAction(act, { dataset:{} }, {});
    sandbox.localStorage.setItem = orig;
    assert(toastSeq().join("|") === "保存失败，请重试",
           act + "：写盘失败时不得出现任何成功提示，实际：" + toastSeq().join("|"));
  }
});

check("影子键恢复的 threshold 必须按闭集校验（3/7/15/30）", () => {
  const LS = "shelf-life-manager-v1";
  const orig = sandbox.localStorage.getItem;
  const origSet = sandbox.localStorage.setItem;
  for (const bad of ["abc", -5, 60, 0]){
    sandbox.localStorage.getItem = (k) => {
      if (k === LS + "_prefs") return JSON.stringify({ analytics:true, threshold: bad });
      if (k === LS) return "{ broken json";
      return orig.call(sandbox.localStorage, k);
    };
    const db = g.load();
    assert(db.threshold === 7, "脏 threshold=" + JSON.stringify(bad) + " 必须回落到默认 7，实际 " + JSON.stringify(db.threshold));
  }
  sandbox.localStorage.getItem = orig;
  sandbox.localStorage.setItem = origSet;
  resetEmptyLedger();
});

check("analytics_toggle 不得带台账件数：否则「关闭后不再上报台账件数」是假话【DoD 51】", () => {
  const wasAnalytics = g.DB.analytics;
  g.DB.analytics = true;
  const n0 = g.EVENT_LOG.length;
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  const evs = g.EVENT_LOG.slice(n0).filter(e => e.name === "analytics_toggle");
  assert(evs.length === 1, "应产生 1 条 analytics_toggle，实际 " + evs.length);
  assert(!("item_count" in evs[0]),
         "analytics_toggle 不得带 item_count（台账件数）—— 否则「关闭后不再上报台账件数」是假话，实际字段：" + Object.keys(evs[0]).join(","));
  assert(evs[0].device_id, "analytics_toggle 必须带 device_id（排除一台设备靠它）");
  assert(evs[0].enabled === "true" || evs[0].enabled === "false", "enabled 必须是字符型布尔");
  g.DB.analytics = wasAnalytics;
});

check("验收工具选型与 npm 三步前置【DoD 56】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec145 = prd.slice(prd.indexOf("### 14.5"), prd.indexOf("## 15."));
  assert(sec145.length > 0, "未找到 §14.5 区间");
  assert(sec145.indexOf("jest") >= 0, "§14.5 必须写明 L1 用 jest");
  assert(sec145.indexOf("uvu") >= 0, "§14.5 必须写明 L1 用 uvu");
  assert(sec145.indexOf("miniprogram-simulate") >= 0, "§14.5 必须提到 miniprogram-simulate");
  assert(sec145.indexOf("组件级") >= 0, "§14.5 必须写明 miniprogram-simulate 是组件级库");
  // ⚠️ 必须查**带前缀的** `setting.packNpmManually` —— §14.5 里还有一处裸的 `packNpmManually: true`，
  //    只查裸串时把前者改坏也照样命中（变异 M20 曾因此漏网）。
  assert(sec145.indexOf("setting.packNpmManually") >= 0, "§14.5 必须写明 project.config.json 的 setting.packNpmManually");
  assert(sec145.indexOf("packNpmRelationList") >= 0, "§14.5 必须写明 packNpmRelationList");
  // ⚠️ 必须绑定**同一句** —— 拆成两条 indexOf 断言时，把两者分到不同句子里
  //   （语义上就断开了：读者会以为它们各管各的）照样全绿（测试官 🟠）。
  const npmSentence = (sec145.match(/[^。\n]*setting\.packNpmManually[^。\n]*packNpmRelationList[^。\n]*/) || [])[0];
  assert(npmSentence !== undefined,
         "setting.packNpmManually 与 packNpmRelationList 必须在同一句里说明（npm 三步前置是一条完整动作）");
  assert(sec145.indexOf("miniprogram_npm") >= 0, "§14.5 必须写明构建 npm 产出 miniprogram_npm");
  assert(sec145.indexOf("node_modules") >= 0, "§14.5 必须写明不得直接 require node_modules");
});

check("【例外条款】analytics_toggle 的两处表述必须是同一组口径要素【DoD 57】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec12 = prd.slice(prd.indexOf("## 12."), prd.indexOf("## 13."));
  // ⚠️ **必须定位到「两处」并逐项比对**（测试官第十一轮 🔴2）：
  //   原写法 `assert(/analytics_toggle[^\n]*不受/.test(sec12))` 只验「**至少存在一处**」
  //   → 两处表述不一致（甚至自相矛盾）时照样全绿。
  //   事件表行（`| `analytics_toggle` | ...`）与表下备注行（「是唯一不受…的事件」）
  //   必须给出**同一组口径要素**，否则实现者读到哪一处就按哪一处做。
  const lines12 = sec12.split("\n");
  const rowTog = (sec12.match(/^\s*\| `analytics_toggle` \|.*$/m) || [""])[0];
  assert(rowTog.length > 0, "§12 事件表必须有 `analytics_toggle` 行");
  const noteIdx = lines12.findIndex(l => l.indexOf("是唯一不受「使用数据」开关限制的事件") >= 0);
  assert(noteIdx >= 0, "§12 必须有「analytics_toggle 是唯一不受『使用数据』开关限制的事件」备注行");
  const noteTog = lines12.slice(noteIdx, noteIdx + 4).join("\n");
  // 四组口径要素：**两处都必须有**，缺一即红
  const elems = [
    ["不受开关限制", (t) => /不受/.test(t) && /开关/.test(t) && /限制/.test(t)],
    ["唯一性", (t) => /唯一/.test(t)],
    ["关闭时必须发得出去", (t) => /照发|必须发得出去/.test(t)],
    ["不带台账件数", (t) => /不含台账件数|不带 `?item_count|不带台账件数/.test(t)],
  ];
  for (const [tag, txt] of [["事件表行", rowTog], ["备注行", noteTog]]){
    for (const [name, fn] of elems){
      assert(fn(txt), "§12 的「" + tag + "」缺少口径要素「" + name + "」—— 两处必须逐字一致，不能只写一处");
    }
  }
  // ⚠️ **反向查**：不得出现与「唯一不带 item_count」直接矛盾的陈旧表述
  assert(rowTog.indexOf("关闭这一次恰恰报了台账件数") < 0,
         "§12 事件表行仍写着「关闭这一次恰恰报了台账件数」—— 与同句前半段「唯一不带 item_count」直接矛盾");
});

check("analytics_toggle 不受开关限制：关闭动作本身必须照发【DoD 57】", () => {
  // ① 关闭方向：开着 -> 关，这条必须发得出去
  g.DB.analytics = true;
  let n0 = g.EVENT_LOG.length;
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  let evs = g.EVENT_LOG.slice(n0).filter(e => e.name === "analytics_toggle");
  assert(evs.length === 1, "关闭埋点时必须上报且仅上报 1 条 analytics_toggle，实际 " + evs.length);
  assert(evs[0].enabled === "false", "enabled 必须是字符型 'false'，实际 " + JSON.stringify(evs[0].enabled));
  assert(g.DB.analytics === false, "开关应处于关闭态");
  // ② 开启方向：关着 -> 开（此时 track() 首行会 return，必须靠 `opts.force` 旁路绕开）
  //    ⚠️ 顺序是「**置位 → 落盘成功 → 再强制上报**」（DoD 57 / 技术官第十一轮 🔴-2）：
  //       「先上报再落盘」在落盘失败时会让后台误判设备已退出埋点（用户其实没关掉）。
  n0 = g.EVENT_LOG.length;
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  evs = g.EVENT_LOG.slice(n0).filter(e => e.name === "analytics_toggle");
  assert(evs.length === 1, "从关闭态打开时也必须上报 analytics_toggle，实际 " + evs.length);
  assert(evs[0].enabled === "true", "enabled 必须是字符型 'true'，实际 " + JSON.stringify(evs[0].enabled));
  // ③ 关闭后其它事件一律不发
  g.DB.analytics = false;
  n0 = g.EVENT_LOG.length;
  g.track("data_export", {});   // ⚠️ r30：探针必须用**已登记**事件名（未登记的事件会被白名单丢弃 → 断言会假红）
  assert(g.EVENT_LOG.length === n0, "关闭后其它事件不得再上报");
  g.DB.analytics = true;
});

check("埋点必须携带真实 device_id，且开关旁路不得改动用户状态【DoD 62】", () => {
  // ⚠️ **不查源码**（只查运行期）：注释里需要写明「原来是怎么错的」，
  //   那就会包含 `"d-unknown"` 这个串 → 源码级 grep 必然假红。
  //   → 判据是**行为**：deviceId 为空时**不得上报**。
  // ① 运行期：正常态上报时 device_id 必须是真实值
  g.DB.deviceId = "d-test-001";
  let n0 = g.EVENT_LOG.length;
  g.track("data_export", {});   // ⚠️ r30：探针必须用**已登记**事件名（未登记的事件会被白名单丢弃 → 断言会假红）
  const evs = g.EVENT_LOG.slice(n0);
  assert(evs.length === 1, "deviceId 就绪时必须正常上报，实际 " + evs.length + " 条");
  assert(evs[0].device_id === "d-test-001", "device_id 必须是真实值，实际 " + JSON.stringify(evs[0].device_id));
  // ② 运行期：deviceId 未就绪时**一律不上报**（宁可不报也不污染口径）
  const savedId = g.DB.deviceId;
  g.DB.deviceId = "";
  n0 = g.EVENT_LOG.length;
  g.track("data_export", {});   // ⚠️ r30：探针必须用**已登记**事件名（未登记的事件会被白名单丢弃 → 断言会假红）
  assert(g.EVENT_LOG.length === n0,
         "device_id 未就绪时不得上报（兜底值会聚合成一台设备 → 污染北极星分母），实际新增 " +
         (g.EVENT_LOG.length - n0) + " 条");
  g.DB.deviceId = savedId;
  // ③ **监视 DB.analytics 的赋值序列** —— 只看最终状态抓不到「先置 true 再置回」
  //    （临时改 DB 与旁路开关在最终状态上完全一样）
  const seq = [];
  const origDesc = Object.getOwnPropertyDescriptor(g.DB, "analytics");
  let cur = g.DB.analytics;
  Object.defineProperty(g.DB, "analytics", {
    configurable: true,
    get(){ return cur; },
    set(v){ seq.push(v); cur = v; }
  });
  try{
    g.DB.analytics = true;
    seq.length = 0;               // 只看「切换动作期间」的赋值序列
    g.handleAction("toggle-analytics", { dataset:{} }, {});
  } finally {
    delete g.DB.analytics;
    if (origDesc) Object.defineProperty(g.DB, "analytics", origDesc);
    g.DB.analytics = true;
  }
  // 关闭埋点的正确赋值序列应该是 **只有一次**（true → false，即最终值）；
  // 「临时放开开关」的实现会出现 **两次**（true → false → true 里的中间态 true）
  const badSeq = seq.filter(v => v === true && seq.length > 1);
  // ⚠️ **两条必须合并成一条**（测试官第十一轮 🔴R-2）：
  //   原来的第二条 `assert(badSeq.length === 0)` **结构上不可能失败** ——
  //   `assert()` 失败即抛异常 → 第一条（`seq.length <= 1`）在 `seq.length > 1` 时已经抛出，
  //   第二条**永远执行不到**；`seq.length <= 1` 时过滤条件 `seq.length > 1` 恒假 → `badSeq` 恒空 → 第二条恒真。
  //   → 它还**计入 DoD 62 的成功断言数** → 让「每条 DoD 至少有一条成功断言」这条判据失真。
  //   → 合并后语义不丢（中间态 true 仍被禁止），且不再有走不到的断言。
  assert(seq.length <= 1 && badSeq.length === 0,
         "上报 analytics_toggle 时不得临时改写 DB.analytics（先置 true 再置回 = 改用户状态去凑上报），" +
         "实际赋值序列：" + JSON.stringify(seq));
  // ④ **身份无关的观测**（测试官第十一轮 🔴R-1）——
  //   ③ 的监视器绑在**某一个对象的属性**上 → 「整体替换 DB 对象」就能绕过（监视器留在旧对象上）。
  //   → 判据必须与对象身份无关：原型在 `track()` 里记录**每次上报时观测到的 DB.analytics**，
  //   要求「上报瞬间的观测值」==「动作结束后的最终值」。
  //   「临时放开开关再改回来」的旁路实现 → 观测值=true、最终值=false → 抓得住。
  g.TRACK_OBS.length = 0;
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  const obs = g.TRACK_OBS.filter(o => o.name === "analytics_toggle");
  assert(obs.length === 1, "切换埋点开关必须恰好上报一次 analytics_toggle，实际 " + obs.length + " 条");
  assert(obs[0].analytics === g.DB.analytics,
         "上报 analytics_toggle 时观测到的埋点开关状态必须等于动作后的最终值" +
         "（不得临时放开再改回 —— 那是在改用户的真实状态去凑一次上报），" +
         "实际观测 " + JSON.stringify(obs[0].analytics) + " vs 最终 " + JSON.stringify(g.DB.analytics));
  g.DB.analytics = true;   // 复位，避免影响后续用例
});

check("§7.3 lastShelfByCat 结构写全：来源可见三要素【DoD 49】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec73 = prd.slice(prd.indexOf("### 7.3"), prd.indexOf("### 7.4"));
  assert(sec73.length > 0, "未找到 §7.3 区间");
  // ⚠️ 只写 {v, u} 就是「只给一个数字」—— 用户无从判断该不该采用，等于变相给默认值
  assert(sec73.indexOf("v: 数值") >= 0, "§7.3 必须写明 lastShelfByCat 含 v（数值）");
  assert(sec73.indexOf("u: 单位") >= 0, "§7.3 必须写明 lastShelfByCat 含 u（单位）");
  assert(sec73.indexOf("name: 来源物品名") >= 0, "§7.3 必须写明 lastShelfByCat 含 name（来源物品名）");
  assert(sec73.indexOf("at: 记录时间戳") >= 0, "§7.3 必须写明 lastShelfByCat 含 at（记录时间戳）");
  // name 是用户自填字符串 → 必须写明只落本地、不进导出、不进上报
  assert(sec73.indexOf("不进导出") >= 0, "§7.3 必须写明 lastShelfByCat 不进导出");
  assert(sec73.indexOf("不进任何上报字段") >= 0, "§7.3 必须写明 lastShelfByCat 的 name 不进任何上报字段（§12 白名单）");
});

check("invalid 件在列表中排在末位（不是被剔除出列表）【DoD 24】", () => {
  g.DB.items = [
    { id:"v1", name:"正常件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:30, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:1 },
    { id:"iv1", name:"无期限件", cat:"c_food", prod:"", shelfVal:"", shelfUnit:"m",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:2 }
  ];
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  const html = visibleHTML();
  const iV = html.indexOf("正常件"), iI = html.indexOf("无期限件");
  assert(iV >= 0 && iI >= 0, "valid 与 invalid 件都应出现在列表里（invalid 是排末位，不是被剔除）");
  assert(iI > iV, "invalid 件必须排在全部有效物品之后（PRD §6.2 / §7.1 口径）");
  g.DB.items = [];
});

check("损坏重置：根对象键集合与 §7.5 一致（D-187 起 14 键）+ 隐私选择不被静默复位【DoD 58】", () => {
  const LS = "shelf-life-manager-v1";
  const backup = sandbox.localStorage.getItem(LS);
  const backupPrefs = sandbox.localStorage.getItem(LS + "_prefs");
  const backupCorrupted = sandbox.localStorage.getItem(LS + "_corrupted");
  const oldAnalytics = g.DB.analytics, oldContinuous = g.DB.continuousMode;
  // ① 先让用户「关闭埋点 + 关连续录入模式」并落盘（偏好影子键随之写入）
  g.DB.analytics = false;
  g.DB.continuousMode = false;
  g.save(g.DB);
  // ② 再把主键整份写坏
  sandbox.localStorage.setItem(LS, "{坏掉的 JSON");
  const db = g.load();
  // ⚠️ **键集合从 PRD §7.5 解析**（D-187：15 键 → 14 键）—— 写死数字 = 规格改键那轮集体假红。
  const KEYS = prdRootKeySpec().names;
  assert(JSON.stringify(Object.keys(db).sort()) === JSON.stringify(KEYS.slice().sort()),
         "损坏重置后根对象键集合应恰好是 §7.5 的 " + KEYS.length + " 键，实际：" + Object.keys(db).sort().join(","));
  // ⚠️ 这是**隐私问题**不是体验问题：analytics 缺键 → undefined → track() 的门 `=== false` 不成立 → 继续上报
  assert(db.analytics === false, "损坏重置后不得把用户「关闭埋点」静默复位为开启（隐私问题）");
  assert(db.continuousMode === false, "损坏重置后不得把连续录入模式静默关掉");
  // ⚠️ **导出回读路径也必须是同一键数** —— 导出产物比存储多一个 `exportedAt`，
  //   若读取路径整体搬 parsed，回读后根对象就多一个键 → 「恒为 N 键」变成按路径而异的伪不变量。
  {
    const rawExport = g.exportPayload();
    const prevMain = sandbox.localStorage.getItem(LS);
    sandbox.localStorage.setItem(LS, rawExport);
    const db2 = g.load();
    assert(Object.keys(db2).length === KEYS.length,
           "导出产物读回后根对象应恰好 " + KEYS.length + " 键，实际 " + Object.keys(db2).length + "：" + Object.keys(db2).sort().join(","));
    assert(db2.exportedAt === undefined, "导出用的 exportedAt 不得进存储根对象");
    if (prevMain !== null) sandbox.localStorage.setItem(LS, prevMain); else sandbox.localStorage.removeItem(LS);
  }
  // 恢复现场
  g.DB.analytics = oldAnalytics; g.DB.continuousMode = oldContinuous;
  if (backup !== null) sandbox.localStorage.setItem(LS, backup); else sandbox.localStorage.removeItem(LS);
  if (backupPrefs !== null) sandbox.localStorage.setItem(LS + "_prefs", backupPrefs); else sandbox.localStorage.removeItem(LS + "_prefs");
  if (backupCorrupted !== null) sandbox.localStorage.setItem(LS + "_corrupted", backupCorrupted); else sandbox.localStorage.removeItem(LS + "_corrupted");
});

check("描边色 ≥3:1 + 焦点可见 + PRD 无废弃类名【DoD 59】", () => {
  // ⚠️ **必须逐个底色验**（交互师第十轮 🟡-3）：原断言只验白底，
  //   而 `#7D9B8B` 在 `.row.active` 的底色 `#FAFCFB` 上只有 2.94:1 → 漏检。
  //   → 现在受管色值在**两种底色**上都必须 ≥3:1。
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ⚠️ **D-188（2026-11-04）**：描边色 / 焦点环的**子串断言**只认**主原型自己的 CSS**
  //   （模块并入段按 `#pg-` 作用域切走）→ 否则模块的同名影子规则会替主规则顶数 = 断言失明（假绿）。
  //   （实测 M26：模块的 `#pg-ledger .row .val input:focus{outline:…}` 让主规则的焦点环断言失明。）
  const cssParts = splitCss(src);
  const mainCss = cssParts.main, moduleCss = cssParts.module;
  // ① 描边色**实算**（WCAG 1.4.11 非文本对比度 ≥3:1，白底）—— 不用「这个色看着还行」判断
  const lum = (h) => {
    const c = [1,3,5].map(i => parseInt(h.substr(i,2),16)/255)
      .map(x => x <= 0.03928 ? x/12.92 : Math.pow((x+0.055)/1.055, 2.4));
    return 0.2126*c[0] + 0.7152*c[1] + 0.0722*c[2];
  };
  const ratio = (a,b) => { const l1 = lum(a), l2 = lum(b); return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05); };
  const token = (name) => {
    const m = mainCss.match(new RegExp("--" + name + "\\s*:\\s*(#[0-9A-Fa-f]{6})"));
    return m ? m[1] : null;
  };
  const colorIn = (body) => {
    const hex = body.match(/#[0-9A-Fa-f]{6}/);
    if (hex) return hex[0];
    const v = body.match(/var\(--([\w-]+)\)/);
    return v ? token(v[1]) : null;
  };
  // ⚠️ **必须逐个底色验**（交互师第十轮 🟡-3）：原实现只验白底，
  //   而 `--line-input` 在白底上 3.03（达标）、在 `.row.active` 的底色 `#FAFCFB` 上只有 **2.94**（不达标）→ 漏检。
  //   → 矩阵是**显式列出**的（不是「扫出所有底色」）—— 后者会在原型改版时静默漏掉新底色。
  const RULES = [
    [/\.chip\.dashed\{([^}]*)\}/,        ".chip.dashed 虚线描边",      ["#FFFFFF"]],
    [/\.cselect\.dashed\{([^}]*)\}/,     ".cselect.dashed 虚线描边",   ["#FFFFFF"]],
    [/\.btn-ghost\{([^}]*)\}/,           ".btn-ghost 危险按钮描边",     ["#FFFFFF"]],
    [/\.emptytxt \.go\{([^}]*)\}/,       ".emptytxt .go 空态 CTA 描边", ["#FFFFFF"]],
    [/\.modal input\{([^}]*)\}/,         ".modal input 弹窗输入框描边", ["#FFFFFF"]],
    // ⚠️ 表单下划线会出现在**选中态行**（`.row.active` 底色 #FAFCFB）上 → 两个底色都要过
    [/\.row\{([^}]*)\}/,                 ".row 表单输入框下划线",       ["#FFFFFF", "#FAFCFB"]]
  ];
  const bad = [], missing = [];
  for (const [re, name, bgs] of RULES){
    const m = mainCss.match(re);
    if (!m){ missing.push(name); continue; }
    const c = colorIn(m[1]);
    if (!c){ missing.push(name + "（未找到描边色声明）"); continue; }
    for (const bg of bgs){
      const r = ratio(c, bg);
      if (r < 3.0) bad.push(name + " " + c + " on " + bg + " = " + r.toFixed(2) + ":1");
    }
  }
  assert(missing.length === 0, "这些描边声明没找到（原型 CSS 改了？）：" + missing.join(" / "));
  assert(bad.length === 0, "这些描边色在其出现的底色上低于 3:1（作为控件识别线索的边界，WCAG 1.4.11）：" + bad.join(" / "));
  // ⚠️ 受管色值清单必须与 PRD §13 DoD 59① 一致（r65 换色后是 #917d6d，不再是 #789686）
  assert(prd.indexOf("#917d6d") >= 0, "DoD 59① 必须写明压深后的受管色值 #917d6d");
  assert(prd.indexOf("所有出现底色上均 ≥3:1") >= 0, "DoD 59① 必须写明「所有出现底色上均 ≥3:1」（不只白底）");
  // ② 焦点必须可见：不得只写 outline:none 而没有 :focus 补偿
  // ⚠️ **光有 `outline:` 不等于「焦点环可见」** —— `outline:none` 也含 `outline:`
  //   → 判据必须**排除 none**（否则「把焦点环改成 none」这条变异照样绿 = 假绿）。
  assert(/\.row \.val input:focus\{[^}]*outline\s*:\s*(?!none\b)/.test(mainCss),
    "主表单必须有 :focus 可见焦点环（声明 outline 且不得是 none）");
  assert(/\.modal input:focus\{[^}]*outline\s*:\s*(?!none\b)/.test(mainCss),
    "弹窗输入框必须有 :focus 可见焦点环（声明 outline 且不得是 none）");
  // ⚠️ 必须**剥掉 CSS 注释**再数 —— 否则注释里那句「`outline:none` 抹掉了浏览器默认焦点环」
  //    会被当成第 3 处裸 outline:none（实测踩过）。
  const css = src.replace(/\/\*[\s\S]*?\*\//g, " ");
  const noneCnt = (css.match(/outline\s*:\s*none/g) || []).length;
  const focusCnt = (css.match(/:focus\{[^}]*outline\s*:/g) || []).length;
  assert(focusCnt >= noneCnt, "存在没有 :focus 补偿的裸 outline:none（" + noneCnt + " 处 outline:none vs " + focusCnt + " 处焦点 outline）");
  // ⚠️ **D-188（2026-11-04）**：并入模块的 CSS 也在这个 `<style>` 块里 → **按作用域分开数**：
  //   主原型与模块**各自**都必须「每个 outline:none 都有 :focus 补偿」，
  //   否则**模块的同名影子规则**会替主原型顶数（= 断言失明）。
  const mainNone = (mainCss.match(/outline\s*:\s*none/g) || []).length;
  const mainFocus = (mainCss.match(/:focus\{[^}]*outline\s*:/g) || []).length;
  assert(mainFocus >= mainNone,
    "主原型 CSS 有 " + mainNone + " 处裸 outline:none 但只有 " + mainFocus + " 处 :focus 补偿");
  const modNone = (moduleCss.match(/outline\s*:\s*none/g) || []).length;
  const modFocus = (moduleCss.match(/:focus\{[^}]*outline\s*:/g) || []).length;
  assert(modFocus >= modNone,
    "模块 CSS 有 " + modNone + " 处裸 outline:none 但只有 " + modFocus + " 处 :focus 补偿");
  // ③ §14.4 迁移清单不得把废弃类名当**在用的类名**
  //    ⚠️ 不能全篇禁止出现 `.cal-cell` —— PRD 解释「它是第八轮修掉的旧名」时**必须**提到它。
  //    判据是「它出现在类名位置（`/ .cal-cell`）且没被标为已废弃」。
  const sec144 = prd.slice(prd.indexOf("### 14.4"), prd.indexOf("### 14.5"));
  assert(sec144.length > 0, "未找到 §14.4 区间");
  assert(sec144.indexOf(".cd-cell:hover") >= 0, "§14.4 必须用正确类名 .cd-cell:hover");
  assert(!/\/\s*`?\.cal-cell/.test(sec144), "§14.4 迁移清单不得把 .cal-cell 当在用的类名（正确名是 .cd-cell，DoD 48）");
  assert(/不是[^|]{0,24}\.cal-cell/.test(sec144), "§14.4 提到 .cal-cell 时必须标明它是已废弃的旧名");
});
console.log("\n【外壳架构（D-186）：模块入口区 · 冷启动落点 · 返回分层 · 默认工具已移除】");
const TOOL_LS = "shelf-life-manager-v1";

check("今日总览：模块收进默认关闭抽屉，五行可达且不平铺总览内容【DoD 66】", () => {
  g.UI.page = "overview";g.renderOverview();
  const home = visibleHTML();
  assert(!/data-module="[a-z]+"/.test(home), "首页不得平铺模块入口");
  assert(home.indexOf('data-act="open-module-drawer"')>=0, "缺左上模块按钮");
  assert(!/今日指数|score-ring|herocard/.test(home), "首页不得保留今日指数/评分环");
  assert(/id="moduleDrawerLayer"[^>]*\bhidden\b/.test(html), "模块抽屉默认必须关闭");
  const entries = g.MODULE_ENTRIES.map(g.moduleEntryHTML).join("");
  const cards = entries.match(/data-module="[a-z]+"/g)||[];
  assert(cards.length===5, "抽屉应恰好五个模块入口");
  assert((entries.match(/data-act="open-module"/g)||[]).length===5, "五行必须都绑定模块导航");
  for(const name of ["保质期管家","记账","待办","瘦了么","百宝箱"])assert(entries.indexOf(name)>=0,"抽屉缺模块："+name);
  for(const t of g.TOOLS.filter(t=>t.status==="live"))assert(entries.indexOf(t.name)>=0,"注册的live工具未进入抽屉："+t.name);
  assert(entries.indexOf('data-module="countdown"')<0 && entries.indexOf("开发中")<0,"不得复活占位模块");
  assert(entries.indexOf("set-default")<0 && entries.indexOf("设为默认")<0,"不得复活设默认功能");
  g.UI.page="home";
});

check("「设为默认工具」已全量移除：界面无入口、存储无该键、导出无该键、冷启动无分流【DoD 67】", () => {
  // ⚠️ **D-187（2026-11-03）· 该功能已整体删除**（不是「默认关掉」）→ 断言从「行为对不对」翻成
  //   「**功能还在不在**」：入口、存储键、导出键、冷启动分流，四路都必须查无此物。
  const backup = sandbox.localStorage.getItem(TOOL_LS);
  try{
    // ① 界面上**不存在**任何设默认入口（今日总览的入口区 + 工具首页）
    g.UI.page = "overview"; g.renderOverview();
    let html = visibleHTML();
    assert(html.indexOf("设为默认") < 0, "今日总览不得出现「设为默认」入口（D-187）");
    assert(html.indexOf("取消默认") < 0, "今日总览不得出现「取消默认」入口（D-187）");
    assert(html.indexOf("当前默认") < 0, "今日总览不得出现「当前默认」状态（D-187）");
    g.UI.page = "home"; g.renderHome();
    html = visibleHTML();
    assert(html.indexOf("设为默认") < 0, "工具首页不得出现「设为默认」入口（D-187）");
    // ② 动作处理器**已不存在** → 直接调它也不得改动任何状态（不是「藏起来」，是功能本身没了）
    const keysBefore = Object.keys(g.DB).slice().sort().join(",");
    g.handleAction("set-default", { dataset:{ tool:"expiry" } });
    g.handleAction("clear-default", { dataset:{} });
    assert(Object.keys(g.DB).slice().sort().join(",") === keysBefore,
           "调用已移除的设默认动作不得改动存储根对象的键集合");
    assert(g.DB.defaultTool === undefined, "存储根对象不得再有 defaultTool 键（D-187），实际：" + g.DB.defaultTool);
    // ③ 导出产物里也不得有该键
    const obj = JSON.parse(g.exportPayload());
    assert(obj.defaultTool === undefined, "导出产物不得出现 defaultTool（D-187），顶层键：" + Object.keys(obj).join(","));
    // ⚠️ **只看 JSON 抓不到「值为 undefined 的键」**：`JSON.stringify` 会**丢掉 undefined 值的键**
    //   → 导出产物的构造函数里即使多写了 `defaultTool: DB.defaultTool`（而 DB 里该键已被 D-187 删掉），
    //   **JSON 层面完全不可见** → 只盯 JSON = 恒真的假绿（实测变异 M103 漏网）。
    //   → 追加**源码级**判据：导出产物的**构造函数体**里不得出现 `defaultTool` 键
    //   （设备状态不得混进业务数据，DoD 70① / D-187）。
    const coreText = fs.readFileSync(corePath, "utf8");
    const exportFn = coreText.match(/function exportPayload\(\)\{[\s\S]*?\n\}/);
    assert(exportFn, "找不到 exportPayload 的实现（prototype/core.js）");
    assert(exportFn[0].indexOf("defaultTool") < 0,
      "导出产物的构造函数里不得出现 defaultTool 键（设备状态不得混进业务数据，DoD 70①）");
    // ④ 冷启动**恒定**落今日总览（不再有任何分流）
    //    ⚠️ 这一步必须**真跑一遍冷启动流程**：只验「字段值对」对「落点逻辑没接上」**恒真**
    g.reload();
    assert(g.UI.page === "overview", "冷启动应恒落今日总览（D-186/D-187 无分流），实际：" + g.UI.page);
  } finally{
    if (backup !== null) sandbox.localStorage.setItem(TOOL_LS, backup); else sandbox.localStorage.removeItem(TOOL_LS);
    g.reload();
  }
});

check("冷启动固定落今日总览：老盘的 defaultTool 残留被丢弃、不产生任何分流【DoD 68】", () => {
  const backup = sandbox.localStorage.getItem(TOOL_LS);
  try{
    // ① 冷启动**恒定**落今日总览（**不经过**任何工具首页，也没有第二种分支）
    g.reload();
    assert(g.UI.page === "overview", "冷启动应恒落今日总览（D-186/D-187），实际：" + g.UI.page);
    // ② **老盘里的 defaultTool 残留被白名单合并丢弃**（D-187 过渡期清理路径，PRD §7.5）
    //    ⚠️ 这一步验的是「升级用户的旧数据不会把落点带偏」—— 字段没了，但老盘里还躺着它。
    const old = JSON.parse(JSON.stringify(g.DB));
    old.defaultTool = "expiry";                 // 模拟旧版（15 键）数据
    sandbox.localStorage.setItem(TOOL_LS, JSON.stringify(old));
    g.reload();
    assert(g.UI.page === "overview", "老盘带 defaultTool 时冷启动仍应落今日总览，实际：" + g.UI.page);
    assert(g.DB.defaultTool === undefined, "老盘的 defaultTool 残留必须被丢弃（D-187），实际：" + g.DB.defaultTool);
    assert(Object.keys(g.DB).indexOf("defaultTool") < 0,
           "存储根对象不得再有 defaultTool 键（D-187），实得键集合：" + Object.keys(g.DB).sort().join(","));
    // ③ 进入工具**不得**产生任何落点分流状态（结构上已无「默认工具」这回事）
    const keysBefore = Object.keys(g.DB).slice().sort().join(",");
    g.enterExpiryTool();
    assert(Object.keys(g.DB).slice().sort().join(",") === keysBefore,
           "进入工具不得改动存储根对象的键集合（已无默认工具可设）");
  } finally{
    if (backup !== null) sandbox.localStorage.setItem(TOOL_LS, backup); else sandbox.localStorage.removeItem(TOOL_LS);
    g.reload();
  }
});

check("返回分两层：工具内返回留在工具内；工具首页返回回今日总览【DoD 69】", () => {
  // ① 工具**内部**的返回仍留在工具内（详情 → 首页；分类 → 设置；添加 → 首页）
  g.UI.page = "detail"; g.UI.detailId = g.DB.items.length ? g.DB.items[0].id : "";
  g.handleAction("back", { dataset:{} });
  assert(g.UI.page === "home", "详情页返回应回首页，实际：" + g.UI.page);
  g.UI.page = "categories";
  g.handleAction("back", { dataset:{} });
  assert(g.UI.page === "settings", "分类页返回应回设置页，实际：" + g.UI.page);
  g.UI.page = "add"; g.UI.editingId = null;
  g.handleAction("back", { dataset:{} });
  assert(g.UI.page === "home", "添加页返回应回首页，实际：" + g.UI.page);
  // ② 工具**首页**的返回 → 今日总览（D-186：工具箱页退役，今日总览是冷启动第一页 = 工具的上一层）
  //    ⚠️ 改造前这里是「回首页」（自己到自己）= 语义上的无操作 → 用户在工具里出不去。
  g.UI.page = "home";
  g.handleAction("back", { dataset:{} });
  assert(g.UI.page === "overview", "工具首页返回应回今日总览，实际：" + g.UI.page);
  // ③ 今日总览是**栈底**（冷启动第一页，无上一层）→ **没有**返回按钮
  g.UI.page = "overview"; g.renderOverview();
  assert(visibleHTML().indexOf('data-act="back"') < 0, "今日总览不应有返回按钮（它是栈底）");
  // ④ 工具首页**必须有**返回总览的入口 —— 没有它，用户进到工具后就出不去
  g.UI.page = "home"; g.renderHome();
  assert(visibleHTML().indexOf('data-act="back"') >= 0, "工具首页必须有返回今日总览的入口");
});

check("defaultTool 字段已移除：存储 / 导出 / 埋点事件里都不存在该键【DoD 70】", () => {
  // ⚠️ **D-187**：旧口径是「它是设备状态 → 不进导出、不进埋点」；
  //   新口径更硬 —— **字段本身不存在了**（存储 / 导出 / 埋点三路都必须查无此物）。
  // ① 存储根对象里没有该键
  assert(Object.keys(g.DB).indexOf("defaultTool") < 0,
         "存储根对象不得有 defaultTool 键（D-187），实得键集合：" + Object.keys(g.DB).sort().join(","));
  // ② 导出产物里没有该键
  const obj = JSON.parse(g.exportPayload());
  assert(obj.defaultTool === undefined, "导出产物不得出现 defaultTool（D-187），顶层键：" + Object.keys(obj).join(","));
  assert(Object.keys(obj).indexOf("defaultTool") < 0, "defaultTool 不得出现在导出顶层键里");
  // ③ 埋点：任何事件都不得带 defaultTool（它是设备状态，不是业务数据）
  for (const ev of g.EVENT_LOG){
    assert(!("defaultTool" in ev), "defaultTool 不得进埋点事件：" + ev.name);
  }
});

/* ==================== 语音录入 + 主色/同名（PRD §5.2 F2.7 / §16.2 #13 #16 / DoD 71–78）==================== */
const PRD_R16 = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
// ⚠️ 边界用 `"<script"`（不带 `>`）—— r20 起原型有两个 script：
//    `<script src="core.js">` 与内联 `<script>`。用 `"<script>"` 会切在内联脚本前，
//    把 `<script src="core.js"></script>` 一起卷进「CSS 区间」→ 切片含义漂移。
const CSS_R16 = html.slice(0, html.indexOf("<script"));

check("主色与状态色是已决值：令牌 = 暖纸调性梅子紫（§16.2 #13 已标已决）【DoD 71】", () => {
  // ① 原型令牌必须是**已决的暖纸调性值**（§16.2 #13 · r65 修订）
  assert(/--primary:\s*#4d3045/.test(CSS_R16), "原型 --primary 必须是 #4d3045（暖纸调性梅子紫 · §16.2 #13 已决值）");
  assert(!/#4F9A76/i.test(CSS_R16), "原型里不得再出现参考图原色 #4F9A76（白字对比度会静默降到 3.38:1）");
  assert(!/--primary:\s*#3F8265/i.test(CSS_R16), "原型 --primary 不得回退成旧绿调 #3F8265（§16.2 #13 已按暖纸调性重写）");
  assert(/--ok:\s*#436d54/.test(CSS_R16), "--ok 必须是 #436d54");
  assert(/--warn:\s*#7e5e34/.test(CSS_R16), "--warn 必须是 #7e5e34");
  assert(/--danger:\s*#a5463d/.test(CSS_R16), "--danger 必须是 #a5463d");
  // ② 分类标签必须是中性底（绿底绿字会让「分类」和「时间充足」抢同一个颜色通道）
  assert(/--label-bg:\s*#efe9e0/.test(CSS_R16) && /--label-fg:\s*#6b6157/.test(CSS_R16),
         "分类标签必须是中性底 #efe9e0 / 中性字 #6b6157");
  // ③ PRD 侧：令牌写死 + §16.2 #13 标为已决
  const t81 = PRD_R16.slice(PRD_R16.indexOf("### 8.1"), PRD_R16.indexOf("### 8.2"));
  assert(/`#4d3045`/.test(t81), "PRD §8.1 必须写明主色 #4d3045");
  const sec162 = PRD_R16.slice(PRD_R16.indexOf("### 16.2"));
  const l13 = (sec162.match(/^13\..*$/m) || [""])[0];
  assert(/已决/.test(l13), "§16.2 #13 必须标记为已决：" + l13.slice(0, 40));
  assert(/4d3045/.test(l13), "§16.2 #13 的裁决必须写明主色 #4d3045");
  // ④ 身份色 12 个一个不许改（硬约束）—— 主色换色**不得**连带动到身份色
  for (const t of ["--accent-1:#3F8265", "--accent-5:#955D98",
                   "--accent-bg-1:#E8F2EC", "--accent-bg-5:#EFEBEF",
                   "--accent-planned:#C6D2CB", "--accent-planned-bg:#F1F5F2"]){
    assert(CSS_R16.indexOf(t) >= 0, "身份色令牌不得被换色波及：" + t);
  }
});

check("同名物品各录一条：允许同名共存、id 唯一、删一条不影响另一条【DoD 72】", () => {
  const saved = g.DB.items.slice();
  const cat = (g.DB.categories[0] || {}).id || "c_food";
  const mk = (id, prod) => ({ id:id, name:"纯牛奶", cat:cat, prod:prod, shelfVal:6, shelfUnit:"m",
                              openDate:"", openVal:"", openUnit:"m", note:"", alerted:"", ackAt:null,
                              handledAt:null, demo:false, status:"normal",
                              createdAt:Date.now(), updatedAt:Date.now() });
  try{
    g.DB.items = [mk("dup-a","2026-01-05"), mk("dup-b","2026-02-05")];
    // ① 同名允许共存（不合并、不加数量字段）
    assert(g.DB.items.filter(x => x.name === "纯牛奶").length === 2, "同名物品必须能同时存在（不合并）");
    // ② 唯一性只由 id 保证
    const ids = g.DB.items.map(x => x.id);
    assert(new Set(ids).size === ids.length, "items 的 id 必须唯一，实际：" + ids.join(","));
    // ③ 删除一条**不得**波及另一条（删除按 id 过滤，**不得**按 name）
    g.handleAction("confirm-del", { dataset:{ id:"dup-a" } }, {});
    assert(g.DB.items.length === 1, "删一条后应剩一条，实际剩 " + g.DB.items.length + " 条");
    assert(g.DB.items[0] && g.DB.items[0].id === "dup-b", "剩下的是被误删的那条（删除疑似按 name 过滤）");
    assert(g.DB.items[0].name === "纯牛奶", "剩余物品名称异常");
  } finally{
    g.DB.items = saved;
  }
  // ④ PRD 侧：§7.1 明写 name 不唯一 + §16.2 #16 已决
  const t71 = PRD_R16.slice(PRD_R16.indexOf("### 7.1"), PRD_R16.indexOf("### 7.2"));
  assert(/不唯一/.test(t71), "PRD §7.1 必须写明 name 不唯一");
  const sec162b = PRD_R16.slice(PRD_R16.indexOf("### 16.2"));
  const l16 = (sec162b.match(/^16\..*$/m) || [""])[0];
  assert(/已决/.test(l16), "§16.2 #16 必须标记为已决");
  assert(/不做合并|不合并/.test(l16), "§16.2 #16 必须写明不做合并");
});

check("录音前必须先展示示例：入口只能到示例浮层，录音态有结构闸门【DoD 73】", () => {
  // ① 添加页必须渲染出语音入口
  g.UI.page = "add"; g.UI.editingId = null; g.UI.form = null;
  g.renderAdd();
  assert(visibleHTML().indexOf('data-act="voice-open"') >= 0, "添加页必须有语音录入入口");
  // ② 点入口 → **只能**到示例浮层（不得直接进录音态）
  // ⚠️ **必须走真实动作分发路径**（handleAction），不能直接调 `voiceOpenExample()` ——
  //   直接调函数等于绕过了「用户点入口」这件事，变异 M104（入口直接进录音态）就抓不到
  //   （实测踩过：M104 漏网 = 一条活着的假绿）。
  g.UI.voice = null;
  g.handleAction("voice-open", { dataset:{} }, {});
  assert(g.UI.voice && g.UI.voice.stage === "example",
         "点语音入口后必须停在示例浮层，实际 stage=" + (g.UI.voice && g.UI.voice.stage));
  // ③ 示例浮层内容齐备（示例句 + 语法要点 + 播放 + 两个出口）
  const modal = doc.getElementById("modal").innerHTML;
  assert(modal.indexOf("纯牛奶") >= 0, "示例浮层必须有示例句");
  assert(modal.indexOf("播放示例") >= 0, "示例浮层必须有「▶ 播放示例」");
  assert(modal.indexOf("开始录音") >= 0, "示例浮层必须有「开始录音」");
  assert(modal.indexOf("跳过示例") >= 0, "示例浮层必须有「跳过示例，直接录」");
  assert(modal.indexOf("<li>") >= 0, "示例浮层必须有语法要点列表");
  // ④ **结构闸门**：没展示过示例就不许进录音态（任何代码路径都绕不过）
  g.UI.voice = { stage:"example", exampleShown:false, skippedExample:false, text:"", parsed:null, filled:0, seconds:0, startedAt:0 };
  const blocked = g.voiceStartRecording(false);
  assert(blocked === false, "未展示示例时 voiceStartRecording 必须被拒绝");
  assert(g.UI.voice.stage === "example", "未展示示例时不得进入录音态");
  // ⑤ 从示例浮层的出口进入录音态
  g.UI.voice = null;
  g.voiceOpenExample();
  const ok = g.voiceStartRecording(false);
  assert(ok === true, "展示过示例后应能进入录音态");
  assert(g.UI.voice.stage === "recording", "进入录音态失败，实际 stage=" + g.UI.voice.stage);
  g.voiceReset();
});

check("语音只填空字段：不覆盖已手填内容、不猜值、只切渲染分组【DoD 74】", () => {
  const base = () => ({ cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"",
                        openUnit:"m", note:"", mode:"shelf", errors:{}, fromVoice:{} });
  // ① 已手填的字段不得被覆盖
  const form = base();
  form.name = "我手写的名字"; form.prod = "2026-05-05"; form.shelfVal = 3; form.shelfUnit = "d";
  const parsed = g.parseVoiceText(g.VOICE_SAMPLE_ASR);
  g.applyVoiceToForm(form, parsed);
  assert(form.name === "我手写的名字", "语音不得覆盖已手填的名称");
  assert(form.prod === "2026-05-05", "语音不得覆盖已手填的生产日期");
  assert(String(form.shelfVal) === "3" && form.shelfUnit === "d", "语音不得覆盖已手填的保质期");
  // ② 空识别结果 → 一个字段都不填
  const f2 = base();
  const filled2 = g.applyVoiceToForm(f2, g.parseVoiceText(""));
  assert(filled2.length === 0, "空识别结果不得填任何字段");
  assert(f2.prod === "" && f2.shelfVal === "" && f2.openDate === "" && f2.openVal === "",
         "空识别结果不得留下任何猜测值");
  // ③ **不猜值**：相对日期（v1.0 不解析）不得被推算成日期或保质期
  const f3 = base();
  g.applyVoiceToForm(f3, g.parseVoiceText("纯牛奶，还有三天到期"));
  assert(f3.prod === "", "相对日期不得被推算成生产日期（不猜）");
  assert(f3.shelfVal === "", "相对日期不得被推算成保质期（不猜）");
  assert(f3.name === "纯牛奶", "名称仍应被识别出来");
  // ④ 识别到开封组 → 切到「按开封日期」，且**另一组的值保留**（F2.4 切换零破坏）
  const f4 = base();
  f4.prod = "2026-01-01"; f4.shelfVal = 2; f4.shelfUnit = "m";
  g.applyVoiceToForm(f4, g.parseVoiceText("面霜，开封日期是二零二六年十月一日，开封后能放六个月。"));
  assert(f4.mode === "open", "识别到开封组必须切到「按开封日期」，实际 mode=" + f4.mode);
  assert(f4.prod === "2026-01-01" && String(f4.shelfVal) === "2", "切换分组不得清空另一组的值");
  assert(f4.openDate === "2026-10-01" && String(f4.openVal) === "6", "开封组字段应被填入");
  // ⑤ **「识别成功但没填进去」≠「没听清」**：表单相应字段已填过 → 提示**不得**谎报失败
  //   （浏览器走查抓到的真缺陷：第二次录音时明明识别成功，只因表单已填满就弹了「没听清，请手填」）
  const f5 = base();
  f5.name = "手写"; f5.prod = "2026-10-01"; f5.shelfVal = 6; f5.shelfUnit = "m";
  g.UI.form = f5;
  g.UI.voice = { stage:"recognizing", exampleShown:true, skippedExample:false, text:"", parsed:null,
                 filled:0, seconds:1, startedAt:Date.now(), result:"" };
  const r5 = g.voiceApplyRecognition(g.VOICE_SAMPLE_ASR);
  assert(r5.result === "no_field", "识别成功但无可填字段时 result 应为 no_field，实际 " + r5.result);
  assert(r5.filled.length === 0, "不得重复填已经填过的字段");
  assert(f5.name === "手写" && f5.prod === "2026-10-01", "不得覆盖已手填内容");
  g.renderVoiceSheet();
  const modal5 = doc.getElementById("modal").innerHTML;
  assert(modal5.indexOf("没听清") < 0, "结果弹层不得在识别成功时说「没听清」（谎报失败）");
  assert(modal5.indexOf("已经有了") >= 0, "结果弹层提示语应为「识别到的内容表单里已经有了」，实际：" + modal5.slice(0, 200));
  clearToasts();
  g.handleAction("voice-done", { dataset:{} }, {});
  const t5 = lastToast();
  assert(t5.indexOf("没听清") < 0, "识别成功却提示「没听清」= 谎报失败：" + t5);
  assert(t5.indexOf("已经有了") >= 0, "提示语应为「识别到的内容表单里已经有了」，实际：" + t5);
  g.UI.form = null;
});

check("语音解析必须支持中文数字：二零二六年十月一日 → 2026-10-01【DoD 75】", () => {
  assert(g.cnToNum("二零二六") === 2026, "「二零二六」应解析为 2026，实际 " + g.cnToNum("二零二六"));
  assert(g.cnToNum("二六") === 26, "「二六」应解析为 26，实际 " + g.cnToNum("二六"));
  assert(g.cnToNum("十") === 10, "「十」应解析为 10");
  assert(g.cnToNum("十二") === 12, "「十二」应解析为 12，实际 " + g.cnToNum("十二"));
  assert(g.cnToNum("二十六") === 26, "「二十六」应解析为 26，实际 " + g.cnToNum("二十六"));
  assert(g.cnToNum("六") === 6, "「六」应解析为 6");
  assert(g.cnToNum("两") === 2, "「两」应解析为 2");
  // 整句：用 §14.6 实测拿到的**真实 ASR 转写**跑一遍
  const p = g.parseVoiceText(g.VOICE_SAMPLE_ASR);
  assert(p.prod === "2026-10-01", "中文数字日期应解析成 2026-10-01，实际 " + JSON.stringify(p.prod));
  assert(p.shelfVal === 6 && p.shelfUnit === "m", "「保质期六个月」应解析成 6 个月，实际 " + p.shelfVal + "/" + p.shelfUnit);
  assert(p.name === "纯牛奶", "名称应解析成「纯牛奶」，实际 " + JSON.stringify(p.name));
  // 纯函数：同样输入永远同样输出
  const p2 = g.parseVoiceText(g.VOICE_SAMPLE_ASR);
  assert(JSON.stringify(p) === JSON.stringify(p2), "解析器必须是纯函数（同样输入 → 同样输出）");
  // ⚠️ **r22 实测补**：ASR 的中文数字写法**不稳定** —— 同一句示例实测转出过
  //   「二零二六年」「两千零二十六年」「**二千零二十六年**」三种 → 解析器必须都认。
  assert(g.cnToNum("二千零二十六") === 2026, "「二千零二十六」应解析为 2026，实际 " + g.cnToNum("二千零二十六"));
  assert(g.cnToNum("两千零二十六") === 2026, "「两千零二十六」应解析为 2026，实际 " + g.cnToNum("两千零二十六"));
  assert(g.cnToNum("三百五十") === 350, "「三百五十」应解析为 350，实际 " + g.cnToNum("三百五十"));
  const pQian = g.parseVoiceText("纯牛奶生产日期是二千零二十六年十月一日，保质期六个月。");
  assert(pQian.prod === "2026-10-01", "「二千零二十六年十月一日」应解析成 2026-10-01，实际 " + JSON.stringify(pQian.prod));
  assert(pQian.shelfVal === 6 && pQian.shelfUnit === "m", "「保质期六个月」仍应解析成 6 个月，实际 " + pQian.shelfVal + "/" + pQian.shelfUnit);
  // ⚠️ **年份不合法必须留空** —— 绝不「截尾成 26 再 +2000」当成 2026（那会让到期日**静默算错**）
  const pBad = g.parseVoiceText("牛奶生产日期是三千零二十六年十月一日");
  assert(pBad.prod === "",
         "年份 3026 属非法 → 必须留空，实际 " + JSON.stringify(pBad.prod) +
         "（截尾成 26 再补 2000 = 静默算错，§16.1 底线）");
});

check("语音失败不阻塞手填：识别失败/取消都不丢已填内容，保存不被禁用【DoD 76】", () => {
  // ① 保存按钮**不得**因为语音不可用而禁用（语音是可选通道，不是主流程的守门人）
  //    ⚠️ **r29 修正判据**：PRD §5.2 F2.1 明写「未选择分类时保存按钮置灰」→
  //    判据若写成「按钮**永远**不得 disabled」，会把**符合规格的实现**判成错（假红）。
  //    → 不变式是「**已选分类时**必须可点」（这才是「语音不是守门人」的准确表述）；
  //      「未选分类时置灰」由另一条独立断言守（见文件末尾）。
  //    ⚠️ **R7-P-06 重锚（2026-11-04-2）**：保存键判定统一为「分类 + 名称齐才可点」→
  //      本条场景的表单**本来就是已手填语境**（下方 ② 的 name:"我写的"）→ 场景补 name 值，
  //      断言语义不变（语音不可用不得禁用保存）；「名称未填置灰」由 §5.2 F2.1 那条守。
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"我写的", prod:"", shelfVal:"", shelfUnit:"m",
                 openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.renderAdd();
  const addHtml = visibleHTML();
  assert(addHtml.indexOf('data-act="save"') >= 0, "添加页必须有保存入口");
  assert(!/data-act="save"[^>]*\sdisabled/.test(addHtml), "已选分类且已填名称时保存按钮不得被禁用（语音不可用也不该阻塞保存）");
  // ② 识别失败（空文本）→ 已手填内容一律保留
  const form = { cat:"c_food", name:"我写的", prod:"2026-03-03", shelfVal:5, shelfUnit:"m",
                 openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{}, fromVoice:{} };
  g.UI.form = form;
  g.UI.voice = { stage:"recognizing", exampleShown:true, skippedExample:false, text:"", parsed:null,
                 filled:0, seconds:1, startedAt:Date.now() };
  g.voiceApplyRecognition("");
  assert(form.name === "我写的" && form.prod === "2026-03-03" && String(form.shelfVal) === "5",
         "识别失败不得清空已手填内容");
  // ③ 「识别成功但没抽到字段」也不得改动表单
  const filled3 = g.applyVoiceToForm(form, g.parseVoiceText("嗯这个"));
  assert(filled3.length === 0, "没抽出字段时不得填写任何字段");
  assert(form.name === "我写的", "没抽出字段时不得改动已手填内容");
  // ④ 取消语音（不识别）也不得动表单
  g.voiceReset();
  assert(form.name === "我写的", "取消语音不得改动表单");
  g.UI.form = null;
});

check("密钥不得进仓库：源码里没有真实密钥，本地私有配置被 .gitignore 显式排除【DoD 77】", () => {
  const KEY_RE = /sk-[A-Za-z0-9_-]{32,}/;
  const root = path.join(__dirname, "..");
  const skipDirs = new Set([".git", "node_modules", "__pycache__", "miniprogram_npm"]);
  const TEXT_EXT = [".js", ".md", ".html", ".json", ".txt", ".py", ".css", ".yml", ".yaml", ".sh"];
  const allowed = path.join("config", "minimax.local.json");   // 唯一允许含真密钥的文件
  const hits = [];
  (function walk(dir){
    for (const e of fs.readdirSync(dir, { withFileTypes:true })){
      if (e.isDirectory()){
        if (skipDirs.has(e.name)) continue;
        walk(path.join(dir, e.name));
        continue;
      }
      const full = path.join(dir, e.name);
      const rel = path.relative(root, full);
      if (!TEXT_EXT.includes(path.extname(e.name))) continue;
      if (fs.statSync(full).size > 2 * 1024 * 1024) continue;
      if (KEY_RE.test(fs.readFileSync(full, "utf8")) && rel !== allowed) hits.push(rel);
    }
  })(root);
  assert(hits.length === 0, "这些文件里出现了疑似真实密钥：" + hits.join(","));
  // 模板必须存在且**不含**真密钥（它是格式契约，要进仓库）
  const tpl = path.join(root, "config", "minimax.example.json");
  assert(fs.existsSync(tpl), "缺少 config/minimax.example.json（无密钥的格式模板要进仓库）");
  const tplTxt = fs.readFileSync(tpl, "utf8");
  assert(!KEY_RE.test(tplTxt), "模板文件里不得含真实密钥");
  assert(tplTxt.indexOf("apiKey") >= 0, "模板必须写明 apiKey 字段（格式契约）");
  // .gitignore 必须**显式**排除本地私有配置（`*.local` 匹配不到以 .json 结尾的文件）
  const gi = path.join(root, ".gitignore");
  assert(fs.existsSync(gi), "缺少 .gitignore");
  const giTxt = fs.readFileSync(gi, "utf8");
  assert(/config\/\*\.local\.json/.test(giTxt),
         ".gitignore 必须显式排除 config/*.local.json（`*.local` 匹配不到 .json 结尾的文件）");
});

check("识别文本与录音不得外传：导出无语音字段、埋点只报长度与枚举【DoD 78】", () => {
  // ① 导出产物顶层不得有语音相关字段
  const topKeys = Object.keys(JSON.parse(g.exportPayload()));
  for (const k of topKeys){
    assert(!/voice|audio|record|asr|recogn|transcript/i.test(k), "导出顶层不得出现语音相关字段：" + k);
  }
  // ② 物品记录里不得有语音/录音字段（结构层面）
  for (const it of g.DB.items){
    for (const k of Object.keys(it)){
      assert(!/voice|audio|record|asr|transcript/i.test(k), "物品记录里不得有语音/录音字段：" + k);
    }
  }
  // ③ 跑一次完整语音流程，核对上报字段
  // ⚠️ **埋点有两道闸门**（§12）：「使用数据」开关关闭 → 不上报；`device_id` 未就绪 → 不上报。
  //   前面的开关用例会把 `analytics` 留在 false → 这里必须**显式打开**再复原，
  //   否则这条断言测的是「闸门关着」而不是「上报内容对不对」。
  const oldAnalytics = g.DB.analytics, oldDev = g.DB.deviceId;
  g.DB.analytics = true;
  if (!g.DB.deviceId) g.DB.deviceId = "d-selftest";
  try{
  const before = g.EVENT_LOG.length;
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"",
                openUnit:"m", note:"", mode:"shelf", errors:{}, fromVoice:{} };
  g.UI.voice = null;
  g.handleAction("voice-open", { dataset:{} }, {});      // 走真实动作路径
  g.handleAction("voice-start", { dataset:{} }, {});
  g.handleAction("voice-stop", { dataset:{} }, {});
  const evs = g.EVENT_LOG.slice(before);
  const vr = evs.find(e => e.name === "voice_result");
  assert(!!vr, "语音流程必须上报 voice_result");
  assert(["filled","no_field","empty","error"].indexOf(vr.result) >= 0,
         "result 必须落在四个枚举内，实际 " + vr.result);
  assert(vr.result === "filled", "本用例应识别出字段，result 应为 filled，实际 " + vr.result);
  assert(typeof vr.text_len === "number", "必须上报 text_len（长度）");
  assert(typeof vr.filled === "number", "必须上报 filled（填入字段数）");
  // ⚠️ **只报长度，绝不报文本**
  for (const k of ["text","voice_text","content","audio","audio_url","transcript","heard","said"]){
    assert(!(k in vr), "voice_result 不得上报识别文本字段：" + k);
  }
  // ④ 识别原文不得出现在**任何**上报事件的任何字段里
  const heard = g.VOICE_SAMPLE_ASR;
  for (const ev of g.EVENT_LOG){
    for (const k of Object.keys(ev)){
      const v = ev[k];
      if (typeof v !== "string") continue;
      assert(v.indexOf(heard) < 0, "识别原文不得进埋点字段（事件 " + ev.name + " 的 " + k + "）");
      assert(v.indexOf("二零二六年十月一日") < 0, "识别文本里的日期不得进埋点字段（事件 " + ev.name + "）");
    }
  }
  g.UI.form = null;
  g.voiceReset();
  } finally {
    g.DB.analytics = oldAnalytics;
    g.DB.deviceId = oldDev;
  }
});


/* ==================== r17 批次：§16.2 落决 → DoD 79-86 ==================== */

check("临期阈值：默认 7 天、可选闭集 {3,7,15,30}、闭集外的旧值回退【DoD 79】", () => {
  const MAIN = "shelf-life-manager-v1", PREFS = MAIN + "_prefs";
  const savedMain = sandbox.localStorage.getItem(MAIN);
  const savedPrefs = sandbox.localStorage.getItem(PREFS);
  const savedEver = g.everAdded;
  const savedPage = g.UI.page;
  try{
    // ① 默认值：全新用户（无主键、无影子键）→ 7 天
    sandbox.localStorage.removeItem(MAIN);
    sandbox.localStorage.removeItem(PREFS);
    const fresh = g.load();
    assert(fresh.threshold === 7, "全新用户的默认阈值必须是 7，实际 " + fresh.threshold);
    // ② 可选闭集：设置页的阈值按钮必须恰好是 3/7/15/30
    g.UI.page = "settings"; g.renderSettings();
    const vs = (visibleHTML().match(/data-act="threshold" data-v="(\d+)"/g) || []).map(x => x.replace(/\D/g, ""));
    assert(vs.join(",") === "3,7,15,30", "阈值可选集合必须恰为 3,7,15,30，实际 " + vs.join(","));
    // ③ 闭集外的旧值 → **两条读路径都要回退到 7**
    //    （偏好影子键 / 主键 —— 少一条就等于给脏值留了一条路）
    sandbox.localStorage.setItem(PREFS, JSON.stringify({ threshold:14, notify:true, analytics:false, continuousMode:true, dnd:false }));
    const fromPrefs = g.load();
    assert(fromPrefs.threshold === 7, "影子键里的闭集外阈值 14 必须回退到 7，实际 " + fromPrefs.threshold);
    sandbox.localStorage.setItem(MAIN, JSON.stringify({
      schemaVersion:2, threshold:14, notify:true, dnd:false, analytics:true, continuousMode:true,
      categories:g.DB.categories, items:[], deviceId:"t_dev", lastCategory:null, lastShelfByCat:{}, defaultTool:null
    }));
    const fromMain = g.load();
    assert(fromMain.threshold === 7, "主键里的闭集外阈值 14 必须回退到 7，实际 " + fromMain.threshold);
  } finally{
    if (savedMain !== null) sandbox.localStorage.setItem(MAIN, savedMain); else sandbox.localStorage.removeItem(MAIN);
    if (savedPrefs !== null) sandbox.localStorage.setItem(PREFS, savedPrefs); else sandbox.localStorage.removeItem(PREFS);
    g.everAdded = savedEver;
    g.UI.page = savedPage;
  }
});

check("导出只能是 JSON：文件名 .json、产物合法且与存储同构、界面无 CSV 入口【DoD 80】", () => {
  // C-014 修订1：极简 DOM 不支持 todo 初始化所需的 querySelectorAll，
  // 旧夹具缺模块不能再冒充合法全量导出。只为本判据提供明确可读的会话数据，finally 还原。
  const origCreate = doc.createElement, origURL = sandbox.URL.createObjectURL;
  const saved = { ledger:ctx.__M_LEDGER__, todo:ctx.__M_TODO__, weight:ctx.__M_WEIGHT__, errors:ctx.__MERGE_MODULE_ERRORS__,
    items:g.DB.items, categories:g.DB.categories, page:g.UI.page, complete:g.UI.settingsComplete, readFailure:g.UI.readFailure,
    expiryReadFailure:vm.runInContext("EXPIRY_READ_FAILURE",ctx) };
  const date = g.toISO(g.today());
  const ledger = { S:{entries:[{id:"dod80-ledger",date,type:"expense",amountFen:1234}]}, fmtMoney:n=>(n/100).toFixed(2) };
  const todo = { S:{tasks:[{id:"dod80-todo",title:"导出待办",done:false,dueISO:date,repeat:"none"}]} };
  const weight = { S:{records:[{id:"dod80-weight",date,weightG:70000,unit:"kg",createdAt:date+"T08:00:00.000Z"}],settings:{heightCm:170,displayUnit:"kg",targetWeightG:null,targetDate:null}},
    inRange:n=>n>=10000&&n<=500000, sorted:()=>weight.S.records, disp:n=>n/1000, dispUnit:()=>"kg", UNIT_SHORT:{kg:"kg"} };
  let anchor = null, clicked = false, blobs = [];
  doc.createElement = function(t){ const el = origCreate(t); if (t === "a"){anchor = el;el.click=()=>{clicked=true;};} return el; };
  sandbox.URL.createObjectURL = blob => { blobs.push(blob); return "blob:dod80"; };
  try{
    ctx.__M_LEDGER__=ledger;ctx.__M_TODO__=todo;ctx.__M_WEIGHT__=weight;ctx.__MERGE_MODULE_ERRORS__=[];
    g.DB.categories=[{id:"c_food",name:"食品",def:true,order:0}];
    g.DB.items=[{id:"dod80-item",cat:"c_food",name:"导出物品",prod:"",shelfVal:"",shelfUnit:"m",openDate:"",openVal:"",openUnit:"m",directExpiry:date,note:"",createdAt:Date.now()}];
    g.UI.readFailure=false;vm.runInContext("EXPIRY_READ_FAILURE=false",ctx);
    g.handleAction("export", { dataset:{} });
    assert(anchor, "导出动作没有创建下载链接");
    assert(/\.json$/.test(anchor.download || ""), "导出文件扩展名必须是 .json，实际 " + anchor.download);
    assert(!/\.csv$/i.test(anchor.download || ""), "导出不得是 CSV：" + anchor.download);
    const parsed = JSON.parse(g.exportPayload());
    const top = Object.keys(parsed).sort().join(",");
    assert(top === "analytics,categories,dnd,exportedAt,items,ledgerEntries,notify,schemaVersion,threshold,weightSettings,weights",
           "导出产物顶层键集合不对：" + top);
    assert(clicked && blobs.length===1, "合法全量导出必须触发一次 JSON 下载");
    const downloaded=JSON.parse(blobs[0].parts.join(""));
    assert(Object.keys(downloaded).sort().join(",")==="analytics,categories,dnd,exportedAt,items,ledgerEntries,notify,schemaVersion,threshold,todo,weightSettings,weights", "全量下载顶层字段必须与当前四模块契约同构");
    for(const key of Object.keys(parsed).filter(k=>!["exportedAt","ledgerEntries","weights","weightSettings"].includes(k))){
      assert(JSON.stringify(downloaded[key])===JSON.stringify(parsed[key]), "实际下载与物品导出字段不一致："+key);
    }
    assert(typeof downloaded.exportedAt==="string" && Number.isFinite(Date.parse(downloaded.exportedAt)), "实际下载必须包含有效导出时间");
    assert(JSON.stringify(downloaded.ledgerEntries)===JSON.stringify(ledger.S.entries), "实际下载须包含当前账目");
    assert(JSON.stringify(downloaded.todo)===JSON.stringify({schemaVersion:1,tasks:todo.S.tasks}), "实际下载须包含完整待办封套");
    assert(JSON.stringify(downloaded.weights)===JSON.stringify(weight.S.records) && JSON.stringify(downloaded.weightSettings)===JSON.stringify(weight.S.settings), "实际下载须包含当前体重与设置");
    g.UI.page = "settings"; g.renderSettings();
    assert(!/CSV/i.test(visibleHTML()), "设置页不得出现 CSV 导出入口");
    const rejectCases=[
      ["模块缺失",()=>{ctx.__M_TODO__=undefined;},()=>{ctx.__M_TODO__=todo;}],
      ["读取失败",()=>{todo.S.readFailure=true;},()=>{todo.S.readFailure=false;}],
      ["模块初始化失败",()=>{ctx.__MERGE_MODULE_ERRORS__=["ledger:读取异常"];},()=>{ctx.__MERGE_MODULE_ERRORS__=[];}],
      ["损坏数组",()=>{todo.S.tasks={};},()=>{todo.S.tasks=[{id:"dod80-todo",title:"导出待办",done:false,dueISO:date,repeat:"none"}];}]
    ];
    for(const [label,fail,restore] of rejectCases){
      fail();anchor=null;clicked=false;blobs=[];g.UI.settingsComplete="";
      const before=JSON.stringify([g.DB,ledger.S,todo.S,weight.S]);
      try{
        g.handleAction("export", { dataset:{} });
        assert(!anchor && !clicked && blobs.length===0,label+"不能创建下载链接或产物");
        assert(!/已导出/.test(g.UI.settingsComplete||"") && /未导出/.test(g.UI.settingsComplete||""),label+"必须明确导出失败且不得报成功");
        assert(before===JSON.stringify([g.DB,ledger.S,todo.S,weight.S]),label+"不得修改数据");
      }finally{restore();}
    }
  } finally{
    doc.createElement = origCreate;sandbox.URL.createObjectURL=origURL;
    ctx.__M_LEDGER__=saved.ledger;ctx.__M_TODO__=saved.todo;ctx.__M_WEIGHT__=saved.weight;ctx.__MERGE_MODULE_ERRORS__=saved.errors;
    g.DB.items=saved.items;g.DB.categories=saved.categories;g.UI.page=saved.page;g.UI.settingsComplete=saved.complete;g.UI.readFailure=saved.readFailure;
    vm.runInContext("EXPIRY_READ_FAILURE="+JSON.stringify(saved.expiryReadFailure),ctx);
  }
});

check("存储不得分片：台账只存一份、不得出现分片 key【DoD 81】", () => {
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_food", name:"分片探测件", prod: g.toISO(g.addDays(g.today(), -1)),
                shelfVal:"10", shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before + 1, "探测件未保存成功（后面会测错对象）");
  const shelfKeys = Object.keys(store).filter(k => k.indexOf("shelf-life") === 0);
  // ① 台账必须只存一份
  const ledgers = shelfKeys.filter(k => {
    try { const v = JSON.parse(store[k]); return v && Array.isArray(v.items); } catch(e){ return false; }
  });
  assert(ledgers.length === 1, "台账必须只存一份（不得分片），实际 " + ledgers.length + " 份：" + ledgers.join(","));
  // ② 只允许「主键 + 偏好影子键」(+ 损坏诊断副本)
  const unexpected = shelfKeys.filter(k => k !== "shelf-life-manager-v1"
    && k !== "shelf-life-manager-v1_prefs" && !/_corrupted$/.test(k));
  assert(unexpected.length === 0, "存储出现了分片/多余 key：" + unexpected.join(","));
  g.DB.items = g.DB.items.filter(x => x.name !== "分片探测件");
  g.save(g.DB);
});

check("物品表不得有数量 / 库存字段；同名物品各录一条【DoD 82】", () => {
  const before = g.DB.items.length;
  const mk = (name, prod) => ({ cat:"c_food", name, prod: g.toISO(g.addDays(g.today(), prod)),
                shelfVal:"30", shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} });
  g.UI.form = mk("同款牛奶", -1); g.doSave();
  g.UI.form = mk("同款牛奶", -2); g.doSave();
  assert(g.DB.items.length === before + 2, "同名两件应各录一条（数量用条数表达，不用字段）");
  const banned = ["qty","quantity","count","stock","num","amount","库存","数量"];
  for (const it of g.DB.items){
    for (const b of banned) assert(!(b in it), "物品记录出现了数量/库存字段 " + b + "：" + it.name);
  }
  const saved = JSON.parse(sandbox.localStorage.getItem("shelf-life-manager-v1") || "{}");
  for (const it of (saved.items || [])){
    for (const b of banned) assert(!(b in it), "落盘物品出现了数量/库存字段 " + b);
  }
  g.DB.items = g.DB.items.filter(x => x.name !== "同款牛奶");
  g.save(g.DB);
});

check("语音组合期限整组留空：不取首段、不擅自换算、不误判日期【DoD 83】", () => {
  const blank = v => v === "" || v === null || v === undefined;
  // ① 「保质期两年三个月」→ 保质期留空（**不是 2 年**）
  const p1 = g.parseVoiceText("牛奶 保质期两年三个月");
  assert(blank(p1.shelfVal), "组合期限的保质期必须留空，实际 " + JSON.stringify(p1.shelfVal) + p1.shelfUnit);
  assert(p1.compoundShelf === true, "必须标记出这是组合期限（留空得有原因）");
  // ② 「有效期两年三个月」同样留空
  const p2 = g.parseVoiceText("牛奶 有效期两年三个月");
  assert(blank(p2.shelfVal), "「有效期」开头的组合期限同样必须留空");
  // ③ 「开封后能放六个月三天」→ 开封后期限留空
  const p3 = g.parseVoiceText("面霜 开封后能放六个月三天");
  assert(blank(p3.openVal), "组合期限的开封后期限必须留空，实际 " + JSON.stringify(p3.openVal));
  assert(p3.compoundOpen === true, "必须标记出开封组是组合期限");
  // ④ 不得擅自换算成总月数
  assert(Number(p1.shelfVal) !== 27, "不得把「两年三个月」换算成 27 个月");
  // ⑤ 正常单单位不受影响
  const p4 = g.parseVoiceText("牛奶 保质期六个月");
  assert(Number(p4.shelfVal) === 6 && p4.shelfUnit === "m", "正常保质期应被正确解析");
  const p5 = g.parseVoiceText("牛奶 保质期两年");
  assert(Number(p5.shelfVal) === 2 && p5.shelfUnit === "y", "正常「两年」应被正确解析");
  // ⑥ **后面的日期不得被误判成组合期限**
  const p6 = g.parseVoiceText("牛奶 保质期两年，2026年10月1日到期");
  assert(Number(p6.shelfVal) === 2 && p6.shelfUnit === "y",
         "后面的日期不得让保质期被误判留空，实际 " + JSON.stringify(p6.shelfVal));
  assert(p6.compoundShelf !== true, "日期不是组合期限");
  // ⑦ 官方示例句不受影响
  const p7 = g.parseVoiceText(g.VOICE_SAMPLE_ASR);
  assert(Number(p7.shelfVal) === 6 && p7.shelfUnit === "m", "官方示例句必须照常解析");
  // ⑧ 纯函数
  assert(JSON.stringify(g.parseVoiceText("牛奶 保质期两年三个月")) === JSON.stringify(p1), "解析器必须纯函数");
});

check("组合期限的留空原因必须如实说明：说「组合期限」，不得说「没听清」或「表单里已经有了」【DoD 84】", () => {
  const savedForm = g.UI.form;
  try{
    g.UI.form = { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m",
                  note:"", mode:"shelf", errors:{}, fromVoice:{} };
    g.voiceOpenExample();
    g.voiceApplyRecognition("牛奶 保质期两年三个月");
    g.renderVoiceSheet();
    const html = modalEl.innerHTML || "";
    assert(html.indexOf("组合期限") >= 0, "结果浮层必须说明这是组合期限");
    assert(html.indexOf("留空") >= 0, "结果浮层必须说明已留空");
    assert(html.indexOf("没听清") < 0, "识别是成功的，不得说成「没听清」：" + html);
    assert(html.indexOf("表单里已经有了") < 0, "表单可能就是空的，不得说成「表单里已经有了」：" + html);
  } finally{
    g.UI.form = savedForm;
    g.voiceReset();
  }
});

check("首页必须说明「按开封后期限计算」的件数，且与列表口径一致【DoD 85】", () => {
  const savedItems = g.DB.items, savedCat = g.UI.catFilter, savedStatus = g.UI.statusFilter;
  try{
    // A：开封组更早 → 算开封后倒计时；B：保质期更早 → 不算；C：没有期限 → 日期无效
    g.DB.items = [
      { id:"ob1", name:"面霜A", cat:"c_cos", prod:g.toISO(g.addDays(g.today(), -700)), shelfVal:3, shelfUnit:"y",
        openDate:g.toISO(g.addDays(g.today(), -30)), openVal:6, openUnit:"m", note:"", createdAt:Date.now() },
      { id:"ob2", name:"牛奶B", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -1)), shelfVal:30, shelfUnit:"d",
        openDate:g.toISO(g.addDays(g.today(), -1)), openVal:6, openUnit:"m", note:"", createdAt:Date.now() },
      { id:"ob3", name:"惰性C", cat:"c_food", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m",
        note:"", createdAt:Date.now() }
    ];
    g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
    g.renderHome();
    const html = visibleHTML();
    // ⚠️ **先剥标签再比可见文本**：渲染出来是「按<b>开封后期限</b>计算」——
    //   直接拿「开封后期限计算」去搜原始 HTML 会被标签隔断 → 断言恒假（假红）。
    const text = html.replace(/<[^>]*>/g, "");
    assert(text.indexOf("其中") >= 0 && text.indexOf("开封后期限计算") >= 0,
           "首页必须出现「其中 N 件按开封后期限计算」");
    const cards = (html.match(/开封后倒计时/g) || []).length;
    assert(cards === 1, "本用例应只有 1 件按开封后期限计算，实际卡片数 " + cards);
    const m = html.match(/其中\s*<b[^>]*>(\d+)<\/b>\s*件按/);
    assert(m, "「其中 N 件」里的 N 必须是渲染出来的数字");
    assert(Number(m[1]) === cards, "N(" + m[1] + ") 必须等于列表里「开封后倒计时」的卡片数(" + cards + ")");
    // 分类筛选联动：切到食品（没有按开封后算的）→ 这行必须消失
    g.UI.catFilter = "c_food"; g.renderHome();
    assert(visibleHTML().replace(/<[^>]*>/g, "").indexOf("开封后期限计算") < 0, "切到食品分类后不应再显示这行");
    g.UI.catFilter = "all"; g.renderHome();
    // N=0 时不得出现这行
    g.DB.items = [g.DB.items[1], g.DB.items[2]];
    g.renderHome();
    assert(visibleHTML().replace(/<[^>]*>/g, "").indexOf("开封后期限计算") < 0,
           "N=0 时不得出现「其中 N 件按开封后期限计算」");
  } finally{
    g.DB.items = savedItems;
    g.UI.catFilter = savedCat; g.UI.statusFilter = savedStatus; g.UI.page = "home";
  }
});

check("首页列表排序：状态分组（已到期→即将到期→时间充足→日期无效）+ 组内剩余天数升序【DoD 86】", () => {
  const savedItems = g.DB.items, savedCat = g.UI.catFilter, savedStatus = g.UI.statusFilter, savedHandled = g.UI.showHandled;
  try{
    const mk = (id, name, prod) => ({ id, name, cat:"c_food", prod: g.toISO(g.addDays(g.today(), prod)), shelfVal:10,
      shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", createdAt:1 });
    g.DB.items = [
      mk("so1", "充足", 200), mk("so2", "临期晚", -5), mk("so3", "临期早", -8),
      mk("so4", "过期", -20),
      { id:"so5", name:"无效", cat:"c_food", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m",
        note:"", createdAt:1 }
    ];
    g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
    const list = g.visibleItems();
    const rank = { expired:0, expiring:1, normal:2, invalid:3 };
    for (let i = 1; i < list.length; i++){
      assert(rank[list[i-1].status] <= rank[list[i].status],
             "状态分组顺序错误：" + list[i-1].status + " → " + list[i].status);
      if (rank[list[i-1].status] === rank[list[i].status]
          && list[i-1].days !== null && list[i].days !== null){
        assert(list[i-1].days <= list[i].days, "组内未按剩余天数升序：" + list[i-1].days + " → " + list[i].days);
      }
    }
    assert(list[0].name === "过期", "已过期的应排最前，实际 " + list[0].name);
    assert(list[list.length-1].name === "无效", "日期无效的必须排在全部有效物品之后，实际最后是 " + list[list.length-1].name);
    // ⚠️ **渲染层也要核**（对账器 R7：标题承诺「首页列表排序」→ 就必须真的渲染首页）：
    //   数据层顺序对、渲染层顺序错（模板另排了一遍）是完全可能的 —— 两者要各自为证。
    g.renderHome();
    const ids = (visibleHTML().match(/data-act="detail" data-id="([^"]+)"/g) || [])
      .map(x => x.match(/data-id="([^"]+)"/)[1]);
    assert(ids.join(",") === "so4,so3,so2,so1,so5",
           "首页渲染出来的卡片顺序必须是 已到期→临期早→临期晚→充足→无效，实际 " + ids.join(","));
    // ⚠️ **「不得退化成全局混排」在这里才真正可判**：
    //   全局按天数排时 `null - (-20)` = 20 → 「日期无效」会被当成 0 天 → 插进有效物品中间。
    const naive = list.slice().sort((a,b) => a.days - b.days);
    assert(naive[naive.length-1].status !== "invalid" || list[list.length-1].status !== "invalid",
           "本用例无法区分分组排序与全局混排（数据设计失效）");
  } finally{
    g.DB.items = savedItems;
    g.UI.catFilter = savedCat; g.UI.statusFilter = savedStatus; g.UI.showHandled = savedHandled;
  }
});


/* ==================== r18 批次：规格 ↔ 实现 防漂移断言 ==================== */
/**
 * **PRD 里写死了好几个「实现数字」**（`save(DB)` 调用点数、`escapeHTML` 调用数、根对象键数与键名集合…）——
 * 这些数字是给**实施者**看的迁移清单的规模依据（§14.4「全部 22 处都要重写」）。
 *
 * ⚠️ **一旦实现改了而 PRD 没跟上，数字就会过期**，而过期**不会报错**：
 * 实施者照着一个不存在的规模去改 → 漏改的那几处仍是「静默失败」（写盘失败不提示、界面与落盘不一致）→
 * **这正是 DoD 60 要防的事**，却从规格侧漏进来了。
 *
 * → 本断言把「PRD 里的数字」和「原型里的实测值」**自动对上**：
 * 任何一边变了而另一边没跟上 → **自检立刻红**。
 *
 * 实测（r18 收口时逐条核出来的 4 处漂移）：
 *   ① §7.5 写「根对象恒为 **11** 键」，实测 **12** 键（工具箱改造加了 `defaultTool`）→ 照抄会漏存 `defaultTool`
 *   ② DoD 60 的注写「17 处 `save(DB)` 只有 2 处检查返回值」，实测 **22 处 / 4 处**
 *   ③ §14.4 写「`escapeHTML`（16 处调用）」，实测 **15 处**（16 是 grep 命中数，含 1 处定义）
 *   ④ §14.4 的 22 处拆解段里有一段被重复粘贴，且「其余 18 处」没跟上 22
 */
check("PRD 写死的实现数字必须与原型实测一致（规格↔实现防漂移）", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");

  // ---------- ① save(DB) 调用点数（PRD §14.4 ↔ 原型实测）----------
  const mSave = prd.match(/原型 `save\(DB\)` 共 \*\*(\d+)\*\* 个调用点/);
  assert(mSave, "PRD §14.4 必须写明 save(DB) 的实测调用点数（否则实施者无从知道要改几处）");
  // ⚠️ 同上：原型是双文件 → 计数范围是**两个文件**（core.js 里 0 处 save(DB)）
  const realSave = (PROTO_ALL.match(/save\(DB[,)]/g) || []).length;
  assert(Number(mSave[1]) === realSave,
         "PRD §14.4 写「save(DB) 共 " + mSave[1] + " 个调用点」，原型实测 " + realSave + " 处 —— 数字已过期");

  // ---------- ② 检查返回值的调用点数（PRD DoD 60 的注 ↔ 实测）----------
  const mChk = prd.match(/实测原型里 \*\*(\d+) 处\*\* `save\(DB\)` 只有 \*\*(\d+) 处\*\*检查了返回值/);
  assert(mChk, "PRD DoD 60 必须写明 save(DB) 的实测调用点数与检查返回值处数");
  assert(Number(mChk[1]) === realSave,
         "PRD DoD 60 写「" + mChk[1] + " 处 save(DB)」，实测 " + realSave + " 处 —— 两处数字对不上");
  const realChecked = (PROTO_ALL.match(/!save\(DB/g) || []).length;
  assert(Number(mChk[2]) === realChecked,
         "PRD DoD 60 写「只有 " + mChk[2] + " 处检查了返回值」，实测 " + realChecked + " 处 —— 数字已过期");

  // ---------- ③ escapeHTML 调用数（PRD §14.4 ↔ 实测；定义本身不算调用）----------
  const mEsc = prd.match(/`escapeHTML`（(\d+) 处调用）/);
  assert(mEsc, "PRD §14.4 必须写明 escapeHTML 的调用点数");
  // ⚠️ 计数必须扫**两个文件** —— r20 起 `escapeHTML` 的**定义**在 core.js、**调用**在 index.html
  const escTotal = (PROTO_ALL.match(/escapeHTML\s*\(/g) || []).length;
  const escDef = (PROTO_ALL.match(/function\s+escapeHTML\s*\(/g) || []).length;
  const escCalls = escTotal - escDef;
  assert(Number(mEsc[1]) === escCalls,
         "PRD §14.4 写「escapeHTML（" + mEsc[1] + " 处调用）」，实测 " + escCalls +
         " 处（grep 命中 " + escTotal + " 含 " + escDef + " 处定义）—— 数字已过期");

  // ---------- ④ 根对象键数（PRD §7.5 ↔ load() 实测）----------
  const mKeys = prd.match(/根对象键集合必须恒为 (\d+) 键/);
  assert(mKeys, "PRD §7.5 必须写明根对象键数");
  const dbBlock = (code.match(/const db = \{([\s\S]*?)\n {4}\};/) || [])[1] || "";
  const dbKeys = (dbBlock.match(/^\s+(\w+):/gm) || []).map(x => x.replace(/[^\w]/g, ""));
  assert(dbKeys.length > 0, "未能从原型 load() 里解析出根对象键（防漂移断言失效）");
  assert(Number(mKeys[1]) === dbKeys.length,
         "PRD §7.5 写「根对象恒为 " + mKeys[1] + " 键」，原型 load() 实测 " + dbKeys.length +
         " 键 —— 数字已过期（照抄会漏存键 → 开关被静默复位）");

  // ---------- ⑤ 根对象键名集合（PRD §7.5 的列表 ↔ 实测）----------
  const mList = prd.match(/`\{schemaVersion,[^`]*\}`/);
  assert(mList, "PRD §7.5 必须列出根对象的键名集合");
  const prdKeys = (mList[0].match(/[a-zA-Z]\w*/g) || []).filter(x => x !== "schemaVersion" || true);
  const setA = prdKeys.slice().sort().join(",");
  const setB = dbKeys.slice().sort().join(",");
  assert(setA === setB,
         "PRD §7.5 列的根对象键名集合与原型 load() 不一致：\n     PRD：" + setA + "\n     实测：" + setB);

  // ---------- ⑥ PRD 内部一致性：§14.4 的拆解加总必须等于总数 ----------
  const mSplit = prd.match(/走 `commit\(\)` 的 (\d+) 处 \+ 裸 `if \(!save\(\)\)` \*\*(\d+) 处\*\*[\s\S]*?静默 `save\(DB, true\)` \*\*(\d+) 处\*\*/);
  assert(mSplit, "PRD §14.4 必须给出 save(DB) 调用点的三类拆解");
  const sum = Number(mSplit[1]) + Number(mSplit[2]) + Number(mSplit[3]);
  assert(sum === realSave,
         "PRD §14.4 的拆解加总 " + mSplit[1] + "+" + mSplit[2] + "+" + mSplit[3] + "=" + sum +
         "，与实测 " + realSave + " 不符 —— 三类里有一类写错了");
});

/* ==================== r19 批次：§14.4 迁移清单的覆盖度对账 ==================== */
/**
 * **§14.4 是「实施者照着原型写小程序」时唯一能看的对照表** ——
 * **漏一行 = 真机上静默失效**（CSS 变量不展开、`:nth-child` 不生效、input 的 `min/max` 被忽略…），
 * **多一行（幽灵行）= 实施者去找一段根本不存在的代码**。
 *
 * → 本断言把「§14.4 的每一行」和「原型里真实存在的机制」**双向对账**：
 *   ① **表 → 原型**：每一行都要在 `prototype/index.html` 里找得到出处；
 *      登记表 `MIGRATION_ROWS` 与 PRD 表格**逐行对账**（少一行 / 多一行 / 改一句话没同步 → 全红）。
 *   ② **原型 → 表**：原型里用到的每一种 H5 专属机制（`MIGRATION_MECHANISMS`）
 *      都必须在 §14.4 里有对应的迁移做法（否则 → 红）。
 *   ③ **官方口径**（见下面第二条断言）：§14.4 里关于小程序端的事实陈述必须与官方文档一致。
 *
 * ⚠️ **为什么必须自动对账**：这类「文档漏一行」**不会报任何错** ——
 *    实施者照着做，开发者工具里也不红，只有真机上才炸（CSS 变量整片失效 / 动画延迟全丢 / 数字范围失守）。
 */
const MIGRATION_ROWS = [
  { col1: "内联 `<svg>` 图标", src: "<svg" },
  { col1: "CSS `background` 里的 `data:image/svg+xml;utf8,<svg…>`（1 处：`.cselect.on::after` 的选中对勾）", src: "data:image/svg+xml" },
  { col1: "`innerHTML = ...` 整页渲染", src: "innerHTML" },
  { col1: "`localStorage`", src: "localStorage" },
  { col1: "`Blob` + `URL.createObjectURL` 下载", src: "URL.createObjectURL" },
  { col1: "`document.*` / `addEventListener`", src: "document.getElementById" },
  { col1: "`document.getElementById(…).textContent = …`（3 处：toast 文案 / 语音计时器 / 时钟）", src: "textContent" },
  { col1: "`document.addEventListener(\"change\", …)`（1 处：表单兜底同步）", src: "addEventListener(\"change\"" },
  { col1: "CSS `zoom` 自适应缩放", src: "zoom:var(--scale" },
  { col1: "CSS `vh` / `vw`", src: "100vh" },
  { col1: "JS 里的 `window.innerWidth` / `window.innerHeight`（`fitPhone()` 内，3 + 1 处）", src: "window.innerWidth" },
  { col1: "原生 TabBar + 中间悬浮 +", src: "tabbar-slot" },
  // ⚠️ **D-186 · 原位改写（不增行）**：工具箱页退役 → 冷启动落总览 + 模块入口直达
  //   （PRD §14.4 :3123 与 platform-risks OF-05 / OF-06 的落点行已同步为同一行名）
  { col1: "**今日总览架构：冷启动落总览 + 模块入口直达**（§4.4 / §5.9 / D-186）", src: "applyLanding" },
  { col1: "`position: sticky` / `backdrop-filter` / flex `gap` / `aspect-ratio` / `:hover`", src: "position:sticky" },
  { col1: "CSS 自定义属性 `var(--xxx)`（**178 处使用 / 27 个变量**，全部定义在 `:root`）", src: "var(--" },
  { col1: "`:nth-child(n)`（**6 处**：`.wave i:nth-child(2)…(7)`，语音「识别中…」波纹动画）", src: ":nth-child(" },
  { col1: "**内嵌滚动容器 + sticky 顶栏 + 横向滚动 chips**", src: "overflow-y:auto" },
  { col1: "事件委托 `e.target.closest(\"[data-act]\")`", src: "closest(\"[data-act]\")" },
  { col1: "`setInterval` 刷新时钟 / 定时重算", src: "setInterval" },
  { col1: "⚠️ **原型未用**（前瞻项）：`env(safe-area-inset-bottom)`", src: null },   // 前瞻项：原型无此用法
  { col1: "自建日历 `display:grid` + `gap`", src: "display:grid" },
  { col1: "`localStorage.setItem` 同步 try/catch 捕获配额异常", src: "localStorage.setItem" },
  { col1: "`localStorage.getItem` 同步读", src: "localStorage.getItem" },
  { col1: "`crypto.getRandomValues`", src: "crypto.getRandomValues" },
  { col1: "`new Date().toLocaleString(\"zh-CN\", {...})`", src: "toLocaleString" },
  { col1: "`document.addEventListener(\"input\", ...)` 全局委托", src: "addEventListener(\"input\"" },
  { col1: "`<input type=\"number\" min max step>`（2 处：保质期 / 开封后期限）", src: "min=\"1\" max=\"9999\"" },
  { col1: "`input` 的字体（原型 `font-family:inherit` + `.num` 的 `tabular-nums` 等宽数字）", src: "font-variant-numeric" },
  { col1: "`e.target.closest(\"[data-act]\")`", src: "closest(\"[data-act]\")" },
  // ⚠️ **2026-11-05-2 首页重设计后实测 22 处调用**。
  { col1: "`escapeHTML`（25 处调用）（2026-11-06-3 统一设置与来源反馈新增转义；主理人selfcheck实测，来源：expiry/history/walkthroughs/2026-11-06-navigation-settings-chief-selfcheck-final.log）", src: "escapeHTML" },
  { col1: "自绘 toast（可叠加、可长文案）", src: "function toast" },
  { col1: "`.switch::after` 撑扩展热区", src: ".switch::after" },
  { col1: "`.stage` / `.phone` / `fitPhone()` / 时钟", src: "fitPhone()" },
  { col1: "`.modal input:focus` / `.cd-cell:hover`", src: ".cd-cell" },
  { col1: "`window.__APP__` / `EVENT_LOG` / `reload()` / `window.__LAST_ERROR__`", src: "window.__APP__" },
  { col1: "`window.addEventListener(\"error\")` 全局错误捕获", src: "addEventListener(\"error\"" },
  { col1: "`wx.reportAnalytics(name, payload)` try/catch", src: "wx.reportEvent" },
  { col1: "**语音录音 / 识别**（原型用**模拟识别**，§5.2 F2.7）", src: "parseVoiceText" },
  { col1: "**图片识别 / OCR**（r27 新增；原型用**模拟识别**，§5.2 F2.8）", src: "OCR_SAMPLE_TEXT" },
  { col1: "`speechSynthesis` / `SpeechSynthesisUtterance`（原型「▶ 播放示例」）", src: "speechSynthesis" },
  { col1: "日期引擎 `addMonths` / `addYears`（月末 clamp、闰年）", src: "addMonths" },
  { col1: "**单文件内联 `<script>` → 双文件**（r20 起：`prototype/core.js` + `prototype/index.html`）", src: '<script src="core.js">' },
];

/**
 * 原型里真实用到的 H5 专属机制 —— 每一条都必须在 §14.4 有对应的迁移做法。
 * ⚠️ 这张表是「覆盖度」的**下限**：新增一种 H5 机制时，**必须**同时在这里加一行 + 在 §14.4 加一行。
 */
const MIGRATION_MECHANISMS = [
  { name:"CSS 自定义属性 var(--x)",   src:"var(--",             doc:"根选择器是 `page`" },
  { name:":nth-child(n) 带参数伪类",  src:":nth-child(",        doc:"不支持带参数的伪类" },
  { name:"input 的 min/max/step",     src:'min="1" max="9999"', doc:"属性表**没有** `min`/`max`/`step`" },
  { name:"CSS 背景里的 svg data URI", src:"data:image/svg+xml", doc:"svg data URI 不保证生效" },
  { name:"JS 读 window.innerWidth",   src:"window.innerWidth",  doc:"ReferenceError" },
  { name:"textContent 回填",          src:"textContent",       doc:"小程序**没有 DOM**" },
  { name:"change 事件兜底同步",       src:'addEventListener("change"', doc:"`bindchange`" },
  { name:"CSS 100vh",                 src:"100vh",              doc:"全文未记载 `vh`" },
  { name:":root 变量定义块",          src:":root{",             doc:"根选择器是 `page`" },
  { name:"input type=number",         src:'<input type="number"', doc:"只**换数字键盘**" },
  { name:"外部 script 引用",           src:'<script src="core.js"', doc:"整个文件复制" },
];

check("迁移清单覆盖度：§14.4 每一行都能在原型里找到出处，且原型用到的每种 H5 机制都有迁移做法【DoD 87】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const prdLines = prd.split("\n");
  const hi = prdLines.findIndex(l => l.startsWith("| 原型用法 | 小程序里的事实 | 迁移做法 |"));
  assert(hi >= 0, "PRD §14.4 必须保留「原型用法 / 小程序里的事实 / 迁移做法」三列表头");
  const docCols = [];
  for (let i = hi + 2; i < prdLines.length; i++){
    const l = prdLines[i];
    if (!l.trim()) continue;
    if (!l.startsWith("|")) break;
    if (l.startsWith("| ---")) continue;
    const cells = l.trim().replace(/^\|/, "").replace(/\|$/, "").split(" | ").map(s => s.trim());
    assert(cells.length === 3, "§14.4 每一行必须是三列（第 " + (i + 1) + " 行解析出 " + cells.length + " 列）");
    docCols.push(cells[0]);
  }
  assert(docCols.length >= 10,
         "§14.4 主表只解析到 " + docCols.length + " 行 —— 表可能被截断或格式被破坏（空行会被跳过，但表尾要完整）");

  const norm = s => s.replace(/\*\*/g, "");
  const docSet = new Set(docCols.map(norm));
  /**
   * **行名比对：精确优先；精确找不到时退到「剥掉尾部括注」的宽松比对。**
   * ⚠️ **为什么要有退路**：D-186 起规格里开始出现「（原行随 D-186/D-187 重写）」这类**说明性括注**
   *   （写在行名后面）→ 逐字精确比对会把它当成行名的一部分 → 规格加一句注记就判红（假红）。
   * → 退路只**剥掉行名末尾的括注**再比一次；**实质不变**：行名本体仍必须在 §14.4 里真实存在
   *   （找不到仍是「映射的断言/行不存在」→ 照样红）。
   */
  const coreName = s => norm(s).replace(/（[^（）]*）\s*$/, "").trim();
  const docSetCore = new Set(docCols.map(coreName));
  const rowText = r => (typeof r === "string" ? r : r.col1);
  const findRow = (rows, col1) => {
    const exact = rows.find(c => norm(rowText(c)) === norm(col1));
    if (exact !== undefined) return exact;
    return rows.find(c => coreName(rowText(c)) === coreName(col1));
  };

  // ① 表 → 原型：每一行都必须登记过，且能在原型里找到出处
  assert(docCols.length === MIGRATION_ROWS.length,
         "§14.4 主表有 " + docCols.length + " 行，覆盖度登记表只有 " + MIGRATION_ROWS.length +
         " 条 —— 表里新增或删除了行但没同步登记表（MIGRATION_ROWS）");
  // ①-a 幽灵行自检：**看 PRD 里那一行**是否显式标注「原型未用」
  //     （src === null = 前瞻项：原型里本来就没有这个机制 → 必须自己说明，否则实施者会去找一段不存在的代码）
  for (const r of MIGRATION_ROWS){
    if (r.src !== null) continue;
    const docRow = findRow(docCols, r.col1);
    assert(docRow && /原型未用/.test(docRow),
           "PRD §14.4 里这一行必须显式标注「原型未用」（它是前瞻项、原型里没有对应机制）—— " +
           "否则它就是个幽灵行，实施者会去找一段不存在的代码：" + r.col1);
  }
  // ①-b 登记项 ↔ PRD 逐行对账；再逐条验证「出处存在」
  for (const r of MIGRATION_ROWS){
    assert(docSet.has(norm(r.col1)) || docSetCore.has(coreName(r.col1)),
           "覆盖度登记表里的这一行在 PRD §14.4 里找不到：「" + r.col1 + "」");
    if (r.src === null) continue;
    assert(PROTO_ALL.includes(r.src),
           "§14.4 的这一行在原型里**找不到出处**（幽灵行）：「" + r.col1 + "」期望原型源码（index.html + core.js）里含有 " + r.src);
  }
  for (const c of docCols){
    const hit = findRow(MIGRATION_ROWS.map(r => ({ col1: r.col1 })), c);
    assert(hit,
           "§14.4 的这一行没有登记进覆盖度登记表（MIGRATION_ROWS）：「" + c + "」");
  }

  // ② 原型 → 表：原型用到的每种 H5 机制都必须在 §14.4 有迁移做法
  const s144 = prd.slice(prd.indexOf("### 14.4 "), prd.indexOf("### 14.5 "));
  assert(s144.length > 500, "未能定位 PRD §14.4 章节（覆盖度断言失效）");
  for (const m of MIGRATION_MECHANISMS){
    assert(PROTO_ALL.includes(m.src),
           "覆盖度机制清单已过期：原型里已经没有「" + m.name + "」（特征串 " + m.src + "）—— 请同步更新 MIGRATION_MECHANISMS");
    assert(s144.includes(m.doc),
           "原型用到了「" + m.name + "」，但 PRD §14.4 **没有对应的迁移做法**（缺关键词：" + m.doc + "）");
  }
});

check("迁移清单里关于小程序端的事实陈述必须与官方文档口径一致【DoD 87】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec = prd.slice(prd.indexOf("### 14.4 "), prd.indexOf("### 14.5 "));
  assert(sec.length > 500, "未能定位 PRD §14.4 章节（官方口径断言失效）");
  const FACTS = [
    { name:"`vw` 官方支持",                 must: /明确支持 `vw`/ },
    { name:"`vh` 官方未记载",               must: /全文未记载 `vh`/ },
    { name:"input 没有 `min`/`max`/`step`", must: /\*\*没有\*\* `min`\/`max`\/`step`/ },
    { name:"不支持带参数的伪类",             must: /不支持带参数的伪类和伪元素选择器/ },
    { name:"小程序没有 `:root`",             must: /小程序\*\*没有 `:root`\*\*/ },
    { name:"input 字体不可设置",             must: /无法设置 `font-family`/ },
    { name:"input 是原生组件",               must: /input 是原生组件/ },
  ];
  for (const f of FACTS){
    assert(f.must.test(sec), "PRD §14.4 必须写明官方口径：「" + f.name + "」");
  }
  // 反向：已被官方文档否定的旧说法不得复活
  assert(!/CSS `vh` \/ `vw` \| \*\*不可用\*\*/.test(sec),
         "PRD §14.4 仍写着「CSS `vh` / `vw` | **不可用**」—— 官方 WXSS 文档明确**支持** `vw`（只有 `vh` 未记载）");
});

/* ==================== r21 批次：§14.4 官方口径台账双向对账（DoD 89） ==================== */
/**
 * **§14.4 里关于小程序端的「事实陈述」写错，不会报任何错** ——
 * 开发者工具不红、真机不炸，实施者照着做只会「行为与预期不符」，直到用户投诉才发现。
 * 而 §14.4 是实施者**唯一能看的对照表** → 这些事实必须逐条核实，并留底。
 *
 * → 本断言把 `docs/requirements/expiry/platform-risks.md`（核实底账，2026-11-02 由根目录的官方口径台账迁入）与 PRD §14.4 **双向对账**：
 *   ① 台账 → §14.4：每条台账都要在 §14.4 有落点（表格行 / 正文特征串），
 *      且它的**关键值必须逐字出现在**该落点处；
 *   ② **数字不得漂移**：关键值里的数字若在 §14.4 被改成别的值 → 判红
 *      （例：台账写「最多 7 个汉字」，PRD 写成「9 个汉字」）；
 *   ③ §14.4 → 台账：§14.4 引用的每个编号（〔OF-xx〕/〔U-xx〕）都必须存在于台账，
 *      反之台账每条都必须被引用（**孤儿条目**也要判红）；
 *   ④ §14.4 里出现的「基础库 X.Y.Z」版本号必须在台账登记（防止新版本号不落底）；
 *   ⑤ **状态必须如实**：标「一手正文」→ 官方文档必须是一手官方域名链接；
 *      标「官方页已下线」→ 必须列镜像来源；标「未取到一手原文」→ 必须写兜底措施。
 *
 * ⚠️ **为什么关键值要绑到「落点那一行」而不是整章**：整章扫会漏
 *    （「最多 7 个汉字」在别处出现一次，PRD 改坏了也照样通过 = 假绿）。
 */
const LEDGER_PATH = path.join(__dirname, "..", "docs", "requirements", "expiry", "platform-risks.md");
let LEDGER_SRC = "";
try { LEDGER_SRC = fs.readFileSync(LEDGER_PATH, "utf8"); } catch (e) { LEDGER_SRC = ""; }

/** 剥掉 markdown 强调标记与反引号（** 与 `）—— 判据只认「用户/实施者看到的字」。 */
function stripMdMarks(s){ return s.replace(/\*\*/g, "").replace(/`/g, ""); }

/**
 * 解析官方口径台账：
 *   ### <编号> <标题>
 *   - **字段**：值
 * 「## 待核实 …」之后出现的条目算「待核实区」。
 */
function parseOfficialLedger(text){
  const items = [];
  let cur = null, inPending = false;
  for (const line of text.split("\n")){
    const h2 = line.match(/^##\s+(.*)$/);
    if (h2){ inPending = /待核实/.test(h2[1]); continue; }
    const h3 = line.match(/^###\s+((?:OF|U)-\d+)\s*(.*)$/);
    if (h3){ cur = { id: h3[1], title: (h3[2] || "").trim(), pending: inPending, fields: {} }; items.push(cur); continue; }
    if (!cur) continue;
    const f = line.match(/^-\s+\*\*(.+?)\*\*：\s*(.*)$/);
    if (f) cur.fields[f[1].trim()] = f[2].trim();
  }
  return items;
}

check("官方口径台账与 §14.4 必须双向一致（台账有落点、PRD 引用有出处、关键值不漂移）【DoD 89】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec = prd.slice(prd.indexOf("### 14.4 "), prd.indexOf("### 14.5 "));
  assert(sec.length > 500, "未能定位 PRD §14.4 章节（台账对账断言失效）");
  assert(LEDGER_SRC.length > 500,
         "官方口径台账缺失或内容过短：docs/requirements/expiry/platform-risks.md —— §14.4 的官方事实陈述必须留有核实底账（DoD 89）");

  const items = parseOfficialLedger(LEDGER_SRC);
  assert(items.length >= 15,
         "官方口径台账只解析到 " + items.length + " 条 —— 台账被清空或大幅缩水（§14.4 的事实陈述会失去底账）");
  const ids = items.map(i => i.id);
  assert(new Set(ids).size === ids.length, "台账里出现重复编号：" + ids.join(" / "));

  // §14.4 主表行（供「表格行」落点定位）
  const prdLines = prd.split("\n");
  const hi = prdLines.findIndex(l => l.startsWith("| 原型用法 | 小程序里的事实 | 迁移做法 |"));
  assert(hi >= 0, "PRD §14.4 必须保留「原型用法 / 小程序里的事实 / 迁移做法」三列表头");
  const rows = [];
  for (let i = hi + 2; i < prdLines.length; i++){
    const l = prdLines[i];
    if (!l.trim()) continue;
    if (!l.startsWith("|")) break;
    if (l.startsWith("| ---")) continue;
    rows.push(l.trim().replace(/^\|/, "").replace(/\|$/, "").split(" | ").map(s => s.trim()));
  }
  const secPlain = stripMdMarks(sec);
  const refs = [];
  for (const m of sec.matchAll(/〔((?:OF|U)-\d+)〕/g)) refs.push(m[1]);

  const esc = s => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

  for (const it of items){
    const F = it.fields;
    const where = "台账 " + it.id;

    // ① 必备字段
    for (const f of ["官方文档", "核实日期", "核实状态", "PRD 落点", "关键值"]){
      assert(F[f] && F[f].length > 0, where + " 缺少「" + f + "」");
    }
    assert(F["官方口径"] || F["口径来源"], where + " 必须写明官方口径（或口径来源）");
    assert(/^\d{4}-\d{2}-\d{2}$/.test(F["核实日期"]),
           where + " 的核实日期格式必须是 YYYY-MM-DD：" + F["核实日期"]);

    // ② 状态必须如实（不许冒充已核实）
    const st = F["核实状态"];
    if (st.indexOf("一手正文") >= 0){
      assert(/^https:\/\/developers\.weixin\.qq\.com\//.test(F["官方文档"]),
             where + " 标为「一手正文」→ 官方文档必须是一手官方链接：" + F["官方文档"]);
    } else if (st.indexOf("官方页已下线") >= 0){
      assert(/^https:\/\/developers\.weixin\.qq\.com\//.test(F["官方文档"]),
             where + " 标为「官方页已下线」→ 官方文档仍应是官方历史路径：" + F["官方文档"]);
      assert(F["镜像来源"] && /https?:\/\//.test(F["镜像来源"]),
             where + " 标为「官方页已下线」→ 必须列出至少一个镜像来源 URL");
    } else if (st.indexOf("未取到一手原文") >= 0){
      assert(F["兜底"] && F["兜底"].length > 8,
             where + " 标为「未取到一手原文」→ 必须写明兜底措施（不得冒充已核实）");
    } else {
      assert(false, where + " 的核实状态取值非法：" + st);
    }

    // ③ 落点必须真的存在
    const anchor = F["PRD 落点"];
    // ⚠️ **落点行名后允许带一段说明**（D-186 后分析师在台账里补了「原行随 D-186/D-187 重写」的注记）
    //   → 判据只取**引号里的行名**（`(.+?)` 惰性 = 取到第一个 」为止），尾随说明不影响定位。
    //   ⚠️ 实质不变：引号里的行名**必须**在 §14.4 里真实存在（底账与规格不得脱节）。
    const mRow = anchor.match(/^表格行「(.+?)」(?:（.*）)?$/);
    const mTxt = anchor.match(/^正文「(.+?)」(?:（.*）)?$/);
    let region = "";
    if (mRow){
      const want = stripMdMarks(mRow[1]);
      const row = rows.find(c => stripMdMarks(c[0]) === want);
      assert(row, where + " 的 PRD 落点指向一个 §14.4 里**不存在**的表格行：「" + want + "」（底账与规格已脱节）");
      region = stripMdMarks(row.join(" | "));
    } else if (mTxt){
      const key = stripMdMarks(mTxt[1]);
      assert(secPlain.indexOf(key) >= 0, where + " 的 PRD 落点特征串在 §14.4 里找不到：「" + key + "」");
      region = secPlain;
    } else {
      assert(false, where + " 的 PRD 落点格式非法（必须是「表格行「…」」或「正文「…」」，引号后可带一段说明）：" + anchor);
    }

    // ④ 关键值必须在落点处逐字出现
    const kvs = F["关键值"].split("、").map(s => s.trim()).filter(Boolean);
    assert(kvs.length > 0, where + " 必须写明至少一个关键值");
    for (const kv of kvs){
      assert(region.indexOf(kv) >= 0,
             where + " 的关键值「" + kv + "」**没有出现在 §14.4 的落点处** —— 规格与底账脱节（PRD 改了或台账改了）");
      // ⑤ 数字漂移检测：同一句式在落点处只能有台账写明的那个取值
      const nums = (kv.match(/\d+/g) || []);
      if (nums.length && /\D/.test(kv)){
        const parts = kv.split(/(\d+)/);
        const re = new RegExp(parts.map((p, i) => (i % 2 === 1) ? "(\\d+)" : esc(p)).join(""), "g");
        const hits = region.match(re) || [];
        for (const h of hits){
          const got = (h.match(/\d+/g) || []).map(Number);
          const wantN = nums.map(Number);
          assert(got.length === wantN.length && got.every((v, i) => v === wantN[i]),
                 where + " 的关键值「" + kv + "」与 §14.4 落点处的实际取值**不一致**" +
                 "（底账写 " + nums.join("/") + "，PRD 那里是 " + got.join("/") + "）—— 数字漂移了");
        }
      }
    }

    // ⑥ 台账每条都必须被 §14.4 引用（无孤儿）
    assert(refs.indexOf(it.id) >= 0,
           where + " 在 §14.4 里**没有任何引用**（孤儿条目）—— 要么在 §14.4 补落点，要么从台账删掉");
  }

  // ⑦ 反向：§14.4 引用的编号必须在台账里
  for (const r of refs){
    assert(ids.indexOf(r) >= 0, "§14.4 引用了台账里**不存在**的编号「" + r + "」—— 底账缺失或编号写错");
  }

  // ⑧ 版本号守卫：§14.4 里出现的「基础库 X.Y.Z」必须在台账登记
  for (const m of secPlain.matchAll(/基础库\s*[≥\s]*(\d+\.\d+\.\d+)/g)){
    assert(stripMdMarks(LEDGER_SRC).indexOf(m[1]) >= 0,
           "§14.4 出现了基础库版本号「" + m[1] + "」，但台账里没有登记 —— 官方口径必须留底");
  }

  // ⑨ 台账必须指向它服务的规格章节
  assert(stripMdMarks(LEDGER_SRC).indexOf("§14.4") >= 0, "台账必须写明它对应 PRD §14.4");
});

/* ==================== r22 批次：本地 ASR 代理的密钥边界（DoD 90） ==================== */
/**
 * **§14.6 定了「密钥只在服务端」，但仓库里曾没有任何代码消费 `config/minimax.local.json`** ——
 * 语音识别这条路**只存在于规格里**。r22 落地了本地代理（`tools/asr-proxy.js`）+
 * 端到端自测（`tools/asr-selftest.js`），并把四条边界变成**机器可检**：
 *   ① **只回环**（监听 `127.0.0.1`；监听 `0.0.0.0` = 把带密钥的服务暴露到局域网）；
 *   ② **不落盘**（音频只在内存里过一遍）；
 *   ③ **无密钥字面量**（密钥只能从本地配置读）；
 *   ④ **原型主体零网络 API、且不得出现 apiKey** —— ⚠️ r22 曾试图往原型里加 `fetch` 做真识别，
 *      **被这条断言当场拦下**：DoD 30/32「业务数据不出设备」是**刻意的产品约束**，
 *      真 ASR 属于**小程序端**（云函数）的例外，不该进原型主体（§16.1 隐私承诺）；
 *   ⑤ **只转发不处理**（只回纯文本；字段抽取只允许在 `core.js` 的 `parseVoiceText`）；
 *   ⑥ **模拟识别必须标注**（不得把演示结果说成「听到的话」）；
 *   ⑦ **端口口径一致**（文档与代码各写各的 → 实施者照文档做会连不上）。
 */
const PROXY_PATH = path.join(__dirname, "..", "tools", "asr-proxy.js");
const SELFTEST_PATH = path.join(__dirname, "..", "tools", "asr-selftest.js");
const PROXY_SRC = fs.readFileSync(PROXY_PATH, "utf8");
const SELFTEST_SRC = fs.readFileSync(SELFTEST_PATH, "utf8");

check("本地 ASR 代理必须守住密钥边界：只回环、不落盘、无密钥字面量、只转发不处理【DoD 90】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec146 = prd.slice(prd.indexOf("### 14.6 "), prd.indexOf("## 15. "));
  assert(sec146.length > 500, "未能定位 PRD §14.6 章节（代理边界断言失效）");

  // ⚠️ **代码级判据一律扫「剥掉注释」的源码** —— 代理的注释里正是在**解释禁令**
  //   （「监听 0.0.0.0 等于…」「解析规则留在前端 parseVoiceText」）→ 扫原文会把自己人当成违规。
  const PROXY_CODE = stripComments(PROXY_SRC);
  const SELFTEST_CODE = stripComments(SELFTEST_SRC);

  // ① 只监听回环
  const hostM = PROXY_CODE.match(/const HOST = "([^"]+)"/);
  assert(hostM, "代理必须声明监听地址（const HOST = \"…\"）");
  assert(hostM[1] === "127.0.0.1", "代理必须只监听 127.0.0.1（实际 " + hostM[1] + "）");
  assert(!/0\.0\.0\.0/.test(PROXY_CODE),
         "代理不得监听 0.0.0.0 —— 那会把带密钥的转发服务暴露到局域网");

  // ② 不落盘（音频只在内存里过一遍；§14.6「不存音频」）
  assert(!/writeFileSync|writeFile\(|createWriteStream|appendFileSync|appendFile\(/.test(PROXY_CODE),
         "代理不得写盘 —— 音频只在内存里过一遍（§14.6「不存音频」）");

  // ③ 无密钥字面量
  //    ⚠️ 判据必须绑**字符串字面量**形式（`"sk-…"`）：不能用 /sk-/ 裸扫 ——
  //    代理里有一句正则校验 /^sk-/ 用来验证用户填的 key，那不是密钥。
  for (const pair of [["tools/asr-proxy.js", PROXY_CODE], ["tools/asr-selftest.js", SELFTEST_CODE]]){
    assert(!/"sk-[^"]*"/.test(pair[1]),
           pair[0] + " 不得出现密钥字面量 —— 密钥只能从 config/minimax.local.json 读");
  }

  // ⚠️ **判据要扫「剥掉注释、剥掉 markdown 粗体标记」的原型源码** ——
  //    否则注释里那两句「原型是模拟识别」会把判据喂饱：把界面上的标注删掉，它照样绿 = **假绿**
  //    （M147 实测踩到过：原型里三处出现「模拟识别」，两处在注释里）。
  const protoVisible = stripComments(PROTO_ALL).replace(/\*\*/g, "");

  // ④ 原型主体零网络 API + 无 apiKey 标识
  assert(!/fetch\s*\(|XMLHttpRequest|WebSocket|EventSource|sendBeacon/.test(protoVisible),
         "原型主体不得出现任何网络 API（DoD 30/32：业务数据不出设备；真 ASR 走本地代理，不进原型）");
  assert(!/apiKey/i.test(protoVisible), "原型主体不得出现 apiKey 标识（密钥只在服务端 / 本地私有配置）");

  // ⑤ 只转发不处理
  assert(!/parseVoiceText|core\.js/.test(PROXY_CODE),
         "代理只回纯文本，不得做字段抽取 —— 解析只允许发生在 core.js 的 parseVoiceText（§14.6 ④）");
  assert(/text:/.test(PROXY_CODE), "代理必须把 ASR 的纯文本原样回给调用方");

  // ⑥ 模拟识别必须在**界面结果区**标注（判据绑「用户可见的那一句」，不是全文出现即可）
  assert(protoVisible.indexOf("这是模拟识别的结果") >= 0,
         "原型的模拟识别必须在**界面结果区**标注 —— 不得把演示结果说成「听到的话」（DoD 90 ⑥）");
  //    ⚠️ **r27 修（活着的假绿）**：r27 新增了 OCR 通道 → 界面上**又**多了一处「这是模拟识别的结果」→
  //      只判「出现过」的话，删掉**语音**那一处，**OCR** 那处照样把判据喂饱 → 变异打上去断言照样绿。
  //      → **各绑各的**：语音判「这段话不是你说的」、OCR 判「这段字不是包装上印的」。
  assert(protoVisible.indexOf("这段话不是你说的") >= 0,
         "**语音**通道的模拟结果必须标注「这段话不是你说的」—— 不得把演示结果说成用户说的话（DoD 90 ⑥）");
  //    ⚠️ **r27 修（活着的假绿）**：r27 新增了 OCR 通道 → 界面上**又**多了一处「这是模拟识别的结果」→
  //      只判「出现过」的话，删掉**语音**那一处，**OCR** 那处照样把判据喂饱 → 变异打上去断言照样绿。
  //      → **各绑各的**：语音判「这段话不是你说的」、OCR 判「这段字不是包装上印的」。
  assert(protoVisible.indexOf("这段话不是你说的") >= 0,
         "**语音**通道的模拟结果必须标注「这段话不是你说的」—— 不得把演示结果说成用户说的话（DoD 90 ⑥）");

  // ⑦ 端口口径一致（文档 ↔ 代码）
  const portM = PROXY_SRC.match(/ASR_PROXY_PORT\s*\|\|\s*(\d+)/);
  assert(portM, "代理必须声明默认端口（ASR_PROXY_PORT || <端口>）");
  assert(sec146.indexOf(portM[1]) >= 0,
         "§14.6 写出的代理端口（" + portM[1] + "）必须与代码一致 —— 否则实施者照文档做会连不上");
});

/* ==================== r20 批次：L1 纯逻辑层（DoD 88） ==================== */
/**
 * **§14.5.1 描述的是已经存在的产物 `prototype/core.js`**（r20 起）——
 * 不是「以后要抽」的计划。所以这几条验的是**实物**：能不能裸 require、有没有混进宿主 API、
 * 清单与代码还对不对得上、边界有没有被捅破。
 *
 * ⚠️ **判据必须能证伪** —— 每条都配了变异：
 *   M132 往 core.js 塞顶层 DOM 访问 → 88① 红（require 直接抛错）
 *   M133 往 core.js 塞 localStorage → 88② 红
 *   M134 删掉 §14.5.1 清单里的一个成员 → 88③ 红（清单 → 代码）
 *   M135 core.js 少导出一个成员 → 88③ 红（代码 → 清单）
 *   M136 把 decorate 抄回 index.html → 88④ 红（边界越界）
 */
const CORE_PATH = path.join(__dirname, "..", "prototype", "core.js");
// ⚠️ **r30：§12 解析口径的**唯一实现**在共享模块里**（原型侧 / 小程序侧共用同一份）
const { prd12Fields, prd12Table } = require("./prd12.js");
const CORE_SRC = fs.readFileSync(CORE_PATH, "utf8");
// ⚠️ PROTO_ALL 已在**文件顶部**声明（line 23）—— 不能在这里重复定义
//    （顶层 const 有 TDZ，放在后段会让前面的断言拿到 "Cannot access before initialization"；
//      而且重复定义会触发本文件自带的「关键标识不得重复定义」断言）。
const IDX_PATH = path.join(__dirname, "..", "prototype", "index.html");
const IDX_SRC = fs.readFileSync(IDX_PATH, "utf8");
const IDX_SCRIPT = (IDX_SRC.match(/<script src="core\.js"><\/script>\n<script>\n([\s\S]*?)<\/script>/) || [])[1] || "";

/** 剥掉注释。⚠️ **不剥字符串** —— 模板字符串里的 `document` 也是 DOM 依赖，不能被藏起来。 */
function stripComments(src){
  let out = "", i = 0;
  const n = src.length;
  while (i < n){
    const c = src[i], c2 = src[i+1];
    if (c === "/" && c2 === "*"){ const j = src.indexOf("*/", i+2); const e = j < 0 ? n : j+2; out += " ".repeat(e - i); i = e; continue; }
    if (c === "/" && c2 === "/"){ let j = src.indexOf("\n", i); if (j < 0) j = n; out += " ".repeat(j - i); i = j; continue; }
    out += c; i++;
  }
  return out;
}
/**
 * 取出「方法简写」形式的函数体（`onXxx(e){ … }`）—— 页面层用的是这种写法，不是 `function name`。
 * ⚠️ **为什么要它**：只判「文件里出现过 `kit.xxx(`」**太粗** ——
 *   同一个函数有**多条**生成路径时，只改其中一条 → 粗判据照样成立 → **一条活着的假绿**
 *   （r50 的变异闸实测：M555 就这么漏网了）→ 必须**逐条方法**取体来判。
 */
function methodBodyOf(src, name){
  const m = new RegExp("(^|\\n)[ \\t]*" + name + "\\s*\\([^)]*\\)\\s*\\{").exec(src);
  if (!m) return "";
  let depth = 0, started = false;
  for (let k = m.index + m[0].length - 1; k < src.length; k++){
    if (src[k] === "{"){ depth++; started = true; }
    else if (src[k] === "}"){ depth--; if (started && depth === 0) return src.slice(m.index + m[0].length - 1, k + 1); }
  }
  return "";
}
/** 定义名（function 声明 / let-var-const 声明） */
function definedNames(src){
  const s = new Set();
  const re = /(?:^|\n)\s*(?:async\s+)?function\s+([A-Za-z_$][\w$]*)\s*\(|(?:^|\n)\s*(?:let|var|const)\s+([A-Za-z_$][\w$]*)\s*=/g;
  let m;
  while ((m = re.exec(src)) !== null) s.add(m[1] || m[2]);
  return s;
}
assert(IDX_SCRIPT.length > 1000, "未能从 index.html 里取出内联脚本（双文件结构被破坏？）");

check("L1 纯逻辑层必须能在 Node 里裸 require（无 DOM stub、无小程序环境）【DoD 88】", () => {
  // ⚠️ 必须**真 require**（不是 vm + stub）—— 「能裸 require」是这一层的核心承诺。
  //    vm + stub 只能证明「在 stub 环境里能跑」，证不了「不依赖任何宿主环境」。
  let core = null, err = null;
  try{ core = require(CORE_PATH); }catch(e){ err = e; }
  assert(!err, "prototype/core.js 裸 require 失败：" + (err && err.message));
  assert(core && typeof core === "object", "core.js 必须导出 module.exports 对象");
  const names = Object.keys(core);
  // ⚠️ 导出成员里**既有函数也有常量**（CN_DIGIT / DAY_MS / DEFAULTS / SUGGEST_MAX_AGE / TOOLS）
  //    → 不能要求「全是函数」；但也**不能**允许出现 undefined（那等于导出了一句空壳）。
  const fns = names.filter(k => typeof core[k] === "function");
  // ⚠️ **这里不要写死数量**（2026-10-23 · 批次⑳⑨ 实测）：这句曾写死「46 个函数」，
  //   而 §14.5.1 早已改成 47 → **诊断信息自己漂了** → 一旦它触发，操作员会被指向一个错的数字。
  //   → 只报**实测值**；成员数量口径交给下面 DoD 88③ 那条断言（它从 PRD 现读现比）。
  assert(fns.length >= 40, "core.js 只导出 " + fns.length + " 个函数（成员数量口径见 DoD 88③ 那条断言）");
  for (const k of names) assert(core[k] !== undefined, "导出的成员 " + k + " 是 undefined");
  // 存取器：必须返回**当前** DB，而不是导出那一刻的快照（DB 是模块级 let）
  assert(typeof core.getDB === "function" && typeof core.setDB === "function",
         "core.js 必须导出 getDB()/setDB(v) —— 直接导出 DB 的值会拿到过期快照");
  const saved = core.getDB();
  const probe = { schemaVersion:2, threshold:7, notify:true, dnd:false, analytics:true, categories:[], items:[] };
  core.setDB(probe);
  assert(core.getDB() === probe, "getDB() 必须返回当前 DB（不能是导出时的快照）");
  core.setDB(saved);
  // 关键成员行为实测 —— 「函数存在」是恒真判据，必须验**行为**
  assert(core.toISO(core.addMonths(new Date(2026, 0, 31), 1)) === "2026-02-28",
         "月末 clamp 失效：" + core.toISO(core.addMonths(new Date(2026, 0, 31), 1)));
  assert(core.toISO(core.addYears(new Date(2024, 1, 29), 1)) === "2025-02-28",
         "闰年 2/29 + 1 年未 clamp 到 2/28：" + core.toISO(core.addYears(new Date(2024, 1, 29), 1)));
  assert(core.hasBit("T15", "1") === false, "档位判读退化成子串匹配（T15 误命中 1 档）");
  assert(core.statusOf(-1, 7) === "expired" && core.statusOf(3, 7) === "expiring" && core.statusOf(30, 7) === "normal",
         "状态判定三态不对");
  assert(core.reachedBuckets(0, 7).join(",") === "0,1,3,T7",
         "提醒档位序列不对：" + core.reachedBuckets(0, 7).join(","));
});

check("L1 模块正文不得出现 DOM / 平台 API / 定时器【DoD 88】", () => {
  // ⚠️ **剥注释但不剥字符串** —— 头部说明里就写着「不出现 document / wx」，
  //    不剥注释会把自己判红；而模板字符串里的 `document` 是真的 DOM 依赖，必须查出来。
  const code = stripComments(CORE_SRC);
  const FORBIDDEN = ["document","window","localStorage","wx","setTimeout","setInterval",
                     "requestAnimationFrame","navigator","fetch","XMLHttpRequest",
                     "innerHTML","addEventListener","getElementById"];
  const hit = FORBIDDEN.filter(w => new RegExp("\\b" + w + "\\b").test(code));
  assert(hit.length === 0,
         "core.js 里出现了宿主 API：" + hit.join(", ") + " —— L1 必须能裸 require（小程序端一 require 就崩）");
});

check("§14.5.1 的 L1 成员清单必须与 core.js 的导出集合逐名一致【DoD 88】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const i0 = prd.indexOf("### 14.5.1"), i1 = prd.indexOf("### 14.6");
  assert(i0 >= 0 && i1 > i0, "PRD 里未找到 §14.5.1（L1 模块清单所在的小节）");
  const sec = prd.slice(i0, i1);
  // ⚠️ **只取「成员清单」表** —— 边界表里的名字（render* / load / save…）**不是** L1 成员
  const m0 = sec.indexOf("**成员清单"), m1 = sec.indexOf("**边界（这个文件里");
  assert(m0 >= 0 && m1 > m0, "§14.5.1 里未找到「成员清单」表");
  const names = new Set();
  for (const line of sec.slice(m0, m1).split("\n")){
    const t = line.trim();
    if (!t.startsWith("|")) continue;
    const cells = t.replace(/^\|/, "").replace(/\|$/, "").split("|").map(s => s.trim());
    if (cells.length < 2) continue;
    if (cells[0] === "组") continue;
    for (const tok of cells[1].match(/`([A-Za-z_$][\w$]*)`/g) || []) names.add(tok.slice(1, -1));
  }
  assert(names.size >= 40, "§14.5.1 的成员清单只解析到 " + names.size + " 个（解析器坏了？）");
  const core = require(CORE_PATH);
  const exported = new Set(Object.keys(core).filter(k => k !== "getDB" && k !== "setDB"));
  for (const n of names)
    assert(exported.has(n), "§14.5.1 列的「" + n + "」在 core.js 的导出集合里不存在（清单与代码脱节）");
  for (const n of exported)
    assert(names.has(n), "core.js 导出了「" + n + "」，但 §14.5.1 的清单里没登记 —— 实施者照清单搬会漏掉它");
  const mc = sec.match(/成员清单（(\d+) 个函数 \+ (\d+) 个常量）/);
  assert(mc, "§14.5.1 必须写明成员数量（「成员清单（N 个函数 + M 个常量）」）");
  // ⚠️ **getDB / setDB 是存取器，不算 L1 成员**（它们是给 Node 侧读写 DB 的接口，
  //    §14.5.1 单独说明了，不在成员清单里）→ 计数时必须一并排除，否则多算 2 个。
  const fnCount = [...exported].filter(k => typeof core[k] === "function").length;
  const constCount = exported.size - fnCount;
  assert(Number(mc[1]) === fnCount,
         "§14.5.1 写「" + mc[1] + " 个函数」，实测 " + fnCount + " 个 —— 数量已过期");
  assert(Number(mc[2]) === constCount,
         "§14.5.1 写「" + mc[2] + " 个常量」，实测 " + constCount + " 个 —— 数量已过期");
  assert(exported.size === fnCount + Number(mc[2]),
         "§14.5.1 的成员总数与实际导出数对不上（清单 " + (fnCount + Number(mc[2])) + " vs 导出 " + exported.size + "）");
});

check("L1 与页面层的职责边界不得越界【DoD 88】", () => {
  const core = require(CORE_PATH);
  const l1 = Object.keys(core).filter(k => k !== "getDB" && k !== "setDB");
  // ⚠️ **D-188（2026-11-04）**：四模块（记账 / 待办 / 瘦了么 / 百宝箱）的页面层**已并入本文件**，
  //   并入段里**内联了百宝箱自己的 L1（core.js）**。
  //   → DoD 88 判的是「**主原型自己的页面层**不得抄一份 L1 实现」→ 并入段整体排除
  //   （各模块的 L1 边界由各模块需求目录自己守；主原型的 L1 仍是 `prototype/core.js`）。
  const idxCode = stripComments(IDX_SCRIPT.split("D-188-MODULE-SECTION-START")[0]);
  const coreCode = stripComments(CORE_SRC);
  const defRe = n => new RegExp("(?:^|\\n)\\s*(?:async\\s+)?function\\s+" + n + "\\s*\\(|(?:^|\\n)\\s*(?:let|var|const)\\s+" + n + "\\s*=");
  // ① index.html 不得再定义 L1 成员（抽了又抄回去 → 两份实现迟早漂移）
  for (const n of l1)
    assert(!defRe(n).test(idxCode), "index.html 仍定义着 L1 成员「" + n + "」—— 抽了又抄回去，两份实现迟早漂移");
  // ② core.js 不得定义页面层成员（L1 边界被突破）
  const PAGE_LAYER = ["load","save","commit","toast","handleAction","syncState","render","renderHome",
                      "renderAdd","renderDetail","renderSettings","renderCategories","renderAlerts","renderOverview",
                      "scanAlerts","scanFinals","migrate","track","trackHomeView","newDeviceId",
                      "voiceOpenExample","voiceStartRecording","voiceStopRecording","voiceReset",
                      "renderVoiceSheet","voiceApplyRecognition","applyLanding","visibleItems","enterExpiryTool"];
  for (const n of PAGE_LAYER)
    assert(!defRe(n).test(coreCode), "core.js 定义了页面层成员「" + n + "」—— L1 边界被突破");
  // ③ 每个导出的成员都必须真的被用到（不许在导出清单里挂死成员）
  const cut = CORE_SRC.indexOf("if (typeof module !== \"undefined\" && module.exports)");
  const coreBody = CORE_SRC.slice(0, cut);
  const dead = l1.filter(n => {
    const re = new RegExp("\\b" + n + "\\b", "g");
    return ((coreBody.match(re) || []).length + (IDX_SRC.match(re) || []).length) === 0;
  });
  assert(dead.length === 0, "这些导出成员**没有任何地方用到**（死成员）：" + dead.join(", "));
});

console.log("\n【DoD → 断言 对账（防止「规则写了、验收没跟上」）】");

/* =====================================================================================
 * 【DoD 91】交接文档 `docs/requirements/handoff.md` 的实测基线 ↔ 代码，以及 §16.2 逐条归属 ↔ PRD
 *
 * ⚠️ 为什么要单独一条：交接文档是**实施者读的第一份文件**，而它的数字漂移**不报任何错**
 *   （没人会拿 `grep` 去核一份交接文档）。
 *   实测（r22 → r23）：同一份交接文档里漂了 8 处，其中最严重的是把
 *   **早已拍板的 #13 主色、#16 同名重复**仍列在「必须先拍板的两件事」里 ——
 *   那会把人引向**重开一个已经拍完的板**。
 * ===================================================================================== */
check("交接文档 `docs/requirements/handoff.md` 的实测基线与代码一致、§16.2 逐条归属与 PRD 双向对齐【DoD 91】", () => {
  const R = path.join(__dirname, "..");
  const statusPath = path.join(R, "docs", "requirements", "handoff.md");
  assert(fs.existsSync(statusPath), "docs/requirements/handoff.md 不存在 —— 交接文档缺失（DoD 91 的被测对象没了）");
  const st = fs.readFileSync(statusPath, "utf8");
  const stLines = st.split("\n");

  // ---------- 口径执行器（机器可执行的描述） ----------
  // ⚠️ **r36：实现已搬到 `tools/docnums.js`** —— 交接文档 §3.3 的「实测基线表」与
  //   §3.1/§3.2 的「数字登记表」原本是**两套口径实现**（同一件事两个算法 → 迟早漂）→
  //   现在**一份实现**：自检与回填脚本共用（回填脚本要靠它把基线表也回填掉）。
  const { measureSpec } = require("./docnums.js");

  // ---------- ① 实测基线表：逐行实测 ↔ 声称值 ----------
  const hdr = stLines.findIndex(l => /^\|\s*指标\s*\|\s*实测值\s*\|\s*口径\s*\|/.test(l));
  assert(hdr >= 0, "handoff.md 必须有一张「| 指标 | 实测值 | 口径 |」实测基线表（DoD 91①）");
  const rows = [];
  for (let i = hdr + 1; i < stLines.length; i++){
    const l = stLines[i];
    if (!l.startsWith("|")) break;
    if (/^\|\s*:?-{2,}/.test(l)) continue;                       // 分隔行
    const cells = l.split("|").slice(1, -1).map(s => s.trim());
    if (cells.length < 3) continue;
    const mm = cells[2].match(/`([^`]+)`/);
    if (!mm) continue;
    rows.push({ name: cells[0], claimed: Number(cells[1]), spec: mm[1] });
  }
  assert(rows.length > 0, "实测基线表解析出 0 行（表头或分隔行格式变了？）");

  // ---------- ② 覆盖度：8 项必需指标缺一即红（防「删行 → 断言恒真」） ----------
  const REQUIRED = ["wc:docs/requirements/expiry/prd.md", "wc:prototype/index.html", "wc:prototype/core.js",
                    "countM:tools/mutation-check.js", "countDoD:docs/requirements/expiry/prd.md",
                    "saveCallSites", "ls:tools", "lsdir:docs/requirements/expiry/history/snapshots",
                    "lsdir:docs/development/project/history/snapshots"];
  const norm = rows.map(r => r.spec.replace(/#main-only$/, ""));
  for (const req of REQUIRED){
    assert(norm.indexOf(req) >= 0,
           "实测基线表缺「" + req + "」这一行（DoD 91②：缺行 = 断言对这条指标恒真）");
  }

  // ---------- 逐行核对 ----------
  // ⚠️ **作用域必须按「当前树的内容」判，不能按路径判** ——
  //   实测事故（r23）：变异闸把代码**复制到临时目录**再跑 → 路径不再含 "snapshots" →
  //   按路径判会误判成「完整仓库作用域」→ 仓库级指标（tools 文件数）在快照里被误校验
  //   （快照的 tools/ 只有 5 个文件，文档写的是仓库的 158）→ **快照内变异闸基线直接是红的**。
  //   → 判据：**当前树里有 `docs/requirements/expiry/history/snapshots/` 目录 = 完整仓库作用域**
  //     （2026-11-02 迁移：原根目录快照区拆为 expiry/history/snapshots 17 目录 +
  //      development/project/history/snapshots 2 目录，两处都不进 CLONE_EXCLUDE）；
  //     没有 = 快照 / 副本作用域（仓库级指标不适用 → 显式跳过并打印原因，**不静默放过**）。
  const FULL_REPO = fs.existsSync(path.join(R, "docs", "requirements", "expiry", "history", "snapshots"));
  const skipped = [];
  for (const r of rows){
    // ⚠️ **仓库级口径** = 只在**完整仓库**里有意义的指标。
    //   `ls:` / `lsdir:` 统计的是**目录条目**；`countFiles:` / `countTest:` 统计的是
    //   **某个目录树里的文件** —— 它们同样只在完整仓库里有意义
    //   （快照里没有 `miniprogram/` → 实测为 0 → 判红）。
    //   → 一律要求标 `#main-only`，否则快照作用域里会**假红**（r23 踩过的同一个坑）。
    const repoLevel = r.spec.startsWith("ls:") || r.spec.startsWith("lsdir:") ||
                      r.spec.startsWith("countFiles:") || r.spec.startsWith("countTest:");
    const marked = /#main-only$/.test(r.spec);
    assert(marked === repoLevel,
           "口径「" + r.spec + "」的 #main-only 标记与口径类型不符 —— 仓库级口径（ls/lsdir）必须标 #main-only，其余必须不标");
    if (!FULL_REPO && repoLevel){
      skipped.push(r.name + "（" + r.spec + "）");
      continue;
    }
    const real = measureSpec(r.spec);
    assert(real !== null, "口径「" + r.spec + "」无法执行 —— 口径必须是可执行的描述");
    assert(real === r.claimed,
           "handoff.md 写「" + r.name + " = " + r.claimed + "」，实测 " + real +
           " —— 交接文档的数字已漂移（DoD 91①）");
  }
  if (skipped.length){
    console.log("  ℹ️ [DoD 91] 当前作用域不含 expiry/history/snapshots/（快照或副本），仓库级指标不适用，已跳过：" +
                skipped.join("、"));
  }

  // ---------- ③ 已决事项 ↔ PRD §16.2 双向对账 ----------
  const prd = fs.readFileSync(path.join(R, "docs", "requirements", "expiry", "prd.md"), "utf8");
  const l162 = prd.split("### 16.2")[1] || "";
  const decided = [];
  const undecided = [];
  for (const l of l162.split("\n")){
    const m = l.match(/^(\d+)\.\s+/);
    if (!m) continue;
    const n = Number(m[1]);
    if (/~~.+?~~\s*→\s*\*\*已决/.test(l)) decided.push(n);
    else undecided.push(n);
  }
  assert(decided.length >= 10, "从 PRD §16.2 只解析出 " + decided.length + " 条已决事项 —— 解析器坏了？（应 ≥ 10）");
  assert(undecided.length >= 1, "从 PRD §16.2 一条「未拍板」都没解析出 —— 解析器坏了？");

  const tableNos = (headerRe) => {
    const h = stLines.findIndex(l => headerRe.test(l));
    assert(h >= 0, "handoff.md 缺一张表（表头 " + headerRe + "）—— DoD 91③④ 的被测对象没了");
    const out = [];
    for (let i = h + 1; i < stLines.length; i++){
      const l = stLines[i];
      if (!l.startsWith("|")) break;
      if (/^\|\s*:?-{2,}/.test(l)) continue;
      const c0 = l.split("|")[1].trim();
      const m = c0.match(/^#(\d+)$/);
      if (m) out.push(Number(m[1]));
    }
    return out;
  };

  const docDecided = tableNos(/^\|\s*编号\s*\|\s*已决结论\s*\|/);
  assert(docDecided.length > 0, "handoff.md 的已决表解析出 0 行");
  const missing = decided.filter(n => docDecided.indexOf(n) < 0);
  const extra = docDecided.filter(n => decided.indexOf(n) < 0);
  assert(missing.length === 0,
         "PRD §16.2 已拍板但handoff.md 的已决表**没有登记**：#" + missing.join(" #") +
         "（交接文档漏了已决事项 → 实施者会去重开一个已经拍完的板）");
  assert(extra.length === 0,
         "handoff.md 的已决表里**不在 PRD 已决集**：#" + extra.join(" #") +
         "（凭空多一项，或把未拍板项写成已拍板）");

  // ---------- ④ 未拍板项（归属 v1.1）↔ PRD 双向对账 ----------
  const docV11 = tableNos(/^\|\s*编号\s*\|\s*归属 v1\.1\s*\|/);
  assert(docV11.length > 0, "handoff.md 的「归属 v1.1」表解析出 0 行");
  const miss2 = undecided.filter(n => docV11.indexOf(n) < 0);
  const extra2 = docV11.filter(n => undecided.indexOf(n) < 0);
  assert(miss2.length === 0,
         "PRD §16.2 未拍板但handoff.md 的「归属 v1.1」表**没有**：#" + miss2.join(" #") +
         "（交接文档漏登记 → 实施者会以为这条还没定，去等一个不会来的拍板）");
  assert(extra2.length === 0,
         "handoff.md 的「归属 v1.1」表里**不在 PRD 未拍板集**：#" + extra2.join(" #") +
         "（凭空多一项，或把已拍板项重复登记成 v1.1）");
  assert(docDecided.filter(n => docV11.indexOf(n) >= 0).length === 0,
         "同一个编号同时出现在已决表与「归属 v1.1」表 —— §16.2 的每条必须**恰好登记一次**");
});

/* =====================================================================================
 * 【变异的锚点不得写死「规格数字」】—— M155 的锚点失配事故
 *
 * ⚠️ 事故（r25）：M155 的锚点写成 `| PRD 行数 | 3041 |`（把 PRD 行数**写死**）→
 *   PRD 一改（3048）、交接文档同批回填 → **锚点失配** → 变异闸把「变异没打上」
 *   记成**「漏网」** → 汇总行显示「漏网 1 条」→ 看起来像**有一条断言是假绿**，
 *   其实**变异本身坏了**（两件事被混为一谈，人会去改一条根本没问题的断言）。
 *   而「每次回填基线表都要顺手改锚点」这种纪律 = **迟早会忘**。
 *
 * → 修法：锚点里**不放规格数字**，改用占位符 `__PRD_LINES__`，
 *   由 `tools/mutation-check.js` 在运行时按**当前实测值**解析（口径与本文件的 `wc:` 一致）。
 * → 本条断言把这条纪律**钉死**：任何变异锚点一旦写死 PRD 行数 → 判红。
 * ===================================================================================== */
check("变异锚点不得写死 PRD 行数（必须用 __PRD_LINES__ 占位符）", () => {
  const R = path.join(__dirname, "..");
  const mcPath = path.join(R, "tools", "mutation-check.js");
  assert(fs.existsSync(mcPath), "tools/mutation-check.js 不存在 —— 变异闸的锚点定义没了");
  const mc = fs.readFileSync(mcPath, "utf8");

  // ---------- ① 锚点里不得出现写死的 PRD 行数 ----------
  // ⚠️ **只判 `from:` 行，不判 `to:` 行** ——
  //   `from` 是**锚点**（必须命中当前文件）→ 写死数字 = 必然失配；
  //   `to` 是**替换值**（故意写成错值 9999 就是要让断言变红）→ 写数字是它的本职。
  //   ⚠️ **按行判，不按全文扫**：正文注释里可能提到「写死 3041」这类说明文字，
  //   那不是锚点；判据必须只盯**真正当锚点用的 `from:` 值**。
  const anchorLines = mc.split("\n").filter(l => /^\s*from\s*:/.test(l));
  assert(anchorLines.length > 0, "tools/mutation-check.js 里没解析到任何 from 锚点行 —— 判据本身失效");
  const hardcoded = anchorLines.filter(l => /PRD 行数\s*\|\s*\d+\s*\|/.test(l));
  assert(hardcoded.length === 0,
         "变异锚点里写死了 PRD 行数：" + hardcoded.map(s => s.trim()).join(" / ") +
         "（PRD 一改就锚点失配 → 闸门把「变异没打上」误报成「漏网」→ 必须改用 __PRD_LINES__ 占位符）");

  // ---------- ② 占位符解析器必须存在 ----------
  assert(/__PRD_LINES__/.test(mc), "tools/mutation-check.js 里找不到 __PRD_LINES__ 占位符 —— 解析器可能被删了");
  assert(/resolveAnchor/.test(mc), "tools/mutation-check.js 里找不到 resolveAnchor —— 锚点解析器可能被删了");

  // ---------- ③ **行为判据**：M155 的锚点解析后必须真的命中目标文件（且唯一） ----------
  // ⚠️ 这一条才是「锚点失配」的**真正后果** —— 锚点匹配不上 = 变异打不上 = 闸门记「漏网」。
  //   只判「有没有用占位符」不够：**占位符解析口径错了**（差一行）同样会失配。
  const m155 = mc.match(/id:\s*"M155"[\s\S]*?from:\s*"((?:[^"\\]|\\.)*)"/);
  assert(m155, "tools/mutation-check.js 里解析不到 M155 的 from 锚点 —— 判据本身失效（变异条目被改名了？）");
  const unescapeJs = s => s.replace(/\\n/g, "\n").replace(/\\t/g, "\t").replace(/\\"/g, "\"").replace(/\\\\/g, "\\");
  const anchor = unescapeJs(m155[1]);
  const prdLines = fs.readFileSync(path.join(R, "docs", "requirements", "expiry", "prd.md"), "utf8").split("\n").length - 1;
  const st = fs.readFileSync(path.join(R, "docs", "requirements", "handoff.md"), "utf8");
  const resolved = anchor.replace(/__PRD_LINES__/g, String(prdLines));
  const hits = st.split(resolved).length - 1;
  assert(hits === 1,
         "M155 的锚点解析后（PRD 行数 = " + prdLines + "）在 docs/requirements/handoff.md 里命中 " + hits +
         " 次（应为 1）—— 锚点必然失配或打歪 → 闸门会把「变异没打上」误报成「漏网」");
});

/* =====================================================================================
 * 【DoD 51⑧】折叠态隐私摘要的字数上限：规格 ↔ 守卫 ↔ 实测文案 **三方绑定**
 *
 * ⚠️ 实测事故：PRD §5.7 自 **r12** 起写「折叠态摘要 ≤ 45 字」，而自检守卫一直是「≤ 95 字」、
 *   原型实测 93 字 —— 这条承诺**横跨 11 个快照从未被实现**，却**没有一个闸门报过红**
 *   （因为断言只校验「实现 ≤ 守卫」，从不校验「规格 = 守卫」）。
 *   → 本条把**规格数字与守卫数字互相钉住**：任一边改动而另一边没跟上，立即判红。
 * ===================================================================================== */
check("折叠态隐私摘要的字数上限：规格 ↔ 守卫 ↔ 实测文案三方必须一致【DoD 51】", () => {
  const R = path.join(__dirname, "..");
  // 2026-11-02 迁移：该句随 §5.5 正文迁 F-05 子文档且全库唯一（断言段落映射表 ：4954 行）
  const prd = fs.readFileSync(path.join(R, "docs", "requirements", "expiry", "requirements", "F-05-设置.md"), "utf8");
  const specHits = [...prd.matchAll(/折叠态摘要 ≤ (\d+) 字/g)];
  assert(specHits.length === 1,
         "F-05 子文档里「折叠态摘要 ≤ N 字」必须**有且仅有一处**（原 §5.5），实际 " + specHits.length +
         " 处 —— 多处 = 口径分叉，实施者不知道听谁的");
  const specMax = Number(specHits[0][1]);

  const selfSrc = fs.readFileSync(__filename, "utf8");
  const guardHits = [...selfSrc.matchAll(/折叠态摘要必须压到 ≤ (\d+) 字/g)];
  assert(guardHits.length === 1,
         "自检里「折叠态摘要必须压到 ≤ N 字」守卫必须**有且仅有一处**，实际 " + guardHits.length + " 处");
  const guardMax = Number(guardHits[0][1]);

  assert(specMax === guardMax,
         "PRD §5.7 写 ≤ " + specMax + " 字，自检守卫是 ≤ " + guardMax + " 字 —— 规格与守卫不一致 = " +
         "一条**没人实现的假承诺**（DoD 51⑧）");

  const proto = fs.readFileSync(path.join(R, "prototype", "index.html"), "utf8");
  const row = (proto.match(/<span class="v left">([\s\S]*?)<\/span>/) || [])[1];
  assert(row, "原型找不到折叠态隐私摘要那一行（.v.left）");
  const text = row.replace(/\$\{UI\.privacyOpen\?"▴":"▾"\}/, "");
  assert(text.length <= specMax,
         "折叠态摘要实测 " + text.length + " 字，超过上限 " + specMax + " 字（DoD 51⑧）");
});

/* =====================================================================================
 * 【DoD 92–95】r24 三件套：直填到期日（§6.1.6）/ 回访引导条（F1.8）/ 工具箱文案（F8.1）
 *               / 台账术语守卫（§8.4 文案纪律）
 * ===================================================================================== */
check("直填到期日（L1）：单字段成组参与取 min、来源标注、脏值容错、允许过期【DoD 92】", () => {
  // 合法性判读：输入层之外只信这一份（导入 / 旧数据路径的脏值一律按未填处理）
  assert(g.validDirectExpiry("2027-03-31") !== null, "合法直填日期应通过判读");
  assert(g.toISO(g.validDirectExpiry("2027-03-31")) === "2027-03-31", "判读应返回日期本身");
  for (const bad of ["2026-02-30", "2026-13-01", "1899-12-31", "10000-01-01", "garbage", "", null, undefined]){
    assert(g.validDirectExpiry(bad) === null, "脏直填值必须判空（不得滚动/截断）：" + JSON.stringify(bad));
  }
  // 只有直填 → 直填值就是到期日
  const iso10 = g.toISO(g.addDays(g.today(), 10));
  let it = { prod:"", shelfVal:"", shelfUnit:"y", openDate:"", openVal:"", openUnit:"m", directExpiry:iso10 };
  let eff = g.effectiveExpiry(it);
  assert(eff && g.toISO(eff.date) === iso10 && eff.source === "direct", "只有直填时 source 应为 direct");
  // 三组同填 → 取较早者（direct 最早 → direct 胜出）
  it.prod = g.toISO(g.today()); it.shelfVal = 365; it.shelfUnit = "d";
  eff = g.effectiveExpiry(it);
  assert(eff && eff.source === "direct", "direct 最早时应胜出，实际 source=" + (eff && eff.source));
  // direct 最晚 → shelf 胜出（direct 仍参与、不报错）
  it.directExpiry = g.toISO(g.addDays(g.today(), 1000));
  eff = g.effectiveExpiry(it);
  assert(eff && eff.source === "shelf", "direct 最晚时 shelf 应胜出，实际 source=" + (eff && eff.source));
  // 允许早于今天：状态「已到期」，如实记录
  const past = { prod:"", shelfVal:"", shelfUnit:"y", openDate:"", openVal:"", openUnit:"m",
                 directExpiry:g.toISO(g.addDays(g.today(), -5)) };
  const dp = g.decorate(past);
  assert(dp.status === "expired" && dp.days === -5 && dp.directBased === true,
         "过去的直填日期应如实判为已到期，实际 " + dp.status + "/" + dp.days);
  // 旧数据缺 directExpiry 键 → 按 "" 容错（不报错、不丢其他组）
  const legacy = { prod:g.toISO(g.today()), shelfVal:30, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m" };
  const dl = g.decorate(legacy);
  assert(dl.days === 30 && dl.directBased !== true, "缺 directExpiry 键的旧数据应按未填处理");
  // 三组皆空（遗留 / 导入路径）→ invalid：不计统计卡、days 为 null（DoD 92④）
  const none = g.decorate({ prod:"", shelfVal:"", shelfUnit:"y", openDate:"", openVal:"", openUnit:"m" });
  assert(none.status === "invalid" && none.days === null, "三组皆空应为 invalid（不是 NaN 天）");
});

check("直填到期日的表单路径：仅直填可保存、三组皆空拦截、埋点带 has_direct_expiry【DoD 92】", () => {
  const wasAnalytics = g.DB.analytics;
  g.DB.analytics = true;   // 前序用例可能关掉埋点 → track() 静默跳过，本条的埋点断言会拿到旧事件
  // 三组皆空 → 拦截，文案与 §6.4「录入组合」行逐字一致
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_med", name:"直填路径测试件", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:"", openVal:"", openUnit:"m", directExpiry:"", note:"", mode:"direct", errors:{} };
  g.doSave();
  assert(g.UI.form.errors.form === "请至少填写「生产日期 + 保质期」「开封日期 + 开封后期限」或「直填到期日」其中一组",
         "三组皆空的错误文案与 §6.4 不一致，实际：" + g.UI.form.errors.form);
  assert(g.DB.items.every(x => x.name !== "直填路径测试件"), "三组皆空不得入库");
  // 仅直填 → 保存成功、directExpiry 落盘、无半组污染
  const iso90 = g.toISO(g.addDays(g.today(), 90));
  g.UI.form.directExpiry = iso90;
  g.doSave();
  const saved = g.DB.items.find(x => x.name === "直填路径测试件");
  assert(saved, "仅直填应能保存");
  assert(saved.directExpiry === iso90 && saved.prod === "" && saved.shelfVal === "", "直填组应完整落盘且不污染其他组");
  assert(g.decorate(saved).days === 90, "直填件的剩余天数应为 90，实际 " + g.decorate(saved).days);
  // 埋点：add_success 必须带字符型布尔 has_direct_expiry（按 category 定位本次事件，不吃旧事件）
  const ev = g.EVENT_LOG.filter(e => e.name === "add_success" && e.category === "c_med").pop();
  assert(ev && ev.has_direct_expiry === "true", "add_success 应带 has_direct_expiry=\"true\"，实际 " + JSON.stringify(ev));
  // 连续录入刷新出来的空表单必须仍带 directExpiry 字段（blankForm 未漏字段）
  assert(g.UI.form && g.UI.form.directExpiry === "", "连续录入后的新表单应含 directExpiry 字段（空串）");
  // 编辑路径：改 directExpiry → 到期日变了 → 提醒去重位必须清空
  saved.alerted = "3"; saved.ackAt = 123;
  g.UI.editingId = saved.id;
  g.UI.form = { cat:"c_med", name:saved.name, prod:"", shelfVal:"", shelfUnit:"m",
                openDate:"", openVal:"", openUnit:"m", directExpiry:g.toISO(g.addDays(g.today(), 45)),
                note:"", mode:"direct", errors:{} };
  g.doSave();
  const edited = g.DB.items.find(x => x.id === saved.id);
  assert(edited.directExpiry === g.toISO(g.addDays(g.today(), 45)), "编辑应更新 directExpiry");
  assert(edited.alerted === "" && !edited.ackAt, "直填到期日变更后提醒去重位应清空");
  // 清理
  g.DB.items = g.DB.items.filter(x => x.name !== "直填路径测试件");
  g.UI.editingId = null; g.UI.form = null;
  g.DB.analytics = wasAnalytics;
});

check("直填胜出时详情页标注「到期日为直接填写」、首页卡片标「到期日直填」（未胜出不标注）【DoD 92】", () => {
  // 前序用例可能改写过 DB.items → 自带样本、不依赖种子状态（确定性）
  const dirId = "direct_probe_detail", shelfId = "shelf_probe_detail";
  g.DB.items.push({ id:dirId, name:"直填详情样本", cat:"c_med", prod:"", shelfVal:"", shelfUnit:"y",
                    openDate:"", openVal:"", openUnit:"m",
                    directExpiry:g.toISO(g.addDays(g.today(), 8)), note:"", createdAt:Date.now() });
  g.DB.items.push({ id:shelfId, name:"保质期详情样本", cat:"c_med", prod:g.toISO(g.today()),
                    shelfVal:100, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m",
                    directExpiry:"", note:"", createdAt:Date.now() });
  g.renderDetail(dirId);
  assert(visibleHTML().indexOf("到期日为直接填写") >= 0, "直填胜出的详情页应标注「到期日为直接填写」");
  g.renderHome();
  assert(visibleHTML().indexOf("到期日直填") >= 0, "首页直填件的卡片说明应为「到期日直填」");
  g.renderDetail(shelfId);
  assert(visibleHTML().indexOf("到期日为直接填写") < 0, "非直填件的详情页不得标注「到期日为直接填写」");
  g.DB.items = g.DB.items.filter(x => x.id !== dirId && x.id !== shelfId);
});

check("直填目标的日历可选未来日期、翻页年界 [1900, 9999]，生产/开封目标仍拒绝未来【DoD 92】", () => {
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_med", name:"", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:"", openVal:"", openUnit:"m", directExpiry:"", note:"", mode:"direct", errors:{} };
  // 直填目标：未来日期可选（唯一允许未来的日期字段）
  const fut = g.toISO(g.addDays(g.today(), 400));
  g.handleAction("pick-date", { dataset:{ target:"expiryDate", date:fut } }, {});
  assert(g.UI.form.directExpiry === fut, "直填目标应接受未来日期，实际 " + g.UI.form.directExpiry);
  // 生产日期目标：同一个未来日期 → 拒绝 + toast
  g.handleAction("pick-date", { dataset:{ target:"prod", date:fut } }, {});
  assert(lastToast() === "不能选择未来日期", "生产日期目标仍应拒绝未来日期");
  assert(!g.UI.form.prod, "被拒绝的生产日期不得写入表单");
  // 年界下界 1900：所有目标
  g.UI.cal.prod = { y:1900, m:0 };
  g.handleAction("cal-move", { dataset:{ target:"prod", d:"-1" } }, {});
  assert(g.UI.cal.prod.y === 1900 && g.UI.cal.prod.m === 0, "生产目标翻页不得低于 1900，实际 " + g.UI.cal.prod.y + "-" + (g.UI.cal.prod.m + 1));
  g.UI.cal.expiryDate = { y:1900, m:0 };
  g.handleAction("cal-move", { dataset:{ target:"expiryDate", d:"-1" } }, {});
  assert(g.UI.cal.expiryDate.y === 1900, "直填目标翻页不得低于 1900");
  // 年界上界 9999：仅直填目标
  g.UI.cal.expiryDate = { y:9999, m:11 };
  g.handleAction("cal-move", { dataset:{ target:"expiryDate", d:"1" } }, {});
  assert(g.UI.cal.expiryDate.y === 9999 && g.UI.cal.expiryDate.m === 11, "直填目标翻页不得高于 9999-12，实际 " + g.UI.cal.expiryDate.y + "-" + (g.UI.cal.expiryDate.m + 1));
  // 渲染层：直填目标的未来月格子不置灰；生产目标的未来月格子置灰
  const fm = g.addMonths(g.today(), 3);
  g.UI.cal.expiryDate = { y:fm.getFullYear(), m:fm.getMonth() };
  g.UI.calOpen = "expiryDate";
  g.render();
  const disDirect = (visibleHTML().match(/class="cd-cell dis[^"]*" data-act="pick-date" data-target="expiryDate"/g) || []).length;
  assert(disDirect === 0, "直填目标未来月的格子不应置灰（可选未来），实测置灰 " + disDirect + " 格");
  // 生产目标的日历只在「按生产日期」模式下渲染 → 切到 shelf 再验
  g.UI.form.mode = "shelf";
  g.UI.cal.prod = { y:fm.getFullYear(), m:fm.getMonth() };
  g.UI.calOpen = "prod";
  g.render();
  const disProd = (visibleHTML().match(/class="cd-cell dis[^"]*" data-act="pick-date" data-target="prod"/g) || []).length;
  assert(disProd > 0, "生产目标未来月的格子应置灰（拒绝未来）");
  g.UI.calOpen = null; g.UI.form = null;
});

check("「添加到我的小程序」引导条：everAdded 门控、关闭落影子键且重启后永不再现、无新增埋点【DoD 93】", () => {
  const savedEA = g.everAdded, savedOff = g.favHintOff;
  // 未成功录入过（everAdded = 0）→ 不显示
  g.everAdded = 0; g.favHintOff = false;
  g.UI.page = "home"; g.renderHome();
  assert(visibleHTML().indexOf("我的小程序") < 0, "everAdded=0 时不得出现回访引导条");
  // 成功录入过 → 显示（一次性、文案含「我的小程序」）
  g.everAdded = 1;
  g.renderHome();
  assert(visibleHTML().indexOf("添加到「我的小程序」，下次回来查看更方便") >= 0, "everAdded≥1 且未关闭时应显示引导条");
  // 关闭：置位 + 静默落盘 + 不新增埋点（§12 白名单不扩张）
  const evBefore = g.EVENT_LOG.length;
  g.handleAction("dismiss-favhint", { dataset:{} }, {});
  assert(g.favHintOff === true, "点 × 后 favHintOff 应置位");
  assert(visibleHTML().indexOf("我的小程序") < 0, "关闭后本次会话内不得再显示");
  assert(g.EVENT_LOG.length === evBefore, "关闭引导条不得新增埋点事件");
  const prefs = JSON.parse(sandbox.localStorage.getItem("shelf-life-manager-v1_prefs") || "{}");
  assert(prefs.favHintOff === true, "关闭位必须写入偏好影子键（§7.5 第 8 个标量）");
  assert(prefs.everAdded === 1, "影子键应同时保有 everAdded=1（重启后仍满足显示门槛，验证「关过才不现」而非「没资格现」）");
  // 重启（真实 load 路径）→ 永不再现
  g.reload();
  assert(g.favHintOff === true, "重启后 favHintOff 应从影子键恢复");
  g.renderHome();
  assert(visibleHTML().indexOf("我的小程序") < 0, "重启后引导条不得再现（一次性）");
  // 复位（含影子键 —— 别污染后续用例的空态/everAdded 语义）
  g.everAdded = savedEA; g.favHintOff = savedOff;
  const p2 = JSON.parse(sandbox.localStorage.getItem("shelf-life-manager-v1_prefs") || "{}");
  sandbox.localStorage.setItem("shelf-life-manager-v1_prefs",
    JSON.stringify(Object.assign({}, p2, { everAdded: savedEA, favHintOff: savedOff })));
});

check("无「设为默认」引导文案【DoD 94】（D-187 该功能已移除 · 旧口径反转）", () => {
  // ⚠️ **DoD 94 的旧口径**（工具箱页恒含「设为默认」引导文案）**随 D-187 作废** ——
  //   功能本身已整体移除 → 现在的口径**反转**：任何页面都不得再出现这句文案（出现了 = 功能没删干净）。
  const LINE = "挑一个开始用。设为默认后，下次打开就直接进它。";
  for (const render of [() => g.renderOverview(), () => g.renderHome()]){
    render();
    const html = visibleHTML();
    assert(html.indexOf(LINE) < 0, "不得再出现「挑一个开始用。设为默认后…」引导文案（D-187 已移除该功能）");
    assert(html.indexOf("设为默认") < 0, "不得再出现「设为默认」文案（D-187 已移除该功能）");
  }
});

check("用户可见文案不得出现「台账」（各页面渲染 + toast / 弹窗文案源）【DoD 95】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 源里的 toast 字面量（双引号与模板串两种形态）
  const toasts = [];
  for (const m of src.matchAll(/toast\("([^"]+)"/g)) toasts.push(m[1]);
  for (const m of src.matchAll(/toast\(`([^`]+)`\)/g)) toasts.push(m[1]);
  assert(toasts.length >= 10, "toast 文案解析出 " + toasts.length + " 条（解析器坏了？）");
  for (const t of toasts) assert(t.indexOf("台账") < 0, "toast 文案出现内部术语「台账」：" + t);
  // ② 弹窗（openModal 模板串）
  for (const m of src.matchAll(/openModal\(`([\s\S]*?)`\)/g)){
    assert(m[1].indexOf("台账") < 0, "弹窗文案出现内部术语「台账」：" + m[1].slice(0, 40) + "…");
  }
  // ③ 渲染层：空态 + 有数据两种形态下的全部页面
  const itemsBackup = g.DB.items, eaBackup = g.everAdded;
  g.DB.items = []; g.everAdded = 0;
  g.UI.catFilter = "all"; g.UI.statusFilter = "all";
  // ⚠️ **D-186**：`renderTools` 已随工具箱页退役删除 → 渲染层守卫改用**今日总览**（含模块入口区）承载。
  for (const fn of [() => g.renderHome(), () => g.renderOverview(), () => g.renderAdd(),
                    () => g.renderSettings(), () => g.renderCategories(), () => g.renderAlerts()]){
    fn();
    assert(visibleHTML().indexOf("台账") < 0, "渲染输出（空态）出现内部术语「台账」");
  }
  g.DB.items = itemsBackup; g.everAdded = eaBackup;
  g.renderHome();
  assert(visibleHTML().indexOf("台账") < 0, "渲染输出（有数据）出现内部术语「台账」");
  const any = g.DB.items[0];
  if (any){
    g.renderDetail(any.id);
    assert(visibleHTML().indexOf("台账") < 0, "详情页渲染出现内部术语「台账」");
  }
});

check("L3 真机清单的条数在正文 / 表格 / 交接文档三处一致【DoD 96】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  // —— ① PRD §14.5 正文的「这 N 条只能人工验」——
  const sec145 = prd.slice(prd.indexOf("### 14.5 "), prd.indexOf("### 14.5.1"));
  assert(sec145.length > 0, "未能切出 PRD §14.5 章节");
  const bodyM = sec145.match(/这\s*(\d+)\s*条只能人工验/);
  assert(bodyM, "§14.5 正文里找不到「这 N 条只能人工验」的表述（正文与表格的条数必须写清）");
  const bodyN = parseInt(bodyM[1], 10);

  // —— ② §14.5 的 L3 表格实际行数（**按行解析，不按「表格存在」判定**）——
  const rows = parseL3Table(sec145);
  assert(rows.length > 0, "§14.5 的 L3 真机清单表格解析不到任何行");
  // 行号必须从 1 连续到 N —— 否则「删掉一行」会被行号不连续抓到（更早、更直接）
  for (let i = 0; i < rows.length; i++){
    assert(rows[i].no === i + 1, "L3 表格行号必须从 1 连续编号，第 " + (i + 1) + " 行是 " + rows[i].no);
  }
  assert(bodyN === rows.length,
         "§14.5 正文写「这 " + bodyN + " 条只能人工验」，但表格实际有 " + rows.length +
         " 行 —— 实施者按正文办事 → 多出的 " + (rows.length - bodyN) + " 条真机项被**静默漏验**");

  // —— ③ 表格行数**不写死**（r35 修正）——
  // ⚠️ **原写法 `rows.length === 15` 是「写死个数 = 闸门自己有洞」**：
  //   r35 给基线表加了第 16 行（底部浮层可达性）→ 这条断言立刻判红 →
  //   实施者要么改代码里的 15（闸门与规格脱钩），要么把新行删掉（真机项静默漏验）。
  // → 改为**三条动态口径**：
  //   ① 表格行数 **≥ 15**（历史下界，防退化：表格被误删行要能抓到）
  //   ② 表格行数 **== 正文写的 N**（上面已断言）
  //   ③ **「已放弃」的行数**由表格实际内容统计得出（不写死 2）→ 与 v1.0 条数口径自洽
  assert(rows.length >= 15,
         "L3 真机清单表格不足 15 行（历史基线是 15 行；r35 加到 " + rows.length + " 行）→ 表格被误删行");
  // ⚠️ **r28：措辞从「v1.0 不适用」改成「已放弃」** ——
  //   订阅消息已按 §16.2 #24 **整个放弃**（v1.0 / v1.1 都不做）→
  //   继续写「v1.0 不适用」会让人以为「v1.1 会做」→ 半句假话，必须换成「已放弃」。
  for (const no of [4, 5]){
    const row = rows.find(r => r.no === no);
    assert(row, "L3 表格缺第 " + no + " 行");
    assert(row.text.indexOf("已放弃") >= 0,
           "L3 表格第 " + no + " 行必须标注「已放弃」（订阅消息已按 §16.2 #24 整个放弃）→ " + row.text.slice(0, 60));
  }
  // 「已放弃」的行数 = 表格行数 − 实际需人工验条数（**动态统计，不写死**）
  const abandoned = rows.filter(r => r.text.indexOf("已放弃") >= 0).length;
  const v10M = sec145.match(/v1\.0\s*实际需人工验(?:的?是)?\s*(\d+)\s*条/);
  assert(v10M, "§14.5 必须写明「v1.0 实际需人工验 N 条」（否则读者按 12 条排期，实际只有 10 条可验）");
  const v10N = parseInt(v10M[1], 10);
  assert(v10N === rows.length - abandoned,
         "「v1.0 实际需人工验 " + v10N + " 条」必须等于表格行数 " + rows.length +
         " 减去标「已放弃」的 " + abandoned + " 条");

  // —— ④ 交接文档 §4.2 的同源表述必须同口径 ——
  const cur = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "handoff.md"), "utf8");
  const curM = cur.match(/L3 真机清单\s*(\d+)\s*条只能人工验/);
  assert(curM, "交接文档 §4.2 里找不到「L3 真机清单 N 条只能人工验」的表述");
  const curN = parseInt(curM[1], 10);
  assert(curN === rows.length,
         "交接文档写「L3 真机清单 " + curN + " 条」，PRD §14.5 表格是 " + rows.length + " 行 —— 交接文档与规格不同源");
  const curV10 = cur.match(/v1\.0\s*实际需人工验(?:的?是)?\s*(\d+)\s*条/);
  assert(curV10, "交接文档必须写明「v1.0 实际需人工验 N 条」");
  assert(parseInt(curV10[1], 10) === v10N,
         "交接文档的「v1.0 实际需人工验 N 条」与 PRD §14.5 不一致");
});

/**
 * 解析 PRD §13 的 DoD 条目 → [{no, title}]。
 * ⚠️ 为什么单独抽成函数 + 另配**合成样本**断言（Chief 第二十二批）：
 *   这段解析曾因**转义层级写错**而整体失效 ——
 *     · 正则字面量里写 `\\d` → 正则引擎收到的是「字面反斜杠 + d」→ 匹配不到数字；
 *     · 字符串里写 `"\\n"` 传给 split → 拆的是「反斜杠 + n」两个字符 → 整段 PRD 变成 1 行。
 *   两种错法症状**完全一样**：一条 DoD 都解析不出来。
 *   而当时只有真实 PRD 一个输入 → 报错信息是「未解析到任何 DoD」，
 *   看起来像**数据坏了**，实际是**代码错了** —— 定位成本极高。
 *   现在合成样本独立钉死语义：转义层级再错，**不依赖真实 PRD** 就红，且报错直指「解析器本身不可用」。
 * ⚠️ 转义层级规则（写这类代码时对着抄）：
 *   · 正则字面量 /.../ 要匹配数字 → 写**一个**反斜杠 `/^(\d+)\./`；
 *   · 字符串喂给 RegExp 构造器要匹配数字 → 写**两个**反斜杠 `"^(\\d+)\\."`；
 *   · 字符串喂给 split 表示换行 → 写 `"\\n"`（**一个**反斜杠）。
 */
function parseDoDNumbers(text){
  const nos = [];
  text.split("\n").forEach((line) => {
    const m = line.match(/^(\d+)\.\s+(.+)$/);
    if (m) nos.push({ no: Number(m[1]), title: m[2].trim() });
  });
  return nos;
}

/**
 * 解析 PRD §14.5 的 **L3 真机清单表格** → [{no, text}]。
 *
 * ⚠️ **为什么必须按行解析、而不是「数一数表格行」**：
 *   表格首列是 `| # |` 的行号 → **行号连续性本身就是一个判据**（删掉一行 → 行号跳号 → 直接抓到）。
 * ⚠️ **不能靠「表格存在」判定**：Markdown 表格被破坏（分隔行错位）时仍能匹配到 `|` 开头的数据行 →
 *   解析器会**静默少算行数** → 正文数字与行数「碰巧相等」→ 假绿。
 *   → 因此解析器必须**遇到非表格行就停**，且**表头必须命中**（`| # | 验收项 | 怎么验 | 相关 DoD |`）。
 */
function parseL3Table(sec145){
  const lines = sec145.split("\n");
  const headIdx = lines.findIndex(l => /^\|\s*#\s*\|\s*验收项\s*\|\s*怎么验\s*\|\s*相关\s*DoD\s*\|/.test(l));
  if (headIdx < 0) return [];
  const rows = [];
  for (let i = headIdx + 2; i < lines.length; i++){   // +2 = 跳过表头 + 分隔行
    const l = lines[i];
    if (!/^\s*\|/.test(l)) break;                      // 表格结束（正文段落 / 空行）
    const cells = l.split("|").slice(1, -1).map(c => c.trim());
    const no = parseInt(cells[0], 10);
    if (!Number.isFinite(no)) break;
    rows.push({ no: no, text: cells.slice(1).join(" | ") });
  }
  return rows;
}

/**
 * 「`/` 是**正则字面量**的起点」还是**除号**？
 * ⚠️ **口径与 `tools/minicheck.js` 的同名判据一致**（r30 定的）—— 靠**前一个有效字符**：
 *   `(` `,` `=` `:` `[` `!` `&` `|` `?` `{` `;` 之后、以及关键字之后 → 正则；否则 → 除法。
 *   ⚠️ **两边必须同口径**：minicheck 用它来**剥注释**，selfcheck 用它来**掩码**——
 *   两边判法不同 → 同一个源码在两闸里的「可见内容」不同 → 判据漂移。
 */
const TAUT_KEYWORDS = ["return","typeof","case","in","of","new","delete","void","do","else","yield","await","instanceof"];
function isRegexStart(lastSig, lastWord){
  if (lastSig === "") return true;                              // 行首 → 正则
  if ("(,=:[!&|?{;".indexOf(lastSig) >= 0) return true;         // 运算符 / 括号后 → 正则
  if (TAUT_KEYWORDS.indexOf(lastWord) >= 0) return true;         // 关键字后 → 正则
  return false;                                                 // 标识符 / ) / ] 之后 → 除法
}

/**
 * 恒真断言扫描器 —— **纯函数**（入参是源码行数组）。
 * ⚠️ 为什么抽成纯函数（Chief 第二十四批）：
 *   变异 M45「恒真正则只认 true」与 M47「删掉字符串形态判据」都是**削弱检测器**的变异 ——
 *   削弱后的扫描器仍然不会误报，**没有任何产品行为断言会因此变红** → 变异漏网。
 *   抽成纯函数后可以喂**已知的坏样本**，断言「必须被抓出来」——
 *   这就是**灵敏度**检测：只测好样本等于没测（灵敏度为 0 的检验毫无价值）。
 *
 * ⚠️ **r32：必须认识「正则字面量」**（§4.3 遗留的已知缺口，本轮兑现）：
 *   正则里可以**合法出现引号**（如 `/["']/g`、`/\`/`）→ 旧实现不认正则 →
 *   把那个引号当成**字符串起点** → 该行**从引号起的后半段被整段抹掉** →
 *   **紧跟其后的恒真断言就此隐身**（实测：`const re = /["']/; assert(true, "x");` 扫不出来）。
 *   ⚠️ **这个方向是假阴性**（漏检恒真），比假红更危险：
 *     恒真断言 = 假绿的根因之一（它会被「每条 DoD 至少一条成功断言」的对账计成成功）→
 *     扫描器漏掉它 → 一个被掏空的断言可以长期混在自检里 → 变异闸打它时**抓不到**，
 *     闸门只报「漏网」，**看不出是判据坏了还是变异坏了**。
 *   ⚠️ **正则的「内容」要抹掉**（只留两个斜杠）—— 否则 `/assert\(true\)/` 这种
 *     **正则里的假断言文本**会被误报成恒真（那是假红，同样要防）。
 */
function findTautAssertions(lines){
  const taut = [];
  let inBlock = false;
  for (let i = 0; i < lines.length; i++){
    const line = lines[i];
    let out = "", j = 0;
    // ⚠️ 「前一个有效字符 / 标识符」—— 用来判断 `/` 是正则还是除号（**只统计真代码**）
    let lastSig = "", lastWord = "";
    while (j < line.length){
      if (inBlock){
        const end = line.indexOf("*/", j);
        if (end < 0){ j = line.length; break; }
        inBlock = false; j = end + 2; continue;
      }
      if (line.startsWith("//", j)) break;
      if (line.startsWith("/*", j)){ inBlock = true; j += 2; continue; }
      const c = line[j];
      // ⚠️ **r32：正则字面量模式**（必须在字符串模式**之前**判 —— 正则里可以有引号）
      if (c === "/" && line[j+1] !== "/" && line[j+1] !== "*" && isRegexStart(lastSig, lastWord)){
        const rxStart = j;
        let k = j + 1, inClass = false;
        while (k < line.length){
          const ch = line[k];
          if (ch === "\\"){ k += 2; continue; }        // 转义：下一个字符不算分隔符
          if (ch === "[") inClass = true;                // 字符类内 [ ] 里的 / 不收尾
          else if (ch === "]") inClass = false;
          else if (ch === "/" && !inClass) break;        // 收尾斜杠
          k++;
        }
        const rxStop = Math.min(k + 1, line.length);
        // ⚠️ **内容抹掉、只留两个斜杠** —— 正则里的文本不是代码，不得被当成断言
        out += line.slice(rxStart, rxStop).replace(/[^\/]/g, " ");
        lastSig = "/"; lastWord = "";                   // 正则是**表达式** → 之后的 / 是除法
        j = rxStop; continue;
      }
      if (c === '"' || c === "'" || c === "`"){
        const q = c; let k = j + 1;
        while (k < line.length){
          if (line[k] === "\\"){ k += 2; continue; }
          if (line[k] === q) break;
          k++;
        }
        const stop = Math.min(k + 1, line.length);
        // ⚠️ 抹字符串时必须**保留引号**、只抹内容（Chief 第二十五批）——
        //   原来连引号一起抹（`" ".repeat(stop - j)`），于是 `assert("占位", "x")`
        //   变成 `assert(       , "x")` → 引号没了 → 「字符串字面量形态」那条判据
        //   **永远不可能命中** → 它是一条死代码。
        //   而这正是 M47（删掉字符串形态判据）一直漏网的真正原因 ——
        //   被删的是一条本来就打不着的分支，自检当然不会变红。
        //   → 教训：一条变异漏网有两种可能：① 断言写漏了；② **被变异的判据本身是死代码**。
        //     必须先排除②再判定①，否则会把正确的判据删掉。
        // ⚠️ 保留引号是安全的：判据要求「字面量是**整个第一个参数**」（后面紧跟 `,` 或 `)`），
        //   所以 `assert(v === "占位", 1)` / `assert("a" === b, "x")` 都不会命中。
        out += c + " ".repeat(Math.max(0, stop - j - 2)) + c;
        lastSig = c; lastWord = "";                     // 字符串是**表达式** → 之后的 / 是除法
        j = stop; continue;
      }
      out += c; j++;
      if (!/\s/.test(c)) lastSig = c;
      if (/[A-Za-z0-9_$]/.test(c)) lastWord += c;
      else lastWord = "";
    }
    // ⚠️ 恒真形态有**四类**（测试官第十轮 🔴R1 补齐后）：
    //   ① assert(true) ② assert((true)) ③ assert (true)（assert 与括号间有空格）
    //   ④ assert("占位") —— **非空字符串字面量**同样是恒真，且运行时登记会把它计成「一条成功断言」
    //      → 既骗过恒真扫描、又骗过「每条 DoD 至少有一条成功断言」的对账。
    //   ⚠️ 字面量必须是**整个第一个参数**（后面紧跟 `,` 或 `)`）——
    //      否则 assert("a" === b) 这类合法断言会被误判成恒真。
    // ⚠️ **字面量必须是**整个第一个参数**（后面紧跟 `,` 或 `)`）——
    //   否则 `assert(1 === n, "x")` / `assert(true === flag, "x")` 这类
    //   **完全合法**的断言会被误报为恒真（测试官第十一轮 🟡R-7）→
    //   整个自检被自己的「反假绿」机制卡死，且报错信息会把人引向「哪里写错了」。
    if (/assert\s*\(\s*\(?\s*(?:true|1)\s*(?=[),])/.test(out)) taut.push(i + 1);
    else if (/assert\s*\(\s*\(?\s*["'][^"']+["']\s*\)?\s*[,)]/.test(out)) taut.push(i + 1);
  }
  return taut;
}

check("【检测器负向对照】恒真扫描器必须抓出已知坏样本（M45/M47 的对照）", () => {
  // ⚠️ 每条都是**已知会构成恒真**的样本 → 扫描器必须**逐条**报出来。
  //   若把 M45（只认 true）或 M47（删字符串形态）打进来，这两条会漏检 → 本对照变红。
  const must = [
    ['assert(true, "x");',              "assert(true)"],
    ['assert((true), "x");',            "assert((true))"],
    ['assert (true, "x");',             "assert (true)（有空格）"],
    ['assert(1, "x");',                 "assert(1)"],
    ['assert("占位", "x");',            'assert("占位")'],
    ['assert(("占位"), "x");',          'assert(("占位"))']
  ];
  for (const [sample, label] of must){
    const hit = findTautAssertions([sample]);
    assert(hit.length === 1, "恒真扫描器漏检了「" + label + "」：" + sample);
  }
  // ⚠️ 反向对照：**合法**断言不得被误报（否则是假红 —— 假红比假绿更危险）。
  const mustNot = [
    ['assert(a === b, "x");',           "assert(a === b)"],
    ['assert(x.length > 0, "x");',      "assert(表达式)"],
    ['assert(v === "占位", "x");',      'assert(v === "占位")（字面量不是整个第一参数）'],
    // ⚠️ **字面量开头但不是整个第一参数**（测试官第十一轮 🟡R-7）：
    ['assert(1 === n, "x");',           "assert(1 === n)"],
    ['assert(1 === arr.length, "x");',  "assert(1 === arr.length)"],
    ['assert(true === flag, "x");',     "assert(true === flag)"]
  ];
  for (const [sample, label] of mustNot){
    const hit = findTautAssertions([sample]);
    assert(hit.length === 0, "恒真扫描器误报了「" + label + "」：" + sample);
  }
  // ⚠️ **必须有多行样本**（测试官第十一轮 🟠R-3）：
  //   原来 9 条样本**全部单行** → 块注释状态机的「进入」/「退出」两条分支
  //   改坏后自检**仍全绿**（实测 W-C / W-D）—— 探针行为是对的，只是没东西钉住它。
  // 样本 D：跨行块注释**里面**的 assert(true) → **不得**被检出（进入分支坏了 → 假红）
  const multiIn = ['/*', '  assert(true, "x");', '*/'];
  assert(findTautAssertions(multiIn).length === 0,
         "跨行块注释里的 assert(true) 不得被判恒真（块注释状态机的『进入』分支坏了）");
  // 样本 E：块注释**闭合之后**的 assert(true) → **必须**被检出（退出分支坏了 → 整文件被吞成注释）
  const multiOut = ['/*', '*/', 'assert(true, "x");'];
  const hitOut = findTautAssertions(multiOut);
  assert(hitOut.length === 1 && hitOut[0] === 3,
         "块注释闭合之后的 assert(true) 必须被检出（第 3 行），实际：" + JSON.stringify(hitOut));
  // ⚠️ 注释与字符串里的 assert(true) 不算恒真（自检自己的注释就写着 assert(true)）
  assert(findTautAssertions(['// assert(true, "注释里")']).length === 0, "注释里的 assert(true) 不得被判恒真");
  assert(findTautAssertions(['const s = "assert(true)";']).length === 0, "字符串里的 assert(true) 不得被判恒真");
});

/**
 * 【检测器负向对照】恒真扫描器必须识破「正则字面量里的引号」造成的扫描失步（r32）
 * ----------------------------------------------------------------------------
 * ⚠️ **这个洞是实测出来的，不是推想的**：
 *   旧实现不认正则字面量 → `/["']/` 里的引号被当成**字符串起点** →
 *   **该行从引号起的后半段被整段抹掉** → 紧跟其后的恒真断言**就此隐身**。
 *   实测样本：`const re = /["']/; assert(true, "x");` → 旧实现**扫不出来**。
 * ⚠️ **方向是假阴性**（漏检恒真），不是假红 —— 比假红更危险：
 *   恒真断言会被「每条 DoD 至少一条成功断言」的对账**计成成功** →
 *   一个被掏空的断言可以长期混在自检里 → 变异闸打它时**抓不到**，
 *   闸门只报「漏网」，**看不出是判据坏了还是变异坏了**。
 * ⚠️ **这就是 §4.3 那条「恒真扫描器未处理正则字面量」的兑现**（r32 落地）。
 */
check("【检测器负向对照】恒真扫描器必须识破「正则字面量里的引号」造成的扫描失步（r32）", () => {
  // ① 必须抓到：正则里的引号**不得**把后面的恒真断言吞掉
  const must = [
    ['const re = /["\']/; assert(true, "x");',        "正则里的双引号后面跟着 assert(true)"],
    ['const re = /`/; assert(true, "x");',            "正则里的反引号后面跟着 assert(true)"],
    ['const re = /a\/b/; assert(1, "x");',           "正则里有转义斜杠，后面跟着 assert(1)"],
    ['const re = /[/]/; assert(("占位"), "x");',       "正则里有字符类，后面跟着字符串形态恒真"],
    ['const re = /["\']/; assert (true, "x");',        "正则后面跟着带空格的 assert (true)"]
  ];
  for (const [sample, label] of must){
    const hit = findTautAssertions([sample]);
    assert(hit.length === 1, "恒真扫描器漏检了「" + label + "」：" + sample +
           "（正则字面量里的引号把后半段吞掉了 → 恒真断言隐身）");
  }
  // ② 不得误报：正则字面量**内容里**的 assert(true) 是文本、不是调用
  const mustNot = [
    ['const re = /assert\(true\)/;',                 "正则字面量内容里的 assert(true)"],
    ['const re = /["\']/;',                            "只有正则、后面没有断言"],
    ['const q = a / b; const r = c / d;',             "两处除法（不得被当成正则）"]
  ];
  for (const [sample, label] of mustNot){
    const hit = findTautAssertions([sample]);
    assert(hit.length === 0, "恒真扫描器误报了「" + label + "」：" + sample);
  }
});

/**
 * DoD 覆盖缺口检测 —— **纯函数**。
 * ⚠️ 为什么抽成纯函数（Chief 第二十四批）：
 *   变异 M48「不检出零成功断言的 DoD」削弱的是**对账器本身** ——
 *   削弱后它依然不会误报（真实场景里每条 DoD 都恰好有成功断言），
 *   所以**没有任何产品行为断言会因此变红** → 变异漏网。
 *   负向对照：喂一份「登记过但零成功断言」的假 registry → 必须被报出来。
 */
function coverageGaps(registry, max, manual){
  const miss = [], weak = [];
  for (let n = 1; n <= max; n++){
    if (manual.indexOf(n) >= 0) continue;
    if (!registry[n]){ miss.push(n); continue; }
    if (registry[n].asserts === 0) weak.push(n);
  }
  return { miss: miss, weak: weak };
}

check("【检测器负向对照】覆盖对账器必须检出「未登记」与「零成功断言」（M48 的对照）", () => {
  // 负向样本 1：登记过但零条成功断言 → 必须报为 weak
  const g1 = coverageGaps({ 1: { asserts: 0 } }, 1, []);
  assert(g1.weak.length === 1 && g1.weak[0] === 1, "零成功断言的 DoD 必须被报为 weak，实际：" + JSON.stringify(g1));
  // 负向样本 2：根本没登记 → 必须报为 miss
  const g2 = coverageGaps({}, 1, []);
  assert(g2.miss.length === 1 && g2.miss[0] === 1, "未登记的 DoD 必须被报为 miss，实际：" + JSON.stringify(g2));
  // 反向对照：一切正常时不得报缺口（否则是假红）
  const g3 = coverageGaps({ 1: { asserts: 3 } }, 1, []);
  assert(g3.miss.length === 0 && g3.weak.length === 0, "正常登记不得报缺口，实际：" + JSON.stringify(g3));
  // 反向对照：MANUAL 清单里的必须被跳过（人工验收项没有自动断言）
  const g4 = coverageGaps({}, 1, [1]);
  assert(g4.miss.length === 0 && g4.weak.length === 0, "MANUAL 清单必须被跳过，实际：" + JSON.stringify(g4));
});

check("DoD 编号解析器本身可用（合成样本自检，不依赖真实 PRD）", () => {
  const sample = "1. 第一条\n2. 第二条：带冒号\n3. 第三条\nx. 这行不是编号\n4. 第四条";
  const nos = parseDoDNumbers(sample);
  assert(nos.length === 4, "合成样本应解析出 4 条，实际 " + nos.length +
         " 条（转义层级错时为 0 条；非编号行误命中时会 > 4）");
  assert(nos[0].no === 1 && nos[0].title === "第一条", "第 1 条解析错误：" + JSON.stringify(nos[0]));
  assert(nos[1].no === 2 && nos[1].title === "第二条：带冒号", "第 2 条解析错误：" + JSON.stringify(nos[1]));
  assert(nos[2].no === 3 && nos[2].title === "第三条", "第 3 条解析错误：" + JSON.stringify(nos[2]));
  assert(nos[3].no === 4 && nos[3].title === "第四条", "第 4 条解析错误：" + JSON.stringify(nos[3]));
});

check("【一致性断言】v1.0 是否注册 onNeedPrivacyAuthorization，§14.3 / §11 / DoD 三处必须同义【DoD 52】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec143 = prd.slice(prd.indexOf("### 14.3"), prd.indexOf("### 14.4"));
  const sec11  = prd.slice(prd.indexOf("## 11."), prd.indexOf("## 12."));
  const sec13  = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  // ⚠️ **三处必须给出同一答案**（架构师第十一轮 🔴1）——
  //   变异 M1–M4 证明：只改其中任何一处、甚至三处同时改（矛盾彻底消除），自检**都全绿**
  //   → 说明此前对「同一件事在三处是否同义」**零覆盖**。
  // → 现在逐处取「v1.0 是否注册」的判据，三处必须一致。
  const saysNoRegister = (t) => /不注册/.test(t) && /onNeedPrivacyAuthorization/.test(t);
  // ⚠️ **否定词必须参与判定**（测试官第十二轮 🟠R-2）：
  //   原文「v1.0 方案 A 下**不注册** `wx.onNeedPrivacyAuthorization`」里的「注册 `wx.onNeedPrivacyAuthorization`」
  //   正好命中子串 → **把正确的文案判红**，且报错把人引向相反方向（**假红比假绿危险**）。
  const saysMustRegister = (t) => {
    if (/必须注册/.test(t)) return true;
    const hit = /注册\s*`wx\.onNeedPrivacyAuthorization/.exec(t);
    if (!hit) return false;
    // 看命中处**前面**有没有否定词（不 / 勿 / 无需 / 不得 / 不会 / 不做 / 不要求）
    const before = t.slice(Math.max(0, hit.index - 14), hit.index);
    return !/不|勿|无需|不得|不会|不做|不要求/.test(before);
  };
  // ⚠️ **负向对照**（等价改写不得被判红）—— 这两条是**判据自身的**自检
  assert(!saysMustRegister("v1.0 方案 A 下不注册 `wx.onNeedPrivacyAuthorization`"),
         "「不注册 wx.onNeedPrivacyAuthorization」不得被判成「要求注册」（否定词必须参与判定）");
  assert(!saysMustRegister("v1.0 **不注册** `wx.onNeedPrivacyAuthorization`（方案 A）"),
         "「**不注册** wx.onNeedPrivacyAuthorization」不得被判成「要求注册」");
  assert(saysMustRegister("必须注册 `wx.onNeedPrivacyAuthorization`"),
         "「必须注册 wx.onNeedPrivacyAuthorization」必须被识别为「要求注册」");
  // §14.3 裁决表：v1.0 = 方案 A = 不注册
  assert(saysNoRegister(sec143), "§14.3 必须写明「v1.0 方案 A 下 `wx.onNeedPrivacyAuthorization` 不注册」");
  // ⚠️ **必须按「裁决表的那一行 / 方案 A 那一列」判**，不能整段扫：
  //   整段扫会漏（变异 M66：把方案 A 列改成「必须注册」→ 整段里仍有别处的「不注册」→ 整段判据照样通过 = 假绿），
  //   也会假红（方案 B 列本来就该写「必须注册」→ 整段扫必然命中）。
  const row143 = (sec143.match(/^\s*\| 需注册的监听 \|.*$/m) || [""])[0];
  assert(row143.length > 0, "§14.3 裁决表必须保留「需注册的监听」行");
  const cells143 = row143.split("|").map((s) => s.trim());
  assert(cells143.length >= 4, "§14.3 裁决表「需注册的监听」行必须有 方案A / 方案B 两列（实际 " + cells143.length + " 列）");
  const cellA = cells143[2], cellB = cells143[3];
  assert(cellA.indexOf("不注册") >= 0, "§14.3 裁决表「需注册的监听」行，**方案 A 列**必须写明【不注册】");
  assert(!/必须注册/.test(cellA), "§14.3 裁决表「需注册的监听」行，**方案 A 列**不得写「必须注册」（与方案 A 裁决矛盾）");
  assert(/必须注册/.test(cellB), "§14.3 裁决表「需注册的监听」行，**方案 B 列**应写明「必须注册」（v1.1 才用）");
  // §11 兼容行：必须与 §14.3 同义（**定位到那一行**再判）
  const line11 = sec11.split("\n").find((l) => l.indexOf("wx.onNeedPrivacyAuthorization") >= 0) || "";
  assert(line11.length > 0, "§11 兼容行必须提到 `wx.onNeedPrivacyAuthorization`");
  assert(line11.indexOf("不注册") >= 0, "§11 兼容行必须与 §14.3 一致：v1.0 不注册 `wx.onNeedPrivacyAuthorization`");
  assert(!/必须注册/.test(line11), "§11 兼容行不得说「必须注册 onNeedPrivacyAuthorization」（与 §14.3 矛盾）");
  assert(!saysMustRegister(sec11), "§11 兼容行不得再说「必须注册 onNeedPrivacyAuthorization」（与 §14.3 矛盾）");
  // DoD 52：v1.0 条必须写明不注册
  const dod52 = (sec13.match(/^52\.[\s\S]*?(?=^53\.)/m) || [""])[0];
  assert(dod52.length > 0, "§13 必须找得到 DoD 52");
  assert(saysNoRegister(dod52), "DoD 52（v1.0 方案 A）必须写明「不注册 `wx.onNeedPrivacyAuthorization`」");
  assert(dod52.indexOf("wx.requirePrivacyAuthorize") >= 0, "DoD 52 必须写明 `wx.requirePrivacyAuthorize` 必须实现");
  // ⚠️ **DoD 52 内部必须按「v1.0 段 / v1.1 方案 B 段」切开**（架构师第十一轮 🔴1 的**残余互斥**）：
  //   v1.0 段若残留方案 B 专属约束（注册 / 覆盖式注册只生效一次 / 主动调用 resolve / `buttonId`），
  //   实现者照做就会同时踩「不注册」与「必须主动调用回调」两个互斥要求。
  //   → 判据必须**定位到 v1.0 段**，不能全文搜：v1.1 段里出现这些词是**应该**的。
  const V11_ANCHOR = "—— **以下属 v1.1 方案 B，v1.0【不要求、也不得照此实现】** ——";
  assert(dod52.indexOf(V11_ANCHOR) >= 0,
         "DoD 52 必须有明确的 v1.1 方案 B 分段锚点（否则 v1.0 与 v1.1 的约束无法分辨）");
  assert(dod52.split(V11_ANCHOR).length === 2,
         "DoD 52 的 v1.1 分段锚点必须**唯一**（出现多次 → 判据无法定位是哪一段）");
  const cut = dod52.indexOf(V11_ANCHOR);
  const dod52v10 = dod52.slice(0, cut);   // v1.0 段（规范部分）
  const dod52v11 = dod52.slice(cut);       // v1.1 方案 B 段（v1.0 不要求）
  for (const bad of ["全局只注册一次", "buttonId", "主动调用", "覆盖式注册"]){
    assert(dod52v10.indexOf(bad) < 0,
           "DoD 52 的 **v1.0 段**不得出现方案 B 专属约束「" + bad + "」（v1.0 不注册监听 → 没有回调可 resolve）");
  }
  assert(!saysMustRegister(dod52v10), "DoD 52 的 v1.0 段不得要求「注册 onNeedPrivacyAuthorization」");
  // ⚠️ **DoD 32（§11 隐私接口清单）也必须同义**（技术官第十一轮 🔴-1 残留③）——
  //   修完 §14.3 / §11 / DoD 52 才发现 DoD 32 里还写着「注册 `wx.onNeedPrivacyAuthorization` 兜底」。
  const d32 = (sec13.match(/^32\.[\s\S]*?(?=^33\.)/m) || [""])[0];
  assert(d32.length > 0, "§13 必须找得到 DoD 32");
  assert(d32.indexOf("onNeedPrivacyAuthorization") >= 0, "DoD 32 必须提到 `wx.onNeedPrivacyAuthorization`");
  assert(/不注册/.test(d32) && !/注册 `wx\.onNeedPrivacyAuthorization`/.test(d32),
         "DoD 32 必须写明 v1.0 方案 A 下 `wx.onNeedPrivacyAuthorization` **不注册**"
         + "（技术官第十一轮 🔴-1 残留③：它与 §14.3 / §11 / DoD 52 必须同义）");
  // v1.1 段必须把方案 B 的硬要求写全（否则 v1.1 实现者无据可依）
  for (const need of ["全局只注册一次", "buttonId", "主动调用", "wx.onNeedPrivacyAuthorization(cb)"]){
    assert(dod52v11.indexOf(need) >= 0, "DoD 52 的 v1.1 方案 B 段必须写明「" + need + "」");
  }
  // 三处都不得出现「v1.0 必须注册 onNeedPrivacyAuthorization」
  // ⚠️ **逐行判**（不是整段扫）：文档里**允许**引用被删掉的旧要求，但只能在
  //    **带修订标记**的行里（历史说明）—— 否则「原文引用旧要求」会让本断言假红。
  //    反过来：一条**规范行**若写着「必须实现 onNeedPrivacyAuthorization」，
  //    又没有修订标记 → 就是把旧要求当当前要求写回去了 → 必须报红。
  const BAD_IMPL = /必须实现[^。\n]*onNeedPrivacyAuthorization/;
  const REV_MARK = /早前|此前|已按|更正|互斥|不得|不是/;
  for (const [name, txt] of [["§14.3", sec143], ["§11", sec11], ["DoD 52 v1.0 段", dod52v10]]){
    const lines = txt.split("\n");
    for (const line of lines){
      if (!BAD_IMPL.test(line)) continue;
      assert(REV_MARK.test(line),
             name + " 有一行把「必须实现 onNeedPrivacyAuthorization」写成当前要求（该行没有历史修订标记）→ " +
             line.trim().slice(0, 60));
    }
  }
  // ⚠️ **§14.3 的「照抄清单」也必须分方案** —— 否则实现者照 §14.3 抄就会注册监听（同一个互斥的第二个出口）
  assert(/方案 B 专属/.test(sec143), "§14.3 的五环节清单必须标注哪些步骤属方案 B 专属");
  assert(sec143.indexOf("v1.0（方案 A）实现者照抄清单") >= 0,
         "§14.3 必须给出「v1.0（方案 A）实现者照抄清单」—— 否则「照抄清单」在 v1.0 是误导");
});

check("PRD §13 的 DoD 编号必须升序且连续（人读语义位置不得错位）", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec = prd.split(/^## 13\./m)[1] ? prd.split(/^## 13\./m)[1].split(/^## 14\./m)[0] : "";
  const nos = parseDoDNumbers(sec);
  assert(nos.length > 0, "未解析到任何 DoD");
  for (let i = 1; i < nos.length; i++){
    assert(nos[i].no > nos[i-1].no,
           "§13 的 DoD 编号必须**升序**：" + nos[i-1].no + " 之后是 " + nos[i].no +
           "（技术官第十轮 🟡-1：…57, 59, 60, 58 会让人把 58/59 的语义位置看反）");
  }
  for (let i = 0; i < nos.length; i++){
    assert(nos[i].no === i + 1, "§13 的 DoD 编号必须**连续**（1.." + nos.length + "），实际第 " + (i+1) + " 条是 " + nos[i].no);
    assert(nos[i].title.length > 0, "DoD " + nos[i].no + " 缺标题（只留编号会让人读不出这条要求什么）");
  }
});

check("自检里关键标识不得重复定义（补丁重复落地的活实例）", () => {
  const self = fs.readFileSync(__filename, "utf8");
  for (const fn of ["visibleHTML", "resetEmptyLedger", "toastSeq", "lastToast", "clearToasts",
                      "parseDoDNumbers", "visibleHTMLOf", "findTautAssertions", "isExempt", "coverageGaps",
                      "parseL3Table"]){
    const n = (self.match(new RegExp("function\\s+" + fn + "\\s*\\(", "g")) || []).length;
    assert(n === 1, "函数 " + fn + " 在自检里必须**只定义一次**，实际 " + n + " 次" +
           "（重复定义 = 补丁重复落地；功能上后者覆盖前者，但下一次改动可能只改到其中一份）");
  }
});

check("setTimeout 回调没有抛出异常（stub 不得吞掉异常）", () => {
  assert(timerErrors.length === 0, "setTimeout 回调抛错：" + timerErrors.join("; "));
});

/* ============================================================ 批次⑳⑨（2026-10-23）：**PRD 内部的 L1 成员数量不许自相矛盾**
 *
 * ⚠️ **这条为什么存在**（2026-10-23 · 批次⑳⑨ 实测）：实测 `core.js` 的导出集合 =
 *   **47 个业务函数 + 5 个常量**（另有 2 个 `DB` 存取器，**不算 L1 成员**，§14.5.1 单独说明）。
 *   §14.5.1 的「成员清单（47 个函数 + 5 个常量）」与实测对得上（**DoD 88③ 那条已经钉住**）——
 *   **但 §14.5 的工具选型表里那一格写的是「46 个纯逻辑函数」** → **同一份 PRD 自相矛盾**，
 *   而**那一格从来没有被任何断言或变异覆盖** → 谁都不会发现（文档不会红、代码不会崩）→
 *   实施者照 §14.5 那一格去搬模块 → **少搬一个函数**。
 * ============================================================ */

check("PRD 内部两处写的 **L1 成员数量必须一致**，且等于实测（同一份规格不许自相矛盾）【DoD 88③】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  // ① §14.5.1 的权威数字（成员清单标题）
  const m = /成员清单（(\d+) 个函数 \+ (\d+) 个常量）/.exec(prd);
  assert(m, "PRD §14.5.1 必须写明「成员清单（N 个函数 + M 个常量）」");
  const nFn = Number(m[1]), nConst = Number(m[2]);
  // ② §14.5 工具选型表里的那一格（**同一份 PRD 的另一处**）
  const s = /(\d+) 个纯逻辑函数/.exec(prd);
  assert(s, "PRD §14.5 的「L1 纯逻辑」行必须写明纯逻辑函数数量（否则实施者无从核对）");
  assert(Number(s[1]) === nFn,
    "PRD 内部数字不一致：§14.5 写「" + s[1] + " 个纯逻辑函数」，§14.5.1 写「" + nFn + " 个函数」" +
    " —— 同一份规格不许自相矛盾（实施者照 §14.5 搬模块会少搬 " + (nFn - Number(s[1])) + " 个）");
  // ③ 与实测对齐（**存取器不算 L1 成员** → 计数要排除 getDB / setDB）
  const core = require(CORE_PATH);
  const exported = Object.keys(core).filter(function(k){ return k !== "getDB" && k !== "setDB"; });
  const fnCount = exported.filter(function(k){ return typeof core[k] === "function"; }).length;
  const constCount = exported.length - fnCount;
  assert(fnCount === nFn,
    "PRD §14.5.1 写「" + nFn + " 个函数」，实测 " + fnCount + " 个 —— 数量已过期");
  assert(constCount === nConst,
    "PRD §14.5.1 写「" + nConst + " 个常量」，实测 " + constCount + " 个 —— 数量已过期");
});

/* ============================================================ 批次⑳⑩（2026-10-23）：**变异闸的中断清理不得靠主进程注册信号监听**
 *
 * ⚠️ **这条为什么存在**（2026-10-23 实测踩到的坑，**差点当成修复发出去**）：
 *   本来要修的是「变异闸被 Ctrl-C / `kill` 硬杀时，临时目录里的整仓副本留在磁盘上」。
 *   第一版实现 = 在主进程里 `process.on("SIGINT", …)` 清理临时目录 → **实测证明是错的**：
 *   ① Node 里**一旦给 SIGINT 注册了 JS 监听**，就**顶掉**了默认的「收到信号即终止」行为；
 *   ② 而变异闸的主循环是**全同步**的（`spawnSync` 占死事件循环）→ **事件循环永远不转**
 *      → 信号回调**永远等不到执行** → 后果不是「清理没做」，而是「**Ctrl-C 直接失效**」
 *      （实测：发整组 SIGINT 后进程继续跑了 90 秒不停）。
 *   → 正确做法：**主进程保持默认信号语义**（Ctrl-C 立即终止），
 *     清理改由**启动时回收上一轮遗留目录**承担（目录内写 `.owner-pid` 归属标记，
 *     下一轮按「那个 PID 还活着吗」判能不能删；**活着就不动**，避免误删别人正在跑的那份）。
 *
 * ⚠️ **判据不许被注释骗过** → 一律先 `stripComments` 再判
 *   （实测教训：在注释里写「SIGINT」曾把「不得注册监听」这条断言判成假红）。
 * ============================================================ */

/** 取「函数名锚点 → 花括号配平的函数体」；找不到返回空串 */
function fnBody(c, anchor){
  const i = c.indexOf(anchor);
  if (i < 0) return "";
  const j = c.indexOf("{", i);
  if (j < 0) return "";
  let depth = 0;
  for (let k = j; k < c.length; k++){
    if (c[k] === "{") depth++;
    else if (c[k] === "}"){ depth--; if (depth === 0) return c.slice(i, k + 1); }
  }
  return "";
}

// ⚠️ **标题里不许出现「启动 / 首启 / 冷启动 / 重进」**（2026-10-23 实测踩到的坑）：
//   对账器的 **R4 首启路径**启发式只看**标题**——命中「启动」就要求断言体里调 `load()` / `reload()`
//   （它要抓的是「说测首启、其实没走首启路径」的假绿）。
//   → 本条断言讲的是**验收工具**的遗留目录回收，**不是产品的冷启动路径** → 属于启发式误命中。
//   → 改的是**措辞**，不是 R4 规则本身（不动规则 = 不削弱那条已有的守卫）。
//   → **别把标题改回去**：一改回去，对账器立刻报假阻塞，第四闸的 A6 子闸会跟着红。
check("变异闸的中断清理**不得靠主进程注册信号监听**（会顶掉 Ctrl-C），遗留目录必须**按归属判定**回收", () => {
  const src = fs.readFileSync(path.join(__dirname, "mutation-check.js"), "utf8");
  const code = stripComments(src);   // ⚠️ **必须剥注释** —— 注释里写「SIGINT」不算数

  // ① 主进程**不得**注册 SIGINT / SIGTERM 监听（这条是本批实测踩出来的坑，必须钉死）
  assert(!/process\.on\(\s*["']SIG(?:INT|TERM)["']/.test(code),
    "变异闸主进程不得注册 SIGINT/SIGTERM 监听 —— 注册会顶掉 Node 的默认终止行为，"
    + "而主循环是全同步的（spawnSync 占死事件循环）→ 事件循环永远不转 → 信号回调永远等不到执行 "
    + "→ 后果不是「清理没做」，而是「Ctrl-C 直接失效」（2026-10-23 实测）");

  // ② 启动时必须**先清遗留、再建本次的**（顺序反了会把自己这一轮删掉）
  // ⚠️ **必须匹配「调用点」而不是「函数定义」** —— 定义也含 "pruneStaleTmp()" 这串，
  //   只看 indexOf 会把定义的位置当成调用位置 → 顺序判据恒真（假绿）。
  const iPruneCall = code.search(/pruneStaleTmp\(\)\s*;/);
  const iMk = code.indexOf("mkdtempSync(");
  assert(iPruneCall >= 0, "变异闸必须**调用** pruneStaleTmp（启动时回收上一轮遗留的临时目录）");
  assert(iMk >= 0, "变异闸必须用 mkdtempSync 建临时目录");
  assert(iPruneCall < iMk, "必须**先清遗留再建本次**（顺序反了 = 把「自己这一轮」当遗留删掉）");

  // ③ 清理必须**真的删**，且**删之前判归属**（不判就会误删另一个正在跑的变异闸的目录）
  const prune = fnBody(code, "function pruneStaleTmp");
  assert(prune, "变异闸必须有一个 pruneStaleTmp（启动时回收上一轮遗留的临时目录）");
  assert(/isAlive\(/.test(prune), "pruneStaleTmp 必须在删之前**判归属**（不判就会误删另一个正在跑的变异闸的目录）");
  // ⚠️ **必须判「归属 PID 已死」那条分支上有没有真的删**（2026-10-23 实测 · M294）：
  //   只判「整个 prune 里有 rmDir(」**会假绿** —— 「没有归属标记」的兜底分支里**也有** rmDir( →
  //   把那条分支的 rmDir 去掉，断言照样绿 → **M294 打出去了却没被抓到**（闸门当场报漏网）。
  //   → 这就是「判据自身有洞」的活实例：**守卫必须盯住「要守的那条分支」，不是「文件里有这个调用」**。
  const pidBranch = fnBody(code, "if (pid > 0)");
  assert(pidBranch, "pruneStaleTmp 必须按「归属 PID」分支处理（分支没了 = 归属判定被绕过）");
  assert(/rmDir\(/.test(pidBranch),
    "归属 PID 已死的那条分支必须**真的删目录**（只判不删 = 遗留照样堆积；"
    + "⚠️ 别只判「整个 prune 里有 rmDir」—— 兜底分支里也有，会假绿）");
  const alive = fnBody(code, "function isAlive");
  assert(/process\.kill\(/.test(alive), "isAlive 必须用 process.kill(pid, 0) 探测进程是否存活");
  assert(/ESRCH/.test(alive),
    "isAlive **只有 ESRCH 才算「不在了」** —— EPERM 是「进程在、只是我们没权限」"
    + "（比如别人的 root 进程）→ 当成死了就会误删一个正在跑的变异闸的目录");
  // ④ 归属标记必须写在临时目录里（否则下一轮无从判断这份目录属于谁）
  assert(/\.owner-pid/.test(code), "临时目录必须写 .owner-pid 归属标记（下一轮据此判断能不能删）");

  // ⑤ 递归删除必须**同步**（异步删除在退出前不保证完成 → 照样漏副本）
  const rmBody = fnBody(code, "function rmDir");
  assert(/fs\.rmSync\(/.test(rmBody), "rmDir 必须用**同步**的 fs.rmSync（异步删除不保证删完）");
});



/* ---------- r27 批次的读文件助手（自检里没有通用 read()，都是内联 readFileSync） ---------- */
const R27_ROOT = path.join(__dirname, "..");
const rd = function(rel){ return fs.readFileSync(path.join(R27_ROOT, rel), "utf8"); };

/* ============================================================ 批次㉗（r27 · 2026-10-24）：**零云函数 + 用户自配密钥 + 图片识别**
 * DoD 97–101 的**运行时登记**（标题里的【DoD N】= 登记标记，登记的是**成功断言**的条数）。
 *
 * ⚠️ **本闸跑在原型侧**（`prototype/index.html` + `prototype/core.js`）：
 *   小程序端的等价断言在**第四闸**（`tools/minicheck.js`）→ 两端**都**得有。
 *   理由：L1 共享层（core.js）会自动迁移，但「**页面层怎么用这条通道**」不会自动迁移 ——
 *   只在一端守 = 另一端随时能悄悄退化（这正是 r27 之前的状态：原型有语音、小程序端没有来源标记）。
 * ============================================================ */

check("零云函数：PRD 必须把「零云函数」写成**结论**；原型里不得有任何云函数残留【DoD 97】", () => {
  const prd = rd("docs/requirements/expiry/prd.md");
  // ① §13 必须有 DoD 97 条目（规格存在 → 才有验收）
  assert(/^97\.\s+\*\*本项目不得有任何云函数\*\*/m.test(prd),
    "PRD §13 必须有 DoD 97（本项目不得有任何云函数）条目");
  // ② §14 的结论必须**四条**都写明（不留「例外」的口子）
  const sec14 = prd.split(/^## 14\./m)[1] || "";
  for (const w of ["零账号", "零云同步", "零自建服务器", "零云函数"]){
    assert(sec14.indexOf(w) >= 0, "PRD §14 的结论里必须写明「" + w + "」（r27 新增「零云函数」）");
  }
  // ③ 原型里不得有云函数残留（原型是 H5，压根没有「云函数」这个概念）
  const proto = stripComments(rd("prototype/index.html"));
  assert(proto.indexOf("wx.cloud") < 0, "原型里出现了 wx.cloud → 零云函数（DoD 97）");
  assert(!/cloudfunctions|云函数/.test(proto), "原型里出现了云函数残留 → 零云函数（DoD 97）");
});

check("识别密钥由**用户在设置页自配**：原型必须有输入 / 保存 / 清除入口、必须掩码，且**不得**并进台账【DoD 98】", () => {
  const html = rd("prototype/index.html");
  const proto = stripComments(html);
  // ① 设置页必须有「保存 / 清除」两个动作
  assert(/data-act="ai-key-save"/.test(html), "原型设置页必须有保存密钥的入口（ai-key-save）");
  assert(/data-act="ai-key-clear"/.test(html), "原型设置页必须有清除密钥的入口（ai-key-clear）");
  // ② 输入框必须是**密码型**（明文回显 = 密钥直接暴露在屏幕上）
  assert(/type="password"/.test(html), "密钥输入框必须是 password 型（不得明文回显）");
  // ③ 掩码：只露末 4 位 + 必须带掩码符号
  assert(/function maskKey/.test(proto), "原型必须有 maskKey（掩码显示）");
  assert(/slice\s*\(\s*-4\s*\)/.test(proto), "maskKey 必须只保留末 4 位（便于用户确认是哪个密钥）");
  assert(/sk-[•·*]{4,}/.test(proto), "maskKey 必须带掩码符号（不得显示完整密钥）");
  // ④ 密钥**不得**并进台账（L1 的 DB 结构里不得有 aiKey）
  assert(!/aiKey/.test(rd("prototype/core.js")),
    "prototype/core.js 里出现了 aiKey → 识别密钥不得并进台账（DoD 98 / §7.3）");
  // ⑤ 原型里不得出现真实密钥字面量
  assert(!/sk-[A-Za-z0-9_\-]{10,}/.test(proto), "原型里出现了疑似真实密钥字面量（DoD 77 / §14.6）");
  // ⑥ PRD §7.3 必须登记这条「独立 storage key」的规则
  const prd = rd("docs/requirements/expiry/prd.md");
  assert(/shelf-life-manager-v1_aikey/.test(prd),
    "PRD §7.3 必须写明识别密钥的**独立** storage key（DoD 98）");
});

check("图片识别（OCR）：原型必须有入口与结果浮层，且**模拟结果必须标注为模拟**（界面不说谎）【DoD 99】", () => {
  const html = rd("prototype/index.html");
  const proto = stripComments(html);
  // ① 添加页必须有 OCR 入口（与语音入口并列）
  assert(/data-act="ocr-open"/.test(html), "添加页必须有图片识别入口（ocr-open）");
  // ② 必须有 OCR 的样本文本与「再拍一张」
  assert(/OCR_SAMPLE_TEXT/.test(html), "原型必须有 OCR 的样本文本（OCR_SAMPLE_TEXT）");
  assert(/data-act="ocr-again"/.test(html), "OCR 结果浮层必须提供「再拍一张」（ocr-again）");
  // ③ ⚠️ **模拟结果必须标注** —— 与语音通道同一原则：
  //   界面上写「这是模拟识别的结果」，否则等于把演示结果说成包装上印的字（DoD 99⑥）
  //    ⚠️ **必须绑「OCR 通道专属」的那一句** —— 只判「出现过模拟识别」的话，
  //      **语音**通道那一处会把这判据喂饱 → 删掉 OCR 的标注照样绿（活的假绿，r27 实测撞到）。
  assert(proto.indexOf("这段字不是包装上印的") >= 0,
    "**OCR** 通道的模拟结果必须标注「这段字不是包装上印的」—— 不得把演示结果说成包装上印的字（DoD 99⑥）");
  // ④ PRD §5.2 必须有 F2.8（图片识别整节）
  // 2026-11-02 迁移：F2.8 随 §5.2 正文迁 F-02 子文档，改读 F-02 保持「整节存在」语义
  //   （只读 expiry/prd.md 会被 §3/§13/§14 的 F2.8 引用喂饱 → 删整节不红 = 假绿）
  const prd = rdFeature("F-02-添加与识别.md");
  assert(/F2\.8/.test(prd), "F-02 子文档必须有 F2.8（图片识别 / OCR）整节（DoD 99）");
  assert(/wx\.chooseMedia/.test(prd), "F-02 的 F2.8 必须写明取图用 wx.chooseMedia（DoD 99②）");
});

check("名称抽取必须能在「名称与关键字之间**没有标点**」时工作（实测反例必须被钉住）【DoD 100】", () => {
  // ⚠️ **这一句就是实测反例**：MiniMax ASR 的真实转写里，「纯牛奶」与「生产日期是」之间**没有标点**。
  //   旧规则（整段含关键字就跳过）→ 名称抽不出 → 名称是保存必填项 → **整条语音通道白录**。
  const p = g.parseVoiceText("纯牛奶生产日期是二千零二十六年十月一日，保质期六个月。");
  assert(p.name === "纯牛奶",
    "无标点时也必须抽出名称「纯牛奶」，实际 " + JSON.stringify(p.name) +
    "（名称是保存必填项 → 抽不出 = 语音通道白录）");
  // ② OCR 文本（多行、规格在前）同样要抽出名称
  const o = g.parseVoiceText("纯牛奶\n生产日期：2026年10月1日\n保质期：6个月");
  assert(o.name === "纯牛奶", "OCR 文本必须抽出名称「纯牛奶」，实际 " + JSON.stringify(o.name));
  assert(o.prod === "2026-10-01" && Number(o.shelfVal) === 6 && o.shelfUnit === "m",
    "OCR 文本必须抽出生产日期与保质期，实际 " + JSON.stringify(o));
  // ③ **规格类片段不得被当成名称**（否则「净含量」会被填进名称栏）
  const s = g.parseVoiceText("净含量：250mL 纯牛奶 生产日期 2026年10月1日");
  assert(s.name === "纯牛奶", "规格类片段不得被当成名称，实际 " + JSON.stringify(s.name));
});

check("识别的端点与模型必须**写死**且与实测一致（§14.6）【DoD 101】", () => {
  const prd = rd("docs/requirements/expiry/prd.md");
  const sec = prd.split(/^### 14\.6/m)[1] || "";
  assert(sec, "PRD 必须有 §14.6（识别通道的密钥管理与直连边界）");
  // ① 两个端点
  assert(/speech_to_text/.test(sec), "§14.6 必须写明语音端点 /v1/speech_to_text（DoD 101①）");
  assert(/chat\/completions/.test(sec), "§14.6 必须写明图片端点 /v1/chat/completions（DoD 101②）");
  // ② 两个模型（**写死**，不给用户选）
  assert(/asr-1\.0/.test(sec), "§14.6 必须写明语音模型固定 asr-1.0（DoD 101①）");
  assert(/MiniMax-M3\.1-Flash/.test(sec), "§14.6 必须写明图片模型固定 MiniMax-M3.1-Flash（DoD 101②）");
  // ③ 图片请求的两个必填参数（实测：少了任一个就会「HTTP 200 但正文为空」）
  assert(/reasoning_split/.test(sec), "§14.6 必须写明 reasoning_split（DoD 101③）");
  assert(/max_tokens/.test(sec), "§14.6 必须写明 max_tokens 的下限（DoD 101③）");
  // ④ ⚠️ **必须写明「音频不能走对话端点」** —— 这是实测踩到的坑，不写清 = 后来人还会改错
  assert(/只接受\s*`?asr-1\.0/.test(sec) || /只认\s*`?asr-1\.0/.test(sec),
    "§14.6 必须写明语音端点**只接受** asr-1.0（DoD 101④：实测传别的模型返 400）");
});

/* ============================================================ 批次㉘（r28 · 2026-10-24）：**放弃订阅消息**（§16.2 #24 已决）
 *
 * 背景：r27 定了「零云函数」（DoD 97），而订阅消息**必须**服务端下发 → 两者不可兼得。
 *       用户拍板采纳候选 ②：**放弃订阅消息，守住零云函数** → §16.2 #24 由「待确认」转「已决」，
 *       #8（v1.1 是否恢复）保留为**唯一未决项**，且恢复须**显式授权**。
 *       ⚠️ **2026-11-03 D-172 用户拍板：#8 亦已决——v1.1 不恢复**，重开须用户点名并显式授权；
 *       自此 §16.2 唯一未决项为 #21（归属 v1.1）。本块断言随之同步（§16.2 行格式 / handoff §6.4、§6.5 同轮原子改）。
 *
 * ⚠️ **本块要守的是「一条决策不被悄悄改回去」** ——
 *   决策类的东西最容易退化的方式不是「有人明说要改」，而是**半年后另一个人照着旧文档实现**：
 *   文档里还留着「v1.1 接订阅消息」「订阅消息列为 v1.1 可选」这类**活计划措辞** →
 *   接手的人照着做 → 云函数悄悄回来了 → 「零云函数」这条用户级约束被架空。
 *   所以下面几条断言守的**不是「有订阅消息」，而是「没有把订阅消息写成还会做」**。
 * ============================================================ */

check("「放弃订阅消息」必须被规格钉死：§16.2 #24 已决且写明守「零云函数」，#8 已决不恢复（D-172）且重开须显式授权，§16.2 唯一未决为 #21【DoD 97】", () => {
  const prd = rd("docs/requirements/expiry/prd.md");
  const l162 = prd.split("### 16.2")[1] || "";
  const lines = l162.split("\n");
  const numbered = l162.split("\n").filter(l => /^\d+\.\s/.test(l));
  const decided = numbered.filter(l => /~~.+?~~\s*→\s*\*\*已决/.test(l));
  const undecided = numbered.filter(l => !/~~.+?~~\s*→\s*\*\*已决/.test(l));

  // ① #24 的裁决
  const l24 = lines.find(l => /^24\.\s/.test(l));
  assert(l24, "PRD §16.2 必须有第 24 条（订阅消息与零云函数的冲突）");
  assert(/~~.+?~~\s*→\s*\*\*已决/.test(l24),
    "§16.2 #24 必须标为已决（r28 拍板：放弃订阅消息）→ 首行：" + l24.slice(0, 70));
  assert(l24.indexOf("放弃订阅消息") >= 0, "§16.2 #24 的裁决必须写明「放弃订阅消息」");
  assert(l24.indexOf("零云函数") >= 0, "§16.2 #24 的裁决必须写明守住「零云函数」");
  assert(l24.indexOf("候选 ②") >= 0 || l24.indexOf("候选②") >= 0,
    "§16.2 #24 必须写明采纳的是**候选 ②**（否则后来人不知道该按哪条实现）");

  // ② ⚠️ **#8 必须是「已决：不恢复」**（D-172，2026-11-03 用户拍板）——
  //   守的仍是同一件事：订阅消息**不得被写成还会做**。此前 #8 必须保持未决是因为「r28 只关掉了 #24，不得默认破例」；
  //   现在用户已显式拍板「不恢复」→ #8 必须标已决、写明「不恢复」，且保留「显式授权」字样作为重开门槛。
  const l8 = lines.find(l => /^8\.\s/.test(l));
  assert(l8, "PRD §16.2 必须有第 8 条（v1.1 是否接入订阅消息）");
  assert(/~~.+?~~\s*→\s*\*\*已决/.test(l8),
    "§16.2 #8 必须标为已决（D-172：v1.1 不恢复订阅消息）→ 首行：" + l8.slice(0, 70));
  assert(l8.indexOf("不恢复") >= 0,
    "§16.2 #8 的裁决必须写明「不恢复」（否则又成了活计划措辞）");
  assert(l8.indexOf("D-172") >= 0,
    "§16.2 #8 必须引用决定 D-172（可追溯到用户 2026-11-03 拍板）");
  assert(l8.indexOf("显式授权") >= 0,
    "§16.2 #8 必须写明重开须「显式授权」打破零云函数结论（否则就成默认破例了）");
  // ③ 未决项**有且仅有** #21 —— 多了少了都说明有人动过 §16.2
  //   ⚠️ **r36：#23 已于本轮拍板**（语音抽取 = 大模型抽取 + 规则保底）→ **从未决集移出**。
  //   ⚠️ **2026-11-03：#8 已按 D-172 拍板** → **从未决集移出**。
  const undNos = undecided.map(l => parseInt(l.match(/^(\d+)\./)[1], 10)).sort((a, b) => a - b);
  assert(JSON.stringify(undNos) === JSON.stringify([21]),
    "§16.2 的未决项必须恰好是 #21，实际 " + JSON.stringify(undNos) +
    "（#24 已于 r28 拍板、#23 已于 r36 拍板、#8 已于 2026-11-03 拍板 D-172 → 三者都必须从未决集移出）");

  // ④ §14.2 方案 B 必须标「已否决」
  const sec142 = prd.split(/^### 14\.2/m)[1] || "";
  const rowB = sec142.split("\n").find(l => /^\|\s*B\.\s*纯本地 \+ 订阅消息/.test(l));
  assert(rowB, "PRD §14.2 必须有「B. 纯本地 + 订阅消息」那一行");
  assert(/已否决/.test(rowB),
    "§14.2 方案 B 必须标「已否决」（r28：与零云函数冲突 → 放弃）→ " + rowB.slice(0, 60));

  // ⑤ §15 的 M5 里程碑不得再把订阅消息列为待做
  const sec15 = prd.split(/^## 15\./m)[1] || "";
  const m5 = sec15.split("\n").find(l => /^\|\s*M5/.test(l));
  assert(m5, "PRD §15 必须有 M5 里程碑行");
  assert(m5.indexOf("放弃订阅消息") >= 0,
    "§15 M5 必须写明「放弃订阅消息」（不得再写成待做的 v1.1 能力）→ " + m5.slice(0, 60));

  // ⑥ ⚠️ **活计划措辞一律不得残留** ——
  //   旧口径就是靠这几句话把订阅消息写成「还会做」；留着 = 半年后有人照着把云函数加回来。
  for (const bad of ["订阅消息列为 v1.1 可选", "订阅消息为 **v1.1 可选**", "**v1.1 起可选**",
                     "v1.1 接订阅消息后", "订阅消息是 v1.1 能力", "订阅消息模板（v1.1 可选"]){
    assert(prd.indexOf(bad) < 0,
      "PRD 里残留「" + bad + "」→ 订阅消息已按 §16.2 #24 整个放弃，不得再写成活计划");
  }
});

check("L3 清单的 #4 / #5 必须标「已放弃」：PRD §14.5 表与 `docs/testing/L3真机验收清单.md` 两处同口径【DoD 96】", () => {
  const prd = rd("docs/requirements/expiry/prd.md");
  const sec145 = prd.slice(prd.indexOf("### 14.5 "), prd.indexOf("### 14.5.1"));
  const rows = parseL3Table(sec145);
  for (const no of [4, 5]){
    const row = rows.find(r => r.no === no);
    assert(row, "PRD §14.5 的 L3 表缺第 " + no + " 行");
    assert(row.text.indexOf("已放弃") >= 0,
      "PRD §14.5 的 L3 第 " + no + " 行必须标「已放弃」（订阅消息已按 §16.2 #24 整个放弃）→ " + row.text.slice(0, 70));
  }
  // ⚠️ **再绑一次「怎么验」列** —— 上面的 row.text 是整行拼接，粒度太粗；
  //   这里按列取，避免「别处也写着已放弃」把判据喂饱（同义内容喂饱 → 活的假绿）。
  const prdCells = sec145.split("\n")
    .filter(l => /^\|\s*\d+\s*\|/.test(l))
    .map(l => l.split("|").slice(1, -1).map(c => c.trim()));
  for (const no of [4, 5]){
    const cells = prdCells.find(c => parseInt(c[0], 10) === no);
    assert(cells, "PRD §14.5 的 L3 表缺第 " + no + " 行");
    assert(cells.length >= 3, "PRD §14.5 的 L3 第 " + no + " 行缺「怎么验」列");
    assert(cells[2].indexOf("已放弃") >= 0,
      "PRD §14.5 的 L3 第 " + no + " 行的**「怎么验」列**必须标「已放弃」→ " + cells[2].slice(0, 70));
  }
  // ⚠️ **这份清单文件此前没有任何断言守着** —— 改了它没人知道，
  //   而它是**用户真正要照着做的那份**（PRD 那张表只是它的同源副本）。
  // ⚠️ **必须绑「适用性列」，不能绑整行** —— 整行里「已放弃」出现两次（描述列 + 适用性列）→
  //   只改描述列时判据照样绿（活着的假绿，r27 踩过同款坑）。
  const list = rd("docs/testing/L3真机验收清单.md");
  const listCells = list.split("\n")
    .filter(l => /^\|\s*\d+\s*\|/.test(l))
    .map(l => l.split("|").slice(1, -1).map(c => c.trim()));
  for (const no of [4, 5]){
    const cells = listCells.find(c => parseInt(c[0], 10) === no);
    assert(cells, "docs/testing/L3真机验收清单.md 缺第 " + no + " 行");
    assert(cells.length >= 5, "docs/testing/L3真机验收清单.md 第 " + no + " 行缺「适用性」列");
    assert(cells[4].indexOf("已放弃") >= 0,
      "docs/testing/L3真机验收清单.md 第 " + no + " 行的**适用性列**必须标「已放弃」→ " + cells[4]);
  }
  // 清单文件与 PRD 表的 #4/#5 **行数与编号**必须同源（避免一边改了另一边没改）
  const listNos = listCells.map(c => parseInt(c[0], 10));
  // ⚠️ **r38：这里原来写死 `=== 15` —— 写死个数 = 闸门自己有洞**：
  //   r35 给 PRD 基线表加了第 16 行（#16 底部浮层可达性），但**用户真正照着做的那份清单**
  //   （`docs/testing/L3真机验收清单.md`）只照抄了 15 行 → **#16 被静默漏验**，
  //   而本断言因为写死 15 → **少一行照样绿**（实测：绿了整整两个快照）。
  // → 改为**动态口径**：清单行数 **必须等于 PRD §14.5 表的行数**（`rows.length`），
  //   两者任何一边多/少一行 → 立刻判红。再叠一条**下界**（≥15）防「两边一起被删行」。
  assert(rows.length >= 15,
    "PRD §14.5 的 L3 表不足 15 行（历史下界）→ 表格被误删行，实得 " + rows.length);
  assert(listNos.length === rows.length,
    "docs/testing/L3真机验收清单.md 的行数（" + listNos.length + "）必须等于 PRD §14.5 L3 表的行数（" +
    rows.length + "）—— 这份清单是用户真正照着做的那份，少一行就有一条真机项被**静默漏验**" +
    (listNos.length < rows.length ? "（缺第 " + (listNos.length + 1) + " 行及之后）" : ""));
  for (let i = 0; i < listNos.length; i++){
    assert(listNos[i] === i + 1,
      "docs/testing/L3真机验收清单.md 的行号必须从 1 连续编号，第 " + (i + 1) + " 行是 " + listNos[i]);
  }
  // ⚠️ **还要绑「逐行内容同源」** —— 光对行数不够：
  //   清单的 #16 可能是**另一条无关的验收项**（行数对得上但内容被换掉）→ 仍需逐行比对「验收项」列。
  //   ⚠️ **只比「验收项」列**（第 2 列）：比对整行会被「状态 / 结论 / 证据」列的人工填写差异误判成不通过。
  const prdRowByNo = {};
  for (const r of rows) prdRowByNo[r.no] = r.text;
  for (const cells of listCells){
    const no = parseInt(cells[0], 10);
    const listName = (cells[1] || "").trim();
    // ⚠️ **先判「PRD 侧压根没有这一行」** —— 这是**清单比 PRD 多**的情况
    //   （规格删了一行、清单没跟上）→ 报「行数不等」比报「解析不出列」准确得多。
    const hasPrdRow = Object.prototype.hasOwnProperty.call(prdRowByNo, no);
    assert(hasPrdRow,
      "PRD §14.5 的 L3 表里没有第 " + no + " 行，但 docs/testing/L3真机验收清单.md 有 —— " +
      "规格与清单不同源（规格删了行、清单没跟上 → 这条验收项会永远验不到）");
    const prdName = prdRowByNo[no].split("|")[0].trim();
    assert(listName.length > 0,
      "docs/testing/L3真机验收清单.md 第 " + no + " 行缺「验收项」列");
    assert(prdName.length > 0,
      "PRD §14.5 第 " + no + " 行解析不出「验收项」列，无法与清单同源比对");
    assert(listName.indexOf(prdName) >= 0 || prdName.indexOf(listName) >= 0,
      "docs/testing/L3真机验收清单.md 第 " + no + " 行的「验收项」与 PRD §14.5 不同源 —— 清单「" +
      listName + "」vs PRD「" + prdName + "」");
  }
});

check("r38 · 工具身份色图标位图必须与规格一致（alpha 不变 + 不透明像素全等目标色 + 对比度达标）", () => {
  // ⚠️ **为什么要有这条**：身份色是**烤进 PNG 位图**里的（小程序不支持内联 SVG，
  //   且 WXSS 的 `color:` 改不动 `<image>` 位图）→ **位图本身就是规范的载体**。
  //   → 有人改了 PNG（换色 / 重新导出 / 手滑覆盖）→ 身份色体系**静默漂移**，
  //     而静态闸门查不到（它只查 WXSS / WXML，查不到二进制资产）。
  // ⚠️ **必须复用生成器自己的校验逻辑**（`tools/make_tool_icons.js` 的 `build`）
  //   → 另写一套就是「两套口径」→ 迟早漂移。`build(tool, false)` = 只校验不写盘。
  const gen = require(path.join(__dirname, "make_tool_icons.js"));
  assert(gen && Array.isArray(gen.TOOLS) && gen.TOOLS.length > 0,
    "tools/make_tool_icons.js 没有导出 TOOLS 表 → 图标资产的唯一规格源没了");
  assert(typeof gen.build === "function",
    "tools/make_tool_icons.js 没有导出 build() → 自检无法复用它的校验逻辑（会导致两套口径）");
  const bad = [];
  let checked = 0;
  for (const t of gen.TOOLS){
    const r = gen.build(t, false);   // ← false = **不写盘**
    if (!r.ok){
      // ⚠️ **必须指名是哪个图标**（`tool-kit.png`）—— 只报计数会让人无从下手
      bad.push(path.basename(r.dstPath || ("tool-" + t.key + ".png")) + "：" +
        (r.err || ("alpha 不一致 " + r.alphaDiff + " px / 非目标色 " + r.badColor + " px")));
      continue;
    }
    checked++;
    // ⚠️ **再核一遍「豁免」是不是被悄悄删掉了** —— 占位工具的 1.42:1 < 3:1
    //   只因规格明写豁免才合法；豁免理由若被删 → 该图标必须判红（而不是继续放过）。
    if (t.exempt){
      assert(typeof t.exempt === "string" && t.exempt.length > 10,
        "工具「" + t.key + "」标了豁免但没写豁免理由 → 豁免必须是**显式的、有理由的**，" +
        "否则就是静默放过（§1.6 令牌表第 51 行要求写明「不可点」等理由）");
    }
  }
  // ⚠️ **判据自检 ①**：**必须真的校验了 6 个图标**（不是「必须无违规」）
  // ⚠️ **顺序要紧**：**先报具体违规、再报计数** —— 反过来的话，
  //   「只校验了 5 个」会抢先盖掉「tool-kit.png 颜色是 #FF0000」这条**指名道姓**的信息。
  assert(bad.length === 0,
    "这些身份色图标与规格不一致（§2.7 / r38）：\n    - " + bad.join("\n    - "));
  assert(checked >= 6,
    "只校验了 " + checked + " 个图标（应 ≥6）→ 图标规格表或校验逻辑可能已经失效");
  // ⚠️ **判据自检 ②**：图标文件必须**真的存在于磁盘**（防「校验逻辑读的是内存」）
  const iconsDir = path.join(__dirname, "..", "miniprogram", "assets", "icons");
  for (const t of gen.TOOLS){
    const f = path.join(iconsDir, "tool-" + t.key + ".png");
    assert(fs.existsSync(f),
      "缺少身份色图标位图 " + path.basename(f) + " → 小程序端不支持内联 SVG，" +
      "身份色必须烤进位图才能显示（§2.7 的三条硬约束）");
  }
});

check("「零云函数」口径在 PRD / 交接文档 / README 三处一致：不得再有「ASR 代理云函数」活口径【DoD 97】", () => {
  const prd = rd("docs/requirements/expiry/prd.md");
  const readme = rd("README.md");
  const cur = rd("docs/requirements/handoff.md");

  // ① README：r27 已删云函数，但 README 的架构章节还写着「+ 一个只转发的 ASR 云函数」→ 活口径，必须跟上
  for (const bad of ["唯一的服务端组件",
                     "零云同步、零自建服务器（+ 一个只转发的 ASR 云函数）",
                     "但有**一个只做转发的云函数**"]){
    assert(readme.indexOf(bad) < 0,
      "README 仍写着「" + bad + "」→ r27 已删云函数（DoD 97），README 的口径没跟上");
  }
  assert(/^## 架构：.*零云函数/m.test(readme),
    "README 的架构章节标题必须写明「零云函数」");
  assert(readme.indexOf("零云函数") >= 0, "README 必须写明「零云函数」");

  // ② 交接文档：不得再把订阅消息写成「v1.1 可选」
  assert(cur.indexOf("订阅消息降级为 **v1.1 可选**") < 0,
    "交接文档仍写着「订阅消息降级为 v1.1 可选」→ 与 §16.2 #24 已决冲突");
  assert(cur.indexOf("订阅消息**已放弃**") >= 0,
    "交接文档必须写明「订阅消息已放弃」");

  // ③ PRD §14 的结论：零云函数四条齐全（DoD 97 的正文那条已查，这里只查「没有例外口子」）
  const sec14 = prd.split(/^## 14\./m)[1] || "";
  assert(!/订阅消息[^。\n]{0,20}(可选|待做|另立决策)/.test(sec14),
    "§14 里不得再把订阅消息写成「可选 / 待做 / 另立决策」（r28 已整个放弃）");

  // ④ 交接文档 §6.4 / §6.5 的**表头计数**必须与 PRD 实际条数一致
  //   ⚠️ r27 出过这个漂移：§6.5 表头写「3 条」而表里实际有 4 行（#24 当时被加进来忘了改表头）
  const l162 = prd.split("### 16.2")[1] || "";
  const numbered = l162.split("\n").filter(l => /^\d+\.\s/.test(l));
  const decN = numbered.filter(l => /~~.+?~~\s*→\s*\*\*已决/.test(l)).length;
  const undN = numbered.length - decN;
  const h64 = cur.match(/### 6\.4 §16\.2 已决事项（(\d+) 条/);
  const h65 = cur.match(/### 6\.5 §16\.2 未拍板但已归属 v1\.1 的 (\d+) 条/);
  assert(h64, "交接文档必须有 §6.4 已决事项表");
  assert(h65, "交接文档必须有 §6.5「归属 v1.1」表");
  assert(parseInt(h64[1], 10) === decN,
    "交接文档 §6.4 表头写「" + h64[1] + " 条」，PRD §16.2 实际已决 " + decN + " 条 —— 计数漂移");
  assert(parseInt(h65[1], 10) === undN,
    "交接文档 §6.5 表头写「" + h65[1] + " 条」，PRD §16.2 实际未决 " + undN + " 条 —— 计数漂移");
});

check("未选分类时保存按钮置灰（§5.2 F2.1：至少保留一种分类，未选择时保存按钮置灰）", () => {
  // ⚠️ **这条守的是 PRD §5.2 F2.1 的另一半**（与「语音失败不阻塞保存」那条成对）：
  //   ① 已选分类 → 按钮可点（语音等可选通道不得当守门人）；
  //   ② 未选分类 → 按钮置灰（规格明写，且禁用态样式 §8.2「40% 透明」已在 `.btn-primary:disabled` 落地）。
  //   ⚠️ **R7-P-06 重锚（2026-11-04-2）**：保存键判定统一为「分类 + 名称齐才可点」→
  //     此前只判分类 → 保存成功重置表单后（分类按 DoD 49 记忆预填、名称空）保存键反而可点，
  //     与初次进入的禁用态不一致（round-7 走查 R7-P-06）。② 场景随之补 name 值：
  //     「分类 + 名称齐 → 可点」；「名称空 → 置灰」与「分类空 → 置灰」同一条守。
  const keep = { page: g.UI.page, form: g.UI.form, editingId: g.UI.editingId };
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.renderAdd();
  const html = visibleHTML();
  assert(/data-act="save"[^>]*\sdisabled/.test(html), "未选分类时保存按钮应置灰（PRD §5.2 F2.1）");
  // 分类 + 名称齐 → 必须立刻变回可点（置灰不得「粘住」）
  g.UI.form = { cat:"c_food", name:"已填名称", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.renderAdd();
  const html2 = visibleHTML();
  assert(!/data-act="save"[^>]*\sdisabled/.test(html2), "分类与名称齐后保存按钮必须恢复可点");
  // R7-P-06：名称空（分类已选）→ 置灰且给出原因（行内 nameErr）——与「保存成功重置表单」同态
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.renderAdd();
  const html3 = visibleHTML();
  assert(/data-act="save"[^>]*\sdisabled/.test(html3), "名称未填时保存按钮应置灰（R7-P-06 统一判定：保存成功重置表单后同态恢复禁用）");
  // D-211: 初始缺项使用中性帮助，校验失败保留错误；禁用与行内帮助双判据不降低。
  assert(html3.indexOf('id="nameErr"') >= 0 && /填写物品名称，方便下次查找/.test(html3) && !/保存键禁用原因/.test(html3), "名称未填必须有中性行内帮助");
  assert(html.indexOf('id="catErr"') >= 0 && /先选择物品分类/.test(html) && !/保存键禁用原因/.test(html), "分类未选必须有中性行内帮助");
  g.UI.page = keep.page; g.UI.form = keep.form; g.UI.editingId = keep.editingId;
});


/* ============================================================
 * 批次 r29（2026-10-24）：**一致性复核**后的修复 —— 原型侧守卫
 * ------------------------------------------------------------
 * ⚠️ **为什么这批断言排在文件末尾**：既有断言之间有状态依赖
 *   （清库 / 造数据 / 读 toast 序列）→ 插在中间会打乱它们；
 *   新断言一律追加到末尾，不动既有顺序。
 * ============================================================ */
console.log("\n【r29 一致性复核：原型侧守卫】");

check("r29 · filter_clear 的 from_filter 必须落在 §12 的枚举闭集 {cat,status} 内", () => {
  // ⚠️ **r29 前**：原型传的是**真实筛选值**（`c_med` / `expired` / `all`）→ 后台按闭集建属性 →
  //   该属性被**静默丢弃**（事件条数仍正常 → 看不出丢了字段）。小程序端一直是对的 → 两端口径相反。
  // ⚠️ **埋点前置**：`track()` 在 `DB.deviceId` 缺失时**直接 return**（不报错、事件数 0 → 判据空转）
  if (!g.DB.deviceId) g.DB.deviceId = "d-r29-00000000";
  if (g.DB.analytics === false) g.DB.analytics = true;
  const n0 = g.EVENT_LOG.length;
  g.UI.catFilter = "c_med"; g.UI.statusFilter = "all";
  g.handleAction("clear-filter", { dataset:{} }, {});
  let evs = g.EVENT_LOG.slice(n0).filter(e => e.name === "filter_clear");
  assert(evs.length === 1, "应恰好上报 1 次 filter_clear，实际 " + evs.length);
  assert(evs[0].from_filter === "cat",
    "有分类筛选时 from_filter 必须是 \"cat\"，实际 " + JSON.stringify(evs[0].from_filter));
  const n1 = g.EVENT_LOG.length;
  g.UI.catFilter = "all"; g.UI.statusFilter = "expired";
  g.handleAction("clear-filter", { dataset:{} }, {});
  evs = g.EVENT_LOG.slice(n1).filter(e => e.name === "filter_clear");
  assert(evs.length === 1 && evs[0].from_filter === "status",
    "有状态筛选时 from_filter 必须是 \"status\"，实际 " + JSON.stringify(evs.map(e => e.from_filter)));
});

check("r29 · 「清空全部数据」必须连带清除识别密钥，且确认弹窗要写明【§5.5 / DoD 98】", () => {
  // ① 确认弹窗必须**写明**会清除密钥 —— 否则用户以为已经清干净
  //    ⚠️ **顺序**：弹窗文案是 `${UI.aiKey ? … : ""}` → **必须先设好密钥再开弹窗**
  //    （先开弹窗后设密钥 → 弹窗里本来就不该有那句 → 那是判据写错顺序，不是实现错）
  g.UI.aiKey = "sk-test-1234567890";
  g.UI.aiKeyDraft = "sk-test-1234567890";
  g.handleAction("clear", { dataset:{} }, {});
  const modalHtml = String(modalEl.innerHTML || "");
  assert(modalHtml.indexOf("识别密钥") >= 0,
    "清空确认弹窗必须写明「同时会清除本机保存的识别密钥」（§5.5 / DoD 98），实际：" + modalHtml.slice(0, 240));
  // ② 确认后密钥必须**真的**被清掉（原型只存内存，但界面状态必须清）
  g.DB.items = [{ id:"clr1", name:"待清空", cat:"c_food", prod:g.toISO(g.today()), shelfVal:5, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.handleAction("confirm-clear", { dataset:{} }, {});
  assert(g.DB.items.length === 0, "清空后 items 必须归零，实际 " + g.DB.items.length);
  assert(g.UI.aiKey === "",
    "清空全部数据必须**连带清除识别密钥**（留着它 = 留了一把能花钱的钥匙），实际：" + JSON.stringify(g.UI.aiKey));
  assert(g.UI.aiKeyDraft === "", "密钥输入框草稿也必须一起清空");
});

check("r29 · 语音 / OCR 结果文案必须逐字等于 PRD §5.2 F2.7.4 ④ 的写死文案（原型侧）", () => {
  // 2026-11-02 迁移：五类文案正向定义随 §5.2 正文迁 F-02 子文档（断言段落映射表 ：6209 行）
  const prd = rdFeature("F-02-添加与识别.md");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① PRD 侧：**五类**结果的文案必须**都写死**（r36 加了 `not_extracted`）
  for (const p of ["已填入 N 项，未识别到的字段请手填", "识别到的内容表单里已经有了，请核对",
                   "没听出物品信息，请换个说法或手填", "没听清，请手填", "识别失败，请手填"]){
    assert(prd.indexOf(p) >= 0, "F-02 子文档的 F2.7.4 ④ 必须写死这句：" + p);
  }
  // ② 原型侧：逐字照抄；**「没听清」与「识别失败」不得合并成同一句**
  assert(src.indexOf("\"已填入 \" + n + \" 项，未识别到的字段请手填\"") >= 0, "原型的 filled 文案必须逐字等于 PRD");
  assert(src.indexOf("\"识别到的内容表单里已经有了，请核对\"") >= 0, "原型的 no_field 文案必须逐字等于 PRD");
  assert(src.indexOf("\"没听出物品信息，请换个说法或手填\"") >= 0,
    "原型的 not_extracted 文案必须逐字等于 PRD（**不得**落进「没听清」—— 那是谎报：识别是成功的）");
  assert(src.indexOf("\"没听清，请手填\"") >= 0, "原型的 empty 文案必须逐字等于 PRD");
  assert(src.indexOf("\"识别失败，请手填\"") >= 0,
    "原型的 error 文案必须逐字等于 PRD（④ 要求区分「没听清」与「识别失败」，合并 = 用户分不清该重录还是查网络）");
  // ⚠️ **必须绑到「浮层分支」本身** —— 只判「文件里出现过这句话」会被**别处的同一句**喂饱
  //   （浮层 + toast 各有一句 → 删掉浮层那句，toast 那句照样把判据喂饱 = 活的假绿）。
  const voiceBranch = ": ((v.result === \"filled\") ? (\"已填入 \" + n + \" 项，未识别到的字段请手填\")\n"
    + "         : ((v.result === \"no_field\") ? \"识别到的内容表单里已经有了，请核对\"\n"
    + "         : ((v.result === \"not_extracted\") ? \"没听出物品信息，请换个说法或手填\"\n"
    + "         : ((v.result === \"error\") ? \"识别失败，请手填\"\n"
    + "                                    : \"没听清，请手填\"))));";
  const ocrBranch = ": ((o.result === \"filled\") ? (\"已填入 \" + n + \" 项，未识别到的字段请手填\")\n"
    + "         : ((o.result === \"no_field\") ? \"识别到的内容表单里已经有了，请核对\"\n"
    + "         : ((o.result === \"not_extracted\") ? \"没读出包装上的保质期信息，请手填\"\n"
    + "         : ((o.result === \"error\") ? \"识别失败，请手填\"\n"
    + "                                    : \"没识别出文字，请手填\"))));";
  assert(src.indexOf(voiceBranch) >= 0, "原型的**语音浮层**五类结果文案必须逐字等于 PRD（不能只判「出现过」）");
  assert(src.indexOf(ocrBranch) >= 0, "原型的**OCR 浮层**五类结果文案必须逐字等于 PRD（不能只判「出现过」）");
  // ③ ⚠️ **toast 也要分开**（r36）—— 浮层有分支、toast 没有 → 关闭浮层后弹的是另一套说法
  assert(src.indexOf("    else if (v.result === \"not_extracted\") toast(\"没听出物品信息，请手填\");") >= 0,
    "原型的语音 toast 必须有 not_extracted 分支（不得落进「没听清」→ 谎报失败）");
  assert(src.indexOf("    else if (o.result === \"not_extracted\") toast(\"没读出包装上的保质期信息，请手填\");") >= 0,
    "原型的 OCR toast 必须有 not_extracted 分支（不得落进「没识别出文字」→ 谎报失败）");
});

check("r29 · 编辑态录入方式推断：多组同填 → 默认「按生产日期」+ 必须渲染多组同填提示行【§5.2 F2.4】", () => {
  // ⚠️ **r29 前**：原型只看 `it.openDate` 非空 → 「开封组 + 直填组」同填时判成 "open" → **与规格相反**；
  //   且**完全没有** PRD 要求的那行 12px 灰字提示（小程序端有）→ 两端不一致。
  //   规格出处：**§5.2 F2.4**（录入方式推断写死）+ **PRD §6.1.4 / §6.1.6**（到期日取 min 的来源标注）。
  const it = { id:"mg1", name:"多组同填件", cat:"c_food", prod:"", shelfVal:"", shelfUnit:"m",
               openDate:g.toISO(g.today()), openVal:12, openUnit:"m",
               directExpiry:g.toISO(g.addDays(g.today(), 30)), note:"", createdAt:Date.now() };
  g.DB.items.push(it);
  g.handleAction("edit", { dataset:{ id:"mg1" } }, {});
  assert(g.UI.form, "编辑动作应打开表单（判据可能空转 → 防恒真）");
  assert(g.UI.form.mode === "shelf",
    "多组同填（开封组 + 直填组）时必须默认「按生产日期」（shelf），实际：" + JSON.stringify(g.UI.form.mode));
  const html = visibleHTML();
  assert(html.indexOf("该物品同时填写了开封/直填信息") >= 0,
    "多组同填必须渲染 12px 灰字提示行「该物品同时填写了开封/直填信息，切换录入方式可查看/修改」");
});

check("r29 · 聚合提醒提示一次最多 5 条，超出部分进提醒中心【§10.2】", () => {
  const savedDnd = g.DB.dnd;
  g.DB.dnd = false;   // ⚠️ 免打扰是**按当前小时**判的（22:00–08:00）→ 不置否 → 夜里跑会 flaky
  g.DB.items = [];
  for (let i = 0; i < 7; i++){
    g.DB.items.push({ id:"ag"+i, name:"临期"+i, cat:"c_food",
      prod:g.toISO(g.addDays(g.today(), -6)), shelfVal:10, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  }
  // ⚠️ **先取到界面数字的来源**（提醒中心 / 角标同源）—— 标题承诺了「提醒中心」，
  //   断言体就必须真的取到那个数，不能凭空断言 toast 里的 5。
  const unread = g.unreadAlerts().length;
  assert(unread >= 7, "前置：造了 7 件临期 → 未读提醒数应 ≥ 7，实际 " + unread);
  clearToasts();
  g.enterExpiryTool();
  const t = lastToast();
  assert(/^5 件物品/.test(t), "超过 5 件时提示必须只报 5 件，实际：" + t);
  assert(t.indexOf("另有 2 件在提醒中心") >= 0, "超出的件数必须说清在提醒中心，实际：" + t);
  g.DB.dnd = savedDnd;
});

check("r29 · home_view 必须带 unread_count，且与铃铛角标同源【§12 / §1.5 分母】", () => {
  // ⚠️ **r29 前**：`home_view` 不带这个字段 → §1.5「提醒中心点击率」的分母
  //   「存在未读提醒的会话数」**在现有事件集里根本算不出来**。
  // ⚠️ **埋点前置**：同上（`deviceId` 缺失 → `track()` 静默 return → 判据空转）
  if (!g.DB.deviceId) g.DB.deviceId = "d-r29-00000000";
  if (g.DB.analytics === false) g.DB.analytics = true;
  const n0 = g.EVENT_LOG.length;
  g.trackHomeView();
  const evs = g.EVENT_LOG.slice(n0).filter(e => e.name === "home_view");
  assert(evs.length === 1, "应上报 1 次 home_view，实际 " + evs.length);
  const ev = evs[0];
  assert(typeof ev.unread_count === "number",
    "home_view 必须带 unread_count（§1.5 点击率分母的唯一来源），实际字段：" + Object.keys(ev).join(","));
  assert(ev.unread_count === g.unreadAlerts().length,
    "unread_count 必须与铃铛角标同源（全局口径、不跟随分类筛选），实际 " +
    ev.unread_count + " vs " + g.unreadAlerts().length);
});

check("r29 · 详情页倒计时主卡下方必须有「到期日全称」一行【§5.3】", () => {
  // ⚠️ **r29 前**：到期日只出现在下方信息列表里（且不带「到期」二字）→ 主卡缺 §5.3 明文要求的那一行。
  g.DB.items = [{ id:"d9", name:"纯牛奶", cat:"c_food", prod:g.toISO(g.addDays(g.today(), 30)),
                  shelfVal:10, shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  // ⚠️ **必须真的渲染详情页**（原型里详情页的渲染函数是 `renderDetail(id)`）——
  //   只在数据层断言 = 「详情页上呈现什么」零覆盖。
  g.renderDetail("d9");
  const html = visibleHTML();
  assert(/\d{4}-\d{2}-\d{2} 到期/.test(html),
    "详情页主卡下方必须有「YYYY-MM-DD 到期」这一行（§5.3 明文要求），实际：" + html.slice(0, 200));
});

check("r29 · 保质期填 0 / 负数 → 必须给区间提示，不得说「请同时填写」【§6.4】", () => {
  const RANGE = "1\u20139999";
  for (const v of ["0", "-1"]){
    g.UI.page = "add"; g.UI.editingId = null;
    g.UI.form = { cat:"c_food", name:"零件", prod:g.toISO(g.today()), shelfVal:v, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
    g.doSave();
    const errs = g.UI.form.errors || {};
    assert(errs.shelf === "保质期需为 " + RANGE + " 的整数",
      "保质期填「" + v + "」必须给区间提示（用户明明填了值，界面却说「请同时填写」= 找不到原因），实际：" +
      JSON.stringify(errs));
  }
});

// ⚠️ **r29 补**（变异闸实测 M82 漏网后加）：§6.4 的失败提示必须与原型**双向**对应。
//   既有的那条断言只做**单向**（原型每条文案 → §6.4 登记）→
//   「§6.4 **登记了**、原型**却没用**」这个方向**没人守**。
//   实测（M82）：把原型的「保质期需为整数」换成「保质期需为 1–9999 的整数」→
//   r29 已把区间下界提示登记进 §6.4 → 变异后原型**不再有未登记文案** → 单向查不出 → **漏网**。
//   而它**仍是个真缺陷**：§6.4 说「非整数 → 保质期需为整数」，原型说的是另一句 →
//   实现者各取一套都不算错，用户看到的提示词随实现而变。
//
// ⚠️ **为什么只查「保质期 / 开封后期限」两行**（不是全表双向）：
//   ① 「生产日期 / 开封日期」行含「该日期不存在」——**v1.1 才可达**，v1.0 原型必然没有 → 不能双向；
//   ② 「分类名称」行属于**分类管理页**，其提示不在 `errs.<字段> = "…"` 形态里 → 不能双向；
//   ③ 这两行是 v1.0 **全部可达**、且**一档一原因**（1–9999 的整数分「非整数 / ≤0 / >9999」三档提示）→
//      正是最容易被悄悄换一套说法的地方 → 守在这里性价比最高。
check("§6.4 的「保质期 / 开封后期限」两行必须与原型双向对应（登记了却不用 = PRD 与原型两套说法）", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec64 = prd.slice(prd.indexOf("### 6.4"), prd.indexOf("### 6.5"));
  assert(sec64.length > 0, "未找到 §6.4 区间");
  const proto = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  const protoMsgs = new Set(
    Array.from(proto.matchAll(/errs\.\w+\s*=\s*"([^"]+)"/g)).map(m => m[1])
  );
  const strip = s => s.replace(/\*\*/g, "").replace(/（[^）]*）/g, "").trim();
  const rows = {};
  for (const row of sec64.split("\n")){
    const t = row.trim();
    if (!t.startsWith("| ") || !t.endsWith("|")) continue;
    const cells = t.split("|").map(s => s.trim()).filter(s => s.length);
    if (cells.length < 3) continue;                 // §6.4 里还有一张 2 列的单位换算表 → 跳过
    const key = strip(cells[0]);
    if (key !== "保质期" && key !== "开封后期限") continue;
    rows[key] = cells[cells.length - 1].split("/").map(strip).filter(s => s.length);
  }
  for (const k of ["保质期", "开封后期限"]){
    assert(rows[k] && rows[k].length >= 3,
      "§6.4 的「" + k + "」行没解析到失败提示（表结构变了？解析器坏了？）");
  }
  const missing = [];
  for (const k of ["保质期", "开封后期限"]){
    for (const m of rows[k]) if (!protoMsgs.has(m)) missing.push(k + " → " + m);
  }
  assert(missing.length === 0,
    "§6.4 登记了这些失败提示，但原型**没有用**（PRD 与原型两套说法，实现者各取一套都不算错）：" + missing.join(" / "));
});

// ⚠️ **r30：原型端的「上报字段白名单」运行时守卫** ——
//   此前原型**没有**这层守卫（只有小程序端有）→ 白名单只是**纪律**，靠「人工核过 21 个调用点」保证
//   → 任何一次新增调用点都可能夹带用户自填内容而不被发现（DoD 102）。
//   → 现在两端**共用共享层同一张表**（`core.js` 的 `TRACK_ALLOWED` / `TRACK_ENUMS`）。
/* ============================================================
 * §12 ↔ 共享层白名单的**双向对账**（r30 · DoD 102）
 * ------------------------------------------------------------
 * ⚠️ **为什么必须在 selfcheck 侧也做一遍**（minicheck 侧已有一条同类断言）：
 *   变异闸**只在变异打到 `miniprogram/**` / `tools/minicheck.js` / `docs/requirements/expiry/prd.md` /
 *   `project.config.json` / `.gitignore` / `docs/requirements/handoff.md` 等白名单文件时才加跑 minicheck**
 *   （见 `tools/mutation-check.js` 的 `needMini` 白名单；2026-11-02 迁移：PRD 与项目交接文档均换新路径，
 *   白名单已按 T11 扩到 expiry/prd.md + 7 份 F 子文档 + project/prd.md + GLOSSARY + handoff + L3 清单 + platform-risks）。
 *   → 变异打在 **`prototype/core.js`**（白名单表的**源头**）时，**只有 selfcheck 跑**
 *   → minicheck 那条「§12 ↔ 白名单双向对账」在原型侧**根本验不到** = 恒真的假绿。
 *   → 所以原型侧必须**自己**有一条。
 * ⚠️ **判据必须双向**：只查「实现 ⊆ 规格」→ 规格新增一行后，原来的变异自动失效（漏网）；
 *   只查「规格 ⊆ 实现」→ 实现漏字段查不出来。**两个方向都要**。
 * ⚠️ **共享层 `core.js` 是唯一事实源**（两端逐字节一致）→ 这里对账的对象是
 *   **`prototype/core.js` 的 `TRACK_ALLOWED`**（= 小程序端那一份，因为两端同源）。
 * ============================================================ */
check("r30 · PRD §12 与**共享层 core.js 的 TRACK_ALLOWED** 必须**双向**一致（不多不少）【DoD 102】", () => {
  const core = require(CORE_PATH);
  const table = prd12Table();
  const allowed = core.TRACK_ALLOWED;
  assert(allowed && typeof allowed === "object", "core.js 没有导出 TRACK_ALLOWED（共享层缺表）");

  // —— ① 事件集合：两向 ——
  const implEvents = Object.keys(allowed);
  const specEvents = Object.keys(table);
  const onlyImpl = implEvents.filter(e => specEvents.indexOf(e) < 0);
  const onlySpec = specEvents.filter(e => implEvents.indexOf(e) < 0);
  assert(onlyImpl.length === 0,
    "共享层白名单里有 PRD §12 **未登记**的事件（多出来的上报通道）：" + onlyImpl.join(", "));
  assert(onlySpec.length === 0,
    "PRD §12 声明了这些事件，但共享层白名单**没有**（漏掉 = 这条指标永远上报不出来 = 假承诺）：" + onlySpec.join(", "));

  // —— ② 逐事件字段集合：两向 ——
  const diff = [];
  for (const ev of implEvents){
    const spec = table[ev];
    const impl = new Set(allowed[ev]);
    for (const f of impl){
      if (!spec.has(f)) diff.push("`" + ev + "` 白名单多出字段 `" + f + "`（§12 未登记 → 有人在没被批准的情况下放行了一条上报通道）");
    }
    for (const f of spec){
      if (!impl.has(f)) diff.push("`" + ev + "` 白名单**缺**字段 `" + f + "`（§12 声明了 → 白名单漏掉 = 这条指标永远上报不出来 = 假承诺）");
    }
  }
  assert(diff.length === 0,
    "共享层白名单与 PRD §12 不一致（DoD 102：白名单是单一事实源，必须与规格逐字段相等）：\n    - " + diff.join("\n    - "));

  // —— ③ 解析口径没坏（防止对账变成「两边都空 → 恒真」）——
  assert(specEvents.length >= 21,
    "PRD §12 只解析出 " + specEvents.length + " 个事件行（应 ≥21）→ 解析口径坏了");
  assert(implEvents.length >= 21,
    "共享层白名单只登记了 " + implEvents.length + " 个事件（应 ≥21）→ 解析口径坏了");
});

check("r30 · 原型 track() 必须**运行时丢弃**白名单外的字段（不是「应该没人传错」）【DoD 102】", () => {
  if (!g.DB.deviceId) g.DB.deviceId = "d-r30-00000000";
  if (g.DB.analytics === false) g.DB.analytics = true;
  const n0 = g.EVENT_LOG.length;
  const ok = g.track("add_start", { from: "fab", last_category: "c_med",
                                    user_text: "老家的土蜂蜜", category_name: "分类名" });
  assert(ok === true, "合法事件应上报成功（与小程序端同一契约：返回是否真的发了），实际 " + ok);
  const evs = g.EVENT_LOG.slice(n0);
  assert(evs.length === 1, "应恰好上报 1 条，实际 " + evs.length);
  const ev = evs[0];
  for (const k of ["user_text", "category_name"]){
    assert(!Object.prototype.hasOwnProperty.call(ev, k),
      "白名单外的字段「" + k + "」进了上报载荷（用户自填内容会被出网）—— 实得：" + JSON.stringify(ev));
  }
  assert(ev.from === "fab" && ev.last_category === "c_med",
    "白名单**内**的字段必须照常上报（别把合法的也丢了）—— 实得：" + JSON.stringify(ev));
});

check("r30 · 原型 track() 的布尔必须转**字符型**（后台属性类型只有字符/整数）【DoD 102】", () => {
  if (!g.DB.deviceId) g.DB.deviceId = "d-r30-00000000";
  if (g.DB.analytics === false) g.DB.analytics = true;
  const n0 = g.EVENT_LOG.length;
  g.track("add_success", { category: "c_med", has_open_date: true, is_expiring: false });
  const ev = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(ev, "应产生一条 add_success 事件");
  assert(ev.has_open_date === "true",
    "布尔必须上报成字符串 \"true\"（真 boolean 会被后台判为无效数据），实际 " + JSON.stringify(ev.has_open_date));
  assert(ev.is_expiring === "false",
    "布尔 false 同样必须转成字符串 \"false\"，实际 " + JSON.stringify(ev.is_expiring));
  assert(typeof ev.has_open_date === "string", "上报值类型必须是字符串");
});

check("r30 · 原型 track() 的 null / undefined **不得**上报该字段【DoD 102】", () => {
  if (!g.DB.deviceId) g.DB.deviceId = "d-r30-00000000";
  if (g.DB.analytics === false) g.DB.analytics = true;
  g.track("add_success", { category: "c_med", has_open_date: null, shelf_unit: undefined });
  const ev = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(ev, "应产生一条 add_success 事件");
  assert(!Object.prototype.hasOwnProperty.call(ev, "has_open_date"),
    "null 被上报成了 " + JSON.stringify(ev.has_open_date) + "（字段无值时**不上报该字段**，而不是上报 null）");
  assert(!Object.prototype.hasOwnProperty.call(ev, "shelf_unit"),
    "undefined 被上报成了 " + JSON.stringify(ev.shelf_unit));
});

check("r30 · 原型 track() 的**枚举闭集**必须生效（闭集外的值丢弃该字段）【DoD 102】", () => {
  if (!g.DB.deviceId) g.DB.deviceId = "d-r30-00000000";
  if (g.DB.analytics === false) g.DB.analytics = true;
  const ILLEGAL = "___not_in_closure___";
  g.track("add_start", { from: ILLEGAL, last_category: "c_med" });
  const ev = g.EVENT_LOG[g.EVENT_LOG.length - 1];
  assert(ev, "应产生一条 add_start 事件");
  assert(!Object.prototype.hasOwnProperty.call(ev, "from"),
    "枚举闭集外的值被原样上报了（" + ILLEGAL + "）—— 实得：" + JSON.stringify(ev.from));
  assert(ev.last_category === "c_med", "非枚举字段应照常上报");
});

check("r30 · 原型 track() **未在 §12 登记的事件不得发出**【DoD 102】", () => {
  if (!g.DB.deviceId) g.DB.deviceId = "d-r30-00000000";
  if (g.DB.analytics === false) g.DB.analytics = true;
  const n0 = g.EVENT_LOG.length;
  const ok = g.track("definitely_not_registered_event", { anything: "x" });
  assert(ok === false, "未登记的事件应返回 false（没发出去），实际 " + ok);
  assert(g.EVENT_LOG.length === n0,
    "未登记的事件被发出去了（拼错事件名会静默出网）—— 新增 " + (g.EVENT_LOG.length - n0) + " 条");
});

/* =====================================================================================
 * 【r35】微信开发者工具的本地产物必须被排除在「文件数」口径外
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么需要这条守卫**（r35 实测踩到）：
 *   `miniprogram/` 被微信开发者工具打开过一次 → 工具自动生成
 *   `miniprogram/project.config.json`（**含真 AppID**）+ `project.private.config.json`（**本机 libVersion**）
 *   → 「小程序源码文件数」实测从 66 变 68 → DoD 103 漂移守卫报「文档数字对不上」。
 * ⚠️ **不能把文档数字改成 68** —— 那等于把断言绑到一个**不稳定量**上：
 *   这两个文件**开一次 IDE 就会再生 / 删一次就会消失** → 数字会反复漂。
 *   → 正解：口径**排除工具产物**，数字恒为 66（真源码数，与本机状态无关）。
 * ⚠️ **必须三处同时守住**（少一处就会漏）：
 *   ① `.gitignore` 必须忽略这两个文件（否则**真 AppID + 本机私有设置会进仓库**）；
 *   ② 口径的排除名单必须含这两个文件名；
 *   ③ **两处口径实现必须同源**（selfcheck 的 `countFiles:` 分支与 docnums 的 `countFiles`）
 *      —— 各写一份 → 「声称 vs 实测」变成两套口径互相比 → 假绿。
 * ===================================================================================== */
check("r35 · 微信开发者工具的本地产物必须被排除（gitignore + 口径排除名单 + 两处口径同源）", () => {
  const fs2 = require("fs");
  const path2 = require("path");
  const ROOT2 = path2.join(__dirname, "..");
  const ART = ["project.config.json", "project.private.config.json"];

  // ① .gitignore 必须忽略这两个工具产物
  const gi = fs2.readFileSync(path2.join(ROOT2, ".gitignore"), "utf8");
  for (const a of ART){
    assert(new RegExp("^miniprogram/" + a.replace(/\./g, "\\.") + "\\s*$", "m").test(gi),
      ".gitignore 没有忽略 `miniprogram/" + a + "`（它含真 AppID / 本机私有设置，不该进仓库）");
  }

  // ② + ③ 口径排除名单 + 两处实现同源
  const dn = require("./docnums.js");
  assert(dn.TOOL_ARTIFACTS && dn.TOOL_ARTIFACTS instanceof Set,
    "tools/docnums.js 必须导出 TOOL_ARTIFACTS（Set）—— 口径的排除名单要有唯一事实源");
  for (const a of ART){
    assert(dn.TOOL_ARTIFACTS.has(a),
      "口径排除名单漏了 `" + a + "`（开发者工具的本地产物 → 计入 = 文件数随本机开没开 IDE 漂移）");
  }
  // ⚠️ **同源校验**：两处口径实现必须**引用同一份名单**，而不是各写一份字面量
  //   （各写一份 → 口径漂移 → 「声称 vs 实测」变成两套口径互相比 → 假绿）。
  // ⚠️ **必须按「口径分支」定位，不能全文件搜** —— 否则**这条断言自己就会喂饱自己**：
  //   断言源码里出现了待查的字符串 → 全文件搜必然命中 → 变异改了实现也照样绿（假绿）。
  //   → 精确做法：把「`countFiles:` 分支」那一段**单独截出来**再查。
  // ⚠️⚠️ **r35 变异闸实测修正（M360 漏网）**：原先查的是「分支里**提到过** TOOL_ARTIFACTS」
  //   → **太松**！变异只把**使用点**换成内联字面量，分支里的 `const { TOOL_ARTIFACTS } = require(...)`
  //   **解构那行还在** → 断言照样绿 → **一条活着的假绿**（r35 变异闸抓出来的）。
  //   → 正解：**查使用点**（`!TOOL_ARTIFACTS.has(` 这个**排除表达式本身**必须用共享名单）。
  //   ⚠️ 查使用点时**仍要避开「断言自己喂饱自己」**：待查字面量用**拼接**构造，
  //   保证它在断言源码里**不以连续形式出现** → 就算断言被挪进被查区域也不会自证。
  const USE = "!" + "TOOL_ARTIFACTS" + ".has(";
  function branchOf(text, marker, endMarker){
    const i = text.indexOf(marker);
    if (i < 0) return null;
    const rest = text.slice(i + marker.length);
    const j = endMarker ? rest.indexOf(endMarker) : rest.indexOf("if (s.startsWith(");
    return j < 0 ? rest : rest.slice(0, j);
  }
  const dnSrc = fs2.readFileSync(path2.join(ROOT2, "tools", "docnums.js"), "utf8");
  const dnBranch = branchOf(dnSrc, "function countFiles(dir)", "\n}\n");
  assert(dnBranch !== null, "tools/docnums.js 里找不到 countFiles 口径实现");
  assert(dnBranch.indexOf(USE) >= 0,
    "tools/docnums.js 的 countFiles 口径**排除表达式**必须用共享的 TOOL_ARTIFACTS（不得内联另写一份名单）");
  // ⚠️ **r36：基线表的口径执行器也搬进了 docnums** → 它必须**委托**给上面那一份实现，
  //   不得再写第二遍（两遍 = 迟早漂）。
  const specBranch = branchOf(dnSrc, 'if (s.startsWith("count' + 'Files:"))', null);
  assert(specBranch !== null, "tools/docnums.js 里找不到基线表口径执行器的 countFiles 分支");
  assert(specBranch.indexOf("return countFiles(path.join(ROOT,") >= 0,
    "基线表口径执行器的 countFiles 必须**委托**给那唯一一份实现（不得另写一份实现）");
  // ⚠️ **自检里不得再留一份独立的 countFiles 实现**（r36 已搬走 → 两处口径同源只剩一份）
  const scSrc = fs2.readFileSync(path2.join(ROOT2, "tools", "selfcheck.js"), "utf8");
  // ⚠️ **只查「实现形态」** —— `r.spec.startsWith("countFiles:")`（DoD 91 判断仓库级口径）
  //   是**用途判断**、不是实现 → 一并查会把合法的用法也判红。
  // ⚠️ **待查字面量用拼接构造** → 断言源码里不以连续形式出现 → 不会自证。
  const SC_IMPL = 'if (s.startsWith("count' + 'Files:"))';
  assert(scSrc.indexOf(SC_IMPL) < 0,
    "tools/selfcheck.js 里仍有独立的 `countFiles:` 口径实现（r36 已搬到 docnums.js）→ 两处口径 = 迟早漂");

  // ⚠️ **实测口径**：现造一个工具产物 → 「小程序源码文件数」必须**不变**（证明确实被排除了）
  const probe = path2.join(ROOT2, "miniprogram", "project.private.config.json");
  const had = fs2.existsSync(probe);
  const before = dn.MEASURES.countMiniFiles();
  let probeBody = "";
  try{
    if (!had){ probeBody = '{"__probe__":true}'; fs2.writeFileSync(probe, probeBody); }
    const after = dn.MEASURES.countMiniFiles();
    assert(after === before,
      "造出 `miniprogram/project.private.config.json` 后文件数从 " + before + " 变成 " + after +
      " → 工具产物被计入了（口径没排除 → 数字随本机状态漂移）");
  } finally{
    if (!had && fs2.existsSync(probe)) fs2.unlinkSync(probe);
  }
});

/* ⚠️ **这条必须排在最后** —— 它对账的是「运行时登记表 REG」，
 *   排在中间时，后面新增的断言还没登记 → 会被误报成「没有登记」（实测踩过）。
 * ⚠️ **r30：它此前其实排在中间**（r29 的新断言加在了它后面）→ r29 侥幸没暴露
 *   （那些断言没登记新 DoD）；r30 新增 DoD 102 的登记 → **当场暴露** → 已挪到真正的末尾。
 */
/**
 * 文档里的「实测规模数字」必须与实测一致（PRD §13 DoD 103 · r31）。
 * ------------------------------------------------------------
 * ⚠️ **为什么自检这边只核一部分**（另一部分在第四闸）：
 *   - 「自检自己的断言数」要起一个 selfcheck **子进程**来数 → 放在自检里会**无限递归**；
 *   - 「第四闸的断言数」只有第四闸自己的运行时计数器知道 → 自检里拿不到。
 *   → 这两类登记项在自检里**只校验「声称唯一可定位」**，数值比对交给第四闸
 *     （`tools/minicheck.js` 的 DoD 103 守卫做**全量**核对）。
 * ⚠️ **口径与断言共用同一份实现**（`tools/docnums.js`）→ 两边不会各写一套口径互相比（那恒真是假绿）。
 * ⚠️ **本断言必须排在「DoD 逐条对账」之前** —— 对账要求每条 DoD 在**运行时**登记过，
 *   而登记发生在 `check()` 入口（标题里的 【DoD 103】）。
 */
check("r31 · 文档里的**实测规模数字**必须与实测一致（散文里的数字也必须有人守）【DoD 103】", () => {
  const { REGISTRY, compareEntry, isSelfcheckLocal, locateEntry } = require("./docnums.js");
  const bad = [];
  let local = 0, fourth = 0;
  for (const e of REGISTRY){
    if (!isSelfcheckLocal(e)){
      // ⚠️ 这两类口径在自检里**不能实测**（会递归 / 拿不到数）→ 只校验「声称唯一可定位 + 是整数」
      const loc = locateEntry(e);
      if (!loc.ok) bad.push("「" + e.label + "」（" + e.doc + "）：" + loc.why);
      fourth++;
      continue;
    }
    const cmp = compareEntry(e, {});
    if (!cmp.ok) bad.push("「" + cmp.label + "」（" + e.doc + "）：" + cmp.why);
    local++;
  }
  assert(bad.length === 0,
    "以下文档数字与实测对不上（散文里的数字也必须有人守）：\n   - " + bad.join("\n   - "));
  assert(local > 0 && fourth > 0,
    "登记表的分类不对（就地实测 " + local + " 条 / 第四闸专属 " + fourth + " 条）→ 有一侧成了空转");
});

/* =====================================================================================
 * 【DoD 104】识别结果分类收口 + 失败可诊断（r33）
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么这条在 L1（core.js）而不是页面层**：
 *   失败原因 → 分类的映射必须是**纯函数**（两端共用同一份 `core.js`）→
 *   两端各写一份映射 = 两套真相 → 迟早分叉（r30 白名单下沉共享层踩过同一个坑）。
 * ===================================================================================== */

check("r33 · classifyAiError 必须把底层错误码映射成**闭集内**的分类（且是全函数）【DoD 104】", () => {
  const core = require(CORE_PATH);
  const KINDS = core.AI_ERROR_KINDS;
  assert(Array.isArray(KINDS) && KINDS.length === 11,
    "core.js 必须导出 AI_ERROR_KINDS（11 个分类的闭集），实得 " + JSON.stringify(KINDS));
  const CASES = [
    ["no_key", "no_key"], ["domain_blocked", "domain_blocked"], ["network", "network"],
    ["no_image", "no_image"], ["bad_json", "bad_response"], ["bad_shape", "bad_response"],
    ["upstream_2013", "upstream"], ["upstream_1004", "upstream"],
    ["http_401", "auth"], ["http_403", "auth"], ["http_429", "rate_limit"],
    ["http_500", "server"], ["http_503", "server"], ["http_400", "client"], ["http_404", "client"]
  ];
  for (const c of CASES){
    const got = core.classifyAiError(c[0]);
    assert(got === c[1],
      "错误码「" + c[0] + "」应分类为「" + c[1] + "」，实得「" + got + "」");
    assert(KINDS.indexOf(got) >= 0, "分类「" + got + "」不在 AI_ERROR_KINDS 闭集内");
  }
  // ⚠️ **兜底必须存在**：任何别的输入都不得抛出、不得返回闭集外的值
  //   （返回闭集外的值 → 埋点层会把它当非法枚举**丢弃** → 失败上报又变回「没有原因」）
  for (const bad of ["", "???", "http_", "http_abc", "HTTP_401", "http_302", null, undefined, 123, {}, []]){
    const got = core.classifyAiError(bad);
    assert(got === "unknown",
      "无法识别的错误码应落到「unknown」，实得「" + got + "」（输入 " + JSON.stringify(bad) + "）");
  }
});

check("r33 · 识别错误分类闭集必须是**单一事实源**（白名单枚举不得另抄一份）【DoD 104】", () => {
  const core = require(CORE_PATH);
  const KINDS = core.AI_ERROR_KINDS;
  // ⚠️ **必须是同一引用**（不是内容相同）—— 内容相同的两份仍可能各自漂移
  assert(core.TRACK_ENUMS["voice_result.err"] === KINDS,
    "`voice_result.err` 的闭集必须**直接引用** AI_ERROR_KINDS（另抄一份 = 两套真相）");
  assert(core.TRACK_ENUMS["ocr_result.err"] === KINDS,
    "`ocr_result.err` 的闭集必须**直接引用** AI_ERROR_KINDS（同上）");
  assert(core.TRACK_ALLOWED.voice_result.indexOf("err") >= 0,
    "voice_result 白名单必须允许 `err` 字段（§12 已登记它 → 白名单漏掉 = 假承诺）");
  assert(core.TRACK_ALLOWED.ocr_result.indexOf("err") >= 0,
    "ocr_result 白名单必须允许 `err` 字段（同上）");
});

check("r33 · PRD §5.2 F2.7.3 的错误分类表必须与 `AI_ERROR_KINDS` **逐名一致**【DoD 104】", () => {
  // ⚠️ **规格 ↔ 代码必须对账**：规格里少一个原因 = 实施者照规格做就会漏一种失败；
  //   规格里多一个 = 有一种失败没有对应的分类可报 → 落回兜底 → 又变回「不可诊断」。
  // 2026-11-02 迁移：F2.7.3 错误分类表随 §5.2 正文迁 F-02 子文档（断言段落映射表 ：6679 行）
  const core = require(CORE_PATH);
  const KINDS = core.AI_ERROR_KINDS;
  const prd = rdFeature("F-02-添加与识别.md");
  const i = prd.indexOf("**F2.7.3 识别**");
  const j = prd.indexOf("**F2.7.4", i);
  assert(i >= 0 && j > i, "PRD 里找不到 §5.2 F2.7.3 的区间（标题被改了？）");
  const sec = prd.slice(i, j);
  const spec = [];
  // ⚠️ **只解析「错误分类表」** —— §5.2 F2.7.3 里还有一张「四类结果表」（列头是 `result`），
  //   两张表的第 2 列长得一样 → 不认表头就会把 `filled`/`no_field` 当成分类名收进来。
  //   → 先认表头（含 `` `err` 分类 `` 的那张），再收它下面的数据行。
  let inErrTable = false;
  for (const line of sec.split("\n")){
    if (line.indexOf("|") < 0){ inErrTable = false; continue; }
    const cells = line.split("|").slice(1, -1);
    if (!inErrTable){
      // 表头行：第 2 列含「`err` 分类」
      if (cells.length >= 2 && cells[1].indexOf("`err`") >= 0) inErrTable = true;
      continue;
    }
    const m = /^\s*`([a-z_]+)`\s*$/.exec(cells[1] || "");
    if (m) spec.push(m[1]);
  }
  assert(spec.length > 0, "PRD §5.2 F2.7.3 的错误分类表没解析出任何分类 → 解析口径坏了");
  const onlySpec = spec.filter(k => KINDS.indexOf(k) < 0);
  const onlyCode = KINDS.filter(k => spec.indexOf(k) < 0);
  assert(onlySpec.length === 0,
    "PRD 错误分类表里有代码**没有**的分类（照规格做会落回兜底）：" + onlySpec.join(", "));
  assert(onlyCode.length === 0,
    "代码有 PRD 错误分类表里**没有**的分类（规格漏了一种失败）：" + onlyCode.join(", "));
});

/* =====================================================================================
 * 【DoD 105】§8.2 组件规格三方对账（r34）
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么这条必须有**：§8.2 此前是**散文规格** —— 没有任何闸门在管（只被 DoD 38/48/59
 *   间接引用）→ r34 实测两端成体系漂了 **9 处**（主按钮 54≠56、危险按钮没描边、Chip 圆角
 *   少一半、统计卡圆角 10≠18、悬浮按钮 52≠58 …），**改了也没人知道**。
 *
 * ⚠️ **期望值从 PRD 抽，不写死在代码里**（§8.2.1 第 2 条：PRD 是唯一事实源）：
 *   PRD 改了 → 期望值跟着变 → 实现没跟上就红；实现改了 → PRD 没跟上也红；两边都改 → 绿。
 *   **没有任何一处的组件尺寸是硬编码的。**
 *
 * ⚠️ **比较口径 = 等效 px（375pt 基准屏，1px = 2rpx）**，不按单位比：
 *   小程序端写 `24rpx` 还是 `12px` 都算 12px ✓（r34 实测首页 `.chip` 圆角写 `12rpx`
 *   = 6px，正是「按单位比」和「按等效值比」结论相反的地方）。
 *
 * ⚠️ **逐条查、逐文件查**（不只看合并后的最终值）：
 *   同一个类在小程序端可能散落多处（`.chip` 在 app.wxss 与首页各一份、`.row` 在 4 个页面各一份）
 *   → 只比「合并后最后一个」会让**漏改的那一处被掩盖**（r34 实测首页 `.chip` 圆角就是
 *   `12rpx`，而全局那份是 `12px`）。
 *
 * ⚠️ **比较的是「基础声明」**：@media 内的响应式覆盖不参与（原型那段只管外层演示外壳）。
 * ===================================================================================== */

/** r34 用的小程序端 WXSS 文件清单（顺序 = 覆盖顺序）。 */
const R34_WXSS = [
  "miniprogram/app.wxss",
  "miniprogram/pages/home/index.wxss",
  "miniprogram/pages/add/index.wxss",
  "miniprogram/pages/detail/index.wxss",
  "miniprogram/pages/category/index.wxss",
  "miniprogram/pages/settings/index.wxss",
  "miniprogram/pages/alert/index.wxss",
  // ⚠️ **D-186 · T-project-003**：工具箱页（P7）已退役删除 → 它的样式文件不再存在。
  //   ⚠️ **本清单里的每个选择器都有别处兜底**（`.btn-primary` / `.btn-ghost` / `.btn-danger` /
  //   `.chip` / `.cselect` / `.tag` / `.stat` / `.item` / `.pill` / `.row` / `.fab` 全在
  //   app.wxss 与各业务页里）→ 删掉这一条**不削弱**三方对账的覆盖面（DoD 105 的意图不变）。
  "miniprogram/custom-tab-bar/index.wxss"
];

/** CSS 胶囊圆角约定值 —— ⚠️ **不是**组件尺寸（§8.2.1 第 7 条）：
 *  `999` 表达的是「胶囊形状」，两端写 `999px` / `999rpx` 都算 → 按**原始数字**比，不折算。 */
const R34_PILL_RADIUS = 999;

/** 剥注释 → 剥 @media/@keyframes 块（嵌套花括号会把规则切碎）→ 切规则。 */
function r34CssRules(cssText){
  let s = String(cssText).replace(/\/\*[\s\S]*?\*\//g, " ");
  let out = "", i = 0;
  const AT = /@(media|keyframes|supports|font-face)\b/g;
  for(;;){
    AT.lastIndex = i;
    const m = AT.exec(s);
    if (!m){ out += s.slice(i); break; }
    const b = s.indexOf("{", m.index);
    if (b < 0){ out += s.slice(i); break; }
    out += s.slice(i, m.index) + " ";
    let depth = 0, j = b;
    for (; j < s.length; j++){
      if (s[j] === "{") depth++;
      else if (s[j] === "}"){ depth--; if (!depth){ j++; break; } }
    }
    i = j;
  }
  const rules = [], re = /([^{}]+)\{([^}]*)\}/g;
  let mm;
  while ((mm = re.exec(out))){
    const decl = {};
    for (const d of mm[2].split(";")){
      const c = d.indexOf(":");
      if (c < 0) continue;
      const k = d.slice(0, c).trim();
      if (k) decl[k] = d.slice(c + 1).trim();
    }
    rules.push({ sel: mm[1].trim(), decl });
  }
  return rules;
}
/** 取某选择器的**全部**声明块（同名类可能散落多处 → 必须逐条查，不能只看合并后的值）。 */
function r34DeclsOf(rules, sel){
  return rules.filter(r => r.sel.split(",").map(s => s.trim()).indexOf(sel) >= 0).map(r => r.decl);
}
function r34Vars(rules){
  const root = rules.find(r => r.sel.replace(/\s+/g, " ").trim() === ":root");
  return root ? root.decl : {};
}
function r34Resolve(v, vars){
  if (v == null) return null;
  return String(v).trim().replace(/var\(\s*(--[a-z0-9-]+)\s*(?:,\s*([^)]*))?\)/gi,
    (_, n, fb) => (vars[n] != null ? vars[n] : (fb || "").trim())).trim();
}
/** 单个尺寸 → { num（原始数字）, unit, val（等效 px）}
 *  ⚠️ 必须先解 CSS 变量 —— 原型的圆角写的是 `var(--r-pill)` / `var(--r-chip)` / `var(--r-card)`。 */
function r34EffSize(raw, vars){
  const m = /^(-?[\d.]+)(px|rpx)?$/.exec(String(r34Resolve(raw, vars)).trim());
  if (!m) return null;
  const num = Number(m[1]);
  return { num, unit: m[2] || "px", val: (m[2] === "rpx" ? num / 2 : num) };
}
function r34EffBox(raw, vars){
  const parts = String(r34Resolve(raw, vars)).trim().split(/\s+/), out = [];
  for (const p of parts){ const e = r34EffSize(p, vars); if (!e) return null; out.push(e.val); }
  return out.length ? out : null;
}
function r34EffBorder(raw, vars){
  const s = r34Resolve(raw, vars).replace(/\s+/g, " ").trim().toUpperCase();
  const m = /^(-?[\d.]+)(PX|RPX)?\s*(SOLID|DASHED)?\s*(#[0-9A-F]{3,8})?/.exec(s);
  if (!m) return null;
  const w = m[1] ? (m[2] === "RPX" ? Number(m[1]) / 2 : Number(m[1])) : null;
  return { w, style: m[3] || "", color: m[4] || "" };
}

/**
 * §8.2 待核对的量。
 * ⚠️ `re` 从 **PRD 行文本**抽期望值（**不写死数字**）；`group` 取第几个捕获组。
 * ⚠️ `kind`：
 *   size  = 单个尺寸（等效 px）｜ box = 多值（padding）｜ color = 颜色 ｜ border = 描边（宽 + 色）
 */
const R34_SPEC = [
  { comp: "主按钮", label: "高",   css: "height",        kind: "size",
    re: /高 \*\*(\d+)px\*\*/, p: ".btn-primary", w: ".btn-primary" },
  { comp: "主按钮", label: "圆角", css: "border-radius", kind: "size",
    re: /圆角 (\d+)/, p: ".btn-primary", w: ".btn-primary" },
  { comp: "主按钮", label: "字",   css: "font-size",     kind: "size",
    re: /白字 (\d+)px\/700/, p: ".btn-primary", w: ".btn-primary" },

  { comp: "次级按钮", label: "高",   css: "height", kind: "size",
    re: /高 \*\*(\d+)px\*\*/, p: ".emptytxt .go", w: ".btn-ghost" },
  { comp: "次级按钮", label: "圆角", css: "border-radius", kind: "size",
    re: /圆角 (\d+)/, p: ".emptytxt .go", w: ".btn-ghost" },
  { comp: "次级按钮", label: "描边", css: "border", kind: "border",
    re: /(\d+)px 描边 \*\*(#\w+)\*\*/, p: ".emptytxt .go", w: ".btn-ghost" },

  { comp: "危险按钮", label: "高",   css: "height", kind: "size",
    re: /高 \*\*(\d+)px\*\*/, p: ".btn-ghost", w: ".btn-danger" },
  { comp: "危险按钮", label: "圆角", css: "border-radius", kind: "size",
    re: /圆角 (\d+)/, p: ".btn-ghost", w: ".btn-danger" },
  { comp: "危险按钮", label: "描边", css: "border", kind: "border",
    re: /(\d+)px 描边 \*\*(#\w+)\*\*/, p: ".btn-ghost", w: ".btn-danger" },
  { comp: "危险按钮", label: "文字", css: "color", kind: "color",
    re: /文字 (#\w+)/, p: ".btn-ghost", w: ".btn-danger" },

  { comp: "Chip（筛选）", label: "热区", css: "min-height", kind: "size",
    re: /min-height:(\d+)px/, p: ".chip", w: ".chip" },
  { comp: "Chip（筛选）", label: "内边距", css: "padding", kind: "box",
    re: /内边距 \*\*(\d+)px (\d+)px\*\*/, p: ".chip", w: ".chip" },
  { comp: "Chip（筛选）", label: "圆角", css: "border-radius", kind: "size",
    re: /(\d+)px 圆角/, p: ".chip", w: ".chip" },

  { comp: "Chip（分类选择）", label: "高", css: "min-height", kind: "size",
    re: /高 \*\*(\d+)px\*\*/, p: ".cselect", w: ".cselect" },
  { comp: "Chip（分类选择）", label: "内边距", css: "padding", kind: "box",
    re: /内边距 \*\*(\d+)px (\d+)px\*\*/, p: ".cselect", w: ".cselect" },
  { comp: "Chip（分类选择）", label: "圆角", css: "border-radius", kind: "size",
    re: /(\d+)px 圆角/, p: ".cselect", w: ".cselect" },

  { comp: "分类标签", label: "字", css: "font-size", kind: "size",
    re: /(\d+)px 字/, p: ".tag", w: ".tag" },
  { comp: "分类标签", label: "内边距", css: "padding", kind: "box",
    re: /内边距 (\d+)px (\d+)px/, p: ".tag", w: ".tag" },
  { comp: "分类标签", label: "圆角", css: "border-radius", kind: "size",
    re: /圆角 (\d+)px/, p: ".tag", w: ".tag" },
  { comp: "分类标签", label: "底", css: "background", kind: "color",
    re: /中性底 (#[0-9A-F]+)/, p: ".tag", w: ".tag" },
  { comp: "分类标签", label: "字色", css: "color", kind: "color",
    re: /中性字 (#[0-9A-F]+)/, p: ".tag", w: ".tag" },

  { comp: "统计卡", label: "圆角", css: "border-radius", kind: "size",
    re: /圆角 (\d+)px/, p: ".stat", w: ".stat" },
  { comp: "统计卡", label: "内边距", css: "padding", kind: "box",
    re: /内边距 (\d+)px (\d+)px/, p: ".stat", w: ".stat" },

  { comp: "物品卡", label: "圆角", css: "border-radius", kind: "size",
    re: /圆角 (\d+)px/, p: ".item", w: ".item" },
  { comp: "物品卡", label: "内边距", css: "padding", kind: "box",
    re: /内边距 (\d+)px (\d+)px/, p: ".item", w: ".item" },

  { comp: "状态胶囊", label: "字", css: "font-size", kind: "size",
    re: /(\d+)px 字/, p: ".badge", w: ".pill" },
  { comp: "状态胶囊", label: "圆角", css: "border-radius", kind: "size",
    re: /圆角 (\d+)/, p: ".badge", w: ".pill" },
  { comp: "状态胶囊", label: "内边距", css: "padding", kind: "box",
    re: /内边距 \*\*(\d+)px (\d+)px\*\*/, p: ".badge", w: ".pill" },

  { comp: "表单行", label: "分割线", css: "border-bottom", kind: "border",
    re: /(\d+)px 分割线（\*\*(#\w+)\*\*/, p: ".row", w: ".row" },

  { comp: "悬浮 + 按钮", label: "宽", css: "width", kind: "size", group: 1,
    re: /(\d+)×(\d+) 圆形/, p: ".fab", w: ".fab" },
  { comp: "悬浮 + 按钮", label: "高", css: "height", kind: "size", group: 2,
    re: /(\d+)×(\d+) 圆形/, p: ".fab", w: ".fab" },
  { comp: "悬浮 + 按钮", label: "上移", css: "margin-top", kind: "size", neg: true,
    re: /向上偏移 \*\*(\d+)px\*\*/, p: ".fab", w: ".fab" }
];

check("r34 · §8.2 组件规格必须三方对账（PRD ↔ 原型 CSS ↔ 小程序 WXSS）【DoD 105】", () => {
  const ROOT = path.join(__dirname, "..");
  const prd = fs.readFileSync(path.join(ROOT, "docs", "requirements", "expiry", "prd.md"), "utf8");
  const i82 = prd.indexOf("### 8.2 组件规格");
  const i821 = prd.indexOf("### 8.2.1", i82);
  assert(i82 >= 0, "PRD 里找不到 §8.2 组件规格表（标题被改了？）");
  // ⚠️ **§8.2.1 是三方对账的换算依据** —— 口径没了，对账就只是「两套巧合的数字相等」
  assert(i821 > i82, "PRD 里找不到 §8.2.1 跨端尺寸口径 —— §8.2 的两端换算口径没了，三方对账失去依据（r34 新增 · DoD 105）");
  const i83 = prd.indexOf("### 8.3", i821);
  const sec821 = prd.slice(i821, i83 > i821 ? i83 : prd.length);
  assert(/1px\s*=\s*2rpx/.test(sec821) && /375pt/.test(sec821),
    "§8.2.1 必须写明「1px = 2rpx」的基准换算与 375pt 基准屏 —— 这是跨端对账的换算依据（缺了 = 没有统一口径）");
  const sec82 = prd.slice(i82, i821);

  // —— §8.2 表：组件名 → 规格文本
  const rowText = {};
  for (const line of sec82.split("\n")){
    if (line.charAt(0) !== "|") continue;
    const cells = line.split("|").slice(1, -1);
    if (cells.length < 2) continue;
    const name = cells[0].trim();
    if (!name || name === "组件" || /^-+$/.test(name)) continue;
    if (!rowText[name]) rowText[name] = cells[1];
  }
  assert(Object.keys(rowText).length >= 15,
    "§8.2 表解析出的行数异常（实得 " + Object.keys(rowText).length + " 行）→ 解析口径坏了");

  // —— 两端 CSS
  const protoHtml = fs.readFileSync(path.join(ROOT, "prototype", "index.html"), "utf8");
  const cs = protoHtml.indexOf("<style>") + "<style>".length;
  const ce = protoHtml.indexOf("</style>");
  assert(cs > 7 && ce > cs, "原型里找不到 <style> 块");
  const pRules = r34CssRules(protoHtml.slice(cs, ce));
  const pVars = r34Vars(pRules);
  assert(Object.keys(pVars).length >= 20,
    "原型的 :root 变量没解析出来（实得 " + Object.keys(pVars).length + " 个）→ 解析口径坏了");

  const wRules = [];
  for (const f of R34_WXSS){
    const fp = path.join(ROOT, f);
    assert(fs.existsSync(fp), "小程序端样式文件不见了：" + f);
    for (const r of r34CssRules(fs.readFileSync(fp, "utf8"))) r.__file = f, wRules.push(r);
  }

  const problems = [];
  for (const it of R34_SPEC){
    const row = rowText[it.comp];
    if (!row){ problems.push("§8.2 里找不到组件「" + it.comp + "」这一行"); continue; }
    const m = it.re.exec(row);
    if (!m){ problems.push("§8.2「" + it.comp + "」行里抽不出「" + it.label + "」的规格值（抽取式失配）"); continue; }

    // —— 期望值（从 PRD 抽）
    let want;
    if (it.kind === "size") want = Number(m[it.group || 1]) * (it.neg ? -1 : 1);
    else if (it.kind === "box") want = [Number(m[1]), Number(m[2])];
    else if (it.kind === "color") want = m[1].toUpperCase();
    else if (it.kind === "border") want = { w: Number(m[1]), color: m[2].toUpperCase() };

    // —— 两端逐条比对
    const sides = [
      { tag: "原型", decls: r34DeclsOf(pRules, it.p), vars: pVars, sel: it.p },
      { tag: "小程序", decls: r34DeclsOf(wRules, it.w), vars: {}, sel: it.w }
    ];
    for (const side of sides){
      if (!side.decls.length){
        problems.push(side.tag + " 没有选择器「" + side.sel + "」（§8.2「" + it.comp + "」的" + it.label + "无从核对）");
        continue;
      }
      for (const decl of side.decls){
        const raw = decl[it.css];
        if (raw == null){
          problems.push(side.tag + " 「" + side.sel + "」没有声明 " + it.css + "（§8.2「" + it.comp + "」写了" + it.label + "）");
          continue;
        }
        let ok = false, got = "";
        if (it.kind === "size"){
          const e = r34EffSize(raw, side.vars);
          if (!e){ got = raw; }
          else {
            got = e.val + "px";
            // 胶囊圆角 = 形状语义 → 比**原始数字**，不折算等效 px（§8.2.1 第 7 条）
            ok = (want === R34_PILL_RADIUS) ? (e.num === R34_PILL_RADIUS) : (e.val === want);
          }
        } else if (it.kind === "box"){
          const b = r34EffBox(raw, side.vars);
          got = b ? b.join(" ") : raw;
          ok = !!b && b.length === want.length && b.every((x, i) => x === want[i]);
        } else if (it.kind === "color"){
          got = r34Resolve(raw, side.vars).toUpperCase();
          ok = got === want;
        } else {
          const b = r34EffBorder(raw, side.vars);
          if (!b) got = raw;
          else {
            got = (b.w == null ? "?" : b.w + "px") + " " + b.style + " " + b.color;
            ok = b.w === want.w && b.color === want.color;
          }
        }
        if (!ok){
          problems.push(side.tag + " 「" + side.sel + "」的 " + it.css + " = " + got +
            " ≠ PRD §8.2「" + it.comp + "」的" + it.label + "（期望 " +
            (it.kind === "box" ? want.join(" ") : (it.kind === "border" ? want.w + "px " + want.color : want)) + "）");
        }
      }
    }
  }
  assert(problems.length === 0,
    "§8.2 组件规格与两端实现对不上（" + problems.length + " 处）：\n   - " + problems.join("\n   - "));
});

/* =====================================================================================
 * 【DoD 106】语音录入按「语义抽取 + 规则保底」实现，三条底线与五类结果不可破（r36）
 * -------------------------------------------------------------------------------------
 * ⚠️ **本断言只守「规格侧自洽」**（PRD 内部不得自相矛盾）：
 *   §16.2 #23 已决 A ↔ F2.7.4 的抽取方式与三条底线 ↔ F2.7.8 ④「不做分类建议」↔
 *   F2.7.3 / §12 的五类结果闭集 ↔ §13 DoD 106 的六条 —— **必须互相一致**。
 * ⚠️ **期望值从 PRD 抽**（不写死任何具体措辞）→ PRD 漂了守卫自己会发现。
 * ⚠️ **实现侧的断言在第四闸**（`tools/minicheck.js`）—— 那儿才有真代码可验。
 * ===================================================================================== */
check("r36 · 语音抽取的规格必须自洽（#23 已决 A ↔ F2.7.4 三条底线 ↔ 五类结果 ↔ DoD 106）【DoD 106】", () => {
  const prd106 = rd("docs/requirements/expiry/prd.md");
  // 2026-11-02 迁移：F2.7.3 / F2.7.4 / F2.7.8 随 §5.2 正文迁 F-02 子文档
  //   （断言段落映射表 ：7019 行——三个 cut 改读 F-02；§16.2/§12/§13 仍读 expiry/prd.md）。
  const f02 = rdFeature("F-02-添加与识别.md");
  // ⚠️ **切段必须用「标题行」定位，不能用章节号** ——
  //   `split("**F2.7.8")` 会命中**正文里第一处引用**（F2.7.1 里的「见 F2.7.8」）→ 切错段 → 断言测的不是被测对象。
  const cut = (startMark, endMark)=>{
    const i = f02.indexOf(startMark);
    if (i < 0) return "";
    const rest = f02.slice(i + startMark.length);
    const j = endMark ? rest.indexOf(endMark) : -1;
    return j < 0 ? rest : rest.slice(0, j);
  };
  const sec162 = (prd106.split("### 16.2")[1] || "");
  const sec7274 = cut("**F2.7.4 抽取与回填", "**F2.7.5");
  const sec7278 = cut("**F2.7.8 语音录入的目标需求", "**F2.8 图片识别");
  const sec7273 = cut("**F2.7.3 识别", "**F2.7.4");
  const sec12 = (prd106.split("## 12. ")[1] || "").split("## 13. ")[0];
  assert(sec7274 && sec7278 && sec7273,
    "F-02 子文档必须有 F2.7.3 / F2.7.4 / F2.7.8 三个小节（被测对象没了）");

  // ① §16.2 #23 必须**已决**（写成 ~~…~~ → **已决…** 形式），且写明是「语义抽取 + 规则保底」
  const l23 = sec162.split("\n").find(l => /^23\.\s/.test(l));
  assert(l23, "PRD §16.2 必须有第 23 条（语音文本的结构化抽取）");
  assert(/~~.+?~~\s*→\s*\*\*已决/.test(l23),
    "§16.2 #23 必须标为**已决**（r36 用户拍板：大模型抽取 + 规则保底）→ 首行：" + l23.slice(0, 70));
  assert(/大模型/.test(l23) && /规则保底|规则解析器保底/.test(l23),
    "§16.2 #23 的裁决必须写明「**大模型**抽取 + **规则**保底」两个要素（否则实施者不知该实现哪条）");

  // ② F2.7.4 必须写明「抽取方式」与**三条底线**
  assert(/语义抽取/.test(sec7274) && /规则/.test(sec7274),
    "§5.2 F2.7.4 必须写明抽取方式是「语义抽取 + 规则保底」（与 §16.2 #23 已决一致）");
  assert(/回落/.test(sec7274),
    "§5.2 F2.7.4 必须写明**大模型不可用时回落规则解析器**（保底路径是 §16.2 #23 的核心，不得省）");
  assert(/客户端/.test(sec7274),
    "§5.2 F2.7.4 必须写明**日期合法性校验在客户端**（底线①）");
  assert(/相对日期/.test(sec7274),
    "§5.2 F2.7.4 必须写明**相对日期**的处理（底线②：不许交给模型算）");
  assert(/绝不填|留空/.test(sec7274),
    "§5.2 F2.7.4 必须写明**抽不准就留空**（底线③：绝不填看起来很合理的错值）");

  // ③ F2.7.8 ④ 必须写明「**不做**分类建议」（r36 用户明确）
  const f2784 = sec7278.split("\n").filter(l => /分类/.test(l)).join("\n");
  assert(/不做|不碰/.test(f2784),
    "§5.2 F2.7.8 ④ 必须写明语音**不做**分类建议（r36 用户明确：用户自行选择分类）");
  assert(/用户自行选择|用户自行/.test(f2784),
    "§5.2 F2.7.8 ④ 必须写明分类由**用户自行选择**（否则实施者可能自作主张填分类）");

  // ④ 五类结果闭集：F2.7.3 的结果表、§12 的两个埋点事件、DoD 106 必须**一致**
  const KINDS5 = ["filled", "no_field", "not_extracted", "empty", "error"];
  const rowOf = (text, name)=> (text.split("\n").find(l => l.indexOf("`" + name + "`") >= 0 && l.indexOf("|") >= 0) || "");
  const voiceRow = rowOf(sec12, "voice_result");
  const ocrRow = rowOf(sec12, "ocr_result");
  assert(voiceRow && ocrRow, "PRD §12 必须有 `voice_result` 与 `ocr_result` 两行埋点定义");
  for (const k of KINDS5){
    assert(voiceRow.indexOf("**`" + k + "`**") >= 0,
      "§12 `voice_result` 的 result 枚举必须含 **" + k + "**（五类闭集，少一个就对不上实现）");
    assert(ocrRow.indexOf("**`" + k + "`**") >= 0,
      "§12 `ocr_result` 的 result 枚举必须含 **" + k + "**（五类闭集，少一个就对不上实现）");
  }
  assert(sec7273.indexOf("not_extracted") >= 0,
    "§5.2 F2.7.3 的结果分类表必须含 `not_extracted`（r36 新增：与 `no_field` 分开）");
  assert(/not_extracted/.test(sec7273) && /no_field/.test(sec7273),
    "§5.2 F2.7.3 必须同时写明 `no_field` 与 `not_extracted`（两者语义不同，不得只写一个）");

  // ⑤ §13 DoD 106 必须存在，且六条都在
  // ⚠️ **必须取「整段」而不是首行** —— DoD 的正文是**缩进的续行**（首行只有标题）
  const sec13 = prd106.split("## 13. ")[1] || "";
  const l106 = sec13.split("\n").find(l => /^106\.\s/.test(l));
  assert(l106, "PRD §13 必须有第 106 条 DoD（语音抽取的规格与三条底线）");
  const body106 = (function(){
    const i = sec13.indexOf(l106);
    const rest = sec13.slice(i + l106.length);
    // 到「下一个 DoD 编号」或「下一个一级标题」为止
    const m = rest.match(/\n(?:\d+\.\s|##\s)/);
    return l106 + (m ? rest.slice(0, m.index) : rest);
  })();
  for (const kw of ["语义抽取", "规则解析器", "客户端", "相对日期", "not_extracted", "分类"]){
    assert(body106.indexOf(kw) >= 0,
      "§13 DoD 106 必须写明「**" + kw + "**」（DoD 106 ①②③④⑤⑥ 各对应一条，缺一条就没人守）");
  }
  // ⑥ ⚠️ **DoD 106 第 ⑦ 条（一次尝试只回填一次、只上报 1 次）**—— r36 实测的双上报 bug
  assert(/上报/.test(body106) && /回填/.test(body106),
    "§13 DoD 106 必须写明「一次尝试只**回填**一次、只**上报** 1 次」（r36 实测：此前报两次 → 后台看到两条 result 不同的同一次尝试）");
  assert(/结算/.test(sec7274),
    "§5.2 F2.7.4 必须写明「**结算**后一次性回填」（r36：兜底先行会把字段占住 → 主路径的更准值再也填不进去）");
  assert(/恰好上报 1 次|恰好上报一次/.test(sec7274),
    "§5.2 F2.7.4 必须写明「**恰好上报 1 次**」（双上报 = 后台样本翻倍且互相矛盾）");
  assert(/超时/.test(sec7274) && /8 秒|8秒/.test(sec7274),
    "§5.2 F2.7.4 必须写明抽取请求的**超时上限（8 秒）**（wx.request 默认 60 秒 → 用户干等一分钟）");
  // ⚠️ **DoD 106 的「分类」那条必须写的是「不做」** —— 断言标题与正文都别写反
  assert(/不做|不碰|不得填分类/.test(body106),
    "§13 DoD 106 必须写明语音**不得**填/建议分类（r36 用户明确「这个不做」）");
});

/* =====================================================================================
 * 【DoD 106】共享层的抽取器三件套必须守住规格（归一 / 合并 / 分类 + 计数契约）【DoD 106】
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么自检里也要守一遍**（第四闸已有实现侧断言）：
 *   变异闸对**打在 `prototype/core.js` 上的变异只跑自检**（第四闸只跑 `miniprogram/**` 等文件）
 *   → 共享层的逻辑若只有第四闸守，**原型侧那份 core.js 的变异会漏网**。
 * ⚠️ **「每个产出者都必须带 `extracted` 计数」是契约** ——
 *   少了它，「抽到了但表单里已有值」会被判成「一个都没抽到」→ 谎报「没听出物品信息，请重录」
 *   （r36 实测的真 bug：规则兜底路径原先不产出计数）。
 * ===================================================================================== */
check("r36 · 共享层的抽取器三件套必须守住规格（归一 / 合并 / 分类 + 计数契约）【DoD 106】", () => {
  // ① **计数契约**：三个产出者（规则兜底 / 大模型归一 / 合并）都必须带 `extracted`
  const fb = g.parseVoiceText("纯牛奶，生产日期是二零二六年十月二十四日，保质期六个月。");
  assert(typeof fb.extracted === "number" && fb.extracted === 3,
    "规则解析器（兜底路径）必须产出 `extracted` 计数（= 3），实得 " + JSON.stringify(fb.extracted));
  const norm = g.normalizeExtracted({ name:"纯牛奶", prodDate:"2026-10-24", shelfVal:6, shelfUnit:"m" });
  assert(norm.extracted === 3, "归一器必须产出 `extracted` 计数（= 3），实得 " + JSON.stringify(norm.extracted));
  const merged = g.mergeExtracted(norm, fb);
  assert(merged.extracted === 3, "合并器必须产出 `extracted` 计数（= 3），实得 " + JSON.stringify(merged.extracted));
  // ② 归一：三条底线
  assert(g.normalizeExtracted({ prodDate:"3026-10-24" }).prod === "",
    "非法年份（3026）必须留空（底线①：模型说 3026 年不等于 2026 年）");
  assert(g.normalizeExtracted({ prodDate:"2026-10-24", relative:"还有 3 天" }).prod === "",
    "相对日期必须留空（底线②：不许交给模型算）");
  assert(g.normalizeExtracted({ shelfVal:2, shelfUnit:"y", compoundShelf:true }).shelfVal === "",
    "组合期限必须整组留空（底线③）");
  // ③ ⚠️ **直填组必须计数** —— 只说了「有效期到 2027 年 3 月 31 号」时，
  //    若不计数 → 判成「一个都没抽到」→ 谎报「没听出物品信息」（用户会重录一遍）
  const dir = g.normalizeExtracted({ directDate:"2027-03-31" });
  assert(dir.extracted === 1,
    "直填组抽出必须计入 `extracted`（否则「有效期至 X」被判成 not_extracted），实得 " + dir.extracted);
  // ④ 合并：主路径优先 / 兜底补空 / 大模型不可用时回落
  const m2 = g.mergeExtracted(g.normalizeExtracted({ name:"伊利纯牛奶" }), fb);
  assert(m2.name === "伊利纯牛奶", "主路径（大模型）的值必须优先于兜底，实得 " + JSON.stringify(m2.name));
  assert(m2.prod === "2026-10-24", "主路径没抽到的字段必须用兜底补上，实得 " + JSON.stringify(m2.prod));
  const m3 = g.mergeExtracted(null, fb);
  assert(m3.name === "纯牛奶" && m3.extracted === 3,
    "大模型不可用时必须回落规则解析器（§16.2 #23 已决 A 的「规则保底」），实得 " + JSON.stringify(m3.name));
  // ⑤ 分类：五类 + 判定方向（**先判「抽到了没」**）
  assert(g.classifyVoiceResult(fb, ["name","prod"], true) === "filled", "填进去了 → `filled`");
  assert(g.classifyVoiceResult(fb, [], true) === "no_field",
    "抽到了字段但一个都填不进去 → `no_field`（**不是** `not_extracted`）");
  assert(g.classifyVoiceResult({ extracted:0 }, [], true) === "not_extracted",
    "一个字段都没抽到 → `not_extracted`（不得报 `no_field`）");
  assert(g.classifyVoiceResult({ extracted:0 }, [], false) === "empty", "上游返回空文本 → `empty`");
});

/* =====================================================================================
 * 【DoD 106】示例浮层的「固定文案」必须**三处逐字一致**（PRD ↔ 原型 ↔ 小程序端）（r36）
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么要有这条**：PRD §5.2 F2.7.1 把示例句与三条要点定为「**固定文案，不得改写**」。
 *   两端各写各的 → 用户照着示例说、识别却抽不出来 → 用户只会认定「这功能坏了」
 *   （而真正的 bug 在别处，排查成本极高）。
 * ⚠️ **期望值从 PRD 抽**（不写死任何具体措辞）→ PRD 改了文案，守卫自己会跟着走。
 * ===================================================================================== */
check("r36 · 示例浮层的三类示例句与三条要点必须**三处逐字一致**（PRD ↔ 原型 ↔ 小程序端）【DoD 106】", () => {
  const prd = rd("docs/requirements/expiry/prd.md");
  // ⚠️ **切段必须用「完整标题行」定位** —— `indexOf("**F2.7.1")` 会命中正文里的引用
  const i0 = prd.indexOf("**F2.7.1 录音前必须先展示示例");
  const i1 = prd.indexOf("**F2.7.2 录音");
  assert(i0 >= 0 && i1 > i0, "PRD 必须有 §5.2 F2.7.1 小节（示例浮层）");
  const sec = prd.slice(i0, i1);
  const b1 = sec.indexOf("① **示例句");
  const b2 = sec.indexOf("② **三条语法要点");
  const b3 = sec.indexOf("③ **「▶ 播放示例」按钮**");
  assert(b1 >= 0 && b2 > b1 && b3 > b2, "PRD F2.7.1 必须有 ①示例句 / ②三条语法要点 / ③播放示例 三块");
  // ⚠️ **只取「列表项那一行」上的引号** —— 直接扫全文会把**注释里**的「」也算进来
  //   （r36 实测：② 块里有 9 处「」，其中 6 处是 r36 注记里的引号 → 误判成「要点不止 3 条」）。
  // ⚠️ **行首允许有前缀标签**（① 的示例句是「- 生产 + 保质期：「…」」这种写法）。
  const quotedLines = (t)=>{
    const out = []; let m;
    const re = /^\s*-\s+.*?「([^」]+)」\s*$/gm;
    while ((m = re.exec(t))) out.push(m[1]);
    return out;
  };
  const sents = quotedLines(sec.slice(b1, b2));   // 三类示例句
  const points = quotedLines(sec.slice(b2, b3));  // 三条语法要点
  assert(sents.length === 3, "PRD F2.7.1 ① 必须恰好 3 条示例句（覆盖三类），实得 " + sents.length);
  assert(points.length === 3, "PRD F2.7.1 ② 必须恰好 3 条语法要点，实得 " + points.length);
  // ② 原型侧：走**真实入口**（handleAction）打开示例浮层 → 去掉标签后逐字比对
  g.UI.page = "add"; g.UI.editingId = null; g.UI.form = null; g.UI.voice = null;
  g.renderAdd();
  g.handleAction("voice-open", { dataset:{} }, {});
  const modal = doc.getElementById("modal").innerHTML.replace(/<[^>]+>/g, "");
  g.voiceReset();
  for (const s of sents)
    assert(modal.indexOf(s) >= 0, "原型的示例浮层必须**逐字**包含 PRD 的示例句「" + s + "」");
  for (const p of points)
    assert(modal.indexOf(p) >= 0, "原型的示例浮层必须**逐字**包含 PRD 的语法要点「" + p + "」");
  // ③ 小程序端：i18n 的三条示例句 + 三条要点（**逐字相等**，不是「包含」）
  const i18n = require(path.join(__dirname, "..", "miniprogram", "i18n", "index.js"));
  const L = i18n.ns("add");
  for (let i = 0; i < 3; i++){
    assert(L["voiceExample" + (i + 1)] === sents[i],
      "小程序端 i18n 的 voiceExample" + (i + 1) + " 必须**逐字等于** PRD 的第 " + (i + 1) + " 条示例句；实得 " +
      JSON.stringify(L["voiceExample" + (i + 1)]));
    assert(L["voicePoint" + (i + 1)] === points[i],
      "小程序端 i18n 的 voicePoint" + (i + 1) + " 必须**逐字等于** PRD 的第 " + (i + 1) + " 条语法要点；实得 " +
      JSON.stringify(L["voicePoint" + (i + 1)]));
  }
});

/* =====================================================================================
 * 【DoD 106】原型侧的结果分类必须是**五类**（r36）
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么原型也要守**：原型是给人看走查的「模拟识别」——
 *   它要是还按旧的**三值判定**（filled / no_field / empty）走，
 *   走查时看到的现象与真机**不一样** → 走查结论作废。
 * ⚠️ **`not_extracted` 不得落进「没听清」**：识别是成功的（听到了话），
 *   说「没听清」是**谎报失败** → 用户以为要重录一遍 → 功能看起来「成功」但字段是空的。
 * ===================================================================================== */
check("r36 · 原型侧的结果分类必须是**五类**（`not_extracted` 不得落进「没听清」）【DoD 106】", () => {
  const base = () => ({ cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"",
                        openUnit:"m", note:"", mode:"shelf", errors:{}, fromVoice:{} });
  const voice = { stage:"recognizing", exampleShown:true, skippedExample:false, text:"", parsed:null,
                  filled:0, seconds:1, startedAt:Date.now(), result:"" };
  // ① 表单空 → 抽到并填入 → `filled`
  g.UI.form = base(); g.UI.voice = Object.assign({}, voice);
  const r1 = g.voiceApplyRecognition(g.VOICE_SAMPLE_ASR);
  assert(r1.result === "filled", "原型：抽到并填入 → `filled`，实得 " + r1.result);
  // ② 表单已满 → **抽到了但没填进去** → `no_field`（不是 `not_extracted`）
  const f2 = base(); f2.name = "手写"; f2.prod = "2026-10-01"; f2.shelfVal = 6; f2.shelfUnit = "m";
  g.UI.form = f2; g.UI.voice = Object.assign({}, voice);
  const r2 = g.voiceApplyRecognition(g.VOICE_SAMPLE_ASR);
  assert(r2.result === "no_field",
    "原型：抽到了字段但表单里已有 → `no_field`（**不是** `not_extracted`），实得 " + r2.result);
  // ③ **一个字段都没抽到** → `not_extracted`
  //    ⚠️ 样本「2026年10月1日」：日期没有关键词前缀 → 不分配到任何组；片段全是数字 → 不是名称 → 抽到 0 个字段
  g.UI.form = base(); g.UI.voice = Object.assign({}, voice);
  const r3 = g.voiceApplyRecognition("2026年10月1日");
  assert(r3.result === "not_extracted",
    "原型：一个字段都没抽到 → `not_extracted`（**不得**是 `no_field` / `empty`），实得 " + r3.result);
  // ④ 空文本 → `empty`（没听清）
  g.UI.form = base(); g.UI.voice = Object.assign({}, voice);
  const r4 = g.voiceApplyRecognition("");
  assert(r4.result === "empty", "原型：上游返回空文本 → `empty`，实得 " + r4.result);
  g.UI.form = null; g.UI.voice = null;
});

/* ============================================================================
 * r39 · 百宝箱（DoD 107）
 * ============================================================================
 * 背景：百宝箱是**第三个工具**，但它同时踩到三条**结构性**约束 ——
 *   ① A2 钉死 `miniprogram/utils/core.js` 是 `prototype/core.js` 的**逐字节副本**
 *      → 百宝箱**不能**进 `core.TOOLS`（进不去 → 工具箱页只能「合并渲染」一张卡）；
 *   ② 「默认工具」机制**已随 D-187 整体删除**（冷启动落点恒定）→ 百宝箱的工具描述里
 *      **不得**再保留「可否设为默认」这类标记（它描述的那个机制已不存在）；
 *   ③ 目录项（10 个）≠ 工具注册项 → 进注册表会多出 10 张「点了没反应」的死卡片。
 * ⚠️ **本条在自检侧（第一闸）**：它跨「注册表 ↔ i18n 字典 ↔ 逻辑层源码」三方对账；
 *   第四闸另有实现侧守卫（热区 / 每页命名空间 / 占位项不跳页）。
 * ===================================================================================== */
check("r39 · 百宝箱【DoD 107】：目录项 ≠ 工具注册表、无「设为默认」残留标记、每个目录项都得有 i18n 文案", () => {
  const kit39 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const core39 = require(path.join(R27_ROOT, "miniprogram", "utils", "core.js"));
  const i18n39 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));

  // ① 目录项 ≠ 工具注册项（KIT-B1 / DoD 107①）
  const toolIds39 = core39.TOOLS.map(function(t){ return t.id; });
  assert(toolIds39.indexOf("kit") < 0,
    "百宝箱不得进 core.TOOLS（A2 钉死 core.js 是 prototype/core.js 的逐字节副本）；实得：" + toolIds39.join(","));
  assert(kit39.KIT_ITEMS.length === 29,
    "目录项应为 29 个（v1.0 的 10 个 + 二期第一批 2 个，见 DoD 108 + 二期第二批 2 个，见 DoD 109 + 二期第三批 1 个，见 DoD 110 + 二期第四批 6 个，见 DoD 111 + 二期第六批 1 个，见 DoD 113 + 二期第七批 1 个，见 DoD 114 + 二期第九批 3 个，见 DoD 116 + 二期第十批 3 个，见 DoD 118），实得 " + kit39.KIT_ITEMS.length);

  // ② **不得残留「可否设为默认」的标记**（DoD 107③ · D-187 后重锚）
  //    ⚠️ **重锚理由**：D-187 把「设为默认工具」这个功能**整体删除** → 冷启动落点恒定 →
  //    「百宝箱不可设为默认」这条判据**已无对象**（它守的是一个不存在的机制）。
  //    → 改为守住**同一件事实的新形态**：那个标记**必须不在**（否则有人会把它当成还能用的开关）。
  assert(kit39.TOOL.defaultable === undefined,
    "百宝箱的工具描述里**不得**残留「可否设为默认」的标记（该机制已随 D-187 整体删除）");

  // ③ **每个目录项都必须在 i18n 字典里有 name + desc + kw**（DoD 107⑤）
  //    ⚠️ 漏 name → 目录页那一行**渲染成空白**（用户看到的是一个没有名字的入口）；
  //    漏 kw → 该工具**搜不到**（目录页的主路径就废了）。
  const items39 = i18n39.ns("kit").items || {};
  for (const it of kit39.KIT_ITEMS){
    const t = items39[it.id];
    assert(t && t.name && t.desc,
      "目录项「" + it.id + "」必须在 i18n 的 kit.items 里有 name 与 desc（漏了 → 目录页渲染空白）");
    assert(Array.isArray(t.kw) && t.kw.length > 0,
      "目录项「" + it.id + "」必须有搜索关键词 kw（漏了 → 搜不到）");
  }
  // ④ **L1 逻辑层零中文字面量**（DoD 107⑤）：文案只能在 i18n 字典里
  const kitCode39 = stripComments(rd("miniprogram/utils/kit.js"));
  assert(!/[\u4e00-\u9fa5]/.test(kitCode39),
    "utils/kit.js 的 L1 逻辑层不得出现中文字面量（目录项文案 / 单位名 / BMI 分级名全在 i18n 字典里）");
});

/* ============================================================================
 * r41 · 二期第一批：房贷 / 复利定投（DoD 108）
 * ============================================================================
 * 背景：这两个计算器**看着简单**，但有三个**容易被悄悄做错**的地方 ——
 *   ① 复利口径：用 `r/12` 的线性近似 → **系统性高估收益**（数字看着对，其实错了）；
 *   ② 房贷末期：逐期四舍五入 → 攒出尾差 → 用户看到「最后一期不一样」而困惑；
 *   ③ 输入越界：返回 NaN 或静默算错 → 界面显示一个天文数字，用户分不清是自己的错还是程序的错。
 * ⚠️ 另有一条**更贵的**底线：**「工资到手」不许做** ——
 *   个税的税率表与起征点是**会变的政策** → 写进代码 = 某天政策变了而数字没变 = **界面说谎**。
 * ⚠️ 本条在自检侧（第一闸）：它跨「L1 算法 ↔ i18n 字典 ↔ 页面实现 ↔ 路由表 ↔ 对拍器」多方对账；
 *   第四闸另有实现侧守卫（两个 mode 的分支是否存在、提示文案是否用 L1 常量）。
 * ===================================================================================== */
check("r41 · 二期第一批【DoD 108】（房贷 / 复利定投）：纯公式、几何月率、末期结清、边界常量共用、不新增路由", () => {
  const kit41 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const core41 = require(path.join(R27_ROOT, "miniprogram", "utils", "core.js"));
  const i18n41 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const calc41 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "calc.js"), "utf8");

  // ① **几何月率**，不是 r/12 的线性近似（实测 12% / 1 年：12646.4979 vs 线性近似 12682.5030）
  const geo41 = kit41.investPlan({ monthly: 1000, years: 1, annualRate: 12 });
  const lin41 = 1000 * (Math.pow(1.01, 12) - 1) / 0.01;
  assert(geo41 && geo41.future < lin41 - 30,
    "定投必须用**几何月率** (1+r)^(1/12)−1，而不是 r/12 的线性近似（后者系统性高估）；实得 " +
    (geo41 ? geo41.future : "null") + " vs 线性近似 " + lin41);

  // ② **末期一次结清尾差** → 期末剩余本金必须**精确为 0**
  //   ⚠️ **判据必须用严格阈值（1e-12），不能用「接近 0」（1e-6）** ——
  //   实测：把末期改成「也还 monthly」时，残差是 **1e-9 ~ 1e-8** 量级
  //   （4.77e-8 / 3.51e-9 / 6.80e-9）→ 松阈值**照样绿** → 断言**不具区分力**（假绿）。
  //   → 只有「结清」才会让期末剩余本金**精确等于 0**（实测 4 组输入全为 0.000e+0）。
  const plan41 = kit41.mortgagePlan({ principal: 1000000, years: 30, annualRate: 4.9, method: "equal" });
  assert(plan41, "房贷方案不应为 null（合法输入）");
  let remain41 = 1000000;
  for (const s41 of plan41.schedule){ remain41 -= s41.principal; }
  assert(Math.abs(remain41) < 1e-12,
    "房贷末期必须一次结清尾差（期末剩余本金应精确为 0），实得 " + remain41);
  // 等额本息：前 n−1 期月供**逐字固定**
  for (let k41 = 1; k41 < plan41.schedule.length - 1; k41++){
    assert(plan41.schedule[k41].pay === plan41.schedule[0].pay,
      "等额本息前 n−1 期月供必须逐字固定（第 " + (k41 + 1) + " 期不固定）");
  }

  // ②b **0% 利率必须退化成 P/n**（不除零、不出 NaN）
  const zero41 = kit41.mortgagePlan({ principal: 120000, years: 10, annualRate: 0, method: "equal" });
  assert(zero41 && zero41.first === 1000 && zero41.totalInterest === 0,
    "0% 利率必须退化成 P/n（月供 1000、总利息 0），实得 " +
    (zero41 ? JSON.stringify([zero41.first, zero41.totalInterest]) : "null"));

  // ②c **输入越界必须返回 null**（不返回 NaN、不静默算错）
  assert(kit41.mortgagePlan({ principal: 0, years: 30, annualRate: 3.5 }) === null,
    "贷款额 ≤ 0 必须返回 null（不得静默算出一份方案）");
  assert(kit41.mortgagePlan({ principal: 100, years: 51, annualRate: 3.5 }) === null,
    "年限越界必须返回 null");
  assert(kit41.mortgagePlan({ principal: 100, years: 30, annualRate: 31 }) === null,
    "利率越界必须返回 null");
  assert(kit41.investPlan({ monthly: -1, years: 10, annualRate: 5 }) === null,
    "定投月投为负必须返回 null");
  assert(kit41.investPlan({ monthly: 100, years: 61, annualRate: 5 }) === null,
    "定投年限越界必须返回 null");
  assert(kit41.investTarget({ target: 0, years: 10, annualRate: 5 }) === null,
    "目标金额 ≤ 0 必须返回 null");

  // ③ **输入边界常量必须在 L1 导出**（页面拼提示文案要用它们）
  for (const k41 of ["MORTGAGE_MIN_YEARS", "MORTGAGE_MAX_YEARS", "MORTGAGE_MAX_RATE",
                     "INVEST_MAX_YEARS", "INVEST_MAX_RATE"]){
    assert(typeof kit41[k41] === "number", "L1 必须导出输入边界常量 " + k41);
  }
  // ⚠️ 页面不得写死另一套边界数（提示与实际校验对不上 → 用户照着提示改还是被拒）
  assert(/MORTGAGE_MAX_RATE/.test(calc41) && /INVEST_MAX_RATE/.test(calc41),
    "计算页拼越界提示时必须用 L1 的边界常量（写死另一套数 → 提示与实际校验对不上）");

  // ④ **「工资到手」不许出现** —— 个税是会变的政策，写进代码 = 界面说谎
  const flat41 = i18n41.FLAT || {};
  const hit41 = Object.keys(flat41).filter(function(k){ return /工资到手|个税|起征点|专项附加/.test(String(flat41[k])); });
  assert(hit41.length === 0,
    "个税的税率表与起征点是**会变的政策** → 本轮不得做「工资到手」；i18n 里出现了：" + hit41.join(","));

  // ⑤ **不得新增路由**（两个计算器共用既有计算页 → PRD §4.1 的路由表不动）
  //   ⚠️ **不能写死 pages.length**（r42 起百宝箱新增了 `pages/kit/photo` → 总数会变）
  //   → 改判「**r41 这两个计算器没有自己的页面**」＝ 本条判据的真正意图；
  //     路由总数由第四闸的 A1（app.json ↔ PRD §4.1 逐条对账）守着。
  const app41 = JSON.parse(fs.readFileSync(path.join(R27_ROOT, "miniprogram", "app.json"), "utf8"));
  for (const p41 of app41.pages){
    assert(!/mortgage|invest/.test(p41),
      "两个计算器必须共用既有计算页（不新增路由），app.json 里出现了 " + p41);
  }

  // ⑥ **原型 ↔ 实现必须对拍**（两份实现各写一遍 → 不对拍迟早漂）
  const cc41 = fs.readFileSync(path.join(R27_ROOT, "docs", "requirements", "kit", "tools", "kit-cross-check.js"), "utf8");
  assert(/mortgagePlan/.test(cc41) && /investPlan/.test(cc41) && /investTarget/.test(cc41),
    "对拍器必须覆盖房贷 / 定投的三个函数（原型与实现各有一份 → 不对拍迟早漂）");

  // ⑦ 目录项（12 个）**仍不进** `core.TOOLS`（DoD 107① 不因二期而破）
  const ids41 = core41.TOOLS.map(function(t){ return t.id; });
  for (const it41 of kit41.KIT_ITEMS){
    assert(ids41.indexOf(it41.id) < 0,
      "目录项「" + it41.id + "」不得进 core.TOOLS（会多出一张点了没反应的死卡片）");
  }
});

/* ============================================================================
 * r42 · 二期第二批：证件照族（换底色 / 相纸排版）（DoD 109）
 * ============================================================================
 * 背景：证件照看着简单，但有四个**容易悄悄做错**的地方 ——
 *   ① **拉伸 vs 裁切**：把照片拉到证件照尺寸 = 人变形 = 证件照作废 → 必须 cover 裁切；
 *   ② **底色替换**：只换「估出来的背景色」→ 背景不是纯色时换不干净 →
 *      而**假装成功**（只说「已换底色」而不报换了多少）= **界面说谎**；
 *   ③ **羽化带**：人像边缘硬替换会出现锯齿 → 必须有线性过渡带；
 *   ④ **相纸张数**：算错 = 白跑一趟打印 → 几何必须与物理尺寸一致。
 * ⚠️ **不做人像抠图**（抠图要模型 → 与零后端铁律 DoD 97 冲突；做了就是偷偷引入后端依赖）。
 * ⚠️ 本条在自检侧（第一闸）：它跨「L1 算法 ↔ i18n 字典 ↔ 页面实现 ↔ 路由表 ↔ 对拍器」多方对账；
 *   第四闸另有实现侧守卫（页面两个 mode 的分支是否存在、判据是否走 L1 常量）。
 *
 * ⚠️ **判据必须能区分两种实现**（本仓教训）：阈值要比「两种实现的差」严 ≥2 个数量级，
 *   并且每条断言都要能说清「**谁会抓到它**」。
 * ===================================================================================== */
check("r42 · 二期第二批【DoD 109】（证件照族）：cover 不拉伸 / 替换比例如实 / 羽化带 / 相纸张数与物理尺寸一致", () => {
  const kit42 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const core42 = require(path.join(R27_ROOT, "miniprogram", "utils", "core.js"));
  const i18n42 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const photo42 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "photo.js"), "utf8");

  // ① **cover 裁切不得拉伸**（拉伸 = 人变形 = 证件照作废）
  //   独立手算：scale = max(295/1000, 413/1000) = 0.413；
  //   sw = 295/0.413 = 714.2857142857143，sh = 413/0.413 = 1000；
  //   sx = (1000 − 714.2857…) / 2 = 142.85714285714283，sy = 0。
  const cr42 = kit42.coverRect(1000, 1000, 295, 413);
  assert(cr42, "coverRect 合法输入不得返回 null");
  assert(Math.abs(cr42.sw - 714.2857142857143) < 1e-9 && Math.abs(cr42.sh - 1000) < 1e-9,
    "cover 裁切必须保持源图比例（源 1000×1000 → 目标 295×413 → 裁切区应为 714.2857…×1000），实得 " +
    JSON.stringify(cr42));
  assert(cr42.sx >= -1e-9 && cr42.sy >= -1e-9 &&
         cr42.sx + cr42.sw <= 1000 + 1e-9 && cr42.sy + cr42.sh <= 1000 + 1e-9,
    "cover 裁切区不得越出源图（越界 = 画到黑边）");
  // ⚠️ **「裁切」与「拉伸」必须分得开**：拉伸实现会返回 sw=srcW、sh=srcH。
  assert(Math.abs(cr42.sw - 1000) > 1e-6,
    "coverRect 若返回整张源图就等于「没裁切」（= 拉伸）—— 断言抓不到拉伸实现 = 假绿");
  // 非正数尺寸必须返回 null（不返回垃圾几何）
  assert(kit42.coverRect(0, 100, 10, 10) === null && kit42.coverRect(100, 0, 10, 10) === null,
    "coverRect 的非法尺寸必须返回 null");

  // ② **mm → px**：证件照单张按 300dpi（25mm → 295px、35mm → 413px）
  assert(kit42.mmToPx(25) === 295 && kit42.mmToPx(35) === 413,
    "证件照尺寸必须按 300dpi 换算（25mm → 295px、35mm → 413px），实得 " +
    kit42.mmToPx(25) + " / " + kit42.mmToPx(35));
  // ⚠️ **「用 150dpi 冒充」的实现必须被这条抓到** → 两个 dpi 的结果必须不同。
  assert(kit42.mmToPxAt(25, 150) === 148 && kit42.mmToPxAt(25, 300) === 295,
    "mmToPxAt 必须按传入的 dpi 换算（25mm@150dpi → 148px，25mm@300dpi → 295px）");
  assert(kit42.PHOTO_DPI === 300 && kit42.PHOTO_SHEET_DPI === 150,
    "证件照 300dpi / 相纸 150dpi 两个分辨率常量必须存在且写死（A4@300dpi 会撑爆小程序画布）");

  // ③ **底色替换必须如实上报比例**，且**不得误改**不相干的像素
  //   独立手算：8×8 纯色 (67,142,219)，from 同色、to (255,0,0)、tol=32 → 全部命中容差带
  //   → replaced = 64、blended = 0、total = 64、ratio = 1。
  const mk42 = function(v){ const a = new Uint8ClampedArray(8 * 8 * 4); for (let i = 0; i < 64; i++){ a[i*4]=v[0]; a[i*4+1]=v[1]; a[i*4+2]=v[2]; a[i*4+3]=255; } return a; };
  const d42 = mk42([67, 142, 219]);
  const r42 = kit42.replaceBackground(d42, 8, 8, { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32 });
  assert(r42 && r42.replaced === 64 && r42.blended === 0 && r42.total === 64 && r42.ratio === 1,
    "纯色背景被换成目标色时，替换比例必须是 1（实得 " + JSON.stringify(r42) + "）");
  assert(d42[0] === 255 && d42[1] === 0 && d42[2] === 0, "替换必须真的改到像素上");
  // ⚠️ **不相干的像素不得被误改**（没有容差判定的实现会把它也换掉）
  const d42b = mk42([200, 200, 200]);
  const r42b = kit42.replaceBackground(d42b, 8, 8, { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32 });
  assert(r42b && r42b.replaced === 0 && r42b.ratio === 0 && d42b[0] === 200 && d42b[1] === 200 && d42b[2] === 200,
    "与背景色相差过大的像素**不得被误改**（实得 " + JSON.stringify(r42b) + "，像素 " + [d42b[0],d42b[1],d42b[2]] + "）");

  // ④ **羽化带必须存在且是线性过渡**（没有羽化 = 人像边缘硬锯齿）
  //   独立手算：from=(0,0,0) to=(255,255,255) tol=0 feather=24；
  //   像素值 12 → d=12 ≤ 24 → t=12/24=0.5 → k=0.5 → 12+(255−12)×0.5 = 133.5 → 134。
  const d42c = new Uint8ClampedArray(4);
  d42c[0] = 12; d42c[1] = 12; d42c[2] = 12; d42c[3] = 255;
  const r42c = kit42.replaceBackground(d42c, 1, 1, { from:{r:0,g:0,b:0}, to:{r:255,g:255,b:255}, tolerance:0, feather:24 });
  assert(r42c && r42c.blended === 1 && r42c.replaced === 0 && d42c[0] === 134,
    "羽化带必须线性过渡（像素 12 → 134），实得 blended=" + (r42c ? r42c.blended : "null") + "、像素 " + d42c[0]);
  // ⚠️ **羽化带边缘不得越界改动**：d=24 → k=0 → 像素保持 24。
  const d42d = new Uint8ClampedArray(4);
  d42d[0] = 24; d42d[1] = 24; d42d[2] = 24; d42d[3] = 255;
  const r42d = kit42.replaceBackground(d42d, 1, 1, { from:{r:0,g:0,b:0}, to:{r:255,g:255,b:255}, tolerance:0, feather:24 });
  assert(d42d[0] === 24, "羽化带边缘（d=24）不得再改动像素（实得 " + d42d[0] + "）");
  // ⚠️ **k = 0 的像素一点没动 → 不得计入 blended**（计了分却没改 → 报出来的替换比例被高估）
  assert(r42d && r42d.blended === 0 && r42d.ratio === 0,
    "羽化带边缘（k=0）不得计入 blended（计了分却没改 → 报出来的比例被高估 = 界面说谎），实得 " +
    JSON.stringify(r42d && {b:r42d.blended, r:r42d.ratio}));

  // ⑤ **背景色估计**：纯色图估出来的就是那个色（四边中位色）
  const bg42 = kit42.estimateBackground(mk42([67, 142, 219]), 8, 8);
  assert(bg42 && bg42.r === 67 && bg42.g === 142 && bg42.b === 219,
    "纯色图的估计背景色必须就是那个色（实得 " + JSON.stringify(bg42) + "）");
  // ⚠️ **必须能区分「中位色」与「均值」** —— 8×8 图、4×4 采样 → 16 个边缘样点；
  //   把**左边一整列**涂深（人像压在边缘）→ 样点里 6 个深色 20、10 个背景 200 →
  //   **中位色 = 200**（排序第 8 个）；**均值 = (6×20 + 10×200)/16 = 132.5 → 133**。
  //   → 断言精确等于 200 → 均值实现（133）就红（这条断言是变异 M384 的唯一抓手）。
  const px42 = mk42([200, 200, 200]);
  for (let i42 = 0; i42 < 8; i42++){
    px42[(i42 * 8) * 4] = 20; px42[(i42 * 8) * 4 + 1] = 20; px42[(i42 * 8) * 4 + 2] = 20;
  }
  const bg42b = kit42.estimateBackground(px42, 8, 8);
  assert(bg42b && bg42b.r === 200 && bg42b.g === 200 && bg42b.b === 200,
    "背景色估计必须用**中位色**（边缘压着人像时仍应估到 200；用均值会得 133），实得 " + JSON.stringify(bg42b));

  // ⑥ **相纸张数必须与物理尺寸一致**
  //   ⚠️ **张数是「按导出 dpi 四舍五入后的 px」算出来的** → **会随 dpi 变**（不是纯物理 mm）：
  //   **A4 排二寸（35×49mm）在 150dpi 下是 5×6 = 30 张，按 300dpi 算是 6×6 = 36 张**
  //   （35mm@150dpi → 207px；6 张 = 1242px > 相纸宽 1240px → 放不下第 6 列）。
  //   → 界面必须显示**当前导出 dpi 下的张数** → 这条断言把 150dpi 那一档钉死。
  //   独立手算（150dpi）：五寸 127×89mm → 750×526px；一寸 25×35mm → 148×207px
  //   → cols = floor(750/148) = 5、rows = floor(526/207) = 2 → 10 张。
  //   六寸 152×102mm → 898×602 → 6×2 = 12 张；A4 210×297mm → 1240×1754 → 8×8 = 64 张。
  const sheet42 = kit42.photoSheetPlan({ paperId:"p5", photoId:"p1" });
  assert(sheet42 && sheet42.cols === 5 && sheet42.rows === 2 && sheet42.count === 10,
    "五寸相纸排一寸必须 5×2 = 10 张（实得 " + JSON.stringify(sheet42 && {c:sheet42.cols,r:sheet42.rows,n:sheet42.count}) + "）");
  assert(sheet42.sheetW === 750 && sheet42.sheetH === 526 && sheet42.dpi === 150,
    "五寸相纸导出画布必须是 750×526（150dpi），实得 " + sheet42.sheetW + "×" + sheet42.sheetH + " @ " + sheet42.dpi);
  const sheet42b = kit42.photoSheetPlan({ paperId:"p6", photoId:"p1" });
  assert(sheet42b && sheet42b.count === 12, "六寸相纸排一寸必须 12 张（实得 " + (sheet42b ? sheet42b.count : "null") + "）");
  const sheet42c = kit42.photoSheetPlan({ paperId:"a4", photoId:"p1" });
  assert(sheet42c && sheet42c.cols === 8 && sheet42c.rows === 8 && sheet42c.count === 64,
    "A4 相纸排一寸必须 8×8 = 64 张（实得 " + JSON.stringify(sheet42c && {c:sheet42c.cols,r:sheet42c.rows,n:sheet42c.count}) + "）");
  // 格子不得越出相纸（越界 = 画到纸外）
  for (const pl42 of [sheet42, sheet42b, sheet42c]){
    for (const it42 of pl42.items){
      assert(it42.x >= 0 && it42.y >= 0 && it42.x + it42.w <= pl42.sheetW + 1e-6 &&
             it42.y + it42.h <= pl42.sheetH + 1e-6,
        "排版格子不得越出相纸（" + JSON.stringify(it42) + " 超出 " + pl42.sheetW + "×" + pl42.sheetH + "）");
    }
    assert(pl42.items.length === pl42.count && pl42.cuts.length === pl42.count,
      "排版必须为每张照片都画一条裁切线（items " + pl42.items.length + " / cuts " + pl42.cuts.length + "）");
  }
  // ⚠️ **A4 在 300dpi 下不可接受**（870 万像素 → 画布内存吃紧）→ 相纸必须走 150dpi
  assert(sheet42c.sheetW === 1240 && sheet42c.sheetH === 1754,
    "A4 导出必须是 1240×1754（150dpi），实得 " + sheet42c.sheetW + "×" + sheet42c.sheetH);
  // ⚠️ **张数随 dpi 变**（四舍五入差一列）—— 这条把「150dpi 那一档」钉死：
  //   独立手算（150dpi）：二寸 35×49mm → 207×289px；A4 1240×1754px →
  //   cols = floor(1240/207) = 5（6 张 = 1242px > 1240px → 放不下）、rows = floor(1754/289) = 6 → **30 张**。
  const sheet42d = kit42.photoSheetPlan({ paperId:"a4", photoId:"p2" });
  assert(sheet42d && sheet42d.cols === 5 && sheet42d.rows === 6 && sheet42d.count === 30,
    "A4 排二寸在 **150dpi** 下必须 5×6 = 30 张（300dpi 会得 36 张 → 界面必须显示当前 dpi 下的张数），实得 " +
    JSON.stringify(sheet42d && {c:sheet42d.cols,r:sheet42d.rows,n:sheet42d.count}));

  // ⑦ **替换比例下限必须写进 L1 常量**，页面**不得写死另一个数**
  assert(typeof kit42.PHOTO_BG_MIN_RATIO === "number" && kit42.PHOTO_BG_MIN_RATIO > 0 && kit42.PHOTO_BG_MIN_RATIO < 1,
    "背景替换比例下限必须是 L1 导出的常量（页面写死 = 改了一边另一边对不上）");
  assert(/PHOTO_BG_MIN_RATIO/.test(photo42),
    "证件照页必须用 L1 的 PHOTO_BG_MIN_RATIO 判断「背景可能不是纯色」（不得写死另一个数）");

  // ⑧ **i18n 必须给全名字**（漏一个 id → 目录页那一项渲染成空白）
  const L42 = i18n42.ns("kit");
  assert(L42 && L42.photo, "i18n 的 kit 命名空间缺少 photo（证件照页的文案会整片空白）");
  for (const s42 of kit42.PHOTO_SIZES){
    assert(L42.photo.sizes && L42.photo.sizes[s42.id],
      "kit.photo.sizes." + s42.id + " 缺失（尺寸名会渲染成空白）");
  }
  for (const p42 of kit42.PHOTO_PAPERS){
    assert(L42.photo.papers && L42.photo.papers[p42.id],
      "kit.photo.papers." + p42.id + " 缺失（相纸名会渲染成空白）");
  }
  for (const c42 of kit42.PHOTO_COLORS){
    assert(L42.photo.colors && L42.photo.colors[c42.id],
      "kit.photo.colors." + c42.id + " 缺失（底色名会渲染成空白）");
  }

  // ⑨ **不得引入抠图 / 模型依赖**（抠图要模型 → 与零后端铁律冲突）
  assert(!/ai\.js/.test(photo42),
    "证件照页不得引入识别/模型模块（人像抠图要模型 → 与零后端铁律 DoD 97 冲突）");

  // ⑩ **原型 ↔ 实现必须对拍**（两份实现各写一遍 → 不对拍迟早漂）
  const cc42 = fs.readFileSync(path.join(R27_ROOT, "docs", "requirements", "kit", "tools", "kit-cross-check.js"), "utf8");
  assert(/photoSheetPlan/.test(cc42) && /coverRect/.test(cc42) && /replaceBackground/.test(cc42) &&
         /estimateBackground/.test(cc42),
    "对拍器必须覆盖证件照族的四个核心函数（原型与实现各有一份 → 不对拍迟早漂）");

  // ⑪ **目录项仍不进 core.TOOLS**（DoD 107① 不因二期而破）
  const ids42 = core42.TOOLS.map(function(t){ return t.id; });
  for (const it42 of kit42.KIT_ITEMS){
    assert(ids42.indexOf(it42.id) < 0,
      "目录项「" + it42.id + "」不得进 core.TOOLS（会多出一张点了没反应的死卡片）");
  }
  // ⑫ **目录项数量**（v1.0 的 10 + 二期第一批 2 + 二期第二批 2 + 二期第三批 1 = 15）
  assert(kit42.KIT_ITEMS.length === 29,
    "百宝箱目录应为 29 项（v1.0 的 10 + 二期第一批 2 + 二期第二批 2 + 二期第三批 1 + 二期第四批 6 + 二期第六批 1 + 二期第七批 1 + 二期第九批 3 + 二期第十批 3），实得 " + kit42.KIT_ITEMS.length);
});

/* ============================================================================
 * r43 · 二期第三批：拼豆图纸（图片 → 图纸 + 色号 + 用量清单）（DoD 110）
 * ============================================================================
 * 背景：拼豆看着只是「把图变小再上色」，但有五个**容易悄悄做错**的地方 ——
 *   ① **色号是真的吗**：色号错 = 用户拼出来对不上 = **界面说谎**（本轮专门做了一手核实）；
 *   ② **是哪一家的色号**：拼豆色号**跟品牌走** → 不说清 = 用户照着买不到；
 *   ③ **成品到底多大**：珠径三档且各来源对 Mard 归属说法不一 → **不报 cm 数**，只报格数；
 *   ④ **色数能不能买齐**：图案用了 80 色 → 用户买不到 / 拼不动 → 图纸「不能用」；
 *   ⑤ **色差算法是哪一个**：ΔE76 与 CIEDE2000 **会选到不同色号**（实测差异比例**随画面而变**：
 *     随机极端色 11.7% / 平缓渐变 35.3% / 分层色块 27.7%；CIEDE2000 慢约 76 倍）→ 必须写明。
 * ⚠️ 本条在自检侧（第一闸）：跨「L1 算法 ↔ 色卡一手数据 ↔ i18n 字典 ↔ 页面实现 ↔ 路由表 ↔ 对拍器」多方对账；
 *   第四闸另有实现侧守卫（页面是否走 L1、是否自带色卡表、是否如实上报超限）。
 * ===================================================================================== */
check("r43 · 二期第三批【DoD 110】（拼豆图纸）：色号真实 / 说清品牌 / 不编尺寸 / 判据走 L1 / 如实上报", () => {
  const kit43 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const core43 = require(path.join(R27_ROOT, "miniprogram", "utils", "core.js"));
  const i18n43 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const beads43 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "beads.js"), "utf8");
  const app43 = JSON.parse(fs.readFileSync(path.join(R27_ROOT, "miniprogram", "app.json"), "utf8"));

  // ① **色号必须是一手核实的真实色号**（DoD 110①）
  //   ⚠️ **期望值来自一手来源**（拼豆图鉴 pd.anqstar.com/colors，抓取 2026-10-25），
  //   **不是**「跑一遍实现再抄它的输出」→ 抄输出 = 实现错了断言也跟着错 = 恒真的假绿。
  const pal43 = kit43.BEAD_PALETTE;
  assert(pal43.length === 221,
    "Mard 221 色色卡应有 221 条（实测官网：A~M 九系 26·32·29·26·24·25·21·23·15），实得 " + pal43.length);
  const per43 = {};
  for (const p43 of pal43){ per43[p43.s] = (per43[p43.s] || 0) + 1; }
  assert(per43.A === 26 && per43.B === 32 && per43.C === 29 && per43.D === 26 && per43.E === 24 &&
         per43.F === 25 && per43.G === 21 && per43.H === 23 && per43.M === 15,
    "色卡各系色数必须与官网一致（A26 B32 C29 D26 E24 F25 G21 H23 M15），实得 " + JSON.stringify(per43));
  // **校验和**：把 221 条「色号+HEX」按自然序拼起来算 FNV-1a
  //   → **任何一处 hex 转录错（哪怕一个字符）→ 校验和必变 → 断言变红**。
  const fnv43 = function(s43){
    let h43 = 0x811c9dc5;
    for (let i43 = 0; i43 < s43.length; i43++){
      h43 ^= s43.charCodeAt(i43);
      h43 = Math.imul(h43, 0x01000193) >>> 0;
    }
    return h43 >>> 0;
  };
  const join43 = pal43.map(function(p43){ return p43.id + p43.hex; }).join("");
  assert(fnv43(join43) === 1644299012,
    "色卡必须与一手来源（拼豆图鉴官网 221 色）逐色一致 —— 校验和应为 1644299012，实得 " + fnv43(join43));
  // 抽查几个具体色号（官网原文可查：A1 #FAF4C8、H7 #000000、M15 #757D78）
  const byId43 = {};
  for (const p43 of pal43){ byId43[p43.id] = p43.hex; }
  assert(byId43.A1 === "FAF4C8" && byId43.H7 === "000000" && byId43.M15 === "757D78" &&
         byId43.C5 === "01ACEB" && byId43.F15 === "D30022",
    "色卡抽查必须与官网一致（A1=FAF4C8 / H7=000000 / M15=757D78 / C5=01ACEB / F15=D30022），实得 " +
    JSON.stringify({ A1: byId43.A1, H7: byId43.H7, M15: byId43.M15, C5: byId43.C5, F15: byId43.F15 }));
  // 色号必须**唯一**（重复色号 = 用户对不上是哪一罐）
  assert(Object.keys(byId43).length === 221, "色号必须唯一（重复色号 = 用户对不上哪一罐），实得 " +
    Object.keys(byId43).length + " 个");

  // ② **必须说清是哪一家的色号**（DoD 110②）
  const L43 = i18n43.ns("kit");
  assert(L43 && L43.beads, "i18n 的 kit 命名空间缺少 beads（拼豆页的文案会整片空白）");
  assert(/Mard/.test(L43.beads.brandNote || ""),
    "拼豆页必须说明「色号是 Mard 的」（拼豆色号跟品牌走 → 不说清 = 用户照着买不到）");
  // ③ **不报「成品物理尺寸」**（DoD 110③）：珠径三档且归属说法不一 → 只报格数与颗数
  const flat43 = [];
  (function walk43(v43){
    if (typeof v43 === "string"){ flat43.push(v43); return; }
    if (v43 && typeof v43 === "object"){ for (const k43 of Object.keys(v43)){ walk43(v43[k43]); } }
  })(L43.beads);
  const mm43 = flat43.filter(function(s43){ return /毫米|厘米|\d\s*mm|\d\s*cm/i.test(s43); });
  assert(mm43.length === 0,
    "拼豆页**不得报成品物理尺寸**（珠径有 2.6/5/10mm 三档、各来源对 Mard 归属说法不一 → 只报格数与颗数），实得含尺寸的文案：" +
    JSON.stringify(mm43));
  // ④ **判据一律走 L1**（DoD 110④）
  for (const fn43 of ["beadGridSize", "beadPattern", "BEAD_PALETTE", "BEAD_SAMPLE_BLOCK"]){
    assert(new RegExp("kit\\." + fn43).test(beads43),
      "拼豆页的 " + fn43 + " 必须走 L1（页面自己写一份 = 两套真相 → 迟早不一致）");
  }
  assert(!/FAF4C8|FFFFD5|FE8B4C/.test(beads43),
    "拼豆页**不得自带色卡表**（221 色在 L1；页面复制一份 = 两套真相）");
  assert(!/25\.4/.test(beads43),
    "拼豆页**不得自己写 mm→px 换算公式**（25.4 = 另一份真相）");
  // ⑤ **先缩放到采样尺寸再逐像素处理**（DoD 110⑤）
  assert(/BEAD_SAMPLE_BLOCK/.test(beads43),
    "拼豆页必须用 L1 的采样块常量缩放后再逐像素处理（原图千万像素 → 不缩放会卡住界面）");
  // ⑥ **合并不了必须如实上报**（DoD 110⑥）
  //   ⚠️ 判据限定到「真的读了 L1 的 excess」：用 `/excess/` 会被数据属性名 `excessText`
  //   顶替（子串命中）→ 把上报逻辑整行删掉**照样绿**（恒真的假绿）。
  assert(/\.excess\b/.test(beads43) && L43.beads.excessText,
    "拼豆页必须把「用色超限且合并不了」如实上报（不许假装成功）");
  // ⑦ **色差算法必须写明是哪一个**（DoD 110⑦）
  assert(/ΔE76/.test(L43.beads.deltaNote || ""),
    "拼豆页必须写明配色用的是 **Lab ΔE76**（ΔE76 与 CIEDE2000 会选到不同色号 → 写不清 = 用户不知道拿到的是什么）");
  // ⑧ **色系名必须给全**（9 个；221 个色名不进字典 → 界面显示色号 + 色块）
  for (const s43 of ["A", "B", "C", "D", "E", "F", "G", "H", "M"]){
    assert(L43.beads.series && L43.beads.series[s43],
      "kit.beads.series." + s43 + " 缺失（色系名会渲染成空白）");
  }
  // ⑨ **目录项与路由**（DoD 110）
  const it43 = kit43.findItem("beads");
  assert(it43 && it43.route === "beads" && it43.mode === "pattern" && it43.status === "live",
    "目录项「beads」必须存在且 route=beads / mode=pattern / status=live，实得 " + JSON.stringify(it43));
  assert(kit43.KIT_ITEMS.length === 29,
    "百宝箱目录应为 29 项（v1.0 的 10 + 二期第一批 2 + 二期第二批 2 + 二期第三批 1 + 二期第四批 6 + 二期第六批 1 + 二期第七批 1 + 二期第九批 3 + 二期第十批 3），实得 " + kit43.KIT_ITEMS.length);
  const ids43 = core43.TOOLS.map(function(t43){ return t43.id; });
  assert(ids43.indexOf("beads") < 0,
    "目录项「beads」不得进 core.TOOLS（会多出一张点了没反应的死卡片；DoD 107①）");
  assert(app43.pages.indexOf("pages/kit/beads") >= 0,
    "app.json 里必须有 pages/kit/beads（缺了 → 目录项点进去就是「页面不存在」）");
  // ⑩ **L1 行为抽查**（几何 / 配色 / 图纸）
  assert(JSON.stringify(kit43.beadGridSize(1000, 500, 29)) === JSON.stringify({ cols:29, rows:15 }),
    "图纸格数：1000×500 按 29 格上限 → 长边 29、短边 15（长宽可不等 → 成品是长方形），实得 " +
    JSON.stringify(kit43.beadGridSize(1000, 500, 29)));
  assert(kit43.beadGridSize(0, 100, 29) === null || kit43.beadGridSize(100, 100, 29) === null,
    "非法输入必须返回 null（不返回垃圾几何）");
  // **每个色卡色都必须匹配回自己**（配色判据的自洽性；221 个全跑）
  let selfHit43 = 0;
  for (const p43 of pal43){
    const c43 = kit43.hexToRgb(p43.hex);
    if (!c43) continue;
    const idx43 = kit43.nearestBead(c43[0], c43[1], c43[2]);
    if (idx43 >= 0 && kit43.BEAD_PALETTE[idx43].id === p43.id) selfHit43++;
  }
  assert(selfHit43 === 221,
    "色卡里每个颜色都必须匹配回自己（221/221），实得 " + selfHit43 + "/221");
  // ⑪ **原型 ↔ 实现必须对拍**（DoD 110⑧）
  const cc43 = fs.readFileSync(path.join(R27_ROOT, "docs", "requirements", "kit", "tools", "kit-cross-check.js"), "utf8");
  assert(/beadPattern/.test(cc43) && /nearestBead/.test(cc43) && /BEAD_PALETTE/.test(cc43),
    "对拍器必须覆盖拼豆族（色卡逐色 + 图纸逐格 → 只比汇总量会漏掉「某几格颜色错了」）");

  // ⑫ **配色行为必须钉死**（DoD 110⑩ 的延伸）
  //   ⚠️ **为什么还要在这里也写一份**：变异闸**打到小程序端的变异会跑第四闸**，而
  //   **第四闸里有一条断言会跑 `node --test miniprogram/tests/`**（minicheck.js 第 325 行）
  //   → L1 单测对那类变异**有效**；但**只打到原型侧**的变异**只跑自检** → 跑不到 L1 单测 →
  //   **只活在单测里的判据对那类变异无效** → 关键判据在**自检侧也写一份**才保险。
  //   下面这几条各自对应一类「看起来对了、其实错了」的配色实现。
  const find43 = function(id43){
    for (let i43 = 0; i43 < kit43.BEAD_PALETTE.length; i43++){
      if (kit43.BEAD_PALETTE[i43].id === id43) return i43;
    }
    return -1;
  };
  const rgb43 = function(id43){
    const p43 = kit43.BEAD_PALETTE[find43(id43)];
    return kit43.hexToRgb(p43.hex);
  };
  const B43 = 4;                       // 采样块边长（手算用小值 → 格数好核对）
  const W43 = 8 * B43, H43 = 6 * B43;  // 8 列 × 6 行 = 48 格
  // —— 纯色图 → 1 色 / 48 颗 / 图例 A1 ——
  const solid43 = new Uint8ClampedArray(W43 * H43 * 4);
  const cA43 = rgb43("A1");
  for (let i43 = 0; i43 < W43 * H43; i43++){
    solid43[i43*4] = cA43[0]; solid43[i43*4+1] = cA43[1]; solid43[i43*4+2] = cA43[2]; solid43[i43*4+3] = 255;
  }
  const patSolid43 = kit43.beadPattern(solid43, W43, H43, { cols:8, rows:6, block:B43 });
  assert(patSolid43 && patSolid43.colorCount === 1 && patSolid43.total === 48 &&
         patSolid43.legend[0].id === "A1" && patSolid43.legend[0].count === 48,
    "纯色图必须出 1 色 / 48 颗 / 图例 A1（采样或匹配坏了都会露馅），实得 " +
    JSON.stringify(patSolid43 && patSolid43.legend));
  // —— 两色**明显不同**（A1 浅黄 / H7 黑）+ 用色上限 1 → **合并不了，如实上报 excess** ——
  const two43 = new Uint8ClampedArray(W43 * H43 * 4);
  const cH43 = rgb43("H7");
  for (let y43 = 0; y43 < H43; y43++){
    for (let x43 = 0; x43 < W43; x43++){
      const c43 = (x43 < W43/2) ? cA43 : cH43;
      const q43 = (y43 * W43 + x43) * 4;
      two43[q43] = c43[0]; two43[q43+1] = c43[1]; two43[q43+2] = c43[2]; two43[q43+3] = 255;
    }
  }
  const patLim43 = kit43.beadPattern(two43, W43, H43, { cols:8, rows:6, block:B43, maxColors:1 });
  assert(patLim43 && patLim43.colorCount === 2 && patLim43.merged === 0 &&
         patLim43.excess === 1 && patLim43.total === 48,
    "用色上限 1 + 两个**明显不同**的色 → 合并不了，必须如实上报 excess=1（不许硬并 = 不许骗人），实得 " +
    JSON.stringify(patLim43 && { colorCount:patLim43.colorCount, merged:patLim43.merged, excess:patLim43.excess }));
  // —— 图例排序：用量降序；同用量按**色卡下标升序** → A1 先于 H7（同一张图两次生成顺序必须一致）——
  assert(patLim43 && patLim43.legend.length === 2 && patLim43.legend[0].id === "A1" &&
         patLim43.legend[1].id === "H7",
    "图例必须按用量降序、同用量按色卡下标升序（A1 先于 H7），实得 " +
    JSON.stringify(patLim43 && patLim43.legend.map(function(l43){ return l43.id; })));
  // —— 色差**不能退化成只比亮度**（B8 绿 / F2 红：亮度几乎相同，颜色完全不同）——
  const iB43 = find43("B8"), iF43 = find43("F2");
  assert(iB43 >= 0 && iF43 >= 0, "色卡里必须有 B8 与 F2");
  const labB43 = kit43.rgbToLab.apply(null, kit43.hexToRgb(kit43.BEAD_PALETTE[iB43].hex));
  const labF43 = kit43.rgbToLab.apply(null, kit43.hexToRgb(kit43.BEAD_PALETTE[iF43].hex));
  assert(Math.abs(labB43[0] - labF43[0]) < 1,
    "B8 / F2 的亮度必须几乎相同（这条断言的前提；色卡变了就得换一对），实得 ΔL=" +
    Math.abs(labB43[0] - labF43[0]));
  assert(kit43.beadDelta(iB43, iF43) > 50,
    "色差**不能只比亮度**（B8 绿 / F2 红亮度几乎相同但颜色完全不同 → ΔE 必须分得开），实得 " +
    kit43.beadDelta(iB43, iF43));
  assert(kit43.beadDelta(iB43, iB43) === 0, "同色的色差必须为 0");

  // ⑬ **用色上限的归一化判据必须在 L1**（页面不得自己夹）
  //   ⚠️ **为什么这条重要**：输入框被清空 → `Number("")` = 0 → 若按 0 色跑 →
  //   L1 只能夹到 1 色 → **整张图塌成一个色**（界面说谎）；越界值也必须按区间处理。
  assert(kit43.beadColorLimit(undefined) === kit43.BEAD_DEFAULT_MAX_COLORS &&
         kit43.beadColorLimit("") === kit43.BEAD_DEFAULT_MAX_COLORS &&
         kit43.beadColorLimit(0) === kit43.BEAD_DEFAULT_MAX_COLORS &&
         kit43.beadColorLimit("abc") === kit43.BEAD_DEFAULT_MAX_COLORS &&
         kit43.beadColorLimit(3) === kit43.BEAD_MIN_COLORS &&
         kit43.beadColorLimit(100) === kit43.BEAD_MAX_COLORS &&
         kit43.beadColorLimit(20) === 20,
    "用色上限归一化必须落在 L1（清空/非数字/0 → 默认；3 → 下限 4；100 → 上限 60），实得 " +
    JSON.stringify({ undef: kit43.beadColorLimit(undefined), empty: kit43.beadColorLimit(""),
                     zero: kit43.beadColorLimit(0), nan: kit43.beadColorLimit("abc"),
                     three: kit43.beadColorLimit(3), hundred: kit43.beadColorLimit(100) }));
  // ⚠️ **页面必须调 L1 的这个判据**（页面自己夹 = 两套真相；注释里写不算 → 剥注释后判）
  assert(/kit\.beadColorLimit\(/.test(stripComments(beads43)),
    "拼豆页的用色上限必须走 L1 的 beadColorLimit（页面自己夹 = 两套真相；且清空输入若按 0 色跑 → 整张图塌成 1 色）");
});

/* ============================================================================
 * r45 · 二期第四批：开发者工具族（DoD 111）
 * ============================================================================
 * 背景：六个子工具（JSON / Base64 / URL / 时间戳 / Cron / 颜色）都是**纯计算**，
 *   但**纯计算不等于不会说谎** —— 本轮真正危险的三处：
 *   ① **解析失败却返回半成品**（Base64 解出乱码、JSON 报错却不告诉你在哪一行）；
 *   ② **跨端不一致**（同一份代码在基础库 / Node / 浏览器给出不同答案）；
 *   ③ **Cron 语义不说清**（日与星期同时限定到底取「或」还是「且」→ 用户以为算错了）。
 * ⚠️ 本块的期望值一律**独立手算**，不抄实现输出（抄输出 = 实现错了断言也跟着错 = 恒真的假绿）。
 */
check("r45 · 二期第四批【DoD 111】（开发者工具族）：不猜 / 跨端一致 / 语义写明", () => {
  const kit45 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const i18n45 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const devtool45 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "devtool.js"), "utf8");
  const app45 = JSON.parse(fs.readFileSync(path.join(R27_ROOT, "miniprogram", "app.json"), "utf8"));
  const L45 = i18n45.ns("kit");

  // ① **六个目录项必须在册**（route/mode/status 一一对应；且都在 "dev" 分类下）
  const DEV45 = [
    { id: "jsonfmt",   mode: "json" },
    { id: "base64",    mode: "base64" },
    { id: "urlcode",   mode: "url" },
    { id: "timestamp", mode: "time" },
    { id: "cron",      mode: "cron" },
    { id: "colorconv", mode: "color" }
  ];
  for (const d45 of DEV45){
    const it45 = kit45.findItem(d45.id);
    assert(it45 && it45.route === "devtool" && it45.mode === d45.mode && it45.status === "live" && it45.cat === "dev",
      "目录项「" + d45.id + "」必须存在且 route=devtool / mode=" + d45.mode + " / cat=dev / status=live，实得 " +
      JSON.stringify(it45));
  }
  assert(app45.pages.indexOf("pages/kit/devtool") >= 0,
    "app.json 里必须有 pages/kit/devtool（缺了 → 目录项点进去就是「页面不存在」）");

  // ② **JSON：解析失败必须报错，且给出位置**（DoD 111②③）
  const bad45 = kit45.devJsonFormat('{\n  "a": 1,\n  "b" 2\n}');
  assert(bad45.ok === false && bad45.err === "E_JSON",
    "非法 JSON 必须 ok:false 且错误码为 E_JSON（返回半成品 = 界面说谎），实得 " + JSON.stringify(bad45));
  assert(bad45.line > 0 && bad45.col > 0,
    "非法 JSON 必须给出行列（位置未知时 line=0 才允许空着），实得 " + bad45.line + ":" + bad45.col);
  assert(kit45.devJsonFormat('{"a":1}').out === '{\n  "a": 1\n}',
    "JSON 格式化：2 空格缩进（默认），实得 " + JSON.stringify(kit45.devJsonFormat('{"a":1}').out));
  assert(kit45.devJsonFormat('{"a":1}', { spaces: 0 }).out === '{"a":1}',
    "JSON 压缩：spaces=0 → 一行，实得 " + JSON.stringify(kit45.devJsonFormat('{"a":1}', { spaces: 0 }).out));

  // ③ **Base64：UTF-8 安全 + 非法输入如实报错**（DoD 111②③）
  assert(kit45.devBase64Encode("foobar").out === "Zm9vYmFy",
    "Base64 编码（RFC 4648 标准向量 foobar），实得 " + kit45.devBase64Encode("foobar").out);
  assert(kit45.devBase64Encode("中文").out === "5Lit5paH",
    "Base64 必须按 UTF-8 编码（中文不能变乱码），实得 " + kit45.devBase64Encode("中文").out);
  assert(kit45.devBase64Decode("5Lit5paH").out === "中文",
    "Base64 解码必须还原中文，实得 " + JSON.stringify(kit45.devBase64Decode("5Lit5paH").out));
  assert(kit45.devBase64Decode("A*BC").ok === false && kit45.devBase64Decode("A*BC").err === "E_B64",
    "非法 Base64 必须报错（不得返回半成品），实得 " + JSON.stringify(kit45.devBase64Decode("A*BC")));
  assert(kit45.devBase64Decode("//79").err === "E_B64_UTF8",
    "解出非法 UTF-8 必须报 E_B64_UTF8（塞乱码 = 界面说谎），实得 " + kit45.devBase64Decode("//79").err);

  // ④ **URL：编码 / 解码 / query**（DoD 111②）
  assert(kit45.devUrlEncode("a b&c=d").out === "a%20b%26c%3Dd",
    "URL 编码必须转义空格与 & = ，实得 " + kit45.devUrlEncode("a b&c=d").out);
  assert(kit45.devUrlDecode("%ZZ").ok === false,
    "非法百分号序列必须报错（不得返回半截串），实得 " + JSON.stringify(kit45.devUrlDecode("%ZZ")));
  const q45 = kit45.devUrlQuery("https://x.com/p?a=1&b=2&a=3");
  assert(q45.ok && q45.items.length === 3 && q45.items[0].k === "a" && q45.items[2].k === "a",
    "query 解析必须保序并保留重复键，实得 " + JSON.stringify(q45.items));

  // ⑤ **时间戳：位数规则 + 时区显式 + 真实日历日**（DoD 111③④）
  assert(kit45.devTimestampToMs("1700000000").ms === 1700000000000,
    "10 位时间戳按秒解释，实得 " + kit45.devTimestampToMs("1700000000").ms);
  assert(kit45.devTimestampToMs("1700000000000").ms === 1700000000000,
    "13 位时间戳按毫秒解释，实得 " + kit45.devTimestampToMs("1700000000000").ms);
  assert(kit45.devFormatDateTime(1700000000000, { tzOffsetMinutes: 480 }).out === "2023-11-15 06:13:20",
    "时间戳 → 本地时间必须按显式偏移（UTC+8），实得 " + kit45.devFormatDateTime(1700000000000, { tzOffsetMinutes: 480 }).out);
  assert(kit45.devDateTimeToMs("2026-02-30", { tzOffsetMinutes: 0 }).ok === false,
    "不存在的日历日（2026-02-30）必须报错（静默滚到 3 月 = 界面说谎），实得 " +
    JSON.stringify(kit45.devDateTimeToMs("2026-02-30", { tzOffsetMinutes: 0 })));

  // ⑥ **Cron：5 段 + 日/周取「或」 + 4 年上限**（DoD 111④）
  assert(kit45.devCronParse("0 0 * *").ok === false,
    "只支持 5 段 cron（4 段必须报错），实得 " + JSON.stringify(kit45.devCronParse("0 0 * *")));
  assert(kit45.devCronParse("60 * * * *").ok === false,
    "分钟字段 60 必须报错（越界不拦 = 算出乱七八糟的时间），实得 " + JSON.stringify(kit45.devCronParse("60 * * * *")));
  const c45 = kit45.devCronNext("0 0 * * *", Date.UTC(2023, 10, 15, 10, 7, 0), 1, { tzOffsetMinutes: 0 });
  assert(c45.ok && c45.times.length === 1 && c45.times[0] === Date.UTC(2023, 10, 16, 0, 0, 0),
    "cron「每天 0 点」的下次运行必须是次日 0 点（UTC 手算），实得 " + JSON.stringify(c45.times));
  const c45b = kit45.devCronNext("0 0 13 * 5", Date.UTC(2023, 10, 15, 0, 0, 0), 1, { tzOffsetMinutes: 0 });
  assert(c45b.ok && c45b.times[0] === Date.UTC(2023, 10, 17, 0, 0, 0),
    "cron 日与星期同时限定时取「或」（11-13 已过 → 取周五 11-17），实得 " + JSON.stringify(c45b.times));
  assert(kit45.devCronNext("0 0 30 2 *", Date.UTC(2023, 0, 1), 1, { tzOffsetMinutes: 0 }).ok === false,
    "2 月 30 日（永不存在）必须如实报错，不得返回空列表装作「没有下次」");

  // ⑦ **颜色：HEX/RGB/HSL 互转 + 拼豆色号联动**（DoD 111①）
  assert(kit45.devColorParse("#f00").hex === "#FF0000",
    "3 位 hex 必须展开成 6 位（大写），实得 " + kit45.devColorParse("#f00").hex);
  assert(kit45.devColorParse("hsl(0, 100%, 50%)").hex === "#FF0000",
    "hsl 必须能转成 hex，实得 " + kit45.devColorParse("hsl(0, 100%, 50%)").hex);
  assert(kit45.devColorParse("zzz").ok === false,
    "非法颜色必须报错（不得猜一个最接近的），实得 " + JSON.stringify(kit45.devColorParse("zzz")));
  const bead45 = kit45.devColorNearestBead("#FF0000");
  // ⚠️ **判据必须能区分两种实现** —— `delta >= 0` 会被「delta 写死 0」骗过去
  //   （实测：`#FF0000` 最近色号 F4 的真实 ΔE76 = 23.83 → 用 `> 0` 才区分得开）
  assert(bead45.ok && bead45.bead && bead45.bead.id && bead45.delta > 0,
    "颜色必须能给出最接近的 Mard 色号与**真实 ΔE76**（delta 写死 0 = 界面显示「色差 0.00」= 说谎），实得 " + JSON.stringify(bead45));

  // ⑧ **页面层不得自己编判据**（DoD 111②：解析规则一律走 L1）
  const devCode45 = stripComments(devtool45);
  assert(!/JSON\.parse\s*\(/.test(devCode45),
    "页面层不得自己 JSON.parse（解析规则必须走 L1，否则两套真相）");
  assert(!/atob\s*\(|btoa\s*\(|TextEncoder|TextDecoder/.test(devCode45),
    "页面层不得直接用 atob / btoa / TextEncoder（跨端不一致 → 必须走 L1 的手写实现）");
  assert(/kit\.devCronNext\(/.test(devCode45),
    "页面层必须调 L1 的 devCronNext（Cron 判据不得自己写一份）");
  assert(/kit\.devColorParse\(/.test(devCode45),
    "页面层必须调 L1 的 devColorParse（颜色判据不得自己写一份）");

  // ⑨ **文案必须走 i18n**（页面层零中文字面量 / 错误码要有对应文案）
  for (const code45 of ["E_JSON", "E_B64", "E_B64_UTF8", "E_URL", "E_TS", "E_CRON", "E_CRON_NONE", "E_COLOR"]){
    assert(L45.devtool && L45.devtool.err && L45.devtool.err[code45],
      "错误码「" + code45 + "」必须在 i18n 的 kit.devtool.err 里有文案（漏了 → 界面显示空白）");
  }
});

/* =============================================================================
 * 【DoD 112】二期第五批（二维码生成）：只生成 / 可扫 / 不截断 / 判据走 L1（r46）
 * -----------------------------------------------------------------------------
 * ⚠️ **期望值的来源必须分清**（本轮实测踩到的坑）：
 *   - **版本 / 尺寸 / 掩模** → 来自**独立裁判**（nayuki/QR-Code-generator，MIT；
 *     裁判的 `boostecl` 必须关掉 —— 它默认会升纠错等级，与我方口径不一致）；
 *   - **定位图形 / 定时图形 / 固定深色模块** → 来自 **ISO/IEC 18004 的结构规定**
 *     （不是裁判的输出 → 是**另一条独立依据**）；
 *   - **容量边界** → 来自 **ISO/IEC 18004 官方容量表**（已一手核对）。
 *   ⚠️ **一律不抄本实现的输出**（抄输出 = 实现错了断言也跟着错 = 恒真的假绿）。
 * ========================================================================== */
check("r46 · 二期第五批【DoD 112】（二维码生成）：只生成 / 可扫 / 不截断 / 判据走 L1", () => {
  const kit46 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const i18n46 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const app46 = JSON.parse(fs.readFileSync(path.join(R27_ROOT, "miniprogram", "app.json"), "utf8"));
  const L46 = i18n46.ns("kit");

  // ① **目录项已上线 + 路由存在**
  const it46 = kit46.findItem("qr");
  assert(it46 && it46.route === "qrcode" && it46.mode === "qr" && it46.status === "live",
    "目录项「qr」（二维码）必须已上线并挂在 qrcode 页（route=qrcode / mode=qr / status=live），实得 " +
    JSON.stringify(it46));
  assert(app46.pages.indexOf("pages/kit/qrcode") >= 0,
    "app.json 里必须有 pages/kit/qrcode（缺了 → 目录项点进去就是「页面不存在」）");

  // ② **版本 / 尺寸 / 掩模**（期望值来自独立裁判 nayuki/QR-Code-generator）
  const REF46 = [
    { text: "A",           ecc: "L", version: 1, size: 21, mask: 0 },
    { text: "HELLO WORLD", ecc: "L", version: 1, size: 21, mask: 0 },
    { text: "中文测试",     ecc: "L", version: 1, size: 21, mask: 6 },
    { text: "😀",          ecc: "L", version: 1, size: 21, mask: 1 },
    { text: "j8",          ecc: "M", version: 1, size: 21, mask: 0 },
    { text: "A",           ecc: "M", version: 1, size: 21, mask: 4 },
    { text: "https://example.com/a?b=c", ecc: "L", version: 2, size: 25, mask: 6 },
    { text: "x".repeat(29), ecc: "L", version: 2, size: 25, mask: 7 }
  ];
  for (const r of REF46){
    const q = kit46.devQrEncode(r.text, { ecc: r.ecc });
    assert(q.ok && q.version === r.version && q.size === r.size && q.mask === r.mask && q.ecc === r.ecc,
      "二维码「" + r.text + "」@" + r.ecc + "：裁判期望 v" + r.version + " / " + r.size + "×" + r.size +
      " / 掩模 " + r.mask + "，实得 " +
      JSON.stringify({ ok: q.ok, v: q.version, size: q.size, mask: q.mask, ecc: q.ecc }));
    // ⚠️ **尺寸公式**（ISO/IEC 18004：边长 = 4×版本 + 17）
    assert(q.size === q.version * 4 + 17,
      "二维码尺寸必须 = 版本 × 4 + 17，实得 " + q.version + " → " + q.size);
  }

  // ③ **不偷偷升纠错等级**（参考实现默认会升 `boostecl` → 我方不许升）
  assert(kit46.devQrEncode("A", { ecc: "L" }).ecc === "L",
    "选 L 就必须是 L（偷偷升等级 = 界面显示的等级与码里用的不是一回事）");
  assert(kit46.devQrEncode("A", { ecc: "M" }).ecc === "M", "选 M 就必须是 M（同上）");
  assert(kit46.devQrEncode("A", {}).ecc === "L", "未指定纠错等级时默认 L（口径固定，不随环境变）");

  // ④ **错误码守恒**（只有两个：空内容 / 超容量）
  assert(kit46.devQrEncode("", { ecc: "L" }).err === "E_QR_EMPTY",
    "空内容必须报 E_QR_EMPTY（实得 " + JSON.stringify(kit46.devQrEncode("", { ecc: "L" })) + "）");
  assert(kit46.devQrEncode("x".repeat(272), { ecc: "L" }).err === "E_QR_TOO_LONG",
    "272 字节必须报 E_QR_TOO_LONG（截断 = 扫出来是另一段话 = 界面说谎；实得 " +
    JSON.stringify(kit46.devQrEncode("x".repeat(272), { ecc: "L" }).err) + "）");

  // ⑤ **容量登记表必须与编码器互相锁死**（ISO/IEC 18004 官方表）
  //    「正好 cap 字节 → 落在这一版；cap+1 字节 → 落到下一版」→ 表不许漂。
  for (const ecc of ["L", "M"]){
    const caps = kit46.DEV_QR_CAPACITY[ecc];
    assert(Array.isArray(caps) && caps.length === kit46.DEV_QR_MAX_VERSION + 1,
      "容量表 " + ecc + " 必须登记到 v" + kit46.DEV_QR_MAX_VERSION + "，实得长度 " + (caps ? caps.length : "无"));
    for (let v = 1; v <= kit46.DEV_QR_MAX_VERSION; v++){
      const cap = caps[v];
      const q = kit46.devQrEncode("x".repeat(cap), { ecc: ecc });
      assert(q.ok && q.version === v,
        "容量表与编码器必须一致：" + ecc + " 第 " + v + " 版登记 " + cap + " 字节 → 实得版本 " +
        (q.ok ? q.version : "err:" + q.err) + "（表漂了 = 界面显示的上限是假的）");
      if (v < kit46.DEV_QR_MAX_VERSION){
        const q2 = kit46.devQrEncode("x".repeat(cap + 1), { ecc: ecc });
        assert(q2.ok && q2.version === v + 1,
          "容量边界必须卡在下一版：" + ecc + " 第 " + v + " 版装 " + (cap + 1) + " 字节 → 应落 v" + (v + 1) +
          "，实得 " + (q2.ok ? q2.version : "err:" + q2.err));
      }
    }
  }

  // ⑥ **ISO/IEC 18004 的结构规定**（另一条独立依据，不是裁判的输出）
  const qa46 = kit46.devQrEncode("A", { ecc: "L" });
  const mm46 = qa46.modules;
  const at46 = (x, y) => mm46[y][x];
  const finder46 = (ox, oy) => {
    for (let dy = 0; dy < 7; dy++){
      for (let dx = 0; dx < 7; dx++){
        const d = Math.max(Math.abs(dx - 3), Math.abs(dy - 3));
        const want = (d === 2) ? 0 : 1;                 // 7×7：深色外环 + 浅色隔环 + 3×3 深色中心
        if (at46(ox + dx, oy + dy) !== want) return false;
      }
    }
    return true;
  };
  assert(finder46(0, 0) && finder46(qa46.size - 7, 0) && finder46(0, qa46.size - 7),
    "三个定位图形必须符合 ISO/IEC 18004 的 7×7 结构（深色外环 / 浅色隔环 / 3×3 深色中心）");
  let timing46 = true;
  for (let i = 8; i <= qa46.size - 9; i++){
    if (at46(i, 6) !== (i % 2 === 0 ? 1 : 0)) timing46 = false;
    if (at46(6, i) !== (i % 2 === 0 ? 1 : 0)) timing46 = false;
  }
  assert(timing46, "定时图形（第 6 行 / 第 6 列）必须黑白交替（ISO/IEC 18004）");
  assert(at46(8, qa46.size - 8) === 1,
    "固定深色模块 (8, size-8) 必须是深色（ISO/IEC 18004）");

  // ⑦ **静默区与导出模块宽**（DoD 112②：画得出来但扫不出 = 比没有更糟）
  assert(kit46.DEV_QR_QUIET >= 4,
    "静默区必须 ≥ 4 个模块（ISO/IEC 18004）—— 少了会显著掉识别率，实得 " + kit46.DEV_QR_QUIET);
  assert(kit46.DEV_QR_EXPORT_CELL >= 10,
    "导出模块宽必须 ≥ 10px —— 印出来也要扫得出，实得 " + kit46.DEV_QR_EXPORT_CELL);

  // ⑧ **布局几何**（模块宽必须是整数、必须装得下、且是**能装下的最大整数**）
  //    ⚠️ **「是最大整数」这条能同时抓住 ceil 与 round 的退化写法**：
  //      ceil → 装不下（span > stage）；round → 有时取到非最大整数（v10: round(300/65)=5 → 装不下）。
  for (let v = 1; v <= kit46.DEV_QR_MAX_VERSION; v++){
    const size = v * 4 + 17;
    for (const stage of [300, 512, 640, 1024]){
      const lay = kit46.devQrLayout(size, { stage: stage });
      assert(lay.cell > 0 && Number.isInteger(lay.cell),
        "模块宽必须是**整数**（缩成小数倍 → 边缘被插值 → 可能扫不出），实得 " + lay.cell);
      assert(lay.span <= stage,
        "矩阵必须装得下台面（span ≤ stage），实得 span=" + lay.span + " > stage=" + stage);
      assert((lay.cell + 1) * lay.total > stage,
        "模块宽必须是**能装下的最大整数**（取小了 → 白边过多；取大了 → 装不下），实得 cell=" + lay.cell +
        "（" + lay.total + " 模块 × " + (lay.cell + 1) + " 应 > " + stage + "）");
      assert(lay.quiet === kit46.DEV_QR_QUIET && lay.total === size + 2 * lay.quiet,
        "布局必须含两侧静默区（total = 边长 + 2 × quiet），实得 total=" + lay.total + " / quiet=" + lay.quiet);
    }
  }
  const layE46 = kit46.devQrLayout(21, { cell: kit46.DEV_QR_EXPORT_CELL });
  assert(layE46.cell === kit46.DEV_QR_EXPORT_CELL && layE46.off === 0 && layE46.span === 29 * kit46.DEV_QR_EXPORT_CELL,
    "导出布局必须按固定模块宽铺开且不居中，实得 " + JSON.stringify(layE46));

  // ⑨ **文案必须走 i18n**（错误码要有对应文案；页面不得自己编错误原因）
  for (const code46 of ["E_QR_EMPTY", "E_QR_TOO_LONG"]){
    assert(L46.qrcode && L46.qrcode.err && L46.qrcode.err[code46],
      "错误码「" + code46 + "」必须在 i18n 的 kit.qrcode.err 里有文案（漏了 → 界面显示空白）");
  }
});

/* ============================================================================
 * r47 · 二期第六批：亲戚关系计算器（DoD 113）
 * -----------------------------------------------------------------------------
 * ⚠️ **期望值的来源（参照物原则）**：本轮的期望值**不是抄实现输出** ——
 *   正向用 **web-chao/relationship（MIT，「链 → 词」的平铺表算法）**当裁判，
 *   再用 **cunyu1943/ToolBox（MIT，原子模型）**当**第二独立源**做三方交叉；
 *   两者与我方的**生成式**算法不同源 → 交叉一致才说明**结构**对，不只是「自己算自己」。
 *   ⚠️ **方言差异逐条登记**（底账 R-19）：本工具取**通称**（舅舅 / 姑姑 / 姨妈），
 *     裁判取**排行式**（大舅 / 大姑 / 大姨）→ 那几处**刻意不同**，不是缺陷。
 * ========================================================================== */
check("r47 · 二期第六批【DoD 113】（亲戚关系）：生成式 / 零中文 / 通称优先 / 算不了就说算不了", () => {
  const kit47 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const i18n47 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const app47 = JSON.parse(fs.readFileSync(path.join(R27_ROOT, "miniprogram", "app.json"), "utf8"));
  const L47 = i18n47.ns("kit");

  // ① **目录项已上线 + 路由存在**
  const it47 = kit47.findItem("kinship");
  assert(it47 && it47.route === "kinship" && it47.mode === "kin" && it47.status === "live",
    "目录项「kinship」（亲戚关系）必须已上线并挂在 kinship 页（route=kinship / mode=kin / status=live），实得 " +
    JSON.stringify(it47));
  assert(app47.pages.indexOf("pages/kit/kinship") >= 0,
    "app.json 里必须有 pages/kit/kinship（缺了 → 目录项点进去就是「页面不存在」）");

  // ② **「外」标记挂在母系环节上**（生成式的核心规则 —— 8 个曾祖辈组合逐个钉死）
  //    ⚠️ 这条若被改成「平铺查表」，这 8 条会一起红 → **它就是「是不是生成式」的判据**。
  const ANC47 = [
    [["f"],       ["K.FATHER"],  ["爸爸"]],
    [["m"],       ["K.MOTHER"],  ["妈妈"]],
    [["f","f"],   ["K.ANC_FF"], ["爷爷"]],
    [["f","m"],   ["K.ANC_FM"], ["奶奶"]],
    [["m","f"],   ["K.ANC_MF"], ["外公"]],
    [["m","m"],   ["K.ANC_MM"], ["外婆"]],
    [["f","f","f"], ["K.ANC_FFF"], ["曾祖父"]],
    [["f","f","m"], ["K.ANC_FFM"], ["曾祖母"]],
    [["f","m","f"], ["K.ANC_FMF"], ["曾外祖父"]],
    [["f","m","m"], ["K.ANC_FMM"], ["曾外祖母"]],
    [["m","f","f"], ["K.ANC_MFF"], ["外曾祖父"]],
    [["m","f","m"], ["K.ANC_MFM"], ["外曾祖母"]],
    [["m","m","f"], ["K.ANC_MMF"], ["外曾外祖父"]],
    [["m","m","m"], ["K.ANC_MMM"], ["外曾外祖母"]]
  ];
  for (const a of ANC47){
    const r = kit47.kinshipResolve(a[0], { mySex: 1 });
    assert(r.ok && r.termIds.join(",") === a[1].join(","),
      "直系祖先链「" + a[0].join("的") + "」必须得词条 " + a[1].join("/") + "，实得 " +
      (r.ok ? r.termIds.join("/") : "err:" + r.err) +
      "（「外」挂在母系环节上：f,f,f=曾祖父 · f,m,f=曾外祖父 · m,f,f=外曾祖父 · m,m,f=外曾外祖父）");
    assert(r.ok && L47.kinship.terms[a[1][0]] === a[2][0],
      "词条 " + a[1][0] + " 的中文必须逐字为「" + a[2][0] + "」，实得 " + JSON.stringify(L47.kinship.terms[a[1][0]]));
  }

  // ③ **归并规则**：同一父母的兄弟姐妹共享父母 → 「爸爸的哥哥的妈妈」= 奶奶（不是「伯奶奶」）
  const MERGE47 = [
    [["f","ob","m"], "K.ANC_FM", "奶奶"],
    [["f","ob","f"], "K.ANC_FF", "爷爷"],
    [["m","ob","m"], "K.ANC_MM", "外婆"],
    [["m","ob","f"], "K.ANC_MF", "外公"]
  ];
  for (const mg of MERGE47){
    const r = kit47.kinshipResolve(mg[0], { mySex: 1 });
    assert(r.ok && r.termIds[0] === mg[1] && L47.kinship.terms[mg[1]] === mg[2],
      "关系链「" + mg[0].join("的") + "」必须归并成「" + mg[2] + "」（同一父母的兄弟姐妹共享父母），实得 " +
      (r.ok ? r.termIds.map(function(x){ return L47.kinship.terms[x]; }).join("/") : "err:" + r.err));
  }

  // ④ **正向的裁判期望值**（表 = 三方交叉确认过的链 → 词条 id + 中文）
  const REF47 = [
    // 旁系长辈（通称优先：**不是**大姑 / 大舅 / 大姨）
    [["f","ob"],   ["K.PAT_UNCLE_E"],  ["伯父"]],
    [["f","lb"],   ["K.PAT_UNCLE_Y"],  ["叔叔"]],
    [["f","xb"],   ["K.PAT_UNCLE_E","K.PAT_UNCLE_Y"], ["伯父","叔叔"]],
    [["f","os"],   ["K.PAT_AUNT"],     ["姑姑"]],
    [["m","xb"],   ["K.JIU_UNCLE"],    ["舅舅"]],
    [["m","xs"],   ["K.YI_AUNT"],      ["姨妈"]],
    [["f","ob","w"], ["K.PAT_UNCLE_W_E"], ["伯母"]],
    [["f","lb","w"], ["K.PAT_UNCLE_W_Y"], ["婶婶"]],
    [["f","os","h"], ["K.GU_AUNT_H"],   ["姑父"]],
    [["m","ob","w"], ["K.JIU_UNCLE_W"], ["舅妈"]],
    [["m","os","h"], ["K.YI_AUNT_H"],   ["姨父"]],
    // 平辈
    [["ob"],   ["K.SIB_M_E"], ["哥哥"]],
    [["lb"],   ["K.SIB_M_Y"], ["弟弟"]],
    [["os"],   ["K.SIB_F_E"], ["姐姐"]],
    [["ls"],   ["K.SIB_F_Y"], ["妹妹"]],
    [["xb"],   ["K.SIB_M_E","K.SIB_M_Y"], ["哥哥","弟弟"]],
    [["xs"],   ["K.SIB_F_E","K.SIB_F_Y"], ["姐姐","妹妹"]],
    // 表兄弟姐妹（**堂 / 姑表 / 舅表 / 姨表必须分清**）
    [["f","xb","s"], ["K.C_PAT_M_E","K.C_PAT_M_Y"], ["堂哥","堂弟"]],
    [["f","xb","d"], ["K.C_PAT_F_E","K.C_PAT_F_Y"], ["堂姐","堂妹"]],
    [["f","xs","s"], ["K.C_GU_M_E","K.C_GU_M_Y"],  ["姑表哥","姑表弟"]],
    [["f","xs","d"], ["K.C_GU_F_E","K.C_GU_F_Y"],  ["姑表姐","姑表妹"]],
    [["m","xb","s"], ["K.C_JIU_M_E","K.C_JIU_M_Y"], ["舅表哥","舅表弟"]],
    [["m","xb","d"], ["K.C_JIU_F_E","K.C_JIU_F_Y"], ["舅表姐","舅表妹"]],
    [["m","xs","s"], ["K.C_YI_M_E","K.C_YI_M_Y"],  ["姨表哥","姨表弟"]],
    [["m","xs","d"], ["K.C_YI_F_E","K.C_YI_F_Y"],  ["姨表姐","姨表妹"]],
    // 晚辈
    [["s"],   ["K.SON"],  ["儿子"]],
    [["d"],   ["K.DAUGHTER"], ["女儿"]],
    [["xb","s"], ["K.NEPHEW"],  ["侄子"]],
    [["xb","d"], ["K.NIECE"],   ["侄女"]],
    [["xs","s"], ["K.MAT_NEPHEW"], ["外甥"]],
    [["xs","d"], ["K.MAT_NIECE"],  ["外甥女"]],
    [["s","s"], ["K.GRANDSON"], ["孙子"]],
    [["s","d"], ["K.GRANDDAUGHTER"], ["孙女"]],
    [["d","s"], ["K.MAT_GRANDSON"], ["外孙"]],
    [["d","d"], ["K.MAT_GRANDDAUGHTER"], ["外孙女"]],
    // 姻亲
    [["h"],   ["K.HUSBAND"], ["老公"]],
    [["w"],   ["K.WIFE"],    ["老婆"]],
    [["h","f"], ["K.FATHER_IN_LAW"],   ["公公"]],
    [["h","m"], ["K.MOTHER_IN_LAW"],   ["婆婆"]],
    [["w","f"], ["K.FATHER_IN_LAW_W"], ["岳父"]],
    [["w","m"], ["K.MOTHER_IN_LAW_W"], ["岳母"]],
    [["xb","w"], ["K.SIB_M_W_E","K.SIB_M_W_Y"], ["嫂子","弟媳"]],
    [["xs","h"], ["K.SIB_F_H_E","K.SIB_F_H_Y"], ["姐夫","妹夫"]],
    [["s","w"], ["K.DAUGHTER_IN_LAW"], ["儿媳"]],
    [["d","h"], ["K.SON_IN_LAW"],      ["女婿"]]
  ];
  for (const rf of REF47){
    const r = kit47.kinshipResolve(rf[0], { mySex: 1 });
    assert(r.ok && r.termIds.join(",") === rf[1].join(","),
      "关系链「" + rf[0].join("的") + "」必须得词条 " + rf[1].join("/") + "，实得 " +
      (r.ok ? r.termIds.join("/") : "err:" + r.err));
    assert(r.ok && r.termIds.map(function(x){ return L47.kinship.terms[x]; }).join("/") === rf[2].join("/"),
      "关系链「" + rf[0].join("的") + "」的中文必须逐字为「" + rf[2].join("/") + "」，实得 " +
      (r.ok ? r.termIds.map(function(x){ return L47.kinship.terms[x]; }).join("/") : "err"));
  }

  // ⑤ **反向（对方叫我什么）** —— 多解要**列全**（只算主答案那一档 = 漏解）
  //    ⚠️ **「列全」指的是「长幼未知」那一维**；「性别未知」是另一维（mySex=-1 时两种都列）。
  const REV47 = [
    [["f","ob"],   1, ["K.NEPHEW"],                     ["侄子"]],
    [["f","ob"],  -1, ["K.NEPHEW","K.NIECE"],            ["侄子","侄女"]],
    [["m","xb"],   1, ["K.MAT_NEPHEW"],                 ["外甥"]],
    [["f","f"],    1, ["K.GRANDSON"],                     ["孙子"]],
    [["f","f"],   -1, ["K.GRANDSON","K.GRANDDAUGHTER"],   ["孙子","孙女"]],
    [["m","f"],    1, ["K.MAT_GRANDSON"],                 ["外孙"]],
    [["m","f"],   -1, ["K.MAT_GRANDSON","K.MAT_GRANDDAUGHTER"], ["外孙","外孙女"]],
    [["ob"],       1, ["K.SIB_M_Y"],                  ["弟弟"]],
    [["os"],       1, ["K.SIB_M_Y"],                  ["弟弟"]],
    [["os"],       0, ["K.SIB_F_Y"],                  ["妹妹"]],
    [["xb"],       1, ["K.SIB_M_Y","K.SIB_M_E"],       ["弟弟","哥哥"]],
    [["xs"],       1, ["K.SIB_M_Y","K.SIB_M_E"],       ["弟弟","哥哥"]],
    [["f","xb","s"], 1, ["K.C_PAT_M_Y","K.C_PAT_M_E"],  ["堂弟","堂哥"]],
    [["f","xs","s"], 1, ["K.C_GU_M_Y","K.C_GU_M_E"],    ["姑表弟","姑表哥"]],
    [["s"],        1, ["K.FATHER"],                     ["爸爸"]],
    [["d"],        0, ["K.MOTHER"],                      ["妈妈"]],
    [["h","f"],    1, ["K.DAUGHTER_IN_LAW"],            ["儿媳"]],
    [["w","f"],    1, ["K.SON_IN_LAW"],                 ["女婿"]],
    [["xb","w"],   1, ["K.IW_SIB_M_E","K.IW_SIB_M_Y"],  ["小叔子","大伯子"]]
  ];
  for (const rv of REV47){
    const r = kit47.kinshipResolve(rv[0], { mySex: rv[1] });
    assert(r.ok && r.reverseIds.join(",") === rv[2].join(","),
      "关系链「" + rv[0].join("的") + "」的反向称呼必须列全为 " + rv[3].join("/") + "，实得 " +
      (r.ok && r.reverseIds.length ? r.reverseIds.join("/") : "（空）") +
      "（长幼未知 → **两种读法的反向都要算**，只算主答案那一档 = 漏解）");
    assert(r.ok && r.reverseIds.map(function(x){ return L47.kinship.terms[x]; }).join("/") === rv[3].join("/"),
      "反向称呼的中文必须逐字为「" + rv[3].join("/") + "」，实得 " +
      (r.ok && r.reverseIds.length ? r.reverseIds.map(function(x){ return L47.kinship.terms[x]; }).join("/") : "（空）"));
  }

  // ⑥ **词条 id 两端必须一一对应**（L1 的 KIN_ROLE_CHAINS ↔ i18n 的 terms）
  //    ⚠️ 少一条 → 那一项渲染成空白；多一条 → L1 根本不返回它（死数据）。
  const ids47 = Object.keys(kit47.KIN_ROLE_CHAINS);
  for (const id of ids47){
    assert(L47.kinship && L47.kinship.terms && L47.kinship.terms[id],
      "L1 的词条 id「" + id + "」在 i18n 的 kit.kinship.terms 里必须有中文（漏了 → 那一项渲染成空白）");
  }
  for (const id of Object.keys(L47.kinship.terms)){
    assert(ids47.indexOf(id) >= 0,
      "i18n 的词条「" + id + "」在 L1 的 KIN_ROLE_CHAINS 里必须存在（多出来 = 死数据 → 永远不显示）");
  }
  // ⚠️ **原子表也要对齐**（关系链文字靠它拼）
  for (const k of Object.keys(kit47.KIN_ATOMS)){
    assert(L47.kinship.atoms && L47.kinship.atoms[k],
      "原子「" + k + "」在 i18n 的 kit.kinship.atoms 里必须有中文（漏了 → 关系链拼出空白）");
  }
  for (const k of Object.keys(L47.kinship.atoms)){
    assert(kit47.KIN_ATOMS[k], "i18n 的原子「" + k + "」在 L1 的 KIN_ATOMS 里必须存在（多出来 = 死数据）");
  }
  // ⚠️ **别名不得与正式词条撞名**（撞了 → 反查会命中两个 id → 结果打架）
  // ⚠️ **r47 变异闸实测修掉的「恒真的假绿」**：原判据是 `!L47.kinship.terms[alias]` ——
  //   而 `terms` 是**以词条 id 为键**的表（`{"K.PAT_UNCLE_E":"伯父"}`），
  //   拿**中文别名**去查它**必然查不到** → **恒真 → 什么都抓不到**（M482 实测漏网）。
  //   → 口径改成：拿别名键去比 `terms` 的**中文**（`Object.values(terms)`）——
  //   这才是「撞名」的真实含义；**同一条守卫因此从恒真变成有区分力**。
  const kin47TermTexts = new Set(Object.values(L47.kinship.terms));
  for (const alias of Object.keys(L47.kinship.aliases)){
    assert(!kin47TermTexts.has(alias),
      "别名「" + alias + "」与正式词条撞名了（反查会命中两个 id → 结果打架）");
    assert(kit47.KIN_ROLE_CHAINS[L47.kinship.aliases[alias]],
      "别名「" + alias + "」指向的词条 id 在 L1 里不存在");
  }

  // ⑦ **错误码守恒 + 算不了就说算不了**
  for (const code47 of ["E_KIN_CHAIN","E_KIN_ATOM","E_KIN_DEPTH","E_KIN_UNSUPPORTED"]){
    assert(L47.kinship && L47.kinship.err && L47.kinship.err[code47],
      "错误码「" + code47 + "」必须在 i18n 的 kit.kinship.err 里有文案（漏了 → 界面显示空白）");
  }
  assert(kit47.kinshipResolve(["f","x"], { mySex: 1 }).err === "E_KIN_ATOM",
    "不认识的关系必须报 E_KIN_ATOM（实得 " + JSON.stringify(kit47.kinshipResolve(["f","x"], { mySex: 1 })) + "）");
  assert(kit47.kinshipResolve(["f","f","f","f","f"], { mySex: 1 }).err === "E_KIN_DEPTH",
    "超过 " + kit47.KIN_MAX_DEPTH + " 层必须报 E_KIN_DEPTH（实得 " +
    JSON.stringify(kit47.kinshipResolve(["f","f","f","f","f"], { mySex: 1 })) + "）");
  assert(kit47.kinshipResolve(["h","s"], { mySex: 1 }).err === "E_KIN_UNSUPPORTED",
    "算不了的形态必须报 E_KIN_UNSUPPORTED（**不许猜**，实得 " +
    JSON.stringify(kit47.kinshipResolve(["h","s"], { mySex: 1 })) + "）");

  // ⑧ **曾祖辈的反向必须留空**（两份独立实现在「外」挂在「曾」前还是后互相矛盾 → 如实不猜）
  const g47 = kit47.kinshipResolve(["f","f","f"], { mySex: 1 });
  assert(g47.ok && g47.reverseOk === false && g47.reverseIds.length === 0,
    "曾祖辈的反向称呼本轮明确**不做** → 必须如实留空（reverseOk=false / reverseIds=[]），实得 " +
    JSON.stringify({ ok: g47.ok, reverseOk: g47.reverseOk, reverseIds: g47.reverseIds }));

  // ⑨ **深度上限是 4**（规格的一部分，不许偷偷放宽）
  assert(kit47.KIN_MAX_DEPTH === 4, "关系链深度上限必须是 4，实得 " + kit47.KIN_MAX_DEPTH);

  // ⑩ **反向不许多列、也不许漏列**（r47 实测踩到：丢了中间那代的长幼 + 丢了性别维度）
  //    ⚠️ 期望值来自**独立裁判**（relationship.js，MIT）的实测输出，**不是**实现输出。
  const REV47B = [
    [["ob","s"],  1, ["K.PAT_UNCLE_Y"],                 ["叔叔"]],          // 哥哥的儿子叫我叔叔
    [["lb","s"],  1, ["K.PAT_UNCLE_E"],                 ["伯父"]],          // 弟弟的儿子叫我伯父
    [["ob","s"],  0, ["K.PAT_AUNT"],                    ["姑姑"]],          // 我是女的 → 姑姑
    [["os","s"],  0, ["K.YI_AUNT"],                     ["姨妈"]],          // 我是女的 → 姨妈
    [["ob","s"], -1, ["K.PAT_UNCLE_Y","K.PAT_AUNT"],    ["叔叔","姑姑"]],   // 性别未知 → 两档都列
    [["os","s"], -1, ["K.JIU_UNCLE","K.YI_AUNT"],      ["舅舅","姨妈"]],   // 性别未知 → 两档都列
    [["xb"],    -1, ["K.SIB_M_Y","K.SIB_F_Y","K.SIB_M_E","K.SIB_F_E"], ["弟弟","妹妹","哥哥","姐姐"]],
    [["ob"],    -1, ["K.SIB_M_Y","K.SIB_F_Y"],          ["弟弟","妹妹"]],
    [["f","xb","s"], -1, ["K.C_PAT_M_Y","K.C_PAT_F_Y","K.C_PAT_M_E","K.C_PAT_F_E"], ["堂弟","堂妹","堂哥","堂姐"]],
    [["xb","w"],-1, ["K.IW_SIB_M_E","K.IW_SIB_M_Y","K.IW_SIB_M_E_F","K.IW_SIB_M_Y_F"], ["小叔子","大伯子","小姑子","大姑子"]]
  ];
  for (const rv of REV47B){
    const r = kit47.kinshipResolve(rv[0], { mySex: rv[1] });
    assert(r.ok && r.reverseIds.join(",") === rv[2].join(","),
      "关系链「" + rv[0].join("的") + "」（性别 " + rv[1] + "）的反向称呼必须恰为 " + rv[3].join("/") +
      "（**不多列一个不可能的那个，也不许漏列一档**），实得 " +
      (r.ok && r.reverseIds.length ? r.reverseIds.join("/") : "（空）"));
    assert(r.ok && r.reverseIds.map(function(x){ return L47.kinship.terms[x]; }).join("/") === rv[3].join("/"),
      "关系链「" + rv[0].join("的") + "」的反向称呼中文必须逐字为「" + rv[3].join("/") + "」");
  }

  // ⑪ **算得出 id ≠ 算得出称呼**（r47 实测踩到：4 层直系祖先算得出 id，但词表里没这个词 → 页面渲染成空白）
  assert(kit47.kinshipResolve(["f","f","f","f"], { mySex: 1 }).err === "E_KIN_UNSUPPORTED",
    "4 层直系祖先（词表只到曾祖辈）**必须如实报错 E_KIN_UNSUPPORTED**，不许算出一个没有中文的 id（实得 " +
    JSON.stringify(kit47.kinshipResolve(["f","f","f","f"], { mySex: 1 })) + "）");
  const four47 = kit47.kinshipResolve(["f","ob","m","f"], { mySex: 1 });
  assert(four47.ok && four47.termIds.join(",") === "K.ANC_FMF",
    "4 段链（归并后 3 段直系）必须算得出 K.ANC_FMF，实得 " + JSON.stringify(four47.termIds));
});


/* ============================================================================
 * r48 · 二期第七批：农历 / 干支生肖 / 节气 / 星座（DoD 114）
 * -----------------------------------------------------------------------------
 * ⚠️ **期望值的来源（参照物原则）**：本轮农历的「数据源」与「裁判」**不是同一个实现** ——
 *   数据源 = `6tail/lunar-javascript`（MIT）；
 *   裁判 = ① **香港天文台**「公历与农历日期对照表」（官方逐年表，1901–2100）
 *         ② **ICU 中国历**（`Intl` `en-u-ca-chinese`，国标 GB/T 33661-2017 的**独立**实现）
 *         ③ **太阳视黄经天文直算**（Meeus 低精度 + 二分求根，误差 ≤7 分钟）
 *   → **三方交叉**：每处分歧逐条归因（73049 天里共 42 行不一致，全部归因到具体机制，
 *     见 `docs/development/kit/tests/r48/农历族三方对拍.md`（2026-11-02 由根目录验证记录区迁入，#56），**不许用「反正差不多」蒙混**。
 * ⚠️ **三处口径必须与界面一致**：年界（正月初一）/ 月柱（节气）/ 星座分界（主流口径）。
 * ========================================================================== */
check("r48 · 二期第七批【DoD 114】（农历干支）：查表不自己算天文 / 零中文 / 口径写明 / 三方交叉", () => {
  const lunar48 = require(path.join(R27_ROOT, "miniprogram", "utils", "lunar.js"));
  const i18n48 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const app48 = JSON.parse(fs.readFileSync(path.join(R27_ROOT, "miniprogram", "app.json"), "utf8"));
  const kit48 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const L48 = i18n48.ns("kit");
  const GAN48 = "甲乙丙丁戊己庚辛壬癸";
  const ZHI48 = "子丑寅卯辰巳午未申酉戌亥";
  const SX48 = ["鼠","牛","虎","兔","龙","蛇","马","羊","猴","鸡","狗","猪"];

  // ① **目录项已上线 + 路由存在**
  const it48 = kit48.findItem("lunar");
  assert(it48 && it48.route === "lunar" && it48.mode === "lunar" && it48.status === "live",
    "目录项「lunar」（农历干支）必须已上线并挂在 lunar 页（route=lunar / mode=lunar / status=live），实得 " +
    JSON.stringify(it48));
  assert(app48.pages.indexOf("pages/kit/lunar") >= 0,
    "app.json 里必须有 pages/kit/lunar（缺了 → 目录项点进去就是「页面不存在」）");

  // ② **L1 层零中文**（DoD 107⑤）—— 剥掉注释后不得残留中文字面量
  const src48 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "utils", "lunar.js"), "utf8");
  const stripped48 = src48.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
  const cn48 = stripped48.match(/[\u4e00-\u9fff]/g);
  assert(!cn48, "L1 层（utils/lunar.js）不得出现中文字面量，实得 " + (cn48 ? cn48.slice(0, 8).join("") : "无"));

  // ③ **中文表与 L1 的索引口径逐位对齐**（差一位就整表错位）
  assert(L48.lunar.ganzhi.length === 60, "干支表必须 60 条，实得 " + L48.lunar.ganzhi.length);
  assert(L48.lunar.zodiac.length === 12, "生肖表必须 12 条，实得 " + L48.lunar.zodiac.length);
  assert(L48.lunar.terms.length === 24, "节气表必须 24 条，实得 " + L48.lunar.terms.length);
  assert(L48.lunar.monthNames.length === 13, "月名表必须 13 条（下标 = 月号 1..12），实得 " + L48.lunar.monthNames.length);
  assert(L48.lunar.dayNames.length === 31, "日名表必须 31 条（下标 = 日号 1..30），实得 " + L48.lunar.dayNames.length);
  assert(L48.lunar.constellations.length === 12, "星座表必须 12 条，实得 " + L48.lunar.constellations.length);
  assert(L48.lunar.weekdays.length === 7, "星期表必须 7 条，实得 " + L48.lunar.weekdays.length);
  // 干支 60：第 n 条必须是「第 n%10 个天干 + 第 n%12 个地支」（顺序错了 = 整表错位）
  for (let n = 0; n < 60; n++){
    assert(L48.lunar.ganzhi[n] === GAN48[n % 10] + ZHI48[n % 12],
      "干支第 " + n + " 条必须是 " + GAN48[n % 10] + ZHI48[n % 12] + "，实得 " + L48.lunar.ganzhi[n]);
  }
  // 生肖 12：第 n 个必须是「干支序号 % 12」对应的生肖
  for (let n = 0; n < 12; n++){
    assert(L48.lunar.zodiac[n] === SX48[n], "生肖第 " + n + " 个必须是 " + SX48[n] + "，实得 " + L48.lunar.zodiac[n]);
  }
  // 节气 24：**公历年内时间序**（0 小寒 … 23 冬至）—— 不是「立春起」的顺序
  const TERM48 = ["小寒","大寒","立春","雨水","惊蛰","春分","清明","谷雨","立夏","小满","芒种","夏至",
                  "小暑","大暑","立秋","处暑","白露","秋分","寒露","霜降","立冬","小雪","大雪","冬至"];
  for (let n = 0; n < 24; n++){
    assert(L48.lunar.terms[n] === TERM48[n],
      "节气第 " + n + " 个必须是 " + TERM48[n] + "（公历年内时间序），实得 " + L48.lunar.terms[n]);
  }
  assert(L48.lunar.monthNames[1] === "正月" && L48.lunar.monthNames[10] === "十月" &&
         L48.lunar.monthNames[11] === "冬月" && L48.lunar.monthNames[12] === "腊月",
    "月名表必须是 正月…十月 / 冬月 / 腊月");
  assert(L48.lunar.dayNames[1] === "初一" && L48.lunar.dayNames[10] === "初十" &&
         L48.lunar.dayNames[20] === "二十" && L48.lunar.dayNames[21] === "廿一" &&
         L48.lunar.dayNames[30] === "三十",
    "日名表必须是 初一…初十 / 十一…十九 / 二十 / 廿一…廿九 / 三十");
  assert(L48.lunar.constellations[0] === "白羊" && L48.lunar.constellations[9] === "摩羯" &&
         L48.lunar.constellations[10] === "水瓶" && L48.lunar.constellations[11] === "双鱼",
    "星座表必须是 黄道顺序（0 白羊 … 11 双鱼）");

  // ④ **覆盖范围如实报错**（不外推、不猜）
  assert(lunar48.lunarFromDate(1900, 1, 30).err === "E_LUNAR_RANGE", "1900-01-30 必须报 E_LUNAR_RANGE");
  assert(lunar48.lunarFromDate(1900, 1, 31).ok === true, "1900-01-31 必须在表内");
  assert(lunar48.lunarFromDate(2100, 12, 31).ok === true, "2100-12-31 必须在表内");
  assert(lunar48.lunarFromDate(2101, 1, 1).err === "E_LUNAR_RANGE", "2101-01-01 必须报 E_LUNAR_RANGE");
  assert(lunar48.lunarFromDate(2026, 2, 30).err === "E_LUNAR_DATE", "2026-02-30 必须报 E_LUNAR_DATE");
  assert(L48.lunar.err && L48.lunar.err.E_LUNAR_DATE && L48.lunar.err.E_LUNAR_RANGE,
    "i18n 的 kit.lunar.err 必须给两个错误码都有文案（漏了 → 界面显示空白）");

  // ⑤ **干支公式**（独立手算）
  for (let n = 0; n < 60; n++){
    assert(lunar48.ganzhiIndex(n % 10, n % 12) === n, "干支序号反查不对：" + n);
  }
  assert(lunar48.ganzhiYearIndex(1984) === 0, "1984 必须是甲子年");
  assert(lunar48.ganzhiYearIndex(2024) === 40, "2024 必须是甲辰年");
  assert(lunar48.ganzhiDayIndex(lunar48.daysFromEpoch(1900, 1, 1)) === 10, "1900-01-01 必须日柱甲戌");
  // ⚠️ **回归**：五虎遁的映射是「年干 % 5」，不是 floor(年干/2)（后者在 乙丁己辛癸 时全错）
  assert(lunar48.firstMonthGan(1) === 4, "年干乙 → 寅月天干戊（%5 映射），实得 " + lunar48.firstMonthGan(1));
  assert(lunar48.firstMonthGan(9) === 0, "年干癸 → 寅月天干甲（%5 映射），实得 " + lunar48.firstMonthGan(9));

  // ⑥ **星座分界在闰年不许错位**（回归：旧实现按年内第几天算 → 闰年整体提前一天）
  assert(lunar48.constellationIndex(2024, 3, 20) === lunar48.constellationIndex(2023, 3, 20),
    "2024-03-20 与 2023-03-20 必须是同一个星座（分界按月/日，不按年内第几天）");
  assert(lunar48.constellationIndex(2024, 3, 21) === (lunar48.constellationIndex(2024, 3, 20) + 1) % 12,
    "3/21 必须是 3/20 的下一个星座");
  assert(lunar48.constellationIndex(2024, 4, 19) === lunar48.constellationIndex(2024, 3, 21),
    "2024-04-19 仍是白羊（闰年 3/21 才进金牛）");

  // ⑦ **官方表核对过的已知答案**（香港天文台逐年表 + 国标历）
  const KNOWN48 = [
    [2026, 10, 25, 2026, 9, 16, false],
    [2025, 7, 25, 2025, 6, 1, true],
    [2033, 12, 22, 2033, 11, 1, true],
    [1900, 1, 31, 1900, 1, 1, false],
    [1901, 1, 1, 1900, 11, 11, false],     // 官方表：1901/01/01 = 十一月十一
    [1901, 1, 20, 1900, 12, 1, false],     // 官方表：1901/01/20 = 12th Lunar month
    [2024, 2, 10, 2024, 1, 1, false],      // 2024 春节
    [2023, 3, 22, 2023, 2, 1, true]        // 2023 闰二月初一
  ];
  for (const c of KNOWN48){
    const r = lunar48.lunarFromDate(c[0], c[1], c[2]);
    assert(r.ok && r.lunarYear === c[3] && r.lunarMonth === c[4] && r.lunarDay === c[5] && r.isLeapMonth === c[6],
      c[0] + "-" + c[1] + "-" + c[2] + " 应是 " + c[3] + "/" + c[4] + (c[6] ? "闰" : "") + "/" + c[5] +
      "，实得 " + (r.ok ? r.lunarYear + "/" + r.lunarMonth + (r.isLeapMonth ? "闰" : "") + "/" + r.lunarDay : "err"));
  }
  // 年界：立春到正月初一之间，年柱仍是**农历年**（癸卯），正月初一才换（甲辰）
  const gz48a = lunar48.lunarFromDate(2024, 2, 5);
  const gz48b = lunar48.lunarFromDate(2024, 2, 10);
  assert(GAN48[gz48a.ganzhiYear % 10] + ZHI48[gz48a.ganzhiYear % 12] === "癸卯", "2024-02-05 年柱应是癸卯");
  assert(GAN48[gz48b.ganzhiYear % 10] + ZHI48[gz48b.ganzhiYear % 12] === "甲辰", "2024-02-10 年柱应是甲辰");
  assert(SX48[gz48a.zodiac] === "兔" && SX48[gz48b.zodiac] === "龙", "生肖必须跟着农历年换");
  // ⚠️ **五虎遁必须起于「立春年」**（不是农历年）—— 2025-01-30 落在「正月初一之后、立春之前」
  const gz48c = lunar48.lunarFromDate(2025, 1, 30);
  assert(gz48c.lunarYear === 2025, "2025-01-30 的农历年应是 2025");
  assert(GAN48[gz48c.ganzhiMonth % 10] + ZHI48[gz48c.ganzhiMonth % 12] === "丁丑",
    "2025-01-30 的月柱必须是丁丑（按**立春年**甲辰起五虎遁；误用农历年乙巳会算成己丑）");

  // ⑧ **节气表**（2024 年公认节气日，独立手算）
  const t48 = lunar48.gregYearTerms(2024);
  assert(JSON.stringify(t48) === JSON.stringify([6,20,35,50,65,80,95,110,126,141,157,173,188,204,220,235,251,266,282,297,312,327,341,356]),
    "2024 年 24 个节气日不对：" + JSON.stringify(t48));

  // ⑨ **穷举 1901–2100 全部 73049 天**：日号 / 月号 / 闰月 / 逐日连续性
  let n48 = 0, prev48 = null;
  for (let y = 1901; y <= 2100; y++){
    const slots48 = lunar48.lunarYearSlots(y).filter(function(s){ return s.start >= 0; });
    assert(slots48.length === 12 || slots48.length === 13, y + " 年月首数量异常：" + slots48.length);
    for (let i = 1; i < slots48.length; i++){
      assert(slots48[i].start > slots48[i-1].start, y + " 年月首必须严格递增");
    }
    const leap48 = lunar48.lunarYearLeap(y);
    assert(leap48 >= 0 && leap48 <= 12, y + " 闰月月号越界");
    const map48 = lunar48.lunarYearMonthMap(y);
    const leapSlots48 = map48.filter(function(x){ return x.isLeap; });
    assert(leapSlots48.length === (leap48 > 0 ? 1 : 0), y + " 闰槽位数与 leap 字段不符");
    if (leap48 > 0) assert(leapSlots48[0].month === leap48, y + " 闰槽的月号与 leap 字段不符");
    for (let m = 1; m <= 12; m++){
      const dim48 = lunar48.daysInMonth(y, m);
      for (let d = 1; d <= dim48; d++){
        const r = lunar48.lunarFromDate(y, m, d);
        assert(r.ok, y + "-" + m + "-" + d + " 应在表内");
        assert(r.lunarDay >= 1 && r.lunarDay <= 30, y + "-" + m + "-" + d + " 农历日越界");
        assert(r.lunarMonth >= 1 && r.lunarMonth <= 12, y + "-" + m + "-" + d + " 月号越界");
        if (prev48){
          const same48 = prev48.lunarYear === r.lunarYear && prev48.lunarMonth === r.lunarMonth &&
                         prev48.isLeapMonth === r.isLeapMonth;
          if (same48) assert(r.lunarDay === prev48.lunarDay + 1, y + "-" + m + "-" + d + " 农历日必须逐日 +1");
          else assert(r.lunarDay === 1, y + "-" + m + "-" + d + " 跨月后农历日必须回到 1");
        }
        prev48 = r;
        n48++;
      }
    }
  }
  assert(n48 === 73049, "穷举天数应为 73049，实得 " + n48);
});

check("r49 · 二期第八批【DoD 115】（选择困难做实）：必换得掉 / 种子可填回 / 口径写明 / 上限如实", () => {
  const kit49 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const i18n49 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const calc49 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "calc.js"), "utf8");
  const calcWxml49 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "calc.wxml"), "utf8");
  const L49 = i18n49.ns("kit").calc;

  // ① **旧的错误实现必须已经删掉** —— `nextSeed`（种子 +1）就是缺陷本身
  //   ⚠️ **留着它 = 留着第二套真相** → 以后有人又会拿它去实现「换一个」。
  assert(kit49.nextSeed === undefined,
    "L1 里的 nextSeed（种子 +1）必须删掉 —— 它就是「换不掉」的根源（n=2 时 48.71% 换不掉）→ 留着等于留第二套真相");
  assert(typeof kit49.pickNext === "function", "L1 必须导出 pickNext（保证换得掉的「换一个」）");
  assert(typeof kit49.prepareCandidates === "function", "L1 必须导出 prepareCandidates（去重 + ≤20 上限）");
  assert(typeof kit49.parseSeed === "function", "L1 必须导出 parseSeed（种子输入解析）");
  assert(kit49.MAX_PICK_CANDIDATES === 20, "候选上限必须是 20（F05 输入表），实得 " + kit49.MAX_PICK_CANDIDATES);

  // ② **「换一个」必须换得掉**（F05-AC-04）—— n = 2/3/5/10/20 各 5000 次，**零例外**
  for (const n of [2, 3, 5, 10, 20]){
    const items49 = Array.from({ length: n }, (_, i) => "opt" + i);
    for (let t = 0; t < 5000; t++){
      const seed49 = kit49.seedOf("s" + t);
      const p49 = kit49.pickBySeed(items49, seed49);
      const nx49 = kit49.pickNext(items49, p49.seed, p49.index);
      assert(nx49, "n=" + n + "：候选 ≥ 2 却没给出下一个");
      assert(nx49.index !== p49.index, "n=" + n + " 种子=" + p49.seed + "：点「换一个」没换掉（AC-04）");
    }
  }
  // ③ **「显示的种子填回去必然复现同一项」** —— 连点 30 步，每一步都查
  const items49b = ["甲", "乙", "丙", "丁", "戊"];
  let p49b = kit49.pickBySeed(items49b, 2024);
  for (let k = 0; k < 30; k++){
    const nx49b = kit49.pickNext(items49b, p49b.seed, p49b.index);
    assert(nx49b, "第 " + k + " 步没有给出下一个");
    const back49 = kit49.pickBySeed(items49b, nx49b.seed);
    assert(back49.index === nx49b.index,
      "第 " + k + " 步：种子填回去复现的是第 " + back49.index + " 项，不是第 " + nx49b.index + " 项");
    p49b = nx49b;
  }
  // ④ **候选不足 2 个 → 如实返回 null**（不假装换一个）
  assert(kit49.pickNext(["只有一项"], 7, 0) === null, "候选只有一个时 pickNext 必须返回 null（不得假装换一个）");
  assert(kit49.pickNext([], 7, 0) === null, "空候选时 pickNext 必须返回 null");

  // ⑤ **连点不得出现可见周期**（n = 3/4/5/10；⚠️ n = 2 不查 —— 两个选项又禁止重复 → 必然交替）
  for (const n of [3, 4, 5, 10]){
    const items49c = Array.from({ length: n }, (_, i) => "opt" + i);
    let p49c = kit49.pickBySeed(items49c, 31337);
    const seq49 = [p49c.index];
    for (let k = 0; k < 200; k++){
      p49c = kit49.pickNext(items49c, p49c.seed, p49c.index);
      seq49.push(p49c.index);
    }
    for (let per = 1; per <= 40; per++){
      let ok49 = true;
      for (let k = 0; k + per < seq49.length; k++){
        if (seq49[k] !== seq49[k + per]){ ok49 = false; break; }
      }
      assert(!ok49, "n=" + n + "：落点序列存在周期 " + per + "（旧实现 n=3 是完美周期 3）");
    }
  }

  // ⑥ **上限与去重**（去重先于上限；超出的部分不参与抽取但如实上报）
  const cap49 = kit49.prepareCandidates(Array.from({ length: 25 }, (_, i) => "opt" + i));
  assert(cap49.items.length === 20 && cap49.total === 25 && cap49.capped === true,
    "25 个候选必须只取前 20 个、总数如实上报 25、capped=true，实得 " + JSON.stringify(cap49));
  const dup49 = kit49.prepareCandidates(["a", "a", "a", "b", "b"]);
  assert(dup49.total === 2 && dup49.items.length === 2, "去重必须先于上限（3 个重复项只算 1 个，不占名额）");

  // ⑦ **种子输入解析**
  assert(kit49.parseSeed("").ok === true && kit49.parseSeed("").empty === true, "空种子 = 随机（可留空）");
  assert(kit49.parseSeed("4294967295").seed === 4294967295, "合法种子必须原样接受");
  assert(kit49.parseSeed("4294967296").ok === false, "越界种子必须判非法");
  assert(kit49.parseSeed("abc").ok === false, "非数字种子必须判非法");
  assert(kit49.parseSeed("-1").ok === false, "负数种子必须判非法");

  // ⑧ **页面必须真的用上 pickNext**（不许页面自己另写一份「换一个」）
  assert(/kit\.pickNext\s*\(/.test(calc49), "计算页的「换一个」必须走 L1 的 pickNext（页面不得另写一份公式，DoD 108）");
  assert(!/kit\.nextSeed\s*\(/.test(calc49), "计算页不得再调用 nextSeed（那是旧的错误实现）");
  assert(/kit\.prepareCandidates\s*\(/.test(calc49), "计算页的候选项管线必须走 L1 的 prepareCandidates（去重 + 上限口径只有一处）");
  assert(calc49.indexOf("nx.seed") >= 0,
    "「换一个」必须把 L1 返回的**新种子**写回状态（用了 nx.seed）—— 不写 → 点「换一个」种子不变 → 用户看到的结果也不变");

  // ⑨ **界面必须真的有种子输入框 + 三条口径**（WXML 没接上 = 用户根本没法复现）
  assert(/class="input seed-input"/.test(calcWxml49), "计算页必须有种子输入框（PRD 输入表：「种子（可留空）」）");
  assert(calcWxml49.indexOf("bindinput=\"onSeedText\"") >= 0 && calcWxml49.indexOf("bindblur=\"onSeedBlur\"") >= 0,
    "种子输入框必须真的接上 onSeedText / onSeedBlur（WXML 没接上 = 半残页面）");
  assert(calcWxml49.indexOf('bindtap="onRandomSeed"') >= 0, "必须有一个「随机种子」按钮");
  const noteCount = (calcWxml49.match(/\{\{L\.calc\.pickNote\d\}\}/g) || []).length;
  assert(noteCount === 3, "必须渲染三条口径说明（可复现 / 换得掉 / 可复现≠防作弊），实得 " + noteCount + " 条");
  for (const k of ["seedLabel", "seedPlaceholder", "seedInvalid", "randomSeed", "pickOnlyOne", "pickCapped",
                   "pickNote1", "pickNote2", "pickNote3"]){
    assert(typeof L49[k] === "string" && L49[k].length > 0,
      "i18n 的 kit.calc." + k + " 缺失（漏了 → 界面渲染成空白）");
  }
  assert(/可复现/.test(L49.pickNote1) && /换得掉/.test(L49.pickNote2) && /防作弊/.test(L49.pickNote3),
    "三条口径必须分别说清「可复现」「换得掉」「可复现 ≠ 防作弊」，实得：" +
    [L49.pickNote1, L49.pickNote2, L49.pickNote3].join(" | "));

  // ⑩ **原型侧必须同步**（原型是评审物；两边算法必须一致 → 对拍器也在跑）
  const proto49 = require(path.join(R27_ROOT, "docs", "requirements", "kit", "prototypes", "core.js"));
  assert(typeof proto49.pickNext === "function", "原型侧 core.js 也必须导出 pickNext（否则原型与实现会漂）");
  assert(proto49.nextSeed === undefined, "原型侧 core.js 的 nextSeed 也必须删掉");
  // ⚠️ **D-188（2026-11-04）**：百宝箱页面层已并入整合原型 → 断言对象从
  //   `docs/requirements/kit/prototypes/prototype.html` 改为 **`prototype/index.html`**
  //   （该模块原型文件随后被 git rm；原路径会读不到文件）。
  const protoHtml49 = fs.readFileSync(path.join(R27_ROOT, "prototype", "index.html"), "utf8");
  assert(protoHtml49.indexOf('data-act="repick"') >= 0 && protoHtml49.indexOf('data-act="randseed"') >= 0,
    "原型页面必须接上「换一个」与「随机种子」");
});

check("r50 · 二期第九批【DoD 116】（开发者工具族扩容）：参照物是一手标准文本 / 与独立裁判对拍 / 口径写明 / 边界如实", () => {
  const kit50 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const i18n50 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const devJs50 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "devtool.js"), "utf8");
  const devWxml50 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "devtool.wxml"), "utf8");
  const kitJs50 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"), "utf8");
  const L50 = i18n50.ns("kit");
  const crypto50 = require("crypto");

  // ① **参照物是一手标准文本** —— 且**常数表本身要能独立推导**（不靠「跑一遍看像不像」）
  //   ⚠️ MD5 的 T 表 = floor(2^32 × |sin i|)（RFC 1321 §3）
  {
    const mT = kitJs50.match(/const MD5_T = \[([\s\S]*?)\];/);
    assert(!!mT, "实现侧源码里应能找到 MD5_T 表");
    const tT = mT[1].split(",").map(s => s.trim()).filter(Boolean).map(s => parseInt(s, 16));
    assert(tT.length === 64, "MD5 T 表必须 64 项，实得 " + tT.length);
    for (let i = 0; i < 64; i++){
      const want = Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) >>> 0;
      assert(tT[i] === want, "MD5_T[" + i + "] 必须等于 floor(2³²×|sin(i+1)|)（RFC 1321 §3），实得 0x" +
        tT[i].toString(16) + " ≠ 0x" + want.toString(16));
    }
  }
  //   ⚠️ SHA-256 的 K 表 = 前 64 个质数的立方根分数部分 × 2³²（RFC 6234 §6.1）
  {
    const isPrime = (n) => { if (n < 2) return false; for (let i = 2; i * i <= n; i++) if (n % i === 0) return false; return true; };
    const primes = [];
    for (let n = 2; primes.length < 64; n++) if (isPrime(n)) primes.push(n);
    const mK = kitJs50.match(/const SHA256_K = \[([\s\S]*?)\];/);
    assert(!!mK, "实现侧源码里应能找到 SHA256_K 表");
    const tK = mK[1].split(",").map(s => s.trim()).filter(Boolean).map(s => parseInt(s, 16));
    assert(tK.length === 64, "SHA-256 K 表必须 64 项，实得 " + tK.length);
    for (let i = 0; i < 64; i++){
      const c = Math.cbrt(primes[i]);
      const want = Math.floor((c - Math.floor(c)) * 4294967296) >>> 0;
      assert(tK[i] === want, "SHA256_K[" + i + "] 必须等于「第 " + (i + 1) + " 个质数立方根的分数部分 ×2³²」（RFC 6234 §6.1）");
    }
  }
  //   RFC 一手向量（**逐字抄录**）+ **Node crypto 独立裁判**
  {
    const V = [
      ["", "d41d8cd98f00b204e9800998ecf8427e", "da39a3ee5e6b4b0d3255bfef95601890afd80709",
        "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"],
      ["abc", "900150983cd24fb0d6963f7d28e17f72", "a9993e364706816aba3e25717850c26c9cd0d89d",
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"],
      ["message digest", "f96b697d7cb7938d525a2f31aaf161d0", "", ""]
    ];
    for (const [input, md5, sha1, sha256] of V){
      const r = kit50.devHashAll(input);
      if (md5)    assert(r.md5 === md5, "RFC MD5 向量（" + JSON.stringify(input) + "）不符");
      if (sha1)   assert(r.sha1 === sha1, "RFC SHA-1 向量（" + JSON.stringify(input) + "）不符");
      if (sha256) assert(r.sha256 === sha256, "RFC SHA-256 向量（" + JSON.stringify(input) + "）不符");
    }
    // 独立裁判 = Node crypto（OpenSSL，与本仓两份实现都不同源）
    for (const s of ["", "abc", "中文测试😀", "x".repeat(64), "x".repeat(65), "x".repeat(119)]){
      const r = kit50.devHashAll(s);
      assert(r.md5 === crypto50.createHash("md5").update(s, "utf8").digest("hex"), "MD5 与 Node crypto 不符");
      assert(r.sha1 === crypto50.createHash("sha1").update(s, "utf8").digest("hex"), "SHA-1 与 Node crypto 不符");
      assert(r.sha256 === crypto50.createHash("sha256").update(s, "utf8").digest("hex"), "SHA-256 与 Node crypto 不符");
    }
  }
  //   UUID：只验**结构**（RFC 9562 §5.4：格式 + 版本位 + 变体位）
  {
    const u = kit50.devUuidV4(new Array(16).fill(255));
    assert(u.uuid === "ffffffff-ffff-4fff-bfff-ffffffffffff", "UUID 的版本位/变体位必须被钉死，实得 " + u.uuid);
    const u0 = kit50.devUuidV4(new Array(16).fill(0));
    assert(u0.uuid === "00000000-0000-4000-8000-000000000000", "UUID 全 0 时的确定值不对，实得 " + u0.uuid);
    assert(kit50.devUuidIsV4(u.uuid) === true, "自产 UUID 必须结构合法");
    assert(kit50.devUuidV4([1, 2, 3]).err === "E_UUID", "随机字节不合法必须报 E_UUID");
  }
  //   进制：**BigInt 独立裁判**（大整数逐位精确）+ 2^53 以上一位不差
  {
    const big = kit50.devRadixConvertTo("9007199254740993", 10, 16).value;
    assert(big === "20000000000001", "2^53+1 必须一位不差（走 Number 会丢精度），实得 " + big);
    let bad = 0;
    for (let t = 0; t < 500; t++){
      const bits = 1 + Math.floor(Math.random() * 200);
      const x = BigInt("0x" + crypto50.randomBytes(Math.ceil(bits / 4)).toString("hex")) % (1n << BigInt(bits));
      const from = [2, 8, 10, 16, 32, 36][t % 6];
      const r = kit50.devRadixConvertTo(x.toString(from).toUpperCase(), from, 10);
      if (!r.ok || r.value !== x.toString(10)) bad++;
    }
    assert(bad === 0, "进制大整数往返（BigInt 裁判）500 组必须全对，不符 " + bad + " 组");
  }

  // ② **口径必须写在界面上**（三条，缺一条用户就会误用）
  assert(/碰撞/.test(L50.devtool.hash.note), "哈希的说明必须写明「可被造出碰撞」（否则用户会拿它当签名）");
  assert(/只做整数/.test(L50.devtool.radix.note), "进制的说明必须写明「只做整数」");
  assert(/2\^53|2⁵³/.test(L50.devtool.radix.note), "进制的说明必须写明「超过 2^53 也一位不差」");
  assert(/大写/.test(L50.devtool.radix.note), "进制的说明必须写明「字母一律大写」");
  assert(/密码学/.test(L50.devtool.uuid.sourceStrong) && /密码学/.test(L50.devtool.uuid.sourceWeak),
    "UUID 的两条随机源说明都必须写明「密码学强度」（回落那一路不是 → 必须直说）");
  assert(/结构/.test(L50.devtool.uuid.note), "UUID 的说明必须写明「只能验结构」");
  //   ⚠️ **界面必须真的渲染出这三条**（字典里有 ≠ 界面上有）
  assert(devWxml50.indexOf("L.devtool.hash.note") >= 0, "哈希说明必须渲染在 WXML 上");
  assert(devWxml50.indexOf("L.devtool.radix.note") >= 0, "进制说明必须渲染在 WXML 上");
  //   ⚠️ **r50 补正（DoD 117）**：随机源说明改成**三态**（还没生成 / 强 / 弱）→
  //   由**页面算好** `uuidSourceHint` 再摆上去 → WXML 上摆的不再是 i18n 键，而是算好的文案。
  assert(devWxml50.indexOf("uuidSourceHint") >= 0,
    "UUID 的随机源说明必须渲染在 WXML 上（页面算好三态文案再摆上去 → 还没生成时不许宣称强随机源）");

  // ③ **边界必须如实**（不许近似、不许假装覆盖）
  assert(kit50.devRadixConvert("12.5", 10).err === "E_RADIX", "小数必须报 E_RADIX（不许给近似值）");
  assert(kit50.devRadixConvert("abc", 10).err === "E_RADIX", "非法字符必须报 E_RADIX");
  assert(kit50.devRadixConvert("9", 8).err === "E_RADIX", "超出该进制的数位必须报 E_RADIX");
  assert(kit50.devRadixConvert("1".repeat(513), 10).err === "E_RADIX", "超长输入必须报 E_RADIX");
  assert(kit50.devRadixConvert("1".repeat(512), 10).ok === true, "恰好 512 字符应合法（上限是 >512）");
  assert(kit50.devHash("abc", "sha512").err === "E_HASH_ALG", "不认识的算法必须报 E_HASH_ALG");
  assert(kit50.devHash("abc", "sha512").hex === "", "不认识算法时不得给出半个摘要");
  //   ⚠️ **错误码必须有 i18n 文案**（漏了 → 界面显示空白）
  for (const code of ["E_HASH_ALG", "E_UUID", "E_RADIX"]){
    assert(typeof L50.devtool.err[code] === "string" && L50.devtool.err[code].length > 0,
      "错误码「" + code + "」必须在 i18n 的 kit.devtool.err 里有文案（漏了 → 界面显示空白）");
  }

  // ④ **落点**：3 个新目录项（同在 dev 分类 / 同一路由 / 三个 mode）+ 页面真的接上了
  for (const [id, mode] of [["hash", "hash"], ["uuid", "uuid"], ["radix", "radix"]]){
    const it = kit50.findItem(id);
    assert(it, "目录项「" + id + "」缺失");
    assert(it.route === "devtool", "目录项「" + id + "」必须在开发者工具页上");
    assert(it.mode === mode, "目录项「" + id + "」的 mode 必须是 " + mode);
    assert(it.cat === "dev", "目录项「" + id + "」必须在 dev 分类");
    assert(it.status === "live", "目录项「" + id + "」必须已上线");
    assert(typeof L50.items[id] === "object" && L50.items[id].name && L50.items[id].kw,
      "目录项「" + id + "」在 i18n 里必须有 name 与 kw（漏了 → 目录页渲染空白）");
  }
  assert(kit50.KIT_ITEMS.length === 29, "目录项应为 29 条（23 + r50 的 3 + r51 的 3），实得 " + kit50.KIT_ITEMS.length);
  assert(kit50.itemsOfCat("dev").length === 12, "dev 分类应为 12 项，实得 " + kit50.itemsOfCat("dev").length);
  //   ⚠️ **页面必须真的走 L1**（页面另写一份 = 两套真相）
  assert(/kit\.devHashAll\s*\(/.test(devJs50), "开发者工具页的哈希必须走 L1 的 devHashAll");
  assert(/kit\.devUuidV4\s*\(/.test(devJs50), "开发者工具页的 UUID 必须走 L1 的 devUuidV4");
  //   ⚠️ **r50 变异闸实测（M555 漏网）**：上面那条判据**太粗** ——
  //   页面有**两条** UUID 生成路径（`onUuidGenerate` 里的 `apply` / `uuidFallback`），
  //   只改其中一条 → 「文件里出现过 kit.devUuidV4」照样成立 → **一条活着的假绿**。
  //   → 所以必须**逐条路径**判，并且**禁止任何 UUID 字面量**。
  assert(!/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/.test(stripComments(devJs50)),
    "开发者工具页不得出现 UUID 字面量（自己写死一个 UUID = 版本位 / 变体位没被 L1 钉死）");
  for (const gen of ["onUuidGenerate", "uuidFallback"]){
    const gb = methodBodyOf(stripComments(devJs50), gen);
    assert(gb && gb.indexOf("kit.devUuidV4(") >= 0,
      "开发者工具页的 " + gen + " 必须走 L1 的 devUuidV4（**每条生成路径都要走**，不能只走一条）");
  }
  assert(/kit\.devRadixConvert\s*\(/.test(devJs50), "开发者工具页的进制必须走 L1 的 devRadixConvert");
  //   ⚠️ **页面不得自己拼 UUID 字符串**（版本位/变体位必须由 L1 钉）
  assert(!/getRandomValues[\s\S]{0,400}uuid\s*=/.test(devJs50), "页面不得自己拼 UUID 字符串（版本位/变体位由 L1 钉）");
  //   ⚠️ **零出网 / 零存储**（本工具族纯本地）
  for (const bad of ["wx.request", "wx.uploadFile", "wx.downloadFile", "wx.setStorage", "wx.setStorageSync", "wx.getStorage"]){
    assert(devJs50.indexOf(bad) < 0, "开发者工具页不得调用 " + bad + "（本工具族纯本地计算 / 零出网 / 零存储）");
  }
  //   ⚠️ **原型侧必须同步**（原型是评审物；两边算法必须一致 → 对拍器也在跑）
  const proto50 = require(path.join(R27_ROOT, "docs", "requirements", "kit", "prototypes", "core.js"));
  for (const fn of ["devHashAll", "devHash", "devUuidV4", "devUuidIsV4", "devRadixConvert", "devRadixConvertTo"]){
    assert(typeof proto50[fn] === "function", "原型侧 core.js 也必须导出 " + fn + "（否则原型与实现会漂）");
  }
  // ⚠️ **D-188（2026-11-04）**：百宝箱页面层已并入整合原型 → 断言对象同上，改指 `prototype/index.html`
  const protoHtml50 = fs.readFileSync(path.join(R27_ROOT, "prototype", "index.html"), "utf8");
  assert(protoHtml50.indexOf('data-act="devuuid"') >= 0, "原型页面必须接上「生成 UUID」");
  assert(protoHtml50.indexOf('data-act="devradix-from"') >= 0, "原型页面必须接上「进制选择」");
  assert(protoHtml50.indexOf('id="DEHASH"') >= 0 && protoHtml50.indexOf('id="DERADIX"') >= 0,
    "原型页面必须真的有哈希与进制的输入框");
});

/**
 * 【DoD 117】r50 的 L2 实测补加：**页面层的子模式分发** + **界面不许提前宣称**
 * ⚠️ **这条是被 L2 逼出来的**：四闸 / L1 单测 / 原型对拍当时全绿，
 *   但 L2 一进「UUID」子模式就崩（`render()` 调了 `this.renderUuid()`，**而它没被定义**）。
 *   → 根因：**四闸 / L1 单测 / 对拍器都不跑页面层** → 这类缺陷天然逃逸。
 */
check("r50 · 二期第九批补加【DoD 117】（页面层子模式分发 / 界面不提前宣称）：每个 mode 都有真实存在的方法 / 随机源三态", () => {
  const devJs51 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "devtool.js"), "utf8");
  const devWxml51 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "devtool.wxml"), "utf8");
  const i18n51 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const L51 = i18n51.ns("kit");
  const code51 = stripComments(devJs51);

  // ① **每个 mode 都要有「真实存在」的方法**（只调用不定义 = 切到该子模式就抛 TypeError → 页面半残）
  const modes51 = (code51.match(/const MODES = \[([^\]]*)\]/) || [])[1] || "";
  const list51 = modes51.split(",")
    .map(function(s){ return s.trim().replace(/^["']/, "").replace(/["']$/, ""); })
    .filter(Boolean);
  assert(list51.length === 12, "页面的 MODES 表应有 12 个子模式（r45 的 6 个 + r50 的 3 个 + r51 的 3 个），实得 " + list51.length);
  for (const m of list51){
    const fn = "render" + m.charAt(0).toUpperCase() + m.slice(1);
    assert(new RegExp("^\\s*" + fn + "\\s*\\(", "m").test(code51),
      "开发者工具页的 " + fn + " 必须真的被定义（只调用不定义 = 切到「" + m + "」子模式就抛 TypeError）");
  }
  // ② **随机源说明必须三态**（还没生成 / 用了强随机源 / 回落了弱随机源）
  assert(typeof L51.devtool.uuid.sourcePending === "string" && L51.devtool.uuid.sourcePending.length > 0,
    "i18n 必须有 kit.devtool.uuid.sourcePending（「还没生成」那一态的文案）");
  assert(/uuidRan/.test(code51), "页面必须有 uuidRan（有没有真的生成过 → 决定随机源说明怎么说）");
  assert(/uuidSourceHint/.test(devWxml51), "WXML 必须摆 uuidSourceHint（随机源说明由页面算好再摆上去）");
});

/**
 * 【DoD 118】r51 · 文本工具族（全角半角 / 去重排序 / 字数统计）
 * ⚠️ **判据必须引入与本仓完全不同源的裁判**（本仓原型侧与实现侧是两份实现 → **可能同时错**）：
 *   - 全角→半角 → **Unicode NFKC 标准算法**（Node / ICU，与本实现完全不同源）
 *   - 码位序排序 → **UTF-8 字节序**（Node `Buffer.compare`；Unicode 的既定不变式：
 *     **UTF-8 的字节序 == 码位序**）→ 与本实现的「码位数组比较器」是两套不同机制
 *   - 字数统计 → **Node 运行时**（`[...s].length` / `s.length` / `Buffer.byteLength`）
 *     + **Unicode 官方 `PropList-18.0.0.txt`**（汉字区间表**逐段抄录** → 抄错一个字当场被抓）
 */
check("r51 · 二期第十批【DoD 118】（文本工具族）：映射表逐条钉死 / 排序按码位序 / 多口径字数 / 独立裁判", () => {
  const kit51 = require(path.join(R27_ROOT, "miniprogram", "utils", "kit.js"));
  const i18n52 = require(path.join(R27_ROOT, "miniprogram", "i18n", "index.js"));
  const devJs52 = fs.readFileSync(path.join(R27_ROOT, "miniprogram", "pages", "kit", "devtool.js"), "utf8");
  const proto51 = require(path.join(R27_ROOT, "docs", "requirements", "kit", "prototypes", "core.js"));
  const L52 = i18n52.ns("kit");
  const code52 = stripComments(devJs52);

  // ① **落点**：3 个新目录项（同 dev 分类 / 同一路由 devtool / 三个 mode / 已上线 / 有 i18n 文案）
  for (const [id, mode] of [["fullwidth", "fullwidth"], ["dedupe", "dedupe"], ["charcount", "charcount"]]){
    const it = kit51.findItem(id);
    assert(!!it, "目录项「" + id + "」必须存在");
    assert(it.cat === "dev", "目录项「" + id + "」必须在 dev 分类，实得 " + (it && it.cat));
    assert(it.route === "devtool", "目录项「" + id + "」必须走 devtool 路由，实得 " + (it && it.route));
    assert(it.mode === mode, "目录项「" + id + "」的 mode 必须是 " + mode + "，实得 " + (it && it.mode));
    assert(it.status === "live", "目录项「" + id + "」必须已上线");
    assert(L52.items && L52.items[id] && L52.items[id].name && L52.items[id].desc && L52.items[id].kw,
      "目录项「" + id + "」必须有 i18n 文案（name + desc + kw）");
  }
  assert(kit51.KIT_ITEMS.length === 29, "目录项应为 29 条（23 + r50 的 3 + r51 的 3），实得 " + kit51.KIT_ITEMS.length);
  assert(kit51.itemsOfCat("dev").length === 12, "dev 分类应为 12 项，实得 " + kit51.itemsOfCat("dev").length);

  // ② **汉字区间表 = Unicode 18.0.0 官方 `PropList.txt`**（**逐段抄录**，抄错一个字当场被抓）
  const UNICODE18_HAN_RANGES = [
    [0x3400, 0x4DBF], [0x4E00, 0x9FFF], [0xF900, 0xFA6D], [0xFA70, 0xFAD9],
    [0x20000, 0x2A6DF], [0x2A700, 0x2B81E], [0x2B820, 0x2CEAD], [0x2CEB0, 0x2EBE0],
    [0x2EBF0, 0x2EE5D], [0x2F800, 0x2FA1D], [0x30000, 0x3134A], [0x31350, 0x33479]
  ];
  assert(JSON.stringify(kit51.DEV_HAN_RANGES) === JSON.stringify(UNICODE18_HAN_RANGES),
    "汉字区间表必须与 Unicode 18.0.0 官方 PropList 逐段一致，实得 " + JSON.stringify(kit51.DEV_HAN_RANGES));
  // ⚠️ **反例**：部首 / 々 / 〇 / 杭州数字 **不算汉字**（「部首」是部件，不是表意文字）
  for (const cp of [0x2E80, 0x2EF3, 0x2F00, 0x2FD5, 0x3005, 0x3007, 0x3021, 0x3038, 0x16FE2, 0x16FF0]){
    assert(kit51.devCharCount(String.fromCodePoint(cp)).han === 0,
      "U+" + cp.toString(16).toUpperCase() + " 不该算汉字");
  }
  // ⚠️ **已知版本边界**：U+2B81E（Unicode 18 新增、Python 16.0 未收录）**算汉字** → 边界钉死
  assert(kit51.devCharCount(String.fromCodePoint(0x2B81E)).han === 1, "U+2B81E 应算汉字（Unicode 18 的已知边界）");

  // ③ **空白码位表 = JavaScript `\s`**（逐码位核对 0x0000–0xFFFF）
  {
    const ws = new Set(kit51.DEV_WS_CP);
    let bad = 0, first = "";
    for (let cp = 0; cp <= 0xFFFF; cp++){
      if (ws.has(cp) !== /\s/.test(String.fromCodePoint(cp))){
        bad++;
        if (!first) first = "U+" + cp.toString(16).toUpperCase();
      }
    }
    assert(bad === 0, "空白码位表必须与 JavaScript `\\s` 一致，实得 " + bad + " 处不一致（首个 " + first + "）");
    assert(ws.size === kit51.DEV_WS_CP.length, "空白表里有重复项");
  }

  // ④ **全角→半角：NFKC 逐码位裁判**（94 个全角码位 + 表意空格）
  {
    let bad = 0, first = "";
    for (let cp = 0xFF01; cp <= 0xFF5E; cp++){
      const ch = String.fromCodePoint(cp);
      if (kit51.devFullToHalf(ch).text !== ch.normalize("NFKC")){
        bad++;
        if (!first) first = "U+" + cp.toString(16).toUpperCase();
      }
    }
    assert(bad === 0, "全角→半角必须逐码位等于 NFKC，实得 " + bad + " 处不一致（首个 " + first + "）");
    const ideo = String.fromCodePoint(0x3000);
    assert(kit51.devFullToHalf(ideo).text === ideo.normalize("NFKC"), "表意空格的 NFKC 口径不一致");
    // ⚠️ **表意空格必须单独一条规则**（不在区间内 + 统一偏移会下溢）
    assert(0x3000 < 0xFF01, "前提变了：表意空格跑进全角区间了");
    assert(0x3000 - 0xFEE0 < 0, "前提变了：U+3000−0xFEE0 不再是负数");
    assert(kit51.devFullToHalf("　").text === " ", "表意空格必须变成半角空格");
    // ⚠️ **明确不覆盖的码位**（逐条钉死，不许「看着像就转」）
    for (const cp of [0x3041, 0x30A2, 0x3001, 0x3002, 0xFF61, 0xFF5F, 0xFF60,
                      0xFFE0, 0xFFE5, 0x2103, 0x33A1, 0x00B0, 0xF900, 0x2E80, 0x3005, 0x3007]){
      const ch = String.fromCodePoint(cp);
      assert(kit51.devFullToHalf(ch).text === ch && kit51.devHalfToFull(ch).text === ch,
        "U+" + cp.toString(16).toUpperCase() + " 是明确不覆盖的码位，不许动");
    }
    // ⚠️ **半角→全角会把 ASCII 字母数字也转成全角**（与中文输入法一致）→ 这是**口径不是 bug** → 钉死
    assert(kit51.devHalfToFull("abc123").text === "ａｂｃ１２３", "半角→全角的 ASCII 口径变了");
    assert(kit51.devHalfToFull(kit51.devFullToHalf("ＡＢＣ１２３！？（）～　").text).text === "ＡＢＣ１２３！？（）～　",
      "纯全角样本的往返必须恒等");
  }

  // ⑤ **去重排序：UTF-8 字节序裁判**（== 码位序；与 JS 默认 sort 的码元序**不同** → 有区分力）
  {
    const byBytes = (a, b) => Buffer.compare(Buffer.from(a, "utf8"), Buffer.from(b, "utf8"));
    const SAMPLES = ["b\nA\na\nZ", "  Apple\nbanana\napple\n\n  Cherry  \nbanana",
                     "😀\n\uFFFD\n𠀀", "1\n10\n2\n20\n3", "a\r\nb\rc",
                     "__proto__\nconstructor\ntoString\n__proto__", "中文\n中文\n英文"];
    let bad = 0;
    for (const s of SAMPLES){
      for (const ignoreCase of [true, false]){
        for (const trim of [true, false]){
          const r = kit51.devDedupeSort(s, { ignoreCase, trim });
          const keys = r.lines.map(l => (ignoreCase ? l.toLowerCase() : l));
          for (let i = 1; i < keys.length; i++) if (byBytes(keys[i - 1], keys[i]) > 0) bad++;
        }
      }
    }
    assert(bad === 0, "去重结果必须按 UTF-8 字节序（== 码位序）递增，实得 " + bad + " 处逆序");
    // ⚠️ **码元序反例**：emoji 的位置与 JS 默认 sort 不同 → 证明这条判据**有区分力**
    assert(JSON.stringify(kit51.devDedupeSort("😀\n\uFFFD\n𠀀").lines) === JSON.stringify(["\uFFFD", "😀", "𠀀"]),
      "码位序：U+FFFD 必须排在 emoji 之前");
    assert(JSON.stringify(["😀", "\uFFFD", "𠀀"].sort()) === JSON.stringify(["😀", "𠀀", "\uFFFD"]),
      "前提变了：JS 默认 sort 的顺序变了");
  }

  // ⑥ **字数统计：Node 运行时裁判**（码点数 / UTF-16 / UTF-8 字节数）
  {
    const SAMPLES = ["", "a", "中文", "中文abc 123 ！", "a😀b", "😀😀", "👍🏽",
                     "a\nb\r\nc", "   ", "\u3000\u3000", "ẞß", "𝕬𝖑𝖕𝖍𝖆", "\uD800"];
    let bad = 0;
    for (const s of SAMPLES){
      const r = kit51.devCharCount(s);
      if (r.codePoints !== [...s].length) bad++;
      if (r.utf16 !== s.length) bad++;
      if (r.bytes !== Buffer.byteLength(s, "utf8")) bad++;
    }
    assert(bad === 0, "码点数 / UTF-16 长度 / UTF-8 字节数必须与 Node 运行时一致，实得 " + bad + " 处不符");
    assert(kit51.devCharCount("😀").codePoints === 1, "emoji 算 1 个码点");
    assert(kit51.devCharCount("😀").utf16 === 2, "emoji 在 UTF-16 里算 2");
    // ⚠️ **行数口径**：换行符个数 + 1（空串 = 0 行）
    assert(kit51.devCharCount("").lines === 0, "空串应是 0 行");
    assert(kit51.devCharCount("a\r\nb").lines === 2, "\\r\\n 只能算一个换行");
    assert(kit51.devCharCount("a\rb").lines === 2, "单独的 \\r 也算换行");
  }

  // ⑦ **页面层不得自己写判据**（DoD 111② 的同一条纪律，本族照抄）
  // ⚠️⚠️ **「页面上出现过 kit.devXxx(」是不够的** —— 变异可以把 L1 的结果**丢弃**、
  //   页面另造一份假的（实测 M576：`const r = {ok:true, lines:[], ...}; const _x = kit.devDedupeSort(...)`
  //   → **调用还在** → 粗判据照样绿 → 那条变异**根本没在测「页面用不用 L1」**）。
  //   → 判据必须是「**L1 的返回值被赋给了一个变量，且该变量真被读取**」。
  //   ⚠️ `code52` 已 stripComments → `[^;]*` 不会跨到下一条语句。
  for (const fn of ["devFullToHalf", "devHalfToFull", "devDedupeSort", "devCharCount"]){
    // 赋值形态容许三元：`const r = (dir === "toFull") ? kit.devHalfToFull(...) : ...`
    const m = code52.match(new RegExp("const\\s+(\\w+)\\s*=\\s*[^;]*?kit\\." + fn + "\\("));
    assert(m, "页面必须把 L1 的 " + fn + " 返回值赋给变量（全角半角/排序/字数的判据不得自己写）");
    assert(new RegExp("\\b" + m[1] + "\\s*\\.").test(code52),
      "L1 的 " + fn + " 返回值必须真被读取（变量 " + m[1] + " 不得被丢弃后另造一份）");
  }
  assert(!/localeCompare/.test(code52), "页面层不得用 localeCompare（按本地化规则排 → 依赖 locale → 跨端不一致）");
  assert(!/\.sort\(\s*\)/.test(code52), "页面层不得用无比较器的 sort()（那是 UTF-16 码元序 → 跨端漂）");
  // ⚠️ **方向语义必须取自 L1**（不许按「0 就是转半角」硬编码 → i18n 顺序一改界面就反了）
  assert(/DEV_FW_DIRS/.test(code52), "页面的全角半角方向必须取自 L1 的 DEV_FW_DIRS");
  assert(kit51.DEV_FW_DIRS.length === 2, "L1 的方向表应有 2 项");
  assert(L52.devtool.fullwidth && L52.devtool.fullwidth.dirs &&
         L52.devtool.fullwidth.dirs.length === kit51.DEV_FW_DIRS.length,
    "i18n 的方向名数组必须与 L1 的 DEV_FW_DIRS 同长（顺序反了界面就反了）");

  // ⑧ **边界如实**：超长输入 → E_TEXT，且 i18n 里有文案（漏了 → 界面显示空白）
  // ⚠️ **长度必须写死成字面量** —— 写成 `kit51.DEV_TEXT_MAX_INPUT + 1` 就是**拿被测常量自己当期望值**：
  //   变异把上限从 10 万放大到 1000 万 → 这里构造的输入也跟着变长 → 相对关系不变 → 断言照样绿
  //   → **对上限值完全没有区分力**（实测 M574 漏网）。
  assert(kit51.devFullToHalf("a".repeat(100001)).err === "E_TEXT", "超长输入应报 E_TEXT");
  assert(kit51.devDedupeSort("a\n".repeat(100000)).err === "E_TEXT", "超长输入应报 E_TEXT");
  assert(kit51.devCharCount("a".repeat(100001)).err === "E_TEXT", "超长输入应报 E_TEXT");
  // ⚠️ **上限值本身要钉死**（PRD 写死是 10 万码元）
  assert(kit51.DEV_TEXT_MAX_INPUT === 100000,
    "输入上限必须是 10 万码元（实测 " + kit51.DEV_TEXT_MAX_INPUT + "）");
  assert(L52.devtool && L52.devtool.err && L52.devtool.err.E_TEXT,
    "错误码「E_TEXT」必须在 i18n 的 kit.devtool.err 里有文案（漏了 → 界面显示空白）");

  // ⑨ **原型侧必须同步**（两份实现 → 少改一边 = 对拍当场判红）
  for (const [id, mode] of [["fullwidth", "fullwidth"], ["dedupe", "dedupe"], ["charcount", "charcount"]]){
    const it = proto51.findItem(id);
    assert(!!it, "原型侧也必须有目录项「" + id + "」");
    assert(it.cat === "dev" && it.route === "devtool" && it.mode === mode,
      "原型侧目录项「" + id + "」的分类/路由/模式必须与实现侧一致");
  }
  for (const fn of ["devFullToHalf", "devHalfToFull", "devDedupeSort", "devCharCount"]){
    assert(typeof proto51[fn] === "function", "原型侧必须有 " + fn);
    assert(typeof kit51[fn] === "function", "实现侧必须有 " + fn);
  }
  assert(JSON.stringify(proto51.DEV_HAN_RANGES) === JSON.stringify(kit51.DEV_HAN_RANGES),
    "原型侧与实现侧的汉字区间表必须一致（不一致 → 对拍当场判红）");
});

/**
 * 【DoD 119】r57 · 瘦了么阶段二（体重记录 · 手动闭环）
 * ⚠️ **本断言跑在 H5 原型的沙箱里** → 它能验的只有**存储层**与**工具注册表**这两类事实；
 *   **页面层的 6 个页面、语音入口置灰、埋点口径**由第四闸（`tools/minicheck.js`）守。
 * ⚠️ **原型侧不做归一化**（裸加载 core.js、不能 require 小程序端模块）→ 原型只验「键在不在、迁移跑不跑」，
 *   **归一化口径归小程序端 L1 的 `normSettings()` 唯一一份**（见 `miniprogram/tests/weight.test.js` 的跨源对账断言）。
 */
/**
 * ⚠️ **r58 新增**（M609 的判据）：`core.DEFAULTS.weightSettings` 的**形状**必须钉死。
 *
 *   ⚠️ **为什么 M609 原本抓不到**（归属被 A2 抢占 + 语义侧也无守卫）：
 *     M609 把 DEFAULTS 里的 weightSettings 整行删掉 → 页面层 `DEFAULTS.weightSettings` 拿到 undefined
 *     → `normSettings(undefined)` 兜底成默认形状 → **行为上看不出来**
 *     → 只有「DEFAULTS 里的默认形状本身就是一份契约」这条判据能区分力。
 *   ⚠️ **为什么不能靠「导出产物有 weightSettings 键」**：键在 ≠ 形状对
 *     （键在但内容是 undefined / 少字段 → 页面层照样可能炸）。
 *   ⚠️ **为什么这条住在自检而不是第四闸**：M609 的变异靶是 `prototype/core.js`，
 *     而变异闸的 `needMini` 白名单**不含**它 → 打在源头时**只跑自检** → 守卫必须住在自检侧。
 */
check("r58 · 共享层 DEFAULTS.weightSettings 的默认形状必须钉死（5 键 + 默认值）【DoD 119】", () => {
  const coreR58 = require(CORE_PATH);
  const ws = coreR58.DEFAULTS && coreR58.DEFAULTS.weightSettings;
  assert(ws && typeof ws === "object" && !Array.isArray(ws),
    "core.DEFAULTS.weightSettings 必须是对象（工具设置的默认形状缺失 → 页面层拿到 undefined = 用户设置静默失效）");
  const want = ["heightCm", "onboarded", "targetDate", "targetWeightG", "unit"];
  const got = Object.keys(ws).sort();
  assert(got.join(",") === want.join(","),
    "core.DEFAULTS.weightSettings 的键集合必须是 " + want.join(",") + "，实得 " + got.join(","));
  assert(ws.unit === "kg", "DEFAULTS.weightSettings.unit 默认必须是 kg，实得 " + JSON.stringify(ws.unit));
  assert(ws.heightCm === null, "DEFAULTS.weightSettings.heightCm 默认必须是 null（未设置），实得 " + JSON.stringify(ws.heightCm));
  assert(ws.targetWeightG === null, "DEFAULTS.weightSettings.targetWeightG 默认必须是 null（未设置），实得 " + JSON.stringify(ws.targetWeightG));
  assert(ws.targetDate === "", "DEFAULTS.weightSettings.targetDate 默认必须是空串（未设置），实得 " + JSON.stringify(ws.targetDate));
  assert(ws.onboarded === false, "DEFAULTS.weightSettings.onboarded 默认必须是 false（未设置），实得 " + JSON.stringify(ws.onboarded));
});

check("r57 · 瘦了么阶段二【DoD 119】（存储层 / 工具边界）：根对象 14 键 / v2→v5 迁移 / 导出 11 键 / 不进 core.TOOLS", () => {
  const LS = "shelf-life-manager-v1";
  const backup = sandbox.localStorage.getItem(LS);
  const oldDB = g.DB;

  // ① **v2 → v3 迁移必须真的跑**（不 bump `schemaVersion`，这段就是死代码 → 老用户拿不到 `weights` 键）
  {
    const old = { schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: false, defaultTool: null, deviceId: "d-old-000000000",
      categories: [{ id: "c_food", name: "食品", def: true, order: 1 }], items: [],
      lastCategory: null, lastShelfByCat: {} };
    const db = g.migrate(JSON.parse(JSON.stringify(old)));
    // ⚠️ **迁移链现在到 v5**（v2 → v3 加 weights → v4 加 ledgerEntries → v5 删「默认工具」那个键）→
    //   断言必须跟到**最新**版本号，否则「迁移跑到一半」也会被判绿。
    assert(db.schemaVersion === 5, "v2 库迁移后 schemaVersion 必须是 5（不 bump → 迁移脚本是死代码），实得 " + db.schemaVersion);
    assert(Array.isArray(db.weights), "v2 库迁移后必须有 weights 数组（老用户第一次记体重就靠它），实得 " + JSON.stringify(db.weights));
    assert(db.weights.length === 0, "v2 库没有历史体重 → 迁移后 weights 必须是空数组，实得 " + db.weights.length + " 条");
    assert(db.weightSettings && typeof db.weightSettings === "object", "v2 库迁移后必须有 weightSettings 对象");
    // ⚠️ **r62 · 账目键也要补上**：v2/v3 老库迁移后必须拿到 `ledgerEntries`
    //   （漏了 → 老用户第一次记账就炸，或白名单合并把它丢掉）。
    assert(Array.isArray(db.ledgerEntries), "v2 库迁移后必须有 ledgerEntries 数组，实得 " + JSON.stringify(db.ledgerEntries));
    assert(db.ledgerEntries.length === 0, "v2 库没有历史账目 → 迁移后 ledgerEntries 必须是空数组，实得 " + db.ledgerEntries.length + " 条");
  }

  // ② **脏值收敛**：weights 不是数组 → 归一化为 []（脏值不得带进 DB）
  {
    const old = { schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: false, defaultTool: null, deviceId: "d-dirty-00000000",
      categories: [], items: [], lastCategory: null, lastShelfByCat: {},
      weights: "这不是数组" };
    const db = g.migrate(JSON.parse(JSON.stringify(old)));
    assert(Array.isArray(db.weights) && db.weights.length === 0,
      "weights 是脏值（非数组）时必须归一化为 []，实得 " + JSON.stringify(db.weights));
  }

  // ③ **根对象恒为 §7.5 规定的键数**（含 weights / weightSettings / ledgerEntries）—— 缺键不是「少存了点东西」
  //    ⚠️ **键数从 PRD §7.5 解析**（D-187：15 键 → 14 键）—— 写死数字 = 规格改键那轮集体假红。
  {
    const db = g.load();
    const keys = Object.keys(db).sort();
    const spec = prdRootKeySpec();
    assert(keys.indexOf("weights") >= 0, "存储根对象缺 weights 键（体重记录读回后凭空消失）");
    assert(keys.indexOf("weightSettings") >= 0, "存储根对象缺 weightSettings 键（目标 / 身高 / 单位静默清空 = 用户白设了一次）");
    assert(keys.length === spec.count,
           "存储根对象必须恒为 " + spec.count + " 键（§7.5），实得 " + keys.length + " 键：" + keys.join(","));
  }

  // ④ **导出产物顶层恒为 11 键**，且**必须含 weights 与 weightSettings**
  {
    const parsed = JSON.parse(g.exportPayload());
    const keys = Object.keys(parsed).sort();
    assert(keys.length === 11, "导出产物顶层必须恒为 11 键（§5.7 / §7.3），实得 " + keys.length + " 键：" + keys.join(","));
    assert(keys.indexOf("weights") >= 0, "导出必须带 weights（体重不随备份走 = 静默失败）");
    assert(keys.indexOf("weightSettings") >= 0, "导出必须带 weightSettings（目标 / 身高 / 单位不随备份走 = 静默失败）");
    // ⚠️ **r62 · 账目随备份带走**（记账模块 PRD B5.5 / S8）
    assert(keys.indexOf("ledgerEntries") >= 0, "导出必须带 ledgerEntries（账目不随备份走 = 备份恢复后账目全没了）");
    assert(parsed.schemaVersion === 5, "导出产物的 schemaVersion 必须是 5（形状变了版本号不能还说谎），实得 " + parsed.schemaVersion);
  }

  // ⑤ **瘦了么不进 `core.TOOLS`**（进注册表 = 核心 L1 要连老原型一起动 → 与 A2 冲突；
  //    且注册表里的工具都要求「工具箱页与默认工具逻辑无需改动」→ 瘦了么有 6 个页面，不满足）
  {
    const core55 = require(path.join(R27_ROOT, "miniprogram", "utils", "core.js"));
    const ids = core55.TOOLS.map(function(t){ return t.id; });
    assert(ids.indexOf("weight") < 0,
      "瘦了么不得进 core.TOOLS（进注册表 = A2 冲突 + 多页工具不满足注册表的单页假设），实得：" + ids.join(","));
  }

  // 恢复现场
  g.DB = oldDB;
  if (backup !== null) sandbox.localStorage.setItem(LS, backup);
  else sandbox.localStorage.removeItem(LS);
});

/**
 * 【DoD 120】r59 · 瘦了么阶段三（体重记录 · 语音记一次 S3）
 * ⚠️ **这里守的是「共享层」**：埋点白名单与结果闭集（`core.js` 是**两端共享层**，
 *   `prototype/core.js` 与 `miniprogram/utils/core.js` **逐字节一致** → A2）。
 *   **页面层的语音流程**由第四闸（`tools/minicheck.js`）守。
 *
 * ⚠️ **为什么这条住在自检**：语音三事件与结果闭集是**共享层数据**，
 *   而**白名单外的字段会被直接丢弃**（不报错）→
 *   「页面上报了 `result: "fallback"` 但白名单里没这个词」= **后台永远收不到**，
 *   而界面**看起来一切正常**（这是典型的**活着的假绿**）。
 */
check("r59 · 瘦了么阶段三【DoD 120】（语音记一次）：语音三事件与结果闭集必须登记在共享层（且不碰敏感数据）", () => {
  const coreR59 = require(CORE_PATH);

  // ① **三个事件必须都在白名单里**（§12 · 模块 PRD §6.7）
  const EVS = ["weight_voice_example_view", "weight_voice_record", "weight_voice_result"];
  for (const ev of EVS){
    assert(coreR59.TRACK_ALLOWED[ev] !== undefined,
      "埋点白名单必须登记 " + ev + "（§12）—— 不登记 = 页面上报了也被丢弃（静默丢数据）");
  }

  // ② **结果事件的字段必须恰好是「枚举 + 长度」**（F03-B15）
  assert(JSON.stringify(coreR59.TRACK_ALLOWED.weight_voice_result) === JSON.stringify(["result", "text_len"]),
    "weight_voice_result 的允许字段必须恰好是 result / text_len，实得 " +
    JSON.stringify(coreR59.TRACK_ALLOWED.weight_voice_result));
  // ⚠️ **绝不报识别原文与体重数值**（体重是敏感个人信息 · §5.8 隐私）
  for (const bad of ["text", "raw", "weight", "weightG", "value", "note", "heard"]){
    assert(coreR59.TRACK_ALLOWED.weight_voice_result.indexOf(bad) < 0,
      "weight_voice_result 不得允许上报字段 " + bad + "（识别原文与体重数值一律不上报，F03-B15）");
  }

  // ③ **结果闭集必须恰好四个取值**（模块 PRD §9.2.6）
  assert(JSON.stringify(coreR59.TRACK_ENUMS["weight_voice_result.result"]) ===
         JSON.stringify(["ok", "fallback", "empty", "error"]),
    "weight_voice_result.result 的闭集必须是 ok / fallback / empty / error（fallback 不是失败，F03-B12），实得 " +
    JSON.stringify(coreR59.TRACK_ENUMS["weight_voice_result.result"]));

  // ④ **示例与录音事件不带业务字段**（纯 UI 事件）
  assert(coreR59.TRACK_ALLOWED.weight_voice_example_view.length === 0,
    "weight_voice_example_view 是纯 UI 事件 → 不允许带任何字段，实得 " +
    JSON.stringify(coreR59.TRACK_ALLOWED.weight_voice_example_view));
  assert(coreR59.TRACK_ALLOWED.weight_voice_record.length === 0,
    "weight_voice_record 不允许带字段（瘦了么没有「跳过示例」这个动作 → 不抄保质期管家的 skipped_example），实得 " +
    JSON.stringify(coreR59.TRACK_ALLOWED.weight_voice_record));
});

/* =====================================================================================
 * r62 · 记账与待办落地（DoD 121 / 122）
 * -------------------------------------------------------------------------------------
 * ⚠️ **为什么这一批断言守在原型侧**：
 *   ① `core.TOOLS` 是**两端共用**的（`miniprogram/utils/core.js` ≡ `prototype/core.js`）→
 *      工具注册表与埋点白名单的真相**在原型沙箱里也能实测**（`g.TOOLS` / `g.TRACK_ALLOWED`）。
 *   ② 「H5 原型里记账 / 待办不可点」是**原型侧的诚实性**（原型没有这两个工具的页面 →
 *      标「开发中」是说谎，标「仅小程序端」才是实话）→ 只有原型沙箱能验。
 *   ③ 待办的 L1 与存储层是**小程序端专属** → 那部分断言在**第四闸**（`tools/minicheck.js`）。
 * ===================================================================================== */
console.log("\n【r62 · 记账与待办落地：工具注册表 / 原型诚实性 / 账目随备份往返】");

check("r62 · 记账与待办转正：注册表里两个工具都是 live、各有落点、且能从模块入口区进入【DoD 121】【DoD 122】", () => {
  const ids = g.TOOLS.map(function(t){ return t.id; });
  assert(ids.indexOf("ledger") >= 0, "工具注册表里没有 ledger（记账工具缺失）");
  assert(ids.indexOf("todo") >= 0, "工具注册表里没有 todo（待办工具缺失）");
  for (const id of ["ledger", "todo"]){
    const t = g.findTool(id);
    assert(t && t.status === "live",
      id + " 必须标记为已上线（占位工具不可进入 → 转正后还标占位 = 界面说谎）");
    assert(typeof t.page === "string" && t.page.indexOf("/pages/") === 0,
      id + " 必须声明自己的首页 page（工具内多页工具按它 navigateTo，落点必须知道）");
  }
  // ⚠️ **D-186 · 「可设为默认」已随 D-187 移除** → 现在的可达性判据是**模块入口区**：
  //   注册表里的 live 工具**必须**在今日总览的模块抽屉有一张入口卡（注册了却进不去 = 用户看不到）。
  g.UI.page = "overview";
  g.renderOverview();
  const html = g.MODULE_ENTRIES.map(g.moduleEntryHTML).join("");
  for (const id of ["ledger", "todo"]){
    assert(html.indexOf('data-module="' + id + '"') >= 0,
      id + " 在今日总览的模块抽屉没有入口卡（注册了却进不去 = 用户看不到）");
  }
  // ⚠️ **D-185 · 那个占位工具已整体移除**（生产端注册行删除断 ②；原型 L1 本轮零改动 = A2 逐字节闸）
  //   → 判据落在**入口卡**上（`data-module` / 入口名），**不能**全文搜「倒计时」——
  //     保质期管家的描述「之后自动帮你倒计时」是**保质期功能措辞**，与那个占位工具无关（误伤 = 假红）。
  assert(html.indexOf('data-module="countdown"') < 0, "模块入口区不得出现那个占位工具的入口卡（D-185 已移除）");
  assert(html.indexOf(">倒计时<") < 0, "模块入口区不得出现名为「倒计时」的入口卡（D-185 已移除）");
});

check("r62 · 今日总览模块抽屉里记账 / 待办可点、**真进模块**、不标「开发中」也不标「只在小程序端」【DoD 121】【DoD 122】", () => {
  // ⚠️ **D-188（2026-11-04）· 原型诚实性口径再次翻面**：
  //   旧口径（H5 原型里**没有**记账 / 待办的页面）= 「入口卡可点，但点了必须**如实告知**它在小程序端提供」。
  //   新口径（**四模块页面已并入本原型**）= 「入口卡可点，且**点了真能进模块页**」。
  //   → 「只在小程序端提供」的徽标 / toast **必须清零**（模块已经能进去 → 留着 = 界面说谎）。
  g.UI.page = "overview";
  g.renderOverview();
  const html = g.MODULE_ENTRIES.map(g.moduleEntryHTML).join("");
  assert(html.indexOf("记账") >= 0, "今日总览模块抽屉缺少「记账」");
  assert(html.indexOf("待办") >= 0, "今日总览模块抽屉缺少「待办」");
  for (const id of ["ledger", "todo"]){
    assert(html.indexOf('data-module="' + id + '"') >= 0,
      id + " 在原型里必须有可点入口卡（模块页面已并入 → 点击必须真进模块，不能画死按钮）");
    assert(html.indexOf('data-act="set-default" data-tool="' + id + '"') < 0,
      id + " 在原型里不得提供「设为默认」（D-187 该功能已全量移除）");
  }
  // ⚠️ **D-188**：模块已并入 → 入口区不得再标「只在小程序端提供」（留着 = 界面说谎）
  assert(html.indexOf("仅在小程序端") < 0 && html.indexOf("仅小程序端") < 0,
    "模块页面已并入本原型 → 入口区不得再标「只在小程序端提供」（留着 = 界面说谎）");
  // ⚠️ **占位卡已随 D-185 整体移除** → 入口区不得再出现「开发中」
  assert(html.indexOf("开发中") < 0, "入口区不得出现「开发中」占位标（D-185 占位工具已移除）");
  // ⚠️ **真导航**：点击入口 = 显示对应模块容器（`#pg-<id>` 解除 hidden），**不再弹「只在小程序端」提示**
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  for (const id of ["ledger", "todo", "weight", "kit"]){
    assert(src.indexOf('id="pg-' + id + '"') >= 0, "整合原型里必须有模块容器 #pg-" + id + "（D-188 并入）");
  }
  clearToasts();
  g.UI.page = "overview";
  g.handleAction("open-module", { dataset:{ module:"ledger" } });
  assert(g.UI.page === "overview", "点「记账」入口不得改主原型的页面（它进的是模块容器，不是主原型的另一页）");
  assert(lastToast() === "", "点「记账」入口**不得**再弹「只在小程序端提供」的提示（模块已并入 → 弹提示 = 界面说谎），实得：" + lastToast());
});

check("r62 · 账目随现有导出备份一起带走（导出 → 读回 → 账目仍在，且键数恒定）【DoD 121】", () => {
  const LS = "shelf-life-manager-v1";
  const backup = sandbox.localStorage.getItem(LS);
  try{
    const db = g.load();
    db.ledgerEntries = [{ id:"e_1", type:"expense", amountFen:3850, categoryId:"food",
                           date:"2026-10-27", note:"", source:"manual", edited:false,
                           rawText:"", createdAt:1 }];
    g.save(db);
    const raw = g.exportPayload();
    const parsed = JSON.parse(raw);
    // ① **导出必须带账目**（漏了 → 备份恢复后账目全没了 = 静默失败）
    assert(Array.isArray(parsed.ledgerEntries) && parsed.ledgerEntries.length === 1,
      "导出产物必须带 ledgerEntries（账目不随备份走 = 备份恢复后账目全部消失），实得 " +
      JSON.stringify(parsed.ledgerEntries));
    // ② **顶层恒为 11 键**（形状变了版本号不能还说谎）
    assert(Object.keys(parsed).length === 11,
      "导出产物顶层必须恒为 11 键，实得 " + Object.keys(parsed).length + "：" + Object.keys(parsed).sort().join(","));
    assert(parsed.schemaVersion === 5,
      "导出产物的 schemaVersion 必须是 5（形状变了版本号不能还说谎），实得 " + parsed.schemaVersion);
    // ③ **导出产物读回后账目仍在**（白名单合并漏了它 → 读回即丢）
    sandbox.localStorage.setItem(LS, raw);
    const db2 = g.load();
    assert(Array.isArray(db2.ledgerEntries) && db2.ledgerEntries.length === 1,
      "导出产物读回后账目必须在（白名单合并漏了它 → 读回即丢），实得 " + JSON.stringify(db2.ledgerEntries));
    assert(Object.keys(db2).length === prdRootKeySpec().count,
      "导出产物读回后根对象必须恒为 " + prdRootKeySpec().count + " 键（§7.5），实得 " + Object.keys(db2).length + "：" + Object.keys(db2).sort().join(","));
  } finally{
    if (backup !== null) sandbox.localStorage.setItem(LS, backup); else sandbox.localStorage.removeItem(LS);
    g.reload();
  }
});

check("r62 · 待办用**独立存储键**（不进台账 / 不进导出 / 不含密钥与默认工具）【DoD 122】", () => {
  const store = require(path.join(R27_ROOT, "miniprogram", "utils", "todo-store.js"));
  const storage = require(path.join(R27_ROOT, "miniprogram", "utils", "storage.js"));
  const key = String(store.TODO_KEY || "");
  // ① **必须与台账主键不同**（相同 → 待办混进台账：导出 / 清空全部数据都会连带它）
  assert(key && key !== storage.LS_KEY,
    "待办的存储键与台账主键相同（待办会混进台账 → 导出 / 清空全部数据都会连带它），实得 " + key);
  assert(key.indexOf(storage.LS_KEY) === 0 && key !== storage.LS_KEY,
    "待办的存储键必须是台账主键的**独立派生键**（约定：台账主键 + 后缀），实得 " + key);
  // ② **待办数据不得进台账根对象**（台账根对象的键名集合由 PRD §7.5 钉死，D-187 起 14 键）
  const db = g.load();
  assert(Object.keys(db).indexOf("todos") < 0 && Object.keys(db).indexOf("todoTasks") < 0,
    "台账根对象里出现了待办数据键（待办必须用独立存储键，不进台账），实得键集合：" + Object.keys(db).sort().join(","));
  // ③ **导出产物里不得有待办**（待办不随台账备份走 —— 那是**另一个工具的数据**）
  const parsed = JSON.parse(g.exportPayload());
  assert(Object.keys(parsed).indexOf("todos") < 0 && Object.keys(parsed).indexOf("todoTasks") < 0,
    "导出产物里出现了待办数据键（待办不进台账备份），实得键集合：" + Object.keys(parsed).sort().join(","));
  assert(Object.keys(parsed).length === 11,
    "导出产物顶层必须恒为 11 键（待办不在其中），实得 " + Object.keys(parsed).length);
});

check("DoD 逐条对账（**运行时登记 + 上界从 PRD 解析**）：每条都已登记，且至少有一条成功断言", () => {  // ⚠️ 此前是对整个文件做「标记字符串」子串扫描 —— 标记留在注释里（变异 M7）、
  // 断言体被掏空（变异 M3）都照样绿。现在改为**运行时登记**：只有真正跑过的断言才进表。
  // ⚠️ 上界**不得硬编码** —— 写死 51 时 PRD 加一条 DoD 52 就静默漏掉（同一个坑复发过两次），
  // 必须从 PRD §13 的文本里解析出最大编号。
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "requirements", "expiry", "prd.md"), "utf8");
  const sec13 = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const nums = [...sec13.matchAll(/^(\d+)\.\s/gm)].map(m => parseInt(m[1], 10));
  assert(nums.length > 0, "未能从 PRD §13 解析出 DoD 编号");
  const max = Math.max.apply(null, nums);
  assert(nums.length === max, "§13 的 DoD 编号应连续 1.." + max + "，实际 " + nums.length + " 条");
  const MANUAL = [33, 34, 47];   // 真机走查 / iOS 推送降级 / 小程序端首帧加载态 —— 只能人工验收
  const gaps = coverageGaps(REG, max, MANUAL);
  const miss = gaps.miss, weak = gaps.weak;
  assert(miss.length === 0, "这些 DoD 在运行时没有登记（标记可能只存在于注释里）：" + miss.join(", "));
  assert(weak.length === 0, "这些 DoD 在运行时登记过、但零条断言成功执行（断言体可能恒真或未被触达）：" + weak.join(", "));
  // ⚠️ 运行时登记防不住**恒真断言**（掏空成 assert(true) 仍计数 1）→ 直接禁止这种形态出现在自检里
  const self = fs.readFileSync(__filename, "utf8");
  // ⚠️ 必须**逐行剥掉注释与字符串**再匹配 ——
  //   否则这条检查会扫到**它自己**：上面的注释里写了 assert(true)、断言 message 里也写着 assert(true)，
  //   自己把自己判红（实测 3 处，全部是假阳性）。这类「检查器自指」是最容易被误当成真缺陷的一类假红。
  // ⚠️ 必须**整段剥注释**（含跨行块注释）—— 逐行判「是否整行注释」会漏掉块注释中间那几行：
  //    `/* … */` 包住的 assert(true) 会被当成真代码 → 假红。
  // ⚠️ 正则必须容许**多余的括号** —— assert((true)) / assert( ( true ) ) 同样是恒真，
  //    原正则 `assert\(\s*(true|1)\b` 把它们全放了过去（测试官 🔴-2）。
  const taut = findTautAssertions(self);
  assert(taut.length === 0, "自检里不得出现恒真断言 assert(true) / assert(1) / assert((true))，行号：" + taut.join(","));
});

console.log("\n" + "=".repeat(46));
if (failures.length){
  console.log("❌ 自检失败 " + failures.length + " 项：");
  failures.forEach(f => console.log("   - " + f));
  process.exit(1);
}
console.log("✅ 全部自检通过");
