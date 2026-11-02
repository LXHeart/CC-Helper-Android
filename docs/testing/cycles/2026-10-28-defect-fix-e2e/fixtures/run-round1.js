/**
 * docs/testing/cycles/2026-10-28-defect-fix-e2e/fixtures/run-round1.js —— cycle 2026-10-28-defect-fix-e2e 第一轮用例执行器
 * ============================================================================
 * 复用 tools/l2-smoke.js 的基建模式(固定临时工程 + CLI 三级兜底 + miniprogram-automator),
 * 执行 docs/testing/test-cases.md 的 TC-001~TC-013。与 l2-smoke 串行共用端口 19119 与临时工程目录。
 *
 * 用法:node docs/testing/cycles/2026-10-28-defect-fix-e2e/fixtures/run-round1.js [--only TC-004,TC-005]
 * 结果:stdout 逐项 ✓/✗ + <本周期目录>/rounds/round-1/results.json(机器可读)
 * 证据:<本周期目录>/screenshots/round-1/<TC-ID>/attempt-N.png(关键断言点,尽力而为)
 *
 * 迁移注记(2026-11-02,文档迁移批 E):本文件原位于 `.e2e/stack/run-round1.js`,随 fullstack-e2e 周期资产整体迁入
 *   docs/testing/(三团默认目录;③ fixtures = 仅本周期已授权测试资产)。仅重算下方 ROOT / OUT_DIR / SHOT_DIR 的相对定位
 *   与本头注释里的路径,用例代码与断言一字未改。复跑会**覆盖** rounds/round-1/results.json 并向 screenshots/round-1/ 追加截图;
 *   2026-10-28 的原始结果以 rounds/round-1/results.md + logs/*.log 为准,复跑前请先另存现有 results.json。
 *
 * Mock 边界(与 state.md mode 一致):
 * - wx.request:OCR/抽取两跳的模拟响应(不出网;按 messages[0].content 形状分跳)
 * - wx.chooseMedia/compressImage/getFileSystemManager/arrayBufferToBase64:图片链路夹具
 * - wx.showToast:记录到 storage(断言用,不弹真窗)
 * - wx.showModal:自动 confirm(原生确认框不可元素操作)
 * - wx.setStorage:TC-009 延迟兑现(制造写在飞窗口)/计数
 * - wx.removeStorage/removeStorageSync:TC-008 指定键失败注入
 * - Date.prototype.getHours:TC-007 免打扰时钟(用后恢复)
 * 业务逻辑(页面/存储层/校验/提醒状态机)全部真实。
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
const OUT_DIR = path.join(CYCLE_DIR, "rounds", "round-1");
const SHOT_DIR = path.join(CYCLE_DIR, "screenshots", "round-1");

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

/* ---------- TC-001 录入→首页→详情→编辑→删除全链 ---------- */
tc("TC-001", "录入→首页→统计→详情→编辑→删除全链", async (H) => {
  await H.seed(H.baseDb());
  await H.replayColdStart();
  const add = await H.go("/pages/add/index");
  await H.waitFor(async () => (await add.data()).loading === false, 8000, "添加页渲染");
  await H.installToastMock(); await H.clearToasts();   // mock 需在真实页面渲染后安装(懒注入)
  await step("选分类", async () => {
    const chips = await add.$$(".cselect");
    assert(chips.length >= 2, "应有分类 chips");
    await chips[0].tap(); await sleep(200);
  });
  await step("填名称", async () => { await H.input(".name-in", "TC001 牛奶"); });
  await step("切直填并选未来7天", async () => {
    const segs = await add.$$(".seg-item");
    await segs[2].tap(); await sleep(200);
    await H.tap('.val[data-target="direct"]');
    await H.pickDate(add, H.iso(7));
  });
  await step("保存", async () => { await H.tap(".btn-primary.save"); });
  await H.waitFor(async () => (await H.cur()).path.indexOf("pages/home/index") >= 0, 6000, "跳回首页");
  const home = await H.cur();
  await H.waitFor(async () => (await home.data()).loading === false, 8000, "首页渲染");
  const hd = await home.data();
  assert(hd.list.some(x => x.name === "TC001 牛奶"), "首页列表应出现该件");
  const total = (hd.stats || []).reduce((s, x) => s + (Number(x.n) || 0), 0);
  assertEq(total, 1, "统计卡总数");
  await H.shot("TC-001", 1, "home");
  await step("进详情", async () => { await H.tap(".item"); });
  await H.waitFor(async () => (await H.cur()).path.indexOf("pages/detail/index") >= 0, 6000, "进详情");
  const dt = await H.cur();
  const dd = await dt.data();
  assert((dd.item && dd.item.name) === "TC001 牛奶", "详情名称正确,实际 " + JSON.stringify(dd.item && dd.item.name));
  await step("编辑改名", async () => {
    await H.tap(".btn-primary.op");
    await H.waitFor(async () => (await H.cur()).path.indexOf("pages/add/index") >= 0, 6000, "进编辑");
    await H.waitFor(async () => (await (await H.cur()).data()).loading === false, 8000, "编辑页渲染");
    await H.input(".name-in", "TC001 牛奶2");
    await H.tap(".btn-primary.save");
    await H.waitFor(async () => (await H.cur()).path.indexOf("pages/home/index") >= 0, 6000, "编辑保存回首页");
  });
  let hd2 = await (await H.cur()).data();
  assert(hd2.list.some(x => x.name === "TC001 牛奶2"), "改名后首页更新");
  await step("删除", async () => {
    await H.tap(".item");
    await H.waitFor(async () => (await H.cur()).path.indexOf("pages/detail/index") >= 0, 6000, "再进详情");
    await H.installConfirmMock();                    // 与 l2-smoke C5 同时序:详情页就绪后再装
    await H.tap(".btn-danger.op");
    try{
      await H.waitFor(async () => (await H.cur()).path.indexOf("pages/home/index") >= 0, 6000, "删除回首页");
    }catch(e){
      let route = "?";
      try{ route = (await H.cur()).path; }catch(_){}
      throw new Error(e.message + " | route=" + route + " | toasts=" + JSON.stringify(await H.toasts()));
    }
  });
  await H.waitFor(async () => {
    const d = await (await H.cur()).data();
    const t = (d.stats || []).reduce((s, x) => s + (Number(x.n) || 0), 0);
    return t === 0 && !d.list.some(x => x.name.indexOf("TC001") >= 0);
  }, 8000, "删除后统计归零");
  const db = await H.readDb();
  assertEq(db.items.length, 0, "主键 items 落盘为空");
});

/* ---------- TC-002 日期校验与定位(CR-003/011) ---------- */
tc("TC-002", "非法直填脏值编辑被拦+定位;半组;未来日禁选;清组后可存", async (H) => {
  await H.seed(H.baseDb({ items: [H.item({ name: "TC002 脏直填", directExpiry: "2026-02-30" })] }));
  await H.replayColdStart();
  await H.go("/pages/home/index");
  const home = await H.cur();
  await H.waitFor(async () => (await home.data()).loading === false, 8000, "首页渲染");
  await H.tap(".item");
  await H.waitFor(async () => (await H.cur()).path.indexOf("pages/detail/index") >= 0, 6000, "详情");
  await H.tap(".btn-primary.op");
  await H.waitFor(async () => (await H.cur()).path.indexOf("pages/add/index") >= 0, 6000, "编辑页");
  const add = await H.cur();
  await H.waitFor(async () => (await add.data()).loading === false, 8000, "编辑页渲染");
  await step("脏直填保存被拦并定位", async () => {
    await H.tap(".btn-primary.save");
    const d = await add.data();
    assertEq(d.err.direct, "该日期不存在", "err.direct");
    assertEq(d.mode, "direct", "应切到直填组定位错误");
  });
  let db = await H.readDb();
  assertEq(db.items.length, 1, "台账不变(仍1件)");
  await step("清除直填→生产组半组拦截", async () => {
    const clears = await add.$$(".date-clear");
    assert(clears.length >= 1, "直填清除入口存在");
    await clears[clears.length - 1].tap(); await sleep(200);
    const segs = await add.$$(".seg-item");
    await segs[0].tap(); await sleep(200);          // 切生产组
    await H.tap('.val[data-target="prod"]');
    await H.pickDate(add, H.iso(0));
    await H.tap(".btn-primary.save");
    const d = await add.data();
    assert(!!(d.err.shelf || d.err.prod), "半组应被拦,实际 err=" + JSON.stringify(d.err));
  });
  await step("未来日禁选(生产目标)", async () => {
    await H.tap('.val[data-target="prod"]');
    await H.waitFor(async () => (await add.data()).calOpen === true, 4000, "日历开");
    const d = await add.data();
    const fut = (d.calCells || []).find(c => c.iso === H.iso(7));
    assert(fut && fut.disabled === true, "未来7天格应 disabled");
    { const navs = await add.$$(".cal-nav");
      await navs[1].tap(); await sleep(250); }      // 翻月本身不关层(CR-004 顺带验证)
    assert((await add.data()).calOpen === true, "翻月后日历应保持打开");
  });
  await step("清空生产组→直填合法未来日→保存成功", async () => {
    await H.tap(".cal-ok"); await sleep(200);        // 关闭按钮关层
    assert((await add.data()).calOpen === false, "关闭按钮应关层");
    await H.tap(".group-clear");                     // 清空生产组(唯一显示组)
    await sleep(200);
    const segs = await add.$$(".seg-item");
    await segs[2].tap(); await sleep(200);
    await H.tap('.val[data-target="direct"]');
    await H.waitFor(async () => (await add.data()).calOpen === true, 4000, "直填日历开");
    { const navs = await add.$$(".cal-nav");
      await navs[1].tap(); await sleep(250); }
    const d2 = await add.data();
    assert((d2.calCells || []).some(c => c.iso === H.iso(7) && !c.disabled), "直填目标未来7天应有可选格");
    await H.pickDate(add, H.iso(7));
    await H.tap(".btn-primary.save");
    await H.waitFor(async () => (await H.cur()).path.indexOf("pages/home/index") >= 0, 6000, "保存回首页");
  });
  db = await H.readDb();
  assertEq(db.items.length, 1, "编辑落盘仍1件");
  assertEq(db.items[0].directExpiry, H.iso(7), "直填=未来7天");
});

/* ---------- TC-003 连续录入与悬空分类(CR-010/013) ---------- */
tc("TC-003", "连续录入留页清空预填;悬空分类不预填;已删分类拦截", async (H) => {
  await H.seed(H.baseDb({
    continuousMode: true,
    categories: CORE.DEFAULTS.categories.concat([{ id: "c_x", name: "TC3分类", def: false, order: 9 }]),
    lastCategory: "c_ghost", lastShelfByCat: {},
    items: [H.item({ name: "TC003 占位", cat: "c_x", directExpiry: H.iso(5) })]
  }));
  await H.replayColdStart();
  await H.go("/pages/add/index");
  const add = await H.cur();
  await H.waitFor(async () => (await add.data()).loading === false, 8000, "添加页渲染");
  let d = await add.data();
  assertEq(d.form.cat, "", "悬空 lastCategory 不得预填");
  assert(!(d.cats || []).some(c => c.id === "c_ghost"), "chips 不渲染已删分类");
  await step("选 c_x 录一件", async () => {
    const chips = await add.$$(".cselect");
    let idx = -1;
    for (let i = 0; i < chips.length; i++){ const t = await chips[i].text(); if (String(t).indexOf("TC3分类") >= 0){ idx = i; break; } }
    assert(idx >= 0, "找到自定义分类 chip");
    await chips[idx].tap(); await sleep(200);
    await H.input(".name-in", "TC003 第二件");
    const segs = await add.$$(".seg-item");
    await segs[2].tap(); await sleep(200);
    await H.tap('.val[data-target="direct"]');
    await H.pickDate(add, H.iso(0));
    await H.tap(".btn-primary.save");
  });
  await H.waitFor(async () => {
    d = await add.data();
    return d.loading === false && d.form.name === "" && d.form.cat === "c_x";
  }, 8000, "连续录入:留页+字段清空+分类预填");
  assertEq(d.mode, "shelf", "新表单 mode 回默认 shelf(CR-013)");
  const db1 = await H.readDb();
  assertEq(db1.items.length, 2, "两件落盘");
  assertEq(db1.lastCategory, "c_x", "lastCategory 更新为 c_x");
  await step("删掉两件与分类 c_x", async () => {
    await H.tap(".btn-ghost.finish");                 // 完成并返回首页
    await H.waitFor(async () => (await H.cur()).path.indexOf("pages/home/index") >= 0, 6000, "回首页");
    // 逐件删除
    for (let i = 0; i < 2; i++){
      await H.tap(".item");
      await H.waitFor(async () => (await H.cur()).path.indexOf("pages/detail/index") >= 0, 6000, "详情");
      await H.installConfirmMock();
      await H.tap(".btn-danger.op");
      await H.waitFor(async () => (await H.cur()).path.indexOf("pages/home/index") >= 0, 6000, "删除回首页");
      await sleep(400);
    }
    // 分类页删 c_x
    await H.go("/pages/category/index");
    const cat = await H.cur();
    await H.waitFor(async () => (await cat.data()).loading === false, 8000, "分类页渲染");
    const cd = await cat.data();
    const rowIdx = (cd.cats || []).findIndex(c => c.id === "c_x");
    assert(rowIdx >= 0, "分类页有 c_x");
    // WXML:删除按钮仅对非默认分类渲染(wx:if="{{!item.def}}")→ 按行索引取按钮的假设不成立
    const deletable = (cd.cats || []).filter(c => !c.def);
    assert(deletable.length === 1 && deletable[0].id === "c_x",
      "仅 c_x 一个自建分类可删,实际 " + JSON.stringify(deletable.map(c => c.id)));
    await H.installConfirmMock();
    await H.tap(".op-btn.danger", { sleep: 600 });
  });
  const db2 = await H.readDb();
  assert(!db2.categories.some(c => c.id === "c_x"), "c_x 已删");
  assert(db2.lastCategory !== "c_x", "删分类时 lastCategory 引用应被清(CR-010),实际 " + JSON.stringify(db2.lastCategory));
  await step("再进添加页:不预填已删分类;空分类保存被拦", async () => {
    await H.go("/pages/add/index");
    const add2 = await H.cur();
    await H.waitFor(async () => (await add2.data()).loading === false, 8000, "添加页2");
    let d2 = await add2.data();
    assertEq(d2.form.cat, "", "已删分类不预填");
    await H.input(".name-in", "TC003 无分类件");
    const segs = await add2.$$(".seg-item");
    await segs[2].tap(); await sleep(200);
    await H.tap('.val[data-target="direct"]');
    await H.pickDate(add2, H.iso(0));
    await H.tap(".btn-primary.save");
    await sleep(500);
    d2 = await add2.data();
    assertEq(d2.err.cat, "请选择物品分类", "无分类保存被拦(CR-010)");
  });
});

/* ---------- TC-004 日历弹层交互(CR-004) ---------- */
tc("TC-004", "连续翻月不关层;标题/空白不关;禁用格不关;选今天回填;遮罩与关闭", async (H) => {
  await H.seed(H.baseDb());
  await H.replayColdStart();
  await H.go("/pages/add/index");
  const add = await H.cur();
  await H.waitFor(async () => (await add.data()).loading === false, 8000, "添加页渲染");
  await H.tap('.val[data-target="prod"]');
  await H.waitFor(async () => (await add.data()).calOpen === true, 4000, "日历开");
  let d = await add.data();
  const m0 = d.calMonth, y0 = d.calYear;
  await step("连续翻 3 个月不关层", async () => {
    const navsNext = await add.$$(".cal-nav");
    assert(navsNext.length >= 2, "翻月按钮存在");
    for (let i = 1; i <= 3; i++){
      await H.tapNth(".cal-nav", 1, { sleep: 250 });
      const dd = await add.data();
      assert(dd.calOpen === true, "第" + i + "次翻月后日历应保持打开");
    }
  });
  await step("点标题/星期表头/容器空白不关", async () => {
    await H.tap(".cal-title"); await sleep(200);
    assert((await add.data()).calOpen === true, "点标题不关");
    await H.tap(".cd-wd"); await sleep(200);
    assert((await add.data()).calOpen === true, "点表头不关");
  });
  await step("翻回当月选今天→回填并关层", async () => {
    for (let i = 0; i < 3; i++){ await H.tapNth(".cal-nav", 0, { sleep: 200 }); }
    const dd = await add.data();
    assertEq(dd.calMonth, m0, "翻回当月");
    await H.pickDate(add, H.iso(0));
    const d3 = await add.data();
    assertEq(d3.form.prod, H.iso(0), "生产日期=今天");
  });
  await step("未来格 disabled 点不动(生产)", async () => {
    await H.tap('.val[data-target="prod"]');
    await H.waitFor(async () => (await add.data()).calOpen === true, 4000, "再开");
    await H.tapNth(".cal-nav", 1, { sleep: 250 });
    const dd = await H.data();
    const fut = (dd.calCells || []).find(c => c.iso === H.iso(7));
    if (fut && fut.disabled){
      // 页面句柄多次翻月后会过期(No context found)→ onCalPick 改走 evaluate 取当前页
      const iso7 = H.iso(7);
      await mp.evaluate(new Function([
        "var ps = getCurrentPages();",
        "var p = ps[ps.length - 1];",
        "if (p && p.onCalPick) p.onCalPick({ currentTarget: { dataset: { iso: " + JSON.stringify(iso7) + " } } });",
        "return true;"
      ].join("\n")));
      await sleep(250);
      const d4 = await H.data();
      assert(d4.calOpen === true, "禁用格点击后不关层");
      assert(d4.form.prod === H.iso(0), "禁用格不回填");
    }
  });
  await step("遮罩关闭与按钮关闭", async () => {
    await H.tap(".cal-ok"); await sleep(200);
    assert((await add.data()).calOpen === false, "关闭按钮");
    await H.tap('.val[data-target="prod"]');
    await H.waitFor(async () => (await add.data()).calOpen === true, 4000, "三开");
    await H.tap(".mask");
    await H.waitFor(async () => (await add.data()).calOpen === false, 4000, "遮罩关闭");
  });
});

/* ---------- TC-005 清除与定位(CR-011) ---------- */
tc("TC-005", "清除不触发日历;清空一组零破坏;隐藏组错误定位", async (H) => {
  await H.seed(H.baseDb());
  await H.replayColdStart();
  await H.go("/pages/add/index");
  const add = await H.cur();
  await H.waitFor(async () => (await add.data()).loading === false, 8000, "添加页");
  await step("选生产日期后点清除:字段空且日历不开", async () => {
    await H.tap('.val[data-target="prod"]');
    await H.pickDate(add, H.iso(0));
    let d = await add.data();
    assertEq(d.form.prod, H.iso(0), "已选生产日期");
    await H.tap(".date-clear"); await sleep(250);
    d = await add.data();
    assertEq(d.form.prod, "", "清除后生产日期为空");
    assert(d.calOpen === false, "点清除不得顺带打开日历");
  });
  await step("清空这一组:只清本组", async () => {
    await H.tap('.val[data-target="prod"]');
    await H.pickDate(add, H.iso(0));
    await H.input(".num-in", "6"); await sleep(200);
    // 开封组填点东西(切组填写)
    const segs = await add.$$(".seg-item");
    await segs[1].tap(); await sleep(200);
    await H.tap('.val[data-target="open"]');
    await H.pickDate(add, H.iso(0));
    // 切回生产组点清空这一组
    const segs2 = await add.$$(".seg-item");
    await segs2[0].tap(); await sleep(200);
    await H.tap(".group-clear"); await sleep(250);
    const d = await add.data();
    assertEq(d.form.prod, "", "生产日期被清");
    assertEq(d.form.shelfVal, "", "保质期被清");
    assertEq(d.form.openDate, H.iso(0), "开封组不受影响(零破坏)");
  });
  await step("隐藏组错误定位:直填合法但生产组藏半组→保存切到生产组", async () => {
    // 构造:开封组已有日期(上面已填),但缺开封后期限 → 隐藏半组错误;当前切到直填填合法值保存
    const segs = await add.$$(".seg-item");
    await segs[2].tap(); await sleep(200);
    await H.tap('.val[data-target="direct"]');
    await H.pickDate(add, H.iso(0));
    await H.tap(".btn-primary.save"); await sleep(400);
    const d = await add.data();
    assertEq(d.mode, "open", "应切到第一个有错的隐藏组(开封组缺期限)");
    assert(!!d.err.open, "开封组错误可见");
  });
});

/* ---------- TC-006 已静音跨档无普通提醒(CR-007) ---------- */
tc("TC-006", "已静音物品跨档:无普通提醒、角标一致、档位照常置位", async (H) => {
  await H.seed(H.baseDb());                              // 空库预热(无 toast)
  await H.replayColdStart();
  await H.go("/pages/home/index");
  const warm = await H.cur();
  await H.waitFor(async () => (await warm.data()).loading === false, 8000, "首页预热");
  await H.installToastMock(); await H.clearToasts();
  await H.seed(H.baseDb({
    items: [
      H.item({ name: "TC006 静音件", cat: "c_cos", directExpiry: H.iso(0), ackAt: Date.now() - 86400000 }),
      H.item({ name: "TC006 正常件", cat: "c_cos", directExpiry: H.iso(-1) })
    ]
  }));
  await H.replayColdStart();
  await H.go("/pages/home/index");
  const home = await H.cur();
  await H.waitFor(async () => (await home.data()).loading === false, 8000, "首页渲染");
  await sleep(600);
  const hd = await home.data();
  // 角标:正常件计入,静音件不计
  assertEq(hd.badge, 1, "角标只含正常件");
  const ts = await H.toasts();
  assert(!ts.some(t => String(t).indexOf("TC006 静音件") >= 0), "静音件不得出现在聚合提示,实际 " + JSON.stringify(ts));
  const db = await H.readDb();
  const muted = db.items.find(x => x.name === "TC006 静音件");
  const normal = db.items.find(x => x.name === "TC006 正常件");
  assert(!!(muted.alerted && muted.alerted.length), "静音件档位照常置位,实际 " + JSON.stringify(muted.alerted));
  assert(!!muted.ackAt, "ackAt 保持");
  assert(!!(normal.alerted && normal.alerted.length), "正常件置位");
  await H.shot("TC-006", 1, "home");
});

/* ---------- TC-007 免打扰终局挂起与补一次(CR-008) ---------- */
tc("TC-007", "DND 时钟 mock:静音过期件挂起不归档;退出后恰好一次+落盘", async (H) => {
  await H.seed(H.baseDb());
  await H.replayColdStart();
  await H.go("/pages/home/index");
  const warm = await H.cur();
  await H.waitFor(async () => (await warm.data()).loading === false, 8000, "首页预热");
  await H.installToastMock(); await H.clearToasts();
  await H.seed(H.baseDb({
    dnd: true,
    items: [H.item({ name: "TC007 过期静音件", cat: "c_cos", directExpiry: H.iso(-3), ackAt: Date.now() - 3 * 86400000 })]
  }));
  await H.replayColdStart();
  await mockHourImpl(23);                              // 23 点:免打扰窗口
  await H.go("/pages/home/index");
  const home = await H.cur();
  await H.waitFor(async () => (await home.data()).loading === false, 8000, "首页渲染(DND)");
  await sleep(800);
  let ts = await H.toasts();
  assert(ts.length === 0, "免打扰期间不得弹终局 toast,实际 " + JSON.stringify(ts));
  let db = await H.readDb();
  let it = db.items[0];
  assert(!it.handledAt, "免打扰期间不得写 handledAt(内存与磁盘),实际 " + JSON.stringify(it.handledAt));
  const hdDnd = await home.data();
  assertEq(hdDnd.badge, 0, "DND 期间角标静默计数(静音件不计角标=0)");
  await H.shot("TC-007", 1, "dnd");
  await mockHourImpl(9);                               // 9 点:退出时段
  await H.go("/pages/home/index");
  const home2 = await H.cur();
  await H.waitFor(async () => (await home2.data()).loading === false, 8000, "首页渲染(出时段)");
  await sleep(800);
  ts = await H.toasts();
  const finalHits = ts.filter(t => String(t).indexOf("TC007 过期静音件") >= 0);
  assertEq(finalHits.length, 1, "退出时段后恰好一条终局提示,实际 " + JSON.stringify(ts));
  db = await H.readDb();
  it = db.items[0];
  assert(!!it.handledAt, "终局提示后 handledAt 落盘");
  await H.clearToasts();
  await H.go("/pages/home/index");
  await sleep(900);
  ts = await H.toasts();
  assert(!ts.some(t => String(t).indexOf("TC007") >= 0), "再进不重复终局提示,实际 " + JSON.stringify(ts));
  db = await H.readDb();
  const total = db.items.filter(x => x.handledAt).length;
  assertEq(total, 1, "归档一次");
  await restoreClock();
});

/* ---------- TC-008 清空三态与幂等(CR-009) ---------- */
tc("TC-008", "清空:附属键失败→部分提示;重试干净;密钥清除失败如实", async (H) => {
  await H.seed(H.baseDb({ items: [H.item({ name: "TC008 件", directExpiry: H.iso(3) })] }));
  await H.replayColdStart();
  await H.callWx("setStorageSync", CORRUPTED_KEY, "corrupt-tc008");
  await H.callWx("setStorageSync", AI_KEY, "sk-e2e-tc008");
  await H.go("/pages/settings/index");
  const st = await H.cur();
  await H.waitFor(async () => (await st.data()).loading === false, 8000, "设置页渲染");
  await H.installToastMock(); await H.clearToasts();
  await H.installConfirmMock();
  await step("注入 CORRUPTED_KEY 删除失败→部分提示", async () => {
    await mockRetry("removeStorage", new Function("options", [
      "var K = " + JSON.stringify(CORRUPTED_KEY) + ";",
      "console.log('[e2e-mock] removeStorage hit key=' + (options && options.key));",
      "if (options && options.key === K){ return { errMsg: 'removeStorage:fail injected' }; }",
      "try{ wx.removeStorageSync(options.key); }catch(e){}",
      "return {};"
    ].join("\n")));
    await H.tap(".row.tap.danger"); await sleep(900);
    const ts = await H.toasts();
    assert(ts.some(t => String(t).indexOf("部分") >= 0), "应提示部分未能清除,实际 " + JSON.stringify(ts));
    const db = await H.readDb();
    assert(!db || db.items.length === 0, "主库已清(键被删或空库),实际 " + JSON.stringify(db && db.items && db.items.length));
    assert(!!await H.readKeyRaw(CORRUPTED_KEY), "损坏副本仍残留(注入失败)");
    assert(!(await H.readKeyRaw(AI_KEY)), "密钥已一并清除(附属键尽力删除,失败不阻断)");
  });
  await step("重试(mock 恢复)→全部清除", async () => {
    await mp.restoreWxMethod("removeStorage");
    await H.tap(".row.tap.danger"); await sleep(900);
    const ts = await H.toasts();
    assert(ts.some(t => String(t).indexOf("已清空") >= 0), "重试应全部清除,实际 " + JSON.stringify(ts));
    assert(!await H.readKeyRaw(CORRUPTED_KEY), "副本已删");
    assert(!await H.readKeyRaw(AI_KEY), "密钥已删");
    assert(!await H.readKeyRaw(PREFS_KEY), "影子键已删");
    const db2b = await H.readDb();
    assert(!db2b || db2b.items.length === 0, "主键已删/空");
  });
  await step("密钥清除失败如实提示", async () => {
    await H.callWx("setStorageSync", AI_KEY, "sk-e2e-tc008b");
    await H.go("/pages/settings/index");
    const st2 = await H.cur();
    await H.waitFor(async () => (await st2.data()).loading === false, 8000, "设置页2");
    await mockRetry("removeStorageSync", new Function("key", [
      "var K = " + JSON.stringify(AI_KEY) + ";",
      "if (key === K){ throw new Error('injected remove fail'); }",
      "return true;"
    ].join("\n")));
    const btns = await st2.$$(".key-btn");
    assert(btns.length >= 2, "密钥按钮存在");
    await btns[btns.length - 1].tap(); await sleep(500);   // 清除密钥按钮
    const ts = await H.toasts();
    assert(ts.some(t => String(t).indexOf("失败") >= 0), "应如实提示清除失败,实际 " + JSON.stringify(ts));
    const d = await st2.data();
    assert(!!(d.aiKeyMasked || (d.aiKeyOn === true) || String(d.aiKeyStatus || "").indexOf("已配置") >= 0 || d.aiHaskey === true) || !!await H.readKeyRaw(AI_KEY),
      "界面应仍显示已配置(密钥残留):data=" + JSON.stringify({ m: d.aiKeyMasked, on: d.aiKeyOn, s: d.aiKeyStatus }));
    await mp.restoreWxMethod("removeStorageSync");
  });
});

/* ---------- TC-009 写在飞双击保存(CR-005) ---------- */
tc("TC-009", "快速连点+顶部入口只一件;失败释放锁可重试", async (H) => {
  await H.seed(H.baseDb());
  await H.replayColdStart();
  await H.go("/pages/add/index");
  const add = await H.cur();
  await H.waitFor(async () => (await add.data()).loading === false, 8000, "添加页");
  await step("填合法表单", async () => {
    const chips = await add.$$(".cselect");
    await chips[0].tap(); await sleep(200);
    await H.input(".name-in", "TC009 双击件");
    const segs = await add.$$(".seg-item");
    await segs[2].tap(); await sleep(200);
    await H.tap('.val[data-target="direct"]');
    await H.pickDate(add, H.iso(0));
  });
  await step("快速连点两次+顶部入口", async () => {
    await H.installToastMock(); await H.clearToasts();
    // 第一击走真实按钮;保存成功会跳页使按钮句柄失效,第二/三击改在同一次 evaluate 里连发,
    // 保证与第一击落在同一写入飞窗口(锁的交错语义由 L1 cr005 gated 桩覆盖,这里验证页面层结果)
    await H.tap(".btn-primary.save", { sleep: 0 });
    await mp.evaluate(function(){
      var ps = getCurrentPages();
      var p = ps[ps.length - 1];
      for (var i = 0; i < 2; i++){ if (p && p.onSaveTop) p.onSaveTop(); }
    });
  });
  await H.waitFor(async () => (await H.cur()).path.indexOf("pages/home/index") >= 0, 8000, "保存跳首页");
  const db = await H.readDb();
  const mine = db.items.filter(x => String(x.name).indexOf("TC009 双击件") >= 0);
  assertEq(mine.length, 1, "只产生一件,实际 " + mine.length + " 件(写在飞窗口的交错验证由 L1 cr005 gated 桩覆盖)");
  await step("失败释放锁:mock 失败→保存失败→恢复→可重试", async () => {
    await H.go("/pages/add/index");
    const add2 = await H.cur();
    await H.waitFor(async () => (await add2.data()).loading === false, 8000, "添加页2");
    await mockRetry("setStorage", function(){
      console.log("[e2e-mock] setStorage fail hit");
      return { errMsg: "setStorage:fail e2e-injected" };
    });
    const chips = await add2.$$(".cselect");
    await chips[0].tap(); await sleep(150);
    await H.input(".name-in", "TC009 重试件");
    const segs = await add2.$$(".seg-item");
    await segs[2].tap(); await sleep(150);
    await H.tap('.val[data-target="direct"]');
    await H.pickDate(add2, H.iso(0));
    await H.tap(".btn-primary.save");
    await H.waitFor(async () => (await H.toasts()).some(t => String(t).indexOf("失败") >= 0), 6000, "写失败 toast");
    assert((await H.cur()).path.indexOf("pages/add/index") >= 0, "失败停留当前页");
    await mp.restoreWxMethod("setStorage"); MOCKED_NOW.delete("setStorage");
    await H.tap(".btn-primary.save");
    await H.waitFor(async () => (await H.cur()).path.indexOf("pages/home/index") >= 0, 8000, "重试成功跳首页");
    const db2 = await H.readDb();
    assertEq(db2.items.filter(x => String(x.name).indexOf("TC009") >= 0).length, 2, "重试成功落盘");
  });
});

/* ---------- TC-010 OCR Mock 链路:核对清单/定位/分组保持(CR-012/013) ---------- */
tc("TC-010", "OCR mock:结构化清单+行定位+仅名称不动分组", async (H) => {
  await H.seed(H.baseDb());
  await H.replayColdStart();
  await H.go("/pages/add/index");
  const add = await H.cur();
  await H.waitFor(async () => (await add.data()).loading === false, 8000, "添加页");
  await step("识别第一张(名称+生产+保质期)", async () => {
    await H.installOcrMocks({});
    const entries = await add.$$(".voice-entry");
    assert(entries.length >= 2, "识别入口存在");
    await entries[entries.length - 1].tap();            // 图片识别入口(第二个)
    await H.waitFor(async () => !!(await add.data()).ocrResult, 10000, "结果浮层出现");
  });
  let d = await add.data();
  assert(d.ocrResult.kind === "success" || d.ocrResult.n > 0, "识别成功,实际 " + JSON.stringify(d.ocrResult.kind));
  assert((d.ocrResult.rows || []).length === 6, "结构化清单 6 行,实际 " + (d.ocrResult.rows || []).length);
  const nameRow = (d.ocrResult.rows || []).find(r => r.key === "name");
  assert(nameRow && nameRow.status === "filled", "名称行=已填入");
  assertEq(d.ocrResult.groupKey, "shelf", "填到生产组");
  assertEq(d.mode, "shelf", "已切到这一组(mode 单源;空表单起步不算 changed)");
  assertEq(d.form.name, "纯牛奶", "名称回填");
  assertEq(d.form.prod, "2026-10-01", "生产日期回填");
  await H.shot("TC-010", 1, "ocr-result");
  await step("点生产日期行→关浮层+切组+开日历", async () => {
    const rows = await add.$$(".rv-row");
    assert(rows.length === 6, "浮层行元素 6 个");
    await rows[1].tap(); await sleep(400);             // 第2行=生产日期
    d = await add.data();
    assert(!d.ocrResult, "浮层已关");
    assertEq(d.mode, "shelf", "切到生产组");
    assert(d.calOpen === true, "日历开在该字段");
    await H.tap(".cal-ok"); await sleep(200);
  });
  await step("再次识别仅名称→已有值不覆盖+模式保持", async () => {
    const segs = await add.$$(".seg-item");
    await segs[2].tap(); await sleep(200);             // 手动切直填
    d = await add.data();
    assertEq(d.mode, "direct", "已切直填");
    await H.installOcrMocks({ ocrText: "酸奶", extractObj: { name: "酸奶" } });
    const entries = await add.$$(".voice-entry");
    await entries[entries.length - 1].tap();
    await H.waitFor(async () => !!(await add.data()).ocrResult, 10000, "第二次浮层");
    d = await add.data();
    assertEq(d.mode, "direct", "仅名称识别不得改分组(CR-013)");
    assertEq(d.form.name, "纯牛奶", "已有名称不被覆盖");
    const nameRow2 = (d.ocrResult.rows || []).find(r => r.key === "name");
    assert(nameRow2 && nameRow2.status === "kept", "名称行=理解成但未覆盖");
  });
  await H.restoreMocks();
  await H.clearExtraKeys();
});

/* ---------- TC-011 迟到识别不污染(CR-006) ---------- */
tc("TC-011", "迟到 OCR 结果跨保存不回填不弹", async (H) => {
  await H.seed(H.baseDb());
  await H.replayColdStart();
  await H.go("/pages/add/index");
  const add = await H.cur();
  await H.waitFor(async () => (await add.data()).loading === false, 8000, "添加页");
  await step("发起延迟 3s 的识别", async () => {
    await H.installOcrMocks({ delayMs: 3000, extractObj: { name: "TC011 第一件" } });
    const entries = await add.$$(".voice-entry");
    await entries[entries.length - 1].tap();
    await sleep(300);
    assert((await add.data()).ocrBusy === true, "识别中");
  });
  await step("期间手填第二件并保存(直填)", async () => {
    const chips = await add.$$(".cselect");
    await chips[0].tap(); await sleep(150);
    await H.input(".name-in", "TC011 第二件");
    const segs = await add.$$(".seg-item");
    await segs[2].tap(); await sleep(150);
    await H.tap('.val[data-target="direct"]');
    await H.pickDate(add, H.iso(0));
    await H.tap(".btn-primary.save");
    await H.waitFor(async () => (await H.cur()).path.indexOf("pages/home/index") >= 0, 8000, "保存跳首页");
  });
  await step("等迟到响应到达→不回填不弹", async () => {
    await sleep(3500);
    const home = await H.cur();
    const hd = await home.data();
    assert(!hd.ocrResult, "首页无浮层数据(换页失效)");
    const db = await H.readDb();
    assertEq(db.items.length, 1, "只有第二件");
    assertEq(db.items[0].name, "TC011 第二件", "第一件未污染台账");
  });
  await step("再进添加页→旧回调不写新表单", async () => {
    await H.go("/pages/add/index");
    const add2 = await H.cur();
    await H.waitFor(async () => (await add2.data()).loading === false, 8000, "添加页2");
    await sleep(800);
    const d = await add2.data();
    assertEq(d.form.name, "", "新表单未被旧结果回填");
    assert(!d.ocrResult, "不弹旧浮层");
  });
  await H.restoreMocks();
  await H.clearExtraKeys();
});

/* ---------- TC-012 档位提醒恰好一次+先别提醒/恢复(CR-002 落盘) ---------- */
tc("TC-012", "首达提醒一次+去重位落盘;先别提醒角标归零;恢复重新计入", async (H) => {
  await H.seed(H.baseDb());
  await H.replayColdStart();
  await H.go("/pages/home/index");
  const warm = await H.cur();
  await H.waitFor(async () => (await warm.data()).loading === false, 8000, "首页预热");
  await H.installToastMock(); await H.clearToasts();
  await H.seed(H.baseDb({ items: [H.item({ name: "TC012 临期件", cat: "c_cos", directExpiry: H.iso(0) })] }));
  await H.replayColdStart();
  await H.go("/pages/home/index");
  const home = await H.cur();
  await H.waitFor(async () => (await home.data()).loading === false, 8000, "首页");
  await sleep(700);
  const hd = await home.data();
  assertEq(hd.badge, 1, "角标=1");
  const ts = await H.toasts();
  assert(ts.length >= 1 && ts.length <= 2, "有聚合提醒 toast,实际 " + JSON.stringify(ts));
  await step("再进不重复(去重位已落盘)", async () => {
    await H.clearToasts();
    await H.go("/pages/home/index");
    await sleep(900);
    const ts2 = await H.toasts();
    assertEq(ts2.filter(t => String(t).indexOf("TC012") >= 0 || String(t).indexOf("提醒") >= 0).length, 0, "不再弹,实际 " + JSON.stringify(ts2));
    const db = await H.readDb();
    const it = db.items.find(x => x.name === "TC012 临期件");
    assert(!!it.alerted && it.alerted.indexOf("0") >= 0, "alerted 落盘含0档,实际 " + JSON.stringify(it.alerted));
  });
  await step("提醒中心先别提醒→角标归零;恢复→重新计入", async () => {
    await H.tap(".iconbtn.bell");
    await H.waitFor(async () => (await H.cur()).path.indexOf("pages/alert/index") >= 0, 6000, "提醒中心");
    const al = await H.cur();
    await H.waitFor(async () => (await al.data()).loading === false, 8000, "提醒中心渲染");
    const ad = await al.data();
    assert((ad.expiring || []).length + (ad.expired || []).length >= 1, "待处理列表有该件");
    await H.tap(".ack-btn"); await sleep(700);         // 先别提醒(第一分区第一件)
    const db = await H.readDb();
    assert(!!db.items[0].ackAt, "ackAt 落盘");
    const ad2 = await al.data();
    assertEq((ad2.expiring || []).length + (ad2.expired || []).length, 0, "待处理清空(先别提醒生效)");
    assertEq((ad2.muted || []).length, 1, "转入先别提醒分区");
    // 恢复提醒(muted 分区的按钮)
    const ackBtns = await al.$$(".ack-btn");
    const lastBtn = ackBtns[ackBtns.length - 1];
    await lastBtn.tap(); await sleep(700);
    const db2 = await H.readDb();
    assert(!db2.items[0].ackAt, "恢复后 ackAt 清空");
    const ad3 = await al.data();
    assertEq((ad3.expiring || []).length + (ad3.expired || []).length, 1, "恢复后重新计入待处理");
    assertEq((ad3.muted || []).length, 0, "先别提醒分区已空");
  });
});

/* ---------- TC-013 R-001 轻量:页面往返不累积识别请求 ---------- */
tc("TC-013", "页面往返+重复识别:每次恰一次请求,无未捕获异常", async (H) => {
  await H.seed(H.baseDb());
  await H.replayColdStart();
  await H.clearReqLog();
  await H.installOcrMocks({});
  const exceptionsBefore = APP_LOGS.filter(l => l.indexOf("exception") >= 0).length;
  for (let round = 1; round <= 2; round++){
    await H.go("/pages/add/index");
    const add = await H.cur();
    await H.waitFor(async () => (await add.data()).loading === false, 8000, "添加页 round" + round);
    const entries = await add.$$(".voice-entry");
    await entries[entries.length - 1].tap();
    await H.waitFor(async () => !!(await add.data()).ocrResult, 10000, "round" + round + " 结果浮层");
    await H.tap(".btn-primary.v-btn");                 // 关闭浮层
    await H.go("/pages/home/index");
    await sleep(400);
  }
  const reqs = await H.reqLog();
  const ocrHops = reqs.filter(r => r.hop === "ocr").length;
  const extractHops = reqs.filter(r => r.hop === "extract").length;
  assertEq(ocrHops, 2, "两轮识别恰好两次 OCR 请求,实际 " + ocrHops);
  assertEq(extractHops, 2, "两轮恰好两次抽取请求,实际 " + extractHops);
  const exceptionsAfter = APP_LOGS.filter(l => l.indexOf("exception") >= 0).length;
  assertEq(exceptionsAfter, exceptionsBefore, "页面往返无新增未捕获异常");
  await H.restoreMocks();
  await H.clearExtraKeys();
});

/* ================================================================ 主流程 */
(async function main(){
  fs.mkdirSync(OUT_DIR, { recursive: true });
  console.log("========================================================");
  console.log("E2E round-1(cycle 2026-10-28-defect-fix-e2e)");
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
  console.log("\n==== round-1 结果:" + pass + "/" + RESULTS.length + " 通过 ====");

  try{ await mp.disconnect(); }catch(e){}
  devtoolsCli(["close", "--project", projDir], { timeout: 60000 });
  try{ fs.rmSync(projDir, { recursive: true, force: true }); }catch(e){}
  process.exit(RESULTS.some(r => !r.ok) ? 1 : 0);
})().catch(e => { console.error("FATAL:", e); process.exit(2); });
