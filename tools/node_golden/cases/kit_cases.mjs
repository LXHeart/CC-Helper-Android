// ============================================================================
// tools/node_golden/cases/kit_cases.mjs —— `kit.js` 纯计算八族子集的金样本用例
// ----------------------------------------------------------------------------
// 【权威口径】输入与期望输出都来自原 JS 实现（miniprogram/utils/kit.js）。
// 【id 形态】`kit/<fn>[#<序号>]`。
//
// 【范围】§2.2 的纯计算八族（convert / datediff / bmi / random_pick / finance /
//   text）+ 哈希 / UUID / 进制 + 农历（lunar.js）。
//   **图像族（压缩 / 拼图 / 证件照 / 拼豆 / 二维码）按 §2.2 本批不迁** → 不在本文件内。
// ============================================================================

import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const utilsDir = path.resolve(__dirname, '../../../miniprogram/utils');

let counter = 0;
function c(fn, kind, input, output) {
  return { id: `kit/${fn}#${counter += 1}`, fn, kind, input, output };
}

export async function kitCases(kit) {
  const out = [];

  // ── 目录（catalog） ───────────────────────────────────────────────────────
  out.push(c('catalog', 'normal', {}, {
    tool: kit.TOOL,
    cats: kit.CATS,
    itemCount: kit.KIT_ITEMS.length,
    itemIds: kit.KIT_ITEMS.map((i) => i.id),
    catCounts: kit.CATS.map((cat) => ({
      cat,
      count: kit.itemsOfCat(cat).length,
    })),
  }));
  for (const id of ['compress', 'unit', 'kinship', 'lunar', 'charcount', 'nope']) {
    const it = kit.findItem(id);
    out.push(c('findItem', 'normal', { id }, {
      found: it !== null,
      item: it ? { ...it } : null,
    }));
  }
  {
    const list = kit.KIT_ITEMS.map((i) => ({
      id: i.id, cat: i.cat, name: `名称${i.id}`, desc: `说明${i.id}`,
      kw: ['关键词', i.id], status: i.status,
    }));
    const byName = kit.searchItems(list, '名称unit');
    const byKw = kit.searchItems(list, '关键词');
    const byCat = kit.searchItems(list, '', 'dev');
    out.push(c('searchItems', 'normal', { list, q: '名称unit', cat: 'all' }, {
      count: byName.length,
      ids: byName.map((i) => i.id),
      kwCount: byKw.length,
      catCount: byCat.length,
      catIds: byCat.map((i) => i.id),
    }));
  }
  {
    const rec = kit.recommendedItems(kit.KIT_ITEMS, 5);
    out.push(c('recommendedItems', 'normal', { n: 5 }, {
      count: rec.length,
      ids: rec.map((i) => i.id),
      allLive: rec.every((i) => i.status === 'live'),
    }));
  }

  // ── 单位换算 ─────────────────────────────────────────────────────────────
  out.push(c('units', 'normal', {}, {
    cats: kit.unitCats(),
    length: kit.unitOf('length', 'km').k,
    weight: kit.unitOf('weight', 'jin').k,
    missing: kit.unitOf('length', 'nope'),
    missingCat: kit.unitOf('nope', 'km'),
  }));
  for (const [value, cat, from, to] of [
    [1, 'length', 'km', 'm'], [100, 'length', 'cm', 'm'], [1, 'weight', 'kg', 'g'],
    [2.5, 'weight', 'lb', 'kg'], [1, 'time', 'h', 'min'], [1024, 'storage', 'mb', 'kb'],
    [1, 'length', 'm', 'kg'], [1, 'nope', 'm', 'km'], ['abc', 'length', 'm', 'km'],
    ['', 'length', 'm', 'km'], [0, 'length', 'km', 'm'],
  ]) {
    out.push(c('convert', 'normal', { value, cat, from, to }, {
      value: kit.convert(value, cat, from, to),
    }));
  }
  for (const [celsius, from, to] of [
    [0, 'c', 'f'], [100, 'c', 'f'], [32, 'f', 'c'], [0, 'c', 'k'],
    [-40, 'c', 'f'], [37, 'c', 'c'], [20, 'x', 'c'], [20, 'c', 'x'],
    ['abc', 'c', 'f'],
  ]) {
    out.push(c('convertTemp', 'normal', { celsius, from, to }, {
      value: kit.convertTemp(celsius, from, to),
    }));
  }
  for (const [v, d] of [
    [36.6, null], [0.5, null], [36.66666, null], [1234.5678, 2], [1, 0],
    ['abc', null], [3.14159, 3], [100, null], [0.0001, 2],
  ]) {
    out.push(c('fmtNum', 'normal', { v, digits: d }, {
      out: kit.fmtNum(v, d === null ? undefined : d),
    }));
  }
  out.push(c('fmtTemp', 'normal', { v: 36.66 }, { out: kit.fmtTemp(36.66) }));
  out.push(c('fmtTemp', 'normal', { v: 36 }, { out: kit.fmtTemp(36) }));

  // ── BMI ──────────────────────────────────────────────────────────────────
  for (const [kg, cm] of [
    [70, 175], [85, 170], [60, 160], [29, 175], [301, 175], [70, 29], [70, 251],
    ['abc', 175], [1, 175],
  ]) {
    out.push(c('calcBMI', 'normal', { kg, cm }, { bmi: kit.calcBMI(kg, cm) }));
  }
  for (const bmi of [18.4, 18.5, 23.9, 24.0, 27.9, 28.0, 30, 'abc']) {
    out.push(c('bmiLevel', 'normal', { bmi }, { level: kit.bmiLevel(bmi) }));
  }

  // ── 日期间隔 ─────────────────────────────────────────────────────────────
  for (const [a, b] of [
    ['2026-10-01', '2026-10-31'], ['2026-10-01', '2026-10-08'],
    ['2026-10-31', '2026-10-01'], ['2026-10-01', '2026-10-01'],
    ['2026-02-28', '2026-03-01'], ['2026-12-31', '2027-01-01'],
    ['bad', '2026-10-01'], ['2026-02-30', '2026-03-01'],
  ]) {
    out.push(c('dateDiff', 'normal', { start: a, end: b }, {
      result: kit.dateDiff(a, b),
    }));
  }
  for (const [a, b] of [
    ['2026-10-25', '2026-12-31'], ['2026-10-25', '2026-10-25'],
    ['2026-10-25', '2026-10-24'], ['bad', '2026-10-25'],
  ]) {
    out.push(c('daysFromToday', 'normal', { today: a, target: b }, {
      days: kit.daysFromToday(a, b),
    }));
  }
  for (const [a, b] of [
    ['2026-10-25', '2026-12-31'], ['2026-10-25', '2026-10-25'],
    ['2026-12-31', '2026-01-01'], ['2024-02-28', '2024-02-29'],
    ['2025-02-28', '2025-02-29'], ['bad', '2026-01-01'],
  ]) {
    out.push(c('daysToBirthday', 'normal', { today: a, bmd: b }, {
      days: kit.daysToBirthday(a, b),
    }));
  }
  out.push(c('parseYMD', 'normal', { s: '2026-02-30' }, { ok: kit.parseYMD('2026-02-30') !== null }));
  out.push(c('parseYMD', 'normal', { s: '2026-10-25' }, { ok: kit.parseYMD('2026-10-25') !== null }));

  // ── 选择困难 ─────────────────────────────────────────────────────────────
  for (const s of ['abc', '', '今天', 'seed-1']) {
    out.push(c('seedOf', 'normal', { s }, { seed: kit.seedOf(s) }));
  }
  for (const seed of [0, 1, 42, 123456789]) {
    out.push(c('rand01', 'normal', { seed }, { v: kit.rand01(seed) }));
  }
  {
    const items = ['a', 'b', 'c'];
    const p = kit.pickBySeed(items, 'seed-x');
    out.push(c('pickBySeed', 'normal', { items, seed: 'seed-x' }, {
      item: p.item, index: p.index, total: p.total, seed: p.seed,
    }));
    const p2 = kit.pickBySeed(items, 42);
    out.push(c('pickBySeed', 'normal', { items, seed: 42 }, {
      item: p2.item, index: p2.index, total: p2.total, seed: p2.seed,
    }));
    const dup = kit.pickBySeed(['a', 'a', 'b'], 'seed-x');
    out.push(c('pickBySeed', 'normal', { items: ['a', 'a', 'b'], seed: 'seed-x' }, {
      item: dup.item, index: dup.index, total: dup.total, seed: dup.seed,
    }));
    out.push(c('pickBySeed', 'boundary', { items: [], seed: 'seed-x' }, {
      result: kit.pickBySeed([], 'seed-x'),
    }));
  }
  {
    const items = ['a', 'b', 'c'];
    const first = kit.pickBySeed(items, 'seed-x');
    const next = kit.pickNext(items, first.seed, first.index);
    const back = kit.pickBySeed(items, next.seed);
    out.push(c('pickNext', 'normal', { items, seed: first.seed, index: first.index }, {
      item: next.item, index: next.index, total: next.total, seed: next.seed,
      reproducible: back.index === next.index,
    }));
    out.push(c('pickNext', 'boundary', { items: ['a'], seed: 1, index: 0 }, {
      result: kit.pickNext(['a'], 1, 0),
    }));
  }
  {
    const raw = ['a', 'b', 'a', 'c'];
    const p = kit.prepareCandidates(raw);
    out.push(c('prepareCandidates', 'normal', { raw }, {
      items: p.items, total: p.total, capped: p.capped,
      itemCount: p.items.length, first: p.items[0] || null,
      last: p.items[p.items.length - 1] || null,
    }));
    const many = Array.from({ length: 25 }, (_, i) => `i${i}`);
    const p2 = kit.prepareCandidates(many);
    out.push(c('prepareCandidates', 'normal', { rawCount: 25 }, {
      items: p2.items, total: p2.total, capped: p2.capped,
      itemCount: p2.items.length, first: p2.items[0] || null,
      last: p2.items[p2.items.length - 1] || null,
    }));
  }
  for (const t of ['', '  ', '123', 'abc', '0', '4294967295', '4294967296', '-1', '1.5']) {
    out.push(c('parseSeed', 'normal', { text: t }, { result: kit.parseSeed(t) }));
  }

  // ── 房贷 / 定投 ──────────────────────────────────────────────────────────
  for (const o of [
    { principal: 1000000, years: 30, annualRate: 4.9, method: 'equal' },
    { principal: 1000, years: 1, annualRate: 12, method: 'equal' },
    { principal: 1200, years: 1, annualRate: 12, method: 'principal' },
    { principal: 1000000, years: 30, annualRate: 0, method: 'equal' },
    { principal: 1000000, years: 30, annualRate: 4.9, method: 'weird' },
    { principal: 0, years: 30, annualRate: 4.9 },
    { principal: 1000000, years: 0, annualRate: 4.9 },
    { principal: 1000000, years: 51, annualRate: 4.9 },
    { principal: 1000000, years: 30, annualRate: 31 },
    { principal: '1000000', years: '30', annualRate: '4.9' },
  ]) {
    const r = kit.mortgagePlan(o);
    out.push(c('mortgagePlan', 'normal', { o }, {
      months: r ? r.months : null,
      method: r ? r.method : null,
      first: r ? r.first : null,
      last: r ? r.last : null,
      totalPay: r ? r.totalPay : null,
      totalInterest: r ? r.totalInterest : null,
      scheduleCount: r ? r.schedule.length : null,
      scheduleFirst: r ? r.schedule[0] : null,
      scheduleLast: r ? r.schedule[r.schedule.length - 1] : null,
    }));
  }
  for (const o of [
    { monthly: 1000, years: 10, annualRate: 5 },
    { monthly: 1000, years: 1, annualRate: 12 },
    { monthly: 0, years: 10, annualRate: 5 },
    { monthly: 1000, years: 10, annualRate: 0 },
    { monthly: 1000, years: 61, annualRate: 5 },
    { monthly: 1000, years: 10, annualRate: 51 },
  ]) {
    const r = kit.investPlan(o);
    out.push(c('investPlan', 'normal', { o }, {
      months: r ? r.months : null,
      future: r ? r.future : null,
      principal: r ? r.principal : null,
      interest: r ? r.interest : null,
      yearly: r ? r.yearly : null,
    }));
  }
  for (const o of [
    { target: 1000000, years: 10, annualRate: 5 },
    { target: 1000000, years: 10, annualRate: 0 },
    { target: 0, years: 10, annualRate: 5 },
    { target: 1000000, years: 61, annualRate: 5 },
  ]) {
    const r = kit.investTarget(o);
    out.push(c('investTarget', 'normal', { o }, {
      months: r ? r.months : null,
      monthly: r ? r.monthly : null,
      target: r ? r.target : null,
    }));
  }

  // ── JSON ─────────────────────────────────────────────────────────────────
  for (const [text, spaces] of [
    ['{"a":1,"b":[1,2]}', undefined],
    ['{"a":1}', 0],
    ['{"a":1}', 4],
    ['{"a":1}', 2],
    ['[1,2,3]', 2],
    ['{"k":"中文"}', 2],
    ['{"a":1', undefined],
    ['', undefined],
    ['{"a":1,}', undefined],
    ['x', undefined],
    ['{\n  "a": 1,\n  "b" 2\n}', undefined],
    ['{"a":}', undefined],
    ['[1,2', undefined],
    ['{"a" 1}', undefined],
    ['"abc', undefined],
    ['{"a":1}x', undefined],
    ['{"a":01}', undefined],
    ['{"a":1e}', undefined],
  ]) {
    const opts = spaces === undefined ? undefined : { spaces };
    const r = kit.devJsonFormat(text, opts);
    out.push(c('devJsonFormat', 'normal', { text, spaces: spaces === undefined ? null : spaces }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      out: r.out,
      minified: r.minified === undefined ? null : r.minified,
      spaces: r.spaces === undefined ? null : r.spaces,
      pos: r.pos === undefined ? null : r.pos,
      line: r.line === undefined ? null : r.line,
      col: r.col === undefined ? null : r.col,
    }));
  }
  for (const [src, pos] of [['abc', -1], ['abc', 99], ['a\nbc', 2], ['a\nbc', 0]]) {
    out.push(c('devJsonLineCol', 'normal', { src, pos }, {
      result: kit.devJsonLineCol(src, pos),
    }));
  }

  // ── Base64 ───────────────────────────────────────────────────────────────
  for (const text of ['', 'f', 'fo', 'foo', 'foob', 'fooba', 'foobar', '中文', 'a中b', '你好，世界！', '🐱🐶']) {
    const r = kit.devBase64Encode(text);
    out.push(c('devBase64Encode', 'normal', { text }, {
      ok: r.ok, out: r.out, urlSafe: r.urlSafe,
    }));
    const u = kit.devBase64Encode(text, { urlSafe: true });
    out.push(c('devBase64Encode', 'normal', { text, urlSafe: true }, {
      ok: u.ok, out: u.out, urlSafe: u.urlSafe,
    }));
  }
  for (const text of [
    '', 'Zm9v', 'Zm9vYmFy', '5Lit5paH', 'YQ==', 'aGVsbG8gd29ybGQ=',
    '!!!', 'Zm9vYmF', '////', '5Lit5paH=', 'aGVsbG8=\n',
  ]) {
    const r = kit.devBase64Decode(text);
    out.push(c('devBase64Decode', 'normal', { text }, {
      ok: r.ok, out: r.out, err: r.err === undefined ? null : r.err,
    }));
  }

  // ── URL ──────────────────────────────────────────────────────────────────
  for (const text of ['a b', '中文', 'a+b', '~-_.!~*\'()', '', 'a/b?c=d']) {
    const r = kit.devUrlEncode(text);
    out.push(c('devUrlEncode', 'normal', { text }, {
      ok: r.ok, out: r.out, err: r.err === undefined ? null : r.err,
    }));
  }
  for (const text of ['a%20b', '%E4%B8%AD%E6%96%87', '%ZZ', 'a%', '', 'a+b', '%2F']) {
    const r = kit.devUrlDecode(text);
    out.push(c('devUrlDecode', 'normal', { text }, {
      ok: r.ok, out: r.out, err: r.err === undefined ? null : r.err,
    }));
  }
  for (const url of [
    'https://x.com/a?a=1&b=2&a=3',
    'https://x.com/a?a=hello+world',
    'https://x.com/a?a=1#frag',
    'https://x.com/a',
    'https://x.com/a?bad=%ZZ&ok=1',
    'https://x.com/a?flag',
  ]) {
    const r = kit.devUrlQuery(url);
    out.push(c('devUrlQuery', 'normal', { url }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      path: r.path,
      items: r.items,
    }));
  }

  // ── 时间戳 ───────────────────────────────────────────────────────────────
  for (const [input, unit] of [
    ['1700000000', null], ['1700000000000', null], ['123', null],
    ['abc', null], ['', null], ['1700000000', 'ms'], ['1700000000', 's'],
  ]) {
    const opts = unit === null ? undefined : { unit };
    const r = kit.devTimestampToMs(input, opts);
    out.push(c('devTimestampToMs', 'normal', { input, unit: unit === null ? null : unit }, {
      ok: r.ok, ms: r.ms, unit: r.unit, err: r.err === undefined ? null : r.err,
    }));
  }
  for (const [ms, tz] of [
    [1767225600000, 0], [1767225600000, 480], [1767225600000, -300],
    [0, 0], [1767225600000, null],
  ]) {
    const opts = tz === null ? undefined : { tzOffsetMinutes: tz };
    const r = kit.devFormatDateTime(ms, opts);
    out.push(c('devFormatDateTime', 'normal', { ms, tz: tz === null ? null : tz }, {
      ok: r.ok, out: r.out, tzOffsetMinutes: r.tzOffsetMinutes,
    }));
  }
  for (const [input, tz] of [
    ['2026-01-02 03:04:05', 0], ['2026-01-02 03:04:05', 480],
    ['2026-01-02', 0], ['2026-01-02T03:04', 0], ['2026-02-30', 0],
    ['2026-13-01', 0], ['abc', 0],
  ]) {
    const opts = tz === null ? undefined : { tzOffsetMinutes: tz };
    const r = kit.devDateTimeToMs(input, opts);
    out.push(c('devDateTimeToMs', 'normal', { input, tz: tz === null ? null : tz }, {
      ok: r.ok, ms: r.ms, tzOffsetMinutes: r.tzOffsetMinutes,
      err: r.err === undefined ? null : r.err,
    }));
  }
  for (const [ms, nowMs] of [
    [1767225600000, 1767225600000], [1767225600000 - 30000, 1767225600000],
    [1767225600000 - 3600000, 1767225600000], [1767225600000 - 86400000, 1767225600000],
    [1767225600000 - 29 * 86400000, 1767225600000],
    [1767225600000 + 29 * 86400000, 1767225600000],
    [1767225600000 - 400 * 86400000, 1767225600000],
  ]) {
    const r = kit.devRelativeTime(ms, nowMs, { tzOffsetMinutes: 0 });
    out.push(c('devRelativeTime', 'normal', { ms, nowMs }, {
      ok: r.ok, num: r.num, unit: r.unit, past: r.past, diffMs: r.diffMs,
    }));
  }

  // ── Cron ─────────────────────────────────────────────────────────────────
  for (const expr of [
    '0 9 * * 1-5', '* * * * *', '0 0 1 1 *', '*/15 * * * *', '0 0 * * 7',
    '5-10/2 * * * *', '60 * * * *', '* * * * 8', 'a * * * *', '* * * * * *',
    '', '0 9 13 * 5',
  ]) {
    const r = kit.devCronParse(expr);
    out.push(c('devCronParse', 'normal', { expr }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      field: r.field === undefined ? null : r.field,
      sets: r.sets === undefined ? null : r.sets,
      expr: r.expr === undefined ? null : r.expr,
      domRestricted: r.domRestricted === undefined ? null : r.domRestricted,
      dowRestricted: r.dowRestricted === undefined ? null : r.dowRestricted,
    }));
  }
  for (const [expr, from, n] of [
    ['0 9 * * *', Date.UTC(2026, 0, 1, 0, 0, 0), 3],
    ['0 9 * * 1-5', Date.UTC(2026, 0, 1, 0, 0, 0), 3],
    ['0 0 13 * 5', Date.UTC(2026, 0, 1, 0, 0, 0), 3],
    ['0 0 29 2 *', Date.UTC(2026, 0, 1, 0, 0, 0), 2],
  ]) {
    const r = kit.devCronNext(expr, from, n, { tzOffsetMinutes: 0 });
    out.push(c('devCronNext', 'normal', { expr, from, n }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      times: r.times === undefined ? null : r.times,
      tzOffsetMinutes: r.tzOffsetMinutes === undefined ? null : r.tzOffsetMinutes,
    }));
  }

  // ── 颜色 ─────────────────────────────────────────────────────────────────
  for (const input of [
    '#FF0000', '#f00', 'ff0000', 'rgb(255,0,0)', 'rgb(0, 128, 255)',
    'hsl(0,100%,50%)', 'hsl(120, 100%, 50%)', 'rgb(300,0,0)', 'abc', '',
    '#GGGGGG', 'hsl(0,200%,50%)',
  ]) {
    const r = kit.devColorParse(input);
    out.push(c('devColorParse', 'normal', { input }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      hex: r.hex,
      rgb: r.rgb,
      hsl: r.hsl,
    }));
  }
  for (const input of ['#FF0000', '#00FF00', '#0000FF', 'abc']) {
    const r = kit.devColorComplement(input);
    out.push(c('devColorComplement', 'normal', { input }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      hex: r.hex,
      rgb: r.rgb,
      hsl: r.hsl,
    }));
  }

  // ── 哈希 / UUID / 进制 ───────────────────────────────────────────────────
  for (const alg of ['md5', 'sha1', 'sha256', 'MD5', 'nope']) {
    const r = kit.devHash('hello', alg);
    out.push(c('devHash', 'normal', { text: 'hello', alg }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      alg: r.alg,
      hex: r.hex,
      bytes: r.bytes,
    }));
  }
  for (const text of ['', 'hello', '中文', 'a'.repeat(1000)]) {
    const r = kit.devHashAll(text);
    out.push(c('devHashAll', 'normal', { text }, {
      bytes: r.bytes, md5: r.md5, sha1: r.sha1, sha256: r.sha256,
    }));
  }
  {
    const bytes = Array.from({ length: 16 }, (_, i) => i * 16);
    const r = kit.devUuidV4(bytes);
    out.push(c('devUuidV4', 'normal', { bytes }, {
      ok: r.ok, uuid: r.uuid, version: r.version, variant: r.variant,
      err: r.err === undefined ? null : r.err,
    }));
    const bad = kit.devUuidV4([1, 2, 3]);
    out.push(c('devUuidV4', 'failure', { bytes: [1, 2, 3] }, {
      ok: bad.ok, uuid: bad.uuid, err: bad.err === undefined ? null : bad.err,
    }));
    const bad2 = kit.devUuidV4([1, 2, 3, 300]);
    out.push(c('devUuidV4', 'failure', { bytes: [1, 2, 3, 300] }, {
      ok: bad2.ok, uuid: bad2.uuid, err: bad2.err === undefined ? null : bad2.err,
    }));
  }
  for (const s of [
    '123e4567-e89b-42d3-a456-426614174000',
    '123E4567-E89B-42D3-A456-426614174000',
    '123e4567-e89b-12d3-a456-426614174000',
    '123e4567-e89b-42d3-c456-426614174000',
    'not-a-uuid', '',
  ]) {
    out.push(c('devUuidIsV4', 'normal', { s }, { isV4: kit.devUuidIsV4(s) }));
  }
  for (const [text, from] of [
    ['255', 10], ['0xff', 16], ['11111111', 2], ['777', 8], ['-42', 10],
    ['abc', 16], ['12.5', 10], ['', 10], ['zz', 36],
    ['123456789012345678901234567890', 10],
  ]) {
    const r = kit.devRadixConvert(text, from);
    out.push(c('devRadixConvert', 'normal', { text, from }, {
      ok: r.ok,
      err: r.err === undefined ? null : r.err,
      from: r.from === undefined ? null : r.from,
      negative: r.negative === undefined ? null : r.negative,
      digits: r.digits === undefined ? null : r.digits,
      list: r.list === undefined ? null : r.list,
    }));
  }
  for (const [text, from, to] of [
    ['255', 10, 16], ['255', 10, 2], ['ff', 16, 10], ['7', 8, 2],
    ['-42', 10, 16], ['abc', 16, 10],
  ]) {
    const r = kit.devRadixConvertTo(text, from, to);
    out.push(c('devRadixConvertTo', 'normal', { text, from, to }, {
      ok: r.ok, value: r.value, err: r.err === undefined ? null : r.err,
    }));
  }

  // ── 文本族 ───────────────────────────────────────────────────────────────
  for (const text of ['ＡＢＣ１２３', 'abc123', '　全角空格', '混合ｱABC', '℃', '']) {
    const r = kit.devFullToHalf(text);
    out.push(c('devFullToHalf', 'normal', { text }, {
      ok: r.ok, text: r.text, changed: r.changed, count: r.count,
      err: r.err === undefined ? null : r.err,
    }));
    const f = kit.devHalfToFull(text);
    out.push(c('devHalfToFull', 'normal', { text }, {
      ok: f.ok, text: f.text, changed: f.changed, count: f.count,
      err: f.err === undefined ? null : f.err,
    }));
  }
  {
    const r = kit.devDedupeSort('b\na\nB\n\n  c  \r\nd');
    out.push(c('devDedupeSort', 'normal', { text: 'b\na\nB\n\n  c  \r\nd' }, {
      ok: r.ok, lines: r.lines, total: r.total, blank: r.blank, dup: r.dup,
      unique: r.unique, err: r.err === undefined ? null : r.err,
    }));
    const r2 = kit.devDedupeSort('b\na\nB', { ignoreCase: false });
    out.push(c('devDedupeSort', 'normal', { text: 'b\na\nB', ignoreCase: false }, {
      ok: r2.ok, lines: r2.lines, total: r2.total, blank: r2.blank, dup: r2.dup,
      unique: r2.unique, err: r2.err === undefined ? null : r.err,
    }));
  }
  for (const text of [
    'hello world', '中文测试', '🐱🐶 emoji', 'a\nb\nc', '', '   ',
    '混合 mixed 文本',
  ]) {
    const r = kit.devCharCount(text);
    out.push(c('devCharCount', 'normal', { text }, {
      ok: r.ok,
      codePoints: r.codePoints,
      utf16: r.utf16,
      chars: r.chars,
      spaces: r.spaces,
      words: r.words,
      han: r.han,
      lines: r.lines,
      bytes: r.bytes,
      err: r.err === undefined ? null : r.err,
    }));
  }

  return out;
}
