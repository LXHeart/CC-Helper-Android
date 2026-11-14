/**
 * 清理脚本：删除保质期首页里名为 QA2* 的测试件（走真实 UI：分类切「全部」→ 列表 → 详情 → 删除）
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const fs = require("fs");

const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-qa2";
const LOG = EV + "/cleanup.log";
function log(s) { console.log(s); fs.appendFileSync(LOG, s + "\n"); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  const mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
  try {
    let page = await mp.currentPage();
    if (page.path !== "pages/home/index") {
      await mp.reLaunch("/pages/home/index");
      await sleep(1500);
      page = await mp.currentPage();
    }
    // 分类切「全部」
    const chips = await page.$$(".chip");
    for (const c of chips) {
      const id = await c.attribute("data-id");
      if (id === "all") { await c.tap(); await sleep(800); break; }
    }
    log("[cleanup] filter=" + JSON.stringify(await page.data("filterText")));
    // 删除名字里带 QA2 的件
    for (let round = 0; round < 6; round++) {
      const items = await page.$$(".item");
      let hit = null;
      for (const it of items) {
        const nm = await it.text();
        if (nm && nm.indexOf("QA2") >= 0) { hit = it; break; }
      }
      if (!hit) { log("[cleanup] 无 QA2 测试件（round=" + round + "）"); break; }
      await hit.tap();
      await sleep(1200);
      const detail = await mp.currentPage();
      const del = await detail.$(".btn-danger.op");
      if (!del) { log("[cleanup] 详情页没有删除按钮 → " + detail.path); break; }
      await mp.mockWxMethod("showModal", { confirm: true, cancel: false });
      await del.tap();
      await sleep(1600);
      await mp.restoreWxMethod("showModal");
      log("[cleanup] 已删除 1 件");
      page = await mp.currentPage();
      if (page.path !== "pages/home/index") { await mp.reLaunch("/pages/home/index"); await sleep(1200); page = await mp.currentPage(); }
    }
    log("[cleanup] 当前件数=" + JSON.stringify(await page.data("total")));
  } catch (e) {
    log("[cleanup] 异常: " + (e && e.stack ? e.stack : e));
  } finally {
    try { await mp.disconnect(); } catch (e) {}
  }
})();
