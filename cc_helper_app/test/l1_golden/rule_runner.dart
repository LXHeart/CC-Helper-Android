// ============================================================================
// test/l1_golden/rule_runner.dart —— `rule`（ledger-ai 规则层）的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `<module>/<fn>[#<序号>]`。
// 【纪律】只调 `lib/core_logic/rule/rule_ledger.dart` 的公开实现。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/core_logic/rule/rule_ledger.dart';

/// 金样本路由体（**同步或异步皆可**；消费方统一 `await`）。
///
/// ⚠️ **为什么是 `FutureOr`**：路由体既有同步函数也有 `async` 函数；
///   声明成 `Object?` 会让消费方的 `await` 落在「非 Future」类型上
///   （`await_only_futures`）→ 用 `FutureOr` 表达「可能是 Future」。
typedef GoldenRunner = FutureOr<Object?> Function(Object? input);

/// fixture 的 List → `List<dynamic>`。
List<dynamic> _list(Object? value) =>
    value is List ? value.cast<dynamic>() : <dynamic>[];

/// 金样本使用的固定「今天」。
const String _today = '2026-11-22';

/// `rule` 模块的路由表。
Map<String, GoldenRunner> ruleRunners() {
  final map = <String, GoldenRunner>{};

  map['toHalfWidth'] = (input) =>
      ruleLedgerToHalfWidth(input?.toString() ?? '');

  map['cleanAmountText'] = (input) => ruleLedgerCleanAmountText(input);

  // ⚠️ L1 的 `matchCategory` 返回**分类 id 字符串**（不是对象）→ 保持同形。
  map['matchCategory'] = (input) => ruleLedgerMatchCategory(input)['id'];

  map['matchRelativeWord'] = (input) {
    final r = ruleLedgerMatchRelativeWord(input);
    if (r == null) return null;
    return <String, dynamic>{'w': r['w'], 'off': r['off']};
  };

  map['shiftDate'] = (input) {
    final l = _list(input);
    return ruleLedgerShiftDate(l[0].toString(), (l[1] as num).toInt());
  };

  map['composeISO'] = (input) {
    final l = _list(input);
    return ruleLedgerComposeIso(l[0], l[1], l[2]);
  };

  map['normalizeISODate'] = (input) {
    final l = _list(input);
    return ruleLedgerNormalizeIsoDate(
      l[0],
      l.length > 1 ? l[1]?.toString() : null,
    );
  };

  map['findISODateInText'] = (input) {
    final r = ruleLedgerFindIsoDateInText(input, _today);
    return <String, String>{'iso': r['iso']!, 'text': r['text']!};
  };

  map['resolveDate'] = (input) {
    final l = _list(input);
    final r = ruleLedgerResolveDate(l[0], _today, l.length > 2 ? l[2] : null);
    return <String, String>{'date': r['date']!, 'code': r['code']!};
  };

  map['resolveCategory'] = (input) {
    final l = _list(input);
    final r = ruleLedgerResolveCategory(
      l[0],
      l.length > 1 ? l[1].toString() : 'expense',
      l.length > 2 ? l[2] : null,
    );
    return <String, dynamic>{'id': r['id'], 'mapped': r['mapped']};
  };

  map['normalizeNote'] = (input) {
    final r = ruleLedgerNormalizeNote(input);
    return <String, String>{'text': r['text']!, 'code': r['code']!};
  };

  map['stripDateParts'] = (input) => ruleLedgerStripDateParts(input);

  map['fallbackAmount'] = (input) {
    final r = ruleLedgerFallbackAmount(input);
    return <String, dynamic>{
      'fen': r['fen'],
      'seen': r['seen'],
      'code': r['code'],
      'text': r['text'],
    };
  };

  map['matchIncome'] = (input) => ruleLedgerMatchIncome(input);

  map['stripNotePunct'] = (input) =>
      ruleLedgerStripNotePunct(input?.toString() ?? '');

  map['fallbackNote'] = (input) {
    final l = _list(input);
    return ruleLedgerFallbackNote(
      l[0],
      l.length > 1 ? l[1]?.toString() : null,
      l.length > 2 ? l[2]?.toString() : null,
    );
  };

  map['parseExtract'] = (input) {
    final l = _list(input);
    return ruleLedgerParseExtract(l[0], _today, l.length > 2 ? l[2] : null);
  };

  map['parseImageExtract'] = (input) {
    final l = _list(input);
    return ruleLedgerParseImageExtract(
      l[0],
      _today,
      l.length > 2 ? l[2] : null,
    );
  };

  map['ruleFallback'] = (input) {
    final l = _list(input);
    final r = ruleLedgerFallback(l[0], _today);
    return <String, dynamic>{
      'type': r['type'],
      'amountFen': r['amountFen'],
      'categoryId': r['categoryId'],
      'categoryMapped': r['categoryMapped'],
      'date': r['date'],
      'note': r['note'],
      'reasons': r['reasons'],
    };
  };

  return map;
}
