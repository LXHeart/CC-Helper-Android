// ============================================================================
// tool/check_tokens.dart —— 令牌逐名逐值对 Android 唯一设计真源核对
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4「lint 与测试基建」
//       + §3 C-4（单源纪律：工程侧以**校验脚本对真源核对**保证一致）
//
// 【核对口径】
//   真源：docs/android/design/android-design-tokens.md（经 design_tokens_source.dart 解析）
//     · 基础表 38 项 = §2 基础色（25）∪ §4 非颜色（13）
//     · 身份色表 12 项 = §3 身份色（六域 accent 1/3/4/5/6/7 及其底）
//     · 全量 = 50 项 = 37 个颜色令牌（25 基础色 + 12 身份色）+ 13 个非颜色令牌
//   工程侧：lib/tokens/app_tokens.dart
//     · 基础表  → `appTokenLightValues` / `appTokenDarkValues`
//     · 身份色表 → `appTokenBatch9LightValues` / `appTokenBatch9DarkValues`
//   核对项：**50 个令牌名 + 50×2 个值，逐名逐值**（名称集合 + 每个值），
//   外加三张表的行数契约（25 / 12 / 13）。缺名 / 多名 / 值不符 / 行数不符
//   一律非零退出；不比较声明顺序。
//   注：app_tokens.dart 内的 `appTokenLegacyNames`（B 旧名→C 名别名桥，
//   AD-046 页面波次过渡件）**不在核对范围**——真源表只有 C 名。
//
// 【用法】
//   dart run tool/check_tokens.dart            # 人读输出
//   dart run tool/check_tokens.dart --json     # 机器可读输出
//
// 退出码：0 = 全部一致；1 = 存在差异；2 = 执行错误（真源结构不符 / 文件缺失）。
// ============================================================================

import 'dart:io';

import 'design_tokens_source.dart';

/// 真源文档相对仓库根的路径。
const String designTokensDocPath =
    'docs/android/design/android-design-tokens.md';

/// 工程令牌文件相对工程根（`cc_helper_app/`）的路径。
const String appTokensFilePath = 'lib/tokens/app_tokens.dart';

/// 契约：基础色行数（真源 §2）。
const int kBaseColorCount = 25;

/// 契约：身份色行数（真源 §3）。
const int kIdentityColorCount = 12;

/// 契约：非颜色行数（真源 §4）。
const int kNonColorCount = 13;

/// 契约：基础表行数 = 基础色 + 非颜色。
const int kBaseTableCount = kBaseColorCount + kNonColorCount;

/// 契约：全量令牌数 = 基础表 + 身份色表（59 个颜色令牌 + 18 个非颜色令牌）。
const int kAllTokenCount = kBaseTableCount + kIdentityColorCount;

/// 一处差异。
class Difference {
  /// 构造差异记录。
  const Difference({
    required this.kind,
    required this.token,
    required this.detail,
  });

  /// 差异类型：`missing-in-tokens` / `extra-in-tokens` / `value-mismatch` /
  /// `count-mismatch` / `duplicate-in-tokens`。
  final String kind;

  /// 涉及的令牌名（count 类差异为空串）。
  final String token;

  /// 差异详情。
  final String detail;

  @override
  String toString() => '[$kind] ${token.isEmpty ? '' : '$token：'}$detail';
}

/// 核对结果。
class CheckResult {
  /// 构造核对结果。
  const CheckResult({
    required this.docCount,
    required this.dartCount,
    required this.differences,
  });

  /// 真源全量令牌数（三张表去重后的行数）。
  final int docCount;

  /// 工程侧全量令牌数（基础表 ∪ 身份色表的键数，浅色）。
  final int dartCount;

  /// 全部差异（按发现顺序）。
  final List<Difference> differences;

  /// 是否全部一致。
  bool get ok => differences.isEmpty;
}

/// 工程侧四个 map 常量解析后的结果。
class DartTokenTables {
  /// 构造工程侧令牌表。
  const DartTokenTables({
    required this.baseLight,
    required this.baseDark,
    required this.identityLight,
    required this.identityDark,
  });

  /// `appTokenLightValues`（基础表 · 浅色）。
  final Map<String, String> baseLight;

  /// `appTokenDarkValues`（基础表 · 深色）。
  final Map<String, String> baseDark;

  /// `appTokenBatch9LightValues`（身份色表 · 浅色）。
  final Map<String, String> identityLight;

  /// `appTokenBatch9DarkValues`（身份色表 · 深色）。
  final Map<String, String> identityDark;
}

/// 从 Dart 源码里抽出某个 `const AppTokenValues <name> = {...};` 的字面量内容。
///
/// 缺常量、声明不完整都抛 [FormatException]；同一常量里出现重复键也抛
/// （Dart const map 重复键本身编译不过，这里只是把错误提前到守卫）。
Map<String, String> parseMapLiteral(String dartSource, String constantName) {
  final declIndex = dartSource.indexOf('const AppTokenValues $constantName');
  if (declIndex < 0) {
    throw FormatException('令牌文件缺少常量 $constantName');
  }
  final openIndex = dartSource.indexOf('{', declIndex);
  final closeIndex = dartSource.indexOf('};', openIndex);
  if (openIndex < 0 || closeIndex < 0) {
    throw FormatException('令牌文件的 $constantName 声明格式异常');
  }
  final body = dartSource.substring(openIndex + 1, closeIndex);
  final tokens = <String, String>{};
  for (final match in RegExp(r"'([^']*)'\s*:\s*'([^']*)'").allMatches(body)) {
    final key = match.group(1)!;
    if (tokens.containsKey(key)) {
      throw FormatException('$constantName 内令牌重复：$key');
    }
    tokens[key] = match.group(2)!;
  }
  return tokens;
}

/// 读工程侧令牌文件：解析基础表与身份色表各浅 / 深两个 map。
DartTokenTables parseTokenTables(String dartSource) => DartTokenTables(
  baseLight: parseMapLiteral(dartSource, 'appTokenLightValues'),
  baseDark: parseMapLiteral(dartSource, 'appTokenDarkValues'),
  identityLight: parseMapLiteral(dartSource, 'appTokenBatch9LightValues'),
  identityDark: parseMapLiteral(dartSource, 'appTokenBatch9DarkValues'),
);

/// 逐名逐值比较一张表（[label] 用于差异说明）。
///
/// 真源有、工程无 → `missing-in-tokens`；工程有、真源无 → `extra-in-tokens`；
/// 两边都有但值不同 → `value-mismatch`。返回新增的差异条数。
int compareTokenTables(
  String label,
  Map<String, String> doc,
  Map<String, String> tokens,
  List<Difference> differences,
) {
  final int before = differences.length;
  for (final String name in doc.keys) {
    if (!tokens.containsKey(name)) {
      differences.add(
        Difference(
          kind: 'missing-in-tokens',
          token: name,
          detail: '$label：真源有「$name」，工程令牌表缺失',
        ),
      );
    }
  }
  for (final String name in tokens.keys) {
    if (!doc.containsKey(name)) {
      differences.add(
        Difference(
          kind: 'extra-in-tokens',
          token: name,
          detail: '$label：工程令牌表多出「$name」，真源无此名',
        ),
      );
    }
  }
  for (final MapEntry<String, String> entry in doc.entries) {
    final String? actual = tokens[entry.key];
    if (actual == null) continue;
    if (actual != entry.value) {
      differences.add(
        Difference(
          kind: 'value-mismatch',
          token: entry.key,
          detail:
              '$label：「${entry.key}」真源「${entry.value}」，'
              '工程「$actual」',
        ),
      );
    }
  }
  return differences.length - before;
}

/// 执行核对：真源三张表 ↔ 工程侧四个 map。
///
/// 不抛异常；所有问题都以 [Difference] 返回。真源结构错误（缺小节 / 重名）
/// 在解析阶段（[parseDesignTokensDoc]）就已抛出，不会走到这里。计数可选参数
/// 默认锁定正式契约；小型单测可缩小期望行数，同时复用逐名逐值逻辑。
CheckResult checkTokenDoc(
  DesignTokensDoc doc,
  DartTokenTables dart, {
  int expectedBaseColors = kBaseColorCount,
  int expectedIdentityColors = kIdentityColorCount,
  int expectedNonColors = kNonColorCount,
  int expectedTotal = kAllTokenCount,
}) {
  final differences = <Difference>[];

  void expectCount(String what, int actual, int expected) {
    if (actual != expected) {
      differences.add(
        Difference(
          kind: 'count-mismatch',
          token: '',
          detail: '$what = $actual，契约期望 $expected',
        ),
      );
    }
  }

  // 1) 真源行数契约。
  expectCount('真源基础色行数', doc.baseColors.length, expectedBaseColors);
  expectCount('真源身份色行数', doc.identityColors.length, expectedIdentityColors);
  expectCount('真源非颜色行数', doc.nonColors.length, expectedNonColors);

  // 2) 基础表（38）逐名逐值。
  final Map<String, DesignTokenRow> base = doc.base;
  compareTokenTables(
    '浅色基础表',
    <String, String>{
      for (final DesignTokenRow r in base.values) r.name: r.light,
    },
    dart.baseLight,
    differences,
  );
  compareTokenTables(
    '深色基础表',
    <String, String>{
      for (final DesignTokenRow r in base.values) r.name: r.dark,
    },
    dart.baseDark,
    differences,
  );

  // 3) 身份色表（12）逐名逐值。
  compareTokenTables(
    '浅色身份色表',
    <String, String>{
      for (final DesignTokenRow r in doc.identityColors.values) r.name: r.light,
    },
    dart.identityLight,
    differences,
  );
  compareTokenTables(
    '深色身份色表',
    <String, String>{
      for (final DesignTokenRow r in doc.identityColors.values) r.name: r.dark,
    },
    dart.identityDark,
    differences,
  );

  // 4) 全量计数（两侧都必须恰为 50）。两张表串名（基础表里混进身份色名、
  //    或反之）已由上面的逐表比较以 missing / extra 报出，这里不重复。
  expectCount('真源全量令牌数', doc.all.length, expectedTotal);
  expectCount(
    '工程侧全量令牌数（浅色）',
    dart.baseLight.length + dart.identityLight.length,
    expectedTotal,
  );
  expectCount(
    '工程侧全量令牌数（深色）',
    dart.baseDark.length + dart.identityDark.length,
    expectedTotal,
  );

  return CheckResult(
    docCount: doc.all.length,
    dartCount: dart.baseLight.length + dart.identityLight.length,
    differences: differences,
  );
}

// ============================================================================
// CLI
// ============================================================================

Future<void> main(List<String> args) async {
  final bool asJson = args.contains('--json');
  try {
    final String repoRoot = _resolveRepoRoot();
    final File docFile = File('$repoRoot/$designTokensDocPath');
    final File dartFile = File('$repoRoot/cc_helper_app/$appTokensFilePath');
    if (!docFile.existsSync()) {
      throw StateError('找不到真源文档：${docFile.path}');
    }
    if (!dartFile.existsSync()) {
      throw StateError('找不到工程令牌文件：${dartFile.path}');
    }
    final DesignTokensDoc doc = parseDesignTokensDoc(
      docFile.readAsStringSync(),
    );
    final DartTokenTables dart = parseTokenTables(dartFile.readAsStringSync());
    final CheckResult result = checkTokenDoc(doc, dart);
    if (asJson) {
      stdout.writeln(_toJson(result, doc, dart));
    } else {
      _printReport(result, doc, dart);
    }
    exit(result.ok ? 0 : 1);
  } on Object catch (error) {
    stderr.writeln('令牌核对执行失败：$error');
    exit(2);
  }
}

/// 人读报告。
void _printReport(
  CheckResult result,
  DesignTokensDoc doc,
  DartTokenTables dart,
) {
  stdout.writeln(
    '令牌逐名逐值核对 · 真源 $designTokensDocPath ↔ cc_helper_app/$appTokensFilePath',
  );
  stdout.writeln(
    '  真源：基础色 ${doc.baseColors.length} ＋ 身份色 ${doc.identityColors.length} '
    '＋ 非颜色 ${doc.nonColors.length} ＝ ${doc.all.length} 项'
    '（$kBaseColorCount 基础色 ＋ $kIdentityColorCount 身份色 ＝ '
    '${kBaseColorCount + kIdentityColorCount} 个颜色令牌；$kNonColorCount 个非颜色令牌）',
  );
  stdout.writeln(
    '  工程：基础表 ${dart.baseLight.length}（appTokenLightValues / '
    'appTokenDarkValues ${dart.baseDark.length}）＋ 身份色表 '
    '${dart.identityLight.length}（appTokenBatch9*Values '
    '${dart.identityDark.length}）＝ ${dart.baseLight.length + dart.identityLight.length} 项',
  );
  if (result.ok) {
    stdout.writeln(
      '结果：✅ $kAllTokenCount 项 × light/dark = $kAllTokenCount×2 值逐名逐值全部一致',
    );
  } else {
    stdout.writeln('结果：❌ ${result.differences.length} 处差异');
    for (final Difference d in result.differences) {
      stdout.writeln('    $d');
    }
  }
}

/// 机器可读输出。
String _toJson(CheckResult result, DesignTokensDoc doc, DartTokenTables dart) {
  final Map<String, Object> json = <String, Object>{
    'sourceDoc': designTokensDocPath,
    'tokensFile': 'cc_helper_app/$appTokensFilePath',
    'docCounts': <String, int>{
      'baseColors': doc.baseColors.length,
      'identityColors': doc.identityColors.length,
      'nonColors': doc.nonColors.length,
      'all': doc.all.length,
    },
    'dartCounts': <String, int>{
      'baseLight': dart.baseLight.length,
      'baseDark': dart.baseDark.length,
      'identityLight': dart.identityLight.length,
      'identityDark': dart.identityDark.length,
    },
    'ok': result.ok,
    'differences': <Map<String, String>>[
      for (final Difference d in result.differences)
        <String, String>{'kind': d.kind, 'token': d.token, 'detail': d.detail},
    ],
  };
  return _encode(json);
}

/// 定位仓库根（脚本位于 `cc_helper_app/tool/` → 上两级即仓库根）。
String _resolveRepoRoot() {
  final String scriptDir = File.fromUri(Platform.script).parent.path;
  return Directory(scriptDir).parent.parent.path;
}

/// 极简 JSON 序列化（避免为脚本引入额外依赖）。
String _encode(Object? value) {
  if (value is Map) {
    final String entries = value.entries
        .map((MapEntry<Object?, Object?> e) => '"${e.key}":${_encode(e.value)}')
        .join(',');
    return '{$entries}';
  }
  if (value is List) {
    return '[${value.map(_encode).join(',')}]';
  }
  if (value is String) {
    return '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('\n', r'\n')}"';
  }
  return '$value';
}
