/**
 * L1 单测 · 迟到识别结果失效（2026-10-25 审查批次 2 回归 · CR-006）
 * ============================================================================
 * 改写自 `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-evidence/defect-probes.cjs` 的
 * `OLD_AI_RESULT_REFILLS_NEXT_ITEM` 场景 —— 探针断言的是**旧缺陷行为**（识别在飞时
 * 保存了第一件、连续录入清空表单，旧请求随后返回，把第一件的名称与日期写进第二件）；
 * 这里断言**期望行为**：
 *
 * - 表单生命周期版本（init / 连续录入重置 / 卸载时 +1）与识别请求序号**双重检查**：
 *   回填 / 弹浮层 / 上报前先验 stamp，旧结果整体作废；
 * - 保存换件、卸载、新请求顶掉旧请求 → 迟到结果不回填、不弹旧浮层、不谎报埋点；
 * - 语音与 OCR 共用同一规则；同一表单的有效结果仍「只填空字段」、失败兜底与
 *   埋点次数对有效请求保持「恰好一次」。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const core = require("../utils/core.js");
const helpers = require("./_page-helpers.js");

function validForm(name){
  return Object.assign({}, core.blankForm(), {
    cat: "c_food", name: name || "第一件",
    directExpiry: core.toISO(core.addDays(core.today(), 3))
  });
}

function voiceEvents(wxStub){ return wxStub.pending.events.filter(e => e.name === "voice_result"); }
function ocrEvents(wxStub){ return wxStub.pending.events.filter(e => e.name === "ocr_result"); }

test("CR-006 · 探针场景改写：识别在飞时保存换件 → 迟到结果不回填、不弹、不谎报", async () => {
  const wxStub = helpers.makeWxStub({ gateWrites: true });
  const prevWx = global.wx;
  const ai = require("../utils/ai.js");
  const origExtract = ai.extract;
  global.wx = wxStub;
  try{
    await helpers.loadStoredDB(wxStub,helpers.baseDB());                          // continuousMode 默认开
    let resolveExtract;
    ai.extract = function(){ return new Promise(function(r){ resolveExtract = r; }); };
    const page = helpers.openAddPage(wxStub);
    page.data.form = validForm("第一件");
    page.applyVoice("第一件生产日期2026年10月1日保质期6个月", 500);   // 抽取挂起
    page.onSave();                                   // 手填保存第一件
    await helpers.tick(1);
    const w = wxStub.pending.writes.shift();
    wxStub.store[w.key] = w.data; w.success && w.success({});
    await helpers.tick(6);                           // 连续录入重置（换件）
    assert.equal(page.data.form.name, "", "换件后表单已清空（连续录入契约）");
    // ↑ 旧缺陷在下一步复现：迟到结果把第一件写进第二件
    resolveExtract({ raw: { name: "第一件", prodDate: "2026-10-01", shelfVal: 6, shelfUnit: "m" } });
    await helpers.tick(4);
    assert.equal(page.data.form.name, "", "迟到结果不得回填新表单（探针旧行为：回填「第一件」）");
    assert.equal(page.data.form.prod, "", "迟到结果不得回填生产日期");
    assert.equal(page.data.voiceResult, null, "迟到结果不得弹旧浮层");
    assert.equal(voiceEvents(wxStub).length, 0, "作废结果不上报 voice_result（字段从未到达用户，报 filled = 谎报）");
  } finally {
    ai.extract = origExtract;
    global.wx = prevWx;
  }
});

test("CR-006 · 卸载后旧结果失效", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const ai = require("../utils/ai.js");
  const origExtract = ai.extract;
  global.wx = wxStub;
  try{
    await helpers.loadStoredDB(wxStub,helpers.baseDB());
    let resolveExtract;
    ai.extract = function(){ return new Promise(function(r){ resolveExtract = r; }); };
    const page = helpers.openAddPage(wxStub);
    page.data.form = Object.assign({}, core.blankForm(), { cat: "c_food" });
    page.applyVoice("卸载前录的话", 100);
    page.onUnload();                                 // ← 离页
    resolveExtract({ raw: { name: "卸载后才回来" } });
    await helpers.tick(4);
    assert.equal(page.data.form.name, "", "卸载后的迟到结果不得回填");
    assert.equal(page.data.voiceResult, null, "不得弹旧浮层");
    assert.equal(voiceEvents(wxStub).length, 0, "不上报");
  } finally {
    ai.extract = origExtract;
    global.wx = prevWx;
  }
});

test("CR-006 · 新请求顶掉旧请求：旧回调不覆盖新请求的回填与状态", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const ai = require("../utils/ai.js");
  const origExtract = ai.extract;
  global.wx = wxStub;
  try{
    await helpers.loadStoredDB(wxStub,helpers.baseDB());
    let resolveOld;
    ai.extract = function(text){
      if (text === "旧请求") return new Promise(function(r){ resolveOld = r; });
      return Promise.resolve({ raw: { name: "新请求结果" } });
    };
    const page = helpers.openAddPage(wxStub);
    page.data.form = Object.assign({}, core.blankForm(), { cat: "c_food" });
    page.applyVoice("旧请求", 100);                  // 请求 1（挂起）
    await helpers.tick(2);
    page.applyVoice("新请求", 100);                  // 请求 2（先完成）
    await helpers.tick(4);
    assert.equal(page.data.form.name, "新请求结果", "新请求的结果正常回填");
    resolveOld({ raw: { name: "旧请求结果", prodDate: "2026-10-01", shelfVal: 6 } });
    await helpers.tick(4);
    assert.equal(page.data.form.name, "新请求结果", "旧请求的迟到结果不得覆盖新请求状态");
    assert.equal(page.data.form.prod, "", "旧请求的字段不得写入");
    assert.equal(voiceEvents(wxStub).length, 1, "只有新请求上报一次（旧请求作废不报）");
  } finally {
    ai.extract = origExtract;
    global.wx = prevWx;
  }
});

test("CR-006 · OCR 通道同一规则：换件后迟到的 OCR 结果作废", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const ai = require("../utils/ai.js");
  const origExtract = ai.extract;
  global.wx = wxStub;
  try{
    await helpers.loadStoredDB(wxStub,helpers.baseDB());
    let resolveExtract;
    ai.extract = function(){ return new Promise(function(r){ resolveExtract = r; }); };
    const page = helpers.openAddPage(wxStub);
    page.data.form = validForm("第一件");
    page.applyOcr("包装文字：第一件 有效期至2027年3月31日");   // OCR 抽取挂起
    page.onSave();
    await helpers.tick(6);                           // 自动完成的写 → 连续录入换件
    assert.equal(page.data.form.name, "", "换件后表单已清空");
    resolveExtract({ raw: { name: "第一件", directDate: "2027-03-31" } });
    await helpers.tick(4);
    assert.equal(page.data.form.name, "", "OCR 迟到结果不得回填（与语音同一规则）");
    assert.equal(page.data.form.directExpiry, "", "OCR 迟到结果不得填直填组");
    assert.equal(page.data.ocrResult, null, "不得弹旧 OCR 浮层");
    assert.equal(ocrEvents(wxStub).length, 0, "作废的 OCR 结果不上报");
  } finally {
    ai.extract = origExtract;
    global.wx = prevWx;
  }
});

test("CR-006 · 有效请求不回归：同一表单仍「只填空字段」+ 恰好上报一次（含抽取失败兜底）", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const ai = require("../utils/ai.js");
  const origExtract = ai.extract;
  global.wx = wxStub;
  try{
    await helpers.loadStoredDB(wxStub,helpers.baseDB());
    // ① 主路径成功：只填空字段（用户已手填的名称不被覆盖）
    ai.extract = function(){ return Promise.resolve({ raw: { name: "模型给的名字", prodDate: "2028-02-29", shelfVal: 6, shelfUnit: "m" } }); };
    let page = helpers.openAddPage(wxStub);
    page.data.form = Object.assign({}, core.blankForm(), { cat: "c_food", name: "我手填的名字" });
    page.applyVoice("我手填的名字生产日期2028年2月29日保质期6个月", 300);
    await helpers.tick(4);
    assert.equal(page.data.form.name, "我手填的名字", "手填字段不被覆盖（只填空字段不回归）");
    assert.equal(page.data.form.prod, "2028-02-29", "空字段照常回填（闰 2/29 合法）");
    assert.equal(page.data.form.shelfVal, "6", "期限照常回填");
    let evs = voiceEvents(wxStub);
    assert.equal(evs.length, 1, "有效尝试恰好上报一次");
    assert.equal(evs[0].payload.result, "filled", "分类为 filled");
    assert.equal(evs[0].payload.filled, 2, "填入 2 个字段（prod/shelf）");
    // ② 抽取失败兜底：回落规则解析器，仍恰好一次、分类按兜底结果
    ai.extract = function(){ return Promise.reject(new Error("bad_json")); };
    wxStub.pending.events.length = 0;
    const page2 = helpers.openAddPage(wxStub);
    page2.data.form = Object.assign({}, core.blankForm(), { cat: "c_food" });
    page2.applyVoice("纯牛奶生产日期2028年2月29日保质期六个月", 300);
    await helpers.tick(4);
    assert.equal(page2.data.form.prod, "2028-02-29", "兜底路径的合法日期照常回填");
    evs = voiceEvents(wxStub);
    assert.equal(evs.length, 1, "兜底路径恰好上报一次（不上报 error）");
    assert.equal(evs[0].payload.result, "filled", "兜底成功仍是 filled");
  } finally {
    ai.extract = origExtract;
    global.wx = prevWx;
  }
});

test("CR-006 · 重试（再录一次）走同一套失效规则：重试后旧请求的结果作废", async () => {
  const wxStub = helpers.makeWxStub();
  const prevWx = global.wx;
  const ai = require("../utils/ai.js");
  const origExtract = ai.extract;
  global.wx = wxStub;
  try{
    await helpers.loadStoredDB(wxStub,helpers.baseDB());
    let resolveOld;
    ai.extract = function(text){
      if (text === "第一次") return new Promise(function(r){ resolveOld = r; });
      return Promise.resolve({ raw: { name: "重试结果" } });
    };
    const page = helpers.openAddPage(wxStub);
    page.data.form = Object.assign({}, core.blankForm(), { cat: "c_food" });
    page.applyVoice("第一次", 100);
    await helpers.tick(2);
    page.applyVoice("第二次（重试）", 100);           // 「再录一次」= 新的识别请求
    await helpers.tick(4);
    assert.equal(page.data.form.name, "重试结果", "重试结果正常回填");
    resolveOld({ raw: { name: "第一次的结果" } });
    await helpers.tick(4);
    assert.equal(page.data.form.name, "重试结果", "第一次的迟到结果不得覆盖重试结果");
  } finally {
    ai.extract = origExtract;
    global.wx = prevWx;
  }
});
