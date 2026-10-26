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
  eq("seedOf " + s, P.seedOf("测试串" + s), K.seedOf("测试串" + s));
}
eq("pickBySeed", P.pickBySeed(["a","b","c","d"], 7), K.pickBySeed(["a","b","c","d"], 7));
// —— ④-b r49：「换一个」逐字段对拍（**保证换得掉**的那条路径）——
for (const n of [2, 3, 5, 10, 20]){
  const items = Array.from({length:n}, (_, i) => "opt"+i);
  for (let t = 0; t < 200; t++){
    const seed = (Math.imul(t + 1, 2654435761)) >>> 0;
    const p0 = P.pickBySeed(items, seed);
    eq("pickNext " + n + "/" + t, P.pickNext(items, p0.seed, p0.index), K.pickNext(items, p0.seed, p0.index));
  }
}
eq("prepareCandidates 超上限", P.prepareCandidates(Array.from({length:25},(_, i)=>"opt"+i)), K.prepareCandidates(Array.from({length:25},(_, i)=>"opt"+i)));
eq("prepareCandidates 未超上限", P.prepareCandidates(["a","b","c"]), K.prepareCandidates(["a","b","c"]));
eq("prepareCandidates 去重先于上限", P.prepareCandidates(["a","a","b"]), K.prepareCandidates(["a","a","b"]));
for (const t of ["", "  ", "0", "123", "4294967295", "4294967296", "abc", "-1", "1.5"]){
  eq("parseSeed " + JSON.stringify(t), P.parseSeed(t), K.parseSeed(t));
}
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

// —— ⑪ 开发者工具族（二期第四批 · r45）——
// ⚠️ **只比结构与数值**：展示名（name / label）不算差异（原型有中文名，实现侧在 i18n 字典里）。
// ⚠️ **JSON 的错误行列**：两边都跑在 Node 上 → **同一个 V8、同一句报错文案** → pos 与
//    line/col 可以直接比（换引擎就不一定了，故此段只在 Node 下有意义）。
// —— ⑪-1 目录表新增项的键名 + 常量 ——
const DEV_IDS = ["jsonfmt", "base64", "urlcode", "timestamp", "cron", "colorconv",
                 // —— 二期第九批（r50）：并入开发者工具页的三个子工具 ——
                 "hash", "uuid", "radix"];
eq("dev 九个目录项键名",
   P.KIT_ITEMS.filter(x => DEV_IDS.indexOf(x.id) >= 0).map(x => [x.id, x.cat, x.route, x.mode, x.status]),
   K.KIT_ITEMS.filter(x => DEV_IDS.indexOf(x.id) >= 0).map(x => [x.id, x.cat, x.route, x.mode, x.status]));
eq("dev 目录项都在 devtool 页",
   P.KIT_ITEMS.filter(x => DEV_IDS.indexOf(x.id) >= 0).every(x => x.route === "devtool"), true);
eq("dev 错误码常量（比值不比名）",
   [P.E_JSON, P.E_B64, P.E_B64_UTF8, P.E_URL, P.E_TS, P.E_CRON, P.E_CRON_NONE, P.E_COLOR,
    P.E_HASH_ALG, P.E_UUID, P.E_RADIX],
   [K.DEV_JSON_ERR, K.DEV_B64_ERR, K.DEV_B64_UTF8_ERR, K.DEV_URL_ERR, K.DEV_TS_ERR, K.DEV_CRON_ERR,
    K.DEV_CRON_NONE, K.DEV_COLOR_ERR, K.DEV_HASH_ERR, K.DEV_UUID_ERR, K.DEV_RADIX_ERR]);
eq("Cron 常量（最大天数 + 字段表）", [P.DEV_CRON_MAX_DAYS, P.DEV_CRON_FIELDS], [K.DEV_CRON_MAX_DAYS, K.DEV_CRON_FIELDS]);
// —— ⑪-2 JSON 格式化 / 错误行列 ——
const JSON_SAMPLES = [
  '{"a":1}', '{a:1}', '[1,2,3]', '  {"a":[1,2]}  ', '{"a":1,}', '{"k": "v"} trailing',
  '{\n\n\n  @\n}', '[1,2,', '', 'null', '"s"', '[]', '{"x":{"y":{"z":[1,2,3]}}}', '42'
];
for (const t of JSON_SAMPLES){
  for (const sp of [undefined, 0, 2, 4]){
    eq("devJsonFormat " + JSON.stringify(t) + " spaces=" + sp,
       P.devJsonFormat(t, { spaces: sp }), K.devJsonFormat(t, { spaces: sp }));
  }
}
eq("devJsonPos", [P.devJsonPos("at position 12"), P.devJsonPos("no pos here"), P.devJsonPos("")],
                  [K.devJsonPos("at position 12"), K.devJsonPos("no pos here"), K.devJsonPos("")]);
eq("devJsonLineCol", JSON.stringify([P.devJsonLineCol("abc", 0), P.devJsonLineCol("a\nb", 2), P.devJsonLineCol("abc", -1)]),
                    JSON.stringify([K.devJsonLineCol("abc", 0), K.devJsonLineCol("a\nb", 2), K.devJsonLineCol("abc", -1)]));
// —— ⑪-3 Base64（UTF-8 安全 / URL-safe / 非法输入）——
const B64_SAMPLES = ["", "a", "ab", "abc", "Hello 世界", "😀 emoji", "中文测试abc123", "a b c", "\u{10FFFF}", "\uD800", "\uDC00", "x".repeat(200)];
for (const s of B64_SAMPLES){
  eq("devBase64Encode " + JSON.stringify(s), P.devBase64Encode(s), K.devBase64Encode(s));
  eq("devBase64Encode urlSafe " + JSON.stringify(s), P.devBase64Encode(s, { urlSafe: true }), K.devBase64Encode(s, { urlSafe: true }));
  const b64 = P.devBase64Encode(s).out;
  eq("devBase64Decode 往返 " + JSON.stringify(s), P.devBase64Decode(b64), K.devBase64Decode(b64));
}
for (const bad of ["!!!", "A", "A@AA", "AA=A", "=AAA", "/w==", "8J+", "====", "a b", "%%%", "9I-_vw"]){
  eq("devBase64Decode 非法 " + JSON.stringify(bad), P.devBase64Decode(bad), K.devBase64Decode(bad));
}
// —— ⑪-4 URL 编解码 / query ——
const URL_SAMPLES = ["a b", "中文", "a/b?c=d&e=f", "%E4%B8%AD", "%ZZ", "😀", "", "a+b", "x=1&y=2", "\uD800"];
for (const s of URL_SAMPLES){
  eq("devUrlEncode " + JSON.stringify(s), P.devUrlEncode(s), K.devUrlEncode(s));
  eq("devUrlDecode " + JSON.stringify(s), P.devUrlDecode(s), K.devUrlDecode(s));
}
const QUERY_SAMPLES = [
  "https://a.com/p?x=1&y=2", "https://a.com/p?x=1&x=2&y=a+b", "https://a.com/p#f?x=1",
  "https://a.com/p?x=%E4%B8%AD&y=", "https://a.com/p?bad=%ZZ&ok=1", "?a=1", "https://a.com/p",
  "https://a.com/p?a=1&&b=2", "https://a.com/p?x", "https://a.com/p?x=1#frag", "https://a.com/p?k=%E4%B8%AD%E6%96%87"
];
for (const u of QUERY_SAMPLES) eq("devUrlQuery " + u, P.devUrlQuery(u), K.devUrlQuery(u));
// —— ⑪-5 时间戳 / 日期时间 / 相对时间 ——
const TS_SAMPLES = ["1767225600", "1767225600000", "0", "1", "999999999", "1000000000", "176722560", "abc", "", "-1", "1767225600.5", "01798761600"];
for (const s of TS_SAMPLES){
  eq("devTimestampToMs " + JSON.stringify(s), P.devTimestampToMs(s), K.devTimestampToMs(s));
  eq("devTimestampToMs unit=s " + JSON.stringify(s), P.devTimestampToMs(s, { unit: "s" }), K.devTimestampToMs(s, { unit: "s" }));
  eq("devTimestampToMs unit=ms " + JSON.stringify(s), P.devTimestampToMs(s, { unit: "ms" }), K.devTimestampToMs(s, { unit: "ms" }));
}
for (const ms of [1767225600000, 0, 1767225600123, 1, -1]){
  for (const tz of [0, 480, -300]){
    eq("devFormatDateTime " + ms + "@" + tz, P.devFormatDateTime(ms, { tzOffsetMinutes: tz }), K.devFormatDateTime(ms, { tzOffsetMinutes: tz }));
  }
}
const DT_SAMPLES = ["2026-01-01 00:00:00", "2026-01-01", "2026-01-01T00:00:00", "2026-02-30", "2026-02-29", "2024-02-29", "2026-13-01", "2026-04-31", "2026-01-01 25:00:00", "abc", "2026/01/01", "2026-1-1"];
for (const s of DT_SAMPLES){
  for (const tz of [0, 480]){
    eq("devDateTimeToMs " + JSON.stringify(s) + "@" + tz, P.devDateTimeToMs(s, { tzOffsetMinutes: tz }), K.devDateTimeToMs(s, { tzOffsetMinutes: tz }));
  }
}
const REL_BASE = Date.UTC(2026, 2, 15, 0, 0) - 8 * 3600000;
for (const off of [0, 1000, 59000, 60000, 7200000, 86400000, 2592000000, 5184000000, -60000, -7200000, 31536000000, 63158400000]){
  eq("devRelativeTime " + off,
     P.devRelativeTime(REL_BASE + off, REL_BASE, { tzOffsetMinutes: 480 }),
     K.devRelativeTime(REL_BASE + off, REL_BASE, { tzOffsetMinutes: 480 }));
}
// —— ⑪-6 Cron 解析 / 下次运行 ——
const CRON_EXPRS = [
  "0 0 13 * 5", "* * * * *", "*/15 * * * *", "0 9-17 * * 1-5", "0 0 1,15 * *", "0 0 29 2 *",
  "0 0 30 2 *", "30 4 1,15 * 5", "0 0 * * 7", "0 12 * * 0", "5/10 * * * *", "0 0 * * 0-7",
  "0 0 13 * 7", "60 * * * *", "0 24 * * *", "0 0 32 * *", "0 0 * 13 *", "0 0 * * 8",
  "0 0 13 *", "0 0 13 * 5 6", "5-1 * * * *", "*/0 * * * *", "a b c d e", "0 0 1- * *"
];
for (const e of CRON_EXPRS) eq("devCronParse " + JSON.stringify(e), P.devCronParse(e), K.devCronParse(e));
const CRON_FROMS = [Date.UTC(2026, 0, 1), Date.UTC(2026, 0, 1, 12, 30), Date.UTC(2026, 11, 31, 23, 59)];
for (const e of ["0 0 13 * 5", "* * * * *", "*/15 * * * *", "0 0 29 2 *", "0 0 30 2 *", "0 9-17 * * 1-5", "0 0 * * 0"]){
  for (const f of CRON_FROMS){
    for (const cnt of [1, 3]){
      eq("devCronNext " + e + " n=" + cnt,
         P.devCronNext(e, f, cnt, { tzOffsetMinutes: 480 }),
         K.devCronNext(e, f, cnt, { tzOffsetMinutes: 480 }));
    }
  }
}
/**
 * **独立参照 · 暴力逐分钟扫描**（与两边的「按天枚举」是**不同的算法** → 互相能证伪）。
 * ⚠️ 自己解析表达式 + 逐分钟扫 → 不依赖任何一边的实现。
 */
function cronScan(expr, fromMs, n, tzMin){
  const parts = String(expr).trim().split(/\s+/);
  if (parts.length !== 5) return null;
  const RANGES = [[0, 59], [0, 23], [1, 31], [1, 12], [0, 7]];
  const sets = [];
  for (let i = 0; i < 5; i++){
    const set = new Set();
    for (const piece of parts[i].split(",")){
      if (piece === "") return null;
      let step = 1, body = piece;
      const sl = piece.indexOf("/");
      if (sl >= 0){
        body = piece.slice(0, sl);
        step = parseInt(piece.slice(sl + 1), 10);
        if (!(step > 0)) return null;
      }
      let lo, hi;
      if (body === "*"){ lo = RANGES[i][0]; hi = RANGES[i][1]; }
      else if (body.indexOf("-") > 0){
        const ab = body.split("-");
        lo = parseInt(ab[0], 10); hi = parseInt(ab[1], 10);
        if (!isFinite(lo) || !isFinite(hi) || lo > hi) return null;
      } else {
        lo = parseInt(body, 10);
        if (!isFinite(lo)) return null;
        hi = (sl >= 0) ? RANGES[i][1] : lo;
      }
      if (lo < RANGES[i][0] || hi > RANGES[i][1]) return null;
      for (let v = lo; v <= hi; v += step) set.add(i === 4 && v === 7 ? 0 : v);
    }
    if (!set.size) return null;
    sets.push(set);
  }
  const domRestricted = parts[2] !== "*", dowRestricted = parts[4] !== "*";
  const off = (tzMin || 0) * 60000;
  const out = [];
  let local = Math.floor((fromMs + off) / 60000) * 60000 + 60000;
  const limit = 366 * 4 * 1440;
  for (let i = 0; i < limit; i++){
    const d = new Date(local);
    const domOk = sets[2].has(d.getUTCDate()), dowOk = sets[4].has(d.getUTCDay());
    const dayOk = (domRestricted && dowRestricted) ? (domOk || dowOk)
               : domRestricted ? domOk : dowRestricted ? dowOk : true;
    if (sets[3].has(d.getUTCMonth() + 1) && dayOk && sets[1].has(d.getUTCHours()) && sets[0].has(d.getUTCMinutes())){
      out.push(local - off);
      if (out.length >= n) return out;
    }
    local += 60000;
  }
  return out;
}
const CRON_SCAN_CASES = [
  ["0 0 13 * 5", Date.UTC(2026, 0, 1), 3],
  ["* * * * *", Date.UTC(2026, 0, 1), 3],
  ["*/15 * * * *", Date.UTC(2026, 0, 1), 4],
  ["0 9-17 * * 1-5", Date.UTC(2026, 0, 1), 3],
  ["0 0 1,15 * *", Date.UTC(2026, 0, 1), 3],
  ["30 4 1,15 * 5", Date.UTC(2026, 0, 1), 4],
  ["0 0 * * 7", Date.UTC(2026, 0, 1), 2],
  ["0 12 * * 0", Date.UTC(2026, 0, 1), 2],
  ["0 0 29 2 *", Date.UTC(2026, 0, 1), 1]
];
for (const [e, f, cnt] of CRON_SCAN_CASES){
  const want = cronScan(e, f, cnt, 480);
  eq("devCronNext == 暴力逐分钟扫描（原型侧） " + e, P.devCronNext(e, f, cnt, { tzOffsetMinutes: 480 }).times, want);
  eq("devCronNext == 暴力逐分钟扫描（实现侧） " + e, K.devCronNext(e, f, cnt, { tzOffsetMinutes: 480 }).times, want);
}
// —— ⑪-7 颜色（解析 / HSL 往返 / 对色 / Mard 色号）——
const COLOR_SAMPLES = [
  "#3F8265", "#fff", "#FFF", "3f8265", "rgb(63,130,101)", "rgb( 63 , 130 , 101 )",
  "hsl(154,35%,38%)", "hsl(154, 35%, 38%)", "#000000", "#ffffff", "rgb(0,0,0)",
  "hsl(0,0%,100%)", "zzz", "#12345", "rgb(300,0,0)", "hsl(0,101%,0%)", "#abc", "",
  "rgb(1,2)", "hsl(360,100%,50%)", "hsl(-60,100%,50%)", "rgb(255,255,255)"
];
for (const s of COLOR_SAMPLES){
  eq("devColorParse " + JSON.stringify(s), P.devColorParse(s), K.devColorParse(s));
  eq("devColorComplement " + JSON.stringify(s), P.devColorComplement(s), K.devColorComplement(s));
  eq("devColorNearestBead " + JSON.stringify(s), P.devColorNearestBead(s), K.devColorNearestBead(s));
}
for (const [h, s, l] of [[0,100,50],[60,100,50],[120,100,50],[180,100,50],[240,100,50],[300,100,50],[154,35,38],[210,50,40],[360,50,50]]){
  eq("devHslToRgb " + [h,s,l].join(","), P.devHslToRgb(h,s,l), K.devHslToRgb(h,s,l));
  const rgb = P.devHslToRgb(h,s,l);
  eq("devRgbToHsl 往返 " + [h,s,l].join(","), P.devRgbToHsl(rgb[0],rgb[1],rgb[2]), K.devRgbToHsl(rgb[0],rgb[1],rgb[2]));
  eq("devRgbToHex " + [h,s,l].join(","), P.devRgbToHex(rgb[0],rgb[1],rgb[2]), K.devRgbToHex(rgb[0],rgb[1],rgb[2]));
}
// Mard 色号：**221 色逐色比**（不能只比长度）
for (const c of P.BEAD_PALETTE){
  eq("devColorNearestBead 色卡 " + c.id, P.devColorNearestBead(c.hex), K.devColorNearestBead(c.hex));
}

// —— ⑪-8 哈希族 / UUID / 进制转换（二期第九批 · r50）——
// ⚠️ **两边是两份独立实现**（不是抄）→ 这里对拍才有意义。
// ⚠️ **失败路径也要比**（只比成功路径 = 漏掉一半判据）。
// —— ⑪-8-1 规格常量 ——
eq("哈希算法表一致", P.DEV_HASH_ALGS, K.DEV_HASH_ALGS);
eq("进制表一致", P.DEV_RADIX_BASES, K.DEV_RADIX_BASES);
eq("进制输入上限一致", P.DEV_RADIX_MAX_INPUT, K.DEV_RADIX_MAX_INPUT);
// —— ⑪-8-2 哈希：三个算法 × 大批量文本（**含 UTF-8 / emoji / 边界长度**）——
const HASH_SAMPLES = [
  "", "a", "abc", "message digest", "abcdefghijklmnopqrstuvwxyz",
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789",
  "12345678901234567890123456789012345678901234567890123456789012345678901234567890",
  "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
  "中文测试 · emoji 😀 · 换行\n第二行", " ",
  "x".repeat(55), "x".repeat(56), "x".repeat(57), "x".repeat(63),
  "x".repeat(64), "x".repeat(65), "x".repeat(119), "x".repeat(120), "x".repeat(127), "x".repeat(128)
];
for (const s of HASH_SAMPLES){
  eq("devHashAll " + JSON.stringify(s.slice(0, 16)), P.devHashAll(s), K.devHashAll(s));
  for (const alg of ["md5", "sha1", "sha256"]){
    eq(`devHash ${alg} ` + JSON.stringify(s.slice(0, 16)), P.devHash(s, alg), K.devHash(s, alg));
  }
}
// —— ⑪-8-3 UUID：同一批随机字节 → 两边必须给出同一个 UUID（**含版本位 / 变体位**）——
const UUID_BYTE_SETS = [
  new Array(16).fill(0), new Array(16).fill(255), new Array(16).fill(0x0f),
  new Array(16).fill(0x3f), new Array(16).fill(0x40), new Array(16).fill(0x80), new Array(16).fill(0xbf),
  [1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16], [255,254,253,252,251,250,249,248,0,0,0,0,0,0,0,0]
];
for (const b of UUID_BYTE_SETS){
  eq("devUuidV4 " + JSON.stringify(b), P.devUuidV4(b), K.devUuidV4(b));
}
for (const bad of [[], [1], new Array(15).fill(0), new Array(17).fill(0), new Array(16).fill(256), new Array(16).fill(-1), new Array(16).fill(1.5)]){
  eq("devUuidV4 非法 " + JSON.stringify(bad), P.devUuidV4(bad), K.devUuidV4(bad));
}
eq("devUuidV4 非数组", P.devUuidV4("x"), K.devUuidV4("x"));
for (const s of ["", "not-a-uuid", "00000000-0000-1000-8000-000000000000",
                 "00000000-0000-4000-c000-000000000000", "00000000-0000-4000-8000-00000000000",
                 "zzzzzzzz-zzzz-4zzz-8zzz-zzzzzzzzzzzz", "00000000-0000-4000-8000-000000000000"]){
  eq("devUuidIsV4 " + JSON.stringify(s), P.devUuidIsV4(s), K.devUuidIsV4(s));
}
// —— ⑪-8-4 进制：手算样例 + **随机大整数往返**（比值，不比抄来的输出）——
const RADIX_SAMPLES = [
  ["0", 10], ["1", 10], ["255", 10], ["-255", 10], ["0xFF", 16], ["0b1010", 2], ["0o17", 8],
  ["ZZ", 36], ["zz", 36], ["-0", 10], ["+42", 10], ["007", 10], ["1 000", 10],
  ["2147483647", 10], ["9007199254740993", 10], ["-9007199254740993", 10],
  ["18446744073709551616", 10], ["340282366920938463463374607431768211456", 10],
  ["11111111", 2], ["377", 8], ["12.5", 10], ["abc", 10], ["9", 8], ["", 10], ["-", 10], ["0x", 16]
];
for (const [input, from] of RADIX_SAMPLES){
  eq("devRadixConvert " + JSON.stringify(input) + " @" + from, P.devRadixConvert(input, from), K.devRadixConvert(input, from));
  for (const to of P.DEV_RADIX_BASES){
    eq(`devRadixConvertTo ${JSON.stringify(input)} ${from}→${to}`, P.devRadixConvertTo(input, from, to), K.devRadixConvertTo(input, from, to));
  }
}
// ⚠️ **随机大整数往返**：用 **BigInt 当裁判**生成输入 → 两边必须解回同一个十进制值
{
  let badRadix = 0;
  for (let t = 0; t < 1500; t++){
    const bits = 1 + Math.floor(Math.random() * 300);
    const x = BigInt("0x" + require("crypto").randomBytes(Math.ceil(bits / 4)).toString("hex")) % (1n << BigInt(bits));
    const neg = Math.random() < 0.5;
    const v = neg ? -x : x;
    const from = P.DEV_RADIX_BASES[t % P.DEV_RADIX_BASES.length];
    const inFrom = v.toString(from).toUpperCase();
    const rp = P.devRadixConvertTo(inFrom, from, 10);
    const rk = K.devRadixConvertTo(inFrom, from, 10);
    const want = (neg && x !== 0n) ? "-" + x.toString(10) : x.toString(10);
    if (!rp.ok || !rk.ok || rp.value !== want || rk.value !== want) badRadix++;
  }
  eq("随机大整数往返 1500 组（BigInt 裁判）必须全对", badRadix, 0);
}

// —— ⑪-9 文本工具族：全角半角 / 去重排序 / 字数统计（二期第十批 · r51）——
// ⚠️ **两边是两份独立实现**（不是抄）→ 这里对拍才有意义。
// ⚠️ **失败路径也要比**（只比成功路径 = 漏掉一半判据）。
// —— ⑪-9-1 规格常量（**表抄错一个字当场被抓**）——
eq("汉字区间表一致", P.DEV_HAN_RANGES, K.DEV_HAN_RANGES);
eq("空白码位表一致", P.DEV_WS_CP, K.DEV_WS_CP);
eq("全角半角方向表一致", P.DEV_FW_DIRS, K.DEV_FW_DIRS);
eq("全角偏移量一致", P.DEV_FULL_OFFSET, K.DEV_FULL_OFFSET);
eq("文本输入上限一致", P.DEV_TEXT_MAX_INPUT, K.DEV_TEXT_MAX_INPUT);
// —— ⑪-9-2 全角 / 半角：大批量文本 × 两个方向 ——
const TEXT_SAMPLES = [
  "", "a", "abc", "ＡＢＣ", "Ａ！～　xyz", "a　b", "全角ＡＢＣ和半角abc",
  "！＂＃＄％＆＇（）＊＋，－．／０１２３４５６７８９：；＜＝＞？＠",
  "中文abc 123 ！", "a😀b", "👍🏽", "\u{20000}", "ẞß", "\uD800", "a\uD800b",
  "ぁ、ｦ℃°豈々〇⺀", "①②③", "　　", "﻿", "﻿abc",
  "ＡＢＣ".repeat(200), "x".repeat(1000)
];
for (const s of TEXT_SAMPLES){
  eq("devFullToHalf " + JSON.stringify(s.slice(0, 16)), P.devFullToHalf(s), K.devFullToHalf(s));
  eq("devHalfToFull " + JSON.stringify(s.slice(0, 16)), P.devHalfToFull(s), K.devHalfToFull(s));
}
// ⚠️ **第三个裁判**：Unicode 的 **NFKC 标准算法**（Node / ICU，与两边都不同源）
//   → 两边的「全角→半角」在 **U+FF01–U+FF5E + U+3000** 上必须与 NFKC 逐码位一致。
{
  let nfkcBad = 0;
  for (let cp = 0xFF01; cp <= 0xFF5E; cp++){
    const ch = String.fromCodePoint(cp);
    const want = ch.normalize("NFKC");
    if (P.devFullToHalf(ch).text !== want || K.devFullToHalf(ch).text !== want) nfkcBad++;
  }
  const ideo = String.fromCodePoint(0x3000);
  if (P.devFullToHalf(ideo).text !== ideo.normalize("NFKC")) nfkcBad++;
  if (K.devFullToHalf(ideo).text !== ideo.normalize("NFKC")) nfkcBad++;
  eq("全角→半角 必须逐码位等于 NFKC（94 个全角码位 + 表意空格）", nfkcBad, 0);
}
// —— ⑪-9-3 去重排序：大批量文本 × **四组开关**（两个开关都要比）——
const DEDUPE_SAMPLES = TEXT_SAMPLES.concat([
  "  Apple\nbanana\napple\n\n  Cherry  \nbanana",
  "b\nA\na\nZ", "😀\n\uFFFD\n𠀀", "1\n10\n2\n20\n3",
  "a\r\nb\rc\nd", "__proto__\nconstructor\ntoString\n__proto__",
  "Ω\nω\nΣ\nσ", "中文\n中文\n英文\n英文", "\n\n\n", "a\n", "单行"
]);
for (const s of DEDUPE_SAMPLES){
  for (const ignoreCase of [true, false]){
    for (const trim of [true, false]){
      eq(`devDedupeSort ${JSON.stringify(s.slice(0, 16))} ${ignoreCase}/${trim}`,
         P.devDedupeSort(s, { ignoreCase, trim }), K.devDedupeSort(s, { ignoreCase, trim }));
    }
  }
}
// ⚠️ **第四个裁判**：**UTF-8 字节序**（Node `Buffer.compare`）—— Unicode 的既定不变式：
//   **UTF-8 的字节序 == 码位序** → 两边的去重结果都必须按字节序递增
//   → 「谁偷偷用了 JS 默认 sort（UTF-16 码元序）」当场被抓。
{
  const byBytes = (a, b) => Buffer.compare(Buffer.from(a, "utf8"), Buffer.from(b, "utf8"));
  let orderBad = 0;
  for (const s of DEDUPE_SAMPLES){
    for (const ignoreCase of [true, false]){
      for (const trim of [true, false]){
        for (const side of [P, K]){
          const lines = side.devDedupeSort(s, { ignoreCase, trim }).lines;
          const keys = lines.map(l => (ignoreCase ? l.toLowerCase() : l));
          for (let i = 1; i < keys.length; i++){
            if (byBytes(keys[i - 1], keys[i]) > 0) orderBad++;
          }
        }
      }
    }
  }
  eq("去重结果必须按 UTF-8 字节序（== 码位序）递增", orderBad, 0);
}
// —— ⑪-9-4 字数统计：大批量文本 ——
for (const s of TEXT_SAMPLES){
  eq("devCharCount " + JSON.stringify(s.slice(0, 16)), P.devCharCount(s), K.devCharCount(s));
}
// —— ⑪-9-5 目录项键名（**名字与结构都要一致**）——
eq("r51 三个目录项键名",
   P.KIT_ITEMS.filter(x => ["fullwidth", "dedupe", "charcount"].indexOf(x.id) >= 0)
              .map(x => [x.id, x.cat, x.route, x.mode, x.status]),
   K.KIT_ITEMS.filter(x => ["fullwidth", "dedupe", "charcount"].indexOf(x.id) >= 0)
              .map(x => [x.id, x.cat, x.route, x.mode, x.status]));

// —— ⑫ 二维码生成（二期第五批 · r46）——
// ⚠️ **失败也要比**（只比成功路径 = 漏掉一半判据）：空内容 / 超容量 → **比 err**。
// ⚠️ **矩阵逐格比**：version/size/mask 对上了但矩阵错了的情况是真实存在的 → 必须比 modules。
// —— ⑫-1 目录项键名 + 规格常量（**名字与值都要一致**）——
eq("qr 目录项键名",
   P.KIT_ITEMS.filter(x => x.id === "qr").map(x => [x.id, x.cat, x.route, x.mode, x.status]),
   K.KIT_ITEMS.filter(x => x.id === "qr").map(x => [x.id, x.cat, x.route, x.mode, x.status]));
eq("二维码规格常量（版本上限 / 容量表 / 静默区 / 导出模块宽）",
   [P.DEV_QR_MAX_VERSION, P.DEV_QR_CAPACITY, P.DEV_QR_QUIET, P.DEV_QR_EXPORT_CELL],
   [K.DEV_QR_MAX_VERSION, K.DEV_QR_CAPACITY, K.DEV_QR_QUIET, K.DEV_QR_EXPORT_CELL]);
// ⚠️ 实现侧**没有导出** DEV_QR_ERR / DEV_QR_EMPTY_ERR（只在模块内可见）→ 不能比常量。
//    改成比「原型导出的常量」与「实现**实际返回**的错误码」→ 判据等价，且不依赖实现侧的导出面。
eq("二维码错误码值（原型常量 vs 实现实际返回的错误码）",
   [P.E_QR_EMPTY, P.E_QR_TOO_LONG, P.DEV_QR_EMPTY_ERR, P.DEV_QR_ERR],
   [K.devQrEncode("", { ecc: "L" }).err, K.devQrEncode("y".repeat(272), { ecc: "L" }).err,
    K.devQrEncode("", { ecc: "L" }).err, K.devQrEncode("y".repeat(272), { ecc: "L" }).err]);
// —— ⑫-2 布局几何（各版本尺寸 × 各台面边长 × 各导出模块宽）——
for (const size of [21, 25, 29, 33, 37, 41, 45, 49, 53, 57]){
  for (const stage of [80, 100, 200, 240, 300, 320, 375, 414, 600, 800, 1000]){
    eq("devQrLayout " + size + " stage=" + stage, P.devQrLayout(size, { stage: stage }), K.devQrLayout(size, { stage: stage }));
  }
  for (const cell of [1, 2, 4, 8, 10, 12, 20]){
    eq("devQrLayout " + size + " cell=" + cell, P.devQrLayout(size, { cell: cell }), K.devQrLayout(size, { cell: cell }));
  }
  eq("devQrLayout " + size + " 无参数", P.devQrLayout(size), K.devQrLayout(size));
  eq("devQrLayout " + size + " 非法 size", P.devQrLayout(0, { stage: 300 }), K.devQrLayout(0, { stage: 300 }));
}
// —— ⑫-3 编码结果（大批量；**成功比矩阵、失败比错误码**）——
const qrCompare = (label, text, ecc) => {
  const a = P.devQrEncode(text, { ecc: ecc });
  const b = K.devQrEncode(text, { ecc: ecc });
  eq("devQrEncode " + label + " · 成功与否 + 错误码", [a.ok, a.err || null], [b.ok, b.err || null]);
  if (!a.ok || !b.ok) return;                    // 失败侧**没有矩阵可比** → 比错误码就够
  eq("devQrEncode " + label + " · version", a.version, b.version);
  eq("devQrEncode " + label + " · size", a.size, b.size);
  eq("devQrEncode " + label + " · ecc", a.ecc, b.ecc);
  eq("devQrEncode " + label + " · mask", a.mask, b.mask);
  eq("devQrEncode " + label + " · 整幅矩阵（逐格）", a.modules, b.modules);
};
// —— 长度阶梯（**每个容量边界都踩一脚**：1/16/17/18/52/53/84/106/133/134/229/230/270/271/272 字节）——
const QR_LENGTHS = [1, 16, 17, 18, 52, 53, 84, 106, 133, 134, 229, 230, 270, 271, 272];
for (const len of QR_LENGTHS){
  for (const ecc of ["L", "M"]){
    qrCompare(len + " 字节 / " + ecc, "x".repeat(len), ecc);
  }
}
// —— 空内容（两种失败之一）——
for (const ecc of ["L", "M"]) qrCompare("空串 / " + ecc, "", ecc);
qrCompare("null / L", null, "L");
qrCompare("undefined / M", undefined, "M");
// —— 内容形态：中英混排 / emoji（4 字节 UTF-8）/ URL / 纯数字 / 空白字符 ——
const QR_TEXTS = [
  "A", "1", "HELLO WORLD", "hello world", "中文测试", "中英mixed混排123",
  "😀", "😀 emoji 混排", "👨‍👩‍👧‍👦 家族 emoji", "\u{10FFFF}", "\uD800", "\uDC00",
  "https://example.com/a?b=1&c=2#frag", "http://a.cn/x", "www.example.com",
  "0123456789012345678901234567890123456789", "  空格  ", "\n换行\n",
  "tab\t制表", "混合 mixed 123 😀 https://a.b/c?d=e"
];
for (const t of QR_TEXTS){
  for (const ecc of ["L", "M"]) qrCompare(JSON.stringify(t).slice(0, 22) + " / " + ecc, t, ecc);
}
// —— 随机串（固定种子 → 可复现；两边必须给出同一张码）——
let qrSeed = 20261025;
const qrRnd = () => { qrSeed = (qrSeed * 1103515245 + 12345) % 2147483648; return qrSeed / 2147483648; };
const QR_ALPHA = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_./:?=&%#";
for (let i = 0; i < 40; i++){
  const len = 1 + Math.floor(qrRnd() * 200);
  let s = "";
  for (let j = 0; j < len; j++) s += QR_ALPHA[Math.floor(qrRnd() * QR_ALPHA.length)];
  qrCompare("随机 " + i + "（" + len + " 字节）/ L", s, "L");
  qrCompare("随机 " + i + "（" + len + " 字节）/ M", s, "M");
}

// —— ⑬ 亲戚关系（二期第六批 · r47）——
// ⚠️ **对拍必须真的 require 小程序端那份**（仓库既定做法：原型侧断言脚本跨目录读小程序端 L1 做对账）。
// ⚠️ **逐条列出不一致的链**（不只给个数）→ 让人能直接照着改。
// ⚠️ **失败也要比**（只比成功路径 = 漏掉一半判据）：不认识的关系 / 超深 / 算不了 → **比 err**。
const KIN_DATA = require(path.join(ROOT, "miniprogram", "i18n", "kinship-data.js"));

const kinDiffs = [];
let kinGroups = 0, kinSame = 0;
const kinSexText = (s) => (s === 1 ? "男" : s === 0 ? "女" : "不限");
/** 比一条链：**成功与否 + 错误码 + 词条 + 反向词条** 四项都要一样。 */
function kinCmp(chain, mySex){
  const a = P.kinshipResolve(chain, { mySex: mySex });
  const b = K.kinshipResolve(chain, { mySex: mySex });
  const pick = (r) => JSON.stringify({
    ok: r.ok, err: r.err || null,
    termIds: r.termIds || null, reverseIds: r.reverseIds || null,
    reverseOk: !!r.reverseOk
  });
  kinGroups++;
  const sa = pick(a), sb = pick(b);
  if (sa === sb){ kinSame++; return; }
  kinDiffs.push("「" + chain + "」（我" + kinSexText(mySex) + "）：原型 " + sa + " ≠ 实现 " + sb);
  eq("kinshipResolve 「" + chain + "」（我" + kinSexText(mySex) + "）", sa, sb);
}
// —— ⑬-1 词表 / 常量（**中文措辞也要一致** → 词表漂了当场抓出来）——
eq("亲戚词条表（id → 中文，75 条）", P.KIN_TERMS, KIN_DATA.terms);
eq("原子标签表（原子 → 中文，12 条）", P.KIN_ATOM_LABELS, KIN_DATA.atoms);
eq("词条 id → 规范链（75 条）", P.KIN_ROLE_CHAINS, K.KIN_ROLE_CHAINS);
eq("原子表（12 条）", P.KIN_ATOMS, K.KIN_ATOMS);
eq("亲戚错误码（比值不比名）", P.KIN_ERR, K.KIN_ERR);
eq("亲戚深度上限", P.KIN_MAX_DEPTH, K.KIN_MAX_DEPTH);
// —— ⑬-2 词条 id **两端一一对应**（少一条 → 渲染成空白；多一条 → 死数据）——
eq("词条 id 集合一致", Object.keys(P.KIN_TERMS).sort(), Object.keys(KIN_DATA.terms).sort());
eq("规范链 id 集合一致", Object.keys(P.KIN_ROLE_CHAINS).sort(), Object.keys(K.KIN_ROLE_CHAINS).sort());
// —— ⑬-3 全量短链（**长度 1~3 的全部链** × 三种性别）——
// ⚠️ 12³ = 1728 条 3 层链全跑 → 不抽样（抽样的对拍 = 漏检）。
const KIN_ATOM_KEYS = Object.keys(P.KIN_ATOMS);
const kinChains = [];
for (const a of KIN_ATOM_KEYS){
  kinChains.push([a]);
  for (const b of KIN_ATOM_KEYS){
    kinChains.push([a, b]);
    for (const c of KIN_ATOM_KEYS) kinChains.push([a, b, c]);
  }
}
for (const ch of kinChains){
  for (const mySex of [-1, 1, 0]) kinCmp(ch.join(","), mySex);
}
// —— ⑬-4 四层链（曾祖辈那一层 + 归并后的祖辈）——
const KIN_DEEP4 = [];
for (const a of KIN_ATOM_KEYS) for (const b of KIN_ATOM_KEYS) for (const c of KIN_ATOM_KEYS){
  KIN_DEEP4.push([a, b, c, "f"], [a, b, c, "m"], [a, b, c, "s"], [a, b, c, "d"]);
}
for (const ch of KIN_DEEP4) for (const mySex of [-1, 1, 0]) kinCmp(ch.join(","), mySex);
// —— ⑬-5 错误路径（**失败也要比错误码**）——
for (const bad of ["f,zz", "zz", "f,,f", "f,f,f,f,f", "f,f,f,f,f,f", "h,s", "f,xs,w", "ob,zz", "", " , "]){
  for (const mySex of [-1, 1, 0]) kinCmp(bad, mySex);
}
for (const bad of [123, null, undefined, {}, true, ["f", 123], ["f", ""]]){
  kinGroups++;
  const a = P.kinshipResolve(bad, { mySex: -1 });
  const b = K.kinshipResolve(bad, { mySex: -1 });
  const sa = JSON.stringify({ ok: a.ok, err: a.err || null });
  const sb = JSON.stringify({ ok: b.ok, err: b.err || null });
  if (sa === sb) kinSame++;
  else {
    kinDiffs.push("入参 " + JSON.stringify(bad) + "：原型 " + sa + " ≠ 实现 " + sb);
    eq("kinshipResolve 入参 " + JSON.stringify(bad), sa, sb);
  }
}
// —— ⑬-6 词条 → 规范链（两端同一条词条必须给出同一条链）——
for (const id of Object.keys(P.KIN_ROLE_CHAINS)){
  eq("kinshipChainOfTerm " + id, P.kinshipChainOfTerm(id), K.kinshipChainOfTerm(id));
}
// —— ⑬-7 本轮补丁的**关键用例**（**期望值写死**，不抄任何一边的输出）——
// ⚠️ 补丁 A：性别未知 → 男女两档都列。期望值来自**独立裁判 `relationship.js`（MIT）的实测输出**。
const KIN_PATCH_A = [
  ["xb",       -1, ["K.SIB_M_Y","K.SIB_F_Y","K.SIB_M_E","K.SIB_F_E"]],
  ["ob",       -1, ["K.SIB_M_Y","K.SIB_F_Y"]],
  ["f,xb,s",   -1, ["K.C_PAT_M_Y","K.C_PAT_F_Y","K.C_PAT_M_E","K.C_PAT_F_E"]],
  ["xb,w",     -1, ["K.IW_SIB_M_E","K.IW_SIB_M_Y","K.IW_SIB_M_E_F","K.IW_SIB_M_Y_F"]],
  ["os,s",     -1, ["K.JIU_UNCLE","K.YI_AUNT"]]
];
KIN_PATCH_A.forEach(([chain, mySex, want]) => {
  eq("补丁 A（性别未知两档都列）「" + chain + "」· 原型", P.kinshipResolve(chain, { mySex: mySex }).reverseIds, want);
  eq("补丁 A（性别未知两档都列）「" + chain + "」· 实现", K.kinshipResolve(chain, { mySex: mySex }).reverseIds, want);
});
// ⚠️ 补丁 B：4 层直系祖先 → **如实报错**（不是「算得出 id 但没词」→ 界面一片空白）。
eq("补丁 B（4 层直系祖先）· 原型", P.kinshipResolve("f,f,f,f").err, "E_KIN_UNSUPPORTED");
eq("补丁 B（4 层直系祖先）· 实现", K.kinshipResolve("f,f,f,f").err, "E_KIN_UNSUPPORTED");
eq("补丁 B（4 层直系祖先）· 原型 ok=false", P.kinshipResolve("f,f,f,f").ok, false);
eq("补丁 B（4 层直系祖先）· 实现 ok=false", K.kinshipResolve("f,f,f,f").ok, false);
// ⚠️ **归并后 ≤3 层直系的必须照常算得出**（别把「层数多」和「层数深」搞混）——
eq("补丁 B（归并后 3 层直系）· 原型", P.kinshipResolve("f,ob,m,f").termIds, ["K.ANC_FMF"]);
eq("补丁 B（归并后 3 层直系）· 实现", K.kinshipResolve("f,ob,m,f").termIds, ["K.ANC_FMF"]);
eq("5 层 → 两侧都 E_KIN_DEPTH · 原型", P.kinshipResolve("f,f,f,f,f").err, "E_KIN_DEPTH");
eq("5 层 → 两侧都 E_KIN_DEPTH · 实现", K.kinshipResolve("f,f,f,f,f").err, "E_KIN_DEPTH");
// —— ⑬-9 **补丁 4：长链不许被静默截断**（r47 实测抓到的最严重缺陷）——
// ⚠️ 缺陷本体：只认固定段数的分支**没检查链是否被完整消费** → 链更长时**只答前缀**
//   → 用户叠了三层，拿到的是两层的称呼 = **界面说谎**。
// ⚠️ **期望值写死**（不抄任何一边的输出）；两侧都要给同样的结果。
const KIN_TRUNC_CASES = [
  "ob,s,f", "f,ob,s,f", "s,s,f", "h,f,f", "ob,s,m", "s,s,m", "f,ob,s,m",
  "ob,s,s", "xb,w,f", "ob,xb,f", "f,ob,w,f", "f,xb,s,f", "s,w,f"
];
KIN_TRUNC_CASES.forEach((chain) => {
  eq("补丁 4（长链如实报错）「" + chain + "」· 原型", P.kinshipResolve(chain, { mySex: 1 }).err, "E_KIN_UNSUPPORTED");
  eq("补丁 4（长链如实报错）「" + chain + "」· 实现", K.kinshipResolve(chain, { mySex: 1 }).err, "E_KIN_UNSUPPORTED");
});
// ⚠️ **不受此限的两条必须照常算得出**（直系祖先 / 归并 —— 它们本来就消费整条链）——
eq("补丁 4（3 段表兄弟姐妹仍算得出）· 原型", P.kinshipResolve("f,ob,s").termIds, ["K.C_PAT_M_E","K.C_PAT_M_Y"]);
eq("补丁 4（3 段表兄弟姐妹仍算得出）· 实现", K.kinshipResolve("f,ob,s").termIds, ["K.C_PAT_M_E","K.C_PAT_M_Y"]);
eq("补丁 4（归并成 3 层直系仍算得出）· 原型", P.kinshipResolve("f,ob,m,f").termIds, ["K.ANC_FMF"]);
eq("补丁 4（归并成 3 层直系仍算得出）· 实现", K.kinshipResolve("f,ob,m,f").termIds, ["K.ANC_FMF"]);
eq("补丁 4（3 层直系祖先仍算得出）· 原型", P.kinshipResolve("f,f,f").termIds, ["K.ANC_FFF"]);
eq("补丁 4（3 层直系祖先仍算得出）· 实现", K.kinshipResolve("f,f,f").termIds, ["K.ANC_FFF"]);
// —— ⑬-10 **不变量（两侧各查一遍）**：可算的链的结果不得等于某个真前缀的结果 ——
// ⚠️ **穷举长度 2~4 的全部链**（22,608 条）→ 逐条与其每个真前缀比。
{
  const atoms = Object.keys(P.KIN_ATOMS);
  const all = [];
  for (const a of atoms){
    for (const b of atoms){
      all.push([a, b]);
      for (const c of atoms){
        all.push([a, b, c]);
        for (const d of atoms) all.push([a, b, c, d]);
      }
    }
  }
  const trunc = (fn) => {
    const out = [];
    for (const ch of all){
      const full = fn(ch);
      if (!full.ok) continue;
      for (let k = 1; k < ch.length; k++){
        const pre = fn(ch.slice(0, k));
        if (!pre.ok) continue;
        if (pre.termIds.join(",") === full.termIds.join(",")) out.push(ch.join(","));
      }
    }
    return out;
  };
  const pv = trunc((ch) => P.kinshipResolve(ch, { mySex: 1 }));
  const kv = trunc((ch) => K.kinshipResolve(ch, { mySex: 1 }));
  eq("不变量：原型侧没有「结果 == 真前缀结果」的链", pv.slice(0, 5), []);
  eq("不变量：实现侧没有「结果 == 真前缀结果」的链", kv.slice(0, 5), []);
  eq("不变量：穷举链数 = 12²+12³+12⁴", all.length, 22608);
}
// —— ⑬-11 报告（**不一致逐条列出来**，不只给个数）——
console.log("亲戚关系对拍：" + kinSame + " 组一致 / " + kinDiffs.length + " 组不一致（共 " + kinGroups + " 组）");
if (kinDiffs.length){
  console.log("—— 不一致的链（逐条）——");
  kinDiffs.forEach((d) => console.log("✗ " + d));
}

// —— ⑭ 农历 / 干支生肖 / 节气 / 星座（二期第七批 · r48）——
// ⚠️ **对拍必须真的 require 小程序端那份**：`miniprogram/utils/lunar.js` 是纯 CommonJS → 可直接 require。
// ⚠️ **全量逐日，不抽样**：1901-01-01 ~ 2100-12-31 共 73049 天 × 13 个字段。
//    （抽样的对拍 = 漏检；这张表 200 年 × 24 节气，抽样根本看不出错位。）
// ⚠️ **对拍只能证明「两边一致」，证明不了「两边都对」** → 另附 ⑭-2 的**外部已知答案**兜底。
const LUNAR_IMPL = require(path.join(ROOT, "miniprogram", "utils", "lunar.js"));
const LUNAR_I18N = require(path.join(ROOT, "miniprogram", "i18n", "lunar-data.js"));

/** 逐日要比的字段（**结构 + 数值全比**；表里的展示名在 ⑭-1 单独比表）。 */
const LUNAR_FIELDS = [
  "lunarYear", "lunarMonth", "lunarDay", "isLeapMonth",
  "ganzhiYear", "ganzhiMonth", "ganzhiDay", "zodiac",
  "termIndex", "nextTermIndex", "nextTermDays", "prevTermIndex", "prevTermDays",
  "constellation"
];
const lunarDiffs = [];
let lunarDays = 0, lunarFieldCmp = 0, lunarSame = 0;
/** 比一天：13 个字段逐个比；不一致的**逐条列出来**（不只给个数）。 */
function lunarCmp(y, m, d){
  const a = P.lunarFromDate(y, m, d);
  const b = LUNAR_IMPL.lunarFromDate(y, m, d);
  lunarDays++;
  const bad = [];
  LUNAR_FIELDS.forEach((f) => {
    lunarFieldCmp++;
    const sa = JSON.stringify(a[f]), sb = JSON.stringify(b[f]);
    if (sa !== sb) bad.push(f + "：原型 " + sa + " ≠ 实现 " + sb);
  });
  if (!bad.length){ lunarSame++; return; }
  lunarDiffs.push(y + "-" + m + "-" + d + " → " + bad.join("；"));
  eq("lunarFromDate " + y + "-" + m + "-" + d, a, b);
}
// —— ⑭-1 全量逐日对拍（73049 天 × 13 字段）——
for (let y = 1901; y <= 2100; y++){
  const leapY = (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
  const md = [31, leapY ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  for (let m = 1; m <= 12; m++){
    for (let d = 1; d <= md[m - 1]; d++) lunarCmp(y, m, d);
  }
}
// —— ⑭-2 **外部已知答案**（独立手算 / 第三方口径：ICU 中国历 = 国标 GB/T 33661-2017）——
//    ⚠️ **不是抄任何一边的输出**：这 5 个是与本仓库两份实现**无关**的第三方答案
//    （2026-10-25 = 九月十六；2025-07-25 = 闰六月初一；2033-12-22 = 闰十一月初一；
//      1900-01-31 = 正月初一；1901-01-01 = 十一月十一）。
const LUNAR_KNOWN = [
  // [公历年, 公历月, 公历日, 期望农历年, 期望月号, 期望日号, 是否闰月, 期望干支年, 期望生肖, 期望星座]
  [2026, 10, 25, 2026, 9, 16, false, "丙午", "马", "天蝎"],
  [2025, 7, 25,  2025, 6, 1,  true,  "乙巳", "蛇", "狮子"],
  [2033, 12, 22, 2033, 11, 1, true,  "癸丑", "牛", "摩羯"],
  [1900, 1, 31,  1900, 1, 1,  false, "庚子", "鼠", "水瓶"],
  [1901, 1, 1,   1900, 11, 11, false, "庚子", "鼠", "摩羯"]
];
LUNAR_KNOWN.forEach(([y, m, d, ly, lm, ld, leap, gz, zo, cs]) => {
  const a = P.lunarView(y, m, d);
  const b = LUNAR_IMPL.lunarFromDate(y, m, d);
  eq("已知答案 " + y + "-" + m + "-" + d + " 的农历年月日（原型）", [a.lunarYear, a.lunarMonth, a.lunarDay], [ly, lm, ld]);
  eq("已知答案 " + y + "-" + m + "-" + d + " 的农历年月日（实现）", [b.lunarYear, b.lunarMonth, b.lunarDay], [ly, lm, ld]);
  eq("已知答案 " + y + "-" + m + "-" + d + " 是否闰月（两端）", [a.isLeapMonth, b.isLeapMonth], [leap, leap]);
  eq("已知答案 " + y + "-" + m + "-" + d + " 的干支年（两端）", [a.ganzhiYear, LUNAR_I18N.ganzhi[b.ganzhiYear]], [gz, gz]);
  eq("已知答案 " + y + "-" + m + "-" + d + " 的生肖（两端）", [a.zodiac, LUNAR_I18N.zodiac[b.zodiac]], [zo, zo]);
  eq("已知答案 " + y + "-" + m + "-" + d + " 的星座（两端）", [a.constellation, LUNAR_I18N.constellations[b.constellation]], [cs, cs]);
});
// —— ⑭-3 **中文表也要一致**（原型侧带中文表，实现侧在 i18n 里 → 词表漂了当场抓出来）——
eq("干支 60 表（原型 ↔ 实现 i18n）", P.LUNAR_GANZHI, LUNAR_I18N.ganzhi);
eq("生肖 12 表（原型 ↔ 实现 i18n）", P.LUNAR_ZODIAC, LUNAR_I18N.zodiac);
eq("节气 24 表（原型 ↔ 实现 i18n）", P.LUNAR_TERM_NAMES, LUNAR_I18N.terms);
eq("农历月名（原型 ↔ 实现 i18n）", P.LUNAR_MONTH_NAMES, LUNAR_I18N.monthNames);
eq("农历日名（原型 ↔ 实现 i18n）", P.LUNAR_DAY_NAMES, LUNAR_I18N.dayNames);
eq("星座 12 表（原型 ↔ 实现 i18n）", P.LUNAR_CONSTELLATIONS, LUNAR_I18N.constellations);
eq("星期 7 表（原型 ↔ 实现 i18n）", P.LUNAR_WEEKDAYS, LUNAR_I18N.weekdays);
eq("口径说明三条（原型 ↔ 实现 i18n：文案漂了也要抓出来）",
   [P.LUNAR_NOTES.scope, P.LUNAR_NOTES.source, P.LUNAR_NOTES.noYiJi],
   [LUNAR_I18N.ui.noteScope, LUNAR_I18N.ui.noteSource, LUNAR_I18N.ui.noteNoYiJi]);
eq("农历错误码（原型 ↔ 实现）", P.LUNAR_ERR, LUNAR_IMPL.LUNAR_ERR);
eq("农历表覆盖范围（原型 ↔ 实现）", [P.LUNAR_Y0, P.LUNAR_Y1], [LUNAR_IMPL.LUNAR_Y0, LUNAR_IMPL.LUNAR_Y1]);
// —— ⑭-4 **错误路径也要比**（只比成功路径 = 漏掉一半判据）——
[[1900, 1, 30], [1900, 1, 31], [2100, 12, 31], [2101, 1, 1],
 [2026, 2, 30], [2026, 13, 1], [2026, 0, 5], [2026, 1, 0],
 [1900, 2, 29], [2000, 2, 29], [2024, 2, 29], [2024, 2, 30]].forEach(([y, m, d]) => {
  const a = P.lunarFromDate(y, m, d), b = LUNAR_IMPL.lunarFromDate(y, m, d);
  eq("农历错误路径 " + y + "-" + m + "-" + d + "（原型 ↔ 实现）", [a.ok, a.err || null], [b.ok, b.err || null]);
});
// —— ⑭-5 报告（**不一致逐条列出来**，不只给个数）——
console.log("农历对拍：" + lunarDays + " 天（1901-01-01 ~ 2100-12-31）× " + LUNAR_FIELDS.length +
            " 字段 = " + lunarFieldCmp + " 次比较 → " + lunarSame + " 天全一致 / " + lunarDiffs.length + " 天不一致");
if (lunarDiffs.length){
  console.log("—— 不一致的日期（逐条，最多列 20 条）——");
  lunarDiffs.slice(0, 20).forEach((d) => console.log("✗ " + d));
}

console.log("对拍了 " + n + " 组（农历的 " + lunarFieldCmp + " 次逐字段比较另计，见上一行）");
if (bad === 0){
  console.log("✅ 原型与实现逐项一致（换算 / BMI / 日期 / 随机 / 图像几何 / 压缩 / 目录结构 / 证件照族 / 拼豆族 / 开发者工具族 / 二维码生成 / 亲戚关系 / 农历干支）");
  process.exit(0);
}
console.log("❌ " + bad + " 处不一致 —— **两边一起改**，别只改一边");
process.exit(1);
