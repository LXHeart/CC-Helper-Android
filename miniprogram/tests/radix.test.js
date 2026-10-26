/**
 * 百宝箱 L1 单测 · 进制转换
 * ============================================================================
 * ⚠️ **期望值一律独立手算 / 用独立参照物**，不「跑一遍实现再抄它的输出」。
 * ⚠️ **口径三条（必须钉住，界面也要写明）**：
 *   ① **只做整数**（有小数点 / 非法字符 → 如实报错，不给近似值）；
 *   ② **任意精度**（内部走十进制数字数组，**不经过 `Number`**）→
 *      超过 2⁵³ 也**一位不差**（走 `parseInt` 那套会静默丢精度 = 界面说谎）；
 *   ③ **字母大写**（`0xFF` 写法；base32 / base36 同理）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const crypto = require("node:crypto");
const kit = require("../utils/kit.js");

/** [输入, 从进制, 到进制, 期望值]（期望值手算 / 用 BigInt 独立算出）。 */
const CASES = [
  ["0", 10, 2, "0"],
  ["1", 10, 2, "1"],
  ["255", 10, 16, "FF"],
  ["255", 10, 8, "377"],
  ["-255", 10, 16, "-FF"],
  ["0xFF", 16, 10, "255"],
  ["0b1010", 2, 10, "10"],
  ["0o17", 8, 10, "15"],
  ["ZZ", 36, 10, "1295"],
  ["zz", 36, 10, "1295"],
  ["-0", 10, 10, "0"],              // 负零归一成 0（不显示 "-0"）
  ["+42", 10, 10, "42"],
  ["007", 10, 2, "111"],            // 前导零照常解释
  ["1 000", 10, 10, "1000"],        // 空白被忽略
  ["2147483647", 10, 16, "7FFFFFFF"],
  ["11111111", 2, 16, "FF"],
  ["377", 8, 10, "255"],
  ["100000000000000000000000000000000", 2, 10, "4294967296"]
];

test("手算值：进制转换必须逐条命中", () => {
  for (const [input, from, to, want] of CASES){
    const r = kit.devRadixConvertTo(input, from, to);
    assert.equal(r.ok, true, input + " " + from + "→" + to);
    assert.equal(r.value, want, input + " " + from + "→" + to);
  }
});

test("**任意精度**：超过 2⁵³ 的整数必须一位不差", () => {
  // 2⁵³ + 1 —— 走 Number 的实现会静默变成 2⁵³（丢掉最后一位）
  assert.equal(kit.devRadixConvertTo("9007199254740993", 10, 16).value, "20000000000001");
  assert.equal(kit.devRadixConvertTo("-9007199254740993", 10, 2).value,
    "-100000000000000000000000000000000000000000000000000001");
  // 2⁶⁴ 与 2¹²⁸
  assert.equal(kit.devRadixConvertTo("18446744073709551616", 10, 16).value, "10000000000000000");
  assert.equal(kit.devRadixConvertTo("340282366920938463463374607431768211456", 10, 16).value,
    "100000000000000000000000000000000");
});

test("BigInt 裁判：随机 2000 组大整数往返必须全对", () => {
  for (let t = 0; t < 2000; t++){
    const bits = 1 + Math.floor(Math.random() * 300);
    const x = BigInt("0x" + crypto.randomBytes(Math.ceil(bits / 4)).toString("hex")) % (1n << BigInt(bits));
    const neg = Math.random() < 0.5;
    const v = neg ? -x : x;
    const from = kit.DEV_RADIX_BASES[t % kit.DEV_RADIX_BASES.length];
    const inFrom = v.toString(from).toUpperCase();
    const r = kit.devRadixConvertTo(inFrom, from, 10);
    const want = (neg && x !== 0n) ? "-" + x.toString(10) : x.toString(10);
    assert.equal(r.ok, true, inFrom);
    assert.equal(r.value, want, inFrom + " @" + from);
  }
});

test("**只做整数**：小数点 / 非法字符 / 越界数位都必须如实报错", () => {
  const bads = [["12.5", 10], ["abc", 10], ["9", 8], ["", 10], ["-", 10], ["+", 10],
                ["0x", 16], ["0b", 2], ["0o", 8], ["1.0", 10], ["1e5", 10], ["0xZZ", 16],
                ["1".repeat(513), 10], ["  ", 10]];
  for (const [input, from] of bads){
    const r = kit.devRadixConvert(input, from);
    assert.equal(r.ok, false, "输入 " + JSON.stringify(input.slice(0, 20)));
    assert.equal(r.err, "E_RADIX");
    assert.deepEqual(r.list, []);
  }
  assert.equal(kit.DEV_RADIX_ERR, "E_RADIX");
});

test("不支持的进制 → E_RADIX", () => {
  for (const base of [0, 1, 3, 7, 11, 64, -2, 100, NaN, null]){
    const r = kit.devRadixConvert("10", base);
    assert.equal(r.ok, false, "进制 " + String(base));
    assert.equal(r.err, "E_RADIX");
  }
  // ⚠️ **字符串形式的进制会被 `Number()` 归一** → "10" 就是十进制（这是刻意的，不算非法）
  assert.equal(kit.devRadixConvert("10", "10").ok, true);
  assert.equal(kit.devRadixConvert("10", "16").ok, true);
  assert.equal(kit.devRadixConvert("10", "7").ok, false);
  // 恰好 512 字符应合法（上限是「>512」才报错）
  assert.equal(kit.devRadixConvert("1".repeat(512), 10).ok, true);
});

test("一次给出全部 6 个进制（顺序与 idx 固定）", () => {
  const r = kit.devRadixConvert("255", 10);
  assert.equal(r.ok, true);
  assert.equal(r.list.length, 6);
  assert.deepEqual(r.list.map(x => x.base), [2, 8, 10, 16, 32, 36]);
  assert.deepEqual(r.list.map(x => x.idx), [0, 1, 2, 3, 4, 5]);
  assert.equal(r.list[0].value, "11111111");
  assert.equal(r.list[1].value, "377");
  assert.equal(r.list[2].value, "255");
  assert.equal(r.list[3].value, "FF");
  assert.equal(r.list[4].value, "7V");     // 255 = 7×32 + 31 → "7V"
  assert.equal(r.list[5].value, "73");     // 255 = 7×36 + 3  → "73"
  assert.equal(r.from, 10);
  assert.equal(r.negative, false);
  assert.equal(r.digits, 3);
  assert.deepEqual(kit.DEV_RADIX_BASES, [2, 8, 10, 16, 32, 36]);
});

test("负数：符号在每个进制里都在，且位数不含符号", () => {
  const r = kit.devRadixConvert("-255", 10);
  assert.equal(r.negative, true);
  assert.equal(r.digits, 3);
  for (const x of r.list) assert.ok(x.value.charAt(0) === "-", "负号丢了：" + x.value);
});

test("**往返一致**：任意进制 → 十进制 → 原进制必须回到原值", () => {
  for (const base of kit.DEV_RADIX_BASES){
    for (const v of ["0", "1", "7", "42", "255", "65535", "123456789012345678901234567890"]){
      const hex = kit.devRadixConvertTo(v, 10, 16).value;
      const back = kit.devRadixConvertTo(hex, 16, base).value;
      assert.equal(back, kit.devRadixConvertTo(v, 10, base).value, "base " + base + " v=" + v);
    }
  }
});

test("base32 / base36 的字母表是大写 A~Z", () => {
  // 35 = Z（base36）；31 = V（base32）
  assert.equal(kit.devRadixConvertTo("35", 10, 36).value, "Z");
  assert.equal(kit.devRadixConvertTo("31", 10, 32).value, "V");
  assert.equal(kit.devRadixConvertTo("zz", 36, 10).value, "1295");
});
