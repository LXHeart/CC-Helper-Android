// ============================================================================
// tools/node_golden/cases/core_cases.mjs —— `core.js` 的金样本用例生成
// ----------------------------------------------------------------------------
// 【权威口径】**输入与期望输出都来自原 JS 实现**（miniprogram/utils/core.js）。
//   本文件**只负责「造输入 + 调 JS + 记输出」**，不写任何期望值（期望值 = JS 的输出）。
//
// 【id 形态】`<module>/<fn>[#<序号>]` —— `#序号` 仅用于定位；
//   Dart 侧按 `<module>/<fn>` 路由到对应实现。
//
// 【时钟】全部用例在**固定时钟**下生成（见 export_golden.mjs 的 withFixedClock），
//   否则 `today()` / `new Date().toISOString()` 的输出不可复现。
// ============================================================================

/** 固定时钟（与 Dart 侧 `coreNow` 注入同一时刻）。 */
export const FIXED_CLOCK_ISO = '2026-11-22T10:00:00.000Z';

/** 把 `Date` 规整成 ISO 串（fixture 里不存 Date 对象）。 */
function iso(d) {
  if (d === null || d === undefined) return null;
  if (!(d instanceof Date)) return d;
  if (Number.isNaN(d.getTime())) return 'NaN-NaN-NaN';
  const p = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`;
}

/** 生成一条用例。 */
function c(fn, kind, input, output) {
  return { id: `core/${fn}#${c._n = (c._n || 0) + 1}`, fn, kind, input, output };
}

/** 批量生成同一函数的用例。 */
function many(fn, kind, inputs, fn2) {
  return inputs.map((input) => c(fn, kind, input, fn2(input)));
}

/**
 * 构造一个「空白但合法」的库对象（供 decorate / statCount / unreadAlerts 等用）。
 */
function makeDb(over) {
  return Object.assign(
    {
      schemaVersion: 5,
      threshold: 7,
      notify: true,
      dnd: false,
      analytics: true,
      continuousMode: true,
      categories: [
        { id: 'c_cos', name: '化妆品', def: true, order: 1 },
        { id: 'c_food', name: '食品', def: true, order: 2 },
        { id: 'c_med', name: '药品', def: true, order: 3 },
        { id: 'c_x', name: '自定义', def: false, order: 4 },
      ],
      items: [],
      weights: [],
      weightSettings: { unit: 'kg', heightCm: null, targetWeightG: null, targetDate: '', onboarded: false },
      ledgerEntries: [],
      deviceId: 'd-test',
      lastCategory: null,
      lastShelfByCat: {},
    },
    over || {},
  );
}

/**
 * 生成 `core` 模块的全部金样本用例。
 *
 * @param {object} core `require('miniprogram/utils/core.js')` 的导出对象。
 * @returns {Array<object>} 用例列表。
 */
export function coreCases(core) {
  const out = [];
  const push = (x) => { Array.isArray(x) ? out.push(...x) : out.push(x); };

  // ── 基础工具 ───────────────────────────────────────────────────────────
  push(many('pad', 'normal', [0, 5, 12, 2026, -3, 365], (n) => core.pad(n)));

  push(many('toISO', 'normal',
    ['2026-01-01', '2026-02-28', '2024-02-29', '2026-12-31'].map((s) => new Date(s + 'T00:00:00')),
    (d) => core.toISO(d)));

  push(many('fromISO', 'normal',
    ['2026-01-01', '2026-02-30', '2024-02-29', '1999-12-31', '2100-06-15'],
    (s) => iso(core.fromISO(s))));

  push(c('today', 'normal', {}, core.toISO(core.today())));

  push(many('addDays', 'normal',
    [[new Date(2026, 0, 31), 1], [new Date(2026, 0, 1), -1], [new Date(2024, 1, 28), 1],
      [new Date(2026, 11, 31), 30], [new Date(2026, 0, 15), 0]],
    ([d, n]) => core.toISO(core.addDays(d, n))));

  push(many('addMonths', 'boundary',
    [[new Date(2026, 0, 31), 1], [new Date(2026, 0, 31), 2], [new Date(2026, 0, 31), 12],
      [new Date(2024, 1, 29), 12], [new Date(2026, 0, 15), 3], [new Date(2026, 0, 31), -1]],
    ([d, m]) => core.toISO(core.addMonths(d, m))));

  push(many('addYears', 'boundary',
    [[new Date(2024, 1, 29), 1], [new Date(2026, 0, 31), 1], [new Date(2026, 0, 15), 3],
      [new Date(2026, 0, 31), -1]],
    ([d, y]) => core.toISO(core.addYears(d, y))));

  push(many('daysBetween', 'normal',
    [['2026-01-01', '2026-01-01'], ['2026-01-01', '2026-01-31'], ['2026-01-31', '2026-01-01'],
      ['2024-02-28', '2024-03-01'], ['2026-12-31', '2027-01-01']],
    ([a, b]) => core.daysBetween(core.fromISO(a), core.fromISO(b))));

  // ── 到期日计算 ─────────────────────────────────────────────────────────
  push(many('calcExpiry', 'normal',
    [['2026-01-01', 6, 'm'], ['2026-01-01', 2, 'y'], ['2026-01-01', 30, 'd'],
      ['2026-01-31', 1, 'm'], ['2024-02-29', 1, 'y'], ['2026-01-01', 0, 'm'],
      ['2026-01-01', -3, 'm'], ['2026-01-01', '6', 'm'], ['2026-01-01', '', 'm'],
      ['2026-01-01', 'abc', 'm'], ['2026-01-01', 9999, 'y'], ['2026-01-01', 6, 'x']],
    ([p, v, u]) => iso(core.calcExpiry(p, v, u))));

  push(many('calcExpiry', 'failure',
    [['2026-01-01', 0, 'm'], ['2026-01-01', null, 'm'], ['2026-01-01', undefined, 'm'],
      ['2026-01-01', NaN, 'm'], ['2026-01-01', Infinity, 'm']],
    ([p, v, u]) => iso(core.calcExpiry(p, v, u))));

  push(many('calcOpenExpiry', 'normal',
    [['2026-01-01', 6], ['2026-01-31', 1], ['2026-01-01', '12'], ['2026-01-01', 0],
      ['2026-01-01', null], ['', 6]],
    ([o, m]) => iso(core.calcOpenExpiry(o, m))));

  push(many('openExpiryOf', 'normal',
    [
      { openDate: '2026-01-01', openVal: 6, openUnit: 'm' },
      { openDate: '2026-01-01', openVal: 10, openUnit: 'd' },
      { openDate: '2026-01-01', openVal: 1, openUnit: 'y' },
      { openDate: '', openVal: 6, openUnit: 'm' },
      { openDate: '2026-01-01', openVal: 0, openUnit: 'm' },
      { openDate: '2026-01-01', openVal: '', openUnit: 'm' },
      { openDate: '2026-01-01', openVal: '5', openUnit: 'm' },
    ],
    (it) => iso(core.openExpiryOf(it))));

  push(many('validDirectExpiry', 'normal',
    ['2026-01-01', '1900-01-01', '9999-12-31', '2026-02-30', '2024-02-29', '2026-1-1',
      '2026-01-01T00:00:00', '', null, 123, '1899-12-31'],
    (s) => iso(core.validDirectExpiry(s))));

  push(many('effectiveExpiry', 'normal',
    [
      { prod: '2026-01-01', shelfVal: 6, shelfUnit: 'm' },
      { prod: '2026-01-01', shelfVal: 6, shelfUnit: 'm', directExpiry: '2026-06-01' },
      { prod: '2026-01-01', shelfVal: 6, shelfUnit: 'm', directExpiry: '2026-12-01' },
      { prod: '2026-01-01', shelfVal: 6, shelfUnit: 'm', openDate: '2026-03-01', openVal: 1, openUnit: 'm' },
      { prod: '2026-01-01', shelfVal: 6, shelfUnit: 'm', openDate: '2026-09-01', openVal: 1, openUnit: 'm' },
      { directExpiry: '2026-06-01' },
      { prod: '', shelfVal: '', shelfUnit: 'm' },
      { prod: '2026-01-01', shelfVal: 6, shelfUnit: 'm', directExpiry: '2026-06-01',
        openDate: '2026-03-01', openVal: 1, openUnit: 'm' },
      { prod: '2026-01-01', shelfVal: 6, shelfUnit: 'm', directExpiry: '2026-03-01',
        openDate: '2026-03-01', openVal: 1, openUnit: 'm' },
    ],
    (it) => {
      const r = core.effectiveExpiry(it);
      return r ? { date: iso(r.date), source: r.source } : null;
    }));

  // ── 状态与档位 ─────────────────────────────────────────────────────────
  push(many('statusOf', 'normal',
    [[-1, 7], [0, 7], [7, 7], [8, 7], [15, 7], [30, 30], [31, 30]],
    ([d, t]) => core.statusOf(d, t)));

  const bucketDays = [-400, -30, -1, 0, 1, 2, 3, 4, 7, 8, 15, 30, 31, 365];
  push(many('reachedBuckets', 'normal',
    bucketDays.flatMap((d) => [3, 7, 15, 30].map((t) => [d, t])),
    ([d, t]) => core.reachedBuckets(d, t)));

  push(many('alertBucket', 'normal',
    bucketDays.flatMap((d) => [3, 7, 15, 30].map((t) => [d, t])),
    ([d, t]) => core.alertBucket(d, t)));

  push(many('hasBit', 'normal',
    [['T7', 'T7'], ['T7|3', '3'], ['T15', '1'], ['T15', '5'], ['', '1'], [null, '1'],
      ['T30', '3'], ['T30', '0'], [undefined, 'E']],
    ([b, ch]) => core.hasBit(b, ch)));

  push(many('addBit', 'normal',
    [['T7', '3'], ['T7', 'T7'], ['', 'E'], [null, '0'], ['T7|3', '1']],
    ([b, ch]) => core.addBit(b, ch)));

  push(many('fmtRemain', 'normal',
    [null, -12, -1, 0, 1, 30, 364, 365, 366, 730, 1095],
    (d) => core.fmtRemain(d)));

  push(many('fmtShelf', 'normal',
    [[6, 'y'], [6, 'm'], [6, 'd'], [6, 'x'], ['6', 'm']],
    ([v, u]) => core.fmtShelf(v, u)));

  // ── 组判据 ─────────────────────────────────────────────────────────────
  push(many('groupComplete', 'normal',
    [['2026-01-01', 6], ['2026-01-01', 1.5], ['2026-01-01', 0], ['', 6], [null, 6],
      ['2026-01-01', '6'], ['2026-01-01', ''], ['2026-01-01', -1], ['2026-01-01', 'abc']],
    ([d, v]) => core.groupComplete(d, v)));

  push(many('groupHasValue', 'normal',
    ['', null, undefined, 0, 1, 1.5, '0', '6', 'abc', -2],
    (v) => core.groupHasValue(v)));

  push(many('isHalfGroup', 'normal',
    [
      { prod: '2026-01-01', shelfVal: 1.5 },
      { prod: '', shelfVal: 10 },
      { prod: '', shelfVal: '' },
      { prod: '2026-01-01', shelfVal: 6 },
      { openDate: '2026-01-01', openVal: 1.5 },
      { openDate: '', openVal: 10 },
      { prod: '2026-01-01', shelfVal: 6, openDate: '', openVal: '' },
      { prod: '', shelfVal: '', openDate: '2026-01-01', openVal: '' },
    ],
    (it) => core.isHalfGroup(it)));

  // ── 中文数字与日期 ─────────────────────────────────────────────────────
  push(many('cnToNum', 'normal',
    ['零', '〇', '一', '二', '两', '三', '十', '十一', '十二', '二十六', '二零二六', '二六',
      '二千零二十六', '三千零二十六', '三百五十', '2026', '0', '', 'abc', '一零', '百'],
    (s) => core.cnToNum(s)));

  push(many('isoFromCn', 'normal',
    [['二零二六', '十', '一'], ['2026', '10', '1'], ['二六', '十', '一'], ['二零二六', '二', '三十'],
      ['二零二六', '十三', '一'], ['三千零二十六', '一', '一'], ['二零二六', '十', '三二'],
      ['二零二六', '零', '一'], ['abc', '十', '一']],
    ([y, m, d]) => core.isoFromCn(y, m, d)));

  // compoundTail：输入 = {text, which}；两侧用同一份正则取匹配后调用。
  const shelfRegex = /(保质期|保质|有效期)\s*(是|为|有)?\s*([零〇一二三四五六七八九十两0-9]{1,4})\s*个?\s*(年|月|天|日)/;
  const openRegex = /(开封后|开封以后|开封之后|开封)\s*(期限)?\s*(能放|可放|可以放|还能用|能使用)?\s*(是|为|有)?\s*([零〇一二三四五六七八九十两0-9]{1,4})\s*个?\s*(年|月|天|日)/;
  push(many('compoundTail', 'normal',
    [
      { text: '保质期两年三个月', which: 'shelf' },
      { text: '保质期两年', which: 'shelf' },
      { text: '保质期两年，生产日期 2026 年 10 月 1 日', which: 'shelf' },
      { text: '保质期 6 个月', which: 'shelf' },
      { text: '开封后能放六个月三天', which: 'open' },
      { text: '开封后能放六个月', which: 'open' },
      { text: '开封后三个月', which: 'open' },
      { text: '保质期两年三个月', which: 'open' },
    ],
    (inp) => {
      const re = inp.which === 'open' ? openRegex : shelfRegex;
      const m = re.exec(inp.text);
      return core.compoundTail(inp.text, m);
    }));

  // ── 抽取与归一 ─────────────────────────────────────────────────────────
  // ⚠️ `countExtracted` **未导出**（L1 导出集合与 PRD §14.5.1 成员清单逐名互锁）→
  //   它的行为由 `parseVoiceText` / `normalizeExtracted` / `mergeExtracted`
  //   三个产出者的 `extracted` 字段**间接覆盖**（见下）。

  push(many('parseVoiceText', 'normal',
    [
      '纯牛奶生产日期是二千零二十六年十月一日，保质期六个月。',
      '牛奶 保质期 6 个月',
      '牛奶 保质期两年三个月',
      '牛奶 开封后能放三个月',
      '牛奶 开封后能放一年',
      '牛奶 有效期至 2027 年 3 月 31 号',
      '纯牛奶',
      '',
      null,
      '净含量：250mL 的酸奶',
      '2026年10月1日',
      '开封日期 2026 年 3 月 1 日',
      '生产日期 2026 年 13 月 1 日',
      '这是有牛奶',
      '一盒纯牛奶',
    ],
    (s) => core.parseVoiceText(s)));

  push(many('applyVoiceToForm', 'normal',
    [
      {
        form: { name: '', prod: '', shelfVal: '', shelfUnit: 'm', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', fromVoice: {} },
        parsed: core.parseVoiceText('纯牛奶 保质期 6 个月'),
      },
      {
        form: { name: '已有', prod: '2026-01-01', shelfVal: '3', shelfUnit: 'm', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', fromVoice: {} },
        parsed: core.parseVoiceText('纯牛奶 保质期 6 个月'),
      },
      {
        form: { name: '', prod: '', shelfVal: '', shelfUnit: 'm', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', fromVoice: {} },
        parsed: { name: 'x', prod: '', shelfVal: '', shelfUnit: 'm', openDate: '', openVal: '', openUnit: 'm', direct: '', compoundShelf: false, compoundOpen: false, extracted: 1 },
      },
    ],
    ({ form, parsed }) => {
      // ⚠️ **深拷贝**：原实现的 `applyVoiceToForm` 会**就地改**传入对象
      //   （含 `fromVoice` 子对象）→ 浅拷贝会污染 fixture 里记录的输入。
      const f = JSON.parse(JSON.stringify(form));
      const filled = core.applyVoiceToForm(f, parsed);
      return { filled, form: f };
    }));

  push(many('normalizeExtracted', 'normal',
    [
      null,
      {},
      { name: '纯牛奶' },
      { name: '  纯牛奶  ' },
      { name: '250mL' },
      { name: '纯牛奶', prodDate: '2026-01-01' },
      { name: '纯牛奶', prodDate: '3026-10-24' },
      { name: '纯牛奶', prodDate: '2026-02-30' },
      { name: '纯牛奶', prodDate: '2026年10月24日' },
      { name: '纯牛奶', openDate: '2026-03-01', openVal: 3, openUnit: 'm' },
      { name: '纯牛奶', openDate: '2026-03-01', openVal: 3, openUnit: 'y' },
      { name: '纯牛奶', shelfVal: 6, shelfUnit: 'm' },
      { name: '纯牛奶', shelfVal: 6, shelfUnit: 'm', compoundShelf: true },
      { name: '纯牛奶', shelfVal: 6, shelfUnit: 'm', shelfCompound: true },
      { name: '纯牛奶', prodDate: '2026-01-01', relative: '还有 3 天' },
      { name: '纯牛奶', directDate: '2027-03-31' },
    ],
    (raw) => core.normalizeExtracted(raw)));

  push(many('mergeExtracted', 'normal',
    [
      [null, null],
      [core.normalizeExtracted({ name: '牛奶', shelfVal: 6, shelfUnit: 'm' }), core.parseVoiceText('纯牛奶 保质期 3 个月')],
      [core.normalizeExtracted({ name: '牛奶' }), core.parseVoiceText('纯牛奶 保质期 3 个月')],
      [core.normalizeExtracted({ shelfVal: 6, shelfUnit: 'm', compoundShelf: true }), core.parseVoiceText('纯牛奶 保质期 3 个月')],
      [core.normalizeExtracted({ directDate: '2027-03-31' }), core.parseVoiceText('纯牛奶')],
    ],
    ([a, b]) => core.mergeExtracted(a, b)));

  push(many('classifyVoiceResult', 'normal',
    [
      [{ extracted: 0 }, [], true],
      [{ extracted: 2 }, [], true],
      [{ extracted: 2 }, ['name'], true],
      [{ extracted: 0 }, [], false],
      [null, [], true],
      [{ extracted: 0 }, null, true],
    ],
    ([parsed, filled, hasText]) => core.classifyVoiceResult(parsed, filled, hasText)));

  push(many('escapeHTML', 'normal',
    ['<a href="x">&\'</a>', null, '普通文本', ''],
    (s) => core.escapeHTML(s)));

  push(many('classifyAiError', 'normal',
    ['no_key', 'domain_blocked', 'network', 'no_image', 'bad_json', 'bad_shape',
      'upstream_2013', 'http_401', 'http_403', 'http_429', 'http_500', 'http_503',
      'http_400', 'http_404', 'http_302', '', '???', 'http_', 'http_abc', 'HTTP_401',
      null, undefined, 123],
    (code) => core.classifyAiError(code)));

  // ── 库内派生视图（依赖 DB） ────────────────────────────────────────────
  const itemDb = makeDb({
    items: [
      { id: 'i1', name: '牛奶', cat: 'c_food', prod: '2026-11-01', shelfVal: 30, shelfUnit: 'd', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', note: '', createdAt: 1, handledAt: '', ackAt: 0, alerted: '' },
      { id: 'i2', name: '过期药', cat: 'c_med', prod: '2026-01-01', shelfVal: 6, shelfUnit: 'm', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', note: '', createdAt: 2, handledAt: '', ackAt: 0, alerted: '' },
      { id: 'i3', name: '临期药', cat: 'c_med', prod: '2026-11-20', shelfVal: 6, shelfUnit: 'm', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', note: '', createdAt: 3, handledAt: '', ackAt: 0, alerted: '' },
      { id: 'i4', name: '静音件', cat: 'c_food', prod: '2026-11-20', shelfVal: 6, shelfUnit: 'm', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', note: '', createdAt: 4, handledAt: '', ackAt: 1700000000000, alerted: '' },
      { id: 'i5', name: '已归档件', cat: 'c_food', prod: '2026-11-20', shelfVal: 6, shelfUnit: 'm', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', note: '', createdAt: 5, handledAt: 1700000000000, ackAt: 0, alerted: '' },
      { id: 'i6', name: '无效件', cat: 'c_x', prod: '', shelfVal: '', shelfUnit: 'm', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', note: '', createdAt: 6, handledAt: '', ackAt: 0, alerted: '' },
      { id: 'i7', name: '正常件', cat: 'c_cos', prod: '2026-09-01', shelfVal: 1, shelfUnit: 'y', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', note: '', createdAt: 7, handledAt: '', ackAt: 0, alerted: '' },
      { id: 'i8', name: '示例件', cat: 'c_cos', prod: '2026-11-20', shelfVal: 6, shelfUnit: 'm', openDate: '', openVal: '', openUnit: 'm', directExpiry: '', note: '', createdAt: 8, handledAt: '', ackAt: 0, alerted: '', demo: true },
    ],
  });

  push(many('decorate', 'normal',
    itemDb.items.map((it) => ({ db: itemDb, item: it })),
    ({ db, item }) => {
      core.setDB(db);
      const d = core.decorate(item);
      return {
        id: d.id, expiryISO: d.expiryISO, days: d.days, status: d.status,
        catName: d.catName, openBased: d.openBased, directBased: d.directBased,
      };
    }));

  push(many('statCount', 'normal',
    [['all', 'expiring', false], ['all', 'expiring', true], ['c_med', 'expiring', false],
      ['c_food', 'expired', false], ['all', 'normal', false], ['all', 'invalid', false]]
      .map(([cat, status, noDemo]) => ({ db: itemDb, cat, status, noDemo })),
    ({ db, cat, status, noDemo }) => {
      core.setDB(db);
      return core.statCount(cat, status, noDemo);
    }));

  push(many('unreadAlerts', 'normal', [{ db: itemDb }], ({ db }) => {
    core.setDB(db);
    return core.unreadAlerts().map((d) => d.id);
  }));

  push(many('inDND', 'normal',
    [{ db: makeDb({ dnd: true }) }, { db: makeDb({ dnd: false }) }],
    ({ db }) => {
      core.setDB(db);
      return core.inDND();
    }));

  push(many('canDeleteCategory', 'normal',
    ['c_cos', 'c_x', 'nope'].map((id) => ({ db: itemDb, id })),
    ({ db, id }) => {
      core.setDB(db);
      return core.canDeleteCategory(id);
    }));

  push(many('cdClass', 'normal', ['expired', 'expiring', 'normal', 'invalid'],
    (st) => core.cdClass(st)));

  push(many('daysParts', 'normal',
    [null, -12, -1, 0, 1, 364, 365, 366, 730],
    (d) => core.daysParts(d)));

  push(many('blankForm', 'normal', [{}], () => core.blankForm()));

  push(many('relDays', 'normal',
    [0, 86400000, 86400000 * 3, -86400000],
    (ts) => core.relDays(Date.now() - ts)));

  push(many('lastShelfOf', 'normal',
    ['c_food', 'c_med', 'nope'].map((catId) => ({
      db: makeDb({
        lastShelfByCat: {
          c_food: { v: 6, u: 'm', name: '纯牛奶', at: Date.now() - 3 * 86400000 },
          c_med: { v: 2, u: 'y', name: '维生素C片', at: Date.now() - 90 * 86400000 },
        },
      }),
      catId,
    })),
    ({ db, catId }) => {
      core.setDB(db);
      return core.lastShelfOf(catId);
    }));

  push(many('applyBatchDefaults', 'normal',
    [
      { form: { cat: '', name: 'x' }, db: { lastCategory: 'c_food' } },
      { form: { cat: '', name: 'x' }, db: { lastCategory: 'nope' } },
      { form: { cat: 'c_food', name: 'x' }, db: { lastCategory: 'c_food' } },
    ].map(({ form, db }) => ({
      form,
      db: makeDb(Object.assign(db, {
        lastShelfByCat: { c_food: { v: 6, u: 'm', name: '纯牛奶', at: Date.now() - 3 * 86400000 } },
      })),
    })),
    ({ form, db }) => {
      core.setDB(db);
      const f = JSON.parse(JSON.stringify(form));
      core.applyBatchDefaults(f);
      return f;
    }));

  push(many('exportPayload', 'normal',
    [{ db: makeDb({ items: [{ id: 'i1', name: '牛奶' }] }) }],
    ({ db }) => {
      core.setDB(db);
      const s = core.exportPayload();
      return JSON.parse(s);
    }));

  push(many('findTool', 'normal', ['expiry', 'ledger', 'todo', 'nope'],
    (id) => core.findTool(id)));

  push(many('solveBack', 'normal',
    [
      [new Date(2026, 5, 15), 2, 'y'],
      [new Date(2026, 5, 15), 6, 'm'],
      [new Date(2026, 5, 15), 30, 'd'],
      [new Date(2026, 1, 28), 1, 'y'],
    ],
    ([t, v, u]) => core.solveBack(t, v, u)));

  push(many('solveProd', 'normal',
    [[60, 6, 'm'], [5, 30, 'd'], [-3, 6, 'm']],
    ([d, v, u]) => core.solveProd(d, v, u)));

  // 埋点白名单（§12 · r30）：**两份都是纯数据** → 整表对照。
  push(c('TRACK_ALLOWED', 'normal', {}, core.TRACK_ALLOWED));
  push(c('TRACK_ENUMS', 'normal', {}, core.TRACK_ENUMS));

  // buildSeed：id 含随机后缀 → 两侧统一规整为 `seed_<序号>`。
  push(c('buildSeed', 'normal', {}, core.buildSeed().map((it, i) =>
    Object.assign({}, it, { id: `seed_${i}` }))));

  return out;
}
