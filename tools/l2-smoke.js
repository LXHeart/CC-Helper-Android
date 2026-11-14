/**
 * tools/l2-smoke.js —— **L2 页面级冒烟**（PRD §14.5「L2 页面级」/ 验收依据 A7）
 * ============================================================================
 *
 * **它验什么**：小程序端的**全部 35 个注册页**能不能打开、渲染、交互，以及几条**跨页面的业务链路**
 *   （添加 → 首页出现 + 统计卡 +1 / 删除 → 统计卡 −1 / 写盘失败 → 提示 + 不跳页 /
 *    空态三叉 / 加载态 ≠ 空态 / 冷启动恒落今日总览）。
 *   ⚠️ **r63**：C1 的路由表原先只覆盖到 r59（24 页）→ **r62 新增的 11 个页面（记账 6 + 待办 5）
 *   从没在真实运行时被打开过** → 现已全部纳入（各页用**自己的根容器类**作判据）。
 *
 * **它怎么跑**：微信开发者工具 CLI（`cli auto`）+ `miniprogram-automator`。
 *   ⚠️ **不能用官方那个 `Contents/MacOS/cli` 包装脚本** —— 它内部用 heredoc 拼 bootstrap，
 *   在沙箱环境里会报 `cannot create temp file for here document`。
 *   → 本文件**内联了同一段 bootstrap 逻辑**（`BOOTSTRAP`），直接调 Electron：
 *     `ELECTRON_RUN_AS_NODE=1 <Electron> -e "<bootstrap>" <cli/index.js> auto --project … --auto-port …`
 *
 * **AppID 是必需的**：开发者工具在**自动化模式**下会拿项目里的 AppID 去服务端查，
 *   游客占位 `touristappid` 会被拒（`formatProject reject tourist/empty appid`）。
 *   → 本脚本**不改仓库里的 `project.config.json`**，而是把工程复制到临时目录再注入真实 AppID。
 *   → AppID 来源优先级：`--appid` > 环境变量 `WECHAT_APPID` > 从开发者工具的已登录项目列表里
 *     自动挑一个「测试号」（**不碰用户的正式小程序**）。
 *
 * **用法**：
 *   node tools/l2-smoke.js                 # 自管：备工程 → 起 CLI → 跑 → 收尾
 *   node tools/l2-smoke.js --appid wxXXXX  # 指定 AppID
 *   node tools/l2-smoke.js --keep          # 跑完不清理（留现场）
 *   node tools/l2-smoke.js --check-only    # 只做环境体检（CLI / AppID / 端口）
 *
 * ⚠️ **诚实边界**（写在这里，也写进 docs/testing/L3真机验收清单.md）：
 *   ① 「冷启动落点」用 **onLaunch 重放** 口径验（同一进程内改存储 → 重放 `App.onLaunch()`），
 *      **不是**进程级冷启动：模拟器的 wx 存储在「关窗口再开」时不保证留存，
 *      开发者工具 CLI 也没有「重启小程序但不关窗口」的口子。
 *      → **进程级冷启动落点留在 L3 人工清单里**，本脚本**不**声称已验。
 *   ② 语音录入、订阅消息、麦克风、真机剪贴板等**依赖真机**的项不在本脚本范围（L3）。
 *
 * **退出码**：0 = 全绿；1 = 有检查项失败；2 = 环境不可用（会打印「L2 未验」的原因）。
 */
"use strict";

const fs = require("fs");
const path = require("path");
const os = require("os");
const { spawnSync } = require("child_process");

const ROOT = path.join(__dirname, "..");
const LS_KEY = "shelf-life-manager-v1";
const PREFS_KEY = LS_KEY + "_prefs";
const TOAST_LOG = "__l2_toasts__";

const DEVTOOLS_APP = process.env.WECHAT_DEVTOOLS || "/Applications/wechatwebdevtools.app";
const AUTO_PORT = Number(process.env.L2_PORT || 19119);
const WS_ENDPOINT = "ws://127.0.0.1:" + AUTO_PORT;

const sleep = ms => new Promise(r => setTimeout(r, ms));

/* ------------------------------------------------------------------ 参数 */
const argv = process.argv.slice(2);
function arg(name){
  const i = argv.indexOf(name);
  return (i >= 0 && argv[i + 1] && argv[i + 1][0] !== "-") ? argv[i + 1] : "";
}
const OPT = {
  appid: arg("--appid") || process.env.WECHAT_APPID || "",
  keep: argv.indexOf("--keep") >= 0,
  checkOnly: argv.indexOf("--check-only") >= 0,
  only: arg("--only")          // 只跑名字里含这个关键字的检查项（调试用）
};

/* ------------------------------------------------------------ 开发者工具 CLI */
const ELECTRON = path.join(DEVTOOLS_APP, "Contents/MacOS/Electron");
const CLI_ENTRY = path.join(DEVTOOLS_APP, "Contents/Resources/app.asar.unpacked/js/common/cli/index.js");
const CLI_CWD = path.join(DEVTOOLS_APP, "Contents/Resources/app.asar.unpacked");

/**
 * **官方 `cli` 包装脚本的 bootstrap 内联版**（避开它的 heredoc）。
 * 与 `Contents/MacOS/cli` 里的 BOOTSTRAP_JS 等价：
 *   ① 取真实 CLI 入口（`process.argv[1]`）
 *   ② 丢掉 mac 下 Electron CLI 会自己塞进来的 `--electron`
 *   ③ 把 `process.argv` 重排成 CLI 期望的形状（mac 下它从 `slice(3)` 取真实参数）
 */
const BOOTSTRAP = [
  "const cliEntry = process.argv[1];",
  "const cliArgs = process.argv.slice(2).filter(function(a){ return a !== '--electron'; });",
  "process.env.cwd = process.cwd();",
  "process.argv = [process.execPath, cliEntry, '--electron'].concat(cliArgs);",
  "require(cliEntry);"
].join("\n");

/**
 * 调开发者工具 CLI。
 *
 * ⚠️ **输出必须走临时文件，不能走管道** —— CLI 在 IDE 没起来时会把 IDE **拉成自己的子进程**，
 *   而 IDE **继承父进程的 stdout** → 管道一直被 IDE 持有 →
 *   `spawnSync` 即使**超时杀掉了 CLI 自己也返回不了**（它还在等管道 EOF）
 *   → 实测：L2 脚本整段卡死在 `cli close` 上，没有任何报错。
 *   → 改成写文件：`spawnSync` 只等直接子进程；IDE 拿着文件句柄也不影响它返回。
 *   （文件句柄本身也别关太早：IDE 可能还在往里写，先读再关。）
 */
function devtoolsCli(args, opts){
  opts = opts || {};
  const logPath = path.join(os.tmpdir(), "cc-helper-l2-cli-" + process.pid + ".log");
  let fd = null;
  try{
    fd = fs.openSync(logPath, "w");
    const res = spawnSync(ELECTRON, ["-e", BOOTSTRAP, CLI_ENTRY].concat(args), {
      cwd: CLI_CWD,
      timeout: opts.timeout || 180000,
      stdio: ["ignore", fd, fd],
      env: Object.assign({}, process.env, { ELECTRON_RUN_AS_NODE: "1" })
    });
    var out = "";
    try{ out = fs.readFileSync(logPath, "utf8"); }catch(e){ out = ""; }
    return { ok: res.status === 0, status: res.status, out: out };
  }catch(e){
    return { ok: false, status: -1, out: "（CLI 调用异常：" + e.message + "）" };
  }finally{
    if (fd !== null){ try{ fs.closeSync(fd); }catch(e){} }
    try{ fs.rmSync(logPath, { force: true }); }catch(e){}   // 删不掉就留着（沙箱对 /tmp 的 unlink 有 EPERM）
  }
}

function devtoolsAvailable(){
  if (!fs.existsSync(ELECTRON)) return false;
  if (!fs.existsSync(CLI_ENTRY)) return false;
  const r = devtoolsCli(["--help"], { timeout: 60000 });
  return /cli\s+open|Commands:/.test(r.out) || r.ok;
}

/* -------------------------------------------------------------- AppID 解析 */
function devtoolsDataDirs(){
  const base = path.join(os.homedir(), "Library/Application Support/微信开发者工具");
  if (!fs.existsSync(base)) return [];
  return fs.readdirSync(base)
    .map(d => path.join(base, d, "WeappLocalData"))
    .filter(p => fs.existsSync(p));
}

/**
 * 从开发者工具的**已登录项目列表**里挑一个「测试号」。
 * ⚠️ **只挑 appName 含「测试号」的** —— 绝不拿用户的正式小程序 AppID 去跑自动化。
 * @returns {{appid:string, appName:string, projectPath:string}|null}
 */
function detectTestAppid(){
  for (const dir of devtoolsDataDirs()){
    let files;
    try{ files = fs.readdirSync(dir).filter(f => /^localstorage_.*\.json$/.test(f)); }
    catch(e){ continue; }
    for (const f of files){
      let j;
      try{ j = JSON.parse(fs.readFileSync(path.join(dir, f), "utf8")); }
      catch(e){ continue; }
      const hit = findAppidEntry(j);
      if (hit) return hit;
    }
  }
  return null;
}

/**
 * 在任意嵌套结构里找「项目登记条目」。
 * ⚠️ 项目列表的实际形状是 `{ "<工程路径>": { appId, appName, compileType, … } }` ——
 *   候选对象在**第二层**，只扫一层会漏掉（踩过一次）。
 */
function findAppidEntry(node, depth){
  depth = depth || 0;
  if (!node || typeof node !== "object" || depth > 6) return null;
  if (Array.isArray(node)){
    for (const v of node){
      const r = findAppidEntry(v, depth + 1);
      if (r) return r;
    }
    return null;
  }
  if (node.appId && node.appName){
    if (!/测试号/.test(node.appName)) return null;              // ⚠️ 只用测试号
    if (node.compileType && node.compileType !== "weapp") return null;
    return { appid: node.appId, appName: node.appName, projectPath: node.projectPath || "" };
  }
  for (const v of Object.values(node)){
    const r = findAppidEntry(v, depth + 1);
    if (r) return r;
  }
  return null;
}

/* --------------------------------------------------------------- 临时工程 */
/**
 * ⚠️ **备工程的目录必须是固定的**（不是 mkdtemp 随机名）——
 *   实测事故（r25）：开发者工具**同一时刻只能挂一个自动化工程**。
 *   第二次 `cli auto` 去打开**另一个路径**的工程时，IDE 的自动化桥接会错乱：
 *   `wx.reLaunch` 立刻失败（`Uncaught [object Object]`）、`Page.getData` 直接超时
 *   → **7 项检查全红，但一条业务代码都没错**（纯环境假红，最容易把人带去改正确代码）。
 * → 固定目录 + 每次先 `cli close` 同一个路径 → IDE 里**永远只有一个**自动化工程。
 * ⚠️ **随机目录还有一个副作用**：跑完 `cleanup()` 把目录删了，IDE 里却还留着一条
 *   指向已删路径的「幽灵工程」→ 下一轮又开一个新路径 → 幽灵越积越多 → 迟早撞上上面的问题。
 */
const L2_PROJECT_DIR = path.join(os.tmpdir(), "cc-helper-l2-project");

function prepareProject(appid){
  const tmp = L2_PROJECT_DIR;
  try{ fs.rmSync(tmp, { recursive: true, force: true }); }
  catch(e){ console.log("  （旧临时目录清理失败，将直接覆盖：" + e.message + "）"); }
  fs.mkdirSync(tmp, { recursive: true });
  fs.cpSync(path.join(ROOT, "miniprogram"), path.join(tmp, "miniprogram"), { recursive: true });
  const cfg = JSON.parse(fs.readFileSync(path.join(ROOT, "project.config.json"), "utf8"));
  cfg.appid = appid;
  fs.writeFileSync(path.join(tmp, "project.config.json"), JSON.stringify(cfg, null, 2));
  return tmp;
}

/**
 * 关掉该工程在 IDE 里的自动化会话（释放端口 + 避免与新会话桥接打架）。
 * ⚠️ **必须用同一个路径** —— IDE 是按工程路径记账的。
 */
function closeProject(dir){
  const r = devtoolsCli(["close", "--project", dir], { timeout: 60000 });
  return r;
}

function cleanup(dir){
  try{ fs.rmSync(dir, { recursive: true, force: true }); }
  catch(e){ console.log("  （临时目录清理失败，可手动删：" + dir + "）"); }
}

/* --------------------------------------------------------------- 检查框架 */
const results = [];
/** 小程序运行时的 console / 未捕获异常（失败时附在消息后面，否则只能靠猜）。 */
const APP_LOGS = [];
async function check(name, fn){
  if (OPT.only && name.indexOf(OPT.only) < 0){ console.log("  · " + name + "（按 --only 跳过）"); return; }
  try{
    await fn();
    results.push({ name, ok: true });
    console.log("  ✓ " + name);
  }catch(e){
    const tail = APP_LOGS.slice(-4).map(l => " | " + l).join("");
    results.push({ name, ok: false, msg: e.message + tail });
    console.log("  ✗ " + name + " → " + e.message + tail);
  }
}
function assert(cond, msg){ if (!cond) throw new Error(msg || "断言失败"); }
function assertEq(actual, expected, what){
  if (actual !== expected) throw new Error((what || "值") + " 期望 " + JSON.stringify(expected) + "，实际 " + JSON.stringify(actual));
}

/* ----------------------------------------------------------------- 主流程 */
(async function main(){
  console.log("========================================================");
  console.log("L2 页面级冒烟（PRD §14.5 / 验收依据 A7）");
  console.log("========================================================");

  /* ---- 环境体检 ---- */
  console.log("\n【环境体检】");
  if (!devtoolsAvailable()){
    console.log("  ✗ 微信开发者工具 CLI 不可用：" + DEVTOOLS_APP);
    console.log("\n❌ 环境不可用 → **L2 未验**（不得把降级说成已验）");
    process.exit(2);
  }
  console.log("  ✓ 开发者工具 CLI 可用：" + DEVTOOLS_APP);

  let appid = OPT.appid;
  let appName = "（命令行指定）";
  if (!appid){
    const found = detectTestAppid();
    if (!found){
      console.log("  ✗ 找不到可用的测试号 AppID");
      console.log("      自动化模式不接受游客占位 AppID（touristappid）。");
      console.log("      请用 --appid <你的测试号 AppID> 或设置环境变量 WECHAT_APPID。");
      console.log("\n❌ 环境不可用 → **L2 未验**");
      process.exit(2);
    }
    appid = found.appid;
    appName = found.appName + "（自动挑选）";
  }
  console.log("  ✓ AppID：" + appid + "  " + appName);

  if (OPT.checkOnly){
    console.log("\n✅ 环境体检通过（--check-only，未跑检查项）");
    process.exit(0);
  }

  /* ---- 备工程 + 起 CLI ---- */
  console.log("\n【准备】");
  // ⚠️ **先把同一个路径的旧自动化会话关掉**（见 L2_PROJECT_DIR 的说明）
  console.log("  关掉旧的自动化会话…");
  closeProject(L2_PROJECT_DIR);
  const projDir = prepareProject(appid);
  console.log("  临时工程：" + projDir);
  console.log("  起开发者工具自动化（端口 " + AUTO_PORT + "）…");
  // ⚠️ **IDE 的 HTTP 服务端口**：开发者工具没被用户手动拉起时，CLI 要靠 `--port`
  //   才能把它拉起来（实测：IDE 是 CLI 自己启动的 → 必须显式给 `--port`，
  //   否则 `cli auto` 会报「wait IDE port timeout」）。
  //   → 允许用环境变量 `L2_IDE_PORT` 指定；不指定就沿用 CLI 的自动发现。
  const idePort = process.env.L2_IDE_PORT;
  const autoArgs = ["auto"];
  if (idePort) autoArgs.push("--port", String(idePort));
  autoArgs.push("--project", projDir, "--auto-port", String(AUTO_PORT), "--trust-project");
  // ⚠️ **给足超时 + 允许重试一次** ——
  //   IDE 刚被 `cli close` 关掉工程时，下一次 `cli auto` 可能要**冷启动整个 IDE**
  //   （实测：冷启动 + 编译工程 > 5 分钟）→ 原来的 300s 超时会**把 CLI 杀掉**，
  //   结果是「没能起自动化端口」——**看起来像环境不可用，其实只是慢**。
  let cli = devtoolsCli(autoArgs, { timeout: 600000 });
  if (!/autoPort/.test(cli.out)){
    console.log("  （第一次没起来，等 10 秒重试一次）…");
    await sleep(10000);
    cli = devtoolsCli(autoArgs, { timeout: 600000 });
  }
  if (!/autoPort/.test(cli.out)){
    // ⚠️ **第三级兜底：整体退出 IDE 再来一次** ——
    //   实测：连续多次「关工程 → 开工程」会让 IDE 的自动化桥接卡住
    //   （`cli auto` 停在「Using AppID」之后不动 → 端口永远不开）。
    //   → `cli quit` 是唯一能把它清回干净状态的手段（**会关掉用户的 IDE 窗口**，可重开）。
    console.log("  （两次都没起来 → 退出 IDE 重来一次）…");
    devtoolsCli(["quit"], { timeout: 120000 });
    await sleep(15000);
    cli = devtoolsCli(autoArgs, { timeout: 600000 });
  }
  if (!/autoPort/.test(cli.out)){
    console.log("  ✗ CLI 没能起自动化端口：");
    console.log(cli.out.split("\n").slice(-12).map(l => "      " + l).join("\n"));
    console.log("\n❌ 环境不可用 → **L2 未验**");
    if (!OPT.keep) cleanup(projDir);
    process.exit(2);
  }
  console.log("  ✓ 自动化端口已开：" + AUTO_PORT);

  const automator = require("miniprogram-automator");
  let mp;
  try{
    mp = await automator.connect({ wsEndpoint: WS_ENDPOINT });
  }catch(e){
    console.log("  ✗ 连不上自动化端口：" + e.message);
    console.log("\n❌ 环境不可用 → **L2 未验**");
    if (!OPT.keep) cleanup(projDir);
    process.exit(2);
  }
  console.log("  ✓ 已连接小程序运行时\n");

  // 抓小程序运行时的 console / 未捕获异常（页面卡在加载态时，异常就在这里）
  try{
    mp.on("console", function(log){
      let s;
      try{
        if (typeof log === "string") s = log;
        else if (log && Array.isArray(log.args)) s = log.args.map(a => typeof a === "string" ? a : JSON.stringify(a)).join(" ");
        else if (log && log.message) s = log.message;
        else s = JSON.stringify(log);
      }catch(e){ s = String(log); }
      APP_LOGS.push(String(s).slice(0, 300));
      if (APP_LOGS.length > 60) APP_LOGS.shift();
    });
    mp.on("exception", function(e){
      let s = "";
      try{ s = (e && (e.message || e.errMsg)) || JSON.stringify(e); }catch(_){ s = String(e); }
      APP_LOGS.push("[exception] " + String(s).slice(0, 300));
      if (APP_LOGS.length > 60) APP_LOGS.shift();
    });
  }catch(e){ /* 老版本 automator 可能没有这两个事件 —— 不影响主流程 */ }

  /* ---- 工具函数（闭包里的 mp） ---- */
  const TOASTS = [];
  async function seedDb(db, prefs){
    await mp.callWxMethod("setStorageSync", LS_KEY, JSON.stringify(db));
    await mp.callWxMethod("setStorageSync", PREFS_KEY, JSON.stringify(prefs || {}));
  }
  async function readDb(){
    const raw = await mp.callWxMethod("getStorageSync", LS_KEY);
    if (!raw) return null;
    try{ return JSON.parse(raw); }catch(e){ return null; }
  }
  /**
   * 读 storage 里的一个值（**兼容「对象」与「JSON 字符串」两种回值**）。
   * ⚠ `callWxMethod` 的回值走 websocket 序列化：`wx.setStorage` 存的是**对象**时，
   *   `getStorageSync` 回的可能是**对象**；而桩里自己写进去的可能是**字符串**（见 `toastTexts`）。
   *   → 两种都要认，否则同一条断言在两种写法下结论不同（假红 / 假绿）。
   * @param {*} raw 回值
   * @returns {*} 解析后的值；解析不出来返回 null
   */
  function parseStored(raw){
    if (raw === null || raw === undefined) return null;
    if (typeof raw === "object") return raw;
    if (typeof raw !== "string") return null;
    const s = raw.trim();
    if (!s) return null;
    try{ return JSON.parse(s); }catch(e){ return null; }
  }
  function baseDb(over){
    return Object.assign({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: false,          // 关掉连续录入 → 保存后回首页（§5.2）
      // ⚠️ **D-187 · 夹具里不再有 `defaultTool`**（T-project-006 收口）：「设为默认工具」功能已整体删除 →
      //   **冷启动落点恒为今日总览**（D-186）→ 夹具里留这个键只会让人误以为落点还能被它影响。
      //   「存量旧库仍带这个键也不分流」的那一条由 **C7 用例显式加键**验（不在通用夹具里）。
      lastCategory: null, lastShelfByCat: {},
      deviceId: "d-l2-smoke", categories: [], items: []
    }, over || {});
  }
  /** 重放冷启动的落点判定：`App.onLaunch()` 会重跑「读盘 → 落点决策 → reLaunch」。 */
  async function replayColdStart(){
    await mp.evaluate(function(){ getApp().onLaunch(); });
    await sleep(1200);
  }
  async function tap(page, selector){
    const el = await page.$(selector);
    assert(el, "找不到元素 " + selector);
    await el.tap();
  }
  /**
   * 页面路径比较（**automator 回的 `path` 没有前导斜杠**：`pages/todo/index`，不是 `/pages/todo/index`）。
   * ⚠️ 写成 `p.path === "/pages/xxx"` → **永远不成立** → 检查项假红，且报错信息看不出是「路径写错」。
   * @param {Object} p 页面对象（`mp.currentPage()` / `mp.pageStack()` 的一项）
   * @param {string} route 路由（带不带前导斜杠都行）
   * @returns {boolean}
   */
  function isRoute(p, route){
    if (!p || !p.path) return false;
    return String(p.path).replace(/^\//, "") === String(route || "").replace(/^\//, "");
  }
  /** 当前页的路由（**取不到就返回空串**，不抛 —— 页面被销毁时它会抛）。 */
  async function currentRoute(){
    try{ const p = await mp.currentPage(); return (p && p.path) || ""; }
    catch(e){ return ""; }
  }
  /** 当前页是不是某个路由（取不到当前页一律算「不是」）。 */
  async function isCurrent(route){
    try{ return isRoute(await mp.currentPage(), route); }
    catch(e){ return false; }
  }
  /**
   * 给一步操作标上名字。
   * ⚠️ **为什么必须标**：automator 的报错（`No context found for objectId N`）
   *   **不告诉你是哪一步炸的** → 排查时只能反复二分试错（实测为此连跑 5 轮 L2）。
   * @param {string} name 步骤名
   * @param {Function} fn 这一步要做的事
   */
  async function step(name, fn){
    try{ return await fn(); }
    catch(e){ throw new Error("【" + name + "】" + ((e && e.message) || e)); }
  }
  /**
   * 等「冷启动落点」那一跳走完。
   *
   * ⚠️ **为什么必须等**：`app.js` 的 `onLaunch` 在读盘兑现后会 `wx.reLaunch(落点)` ——
   *   那是**异步**的（等 `globalData.ready`）→ 在 L2 里它可能在检查项**正开着某个页面**的时候
   *   才落地 → **把整栈换掉**（页面句柄随之失效 → 后续调用报
   *   「No context found for objectId N」，看不出真相）。
   *   → 这里等 `globalData.ready` 兑现（读盘完了）**再**多等一拍，让那一次 reLaunch 落地。
   *
   * @returns {string} 当前的落地路由
   */
  async function waitColdStartSettled(){
    await mp.evaluate(function(){
      var app = getApp();
      if (!app || !app.globalData){ return; }
      app.globalData.__l2Ready = false;
      var r = app.globalData.ready;
      if (r && r.then){
        r.then(function(){ app.globalData.__l2Ready = true; }, function(){ app.globalData.__l2Ready = true; });
      }else{
        app.globalData.__l2Ready = true;
      }
    });
    await waitFor(async () => {
      const done = await mp.evaluate(function(){
        var app = getApp();
        return !!(app && app.globalData && app.globalData.__l2Ready);
      });
      return !!done;
    }, 10000, "等冷启动读盘兑现超时");
    await sleep(1200);          // 让那一次 reLaunch 落地
    return await currentRoute();
  }
  async function waitFor(fn, timeout, what){
    const t0 = Date.now();
    for (;;){
      if (await fn()) return true;
      if (Date.now() - t0 > (timeout || 8000)) throw new Error((what || "条件") + " 超时未满足");
      await sleep(250);
    }
  }
  /** 统计卡三张的合计（§5.1 F1.2：「日期无效」「已处理」不计入任何一张卡）。 */
  function statTotal(d){
    return (d.stats || []).reduce((s, x) => s + (Number(x.n) || 0), 0);
  }
  async function statSnapshot(){
    const page = await mp.reLaunch("/pages/home/index");
    await waitFor(async () => (await page.data()).loading === false, 8000, "首页渲染");
    const d = await page.data();
    return { page, d, total: statTotal(d) };
  }
  async function toastTexts(){
    const raw = await mp.callWxMethod("getStorageSync", TOAST_LOG);
    if (!raw) return [];
    try{ const a = JSON.parse(raw); return Array.isArray(a) ? a.map(x => x.title) : []; }
    catch(e){ return []; }
  }
  /**
   * 🔴 **r71 · 第七轮：按 `data-id` 定位工具卡（不能用数组下标！）**
   * ---------------------------------------------------------------------------
   * ⚠️ **T-project-006 已退役**：原工具箱页（D-186 · 生产路由已删）上的「工具卡」不再存在 →
   *   本函数（`findToolCard`）**随该页一起退役删除**，C9 / C16 改用下面的 `findDrawerRow`
   *   （今日总览「模块」抽屉的行）。下面保留 r71 的教训原文，供后来者理解「为什么必须按 id 命中」。
   *
   * **症状（r71 首次实跑 L2 时暴露）**：C9（百宝箱）/ C16（瘦了么）**稳定报红**，
   *   症状是「进入百宝箱目录页 超时未满足」/「进入瘦了么首页 超时未满足」——
   *   点「进入」后页面栈里**根本没有目标页**。
   *
   * **根因（不是应用缺陷，是测试脚本自己的索引口径错位）**：
   *   - 页面 data 里有**两个数组**：`cards`（**平铺**，顺序 = `core.TOOLS` 顺序 + kit + weight）
   *     与 `groups`（**分组**，顺序 = `TOOL_GROUPS` 定义顺序）。
   *   - **WXML 只渲染 `groups`**（`wx:for="{{groups}}"` → 内层 `wx:for="{{group.cards}}"`），
   *     → **DOM 里 `.tool` 的顺序 = `TOOL_GROUPS` 顺序**：
   *     `expiry, countdown | ledger, todo, weight | kit`
   *   - 而 `cards` 数组的顺序是：`expiry, ledger, todo, countdown | kit, weight`
   *     → **kit 与 weight 的位置恰好对调**（kit 在 cards 里是第 5 个，在 DOM 里是第 6 个）。
   *   - 老代码用 `cardEls[cards.indexOf("kit")]` → **拿 DOM 的第 5 个 = weight** →
   *     点进的是**瘦了么**而不是百宝箱 → 等不到 kit 页 → 超时。
   *   - C16 同理：拿 DOM 的第 6 个 = kit → 点进百宝箱 → 等不到 weight 页 → 超时。
   *
   * ⚠️ **两边都是「对的」**：应用渲染顺序是 PRD §5.8 F8.2 明确要求的（分组顺序）；
   *   `cards` 数组只是数据查找用的平铺副本，**不参与渲染** → 应用行为完全正确。
   *   → **要修的是测试脚本，不是应用代码**（改应用会引发文档数字漂移 → 自我锁死链）。
   *
   * ✅ **修法**：**从 DOM 里按 `data-id` 找那一行**，不依赖任何下标假设。
   *   → 以后再调分组顺序 / 加工具，**这个测试都不会再假红**。
   */
  /**
   * 🔴 **T-project-006 · 按 `data-id` 定位今日总览「模块抽屉」里的那一行**
   * ---------------------------------------------------------------------------
   * **为什么不能用下标**：抽屉五行的顺序是**规格的一部分**（保质期 / 记账 / 待办 / 瘦了么 / 百宝箱，
   *   project prd §4.4.1）→ 但「按第几行点」在增删模块时会**静默点错行**（同 r71 踩过的坑）。
   *   → 一律**按 `data-id` 命中**（`.drawer-row` 上的 `data-id="{{item.id}}"`）。
   *
   * ⚠️ **抽屉是 `wx:if` 渲染的** → **必须先打开抽屉**（点 `.modbtn`）再找行，
   *   否则 `page.$$(".drawer-row")` 恒空 → 看起来像「模块入口没了」。
   */
  async function findDrawerRow(page, moduleId){
    const rowEls = await page.$$(".drawer-row");
    for (let i = 0; i < rowEls.length; i++){
      let id = "";
      try{ id = await rowEls[i].attribute("data-id"); }catch(e){ id = ""; }
      if (id === moduleId) return rowEls[i];
    }
    return null;
  }
  /**
   * 装 toast 捕获（模拟器里 toast 是一闪而过的 UI，抓不到 → 只能拦 `wx.showToast`）。
   * ⚠️ **必须按需重装**：开发者工具的 unmock（`restoreWxMethod`）会把**同一个方法**的桩撤掉，
   *   而 `App.mockWxMethod` 的「无参数」形态是否只撤一个方法，行为随版本而异 →
   *   实测「先 restore 别的方法 → 后面 showToast 的桩就没了」→ **toast 永远抓不到**。
   * → 所以**每个要用 toast 的检查项都自己重装一次**，不依赖别的检查项留下的状态。
   *
   * ⚠️⚠️ **拦截函数的 key 必须是「函数体里的字面量」** ——
   *   automator 是把 `fn.toString()` 的**源码文本**丢进小程序运行时执行的
   *   （`App.mockWxMethod` → `{method, functionDeclaration: e.toString()}`）
   *   → **外层 Node 作用域的常量在运行时那边根本不存在**
   *   → `ReferenceError: TOAST_LOG is not defined` → 被自己的 catch 吞掉 → **一个 toast 都记不下来**
   *   → 症状是检查项报「保存后的 toast 超时未满足」，**看着像应用没弹提示，其实是没抓到**（实测踩过）。
   * → 修法：用 `new Function` 把 key **拼进函数体**（单一事实源，不会两处写死而漂移）。
   */
  function makeToastMock(){
    const body = [
      "var KEY = " + JSON.stringify(TOAST_LOG) + ";",
      "var arr = wx.getStorageSync(KEY);",
      "if (typeof arr === 'string') arr = JSON.parse(arr || '[]');",
      "if (!Array.isArray(arr)) arr = [];",
      "arr.push({ title: options.title, icon: options.icon });",
      "wx.setStorageSync(KEY, JSON.stringify(arr));",
      "if (options.success) options.success({});",
      "return true;"
    ].join("\n");
    return new Function("options", body);
  }
  async function startToastCapture(){
    await mp.mockWxMethod("showToast", makeToastMock());
  }
  async function clearToasts(){
    await mp.callWxMethod("setStorageSync", TOAST_LOG, "[]");
  }

  try{
    await startToastCapture();
    await clearToasts();

    /* =============================================================== 检查项 */

    // ⚠️ **名字里不写页数**：这一条先后写成「七页」「十九页」，每次加页都要手改 → 已漂过两次
    //   → 改成「全部注册页」，页数只由下面的 `routes` 表决定 → 不会再漂。
    await check("C1 全部注册页都能打开并渲染出关键节点", async () => {
      const now = new Date();
      const iso = now.getFullYear() + "-" + String(now.getMonth() + 1).padStart(2, "0") + "-" + String(now.getDate()).padStart(2, "0");
      const itemId = "i_l2_detail";
      await seedDb(baseDb({
        items: [{ id: itemId, name: "L2 详情用物品", cat: "c_food", prod: iso,
          shelfVal: 30, shelfUnit: "d", openDate: "", openVal: "", openUnit: "m",
          directExpiry: "", note: "", createdAt: Date.now(), alerted: "", ackAt: null,
          handledAt: null, demo: false }]
      }));
      await replayColdStart();
      const routes = [
        // —— 今日总览页（r69 · PRD §5.9）—— **冷启动固定第一页**（D-186）
        //   ⚠️ **原工具箱页 `/pages/tools/index` 已退役、生产路由已删**（D-186 / D-213 · T-project-003）
        //   → 路由表里**不再有它**；总览提为**表首**（它就是冷启动落点）。
        //   落点选**根容器** `.ov-page`
        //   （在加载态 / 空态 / 错误态 / 正常态下**都在** → 不用等任何数据、不用造记录）。
        //   ⚠️ **不选 `.herocard`**：它在 `score === null`（全空数据）时**不渲染**
        //   → 拿它当落点会误判成「页面打不开」。
        ["/pages/overview/index", ".ov-page"],
        ["/pages/home/index", ".brandhead"],
        ["/pages/add/index", ".seg"],
        ["/pages/detail/index?id=" + itemId, ".ring"],
        ["/pages/settings/index", ".page"],
        ["/pages/category/index", ".page"],
        ["/pages/alert/index", ".page"],
        // —— 百宝箱各页（r39 起）—— ⚠️ **不带 `?mode=`**：`mp.reLaunch` 带查询串时
        //   `page.path` 会含 `?` → 上面的落点断言会误判 → 各页都有默认模式（unit/compress/grid）✓
        ["/pages/kit/index", ".item"],
        ["/pages/kit/calc", ".res"],
        ["/pages/kit/img", ".empty"],
        ["/pages/kit/collage", ".empty"],
        ["/pages/kit/photo", ".empty"],
        ["/pages/kit/beads", ".empty"],
        // —— 开发者工具页（r45）—— 落点选 `.tabs`（六个切换 tab，**永远在**，
        //   不用等任何数据；其余子工具的内容靠 L3 真机项验）
        ["/pages/kit/devtool", ".tabs"],
        // —— 二维码页（r46）—— 落点选 `.stage-wrap`（画布台面，**永远在**，
        //   不用等任何数据；出码与「扫得出」靠 L3 真机项验 R7 / R11）
        ["/pages/kit/qrcode", ".stage-wrap"],
        // —— 亲戚关系页（r47）—— 落点选 `.steps`（12 个关系原子的 chip 容器，**永远在**，
        //   不用等任何数据；多层叠加 / 「算不了」的报错 / 空白防护靠 L3 真机项验）
        ["/pages/kit/kinship", ".steps"],
        // —— 农历页（r48）—— 落点选 `.date-btn`（日期选择器的按钮，**永远在**，
        //   不用等任何数据；农历 / 干支 / 节气的**值对不对**靠 C10 端到端对账验）
        ["/pages/kit/lunar", ".date-btn"],
        // —— 瘦了么 6 页（r57）—— 落点选 `.wt-page`（**六个页面的根容器**，
        //   在加载态 / 空态 / 错误态 / 正常态下**都在** → 不用等任何数据、不用造记录）。
        //   ⚠️ **详情页不带 `?id=`**：id 不对时它显示「记录已不存在」错误态，
        //   但根容器 `.wt-page` **仍然在** → C1 验的是「打得开、渲染得出来」，
        //   **「id 对不对、记录在不在」由 C16 之外的 L3 真机项验**。
        ["/pages/weight/index", ".wt-page"],
        ["/pages/weight/add", ".wt-page"],
        ["/pages/weight/stats", ".wt-page"],
        ["/pages/weight/list", ".wt-page"],
        ["/pages/weight/detail", ".wt-page"],
        ["/pages/weight/settings", ".wt-page"],
        // —— 瘦了么语音页（r59 · 阶段三 S3）—— 同样落点 `.wt-page`。
        //   ⚠️ **未配密钥时它必须照样渲染出根容器**（诚实降级 = 展示「需密钥」说明），
        //   **不能白屏** —— 否则 L2 这一项会误报成「页面打不开」。
        ["/pages/weight/voice", ".wt-page"],
        // —— 记账 6 页（r62）—— 落点选**各页自己的根容器**（在加载态 / 空态 / 错误态下都在
        //   → 不用等任何数据、不用造记录）→ 验的是「打得开、渲染得出来」。
        //   ⚠️ **详情页不带 `?id=`**：id 不对时它显示「记录已不存在」错误态，但根容器仍在。
        ["/pages/ledger/index", ".lg-page"],
        ["/pages/ledger/add", ".lg-page"],
        ["/pages/ledger/capture", ".ledger-page"],
        ["/pages/ledger/stats", ".ledger-page"],
        ["/pages/ledger/detail", ".ledger-detail-page"],
        ["/pages/ledger/settings", ".ledger-settings-page"],
        // —— 待办 5 页（r62）—— 同样只验「打得开、渲染得出来」。
        ["/pages/todo/index", ".todo-page"],
        ["/pages/todo/add", ".todo-add-page"],
        ["/pages/todo/capture", ".td-page"],
        ["/pages/todo/detail", ".td-page"],
        ["/pages/todo/export", ".td-page"]
      ];
      for (const [route, sel] of routes){
        // ⚠️ **通道抖动容错（r63）**：`mp.reLaunch()` 与 `page.data()` 也可能撞上开发者工具偶发的
        //   「timeout waiting for automator response」—— 下面 `page.$()` 那段早就为同一类抖动做了容错，
        //   但**打开页面**这一步没有 → 一次抖动就让整条 C1 判红 → **闸门不可信**。
        //   → 这里同样重试；**重试用尽仍失败 = 真失败**，且错误里**必须带路由名**。
        let page = null, lastErr = null;
        for (let attempt = 0; attempt < 3 && !page; attempt++){
          try { page = await mp.reLaunch(route); lastErr = null; }
          catch(e){ lastErr = e; page = null; await sleep(900); }
        }
        if (!page){
          throw new Error("打不开 " + route + "（重试 3 次仍失败）：" +
            ((lastErr && lastErr.message) || String(lastErr)));
        }
        if (process.env.CCH_L2_TRACE) console.log("      · " + route);
        assert(!/\?/.test(page.path) || page.path.indexOf("detail") >= 0, "落点路由与预期不符：" + page.path + "（期望 " + route + "）");
        let d = null;
        for (let attempt = 0; attempt < 3 && !d; attempt++){
          try { d = await page.data(); } catch(e){ lastErr = e; d = null; await sleep(900); }
        }
        assert(d && typeof d === "object", route + " 渲染不出 data" +
          (d === null ? "（重试 3 次仍超时：" + ((lastErr && lastErr.message) || "") + "）" : ""));
        // ⚠️ **只在页面**有**布尔 `loading` 字段时**才等它 —— 百宝箱各页**没有** `loading`
        //   （它们同步渲染，没有加载态）→ 原写法 `loading === false` 对 `undefined` 恒假
        //   → 白等 8 秒后**误报超时**（r39 加百宝箱页后一直没在有开发者工具的机器上跑过）。
        //   → 有 `loading` 的页面**照等**（home / add / detail …）→ 判据没有放松。
        if (typeof d.loading === "boolean"){
          await waitFor(async () => (await page.data()).loading === false, 8000, route + " 的加载态没结束");
        }
        // ⚠️ **必须等节点出现，不能只查一次**（r27 实测踩到）：
        //   `lazyCodeLoading: "requiredComponents"` 下，页面刚 `loading === false` 时，
        //   组件**可能还没注入完** → `page.$()` 返回 null → 报「缺少关键节点」→ **假红**
        //   （实测：同一个 C1，单跑绿、全量跑红过一次 → 这种抖动会让验收闸不可信）。
        //   → 轮询等它出现；超时仍没有 = 真缺 → 照样判红（**不是**把判据改松）。
        let el = null;
        await waitFor(async () => {
          // ⚠️ **瞬时的自动化通道错误不算「节点缺失」** —— 开发者工具偶发
          //   「timeout waiting for automator response」（实测：同一批里 C1、C6 各挂过一次，
          //   挂的项每次都不同 → 是**通道抖动**，不是页面缺节点）→ 这里吞掉它、继续等。
          try { el = await page.$(sel); } catch(e){ el = null; }
          return !!el;
        }, 8000, route + " 缺少关键节点 " + sel);
        assert(el, route + " 缺少关键节点 " + sel);
      }
    });

    await check("C2 加载态 ≠ 空态（数据未就绪不得显示「还没有物品」）", async () => {
      // ⚠️ **不要 mock `wx.getStorage`** —— 模拟器会把 mock 的**返回值**当作 success 回灌，
      //   读盘照样「成功」→ 页面照样渲染 → 测不到「未就绪」。（实测踩过：mock 返回 true，
      //   于是 load() 拿到一个布尔值、判定为损坏并重置成空库，页面照常显示空态。）
      // → 直接把 `app.globalData.ready` 换成**永不 settle 的 Promise**：
      //   这正是 app 表达「数据还没到」的方式（onLaunch 里它就是这么来的），
      //   页面只认这个信号 → 应当只停在加载态。
      await mp.evaluate(function(){
        getApp().globalData.ready = new Promise(function(){ /* 永不 settle = 数据未就绪 */ });
      });
      const page = await mp.reLaunch("/pages/home/index");
      await sleep(1800);
      const d = await page.data();
      assertEq(d.loading, true, "数据未就绪时的 loading");
      assert(!d.emptyKind, "数据未就绪时出现了空态分叉：" + d.emptyKind);
      assert(!d.emptyTitle, "数据未就绪时出现了空态标题：" + d.emptyTitle);
      assertEq((d.list || []).length, 0, "数据未就绪时的列表长度");
    });

    await check("C3 空态三叉分叉正确（none / deleted / filtered）", async () => {
      // —— 叉 1：从来没有过物品 → none
      await seedDb(baseDb(), { everAdded: 0 });
      await replayColdStart();
      let page = await mp.reLaunch("/pages/home/index");
      await waitFor(async () => (await page.data()).loading === false, 8000, "首页渲染");
      let d = await page.data();
      assertEq(d.emptyKind, "none", "空态分叉（从未录入过）");
      assertEq(d.emptyTitle, "还没有物品", "空态标题（从未录入过）");

      // —— 叉 2：有过、后来删光了 → deleted（曾录入件数只增不减）
      await seedDb(baseDb(), { everAdded: 3 });
      await replayColdStart();
      page = await mp.reLaunch("/pages/home/index");
      await waitFor(async () => (await page.data()).loading === false, 8000, "首页渲染");
      d = await page.data();
      assertEq(d.emptyKind, "deleted", "空态分叉（曾录入后删光）");

      // —— 叉 3：筛选后为空 → filtered
      await tap(page, ".stat.expired");
      await sleep(600);
      d = await page.data();
      assertEq(d.emptyKind, "filtered", "空态分叉（筛选后为空）");
    });

    await check("C4 添加物品成功 → 首页出现该件且统计卡 +1", async () => {
      await seedDb(baseDb(), { everAdded: 0 });
      await replayColdStart();
      const before = await statSnapshot();
      assertEq(before.total, 0, "添加前的统计卡合计");

      const page = await mp.reLaunch("/pages/add/index");
      await waitFor(async () => (await page.data()).loading === false, 8000, "添加页渲染");
      const d0 = await page.data();
      const today = new Date();
      const iso = today.getFullYear() + "-" + String(today.getMonth() + 1).padStart(2, "0") + "-" + String(today.getDate()).padStart(2, "0");
      // 表单字段用 setData 灌（自绘日历的逐格点击属 L3 人工项），**保存按钮是真点**
      await page.setData({ form: Object.assign({}, d0.form, {
        name: "L2 新物品", cat: "c_food", prod: iso, shelfVal: "30", shelfUnit: "d"
      })});
      await startToastCapture();
      await clearToasts();
      await tap(page, ".btn-primary.save");
      await waitFor(async () => (await toastTexts()).length > 0, 8000, "保存后的 toast");
      const toasts = await toastTexts();
      assert(toasts.indexOf("已保存") >= 0, "保存成功的 toast 不对：" + JSON.stringify(toasts));
      assert(toasts.indexOf("保存失败，请重试") < 0, "保存居然失败了：" + JSON.stringify(toasts));

      // —— 首页出现该件
      const after = await statSnapshot();
      assertEq(after.total, before.total + 1, "保存后的统计卡合计");
      const names = (after.d.list || []).map(x => x.name);
      assert(names.indexOf("L2 新物品") >= 0, "首页列表里没有新物品：" + JSON.stringify(names));
    });

    await check("C5 删除一件 → 统计卡 −1 且 toast 与实际条数一致", async () => {
      let before = await statSnapshot();
      // ⚠️ **必须能独立跑**（`node tools/l2-smoke.js --only C5`）——
      //   单独跑时库里没有东西可删 → 报「前置不对」= 把「只跑一项」这条路堵死了。
      //   → 库里空就先造一件（造完**重新取快照**，前置才准）。
      if (!before.total){
        const now = new Date();
        const iso0 = now.getFullYear() + "-" + String(now.getMonth() + 1).padStart(2, "0") + "-" + String(now.getDate()).padStart(2, "0");
        await seedDb(baseDb({
          items: [{ id: "i_l2_delete", name: "L2 待删物品", cat: "c_food", prod: iso0,
            shelfVal: 30, shelfUnit: "d", openDate: "", openVal: "", openUnit: "m",
            directExpiry: "", note: "", createdAt: Date.now(), alerted: "", ackAt: null,
            handledAt: null, demo: false }]
        }), { everAdded: 1 });
        await replayColdStart();
        before = await statSnapshot();
      }
      assert(before.total >= 1, "没有可删除的物品（前置不对）");
      const target = (before.d.list || [])[0];

      const detail = await mp.reLaunch("/pages/detail/index?id=" + target.id);
      await waitFor(async () => (await detail.data()).loading === false, 8000, "详情页渲染");
      await startToastCapture();
      await clearToasts();
      // ⚠️ **二次确认弹窗用 mock 自动「确定」** —— 驱动模拟器的原生弹窗（`mp.native().confirmModal()`）
      //   在当前开发者工具版本上会**超时**（等不到弹窗响应）→ 整条检查项假红。
      //   → 改成 mock `wx.showModal` 直接**返回** `{confirm:true}`：
      //   **mock 函数的返回值就是 success 回灌的内容**（实测：`return {confirm:true}`
      //   → 应用的 success 回调收到 `{confirm:true,cancel:false}`）。
      //   → 确认弹窗本身是 UI 细节；这里要验的是「删除 → 统计卡 −1 + toast 与实际条数一致」。
      await mp.mockWxMethod("showModal", function(){ return { confirm: true, cancel: false }; });
      try{
        await tap(detail, ".btn-danger.op");
        await waitFor(async () => (await toastTexts()).length > 0, 10000, "删除后的 toast");
        const toasts = await toastTexts();
        assert(toasts.indexOf("已删除 1 件物品") >= 0, "删除的 toast 与实际条数不一致：" + JSON.stringify(toasts));
        assert(toasts.indexOf("保存失败，请重试") < 0, "删除居然失败了：" + JSON.stringify(toasts));
      }finally{
        await mp.restoreWxMethod("showModal");
      }

      const after = await statSnapshot();
      assertEq(after.total, before.total - 1, "删除后的统计卡合计");
      const names = (after.d.list || []).map(x => x.name);
      assert(names.indexOf(target.name) < 0, "删掉的东西还在列表里：" + JSON.stringify(names));
    });

    await check("C6 写盘失败 → 提示「保存失败，请重试」且停留当前页、不谎报成功", async () => {
      await seedDb(baseDb(), { everAdded: 0 });
      await replayColdStart();
      const page = await mp.reLaunch("/pages/add/index");
      await waitFor(async () => (await page.data()).loading === false, 8000, "添加页渲染");
      const d0 = await page.data();
      await page.setData({ form: Object.assign({}, d0.form, {
        name: "L2 写盘失败用例", cat: "c_food", prod: "2026-01-01", shelfVal: "30", shelfUnit: "d"
      })});

      // 桩：主键写盘一律失败（§14.4 ①：失败在 fail 回调里）
      // ⚠️ **失败必须用「返回值」表达** —— 开发者工具的 mock 桥接是
      //   「拿 mock 函数的返回值当 success 回灌；返回值带 `errMsg` 才走 fail」
      //   （实测：调 `options.fail({...})` **会被忽略** → 应用收到的是**成功** →
      //   保存竟然成功了 → 出现「写盘失败了却提示『已保存』」这种**假绿**）。
      await mp.mockWxMethod("setStorage", function(){ return { errMsg: "setStorage:fail l2-mocked" }; });
      try{
        await startToastCapture();
        await clearToasts();
        const before = (await mp.pageStack()).map(p => p.path);
        await tap(page, ".btn-primary.save");
        await waitFor(async () => (await toastTexts()).length > 0, 8000, "写盘失败后的 toast");
        const toasts = await toastTexts();
        assert(toasts.indexOf("保存失败，请重试") >= 0, "没有提示「保存失败，请重试」：" + JSON.stringify(toasts));
        assert(toasts.indexOf("已保存") < 0, "写盘失败了却提示「已保存」：" + JSON.stringify(toasts));
        assert(toasts.indexOf("已保存，继续录入下一件") < 0, "写盘失败了却提示「已保存，继续录入下一件」：" + JSON.stringify(toasts));
        // —— **恰好一条** toast（PRD DoD 19：「同一保存动作只允许一条 toast，失败后不得再弹任何其他提示」）
        //   `wx.showToast` 是**单实例**（后一条覆盖前一条）→ 多弹的那条会把「保存失败，请重试」**顶掉**
        //   → 用户看到的是另一句话，**根本看不出保存失败**。
        //   ⚠️ 静态闸（minicheck）只挡得住「失败分支里再弹」；
        //   「写盘之前先弹了一条 + 写盘又失败」这种**顺序性**重复只有这里能抓 → 两边互补。
        assertEq(toasts.length, 1, "写盘失败后的 toast 条数（PRD DoD 19：同一保存动作只允许一条 toast）");
        // —— 停留当前页，不跳页
        const after = (await mp.pageStack()).map(p => p.path);
        assertEq(after.join(">"), before.join(">"), "写盘失败后的页面栈");
        // —— 表单不清空（用户不用重填）
        const d = await page.data();
        assertEq(d.form.name, "L2 写盘失败用例", "写盘失败后表单里的物品名");
      }finally{
        await mp.restoreWxMethod("setStorage");
      }
    });

    await check("C7 冷启动**恒落今日总览**（存量 `defaultTool` 也不分流 · D-186/D-187）", async () => {
      // —— 造一份**带存量 `defaultTool` 的旧库**（v4 之前的老用户）——
      //   ⚠️ **为什么专门造这个键**：D-187 之后「设为默认工具」功能整体删除 → **落点恒定** →
      //   → 「库里还留着 defaultTool 会不会把我分流到别的工具」是**唯一**还值得在运行时验的一条。
      //   → 键**只在这一条用例里显式加**（通用夹具里已按 D-187 删掉）。
      await seedDb(baseDb({ defaultTool: "expiry" }));
      // —— 冷启动到今日总览（平台把 `app.json` 的 `pages[0]` 当冷启动首页）——
      const page = await mp.reLaunch("/pages/overview/index");
      await waitFor(async () => (await page.data()).loading === false, 8000, "今日总览渲染");
      // —— 重放冷启动（读盘 → 落点判定）——
      await replayColdStart();
      await waitColdStartSettled();

      // —— 判据①：**app.js 不再决定落点**（`globalData.landing` 已随 D-186/D-187 删除）——
      const hasLanding = await mp.evaluate(() => ("landing" in (getApp().globalData || {})));
      assertEq(hasLanding, false,
        "app.globalData 不得再有 landing 字段（落点恒为今日总览，不由 app.js 分流）");

      // —— 判据②：**重放冷启动后仍停在今日总览**（存量 defaultTool 不分流）——
      //   ⚠️ 这条**不是恒真**：一旦有人把「按 defaultTool 分流 + wx.reLaunch」加回来，
      //   这里就会跳到 `/pages/home/index` → 判红（正是 D-187 要防的复活）。
      assert(await isCurrent("/pages/overview/index"),
        "重放冷启动后必须仍停在今日总览（落点恒定，不按 defaultTool 分流）；当前页：" + (await currentRoute()));

      // —— 判据③：存量 `defaultTool` 键被**迁移清掉**（schema v5 · D-187）——
      //   ⚠️ 迁移是**内存里**做的（零写盘，随下一次正常保存惰性落盘）→ 必须读**读盘兑现物**
      //     `app.globalData.ready` 的 `db`，**不能**读原始 storage（原始 JSON 里那个键还在）。
      await mp.evaluate(function(){
        const app = getApp();
        app.globalData.__l2Db = null;
        const r = app.globalData.ready;
        if (r && r.then){
          r.then(function(res){ app.globalData.__l2Db = (res && res.db) ? res.db : null; },
                 function(){ app.globalData.__l2Db = null; });
        }
      });
      await waitFor(async () => await mp.evaluate(() => !!getApp().globalData.__l2Db),
        8000, "读盘兑现");
      const db = await mp.evaluate(() => getApp().globalData.__l2Db);
      assert(db, "读不到读盘兑现物（app.globalData.ready 的 db）");
      assert(!("defaultTool" in db),
        "存量 defaultTool 键必须被迁移清理（D-187 · schema v5）——它已无语义，留着就是脏数据");
    });

    await check("C8 连续录入模式开启 → 保存后**停留添加页** + 清空「这一件」的字段 + 预填上次分类（DoD 41 / §3.1）", async () => {
      // ⚠️ **基准 DB 写死 `continuousMode: false`** → C4 跑的只是「关闭」那条路，
      //   **连续录入这条分支从来没被 L2 跑过** → 静态闸守得住、真实页面这条路却是空的 → 这里补上。
      await seedDb(baseDb({ continuousMode: true }), { everAdded: 0 });
      await replayColdStart();
      const page = await mp.reLaunch("/pages/add/index");
      await waitFor(async () => (await page.data()).loading === false, 8000, "添加页渲染");
      const d0 = await page.data();
      const now = new Date();
      const iso = now.getFullYear() + "-" + String(now.getMonth() + 1).padStart(2, "0") + "-" + String(now.getDate()).padStart(2, "0");
      await page.setData({ form: Object.assign({}, d0.form, {
        name: "L2 连续录入件", cat: "c_food", prod: iso, shelfVal: "30", shelfUnit: "d"
      })});
      await startToastCapture();
      await clearToasts();
      await tap(page, ".btn-primary.save");
      await waitFor(async () => (await toastTexts()).length > 0, 8000, "保存后的 toast");
      const toasts = await toastTexts();
      assert(toasts.indexOf("已保存，继续录入下一件") >= 0, "连续录入的成功 toast 不对：" + JSON.stringify(toasts));
      // ⚠️ **必须精确相等** —— 「已保存，继续录入下一件」**包含**「已保存」→ 用 indexOf 会误判
      assert(toasts.filter(function(t){ return t === "已保存"; }).length === 0,
        "连续录入模式**不得**弹普通「已保存」（那是回首页那条路的提示）：" + JSON.stringify(toasts));

      // —— 仍停留在添加页（没有跳回首页）
      // ⚠️ `pageStack()` 的 `path` **没有前导斜杠**（`pages/add/index`）→ 不能写成 `/pages/add/index`
      const stack = (await mp.pageStack()).map(p => p.path);
      assert(stack.some(function(p){ return /(^|\/)pages\/add\/index$/.test(p); }),
        "连续录入保存后应当仍停留在添加页，页面栈：" + stack.join(">"));
      // —— 「这一件」的字段已清空、分类已预填（§3.1）
      const d1 = await page.data();
      assertEq(d1.form.name, "", "连续录入保存后名称必须清空");
      assertEq(d1.form.prod, "", "连续录入保存后生产日期必须清空");
      assertEq(d1.form.shelfVal, "", "连续录入保存后保质期必须清空（只给建议，不自动填）");
      assertEq(d1.form.cat, "c_food", "连续录入保存后必须预填上次的分类");
    });

    await check("C9 百宝箱：今日总览「模块」抽屉 → 目录页 → 工具页 → 逐层返回（**必须压栈**：`reLaunch` 会清栈 → 工具页返回不回目录页）", async () => {
      await seedDb(baseDb());
      await replayColdStart();
      const page = await mp.reLaunch("/pages/overview/index");
      await waitFor(async () => (await page.data()).loading === false, 8000, "今日总览渲染");

      // —— 判据①：总览的**数据里不得再有「默认工具」那套字段**（D-187 的残留守卫）——
      //   ⚠️ **等价替换说明**：旧 C9 断的是「百宝箱那张卡 `defaultable === false`」——
      //   D-187 把整个机制删了 → 那条判据已无对象 → 改为守**同一件事实的新形态**：
      //   ① 模块入口改由**抽屉**承担（下面逐条验）；② 「可设为默认」的字段**不得复活**。
      const d = await page.data();
      assert(!("cards" in d) && !("defaultable" in d) && !("isDefault" in d),
        "今日总览的数据里不得出现工具箱页那套「工具卡 / 可否设为默认」字段（D-187 · 机制已整体删除）");

      // —— 判据②：**抽屉里必须有百宝箱那一行**（模块入口可达 · F9.8 / §4.4.1）——
      await tap(page, ".modbtn");
      await waitFor(async () => (await page.data()).drawerOpen === true, 8000, "左侧模块抽屉打开");
      const rowEls = await page.$$(".drawer-row");
      assertEq(rowEls.length, 5, "模块抽屉必须渲染 5 行模块入口（保质期/记账/待办/瘦了么/百宝箱 · §4.4.1）");
      const kitRow = await findDrawerRow(page, "kit");
      assert(kitRow, "模块抽屉里找不到 data-id=\"kit\" 的那一行（百宝箱入口）");
      await kitRow.tap();
      await waitFor(async () => (await mp.pageStack()).some(p => /pages\/kit\/index$/.test(p.path)),
                    8000, "进入百宝箱目录页");
      let stack = (await mp.pageStack()).map(p => p.path);
      assert(stack.some(p => /pages\/overview\/index$/.test(p)),
        "百宝箱必须走 **navigateTo**（今日总览要留在栈里，返回才回得去）；实际栈：" + stack.join(">"));

      // —— 目录页 → 工具页（点第一个目录项）
      const kitPage = await mp.currentPage();
      const itemEls = await kitPage.$$(".item");
      assert(itemEls.length > 0, "目录页没有渲染出目录项");
      await itemEls[0].tap();
      await waitFor(async () => (await mp.pageStack()).some(p => /pages\/kit\/(img|calc|collage|photo|beads|devtool)$/.test(p.path)),
                    8000, "进入百宝箱工具页");
      stack = (await mp.pageStack()).map(p => p.path);
      assert(stack.some(p => /pages\/kit\/index$/.test(p)),
        "工具页必须**压**在目录页之上；实际栈：" + stack.join(">"));

      // —— 逐层返回：工具页 → 目录页 → 今日总览
      await mp.navigateBack();
      await waitFor(async () => !(await mp.pageStack()).some(p => /pages\/kit\/(img|calc|collage|photo|beads|devtool)$/.test(p.path)),
                    8000, "从工具页返回目录页");
      stack = (await mp.pageStack()).map(p => p.path);
      assert(stack.some(p => /pages\/kit\/index$/.test(p)), "返回后必须落在目录页；实际栈：" + stack.join(">"));
      await mp.navigateBack();
      stack = (await mp.pageStack()).map(p => p.path);
      assert(stack.some(p => /pages\/overview\/index$/.test(p)), "再返回必须落在今日总览；实际栈：" + stack.join(">"));
    });

    // ⚠️ **r57 新增**（T-project-006 改道到新 IA）：瘦了么是**今日总览「模块」抽屉里的第五行**
    //   （不进 `core.TOOLS`、不设默认工具）→
    //   这一条验两件事：① **抽屉里那一行在**（模块入口可达）；
    //   ② 点它**必须落在瘦了么首页**，且**今日总览留在栈里**（走 `navigateTo`）。
    //   ⚠️ **为什么必须留在栈里**：瘦了么有 7 个页面（首页 / 记一笔 / 趋势 / 列表 / 详情 / 设置 / 语音），
    //   `reLaunch` 会把栈清掉 → 从「记一笔」返回时回不到「瘦了么首页」（同 C9 百宝箱的教训）。
    //   ⚠️ **等价替换说明**：旧 C16 断的「瘦了么那张卡 `defaultable === false`」已随 D-187 无对象 →
    //   改为守**同一件事实的新形态**（入口行在 + 「可设为默认」的字段不得复活）。
    await check("C16 瘦了么：模块抽屉里那一行在、点进去落在首页且今日总览留在栈里", async () => {
      await seedDb(baseDb());
      await replayColdStart();
      const page = await mp.reLaunch("/pages/overview/index");
      await waitFor(async () => (await page.data()).loading === false, 8000, "今日总览渲染");
      // —— 判据①：总览数据里不得有「可设为默认」那套字段（D-187 残留守卫）——
      const d0 = await page.data();
      assert(!("defaultable" in d0) && !("isDefault" in d0),
        "今日总览的数据里不得出现「可否设为默认」的字段（D-187 · 机制已整体删除）");
      // —— 判据②：抽屉里必须有瘦了么那一行 → 点它进瘦了么首页 ——
      await tap(page, ".modbtn");
      await waitFor(async () => (await page.data()).drawerOpen === true, 8000, "左侧模块抽屉打开");
      const wtRow = await findDrawerRow(page, "weight");
      assert(wtRow, "模块抽屉里找不到 data-id=\"weight\" 的那一行（瘦了么入口）");
      await wtRow.tap();
      await waitFor(async () => (await mp.pageStack()).some(p => /pages\/weight\/index$/.test(p.path)),
                    8000, "进入瘦了么首页");
      const stack = (await mp.pageStack()).map(p => p.path);
      assert(stack.some(p => /pages\/overview\/index$/.test(p)),
        "瘦了么必须走 **navigateTo**（今日总览要留在栈里，返回才回得去）；实际栈：" + stack.join(">"));
    });

    // ⚠️ **r48 新增**：C1 只证「页面打得开、节点渲染出来了」，
    //   **证不了「渲染出来的值是对的」** —— 而农历这一族的致命风险恰恰是
    //   「**算错了还说得像模像样**」（错 1 天比报错更糟）。
    //   → 这条把**页面 data 里真正渲染出来的字**与
    //     **Node 侧直接 require L1 + i18n 算出来的字**逐字段对账：
    //     链路 = 「四裁判 → L1 → i18n 词表 → 页面渲染」，端到端闭合。
    //   → 静态闸门查的是「页面调了 L1」；**本条查的是「页面拿到的就是 L1 算的那个值」**。
    await check("C10 农历页：页面渲染出来的字必须与 L1 引擎 + i18n 词表逐字段一致（端到端对账）", async () => {
      const LUNAR = require(path.join(ROOT, "miniprogram", "utils", "lunar.js"));
      const I18N = require(path.join(ROOT, "miniprogram", "i18n", "index.js"));
      const page = await mp.reLaunch("/pages/kit/lunar");
      assert(page, "打不开 /pages/kit/lunar");
      await waitFor(async () => !!(await page.data()).hasResult, 8000, "农历页没有算出结果");
      const d = await page.data();
      const p = String(d.dateStr).split("-").map(Number);
      assert(p.length === 3 && p[0] > 1900 && p[0] <= 2100, "农历页的 dateStr 不对：" + d.dateStr);
      const res = LUNAR.lunarFromDate(p[0], p[1], p[2]);
      assert(res.ok, "L1 对页面自己的日期算不出来（页面与 L1 脱节）：" + d.dateStr);
      const D = I18N.ns("kit").lunar;
      const monthName = D.monthNames[res.lunarMonth];
      const dayName = D.dayNames[res.lunarDay];
      const lunarDayText = (res.isLeapMonth ? D.leapPrefix : "") + monthName + dayName;
      const wd = ((LUNAR.daysFromUnix(p[0], p[1], p[2]) + 4) % 7 + 7) % 7;

      const eq = (what, got, want) => assertEq(got, want, "农历页的 " + what + " 与 L1 算出来的不一致");
      eq("gregText", d.gregText, I18N.fmt(D.gregFormat, { y: p[0], m: p[1], d: p[2] }));
      eq("weekday", d.weekday, D.weekdays[wd]);
      eq("lunarText", d.lunarText, I18N.fmt(D.lunarYearFormat, { y: res.lunarYear, lunar: lunarDayText }));
      eq("lunarDayText", d.lunarDayText, lunarDayText);
      eq("ganzhiYear", d.ganzhiYear, D.ganzhi[res.ganzhiYear]);
      eq("ganzhiMonth", d.ganzhiMonth, D.ganzhi[res.ganzhiMonth]);
      eq("ganzhiDay", d.ganzhiDay, D.ganzhi[res.ganzhiDay]);
      eq("zodiac", d.zodiac, D.zodiac[res.zodiac]);
      eq("constellation", d.constellation, D.constellations[res.constellation]);
      eq("termToday", d.termToday, res.termIndex >= 0 ? D.terms[res.termIndex] : "");
      eq("nextTermText", d.nextTermText, res.nextTermIndex >= 0
        ? I18N.fmt(D.termInDays, { term: D.terms[res.nextTermIndex], n: res.nextTermDays }) : "");
      eq("prevTermText", d.prevTermText, res.prevTermIndex >= 0
        ? I18N.fmt(D.termAgoDays, { term: D.terms[res.prevTermIndex], n: res.prevTermDays }) : "");

      // —— 三条口径说明**必须真的渲染出来**（L48-2 的核心：缺任何一条都不算过）——
      //   ⚠️ **只查「非空」不够** —— 一句废话也算非空 → 必须**查关键词在不在**：
      //   「年界按正月初一」「月柱按节气」「星座按主流口径」「不做宜忌」四件事
      //   **缺任何一件，用户拿别家 App 的结果来对 → 会判定本工具「算错了」**。
      const hints = await page.$$(".hint");
      assert(hints.length >= 3, "农历页必须渲染三条口径说明，实际只渲染了 " + hints.length + " 条");
      const hintTexts = [];
      for (const h of hints){
        const t = String(await h.text()).trim();
        assert(t.length > 0, "农历页有一条口径说明是空的（用户看到空白 = 等于没写）");
        hintTexts.push(t);
      }
      const all = hintTexts.join("\n");
      for (const kw of ["正月初一", "节气", "星座", "不做"]){
        assert(all.indexOf(kw) >= 0, "农历页的口径说明里没有「" + kw + "」→ 用户无从判断该拿什么口径来对（实测：" + all.slice(0, 60) + "…）");
      }
    });

    // ⚠️ **r48 新增**：C10 验的是「今天」这一天的值对不对；
    //   但**闰月**与**按钮交互**是另一类风险（闰月漏了「闰」前缀 = 用户看不出是闰月；
    //   按钮点不动 = 整个页面用不了）→ 单列一条，各自独立报错，不互相掩盖。
    await check("C11 农历页：前一天/今天/后一天三个按钮真点得中 + 闰月必须显示「闰」前缀", async () => {
      const LUNAR = require(path.join(ROOT, "miniprogram", "utils", "lunar.js"));
      const D = require(path.join(ROOT, "miniprogram", "i18n", "index.js")).ns("kit").lunar;
      const page = await mp.reLaunch("/pages/kit/lunar");
      assert(page, "打不开 /pages/kit/lunar");
      await waitFor(async () => !!(await page.data()).hasResult, 8000, "农历页没有算出结果");
      const d0 = await page.data();

      // ⚠️ automator 的**复合类选择器不保证支持** → 只用单类（`.mini` 在本页**只有**这三个按钮）
      const btns = await page.$$(".mini");
      assert(btns.length === 3, "农历页应有三个日期按钮（前一天 / 今天 / 后一天），实际 " + btns.length + " 个");

      // —— 「前一天」：真点一下，日期必须真的退一天，且结果仍与 L1 一致 ——
      await btns[0].tap();
      await waitFor(async () => (await page.data()).dateStr !== d0.dateStr, 8000, "点「前一天」后日期没变");
      const d1 = await page.data();
      const p1 = String(d1.dateStr).split("-").map(Number);
      const t0 = new Date(d0.dateStr + "T00:00:00");
      const want = new Date(t0.getTime() - 86400000);
      assertEq(d1.dateStr,
        want.getFullYear() + "-" + String(want.getMonth() + 1).padStart(2, "0") + "-" + String(want.getDate()).padStart(2, "0"),
        "点「前一天」后的日期不对");
      const r1 = LUNAR.lunarFromDate(p1[0], p1[1], p1[2]);
      assert(r1.ok && r1.lunarDay > 0, "点「前一天」后 L1 算不出来");
      assertEq(d1.lunarDayText,
        (r1.isLeapMonth ? D.leapPrefix : "") + D.monthNames[r1.lunarMonth] + D.dayNames[r1.lunarDay],
        "点「前一天」后的农历日与 L1 不一致");

      // —— 「后一天」：点回来 ——
      await btns[2].tap();
      await waitFor(async () => (await page.data()).dateStr === d0.dateStr, 8000, "点「后一天」后没回到原来的日期");
      const d2 = await page.data();
      assertEq(d2.dateStr, d0.dateStr, "点「后一天」后日期没回到原来的日期");

      // —— 「今天」：再点一下，日期必须是本机今天 ——
      await btns[1].tap();
      await waitFor(async () => !!(await page.data()).hasResult, 8000, "点「今天」后没有结果");
      const d3 = await page.data();
      const now = new Date();
      // 🔴 **r71 · 第七轮：日的部分也必须补零** —— 原来只给「月」补了零（`padStart(2,"0")`），
      //   「日」用的是裸 `String(now.getDate())` → **本机日期是 1~9 号时**，
      //   期望值会变成 `2026-11-1`，而页面输出的是**正确的** `2026-11-01`
      //   → **测试期望值错、页面是对的** → 本条**只在每月 1~9 号会假红**（典型隐藏 bug）。
      const pad2 = function(n){ return String(n).length >= 2 ? String(n) : "0" + String(n); };
      const todayStr = now.getFullYear() + "-" + pad2(now.getMonth() + 1) + "-" + pad2(now.getDate());
      assertEq(d3.dateStr, todayStr, "点「今天」后没回到本机今天");

      // —— **闰月**：2025-07-25 = 闰六月初一 → 必须带「闰」前缀 ——
      //   ⚠️ **不能用 `page.callMethod("show", …)`** —— automator 的 callMethod 在页面实例上
      //   找不到业务方法（实测报「this.show is not a function」）→ 改走
      //   **`mp.evaluate` + `getCurrentPages()`**（app-service 上下文里能拿到真正的页面实例）。
      await mp.evaluate(function(y, m, d){
        var pages = getCurrentPages();
        pages[pages.length - 1].show(y, m, d);
      }, 2025, 7, 25);
      await waitFor(async () => (await page.data()).dateStr === "2025-07-25", 8000, "切到 2025-07-25 没生效");
      const d4 = await page.data();
      const r4 = LUNAR.lunarFromDate(2025, 7, 25);
      assert(r4.ok && r4.isLeapMonth === true,
        "L1 说 2025-07-25 不是闰月（引擎与裁判对不上）：" + JSON.stringify({ m: r4.lunarMonth, leap: r4.isLeapMonth }));
      assert(String(d4.lunarDayText).indexOf("闰") === 0,
        "闰月的农历日必须带「闰」前缀，实际渲染成「" + d4.lunarDayText + "」（用户看不出这是闰月）");
      assertEq(d4.lunarDayText, "闰六月初一", "闰六月初一渲染不对");
    });

    // ⚠️ **r49 新增**：C10 / C11 验的是农历页；「选择困难」这一族的致命风险是三条，**各立一条断言**：
    //   ① **「换一个」换不掉**（v1.0 起就有的欠账：n=2 时 48.71% 的概率换不掉 → **直接违反 F05-AC-04**）；
    //   ② **种子看得见、填不回去** → 「同种子同结果」对用户**不可达**；
    //   ③ **三条口径没上界面** → 用户把「可复现」当成「防作弊」。
    await check("C12 选择困难：种子输入框在 + 「换一个」连点 10 次**每次都换得掉** + 显示的种子**能复现同一项** + 三条口径真的在界面上", async () => {
      const KIT = require(path.join(ROOT, "miniprogram", "utils", "kit.js"));
      const I18N = require(path.join(ROOT, "miniprogram", "i18n", "index.js"));
      const L = I18N.ns("kit").calc;
      const page = await mp.reLaunch("/pages/kit/calc?mode=choose");
      assert(page, "打不开 /pages/kit/calc?mode=choose");
      await waitFor(async () => !!(await page.data()).L && !!(await page.data()).L.calc, 8000, "计算页没加载出 kit 文案");

      // —— ① 种子输入框 + 「随机种子」按钮**必须真的在**（WXML 没接上 = 用户根本没法复现）——
      const seedInputs = await page.$$(".seed-input");
      assert(seedInputs.length === 1, "选择困难页应有 1 个种子输入框，实际 " + seedInputs.length + " 个");
      // ⚠️ 「随机种子」按钮在种子行里（**常驻**，不受「有没有出结果」影响）→ 用**专属类**定位
      const seedBtns = await page.$$(".seed-btn");
      assert(seedBtns.length === 1, "选择困难页应有 1 个「随机种子」按钮，实际 " + seedBtns.length + " 个");
      assert(String(await seedBtns[0].text()).trim() === L.randomSeed,
        "「随机种子」按钮渲染出来的文案不是词表里登记的那句");

      // —— ② 先**出结果**，再找「换一个」按钮 ——
      // ⚠️ **顺序是硬要求**：「换一个」在 `wx:if="{{!picked}}"` 的 else 分支里
      //    → **没出结果时它压根不在 DOM 里**（第一版 C12 就栽在这儿：先查按钮 → 报「WXML 没接上」，
      //    其实是**断言写错了**，不是页面没接上）。
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.setData({ candText: "甲 乙" });
        p.renderPick();
      });
      await waitFor(async () => !!(await page.data()).picked, 8000, "选择困难没有算出结果");
      assert(!!String((await page.data()).seedText),
        "选择困难没有把种子显示出来（用户看不到种子 = 无法复现 = KIT-B18 白写了）");

      // ⚠️ **每次点都要重新查元素**：setData 会重渲染 → 旧的元素句柄可能失效
      //    （用旧句柄点 → 报「点了没反应」= 测试假象，不是产品缺陷）。
      const findGhostBtn = async (label) => {
        const els = await page.$$(".btn-ghost");
        for (const b of els){ if (String(await b.text()).trim() === label) return b; }
        return null;
      };
      const repickBtn = await findGhostBtn(L.repick);
      assert(repickBtn, "选择困难页找不到「换一个」按钮（WXML 没接上）");

      // —— ③ 两个候选 → 连点「换一个」10 次：**每一次都必须换得掉**（AC-04）——
      let prev = String((await page.data()).picked);
      let prevSeed = Number((await page.data()).seed);
      for (let i = 0; i < 10; i++){
        const btn = await findGhostBtn(L.repick);
        assert(btn, "第 " + (i + 1) + " 次点「换一个」前，按钮不见了（重渲染后没接上）");
        await btn.tap();
        await waitFor(async () => String((await page.data()).picked) !== prev, 8000,
          "点第 " + (i + 1) + " 次「换一个」后结果没变（F05-AC-04 要求必须变）");
        const d = await page.data();
        assert(Number(d.seed) !== prevSeed, "点「换一个」后种子没变（换种子 = 换一个）");
        // —— ④ **显示的种子必须能复现同一项**（用户把种子填回去要得到同一个结果）——
        const p = KIT.pickBySeed(["甲", "乙"], Number(d.seed));
        assert(p && p.item === d.picked,
          "把界面显示的种子填回去复现的是「" + (p ? p.item : "null") + "」，不是界面显示的「" + d.picked + "」");
        prev = String(d.picked);
        prevSeed = Number(d.seed);
      }

      // —— ④ 三条口径**必须真的渲染出来**（缺任何一条都不算过）——
      const notes = await page.$$(".note");
      assert(notes.length === 3, "选择困难页必须渲染三条口径说明，实际 " + notes.length + " 条");
      const texts = [];
      for (const n of notes){
        const t = String(await n.text()).trim();
        assert(t.length > 0, "选择困难页有一条口径说明是空的（用户看到空白 = 等于没写）");
        texts.push(t);
      }
      const all = texts.join("\n");
      for (const kw of ["可复现", "换得掉", "防作弊"]){
        assert(all.indexOf(kw) >= 0,
          "选择困难页的口径说明里没有「" + kw + "」（实测：" + all.slice(0, 80) + "…）");
      }
    });

    // ⚠️ **r50 新增**：本批三个子工具**共用开发者工具页**（同一路由、三个新 mode）→
    //   验「① 三个新 tab 真的在 ② 哈希逐字 == Node crypto ③ 进制超 2^53 不丢精度、小数报错
    //   ④ UUID 版本位/变体位 + 随机源说明真的在界面上」。
    // ⚠️ **裁判用 Node `crypto`**（与本仓两份实现完全不同源）→ 页面算出别的值就是页面错了。
    await check("C13 开发者工具页新三件：哈希 == Node crypto / 进制超 2^53 不丢精度 / UUID 版本位变体位 + 随机源说明在界面上", async () => {
      const crypto = require("crypto");
      const I18N = require(path.join(ROOT, "miniprogram", "i18n", "index.js"));
      const Lkit = I18N.ns("kit");
      const L = Lkit.devtool;
      const page = await mp.reLaunch("/pages/kit/devtool?mode=hash");
      assert(page, "打不开 /pages/kit/devtool?mode=hash");
      await waitFor(async () => !!(await page.data()).L && !!(await page.data()).L.devtool, 8000, "开发者工具页没加载出 kit 文案");

      // —— ① 三个新 tab 必须真的在（tab 条从 6 个变 9 个）——
      const tabs = await page.$$(".tab");
      assert(tabs.length === 12, "开发者工具页应有 12 个 tab（r45 的 6 个 + r50 的 3 个 + r51 的 3 个），实际 " + tabs.length + " 个");
      const tabTexts = [];
      for (const t of tabs){ tabTexts.push(String(await t.text()).trim()); }
      for (const id of ["hash", "uuid", "radix"]){
        assert(tabTexts.indexOf(Lkit.items[id].name) >= 0,
          "开发者工具页的 tab 条里没有「" + Lkit.items[id].name + "」（实测：" + tabTexts.join(" / ") + "）");
      }

      // —— ② 哈希：输入 `abc` → 三个摘要必须与 **Node crypto** 逐字相同（独立裁判）——
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onHashText({ detail: { value: "abc" } });
      });
      await waitFor(async () => !!(await page.data()).hashMd5, 8000, "哈希页没有算出摘要");
      const dh = await page.data();
      assert(dh.hashMd5 === crypto.createHash("md5").update("abc", "utf8").digest("hex"),
        "MD5(abc) 与 Node crypto 不符（页面 " + dh.hashMd5 + "）");
      assert(dh.hashSha1 === crypto.createHash("sha1").update("abc", "utf8").digest("hex"),
        "SHA-1(abc) 与 Node crypto 不符（页面 " + dh.hashSha1 + "）");
      assert(dh.hashSha256 === crypto.createHash("sha256").update("abc", "utf8").digest("hex"),
        "SHA-256(abc) 与 Node crypto 不符（页面 " + dh.hashSha256 + "）");
      // ⚠️ **字节数说明必须已 fmt**（界面上出现 `{n}` = 界面说谎）
      assert(String(dh.hashBytesLabel).indexOf("{n}") < 0 && String(dh.hashBytesLabel).indexOf("3") >= 0,
        "哈希的字节数说明必须已经填上数字（不得残留 {n}），实得「" + dh.hashBytesLabel + "」");

      // —— ③ 进制：2^53+1 必须**一位不差**；小数必须报错（不许给近似值）——
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onMode({ currentTarget: { dataset: { mode: "radix" } } });
      });
      await waitFor(async () => (await page.data()).mode === "radix", 8000, "切不到进制子模式");
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onRadixText({ detail: { value: "9007199254740993" } });
      });
      await waitFor(async () => (await page.data()).radixOut.length > 0, 8000, "进制页没有算出结果");
      const dr = await page.data();
      const dec = dr.radixOut.filter(x => x.base === 10)[0];
      assert(dec && dec.value === "9007199254740993",
        "2^53+1 在十进制那一行必须原样显示（Number 会把它变成 …992），实得「" + (dec ? dec.value : "null") + "」");
      const hex = dr.radixOut.filter(x => x.base === 16)[0];
      assert(hex && hex.value === "20000000000001", "2^53+1 的十六进制必须是 20000000000001，实得「" + (hex ? hex.value : "null") + "」");
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onRadixText({ detail: { value: "12.5" } });
      });
      await waitFor(async () => !!(await page.data()).radixErr, 8000, "填「12.5」没有报错（本工具只做整数）");

      // —— ④ UUID：生成 → 版本位 / 变体位必须对 + 随机源说明必须在界面上 ——
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onMode({ currentTarget: { dataset: { mode: "uuid" } } });
      });
      await waitFor(async () => (await page.data()).mode === "uuid", 8000, "切不到 UUID 子模式");
      // ⚠️ **切到 UUID 子模式不得自动生成一批**（随机值没法逐字节对拍 → 用户分辨不出「刚生成」还是「残留」）
      const dpre = await page.data();
      assert(dpre.uuidList.length === 0,
        "切到 UUID 子模式就自动生成了 " + dpre.uuidList.length + " 个（切 tab 不得凭空产出随机值）");
      // ⚠️ **还没生成过就不许宣称用了强随机源**（界面说谎）
      assert(String(dpre.uuidSourceHint || "").indexOf(L.uuid.sourceStrong) < 0,
        "还没生成过 UUID 就宣称「随机源：平台的密码学安全随机」= 界面说谎（实测：" + dpre.uuidSourceHint + "）");
      assert(String(dpre.uuidSourceHint || "").indexOf(L.uuid.sourcePending) >= 0,
        "还没生成过 UUID 时，随机源说明必须是「还没生成」那句（实测：" + dpre.uuidSourceHint + "）");
      let genBtn = null;
      for (const b of await page.$$(".btn-ghost")){
        if (String(await b.text()).trim() === L.uuid.generateLabel){ genBtn = b; break; }
      }
      assert(genBtn, "UUID 子模式里找不到「生成 UUID」按钮（WXML 没接上）");
      await genBtn.tap();
      await waitFor(async () => (await page.data()).uuidList.length > 0, 8000, "点了「生成 UUID」但没有生成出结果");
      const du = await page.data();
      assert(du.uuidList.length >= 1, "UUID 列表是空的");
      // ⚠️ **生成过之后必须报「实际用了哪个源」**（不能再停在「还没生成」那句）
      assert(String(du.uuidSourceHint || "").indexOf(L.uuid.sourcePending) < 0,
        "生成过 UUID 之后，随机源说明还停在「还没生成」= 界面没如实反映（实测：" + du.uuidSourceHint + "）");
      for (const u of du.uuidList){
        assert(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(u),
          "生成的 UUID 结构不合法（版本位/变体位没被钉死）：" + u);
      }
      // ⚠️ **随机源说明必须真的渲染出来**（不写 → 用户会拿它当密钥）
      const hints = await page.$$(".hint");
      const hintTexts = [];
      for (const h of hints){ hintTexts.push(String(await h.text()).trim()); }
      const allHints = hintTexts.join("\n");
      assert(allHints.indexOf(L.uuid.sourceStrong) >= 0 || allHints.indexOf(L.uuid.sourceWeak) >= 0,
        "UUID 的随机源说明没有渲染出来（实测：" + allHints.slice(0, 120) + "…）");
      assert(allHints.indexOf(L.uuid.note) >= 0, "UUID 的口径说明没有渲染出来");
    });

    await check("C14 开发者工具页文本工具族三件：全角半角逐码位 / 去重排序按码位序 / 字数统计八口径（emoji 算 1 个字）", async () => {
      const I18N = require(path.join(ROOT, "miniprogram", "i18n", "index.js"));
      const Lkit = I18N.ns("kit");
      const L = Lkit.devtool;
      const page = await mp.reLaunch("/pages/kit/devtool?mode=fullwidth");
      assert(page, "打不开 /pages/kit/devtool?mode=fullwidth");
      await waitFor(async () => !!(await page.data()).L && !!(await page.data()).L.devtool, 8000, "开发者工具页没加载出 kit 文案");

      // —— ① tab 条必须从 9 个变 12 个（三个新子工具都在）——
      const tabs = await page.$$(".tab");
      assert(tabs.length === 12, "开发者工具页应有 12 个 tab（r45 的 6 + r50 的 3 + r51 的 3），实际 " + tabs.length + " 个");
      const tabTexts = [];
      for (const t of tabs){ tabTexts.push(String(await t.text()).trim()); }
      for (const id of ["fullwidth", "dedupe", "charcount"]){
        assert(tabTexts.indexOf(Lkit.items[id].name) >= 0,
          "开发者工具页的 tab 条里没有「" + Lkit.items[id].name + "」（实测：" + tabTexts.join(" / ") + "）");
      }

      // —— ② 全角半角：输入全角文本 → 输出必须是半角；改动处数必须如实 ——
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onFwText({ detail: { value: "ＡＢＣ！　xyz" } });
      });
      await waitFor(async () => !!(await page.data()).fwOut, 8000, "全角半角页没有算出结果");
      const df = await page.data();
      assert(df.fwOut === "ABC! xyz",
        "全角→半角的结果不对（实测「" + df.fwOut + "」，应为「ABC! xyz」）");
      assert(String(df.fwChangedLabel).indexOf("{n}") < 0 && String(df.fwChangedLabel).indexOf("5") >= 0,
        "全角半角的「改了 N 处」必须已经填上数字（不得残留 {n}），实得「" + df.fwChangedLabel + "」");
      // ⚠️ **明确不覆盖的码位不许动**（全角假名 / 中文标点 / ℃）
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onFwText({ detail: { value: "ぁ、℃" } });
      });
      // ⚠️ **等「具体内容」而不是等「非空」**（上一步的结果也是非空 → 会读到旧数据）
      await waitFor(async () => (await page.data()).fwOut === "ぁ、℃", 8000, "全角半角页没有重算");
      const df2 = await page.data();
      assert(df2.fwOut === "ぁ、℃",
        "全角假名 / 中文标点 / ℃ 都不许被转（实测「" + df2.fwOut + "」）");
      // —— 切方向（半角 → 全角）：方向语义必须跟着 L1 的 DEV_FW_DIRS 走 ——
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onFwDir({ detail: { value: 1 } });
      });
      await waitFor(async () => (await page.data()).fwDirIdx === 1, 8000, "切不到「半角 → 全角」这个方向");
      // ⚠️ **先切方向，再喂文本**（顺序反了会拿旧文本去等新结果 → 等不到 → 假红）
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onFwText({ detail: { value: "abc123" } });
      });
      await waitFor(async () => (await page.data()).fwOut === "ａｂｃ１２３", 8000, "切到「半角→全角」后没有重算");
      const df3 = await page.data();
      assert(df3.fwOut === "ａｂｃ１２３",
        "半角→全角的结果不对（实测「" + df3.fwOut + "」，应为「ａｂｃ１２３」）");
      // ⚠️ **切方向不得改坏上一次的结果**（方向只影响「往哪个方向转」）
      assert(df3.fwChangedLabel.indexOf("{n}") < 0,
        "「改了 N 处」必须已经 fmt（不得残留 {n}），实得「" + df3.fwChangedLabel + "」");

      // —— ③ 去重排序：保留 3 行 + 统计必须如实 ——
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onMode({ currentTarget: { dataset: { mode: "dedupe" } } });
      });
      await waitFor(async () => (await page.data()).mode === "dedupe", 8000, "切不到去重排序子模式");
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onDdText({ detail: { value: "  Apple\nbanana\napple\n\n  Cherry  \nbanana" } });
      });
      await waitFor(async () => (await page.data()).ddLines.length > 0, 8000, "去重排序页没有算出结果");
      const dd = await page.data();
      assert(dd.ddLines.length === 3, "去重后应保留 3 行，实得 " + dd.ddLines.length + " 行");
      assert(dd.ddLines[0] === "Apple" && dd.ddLines[1] === "banana" && dd.ddLines[2] === "Cherry",
        "去重排序的结果不对（保留第一次出现的那一行），实得 " + JSON.stringify(dd.ddLines));
      assert(String(dd.ddStatLabel).indexOf("{total}") < 0 && String(dd.ddStatLabel).indexOf("3") >= 0,
        "去重排序的统计必须已经 fmt（不得残留 {total}），实得「" + dd.ddStatLabel + "」");
      // ⚠️ **排序按码位序**（emoji 必须在 U+FFFD 之后 → 不是码元序）
      // ⚠️ **等「内容」而不是等「条数」**（上一次也是 3 行 → 等条数会立刻通过 → 读到旧数据）
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onDdText({ detail: { value: "😀\n\uFFFD\n𠀀" } });
      });
      await waitFor(async () => {
        const d = await page.data();
        return !!(d.ddLines && d.ddLines.length === 3 && d.ddLines[0] === "\uFFFD");
      }, 8000, "去重排序页没有重算（排序按码位序时 U+FFFD 必须在最前）");
      const dd2 = await page.data();
      assert(dd2.ddLines[0] === "\uFFFD" && dd2.ddLines[1] === "😀" && dd2.ddLines[2] === "𠀀",
        "排序必须按 Unicode 码位序（U+FFFD 在 emoji 之前），实得 " + JSON.stringify(dd2.ddLines));

      // —— ④ 字数统计：八个口径都在 + emoji 算 1 个字 ——
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onMode({ currentTarget: { dataset: { mode: "charcount" } } });
      });
      await waitFor(async () => (await page.data()).mode === "charcount", 8000, "切不到字数统计子模式");
      await mp.evaluate(function(){
        var pages = getCurrentPages();
        var p = pages[pages.length - 1];
        p.onCcText({ detail: { value: "中文 abc 123 ！😀" } });
      });
      // ⚠️ **等「具体数值」而不是等「条数」**（空串也会给出 8 行 0 值 → 等条数会读到旧数据）
      await waitFor(async () => {
        const d = await page.data();
        if (!d.ccStats || d.ccStats.length !== 8) return false;
        for (const s of d.ccStats){ if (s.k === L.charcount.codePoints && s.v === "13") return true; }
        return false;
      }, 8000, "字数统计页没有算出结果");
      const dc = await page.data();
      assert(dc.ccStats.length === 8, "字数统计必须一次给出 8 个口径，实得 " + dc.ccStats.length + " 个");
      const statMap = {};
      for (const s of dc.ccStats){ statMap[s.k] = s.v; }
      for (const k of [L.charcount.codePoints, L.charcount.utf16, L.charcount.chars,
                       L.charcount.spaces, L.charcount.words, L.charcount.han,
                       L.charcount.lines, L.charcount.bytes]){
        assert(String(statMap[k] || "") !== "", "字数统计里少了「" + k + "」这一行");
      }
      // 「中文 abc 123 ！😀」= 13 个码点（emoji 算 1）· UTF-16 14 · 空白 4 · 词 3 · 汉字 2 · 行 1
      assert(statMap[L.charcount.codePoints] === "13",
        "字数（码点）必须是 13（emoji 算 1 个），实得「" + statMap[L.charcount.codePoints] + "」");
      assert(statMap[L.charcount.utf16] === "14",
        "UTF-16 长度必须是 14（emoji 算 2），实得「" + statMap[L.charcount.utf16] + "」");
      assert(statMap[L.charcount.han] === "2",
        "汉字数必须是 2，实得「" + statMap[L.charcount.han] + "」");
      assert(statMap[L.charcount.words] === "4",
        "词数必须是 4（按空白切段：中文 / abc / 123 / 「！😀」），实得「" + statMap[L.charcount.words] + "」");
      assert(statMap[L.charcount.lines] === "1",
        "行数必须是 1，实得「" + statMap[L.charcount.lines] + "」");
      // ⚠️ **口径说明必须真的渲染出来**（缺一条用户就会误用）
      const hints2 = await page.$$(".hint");
      const hintTexts2 = [];
      for (const h of hints2){ hintTexts2.push(String(await h.text()).trim()); }
      const allHints2 = hintTexts2.join("\n");
      assert(allHints2.indexOf(L.charcount.note) >= 0, "字数统计的口径说明没有渲染出来");
    });

    // ⚠️ **r51 新增**：C14 是**直接 reLaunch 到 `?mode=xxx`** → 它证明「页面在这个 mode 下是对的」，
    //   但**没证明「从百宝箱目录页点进去会落到这个 mode」** —— 而那正是用户唯一的真实路径
    //   （目录项点错了 / 路由写错 / mode 传丢 → 用户点了「字数统计」却落在「哈希」tab 上，
    //    **页面能开、看起来没报错 → 但功能全错**）。
    //   → 本条走**真实用户路径**：目录页 → 点目录项 → 工具页 → 校验 mode。
    //   ⚠️ **连 r50 的三项一起收口**（L50-1~4 的「待 L2 覆盖」是上一批留下的验收债；
    //   这三个与本轮三项**同属 dev 分类、同一路由、同一组 tab** → 一次验完最划算）。
    await check("C15 百宝箱目录页 → 点六个新目录项 → 必须落在对应的 tab（目录点击路径不许只靠 reLaunch 验）", async () => {
      const I18N = require(path.join(ROOT, "miniprogram", "i18n", "index.js"));
      const Lkit = I18N.ns("kit");
      const CASES = [
        { id: "hash", mode: "hash" },            // r50
        { id: "uuid", mode: "uuid" },            // r50
        { id: "radix", mode: "radix" },          // r50
        { id: "fullwidth", mode: "fullwidth" },  // r51
        { id: "dedupe", mode: "dedupe" },        // r51
        { id: "charcount", mode: "charcount" }   // r51
      ];
      for (const c of CASES){
        const name = Lkit.items[c.id].name;
        await mp.reLaunch("/pages/kit/index");
        await waitFor(async () => {
          const p = await mp.currentPage();
          if (!p) return false;
          const d = await p.data();
          return !!(d && d.items && d.items.length);
        }, 8000, "百宝箱目录页没渲染出目录项");
        const kitPage = await mp.currentPage();
        const itemEls = await kitPage.$$(".item");
        assert(itemEls.length > 0, "目录页没渲染出目录项");
        let hit = null;
        for (const el of itemEls){
          // ⚠️ **用 i18n 词表的目录名匹配**（不硬编码文案）→ 改名后测试会跟着走
          const txt = String(await el.text() || "");
          if (txt.indexOf(name) >= 0){ hit = el; break; }
        }
        assert(hit, "目录页里找不到目录项「" + name + "」（共 " + itemEls.length + " 个目录项）");
        await hit.tap();
        await waitFor(async () => (await mp.pageStack()).some(p => /pages\/kit\/devtool$/.test(p.path)),
                      8000, "点目录项「" + name + "」没进开发者工具页");
        const devPage = await mp.currentPage();
        const md = await devPage.data();
        assertEq(md.mode, c.mode,
          "点目录项「" + name + "」必须落在 " + c.mode + " 子模式，实得「" + md.mode + "」");
        // tab 条必须还是 12 个（点进去之后 tab 条不许塌）
        const tabs = await devPage.$$(".tab");
        assert(tabs.length === 12, "从目录点进去后开发者工具页应有 12 个 tab，实际 " + tabs.length + " 个");
      }
    });

    // ⚠️ **r64 新增**：记账 / 待办两个新工具**至今没有任何页面级流程验证** ——
    //   C1 只证「页面能打开 + 渲染得出来」，**不证「用得起来」**
    //   （页面能开 ≠ 点得动 ≠ 存得进去 ≠ 存完看得见）→ 这两个工具的业务链路**一次都没跑过**。
    //   → 本条走**真实用户路径**：空库 → 录入一条 → 落盘 → 列表页出现 → **不是错误态**。
    //
    // ⚠️ **它同时是 r63 那个 P0 缺陷的回归守卫**（三个症状这条全都能抓到）：
    //   r63 的 P0 = 消费端把四态塌回两态 → `READ_EMPTY`（本机没有待办 = **新设备首访的正常态**）
    //   被当成「读取失败」→
    //   ① 列表页给的是**错误态**而不是空态           → 本条第 ① 步断言
    //   ② `mutate()` 一律不写 → **新用户一条都存不进去** → 本条第 ⑥ 步断言（落盘条数）
    //   ③ 录入页弹「读取失败」并**把用户弹回上一页**   → 本条第 ② 步断言（进得去录入页）
    await check("C17 待办核心闭环：空库 → 录入一条 → 落盘 → 列表页出现（且不是错误态）", async () => {
      // ⚠️ **待办键从模块里取，不手抄**（单一事实源 → 存储键改名时这里不会漂）。
      const todoStore = require(path.join(ROOT, "miniprogram", "utils", "todo-store.js"));
      const TODO_KEY = todoStore.TODO_KEY;
      const TITLE = "L2 待办闭环用例";
      await startToastCapture();
      try{
        // —— ⓪ **等冷启动落点那一跳走完**（`app.onLaunch` 读完盘会异步 `wx.reLaunch`）——
        //   不等它 → 它可能在检查项正开着录入页的时候落地 → **把页面换掉**（后面全是「句柄失效」的假报错）。
        await step("⓪ 等冷启动落点", async () => { await waitColdStartSettled(); });

        // ⚠ **探一下 `wx.getStorage` 对「键不存在」到底回什么** ——
        //   这是「读不出来」与「没有」的分岔口：`fail` / `data:""` / `data:undefined`
        //   在开发者工具上的表现**不一定一样** → 存储层必须对三种都收敛成「空」。
        const probe = await mp.evaluate(function(key){
          return new Promise(function(resolve){
            wx.getStorage({
              key: key,
              success: function(r){
                resolve({ ok: true, data: (r && r.data === undefined) ? "<undefined>" : (r && r.data) });
              },
              fail: function(e){ resolve({ ok: false, msg: (e && e.errMsg) || "?" }); }
            });
          });
        }, TODO_KEY);

        let list = null, addPage = null, list2 = null;

        await step("① 空库 → 列表页是空态（不是错误态）", async () => {
          await mp.callWxMethod("removeStorageSync", TODO_KEY);
          // ⚠️ **前提本身要验**：键清空后还读得出数据 → 后面测的根本不是「空库」这一态。
          const raw0 = parseStored(await mp.callWxMethod("getStorageSync", TODO_KEY));
          assert(raw0 === null || raw0 === "" ||
            (Array.isArray(raw0) && raw0.length === 0) ||
            (raw0 && Array.isArray(raw0.tasks) && raw0.tasks.length === 0),
            "待办键清空后还读得出数据（空库前提不成立）：" + JSON.stringify(raw0));
          list = await mp.reLaunch("/pages/todo/index");
          await waitFor(async () => (await list.data()).loading === false, 8000, "待办列表页渲染");
          const d0 = await list.data();
          assertEq(d0.loadError, false, "空库时待办列表页不该是错误态（「读不出来」≠「没有待办」）");
          assertEq(d0.empty, true, "空库时待办列表页应是空态");
        });

        await step("② 点「手动添加」→ 进得去录入页，且它待得住", async () => {
          // ⚠️ **元素定位一律用 `$$`（复数）不用 `$`（单数）** ——
          //   开发者工具那边 `Page.getElement` 与 `Page.getElements` 是**两条通道**：
          //   实测 `$(".td-input")` 在 `<input>` 上**永远返回 null**，而 `$$(".td-input")` 正常
          //   （C12 找 `.seed-input` 用的就是 `$$`）→ 单数那条会让人以为「页面没渲染出来」。
          const addBtns = await list.$$(".empty-btn2");
          assertEq(addBtns.length, 1, "空态里的「手动添加」入口数（用户一条待办都记不了）");
          await addBtns[0].tap();
          await waitFor(async () => await isCurrent("/pages/todo/add"), 10000, "点「手动添加」没进待办录入页");
          addPage = await mp.currentPage();
          // ⚠️ **「进得去」不等于「待得住」** —— r63 的 P0 症状正是**录入页自己跳回列表**
          //   （空库被当成「读不出来」→ 弹 toast + `goBack()`）。
          try{
            await waitFor(async () => await isCurrent("/pages/todo/add"), 8000, "待办录入页自己跳走了");
          }catch(e){
            throw new Error(e.message +
              "（当前页：" + (await currentRoute()) +
              "；页面栈：" + JSON.stringify((await mp.pageStack()).map(p => p.path)) +
              "；toast：" + JSON.stringify(await toastTexts()) + "）→ " +
              "若栈里已经没有录入页 = 它**自己跳回去了** → r63 的 P0 症状：**空库被当成「读不出来」**。" +
              "｜wx.getStorage 探针：" + JSON.stringify(probe));
          }
          await waitFor(async () => (await addPage.$$(".td-input")).length > 0, 8000, "待办录入页没渲染出标题输入框");
          // ⚠️ **页面还在栈上吗**（被弹掉 → 页面句柄随即失效 → 后面全是「No context found」这种看不出真相的错）
          const stackNow = (await mp.pageStack()).map(p => p.path);
          assert(stackNow.some(p => isRoute({ path: p }, "/pages/todo/add")),
            "待办录入页已被弹离页面栈（当前栈：" + JSON.stringify(stackNow) +
            "；toast：" + JSON.stringify(await toastTexts()) + "）");
          const d1 = await addPage.data();
          assertEq(d1.loading, false, "待办录入页渲染完了却还在加载态");
          assertEq(d1.formErr, "", "待办录入页一进来就报错：" + d1.formErr);
        });

        await step("③ 真输入标题（真实 input 事件 → 页面草稿）", async () => {
          // ⚠️ **不能用 setData 灌**：草稿在页面实例 `this.draft` 上，setData 灌不进去。
          const inputEls = await addPage.$$(".td-input");
          assertEq(inputEls.length, 1, "待办录入页的标题输入框数");
          /** 读页面实例上的草稿（**借页面自己的 `syncForm()`** 把实例草稿同步进 data 再读）。 */
          const draftTitle = async () => {
            await mp.evaluate(function(){
              var pages = getCurrentPages();
              var p = pages[pages.length - 1];
              if (!p) throw new Error("取不到当前页面实例");
              p.syncForm();
            });
            const d = await addPage.data();
            return String((d.form && d.form.title) || "");
          };
          // ⚠️ **当前开发者工具版本上 `InputElement.input()` 不可用** ——
          //   实测报「No context found for objectId N」：**元素找得到，但 IDE 侧没有它的执行上下文**
          //   （仓库里此前**从没有任何检查项用过 `.input()`** → 这是第一次踩）。
          //   → 改用 automator 的 `Element.trigger("input", {value})`：**在元素上派发 input 事件**，
          //   WXML 的 `bindinput` 收到的正是 `e.detail.value` → 走的是**应用自己的那条路**。
          await inputEls[0].trigger("input", { value: TITLE }).catch(function(){ /* 通道不支持 → 走兜底 */ });
          let got = await draftTitle();
          if (got !== TITLE){
            // —— 兜底：直接调页面**自己的** handler ——
            // ⚠️ **`page.callMethod` 在页面实例上找不到业务方法**（C11 实测「this.show is not a function」）
            //   → 只能用 `mp.evaluate` + `getCurrentPages()`（app-service 上下文里能拿到真正的页面实例）。
            await mp.evaluate(function(text){
              var pages = getCurrentPages();
              var p = pages[pages.length - 1];
              if (!p) throw new Error("取不到当前页面实例");
              p.onTitleInput({ detail: { value: text } });
            }, TITLE);
            got = await draftTitle();
          }
          // ⚠️ **输入不回写 `data.form.title`**（中文输入法光标会跳到末尾 · 页面层纪律）→
          //   → 这里**不**拿 `data.form.title` 当输入是否生效的证据；
          //   读到的仍是**实例上的草稿** → 输入没真正触发 `onTitleInput` 时这里就是空 → 立刻暴露。
          assertEq(got, TITLE, "标题输入框里的文本没进到页面草稿（输入事件没触发？）");
        });

        await step("④ 点保存 → 落盘 → 回列表", async () => {
          await clearToasts();
          const saveBtns = await addPage.$$(".td-save");
          assertEq(saveBtns.length, 1, "待办录入页的保存按钮数");
          await saveBtns[0].tap();
          try{
            await waitFor(async () => await isCurrent("/pages/todo/index"), 12000, "保存后没回到待办列表页");
          }catch(e){
            throw new Error(e.message + "；页面上的提示：" + JSON.stringify(await toastTexts()));
          }
        });

        await step("⑤ 列表页出现这条（且不是错误态）", async () => {
          list2 = await mp.currentPage();
          await waitFor(async () => {
            const d = await list2.data();
            return d.loading === false && d.empty === false && (d.sections || []).length > 0;
          }, 8000, "待办列表页没出现刚保存的那条");
          const d3 = await list2.data();
          assertEq(d3.loadError, false, "保存后待办列表页成了错误态");
          assertEq(d3.empty, false, "保存后待办列表页仍是空态（保存没生效）");
          const titles = [];
          for (const s of (d3.sections || [])) for (const r of (s.items || [])) titles.push(r.title);
          assert(titles.indexOf(TITLE) >= 0, "待办列表里没有刚录入的那条：" + JSON.stringify(titles));
          const taskEls = await list2.$$(".task");
          assertEq(taskEls.length, 1, "待办列表里渲染出来的条目数");
        });

        await step("⑥ 真落盘（不是只在内存里）", async () => {
          const raw = await mp.callWxMethod("getStorageSync", TODO_KEY);
          const parsed = parseStored(raw);
          const list3 = (parsed && Array.isArray(parsed.tasks)) ? parsed.tasks : (Array.isArray(parsed) ? parsed : null);
          assert(list3, "待办没有落到 storage 里（读出来不是待办数据）：" + JSON.stringify(raw));
          assertEq(list3.length, 1, "落盘的待办条数");
          assertEq(list3[0].title, TITLE, "落盘那条的标题");
        });
      }finally{
        // 清理（**别把这一轮造出来的待办留给后面的检查项**）。
        try{ await mp.callWxMethod("removeStorageSync", TODO_KEY); }catch(e){}
      }
    });

    // ⚠️ **r64 新增**：记账侧的核心闭环（与 C17 同族的另一个工具）。
    // ⚠️ **记账与待办的宿主不一样**（记账模块 PRD B5.6 / §6.1）：
    //   账目**与保质期台账共用根对象**（走 `storage.commit()` 写主库），
    //   待办**用独立键**（`shelf-life-manager-v1_todo`）→ 两边的落盘口径、清理口径**都不同**
    //   （「清空待办」不影响账目；「清空全部数据」会**连账目一起清掉**）。
    //   → 所以**必须各有一条闭环检查**：一条绿不代表另一条绿。
    await check("C18 记账核心闭环：空账本 → 录入一条 → 落盘到主库 → 列表页出现（且不是错误态）", async () => {
      const I18N = require(path.join(ROOT, "miniprogram", "i18n", "index.js"));
      const L = I18N.ns("ledger");
      const LEDGER = require(path.join(ROOT, "miniprogram", "utils", "ledger.js"));
      const AMOUNT = "12.34";
      const FEN = 1234;
      await startToastCapture();
      try{
        await step("⓪ 等冷启动落点", async () => { await waitColdStartSettled(); });

        await step("① 空账本 → 记账列表页是空态（不是错误态）", async () => {
          await seedDb(baseDb(), { everAdded: 0 });
          await replayColdStart();
          await waitColdStartSettled();          // ⚠️ 重放冷启动会再触发一次落点 reLaunch → 必须等它走完
          const list = await mp.reLaunch("/pages/ledger/index");
          await waitFor(async () => (await list.data()).loading === false, 8000, "记账列表页渲染");
          const d = await list.data();
          assertEq(d.loadError, false, "空账本时记账列表页不该是错误态");
          assertEq(d.empty, true, "空账本时记账列表页应是空态");
        });

        let addPage = null, listPage = null;
        await step("② 列表页「手动记一笔」→ 进得去录入页，且它待得住", async () => {
          const list = await mp.currentPage();
          // ⚠️ **按 i18n 文案找入口**（不硬编码、也不靠类名顺序）→ 改名后测试会跟着走。
          const quickEls = await list.$$(".quick-item");
          let hit = null;
          for (const el of quickEls){
            if (String(await el.text() || "").indexOf(L.home.addManual) >= 0){ hit = el; break; }
          }
          assert(hit, "记账列表页找不到「" + L.home.addManual + "」入口（用户一条账都记不了）");
          await hit.tap();
          await waitFor(async () => await isCurrent("/pages/ledger/add"), 10000, "点「手动记一笔」没进记账录入页");
          addPage = await mp.currentPage();
          try{
            await waitFor(async () => await isCurrent("/pages/ledger/add"), 8000, "记账录入页自己跳走了");
          }catch(e){
            throw new Error(e.message + "（当前页：" + (await currentRoute()) +
              "；页面栈：" + JSON.stringify((await mp.pageStack()).map(p => p.path)) + "）");
          }
          await waitFor(async () => (await addPage.$$(".value-input")).length > 0, 8000, "记账录入页没渲染出金额输入框");
          const d1 = await addPage.data();
          assertEq(d1.loaded, true, "记账录入页没加载完");
          assertEq(d1.notFound, false, "记账录入页误判成「记录已不存在」");
        });

        let catId = "";
        await step("③ 填金额 + 选分类 → 保存键可点", async () => {
          // —— 金额：`<input>` → **派发 input 事件**（`InputElement.input()` 在当前开发者工具版本上不可用）——
          const amtEls = await addPage.$$(".value-input");
          assertEq(amtEls.length, 1, "记账录入页的金额输入框数");
          await amtEls[0].trigger("input", { value: AMOUNT });
          await waitFor(async () => String((await addPage.data()).form.amount) === AMOUNT,
            8000, "金额输入没进表单（输入事件没触发？）");
          const d2 = await addPage.data();
          assertEq(d2.form.reject, "", "金额被拒了：" + d2.form.reject);
          // ⚠️ **此时错误位**「有内容」是**对的**：金额填了但还没选分类 → 应用就该就地提示「请选一个分类」
          //   （PRD：缺分类不许静默放过）→ 这里只确认它是**分类**那一条，不是别的问题。
          assertEq(d2.form.err, L.err.category_invalid, "金额填完、还没选分类时的错误位");

          // —— 分类：**真点**弹层里的第一项（`data-id` + `bindtap` → 走应用自己的那条路）——
          const catPick = await addPage.$$(".cat-pick");
          assertEq(catPick.length, 1, "记账录入页的分类选择器数");
          await catPick[0].tap();
          await waitFor(async () => (await addPage.$$(".cat-opt")).length > 0, 8000, "分类弹层没打开");
          const opts = await addPage.$$(".cat-opt");
          assert(opts.length > 0, "分类弹层里一项都没有（用户没法选分类）");
          await opts[0].tap();
          await waitFor(async () => !!String((await addPage.data()).form.categoryId || ""),
            8000, "点分类没选中（form.categoryId 还是空）");
          const d3 = await addPage.data();
          catId = String(d3.form.categoryId);
          // ⚠️ **选完分类，错误位必须清空**（就地报错要跟着输入一起收，别留着一句过期的话）。
          assertEq(d3.form.err, "", "选完分类后错误位没收干净：" + d3.form.err);
          assertEq(d3.canSave, true, "金额与分类都齐了但保存键还点不了（canSave 判定不对）");
        });

        await step("④ 点保存 → 落盘到主库 → 回列表", async () => {
          await clearToasts();
          const saveEls = await addPage.$$(".save-btn");
          assertEq(saveEls.length, 1, "记账录入页的保存按钮数");
          await saveEls[0].tap();
          await waitFor(async () => (await toastTexts()).length > 0, 12000, "保存后的 toast");
          const toasts = await toastTexts();
          assert(toasts.indexOf(I18N.t("toast.saved")) >= 0, "保存成功的提示不对：" + JSON.stringify(toasts));
          assert(toasts.indexOf(I18N.t("toast.saveFailed")) < 0, "保存居然失败了：" + JSON.stringify(toasts));
          await waitFor(async () => await isCurrent("/pages/ledger/index"), 12000, "保存后没回到记账列表页");
        });

        await step("⑤ 列表页出现这条（且不是错误态）", async () => {
          listPage = await mp.currentPage();
          await waitFor(async () => {
            const d = await listPage.data();
            return d.loading === false && d.empty === false;
          }, 8000, "记账列表页没出现刚保存的那条");
          const d4 = await listPage.data();
          assertEq(d4.loadError, false, "保存后记账列表页成了错误态");
          assertEq(d4.empty, false, "保存后记账列表页仍是空态（保存没生效）");
          const amounts = [];
          for (const g of (d4.groups || [])) for (const e of (g.items || [])) amounts.push(e.amountText);
          assert(amounts.indexOf(LEDGER.formatFen(FEN)) >= 0,
            "记账列表里没有刚录入的那条：" + JSON.stringify(amounts));
          const rowEls = await listPage.$$(".row");
          assertEq(rowEls.length, 1, "记账列表里渲染出来的条目数");
        });

        await step("⑥ 真落盘到主库（不是只在内存里）", async () => {
          const db = await readDb();
          assert(db && Array.isArray(db.ledgerEntries), "账目没有落到主库里：" + JSON.stringify(db && db.ledgerEntries));
          assertEq(db.ledgerEntries.length, 1, "落盘的账目条数");
          const e = db.ledgerEntries[0];
          assertEq(Number(e.amountFen), FEN, "落盘那条的金额（分）");
          assertEq(String(e.categoryId), catId, "落盘那条的分类");
          assertEq(String(e.type), LEDGER.LEDGER_TYPE_EXPENSE, "落盘那条的收支类型");
          assertEq(String(e.source), LEDGER.LEDGER_SOURCE_MANUAL, "落盘那条的来源");
        });
      }finally{
        // 清理（**账目在主库里 → 把它抹掉**，别留给后面的检查项）。
        try{ await seedDb(baseDb(), { everAdded: 0 }); await replayColdStart(); }catch(e){}
      }
    });

  }finally{
    try{ await mp.disconnect(); }catch(e){}
    try{ await mp.close(); }catch(e){}
    // ⚠️ **必须显式关掉 IDE 里的这个工程** —— `mp.close()` 只关小程序运行时，
    //   **自动化端口会一直占着**（实测：跑完端口仍在 LISTEN，下一轮再 `cli auto`
    //   就成了「第二个自动化工程」→ 桥接错乱 → 全部检查假红）。
    closeProject(projDir);
    if (!OPT.keep) cleanup(projDir);
  }

  /* ---- 汇总 ---- */
  const bad = results.filter(r => !r.ok);
  console.log("\n========================================================");
  console.log("L2 结果：" + (results.length - bad.length) + " / " + results.length + " 项通过");
  if (bad.length){
    console.log("失败项：");
    bad.forEach(b => console.log("  ✗ " + b.name + " → " + b.msg));
  }
  console.log("========================================================");
  if (bad.length){
    console.log("\n❌ L2 有失败项 → **L2 未通过**");
    process.exit(1);
  }
  console.log("\n✅ L2 已验（页面级冒烟）。");
  console.log("⚠️ **进程级冷启动落点**不在本次口径内（模拟器存储不跨窗口关闭留存）→ 留在 L3 人工清单。");
  process.exit(0);
})().catch(e => {
  console.error("\n💥 L2 冒烟脚本自身异常：" + (e && e.stack || e));
  console.log("❌ 环境不可用 → **L2 未验**");
  process.exit(2);
});
