/**
 * 模拟器 · WF3 修复轮运行态验证（**走 wechatide CLI 的官方自动化通道**）
 * ============================================================================
 * ⚠️ **为什么改走 CLI**：`miniprogram-automator` 的 ws 通道（端口 9420）在
 *   「mock showModal → 清空全部数据」之后**不再回包**（上一修复轮已登记过同一个现象：
 *   「automator mock 互斥阻塞」）→ 改用 `wechatide -c ZCode automation_*` 官方通道。
 *
 * ⚠️ **每一步都是真实运行时**：导航走真实路由、输入走真实输入框、点击走真实元素、
 *   二次确认用 `automation_wx_api --action mock showModal`（= 模拟用户点了「确认」）。
 *
 * 用法：node verify-cli.js <r1|r2>
 */
"use strict";

const { execFileSync } = require("child_process");
const fs = require("fs");
const path = require("path");

const PROJ = "/Users/LXH/claude/CC Helper/miniprogram";
const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-wf3/sim";
const MODE = process.argv[2] || "r1";
const LOG = EV + "/verify-" + MODE + "-cli.log";
fs.writeFileSync(LOG, "");
function log(s) { console.log(s); fs.appendFileSync(LOG, s + "\n"); }

/** 调一次 wechatide CLI → 返回解析后的 result（失败时抛错并记日志）。 */
function cli(tool, args){
  const full = ["-c", "ZCode", tool, "--project", PROJ].concat(args);
  let out = "";
  try{
    out = execFileSync("wechatide", full, { encoding: "utf8", timeout: 120000, maxBuffer: 32 * 1024 * 1024 });
  }catch(e){
    const so = (e && e.stdout) ? e.stdout : "";
    log("[cli] " + tool + " 执行失败: " + String(e && e.message) + "\n" + so);
    throw new Error("CLI " + tool + " 失败");
  }
  const i = out.indexOf("{");
  if (i < 0) throw new Error("CLI " + tool + " 没有返回 JSON: " + out.slice(0, 300));
  let env;
  try { env = JSON.parse(out.slice(i)); }catch(e){ throw new Error("CLI " + tool + " 返回不是 JSON: " + out.slice(i, i + 300)); }
  if (!env || env.ok !== true) throw new Error("CLI " + tool + " 返回失败: " + JSON.stringify(env).slice(0, 400));
  return env.result;
}

/** 导航。 */
function nav(action, url, wait){
  const args = ["--action", action];
  if (url) args.push("--url", url);
  if (wait) args.push("--wait", String(wait));
  return cli("automation_navigate", args);
}

/** 页面 data 读取。 */
function getData(path_){
  const args = ["--action", "getData"];
  if (path_) args.push("--data-path", path_);
  return cli("automation_page_action", args);
}

/** 页面 setData。 */
function setData(patch){
  return cli("automation_page_action", ["--action", "setData", "--patch", JSON.stringify(patch)]);
}

/** 元素动作。 */
function el(action, selector, extra){
  const args = ["--action", action, "--selector", selector];
  for (const k in (extra || {})) args.push(k, String(extra[k]));
  return cli("automation_element_action", args);
}

/** wx API mock / restore。 */
function wxMock(method, result){
  return cli("automation_wx_api", ["--action", "mock", "--method", method, "--result", JSON.stringify(result)]);
}
function wxMockFn(method, fnSrc){
  return cli("automation_wx_api", ["--action", "mock", "--method", method, "--function-declaration", fnSrc]);
}
function wxRestore(method){
  return cli("automation_wx_api", ["--action", "restore", "--method", method]);
}

/** 运行时求值。 */
function evaluate(fnSrc){
  const r = cli("automation_evaluate", ["--fn-source", fnSrc]);
  return (r && typeof r === "object" && "result" in r) ? r.result : r;
}

/** 模拟器截图 → 存到证据目录。 */
function shot(name){
  const r = cli("simulator_screenshot", []);
  const src = r && r.path;
  if (!src) throw new Error("截图没有返回 path");
  const dst = EV + "/" + name + ".jpg";
  fs.copyFileSync(src, dst);
  log("[shot] " + dst + "（" + (r.imageWidth + "x" + r.imageHeight) + "）");
  return dst;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let failures = 0;

function assert(cond, msg){
  if (cond) { log("  ✅ " + msg); return true; }
  log("  ❌ " + msg);
  failures++;
  return false;
}

(async () => {
  try {
    if (MODE === "r1"){
      /* ================= ① 保质期新增页 ================= */
      log("========== ① 保质期新增页（pages/add/index） ==========");
      await nav("reLaunch", "/pages/add/index", 1);
      await sleep(1200);
      await el("tap", ".cselect", { "--wait": 0.5 });
      await el("input", ".name-in", { "--value": "牛奶", "--wait": 0.5 });
      await el("input", ".num-in", { "--value": "6", "--wait": 0.5 });
      const before1 = getData("form");
      log("[expiry] 清空前 form=" + JSON.stringify(before1));
      await shot("r1-expiry-before");
      // —— 去设置中心 → 清空全部数据（模拟点「确认」）——
      await nav("navigateTo", "/pages/settings/index?focus=common", 1);
      await sleep(1200);
      await wxMock("showModal", { confirm: true, cancel: false });
      await el("tap", ".row.tap.danger", { "--wait": 1.5 });
      await sleep(2000);
      await wxRestore("showModal");
      const done1 = getData("clearDone");
      log("[expiry] 设置中心 clearDone=" + JSON.stringify(done1));
      // —— 返回该页 ——
      await nav("navigateBack", null, 1);
      await sleep(1500);
      const after1 = getData("form");
      log("[expiry] 清空后 form=" + JSON.stringify(after1));
      assert(after1 && after1.name === "", "保质期新增页的表单草稿（名称）已失效");
      assert(after1 && String(after1.shelfVal || "") === "", "保质期新增页的表单草稿（保质期）已失效");
      assert(after1 && after1.cat === "", "保质期新增页的表单草稿（分类）已失效");
      await shot("r1-expiry-after");

      /* ================= ② 记账「记一笔」 ================= */
      log("========== ② 记账记一笔（pages/ledger/add） ==========");
      await nav("reLaunch", "/pages/ledger/add", 1);
      await sleep(1200);
      await el("input", ".value-input", { "--value": "12.50", "--wait": 0.5 });
      const before2 = getData("form");
      log("[ledger] 清空前 form=" + JSON.stringify(before2));
      await shot("r1-ledger-before");
      await nav("navigateTo", "/pages/settings/index?focus=common", 1);
      await sleep(1200);
      await wxMock("showModal", { confirm: true, cancel: false });
      await el("tap", ".row.tap.danger", { "--wait": 1.5 });
      await sleep(2000);
      await wxRestore("showModal");
      await nav("navigateBack", null, 1);
      await sleep(1500);
      const after2 = getData("form");
      log("[ledger] 清空后 form=" + JSON.stringify(after2));
      assert(after2 && String(after2.amount || "") === "", "记账「记一笔」的表单草稿（金额）已失效");
      await shot("r1-ledger-after");

      /* ================= ③ 记账采集页 ================= */
      log("========== ③ 记账采集页（pages/ledger/capture） ==========");
      await nav("reLaunch", "/pages/ledger/add", 1);
      await sleep(1000);
      await nav("navigateTo", "/pages/ledger/capture?mode=voice&from=add", 1);
      await sleep(1200);
      // ⚠️ 本机**没有识别密钥** → 用户走不到「核对浮层」这一步 →
      //   这里在**真实页面实例**上置出该状态（不改生产代码）→ 再验证清空后它必须失效。
      await setData({ stage: "review", review: { amount: "12.50", categoryId: "c_food" } });
      await sleep(500);
      const before3 = await getData("");
      log("[capture] 清空前 stage=" + before3.stage + " review=" + JSON.stringify(before3.review));
      await shot("r1-capture-before");
      await nav("navigateTo", "/pages/settings/index?focus=common", 1);
      await sleep(1200);
      await wxMock("showModal", { confirm: true, cancel: false });
      await el("tap", ".row.tap.danger", { "--wait": 1.5 });
      await sleep(2000);
      await wxRestore("showModal");
      await nav("navigateBack", null, 1);
      await sleep(1500);
      const after3 = await getData("");
      log("[capture] 清空后 stage=" + after3.stage + " review=" + JSON.stringify(after3.review));
      assert(after3.review === null, "记账采集页的核对浮层已失效");
      assert(after3.stage === "example", "记账采集页已回到示例态");
      await shot("r1-capture-after");
      log("");
      log("### R-1 运行态验证（CLI 通道）结论：失败 " + failures + " 项");
    } else {
      /* ================= R-2 · 0 条待办 ================= */
      log("========== R-2 · 设置中心「清空待办」0 条 ==========");
      await nav("reLaunch", "/pages/settings/index?focus=todo", 1);
      await sleep(1500);
      const empty = getData("todoEmpty");
      const total = getData("todoTotal");
      log("[r2] todoTotal=" + JSON.stringify(total) + " todoEmpty=" + JSON.stringify(empty));
      assert(empty === true, "本机 0 条时「清空待办」入口被置灰（todoEmpty=true）");
      const cls = el("attribute", ".row.tap.danger", { "--name": "class" });
      log("[r2] 清空待办那一行的 class=" + JSON.stringify(cls));
      assert(String(JSON.stringify(cls)).indexOf("off") >= 0, "清空待办那一行带上了置灰类（off）");
      const hint = el("text", ".hint");
      log("[r2] 说明文案=" + JSON.stringify(hint));
      await shot("r2-todo-empty-before");
      // —— 点它：⚠️ **用「记录调用」的 mock** → 一旦真的弹了确认框，就说明没被拦住 ——
      await wxMockFn("showModal", "function(){ try{ getApp().globalData.__modalCalled = true; }catch(e){} return { confirm:false, cancel:true }; }");
      await el("tap", ".row.tap.danger", { "--wait": 1 });
      await sleep(1200);
      await shot("r2-todo-empty-after");
      const called = evaluate("function(){ try{ return !!getApp().globalData.__modalCalled; }catch(e){ return 'ERR:'+e.message; } }");
      log("[r2] showModal 是否被调用=" + JSON.stringify(called));
      await wxRestore("showModal");
      assert(called !== true, "0 条时**没有**弹确认框（没点成一个必然无意义的动作）");
      const cleared = evaluate("function(){ try{ var t = wx.getStorageSync('shelf-life-manager-v1_todo'); return t ? (t.tasks||[]).length : 0; }catch(e){ return 'ERR:'+e.message; } }");
      log("[r2] 本机待办条数（存储真值）=" + JSON.stringify(cleared));
      assert(cleared === 0, "本机待办仍是 0 条（没有误删任何东西）");
      log("");
      log("### R-2 运行态验证（CLI 通道）结论：失败 " + failures + " 项");
    }
  } catch (e) {
    log("[verify-cli] 异常: " + (e && e.stack ? e.stack : e));
    failures++;
    process.exitCode = 1;
  }
})();
