/**
 * 记账（ledger）· L1 + AI 抽取层单测（`utils/ledger.js` / `utils/ledger-ai.js`）
 * ============================================================================
 * ⚠️ **期望值一律独立手算**，不「跑一遍实现再抄它的输出」——
 *    那样实现错了断言也跟着错，变成**恒真的假绿**（r51 的 M574 教训）。
 *
 * ⚠️ **每条期望值都标注了它的出处**（契约 §3 / PRD §6.x / F-0x-AC-xx），
 *    便于日后规格改动时**逐条对账**，而不是整体重写。
 *
 * ⚠️ 改 `utils/ledger.js` / `utils/ledger-ai.js` 的算法后必须重跑：
 *    `node --test "miniprogram/tests/ledger.test.js"`
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");

const ledger = require("../utils/ledger.js");
const ledgerAi = require("../utils/ledger-ai.js");
const ledgerData = require("../i18n/ledger-data.js");

const TODAY = "2026-10-26";       // 设备本地「今天」（周一）
const YESTERDAY = "2026-10-25";
const THIS_MONTH = "2026-10";

/** 手搭的 5 条账目（含**跨月**与**不同来源**的场景）。 */
function ENTRIES(){
  return [
    { id:"e1", type:"expense", amountFen:3850,  categoryId:"food",      date:"2026-10-02", note:"午饭", source:"manual", edited:false, rawText:"", createdAt:100 },
    { id:"e2", type:"expense", amountFen:1200,  categoryId:"transport", date:"2026-10-02", note:"",      source:"voice",  edited:false, rawText:"", createdAt:200 },
    { id:"e3", type:"income",  amountFen:800000,categoryId:"salary",    date:"2026-10-05", note:"",      source:"manual", edited:false, rawText:"", createdAt:300 },
    { id:"e4", type:"expense", amountFen:2500,  categoryId:"shopping",  date:"2026-09-28", note:"",      source:"image",  edited:true,  rawText:"", createdAt:400 },
    { id:"e5", type:"expense", amountFen:700,   categoryId:"daily",     date:"2026-10-26", note:"纸巾",  source:"manual", edited:false, rawText:"", createdAt:500 }
  ];
}

/** 造一条只含占比要用的字段的账目（手算方便）。 */
function E(id, amountFen, categoryId, type){
  return {
    id: id, type: type || "expense", amountFen: amountFen, categoryId: categoryId,
    date: "2026-10-10", note: "", source: "manual", edited: false, rawText: "", createdAt: 1
  };
}

/* ---------------- 常量与固定集（B2.1 ~ B2.7） ---------------- */

test("常量：契约 §3.1 逐个钉死（收支类型 / 来源 / 区间 / 上限 / Top 5 / 近 6 个月）", () => {
  assert.equal(ledger.LEDGER_TYPE_EXPENSE, "expense");
  assert.equal(ledger.LEDGER_TYPE_INCOME, "income");
  assert.equal(ledger.LEDGER_SOURCE_MANUAL, "manual");
  assert.equal(ledger.LEDGER_SOURCE_VOICE, "voice");
  assert.equal(ledger.LEDGER_SOURCE_IMAGE, "image");
  assert.equal(ledger.LEDGER_MIN_FEN, 1);
  assert.equal(ledger.LEDGER_MAX_FEN, 999999999);
  assert.equal(ledger.LEDGER_NOTE_MAX, 50);
  assert.equal(ledger.LEDGER_TOP_CATEGORIES, 5);
  assert.equal(ledger.LEDGER_TREND_MONTHS, 6);
  // 错误码的值就是 i18n 的键（契约 §3.2：页面拿它去取文案）
  assert.equal(ledger.LEDGER_ERR.amountEmpty, "amount_empty");
  assert.equal(ledger.LEDGER_ERR.amountFormat, "amount_format");
  assert.equal(ledger.LEDGER_ERR.amountRange, "amount_range");
  assert.equal(ledger.LEDGER_ERR.dateFuture, "date_future");
  assert.equal(ledger.LEDGER_ERR.dateInvalid, "date_invalid");
  assert.equal(ledger.LEDGER_ERR.categoryInvalid, "category_invalid");
  assert.equal(ledger.LEDGER_ERR.noteTooLong, "note_too_long");
  assert.equal(ledger.LEDGER_ERR.titleEmpty, "title_empty");
});

test("账目字段表（§6.6）：10 个字段、类型与取值域都对（**字段名逐字照抄**）", () => {
  const e = ledger.makeEntry({
    type:"income", amountFen:1, categoryId:"salary", date:"2026-01-01",
    note:"", source:"image", rawText:"原文", now:123
  });
  assert.equal(typeof e.id, "string");
  assert.equal(e.type, "income");
  assert.equal(Number.isInteger(e.amountFen), true);
  assert.equal(e.amountFen >= ledger.LEDGER_MIN_FEN && e.amountFen <= ledger.LEDGER_MAX_FEN, true);
  assert.equal(ledger.isCategory(e.categoryId, "income"), true);
  assert.equal(ledger.isRealDate(e.date), true);
  assert.equal(e.date <= TODAY, true);          // ≤ 今天
  assert.equal(e.note.length <= ledger.LEDGER_NOTE_MAX, true);
  assert.equal(["manual","voice","image"].indexOf(e.source) >= 0, true);
  assert.equal(typeof e.edited, "boolean");
  assert.equal(e.rawText, "原文");
  assert.equal(typeof e.createdAt, "number");
  // source 只认三个枚举值
  assert.equal(ledger.makeEntry({ amountFen:1, categoryId:"food", date:TODAY, source:"weird" }).source, "manual");
});

test("固定 16 类：支出 11 + 收入 5，id 唯一，兜底类在最后（B2.2 / B2.3 / B2.4）", () => {
  assert.equal(ledger.LEDGER_CATEGORIES.length, 16);
  const expense = ledger.categoriesFor("expense");
  const income = ledger.categoriesFor("income");
  assert.equal(expense.length, 11);
  assert.equal(income.length, 5);
  assert.equal(expense[expense.length - 1], "otherExpense");
  assert.equal(income[income.length - 1], "otherIncome");
  const ids = ledger.LEDGER_CATEGORIES.map(c => c.id);
  assert.equal(new Set(ids).size, 16);          // 无重复
  assert.equal(ids.indexOf("otherExpense"), 10);  // 兜底类固定在最后
  assert.equal(ids.indexOf("otherIncome"), 15);
  // 每个 id 都只属于一种收支类型
  assert.equal(ledger.isCategory("food", "expense"), true);
  assert.equal(ledger.isCategory("food", "income"), false);
  assert.equal(ledger.isCategory("salary", "income"), true);
  assert.equal(ledger.isCategory("salary", "expense"), false);
  assert.equal(ledger.isCategory("pet", "expense"), false);
  assert.equal(ledger.isCategory("", "expense"), false);
});

test("兜底分类：按收支类型给「其他支出 / 其他收入」（B2.4）", () => {
  assert.equal(ledger.defaultCategoryId("expense"), "otherExpense");
  assert.equal(ledger.defaultCategoryId("income"), "otherIncome");
});

test("集外分类 → 映射到兜底类并置 mapped = true（B2.7 · **宁可落到其他，也不许写集外分类**）", () => {
  // 集内 → 不映射
  assert.deepEqual(ledger.normalizeCategory("food", "expense"), { id:"food", mapped:false });
  assert.deepEqual(ledger.normalizeCategory("salary", "income"), { id:"salary", mapped:false });
  // 集外（模型给了个不存在的分类）→ 兜底 + mapped
  assert.deepEqual(ledger.normalizeCategory("pet", "expense"), { id:"otherExpense", mapped:true });
  // 跨收支类型（收入的分类用在支出上）→ 也是集外 → 兜底
  assert.deepEqual(ledger.normalizeCategory("salary", "expense"), { id:"otherExpense", mapped:true });
  assert.deepEqual(ledger.normalizeCategory("food", "income"), { id:"otherIncome", mapped:true });
  // 空分类 → 兜底 + mapped（**不抽空** · B2.4）
  assert.deepEqual(ledger.normalizeCategory("", "expense"), { id:"otherExpense", mapped:true });
});

/* ---------------- 金额（B1.2 ~ B1.4 · F-02-AC-03 / AC-05） ---------------- */

test("金额解析：整数「分」存储，**全程整数运算**（B1.2 · F-02-AC-03：38.5 → 3850 分）", () => {
  assert.deepEqual(ledger.parseAmount("38.5"), { ok:true, fen:3850 });
  assert.deepEqual(ledger.parseAmount("38"), { ok:true, fen:3800 });
  assert.deepEqual(ledger.parseAmount("38.50"), { ok:true, fen:3850 });
  assert.deepEqual(ledger.parseAmount("0.01"), { ok:true, fen:1 });      // 下界
  assert.deepEqual(ledger.parseAmount("9999999.99"), { ok:true, fen:999999999 });  // 上界
  // ⚠️ **浮点那条路会给出 3850.0000000000005** → 断言必须是**精确相等**。
  assert.equal(ledger.parseAmount("0.07").fen, 7);
});

test("金额解析：空 / 非法字符 / 多个小数点 / 超过 2 位小数 → **报错，不静默丢弃**（B1.4 · F-02-AC-04）", () => {
  assert.equal(ledger.parseAmount("").err, ledger.LEDGER_ERR.amountEmpty);
  assert.equal(ledger.parseAmount(null).err, ledger.LEDGER_ERR.amountEmpty);
  assert.equal(ledger.parseAmount("abc").err, ledger.LEDGER_ERR.amountFormat);
  assert.equal(ledger.parseAmount("1.2.3").err, ledger.LEDGER_ERR.amountFormat);   // 第二个小数点
  assert.equal(ledger.parseAmount("38.555").err, ledger.LEDGER_ERR.amountFormat);   // 3 位小数
  assert.equal(ledger.parseAmount("-5").err, ledger.LEDGER_ERR.amountFormat);
  assert.equal(ledger.parseAmount("1e3").err, ledger.LEDGER_ERR.amountFormat);
  assert.equal(ledger.parseAmount("1,288.00").err, ledger.LEDGER_ERR.amountFormat); // 手动录入不接受逗号
  assert.equal(ledger.parseAmount(".").err, ledger.LEDGER_ERR.amountFormat);
});

test("金额范围：0 元与超上限都拒绝（B1.3 · F-02-AC-05：10000000 → 拒）", () => {
  assert.equal(ledger.parseAmount("0").err, ledger.LEDGER_ERR.amountRange);
  assert.equal(ledger.parseAmount("0.00").err, ledger.LEDGER_ERR.amountRange);
  assert.equal(ledger.parseAmount("10000000").err, ledger.LEDGER_ERR.amountRange);
  assert.equal(ledger.parseAmount("0.001").err, ledger.LEDGER_ERR.amountFormat);  // 先判格式再判范围
  assert.equal(ledger.LEDGER_MIN_FEN, 1);
  assert.equal(ledger.LEDGER_MAX_FEN, 999999999);
});

test("金额展示：始终 2 位小数（F-02-AC-03：3850 → 「38.50」，不是「38.5」）", () => {
  assert.equal(ledger.formatFen(3850), "38.50");
  assert.equal(ledger.fenToYuanString(3850), "38.50");
  assert.equal(ledger.formatFen(0), "0.00");
  assert.equal(ledger.formatFen(5), "0.05");
  assert.equal(ledger.formatFen(-500), "-5.00");
  assert.equal(ledger.formatFen(800000), "8000.00");
});

/* ---------------- 日期（B3.x · F-02-AC-08） ---------------- */

test("真实日历日：拒 2 月 30 日 / 非闰年 2 月 29 日 / 非零填充", () => {
  assert.equal(ledger.isRealDate("2026-10-26"), true);
  assert.equal(ledger.isRealDate("2024-02-29"), true);   // 2024 是闰年
  assert.equal(ledger.isRealDate("2026-02-29"), false);  // 2026 不是闰年
  assert.equal(ledger.isRealDate("2026-02-30"), false);
  assert.equal(ledger.isRealDate("2026-13-01"), false);
  assert.equal(ledger.isRealDate("2026-2-1"), false);
  assert.equal(ledger.isRealDate("2026-10-26T00:00:00"), false);
  assert.equal(ledger.isRealDate(""), false);
});

test("日期校验：**未来日期一律拒绝**（B3.3 · F-02-AC-08 → date_future）", () => {
  assert.deepEqual(ledger.validateDate(TODAY, TODAY), { ok:true, date: TODAY });
  assert.deepEqual(ledger.validateDate("2026-10-01", TODAY), { ok:true, date:"2026-10-01" });  // 允许回填
  assert.equal(ledger.validateDate("2026-10-27", TODAY).err, ledger.LEDGER_ERR.dateFuture);
  assert.equal(ledger.validateDate("2026-02-30", TODAY).err, ledger.LEDGER_ERR.dateInvalid);
  assert.equal(ledger.validateDate("", TODAY).err, ledger.LEDGER_ERR.dateInvalid);
});

test("设备本地日期 + 月键 + 月末对齐加月（B3.x）", () => {
  assert.equal(ledger.todayISO(new Date(2026, 9, 26)), "2026-10-26");
  assert.equal(ledger.monthKey("2026-10-26"), "2026-10");
  assert.equal(ledger.monthKey("bogus"), "");
  // 月末对齐：1-31 + 1 月 → 2-28（2026 非闰年）/ 2-29（2024 闰年）
  assert.equal(ledger.addMonthsISO("2026-01-31", 1), "2026-02-28");
  assert.equal(ledger.addMonthsISO("2024-01-31", 1), "2024-02-29");
  assert.equal(ledger.addMonthsISO("2026-03-31", -1), "2026-02-28");
  assert.equal(ledger.addMonthsISO("2026-12-31", 1), "2027-01-31");
  assert.equal(ledger.addMonthsISO("2026-01-15", -1), "2025-12-15");
  assert.equal(ledger.addMonthsISO("bogus", 1), "");
});

/* ---------------- 账目构造与编辑（§6.6 字段表 · B5.3） ---------------- */

test("构造账目：字段齐全且**字段名逐字照抄** §6.6（type/amountFen/categoryId/date/note/source/edited/rawText/createdAt）", () => {
  const e = ledger.makeEntry({
    type:"expense", amountFen:3850, categoryId:"food", date:TODAY,
    note:"午饭", source:"voice", rawText:"昨天午饭三十八块五", now:1700000000000, id:"x1"
  });
  assert.ok(e);
  assert.deepEqual(Object.keys(e).sort(), [
    "amountFen","categoryId","createdAt","date","edited","id","note","rawText","source","type"
  ]);
  assert.equal(e.amountFen, 3850);
  assert.equal(e.categoryId, "food");
  assert.equal(e.source, "voice");
  assert.equal(e.edited, false);
  assert.equal(e.rawText, "昨天午饭三十八块五");
  assert.equal(e.createdAt, 1700000000000);
  assert.equal(e.id, "x1");
});

test("构造账目：缺省 source = manual；集外分类自动落到兜底类；非法入参返回 null（不落脏账目）", () => {
  const e = ledger.makeEntry({ amountFen:100, categoryId:"food", date:TODAY, now:1 });
  assert.equal(e.source, "manual");
  assert.equal(e.id.indexOf("led_"), 0);          // 自动生成 id
  const m = ledger.makeEntry({ amountFen:100, categoryId:"pet", date:TODAY, now:1 });
  assert.equal(m.categoryId, "otherExpense");
  assert.equal(ledger.makeEntry({ amountFen:0, categoryId:"food", date:TODAY }), null);
  assert.equal(ledger.makeEntry({ amountFen:100, categoryId:"food", date:"2026-02-30" }), null);
  assert.equal(ledger.makeEntry({ amountFen:100, categoryId:"food", date:TODAY, note:"a".repeat(51) }), null);
  // 同毫秒连建两条 → id 不撞
  const a = ledger.makeEntry({ amountFen:100, categoryId:"food", date:TODAY, now:9 });
  const b = ledger.makeEntry({ amountFen:100, categoryId:"food", date:TODAY, now:9 });
  assert.notEqual(a.id, b.id);
});

test("编辑账目：**source 保留、edited 置真**，id / createdAt 不变（B5.3 · F-01-AC-05 · F-02-AC-13）", () => {
  const src = {
    id:"e2", type:"expense", amountFen:1200, categoryId:"transport", date:"2026-10-02",
    note:"", source:"voice", edited:false, rawText:"打车十二块", createdAt:200
  };
  const out = ledger.editEntry(src, { amountFen:1500 });
  assert.equal(out.source, "voice");          // **来源保留**（不抹成 manual）
  assert.equal(out.edited, true);             // 已修改标记
  assert.equal(out.amountFen, 1500);
  assert.equal(out.id, "e2");
  assert.equal(out.createdAt, 200);
  // 原对象不被就地改
  assert.equal(src.edited, false);
  assert.equal(src.amountFen, 1200);
  // 改分类 → 集外自动落兜底；改类型 → 分类跟着收支类型校验
  assert.equal(ledger.editEntry(src, { categoryId:"pet" }).categoryId, "otherExpense");
  assert.equal(ledger.editEntry(src, { type:"income", categoryId:"salary" }).categoryId, "salary");
  // patch 里不合法的字段 → 保留原值（不写脏值）
  assert.equal(ledger.editEntry(src, { amountFen:0 }).amountFen, 1200);
  assert.equal(ledger.editEntry(src, { date:"2026-02-30" }).date, "2026-10-02");
  assert.equal(ledger.editEntry(src, { note:"a".repeat(51) }).note, "");
});

test("校验入口：给页面的错误码（金额越界 / 未来日期 / 备注超长 / 集外分类）", () => {
  assert.equal(ledger.validateEntry({ amountFen:0, date:TODAY, categoryId:"food" }).err, ledger.LEDGER_ERR.amountRange);
  assert.equal(ledger.validateEntry({ amountFen:100, date:"2026-10-27", categoryId:"food" }, TODAY).err, ledger.LEDGER_ERR.dateFuture);
  assert.equal(ledger.validateEntry({ amountFen:100, date:TODAY, categoryId:"food", note:"a".repeat(51) }).err, ledger.LEDGER_ERR.noteTooLong);
  assert.equal(ledger.validateEntry({ amountFen:100, date:TODAY, categoryId:"pet" }).err, ledger.LEDGER_ERR.categoryInvalid);
  assert.equal(ledger.validateEntry({ amountFen:100, date:TODAY, categoryId:"food" }).ok, true);
});

/* ---------------- 排序与分组（F01-B3 / F01-B4） ---------------- */

test("列表排序：日期倒序，同日按创建时间倒序（F01-B3）", () => {
  assert.deepEqual(ledger.entryListOrder(ENTRIES()).map(e => e.id), ["e5","e3","e2","e1","e4"]);
});

test("按日期分组：组头有当日支出合计与笔数；今天在最上；跨年用带年份的键（F01-B3 / F01-B4）", () => {
  const g = ledger.groupByDate(ENTRIES(), TODAY);
  assert.deepEqual(g.map(x => x.date), ["2026-10-26","2026-10-05","2026-10-02","2026-09-28"]);
  assert.equal(g[0].key, "today");
  assert.equal(g[0].expenseFen, 700);
  assert.equal(g[0].count, 1);
  assert.equal(g[2].expenseFen, 3850 + 1200);   // 同日两条支出合计
  assert.equal(g[2].count, 2);
  assert.equal(g[2].items[0].id, "e2");         // 同日新的在前
  // 「今天」往后挪一天 → 10-26 那组变成「昨天」
  const y = ledger.groupByDate(ENTRIES(), "2026-10-27");
  assert.equal(y[0].date, "2026-10-26");
  assert.equal(y[0].key, "yesterday");
  assert.equal(ledger.groupByDate(ENTRIES(), "2026-10-26").length, 4);
});

/* ---------------- 汇总与统计（B1.5 · F-05-AC-01 / AC-02 / AC-03） ---------------- */

test("月度汇总：结余 = 收入 − 支出，笔数只算当月（B1.5 · F-05-AC-01）", () => {
  const s = ledger.monthSummary(ENTRIES(), THIS_MONTH);
  assert.equal(s.expenseFen, 3850 + 1200 + 700);      // 5750
  assert.equal(s.incomeFen, 800000);
  assert.equal(s.balanceFen, 800000 - 5750);          // 794250
  assert.equal(s.count, 4);                           // 9 月那条不算
  assert.deepEqual(ledger.monthEntries(ENTRIES(), THIS_MONTH).map(e => e.id), ["e1","e2","e3","e5"]);
  assert.equal(ledger.monthEntries(ENTRIES(), "bogus").length, 0);
});

test("分类占比：**按金额降序**、百分比 1 位小数（F-05-AC-02）", () => {
  const sh = ledger.categoryShare(ENTRIES(), THIS_MONTH);
  assert.deepEqual(sh.map(s => s.categoryId), ["food","transport","daily"]);
  assert.equal(sh[0].amountFen, 3850);
  assert.equal(sh[0].count, 1);
  // 3850/5750 = 66.956…% → 67.0，但尾差由最大项吸收 → 66.9（各项相加仍 = 100.0）
  assert.equal(sh[0].percent, 66.9);
  assert.equal(sh[1].percent, 20.9);
  assert.equal(sh[2].percent, 12.2);
});

test("分类占比：**各项相加 = 100.0**（F-05-AC-03 · 尾差被最大项吸收）", () => {
  const sh = ledger.categoryShare(ENTRIES(), THIS_MONTH);
  const tenths = sh.map(s => Math.round(s.percent * 10));
  assert.equal(tenths.reduce((a, b) => a + b, 0), 1000);          // 整数「十分位」合计恰好 100.0
  const sum = sh.reduce((a, s) => a + s.percent, 0);
  assert.equal(Number(sum.toFixed(1)), 100);                      // 浮点合计四舍五入后 = 100.0
  assert.ok(Math.abs(sum - 100) < 1e-9);
  // 整除比例（50 / 30 / 20）→ 不需要吸收尾差
  const even = ledger.categoryShare([E("a",500,"food"), E("b",300,"transport"), E("c",200,"daily")], THIS_MONTH);
  assert.deepEqual(even.map(s => s.percent), [50, 30, 20]);
  assert.equal(even.reduce((a, s) => a + s.percent, 0), 100);
  // 空账目 → 空数组（页面据此显示空态，不画全 0 环形图 · F-05-AC-10）
  assert.deepEqual(ledger.categoryShare([], THIS_MONTH), []);
});

test("占比**默认只统计支出**（F05-B3），要看收入占比得显式要（F-05-AC-01）", () => {
  const sh = ledger.categoryShare(ENTRIES(), THIS_MONTH);
  assert.equal(sh.some(s => s.categoryId === "salary"), false);
  const inc = ledger.categoryShare(ENTRIES(), THIS_MONTH, "income");
  assert.deepEqual(inc.map(s => s.categoryId), ["salary"]);
  assert.equal(inc[0].percent, 100);
});

test("Top 5 + 「其他（合并 N 类）」桶：桶不是分类、不可下钻（F05-B5 · F-05-AC-14 / AC-15）", () => {
  const rows = ledger.categoryShare([
    E("a",1000,"food"), E("b",900,"transport"), E("c",800,"shopping"), E("d",700,"daily"),
    E("e",600,"housing"), E("f",500,"medical"), E("g",400,"entertainment")
  ], THIS_MONTH);
  const m = ledger.mergeCategoryShare(rows);
  assert.equal(m.top.length, 5);                       // 前 5 类
  assert.deepEqual(m.top.map(x => x.categoryId), ["food","transport","shopping","daily","housing"]);
  assert.equal(m.merged.amountFen, 500 + 400);         // 合并桶的金额
  assert.equal(m.merged.count, 2);                     // 合并了几笔
  assert.equal(m.merged.percent, 18.4);                // 10.2 + 8.2
  assert.deepEqual(m.merged.names, ["medical","entertainment"]);
  assert.equal(m.merged.kind, "merged");               // **不是分类** → 页面据此不给下钻
  assert.equal(m.merged.categoryId, undefined);        // 桶本身**没有**分类 id
  // 桶的占比 + 前 5 类占比 = 100.0
  const total = m.top.reduce((a, s) => a + s.percent, 0) + m.merged.percent;
  assert.equal(Number(total.toFixed(1)), 100);
  // 不足 6 类 → 没有合并桶
  const m2 = ledger.mergeCategoryShare(ledger.categoryShare([E("a",100,"food")], THIS_MONTH));
  assert.equal(m2.top.length, 1);
  assert.equal(m2.merged.amountFen, 0);
  assert.equal(m2.merged.names.length, 0);
});

test("近 6 个月趋势：含当月、按时间升序、无数据月 = 0（F05-B6 · F-05-AC-06）", () => {
  const t = ledger.trendMonths(ENTRIES(), TODAY);
  assert.equal(t.length, 6);
  assert.deepEqual(t.map(x => x.monthKey), ["2026-05","2026-06","2026-07","2026-08","2026-09","2026-10"]);
  assert.deepEqual(t[0], { monthKey:"2026-05", expenseFen:0, incomeFen:0 });   // 无数据月 = 0
  assert.equal(t[4].expenseFen, 2500);      // 9 月那条
  assert.equal(t[5].expenseFen, 5750);      // 10 月支出
  assert.equal(t[5].incomeFen, 800000);     // 10 月收入
});

/* ---------------- AI 抽取层（契约 §4 · F-03 / F-04） ---------------- */

test("抽取提示词：只输出 JSON、抽不到就留空、相对日期不换算、分类只能 16 类（契约 §4.1）", () => {
  const p = ledgerAi.buildExtractPrompt();
  assert.equal(p, ledgerAi.LEDGER_EXTRACT_PROMPT);
  assert.ok(p.indexOf("只输出一个 JSON 对象") >= 0);
  assert.ok(p.indexOf("不要解释") >= 0);
  assert.ok(p.indexOf("绝对不要推测或补全") >= 0);
  assert.ok(p.indexOf("相对日期不要换算") >= 0);
  assert.ok(p.indexOf("expense") >= 0 && p.indexOf("income") >= 0);
  assert.ok(p.indexOf("amount") >= 0 && p.indexOf("category") >= 0 && p.indexOf("date") >= 0 && p.indexOf("note") >= 0);
  // 识图提示词：小票取合计、不是行金额之和（F04-B10）
  const ip = ledgerAi.buildImagePrompt();
  assert.equal(ip, ledgerAi.LEDGER_IMAGE_PROMPT);
  assert.ok(ip.indexOf("合计") >= 0);
  assert.ok(ip.indexOf("kind") >= 0);
  assert.ok(ip.indexOf("merchant") >= 0);
});

test("抽取提示词里的 16 个分类名必须与 i18n 的 `cat` **逐字一致**（防两处各维护一份）", () => {
  const names = Object.keys(ledgerData.cat).map(k => ledgerData.cat[k]);
  assert.equal(names.length, 16);
  for (const p of [ledgerAi.LEDGER_EXTRACT_PROMPT, ledgerAi.LEDGER_IMAGE_PROMPT]){
    for (const n of names) assert.ok(p.indexOf(n) >= 0, "提示词里必须出现分类名「" + n + "」");
  }
});

test("语音抽取归一化：金额 / 分类 / 日期 / 备注都落到字段里（契约 §4.2）", () => {
  const r = ledgerAi.parseExtract({
    type:"expense", amount:"38.50", category:"餐饮", date:"2026-10-24", note:"午饭"
  }, TODAY, "昨天午饭三十八块五");
  assert.equal(r.type, "expense");
  assert.equal(r.amountFen, 3850);
  assert.equal(r.categoryId, "food");
  assert.equal(r.categoryMapped, false);
  assert.equal(r.date, "2026-10-24");
  assert.equal(r.note, "午饭");
  assert.equal(r.rawText, "昨天午饭三十八块五");
  assert.deepEqual(r.reasons, []);
});

test("语音抽取：**集外分类 → 兜底类 + 显式说明**（B2.7 · F-03-AC-10）", () => {
  const r = ledgerAi.parseExtract({ type:"expense", amount:"50", category:"宠物" }, TODAY, "");
  assert.equal(r.categoryId, "otherExpense");
  assert.equal(r.categoryMapped, true);
  assert.ok(r.reasons.some(x => x.field === "category" && x.code === "category_mapped"));
});

test("语音抽取：**未来日期丢弃留空 + 说明**（B3.4 · F-03-AC-11）", () => {
  const r = ledgerAi.parseExtract({ type:"expense", amount:"50", date:"2026-10-30" }, TODAY, "明天");
  assert.equal(r.date, "");
  assert.ok(r.reasons.some(x => x.field === "date" && x.code === "date_future"));
});

test("语音抽取：**金额抽不准 → 留空 + 说明**，不许填错值（契约 §4.2 · F-03-AC-09）", () => {
  const r = ledgerAi.parseExtract({ type:"expense", amount:"很多钱", category:"餐饮" }, TODAY, "");
  assert.equal(r.amountFen, 0);
  assert.ok(r.reasons.some(x => x.field === "amount"));
  // 没给金额 → 也是留空 + 说明
  const r2 = ledgerAi.parseExtract({ type:"expense", category:"餐饮" }, TODAY, "");
  assert.equal(r2.amountFen, 0);
  assert.ok(r2.reasons.some(x => x.field === "amount" && x.code === "amount_empty"));
  // 坏结构 → 不得抛异常，字段全留空
  const r3 = ledgerAi.parseExtract("not json", TODAY, "");
  assert.equal(r3.amountFen, 0);
  assert.equal(r3.date, "");
});

test("语音抽取：**相对日期由客户端按设备本地日期算**（B3.3 · F-03-B12）", () => {
  const r = ledgerAi.parseExtract({ type:"expense", amount:"50" }, TODAY, "昨天买了点东西");
  assert.equal(r.date, YESTERDAY);
  // 模型自己换算成了未来日期 → 照样丢弃
  const r2 = ledgerAi.parseExtract({ type:"expense", amount:"50", date:"2027-01-01" }, TODAY, "");
  assert.equal(r2.date, "");
});

test("识图抽取：**千分位金额清洗** → 128800 分（F-04-AC-04）+ 商户带出备注（F-04-AC-07）+ kind（F-04-AC-14）", () => {
  const r = ledgerAi.parseImageExtract({
    kind:"receipt", type:"expense", amount:"1,288.00", merchant:"盒马鲜生", date:"2026-10-24"
  }, TODAY, "");
  assert.equal(r.amountFen, 128800);
  assert.equal(r.note, "盒马鲜生");
  assert.equal(r.kind, "receipt");
  assert.equal(r.date, "2026-10-24");
  // ⚠️ **人民币符号也要去掉**（F04-B5）→ 否则整条金额判成格式错 → 金额留空。
  assert.equal(ledgerAi.parseImageExtract({ amount:"¥1,288.00" }, TODAY, "").amountFen, 128800);
  assert.equal(ledgerAi.parseImageExtract({ amount:"1288元" }, TODAY, "").amountFen, 128800);
  assert.equal(ledgerAi.parseImageExtract({ amount:"１２８８．００" }, TODAY, "").amountFen, 128800);
  // 风景照 → kind = unknown 且**不编金额**（F-04-AC-12）
  const r2 = ledgerAi.parseImageExtract({ kind:"unknown" }, TODAY, "一张风景照");
  assert.equal(r2.kind, "unknown");
  assert.equal(r2.amountFen, 0);
  // kind 不在闭集里 → unknown
  assert.equal(ledgerAi.parseImageExtract({ kind:"whatever" }, TODAY, "").kind, "unknown");
});

test("规则兜底：中文口语 → 金额 / 日期 / 分类 / 备注（F-03-B6 · F-03-B14）", () => {
  // 「昨天买花五十块」→ 50 元 / 昨天 / 购物 / 备注「买花」
  const a = ledgerAi.ruleFallback("昨天买花五十块", TODAY);
  assert.equal(a.amountFen, 5000);
  assert.equal(a.date, YESTERDAY);
  assert.equal(a.categoryId, "shopping");
  assert.equal(a.note, "买花");
  // 「打车二十三块五」→ 23.5 元（口语「块五」= 5 毛）
  const b = ledgerAi.ruleFallback("打车二十三块五", TODAY);
  assert.equal(b.amountFen, 2350);
  assert.equal(b.categoryId, "transport");
  // 「今天发工资八千」→ 收入 / 8000 元 / 工资
  const c = ledgerAi.ruleFallback("今天发工资八千", TODAY);
  assert.equal(c.type, "income");
  assert.equal(c.amountFen, 800000);
  assert.equal(c.categoryId, "salary");
  assert.equal(c.date, TODAY);
  // 抽不准就留空：什么都没有的句子 → 金额 0、日期空、分类落兜底
  const d = ledgerAi.ruleFallback("随便说点什么", TODAY);
  assert.equal(d.amountFen, 0);
  assert.equal(d.date, "");
  assert.equal(d.categoryId, "otherExpense");
  assert.equal(d.categoryMapped, true);
});

test("规则兜底：**未来日期丢弃留空 + 说明**（B3.4）", () => {
  const r = ledgerAi.ruleFallback("明天买菜三十块", TODAY);
  assert.equal(r.date, "");
  assert.equal(r.amountFen, 3000);
  assert.ok(r.reasons.some(x => x.field === "date" && x.code === "date_future"));
});

/* ---------------- 空数据与边界（页面空态的口径） ---------------- */

test("空账目：分组 / 汇总 / 占比 / 趋势都不得炸（页面据此显示空态 · F-01-AC-02 / F-05-AC-10）", () => {
  assert.deepEqual(ledger.entryListOrder([]), []);
  assert.deepEqual(ledger.groupByDate([], TODAY), []);
  assert.deepEqual(ledger.monthEntries([], THIS_MONTH), []);
  assert.deepEqual(ledger.monthSummary([], THIS_MONTH), { expenseFen:0, incomeFen:0, balanceFen:0, count:0 });
  assert.deepEqual(ledger.categoryShare([], THIS_MONTH), []);
  const m = ledger.mergeCategoryShare([]);
  assert.deepEqual(m.top, []);
  assert.equal(m.merged.amountFen, 0);
  assert.equal(m.merged.count, 0);
  assert.deepEqual(m.merged.names, []);
  // 趋势：**即使没有账目**也要给出 6 个月（页面画空柱）
  const t = ledger.trendMonths([], TODAY);
  assert.equal(t.length, 6);
  assert.deepEqual(t.map(x => x.expenseFen), [0,0,0,0,0,0]);
  assert.equal(ledger.trendMonths([], "bogus").length, 0);
});

test("收入账目：类型是 income、兜底类也不同（**收入/支出两套分类不混用** · B2.1）", () => {
  const e = ledger.makeEntry({ type:"income", amountFen:800000, categoryId:"food", date:TODAY });
  assert.equal(e.type, "income");
  assert.equal(e.categoryId, "otherIncome");     // 支出类用在收入上 → 落收入的兜底类
  assert.equal(ledger.defaultCategoryId("income"), "otherIncome");
  // 解析时也按收支类型选兜底类
  const r = ledgerAi.parseExtract({ type:"income", amount:"8000" }, TODAY, "");
  assert.equal(r.type, "income");
  assert.equal(r.amountFen, 800000);
  assert.equal(r.categoryId, "otherIncome");
  assert.equal(r.categoryMapped, true);
});

/* ---------------- 埋点枚举（契约 §9 的闭集） ---------------- */

test("埋点枚举与契约 §9 的闭集**逐字一致**（页面照抄它上报 → 不会被白名单丢弃）", () => {
  assert.deepEqual(
    Object.keys(ledgerAi.LEDGER_RESULT).map(k => ledgerAi.LEDGER_RESULT[k]).sort(),
    ["empty","error","fallback","ok"]
  );
  assert.deepEqual(
    Object.keys(ledgerAi.LEDGER_KIND).map(k => ledgerAi.LEDGER_KIND[k]).sort(),
    ["receipt","screenshot","unknown"]
  );
});

/* ---------------- i18n 与纪律守卫 ---------------- */

test("i18n 命名空间：分类名齐全（16 个）、错误码齐全、无「台账」、无评价性措辞（契约 §7.1）", () => {
  const ids = ledger.LEDGER_CATEGORIES.map(c => c.id).sort();
  assert.deepEqual(Object.keys(ledgerData.cat).sort(), ids);
  // 错误码与 L1 的 LEDGER_ERR 逐字对应
  const errKeys = Object.keys(ledgerData.err).sort();
  const errVals = Object.keys(ledger.LEDGER_ERR).map(k => ledger.LEDGER_ERR[k]).sort();
  assert.deepEqual(errKeys, errVals);
  // 「台账」禁用（DoD 95）
  const vals = [];
  (function walk(o){
    for (const k in o){
      const v = o[k];
      if (typeof v === "string") vals.push(v);
      else if (v && typeof v === "object") walk(v);
    }
  })(ledgerData);
  for (const v of vals) assert.equal(v.indexOf("台账"), -1, "文案里不得出现「台账」：" + v);
  // 评价性措辞禁用（F-05-AC-12）
  for (const v of vals){
    for (const bad of ["超支","花费过多","花太多","过度消费"]){
      assert.equal(v.indexOf(bad), -1, "文案「" + v + "」含评价性表述「" + bad + "」");
    }
  }
  // 「其他（合并 N 类）」与兜底分类「其他支出」**不同名**（F-05-AC-15）
  assert.notEqual(ledgerData.stats.mergedLabel, ledgerData.cat.otherExpense);
  assert.ok(ledgerData.stats.mergedLabel.indexOf("合并") >= 0);
});

test("i18n 词表：分类别名的值必须都是 16 类里的 id（防写错 id → 静默归兜底）", () => {
  const alias = ledgerData.word.catAlias;
  const ids = ledger.LEDGER_CATEGORIES.map(c => c.id);
  for (const w in alias){
    assert.ok(ids.indexOf(alias[w]) >= 0, "别名「" + w + "」指向了不存在的分类 id：" + alias[w]);
  }
  assert.ok(Object.keys(alias).length >= 40);
  // 相对日期词齐全
  for (const k of ["today","yesterday","dayBefore","tomorrow"]) assert.ok(ledgerData.word.dateWord[k]);
});

test("L1 纪律守卫：`utils/ledger.js` **零中文、零 wx、零 require**（契约 §0.2.3）", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "utils", "ledger.js"), "utf8");
  // 剥注释后再扫（注释里的中文不算；判据口径与第四闸一致）
  const stripped = src.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
  const literals = [];
  for (const m of stripped.matchAll(/"([^"\\]*)"/g)) literals.push(m[1]);
  for (const m of stripped.matchAll(/'([^'\\]*)'/g)) literals.push(m[1]);
  for (const s of literals){
    assert.equal(/[一-龥]/.test(s), false, "L1 的字符串字面量里不得出现中文：" + s);
  }
  assert.equal(/\bwx\./.test(stripped), false);
  assert.equal(/\brequire\s*\(/.test(stripped), false);
});

test("选图失败分类：取消静默 / 权限被拒给去设置 / 其他失败给原因（F-04 异常表 · LP-02 · D-165）", () => {
  // 期望值按 F-04 异常表「用户拒绝相册/相机权限 → 提示 + 去设置」与「取消 = 什么都不做」手写
  assert.equal(ledger.classifyPickFail({ errMsg: "chooseMedia:fail cancel" }), "cancel");
  assert.equal(ledger.classifyPickFail({ errMsg: "chooseMedia:fail auth deny" }), "denied");
  assert.equal(ledger.classifyPickFail({ errMsg: "chooseMedia:fail auth denied" }), "denied");
  assert.equal(ledger.classifyPickFail({ errMsg: "chooseMedia:fail system permission denied" }), "denied");
  assert.equal(ledger.classifyPickFail({ errMsg: "chooseMedia:fail privacy permission is not authorized" }), "denied");
  assert.equal(ledger.classifyPickFail({ errMsg: "chooseMedia:fail internal error" }), "other");
  // 拿不到 errMsg → 按取消处理（不误报）
  assert.equal(ledger.classifyPickFail(undefined), "cancel");
  assert.equal(ledger.classifyPickFail({}), "cancel");
});

test("AI 层纪律守卫：`utils/ledger-ai.js` 的中文**只有抽取提示词**，且**不发网络请求**（契约 §0.2.2）", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "utils", "ledger-ai.js"), "utf8");
  const stripped = src.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
  const literals = [];
  for (const m of stripped.matchAll(/"([^"\\]*)"/g)) literals.push(m[1]);
  for (const m of stripped.matchAll(/'([^'\\]*)'/g)) literals.push(m[1]);
  const cjk = literals.filter(s => /[一-龥]/.test(s));
  assert.ok(cjk.length > 0, "必须有两段抽取提示词（中文机器指令）");
  for (const s of cjk){
    const inPrompt = (ledgerAi.LEDGER_EXTRACT_PROMPT.indexOf(s) >= 0) || (ledgerAi.LEDGER_IMAGE_PROMPT.indexOf(s) >= 0);
    assert.equal(inPrompt, true, "ledger-ai.js 里的中文必须**只**出现在抽取提示词里：" + s);
  }
  assert.equal(stripped.indexOf("wx.request"), -1);
  assert.equal(stripped.indexOf("wx.uploadFile"), -1);
});
