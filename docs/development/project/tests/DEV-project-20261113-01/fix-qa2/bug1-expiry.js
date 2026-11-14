/**
 * BUG-QA2-1 复现/回归脚本（保质期 · 连续录入 → 完成 → 首页「刚保存未显示」提示条）
 * 用法：node bug1-expiry.js <pre|post>
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const fs = require("fs");

const TAG = process.argv[2] || "pre";
const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-qa2";
const LOG = EV + "/bug1-expiry-" + TAG + ".log";
fs.writeFileSync(LOG, "");
function log(s) { console.log(s); fs.appendFileSync(LOG, s + "\n"); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  const mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
  try {
    await mp.reLaunch("/pages/home/index");
    await sleep(1500);
    let page = await mp.currentPage();
    log("[BUG1] page=" + page.path);

    // —— 1. 分类筛选切到「药品」（新件是食品 → 不匹配当前筛选）——
    const chips = await page.$$(".chip");
    let target = null;
    for (const c of chips) {
      const id = await c.attribute("data-id");
      if (id === "c_med") { target = c; break; }
    }
    if (!target) log("[BUG1] 找不到 c_med 分类 chip（chips=" + chips.length + "）");
    else { await target.tap(); await sleep(700); }
    log("[BUG1] filter=" + JSON.stringify(await page.data("filterText")));

    // —— 2. 中央 FAB → 添加页 ——
    const fab = await page.xpath('//*[@class="fab"]');
    if (!fab) { log("[BUG1] 找不到 .fab → 无法进入添加页"); return; }
    await fab.tap();
    await sleep(1400);
    let add = await mp.currentPage();
    log("[BUG1] add page=" + add.path);

    // —— 3. 填表（直填到期日组：分类 + 名称 + 直填到期日）——
    await add.setData({
      form: {
        cat: "c_food", name: "QA2连续录入件", prod: "", shelfVal: "", shelfUnit: "m",
        openDate: "", openVal: "", openUnit: "m", directExpiry: "2026-12-31", mode: "direct"
      },
      mode: "direct", err: {}
    });
    const saveBtn = await add.$(".btn-primary.save");
    if (!saveBtn) { log("[BUG1] 找不到保存按钮"); return; }
    await saveBtn.tap();
    await sleep(1800);
    const afterSave = await mp.currentPage();
    log("[BUG1] after save page=" + afterSave.path + " (连续录入应停在添加页)");

    // —— 4. 点「完成」回首页 ——
    const finish = await add.$(".finish");
    log("[BUG1] finishBtn found=" + !!finish);
    if (finish) { await finish.tap(); await sleep(1500); }
    const home = await mp.currentPage();
    const stack = (await mp.pageStack()).map((p) => p.path);
    const d = await home.data();
    const noteEl = await home.$(".saved-note");
    log("[BUG1] stack=" + JSON.stringify(stack));
    log("[BUG1] filter=" + JSON.stringify(d.filterText) + " savedNotice=" + d.savedNotice + " savedId=" + JSON.stringify(d.savedId));
    log("[BUG1] noteEl=" + !!noteEl + " -> " + (d.savedNotice ? "PASS(有提示条)" : "FAIL(无提示条)"));
    await mp.screenshot({ path: EV + "/bug1-expiry-" + TAG + ".png" });

    // —— 5. 清理：删掉刚造的测试件（走真实 UI：列表 → 详情 → 删除）——
    try {
      const items = await home.$$(".item");
      for (const it of items) {
        const nm = await it.text();
        if (nm && nm.indexOf("QA2连续录入件") >= 0) {
          await it.tap();
          await sleep(1200);
          const detail = await mp.currentPage();
          const del = await detail.$(".btn-danger.op");
          if (del) {
            await mp.mockWxMethod("showModal", { confirm: true, cancel: false });
            await del.tap();
            await sleep(1500);
            await mp.restoreWxMethod("showModal");
            log("[BUG1] cleanup: 已删除测试件");
          }
          break;
        }
      }
    } catch (e) { log("[BUG1] cleanup 异常: " + e.message); }
  } catch (e) {
    log("[BUG1] 异常: " + (e && e.stack ? e.stack : e));
    process.exitCode = 1;
  } finally {
    try { await mp.disconnect(); } catch (e) {}
  }
})();
