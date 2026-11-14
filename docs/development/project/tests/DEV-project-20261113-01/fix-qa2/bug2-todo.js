/**
 * BUG-QA2-2 复现/回归脚本（待办 · 清空后栈外草稿残留）
 * 步骤：待办首页 → 新建待办 → 写标题（不保存）→ 返回列表 → 列表「设置」入口 → 清空待办
 *       → 再进「新建待办」→ 看是否还显示「继续上一笔草稿」+ 旧标题
 * 用法：node bug2-todo.js <pre|post>
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const fs = require("fs");

const TAG = process.argv[2] || "pre";
const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-qa2";
const LOG = EV + "/bug2-todo-" + TAG + ".log";
fs.writeFileSync(LOG, "");
function log(s) { console.log(s); fs.appendFileSync(LOG, s + "\n"); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const DRAFT_TITLE = "QA清空测试草稿";

(async () => {
  const mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
  try {
    // —— 1. 进待办首页 ——
    await mp.reLaunch("/pages/todo/index");
    await sleep(1600);
    let page = await mp.currentPage();
    log("[BUG2] page=" + page.path + " total=" + JSON.stringify(await page.data("total")));

    // —— 2. 新建待办 → 写标题（**不保存** → 离页时写进会话草稿表）——
    const addBtn = await page.$(".td-add-btn");
    if (!addBtn) { log("[BUG2] 找不到「新建待办」按钮"); return; }
    await addBtn.tap();
    await sleep(1400);
    let add = await mp.currentPage();
    log("[BUG2] add page=" + add.path);
    const input = await add.$(".td-input");
    if (!input) { log("[BUG2] 找不到标题输入框"); return; }
    await input.input(DRAFT_TITLE);
    await sleep(500);
    log("[BUG2] 已输入标题=" + JSON.stringify(await input.value()));

    // —— 3. 返回列表（**add 页离场 → 草稿写进模块级草稿表**）——
    await mp.navigateBack();
    await sleep(1400);
    page = await mp.currentPage();
    log("[BUG2] back to " + page.path);

    // —— 4. 列表「设置」入口 → 清空待办 ——
    const setBtn = await page.$(".td-set-btn");
    if (!setBtn) { log("[BUG2] 找不到设置入口"); return; }
    await setBtn.tap();
    await sleep(1500);
    let st = await mp.currentPage();
    log("[BUG2] settings page=" + st.path + " focus=" + JSON.stringify(await st.data("focus")) + " todoTotal=" + JSON.stringify(await st.data("todoTotal")));
    await mp.mockWxMethod("showModal", { confirm: true, cancel: false });
    let clearBtn = null;
    const rows = await st.$$(".row.tap");
    for (const b of rows) {
      const t = await b.text();
      if (t && t.indexOf("清空待办") >= 0) { clearBtn = b; break; }
    }
    if (!clearBtn) { log("[BUG2] 找不到「清空待办」按钮"); await mp.restoreWxMethod("showModal"); return; }
    await clearBtn.tap();
    await sleep(2000);
    await mp.restoreWxMethod("showModal");
    log("[BUG2] 清空后 todoTotal=" + JSON.stringify(await st.data("todoTotal")));

    // —— 5. 回列表 → 再进「新建待办」→ 看草稿残留 ——
    await mp.navigateBack();
    await sleep(1400);
    page = await mp.currentPage();
    const addBtn2 = await page.$(".td-add-btn");
    await addBtn2.tap();
    await sleep(1500);
    add = await mp.currentPage();
    const d = await add.data();
    const titleVal = await (await add.$(".td-input")).value();
    log("[BUG2] 新进新增页 hasDraft=" + d.hasDraft + " title=" + JSON.stringify(titleVal));
    log("[BUG2] -> " + (d.hasDraft ? "FAIL(草稿残留)" : "PASS(新增空表)"));
    await mp.screenshot({ path: EV + "/bug2-todo-" + TAG + ".png" });
  } catch (e) {
    log("[BUG2] 异常: " + (e && e.stack ? e.stack : e));
    process.exitCode = 1;
  } finally {
    try { await mp.disconnect(); } catch (e) {}
  }
})();
