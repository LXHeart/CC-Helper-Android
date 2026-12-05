// ============================================================================
// app_tokens.dart —— 设计令牌单源（工程内唯一实现载体）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-4（主题令牌映射）
// 源文档（唯一设计真源）：docs/android/design/android-design-tokens.md —— 方向 C「留白极简」
//         · 基础表 38 项 = §2 基础色（25）∪ §4 非颜色（13）
//           → 本文件 `appTokenLightValues` / `appTokenDarkValues`
//         · 身份色表 12 项 = §3 身份色（accent-1/3/4/5/6/7 与 accent-bg-*）
//           → 本文件 `appTokenBatch9LightValues` / `appTokenBatch9DarkValues`
//           （常量名沿用历史；AD-046：六域身份色值冻结不动）
//         · 运行时取值表 = 基础表 ∪ 身份色表 = 50 项
//           = 37 个颜色令牌（25 基础色 + 12 身份色）+ 13 个非颜色令牌
//
// 【单源纪律】（development-plan.md §1.4）
//   工程内 **本文件是令牌的唯一实现载体**；规范 / 原型内不得再抄第二份色值表。
//   一致性由守卫 `tool/check_tokens.dart` 对真源**逐名逐值**核对保证
//   （50 项 × light / dark = 50×2 值；缺名 / 多名 / 值不符一律非零退出），
//   `tool/check_contrast.dart` 只读真源做对比度与色差判定，
//   `tool/scan_bare_colors.dart` 保证 lib/ 其它文件不写裸色值。
//
// 【别名桥 · AD-046 页面波次过渡】
//   方向 C 改写了令牌词汇（surface→card、text-sub→sub、primary→blue 等，
//   完整映射见真源 §9）。页面级调用点属页面波次收口；在收口前，
//   `appTokenLegacyNames` 把 B 旧名解析到 C 名——**值即 C 值**，页面立刻
//   生效新视觉、编译不受影响。别名桥不进真源表、不占守卫计数；
//   页面波次把调用点改写为 C 名后**删除本表**（届时仅存 50 个 C 名）。
//
// 【值形态】
//   13 个非颜色令牌 = 2 遮罩/面纱（rgba）+ 3 阴影（整串）+ 8 圆角（px）
//   · 阴影令牌是**整串**（真源 §4：替换时必须整串匹配）→ 本文件原样保留
//     源串，解析在 token_value.dart 内做，**不做拆分再重组**。
//   · 方向 C 无渐变令牌（B 的两条平涂渐变已删除）；`gradient()` 保留但
//     真源无此形态值（零调用点）。
//   · 间距 `AppSpacing` 与字阶 `AppFontScale` 属**尺度常量**，不计入 50 项
//     （真源 §6），同文件组给出。
//
// 【深色角色翻转提醒】（真源 §1，最易错）
//   · `blue` 两主题同值实底 ＋ `chart-text` 纯白字；`chart-text` 恒为纯白。
//   · `blue-d` 只作文字 / 图标 / 焦点环，深色**不作实底**。
//   · `danger` / `warn` / `ok` / `cancel-fg` 深色是**亮字**，不作实底
//     （浅色 `danger` 兼未读角标实底）。
//   · `sw-off` 浅色比容器暗、深色比容器亮（始终可分，§5 R7）。
//   · `cancel-bg` / `cancel-fg` / `veil` 深色为本方向推导（参考图只有浅色）。
//
// 【改值流程】
//   改真源 `docs/android/design/android-design-tokens.md` → 同步本文件 → 依次重跑
//   `check_tokens`（必须全绿）、`check_contrast`、`scan_bare_colors`。
//   禁止只改一侧；本文件的值不得手工「微调」。
// ============================================================================

import 'package:flutter/foundation.dart' show Brightness;
import 'package:flutter/painting.dart';

import 'token_value.dart';

/// 令牌值表：令牌名 → 真源原始值串。
///
/// 令牌名 = 真源表格第一列（例：`bg`、`sw-off`、`sh1`、`r-xl`）。
typedef AppTokenValues = Map<String, String>;

/// 浅色 · 基础表（38 项）—— 对真源 §2 基础色 ∪ §4 非颜色逐名逐值。
const AppTokenValues appTokenLightValues = <String, String>{
  'bg': '#F5F6F8',
  'bg-chat': '#FFFFFF',
  'card': '#FFFFFF',
  'block': '#F3F4F6',
  'block2': '#EAECEF',
  'text': '#16181C',
  'text-2': '#2E3138',
  'sub': '#6B7079',
  'faint': '#878C95',
  'line': '#EEF0F3',
  'blue': '#2563EB',
  'blue-d': '#1F52E0',
  'blue-bg': '#EAF1FF',
  'danger': '#C62828',
  'danger-bg': '#FDECEC',
  'warn': '#9A5B00',
  'warn-bg': '#FFF3DE',
  'ok': '#0F7A4C',
  'ok-bg': '#E7F6EE',
  'cancel-bg': '#FFE7E5',
  'cancel-fg': '#C62828',
  'sw-off': '#D9DCE2',
  'chart-text': '#FFFFFF',
  'voice-glow-blue': '#236EE8',
  'voice-glow-cyan': '#4DC3F4',
  'r-xs': '8px',
  'r-sm': '16px',
  'r-md': '14px',
  'r-lg': '26px',
  'r-xl': '22px',
  'r-blk': '20px',
  'r-composer': '30px',
  'r-pill': '999px',
  'sh1': '0 1px 2px rgba(16,24,40,.04)',
  'sh2': '0 8px 28px rgba(16,24,40,.10)',
  'sh3': '0 14px 40px rgba(16,24,40,.18)',
  'mask': 'rgba(16,18,22,.42)',
  'veil': 'rgba(255,255,255,.76)',
};

/// 深色 · 基础表（38 项）—— 对真源 §2 基础色 ∪ §4 非颜色逐名逐值。
const AppTokenValues appTokenDarkValues = <String, String>{
  'bg': '#0E0F12',
  'bg-chat': '#0E0F12',
  'card': '#1A1C20',
  'block': '#1D1F24',
  'block2': '#272A31',
  'text': '#F3F4F6',
  'text-2': '#D7DAE0',
  'sub': '#8B909A',
  'faint': '#6E737D',
  'line': '#25282E',
  'blue': '#2563EB',
  'blue-d': '#9DBBFF',
  'blue-bg': '#1A2645',
  'danger': '#FF7A7E',
  'danger-bg': '#3A1E20',
  'warn': '#FFC65C',
  'warn-bg': '#3A2F14',
  'ok': '#5BE39A',
  'ok-bg': '#14301F',
  'cancel-bg': '#3A1E20',
  'cancel-fg': '#FF7A7E',
  'sw-off': '#3A3E46',
  'chart-text': '#FFFFFF',
  'voice-glow-blue': '#236EE8',
  'voice-glow-cyan': '#4DC3F4',
  'r-xs': '8px',
  'r-sm': '16px',
  'r-md': '14px',
  'r-lg': '26px',
  'r-xl': '22px',
  'r-blk': '20px',
  'r-composer': '30px',
  'r-pill': '999px',
  'sh1': '0 1px 2px rgba(0,0,0,.40)',
  'sh2': '0 8px 28px rgba(0,0,0,.50)',
  'sh3': '0 14px 40px rgba(0,0,0,.60)',
  'mask': 'rgba(0,0,0,.62)',
  'veil': 'rgba(14,15,18,.78)',
};

/// 浅色 · 身份色表（12 项）—— 对真源 §3 逐名逐值。
///
/// 六域身份色（物品 1 / 体重 3 / 记账 4 / 待办 5 / 笔记 6 / 习惯 7）；
/// 纪律同真源 §2：只作图标位底 / 描边 / 图形，不进任何文字通道。
/// AD-046：C2 图标纯黑后身份色只保留六入口 48px 图标位与结果卡 24px 徽章
/// 两处，值全部冻结不动（含 AD-043 裁决的浅记账 / 深体重两项）。
const AppTokenValues appTokenBatch9LightValues = <String, String>{
  'accent-1': '#3F8265',
  'accent-bg-1': '#E8F2EC',
  'accent-3': '#2B2B82',
  'accent-bg-3': '#E9E9F1',
  'accent-4': '#66658E',
  'accent-bg-4': '#F1EEE9',
  'accent-5': '#955D98',
  'accent-bg-5': '#EFEBEF',
  'accent-6': '#823553',
  'accent-bg-6': '#F4EBEF',
  'accent-7': '#597B32',
  'accent-bg-7': '#ECF1E3',
};

/// 深色 · 身份色表（12 项）—— 对真源 §3 逐名逐值。
const AppTokenValues appTokenBatch9DarkValues = <String, String>{
  'accent-1': '#3E9A6A',
  'accent-bg-1': '#1A241E',
  'accent-3': '#9E7DCC',
  'accent-bg-3': '#1B1B2B',
  'accent-4': '#C9A05E',
  'accent-bg-4': '#241F18',
  'accent-5': '#CE9BCF',
  'accent-bg-5': '#231B23',
  'accent-6': '#C85F88',
  'accent-bg-6': '#301A22',
  'accent-7': '#7FBC38',
  'accent-bg-7': '#1D2313',
};

/// 方向 B 旧令牌名 → C 令牌名（别名桥；映射依据 = 真源 §9）。
///
/// ⚠️ 过渡件：页面级调用点在页面波次改写为 C 名后**整表删除**。
/// 别名桥只做「名字解析」，值永远来自上方两张 C 值表——旧名消费点拿到
/// 的就是 C 值。`bg-grad` / `primary-grad`（停用渐变）不在桥内：
/// `gradient()` 解析只认 linear-gradient 串，且工程内零调用点。
const Map<String, String> appTokenLegacyNames = <String, String>{
  // 底色阶
  'bg2': 'bg',
  'surface': 'card',
  'surface-2': 'block',
  'surface-sunken': 'sw-off',
  'surface-note': 'block',
  // 文字
  'text-sub': 'sub',
  'text-disabled': 'faint',
  'hint': 'text-2',
  'label-bg': 'block2',
  'label-fg': 'text-2',
  // 主色族
  'primary': 'blue',
  'primary-deep': 'blue-d',
  'tag-bg': 'blue-bg',
  // 状态
  'danger-deep': 'danger',
  // 线与描边
  'line-2': 'line',
  'line-input': 'faint',
  'line-check': 'faint',
  'line-btn': 'faint',
  'line-mark': 'faint',
  'line-danger': 'danger',
  'line-warn': 'warn',
  'line-disabled': 'faint',
  'line-mark-warn': 'block2',
  'track-bg': 'block2',
  'chart-art': 'faint',
  // 身份色裁撤域（零引用；进桥只为映射完整）
  'accent-2': 'accent-1',
  'accent-bg-2': 'accent-bg-1',
  'accent-planned': 'block2',
  'accent-planned-bg': 'block2',
  // BMI 色阶（零引用，随 C 词汇裁撤）
  'band-1': 'block2',
  'band-2': 'block2',
  'band-3': 'block2',
  'band-4': 'block2',
  'band-5': 'block2',
  // 遮罩 / 阴影
  'mask-strong': 'mask',
  'shadow-e1': 'sh1',
  'shadow-e2': 'sh3',
  'shadow-e3': 'sh3',
  'shadow-e4': 'sh3',
  'shadow-seg': 'sh1',
  'shadow-card-legacy': 'sh1',
  'shadow-fab': 'sh2',
  'shadow-float': 'sh2',
};

/// 一套主题的令牌（源值 + 类型化读取）。
///
/// [AppTokens.light] / [AppTokens.dark] 是全局唯二实例；
/// 按 [Brightness] 选择见 [AppTokens.of]。
class AppTokenSet {
  /// 以源值表构造（仅供测试 / 校验脚本构造异常输入使用）。
  const AppTokenSet(this.id, this.values);

  /// 主题标识：`light` / `dark`。
  final String id;

  /// 令牌源值（基础表 38 ＋ 身份色表 12 = 50 项；值形态见文件头说明）。
  final AppTokenValues values;

  /// 取某个令牌的源值串；未登记的令牌名抛 [ArgumentError]。
  ///
  /// 先按 C 名直查；未命中再经 [appTokenLegacyNames] 别名桥解析（B 旧名）。
  String raw(String name) {
    final value = values[name] ?? values[appTokenLegacyNames[name]];
    if (value == null) {
      throw ArgumentError.value(name, 'name', '未登记的令牌名（$id 主题）');
    }
    return value;
  }

  /// 颜色令牌（单 hex 值）→ [Color]。
  Color color(String name) => parseHexColor(raw(name));

  /// 遮罩 / 面纱令牌（rgba 值）→ [Color]（含 alpha）。
  Color mask(String name) => parseRgbaColor(raw(name));

  /// 渐变令牌 → [LinearGradient]（方向 C 真源无渐变值；保留解析口）。
  LinearGradient gradient(String name) => parseLinearGradient(raw(name));

  /// 阴影令牌（整串值）→ [List<BoxShadow>]（整串解析，见 token_value.dart）。
  List<BoxShadow> shadow(String name) => parseShadowToken(raw(name));

  /// 圆角令牌（px 值）→ [Radius]。
  Radius radius(String name) => Radius.circular(parsePixel(raw(name)));
}

/// 令牌入口：浅色 / 深色两套。
class AppTokens {
  const AppTokens._();

  /// 浅色运行时取值表 = 基础表 ∪ 身份色表（真源 §2 ∪ §3 ∪ §4）。
  static const AppTokenValues _lightValues = <String, String>{
    ...appTokenLightValues,
    ...appTokenBatch9LightValues,
  };

  /// 深色运行时取值表 = 基础表 ∪ 身份色表（真源 §2 ∪ §3 ∪ §4）。
  static const AppTokenValues _darkValues = <String, String>{
    ...appTokenDarkValues,
    ...appTokenBatch9DarkValues,
  };

  /// 浅色令牌集（真源 §2 / §3 / §4 浅色列）。
  static const AppTokenSet light = AppTokenSet('light', _lightValues);

  /// 深色令牌集（真源 §2 / §3 / §4 深色列）。
  static const AppTokenSet dark = AppTokenSet('dark', _darkValues);

  /// 按 [Brightness] 取对应令牌集。
  static AppTokenSet of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  /// 全部令牌名（基础表 38 ＋ 身份色表 12 = 50；键序 = 本文件声明序）。
  static List<String> get names => _lightValues.keys.toList(growable: false);
}

/// 间距尺度常量——**不计入 50 项令牌**（真源 §6）。
///
/// px 值：4 / 8 / 12 / 16 / 20 / 24 / 28 / 32。
class AppSpacing {
  const AppSpacing._();

  /// `sp1` = 4px（图标与文字的间距、chip 内微间距）。
  static const double sp1 = 4;

  /// `sp2` = 8px（元素内间距、标签间隙）。
  static const double sp2 = 8;

  /// `sp3` = 12px（卡片内元素间距、统计卡间距）。
  static const double sp3 = 12;

  /// `sp4` = 16px（页面左右边距、卡片内边距）。
  static const double sp4 = 16;

  /// `sp5` = 20px（卡片内边距纵向）。
  static const double sp5 = 20;

  /// `sp6` = 24px（区块间距·紧）。
  static const double sp6 = 24;

  /// `sp7` = 28px（区块间距）。
  static const double sp7 = 28;

  /// `sp8` = 32px（区块间距·松、页面顶部留白）。
  static const double sp8 = 32;
}

/// 字阶层级的一档规格（真源 §6 字阶表）。
class FontLevel {
  /// 构造字阶层级。
  const FontLevel({
    required this.size,
    required this.weight,
    required this.lineHeight,
    required this.letterSpacing,
  });

  /// 字号（px）。
  final double size;

  /// 字重。
  final FontWeight weight;

  /// 行高（倍数）。
  final double lineHeight;

  /// 字距（em）。
  final double letterSpacing;
}

/// 字阶层级（真源 §6）——**不计入 50 项令牌**，共 10 级（方向 C 重排）。
///
/// 方向 C 的改值：`h1` 22/700 → 18/600（页面标题，AppBar 全局居中）；
/// `h3` 18/600 → 24/700（对象标题）；`body` 16/1.60 → 17/1.65；
/// `micro` 12/500 → 13/500；`num` 32 → 26、`numLarge` 44 → 32
/// （收进 C 的「大数字 26–32/700」区间）；新增 `rowTitle` 17/500。
/// 删除 `h2`（衬线品牌字）与 `eyebrow`（零调用点）；AD-046 去衬线裁决后
/// 全应用无衬线，`FontLevel` 不再带衬线位。
class AppFontScale {
  const AppFontScale._();

  /// 无衬线字体栈（正文与标题；真源 §6）。
  static const List<String> sansStack = <String>[
    'Inter',
    '-apple-system',
    'BlinkMacSystemFont',
    'PingFang SC',
    'Helvetica Neue',
    'Microsoft YaHei',
    'sans-serif',
  ];

  /// Display —— 无衬线 34px / 700 / 行高 1.2 / 字距 .01em（值不变）。
  static const FontLevel display = FontLevel(
    size: 34,
    weight: FontWeight.w700,
    lineHeight: 1.2,
    letterSpacing: 0.01,
  );

  /// H1 页面标题 —— 无衬线 18px / 600 / 行高 1.30 / 字距 0（AppBar 居中）。
  static const FontLevel h1 = FontLevel(
    size: 18,
    weight: FontWeight.w600,
    lineHeight: 1.30,
    letterSpacing: 0,
  );

  /// H3 对象标题 —— 无衬线 24px / 700 / 行高 1.30 / 字距 0。
  static const FontLevel h3 = FontLevel(
    size: 24,
    weight: FontWeight.w700,
    lineHeight: 1.30,
    letterSpacing: 0,
  );

  /// RowTitle 行标题 —— 无衬线 17px / 500 / 行高 1.40 / 字距 0（新增档）。
  static const FontLevel rowTitle = FontLevel(
    size: 17,
    weight: FontWeight.w500,
    lineHeight: 1.40,
    letterSpacing: 0,
  );

  /// Body 正文 —— 无衬线 17px / 400 / 行高 1.65。
  static const FontLevel body = FontLevel(
    size: 17,
    weight: FontWeight.w400,
    lineHeight: 1.65,
    letterSpacing: 0,
  );

  /// Body-S 次文字 —— 无衬线 14px / 400 / 行高 1.50。
  static const FontLevel bodySmall = FontLevel(
    size: 14,
    weight: FontWeight.w400,
    lineHeight: 1.50,
    letterSpacing: 0,
  );

  /// Micro 胶囊 / 时间戳 —— 无衬线 13px / 500 / 行高 1.40。
  static const FontLevel micro = FontLevel(
    size: 13,
    weight: FontWeight.w500,
    lineHeight: 1.40,
    letterSpacing: 0,
  );

  /// Action 动作钮文字 —— 无衬线 13px / 600 / 行高 1.2（值不变）。
  ///
  /// 只给结果卡 / 候选卡的动作钮，钉在 design-spec §2.3 的「13/600」，不随
  /// `bodySmall` 变大。
  static const FontLevel action = FontLevel(
    size: 13,
    weight: FontWeight.w600,
    lineHeight: 1.2,
    letterSpacing: 0,
  );

  /// Num 大数字 —— 无衬线 26px / 700 / 行高 1.2（tabular-nums 必需）。
  static const FontLevel num = FontLevel(
    size: 26,
    weight: FontWeight.w700,
    lineHeight: 1.2,
    letterSpacing: 0,
  );

  /// Num-L 特大数字 —— 无衬线 32px / 700 / 行高 1.1（tabular-nums 必需）。
  static const FontLevel numLarge = FontLevel(
    size: 32,
    weight: FontWeight.w700,
    lineHeight: 1.1,
    letterSpacing: 0,
  );
}
