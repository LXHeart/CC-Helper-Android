/**
 * 百宝箱 L1 单测 · 去重排序（r51 · 底账 R-22 第 5 项）
 * ============================================================================
 * ⚠️ **期望值不抄本实现的输出** —— 排序用**完全不同源的判据**：
 *   ① **UTF-8 字节序**（Node `Buffer.compare`）—— 这是 **Unicode 的既定不变式**：
 *      **UTF-8 的字节序 == 码位序**（UTF-8 的首字节/续字节结构就是按码位大小设计的）。
 *      → 本实现用「码位数组比较器」，判据用「字节序比较」→ **两套完全不同的机制**。
 *   ② **码元序反例**：JS `Array.prototype.sort()` 的默认比较是 **UTF-16 码元序**
 *      → 非 BMP 字符（emoji）排的位置与码位序**不同** → 判据能区分这两种实现。
 *   ③ **排列性质**：输出必须是输入行的一个**排列**（不丢行、不凭空多行、相对次序稳定）。
 *
 * ⚠️ **口径（每一条都写死）**：
 *   - 行尾先规范化（`\r\n` 与单独的 `\r` 都算换行）；
 *   - 去首尾空白（默认开）；空行丢弃；
 *   - 忽略大小写去重（默认开）；**保留第一次出现的**那一行；
 *   - 排序 = **码位序**；排序键 = 去重用的那个键。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const kit = require("../utils/kit.js");

/** UTF-8 字节序比较（**独立裁判**：字节序 == 码位序，是 Unicode 的既定不变式）。 */
function byUtf8Bytes(a, b){
  return Buffer.compare(Buffer.from(a, "utf8"), Buffer.from(b, "utf8"));
}

/** 独立算一份「期望结果」（用 JS 内置的 trim/toLowerCase + 字节序比较）。 */
function expected(lines, ignoreCase, trim){
  const kept = [], keys = [];
  for (const raw of lines){
    let line = trim ? raw.trim() : raw;
    if (line === "") continue;
    const key = ignoreCase ? line.toLowerCase() : line;
    if (keys.indexOf(key) >= 0) continue;
    keys.push(key);
    kept.push(line);
  }
  const order = kept.map((_, i) => i);
  order.sort((a, b) => byUtf8Bytes(keys[a], keys[b]));
  return order.map(i => kept[i]);
}

/* ---------------- ① UTF-8 字节序判据 ---------------- */

test("UTF-8 字节序判据：排序结果必须等于按字节序排的结果（大批用例）", () => {
  const CASES = [
    ["b\nA\na\nZ", true, true],
    ["  Apple\nbanana\napple\n\n  Cherry  \nbanana", true, true],
    ["  Apple\nbanana\napple\n\n  Cherry  \nbanana", false, true],
    ["  Apple\nbanana\napple\n\n  Cherry  \nbanana", true, false],
    ["😀\n\uFFFD\n𠀀\nZ\na\n啊", true, true],
    ["\u{20000}\n\u{1F600}\n\uFFFD\n\uE000", true, true],
    ["中文\n英文\n中文\n英文", true, true],
    ["1\n10\n2\n20\n3", true, true],
    ["a\n", true, true],
    ["\n\n\n", true, true],
    ["", true, true],
    ["单行", true, true],
    ["__proto__\nconstructor\ntoString\n__proto__", true, true],
    ["Ω\nω\nΏ\nΐ\nϒ", true, true],
    ["ß\nSS\nss", true, true]
  ];
  for (const [src, ignoreCase, trim] of CASES){
    const lines = src.replace(/\r\n/g, "\n").replace(/\r/g, "\n").split("\n");
    const r = kit.devDedupeSort(src, { ignoreCase, trim });
    assert.deepEqual(r.lines, expected(lines, ignoreCase, trim),
                     "[" + ignoreCase + "/" + trim + "] " + JSON.stringify(src));
  }
});

/* ---------------- ② 码元序反例（**判据必须有区分力**） ---------------- */

test("码元序反例：emoji 的位置必须按**码位序**（不是 JS 默认 sort 的码元序）", () => {
  const src = "😀\n\uFFFD\n𠀀";
  const r = kit.devDedupeSort(src);
  // 码位序：0xFFFD < 0x1F600(😀) < 0x20000(𠀀)
  assert.deepEqual(r.lines, ["\uFFFD", "😀", "𠀀"], "没按码位序排");
  // ⚠️ **JS 默认 sort（码元序）会给另一个顺序** → 这条断言**有区分力**
  const jsDefault = ["😀", "\uFFFD", "𠀀"].sort();
  assert.deepEqual(jsDefault, ["😀", "𠀀", "\uFFFD"], "前提变了：JS 默认 sort 的顺序变了");
  assert.notDeepEqual(r.lines, jsDefault, "本实现与 JS 默认 sort 撞了 → 区分力没了");
});

/* ---------------- ③ 排列性质 ---------------- */

test("排列性质：输出必须是输入行的排列（不丢行、不多行、保留第一次出现的写法）", () => {
  const src = "  Apple\nbanana\napple\n\n  Cherry  \nbanana";
  const r = kit.devDedupeSort(src);
  assert.deepEqual(r.lines, ["Apple", "banana", "Cherry"]);
  assert.equal(r.total, 6, "原始行数");
  assert.equal(r.blank, 1, "空行数");
  assert.equal(r.dup, 2, "重复行数");
  assert.equal(r.unique, 3, "保留行数");
  // ⚠️ **保留的是第一次出现的那一行**（不是后来那行）
  assert.equal(r.lines[0], "Apple", "被后来的 apple 顶替了");
  assert.ok(r.lines.indexOf("apple") < 0, "重复行不该出现在结果里");
});

/* ---------------- ④ 开关行为 ---------------- */

test("开关：忽略大小写（默认开）", () => {
  const src = "Apple\napple";
  assert.equal(kit.devDedupeSort(src).unique, 1, "默认应去重");
  assert.equal(kit.devDedupeSort(src, { ignoreCase: false }).unique, 2, "关了就不该去重");
  // ⚠️ **排序键 = 去重键** → 关掉忽略大小写时，`Apple` 排在 `apple` 前面（码位序）
  assert.deepEqual(kit.devDedupeSort(src, { ignoreCase: false }).lines, ["Apple", "apple"]);
  assert.deepEqual(kit.devDedupeSort(src, { ignoreCase: true }).lines, ["Apple"]);
});

test("开关：去首尾空白（默认开）", () => {
  const src = "  a  \n  a";
  assert.equal(kit.devDedupeSort(src).unique, 1, "默认应去重");
  assert.equal(kit.devDedupeSort(src, { trim: false }).unique, 2, "关了就不该去重");
  // ⚠️ **开了 trim 就把首尾空白拿掉**（输出里不该还留着）
  assert.equal(kit.devDedupeSort("  a  ").lines[0], "a");
  assert.equal(kit.devDedupeSort("  a  ", { trim: false }).lines[0], "  a  ");
});

/* ---------------- ⑤ 行尾与空行 ---------------- */

test("行尾规范化：\\r\\n 与单独的 \\r 都算换行（不能把一行拆成两行）", () => {
  const r = kit.devDedupeSort("a\r\nb\rc");
  assert.deepEqual(r.lines, ["a", "b", "c"]);
  assert.equal(r.total, 3, "行数不对");
});

test("空行丢弃：去空白后为空的行不算内容", () => {
  const r = kit.devDedupeSort("a\n\n   \n\t\nb");
  assert.deepEqual(r.lines, ["a", "b"]);
  assert.equal(r.blank, 3, "空行数不对");
  assert.equal(r.total, 5, "原始行数不对");
});

/* ---------------- ⑥ 特殊键不许炸 ---------------- */

test("特殊键（__proto__ / constructor / toString）不许污染原型", () => {
  const r = kit.devDedupeSort("__proto__\nconstructor\ntoString\n__proto__");
  assert.deepEqual(r.lines, ["__proto__", "constructor", "toString"]);
  assert.equal(r.unique, 3);
  assert.equal(r.dup, 1);
  assert.equal({}.polluted, undefined, "原型被污染了");
});

/* ---------------- ⑦ 边界 ---------------- */

test("输入上限就是 10 万码元（规格写死 —— 上限被改大/改小都必须变红）", () => {
  assert.equal(kit.DEV_TEXT_MAX_INPUT, 100000);
});

test("输入太长要如实报错（不许截断）", () => {
  // ⚠️ **长度必须写死成字面量** —— 写成 `kit.DEV_TEXT_MAX_INPUT` 就是**拿被测常量自己当期望值**：
  //   变异把上限放大 → 构造的输入也跟着放大 → 相对关系不变 → 断言照样绿（实测 M574 漏网）。
  //   → 这里的 100000 是「10 万码元」这个**规格口径**，与实现里的常量无关。
  const r = kit.devDedupeSort("a\n".repeat(100000));
  assert.equal(r.ok, false);
  assert.equal(r.err, kit.DEV_TEXT_ERR);
  assert.deepEqual(r.lines, []);
});

test("空串：0 行、0 结果（不是 1 行）", () => {
  const r = kit.devDedupeSort("");
  assert.equal(r.ok, true);
  assert.deepEqual(r.lines, []);
  assert.equal(r.total, 1, "空串按换行切是 1 段");
  assert.equal(r.unique, 0);
  assert.equal(r.blank, 1);
});
