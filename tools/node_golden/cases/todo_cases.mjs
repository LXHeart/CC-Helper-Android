// ============================================================================
// tools/node_golden/cases/todo_cases.mjs —— `todo.js` + `todo-ai.js` 的金样本用例
// ----------------------------------------------------------------------------
// 【权威口径】输入与期望输出**都来自原 JS 实现**（miniprogram/utils/todo.js、
//   miniprogram/utils/todo-ai.js）—— 不是手写的期望值。
// 【id 形态】`todo/<fn>[#<序号>]`（`<fn>` = Dart 侧路由键）。
//
// ⚠️ **id 一律显式给定**：JS 的 `makeTask` 自动 id 里带**模块级自增序号**
//   （`"t" + millis + "n" + SEQ++`）→ 两侧调用次序不同就会不一致 →
//   故金样本**不依赖自动 id**（自动 id 另用一条「非空」断言覆盖）。
// ============================================================================

import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const utilsDir = path.resolve(__dirname, '../../../miniprogram/utils');

/** 主基准日（**刻意选一个周日** → 星期几的换算才有区分度）。 */
const TODAY = '2026-10-25';

/** 造一条待办（**只给必填项**）。 */
function T(o) {
  const base = {
    id: 'x',
    title: 't',
    dueISO: '',
    repeat: '',
    note: '',
    source: 'manual',
    done: false,
    doneAt: null,
    createdAt: '2026-10-01T00:00:00.000Z',
  };
  return Object.assign(base, o || {});
}

let counter = 0;
function c(fn, kind, input, output) {
  return { id: `todo/${fn}#${counter += 1}`, fn, kind, input, output };
}

/** 挑几个字段（**避开自动 id**）。 */
function pick(obj, keys) {
  if (obj == null) return null;
  const out = {};
  for (const k of keys) out[k] = obj[k] === undefined ? null : obj[k];
  return out;
}

const TASK_KEYS = ['title', 'dueISO', 'repeat', 'note', 'source', 'done', 'doneAt', 'createdAt'];

export async function todoCases(todo) {
  const todoAi = require(path.join(utilsDir, 'todo-ai.js'));
  const out = [];

  // ── isRealDate ───────────────────────────────────────────────────────────
  for (const v of [
    '2026-10-25', '2026-02-28', '2024-02-29', '2026-02-29', '2026-02-30',
    '2026-13-01', '2026-00-10', '2026-10-00', '2026-1-5', '26-01-05',
    '', null, undefined, 20261025,
  ]) {
    out.push(c('isRealDate', 'normal', { iso: v === undefined ? null : v }, {
      ok: todo.isRealDate(v),
    }));
  }

  // ── todayISO ─────────────────────────────────────────────────────────────
  for (const v of ['2026-10-25', '2026-12-31', 'nonsense', '']) {
    out.push(c('todayISO', 'normal', { now: v }, { iso: todo.todayISO(v) }));
  }

  // ── addMonthsISO ─────────────────────────────────────────────────────────
  for (const [iso, n] of [
    ['2026-01-31', 1], ['2024-01-31', 1], ['2026-01-30', 1], ['2026-02-28', 1],
    ['2026-12-31', 12], ['2024-02-29', 12], ['2026-06-15', -1], ['bad', 1],
  ]) {
    out.push(c('addMonthsISO', 'normal', { iso, n }, { iso: todo.addMonthsISO(iso, n) }));
  }

  // ── nextDue（日期算法的回归真相） ─────────────────────────────────────────
  const nextDueCases = [
    ['2026-12-31', 'yearly', TODAY], ['2026-10-25', 'yearly', TODAY],
    ['2026-03-01', 'yearly', TODAY], ['2024-02-29', 'yearly', TODAY],
    ['2025-06-30', 'yearly', TODAY], ['2026-10-25', 'daily', TODAY],
    ['2026-10-25', 'weekly', TODAY], ['2026-09-01', 'weekly', TODAY],
    ['2026-09-01', 'daily', TODAY], ['2026-01-31', 'monthly', TODAY],
    ['2026-01-30', 'monthly', TODAY], ['2026-01-15', 'monthly', TODAY],
    ['2026-01-31', 'monthly', '2026-01-05'], ['2026-01-30', 'monthly', '2026-01-05'],
    ['2024-02-29', 'yearly', '2026-01-05'], ['2026-01-31', 'yearly', '2026-01-05'],
    ['', 'none', TODAY], [null, 'none', TODAY], ['2026-10-25', 'none', TODAY],
    ['2026-10-25', '', TODAY], ['2026-01-31', 'monthly', '2026-10-25'],
    ['2024-02-29', 'yearly', '2024-03-01'], [TODAY, 'daily', TODAY],
  ];
  for (const [iso, repeat, today] of nextDueCases) {
    out.push(c('nextDue', 'normal', { iso, repeat, today }, {
      iso: todo.nextDue(iso, repeat, today),
    }));
  }

  // ── validateTask ─────────────────────────────────────────────────────────
  for (const input of [
    { title: '' }, { title: '   ' }, { title: null },
    { title: new Array(52).join('字') }, { title: 'x', dueISO: '2026-02-30' },
    { title: 'x', repeat: 'weekly' }, { title: 'x', dueISO: '2026-10-26', repeat: 'weekly' },
    { title: 'x' },
  ]) {
    const v = todo.validateTask(input);
    out.push(c('validateTask', 'normal', { input }, { ok: v.ok, err: v.err === undefined ? null : v.err }));
  }

  // ── makeTask ─────────────────────────────────────────────────────────────
  {
    const t = todo.makeTask({
      id: 'm1', title: '  交周报  ', dueISO: '2026-10-26', repeat: 'weekly',
      note: ' 发给组长 ', source: 'voice', now: 0,
    });
    out.push(c('makeTask', 'normal', {
      input: {
        id: 'm1', title: '  交周报  ', dueISO: '2026-10-26', repeat: 'weekly',
        note: ' 发给组长 ', source: 'voice', now: 0,
      },
    }, {
      ...pick(t, TASK_KEYS),
      keys: Object.keys(t),
      titleLen: t.title.length,
      noteLen: t.note.length,
    }));
  }
  for (const input of [
    { title: '买牛奶' },
    { title: '买牛奶', dueISO: '2026-02-30' },
    { title: '买牛奶', dueISO: '2026-13-01' },
    { title: '买牛奶', dueISO: null },
    { title: 'x', source: 'weird' },
    { title: 'x', source: 'repeat' },
    { title: 'x', repeat: 'weekly' },
    { title: new Array(60).join('字') },
    { title: 'x', note: new Array(300).join('a') },
  ]) {
    const t = todo.makeTask(input);
    out.push(c('makeTask', 'normal', { input }, {
      ...pick(t, TASK_KEYS),
      keys: Object.keys(t),
      titleLen: t.title.length,
      noteLen: t.note.length,
    }));
  }
  {
    // 自动 id（非空即可；**不比对具体值** —— 它带模块级自增序号）
    const t = todo.makeTask({ title: 'auto' });
    out.push(c('makeTaskAutoId', 'normal', { input: { title: 'auto' } }, {
      idNonEmpty: !!(t.id && t.id.length > 0),
      idPrefix: String(t.id).slice(0, 1),
    }));
  }

  // ── editTask ─────────────────────────────────────────────────────────────
  {
    const t = todo.makeTask({ id: 'e1', title: '交周报', dueISO: '2026-10-26', now: 0 });
    const e = todo.editTask(t, { title: '交月报', dueISO: '2026-11-02' });
    out.push(c('editTask', 'normal', {
      task: t, patch: { title: '交月报', dueISO: '2026-11-02' },
    }, {
      ...pick(e, TASK_KEYS),
      idSame: e.id === t.id,
      createdAtSame: e.createdAt === t.createdAt,
      originalUntouched: t.title === '交周报',
    }));
  }
  {
    const t = todo.makeTask({ id: 'e2', title: '交周报', dueISO: '2026-10-26', repeat: 'weekly', now: 0 });
    const e = todo.editTask(t, { dueISO: '' });
    out.push(c('editTask', 'normal', {
      task: t, patch: { dueISO: '' },
    }, {
      ...pick(e, TASK_KEYS),
      idSame: e.id === t.id,
      createdAtSame: e.createdAt === t.createdAt,
      originalUntouched: t.title === '交周报',
    }));
  }

  // ── normTasks ────────────────────────────────────────────────────────────
  {
    const raw = [
      null,
      '不是对象',
      { id: 'a', title: '买牛奶', dueISO: '2026-10-26', repeat: 'weekly', note: 'x', source: 'voice', done: false, createdAt: '2026-10-20T00:00:00.000Z' },
      { id: 'b', title: '', dueISO: '2026-10-26' },
      { id: 'c', title: '脏重复', dueISO: '2026-10-26', repeat: '每小时' },
      { id: 'd', title: '坏日期', dueISO: '2026-02-30' },
      { title: '没 id', dueISO: '' },
      { id: 'e', title: '没重复但没到期日', dueISO: '', repeat: 'daily' },
    ];
    const o = todo.normTasks(raw, 0);
    out.push(c('normTasks', 'normal', { raw }, {
      count: o.length,
      titles: o.map((x) => x.title),
      repeats: o.map((x) => x.repeat),
      dueIsos: o.map((x) => x.dueISO),
      idNonEmpty: o.map((x) => !!(x.id && x.id.length > 0)),
      autoIds: o.map((x) => x.id),
      done: o.map((x) => x.done),
      doneAt: o.map((x) => x.doneAt),
    }));
  }
  for (const raw of [null, undefined, 'x']) {
    const emptyOut = todo.normTasks(raw);
    out.push(c('normTasks', 'boundary', { raw: raw === undefined ? null : raw }, {
      count: emptyOut.length,
      titles: emptyOut.map((x) => x.title),
      repeats: emptyOut.map((x) => x.repeat),
      dueIsos: emptyOut.map((x) => x.dueISO),
      idNonEmpty: emptyOut.map((x) => !!(x.id && x.id.length > 0)),
      autoIds: emptyOut.map((x) => x.id),
      done: emptyOut.map((x) => x.done),
      doneAt: emptyOut.map((x) => x.doneAt),
    }));
  }
  {
    const o = todo.normTasks([
      { id: 'a', title: 'x', done: true },
      { id: 'b', title: 'y', done: false, doneAt: '2026-10-25T00:00:00.000Z' },
    ], 0);
    out.push(c('normTasks', 'normal', {
      raw: [
        { id: 'a', title: 'x', done: true },
        { id: 'b', title: 'y', done: false, doneAt: '2026-10-25T00:00:00.000Z' },
      ],
    }, {
      count: o.length,
      titles: o.map((x) => x.title),
      repeats: o.map((x) => x.repeat),
      dueIsos: o.map((x) => x.dueISO),
      idNonEmpty: o.map((x) => !!(x.id && x.id.length > 0)),
      autoIds: o.map((x) => x.id),
      done: o.map((x) => x.done),
      doneAt: o.map((x) => x.doneAt),
    }));
  }
  {
    // id 冲突 → 自动加后缀（保序）
    const o = todo.normTasks([
      { id: 'dup', title: 'a', dueISO: '' },
      { id: 'dup', title: 'b', dueISO: '' },
    ], 0);
    out.push(c('normTasks', 'boundary', {
      raw: [
        { id: 'dup', title: 'a', dueISO: '' },
        { id: 'dup', title: 'b', dueISO: '' },
      ],
    }, {
      count: o.length,
      titles: o.map((x) => x.title),
      repeats: o.map((x) => x.repeat),
      dueIsos: o.map((x) => x.dueISO),
      idNonEmpty: o.map((x) => !!(x.id && x.id.length > 0)),
      autoIds: o.map((x) => x.id),
      done: o.map((x) => x.done),
      doneAt: o.map((x) => x.doneAt),
    }));
  }

  // ── groupTasks ───────────────────────────────────────────────────────────
  {
    const tasks = [
      T({ id: 'o', dueISO: '2026-10-20' }),
      T({ id: 't1', dueISO: '2026-10-25' }),
      T({ id: 't2', dueISO: '2026-10-25' }),
      T({ id: 's1', dueISO: '' }),
      T({ id: 's2', dueISO: null }),
      T({ id: 'l', dueISO: '2026-11-01' }),
    ];
    const g = todo.groupTasks(tasks, TODAY);
    out.push(c('groupTasks', 'normal', { tasks, today: TODAY }, {
      overdue: g.overdue.map((x) => x.id),
      today: g.today.map((x) => x.id),
      someday: g.someday.map((x) => x.id),
      later: g.later.map((x) => x.id),
      done: g.done.map((x) => x.id),
    }));
  }
  {
    const tasks = [
      T({ id: 'b', dueISO: '2026-10-20', createdAt: '2026-10-02T00:00:00.000Z' }),
      T({ id: 'a', dueISO: '2026-10-18', createdAt: '2026-10-03T00:00:00.000Z' }),
      T({ id: 't2', dueISO: TODAY, createdAt: '2026-10-05T00:00:00.000Z' }),
      T({ id: 't1', dueISO: TODAY, createdAt: '2026-10-04T00:00:00.000Z' }),
      T({ id: 's2', dueISO: '', createdAt: '2026-10-06T00:00:00.000Z' }),
      T({ id: 's1', dueISO: '', createdAt: '2026-10-07T00:00:00.000Z' }),
    ];
    const g = todo.groupTasks(tasks, TODAY);
    out.push(c('groupTasks', 'normal', { tasks, today: TODAY }, {
      overdue: g.overdue.map((x) => x.id),
      today: g.today.map((x) => x.id),
      someday: g.someday.map((x) => x.id),
      later: g.later.map((x) => x.id),
      done: g.done.map((x) => x.id),
    }));
  }
  {
    // 已完成只保留最近 7 天（3 天前看得见，8 天前看不见）
    const noon = (iso) => {
      const p = iso.split('-');
      return new Date(+p[0], +p[1] - 1, +p[2], 12, 0, 0).toISOString();
    };
    const tasks = [
      T({ id: 'now', done: true, doneAt: noon('2026-10-25') }),
      T({ id: 'd3', done: true, doneAt: noon('2026-10-22') }),
      T({ id: 'd8', done: true, doneAt: noon('2026-10-17') }),
    ];
    const g = todo.groupTasks(tasks, TODAY);
    out.push(c('groupTasks', 'boundary', { tasks, today: TODAY }, {
      overdue: g.overdue.map((x) => x.id),
      today: g.today.map((x) => x.id),
      someday: g.someday.map((x) => x.id),
      later: g.later.map((x) => x.id),
      done: g.done.map((x) => x.id),
    }));
  }

  // ── dueStatus ────────────────────────────────────────────────────────────
  for (const iso of ['2026-10-24', '2026-10-25', '2026-10-28', '', null]) {
    out.push(c('dueStatus', 'normal', { iso, today: TODAY }, { ...todo.dueStatus(iso, TODAY) }));
  }

  // ── 计数 ─────────────────────────────────────────────────────────────────
  {
    const tasks = [
      T({ id: 'o', dueISO: '2026-10-24' }),
      T({ id: 't', dueISO: TODAY }),
      T({ id: 's', dueISO: '' }),
      T({ id: 'l', dueISO: '2026-11-01' }),
      T({ id: 'd', done: true, doneAt: '2026-10-25T12:00:00.000Z' }),
    ];
    out.push(c('counts', 'normal', { tasks, today: TODAY }, {
      dueSoon: todo.dueSoonCount(tasks, TODAY),
      pending: todo.pendingCount(tasks),
    }));
  }

  // ── completeTask ─────────────────────────────────────────────────────────
  {
    const task = T({ id: 'a', title: '交周报', dueISO: '2026-10-19', repeat: 'weekly' });
    const r = todo.completeTask([task], 'a', TODAY, 0);
    out.push(c('completeTask', 'normal', { tasks: [task], taskId: 'a', today: TODAY, now: 0 }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      task: pick(r.task, TASK_KEYS),
      generated: r.generated ? pick(r.generated, TASK_KEYS) : null,
      taskCount: r.tasks.length,
    }));
  }
  {
    // 逾期 3 周的每周任务 → **只生成 1 条**
    const task = T({ id: 'a', title: '交周报', dueISO: '2026-10-05', repeat: 'weekly' });
    const r = todo.completeTask([task], 'a', TODAY, 0);
    out.push(c('completeTask', 'normal', { tasks: [task], taskId: 'a', today: TODAY, now: 0 }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      task: pick(r.task, TASK_KEYS),
      generated: r.generated ? pick(r.generated, TASK_KEYS) : null,
      taskCount: r.tasks.length,
    }));
  }
  {
    // 每年重复（2 月 29 日 → 平年月末对齐）
    const task = T({ id: 'a', title: '买保险', dueISO: '2024-02-29', repeat: 'yearly' });
    const r = todo.completeTask([task], 'a', TODAY, 0);
    out.push(c('completeTask', 'normal', { tasks: [task], taskId: 'a', today: TODAY, now: 0 }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      task: pick(r.task, TASK_KEYS),
      generated: r.generated ? pick(r.generated, TASK_KEYS) : null,
      taskCount: r.tasks.length,
    }));
  }
  {
    // 不重复 → 不生成下一条
    const task = T({ id: 'a' });
    const r = todo.completeTask([task], 'a', TODAY, 0);
    out.push(c('completeTask', 'boundary', { tasks: [task], taskId: 'a', today: TODAY, now: 0 }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      task: pick(r.task, TASK_KEYS),
      generated: r.generated ? pick(r.generated, TASK_KEYS) : null,
      taskCount: r.tasks.length,
    }));
  }
  {
    // 找不到 / 已完成
    const task = T({ id: 'a', done: true });
    const r1 = todo.completeTask([task], 'zzz', TODAY, 0);
    const r2 = todo.completeTask([task], 'a', TODAY, 0);
    out.push(c('completeTaskErrors', 'failure', { tasks: [task], today: TODAY, now: 0 }, {
      notFound: { ok: r1.ok, err: r1.err === undefined ? null : r1.err },
      alreadyDone: { ok: r2.ok, err: r2.err === undefined ? null : r2.err },
    }));
  }

  // ── undoComplete ─────────────────────────────────────────────────────────
  {
    const tasks = [
      T({ id: 'a', title: '交周报', dueISO: '2026-10-19', repeat: 'weekly' }),
      T({ id: 'gen1', title: '交周报', dueISO: '2026-10-26', repeat: 'weekly', source: 'repeat' }),
    ];
    const r = todo.undoComplete(tasks, 'a', 'gen1');
    out.push(c('undoComplete', 'normal', { tasks, taskId: 'a', generatedId: 'gen1' }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      task: pick(r.task, TASK_KEYS),
      taskCount: r.tasks.length,
      ids: r.tasks.map((x) => x.id),
    }));
  }
  {
    const tasks = [T({ id: 'a', done: true })];
    const r = todo.undoComplete(tasks, 'zzz');
    out.push(c('undoComplete', 'failure', { tasks, taskId: 'zzz' }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      task: r.task ? pick(r.task, TASK_KEYS) : null,
      taskCount: r.tasks ? r.tasks.length : 0,
      ids: r.tasks ? r.tasks.map((x) => x.id) : [],
    }));
  }

  // ── uncompleteTask ───────────────────────────────────────────────────────
  {
    const tasks = [
      T({ id: 'a', dueISO: '2026-11-01', done: true, doneAt: '2026-10-25T12:00:00.000Z' }),
      T({ id: 'b', dueISO: TODAY, done: true, doneAt: '2026-10-25T12:00:00.000Z' }),
    ];
    const r = todo.uncompleteTask(tasks, 'a');
    const g = todo.groupTasks(r.tasks, TODAY);
    out.push(c('uncompleteTask', 'normal', { tasks, taskId: 'a' }, {
      ok: r.ok,
      task: pick(r.task, TASK_KEYS),
      later: g.later.map((x) => x.id),
    }));
  }

  // ── clearDone ────────────────────────────────────────────────────────────
  {
    const tasks = [
      T({ id: 'a', done: true, doneAt: '2026-10-25T12:00:00.000Z' }),
      T({ id: 'b', dueISO: TODAY }),
    ];
    const left = todo.clearDone(tasks);
    out.push(c('clearDone', 'normal', { tasks }, { ids: left.map((x) => x.id) }));
  }

  // ── undoActive ───────────────────────────────────────────────────────────
  for (const [state, now] of [
    [{ ts: 1000 }, 4000], [{ ts: 1000 }, 5999], [{ ts: 1000 }, 6000],
    [null, 1000], [{}, 1000],
  ]) {
    out.push(c('undoActive', 'normal', { state, now }, { active: todo.undoActive(state, now) }));
  }

  // ── repeatLabelKey ───────────────────────────────────────────────────────
  for (const r of ['daily', 'weekly', 'monthly', 'yearly', 'none', '', 'bogus']) {
    out.push(c('repeatLabelKey', 'normal', { repeat: r }, { key: todo.repeatLabelKey(r) }));
  }

  // ── exportTasksJSON ──────────────────────────────────────────────────────
  {
    const tasks = [todo.makeTask({ id: 'x1', title: '交周报', dueISO: '2026-10-26', repeat: 'weekly', source: 'voice', now: 0 })];
    const text = todo.exportTasksJSON(tasks, { updatedAt: 1700000000000, exportedAt: 1767225600000 });
    const o = JSON.parse(text);
    out.push(c('exportTasksJSON', 'normal', {
      tasks,
      opts: { updatedAt: 1700000000000, exportedAt: 1767225600000 },
    }, {
      version: o.version,
      updatedAt: o.updatedAt,
      exportedAt: o.exportedAt,
      keys: Object.keys(o),
      taskKeys: Object.keys(o.tasks[0]),
      taskCount: o.tasks.length,
      title: o.tasks[0].title,
      repeat: o.tasks[0].repeat,
      source: o.tasks[0].source,
      hasApiKey: text.indexOf('apiKey') >= 0,
      hasSk: text.indexOf('sk-') >= 0,
    }));
  }
  {
    // 旧的「数字」调用形状 → 落到 exportedAt，updatedAt 留 null
    const tasks = [todo.makeTask({ id: 'x2', title: 'x', now: 0 })];
    const text = todo.exportTasksJSON(tasks, 0);
    const o = JSON.parse(text);
    out.push(c('exportTasksJSON', 'boundary', { tasks, opts: 0 }, {
      version: o.version,
      updatedAt: o.updatedAt === undefined ? 'undefined' : o.updatedAt,
      exportedAt: o.exportedAt === undefined ? 'undefined' : o.exportedAt,
      keys: Object.keys(o),
      taskKeys: Object.keys(o.tasks[0]),
      taskCount: o.tasks.length,
      title: o.tasks[0].title,
      repeat: o.tasks[0].repeat,
      source: o.tasks[0].source,
      hasApiKey: text.indexOf('apiKey') >= 0,
      hasSk: text.indexOf('sk-') >= 0,
    }));
  }

  // ── parseExtract（todo-ai.js） ───────────────────────────────────────────
  {
    const r = todoAi.parseExtract({ title: '交周报', dueDate: '明天', repeat: 'weekly', note: '发给组长' }, TODAY);
    out.push(c('parseExtract', 'normal', {
      raw: { title: '交周报', dueDate: '明天', repeat: 'weekly', note: '发给组长' },
      today: TODAY,
    }, {
      ok: r.ok, title: r.title, dueISO: r.dueISO, relDate: r.relDate,
      repeat: r.repeat, note: r.note,
      reasons: r.reasons.map((x) => x.code),
    }));
  }
  {
    const r = todoAi.parseExtract({ title: '', dueDate: '乱写的日期', repeat: '每小时' }, TODAY);
    out.push(c('parseExtract', 'failure', {
      raw: { title: '', dueDate: '乱写的日期', repeat: '每小时' },
      today: TODAY,
    }, {
      ok: r.ok, title: r.title, dueISO: r.dueISO, relDate: r.relDate,
      repeat: r.repeat, note: r.note,
      reasons: r.reasons.map((x) => x.code),
    }));
  }
  {
    const r = todoAi.parseExtract('{"title":"买牛奶"}', TODAY);
    const bad = todoAi.parseExtract('这不是 JSON', TODAY);
    out.push(c('parseExtract', 'boundary', { raw: '{"title":"买牛奶"}', today: TODAY }, {
      ok: r.ok, title: r.title, dueISO: r.dueISO, relDate: r.relDate,
      repeat: r.repeat, note: r.note,
      reasons: r.reasons.map((x) => x.code),
    }));
    out.push(c('parseExtract', 'failure', { raw: '这不是 JSON', today: TODAY }, {
      ok: bad.ok, title: bad.title, dueISO: bad.dueISO, relDate: bad.relDate,
      repeat: bad.repeat, note: bad.note,
      reasons: bad.reasons.map((x) => x.code),
    }));
  }
  {
    // **客户端扫到的相对日期优先于**模型给的 ISO 日期（R-03）
    const r = todoAi.parseExtract({ title: '交周报', dueDate: '2026-12-31' }, TODAY, '明天下午交周报');
    out.push(c('parseExtract', 'normal', {
      raw: { title: '交周报', dueDate: '2026-12-31' },
      today: TODAY,
      transcript: '明天下午交周报',
    }, {
      ok: r.ok, title: r.title, dueISO: r.dueISO, relDate: r.relDate,
      repeat: r.repeat, note: r.note,
      reasons: r.reasons.map((x) => x.code),
    }));
  }
  {
    // 「10月26日」这种（缺年份 → 用今天的年份补）
    const r = todoAi.parseExtract({ title: '交周报', dueDate: '10月26日' }, TODAY);
    out.push(c('parseExtract', 'normal', {
      raw: { title: '交周报', dueDate: '10月26日' },
      today: TODAY,
    }, {
      ok: r.ok, title: r.title, dueISO: r.dueISO, relDate: r.relDate,
      repeat: r.repeat, note: r.note,
      reasons: r.reasons.map((x) => x.code),
    }));
  }

  // ── resolveRelativeDate ──────────────────────────────────────────────────
  for (const [word, today] of [
    ['今天', TODAY], ['明天', TODAY], ['后天', TODAY], ['大后天', TODAY],
    ['昨天', TODAY], ['前天', TODAY], ['乱说', TODAY],
    ['周一', '2026-10-28'], ['周五', '2026-10-28'], ['下周五', '2026-10-28'],
    ['周五', '2026-10-30'], ['周末', '2026-10-28'], ['下周', '2026-10-28'],
    ['明天', '2026-12-31'], ['后天', '2026-12-31'],
  ]) {
    out.push(c('resolveRelativeDate', 'normal', { word, today }, {
      iso: todoAi.resolveRelativeDate(word, today),
    }));
  }

  // ── scanRelativeDate ─────────────────────────────────────────────────────
  for (const text of [
    '明天下午交周报', '下周五之前交周报', '本周五交周报', '每周一都要写周报',
    '周末去爬山', '下周开会', '买牛奶', '',
  ]) {
    out.push(c('scanRelativeDate', 'normal', { text }, {
      phrase: todoAi.scanRelativeDate(text),
    }));
  }

  // ── scanRepeat ───────────────────────────────────────────────────────────
  for (const text of ['每周都要写', '每个星期开会', '每天跑步', '每月交房租', '每年体检', '买牛奶', '']) {
    out.push(c('scanRepeat', 'normal', { text }, { ...todoAi.scanRepeat(text) }));
  }

  // ── ruleFallback ─────────────────────────────────────────────────────────
  {
    const r = todoAi.ruleFallback('明天下午三点交周报，每周都要写', TODAY);
    out.push(c('ruleFallback', 'normal', { text: '明天下午三点交周报，每周都要写', today: TODAY }, {
      ok: r.ok, title: r.title, dueISO: r.dueISO, relDate: r.relDate, repeat: r.repeat,
      note: r.note,
      reasons: r.reasons.map((x) => x.code),
    }));
  }
  {
    const r = todoAi.ruleFallback('买牛奶', TODAY);
    out.push(c('ruleFallback', 'boundary', { text: '买牛奶', today: TODAY }, {
      ok: r.ok, title: r.title, dueISO: r.dueISO, relDate: r.relDate, repeat: r.repeat,
      note: r.note,
      reasons: r.reasons.map((x) => x.code),
    }));
  }
  {
    const r = todoAi.ruleFallback('', TODAY);
    out.push(c('ruleFallback', 'failure', { text: '', today: TODAY }, {
      ok: r.ok, title: r.title, dueISO: r.dueISO, relDate: r.relDate, repeat: r.repeat,
      note: r.note,
      reasons: r.reasons.map((x) => x.code),
    }));
  }

  // ── 提示词（常量级断言） ─────────────────────────────────────────────────
  out.push(c('extractPrompt', 'normal', {}, {
    promptHasHead: todoAi.TODO_EXTRACT_PROMPT.indexOf('你从一段中文口语里抽取待办信息') >= 0,
    promptHasJson: todoAi.TODO_EXTRACT_PROMPT.indexOf('只输出一个 JSON 对象') >= 0,
    promptHasRelative: todoAi.TODO_EXTRACT_PROMPT.indexOf('相对日期不要换算') >= 0,
    promptHasEmpty: todoAi.TODO_EXTRACT_PROMPT.indexOf('留空') >= 0,
    promptHasRepeats: todoAi.TODO_EXTRACT_PROMPT.indexOf('daily / weekly / monthly / yearly') >= 0,
    withTodayHasToday: todoAi.buildExtractPrompt(TODAY).indexOf(TODAY) > 0,
    withoutTodaySame: todoAi.buildExtractPrompt() === todoAi.TODO_EXTRACT_PROMPT,
  }));

  return out;
}
