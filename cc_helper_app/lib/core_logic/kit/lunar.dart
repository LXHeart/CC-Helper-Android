// ============================================================================
// lib/core_logic/kit/lunar.dart —— L1 `utils/lunar.js` 移植（农历 / 干支 / 节气 / 星座）
// ----------------------------------------------------------------------------
// 【权威】原 JS 实现是权威；本文件逐值对齐（**不一致即移植缺陷**）。
// 【口径】照搬原实现：
//   ① 农历年 / 干支年 / 生肖**以正月初一为界**（国标口径）；
//   ② 月干支按**节气月柱**（八字口径）；年柱与月柱的年界**不同**（界面写明）；
//   ③ **查表法，不自己算天文**（表外一律报 `E_LUNAR_RANGE`）。
// ============================================================================

import 'dart:convert';

import 'lunar_data.dart';

/// 表的起始年。
const int lunarY0 = 1900;

/// 表的结束年。
const int lunarY1 = 2100;

/// 农历族错误码。
const Map<String, String> lunarErr = <String, String>{
  'E_LUNAR_DATE': 'E_LUNAR_DATE', // 不是合法公历日期
  'E_LUNAR_RANGE': 'E_LUNAR_RANGE', // 超出表的覆盖范围
};

/// 每月天数（平年）。
const List<int> lunarMonthDays = <int>[
  31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31, //
];

/// 是否闰年。
bool lunarIsLeapYear(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;

/// 某年某月的天数。
int lunarDaysInMonth(int y, int m) =>
    m == 2 && lunarIsLeapYear(y) ? 29 : lunarMonthDays[m - 1];

/// 距 1900-01-01 的天数（1900-01-01 = 0）。
int lunarDaysFromEpoch(int y, int m, int d) {
  // 公历每 400 年有 97 个闰年，按完整年份计算，避免逐年回溯。
  int leapsBefore(int year) {
    final n = year - 1;
    return (n / 4).floor() - (n / 100).floor() + (n / 400).floor();
  }

  return (y - 1900) * 365 +
      leapsBefore(y) -
      leapsBefore(1900) +
      lunarDayOfYear(y, m, d) -
      1;
}

/// 1970-01-01 = 0 的天数。
int lunarDaysFromUnix(int y, int m, int d) =>
    lunarDaysFromEpoch(y, m, d) - lunarDaysFromEpoch(1970, 1, 1);

/// 年内第几天（1..366）。
int lunarDayOfYear(int y, int m, int d) {
  var doy = d;
  for (var mm = 1; mm < m; mm++) {
    doy += lunarDaysInMonth(y, mm);
  }
  return doy;
}

/// 校验公历日期是否真实存在。
bool lunarIsValidYmd(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1) return false;
  return d <= lunarDaysInMonth(y, m);
}

/// 农历年 13 个槽位的月首公历日期表。
final List<int> _lunarMonths = base64Decode(lunarMonthsB64);

/// 每个农历年的闰月月份表。
final List<int> _lunarLeap = base64Decode(lunarLeapB64);

/// 每个公历年的节气表。
final List<int> _lunarTerms = base64Decode(lunarTermsB64);

/// 节气表的逐年偏移（**惰性构建**）。
List<int>? _termOffset;

List<int> _buildTermOffsets() {
  final offs = <int>[];
  var p = 0;
  for (var gy = lunarY0; gy <= lunarY1; gy++) {
    offs.add(p);
    p += 1 + (_lunarTerms[p] == 0 ? 0 : _lunarTerms[p]) * 2;
  }
  return offs;
}

// 月首日期只取自内置表。二分查年时只需正月初一，不展开整年的 13 个对象。
int _monthStart(int offset) {
  final m = _lunarMonths[offset + 1], d = _lunarMonths[offset + 2];
  if (m < 1 || m > 12 || d < 1) return -1;
  return lunarDaysFromEpoch(_lunarMonths[offset] + lunarY0, m, d);
}

/// 某农历年的 13 个槽位 → 月首公历日期 + 距 1900-01-01 的天数。
List<Map<String, dynamic>> lunarYearSlots(int ly) {
  final base = (ly - lunarY0) * 13 * 3;
  final slots = <Map<String, dynamic>>[];
  for (var i = 0; i < 13; i++) {
    final o = base + i * 3;
    final gy = _lunarMonths[o] + lunarY0;
    final gm = _lunarMonths[o + 1];
    final gd = _lunarMonths[o + 2];
    slots.add(<String, dynamic>{
      'gy': gy,
      'gm': gm,
      'gd': gd,
      'start': _monthStart(o),
    });
  }
  return slots;
}

/// 某农历年的闰月月份（0 = 无闰月）。
int lunarYearLeap(int ly) {
  final idx = ly - lunarY0;
  if (idx < 0 || idx >= _lunarLeap.length) return 0;
  return _lunarLeap[idx];
}

/// 某农历年 13 个槽位各自的**月号与是否闰月**。
List<Map<String, dynamic>> lunarYearMonthMap(int ly) {
  final leap = lunarYearLeap(ly);
  final map = <Map<String, dynamic>>[];
  var month = 1;
  var leapPending = false;
  for (var i = 0; i < 13; i++) {
    if (leapPending) {
      map.add(<String, dynamic>{'month': month, 'isLeap': true});
      leapPending = false;
      month++;
      continue;
    }
    final isLeapTarget = leap > 0 && month == leap;
    map.add(<String, dynamic>{'month': month, 'isLeap': false});
    if (isLeapTarget) {
      leapPending = true;
    } else {
      month++;
    }
  }
  return map;
}

/// 某公历年的节气（24 个）→ 当年的「年内第几天」数组；不在范围内 → null。
List<int>? lunarGregYearTerms(int gy) {
  final base = gy - lunarY0;
  if (base < 0 || base > lunarY1 - lunarY0) return null;
  _termOffset ??= _buildTermOffsets();
  final off = _termOffset![base];
  final n = _lunarTerms[off];
  final out = <int>[];
  for (var i = 0; i < n; i++) {
    out.add(_lunarTerms[off + 1 + i * 2] | (_lunarTerms[off + 2 + i * 2] << 8));
  }
  return out;
}

/// 干支序号（0..59）。
int lunarGanzhiIndex(int g, int z) => (((g - z) * 6 + z) % 60 + 60) % 60;

/// 年干支序号（公元 4 年为甲子年；以**农历年**为界）。
int lunarGanzhiYearIndex(int lunarYear) => (((lunarYear - 4) % 60) + 60) % 60;

/// 节气月的起点（表里 24 节气 = 公历年内时间序：0 小寒 · 2 立春 … 23 冬至）。
const List<int> lunarTermMonthStarts = <int>[
  0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, //
];

/// 五虎遁：年干（0..9）→ 寅月天干。
int lunarFirstMonthGan(int yearGan) => <int>[2, 4, 6, 8, 0][yearGan % 5];

/// 月干支 —— **节气月柱（八字口径）**。
int lunarGanzhiMonthByTerm(int gy, int gm, int gd) {
  final terms = lunarGregYearTerms(gy);
  if (terms == null) return -1;
  final today = lunarDayOfYear(gy, gm, gd);
  int? startTerm;
  for (final t in lunarTermMonthStarts) {
    if (terms[t] <= today) startTerm = t;
  }
  startTerm ??= 22; // 还没到小寒 → 属子月
  final offFromYin = (startTerm ~/ 2 - 1 + 12) % 12;
  final zhi = (2 + offFromYin) % 12;
  final lichunYear = today >= terms[2] ? gy : gy - 1;
  final yearGan = ((((lichunYear - 4) % 60) + 60) % 60) % 10;
  final gan = (lunarFirstMonthGan(yearGan) + offFromYin) % 10;
  return lunarGanzhiIndex(gan, zhi);
}

/// 日干支序号（以 **1900-01-01 = 甲戌（序号 10）** 为基准）。
int lunarGanzhiDayIndex(int days) => (((days + 10) % 60) + 60) % 60;

/// 十二星座的「月/日」分界（0 = 白羊）。
const List<List<int>> lunarConstellationBounds = <List<int>>[
  <int>[1, 20, 10],
  <int>[2, 19, 11],
  <int>[3, 21, 0],
  <int>[4, 20, 1],
  <int>[5, 21, 2],
  <int>[6, 22, 3],
  <int>[7, 23, 4],
  <int>[8, 23, 5],
  <int>[9, 23, 6],
  <int>[10, 24, 7],
  <int>[11, 23, 8],
  <int>[12, 22, 9],
];

/// 星座索引（0 = 白羊）。
int lunarConstellationIndex(int y, int m, int d) {
  var res = 9; // 1/1 ~ 1/19 → 摩羯
  for (final b in lunarConstellationBounds) {
    if (m > b[0] || (m == b[0] && d >= b[1])) res = b[2];
  }
  return res;
}

/// 公历 → 农历 / 干支 / 生肖 / 节气 / 星座。
Map<String, dynamic> lunarFromDate(int y, int m, int d) {
  if (!lunarIsValidYmd(y, m, d)) {
    return <String, dynamic>{'ok': false, 'err': lunarErr['E_LUNAR_DATE']!};
  }
  final days = lunarDaysFromEpoch(y, m, d);
  // 表的覆盖范围：1900-01-31 ~ 2100-12-31
  if (days < lunarDaysFromEpoch(1900, 1, 31) ||
      days > lunarDaysFromEpoch(2100, 12, 31)) {
    return <String, dynamic>{'ok': false, 'err': lunarErr['E_LUNAR_RANGE']!};
  }

  // ① 找农历年：正月初一序列上二分
  var lo = lunarY0;
  var hi = lunarY1;
  while (lo < hi) {
    final mid = (lo + hi + 1) >> 1;
    if (_monthStart((mid - lunarY0) * 13 * 3) <= days) {
      lo = mid;
    } else {
      hi = mid - 1;
    }
  }
  final ly = lo;
  final base = (ly - lunarY0) * 13 * 3;
  // 倒序找最后一个不晚于查询日的有效月首。闰月紧跟同名月份。
  var idx = 12;
  var start = _monthStart(base + idx * 3);
  while (idx > 0 && (start < 0 || start > days)) {
    start = _monthStart(base + --idx * 3);
  }
  final leap = lunarYearLeap(ly);
  final lunarMonth = leap > 0 && idx >= leap ? idx : idx + 1;
  final isLeapMonth = leap > 0 && idx == leap;

  // ③ 干支 / 生肖
  final gzY = lunarGanzhiYearIndex(ly);
  final gzM = lunarGanzhiMonthByTerm(y, m, d);
  final gzD = lunarGanzhiDayIndex(days);
  final zodiac = gzY % 12;

  // ④ 节气（**按公历年**查表）
  final doy = lunarDayOfYear(y, m, d);
  final terms = lunarGregYearTerms(y);
  var termIndex = -1;
  var nextTerm = -1;
  var nextTermDays = -1;
  var prevTerm = -1;
  var prevTermDays = -1;
  if (terms != null) {
    for (var t = 0; t < terms.length; t++) {
      if (terms[t] == doy) {
        termIndex = t;
        break;
      }
    }
    for (var t2 = 0; t2 < terms.length; t2++) {
      if (terms[t2] > doy) {
        nextTerm = t2;
        nextTermDays = terms[t2] - doy;
        break;
      }
    }
    for (var t3 = terms.length - 1; t3 >= 0; t3--) {
      if (terms[t3] < doy) {
        prevTerm = t3;
        prevTermDays = doy - terms[t3];
        break;
      }
    }
  }

  return <String, dynamic>{
    'ok': true,
    'gregorian': <String, dynamic>{'y': y, 'm': m, 'd': d},
    'lunarYear': ly,
    'lunarMonth': lunarMonth,
    'lunarDay': days - start + 1,
    'isLeapMonth': isLeapMonth,
    'ganzhiYear': gzY,
    'ganzhiMonth': gzM,
    'ganzhiDay': gzD,
    'zodiac': zodiac,
    'termIndex': termIndex,
    'nextTermIndex': nextTerm,
    'nextTermDays': nextTermDays,
    'prevTermIndex': prevTerm,
    'prevTermDays': prevTermDays,
    'constellation': lunarConstellationIndex(y, m, d),
    'days': days,
  };
}
