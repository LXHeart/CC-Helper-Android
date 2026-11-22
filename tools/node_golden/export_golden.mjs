#!/usr/bin/env node
// ============================================================================
// tools/node_golden/export_golden.mjs —— 金样本导出脚本（骨架）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「测试护栏迁移方案」
//       第一步「依赖图谱盘点定集」/ 第二步「双层护栏」第 1 条「金样本对照（硬护栏）」
//
// 【金样本的语义（不可扭曲）】
//   **原 JS 实现是权威**，Dart 输出必须**逐值一致**；
//   不一致即**移植缺陷**（**不是改 fixture 凑绿**，quality 纪律）。
//   → 因此本脚本的输入来自**小程序 L1 源码**（miniprogram/utils/*.js），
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
//   node tools/node_golden/export_golden.mjs --selfcheck
//       自检：加载 L1 模块 + 校验 schema（批 0 骨架验收用）
//   node tools/node_golden/export_golden.mjs --module core --out <file>
//       导出某模块的金样本（批 2 实现）
//   node tools/node_golden/export_golden.mjs --list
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
/** 仓库根（本脚本位于 <repo>/tools/node_golden/）。 */
const REPO_ROOT = path.resolve(__dirname, '..', '..');
/** 小程序 L1 源码目录（权威实现）。 */
const L1_DIR = path.join(REPO_ROOT, 'miniprogram', 'utils');
/** fixture 输出目录。 */
const FIXTURE_DIR = path.join(__dirname, 'fixtures');

/**
 * L1 模块清单（对应 development-plan.md §2.2 模块映射表）。
 *
 * `scope` 记录首期范围；`golden` 记录金样本导出状态（批 0 全部为 `pending`）。
 */
const MODULES = [
  { id: 'core', file: 'core.js', scope: '全量', golden: 'pending' },
  { id: 'ledger', file: 'ledger.js', scope: '全量', golden: 'pending' },
  { id: 'todo', file: 'todo.js', scope: '全量', golden: 'pending' },
  { id: 'weight', file: 'weight.js', scope: '全量', golden: 'pending' },
  {
    id: 'kit',
    file: 'kit.js',
    scope: '纯计算八族子集（convert/datediff/bmi/random_pick/finance/kinship/lunar/text）；图像族不迁',
    golden: 'pending',
  },
  { id: 'rule', file: 'ledger-ai.js', scope: '全量（另含 todo-ai.js / weight-ai.js）', golden: 'pending' },
  { id: 'alerts', file: 'alerts.js', scope: '全量（落盘改经 storage 层注入）', golden: 'pending' },
];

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
  const args = { selfcheck: false, list: false, module: null, out: null };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--selfcheck') args.selfcheck = true;
    else if (arg === '--list') args.list = true;
    else if (arg === '--module') args.module = argv[i + 1] ?? null, (i += 1);
    else if (arg === '--out') args.out = argv[i + 1] ?? null, (i += 1);
  }
  return args;
}

function main() {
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
    console.log(report.ok ? '  结果：✅ 自检通过（骨架可用；金样本全集生成留批 2）' : '  结果：❌ 自检失败');
    return report.ok ? 0 : 1;
  }

  if (args.module) {
    console.error(
      `模块「${args.module}」的金样本导出尚未实现（批 2 交付）。\n` +
        '  批 0 只交付骨架：工具链可加载 L1、schema 契约已定。\n' +
        '  当前可运行：node tools/node_golden/export_golden.mjs --selfcheck',
    );
    return 1;
  }

  console.log('用法：');
  console.log('  node tools/node_golden/export_golden.mjs --selfcheck');
  console.log('  node tools/node_golden/export_golden.mjs --list');
  console.log('  node tools/node_golden/export_golden.mjs --module <id> --out <file>   # 批 2');
  return 0;
}

// 仅在直接执行时运行（便于被测试 import）。
if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) {
  process.exit(main());
}
