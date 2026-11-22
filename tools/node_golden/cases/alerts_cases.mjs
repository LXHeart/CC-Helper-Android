// ============================================================================
// tools/node_golden/cases/alerts_cases.mjs —— `alerts.js` 的金样本用例生成
// ----------------------------------------------------------------------------
// 【权威口径】输入与期望输出都来自原 JS 实现（miniprogram/utils/alerts.js）。
// 【id 形态】`alerts/<fn>[#<序号>]`。
//
// ⚠️ `passAlerts` / `passFinals` **不在 L1 导出面** → 用「只读装载器」把内部函数
//    暴露出来（不改仓库文件；见 rule_cases.mjs 的同款说明）。
// ⚠️ `core.decorate` 读的是 **core 的模块级 DB**（不是传入的 db）→ 用例先
//    `core.setDB(db)`，与小程序运行时口径一致。
// ============================================================================

import { createRequire } from 'node:module';
import Module from 'node:module';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const utilsDir = path.resolve(__dirname, '../../../miniprogram/utils');

/** 只读装载器：暴露内部函数（不改仓库文件）。 */
function loadWithInternals(filePath, internalsExpr) {
  const m = new Module(filePath);
  m.filename = filePath;
  m.paths = Module._nodeModulePaths(path.dirname(filePath));
  m.require = createRequire(filePath);
  const src = fs.readFileSync(filePath, 'utf8') +
    `\nmodule.exports.__internals = { ${internalsExpr} };\n`;
  m._compile(src, filePath);
  return m.exports;
}

const core = require(path.join(utilsDir, 'core.js'));
const alerts = loadWithInternals(
  path.join(utilsDir, 'alerts.js'),
  'passAlerts, passFinals',
);

function c(fn, kind, input, output) {
  return { id: `alerts/${fn}#${c._n = (c._n || 0) + 1}`, fn, kind, input, output };
}

/** 构造一条物品。 */
function item(id, prod, shelfVal, extra) {
  return Object.assign(
    {
      id, name: id, cat: 'c_food', prod, shelfVal, shelfUnit: 'd',
      openDate: '', openVal: '', openUnit: 'm', directExpiry: '', note: '',
      createdAt: 1, handledAt: '', ackAt: 0, alerted: '',
    },
    extra || {},
  );
}

/** 构造一个库对象。 */
function makeDb(items, over) {
  return Object.assign(
    {
      schemaVersion: 5, threshold: 7, notify: true, dnd: false, analytics: true,
      continuousMode: true,
      categories: [
        { id: 'c_food', name: '食品', def: true, order: 1 },
        { id: 'c_med', name: '药品', def: true, order: 2 },
      ],
      items, weights: [], ledgerEntries: [],
      weightSettings: { unit: 'kg', heightCm: null, targetWeightG: null, targetDate: '', onboarded: false },
      deviceId: 'd-test', lastCategory: null, lastShelfByCat: {},
    },
    over || {},
  );
}

export function alertsCases(ai) {
  const out = [];

  const db = makeDb([
    item('i1', '2026-11-20', 6),                       // 临期（2 天）
    item('i2', '2026-11-01', 30),                      // 已过期
    item('i3', '2026-11-22', 30),                      // 今天到期
    item('i4', '2026-11-20', 6, { ackAt: 1700000000000 }), // 静音件
    item('i5', '2026-11-20', 6, { handledAt: 1700000000000 }), // 已归档
    item('i6', '', ''),                                // 无效件
    item('i7', '2026-11-20', 6, { alerted: '3' }),     // 已置过 3 档
    item('i8', '2027-06-01', 30),                      // 正常件
  ]);

  // ⚠️ **输入必须是「扫描前」的库快照**：`passAlerts` 会**就地**改 `item.alerted`
  //   → 直接把 `db` 记进 fixture 会记成「扫描后」的状态 → Dart 侧再跑就全是「已置位」。
  const dbSnapshot = JSON.parse(JSON.stringify(db));
  out.push(c('passAlerts', 'normal', { db: dbSnapshot },
    (() => {
      core.setDB(db);
      const fresh = [];
      const changed = alerts.__internals.passAlerts(db, fresh);
      return {
        changed,
        ids: fresh.map((d) => d.id),
        alerted: db.items.map((it) => it.alerted),
      };
    })()));

  const dbSnapshot2 = JSON.parse(JSON.stringify(makeDb(db.items, { notify: false })));
  out.push(c('passAlerts', 'boundary', { db: dbSnapshot2 },
    (() => {
      const d2 = makeDb(db.items.map((it) => Object.assign({}, it)), { notify: false });
      core.setDB(d2);
      const fresh = [];
      const changed = alerts.__internals.passAlerts(d2, fresh);
      return {
        changed,
        ids: fresh.map((d) => d.id),
        alerted: d2.items.map((it) => it.alerted),
      };
    })()));

  const dbSnapshot3 = JSON.parse(JSON.stringify(db));
  out.push(c('passFinals', 'normal', { db: dbSnapshot3 },
    (() => {
      core.setDB(db);
      const finals = [];
      const changed = alerts.__internals.passFinals(db, finals);
      return {
        changed,
        ids: finals.map((d) => d.id),
        handled: db.items.map((it) => it.handledAt),
      };
    })()));

  const dbSnapshot4 = JSON.parse(JSON.stringify(makeDb(db.items, { notify: false })));
  out.push(c('passFinals', 'boundary', { db: dbSnapshot4 },
    (() => {
      const d2 = makeDb(db.items.map((it) => Object.assign({}, it)), { notify: false });
      core.setDB(d2);
      const finals = [];
      const changed = alerts.__internals.passFinals(d2, finals);
      return {
        changed,
        ids: finals.map((d) => d.id),
        handled: d2.items.map((it) => it.handledAt),
      };
    })()));

  return out;
}
