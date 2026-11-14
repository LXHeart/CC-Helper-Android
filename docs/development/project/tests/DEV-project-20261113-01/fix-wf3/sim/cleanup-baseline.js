/**
 * 模拟器 · 用真实 UI 清理「多出来的」数据，恢复等效基线
 * ============================================================================
 * ⚠️ **为什么需要**：验证过程里反复造数（保质期 / 瘦了么 / 记账）→ 同一件东西存了多份
 *   → 按简报口径收敛回 **expiry 1 / weight 3 + 身高 / ledger 1 / todo 0**。
 * ⚠️ **删除全部走真实 UI**：详情页的「删除」按钮 + 真实二次确认（mock 的 showModal
 *   = 用户点了「确认」）→ **不直接改存储**。
 * ⚠️ **登记**：脚本末尾打印删除前后的真实条数（读存储真值 · JSON 文本要 parse）。
 *
 * 用法：node cleanup-baseline.js
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const { execFileSync } = require("child_process");
const fs = require("fs");

const PROJ = "/Users/LXH/claude/CC Helper/miniprogram";
const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-wf3/sim";
const LOG = EV + "/cleanup-baseline.log";
fs.writeFileSync(LOG, "");
function log(s) { console.log(s); fs.appendFileSync(LOG, s + "\n"); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let mp = null;
async function connect(){
  if (mp){ try { await mp.disconnect(); } catch (e) {} }
  mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
  mp.on("exception", (e) => log("[app-exception] " + JSON.stringify(e).slice(0, 500)));
  return mp;
}

/** 读存储真值（⚠️ **存的是 JSON 文本** → 必须 parse）。 */
async function readState(){
  return await mp.evaluate(function(){
    function parse(v){ if (typeof v !== "string") return v; try { return JSON.parse(v); } catch(e){ return null; } }
    var db = parse(wx.getStorageSync("shelf-life-manager-v1")) || {};
    var t = parse(wx.getStorageSync("shelf-life-manager-v1_todo"));
    return {
      items: (db.items || []).map(function(i){ return { id: i.id, name: i.name }; }),
      weights: (db.weights || []).map(function(w){ return { id: w.id, grams: w.grams }; }),
      weightSettings: db.weightSettings || null,
      ledgerEntries: (db.ledgerEntries || []).map(function(e){ return { id: e.id, amountFen: e.amountFen }; }),
      todo: t ? (t.tasks || []).length : 0
    };
  });
}

/** 详情页点删除（二次确认固定为「确认」）。 */
async function deleteVia(url, selector, label){
  await mp.navigateTo(url);
  await sleep(1800);
  const page = await mp.currentPage();
  const el = await page.$(selector);
  if (!el){ log("[cleanup] " + label + "：找不到删除按钮 " + selector); await mp.navigateBack(); return false; }
  await mp.mockWxMethod("showModal", { confirm: true, cancel: false });
  await el.tap();
  await sleep(2200);
  await mp.restoreWxMethod("showModal");
  const st = await readState();
  log("[cleanup] " + label + " 删除后 → items=" + st.items.length + " weights=" + st.weights.length + " ledger=" + st.ledgerEntries.length);
  return true;
}

(async () => {
  try {
    await connect();
    const before = await readState();
    log("删除前：" + JSON.stringify(before));

    // —— ① 保质期：保留 1 条，多余的删掉 ——
    const keepItem = before.items[0];
    for (let i = 1; i < before.items.length; i++){
      await deleteVia("/pages/detail/index?id=" + before.items[i].id, ".btn-danger.op", "保质期 " + before.items[i].name);
    }

    // —— ② 瘦了么：保留 3 条，多余的删掉 ——
    const keepW = before.weights.slice(0, 3);
    for (let i = 3; i < before.weights.length; i++){
      await deleteVia("/pages/weight/detail?id=" + before.weights[i].id, ".btn-danger.danger-btn", "体重 " + before.weights[i].grams);
    }

    // —— ③ 记账：保留 1 条，多余的删掉 ——
    for (let i = 1; i < before.ledgerEntries.length; i++){
      await deleteVia("/pages/ledger/detail?id=" + before.ledgerEntries[i].id, ".lg-act-del", "账目 " + before.ledgerEntries[i].amountFen);
    }

    // —— ④ 回今日总览 + 登记 ——
    await mp.reLaunch("/pages/overview/index");
    await sleep(1500);
    const after = await readState();
    log("");
    log("### 删除后（存储真值）：" + JSON.stringify(after));
    log("### 目标基线：expiry 1 / weight 3 + 身高 " + (after.weightSettings && after.weightSettings.heightCm) + " / ledger 1 / todo 0");
    log("### 保留的保质期物品：" + JSON.stringify(after.items) + "（原 " + (keepItem ? keepItem.name : "-") + "）");
  } catch (e) {
    log("[cleanup] 异常: " + (e && e.stack ? e.stack : e));
    process.exitCode = 1;
  } finally {
    if (mp){ try { await mp.disconnect(); } catch (e) {} }
  }
})();
