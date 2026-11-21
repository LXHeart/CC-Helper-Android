/**
 * 待办（todo）· L1 单测（`utils/todo.js` —— 纯逻辑层）
 * ============================================================================
 * ⚠️ **期望值一律独立手算**，不「跑一遍实现再抄它的输出」——
 *    那样实现错了断言也跟着错，变成**恒真的假绿**。
 *
 * ⚠️ **每条期望值都标注了它的出处**（契约 §5 / F-0x-AC-xx / date-assert.js），
 *    便于日后规格改动时**逐条对账**，而不是整体重写。
 *
 * ⚠️ **改了日期算法必须重跑**：
 *    `node --test "miniprogram/tests/todo.test.js"` 与
 *    `node docs/requirements/todo/tools/date-assert.js`
 */
"use strict";

const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");

const todo = require("../utils/todo.js");
const todoAi = require("../utils/todo-ai.js");
const todoData = require("../i18n/todo-data.js");

/** 主基准日（**刻意选一个周日** → 星期几的换算才有区分度）。 */
const TODAY = "2026-10-25";

/** 本地正午的时间戳（**任意时区下本地日期都相同** → 断言不受时区影响）。 */
function noon(iso){
  const p = iso.split("-");
  return new Date(+p[0], +p[1] - 1, +p[2], 12, 0, 0).toISOString();
}

/** 造一条待办（**只给必填项**）。 */
function T(o){
  const base = {
    id: "x", title: "t", dueISO: "", repeat: "", note: "",
    source: "manual", done: false, doneAt: null, createdAt: "2026-10-01T00:00:00.000Z"
  };
  return Object.assign(base, o || {});
}

/**
 * 剥掉注释并**逐个**取出字符串字面量。
 * ⚠️ **必须正确处理转义**：像 "\u4eca\u5929" 这种含反斜杠的字面量，
 *    用朴素的 `/"([^"\\]*)"/g` 会**配错引号** → 把注释里的中文当成字面量（或反过来漏掉）。
 * @param {string} src
 * @returns {Array<string>} 字面量的**原始内容**（含转义序列）
 */
function scanLiterals(src){
  const out = [];
  const n = src.length;
  let i = 0;
  let prev = "";
  while (i < n){
    const ch = src[i];
    if (ch === "/" && src[i + 1] === "/"){          // 行注释
      while (i < n && src[i] !== "\n") i++;
      continue;
    }
    if (ch === "/" && src[i + 1] === "*"){          // 块注释
      i += 2;
      while (i < n && !(src[i] === "*" && src[i + 1] === "/")) i++;
      i += 2;
      continue;
    }
    if (ch === "/" && (prev === "" || /[(,=:[!&|?{;+\-*%<>~^]/.test(prev))){   // 正则字面量
      i++;
      let inClass = false;
      while (i < n){
        if (src[i] === "\\"){ i += 2; continue; }
        if (src[i] === "[") inClass = true;
        else if (src[i] === "]") inClass = false;
        else if (src[i] === "/" && !inClass) break;
        else if (src[i] === "\n") break;
        i++;
      }
      i++;
      prev = "/";
      continue;
    }
    if (ch === '"' || ch === "'"){                  // 字符串字面量
      const quote = ch;
      let j = i + 1;
      let buf = "";
      while (j < n){
        if (src[j] === "\\"){ buf += src[j] + (src[j + 1] || ""); j += 2; continue; }
        if (src[j] === quote) break;
        buf += src[j];
        j++;
      }
      out.push(buf);
      i = j + 1;
      prev = quote;
      continue;
    }
    prev = ch;
    i++;
  }
  return out;
}

/** 剥掉注释（只留代码）。 */
function stripComments(src){
  return src
    .replace(/\/\*[\s\S]*?\*\//g, " ")
    .replace(/(^|[^:])\/\/.*$/gm, "$1");
}

/* ==========================================================================
 * 0. 常量与错误码（契约 §5.1 / §5.2）
 * ========================================================================== */

test("常量：四档重复 / 三种来源 / 上限 / 撤销窗口（契约 §5.1）", () => {
  assert.equal(todo.TODO_REPEAT_NONE, "");
  assert.equal(todo.TODO_REPEAT_DAILY, "daily");
  assert.equal(todo.TODO_REPEAT_WEEKLY, "weekly");
  assert.equal(todo.TODO_REPEAT_MONTHLY, "monthly");
  assert.equal(todo.TODO_REPEAT_YEARLY, "yearly");
  assert.deepEqual(todo.TODO_REPEATS, ["daily", "weekly", "monthly", "yearly"]);
  assert.equal(todo.TODO_SOURCE_MANUAL, "manual");
  assert.equal(todo.TODO_SOURCE_VOICE, "voice");
  assert.equal(todo.TODO_SOURCE_REPEAT, "repeat");
  assert.equal(todo.TODO_TITLE_MAX, 50);
  assert.equal(todo.TODO_NOTE_MAX, 200);
  assert.equal(todo.TODO_DONE_KEEP_DAYS, 7);
  assert.equal(todo.TODO_UNDO_MS, 5000);
});

test("错误码：四个键名与值逐字照抄契约 §5.2", () => {
  assert.deepEqual(todo.TODO_ERR, {
    titleEmpty: "title_empty",
    titleTooLong: "title_too_long",
    repeatNeedDue: "repeat_need_due",
    dateInvalid: "date_invalid"
  });
});

/* ==========================================================================
 * 1. 日期工具（契约 §5.3）
 * ========================================================================== */

test("isRealDate：真实日历日 / 非法日期（2026-02-30 → false）", () => {
  assert.equal(todo.isRealDate("2026-10-25"), true);
  assert.equal(todo.isRealDate("2026-02-28"), true);
  assert.equal(todo.isRealDate("2024-02-29"), true);   // 闰年
  assert.equal(todo.isRealDate("2026-02-29"), false);  // 平年没有 29 号
  assert.equal(todo.isRealDate("2026-02-30"), false);
  assert.equal(todo.isRealDate("2026-13-01"), false);
  assert.equal(todo.isRealDate("2026-00-10"), false);
  assert.equal(todo.isRealDate("2026-10-00"), false);
  assert.equal(todo.isRealDate("2026-1-5"), false);    // 必须是两位
  assert.equal(todo.isRealDate("26-01-05"), false);
  assert.equal(todo.isRealDate(""), false);
  assert.equal(todo.isRealDate(null), false);
  assert.equal(todo.isRealDate(undefined), false);
  assert.equal(todo.isRealDate(20261025), false);
});

test("todayISO：设备本地日期（不是 UTC）", () => {
  assert.equal(todo.todayISO(new Date(2026, 9, 25, 9, 30, 0)), "2026-10-25");
  assert.equal(todo.todayISO(new Date(2026, 9, 25, 23, 30, 0)), "2026-10-25");
  assert.equal(todo.todayISO(new Date(2026, 11, 31, 12, 0, 0)), "2026-12-31");
  assert.equal(todo.todayISO("2026-10-25"), "2026-10-25");
  assert.equal(todo.todayISO("nonsense"), "");
});

test("加月：月末对齐（1-31 → 2-28；1-30 → 2-28；2-28 → 3-28 不漂移）", () => {
  assert.equal(todo.addMonthsISO("2026-01-31", 1), "2026-02-28");
  assert.equal(todo.addMonthsISO("2024-01-31", 1), "2024-02-29");  // 闰年
  assert.equal(todo.addMonthsISO("2026-01-30", 1), "2026-02-28");
  assert.equal(todo.addMonthsISO("2026-02-28", 1), "2026-03-28");  // 日号不漂移
  assert.equal(todo.addMonthsISO("2026-12-31", 12), "2027-12-31");  // 每年 = +12 个月
  assert.equal(todo.addMonthsISO("2024-02-29", 12), "2025-02-28");  // 平年月末对齐
});

/* ==========================================================================
 * 2. 复刻 date-assert.js 的 18 条断言（**日期算法的回归真相**）
 * ========================================================================== */

test("【复刻 date-assert.js】每年四档 + 顺延到今天之后", () => {
  const T0 = "2026-10-25";
  assert.equal(todo.nextDue("2026-12-31", "yearly", T0), "2027-12-31");
  assert.equal(todo.nextDue("2026-10-25", "yearly", T0), "2027-10-25");
  assert.equal(todo.nextDue("2026-03-01", "yearly", T0), "2027-03-01");
  assert.equal(todo.nextDue("2024-02-29", "yearly", T0), "2027-02-28");
  assert.equal(todo.nextDue("2025-06-30", "yearly", T0), "2027-06-30");
});

test("【复刻 date-assert.js】nextDue 统一语义：今天之后（含今天）的第一个符合规则的日子", () => {
  const T0 = "2026-10-25";
  assert.equal(todo.nextDue("2026-10-25", "daily", T0), "2026-10-26");
  assert.equal(todo.nextDue("2026-10-25", "weekly", T0), "2026-11-01");
  assert.equal(todo.nextDue("2026-09-01", "weekly", T0), "2026-10-27");
  assert.equal(todo.nextDue("2026-09-01", "daily", T0), "2026-10-25");
});

test("【复刻 date-assert.js】顺延时「日号不漂移」", () => {
  const T0 = "2026-10-25";
  assert.equal(todo.nextDue("2026-01-31", "monthly", T0), "2026-10-31");
  assert.equal(todo.nextDue("2026-01-30", "monthly", T0), "2026-10-30");
  assert.equal(todo.nextDue("2026-01-15", "monthly", T0), "2026-11-15");
});

test("【复刻 date-assert.js】月末对齐（在「今天」之前的场景下单独验）", () => {
  const T0 = "2026-01-05";
  assert.equal(todo.nextDue("2026-01-31", "monthly", T0), "2026-02-28");
  assert.equal(todo.nextDue("2026-01-30", "monthly", T0), "2026-02-28");
  assert.equal(todo.nextDue("2024-02-29", "yearly", T0), "2026-02-28");
  assert.equal(todo.nextDue("2026-01-31", "yearly", T0), "2027-01-31");
});

test("【复刻 date-assert.js】边界：无到期日 / 不重复", () => {
  const T0 = "2026-10-25";
  // ⚠️ 原型返回 null；本模块统一用空串表示「没有」（dueISO 的约定）→ 语义等价。
  assert.equal(todo.nextDue("", "none", T0), "");
  assert.equal(todo.nextDue(null, "none", T0), "");
  assert.equal(todo.nextDue("2026-10-25", "none", T0), "2026-10-25");
  assert.equal(todo.nextDue("2026-10-25", "", T0), "2026-10-25");
});

/* ==========================================================================
 * 3. F-05 重复任务（AC-01 ~ AC-12）
 * ========================================================================== */

test("F-05-AC-01：每周重复、到期日 = 本周一 → 完成生成 1 条，到期日 = +7 天，source = repeat", () => {
  const task = T({ id: "a", title: "交周报", dueISO: "2026-10-19", repeat: "weekly" });
  const r = todo.completeTask([task], "a", TODAY, new Date(2026, 9, 25, 9, 0, 0));
  assert.equal(r.ok, true);
  assert.equal(r.task.done, true);
  assert.equal(r.generated.dueISO, "2026-10-26");     // 本周一 + 7
  assert.equal(r.generated.repeat, "weekly");
  assert.equal(r.generated.source, "repeat");
  assert.equal(r.generated.title, "交周报");
  assert.equal(r.generated.done, false);
  assert.equal(r.tasks.length, 2);
});

test("F-05-AC-03：逾期 3 周的每周任务 → **只生成 1 条**，落在今天之后的最近一个周几", () => {
  const task = T({ id: "a", title: "交周报", dueISO: "2026-10-05", repeat: "weekly" });
  const r = todo.completeTask([task], "a", TODAY, new Date(2026, 9, 25, 9, 0, 0));
  assert.equal(r.tasks.length, 2);                      // **不补 3 条**
  assert.equal(r.generated.dueISO, "2026-10-26");        // 10-05 + 7k ≥ 10-25 的最近一个周一
  assert.notEqual(r.generated.dueISO, "2026-10-12");
});

test("F-05-AC-04：每月重复、到期日 = 1 月 31 日 → 下一条 = 2 月 28 日", () => {
  assert.equal(todo.nextDue("2026-01-31", "monthly", "2026-01-05"), "2026-02-28");
});

test("F-05-AC-05：每日重复、到期日 = 今天 → 下一条 = 明天", () => {
  assert.equal(todo.nextDue(TODAY, "daily", TODAY), "2026-10-26");
});

test("F-05-AC-06 / F-01-AC-05：选了重复但没设到期日 → 报 repeat_need_due，**不创建条目**", () => {
  const v = todo.validateTask({ title: "交周报", dueISO: "", repeat: "weekly" });
  assert.equal(v.ok, false);
  assert.equal(v.err, "repeat_need_due");
  assert.equal(todo.TODO_ERR.repeatNeedDue, "repeat_need_due");
  // 重复规则**不生效** → 建出来的条目没有重复
  const t = todo.makeTask({ title: "交周报", dueISO: "", repeat: "weekly", now: 0 });
  assert.equal(t.repeat, "");
  assert.equal(t.dueISO, "");
});

test("F-05-AC-07：再完成原条目一次 → 又生成 1 条；**不做同名去重**", () => {
  let tasks = [T({ id: "a", title: "交周报", dueISO: "2026-10-19", repeat: "weekly" })];
  tasks = todo.completeTask(tasks, "a", TODAY, 0).tasks;      // 完成 → 生成 1 条
  tasks = todo.uncompleteTask(tasks, "a").tasks;              // 取消完成 → 回到未完成
  tasks = todo.completeTask(tasks, "a", TODAY, 0).tasks;      // 再完成 → 又生成 1 条
  assert.equal(tasks.length, 3);                        // 原条 + 2 条生成的
  const same = tasks.filter(function(x){ return x.title === "交周报"; });
  assert.equal(same.length, 3);                        // 同名共存（**不去重**）
  const gen = tasks.filter(function(x){ return x.source === "repeat"; });
  assert.equal(gen.length, 2);
});

test("F-05-AC-08 / AC-12：重复徽标（四档）→ i18n 键 = todo.repeat.<key>", () => {
  assert.equal(todo.repeatLabelKey("daily"), "daily");
  assert.equal(todo.repeatLabelKey("weekly"), "weekly");
  assert.equal(todo.repeatLabelKey("monthly"), "monthly");
  assert.equal(todo.repeatLabelKey("yearly"), "yearly");
  assert.equal(todo.repeatLabelKey("none"), "");
  assert.equal(todo.repeatLabelKey(""), "");
  assert.equal(todo.repeatLabelKey("bogus"), "");
  assert.equal(todoData.repeat.daily, "每日");
  assert.equal(todoData.repeat.weekly, "每周");
  assert.equal(todoData.repeat.monthly, "每月");
  assert.equal(todoData.repeat.yearly, "每年");
});

test("F-05-AC-09：每年重复、到期日 = 2026-12-31 → 下一条 = 2027-12-31，repeat = yearly", () => {
  const task = T({ id: "a", title: "买保险", dueISO: "2026-12-31", repeat: "yearly" });
  const r = todo.completeTask([task], "a", TODAY, 0);
  assert.equal(r.generated.dueISO, "2027-12-31");
  assert.equal(r.generated.repeat, "yearly");
  assert.equal(r.generated.title, "买保险");
});

test("F-05-AC-10：每年重复、到期日 = 2024-02-29 → 下一条 = 2025-02-28（平年月末对齐）", () => {
  assert.equal(todo.nextDue("2024-02-29", "yearly", "2024-03-01"), "2025-02-28");
});

test("F-05-AC-11：每月重复、到期日 = 1 月 31 日且已逾期 → 日号**仍是 31**（不漂移成 28）", () => {
  const d = todo.nextDue("2026-01-31", "monthly", TODAY);
  assert.equal(d, "2026-10-31");
  assert.equal(d.slice(8), "31");
});

test("F-05 §其他规则：生成的是普通待办（可再次编辑 / 取消重复）", () => {
  const task = T({ id: "a", title: "交周报", dueISO: "2026-10-19", repeat: "weekly" });
  const gen = todo.completeTask([task], "a", TODAY, 0).generated;
  const edited = todo.editTask(gen, { repeat: "" });
  assert.equal(edited.repeat, "");
  assert.equal(edited.dueISO, "2026-10-26");
  assert.equal(edited.id, gen.id);
  assert.equal(edited.createdAt, gen.createdAt);
});

/* ==========================================================================
 * 4. 分组与排序（F-02）
 * ========================================================================== */

test("F-02-AC-01：三段分组（已逾期 / 今天到期 / 没定日期）各归各位", () => {
  const tasks = [
    T({ id: "o", dueISO: "2026-10-20" }),
    T({ id: "t1", dueISO: "2026-10-25" }),
    T({ id: "t2", dueISO: "2026-10-25" }),
    T({ id: "s1", dueISO: "" }),
    T({ id: "s2", dueISO: null }),
    T({ id: "l", dueISO: "2026-11-01" })
  ];
  const g = todo.groupTasks(tasks, TODAY);
  assert.equal(g.overdue.length, 1);
  assert.equal(g.overdue[0].id, "o");
  assert.equal(g.today.length, 2);
  assert.equal(g.someday.length, 2);
  assert.equal(g.later.length, 1);
  assert.equal(g.later[0].id, "l");
});

test("F-02-AC-08：dueISO 为空的条目在「今天」tab 内**可见**（归在「没定日期」段）", () => {
  const g = todo.groupTasks([T({ id: "s", dueISO: "" })], TODAY);
  assert.equal(g.someday.length, 1);
  assert.equal(g.today.length, 0);
  assert.equal(g.later.length, 0);
  // 「今天」tab = 逾期 + 今天到期 + 没定日期 → 这条**在里面**
  assert.equal(g.overdue.length + g.today.length + g.someday.length, 1);
});

test("F-02-AC-02：「以后」按到期日升序", () => {
  const g = todo.groupTasks([
    T({ id: "c", dueISO: "2026-12-01" }),
    T({ id: "a", dueISO: "2026-11-01" }),
    T({ id: "b", dueISO: "2026-11-15" })
  ], TODAY);
  assert.deepEqual(g.later.map(function(x){ return x.id; }), ["a", "b", "c"]);
});

test("F-02-AC-01：逾期段按到期日升序；今天段 / 没定日期段按**录入顺序**", () => {
  const tasks = [
    T({ id: "b", dueISO: "2026-10-20", createdAt: "2026-10-02T00:00:00.000Z" }),
    T({ id: "a", dueISO: "2026-10-18", createdAt: "2026-10-03T00:00:00.000Z" }),
    T({ id: "t2", dueISO: TODAY, createdAt: "2026-10-05T00:00:00.000Z" }),
    T({ id: "t1", dueISO: TODAY, createdAt: "2026-10-04T00:00:00.000Z" }),
    T({ id: "s2", dueISO: "", createdAt: "2026-10-06T00:00:00.000Z" }),
    T({ id: "s1", dueISO: "", createdAt: "2026-10-07T00:00:00.000Z" })
  ];
  const g = todo.groupTasks(tasks, TODAY);
  assert.deepEqual(g.overdue.map(function(x){ return x.id; }), ["a", "b"]);
  assert.deepEqual(g.today.map(function(x){ return x.id; }), ["t1", "t2"]);
  assert.deepEqual(g.someday.map(function(x){ return x.id; }), ["s2", "s1"]);
});

test("F-02-AC-03 / A-05：已完成**只保留最近 7 天**（3 天前的看得见，8 天前的看不见）", () => {
  const tasks = [
    T({ id: "now", done: true, doneAt: noon("2026-10-25") }),
    T({ id: "d3", done: true, doneAt: noon("2026-10-22") }),
    T({ id: "d8", done: true, doneAt: noon("2026-10-17") })
  ];
  const g = todo.groupTasks(tasks, TODAY);
  assert.equal(g.done.length, 2);
  assert.deepEqual(g.done.map(function(x){ return x.id; }), ["now", "d3"]);   // 完成时间倒序
  assert.equal(g.done.indexOf(tasks[2]), -1);                              // 8 天前的不在已完成段
});

test("F-02-AC-05 / dueStatus：逾期文案与天数（today → 0）", () => {
  assert.deepEqual(todo.dueStatus("2026-10-24", TODAY), { status: "overdue", days: 1 });
  assert.deepEqual(todo.dueStatus("2026-10-25", TODAY), { status: "today", days: 0 });
  assert.deepEqual(todo.dueStatus("2026-10-28", TODAY), { status: "later", days: 3 });
  assert.deepEqual(todo.dueStatus("", TODAY), { status: "none", days: 0 });
  assert.deepEqual(todo.dueStatus(null, TODAY), { status: "none", days: 0 });
});

test("聚合提示条计数：N = 逾期 + 今天到期（F-04 / PRD §5.2）", () => {
  const tasks = [
    T({ id: "o", dueISO: "2026-10-24" }),
    T({ id: "t", dueISO: TODAY }),
    T({ id: "s", dueISO: "" }),
    T({ id: "l", dueISO: "2026-11-01" }),
    T({ id: "d", due: true, done: true, doneAt: noon(TODAY) })
  ];
  assert.equal(todo.dueSoonCount(tasks, TODAY), 2);
  assert.equal(todo.pendingCount(tasks), 4);   // 未完成 = 5 条 - 1 条已完成
});

/* ==========================================================================
 * 5. 完成 / 撤销（F-03）
 * ========================================================================== */

test("F-03-AC-04：完成重复待办 → 自动新增一条（source = repeat）", () => {
  const task = T({ id: "a", title: "交周报", dueISO: "2026-10-19", repeat: "weekly" });
  const r = todo.completeTask([task], "a", TODAY, 0);
  const gen = r.tasks[r.tasks.length - 1];
  assert.equal(gen.source, "repeat");
  assert.equal(gen.title, "交周报");
  assert.equal(gen.repeat, "weekly");
  assert.equal(gen.done, false);
});

test("F-03-AC-06 / F-05-AC-02：5 秒内撤销 → **自动生成的下一条一并消失**", () => {
  const task = T({ id: "a", title: "交周报", dueISO: "2026-10-19", repeat: "weekly" });
  const done = todo.completeTask([task], "a", TODAY, 0);
  const undone = todo.undoComplete(done.tasks, "a", done.generated.id);
  assert.equal(undone.ok, true);
  assert.equal(undone.tasks.length, 1);
  assert.equal(undone.tasks[0].done, false);
  assert.equal(undone.tasks[0].doneAt, null);
  assert.equal(undone.tasks.filter(function(x){ return x.id === done.generated.id; }).length, 0);
});

test("F-03-AC-02 / AC-03：撤销窗口 5 秒（超时不回滚）", () => {
  assert.equal(todo.undoActive({ ts: 1000 }, 4000), true);
  assert.equal(todo.undoActive({ ts: 1000 }, 5999), true);
  assert.equal(todo.undoActive({ ts: 1000 }, 6000), false);
  assert.equal(todo.undoActive(null, 1000), false);
  assert.equal(todo.undoActive({}, 1000), false);
});

test("F-03-AC-05：取消完成 → 回到未完成段（按其 dueISO 归段）", () => {
  const tasks = [
    T({ id: "a", dueISO: "2026-11-01", done: true, doneAt: noon(TODAY) }),
    T({ id: "b", dueISO: TODAY, done: true, doneAt: noon(TODAY) })
  ];
  const r = todo.uncompleteTask(tasks, "a");
  assert.equal(r.ok, true);
  assert.equal(r.task.done, false);
  const g = todo.groupTasks(r.tasks, TODAY);
  assert.equal(g.later.length, 1);         // 回到「以后」段
  assert.equal(g.later[0].id, "a");
});

test("F-02-AC-07 / F-07-AC-03：清除已完成 → 未完成条目不受影响", () => {
  const tasks = [
    T({ id: "a", done: true, doneAt: noon(TODAY) }),
    T({ id: "b", dueISO: TODAY })
  ];
  const left = todo.clearDone(tasks);
  assert.equal(left.length, 1);
  assert.equal(left[0].id, "b");
});

test("F-03-AC-07：完成是 1 步 —— completeTask **不返回任何需要确认的标记**", () => {
  const r = todo.completeTask([T({ id: "a" })], "a", TODAY, 0);
  assert.equal(r.ok, true);
  assert.equal(r.task.done, true);
  assert.equal(r.generated, null);        // 不重复 → 不生成下一条
});

/* ==========================================================================
 * 6. 建条目 / 改条目 / 归一化
 * ========================================================================== */

test("makeTask：字段齐全（id/title/dueISO/repeat/note/source/done/doneAt/createdAt）", () => {
  const t = todo.makeTask({
    title: "  交周报  ", dueISO: "2026-10-26", repeat: "weekly",
    note: " 发给组长 ", source: "voice", now: new Date(2026, 9, 25, 8, 12, 33)
  });
  assert.equal(t.title, "交周报");
  assert.equal(t.note, "发给组长");
  assert.equal(t.dueISO, "2026-10-26");
  assert.equal(t.repeat, "weekly");
  assert.equal(t.source, "voice");
  assert.equal(t.done, false);
  assert.equal(t.doneAt, null);
  assert.equal(t.createdAt, new Date(2026, 9, 25, 8, 12, 33).toISOString());
  assert.ok(t.id && t.id.length > 0);
  assert.deepEqual(Object.keys(t), ["id", "title", "dueISO", "repeat", "note", "source", "done", "doneAt", "createdAt"]);
});

test("makeTask：dueISO 可为空（没定日期）；非法日期 → 当作没定日期", () => {
  assert.equal(todo.makeTask({ title: "买牛奶" }).dueISO, "");
  assert.equal(todo.makeTask({ title: "买牛奶", dueISO: "2026-02-30" }).dueISO, "");
  assert.equal(todo.makeTask({ title: "买牛奶", dueISO: "2026-13-01" }).dueISO, "");
  assert.equal(todo.makeTask({ title: "买牛奶", dueISO: null }).dueISO, "");
});

test("makeTask：source 缺省 = manual；集外来源 → manual", () => {
  assert.equal(todo.makeTask({ title: "x" }).source, "manual");
  assert.equal(todo.makeTask({ title: "x", source: "weird" }).source, "manual");
  assert.equal(todo.makeTask({ title: "x", source: "repeat" }).source, "repeat");
});

test("makeTask：标题裁剪到 50 字；备注裁剪到 200 字", () => {
  const long = new Array(60).join("字");
  assert.equal(todo.makeTask({ title: long }).title.length, 50);
  const longNote = new Array(300).join("a");
  assert.equal(todo.makeTask({ title: "x", note: longNote }).note.length, 200);
});

test("validateTask：标题空 / 标题超长 / 日期非法 / 重复缺到期日（四个错误码）", () => {
  assert.equal(todo.validateTask({ title: "" }).err, "title_empty");
  assert.equal(todo.validateTask({ title: "   " }).err, "title_empty");
  assert.equal(todo.validateTask({ title: null }).err, "title_empty");
  assert.equal(todo.validateTask({ title: new Array(52).join("字") }).err, "title_too_long");
  assert.equal(todo.validateTask({ title: "x", dueISO: "2026-02-30" }).err, "date_invalid");
  assert.equal(todo.validateTask({ title: "x", repeat: "weekly" }).err, "repeat_need_due");
  assert.equal(todo.validateTask({ title: "x", dueISO: "2026-10-26", repeat: "weekly" }).ok, true);
  assert.equal(todo.validateTask({ title: "x" }).ok, true);
});

test("editTask：id / createdAt 不变；改标题与到期日生效", () => {
  const t = todo.makeTask({ title: "交周报", dueISO: "2026-10-26", now: 0 });
  const e = todo.editTask(t, { title: "交月报", dueISO: "2026-11-02" });
  assert.equal(e.id, t.id);
  assert.equal(e.createdAt, t.createdAt);
  assert.equal(e.title, "交月报");
  assert.equal(e.dueISO, "2026-11-02");
  assert.equal(e.repeat, t.repeat);
  assert.notEqual(e, t);                      // 新对象（不改原对象）
  assert.equal(t.title, "交周报");
});

test("editTask：改成「重复但没到期日」→ 重复规则清空（不生效）", () => {
  const t = todo.makeTask({ title: "交周报", dueISO: "2026-10-26", repeat: "weekly", now: 0 });
  const e = todo.editTask(t, { dueISO: "" });
  assert.equal(e.dueISO, "");
  assert.equal(e.repeat, "");
});

test("normTasks：脏数据收敛（丢非法条目 / 非法 repeat / 裁剪 / 补 id 与 createdAt）", () => {
  const raw = [
    null,
    "不是对象",
    { id: "a", title: "买牛奶", dueISO: "2026-10-26", repeat: "weekly", note: "x", source: "voice", done: false, createdAt: "2026-10-20T00:00:00.000Z" },
    { id: "b", title: "", dueISO: "2026-10-26" },                       // 无标题 → 丢
    { id: "c", title: "脏重复", dueISO: "2026-10-26", repeat: "每小时" }, // 非法 repeat → 不重复
    { id: "d", title: "坏日期", dueISO: "2026-02-30" },                  // 非法日期 → 没定日期
    { title: "没 id", dueISO: "" },                                      // 补 id
    { id: "e", title: "没重复但没到期日", dueISO: "", repeat: "daily" }  // 重复缺到期日 → 清空重复
  ];
  const out = todo.normTasks(raw, 0);
  assert.equal(out.length, 5);
  assert.deepEqual(out.map(function(x){ return x.title; }),
    ["买牛奶", "脏重复", "坏日期", "没 id", "没重复但没到期日"]);
  assert.equal(out[1].repeat, "");
  assert.equal(out[2].dueISO, "");
  assert.ok(out[3].id && out[3].id.length > 0);
  assert.equal(out[4].repeat, "");
});

test("normTasks：非数组 → 空数组；不修改原数组", () => {
  assert.deepEqual(todo.normTasks(null), []);
  assert.deepEqual(todo.normTasks(undefined), []);
  assert.deepEqual(todo.normTasks("x"), []);
  const raw = [T({ id: "a" })];
  const out = todo.normTasks(raw, 0);
  assert.notEqual(out, raw);
  assert.equal(raw.length, 1);
});

test("normTasks：done = true 但没有 doneAt → doneAt = null；done = false 时丢掉 doneAt", () => {
  const out = todo.normTasks([
    { id: "a", title: "x", done: true },
    { id: "b", title: "y", done: false, doneAt: "2026-10-25T00:00:00.000Z" }
  ], 0);
  assert.equal(out[0].done, true);
  assert.equal(out[0].doneAt, null);
  assert.equal(out[1].done, false);
  assert.equal(out[1].doneAt, null);
});

/* ==========================================================================
 * 7. 导出（F-07-AC-05）
 * ========================================================================== */

test("F-07-AC-05：导出 JSON 与本地存储**同构**（字段名不另起一套）", () => {
  const tasks = [todo.makeTask({ title: "交周报", dueISO: "2026-10-26", repeat: "weekly", source: "voice", now: 0 })];
  // ⚠️ **ARCH-02 方案 a（D-214 已裁定）**：导出时刻与数据更新时间**分属两个字段**。
  const out = JSON.parse(todo.exportTasksJSON(tasks, { updatedAt: 1700000000000, exportedAt: 1767225600000 }));
  assert.equal(out.version, 1);
  assert.equal(out.updatedAt, 1700000000000, "updatedAt = 数据更新时间（存储原值）");
  assert.equal(out.exportedAt, 1767225600000, "exportedAt = 导出时刻");
  assert.equal(out.tasks.length, 1);
  assert.deepEqual(Object.keys(out.tasks[0]),
    ["id", "title", "dueISO", "repeat", "note", "source", "done", "doneAt", "createdAt"]);
  assert.equal(out.tasks[0].title, "交周报");
  assert.equal(out.tasks[0].repeat, "weekly");
  assert.equal(out.tasks[0].source, "voice");
});

test("导出：旧的「数字」调用形状（过渡兼容）→ 落到 exportedAt，updatedAt 留 null（未知）", () => {
  // ⚠️ **过渡兼容**：`pages/todo/export` 目前仍按旧形状调用（传一个数字）→
  //   该数字是「导出时刻」→ 落到 `exportedAt`；`updatedAt`（数据更新时间）此时**未知** → null。
  //   → **页面层必须改用对象形状**（把存储信封的 `updatedAt` 传进来）→ 见 T-todo-001。
  const out = JSON.parse(todo.exportTasksJSON([todo.makeTask({ title: "x", now: 0 })], 0));
  assert.equal(out.version, 1);
  assert.equal(out.exportedAt, 0, "旧形状的数字 = 导出时刻");
  assert.equal(out.updatedAt, null, "旧形状拿不到数据更新时间 → null（未知），不是导出时刻");
});

test("F-07-AC-08：导出内容**不含**识别密钥 / 默认工具 / 其他工具数据", () => {
  const out = JSON.parse(todo.exportTasksJSON([todo.makeTask({ title: "x", now: 0 })], { updatedAt: 0, exportedAt: 0 }));
  const keys = Object.keys(out);
  assert.deepEqual(keys, ["version", "updatedAt", "tasks", "exportedAt"]);
  const s = JSON.stringify(out);
  assert.equal(s.indexOf("apiKey"), -1);
  assert.equal(s.indexOf("sk-"), -1);
  // ⚠️ **D-187**：默认工具那个字段已随功能整体删除 → 不再单独点名它；
  //   上面的「键集合恰好是 version / updatedAt / tasks / exportedAt」这条**已经把任何多余字段挡在外面**。
});

/* ==========================================================================
 * 8. i18n 命名空间
 * ========================================================================== */

test("i18n：命名空间是纯数据，且**不含**「台账」、不承诺推送", () => {
  assert.equal(todoData.title, "待办");
  assert.equal(typeof todoData.subTitle, "string");
  // 每个错误码都**必须有对应的 i18n 文案**（页面按 `L.err[err]` 取用）
  for (const code of Object.keys(todo.TODO_ERR).map(function(k){ return todo.TODO_ERR[k]; })){
    assert.ok(Object.prototype.hasOwnProperty.call(todoData.err, code),
      "i18n 缺少错误码文案：" + code);
    assert.equal(typeof todoData.err[code], "string");
    assert.ok(todoData.err[code].length > 0);
  }
  const flat = [];
  (function walk(o){ for (const k in o){ if (typeof o[k] === "object") walk(o[k]); else flat.push(String(o[k])); } })(todoData);
  for (const s of flat){
    assert.equal(s.indexOf("台账"), -1, "i18n 文案出现内部术语「台账」");
    assert.equal(/推送|定时通知|到点提醒/.test(s), false, "i18n 文案承诺了做不到的提醒：" + s);
  }
});

test("i18n：占位符只用 {n} {m} {d} {name}（**都已有调用点** → 不会成孤儿）", () => {
  const used = new Set();
  (function walk(o){ for (const k in o){ if (typeof o[k] === "object") walk(o[k]); else used.add(o[k]); } })(todoData);
  const ph = new Set();
  for (const s of used){
    for (const m of s.match(/\{(\w+)\}/g) || []) ph.add(m.slice(1, -1));
  }
  assert.deepEqual([...ph].sort(), ["d", "m", "n", "name"]);
});

/* ==========================================================================
 * 9. AI 抽取层（`utils/todo-ai.js`）
 * ========================================================================== */

test("抽取提示词：要求「只输出 JSON」「相对日期原样返回」「抽不到就留空」", () => {
  const p = todoAi.TODO_EXTRACT_PROMPT;
  assert.ok(p.indexOf("你从一段中文口语里抽取待办信息") >= 0);
  assert.ok(p.indexOf("只输出一个 JSON 对象") >= 0);
  assert.ok(p.indexOf("相对日期不要换算") >= 0);
  assert.ok(p.indexOf("留空") >= 0);
  assert.ok(p.indexOf("daily / weekly / monthly / yearly") >= 0);
  assert.equal(todoAi.buildExtractPrompt(), p);
  assert.ok(todoAi.buildExtractPrompt(TODAY).indexOf(TODAY) > 0);
});

test("parseExtract：抽到的字段归一化（标题 / 相对日期 / 重复 / 备注）", () => {
  const r = todoAi.parseExtract({ title: "交周报", dueDate: "明天", repeat: "weekly", note: "发给组长" }, TODAY);
  assert.equal(r.ok, true);
  assert.equal(r.title, "交周报");
  assert.equal(r.relDate, "明天");
  assert.equal(r.dueISO, "2026-10-26");      // **客户端按设备本地日期换算**
  assert.equal(r.repeat, "weekly");
  assert.equal(r.note, "发给组长");
  assert.deepEqual(r.reasons, []);
});

test("parseExtract：抽不准就留空（**绝不填错值**）", () => {
  const r = todoAi.parseExtract({ title: "", dueDate: "乱写的日期", repeat: "每小时" }, TODAY);
  assert.equal(r.ok, false);
  assert.equal(r.title, "");
  assert.equal(r.dueISO, "");
  assert.equal(r.repeat, "");
  const codes = r.reasons.map(function(x){ return x.code; });
  assert.ok(codes.indexOf("title_empty") >= 0);
  assert.ok(codes.indexOf("date_invalid") >= 0);
  assert.ok(codes.indexOf("repeat_invalid") >= 0);
});

test("parseExtract：模型返回的字符串 JSON 也能解析；坏 JSON → 空结果 + 原因", () => {
  const r = todoAi.parseExtract("{\"title\":\"买牛奶\"}", TODAY);
  assert.equal(r.title, "买牛奶");
  const bad = todoAi.parseExtract("这不是 JSON", TODAY);
  assert.equal(bad.ok, false);
  assert.equal(bad.title, "");
  assert.equal(bad.reasons[0].code, "parse_failed");
});

test("parseExtract：**客户端扫到的相对日期优先于**模型给的 ISO 日期（R-03）", () => {
  const r = todoAi.parseExtract({ title: "交周报", dueDate: "2026-12-31" }, TODAY, "明天下午交周报");
  assert.equal(r.dueISO, "2026-10-26");      // 用客户端扫到的「明天」，不是模型给的日期
  assert.equal(r.relDate, "明天");
});

test("相对日期换算在**客户端**（模型只转述）：今天 / 明天 / 后天 / 大后天 / 昨天 / 前天", () => {
  assert.equal(todoAi.resolveRelativeDate("今天", TODAY), "2026-10-25");
  assert.equal(todoAi.resolveRelativeDate("明天", TODAY), "2026-10-26");
  assert.equal(todoAi.resolveRelativeDate("后天", TODAY), "2026-10-27");
  assert.equal(todoAi.resolveRelativeDate("大后天", TODAY), "2026-10-28");
  assert.equal(todoAi.resolveRelativeDate("昨天", TODAY), "2026-10-24");
  assert.equal(todoAi.resolveRelativeDate("前天", TODAY), "2026-10-23");
  assert.equal(todoAi.resolveRelativeDate("乱说", TODAY), "");
});

test("相对日期：星期几（今天 = 周日）→ 本周 / 下周", () => {
  assert.equal(todoAi.resolveRelativeDate("周一", "2026-10-28"), "2026-11-02");   // 本周周一已过 → 下周一
  assert.equal(todoAi.resolveRelativeDate("周五", "2026-10-28"), "2026-10-30");
  assert.equal(todoAi.resolveRelativeDate("下周五", "2026-10-28"), "2026-11-06");
  assert.equal(todoAi.resolveRelativeDate("周五", "2026-10-30"), "2026-10-30");    // 今天算今天
  assert.equal(todoAi.resolveRelativeDate("周末", "2026-10-28"), "2026-10-31");
  assert.equal(todoAi.resolveRelativeDate("下周", "2026-10-28"), "2026-11-02");
});

test("跨年：12 月 31 日说「明天」= 次年 1 月 1 日（**设备本地日期**）", () => {
  assert.equal(todoAi.resolveRelativeDate("明天", "2026-12-31"), "2027-01-01");
  assert.equal(todoAi.resolveRelativeDate("后天", "2026-12-31"), "2027-01-02");
});

test("规则兜底：从中文口语里抽标题 / 相对日期 / 重复（原型示例句）", () => {
  const r = todoAi.ruleFallback("明天下午三点交周报，每周都要写", TODAY);
  assert.equal(r.title, "交周报");
  assert.equal(r.relDate, "明天");
  assert.equal(r.dueISO, "2026-10-26");
  assert.equal(r.repeat, "weekly");
});

test("规则兜底：没有日期就留空（**不编日期**）", () => {
  const r = todoAi.ruleFallback("买牛奶", TODAY);
  assert.equal(r.title, "买牛奶");
  assert.equal(r.dueISO, "");
  assert.equal(r.relDate, "");
  assert.equal(r.repeat, "");
});

test("规则兜底：空文本 → 空结果 + 原因（页面据此给「手动输入」出口）", () => {
  const r = todoAi.ruleFallback("", TODAY);
  assert.equal(r.ok, false);
  assert.equal(r.title, "");
  assert.equal(r.reasons[0].code, "parse_failed");
});

/* ==========================================================================
 * 10. 纪律自检（L1 零中文 / 无宿主 API）
 * ========================================================================== */

test("纪律：L1 **零中文字面量**（剥注释后逐条扫）+ 零 wx.* + 零 require", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "utils", "todo.js"), "utf8");
  const cjk = scanLiterals(src).filter(function(s){ return /[一-龥]/.test(s); });
  assert.deepEqual(cjk, [], "utils/todo.js 出现中文字面量：" + cjk.join(" | "));
  const code = stripComments(src);
  assert.equal(code.indexOf("wx."), -1, "L1 不得出现 wx.*");
  assert.equal(/\brequire\s*\(/.test(code), false, "L1 不得 require 任何模块");
});

test("纪律：todo-ai.js 的中文**只有**抽取提示词那一段", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "utils", "todo-ai.js"), "utf8");
  const cjk = scanLiterals(src).filter(function(s){ return /[一-龥]/.test(s); });
  assert.ok(cjk.length > 0, "todo-ai.js 应当有抽取提示词");
  const prompt = todoAi.TODO_EXTRACT_PROMPT;
  for (const s of cjk){
    assert.ok(prompt.indexOf(s) >= 0 || s === "当前日期：",
      "todo-ai.js 里出现了**提示词之外**的中文：" + s);
  }
  // 规则兜底里的中文关键词**必须写成 Unicode 转义**（否则第四闸判红）
  const raw = scanLiterals(src).join("");
  assert.equal(/[一-龥]/.test(raw.replace(prompt, "").replace("当前日期：", "")), false,
    "todo-ai.js 除提示词外不得出现中文字面量");
});

test("纪律：todo-ai.js **不得**出现 wx.request / wx.uploadFile（识别通道只在 utils/ai.js）", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "utils", "todo-ai.js"), "utf8");
  const code = stripComments(src);
  assert.equal(code.indexOf("wx.request"), -1);
  assert.equal(code.indexOf("wx.uploadFile"), -1);
  assert.equal(code.indexOf("wx."), -1);
});
