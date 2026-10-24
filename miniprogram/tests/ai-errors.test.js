/**
 * L1 单测 · 识别通道的错误分类（PRD §5.2 F2.7.3 / F2.8.4 · DoD 104）
 * ============================================================================
 * **为什么要有这一层**：识别失败的原因**必须能被区分**，否则用户只会看到
 * 「识别失败，请手填」—— 他不知道该重录、该查网络、还是该查密钥，
 * **更不知道自己撞上了「后台没配 request 合法域名」的那个版本**（§14.5 L3 #15）。
 *
 * ⚠️ **这条映射必须留在 L1**（`core.js`，两端逐字节共用）：
 *   两端各写一份 = 两套真相 → 迟早分叉（r30 白名单下沉共享层踩过同一个坑）。
 *
 * ⚠️ **闭集 `AI_ERROR_KINDS` 同时是 §12 `err` 字段的枚举来源** ——
 *   「分类函数能返回的值」与「埋点允许上报的值」**结构上不可能分叉**。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const core = require("../utils/core.js");
const ai = require("../utils/ai.js");

test("错误码 → 分类：11 种原因必须各自映射到正确的分类", () => {
  const CASES = [
    // —— 直接对应的四种 ——
    ["no_key", "no_key"],
    ["domain_blocked", "domain_blocked"],
    ["network", "network"],
    ["no_image", "no_image"],
    // —— 上游返回体异常 → 归成 bad_response ——
    ["bad_json", "bad_response"],
    ["bad_shape", "bad_response"],
    // —— 上游业务错误（HTTP 200 但 base_resp 非 0）——
    ["upstream_2013", "upstream"],
    ["upstream_1004", "upstream"],
    // —— HTTP 状态码 ——
    ["http_401", "auth"],
    ["http_403", "auth"],
    ["http_429", "rate_limit"],
    ["http_500", "server"],
    ["http_503", "server"],
    ["http_400", "client"],
    ["http_404", "client"]
  ];
  for (const c of CASES){
    assert.equal(core.classifyAiError(c[0]), c[1],
      "错误码「" + c[0] + "」应分类为「" + c[1] + "」");
  }
});

test("分类必须是**全函数**：任何输入都落到闭集内，且不认识的一律 unknown", () => {
  for (const bad of ["", "???", "http_", "http_abc", "HTTP_401", "http_302", null, undefined, 123, {}, []]){
    assert.equal(core.classifyAiError(bad), "unknown",
      "无法识别的错误码应落到 unknown（输入 " + JSON.stringify(bad) + "）");
  }
  // ⚠️ **闭集里不许有「永远不出现的分类」**（死枚举的同类病，这次长在**分类维度**上）——
  //   一个永远映射不到的原因 = 它的文案永远不会被显示 = 事实上的死条目。
  const REACH = {
    no_key: "no_key", domain_blocked: "domain_blocked", network: "network",
    no_image: "no_image", bad_response: "bad_json", upstream: "upstream_2013",
    auth: "http_401", rate_limit: "http_429", server: "http_500", client: "http_400",
    unknown: ""
  };
  for (const k of core.AI_ERROR_KINDS){
    assert.ok(Object.prototype.hasOwnProperty.call(REACH, k),
      "闭集里的「" + k + "」没有对应的错误码（死分类）");
    assert.equal(core.classifyAiError(REACH[k]), k,
      "分类「" + k + "」应当能被错误码「" + REACH[k] + "」映射到");
  }
  assert.equal(core.AI_ERROR_KINDS.length, Object.keys(REACH).length,
    "闭集与「可达映射」表必须一一对应（多一个或少一个都判红）");
});

test("闭集是**单一事实源**：埋点枚举必须直接引用它（不得另抄一份）", () => {
  assert.equal(core.TRACK_ENUMS["voice_result.err"], core.AI_ERROR_KINDS,
    "voice_result.err 的闭集必须**引用** AI_ERROR_KINDS（同一引用，不是内容相同）");
  assert.equal(core.TRACK_ENUMS["ocr_result.err"], core.AI_ERROR_KINDS,
    "ocr_result.err 同上");
  assert.ok(core.TRACK_ALLOWED.voice_result.indexOf("err") >= 0,
    "voice_result 白名单必须允许 err 字段");
  assert.ok(core.TRACK_ALLOWED.ocr_result.indexOf("err") >= 0,
    "ocr_result 白名单必须允许 err 字段");
  // 白名单**不得**因此放进识别文本 / 密钥（§12 硬约束）
  for (const ev of ["voice_result", "ocr_result"]){
    for (const bad of ["text", "key", "raw", "err_msg"]){
      assert.ok(core.TRACK_ALLOWED[ev].indexOf(bad) < 0,
        ev + " 白名单里不得有「" + bad + "」（§12：只报长度与分类）");
    }
  }
});

test("域名未配置必须能与「网络不通」区分开（发布前置的唯一信号）", () => {
  assert.equal(ai.networkFailCode({ errMsg: "request:fail url not in domain list" }), "domain_blocked",
    "errMsg 含 `not in domain list` → domain_blocked（后台没配 request 合法域名）");
  assert.equal(ai.networkFailCode({ errMsg: "request:fail timeout" }), "network",
    "普通网络失败 → network");
  assert.equal(ai.networkFailCode(undefined), "network", "没有 errMsg → network（不得抛异常）");
  assert.equal(ai.networkFailCode({}), "network", "空 err 对象 → network（不得抛异常）");
});
