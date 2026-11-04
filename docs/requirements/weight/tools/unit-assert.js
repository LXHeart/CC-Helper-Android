/**
 * 从 prototype.html 里**原样抽取**单位换算与统计算法，在 node 里跑断言。
 * ============================================================================
 * **为什么要有这个文件**（沿用 `docs/requirements/todo/tools/date-assert.js` 的同款做法）：
 *   - 原型里的换算与统计是**规格的一部分**（主文档 §6.1 / §6.5），
 *     它们一旦写错，界面上的数字会「看着很合理」→ **假绿**。
 *   - 抽取原型源码来跑，等于**用一份实现同时驱动界面与验收**，
 *     避免「文档写一套、原型写一套」。
 *
 * ⚠️ **抽取方式**：按**大括号配平**扫描函数体（不是正则 `[^}]*`）——
 *   函数体里有嵌套花括号时，正则会在第一个 `}` 处截断 → 抽到残缺代码。
 *
 * ⚠️ **口径**：断言里的期望值是**独立手算**的，不是「跑一遍原型再抄它的输出」——
 *   后者会把「实现错了」变成「断言跟着错」（恒真的假绿）。
 */
"use strict";
const fs = require("fs");
const path = require("path");

/**
 * ⚠️ **D-188（2026-11-04）· 抽取源改道**：
 *   瘦了么模块原型 `docs/requirements/weight/prototypes/prototype.html` 已**并入整合原型并 `git rm`**
 *   → 抽取源改为**仓库根的整合原型** `prototype/index.html`（循 `tools/selfcheck.js:8698` 先例）。
 *   ⚠️ **为什么这条能「整文件匹配」而不必切模块段**（与待办那条的处置**不同**，逐条判过的）：
 *     本脚本抽取的 11 个目标（`UNIT_TO_G` / `MIN_G` / `MAX_G` / `toGrams` / `fromGrams` /
 *     `roundToTenth` / `inRange` / `calcMa` / `calcDelta` / `calcIntervalChange` / `calcBmi`）
 *     **全是瘦了么模块独有的标识符** → 实测在整合原型里**各只出现 1 次**
 *     → 首个命中必然是瘦了么自己的实现 → **改道后语义不变**，无须切段。
 *     （待办那条不满足该条件：它的日期函数与主原型 L1 同名 → D-188 统一改名且跨模块重名 → 必须切段。）
 */
const ROOT = path.join(__dirname, "..", "..", "..", "..");   // docs/requirements/<mod>/tools → 仓库根
const FILE = path.join(ROOT, "prototype", "index.html");
const src = fs.readFileSync(FILE, "utf8");

/** 按大括号配平抽取 `function NAME(...) { ... }`。 */
function grabFn(name){
  const start = src.indexOf("function " + name + "(");
  if (start < 0) throw new Error("抽不到函数: " + name);
  const bodyStart = src.indexOf("{", src.indexOf(")", start));
  let depth = 0, i = bodyStart;
  for (; i < src.length; i++){
    if (src[i] === "{") depth++;
    else if (src[i] === "}"){ depth--; if (depth === 0){ i++; break; } }
  }
  if (depth !== 0) throw new Error("函数 " + name + " 的花括号没配平");
  return src.slice(start, i);
}

/** 抽一个顶层 const（形如 `const NAME = { ... };` 或 `const NAME = ... ;`）。 */
function grabConst(name){
  const start = src.indexOf("const " + name + " ");
  if (start < 0) throw new Error("抽不到常量: " + name);
  const eq = src.indexOf("=", start);
  const bodyStart = src.indexOf("{", eq);
  let end;
  if (bodyStart >= 0 && bodyStart < src.indexOf("\n", eq)){
    let depth = 0, i = bodyStart;
    for (; i < src.length; i++){
      if (src[i] === "{") depth++;
      else if (src[i] === "}"){ depth--; if (depth === 0){ i++; break; } }
    }
    end = src.indexOf(";", i);
  }else{
    end = src.indexOf(";", eq);
  }
  if (end < 0) throw new Error("常量 " + name + " 的结尾找不到");
  return src.slice(start, end + 1);
}

const CODE = [
  grabConst("UNIT_TO_G"),
  grabConst("MIN_G"),
  grabConst("MAX_G"),
  grabFn("toGrams"),
  grabFn("fromGrams"),
  grabFn("roundToTenth"),
  grabFn("inRange"),
  grabFn("calcMa"),
  grabFn("calcDelta"),
  grabFn("calcIntervalChange"),
  grabFn("calcBmi"),
].join("\n");

const M = new Function(CODE + "\nreturn { UNIT_TO_G, toGrams, fromGrams, roundToTenth, inRange, calcMa, calcDelta, calcIntervalChange, calcBmi };")();

/** 造一条记录（只保留统计用到的字段）。 */
const rec = (weightG, date, createdAt) => ({ weightG: weightG, date: date || "2026-10-25", createdAt: createdAt || "2026-10-25T08:00:00.000Z" });

let pass = 0, fail = 0;
function eq(actual, expected, label){
  if (JSON.stringify(actual) === JSON.stringify(expected)){ pass++; console.log("  ✓ " + label + " → " + JSON.stringify(actual)); }
  else { fail++; console.log("  ✗ " + label + " → 实际 " + JSON.stringify(actual) + " / 期望 " + JSON.stringify(expected)); }
}
function ok(cond, label, detail){
  if (cond){ pass++; console.log("  ✓ " + label + (detail ? " → " + detail : "")); }
  else { fail++; console.log("  ✗ " + label + (detail ? " → " + detail : "")); }
}

console.log("抽取自: " + FILE + "\n");

/* ---------------------------------------------------------------------------
 * 一、单位换算（主文档 §6.1 B1.3）
 * ------------------------------------------------------------------------- */
console.log("【单位 → 整数克】（存储基准 = 千克，禁浮点）");
eq(M.toGrams(67.5, "kg"), 67500, "67.5 公斤 → 67500 克");
eq(M.toGrams(135, "jin"), 67500, "135 斤 → 67500 克（1 斤 = 500 克，精确）");
eq(M.toGrams(148, "lb"), 67132, "148 磅 → 67132 克（148 × 453.59237 = 67131.67 → 四舍五入到克）");
eq(M.toGrams(1, "lb"), 454, "1 磅 → 454 克");
eq(M.toGrams(65, "kg"), 65000, "65 公斤 → 65000 克");
eq(M.toGrams(0, "kg"), 0, "0 公斤 → 0 克");
ok(M.toGrams(67.5, "kg") === Math.round(67.5 * 1000), "结果必须是**整数克**（不是 67500.000000001）");
ok(Number.isInteger(M.toGrams(148.37, "lb")), "磅的换算结果也必须是整数", String(M.toGrams(148.37, "lb")));

console.log("\n【克 → 显示值】（保留 1 位小数）");
eq(M.fromGrams(67500, "kg"), 67.5, "67500 克 → 67.5 公斤");
eq(M.fromGrams(67500, "jin"), 135, "67500 克 → 135 斤");
eq(M.fromGrams(67132, "kg"), 67.1, "67132 克 → 67.1 公斤");
eq(M.fromGrams(67132, "lb"), 148, "67132 克 → 148 磅");

console.log("\n【往返一致性】（存进去再读出来，应回到用户输入的值）");
["kg", "jin", "lb"].forEach(u => {
  [50, 67.5, 135, 148].forEach(v => {
    const round = M.fromGrams(M.toGrams(v, u), u);
    ok(Math.abs(round - v) <= 0.1, u + " " + v + " 往返", "→ " + round);
  });
});

/* ---------------------------------------------------------------------------
 * 二、精度与区间（主文档 §6.1 B1.4 / B1.5）
 * ------------------------------------------------------------------------- */
console.log("\n【0.1 公斤取整】（B1.5：四舍五入，不静默）");
eq(M.roundToTenth(67.55), 67.6, "67.55 → 67.6");
eq(M.roundToTenth(67.54), 67.5, "67.54 → 67.5");
eq(M.roundToTenth(67.0), 67, "67.0 → 67");
eq(M.roundToTenth(0.04), 0, "0.04 → 0（保存时会被「不能为 0」拦住）");

console.log("\n【合法区间 10.0 ~ 500.0 公斤】（B1.4：先换算再判区间）");
ok(M.inRange(M.toGrams(10, "kg")), "10.0 公斤 → 合法（闭区间下界）");
ok(M.inRange(M.toGrams(500, "kg")), "500.0 公斤 → 合法（闭区间上界）");
ok(!M.inRange(M.toGrams(9.9, "kg")), "9.9 公斤 → 越界");
ok(!M.inRange(M.toGrams(500.1, "kg")), "500.1 公斤 → 越界");
ok(M.inRange(M.toGrams(20, "jin")), "20 斤（10 公斤）→ 合法（**先换算再判区间**）");
ok(!M.inRange(M.toGrams(19, "jin")), "19 斤（9.5 公斤）→ 越界（不能拿「斤」直接比公斤上下限）");
ok(!M.inRange(M.toGrams(600, "kg")), "600 公斤 → 越界（F-03 的 outOfRange 场景）");

/* ---------------------------------------------------------------------------
 * 三、统计口径（主文档 §6.5）
 * ------------------------------------------------------------------------- */
console.log("\n【Δ = 最近一条 − 上一条】（B5.3：没有上一条就不显示）");
eq(M.calcDelta([rec(70000)]), null, "只有 1 条 → null（不显示）");
eq(M.calcDelta([rec(70000), rec(69500)]), -500, "70.0 → 69.5 → −500 克");
eq(M.calcDelta([rec(69500), rec(70000)]), 500, "69.5 → 70.0 → +500 克");
eq(M.calcDelta([rec(70000), rec(69500), rec(69000)]), -500, "3 条时只比最近两条（−500）");

console.log("\n【MA7 = 最近 7 条均值】（B5.4：不足 7 条按实际；不足 2 条不显示）");
eq(M.calcMa([rec(70000)]), null, "只有 1 条 → null（不显示 MA7）");
eq(M.calcMa([rec(70000), rec(69000)]), 69500, "2 条 → 两条均值 69500");
eq(M.calcMa([rec(70000), rec(69000), rec(68000)]), 69000, "3 条 → 三条均值 69000");
eq(M.calcMa([rec(70000), rec(69000), rec(68000), rec(67000), rec(66000), rec(65000), rec(64000)]), 67000, "7 条 → 67000");
eq(M.calcMa([rec(70000), rec(69000), rec(68000), rec(67000), rec(66000), rec(65000), rec(64000), rec(63000)], 7), 66000, "8 条 → 只取最近 7 条的均值 66000（不是全部 8 条的 66500）");
eq(M.calcMa([rec(70000), rec(69000), rec(68000), rec(67000), rec(66000), rec(65000), rec(64000), rec(63000)]), 66000, "漏传 n 时**默认取最近 7 条**（不能退化成「全部记录的均值」66500）");
ok(M.calcMa([rec(70000), rec(69000), rec(68000), rec(67000), rec(66000), rec(65000), rec(64000)]) === 67000,
   "MA 只看最近 7 条，不看更早的");

console.log("\n【区间变化 = 最晚 − 最早】（B5.5：与「较上次」同向，变轻为负；只有 1 条不显示）");
eq(M.calcIntervalChange([rec(70000)]), null, "只有 1 条 → null");
eq(M.calcIntervalChange([rec(70000), rec(69000), rec(69500)]), -500, "最早 70.0 最晚 69.5 → −500 克（变轻为负，与「较上次」同向）");
eq(M.calcIntervalChange([rec(69000), rec(70000)]), 1000, "最早 69.0 最晚 70.0 → +1000 克（变重为正）");

console.log("\n【BMI = 体重(kg) ÷ 身高(m)²】（B5.6：未设身高 → null → 整块不显示）");
eq(M.calcBmi(67500, 170), 23.4, "67.5kg / 1.70m² → 23.4");
eq(M.calcBmi(67500, null), null, "未设身高 → null（不显示「—」）");
eq(M.calcBmi(67500, 0), null, "身高 0 → null（当作未设）");
ok(M.calcBmi(50000, 160) === 19.5, "50kg / 1.60m² → 19.5");

console.log("\n合计：" + pass + " 通过 / " + fail + " 失败");
process.exit(fail ? 1 : 0);
