// ============================================================================
// cc_helper_app/tool/l1_golden/cases/weight_cases.mjs —— `weight.js` 的金样本用例生成
// ----------------------------------------------------------------------------
// 【权威口径】输入与期望输出都来自原 JS 实现（miniprogram/utils/weight.js）。
// 【id 形态】`<module>/<fn>[#<序号>]`。
// ============================================================================

import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
/** `core.js`（中文数字 → 数字；与体重模块同款口径）。 */
const core = require(path.resolve(__dirname, '../source/utils/core.js'));

function c(fn, kind, input, output) {
  return { id: `weight/${fn}#${c._n = (c._n || 0) + 1}`, fn, kind, input, output };
}

function many(fn, kind, inputs, fn2) {
  return inputs.map((input) => c(fn, kind, input, fn2(input)));
}

/** 构造一条体重记录。 */
function rec(id, weightG, date, createdAt, unit, extra) {
  return Object.assign(
    { id, weightG, unit: unit || 'kg', date, note: '', source: 'manual', edited: false, rawText: '', createdAt },
    extra || {},
  );
}

export function weightCases(weight) {
  const out = [];
  const push = (x) => { Array.isArray(x) ? out.push(...x) : out.push(x); };

  // ── 数值 ───────────────────────────────────────────────────────────────
  push(many('parseNumber', 'normal',
    ['67.5', '67', '67.', '', '  67.5  ', 'abc', '1.2.3', '-1', '0', '1e3', null, undefined, 67.5],
    (t) => weight.parseNumber(t)));

  push(many('toGrams', 'normal',
    [[67.5, 'kg'], [67.5, 'jin'], [148, 'lb'], [0, 'kg'], [-1, 'kg'], [67.5, 'g'], ['67.5', 'kg'], [null, 'kg']],
    ([v, u]) => weight.toGrams(v, u)));

  push(many('fromGrams', 'normal',
    [[67500, 'kg'], [67500, 'jin'], [67500, 'lb'], [67500, 'kg', 2], [67500, 'lb', 1], [67500, 'x'], [null, 'kg']],
    ([g, u, d]) => weight.fromGrams(g, u, d)));

  push(many('normalizeWeightInput', 'normal',
    [
      ['67.5', 'kg'], ['67.55', 'kg'], ['148', 'lb'], ['67.555', 'kg'],
      ['9.9', 'kg'], ['500.1', 'kg'], ['abc', 'kg'], ['', 'kg'], ['67.5', 'g'],
      ['67.5', 'jin'],
    ],
    ([t, u]) => weight.normalizeWeightInput(t, u)));

  // ── 日期 ───────────────────────────────────────────────────────────────
  push(many('isRealDate', 'normal',
    [[2026, 2, 28], [2026, 2, 30], [2024, 2, 29], [2026, 4, 31], [2026, 13, 1], [2026, 0, 1], [2026, 1, 0]],
    ([y, mo, d]) => weight.isRealDate(y, mo, d)));

  push(many('validateDate', 'normal',
    [
      ['2026-11-22', '2026-11-22'], ['2026-11-23', '2026-11-22'], ['2026-02-30', '2026-11-22'],
      ['2026-11-21', '2026-11-22'], ['2026-1-1', '2026-11-22'], ['', '2026-11-22'],
      ['2026-11-22', ''], ['2026-11-22', null],
    ],
    ([d, t]) => weight.validateDate(d, t)));

  push(many('relativeDate', 'normal',
    [
      ['今天', '2026-11-22'], ['昨天', '2026-11-22'], ['前天', '2026-11-22'], ['明天', '2026-11-22'],
      ['大后天', '2026-11-22'], ['今天', ''], ['今天', null],
    ],
    ([t, today]) => weight.relativeDate(t, today)));

  push(many('validateNote', 'normal',
    ['', 'ok', 'x'.repeat(50), 'x'.repeat(51), null],
    (n) => weight.validateNote(n)));

  // ── 记录 ───────────────────────────────────────────────────────────────
  const records = [
    rec('r1', 70000, '2026-11-01', 100),
    rec('r2', 69500, '2026-11-02', 200),
    rec('r3', 69000, '2026-11-22', 300),
    rec('r4', 68500, '2026-11-22', 400),
    rec('r5', 68000, '2025-11-22', 500),
  ];

  push(many('isReadableRecord', 'normal',
    [records[0], { ...records[0], weightG: '70000' }, { ...records[0], weightG: 'abc' },
      { ...records[0], id: '' }, { ...records[0], date: '2026-02-30' },
      { ...records[0], createdAt: -1 }, { ...records[0], weightG: 999 },
      { ...records[0], unit: 'g' }, null, 'x'],
    (r) => weight.isReadableRecord(r)));

  push(many('isReadableRecords', 'normal',
    [records, [records[0], records[0]], [records[0], { ...records[1], id: 'r1' }], null, 'x'],
    (rs) => weight.isReadableRecords(rs)));

  push(many('isValidSummaryRecord', 'normal',
    [records[0], { ...records[0], weightG: '70000' }, { ...records[0], unit: 'x' }, null],
    (r) => weight.isValidSummaryRecord(r)));

  push(many('makeRecord', 'normal',
    [
      { text: '67.5', unit: 'kg', date: '2026-11-22', today: '2026-11-22' },
      { text: '67.55', unit: 'kg', date: '2026-11-22', today: '2026-11-22' },
      { text: '135', unit: 'jin', date: '2026-11-22', today: '2026-11-22', source: 'voice' },
      { text: '67.5', unit: 'kg', date: '2026-11-23', today: '2026-11-22' },
      { text: 'abc', unit: 'kg', date: '2026-11-22', today: '2026-11-22' },
      { text: '67.5', unit: 'kg', date: '2026-11-22', today: '2026-11-22', note: 'x'.repeat(51) },
      { text: '67.5', unit: 'kg', date: '2026-11-22', today: '2026-11-22', id: 'x1', createdAt: 99 },
    ],
    (p) => weight.makeRecord(p)));

  push(many('editRecord', 'normal',
    [
      { rec: records[0], changes: { text: '68', unit: 'kg' } },
      { rec: records[0], changes: { date: '2026-11-03' } },
      { rec: records[0], changes: { note: 'hi' } },
      { rec: records[0], changes: null },
      { rec: records[0], changes: { text: 'abc', unit: 'kg' } },
    ],
    ({ rec: r, changes }) => weight.editRecord(r, changes)));

  push(many('validateTarget', 'normal',
    [60000, 0, -1, 500001, 60000.5, null, '60000'],
    (g) => weight.validateTarget(g)));

  push(many('validateHeight', 'normal',
    [170, 50, 250, 49, 251, null, '', 'abc'],
    (cm) => weight.validateHeight(cm)));

  // ── 排序与分组 ─────────────────────────────────────────────────────────
  push(many('canonicalOrder', 'normal', [records], (rs) => weight.canonicalOrder(rs).map((r) => r.id)));
  push(many('listOrder', 'normal', [records], (rs) => weight.listOrder(rs).map((r) => r.id)));

  push(many('groupByDate', 'normal',
    [records, [], null].map((rs) => ({ records: rs })),
    ({ records: rs }) => weight.groupByDate(rs, '2026-11-22').map((g) => ({
      date: g.date, key: g.key, items: g.items.map((i) => i.id),
    }))));

  // ── 首页与统计 ─────────────────────────────────────────────────────────
  push(many('todayCard', 'normal',
    [records, [], null].map((rs) => ({ records: rs })),
    ({ records: rs }) => {
      const r = weight.todayCard(rs, '2026-11-22');
      return { latest: r.latest ? r.latest.id : null, countToday: r.countToday };
    }));

  push(many('delta', 'normal',
    [records, [records[0]], []].map((rs) => ({ records: rs })),
    ({ records: rs }) => {
      const r = weight.delta(rs);
      return r ? { grams: r.grams, from: r.from.id, to: r.to.id } : null;
    }));

  push(many('ma7', 'normal',
    [records, [records[0]], [records[0], records[1]]].map((rs) => ({ records: rs })),
    ({ records: rs }) => weight.ma7(rs)));

  push(many('inRange', 'normal',
    [[records, 30], [records, 1], [records, null], [records, 400]]
      .map(([rs, d]) => ({ records: rs, days: d })),
    ({ records: rs, days: d }) => weight.inRange(rs, d, '2026-11-22').map((r) => r.id)));

  push(many('rangeChange', 'normal',
    [[records, 30], [records, 1]].map(([rs, d]) => ({ records: rs, days: d })),
    ({ records: rs, days: d }) => {
      const r = weight.rangeChange(rs, d, '2026-11-22');
      return r ? { grams: r.grams, first: r.first.id, last: r.last.id, count: r.count } : null;
    }));

  push(many('trendPoints', 'normal',
    [[records, 30], [records, null]].map(([rs, d]) => ({ records: rs, days: d })),
    ({ records: rs, days: d }) => weight.trendPoints(rs, d, '2026-11-22')));

  push(many('bmi', 'normal',
    [[records, 175], [records, 170], [records, null], [records, 30], [records, 300]]
      .map(([rs, cm]) => ({ records: rs, heightCm: cm })),
    ({ records: rs, heightCm: cm }) => weight.bmi(rs, cm)));

  push(many('axisTicks', 'normal',
    [[60000, 70000, 4], [70000, 60000, 4], [68000, 68000, 4], [0, 100000, 5], [68000, 70000, 0]],
    ([lo, hi, n]) => weight.axisTicks(lo, hi, n)));

  push(many('goalProgress', 'normal',
    [[records, 65000], [records, 70000], [records, 60000], [records, null], [[], 65000]]
      .map(([rs, t]) => ({ records: rs, targetG: t })),
    ({ records: rs, targetG: t }) => weight.goalProgress(rs, t)));

  push(many('daysToTarget', 'normal',
    [['2026-12-22', '2026-11-22'], ['2026-11-22', '2026-11-22'], ['2026-11-01', '2026-11-22'],
      ['', '2026-11-22'], ['2026-12-22', '']],
    ([t, today]) => weight.daysToTarget(t, today)));

  push(many('formatPair', 'normal',
    [[67500, 'kg'], [67500, 'jin'], [67500, 'lb'], [67500, 'x']],
    ([g, u]) => weight.formatPair(g, u)));

  // ── 语音 ───────────────────────────────────────────────────────────────
  push(many('extractWeightFallback', 'normal',
    ['135 斤', '67.5 公斤', '148 磅', '70 克', '今天 135 斤，2 公斤', '六百克', '没有数字', ''],
    (t) => weight.extractWeightFallback(t, core.cnToNum)));

  push(many('normalizeVoiceUnit', 'normal',
    ['kg', 'KG', '  kg ', '公斤', '千克', '斤', '磅', 'lb', 'lbs', 'g', '克', '未知', '', null],
    (u) => weight.normalizeVoiceUnit(u)));

  push(many('extractWeightRelativeToken', 'normal',
    ['今天 135 斤', '昨天称的', '前天和今天', '明天', '没有相对日期', ''],
    (t) => weight.extractWeightRelativeToken(t)));

  push(many('extractWeightISODate', 'normal',
    ['2026-10-25称的', '2026/10/25', '10 月 25 日称的', '10月25号', '没有日期', ''],
    (t) => weight.extractWeightISODate(t, '2026-11-22')));

  push(many('normalizeVoiceISODate', 'normal',
    ['2026-10-25', '2026/10/25', '2026-02-30', '10 月 25 日', '10月25号', 'garbage', ''],
    (t) => weight.normalizeVoiceISODate(t, '2026-11-22')));

  push(many('extractWeightBareNumber', 'normal',
    ['135', '67.5', '10 月 25 日称的', '2026-10-25称的 67.5', '六百', '没有数字', ''],
    (t) => weight.extractWeightBareNumber(t, core.cnToNum)));

  push(many('voiceGrams', 'normal',
    [[135, '斤'], [67.5, 'kg'], [148, 'lb'], [70000, 'g'], [67.5, '未知'], [null, 'kg']],
    ([v, u]) => weight.voiceGrams(v, u)));

  push(many('settleWeightVoice', 'normal',
    [
      { text: '135 斤', o: { todayISO: '2026-11-22', defaultUnit: 'kg' } },
      { text: '67.5 公斤', o: { todayISO: '2026-11-22', defaultUnit: 'kg' } },
      { text: '今天称的 67.5 公斤', o: { todayISO: '2026-11-22', defaultUnit: 'kg' } },
      { text: '昨天称的 67.5 公斤', o: { todayISO: '2026-11-22', defaultUnit: 'kg' } },
      { text: '明天称的 67.5 公斤', o: { todayISO: '2026-11-22', defaultUnit: 'kg' } },
      { text: '67.5', o: { todayISO: '2026-11-22', defaultUnit: 'kg' } },
      { text: '1000 公斤', o: { todayISO: '2026-11-22', defaultUnit: 'kg' } },
      {
        text: '135 斤',
        o: { todayISO: '2026-11-22', defaultUnit: 'kg', model: { value: 135, unit: '斤' } },
      },
      {
        text: '135 斤',
        o: { todayISO: '2026-11-22', defaultUnit: 'kg', model: { value: 135 } },
      },
      {
        text: '135 斤',
        o: {
          todayISO: '2026-11-22', defaultUnit: 'kg',
          model: { value: 135, unit: '斤', relDate: '今天', note: '早上' },
        },
      },
      { text: '', o: { todayISO: '2026-11-22', defaultUnit: 'kg' } },
    ],
    ({ text, o }) => weight.settleWeightVoice(text, Object.assign({ cnToNum: core.cnToNum }, o))));

  // ── 设置归一 ───────────────────────────────────────────────────────────
  push(many('normSettings', 'normal',
    [
      null, {}, { unit: 'kg' }, { unit: 'jin' }, { unit: 'x' },
      { heightCm: 170 }, { heightCm: 30 }, { heightCm: 'abc' }, { heightCm: null },
      { targetWeightG: 65000 }, { targetWeightG: 0 }, { targetWeightG: 600000 },
      { targetDate: '2026-12-01' }, { targetDate: '2026-02-30' }, { targetDate: 'x' },
      { onboarded: true }, { onboarded: 'yes' },
    ],
    (raw) => weight.normSettings(raw)));

  return out;
}
