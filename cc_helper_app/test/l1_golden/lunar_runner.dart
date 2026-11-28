// ============================================================================
// test/l1_golden/lunar_runner.dart —— `lunar` 模块的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `lunar/<fn>[#<序号>]`。
// 【纪律】只调 `lib/core_logic/kit/lunar.dart` 的公开实现。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/core_logic/kit/lunar.dart';

/// 金样本路由体（**同步或异步皆可**；消费方统一 `await`）。
///
/// ⚠️ **为什么是 `FutureOr`**：路由体既有同步函数也有 `async` 函数；
///   声明成 `Object?` 会让消费方的 `await` 落在「非 Future」类型上
///   （`await_only_futures`）→ 用 `FutureOr` 表达「可能是 Future」。
typedef GoldenRunner = FutureOr<Object?> Function(Object? input);

/// fixture 的 Map → `Map<String, dynamic>`。
Map<String, dynamic> _map(Object? value) {
  if (value is Map) {
    final out = <String, dynamic>{};
    value.forEach((Object? k, Object? v) {
      out[k.toString()] = v;
    });
    return out;
  }
  return <String, dynamic>{};
}

/// `lunar` 模块的路由表。
Map<String, GoldenRunner> lunarRunners() {
  final map = <String, GoldenRunner>{};

  map['constants'] = (input) {
    return <String, dynamic>{
      'y0': lunarY0,
      'y1': lunarY1,
      'err': lunarErr,
      'mdays': lunarMonthDays,
      'termMonthStarts': lunarTermMonthStarts,
    };
  };

  map['isLeapYear'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'leap': lunarIsLeapYear((m['y'] as num).toInt())};
  };

  map['daysInMonth'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'days': lunarDaysInMonth(
        (m['y'] as num).toInt(),
        (m['m'] as num).toInt(),
      ),
    };
  };

  map['daysFromEpoch'] = (input) {
    final m = _map(input);
    final y = (m['y'] as num).toInt();
    final mo = (m['m'] as num).toInt();
    final d = (m['d'] as num).toInt();
    return <String, dynamic>{
      'days': lunarDaysFromEpoch(y, mo, d),
      'unix': lunarDaysFromUnix(y, mo, d),
    };
  };

  map['dayOfYear'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'doy': lunarDayOfYear(
        (m['y'] as num).toInt(),
        (m['m'] as num).toInt(),
        (m['d'] as num).toInt(),
      ),
    };
  };

  map['isValidYmd'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'valid': lunarIsValidYmd(
        (m['y'] as num).toInt(),
        (m['m'] as num).toInt(),
        (m['d'] as num).toInt(),
      ),
    };
  };

  map['ganzhiIndex'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'index': lunarGanzhiIndex(
        (m['g'] as num).toInt(),
        (m['z'] as num).toInt(),
      ),
    };
  };

  map['ganzhiYearIndex'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'index': lunarGanzhiYearIndex((m['y'] as num).toInt()),
    };
  };

  map['ganzhiDayIndex'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'index': lunarGanzhiDayIndex((m['days'] as num).toInt()),
    };
  };

  map['constellationIndex'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'index': lunarConstellationIndex(
        (m['y'] as num).toInt(),
        (m['m'] as num).toInt(),
        (m['d'] as num).toInt(),
      ),
    };
  };

  map['firstMonthGan'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'gan': lunarFirstMonthGan((m['gan'] as num).toInt()),
    };
  };

  map['lunarYearLeap'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'leap': lunarYearLeap((m['ly'] as num).toInt())};
  };

  map['lunarYearSlots'] = (input) {
    final m = _map(input);
    final slots = lunarYearSlots((m['ly'] as num).toInt());
    return <String, dynamic>{
      'count': slots.length,
      'slots': slots
          .map(
            (Map<String, dynamic> s) => <String, dynamic>{
              'gy': s['gy'],
              'gm': s['gm'],
              'gd': s['gd'],
              'start': s['start'],
            },
          )
          .toList(),
    };
  };

  map['lunarYearMonthMap'] = (input) {
    final m = _map(input);
    final map2 = lunarYearMonthMap((m['ly'] as num).toInt());
    return <String, dynamic>{
      'map': map2
          .map(
            (Map<String, dynamic> x) => <String, dynamic>{
              'month': x['month'],
              'isLeap': x['isLeap'],
            },
          )
          .toList(),
    };
  };

  map['gregYearTerms'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'terms': lunarGregYearTerms((m['gy'] as num).toInt()),
    };
  };

  map['lunarFromDate'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'result': lunarFromDate(
        (m['y'] as num).toInt(),
        (m['m'] as num).toInt(),
        (m['d'] as num).toInt(),
      ),
    };
  };

  return map;
}
