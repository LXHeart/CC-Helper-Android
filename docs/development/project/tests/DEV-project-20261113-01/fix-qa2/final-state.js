/**
 * 收尾巡检：登记模拟器现状（各模块件数 / 页面栈 / 控制台错误）→ 交回总览页。
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
(async () => {
  const mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
  try {
    for (const [name, url] of [["expiry", "/pages/home/index"], ["todo", "/pages/todo/index"], ["weight", "/pages/weight/index"], ["ledger", "/pages/ledger/index"]]) {
      await mp.reLaunch(url);
      await sleep(1500);
      const page = await mp.currentPage();
      const d = await page.data();
      console.log("[state] " + name + " path=" + page.path +
        " total=" + JSON.stringify(d.total) +
        " items=" + JSON.stringify((d.list || []).length) +
        " empty=" + JSON.stringify(d.empty));
    }
    await mp.reLaunch("/pages/overview/index");
    await sleep(1500);
    const page = await mp.currentPage();
    console.log("[state] final page=" + page.path + " stack=" + JSON.stringify((await mp.pageStack()).map(p => p.path)));
  } catch (e) { console.log("[state] 异常: " + e.message); }
  finally { try { await mp.disconnect(); } catch (e) {} }
})();
