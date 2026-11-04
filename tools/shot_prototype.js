#!/usr/bin/env node
/**
 * tools/shot_prototype.js —— **原型多页面视觉走查截图器**（r66）
 * ============================================================================
 *
 * ## 为什么需要它
 * ---------------------------------------------------------------------------
 * 本机**没有 Playwright 模块**（`npx playwright --version` 能返回版本号，但项目
 * `node_modules` 里没有 `playwright`）→ 常规的「脚本驱动浏览器截图」走不通。
 * → 改用 **headless Chrome 的 `--screenshot` 一次性截图** + **URL 片段驱动页面切换**。
 *
 * ## 怎么切页
 * ---------------------------------------------------------------------------
 * 原型是单页应用（`UI.page` 决定渲染哪个页面）。→ 在 `index.html` 里挂一个
 * **仅在 `?shot=` 参数存在时生效**的钩子：读完 URL 参数后切页并注入种子数据。
 * 这个钩子**只在带 `shot` 参数时启动**，正常访问路径完全不受影响。
 *
 * ⚠️ **D-186**：`?shot=ia` / `?shot=ia-scroll` / `?shot=ia-entry` 三个新值对应
 *   **今日总览**的三个取景（冷启动落地 / 下滚 / 入口区特写）——它们都是**同一个页面**
 *   （`UI.page = "overview"`），靠**滚动取景**区分（`SHOT_SCROLL` 锚点）。
 *
 * ## 用法
 * ---------------------------------------------------------------------------
 *   node tools/shot_prototype.js [输出目录]
 *   默认输出到 /tmp/shots
 */
"use strict";

const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const ROOT = path.resolve(__dirname, "..");
const CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const OUT = process.argv[2] || "/tmp/shots";
const PROTO = "file://" + path.join(ROOT, "prototype", "index.html");

/**
 * 走查页面清单 —— 每一项 = [文件名, 原型页面 id（`?shot=` 的值）, 是否注入种子数据]
 *
 * ⚠️ **D-186（2026-11-03）· 清单随 IA 重构换血**：
 *   原第一条 `01-tools`（工具箱页）随**工具箱页退役**而失效（该视图已不存在 → 截出来是空屏）。
 *   → 换成**今日总览的新四图**（与 2026-11-03-7 轮实拍的四个口径一一对应）：
 *     ① `ia`        → **冷启动落地**：今日总览首屏（评分卡 + 五模块入口区）
 *     ② `ia-scroll` → **今日总览下滚**：既有块仍在（即将过期 / 前后 7 天 / 今日待办 / 本月收支）
 *     ③ `ia-entry`  → **五模块入口区特写**（四模块卡 + 百宝箱一行合并卡）
 *     ④ `home`      → **工具内页头「返回今日总览」**（保质期管家首页的返回箭头）
 *   ⚠️ **条目数守恒**（4 → 4）：被换掉的是「工具箱页」那一条，不是新增。
 *   ⚠️ 原 `04-home-empty`（空态）这一条**本轮未保留** → 空态视觉覆盖暂缺（见本轮交接说明）。
 */
const PAGES = [
  ["01-coldstart-overview",       "ia",        true],
  ["02-overview-scroll",          "ia-scroll", true],
  ["03-entry-closeup",            "ia-entry",  true],
  ["04-tool-header-back-overview","home",      true],
  // ⚠️ **D-188（2026-11-04）· 四模块并入后的走查项**：
  //   模块页用**带前缀**的走查值（`ledger:home` / `todo:list` / `weight:home` / `kit:home`）
  //   → 由整合原型里的**模块段自己**处理（主原型的走查钩子不介入带前缀的值）。
  ["05-module-ledger-home",       "ledger:home", false],
  ["06-module-todo-list",         "todo:list",   false],
  ["07-module-weight-home",       "weight:home", false],
  ["08-module-kit-home",          "kit:home",    false],
  // ⚠️ **「模块 → 返回今日总览」**：Chrome CLI 没法点按钮 → 用**真实原型的一份副本**
  //   注入一段「加载后点 `[data-mnav]`」的脚本（点的是**真的那个返回浮标**）→ 截到的就是返回后的总览。
  ["09-module-back-to-overview",  "__MODBACK__", false]
];

/**
 * D-188 · 「模块 → 返回今日总览」走查项用的**原型副本**：
 *   只在**副本**尾部追加一段「加载后点 `[data-mnav]`」的脚本 → 走的是**真的返回链路**
 *   （主原型的 document 点击分发 → `__MERGE_NAV__.exit()`）。
 * ⚠️ 源原型 `prototype/index.html` **不被改动**。
 */
function modBackCopy(){
  const src = fs.readFileSync(path.join(ROOT, "prototype", "index.html"), "utf8");
  const inject = `
<script>
/* D-188 走查注入：点模块内的「‹ 总览」入口 → 走真实返回链路 */
(function(){
  function hit(){
    var b = document.querySelector("#pg-ledger [data-mnav]");
    if (b) { b.click(); return true; }
    return false;
  }
  if (!hit()) setTimeout(hit, 120);
})();
<\/script>
`;
  const out = "/tmp/merge5_modback.html";
  fs.writeFileSync(out, src.replace("</body>", inject + "</body>"));
  // ⚠️ **必须把 L1（core.js）一起放到同目录** —— 原型的 `<script src="core.js">` 是**相对引用**
  //   → 副本放到 /tmp 而 core.js 不在旁 → L1 加载失败 → 页面直接白屏（实测踩过）。
  fs.copyFileSync(path.join(ROOT, "prototype", "core.js"), "/tmp/core.js");
  return out;
}

function shot(name, page, seed){
  const isBack = page === "__MODBACK__";
  const base = isBack ? "file://" + modBackCopy() : PROTO;
  const q = isBack ? "?shot=ledger%3Ahome" : "?shot=" + encodeURIComponent(page) + "&seed=" + (seed ? "1" : "0");
  const url = base + q;
  const out = path.join(OUT, name + ".png");
  execFileSync(CHROME, [
    "--headless", "--disable-gpu", "--no-sandbox", "--hide-scrollbars",
    "--force-device-scale-factor=2",
    "--window-size=1440,1000",
    "--virtual-time-budget=2500",
    "--screenshot=" + out,
    url
  ], { stdio: ["ignore", "ignore", "pipe"] });
  return { name, out, bytes: fs.statSync(out).size };
}

function main(){
  if (!fs.existsSync(CHROME)){
    console.error("✗ 找不到 Chrome：" + CHROME);
    process.exit(2);
  }
  fs.mkdirSync(OUT, { recursive: true });
  for (const [name, page, seed] of PAGES){
    try{
      const r = shot(name, page, seed);
      console.log("✓ " + r.name + "  " + r.bytes + " bytes  " + r.out);
    }catch(e){
      console.log("✗ " + name + " 截图失败：" + String(e.message).slice(0, 120));
    }
  }
}

if (require.main === module) main();
module.exports = { PAGES };
