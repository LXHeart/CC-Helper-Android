// ============================================================================
// tool/check_contrast.dart —— 对比度与色差守卫（只从 Android 唯一设计真源读值）
// ----------------------------------------------------------------------------
// 依据：docs/android/design/android-design-tokens.md §5「语义不变量、组件例外与计算样本」
//       + docs/design/redesign-2026-11-30/proposal-b.md §3.3（口径来源，只读）
//
// 【读值】
//   颜色只从 docs/android/design/android-design-tokens.md 读（经 design_tokens_source.dart
//   解析），不读 app_tokens.dart、不内置任何色值常量。工程值与真源的一致性
//   由 tool/check_tokens.dart 保证，两条守卫合起来闭环。
//
// 【判定逻辑】
//   色彩数学与规则判定都是**纯函数**：
//     · relativeLuminance / contrastRatio —— WCAG 2.x §7.3 / 1.4.3
//     · ciede2000                             —— Sharma 2005
//     · okLabDistance                         —— 真源附录 A 口径（标准矩阵）
//     · evaluateContrast                       —— 全部规则，返回逐项判定
//   `flutter test` 通过相对路径直接 import 本文件（test/tool/…），
//   所以「不达标输入会被判失败」有单测证明，不靠脚本的退出码自证；
//   纯函数 `contrastGuardExitCode` 也供单测验证普通失败与 pending 阻断码。
//
// 【用法】
//   dart run tool/check_contrast.dart            # 人读报告
//   dart run tool/check_contrast.dart --json     # 机器可读输出
//
// 退出码：0 = 全部判定项达标且无未解决阻断；1 = 判定失败或用户批准但仍阻断的项；2 = 执行错误。
// 「不判定项」（组件例外 / 计算样本）只列出，不影响退出码。
// 待裁决组合（见 [kPendingRulingPairs]）单列、不计普通 PASS / FAIL；
// 若尚未达到门槛，则阻断并令 CLI 退出码为 1。
// AD-043 已批准并实施 C9 两项身份色候选 B；当前清单为空。
// ============================================================================

import 'dart:math' as math;
import 'dart:io';

import 'design_tokens_source.dart';

// ============================================================================
// 一、色彩数学（纯函数）
// ============================================================================

/// `#RRGGBB` → (r, g, b)；不是 6 位 hex 抛 [FormatException]。
({int r, int g, int b}) hexToRgb(String hex) {
  final String s = hex.trim();
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(s)) {
    throw FormatException('不是 #RRGGBB 色值：$hex');
  }
  return (
    r: int.parse(s.substring(1, 3), radix: 16),
    g: int.parse(s.substring(3, 5), radix: 16),
    b: int.parse(s.substring(5, 7), radix: 16),
  );
}

/// sRGB 分量线性化（WCAG 2.1：≤ 0.04045 时 c / 12.92）。
double _linear(double channel) => channel <= 0.04045
    ? channel / 12.92
    : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

/// 立方根（dart:math 没有 cbrt；pow 对正数足够精确）。
double _cbrt(double x) =>
    x < 0 ? -math.pow(-x, 1 / 3).toDouble() : math.pow(x, 1 / 3).toDouble();

/// WCAG 2.x 相对亮度 Y（0..1）。
double relativeLuminance(String hex) {
  final ({int r, int g, int b}) c = hexToRgb(hex);
  return 0.2126 * _linear(c.r / 255) +
      0.7152 * _linear(c.g / 255) +
      0.0722 * _linear(c.b / 255);
}

/// WCAG 2.x 对比度（1..21，与前后顺序无关）。
double contrastRatio(String a, String b) {
  final double la = relativeLuminance(a);
  final double lb = relativeLuminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

const double _delta = 6 / 29;

/// CIE Lab 的 f(t)。
double _labF(double t) => t > _delta * _delta * _delta
    ? _cbrt(t)
    : t / (3 * _delta * _delta) + 4 / 29;

/// sRGB → CIE Lab（D65，2°）。
({double l, double a, double b}) _toLab(String hex) {
  final ({int r, int g, int b}) c = hexToRgb(hex);
  final double rr = _linear(c.r / 255);
  final double gg = _linear(c.g / 255);
  final double bb = _linear(c.b / 255);
  final double x = (0.4124564 * rr + 0.3575761 * gg + 0.1804375 * bb) / 0.95047;
  final double y = 0.2126729 * rr + 0.7151522 * gg + 0.072175 * bb;
  final double z = (0.0193339 * rr + 0.119192 * gg + 0.9503041 * bb) / 1.08883;
  final double fx = _labF(x);
  final double fy = _labF(y);
  final double fz = _labF(z);
  return (l: 116 * fy - 16, a: 500 * (fx - fy), b: 200 * (fy - fz));
}

/// 色相角（度，0..360）；a = b = 0 时记 0。
double _hueDegrees(double a, double b) {
  if (a == 0 && b == 0) return 0;
  final double h = math.atan2(b, a) * 180 / math.pi;
  return h < 0 ? h + 360 : h;
}

/// CIEDE2000 色差（Sharma 2005 实现口径）。
double ciede2000(String hex1, String hex2) {
  final ({double l, double a, double b}) c1 = _toLab(hex1);
  final ({double l, double a, double b}) c2 = _toLab(hex2);
  const double rad = math.pi / 180;
  final double bigC1 = math.sqrt(c1.a * c1.a + c1.b * c1.b);
  final double bigC2 = math.sqrt(c2.a * c2.a + c2.b * c2.b);
  final double bigCbar = (bigC1 + bigC2) / 2;
  final double bigCbar7 = math.pow(bigCbar, 7).toDouble();
  final double g =
      0.5 * (1 - math.sqrt(bigCbar7 / (bigCbar7 + math.pow(25, 7))));
  final double a1p = (1 + g) * c1.a;
  final double a2p = (1 + g) * c2.a;
  final double c1p = math.sqrt(a1p * a1p + c1.b * c1.b);
  final double c2p = math.sqrt(a2p * a2p + c2.b * c2.b);
  final double h1p = _hueDegrees(a1p, c1.b);
  final double h2p = _hueDegrees(a2p, c2.b);
  final double dLp = c2.l - c1.l;
  final double dCp = c2p - c1p;
  double dhp = 0;
  if (c1p * c2p != 0) {
    dhp = h2p - h1p;
    if (dhp > 180) {
      dhp -= 360;
    } else if (dhp < -180) {
      dhp += 360;
    }
  }
  final double dHp = 2 * math.sqrt(c1p * c2p) * math.sin((dhp / 2) * rad);
  final double lbarp = (c1.l + c2.l) / 2;
  final double cbarp = (c1p + c2p) / 2;
  double hbarp = h1p + h2p;
  if (c1p * c2p != 0) {
    if ((h1p - h2p).abs() <= 180) {
      hbarp /= 2;
    } else if (hbarp < 360) {
      hbarp = (hbarp + 360) / 2;
    } else {
      hbarp = (hbarp - 360) / 2;
    }
  }
  final double t =
      1 -
      0.17 * math.cos((hbarp - 30) * rad) +
      0.24 * math.cos(2 * hbarp * rad) +
      0.32 * math.cos((3 * hbarp + 6) * rad) -
      0.20 * math.cos((4 * hbarp - 63) * rad);
  final double dTheta = 30 * math.exp(-math.pow((hbarp - 275) / 25, 2));
  final double cbarp7 = math.pow(cbarp, 7).toDouble();
  final double rc = 2 * math.sqrt(cbarp7 / (cbarp7 + math.pow(25, 7)));
  final double sl =
      1 +
      (0.015 * math.pow(lbarp - 50, 2)) /
          math.sqrt(20 + math.pow(lbarp - 50, 2));
  final double sc = 1 + 0.045 * cbarp;
  final double sh = 1 + 0.015 * cbarp * t;
  final double rt = -math.sin(2 * dTheta * rad) * rc;
  final double termL = dLp / sl;
  final double termC = dCp / sc;
  final double termH = dHp / sh;
  return math.sqrt(
    termL * termL + termC * termC + termH * termH + rt * termC * termH,
  );
}

/// sRGB → OKLab（标准矩阵，与真源附录 A 的参考实现逐常数一致）。
///
/// 校准点：白 = (1, 0, 0)；纯红 `#FF0000` ≈ (0.62796, 0.22486, 0.12585)。
({double l, double a, double b}) okLab(String hex) {
  final ({int r, int g, int b}) c = hexToRgb(hex);
  final double rr = _linear(c.r / 255);
  final double gg = _linear(c.g / 255);
  final double bb = _linear(c.b / 255);
  final double l = _cbrt(
    0.4122214708 * rr + 0.5363325363 * gg + 0.0514459924 * bb,
  );
  final double m = _cbrt(
    0.2119034982 * rr + 0.6806995451 * gg + 0.1073969566 * bb,
  );
  final double s = _cbrt(
    0.0883024619 * rr + 0.2817188376 * gg + 0.6299787007 * bb,
  );
  return (
    l: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    b: 0.0259020371 * l + 0.7827717662 * m - 0.8086757660 * s,
  );
}

/// OKLab 欧氏距离（真源口径：不乘 100；0.02 ≈ 1 JND）。
double okLabDistance(String a, String b) {
  final ({double l, double a, double b}) x = okLab(a);
  final ({double l, double a, double b}) y = okLab(b);
  return math.sqrt(
    math.pow(x.l - y.l, 2) + math.pow(x.a - y.a, 2) + math.pow(x.b - y.b, 2),
  );
}

/// 把 [fg] 以不透明度 [alpha] 叠在 [bg] 上的结果色（`#RRGGBB`）。
///
/// 只用于「组件例外」里的**框架默认透明映射样本**（例如 Material 日期
/// 选择器默认的 38% 禁用前景）；B 的令牌全部是实色，不走这个函数。
String alphaBlendHex(String fg, String bg, double alpha) {
  final ({int r, int g, int b}) f = hexToRgb(fg);
  final ({int r, int g, int b}) b = hexToRgb(bg);
  String channel(int fc, int bc) => (fc * alpha + bc * (1 - alpha))
      .round()
      .toRadixString(16)
      .padLeft(2, '0')
      .toUpperCase();
  return '#${channel(f.r, b.r)}${channel(f.g, b.g)}${channel(f.b, b.b)}';
}

// ============================================================================
// 二、规则（纯函数）
// ============================================================================

/// 11 个文字色（每个都要求在全部底色上 ≥ 4.5，禁用文字不豁免）。
const List<String> kTextTokens = <String>[
  'text',
  'text-2',
  'text-sub',
  'text-disabled',
  'hint',
  'label-fg',
  'primary-deep',
  'danger',
  'danger-deep',
  'warn',
  'ok',
];

/// 11 个底色。
const List<String> kBaseTokens = <String>[
  'bg',
  'surface',
  'surface-2',
  'surface-sunken',
  'surface-note',
  'tag-bg',
  'label-bg',
  'warn-bg',
  'ok-bg',
  'danger-bg',
  'track-bg',
];

/// 5 个受管描边（在全部底色上 ≥ 3）。
const List<String> kManagedStrokes = <String>[
  'line-input',
  'line-check',
  'line-btn',
  'line-mark',
  'line-danger',
];

/// 7 个身份色。
const List<String> kIdentityAccents = <String>[
  'accent-1',
  'accent-2',
  'accent-3',
  'accent-4',
  'accent-5',
  'accent-6',
  'accent-7',
];

/// 5 个装饰线（只列样本，不判定）。
const List<String> _decorativeLines = <String>[
  'line',
  'line-2',
  'line-warn',
  'line-disabled',
  'line-mark-warn',
];

/// 守卫需要的全部令牌名（文字 / 底 / 描边 / 身份色与身份底 / 实底 / 色差对 / 装饰样本）。
const List<String> kContrastRequiredTokens = <String>[
  ...kTextTokens,
  ...kBaseTokens,
  ...kManagedStrokes,
  'accent-1',
  'accent-bg-1',
  'accent-2',
  'accent-bg-2',
  'accent-3',
  'accent-bg-3',
  'accent-4',
  'accent-bg-4',
  'accent-5',
  'accent-bg-5',
  'accent-6',
  'accent-bg-6',
  'accent-7',
  'accent-bg-7',
  'primary',
  'chart-text',
  'chart-art',
  'accent-planned',
  'accent-planned-bg',
  'band-1',
  'band-2',
  'band-3',
  'band-4',
  'band-5',
  ..._decorativeLines,
];

/// 规则类别（按真源 §5 的编号）。
enum ContrastRule {
  /// R1 文字 × 底色：11 × 11 全部 ≥ 4.5。
  r1TextOnBase('R1 文字×底色'),

  /// R2 受管描边 × 底色：5 × 11 全部 ≥ 3。
  r2ManagedStroke('R2 受管描边'),

  /// R3 实底 + 纯白。
  r3SolidWithWhite('R3 实底白字'),

  /// R4 chip 选中态：勾与字为纯白且 ≥ 4.5。
  r4ChipSelected('R4 chip 选中态'),

  /// R5 状态底与字。
  r5StatusPairs('R5 状态底与字'),

  /// R6 身份图形。
  r6IdentityGlyph('R6 身份图形'),

  /// R7 凹陷面两主题均暗于 surface 且 ΔE00 ≥ 2。
  r7SunkenDarker('R7 凹陷面'),

  /// R8 次文字与置灰文字 ΔE00 ≥ 2。
  r8SubVsDisabled('R8 次文字 vs 置灰'),

  /// R9 B 自定色差（ΔE00 阶梯 + OKLab 区分度）。
  r9ColorDifference('R9 色差阶梯'),

  /// R10 图形 / 图标 ≥ 3。
  r10Graphics('R10 图形与图标'),

  /// R11 日期选择器禁用前景（不透明 text-disabled on surface ≥ 4.5）。
  r11DatePickerDisabled('R11 日期选择器禁用前景'),

  /// X 组件例外 / 计算样本（不判定）。
  xException('X 组件例外（不判定）');

  const ContrastRule(this.label);

  /// 人读标签。
  final String label;
}

/// 度量类型。
enum ContrastMetric {
  /// WCAG 对比度。
  contrast,

  /// CIEDE2000。
  de00,

  /// OKLab 欧氏距离（不乘 100）。
  deok,

  /// 相对亮度差（前者 − 后者）。
  luminanceDiff,

  /// 是否为纯白（1 = 是）。
  isWhite;

  /// 度量的显示单位。
  String get unit => switch (this) {
    ContrastMetric.contrast => ':1',
    ContrastMetric.de00 => ' ΔE00',
    ContrastMetric.deok => ' ΔEok',
    ContrastMetric.luminanceDiff => ' Y',
    ContrastMetric.isWhite => '',
  };

  /// 按度量选择小数位。
  int get decimals => switch (this) {
    ContrastMetric.deok => 4,
    ContrastMetric.luminanceDiff => 4,
    _ => 2,
  };
}

/// 判定状态。
enum ContrastStatus {
  /// 判定项：不达标 → 守卫退出码 1。
  judged,

  /// 用户裁决阻断：仅在经批准登记且标准口径仍未达标时，单列并阻断退出码。
  pendingRuling,

  /// 不判定项：组件例外 / 计算样本。
  exception,
}

/// 用户裁决例外登记表：键 = `主题:前者|后者|度量`，值 = 登记说明。
///
/// 当前为空。AD-043 已批准并采用两项候选 B，正式守卫实跑表明两组均达标，
/// 故不登记为例外。未来若用户明确批准保留某个未达标组合，先记入 AD 再将
/// 精确组合加入此封闭清单；清单之外的不达标组合仍正常失败，已达标登记会提示移除。
const Map<String, String> kPendingRulingPairs = <String, String>{};

/// 一项判定（或一项不判定的样本）。
class ContrastFinding {
  /// 构造判定项。
  const ContrastFinding({
    required this.rule,
    required this.theme,
    required this.subject,
    required this.against,
    required this.metric,
    required this.value,
    required this.threshold,
    required this.status,
    this.note = '',
  });

  /// 所属规则。
  final ContrastRule rule;

  /// `light` / `dark`。
  final String theme;

  /// 前景（或色差对的前者）。
  final String subject;

  /// 底色（或色差对的后者）。
  final String against;

  /// 度量类型。
  final ContrastMetric metric;

  /// 实测值。
  final double value;

  /// 阈值（不判定项为 0）。
  final double threshold;

  /// 判定状态（见 [ContrastStatus]）。
  final ContrastStatus status;

  /// 说明（例：「全底最差」「既有缺陷，冻结」）。
  final String note;

  /// 是否达标（不判定项恒为 true）。
  ///
  /// 亮度差用严格大于（相等都算「没有更暗」）；其余度量用 ≥。
  bool get ok {
    if (status == ContrastStatus.exception) return true;
    return metric == ContrastMetric.luminanceDiff
        ? value > threshold
        : value >= threshold;
  }

  /// 报告里的状态标签。
  String get statusLabel => switch (status) {
    ContrastStatus.judged => ok ? 'PASS' : 'FAIL',
    ContrastStatus.pendingRuling => ok ? 'RESOLVED' : 'BLOCKED',
    ContrastStatus.exception => 'INFO',
  };

  /// 实测值的显示串。
  String get valueText => value.toStringAsFixed(metric.decimals);
}

/// 守卫在 [light] / [dark] 两张值表里找不到的令牌名（去重、按声明序）。
///
/// 值表缺名不是「对比度不达标」，而是输入残缺 → CLI 以退出码 2 处理。
List<String> missingContrastTokens(
  Map<String, String> light,
  Map<String, String> dark,
) {
  final List<String> missing = <String>[];
  for (final String name in kContrastRequiredTokens) {
    if (!light.containsKey(name) || !dark.containsKey(name)) missing.add(name);
  }
  return missing;
}

/// 执行全部规则，返回逐项判定（判定项 + 不判定项）。
///
/// [light] / [dark] 是「令牌名 → 源串」的全量值表（颜色必须是 `#RRGGBB`）。
/// 缺名抛 [ArgumentError]；色值格式不符抛 [FormatException]。
List<ContrastFinding> evaluateContrast({
  required Map<String, String> light,
  required Map<String, String> dark,
}) {
  final List<String> missing = missingContrastTokens(light, dark);
  if (missing.isNotEmpty) {
    throw ArgumentError.value(missing.join(', '), 'light/dark', '守卫所需令牌缺失');
  }
  final List<ContrastFinding> out = <ContrastFinding>[];
  for (final String theme in <String>['light', 'dark']) {
    final Map<String, String> v = theme == 'light' ? light : dark;
    String c(String name) => v[name]!;

    ContrastFinding add(
      ContrastRule rule,
      ContrastMetric metric,
      String subject,
      String against,
      double value,
      double threshold, {
      bool judged = true,
      String note = '',
    }) {
      ContrastStatus status = judged
          ? ContrastStatus.judged
          : ContrastStatus.exception;
      // 判定项命中已批准的用户裁决登记 → 单列、不计普通 PASS / FAIL，但阻断。
      final String? pending = judged
          ? kPendingRulingPairs['$theme:$subject|$against|${metric.name}']
          : null;
      if (pending != null) {
        status = ContrastStatus.pendingRuling;
        note = '$note ｜ 用户批准的未解决阻断：$pending';
      }
      return ContrastFinding(
        rule: rule,
        theme: theme,
        subject: subject,
        against: against,
        metric: metric,
        value: value,
        threshold: threshold,
        status: status,
        note: note,
      );
    }

    // R1：11 × 11。
    for (final String t in kTextTokens) {
      for (final String b in kBaseTokens) {
        out.add(
          add(
            ContrastRule.r1TextOnBase,
            ContrastMetric.contrast,
            t,
            b,
            contrastRatio(c(t), c(b)),
            4.5,
          ),
        );
      }
    }
    // R2：受管描边 × 底色。
    for (final String l in kManagedStrokes) {
      for (final String b in kBaseTokens) {
        out.add(
          add(
            ContrastRule.r2ManagedStroke,
            ContrastMetric.contrast,
            l,
            b,
            contrastRatio(c(l), c(b)),
            3,
          ),
        );
      }
    }
    // R3：实底 + 纯白。浅色 danger / warn 可作实底（角标 / 样本）；
    //     深色 danger / warn 是亮字，B 规定不作实底 → 只列样本。
    out.add(
      add(
        ContrastRule.r3SolidWithWhite,
        ContrastMetric.contrast,
        'chart-text',
        'primary',
        contrastRatio(c('chart-text'), c('primary')),
        4.5,
        note: '主色实底白字',
      ),
    );
    out.add(
      add(
        ContrastRule.r3SolidWithWhite,
        ContrastMetric.contrast,
        'chart-text',
        'voice-glow-blue',
        contrastRatio(c('chart-text'), c('voice-glow-blue')),
        4.5,
        note: '录音提示文字落在中心实蓝区域，青色仅作装饰',
      ),
    );
    if (theme == 'light') {
      out.add(
        add(
          ContrastRule.r3SolidWithWhite,
          ContrastMetric.contrast,
          'chart-text',
          'danger',
          contrastRatio(c('chart-text'), c('danger')),
          4.5,
          note: '浅色未读角标实底',
        ),
      );
      out.add(
        add(
          ContrastRule.r3SolidWithWhite,
          ContrastMetric.contrast,
          'chart-text',
          'warn',
          contrastRatio(c('chart-text'), c('warn')),
          4.5,
          note: '浅色核算（B 规定 warn 不作实底）',
        ),
      );
    } else {
      for (final String s in <String>['danger', 'warn']) {
        out.add(
          add(
            ContrastRule.r3SolidWithWhite,
            ContrastMetric.contrast,
            'chart-text',
            s,
            contrastRatio(c('chart-text'), c(s)),
            0,
            judged: false,
            note: '深色为亮字、不作实底；仅列样本',
          ),
        );
      }
    }
    // R4：chip 选中态 —— 勾与字必须都是纯白。
    final bool isWhite = c('chart-text').toUpperCase() == '#FFFFFF';
    out.add(
      add(
        ContrastRule.r4ChipSelected,
        ContrastMetric.isWhite,
        'chart-text',
        '纯白',
        isWhite ? 1 : 0,
        1,
        note: '选中 chip 的勾与字用 chart-text；不是纯白则压在 primary 上不可辨',
      ),
    );
    // R5：状态底与字 + 禁用文字。
    for (final (String fg, String bg) in <(String, String)>[
      ('danger', 'danger-bg'),
      ('warn', 'warn-bg'),
      ('ok', 'ok-bg'),
      ('hint', 'surface-note'),
      ('label-fg', 'label-bg'),
      ('text-disabled', 'surface-sunken'),
    ]) {
      out.add(
        add(
          ContrastRule.r5StatusPairs,
          ContrastMetric.contrast,
          fg,
          bg,
          contrastRatio(c(fg), c(bg)),
          4.5,
        ),
      );
    }
    // R6：身份图形（只走描边 / 图形通道，不走文字）。
    for (final String n in kIdentityAccents) {
      final String bg = 'accent-bg-${n.substring(7)}';
      out.add(
        add(
          ContrastRule.r6IdentityGlyph,
          ContrastMetric.contrast,
          n,
          bg,
          contrastRatio(c(n), c(bg)),
          3,
          note: 'glyph on 自身底',
        ),
      );
      out.add(
        add(
          ContrastRule.r6IdentityGlyph,
          ContrastMetric.contrast,
          n,
          'surface',
          contrastRatio(c(n), c('surface')),
          3,
          note: 'glyph on 卡片面',
        ),
      );
    }
    // R7：凹陷面 —— 两套主题都比 surface 暗且 ΔE00 ≥ 2。
    out.add(
      add(
        ContrastRule.r7SunkenDarker,
        ContrastMetric.luminanceDiff,
        'surface',
        'surface-sunken',
        relativeLuminance(c('surface')) -
            relativeLuminance(c('surface-sunken')),
        0,
        note: '亮度差 > 0 才是「更暗」；相等都算失败',
      ),
    );
    out.add(
      add(
        ContrastRule.r7SunkenDarker,
        ContrastMetric.de00,
        'surface-sunken',
        'surface',
        ciede2000(c('surface-sunken'), c('surface')),
        2,
      ),
    );
    // R8：次文字 vs 置灰文字。
    out.add(
      add(
        ContrastRule.r8SubVsDisabled,
        ContrastMetric.de00,
        'text-sub',
        'text-disabled',
        ciede2000(c('text-sub'), c('text-disabled')),
        2,
      ),
    );
    // R9：色差阶梯。
    for (final (String a, String b, double th, String why)
        in <(String, String, double, String)>[
          ('bg', 'surface', 3, '页面 ↔ 卡片'),
          ('surface', 'surface-2', 2.5, '容器阶梯相邻档'),
          ('tag-bg', 'label-bg', 3, '品牌染底 vs 中性标签底'),
          ('tag-bg', 'surface', 3, '品牌染底 vs 卡片面'),
          ('primary', 'primary-deep', 3, '主色 vs 强调色'),
          ('danger-bg', 'ok-bg', 3, '危险底 vs 正常底'),
          ('label-bg', 'surface', 3, '标签底 vs 卡片面'),
          ('track-bg', 'surface', 3, '骨架 / 轨 vs 卡片面'),
          ('surface-note', 'surface', 3, '提示块 vs 卡片面'),
          ('danger-bg', 'surface', 3, '危险底 vs 卡片面'),
          ('ok-bg', 'surface', 3, '正常底 vs 卡片面'),
          ('text-2', 'text-sub', 3, '强调正文 vs 次文字'),
        ]) {
      out.add(
        add(
          ContrastRule.r9ColorDifference,
          ContrastMetric.de00,
          a,
          b,
          ciede2000(c(a), c(b)),
          th,
          note: why,
        ),
      );
    }
    for (final (String a, String b) in <(String, String)>[
      ('surface-note', 'warn-bg'),
      ('surface-note', 'label-bg'),
      ('warn-bg', 'label-bg'),
    ]) {
      out.add(
        add(
          ContrastRule.r9ColorDifference,
          ContrastMetric.deok,
          a,
          b,
          okLabDistance(c(a), c(b)),
          0.028,
          note: 'V11 三浅底两两可分',
        ),
      );
    }
    for (final String n in kIdentityAccents) {
      for (final String s in <String>['primary', 'danger', 'warn', 'ok']) {
        out.add(
          add(
            ContrastRule.r9ColorDifference,
            ContrastMetric.deok,
            n,
            s,
            okLabDistance(c(n), c(s)),
            0.085,
            note: '身份色 vs 主色 / 状态色',
          ),
        );
      }
    }
    for (var i = 0; i < kIdentityAccents.length; i++) {
      for (var j = i + 1; j < kIdentityAccents.length; j++) {
        out.add(
          add(
            ContrastRule.r9ColorDifference,
            ContrastMetric.deok,
            kIdentityAccents[i],
            kIdentityAccents[j],
            okLabDistance(c(kIdentityAccents[i]), c(kIdentityAccents[j])),
            0.048,
            note: '身份色两两可分',
          ),
        );
      }
    }
    for (final String b in <String>[
      'band-1',
      'band-2',
      'band-3',
      'band-4',
      'band-5',
    ]) {
      for (final String s in <String>['danger', 'ok', 'primary']) {
        out.add(
          add(
            ContrastRule.r9ColorDifference,
            ContrastMetric.deok,
            b,
            s,
            okLabDistance(c(b), c(s)),
            0.048,
            note: 'BMI 中性色阶不得读成状态色',
          ),
        );
      }
    }
    // R10：图形 / 图标（≥ 3）。
    for (final (String g, String b, String why) in <(String, String, String)>[
      ('text-2', 'bg', '顶栏图标钮 on 页面底'),
      ('text-2', 'surface', '动作图标 on 卡片'),
      ('primary-deep', 'bg', '动作文字 / 图标 / 焦点环 on 页面底'),
      ('primary-deep', 'surface', '动作文字 / 图标 / 焦点环 on 卡片'),
      ('primary-deep', 'tag-bg', '头像 glyph on 品牌染底'),
      ('text-disabled', 'surface-sunken', '置灰图标 on 置灰底'),
      ('text-sub', 'surface', 'chevron / 时间戳 on 卡片'),
      ('hint', 'surface-note', '横幅图标 on 提示底'),
      ('danger', 'surface', '失败图标 on 卡片'),
    ]) {
      out.add(
        add(
          ContrastRule.r10Graphics,
          ContrastMetric.contrast,
          g,
          b,
          contrastRatio(c(g), c(b)),
          3,
          note: why,
        ),
      );
    }
    // R11：日期选择器禁用前景 —— 显式不透明映射。
    out.add(
      add(
        ContrastRule.r11DatePickerDisabled,
        ContrastMetric.contrast,
        'text-disabled',
        'surface',
        contrastRatio(c('text-disabled'), c('surface')),
        4.5,
        note: 'day / year / today 的 disabled 前景统一为不透明 text-disabled',
      ),
    );

    // ── X：组件例外与计算样本（不判定）──────────────────────────────────
    ContrastFinding info(
      ContrastRule rule,
      ContrastMetric metric,
      String subject,
      String against,
      double value,
      String note,
    ) => add(
      rule,
      metric,
      subject,
      against,
      value,
      0,
      judged: false,
      note: note,
    );

    final ContrastRule x = ContrastRule.xException;
    out.add(
      info(
        x,
        ContrastMetric.contrast,
        'accent-planned',
        'accent-planned-bg',
        contrastRatio(c('accent-planned'), c('accent-planned-bg')),
        '既有缺陷（简报卡图标位）；冻结、B 不再使用',
      ),
    );
    out.add(
      info(
        x,
        ContrastMetric.contrast,
        'primary-deep',
        'primary',
        contrastRatio(c('primary-deep'), c('primary')),
        '被否决的候选：选中 chip 勾若用 primary-deep 则几乎不可见',
      ),
    );
    for (final String l in _decorativeLines) {
      out.add(
        info(
          x,
          ContrastMetric.contrast,
          l,
          'surface',
          contrastRatio(c(l), c('surface')),
          '装饰线：不作文字 / 图形 / 控件边界',
        ),
      );
    }
    out.add(
      info(
        x,
        ContrastMetric.contrast,
        'text-2',
        'surface-sunken',
        contrastRatio(c('text-2'), c('surface-sunken')),
        '图标钮 on 置灰面：报告不判定',
      ),
    );
    out.add(
      info(
        x,
        ContrastMetric.contrast,
        'primary',
        'bg',
        contrastRatio(c('primary'), c('bg')),
        '参考：深色 primary 不作焦点环',
      ),
    );
    out.add(
      info(
        x,
        ContrastMetric.contrast,
        'primary',
        'surface',
        contrastRatio(c('primary'), c('surface')),
        '参考：深色 3.58 仅列为不适用的焦点环候选',
      ),
    );
    out.add(
      info(
        x,
        ContrastMetric.contrast,
        'chart-art',
        'surface',
        contrastRatio(c('chart-art'), c('surface')),
        '装饰图形：不作文字 / 图形',
      ),
    );
    for (final String b in <String>[
      'band-1',
      'band-2',
      'band-3',
      'band-4',
      'band-5',
    ]) {
      out.add(
        info(
          x,
          ContrastMetric.contrast,
          b,
          'surface',
          contrastRatio(c(b), c('surface')),
          'BMI 中性色阶：不作文字 / 图形',
        ),
      );
    }
    out.add(
      info(
        x,
        ContrastMetric.contrast,
        'tag-bg',
        'bg',
        contrastRatio(c('tag-bg'), c('bg')),
        '参考：品牌染底 vs 页面底',
      ),
    );
    out.add(
      info(
        x,
        ContrastMetric.de00,
        'primary',
        'accent-3',
        ciede2000(c('primary'), c('accent-3')),
        '参考：主色 vs 身份色（体重靛蓝，色相相邻）',
      ),
    );
    // Material 3 日期选择器的默认禁用透明映射（onSurface / onSurfaceVariant /
    // primary 的 38%），叠在 surface 上不达正文阈值 —— B 用不透明 text-disabled 覆盖。
    for (final (String kind, String src) in <(String, String)>[
      ('day', 'text'),
      ('year', 'text-sub'),
      ('today', 'primary'),
    ]) {
      final String blend = alphaBlendHex(c(src), c('surface'), 0.38);
      out.add(
        info(
          ContrastRule.r11DatePickerDisabled,
          ContrastMetric.contrast,
          blend,
          'surface',
          contrastRatio(blend, c('surface')),
          '框架默认 disabled $kind = $src @38%（不达标；B 已覆盖，仅留样本）',
        ),
      );
    }
  }
  return out;
}

/// 取出所有阻断项：普通不达标 + 尚未裁决的标准口径不达标项。
///
/// 待裁决项由调用方单独计数与显示，不混入普通判定失败；但必须阻断 CLI。
List<ContrastFinding> contrastFailures(List<ContrastFinding> findings) =>
    findings
        .where(
          (ContrastFinding f) => f.status != ContrastStatus.exception && !f.ok,
        )
        .toList(growable: false);

/// 纯判定 CLI 的门禁码：0 = 无失败 / 未解决阻断；1 = 有普通失败或用户批准但仍阻断的项。
int contrastGuardExitCode(List<ContrastFinding> findings) =>
    contrastFailures(findings).isEmpty ? 0 : 1;

/// 取出登记在册、且按标准口径仍不达标的用户裁决阻断项。
List<ContrastFinding> contrastPendingRulings(List<ContrastFinding> findings) =>
    findings
        .where(
          (ContrastFinding f) =>
              f.status == ContrastStatus.pendingRuling && !f.ok,
        )
        .toList(growable: false);

/// 取出已达标、登记可以移除的用户批准阻断项。
List<ContrastFinding> contrastResolvedRulings(List<ContrastFinding> findings) =>
    findings
        .where(
          (ContrastFinding f) =>
              f.status == ContrastStatus.pendingRuling && f.ok,
        )
        .toList(growable: false);

// ============================================================================
// 三、CLI
// ============================================================================

/// 真源文档相对仓库根的路径（与 check_tokens.dart 同一份）。
const String designTokensDocPath =
    'docs/android/design/android-design-tokens.md';

Future<void> main(List<String> args) async {
  final bool asJson = args.contains('--json');
  try {
    final String repoRoot = _resolveRepoRoot();
    final File docFile = File('$repoRoot/$designTokensDocPath');
    if (!docFile.existsSync()) {
      throw StateError('找不到真源文档：${docFile.path}');
    }
    final DesignTokensDoc doc = parseDesignTokensDoc(
      docFile.readAsStringSync(),
    );
    final List<ContrastFinding> findings = evaluateContrast(
      light: doc.light,
      dark: doc.dark,
    );
    final List<ContrastFinding> failures = contrastFailures(findings);
    final List<ContrastFinding> judgedFailures = failures
        .where((ContrastFinding f) => f.status == ContrastStatus.judged)
        .toList();
    final List<ContrastFinding> pending = contrastPendingRulings(findings);
    final List<ContrastFinding> resolved = contrastResolvedRulings(findings);
    if (asJson) {
      stdout.writeln(
        _toJson(<String, Object>{
          'sourceDoc': designTokensDocPath,
          'judgedCount': findings
              .where((ContrastFinding f) => f.status == ContrastStatus.judged)
              .length,
          'unresolvedApprovedBlockCount': pending.length,
          'resolvedRulingCount': resolved.length,
          'infoCount': findings
              .where(
                (ContrastFinding f) => f.status == ContrastStatus.exception,
              )
              .length,
          'failureCount': failures.length,
          'judgedFailureCount': judgedFailures.length,
          'blockingPendingCount': pending.length,
          'failures': failures.map(_findingJson).toList(),
          'pendingRulings': pending.map(_findingJson).toList(),
          'findings': findings.map(_findingJson).toList(),
        }),
      );
    } else {
      _printReport(findings, failures);
    }
    exit(contrastGuardExitCode(findings));
  } on Object catch (error) {
    stderr.writeln('对比度守卫执行失败：$error');
    exit(2);
  }
}

/// 人读报告。
void _printReport(
  List<ContrastFinding> findings,
  List<ContrastFinding> failures,
) {
  final List<ContrastFinding> judged = findings
      .where((ContrastFinding f) => f.status == ContrastStatus.judged)
      .toList();
  final List<ContrastFinding> info = findings
      .where((ContrastFinding f) => f.status == ContrastStatus.exception)
      .toList();
  final List<ContrastFinding> pending = contrastPendingRulings(findings);
  final List<ContrastFinding> resolved = contrastResolvedRulings(findings);
  final List<ContrastFinding> judgedFailures = failures
      .where((ContrastFinding f) => f.status == ContrastStatus.judged)
      .toList();
  final int ordinaryFailureCount = judgedFailures.length;
  stdout.writeln('对比度与色差守卫 · 真源 $designTokensDocPath');
  stdout.writeln(
    '  判定项 ${judged.length}（PASS ${judged.length - ordinaryFailureCount} / FAIL $ordinaryFailureCount）；'
    '未解决阻断 ${pending.length}（退出码 1）；不判定项 ${info.length}',
  );
  for (final String theme in <String>['light', 'dark']) {
    stdout.writeln('\n── ${theme.toUpperCase()} ──');
    for (final ContrastRule rule in ContrastRule.values) {
      if (rule == ContrastRule.xException) continue;
      final List<ContrastFinding> rows = findings
          .where((ContrastFinding f) => f.theme == theme && f.rule == rule)
          .toList();
      if (rows.isEmpty) continue;
      final List<ContrastFinding> worst = _worstPerSubject(rows);
      stdout.writeln('${rule.label}（${rows.length} 项，列出最差）');
      for (final ContrastFinding f in worst) {
        final String extra = f.metric == ContrastMetric.luminanceDiff
            ? '（> 0）'
            : ' ≥ ${_thresholdText(f.threshold)}';
        stdout.writeln(
          '  ${f.statusLabel}  ${f.subject} on ${f.against} = ${f.valueText}'
          '${f.metric.unit}$extra${f.note.isEmpty ? '' : ' ｜ ${f.note}'}',
        );
      }
    }
  }
  stdout.writeln('\n── 组件例外与计算样本（不判定）──');
  for (final ContrastFinding f in info) {
    stdout.writeln(
      '  INFO  [${f.theme}] ${f.subject} on ${f.against} = ${f.valueText}${f.metric.unit}'
      ' ｜ ${f.note}',
    );
  }
  if (pending.isNotEmpty || resolved.isNotEmpty) {
    stdout.writeln('\n── 用户批准的阻断登记（不计普通 PASS / FAIL）──');
    for (final ContrastFinding f in pending) {
      stdout.writeln(
        '  BLOCKED  [${f.theme}] ${f.subject} on ${f.against} = ${f.valueText}'
        '${f.metric.unit} < ${_thresholdText(f.threshold)} ｜ ${f.note}',
      );
    }
    for (final ContrastFinding f in resolved) {
      stdout.writeln(
        '  RESOLVED [${f.theme}] ${f.subject} on ${f.against} = ${f.valueText}'
        '${f.metric.unit} ≥ ${_thresholdText(f.threshold)} ｜ 已达标，可从 kPendingRulingPairs 移除登记',
      );
    }
  }
  if (failures.isEmpty) {
    stdout.writeln('\n结果：✅ 全部判定项达标，且无待裁决阻断项');
  } else {
    if (judgedFailures.isNotEmpty) {
      stdout.writeln('\n结果：❌ ${judgedFailures.length} 项普通判定失败');
      for (final ContrastFinding f in judgedFailures) {
        stdout.writeln(
          '    [${f.rule.label}][${f.theme}] ${f.subject} on ${f.against} = ${f.valueText}'
          '${f.metric.unit} < ${_thresholdText(f.threshold)}',
        );
      }
    }
    if (pending.isNotEmpty) {
      stdout.writeln('结果：❌ ${pending.length} 项已批准阻断未解决（退出码 1）');
    }
  }
}

/// 同一 (subject, metric, note) 只留最小值；不同底色全部列出会淹没报告。
List<ContrastFinding> _worstPerSubject(List<ContrastFinding> rows) {
  final Map<String, ContrastFinding> worst = <String, ContrastFinding>{};
  final List<String> order = <String>[];
  for (final ContrastFinding f in rows) {
    final String key = '${f.subject}|${f.metric.name}|${f.note}';
    final ContrastFinding? current = worst[key];
    if (current == null) {
      worst[key] = f;
      order.add(key);
    } else if (f.value < current.value) {
      worst[key] = f;
    }
  }
  return <ContrastFinding>[for (final String k in order) worst[k]!];
}

String _thresholdText(double threshold) =>
    threshold == threshold.roundToDouble()
    ? threshold.toInt().toString()
    : threshold.toString();

Map<String, Object> _findingJson(ContrastFinding f) => <String, Object>{
  'rule': f.rule.label,
  'theme': f.theme,
  'subject': f.subject,
  'against': f.against,
  'metric': f.metric.name,
  'value': double.parse(f.valueText),
  'threshold': f.threshold,
  'status': f.status.name,
  'ok': f.ok,
  'note': f.note,
};

/// 定位仓库根（脚本位于 `cc_helper_app/tool/` → 上两级即仓库根）。
String _resolveRepoRoot() {
  final String scriptDir = File.fromUri(Platform.script).parent.path;
  return Directory(scriptDir).parent.parent.path;
}

/// 极简 JSON 序列化（避免为脚本引入额外依赖）。
String _toJson(Object? value) {
  if (value == null) return 'null';
  if (value is String) {
    return '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('\n', r'\n')}"';
  }
  if (value is num || value is bool) return '$value';
  if (value is List) return '[${value.map(_toJson).join(',')}]';
  if (value is Map) {
    final String entries = value.entries
        .map((MapEntry<Object?, Object?> e) => '"${e.key}":${_toJson(e.value)}')
        .join(',');
    return '{$entries}';
  }
  return '"${value.toString()}"';
}
