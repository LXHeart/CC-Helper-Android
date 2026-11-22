// ============================================================================
// tools/node_golden/cases/rule_cases.mjs —— `ledger-ai.js` 规则层的金样本用例生成
// ----------------------------------------------------------------------------
// 【权威口径】输入与期望输出都来自原 JS 实现（miniprogram/utils/ledger-ai.js）。
// 【id 形态】`rule/<fn>[#<序号>]`。
// ============================================================================

import { createRequire } from 'node:module';
import Module from 'node:module';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const utilsDir = path.resolve(__dirname, '../../../miniprogram/utils');

/**
 * 加载 `ledger-ai.js` **并把内部函数也暴露出来**。
 *
 * ⚠️ **为什么需要**：L1 的导出集合与 PRD §14.5.1 成员清单**逐名互锁**（DoD 88③）→
 *   `toHalfWidth` / `cleanAmountText` / `matchCategory` 等**内部函数不在导出面**。
 *   → 本装载器**只读**源文件，在内存里追加一行「把内部函数挂到 `__internals`」，
 *   **不改仓库里的文件**（小程序 `miniprogram/` 在迁移期只读）。
 *   → 观察的是**同一份实现**，金样本仍然是权威。
 *
 * @param {string} filePath 源文件路径。
 * @returns {object} 模块导出（含 `__internals`）。
 */
function loadWithInternals(filePath) {
  const m = new Module(filePath);
  m.filename = filePath;
  m.paths = Module._nodeModulePaths(path.dirname(filePath));
  m.require = createRequire(filePath);
  const src = fs.readFileSync(filePath, 'utf8') +
    '\nmodule.exports.__internals = { toObject, toHalfWidth, cleanAmountText, matchCategory,' +
    ' matchRelativeWord, shiftDate, composeISO, normalizeISODate, findISODateInText, resolveDate,' +
    ' resolveCategory, normalizeNote, stripDateParts, withTrailingUnit, fallbackAmount, matchIncome,' +
    ' stripNotePunct, fallbackNote, CAT_WORDS };\n';
  m._compile(src, filePath);
  return m.exports;
}

const aiModule = loadWithInternals(path.join(utilsDir, 'ledger-ai.js'));
const ai = aiModule;
const internals = aiModule.__internals;

function c(fn, kind, input, output) {
  return { id: `rule/${fn}#${c._n = (c._n || 0) + 1}`, fn, kind, input, output };
}

function many(fn, kind, inputs, fn2) {
  return inputs.map((input) => c(fn, kind, input, fn2(input)));
}

export function ruleCases(ai) {
  const out = [];
  const push = (x) => { Array.isArray(x) ? out.push(...x) : out.push(x); };
  const today = '2026-11-22';

  // ── 清洗与匹配 ─────────────────────────────────────────────────────────
  push(many('toHalfWidth', 'normal',
    ['１２３．４５', 'abc', '　空格　', '', '￥100'],
    (s) => internals.toHalfWidth(s)));

  push(many('cleanAmountText', 'normal',
    ['¥1,288.00', '￥35', '35元', '三十五', '35 块', 'abc', null, ''],
    (v) => internals.cleanAmountText(v)));

  push(many('matchCategory', 'normal',
    ['记一笔午餐 35', '买花 20', '打车费 15', '工资 5000', '没有分类',
      '买衣服 100', '买菜 30', '超市 80'],
    (t) => internals.matchCategory(t)));

  push(many('matchRelativeWord', 'normal',
    ['今天花了 35', '昨天打车', '前天买花', '明天发工资', '没有日期'],
    (t) => {
      const r = internals.matchRelativeWord(t);
      return r ? { w: r.w, off: r.off } : null;
    }));

  push(many('shiftDate', 'normal',
    [[today, 0], [today, -1], [today, -2], [today, 1], ['2026-02-30', 1]],
    ([iso, off]) => internals.shiftDate(iso, off)));

  push(many('composeISO', 'normal',
    [['2026', '10', '24'], ['2026', '2', '30'], ['2026', '13', '1'], ['x', '1', '1']],
    ([y, mo, d]) => internals.composeISO(y, mo, d)));

  push(many('normalizeISODate', 'normal',
    [['2026-10-24', today], ['2026/10/24', today], ['2026年10月24日', today],
      ['10月24日', today], ['10月24日', ''], ['garbage', today]],
    ([s, t]) => internals.normalizeISODate(s, t)));

  push(many('findISODateInText', 'normal',
    ['10月24日买了50块', '2026-10-24 花了 50', '2026/10/24', '没有日期'],
    (t) => {
      const r = internals.findISODateInText(t, today);
      return { iso: r.iso, text: r.text };
    }));

  push(many('resolveDate', 'normal',
    [['2026-10-24', today, ''], ['今天', today, ''], ['明天', today, ''],
      ['', today, '昨天花了35'], ['', today, '2026-10-24花了35'], ['', today, ''],
      ['garbage', today, '']],
    ([raw, t, text]) => {
      const r = internals.resolveDate(raw, t, text);
      return { date: r.date, code: r.code };
    }));

  push(many('resolveCategory', 'normal',
    [['food', 'expense', ''], ['餐饮', 'expense', ''], ['不存在', 'expense', ''],
      ['', 'expense', '午餐35'], ['', 'expense', '没有分类'], ['salary', 'expense', '']],
    ([raw, type, text]) => {
      const r = internals.resolveCategory(raw, type, text);
      return { id: r.id, mapped: r.mapped };
    }));

  push(many('normalizeNote', 'normal',
    ['备注', '', 'x'.repeat(51), null],
    (n) => internals.normalizeNote(n)));

  push(many('stripDateParts', 'normal',
    ['2026-10-24花了50块', '10月25日的牛奶', '10月 20 块', '没有日期'],
    (t) => internals.stripDateParts(t)));

  push(many('fallbackAmount', 'normal',
    ['午餐 35', '23块5', '二十三块五', '花了50', '没有金额', '1.5元', '100'],
    (t) => {
      const r = internals.fallbackAmount(t);
      return { fen: r.fen, seen: r.seen, code: r.code, text: r.text };
    }));

  push(many('matchIncome', 'normal',
    ['工资到账', '买了牛奶', '收到报销', '没有'],
    (t) => internals.matchIncome(t)));

  push(many('stripNotePunct', 'normal',
    ['买花，挺好', 'a,b.c', '  空格  '],
    (s) => internals.stripNotePunct(s)));

  push(many('fallbackNote', 'normal',
    [['花了50买花', '50', ''], ['今天花了35块买牛奶', '35', '今天'],
      ['x'.repeat(60), '', '']],
    ([t, amt, dw]) => internals.fallbackNote(t, amt, dw)));

  // ── 归一与兜底 ─────────────────────────────────────────────────────────
  push(many('parseExtract', 'normal',
    [
      [{ type: 'expense', amount: '35.00', category: 'food', date: '2026-11-22' }, today, '记一笔午餐 35'],
      [{ type: 'income', amount: '5000', category: 'salary', date: '2026-11-22' }, today, '工资 5000'],
      [{ amount: 'abc', category: '不存在', date: 'garbage' }, today, '乱说'],
      [{}, today, '没有字段'],
      [null, today, ''],
      ['{"type":"expense","amount":"35","category":"food"}', today, '记一笔午餐 35'],
      [{ type: 'expense', amount: '35', category: 'food', date: '明天' }, today, '记一笔午餐 35'],
    ],
    ([raw, t, text]) => ai.parseExtract(raw, t, text)));

  push(many('parseImageExtract', 'normal',
    [
      [{ type: 'expense', amount: '35', category: 'food', kind: 'screenshot' }, today, ''],
      [{ type: 'expense', amount: '35', category: 'food', kind: 'receipt' }, today, ''],
      [{ type: 'expense', amount: '35', category: 'food', kind: 'x' }, today, ''],
      [{ type: 'expense', amount: '35', category: 'food', merchant: '便利店' }, today, ''],
    ],
    ([raw, t, text]) => ai.parseImageExtract(raw, t, text)));

  push(many('ruleFallback', 'normal',
    [
      ['记一笔午餐 35', today],
      ['午餐 35 块', today],
      ['23块5', today],
      ['花了50买花', today],
      ['今天花了35', today],
      ['昨天打车 15', today],
      ['明天发工资 5000', today],
      ['2026-10-24 花了 50', today],
      ['工资到账 5000', today],
      ['没有金额', today],
      ['', today],
      ['帮我把冰箱整理一下', today],
    ],
    ([t, todayIso]) => {
      const r = ai.ruleFallback(t, todayIso);
      return {
        type: r.type, amountFen: r.amountFen, categoryId: r.categoryId,
        categoryMapped: r.categoryMapped, date: r.date, note: r.note,
        reasons: r.reasons,
      };
    }));

  return out;
}
