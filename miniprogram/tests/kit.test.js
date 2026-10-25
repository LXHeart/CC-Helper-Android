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

test("目录项 10 个，二维码是占位（visible but not clickable）", () => {
  assert.equal(kit.KIT_ITEMS.length, 10);
  assert.equal(kit.findItem("qr").status, "planned");
  assert.equal(kit.findItem("qr").route, "");
  assert.equal(kit.findItem("nope"), null);
  assert.equal(new Set(kit.KIT_ITEMS.map(function(i){ return i.id; })).size, 10);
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

test("分类：图片 3 项 / 拼图 2 项 / 计算 4 项 / 其他 1 项", () => {
  assert.equal(kit.itemsOfCat("image").length, 3);
  assert.equal(kit.itemsOfCat("collage").length, 2);
  assert.equal(kit.itemsOfCat("calc").length, 4);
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
  assert.equal(kit.searchItems(list, "", "all").length, 10);
  assert.equal(kit.searchItems(list, "", "calc").length, 4);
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
