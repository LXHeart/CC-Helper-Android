/**
 * L1 单测 · 录音监听不累积（2026-10-25 审查批次 · R-001）
 * ============================================================================
 * ⚠️ **R-001 在交接文档里是「待验证风险」**（§5），`docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/…-evidence/` 的
 *    defect-probes / additional-probes **没有**对应场景 → 本文件按交接文档 §5 R-001
 *    的验证要求从零编写：「连续录音至少三次，离开再进入页面，记录每次停止事件对应的
 *    识别调用次数和存活页面实例」。
 *
 * **桩设计（为什么不用共享桩的 RecorderManager）**：
 * - `wx.getRecorderManager()` 真实语义是 **App 级全局单例**，且官方**没有 offXxx 注销 API**
 *   （本环境无法验证目标基础库 / 真机上 onXxx 是「覆盖」还是「累积（多播）」——审查时
 *   官方文档获取未成功）→ 这里按**最保守假设：累积监听 + 单例**模拟；
 * - 共享桩 `_page-helpers.js` 的 getRecorderManager 是「覆盖回调 + 每次新对象」——
 *   恰好是交接文档指出的盲区（「现有部分测试桩以覆盖回调方式模拟，不能验证监听累积」），
 *   所以本文件自带桩：onStart/onError/onStop 各自维护**数组**，事件逐个调用全部已注册回调。
 *
 * **断言的期望行为**（修复后）：页面代码在「覆盖」与「累积」两种平台语义下都安全——
 * ① 每个页面生命周期只注册**一组**监听（稳定引用）→ 连续多次「开始录音」不重复注册；
 * ② **一次停止事件至多一次识别请求**（`ai.asr` 每次调用即一次真实付费请求；
 *    测试内替换为计数桩，**绝不出网、绝不用真实密钥**）；
 * ③ 离页（onUnload）后旧页面的回调整体失效：不再 setData 旧页面、不再发起识别，
 *    录音进行中离页主动 stop、不留后台录音；
 * ④ onError 同规则：一次错误事件只报一次「没听清」（empty）。
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const helpers = require("./_page-helpers.js");
const ai = require("../utils/ai.js");

/** 累积语义 + App 级单例的 RecorderManager 桩（见文件头说明）。 */
function makeAccumWxStub(){
  const wxStub = helpers.makeWxStub();               // 复用存储 / toast / 埋点桩
  const hooks = { start: [], error: [], stop: [] };
  const rec = {
    hooks: hooks,
    startCalls: 0,
    stopCalls: 0,
    start(){ rec.startCalls++; },                    // 不自动派发事件（测试手动 emit，计数才干净）
    stop(){ rec.stopCalls++; },
    onStart(f){ hooks.start.push(f); },
    onError(f){ hooks.error.push(f); },
    onStop(f){ hooks.stop.push(f); }
  };
  wxStub.recorder = rec;
  wxStub.getRecorderManager = function(){ return rec; };   // 单例：反复调用返回同一对象
  return wxStub;
}

/** 模拟平台派发一次录音事件（逐个调用该事件的全部已注册回调 = 累积语义）。 */
function emit(wxStub, ev, arg){
  wxStub.recorder.hooks[ev].slice().forEach(function(f){ f(arg); });
}

/** 从真实入口驱动一次「开始录音」（走 aiEnabled → authorize → startRecording 全链路）。 */
function startVoice(page){
  page.onStartRecording({ currentTarget: { dataset: {} } });
}

/** 替换识别链路为计数桩（不出网）：返回恢复函数。 */
function stubRecognition(){
  const origAsr = ai.asr;
  const origExtract = ai.extract;
  const calls = { asr: 0 };
  ai.asr = function(){ calls.asr++; return Promise.resolve({ text: "纯牛奶", duration: 900 }); };
  ai.extract = function(){ return Promise.resolve({ raw: { name: "纯牛奶" } }); };
  return {
    calls: calls,
    restore: function(){ ai.asr = origAsr; ai.extract = origExtract; }
  };
}

test("R-001 · 连续三次录音：监听只注册一组，每次停止事件恰好一次识别请求", async () => {
  const wxStub = makeAccumWxStub();
  const prevWx = global.wx;
  const recog = stubRecognition();
  global.wx = wxStub;
  try{
    helpers.resetModules();
    await helpers.loadStoredDB(wxStub, require("../utils/core.js").getDB()); // IF05: reporting requires confirmed readable data.
    wxStub.store[ai.KEY_STORAGE] = "sk-test";        // 假探针密钥（非真实），仅使 aiEnabled 为真
    const page = helpers.openAddPage(wxStub);
    for (let i = 0; i < 3; i++){
      startVoice(page);
      emit(wxStub, "stop", { tempFilePath: "/tmp/t" + i + ".aac", duration: 900 });
      await helpers.tick(4);
    }
    const h = wxStub.recorder.hooks;
    assert.equal(h.start.length, 1, "onStart 每页只注册一次（累积语义下实际注册数：" + h.start.length + "）");
    assert.equal(h.error.length, 1, "onError 每页只注册一次（实际：" + h.error.length + "）");
    assert.equal(h.stop.length, 1, "onStop 每页只注册一次（实际：" + h.stop.length + "）");
    assert.equal(recog.calls.asr, 3, "三次停止事件共发起 3 次识别（一次录音最多一次；旧行为：1+2+3=6 次）");
    assert.equal(wxStub.recorder.startCalls, 3, "录音本身正常发起 3 次");
    assert.equal(page.data.form.name, "纯牛奶", "识别结果照常回填（链路不回归）");
  } finally {
    recog.restore();
    global.wx = prevWx;
  }
});

test("R-001 · 离开再进入页面：旧页面回调不再写旧页面，识别只发生一次", async () => {
  const wxStub = makeAccumWxStub();
  const prevWx = global.wx;
  const recog = stubRecognition();
  global.wx = wxStub;
  try{
    helpers.resetModules();
    await helpers.loadStoredDB(wxStub, require("../utils/core.js").getDB()); // IF05: reporting requires confirmed readable data.
    wxStub.store[ai.KEY_STORAGE] = "sk-test";
    const page1 = helpers.openAddPage(wxStub);
    startVoice(page1);
    emit(wxStub, "start", {});
    assert.equal(page1.data.recording, true, "前置：录音态已置位");
    // 卸载后旧页面是否还被写：给 page1.setData 包计数器（onUnload 之后才数）
    let staleWrites = 0;
    const origSetData = page1.setData;
    page1.setData = function(v){ staleWrites++; origSetData.call(this, v); };
    page1.onUnload();                               // ← 离页
    const page2 = helpers.openAddPage(wxStub);      // ← 再进入（新实例，同一 App 级单例）
    startVoice(page2);
    emit(wxStub, "stop", { tempFilePath: "/tmp/new.aac", duration: 700 });
    await helpers.tick(4);
    assert.equal(recog.calls.asr, 1, "只有新页面的一次识别（旧行为：旧页面的监听仍在，也发一次 = 2 次）");
    assert.equal(staleWrites, 0, "旧页面在卸载后不得再被 setData（离页不更新旧页面）");
    assert.equal(page2.data.form.name, "纯牛奶", "新页面链路完好：识别结果回填");
    assert.ok(page2.data.voiceResult, "新页面正常弹出结果浮层");
  } finally {
    recog.restore();
    global.wx = prevWx;
  }
});

test("R-001 · 录音进行中离页：主动停止录音，迟到的停止事件不触发识别", async () => {
  const wxStub = makeAccumWxStub();
  const prevWx = global.wx;
  const recog = stubRecognition();
  global.wx = wxStub;
  try{
    helpers.resetModules();
    await helpers.loadStoredDB(wxStub, require("../utils/core.js").getDB()); // IF05: reporting requires confirmed readable data.
    wxStub.store[ai.KEY_STORAGE] = "sk-test";
    const page = helpers.openAddPage(wxStub);
    startVoice(page);
    emit(wxStub, "start", {});
    assert.equal(page.data.recording, true, "前置：录音态已置位");
    page.onUnload();                                // ← 录音中离页
    assert.equal(wxStub.recorder.stopCalls, 1, "离页时主动 stop（不留后台录音；旧行为：0 次）");
    emit(wxStub, "stop", { tempFilePath: "/tmp/late.aac", duration: 300 });   // 平台随后派发停止事件
    await helpers.tick(4);
    assert.equal(recog.calls.asr, 0, "已卸载页面的停止事件不得发起识别（付费请求）");
    assert.equal(page.data.recording, true, "旧页面状态不被回调改写（保持离页瞬间；旧行为：被置回 false）");
  } finally {
    recog.restore();
    global.wx = prevWx;
  }
});

test("R-001 · onError 同规则：三次录音后一次错误事件只报一次「没听清」", async () => {
  const wxStub = makeAccumWxStub();
  const prevWx = global.wx;
  const recog = stubRecognition();
  global.wx = wxStub;
  try{
    helpers.resetModules();
    await helpers.loadStoredDB(wxStub, require("../utils/core.js").getDB()); // IF05: reporting requires confirmed readable data.
    wxStub.store[ai.KEY_STORAGE] = "sk-test";
    const page = helpers.openAddPage(wxStub);
    for (let i = 0; i < 3; i++) startVoice(page);
    emit(wxStub, "error", { errMsg: "record fail" });
    await helpers.tick(4);
    assert.equal(wxStub.recorder.hooks.error.length, 1, "onError 每页只注册一次（实际：" + wxStub.recorder.hooks.error.length + "）");
    const empties = wxStub.pending.events.filter(e => e.name === "voice_result" && e.payload.result === "empty");
    assert.equal(empties.length, 1, "一次错误事件恰好一次 empty 上报（旧行为：累积 3 个回调报 3 次）");
    assert.equal(page.data.voiceResult && page.data.voiceResult.kind, "empty", "浮层状态只体现一次「没听清」");
    assert.equal(recog.calls.asr, 0, "错误路径不发起识别请求");
  } finally {
    recog.restore();
    global.wx = prevWx;
  }
});
