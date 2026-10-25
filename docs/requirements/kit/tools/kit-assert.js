// 百宝箱 L1 纯逻辑层 · 独立手算的断言（期望值不抄实现输出）
//
// 跑法：node docs/requirements/kit/tools/kit-assert.js
//
// ⚠️ 纪律：**期望值一律独立手算**，不要「跑一遍原型再抄它的输出」——
//    那样实现错了断言也跟着错，变成**恒真的假绿**。
// ⚠️ 纪律：改 core.js 的算法后**必须重跑**本文件。
const path = require("path");
const fs = require("fs");
const CORE = path.join(__dirname, "..", "prototypes", "core.js");
const K = require(CORE);

let pass = 0, fail = 0;
function eq(name, got, want){
  const ok = (typeof want === "number" ? Math.abs(got - want) < 1e-9 : got === want);
  if (ok) { pass++; }
  else { fail++; console.log(`✗ ${name}: 实得 ${JSON.stringify(got)}，期望 ${JSON.stringify(want)}`); }
}
function truthy(name, v){ if (v) pass++; else { fail++; console.log(`✗ ${name}: 期望真值，实得 ${JSON.stringify(v)}`); } }

// ---- 目录表 ----
eq("目录项 14 条（v1.0 的 10 + 二期第一批 2 + 二期第二批 2）", K.KIT_ITEMS.length, 14);
eq("二维码是占位", K.findItem("qr").status, "planned");
eq("搜索『压缩』命中 1", K.searchItems("压缩").length, 1);
eq("搜索『压缩』= compress", K.searchItems("压缩")[0].id, "compress");
eq("搜索『水印』命中 1", K.searchItems("水印")[0].id, "watermark");
eq("搜索『房贷』命中 1", K.searchItems("房贷")[0].id, "mortgage");
eq("搜索『定投』命中 1", K.searchItems("定投")[0].id, "invest");
eq("搜索无命中", K.searchItems("zzzz").length, 0);
eq("分类 calc 共 6 项", K.searchItems("", "calc").length, 6);
eq("分类 image 共 5 项（压缩/尺寸/水印 + 证件照 2）", K.searchItems("", "image").length, 5);
eq("推荐区 6 项", K.recommendedItems("all", 6).length, 6);
eq("推荐区不占 planned", K.recommendedItems("all", 6).filter(i => i.status !== "live").length, 0);
eq("每项都有关键词", K.KIT_ITEMS.filter(i => !(i.kw && i.kw.length)).length, 0);
eq("id 唯一", new Set(K.KIT_ITEMS.map(i => i.id)).size, 14);

// ---- 单位换算（独立手算）----
eq("1m → 100cm", K.convert(1, "length", "m", "cm"), 100);
eq("1km → 1000m", K.convert(1, "length", "km", "m"), 1000);
eq("1kg → 2 斤", K.convert(1, "weight", "kg", "jin"), 2);
eq("1斤 → 500g", K.convert(1, "weight", "jin", "g"), 500);
eq("1m² → 0.0015 亩", K.convert(1, "area", "m2", "mu"), 0.0015);
eq("1l → 1000ml", K.convert(1, "volume", "l", "ml"), 1000);
eq("1MB → 1024KB", K.convert(1, "storage", "mb", "kb"), 1024);
eq("1h → 60min", K.convert(1, "time", "h", "min"), 60);
eq("1h → 3600s", K.convert(1, "time", "h", "s"), 3600);
eq("跨类不可换算", K.convert(1, "length", "m", "kg"), null);
eq("100°C → 212°F", K.convertTemp(100, "c", "f"), 212);
eq("32°F → 0°C", K.convertTemp(32, "f", "c"), 0);
eq("0°C → 273.15K", K.convertTemp(0, "c", "k"), 273.15);
eq("36.6°C → 97.88°F", K.convertTemp(36.6, "c", "f"), 97.88);
eq("fmt 去尾零", K.fmtNum(0.5), "0.5");
eq("fmt 4 位", K.fmtNum(1 / 3), "0.3333");
eq("fmt 温度 1 位", K.fmtTemp(36.6), "36.6");

// ---- BMI（WS/T 428-2013 中国成人标准）----
truthy("BMI 70/175 ≈ 22.86", Math.abs(K.calcBMI(70, 175) - 22.857142857) < 1e-6);
truthy("BMI 85/170 ≈ 29.41", Math.abs(K.calcBMI(85, 170) - 29.411764706) < 1e-6);
eq("BMI 分级 22.9 正常", K.bmiLevel(22.9).label, "正常");
eq("BMI 分级 29.4 肥胖", K.bmiLevel(29.4).label, "肥胖");
eq("BMI 分级 24.0 超重", K.bmiLevel(24.0).label, "超重");
eq("BMI 分级 18.5 正常", K.bmiLevel(18.5).label, "正常");
eq("BMI 分级 18.4 过轻", K.bmiLevel(18.4).label, "体重过轻");
eq("BMI 分级 28.0 肥胖", K.bmiLevel(28.0).label, "肥胖");
eq("BMI 身高 20cm 非法", K.calcBMI(70, 20), null);
eq("BMI 身高 0 非法", K.calcBMI(70, 0), null);

// ---- 日期间隔（2026-10-01 是周四，手算：Oct2..Oct8 含 Fri/Mon/Tue/Wed/Thu = 5 个工作日）----
eq("10-01→10-08 相差 7 天", K.dateDiff("2026-10-01", "2026-10-08").days, 7);
eq("10-01→10-08 工作日 5 天", K.dateDiff("2026-10-01", "2026-10-08").workdays, 5);
eq("同日相差 0", K.dateDiff("2026-10-01", "2026-10-01").days, 0);
eq("反向为负", K.dateDiff("2026-10-08", "2026-10-01").days, -7);
eq("非法日期 null", K.dateDiff("2026-13-01", "2026-10-08"), null);
eq("非法日期 2/30 null", K.dateDiff("2026-02-30", "2026-10-08"), null);
eq("距今天数", K.daysFromToday("2026-10-25", "2026-12-31"), 67);
eq("生日还有 67 天", K.daysToBirthday("2026-10-25", "2026-12-31"), 67);
eq("生日已过 → 跨年", K.daysToBirthday("2026-10-25", "2026-10-01"), 341);

// ---- 选择困难（可复现）----
const a = K.pickBySeed(["甲", "乙", "丙"], "seed-1");
const b = K.pickBySeed(["甲", "乙", "丙"], "seed-1");
eq("同种子同结果", a.item, b.item);
eq("同种子同序号", a.index, b.index);
truthy("候选去重", K.pickBySeed(["甲", "甲", "乙"], "s").total === 2);
eq("空候选 null", K.pickBySeed([], "s"), null);
truthy("换一个 = 种子+1", K.nextSeed(5) === 6);
truthy("序号落在候选范围内", (()=>{
  const p = K.pickBySeed(["甲","乙","丙"], "seed-1");
  return p.index >= 0 && p.index < 3 && p.item === ["甲","乙","丙"][p.index];
})());
// ⚠️ 原来这条写的是 `... || true` → **恒真的假绿**（永远通过，测不出任何东西）。
//    换成**真能证伪**的性质：换种子必须真的换得出不同结果（退化哈希会挂）。
truthy("换种子能换出不同结果（100 个种子 ≥ 2 种结果）", (()=>{
  const set = new Set();
  for (let s = 1; s <= 100; s++) set.add(K.pickBySeed(["甲","乙","丙","丁","戊","己","庚","辛","壬","癸"], "seed-"+s).item);
  return set.size >= 2;
})());

// ---- 图片几何 ----
eq("降采样 8000×6000", K.fitWithin(8000, 6000, 4096).w, 4096);
eq("降采样 8000×6000 高", K.fitWithin(8000, 6000, 4096).h, 3072);
eq("小图不缩", K.fitWithin(800, 600, 4096).shrunk, false);
const g = K.splitGrid(100, 101, 3);
eq("切图 9 格", g.length, 9);
eq("切图面积守恒", g.reduce((s, c) => s + c.w * c.h, 0), 100 * 101);
eq("切图首格 x", g[0].x, 0);
eq("切图序号连续", g.map(c => c.index).join(","), "1,2,3,4,5,6,7,8,9");
const sp = K.stitchPlan([{w:100,h:200},{w:100,h:100}], {gap:10});
eq("拼接统一宽", sp.width, 100);
eq("拼接总高（含间距）", sp.totalHeight, 310);
eq("拼接第二块 top", sp.parts[1].top, 210);
eq("拼接不超限", sp.overflow, false);
truthy("超长拼接标记 overflow", K.stitchPlan([{w:100,h:9000}], {gap:0}).overflow === true);
eq("预设一寸照宽", K.findPreset("p1").w, 295);
eq("压缩策略 5 次", K.squeezePlan(200).maxTries, 5);
eq("输出格式闭集", K.isOutputFormat("jpg"), true);
eq("非法格式", K.isOutputFormat("gif"), false);

// ---- 房贷（二期第一批 · r41）----
// ⚠️ 期望值**独立手算**，不抄实现输出。
const mg0 = K.mortgagePlan({ principal: 120000, years: 10, annualRate: 0, method: "equal" });
eq("房贷 0% 月供 = P/n", mg0.first, 1000);
eq("房贷 0% 总还款 = 本金", mg0.totalPay, 120000);
eq("房贷 0% 总利息 = 0", mg0.totalInterest, 0);
// 手算：M = 1000 × 0.01 × 1.12682503013 / 0.12682503013 = 88.84878868
truthy("房贷等额本息月供 88.8487887", Math.abs(K.mortgagePlan({principal:1000, years:1, annualRate:12, method:"equal"}).first - 88.8487887) < 1e-6);
// 手算：每月本金 100；第 k 期利息 = (1200 − 100(k−1)) × 1% = 13−k → 12,…,1（和 78）
const mgp = K.mortgagePlan({ principal: 1200, years: 1, annualRate: 12, method: "principal" });
eq("房贷等额本金首月 112", mgp.first, 112);
eq("房贷等额本金末期 101", mgp.last, 101);
eq("房贷等额本金总利息 78", mgp.totalInterest, 78);
eq("房贷等额本金总还款 1278", mgp.totalPay, 1278);
eq("房贷本金 ≤ 0 → null", K.mortgagePlan({principal:0, years:30, annualRate:3.5}), null);
eq("房贷年限 51 → null", K.mortgagePlan({principal:100, years:51, annualRate:3.5}), null);
eq("房贷利率 31% → null", K.mortgagePlan({principal:100, years:30, annualRate:31}), null);
// 末期结清：期末剩余本金必须**精确为 0**
// ⚠️ **阈值必须严格（1e-12）** —— 实测：末期不结清时残差是 1e-9~1e-8 量级
//   → 用 1e-6 的松阈值照样绿 → 判据不具区分力（假绿）。
{
  const pl = K.mortgagePlan({ principal: 1000000, years: 30, annualRate: 4.9, method: "equal" });
  let rem = 1000000;
  for (const s of pl.schedule){ rem -= s.principal; }
  truthy("房贷末期结清（期末剩余本金 = 0）", Math.abs(rem) < 1e-12);
}

// ---- 复利定投（二期第一批 · r41）----
const iv0 = K.investPlan({ monthly: 1000, years: 10, annualRate: 0 });
eq("定投 0% 终值 = 月投×期数", iv0.future, 120000);
eq("定投 0% 累计投入", iv0.principal, 120000);
// 手算：(1.12)^(1/12) − 1 = 0.0094887929 → 系数 = 0.12 ÷ 0.0094887929 = 12.6464979
truthy("定投几何月率终值 12646.4979", Math.abs(K.investPlan({monthly:1000, years:1, annualRate:12}).future - 12646.4979) < 0.05);
// 手算：i = 0.0040741238；(1+i)^120 = 1.05^10 = 1.6288946268；系数 154.3631613 → 每月 ≈ 6478.23
const ivt = K.investTarget({ target: 1000000, years: 10, annualRate: 5 });
truthy("定投目标倒推 ≈ 6478/月", ivt.monthly > 6400 && ivt.monthly < 6600);
truthy("定投目标倒推是反函数", Math.abs(K.investPlan({monthly:ivt.monthly, years:10, annualRate:5}).future - 1000000) < 1e-6);
eq("定投月投 −1 → null", K.investPlan({monthly:-1, years:10, annualRate:5}), null);
eq("定投年限 61 → null", K.investPlan({monthly:100, years:61, annualRate:5}), null);
eq("定投目标 0 → null", K.investTarget({target:0, years:10, annualRate:5}), null);

// ---- 证件照族（二期第二批 · r42）----
// ⚠️ 期望值一律**独立手算**（mm/25.4×dpi 后四舍五入），不抄实现输出。

// —— 目录项 ——
eq("证件照目录项 route=photo", K.findItem("photo").route, "photo");
eq("证件照目录项 mode=bgcolor", K.findItem("photo").mode, "bgcolor");
eq("相纸排版目录项 mode=print", K.findItem("printsheet").mode, "print");
eq("相纸排版目录项 cat=image", K.findItem("printsheet").cat, "image");
eq("搜『换底色』= photo", K.searchItems("换底色")[0].id, "photo");
eq("搜『蓝底』= photo", K.searchItems("蓝底")[0].id, "photo");
eq("搜『相纸』= printsheet", K.searchItems("相纸")[0].id, "printsheet");
eq("搜『裁切线』= printsheet", K.searchItems("裁切线")[0].id, "printsheet");
eq("搜『A4』= printsheet", K.searchItems("A4")[0].id, "printsheet");

// —— mm → px（300dpi；手算 mm/25.4×300 后四舍五入）——
// 25→295.276 / 35→413.386 / 22→259.843 / 32→377.953 / 49→578.740
// 33→389.764 / 48→566.929 / 26→307.087
eq("mmToPx 25mm", K.mmToPx(25), 295);
eq("mmToPx 35mm", K.mmToPx(35), 413);
eq("mmToPx 22mm", K.mmToPx(22), 260);
eq("mmToPx 32mm", K.mmToPx(32), 378);
eq("mmToPx 49mm", K.mmToPx(49), 579);
eq("mmToPx 33mm", K.mmToPx(33), 390);
eq("mmToPx 48mm", K.mmToPx(48), 567);
eq("mmToPx 26mm", K.mmToPx(26), 307);
// 相纸：127→1500.000 / 89→1051.181 / 152→1795.276 / 102→1204.724 / 210→2480.315 / 297→3507.874
eq("mmToPx 127mm（五寸宽）", K.mmToPx(127), 1500);
eq("mmToPx 89mm（五寸高）", K.mmToPx(89), 1051);
eq("mmToPx 152mm（六寸宽）", K.mmToPx(152), 1795);
eq("mmToPx 102mm（六寸高）", K.mmToPx(102), 1205);
eq("mmToPx 210mm（A4 宽）", K.mmToPx(210), 2480);
eq("mmToPx 297mm（A4 高）", K.mmToPx(297), 3508);

// —— mmToPxAt（任意 dpi）——
// 150dpi：25→147.638 / 35→206.693 / 127→750.000 / 89→**525.591→526** / 152→897.638
//        102→602.362 / 210→1240.157 / 297→1753.937
eq("mmToPxAt 25mm@150", K.mmToPxAt(25, 150), 148);
eq("mmToPxAt 35mm@150", K.mmToPxAt(35, 150), 207);
eq("mmToPxAt 127mm@150", K.mmToPxAt(127, 150), 750);
eq("mmToPxAt 89mm@150", K.mmToPxAt(89, 150), 526);   // 525.5906 → 526（不是 525）
eq("mmToPxAt 152mm@150", K.mmToPxAt(152, 150), 898);
eq("mmToPxAt 102mm@150", K.mmToPxAt(102, 150), 602);
eq("mmToPxAt 210mm@150", K.mmToPxAt(210, 150), 1240);
eq("mmToPxAt 297mm@150", K.mmToPxAt(297, 150), 1754);
eq("mmToPxAt 25mm@300", K.mmToPxAt(25, 300), 295);
eq("mmToPxAt 35mm@300", K.mmToPxAt(35, 300), 413);
eq("mmToPxAt 89mm@300", K.mmToPxAt(89, 300), 1051);
eq("mmToPxAt 210mm@300", K.mmToPxAt(210, 300), 2480);
eq("mmToPxAt 297mm@300", K.mmToPxAt(297, 300), 3508);
eq("mmToPx 等价于 mmToPxAt(300)", K.mmToPx(25), K.mmToPxAt(25, 300));
eq("导出 dpi 常量 150", K.PHOTO_SHEET_DPI, 150);
eq("单张 dpi 常量 300", K.PHOTO_DPI, 300);
eq("mmToPx 非法 0", K.mmToPx(0), 0);
eq("mmToPx 非法负数", K.mmToPx(-5), 0);
eq("mmToPx 非法非数", K.mmToPx("abc"), 0);
eq("mmToPxAt dpi=0 → 0", K.mmToPxAt(25, 0), 0);
eq("mmToPxAt dpi<0 → 0", K.mmToPxAt(25, -300), 0);
eq("mmToPxAt mm 非法 → 0", K.mmToPxAt(0, 150), 0);

// —— 尺寸表取像素 ——
eq("photoSizePx 一寸宽", K.photoSizePx("p1").w, 295);
eq("photoSizePx 一寸高", K.photoSizePx("p1").h, 413);
eq("photoSizePx 二寸宽", K.photoSizePx("p2").w, 413);
eq("photoSizePx 二寸高", K.photoSizePx("p2").h, 579);
eq("photoPaperPx 五寸宽", K.photoPaperPx("p5").w, 1500);
eq("photoPaperPx 五寸高", K.photoPaperPx("p5").h, 1051);
eq("photoPaperPx A4 宽", K.photoPaperPx("a4").w, 2480);
eq("photoPaperPx A4 高", K.photoPaperPx("a4").h, 3508);
eq("photoColor 蓝底 R", K.photoColor("blue").r, 67);
eq("photoColor 蓝底 G", K.photoColor("blue").g, 142);
eq("photoColor 蓝底 B", K.photoColor("blue").b, 219);
eq("photoColor 白底 R", K.photoColor("white").r, 255);
eq("photoColor 红底 G", K.photoColor("red").g, 0);
eq("photoColor 灰底 R", K.photoColor("gray").r, 192);
eq("photoSizePx 未知 id → null", K.photoSizePx("nope"), null);
eq("photoPaperPx 未知 id → null", K.photoPaperPx("nope"), null);
eq("photoColor 未知 id → null", K.photoColor("nope"), null);

// —— 排版张数（手算表）——
// ⚠️ 表由 **mm 换算成像素后再取 floor** 手算得到，不是抄实现输出。
//    300dpi 格子：p1=295×413 p15=260×378 p2=413×579 p25=390×567 idcard=307×378 visa=390×567 dl=260×378
//    300dpi 相纸：p5=1500×1051 p6=1795×1205 a4=2480×3508
//    150dpi 格子：p1=148×207 p15=130×189 p2=207×289 p25=195×283 idcard=154×189 visa=195×283 dl=130×189
//    150dpi 相纸：p5=750×526 p6=898×602 a4=1240×1754
const SHEET_300 = {           // [paperId, photoId, cols, rows]
  p5:  [["p1",5,2],["p15",5,2],["p2",3,1],["p25",3,1],["idcard",4,2],["visa",3,1],["dl",5,2]],
  p6:  [["p1",6,2],["p15",6,3],["p2",4,2],["p25",4,2],["idcard",5,3],["visa",4,2],["dl",6,3]],
  a4:  [["p1",8,8],["p15",9,9],["p2",6,6],["p25",6,6],["idcard",8,9],["visa",6,6],["dl",9,9]]
};
const SHEET_150 = {           // [paperId, photoId, cols, rows]（150dpi 换算后）
  p5:  [["p1",5,2],["p15",5,2],["p2",3,1],["p25",3,1],["idcard",4,2],["visa",3,1],["dl",5,2]],
  p6:  [["p1",6,2],["p15",6,3],["p2",4,2],["p25",4,2],["idcard",5,3],["visa",4,2],["dl",6,3]],
  a4:  [["p1",8,8],["p15",9,9],["p2",5,6],["p25",6,6],["idcard",8,9],["visa",6,6],["dl",9,9]]
};
for (const pid of Object.keys(SHEET_300)){
  const paper = K.photoPaperPx(pid);
  for (const [sId, cols, rows] of SHEET_300[pid]){
    const size = K.photoSizePx(sId);
    const lay = K.layoutPhotoSheet({ photoW:size.w, photoH:size.h, paperW:paper.w, paperH:paper.h });
    eq(`排版@300dpi ${pid}/${sId} 列数`, lay.cols, cols);
    eq(`排版@300dpi ${pid}/${sId} 行数`, lay.rows, rows);
    eq(`排版@300dpi ${pid}/${sId} 张数`, lay.count, cols * rows);
    eq(`排版@300dpi ${pid}/${sId} items 数 = 张数`, lay.items.length, cols * rows);
    eq(`排版@300dpi ${pid}/${sId} cuts 数 = 张数`, lay.cuts.length, cols * rows);
  }
}
for (const pid of Object.keys(SHEET_150)){
  for (const [sId, cols, rows] of SHEET_150[pid]){
    const plan = K.photoSheetPlan({ paperId:pid, photoId:sId });
    eq(`排版@150dpi ${pid}/${sId} 列数`, plan.cols, cols);
    eq(`排版@150dpi ${pid}/${sId} 行数`, plan.rows, rows);
    eq(`排版@150dpi ${pid}/${sId} 张数`, plan.count, cols * rows);
  }
}
// —— 三张相纸排一寸（题面已核对值）——
{
  const p5 = K.photoSheetPlan({ paperId:"p5", photoId:"p1" });
  eq("五寸排一寸 5×2=10 张", p5.count, 10);
  eq("五寸排一寸 列", p5.cols, 5);
  eq("五寸排一寸 行", p5.rows, 2);
  eq("五寸相纸导出宽（150dpi）", p5.sheetW, 750);
  eq("五寸相纸导出高（150dpi）", p5.sheetH, 526);
  const p6 = K.photoSheetPlan({ paperId:"p6", photoId:"p1" });
  eq("六寸排一寸 6×2=12 张", p6.count, 12);
  eq("六寸排一寸 列", p6.cols, 6);
  eq("六寸排一寸 行", p6.rows, 2);
  eq("六寸相纸导出宽（150dpi）", p6.sheetW, 898);
  eq("六寸相纸导出高（150dpi）", p6.sheetH, 602);
  const a4 = K.photoSheetPlan({ paperId:"a4", photoId:"p1" });
  eq("A4 排一寸 8×8=64 张", a4.count, 64);
  eq("A4 排一寸 列", a4.cols, 8);
  eq("A4 排一寸 行", a4.rows, 8);
  eq("A4 相纸导出宽（150dpi）", a4.sheetW, 1240);
  eq("A4 相纸导出高（150dpi）", a4.sheetH, 1754);
  eq("A4 排一寸导出 dpi", a4.dpi, 150);
  eq("A4 排一寸 单张宽（300dpi）", a4.photoW, 295);
  eq("A4 排一寸 单张高（300dpi）", a4.photoH, 413);
  eq("A4 相纸物理宽 mm", a4.paperMmW, 210);
  eq("A4 相纸物理高 mm", a4.paperMmH, 297);
  eq("一寸物理宽 mm", a4.photoMmW, 25);
  eq("一寸物理高 mm", a4.photoMmH, 35);
  eq("A4 排一寸 首格位置", JSON.stringify(a4.items[0]), JSON.stringify({row:0,col:0,x:0,y:0,w:148,h:207}));
  eq("A4 排一寸 首条裁切线", JSON.stringify(a4.cuts[0]), JSON.stringify({x1:0,y1:0,x2:148,y2:207}));
  eq("A4 排一寸 items 数 = 张数", a4.items.length, 64);
  eq("A4 排一寸 cuts 数 = 张数", a4.cuts.length, 64);
}
// —— 非法输入 ——
eq("photoSheetPlan 未知相纸 → null", K.photoSheetPlan({paperId:"nope", photoId:"p1"}), null);
eq("photoSheetPlan 未知尺寸 → null", K.photoSheetPlan({paperId:"p5", photoId:"nope"}), null);
eq("photoSheetPlan 负 gap → null", K.photoSheetPlan({paperId:"p5", photoId:"p1", gap:-1}), null);
eq("photoSheetPlan 空参 → null", K.photoSheetPlan(null), null);
eq("layoutPhotoSheet 空参 → null", K.layoutPhotoSheet(null), null);
eq("layoutPhotoSheet 缺参 → null", K.layoutPhotoSheet({photoW:295}), null);
eq("layoutPhotoSheet 负 gap → null", K.layoutPhotoSheet({photoW:295,photoH:413,paperW:1500,paperH:1051,gap:-5}), null);
eq("coverRect 源宽 0 → null", K.coverRect(0, 1000, 295, 413), null);
eq("coverRect 目标高 0 → null", K.coverRect(1000, 1000, 295, 0), null);
eq("coverRect 非数 → null", K.coverRect("a", 1000, 295, 413), null);

// —— coverRect（cover 裁切，**不拉伸**）——
// 手算：scale = max(295/1000, 413/1000) = 0.413；sw = 295/0.413 = 714.2857…；sh = 413/0.413 = 1000
//       sx = (1000 − 714.2857…)/2 = 142.8571…；sy = (1000 − 1000)/2 = 0
{
  const cr = K.coverRect(1000, 1000, 295, 413);
  truthy("coverRect 裁切宽 sw = 目标宽/scale", Math.abs(cr.sw - 295/0.413) < 1e-9);
  truthy("coverRect 裁切高 sh = 目标高/scale", Math.abs(cr.sh - 1000) < 1e-9);
  truthy("coverRect 居中 sx = (源宽−裁切宽)/2", Math.abs(cr.sx - (1000 - 295/0.413)/2) < 1e-9);
  truthy("coverRect 居中 sy = 0", Math.abs(cr.sy) < 1e-12);
  truthy("coverRect sx ≈ 142.857", cr.sx > 142.8571 && cr.sx < 142.8572);
  // **不拉伸**：裁切区宽高比必须等于目标宽高比（295/413 = 5/7）
  truthy("coverRect 不拉伸：sw/sh = 目标宽高比", Math.abs(cr.sw/cr.sh - 295/413) < 1e-12);
  truthy("coverRect 源图不被拉伸变形", Math.abs(cr.sw/cr.sh - 1) > 1e-6);
  truthy("coverRect 裁切区不溢出源图", cr.sx >= -1e-9 && cr.sy >= -1e-9 && cr.sx + cr.sw <= 1000 + 1e-9 && cr.sy + cr.sh <= 1000 + 1e-9);
}

// —— estimateBackground（8×8 纯色 → 取到该色）——
{
  const d = new Uint8ClampedArray(8 * 8 * 4);
  for (let i = 0; i < 8 * 8; i++){ d[i*4] = 67; d[i*4+1] = 142; d[i*4+2] = 219; d[i*4+3] = 255; }
  const bg = K.estimateBackground(d, 8, 8);
  eq("estimateBackground 纯蓝取到 R", bg.r, 67);
  eq("estimateBackground 纯蓝取到 G", bg.g, 142);
  eq("estimateBackground 纯蓝取到 B", bg.b, 219);
  eq("estimateBackground 空数据 → null", K.estimateBackground(null, 8, 8), null);
  eq("estimateBackground 宽 0 → null", K.estimateBackground(d, 0, 8), null);
}

// —— replaceBackground ——
// 手算：8×8 纯蓝 (67,142,219) → 红 (255,0,0)，tol=32 → 每个像素 d = 0 ≤ 32 → 全替换
{
  const d = new Uint8ClampedArray(8 * 8 * 4);
  for (let i = 0; i < 8 * 8; i++){ d[i*4] = 67; d[i*4+1] = 142; d[i*4+2] = 219; d[i*4+3] = 255; }
  const rep = K.replaceBackground(d, 8, 8, { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32 });
  eq("replaceBackground 全替换 replaced", rep.replaced, 64);
  eq("replaceBackground 全替换 blended", rep.blended, 0);
  eq("replaceBackground 全替换 total", rep.total, 64);
  eq("replaceBackground 全替换 ratio", rep.ratio, 1);
  eq("replaceBackground 像素确实变红", JSON.stringify([d[0], d[1], d[2]]), JSON.stringify([255, 0, 0]));
}
// ⚠️ **超出容差的像素不得被误改**（d = max(|dr|,|dg|,|db|) = max(133,58,19) = 133 > tol+feather = 56）
{
  const d = new Uint8ClampedArray(4 * 4 * 4);
  for (let i = 0; i < 16; i++){ d[i*4] = 200; d[i*4+1] = 200; d[i*4+2] = 200; d[i*4+3] = 255; }
  const rep = K.replaceBackground(d, 4, 4, { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32 });
  eq("不匹配色 replaced", rep.replaced, 0);
  eq("不匹配色 blended", rep.blended, 0);
  eq("不匹配色 total", rep.total, 16);
  eq("不匹配色 ratio", rep.ratio, 0);
  eq("不匹配色像素未被改动", JSON.stringify([d[0], d[1], d[2]]), JSON.stringify([200, 200, 200]));
}
// 羽化带：d = 40（32 < 40 ≤ 56）→ 混合；k = 1 − (40−32)/24 = 2/3
//   R = round(107 + (255−107)×2/3) = round(205.667) = 206
//   G = round(142 + (0−142)×2/3)   = round(47.333)  = 47
//   B = round(219 + (0−219)×2/3)   = round(73)     = 73
{
  const d = new Uint8ClampedArray(4);
  d[0] = 107; d[1] = 142; d[2] = 219; d[3] = 255;
  const rep = K.replaceBackground(d, 1, 1, { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32, feather:24 });
  eq("羽化带像素 blended", rep.blended, 1);
  eq("羽化带像素 replaced", rep.replaced, 0);
  eq("羽化带 ratio = 0.5", rep.ratio, 0.5);
  eq("羽化带混合后 R", d[0], 206);
  eq("羽化带混合后 G", d[1], 47);
  eq("羽化带混合后 B", d[2], 73);
}
eq("replaceBackground 缺参 → null", K.replaceBackground(null, 8, 8, {from:{r:0,g:0,b:0},to:{r:0,g:0,b:0}}), null);
eq("replaceBackground 负容差 → null", K.replaceBackground(new Uint8ClampedArray(4), 1, 1, {from:{r:0,g:0,b:0},to:{r:0,g:0,b:0},tolerance:-1}), null);
eq("replaceBackground 负羽化 → null", K.replaceBackground(new Uint8ClampedArray(4), 1, 1, {from:{r:0,g:0,b:0},to:{r:0,g:0,b:0},feather:-1}), null);

// ---- L1 纪律：不得碰 DOM / wx / 定时器 ----
// ⚠️ **必须先剥掉注释**再扫：否则「❌ 不用 setTimeout」这类说明文字会把自己判成违规（假红）。
const raw = fs.readFileSync(CORE, "utf8");
const code = raw.replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");
const banned = [/\bdocument\./, /\bwindow\./, /\bwx\./, /setTimeout/, /setInterval/, /requestAnimationFrame/, /getElementById/, /createElement/];
banned.forEach(re => {
  if (re.test(code)) { fail++; console.log(`✗ L1 纪律：core.js 命中禁用模式 ${re}`); } else pass++;
});
// 反向对照：注释里出现这些词**不该**被判违规（证明上面的剥离真的生效了）
truthy("剥离注释后不再误报", !/\bsetTimeout\b/.test(code) && /\bsetTimeout\b/.test(raw));

console.log(`\n通过 ${pass} 项，失败 ${fail} 项`);
process.exit(fail === 0 ? 0 : 1);
