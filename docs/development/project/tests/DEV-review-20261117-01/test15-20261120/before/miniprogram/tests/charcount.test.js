/**
 * 百宝箱 L1 单测 · 字数统计（r51 · 底账 R-22 第 6 项）
 * ============================================================================
 * ⚠️ **期望值不抄本实现的输出** —— 用**四种完全不同源的判据**：
 *   ① **Node 运行时**：`[...s].length`（码点数）· `s.length`（UTF-16 长度）·
 *      `Buffer.byteLength(s, "utf8")`（UTF-8 字节数）→ 都不经过本实现的任何函数。
 *   ② **Unicode 官方 `PropList-18.0.0.txt`**（一手标准文本，2026-08-07）里
 *      **逐段抄录**的 CJK 表意文字区间（12 段）→ 与本实现导出的区间表**逐段相等**
 *      → 「表抄错一个字」当场被抓。
 *   ③ **Node 的 `\p{Script=Han}`**（ICU 独立数据）→ 它比本实现**多 353 个码位**
 *      （CJK 部首 / 々 / 〇 / 杭州数字 / 西夏女真部件）→ 本实现**明确不算**它们 →
 *      用这段「多出来的」当**反例**，钉死「部首不是汉字」这个口径。
 *   ④ **空白集合**必须与 JavaScript `\s` / `trim()` 的口径一致（逐码位核对 0x0000–0xFFFF）。
 *
 * ⚠️ **已知版本边界（显式钉死，不含糊过去）**：本表的区间比 Python 的 `unicodedata`
 *   （16.0.0）**多 1 个码位** —— U+2B81E（Unicode 18 新增、Python 16 未收录）。
 *   → 该码位**算汉字**，并单测钉死；其余码位与 Python **完全一致**。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const kit = require("../utils/kit.js");

/* ---------------- 参照物：Unicode 18.0.0 官方区间（**逐字抄录**，不抄本实现） ---------------- */

/** CJK 表意文字区间（来源：unicode.org `PropList-18.0.0.txt` 的 `Ideographic` 属性，取 CJK 部分）。 */
const UNICODE_18_HAN_RANGES = [
  [0x3400, 0x4DBF], [0x4E00, 0x9FFF], [0xF900, 0xFA6D], [0xFA70, 0xFAD9],
  [0x20000, 0x2A6DF], [0x2A700, 0x2B81E], [0x2B820, 0x2CEAD], [0x2CEB0, 0x2EBE0],
  [0x2EBF0, 0x2EE5D], [0x2F800, 0x2FA1D], [0x30000, 0x3134A], [0x31350, 0x33479]
];

/** Node `\p{Script=Han}` 比本实现**多**的码位（部首 / 々 / 〇 / 杭州数字 / 西夏女真部件）→ **不算汉字**。 */
const SCRIPT_HAN_EXTRAS = [
  [0x2E80, 0x2E99], [0x2E9B, 0x2EF3], [0x2F00, 0x2FD5], [0x3005, 0x3005], [0x3007, 0x3007],
  [0x3021, 0x3029], [0x3038, 0x303B], [0x16FE2, 0x16FE3], [0x16FF0, 0x16FF6]
];

/* ---------------- ① 汉字区间表 ---------------- */

test("汉字区间表必须与 Unicode 18.0.0 官方 PropList 逐段一致（抄错一个字当场被抓）", () => {
  assert.deepEqual(kit.DEV_HAN_RANGES, UNICODE_18_HAN_RANGES, "区间表与 Unicode 18.0.0 不一致");
  assert.equal(kit.DEV_HAN_RANGES.length, 12, "区间段数变了");
});

test("反例：CJK 部首 / 々 / 〇 / 杭州数字 **不算汉字**（部首是部件，不是表意文字）", () => {
  for (const [a, b] of SCRIPT_HAN_EXTRAS){
    for (let cp = a; cp <= b; cp++){
      const ch = String.fromCodePoint(cp);
      assert.equal(kit.devCharCount(ch).han, 0,
                   "U+" + cp.toString(16).toUpperCase() + " 被算成汉字了");
    }
  }
});

test("已知版本边界钉死：U+2B81E（Unicode 18 新增、Python 16.0 未收录）算汉字", () => {
  assert.equal(kit.devCharCount(String.fromCodePoint(0x2B81E)).han, 1, "U+2B81E 应算汉字");
  // 它的邻居（未分配码位）不算
  assert.equal(kit.devCharCount(String.fromCodePoint(0x3134B)).han, 0, "U+3134B 未分配，不该算");
  assert.equal(kit.devCharCount(String.fromCodePoint(0x3347A)).han, 0, "U+3347A 未分配，不该算");
  assert.equal(kit.devCharCount(String.fromCodePoint(0xFA6E)).han, 0, "U+FA6E 未分配，不该算");
});

test("汉字数：日常样例（基本区 + 扩展 A + 兼容表意文字）", () => {
  assert.equal(kit.devCharCount("中文").han, 2);
  assert.equal(kit.devCharCount("abc中文123").han, 2);
  assert.equal(kit.devCharCount("中文abc 汉字 々 〇 ⺀").han, 4, "々/〇/⺀ 都不该算");
  assert.equal(kit.devCharCount(String.fromCodePoint(0x3400)).han, 1, "扩展 A 算汉字");
  assert.equal(kit.devCharCount(String.fromCodePoint(0xF900)).han, 1, "兼容表意文字算汉字");
  assert.equal(kit.devCharCount(String.fromCodePoint(0x2F800)).han, 1, "兼容表意文字补充区算汉字");
  assert.equal(kit.devCharCount(String.fromCodePoint(0x17000)).han, 0, "唐古特不算汉字");
});

/* ---------------- ② 码点数 / UTF-16 / 字节数（Node 运行时裁判） ---------------- */

test("码点数 / UTF-16 长度 / UTF-8 字节数必须与 Node 运行时一致（emoji 是分水岭）", () => {
  const SAMPLES = [
    "", "a", "abc", "中文", "中文abc 123 ！", "a😀b", "😀😀", "👍🏽",
    "a\nb\r\nc", "   ", "\u3000\u3000", "ẞß", "𝕬𝖑𝖕𝖍𝖆"
  ];
  for (const s of SAMPLES){
    const r = kit.devCharCount(s);
    assert.equal(r.codePoints, [...s].length, "码点数不符：" + JSON.stringify(s));
    assert.equal(r.utf16, s.length, "UTF-16 长度不符：" + JSON.stringify(s));
    assert.equal(r.bytes, Buffer.byteLength(s, "utf8"), "UTF-8 字节数不符：" + JSON.stringify(s));
  }
  // ⚠️ **emoji 算 1 个字（码点）但 UTF-16 算 2** → 这正是「字数」必须写明口径的原因
  const e = kit.devCharCount("😀");
  assert.equal(e.codePoints, 1);
  assert.equal(e.utf16, 2);
  assert.equal(e.bytes, 4);
});

test("孤立代理对：UTF-8 字节数按 U+FFFD 的 3 字节算（与 Node 一致）", () => {
  assert.equal(kit.devCharCount("\uD800").bytes, Buffer.byteLength("\uD800", "utf8"));
  assert.equal(kit.devCharCount("\uD800").bytes, 3);
});

/* ---------------- ③ 空白集合 ---------------- */

test("空白码位表必须与 JavaScript `\\s` 的口径一致（逐码位核对 0x0000–0xFFFF）", () => {
  const table = new Set(kit.DEV_WS_CP);
  for (let cp = 0; cp <= 0xFFFF; cp++){
    const isWs = /\s/.test(String.fromCodePoint(cp));
    assert.equal(table.has(cp), isWs,
                 "U+" + cp.toString(16).toUpperCase() + " 的空白判定与 \\s 不一致");
  }
  assert.equal(table.size, kit.DEV_WS_CP.length, "空白表里有重复项");
  for (const cp of kit.DEV_WS_CP) assert.ok(cp <= 0xFFFF, "空白表里混进了非 BMP 码位");
  // ⚠️ **非 BMP 没有空白**（表意空格是 BMP 的 U+3000）
  for (const cp of [0x1D173, 0x1F600, 0x20000, 0xE0000, 0x10FFFF]){
    assert.equal(/\s/.test(String.fromCodePoint(cp)), false);
    assert.equal(table.has(cp), false);
  }
});

test("空白 / 不含空白 / 词数：口径必须自洽", () => {
  const r = kit.devCharCount("中文 abc  123 ");
  assert.equal(r.codePoints, 12);
  assert.equal(r.spaces, 4, "空白数（中文后 1 个 + abc 后 2 个 + 末尾 1 个）");
  assert.equal(r.chars, 8, "不含空白的码点数");
  assert.equal(r.words, 3, "词数 = 按空白切出的非空段数");
  assert.equal(r.han, 2);
  assert.equal(kit.devCharCount("中文abc").words, 1, "中文没有空格 → 按「段」算，不是按词");
});

/* ---------------- ④ 行数 ---------------- */

test("行数 = 换行符个数 + 1（\\r\\n 与单独的 \\r 都算换行；空串 = 0 行）", () => {
  assert.equal(kit.devCharCount("").lines, 0);
  assert.equal(kit.devCharCount("a").lines, 1);
  assert.equal(kit.devCharCount("a\nb").lines, 2);
  assert.equal(kit.devCharCount("a\r\nb").lines, 2, "\\r\\n 只能算一个换行");
  assert.equal(kit.devCharCount("a\rb").lines, 2, "单独的 \\r 也算换行");
  assert.equal(kit.devCharCount("\n").lines, 2);
  assert.equal(kit.devCharCount("   ").lines, 1, "全是空白但不是空串 → 1 行");
});

/* ---------------- ⑤ 边界 ---------------- */

test("输入上限就是 10 万码元（规格写死 —— 上限被改大/改小都必须变红）", () => {
  // ⚠️ **这条钉的是「规格值」本身** —— 上一条只保证「超长会报错」，
  //   但若上限被从 10 万改成 20 万，用 100001 长度的输入仍然超限 → 上一条照样绿。
  //   → 上限是 PRD 写死的数字 → 必须有一条直接钉住它的断言。
  assert.equal(kit.DEV_TEXT_MAX_INPUT, 100000);
});

test("输入太长要如实报错（八个口径全部归零，不许给半截结果）", () => {
  // ⚠️ **长度必须写死成字面量** —— 写成 `kit.DEV_TEXT_MAX_INPUT + 1` 就是**拿被测常量自己当期望值**：
  //   变异把上限从 10 万改成 1000 万 → 这里构造的输入也跟着变长 → 仍然刚好超限 → 照样绿
  //   → 这条断言**对上限值完全没有区分力**（实测 M574 漏网，变异闸抓到 577/579）。
  //   → 上限值本身由下面那条断言钉死；这里的输入长度按 10 万的**口径**写死。
  const r = kit.devCharCount("a".repeat(100001));
  assert.equal(r.ok, false);
  assert.equal(r.err, kit.DEV_TEXT_ERR);
  for (const k of ["codePoints", "utf16", "chars", "spaces", "words", "han", "lines", "bytes"]){
    assert.equal(r[k], 0, k + " 没有归零");
  }
});
