#!/usr/bin/env node
/**
 * 百宝箱 · **原型 ↔ 实现 对拍器**（原型是评审物，实现是交付物 —— 两者必须给出同一结果）
 * ============================================================================
 * 用法：node docs/requirements/kit/tools/kit-cross-check.js
 *
 * ⚠️ **为什么需要它**：本模块有**两份算法实现** ——
 *   - `docs/requirements/kit/prototypes/core.js`（H5 原型，评审时给人看）
 *   - `miniprogram/utils/kit.js`（小程序端，真机跑的）
 *   两份各写一遍 → **迟早漂**（改了一边、忘了另一边 → 评审通过的规格与交付的实现不一致）。
 *   → 这里用**大批量输入对拍**把漂移当场抓出来（r39 实测：463 组全一致）。
 *
 * ⚠️ **对拍口径：表里的「展示名」不算差异** —— 原型侧表里带中文名（`name` / `label`），
 *   而小程序 L1 层**必须零中文**（名字在 `miniprogram/i18n/index.js` 字典里）→
 *   所以对拍时**剥掉展示字段**，只比**结构与数值**。
 *   ⚠️ 若哪天原型侧与实现侧的**键名**（id/cat/route/mode/status）不一致 → 立刻判红。
 *
 * ⚠️ **期望值不是「抄一边的输出」**：两边**各自算**，谁的输出算「错」由本脚本报出来 →
 *   人工判定哪边对 → 两边一起改。
 * ============================================================================
 */
"use strict";
const path = require("path");
const ROOT = path.join(__dirname, "..", "..", "..", "..");   // tools → kit → requirements → docs → 仓库根
const P = require(path.join(ROOT, "docs", "requirements", "kit", "prototypes", "core.js"));
const K = require(path.join(ROOT, "miniprogram", "utils", "kit.js"));

let bad = 0, n = 0;
function eq(label, a, b){
  n++;
  const sa = JSON.stringify(a), sb = JSON.stringify(b);
  if (sa !== sb){
    console.log("✗ " + label + "：原型 " + sa + " ≠ 实现 " + sb);
    bad++;
  }
}
/** 剥掉展示名（原型有、小程序侧在 i18n 字典里 → 不算差异）。 */
const stripName = (v) => JSON.parse(JSON.stringify(v, (k, val) => (k === "name" || k === "label" ? undefined : val)));

// —— ① 单位换算：每个分类 × 每个单位对 × 6 个数值 ——
for (const cat of Object.keys(P.UNITS)){
  const units = P.UNITS[cat];
  for (const from of Object.keys(units)){
    for (const to of Object.keys(units)){
      for (const v of [0, 1, 2.5, 7, 100, 1234.5678]){
        eq("convert " + cat + " " + from + "→" + to + " " + v,
           P.convert(cat, from, to, v), K.convert(cat, from, to, v));
      }
    }
  }
}
// —— ② BMI：分级阈值与分级结果 ——
for (const h of [120, 150, 170, 180, 200, 251]){
  for (const w of [30, 45, 60, 70, 85, 120]){
    eq("calcBMI " + h + "/" + w, P.calcBMI(h, w), K.calcBMI(h, w));
  }
}
for (const bmi of [10, 17.5, 18.5, 22.9, 24, 28, 35, 45]){
  eq("bmiLevel " + bmi, stripName(P.bmiLevel(bmi)), stripName(K.bmiLevel(bmi)));
}
// —— ③ 日期差 / 生日倒计时 ——
const dates = ["2026-01-01", "2026-12-31", "2024-02-29", "2027-02-28", "2000-05-20", "2026-07-15"];
for (const a of dates) for (const b of dates){
  eq("dateDiff " + a + "/" + b, P.dateDiff(a, b), K.dateDiff(a, b));
}
for (const a of dates){
  eq("daysToBirthday " + a, P.daysToBirthday(a, "2000-05-20"), K.daysToBirthday(a, "2000-05-20"));
  eq("daysFromToday " + a, P.daysFromToday(a, "2026-10-25"), K.daysFromToday(a, "2026-10-25"));
}
// —— ④ 种子随机（选择困难靠它出题）——
for (const s of [1, 2, 42, 999, 123456]){
  eq("rand01 " + s, P.rand01(s), K.rand01(s));
  eq("nextSeed " + s, P.nextSeed(s), K.nextSeed(s));
  eq("seedOf " + s, P.seedOf("测试串" + s), K.seedOf("测试串" + s));
}
eq("pickBySeed", P.pickBySeed(["a","b","c","d"], 7), K.pickBySeed(["a","b","c","d"], 7));
// —— ⑤ 图片几何（切图 / 拼接 / 压缩）——
for (const [w, h] of [[1200,800],[800,1200],[640,640],[4032,3024],[100,1]]){
  eq("fitWithin " + w + "x" + h, P.fitWithin(w, h, 1200), K.fitWithin(w, h, 1200));
  eq("splitGrid " + w + "x" + h, P.splitGrid(w, h, 3), K.splitGrid(w, h, 3));
}
for (const [w, h] of [[1200,800],[1080,1920],[640,900]]){
  eq("stitchPlan " + w + "x" + h, P.stitchPlan([{w:w,h:h},{w:600,h:400}]), K.stitchPlan([{w:w,h:h},{w:600,h:400}]));
}
// —— ⑥ 尺寸预设 / 输出格式 / 压缩策略 ——
for (const id of Object.keys(P.SIZE_PRESETS)){
  eq("findPreset " + id, stripName(P.findPreset(id)), stripName(K.findPreset(id)));
}
for (const f of P.OUTPUT_FORMATS){
  eq("isOutputFormat " + f, P.isOutputFormat(f), K.isOutputFormat(f));
}
for (const kb of [100, 50, 10]){
  eq("squeezePlan 1000x800→" + kb, P.squeezePlan(1000, 800, kb), K.squeezePlan(1000, 800, kb));
}
// —— ⑦ 目录表结构（键名必须一致：id / cat / route / mode / status）——
eq("KIT_ITEMS", P.KIT_ITEMS.map(x => [x.id, x.cat, x.route, x.mode, x.status]),
                K.KIT_ITEMS.map(x => [x.id, x.cat, x.route, x.mode, x.status]));
eq("CATS（剥展示名）", stripName(P.CATS).map(x => x.id), K.CATS);
eq("UNITS（剥展示名）", stripName(P.UNITS), K.UNITS);
eq("BMI 阈值", [P.BMI_MIN_CM, P.BMI_MAX_CM, P.BMI_MIN_KG, P.BMI_MAX_KG],
                [K.BMI_MIN_CM, K.BMI_MAX_CM, K.BMI_MIN_KG, K.BMI_MAX_KG]);
eq("MAX_SIDE/MAX_STITCH_H", [P.MAX_SIDE, P.MAX_STITCH_H], [K.MAX_SIDE, K.MAX_STITCH_H]);
eq("SIZE_PRESETS（剥展示名）", stripName(P.SIZE_PRESETS), K.SIZE_PRESETS);
eq("OUTPUT_FORMATS", P.OUTPUT_FORMATS, K.OUTPUT_FORMATS);
// —— ⑧ 房贷 / 复利定投（二期第一批 · r41）——
// ⚠️ **整份 schedule 也一起比**（不只是汇总字段）→ 逐期金额、逐期利息必须逐字相同。
for (const [prin, yrs, rt] of [[1000000, 30, 3.5], [500000, 20, 4.9], [1200, 1, 12], [120000, 10, 0]]){
  for (const method of ["equal", "principal"]){
    eq("mortgagePlan " + prin + "/" + yrs + "/" + rt + "/" + method,
       P.mortgagePlan({ principal: prin, years: yrs, annualRate: rt, method: method }),
       K.mortgagePlan({ principal: prin, years: yrs, annualRate: rt, method: method }));
  }
}
for (const [mon, yrs, rt] of [[1000, 20, 5], [500, 10, 3], [2000, 30, 8]]){
  eq("investPlan " + mon + "/" + yrs + "/" + rt,
     P.investPlan({ monthly: mon, years: yrs, annualRate: rt }),
     K.investPlan({ monthly: mon, years: yrs, annualRate: rt }));
}
for (const [tgt, yrs, rt] of [[1000000, 10, 5], [500000, 20, 4]]){
  eq("investTarget " + tgt + "/" + yrs + "/" + rt,
     P.investTarget({ target: tgt, years: yrs, annualRate: rt }),
     K.investTarget({ target: tgt, years: yrs, annualRate: rt }));
}
eq("两个计算器的输入边界常量", [P.MORTGAGE_MIN_YEARS, P.MORTGAGE_MAX_YEARS, P.MORTGAGE_MAX_RATE, P.INVEST_MAX_YEARS, P.INVEST_MAX_RATE],
                            [K.MORTGAGE_MIN_YEARS, K.MORTGAGE_MAX_YEARS, K.MORTGAGE_MAX_RATE, K.INVEST_MAX_YEARS, K.INVEST_MAX_RATE]);

console.log("对拍了 " + n + " 组");
if (bad === 0){
  console.log("✅ 原型与实现逐项一致（换算 / BMI / 日期 / 随机 / 图像几何 / 压缩 / 目录结构）");
  process.exit(0);
}
console.log("❌ " + bad + " 处不一致 —— **两边一起改**，别只改一边");
process.exit(1);
