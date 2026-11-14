/**
 * 收尾巡检 2：读本机存储，登记模拟器数据现状（只读，不改）。
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
(async () => {
  const mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
  try {
    const out = await mp.evaluate(function () {
      const r = {};
      const parse = function (v) { if (typeof v !== "string") return v; try { return JSON.parse(v); } catch (e) { return null; } };
      try {
        const ls = parse(wx.getStorageSync("shelf-life-manager-v1")) || {};
        r.keys = Object.keys(ls);
        r.items = (ls.items || []).length;
        r.itemNames = (ls.items || []).map(function (x) { return x.name; });
        r.weights = (ls.weights || []).length;
        r.weightValues = (ls.weights || []).map(function (x) { return x.weightG; });
        r.ledger = (ls.ledgerEntries || []).length;
        r.height = ls.weightSettings ? ls.weightSettings.heightCm : null;
        r.continuousMode = ls.continuousMode;
        r.everAdded = ls.everAdded;
      } catch (e) { r.err = String(e && e.message); }
      try {
        const td = parse(wx.getStorageSync("shelf-life-manager-v1_todo"));
        r.todoTasks = td && td.tasks ? td.tasks.length : 0;
      } catch (e) { r.todoErr = String(e && e.message); }
      return r;
    });
    console.log("[db] " + JSON.stringify(out));
  } catch (e) { console.log("[db] 异常: " + e.message); }
  finally { try { await mp.disconnect(); } catch (e) {} }
})();
