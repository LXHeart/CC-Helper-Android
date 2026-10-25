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
eq("目录项 12 条（v1.0 的 10 + 二期第一批 2）", K.KIT_ITEMS.length, 12);
eq("二维码是占位", K.findItem("qr").status, "planned");
eq("搜索『压缩』命中 1", K.searchItems("压缩").length, 1);
eq("搜索『压缩』= compress", K.searchItems("压缩")[0].id, "compress");
eq("搜索『水印』命中 1", K.searchItems("水印")[0].id, "watermark");
eq("搜索『房贷』命中 1", K.searchItems("房贷")[0].id, "mortgage");
eq("搜索『定投』命中 1", K.searchItems("定投")[0].id, "invest");
eq("搜索无命中", K.searchItems("zzzz").length, 0);
eq("分类 calc 共 6 项", K.searchItems("", "calc").length, 6);
eq("推荐区 6 项", K.recommendedItems("all", 6).length, 6);
eq("推荐区不占 planned", K.recommendedItems("all", 6).filter(i => i.status !== "live").length, 0);
eq("每项都有关键词", K.KIT_ITEMS.filter(i => !(i.kw && i.kw.length)).length, 0);
eq("id 唯一", new Set(K.KIT_ITEMS.map(i => i.id)).size, 12);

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
