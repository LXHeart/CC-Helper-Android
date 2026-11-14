/**
 * 模拟器 · R-1 运行态验证（清空 → 返回该页 → 表单/临时态已失效）
 * ============================================================================
 * 逐页验证三处缺口（正确性审查 R-1）：
 *   ① 保质期新增页（`pages/add/index`）：旧表单草稿必须失效；
 *   ② 记账「记一笔」（`pages/ledger/add`）：旧表单草稿必须失效；
 *   ③ 记账采集页（`pages/ledger/capture`）：识别临时态（核对浮层 / 草稿）必须失效。
 *
 * ⚠️ **每一步都是真实运行时**：填表用真实输入框、点按钮用真实元素、
 *   二次确认用 `mockWxMethod("showModal", {confirm:true})`（= 模拟用户点了「确认」这一步）。
 * ⚠️ **通道自愈**：开发者工具的 automator 通道偶发「不再回包」（上一修复轮已登记过
 *   「automator mock 互斥阻塞」）→ 检测到超时就 `simulator_refresh` 重启模拟器再重试一次。
 * ⚠️ **证据**：每页一张「清空前」+ 一张「清空返回后」截图 + 结构化日志。
 *
 * 用法：node verify-r1.js
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const { execFileSync } = require("child_process");
const fs = require("fs");

const PROJ = "/Users/LXH/claude/CC Helper/miniprogram";
const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-wf3/sim";
const LOG = EV + "/verify-r1.log";
fs.writeFileSync(LOG, "");
function log(s) { console.log(s); fs.appendFileSync(LOG, s + "\n"); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let mp = null;

/** 连上 automator（重连前先断开旧的）。 */
async function connect(){
  if (mp){ try { await mp.disconnect(); } catch (e) {} mp = null; }
  mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
  mp.on("exception", (e) => log("[app-exception] " + JSON.stringify(e).slice(0, 600)));
  return mp;
}

/** 模拟器刷新（= 重启 app 运行时 → automator 通道恢复）。 */
function refreshSimulator(){
  log("[recover] simulator_refresh …");
  try{
    execFileSync("wechatide", ["-c", "ZCode", "simulator_refresh", "--project", PROJ],
      { encoding: "utf8", timeout: 120000, maxBuffer: 16 * 1024 * 1024 });
  }catch(e){ log("[recover] simulator_refresh 失败: " + e.message); }
}

/** 截图（**只走 CLI 的 simulator_screenshot**）。
 *  ⚠️ **为什么不用 automator 的 `mp.screenshot`**：实测 automator 的截图会让**后续命令
 *   全部不再回包**（截图本身成功，但紧接着的 navigateTo 超时；刷新模拟器后仍复现）→
 *   官方 CLI 的 `simulator_screenshot` 走的是**开发者工具窗口**的取画面路径，**不影响运行时**。 */
async function shot(name){
  const dst = EV + "/" + name + ".jpg";
  const out = execFileSync("wechatide", ["-c", "ZCode", "simulator_screenshot", "--project", PROJ],
    { encoding: "utf8", timeout: 120000, maxBuffer: 16 * 1024 * 1024 });
  const r = JSON.parse(out.slice(out.indexOf("{")));
  fs.copyFileSync(r.result.path, dst);
  log("[shot] " + dst + "（CLI · " + r.result.imageWidth + "x" + r.result.imageHeight + "）");
}

/** 收软键盘（⚠️ **键盘开着时 automator 截图会超时**）。 */
async function hideKeyboard(){
  try { await mp.callWxMethod("hideKeyboard"); } catch (e) { /* 不支持就忽略 */ }
  await sleep(500);
}

/** 按可见文字找元素（设置中心那一排都是 `<view class="row tap">`）。 */
async function rowByText(page, text){
  const rows = await page.$$(".row.tap");
  for (const r of rows){
    const t = await r.text();
    if (t && t.indexOf(text) >= 0) return r;
  }
  return null;
}

/** 走设置中心真实入口清空全部数据（二次确认固定为「确认」）。 */
async function clearAllData(){
  const st = await mp.currentPage();
  const row = await rowByText(st, "清空全部数据");
  if (!row) throw new Error("设置中心里找不到「清空全部数据」入口");
  await mp.mockWxMethod("showModal", { confirm: true, cancel: false });
  await row.tap();
  await sleep(2500);
  const done = await st.data("clearDone");
  const fails = await st.data("clearFailures");
  log("[clear] clearDone=" + JSON.stringify(done) + " clearFailures=" + JSON.stringify(fails));
  if (!done) throw new Error("清空全部数据没有成功（clearDone 为空）");
  await mp.restoreWxMethod("showModal");
  return { done: done, fails: fails };
}

/** 跑一个阶段；超时（通道卡死）→ 刷新模拟器 + 重连 + 重试一次。 */
async function phase(name, fn){
  for (let attempt = 1; attempt <= 2; attempt++){
    try{
      await connect();
      return await fn();
    }catch(e){
      const msg = String((e && e.message) || e);
      log("[" + name + "] 第 " + attempt + " 次失败: " + msg);
      if (attempt === 2) throw e;
      refreshSimulator();
      await sleep(6000);
    }
  }
}

let failures = 0;
function assert(cond, msg){
  if (cond){ log("  ✅ " + msg); return true; }
  log("  ❌ " + msg);
  failures++;
  return false;
}

(async () => {
  try {
    /* ================= ① 保质期新增页 ================= */
    log("========== ① 保质期新增页（pages/add/index） ==========");
    await phase("expiry", async () => {
      await mp.reLaunch("/pages/add/index");
      await sleep(1800);
      let page = await mp.currentPage();
      log("[expiry] page=" + page.path);
      const chip = await page.$(".cselect");
      if (chip){ await chip.tap(); await sleep(400); }
      await (await page.$(".name-in")).input("牛奶");
      await sleep(400);
      await (await page.$(".num-in")).input("6");
      await sleep(600);
      let d = await page.data();
      log("[expiry] 清空前 form=" + JSON.stringify(d.form));
      await hideKeyboard();
      await shot("r1-expiry-before");
      await mp.navigateTo("/pages/settings/index?focus=common");
      await sleep(1800);
      await clearAllData();
      await mp.navigateBack();
      await sleep(1800);
      page = await mp.currentPage();
      log("[expiry] 返回后 page=" + page.path);
      d = await page.data();
      log("[expiry] 清空后 form=" + JSON.stringify(d.form) + " fromVoice=" + JSON.stringify(d.fromVoice));
      assert(d.form && d.form.name === "", "保质期新增页的表单草稿（名称）已失效");
      assert(d.form && String(d.form.shelfVal || "") === "", "保质期新增页的表单草稿（保质期）已失效");
      assert(d.form && d.form.cat === "", "保质期新增页的表单草稿（分类）已失效");
      await shot("r1-expiry-after");
    });

    /* ================= ② 记账「记一笔」 ================= */
    log("========== ② 记账记一笔（pages/ledger/add） ==========");
    await phase("ledger", async () => {
      await mp.reLaunch("/pages/ledger/add");
      await sleep(1800);
      let page = await mp.currentPage();
      log("[ledger] page=" + page.path);
      await (await page.$(".value-input")).input("12.50");
      await sleep(600);
      let d = await page.data();
      log("[ledger] 清空前 form=" + JSON.stringify(d.form));
      await hideKeyboard();
      await shot("r1-ledger-before");
      await mp.navigateTo("/pages/settings/index?focus=common");
      await sleep(1800);
      await clearAllData();
      await mp.navigateBack();
      await sleep(1800);
      page = await mp.currentPage();
      log("[ledger] 返回后 page=" + page.path);
      d = await page.data();
      log("[ledger] 清空后 form=" + JSON.stringify(d.form));
      assert(d.form && String(d.form.amount || "") === "", "记账「记一笔」的表单草稿（金额）已失效");
      await shot("r1-ledger-after");
    });

    /* ================= ③ 记账采集页 ================= */
    log("========== ③ 记账采集页（pages/ledger/capture） ==========");
    await phase("capture", async () => {
      await mp.reLaunch("/pages/ledger/add");
      await sleep(1500);
      await mp.navigateTo("/pages/ledger/capture?mode=voice&from=add");
      await sleep(1800);
      let page = await mp.currentPage();
      log("[capture] page=" + page.path);
      // ⚠️ **识别临时态在真实运行时里造出来**（本机**没有识别密钥** → 语音通道不启动 →
      //   用户根本走不到「核对浮层」这一步；这里用 automator 的 `page.setData` 在**真实页面
      //   实例**上置出该状态，**不改生产代码**）→ 后面验证「清空后它必须失效」。
      await page.setData({ stage: "review", review: { amount: "12.50", categoryId: "c_food" } });
      await sleep(500);
      let d = await page.data();
      log("[capture] 清空前 stage=" + d.stage + " review=" + JSON.stringify(d.review));
      await shot("r1-capture-before");
      await mp.navigateTo("/pages/settings/index?focus=common");
      await sleep(1800);
      await clearAllData();
      await mp.navigateBack();
      await sleep(1800);
      page = await mp.currentPage();
      log("[capture] 返回后 page=" + page.path);
      d = await page.data();
      log("[capture] 清空后 stage=" + d.stage + " review=" + JSON.stringify(d.review));
      assert(d.review === null, "记账采集页的核对浮层已失效");
      assert(d.stage === "example", "记账采集页已回到示例态");
      await shot("r1-capture-after");
    });

    log("");
    log("### R-1 运行态验证结论：失败 " + failures + " 项 / 共 3 页");
  } catch (e) {
    log("[verify-r1] 异常: " + (e && e.stack ? e.stack : e));
    failures++;
    process.exitCode = 1;
  } finally {
    if (mp){ try { await mp.disconnect(); } catch (e) {} }
  }
})();
