// ============================================================================
// cc_helper_app/tool/l1_golden/cases/todo_store_cases.mjs —— `todo-store.js` 的金样本用例
// ----------------------------------------------------------------------------
// 【权威口径】输入与期望输出都来自原 JS 实现（miniprogram/utils/todo-store.js）。
// 【id 形态】`todo-store/<fn>[#<序号>]`。
//
// 【wx 桩】照搬 `miniprogram/tests/todo-store.test.js` 同款磁盘桩：
//   · 键不存在 → `getStorage` 走 `fail`（**只有键枚举能证明缺席**）；
//   · `getStorageInfo` 给键枚举；`setStorage` 异步；`removeStorage` 删除。
//
// ⚠️ **每个场景都用全新模块实例**（todo-store.js 有模块级状态：writeChain /
//   clearing / DRAFTS）→ 必须清 require 缓存后重新 require。
// ============================================================================

import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const utilsDir = path.resolve(__dirname, '../source/utils');

const TODO_KEY = 'shelf-life-manager-v1_todo';

/** wx 桩（照搬 todo-store.test.js 同款）。 */
function makeWx(opts) {
  const o = opts || {};
  const store = {};
  const calls = { writes: [], removes: [] };
  return {
    store,
    calls,
    getStorage(arg) {
      if (store[arg.key] === undefined) {
        // ⚠️ **与真机同口径**：键不存在 → fail（不是 success + undefined）
        if (arg.fail) arg.fail({ errMsg: 'getStorage:fail data not found' });
        return;
      }
      if (arg.success) arg.success({ data: store[arg.key] });
    },
    getStorageInfo(arg) {
      if (o.failInfo) {
        arg.fail({ errMsg: 'getStorageInfo:fail synthetic' });
        return;
      }
      arg.success({ keys: Object.keys(store) });
    },
    setStorage(arg) {
      calls.writes.push(arg.key);
      if (o.failKey && o.failKey === arg.key) {
        if (arg.fail) arg.fail({ errMsg: 'setStorage:fail' });
        return;
      }
      store[arg.key] = arg.data;
      if (arg.success) arg.success({});
    },
    removeStorage(arg) {
      calls.removes.push(arg.key);
      delete store[arg.key];
      if (arg.success) arg.success({});
    },
    console: { warn() {} },
  };
}

/** 全新模块环境（清缓存 + 换 wx 桩）。 */
function freshEnv(opts) {
  for (const k of Object.keys(require.cache)) {
    if (k.includes('/cc_helper_app/tool/l1_golden/source/utils/')) delete require.cache[k];
  }
  const wx = makeWx(opts);
  global.wx = wx;
  const todoStore = require(path.join(utilsDir, 'todo-store.js'));
  const todo = require(path.join(utilsDir, 'todo.js'));
  return { todoStore, todo, wx };
}

/** 一条合法待办。 */
function oneTask(id) {
  return {
    id: id || 't1',
    title: '买菜',
    dueISO: '2026-10-30',
    repeat: '',
    note: '',
    done: false,
    source: 'manual',
  };
}

/** 读回待办键（**可能是对象也可能是 JSON 串** —— 两种都要认）。 */
function readTodo(wx) {
  const v = wx.store[TODO_KEY];
  if (v === undefined) return null;
  return typeof v === 'string' ? JSON.parse(v) : v;
}

/** 读回待办键（**可能是对象也可能是 JSON 串**；读不出来 → null）。 */
function readTodoSafe(wx) {
  const v = wx.store[TODO_KEY];
  if (v === undefined) return null;
  if (typeof v !== 'string') return v;
  try { return JSON.parse(v); } catch (e) { return null; }
}

/** 存储现状快照（**不含**写次数）。 */
function storedInfo(wx) {
  const v = readTodoSafe(wx);
  if (!v || !Array.isArray(v.tasks)) {
    return { storedVersion: null, storedTaskCount: null, storedTitles: [] };
  }
  return {
    storedVersion: v.version === undefined ? null : v.version,
    storedTaskCount: v.tasks.length,
    storedTitles: v.tasks.map((t) => t.title),
  };
}

let counter = 0;
function c(fn, kind, input, output) {
  return { id: `todo-store/${fn}#${counter += 1}`, fn, kind, input, output };
}

export async function todoStoreCases() {
  const out = [];

  // ── loadState：五态 ──────────────────────────────────────────────────────
  {
    const { todoStore } = freshEnv();
    const r = await todoStore.loadState();
    out.push(c('loadState', 'boundary', { disk: 'empty' }, {
      state: r.state,
      taskCount: r.tasks.length,
      titles: r.tasks.map((t) => t.title),
      ids: r.tasks.map((t) => t.id),
      envelopeIsNull: r.envelope === null,
      envelopeVersion: r.envelope ? r.envelope.version : null,
      envelopeUpdatedAt: r.envelope ? r.envelope.updatedAt : null,
      envelopeTaskCount: r.envelope ? r.envelope.tasks.length : null,
    }));
  }
  {
    const { todoStore } = freshEnv();
    const wx = global.wx;
    wx.store[TODO_KEY] = JSON.stringify({
      version: 1,
      updatedAt: 1700000000000,
      tasks: [oneTask('t1'), oneTask('t2')],
    });
    const r = await todoStore.loadState();
    out.push(c('loadState', 'normal', { disk: 'ok' }, {
      state: r.state,
      taskCount: r.tasks.length,
      titles: r.tasks.map((t) => t.title),
      ids: r.tasks.map((t) => t.id),
      envelopeIsNull: r.envelope === null,
      envelopeVersion: r.envelope ? r.envelope.version : null,
      envelopeUpdatedAt: r.envelope ? r.envelope.updatedAt : null,
      envelopeTaskCount: r.envelope ? r.envelope.tasks.length : null,
    }));
  }
  {
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = '{ 这不是 JSON';
    const r = await todoStore.loadState();
    out.push(c('loadState', 'failure', { disk: 'corrupted' }, {
      state: r.state,
      taskCount: r.tasks.length,
      titles: r.tasks.map((t) => t.title),
      ids: r.tasks.map((t) => t.id),
      envelopeIsNull: r.envelope === null,
      envelopeVersion: r.envelope ? r.envelope.version : null,
      envelopeUpdatedAt: r.envelope ? r.envelope.updatedAt : null,
      envelopeTaskCount: r.envelope ? r.envelope.tasks.length : null,
    }));
  }
  {
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = JSON.stringify({ version: 1, tasks: '不是数组' });
    const r = await todoStore.loadState();
    out.push(c('loadState', 'failure', { disk: 'structurallyBad' }, {
      state: r.state,
      taskCount: r.tasks.length,
      titles: r.tasks.map((t) => t.title),
      ids: r.tasks.map((t) => t.id),
      envelopeIsNull: r.envelope === null,
      envelopeVersion: r.envelope ? r.envelope.version : null,
      envelopeUpdatedAt: r.envelope ? r.envelope.updatedAt : null,
      envelopeTaskCount: r.envelope ? r.envelope.tasks.length : null,
    }));
  }
  {
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = JSON.stringify({ version: 99, tasks: [], updatedAt: 1 });
    const r = await todoStore.loadState();
    out.push(c('loadState', 'failure', { disk: 'badVersion' }, {
      state: r.state,
      taskCount: r.tasks.length,
      titles: r.tasks.map((t) => t.title),
      ids: r.tasks.map((t) => t.id),
      envelopeIsNull: r.envelope === null,
      envelopeVersion: r.envelope ? r.envelope.version : null,
      envelopeUpdatedAt: r.envelope ? r.envelope.updatedAt : null,
      envelopeTaskCount: r.envelope ? r.envelope.tasks.length : null,
    }));
  }
  {
    // 旧格式（裸数组）→ 照旧认（向后兼容）
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = JSON.stringify([oneTask('t1')]);
    const r = await todoStore.loadState();
    out.push(c('loadState', 'normal', { disk: 'legacyArray' }, {
      state: r.state,
      taskCount: r.tasks.length,
      titles: r.tasks.map((t) => t.title),
      ids: r.tasks.map((t) => t.id),
      envelopeIsNull: r.envelope === null,
      envelopeVersion: r.envelope ? r.envelope.version : null,
      envelopeUpdatedAt: r.envelope ? r.envelope.updatedAt : null,
      envelopeTaskCount: r.envelope ? r.envelope.tasks.length : null,
    }));
  }
  {
    // 枚举也失败 → ioError（**不是** absent）
    const { todoStore } = freshEnv({ failInfo: true });
    const r = await todoStore.loadState();
    out.push(c('loadState', 'failure', { disk: 'ioError' }, {
      state: r.state,
      taskCount: r.tasks.length,
      titles: r.tasks.map((t) => t.title),
      ids: r.tasks.map((t) => t.id),
      envelopeIsNull: r.envelope === null,
      envelopeVersion: r.envelope ? r.envelope.version : null,
      envelopeUpdatedAt: r.envelope ? r.envelope.updatedAt : null,
      envelopeTaskCount: r.envelope ? r.envelope.tasks.length : null,
    }));
  }
  {
    // 脏条目必须在**进内存前**归一化（走 L1 的 normTasks）
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = JSON.stringify({
      version: 1,
      updatedAt: 5,
      tasks: [
        { id: 'a', title: '干净', dueISO: '2026-10-30' },
        { id: 'b', title: '', dueISO: '2026-10-30' },
        { id: 'c', title: '脏重复', dueISO: '2026-10-30', repeat: '每小时' },
      ],
    });
    const r = await todoStore.loadState();
    out.push(c('loadState', 'normal', { disk: 'dirty' }, {
      state: r.state,
      taskCount: r.tasks.length,
      titles: r.tasks.map((t) => t.title),
      ids: r.tasks.map((t) => t.id),
      envelopeIsNull: r.envelope === null,
      envelopeVersion: r.envelope ? r.envelope.version : null,
      envelopeUpdatedAt: r.envelope ? r.envelope.updatedAt : null,
      envelopeTaskCount: r.envelope ? r.envelope.tasks.length : null,
    }));
  }

  // ── load（宽容版） ───────────────────────────────────────────────────────
  {
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = '{ 这不是 JSON';
    const tasks = await todoStore.load();
    out.push(c('load', 'failure', { disk: 'corrupted' }, {
      count: tasks.length,
      titles: tasks.map((t) => t.title),
    }));
  }
  {
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = JSON.stringify({ version: 1, tasks: [oneTask('t1')] });
    const tasks = await todoStore.load();
    out.push(c('load', 'normal', { disk: 'ok' }, {
      count: tasks.length,
      titles: tasks.map((t) => t.title),
    }));
  }

  // ── countPending ─────────────────────────────────────────────────────────
  {
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = JSON.stringify({
      version: 1,
      tasks: [oneTask('t1'), { ...oneTask('t2'), done: true }],
    });
    out.push(c('countPending', 'normal', { disk: 'ok' }, {
      count: await todoStore.countPending(),
    }));
  }
  {
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = '{ 这不是 JSON';
    out.push(c('countPending', 'failure', { disk: 'corrupted' }, {
      count: await todoStore.countPending(),
    }));
  }

  // ── mutate ───────────────────────────────────────────────────────────────
  {
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = JSON.stringify({
      version: 1,
      updatedAt: 7,
      tasks: [oneTask('t1')],
    });
    const r = await todoStore.mutate(function (tasks) {
      return tasks.concat([Object.assign(oneTask('t2'), { title: '新增' })]);
    });
    out.push(c('mutate', 'normal', { disk: 'ok', mode: 'append' }, {
      ok: r.ok,
      reason: r.reason,
      taskCount: r.tasks.length,
      ...storedInfo(global.wx),
      unchanged: false,
      writes: global.wx.calls.writes.length,
    }));
  }
  {
    // 存储坏了 → 一条都不许写
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = '{ 这不是 JSON';
    const before = global.wx.store[TODO_KEY];
    const r = await todoStore.mutate(function (tasks) { return tasks; });
    out.push(c('mutate', 'failure', { disk: 'corrupted', mode: 'keep' }, {
      ok: r.ok,
      reason: r.reason,
      taskCount: r.tasks.length,
      ...storedInfo(global.wx),
      unchanged: global.wx.store[TODO_KEY] === before,
      writes: global.wx.calls.writes.length,
    }));
  }
  {
    // 版本不认识 → 一条都不许写
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = JSON.stringify({ version: 99, tasks: [], updatedAt: 0 });
    const before = global.wx.store[TODO_KEY];
    const r = await todoStore.mutate(function (tasks) { return tasks; });
    out.push(c('mutate', 'failure', { disk: 'badVersion', mode: 'keep' }, {
      ok: r.ok,
      reason: r.reason,
      taskCount: r.tasks.length,
      ...storedInfo(global.wx),
      unchanged: global.wx.store[TODO_KEY] === before,
      writes: global.wx.calls.writes.length,
    }));
  }
  {
    // 改写函数返回 null → 不写
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = JSON.stringify({ version: 1, tasks: [oneTask('t1')] });
    const before = global.wx.store[TODO_KEY];
    const r = await todoStore.mutate(function () { return null; });
    out.push(c('mutate', 'failure', { disk: 'ok', mode: 'notFound' }, {
      ok: r.ok,
      reason: r.reason,
      taskCount: r.tasks.length,
      ...storedInfo(global.wx),
      unchanged: global.wx.store[TODO_KEY] === before,
      writes: global.wx.calls.writes.length,
    }));
  }
  {
    // 写盘失败 → ok=false / reason='saveFailed'
    const { todoStore } = freshEnv({ failKey: TODO_KEY });
    global.wx.store[TODO_KEY] = JSON.stringify({ version: 1, tasks: [oneTask('t1')] });
    const before = global.wx.store[TODO_KEY];
    const r = await todoStore.mutate(function (tasks) { return tasks; });
    out.push(c('mutate', 'failure', { disk: 'ok', mode: 'keep', failWrite: true }, {
      ok: r.ok,
      reason: r.reason,
      taskCount: r.tasks.length,
      ...storedInfo(global.wx),
      unchanged: global.wx.store[TODO_KEY] === before,
      writes: global.wx.calls.writes.length,
    }));
  }
  {
    // 空库 → 必须能写（新用户一条待办都存不进去 = P0）
    const { todoStore } = freshEnv();
    const r = await todoStore.mutate(function () { return [oneTask('new1')]; });
    out.push(c('mutate', 'normal', { disk: 'empty', mode: 'new' }, {
      ok: r.ok,
      reason: r.reason,
      taskCount: r.tasks.length,
      ...storedInfo(global.wx),
      unchanged: false,
      writes: global.wx.calls.writes.length,
    }));
  }
  {
    // 空库时改写函数**必须被调用**
    const { todoStore } = freshEnv();
    let called = false;
    const r = await todoStore.mutate(function (tasks) {
      called = true;
      return tasks;
    });
    out.push(c('mutate', 'normal', { disk: 'empty', mode: 'keep', fnCalled: true }, {
      ok: r.ok,
      reason: r.reason,
      taskCount: r.tasks.length,
      ...storedInfo(global.wx),
      unchanged: false,
      writes: global.wx.calls.writes.length,
      fnCalled: called,
    }));
  }

  // ── clear（只删待办那一个键） ────────────────────────────────────────────
  {
    const { todoStore } = freshEnv();
    global.wx.store[TODO_KEY] = JSON.stringify({ version: 1, tasks: [oneTask('t1')] });
    global.wx.store['shelf-life-manager-v1'] = '{"items":[]}';
    const ok = await todoStore.clear();
    out.push(c('clear', 'normal', { disk: 'ok' }, {
      ok,
      removed: global.wx.calls.removes.slice(),
      remainingKeys: Object.keys(global.wx.store).sort(),
    }));
  }

  // ── isReadError ──────────────────────────────────────────────────────────
  {
    const { todoStore } = freshEnv();
    for (const state of ['ok', 'empty', 'corrupted', 'badVersion', 'ioError', 'unknownState']) {
      out.push(c('isReadError', 'normal', { state }, {
        error: todoStore.isReadError(state),
      }));
    }
  }

  // ── 草稿表（进程内内存；不落盘） ─────────────────────────────────────────
  {
    const { todoStore } = freshEnv();
    todoStore.setDraft('new', { title: '草稿' });
    const got = todoStore.getDraft('new');
    todoStore.deleteDraft('new');
    out.push(c('drafts', 'normal', {}, {
      setAndGet: got ? got.title : null,
      afterDelete: todoStore.getDraft('new'),
      missingIsNull: todoStore.getDraft('zzz') === null,
    }));
  }

  return out;
}
