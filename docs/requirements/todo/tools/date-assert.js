/**
 * 从 prototype.html 里**原样抽取**日期与重复算法，在 node 里跑断言。
 * 两条语义分开测：
 *   ① nextDue 语义 = **今天之后（含今天）的第一个符合规则的日子**；
 *   ② addMonths 的月末对齐（31 号 → 短月取月末）。
 */
const fs = require("fs");
const path = require("path");

/**
 * ⚠️ **r62 · 路径改成仓库内相对路径**：
 *   此前这里写死的是**已不存在的 worktree 绝对路径**
 *   （`/Users/LXH/claude/CC-Helper-todo/…` —— 那是当初「单开 worktree 做待办模块」时的路径，
 *   worktree 早已不存在 → 这个工具**跑不起来** → 「改日期算法后必须重跑」这条纪律**形同虚设**）。
 *   → 改成 `__dirname` 相对定位 → **谁在哪个检出里跑都指向同一份原型**。
 *   ⚠️ **它是原型的回归基准**：小程序端的 `utils/todo.js` 必须与它**逐条一致**（见 `miniprogram/tests/todo.test.js`）。
 */
/**
 * ⚠️ **D-188（2026-11-04）· 抽取源改道**：
 *   待办模块原型 `docs/requirements/todo/prototypes/prototype.html` 已**并入整合原型并 `git rm`**
 *   → 抽取源改为**仓库根的整合原型** `prototype/index.html`（循 `tools/selfcheck.js:8698` 先例）。
 *   ⚠️ **为什么必须「只取待办模块那一段」**（不能整文件匹配）：
 *     ① 整合原型里**四个模块并排**，且 D-188 把与主原型 L1 同名的日期函数**统一改名**
 *        （`toISO`→`m_toISO`、`today`→`m_today`、`fromISO`→`m_fromISO`、
 *          `addDays`→`m_addDays`、`addMonths`→`m_addMonths`）
 *        → 旧名在文件里**根本不存在**，整文件正则会直接「抽不到」；
 *     ② 就算按新名整文件匹配，**首个命中也会落到别的模块**（记账的 `m_addMonths` 在待办段之前）
 *        → 抽到的不是待办的实现 = **断言跑在错的算法上**（假绿 / 假红都危险）。
 *   → 故：先**切出待办模块段**，再在该段内抽取（代码与并入前**逐字同源**，只差上述改名）。
 */
const ROOT = path.join(__dirname, "..", "..", "..", "..");   // docs/requirements/<mod>/tools → 仓库根
const FILE = path.join(ROOT, "prototype", "index.html");
const ALL = fs.readFileSync(FILE, "utf8");

/**
 * 切出整合原型里**某一个模块**的那一段。
 * ⚠️ 只在**内联 `<script>` 之后**找（CSS 段里也有同名标记 → 会切到样式表里去）。
 */
function moduleSection(name){
  const js = ALL.slice(ALL.lastIndexOf("<script>"));
  const marker = "D-188 · 模块并入段 —— " + name;
  const i = js.indexOf(marker);
  if (i < 0) throw new Error("整合原型里找不到模块段：" + name);
  const j = js.indexOf("D-188 · 模块并入段 —— ", i + marker.length);
  return js.slice(i, j < 0 ? js.length : j);
}
const src = moduleSection("todo");

function grab(re, name) {
  const m = src.match(re);
  if (!m) throw new Error("抽不到函数: " + name);
  return m[0];
}

const CODE = [
  // ⚠️ **D-188**：这五个函数与主原型 L1 同名 → 并入时统一加了 `m_` 前缀（见文件头注记）
  grab(/function m_toISO\(d\)\{[^}]*\}/, "m_toISO"),
  grab(/function m_today\(\)\{[^}]*\}/, "m_today"),
  grab(/function m_fromISO\(s\)\{[^}]*\}/, "m_fromISO"),
  grab(/function m_addDays\(d,n\)\{[^}]*\}/, "m_addDays"),
  grab(/function m_addMonths\(d,m\)\{[^}]*\}/, "m_addMonths"),
  grab(/function nextDue\(t\)\{[\s\S]*?\n\}/, "nextDue"),
].join("\n");

/** 以指定日期当「今天」造一套运行时 */
function withToday(todayISO) {
  return new Function(
    CODE + `
    const T0 = m_fromISO("${todayISO}");
    return { nextDue, m_toISO, m_fromISO, m_addMonths, m_addDays, T0 };
  `
  )();
}

let pass = 0, fail = 0;
function eq(actual, expected, label) {
  if (actual === expected) { pass++; console.log("  ✓ " + label + " → " + actual); }
  else { fail++; console.log("  ✗ " + label + " → 实际 " + actual + " / 期望 " + expected); }
}

const T = "2026-10-25";
const M = withToday(T);
console.log("「今天」= " + T + "\n");

console.log("【每年 · 本轮新增】");
eq(M.nextDue({ dueISO: "2026-12-31", repeat: "yearly" }), "2027-12-31", "每年 12-31 → 次年 12-31");
eq(M.nextDue({ dueISO: "2026-10-25", repeat: "yearly" }), "2027-10-25", "每年 今天 → 次年同一天");
eq(M.nextDue({ dueISO: "2026-03-01", repeat: "yearly" }), "2027-03-01", "每年 3-01 → 次年 3-01");
eq(M.nextDue({ dueISO: "2024-02-29", repeat: "yearly" }), "2027-02-28", "每年 2/29 → 2/28（且顺延到今天之后）");
eq(M.nextDue({ dueISO: "2025-06-30", repeat: "yearly" }), "2027-06-30", "每年 6-30 已逾期 → 顺延到今天之后的 6-30");

console.log("\n【nextDue 统一语义：今天之后（含今天）的第一个符合规则的日子】");
eq(M.nextDue({ dueISO: "2026-10-25", repeat: "daily" }), "2026-10-26", "每日 今天 → 明天");
eq(M.nextDue({ dueISO: "2026-10-25", repeat: "weekly" }), "2026-11-01", "每周 今天 → +7 天");
eq(M.nextDue({ dueISO: "2026-09-01", repeat: "weekly" }), "2026-10-27", "每周 9-01 逾期 → 10-27（之后的最近同星期几）");
eq(M.nextDue({ dueISO: "2026-09-01", repeat: "daily" }), "2026-10-25", "每日 9-01 逾期 → 10-25（今天）");

console.log("\n【顺延时「日号不漂移」（本轮修掉的缺陷）】");
eq(M.nextDue({ dueISO: "2026-01-31", repeat: "monthly" }), "2026-10-31", "每月 1-31 逾期 → 10-31（保持 31 号）");
eq(M.nextDue({ dueISO: "2026-01-30", repeat: "monthly" }), "2026-10-30", "每月 1-30 逾期 → 10-30（保持 30 号）");
eq(M.nextDue({ dueISO: "2026-01-15", repeat: "monthly" }), "2026-11-15", "每月 1-15 逾期 → 11-15（10-15 已过，仍是过去）");

console.log("\n【月末对齐（在「今天」之前的场景下单独验）】");
const M2 = withToday("2026-01-05");
eq(M2.nextDue({ dueISO: "2026-01-31", repeat: "monthly" }), "2026-02-28", "每月 1-31 → 2-28（2 月短，取月末）");
eq(M2.nextDue({ dueISO: "2026-01-30", repeat: "monthly" }), "2026-02-28", "每月 1-30 → 2-28（不顺延到 3 月）");
eq(M2.nextDue({ dueISO: "2024-02-29", repeat: "yearly" }), "2026-02-28", "每年 2/29 → 顺延到今天之后的 2-28");
eq(M2.nextDue({ dueISO: "2026-01-31", repeat: "yearly" }), "2027-01-31", "每年 1-31 → 次年 1-31");

console.log("\n【边界】");
eq(M.nextDue({ dueISO: null, repeat: "none" }), null, "无到期日 → 无下一条");
eq(M.nextDue({ dueISO: "2026-10-25", repeat: "none" }), "2026-10-25", "不重复 → 原样返回（不生成）");

console.log("\n合计：" + pass + " 通过 / " + fail + " 失败");
process.exit(fail ? 1 : 0);
