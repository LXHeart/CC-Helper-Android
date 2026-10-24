/**
 * L1 单测 · 日期引擎（§6.1 / DoD 3、6、9）
 * ============================================================================
 * ⚠️ **零依赖**（§14.4 的「npm 三步前置」）：用 Node 内置 `node:test` + `node:assert`，
 *   **不需要 jest / uvu / miniprogram-simulate** —— L1 是纯模块，裸 `require` 即可。
 *
 * 覆盖：月末 clamp、闰年 2/29、跨年、今天/日期引擎的往返。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const core = require("../utils/core.js");

test("月末 clamp：1/31 + 1 个月 = 2/28（平年）", () => {
  assert.equal(core.toISO(core.addMonths(new Date(2026, 0, 31), 1)), "2026-02-28");
});

test("月末 clamp：1/31 + 1 个月 = 2/29（闰年 2028）", () => {
  assert.equal(core.toISO(core.addMonths(new Date(2028, 0, 31), 1)), "2028-02-29");
});

test("月末 clamp：1/30 + 1 个月 = 2/28", () => {
  assert.equal(core.toISO(core.addMonths(new Date(2026, 0, 30), 1)), "2026-02-28");
});

test("闰年 2/29 + 1 年 = 2/28（不滚到 3/1）", () => {
  assert.equal(core.toISO(core.addYears(new Date(2024, 1, 29), 1)), "2025-02-28");
});

test("闰年 2/29 + 4 年 = 2/29（仍是闰年）", () => {
  assert.equal(core.toISO(core.addYears(new Date(2024, 1, 29), 4)), "2028-02-29");
});

test("非闰年 2/28 + 1 年 = 2/28", () => {
  assert.equal(core.toISO(core.addYears(new Date(2026, 1, 28), 1)), "2027-02-28");
});

test("加月份跨年：11/15 + 3 个月 = 次年 2/15", () => {
  assert.equal(core.toISO(core.addMonths(new Date(2026, 10, 15), 3)), "2027-02-15");
});

test("减月份跨年：1/15 − 2 个月 = 上年 11/15", () => {
  assert.equal(core.toISO(core.addMonths(new Date(2026, 0, 15), -2)), "2025-11-15");
});

test("加天数跨月跨年", () => {
  assert.equal(core.toISO(core.addDays(new Date(2026, 11, 31), 1)), "2027-01-01");
  assert.equal(core.toISO(core.addDays(new Date(2026, 0, 1), -1)), "2025-12-31");
});

test("ISO 往返：toISO(fromISO(s)) === s", () => {
  for (const s of ["2026-01-01", "2026-02-28", "2028-02-29", "1999-12-31", "2026-10-09"]){
    assert.equal(core.toISO(core.fromISO(s)), s);
  }
});

test("daysBetween 是精确天数差（不跨月漂移）", () => {
  assert.equal(core.daysBetween(core.fromISO("2026-01-01"), core.fromISO("2026-01-31")), 30);
  assert.equal(core.daysBetween(core.fromISO("2026-02-01"), core.fromISO("2026-03-01")), 28);
  assert.equal(core.daysBetween(core.fromISO("2028-02-01"), core.fromISO("2028-03-01")), 29);
});

test("today() 归零到当天 00:00（不受当前时分秒影响）", () => {
  const t = core.today();
  assert.equal(t.getHours(), 0);
  assert.equal(t.getMinutes(), 0);
  assert.equal(t.getSeconds(), 0);
});

test("calcExpiry：单位年/月/天各自换算正确", () => {
  assert.equal(core.toISO(core.calcExpiry("2026-10-01", 6, "m")), "2027-04-01");
  assert.equal(core.toISO(core.calcExpiry("2026-10-01", 1, "y")), "2027-10-01");
  assert.equal(core.toISO(core.calcExpiry("2026-10-01", 21, "d")), "2026-10-22");
});

test("calcExpiry：非法值返回 null（不产生 NaN 日期）", () => {
  assert.equal(core.calcExpiry("2026-10-01", 0, "m"), null);
  assert.equal(core.calcExpiry("2026-10-01", -5, "m"), null);
  assert.equal(core.calcExpiry("2026-10-01", 999999999, "y"), null);
});
