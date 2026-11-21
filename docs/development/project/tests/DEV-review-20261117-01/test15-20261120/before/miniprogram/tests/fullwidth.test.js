/**
 * 百宝箱 L1 单测 · 全角 / 半角互转（r51 · 底账 R-22 第 4 项）
 * ============================================================================
 * ⚠️ **期望值不抄本实现的输出** —— 用**三种完全不同源的判据**：
 *   ① **Unicode NFKC 标准算法**（Node 的 `String.prototype.normalize` → ICU 独立实现）——
 *      逐码位核对「U+FF01–U+FF5E」这 **94 个**码位 + U+3000：
 *      NFKC 对它们的分解结果**必须等于**本实现的结果（实测 0 不一致）。
 *      ⚠️ **NFKC 不能当「整体」裁判**：它还会把全角假名、℃、㎡ 等**本工具故意不动**的东西一起改
 *      （实测 U+3041 的 NFKC = 半角形）→ 所以**只按码位逐个比**，不比整串。
 *   ② **算术不变量**：全角→半角后的码位必须 = 原码位 − `0xFEE0`（区间内）或 `0x20`（U+3000）；
 *      半角→全角则 = 原码位 + `0xFEE0` 或 `0x3000`。
 *   ③ **往返恒等**：**纯全角样本**与**纯半角样本**各自往返必须回到原样。
 * ⚠️ **映射表逐条钉死**（底账明确要求）：不许「看着像就转」。
 * ⚠️ **两个方向的映射不是整串互逆** —— 「半角→全角」会把 **ASCII 字母数字**也转成全角
 *   （与中文输入法一致）→ 混合文本的「全→半→全」**不是**恒等式 → 本测试**显式钉死这个行为**，
 *   免得以后有人把它当 bug「修掉」。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const kit = require("../utils/kit.js");

const FULL_START = 0xFF01, FULL_END = 0xFF5E;      // ！ … ～
const HALF_START = 0x0021, HALF_END = 0x007E;      // ! … ~
const OFFSET = 0xFEE0;
const IDEO_SPACE = 0x3000, ASCII_SPACE = 0x0020;

/* ---------------- ① NFKC 逐码位裁判（**与本实现完全不同源**） ---------------- */

test("NFKC 逐码位裁判：U+FF01–U+FF5E 与 U+3000 的分解结果必须等于本实现", () => {
  for (let cp = FULL_START; cp <= FULL_END; cp++){
    const ch = String.fromCodePoint(cp);
    assert.equal(kit.devFullToHalf(ch).text, ch.normalize("NFKC"),
                 "U+" + cp.toString(16).toUpperCase() + " 的 NFKC 结果与本实现不一致");
  }
  const ideo = String.fromCodePoint(IDEO_SPACE);
  assert.equal(kit.devFullToHalf(ideo).text, ideo.normalize("NFKC"), "U+3000 的 NFKC 结果不一致");
  assert.equal(kit.devFullToHalf(ideo).text, " ", "U+3000 必须变成半角空格");
});

test("NFKC 不能当整体裁判：半角片假名、℃ 等「本工具故意不动」的码位，NFKC 却会改（反例钉死）", () => {
  // ⚠️ 这条是**反向**判据：证明「拿 NFKC 当整串裁判」是错的 → 防止以后有人那样写测试。
  // ⚠️ **注意**：全角假名（U+3041 等）NFKC **并不改** → 不能拿它当例子（实测确认过）。
  const cases = [
    [0xFF61, "｡（半角句点）", "。"],        // NFKC → U+3002
    [0x2103, "℃", "°C"],
    [0x33A1, "㎡", "m2"]
  ];
  for (const [cp, label, expect] of cases){
    const ch = String.fromCodePoint(cp);
    assert.equal(kit.devFullToHalf(ch).text, ch, "本实现不许动 " + label);
    assert.equal(ch.normalize("NFKC"), expect, "前提变了：NFKC 对 " + label + " 的结果变了");
  }
});

/* ---------------- ② 算术不变量 ---------------- */

test("算术不变量：全角→半角必须恰好是 −0xFEE0（区间内）/ U+3000→U+0020", () => {
  const cps = [...kit.devFullToHalf("Ａ！～　z").text].map(c => c.codePointAt(0));
  assert.deepEqual(cps, [0x41, 0x21, 0x7E, 0x20, 0x7A]);
  // 逐码位核对偏移量（不是「看起来对」）
  for (let cp = FULL_START; cp <= FULL_END; cp++){
    const ch = String.fromCodePoint(cp);
    assert.equal(kit.devFullToHalf(ch).text.codePointAt(0), cp - OFFSET,
                 "U+" + cp.toString(16).toUpperCase() + " 的偏移量不是 0xFEE0");
  }
  for (let cp = HALF_START; cp <= HALF_END; cp++){
    const ch = String.fromCodePoint(cp);
    assert.equal(kit.devHalfToFull(ch).text.codePointAt(0), cp + OFFSET,
                 "U+" + cp.toString(16).toUpperCase() + " 的反向偏移量不是 0xFEE0");
  }
  assert.equal(kit.devFullToHalf(String.fromCodePoint(IDEO_SPACE)).text.codePointAt(0), ASCII_SPACE);
  assert.equal(kit.devHalfToFull(" ").text.codePointAt(0), IDEO_SPACE);
});

test("表意空格必须单独一条规则：它**不在** U+FF01–U+FF5E 区间内（区间判断覆盖不到）", () => {
  // ⚠️ **两个真坑**：
  //   ① U+3000 = 12288 < U+FF01 = 65281 → **不在**区间内 → 只写区间判断的话，
  //      **表意空格压根不会被转** → 「全角转半角」漏掉中文里最常见的那个字符。
  //   ② U+3000 − 0xFEE0 = **负数**（12288 − 65248 = −52960）→ 「按同一条规则统一偏移」
  //      在这里根本不成立（会下溢）→ 表意空格**必须**单独钉一条映射。
  assert.ok(IDEO_SPACE < FULL_START, "前提变了：表意空格跑进全角区间了");
  assert.equal(IDEO_SPACE - OFFSET, -52960, "前提变了：U+3000−0xFEE0 不再是负数");
  assert.equal(kit.devFullToHalf("　").text, " ", "表意空格必须变成半角空格");
  assert.equal(kit.devFullToHalf("　").changed, 1, "表意空格的改动必须被计数");
});

/* ---------------- ③ 明确不覆盖的码位（**逐条钉死**） ---------------- */

test("明确不覆盖的码位必须**原样不动**（逐条钉死，不许「看着像就转」）", () => {
  const NOT_COVERED = [
    [0x3041, "ぁ（平假名）"], [0x30A2, "ア（片假名）"],
    [0x3001, "、（中文顿号）"], [0x3002, "。（中文句号）"],
    [0xFF61, "ｦ（半角片假名）"], [0xFF5F, "｟（半角左括号）"], [0xFF60, "｠（半角右括号）"],
    [0xFFE0, "￠（全角英镑）"], [0xFFE5, "￥"],
    [0x2103, "℃"], [0x33A1, "㎡"], [0x00B0, "°"],
    [0xF900, "豈（兼容表意文字）"], [0x2E80, "⺀（CJK 部首）"],
    [0x3005, "々（迭代记号）"], [0x3007, "〇（表意数字）"]
  ];
  for (const [cp, label] of NOT_COVERED){
    const ch = String.fromCodePoint(cp);
    const r = kit.devFullToHalf(ch);
    assert.equal(r.text, ch, "U+" + cp.toString(16).toUpperCase() + " " + label + " 被动了");
    assert.equal(r.changed, 0, "U+" + cp.toString(16).toUpperCase() + " " + label + " 被计数了");
    const r2 = kit.devHalfToFull(ch);
    assert.equal(r2.text, ch, "U+" + cp.toString(16).toUpperCase() + " " + label + " 反向也被动了");
  }
});

/* ---------------- ④ 往返恒等 ---------------- */

test("往返恒等：纯全角样本 全→半→全 必须回到原样", () => {
  const s = "ＡＢＣ１２３！？（）～　";
  const half = kit.devFullToHalf(s);
  assert.equal(kit.devHalfToFull(half.text).text, s, "纯全角样本往返不恒等");
  assert.equal(half.changed, s.length);
});

test("往返恒等：纯半角样本 半→全→半 必须回到原样", () => {
  const s = "ABC123!?()~ ";
  const full = kit.devHalfToFull(s);
  assert.equal(kit.devFullToHalf(full.text).text, s, "纯半角样本往返不恒等");
  assert.equal(full.changed, s.length);
});

test("⚠️ 已知行为钉死：半角→全角会把 ASCII 字母数字也转成全角（与中文输入法一致）", () => {
  // ⚠️ 这条**不是** bug，是口径。写死它 → 免得以后有人把它当 bug「修掉」。
  assert.equal(kit.devHalfToFull("abc123").text, "ａｂｃ１２３");
  // → 混合文本的「全→半→全」因此**不是**恒等式（可逆性只在「纯全角 / 纯半角」两个子集上成立）
  const mixed = "ＡＢＣxyz";
  assert.notEqual(kit.devHalfToFull(kit.devFullToHalf(mixed).text).text, mixed);
});

/* ---------------- ⑤ 边界 ---------------- */

test("孤立代理对不许被破坏（UTF-16 的半个字符）", () => {
  const lone = "\uD800";
  assert.equal(kit.devFullToHalf(lone).text, lone, "孤立代理对被改动了");
  assert.equal(kit.devFullToHalf(lone).changed, 0);
  const pair = "😀";
  assert.equal(kit.devFullToHalf(pair).text, pair, "代理对被拆坏了");
  assert.equal(kit.devFullToHalf(pair).count, 1, "代理对算 1 个码位");
});

test("输入上限就是 10 万码元（规格写死 —— 上限被改大/改小都必须变红）", () => {
  assert.equal(kit.DEV_TEXT_MAX_INPUT, 100000);
});

test("输入太长要如实报错（不许截断 —— 截断 = 结果是错的）", () => {
  // ⚠️ **长度必须写死成字面量** —— 写成 `kit.DEV_TEXT_MAX_INPUT + 1` 就是**拿被测常量自己当期望值**：
  //   变异把上限放大 → 构造的输入也跟着变长 → 相对关系不变 → 断言照样绿（实测 M574 漏网）。
  const long = "a".repeat(100001);
  const r = kit.devFullToHalf(long);
  assert.equal(r.ok, false);
  assert.equal(r.err, kit.DEV_TEXT_ERR);
  assert.equal(r.text, "", "报错时不许还给出半截结果");
  const r2 = kit.devHalfToFull(long);
  assert.equal(r2.ok, false);
  assert.equal(r2.err, kit.DEV_TEXT_ERR);
});

test("空串与普通文本：changed 必须是「被转换的码位数」", () => {
  assert.deepEqual(kit.devFullToHalf(""), { ok: true, text: "", changed: 0, count: 0 });
  assert.equal(kit.devFullToHalf("abc").changed, 0);
  assert.equal(kit.devFullToHalf("a！b").changed, 1);
  assert.equal(kit.devFullToHalf("a！b").count, 3);
});
