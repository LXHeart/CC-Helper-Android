/**
 * L1 单测 · 页面驱动共享桩（2026-10-25 审查批次 2 回归的公共设施）
 * ============================================================================
 * 给 CR-003 / CR-005 / CR-006 / CR-010 / CR-013 的回归测试共用：
 * - `makeWxStub()`：隔离的 wx 模拟（存储可手动 gate 写完成、toast/跳转/埋点全记录）；
 * - `loadPage(rel)`：捕获 `Page({...})` 定义 → 构造带 `setData`（支持 `a.b` 路径键）的实例；
 * - `baseDB()`：带设备字段的最小合法 DB；
 * - `tick()`：排空微任务（写队列 / then 链）。
 *
 * ⚠️ 文件名**不带 `.test.js`** → 不被 `node --test` 的 glob 收集，也不计入
 *   `tools/docnums.js` 的测试文件数；各 `*.test.js` 以相对路径 require 本文件，
 *   仍满足「node --test <该文件> 可独立运行」。
 */
"use strict";

const path = require("node:path");
const core = require("../utils/core.js");
const storage = require("../utils/storage.js");

const ROOT = path.resolve(__dirname, "..");

/** 隔离 wx 桩。`opts.gateWrites = true` 时 setStorage 不自动完成（测试手动裁决交错）。 */
function makeWxStub(opts){
  opts = opts || {};
  const store = {};
  const pending = { writes: [], toasts: [], tabs: [], events: [], modals: [] };
  const wx = {
    store: store,
    pending: pending,
    getStorage(arg){
      if (store[arg.key] === undefined){ arg.fail && arg.fail({ errMsg: "getStorage:fail data not found" }); return; }
      arg.success && arg.success({ data: store[arg.key] });
    },
    getStorageInfo(arg){
      if (opts.failStorageInfo){ arg.fail && arg.fail({ errMsg: "getStorageInfo:fail synthetic" }); return; }
      arg.success && arg.success({ keys: Object.keys(store) });
    },
    setStorage(arg){
      if (opts.gateWrites){ pending.writes.push(arg); return; }   // 手动 gate：交错可控
      store[arg.key] = arg.data;
      arg.success && arg.success({});
    },
    setStorageSync(key, data){ store[key] = data; },
    getStorageSync(key){ return store[key] === undefined ? "" : store[key]; },
    removeStorageSync(key){ delete store[key]; },
    removeStorage(arg){ delete store[arg.key]; arg.success && arg.success({}); },
    showToast(arg){ pending.toasts.push(arg.title); },
    showModal(arg){
      pending.modals.push(arg);
      if (opts.modal === "cancel" && arg.fail) { arg.fail({}); return; }
      arg.success && arg.success({ confirm: true, cancel: false });
    },
    reportEvent(name, p){ pending.events.push({ name: name, payload: p }); },
    setNavigationBarTitle(){},
    // —— 语音 / OCR 链路的桩（按需触发，默认静默）——
    authorize(arg){ arg.success && arg.success({}); },
    getRecorderManager(){
      const rec = { _hooks: {},
        start(){}, stop(){ rec._hooks.onStop && rec._hooks.onStop({ tempFilePath: "/tmp/t.aac", duration: 900 }); },
        onStart(f){ rec._hooks.onStart = f; }, onError(f){ rec._hooks.onError = f; }, onStop(f){ rec._hooks.onStop = f; } };
      return rec;
    },
    compressImage(arg){ arg.success && arg.success({ compressedFilePath: arg.src }); },
    getFileSystemManager(){
      return { readFile(arg){ arg.success && arg.success({ data: new ArrayBuffer(8) }); } };
    },
    arrayBufferToBase64(){ return "c3R1Yg=="; },
    uploadFile(arg){ arg.success && arg.success({ statusCode: 200, data: JSON.stringify({ text: "" }) }); },
    request(arg){ arg.success && arg.success({ statusCode: 200, data: { choices: [{ message: { content: "" } }] } }); },
    chooseMedia(arg){ arg.success && arg.success({ tempFiles: [{ tempFilePath: "/tmp/p.jpg" }] }); },
    openSetting(arg){ arg.complete && arg.complete({}); }
  };
  return wx;
}

/** 捕获 Page 定义并构造可驱动实例（setData 支持 `a.b` 路径键；方法来自定义对象原型链）。 */
function loadPage(rel){
  const file = path.join(ROOT, rel);
  let def;
  global.Page = function(p){ def = p; };
  delete require.cache[require.resolve(file)];
  require(file);
  const page = Object.assign(Object.create(def), {
    data: structuredClone(def.data || {}),
    setData(values){
      for (const [k, v] of Object.entries(values)){
        const parts = k.split(".");
        let o = this.data;
        for (let i = 0; i < parts.length - 1; i++) o = o[parts[i]];
        o[parts[parts.length - 1]] = v;
      }
    }
  });
  return page;
}

/**
 * getApp 桩：globalData.ready 立即兑现（页面 onLoad → init 同步可达）。
 *
 * ⚠️ **r39 · 桩必须支持 `.catch`**（UX-A-29 落地后页面普遍是 `ready.then(...).catch(...)`）：
 *   原桩 `ready` 只是个 `{then(fn){fn();}}` 的裸对象，**没有 `.catch`** →
 *   页面一执行 `.catch(...)` 就抛 `Cannot read properties of undefined (reading 'catch')`
 *   → 43 个测试全红（看起来像产品代码坏了，实际是**桩跟不上契约**）。
 *
 * ⚠️ **不能用 `Promise` 代替**（`Promise.resolve().then(fn)` 是**微任务** → 回调不在同步栈里跑）
 *   → 页面 `onLoad` 里的 `init()` 就不再同步可达 → 一大批依赖同步副作用的测试会失效。
 *   → 这里的桩是**同步兑现**的：`then(fn)` 直接调 `fn()`。
 *
 * ⚠️ **`.catch` 真的会触发**（不是空壳）：`then` 的回调抛错 → 进 catch →
 *   页面侧的「读盘失败 → 错误态」路径**测得到**（否则是静默的假绿）。
 */
function stubGetApp(opts){
  const o = opts || {};
  /** 可注入的失败开关：让测试能模拟「读盘 reject」。 */
  const shouldReject = !!o.reject;
  /** 记录最后一次进 catch 的错误（供测试断言）。 */
  const state = { caught: null };
  function makeReady(){
    return {
      then(fn){
        // ⚠️ **不抛错**：真 Promise 里 `then` 永不抛，错误是**拒绝**（由 `.catch` 接）
        //   → 桩若在 `then` 里 throw，链就断了 → `.catch` 永远不会被调用。
        // ⚠️ **必须返回可链式对象**（不是 `fn()` 的返回值）：页面的写法是
        //   `ready.then(...).catch(...)` → `then` 返回 undefined 会让 `.catch` 抛
        //   「Cannot read properties of undefined」。
        if (!shouldReject) fn();
        return makeReady();
      },
      catch(cb){
        if (shouldReject){
          const err = new Error("读盘失败（测试桩注入）");
          state.caught = err;
          if (typeof cb === "function") cb(err);
        }
        return makeReady();
      }
    };
  }
  global.getApp = function(){
    return { globalData: { ready: makeReady(), loadError: shouldReject } };
  };
  global.__readyStubState = state;
}

/** 带设备字段的最小合法 DB（clone 防串改）。 */
function baseDB(over){
  return Object.assign({
    schemaVersion: 2, threshold: 7, notify: true, dnd: false, analytics: true,
    continuousMode: true, deviceId: "d-test-00000001",
    categories: [
      { id: "c_food", name: "食品", def: true, order: 2 },
      { id: "c_med", name: "药品", def: true, order: 3 }
    ],
    lastCategory: null, lastShelfByCat: {}, items: []
  }, over || {});
}

/** 重置模块级状态（core 的 DB、storage 的两个模块级计数）。 */
function resetModules(db){
  core.setDB(db || baseDB());
  storage.setEverAdded(0);
  storage.setFavHintOff(false);
}

/** Seed the external store, then obtain write eligibility through production load.
 * resetModules intentionally remains memory-only: it must not bypass IF-project-05. */
async function loadStoredDB(wxStub, db){
  global.wx = wxStub;
  wxStub.store[storage.LS_KEY] = JSON.stringify(db);
  const result = await storage.load();
  if (!result.writable) throw new Error("Fixture did not establish writable storage: " + result.state);
  return result;
}

function tick(n){
  n = n || 1;
  let p = Promise.resolve();
  for (let i = 0; i < n; i++) p = p.then(function(){ return new Promise(function(r){ setImmediate(r); }); });
  return p;
}

/** 装载 add 页并完成 onLoad → init（返回页面实例）。
 *  ⚠️ 调用后 `global.wx` 保持为 `wxStub`（页面 / storage 的异步回调在兑现时才取全局 wx）——
 *    测试收尾自行还原（`withWx` 模式）。 */
function openAddPage(wxStub, query){
  global.wx = wxStub;
  stubGetApp();
  const page = loadPage("pages/add/index.js");
  page.onLoad(query || {});
  return page;
}

module.exports = { makeWxStub: makeWxStub, loadPage: loadPage, stubGetApp: stubGetApp,
                   baseDB: baseDB, resetModules: resetModules, loadStoredDB: loadStoredDB, tick: tick,
                   openAddPage: openAddPage, ROOT: ROOT };
