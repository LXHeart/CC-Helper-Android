/**
 * 模拟器 · R-2 运行态验证（设置中心「清空待办」· 本机 0 条）
 * ============================================================================
 * 验证三件事（正确性审查 R-2）：
 *   ① 本机确实 0 条时，「清空待办」入口**置灰**（不再是一个能点的动作）；
 *   ② 点它**不弹二次确认框**（那个动作必然无意义）—— 用「记录调用」的 mock 判定；
 *   ③ 界面给一句**如实说明**（不是谎报「已清空待办」，也不是谎报「清空失败」）。
 *
 * ⚠️ **真实手点**：用 automator 对**真实渲染出来的元素**发 tap（不是调方法）。
 * ⚠️ **截图只走官方 CLI**（automator 的截图会让后续命令不再回包 · 见 verify-r1.js 的注释）。
 *
 * 用法：node verify-r2.js
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const { execFileSync } = require("child_process");
const fs = require("fs");

const PROJ = "/Users/LXH/claude/CC Helper/miniprogram";
const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-wf3/sim";
const LOG = EV + "/verify-r2.log";
fs.writeFileSync(LOG, "");
function log(s) { console.log(s); fs.appendFileSync(LOG, s + "\n"); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let failures = 0;
function assert(cond, msg){
  if (cond){ log("  ✅ " + msg); return true; }
  log("  ❌ " + msg);
  failures++;
  return false;
}

/** 截图（官方 CLI）。 */
function shot(name){
  const dst = EV + "/" + name + ".jpg";
  const out = execFileSync("wechatide", ["-c", "ZCode", "simulator_screenshot", "--project", PROJ],
    { encoding: "utf8", timeout: 120000, maxBuffer: 16 * 1024 * 1024 });
  const r = JSON.parse(out.slice(out.indexOf("{")));
  fs.copyFileSync(r.result.path, dst);
  log("[shot] " + dst + "（CLI · " + r.result.imageWidth + "x" + r.result.imageHeight + "）");
}

(async () => {
  let mp = null;
  try {
    mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
    mp.on("exception", (e) => log("[app-exception] " + JSON.stringify(e).slice(0, 600)));

    log("========== R-2 · 设置中心「清空待办」· 本机 0 条 ==========");
    await mp.reLaunch("/pages/settings/index?focus=todo");
    await sleep(2000);
    const st = await mp.currentPage();
    log("[r2] page=" + st.path);

    // —— ① 入口状态 ——
    const total = await st.data("todoTotal");
    const empty = await st.data("todoEmpty");
    log("[r2] todoTotal=" + JSON.stringify(total) + " todoEmpty=" + JSON.stringify(empty));
    assert(total === 0, "前置条件：本机 0 条待办");
    assert(empty === true, "本机 0 条时「清空待办」入口被置灰（todoEmpty=true）");

    const row = await st.$(".row.tap.danger");
    if (!row) throw new Error("设置中心待办组里找不到「清空待办」那一行");
    const cls = await row.attribute("class");
    log("[r2] 清空待办那一行的 class=" + JSON.stringify(cls));
    assert(String(cls).indexOf("off") >= 0, "清空待办那一行带上了置灰类（off）");
    const hints = await st.$$(".hint");
    let hintText = "";
    for (const h of hints){
      const t = await h.text();
      if (t && (t.indexOf("清空") >= 0 || t.indexOf("没有待办") >= 0)){ hintText = t; break; }
    }
    log("[r2] 清空入口下方的说明文案=" + JSON.stringify(hintText));
    assert(String(hintText).indexOf("没有待办") >= 0, "给了如实的说明（而不是原来的清空范围说明）");
    await shot("r2-todo-empty-before");

    // —— ② 点它：用「记录调用」的 mock → 一旦真的弹了确认框，就说明没被拦住 ——
    await mp.mockWxMethod("showModal", function(){
      try{ getApp().globalData.__wf3ModalCalled = true; }catch(e){}
      return { confirm: false, cancel: true };
    });
    await row.tap();
    await sleep(600);
    await shot("r2-todo-empty-after");
    const called = await mp.evaluate(function(){
      try{ return !!getApp().globalData.__wf3ModalCalled; }catch(e){ return "ERR:" + e.message; }
    });
    log("[r2] showModal 是否被调用=" + JSON.stringify(called));
    await mp.restoreWxMethod("showModal");
    assert(called !== true, "0 条时**没有**弹二次确认框（没让用户点一个必然无意义的动作）");

    // —— ③ 没有误删任何东西 ——
    const left = await mp.evaluate(function(){
      try{
        var t = wx.getStorageSync("shelf-life-manager-v1_todo");
        return t ? (t.tasks || []).length : 0;
      }catch(e){ return "ERR:" + e.message; }
    });
    log("[r2] 本机待办条数（存储真值）=" + JSON.stringify(left));
    assert(left === 0, "本机待办仍是 0 条（没有误删任何东西）");

    log("");
    log("### R-2 运行态验证结论：失败 " + failures + " 项");
  } catch (e) {
    log("[verify-r2] 异常: " + (e && e.stack ? e.stack : e));
    failures++;
    process.exitCode = 1;
  } finally {
    if (mp){ try { await mp.disconnect(); } catch (e) {} }
  }
})();
