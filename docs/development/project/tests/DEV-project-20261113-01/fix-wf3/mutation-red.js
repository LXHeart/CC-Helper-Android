/**
 * WF3 修复轮 · 「临时破坏被测行为 → 用例转红 → 恢复 → 转绿」转红实验（自动化）
 * ============================================================================
 * ⚠️ **为什么要有这份脚本**（测试有效性审查 REVISE-1）：
 *   上一修复轮声称「护栏 5 条均经变异验证转红」但**零留痕** → 不可复核。
 *   本脚本把每个护栏的「变异点 / 红断言 / 还原确认」**逐条落成日志**（本目录 `*.log`）。
 *
 * ⚠️ **实验口径**（每个护栏一条）：
 *   ① **临时破坏**被测行为（改一处生产代码 → 该护栏的判据必然不成立）；
 *   ② 跑该护栏所在的测试文件 → **必须转红**（且红在**那条护栏**上，不是别的用例）；
 *   ③ **恢复**生产代码（逐字节还原，校验还原后文件与实验前完全一致）；
 *   ④ 再跑一次 → **必须转绿**（还原确认）。
 *
 * ⚠️ **只改一处**（`from` 必须在目标文件里**恰好命中一次**）→ 红的因果链唯一。
 * ⚠️ **跑的是本轮的真实测试文件**（不另写临时断言）→ 证据与交付物同源。
 *
 * 用法：node mutation-red.js
 */
"use strict";

const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const ROOT = path.resolve(__dirname, "../../../../../../");
const EV = __dirname;
const LOGDIR = path.join(EV, "mutation-red");

/** 护栏清单（顺序 = 执行顺序；每条独立还原，互不影响）。 */
const EXPERIMENTS = [
  /* ---------- 上一修复轮的 5 条护栏（REVISE-1 要求补留痕） ---------- */
  {
    id: "01-bugqa2-1-savedid",
    guard: "BUG-QA2-1（t-expiry-001-continuity.test.js）",
    file: "miniprogram/pages/add/index.js",
    test: "miniprogram/tests/t-expiry-001-continuity.test.js",
    from: '          notifyHomeSaved(item.id);\n          wx.showToast({ title: i18n.t("toast.savedContinue"), icon: "none" });',
    to: '          // ⚠️ MUTATION(临时破坏): notifyHomeSaved(item.id);\n          wx.showToast({ title: i18n.t("toast.savedContinue"), icon: "none" });',
    why: "连续录入保存后不再把「刚保存的物品 id」交给首页 → 首页算不出 savedNotice → 用户点「完成」回首页看不到任何提示（静默消失）"
  },
  {
    id: "02-bugqa2-2-stackoutside-draft",
    guard: "BUG-QA2-2 主（t-todo-001-pages.test.js）",
    file: "miniprogram/pages/settings/index.js",
    test: "miniprogram/tests/t-todo-001-pages.test.js",
    from: "    todoStore.clearDrafts();",
    to: "    // ⚠️ MUTATION(临时破坏): todoStore.clearDrafts();",
    why: "设置中心清空待办后不清会话草稿表 → 栈外残留草稿作废不了 → 再进新增页仍显示「继续上一笔草稿」+ 旧标题"
  },
  {
    id: "03-bugqa2-2-todolocate",
    guard: "BUG-QA2-2 同类点·todoLocate（t-todo-001-pages.test.js）",
    file: "miniprogram/pages/settings/index.js",
    test: "miniprogram/tests/t-todo-001-pages.test.js",
    from: "      app.globalData.todoLocate = null;",
    to: "      // ⚠️ MUTATION(临时破坏): app.globalData.todoLocate = null;",
    why: "清空待办后「保存后定位」的交接值不作废 → 列表页照着它报一条已被清掉的待办的去向（界面说谎）"
  },
  {
    id: "04-bugqa2-2-clearbroken",
    guard: "BUG-QA2-2 同类点·清除损坏数据（t-todo-001-pages.test.js）",
    file: "miniprogram/pages/todo/index.js",
    test: "miniprogram/tests/t-todo-001-pages.test.js",
    from: "            self.invalidateSessionState();\n            self.setData({ loading: true, loadError: false });",
    to: "            // ⚠️ MUTATION(临时破坏): self.invalidateSessionState();\n            self.setData({ loading: true, loadError: false });",
    why: "列表页「清除损坏数据」这条清空链路不失效会话态 → 旧撤销条还在（旧撤销会复活一条已被清掉的待办）"
  },
  {
    id: "05-bugqa2-4-ma7",
    guard: "BUG-QA2-4（t-weight-001-pages.test.js）",
    file: "miniprogram/pages/weight/stats.js",
    test: "miniprogram/tests/t-weight-001-pages.test.js",
    from: '        ctx.setLineDash([4, 3]);\n        ctx.strokeStyle = "#cdc2b4";',
    to: '        ctx.setLineDash([]);\n        ctx.strokeStyle = "#cdc2b4";',
    why: "MA7 参考线画成实线 → 图例说有「最近 7 次参考均值」而图上没有那条虚线（界面说谎）"
  },

  /* ---------- 本轮新增的护栏（R-1 / R-2） ---------- */
  {
    id: "06-r1-expiry-form",
    guard: "R-1 保质期新增页表单草稿失效（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/pages/add/index.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: "    this.setData({\n      form: nf,\n      err: {},",
    to: "    this.setData({\n      // ⚠️ MUTATION(临时破坏): form: nf,\n      err: {},",
    why: "全量清空后保质期新增页的表单草稿不清 → 旧表单原样残留（F-07-AC-14：旧草稿不复活）"
  },
  {
    id: "07-r1-expiry-editingid",
    guard: "R-1 编辑态不留旧 id（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/pages/add/index.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: '    this.editingId = "";\n    this.saving = false;',
    to: '    // ⚠️ MUTATION(临时破坏): this.editingId = "";\n    this.saving = false;',
    why: "全量清空后编辑态仍留着旧 id → 保存时去改一条不存在的记录（界面说「已保存」而库里什么都没有）"
  },
  {
    id: "08-r1-ledger-add-form",
    guard: "R-1 记账「记一笔」表单草稿失效（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/pages/ledger/add.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: "      editing: false,\n      notFound: false,\n      form: form,",
    to: "      editing: false,\n      notFound: false,\n      // ⚠️ MUTATION(临时破坏): form: form,",
    why: "全量清空后记账表单的金额 / 备注草稿不清 → 旧表单原样残留（ledger B5.6 / F-06:28）"
  },
  {
    id: "09-r1-ledger-capture-review",
    guard: "R-1 记账采集页识别临时态失效（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/pages/ledger/capture.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: '      review: null,\n      editing: "",',
    to: '      // ⚠️ MUTATION(临时破坏): review: null,\n      editing: "",',
    why: "全量清空后采集页的核对浮层与草稿不清 → 旧识别结果复活"
  },
  {
    id: "10-r1-ledger-module-clear",
    guard: "R-1 记账模块级「清空账目」也失效会话态（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/pages/ledger/settings.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: "            self.invalidateLedgerSessionState();",
    to: "            // ⚠️ MUTATION(临时破坏): self.invalidateLedgerSessionState();",
    why: "「清空账目」成功后不失效账目模块的会话态 → 栈内记账表单草稿不清（F-06:28）"
  },
  {
    id: "11-r2-clear-idempotent",
    guard: "R-2 `todoStore.clear()` 空库幂等成功（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/utils/todo-store.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: "              resolve(true);                      // 平台 not found → 幂等成功",
    to: "              resolve(false);                     // ⚠️ MUTATION(临时破坏)：谎报失败",
    why: "空库清空待办报失败 → 设置中心弹「清空失败」而目标早已达成（界面说谎 · F-07-AC-07）"
  },
  {
    id: "12-r2-clear-real-failure",
    guard: "R-2 `todoStore.clear()` 真失败必须报失败（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/utils/todo-store.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: "              resolve(false);                     // 复查仍在 = 真没删掉",
    to: "              resolve(true);                      // ⚠️ MUTATION(临时破坏)：把真失败说成成功",
    why: "键真的还在却报成功 → 真失败被吞掉（用户以为清干净了，其实还在）"
  },
  {
    id: "13-r2-settings-empty-guard",
    guard: "R-2 设置中心 0 条时入口置灰 + 不弹确认框（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/pages/settings/index.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: '    if (this.data.todoEmpty){\n      wx.showToast({ title: L.todoClearEmptyHint, icon: "none", duration: 2000 });\n      return;\n    }',
    to: "    // ⚠️ MUTATION(临时破坏): 0 条时也照弹确认框（那个动作必然无意义）",
    why: "0 条时仍弹确认框并执行清空 → 界面给出无意义的动作与提示"
  },
  {
    id: "14-r2-settings-empty-calc",
    guard: "R-2 设置中心「有 1 条 → 入口可点」（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/pages/settings/index.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: "todoTotal: tasks.length, todoEmpty: tasks.length === 0 });",
    to: "todoTotal: tasks.length, todoEmpty: true });",
    why: "把「空库」判据写成恒真 → 有待办时也把入口置灰（正常路径被误伤）"
  },
  {
    id: "15-r1-settings-no-self-recursion",
    guard: "R-1 附带 · 设置中心的失效链路不许自递归（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/pages/settings/index.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: "          if (!p || p === this) continue;",
    to: "          if (!p) continue;",
    why: "失效链路调自己 → 每层重跑一遍失效逻辑 → 递归到栈溢出（「清空全部数据」卡住十几秒）"
  },
  {
    id: "16-r1-ledger-no-self-recursion",
    guard: "R-1 附带 · 记账设置页的模块级失效不许自递归（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/pages/ledger/settings.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: "          if (!p || p === this) continue;",
    to: "          if (!p) continue;",
    why: "模块级失效调自己 → 递归到栈溢出（模块级「清空账目」会卡住）"
  },
  {
    id: "17-r1-title-sync",
    guard: "R-1 附带 · 编辑态标题跟着回「添加」（fix-wf3-session-invalidate.test.js）",
    file: "miniprogram/pages/add/index.js",
    test: "miniprogram/tests/fix-wf3-session-invalidate.test.js",
    from: '    wx.setNavigationBarTitle({ title: this.data.editing ? i18n.ns("add").titleEdit : i18n.ns("add").title });',
    to: '    // ⚠️ MUTATION(临时破坏): 不再同步导航栏标题',
    why: "清空后本页已不是编辑态 → 标题不许还写着「编辑物品」"
  }
];

/** 跑一个测试文件 → {code, out}。 */
function runTest(rel){
  let code = 0;
  let out = "";
  try{
    out = execFileSync(process.execPath, ["--test", rel], { cwd: ROOT, encoding: "utf8", timeout: 180000, maxBuffer: 64 * 1024 * 1024 });
  }catch(e){
    code = (e && typeof e.status === "number") ? e.status : 1;
    out = (e && e.stdout) ? e.stdout : String(e);
  }
  return { code: code, out: out };
}

/** 从测试输出里摘出「失败的用例名」与「通过数」。 */
function digest(out){
  const fails = [];
  const re = /^not ok \d+ - (.*)$/gm;
  let m;
  while ((m = re.exec(out))) fails.push(m[1].trim());
  const p = out.match(/^# pass (\d+)$/m);
  const f = out.match(/^# fail (\d+)$/m);
  return { fails: fails, pass: p ? Number(p[1]) : null, fail: f ? Number(f[1]) : null };
}

let allOk = true;
const summary = [];

for (const e of EXPERIMENTS){
  const abs = path.join(ROOT, e.file);
  const original = fs.readFileSync(abs, "utf8");
  const hits = original.split(e.from).length - 1;
  const logPath = path.join(LOGDIR, e.id + ".log");
  const L = [];
  L.push("=== 转红实验 " + e.id + " ===");
  L.push("护栏：" + e.guard);
  L.push("被破坏的生产文件：" + e.file);
  L.push("变异点（破坏的行为）：" + e.why);
  L.push("测试文件：" + e.test);
  L.push("变异片段命中次数：" + hits + "（必须恰好 1 次 → 因果链唯一）");
  L.push("时间：" + new Date().toISOString());
  L.push("");
  if (hits !== 1){
    L.push("❌ **实验无效**：变异片段在目标文件里命中 " + hits + " 次（必须恰好 1 次）→ 不做破坏、不跑测试。");
    fs.writeFileSync(logPath, L.join("\n") + "\n");
    allOk = false;
    summary.push(e.id + " · 实验无效（变异片段命中 " + hits + " 次）");
    continue;
  }

  // —— ① 临时破坏 ——
  fs.writeFileSync(abs, original.replace(e.from, e.to));
  let red = null;
  let green = null;
  try{
    // —— ② 必须转红 ——
    red = runTest(e.test);
    const dRed = digest(red.out);
    L.push("");
    L.push("---- ① 破坏后跑测试（**必须转红**）----");
    L.push("$ node --test " + e.test);
    L.push("退出码：" + red.code + "（非 0 = 红）");
    L.push("通过数 / 失败数：" + dRed.pass + " / " + dRed.fail);
    L.push("红在的用例：");
    for (const f of dRed.fails) L.push("  ✗ " + f);
    if (red.code === 0) L.push("❌ **没有转红**（用例全绿）→ 该护栏在这个变异点上是恒真的。");
    else L.push("✅ 已转红。");
  } finally {
    // —— ③ 恢复（逐字节）——
    fs.writeFileSync(abs, original);
  }

  // —— ④ 还原确认（跑一次 → 必须转绿）——
  green = runTest(e.test);
  const dGreen = digest(green.out);
  const restored = fs.readFileSync(abs, "utf8") === original;
  L.push("");
  L.push("---- ② 恢复后跑测试（**必须转绿**）----");
  L.push("$ node --test " + e.test);
  L.push("退出码：" + green.code + "（0 = 绿）");
  L.push("通过数 / 失败数：" + dGreen.pass + " / " + dGreen.fail);
  L.push("逐字节还原校验：" + (restored ? "✅ 一致" : "❌ 不一致"));
  L.push("");
  const ok = (red && red.code !== 0) && (green && green.code === 0) && restored;
  L.push(ok ? "✅ 结论：可证伪（破坏 → 红；恢复 → 绿；文件逐字节还原）" : "❌ 结论：不可证伪（见上）");
  fs.writeFileSync(logPath, L.join("\n") + "\n");
  if (!ok) allOk = false;
  summary.push(e.id + " · " + (ok ? "可证伪 ✅（红 " + digest(red.out).fail + " 条 → 绿 " + digest(green.out).pass + " 条）" : "不可证伪 ❌"));
  console.log(summary[summary.length - 1]);
}

const sumPath = path.join(LOGDIR, "SUMMARY.txt");
fs.writeFileSync(sumPath,
  "WF3 修复轮 · 护栏转红实验汇总（" + new Date().toISOString() + "）\n" +
  "口径：临时破坏 → 用例转红 → 恢复（逐字节）→ 用例转绿\n" +
  "逐条日志见本目录 <id>.log\n\n" + summary.join("\n") + "\n\n" +
  "全部可证伪：" + (allOk ? "是" : "否") + "\n");
console.log("\n全部可证伪：" + (allOk ? "是" : "否") + "（汇总：" + sumPath + "）");
process.exitCode = allOk ? 0 : 1;
