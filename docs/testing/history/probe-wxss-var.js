/**
 * docs/testing/history/probe-wxss-var.js —— **一次性探针**：实测小程序端 WXSS 里 `var(--x)` 到底展不展开
 * ============================================================================
 *
 * **归档说明（2026-11-02，文档迁移批 E；原位置 `.e2e/probe-wxss-var.js`）**：
 *   - 结论：2026-10-29 实测 **EXPANDED**（模拟器内 `var()` 展开成功，fallback 生效）。结论已固化进
 *     `docs/requirements/project/history/snapshots/2026-10-29-施工地图.md` §3.7（原 docs/design/00-施工地图.md:229）
 *     与 `.workbuddy/memory/2026-10-29.md` §7；决定台账 `docs/requirements/history/decisions.md` D-143。
 *   - 性质：UI 重设计线（r65 暖纸调性 B1）的一次性运行时探针，与 2026-10-28-defect-fix-e2e 周期无关，
 *     故按「历史归 history」放测试根 history/，不进 cycles/。
 *   - **为何不放 tools/（迁移后同样不得放）**：`tools/` 文件数（180）被 DoD 103 机器守卫锁定
 *     （docs/requirements/handoff.md §3.3 基线表 / docnums countFiles），任何新增文件都会触发工具文件数漂移；
 *     当初选择 `.e2e/` 而非 `tools/` 正是为此（D-143），迁移后沿用同一理由落在 docs/testing/history/。
 *   - 下方 ROOT 已按新层级重算（history → testing → docs → 仓库根，上跳 3 级；原 .e2e/ 时为 1 级），
 *     其余代码一字未改；真机行为仍未验（见下「诚实边界」①）。
 *
 * **为什么需要这个探针**（本轮 B1 的技术决策依据）：
 *   PRD §14.4 原文写着「`var()` 在 WXSS 里能否展开**官方 WXSS 文档未作承诺**、
 *   社区实测结论不一（有的版本整条 `--x` 声明被**静默跳过**，**不报错**）」。
 *   → 社区结论互相矛盾（CSDN/掘金大量案例说 `page{}` + `var()` 可用；
 *     也有来源明确说「WXSS 解析器**不解析**任何选择器块内的自定义属性声明，包括 `page`」）。
 *   → **只有真实运行时能定论**。本探针就是干这件事的。
 *
 * **它怎么验**（不是看源码，是读**计算样式**）：
 *   ① 在工程副本的 `app.wxss` 末尾注入探针样式：
 *        page{ --probe-var:#123456; }
 *        .probe-var-elem{ background:var(--probe-var); }
 *        .probe-literal-elem{ background:#123456; }
 *        .probe-fallback-elem{ background:var(--probe-missing,#654321); }
 *   ② 在首页 WXML 末尾注入三个探针元素（各带唯一 class）。
 *   ③ 用 `miniprogram-automator` 读三个元素的**计算样式**（`getComputedStyle`）。
 *   ④ 判定：
 *        - `.probe-var-elem` 底色 == rgb(18,52,86) → **var() 展开成功**
 *        - `.probe-var-elem` 底色 != rgb(18,52,86) → **var() 未展开**（声明被静默跳过）
 *        - `.probe-fallback-elem` 底色 == rgb(101,67,33) → 变量缺失时 fallback 生效
 *
 * ⚠️ **诚实边界**：
 *   ① 本探针验的是**开发者工具（模拟器）**里的行为，**不等于真机**。
 *      真机（iOS/Android WebView）仍需 L3 人工验收。
 *   ② 基础库版本不同可能行为不同 → 本探针会**打印实际 libVersion**。
 *   ③ 探针在**临时工程副本**上跑，不碰仓库文件。
 *
 * **用法**：
 *   node docs/testing/history/probe-wxss-var.js
 *   node docs/testing/history/probe-wxss-var.js --keep     # 跑完保留现场（便于人工在 IDE 里看）
 *
 * **退出码**：0 = 判定完成（结论见输出）；2 = 环境不可用（**不得把降级说成结论**）
 */
"use strict";

const fs = require("fs");
const path = require("path");
const os = require("os");
const { spawnSync } = require("child_process");

const ROOT = path.join(__dirname, "..", "..", "..");   // docs/testing/history → 仓库根（迁移后重算；原 .e2e/ 时为 ".."）
const DEVTOOLS_APP = process.env.WECHAT_DEVTOOLS || "/Applications/wechatwebdevtools.app";
const ELECTRON = path.join(DEVTOOLS_APP, "Contents/MacOS/Electron");
const CLI_ENTRY = path.join(DEVTOOLS_APP, "Contents/Resources/app.asar.unpacked/js/common/cli/index.js");
const CLI_CWD = path.join(DEVTOOLS_APP, "Contents/Resources/app.asar.unpacked");
const AUTO_PORT = Number(process.env.L2_PORT || 19219);
const WS_ENDPOINT = "ws://127.0.0.1:" + AUTO_PORT;
const PROJ_DIR = path.join(os.tmpdir(), "cc-helper-var-probe");

const KEEP = process.argv.indexOf("--keep") >= 0;
const sleep = ms => new Promise(r => setTimeout(r, ms));

/* -------------------------------------------------- 官方 CLI 包装脚本的 bootstrap 内联版 */
const BOOTSTRAP = [
  "const path=require('path');",
  "let p=process.argv[1];",
  "if(/Electron/i.test(path.basename(p))){const m=process.argv.slice(2);",
  "if(m[0]==='--electron'){m.shift();}",
  "process.argv=[p].concat(m);}",
  "require(process.argv[1]);"
].join("");

function devtoolsCli(args, opts){
  opts = opts || {};
  const logPath = path.join(os.tmpdir(), "cc-helper-varprobe-cli-" + process.pid + ".log");
  let fd = null;
  try{
    fd = fs.openSync(logPath, "w");
    const res = spawnSync(ELECTRON, ["-e", BOOTSTRAP, CLI_ENTRY].concat(args), {
      cwd: CLI_CWD, timeout: opts.timeout || 180000,
      stdio: ["ignore", fd, fd],
      env: Object.assign({}, process.env, { ELECTRON_RUN_AS_NODE: "1" })
    });
    let out = "";
    try{ out = fs.readFileSync(logPath, "utf8"); }catch(e){ out = ""; }
    return { ok: res.status === 0, status: res.status, out: out };
  }catch(e){
    return { ok: false, status: -1, out: "（CLI 调用异常：" + e.message + "）" };
  }finally{
    if (fd !== null){ try{ fs.closeSync(fd); }catch(e){} }
    try{ fs.rmSync(logPath, { force: true }); }catch(e){}
  }
}

/* ------------------------------------------------------------------ AppID 探测 */
/** 开发者工具的数据目录（每个登录账号一个）。 */
function devtoolsDataDirs(){
  const base = path.join(os.homedir(), "Library/Application Support/微信开发者工具");
  if (!fs.existsSync(base)) return [];
  return fs.readdirSync(base)
    .map(d => path.join(base, d, "WeappLocalData"))
    .filter(p => fs.existsSync(p));
}
/**
 * 在任意嵌套结构里找「项目登记条目」。
 * ⚠️ 实际形状是 `{ "<工程路径>": { appId, appName, compileType, … } }` —— 候选在**第二层**。
 */
function findAppidEntry(node, depth){
  depth = depth || 0;
  if (!node || typeof node !== "object" || depth > 6) return null;
  if (Array.isArray(node)){
    for (const v of node){ const r = findAppidEntry(v, depth + 1); if (r) return r; }
    return null;
  }
  if (node.appId && node.appName){
    if (!/测试号/.test(node.appName)) return null;          // ⚠️ 只用测试号，绝不碰正式小程序
    if (node.compileType && node.compileType !== "weapp") return null;
    return { appid: node.appId, appName: node.appName };
  }
  for (const v of Object.values(node)){
    const r = findAppidEntry(v, depth + 1);
    if (r) return r;
  }
  return null;
}
function detectTestAppid(){
  for (const dir of devtoolsDataDirs()){
    let files;
    try{ files = fs.readdirSync(dir).filter(f => /^localstorage_.*\.json$/.test(f)); }
    catch(e){ continue; }
    for (const f of files){
      let j;
      try{ j = JSON.parse(fs.readFileSync(path.join(dir, f), "utf8")); }catch(e){ continue; }
      const hit = findAppidEntry(j);
      if (hit) return hit;
    }
  }
  return null;
}

/* --------------------------------------------------------------- 探针样式注入 */
const PROBE_CSS = `

/* ===== 探针（由 docs/testing/history/probe-wxss-var.js 注入 · 仅临时工程副本） ===== */
page{ --probe-var:#123456; }
.probe-var-elem{ background:var(--probe-var); }
.probe-literal-elem{ background:#123456; }
.probe-fallback-elem{ background:var(--probe-missing,#654321); }
`;

function prepareProject(appid){
  try{ fs.rmSync(PROJ_DIR, { recursive: true, force: true }); }catch(e){}
  fs.mkdirSync(PROJ_DIR, { recursive: true });
  fs.cpSync(path.join(ROOT, "miniprogram"), path.join(PROJ_DIR, "miniprogram"), { recursive: true });

  // ① 注入探针样式
  const appWxss = path.join(PROJ_DIR, "miniprogram", "app.wxss");
  fs.appendFileSync(appWxss, PROBE_CSS, "utf8");

  // ② 注入探针元素到首页 WXML
  const homeWxml = path.join(PROJ_DIR, "miniprogram", "pages", "home", "index.wxml");
  const probeEls = `
<view class="probe-var-elem"></view>
<view class="probe-literal-elem"></view>
<view class="probe-fallback-elem"></view>
`;
  let wxml = fs.readFileSync(homeWxml, "utf8");
  // 插到最后一个 </view> 之前不可靠 → 直接追加到末尾（WXML 允许根节点多个子元素）
  wxml = wxml.replace(/<\/view>\s*$/, probeEls + "</view>\n");
  if (wxml.indexOf("probe-var-elem") < 0) wxml = wxml + probeEls;
  fs.writeFileSync(homeWxml, wxml, "utf8");

  // ③ AppID
  const cfg = JSON.parse(fs.readFileSync(path.join(ROOT, "project.config.json"), "utf8"));
  cfg.appid = appid;
  fs.writeFileSync(path.join(PROJ_DIR, "project.config.json"), JSON.stringify(cfg, null, 2), "utf8");
  return PROJ_DIR;
}

/* --------------------------------------------------------------------- 主流程 */
(async function main(){
  console.log("========================================================");
  console.log("探针：WXSS 里 var(--x) 到底展不展开？（真实运行时）");
  console.log("========================================================");

  console.log("\n【环境体检】");
  if (!fs.existsSync(ELECTRON) || !fs.existsSync(CLI_ENTRY)){
    console.log("  ✗ 开发者工具 CLI 不可用：" + DEVTOOLS_APP);
    console.log("\n❌ 环境不可用 → **本探针未验**（不得把降级说成结论）");
    process.exit(2);
  }
  console.log("  ✓ 开发者工具 CLI 可用");
  const found = detectTestAppid();
  if (!found){
    console.log("  ✗ 找不到可用 AppID");
    console.log("\n❌ 环境不可用 → **本探针未验**");
    process.exit(2);
  }
  console.log("  ✓ AppID：" + found.appid + "  " + found.appName);

  console.log("\n【准备】");
  devtoolsCli(["close", "--project", PROJ_DIR], { timeout: 60000 });
  prepareProject(found.appid);
  console.log("  临时工程：" + PROJ_DIR);
  console.log("  起开发者工具自动化（端口 " + AUTO_PORT + "）…");

  const autoArgs = ["auto"];
  const idePort = process.env.L2_IDE_PORT;
  if (idePort) autoArgs.push("--port", String(idePort));
  autoArgs.push("--project", PROJ_DIR, "--auto-port", String(AUTO_PORT), "--trust-project");
  let cli = devtoolsCli(autoArgs, { timeout: 600000 });
  if (!/autoPort/.test(cli.out)){
    console.log("  （第一次没起来，等 10 秒重试）…");
    await sleep(10000);
    cli = devtoolsCli(autoArgs, { timeout: 600000 });
  }
  if (!/autoPort/.test(cli.out)){
    console.log("  （两次都没起来 → 退出 IDE 重来一次）…");
    devtoolsCli(["quit"], { timeout: 120000 });
    await sleep(15000);
    cli = devtoolsCli(autoArgs, { timeout: 600000 });
  }
  if (!/autoPort/.test(cli.out)){
    console.log("  ✗ CLI 没能起自动化端口");
    console.log("\n❌ 环境不可用 → **本探针未验**");
    if (!KEEP){ try{ fs.rmSync(PROJ_DIR, { recursive: true, force: true }); }catch(e){} }
    process.exit(2);
  }
  console.log("  ✓ 自动化端口已开");

  const automator = require("miniprogram-automator");
  let mp;
  try{ mp = await automator.connect({ wsEndpoint: WS_ENDPOINT }); }
  catch(e){
    console.log("  ✗ 连不上自动化端口：" + e.message);
    console.log("\n❌ 环境不可用 → **本探针未验**");
    if (!KEEP){ try{ fs.rmSync(PROJ_DIR, { recursive: true, force: true }); }catch(e){} }
    process.exit(2);
  }
  console.log("  ✓ 已连接小程序运行时\n");

  // 读基础库版本
  let libVersion = "(未知)";
  try{
    const sys = await mp.callWxMethod("getSystemInfoSync");
    if (sys && sys.SDKVersion) libVersion = sys.SDKVersion;
  }catch(e){ /* 忽略 */ }

  // 跳到首页
  try{
    await mp.reLaunch("/pages/home/index");
  }catch(e){
    console.log("  ⚠ reLaunch 首页失败：" + e.message);
  }
  await sleep(2500);

  let page;
  try{ page = await mp.currentPage(); }
  catch(e){ console.log("  ✗ 取不到当前页：" + e.message); }

  /**
   * ⚠️ **不能用 `document.querySelector`** —— 小程序运行时**没有浏览器的 document API**
   *   （实测：`document.querySelector is not a function`）。
   *   → 改用 `miniprogram-automator` 的元素 API：`page.$(sel)` + `el.style("background-color")`。
   */
  const probe = [];
  for (const sel of [".probe-var-elem", ".probe-literal-elem", ".probe-fallback-elem"]){
    const rec = { sel: sel, found: false, bg: "" };
    try{
      if (!page) throw new Error("没有当前页");
      const el = await page.$(sel);
      if (el){
        rec.found = true;
        try{ rec.bg = await el.style("background-color"); }
        catch(e){ rec.bg = "(style() 失败: " + e.message + ")"; }
      }
    }catch(e){ rec.err = String(e && e.message || e); }
    probe.push(rec);
  }

  const norm = function(c){
    if (!c) return "";
    const mm2 = /rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)/.exec(String(c));
    if (!mm2) return String(c).trim();
    return "rgb(" + mm2[1] + "," + mm2[2] + "," + mm2[3] + ")";
  };

  const VAR_OK   = "rgb(18,52,86)";    // #123456
  const FB_OK    = "rgb(101,67,33)";   // #654321

  console.log("【读计算样式】");
  console.log("  基础库版本：" + libVersion);
  for (const p of probe){
    console.log("  " + (p.found ? "·" : "✗") + " " + p.sel +
      (p.found ? ("  background-color = " + p.bg) : ("  未找到元素" + (p.err ? "（" + p.err + "）" : ""))));
  }

  const bySel = {};
  for (const p of probe) bySel[p.sel] = p;

  const varElem = bySel[".probe-var-elem"];
  const litElem = bySel[".probe-literal-elem"];
  const fbElem  = bySel[".probe-fallback-elem"];

  const varBg   = varElem && varElem.found ? norm(varElem.bg) : "";
  const litBg   = litElem && litElem.found ? norm(litElem.bg) : "";
  const fbBg    = fbElem && fbElem.found ? norm(fbElem.bg) : "";

  console.log("\n【结论】");
  let verdict = null;
  if (!varElem || !varElem.found){
    console.log("  ⚠ **探针元素没渲染出来** → 本次探测无效，不能下结论");
    console.log("     （可能是首页 WXML 根节点结构限制，或注入位置不对）");
    verdict = "INCONCLUSIVE";
  }else if (litBg !== VAR_OK){
    console.log("  ⚠ **连字面值探针都不是 " + VAR_OK + "**（实测 " + litBg + "）");
    console.log("     → 读样式的方式本身有问题（getComputedStyle 在小程序里不是浏览器 API）");
    console.log("     → 本次探测**无效**，不能下结论");
    verdict = "INCONCLUSIVE";
  }else{
    const expanded = (varBg === VAR_OK);
    console.log("  · 字面值探针 .probe-literal-elem = " + litBg + " ✅（读样式方式有效）");
    console.log("  · var() 探针   .probe-var-elem     = " + varBg);
    if (expanded){
      console.log("\n  ✅ **结论：开发者工具（模拟器）里 WXSS 的 var() 展开成功**");
      console.log("     · `page{}` 里定义的 `--probe-var` 被 `.probe-var-elem` 正常消费");
      console.log("     → 运行时方案（方案乙）在**开发者工具侧可行**");
    }else{
      console.log("\n  ❌ **结论：开发者工具（模拟器）里 WXSS 的 var() 未展开**");
      console.log("     · `var(--probe-var)` 的声明被**静默跳过**（无报错）→ 底色为空/默认");
      console.log("     → 这正是 PRD §14.4 警告的「静默跳过」现象，**实测复现**");
      console.log("     → **必须走构建期展开（方案甲）**，否则整站样式会失效");
    }
    if (fbBg){
      console.log("  · fallback 探针 .probe-fallback-elem = " + fbBg +
        (fbBg === FB_OK ? " ✅（变量缺失时 fallback 生效）" : "（≠ " + FB_OK + "）"));
    }
    verdict = expanded ? "EXPANDED" : "NOT_EXPANDED";
  }

  console.log("\n【诚实边界】");
  console.log("  · 本结论只覆盖**开发者工具（模拟器）**，**不等于真机**（iOS/Android WebView 可能不同）");
  console.log("  · 真机仍需 L3 人工验收");
  if (verdict === "NOT_EXPANDED"){
    console.log("  · 因此 B1 **必须**采用「构建期展开成字面量」（PRD §14.4 既定退路）");
  }

  try{ await mp.disconnect(); }catch(e){}
  devtoolsCli(["close", "--project", PROJ_DIR], { timeout: 60000 });
  if (!KEEP){
    try{ fs.rmSync(PROJ_DIR, { recursive: true, force: true }); }catch(e){}
    console.log("\n（临时工程已清理）");
  }else{
    console.log("\n（--keep：现场保留在 " + PROJ_DIR + "）");
  }
  console.log("\n探针结论：" + verdict);
})().catch(function(e){
  console.log("\n❌ 探针异常：" + (e && e.message || e));
  process.exit(2);
});
