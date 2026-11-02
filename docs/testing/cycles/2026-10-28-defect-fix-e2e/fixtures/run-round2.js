/**
 * docs/testing/cycles/2026-10-28-defect-fix-e2e/fixtures/run-round2.js —— cycle 2026-10-28-defect-fix-e2e 第二轮**探索**执行器
 * ============================================================================
 * 基建(固定临时工程 + CLI 三级兜底 + miniprogram-automator + mock/截图助手)整段复用 run-round1.js;
 * 执行的是探索用例 EX-01(首启空态)/EX-02(损坏主键冷启动)/EX-03(导出),**不是** TC-001~TC-013——
 * 第二轮的 TC 回归由 run-round1.js 冻结版重跑完成(见 rounds/round-2/results.md)。
 *
 * 用法:node docs/testing/cycles/2026-10-28-defect-fix-e2e/fixtures/run-round2.js [--only EX-02,EX-03]
 * 结果:stdout 逐项 ✓/✗ + <本周期目录>/rounds/round-2/results.json(机器可读)
 * 证据:<本周期目录>/screenshots/round-2/<EX-ID>/attempt-N.png(关键断言点,尽力而为)
 *
 * 迁移注记(2026-11-02,文档迁移批 E):本文件原位于 `.e2e/stack/run-round2.js`,随 fullstack-e2e 周期资产整体迁入
 *   docs/testing/。原文件头(:2-9)与运行横幅(:537/:609)整段复制自 run-round1 且自称 run-round1 / round-1——与实际
 *   OUT_DIR=round-2 不符(盘点 testing.md §三-6),本次只更正这两处**标签文字**;用例代码、断言与种子数据
 *   (含 :177 `deviceId:"d-e2e-round1"` 种子值)一字未改。rounds/round-2/logs/ 下 5 个 log 首行仍打「E2E round-1」
 *   是 2026-10-28 执行时的原始输出,作为历史证据保留不改。ROOT / OUT_DIR / SHOT_DIR 已按新层级重算;
 *   复跑会**覆盖** rounds/round-2/results.json,原始结果以 rounds/round-2/results.md + logs/*.log 为准。
 *
 * Mock 边界(与 state.md mode 一致;助手与 round-1 同款,round-2 实际用到的见 rounds/round-2/results.md「资源与恢复」):
 * - wx.request:OCR/抽取两跳的模拟响应(不出网;按 messages[0].content 形状分跳)
 * - wx.chooseMedia/compressImage/getFileSystemManager/arrayBufferToBase64:图片链路夹具
 * - wx.showToast:记录到 storage(断言用,不弹真窗)
 * - wx.showModal:自动 confirm(原生确认框不可元素操作)
 * - wx.setStorage / wx.removeStorage / wx.removeStorageSync:失败注入与计数助手(round-1 同款)
 * - wx.requirePrivacyAuthorize / wx.setClipboardData:EX-03 导出链路(mock 捕获剪贴板 payload,不动系统剪贴板)
 * - Date.prototype.getHours:时钟助手(用后恢复)
 * 业务逻辑(页面/存储层/校验/提醒状态机/损坏恢复/导出 payload 组装)全部真实。
 */
"use strict";

const fs = require("fs");
const path = require("path");
const os = require("os");
const { spawnSync } = require("child_process");

// 迁移后层级:fixtures → 2026-10-28-defect-fix-e2e → cycles → testing → docs → 仓库根(上跳 5 级;原 .e2e/stack/ 时为 2 级)
const ROOT = path.join(__dirname, "..", "..", "..", "..", "..");
const CORE = require(path.join(ROOT, "miniprogram", "utils", "core.js"));
const CYCLE_DIR = path.join(__dirname, "..");          // docs/testing/cycles/2026-10-28-defect-fix-e2e
const OUT_DIR = path.join(CYCLE_DIR, "rounds", "round-2");
const SHOT_DIR = path.join(CYCLE_DIR, "screenshots", "round-2");

const LS_KEY = "shelf-life-manager-v1";
const PREFS_KEY = LS_KEY + "_prefs";
const AI_KEY = LS_KEY + "_aikey";
const CORRUPTED_KEY = LS_KEY + "_corrupted";
const TOAST_LOG = "__e2e_toasts__";
const REQ_LOG = "__e2e_reqs__";

const DEVTOOLS_APP = process.env.WECHAT_DEVTOOLS || "/Applications/wechatwebdevtools.app";
const AUTO_PORT = Number(process.env.L2_PORT || 19119);
const WS_ENDPOINT = "ws://127.0.0.1:" + AUTO_PORT;
const sleep = ms => new Promise(r => setTimeout(r, ms));

const argv = process.argv.slice(2);
function onlyFilter(){
  const i = argv.indexOf("--only");
  return (i >= 0 && argv[i + 1]) ? argv[i + 1].split(",").map(s => s.trim()).filter(Boolean) : null;
}

/* ---------------- 开发者工具 CLI(与 l2-smoke 同款内联 bootstrap) ---------------- */
const ELECTRON = path.join(DEVTOOLS_APP, "Contents/MacOS/Electron");
const CLI_ENTRY = path.join(DEVTOOLS_APP, "Contents/Resources/app.asar.unpacked/js/common/cli/index.js");
const CLI_CWD = path.join(DEVTOOLS_APP, "Contents/Resources/app.asar.unpacked");
const BOOTSTRAP = [
  "const cliEntry = process.argv[1];",
  "const cliArgs = process.argv.slice(2).filter(function(a){ return a !== '--electron'; });",
  "process.env.cwd = process.cwd();",
  "process.argv = [process.execPath, cliEntry, '--electron'].concat(cliArgs);",
  "require(cliEntry);"
].join("\n");
function devtoolsCli(args, opts){
  opts = opts || {};
  const logPath = path.join(os.tmpdir(), "cc-helper-e2e-cli-" + process.pid + ".log");
  let fd = null;
  try{
    fd = fs.openSync(logPath, "w");
    const res = spawnSync(ELECTRON, ["-e", BOOTSTRAP, CLI_ENTRY].concat(args), {
      cwd: CLI_CWD, timeout: opts.timeout || 180000, stdio: ["ignore", fd, fd],
      env: Object.assign({}, process.env, { ELECTRON_RUN_AS_NODE: "1" })
    });
    var out = "";
    try{ out = fs.readFileSync(logPath, "utf8"); }catch(e){ out = ""; }
    return { ok: res.status === 0, status: res.status, out };
  }catch(e){
    return { ok: false, status: -1, out: "CLI 调用异常:" + e.message };
  }finally{
    if (fd !== null){ try{ fs.closeSync(fd); }catch(e){} }
    try{ fs.rmSync(logPath, { force: true }); }catch(e){}
  }
}
const L2_PROJECT_DIR = path.join(os.tmpdir(), "cc-helper-l2-project");
function prepareProject(appid){
  const tmp = L2_PROJECT_DIR;
  try{ fs.rmSync(tmp, { recursive: true, force: true }); }catch(e){}
  fs.mkdirSync(tmp, { recursive: true });
  fs.cpSync(path.join(ROOT, "miniprogram"), path.join(tmp, "miniprogram"), { recursive: true });
  const cfg = JSON.parse(fs.readFileSync(path.join(ROOT, "project.config.json"), "utf8"));
  cfg.appid = appid;
  fs.writeFileSync(path.join(tmp, "project.config.json"), JSON.stringify(cfg, null, 2));
  return tmp;
}
function detectTestAppid(){
  const base = path.join(os.homedir(), "Library/Application Support/微信开发者工具");
  if (!fs.existsSync(base)) return null;
  for (const d of fs.readdirSync(base)){
    const dir = path.join(base, d, "WeappLocalData");
    if (!fs.existsSync(dir)) continue;
    for (const f of (fs.readdirSync(dir).filter(x => /^localstorage_.*\.json$/.test(x)))){
      try{
        const hit = (function find(node, depth){
          if (!node || typeof node !== "object" || depth > 6) return null;
          if (node.appId && node.appName && /测试号/.test(node.appName) &&
              (!node.compileType || node.compileType === "weapp")){
            return { appid: node.appId, appName: node.appName };
          }
          for (const v of Object.values(node)){ const r = find(v, depth + 1); if (r) return r; }
          return null;
        })(JSON.parse(fs.readFileSync(path.join(dir, f), "utf8")), 0);
        if (hit) return hit;
      }catch(e){}
    }
  }
  return null;
}

/* ---------------- 断言与结果 ---------------- */
const RESULTS = [];
function assert(cond, msg){ if (!cond) throw new Error(msg || "断言失败"); }
function assertEq(a, e, what){ if (a !== e) throw new Error((what || "值") + " 期望 " + JSON.stringify(e) + ",实际 " + JSON.stringify(a)); }
async function step(name, fn){
  try{ return await fn(); }
  catch(e){ throw new Error("【" + name + "】" + ((e && e.message) || e)); }
}
const APP_LOGS = [];
function fmtLog(){ return APP_LOGS.slice(-4).map(l => " | " + l).join(""); }

/* ---------------- 运行时工具(mp 连接后注入) ---------------- */
let mp = null;

/* mockWxMethod 在页面切换/上下文重建窗口会被拒(wx.xxx not exists)→ 重试到稳(模块级)。
   ⚠️ MOCKED_NOW 登记实际 mock 过的方法:对从未 mock 的方法调 restoreWxMethod 会破坏
   懒注入桥接(后续同 API 的 mock/真实调用报 not exists,实测)→ 只还原登记过的。 */
const MOCKED_NOW = new Set();
async function mockRetry(method, fn, tries){
  let lastErr = null;
  for (let i = 0; i < (tries || 5); i++){
    try{ await mp.mockWxMethod(method, fn); MOCKED_NOW.add(method); return; }
    catch(e){ lastErr = e; await sleep(700); }
  }
  throw new Error("mockWxMethod(" + method + ") 多次失败:" + (lastErr && lastErr.message));
}
function rt(){ /* 返回绑定好的工具集(在 main 里闭包赋值) */ return RT; }
let RT = null;

function makeHelpers(){
  async function callWx(method, ...args){
    return await mp.callWxMethod(method, ...args);
  }
  async function seed(db, prefs){
    await callWx("setStorageSync", LS_KEY, JSON.stringify(db));
    await callWx("setStorageSync", PREFS_KEY, JSON.stringify(prefs || {}));
  }
  async function clearExtraKeys(){
    for (const k of [AI_KEY, CORRUPTED_KEY, TOAST_LOG, REQ_LOG]){
      try{ await callWx("removeStorageSync", k); }catch(e){}
    }
  }
  async function readDb(){
    const raw = await callWx("getStorageSync", LS_KEY);
    if (!raw) return null;
    try{ return typeof raw === "object" ? raw : JSON.parse(raw); }catch(e){ return null; }
  }
  async function readKeyRaw(key){
    const raw = await callWx("getStorageSync", key);
    if (raw === null || raw === undefined || raw === "") return null;
    if (typeof raw === "object") return raw;
    const s = String(raw).trim();
    if (!s) return null;
    try{ return JSON.parse(s); }catch(e){ return raw; }
  }
  function iso(offsetDays){ return CORE.toISO(CORE.addDays(CORE.today(), offsetDays)); }
  function baseDb(over){
    return Object.assign({
      schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: false, defaultTool: null, lastCategory: null, lastShelfByCat: {},
      deviceId: "d-e2e-round1",
      categories: CORE.DEFAULTS.categories.map(c => Object.assign({}, c)),
      items: []
    }, over || {});
  }
  function item(over){
    return Object.assign({
      id: "it-" + Math.random().toString(36).slice(2, 8),
      name: "物品", cat: "c_cos",
      prod: "", shelfVal: "", shelfUnit: "m", openDate: "", openVal: "", openUnit: "m",
      directExpiry: "", note: "",
      createdAt: Date.now() - 86400000, alerted: "", ackAt: null, handledAt: null
    }, over || {});
  }
  async function replayColdStart(){
    await mp.evaluate(function(){ getApp().onLaunch(); });
    await sleep(1200);
  }
  async function waitFor(fn, timeout, what){
    const t0 = Date.now();
    for(;;){
      if (await fn()) return true;
      if (Date.now() - t0 > (timeout || 8000)) throw new Error((what || "条件") + " 超时未满足");
      await sleep(250);
    }
  }
  async function waitReady(){
    await mp.evaluate(function(){
      var app = getApp();
      if (!app || !app.globalData) return;
      app.globalData.__e2eReady = false;
      var r = app.globalData.ready;
      if (r && r.then){ r.then(function(){ app.globalData.__e2eReady = true; }, function(){ app.globalData.__e2eReady = true; }); }
      else { app.globalData.__e2eReady = true; }
    });
    await waitFor(async () => !!(await mp.evaluate(function(){ return !!(getApp() && getApp().globalData && getApp().globalData.__e2eReady); })), 10000, "等冷启动读盘兑现");
    await sleep(800);
  }
  async function go(route){
    const page = await mp.reLaunch(route);
    await sleep(400);
    return page;
  }
  async function cur(){
    return await mp.currentPage();
  }
  async function data(){
    return await (await mp.currentPage()).data();
  }
  /* 元素操作统一带「等出现 + 上下文失效重查」:慢渲染时查不到、重渲染后句柄过期(No context found)都可自愈 */
  function elRetryable(e){
    const m = String((e && e.message) || e);
    return m.indexOf("No context") >= 0 || m.indexOf("not exists") >= 0 || m.indexOf("不存在") >= 0 || m.indexOf("找不到") >= 0
      || m.indexOf("timeout waiting for automator response") >= 0;   // 负载下的瞬时停滞,重查可自愈
  }
  async function tap(selector, opt){
    opt = opt || {};
    let lastErr = null;
    for (let i = 0; i < 5; i++){
      try{
        const page = await mp.currentPage();
        const el = await page.$(selector);
        assert(el, "找不到元素 " + selector);
        await el.tap();
        await sleep(opt.sleep === undefined ? 300 : opt.sleep);
        return;
      }catch(e){ lastErr = e; if (!elRetryable(e)) throw e; await sleep(400); }
    }
    throw lastErr;
  }
  async function tapNth(selector, n, opt){
    opt = opt || {};
    let lastErr = null;
    for (let i = 0; i < 5; i++){
      try{
        const page = await mp.currentPage();
        const els = await page.$$(selector);
        assert(els.length > n, "元素 " + selector + "[" + n + "] 不存在(共" + els.length + ")");
        await els[n].tap();
        await sleep(opt.sleep === undefined ? 300 : opt.sleep);
        return;
      }catch(e){ lastErr = e; if (!elRetryable(e)) throw e; await sleep(400); }
    }
    throw lastErr;
  }
  async function taps(selector){
    const page = await mp.currentPage();
    return await page.$$(selector);
  }
  async function input(selector, value){
    let lastErr = null;
    for (let i = 0; i < 6; i++){
      try{
        const page = await mp.currentPage();
        const el = await page.$(selector);
        if (!el) throw new Error("找不到输入框 " + selector);
        await el.input(value);
        await sleep(200);
        return;
      }catch(e){ lastErr = e; if (!elRetryable(e)) throw e; await sleep(400); }
    }
    throw lastErr;
  }
  /** 在打开的日历上精确点某 ISO:按 calCells 数据索引 → $$(".cd-cell")[idx] 真实点击 */
  async function pickDate(page, iso){
    await waitFor(async () => (await page.data()).calOpen === true, 4000, "日历开");
    const d = await page.data();
    const cells = (d.calCells || []);
    const idx = cells.findIndex(c => c.iso === iso);
    assert(idx >= 0, "日历中找不到 " + iso);
    assert(cells[idx].disabled !== true, "目标格被禁用 " + iso);
    let picked = false;
    for (let i = 0; i < 5 && !picked; i++){
      try{
        const els = await page.$$(".cd-cell");
        assert(els.length === cells.length, "格子元素数 " + els.length + " 与数据 " + cells.length + " 不一致");
        await els[idx].tap();
        picked = true;
      }catch(e){ if (!elRetryable(e)) throw e; await sleep(350); }
    }
    assert(picked, "点选日期格失败 " + iso);
    await waitFor(async () => (await page.data()).calOpen === false, 4000, "选后关层");
  }
  async function shot(tcId, attempt, tag){
    try{
      const dir = path.join(SHOT_DIR, tcId);
      fs.mkdirSync(dir, { recursive: true });
      await mp.screenshot({ path: path.join(dir, "attempt-" + attempt + (tag ? "-" + tag : "") + ".png") });
    }catch(e){ /* 截图能力缺失不影响判定 */ }
  }
  /* ---- toast 捕获(字面量烘焙,与 l2-smoke 同坑规避) ---- */
  async function installToastMock(){
    const body = [
      "var KEY = " + JSON.stringify(TOAST_LOG) + ";",
      "var arr = wx.getStorageSync(KEY);",
      "if (typeof arr === 'string') arr = JSON.parse(arr || '[]');",
      "if (!Array.isArray(arr)) arr = [];",
      "arr.push({ title: options.title });",
      "wx.setStorageSync(KEY, JSON.stringify(arr));",
      "if (options.success) options.success({});",
      "return true;"
    ].join("\n");
    await mockRetry("showToast", new Function("options", body));
  }
  async function clearToasts(){ try{ await callWx("removeStorageSync", TOAST_LOG); }catch(e){} }
  async function toasts(){
    const raw = await readKeyRaw(TOAST_LOG);
    return Array.isArray(raw) ? raw.map(x => x.title) : [];
  }
  /* ---- 确认弹窗自动 confirm ---- */
  async function installConfirmMock(){
    await mockRetry("showModal", function(){ return { confirm: true, cancel: false }; });
  }
  /* ---- 识别链路 mock:chooseMedia→压缩→读文件→b64→request(两跳) ---- */
  async function installOcrMocks(opt){
    opt = opt || {};
    const ocrText = opt.ocrText || "纯牛奶\n生产日期 2026-10-01\n保质期 6 个月";
    const extractObj = opt.extractObj || { name: "纯牛奶", prodDate: "2026-10-01", shelfVal: 6, shelfUnit: "m" };
    const delayMs = opt.delayMs || 0;
    await callWx("setStorageSync", AI_KEY, "sk-e2e-mock-0001");   // 密钥只在 mock request 下存在,不出网
    // ⚠️ automator 会把 mock 返回值做序列化 → 嵌套函数(readFile)会被剥掉 → 不能 mock getFileSystemManager。
    //   对策:evaluate 里用**真** FileSystemManager 往沙箱写一张真 1x1 JPEG,读文件/转 b64 走真实实现。
    const ud = await mp.evaluate(function(){ return wx.env.USER_DATA_PATH; });
    const made = await mp.evaluate(function(){
      try{
        var fsm = wx.getFileSystemManager();
        var p = wx.env.USER_DATA_PATH + "/e2e-ocr.jpg";
        fsm.writeFileSync(p, "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwcJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPDs0NDT/wAALCAABAAEBAREA/8QAFAABAQAAAAAAAAAAAAAAAAAAAAP/2gAMAwEAAhEDEQA/AKgA/9k=", "base64");
        return "ok";
      }catch(e){ return "err:" + ((e && e.message) || e); }
    });
    if (made !== "ok") throw new Error("沙箱测试图写入失败:" + made);
    const realPath = String(ud) + "/e2e-ocr.jpg";
    await mockRetry("chooseMedia", new Function([
      "console.log('[e2e-mock] chooseMedia hit');",
      "return { tempFiles: [{ tempFilePath: " + JSON.stringify(realPath) + " }] };"
    ].join("\n")));
    await mockRetry("compressImage", new Function("o", [
      "console.log('[e2e-mock] compressImage hit');",
      "return { compressedFilePath: " + JSON.stringify(realPath) + " };"
    ].join("\n")));
    await mockRetry("request", new Function("options", [
      "var REQ_KEY = " + JSON.stringify(REQ_LOG) + ";",
      "var arr = wx.getStorageSync(REQ_KEY);",
      "if (typeof arr === 'string') arr = JSON.parse(arr || '[]');",
      "if (!Array.isArray(arr)) arr = [];",
      "var msg = (options && options.data && options.data.messages && options.data.messages[0]) || {};",
      "var hop = Array.isArray(msg.content) ? 'ocr' : 'extract';",
      "arr.push({ hop: hop });",
      "wx.setStorageSync(REQ_KEY, JSON.stringify(arr));",
      "console.log('[e2e-mock] request hit hop=' + hop);",
      "var isImg = Array.isArray(msg.content);",
      "var content = isImg ? " + JSON.stringify(ocrText) + " : JSON.stringify(" + JSON.stringify(extractObj) + ");",
      "var payload = { statusCode: 200, data: { choices: [{ message: { content: content } }] } };",
      "var delay = " + String(delayMs) + ";",
      "if (delay > 0){ setTimeout(function(){ options.success(payload); }, delay); return; }",
      "return payload;"
    ].join("\n")));
  }
  async function reqLog(){
    const raw = await readKeyRaw(REQ_LOG);
    return Array.isArray(raw) ? raw : [];
  }
  async function clearReqLog(){ try{ await callWx("removeStorageSync", REQ_LOG); }catch(e){} }
  async function restoreMocks(){
    for (const m of Array.from(MOCKED_NOW)){
      try{ await mp.restoreWxMethod(m); }catch(e){}
    }
    MOCKED_NOW.clear();
  }
  /* ---- 指定时钟(mock getHours;用后恢复) ---- */
  async function mockHour(h){
    await mp.evaluate(new Function("h", [
      "if (!Date.prototype.__realGetHours){ Date.prototype.__realGetHours = Date.prototype.getHours; }",
      "Date.prototype.getHours = function(){ return h; };",
      "return true;"
    ].join("\n")).toString().length ? [h] : [h]);  // 占位,实际走下面的直译
  }
  return {
    callWx, seed, clearExtraKeys, readDb, readKeyRaw, iso, baseDb, item,
    replayColdStart, waitFor, waitReady, go, cur, data, tap, tapNth, taps, input, pickDate, shot,
    installToastMock, clearToasts, toasts, installConfirmMock,
    installOcrMocks, reqLog, clearReqLog, restoreMocks, mockHour
  };
}

/* mockHour 需要参数烘焙(evaluate 无闭包)——单独实现 */
async function mockHourImpl(h){
  const fn = new Function("h", [
    "if (!Date.prototype.__realGetHours){ Date.prototype.__realGetHours = Date.prototype.getHours; }",
    "Date.prototype.getHours = function(){ return h; };",
    "return true;"
  ].join("\n"));
  // evaluate 的函数体里不能引用外部变量 → 用 callFunction 传参不可行,改为把 h 烘焙进函数体
  const baked = new Function([
    "if (!Date.prototype.__realGetHours){ Date.prototype.__realGetHours = Date.prototype.getHours; }",
    "Date.prototype.getHours = function(){ return " + Number(h) + "; };",
    "return true;"
  ].join("\n"));
  await mp.evaluate(baked);
}
async function restoreClock(){
  await mp.evaluate(function(){
    if (Date.prototype.__realGetHours){ Date.prototype.getHours = Date.prototype.__realGetHours; }
    return true;
  });
}

module.exports = { /* 仅占位,本文件可直接执行 */ };

/* ================================================================ 用例 */
const CASES = [];
function tc(id, title, fn){ CASES.push({ id, title, fn }); }

/* ---------- EX-01 首启空态(无任何存储键) ---------- */
tc("EX-01", "首启空态:首页/添加/提醒中心/设置全可用", async (H) => {
  await H.callWx("clearStorageSync");          // 彻底空仓(含影子键)
  await H.replayColdStart();
  await H.go("/pages/home/index");
  const home = await H.cur();
  await H.waitFor(async () => (await home.data()).loading === false, 8000, "首页渲染");
  const hd = await home.data();
  assertEq((hd.list || []).length, 0, "首页列表空");
  const total = (hd.stats || []).reduce((s, x) => s + (Number(x.n) || 0), 0);
  assertEq(total, 0, "统计全零");
  await H.shot("EX-01", 1, "home-empty");
  await H.go("/pages/add/index");
  const add = await H.cur();
  await H.waitFor(async () => (await add.data()).loading === false, 8000, "添加页渲染");
  const ad = await add.data();
  assertEq(ad.form.name, "", "表单干净无预填");
  assertEq((ad.cats || []).length >= 1, true, "默认分类仍在(不属于用户数据)");
  await H.go("/pages/alert/index");
  const al = await H.cur();
  await H.waitFor(async () => (await al.data()).loading === false, 8000, "提醒中心渲染");
  const ald = await al.data();
  assertEq((ald.expiring || []).length + (ald.expired || []).length + (ald.muted || []).length, 0, "三分区全空");
  assert(!!ald.emptyKind || ald.emptyText === "" || typeof ald.emptyText === "string", "空态文案就绪");
  await H.shot("EX-01", 2, "alert-empty");
  await H.go("/pages/settings/index");
  const st = await H.cur();
  await H.waitFor(async () => (await st.data()).loading === false, 8000, "设置页渲染");
  assert(!(await H.readKeyRaw(AI_KEY)), "无残留密钥");
});

/* ---------- EX-02 损坏主键冷启动(静默恢复) ---------- */
tc("EX-02", "主键写脏 JSON→冷启动:副本留证+空库重建+页面可用", async (H) => {
  await H.callWx("clearStorageSync");
  await H.callWx("setStorageSync", "shelf-life-manager-v1", "{not-json 脏数据");
  await H.replayColdStart();
  const db = await H.readDb();
  assert(!!db && Array.isArray(db.items) && db.items.length === 0, "主键重建为空库,实际 " + JSON.stringify(db && db.items));
  assert(!!(await H.readKeyRaw("shelf-life-manager-v1_corrupted")), "损坏副本留证(_corrupted)");
  await H.go("/pages/home/index");
  const home = await H.cur();
  await H.waitFor(async () => (await home.data()).loading === false, 8000, "首页渲染");
  assertEq((await home.data()).list.length, 0, "首页空列表可用");
  await H.shot("EX-02", 1, "recovered");
  // 恢复后录入一件仍正常(重建库可写)
  await H.go("/pages/add/index");
  const add = await H.cur();
  await H.waitFor(async () => (await add.data()).loading === false, 8000, "添加页渲染");
  await H.tapNth(".cselect", 0);
  await H.input(".name-in", "EX02 恢复件");
  await H.tapNth(".seg-item", 2);
  await H.tap('.val[data-target="direct"]');
  await H.pickDate(add, H.iso(3));
  await H.installToastMock(); await H.clearToasts();
  const formBeforeSave = (await H.data()).form;
  console.log("[e2e-dbg] EX-02 form=" + JSON.stringify(formBeforeSave));
  await H.tap(".btn-primary.save");
  // 恢复出的新库没有 continuousMode 字段 → 默认开启(add/index.js L1229:!== false)
  // → 保存后【留页连续录入】:toast「已保存，继续录入下一件」+表单重置(分类预填)
  await H.waitFor(async () => (await H.toasts()).some(t => String(t).indexOf("继续录入") >= 0), 6000, "留页连续录入 toast");
  assert((await H.cur()).path.indexOf("pages/add/index") >= 0, "默认连续录入=留页");
  const dAfter = await H.data();
  assertEq(dAfter.form.name, "", "表单已重置");
  assertEq(dAfter.form.cat, "c_cos", "分类预填上一件");
  await sleep(500);
  const db2 = await H.readDb();
  assertEq(db2.items.length, 1, "重建库可写");
  assertEq(db2.items[0].name, "EX02 恢复件", "落盘内容正确");
});

/* ---------- EX-03 导出(本机剪贴板·mock 捕获) ---------- */
tc("EX-03", "导出:用户主动触发→剪贴板内容与台账一致;AI 密钥不进导出", async (H) => {
  await H.seed(H.baseDb({ items: [H.item({ name: "EX03 导出件", directExpiry: H.iso(2) })] }));
  await H.callWx("setStorageSync", AI_KEY, "sk-e2e-ex03-not-exported");
  await H.replayColdStart();
  await H.go("/pages/settings/index");
  const st = await H.cur();
  await H.waitFor(async () => (await st.data()).loading === false, 8000, "设置页渲染");
  await H.installToastMock(); await H.clearToasts();
  await mockRetry("requirePrivacyAuthorize", function(){ console.log("[e2e-mock] requirePrivacyAuthorize hit"); return { errMsg: "requirePrivacyAuthorize:ok" }; });
  await mockRetry("setClipboardData", new Function("options", [
    "console.log('[e2e-mock] setClipboardData hit');",
    "var KEY = " + JSON.stringify("__e2e_clip") + ";",
    "var o = options && options.data;",
    "wx.setStorageSync(KEY, (typeof o) + '|' + (o && typeof o === 'object' ? JSON.stringify(o).slice(0, 260) : String(o).slice(0, 320)));",
    "if (options && options.success) options.success({});",
    "return { errMsg: 'setClipboardData:ok' };"
  ].join("\n")));
  // 导出按钮 = 隐私授权按钮(class row tap export-row,bindtap=onExport);
  // requirePrivacyAuthorize/setClipboardData 已 mock → 点按即走通完整页面链路
  await H.tap(".export-row");
  await H.waitFor(async () => !!(await H.readKeyRaw("__e2e_clip")), 6000, "剪贴板被写入(mock 捕获)");
  const clip = String(await H.readKeyRaw("__e2e_clip") || "");
  console.log("[e2e-dbg] EX-03 clip=" + clip.slice(0, 340));
  assert(clip.indexOf("string|") === 0, "剪贴板 data 应为字符串(payload=JSON.stringify),实际 " + clip.slice(0, 60));
  assert(clip.indexOf("EX03 导出件") >= 0, "导出含台账数据");
  assert(String(clip).indexOf("sk-e2e") < 0, "AI 密钥绝不进导出(DoD 98)");
  await H.shot("EX-03", 1, "export-done");
  await mp.restoreWxMethod("setClipboardData"); MOCKED_NOW.delete("setClipboardData");
  await mp.restoreWxMethod("requirePrivacyAuthorize"); MOCKED_NOW.delete("requirePrivacyAuthorize");
});

/* ================================================================ 主流程 */
(async function main(){
  fs.mkdirSync(OUT_DIR, { recursive: true });
  console.log("========================================================");
  console.log("E2E round-2 探索(cycle 2026-10-28-defect-fix-e2e)");
  console.log("========================================================");

  const found = detectTestAppid();
  if (!found){ console.log("✗ 找不到测试号 AppID"); process.exit(2); }
  console.log("AppID:" + found.appid + " " + found.appName);

  console.log("关旧会话…");
  devtoolsCli(["close", "--project", L2_PROJECT_DIR], { timeout: 60000 });
  const projDir = prepareProject(found.appid);
  console.log("临时工程:" + projDir);
  let cli = devtoolsCli(["auto", "--project", projDir, "--auto-port", String(AUTO_PORT), "--trust-project"], { timeout: 600000 });
  if (!/autoPort/.test(cli.out)){
    console.log("(重试一次)…"); await sleep(10000);
    cli = devtoolsCli(["auto", "--project", projDir, "--auto-port", String(AUTO_PORT), "--trust-project"], { timeout: 600000 });
  }
  if (!/autoPort/.test(cli.out)){
    console.log("(退出 IDE 重来)…");
    devtoolsCli(["quit"], { timeout: 120000 }); await sleep(15000);
    cli = devtoolsCli(["auto", "--project", projDir, "--auto-port", String(AUTO_PORT), "--trust-project"], { timeout: 600000 });
  }
  if (!/autoPort/.test(cli.out)){
    console.log("✗ 自动化端口未起:\n" + cli.out.split("\n").slice(-10).join("\n"));
    process.exit(2);
  }
  console.log("✓ 自动化端口:" + AUTO_PORT);

  const automator = require(path.join(ROOT, "node_modules", "miniprogram-automator"));
  try{ mp = await automator.connect({ wsEndpoint: WS_ENDPOINT }); }
  catch(e){ console.log("✗ 连不上:" + e.message); process.exit(2); }
  console.log("✓ 已连接\n");
  try{
    mp.on("console", function(log){
      let s;
      try{
        if (typeof log === "string") s = log;
        else if (log && Array.isArray(log.args)) s = log.args.map(a => typeof a === "string" ? a : JSON.stringify(a)).join(" ");
        else s = JSON.stringify(log);
      }catch(e){ s = String(log); }
      APP_LOGS.push(String(s).slice(0, 240));
      if (APP_LOGS.length > 80) APP_LOGS.shift();
    });
    mp.on("exception", function(e){
      APP_LOGS.push("[exception] " + String((e && (e.message || e.errMsg)) || e).slice(0, 240));
      if (APP_LOGS.length > 80) APP_LOGS.shift();
    });
  }catch(e){}

  RT = makeHelpers();
  const H = RT;
  const only = onlyFilter();

  for (const c of CASES){
    if (only && !only.some(o => c.id.indexOf(o) >= 0 || o.indexOf(c.id) >= 0)){ console.log("· " + c.id + "(--only 跳过)"); continue; }
    const t0 = Date.now();
    try{
      await H.clearExtraKeys();
      await c.fn(H);
      await H.restoreMocks();
      await restoreClock();
      RESULTS.push({ id: c.id, title: c.title, ok: true, ms: Date.now() - t0, note: "" });
      console.log("✓ " + c.id + " " + c.title + " (" + (Date.now() - t0) + "ms)");
    }catch(e){
      await H.restoreMocks();
      await restoreClock();
      RESULTS.push({ id: c.id, title: c.title, ok: false, ms: Date.now() - t0, note: e.message + fmtLog() });
      console.log("✗ " + c.id + " " + c.title + " → " + e.message + fmtLog());
    }
  }

  fs.writeFileSync(path.join(OUT_DIR, "results.json"), JSON.stringify(RESULTS, null, 2));
  const pass = RESULTS.filter(r => r.ok).length;
  console.log("\n==== round-2 探索结果:" + pass + "/" + RESULTS.length + " 通过 ====");

  try{ await mp.disconnect(); }catch(e){}
  devtoolsCli(["close", "--project", projDir], { timeout: 60000 });
  try{ fs.rmSync(projDir, { recursive: true, force: true }); }catch(e){}
  process.exit(RESULTS.some(r => !r.ok) ? 1 : 0);
})().catch(e => { console.error("FATAL:", e); process.exit(2); });
