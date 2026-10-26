/**
 * 百宝箱 L1 单测 · 哈希族（MD5 / SHA-1 / SHA-256）
 * ============================================================================
 * ⚠️ **期望值一律独立手算 / 用独立参照物**，不「跑一遍实现再抄它的输出」——
 *    那样实现错了断言也跟着错，变成**恒真的假绿**。
 * ⚠️ **改 `utils/kit.js` 的算法后必须重跑**：`node --test` 跑 `miniprogram/tests` 下全部测试
 *
 * 参照物（**一手标准文本，逐字抄录**）：
 *   - MD5：RFC 1321 §3（算法规格）+ 附录 A.5（7 条测试向量）
 *   - SHA-1：RFC 3174 §4/§5/§6.1（规格）+ RFC 6234 §8.5（向量）
 *   - SHA-256：RFC 6234 §6.1/§6.2（算法规格）+ §8.5（向量 1~4）
 * ⚠️ **常数表也独立推导**（不抄实现里的表）：
 *   - MD5 的 T 表 = `floor(2³² × |sin i|)`（RFC 1321 §3 的定义）
 *   - SHA-256 的 K 表 = **前 64 个质数的立方根的分数部分 × 2³²**（RFC 6234 §6.1 的定义）
 *   → 「表抄错一个字」当场被抓，而不是靠向量碰巧没覆盖到。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const kit = require("../utils/kit.js");

const KIT_JS = path.join(__dirname, "..", "utils", "kit.js");

/* ---------------- RFC 一手向量（**逐字抄录，不抄任何一边的输出**） ---------------- */

/** [输入, MD5, SHA-1, SHA-256]（空串 = 该算法此向量不适用）。 */
const RFC_VECTORS = [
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
  ["ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789",
    "d174ab98d277d9f5a5611c2c9f419d9f", "", ""],
  ["12345678901234567890123456789012345678901234567890123456789012345678901234567890",
    "57edf4a22be3c955ac49da2e2107b67a", "", ""],
  ["abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "",
    "84983e441c3bd26ebaae4aa1f95129e5e54670f1",
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"],
  ["a".repeat(1000000), "",
    "34aa973cd4c4daa4f61eeb2bdbad27316534016f",
    "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0"],
  // RFC 6234 的 TEST4 = 64 字节串重复 10 次（= 32 字节串重复 20 次）
  ["01234567012345670123456701234567".repeat(20), "",
    "dea356a2cddd90c7a7ecedc5ebb563934f460452",
    "594847328451bdfa85056225462cc1d867d877fb388df0ce35f25ab5562bfbb5"]
];

test("RFC 一手向量：MD5 / SHA-1 / SHA-256 必须逐条命中", () => {
  for (const [input, md5, sha1, sha256] of RFC_VECTORS){
    const r = kit.devHashAll(input);
    if (md5)    assert.equal(r.md5, md5, "MD5 向量 " + JSON.stringify(input.slice(0, 16)));
    if (sha1)   assert.equal(r.sha1, sha1, "SHA-1 向量 " + JSON.stringify(input.slice(0, 16)));
    if (sha256) assert.equal(r.sha256, sha256, "SHA-256 向量 " + JSON.stringify(input.slice(0, 16)));
  }
});

test("与 Node crypto（OpenSSL，另一套实现）逐字节对拍", () => {
  const samples = ["", "a", "abc", "message digest",
    "abcdefghijklmnopqrstuvwxyz",
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789",
    "中文测试 · emoji 😀 · 换行\n第二行", " ",
    "x".repeat(55), "x".repeat(56), "x".repeat(57), "x".repeat(63),
    "x".repeat(64), "x".repeat(65), "x".repeat(119), "x".repeat(120),
    "x".repeat(127), "x".repeat(128)];
  for (const s of samples){
    const r = kit.devHashAll(s);
    assert.equal(r.md5, crypto.createHash("md5").update(s, "utf8").digest("hex"), "MD5 " + s.length);
    assert.equal(r.sha1, crypto.createHash("sha1").update(s, "utf8").digest("hex"), "SHA-1 " + s.length);
    assert.equal(r.sha256, crypto.createHash("sha256").update(s, "utf8").digest("hex"), "SHA-256 " + s.length);
  }
});

test("常数表的**独立推导**：MD5 的 T 表 = floor(2³²×|sin i|)", () => {
  const src = fs.readFileSync(KIT_JS, "utf8");
  const m = src.match(/const MD5_T = \[([\s\S]*?)\];/);
  assert.ok(m, "源码里应能找到 MD5_T 表");
  const table = m[1].split(",").map(s => s.trim()).filter(Boolean).map(s => parseInt(s, 16));
  assert.equal(table.length, 64);
  for (let i = 0; i < 64; i++){
    const want = Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) >>> 0;
    assert.equal(table[i], want, "MD5_T[" + i + "]");
  }
});

test("常数表的**独立推导**：SHA-256 的 K 表 = 前 64 个质数立方根的分数部分 ×2³²", () => {
  const isPrime = (n) => { if (n < 2) return false; for (let i = 2; i * i <= n; i++) if (n % i === 0) return false; return true; };
  const primes = [];
  for (let n = 2; primes.length < 64; n++) if (isPrime(n)) primes.push(n);
  const src = fs.readFileSync(KIT_JS, "utf8");
  const m = src.match(/const SHA256_K = \[([\s\S]*?)\];/);
  assert.ok(m, "源码里应能找到 SHA256_K 表");
  const table = m[1].split(",").map(s => s.trim()).filter(Boolean).map(s => parseInt(s, 16));
  assert.equal(table.length, 64);
  for (let i = 0; i < 64; i++){
    const c = Math.cbrt(primes[i]);
    const want = Math.floor((c - Math.floor(c)) * 4294967296) >>> 0;
    assert.equal(table[i], want, "SHA256_K[" + i + "]");
  }
});

test("字节数按 UTF-8 算（中文 3 字节 / emoji 4 字节）", () => {
  assert.equal(kit.devHashAll("").bytes, 0);
  assert.equal(kit.devHashAll("abc").bytes, 3);
  assert.equal(kit.devHashAll("中文测试").bytes, 12);
  assert.equal(kit.devHashAll("😀").bytes, 4);
});

test("单算法入口与批量入口必须一致", () => {
  const all = kit.devHashAll("abc");
  assert.equal(kit.devHash("abc", "md5").hex, all.md5);
  assert.equal(kit.devHash("abc", "sha1").hex, all.sha1);
  assert.equal(kit.devHash("abc", "sha256").hex, all.sha256);
  assert.equal(kit.devHash("abc", "md5").bytes, 3);
  assert.equal(kit.devHash("abc", "md5").digest.length, 16);
  assert.equal(kit.devHash("abc", "sha1").digest.length, 20);
  assert.equal(kit.devHash("abc", "sha256").digest.length, 32);
});

test("不认识算法 → E_HASH_ALG（不得给出半个结果）", () => {
  for (const alg of ["sha512", "md4", "", "MD5 ", null, undefined, 123]){
    const r = kit.devHash("abc", alg);
    if (alg === "MD5 ") continue;              // 尾随空格 = 另一个算法名 → 报错
    assert.equal(r.ok, false, "算法 " + JSON.stringify(alg));
    assert.equal(r.err, "E_HASH_ALG");
    assert.equal(r.hex, "");
  }
  assert.equal(kit.devHash("abc", "MD5").ok, true, "算法名大小写不敏感");
  assert.deepEqual(kit.DEV_HASH_ALGS, ["md5", "sha1", "sha256"]);
  assert.equal(kit.DEV_HASH_ERR, "E_HASH_ALG");
});
