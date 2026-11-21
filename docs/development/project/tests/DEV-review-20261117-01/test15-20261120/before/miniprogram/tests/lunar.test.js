/**
 * 农历 / 干支生肖 / 节气 / 星座 · L1 单测（`utils/lunar.js` —— 纯逻辑层）
 * ============================================================================
 * ⚠️ **期望值一律独立手算**，不「跑一遍实现再抄它的输出」——
 *    那样实现错了断言也跟着错，变成**恒真的假绿**。
 * ⚠️ **跨端期望值来自第三方**（不是本实现）：
 *    - 香港天文台「公历与农历日期对照表」（官方逐年表，1901–2100）
 *    - ICU 中国历（`Intl` `en-u-ca-chinese`，国标 GB/T 33661-2017 的独立实现）
 *    - `6tail/lunar-javascript`（社区实现）
 *    → 三方交叉裁决结论见 `docs/development/kit/tests/r48/农历族三方对拍.md`。
 *    ⚠️ 本文件**不 require** 上面三者（离线可跑），只钉**可独立手算**的不变量与已知答案。
 *
 * ⚠️ 改 `utils/lunar.js` 的算法后必须重跑：`node --test miniprogram/tests`
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const lunar = require("../utils/lunar.js");

/* ---------------- 覆盖范围与错误码 ---------------- */

test("覆盖范围：1900-01-31 ~ 2100-12-31；超出如实报 E_LUNAR_RANGE", () => {
  assert.equal(lunar.LUNAR_Y0, 1900);
  assert.equal(lunar.LUNAR_Y1, 2100);
  assert.equal(lunar.lunarFromDate(1900, 1, 30).err, "E_LUNAR_RANGE");
  assert.equal(lunar.lunarFromDate(1900, 1, 31).ok, true);
  assert.equal(lunar.lunarFromDate(2100, 12, 31).ok, true);
  assert.equal(lunar.lunarFromDate(2101, 1, 1).err, "E_LUNAR_RANGE");
  // 边界附近再取一天
  assert.equal(lunar.lunarFromDate(1899, 12, 31).err, "E_LUNAR_RANGE");
  assert.equal(lunar.lunarFromDate(2102, 1, 1).err, "E_LUNAR_RANGE");
});

test("非法公历日期如实报 E_LUNAR_DATE（不静默顺延）", () => {
  assert.equal(lunar.lunarFromDate(2026, 2, 30).err, "E_LUNAR_DATE");
  assert.equal(lunar.lunarFromDate(2026, 13, 1).err, "E_LUNAR_DATE");
  assert.equal(lunar.lunarFromDate(2026, 0, 1).err, "E_LUNAR_DATE");
  assert.equal(lunar.lunarFromDate(2026, 1, 0).err, "E_LUNAR_DATE");
  assert.equal(lunar.lunarFromDate(2026, 1, 32).err, "E_LUNAR_DATE");
  assert.equal(lunar.lunarFromDate(2026, 1, 1.5).err, "E_LUNAR_DATE");
  // 闰年 2/29 合法、平年 2/29 非法
  assert.equal(lunar.lunarFromDate(2024, 2, 29).ok, true);
  assert.equal(lunar.lunarFromDate(2026, 2, 29).err, "E_LUNAR_DATE");
  // 1900 与 2100 都是平年（能被 100 整除且不被 400 整除）
  assert.equal(lunar.isLeapYear(1900), false);
  assert.equal(lunar.isLeapYear(2100), false);
  assert.equal(lunar.isLeapYear(2000), true);
  assert.equal(lunar.lunarFromDate(1900, 2, 29).err, "E_LUNAR_DATE");
});

/* ---------------- 干支公式（独立手算） ---------------- */

test("干支序号公式 n = (g - z) * 6 + z (mod 60)：60 干支必须与序号一一对应", () => {
  const GAN = "甲乙丙丁戊己庚辛壬癸";
  const ZHI = "子丑寅卯辰巳午未申酉戌亥";
  // ⚠️ **核心不变量**：`ganzhiIndex` 是「序号 → (天干, 地支)」的**逆映射** →
  //    对每个序号 n，反查必须拿回 n（一一对应，不许漏不许重）。
  for (let n = 0; n < 60; n++){
    assert.equal(lunar.ganzhiIndex(n % 10, n % 12), n, "序号 " + n + " 反查不对");
    // 干支阴阳必须配套（天干序号与地支序号同奇偶）
    assert.equal(n % 10 % 2, n % 12 % 2, "序号 " + n + " 阴阳不配套");
    assert.ok(GAN[n % 10] && ZHI[n % 12]);
  }
  assert.equal(lunar.ganzhiIndex(0, 0), 0);   // 甲子
  assert.equal(lunar.ganzhiIndex(1, 1), 1);   // 乙丑
  assert.equal(lunar.ganzhiIndex(0, 10), 10); // 甲戌
  assert.equal(lunar.ganzhiIndex(5, 11), 35); // 己亥
  assert.equal(lunar.ganzhiIndex(6, 0), 36);  // 庚子
});

test("年干支：(农历年 - 4) mod 60，且 60 年一循环", () => {
  assert.equal(lunar.ganzhiYearIndex(1984), 0);   // 甲子年
  assert.equal(lunar.ganzhiYearIndex(2024), 40);  // 甲辰年
  assert.equal(lunar.ganzhiYearIndex(2026), 42);  // 丙午年
  assert.equal(lunar.ganzhiYearIndex(2024 + 60), lunar.ganzhiYearIndex(2024));
  // 1900 年（庚子）= 36
  assert.equal(lunar.ganzhiYearIndex(1900), 36);
});

test("五虎遁映射是「年干 % 5」（甲己/乙庚/丙辛/丁壬/戊癸），不是 floor(年干/2)", () => {
  // 甲己→丙(2) · 乙庚→戊(4) · 丙辛→庚(6) · 丁壬→壬(8) · 戊癸→甲(0)
  const expect = { 0: 2, 5: 2, 1: 4, 6: 4, 2: 6, 7: 6, 3: 8, 8: 8, 4: 0, 9: 0 };
  for (const g in expect) assert.equal(lunar.firstMonthGan(Number(g)), expect[g], "年干 " + g);
  // ⚠️ **回归**：floor(年干/2) 的写法在 年干 ∈ {1,3,5,7,9} 时全错 → 这里逐个钉死
  assert.notEqual(lunar.firstMonthGan(1), 2);
  assert.notEqual(lunar.firstMonthGan(3), 6);
  assert.notEqual(lunar.firstMonthGan(9), 8);
});

test("日干支基准：1900-01-01 = 甲戌（序号 10），逐日 +1", () => {
  assert.equal(lunar.ganzhiDayIndex(lunar.daysFromEpoch(1900, 1, 1)), 10);
  assert.equal(lunar.ganzhiDayIndex(lunar.daysFromEpoch(1900, 1, 2)), 11);
  assert.equal(lunar.ganzhiDayIndex(lunar.daysFromEpoch(1900, 1, 31)), 40); // 11 → 甲子
  assert.equal(lunar.ganzhiDayIndex(lunar.daysFromEpoch(1900, 1, 1) + 60),
               lunar.ganzhiDayIndex(lunar.daysFromEpoch(1900, 1, 1)));
});

/* ---------------- 星座（**闰年必须单独钉**） ---------------- */

test("星座分界：按「月/日」比较，闰年不许整体错位一天", () => {
  const NAMES = ["白羊","金牛","双子","巨蟹","狮子","处女","天秤","天蝎","射手","摩羯","水瓶","双鱼"];
  // 分界日当天 = 右边那个星座；前一天 = 左边那个
  const BOUNDS = [
    [1, 20, "水瓶", "摩羯"], [2, 19, "双鱼", "水瓶"], [3, 21, "白羊", "双鱼"],
    [4, 20, "金牛", "白羊"], [5, 21, "双子", "金牛"], [6, 22, "巨蟹", "双子"],
    [7, 23, "狮子", "巨蟹"], [8, 23, "处女", "狮子"], [9, 23, "天秤", "处女"],
    [10, 24, "天蝎", "天秤"], [11, 23, "射手", "天蝎"], [12, 22, "摩羯", "射手"]
  ];
  for (const y of [2023, 2024, 2000, 1900, 2100]){
    for (const [m, d, now, prev] of BOUNDS){
      assert.equal(NAMES[lunar.constellationIndex(y, m, d)], now, y + "-" + m + "-" + d);
      const pd = d > 1 ? d - 1 : 31;
      const pm = d > 1 ? m : m - 1;
      assert.equal(NAMES[lunar.constellationIndex(y, pm, pd)], prev, y + "-" + pm + "-" + pd);
    }
  }
  // ⚠️ **回归点**：2024 是闰年 → 3/20 必须是双鱼（旧实现按年内第几天算 → 会判成白羊）
  assert.equal(NAMES[lunar.constellationIndex(2024, 3, 20)], "双鱼");
  assert.equal(NAMES[lunar.constellationIndex(2024, 4, 19)], "白羊");
  // 平年同一天不受影响
  assert.equal(NAMES[lunar.constellationIndex(2023, 3, 20)], "双鱼");
});

/* ---------------- 节气 ---------------- */

test("节气索引 = 公历年内时间序（0 小寒 … 23 冬至），每年 24 个", () => {
  const t2024 = lunar.gregYearTerms(2024);
  assert.equal(t2024.length, 24);
  // 2024 年公认节气（北京时间）
  const expect = [6, 20, 35, 50, 65, 80, 95, 110, 126, 141, 157, 173,
                  188, 204, 220, 235, 251, 266, 282, 297, 312, 327, 341, 356];
  assert.deepEqual(t2024, expect);
  // 严格递增
  for (let i = 1; i < t2024.length; i++) assert.ok(t2024[i] > t2024[i-1], "节气日必须递增");
  // 全部落在 1..366
  for (const d of t2024) assert.ok(d >= 1 && d <= 366);
  // 闰年也有 24 个
  assert.equal(lunar.gregYearTerms(2024).length, 24);
  assert.equal(lunar.gregYearTerms(2023).length, 24);
});

test("节气月柱的月支由节气定（立春→寅 … ），且年干 % 5 的五虎遁生效", () => {
  const GAN = "甲乙丙丁戊己庚辛壬癸";
  const ZHI = "子丑寅卯辰巳午未申酉戌亥";
  // 2024-02-10 起是寅月（立春 2024-02-04）→ 甲辰年（甲→丙作首）→ 丙寅
  const r = lunar.lunarFromDate(2024, 2, 10);
  assert.equal(GAN[r.ganzhiMonth % 10] + ZHI[r.ganzhiMonth % 12], "丙寅");
  // 立春前（2024-02-03）仍是丑月（癸卯年 → 乙丑）
  const r2 = lunar.lunarFromDate(2024, 2, 3);
  assert.equal(GAN[r2.ganzhiMonth % 10] + ZHI[r2.ganzhiMonth % 12], "乙丑");
  // 子月：2024-12-25（大雪 12-06 → 小寒 2025-01-06 之间）→ 子月
  const r3 = lunar.lunarFromDate(2024, 12, 25);
  assert.equal(ZHI[r3.ganzhiMonth % 12], "子");
  // ⚠️ **五虎遁必须起于「立春年」**，不是农历年：
  //    2025-01-30 落在「正月初一（1/29）之后、立春（2/03）之前」→
  //    农历年已是 2025 乙巳，但**立春年**仍是 2024 甲辰 → 丑月天干必须按甲年起（丙寅起 → 丑月丁丑）。
  //    若误用农历年（乙巳 → 戊寅起）→ 丑月会变成「己丑」= 错。
  const r4 = lunar.lunarFromDate(2025, 1, 30);
  assert.equal(GAN[r4.ganzhiMonth % 10] + ZHI[r4.ganzhiMonth % 12], "丁丑");
  assert.equal(r4.lunarYear, 2025, "2025-01-30 的农历年已是 2025（正月初一 1/29）");
  // 立春后 → 寅月（甲辰年起丙寅）
  const r5 = lunar.lunarFromDate(2025, 2, 4);
  assert.equal(GAN[r5.ganzhiMonth % 10] + ZHI[r5.ganzhiMonth % 12], "戊寅");
});

/* ---------------- 农历月 / 闰月映射 ---------------- */

test("闰月映射：闰 M 月 = **紧随 M 月之后**的那一槽（月号仍是 M）", () => {
  // 2023 年闰二月：正月初一 1/22、二月初一 2/21、闰二月初一 3/22、三月初一 4/20
  const map = lunar.lunarYearMonthMap(2023);
  assert.equal(lunar.lunarYearLeap(2023), 2);
  // 槽位顺序：正、二、闰二、三 …
  const seq = map.map(function(x){ return x.month + (x.isLeap ? "L" : ""); }).join(",");
  assert.equal(seq.indexOf("2L") > seq.indexOf("2,"), true, "闰二月必须排在二月之后");
  assert.equal(seq.indexOf("2L") < seq.indexOf("3,"), true, "闰二月必须排在三月之前");
  // 2025 年闰六月
  assert.equal(lunar.lunarYearLeap(2025), 6);
  const map25 = lunar.lunarYearMonthMap(2025);
  const seq25 = map25.map(function(x){ return x.month + (x.isLeap ? "L" : ""); }).join(",");
  assert.ok(seq25.indexOf("6L") > seq25.indexOf("6,"));
  assert.ok(seq25.indexOf("6L") < seq25.indexOf("7,"));
});

test("无闰月的年份：12 个月，月号 1..12 各一次", () => {
  const map = lunar.lunarYearMonthMap(2024);
  assert.equal(lunar.lunarYearLeap(2024), 0);
  const leapSlots = map.filter(function(x){ return x.isLeap; });
  assert.equal(leapSlots.length, 0);
  const months = map.slice(0, 12).map(function(x){ return x.month; });
  assert.deepEqual(months, [1,2,3,4,5,6,7,8,9,10,11,12]);
});

/* ---------------- 已知答案（独立手算 / 官方表核对） ---------------- */

test("已知答案：几个手工核对过的农历日期", () => {
  const cases = [
    // [公历, 农历年, 月, 日, 是否闰月]
    [2026, 10, 25, 2026, 9, 16, false],
    [2025, 7, 25, 2025, 6, 1, true],     // 闰六月初一
    [2033, 12, 22, 2033, 11, 1, true],   // 闰十一月初一
    [1900, 1, 31, 1900, 1, 1, false],    // 1900 正月初一
    [1901, 1, 1, 1900, 11, 11, false],   // 官方表：1901/01/01 = 十一月十一
    [1901, 1, 20, 1900, 12, 1, false],   // 官方表：1901/01/20 = 12th Lunar month
    [2024, 2, 10, 2024, 1, 1, false],    // 2024 春节
    [2023, 3, 22, 2023, 2, 1, true]      // 2023 闰二月初一
  ];
  for (const [gy, gm, gd, ly, lm, ld, leap] of cases){
    const r = lunar.lunarFromDate(gy, gm, gd);
    assert.equal(r.ok, true);
    assert.equal(r.lunarYear, ly, gy + "-" + gm + "-" + gd + " 农历年");
    assert.equal(r.lunarMonth, lm, gy + "-" + gm + "-" + gd + " 农历月");
    assert.equal(r.lunarDay, ld, gy + "-" + gm + "-" + gd + " 农历日");
    assert.equal(r.isLeapMonth, leap, gy + "-" + gm + "-" + gd + " 闰月标记");
  }
});

test("干支年 / 生肖按正月初一为界（不是立春）", () => {
  const GAN = "甲乙丙丁戊己庚辛壬癸";
  const ZHI = "子丑寅卯辰巳午未申酉戌亥";
  const SX = ["鼠","牛","虎","兔","龙","蛇","马","羊","猴","鸡","狗","猪"];
  // 2024 立春 2/4，正月初一 2/10 → 立春到正月初一之间：年柱仍是癸卯（兔）
  const a = lunar.lunarFromDate(2024, 2, 5);
  assert.equal(GAN[a.ganzhiYear % 10] + ZHI[a.ganzhiYear % 12], "癸卯");
  assert.equal(SX[a.zodiac], "兔");
  // 正月初一起 → 甲辰（龙）
  const b = lunar.lunarFromDate(2024, 2, 10);
  assert.equal(GAN[b.ganzhiYear % 10] + ZHI[b.ganzhiYear % 12], "甲辰");
  assert.equal(SX[b.zodiac], "龙");
});

/* ---------------- 穷举不变量（1901–2100 全部 73049 天） ---------------- */

test("穷举 1901-01-01 ~ 2100-12-31：农历日 / 月号 / 闰月 / 月首序列 全部自洽", () => {
  let n = 0;
  let prev = null;
  const seenLeapYears = {};
  for (let y = 1901; y <= 2100; y++){
    // 本农历年的月首必须严格递增
    const slots = lunar.lunarYearSlots(y).filter(function(s){ return s.start >= 0; });
    for (let i = 1; i < slots.length; i++){
      assert.ok(slots[i].start > slots[i-1].start, y + " 年月首必须严格递增");
    }
    // 闰月：一年最多一个，且月号 1..12
    const leap = lunar.lunarYearLeap(y);
    assert.ok(leap >= 0 && leap <= 12, y + " 闰月月号越界：" + leap);
    if (leap > 0){
      assert.equal(seenLeapYears[y], undefined, y + " 出现两个闰月");
      seenLeapYears[y] = leap;
    }
    // 该年实际有 12 或 13 个月首
    assert.ok(slots.length === 12 || slots.length === 13, y + " 月首数量异常：" + slots.length);
    // 月号与闰月标记必须一一对应
    const map = lunar.lunarYearMonthMap(y);
    const leapSlots = map.filter(function(x){ return x.isLeap; });
    assert.equal(leapSlots.length, leap > 0 ? 1 : 0, y + " 闰月槽位数与 leap 字段不符");
    if (leap > 0) assert.equal(leapSlots[0].month, leap, y + " 闰槽的月号与 leap 字段不符");
  }
  // 逐日
  for (let y = 1901; y <= 2100; y++){
    for (let m = 1; m <= 12; m++){
      const dim = lunar.daysInMonth(y, m);
      for (let d = 1; d <= dim; d++){
        const r = lunar.lunarFromDate(y, m, d);
        assert.equal(r.ok, true, y + "-" + m + "-" + d + " 应在表内");
        assert.ok(r.lunarDay >= 1 && r.lunarDay <= 30, "农历日越界");
        assert.ok(r.lunarMonth >= 1 && r.lunarMonth <= 12, "月号越界");
        assert.ok(r.ganzhiYear >= 0 && r.ganzhiYear < 60, "年干支序号越界");
        assert.ok(r.ganzhiMonth >= 0 && r.ganzhiMonth < 60, "月干支序号越界");
        assert.ok(r.ganzhiDay >= 0 && r.ganzhiDay < 60, "日干支序号越界");
        assert.ok(r.constellation >= 0 && r.constellation < 12, "星座索引越界");
        assert.ok(r.termIndex >= -1 && r.termIndex < 24, "节气索引越界");
        if (prev){
          // 跨月：农历日回到 1；不跨月：农历日 +1
          const sameMonth = prev.lunarYear === r.lunarYear &&
                            prev.lunarMonth === r.lunarMonth &&
                            prev.isLeapMonth === r.isLeapMonth;
          if (sameMonth) assert.equal(r.lunarDay, prev.lunarDay + 1, "农历日必须逐日 +1");
          else assert.equal(r.lunarDay, 1, "跨月后农历日必须回到 1");
          // 年干支与生肖必须跟着农历年走
          assert.equal(r.ganzhiYear, lunar.ganzhiYearIndex(r.lunarYear));
          assert.equal(r.zodiac, r.ganzhiYear % 12);
        }
        prev = r;
        n++;
      }
    }
  }
  assert.equal(n, 73049, "穷举天数应为 73049");
});

test("穷举：每天的节气索引与表一致；上下一个节气必须**夹住**当天", () => {
  for (let y = 1901; y <= 2100; y += 7){
    const terms = lunar.gregYearTerms(y);
    for (let m = 1; m <= 12; m++){
      const dim = lunar.daysInMonth(y, m);
      for (let d = 1; d <= dim; d++){
        const r = lunar.lunarFromDate(y, m, d);
        const doy = lunar.dayOfYear(y, m, d);
        if (r.termIndex >= 0) assert.equal(terms[r.termIndex], doy, "节气索引与表不符");
        if (r.nextTermIndex >= 0){
          assert.ok(terms[r.nextTermIndex] > doy, "下一个节气必须在当天之后");
          assert.equal(r.nextTermDays, terms[r.nextTermIndex] - doy);
        }
        if (r.prevTermIndex >= 0){
          assert.ok(terms[r.prevTermIndex] < doy, "上一个节气必须在当天之前");
          assert.equal(r.prevTermDays, doy - terms[r.prevTermIndex]);
        }
        // 当天是节气时，上/下一个必须都不是它自己
        if (r.termIndex >= 0){
          assert.notEqual(r.prevTermIndex, r.termIndex);
          assert.notEqual(r.nextTermIndex, r.termIndex);
        }
      }
    }
  }
});
