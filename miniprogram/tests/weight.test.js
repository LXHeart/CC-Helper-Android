/**
 * 瘦了么（体重记录）· L1 单测（`utils/weight.js` —— 纯逻辑层）
 * ============================================================================
 * ⚠️ **期望值一律独立手算**，不「跑一遍实现再抄它的输出」——
 *    那样实现错了断言也跟着错，变成**恒真的假绿**（r51 的 M574 教训）。
 *
 * ⚠️ **每条期望值都标注了它的出处**（PRD §6.x / F-0x-AC-xx），
 *    便于日后规格改动时**逐条对账**，而不是整体重写。
 *
 * ⚠️ 改 `utils/weight.js` 的算法后必须重跑：`node --test "miniprogram/tests/*.test.js"`
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const weight = require("../utils/weight.js");
const core = require("../utils/core.js");
const kit = require("../utils/kit.js");

const TODAY = "2026-10-26";

/** 手搭的 5 条记录（含「同一天 2 条」的场景）。 */
function RECS(){
  return [
    { id:"a", weightG:70000, unit:"kg", date:"2026-10-01", note:"", source:"manual", edited:false, rawText:"", createdAt:100 },
    { id:"b", weightG:69000, unit:"kg", date:"2026-10-10", note:"", source:"manual", edited:false, rawText:"", createdAt:200 },
    { id:"c", weightG:68500, unit:"kg", date:"2026-10-20", note:"", source:"manual", edited:false, rawText:"", createdAt:300 },
    { id:"d", weightG:68000, unit:"kg", date:"2026-10-26", note:"", source:"manual", edited:false, rawText:"", createdAt:400 },
    { id:"e", weightG:67500, unit:"kg", date:"2026-10-26", note:"", source:"voice",  edited:false, rawText:"", createdAt:500 }
  ];
}

/* ---------------- 换算（B1.1 / B1.3） ---------------- */

test("换算：公斤 / 斤 / 磅 → 整数克（手算）", () => {
  // 67.5 kg = 67500 g
  assert.equal(weight.toGrams(67.5, "kg"), 67500);
  // 135 斤 = 135 × 500 g = 67500 g（= 67.5 kg，两条路径必须同值）
  assert.equal(weight.toGrams(135, "jin"), 67500);
  // 148 lb = 148 × 453.59237 = 67131.67076 g → 四舍五入到克 = 67132
  assert.equal(weight.toGrams(148, "lb"), 67132);
  assert.equal(weight.toGrams(148, "lb"), 67132);
  assert.equal(weight.toGrams(10, "kg"), 10000);
  assert.equal(weight.toGrams(500, "kg"), 500000);
  // 不认识的单位 → null
  assert.equal(weight.toGrams(1, "xx"), null);
});

test("与 kit.js 的单位换算**同源**（不是两套真相）", () => {
  // kit.js 的 UNITS.weight：jin.k = 0.5、lb.k = 0.45359237 → 与本模块的 500 g/斤、453.59237 g/lb 一致。
  assert.equal(Math.round(kit.convert(135, "weight", "jin", "g")), weight.toGrams(135, "jin"));
  assert.equal(Math.round(kit.convert(148, "weight", "lb", "g")), weight.toGrams(148, "lb"));
  assert.equal(Math.round(kit.convert(67.5, "weight", "kg", "g")), weight.toGrams(67.5, "kg"));
});

test("展示换算：克 → 公斤 / 斤 / 磅（B1.7 不重算历史，只改展示）", () => {
  assert.equal(weight.fromGrams(67500, "kg"), 67.5);
  assert.equal(weight.fromGrams(67500, "jin"), 135);
  // 67500 g ÷ 453.59237 = 148.812… → 保留 2 位 = 148.81
  assert.equal(weight.fromGrams(67500, "lb"), 148.81);
  assert.equal(weight.fromGrams(67132, "lb"), 148);
});

/* ---------------- 解析与校验（B1.4 / B1.5 / B1.6） ---------------- */

test("输入解析：空 / 非法字符 / 多个小数点都要报错，**不得静默过滤**", () => {
  assert.equal(weight.parseNumber("").code, weight.WT_ERR.EMPTY);
  assert.equal(weight.parseNumber(null).code, weight.WT_ERR.EMPTY);
  assert.equal(weight.parseNumber("abc").code, weight.WT_ERR.CHARS);
  assert.equal(weight.parseNumber("1.2.3").code, weight.WT_ERR.CHARS);
  assert.equal(weight.parseNumber("-5").code, weight.WT_ERR.CHARS);
  assert.equal(weight.parseNumber("67.5").ok, true);
  assert.equal(weight.parseNumber("67.5").decimals, 1);
  assert.equal(weight.parseNumber("67").decimals, 0);
});

test("录入归一化：合法值落到整数克（B1.1 / F-02-AC-03 / AC-04）", () => {
  const a = weight.normalizeWeightInput("67.5", "kg");
  assert.equal(a.ok, true); assert.equal(a.grams, 67500); assert.equal(a.rounded, false);
  const b = weight.normalizeWeightInput("135", "jin");
  assert.equal(b.ok, true); assert.equal(b.grams, 67500); assert.equal(b.unit, "jin");
  assert.equal(b.grams, a.grams);              // 同一重量的两条路径必须同值
});

test("录入归一化：磅按 B1.3 四舍五入到克（F-02-AC-05 = 67132）", () => {
  const r = weight.normalizeWeightInput("148", "lb");
  assert.equal(r.ok, true);
  assert.equal(r.grams, 67132);
  assert.equal(r.rounded, false);               // 无小数输入 → **不触发**取整
});

test("精度取整：**截断**到 0.1 kg（F-02-AC-08：67.55 → 67.5，不是四舍五入的 67.6）", () => {
  const r = weight.normalizeWeightInput("67.55", "kg");
  assert.equal(r.ok, true);
  assert.equal(r.grams, 67500);
  assert.equal(r.value, 67.5);
  assert.equal(r.rounded, true);                // 页面据此提示「已取整」，不静默改写
});

test("区间：10.0 ~ 500.0 kg 含端点，越界拒绝（B1.4 / F-02-AC-06 / AC-07）", () => {
  assert.equal(weight.normalizeWeightInput("10", "kg").ok, true);
  assert.equal(weight.normalizeWeightInput("500", "kg").ok, true);
  assert.equal(weight.normalizeWeightInput("9", "kg").code, weight.WT_ERR.RANGE);
  assert.equal(weight.normalizeWeightInput("600", "kg").code, weight.WT_ERR.RANGE);
  assert.equal(weight.normalizeWeightInput("67.5", "xx").code, weight.WT_ERR.UNIT);
});

test("目标体重：不套记录区间，但 > 0 且 ≤ 500 kg（F05-B3 / F-05-AC-08 / AC-09 / AC-10）", () => {
  // 60 kg 合法（低于记录下限 10 kg 也要能当目标）
  assert.equal(weight.normalizeWeightInput("60", "kg").ok, true);
  assert.equal(weight.WT_TARGET_MAX_G, 500000);
  assert.equal(weight.WT_TARGET_MIN_G, 1);
  // 目标体重的校验是**独立**的一套（不走记录区间）
  assert.equal(weight.validateTarget(60000).ok, true);      // 60 kg → 接受
  assert.equal(weight.validateTarget(5000).ok, true);       // 5 kg → 接受（记录区间不接受，但目标可以）
  assert.equal(weight.validateTarget(0).code, weight.WT_ERR.TARGET);
  assert.equal(weight.validateTarget(600000).code, weight.WT_ERR.TARGET);   // 600 kg → 超上限
  assert.equal(weight.validateTarget(null).code, weight.WT_ERR.TARGET);
});

test("身高：50 ~ 250 cm；**可空**（F-07-AC-05 / F07-Q2）", () => {
  assert.equal(weight.validateHeight(170).ok, true);
  assert.equal(weight.validateHeight(null).ok, true);
  assert.equal(weight.validateHeight(300).code, weight.WT_ERR.HEIGHT);
  assert.equal(weight.validateHeight(49).code, weight.WT_ERR.HEIGHT);
  assert.equal(weight.validateHeight(250).ok, true);
});

/* ---------------- 日期（B2.x） ---------------- */

test("日期校验：未来拒绝、回填允许、非法日历日拒绝（B2.2 / B2.3）", () => {
  assert.equal(weight.validateDate("2026-10-26", TODAY).ok, true);
  assert.equal(weight.validateDate("2026-10-01", TODAY).ok, true);          // 回填历史
  assert.equal(weight.validateDate("2026-10-27", TODAY).code, weight.WT_ERR.FUTURE);
  assert.equal(weight.validateDate("2026-02-30", TODAY).code, weight.WT_ERR.DATE);
  assert.equal(weight.validateDate("2026-13-01", TODAY).code, weight.WT_ERR.DATE);
  assert.equal(weight.validateDate("2026-2-1", TODAY).code, weight.WT_ERR.DATE);
  assert.equal(weight.validateDate("2026-02-29", TODAY).code, weight.WT_ERR.DATE); // 2026 不是闰年
  assert.equal(weight.validateDate("2024-02-29", TODAY).ok, true);            // 2024 是闰年
});

test("相对日期在客户端解析（B2.5 / F-03-AC-06 / AC-08）", () => {
  assert.equal(weight.relativeDate("昨天", TODAY), "2026-10-25");
  assert.equal(weight.relativeDate("前天", TODAY), "2026-10-24");
  assert.equal(weight.relativeDate("明天", TODAY), "2026-10-27");   // 未来 → 由 validateDate 拒
  // 跨 2 月（2026 不是闰年 → 2 月 28 天）：3-1 的前天 = 2-27
  assert.equal(weight.relativeDate("前天", "2026-03-01"), "2026-02-27");
  assert.equal(weight.relativeDate("昨天", "2026-03-01"), "2026-02-28");
  assert.equal(weight.relativeDate("大后天", TODAY), null);
});

/* ---------------- 记录（B3.x） ---------------- */

test("构造记录：字段齐全、source 区分手动/语音（B3.3 / §6.6 字段表）", () => {
  const r = weight.makeRecord({ text:"135", unit:"jin", date:TODAY, today:TODAY, id:"x1", createdAt:9 });
  assert.equal(r.ok, true);
  assert.equal(r.record.weightG, 67500);
  assert.equal(r.record.unit, "jin");
  assert.equal(r.record.date, TODAY);
  assert.equal(r.record.source, "manual");
  assert.equal(r.record.edited, false);
  assert.equal(r.record.note, "");
  assert.equal(r.record.createdAt, 9);
  const v = weight.makeRecord({ text:"67.5", unit:"kg", date:TODAY, today:TODAY, source:"voice" });
  assert.equal(v.record.source, "voice");
});

test("构造记录：越界 / 未来日期 / 超长备注都要拒绝（不落脏数据）", () => {
  assert.equal(weight.makeRecord({ text:"600", unit:"kg", date:TODAY, today:TODAY }).code, weight.WT_ERR.RANGE);
  assert.equal(weight.makeRecord({ text:"67.5", unit:"kg", date:"2026-10-27", today:TODAY }).code, weight.WT_ERR.FUTURE);
  assert.equal(weight.makeRecord({ text:"67.5", unit:"kg", date:TODAY, today:TODAY, note:"a".repeat(51) }).code, weight.WT_ERR.NOTE);
  assert.equal(weight.makeRecord({ text:"67.5", unit:"kg", date:TODAY, today:TODAY, note:"a".repeat(50) }).ok, true);
});

test("编辑：source 保留、edited 置真，且**不改原记录**（B3.4）", () => {
  const src = { id:"e", weightG:67500, unit:"kg", date:TODAY, note:"", source:"voice", edited:false, rawText:"", createdAt:500 };
  const out = weight.editRecord(src, { text:"70", unit:"kg" });
  assert.equal(out.ok, true);
  assert.equal(out.record.source, "voice");     // 来源保留
  assert.equal(out.record.edited, true);        // 已修改标记
  assert.equal(out.record.weightG, 70000);
  assert.equal(src.edited, false);              // 原对象不被就地改
  assert.equal(src.weightG, 67500);
});

/* ---------------- 排序与分组（B3.1 / F06-B1 / F06-B2） ---------------- */

test("排序：趋势口径 = date 升序；列表口径 = 记录时间倒序（B3.1）", () => {
  assert.deepEqual(weight.canonicalOrder(RECS()).map(r => r.id), ["a","b","c","d","e"]);
  assert.deepEqual(weight.listOrder(RECS()).map(r => r.id), ["e","d","c","b","a"]);
});

test("分组：按日期分组、组内倒序，跨年的组必须用带年份的键（F06-B1 / F06-B2 / AC-03）", () => {
  const recs = RECS().concat([
    { id:"x", weightG:70000, unit:"kg", date:"2025-12-31", note:"", source:"manual", edited:false, rawText:"", createdAt:50 },
    { id:"y", weightG:70000, unit:"kg", date:"2027-01-01", note:"", source:"manual", edited:false, rawText:"", createdAt:60 }
  ]);
  const g = weight.groupByDate(recs, TODAY);
  assert.deepEqual(g.map(x => x.date), ["2027-01-01","2026-10-26","2026-10-20","2026-10-10","2026-10-01","2025-12-31"]);
  assert.equal(g[0].key, "dateWithYear");      // 跨年 → 带年份
  assert.equal(g[1].key, "today");
  assert.deepEqual(g[1].items.map(r => r.id), ["e","d"]);   // 组内最新在前
  assert.equal(g[5].key, "dateWithYear");
});

test("今日卡片：今日体重 = 当日最新一条（F01-B1 / F-01-AC-02 / AC-03）", () => {
  const c = weight.todayCard(RECS(), TODAY);
  assert.equal(c.latest.id, "e");               // createdAt 更大 → 今天第 2 次
  assert.equal(c.latest.weightG, 67500);
  assert.equal(c.countToday, 2);
  // 今天没记 → latest 为 null（页面显示「今天还没记」，不冒充今天）
  const c2 = weight.todayCard(RECS().filter(r => r.date !== TODAY), TODAY);
  assert.equal(c2.latest, null);
  assert.equal(c2.countToday, 0);
});

/* ---------------- 统计（B5.x） ---------------- */

test("变化量 Δ = 最近一条 − 上一条；只有 1 条不显示（B5.3 / F-04-AC-02）", () => {
  const d = weight.delta(RECS());
  assert.equal(d.grams, 67500 - 68000);         // 同日两条按 createdAt 定先后 → -500 g = -0.5 kg
  assert.equal(weight.delta(RECS().slice(0,1)), null);
});

test("MA7 = 最近 7 条均值；不足 7 按实际；不足 2 条不显示（B5.4 / F-04-AC-04）", () => {
  // ⚠️ **判别数据必须 > 7 条**（r52 实测教训 · M590 首跑漏网）：
  //   MA7 的口径是「最近 **7** 条」→ 若样本不足 7 条，「最近 7 条」与「全部记录」**结果相同**
  //   → 变异「改成全部记录」照样绿 → 判据**零区分力**。
  //   故本条用 **9 条**记录：最近 7 条均值 = 67000，全部 9 条均值 = 71000（**两个值必须不同**）。
  const nine = [
    { id:"n1", weightG:90000, date:"2026-09-01", createdAt:1 },
    { id:"n2", weightG:80000, date:"2026-09-05", createdAt:2 },
    { id:"n3", weightG:70000, date:"2026-09-10", createdAt:3 },
    { id:"n4", weightG:69000, date:"2026-09-15", createdAt:4 },
    { id:"n5", weightG:68000, date:"2026-09-20", createdAt:5 },
    { id:"n6", weightG:67000, date:"2026-09-25", createdAt:6 },
    { id:"n7", weightG:66000, date:"2026-09-28", createdAt:7 },
    { id:"n8", weightG:65000, date:"2026-09-29", createdAt:8 },
    { id:"n9", weightG:64000, date:"2026-09-30", createdAt:9 }
  ];
  // 最近 7 条 = n3..n9 = (70000+69000+68000+67000+66000+65000+64000) / 7 = 469000 / 7 = 67000
  assert.equal(weight.ma7(nine), 67000);
  // 不足 7 条 → 按实际条数：(70000+69000+68500+68000+67500) / 5 = 343000 / 5 = 68600
  assert.equal(weight.ma7(RECS()), 68600);
  assert.equal(weight.ma7(RECS().slice(0,1)), null);   // 不足 2 条 → 不显示
  assert.equal(weight.ma7(RECS().slice(0,2)), Math.round((70000+69000)/2));
});

test("区间变化 = 最晚 − 最早；只含 1 条时整块不显示（B5.5 / F-04-AC-05）", () => {
  const r = weight.rangeChange(RECS(), 30, TODAY);
  assert.equal(r.grams, 67500 - 70000);         // -2500 g
  assert.equal(r.count, 5);
  assert.equal(weight.rangeChange(RECS().slice(0,1), 30, TODAY), null);
});

test("趋势点：同一天 2 条 → 2 个点；**缺测不补零**（B5.2 / F-04-AC-03 / AC-10）", () => {
  const pts = weight.trendPoints(RECS(), 30, TODAY);
  assert.equal(pts.length, 5);
  assert.deepEqual(pts.map(p => p.date), ["2026-10-01","2026-10-10","2026-10-20","2026-10-26","2026-10-26"]);
  // 两条相隔 40 天的记录 → 只有 2 个点，中间不插值
  const sparse = weight.trendPoints([RECS()[0], RECS()[2]], null, TODAY);
  assert.equal(sparse.length, 2);
});

test("区间窗口：30 天 = 含今天在内的最近 30 个自然日（F04-AC-09 / F01-B4）", () => {
  const in30 = weight.inRange(RECS(), 30, TODAY);
  assert.equal(in30.length, 5);
  // 只留最近 10 天 → 只剩 10-20 与 10-26 两条
  const in10 = weight.inRange(RECS(), 10, TODAY);
  assert.deepEqual(in10.map(r => r.id), ["c","d","e"]);
  assert.equal(weight.inRange(RECS(), null, TODAY).length, 5);   // 全部
});

test("BMI：未设身高整块不出现；数值 = kg ÷ m²（B5.6 / F-04-AC-06 / AC-07）", () => {
  assert.equal(weight.bmi(RECS(), null), null);
  assert.equal(weight.bmi(RECS(), 300), null);        // 身高越界 → 整块不出现
  const b = weight.bmi(RECS(), 170);
  // 67.5 ÷ 1.70² = 67.5 ÷ 2.89 = 23.356… → 23.4
  assert.equal(b.value, 23.4);
  assert.equal(b.band, 1);                           // 18.5 ≤ x < 24
  const tall = weight.bmi(RECS(), 50);
  assert.equal(tall.value, 270);                    // 67.5 ÷ 0.25 = 270
  assert.equal(tall.band, 4);
});

test("坐标轴刻度：必须有刻度且覆盖首尾（B5.8）", () => {
  assert.deepEqual(weight.axisTicks(67500, 70000, 4), [67000, 68000, 69000, 70000]);
  // 全部数据同值 → 上下各扩一格，**至少 2 个刻度**（单刻度画不出线）
  assert.deepEqual(weight.axisTicks(70000, 70000, 4), [69900, 70000, 70100]);
});

test("目标进度：起始值 = 最早一条；达 100% 即止；还差多少（B5.x / F05-AC-03 / AC-04 / AC-14）", () => {
  // 起始 70000 → 当前 67500，目标 60000：(70000−67500)÷(70000−60000) = 25%，还差 7500 g = 7.5 kg
  const p = weight.goalProgress(RECS(), 60000);
  assert.equal(p.percent, 25);
  assert.equal(p.remainingG, 7500);
  assert.equal(p.reached, false);
  // 只有一条 67500 → 起始 = 当前 = 67500 → 0%，还差 7.5 kg（F-05-AC-03）
  const p2 = weight.goalProgress([RECS()[4]], 60000);
  assert.equal(p2.percent, 0);
  assert.equal(p2.remainingG, 7500);
  // 当前 58000 → (70000−58000)÷10000 = 120% → **封顶 100%**，不显示「超出 2 kg」（F-05-AC-04）
  const p3 = weight.goalProgress([RECS()[0], { id:"z", weightG:58000, unit:"kg", date:TODAY, note:"", source:"manual", edited:false, rawText:"", createdAt:600 }], 60000);
  assert.equal(p3.percent, 100);
  assert.equal(p3.reached, true);
  assert.equal(p3.remainingG, 0);
  // 没设目标 → 不显示进度区块（F-05-AC-01）
  assert.equal(weight.goalProgress(RECS(), null), null);
});

test("剩余天数：N ≥ 0；目标日期已过去 → 不显示（F05-AC-06 / AC-07）", () => {
  assert.equal(weight.daysToTarget("2026-11-25", TODAY), 30);
  assert.equal(weight.daysToTarget("2026-10-26", TODAY), 0);
  assert.equal(weight.daysToTarget("2026-10-20", TODAY), null);
  assert.equal(weight.daysToTarget(null, TODAY), null);
});

/* ---------------- 展示（F06-B3 双单位） ---------------- */

test("双单位显示：公斤为主括号里给斤；显示单位是斤则反过来（F06-B3 / F-06-AC-02）", () => {
  const a = weight.formatPair(67500, "kg");
  assert.equal(a.primary.value, 67.5);  assert.equal(a.primary.unit, "kg");
  assert.equal(a.secondary.value, 135); assert.equal(a.secondary.unit, "jin");
  const b = weight.formatPair(67500, "jin");
  assert.equal(b.primary.value, 135);   assert.equal(b.primary.unit, "jin");
  assert.equal(b.secondary.value, 67.5); assert.equal(b.secondary.unit, "kg");
});

/* ---------------- 语音规则兜底（F03-B4 / F03-B9） ---------------- */

test("规则兜底抽取：数值 + 单位；抽不准就留空（F03-B4 / F03-B9 / AC-05 / AC-07）", () => {
  const cn = core.cnToNum;
  assert.deepEqual(weight.extractWeightFallback("今天早上称了 135 斤", cn), { value:135, unit:"jin" });
  assert.deepEqual(weight.extractWeightFallback("六百公斤", cn), { value:600, unit:"kg" });
  assert.deepEqual(weight.extractWeightFallback("148 磅", cn), { value:148, unit:"lb" });
  // 没有单位 → **不猜**（抽不准就留空）
  assert.equal(weight.extractWeightFallback("今天称了 67.5", cn), null);
  assert.equal(weight.extractWeightFallback("今天称了", cn), null);
  assert.equal(weight.extractWeightFallback(null, cn), null);
});

/* ---------------- 转义守卫（r52 实测教训） ---------------- */

test("L1 的中文转义必须与仓库既有字典**逐字相同**（防手写 \\uXXXX 打错码位）", () => {
  // ⚠️ **本轮真踩过的坑**：`\\u78d5` 看起来像「磅」，其实是「磕」（U+78D5）；
  //   仓库既有 i18n 的「磅」是 **U+78C5** → 一旦抄错，语音说「磅」永远抽不出来，
  //   而**单元测如果两边都写错就一起绿** → 只能用**第三方参照**（既有字典）钉死。
  const fs = require("fs");
  const path = require("path");
  const i18n = fs.readFileSync(path.join(__dirname, "..", "i18n", "index.js"), "utf8");
  const unitLine = i18n.split("\n").find(l => l.includes("jin:") && l.includes("lb:"));
  assert.ok(unitLine, "i18n 里必须能找到单位字典行（否则本守卫失效）");
  const jinCh = unitLine.match(/jin:\s*"(.)"/)[1];
  const lbCh = unitLine.match(/lb:\s*"(.)"/)[1];
  const gCh = unitLine.match(/\bg:\s*"(.)"/)[1];
  // ① 用**字典里的字**喂给兜底抽取 → 必须抽得出（证明 L1 找的就是同一个字）
  assert.deepEqual(weight.extractWeightFallback("135 " + jinCh, core.cnToNum), { value:135, unit:"jin" });
  assert.deepEqual(weight.extractWeightFallback("148 " + lbCh, core.cnToNum), { value:148, unit:"lb" });
  assert.deepEqual(weight.extractWeightFallback("50000 " + gCh, core.cnToNum), { value:50000, unit:"g" });
  // ② 「公斤」两字也要对（公斤含斤 → 不对就会把「公斤」认成「斤」，差 2 倍）
  assert.deepEqual(weight.extractWeightFallback("60 公斤", core.cnToNum), { value:60, unit:"kg" });
  // ③ 日期词：码位写死（「天」U+5929 与 i18n 既有「今天」同字）
  assert.equal(weight.relativeDate("今天", "2026-10-26"), "2026-10-26");
  assert.equal(weight.relativeDate("昨天", "2026-10-26"), "2026-10-25");
  assert.equal(weight.relativeDate("前天", "2026-10-26"), "2026-10-24");
  assert.equal(weight.relativeDate("明天", "2026-10-26"), "2026-10-27");
  // ④ 中文数字与 core.js 的 CN_DIGIT 同口径 → 兜底能抽「一百三十五斤」
  assert.deepEqual(weight.extractWeightFallback("一百三十五斤", core.cnToNum), { value:135, unit:"jin" });
});

/* ---------------- 工具设置归一化（r55 · 模块 PRD §6.6 / F-05 / F-07） ---------------- */

test("normSettings：合法设置原样保留（单位/身高/目标/目标日期/首启标记）", () => {
  const s = weight.normSettings({
    unit: "jin", heightCm: 172, targetWeightG: 60000, targetDate: "2026-12-31", onboarded: true
  });
  assert.deepEqual(s, {
    unit: "jin", heightCm: 172, targetWeightG: 60000, targetDate: "2026-12-31", onboarded: true
  });
});

test("normSettings：脏值一律收敛（单位非法 → kg；身高越界 → null；目标非法 → null；日期不真实 → 空）", () => {
  const s = weight.normSettings({
    unit: "g", heightCm: 999, targetWeightG: 0, targetDate: "2026-02-30", onboarded: "yes"
  });
  assert.equal(s.unit, "kg");
  assert.equal(s.heightCm, null);
  assert.equal(s.targetWeightG, null);
  assert.equal(s.targetDate, "");
  assert.equal(s.onboarded, false);
});

test("normSettings：目标体重**不套记录区间**（F05-B3：60 kg 合法；0 与 600 kg 非法）", () => {
  assert.equal(weight.normSettings({ targetWeightG: 60000 }).targetWeightG, 60000);
  assert.equal(weight.normSettings({ targetWeightG: 0 }).targetWeightG, null);
  assert.equal(weight.normSettings({ targetWeightG: 600000 }).targetWeightG, null);
  assert.equal(weight.normSettings({ targetWeightG: 500000 }).targetWeightG, 500000);
});

test("normSettings：目标日期**允许过去**，但必须是**真实日历日**", () => {
  assert.equal(weight.normSettings({ targetDate: "2020-01-01" }).targetDate, "2020-01-01");
  assert.equal(weight.normSettings({ targetDate: "2024-02-29" }).targetDate, "2024-02-29");
  assert.equal(weight.normSettings({ targetDate: "2026-02-29" }).targetDate, "");   // 平年
  assert.equal(weight.normSettings({ targetDate: "2026-13-01" }).targetDate, "");
  assert.equal(weight.normSettings({ targetDate: "不是日期" }).targetDate, "");
});

test("normSettings：空/脏输入 → 出厂设置（**不得抛错**）", () => {
  const empty = weight.normSettings(null);
  assert.deepEqual(empty, {
    unit: "kg", heightCm: null, targetWeightG: null, targetDate: "", onboarded: false
  });
  assert.deepEqual(weight.normSettings(undefined), empty);
  assert.deepEqual(weight.normSettings("脏值"), empty);
  assert.deepEqual(weight.normSettings([]), empty);
});

test("normSettings：每次都返回**新对象**（不得返回共享引用 → 否则改一处污染全局）", () => {
  const a = weight.normSettings({ unit: "lb" });
  const b = weight.normSettings({ unit: "lb" });
  assert.notEqual(a, b);
  a.unit = "kg";
  assert.equal(b.unit, "lb");
});

test("**跨源对账**：L1 的常量与共享层 `core.DEFAULTS.weightSettings` 必须逐项一致（防两份真相漂移）", () => {
  // ⚠️ **为什么必须有这条**：归一化在瘦了么的 L1（`weight.js`），默认形状在共享层（`core.DEFAULTS`）——
  //   两处**各写各的** → 一旦漂移，「出厂设置」与「归一化后的空设置」形状不一致 →
  //   损坏重置的库与正常读盘的库形状不同 → 「恒为 14 键」这条不变量按路径而异。
  const def = core.DEFAULTS.weightSettings;
  assert.ok(def, "core.DEFAULTS 必须有 weightSettings（工具设置的出厂形状）");
  assert.equal(def.unit, weight.WT_UNIT_KG);
  assert.equal(def.heightCm, null);
  assert.equal(def.targetWeightG, null);
  assert.equal(def.targetDate, "");
  assert.equal(def.onboarded, false);
  // 出厂形状必须与「归一化空设置」**逐字相同**
  assert.deepEqual(weight.normSettings(null), JSON.parse(JSON.stringify(def)));
  // 高度/目标的边界常量也必须同源
  assert.equal(weight.WT_HEIGHT_MIN_CM, 50);
  assert.equal(weight.WT_HEIGHT_MAX_CM, 250);
  assert.equal(weight.WT_TARGET_MAX_G, 500000);
});
