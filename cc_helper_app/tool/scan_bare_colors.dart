// ============================================================================
// tool/scan_bare_colors.dart —— 裸色值扫描守卫
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4「lint 与测试基建」
//       （**关键守卫**：裸色值扫描脚本，批 0 建）
//
// 【规则】（§1.4 原文口径）
//   扫描 `lib/` 内的**十六进制色值字面量**；
//   白名单**仅** `tokens/app_tokens.dart`（生成产物）与
//   **深底纯白字 `#FFFFFF` 豁免**（design-spec §1.1 / J 纪律 / V22）。
//
// 【为什么需要它】
//   analyzer 能表达「不要用 Colors.red」这类**符号**约束，表达不了
//   「色值必须来自令牌表」这一**值域**约束 → 用脚本守。
//   这是小程序端「两端逐名逐值对账」闸门在 Android 的等价守卫（§1.4）。
//
// 【扫描口径】
//   · 命中 `#RRGGBB` / `#RRGGBBAA` 形式的十六进制色值字面量；
//   · **不**命中 `#RRGGBB` 出现在注释里的情形？——**会命中**：
//     注释里写色值同样会诱发"就地抄值"的坏习惯，故注释内命中同样计入违规。
//     （白名单文件 `tokens/app_tokens.dart` 的注释与值表均在白名单内。）
//   · `#FFFFFF`（大小写不敏感）→ 豁免（深底纯白字，V22）。
//   · 方向 B 起新增第二种形态：Dart 构造 `Color(0xAARRGGBB)`（精确到括号闭合，
//     免得「写成 0x 字面量」绕过 `#` 形态的扫描）；`Color(0xFFFFFFFF)` 同样豁免。
//     `Color(0xFF000000 | value)`（token_value.dart 的解析式）**不命中**——
//     括号内不止一个字面量。
//
// 【用法】
//   dart run tool/scan_bare_colors.dart          # 扫描 lib/
//   dart run tool/scan_bare_colors.dart --json   # 机器可读输出
//
// 退出码：0 = 无违规；1 = 有违规；2 = 执行错误。
// ============================================================================

import 'dart:io';

/// 十六进制色值字面量（`#RGB` / `#RGBA` / `#RRGGBB` / `#RRGGBBAA`）。
///
/// ⚠️ **批 10 · C12-2（误报复绿）**：3 位 / 4 位简写**必须含至少一个 `a`–`f`
///   字母**才算色值——CSS 的 `#RGB` / `#RGBA` 简写虽允许纯数字（如 `#123`），
///   但本仓里「3 位纯数字」几乎都是 issue 号 / 计数（`workmanager #738`、
///   `#123`），不是颜色。旧正则一并命中 → `todo_alarm_bridge.dart` 注释里的
///   `#738` 把守卫打成红态，守卫随后被静默移出交付门表（批 9 交付门缺守卫行
///   的直接成因）。
///   · 6 位 / 8 位**不变**（完整色值纯数字也是合法颜色，如 `#FFFFFF`）；
///   · 3 位 / 4 位要求至少一个 `[a-fA-F]` → `#fff` / `#0a0` / `#F0F8` 照扫，
///     `#738` / `#123` / `#0000` 不再误报。
final RegExp hexColorPattern = RegExp(
  r'#(?:[0-9a-fA-F]{8}'
  r'|[0-9a-fA-F]{6}'
  r'|(?=[0-9a-fA-F]{0,3}[a-fA-F])[0-9a-fA-F]{4}'
  r'|(?=[0-9a-fA-F]{0,2}[a-fA-F])[0-9a-fA-F]{3})\b',
);

/// Dart 构造形态的字面色值：`Color(0xAARRGGBB)`（括号内只有这一个字面量）。
///
/// `\bColor\(` 同时命中 `const Color(...)` 与省略 `const` 的 `Color(...)`、
/// `ui.Color(...)`；`Color.fromRGBO(` / `Color.fromARGB(` 不命中（括号内不是
/// 单个 0x 字面量）。
final RegExp dartColorPattern = RegExp(r'\bColor\(\s*0x[0-9A-Fa-f]{8}\s*\)');

/// 白名单路径（令牌唯一载体，§1.4）。
const List<String> _whitelistPaths = <String>['lib/tokens/app_tokens.dart'];

/// 深底纯白字豁免值（V22）：`#FFFFFF` 与 `Color(0xFFFFFFFF)` 两种形态。
final Set<String> _exemptHexDigits = <String>{'ffffff', 'ffffffff'};

/// 一条违规记录。
class Violation {
  /// 构造违规记录。
  const Violation({
    required this.file,
    required this.line,
    required this.column,
    required this.text,
    required this.value,
    required this.kind,
  });

  /// 相对工程根的文件路径。
  final String file;

  /// 行号（1 起）。
  final int line;

  /// 列号（1 起）。
  final int column;

  /// 命中处的原始文本片段。
  final String text;

  /// 命中的色值（`#` 形态给原串；`Color(0xAARRGGBB)` 给 `#RRGGBB`，去掉 alpha 位）。
  final String value;

  /// 命中形态：`hex`（`#RRGGBB` 字面量）/ `dart-color`（`Color(0xAARRGGBB)`）。
  final String kind;
}

/// 扫描 [root] 下的 `lib/` 目录，返回全部违规。
List<Violation> scanBareColors(String root) {
  final libDir = Directory('$root/lib');
  if (!libDir.existsSync()) {
    throw StateError('找不到 lib/ 目录：${libDir.path}');
  }
  final violations = <Violation>[];
  for (final file in libDir.listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;
    final relative = _relativePath(root, file.path);
    if (_whitelistPaths.contains(relative)) continue;
    violations.addAll(
      scanBareColorsInSource(relative, file.readAsStringSync()),
    );
  }
  violations.sort((a, b) {
    final byFile = a.file.compareTo(b.file);
    return byFile != 0 ? byFile : a.line.compareTo(b.line);
  });
  return violations;
}

/// 扫描单个文件内容（不含白名单判断；供 CLI 与单测共用同一份实现）。
///
/// [relativePath] 只用于回填违规位置。
List<Violation> scanBareColorsInSource(String relativePath, String content) {
  final violations = <Violation>[];
  final lines = content.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    for (final match in hexColorPattern.allMatches(line)) {
      final value = match.group(0)!;
      if (_exemptHexDigits.contains(value.substring(1).toLowerCase())) continue;
      violations.add(
        Violation(
          file: relativePath,
          line: i + 1,
          column: match.start + 1,
          text: line.trim(),
          value: value,
          kind: 'hex',
        ),
      );
    }
    for (final match in dartColorPattern.allMatches(line)) {
      final digits = match
          .group(0)!
          .substring('Color('.length)
          .replaceAll(RegExp(r'[\s)]'), '');
      // digits = 0xAARRGGBB；纯白（alpha 位 ff、rgb 全 f）豁免。
      if (_exemptHexDigits.contains(digits.substring(2).toLowerCase()))
        continue;
      violations.add(
        Violation(
          file: relativePath,
          line: i + 1,
          column: match.start + 1,
          text: line.trim(),
          value: '#${digits.substring(4)}',
          kind: 'dart-color',
        ),
      );
    }
  }
  return violations;
}

/// 计算相对工程根的路径（统一用 `/` 分隔）。
String _relativePath(String root, String path) {
  final normalizedRoot = root.endsWith('/') ? root : '$root/';
  final normalized = path.startsWith(normalizedRoot)
      ? path.substring(normalizedRoot.length)
      : path;
  return normalized.replaceAll(Platform.pathSeparator, '/');
}

Future<void> main(List<String> args) async {
  final asJson = args.contains('--json');
  final root = _resolveProjectRoot();
  try {
    final violations = scanBareColors(root);
    if (asJson) {
      final payload = <String, Object>{
        'scannedRoot': root,
        'violationCount': violations.length,
        'violations': violations
            .map(
              (v) => <String, Object>{
                'file': v.file,
                'line': v.line,
                'column': v.column,
                'kind': v.kind,
                'value': v.value,
                'text': v.text,
              },
            )
            .toList(),
      };
      stdout.writeln(_toJson(payload));
    } else {
      stdout.writeln('裸色值扫描 · 根目录 $root/lib');
      stdout.writeln(
        '白名单：${_whitelistPaths.join(', ')}；'
        '豁免值：#FFFFFF 与 Color(0xFFFFFFFF)（深底纯白字，V22）；'
        '形态：#RRGGBB / #AARRGGBB 字面量 ＋ Color(0xAARRGGBB) 构造',
      );
      if (violations.isEmpty) {
        stdout.writeln('结果：✅ 0 违规（lib/ 内无令牌表外的裸色值字面量）');
      } else {
        stdout.writeln('结果：❌ ${violations.length} 条违规');
        for (final v in violations) {
          stdout.writeln(
            '  ${v.file}:${v.line}:${v.column}  [${v.kind}] ${v.value}  |  ${v.text}',
          );
        }
      }
    }
    exit(violations.isEmpty ? 0 : 1);
  } on Object catch (error) {
    stderr.writeln('裸色值扫描执行失败：$error');
    exit(2);
  }
}

/// 定位工程根（脚本所在包的根 = 本文件的上一级）。
String _resolveProjectRoot() {
  final scriptDir = File.fromUri(Platform.script).parent.path;
  return Directory(scriptDir).parent.path;
}

/// 极简 JSON 序列化（避免为脚本引入额外依赖）。
String _toJson(Object? value) {
  if (value == null) return 'null';
  if (value is String)
    return '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
  if (value is num || value is bool) return '$value';
  if (value is List) {
    return '[${value.map(_toJson).join(',')}]';
  }
  if (value is Map) {
    final entries = value.entries
        .map((e) => '"${e.key}":${_toJson(e.value)}')
        .join(',');
    return '{$entries}';
  }
  return '"${value.toString()}"';
}
