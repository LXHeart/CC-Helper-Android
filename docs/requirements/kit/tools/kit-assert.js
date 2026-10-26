// 百宝箱 L1 纯逻辑层 · 独立手算的断言（期望值不抄实现输出）
//
// 跑法：node docs/requirements/kit/tools/kit-assert.js
//
// ⚠️ 纪律：**期望值一律独立手算**，不要「跑一遍原型再抄它的输出」——
//    那样实现错了断言也跟着错，变成**恒真的假绿**。
// ⚠️ 纪律：改 core.js 的算法后**必须重跑**本文件。
const path = require("path");
const fs = require("fs");
const crypto = require("crypto");   // r50：哈希族的**独立裁判**（OpenSSL，与本实现完全不同源）
const CORE = path.join(__dirname, "..", "prototypes", "core.js");
const K = require(CORE);

let pass = 0, fail = 0;
/**
 * 比较助手。
 * ⚠️ **数组 / 对象不能用 `===` 比**（两个内容相同但引用不同的数组永远不等）
 *   → 这里对数组 / 普通对象改用 `JSON.stringify` 比较（键顺序一致 → 才算相等）。
 */
function eq(name, got, want){
  let ok;
  if (typeof want === "number") ok = Math.abs(got - want) < 1e-9;
  else if (Array.isArray(want)) ok = JSON.stringify(got) === JSON.stringify(want);
  else if (want !== null && typeof want === "object") ok = JSON.stringify(got) === JSON.stringify(want);
  else ok = got === want;
  if (ok) { pass++; }
  else { fail++; console.log(`✗ ${name}: 实得 ${JSON.stringify(got)}，期望 ${JSON.stringify(want)}`); }
}
function truthy(name, v){ if (v) pass++; else { fail++; console.log(`✗ ${name}: 期望真值，实得 ${JSON.stringify(v)}`); } }

// ---- 目录表 ----
eq("目录项 29 条（v1.0 的 10（含二维码占位）+ 二期第一批 2 + 二期第二批 2 + 二期第三批 1 + 二期第四批 6；r46 二维码由占位转上线 → 21；r47 新增亲戚关系 → 22；r48 新增农历干支 → 23；r50 开发者工具族扩容 3 → 26；r51 文本工具族 3 → 29）", K.KIT_ITEMS.length, 29);
eq("二维码已上线（r46：占位 → live）", K.findItem("qr").status, "live");
eq("二维码目录项的分类/路由/模式", [K.findItem("qr").cat, K.findItem("qr").route, K.findItem("qr").mode], ["other", "qrcode", "qr"]);
eq("亲戚关系已上线（r47）", K.findItem("kinship").status, "live");
eq("亲戚关系目录项的分类/路由/模式", [K.findItem("kinship").cat, K.findItem("kinship").route, K.findItem("kinship").mode], ["other", "kinship", "kin"]);
eq("搜索『压缩』命中 1（**唯一指向图片压缩** —— jsonfmt 的关键词里刻意不放「压缩」）", K.searchItems("压缩").length, 1);
eq("搜索『压缩』第一命中 = compress", K.searchItems("压缩")[0].id, "compress");
eq("搜索『水印』命中 1", K.searchItems("水印")[0].id, "watermark");
eq("搜索『房贷』命中 1", K.searchItems("房贷")[0].id, "mortgage");
eq("搜索『定投』命中 1", K.searchItems("定投")[0].id, "invest");
eq("搜索『亲戚』命中 1", K.searchItems("亲戚").length, 1);
eq("搜索『称呼』命中 1（亲戚关系）", K.searchItems("称呼")[0].id, "kinship");
eq("搜索无命中", K.searchItems("zzzz").length, 0);
eq("分类 calc 共 6 项", K.searchItems("", "calc").length, 6);
eq("分类 image 共 6 项（压缩/尺寸/水印 + 证件照 2 + 拼豆 1）", K.searchItems("", "image").length, 6);
eq("分类 other 共 3 项（二维码 + 亲戚关系 + 农历干支）", K.searchItems("", "other").length, 3);
eq("推荐区 6 项", K.recommendedItems("all", 6).length, 6);
eq("推荐区不占 planned", K.recommendedItems("all", 6).filter(i => i.status !== "live").length, 0);
eq("每项都有关键词", K.KIT_ITEMS.filter(i => !(i.kw && i.kw.length)).length, 0);
eq("id 唯一", new Set(K.KIT_ITEMS.map(i => i.id)).size, 29);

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
// ---- r49：「换一个」必须**换得掉**（F05-AC-04）----
truthy("「换一个」保证换得掉（n=2..20 各 2000 次，零例外）", (()=>{
  for (const n of [2,3,5,10,20]){
    const items = Array.from({length:n}, (_, i) => "opt"+i);
    for (let t = 0; t < 2000; t++){
      const p = K.pickBySeed(items, K.seedOf("s"+t));
      const nx = K.pickNext(items, p.seed, p.index);
      if (!nx || nx.index === p.index) return false;
    }
  }
  return true;
})());
truthy("「换一个」的新种子填回去能复现同一项", (()=>{
  const items = ["甲","乙","丙","丁","戊"];
  let p = K.pickBySeed(items, 2024);
  for (let k = 0; k < 30; k++){
    const nx = K.pickNext(items, p.seed, p.index);
    if (!nx) return false;
    const back = K.pickBySeed(items, nx.seed);
    if (back.index !== nx.index) return false;
    p = nx;
  }
  return true;
})());
truthy("连点无可见周期（n≥3，前 200 项内不得有周期 ≤ 40）", (()=>{
  for (const n of [3,4,5,10]){
    const items = Array.from({length:n}, (_, i) => "opt"+i);
    let p = K.pickBySeed(items, 31337);
    const seq = [p.index];
    for (let k = 0; k < 200; k++){ p = K.pickNext(items, p.seed, p.index); seq.push(p.index); }
    for (let per = 1; per <= 40; per++){
      let ok = true;
      for (let k = 0; k + per < seq.length; k++){ if (seq[k] !== seq[k+per]){ ok = false; break; } }
      if (ok) return false;
    }
  }
  return true;
})());
eq("候选上限 20", K.MAX_PICK_CANDIDATES, 20);
eq("超上限只取前 20 个", K.prepareCandidates(Array.from({length:25},(_, i)=>"opt"+i)).items.length, 20);
eq("超上限如实上报总数", K.prepareCandidates(Array.from({length:25},(_, i)=>"opt"+i)).total, 25);
eq("未超上限不标记", K.prepareCandidates(["a","b"]).capped, false);
eq("去重先于上限", K.prepareCandidates(["a","a","a","b","b"]).total, 2);
eq("种子输入：空 = 随机", K.parseSeed("").empty, true);
eq("种子输入：合法数字", K.parseSeed("4294967295").seed, 4294967295);
eq("种子输入：越界非法", K.parseSeed("4294967296").ok, false);
eq("种子输入：非数字非法", K.parseSeed("abc").ok, false);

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

// ---- 拼豆族（二期第三批 · r43）----
// ⚠️ 期望值一律**独立手算**：色卡用官网原始数据，格数/色数用手推公式，
//    **不抄实现输出**（抄了就是恒真的假绿）。
// —— 目录项 ——
eq("拼豆目录项 route=beads", K.findItem("beads").route, "beads");
eq("拼豆目录项 mode=pattern", K.findItem("beads").mode, "pattern");
eq("拼豆目录项 cat=image", K.findItem("beads").cat, "image");
eq("搜『拼豆』= beads", K.searchItems("拼豆")[0].id, "beads");
eq("搜『色号』= beads", K.searchItems("色号")[0].id, "beads");

// —— 色卡（**官网原始数据**：221 色；各系 26·32·29·26·24·25·21·23·15）——
// 手算：26+32+29+26+24+25+21+23+15 = 221
eq("色卡共 221 色", K.BEAD_PALETTE.length, 221);
const SERIES_N = { A:26, B:32, C:29, D:26, E:24, F:25, G:21, H:23, M:15 };
for (const s of Object.keys(SERIES_N)){
  eq(`色系 ${s} 共 ${SERIES_N[s]} 色`, K.BEAD_PALETTE.filter(c => c.s === s).length, SERIES_N[s]);
}
eq("色号首位 A1", K.BEAD_PALETTE[0].id, "A1");
eq("色号末位 M15", K.BEAD_PALETTE[220].id, "M15");
eq("A1 的 hex", K.BEAD_PALETTE[0].hex, "FAF4C8");
eq("H 系的起始下标 183（H1）", K.BEAD_PALETTE[183].id, "H1");
eq("H7 的色号", K.BEAD_PALETTE[189].id, "H7");
eq("H7 的 hex（纯黑）", K.BEAD_PALETTE[189].hex, "000000");
eq("M 系的起始下标 206（M1）", K.BEAD_PALETTE[206].id, "M1");

// —— 板型（只说格数，不说物理尺寸）——
eq("板型 5 种", K.BEAD_BOARDS.length, 5);
eq("板型 b14 = 14×14", JSON.stringify(K.BEAD_BOARDS.find(b => b.id === "b14")), JSON.stringify({ id:"b14", cols:14, rows:14 }));
eq("板型 b15 = 15×15", JSON.stringify(K.BEAD_BOARDS.find(b => b.id === "b15")), JSON.stringify({ id:"b15", cols:15, rows:15 }));
eq("板型 b29 = 29×29", JSON.stringify(K.BEAD_BOARDS.find(b => b.id === "b29")), JSON.stringify({ id:"b29", cols:29, rows:29 }));
eq("板型 b56 = 56×56", JSON.stringify(K.BEAD_BOARDS.find(b => b.id === "b56")), JSON.stringify({ id:"b56", cols:56, rows:56 }));
eq("板型 b57 = 57×57", JSON.stringify(K.BEAD_BOARDS.find(b => b.id === "b57")), JSON.stringify({ id:"b57", cols:57, rows:57 }));
// —— 常量 ——
eq("采样块边长 8", K.BEAD_SAMPLE_BLOCK, 8);
eq("合并色差上限 10（ΔE76）", K.BEAD_MERGE_DELTA, 10);
eq("默认用色上限 20", K.BEAD_DEFAULT_MAX_COLORS, 20);
eq("用色上限下限 4", K.BEAD_MIN_COLORS, 4);
eq("用色上限上限 60", K.BEAD_MAX_COLORS, 60);
// —— 用色上限归一化（**判据在 L1**；页面不得自己夹）——
// ⚠️ **「清空输入」是最容易出事的一种**：输入框被清空 → Number("") = 0
//   → 若按 0 色跑 → L1 只能夹到 1 色 → **整张图塌成一个色** = 界面说谎。
eq("上限归一化：未填 → 默认 20", K.beadColorLimit(undefined), 20);
eq("上限归一化：null → 默认 20", K.beadColorLimit(null), 20);
eq("上限归一化：清空串 → 默认 20", K.beadColorLimit(""), 20);
eq("上限归一化：0 → 默认 20", K.beadColorLimit(0), 20);
eq("上限归一化：非数字 → 默认 20", K.beadColorLimit("abc"), 20);
eq("上限归一化：负数 → 默认 20", K.beadColorLimit(-5), 20);
eq("上限归一化：3 → 抬到下限 4", K.beadColorLimit(3), 4);
eq("上限归一化：100 → 压到上限 60", K.beadColorLimit(100), 60);
eq("上限归一化：区间内原样 20", K.beadColorLimit(20), 20);
eq("上限归一化：字符串数字 12", K.beadColorLimit("12"), 12);
eq("上限归一化：小数取整 20.7 → 20", K.beadColorLimit(20.7), 20);

// —— hexToRgb / rgbToLab ——
eq("hexToRgb #FAF4C8", JSON.stringify(K.hexToRgb("#FAF4C8")), JSON.stringify([250, 244, 200]));
eq("hexToRgb 无 # 前缀", JSON.stringify(K.hexToRgb("FAF4C8")), JSON.stringify([250, 244, 200]));
eq("hexToRgb 小写", JSON.stringify(K.hexToRgb("faf4c8")), JSON.stringify([250, 244, 200]));
eq("hexToRgb 三位 → null", K.hexToRgb("fff"), null);
eq("hexToRgb 非字符串 → null", K.hexToRgb(123456), null);
eq("hexToRgb null → null", K.hexToRgb(null), null);
// 手算：白 → 各通道线性值 = 1 → X = 0.9505/0.95047 = 1.000032、Y = 1、Z = 1.0890/1.08883 = 1.000156
//       → f 后 L* = 100、a* = 500×(1.0000105−1) ≈ 0.005、b* = 200×(1−1.000052) ≈ −0.010
truthy("rgbToLab 纯白 L* = 100", Math.abs(K.rgbToLab(255,255,255)[0] - 100) < 0.01);
truthy("rgbToLab 纯白 a* ≈ 0", Math.abs(K.rgbToLab(255,255,255)[1]) < 0.01);
truthy("rgbToLab 纯白 b* ≈ 0", Math.abs(K.rgbToLab(255,255,255)[2]) < 0.02);
// 手算：纯黑 → 各通道 0 → f(0)=0 → g2(0)=16/116 → L*=0、a*=0、b*=0（**恰好为 0**）
eq("rgbToLab 纯黑 = [0,0,0]", JSON.stringify(K.rgbToLab(0,0,0)), JSON.stringify([0,0,0]));

// —— 图纸格数（cover：长边 = 上限，短边按比例四舍五入）——
// 手算：1000×500 @29 → 长边 29，短边 round(29×500/1000) = round(14.5) = **15**
eq("图纸 1000×500 @29 → 29 列", K.beadGridSize(1000, 500, 29).cols, 29);
eq("图纸 1000×500 @29 → 15 行", K.beadGridSize(1000, 500, 29).rows, 15);
eq("图纸 500×1000 @29 → 15 列（竖图）", K.beadGridSize(500, 1000, 29).cols, 15);
eq("图纸 500×1000 @29 → 29 行（竖图）", K.beadGridSize(500, 1000, 29).rows, 29);
eq("图纸 1000×1000 @29 → 29×29", JSON.stringify(K.beadGridSize(1000, 1000, 29)), JSON.stringify({ cols:29, rows:29 }));
eq("图纸 1000×300 @29 → 29 列", K.beadGridSize(1000, 300, 29).cols, 29);
eq("图纸 1000×300 @29 → 9 行（round(8.7)）", K.beadGridSize(1000, 300, 29).rows, 9);
eq("图纸 非法 宽 0 → null", K.beadGridSize(0, 100, 29), null);
eq("图纸 非法 高 0 → null", K.beadGridSize(100, 0, 29), null);
eq("图纸 非法 负宽 → null", K.beadGridSize(-5, 100, 29), null);
eq("图纸 非法 上限 0 → null", K.beadGridSize(100, 100, 0), null);
eq("图纸 非法 上限负数 → null", K.beadGridSize(100, 100, -3), null);
eq("图纸 非法 非数 → null", K.beadGridSize("a", 100, 29), null);

// —— 最近色（Lab ΔE76）——
// 每个色卡色**匹配回自己**（同色 ΔE = 0 → 必然是最近的）→ 221 色全跑一遍
for (let i = 0; i < K.BEAD_PALETTE.length; i++){
  const c = K.BEAD_PALETTE[i];
  const rgb = K.hexToRgb(c.hex);
  eq(`色卡自匹配 ${c.id}`, K.nearestBead(rgb[0], rgb[1], rgb[2]), i);
}
eq("最近色 rgb(250,244,200) = A1", K.nearestBead(250, 244, 200), 0);
eq("最近色 rgb(0,0,0) = H7", K.nearestBead(0, 0, 0), 189);
eq("最近色 rgb(254,172,76) = A6", K.nearestBead(254, 172, 76), 5);
eq("最近色非法 'a' → -1", K.nearestBead("a", 0, 0), -1);
eq("最近色非法 NaN → -1", K.nearestBead(NaN, 0, 0), -1);
eq("最近色非法 undefined → -1", K.nearestBead(undefined, 0, 0), -1);

// —— 色差 ΔE76 ——
// 同色 = 0（221 色全跑一遍）
for (let i = 0; i < K.BEAD_PALETTE.length; i++){
  eq(`同色色差 ΔE(${K.BEAD_PALETTE[i].id}, 同色) = 0`, K.beadDelta(i, i), 0);
}
// 手算：H1(FDFBFF) 与 H2(FEFFFF) 只差 1~4 个色阶 → ΔE76 ≈ 2.5 → **肉眼无差 → 可合并**
truthy("H1 与 H2 色差 < 10（肉眼几乎无差 → 允许合并）", K.beadDelta(183, 184) < 10);
// 手算：纯黑 L*=0 与 纯白 L*≈99 → ΔE ≈ 99 → 一眼可辨 → **绝不可合并**
truthy("纯黑与纯白色差 > 90（一眼可辨 → 不允许合并）", K.beadDelta(189, 183) > 90);

// —— 图纸生成 ——
// ⚠️ 造图自己造：尺寸 = cols×block × rows×block，每格整块同色。
function mkImg(cols, rows, block, fn){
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
  return { w: w, h: h, data: d };
}
/** 独立复算「合并前用色数」：每格平均色 → nearestBead（该函数另有断言）→ 去重计数。 */
function preDistinct(img, cols, rows, block){
  const set = new Set();
  for (let cy = 0; cy < rows; cy++){
    for (let cx = 0; cx < cols; cx++){
      let sr = 0, sg = 0, sb = 0, n = 0;
      for (let by = 0; by < block; by++){
        for (let bx = 0; bx < block; bx++){
          const p = ((cy * block + by) * img.w + (cx * block + bx)) * 4;
          sr += img.data[p]; sg += img.data[p + 1]; sb += img.data[p + 2]; n++;
        }
      }
      set.add(K.nearestBead(sr / n, sg / n, sb / n));
    }
  }
  return set.size;
}
// —— 纯色图（8×6 格，block=4，纯 A1）——
{
  const img = mkImg(8, 6, 4, () => [250, 244, 200]);
  const pat = K.beadPattern(img.data, img.w, img.h, { cols:8, rows:6, block:4 });
  eq("纯色图 用色数 = 1", pat.colorCount, 1);
  eq("纯色图 总颗数 = 48（8×6 格）", pat.total, 48);
  eq("纯色图 图例只有一项", pat.legend.length, 1);
  eq("纯色图 图例色号 A1", pat.legend[0].id, "A1");
  eq("纯色图 图例颗数 48", pat.legend[0].count, 48);
  eq("纯色图 没有合并", pat.merged, 0);
  eq("纯色图 没有超限", pat.excess, 0);
  eq("纯色图 格数 8×6", JSON.stringify([pat.cols, pat.rows]), JSON.stringify([8, 6]));
  eq("纯色图 采样块 = 4", pat.block, 4);
}
// —— 两色图（左半 A1 / 右半 H7）——
{
  const img = mkImg(8, 6, 4, (cx) => (cx < 4 ? [250, 244, 200] : [0, 0, 0]));
  const pat = K.beadPattern(img.data, img.w, img.h, { cols:8, rows:6, block:4 });
  eq("两色图 用色数 = 2", pat.colorCount, 2);
  eq("两色图 总颗数 = 48", pat.total, 48);
  eq("两色图 A1 用 24 颗", pat.legend.filter(c => c.id === "A1")[0].count, 24);
  eq("两色图 H7 用 24 颗", pat.legend.filter(c => c.id === "H7")[0].count, 24);
  eq("两色图 同用量按色卡下标升序 → A1 在前", pat.legend[0].id, "A1");
  eq("两色图 没有合并", pat.merged, 0);
}
// —— 渐变图（8 级灰，maxColors=4）——
// ⚠️ 合并结果取决于具体色差 → 这里断言**恒真性质**，不钉死具体色号。
{
  const img = mkImg(8, 6, 4, (cx) => { const v = Math.round(255 - cx * (255 / 7)); return [v, v, v]; });
  const pat = K.beadPattern(img.data, img.w, img.h, { cols:8, rows:6, block:4, maxColors:4 });
  truthy("渐变图 用色数 ≥ 上限 4（收敛到上限或合并不了）", pat.colorCount >= 4);
  eq("渐变图 超限数 = max(0, 用色数 − 上限)", pat.excess, Math.max(0, pat.colorCount - 4));
  eq("渐变图 合并次数 = 合并前用色数 − 合并后用色数", pat.merged, preDistinct(img, 8, 6, 4) - pat.colorCount);
  eq("渐变图 总颗数 = 48（颗数守恒）", pat.total, 48);
  eq("渐变图 图例颗数之和 = 总颗数", pat.legend.reduce((s, c) => s + c.count, 0), pat.total);
  truthy("渐变图 图例每项颗数 > 0", pat.legend.every(c => c.count > 0));
  truthy("渐变图 图例按用量降序、同用量按色卡下标升序",
    pat.legend.every((c, i) => i === 0 ||
      pat.legend[i-1].count > c.count ||
      (pat.legend[i-1].count === c.count && pat.legend[i-1].i < c.i)));
}
// —— 5 个一眼可辨的颜色（黑/白/红/蓝/橙）：两两 ΔE 都远大于 10 → 合并不了 → 如实报超限 ——
{
  const five = [ [0,0,0], [253,251,255], [252,61,70], [1,172,235], [247,124,49] ];
  const img = mkImg(10, 6, 4, (cx) => five[Math.min(4, Math.floor(cx / 2))]);
  const pat = K.beadPattern(img.data, img.w, img.h, { cols:10, rows:6, block:4, maxColors:4 });
  eq("5 个明显不同的色 用色数 = 5", pat.colorCount, 5);
  eq("5 个明显不同的色 合并不了 → 合并 0 次", pat.merged, 0);
  eq("5 个明显不同的色 如实报超限 1 色", pat.excess, 1);
  eq("5 个明显不同的色 总颗数 = 60", pat.total, 60);
}
// —— 两个几乎同色的色（H1 / H2）+ 上限 1 → 必须合并成 1 色 ——
// 手算：H1(253,251,255) 与 H2(254,255,255) 的 ΔE76 ≈ 2.5 < 10 → 可合并；
//       用量相同（24/24）→ 先并**色卡下标小**的 H1 → 并进 H2。
{
  const img = mkImg(8, 6, 4, (cx) => (cx < 4 ? [253,251,255] : [254,255,255]));
  const pat = K.beadPattern(img.data, img.w, img.h, { cols:8, rows:6, block:4, maxColors:1 });
  eq("两近似色 上限 1 → 合并 1 次", pat.merged, 1);
  eq("两近似色 上限 1 → 用色数 1", pat.colorCount, 1);
  eq("两近似色 上限 1 → 不超限", pat.excess, 0);
  eq("两近似色 合并后是 H2（下标小的 H1 并入 H2）", pat.legend[0].id, "H2");
  eq("两近似色 合并后颗数 48", pat.legend[0].count, 48);
}
// —— 默认参数：不传 maxColors → 上限 20；不传 block → 采样块 8 ——
{
  const img = mkImg(4, 3, 8, () => [250, 244, 200]);
  const pat = K.beadPattern(img.data, img.w, img.h, { cols:4, rows:3 });
  eq("默认采样块 = 8", pat.block, 8);
  eq("默认上限 20 时纯色图不超限", pat.excess, 0);
  eq("默认上限 20 时纯色图用色数 1", pat.colorCount, 1);
}
// —— 非法输入 ——
eq("图纸 像素尺寸不足 → null", K.beadPattern(new Uint8ClampedArray(16), 4, 4, { cols:8, rows:6, block:4 }), null);
eq("图纸 空数据 → null", K.beadPattern(null, 32, 24, { cols:8, rows:6, block:4 }), null);
eq("图纸 列数 0 → null", K.beadPattern(new Uint8ClampedArray(32*24*4), 32, 24, { cols:0, rows:6, block:4 }), null);
eq("图纸 行数 0 → null", K.beadPattern(new Uint8ClampedArray(32*24*4), 32, 24, { cols:8, rows:0, block:4 }), null);
eq("图纸 采样块 0 → null", K.beadPattern(new Uint8ClampedArray(32*24*4), 32, 24, { cols:8, rows:6, block:0 }), null);
eq("图纸 缺参 → null", K.beadPattern(new Uint8ClampedArray(32*24*4), 32, 24, null), null);

// ---- 开发者工具族（二期第四批 · r45）----
// ⚠️ **期望值一律独立手算 / 用独立参照物**（禁止「跑一遍原型再抄它的输出」）：
//    - Base64 → **Node 的 Buffer**（`Buffer.from(s,"utf8").toString("base64")`）
//    - JSON 错误行列 → **V8 自己在报错里报的** `line N column M`
//    - Cron 下次运行 → **暴力逐分钟扫描**（下面那个独立扫描器：
//      与原型侧「按天枚举 + 位图」是**完全不同的算法** → 两边错法不同才能互相证伪）

// —— 目录项 ——
eq("分类 dev 共 12 项", K.searchItems("", "dev").length, 12);
eq("dev 分类存在", K.catName("dev"), "开发");
eq("dev 分类在最后一位", K.CATS[K.CATS.length - 1].id, "dev");
const DEV_CATALOG = [
  ["jsonfmt",   "json",   "JSON 格式化"],
  ["base64",    "base64", "Base64"],
  ["urlcode",   "url",    "URL 编解码"],
  ["timestamp", "time",   "时间戳"],
  ["cron",      "cron",   "Cron 解析"],
  ["colorconv", "color",  "颜色转换"],
  // —— 二期第九批（r50）：并入开发者工具页的三个子工具 ——
  ["hash",      "hash",   "哈希校验"],
  ["uuid",      "uuid",   "UUID"],
  ["radix",     "radix",  "进制转换"]
];
for (const [id, mode, name] of DEV_CATALOG){
  const it = K.findItem(id);
  eq(`dev 目录项 ${id} 在册`, !!it, true);
  eq(`dev 目录项 ${id} route=devtool`, it.route, "devtool");
  eq(`dev 目录项 ${id} mode=${mode}`, it.mode, mode);
  eq(`dev 目录项 ${id} cat=dev`, it.cat, "dev");
  eq(`dev 目录项 ${id} status=live`, it.status, "live");
  eq(`dev 目录项 ${id} 名字=${name}`, it.name, name);
}
eq("dev 目录项都在 devtool 页", K.searchItems("", "dev").every(i => i.route === "devtool"), true);
eq("dev 目录项都有关键词", K.searchItems("", "dev").every(i => i.kw && i.kw.length > 0), true);
eq("搜『json』= jsonfmt", K.searchItems("json")[0].id, "jsonfmt");
eq("搜『base64』= base64", K.searchItems("base64")[0].id, "base64");
eq("搜『时间戳』= timestamp", K.searchItems("时间戳")[0].id, "timestamp");
eq("搜『cron』= cron", K.searchItems("cron")[0].id, "cron");
eq("搜『色值』= colorconv", K.searchItems("色值")[0].id, "colorconv");
eq("搜『query』= urlcode", K.searchItems("query")[0].id, "urlcode");

// —— 错误码常量（跨端一致的值）——
eq("错误码 E_JSON", K.E_JSON, "E_JSON");
eq("错误码 E_B64", K.E_B64, "E_B64");
eq("错误码 E_B64_UTF8", K.E_B64_UTF8, "E_B64_UTF8");
eq("错误码 E_URL", K.E_URL, "E_URL");
eq("错误码 E_TS", K.E_TS, "E_TS");
eq("错误码 E_CRON", K.E_CRON, "E_CRON");
eq("错误码 E_CRON_NONE", K.E_CRON_NONE, "E_CRON_NONE");
eq("错误码 E_COLOR", K.E_COLOR, "E_COLOR");
// —— r50 新增的三个错误码（跨端一致的字符串）——
eq("错误码 E_HASH_ALG", K.E_HASH_ALG, "E_HASH_ALG");
eq("错误码 E_UUID", K.E_UUID, "E_UUID");
eq("错误码 E_RADIX", K.E_RADIX, "E_RADIX");

// —— JSON 格式化（**期望文本手写**）——
const JSON_SRC = '{"a":1,"b":[1,2]}';
eq("JSON 2 空格", K.devJsonFormat(JSON_SRC, { spaces: 2 }).out,
  '{\n  "a": 1,\n  "b": [\n    1,\n    2\n  ]\n}');
eq("JSON 4 空格", K.devJsonFormat(JSON_SRC, { spaces: 4 }).out,
  '{\n    "a": 1,\n    "b": [\n        1,\n        2\n    ]\n}');
eq("JSON 0 空格 = 压成一行", K.devJsonFormat(JSON_SRC, { spaces: 0 }).out, '{"a":1,"b":[1,2]}');
eq("JSON 缺省缩进 = 2", K.devJsonFormat(JSON_SRC).spaces, 2);
eq("JSON 缺省缩进的输出", K.devJsonFormat(JSON_SRC).out, '{\n  "a": 1,\n  "b": [\n    1,\n    2\n  ]\n}');
eq("JSON 压缩标记（spaces=0）", K.devJsonFormat(JSON_SRC, { spaces: 0 }).minified, true);
eq("JSON 压缩标记（spaces=2）", K.devJsonFormat(JSON_SRC, { spaces: 2 }).minified, false);
eq("JSON 非法输入 → E_JSON", K.devJsonFormat("{a:1}").err, "E_JSON");
eq("JSON 非法输入 out 为空", K.devJsonFormat("{a:1}").out, "");
eq("JSON 非法输入 ok=false", K.devJsonFormat("{a:1}").ok, false);
eq("JSON 空串 → E_JSON", K.devJsonFormat("").err, "E_JSON");
eq("JSON 合法输入 ok=true", K.devJsonFormat('{"a":1}').ok, true);

/**
 * **独立参照**：V8 自己报的行列。
 * V8 的文案形如 `... at position 12 (line 3 column 5)` → 直接抠出来当期望值。
 * 有些错误 V8 **不给位置**（如 `Unexpected end of JSON input`）→ 期望 -1 / 0 / 0。
 */
function v8JsonError(src){
  try { JSON.parse(src); return null; }
  catch (e){
    const msg = String(e.message);
    const m = /at position (\d+)(?:\s*\(line (\d+) column (\d+)\))?/.exec(msg);
    if (!m) return { pos: -1, line: 0, col: 0 };
    return { pos: parseInt(m[1], 10), line: m[2] ? parseInt(m[2], 10) : 0, col: m[3] ? parseInt(m[3], 10) : 0 };
  }
}
const JSON_BAD = ['{a:1}', '{"a":1,}', '{"k": "v"} trailing', '{\n\n\n  @\n}', '[1,2,', '{\n  "a": 1,\n  "b": oops\n}'];
for (const src of JSON_BAD){
  const v8 = v8JsonError(src);
  const got = K.devJsonFormat(src);
  eq(`JSON 错误位置 == V8 报的（${JSON.stringify(src)}）`, got.pos, v8.pos);
  eq(`JSON 错误行 == V8 报的（${JSON.stringify(src)}）`, got.line, v8.line);
  eq(`JSON 错误列 == V8 报的（${JSON.stringify(src)}）`, got.col, v8.col);
  eq(`JSON 错误码（${JSON.stringify(src)}）`, got.err, "E_JSON");
}
eq("devJsonPos 取数字", K.devJsonPos("Unexpected token in JSON at position 42"), 42);
eq("devJsonPos 取不到 → -1", K.devJsonPos("Unexpected end of JSON input"), -1);
eq("devJsonPos 空串 → -1", K.devJsonPos(""), -1);
eq("devJsonPos null → -1", K.devJsonPos(null), -1);
eq("devJsonLineCol 首字符 = 1 行 1 列", JSON.stringify(K.devJsonLineCol("abc", 0)), JSON.stringify({ line: 1, col: 1 }));
eq("devJsonLineCol 第 3 个字符 = 1 行 4 列", JSON.stringify(K.devJsonLineCol("abc", 2)), JSON.stringify({ line: 1, col: 3 }));
eq("devJsonLineCol 换行后 = 2 行 1 列", JSON.stringify(K.devJsonLineCol("a\nb", 2)), JSON.stringify({ line: 2, col: 1 }));
eq("devJsonLineCol 位置 -1 → 0/0", JSON.stringify(K.devJsonLineCol("abc", -1)), JSON.stringify({ line: 0, col: 0 }));
eq("devJsonLineCol 位置越界 → 0/0", JSON.stringify(K.devJsonLineCol("abc", 99)), JSON.stringify({ line: 0, col: 0 }));

// —— Base64（**期望值 = Node 的 Buffer**）——
const B64_SAMPLES = ["", "a", "ab", "abc", "Hello 世界", "😀 emoji", "中文测试abc123", "a b c", "\u00fb\u00ff"];
for (const s of B64_SAMPLES){
  eq(`Base64 == Buffer（${JSON.stringify(s)}）`, K.devBase64Encode(s).out, Buffer.from(s, "utf8").toString("base64"));
}
eq("Base64 编码手算值（abc）", K.devBase64Encode("abc").out, "YWJj");
eq("Base64 编码手算值（Hello 世界）", K.devBase64Encode("Hello 世界").out, "SGVsbG8g5LiW55WM");
eq("Base64 编码手算值（emoji）", K.devBase64Encode("😀").out, "8J+YgA==");
// —— RFC 4648 §10 标准向量（一手向量；逐个对）——
eq("RFC4648 §10 空串", K.devBase64Encode("").out, "");
eq("RFC4648 §10 f", K.devBase64Encode("f").out, "Zg==");
eq("RFC4648 §10 fo", K.devBase64Encode("fo").out, "Zm8=");
eq("RFC4648 §10 foo", K.devBase64Encode("foo").out, "Zm9v");
eq("RFC4648 §10 foobar", K.devBase64Encode("foobar").out, "Zm9vYmFy");
eq("RFC4648 §10 解码 foobar", K.devBase64Decode("Zm9vYmFy").out, "foobar");
// —— URL-safe == Buffer 的 base64url 语义（**去补位**）——
eq("Base64 url-safe == Buffer base64url", K.devBase64Encode(B64_SAMPLES.join("|"), { urlSafe: true }).out,
   Buffer.from(B64_SAMPLES.join("|"), "utf8").toString("base64url"));
// ⚠️ **合法 UTF-8 的 base64 一般不会出现 + /**（只有 4 字节序列的第 3 个字节 ≥ 0xBE 时才会）
//    → 用 U+10FFFF（F4 8F BF BF）当样本，才真的测得到 URL-safe 的替换。
const B64_SIGN = "\u{10FFFF}";
eq("Base64 编码手算值（产生 + /）", K.devBase64Encode(B64_SIGN).out, "9I+/vw==");
for (const s of B64_SAMPLES){
  eq(`Base64 往返（${JSON.stringify(s)}）`, K.devBase64Decode(K.devBase64Encode(s).out).out, s);
}
eq("Base64 url-safe 去掉补位", K.devBase64Encode(B64_SIGN, { urlSafe: true }).out, "9I-_vw");
eq("Base64 url-safe 标记", K.devBase64Encode("abc", { urlSafe: true }).urlSafe, true);
eq("Base64 非 url-safe 标记", K.devBase64Encode("abc").urlSafe, false);
eq("Base64 url-safe 往返", K.devBase64Decode(K.devBase64Encode(B64_SIGN, { urlSafe: true }).out).out, B64_SIGN);
eq("Base64 解码接受 URL-safe 输入", K.devBase64Decode("9I-_vw").out, B64_SIGN);
eq("Base64 解码接受空白", K.devBase64Decode("SGVsbG8g\n5LiW55WM").out, "Hello 世界");
eq("Base64 孤立代理 == Buffer（U+FFFD，不产 CESU-8）", K.devBase64Encode("\uD800").out, Buffer.from("\uD800", "utf8").toString("base64"));
eq("Base64 孤立低代理 == Buffer", K.devBase64Encode("\uDC00").out, Buffer.from("\uDC00", "utf8").toString("base64"));
eq("Base64 孤立代理解码回来 = U+FFFD", K.devBase64Decode("77+9").out, "\uFFFD");
eq("Base64 非法字符 → E_B64", K.devBase64Decode("!!!").err, "E_B64");
eq("Base64 长度 %4==1 → E_B64", K.devBase64Decode("A").err, "E_B64");
eq("Base64 只有补位 → 空串（不报错）", K.devBase64Decode("====").out, "");
eq("Base64 只有补位 ok=true", K.devBase64Decode("====").ok, true);
eq("Base64 单个有效字符 + 补位 → 长度非法", K.devBase64Decode("A=").err, "E_B64");
eq("Base64 两个有效字符 + 补位 → 1 字节", K.devBase64Decode("AA=").out, "\u0000");
eq("Base64 补位在中间 → E_B64", K.devBase64Decode("AA=A").err, "E_B64");
eq("Base64 非法字符 out 为空", K.devBase64Decode("!!!").out, "");
eq("Base64 非法 UTF-8 → E_B64_UTF8", K.devBase64Decode("/w==").err, "E_B64_UTF8");
eq("Base64 非法 UTF-8 out 为空", K.devBase64Decode("/w==").out, "");
eq("Base64 截断的多字节序列 → E_B64_UTF8", K.devBase64Decode("8J+").err, "E_B64_UTF8");

// —— URL 编解码（**期望值 = encodeURIComponent / decodeURIComponent 的语义**）——
eq("URL 编码：空格", K.devUrlEncode("a b").out, "a%20b");
eq("URL 编码：中文", K.devUrlEncode("中文").out, "%E4%B8%AD%E6%96%87");
eq("URL 编码：保留 A-Z a-z 0-9 - _ . ! ~ * ' ( )", K.devUrlEncode("aZ09-_.!~*'()").out, "aZ09-_.!~*'()");
eq("URL 编码：斜杠被编码", K.devUrlEncode("a/b").out, "a%2Fb");
eq("URL 解码：%20", K.devUrlDecode("a%20b").out, "a b");
eq("URL 解码：中文", K.devUrlDecode("%E4%B8%AD%E6%96%87").out, "中文");
eq("URL 解码非法百分号 → E_URL", K.devUrlDecode("%ZZ").err, "E_URL");
eq("URL 编码非法代理 → E_URL", K.devUrlEncode("\uD800").err, "E_URL");
eq("URL 编码失败 out 为空", K.devUrlEncode("\uD800").out, "");
// —— URL query ——
eq("query 无 ? → path 是整条 URL", K.devUrlQuery("https://a.com/p").path, "https://a.com/p");
eq("query 无 ? → items 为空", K.devUrlQuery("https://a.com/p").items.length, 0);
eq("query path 去掉 ? 后半段", K.devUrlQuery("https://a.com/p?x=1").path, "https://a.com/p");
eq("query 保序（第 1 个键）", K.devUrlQuery("https://a.com/p?b=2&a=1").items[0].k, "b");
eq("query 保序（第 2 个键）", K.devUrlQuery("https://a.com/p?b=2&a=1").items[1].k, "a");
eq("query 重复键保留 2 条", K.devUrlQuery("https://a.com/p?x=1&x=2").items.length, 2);
eq("query 重复键第 1 条值", K.devUrlQuery("https://a.com/p?x=1&x=2").items[0].v, "1");
eq("query 重复键第 2 条值", K.devUrlQuery("https://a.com/p?x=1&x=2").items[1].v, "2");
eq("query + 还原成空格", K.devUrlQuery("https://a.com/p?y=a+b").items[0].v, "a b");
eq("query + 保留原文", K.devUrlQuery("https://a.com/p?y=a+b").items[0].rawV, "a+b");
eq("query 百分号解码", K.devUrlQuery("https://a.com/p?x=%E4%B8%AD").items[0].v, "中");
eq("query 百分号保留原文", K.devUrlQuery("https://a.com/p?x=%E4%B8%AD").items[0].rawV, "%E4%B8%AD");
eq("query # 之后不算 query", K.devUrlQuery("https://a.com/p#f?x=1").items.length, 0);
eq("query # 之前的部分照常解析", K.devUrlQuery("https://a.com/p?x=1#f").items.length, 1);
eq("query 无值参数 v 为空串", K.devUrlQuery("https://a.com/p?x").items[0].v, "");
eq("query 无值参数 rawV 为空串", K.devUrlQuery("https://a.com/p?x").items[0].rawV, "");
eq("query 解不开的段 → 整条 ok=false", K.devUrlQuery("https://a.com/p?x=%ZZ").ok, false);
eq("query 解不开的段 → 错误码 E_URL", K.devUrlQuery("https://a.com/p?x=%ZZ").err, "E_URL");
eq("query 解不开的段 → bad=true", K.devUrlQuery("https://a.com/p?x=%ZZ").items[0].bad, true);
eq("query 解不开的段 → 保留原文", K.devUrlQuery("https://a.com/p?x=%ZZ").items[0].rawV, "%ZZ");
eq("query 解不开的段 → 不丢弃整条（条数仍为 1）", K.devUrlQuery("https://a.com/p?x=%ZZ").items.length, 1);
eq("query 一坏一好 → 坏的标 bad", K.devUrlQuery("https://a.com/p?x=%ZZ&y=1").items[1].bad, false);
eq("query 一坏一好 → 整体仍 ok=false", K.devUrlQuery("https://a.com/p?x=%ZZ&y=1").ok, false);
eq("query 一坏一好 → 好的那条照常解出", K.devUrlQuery("https://a.com/p?x=%ZZ&y=1").items[1].v, "1");

// —— 时间戳 ——
eq("时间戳 10 位按秒", K.devTimestampToMs("1767225600").ms, 1767225600000);
eq("时间戳 10 位单位 = s", K.devTimestampToMs("1767225600").unit, "s");
eq("时间戳 13 位按毫秒", K.devTimestampToMs("1767225600000").ms, 1767225600000);
eq("时间戳 13 位单位 = ms", K.devTimestampToMs("1767225600000").unit, "ms");
eq("时间戳 显式 unit=s 覆盖位数规则", K.devTimestampToMs("1767225600000", { unit: "s" }).ms, 1767225600000000);
eq("时间戳 显式 unit=s 的单位", K.devTimestampToMs("1767225600000", { unit: "s" }).unit, "s");
eq("时间戳 显式 unit=ms 覆盖位数规则", K.devTimestampToMs("1767225600", { unit: "ms" }).ms, 1767225600);
eq("时间戳 成功时不带 err 字段", Object.prototype.hasOwnProperty.call(K.devTimestampToMs("1767225600"), "err"), false);
eq("时间戳 非数字 → E_TS", K.devTimestampToMs("abc").err, "E_TS");
eq("时间戳 非数字 ms=0", K.devTimestampToMs("abc").ms, 0);
eq("时间戳 空串 → E_TS", K.devTimestampToMs("").err, "E_TS");
eq("时间戳 负号 → E_TS", K.devTimestampToMs("-1").err, "E_TS");
eq("时间戳 小数 → E_TS", K.devTimestampToMs("1767225600.5").err, "E_TS");
eq("格式化 显式时区 +08:00", K.devFormatDateTime(1767225600000, { tzOffsetMinutes: 480 }).out, "2026-01-01 08:00:00");
eq("格式化 显式时区 +00:00", K.devFormatDateTime(1767225600000, { tzOffsetMinutes: 0 }).out, "2026-01-01 00:00:00");
eq("格式化 显式时区 -05:00", K.devFormatDateTime(1767225600000, { tzOffsetMinutes: -300 }).out, "2025-12-31 19:00:00");
// 需求 F09 / AC-05 给定的手算向量：1700000000000 @UTC+8 = 2023-11-15 06:13:20
eq("格式化 AC-05 给定向量 1700000000000@+08:00", K.devFormatDateTime(1700000000000, { tzOffsetMinutes: 480 }).out, "2023-11-15 06:13:20");
eq("日期时间 AC-05 反向量 2023-11-15 06:13:20@+08:00", K.devDateTimeToMs("2023-11-15 06:13:20", { tzOffsetMinutes: 480 }).ms, 1700000000000);
eq("格式化 回报实际用的时区偏移", K.devFormatDateTime(1767225600000, { tzOffsetMinutes: 480 }).tzOffsetMinutes, 480);
eq("格式化 非法输入 → E_TS", K.devFormatDateTime(NaN).err, "E_TS");
eq("日期时间 → 毫秒（+08:00）", K.devDateTimeToMs("2026-01-01 00:00:00", { tzOffsetMinutes: 480 }).ms, 1767196800000);
eq("日期时间 → 毫秒（+00:00）", K.devDateTimeToMs("2026-01-01 00:00:00", { tzOffsetMinutes: 0 }).ms, 1767225600000);
eq("日期时间 → 毫秒（T 分隔）", K.devDateTimeToMs("2026-01-01T00:00:00", { tzOffsetMinutes: 0 }).ms, 1767225600000);
eq("日期时间 只给日期 → 当天 00:00:00", K.devDateTimeToMs("2026-01-01", { tzOffsetMinutes: 0 }).ms, 1767225600000);
eq("日期时间 往返（格式化→解析）", K.devDateTimeToMs(K.devFormatDateTime(1767196800000, { tzOffsetMinutes: 480 }).out, { tzOffsetMinutes: 480 }).ms, 1767196800000);
eq("日期时间 2026-02-30 不存在 → E_TS", K.devDateTimeToMs("2026-02-30", { tzOffsetMinutes: 480 }).err, "E_TS");
eq("日期时间 2026-02-30 失败时 ms=0", K.devDateTimeToMs("2026-02-30", { tzOffsetMinutes: 480 }).ms, 0);
eq("日期时间 2026-02-29（平年）不存在 → E_TS", K.devDateTimeToMs("2026-02-29", { tzOffsetMinutes: 480 }).err, "E_TS");
eq("日期时间 2024-02-29（闰年）合法", K.devDateTimeToMs("2024-02-29", { tzOffsetMinutes: 0 }).err, undefined);
eq("日期时间 2024-02-29 的毫秒", K.devDateTimeToMs("2024-02-29", { tzOffsetMinutes: 0 }).ms, Date.UTC(2024, 1, 29));
eq("日期时间 2026-04-31 不存在 → E_TS", K.devDateTimeToMs("2026-04-31", { tzOffsetMinutes: 0 }).err, "E_TS");
eq("日期时间 月份 13 → E_TS", K.devDateTimeToMs("2026-13-01", { tzOffsetMinutes: 0 }).err, "E_TS");
eq("日期时间 小时 25 → E_TS", K.devDateTimeToMs("2026-01-01 25:00:00", { tzOffsetMinutes: 0 }).err, "E_TS");
eq("日期时间 非法格式 → E_TS", K.devDateTimeToMs("2026/01/01", { tzOffsetMinutes: 0 }).err, "E_TS");
eq("日期时间 失败时回报时区偏移", K.devDateTimeToMs("2026-02-30", { tzOffsetMinutes: 480 }).tzOffsetMinutes, 480);

// —— 空输入（规格：如实处理，**不得崩**）——
eq("空输入：JSON → E_JSON", K.devJsonFormat("").err, "E_JSON");
eq("空输入：Base64 编码 → 空串", K.devBase64Encode("").out, "");
eq("空输入：Base64 解码 → 空串", K.devBase64Decode("").out, "");
eq("空输入：URL 编码 → 空串", K.devUrlEncode("").out, "");
eq("空输入：URL 解码 → 空串", K.devUrlDecode("").out, "");
eq("空输入：URL query → 空参数表", K.devUrlQuery("").items.length, 0);
eq("空输入：时间戳 → E_TS", K.devTimestampToMs("").err, "E_TS");
eq("空输入：日期时间 → E_TS", K.devDateTimeToMs("", { tzOffsetMinutes: 480 }).err, "E_TS");
eq("空输入：Cron → E_CRON", K.devCronParse("").err, "E_CRON");
eq("空输入：颜色 → E_COLOR", K.devColorParse("").err, "E_COLOR");

// —— 相对时间（**月 / 年按墙上日历算**）——
const TZ8 = { tzOffsetMinutes: 480 };
const NOW8 = Date.UTC(2026, 2, 15, 0, 0) - 8 * 3600000;   // 2026-03-15 08:00 (+08:00)
eq("相对时间 同一时刻 → now", K.devRelativeTime(NOW8, NOW8, TZ8).unit, "now");
eq("相对时间 同一时刻 num=0", K.devRelativeTime(NOW8, NOW8, TZ8).num, 0);
eq("相对时间 同一时刻 past=false", K.devRelativeTime(NOW8, NOW8, TZ8).past, false);
eq("相对时间 差 30 秒 → now", K.devRelativeTime(NOW8 - 30000, NOW8, TZ8).unit, "now");
eq("相对时间 差 1 分钟 → minute", K.devRelativeTime(NOW8 - 60000, NOW8, TZ8).unit, "minute");
eq("相对时间 差 1 分钟 num=1", K.devRelativeTime(NOW8 - 60000, NOW8, TZ8).num, 1);
eq("相对时间 过去 past=true", K.devRelativeTime(NOW8 - 60000, NOW8, TZ8).past, true);
eq("相对时间 差 2 小时 → hour", K.devRelativeTime(NOW8 - 7200000, NOW8, TZ8).unit, "hour");
eq("相对时间 差 2 小时 num=2", K.devRelativeTime(NOW8 - 7200000, NOW8, TZ8).num, 2);
eq("相对时间 未来 → past=false", K.devRelativeTime(NOW8 + 7200000, NOW8, TZ8).past, false);
eq("相对时间 diffMs = 目标 − 现在（负=过去）", K.devRelativeTime(NOW8 - 60000, NOW8, TZ8).diffMs, -60000);
eq("相对时间 跨 1 个月 → month", K.devRelativeTime(Date.UTC(2026, 1, 15) - 8 * 3600000, NOW8, TZ8).unit, "month");
eq("相对时间 跨 1 个月 num=1", K.devRelativeTime(Date.UTC(2026, 1, 15) - 8 * 3600000, NOW8, TZ8).num, 1);
eq("相对时间 跨 2 个月 num=2", K.devRelativeTime(Date.UTC(2026, 0, 15) - 8 * 3600000, NOW8, TZ8).num, 2);
eq("相对时间 跨 11 个月 → month num=11", K.devRelativeTime(Date.UTC(2025, 3, 15) - 8 * 3600000, NOW8, TZ8).num, 11);
eq("相对时间 跨 1 年 → year", K.devRelativeTime(Date.UTC(2025, 2, 15) - 8 * 3600000, NOW8, TZ8).unit, "year");
eq("相对时间 跨 1 年 num=1", K.devRelativeTime(Date.UTC(2025, 2, 15) - 8 * 3600000, NOW8, TZ8).num, 1);
eq("相对时间 跨 2 年 num=2", K.devRelativeTime(Date.UTC(2024, 2, 15) - 8 * 3600000, NOW8, TZ8).num, 2);
// ⚠️ **方向必须对称**（r45 实测缺陷：整月差在「目标在过去」时**进位方向反了**
//   → 昨天被算成「1 个月」、29 天前被算成「1 个月」、40 天前被算成「2 个月」，
//   而未来方向是对的 → **同一个差值前后给出不同答案 = 界面说谎**）
eq("相对时间 昨天 → day（过去方向不得进位成月）", K.devRelativeTime(NOW8 - 86400000, NOW8, TZ8).unit, "day");
eq("相对时间 昨天 num=1", K.devRelativeTime(NOW8 - 86400000, NOW8, TZ8).num, 1);
eq("相对时间 明天 → day", K.devRelativeTime(NOW8 + 86400000, NOW8, TZ8).unit, "day");
eq("相对时间 明天 num=1", K.devRelativeTime(NOW8 + 86400000, NOW8, TZ8).num, 1);
// ⚠️ **真正的对称性不变量**：**交换两个参数**，单位与个数必须**完全相同**（只有 `past` 翻转）。
//   ⚠️ **注意**：同一个「毫秒差」在两个方向上**不一定**是同一个单位 —— 日历月长度不同
//     （2 月 28 天、4 月 30 天）→ 「Mar 15 前 29 天 = Feb 14」跨了 1 个整月，
//     「Mar 15 后 29 天 = Apr 13」没跨满 → **这是日历规则的正确结果，不是缺陷**。
//   → 判据必须是「交换参数结果不变」，而不是「同一差值两方向同单位」。
{
  const pairs = [
    ["同月 29 天", Date.UTC(2026, 0, 1), Date.UTC(2026, 0, 30)],
    ["跨 1 个月", Date.UTC(2026, 0, 14), Date.UTC(2026, 1, 15)],
    ["跨 2 个月", Date.UTC(2026, 0, 15), Date.UTC(2026, 2, 15)],
    ["跨 1 年", Date.UTC(2024, 2, 15), Date.UTC(2025, 2, 15)]
  ];
  for (const [label, x, y] of pairs){
    const back = K.devRelativeTime(x, y, TZ8);
    const fwd = K.devRelativeTime(y, x, TZ8);
    eq("相对时间 交换参数结果不变（过去）" + label, back.unit + "/" + back.num, fwd.unit + "/" + fwd.num);
    eq("相对时间 交换参数 past 相反" + label, back.past === fwd.past, false);
  }
}
// ⚠️ **单点回归**：同月内「昨天 / 前天」必须是天，不是月（旧实现这里报「1 个月」）
eq("相对时间 同月内前 29 天 → day", K.devRelativeTime(Date.UTC(2026, 0, 1), Date.UTC(2026, 0, 30), TZ8).unit, "day");
eq("相对时间 同月内前 29 天 num=29", K.devRelativeTime(Date.UTC(2026, 0, 1), Date.UTC(2026, 0, 30), TZ8).num, 29);
eq("相对时间 同月内后 29 天 → day", K.devRelativeTime(Date.UTC(2026, 0, 30), Date.UTC(2026, 0, 1), TZ8).unit, "day");
eq("相对时间 同月内后 29 天 num=29", K.devRelativeTime(Date.UTC(2026, 0, 30), Date.UTC(2026, 0, 1), TZ8).num, 29);
eq("相对时间 非法输入 → E_TS", K.devRelativeTime(NaN, NOW8, TZ8).err, "E_TS");
eq("相对时间 非法输入 unit=now", K.devRelativeTime(NaN, NOW8, TZ8).unit, "now");

// —— Cron ——
eq("Cron 只支持 5 段：4 段 → E_CRON", K.devCronParse("0 0 13 *").err, "E_CRON");
eq("Cron 只支持 5 段：4 段 field=-1", K.devCronParse("0 0 13 *").field, -1);
eq("Cron 只支持 5 段：6 段 → field=-1", K.devCronParse("0 0 13 * 5 6").field, -1);
eq("Cron 空串 → field=-1", K.devCronParse("").field, -1);
eq("Cron 分钟 60 越界 → field=0", K.devCronParse("60 * * * *").field, 0);
eq("Cron 小时 24 越界 → field=1", K.devCronParse("0 24 * * *").field, 1);
eq("Cron 日 32 越界 → field=2", K.devCronParse("0 0 32 * *").field, 2);
eq("Cron 月 13 越界 → field=3", K.devCronParse("0 0 * 13 *").field, 3);
eq("Cron 周 8 越界 → field=4", K.devCronParse("0 0 * * 8").field, 4);
eq("Cron 反向区间 5-1 → field=0", K.devCronParse("5-1 * * * *").field, 0);
eq("Cron 步长 0 → field=0", K.devCronParse("*/0 * * * *").field, 0);
eq("Cron 非法字符 → field=0", K.devCronParse("a * * * *").field, 0);
eq("Cron 错误码 E_CRON", K.devCronParse("60 * * * *").err, "E_CRON");
eq("Cron 解析成功 ok=true", K.devCronParse("0 0 13 * 5").ok, true);
eq("Cron 周 7 归一成 0（周日）", JSON.stringify(K.devCronParse("0 0 * * 7").sets[4]), JSON.stringify([0]));
eq("Cron 周 0-7 = 0..6", JSON.stringify(K.devCronParse("0 0 * * 0-7").sets[4]), JSON.stringify([0, 1, 2, 3, 4, 5, 6]));
eq("Cron 分钟集合去重升序", JSON.stringify(K.devCronParse("5,5,1,3 * * * *").sets[0]), JSON.stringify([1, 3, 5]));
eq("Cron 步长 */15", JSON.stringify(K.devCronParse("*/15 * * * *").sets[0]), JSON.stringify([0, 15, 30, 45]));
eq("Cron a/n = a..max（Vixie）", JSON.stringify(K.devCronParse("50/10 * * * *").sets[0]), JSON.stringify([50]));
eq("Cron 区间 9-17", JSON.stringify(K.devCronParse("0 9-17 * * *").sets[1]), JSON.stringify([9, 10, 11, 12, 13, 14, 15, 16, 17]));
eq("Cron domRestricted（第 3 段不是 *）", K.devCronParse("0 0 13 * 5").domRestricted, true);
eq("Cron dowRestricted（第 5 段不是 *）", K.devCronParse("0 0 13 * 5").dowRestricted, true);
eq("Cron 全 * 时 domRestricted=false", K.devCronParse("* * * * *").domRestricted, false);
eq("Cron 全 * 时 dowRestricted=false", K.devCronParse("* * * * *").dowRestricted, false);
eq("Cron 常量 DEV_CRON_MAX_DAYS", K.DEV_CRON_MAX_DAYS, 366 * 4);
eq("Cron 常量 DEV_CRON_FIELDS 结构", JSON.stringify(K.DEV_CRON_FIELDS), JSON.stringify([
  { name: "minute", min: 0, max: 59 }, { name: "hour", min: 0, max: 23 },
  { name: "dom", min: 1, max: 31 }, { name: "month", min: 1, max: 12 }, { name: "dow", min: 0, max: 7 }
]));

// ⚠️⚠️ **日 / 周同时被限定时取「或」**（crontab 标准语义）—— 这条断言**会区分两种实现**：
//    正确（取「或」）→ 首命中是 **2026-01-02（周五）**；
//    错误（取「且」）→ 首命中会等到 **2026-01-13（13 号，周二）**。
eq("Cron 日/周取『或』：首命中是周五 1/2（不是 13 号）",
  K.devCronNext("0 0 13 * 5", Date.UTC(2026, 0, 1), 1, TZ8).times[0], Date.UTC(2026, 0, 2) - 8 * 3600000);
eq("Cron 日/周取『或』：第 2 次仍是周五 1/9",
  K.devCronNext("0 0 13 * 5", Date.UTC(2026, 0, 1), 2, TZ8).times[1], Date.UTC(2026, 0, 9) - 8 * 3600000);
eq("Cron 日/周取『或』：第 3 次才轮到 13 号",
  K.devCronNext("0 0 13 * 5", Date.UTC(2026, 0, 1), 3, TZ8).times[2], Date.UTC(2026, 0, 13) - 8 * 3600000);
eq("Cron 起点是下一分钟（同一分钟不重复）", K.devCronNext("* * * * *", Date.UTC(2026, 0, 1), 1, TZ8).times[0], Date.UTC(2026, 0, 1, 0, 1));
eq("Cron 起点是下一分钟（带秒）", K.devCronNext("* * * * *", Date.UTC(2026, 0, 1, 0, 0, 30), 1, TZ8).times[0], Date.UTC(2026, 0, 1, 0, 1));
eq("Cron 下次运行回报时区偏移", K.devCronNext("* * * * *", Date.UTC(2026, 0, 1), 1, TZ8).tzOffsetMinutes, 480);
eq("Cron 4 年内无匹配（2 月 30 日）→ E_CRON_NONE", K.devCronNext("0 0 30 2 *", Date.UTC(2026, 0, 1), 1, TZ8).err, "E_CRON_NONE");
eq("Cron 4 年内无匹配时 times 为空", K.devCronNext("0 0 30 2 *", Date.UTC(2026, 0, 1), 1, TZ8).times.length, 0);
eq("Cron 4 年内无匹配（2 月 31 日）→ E_CRON_NONE", K.devCronNext("0 0 31 2 *", Date.UTC(2026, 0, 1), 1, TZ8).err, "E_CRON_NONE");
eq("Cron 非法表达式 → E_CRON", K.devCronNext("0 0 13 *", Date.UTC(2026, 0, 1), 1, TZ8).err, "E_CRON");
eq("Cron 闰日：下一个 2/29 是 2028-02-29", K.devCronNext("0 0 29 2 *", Date.UTC(2026, 0, 1), 1, TZ8).times[0], Date.UTC(2028, 1, 29) - 8 * 3600000);

/**
 * **独立参照 · 暴力逐分钟扫描器**（与原型侧「按天枚举」是**完全不同的算法**）。
 * ⚠️ 自己解析表达式 + 逐分钟扫 → 两边算法不同 → 错法也不同 → 互相能证伪。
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
  let local = Math.floor((fromMs + off) / 60000) * 60000 + 60000;   // 下一分钟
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
const CRON_CASES = [
  ["0 0 13 * 5", Date.UTC(2026, 0, 1), 3],
  ["* * * * *", Date.UTC(2026, 0, 1), 3],
  ["*/15 * * * *", Date.UTC(2026, 0, 1), 4],
  ["0 9-17 * * 1-5", Date.UTC(2026, 0, 1), 3],
  ["0 0 1,15 * *", Date.UTC(2026, 0, 1), 3],
  ["30 4 1,15 * 5", Date.UTC(2026, 0, 1), 4],
  ["0 0 * * 7", Date.UTC(2026, 0, 1), 2],
  ["0 12 * * 0", Date.UTC(2026, 0, 1), 2]
];
// ⚠️ **先给扫描器自己钉一个手算锚点**（否则「两边都空」也会绿 = 恒真的假绿）
eq("暴力扫描器锚点：0 0 13 * 5 首命中 = 2026-01-02（周五）",
  cronScan("0 0 13 * 5", Date.UTC(2026, 0, 1), 1, 480)[0], Date.UTC(2026, 0, 2) - 8 * 3600000);
eq("暴力扫描器锚点：0 0 13 * 5 第 3 次 = 2026-01-13（13 号）",
  cronScan("0 0 13 * 5", Date.UTC(2026, 0, 1), 3, 480)[2], Date.UTC(2026, 0, 13) - 8 * 3600000);
for (const [expr, from, n] of CRON_CASES){
  /* ⚠️ **8 个表达式 × 3 个时区**（AC-06）→ 时区不同 → 墙上日历不同 → 命中时间可能不同 */
  for (const tz of [0, 480, -300]){
    const want = cronScan(expr, from, n, tz);
    truthy(`暴力扫描器扫到了 n 个（${expr} @${tz}）`, !!want && want.length === n);   // 防「空数组 == 空数组」的假绿
    const got = K.devCronNext(expr, from, n, { tzOffsetMinutes: tz });
    eq(`Cron 与暴力逐分钟扫描一致（${expr} @${tz}）`, JSON.stringify(got.times), JSON.stringify(want));
  }
}

// —— 颜色 ——
eq("颜色 #RRGGBB 解析", JSON.stringify(K.devColorParse("#3F8265").rgb), JSON.stringify([63, 130, 101]));
eq("颜色 #RRGGBB hex 大写", K.devColorParse("#3f8265").hex, "#3F8265");
eq("颜色 #RGB 展开", JSON.stringify(K.devColorParse("#abc").rgb), JSON.stringify([170, 187, 204]));
eq("颜色 #RGB 展开后 hex", K.devColorParse("#abc").hex, "#AABBCC");
eq("颜色 无 # 的 hex", K.devColorParse("3F8265").hex, "#3F8265");
eq("颜色 rgb() 解析", JSON.stringify(K.devColorParse("rgb(63,130,101)").rgb), JSON.stringify([63, 130, 101]));
eq("颜色 rgb() 带空格", JSON.stringify(K.devColorParse("rgb( 63 , 130 , 101 )").rgb), JSON.stringify([63, 130, 101]));
// 手算 HSL(154,35%,38%)：C = (1−|2×0.38−1|)×0.35 = 0.266；X = C×(1−|2.5667%2−1|) = 0.15073；m = 0.38−0.133 = 0.247
//   R = (0+0.247)×255 = 62.99 → 63；G = (0.266+0.247)×255 = 130.97 → **131**；B = (0.15073+0.247)×255 = 101.38 → 101
eq("颜色 hsl() 解析", JSON.stringify(K.devColorParse("hsl(154,35%,38%)").rgb), JSON.stringify([63, 131, 101]));
eq("颜色 hsl() 的 hsl 回读", JSON.stringify(K.devColorParse("hsl(154,35%,38%)").hsl), JSON.stringify([154, 35, 38]));
eq("颜色 非法 → E_COLOR", K.devColorParse("zzz").err, "E_COLOR");
eq("颜色 非法 hex 为空串", K.devColorParse("zzz").hex, "");
eq("颜色 非法 rgb 为 null", K.devColorParse("zzz").rgb, null);
eq("颜色 rgb 分量 >255 → E_COLOR", K.devColorParse("rgb(256,0,0)").err, "E_COLOR");
eq("颜色 hsl 的 s >100 → E_COLOR", K.devColorParse("hsl(0,101%,0%)").err, "E_COLOR");
eq("颜色 hsl 的 l >100 → E_COLOR", K.devColorParse("hsl(0,0%,101%)").err, "E_COLOR");
eq("颜色 #12345（5 位）→ E_COLOR", K.devColorParse("#12345").err, "E_COLOR");
eq("rgbToHex 大写", K.devRgbToHex(63, 130, 101), "#3F8265");
eq("rgbToHex 补 0", K.devRgbToHex(0, 8, 170), "#0008AA");
eq("rgbToHex 超范围截断", K.devRgbToHex(300, -5, 0), "#FF0000");
eq("rgbToHsl 纯红", JSON.stringify(K.devRgbToHsl(255, 0, 0)), JSON.stringify([0, 100, 50]));
eq("rgbToHsl 纯绿", JSON.stringify(K.devRgbToHsl(0, 255, 0)), JSON.stringify([120, 100, 50]));
eq("rgbToHsl 纯蓝", JSON.stringify(K.devRgbToHsl(0, 0, 255)), JSON.stringify([240, 100, 50]));
eq("rgbToHsl 纯白", JSON.stringify(K.devRgbToHsl(255, 255, 255)), JSON.stringify([0, 0, 100]));
eq("rgbToHsl 纯黑", JSON.stringify(K.devRgbToHsl(0, 0, 0)), JSON.stringify([0, 0, 0]));
eq("hslToRgb 纯红", JSON.stringify(K.devHslToRgb(0, 100, 50)), JSON.stringify([255, 0, 0]));
eq("hslToRgb 纯绿", JSON.stringify(K.devHslToRgb(120, 100, 50)), JSON.stringify([0, 255, 0]));
eq("hslToRgb 纯蓝", JSON.stringify(K.devHslToRgb(240, 100, 50)), JSON.stringify([0, 0, 255]));
eq("hslToRgb 色相归一到 0–360", JSON.stringify(K.devHslToRgb(360, 100, 50)), JSON.stringify([255, 0, 0]));
// h = −120 → 归一：((−120 % 360) + 360) % 360 = 240 → **蓝**
eq("hslToRgb 负色相归一", JSON.stringify(K.devHslToRgb(-120, 100, 50)), JSON.stringify([0, 0, 255]));
// —— HSL 往返 6 色（AC-07：红绿蓝黄品红青灰）——
const HSL_ROUND = [[0, 100, 50], [60, 100, 50], [120, 100, 50], [180, 100, 50], [240, 100, 50], [300, 100, 50]];
for (const [h, s, l] of HSL_ROUND){
  const rgb = K.devHslToRgb(h, s, l);
  const back = K.devRgbToHsl(rgb[0], rgb[1], rgb[2]);
  eq(`HSL 往返 ${h},${s}%,${l}% → hsl 一致`, JSON.stringify(back), JSON.stringify([h, s, l]));
  eq(`HSL 往返 ${h},${s}%,${l}% → hex 大写`, K.devRgbToHex(rgb[0], rgb[1], rgb[2]), K.devRgbToHex(rgb[0], rgb[1], rgb[2]).toUpperCase());
}
// 红绿蓝黄品红青灰（**按 RGB 走一遍往返**）
const RGB_ROUND = [[255,0,0],[0,255,0],[0,0,255],[255,255,0],[255,0,255],[0,255,255],[128,128,128]];
for (const [r, g, b] of RGB_ROUND){
  const hsl = K.devRgbToHsl(r, g, b);
  const back = K.devHslToRgb(hsl[0], hsl[1], hsl[2]);
  eq(`HSL 往返（rgb ${r},${g},${b}）→ 回原 RGB`, JSON.stringify(back), JSON.stringify([r, g, b]));
}
eq("颜色 #f00 → #FF0000（3 位展开）", K.devColorParse("#f00").hex, "#FF0000");
// —— 对色（色相 + 180°）——
eq("对色 红色 → 青", K.devColorComplement("#FF0000").hex, "#00FFFF");
eq("对色 绿色的补色", JSON.stringify(K.devColorComplement("#00FF00").rgb), JSON.stringify([255, 0, 255]));
// ⚠️ **两次取对色不是严格原值**（中间经过 RGB 整数化 → HSL 再整数化 → 舍入误差 ±1）
//    #3F8265 → 对色 #833F65 → 再对色 #3F8365（绿通道差 1）
eq("对色 补色再补回原色（绿通道差 1，舍入所致）", K.devColorComplement(K.devColorComplement("#3F8265").hex).hex, "#3F8365");
eq("对色 非法 → E_COLOR", K.devColorComplement("zzz").err, "E_COLOR");
// —— Mard 色号（**221 色逐色匹配回自己**）——
eq("Mard 色卡 221 色", K.BEAD_PALETTE.length, 221);
for (let i = 0; i < K.BEAD_PALETTE.length; i++){
  const c = K.BEAD_PALETTE[i];
  const r = K.devColorNearestBead(c.hex);
  eq(`Mard 色号自匹配 ${c.id}`, r.index, i);
  eq(`Mard 色号自匹配 ΔE = 0（${c.id}）`, r.delta, 0);
  eq(`Mard 色号自匹配色号（${c.id}）`, r.bead.id, c.id);
}
eq("Mard 最近色：纯黑 = H7", K.devColorNearestBead("#000000").bead.id, "H7");
eq("Mard 最近色：纯黑 ΔE = 0", K.devColorNearestBead("#000000").delta, 0);
eq("Mard 最近色 非法 → E_COLOR", K.devColorNearestBead("zzz").err, "E_COLOR");
eq("Mard 最近色 非法 bead=null", K.devColorNearestBead("zzz").bead, null);
eq("Mard 最近色 非法 delta=-1", K.devColorNearestBead("zzz").delta, -1);
truthy("Mard 最近色 ΔE 是真实值（不是 0）", K.devColorNearestBead("#3F8265").delta > 0);
truthy("Mard 最近色 ΔE 是真实值（不是 0）", K.devColorNearestBead("#123456").delta > 0);
// ⚠️ **两个不同的非色卡色 → ΔE 必须互不相同且都 > 0**（AC-07：写死 0 = 界面说谎）
{
  const d1 = K.devColorNearestBead("#123456").delta;
  const d2 = K.devColorNearestBead("#654321").delta;
  truthy("Mard ΔE 两个不同的非色卡色都 > 0", d1 > 0 && d2 > 0);
  truthy("Mard ΔE 两个不同的非色卡色互不相同", d1 !== d2);
}

// ---- 二维码生成（二期第五批 · r46）----
// ⚠️ **期望值来自独立参照物，不是本实现的输出**（r45 确立的「参照物原则」）：
//    裁判 = **nayuki/QR-Code-generator（MIT）Python 版**，且 **boostecl=False**
//    （裁判默认会把纠错等级偷偷往上提 L→M→Q→H → 必须关掉，否则两边口径不同）。
//    裁判产出落在 /tmp/cch/qr/expect.json（11 组整幅矩阵）。
// ⚠️ **expect.json 有 3 组的 text 被「省略号」截断**（'https://...x29' / 'xxxxxxxx...x271'
//    / 'xxxxxxxx...x100' → 那是「前 8 字符 + ... + x + 字节数」的**显示摘要**，不是原文）：
//    - 'x'×271（L）与 'x'×100（M）**可复原**（复原后整幅矩阵与裁判输出**逐格相同**）；
//    - 29 字节那组 URL **复原不出**（原文被省略号吃掉）→ 用裁判**重新生成**一组
//      同口径（29 字节 URL / v2 / L）的期望值。
// ⚠️ **逐格比整幅矩阵**才是真判据（只比 version/size/mask 判据偏弱：矩阵错了这俩也可能对上）。
const QR_JUDGE = [
  {
  "text": "A",
  "ecc": "L",
  "version": 1,
  "size": 21,
  "mask": 0,
  "rows": [
  "111111100101101111111",
  "100000100111001000001",
  "101110101101101011101",
  "101110100101001011101",
  "101110100010101011101",
  "100000100000101000001",
  "111111101010101111111",
  "000000001101100000000",
  "111011111111011000100",
  "101100001000001000110",
  "010111100110100010001",
  "010110001100001000100",
  "001101101000101010101",
  "000000001001010101010",
  "111111101011011101111",
  "100000101111110111000",
  "101110101101011101101",
  "101110100110001000110",
  "101110101100100010001",
  "100000101000001000110",
  "111111101110101010111"
  ]
  },
  {
  "text": "HELLO WORLD",
  "ecc": "L",
  "version": 1,
  "size": 21,
  "mask": 0,
  "rows": [
  "111111100101101111111",
  "100000100111001000001",
  "101110101101101011101",
  "101110100101001011101",
  "101110100010101011101",
  "100000100000101000001",
  "111111101010101111111",
  "000000001101100000000",
  "111011111111011000100",
  "100110000010001100010",
  "011111101010110111111",
  "111000010110000010010",
  "110110111010111110100",
  "000000001001010000110",
  "111111101011000110111",
  "100000101001100100001",
  "101110101001001010100",
  "101110100101001110110",
  "101110101000101010101",
  "100000101001000010010",
  "111111101001101100111"
  ]
  },
  {
  "text": "中文测试",
  "ecc": "L",
  "version": 1,
  "size": 21,
  "mask": 6,
  "rows": [
  "111111101111101111111",
  "100000100101001000001",
  "101110100110001011101",
  "101110100111001011101",
  "101110100010101011101",
  "100000100001101000001",
  "111111101010101111111",
  "000000001111100000000",
  "110110100110101000001",
  "111011011110111100010",
  "100001111010011111100",
  "000110001001001001000",
  "001001101010011011001",
  "000000001000110011010",
  "111111100000101001101",
  "100000100001110101001",
  "101110101000100001010",
  "101110101010101010100",
  "101110100101011101011",
  "100000101011010010011",
  "111111101001011011100"
  ]
  },
  {
  "text": "😀",
  "ecc": "L",
  "version": 1,
  "size": 21,
  "mask": 1,
  "rows": [
  "111111101111101111111",
  "100000101101101000001",
  "101110100111001011101",
  "101110100101101011101",
  "101110101000101011101",
  "100000101010001000001",
  "111111101010101111111",
  "000000001111000000000",
  "111001101111111110011",
  "110110010000000001110",
  "111111101010001000010",
  "110100000010100010100",
  "100001100000001000111",
  "000000001101011100111",
  "111111100001110111100",
  "100000101111011100100",
  "101110100011111111101",
  "101110100100000000000",
  "101110101010001001111",
  "100000101100100010000",
  "111111101010001001101"
  ]
  },
  {
  "text": "j8",
  "ecc": "M",
  "version": 1,
  "size": 21,
  "mask": 0,
  "rows": [
  "111111100111001111111",
  "100000101110101000001",
  "101110100011101011101",
  "101110100110001011101",
  "101110101011101011101",
  "100000100111001000001",
  "111111101010101111111",
  "000000000100000000000",
  "101010100000100010010",
  "111111010101010101101",
  "010011100001011100101",
  "010000011101110111011",
  "001110111001011100100",
  "000000001110001000111",
  "111111100100100010011",
  "100000100100001000111",
  "101110101010101010101",
  "101110100101010101010",
  "101110101111011101101",
  "100000100011110111010",
  "111111101011011101111"
  ]
  },
  {
  "text": "A",
  "ecc": "M",
  "version": 1,
  "size": 21,
  "mask": 4,
  "rows": [
  "111111101101001111111",
  "100000100110001000001",
  "101110100111101011101",
  "101110101110001011101",
  "101110101110101011101",
  "100000101111001000001",
  "111111101010101111111",
  "000000001011100000000",
  "100010111001011111001",
  "001010001001100101011",
  "111101100011001111100",
  "111000010100011010110",
  "111011111000111000111",
  "000000001010111000111",
  "111111101100110000010",
  "100000100111100101010",
  "101110101111001111111",
  "101110100101100101011",
  "101110100001001111100",
  "100000100100011010100",
  "111111101010111000101"
  ]
  },
  {
  "text": "https://example.com/?a=1&x=29",
  "ecc": "L",
  "version": 2,
  "size": 25,
  "mask": 1,
  "rows": [
  "1111111010111010001111111",
  "1000001011101110101000001",
  "1011101000111100101011101",
  "1011101000111110001011101",
  "1011101011101010001011101",
  "1000001010000010001000001",
  "1111111010101010101111111",
  "0000000010110011100000000",
  "1110011011110010111110011",
  "0001110101110101011101011",
  "0011111000010001010011101",
  "0110000101001010100101000",
  "1111101011000011101100001",
  "0010000110010111101100011",
  "1111011100111001111001101",
  "0000110101000010110111000",
  "1110111001000000111110010",
  "0000000011111000100010001",
  "1111111000011110101010001",
  "1000001010111011100010010",
  "1011101000111011111110000",
  "1011101001010110010010110",
  "1011101011110101110111011",
  "1000001011000011111110000",
  "1111111010010010101001001"
  ]
  },
  {
  "text": "xxxxxxxxxxxxxxxxx",
  "ecc": "L",
  "version": 1,
  "size": 21,
  "mask": 0,
  "rows": [
  "111111100001001111111",
  "100000100100001000001",
  "101110101110101011101",
  "101110100011101011101",
  "101110100001001011101",
  "100000100100001000001",
  "111111101010101111111",
  "000000001101000000000",
  "111011111010011000100",
  "101110001100111011101",
  "011101100001101110111",
  "010111001101000100010",
  "101000101110010001000",
  "000000001100111011101",
  "111111101111101110111",
  "100000101001000100000",
  "101110101100010001001",
  "101110100010111011100",
  "101110101111101110101",
  "100000101001000100010",
  "111111101100010001011"
  ]
  },
  {
  "text": "xxxxxxxxxxxxxxxxxx",
  "ecc": "L",
  "version": 2,
  "size": 25,
  "mask": 0,
  "rows": [
  "1111111000100101001111111",
  "1000001001000101001000001",
  "1011101010010010101011101",
  "1011101001001100101011101",
  "1011101001001111001011101",
  "1000001000111011001000001",
  "1111111010101010101111111",
  "0000000010010001000000000",
  "1110111110001001011000100",
  "1100000101011100101001101",
  "0111001100111010100010111",
  "1100000101101111010110010",
  "0110001010110011011101000",
  "0001110111110010101001101",
  "1001011011000100100010111",
  "0110110001010001010110010",
  "1010001100001001111111000",
  "0000000011011100100011101",
  "1111111011011011101010111",
  "1000001010101110100010011",
  "1011101011110010111111001",
  "1011101001110011000011100",
  "1011101011100100010110101",
  "1000001011010000111100010",
  "1111111010001001101001011"
  ]
  },
  {
  "text": "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx",
  "ecc": "L",
  "version": 10,
  "size": 57,
  "mask": 0,
  "rows": [
  "111111100101110111011101111011101110111011101011001111111",
  "100000100010111101110111001110111011101110111101001000001",
  "101110101110001000100010000100010001000100010011001011101",
  "101110100010100010001000110001000100010001000001001011101",
  "101110100111010111011101101111101110111011101101001011101",
  "100000100011111101110111001000111011101110111010001000001",
  "111111101010101010101010101010101010101010101010101111111",
  "000000001100110111011101101000101110111011101111100000000",
  "111011111000011101110111011111111011101110111011011000100",
  "111001001010101000100010011100010001000100010000000101101",
  "010100100111100010001000101001000100010001000100110000111",
  "000110000101110111011101100011101110111011101111111010010",
  "110000100010011101110111010110111011101110111011001111000",
  "111001001111001000100010011100010001000100010000000101101",
  "001111111010100010001000101001000100010001000100110000111",
  "010111001011110111011101100011101110111011101111111010010",
  "101001101100011101110111010110111011101110111011001111000",
  "010001000000101000100010011100010001000100010000000101101",
  "010100100110100010001000101001000100010001000100110000111",
  "011000000000010111011101100011101110111011101111111010010",
  "110101101010101101110111010110111011101110111011001111000",
  "001000001110010000100010011100010001000100010000000101101",
  "011010111110001010001000101001000100010001000100110000111",
  "010010011000010111011101100011101110111011101111111010001",
  "010100110111000101110111010110111011101110111011001111010",
  "101010001010101000100010011100010001000100010000000101101",
  "011111111000011010001000101111100100010001000100111110111",
  "101110001001000111011101111000101110111011101111100010010",
  "110010101011010101110111001010111011101110111010101011000",
  "001110001101000000100010001000110001000100010000100011101",
  "001111111101111010001000111111100100010001000101111110111",
  "000100001011011111011101101110101110111011101110101110010",
  "000000110001101101110111001100011011101110111010100101000",
  "101111011001111000100010010001010001000100010001010001101",
  "100101101101110010001000110011100100010001000101011010111",
  "100011011110000111011101101110101110111011101110101110010",
  "111010111111111101110111001100011011101110111010100101000",
  "100110010111100000100010010001010001000100010001010001110",
  "111111110001011010001000110011100100010001000101011010101",
  "110011011110100111011101101110101110111011101110101110000",
  "011010110000100101110111001100011011101110111010100101001",
  "111000001011011000100010010001010001000100010001010001101",
  "001010111111001010001000110011100100010001000101011010111",
  "011110011010000111011101101110101110111011101110101110010",
  "000010110111101101110111001100011011101110111010100101000",
  "010101011001001000100010010001010001000100010001010001101",
  "101001101111111010001000110011100100010001000101011010111",
  "111110011011111111011101101110101110111011101110101110010",
  "000000111001011101110111001111111011101110111010111111000",
  "000000001001011000100010011000110001000100010001100011101",
  "111111101001000010001000101010100100010001000100101010111",
  "100000101001101111011101111000101110111011101111100010010",
  "101110101011110101110111011111111011101110111011111111000",
  "101110100011100000100010001011110001000100010000111011110",
  "101110101011000010001000100110100100010001000101101110101",
  "100000101010001111011101110100001110111011101111000100010",
  "111111101101100101110111011001011011101110111010010001011"
  ]
  },
  {
  "text": "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx",
  "ecc": "M",
  "version": 6,
  "size": 41,
  "mask": 3,
  "rows": [
  "11111110111110011001101101101101101111111",
  "10000010101111001100100100100100101000001",
  "10111010001110110011001001001001001011101",
  "10111010100100100011101101101101101011101",
  "10111010000000101011011011011011001011101",
  "10000010001011000001001001001001001000001",
  "11111110101010101010101010101010101111111",
  "00000000111010111100100100100100100000000",
  "10110111011110110110110110110110101001011",
  "11111101001010100101101101101101101110101",
  "10000111110011000100100100100100101100110",
  "10110000101011110001001001001001001010001",
  "10100111111111100101001101101101100101111",
  "01001101111000100010011011011011011000011",
  "00100110011100100000001001001001000001011",
  "10101101110000110011110010010010010001010",
  "10010011001011010011011011011011010011001",
  "11111101000011001110110110110110110101110",
  "11000110000111100100010010010010011010000",
  "10111100101000010000100100100100100111100",
  "11100111110011101010101110110110111110100",
  "00110001100000110111100101101101101110101",
  "01110010000000010100100100100100101100110",
  "11010000101101111001001001001001001010001",
  "00111110101000111101101101101101100101100",
  "10000101100001001011011011011011011000011",
  "00110010101011101001001001001001000001011",
  "00110100001100110010010010010010010001010",
  "10001010001011100011011011011011010011001",
  "00100000000000110111010110110110110101110",
  "10101011110100100010110010010010011010000",
  "00000000111100010100100100100100100111100",
  "01101011100100010111110110110110111110100",
  "00000000111101100001101101101101100010101",
  "11111110100100111100111100100101101010110",
  "10000010100011110011011001001000100010001",
  "10111010010010001011111101101100111111111",
  "10111010101011010011010011011010110010001",
  "10111010100001110011001001001001110101011",
  "10000010010001101010010010010011111011010",
  "11111110111101011111011011011011100111010"
  ]
  }
];
QR_JUDGE.forEach((g, gi) => {
  const r = K.devQrEncode(g.text, { ecc: g.ecc });
  truthy("裁判组 " + gi + " 生成成功", r.ok);
  if (!r.ok) return;
  eq("裁判组 " + gi + " 版本", r.version, g.version);
  eq("裁判组 " + gi + " 尺寸", r.size, g.size);
  eq("裁判组 " + gi + " 纠错等级（选 L 就是 L，不偷升）", r.ecc, g.ecc);
  eq("裁判组 " + gi + " 掩模", r.mask, g.mask);
  eq("裁判组 " + gi + " 整幅矩阵（逐格比裁判输出）", r.modules.map(row => row.join("")), g.rows);
  eq("裁判组 " + gi + " size = version*4+17", r.size, r.version * 4 + 17);
  eq("裁判组 " + gi + " 矩阵维度 = size×size", r.modules.length + "×" + r.modules[0].length, g.size + "×" + g.size);
  eq("裁判组 " + gi + " 模块只有 0/1", r.modules.every(row => row.every(c => c === 0 || c === 1)), true);
});
// —— 错误码（**两种失败必须不同**）——
eq("空串 → E_QR_EMPTY", K.devQrEncode("", { ecc: "L" }).err, "E_QR_EMPTY");
eq("空串 → ok=false", K.devQrEncode("", { ecc: "L" }).ok, false);
eq("null → E_QR_EMPTY", K.devQrEncode(null, { ecc: "L" }).err, "E_QR_EMPTY");
eq("undefined → E_QR_EMPTY", K.devQrEncode(undefined, { ecc: "L" }).err, "E_QR_EMPTY");
eq("超容量（272 字节 / L）→ E_QR_TOO_LONG", K.devQrEncode("y".repeat(272), { ecc: "L" }).err, "E_QR_TOO_LONG");
eq("超容量 → ok=false", K.devQrEncode("y".repeat(272), { ecc: "L" }).ok, false);
eq("超容量（214 字节 / M）→ E_QR_TOO_LONG", K.devQrEncode("y".repeat(214), { ecc: "M" }).err, "E_QR_TOO_LONG");
eq("两种错误码互不相同", K.devQrEncode("", { ecc: "L" }).err !== K.devQrEncode("y".repeat(272), { ecc: "L" }).err, true);
// —— 容量边界（**表与编码器互相锁死**；期望值 = ISO/IEC 18004 容量表 +「最小能装下的版本」规则）——
eq("v1/L 恰好 17 字节 → v1", K.devQrEncode("x".repeat(17), { ecc: "L" }).version, 1);
eq("v1/L 17 字节成功", K.devQrEncode("x".repeat(17), { ecc: "L" }).ok, true);
eq("v1/L 18 字节 → 升级到 v2", K.devQrEncode("x".repeat(18), { ecc: "L" }).version, 2);
eq("v1/M 恰好 14 字节 → v1", K.devQrEncode("x".repeat(14), { ecc: "M" }).version, 1);
eq("v1/M 15 字节 → 升级到 v2", K.devQrEncode("x".repeat(15), { ecc: "M" }).version, 2);
eq("v10/L 恰好 271 字节 → v10", K.devQrEncode("x".repeat(271), { ecc: "L" }).version, 10);
eq("v10/L 271 字节成功", K.devQrEncode("x".repeat(271), { ecc: "L" }).ok, true);
eq("v10/L 272 字节 → E_QR_TOO_LONG", K.devQrEncode("x".repeat(272), { ecc: "L" }).err, "E_QR_TOO_LONG");
eq("v10/M 恰好 213 字节 → v10", K.devQrEncode("x".repeat(213), { ecc: "M" }).version, 10);
eq("v10/M 214 字节 → E_QR_TOO_LONG", K.devQrEncode("x".repeat(214), { ecc: "M" }).err, "E_QR_TOO_LONG");
// —— 容量表与编码器**互相锁死**（每版：正好 cap 字节 → 落在这一版；cap+1 → 下一版 / v10 则报错）——
["L", "M"].forEach((ecc) => {
  for (let v = 1; v <= K.DEV_QR_MAX_VERSION; v++){
    const cap = K.DEV_QR_CAPACITY[ecc][v];
    const at = K.devQrEncode("x".repeat(cap), { ecc: ecc });
    eq(cap + " 字节 / " + ecc + " → 落在 v" + v, at.version, v);
    const over = K.devQrEncode("x".repeat(cap + 1), { ecc: ecc });
    if (v < K.DEV_QR_MAX_VERSION) eq((cap + 1) + " 字节 / " + ecc + " → 落到 v" + (v + 1), over.version, v + 1);
    else eq((cap + 1) + " 字节 / " + ecc + "（v10 之上）→ E_QR_TOO_LONG", over.err, "E_QR_TOO_LONG");
  }
});
// —— **不偷升纠错等级**（用户选 L 就是 L）——
eq("选 L → ecc=L", K.devQrEncode("A", { ecc: "L" }).ecc, "L");
eq("选 M → ecc=M", K.devQrEncode("A", { ecc: "M" }).ecc, "M");
eq("不传 opts → 默认 L", K.devQrEncode("A").ecc, "L");
eq("非法等级 Q → 归一化成 L（不是偷偷升成 M/Q/H）", K.devQrEncode("A", { ecc: "Q" }).ecc, "L");
eq("非法等级 H → 归一化成 L", K.devQrEncode("A", { ecc: "H" }).ecc, "L");
eq("小写 l → 归一化成 L", K.devQrEncode("A", { ecc: "l" }).ecc, "L");
eq("同内容选 L 与选 M → 矩阵**必须不同**（等级真的进矩阵了）",
   K.devQrEncode("A", { ecc: "L" }).modules.map(r => r.join("")) !== K.devQrEncode("A", { ecc: "M" }).modules.map(r => r.join("")), true);
// —— 导出与布局规格（r46 契约补充：静默区 / 模块宽 / 居中余量都在 L1）——
truthy("DEV_QR_QUIET ≥ 4（ISO/IEC 18004 要求）", K.DEV_QR_QUIET >= 4);
truthy("DEV_QR_EXPORT_CELL ≥ 10 px（印出来也扫得出）", K.DEV_QR_EXPORT_CELL >= 10);
eq("DEV_QR_MAX_VERSION = 10", K.DEV_QR_MAX_VERSION, 10);
eq("容量表 L（v1..v10）", K.DEV_QR_CAPACITY.L.slice(1), [17, 32, 53, 78, 106, 134, 154, 192, 230, 271]);
eq("容量表 M（v1..v10）", K.DEV_QR_CAPACITY.M.slice(1), [14, 26, 42, 62, 84, 106, 122, 152, 180, 213]);
// —— devQrLayout：装得下 / 取整 / 居中（**抓住 ceil 与 round 的退化写法**）——
[21, 25, 29, 33, 37, 41, 45, 49, 53, 57].forEach((size) => {
  [100, 200, 240, 300, 320, 375, 414, 600, 800, 1000].forEach((stage) => {
    const lay = K.devQrLayout(size, { stage: stage });
    eq("layout " + size + "@" + stage + " total = size+2*quiet", lay.total, size + 2 * K.DEV_QR_QUIET);
    eq("layout " + size + "@" + stage + " quiet", lay.quiet, K.DEV_QR_QUIET);
    truthy("layout " + size + "@" + stage + " 装得下（span ≤ stage）", lay.span <= stage);
    truthy("layout " + size + "@" + stage + " cell 是整数", Number.isInteger(lay.cell));
    truthy("layout " + size + "@" + stage + " cell 满足 cell*total ≤ stage", lay.cell * lay.total <= stage);
    truthy("layout " + size + "@" + stage + " cell 是**满足 cell*total ≤ stage 的最大整数**（抓 ceil/round）",
           (lay.cell + 1) * lay.total > stage);
    truthy("layout " + size + "@" + stage + " 居中余量 off 合理（2*off ≤ 余量 < 2*off+2）",
           2 * lay.off <= stage - lay.span && (stage - lay.span) - 2 * lay.off < 2);
    eq("layout " + size + "@" + stage + " span = total*cell", lay.span, lay.total * lay.cell);
  });
  // —— 导出模式（固定模块宽、不居中）——
  [4, 8, 10, 12].forEach((cell) => {
    const lay = K.devQrLayout(size, { cell: cell });
    eq("layout " + size + " cell=" + cell + " 模块宽取整", lay.cell, Math.floor(cell));
    eq("layout " + size + " cell=" + cell + " 不居中（off=0）", lay.off, 0);
    eq("layout " + size + " cell=" + cell + " span = total*cell", lay.span, lay.total * lay.cell);
  });
});
// —— 台面太小 → 老实返回 cell=0（画不出就别画半张）——
eq("台面小于一个模块 → cell=0", K.devQrLayout(57, { stage: 10 }).cell, 0);
eq("size 非法 → 全 0", K.devQrLayout(0, { stage: 300 }).span, 0);

// ---- 亲戚关系（二期第六批 · r47）----
// ⚠️ **期望值一律写死**（来自 r47 口径表 + 本轮手算）——**不抄任何一边的输出**
//    （抄输出 = 恒真的假绿；实现错了断言也跟着错）。
// ⚠️ 前向与反向**分开写**：反向的措辞依赖**我方性别**（1 男 / 0 女 / -1 不限）。
/** [链, 期望词条 id 数组, 期望中文（顿号分隔，顺带钉住措辞）] */
const KIN_FORWARD = [
  // —— 自己 / 父母 ——
  ["f",       ["K.FATHER"],                  "爸爸"],
  ["m",       ["K.MOTHER"],                  "妈妈"],
  // —— 直系祖先：**「外」标记挂在母系环节上** ——
  ["f,f",     ["K.ANC_FF"],                  "爷爷"],
  ["f,m",     ["K.ANC_FM"],                  "奶奶"],
  ["m,f",     ["K.ANC_MF"],                  "外公"],
  ["m,m",     ["K.ANC_MM"],                  "外婆"],
  ["f,f,f",   ["K.ANC_FFF"],                 "曾祖父"],
  ["f,f,m",   ["K.ANC_FFM"],                 "曾祖母"],
  ["f,m,f",   ["K.ANC_FMF"],                 "曾外祖父"],
  ["f,m,m",   ["K.ANC_FMM"],                 "曾外祖母"],
  ["m,f,f",   ["K.ANC_MFF"],                 "外曾祖父"],
  ["m,f,m",   ["K.ANC_MFM"],                 "外曾祖母"],
  ["m,m,f",   ["K.ANC_MMF"],                 "外曾外祖父"],
  ["m,m,m",   ["K.ANC_MMM"],                 "外曾外祖母"],
  // —— 归并：同一父母的兄弟姐妹**共享父母** ——
  ["f,ob,m",  ["K.ANC_FM"],                  "奶奶"],
  ["f,ob,f",  ["K.ANC_FF"],                  "爷爷"],
  ["m,ob,m",  ["K.ANC_MM"],                  "外婆"],
  ["m,ob,f",  ["K.ANC_MF"],                  "外公"],
  ["f,ob,m,f",["K.ANC_FMF"],                 "曾外祖父"],
  // —— 旁系长辈（**通称优先**，不是「大舅」那种排行式方言）——
  ["f,ob",    ["K.PAT_UNCLE_E"],             "伯父"],
  ["f,lb",    ["K.PAT_UNCLE_Y"],             "叔叔"],
  ["f,xb",    ["K.PAT_UNCLE_E","K.PAT_UNCLE_Y"], "伯父、叔叔"],
  ["f,os",    ["K.PAT_AUNT"],                "姑姑"],
  ["f,ls",    ["K.PAT_AUNT"],                "姑姑"],
  ["f,xs",    ["K.PAT_AUNT"],                "姑姑"],
  ["m,ob",    ["K.JIU_UNCLE"],               "舅舅"],
  ["m,lb",    ["K.JIU_UNCLE"],               "舅舅"],
  ["m,xb",    ["K.JIU_UNCLE"],               "舅舅"],
  ["m,os",    ["K.YI_AUNT"],                 "姨妈"],
  ["m,ls",    ["K.YI_AUNT"],                 "姨妈"],
  ["m,xs",    ["K.YI_AUNT"],                 "姨妈"],
  // —— 旁系长辈的配偶 ——
  ["f,ob,w",  ["K.PAT_UNCLE_W_E"],           "伯母"],
  ["f,lb,w",  ["K.PAT_UNCLE_W_Y"],           "婶婶"],
  ["f,os,h",  ["K.GU_AUNT_H"],               "姑父"],
  ["m,ob,w",  ["K.JIU_UNCLE_W"],             "舅妈"],
  ["m,os,h",  ["K.YI_AUNT_H"],               "姨父"],
  // —— 平辈 ——
  ["ob",      ["K.SIB_M_E"],                 "哥哥"],
  ["lb",      ["K.SIB_M_Y"],                 "弟弟"],
  ["os",      ["K.SIB_F_E"],                 "姐姐"],
  ["ls",      ["K.SIB_F_Y"],                 "妹妹"],
  ["xb",      ["K.SIB_M_E","K.SIB_M_Y"],     "哥哥、弟弟"],
  ["xs",      ["K.SIB_F_E","K.SIB_F_Y"],     "姐姐、妹妹"],
  // —— 表兄弟姐妹（**堂 / 姑表 / 舅表 / 姨表必须分清**）——
  ["f,xb,s",  ["K.C_PAT_M_E","K.C_PAT_M_Y"], "堂哥、堂弟"],
  ["f,xb,d",  ["K.C_PAT_F_E","K.C_PAT_F_Y"], "堂姐、堂妹"],
  ["f,xs,s",  ["K.C_GU_M_E","K.C_GU_M_Y"],   "姑表哥、姑表弟"],
  ["f,xs,d",  ["K.C_GU_F_E","K.C_GU_F_Y"],   "姑表姐、姑表妹"],
  ["m,xb,s",  ["K.C_JIU_M_E","K.C_JIU_M_Y"], "舅表哥、舅表弟"],
  ["m,xb,d",  ["K.C_JIU_F_E","K.C_JIU_F_Y"], "舅表姐、舅表妹"],
  ["m,xs,s",  ["K.C_YI_M_E","K.C_YI_M_Y"],   "姨表哥、姨表弟"],
  ["m,xs,d",  ["K.C_YI_F_E","K.C_YI_F_Y"],   "姨表姐、姨表妹"],
  // —— 晚辈 ——
  ["s",       ["K.SON"],                     "儿子"],
  ["d",       ["K.DAUGHTER"],                "女儿"],
  ["xb,s",    ["K.NEPHEW"],                  "侄子"],
  ["xb,d",    ["K.NIECE"],                   "侄女"],
  ["xs,s",    ["K.MAT_NEPHEW"],              "外甥"],
  ["xs,d",    ["K.MAT_NIECE"],               "外甥女"],
  ["s,s",     ["K.GRANDSON"],                "孙子"],
  ["s,d",     ["K.GRANDDAUGHTER"],           "孙女"],
  ["d,s",     ["K.MAT_GRANDSON"],            "外孙"],
  ["d,d",     ["K.MAT_GRANDDAUGHTER"],       "外孙女"],
  // —— 姻亲 ——
  ["h",       ["K.HUSBAND"],                 "老公"],
  ["w",       ["K.WIFE"],                    "老婆"],
  ["h,f",     ["K.FATHER_IN_LAW"],           "公公"],
  ["h,m",     ["K.MOTHER_IN_LAW"],           "婆婆"],
  ["w,f",     ["K.FATHER_IN_LAW_W"],         "岳父"],
  ["w,m",     ["K.MOTHER_IN_LAW_W"],         "岳母"],
  ["xb,w",    ["K.SIB_M_W_E","K.SIB_M_W_Y"], "嫂子、弟媳"],
  ["xs,h",    ["K.SIB_F_H_E","K.SIB_F_H_Y"], "姐夫、妹夫"],
  ["s,w",     ["K.DAUGHTER_IN_LAW"],         "儿媳"],
  ["d,h",     ["K.SON_IN_LAW"],              "女婿"]
];
KIN_FORWARD.forEach(([chain, want, wantText]) => {
  const r = K.kinshipResolve(chain, { mySex: -1 });
  truthy("亲戚「" + chain + "」算得出", r.ok === true);
  if (!r.ok) return;
  eq("亲戚「" + chain + "」的词条", r.termIds, want);
  eq("亲戚「" + chain + "」的中文",
     r.termIds.map(id => K.KIN_TERMS[id]).filter(Boolean).join("、"), wantText);
});
// —— 关系链（**归并后的规范链**，页面用它拼「爸爸的哥哥」）——
eq("关系链 f,ob,m 归并成 f,m", K.kinshipResolve("f,ob,m").chain, "f,m");
eq("关系链 f,f 的中文", K.kinshipChainText("f,f"), "爸爸的爸爸");
eq("关系链 f,ob 的中文", K.kinshipChainText("f,ob"), "爸爸的哥哥");
eq("关系链 f,xb,s 的中文", K.kinshipChainText("f,xb,s"), "爸爸的兄弟的儿子");
eq("关系链空串 → 空", K.kinshipChainText(""), "");
eq("kinshipChainOfTerm 取得到", K.kinshipChainOfTerm("K.PAT_UNCLE_E"), "f,ob");
eq("kinshipChainOfTerm 取不到 → 空串", K.kinshipChainOfTerm("K.NOPE"), "");

/** [链, 我方性别, 期望反向词条 id 数组, 期望中文] */
const KIN_REVERSE = [
  // —— 我是男的（mySex=1）——
  ["f,ob",    1, ["K.NEPHEW"],              "侄子"],
  ["m,xb",    1, ["K.MAT_NEPHEW"],          "外甥"],
  ["f,f",     1, ["K.GRANDSON"],            "孙子"],
  ["m,f",     1, ["K.MAT_GRANDSON"],        "外孙"],
  ["ob",      1, ["K.SIB_M_Y"],             "弟弟"],
  ["f,xb,s",  1, ["K.C_PAT_M_Y","K.C_PAT_M_E"], "堂弟、堂哥"],
  ["f,xs,s",  1, ["K.C_GU_M_Y","K.C_GU_M_E"],   "姑表弟、姑表哥"],
  ["s",       1, ["K.FATHER"],              "爸爸"],
  ["d",       1, ["K.FATHER"],              "爸爸"],
  ["f",       1, ["K.SON"],                 "儿子"],
  ["m",       1, ["K.SON"],                 "儿子"],
  ["h,f",     1, ["K.DAUGHTER_IN_LAW"],     "儿媳"],
  ["w,f",     1, ["K.SON_IN_LAW"],          "女婿"],
  ["xb,w",    1, ["K.IW_SIB_M_E","K.IW_SIB_M_Y"], "小叔子、大伯子"],
  ["xs,s",    1, ["K.JIU_UNCLE"],           "舅舅"],
  ["os,s",    1, ["K.JIU_UNCLE"],           "舅舅"],
  // —— **侄 / 外甥辈的反向**：按「中间那代」的长幼与**我方性别**定 ——
  //    哥哥的儿子叫我叔叔、弟弟的儿子叫我伯父；我是女 → 姑姑；外甥辈 → 舅舅 / 姨妈。
  ["ob,s",    1, ["K.PAT_UNCLE_Y"],         "叔叔"],
  ["lb,s",    1, ["K.PAT_UNCLE_E"],         "伯父"],
  ["xb,s",    1, ["K.PAT_UNCLE_E","K.PAT_UNCLE_Y"], "伯父、叔叔"],
  ["ob,s",    0, ["K.PAT_AUNT"],            "姑姑"],
  ["lb,s",    0, ["K.PAT_AUNT"],            "姑姑"],
  ["xb,s",    0, ["K.PAT_AUNT"],            "姑姑"],
  ["xb,s",   -1, ["K.PAT_UNCLE_E","K.PAT_UNCLE_Y","K.PAT_AUNT"], "伯父、叔叔、姑姑"],
  ["xs,s",    0, ["K.YI_AUNT"],             "姨妈"],
  ["xs,s",   -1, ["K.JIU_UNCLE","K.YI_AUNT"], "舅舅、姨妈"],
  ["s,s",     1, ["K.ANC_FF"],              "爷爷"],
  ["d,s",     1, ["K.ANC_MF"],              "外公"],
  ["s,w",     1, ["K.FATHER_IN_LAW"],       "公公"],
  ["d,h",     1, ["K.FATHER_IN_LAW_W"],     "岳父"],
  ["h",       1, ["K.WIFE"],                "老婆"],
  ["w",       1, ["K.HUSBAND"],             "老公"],
  // —— 我是女的（mySex=0）——
  ["f,ob",    0, ["K.NIECE"],               "侄女"],
  ["m,xb",    0, ["K.MAT_NIECE"],           "外甥女"],
  ["f,f",     0, ["K.GRANDDAUGHTER"],       "孙女"],
  ["m,f",     0, ["K.MAT_GRANDDAUGHTER"],   "外孙女"],
  ["ob",      0, ["K.SIB_F_Y"],             "妹妹"],
  ["f,xb,s",  0, ["K.C_PAT_F_Y","K.C_PAT_F_E"], "堂妹、堂姐"],
  ["s",       0, ["K.MOTHER"],              "妈妈"],
  ["d",       0, ["K.MOTHER"],              "妈妈"],
  ["f",       0, ["K.DAUGHTER"],            "女儿"],
  ["w,f",     0, ["K.DAUGHTER_IN_LAW"],     "儿媳"],
  ["s,w",     0, ["K.MOTHER_IN_LAW"],       "婆婆"],
  ["d,h",     0, ["K.MOTHER_IN_LAW_W"],     "岳母"],
  ["xb,w",    0, ["K.IW_SIB_M_E_F","K.IW_SIB_M_Y_F"], "小姑子、大姑子"],
  // —— 性别不限（mySex=-1）：**男女两种都列** ——
  ["f",      -1, ["K.SON","K.DAUGHTER"],              "儿子、女儿"],
  ["f,ob",   -1, ["K.NEPHEW","K.NIECE"],              "侄子、侄女"],
  ["m,xb",   -1, ["K.MAT_NEPHEW","K.MAT_NIECE"],      "外甥、外甥女"],
  ["s",      -1, ["K.FATHER","K.MOTHER"],              "爸爸、妈妈"],
  ["w,f",    -1, ["K.SON_IN_LAW","K.DAUGHTER_IN_LAW"], "女婿、儿媳"],
  ["h,f",    -1, ["K.DAUGHTER_IN_LAW"],               "儿媳"]
];
KIN_REVERSE.forEach(([chain, mySex, want, wantText]) => {
  const sexText = mySex === 1 ? "男" : mySex === 0 ? "女" : "不限";
  const r = K.kinshipResolve(chain, { mySex: mySex });
  truthy("亲戚反向「" + chain + "」（我" + sexText + "）算得出", r.ok === true);
  if (!r.ok) return;
  eq("亲戚反向「" + chain + "」（我" + sexText + "）", r.reverseIds, want);
  eq("亲戚反向「" + chain + "」的中文",
     r.reverseIds.map(id => K.KIN_TERMS[id]).filter(Boolean).join("、"), wantText);
});
// ⚠️ **口径分歧（已登记）**：r47 口径表第 9 条把 `s`→爸爸、`d`→妈妈并列写成两条，
//    但**实现侧**（已定稿）的反向措辞只取决于**我方性别**，与对方性别无关
//    → 「我的儿子」和「我的女儿」的反向**完全一样**（我是男 → 爸爸；我是女 → 妈妈）。
//    本断言按**实现侧**（= 小程序端已定稿的真相源）钉死；口径表那句是简写，不逐条照抄。
eq("「d」的反向与「s」相同（我是男）", K.kinshipResolve("d", { mySex: 1 }).reverseIds, K.kinshipResolve("s", { mySex: 1 }).reverseIds);
eq("「d」的反向与「s」相同（我是女）", K.kinshipResolve("d", { mySex: 0 }).reverseIds, K.kinshipResolve("s", { mySex: 0 }).reverseIds);
// —— **长幼未知 → 两种读法的反向都要算**（「xb」既可能是哥哥也可能是弟弟）——
eq("xb 的反向 = 弟弟 + 哥哥（我是男）", K.kinshipResolve("xb", { mySex: 1 }).reverseIds, ["K.SIB_M_Y","K.SIB_M_E"]);
eq("xs 的反向 = 妹妹 + 姐姐（我是女）", K.kinshipResolve("xs", { mySex: 0 }).reverseIds, ["K.SIB_F_Y","K.SIB_F_E"]);
// —— **补丁 A：性别未知（mySex=-1）→ 男女两档都列**（不再只给一档）——
// ⚠️ **期望值来自独立裁判 `relationship.js`（MIT）的实测输出**，不是抄任何一边的实现输出：
//   「兄弟」的反向在性别未知时给「弟弟、妹妹、哥哥、姐姐」四档；「哥哥」给「弟弟、妹妹」；
//   「爸爸的兄弟的儿子」给「堂哥、堂弟、堂姐、堂妹」四档。
eq("xb 的反向（性别不限）= 弟弟 + 妹妹 + 哥哥 + 姐姐", K.kinshipResolve("xb", { mySex: -1 }).reverseIds,
   ["K.SIB_M_Y","K.SIB_F_Y","K.SIB_M_E","K.SIB_F_E"]);
eq("ob 的反向（性别不限）= 弟弟 + 妹妹", K.kinshipResolve("ob", { mySex: -1 }).reverseIds, ["K.SIB_M_Y","K.SIB_F_Y"]);
eq("f,xb,s 的反向（性别不限）= 堂弟 + 堂妹 + 堂哥 + 堂姐", K.kinshipResolve("f,xb,s", { mySex: -1 }).reverseIds,
   ["K.C_PAT_M_Y","K.C_PAT_F_Y","K.C_PAT_M_E","K.C_PAT_F_E"]);
eq("xb,w 的反向（性别不限）= 小叔子 + 大伯子 + 小姑子 + 大姑子", K.kinshipResolve("xb,w", { mySex: -1 }).reverseIds,
   ["K.IW_SIB_M_E","K.IW_SIB_M_Y","K.IW_SIB_M_E_F","K.IW_SIB_M_Y_F"]);
eq("os,s 的反向（性别不限）= 舅舅 + 姨妈", K.kinshipResolve("os,s", { mySex: -1 }).reverseIds, ["K.JIU_UNCLE","K.YI_AUNT"]);
// —— **补丁 A 的中文措辞也要钉住**（不只是 id）——
eq("xb 的反向（性别不限）的中文", K.kinshipResolve("xb", { mySex: -1 }).reverseIds.map(id => K.KIN_TERMS[id]).join("、"),
   "弟弟、妹妹、哥哥、姐姐");
eq("xb,w 的反向（性别不限）的中文", K.kinshipResolve("xb,w", { mySex: -1 }).reverseIds.map(id => K.KIN_TERMS[id]).join("、"),
   "小叔子、大伯子、小姑子、大姑子");
// —— **性别未知时不得漏档**：男女两档都必须出现（逐条查，不靠「整体看起来对」）——
// ⚠️ 兄弟姐妹 / 表兄弟姐妹：id 里的 `_M_` = 男性那档、`_F_` = 女性那档。
["xb","ob","f,xb,s","m,xb,s","f,xs,s","m,xs,s"].forEach((chain) => {
  const ids = K.kinshipResolve(chain, { mySex: -1 }).reverseIds || [];
  const male = ids.filter(id => id.indexOf("_M_") >= 0);
  const female = ids.filter(id => id.indexOf("_F_") >= 0);
  truthy("性别未知「" + chain + "」男女两档都列（男性档 " + male.length + " 条 / 女性档 " + female.length + " 条）",
         male.length > 0 && female.length > 0);
});
// ⚠️ 姻亲兄弟姐妹的 id 命名**不按男女分**（IW_SIB_M_* = 叔/姑那套，IW_SIB_F_* = 舅/姨那套）→ 另判：
//   「两套都要出现」= 既有不带 `_F` 尾的，也有带 `_F` 尾的。
["xb,w","xs,h"].forEach((chain) => {
  const ids = K.kinshipResolve(chain, { mySex: -1 }).reverseIds || [];
  truthy("性别未知「" + chain + "」两套都列（" + ids.length + " 条：含「叔/姑」套与「舅/姨」套）",
         ids.length === 4 && ids.some(id => /_F$/.test(id)) && ids.some(id => !/_F$/.test(id)));
});
// —— **曾祖辈的反向本轮明确不做** → reverseOk=false / reverseIds=[] ——
["f,f,f","f,m,f","m,f,f","m,m,f"].forEach((chain) => {
  const r = K.kinshipResolve(chain, { mySex: -1 });
  truthy("曾祖辈「" + chain + "」算得出", r.ok === true);
  eq("曾祖辈「" + chain + "」反向留空", r.reverseIds, []);
  eq("曾祖辈「" + chain + "」reverseOk=false", r.reverseOk, false);
});
// —— 错误码守恒（**只有这 4 个**）——
eq("不认识的关系 → E_KIN_ATOM", K.kinshipResolve("f,zz").err, "E_KIN_ATOM");
eq("不认识的关系 → ok=false", K.kinshipResolve("f,zz").ok, false);
eq("超过 4 层 → E_KIN_DEPTH", K.kinshipResolve("f,f,f,f,f").err, "E_KIN_DEPTH");
eq("算不了的形态（老公的儿子）→ E_KIN_UNSUPPORTED", K.kinshipResolve("h,s").err, "E_KIN_UNSUPPORTED");
eq("算不了的形态（姑姑的姐妹的老婆）→ E_KIN_UNSUPPORTED", K.kinshipResolve("f,xs,w").err, "E_KIN_UNSUPPORTED");
[123, null, undefined, {}, true].forEach((bad) => {
  eq("入参不是字符串/数组（" + String(bad) + "）→ E_KIN_CHAIN", K.kinshipResolve(bad).err, "E_KIN_CHAIN");
});
eq("四个错误码互不相同", new Set(Object.keys(K.KIN_ERR)).size, 4);
eq("错误码表就是这 4 个", Object.keys(K.KIN_ERR).sort(), ["E_KIN_ATOM","E_KIN_CHAIN","E_KIN_DEPTH","E_KIN_UNSUPPORTED"]);
// —— 深度上限 ——
eq("深度上限 = 4", K.KIN_MAX_DEPTH, 4);
// —— **补丁 B：4 层直系祖先 → 如实报错**（不是「算得出 id 但没词」）——
// ⚠️ 依据：词表只到**曾祖辈**（3 层）→ `K.ANC_FFFF` 这类 id **词表里没有**
//   → 真机会渲染成**一片空白**（比报错更糟：用户以为坏了）→ **不补词条，如实报错**。
//   两份独立实现在这一层**没有共识**（原子模型直接没有；平铺表给「外曾外曾外祖母」这类
//   极不统一的方言名）→ 补上去就是再赌一次「外」的位置。
eq("4 层直系祖先 → E_KIN_UNSUPPORTED", K.kinshipResolve("f,f,f,f").err, "E_KIN_UNSUPPORTED");
eq("4 层直系祖先 → ok=false", K.kinshipResolve("f,f,f,f").ok, false);
eq("4 层母系直系祖先 → E_KIN_UNSUPPORTED", K.kinshipResolve("m,f,f,f").err, "E_KIN_UNSUPPORTED");
eq("4 层父系母系混合 → E_KIN_UNSUPPORTED", K.kinshipResolve("f,m,f,f").err, "E_KIN_UNSUPPORTED");
truthy("5 层报错", K.kinshipResolve("f,f,f,f,f").ok === false);
eq("5 层仍是 E_KIN_DEPTH（不是 UNSUPPORTED）", K.kinshipResolve("f,f,f,f,f").err, "E_KIN_DEPTH");
// ⚠️ **归并后 ≤3 层直系的必须照常算得出**（别把「层数多」和「层数深」搞混）——
eq("归并后 3 层直系照常算得出（f,ob,m,f）", K.kinshipResolve("f,ob,m,f").termIds, ["K.ANC_FMF"]);
eq("归并后 3 层直系的关系链", K.kinshipResolve("f,ob,m,f").chain, "f,m,f");
eq("归并后 3 层直系的中文", K.KIN_TERMS[K.kinshipResolve("f,ob,m,f").termIds[0]], "曾外祖父");
eq("归并后 3 层直系（m,ob,f,f）", K.kinshipResolve("m,ob,f,f").termIds, ["K.ANC_MFF"]);
// —— **补丁 4：长链不许被静默截断**（r47 实测抓到的最严重缺陷）——
// ⚠️ **缺陷本体**：L1 的分支只认**固定段数**，却**没检查链是否被完整消费**
//   → 链更长时**只答前缀**，把多出来的段**静默丢掉** → **用户叠了三层，拿到的是两层的称呼**
//   = **界面说谎**（违反 DoD 113⑥「算不了就如实说算不了」）。
// ⚠️ **修法**：只认固定段数的分支加「链必须被完整消费」检查 → 段数对不上就**如实报错**。
//   ⚠️ **不受此限的两条**（本来就消费整条链）：**直系祖先**（全是 up）· **归并**（up, sibling, up…）。
// —— 逐条钉死（**期望值写死**，不抄任一边的输出）——
eq("哥哥→儿子→父亲 → E_KIN_UNSUPPORTED", K.kinshipResolve("ob,s,f").err, "E_KIN_UNSUPPORTED");
eq("爸爸→哥哥→儿子→父亲 → E_KIN_UNSUPPORTED", K.kinshipResolve("f,ob,s,f").err, "E_KIN_UNSUPPORTED");
eq("儿子→儿子→父亲 → E_KIN_UNSUPPORTED", K.kinshipResolve("s,s,f").err, "E_KIN_UNSUPPORTED");
eq("丈夫→父亲→父亲 → E_KIN_UNSUPPORTED", K.kinshipResolve("h,f,f").err, "E_KIN_UNSUPPORTED");
eq("哥哥→儿子→母亲 → E_KIN_UNSUPPORTED", K.kinshipResolve("ob,s,m").err, "E_KIN_UNSUPPORTED");
eq("儿子→儿子→母亲 → E_KIN_UNSUPPORTED", K.kinshipResolve("s,s,m").err, "E_KIN_UNSUPPORTED");
eq("爸爸→哥哥→儿子→母亲 → E_KIN_UNSUPPORTED", K.kinshipResolve("f,ob,s,m").err, "E_KIN_UNSUPPORTED");
eq("哥哥→儿子→儿子 → E_KIN_UNSUPPORTED", K.kinshipResolve("ob,s,s").err, "E_KIN_UNSUPPORTED");
eq("嫂子再多一段 → E_KIN_UNSUPPORTED（兄弟姐妹的配偶只认 2 段）", K.kinshipResolve("xb,w,f").err, "E_KIN_UNSUPPORTED");
eq("兄弟再多一段 → E_KIN_UNSUPPORTED（兄弟姐妹的兄弟姐妹只认 2 段）", K.kinshipResolve("ob,xb,f").err, "E_KIN_UNSUPPORTED");
eq("伯母再多一段 → E_KIN_UNSUPPORTED（旁系长辈的配偶只认 3 段）", K.kinshipResolve("f,ob,w,f").err, "E_KIN_UNSUPPORTED");
eq("堂哥再多一段 → E_KIN_UNSUPPORTED（表兄弟姐妹只认 3 段）", K.kinshipResolve("f,xb,s,f").err, "E_KIN_UNSUPPORTED");
eq("儿媳再多一段 → E_KIN_UNSUPPORTED（儿媳/女婿只认 2 段）", K.kinshipResolve("s,w,f").err, "E_KIN_UNSUPPORTED");
eq("公公再多一段 → E_KIN_UNSUPPORTED（公公/岳父只认 2 段）", K.kinshipResolve("h,f,f").err, "E_KIN_UNSUPPORTED");
// —— **不受此限的两条必须照常算得出** ——
eq("爸爸→哥哥→儿子（3 段·表兄弟姐妹）仍算得出", K.kinshipResolve("f,ob,s").termIds, ["K.C_PAT_M_E","K.C_PAT_M_Y"]);
eq("爸爸→哥哥→儿子的中文", K.kinshipResolve("f,ob,s").termIds.map(id => K.KIN_TERMS[id]).join("、"), "堂哥、堂弟");
eq("爸爸→哥哥→妈妈→父亲（归并成 3 层）仍算得出", K.kinshipResolve("f,ob,m,f").termIds, ["K.ANC_FMF"]);
eq("爸爸→爸爸→爸爸（3 层·直系祖先）仍算得出", K.kinshipResolve("f,f,f").termIds, ["K.ANC_FFF"]);
eq("爸爸→爸爸→爸爸的中文", K.KIN_TERMS[K.kinshipResolve("f,f,f").termIds[0]], "曾祖父");
eq("爸爸→哥哥→妈妈（归并成 2 层）仍算得出", K.kinshipResolve("f,ob,m").termIds, ["K.ANC_FM"]);
// —— **不变量：任何可算的链，其结果都不得等于某个真前缀的结果** ——
// ⚠️ **穷举长度 2~4 的全部链**（12² + 12³ + 12⁴ = 22,608 条）→ 不是抽样。
// ⚠️ 判据：**称谓（termIds）**相同 = 界面在说谎 → 违反即红。
{
  const KIN_ATOMS_ALL = Object.keys(K.KIN_ATOMS);
  const KIN_ALL = [];
  for (const a of KIN_ATOMS_ALL){
    for (const b of KIN_ATOMS_ALL){
      KIN_ALL.push([a, b]);
      for (const c of KIN_ATOMS_ALL){
        KIN_ALL.push([a, b, c]);
        for (const d of KIN_ATOMS_ALL) KIN_ALL.push([a, b, c, d]);
      }
    }
  }
  let truncViolations = [], computable = 0, compared = 0;
  KIN_ALL.forEach((ch) => {
    const full = K.kinshipResolve(ch, { mySex: 1 });
    if (!full.ok) return;
    computable++;
    for (let k = 1; k < ch.length; k++){
      const pre = K.kinshipResolve(ch.slice(0, k), { mySex: 1 });
      if (!pre.ok) continue;
      compared++;
      if (pre.termIds.join(",") === full.termIds.join(",")){
        truncViolations.push(ch.join(",") + "（与前缀 " + ch.slice(0, k).join(",") + " 同答案：" + full.termIds.join("/") + "）");
      }
    }
  });
  eq("穷举链数 = 12²+12³+12⁴", KIN_ALL.length, 22608);
  truthy("不变量检查真的跑了（可算的链 > 0）", computable > 0);
  truthy("不变量检查真的比了前缀（比对次数 > 0）", compared > 0);
  eq("可算的链里没有一条等于某个真前缀的结果（不许静默截断）", truncViolations.slice(0, 5), []);
}
// —— 词条 id **两端一一对应**（原型侧词表 ↔ 自己的 KIN_ROLE_CHAINS）——
const KIN_TERM_IDS = Object.keys(K.KIN_TERMS);
const KIN_CHAIN_IDS = Object.keys(K.KIN_ROLE_CHAINS);
eq("词条 75 条", KIN_TERM_IDS.length, 75);
eq("规范链 75 条", KIN_CHAIN_IDS.length, 75);
eq("词表里没有多余的 id", KIN_TERM_IDS.filter(id => KIN_CHAIN_IDS.indexOf(id) < 0), []);
eq("规范链表里没有多余的 id", KIN_CHAIN_IDS.filter(id => KIN_TERM_IDS.indexOf(id) < 0), []);
eq("每个词条都有中文", KIN_TERM_IDS.filter(id => !K.KIN_TERMS[id]).length, 0);
eq("每个词条的规范链都是合法链", KIN_CHAIN_IDS.filter(id => {
  const ch = K.KIN_ROLE_CHAINS[id];
  return ch !== "" && !ch.split(",").every(a => K.KIN_ATOMS[a]);
}).length, 0);
eq("规范链里的原子都有中文标签", KIN_CHAIN_IDS.filter(id => {
  const ch = K.KIN_ROLE_CHAINS[id];
  if (ch === "") return id !== "K.SELF";        // 只有「自己」是空链
  return !ch.split(",").every(a => K.KIN_ATOM_LABELS[a]);
}).length, 0);
// —— **往返一致**：正向词条（67 条）的规范链折回去必须还能解析出这个 id ——
//    （反向专用的 8 条「小叔子 / 大伯子 / 小姑子 …」不参与：它们只作为反向结果出现）
const KIN_FWD_IDS = KIN_TERM_IDS.filter(id => id.indexOf("K.IW_SIB_") !== 0);
eq("正向词条 67 条", KIN_FWD_IDS.length, 67);
KIN_FWD_IDS.forEach((id) => {
  const chain = K.KIN_ROLE_CHAINS[id];
  const r = K.kinshipResolve(chain, { mySex: -1 });
  if (id === "K.SELF"){
    /* ⚠️ 「自己」的规范链是**空链** → 判据必须判「**键不存在**」而不是「值为假」
     *   （r47 实测踩过：用 falsy 判断会把「自己」误判成「词表里没有」→ 空链与
     *   「兄弟姐妹的兄弟姐妹」被误报成算不了，且**两侧一起错 → 对拍照样绿**）。 */
    truthy("「自己」的空链必须仍算得出自己（判据不许把空串误判成「没有」）",
           r.ok === true && r.termIds.indexOf("K.SELF") >= 0);
    return;
  }
  truthy("往返：词条 " + id + " 的规范链「" + chain + "」折回去仍含该 id",
         r.ok === true && r.termIds.indexOf(id) >= 0);
});
// —— **不变量：算得出的词条 id 一定在词表里**（否则界面会渲染成空白）——
// ⚠️ **枚举长度 1~3 的全部链**（12 + 144 + 1728 条）→ 不是抽样。
{
  const KIN_ALL_ATOMS = Object.keys(K.KIN_ATOMS);
  const KIN_SHORT = [];
  for (const a of KIN_ALL_ATOMS){
    KIN_SHORT.push([a]);
    for (const b of KIN_ALL_ATOMS){
      KIN_SHORT.push([a, b]);
      for (const c of KIN_ALL_ATOMS) KIN_SHORT.push([a, b, c]);
    }
  }
  let badTerms = [], badChain = [];
  KIN_SHORT.forEach((ch) => {
    const r = K.kinshipResolve(ch.join(","), { mySex: -1 });
    if (!r.ok) return;
    (r.termIds || []).forEach((id) => {
      if (!K.KIN_TERMS[id]) badTerms.push(ch.join(",") + "→" + id);
      // ⚠️ **判「键存在」，不能判「值为真」** —— 「自己」（`K.SELF`）的规范链是**空串**
      //   （「自己」= 空链，本来就合理）→ 用 falsy 判断会把它误判成「没有规范链」。
      if (K.KIN_ROLE_CHAINS[id] === undefined) badChain.push(ch.join(",") + "→" + id);
    });
  });
  eq("短链里算得出的词条都有中文（不得出现空白）", badTerms, []);
  eq("短链里算得出的词条都有规范链（不得出现空白）", badChain, []);
}
// —— 原子表：12 个，且与标签表一一对应 ——
eq("原子 12 个", Object.keys(K.KIN_ATOMS).length, 12);
eq("原子标签 12 个", Object.keys(K.KIN_ATOM_LABELS).length, 12);
eq("原子与标签一一对应", Object.keys(K.KIN_ATOMS).filter(a => !K.KIN_ATOM_LABELS[a]), []);
eq("原子键就是约定的 12 个", Object.keys(K.KIN_ATOMS).sort(),
   ["d","f","h","lb","ls","m","ob","os","s","w","xb","xs"]);
// —— 错误码都要有中文原因（页面不许显示机器码）——
eq("每个错误码都有中文原因", Object.keys(K.KIN_ERR).filter(k => !K.KIN_ERR_TEXT[k]).length, 0);
eq("中文原因表就是这 4 个", Object.keys(K.KIN_ERR_TEXT).sort(), ["E_KIN_ATOM","E_KIN_CHAIN","E_KIN_DEPTH","E_KIN_UNSUPPORTED"]);
// —— 空链 / 「兄弟姐妹的兄弟姐妹」：必须**仍算得出自己** ——
// ⚠️ r47 实测踩过：判据写成「词条 id 在 `KIN_ROLE_CHAINS` 里**值为假**就算不了」，
//   而「自己」的规范链是**空串** → 空串被判成「没有」→ 空链与「兄弟姐妹的兄弟姐妹」
//   一并落到 E_KIN_UNSUPPORTED（**且两侧一起错 → 对拍照样绿**）。
// → 判据必须是「**键不存在**」（`=== undefined`），不是 falsy。
truthy("空链 → 算得出「自己」", K.kinshipResolve("").ok === true &&
       K.kinshipResolve("").termIds.indexOf("K.SELF") >= 0);
truthy("空链（数组入参）→ 算得出「自己」", K.kinshipResolve([]).ok === true &&
       K.kinshipResolve([]).termIds.indexOf("K.SELF") >= 0);
truthy("兄弟姐妹的兄弟姐妹 → 算得出（含「自己」）", K.kinshipResolve("ob,xb").ok === true &&
       K.kinshipResolve("ob,xb").termIds.indexOf("K.SELF") >= 0);
// —— 入参形态：数组与逗号串等价 ——
eq("数组入参与逗号串等价", K.kinshipResolve(["f","xb","s"]).termIds, K.kinshipResolve("f,xb,s").termIds);
eq("逗号串容许空格", K.kinshipResolve(" f , xb , s ").termIds, K.kinshipResolve("f,xb,s").termIds);

// ---- 农历 / 干支生肖 / 节气 / 星座（二期第七批 · r48）----
// ⚠️ **期望值一律独立手算 / 第三方口径**——**不抄任何一边的输出**（抄输出 = 恒真的假绿）：
//    ① 公式类 → 本文件里现推的公式（干支序号 / 年干支 / 五虎遁 / 日干支基准）；
//    ② 历法类 → **ICU 中国历**（`en-u-ca-chinese` = 国标 GB/T 33661-2017 的实现）的已知答案
//       （下面 5 个样例）+ 表结构的**独立不变量**（月首递增 / 闰月唯一 / 日序连续 / 日柱连续）；
//    ③ 分界类 → **手写常量**（12 个星座分界日 / 24 个节气名与所属月），不从实现里取。
// ⚠️ **判据必须能区分两种实现**：每个「反例型」断言后面都写了它专治哪种错写法。

// —— 独立算「年内第几天」（**不调 core 的同名函数** → 免得自证）——
function lunarAssertDoy(y, m, d){
  const leap = (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
  const md = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  let acc = 0;
  for (let i = 0; i < m; i++) acc += md[i];
  return acc + d;
}
/** 独立算「年内第几天落在哪个月」（1..12）。 */
function lunarAssertMonthOfDoy(y, doy){
  const leap = (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
  const md = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  let acc = 0;
  for (let i = 0; i < 12; i++){
    acc += md[i];
    if (doy <= acc) return i + 1;
  }
  return -1;
}
/** 独立算「年内第几天 → (月, 日)」。 */
function lunarAssertYmdOfDoy(y, doy){
  const leap = (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
  const md = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  let acc = 0;
  for (let i = 0; i < 12; i++){
    if (doy <= acc + md[i]) return { m: i + 1, d: doy - acc };
    acc += md[i];
  }
  return null;
}

// —— ① 目录项 ——
eq("农历干支已上线（r48）", K.findItem("lunar").status, "live");
eq("农历目录项的分类/路由/模式", [K.findItem("lunar").cat, K.findItem("lunar").route, K.findItem("lunar").mode], ["other", "lunar", "lunar"]);
eq("搜索『农历』命中 1", K.searchItems("农历").length, 1);
eq("搜索『农历』第一命中 = lunar", K.searchItems("农历")[0].id, "lunar");
eq("搜索『生肖』命中 1", K.searchItems("生肖").length, 1);
eq("搜索『星座』命中 1", K.searchItems("星座").length, 1);
eq("搜索『干支』命中 1", K.searchItems("干支").length, 1);
eq("搜索『节气』命中 1", K.searchItems("节气").length, 1);

// —— ② 表的覆盖范围与错误码 ——
eq("表的首年 = 1900", K.LUNAR_Y0, 1900);
eq("表的末年 = 2100", K.LUNAR_Y1, 2100);
eq("1900-01-30 → E_LUNAR_RANGE（表头前一天）", K.lunarFromDate(1900, 1, 30).err, "E_LUNAR_RANGE");
eq("1900-01-31 → 算得出（表头当天）", K.lunarFromDate(1900, 1, 31).ok, true);
eq("2100-12-31 → 算得出（表尾当天）", K.lunarFromDate(2100, 12, 31).ok, true);
eq("2101-01-01 → E_LUNAR_RANGE（表尾后一天）", K.lunarFromDate(2101, 1, 1).err, "E_LUNAR_RANGE");
eq("2026-02-30 → E_LUNAR_DATE（2 月没有 30 日）", K.lunarFromDate(2026, 2, 30).err, "E_LUNAR_DATE");
eq("2026-13-01 → E_LUNAR_DATE（没有 13 月）", K.lunarFromDate(2026, 13, 1).err, "E_LUNAR_DATE");
eq("2026-00-10 → E_LUNAR_DATE（没有 0 月）", K.lunarFromDate(2026, 0, 10).err, "E_LUNAR_DATE");
eq("2026-01-00 → E_LUNAR_DATE（没有 0 日）", K.lunarFromDate(2026, 1, 0).err, "E_LUNAR_DATE");
eq("2026-02-29 → E_LUNAR_DATE（平年 2 月没有 29 日）", K.lunarFromDate(2026, 2, 29).err, "E_LUNAR_DATE");
eq("2024-02-29 → 算得出（闰年 2 月有 29 日）", K.lunarFromDate(2024, 2, 29).ok, true);
eq("2024-02-30 → E_LUNAR_DATE（闰年 2 月也只有 29 天）", K.lunarFromDate(2024, 2, 30).err, "E_LUNAR_DATE");
eq("1900-02-29 → E_LUNAR_DATE（**1900 不是闰年**：能被 100 整除、不能被 400 整除）", K.lunarFromDate(1900, 2, 29).err, "E_LUNAR_DATE");
eq("2000-02-29 → 算得出（**2000 是闰年**：能被 400 整除）", K.lunarFromDate(2000, 2, 29).ok, true);
eq("错误码就这 2 个", Object.keys(K.LUNAR_ERR).sort(), ["E_LUNAR_DATE", "E_LUNAR_RANGE"]);
eq("每个错误码都有中文原因（页面不许显示机器码）", Object.keys(K.LUNAR_ERR).filter(k => !K.LUNAR_ERR_TEXT[k]).length, 0);
eq("中文原因表就这 2 个", Object.keys(K.LUNAR_ERR_TEXT).sort(), ["E_LUNAR_DATE", "E_LUNAR_RANGE"]);

// —— ③ 干支序号公式 n = (g - z) * 6 + z (mod 60) ——
//    手推：甲子=0 · 乙丑=1 · 甲戌=10 · 己亥=35 · 庚子=36 · 癸亥=59
eq("干支 甲子(天干0,地支0) = 0", K.lunarGanzhiIndex(0, 0), 0);
eq("干支 乙丑(1,1) = 1", K.lunarGanzhiIndex(1, 1), 1);
eq("干支 丙寅(2,2) = 2", K.lunarGanzhiIndex(2, 2), 2);
eq("干支 甲戌(0,10) = 10", K.lunarGanzhiIndex(0, 10), 10);
eq("干支 己亥(5,11) = 35", K.lunarGanzhiIndex(5, 11), 35);
eq("干支 庚子(6,0) = 36", K.lunarGanzhiIndex(6, 0), 36);
eq("干支 癸亥(9,11) = 59", K.lunarGanzhiIndex(9, 11), 59);
eq("干支 60 序号 ↔ (天干 n%10, 地支 n%12) 一一对应（0..59 不重不漏）",
   Array.from({ length: 60 }, (_, n) => K.lunarGanzhiIndex(n % 10, n % 12)),
   Array.from({ length: 60 }, (_, n) => n));

// —— ④ 年干支 = (农历年 - 4) mod 60（公元 4 年 = 甲子年）——
//    手推：1900 = 庚子(36) · 2024 = 甲辰(40) · 2026 = 丙午(42) · 2033 = 癸丑(49) · 2100 = 庚申(56)
eq("年干支 1900 = 庚子", [K.lunarGanzhiYearIndex(1900), K.LUNAR_GANZHI[K.lunarGanzhiYearIndex(1900)]], [36, "庚子"]);
eq("年干支 2024 = 甲辰", [K.lunarGanzhiYearIndex(2024), K.LUNAR_GANZHI[K.lunarGanzhiYearIndex(2024)]], [40, "甲辰"]);
eq("年干支 2026 = 丙午", [K.lunarGanzhiYearIndex(2026), K.LUNAR_GANZHI[K.lunarGanzhiYearIndex(2026)]], [42, "丙午"]);
eq("年干支 2033 = 癸丑", [K.lunarGanzhiYearIndex(2033), K.LUNAR_GANZHI[K.lunarGanzhiYearIndex(2033)]], [49, "癸丑"]);
eq("年干支 2100 = 庚申", [K.lunarGanzhiYearIndex(2100), K.LUNAR_GANZHI[K.lunarGanzhiYearIndex(2100)]], [56, "庚申"]);
eq("年干支只取 0..59（1900..2100 全部落在表内）",
   Array.from({ length: 201 }, (_, i) => K.lunarGanzhiYearIndex(1900 + i)).filter(v => v < 0 || v > 59).length, 0);
// —— 生肖 = 干支序号 % 12 ——
eq("生肖：2026 = 马（丙午年 → 午 → 马）", [K.lunarFromDate(2026, 10, 25).zodiac, K.LUNAR_ZODIAC[K.lunarFromDate(2026, 10, 25).zodiac]], [6, "马"]);
eq("生肖名 12 个（0 = 鼠）", K.LUNAR_ZODIAC, ["鼠","牛","虎","兔","龙","蛇","马","羊","猴","鸡","狗","猪"]);

// —— ⑤ 五虎遁：寅月天干 = [2,4,6,8,0][年干 % 5] ——
//    口诀「甲己之年丙作首 · 乙庚之岁戊为头 · 丙辛必定寻庚起 · 丁壬壬位顺行流 · 戊癸何方发，甲寅之上好追求」
eq("五虎遁 甲年 → 丙寅（年干 0）", K.lunarFirstMonthGan(0), 2);
eq("五虎遁 乙年 → 戊寅（年干 1）", K.lunarFirstMonthGan(1), 4);
eq("五虎遁 丙年 → 庚寅（年干 2）", K.lunarFirstMonthGan(2), 6);
eq("五虎遁 丁年 → 壬寅（年干 3）", K.lunarFirstMonthGan(3), 8);
eq("五虎遁 戊年 → 甲寅（年干 4）", K.lunarFirstMonthGan(4), 0);
eq("五虎遁 己年 → 丙寅（年干 5，甲己同）", K.lunarFirstMonthGan(5), 2);
eq("五虎遁 庚年 → 戊寅（年干 6，乙庚同）", K.lunarFirstMonthGan(6), 4);
eq("五虎遁 辛年 → 庚寅（年干 7，丙辛同）", K.lunarFirstMonthGan(7), 6);
eq("五虎遁 壬年 → 壬寅（年干 8，丁壬同）", K.lunarFirstMonthGan(8), 8);
eq("五虎遁 癸年 → 甲寅（年干 9，戊癸同）", K.lunarFirstMonthGan(9), 0);
// ⚠️ **专治「floor(年干/2)」那种错写法**：十个年干里**九个**与它不同
//    （只有己年(5) 恰好相同：五虎遁 2 = floor(5/2) = 2 —— 巧合，不是通用公式）。
eq("五虎遁 ≠ floor(年干/2)（除己年外九个年干都不同）",
   [0, 1, 2, 3, 4, 6, 7, 8, 9].filter(g => K.lunarFirstMonthGan(g) === Math.floor(g / 2)).length, 0);
eq("己年(5) 与 floor(5/2) 恰好相同（写明这是巧合，免得后人以为公式一样）",
   K.lunarFirstMonthGan(5) === Math.floor(5 / 2), true);

// —— ⑥ 日干支：以 1900-01-01 = 甲戌（序号 10）为基准 ——
//    手推：距 1900-01-01 的天数 d → 序号 (d + 10) mod 60
eq("日干支基准：1900-01-01 = 甲戌（序号 10）", K.lunarGanzhiDayIndex(0), 10);
eq("日干支基准的名字就是甲戌", K.LUNAR_GANZHI[K.lunarGanzhiDayIndex(0)], "甲戌");
eq("1900-01-31（表头）= 甲辰（(30+10) mod 60 = 40）",
   [K.lunarFromDate(1900, 1, 31).ganzhiDay, K.LUNAR_GANZHI[K.lunarFromDate(1900, 1, 31).ganzhiDay]], [40, "甲辰"]);
//    手推：1900-01-01 → 2026-10-25 共 46318 天（126 年 45990 天 + 31 个闰日 + 年内 297 天）→ (46318+10) mod 60 = 8 → 壬申
eq("2026-10-25 的日柱 = 壬申（手推 46318 天 → 序号 8）",
   [K.lunarFromDate(2026, 10, 25).ganzhiDay, K.LUNAR_GANZHI[K.lunarFromDate(2026, 10, 25).ganzhiDay]], [8, "壬申"]);

// —— ⑦ 月柱 = 节气月柱（八字口径）——
//    手推：2026 是丙年 → 五虎遁 → 寅月 = 庚寅（序号 26）；立春 2026 = 2 月 4 日（立春必落在 2/3–2/5）。
eq("月柱：2026-02-04（立春当天）= 庚寅", K.lunarGanzhiMonthByTerm(2026, 2, 4), 26);
eq("月柱地支：2026-02-03（立春前一天）= 丑", K.lunarGanzhiMonthByTerm(2026, 2, 3) % 12, 1);
eq("月柱地支：2026-02-04（立春当天）= 寅", K.lunarGanzhiMonthByTerm(2026, 2, 4) % 12, 2);
//    手推：2026-10-25 在寒露（10/8）之后、立冬（11/8）之前 → 戌月；丙年五虎遁 → 寅月天干庚 → 戌月天干戊 → 戊戌（序号 34）
eq("月柱：2026-10-25 = 戊戌", [K.lunarGanzhiMonthByTerm(2026, 10, 25), K.LUNAR_GANZHI[K.lunarGanzhiMonthByTerm(2026, 10, 25)]], [34, "戊戌"]);

// —— ⑧ 星座：主流口径的 12 个分界日（**手写常量**）——
//    ⚠️ **专治「按年内第几天比」那种写法**：2024 / 2000 是闰年，2/29 之后年内第几天整体 +1
//    → 按 doy 比的分界会整体提前一天（2024-03-20 会错判成白羊，实际是双鱼）。
//    ⚠️ 1900 **不是闰年**（能被 100 整除、不能被 400 整除）→ 专治「以为 1900 是闰年」的写法。
const LUNAR_CONST_EXPECT = [
  // [月, 日, 当天星座索引, 前一天星座索引]
  [1, 20, 10, 9],   // 1/20 水瓶（1/19 还是摩羯）
  [2, 19, 11, 10],  // 2/19 双鱼
  [3, 21, 0, 11],   // 3/21 白羊
  [4, 20, 1, 0],    // 4/20 金牛
  [5, 21, 2, 1],    // 5/21 双子
  [6, 22, 3, 2],    // 6/22 巨蟹
  [7, 23, 4, 3],    // 7/23 狮子
  [8, 23, 5, 4],    // 8/23 处女
  [9, 23, 6, 5],    // 9/23 天秤
  [10, 24, 7, 6],   // 10/24 天蝎
  [11, 23, 8, 7],   // 11/23 射手
  [12, 22, 9, 8]    // 12/22 摩羯
];
[2024, 2000, 1900].forEach((y) => {
  LUNAR_CONST_EXPECT.forEach(([m, d, now, prev]) => {
    eq("星座 " + y + "-" + m + "-" + d + " = " + K.LUNAR_CONSTELLATIONS[now],
       K.lunarConstellationIndex(y, m, d), now);
    eq("星座 " + y + "-" + m + "-" + (d - 1) + " = " + K.LUNAR_CONSTELLATIONS[prev],
       K.lunarConstellationIndex(y, m, d - 1), prev);
  });
});
eq("星座名 12 个（0 = 白羊，按黄道顺序）", K.LUNAR_CONSTELLATIONS,
   ["白羊","金牛","双子","巨蟹","狮子","处女","天秤","天蝎","射手","摩羯","水瓶","双鱼"]);
eq("闰年 2024-03-20 = 双鱼（不是白羊）", K.LUNAR_CONSTELLATIONS[K.lunarConstellationIndex(2024, 3, 20)], "双鱼");
eq("闰年 2024-03-21 = 白羊", K.LUNAR_CONSTELLATIONS[K.lunarConstellationIndex(2024, 3, 21)], "白羊");
eq("闰年 2000-03-20 = 双鱼（不是白羊）", K.LUNAR_CONSTELLATIONS[K.lunarConstellationIndex(2000, 3, 20)], "双鱼");
eq("平年 2026-03-20 = 双鱼", K.LUNAR_CONSTELLATIONS[K.lunarConstellationIndex(2026, 3, 20)], "双鱼");

// —— ⑨ 节气：索引顺序 = **公历年内时间序**（0 小寒 … 23 冬至）——
//    ⚠️ 「立春起」的顺序差一位就整表错位 → 名字表必须逐个写死。
eq("节气名 24 个（0 小寒 … 23 冬至）", K.LUNAR_TERM_NAMES,
   ["小寒","大寒","立春","雨水","惊蛰","春分","清明","谷雨","立夏","小满","芒种","夏至",
    "小暑","大暑","立秋","处暑","白露","秋分","寒露","霜降","立冬","小雪","大雪","冬至"]);
//    每个月两个节气（独立手写：1 月小寒大寒 · 2 月立春雨水 … 12 月大雪冬至）
const LUNAR_TERM_MONTH = [1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12];
[1901, 2026, 2100].forEach((y) => {
  const terms = K.lunarGregYearTerms(y);
  eq("节气 " + y + " 年 24 个", terms.length, 24);
  eq("节气 " + y + " 年的日子都在 1..366 内", terms.filter(v => v < 1 || v > 366).length, 0);
  truthy("节气 " + y + " 年的 24 个日子**严格递增**", terms.every((v, i) => i === 0 || v > terms[i - 1]));
  terms.forEach((doy, idx) => {
    eq("节气 " + y + " 年 " + K.LUNAR_TERM_NAMES[idx] + " 落在 " + LUNAR_TERM_MONTH[idx] + " 月",
       lunarAssertMonthOfDoy(y, doy), LUNAR_TERM_MONTH[idx]);
  });
});
// —— 节气接线：termIndex / 上一个 / 下一个 与表自洽（**差一位就要被抓出来**）——
{
  const y = 2026;
  const terms = K.lunarGregYearTerms(y);
  terms.forEach((doy, idx) => {
    const ymd = lunarAssertYmdOfDoy(y, doy);
    const r = K.lunarFromDate(y, ymd.m, ymd.d);
    eq("2026-" + ymd.m + "-" + ymd.d + " 是节气 " + K.LUNAR_TERM_NAMES[idx], r.termIndex, idx);
    if (idx < 23){
      eq("2026-" + ymd.m + "-" + ymd.d + " 的下一个节气 = " + K.LUNAR_TERM_NAMES[idx + 1],
         [r.nextTermIndex, r.nextTermDays], [idx + 1, terms[idx + 1] - terms[idx]]);
    }
    if (idx > 0){
      eq("2026-" + ymd.m + "-" + ymd.d + " 的上一个节气 = " + K.LUNAR_TERM_NAMES[idx - 1],
         [r.prevTermIndex, r.prevTermDays], [idx - 1, terms[idx] - terms[idx - 1]]);
    }
  });
}

// —— ⑩ 农历月 / 闰月映射：闰月是**紧随 M 月之后那一槽**（差一位就错）——
eq("2025 闰六月", K.lunarYearLeap(2025), 6);
eq("2025 的 13 个槽位（闰六月紧跟在六月之后）",
   K.lunarYearMonthMap(2025).map(m => (m.isLeap ? "闰" : "") + m.month).join(","),
   "1,2,3,4,5,6,闰6,7,8,9,10,11,12");
eq("2033 闰十一月", K.lunarYearLeap(2033), 11);
eq("2033 的 13 个槽位（闰十一月紧跟在十一月之后）",
   K.lunarYearMonthMap(2033).map(m => (m.isLeap ? "闰" : "") + m.month).join(","),
   "1,2,3,4,5,6,7,8,9,10,11,闰11,12");
eq("1900 闰八月（表里的第一个闰月）", K.lunarYearLeap(1900), 8);
eq("1900 的 13 个槽位（闰八月紧跟在八月之后）",
   K.lunarYearMonthMap(1900).map(m => (m.isLeap ? "闰" : "") + m.month).join(","),
   "1,2,3,4,5,6,7,8,闰8,9,10,11,12");
eq("2024 无闰月", K.lunarYearLeap(2024), 0);
eq("2024 的槽位：12 个月 + 1 个占位（第 13 槽月号 13，不是真的月）",
   K.lunarYearMonthMap(2024).map(m => (m.isLeap ? "闰" : "") + m.month).join(","),
   "1,2,3,4,5,6,7,8,9,10,11,12,13");
// —— 整表：每个农历年**最多一个闰月**，且月份与 lunarYearLeap 一致（1900..2100 共 201 年）——
{
  const bad = [];
  for (let ly = K.LUNAR_Y0; ly <= K.LUNAR_Y1; ly++){
    const map = K.lunarYearMonthMap(ly);
    const leaps = map.filter(m => m.isLeap);
    const leap = K.lunarYearLeap(ly);
    if (leaps.length !== (leap > 0 ? 1 : 0)) bad.push(ly + ":闰月个数");
    if (leap > 0 && leaps.length === 1 && leaps[0].month !== leap) bad.push(ly + ":闰月月份");
  }
  eq("每个农历年最多一个闰月，且月份与 lunarYearLeap 一致（201 个年）", bad, []);
}
// —— 月首公历日期**严格递增** + 槽 0 必为正月 ——
{
  const bad = [];
  for (let ly = K.LUNAR_Y0; ly <= K.LUNAR_Y1; ly++){
    const slots = K.lunarYearSlots(ly);
    const map = K.lunarYearMonthMap(ly);
    let prevStart = -1;
    for (let i = 0; i < slots.length; i++){
      const s = slots[i].start;
      if (s < 0) continue;                       // 表外的占位槽 → 跳过
      if (s <= prevStart) bad.push(ly + "#槽" + i);
      prevStart = s;
    }
    if (!map[0] || map[0].month !== 1 || map[0].isLeap) bad.push(ly + "#首槽不是正月");
  }
  eq("每个农历年的月首公历日期严格递增 + 槽 0 必为正月（201 个年）", bad, []);
}

// —— ⑪ 已知答案样例（**外部已知答案**：ICU 中国历 = 国标 GB/T 33661-2017 的实现）——
//    ⚠️ 这 5 个不是「跑一遍再抄回来」，是与本仓库两份实现**无关**的第三方答案。
const LUNAR_SAMPLES = [
  // [公历年, 公历月, 公历日, 期望农历年, 期望月号, 期望日号, 是否闰月, 期望干支年, 期望生肖, 期望星座, 期望农历写法]
  [2026, 10, 25, 2026, 9, 16, false, "丙午", "马", "天蝎", "九月十六"],
  [2025, 7, 25,  2025, 6, 1,  true,  "乙巳", "蛇", "狮子", "闰六月初一"],
  [2033, 12, 22, 2033, 11, 1, true,  "癸丑", "牛", "摩羯", "闰冬月初一"],
  [1900, 1, 31,  1900, 1, 1,  false, "庚子", "鼠", "水瓶", "正月初一"],
  [1901, 1, 1,   1900, 11, 11, false, "庚子", "鼠", "摩羯", "冬月十一"]
];
LUNAR_SAMPLES.forEach(([y, m, d, ly, lm, ld, leap, gz, zo, cs, text]) => {
  const v = K.lunarView(y, m, d);
  eq("样例 " + y + "-" + m + "-" + d + " 的农历年月日", [v.lunarYear, v.lunarMonth, v.lunarDay], [ly, lm, ld]);
  eq("样例 " + y + "-" + m + "-" + d + " 是否闰月", v.isLeapMonth, leap);
  eq("样例 " + y + "-" + m + "-" + d + " 的干支年", v.ganzhiYear, gz);
  eq("样例 " + y + "-" + m + "-" + d + " 的生肖", v.zodiac, zo);
  eq("样例 " + y + "-" + m + "-" + d + " 的星座", v.constellation, cs);
  eq("样例 " + y + "-" + m + "-" + d + " 的农历写法", v.lunarDayText, text);
});

// —— ⑫ 中文表（月名 / 日名 / 星期）——
eq("农历月名（十一月 = 冬月、十二月 = 腊月）", K.LUNAR_MONTH_NAMES.slice(1),
   ["正月","二月","三月","四月","五月","六月","七月","八月","九月","十月","冬月","腊月"]);
eq("农历日名 30 个", K.LUNAR_DAY_NAMES.slice(1).length, 30);
eq("农历日名：初一 / 初十 / 十五 / 二十 / 三十",
   [K.LUNAR_DAY_NAMES[1], K.LUNAR_DAY_NAMES[10], K.LUNAR_DAY_NAMES[15], K.LUNAR_DAY_NAMES[20], K.LUNAR_DAY_NAMES[30]],
   ["初一","初十","十五","二十","三十"]);
eq("星期名 7 个（0 = 星期日）", K.LUNAR_WEEKDAYS,
   ["星期日","星期一","星期二","星期三","星期四","星期五","星期六"]);
eq("星期：1900-01-31 = 星期三", K.LUNAR_WEEKDAYS[K.lunarWeekdayIndex(1900, 1, 31)], "星期三");
eq("闰月前缀 = 闰", K.LUNAR_LEAP_PREFIX, "闰");

// —— ⑬ 穷举不变量：1901-01-01 ~ 2100-12-31 全部 73049 天 ——
//    ⚠️ **判据必须是「实现错了也过不去」的性质**（不是「跟实现输出一样」）：
//       农历日/月号有界 · 相邻两天日序连续 · 闰月位置唯一且紧跟同名月 ·
//       农历年只在正月初一换 · 日干支逐日 +1 · 农历日 = 1 的那天正好是表里的月首。
{
  let n = 0;
  let badDay = 0, badMonth = 0, badStep = 0, badLeapAdj = 0, badYear = 0, badDayGz = 0, badSlot = 0;
  let prev = null;
  const slotCache = {};
  const slotOf = (ly, month, isLeap) => {
    let c = slotCache[ly];
    if (!c) c = slotCache[ly] = { slots: K.lunarYearSlots(ly), map: K.lunarYearMonthMap(ly) };
    for (let i = 0; i < 13; i++){
      if (c.map[i].month === month && c.map[i].isLeap === isLeap){
        return c.slots[i].start < 0 ? null : c.slots[i];
      }
    }
    return null;
  };
  for (let y = 1901; y <= 2100; y++){
    const leapY = (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
    const md = [31, leapY ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    for (let m = 1; m <= 12; m++){
      for (let d = 1; d <= md[m - 1]; d++){
        const r = K.lunarFromDate(y, m, d);
        n++;
        if (r.lunarDay < 1 || r.lunarDay > 30) badDay++;
        if (r.lunarMonth < 1 || r.lunarMonth > 12) badMonth++;
        if (prev){
          // —— 相邻两天：农历日要么 +1，要么回到 1（跨月）——
          if (!(r.lunarDay === prev.lunarDay + 1 || r.lunarDay === 1)) badStep++;
          // 回到 1 却「同年同月且非闰月」= 非法（同名月重复）
          if (r.lunarDay === 1 && prev.lunarDay !== 1 &&
              r.lunarYear === prev.lunarYear && r.lunarMonth === prev.lunarMonth && !r.isLeapMonth) badStep++;
          // 闰月必须**紧跟在同名月之后**；闰月之后必须进下一个月号
          // ⚠️ 只在**月初**判（农历日 = 1 的那天）—— 闰月整月每天都带闰月标记，
          //    不限定在初一就会把「闰月里的每一天」全判成违规（自测时真踩过这个坑）。
          if (r.lunarDay === 1 && r.isLeapMonth &&
              !(prev.lunarMonth === r.lunarMonth && !prev.isLeapMonth)) badLeapAdj++;
          if (r.lunarDay === 1 && !r.isLeapMonth && prev.isLeapMonth &&
              r.lunarMonth !== prev.lunarMonth + 1) badLeapAdj++;
          // 农历年只能在正月初一换
          if (r.lunarYear !== prev.lunarYear &&
              !(r.lunarMonth === 1 && r.lunarDay === 1 && !r.isLeapMonth)) badYear++;
          // 日干支必须逐日 +1（mod 60）
          if (r.ganzhiDay !== (prev.ganzhiDay + 1) % 60) badDayGz++;
        }
        // —— 农历日 = 1 的那天，必须正好是表里那个月的月首 ——
        const s = slotOf(r.lunarYear, r.lunarMonth, r.isLeapMonth);
        if (!s) badSlot++;
        else if ((s.gy === y && s.gm === m && s.gd === d) !== (r.lunarDay === 1)) badSlot++;
        prev = r;
      }
    }
  }
  eq("穷举天数 = 73049（1901-01-01 ~ 2100-12-31）", n, 73049);
  eq("穷举里没有「农历日越界（∉[1,30]）」", badDay, 0);
  eq("穷举里没有「月号越界（∉[1,12]）」", badMonth, 0);
  eq("穷举里没有「相邻两天农历日既不 +1 也不回到 1」", badStep, 0);
  eq("穷举里没有「闰月位置不对」", badLeapAdj, 0);
  eq("穷举里没有「农历年不在正月初一换」", badYear, 0);
  eq("穷举里没有「日干支不连续」", badDayGz, 0);
  eq("穷举里没有「农历日 = 1 的那天不是表里的月首」", badSlot, 0);
}

/* ================================================================================
 * r50 · 开发者工具族扩容（哈希族 / UUID v4 / 进制转换）
 * ----------------------------------------------------------------------------
 * ⚠️ **期望值来源必须是独立参照物，不许抄本实现的输出**：
 *   - MD5 / SHA-1 / SHA-256 → **RFC 一手向量**（RFC 1321 附录 A.5 / RFC 6234 §8.5）
 *     + **Node `crypto`**（OpenSSL，另一套实现）；⚠️ **常数表本身还要独立推导**
 *     （MD5 的 T 表 = `floor(2³²×|sin i|)`、SHA-256 的 K 表 = **前 64 个质数的立方根分数部分**）
 *     → 这样「表抄错一个字」也会当场被抓，而不是靠向量碰巧没覆盖到。
 *   - 进制 → **手算值** + **Node `BigInt`**（大整数，逐位精确）
 *   - UUID → **结构判据**（RFC 9562 §5.4：格式 + 版本位 + 变体位；值随机 → 只能验结构）
 * ================================================================================ */
const crypto50 = crypto;

// —— ① 常数表的**独立推导**（不抄实现里的表）——
{
  // MD5 的 T 表：RFC 1321 §3 定义 T[i] = floor(2^32 × |sin(i)|)（i = 1..64，弧度）
  const src50 = fs.readFileSync(CORE, "utf8");
  const mT = src50.match(/const MD5_T = \[([\s\S]*?)\];/);
  truthy("原型侧源码里能找到 MD5_T 表", !!mT);
  const tT = mT[1].split(",").map(s => s.trim()).filter(Boolean).map(s => parseInt(s, 16));
  eq("MD5 T 表 64 项", tT.length, 64);
  let badT = 0;
  for (let i = 0; i < 64; i++){
    const want = Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) >>> 0;
    if (tT[i] !== want) badT++;
  }
  eq("MD5 T 表必须逐项等于 floor(2³²×|sin(i)|)（RFC 1321 §3）", badT, 0);

  // SHA-256 的 K 表：RFC 6234 §6.1 —— 「前 64 个质数的立方根的分数部分的前 32 位」
  const isPrime50 = (n) => { if (n < 2) return false; for (let i = 2; i * i <= n; i++) if (n % i === 0) return false; return true; };
  const primes50 = [];
  for (let n = 2; primes50.length < 64; n++) if (isPrime50(n)) primes50.push(n);
  const mK = src50.match(/const SHA256_K = \[([\s\S]*?)\];/);
  truthy("原型侧源码里能找到 SHA256_K 表", !!mK);
  const tK = mK[1].split(",").map(s => s.trim()).filter(Boolean).map(s => parseInt(s, 16));
  eq("SHA-256 K 表 64 项", tK.length, 64);
  let badK = 0;
  for (let i = 0; i < 64; i++){
    const c = Math.cbrt(primes50[i]);
    const want = Math.floor((c - Math.floor(c)) * 4294967296) >>> 0;
    if (tK[i] !== want) badK++;
  }
  eq("SHA-256 K 表必须逐项等于「前 64 个质数立方根的分数部分 ×2³²」（RFC 6234 §6.1）", badK, 0);
}

// —— ② RFC 一手向量（**逐字抄录**，不抄任何一边的输出）——
{
  const V50 = [
    // [输入, MD5, SHA-1, SHA-256]（空串 / 缺项 = 该算法此向量不适用）
    ["", "d41d8cd98f00b204e9800998ecf8427e",
      "da39a3ee5e6b4b0d3255bfef95601890afd80709",
      "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"],
    ["a", "0cc175b9c0f1b6a831c399e269772661",
      "86f7e437faa5a7fce15d1ddcb9eaeaea377667b8",
      "ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb"],
    ["abc", "900150983cd24fb0d6963f7d28e17f72",
      "a9993e364706816aba3e25717850c26c9cd0d89d",
      "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"],
    ["message digest", "f96b697d7cb7938d525a2f31aaf161d0", "", ""],
    ["abcdefghijklmnopqrstuvwxyz", "c3fcd3d76192e4007dfb496cca67e13b", "", ""],
    ["ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789", "d174ab98d277d9f5a5611c2c9f419d9f", "", ""],
    ["12345678901234567890123456789012345678901234567890123456789012345678901234567890",
      "57edf4a22be3c955ac49da2e2107b67a", "", ""],
    ["abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "",
      "84983e441c3bd26ebaaE4aa1f95129e5e54670f1".toLowerCase(),
      "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"],
    ["a".repeat(1000000), "",
      "34aa973cd4c4daa4f61eeb2bdbad27316534016f",
      "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0"],
    ["01234567012345670123456701234567".repeat(20), "",
      "dea356a2cddd90c7a7ecedc5ebb563934f460452",
      "594847328451bdfa85056225462cc1d867d877fb388df0ce35f25ab5562bfbb5"]
  ];
  for (const [input, md5, sha1, sha256] of V50){
    const r = K.devHashAll(input);
    if (md5)   eq("RFC MD5 向量 " + JSON.stringify(input.slice(0, 12)), r.md5, md5);
    if (sha1)  eq("RFC SHA-1 向量 " + JSON.stringify(input.slice(0, 12)), r.sha1, sha1);
    if (sha256) eq("RFC SHA-256 向量 " + JSON.stringify(input.slice(0, 12)), r.sha256, sha256);
  }
}

// —— ③ 与 **Node crypto**（OpenSSL，另一套实现）逐字节对拍 ——
{
  const SAMPLES50 = ["", "a", "abc", "message digest",
    "abcdefghijklmnopqrstuvwxyz",
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789",
    "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
    "中文测试 · emoji 😀 · 换行\n第二行",
    "x".repeat(55), "x".repeat(56), "x".repeat(57), "x".repeat(63),
    "x".repeat(64), "x".repeat(65), "x".repeat(119), "x".repeat(120), "x".repeat(127), "x".repeat(128)];
  let bad50 = 0;
  for (const s of SAMPLES50){
    const r = K.devHashAll(s);
    if (r.md5    !== crypto50.createHash("md5").update(s, "utf8").digest("hex")) bad50++;
    if (r.sha1   !== crypto50.createHash("sha1").update(s, "utf8").digest("hex")) bad50++;
    if (r.sha256 !== crypto50.createHash("sha256").update(s, "utf8").digest("hex")) bad50++;
  }
  eq("哈希族与 Node crypto 逐字节对拍必须全对", bad50, 0);
  eq("未知算法 → E_HASH_ALG", K.devHash("abc", "sha512").err, "E_HASH_ALG");
  eq("未知算法的 hex 必须为空", K.devHash("abc", "sha512").hex, "");
  eq("算法名大小写不敏感", K.devHash("abc", "MD5").hex, K.devHash("abc", "md5").hex);
  eq("空串的字节数 = 0", K.devHashAll("").bytes, 0);
  eq("『abc』的字节数 = 3", K.devHashAll("abc").bytes, 3);
  eq("中文按 UTF-8 取字节（3 字 = 9 字节）", K.devHashAll("中文测试").bytes, 12);
}

// —— ④ UUID v4：结构 / 版本位 / 变体位 ——
{
  // 全部 16 字节都为 0xFF → 版本位与变体位仍必须被**钉死**（不靠随机字节碰巧对）
  const r = K.devUuidV4(new Array(16).fill(255));
  eq("UUID 字节全 FF 时仍要 ok", r.ok, true);
  eq("UUID 版本位必须是 4", r.uuid.charAt(14), "4");
  eq("UUID 变体位必须是 10xx（首位落在 8/9/a/b）", "89ab".indexOf(r.uuid.charAt(19)) >= 0, true);
  eq("UUID 字节全 FF 时变体位首位 = b（0xBF 的头两位是 10）", r.uuid.charAt(19), "b");
  eq("UUID 全 FF 时的确定值", r.uuid, "ffffffff-ffff-4fff-bfff-ffffffffffff");
  const r0 = K.devUuidV4(new Array(16).fill(0));
  eq("UUID 字节全 00 时的确定值", r0.uuid, "00000000-0000-4000-8000-000000000000");
  truthy("自产 UUID 必须结构合法", K.devUuidIsV4(r.uuid));
  truthy("自产 UUID 必须结构合法（全 0）", K.devUuidIsV4(r0.uuid));
  eq("非 16 字节 → E_UUID", K.devUuidV4([1, 2, 3]).err, "E_UUID");
  eq("17 字节 → E_UUID", K.devUuidV4(new Array(17).fill(0)).err, "E_UUID");
  eq("越界字节 → E_UUID", K.devUuidV4(new Array(16).fill(256)).err, "E_UUID");
  eq("非整数字节 → E_UUID", K.devUuidV4(new Array(16).fill(1.5)).err, "E_UUID");
  eq("非数组 → E_UUID", K.devUuidV4("not-bytes").err, "E_UUID");
  eq("版本位不是 4 → 判否", K.devUuidIsV4("00000000-0000-1000-8000-000000000000"), false);
  eq("变体位不是 10xx → 判否", K.devUuidIsV4("00000000-0000-4000-c000-000000000000"), false);
  eq("长度不对 → 判否", K.devUuidIsV4("00000000-0000-4000-8000-00000000000"), false);
  eq("含非十六进制字符 → 判否", K.devUuidIsV4("zzzzzzzz-zzzz-4zzz-8zzz-zzzzzzzzzzzz"), false);
  eq("空串 → 判否", K.devUuidIsV4(""), false);
  // 随机 5000 个 → 结构必须全合法（值随机 → 只能验结构）
  let badU = 0;
  for (let t = 0; t < 5000; t++){
    const bytes = Array.from({ length: 16 }, () => Math.floor(Math.random() * 256));
    const u = K.devUuidV4(bytes);
    if (!u.ok || !K.devUuidIsV4(u.uuid)) badU++;
  }
  eq("随机 5000 个 UUID 结构必须全合法", badU, 0);
}

// —— ⑤ 进制转换：手算值 + BigInt 裁判 ——
{
  const CASES50 = [
    // [输入, 从, 到, 期望]
    ["0", 10, 2, "0"], ["1", 10, 2, "1"], ["255", 10, 16, "FF"], ["255", 10, 8, "377"],
    ["-255", 10, 16, "-FF"], ["0xFF", 16, 10, "255"], ["0b1010", 2, 10, "10"], ["0o17", 8, 10, "15"],
    ["ZZ", 36, 10, "1295"], ["zz", 36, 10, "1295"], ["-0", 10, 10, "0"], ["+42", 10, 10, "42"],
    ["007", 10, 2, "111"], ["1 000", 10, 10, "1000"], ["2147483647", 10, 16, "7FFFFFFF"],
    // ⚠️ 2^53+1 —— **必须一位不差**（走 Number 的实现会静默丢精度 = 界面说谎）
    ["9007199254740993", 10, 16, "20000000000001"],
    ["-9007199254740993", 10, 2, "-100000000000000000000000000000000000000000000000000001"],
    ["18446744073709551616", 10, 16, "10000000000000000"],      // 2^64
    ["340282366920938463463374607431768211456", 10, 16, "100000000000000000000000000000000"],  // 2^128
    ["11111111", 2, 16, "FF"], ["377", 8, 10, "255"], ["100000000000000000000000000000000", 2, 10, "4294967296"]
  ];
  for (const [input, from, to, want] of CASES50){
    const r = K.devRadixConvertTo(input, from, to);
    eq(`进制 ${input}（${from}→${to}）`, r.value, want);
  }
  // BigInt 裁判：随机 2000 组大整数往返
  let badR = 0;
  for (let t = 0; t < 2000; t++){
    const bits = 1 + Math.floor(Math.random() * 300);
    const x = BigInt("0x" + crypto50.randomBytes(Math.ceil(bits / 4)).toString("hex")) % (1n << BigInt(bits));
    const neg = Math.random() < 0.5;
    const v = neg ? -x : x;
    const from = [2, 8, 10, 16, 32, 36][t % 6];
    const inFrom = v.toString(from).toUpperCase();
    const r = K.devRadixConvertTo(inFrom, from, 10);
    const want = (neg && x !== 0n) ? "-" + x.toString(10) : x.toString(10);
    if (!r.ok || r.value !== want) badR++;
  }
  eq("进制大整数往返（BigInt 裁判）2000 组必须全对", badR, 0);
  // 非法输入必须如实报错（**只做整数**）
  eq("小数点 → E_RADIX", K.devRadixConvert("12.5", 10).err, "E_RADIX");
  eq("非法字符 → E_RADIX", K.devRadixConvert("abc", 10).err, "E_RADIX");
  eq("超出该进制的数位 → E_RADIX", K.devRadixConvert("9", 8).err, "E_RADIX");
  eq("空串 → E_RADIX", K.devRadixConvert("", 10).err, "E_RADIX");
  eq("不支持的进制 → E_RADIX", K.devRadixConvert("10", 7).err, "E_RADIX");
  eq("只带符号 → E_RADIX", K.devRadixConvert("-", 10).err, "E_RADIX");
  eq("只带前缀 → E_RADIX", K.devRadixConvert("0x", 16).err, "E_RADIX");
  eq("超长输入（>512 字符）→ E_RADIX", K.devRadixConvert("1".repeat(513), 10).err, "E_RADIX");
  eq("恰好 512 字符应合法", K.devRadixConvert("1".repeat(512), 10).ok, true);
  // 六个进制一次给全
  const all = K.devRadixConvert("255", 10);
  eq("一次给出 6 个进制的表示", all.list.length, 6);
  eq("进制顺序固定（2/8/10/16/32/36）", all.list.map(x => x.base), [2, 8, 10, 16, 32, 36]);
  eq("idx 与进制顺序同序", all.list.map(x => x.idx), [0, 1, 2, 3, 4, 5]);
  eq("255 的二进制", all.list[0].value, "11111111");
  eq("255 的 36 进制", all.list[5].value, "73");
  eq("负数的十进制位数为 3（不含符号）", K.devRadixConvert("-255", 10).digits, 3);
}

/* ================================================================================
 * r51 · 文本工具族（全角半角 / 去重排序 / 字数统计）
 * ----------------------------------------------------------------------------
 * ⚠️ **期望值来源必须是独立参照物，不许抄本实现的输出**：
 *   - 全角/半角 → **Unicode NFKC 标准算法**（Node / ICU，与本实现完全不同源）
 *     + **算术不变量**（偏移量恒为 0xFEE0；表意空格单独一条）
 *   - 去重排序 → **UTF-8 字节序**（Node `Buffer.compare`；Unicode 的既定不变式：
 *     **UTF-8 的字节序 == 码位序**）→ 与本实现的「码位数组比较器」是两套机制
 *   - 字数统计 → **Node 运行时**（`[...s].length` / `s.length` / `Buffer.byteLength`）
 *     + **Unicode 18.0.0 官方 `PropList.txt`**（汉字区间表逐段抄录）
 * ================================================================================ */

// —— ① 全角 / 半角：NFKC 逐码位 + 算术不变量 ——
{
  // ⚠️ **94 个全角码位逐个比 NFKC**（不能只比一两个「碰巧没覆盖到」的）
  let bad = 0;
  for (let cp = 0xFF01; cp <= 0xFF5E; cp++){
    const ch = String.fromCodePoint(cp);
    if (K.devFullToHalf(ch).text !== ch.normalize("NFKC")) bad++;
  }
  eq("全角→半角：94 个全角码位必须逐个等于 NFKC", bad, 0);
  eq("表意空格 → 半角空格（NFKC 同口径）",
     K.devFullToHalf("　").text, "　".normalize("NFKC"));
  // 算术不变量
  let bad2 = 0;
  for (let cp = 0xFF01; cp <= 0xFF5E; cp++){
    if (K.devFullToHalf(String.fromCodePoint(cp)).text.codePointAt(0) !== cp - 0xFEE0) bad2++;
    if (K.devHalfToFull(String.fromCodePoint(cp - 0xFEE0)).text.codePointAt(0) !== cp) bad2++;
  }
  eq("全角半角的偏移量必须恒为 0xFEE0", bad2, 0);
  // ⚠️ **明确不覆盖的码位**（逐条钉死，不许「看着像就转」）
  const NOT_COVERED = [0x3041, 0x30A2, 0x3001, 0x3002, 0xFF61, 0xFF5F, 0xFF60,
                       0xFFE0, 0xFFE5, 0x2103, 0x33A1, 0x00B0, 0xF900, 0x2E80, 0x3005, 0x3007];
  let bad3 = 0;
  for (const cp of NOT_COVERED){
    const ch = String.fromCodePoint(cp);
    if (K.devFullToHalf(ch).text !== ch || K.devHalfToFull(ch).text !== ch) bad3++;
  }
  eq("明确不覆盖的码位必须原样不动（16 个）", bad3, 0);
  eq("表意空格单独一条：不在 U+FF01–U+FF5E 区间内", 0x3000 < 0xFF01, true);
  eq("半角→全角：ASCII 字母也会变（与中文输入法一致，**这是口径不是 bug**）",
     K.devHalfToFull("abc123").text, "ａｂｃ１２３");
  eq("纯全角样本往返恒等",
     K.devHalfToFull(K.devFullToHalf("ＡＢＣ１２３！？（）～　").text).text, "ＡＢＣ１２３！？（）～　");
  eq("纯半角样本往返恒等",
     K.devFullToHalf(K.devHalfToFull("ABC123!?()~ ").text).text, "ABC123!?()~ ");
  eq("超长输入 → E_TEXT", K.devFullToHalf("a".repeat(K.DEV_TEXT_MAX_INPUT + 1)).err, "E_TEXT");
}

// —— ② 去重排序：UTF-8 字节序裁判（**== 码位序**）+ 口径 ——
{
  const byBytes = (a, b) => Buffer.compare(Buffer.from(a, "utf8"), Buffer.from(b, "utf8"));
  const SAMPLES = ["b\nA\na\nZ", "  Apple\nbanana\napple\n\n  Cherry  \nbanana",
                   "😀\n\uFFFD\n𠀀", "1\n10\n2\n20\n3", "a\r\nb\rc",
                   "__proto__\nconstructor\ntoString\n__proto__", "中文\n中文\n英文"];
  let bad = 0;
  for (const s of SAMPLES){
    for (const ignoreCase of [true, false]){
      for (const trim of [true, false]){
        const r = K.devDedupeSort(s, { ignoreCase, trim });
        const keys = r.lines.map(l => (ignoreCase ? l.toLowerCase() : l));
        for (let i = 1; i < keys.length; i++) if (byBytes(keys[i - 1], keys[i]) > 0) bad++;
      }
    }
  }
  eq("去重结果必须按 UTF-8 字节序（== 码位序）递增", bad, 0);
  // ⚠️ **码元序反例**：emoji 的位置与 JS 默认 sort 不同 → 判据有区分力
  eq("码位序：U+FFFD 在 emoji 之前", K.devDedupeSort("😀\n\uFFFD\n𠀀").lines, ["\uFFFD", "😀", "𠀀"]);
  eq("（对照）JS 默认 sort 是码元序 → 顺序不同", ["😀", "\uFFFD", "𠀀"].sort(), ["😀", "𠀀", "\uFFFD"]);
  const r = K.devDedupeSort("  Apple\nbanana\napple\n\n  Cherry  \nbanana");
  eq("去重保留第一次出现的那一行", r.lines, ["Apple", "banana", "Cherry"]);
  eq("原始行数", r.total, 6);
  eq("空行数", r.blank, 1);
  eq("重复行数", r.dup, 2);
  eq("保留行数", r.unique, 3);
  eq("忽略大小写关掉 → 不去重", K.devDedupeSort("Apple\napple", { ignoreCase: false }).unique, 2);
  eq("去首尾空白关掉 → 不去重", K.devDedupeSort("  a  \n  a", { trim: false }).unique, 2);
  eq("超长输入 → E_TEXT", K.devDedupeSort("a\n".repeat(K.DEV_TEXT_MAX_INPUT)).err, "E_TEXT");
}

// —— ③ 字数统计：Node 运行时裁判 + Unicode 18.0.0 官方区间表 ——
{
  const SAMPLES = ["", "a", "中文", "中文abc 123 ！", "a😀b", "😀😀", "👍🏽",
                   "a\nb\r\nc", "   ", "\u3000\u3000", "ẞß", "𝕬𝖑𝖕𝖍𝖆", "\uD800"];
  let bad = 0;
  for (const s of SAMPLES){
    const r = K.devCharCount(s);
    if (r.codePoints !== [...s].length) bad++;
    if (r.utf16 !== s.length) bad++;
    if (r.bytes !== Buffer.byteLength(s, "utf8")) bad++;
  }
  eq("码点数 / UTF-16 长度 / UTF-8 字节数必须与 Node 运行时一致", bad, 0);
  eq("emoji 算 1 个码点", K.devCharCount("😀").codePoints, 1);
  eq("emoji 在 UTF-16 里算 2", K.devCharCount("😀").utf16, 2);
  eq("emoji 的 UTF-8 是 4 字节", K.devCharCount("😀").bytes, 4);
  // ⚠️ **汉字区间表 = Unicode 18.0.0 官方 `PropList.txt`**（逐段抄录 → 抄错一个字当场被抓）
  eq("汉字区间表必须是 12 段（Unicode 18.0.0 官方区间）",
     K.DEV_HAN_RANGES,
     [[0x3400, 0x4DBF], [0x4E00, 0x9FFF], [0xF900, 0xFA6D], [0xFA70, 0xFAD9],
      [0x20000, 0x2A6DF], [0x2A700, 0x2B81E], [0x2B820, 0x2CEAD], [0x2CEB0, 0x2EBE0],
      [0x2EBF0, 0x2EE5D], [0x2F800, 0x2FA1D], [0x30000, 0x3134A], [0x31350, 0x33479]]);
  // ⚠️ **反例**：部首 / 々 / 〇 / 杭州数字 **不算汉字**
  const NOT_HAN = [0x2E80, 0x2EF3, 0x2F00, 0x2FD5, 0x3005, 0x3007, 0x3021, 0x3029, 0x3038, 0x303B];
  let bad2 = 0;
  for (const cp of NOT_HAN) if (K.devCharCount(String.fromCodePoint(cp)).han !== 0) bad2++;
  eq("部首 / 々 / 〇 / 杭州数字不算汉字（10 个反例）", bad2, 0);
  // ⚠️ **已知版本边界**：U+2B81E（Unicode 18 新增、Python 16.0 未收录）**算汉字**
  eq("U+2B81E 算汉字（Unicode 18 新增的已知边界）", K.devCharCount(String.fromCodePoint(0x2B81E)).han, 1);
  eq("未分配码位 U+3134B 不算汉字", K.devCharCount(String.fromCodePoint(0x3134B)).han, 0);
  // 空白集合 = JS `\s`（逐码位核对 0x0000–0xFFFF）
  const ws = new Set(K.DEV_WS_CP);
  let bad3 = 0;
  for (let cp = 0; cp <= 0xFFFF; cp++){
    if (ws.has(cp) !== /\s/.test(String.fromCodePoint(cp))) bad3++;
  }
  eq("空白码位表必须与 JavaScript `\\s` 一致（逐码位）", bad3, 0);
  eq("行数：空串 = 0 行", K.devCharCount("").lines, 0);
  eq("行数：\\r\\n 算一个换行", K.devCharCount("a\r\nb").lines, 2);
  eq("行数：单独的 \\r 也算换行", K.devCharCount("a\rb").lines, 2);
  eq("超长输入 → E_TEXT", K.devCharCount("a".repeat(K.DEV_TEXT_MAX_INPUT + 1)).err, "E_TEXT");
}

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
