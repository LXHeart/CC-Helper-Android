// ============================================================================
// test/l1_golden/ledger_runner.dart —— `ledger` 模块的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `<module>/<fn>[#<序号>]`。
// 【纪律】只调 `lib/core_logic/ledger/ledger.dart` 的公开实现。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/core_logic/ledger/ledger.dart';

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

/// 金样本使用的固定「今天」。
const String _today = '2026-11-22';

/// `ledger` 模块的路由表。
Map<String, GoldenRunner> ledgerRunners() {
  final map = <String, GoldenRunner>{};

  map['parseAmount'] = (input) => ledgerParseAmount(input);

  map['fenToYuanString'] = (input) => ledgerFenToYuanString(input);

  map['formatFen'] = (input) => ledgerFormatFen(input);

  map['categoriesFor'] = (input) => ledgerCategoriesFor(input?.toString());

  map['isCategory'] = (input) {
    final l = _list(input);
    return ledgerIsCategory(l[0], l.length > 1 ? l[1]?.toString() : null);
  };

  map['defaultCategoryId'] = (input) =>
      ledgerDefaultCategoryId(input?.toString());

  map['normalizeCategory'] = (input) {
    final l = _list(input);
    return ledgerNormalizeCategory(
      l[0],
      l.length > 1 ? l[1]?.toString() : null,
    );
  };

  map['isRealDate'] = (input) => ledgerIsRealDate(input);

  map['validateDate'] = (input) {
    final l = _list(input);
    return ledgerValidateDate(l[0], l.length > 1 ? l[1]?.toString() : null);
  };

  map['todayISO'] = (input) {
    // fixture 里是 ISO 串（UTC 形态）→ 还原成本地日期。
    final raw = input?.toString();
    if (raw == null || raw.isEmpty) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return '';
    final local = parsed.isUtc ? parsed.toLocal() : parsed;
    return ledgerTodayIso(local);
  };

  map['monthKey'] = (input) => ledgerMonthKey(input);

  map['addMonthsISO'] = (input) {
    final l = _list(input);
    return ledgerAddMonthsIso(l[0], l[1]);
  };

  map['validateEntry'] = (input) {
    final l = _list(input);
    return ledgerValidateEntry(
      _map(l[0]),
      l.length > 1 ? l[1]?.toString() : null,
    );
  };

  map['isReadableEntry'] = (input) => ledgerIsReadableEntry(input);

  map['isReadableEntries'] = (input) => ledgerIsReadableEntries(input);

  map['isValidSummaryEntry'] = (input) => ledgerIsValidSummaryEntry(input);

  map['makeEntry'] = (input) => ledgerMakeEntry(_map(input));

  map['editEntry'] = (input) {
    final m = _map(input);
    return ledgerEditEntry(
      _map(m['entry']),
      m['patch'] == null ? null : _map(m['patch']),
    );
  };

  map['entryListOrder'] = (input) =>
      ledgerEntryListOrder(input)
          .map((Map<String, dynamic> e) => e['id'])
          .toList();

  map['groupByDate'] = (input) => ledgerGroupByDate(input, _today)
      .map(
        (Map<String, dynamic> g) => <String, dynamic>{
          'date': g['date'],
          'key': g['key'],
          'items': (g['items'] as List)
              .map((dynamic i) => (i as Map<String, dynamic>)['id'])
              .toList(),
          'expenseFen': g['expenseFen'],
          'count': g['count'],
        },
      )
      .toList();

  map['monthEntries'] = (input) {
    final l = _list(input);
    return ledgerMonthEntries(
      l.isEmpty ? null : l[0],
      l.length > 1 ? l[1] : null,
    ).map((Map<String, dynamic> e) => e['id']).toList();
  };

  map['monthSummary'] = (input) {
    final l = _list(input);
    return ledgerMonthSummary(
      l.isEmpty ? null : l[0],
      l.length > 1 ? l[1] : null,
    );
  };

  map['daySummary'] = (input) {
    final l = _list(input);
    return ledgerDaySummary(
      l.isEmpty ? null : l[0],
      l.length > 1 ? l[1] : null,
    );
  };

  map['categoryShare'] = (input) {
    final l = _list(input);
    return ledgerCategoryShare(
      l.isEmpty ? null : l[0],
      l.length > 1 ? l[1] : null,
      type: l.length > 2 ? l[2]?.toString() : null,
    );
  };

  map['mergeCategoryShare'] = (input) {
    final shares = input;
    final merged = ledgerMergeCategoryShare(shares);
    final mergedRow = merged['merged'] as Map<String, dynamic>;
    return <String, dynamic>{
      'top': (merged['top'] as List)
          .map((dynamic r) => Map<String, dynamic>.from(r as Map))
          .toList(),
      'merged': mergedRow,
    };
  };

  map['trendMonths'] = (input) => ledgerTrendMonths(input, _today);

  map['classifyPickFail'] = (input) => ledgerClassifyPickFail(input);

  return map;
}
