// ============================================================================
// token_value.dart —— 令牌源值串 → Flutter 类型的解析
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-4「主题令牌映射」
//       颜色→Color；渐变→LinearGradient；阴影→List<BoxShadow>（整串）；圆角→Radius
//
// 【为什么解析而不直接写常量】
//   源文档的令牌值是 **CSS 形态**（含 rgba()、linear-gradient()、带 px 的阴影整串）。
//   C-4 要求「阴影→List<BoxShadow>（整串）」——即整串匹配、不得拆分重组后
//   丢失精度（design-tokens §2.5：阴影令牌是整串，替换时必须整串匹配）。
//   故本文件只做**单向解析**：源串 → Flutter 类型，源串本身保持原样可逐名逐值核对。
//
// 【纯 Dart 纪律】
//   本文件属 tokens/ 层，只依赖 Flutter 的 painting/widgets 类型，
//   不含任何业务逻辑、不触存储与网络。
// ============================================================================

import 'package:flutter/painting.dart';

/// 解析单 hex 颜色值（形如 `#rrggbb`）→ [Color]（alpha=1）。
///
/// 源文档中颜色令牌一律是 6 位 hex（无 alpha 位）；大小写混用（纯白为大写）
/// 故统一按小写归一后解析。
/// ⚠️ 本文件**不得出现真实色值字面量**（裸色扫描守卫的判据），
///    示例一律用 `#rrggbb` 之类的**格式占位**书写。
Color parseHexColor(String raw) {
  final normalized = raw.trim().toLowerCase();
  if (!RegExp(r'^#[0-9a-f]{6}$').hasMatch(normalized)) {
    throw FormatException('不是合法的 6 位 hex 颜色值', raw);
  }
  final value = int.parse(normalized.substring(1), radix: 16);
  return Color(0xFF000000 | value);
}

/// 解析 rgba 遮罩值（如 `rgba(41,37,31,.35)`）→ [Color]。
///
/// 源文档的 alpha 写法为省略前导零的 `.35`（CSS 合法）；此处统一转 double。
Color parseRgbaColor(String raw) {
  final match = RegExp(
    r'^rgba\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\.?\d+)\s*\)$',
  ).firstMatch(raw.trim());
  if (match == null) {
    throw FormatException('不是合法的 rgba() 颜色值', raw);
  }
  final r = int.parse(match.group(1)!);
  final g = int.parse(match.group(2)!);
  final b = int.parse(match.group(3)!);
  final a = double.parse(match.group(4)!);
  if (r > 255 || g > 255 || b > 255 || a < 0 || a > 1) {
    throw FormatException('rgba() 分量越界', raw);
  }
  return Color.fromRGBO(r, g, b, a);
}

/// 解析 px 尺寸值（如 `8px` / `999px`）→ double。
double parsePixel(String raw) {
  final match = RegExp(r'^(\d+(?:\.\d+)?)px$').firstMatch(raw.trim());
  if (match == null) {
    throw FormatException('不是合法的 px 尺寸值', raw);
  }
  return double.parse(match.group(1)!);
}

/// 解析渐变令牌值 → [LinearGradient]。
///
/// 源文档的渐变形态有两种：
///   - `linear-gradient(180deg,<color> 0%,<color> 100%)`（带角度 + 显式停靠点）
///   - `linear-gradient(135deg,<color>,<color>)`（带角度 + 仅两端色）
///
/// ⚠️ 示例中的 `<color>` 是**格式占位**，不是真实色值——本文件受裸色扫描守卫约束。
///
/// 角度映射到 Flutter 的 [Alignment]：
///   - 180deg → 上→下（`Alignment.topCenter` → `Alignment.bottomCenter`）
///   - 135deg → 左上→右下（`Alignment.topLeft` → `Alignment.bottomRight`）
/// ⚠️ 源文档约束（B.0 约束 2/3）：两端实色、无中间透明 → 停靠点仅 0.0 / 1.0。
LinearGradient parseLinearGradient(String raw) {
  final match = RegExp(
    r'^linear-gradient\(\s*(\d+)deg\s*,\s*(.+)\s*\)$',
  ).firstMatch(raw.trim());
  if (match == null) {
    throw FormatException('不是合法的 linear-gradient() 值', raw);
  }
  final degrees = int.parse(match.group(1)!);
  final stops = _parseGradientStops(match.group(2)!);
  if (stops.length < 2) {
    throw FormatException('linear-gradient() 至少需要两个色标', raw);
  }
  final alignments = _gradientAlignments(degrees);
  return LinearGradient(
    begin: alignments.$1,
    end: alignments.$2,
    colors: List<Color>.unmodifiable(stops.map((stop) => stop.$1)),
    stops: List<double>.unmodifiable(stops.map((stop) => stop.$2)),
  );
}

/// 解析渐变中的色标列表（`#rrggbb [pos%]` 形式，位置可省略）。
List<(Color, double)> _parseGradientStops(String body) {
  final parts = body.split(',');
  final result = <(Color, double)>[];
  for (var i = 0; i < parts.length; i++) {
    final part = parts[i].trim();
    if (part.isEmpty) continue;
    final pieces = part.split(RegExp(r'\s+'));
    final color = parseHexColor(pieces.first);
    final position = pieces.length > 1
        ? double.parse(pieces[1].replaceAll('%', '')) / 100
        : (result.isEmpty ? 0.0 : 1.0);
    result.add((color, position));
  }
  return result;
}

/// 角度 → (begin, end) 对齐。
(Alignment, Alignment) _gradientAlignments(int degrees) {
  switch (degrees) {
    case 0:
      return (Alignment.bottomCenter, Alignment.topCenter);
    case 90:
      return (Alignment.centerLeft, Alignment.centerRight);
    case 180:
      return (Alignment.topCenter, Alignment.bottomCenter);
    case 270:
      return (Alignment.centerRight, Alignment.centerLeft);
    case 45:
      return (Alignment.bottomLeft, Alignment.topRight);
    case 135:
      return (Alignment.topLeft, Alignment.bottomRight);
    default:
      throw FormatException('不支持的渐变角度', '$degrees deg');
  }
}

/// 解析阴影令牌整串 → [List<BoxShadow>]。
///
/// 源文档的阴影形态：`0 1px 2px rgba(63,48,36,.05)`
///   = [offsetX] [offsetY] [blurRadius] [rgba 颜色]
///   （本项目 8 个阴影令牌均为「x=0、y=位移、blur=模糊、无 spread」的形态；
///     若后续出现带 spread 或 inset 的形态，本解析器会显式报错而非静默丢字段。）
List<BoxShadow> parseShadowToken(String raw) {
  final match = RegExp(
    r'^(\S+)\s+(\S+)\s+(\S+)\s+(rgba\(.*\))$',
  ).firstMatch(raw.trim());
  if (match == null) {
    throw FormatException('不是合法的阴影整串（期望 4 段）', raw);
  }
  final dx = _length(match.group(1)!);
  final dy = _length(match.group(2)!);
  final blur = _length(match.group(3)!);
  final color = parseRgbaColor(match.group(4)!);
  return <BoxShadow>[
    BoxShadow(
      color: color,
      offset: Offset(dx, dy),
      blurRadius: blur,
    ),
  ];
}

/// 长度分量 → double（`0` 视作 0px；其余必须带 px）。
double _length(String raw) {
  final trimmed = raw.trim();
  if (trimmed == '0') return 0;
  return parsePixel(trimmed);
}
