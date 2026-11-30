// ============================================================================
// cc_helper_app/tool/l1_golden/cases/storage_cases.mjs —— `storage.js` 编排层的金样本用例生成
// ----------------------------------------------------------------------------
// 【权威口径】输入与期望输出都来自原 JS 实现（miniprogram/utils/storage.js）。
// 【id 形态】`storage/<fn>[#<序号>]`。
//
// 【wx 桩】照搬小程序 A 类测试（`storage.test.js` 等）同款磁盘桩：
//   · `getStorage` 缺键 → 走 `fail`（→ runtime 的「枚举证明缺席」路径）；
//   · `setStorage` 异步、`setStorageSync` 同步（影子键）；
//   · `removeStorage` 删除；
//   · `getStorageInfo` 给键枚举（**缺席的唯一证明来源**）。
//
// ⚠️ **每个用例都用全新模块实例**（storage.js 有模块级状态：readState /
//   EVER_ADDED / FAV_HINT_OFF / writeChain）→ 必须清 require 缓存后重新 require。
// ============================================================================

import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const utilsDir = path.resolve(__dirname, '../source/utils');

const LS_KEY = 'shelf-life-manager-v1';
const PREFS_KEY = LS_KEY + '_prefs';
const CORRUPTED_KEY = LS_KEY + '_corrupted';
const TODO_KEY = 'shelf-life-manager-v1_todo';
const AI_KEY = 'shelf-life-manager-v1_aikey';
const UNDO_KEY = LS_KEY + '_clear_undo';

/**
 * 磁盘桩（照搬 A 类测试同款）。
 *
 * ⚠️ **批 7 · F5（故障注入旋钮）**：D-221 journal 协议有多个**失败分支**
 *   （写 journal 失败 / 删槽失败 / 删 journal 失败），金样本必须能打到它们。
 *   → 加 `knobs`：**默认全关** → 既有 30 条用例行为**逐字不变**。
 *   · `failWriteKeys`  : 这些键的 `setStorage` 失败（写不进）；
 *   · `failRemoveKeys` : 这些键的 `removeStorage` 失败（删不掉）。
 */
function makeDiskWx(disk, knobs) {
  const d = disk || {};
  const k = knobs || {};
  const calls = { writes: [], syncWrites: [], toasts: [], warns: [], order: [] };
  return {
    disk: d,
    calls,
    getStorage(arg) {
      if (d[arg.key] === undefined) {
        arg.fail && arg.fail({ errMsg: 'getStorage:fail data not found' });
        return;
      }
      arg.success && arg.success({ data: d[arg.key] });
    },
    getStorageInfo(arg) { arg.success({ keys: Object.keys(d) }); },
    setStorage(arg) {
      calls.writes.push(arg.key);
      calls.order.push('async:' + arg.key);
      if (arg.key === '__fail__') { arg.fail && arg.fail({ errMsg: 'injected' }); return; }
      // ⚠️ 批 7 · F5：可注入的**写失败**（journal 写不进分支）。
      if (k.failWriteKeys && k.failWriteKeys.indexOf(arg.key) >= 0) {
        arg.fail && arg.fail({ errMsg: 'injected write fail' });
        return;
      }
      d[arg.key] = arg.data;
      arg.success && arg.success({});
    },
    setStorageSync(key, data) { calls.syncWrites.push(key); d[key] = data; },
    removeStorage(arg) {
      // ⚠️ 批 7 · F5：可注入的**删失败**（删槽 / 删 journal 分支）。
      if (k.failRemoveKeys && k.failRemoveKeys.indexOf(arg.key) >= 0) {
        arg.fail && arg.fail({ errMsg: 'injected remove fail' });
        return;
      }
      delete d[arg.key];
      arg.success && arg.success({});
    },
    getStorageSync(key) { return d[key] === undefined ? '' : d[key]; },
    removeStorageSync(key) { delete d[key]; },
    showToast(arg) { calls.toasts.push(arg.title); },
    reportEvent() {},
    reLaunch() {},
  };
}

/** 全新模块环境（清缓存 + 换 wx 桩）。 */
function freshEnv(disk, knobs) {
  for (const k of Object.keys(require.cache)) {
    if (k.includes('/cc_helper_app/tool/l1_golden/source/utils/')) delete require.cache[k];
  }
  const wx = makeDiskWx(disk, knobs);
  global.wx = wx;
  const storage = require(path.join(utilsDir, 'storage.js'));
  const core = require(path.join(utilsDir, 'core.js'));
  return { storage, core, wx };
}

/** 排序后的键列表（比较用；键集合与顺序无关）。 */
function keysOf(obj) {
  return Object.keys(obj).sort();
}

let counter = 0;
function c(fn, kind, input, output) {
  return { id: `storage/${fn}#${counter += 1}`, fn, kind, input, output };
}

/** 一份 v5 主键 + 影子键的磁盘。 */
function seedDisk() {
  const db = {
    schemaVersion: 5,
    threshold: 15,
    notify: true,
    dnd: false,
    analytics: false,
    continuousMode: true,
    categories: [
      { id: 'c_cos', name: '化妆品', def: true, order: 1 },
      { id: 'c_food', name: '食品', def: true, order: 2 },
      { id: 'c_med', name: '药品', def: true, order: 3 },
    ],
    items: [
      { id: 'i1', name: '牛奶', cat: 'c_food', prod: '2026-11-01', shelfVal: 30, shelfUnit: 'd' },
    ],
    weights: [],
    weightSettings: { unit: 'kg', heightCm: null, targetWeightG: null, targetDate: '', onboarded: false },
    ledgerEntries: [],
    deviceId: 'd-seed',
    lastCategory: 'c_food',
    lastShelfByCat: {},
  };
  return {
    [LS_KEY]: JSON.stringify(db),
    [PREFS_KEY]: JSON.stringify({ analytics: false, notify: true, dnd: false, threshold: 15, everAdded: 7, favHintOff: true, deviceId: 'd-seed' }),
  };
}

export async function storageCases() {
  const out = [];

  // ── load ───────────────────────────────────────────────────────────────
  {
    const { storage } = freshEnv(seedDisk());
    const r = await storage.load();
    out.push(c('load', 'normal', { disk: 'seeded' }, {
      state: r.state,
      writable: r.writable,
      corrupted: r.corrupted,
      deviceIdFresh: r.deviceIdFresh,
      dbKeys: keysOf(r.db),
      itemCount: r.db.items.length,
      deviceId: r.db.deviceId,
      everAdded: storage.getEverAdded(),
      favHintOff: storage.getFavHintOff(),
    }));
  }
  {
    const { storage } = freshEnv({});
    const r = await storage.load();
    out.push(c('load', 'boundary', { disk: 'empty' }, {
      state: r.state,
      writable: r.writable,
      corrupted: r.corrupted,
      deviceIdFresh: r.deviceIdFresh,
      dbKeys: keysOf(r.db),
      itemCount: r.db.items.length,
    }));
  }
  {
    const { storage } = freshEnv({ [LS_KEY]: '{ 这不是 JSON' });
    const r = await storage.load();
    out.push(c('load', 'failure', { disk: 'corrupted' }, {
      state: r.state,
      writable: r.writable,
      corrupted: r.corrupted,
      loadError: !!r.loadError,
    }));
  }
  {
    // 合法 JSON 但结构错（items 不是数组）→ **同样判损坏**
    const { storage } = freshEnv({ [LS_KEY]: JSON.stringify({ schemaVersion: 5, items: 'x' }) });
    const r = await storage.load();
    out.push(c('load', 'failure', { disk: 'structurallyBad' }, {
      state: r.state,
      writable: r.writable,
      corrupted: r.corrupted,
    }));
  }
  {
    const { storage } = freshEnv({ [LS_KEY]: JSON.stringify({ schemaVersion: 99, items: [] }) });
    const r = await storage.load();
    out.push(c('load', 'failure', { disk: 'badVersion' }, {
      state: r.state,
      writable: r.writable,
      corrupted: r.corrupted,
    }));
  }
  {
    // 受保护恢复：沿用影子键里的 deviceId 与隐私偏好
    const { storage } = freshEnv({
      [LS_KEY]: '{ 这不是 JSON',
      [PREFS_KEY]: JSON.stringify({ deviceId: 'd-old', analytics: false, notify: false }),
    });
    const r = await storage.load({ recoverCorrupted: true });
    out.push(c('load', 'boundary', { disk: 'recover' }, {
      state: r.state,
      writable: r.writable,
      corrupted: r.corrupted,
      deviceId: r.db && r.db.deviceId,
      analytics: r.db && r.db.analytics,
      notify: r.db && r.db.notify,
      dbKeys: r.db ? keysOf(r.db) : null,
    }));
  }

  // ── save ───────────────────────────────────────────────────────────────
  {
    const { storage, core, wx } = freshEnv(seedDisk());
    await storage.load();
    const ok = await storage.save(core.getDB(), false);
    out.push(c('save', 'normal', { disk: 'seeded' }, {
      ok,
      writes: wx.calls.writes.slice(),
      syncWrites: wx.calls.syncWrites.slice(),
      mainHasDeviceId: JSON.parse(wx.disk[LS_KEY]).deviceId,
      prefsHasDeviceId: JSON.parse(wx.disk[PREFS_KEY]).deviceId,
      prefsEverAdded: JSON.parse(wx.disk[PREFS_KEY]).everAdded,
    }));
  }
  {
    // 主键写失败 → 返回 false
    const { storage, core, wx } = freshEnv(seedDisk());
    await storage.load();
    wx.setStorage = function (arg) {
      wx.calls.writes.push(arg.key);
      arg.fail && arg.fail({ errMsg: 'setStorage:fail quota' });
    };
    const ok = await storage.save(core.getDB(), false);
    out.push(c('save', 'failure', { disk: 'seeded', failMain: true }, {
      ok,
      writes: wx.calls.writes.slice(),
    }));
  }
  {
    // quiet 失败 → 不弹 toast，但必须 console.warn
    const { storage, core, wx } = freshEnv(seedDisk());
    await storage.load();
    const warns = [];
    const prevWarn = console.warn;
    console.warn = function () { warns.push(Array.prototype.slice.call(arguments).join(' ')); };
    wx.setStorage = function (arg) {
      wx.calls.writes.push(arg.key);
      arg.fail && arg.fail({ errMsg: 'setStorage:fail quota' });
    };
    const ok = await storage.save(core.getDB(), true);
    console.warn = prevWarn;
    out.push(c('save', 'failure', { disk: 'seeded', failMain: true, quiet: true }, {
      ok,
      warned: warns.length > 0,
      toasts: wx.calls.toasts.slice(),
    }));
  }

  // ── commit ─────────────────────────────────────────────────────────────
  {
    const { storage, core } = freshEnv(seedDisk());
    await storage.load();
    const ok = await storage.commit(function () {
      core.getDB().items.push({ id: 'i2', name: 'x' });
      return storage.save(core.getDB(), true);   // ⚠️ apply 必须返回 save() 的 Promise
    });
    out.push(c('commit', 'normal', { disk: 'seeded' }, {
      ok,
      itemCount: core.getDB().items.length,
    }));
  }
  {
    // 失败 → 快照式回滚（**不是自减**）
    const { storage, core, wx } = freshEnv(seedDisk());
    await storage.load();
    const prevSet = wx.setStorage;
    wx.setStorage = function (arg) {
      wx.calls.writes.push(arg.key);
      arg.fail && arg.fail({ errMsg: 'setStorage:fail quota' });
    };
    const ok = await storage.commit(function () {
      core.getDB().items.push({ id: 'i2', name: 'x' });
      return storage.save(core.getDB(), true);
    });
    wx.setStorage = prevSet;
    out.push(c('commit', 'failure', { disk: 'seeded', failMain: true }, {
      ok,
      itemCount: core.getDB().items.length,
      everAdded: storage.getEverAdded(),
    }));
  }
  {
    // apply 抛异常 → 同样回滚，不崩
    const { storage, core } = freshEnv(seedDisk());
    await storage.load();
    const ok = await storage.commit(function () { throw new Error('boom'); });
    out.push(c('commit', 'failure', { disk: 'seeded', applyThrows: true }, {
      ok,
      itemCount: core.getDB().items.length,
    }));
  }

  // ── clearAll ───────────────────────────────────────────────────────────
  {
    const disk = seedDisk();
    disk[CORRUPTED_KEY] = '{ 坏副本';
    disk[AI_KEY] = 'sk-secret';
    disk[TODO_KEY] = JSON.stringify({ version: 1, tasks: [], updatedAt: 0 });
    const { storage, core, wx } = freshEnv(disk);
    await storage.load();
    const r = await storage.clearAll();
    out.push(c('clearAll', 'normal', { disk: 'seededWithExtras' }, {
      ok: r.ok,
      mainDeleted: r.mainDeleted,
      status: r.status,
      remainingKeys: Object.keys(wx.disk).sort(),
      itemCount: core.getDB().items.length,
      categoryCount: core.getDB().categories.length,
    }));
  }
  {
    // 主键删除失败 → 附属键都还在（**不得先删附属再删主键**）
    const disk = seedDisk();
    disk[CORRUPTED_KEY] = '{ 坏副本';
    // ⚠️ 待办与密钥键**不在这个磁盘里**（对照 clearAll#13 的 extras 场景）
    const { storage, wx } = freshEnv(disk);
    await storage.load();
    wx.removeStorage = function (arg) {
      if (arg.key === LS_KEY) { arg.fail && arg.fail({ errMsg: 'removeStorage:fail' }); return; }
      delete wx.disk[arg.key];
      arg.success && arg.success({});
    };
    const r = await storage.clearAll();
    out.push(c('clearAll', 'failure', { disk: 'seeded', failMainRemove: true }, {
      ok: r.ok,
      mainDeleted: r.mainDeleted,
      status: r.status,
      failures: (r.failures || []).slice(),
      remainingKeys: Object.keys(wx.disk).sort(),
    }));
  }

  // ── exportBackup ───────────────────────────────────────────────────────
  {
    const disk = seedDisk();
    disk[TODO_KEY] = JSON.stringify({
      version: 1,
      updatedAt: 1700000000000,
      tasks: [{ id: 't1', title: '交周报', dueISO: '2026-11-25', repeat: '', note: '', source: 'manual', done: false, doneAt: null, createdAt: '2026-11-22T00:00:00.000Z' }],
    });
    const { storage } = freshEnv(disk);
    const r = await storage.exportBackup(1700000000000);
    const payload = r.json ? JSON.parse(r.json) : null;
    out.push(c('exportBackup', 'normal', { disk: 'seededWithTodo' }, {
      ok: r.ok,
      reason: r.reason,
      todoState: r.todoState,
      keys: payload ? Object.keys(payload).sort() : null,
      todoKeys: payload && payload.todo ? Object.keys(payload.todo).sort() : null,
      todoTaskCount: payload && payload.todo ? payload.todo.tasks.length : null,
      todoUpdatedAt: payload && payload.todo ? payload.todo.updatedAt : null,
    }));
  }
  {
    // 待办读盘错误态（损坏）→ **备份失败退出**，不得以空数组冒充
    const disk = seedDisk();
    disk[TODO_KEY] = '{ 这不是 JSON';
    const { storage } = freshEnv(disk);
    const r = await storage.exportBackup();
    out.push(c('exportBackup', 'failure', { disk: 'todoCorrupted' }, {
      ok: r.ok,
      reason: r.reason,
      todoState: r.todoState,
    }));
  }
  {
    // 待办**合法空态** → 备份成功，tasks 为空数组
    const { storage } = freshEnv(seedDisk());
    const r = await storage.exportBackup();
    const payload = r.json ? JSON.parse(r.json) : null;
    out.push(c('exportBackup', 'boundary', { disk: 'noTodo' }, {
      ok: r.ok,
      reason: r.reason,
      todoState: r.todoState,
      todoTaskCount: payload && payload.todo ? payload.todo.tasks.length : null,
    }));
  }


  // ── save：主键成功后影子键才写（**顺序是可保证的事实**） ─────────────────
  {
    const { storage, core, wx } = freshEnv(seedDisk());
    await storage.load();
    await storage.save(core.getDB(), false);
    out.push(c('saveOrder', 'normal', { disk: 'seeded' }, {
      ok: true,
      order: wx.calls.order.slice(),
      writes: wx.calls.writes.length,
      syncWrites: wx.calls.syncWrites.length,
    }));
  }

  // ── save：主键失败 → 弹失败提示（非 quiet） ──────────────────────────────
  {
    const { storage, core, wx } = freshEnv(seedDisk());
    await storage.load();
    wx.setStorage = function (arg) {
      wx.calls.writes.push(arg.key);
      arg.fail && arg.fail({ errMsg: 'setStorage:fail quota' });
    };
    const ok = await storage.save(core.getDB(), false);
    out.push(c('saveFail', 'failure', { disk: 'seeded', failMain: true }, {
      ok,
      toast: wx.calls.toasts.length > 0,
      syncWrites: wx.calls.syncWrites.length,
    }));
  }

  // ── commit：成功 → 只弹成功提示 ──────────────────────────────────────────
  {
    const { storage, core, wx } = freshEnv(seedDisk());
    await storage.load();
    const ok = await storage.commit(function () {
      core.getDB().items.push({ id: 'i2', name: 'x' });
      return storage.save(core.getDB(), true);
    }, '保存成功');
    out.push(c('commitToast', 'normal', { disk: 'seeded' }, {
      ok,
      toastCount: wx.calls.toasts.length,
      toastIsOk: wx.calls.toasts.length > 0 && wx.calls.toasts[0] === '保存成功',
      itemCount: core.getDB().items.length,
    }));
  }

  // ── commit：失败 → 快照式回滚 + 弹失败提示（不弹成功提示） ────────────────
  {
    const { storage, core, wx } = freshEnv(seedDisk());
    await storage.load();
    wx.setStorage = function (arg) {
      wx.calls.writes.push(arg.key);
      arg.fail && arg.fail({ errMsg: 'setStorage:fail quota' });
    };
    const ok = await storage.commit(function () {
      core.getDB().items.push({ id: 'i2', name: 'x' });
      return storage.save(core.getDB(), true);
    }, '保存成功');
    out.push(c('commitFail', 'failure', { disk: 'seeded', failMain: true }, {
      ok,
      toastCount: wx.calls.toasts.length,
      itemCount: core.getDB().items.length,
      everAdded: storage.getEverAdded(),
    }));
  }

  // ── commit：apply 抛异常 → 回滚 + 失败提示（不崩） ───────────────────────
  {
    const { storage, core, wx } = freshEnv(seedDisk());
    await storage.load();
    const ok = await storage.commit(function () { throw new Error('boom'); });
    out.push(c('commitThrows', 'failure', { disk: 'seeded' }, {
      ok,
      toastCount: wx.calls.toasts.length,
      itemCount: core.getDB().items.length,
      everAdded: storage.getEverAdded(),
    }));
  }

  // ── 迁移链：v2 / v3 / v4 → v5（其余键原样透传） ─────────────────────────
  for (const v of [2, 3, 4]) {
    const disk = {};
    disk[LS_KEY] = JSON.stringify({
      schemaVersion: v,
      threshold: 15,
      items: [{ id: 'i1', name: 'x', prod: '2026-01-01', shelfVal: 1.5 }],
      defaultTool: 'expiry',
    });
    const { storage } = freshEnv(disk);
    const r = await storage.load();
    out.push(c('migrateChain', 'normal', { disk: 'v' + v }, {
      state: r.state,
      schemaVersion: r.db.schemaVersion,
      hasDefaultTool: Object.prototype.hasOwnProperty.call(r.db, 'defaultTool'),
      itemCount: r.db.items.length,
      dbKeys: keysOf(r.db),
    }));
  }

  // ── deviceId：首次生成 → 落盘后稳定 ────────────────────────────────────
  {
    const { storage, core } = freshEnv(seedDisk());
    const r = await storage.load();
    out.push(c('deviceId', 'normal', { disk: 'seeded' }, {
      deviceIdFresh: r.deviceIdFresh,
      deviceId: r.db.deviceId,
      isGenerated: typeof r.db.deviceId === 'string' && r.db.deviceId.length > 0,
    }));
  }
  {
    const { storage } = freshEnv(seedDisk());
    await storage.load();
    const r2 = await storage.load();
    out.push(c('deviceId', 'normal', { disk: 'seeded', reload: true }, {
      deviceIdFresh: r2.deviceIdFresh,
      deviceId: r2.db.deviceId,
    }));
  }
  {
    // 空存储 → 首次冷启动标识已落盘（第二次冷启动标识稳定）
    const { storage } = freshEnv({});
    const r = await storage.load();
    const first = r.db.deviceId;
    const wx = global.wx;
    const disk2 = {};
    disk2[LS_KEY] = wx.disk[LS_KEY];
    const { storage: storage2 } = freshEnv(disk2);
    const r2 = await storage2.load();
    out.push(c('deviceId', 'normal', { disk: 'empty', reload: true }, {
      deviceIdFresh: r.deviceIdFresh,
      firstIsNonEmpty: typeof first === 'string' && first.length > 0,
      secondDeviceId: r2.db.deviceId,
      stable: r2.db.deviceId === first,
    }));
  }

  // ── migrate（经 load 的白名单合并） ─────────────────────────────────────
  {
    const v1 = {
      schemaVersion: 1,
      threshold: 15,
      items: [{ id: 'i1', name: 'x', prod: '2026-01-01', shelfVal: 1.5, alerted: 'T|3', ack: 1 }],
      defaultTool: 'expiry',
    };
    const { storage } = freshEnv({ [LS_KEY]: JSON.stringify(v1) });
    const r = await storage.load();
    out.push(c('migrate', 'boundary', { disk: 'v1' }, {
      state: r.state,
      schemaVersion: r.db.schemaVersion,
      dbKeys: keysOf(r.db),
      item: r.db.items[0],
    }));
  }
  {
    const v5 = {
      schemaVersion: 5,
      threshold: 7,
      items: [],
      defaultTool: 'expiry',
    };
    const { storage } = freshEnv({ [LS_KEY]: JSON.stringify(v5) });
    const r = await storage.load();
    out.push(c('migrate', 'boundary', { disk: 'v5WithLegacyKey' }, {
      state: r.state,
      schemaVersion: r.db.schemaVersion,
      dbKeys: keysOf(r.db),
      hasDefaultTool: Object.prototype.hasOwnProperty.call(r.db, 'defaultTool'),
    }));
  }

  // ── clearJournal：D-221 持久 undo journal 的**六个分支** ────────────────
  // 【批 7 · F5】这六条是 **JS 权威实现** 的实跑结果（Dart 侧逐字对齐）。
  //   ⚠️ **偏好字段不进对照**（AD-014）：Android 的「清空全部」**保留用户偏好**
  //     （清数据 ≠ 恢复出厂设置；主理人裁定），JS 会重置为默认值 →
  //     两者在偏好字段上**有意不同** → 该字段**豁免**，只对照状态与键集合。
  {
    /** 一份带四模块 + 密钥 + 损坏副本的盘面（六条用例同款）。 */
    function journalDisk() {
      const disk = seedDisk();
      disk[CORRUPTED_KEY] = '{ 坏副本';
      disk[AI_KEY] = 'sk-secret';
      disk[TODO_KEY] = JSON.stringify({ version: 1, tasks: [], updatedAt: 0 });
      return disk;
    }
    /** 一份合法 journal（模拟上次清空中途断电留下的东西）。 */
    function journalPayload(mainValue) {
      return JSON.stringify({
        version: 1,
        kind: 'clearAllUndo',
        operationId: 'clear-node-golden',
        createdAt: 1700000000000,
        entries: [
          { slot: 'main', present: true, value: mainValue },
          { slot: 'prefs', present: true, value: disk_prefs_value() },
          { slot: 'aiKey', present: false },
          { slot: 'todo', present: false },
          { slot: 'corrupted', present: false },
        ],
      });
    }
    function disk_prefs_value() {
      return JSON.stringify({ analytics: false, notify: true, dnd: false, threshold: 15, everAdded: 7, favHintOff: true, deviceId: 'd-seed' });
    }
    /** 六条用例共用的输出形状（**不含偏好字段** —— 见上）。 */
    function shape(r, disk) {
      return {
        ok: r.ok,
        mainDeleted: r.mainDeleted,
        status: r.status,
        reason: r.reason,
        failures: (r.failures || []).slice(),
        recoveryRequired: !!r.recoveryRequired,
        remainingKeys: Object.keys(disk).sort(),
      };
    }

    /**
     * clearJournal 的**独立序号**（1..6）。
     *
     * ⚠️ **为什么不用全局计数器**：全局计数器会让**既有 30 条用例的 id 全部改号**
     *   （`storage/exportBackup#15` → `#21` …）→ 别的实例 / 走查报告里引用的
     *   具体 id 全部失效。→ 本组用**自己的序号**，既有 id **一字不动**。
     */
    let journalSeq = 0;
    const cj = (kind, input, output) => {
      journalSeq += 1;
      return { id: `storage/clearJournal#${journalSeq}`, fn: 'clearJournal', kind, input, output };
    };

    // S1 正常清空（**删 journal = 提交**）
    {
      const disk = journalDisk();
      const { storage } = freshEnv(disk);
      await storage.load();
      const r = await storage.clearAll();
      out.push(cj('normal', { scenario: 'normal' }, shape(r, disk)));
    }
    // S2 删主键失败 → 附属键都不删（**不得先删附属再删主键**）
    {
      const disk = journalDisk();
      const { storage } = freshEnv(disk, { failRemoveKeys: [LS_KEY] });
      await storage.load();
      const r = await storage.clearAll();
      out.push(cj('failure', { scenario: 'mainRemoveFail' }, shape(r, disk)));
    }
    // S3 删附属键（todo）失败 → **按 journal 回滚**（已删槽位还原）
    {
      const disk = journalDisk();
      const { storage } = freshEnv(disk, { failRemoveKeys: [TODO_KEY] });
      await storage.load();
      const r = await storage.clearAll();
      out.push(cj('failure', { scenario: 'attachedRemoveFail' }, shape(r, disk)));
    }
    // S4 写 journal 失败 → 什么都没删
    {
      const disk = journalDisk();
      const { storage } = freshEnv(disk, { failWriteKeys: [UNDO_KEY] });
      await storage.load();
      const r = await storage.clearAll();
      out.push(cj('failure', { scenario: 'journalWriteFail' }, shape(r, disk)));
    }
    // S5 删 journal 失败 → journal 仍在 → 回滚 → 回滚后仍删不掉 → 待恢复
    {
      const disk = journalDisk();
      const { storage } = freshEnv(disk, { failRemoveKeys: [UNDO_KEY] });
      await storage.load();
      const r = await storage.clearAll();
      out.push(cj('failure', { scenario: 'journalRemoveFail' }, shape(r, disk)));
    }
    // S6 入口 prior journal 存在 → **恢复优先于一切用户操作**（本次清空被消费掉）
    {
      const disk = journalDisk();
      const { storage, wx } = freshEnv(disk);
      await storage.load();
      // ⚠️ **装载之后再放 journal**：JS 侧 `load()` 不消费 journal（恢复是显式口），
      //   Dart 侧在 `load()` 里自动恢复（Android 特有触发时机，见 Dart 注释）→
      //   要与 JS 对照「清空请求发生时 prior 仍在」这一条 → 两侧都在装载后放。
      wx.disk[UNDO_KEY] = journalPayload(wx.disk[LS_KEY]);
      const r = await storage.clearAll();
      out.push(cj('failure', { scenario: 'priorJournal' }, shape(r, disk)));
    }
  }

  return out;
}
