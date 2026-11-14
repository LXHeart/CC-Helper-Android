/**
 * BUG-QA2-4（体重趋势 MA7 虚线 + 图例）与 F17（总览抽屉标题字体）证据脚本
 * 用法：node bug4-weight-f17.js <pre|post>
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const fs = require("fs");

const TAG = process.argv[2] || "pre";
const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-qa2";
const LOG = EV + "/bug4-weight-f17-" + TAG + ".log";
fs.writeFileSync(LOG, "");
function log(s) { console.log(s); fs.appendFileSync(LOG, s + "\n"); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  const mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
  try {
    // —— A. 体重趋势页（MA7 虚线 + 图例）——
    await mp.reLaunch("/pages/overview/index");
    await sleep(1500);
    let ov = await mp.currentPage();
    // 打开模块抽屉 → 选「瘦了么」
    const modBtn = await ov.$(".modbtn");
    if (modBtn) { await modBtn.tap(); await sleep(900); }
    ov = await mp.currentPage();
    // F17 证据：抽屉标题（截图）
    await mp.screenshot({ path: EV + "/f17-drawer-" + TAG + ".png" });
    const drawerTitle = await ov.$(".drawer-title");
    log("[F17] drawer-title element=" + !!drawerTitle + " text=" + JSON.stringify(drawerTitle ? await drawerTitle.text() : ""));
    // 点「瘦了么」模块行
    const rows = await ov.$$(".drawer-row");
    let wt = null;
    for (const r of rows) { const t = await r.text(); if (t && t.indexOf("瘦了么") >= 0) { wt = r; break; } }
    if (!wt) { log("[BUG4] 抽屉里找不到「瘦了么」模块行"); }
    else {
      await wt.tap();
      await sleep(1600);
      let wpage = await mp.currentPage();
      log("[BUG4] weight page=" + wpage.path);
      // 「查看趋势」入口
      const btn = await wpage.$(".card-more");
      if (!btn) { log("[BUG4] 找不到「趋势」入口"); }
      else {
        await btn.tap();
        await sleep(2000);
        const stats = await mp.currentPage();
        const d = await stats.data();
        log("[BUG4] stats page=" + stats.path + " ma7=" + JSON.stringify(d.ma7) + " points=" + (d.points ? d.points.length : 0) + " rangeKey=" + d.rangeKey);
        log("[BUG4] 图例数据 legend=" + JSON.stringify(d.legend || null));
        await mp.screenshot({ path: EV + "/bug4-weight-stats-" + TAG + ".png" });
      }
    }
  } catch (e) {
    log("[ERR] " + (e && e.stack ? e.stack : e));
    process.exitCode = 1;
  } finally {
    try { await mp.disconnect(); } catch (e) {}
  }
})();
