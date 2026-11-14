/**
 * 模拟器 · 只读盘点（WF3 修复轮 · 数据基线快照）
 * ⚠️ **存储里存的是 JSON 文本** → 必须 parse 后再看字段（直接读 `.items` 会得到 undefined）。
 * 用法：node inspect.js
 */
"use strict";
const automator = require("/Users/LXH/claude/CC Helper/node_modules/miniprogram-automator");
const fs = require("fs");
const EV = "/Users/LXH/claude/CC Helper/docs/development/project/tests/DEV-project-20261113-01/fix-wf3/sim";
const LOG = EV + "/inspect-baseline.log";
fs.writeFileSync(LOG, "");
function log(s) { console.log(s); fs.appendFileSync(LOG, s + "\n"); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  const mp = await automator.connect({ wsEndpoint: "ws://127.0.0.1:9420" });
  try {
    const page = await mp.currentPage();
    log("[inspect] page=" + page.path);
    const dump = await mp.evaluate(function(){
      function parse(v){ if (typeof v !== "string") return v; try { return JSON.parse(v); } catch(e){ return null; } }
      var out = {};
      var db = parse(wx.getStorageSync("shelf-life-manager-v1"));
      out.main = db ? {
        items: (db.items || []).map(function(i){ return { id: i.id, name: i.name, cat: i.cat, prod: i.prod, shelfVal: i.shelfVal, shelfUnit: i.shelfUnit }; }),
        categories: (db.categories || []).map(function(c){ return { id: c.id, name: c.name }; }),
        weights: (db.weights || []).map(function(w){ return { id: w.id, grams: w.grams, at: w.at }; }),
        weightSettings: db.weightSettings || null,
        ledgerEntries: (db.ledgerEntries || []).map(function(e){ return { id: e.id, type: e.type, amountFen: e.amountFen, categoryId: e.categoryId, date: e.date }; })
      } : null;
      var t = parse(wx.getStorageSync("shelf-life-manager-v1_todo"));
      out.todo = t ? { count: (t.tasks || []).length } : { count: 0 };
      try { out.aikey = !!wx.getStorageSync("shelf-life-manager-v1_aikey"); } catch (e) { out.aikey = false; }
      out.storageKeys = (wx.getStorageInfoSync ? wx.getStorageInfoSync().keys : []);
      return out;
    });
    log("[inspect] " + JSON.stringify(dump, null, 1));
  } catch (e) {
    log("[inspect] 异常: " + (e && e.stack ? e.stack : e));
    process.exitCode = 1;
  } finally {
    try { await mp.disconnect(); } catch (e) {}
  }
})();
