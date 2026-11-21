/**
 * 百宝箱 L1 单测 · UUID v4
 * ============================================================================
 * ⚠️ **期望值一律独立手算 / 用独立参照物**，不「跑一遍实现再抄它的输出」。
 * ⚠️ **UUID 的值是随机的 → 只能验「结构」**（RFC 9562 §5.4）：
 *   格式 `8-4-4-4-12` + **版本位**（第 7 字节高 4 位 = 4）+ **变体位**（第 9 字节高 2 位 = 10）。
 *   → 断言写成「**结构合法**」而不是「值相等」—— 写「值相等」就是恒假的假红。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const kit = require("../utils/kit.js");

const V4_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

test("版本位与变体位必须被钉死（**不靠随机字节碰巧对**）", () => {
  // 全 0xFF：版本位/变体位若不钉死，这里就会是 f / 7
  const r = kit.devUuidV4(new Array(16).fill(255));
  assert.equal(r.ok, true);
  assert.equal(r.uuid, "ffffffff-ffff-4fff-bfff-ffffffffffff");
  assert.equal(r.version, 4);
  assert.equal(r.variant, "10");
  // 全 0x00：同理
  const r0 = kit.devUuidV4(new Array(16).fill(0));
  assert.equal(r0.uuid, "00000000-0000-4000-8000-000000000000");
  assert.equal(r0.version, 4);
  assert.equal(r0.variant, "10");
});

test("版本位只在第 7 字节、变体位只在第 9 字节（**其余字节必须原样保留**）", () => {
  const bytes = Array.from({ length: 16 }, (_, i) => i);
  const r = kit.devUuidV4(bytes);
  // byte6 = 6 → (6 & 0x0f) | 0x40 = 0x46；byte8 = 8 → (8 & 0x3f) | 0x80 = 0x88
  assert.equal(r.uuid, "00010203-0405-4607-8809-0a0b0c0d0e0f");
});

test("随机 5000 个：结构必须全合法", () => {
  for (let t = 0; t < 5000; t++){
    const bytes = Array.from({ length: 16 }, () => Math.floor(Math.random() * 256));
    const r = kit.devUuidV4(bytes);
    assert.equal(r.ok, true);
    assert.ok(V4_RE.test(r.uuid), "UUID 结构不合法：" + r.uuid);
    assert.equal(kit.devUuidIsV4(r.uuid), true);
  }
});

test("随机 5000 个：不得重复（真随机源下的碰撞率应约等于 0）", () => {
  const seen = new Set();
  for (let t = 0; t < 5000; t++){
    const bytes = Array.from({ length: 16 }, () => Math.floor(Math.random() * 256));
    seen.add(kit.devUuidV4(bytes).uuid);
  }
  assert.equal(seen.size, 5000, "出现重复 UUID");
});

test("随机字节不合法 → E_UUID（不得给出半个 UUID）", () => {
  const bads = [[], [1], new Array(15).fill(0), new Array(17).fill(0),
                new Array(16).fill(256), new Array(16).fill(-1), new Array(16).fill(1.5),
                new Array(16).fill(NaN), new Array(16).fill("1"), "not-bytes", null, undefined, 42];
  for (const b of bads){
    const r = kit.devUuidV4(b);
    assert.equal(r.ok, false, "字节 " + JSON.stringify(b));
    assert.equal(r.err, "E_UUID");
    assert.equal(r.uuid, "");
  }
  assert.equal(kit.DEV_UUID_ERR, "E_UUID");
});

test("结构校验：只认 v4（版本位 / 变体位 / 格式任一不符都要判否）", () => {
  assert.equal(kit.devUuidIsV4("00000000-0000-4000-8000-000000000000"), true);
  assert.equal(kit.devUuidIsV4("00000000-0000-1000-8000-000000000000"), false, "版本位不是 4");
  assert.equal(kit.devUuidIsV4("00000000-0000-4000-c000-000000000000"), false, "变体位不是 10xx");
  assert.equal(kit.devUuidIsV4("00000000-0000-4000-8000-00000000000"), false, "长度不对");
  assert.equal(kit.devUuidIsV4("zzzzzzzz-zzzz-4zzz-8zzz-zzzzzzzzzzzz"), false, "非十六进制");
  assert.equal(kit.devUuidIsV4("00000000000040008000000000000000"), false, "没有横杠");
  assert.equal(kit.devUuidIsV4(""), false);
  assert.equal(kit.devUuidIsV4(null), false);
  assert.equal(kit.devUuidIsV4(undefined), false);
  // 大写也认（结构校验不挑大小写）
  assert.equal(kit.devUuidIsV4("AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA"), true);
});
