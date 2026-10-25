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
 *   → 这里用**大批量输入对拍**把漂移当场抓出来（r43 实测：1235 组全一致）。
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

// —— ⑨ 证件照族（二期第二批 · r42）——
// ⚠️ **同一批输入喂两边**，比结构与数值（展示名不算差异 → stripName）。
/** 构造 RGBA 像素（行优先）→ 两边吃完全一样的输入。 */
function rgba(w, h, fn){
  const d = new Uint8ClampedArray(w * h * 4);
  for (let y = 0; y < h; y++){
    for (let x = 0; x < w; x++){
      const p = (y * w + x) * 4;
      const c = fn(x, y);
      d[p] = c[0]; d[p + 1] = c[1]; d[p + 2] = c[2]; d[p + 3] = (c.length > 3 ? c[3] : 255);
    }
  }
  return d;
}
// —— ⑨-1 尺寸表 / 色板（剥展示名）——
eq("PHOTO_SIZES（剥展示名）", stripName(P.PHOTO_SIZES), K.PHOTO_SIZES);
eq("PHOTO_PAPERS（剥展示名）", stripName(P.PHOTO_PAPERS), K.PHOTO_PAPERS);
eq("PHOTO_COLORS（剥展示名）", stripName(P.PHOTO_COLORS), K.PHOTO_COLORS);
eq("证件照 dpi 常量", [P.PHOTO_DPI, P.PHOTO_SHEET_DPI], [K.PHOTO_DPI, K.PHOTO_SHEET_DPI]);
// —— ⑨-2 mm → px（两种 dpi + 非法输入）——
for (const mm of [1, 5, 10, 22, 25, 26, 32, 33, 35, 48, 49, 89, 102, 127, 152, 210, 297]){
  eq("mmToPx " + mm, P.mmToPx(mm), K.mmToPx(mm));
  for (const dpi of [72, 150, 300, 600]){
    eq("mmToPxAt " + mm + "@" + dpi, P.mmToPxAt(mm, dpi), K.mmToPxAt(mm, dpi));
  }
}
for (const bad of [0, -1, "abc", null, undefined, NaN]){
  eq("mmToPx 非法 " + String(bad), P.mmToPx(bad), K.mmToPx(bad));
  eq("mmToPxAt 非法 dpi " + String(bad), P.mmToPxAt(25, bad), K.mmToPxAt(25, bad));
}
// —— ⑨-3 尺寸查表（每个 id + 未知 id）——
for (const s of P.PHOTO_SIZES){
  eq("photoSizePx " + s.id, P.photoSizePx(s.id), K.photoSizePx(s.id));
}
for (const p of P.PHOTO_PAPERS){
  eq("photoPaperPx " + p.id, P.photoPaperPx(p.id), K.photoPaperPx(p.id));
}
for (const c of P.PHOTO_COLORS){
  eq("photoColor " + c.id, P.photoColor(c.id), K.photoColor(c.id));
}
for (const bogus of ["nope", "", null, undefined]){
  eq("photoSizePx 未知 " + String(bogus), P.photoSizePx(bogus), K.photoSizePx(bogus));
  eq("photoPaperPx 未知 " + String(bogus), P.photoPaperPx(bogus), K.photoPaperPx(bogus));
  eq("photoColor 未知 " + String(bogus), P.photoColor(bogus), K.photoColor(bogus));
}
// —— ⑨-4 相纸排版方案：全部 7 尺寸 × 全部 3 相纸 + 若干 gap ——
for (const pid of P.PHOTO_PAPERS.map(x => x.id)){
  for (const sid of P.PHOTO_SIZES.map(x => x.id)){
    eq("photoSheetPlan " + pid + "/" + sid, P.photoSheetPlan({ paperId:pid, photoId:sid }),
                                          K.photoSheetPlan({ paperId:pid, photoId:sid }));
  }
  for (const gap of [0, 12, 30, 100]){
    eq("photoSheetPlan " + pid + "/p1 gap=" + gap, P.photoSheetPlan({ paperId:pid, photoId:"p1", gap:gap }),
                                                   K.photoSheetPlan({ paperId:pid, photoId:"p1", gap:gap }));
  }
}
for (const bad of [
  { paperId:"nope", photoId:"p1" }, { paperId:"p5", photoId:"nope" },
  { paperId:"p5", photoId:"p1", gap:-1 }, { paperId:"p5", photoId:"p1", gap:"x" }, null, {}
]){
  eq("photoSheetPlan 非法 " + JSON.stringify(bad), P.photoSheetPlan(bad), K.photoSheetPlan(bad));
}
// —— ⑨-5 coverRect（cover 裁切，不拉伸）——
for (const [sw, sh, dw, dh] of [
  [1000, 1000, 295, 413], [4032, 3024, 295, 413], [800, 1200, 295, 413],
  [295, 413, 295, 413], [100, 1, 50, 60], [1000, 1000, 1000, 1000], [640, 480, 413, 579]
]){
  eq("coverRect " + sw + "x" + sh + "→" + dw + "x" + dh, P.coverRect(sw, sh, dw, dh), K.coverRect(sw, sh, dw, dh));
}
for (const bad of [[0, 1000, 295, 413], [1000, 0, 295, 413], [1000, 1000, 0, 413], [1000, 1000, 295, 0], ["a", 1, 2, 3]]){
  eq("coverRect 非法 " + JSON.stringify(bad), P.coverRect(...bad), K.coverRect(...bad));
}
// —— ⑨-6 layoutPhotoSheet（含 gap>0 与非法输入）——
for (const [pw, ph, W, H, gap] of [
  [295, 413, 1500, 1051, 0], [295, 413, 1795, 1205, 0], [295, 413, 2480, 3508, 0],
  [295, 413, 1500, 1051, 30], [295, 413, 2480, 3508, 24], [413, 579, 2480, 3508, 10],
  [260, 378, 750, 526, 12], [100, 100, 100, 100, 0], [500, 500, 100, 100, 0]
]){
  eq("layoutPhotoSheet " + pw + "x" + ph + "→" + W + "x" + H + " gap=" + gap,
     P.layoutPhotoSheet({ photoW:pw, photoH:ph, paperW:W, paperH:H, gap:gap }),
     K.layoutPhotoSheet({ photoW:pw, photoH:ph, paperW:W, paperH:H, gap:gap }));
}
for (const bad of [null, {}, { photoW:295 }, { photoW:295, photoH:413, paperW:1500 }, { photoW:0, photoH:413, paperW:1500, paperH:1051 }]){
  eq("layoutPhotoSheet 非法 " + JSON.stringify(bad), P.layoutPhotoSheet(bad), K.layoutPhotoSheet(bad));
}
// —— ⑨-7 estimateBackground（若干构造图）——
const EST_CASES = [
  ["纯蓝 8×8", 8, 8, () => rgba(8, 8, () => [67, 142, 219, 255])],
  ["纯白 16×16", 16, 16, () => rgba(16, 16, () => [255, 255, 255, 255])],
  ["上下渐变 16×24", 16, 24, () => rgba(16, 24, (x, y) => [40 + y * 8, 100 + y * 4, 200 - y * 5, 255])],
  ["四边异色 10×10", 10, 10, (x, y) => (y === 0 ? [255, 0, 0, 255] : (y === 9 ? [0, 255, 0, 255] : (x === 0 ? [0, 0, 255, 255] : [10, 20, 30, 255])))],
  ["噪点 12×12", 12, 12, (x, y) => [(x * 37 + y * 11) % 256, (x * 53) % 256, (y * 71) % 256, 255]],
  ["单像素 1×1", 1, 1, () => rgba(1, 1, () => [12, 34, 56, 255])],
  ["细高 2×40", 2, 40, () => rgba(2, 40, (x, y) => [y * 6, 255 - y * 6, 128, 255])]
];
for (const [name, w, h, mk] of EST_CASES){
  eq("estimateBackground " + name, P.estimateBackground(mk(), w, h), K.estimateBackground(mk(), w, h));
}
for (const bad of [[null, 8, 8], [new Uint8ClampedArray(16), 0, 8], [new Uint8ClampedArray(16), 8, 0]]){
  eq("estimateBackground 非法 " + JSON.stringify(bad), P.estimateBackground(...bad), K.estimateBackground(...bad));
}
// —— ⑨-8 replaceBackground（**原地改** → 两边各拿一份新副本；统计 + 像素都比）——
const BG_CASES = [
  ["纯蓝 8×8", 8, 8, () => rgba(8, 8, () => [67, 142, 219, 255]), { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32 }],
  ["纯蓝 8×8 白底", 8, 8, () => rgba(8, 8, () => [67, 142, 219, 255]), { from:{r:67,g:142,b:219}, to:{r:255,g:255,b:255}, tolerance:32 }],
  ["不匹配灰 4×4", 4, 4, () => rgba(4, 4, () => [200, 200, 200, 255]), { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32 }],
  ["上下两色 8×8", 8, 8, () => rgba(8, 8, (x, y) => (y < 4 ? [67, 142, 219, 255] : [90, 160, 240, 255])), { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32 }],
  ["容差 0", 8, 8, () => rgba(8, 8, () => [67, 142, 219, 255]), { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:0 }],
  ["容差 100 大面积命中", 8, 8, () => rgba(8, 8, () => [67, 142, 219, 255]), { from:{r:67,g:142,b:219}, to:{r:192,g:192,b:192}, tolerance:100 }],
  ["羽化 0（不混合）", 8, 8, () => rgba(8, 8, (x, y) => [67 + (x % 2) * 40, 142, 219, 255]), { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32, feather:0 }],
  ["羽化 24", 8, 8, () => rgba(8, 8, (x, y) => [67 + (x % 2) * 40, 142, 219, 255]), { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32, feather:24 }],
  ["默认容差/羽化（不给参数）", 8, 8, () => rgba(8, 8, (x, y) => [67 + (x % 3) * 30, 142, 219, 255]), { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0} }]
];
for (const [name, w, h, mk, o] of BG_CASES){
  const pa = mk(), ka = mk();
  eq("replaceBackground 统计 " + name, P.replaceBackground(pa, w, h, o), K.replaceBackground(ka, w, h, o));
  eq("replaceBackground 像素 " + name, Array.from(pa), Array.from(ka));
}
for (const bad of [
  [null, 8, 8, { from:{r:0,g:0,b:0}, to:{r:0,g:0,b:0} }],
  [new Uint8ClampedArray(16), 0, 8, { from:{r:0,g:0,b:0}, to:{r:0,g:0,b:0} }],
  [new Uint8ClampedArray(16), 4, 4, null],
  [new Uint8ClampedArray(16), 4, 4, { to:{r:0,g:0,b:0} }],
  [new Uint8ClampedArray(16), 4, 4, { from:{r:0,g:0,b:0} }],
  [new Uint8ClampedArray(16), 4, 4, { from:{r:0,g:0,b:0}, to:{r:0,g:0,b:0}, tolerance:-1 }],
  [new Uint8ClampedArray(16), 4, 4, { from:{r:0,g:0,b:0}, to:{r:0,g:0,b:0}, feather:-1 }]
]){
  eq("replaceBackground 非法 " + JSON.stringify(bad[3]), P.replaceBackground(...bad), K.replaceBackground(...bad));
}
// —— ⑨-9 目录表新增两项的键名 ——
eq("photo/printsheet 目录项键名",
   P.KIT_ITEMS.filter(x => x.id === "photo" || x.id === "printsheet").map(x => [x.id, x.cat, x.route, x.mode, x.status]),
   K.KIT_ITEMS.filter(x => x.id === "photo" || x.id === "printsheet").map(x => [x.id, x.cat, x.route, x.mode, x.status]));

// —— ⑩ 拼豆族（二期第三批 · r43）——
// ⚠️ **cells 必须逐格比** —— 只比汇总字段（用色数 / 颗数 / 图例）是本仓库的既有教训
//    （「只比汇总字段 → 逐期金额漂了也抓不到」）→ 这里**逐格**比色卡下标。
/** 固定种子随机（可复现）→ 两边喂完全一样的输入。 */
let _seed = 20261025;
const rnd = () => { _seed = (_seed * 1103515245 + 12345) % 2147483648; return _seed / 2147483648; };

/** 构造 RGBA（行优先）：尺寸 = cols×block × rows×block，每格整块同色。 */
function rgbaCells(cols, rows, block, fn){
  const w = cols * block, h = rows * block;
  const d = new Uint8ClampedArray(w * h * 4);
  for (let cy = 0; cy < rows; cy++){
    for (let cx = 0; cx < cols; cx++){
      const c = fn(cx, cy);
      for (let by = 0; by < block; by++){
        for (let bx = 0; bx < block; bx++){
          const p = ((cy * block + by) * w + (cx * block + bx)) * 4;
          d[p] = c[0]; d[p + 1] = c[1]; d[p + 2] = c[2]; d[p + 3] = 255;
        }
      }
    }
  }
  return d;
}
/** **逐格**比 cells：第一处不同的格子就报出来（不给「汇总一样就算过」的假绿机会）。 */
function eqCells(label, a, b, cols){
  n++;
  if (!a || !b){ bad++; console.log("✗ " + label + "：有一边是 null"); return; }
  if (a.length !== b.length){ bad++; console.log("✗ " + label + "：格数不同 " + a.length + " vs " + b.length); return; }
  for (let i = 0; i < a.length; i++){
    if (a[i] !== b[i]){
      bad++;
      const c = cols || 1;
      console.log("✗ " + label + "：第 " + i + " 格（x=" + (i % c) + ", y=" + Math.floor(i / c) + "）原型 " + a[i] + " ≠ 实现 " + b[i]);
      return;
    }
  }
}
/** 图纸结果逐项比（含逐格 cells）。 */
function eqPattern(label, pa, kb){
  eq(label + " cols", pa.cols, kb.cols);
  eq(label + " rows", pa.rows, kb.rows);
  eq(label + " block", pa.block, kb.block);
  eqCells(label + " cells", pa.cells, kb.cells, pa.cols);
  eq(label + " legend（剥展示名）", stripName(pa.legend), stripName(kb.legend));
  eq(label + " total", pa.total, kb.total);
  eq(label + " colorCount", pa.colorCount, kb.colorCount);
  eq(label + " merged", pa.merged, kb.merged);
  eq(label + " excess", pa.excess, kb.excess);
}
// —— ⑩-1 色卡 / 板型 / 常量（色卡**逐色**比，不能只比长度）——
eq("BEAD_SERIES", P.BEAD_SERIES, K.BEAD_SERIES);
eq("BEAD_PALETTE（逐色 221）", P.BEAD_PALETTE, K.BEAD_PALETTE);
eq("BEAD_BOARDS", P.BEAD_BOARDS, K.BEAD_BOARDS);
eq("拼豆常量", [P.BEAD_SAMPLE_BLOCK, P.BEAD_MERGE_DELTA, P.BEAD_DEFAULT_MAX_COLORS, P.BEAD_MIN_COLORS, P.BEAD_MAX_COLORS],
               [K.BEAD_SAMPLE_BLOCK, K.BEAD_MERGE_DELTA, K.BEAD_DEFAULT_MAX_COLORS, K.BEAD_MIN_COLORS, K.BEAD_MAX_COLORS]);
// —— ⑩-2 hexToRgb / rgbToLab ——
for (const h of ["FAF4C8", "#FAF4C8", "000000", "ffffff", "FFFFFF", "fff", "gggggg", "#12345", "", null, 123]){
  eq("hexToRgb " + String(h), P.hexToRgb(h), K.hexToRgb(h));
}
for (const [r, g, b] of [[0,0,0],[255,255,255],[250,244,200],[1,172,235],[128,64,32],[255,0,128]]){
  eq("rgbToLab " + [r,g,b].join(","), P.rgbToLab(r,g,b), K.rgbToLab(r,g,b));
}
// —— ⑩-3 图纸格数（含 0 / 负数 / 非整数 / 极端长宽比）——
for (const [w, h, m] of [
  [1000,500,29],[500,1000,29],[1000,1000,29],[1000,300,29],[29,29,29],[14,14,14],[15,15,15],
  [1,1,29],[1,1000,29],[1000,1,29],[4032,3024,29],[4032,3024,57],[600,800,14],[800,600,15],
  [3000,1000,56],[10000,1,57],[1,10000,57],[2,3,1],[7,7,0.5],[10,10,29.7],[100,100,29.999],
  [0,100,29],[100,0,29],[-5,100,29],[100,-5,29],[100,100,0],[100,100,-3],["a",100,29],[100,"b",29],[100,100,"c"]
]){
  eq("beadGridSize " + JSON.stringify([w,h,m]), P.beadGridSize(w,h,m), K.beadGridSize(w,h,m));
}
// —— ⑩-4 最近色：全部 221 个色卡色本身 + 随机 rgb + 边界 rgb + 非法输入 ——
for (const c of P.BEAD_PALETTE){
  const rgb = P.hexToRgb(c.hex);
  eq("nearestBead 色卡 " + c.id, P.nearestBead(rgb[0], rgb[1], rgb[2]), K.nearestBead(rgb[0], rgb[1], rgb[2]));
}
for (let k = 0; k < 60; k++){
  const r = Math.floor(rnd()*256), g = Math.floor(rnd()*256), b = Math.floor(rnd()*256);
  eq("nearestBead 随机 " + [r,g,b].join(","), P.nearestBead(r,g,b), K.nearestBead(r,g,b));
}
for (const [r, g, b] of [[0,0,0],[255,255,255],[255,0,0],[0,255,0],[0,0,255],[128,128,128],[1,1,1],[254,254,254]]){
  eq("nearestBead 边界 " + [r,g,b].join(","), P.nearestBead(r,g,b), K.nearestBead(r,g,b));
}
for (const bad of ["a", NaN, undefined]){
  eq("nearestBead 非法 " + String(bad), P.nearestBead(bad,0,0), K.nearestBead(bad,0,0));
}
// —— ⑩-5 用色上限归一化（原型 ↔ 实现必须一致：同一套区间 + 同一个「清空 → 默认」判据）——
for (const v of [undefined, null, "", 0, "abc", -5, 3, 4, 20, 60, 100, "12", 20.7]){
  eq("beadColorLimit " + String(v), P.beadColorLimit(v), K.beadColorLimit(v));
}
// —— ⑩-6 色差 ΔE76 ——
for (const [i, j] of [[0,0],[0,1],[183,184],[189,183],[0,220],[220,0],[42,117],[100,101],[5,189],[60,61]]){
  eq("beadDelta " + i + "/" + j, P.beadDelta(i,j), K.beadDelta(i,j));
}
for (let k = 0; k < 40; k++){
  const i = Math.floor(rnd()*221), j = Math.floor(rnd()*221);
  eq("beadDelta 随机 " + i + "/" + j, P.beadDelta(i,j), K.beadDelta(i,j));
}
for (const [i, j] of [[-1,0],[0,-1],[0,999],[999,0],[-1,-1]]){
  eq("beadDelta 越界 " + i + "/" + j, P.beadDelta(i,j), K.beadDelta(i,j));
}
// —— ⑩-6 图纸生成（随机图 + 纯色 + 两色 + 渐变；逐格比 cells）——
const FIVE = [[0,0,0],[253,251,255],[252,61,70],[1,172,235],[247,124,49]];
const BEAD_CASES = [
  ["纯色 A1 8×6",        8,  6, 4, { maxColors:20 },        () => [250,244,200]],
  ["两色 8×6",           8,  6, 4, { maxColors:20 },        (cx) => (cx < 4 ? [250,244,200] : [0,0,0])],
  ["灰渐变 8×6 上限4",   8,  6, 4, { maxColors:4 },         (cx) => { const v = Math.round(255 - cx*(255/7)); return [v,v,v]; }],
  ["5 个明显不同 上限4", 10, 6, 4, { maxColors:4 },         (cx) => FIVE[Math.min(4, Math.floor(cx/2))]],
  ["两近似色 上限1",     8,  6, 4, { maxColors:1 },         (cx) => (cx < 4 ? [253,251,255] : [254,255,255])],
  ["默认上限 4×3 block8",4,  3, 8, {},                     () => [250,244,200]],
  ["block 3 6×5",        6,  5, 3, { maxColors:8 },        (cx,cy) => [(cx*37+cy*11)%256, (cx*53)%256, (cy*71)%256]],
  ["block 5 7×4 上限6",  7,  4, 5, { maxColors:6 },        (cx,cy) => [(cx*53+cy*17)%256, (cx*29)%256, (cy*97)%256]],
  ["mergeDelta 0",       8,  6, 4, { maxColors:4, mergeDelta:0 },   (cx,cy) => [(cx*40)%256, (cy*40)%256, 128]],
  ["mergeDelta 60",      8,  6, 4, { maxColors:4, mergeDelta:60 },  (cx,cy) => [(cx*40)%256, (cy*40)%256, 128]],
  ["上限 60",            6,  6, 4, { maxColors:60 },        (cx,cy) => [(cx*41+cy*7)%256, (cy*33)%256, (cx*13)%256]],
  ["单列 1×8",           1,  8, 4, { maxColors:20 },        (cy) => [(cy*30)%256, (cy*20)%256, (cy*10)%256]],
  ["单行 8×1",           8,  1, 4, { maxColors:20 },        (cx) => [(cx*30)%256, (cx*20)%256, (cx*10)%256]],
  ["大网格 20×18 block2",20,18, 2, { maxColors:12 },        (cx,cy) => [(cx*7+cy*3)%256, (cx*11)%256, (cy*5)%256]]
];
for (const [name, cols, rows, block, o, fn] of BEAD_CASES){
  const w = cols*block, h = rows*block;
  const pa = P.beadPattern(rgbaCells(cols, rows, block, fn), w, h, Object.assign({ cols, rows, block }, o));
  const kb = K.beadPattern(rgbaCells(cols, rows, block, fn), w, h, Object.assign({ cols, rows, block }, o));
  if (!pa || !kb){ eq("beadPattern " + name + " 有一边为 null", !!pa, !!kb); continue; }
  eqPattern("beadPattern " + name, pa, kb);
}
// —— ⑩-7 图纸非法输入 ——
for (const [data, w, h, o] of [
  [null, 32, 24, { cols:8, rows:6, block:4 }],
  [new Uint8ClampedArray(16), 4, 4, { cols:8, rows:6, block:4 }],
  [new Uint8ClampedArray(32*24*4), 32, 24, { cols:0, rows:6, block:4 }],
  [new Uint8ClampedArray(32*24*4), 32, 24, { cols:8, rows:0, block:4 }],
  [new Uint8ClampedArray(32*24*4), 32, 24, { cols:8, rows:6, block:0 }],
  [new Uint8ClampedArray(32*24*4), 32, 24, null]
]){
  eq("beadPattern 非法 " + JSON.stringify(o), P.beadPattern(data, w, h, o), K.beadPattern(data, w, h, o));
}
// —— ⑩-8 目录表新增项的键名 ——
eq("beads 目录项键名",
   P.KIT_ITEMS.filter(x => x.id === "beads").map(x => [x.id, x.cat, x.route, x.mode, x.status]),
   K.KIT_ITEMS.filter(x => x.id === "beads").map(x => [x.id, x.cat, x.route, x.mode, x.status]));

console.log("对拍了 " + n + " 组");
if (bad === 0){
  console.log("✅ 原型与实现逐项一致（换算 / BMI / 日期 / 随机 / 图像几何 / 压缩 / 目录结构 / 证件照族 / 拼豆族）");
  process.exit(0);
}
console.log("❌ " + bad + " 处不一致 —— **两边一起改**，别只改一边");
process.exit(1);
