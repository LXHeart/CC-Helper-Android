/**
 * L1 单测 · 到期日三组取 min（§6.1.4 / §6.1.6 / DoD 3、92）
 * ============================================================================
 * **三组**：① 生产日期 + 保质期 ② 开封日期 + 开封后期限 ③ 直填到期日。
 * 规则：对**已填**各组取**最早者**；同日并列时来源优先级 **open > direct > shelf**。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const core = require("../utils/core.js");

function setDB(db){ core.setDB(db); }
function baseDB(items){
  return {
    schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: true, defaultTool: null,
    categories: [{ id: "c_cos", name: "化妆品", def: true, order: 1 }],
    lastCategory: null, lastShelfByCat: {}, deviceId: "d-test",
    items: items || []
  };
}

test("只填生产组 → 到期日 = 生产日期 + 保质期，来源 shelf", () => {
  setDB(baseDB());
  const it = { prod: "2026-10-01", shelfVal: 6, shelfUnit: "m", openDate: "", openVal: "", directExpiry: "" };
  const eff = core.effectiveExpiry(it);
  assert.equal(core.toISO(eff.date), "2027-04-01");
  assert.equal(eff.source, "shelf");
});

test("只填开封组 → 到期日 = 开封日期 + 开封后期限，来源 open", () => {
  setDB(baseDB());
  const it = { prod: "", shelfVal: "", openDate: "2026-10-01", openVal: 3, openUnit: "m", directExpiry: "" };
  const eff = core.effectiveExpiry(it);
  assert.equal(core.toISO(eff.date), "2027-01-01");
  assert.equal(eff.source, "open");
});

test("只填直填组 → 到期日 = 直填值，来源 direct（§6.1.6）", () => {
  setDB(baseDB());
  const it = { prod: "", shelfVal: "", openDate: "", openVal: "", directExpiry: "2027-05-20" };
  const eff = core.effectiveExpiry(it);
  assert.equal(core.toISO(eff.date), "2027-05-20");
  assert.equal(eff.source, "direct");
});

test("生产组 + 直填组 → 取 min（直填更晚时 shelf 胜出）", () => {
  setDB(baseDB());
  const it = { prod: "2026-10-01", shelfVal: 6, shelfUnit: "m", openDate: "", openVal: "", directExpiry: "2027-10-01" };
  const eff = core.effectiveExpiry(it);
  assert.equal(core.toISO(eff.date), "2027-04-01");
  assert.equal(eff.source, "shelf");
});

test("生产组 + 直填组 → 取 min（直填更早时 direct 胜出）", () => {
  setDB(baseDB());
  const it = { prod: "2026-10-01", shelfVal: 6, shelfUnit: "m", openDate: "", openVal: "", directExpiry: "2027-01-01" };
  const eff = core.effectiveExpiry(it);
  assert.equal(core.toISO(eff.date), "2027-01-01");
  assert.equal(eff.source, "direct");
});

test("三组同填 → 取最早者", () => {
  setDB(baseDB());
  const it = {
    prod: "2026-10-01", shelfVal: 6, shelfUnit: "m",      // → 2027-04-01
    openDate: "2026-11-01", openVal: 1, openUnit: "m",    // → 2026-12-01
    directExpiry: "2027-02-01"                            // → 2027-02-01
  };
  const eff = core.effectiveExpiry(it);
  assert.equal(core.toISO(eff.date), "2026-12-01");
  assert.equal(eff.source, "open");
});

test("同日并列 → 来源优先级 open > direct > shelf", () => {
  setDB(baseDB());
  const same = "2027-01-01";
  // open 与 direct 同日 → open 胜出
  let eff = core.effectiveExpiry({
    prod: "", shelfVal: "", openDate: "2026-12-01", openVal: 1, openUnit: "m",
    directExpiry: same
  });
  assert.equal(eff.source, "open");
  // direct 与 shelf 同日 → direct 胜出
  eff = core.effectiveExpiry({
    prod: "2026-07-01", shelfVal: 6, shelfUnit: "m",
    openDate: "", openVal: "", directExpiry: same
  });
  assert.equal(eff.source, "direct");
});

test("直填值非法（2 月 30 日 / 年越界）→ 按未填处理，不参与取 min", () => {
  setDB(baseDB());
  assert.equal(core.validDirectExpiry("2026-02-30"), null);
  assert.equal(core.validDirectExpiry("1899-12-31"), null);
  assert.equal(core.validDirectExpiry("10000-01-01"), null);
  assert.equal(core.validDirectExpiry("不是日期"), null);
  const it = { prod: "2026-10-01", shelfVal: 6, shelfUnit: "m", openDate: "", openVal: "", directExpiry: "2026-02-30" };
  const eff = core.effectiveExpiry(it);
  assert.equal(eff.source, "shelf");
});

test("直填允许早于今天（如实记录已过期）", () => {
  setDB(baseDB());
  const d = core.validDirectExpiry("2020-01-01");
  assert.ok(d instanceof Date);
});

test("三组皆空 → 没有有效到期日（decorate 的 status = invalid）", () => {
  setDB(baseDB([{ id: "i1", name: "x", cat: "c_cos", prod: "", shelfVal: "", openDate: "", openVal: "", directExpiry: "" }]));
  const dec = core.decorate(core.getDB().items[0]);
  assert.equal(dec.expiryISO, null);
  assert.equal(dec.status, "invalid");
  assert.equal(dec.days, null);
});

test("到期日年份 > 9999 → invalid（§6.2 硬判据）", () => {
  setDB(baseDB([{ id: "i1", name: "x", cat: "c_cos", prod: "2026-10-01", shelfVal: 9999, shelfUnit: "y", openDate: "", openVal: "", directExpiry: "" }]));
  const dec = core.decorate(core.getDB().items[0]);
  assert.equal(dec.expiryISO, null);
  assert.equal(dec.status, "invalid");
});

test("decorate 的来源标注：openBased / directBased 与胜出一致", () => {
  setDB(baseDB());
  const openItem = { prod: "", shelfVal: "", openDate: "2026-10-01", openVal: 3, openUnit: "m", directExpiry: "" };
  const d1 = core.decorate(openItem);
  assert.equal(d1.openBased, true);
  assert.equal(d1.directBased, false);
  const directItem = { prod: "", shelfVal: "", openDate: "", openVal: "", directExpiry: "2027-01-01" };
  const d2 = core.decorate(directItem);
  assert.equal(d2.directBased, true);
  assert.equal(d2.openBased, false);
});
