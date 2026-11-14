/**
 * 模拟器 · 恢复「等效基线」数据（**全部走真实 UI 手点**）
 * ============================================================================
 * 基线（主理人简报口径）：**expiry 1 件 / weight 3 条 + 身高 / ledger 1 条 / todo 0 条**。
 * ⚠️ **造数用真实 UI**：分类点选、名称输入、日历选生产日期、保质期输入、保存按钮
 *   —— 全部是对**真实渲染出来的元素**操作（不改生产代码、不直接写存储）。
 * ⚠️ **结束登记**：脚本末尾打印各模块的真实条数（读存储真值）。
 *
 * 用法：node make-baseline.js
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const { execFileSync } = require("child_process");
const fs = require("fs");

const PROJ = "/Users/LXH/claude/CC Helper/miniprogram";
const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-wf3/sim";
const LOG = EV + "/make-baseline.log";
fs.writeFileSync(LOG, "");
function log(s) { console.log(s); fs.appendFileSync(LOG, s + "\n"); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let mp = null;
async function connect(){
  if (mp){ try { await mp.disconnect(); } catch (e) {} }
  mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
  mp.on("exception", (e) => log("[app-exception] " + JSON.stringify(e).slice(0, 600)));
  return mp;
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

/** 点一个元素（**先滚到屏内** —— 长页面的底部按钮在屏外时，直接 tap 会点空）。 */
async function tapVisible(page, selector){
  try { await mp.pageScrollTo({ scrollTop: 100000, duration: 0 }); } catch (e) { /* 忽略 */ }
  await sleep(600);
  const el = await page.$(selector);
  if (!el) throw new Error("找不到元素：" + selector);
  await el.tap();
  await sleep(400);
}

/** 在日历里点「今天」那一格（**不是 .out 的邻月格、不是 disabled 的**）。 */
async function pickToday(page){
  const today = await mp.evaluate(function(){ return new Date().getDate(); });
  const cells = await page.$$(".cd-cell");
  for (const c of cells){
    const t = (await c.text() || "").trim();
    if (t !== String(today)) continue;
    const cls = String(await c.attribute("class") || "");
    if (cls.indexOf("out") >= 0) continue;
    if (cls.indexOf("disabled") >= 0) continue;
    await c.tap();
    return true;
  }
  return false;
}

(async () => {
  try {
    await connect();
    const only = process.argv[2] || "all";
    const want = (k) => only === "all" || only === k;
    let page = null;
    let d = null;

    /* ---------- ① 保质期 1 件 ---------- */
    if (want("expiry")){
    log("---------- ① 保质期 1 件（真实 UI） ----------");
    await mp.reLaunch("/pages/add/index");
    await sleep(2000);
    page = await mp.currentPage();
    await (await page.$(".cselect")).tap();          // 分类（第一个默认分类）
    await sleep(400);
    await (await page.$(".name-in")).input("牛奶");   // 名称
    await sleep(400);
    await hideKeyboard();
    await (await page.$(".val.date")).tap();          // 生产日期 → 自绘日历
    await sleep(800);
    const picked = await pickToday(page);
    log("[expiry] 日历里点中今天=" + picked);
    await sleep(600);
    await (await page.$(".num-in")).input("6");       // 保质期 6 个月
    await sleep(400);
    await hideKeyboard();
    await tapVisible(page, ".save");                  // 保存（先滚到屏内）
    await sleep(2000);
    let d = await page.data();
    log("[expiry] 保存后 form.cat=" + d.form.cat + " name=" + d.form.name + " prod=" + d.form.prod + " shelf=" + d.form.shelfVal);
    await shot("baseline-expiry");
    }

    /* ---------- ② 瘦了么 3 条 ---------- */
    if (want("weight")){
    log("---------- ② 瘦了么 3 条（真实 UI） ----------");
    const weights = ["67.5", "67.8", "68.0"];
    for (const w of weights){
      await mp.reLaunch("/pages/weight/add");
      await sleep(1800);
      page = await mp.currentPage();
      await (await page.$(".value-input")).input(w);
      await sleep(400);
      await hideKeyboard();
      await tapVisible(page, ".save-btn");
      await sleep(1800);
      log("[weight] 已保存一条：" + w + " kg");
    }
    }

    /* ---------- ③ 身高 ---------- */
    if (want("height")){
    log("---------- ③ 身高（真实 UI） ----------");
    await mp.reLaunch("/pages/weight/settings");
    await sleep(1800);
    page = await mp.currentPage();
    await (await page.$(".num-input")).input("170");
    await sleep(400);
    await hideKeyboard();
    await tapVisible(page, ".sec-btn");
    await sleep(1500);
    const hs = await page.data();
    log("[weight] 身高输入值=" + JSON.stringify(hs.heightText));
    await shot("baseline-weight-settings");
    }

    /* ---------- ④ 记账 1 条 ---------- */
    if (want("ledger")){
    log("---------- ④ 记账 1 条（真实 UI） ----------");
    await mp.reLaunch("/pages/ledger/add");
    await sleep(1800);
    page = await mp.currentPage();
    await (await page.$(".value-input")).input("25");
    await sleep(400);
    await hideKeyboard();
    await (await page.$(".cat-pick")).tap();          // 打开分类选择浮层
    await sleep(800);
    const opts = await page.$$(".cat-opt");
    log("[ledger] 分类可选数=" + opts.length);
    if (opts.length){ await opts[0].tap(); await sleep(600); }
    d = await page.data();
    log("[ledger] 选中分类=" + d.form.categoryName + " amount=" + d.form.amount);
    await tapVisible(page, ".save-btn");
    await sleep(2000);
    await shot("baseline-ledger");
    }

    /* ---------- ⑤ 收尾：回今日总览 + 登记真实条数 ---------- */
    await mp.reLaunch("/pages/overview/index");
    await sleep(1500);
    const state = await mp.evaluate(function(){
      function parse(v){ if (typeof v !== "string") return v; try { return JSON.parse(v); } catch(e){ return null; } }
      var db = parse(wx.getStorageSync("shelf-life-manager-v1")) || {};
      var t = parse(wx.getStorageSync("shelf-life-manager-v1_todo"));
      return {
        items: (db.items || []).length,
        itemNames: (db.items || []).map(function(i){ return i.name; }),
        weights: (db.weights || []).length,
        weightSettings: db.weightSettings || null,
        ledgerEntries: (db.ledgerEntries || []).length,
        todo: t ? (t.tasks || []).length : 0
      };
    });
    log("");
    log("### 恢复后的等效基线（存储真值）：" + JSON.stringify(state));
    log("### 目标：expiry 1 / weight 3 + 身高 / ledger 1 / todo 0");
  } catch (e) {
    log("[make-baseline] 异常: " + (e && e.stack ? e.stack : e));
    process.exitCode = 1;
  } finally {
    if (mp){ try { await mp.disconnect(); } catch (e) {} }
  }
})();
