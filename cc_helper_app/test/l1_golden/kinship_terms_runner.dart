// ============================================================================
// test/l1_golden/kinship_terms_runner.dart —— 亲戚关系**中文词表**的金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `kinship-terms/<fn>[#<序号>]`。
// 【权威】fixture 由 `cc_helper_app/tool/l1_golden/source/i18n/kinship-data.js`（小程序 i18n 词表）
//   **脚本生成** → Dart 侧逐值断言（值漂移即红灯）。
// 【纪律】只读 `lib/core_logic/kit/kinship_data.dart` 的公开表。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/core_logic/kit/kinship_data.dart';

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

/// `kinship-terms` 模块的路由表。
Map<String, GoldenRunner> kinshipTermsRunners() {
  final map = <String, GoldenRunner>{};

  // 词条 id → 中文称谓（**缺项返回 null → 与 fixture 不一致 → 红灯**）。
  map['term'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'term': kinTerms['${m['termId']}']};
  };

  // 原子 → 中文（关系链展示名）。
  map['atom'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'name': kinAtomNames['${m['atom']}']};
  };

  return map;
}
