// ============================================================================
// tool/design_tokens_source.dart —— Android 唯一设计真源的解析器
// ----------------------------------------------------------------------------
// 依据：docs/android/design/android-design-tokens.md「机器可解析表」口径（§0.2）
//
// 【为什么单独成文件】
//   `tool/check_tokens.dart`（逐名逐值核对）与 `tool/check_contrast.dart`
//   （对比度 / 色差守卫）都必须**只从唯一真源读值**。解析逻辑若各写一份，
//   两份就会漂移；抽成一个纯 Dart 库（零 dart:io、零 Flutter 依赖）后，
//   `dart run` 与 `flutter test` 都能直接导入。
//
// 【解析口径】（与真源 §0.2 逐字一致）
//   真源有三张表，每张表位于一个二级标题（`## N. …`）之下：
//     · 基础色表   —— 标题含「基础色」   → 55 行
//     · 身份色表   —— 标题含「身份色」   → 4 行
//     · 非颜色表   —— 标题含「非颜色」   → 18 行
//   行格式：`| \`令牌名\` | \`浅色值\` | \`深色值\` | 语义 | 用途 | 来源 |`
//   前三格必须用反引号包住；值内不得出现反引号与竖线。
//
//   「基础表」= 基础色 ∪ 非颜色（73，对应 app_tokens.dart 的
//   `appTokenLightValues` / `appTokenDarkValues`）；
//   「全量」= 基础色 ∪ 身份色 ∪ 非颜色（77）。
//
// 本文件只做解析与分表，不做任何判定；判定在 check_tokens / check_contrast。
// ============================================================================

/// 真源表里的一行：令牌名 + 浅色值 + 深色值。
class DesignTokenRow {
  /// 构造一行令牌。
  const DesignTokenRow({
    required this.name,
    required this.light,
    required this.dark,
    required this.line,
  });

  /// 令牌名（不含 `--` 前缀，例：`bg`、`surface-sunken`、`r-xl`）。
  final String name;

  /// 浅色值（源串，例：`#FBFCFE`、`28px`、`rgba(16,24,40,.35)`）。
  final String light;

  /// 深色值（源串）。
  final String dark;

  /// 在真源文档里的行号（1 起；报错定位用）。
  final int line;
}

/// 解析后的真源文档（三张表）。
class DesignTokensDoc {
  /// 构造真源文档。
  const DesignTokensDoc({
    required this.baseColors,
    required this.identityColors,
    required this.nonColors,
  });

  /// 基础色表（55 行）。
  final Map<String, DesignTokenRow> baseColors;

  /// 身份色表（4 行）。
  final Map<String, DesignTokenRow> identityColors;

  /// 非颜色表（18 行）。
  final Map<String, DesignTokenRow> nonColors;

  /// 基础表 = 基础色 ∪ 非颜色（73）——与 `appToken*Values` 两张 Dart 表对应。
  Map<String, DesignTokenRow> get base => <String, DesignTokenRow>{
    ...baseColors,
    ...nonColors,
  };

  /// 全量 = 基础色 ∪ 身份色 ∪ 非颜色（77）。
  Map<String, DesignTokenRow> get all => <String, DesignTokenRow>{
    ...baseColors,
    ...identityColors,
    ...nonColors,
  };

  /// 全量浅色值表（令牌名 → 源串）。
  Map<String, String> get light => <String, String>{
    for (final DesignTokenRow row in all.values) row.name: row.light,
  };

  /// 全量深色值表（令牌名 → 源串）。
  Map<String, String> get dark => <String, String>{
    for (final DesignTokenRow row in all.values) row.name: row.dark,
  };
}

/// 一行令牌：`| \`name\` | \`light\` | \`dark\` | …`。
final RegExp _rowPattern = RegExp(
  r'^\|\s*`([a-z0-9-]+)`\s*\|\s*`([^`|]*)`\s*\|\s*`([^`|]*)`\s*\|',
);

/// 表头行：`| 令牌 | 浅色 | 深色 | …`。
final RegExp _headerPattern = RegExp(r'^\|\s*令牌\s*\|\s*浅色\s*\|\s*深色\s*\|');

/// 表头下的分隔行：`| --- | --- | --- | …`。
final RegExp _separatorPattern = RegExp(r'^\|\s*-{3,}');

/// 二级标题行。
final RegExp _h2Pattern = RegExp(r'^## ', multiLine: true);

/// 小节在原文档里的起止偏移（左闭右开）。
typedef _Span = ({int start, int end});

/// 取出标题含 [keyword] 的第一个二级小节的范围（到下一个二级标题为止）。
_Span _sectionSpan(String markdown, String keyword) {
  for (final RegExpMatch match in _h2Pattern.allMatches(markdown)) {
    final int headingEnd = _lineEnd(markdown, match.start);
    if (!markdown.substring(match.start, headingEnd).contains(keyword))
      continue;
    // 下一行以「## 」开头的位置 = 本小节结束。
    int next = markdown.indexOf('\n## ', headingEnd);
    if (next < 0) return (start: headingEnd, end: markdown.length);
    next += 1;
    return (start: headingEnd, end: next);
  }
  throw FormatException('真源文档缺少标题含「$keyword」的二级小节');
}

/// 从 [from] 所在行起，返回该行之后的偏移（含换行；无换行则返回文末）。
int _lineEnd(String markdown, int from) {
  final int index = markdown.indexOf('\n', from);
  return index < 0 ? markdown.length : index + 1;
}

/// 偏移 [offset] 对应的行号（1 起）。
int _lineNumberAt(String markdown, int offset) =>
    '\n'.allMatches(markdown.substring(0, offset)).length + 1;

/// 解析一个小节里的第一张表。
Map<String, DesignTokenRow> _parseSection(String markdown, String keyword) {
  final _Span span = _sectionSpan(markdown, keyword);
  final List<String> lines = markdown
      .substring(span.start, span.end)
      .split('\n');
  // 小节正文首行（lines[0]）在原文档里的行号。
  final int firstLineNumber = _lineNumberAt(markdown, span.start);
  for (var i = 0; i < lines.length; i++) {
    if (!_headerPattern.hasMatch(lines[i])) continue;
    if (i + 1 >= lines.length || !_separatorPattern.hasMatch(lines[i + 1])) {
      throw FormatException('「$keyword」表头之后缺少分隔行');
    }
    final Map<String, DesignTokenRow> rows = <String, DesignTokenRow>{};
    for (var j = i + 2; j < lines.length; j++) {
      final String line = lines[j];
      if (!line.startsWith('|')) break;
      final int lineNumber = firstLineNumber + j;
      final RegExpMatch? match = _rowPattern.firstMatch(line);
      if (match == null) {
        throw FormatException('「$keyword」表第 $lineNumber 行不是令牌行：${line.trim()}');
      }
      final String name = match.group(1)!;
      if (rows.containsKey(name)) {
        throw FormatException('「$keyword」表内令牌重复：$name（第 $lineNumber 行）');
      }
      rows[name] = DesignTokenRow(
        name: name,
        light: match.group(2)!.trim(),
        dark: match.group(3)!.trim(),
        line: lineNumber,
      );
    }
    return rows;
  }
  throw FormatException('「$keyword」小节缺少表头为「令牌 | 浅色 | 深色」的表');
}

/// 解析真源文档 [markdown]；结构不符抛 [FormatException]。
///
/// 三张表按标题关键字定位（见文件头「解析口径」）。以下情形都视为真源错误：
/// 缺小节 / 缺表头 / 缺分隔行 / 表内有非令牌行 / 令牌名为空 /
/// 同表内重名 / 跨表重名。
DesignTokensDoc parseDesignTokensDoc(String markdown) {
  final DesignTokensDoc doc = DesignTokensDoc(
    baseColors: _parseSection(markdown, '基础色'),
    identityColors: _parseSection(markdown, '身份色'),
    nonColors: _parseSection(markdown, '非颜色'),
  );
  // 跨表重名：`all` 是 map 合并、会吞掉重名，所以必须逐表核对。
  final Set<String> seen = <String>{};
  final List<Map<String, DesignTokenRow>> tables =
      <Map<String, DesignTokenRow>>[
        doc.baseColors,
        doc.identityColors,
        doc.nonColors,
      ];
  for (final Map<String, DesignTokenRow> table in tables) {
    for (final String name in table.keys) {
      if (!seen.add(name)) {
        throw FormatException('真源文档跨表重复令牌：$name');
      }
    }
  }
  return doc;
}
