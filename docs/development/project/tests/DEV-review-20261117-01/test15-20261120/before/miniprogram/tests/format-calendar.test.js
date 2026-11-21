/**
 * L1 单测 · 展示层与日历（防漂移）
 * ============================================================================
 * ⚠️ **为什么要有 `remainParts ≡ daysParts` 这条断言**：
 *   `utils/format.js` 的 `remainParts` 与 L1 的 `daysParts` 是**同一套规则的两份实现**
 *   （前者用 i18n 文案，后者是 L1 零改动副本里的那份）。
 *   两份实现漂移 = 用户看到的「剩余天数」与规格不一致，而且**不报任何错**。
 *   → 这里**逐日比对**，规则一改而另一边没跟上 → 单测立刻红。
 *
 * ⚠️ **日历**（§5.2 / §14.4）：42 格、月首偏移、年界 [1900, 9999]、
 *   生产/开封目标拒绝未来日期、直填目标允许未来。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const core = require("../utils/core.js");
const fmt = require("../utils/format.js");
const cal = require("../utils/calendar.js");
const i18n = require("../i18n/index.js");

/* ---------------- 剩余天数：两份实现必须一致 ---------------- */

test("format.remainParts ≡ core.daysParts（逐日比对，防漂移）", () => {
  const U = i18n.ns("unit");
  const cases = [-400, -30, -1, 0, 1, 2, 3, 6, 7, 8, 29, 30, 364, 365, 366, 400, 730, 1095];
  for (const d of cases){
    const a = core.daysParts(d);
    const b = fmt.remainParts(d, U);
    assert.equal(b.num, a.num, "数字部分不一致（d=" + d + "）");
    assert.equal(b.unit, a.unit, "单位部分不一致（d=" + d + "）");
  }
});

test("format.remainParts：null → 「日期无效」", () => {
  const U = i18n.ns("unit");
  const a = core.daysParts(null);
  const b = fmt.remainParts(null, U);
  assert.equal(b.num, a.num);
  assert.equal(b.unit, a.unit);
});

/* ---------------- 列表排序（§5.1 F1.5） ---------------- */

test("visibleItems：已到期 → 即将到期 → 时间充足 → 日期无效（分组置顶）", () => {
  const items = [
    { id: "1", status: "normal", days: 10, createdAt: 1 },
    { id: "2", status: "expired", days: -3, createdAt: 2 },
    { id: "3", status: "invalid", days: null, createdAt: 3 },
    { id: "4", status: "expiring", days: 2, createdAt: 4 }
  ];
  assert.deepEqual(fmt.visibleItems(items, "all", "all").map(function(x){ return x.id; }), ["2", "4", "1", "3"]);
});

test("visibleItems：组内按剩余天数升序；同天数按创建时间倒序", () => {
  const items = [
    { id: "a", status: "expiring", days: 5, createdAt: 100 },
    { id: "b", status: "expiring", days: 2, createdAt: 200 },
    { id: "c", status: "expiring", days: 5, createdAt: 300 }
  ];
  assert.deepEqual(fmt.visibleItems(items, "all", "all").map(function(x){ return x.id; }), ["b", "c", "a"]);
});

test("visibleItems：分类筛选 / 状态筛选都生效", () => {
  const items = [
    { id: "a", cat: "c_cos", status: "normal", days: 10, createdAt: 1 },
    { id: "b", cat: "c_med", status: "expired", days: -1, createdAt: 2 }
  ];
  assert.deepEqual(fmt.visibleItems(items, "c_cos", "all").map(function(x){ return x.id; }), ["a"]);
  assert.deepEqual(fmt.visibleItems(items, "all", "expired").map(function(x){ return x.id; }), ["b"]);
  assert.deepEqual(fmt.visibleItems(items, "all", "all").map(function(x){ return x.id; }), ["b", "a"]);
});

/* ---------------- 内置名称走 i18n ---------------- */

test("内置分类名与工具名走 i18n，且与 L1 注册表**逐字一致**（防漂移）", () => {
  const B = i18n.ns("builtin");
  const byId = {};
  core.TOOLS.forEach(function(t){ byId[t.id] = t; });
  assert.equal(fmt.toolText(byId.expiry).name, B.toolExpiry.name);
  assert.equal(fmt.toolText(byId.expiry).name, byId.expiry.name, "i18n 的工具名必须与 L1 注册表一致");
  assert.equal(fmt.toolText(byId.ledger).name, byId.ledger.name);
  // ⚠️ **D-185 · 占位工具「倒计时」已从 L1 注册表移除** → 不再单独断言它；
  //   改成**遍历注册表逐个对账**（新增工具时自动纳入对账，漏配 i18n 立刻红）。
  core.TOOLS.forEach(function(t){
    assert.equal(fmt.toolText(t).name, t.name, "i18n 的工具名必须与 L1 注册表逐字一致：" + t.id);
    assert.equal(fmt.toolText(t).desc, t.desc, "i18n 的工具描述必须与 L1 注册表逐字一致：" + t.id);
  });
  const cats = {};
  core.DEFAULTS.categories.forEach(function(c){ cats[c.id] = c; });
  assert.equal(fmt.catName(cats.c_cos), cats.c_cos.name);
  assert.equal(fmt.catName(cats.c_food), cats.c_food.name);
  assert.equal(fmt.catName(cats.c_med), cats.c_med.name);
});

test("用户自建分类用用户自己的名字（不是内置名）", () => {
  assert.equal(fmt.catName({ id: "c_xyz", name: "老家的土蜂蜜" }), "老家的土蜂蜜");
});

/* ---------------- 日历 ---------------- */

test("monthCells：恒 42 格（6 行 × 7 列）", () => {
  const cells = cal.monthCells(2026, 0, {});
  assert.equal(cells.length, 42);
});

test("monthCells：月首偏移正确（2026-01-01 是周四 → 首格偏移 4）", () => {
  const cells = cal.monthCells(2026, 0, {});
  assert.equal(cells[0].iso, "2025-12-28");     // 上月补位
  assert.equal(cells[4].iso, "2026-01-01");
  assert.equal(cells[4].inMonth, true);
});

test("monthCells：闰年二月有 29 天", () => {
  const cells = cal.monthCells(2028, 1, {});
  const feb = cells.filter(function(c){ return c.inMonth; });
  assert.equal(feb.length, 29);
  assert.equal(feb[28].iso, "2028-02-29");
});

test("monthCells：生产/开封目标**拒绝未来日期**（disabled），直填目标允许", () => {
  const futureDate = core.addDays(core.today(), 10);
  const future = core.toISO(futureDate);
  // ⚠️ **视图月份必须跟随目标日期**，不能写死「今天所在月」：
  //   `today + 10 天` 每月都会**跨月**（21 号起就跨月）→ 写死本月 → 目标日不在视图里
  //   → 断言 `当月必须有这一天` 失败 → **每月 21 号之后第四闸必红**（与被测逻辑无关的日历炸弹）。
  //   → 取目标日期所在月做视图，跨月与否都稳定。
  const vy = futureDate.getFullYear(), vm = futureDate.getMonth();
  const strict = cal.monthCells(vy, vm, { selectedISO: "", allowFuture: false });
  const cell = strict.filter(function(c){ return c.iso === future; })[0];
  assert.ok(cell, "目标日期所在月的视图里必须有这一天");
  assert.equal(cell.disabled, true, "生产/开封目标不得选未来日期");
  const loose = cal.monthCells(vy, vm, { selectedISO: "", allowFuture: true });
  const cell2 = loose.filter(function(c){ return c.iso === future; })[0];
  assert.equal(cell2.disabled, false, "直填到期日允许未来日期");
});

test("shiftMonth：跨年翻页正确", () => {
  assert.deepEqual(cal.shiftMonth(2026, 11, 1), { year: 2027, month: 0 });
  assert.deepEqual(cal.shiftMonth(2026, 0, -1), { year: 2025, month: 11 });
});

test("shiftMonth：年界夹在 [1900, 9999]（§6.4）", () => {
  assert.deepEqual(cal.shiftMonth(1900, 0, -1), { year: 1900, month: 0 });
  assert.deepEqual(cal.shiftMonth(9999, 11, 1), { year: 9999, month: 11 });
});

test("canShift：到边界就停", () => {
  assert.equal(cal.canShift(1900, 0, -1), false);
  assert.equal(cal.canShift(1900, 0, 1), true);
  assert.equal(cal.canShift(9999, 11, 1), false);
  assert.equal(cal.canShift(2026, 5, -1), true);
});

/* ---------------- i18n ---------------- */

test("i18n：字典里不得出现「台账」（DoD 95 的小程序端同构）", () => {
  assert.equal(i18n.KEYS.length > 0, true);
  for (const k of i18n.KEYS){
    assert.equal(String(i18n.FLAT[k]).indexOf("台账"), -1, "i18n 文案「" + k + "」出现内部术语「台账」");
  }
});

test("i18n：占位符格式化的缺键不吞掉原文（留给断言发现）", () => {
  assert.equal(i18n.fmt("你好 {name}", { name: "小明" }), "你好 小明");
  assert.equal(i18n.fmt("你好 {name}", {}), "你好 {name}");
});

test("i18n：点号路径取不到时返回键名本身（不返回 undefined）", () => {
  assert.equal(i18n.t("toast.saved"), "已保存");
  assert.equal(i18n.t("nope.nope"), "nope.nope");
});
