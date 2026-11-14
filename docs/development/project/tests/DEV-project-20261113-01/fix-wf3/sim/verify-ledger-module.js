/**
 * 模拟器 · R-1 补一条：记账**模块级**「清空账目」→ 栈内「记一笔」的表单草稿也失效
 * ============================================================================
 * ⚠️ **为什么要单独验**：ledger F-06:28 / B5.6「成功清空只清本模块记录**及账目表单/详情/
 *   识别临时态**」→ 走的是**记账设置子页**的「清空账目」（不是设置中心的全量清空）→
 *   **只清账目、不动别的模块**（保质期台账 / 待办 / 瘦了么都不受影响）。
 * ⚠️ **路径**：记账「记一笔」（带金额草稿）→ 设置中心（记账组）→ 记账设置子页 →
 *   「清空账目」→ 二次确认 → 返回「记一笔」→ 表单必须已失效。
 *
 * 用法：node verify-ledger-module.js
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const { execFileSync } = require("child_process");
const fs = require("fs");

const PROJ = "/Users/LXH/claude/CC Helper/miniprogram";
const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-wf3/sim";
const LOG = EV + "/verify-ledger-module.log";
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
function shot(name){
  const dst = EV + "/" + name + ".jpg";
  const out = execFileSync("wechatide", ["-c", "ZCode", "simulator_screenshot", "--project", PROJ],
    { encoding: "utf8", timeout: 120000, maxBuffer: 16 * 1024 * 1024 });
  const r = JSON.parse(out.slice(out.indexOf("{")));
  fs.copyFileSync(r.result.path, dst);
  log("[shot] " + dst);
}
async function hideKeyboard(){
  try { await mp.callWxMethod("hideKeyboard"); } catch (e) {}
  await sleep(400);
}

let mp = null;
(async () => {
  try {
    mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
    mp.on("exception", (e) => log("[app-exception] " + JSON.stringify(e).slice(0, 500)));
    log("========== R-1 补证 · 记账模块级「清空账目」 ==========");

    // —— ① 记账「记一笔」写一个金额草稿 ——
    await mp.reLaunch("/pages/ledger/add");
    await sleep(2000);
    let page = await mp.currentPage();
    await (await page.$(".value-input")).input("12.50");
    await sleep(600);
    await hideKeyboard();
    let d = await page.data();
    log("[ledger] 清空前 form=" + JSON.stringify(d.form));
    await shot("r1-ledger-module-before");

    // —— ② 设置中心 → 记账组 → 记账设置子页 → 「清空账目」 ——
    await mp.navigateTo("/pages/settings/index?focus=ledger");
    await sleep(2000);
    let st = await mp.currentPage();
    const rows = await st.$$(".row.tap");
    let entry = null;
    for (const r of rows){
      const t = await r.text();
      if (t && t.indexOf("记账设置") >= 0){ entry = r; break; }
    }
    assert(!!entry, "设置中心记账组里能找到「记账设置」入口");
    await entry.tap();
    await sleep(2000);
    st = await mp.currentPage();
    log("[ledger] 子页=" + st.path + " entryCount=" + JSON.stringify(await st.data("entryCount")));
    const btn = await st.$(".lg-clear");
    assert(!!btn, "记账设置页有「清空账目」按钮");
    await mp.mockWxMethod("showModal", { confirm: true, cancel: false });
    await btn.tap();
    await sleep(2500);
    await mp.restoreWxMethod("showModal");
    const count = await st.data("entryCount");
    log("[ledger] 清空账目后 entryCount=" + JSON.stringify(count));
    assert(count === 0, "「清空账目」成功后账目条数归零");
    await shot("r1-ledger-module-cleared");

    // —— ③ 返回「记一笔」→ 表单必须已失效 ——
    await mp.navigateBack();
    await sleep(1500);
    await mp.navigateBack();
    await sleep(1800);
    page = await mp.currentPage();
    log("[ledger] 返回后 page=" + page.path);
    d = await page.data();
    log("[ledger] 清空后 form=" + JSON.stringify(d.form));
    assert(d.form && String(d.form.amount || "") === "", "「清空账目」后记账表单草稿已失效");
    await shot("r1-ledger-module-after");

    // —— ④ 只清账目：别的模块不受影响（保质期那件还在）——
    const other = await mp.evaluate(function(){
      function parse(v){ if (typeof v !== "string") return v; try { return JSON.parse(v); } catch(e){ return null; } }
      var db = parse(wx.getStorageSync("shelf-life-manager-v1")) || {};
      return { items: (db.items || []).length, weights: (db.weights || []).length,
               ledger: (db.ledgerEntries || []).length };
    });
    log("[ledger] 清空账目后其他模块：" + JSON.stringify(other));
    assert(other.items === 1 && other.weights === 3, "「清空账目」没有动保质期台账与体重记录（F-06-AC-07）");
    assert(other.ledger === 0, "账目确实被清空了");

    log("");
    log("### R-1 补证（记账模块级清空）结论：失败 " + failures + " 项");
  } catch (e) {
    log("[verify-ledger-module] 异常: " + (e && e.stack ? e.stack : e));
    failures++;
    process.exitCode = 1;
  } finally {
    if (mp){ try { await mp.disconnect(); } catch (e) {} }
  }
})();
