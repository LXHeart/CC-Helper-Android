// ============================================================================
// cc_helper_app/tool/l1_golden/cases/lunar_cases.mjs —— `lunar.js` 的金样本用例
// ----------------------------------------------------------------------------
// 【权威口径】输入与期望输出都来自原 JS 实现（miniprogram/utils/lunar.js）。
// 【id 形态】`lunar/<fn>[#<序号>]`。
// ============================================================================

import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const utilsDir = path.resolve(__dirname, '../source/utils');

let counter = 0;
function c(fn, kind, input, output) {
  return { id: `lunar/${fn}#${counter += 1}`, fn, kind, input, output };
}

export async function lunarCases(lunar) {
  const out = [];

  out.push(c('constants', 'normal', {}, {
    y0: lunar.LUNAR_Y0,
    y1: lunar.LUNAR_Y1,
    err: lunar.LUNAR_ERR,
    mdays: lunar.MDAYS,
    termMonthStarts: lunar.TERM_MONTH_STARTS,
  }));

  for (const y of [1900, 2000, 2024, 2025, 2026, 2100]) {
    out.push(c('isLeapYear', 'normal', { y }, { leap: lunar.isLeapYear(y) }));
  }
  for (const [y, m] of [[2026, 2], [2024, 2], [2026, 1], [2026, 12]]) {
    out.push(c('daysInMonth', 'normal', { y, m }, { days: lunar.daysInMonth(y, m) }));
  }
  for (const [y, m, d] of [
    [1900, 1, 1], [1900, 1, 31], [2026, 10, 25], [1970, 1, 1], [2100, 12, 31],
  ]) {
    out.push(c('daysFromEpoch', 'normal', { y, m, d }, {
      days: lunar.daysFromEpoch(y, m, d),
      unix: lunar.daysFromUnix(y, m, d),
    }));
  }
  for (const [y, m, d] of [[2026, 1, 1], [2026, 3, 1], [2024, 3, 1], [2026, 12, 31]]) {
    out.push(c('dayOfYear', 'normal', { y, m, d }, { doy: lunar.dayOfYear(y, m, d) }));
  }
  for (const [y, m, d] of [
    [2026, 2, 30], [2026, 13, 1], [2026, 0, 1], [2024, 2, 29], [2026, 10, 25],
  ]) {
    out.push(c('isValidYmd', 'normal', { y, m, d }, {
      valid: lunar.isValidYmd(y, m, d),
    }));
  }
  for (const [g, z] of [[0, 0], [1, 1], [0, 11], [9, 0], [3, 5]]) {
    out.push(c('ganzhiIndex', 'normal', { g, z }, { index: lunar.ganzhiIndex(g, z) }));
  }
  for (const y of [1900, 2024, 2026, 2100]) {
    out.push(c('ganzhiYearIndex', 'normal', { y }, {
      index: lunar.ganzhiYearIndex(y),
    }));
  }
  for (const days of [0, 1, 10, 59, 60, -1]) {
    out.push(c('ganzhiDayIndex', 'normal', { days }, {
      index: lunar.ganzhiDayIndex(days),
    }));
  }
  for (const [y, m, d] of [
    [2026, 1, 1], [2026, 1, 20], [2026, 2, 19], [2026, 3, 21], [2026, 6, 22],
    [2026, 12, 22], [2024, 3, 20], [2026, 11, 23],
  ]) {
    out.push(c('constellationIndex', 'normal', { y, m, d }, {
      index: lunar.constellationIndex(y, m, d),
    }));
  }
  for (const gan of [0, 1, 2, 3, 4, 5, 9]) {
    out.push(c('firstMonthGan', 'normal', { gan }, {
      gan: lunar.firstMonthGan(gan),
    }));
  }
  for (const ly of [2024, 2025, 2026]) {
    out.push(c('lunarYearLeap', 'normal', { ly }, { leap: lunar.lunarYearLeap(ly) }));
    const slots = lunar.lunarYearSlots(ly);
    out.push(c('lunarYearSlots', 'normal', { ly }, {
      count: slots.length,
      slots: slots.map((s) => ({ gy: s.gy, gm: s.gm, gd: s.gd, start: s.start })),
    }));
    const map = lunar.lunarYearMonthMap(ly);
    out.push(c('lunarYearMonthMap', 'normal', { ly }, {
      map: map.map((x) => ({ month: x.month, isLeap: x.isLeap })),
    }));
  }
  for (const gy of [2024, 2026]) {
    const terms = lunar.gregYearTerms(gy);
    out.push(c('gregYearTerms', 'normal', { gy }, { terms }));
  }
  out.push(c('gregYearTerms', 'boundary', { gy: 1899 }, {
    terms: lunar.gregYearTerms(1899),
  }));
  for (const [y, m, d] of [
    [2026, 10, 25], [2026, 2, 17], [2024, 2, 10], [1900, 1, 31], [2100, 12, 31],
    [2026, 2, 30], [1899, 12, 31], [2101, 1, 1], [2026, 6, 21],
  ]) {
    const r = lunar.lunarFromDate(y, m, d);
    out.push(c('lunarFromDate', 'normal', { y, m, d }, { result: r }));
  }
  return out;
}
