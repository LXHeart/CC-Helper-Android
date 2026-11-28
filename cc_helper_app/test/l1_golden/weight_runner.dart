// ============================================================================
// test/l1_golden/weight_runner.dart —— `weight` 模块的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `<module>/<fn>[#<序号>]`。
// 【纪律】只调 `lib/core_logic/weight/weight.dart` 的公开实现。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/weight/weight.dart';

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

/// fixture 的 List → `List<dynamic>`。
List<dynamic> _list(Object? value) =>
    value is List ? value.cast<dynamic>() : <dynamic>[];

/// `weight` 模块的路由表。
Map<String, GoldenRunner> weightRunners() {
  final map = <String, GoldenRunner>{};

  map['parseNumber'] = (input) => weightParseNumber(input);

  map['toGrams'] = (input) {
    final l = _list(input);
    return weightToGrams(l[0], l[1].toString());
  };

  map['fromGrams'] = (input) {
    final l = _list(input);
    final d = l.length > 2 && l[2] != null ? (l[2] as num).toInt() : null;
    return weightFromGrams(l[0], l[1].toString(), d);
  };

  map['normalizeWeightInput'] = (input) {
    final l = _list(input);
    return weightNormalizeInput(l[0], l[1].toString());
  };

  map['isRealDate'] = (input) {
    final l = _list(input);
    return weightIsRealDate(
      (l[0] as num).toInt(),
      (l[1] as num).toInt(),
      (l[2] as num).toInt(),
    );
  };

  map['validateDate'] = (input) {
    final l = _list(input);
    return weightValidateDate(l[0], l[1]?.toString());
  };

  map['relativeDate'] = (input) {
    final l = _list(input);
    return weightRelativeDate(l[0], l[1]?.toString());
  };

  map['validateNote'] = (input) => weightValidateNote(input);

  map['isReadableRecord'] = (input) => weightIsReadableRecord(input);

  map['isReadableRecords'] = (input) => weightIsReadableRecords(input);

  map['isValidSummaryRecord'] = (input) => weightIsValidSummaryRecord(input);

  map['makeRecord'] = (input) => weightMakeRecord(_map(input));

  map['editRecord'] = (input) {
    final m = _map(input);
    return weightEditRecord(
      _map(m['rec']),
      m['changes'] == null ? null : _map(m['changes']),
    );
  };

  map['validateTarget'] = (input) => weightValidateTarget(input);

  map['validateHeight'] = (input) => weightValidateHeight(input);

  map['canonicalOrder'] = (input) =>
      weightCanonicalOrder(input)
          .map((Map<String, dynamic> r) => r['id'])
          .toList();

  map['listOrder'] = (input) =>
      weightListOrder(input).map((Map<String, dynamic> r) => r['id']).toList();

  map['groupByDate'] = (input) {
    final m = _map(input);
    return weightGroupByDate(m['records'], '2026-11-22')
        .map(
          (Map<String, dynamic> g) => <String, dynamic>{
            'date': g['date'],
            'key': g['key'],
            'items': (g['items'] as List)
                .map((dynamic i) => (i as Map<String, dynamic>)['id'])
                .toList(),
          },
        )
        .toList();
  };

  map['todayCard'] = (input) {
    final m = _map(input);
    final r = weightTodayCard(m['records'], '2026-11-22');
    final latest = r['latest'];
    return <String, dynamic>{
      'latest': latest == null ? null : (latest as Map<String, dynamic>)['id'],
      'countToday': r['countToday'],
    };
  };

  map['delta'] = (input) {
    final m = _map(input);
    final r = weightDelta(m['records']);
    if (r == null) return null;
    return <String, dynamic>{
      'grams': r['grams'],
      'from': (r['from'] as Map<String, dynamic>)['id'],
      'to': (r['to'] as Map<String, dynamic>)['id'],
    };
  };

  map['ma7'] = (input) {
    final m = _map(input);
    return weightMa7(m['records']);
  };

  map['inRange'] = (input) {
    final m = _map(input);
    final d = m['days'] == null ? null : (m['days'] as num).toInt();
    return weightInRange(
      m['records'],
      d,
      '2026-11-22',
    ).map((Map<String, dynamic> r) => r['id']).toList();
  };

  map['rangeChange'] = (input) {
    final m = _map(input);
    final d = m['days'] == null ? null : (m['days'] as num).toInt();
    final r = weightRangeChange(m['records'], d, '2026-11-22');
    if (r == null) return null;
    return <String, dynamic>{
      'grams': r['grams'],
      'first': (r['first'] as Map<String, dynamic>)['id'],
      'last': (r['last'] as Map<String, dynamic>)['id'],
      'count': r['count'],
    };
  };

  map['trendPoints'] = (input) {
    final m = _map(input);
    final d = m['days'] == null ? null : (m['days'] as num).toInt();
    return weightTrendPoints(m['records'], d, '2026-11-22');
  };

  map['bmi'] = (input) {
    final m = _map(input);
    return weightBmi(m['records'], m['heightCm']);
  };

  map['axisTicks'] = (input) {
    final l = _list(input);
    final n = l.length > 2 && l[2] != null ? (l[2] as num).toInt() : null;
    return weightAxisTicks(l[0], l[1], n);
  };

  map['goalProgress'] = (input) {
    final m = _map(input);
    return weightGoalProgress(m['records'], m['targetG']);
  };

  map['daysToTarget'] = (input) {
    final l = _list(input);
    return weightDaysToTarget(
      l.isEmpty ? null : l[0]?.toString(),
      l.length > 1 ? l[1]?.toString() : null,
    );
  };

  map['formatPair'] = (input) {
    final l = _list(input);
    return weightFormatPair(l[0], l[1]?.toString());
  };

  map['extractWeightFallback'] = (input) =>
      weightExtractFallback(input, coreCnToNum);

  map['normalizeVoiceUnit'] = (input) => weightNormalizeVoiceUnit(input);

  map['extractWeightRelativeToken'] = (input) =>
      weightExtractRelativeToken(input);

  map['extractWeightISODate'] = (input) =>
      weightExtractIsoDate(input, '2026-11-22');

  map['normalizeVoiceISODate'] = (input) =>
      weightNormalizeVoiceIsoDate(input, '2026-11-22');

  map['extractWeightBareNumber'] = (input) =>
      weightExtractBareNumber(input, coreCnToNum);

  map['voiceGrams'] = (input) {
    final l = _list(input);
    return weightVoiceGrams(l[0], l[1]);
  };

  map['settleWeightVoice'] = (input) {
    final m = _map(input);
    final o = _map(m['o']);
    o['cnToNum'] = coreCnToNum;
    return weightSettleVoice(m['text'], o);
  };

  map['normSettings'] = (input) => weightNormSettings(input);

  return map;
}
