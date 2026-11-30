#!/usr/bin/env node
// ============================================================================
// cc_helper_app/tool/l1_golden/export_golden.mjs —— Android 兼容金样本导出脚本
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「测试护栏迁移方案」
//       第一步「依赖图谱盘点定集」/ 第二步「双层护栏」第 1 条「金样本对照（硬护栏）」
//
// 【金样本的语义（不可扭曲）】
//   **原 JS 实现是权威**，Dart 输出必须**逐值一致**；
//   不一致即**移植缺陷**（**不是改 fixture 凑绿**，quality 纪律）。
//   → 因此本脚本的输入来自归档的历史纯逻辑快照（source/utils/*.js），
//     不是来自 Dart 侧，也不是来自「跑一遍 Dart 再录一遍」。
//
// 【导出内容】
//   fixture JSON：`{ module, case, input, output }` 列表，含**边界与失败用例**。
//   Dart 侧 `cc_helper_app/test/l1_golden/` 消费同一 fixture **逐值断言**。
//
// 【本批状态：骨架】
//   批 0（client-infra-b0）只搭**骨架 + README 说明用法**；
//   **金样本全集生成留批 2**（client-l1-b2，§4 批 2「A 类全量金样本对照一致」为硬条件）。
//   当前脚本能跑通的是「自检模式」：验证工具链可加载 L1、目录结构正确、
//   输出 schema 与 Dart 侧消费契约一致（**不含真实用例**）。
//
// 【用法】
//   node cc_helper_app/tool/l1_golden/export_golden.mjs --selfcheck
//       自检：加载 L1 模块 + 校验 schema（批 0 骨架验收用）
//   node cc_helper_app/tool/l1_golden/export_golden.mjs --module core --out <file>
//       导出某模块的金样本（批 2 实现）
//   node cc_helper_app/tool/l1_golden/export_golden.mjs --list
//       列出可导出的模块与状态
//
// 退出码：0 = 成功；1 = 失败。
// ============================================================================

import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import fs from 'node:fs';

const require = createRequire(import.meta.url);

const __dirname = path.dirname(fileURLToPath(import.meta.url));
/** 仓库根（本脚本位于 <repo>/cc_helper_app/tool/l1_golden/）。 */
const REPO_ROOT = path.resolve(__dirname, '..', '..');
/** 历史 L1 纯逻辑源码快照目录。 */
const L1_DIR = path.join(__dirname, 'source', 'utils');
/** fixture 输出目录。 */
const FIXTURE_DIR = path.join(__dirname, 'fixtures');

/**
 * L1 模块清单（对应 development-plan.md §2.2 模块映射表）。
 *
 * `scope` 记录首期范围；`golden` 记录金样本导出状态（批 0 全部为 `pending`）。
 */
const MODULES = [
  { id: 'core', file: 'core.js', scope: '全量', golden: 'done' },
  { id: 'ledger', file: 'ledger.js', scope: '全量', golden: 'done' },
  { id: 'todo', file: 'todo.js', scope: '全量', golden: 'done' },
  {
    id: 'todo-store',
    file: 'todo-store.js',
    scope: '全量（独立键 + 四态读盘）',
    golden: 'done',
    // ⚠️ **模块 id 含 `-` → 不是合法 JS 标识符** → 用例导出函数名要单独指定。
    casesExport: 'todoStoreCases',
  },
  { id: 'weight', file: 'weight.js', scope: '全量', golden: 'done' },
  {
    id: 'kit',
    file: 'kit.js',
    scope: '纯计算八族子集（convert/datediff/bmi/random_pick/finance/kinship/lunar/text）；图像族不迁',
    golden: 'done',
  },
  { id: 'lunar', file: 'lunar.js', scope: '全量（农历引擎 + 数据）', golden: 'done' },
  {
    // ⚠️ **批 8 补齐**：亲戚关系族与 kit 同源（都在 `kit.js` 里）→ 单独一个
    //   模块 id，便于 Dart 侧单独消费与单独守。
    id: 'kinship',
    file: 'kit.js',
    scope: '亲戚关系族（KIN_ATOMS / KIN_ROLE_CHAINS / kinshipResolve / kinshipChainOfTerm）',
    golden: 'done',
  },
  {
    // ⚠️ **批 8 补齐（R3）**：亲戚关系的**中文词表** —— 权威源是**小程序 i18n
    //   的词表**（不在 `utils/` 下）→ 用相对路径 `../i18n/kinship-data.js`
    //   指向它（`loadL1Module` 走 `path.join`，可越出 `utils/`）。
    //   → 作用：把中文词表的**值**也钉死（原先只有键集合守卫 → 值漂移仍会绿）。
    id: 'kinship-terms',
    file: '../i18n/kinship-data.js',
    scope: '亲戚关系中文词表（75 条词条称谓 + 12 条原子名）',
    golden: 'done',
    // ⚠️ 模块 id 含 `-` → 不是合法 JS 标识符 → 用例导出函数名要单独指定。
    casesExport: 'kinshipTermsCases',
  },
  { id: 'rule', file: 'ledger-ai.js', scope: '全量（另含 todo-ai.js / weight-ai.js）', golden: 'done' },
  { id: 'alerts', file: 'alerts.js', scope: '全量（落盘改经 storage 层注入）', golden: 'done' },
  { id: 'storage', file: 'storage.js', scope: '语义对照重写（4 IO / 队列 / 迁移 / 信封）', golden: 'done' },
];

/**
 * 金样本生成用的**固定时钟**（两侧注入同一时刻）。
 *
 * ⚠️ **为什么必须固定**：`core.js` 内部直接 `new Date()` / `Date.now()`；
 *   若不固定，`today()` / `exportPayload().exportedAt` / `buildSeed()` 的
 *   输出每次都不同 → fixture 不可复现 → 金样本对照失去意义。
 *   → 本脚本在生成期间把全局 `Date` 换成「无参构造即固定时刻」的子类。
 */
export const FIXED_CLOCK_ISO = '2026-11-22T10:00:00.000Z';

/**
 * 在固定时钟下执行一段代码。
 *
 * @param {string} iso 固定时刻（ISO 串）。
 * @param {Function} fn 待执行函数。
 * @returns {any} fn 的返回值。
 */
export function withFixedClock(iso, fn) {
  const RealDate = globalThis.Date;
  const fixed = new RealDate(iso).getTime();
  class FixedDate extends RealDate {
    constructor(...args) {
      if (args.length === 0) super(fixed);
      else super(...args);
    }
    static now() { return fixed; }
  }
  globalThis.Date = FixedDate;
  let result;
  try {
    result = fn();
  } catch (error) {
    globalThis.Date = RealDate;
    throw error;
  }
  // ⚠️ **异步回调必须在 Promise 结束后才恢复时钟** ——
  //   否则 `await` 让出执行权时 `finally` 先跑 → 时钟提前复位 →
  //   用例生成期间 `new Date()` 拿到真实时刻 → fixture 不可复现。
  if (result && typeof result.then === 'function') {
    return result.finally(() => { globalThis.Date = RealDate; });
  }
  globalThis.Date = RealDate;
  return result;
}

/**
 * fixture schema —— Dart 侧 `test/l1_golden/` 的消费契约。
 *
 * ⚠️ 改 schema 必须**同步**改 Dart 侧消费者，并在契约变更记录里版本化。
 */
const FIXTURE_SCHEMA = {
  schemaVersion: 1,
  module: 'string',
  cases: [
    {
      id: 'string',
      input: 'object（该用例的入参，原样）',
      output: 'object（该用例的期望输出，原样）',
      kind: 'normal | boundary | failure',
    },
  ],
};

/**
 * 加载一个 L1 模块。
 *
 * @param {string} moduleId 模块 id（见 MODULES）。
 * @returns {object} 模块导出对象。
 */
export function loadL1Module(moduleId) {
  const meta = MODULES.find((m) => m.id === moduleId);
  if (!meta) {
    throw new Error(`未知模块：${moduleId}`);
  }
  const filePath = path.join(L1_DIR, meta.file);
  if (!fs.existsSync(filePath)) {
    throw new Error(`L1 源文件不存在：${filePath}`);
  }
  // L1 零宿主依赖（文件内 wx. 全为注释），可在 Node 内裸 require。
  return require(filePath);
}

/**
 * 校验某个模块的导出对象形状（自检用）。
 *
 * @param {string} moduleId 模块 id。
 * @returns {{module: string, exportCount: number, hasDb: boolean}} 自检结果。
 */
export function inspectL1Module(moduleId) {
  const exports = loadL1Module(moduleId);
  const exportCount = Object.keys(exports).length;
  return {
    module: moduleId,
    exportCount,
    hasDb: Object.prototype.hasOwnProperty.call(exports, 'DB'),
  };
}

/**
 * 生成 fixture（批 2 实现）。
 *
 * @param {string} moduleId 模块 id。
 * @param {Array<object>} cases 用例列表。
 * @returns {object} fixture 对象（符合 FIXTURE_SCHEMA）。
 */
export function buildFixture(moduleId, cases) {
  return {
    schemaVersion: FIXTURE_SCHEMA.schemaVersion,
    module: moduleId,
    cases,
  };
}

/**
 * 把内部用例列表规整成 **schema v1** 的 fixture 形态。
 *
 * ⚠️ **schema 保持 `schemaVersion: 1`**（批 0 契约未升版）：
 *   内部用例带 `fn`（函数路由键），**导出时剥掉** ——
 *   Dart 侧从 `id` 的 `<module>/<fn>[#序号]` 形态解析出函数名，
 *   故 fixture 的键集合仍是批 0 约定的 `{id, input, output, kind}`。
 *
 * @param {string} moduleId 模块 id。
 * @param {Array<object>} cases 内部用例列表。
 * @returns {object} fixture 对象。
 */
export function buildFixtureV1(moduleId, cases) {
  return {
    schemaVersion: FIXTURE_SCHEMA.schemaVersion,
    module: moduleId,
    cases: cases.map((c) => ({
      id: c.id,
      input: c.input === undefined ? null : c.input,
      output: c.output === undefined ? null : c.output,
      kind: c.kind,
    })),
  };
}

/**
 * 生成一个模块的金样本（**在固定时钟下**）。
 *
 * @param {string} moduleId 模块 id。
 * @returns {object} fixture 对象。
 */
export function generateFixture(moduleId) {
  const casesFile = path.join(__dirname, 'cases', `${moduleId}_cases.mjs`);
  if (!fs.existsSync(casesFile)) {
    throw new Error(`模块「${moduleId}」尚无用例生成器：${casesFile}`);
  }
  // ⚠️ **先加载用例生成器，再进固定时钟** ——
  //   `await import()` 会让出执行权；若在 await 之前就进时钟，
  //   时钟会在 await 处提前复位 → 用例生成拿到真实时刻。
  const meta = MODULES.find((m) => m.id === moduleId);
  const exportName = (meta && meta.casesExport) || `${moduleId}Cases`;
  return import(`file://${casesFile}`).then((mod) => {
    const l1 = loadL1Module(moduleId);
    if (typeof mod[exportName] !== 'function') {
      throw new Error(`用例生成器缺少导出函数：${exportName}（${casesFile}）`);
    }
    // ⚠️ 用例生成器**可以是异步的**（如 storage 的 Promise 编排）→ 必须等它兑现。
    return Promise.resolve(withFixedClock(FIXED_CLOCK_ISO, () => mod[exportName](l1)))
      .then((cases) => buildFixtureV1(moduleId, cases));
  });
}

/**
 * 写出 fixture 到 `fixtures/<module>.json`。
 *
 * @param {object} fixture fixture 对象。
 * @returns {string} 写入路径。
 */
export function writeFixture(fixture) {
  fs.mkdirSync(FIXTURE_DIR, { recursive: true });
  const outPath = path.join(FIXTURE_DIR, `${fixture.module}.json`);
  fs.writeFileSync(outPath, `${JSON.stringify(fixture, null, 2)}\n`, 'utf8');
  return outPath;
}

/**
 * 自检：加载全部 L1 模块 + 校验 fixture 目录与 schema 契约。
 *
 * @returns {object} 自检报告。
 */
export function selfCheck() {
  const report = { modules: [], fixtureDirExists: fs.existsSync(FIXTURE_DIR), schemaVersion: FIXTURE_SCHEMA.schemaVersion };
  for (const meta of MODULES) {
    try {
      const info = inspectL1Module(meta.id);
      report.modules.push({ ...meta, status: 'ok', ...info });
    } catch (error) {
      report.modules.push({ ...meta, status: 'failed', error: String(error && error.message) });
    }
  }
  report.ok = report.modules.every((m) => m.status === 'ok');
  return report;
}

function parseArgs(argv) {
  const args = { selfcheck: false, list: false, module: null, out: null, all: false };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--selfcheck') args.selfcheck = true;
    else if (arg === '--list') args.list = true;
    else if (arg === '--all') args.all = true;
    else if (arg === '--module') args.module = argv[i + 1] ?? null, (i += 1);
    else if (arg === '--out') args.out = argv[i + 1] ?? null, (i += 1);
  }
  return args;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));

  if (args.list) {
    console.log('可导出的 L1 模块（development-plan.md §2.2 映射表）：');
    for (const meta of MODULES) {
      console.log(`  ${meta.id.padEnd(8)} ${meta.file.padEnd(16)} 首期范围：${meta.scope}  金样本：${meta.golden}`);
    }
    return 0;
  }

  if (args.selfcheck) {
    const report = selfCheck();
    console.log('金样本导出工具 · 自检');
    console.log(`  fixture 目录：${FIXTURE_DIR}（存在：${report.fixtureDirExists ? '是' : '否'}）`);
    console.log(`  fixture schemaVersion：${report.schemaVersion}`);
    for (const m of report.modules) {
      console.log(
        `  ${m.status === 'ok' ? '✅' : '❌'} ${m.id.padEnd(8)} 导出 ${m.exportCount ?? 0} 项` +
          (m.status === 'ok' ? '' : ` —— ${m.error}`),
      );
    }
    console.log(report.ok ? '  结果：✅ 自检通过' : '  结果：❌ 自检失败');
    return report.ok ? 0 : 1;
  }

  if (args.module || args.all) {
    const targets = args.all ? MODULES.map((m) => m.id) : [args.module];
    let total = 0;
    const skipped = [];
    for (const id of targets) {
      const casesFile = path.join(__dirname, 'cases', `${id}_cases.mjs`);
      if (args.all && !fs.existsSync(casesFile)) {
        // ⚠️ **--all 跳过尚无用例生成器的模块**（如实登记，不静默略过）。
        skipped.push(id);
        console.log(`  ⏭  ${id.padEnd(8)} 尚无用例生成器（cases/${id}_cases.mjs 不存在）→ 跳过`);
        continue;
      }
      try {
        const fixture = await generateFixture(id);
        const outPath = writeFixture(fixture);
        total += fixture.cases.length;
        console.log(`  ✅ ${id.padEnd(8)} ${String(fixture.cases.length).padStart(4)} 条 → ${path.relative(REPO_ROOT, outPath)}`);
      } catch (error) {
        console.error(`  ❌ ${id.padEnd(8)} 生成失败 —— ${String(error && error.message)}`);
        return 1;
      }
    }
    console.log(`  合计 ${total} 条金样本。`);
    if (skipped.length) {
      console.log(`  ⚠️  未覆盖模块（${skipped.join(', ')}）—— 退出条件「A 类金样本 100% 一致」在这些模块落地前**不能宣称达成**。`);
    }
    return 0;
  }

  console.log('用法：');
  console.log('  node cc_helper_app/tool/l1_golden/export_golden.mjs --selfcheck');
  console.log('  node cc_helper_app/tool/l1_golden/export_golden.mjs --list');
  console.log('  node cc_helper_app/tool/l1_golden/export_golden.mjs --module <id>   # 导出单个模块');
  console.log('  node cc_helper_app/tool/l1_golden/export_golden.mjs --all          # 导出全部模块');
  return 0;
}

// 仅在直接执行时运行（便于被测试 import）。
if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) {
  main().then((code) => process.exit(code));
}
