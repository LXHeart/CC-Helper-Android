// ============================================================================
// test/l1_golden/kinship_runner.dart —— `kinship` 模块的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `kinship/<fn>[#<序号>]`。
// 【纪律】只调 `lib/core_logic/kit/kinship.dart` 的公开实现；
//   **逐值对齐原 JS**（不一致即移植缺陷，不是改 fixture 凑绿）。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/core_logic/kit/kinship.dart';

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

/// `kinship` 模块的路由表。
Map<String, GoldenRunner> kinshipRunners() {
  final map = <String, GoldenRunner>{};

  map['kinshipResolve'] = (input) {
    final m = _map(input);
    final mySex = m['mySex'] is num ? (m['mySex']! as num).toInt() : -1;
    return kinResolve(m['chain'], mySex: mySex);
  };

  map['kinshipChainOfTerm'] = (input) {
    final m = _map(input);
    return kinChainOfTerm('${m['termId']}');
  };

  return map;
}
