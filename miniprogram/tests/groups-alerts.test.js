/**
 * L1 单测 · 组约束与提醒档位去重（§7.1 / §7.4 / DoD 12、21、26、27、45）
 * ============================================================================
 * - **组约束**（§7.1）：完整组 / 半组 / 惰性记录（两字段皆空）；
 * - **提醒档位**（§7.4）：区间口径、位集合判读（**不能用子串匹配**）、跨档不漏档。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const core = require("../utils/core.js");

/* ---------------- 组约束（§7.1） ---------------- */

test("groupComplete：日期 + 正整数 = 完整", () => {
  assert.equal(core.groupComplete("2026-01-01", 6), true);
  assert.equal(core.groupComplete("2026-01-01", "6"), true);
});

test("groupComplete：无日期 / 非正整数 / 小数 = 不完整", () => {
  assert.equal(core.groupComplete("", 6), false);
  assert.equal(core.groupComplete("2026-01-01", 0), false);
  assert.equal(core.groupComplete("2026-01-01", -1), false);
  assert.equal(core.groupComplete("2026-01-01", 1.5), false);
  assert.equal(core.groupComplete("2026-01-01", "abc"), false);
});

test("groupHasValue：只有「携带信息」才算有值", () => {
  assert.equal(core.groupHasValue(6), true);
  assert.equal(core.groupHasValue("6"), true);
  assert.equal(core.groupHasValue(""), false);
  assert.equal(core.groupHasValue(0), false);
  assert.equal(core.groupHasValue(-1), false);
  // ⚠️ **1.5「携带信息」但不是完整组**（§7.1）：
  //   `groupComplete` 要求正整数（1.5 不完整），`groupHasValue` 只问「有没有信息」→
  //   {日期 + 1.5} 因此是**半组**（既不完整、又不是惰性记录）→ 必须被拦截。
  assert.equal(core.groupHasValue(1.5), true);
});

test("isHalfGroup：有日期无期限 / 有期限无日期 = 半组", () => {
  assert.equal(core.isHalfGroup({ prod: "2026-01-01", shelfVal: "", openDate: "", openVal: "" }), true);
  assert.equal(core.isHalfGroup({ prod: "", shelfVal: 10, openDate: "", openVal: "" }), true);
  assert.equal(core.isHalfGroup({ prod: "2026-01-01", shelfVal: 1.5, openDate: "", openVal: "" }), true);
});

test("isHalfGroup：两字段皆空 = **不是**半组（惰性记录，合法）", () => {
  assert.equal(core.isHalfGroup({ prod: "", shelfVal: "", openDate: "", openVal: "" }), false);
});

test("isHalfGroup：完整组 = 不是半组", () => {
  assert.equal(core.isHalfGroup({ prod: "2026-01-01", shelfVal: 6, openDate: "", openVal: "" }), false);
});

/* ---------------- 提醒档位（§7.4） ---------------- */

test("reachedBuckets：区间口径（≤ 档位值即到达）", () => {
  assert.deepEqual(core.reachedBuckets(5, 7), ["T7"]);
  assert.deepEqual(core.reachedBuckets(3, 7), ["3", "T7"]);
  assert.deepEqual(core.reachedBuckets(1, 7), ["1", "3", "T7"]);
  assert.deepEqual(core.reachedBuckets(0, 7), ["0", "1", "3", "T7"]);
  assert.deepEqual(core.reachedBuckets(-1, 7), ["E"]);
  assert.deepEqual(core.reachedBuckets(8, 7), []);
});

test("reachedBuckets：阈值可调 → 档位名带值（T7 / T15 / T30）", () => {
  assert.deepEqual(core.reachedBuckets(15, 15), ["T15"]);
  assert.deepEqual(core.reachedBuckets(30, 30), ["T30"]);
  assert.deepEqual(core.reachedBuckets(14, 15), ["T15"]);
  // ⚠️ **3/1/0 是固定里程碑，与阈值无关** —— 15 天时还没到 3 天档
  assert.deepEqual(core.reachedBuckets(3, 15), ["3", "T15"]);
});

test("hasBit：**位集合匹配**，不是子串匹配（T15 不得命中 1 档）", () => {
  assert.equal(core.hasBit("T15", "1"), false);
  assert.equal(core.hasBit("T30", "3"), false);
  assert.equal(core.hasBit("T30", "0"), false);
  assert.equal(core.hasBit("T15|3", "3"), true);
  assert.equal(core.hasBit("T15", "T15"), true);
  assert.equal(core.hasBit("", "T7"), false);
  assert.equal(core.hasBit(null, "T7"), false);
});

test("addBit：幂等追加", () => {
  assert.equal(core.addBit("", "T7"), "T7");
  assert.equal(core.addBit("T7", "T7"), "T7");
  assert.equal(core.addBit("T7", "3"), "T7|3");
});

test("alertBucket：取最紧迫档位；空串 = 未到任何档位", () => {
  assert.equal(core.alertBucket(5, 7), "T7");
  assert.equal(core.alertBucket(1, 7), "1");
  assert.equal(core.alertBucket(0, 7), "0");
  assert.equal(core.alertBucket(-3, 7), "E");
  assert.equal(core.alertBucket(30, 7), "");
});

test("档位去重：同一物品同一档位只触发一次（置位后不再命中）", () => {
  let alerted = "";
  const reached = core.reachedBuckets(5, 7);
  for (const ch of reached){
    if (core.hasBit(alerted, ch)) continue;
    alerted = core.addBit(alerted, ch);
  }
  assert.equal(alerted, "T7");
  // 第二次扫描同一档位 → 已被置位 → 不再触发
  const again = core.reachedBuckets(5, 7).filter(function(ch){ return !core.hasBit(alerted, ch); });
  assert.deepEqual(again, []);
});

test("跨档不漏档：剩 5 天 → 剩 3 天 → 剩 1 天，各触发一次新档位", () => {
  let alerted = "";
  let fire = null;
  // 复刻原型的扫描语义：**一次扫描只发一条**最紧迫提醒，越过的档位**一并置位**、不补发
  const scan = function(days){
    fire = null;
    for (const ch of core.reachedBuckets(days, 7)){
      if (core.hasBit(alerted, ch)) continue;
      alerted = core.addBit(alerted, ch);
      if (!fire) fire = ch;
    }
    return fire;
  };
  assert.equal(scan(5), "T7");
  assert.equal(scan(3), "3");
  assert.equal(scan(1), "1");
  // 一次扫描只发**一条**：越过的档位一并置位
  alerted = "";
  assert.equal(scan(0), "0");
  assert.equal(alerted, "0|1|3|T7");
});

test("阈值从 7 改 15 → T15 是新档位，且不误判 1/3/0 里程碑", () => {
  let alerted = "T7|3|1|0";
  const reached = core.reachedBuckets(14, 15);
  const fresh = reached.filter(function(ch){ return !core.hasBit(alerted, ch); });
  assert.deepEqual(fresh, ["T15"]);
  for (const ch of ["1", "3", "0"]){
    assert.equal(core.hasBit(alerted, ch), true, ch + " 里程碑位不应被清掉");
  }
});
