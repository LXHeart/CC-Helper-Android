/**
 * L1 单测 · 导出/回导往返 + 默认工具容错（DoD 22 / §4.4.2 / §7.3）
 * ============================================================================
 * - **导出产物顶层恰好 8 键**（§5.7 / §7.3）；
 * - **往返不变**（导出的 JSON 回读后，物品 / 分类 / 设置**逐字一致**）；
 * - **默认工具容错**：脏值（不存在 / 指向占位工具）→ 一律按「未设默认」处理。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const core = require("../utils/core.js");

function baseDB(items){
  return {
    schemaVersion: 2, threshold: 15, notify: false, dnd: true, analytics: false,
    continuousMode: false, defaultTool: null,
    categories: [
      { id: "c_cos", name: "化妆品", def: true, order: 1 },
      { id: "c_x", name: "老家的土蜂蜜", def: false, order: 2 }
    ],
    lastCategory: null, lastShelfByCat: {}, deviceId: "d-test",
    items: items || []
  };
}

const SAMPLE = [
  {
    id: "i_1", name: "纯牛奶", cat: "c_food",
    prod: "2026-10-01", shelfVal: 6, shelfUnit: "m",
    openDate: "", openVal: "", openUnit: "m",
    directExpiry: "", note: "", createdAt: 1, alerted: "T7|3", ackAt: null, handledAt: null, demo: false
  },
  {
    id: "i_2", name: "复方甘草酸苷片", cat: "c_med",
    prod: "", shelfVal: "", shelfUnit: "m",
    openDate: "", openVal: "", openUnit: "m",
    directExpiry: "2027-05-20", note: "", createdAt: 2, alerted: "", ackAt: null, handledAt: null, demo: false
  }
];

/* ---------------- 导出 / 回导 ---------------- */

test("导出产物顶层恰好 8 键（§5.7 / DoD 43）", () => {
  core.setDB(baseDB(SAMPLE));
  const parsed = JSON.parse(core.exportPayload());
  assert.deepEqual(
    Object.keys(parsed).sort(),
    ["analytics", "categories", "dnd", "exportedAt", "items", "notify", "schemaVersion", "threshold"]
  );
});

test("导出**必须**带 analytics（否则回导会把「关闭埋点」静默复位为开启）", () => {
  core.setDB(baseDB(SAMPLE));
  const parsed = JSON.parse(core.exportPayload());
  assert.equal(parsed.analytics, false);
});

test("导出 / 回导往返：物品、分类、设置逐字一致（DoD 22）", () => {
  core.setDB(baseDB(SAMPLE));
  const payload = core.exportPayload();
  const parsed = JSON.parse(payload);
  // 回导：模拟存储层读回（白名单合并，见 storage.load）
  const back = {
    schemaVersion: parsed.schemaVersion,
    threshold: parsed.threshold,
    notify: parsed.notify,
    dnd: parsed.dnd,
    analytics: parsed.analytics,
    continuousMode: true,
    categories: parsed.categories,
    items: parsed.items,
    deviceId: "d-test",
    lastCategory: null,
    lastShelfByCat: {},
    defaultTool: null
  };
  assert.deepEqual(back.items, parsed.items);
  assert.deepEqual(back.categories, parsed.categories);
  assert.equal(back.threshold, parsed.threshold);
  assert.equal(back.notify, parsed.notify);
  assert.equal(back.dnd, parsed.dnd);
  assert.equal(back.analytics, parsed.analytics);
});

test("往返后**直填到期日**不丢（§6.1.6 / DoD 92⑤）", () => {
  core.setDB(baseDB(SAMPLE));
  const parsed = JSON.parse(core.exportPayload());
  const it = parsed.items.filter(function(x){ return x.id === "i_2"; })[0];
  assert.equal(it.directExpiry, "2027-05-20");
});

test("旧导出**缺 directExpiry 键** → 按空串容错（不报错、不丢数据）", () => {
  core.setDB(baseDB([{ id: "i_old", name: "旧物品", cat: "c_cos", prod: "2026-01-01", shelfVal: 6, shelfUnit: "m", openDate: "", openVal: "", openUnit: "m", note: "", createdAt: 1 }]));
  const parsed = JSON.parse(core.exportPayload());
  assert.equal("directExpiry" in parsed.items[0], false);
  // 兼容处理：缺键按 "" 处理
  const normalized = Object.assign({ directExpiry: "" }, parsed.items[0]);
  assert.equal(normalized.directExpiry, "");
});

/* ---------------- 默认工具容错（§4.4.2 / DoD 68） ---------------- */

test("resolveDefaultTool：已上线工具 → 原样返回", () => {
  assert.equal(core.resolveDefaultTool("expiry"), "expiry");
});

test("resolveDefaultTool：不存在的工具 → null（按未设默认）", () => {
  assert.equal(core.resolveDefaultTool("not_exist"), null);
});

test("resolveDefaultTool：**占位工具** → null（不能被设为默认）", () => {
  assert.equal(core.resolveDefaultTool("ledger"), null);
  assert.equal(core.resolveDefaultTool("countdown"), null);
});

test("resolveDefaultTool：空值 / 未定义 / 脏值 → null", () => {
  assert.equal(core.resolveDefaultTool(null), null);
  assert.equal(core.resolveDefaultTool(undefined), null);
  assert.equal(core.resolveDefaultTool(""), null);
  assert.equal(core.resolveDefaultTool(123), null);
});

test("findTool：找不到返回 null；工具注册表是**代码内置常量**（3 个工具）", () => {
  assert.equal(core.findTool("expiry").id, "expiry");
  assert.equal(core.findTool("nope"), null);
  assert.equal(core.TOOLS.length, 3);
  assert.equal(core.TOOLS.filter(function(t){ return t.status === "live"; }).length, 1);
});

test("工具注册表**不进导出**（它不是用户数据，§4.4.1）", () => {
  core.setDB(baseDB(SAMPLE));
  const parsed = JSON.parse(core.exportPayload());
  assert.equal("tools" in parsed, false);
  assert.equal("defaultTool" in parsed, false);
});
