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

test("目录项 29 个（v1.0 的 10 个 + 二期增量 19 个），二维码 r46 起**已转上线**（不再占位）", () => {
  assert.equal(kit.KIT_ITEMS.length, 29);
  // ⚠️ **r46：二维码由占位转上线**（r39 留的占位 → DoD 112 的独立页）
  assert.equal(kit.findItem("qr").status, "live");
  assert.equal(kit.findItem("qr").route, "qrcode");
  assert.equal(kit.findItem("qr").mode, "qr");
  // ⚠️ **r47：亲戚关系计算器已上线**（独立页，DoD 113）
  assert.equal(kit.findItem("kinship").status, "live");
  assert.equal(kit.findItem("kinship").route, "kinship");
  assert.equal(kit.findItem("kinship").mode, "kin");
  // ⚠️ **r48：农历 / 干支生肖 / 节气 / 星座已上线**（独立页，DoD 114）
  assert.equal(kit.findItem("lunar").status, "live");
  assert.equal(kit.findItem("lunar").route, "lunar");
  assert.equal(kit.findItem("lunar").mode, "lunar");
  // ⚠️ **占位项必须清零**（再有占位 → 目录页会出现「点了没反应」的条目）
  assert.equal(kit.KIT_ITEMS.filter(function(i){ return i.status !== "live"; }).length, 0);
  assert.equal(kit.findItem("nope"), null);
  assert.equal(new Set(kit.KIT_ITEMS.map(function(i){ return i.id; })).size, 29);
  // ⚠️ **二期第四批的六个开发者工具目录项必须都在册**（目录项丢了 → 目录页点不到）
  for (const d of [["jsonfmt", "json"], ["base64", "base64"], ["urlcode", "url"],
                   ["timestamp", "time"], ["cron", "cron"], ["colorconv", "color"]]){
    const it = kit.findItem(d[0]);
    assert.ok(it, "目录项「" + d[0] + "」缺失");
    assert.equal(it.route, "devtool");
    assert.equal(it.mode, d[1]);
    assert.equal(it.status, "live");
    assert.equal(it.cat, "dev");
  }
});

test("目录项 ≠ 工具注册项：百宝箱的工具描述独立导出，且**不可设为默认**", () => {
  assert.equal(kit.TOOL.id, "kit");
  assert.equal(kit.TOOL.status, "live");
  assert.equal(kit.TOOL.defaultable, false);
  assert.equal(kit.TOOL.page, "/pages/kit/index");
  // ⚠️ 目录项**不得**出现在工具注册表里（KIT-B1）→ core.TOOLS 里**没有** kit（r62 起是 4 个：expiry / ledger / todo / countdown）。
  const core = require("../utils/core.js");
  assert.equal(core.TOOLS.length, 4);
  assert.equal(core.findTool("kit"), null);
});

test("分类：图片 6 项 / 拼图 2 项 / 计算 6 项 / 其他 3 项 / 开发 12 项", () => {
  assert.equal(kit.itemsOfCat("image").length, 6);
  assert.equal(kit.itemsOfCat("collage").length, 2);
  assert.equal(kit.itemsOfCat("calc").length, 6);
  // ⚠️ **r47：其他类多了一项（亲戚关系）** —— 二维码 + 亲戚关系
  // ⚠️ **r48：其他类再多项（农历干支）** —— 二维码 + 亲戚关系 + 农历干支
  assert.equal(kit.itemsOfCat("other").length, 3);
  // ⚠️ **r50：开发类多三项（哈希 / UUID / 进制）** —— 并入开发者工具页（同一路由，三个 mode）
  // ⚠️ **r51：开发类再多三项（全角半角 / 去重排序 / 字数统计）** —— 同一形状
  assert.equal(kit.itemsOfCat("dev").length, 12);
  assert.deepEqual(kit.CATS, ["image", "collage", "calc", "other", "dev"]);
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
  assert.equal(kit.searchItems(list, "", "all").length, 29);
  assert.equal(kit.searchItems(list, "", "calc").length, 6);
  assert.equal(kit.searchItems(list, "", "dev").length, 12);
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

test("选择困难：同种子同结果；候选去重（保序）", () => {
  const a = kit.pickBySeed(["甲", "乙", "丙"], "seed-1");
  const b = kit.pickBySeed(["甲", "乙", "丙"], "seed-1");
  assert.equal(a.item, b.item);
  assert.equal(a.index, b.index);
  assert.equal(kit.pickBySeed(["甲", "甲", "乙"], "s").total, 2);
  // 去重后候选序列一致 → 落点也必须一致（否则「去重」只是改了个 total）
  assert.equal(kit.pickBySeed(["甲", "甲", "乙"], "s").item, kit.pickBySeed(["甲", "乙"], "s").item);
  assert.equal(kit.pickBySeed([], "s"), null);
  assert.ok(a.index >= 0 && a.index < 3 && a.item === ["甲", "乙", "丙"][a.index]);
});

test("【F05-AC-04】点「换一个」→ 结果**必须**变化（旧实现 n=2 时 48.71% 的概率换不掉）", () => {
  for (const n of [2, 3, 5, 10, 20]){
    const items = Array.from({ length: n }, (_, i) => "opt" + i);
    for (let t = 0; t < 5000; t++){
      const seed = kit.seedOf("s" + t);
      const p = kit.pickBySeed(items, seed);
      const nx = kit.pickNext(items, p.seed, p.index);
      assert.ok(nx, "n=" + n + "：候选 ≥ 2 却没给出下一个");
      assert.notEqual(nx.index, p.index, "n=" + n + " 种子=" + p.seed + "：点「换一个」没换掉");
    }
  }
});

test("【F05-AC-04】同种子连点两次 → 结果相同（可复现）；同一起点连点整条链也一致", () => {
  const items = ["甲", "乙", "丙", "丁"];
  const p1 = kit.pickBySeed(items, 12345);
  const p2 = kit.pickBySeed(items, 12345);
  assert.equal(p1.item, p2.item);
  function chain(){
    let p = kit.pickBySeed(items, 777);
    const out = [p.item];
    for (let k = 0; k < 5; k++){
      p = kit.pickNext(items, p.seed, p.index);
      out.push(p.item);
    }
    return out.join(",");
  }
  assert.equal(chain(), chain());
});

test("【r49】把界面显示的种子填回去 → 必须复现同一项（否则「可复现」只是一句空话）", () => {
  const items = ["甲", "乙", "丙", "丁", "戊"];
  let p = kit.pickBySeed(items, 2024);
  for (let k = 0; k < 30; k++){
    const nx = kit.pickNext(items, p.seed, p.index);
    assert.ok(nx, "第 " + k + " 步没有给出下一个");
    const back = kit.pickBySeed(items, nx.seed);
    assert.equal(back.index, nx.index, "第 " + k + " 步：种子填回去复现的是第 " + back.index + " 项，不是第 " + nx.index + " 项");
    assert.equal(back.item, nx.item);
    p = nx;
  }
});

test("【r49】连点不得出现可见周期（旧实现 n=3 是 0 1 2 0 1 2 的完美周期 3）", () => {
  // ⚠️ **n=2 不在此列**：只有两个选项又禁止重复 → 序列必然是 0 1 0 1…（数学上强制，不是缺陷）
  for (const n of [3, 4, 5, 10]){
    const items = Array.from({ length: n }, (_, i) => "opt" + i);
    let p = kit.pickBySeed(items, 31337);
    const seq = [p.index];
    for (let k = 0; k < 200; k++){
      p = kit.pickNext(items, p.seed, p.index);
      seq.push(p.index);
    }
    for (let per = 1; per <= 40; per++){
      let ok = true;
      for (let k = 0; k + per < seq.length; k++){
        if (seq[k] !== seq[k + per]){ ok = false; break; }
      }
      assert.ok(!ok, "n=" + n + "：落点序列存在周期 " + per + "（" + seq.slice(0, 12).join(" ") + "…）");
    }
  }
});

test("【r49】「换一个」的落点分布仍均匀（不能因为「保证换得掉」而偏置）", () => {
  const n = 4;
  const items = Array.from({ length: n }, (_, i) => "opt" + i);
  const cnt = [0, 0, 0, 0];
  const T = 20000;
  for (let t = 0; t < T; t++){
    const seed = kit.seedOf("u" + t);
    const p = kit.pickBySeed(items, seed);
    cnt[kit.pickNext(items, p.seed, p.index).index]++;
  }
  const exp = T / n;
  let chi = 0;
  cnt.forEach(function(c){ chi += (c - exp) * (c - exp) / exp; });
  assert.ok(chi < 13.8, "χ²=" + chi.toFixed(2) + " 偏得太厉害：" + cnt.join("/"));
});

test("【r49】候选上限 20：超出部分不参与抽取，且总数如实上报（界面据此明说）", () => {
  const items = Array.from({ length: 25 }, (_, i) => "opt" + i);
  const c = kit.prepareCandidates(items);
  assert.equal(c.items.length, 20);
  assert.equal(c.total, 25);
  assert.equal(c.capped, true);
  assert.equal(kit.prepareCandidates(items.slice(0, 20)).capped, false);
  assert.equal(kit.prepareCandidates([]).items.length, 0);
  assert.equal(kit.MAX_PICK_CANDIDATES, 20);
  // ⚠️ **去重先于上限**（F05-B8：去重后再抽）→ 3 个重复项只算 1 个，不占名额
  const dup = kit.prepareCandidates(["a", "a", "a", "b", "b"]);
  assert.equal(dup.total, 2);
  assert.equal(dup.items.length, 2);
});

test("【r49】种子输入解析：空 = 随机；非数字 / 越界 = 非法（界面要提示并保留上一次的种子）", () => {
  assert.deepEqual(kit.parseSeed(""), { ok: true, empty: true, seed: 0 });
  assert.deepEqual(kit.parseSeed("   "), { ok: true, empty: true, seed: 0 });
  assert.deepEqual(kit.parseSeed("0"), { ok: true, empty: false, seed: 0 });
  assert.deepEqual(kit.parseSeed("4294967295"), { ok: true, empty: false, seed: 4294967295 });
  assert.equal(kit.parseSeed("4294967296").ok, false);
  assert.equal(kit.parseSeed("abc").ok, false);
  assert.equal(kit.parseSeed("-1").ok, false);
  assert.equal(kit.parseSeed("1.5").ok, false);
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

/* ---------------- 证件照族（二期第二批 · r42） ---------------- */

/** 造一张纯色 RGBA 图（w×h）。 */
function solidPx(w, h, c){
  const a = new Uint8ClampedArray(w * h * 4);
  for (let i = 0; i < w * h; i++){
    a[i*4] = c[0]; a[i*4+1] = c[1]; a[i*4+2] = c[2]; a[i*4+3] = 255;
  }
  return a;
}

test("证件照：mm→px 按 300dpi 换算（25mm→295px、35mm→413px；非法输入返回 0）", () => {
  // 手算：25 / 25.4 × 300 = 295.2755… → 295；35 / 25.4 × 300 = 413.3858… → 413
  assert.equal(kit.PHOTO_DPI, 300);
  assert.equal(kit.mmToPx(25), 295);
  assert.equal(kit.mmToPx(35), 413);
  assert.equal(kit.mmToPx(22), 260);
  assert.equal(kit.mmToPx(32), 378);
  assert.equal(kit.mmToPx(49), 579);
  // ⚠️ **两档 dpi 必须算得出不同结果**（否则「相纸走 150dpi」这条就形同虚设）
  assert.equal(kit.PHOTO_SHEET_DPI, 150);
  assert.equal(kit.mmToPxAt(25, 150), 148);
  assert.equal(kit.mmToPxAt(25, 300), 295);
  assert.equal(kit.mmToPxAt(89, 150), 526);   // 89/25.4×150 = 525.5905… → 526
  assert.equal(kit.mmToPx(0), 0);
  assert.equal(kit.mmToPx(-5), 0);
  assert.equal(kit.mmToPx("x"), 0);
});

test("证件照：标准尺寸表只存 mm，取像素时现算（7 个尺寸 / 3 种相纸 / 4 个底色）", () => {
  assert.equal(kit.PHOTO_SIZES.length, 7);
  assert.equal(kit.PHOTO_PAPERS.length, 3);
  assert.equal(kit.PHOTO_COLORS.length, 4);
  const p1 = kit.photoSizePx("p1");
  assert.deepEqual([p1.mmW, p1.mmH, p1.w, p1.h], [25, 35, 295, 413]);
  const idc = kit.photoSizePx("idcard");
  assert.deepEqual([idc.mmW, idc.mmH], [26, 32]);
  const p5 = kit.photoPaperPx("p5");
  assert.deepEqual([p5.mmW, p5.mmH, p5.w, p5.h], [127, 89, 1500, 1051]);
  const blue = kit.photoColor("blue");
  assert.deepEqual([blue.r, blue.g, blue.b], [67, 142, 219]);
  assert.equal(kit.photoSizePx("nope"), null);
  assert.equal(kit.photoPaperPx("nope"), null);
  assert.equal(kit.photoColor("nope"), null);
});

test("证件照：cover 裁切**保持源图比例**（不得拉伸 = 人变形 = 证件照作废）", () => {
  // 手算：scale = max(295/1000, 413/1000) = 0.413；
  //       sw = 295/0.413 = 714.2857142857143，sh = 413/0.413 = 1000；
  //       sx = (1000 − 714.2857…)/2 = 142.85714285714283，sy = 0。
  const r = kit.coverRect(1000, 1000, 295, 413);
  assert.ok(Math.abs(r.sw - 714.2857142857143) < 1e-9, "裁切区宽应保留源图比例，实得 " + r.sw);
  assert.ok(Math.abs(r.sh - 1000) < 1e-9);
  assert.ok(Math.abs(r.sx - 142.85714285714283) < 1e-9);
  assert.equal(r.sy, 0);
  // ⚠️ **「拉伸」与「裁切」必须分得开**：拉伸会返回整张源图
  assert.ok(Math.abs(r.sw - 1000) > 1e-6, "coverRect 若返回整张源图就等于没裁切");
  // 裁切区不得越出源图
  assert.ok(r.sx >= -1e-9 && r.sy >= -1e-9 && r.sx + r.sw <= 1000 + 1e-9 && r.sy + r.sh <= 1000 + 1e-9);
  // 非法尺寸返回 null
  assert.equal(kit.coverRect(0, 100, 10, 10), null);
  assert.equal(kit.coverRect(100, 0, 10, 10), null);
  assert.equal(kit.coverRect(100, 100, 0, 10), null);
});

test("证件照：背景色估计取**四边中位色**（纯色图估出来就是那个色）", () => {
  const bg = kit.estimateBackground(solidPx(8, 8, [67, 142, 219]), 8, 8);
  assert.deepEqual(bg, { r: 67, g: 142, b: 219 });
  // ⚠️ **必须能区分「中位色」与「均值」** —— 8×8 图、4×4 采样（n = min(32, max(4, round(8/8))) = 4）
  //   → 共 16 个边缘样点。把**左边一整列**涂深（人像压在边缘）：
  //   样点里 6 个是深色 20、10 个是背景 200 →
  //   **中位色 = 200**（排序后第 8 个）；**均值 = (6×20 + 10×200) / 16 = 132.5 → 133**。
  //   → 断言写成**精确等于 200**，均值实现（132/133）就红。
  const px = solidPx(8, 8, [200, 200, 200]);
  for (let i = 0; i < 8; i++){
    px[(i * 8 + 0) * 4] = 20; px[(i * 8 + 0) * 4 + 1] = 20; px[(i * 8 + 0) * 4 + 2] = 20;
  }
  const bg2 = kit.estimateBackground(px, 8, 8);
  assert.deepEqual(bg2, { r: 200, g: 200, b: 200 });
  assert.equal(kit.estimateBackground(null, 8, 8), null);
});

test("证件照：底色替换只换**容差带内**的像素，比例必须如实上报", () => {
  const px = solidPx(8, 8, [67, 142, 219]);
  const r = kit.replaceBackground(px, 8, 8, { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32 });
  assert.deepEqual(r, { replaced: 64, blended: 0, total: 64, ratio: 1 });
  assert.deepEqual([px[0], px[1], px[2]], [255, 0, 0]);
  // ⚠️ **不相干的像素不得被误改**（没有容差判定的实现会把它也换掉）
  const px2 = solidPx(8, 8, [200, 200, 200]);
  const r2 = kit.replaceBackground(px2, 8, 8, { from:{r:67,g:142,b:219}, to:{r:255,g:0,b:0}, tolerance:32 });
  assert.equal(r2.replaced, 0);
  assert.equal(r2.ratio, 0);
  assert.deepEqual([px2[0], px2[1], px2[2]], [200, 200, 200]);
  // 非法参数返回 null
  assert.equal(kit.replaceBackground(null, 8, 8, { from:{r:0,g:0,b:0}, to:{r:1,g:1,b:1} }), null);
  assert.equal(kit.replaceBackground(px, 8, 8, { from:{r:0,g:0,b:0} }), null);
});

test("证件照：羽化带是**线性过渡**（人像边缘不该出现硬锯齿）", () => {
  // 手算：from=(0,0,0) to=(255,255,255) tol=0 feather=24；
  //       像素 12 → d=12 ≤ 24 → t=12/24=0.5 → k=0.5 → 12+(255−12)×0.5 = 133.5 → 134
  const px = new Uint8ClampedArray(4);
  px[0] = 12; px[1] = 12; px[2] = 12; px[3] = 255;
  const r = kit.replaceBackground(px, 1, 1, { from:{r:0,g:0,b:0}, to:{r:255,g:255,b:255}, tolerance:0, feather:24 });
  assert.equal(r.blended, 1);
  assert.equal(r.replaced, 0);
  assert.equal(px[0], 134);
  // 羽化带边缘（d=24）不得再改动
  const px2 = new Uint8ClampedArray(4);
  px2[0] = 24; px2[1] = 24; px2[2] = 24; px2[3] = 255;
  const r2 = kit.replaceBackground(px2, 1, 1, { from:{r:0,g:0,b:0}, to:{r:255,g:255,b:255}, tolerance:0, feather:24 });
  assert.equal(px2[0], 24);
  // ⚠️ **k = 0 的像素一点没动 → 不得计入 blended**（计了分却没改 = 报出来的比例被高估）
  assert.equal(r2.blended, 0, "羽化带边缘（k=0）不该计入 blended，实得 " + r2.blended);
  assert.equal(r2.ratio, 0, "羽化带边缘不该计入替换比例，实得 " + r2.ratio);
});

test("证件照：相纸排版的**张数只跟物理尺寸有关**（五寸 10 张 / 六寸 12 张 / A4 64 张）", () => {
  // 手算（150dpi）：五寸 127×89mm → 750×526px；一寸 25×35mm → 148×207px
  //       → cols = floor(750/148) = 5、rows = floor(526/207) = 2 → 10 张
  //       六寸 152×102mm → 898×602 → 6×2 = 12 张
  //       A4  210×297mm → 1240×1754 → 8×8 = 64 张
  const s5 = kit.photoSheetPlan({ paperId:"p5", photoId:"p1" });
  assert.deepEqual([s5.cols, s5.rows, s5.count], [5, 2, 10]);
  assert.deepEqual([s5.sheetW, s5.sheetH, s5.dpi], [750, 526, 150]);
  const s6 = kit.photoSheetPlan({ paperId:"p6", photoId:"p1" });
  assert.deepEqual([s6.cols, s6.rows, s6.count], [6, 2, 12]);
  const sa = kit.photoSheetPlan({ paperId:"a4", photoId:"p1" });
  assert.deepEqual([sa.cols, sa.rows, sa.count], [8, 8, 64]);
  assert.deepEqual([sa.sheetW, sa.sheetH], [1240, 1754]);
  // ⚠️ **单张证件照仍按 300dpi**（排版降的是相纸导出分辨率，不是照片本身）
  assert.deepEqual([sa.photoW, sa.photoH], [295, 413]);
  // 每张照片都要有位置与裁切线，且不得越出相纸
  assert.equal(sa.items.length, 64);
  assert.equal(sa.cuts.length, 64);
  for (const it of sa.items){
    assert.ok(it.x >= 0 && it.y >= 0 && it.x + it.w <= sa.sheetW + 1e-6 && it.y + it.h <= sa.sheetH + 1e-6);
  }
  assert.deepEqual(sa.items[0], { row:0, col:0, x:0, y:0, w:148, h:207 });
  // ⚠️ **张数会随 dpi 变**（四舍五入差一列）—— 手算（150dpi）：二寸 35×49mm → 207×289px；
  //   A4 1240×1754px → cols = floor(1240/207) = 5（6 张 = 1242 > 1240 → 放不下）、rows = 6 → **30 张**
  //   （同一尺寸按 300dpi 算是 6×6 = 36 张 → 界面必须显示**当前 dpi 下**的张数）
  const sa2 = kit.photoSheetPlan({ paperId:"a4", photoId:"p2" });
  assert.deepEqual([sa2.cols, sa2.rows, sa2.count], [5, 6, 30]);
  // 非法参数返回 null
  assert.equal(kit.photoSheetPlan({ paperId:"nope", photoId:"p1" }), null);
  assert.equal(kit.photoSheetPlan({ paperId:"p5", photoId:"nope" }), null);
  assert.equal(kit.photoSheetPlan(null), null);
});

test("证件照：背景替换比例下限是 **L1 常量**（页面写死 = 改了一边另一边对不上）", () => {
  assert.equal(typeof kit.PHOTO_BG_MIN_RATIO, "number");
  assert.ok(kit.PHOTO_BG_MIN_RATIO > 0 && kit.PHOTO_BG_MIN_RATIO < 1);
});

test("证件照：目录项 photo / printsheet 挂在同一张证件照页，且**仍不进 core.TOOLS**", () => {
  assert.equal(kit.findItem("photo").route, "photo");
  assert.equal(kit.findItem("photo").mode, "bgcolor");
  assert.equal(kit.findItem("printsheet").route, "photo");
  assert.equal(kit.findItem("printsheet").mode, "print");
  assert.equal(kit.findItem("photo").status, "live");
  const core = require("../utils/core.js");
  assert.equal(core.TOOLS.length, 4);
  assert.equal(core.findTool("kit"), null);
});

/* ---------------- 拼豆族（二期第三批） ---------------- */

// 造一张「**已缩放到采样尺寸**」的图（cols×block × rows×block 像素）。
// ⚠️ L1 的 beadPattern **只吃缩放后的像素**（页面负责先缩放）→ 这里必须按格填色。
function beadImg(cols, rows, block, fill){
  const w = cols * block, h = rows * block;
  const d = new Uint8ClampedArray(w * h * 4);
  for (let y = 0; y < h; y++){
    for (let x = 0; x < w; x++){
      const c = (typeof fill === "function") ? fill(x, y) : fill;
      const p = (y * w + x) * 4;
      d[p] = c[0]; d[p + 1] = c[1]; d[p + 2] = c[2]; d[p + 3] = 255;
    }
  }
  return { data: d, w: w, h: h };
}

// 色号 → 色卡下标（找不到返回 -1）。
function beadIdx(id){
  for (let i = 0; i < kit.BEAD_PALETTE.length; i++){
    if (kit.BEAD_PALETTE[i].id === id) return i;
  }
  return -1;
}

test("拼豆：色卡 221 色 + 各系色数 + 抽查 hex（与一手来源逐色一致）", () => {
  assert.equal(kit.BEAD_PALETTE.length, 221);
  const per = {};
  for (const p of kit.BEAD_PALETTE) per[p.s] = (per[p.s] || 0) + 1;
  // 官网各系色数：A26 B32 C29 D26 E24 F25 G21 H23 M15 = 221
  assert.deepEqual(per, { A:26, B:32, C:29, D:26, E:24, F:25, G:21, H:23, M:15 });
  const byId = {};
  for (const p of kit.BEAD_PALETTE) byId[p.id] = p.hex;
  assert.equal(Object.keys(byId).length, 221, "色号必须唯一（重复色号 = 用户对不上是哪一罐）");
  // 官网原文可查：A1 #FAF4C8、H7 #000000、M15 #757D78、C5 #01ACEB、F15 #D30022
  assert.equal(byId.A1, "FAF4C8");
  assert.equal(byId.H7, "000000");
  assert.equal(byId.M15, "757D78");
  assert.equal(byId.C5, "01ACEB");
  assert.equal(byId.F15, "D30022");
  // 每个色系的色号必须是 **s1..sN 连续编号**（转录时漏一个 / 重复一个都会露馅）
  for (const s of ["A","B","C","D","E","F","G","H","M"]){
    const n = per[s];
    const ids = kit.BEAD_PALETTE.filter(function(p){ return p.s === s; }).map(function(p){ return p.id; });
    const want = [];
    for (let i = 1; i <= n; i++) want.push(s + i);
    assert.deepEqual(ids, want, s + " 系色号必须连续编号");
  }
});

test("拼豆：色卡校验和 = 1644299012（任何一处 hex 转录错 → 校验和必变）", () => {
  const fnv = function(s){
    let h = 0x811c9dc5;
    for (let i = 0; i < s.length; i++){
      h ^= s.charCodeAt(i);
      h = Math.imul(h, 0x01000193) >>> 0;
    }
    return h >>> 0;
  };
  // 221 条「色号+HEX」拼接：140 个两位色号 × 3 字符 + 81 个一位色号 × 2 字符 + 221 × 6 字符 = 1908
  const s = kit.BEAD_PALETTE.map(function(p){ return p.id + p.hex; }).join("");
  assert.equal(s.length, 1908, "「色号+HEX」拼接长度必须是 1908（位数字符数对不上 = 色号编号被改过）");
  assert.equal(fnv(s), 1644299012, "色卡必须与一手来源（拼豆图鉴官网 221 色）逐色一致");
});

test("拼豆：221 个色**各自匹配回自己**（最近色算法没退化成常数）", () => {
  for (let i = 0; i < kit.BEAD_PALETTE.length; i++){
    const rgb = kit.hexToRgb(kit.BEAD_PALETTE[i].hex);
    assert.equal(kit.nearestBead(rgb[0], rgb[1], rgb[2]), i,
      "色号 " + kit.BEAD_PALETTE[i].id + " 必须匹配回自己");
  }
});

test("拼豆：格数几何（长边 = 板型边长，短边按比例四舍五入）+ 非法输入返回 null", () => {
  // 手算：长边 1000 → 29 格；短边 500 → round(29 × 500/1000) = round(14.5) = 15
  assert.deepEqual(kit.beadGridSize(1000, 500, 29), { cols:29, rows:15 });
  assert.deepEqual(kit.beadGridSize(500, 1000, 29), { cols:15, rows:29 });
  assert.deepEqual(kit.beadGridSize(1000, 1000, 29), { cols:29, rows:29 });
  assert.deepEqual(kit.beadGridSize(1000, 300, 29), { cols:29, rows:9 });   // round(8.7) = 9
  assert.deepEqual(kit.beadGridSize(1000, 500, 14), { cols:14, rows:7 });
  assert.equal(kit.beadGridSize(0, 500, 29), null);
  assert.equal(kit.beadGridSize(1000, 500, 0), null);
  assert.equal(kit.beadGridSize(NaN, 500, 29), null);
});

test("拼豆：色差 ΔE76（同色 = 0；相近色 < 合并上限；明显不同的色 ≫ 上限）", () => {
  const a1 = beadIdx("A1"), a2 = beadIdx("A2"), h7 = beadIdx("H7");
  assert.ok(a1 >= 0 && a2 >= 0 && h7 >= 0, "A1 / A2 / H7 必须存在");
  assert.equal(kit.beadDelta(a1, a1), 0, "同色色差必须为 0");
  // A1 #FAF4C8 与 A2 #FFFFD5 都是浅黄 → 肉眼几乎看不出 → ΔE 必须小于合并上限
  const near = kit.beadDelta(a1, a2);
  assert.ok(near > 0 && near < kit.BEAD_MERGE_DELTA,
    "A1/A2 是两个相近的浅黄，ΔE 应落在 (0, 合并上限) 内，实得 " + near);
  // A1 浅黄 vs H7 纯黑 → 明显不同 → ΔE 必须远大于合并上限
  const far = kit.beadDelta(a1, h7);
  assert.ok(far > kit.BEAD_MERGE_DELTA * 5,
    "A1/H7 明显不同，ΔE 应远大于合并上限，实得 " + far);
  assert.equal(kit.BEAD_MERGE_DELTA, 10, "合并上限 = ΔE76 10（源经验：ΔE≈3 几乎看不出，>10 明显不同）");
});

test("拼豆：色差**不能退化成只比亮度**（亮度几乎相同、色相完全不同的两个色必须分得开）", () => {
  // B8 #1C9C4F（深绿）与 F2 #FC3D46（红）：两者**亮度几乎一样**（|ΔL| ≈ 0.11），
  //   但颜色完全不同 → 若色差算法只看亮度分量的差，这两个色会被当成同一个色 →
  //   拼出来整片对不上。→ ΔE76 必须仍把它们分得很开。
  const b8 = beadIdx("B8"), f2 = beadIdx("F2");
  assert.ok(b8 >= 0 && f2 >= 0, "B8 / F2 必须存在");
  const lb = kit.rgbToLab.apply(null, kit.hexToRgb(kit.BEAD_PALETTE[b8].hex));
  const lf = kit.rgbToLab.apply(null, kit.hexToRgb(kit.BEAD_PALETTE[f2].hex));
  assert.ok(Math.abs(lb[0] - lf[0]) < 1, "B8/F2 的亮度必须几乎相同（否则这条断言失去意义），实得 ΔL=" +
    Math.abs(lb[0] - lf[0]));
  const d = kit.beadDelta(b8, f2);
  assert.ok(d > 50, "亮度相同但色相不同的两个色，ΔE76 必须远大于合并上限，实得 " + d);
});

test("拼豆：纯色图 → 1 色 / 48 颗 / 图例 = 该色号", () => {
  const img = beadImg(8, 6, 4, [250, 244, 200]);   // A1 #FAF4C8
  const p = kit.beadPattern(img.data, img.w, img.h, { cols:8, rows:6, block:4 });
  assert.equal(p.colorCount, 1);
  assert.equal(p.total, 48);            // 8 × 6 = 48 颗
  assert.equal(p.cells.length, 48);
  assert.equal(p.legend.length, 1);
  assert.equal(p.legend[0].id, "A1");
  assert.equal(p.legend[0].count, 48);
  assert.equal(p.merged, 0);
  assert.equal(p.excess, 0);
});

test("拼豆：两色图（左半浅黄 / 右半黑）→ 2 色 / 各 24 颗", () => {
  const img = beadImg(8, 6, 4, function(x){ return x < 16 ? [250,244,200] : [0,0,0]; });
  const p = kit.beadPattern(img.data, img.w, img.h, { cols:8, rows:6, block:4 });
  assert.equal(p.colorCount, 2);
  assert.equal(p.total, 48);
  // 图例按用量降序、同用量按色卡下标升序 → A1 在前（H7 下标大）
  assert.deepEqual(p.legend.map(function(l){ return [l.id, l.count]; }), [["A1",24], ["H7",24]]);
  assert.equal(p.merged, 0);
  assert.equal(p.excess, 0);
});

test("拼豆：用色上限 1 + 两个**相近**色 → 合并成 1 色（merged = 1）", () => {
  const img = beadImg(8, 6, 4, function(x){ return x < 16 ? [250,244,200] : [255,255,213]; });  // A1 / A2
  const p = kit.beadPattern(img.data, img.w, img.h, { cols:8, rows:6, block:4, maxColors:1 });
  assert.equal(p.colorCount, 1, "两个肉眼分不出的色必须能并成一个");
  assert.equal(p.legend[0].count, 48);
  assert.equal(p.merged, 1);
  assert.equal(p.excess, 0);
  assert.equal(p.total, 48);
});

test("拼豆：用色上限 1 + 两个**明显不同**的色 → **合并不了就如实上报 excess**（不许硬合）", () => {
  const img = beadImg(8, 6, 4, function(x){ return x < 16 ? [250,244,200] : [0,0,0]; });
  const p = kit.beadPattern(img.data, img.w, img.h, { cols:8, rows:6, block:4, maxColors:1 });
  // ⚠️ **不许硬合**（并了就骗人）→ 色数保持 2，如实上报超限 1 色
  assert.equal(p.colorCount, 2);
  assert.equal(p.merged, 0);
  assert.equal(p.excess, 1, "合并不了必须如实上报超限色数");
  assert.equal(p.total, 48);
});

test("拼豆：非法输入 → null（不抛异常）", () => {
  assert.equal(kit.beadPattern(null, 32, 24, { cols:8, rows:6 }), null);
  assert.equal(kit.beadPattern(new Uint8ClampedArray(4), 32, 24, { cols:8, rows:6 }), null);  // 像素不够
  assert.equal(kit.beadPattern(new Uint8ClampedArray(32*24*4), 32, 24, { cols:0, rows:6 }), null);
  assert.equal(kit.beadPattern(new Uint8ClampedArray(32*24*4), 32, 24, { cols:8, rows:6, block:0 }), null);
  assert.equal(kit.nearestBead(NaN, 0, 0), -1);
  assert.equal(kit.hexToRgb("zzz"), null);
  assert.equal(kit.hexToRgb(123), null);
});

test("拼豆：板型 5 种（14/15/29/56/57）+ 用色上限区间 4~60（页面输入框按这个校验）", () => {
  assert.deepEqual(kit.BEAD_BOARDS.map(function(b){ return b.cols; }), [14, 15, 29, 56, 57]);
  assert.ok(kit.BEAD_MIN_COLORS >= 1 && kit.BEAD_MIN_COLORS < kit.BEAD_MAX_COLORS);
  assert.ok(kit.BEAD_DEFAULT_MAX_COLORS >= kit.BEAD_MIN_COLORS &&
            kit.BEAD_DEFAULT_MAX_COLORS <= kit.BEAD_MAX_COLORS);
  assert.equal(kit.BEAD_SAMPLE_BLOCK, 8);
});

test("拼豆：用色上限**归一化**（清空/非数字 → 默认 20；越界 → 夹到 4~60）", () => {
  // ⚠️ **「清空输入」是最容易出事的一种**：输入框被清空 → Number("") = 0
  //   → 若按 0 色跑 → L1 只能夹到 1 色 → **整张图塌成一个色** = 界面说谎。
  assert.equal(kit.beadColorLimit(undefined), kit.BEAD_DEFAULT_MAX_COLORS);
  assert.equal(kit.beadColorLimit(null), kit.BEAD_DEFAULT_MAX_COLORS);
  assert.equal(kit.beadColorLimit(""), kit.BEAD_DEFAULT_MAX_COLORS);
  assert.equal(kit.beadColorLimit(0), kit.BEAD_DEFAULT_MAX_COLORS);
  assert.equal(kit.beadColorLimit("abc"), kit.BEAD_DEFAULT_MAX_COLORS);
  // 越界 → 夹到区间内（手算：3 → 下限 4；100 → 上限 60）
  assert.equal(kit.beadColorLimit(3), kit.BEAD_MIN_COLORS);
  assert.equal(kit.beadColorLimit(100), kit.BEAD_MAX_COLORS);
  assert.equal(kit.beadColorLimit(-5), kit.BEAD_DEFAULT_MAX_COLORS);
  // 区间内 → 原样（字符串数字也要认；小数取整）
  assert.equal(kit.beadColorLimit(20), 20);
  assert.equal(kit.beadColorLimit("12"), 12);
  assert.equal(kit.beadColorLimit(20.7), 20);
});

test("拼豆：目录项 beads 在目录里（图片分类），但**仍不进 core.TOOLS**", () => {
  const it = kit.findItem("beads");
  assert.ok(it, "目录里必须有 beads");
  assert.equal(it.cat, "image");
  assert.equal(it.route, "beads");
  assert.equal(it.mode, "pattern");
  assert.equal(it.status, "live");
  const core = require("../utils/core.js");
  assert.equal(core.TOOLS.length, 4);
  assert.equal(core.findTool("kit"), null);
});

test("拼豆：搜索「beads」只命中拼豆目录项，且能按分类过滤", () => {
  const list = kit.KIT_ITEMS.map(function(it){
    return { id: it.id, cat: it.cat, status: it.status, name: it.id, desc: it.id, kw: ["kw_" + it.id] };
  });
  assert.equal(kit.searchItems(list, "beads", "all").length, 1);
  assert.equal(kit.searchItems(list, "beads", "image").length, 1);
  assert.equal(kit.searchItems(list, "beads", "calc").length, 0);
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

/* ==========================================================================
 * 开发者工具族（二期第四批 · r45）
 * ============================================================================
 * ⚠️ **期望值一律独立手算 / 用独立参照物**，不抄实现输出：
 *   ① Base64 → Node 的 `Buffer`（另一套实现）
 *   ② JSON 错误行列 → **V8 自己在报错里报的** (line, column)
 *   ③ Cron 下次运行 → **暴力逐分钟扫描**（与实现的「按天枚举 + 位图」是完全不同的算法）
 *   ④ 其余 → 手算常量
 * ⚠️ **断言必须能区分两种实现** —— 例如「日/周同时限定取『或』」那条：
 *   正确实现首命中 12-08（周五），误实现成「且」会等到 12-13（周三）→ 断言会红。
 */

/* ---------------- 6.1 JSON ---------------- */

test("JSON 格式化：2 空格（缺省）/ 0 空格（压缩）/ 4 空格", () => {
  assert.equal(kit.devJsonFormat('{"a":1,"b":[1,2]}').out, '{\n  "a": 1,\n  "b": [\n    1,\n    2\n  ]\n}');
  const min = kit.devJsonFormat('{"a":1}', { spaces: 0 });
  assert.equal(min.out, '{"a":1}');
  assert.equal(min.minified, true);
  assert.equal(kit.devJsonFormat('{"a":1}', { spaces: 4 }).out, '{\n    "a": 1\n}');
  assert.equal(kit.devJsonFormat('{"a":1}').minified, false);
  assert.equal(kit.devJsonFormat('{"a":1}').ok, true);
});

test("JSON 错误行列 == **V8 自己报的**（跨端一致：只取 position，行列自己算）", () => {
  const src = '{\n  "a": 1,\n  "b" 2\n}';
  const bad = kit.devJsonFormat(src);
  assert.equal(bad.ok, false);
  assert.equal(bad.err, "E_JSON");
  assert.equal(bad.out, "", "报错时不得给半成品");
  // 参照物：V8 自己在报错里报的行列
  let v8 = null;
  try{ JSON.parse(src); }catch(e){
    const m = /line (\d+) column (\d+)/.exec(e.message);
    if (m) v8 = { line: Number(m[1]), col: Number(m[2]) };
  }
  assert.ok(v8 !== null, "V8 报错里应当带行列（前置条件）");
  assert.equal(bad.line, v8.line);
  assert.equal(bad.col, v8.col);
  // 位置越界/未知 → 如实说不知道（0 行 0 列），不瞎编
  assert.deepEqual(kit.devJsonLineCol("abc", -1), { line: 0, col: 0 });
  assert.deepEqual(kit.devJsonLineCol("abc", 99), { line: 0, col: 0 });
});

test("JSON 非法输入一律 ok:false（截断 / 空串 / 尾逗号）", () => {
  assert.equal(kit.devJsonFormat('{"a":1').ok, false);
  assert.equal(kit.devJsonFormat("").ok, false);
  assert.equal(kit.devJsonFormat('{"a":1,}').ok, false);
  assert.equal(kit.devJsonFormat('{"a":1}').ok, true);
});

/* ---------------- 6.2 Base64（参照物：Node Buffer） ---------------- */

const B64_SAMPLES = ["", "f", "fo", "foo", "foob", "fooba", "foobar", "中文", "a中b",
                      "~~~?>", "你好，世界！", "🐱🐶", "line1\nline2"];

test("Base64 编码 == **Node Buffer**（UTF-8 安全）", () => {
  for (const s of B64_SAMPLES){
    assert.equal(kit.devBase64Encode(s).out, Buffer.from(s, "utf8").toString("base64"),
                 "编码不等：" + JSON.stringify(s));
  }
});

test("Base64 解码 == Buffer 往返（多字节 / 表情 / 换行）", () => {
  for (const s of B64_SAMPLES){
    const b64 = Buffer.from(s, "utf8").toString("base64");
    const r = kit.devBase64Decode(b64);
    assert.equal(r.ok, true, "解码失败：" + JSON.stringify(s));
    assert.equal(r.out, s, "往返不等：" + JSON.stringify(s));
  }
});

test("Base64 URL-safe：与 Buffer 的 base64url 语义对齐（+ → -、/ → _、去补位）", () => {
  for (const s of B64_SAMPLES){
    const std = Buffer.from(s, "utf8").toString("base64");
    const url = std.replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
    assert.equal(kit.devBase64Encode(s, { urlSafe: true }).out, url, "url-safe 不等：" + JSON.stringify(s));
    const r = kit.devBase64Decode(url);
    assert.equal(r.ok, true, "url-safe 解码失败：" + JSON.stringify(s));
    assert.equal(r.out, s);
  }
});

test("Base64 非法输入：非法字符 / 长度余 1 → E_B64；非法 UTF-8 → E_B64_UTF8", () => {
  assert.equal(kit.devBase64Decode("A*BC").ok, false);
  assert.equal(kit.devBase64Decode("A*BC").err, "E_B64");
  assert.equal(kit.devBase64Decode("A").err, "E_B64");
  assert.equal(kit.devBase64Decode("//79").err, "E_B64_UTF8");
  assert.equal(kit.devBase64Decode("//79").out, "", "报错时不得给乱码");
});

test("Base64：孤立代理 → U+FFFD（不能产出 CESU-8）", () => {
  assert.equal(kit.devBase64Encode("\uD800").out, Buffer.from("\uFFFD", "utf8").toString("base64"));
  assert.equal(kit.devBase64Encode("a\uDC00b").out, Buffer.from("a\uFFFDb", "utf8").toString("base64"));
});

/* ---------------- 6.3 URL ---------------- */

test("URL 编解码 == encodeURIComponent / decodeURIComponent；非法百分号 → E_URL", () => {
  assert.equal(kit.devUrlEncode("a b&c=d").out, encodeURIComponent("a b&c=d"));
  assert.equal(kit.devUrlEncode("中文").out, encodeURIComponent("中文"));
  assert.equal(kit.devUrlDecode("%E4%B8%AD%E6%96%87").out, "中文");
  const bad = kit.devUrlDecode("%ZZ");
  assert.equal(bad.ok, false);
  assert.equal(bad.err, "E_URL");
  assert.equal(bad.out, "", "报错时不得给半截串");
});

test("URL query：保序 + 重复键保留 + `+` 还原成空格 + 不吃 # 之后", () => {
  const q = kit.devUrlQuery("https://x.com/p?a=1&b=2&a=3&c=");
  assert.equal(q.ok, true);
  assert.equal(q.path, "https://x.com/p");
  assert.deepEqual(q.items.map(function(i){ return i.k + "=" + i.v; }), ["a=1", "b=2", "a=3", "c="]);
  assert.equal(kit.devUrlQuery("https://x.com/p?k=a+b").items[0].v, "a b");
  assert.equal(kit.devUrlQuery("https://x.com/p#frag?x=1").items.length, 0);
  assert.equal(kit.devUrlQuery("https://x.com/p").items.length, 0);
});

test("URL query 遇到解不开的段：整条 ok:false，但**该段仍保留**（标 bad，不静默丢弃）", () => {
  const q = kit.devUrlQuery("https://x.com/p?k=%ZZ");
  assert.equal(q.ok, false);
  assert.equal(q.err, "E_URL");
  assert.equal(q.items.length, 1, "坏段不得被丢掉");
  assert.equal(q.items[0].bad, true);
  assert.equal(q.items[0].rawV, "%ZZ", "坏段要保留原文");
});

/* ---------------- 6.4 时间戳 ---------------- */

test("时间戳位数规则写死：≤10 位按秒，>10 位按毫秒（可显式覆盖）", () => {
  assert.equal(kit.devTimestampToMs("1700000000").ms, 1700000000000);
  assert.equal(kit.devTimestampToMs("1700000000").unit, "s");
  assert.equal(kit.devTimestampToMs("1700000000000").ms, 1700000000000);
  assert.equal(kit.devTimestampToMs("1700000000000").unit, "ms");
  assert.equal(kit.devTimestampToMs("1700000000", { unit: "ms" }).ms, 1700000000);
  assert.equal(kit.devTimestampToMs("abc").ok, false);
  assert.equal(kit.devTimestampToMs("-1").ok, false);
  assert.equal(kit.devTimestampToMs("1700000000").ok, true);
  // ⚠️ 成功态**不返回 err 字段**（不是空串）→ 页面层只能靠 ok 判断成败
  assert.equal("err" in kit.devTimestampToMs("1700000000"), false);
});

test("时间戳 → 墙上时间：**显式时区**（UTC+8 手算 / UTC 纪元）", () => {
  assert.equal(kit.devFormatDateTime(1700000000000, { tzOffsetMinutes: 480 }).out, "2023-11-15 06:13:20");
  assert.equal(kit.devFormatDateTime(0, { tzOffsetMinutes: 0 }).out, "1970-01-01 00:00:00");
  assert.equal(kit.devFormatDateTime(1700000000000, { tzOffsetMinutes: 480 }).tzOffsetMinutes, 480);
});

test("日期时间 → 毫秒（显式时区）；**不存在的日历日如实报错**（2026-02-30）", () => {
  const r = kit.devDateTimeToMs("2023-11-15 06:13:20", { tzOffsetMinutes: 480 });
  assert.equal(r.ok, true);
  assert.equal(r.ms, 1700000000000);
  assert.equal(kit.devDateTimeToMs("2023-11-15", { tzOffsetMinutes: 0 }).ms, Date.UTC(2023, 10, 15));
  // ⚠️ 2 月 30 日不存在 → Date.UTC 会静默滚到 3 月 2 日 → 必须拦下来
  const bad = kit.devDateTimeToMs("2026-02-30", { tzOffsetMinutes: 0 });
  assert.equal(bad.ok, false);
  assert.equal(bad.err, "E_TS");
  assert.equal(bad.ms, 0);
  assert.equal(kit.devDateTimeToMs("2026-13-01", { tzOffsetMinutes: 0 }).ok, false);
  assert.equal(kit.devDateTimeToMs("2026-01-01 25:00:00", { tzOffsetMinutes: 0 }).ok, false);
});

test("相对时间：月/年按**墙上日历**算（不是 30/365 天近似）", () => {
  assert.equal(kit.devRelativeTime(0, 0).unit, "now");
  assert.equal(kit.devRelativeTime(60000, 0).num, 1);
  assert.equal(kit.devRelativeTime(60000, 0).unit, "minute");
  assert.equal(kit.devRelativeTime(3600000, 0).unit, "hour");
  assert.equal(kit.devRelativeTime(86400000, 0).unit, "day");
  assert.equal(kit.devRelativeTime(-60000, 0).past, true);
  assert.equal(kit.devRelativeTime(86400000 * 40, 0, { tzOffsetMinutes: 480 }).unit, "month");
  assert.equal(kit.devRelativeTime(86400000 * 40, 0, { tzOffsetMinutes: 480 }).num, 1);
  assert.equal(kit.devRelativeTime(86400000 * 400, 0, { tzOffsetMinutes: 480 }).unit, "year");
});

test("相对时间：**过去方向与未来方向必须对称**（r45 实测缺陷：昨天曾被算成「1 个月」）", () => {
  const tz = { tzOffsetMinutes: 480 };
  const D = 86400000;
  const A = Date.UTC(2026, 0, 1), B = Date.UTC(2026, 0, 30);
  // ⚠️ **同一个差值，前后方向必须给出同一个单位与个数** ——
  //   旧实现只在未来方向算对（过去方向整月差的**进位方向反了**）
  //   → 「昨天」报「1 个月」、「29 天前」报「1 个月」、「40 天前」报「2 个月」
  //   → **同一个差值给出不同答案 = 界面说谎**。
  const pairs = [
    [A, B, "day", 29],     // 29 天前
    [B, A, "day", 29],     // 29 天后
    [A, Date.UTC(2026, 1, 10), "month", 1],   // 40 天前
    [Date.UTC(2026, 1, 10), A, "month", 1],   // 40 天后
    [A, Date.UTC(2026, 2, 1), "month", 2],    // 2 个月前
    [Date.UTC(2026, 2, 1), A, "month", 2]     // 2 个月后
  ];
  for (const [ms, now, unit, num] of pairs){
    const r = kit.devRelativeTime(ms, now, tz);
    assert.equal(r.unit, unit, "单位不对：" + ms + " vs " + now);
    assert.equal(r.num, num, "个数不对：" + ms + " vs " + now);
  }
  // ⚠️ **「1 天前」必须是 1 天**（旧实现这里报「1 个月」—— 单点回归）
  assert.equal(kit.devRelativeTime(Date.UTC(2026, 0, 29), Date.UTC(2026, 0, 30), tz).unit, "day");
  assert.equal(kit.devRelativeTime(Date.UTC(2026, 0, 29), Date.UTC(2026, 0, 30), tz).num, 1);
  // ⚠️ 400 天前后都要是「1 年」
  assert.equal(kit.devRelativeTime(Date.UTC(1971, 2, 5), Date.UTC(1970, 0, 1), tz).unit, "year");
  assert.equal(kit.devRelativeTime(Date.UTC(1970, 0, 1), Date.UTC(1971, 2, 5), tz).unit, "year");
});

/* ---------------- 6.5 Cron（参照物：暴力逐分钟扫描） ---------------- */

test("Cron 解析：只支持 5 段 + 越界/反向区间/步长 0 一律报错", () => {
  assert.equal(kit.devCronParse("0 0 * * *").ok, true);
  assert.equal(kit.devCronParse("0 0 * *").ok, false);
  assert.equal(kit.devCronParse("0 0 * * * *").ok, false);
  assert.equal(kit.devCronParse("60 * * * *").ok, false);
  assert.equal(kit.devCronParse("* * * * 8").ok, false);
  assert.equal(kit.devCronParse("5-1 * * * *").ok, false);
  assert.equal(kit.devCronParse("*/0 * * * *").ok, false);
  assert.equal(kit.devCronParse("").ok, false);
  assert.equal(kit.devCronParse("0 0 13 * 5").domRestricted, true);
  assert.equal(kit.devCronParse("0 0 13 * 5").dowRestricted, true);
  assert.equal(kit.devCronParse("0 0 * * 5").domRestricted, false);
  assert.equal(kit.devCronParse("0 0 * * 5").dowRestricted, true);
});

/** 参照物：**暴力逐分钟扫描**（与实现的「按天枚举 + 位图」是完全不同的算法）。 */
function bruteCron(expr, fromMs, n, tz){
  const f = expr.split(/\s+/);
  const nums = function(spec, lo, hi){
    const out = [];
    for (const part of spec.split(",")){
      let body = part, step = 1;
      const sl = part.indexOf("/");
      if (sl >= 0){ body = part.slice(0, sl); step = Number(part.slice(sl + 1)); }
      let a, b;
      if (body === "*"){ a = lo; b = hi; }
      else if (body.indexOf("-") > 0){ const t = body.split("-"); a = Number(t[0]); b = Number(t[1]); }
      else { a = Number(body); b = (sl >= 0) ? hi : a; }
      for (let v = a; v <= b; v += step) out.push(v);
    }
    return out;
  };
  const mi = nums(f[0], 0, 59), hh = nums(f[1], 0, 23), dm = nums(f[2], 1, 31), mo = nums(f[3], 1, 12);
  const dw = nums(f[4], 0, 7).map(function(v){ return v === 7 ? 0 : v; });
  const domR = f[2] !== "*", dowR = f[4] !== "*";
  const res = [];
  const start = Math.floor(fromMs / 60000) * 60000 + 60000;
  const horizon = 366 * 4 * 86400000;         // 与实现同口径：4 年（2 月 29 日最长 4 年一次）
  let curDay = -1, M = 0, D = 0, W = 0;
  for (let t = start; res.length < n && t < start + horizon; t += 60000){
    const day = Math.floor((t + tz * 60000) / 86400000);    // ⚠️ **墙上日**（不是 UTC 日）
    if (day !== curDay){
      curDay = day;
      const w = new Date(t + tz * 60000);
      M = w.getUTCMonth() + 1; D = w.getUTCDate(); W = w.getUTCDay();
    }
    if (mo.indexOf(M) < 0) continue;
    const dOk = domR ? dm.indexOf(D) >= 0 : true;
    const wOk = dowR ? dw.indexOf(W) >= 0 : true;
    const okDay = (domR && dowR) ? (dOk || wOk) : (dOk && wOk);
    if (!okDay) continue;
    const w2 = new Date(t + tz * 60000);
    if (mi.indexOf(w2.getUTCMinutes()) < 0 || hh.indexOf(w2.getUTCHours()) < 0) continue;
    res.push(t);
  }
  return res;
}

test("Cron 下次运行 == **暴力逐分钟扫描**（8 个表达式 × 3 个时区）", () => {
  const crons = [
    ["0 0 * * *",       Date.UTC(2023, 10, 15, 10, 7, 0)],
    ["*/15 * * * *",    Date.UTC(2023, 10, 15, 10, 7, 0)],
    ["0 12 * * 1",      Date.UTC(2023, 10, 15,  0, 0, 0)],
    ["0 0 13 * 5",      Date.UTC(2023, 10, 15,  0, 0, 0)],
    ["30 2 1 * *",      Date.UTC(2023, 10, 15,  0, 0, 0)],
    ["0 9-18/3 * * 1-5", Date.UTC(2023, 10, 15, 0, 0, 0)],
    ["0 0 1 1 *",       Date.UTC(2023, 10, 15,  0, 0, 0)],
    ["*/7 */5 * * *",   Date.UTC(2023, 10, 15,  3, 4, 0)]
  ];
  for (const c of crons){
    for (const tz of [0, 480, -300]){
      const mine = kit.devCronNext(c[0], c[1], 3, { tzOffsetMinutes: tz });
      const ref = bruteCron(c[0], c[1], 3, tz);
      assert.deepEqual(mine.ok ? mine.times : [], ref,
                       "cron 不等于暴力扫描：" + c[0] + " tz=" + tz);
    }
  }
});

test("Cron：**日/周同时限定取「或」**（crontab 标准语义，能区分「或」与「且」两种实现）", () => {
  // 从 2023-12-01（周五）起：取「或」→ 12-08（周五）先命中；
  // 若误实现成「且」→ 会一直等到 12-13（周三）→ 这条断言会红。
  const r = kit.devCronNext("0 0 13 * 5", Date.UTC(2023, 11, 1, 0, 0, 0), 1, { tzOffsetMinutes: 0 });
  assert.equal(r.ok, true);
  assert.equal(r.times[0], Date.UTC(2023, 11, 8, 0, 0, 0));
  // 从 11-15（周三）起：下一个周五 11-17 先于 12-13 → 11-17
  const r2 = kit.devCronNext("0 0 13 * 5", Date.UTC(2023, 10, 15, 0, 0, 0), 1, { tzOffsetMinutes: 0 });
  assert.equal(r2.times[0], Date.UTC(2023, 10, 17, 0, 0, 0));
});

test("Cron：4 年内无匹配 → 如实报错 E_CRON_NONE（不返回空数组充数）", () => {
  const r = kit.devCronNext("0 0 30 2 *", Date.UTC(2023, 0, 1), 1, { tzOffsetMinutes: 0 });
  assert.equal(r.ok, false);
  assert.equal(r.err, "E_CRON_NONE");
  assert.equal(r.times.length, 0);
  // 2 月 29 日：4 年内一定有（2024-02-29）→ 不该报错
  const leap = kit.devCronNext("0 0 29 2 *", Date.UTC(2023, 0, 1), 1, { tzOffsetMinutes: 0 });
  assert.equal(leap.ok, true);
  assert.equal(leap.times[0], Date.UTC(2024, 1, 29, 0, 0, 0));
});

test("Cron：取 N 次 + 周 7 == 周日（都归一到 0）", () => {
  const r = kit.devCronNext("0 0 * * *", Date.UTC(2023, 10, 15, 0, 0, 0), 5, { tzOffsetMinutes: 0 });
  assert.equal(r.ok, true);
  assert.equal(r.times.length, 5);
  assert.equal(r.times[0], Date.UTC(2023, 10, 16, 0, 0, 0));
  const sunday = kit.devCronNext("0 0 * * 7", Date.UTC(2023, 10, 15, 0, 0, 0), 1, { tzOffsetMinutes: 0 });
  const sunday0 = kit.devCronNext("0 0 * * 0", Date.UTC(2023, 10, 15, 0, 0, 0), 1, { tzOffsetMinutes: 0 });
  assert.deepEqual(sunday.times, sunday0.times);
  assert.equal(sunday.times[0], Date.UTC(2023, 10, 19, 0, 0, 0));   // 2023-11-19 是周日
});

/* ---------------- 6.6 颜色 ---------------- */

test("颜色解析：#RGB / #RRGGBB / 无# / rgb() / hsl()；非法一律报错", () => {
  assert.equal(kit.devColorParse("#ff0000").hex, "#FF0000");
  assert.equal(kit.devColorParse("#f00").hex, "#FF0000");
  assert.equal(kit.devColorParse("00ff00").hex, "#00FF00");
  assert.equal(kit.devColorParse("rgb(255, 0, 0)").hex, "#FF0000");
  assert.equal(kit.devColorParse("hsl(0, 100%, 50%)").hex, "#FF0000");
  assert.equal(kit.devColorParse("rgb(0,0,0)").hsl[0], 0);
  assert.equal(kit.devColorParse("rgb(0,0,0)").hsl[1], 0);
  assert.equal(kit.devColorParse("rgb(0,0,0)").hsl[2], 0);
  assert.equal(kit.devColorParse("#ffffff").hsl[2], 100);
  assert.equal(kit.devColorParse("zzz").ok, false);
  assert.equal(kit.devColorParse("rgb(300,0,0)").ok, false);
  assert.equal(kit.devColorParse("hsl(0, 200%, 50%)").ok, false);
  assert.equal(kit.devColorParse("").ok, false);
});

test("颜色 HSL 往返（手算 6 色：红/绿/蓝/黄/品红/青/灰）", () => {
  assert.equal(kit.devColorParse("hsl(120, 100%, 50%)").hex, "#00FF00");
  assert.equal(kit.devColorParse("hsl(60, 100%, 50%)").hex, "#FFFF00");
  assert.equal(kit.devColorParse("hsl(300, 100%, 50%)").hex, "#FF00FF");
  assert.equal(kit.devColorParse("hsl(180, 100%, 50%)").hex, "#00FFFF");
  assert.equal(kit.devColorParse("hsl(0, 0%, 50%)").hex, "#808080");
  assert.equal(kit.devColorParse("hsl(240, 100%, 50%)").hex, "#0000FF");
});

test("颜色对色（色相 + 180°）：红 → 青", () => {
  assert.equal(kit.devColorComplement("#FF0000").hex, "#00FFFF");
  assert.equal(kit.devColorComplement("zzz").ok, false);
});

test("颜色 → Mard 色号：221 色**逐色匹配回自己**，delta 是真实 ΔE76", () => {
  assert.equal(kit.BEAD_PALETTE.length, 221);
  for (const p of kit.BEAD_PALETTE){
    const nb = kit.devColorNearestBead(p.hex);
    assert.equal(nb.ok, true, "色号匹配失败：" + p.id);
    assert.equal(nb.bead.id, p.id, "色号没有匹配回自己：" + p.id);
    assert.ok(nb.delta < 0.5, "ΔE76 偏大：" + p.id + " = " + nb.delta);
  }
  assert.equal(kit.devColorNearestBead("zzz").ok, false);
  // ⚠️ **delta 必须是真实 ΔE76，不是写死的 0** ——
  //   判据：**两个不同的非色卡色，delta 必须互不相同且都 > 0**
  //   （若 delta 被写死成 0 → 两个都相等 → 这条断言会红 ✓）
  const dA = kit.devColorNearestBead("#123456");
  const dB = kit.devColorNearestBead("#654321");
  assert.equal(dA.ok, true);
  assert.equal(dB.ok, true);
  assert.ok(dA.delta > 0, "色差写死 0 了（#123456 → " + dA.delta + "）");
  assert.ok(dB.delta > 0, "色差写死 0 了（#654321 → " + dB.delta + "）");
  assert.notEqual(dA.delta, dB.delta, "两个不同的颜色算出了同一个 ΔE76（= 色差没真算）");
});

/* ---------------- 二维码生成（二期第五批 · r46）---------------- */

/**
 * ⚠️ **期望值一律来自独立裁判**（nayuki/QR-Code-generator，MIT；裁判的 `boostecl` 已关掉
 *    —— 它默认会**偷偷升纠错等级**，与我方口径「选 L 就是 L」不一致），
 *    **不是本实现的输出** → 实现错了断言也跟着错 = 恒真的假绿。
 *
 * ⚠️ 裁判之外还有**两重独立确认**：
 *    ① **ISO/IEC 18004 官方容量表**（逐版容量 → 与编码器互相锁死）；
 *    ② **jsQR 端到端解码**（生成 → 扫出原文；开发期验，不进仓库）。
 */
const QR_REF = [
  { text: "A", label: "single-letter", ecc: "L", version: 1, size: 21, mask: 0 },
  { text: "HELLO WORLD", label: "ascii-11", ecc: "L", version: 1, size: 21, mask: 0 },
  { text: "中文测试", label: "cjk-12bytes", ecc: "L", version: 1, size: 21, mask: 6 },
  { text: "😀", label: "emoji-4bytes", ecc: "L", version: 1, size: 21, mask: 1 },
  { text: "j8", label: "ecc-M", ecc: "M", version: 1, size: 21, mask: 0 },
  { text: "A", label: "ecc-M-same-text", ecc: "M", version: 1, size: 21, mask: 4 },
  { text: "https://example.com/a?b=c", label: "url-25bytes", ecc: "L", version: 2, size: 25, mask: 6 },
  { text: "xxxxxxxxxxxxxxxxx", label: "cap-v1-L", ecc: "L", version: 1, size: 21, mask: 0 },
  { text: "xxxxxxxxxxxxxxxxxx", label: "cap-v2-L", ecc: "L", version: 2, size: 25, mask: 0 },
  { text: "xxxxxxxxxxxxxxxxxxxxxxxxxxxxx", label: "url-29bytes", ecc: "L", version: 2, size: 25, mask: 7 },
  { text: "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx", label: "cap-v6-M", ecc: "M", version: 6, size: 41, mask: 3 },
  { text: "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx", label: "cap-v10-L", ecc: "L", version: 10, size: 57, mask: 0 }
];

/** **整幅矩阵**（3 组 · 逐格比 —— 只比 version/size/mask 判据偏弱）。 */
const QR_MATRIX = [
  { text: "A", ecc: "L", rows: [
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
  ] },
  { text: "中文测试", ecc: "L", rows: [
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
  ] },
  { text: "😀", ecc: "L", rows: [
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
  ] }
];

test("二维码：与独立裁判逐格一致（" + QR_REF.length + " 组元数据 + " + QR_MATRIX.length + " 组整幅矩阵）", () => {
  for (const r of QR_REF){
    const q = kit.devQrEncode(r.text, { ecc: r.ecc });
    assert.equal(q.ok, true, r.label + " 编码失败：" + q.err);
    assert.equal(q.version, r.version, r.label + " 版本不符（裁判期望 " + r.version + "）");
    assert.equal(q.size, r.size, r.label + " 尺寸不符（裁判期望 " + r.size + "）");
    assert.equal(q.mask, r.mask, r.label + " 掩模不符（裁判期望 " + r.mask + "）");
    assert.equal(q.ecc, r.ecc, r.label + " 纠错等级被改动了");
    assert.equal(q.size, q.version * 4 + 17, r.label + " 尺寸公式 size = 版本×4+17 不成立");
  }
  for (const m of QR_MATRIX){
    const q = kit.devQrEncode(m.text, { ecc: m.ecc });
    assert.equal(q.ok, true, m.text.slice(0, 12) + " 编码失败");
    assert.equal(m.rows.length, q.size, m.text.slice(0, 12) + " 期望矩阵行数与尺寸不符");
    for (let y = 0; y < q.size; y++){
      assert.equal(m.rows[y].length, q.size, m.text.slice(0, 12) + " 第 " + y + " 行长度不符");
      for (let x = 0; x < q.size; x++){
        assert.equal(q.modules[y][x] ? 1 : 0, m.rows[y][x] === "1" ? 1 : 0,
          m.text.slice(0, 12) + " 第 " + y + " 行第 " + x + " 列与裁判不符");
      }
    }
  }
});

test("二维码：错误码守恒（空内容 / 超容量），且**不截断不偷换内容**", () => {
  const e1 = kit.devQrEncode("", { ecc: "L" });
  assert.equal(e1.ok, false, "空内容必须报错（返回半成品 = 界面说谎）");
  assert.equal(e1.err, "E_QR_EMPTY");
  const e2 = kit.devQrEncode(null, { ecc: "L" });
  assert.equal(e2.ok, false);
  assert.equal(e2.err, "E_QR_EMPTY", "null 也算空内容");
  // ⚠️ **超容量必须如实报错，绝不截断**（截断 = 扫出来是另一段话 = 界面说谎）
  const e3 = kit.devQrEncode("x".repeat(272), { ecc: "L" });
  assert.equal(e3.ok, false, "272 字节必须报错");
  assert.equal(e3.err, "E_QR_TOO_LONG");
  assert.equal(e3.modules, undefined, "失败时不得返回矩阵（界面会画出一张残缺的码）");
  // ⚠️ **两个等级的上限不同** → M 级更早报错（这张能区分「上限写死成一个数」）
  assert.equal(kit.devQrEncode("x".repeat(214), { ecc: "M" }).err, "E_QR_TOO_LONG",
    "M 级上限是 213 字节 → 214 字节必须报错（若与 L 同上限 → 上限表没生效）");
  assert.equal(kit.devQrEncode("x".repeat(213), { ecc: "M" }).ok, true, "M 级 213 字节应当成功");
});

test("二维码：**不偷偷升纠错等级**（选 L 就是 L；参考实现默认会升）", () => {
  const a = kit.devQrEncode("A", { ecc: "L" });
  const b = kit.devQrEncode("A", { ecc: "M" });
  assert.equal(a.ecc, "L", "选 L 出来的码必须是 L");
  assert.equal(b.ecc, "M", "选 M 出来的码必须是 M");
  assert.equal(kit.devQrEncode("A", {}).ecc, "L", "未指定等级时默认 L（口径固定）");
  assert.equal(kit.devQrEncode("A", { ecc: "Q" }).ecc, "L", "不支持的等级归一到 L（不许悄悄变 M）");
  // ⚠️ **判据必须能区分两种实现**：L 与 M 的码**内容不同**（掩模/格式位都变）
  assert.notDeepEqual(a.modules, b.modules, "L 与 M 算出了同一个矩阵（纠错等级没生效）");
});

test("二维码：容量登记表与编码器**互相锁死**（ISO/IEC 18004 官方表，逐版 20 组）", () => {
  for (const ecc of ["L", "M"]){
    const caps = kit.DEV_QR_CAPACITY[ecc];
    assert.ok(Array.isArray(caps), "容量表 " + ecc + " 必须存在");
    assert.equal(caps.length, kit.DEV_QR_MAX_VERSION + 1, "容量表必须登记到 v" + kit.DEV_QR_MAX_VERSION);
    for (let v = 1; v <= kit.DEV_QR_MAX_VERSION; v++){
      const cap = caps[v];
      const q = kit.devQrEncode("x".repeat(cap), { ecc: ecc });
      assert.equal(q.ok, true, ecc + " 第 " + v + " 版装 " + cap + " 字节应当成功");
      assert.equal(q.version, v,
        ecc + " 第 " + v + " 版登记 " + cap + " 字节 → 实得版本 " + q.version + "（容量表漂了 = 界面显示的上限是假的）");
      if (v < kit.DEV_QR_MAX_VERSION){
        const q2 = kit.devQrEncode("x".repeat(cap + 1), { ecc: ecc });
        assert.equal(q2.ok, true, ecc + " 第 " + v + " 版装 " + (cap + 1) + " 字节应当成功");
        assert.equal(q2.version, v + 1,
          ecc + " 容量边界必须卡在下一版：" + (cap + 1) + " 字节应落 v" + (v + 1) + "，实得 v" + q2.version);
      }
    }
  }
});

test("二维码：ISO/IEC 18004 的**结构规定**（定位图形 / 定时图形 / 固定深色模块）", () => {
  const q = kit.devQrEncode("A", { ecc: "L" });
  const m = q.modules;
  const at = (x, y) => (m[y][x] ? 1 : 0);
  // —— 定位图形：7×7（深色外环 + 浅色隔环 + 3×3 深色中心）——
  const finder = (ox, oy) => {
    for (let dy = 0; dy < 7; dy++){
      for (let dx = 0; dx < 7; dx++){
        const d = Math.max(Math.abs(dx - 3), Math.abs(dy - 3));
        const want = (d === 2) ? 0 : 1;
        if (at(ox + dx, oy + dy) !== want) return false;
      }
    }
    return true;
  };
  assert.ok(finder(0, 0), "左上定位图形结构不符");
  assert.ok(finder(q.size - 7, 0), "右上定位图形结构不符");
  assert.ok(finder(0, q.size - 7), "左下定位图形结构不符");
  // —— 定时图形：第 6 行 / 第 6 列黑白交替（两端被定位图形占掉，不在其中）——
  for (let i = 8; i <= q.size - 9; i++){
    assert.equal(at(i, 6), (i % 2 === 0 ? 1 : 0), "第 6 行第 " + i + " 列的定时图形不符");
    assert.equal(at(6, i), (i % 2 === 0 ? 1 : 0), "第 6 列第 " + i + " 行的定时图形不符");
  }
  // —— 固定深色模块 ——
  assert.equal(at(8, q.size - 8), 1, "固定深色模块 (8, size-8) 必须是深色");
});

test("二维码：布局几何 —— 模块宽**整数**、**装得下**、且是**能装下的最大整数**", () => {
  // ⚠️ **「最大整数」这条能同时抓住 ceil 与 round 的退化写法**：
  //   ceil → 装不下（span > stage）；round → 有时取到非最大整数（v10: round(300/65)=5 → 装不下）。
  for (let v = 1; v <= kit.DEV_QR_MAX_VERSION; v++){
    const size = v * 4 + 17;
    for (const stage of [300, 512, 640, 1024]){
      const lay = kit.devQrLayout(size, { stage: stage });
      assert.ok(lay.cell > 0, size + " 在 " + stage + " 上放不下");
      assert.ok(Number.isInteger(lay.cell), "模块宽必须是整数（缩成小数倍 → 边缘被插值 → 可能扫不出）：" + lay.cell);
      assert.ok(lay.span <= stage, "矩阵必须装得下台面：span=" + lay.span + " > stage=" + stage);
      assert.ok((lay.cell + 1) * lay.total > stage,
        "模块宽必须是能装下的最大整数：cell=" + lay.cell + "，但 " + lay.total + " × " + (lay.cell + 1) + " 装得下");
      assert.equal(lay.quiet, kit.DEV_QR_QUIET);
      assert.equal(lay.total, size + 2 * lay.quiet, "total 必须含两侧静默区");
      assert.ok(lay.off >= 0 && lay.off * 2 + lay.span <= stage, "居中余量算错了");
    }
  }
  // —— 导出布局：固定模块宽、不居中 ——
  const le = kit.devQrLayout(21, { cell: kit.DEV_QR_EXPORT_CELL });
  assert.equal(le.cell, kit.DEV_QR_EXPORT_CELL);
  assert.equal(le.off, 0, "导出布局不该有居中余量");
  assert.equal(le.span, (21 + 2 * kit.DEV_QR_QUIET) * kit.DEV_QR_EXPORT_CELL);
  // —— 静默区与导出模块宽的规格底线 ——
  assert.ok(kit.DEV_QR_QUIET >= 4, "静默区必须 ≥ 4 个模块（ISO/IEC 18004）：" + kit.DEV_QR_QUIET);
  assert.ok(kit.DEV_QR_EXPORT_CELL >= 10, "导出模块宽必须 ≥ 10px（印出来也扫得出）：" + kit.DEV_QR_EXPORT_CELL);
  // —— 边界：非法入参不得返回一个「看起来能用」的宽 ——
  assert.equal(kit.devQrLayout(0, { stage: 300 }).cell, 0);
  assert.equal(kit.devQrLayout(21, { stage: 0 }).cell, 0);
  assert.equal(kit.devQrLayout(21, { stage: 5 }).cell, 0, "台面太小 → 装不下 → 必须报 0（不能返回 1 然后画出台面）");
});

/* ============================================================================
 * r47 · 二期第六批：亲戚关系计算器（DoD 113）
 * -----------------------------------------------------------------------------
 * ⚠️ **期望值一律独立手算 / 三方交叉确认，不抄实现输出**：
 *   正向用 **web-chao/relationship（MIT，平铺表算法）**当裁判，
 *   再用 **cunyu1943/ToolBox（MIT，原子模型）**当第二独立源；
 *   ⚠️ **方言差异刻意不同**（本工具取通称：舅舅 / 姑姑 / 姨妈；
 *     裁判取排行式：大舅 / 大姑 / 大姨）→ 那几处不是缺陷。
 * ========================================================================== */

/** 取词条 id 对应的中文（i18n 的词表）。 */
function kinTerms(ids){
  const T = require("../i18n/index.js").ns("kit").kinship.terms;
  return ids.map(function(id){ return T[id]; });
}

test("亲戚：直系祖先 ——「外」标记挂在**母系环节**上（f,f,f=曾祖父 · f,m,f=曾外祖父 · m,f,f=外曾祖父 · m,m,f=外曾外祖父）", () => {
  const CASES = [
    [["f"],         "K.FATHER",  "爸爸"],
    [["m"],         "K.MOTHER",  "妈妈"],
    [["f","f"],     "K.ANC_FF", "爷爷"],
    [["f","m"],     "K.ANC_FM", "奶奶"],
    [["m","f"],     "K.ANC_MF", "外公"],
    [["m","m"],     "K.ANC_MM", "外婆"],
    [["f","f","f"], "K.ANC_FFF", "曾祖父"],
    [["f","f","m"], "K.ANC_FFM", "曾祖母"],
    [["f","m","f"], "K.ANC_FMF", "曾外祖父"],
    [["f","m","m"], "K.ANC_FMM", "曾外祖母"],
    [["m","f","f"], "K.ANC_MFF", "外曾祖父"],
    [["m","f","m"], "K.ANC_MFM", "外曾祖母"],
    [["m","m","f"], "K.ANC_MMF", "外曾外祖父"],
    [["m","m","m"], "K.ANC_MMM", "外曾外祖母"]
  ];
  for (const c of CASES){
    const r = kit.kinshipResolve(c[0], { mySex: 1 });
    assert.ok(r.ok, c[0].join("的") + " 必须算得出来，实得 err=" + r.err);
    assert.equal(r.termIds[0], c[1], c[0].join("的") + " 的词条 id 应为 " + c[1] + "，实得 " + r.termIds.join("/"));
    assert.equal(kinTerms(r.termIds)[0], c[2], c[0].join("的") + " 的中文应为「" + c[2] + "」");
  }
});

test("亲戚：**归并** —— 同一父母的兄弟姐妹共享父母（爸爸的哥哥的妈妈 = 奶奶，不是「伯奶奶」）", () => {
  const CASES = [
    [["f","ob","m"], "K.ANC_FM", "奶奶"],
    [["f","ob","f"], "K.ANC_FF", "爷爷"],
    [["f","os","m"], "K.ANC_FM", "奶奶"],
    [["m","ob","m"], "K.ANC_MM", "外婆"],
    [["m","ob","f"], "K.ANC_MF", "外公"],
    [["m","os","m"], "K.ANC_MM", "外婆"]
  ];
  for (const c of CASES){
    const r = kit.kinshipResolve(c[0], { mySex: 1 });
    assert.ok(r.ok, c[0].join("的") + " 必须算得出来");
    assert.equal(r.termIds[0], c[1], c[0].join("的") + " 必须归并成 " + c[1]);
    assert.equal(kinTerms(r.termIds)[0], c[2]);
  }
});

test("亲戚：旁系长辈 —— **通称优先**（伯父 / 叔叔 / 姑姑 / 舅舅 / 姨妈，不是「大姑 / 大舅 / 大姨」）", () => {
  const CASES = [
    [["f","ob"], ["K.PAT_UNCLE_E"],                  ["伯父"]],
    [["f","lb"], ["K.PAT_UNCLE_Y"],                  ["叔叔"]],
    [["f","xb"], ["K.PAT_UNCLE_E","K.PAT_UNCLE_Y"],  ["伯父","叔叔"]],
    [["f","os"], ["K.PAT_AUNT"],                     ["姑姑"]],
    [["f","ls"], ["K.PAT_AUNT"],                     ["姑姑"]],
    [["f","xs"], ["K.PAT_AUNT"],                     ["姑姑"]],
    [["m","ob"], ["K.JIU_UNCLE"],                    ["舅舅"]],
    [["m","lb"], ["K.JIU_UNCLE"],                    ["舅舅"]],
    [["m","xb"], ["K.JIU_UNCLE"],                    ["舅舅"]],
    [["m","os"], ["K.YI_AUNT"],                      ["姨妈"]],
    [["m","ls"], ["K.YI_AUNT"],                      ["姨妈"]],
    [["m","xs"], ["K.YI_AUNT"],                      ["姨妈"]]
  ];
  for (const c of CASES){
    const r = kit.kinshipResolve(c[0], { mySex: 1 });
    assert.ok(r.ok, c[0].join("的") + " 必须算得出来");
    assert.deepEqual(r.termIds, c[1], c[0].join("的") + " 的词条应为 " + c[1].join("/"));
    assert.deepEqual(kinTerms(r.termIds), c[2]);
  }
});

test("亲戚：旁系长辈的配偶 —— 伯母 / 婶婶 / 姑父 / 舅妈 / 姨父", () => {
  const CASES = [
    [["f","ob","w"], ["K.PAT_UNCLE_W_E"], ["伯母"]],
    [["f","lb","w"], ["K.PAT_UNCLE_W_Y"], ["婶婶"]],
    [["f","os","h"], ["K.GU_AUNT_H"],    ["姑父"]],
    [["m","ob","w"], ["K.JIU_UNCLE_W"],  ["舅妈"]],
    [["m","os","h"], ["K.YI_AUNT_H"],    ["姨父"]]
  ];
  for (const c of CASES){
    const r = kit.kinshipResolve(c[0], { mySex: 1 });
    assert.ok(r.ok, c[0].join("的") + " 必须算得出来");
    assert.deepEqual(r.termIds, c[1], c[0].join("的") + " 的词条应为 " + c[1].join("/"));
    assert.deepEqual(kinTerms(r.termIds), c[2]);
  }
});

test("亲戚：平辈 —— 兄弟姐妹（长幼未知 → **两个都列**，不许只挑一个）", () => {
  const CASES = [
    [["ob"], ["K.SIB_M_E"],                    ["哥哥"]],
    [["lb"], ["K.SIB_M_Y"],                    ["弟弟"]],
    [["os"], ["K.SIB_F_E"],                    ["姐姐"]],
    [["ls"], ["K.SIB_F_Y"],                    ["妹妹"]],
    [["xb"], ["K.SIB_M_E","K.SIB_M_Y"],        ["哥哥","弟弟"]],
    [["xs"], ["K.SIB_F_E","K.SIB_F_Y"],        ["姐姐","妹妹"]]
  ];
  for (const c of CASES){
    const r = kit.kinshipResolve(c[0], { mySex: 1 });
    assert.ok(r.ok);
    assert.deepEqual(r.termIds, c[1], c[0].join("的") + " 的词条应为 " + c[1].join("/"));
    assert.deepEqual(kinTerms(r.termIds), c[2]);
  }
});

test("亲戚：表兄弟姐妹 —— **堂 / 姑表 / 舅表 / 姨表必须分清**（分错就是叫错人）", () => {
  const CASES = [
    [["f","xb","s"], ["K.C_PAT_M_E","K.C_PAT_M_Y"],   ["堂哥","堂弟"]],
    [["f","xb","d"], ["K.C_PAT_F_E","K.C_PAT_F_Y"],   ["堂姐","堂妹"]],
    [["f","xs","s"], ["K.C_GU_M_E","K.C_GU_M_Y"],     ["姑表哥","姑表弟"]],
    [["f","xs","d"], ["K.C_GU_F_E","K.C_GU_F_Y"],     ["姑表姐","姑表妹"]],
    [["m","xb","s"], ["K.C_JIU_M_E","K.C_JIU_M_Y"],   ["舅表哥","舅表弟"]],
    [["m","xb","d"], ["K.C_JIU_F_E","K.C_JIU_F_Y"],   ["舅表姐","舅表妹"]],
    [["m","xs","s"], ["K.C_YI_M_E","K.C_YI_M_Y"],     ["姨表哥","姨表弟"]],
    [["m","xs","d"], ["K.C_YI_F_E","K.C_YI_F_Y"],     ["姨表姐","姨表妹"]]
  ];
  for (const c of CASES){
    const r = kit.kinshipResolve(c[0], { mySex: 1 });
    assert.ok(r.ok);
    assert.deepEqual(r.termIds, c[1], c[0].join("的") + " 的词条应为 " + c[1].join("/"));
    assert.deepEqual(kinTerms(r.termIds), c[2]);
  }
});

test("亲戚：晚辈 —— 侄 / 外甥 / 孙 / 外孙", () => {
  const CASES = [
    [["s"],       ["K.SON"],                  ["儿子"]],
    [["d"],       ["K.DAUGHTER"],             ["女儿"]],
    [["xb","s"],  ["K.NEPHEW"],               ["侄子"]],
    [["xb","d"],  ["K.NIECE"],                ["侄女"]],
    [["xs","s"],  ["K.MAT_NEPHEW"],           ["外甥"]],
    [["xs","d"],  ["K.MAT_NIECE"],            ["外甥女"]],
    [["s","s"],   ["K.GRANDSON"],             ["孙子"]],
    [["s","d"],   ["K.GRANDDAUGHTER"],        ["孙女"]],
    [["d","s"],   ["K.MAT_GRANDSON"],         ["外孙"]],
    [["d","d"],   ["K.MAT_GRANDDAUGHTER"],    ["外孙女"]]
  ];
  for (const c of CASES){
    const r = kit.kinshipResolve(c[0], { mySex: 1 });
    assert.ok(r.ok);
    assert.deepEqual(r.termIds, c[1], c[0].join("的") + " 的词条应为 " + c[1].join("/"));
    assert.deepEqual(kinTerms(r.termIds), c[2]);
  }
});

test("亲戚：姻亲 —— 配偶 / 公婆 / 岳父母 / 嫂子弟媳 / 姐夫妹夫 / 儿媳女婿", () => {
  const CASES = [
    [["h"],       ["K.HUSBAND"],              ["老公"]],
    [["w"],       ["K.WIFE"],                 ["老婆"]],
    [["h","f"],   ["K.FATHER_IN_LAW"],        ["公公"]],
    [["h","m"],   ["K.MOTHER_IN_LAW"],        ["婆婆"]],
    [["w","f"],   ["K.FATHER_IN_LAW_W"],      ["岳父"]],
    [["w","m"],   ["K.MOTHER_IN_LAW_W"],      ["岳母"]],
    [["xb","w"],  ["K.SIB_M_W_E","K.SIB_M_W_Y"], ["嫂子","弟媳"]],
    [["xs","h"],  ["K.SIB_F_H_E","K.SIB_F_H_Y"], ["姐夫","妹夫"]],
    [["s","w"],   ["K.DAUGHTER_IN_LAW"],      ["儿媳"]],
    [["d","h"],   ["K.SON_IN_LAW"],           ["女婿"]]
  ];
  for (const c of CASES){
    const r = kit.kinshipResolve(c[0], { mySex: 1 });
    assert.ok(r.ok);
    assert.deepEqual(r.termIds, c[1], c[0].join("的") + " 的词条应为 " + c[1].join("/"));
    assert.deepEqual(kinTerms(r.termIds), c[2]);
  }
});

test("亲戚：**反向**（他该叫我什么）—— 长幼未知时**两种读法的反向都要算**（只算主答案 = 漏解）", () => {
  const CASES = [
    [["f","ob"],     1, ["K.NEPHEW"],                  ["侄子"]],
    [["f","ob"],    -1, ["K.NEPHEW","K.NIECE"],         ["侄子","侄女"]],
    [["m","xb"],     1, ["K.MAT_NEPHEW"],              ["外甥"]],
    [["f","f"],      1, ["K.GRANDSON"],              ["孙子"]],
    [["f","f"],     -1, ["K.GRANDSON","K.GRANDDAUGHTER"], ["孙子","孙女"]],
    [["m","f"],      1, ["K.MAT_GRANDSON"],           ["外孙"]],
    [["m","f"],     -1, ["K.MAT_GRANDSON","K.MAT_GRANDDAUGHTER"], ["外孙","外孙女"]],
    [["ob"],         1, ["K.SIB_M_Y"],              ["弟弟"]],
    [["os"],         1, ["K.SIB_M_Y"],              ["弟弟"]],
    [["os"],         0, ["K.SIB_F_Y"],              ["妹妹"]],
    [["xb"],         1, ["K.SIB_M_Y","K.SIB_M_E"],  ["弟弟","哥哥"]],
    [["xs"],         1, ["K.SIB_M_Y","K.SIB_M_E"],  ["弟弟","哥哥"]],
    [["xs"],         0, ["K.SIB_F_Y","K.SIB_F_E"],  ["妹妹","姐姐"]],
    [["f","xb","s"], 1, ["K.C_PAT_M_Y","K.C_PAT_M_E"],  ["堂弟","堂哥"]],
    [["f","xs","s"], 1, ["K.C_GU_M_Y","K.C_GU_M_E"],    ["姑表弟","姑表哥"]],
    [["s"],          1, ["K.FATHER"],                  ["爸爸"]],
    [["d"],          0, ["K.MOTHER"],                   ["妈妈"]],
    [["h","f"],      1, ["K.DAUGHTER_IN_LAW"],          ["儿媳"]],
    [["w","f"],      1, ["K.SON_IN_LAW"],               ["女婿"]],
    [["xb","w"],     1, ["K.IW_SIB_M_E","K.IW_SIB_M_Y"], ["小叔子","大伯子"]],
    /* ⚠️ 侄子辈 / 外甥辈的反向：**长幼取自中间那代 + 性别维度必须收拢**
       （哥哥的儿子叫我叔叔、弟弟的儿子叫我伯父；我是女的 → 姑姑 / 姨妈）。
       少了任一条都会「多列一个不可能的那个」或「把性别维度整个丢掉」。 */
    [["ob","s"],     1, ["K.PAT_UNCLE_Y"],          ["叔叔"]],
    [["lb","s"],     1, ["K.PAT_UNCLE_E"],          ["伯父"]],
    [["xb","s"],     1, ["K.PAT_UNCLE_E","K.PAT_UNCLE_Y"], ["伯父","叔叔"]],
    [["ob","s"],     0, ["K.PAT_AUNT"],             ["姑姑"]],
    [["ob","s"],    -1, ["K.PAT_UNCLE_Y","K.PAT_AUNT"], ["叔叔","姑姑"]],
    [["os","s"],     1, ["K.JIU_UNCLE"],            ["舅舅"]],
    [["os","s"],     0, ["K.YI_AUNT"],              ["姨妈"]],
    [["os","s"],    -1, ["K.JIU_UNCLE","K.YI_AUNT"], ["舅舅","姨妈"]],
    /* ⚠️ **性别未知时，兄弟姐妹 / 表兄弟姐妹 / 姻亲的反向也要男女两档都列**
       （裁判实测：「兄弟」在性别未知时给「弟弟、妹妹、哥哥、姐姐」四档） */
    [["xb"],       -1, ["K.SIB_M_Y","K.SIB_F_Y","K.SIB_M_E","K.SIB_F_E"], ["弟弟","妹妹","哥哥","姐姐"]],
    [["ob"],       -1, ["K.SIB_M_Y","K.SIB_F_Y"], ["弟弟","妹妹"]],
    [["f","xb","s"],-1, ["K.C_PAT_M_Y","K.C_PAT_F_Y","K.C_PAT_M_E","K.C_PAT_F_E"], ["堂弟","堂妹","堂哥","堂姐"]],
    [["xb","w"],   -1, ["K.IW_SIB_M_E","K.IW_SIB_M_Y","K.IW_SIB_M_E_F","K.IW_SIB_M_Y_F"], ["小叔子","大伯子","小姑子","大姑子"]]
  ];
  for (const c of CASES){
    const r = kit.kinshipResolve(c[0], { mySex: c[1] });
    assert.ok(r.ok);
    assert.deepEqual(r.reverseIds, c[2], c[0].join("的") + " 的反向称呼应为 " + c[2].join("/"));
    assert.deepEqual(kinTerms(r.reverseIds), c[3]);
  }
});

test("亲戚：反向**不许多列一个不可能的那个**（长幼已定 → 只给一个；性别已定 → 只给该性别）", () => {
  /* 判据（r47 实测踩到的坑）：反向曾经把「伯父+叔叔」一起列出来 —— 但输入已经写明是「哥哥」，
     那就只能是「叔叔」。多列 = 界面给了个不可能的答案。
     ⚠️ **这条判据有区分力**：把 baseOrd 去掉 → 「叔叔」这条会红（不是恒真的假绿）。 */
  const bob = kit.kinshipResolve(["ob","s"], { mySex: 1 });
  assert.deepEqual(bob.reverseIds, ["K.PAT_UNCLE_Y"], "哥哥的儿子只可能叫我叔叔，不许再列伯父");
  const lia = kit.kinshipResolve(["lb","s"], { mySex: 1 });
  assert.deepEqual(lia.reverseIds, ["K.PAT_UNCLE_E"], "弟弟的儿子只可能叫我伯父，不许再列叔叔");
  /* 性别维度必须收拢：我是女的 → 侄子叫我姑姑、外甥叫我姨妈（不许给男的那档） */
  const fem = kit.kinshipResolve(["ob","s"], { mySex: 0 });
  assert.deepEqual(fem.reverseIds, ["K.PAT_AUNT"], "我是女的 → 侄子叫我姑姑，不许叫叔叔");
  const fem2 = kit.kinshipResolve(["os","s"], { mySex: 0 });
  assert.deepEqual(fem2.reverseIds, ["K.YI_AUNT"], "我是女的 → 外甥叫我姨妈，不许叫舅舅");
  /* 反过来：性别未知 → 两档都要列（不许只列一个 = 漏解） */
  const unk = kit.kinshipResolve(["ob","s"], { mySex: -1 });
  assert.deepEqual(unk.reverseIds, ["K.PAT_UNCLE_Y","K.PAT_AUNT"], "性别未知 → 叔叔/姑姑都要列");
});

test("亲戚：**算不了就如实说算不了**（四个错误码 + 深度上限 + 曾祖辈反向留空）", () => {
  assert.equal(kit.kinshipResolve(["f","x"], { mySex: 1 }).err, "E_KIN_ATOM");
  assert.equal(kit.kinshipResolve(["f","f","f","f","f"], { mySex: 1 }).err, "E_KIN_DEPTH");
  assert.equal(kit.kinshipResolve(["h","s"], { mySex: 1 }).err, "E_KIN_UNSUPPORTED");
  assert.equal(kit.kinshipResolve(123, { mySex: 1 }).err, "E_KIN_CHAIN");
  // ⚠️ **曾祖辈的反向本轮明确不做** → 必须如实留空（不许编一个）
  const g = kit.kinshipResolve(["f","f","f"], { mySex: 1 });
  assert.ok(g.ok, "曾祖父本身必须算得出来");
  assert.equal(g.reverseOk, false, "曾祖辈的反向必须标成「不支持」（reverseOk=false）");
  assert.equal(g.reverseIds.length, 0, "曾祖辈的反向必须留空（两份独立实现在「外」挂「曾」前还是后互相矛盾 → 不猜）");
  // ⚠️ **深度上限是规格的一部分**（不许偷偷放宽）
  assert.equal(kit.KIN_MAX_DEPTH, 4);
  // ⚠️ **4 段链 ≠ 4 层直系祖先**（r47 实测踩到）：
  //   「爸爸的爸爸的爸爸的爸爸」= 4 层直系祖先，但**词表只到曾祖辈**（3 层）→
  //   算得出 id `K.ANC_FFFF` 却没有对应的称呼 → 真机会渲染成**一片空白**（比报错更糟）→
  //   **必须如实报错 `E_KIN_UNSUPPORTED`**（不给空白）。
  assert.equal(kit.kinshipResolve(["f","f","f","f"], { mySex: 1 }).err, "E_KIN_UNSUPPORTED");
  //   而「4 段链」里**归并后仍 ≤3 段直系**的**必须**算得出来（f,ob,m,f → 归并成 3 段）
  const four = kit.kinshipResolve(["f","ob","m","f"], { mySex: 1 });
  assert.ok(four.ok, "4 段链（归并后 3 段直系）必须算得出来");
  assert.deepEqual(four.termIds, ["K.ANC_FMF"]);
  //   5 段仍超深度
  assert.equal(kit.kinshipResolve(["f","f","f","f","f"], { mySex: 1 }).err, "E_KIN_DEPTH");
});

test("亲戚：**空链与「兄弟姐妹的兄弟姐妹」必须仍算得出自己**（词表守卫不许把「空串」误判成「没有」）", () => {
  /* ⚠️ r47 实测踩过：判据写成「词条 id 在 KIN_ROLE_CHAINS 里**值为假**就算不了」→
     而「自己」（`K.SELF`）的规范链是**空串** → 空链与「兄弟姐妹的兄弟姐妹」被**误报成算不了**。
     ⚠️ 而且**原型侧跟着一起错 → 对拍照样绿**（这正是「对拍只保证两边一致，不保证两边都对」）。 */
  const e = kit.kinshipResolve([], { mySex: 1 });
  assert.ok(e.ok, "空链必须算得出「自己」（实得 " + JSON.stringify(e) + "）");
  assert.deepEqual(e.termIds, ["K.SELF"]);
  const x = kit.kinshipResolve(["xb","xb"], { mySex: 1 });
  assert.ok(x.ok, "兄弟姐妹的兄弟姐妹必须算得出（实得 " + JSON.stringify(x) + "）");
  assert.ok(x.termIds.indexOf("K.SELF") >= 0, "兄弟姐妹的兄弟姐妹里必须含「自己」");
});

test("亲戚：**长链不许被静默截断**（链必须被完整消费，否则如实报算不了）", () => {
  /* r47 实测踩到：分支只认 2~3 段，链更长时**只答前缀** ——
     「哥哥→儿子→父亲」被答成「侄子」（那是 2 段链的答案）→
     用户叠了三层，拿到的是两层的称呼 = **界面说谎**。
     ⚠️ 实测规模：修复前长度 3 的链里 **864/932 条**的结果等于其前缀结果。 */
  const TRUNC = [
    ["ob","s","f"], ["ob","d","f"], ["ob","s","m"], ["ob","d","m"], ["ob","s","s"],
    ["f","ob","s","f"], ["f","ob","s","m"], ["f","ob","w","f"],
    ["s","s","f"], ["s","s","m"], ["s","w","f"], ["h","f","f"], ["h","f","m"], ["ob","s","ob"]
  ];
  for (const c of TRUNC){
    const r = kit.kinshipResolve(c, { mySex: 1 });
    assert.equal(r.ok, false,
      "「" + c.join("的") + "」这种链**必须如实报算不了**，不许只答前缀（实得 " + JSON.stringify(r.termIds) + "）");
    assert.equal(r.err, "E_KIN_UNSUPPORTED", "「" + c.join("的") + "」的错误码必须是 E_KIN_UNSUPPORTED");
  }
  /* ⚠️ **穷举不变量**：任何可算的链，其结果都**不得等于某个真前缀的结果**（等于 = 被截断）。
     判据有区分力：把任一处的「链必须被完整消费」检查去掉 → 这条会红（不是恒真的假绿）。 */
  const ATOMS = Object.keys(kit.KIN_ATOMS);
  let checked = 0;
  for (let len = 2; len <= 4; len++){
    const total = Math.pow(ATOMS.length, len);
    for (let n = 0; n < total; n++){
      const chain = [];
      let rest = n;
      for (let i = 0; i < len; i++){ chain.push(ATOMS[rest % ATOMS.length]); rest = Math.floor(rest / ATOMS.length); }
      const full = kit.kinshipResolve(chain, { mySex: 1 });
      if (!full.ok) continue;
      checked++;
      for (let k = 1; k < chain.length; k++){
        const pre = kit.kinshipResolve(chain.slice(0, k), { mySex: 1 });
        if (!pre.ok) continue;
        assert.notDeepEqual(full.termIds, pre.termIds,
          "链「" + chain.join("的") + "」的结果与它的前缀「" + chain.slice(0, k).join("的") + "」完全相同 → 被静默截断");
      }
    }
  }
  assert.ok(checked > 100, "穷举到的可算链数必须够（否则这条断言是恒真的假绿），实际 " + checked);
});

test("亲戚：**算得出 id ≠ 算得出称呼** —— 任何链算出的词条都必须在词表里有词（否则页面渲染成空白）", () => {
  const K = require("../i18n/index.js").ns("kit").kinship;
  const ERRS = ["E_KIN_CHAIN","E_KIN_ATOM","E_KIN_DEPTH","E_KIN_UNSUPPORTED"];
  // 穷举：12 个原子，长度 1..4 的全部组合（12^4 = 20736 条，含各种非法组合）
  const ATOMS = Object.keys(kit.KIN_ATOMS);
  let checked = 0, blank = 0, badErr = 0;
  for (let len = 1; len <= 4; len++){
    const total = Math.pow(ATOMS.length, len);
    for (let n = 0; n < total; n++){
      const chain = [];
      let rest = n;
      for (let i = 0; i < len; i++){ chain.push(ATOMS[rest % ATOMS.length]); rest = Math.floor(rest / ATOMS.length); }
      for (const mySex of [1, 0, -1]){
        const r = kit.kinshipResolve(chain, { mySex: mySex });
        checked++;
        if (!r.ok){
          if (ERRS.indexOf(r.err) < 0){ badErr++; }
          continue;
        }
        // ⚠️ **核心不变量**：算出来的每一个词条 id 都必须在 i18n 词表里有词
        //    （不然页面按 id 取文案会拿到 undefined → **渲染成空白** = 界面说谎）
        for (const id of r.termIds.concat(r.reverseIds)){
          if (!K.terms[id]){ blank++; }
        }
      }
    }
  }
  assert.ok(checked > 20000, "穷举的链数必须够（否则这条断言是恒真的假绿），实际 " + checked);
  assert.equal(badErr, 0, "失败时只允许那四个错误码");
  assert.equal(blank, 0, "不得有任何词条 id 在 i18n 词表里查不到（= 页面会渲染成空白）");
});

test("亲戚：**词条 id 两端必须一一对应**（L1 的 KIN_ROLE_CHAINS ↔ i18n 的 terms）", () => {
  const K = require("../i18n/index.js").ns("kit").kinship;
  const ids = Object.keys(kit.KIN_ROLE_CHAINS);
  for (const id of ids){
    assert.ok(K.terms[id], "L1 的词条 id「" + id + "」在 i18n 的词表里必须有中文（漏了 → 那一项渲染成空白）");
  }
  for (const id of Object.keys(K.terms)){
    assert.ok(ids.indexOf(id) >= 0, "i18n 的词条「" + id + "」在 L1 里不存在（多出来 = 死数据 → 永远不显示）");
  }
  // ⚠️ **原子表也要对齐**（关系链文字靠它拼）
  for (const k of Object.keys(kit.KIN_ATOMS)){
    assert.ok(K.atoms[k], "原子「" + k + "」在 i18n 的 atoms 里必须有中文（漏了 → 关系链拼出空白）");
  }
  for (const k of Object.keys(K.atoms)){
    assert.ok(kit.KIN_ATOMS[k], "i18n 的原子「" + k + "」在 L1 里不存在（多出来 = 死数据）");
  }
  // ⚠️ **别名不得与正式词条撞名**（撞了 → 反查会命中两个 id → 结果打架）
  // ⚠️ **r47 变异闸实测修掉的「恒真的假绿」**：原判据是 `!K.terms[alias]` ——
  //   而 `terms` 是**以词条 id 为键**的表（`{"K.PAT_UNCLE_E":"伯父"}`），
  //   拿**中文别名**去查它**必然查不到** → **恒真 → 什么都抓不到**（M482 实测漏网）。
  //   → 口径改成：拿别名键去比 `terms` 的**中文**（`Object.values(terms)`）——
  //   这才是「撞名」的真实含义；**同一条断言因此从恒真变成有区分力**。
  const kin47TermTexts = new Set(Object.values(K.terms));
  for (const alias of Object.keys(K.aliases)){
    assert.ok(!kin47TermTexts.has(alias), "别名「" + alias + "」与正式词条撞名了");
    assert.ok(kit.KIN_ROLE_CHAINS[K.aliases[alias]], "别名「" + alias + "」指向的词条 id 在 L1 里不存在");
  }
});

test("亲戚：按称呼**反查**（词条 id → 关系链）必须走 L1 的 kinshipChainOfTerm", () => {
  // ⚠️ **反查的链必须能真的算回去**（反查出来的链跑不出结果 = 反查是坏的）
  const PAIRS = [
    ["K.PAT_UNCLE_E", "f,ob"],
    ["K.JIU_UNCLE",   "m,xb"],
    ["K.PAT_AUNT",    "f,xs"],
    ["K.C_PAT_M_E",   "f,xb,s"],
    ["K.NEPHEW",      "xb,s"],
    ["K.GRANDSON",    "s,s"],
    ["K.FATHER_IN_LAW", "h,f"]
  ];
  for (const p of PAIRS){
    const chainStr = kit.kinshipChainOfTerm(p[0]);
    assert.equal(chainStr, p[1], "词条 " + p[0] + " 的规范链应为 " + p[1] + "，实得 " + chainStr);
    const r = kit.kinshipResolve(chainStr, { mySex: 1 });
    assert.ok(r.ok, "反查出来的链「" + chainStr + "」必须算得回来");
    assert.equal(r.termIds[0], p[0], "反查出来的链必须回到原词条");
  }
  assert.equal(kit.kinshipChainOfTerm("K.NOPE"), "", "不存在的词条 id 必须给空串（不得给 undefined）");
});
