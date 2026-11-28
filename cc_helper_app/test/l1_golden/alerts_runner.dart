// ============================================================================
// test/l1_golden/alerts_runner.dart —— `alerts` 模块的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【纪律】只调 `lib/core_logic/alerts/alerts.dart` 的公开实现。
// ⚠️ `core.decorate` 读的是 **core 的模块级 DB** → 用例先 `setDB(db)`
//    （与小程序运行时口径一致）。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/core_logic/alerts/alerts.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';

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

/// `alerts` 模块的路由表。
Map<String, GoldenRunner> alertsRunners() {
  final map = <String, GoldenRunner>{};

  map['passAlerts'] = (input) {
    final m = _map(input);
    final db = _map(m['db']);
    setDB(db);
    final fresh = <CoreRecord>[];
    final changed = alertsPassAlerts(db, fresh);
    return <String, dynamic>{
      'changed': changed,
      'ids': fresh.map((CoreRecord d) => d['id']).toList(),
      'alerted': (db['items'] as List)
          .map((dynamic it) => (it as Map<String, dynamic>)['alerted'])
          .toList(),
    };
  };

  map['passFinals'] = (input) {
    final m = _map(input);
    final db = _map(m['db']);
    setDB(db);
    final finals = <CoreRecord>[];
    final changed = alertsPassFinals(db, finals);
    return <String, dynamic>{
      'changed': changed,
      'ids': finals.map((CoreRecord d) => d['id']).toList(),
      'handled': (db['items'] as List)
          .map((dynamic it) => (it as Map<String, dynamic>)['handledAt'])
          .toList(),
    };
  };

  return map;
}
