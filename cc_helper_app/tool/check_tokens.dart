// ============================================================================
// tool/check_tokens.dart —— 令牌逐名逐值对源文档核对
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4「lint 与测试基建」
//       + §3 C-4（单源纪律：工程侧以**校验脚本对源文档核对**保证一致）
//
// 【核对口径】
//   源文档：docs/requirements/project/prototypes/design-tokens.md
//     · 浅色 71 值 = §2.1「原型端 :root{}」
//     · 深色 71 值 = 附录 B.2「Android 深色令牌集」
//   工程侧：lib/tokens/app_tokens.dart 的 `appTokenLightValues` / `appTokenDarkValues`
//   核对项：**71 个令牌名 + 71×2 个值，逐名逐值**（名称集合 + 每个值）。
//
// 【本批状态】
//   批 0 的目标之一是「校验脚本输出 71×2 一致」。本脚本实现完整核对逻辑；
//   批 0 跑通的是**骨架态基线**（app_tokens.dart 骨架已立、值表已机械抽取），
//   令牌**任何变更**后必须重跑本脚本（§1.4「批 0 与每次令牌变更时跑」）。
//
// 【用法】
//   dart run tool/check_tokens.dart            # 人读输出
//   dart run tool/check_tokens.dart --json     # 机器可读输出
//
// 退出码：0 = 全部一致；1 = 存在差异；2 = 执行错误。
// ============================================================================

import 'dart:io';

/// 源文档相对仓库根的路径。
const String _sourceDocPath = 'docs/requirements/project/prototypes/design-tokens.md';

/// 工程令牌文件相对工程根的路径。
const String _tokensFilePath = 'lib/tokens/app_tokens.dart';

/// 令牌总数（53 色 + 2 遮罩 + 2 渐变 + 8 阴影 + 6 圆角）。
const int _expectedTokenCount = 71;

/// 一处差异。
class Difference {
  /// 构造差异记录。
  const Difference({
    required this.kind,
    required this.token,
    required this.detail,
  });

  /// 差异类型：`missing-in-tokens` / `extra-in-tokens` / `value-mismatch` /
  /// `count-mismatch` / `doc-missing`。
  final String kind;

  /// 涉及的令牌名（count 类差异为空串）。
  final String token;

  /// 差异详情。
  final String detail;
}

/// 核对结果。
class CheckResult {
  /// 构造核对结果。
  const CheckResult({
    required this.lightTokenCount,
    required this.darkTokenCount,
    required this.differences,
  });

  /// 工程侧浅色令牌数。
  final int lightTokenCount;

  /// 工程侧深色令牌数。
  final int darkTokenCount;

  /// 全部差异。
  final List<Difference> differences;

  /// 是否全部一致。
  bool get ok => differences.isEmpty;
}

/// 读源文档：浅色（§2.1）与深色（附录 B.2）。
///
/// 返回 `(light, dark)` 两个「令牌名 → 值」表；解析失败抛 [FormatException]。
(Map<String, String>, Map<String, String>) parseSourceDoc(String markdown) {
  final light = _parseLightSection(markdown);
  final dark = _parseDarkSection(markdown);
  return (light, dark);
}

/// 解析 §2.1「原型端 :root{}」的 CSS 块。
Map<String, String> _parseLightSection(String markdown) {
  final sectionIndex = markdown.indexOf('### 2.1 原型端');
  if (sectionIndex < 0) {
    throw FormatException('源文档缺少「### 2.1 原型端」小节');
  }
  final fenceIndex = markdown.indexOf('```css', sectionIndex);
  if (fenceIndex < 0) {
    throw FormatException('源文档 §2.1 缺少 css 代码块');
  }
  final bodyStart = fenceIndex + '```css'.length;
  final bodyEnd = markdown.indexOf('```', bodyStart);
  if (bodyEnd < 0) {
    throw FormatException('源文档 §2.1 的 css 代码块未闭合');
  }
  final css = markdown.substring(bodyStart, bodyEnd);
  final tokens = <String, String>{};
  for (final match in RegExp(r'--([a-z0-9-]+)\s*:\s*([^;]+);').allMatches(css)) {
    tokens[match.group(1)!] = match.group(2)!.trim();
  }
  return tokens;
}

/// 解析附录 B.2 的暗色值表。
Map<String, String> _parseDarkSection(String markdown) {
  final sectionIndex = markdown.indexOf('### B.2 71 个令牌的暗色值集');
  if (sectionIndex < 0) {
    throw FormatException('源文档缺少「### B.2 71 个令牌的暗色值集」小节');
  }
  final table = markdown.substring(sectionIndex);
  final rowPattern = RegExp(
    r'^\|\s*`--([a-z0-9-]+)`\s*\|\s*`([^`]*)`\s*\|\s*`([^`]*)`\s*\|',
    multiLine: true,
  );
  final tokens = <String, String>{};
  for (final match in rowPattern.allMatches(table)) {
    tokens[match.group(1)!] = match.group(3)!.trim();
  }
  return tokens;
}

/// 读工程侧令牌文件：解析 `appTokenLightValues` / `appTokenDarkValues` 两个 map。
(Map<String, String>, Map<String, String>) parseTokensFile(String dartSource) {
  return (
    _parseMapLiteral(dartSource, 'appTokenLightValues'),
    _parseMapLiteral(dartSource, 'appTokenDarkValues'),
  );
}

/// 从 Dart 源码里抽出某个 map 常量的字面量内容。
Map<String, String> _parseMapLiteral(String dartSource, String constantName) {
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
    tokens[match.group(1)!] = match.group(2)!;
  }
  return tokens;
}

/// 执行核对。
CheckResult checkTokens({
  required Map<String, String> docLight,
  required Map<String, String> docDark,
  required Map<String, String> tokensLight,
  required Map<String, String> tokensDark,
}) {
  final differences = <Difference>[];

  void compareSet(
    String label,
    Map<String, String> doc,
    Map<String, String> tokens,
  ) {
    for (final name in doc.keys) {
      if (!tokens.containsKey(name)) {
        differences.add(
          Difference(
            kind: 'missing-in-tokens',
            token: name,
            detail: '$label：源文档有「--$name」，工程令牌表缺失',
          ),
        );
      }
    }
    for (final name in tokens.keys) {
      if (!doc.containsKey(name)) {
        differences.add(
          Difference(
            kind: 'extra-in-tokens',
            token: name,
            detail: '$label：工程令牌表多出「--$name」，源文档无此名',
          ),
        );
      }
    }
    for (final entry in doc.entries) {
      final actual = tokens[entry.key];
      if (actual == null) continue;
      if (actual != entry.value) {
        differences.add(
          Difference(
            kind: 'value-mismatch',
            token: entry.key,
            detail: '$label：--${entry.key} 期望「${entry.value}」，实际「$actual」',
          ),
        );
      }
    }
  }

  compareSet('浅色', docLight, tokensLight);
  compareSet('深色', docDark, tokensDark);

  if (docLight.length != _expectedTokenCount) {
    differences.add(
      Difference(
        kind: 'count-mismatch',
        token: '',
        detail: '源文档浅色令牌数 = ${docLight.length}，期望 $_expectedTokenCount',
      ),
    );
  }
  if (docDark.length != _expectedTokenCount) {
    differences.add(
      Difference(
        kind: 'count-mismatch',
        token: '',
        detail: '源文档深色令牌数 = ${docDark.length}，期望 $_expectedTokenCount',
      ),
    );
  }
  if (tokensLight.length != _expectedTokenCount) {
    differences.add(
      Difference(
        kind: 'count-mismatch',
        token: '',
        detail: '工程浅色令牌数 = ${tokensLight.length}，期望 $_expectedTokenCount',
      ),
    );
  }
  if (tokensDark.length != _expectedTokenCount) {
    differences.add(
      Difference(
        kind: 'count-mismatch',
        token: '',
        detail: '工程深色令牌数 = ${tokensDark.length}，期望 $_expectedTokenCount',
      ),
    );
  }

  return CheckResult(
    lightTokenCount: tokensLight.length,
    darkTokenCount: tokensDark.length,
    differences: differences,
  );
}

Future<void> main(List<String> args) async {
  final asJson = args.contains('--json');
  final repoRoot = _resolveRepoRoot();
  try {
    final docFile = File('$repoRoot/$_sourceDocPath');
    if (!docFile.existsSync()) {
      throw StateError('找不到源文档：${docFile.path}');
    }
    final tokensFile = File('$repoRoot/cc_helper_app/$_tokensFilePath');
    if (!tokensFile.existsSync()) {
      throw StateError('找不到令牌文件：${tokensFile.path}');
    }

    final (docLight, docDark) = parseSourceDoc(docFile.readAsStringSync());
    final (tokensLight, tokensDark) = parseTokensFile(tokensFile.readAsStringSync());
    final result = checkTokens(
      docLight: docLight,
      docDark: docDark,
      tokensLight: tokensLight,
      tokensDark: tokensDark,
    );

    if (asJson) {
      stdout.writeln(
        _toJson(<String, Object>{
          'sourceDoc': _sourceDocPath,
          'tokensFile': 'cc_helper_app/$_tokensFilePath',
          'lightTokenCount': result.lightTokenCount,
          'darkTokenCount': result.darkTokenCount,
          'differenceCount': result.differences.length,
          'differences': result.differences
              .map(
                (d) => <String, Object>{
                  'kind': d.kind,
                  'token': d.token,
                  'detail': d.detail,
                },
              )
              .toList(),
        }),
      );
    } else {
      stdout.writeln('令牌核对 · 源文档 $_sourceDocPath');
      stdout.writeln('  源文档：浅色 ${docLight.length} 项 / 深色 ${docDark.length} 项');
      stdout.writeln('  工程侧：浅色 ${result.lightTokenCount} 项 / 深色 ${result.darkTokenCount} 项');
      if (result.ok) {
        stdout.writeln('  结果：✅ 71×2 = 142 项逐名逐值一致');
      } else {
        stdout.writeln('  结果：❌ ${result.differences.length} 处差异');
        for (final d in result.differences) {
          stdout.writeln('    [${d.kind}] ${d.detail}');
        }
      }
    }
    exit(result.ok ? 0 : 1);
  } on Object catch (error) {
    stderr.writeln('令牌核对执行失败：$error');
    exit(2);
  }
}

/// 定位仓库根（脚本位于 `cc_helper_app/tool/` → 上两级即仓库根）。
String _resolveRepoRoot() {
  final scriptDir = File.fromUri(Platform.script).parent.path;
  return Directory(scriptDir).parent.parent.path;
}

/// 极简 JSON 序列化（避免为脚本引入额外依赖）。
String _toJson(Object? value) {
  if (value == null) return 'null';
  if (value is String) {
    return '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
  }
  if (value is num || value is bool) return '$value';
  if (value is List) return '[${value.map(_toJson).join(',')}]';
  if (value is Map) {
    final entries = value.entries.map((e) => '"${e.key}":${_toJson(e.value)}').join(',');
    return '{$entries}';
  }
  return '"${value.toString()}"';
}
