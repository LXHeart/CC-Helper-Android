/**
 * 百宝箱 L1 单测（`utils/kit.js` —— 纯逻辑层）
 * ============================================================================
 * ⚠️ **期望值一律独立手算**，不「跑一遍实现再抄它的输出」——
 *    那样实现错了断言也跟着错，变成**恒真的假绿**。
 * ⚠️ **改 `utils/kit.js` 的算法后必须重跑**：`node --test` 跑 `miniprogram/tests` 下全部测试
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const kit = require("../utils/kit.js");

/* ---------------- 目录表 ---------------- */

test("目录项 12 个（v1.0 的 10 个 + 二期第一批 2 个），二维码是占位（visible but not clickable）", () => {
  assert.equal(kit.KIT_ITEMS.length, 12);
  assert.equal(kit.findItem("qr").status, "planned");
  assert.equal(kit.findItem("qr").route, "");
  assert.equal(kit.findItem("nope"), null);
  assert.equal(new Set(kit.KIT_ITEMS.map(function(i){ return i.id; })).size, 12);
});

test("目录项 ≠ 工具注册项：百宝箱的工具描述独立导出，且**不可设为默认**", () => {
  assert.equal(kit.TOOL.id, "kit");
  assert.equal(kit.TOOL.status, "live");
  assert.equal(kit.TOOL.defaultable, false);
  assert.equal(kit.TOOL.page, "/pages/kit/index");
  // ⚠️ 目录项**不得**出现在工具注册表里（KIT-B1）→ core.TOOLS 仍是 3 个。
  const core = require("../utils/core.js");
  assert.equal(core.TOOLS.length, 3);
  assert.equal(core.findTool("kit"), null);
});

test("分类：图片 3 项 / 拼图 2 项 / 计算 6 项 / 其他 1 项", () => {
  assert.equal(kit.itemsOfCat("image").length, 3);
  assert.equal(kit.itemsOfCat("collage").length, 2);
  assert.equal(kit.itemsOfCat("calc").length, 6);
  assert.equal(kit.itemsOfCat("other").length, 1);
  assert.deepEqual(kit.CATS, ["image", "collage", "calc", "other"]);
});

/* ---------------- 搜索 / 推荐 ---------------- */

/** 页面注入文案后的目录项（模拟页面层行为）。 */
function fakeList(){
  return kit.KIT_ITEMS.map(function(it){
    return { id: it.id, cat: it.cat, status: it.status, name: it.id, desc: it.id, kw: ["kw_" + it.id] };
  });
}

test("搜索：名称 / 说明 / 关键词三处命中即算命中；不区分大小写", () => {
  const list = fakeList();
  assert.equal(kit.searchItems(list, "compress", "all").length, 1);
  assert.equal(kit.searchItems(list, "COMPRESS", "all").length, 1);
  assert.equal(kit.searchItems(list, "kw_grid", "all").length, 1);
  assert.equal(kit.searchItems(list, "zzz", "all").length, 0);
  assert.equal(kit.searchItems(list, "", "all").length, 12);
  assert.equal(kit.searchItems(list, "", "calc").length, 6);
});

test("推荐区：只推已上线的（占位项不该出现在推荐位），最多 n 条", () => {
  const list = fakeList();
  const recs = kit.recommendedItems(list, 6);
  assert.equal(recs.length, 6);
  assert.equal(recs.filter(function(i){ return i.status !== "live"; }).length, 0);
  assert.equal(kit.recommendedItems(list, 3).length, 3);
});

/* ---------------- 单位换算 ---------------- */

test("单位换算：只做同类单位互换（独立手算）", () => {
  assert.equal(kit.convert(1, "length", "m", "cm"), 100);
  assert.equal(kit.convert(1, "length", "km", "m"), 1000);
  assert.equal(kit.convert(1, "weight", "kg", "jin"), 2);
  assert.equal(kit.convert(1, "weight", "jin", "g"), 500);
  assert.equal(kit.convert(1, "area", "m2", "mu"), 0.0015);
  assert.equal(kit.convert(1, "volume", "l", "ml"), 1000);
  assert.equal(kit.convert(1, "storage", "mb", "kb"), 1024);
  assert.equal(kit.convert(1, "time", "h", "min"), 60);
  assert.equal(kit.convert(1, "time", "h", "s"), 3600);
  assert.equal(kit.convert(1, "length", "m", "kg"), null);   // 跨类不可换算
  assert.equal(kit.convert("abc", "length", "m", "cm"), null);
});

test("温度：摄氏 / 华氏 / 开尔文（不是倍率，单独算）", () => {
  assert.equal(kit.convertTemp(100, "c", "f"), 212);
  assert.equal(kit.convertTemp(32, "f", "c"), 0);
  assert.equal(kit.convertTemp(0, "c", "k"), 273.15);
  assert.equal(Math.round(kit.convertTemp(36.6, "c", "f") * 100) / 100, 97.88);
});

test("数字展示：去尾零、默认 4 位、温度 1 位", () => {
  assert.equal(kit.fmtNum(0.5), "0.5");
  assert.equal(kit.fmtNum(1 / 3), "0.3333");
  assert.equal(kit.fmtNum(100), "100");
  assert.equal(kit.fmtTemp(36.6), "36.6");
});

/* ---------------- BMI（WS/T 428-2013）---------------- */

test("BMI：70kg/175cm ≈ 22.86；85kg/170cm ≈ 29.41", () => {
  assert.ok(Math.abs(kit.calcBMI(70, 175) - 22.857142857) < 1e-6);
  assert.ok(Math.abs(kit.calcBMI(85, 170) - 29.411764706) < 1e-6);
});

test("BMI 分级边界：18.4 / 18.5 / 24.0 / 28.0 各自落在哪一档", () => {
  assert.equal(kit.bmiLevel(18.4).key, "light");
  assert.equal(kit.bmiLevel(18.5).key, "normal");
  assert.equal(kit.bmiLevel(24.0).key, "heavy");
  assert.equal(kit.bmiLevel(27.9).key, "heavy");
  assert.equal(kit.bmiLevel(28.0).key, "obese");
  assert.equal(kit.bmiLevel(NaN), null);
});

test("BMI 越界：身高不在 30–250cm、体重不在 2–300kg → null（不就近取整）", () => {
  assert.equal(kit.calcBMI(70, 20), null);
  assert.equal(kit.calcBMI(70, 0), null);
  assert.equal(kit.calcBMI(70, 251), null);
  assert.equal(kit.calcBMI(70, 30), 70 / 0.09);
  assert.equal(kit.calcBMI(70, 250), 70 / 6.25);
  assert.equal(kit.calcBMI(1, 175), null);
  assert.equal(kit.calcBMI(301, 175), null);
});

/* ---------------- 日期间隔 ---------------- */

test("日期间隔：结束日 − 开始日（不含开始日、含结束日）", () => {
  assert.equal(kit.dateDiff("2026-10-01", "2026-10-08").days, 7);
  assert.equal(kit.dateDiff("2026-10-01", "2026-10-01").days, 0);
  assert.equal(kit.dateDiff("2026-10-08", "2026-10-01").days, -7);
  assert.equal(kit.dateDiff("2026-13-01", "2026-10-08"), null);
  assert.equal(kit.dateDiff("2026-02-30", "2026-10-08"), null);
});

test("工作日：只算周一~周五（2026-10-01 是周四 → 10/2~10/8 含 5 个工作日）", () => {
  assert.equal(kit.dateDiff("2026-10-01", "2026-10-08").workdays, 5);
  assert.equal(kit.dateDiff("2026-10-01", "2026-10-01").workdays, 0);
  assert.equal(kit.dateDiff("2026-10-08", "2026-10-01").workdays, 0);
});

test("距今天数 / 生日倒计时：跨年自动处理", () => {
  assert.equal(kit.daysFromToday("2026-10-25", "2026-12-31"), 67);
  assert.equal(kit.daysToBirthday("2026-10-25", "2026-12-31"), 67);
  assert.equal(kit.daysToBirthday("2026-10-25", "2026-10-01"), 341);   // 已过 → 跨年
  assert.equal(kit.daysToBirthday("2026-10-25", "2026-10-25"), 0);
});

/* ---------------- 选择困难 ---------------- */

test("选择困难：同种子同结果；候选去重；换一个 = 种子+1", () => {
  const a = kit.pickBySeed(["甲", "乙", "丙"], "seed-1");
  const b = kit.pickBySeed(["甲", "乙", "丙"], "seed-1");
  assert.equal(a.item, b.item);
  assert.equal(a.index, b.index);
  assert.equal(kit.pickBySeed(["甲", "甲", "乙"], "s").total, 2);
  assert.equal(kit.pickBySeed([], "s"), null);
  assert.equal(kit.nextSeed(5), 6);
  assert.ok(a.index >= 0 && a.index < 3 && a.item === ["甲", "乙", "丙"][a.index]);
});

test("换种子必须换得出不同结果（退化哈希会挂；这条**不能**写成恒真）", () => {
  const set = new Set();
  for (let s = 1; s <= 100; s++) set.add(kit.pickBySeed(["甲","乙","丙","丁","戊","己","庚","辛","壬","癸"], "seed-" + s).item);
  assert.ok(set.size >= 2, "100 个种子只出了 " + set.size + " 种结果");
});

/* ---------------- 图片几何 ---------------- */

test("降采样：长边 > 4096 等比缩小；小图不缩", () => {
  assert.equal(kit.fitWithin(8000, 6000, kit.MAX_SIDE).w, 4096);
  assert.equal(kit.fitWithin(8000, 6000, kit.MAX_SIDE).h, 3072);
  assert.equal(kit.fitWithin(800, 600, kit.MAX_SIDE).shrunk, false);
  assert.equal(kit.fitWithin(800, 600, kit.MAX_SIDE).w, 800);
  assert.equal(kit.fitWithin(0, 600, kit.MAX_SIDE), null);
});

test("切图：9 格、面积守恒、余数像素分给靠前的格子、序号连续", () => {
  const g = kit.splitGrid(100, 101, 3);
  assert.equal(g.length, 9);
  assert.equal(g.reduce(function(s, c){ return s + c.w * c.h; }, 0), 100 * 101);
  assert.equal(g[0].x, 0);
  assert.equal(g[0].y, 0);
  assert.equal(g.map(function(c){ return c.index; }).join(","), "1,2,3,4,5,6,7,8,9");
  // 100 / 3 = 33 余 1 → 前 1 格 34 列；101 / 3 = 33 余 2 → 前 2 行 34 高
  assert.equal(g[0].w, 34);
  assert.equal(g[1].w, 33);
  assert.equal(g[0].h, 34);
  assert.equal(g[3].h, 34);
  assert.equal(g[6].h, 33);
});

test("拼接：统一宽度 + 间距；总高超上限标记 overflow", () => {
  const sp = kit.stitchPlan([{ w:100, h:200 }, { w:100, h:100 }], { gap:10 });
  assert.equal(sp.width, 100);
  assert.equal(sp.totalHeight, 310);
  assert.equal(sp.parts[1].top, 210);
  assert.equal(sp.overflow, false);
  assert.equal(kit.stitchPlan([{ w:100, h:9000 }], { gap:0 }).overflow, true);
  assert.equal(kit.stitchPlan([], { gap:0 }), null);
});

test("常用尺寸预设：4 档，数值固定（改了就等于改了规格）", () => {
  assert.equal(kit.findPreset("p1").w, 295);
  assert.equal(kit.findPreset("p1").h, 413);
  assert.equal(kit.findPreset("p2").w, 413);
  assert.equal(kit.findPreset("wall").h, 2532);
  assert.equal(kit.findPreset("nope"), null);
  assert.equal(kit.SIZE_PRESETS.length, 4);
});

test("压缩策略：最多 5 次迭代；非法目标返回 null", () => {
  assert.equal(kit.squeezePlan(200).maxTries, 5);
  assert.equal(kit.squeezePlan(200).steps.length, 5);
  assert.equal(kit.squeezePlan(0), null);
  assert.equal(kit.squeezePlan("abc"), null);
});

test("输出格式闭集：jpg / png / webp", () => {
  assert.equal(kit.isOutputFormat("jpg"), true);
  assert.equal(kit.isOutputFormat("webp"), true);
  assert.equal(kit.isOutputFormat("gif"), false);
});

/* ---------------- 房贷（二期第一批 · r41） ----------------
 * ⚠️ 期望值一律**独立手算**，不抄实现输出：
 *   - 等额本息：M = P·i·(1+i)^n / ((1+i)^n − 1)，(1.01)^12 = 1.1268250301319698（可查表）
 *   - 等额本金：每月本金 = P/n，利息按剩余本金算 → 逐月递减
 */

test("房贷：0% 利率退化成 P/n（等额本息不除零、不出 NaN）", () => {
  const p = kit.mortgagePlan({ principal: 120000, years: 10, annualRate: 0, method: "equal" });
  assert.equal(p.months, 120);
  assert.equal(p.first, 1000);        // 120000 ÷ 120
  assert.equal(p.last, 1000);
  assert.equal(p.totalPay, 120000);
  assert.equal(p.totalInterest, 0);
});

test("房贷：等额本息的封闭解（手算 P=1000、i=1%、n=12 → 月供 88.8487887）", () => {
  // 手算：M = 1000 × 0.01 × 1.12682503013 / 0.12682503013 = 88.84878868
  const p = kit.mortgagePlan({ principal: 1000, years: 1, annualRate: 12, method: "equal" });
  assert.equal(p.months, 12);
  assert.ok(Math.abs(p.first - 88.8487887) < 1e-6, "月供实得 " + p.first);
});

test("房贷：等额本金逐月递减，总利息可手算（1200/1年/12% → 总利息 78 元）", () => {
  // 手算：每月本金 100；第 k 期利息 = (1200 − 100(k−1)) × 1% = 13−k
  //       → 12,11,…,1（和 = 78）；末期剩 100 → 利息 1 → 还款 101
  const p = kit.mortgagePlan({ principal: 1200, years: 1, annualRate: 12, method: "principal" });
  assert.equal(p.months, 12);
  assert.equal(p.first, 112);         // 100 + 12
  assert.equal(p.last, 101);          // 100 + 1
  assert.equal(p.totalInterest, 78);
  assert.equal(p.totalPay, 1278);     // 1200 + 78
  // 逐月递减
  for (let k = 1; k < p.schedule.length; k++){
    assert.ok(p.schedule[k].pay < p.schedule[k - 1].pay, "第 " + (k + 1) + " 期应低于上一期");
  }
});

test("房贷：末期一次结清尾差 → **期末剩余本金精确为 0**", () => {
  const p = kit.mortgagePlan({ principal: 1000000, years: 30, annualRate: 4.9, method: "equal" });
  assert.equal(p.months, 360);
  // ⚠️ **阈值必须严格（1e-12）** —— 实测：末期不结清时残差是 1e-9~1e-8 量级
  //   （4.77e-8 / 3.51e-9 / 6.80e-9）→ 用 1e-6 的松阈值**照样绿** → 判据不具区分力。
  let remain = 1000000;
  for (const s of p.schedule){ remain -= s.principal; }
  assert.ok(Math.abs(remain) < 1e-12, "期末剩余本金应精确为 0（末期一次结清），实得 " + remain);
  assert.ok(Math.abs(p.totalPay - p.totalInterest - 1000000) < 1e-6, "总还款 − 总利息 应等于本金");
  // 末期与固定月供的差极小（不该让用户看到「最后一期差一大截」）
  assert.ok(Math.abs(p.last - p.first) < 0.01, "末期与固定月供的差应极小，实得 " + (p.last - p.first));
  // 等额本息：前 n−1 期月供**逐字相等**
  for (let k = 1; k < p.schedule.length - 1; k++){
    assert.equal(p.schedule[k].pay, p.schedule[0].pay, "等额本息前 n−1 期月供应固定");
  }
});

test("房贷：同样条件下，等额本金的总利息**小于**等额本息", () => {
  const o = { principal: 1000000, years: 30, annualRate: 4.9 };
  const eq = kit.mortgagePlan(Object.assign({}, o, { method: "equal" }));
  const pr = kit.mortgagePlan(Object.assign({}, o, { method: "principal" }));
  assert.ok(pr.totalInterest < eq.totalInterest,
    "等额本金提前还本金 → 总利息应更少：" + pr.totalInterest + " vs " + eq.totalInterest);
});

test("房贷：还款方式认默认值（未知值当等额本息）", () => {
  assert.equal(kit.mortgagePlan({ principal: 1000000, years: 30, annualRate: 3.5 }).method, "equal");
  assert.equal(kit.mortgagePlan({ principal: 1000000, years: 30, annualRate: 3.5, method: "乱填" }).method, "equal");
});

/* ---------------- 复利定投（二期第一批 · r41） ---------------- */

test("定投：0 利率终值 = 月投 × 期数（无收益也无损耗）", () => {
  const p = kit.investPlan({ monthly: 1000, years: 10, annualRate: 0 });
  assert.equal(p.months, 120);
  assert.equal(p.future, 120000);
  assert.equal(p.principal, 120000);
  assert.equal(p.interest, 0);
  assert.equal(p.yearly.length, 10);
  assert.equal(p.yearly[9].value, 120000);
  assert.equal(p.yearly[9].contributed, 120000);
});

test("定投：用**几何月率**而不是 r/12 线性近似（12%/1年 → 12646.4979）", () => {
  // 手算：(1.12)^(1/12) − 1 = 0.0094887929 → 系数 = 0.12 ÷ 0.0094887929 = 12.6464979
  const p = kit.investPlan({ monthly: 1000, years: 1, annualRate: 12 });
  assert.ok(Math.abs(p.future - 12646.4979) < 0.05, "终值实得 " + p.future);
  // 线性近似会系统性高估：((1.01)^12 − 1)/0.01 × 1000 = 12682.5030（高出约 36 元）
  const lin = 1000 * (Math.pow(1.01, 12) - 1) / 0.01;
  assert.ok(p.future < lin - 30, "几何月率的终值应明显低于线性近似，实得 " + p.future + " vs " + lin);
});

test("定投：逐年曲线的分桶正确（累计投入 = 12×月投×年数）", () => {
  const p = kit.investPlan({ monthly: 1000, years: 3, annualRate: 12 });
  assert.equal(p.yearly.length, 3);
  assert.equal(p.yearly[0].contributed, 12000);
  assert.equal(p.yearly[1].contributed, 24000);
  assert.equal(p.yearly[2].contributed, 36000);
  assert.equal(p.yearly[2].value, p.future);     // 最后一年末 = 期末总额
  assert.ok(p.yearly[2].value > p.yearly[1].value, "逐年余额必须递增");
});

test("定投：目标倒推是定投的**反函数**（100万/10年/5% → 约 6478/月）", () => {
  // 手算：i = 1.05^(1/12) − 1 = 0.0040741238
  //   n = 120 个月 → (1+i)^120 = 1.05^10 = 1.6288946268
  //   系数 = (1.6288946268 − 1) ÷ 0.0040741238 = 154.3631613
  //   → 每月需存 = 1,000,000 ÷ 154.3631613 ≈ 6478.23
  const t = kit.investTarget({ target: 1000000, years: 10, annualRate: 5 });
  assert.equal(t.months, 120);
  assert.ok(t.monthly > 6400 && t.monthly < 6600, "每月需存实得 " + t.monthly);
  // 反函数自洽：按这个月投回去，终值应回到 100 万
  const back = kit.investPlan({ monthly: t.monthly, years: 10, annualRate: 5 });
  assert.ok(Math.abs(back.future - 1000000) < 1e-6, "倒推后再算，终值实得 " + back.future);
});

/* ---------------- 两个计算器的共同边界 ---------------- */

test("房贷 / 定投：输入越界一律返回 null（不返回 NaN、不静默算错）", () => {
  assert.equal(kit.mortgagePlan({ principal: 0, years: 30, annualRate: 3.5 }), null);
  assert.equal(kit.mortgagePlan({ principal: -1, years: 30, annualRate: 3.5 }), null);
  assert.equal(kit.mortgagePlan({ principal: 100, years: 0, annualRate: 3.5 }), null);
  assert.equal(kit.mortgagePlan({ principal: 100, years: 51, annualRate: 3.5 }), null);
  assert.equal(kit.mortgagePlan({ principal: 100, years: 30, annualRate: -1 }), null);
  assert.equal(kit.mortgagePlan({ principal: 100, years: 30, annualRate: 31 }), null);
  assert.equal(kit.mortgagePlan({ principal: 100, years: 30, annualRate: "不是数字" }), null);
  assert.equal(kit.mortgagePlan(), null);
  assert.equal(kit.investPlan({ monthly: -1, years: 10, annualRate: 5 }), null);
  assert.equal(kit.investPlan({ monthly: 100, years: 0, annualRate: 5 }), null);
  assert.equal(kit.investPlan({ monthly: 100, years: 61, annualRate: 5 }), null);
  assert.equal(kit.investPlan({ monthly: 100, years: 10, annualRate: 51 }), null);
  assert.equal(kit.investTarget({ target: 0, years: 10, annualRate: 5 }), null);
  assert.equal(kit.investTarget({ target: -1, years: 10, annualRate: 5 }), null);
  assert.equal(kit.investTarget({ target: 100, years: 61, annualRate: 5 }), null);
});

test("房贷 / 定投：输入框来的是**字符串**也要能算（数字串 = 同值数字）", () => {
  assert.deepEqual(
    kit.mortgagePlan({ principal: "1000000", years: "30", annualRate: "3.5", method: "equal" }),
    kit.mortgagePlan({ principal: 1000000, years: 30, annualRate: 3.5, method: "equal" }));
  assert.deepEqual(
    kit.investPlan({ monthly: "1000", years: "20", annualRate: "5" }),
    kit.investPlan({ monthly: 1000, years: 20, annualRate: 5 }));
});

test("定投：每月投 0 块是合法的（结果全 0，不是错）", () => {
  const p = kit.investPlan({ monthly: 0, years: 5, annualRate: 5 });
  assert.ok(p, "投 0 块不该被判非法");
  assert.equal(p.future, 0);
  assert.equal(p.interest, 0);
});

test("输入边界常量已导出（页面要拿它们拼提示文案，不能写死另一套数）", () => {
  assert.equal(kit.MORTGAGE_MIN_YEARS, 1);
  assert.equal(kit.MORTGAGE_MAX_YEARS, 50);
  assert.equal(kit.MORTGAGE_MAX_RATE, 30);
  assert.equal(kit.INVEST_MAX_YEARS, 60);
  assert.equal(kit.INVEST_MAX_RATE, 50);
});

/* ---------------- L1 纪律 ---------------- */

// 剥注释（**行尾双斜杠注释也要剥**）。
// ⚠️ 不能只用「行首双斜杠」的行首正则 —— 行尾注释（代码后面跟的注释）会留下来 →
//   「零中文」断言会把**注释里的中文**当成字面量 → 假红。
// ⚠️ 也不能粗暴地用正则删掉「双斜杠到行尾」（字符串里的双斜杠（如 URL）会被误删 → 假绿）。
// → 这里用一个小的状态机：行注释 / 块注释 / 字符串三种模式。
// （与 tools/minicheck.js 的 stripComments 同思路；那边还多认正则字面量。）
function stripCode(src){
  let out = "", i = 0, mode = null;
  while (i < src.length){
    const c = src[i], c2 = src.substr(i, 2);
    if (mode === null){
      if (c2 === "//"){ mode = "line"; i += 2; continue; }
      if (c2 === "/*"){ mode = "block"; i += 2; continue; }
      if (c === '"' || c === "'" || c === "`"){ mode = c; out += c; i++; continue; }
      out += c; i++; continue;
    }
    if (mode === "line"){ if (c === "\n"){ mode = null; out += c; } i++; continue; }
    if (mode === "block"){ if (c2 === "*/"){ mode = null; i += 2; continue; } i++; continue; }
    if (c === "\\"){ out += src.substr(i, 2); i += 2; continue; }
    if (c === mode) mode = null;
    out += c; i++;
  }
  return out;
}

function kitSource(){
  const fs = require("fs");
  const path = require("path");
  const raw = fs.readFileSync(path.join(__dirname, "..", "utils", "kit.js"), "utf8");
  return stripCode(raw);
}

test("L1 层**零宿主 API**（可裸 require；不碰 document / wx / 定时器）", () => {
  const code = kitSource();
  const BAD = ["document", "window", "localStorage", "wx.", "setTimeout", "setInterval",
               "requestAnimationFrame", "navigator", "fetch", "getElementById"];
  for (const w of BAD){
    assert.ok(code.indexOf(w) < 0, "kit.js 里出现了宿主 API：" + w);
  }
});

test("L1 层**零中文字面量**（用户可见文案一律走 i18n 字典）", () => {
  assert.ok(!/[一-龥]/.test(kitSource()), "kit.js 里出现了中文（展示文案必须走 i18n）");
});
