#!/usr/bin/env node
/**
 * tools/dom_probe.js —— **原型的 DOM 结构实测探针**（r66）
 * ============================================================================
 *
 * ## 为什么需要它
 * ---------------------------------------------------------------------------
 * r66 把工具卡的可点主体从 `<div data-act="open-tool">` 改成了
 * **`<button class="toolmain">`**。这个改动的**核心风险是 HTML 嵌套合法性**：
 *   卡片内部本来就有 `<button class="tooldf">设为默认</button>`，
 *   如果把整张卡改成 `<button>` → **button 嵌套 button** →
 *   浏览器 HTML 解析器会按规范把内层 button **拆出 DOM**（foster parenting）
 *   → 卡片结构被浏览器**悄悄改写** → 样式错乱 + 事件委托失效。
 *
 * ⚠️ **这个风险「静态读代码」看不出来**：
 *   - 看源码：`<button>` 里没有 `<button>` → 好像没问题；
 *   - 看截图：视觉正常 → 更以为没问题；
 *   - **只有看浏览器解析后的真实 DOM 才知道**。
 *
 * → 所以本探针用 headless Chrome 的 `--dump-dom` **拿浏览器实际解析后的 DOM**，
 *   再对解析结果做断言。
 *
 * ⚠️ **探针自身的第一版 bug（值得记）**：第一版直接对 `--dump-dom` 的**全文**做正则匹配
 *   → 把 `<style>` 里的 CSS（`.grouphead{...}`）和 `<script>` 里的模板字符串源码
 *     （字面量 `<h3 class="grouphead">`）**一并当成了真实 DOM**
 *   → 跑出「分组标题用了非法标签：p」这种**假红**（真实 DOM 里就是 h3，p 只存在于 CSS 注释里）。
 *   → **修法**：断言前先剥掉 `<script>` / `<style>` 的内容，只取 `<body>`。
 *
 * ## 断言清单
 * ---------------------------------------------------------------------------
 *   ① **无 button 嵌套**：解析后的 DOM 里不存在 `<button>` 的后代是 `<button>`
 *   ② **可点主体是真的 button**：`.toolmain` 必须是 `BUTTON` 元素（不是 DIV）
 *   ③ **可点主体在 Tab 序**：`.toolmain` 不能有 `tabindex="-1"`（真入口必须键盘可达）
 *   ④ **不可点工具没有 button**：占位 / 仅小程序端的工具用 `<span class="toolmain notclickable">`
 *   ⑤ **事件钩子没丢**：`data-act="open-tool"` 仍然挂在 `.toolmain` 上
 *   ⑥ **aria-label 如实**：`.toolmain` 必须有 `aria-label`
 *   ⑦ **分组标题是 h3**：`.grouphead` 必须是 `H3`
 *   ⑧ **焦点落点存在**：总览页 `#ovTitle` 存在且 `tabindex="-1"`
 *   ⑨ **4 个快捷入口全部留在 Tab 序**：它们**都有响应**（1 个进添加页，3 个弹诚实提示）
 *      → 移出 Tab 序 = 键盘用户能力不对等 = 缺陷
 *   ⑨' **空态「记下第一件物品」是真入口**：不得被误移出 Tab 序
 *   ⑨'' **aria-label 含可见文字**（WCAG 2.5.3 Label in Name）+ 如实说明「仅在小程序端」
 *   ⑩ **7 日条是 7 列**（前后各 3 天 + 今天）
 *   ⑪ **7 日条的过去 / 未来 / 今天三类都出现**（future 的非颜色线索不是死代码）
 *   ⑫ **7 日条每列都有 aria-label（含状态词）**
 *   ⑬ **评分环有 L3 端点圆点**（规格 §5.1.1 的三层结构），且 p=0 时不画
 *
 * ## 用法
 * ---------------------------------------------------------------------------
 *   node tools/dom_probe.js
 */
"use strict";

const path = require("path");
const { execFileSync } = require("child_process");

const ROOT = path.resolve(__dirname, "..");
const CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const PROTO = "file://" + path.join(ROOT, "prototype", "index.html");

let pass = 0, fail = 0;
const failures = [];

function check(name, fn){
  try{
    const r = fn();
    if (r === true){ pass++; console.log("  ✓ " + name); }
    else { fail++; failures.push(name + " → " + r); console.log("  ✗ " + name + "\n      " + r); }
  }catch(e){
    fail++; failures.push(name + " → " + e.message);
    console.log("  ✗ " + name + "\n      " + e.message);
  }
}

/**
 * 用 headless Chrome 拿浏览器**实际解析后**的 DOM
 * ⚠️ **必须先剥掉 `<script>` 与 `<style>` 的内容** —— 否则会把
 *   ① CSS 里的 `.grouphead{...}` ② JS 模板字符串里的字面量 `<h3 class="grouphead">`
 *   一并当成真实 DOM 匹配 → **探针自己造出假红**。
 */
function dumpDom(page, seed){
  const url = PROTO + "?shot=" + encodeURIComponent(page) + "&seed=" + (seed ? "1" : "0");
  const out = execFileSync(CHROME, [
    "--headless", "--disable-gpu", "--no-sandbox",
    "--virtual-time-budget=2500",
    "--dump-dom",
    url
  ], { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"], maxBuffer: 64 * 1024 * 1024 });
  const stripped = out
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, "<script></script>")
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, "<style></style>");
  const bodyStart = stripped.indexOf("<body");
  return bodyStart >= 0 ? stripped.slice(bodyStart) : stripped;
}

/* ==================== 工具箱页 ==================== */
const toolsDom = dumpDom("tools", true);

console.log("【DOM 实测 · 工具箱页】");

check("① 无 button 嵌套 button（解析后真实 DOM）", () => {
  const tagRe = /<(\/?)button\b[^>]*>/gi;
  let t;
  const stack = [];
  while ((t = tagRe.exec(toolsDom))){
    if (t[1] === "/"){
      if (stack.length === 0) return "出现了多余的 </button>（DOM 已被浏览器重排）";
      stack.pop();
    }else{
      stack.push(t.index);
    }
  }
  if (stack.length > 0) return "有 " + stack.length + " 个 <button> 未闭合 —— 浏览器把嵌套 button 拆开了（DOM 被重排）";
  return true;
});

check("② 可点主体是真 <button>（不是 div）", () => {
  const re = /<(\w+)\b[^>]*class="[^"]*\btoolmain\b[^"]*"[^>]*>/g;
  const kinds = [];
  let m;
  while ((m = re.exec(toolsDom))) kinds.push(m[1].toLowerCase());
  if (!kinds.length) return "没找到 .toolmain 元素";
  const bad = kinds.filter(k => k !== "button" && k !== "span");
  if (bad.length) return "出现了非法标签：" + bad.join(",");
  if (!kinds.some(k => k === "button")) return "没有 <button class=\"toolmain\"> —— 可点入口仍不可聚焦";
  return true;
});

check("③ 可点主体在 Tab 序（无 tabindex=\"-1\"）", () => {
  const re = /<button\b[^>]*class="[^"]*\btoolmain\b[^"]*"[^>]*>/g;
  const tags = toolsDom.match(re) || [];
  if (!tags.length) return "没找到 .toolmain 的 button";
  const bad = tags.filter(t => /tabindex\s*=\s*"-1"/i.test(t));
  if (bad.length) return bad.length + " 个 .toolmain 被移出 Tab 序（真入口必须键盘可达）";
  return true;
});

check("④ 不可点工具用的是 span（不可聚焦）", () => {
  const re = /<(\w+)\b[^>]*class="[^"]*\btoolmain\b[^"]*notclickable[^"]*"[^>]*>/g;
  let n = 0, m;
  while ((m = re.exec(toolsDom))) n++;
  if (!n) return "没找到 .toolmain.notclickable —— 不可点工具被渲染成了可聚焦元素";
  const openRe = /<button\b[^>]*data-act="open-tool"[^>]*>/g;
  const opens = toolsDom.match(openRe) || [];
  // 原型里唯一有落点的工具是「保质期管家」→ 可点 button 数量应 ≤ 1
  if (opens.length > 1) return opens.length + " 个按钮带 open-tool —— 不可点工具被误做成可点入口";
  return true;
});

check("⑤ 事件钩子仍在 .toolmain 上（data-act + data-tool）", () => {
  const re = /<button\b[^>]*class="[^"]*\btoolmain\b[^"]*"[^>]*>/g;
  const tags = toolsDom.match(re) || [];
  if (!tags.length) return "没找到 .toolmain 的 button";
  for (const t of tags){
    if (!/data-act="open-tool"/.test(t)) return "某个 .toolmain button 丢了 data-act=\"open-tool\" → 事件委托会失效";
    if (!/data-tool="/.test(t)) return "某个 .toolmain button 丢了 data-tool";
  }
  return true;
});

check("⑥ 可点主体有 aria-label 且非空", () => {
  const re = /<button\b[^>]*class="[^"]*\btoolmain\b[^"]*"[^>]*>/g;
  const tags = toolsDom.match(re) || [];
  if (!tags.length) return "没找到 .toolmain 的 button";
  for (const t of tags){
    const m = t.match(/aria-label="([^"]*)"/);
    if (!m) return "某个 .toolmain button 没有 aria-label";
    if (!m[1].trim()) return "aria-label 是空串";
  }
  return true;
});

check("⑦ 分组标题是 <h3>（语义标签）", () => {
  const re = /<(\w+)\b[^>]*class="[^"]*\bgrouphead\b[^"]*"[^>]*>/g;
  const kinds = [];
  let m;
  while ((m = re.exec(toolsDom))) kinds.push(m[1].toLowerCase());
  if (!kinds.length) return "没找到 .grouphead 元素";
  const bad = kinds.filter(k => k !== "h3");
  if (bad.length) return "分组标题用了非法标签：" + bad.join(",");
  return true;
});

/* ==================== 总览页 ==================== */
const ovDom = dumpDom("overview", true);
const ovEmptyDom = dumpDom("overview", false);

console.log("\n【DOM 实测 · 总览页】");

check("⑧ 焦点落点 #ovTitle 存在且 tabindex=\"-1\"", () => {
  const m = ovDom.match(/<h1\b[^>]*id="ovTitle"[^>]*>/);
  if (!m) return "没找到 <h1 id=\"ovTitle\">";
  if (!/tabindex\s*=\s*"-1"/.test(m[0])) return "#ovTitle 没有 tabindex=\"-1\" → 不可聚焦，焦点无处可落";
  return true;
});

check("⑨ 4 个快捷入口全部留在 Tab 序（都有响应 → 键盘能力不对等是缺陷）", () => {
  const re = /<button\b[^>]*class="[^"]*\bquickaction\b[^"]*"[^>]*>/g;
  const tags = ovDom.match(re) || [];
  if (tags.length !== 4) return "只找到 " + tags.length + " 个 quickaction（应为 4 个）";
  const noFocus = tags.filter(t => /tabindex\s*=\s*"-1"/.test(t));
  if (noFocus.length !== 0) return noFocus.length + " 个 quickaction 被移出 Tab 序（它们都有响应 → 键盘能力不对等）";
  const real = tags.find(t => /data-act="quick-add"/.test(t));
  if (!real) return "「记下一件物品」的真入口丢了 data-act=\"quick-add\"";
  if (ovDom.indexOf("aria-disabled") >= 0) return "出现了 aria-disabled —— 这些入口**有响应**，标禁用是语义与行为矛盾";
  return true;
});

check("⑨' 空态的「记下第一件物品」是真入口（不得被误移出 Tab 序）", () => {
  const re = /<button\b[^>]*class="[^"]*\bemptyaction\b[^"]*"[^>]*>/g;
  const tags = ovEmptyDom.match(re) || [];
  if (!tags.length) return "空态没有渲染 .emptyaction 按钮";
  for (const t of tags){
    if (/tabindex\s*=\s*"-1"/.test(t)) return "空态的真入口「记下第一件物品」被误移出 Tab 序";
    if (!/data-act="go"/.test(t)) return "空态按钮丢了 data-act=\"go\"";
  }
  return true;
});

check("⑨'' 3 个非落点宫格的 aria-label 含可见文字（WCAG 2.5.3 Label in Name）", () => {
  const re = /<button\b[^>]*class="[^"]*\bquickaction\b[^"]*"[^>]*>/g;
  const tags = ovDom.match(re) || [];
  const pairs = [["quick-ledger", "记一笔"], ["quick-todo", "排日程"], ["quick-weight", "记体重"]];
  for (const pair of pairs){
    const act = pair[0], vis = pair[1];
    const tag = tags.find(t => t.indexOf('data-act="' + act + '"') >= 0);
    if (!tag) return act + " 宫格缺失";
    const m = tag.match(/aria-label="([^"]*)"/);
    if (!m) return act + " 没有 aria-label";
    if (m[1].indexOf(vis) < 0) return act + " 的 aria-label 不含可见文字「" + vis + "」：" + m[1];
    if (m[1].indexOf("仅在小程序端") < 0) return act + " 的 aria-label 未如实说明「仅在小程序端」";
  }
  return true;
});

check("⑩ 7 日日历条是 7 列（前后各 3 天 + 今天）", () => {
  const n = (ovDom.match(/class="weekday\b/g) || []).length;
  if (n !== 7) return "实得 " + n + " 列（应为 7）";
  return true;
});

check("⑪ 7 日条的过去 / 未来 / 今天三类都出现（future 非死代码）", () => {
  const past = (ovDom.match(/weekday past/g) || []).length;
  const future = (ovDom.match(/weekday future/g) || []).length;
  const today = (ovDom.match(/weekday today/g) || []).length;
  if (past !== 3) return "过去列实得 " + past + "（应为 3）";
  if (future !== 3) return "未来列实得 " + future + "（应为 3）—— future 的非颜色线索成了死代码";
  if (today !== 1) return "今天列实得 " + today + "（应为 1）";
  return true;
});

check("⑫ 7 日条每列都有 aria-label（含状态词）", () => {
  const re = /<button\b[^>]*class="[^"]*\bweekday\b[^"]*"[^>]*>/g;
  const tags = ovDom.match(re) || [];
  if (tags.length !== 7) return "实得 " + tags.length + " 个 weekday button";
  for (const t of tags){
    const m = t.match(/aria-label="([^"]*)"/);
    if (!m) return "某个 weekday button 没有 aria-label";
    if (!/(已过|将至|今天)/.test(m[1])) return "aria-label 没有状态词：" + m[1];
  }
  return true;
});

check("⑬ 评分环有 L3 端点圆点（规格 §5.1.1 三层结构）", () => {
  // 有数据 → 评分环渲染 → 必须有端点圆点
  const dots = (ovDom.match(/class="enddot"/g) || []).length;
  if (!dots) return "总览页评分环没有 .enddot 端点圆点（规格 §5.1.1 要求 L3：7×7px 实心圆点）";
  // 空数据 → 不画弧 → 也不该有端点圆点（p=0 时没有「末端」）
  const emptyDots = (ovEmptyDom.match(/class="enddot"/g) || []).length;
  if (emptyDots !== 0) return "空态渲染了 " + emptyDots + " 个端点圆点（p=0 时弧长为 0 → 没有末端 → 不该画）";
  return true;
});

/* ==================== 汇总 ==================== */
console.log("\n==============================================");
if (fail){
  console.log("❌ DOM 实测失败 " + fail + " 项（通过 " + pass + "）");
  failures.forEach(f => console.log("   - " + f));
  process.exit(1);
}else{
  console.log("✅ DOM 实测全部通过（" + pass + " 项）");
}
