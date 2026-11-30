// ============================================================================
// test/l1_golden/golden_consumer.dart —— 金样本消费方（批 2 实现）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「双层护栏」
//       ① **金样本对照（硬护栏）**：Dart 侧消费 `cc_helper_app/tool/l1_golden/fixtures/*.json`
//          逐值断言；**不一致即移植缺陷**（不是改 fixture 凑绿）。
//       ② **Dart 镜像断言（软护栏）**：A 类测试中有业务语义的断言在 Dart 侧
//          等价重述，覆盖金样本外的可读性回归。
//
// 【fixture 契约】schema `schemaVersion: 1`（批 0 契约，**本批未升版**）：
//   `{ schemaVersion, module, cases: [{ id, input, output, kind }] }`
//   → `id` 形态 = `<module>/<fn>[#<序号>]`；**`<fn>` 段是 Dart 侧的函数路由键**。
//   ⚠️ 改 schema 必须同步改 Node 侧导出器与本文件，并在契约变更记录里版本化。
//
// 【比较语义】
//   · **逐值**：Map 比键集合 + 逐键递归；List 比长度 + 逐项递归；数值按数值比
//     （Dart 的 int / double 与 JS 的 number 同形，不因 `2` vs `2.0` 判红）；
//   · 差异必须带**字段路径**（便于定位移植缺陷，不靠人眼扫大 JSON）。
// ============================================================================

import 'dart:convert';
import 'dart:io';

/// 一条金样本用例（与 `cc_helper_app/tool/l1_golden/` 的 fixture schema 对齐）。
class GoldenCase {
  /// 构造一条金样本用例。
  const GoldenCase({
    required this.id,
    required this.input,
    required this.output,
    required this.kind,
  });

  /// 用例 id（`<module>/<fn>[#<序号>]`）。
  final String id;

  /// 入参（原样）。
  final Object? input;

  /// 期望输出（原样）。
  final Object? output;

  /// 用例类别：`normal` / `boundary` / `failure`。
  final String kind;

  /// 用例 id 里的**函数名**段（Dart 侧的路由键）。
  String get fn {
    final head = id.split('#').first;
    final parts = head.split('/');
    return parts.length >= 2 ? parts.sublist(1).join('/') : head;
  }

  /// 用例 id 里的**模块名**段。
  String get module {
    final head = id.split('#').first;
    final parts = head.split('/');
    return parts.first;
  }
}

/// 一份金样本 fixture（与 `cc_helper_app/tool/l1_golden/` 的 fixture schema 对齐）。
class GoldenFixture {
  /// 构造一份金样本 fixture。
  const GoldenFixture({
    required this.schemaVersion,
    required this.module,
    required this.cases,
  });

  /// schema 版本。
  final int schemaVersion;

  /// 模块 id。
  final String module;

  /// 用例列表。
  final List<GoldenCase> cases;
}

/// 金样本 fixture 的 schema 版本（本批**未升版**）。
const int goldenSchemaVersion = 1;

/// 金样本与 Node 侧共用的**固定时钟**（ISO 串）。
///
/// ⚠️ 必须与 `cc_helper_app/tool/l1_golden/export_golden.mjs` 的 `FIXED_CLOCK_ISO` **逐字一致** ——
//:   两侧注入同一时刻，时间相关输出（`today` / `exportedAt` / `relDays`）才可比。
const String goldenFixedClockIso = '2026-11-22T10:00:00.000Z';

/// 定位仓库根（向上找同时含金样本目录与 `cc_helper_app` 的目录）。
Directory _findRepoRoot() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    if (Directory('${dir.path}/cc_helper_app/tool/l1_golden/fixtures').existsSync() &&
        Directory('${dir.path}/cc_helper_app').existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('未能定位仓库根（找不到 cc_helper_app/tool/l1_golden/fixtures）');
}

/// 加载一份金样本 fixture。
///
/// [module] 模块 id（如 `core`）。
GoldenFixture loadGoldenFixture(String module) {
  final file = File(
    '${_findRepoRoot().path}/cc_helper_app/tool/l1_golden/fixtures/$module.json',
  );
  if (!file.existsSync()) {
    throw StateError(
      '金样本 fixture 不存在：${file.path}（先跑 node cc_helper_app/tool/l1_golden/export_golden.mjs --all）',
    );
  }
  final decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map) {
    throw StateError('金样本 fixture 形状不对：${file.path}');
  }
  final version = decoded['schemaVersion'];
  if (version != goldenSchemaVersion) {
    throw StateError(
      '金样本 schemaVersion 不匹配：期望 $goldenSchemaVersion，实得 $version',
    );
  }
  final rawCases = decoded['cases'];
  if (rawCases is! List) {
    throw StateError('金样本 fixture 缺 cases：${file.path}');
  }
  final cases = <GoldenCase>[];
  for (final raw in rawCases) {
    if (raw is! Map) continue;
    cases.add(
      GoldenCase(
        id: raw['id'].toString(),
        input: raw['input'],
        output: raw['output'],
        kind: (raw['kind'] ?? 'normal').toString(),
      ),
    );
  }
  return GoldenFixture(
    schemaVersion: version as int,
    module: (decoded['module'] ?? module).toString(),
    cases: cases,
  );
}

/// 把 Dart 值转成**可与 JSON 比对**的形态。
///
/// · `DateTime` → `yyyy-MM-dd`（与 `coreToIso` 同口径；带时刻的用 ISO 串）；
/// · `Map` / `List` → 递归；
/// · 其余原样。
Object? goldenComparable(Object? value) {
  if (value is DateTime) {
    final h = value.hour, m = value.minute, s = value.second;
    if (h == 0 &&
        m == 0 &&
        s == 0 &&
        value.millisecond == 0 &&
        value.microsecond == 0) {
      final mm = value.month.toString().padLeft(2, '0');
      final dd = value.day.toString().padLeft(2, '0');
      return '${value.year}-$mm-$dd';
    }
    return value.toUtc().toIso8601String();
  }
  if (value is Map) {
    final out = <String, Object?>{};
    value.forEach((Object? k, Object? v) {
      out[k.toString()] = goldenComparable(v);
    });
    return out;
  }
  if (value is List) {
    return value.map(goldenComparable).toList();
  }
  return value;
}

/// 比较两份值是否**逐值一致**。
///
/// 返回 null = 一致；否则返回**带路径**的差异描述。
String? goldenDiff(Object? actual, Object? expected, [String path = r'$']) {
  final a = goldenComparable(actual);
  final e = goldenComparable(expected);
  if (a is num && e is num) {
    if (a == e) return null;
    return '$path: 数值不一致 actual=$a expected=$e';
  }
  if (a is Map && e is Map) {
    final ak = a.keys.map((Object? k) => k.toString()).toSet();
    final ek = e.keys.map((Object? k) => k.toString()).toSet();
    for (final k in ak.difference(ek)) {
      return '$path.$k: Dart 侧多出键（值=${a[k]}）';
    }
    for (final k in ek.difference(ak)) {
      return '$path.$k: Dart 侧缺少键（期望=${e[k]}）';
    }
    for (final k in ek) {
      final sub = goldenDiff(a[k], e[k], '$path.$k');
      if (sub != null) return sub;
    }
    return null;
  }
  if (a is List && e is List) {
    if (a.length != e.length) {
      return '$path: 列表长度不一致 actual=${a.length} expected=${e.length}';
    }
    for (var i = 0; i < a.length; i++) {
      final sub = goldenDiff(a[i], e[i], '$path[$i]');
      if (sub != null) return sub;
    }
    return null;
  }
  if (a == e) return null;
  return '$path: 不一致 actual=${jsonEncode(a)} expected=${jsonEncode(e)}';
}

/// 断言「Dart 实际输出」与「金样本期望输出」逐值一致。
///
/// 失败即**移植缺陷**（原 JS 实现是权威；**不许改 fixture 凑绿**）。
void expectMatchesGolden(
  Object? actual,
  Object? expected, {
  String path = r'$',
}) {
  final diff = goldenDiff(actual, expected, path);
  if (diff != null) {
    throw StateError('金样本不一致（移植缺陷）：$diff');
  }
}
