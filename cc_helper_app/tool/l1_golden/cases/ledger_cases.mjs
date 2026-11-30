// ============================================================================
// cc_helper_app/tool/l1_golden/cases/ledger_cases.mjs —— `ledger.js` 的金样本用例生成
// ----------------------------------------------------------------------------
// 【权威口径】输入与期望输出都来自原 JS 实现（miniprogram/utils/ledger.js）。
// 【id 形态】`<module>/<fn>[#<序号>]`。
// ============================================================================

function c(fn, kind, input, output) {
  return { id: `ledger/${fn}#${c._n = (c._n || 0) + 1}`, fn, kind, input, output };
}

function many(fn, kind, inputs, fn2) {
  return inputs.map((input) => c(fn, kind, input, fn2(input)));
}

/** 构造一条账目。 */
function ent(id, type, amountFen, categoryId, date, createdAt) {
  return {
    id, type, amountFen, categoryId, date, note: '',
    source: 'manual', edited: false, rawText: '', createdAt: createdAt || 0,
  };
}

export function ledgerCases(ledger) {
  const out = [];
  const push = (x) => { Array.isArray(x) ? out.push(...x) : out.push(x); };

  // ── 金额 ───────────────────────────────────────────────────────────────
  push(many('parseAmount', 'normal',
    ['38.5', '38', '0.07', '38.', '.5', '38.555', 'abc', '', null, '  38.5 ', '0',
      '10000000', '9999999.99', '99999999', '00000038.5', '-1', '1.2.3', '１２３'],
    (t) => ledger.parseAmount(t)));

  push(many('parseAmount', 'boundary',
    ['0.01', '0.009', '1', '10000000', '9999999.99', '99999999.99'],
    (t) => ledger.parseAmount(t)));

  push(many('fenToYuanString', 'normal',
    [3850, 0, -3850, 5, 50, 100, '3850', null, NaN],
    (f) => ledger.fenToYuanString(f)));

  push(many('formatFen', 'normal', [3850, 1234, -50], (f) => ledger.formatFen(f)));

  // ── 分类 ───────────────────────────────────────────────────────────────
  push(many('categoriesFor', 'normal', ['expense', 'income', 'unknown', null],
    (t) => ledger.categoriesFor(t)));

  push(many('isCategory', 'normal',
    [['food', 'expense'], ['food', 'income'], ['food', null], ['food', ''],
      ['salary', 'income'], ['nope', null], ['', 'expense'], [null, null]],
    ([id, t]) => ledger.isCategory(id, t)));

  push(many('defaultCategoryId', 'normal', ['expense', 'income', 'x'],
    (t) => ledger.defaultCategoryId(t)));

  push(many('normalizeCategory', 'normal',
    [['food', 'expense'], ['food', 'income'], ['nope', 'expense'], ['', 'expense'],
      [null, 'income'], ['salary', 'income']],
    ([id, t]) => ledger.normalizeCategory(id, t)));

  // ── 日期 ───────────────────────────────────────────────────────────────
  push(many('isRealDate', 'normal',
    ['2026-02-28', '2026-02-30', '2024-02-29', '2026-04-31', '2026-2-1',
      '2026-13-01', '0999-01-01', '2026-01-00', '', null],
    (s) => ledger.isRealDate(s)));

  push(many('validateDate', 'normal',
    [['2026-11-22', '2026-11-22'], ['2026-11-23', '2026-11-22'],
      ['2026-02-30', '2026-11-22'], ['2026-11-22', ''], ['', '2026-11-22']],
    ([s, t]) => ledger.validateDate(s, t)));

  push(many('todayISO', 'normal',
    [new Date(2026, 10, 22), new Date(2026, 0, 1), new Date(2024, 1, 29)],
    (d) => ledger.todayISO(d)));

  push(many('monthKey', 'normal',
    ['2026-11-22', '2026-02-30', '2026-1-1', '', null],
    (s) => ledger.monthKey(s)));

  push(many('addMonthsISO', 'normal',
    [['2026-01-31', 1], ['2026-01-31', 2], ['2024-02-29', 12], ['2026-12-31', 1],
      ['2026-06-15', -6], ['2026-06-15', 0], ['2026-02-30', 1], ['x', 1]],
    ([s, n]) => ledger.addMonthsISO(s, n)));

  // ── 账目 ───────────────────────────────────────────────────────────────
  push(many('validateEntry', 'normal',
    [
      [{ type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-11-22' }, '2026-11-22'],
      [{ type: 'income', amountFen: 100000, categoryId: 'salary', date: '2026-11-22' }, '2026-11-22'],
      [{ type: 'expense', amountFen: 0, categoryId: 'food', date: '2026-11-22' }, '2026-11-22'],
      [{ type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-11-23' }, '2026-11-22'],
      [{ type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-02-30' }, '2026-11-22'],
      [{ type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-11-22', note: 'x'.repeat(51) }, '2026-11-22'],
      [{ type: 'expense', amountFen: 3850, categoryId: 'nope', date: '2026-11-22' }, '2026-11-22'],
      [{ type: 'expense', amountFen: 3850, date: '2026-11-22' }, '2026-11-22'],
      [{ amountFen: 3850, date: '2026-11-22' }, '2026-11-22'],
    ],
    ([p, t]) => ledger.validateEntry(p, t)));

  push(many('isReadableEntry', 'normal',
    [ent('e1', 'expense', 3850, 'food', '2026-11-22', 100),
      { ...ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), amountFen: '3850' },
      { ...ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), id: '' },
      { ...ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), type: 'x' },
      { ...ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), createdAt: -1 },
      { ...ent('e1', 'expense', 0, 'food', '2026-11-22', 100) },
      null, 'x'],
    (e) => ledger.isReadableEntry(e)));

  push(many('isReadableEntries', 'normal',
    [[ent('e1', 'expense', 3850, 'food', '2026-11-22', 100)],
      [ent('e1', 'expense', 3850, 'food', '2026-11-22', 100),
        ent('e1', 'expense', 3850, 'food', '2026-11-22', 100)],
      null, 'x'],
    (es) => ledger.isReadableEntries(es)));

  push(many('isValidSummaryEntry', 'normal',
    [ent('e1', 'expense', 3850, 'food', '2026-11-22', 100),
      { ...ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), amountFen: '3850' },
      { ...ent('e1', 'expense', 3850, 'food', '2026-02-30', 100) },
      { ...ent('e1', 'expense', 0, 'food', '2026-11-22', 100) },
      null],
    (e) => ledger.isValidSummaryEntry(e)));

  push(many('makeEntry', 'normal',
    [
      { type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-11-22', now: 1000, id: 'e1' },
      { type: 'income', amountFen: 100000, categoryId: 'salary', date: '2026-11-22', now: 1000, id: 'e2' },
      { type: 'expense', amountFen: 3850, categoryId: 'nope', date: '2026-11-22', now: 1000, id: 'e3' },
      { type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-11-22', source: 'voice', now: 1000, id: 'e4' },
      { type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-11-22', source: 'image', now: 1000, id: 'e5' },
      { type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-11-22', source: 'x', now: 1000, id: 'e6' },
      { type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-11-22', note: '备注', now: 1000, id: 'e7' },
      { type: 'expense', amountFen: 0, categoryId: 'food', date: '2026-11-22', now: 1000, id: 'e8' },
      { type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-02-30', now: 1000, id: 'e9' },
      { type: 'expense', amountFen: 3850, categoryId: 'food', date: '2026-11-22', now: 1000, id: 'e10', rawText: '原文' },
    ],
    (p) => ledger.makeEntry(p)));

  push(many('editEntry', 'normal',
    [
      { entry: ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), patch: { amountFen: 4000 } },
      { entry: ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), patch: { amountFen: 0 } },
      { entry: ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), patch: { categoryId: 'nope' } },
      { entry: ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), patch: { date: '2026-02-30' } },
      { entry: ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), patch: { date: '2026-11-23' } },
      { entry: ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), patch: { note: 'x'.repeat(51) } },
      { entry: ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), patch: { type: 'income' } },
      { entry: ent('e1', 'expense', 3850, 'food', '2026-11-22', 100), patch: null },
    ],
    ({ entry, patch }) => ledger.editEntry(entry, patch)));

  // ── 列表与统计 ─────────────────────────────────────────────────────────
  const entries = [
    ent('e1', 'expense', 3850, 'food', '2026-11-22', 100),
    ent('e2', 'expense', 2000, 'transport', '2026-11-22', 200),
    ent('e3', 'expense', 1500, 'food', '2026-11-21', 300),
    ent('e4', 'income', 500000, 'salary', '2026-11-01', 400),
    ent('e5', 'expense', 1000, 'shopping', '2025-12-31', 500),
  ];

  push(many('entryListOrder', 'normal', [entries], (es) => ledger.entryListOrder(es).map((e) => e.id)));

  push(many('groupByDate', 'normal', [entries], (es) => ledger.groupByDate(es, '2026-11-22').map((g) => ({
    date: g.date, key: g.key, items: g.items.map((i) => i.id),
    expenseFen: g.expenseFen, count: g.count,
  }))));

  push(many('monthEntries', 'normal',
    [[entries, '2026-11'], [entries, '2026-12'], [entries, 'bad'], [entries, '']],
    ([es, k]) => ledger.monthEntries(es, k).map((e) => e.id)));

  push(many('monthSummary', 'normal',
    [[entries, '2026-11'], [entries, '2026-12'], [entries, 'bad']],
    ([es, k]) => ledger.monthSummary(es, k)));

  push(many('daySummary', 'normal',
    [[entries, '2026-11-22'], [entries, '2026-11-21'], [entries, 'bad'], [entries, '']],
    ([es, d]) => ledger.daySummary(es, d)));

  push(many('categoryShare', 'normal',
    [[entries, '2026-11'], [entries, '2026-11', 'income'], [entries, '2026-12']],
    ([es, k, t]) => ledger.categoryShare(es, k, t)));

  push(many('mergeCategoryShare', 'normal',
    [ledger.categoryShare(entries, '2026-11'), ledger.categoryShare(entries, '2025-12'), []],
    (shares) => ledger.mergeCategoryShare(shares)));

  push(many('trendMonths', 'normal',
    [entries, [], null],
    (es) => ledger.trendMonths(es, '2026-11-22')));

  // ── 选图失败 ───────────────────────────────────────────────────────────
  push(many('classifyPickFail', 'normal',
    [{ errMsg: 'chooseMedia:fail cancel' }, { errMsg: 'chooseMedia:fail auth deny' },
      { errMsg: 'chooseMedia:fail permission' }, { errMsg: 'chooseMedia:fail unknown' },
      {}, null, { errMsg: '' }],
    (e) => ledger.classifyPickFail(e)));

  return out;
}
