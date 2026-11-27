// ============================================================================
// app_tokens.dart —— 设计令牌单源（工程内唯一实现载体）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-4（主题令牌映射）
// 源文档：docs/requirements/project/prototypes/design-tokens.md
//         · 浅色 71 值 = §2.1「原型端 :root{}」
//         · 深色 71 值 = 附录 B.2「Android 深色令牌集」
//
// 【单源纪律】（development-plan.md §1.4）
//   工程内 **本文件是令牌的唯一实现载体**；规范/原型内不得再抄第三份色值表。
//   一致性由校验脚本 `tool/check_tokens.dart` 对源文档**逐名逐值**核对保证
//   （71 令牌名 × light/dark = 71×2 值），批 0 与每次令牌变更时跑。
//
// 【值形态】
//   71 个令牌 = 53 色（单 hex）+ 2 遮罩（rgba）+ 2 渐变（linear-gradient）
//              + 8 阴影（整串）+ 6 圆角（px）
//   · 阴影令牌是**整串**（design-tokens §2.5：替换时必须整串匹配）→ 本文件原样保留
//     源串，解析在 token_value.dart 内做，**不做拆分再重组**。
//   · 渐变两端实色、无中间透明（B.0 约束 2/3）。
//   · 间距 `--sp-1..8` 与字阶 `--fs-*` 属**尺度常量**，不计入 71（§2.7），
//     同文件组给出（AppSpacing / AppFontScale）。
//
// 【深色角色翻转提醒】（附录 B.3，最易错）
//   · `--primary` 暗色为**中亮紫实底**（白字 6.25:1），不是深梅紫。
//   · `--primary-deep` 暗色为**亮紫文字/描边**，**不作实底**（白字仅 2.36:1）。
//   · `--danger` / `--warn` / `--ok` 暗色为**浅字 on 深染底**。
//   · 深底纯白字恒写字面量 `#FFFFFF`（B.3 末行），不用半透明白。
//
// 【生成说明】
//   基表（71 令牌）由 design-tokens.md §2.1 / 附录 B.2 **机械抽取**生成，
//   禁止手工编辑值——改值应改源文档后重跑 `tool/check_tokens.dart` 校验。
//
// 【批 9 令牌增量】（design-spec §1.5 · 2026-11-26-b9-3，唯一令牌增量）
//   笔记 / 习惯域专属强调色 4 令牌：accent-6 / accent-7 / accent-bg-6 / accent-bg-7。
//   · 登记值以 design-spec §1.5 为准（design-tokens.md 真源**下轮同步**，
//     同步前以该节为准；同步后并回基表并重跑校验脚本）；
//   · 增量单独登记在 `appTokenBatch9*Values`，**不混入 71 令牌基表** →
//     `tool/check_tokens.dart` 的 71×2 逐名逐值核对不受影响、保持绿灯；
//   · [AppTokens.light] / [AppTokens.dark] 的**运行时取值表** = 基表 ∪ 增量表
//     （75 名）；既有 71 令牌一个值不改（§0 纪律）。
// ============================================================================

import 'package:flutter/foundation.dart' show Brightness;
import 'package:flutter/painting.dart';

import 'token_value.dart';

/// 令牌值表：令牌名 → 源文档原始值串。
///
/// 令牌名 = design-tokens.md 的 CSS 变量名去掉 `--` 前缀
/// （例：`--bg` → `bg`、`--shadow-e1` → `shadow-e1`、`--r-xs` → `r-xs`）。
typedef AppTokenValues = Map<String, String>;

/// 浅色令牌源值（71 项）—— 对 design-tokens.md §2.1「原型端 :root{}」逐名逐值。
const AppTokenValues appTokenLightValues = <String, String>{
  'bg': '#f5f0e8',
  'bg2': '#efe8dc',
  'bg-grad': 'linear-gradient(180deg,#f5f0e8 0%,#efe8dc 100%)',
  'surface': '#fffdfa',
  'surface-2': '#faf7f2',
  'surface-sunken': '#f2ece3',
  'surface-note': '#f3e9d8',
  'primary': '#4d3045',
  'primary-deep': '#3d2537',
  'primary-grad': 'linear-gradient(135deg,#4d3045,#3d2537)',
  'tag-bg': '#e8dfe5',
  'label-bg': '#efe9e0',
  'label-fg': '#6b6157',
  'text': '#29251f',
  'text-2': '#4a443c',
  'text-sub': '#6a635a',
  'text-disabled': '#6a635b',
  'hint': '#6b5a48',
  'danger': '#a5463d',
  'danger-bg': '#f3dfd6',
  'danger-deep': '#8f3d33',
  'warn': '#7e5e34',
  'warn-bg': '#f7ecdb',
  'ok': '#436d54',
  'ok-bg': '#dfe8df',
  'line': '#ded5c8',
  'line-2': '#e8dfd1',
  'line-input': '#917d6d',
  'line-check': '#917d6d',
  'line-btn': '#917d6d',
  'line-mark': '#917d6d',
  'line-danger': '#b96c5c',
  'line-warn': '#dcc9a8',
  'line-disabled': '#cdc2b4',
  'line-mark-warn': '#c3b8a8',
  'track-bg': '#eee7dd',
  'chart-art': '#cdc2b4',
  'chart-text': '#FFFFFF',
  'band-1': '#f2ece3',
  'band-2': '#e5dccf',
  'band-3': '#d5c8b6',
  'band-4': '#c2b19b',
  'band-5': '#a8997f',
  'accent-1': '#3F8265',
  'accent-2': '#3C7E9A',
  'accent-3': '#2B2B82',
  'accent-4': '#8A6A2F',
  'accent-5': '#955D98',
  'accent-bg-1': '#E8F2EC',
  'accent-bg-2': '#EAEFF1',
  'accent-bg-3': '#E9E9F1',
  'accent-bg-4': '#F1EEE9',
  'accent-bg-5': '#EFEBEF',
  'accent-planned': '#C6D2CB',
  'accent-planned-bg': '#F1F5F2',
  'mask': 'rgba(41,37,31,.35)',
  'mask-strong': 'rgba(41,37,31,.42)',
  'r-xs': '8px',
  'r-sm': '12px',
  'r-md': '16px',
  'r-lg': '20px',
  'r-xl': '22px',
  'r-pill': '999px',
  'shadow-e1': '0 1px 2px rgba(63,48,36,.05)',
  'shadow-e2': '0 4px 16px rgba(63,48,36,.08)',
  'shadow-e3': '0 10px 22px rgba(63,48,36,.24)',
  'shadow-e4': '0 16px 40px rgba(63,48,36,.10)',
  'shadow-seg': '0 2px 6px rgba(63,48,36,.08)',
  'shadow-card-legacy': '0 4px 18px rgba(63,48,36,.06)',
  'shadow-fab': '0 8px 20px rgba(63,48,36,.28)',
  'shadow-float': '0 8px 24px rgba(63,48,36,.22)',
};

/// 深色令牌源值（71 项）—— 对 design-tokens.md 附录 B.2「Android 深色令牌集」逐名逐值。
const AppTokenValues appTokenDarkValues = <String, String>{
  'bg': '#1C1917',
  'bg2': '#171410',
  'bg-grad': 'linear-gradient(180deg,#1C1917 0%,#171410 100%)',
  'surface': '#262220',
  'surface-2': '#211D1B',
  'surface-sunken': '#191615',
  'surface-note': '#3A2E24',
  'primary': '#7A5570',
  'primary-deep': '#C89BC0',
  'primary-grad': 'linear-gradient(135deg,#7A5570,#5E3F58)',
  'tag-bg': '#3A2C36',
  'label-bg': '#2C2A27',
  'label-fg': '#C6BCAE',
  'text': '#F0EAE1',
  'text-2': '#DED5C8',
  'text-sub': '#BCB2A4',
  'text-disabled': '#ADA399',
  'hint': '#C9B49A',
  'danger': '#E08C82',
  'danger-bg': '#3A2320',
  'danger-deep': '#F2ABA1',
  'warn': '#E0B27A',
  'warn-bg': '#46351A',
  'ok': '#8FC3A0',
  'ok-bg': '#22322A',
  'line': '#332E29',
  'line-2': '#3B342E',
  'line-input': '#9A8E80',
  'line-check': '#9A8E80',
  'line-btn': '#9A8E80',
  'line-mark': '#9A8E80',
  'line-danger': '#C98074',
  'line-warn': '#6B5A3E',
  'line-disabled': '#4A423A',
  'line-mark-warn': '#5A4E42',
  'track-bg': '#2A2624',
  'chart-art': '#4A423B',
  'chart-text': '#FFFFFF',
  'band-1': '#2E2823',
  'band-2': '#3C342C',
  'band-3': '#4E4339',
  'band-4': '#635548',
  'band-5': '#7C6C5C',
  'accent-1': '#3E9A6A',
  'accent-2': '#7FBBD3',
  'accent-3': '#6364CF',
  'accent-4': '#C9A05E',
  'accent-5': '#CE9BCF',
  'accent-bg-1': '#1A241E',
  'accent-bg-2': '#152128',
  'accent-bg-3': '#1B1B2B',
  'accent-bg-4': '#241F18',
  'accent-bg-5': '#231B23',
  'accent-planned': '#7E9C8A',
  'accent-planned-bg': '#1E2622',
  'mask': 'rgba(8,6,5,.62)',
  'mask-strong': 'rgba(4,3,2,.78)',
  'r-xs': '8px',
  'r-sm': '12px',
  'r-md': '16px',
  'r-lg': '20px',
  'r-xl': '22px',
  'r-pill': '999px',
  'shadow-e1': '0 1px 2px rgba(0,0,0,.45)',
  'shadow-e2': '0 4px 16px rgba(0,0,0,.50)',
  'shadow-e3': '0 10px 22px rgba(0,0,0,.60)',
  'shadow-e4': '0 16px 40px rgba(0,0,0,.55)',
  'shadow-seg': '0 2px 6px rgba(0,0,0,.45)',
  'shadow-card-legacy': '0 4px 18px rgba(0,0,0,.45)',
  'shadow-fab': '0 8px 20px rgba(0,0,0,.65)',
  'shadow-float': '0 8px 24px rgba(0,0,0,.62)',
};

/// 批 9 增量 · 浅色值（4 项）—— 对 design-spec §1.5（2026-11-26-b9-3）逐名逐值。
///
/// 笔记（莓红）/ 习惯（苔绿）域专属强调色；纪律沿既有身份色：只作图标底 /
/// 描边 / 图形，不进任何文字通道。真源 design-tokens.md 同步前以 §1.5 为准。
const AppTokenValues appTokenBatch9LightValues = <String, String>{
  'accent-6': '#823553',
  'accent-bg-6': '#F4EBEF',
  'accent-7': '#597B32',
  'accent-bg-7': '#ECF1E3',
};

/// 批 9 增量 · 深色值（4 项）—— 对 design-spec §1.5（2026-11-26-b9-3）逐名逐值。
const AppTokenValues appTokenBatch9DarkValues = <String, String>{
  'accent-6': '#C85F88',
  'accent-bg-6': '#301A22',
  'accent-7': '#7FBC38',
  'accent-bg-7': '#1D2313',
};

/// 一套主题的令牌（源值 + 类型化读取）。
///
/// [AppTokens.light] / [AppTokens.dark] 是全局唯二实例；
/// 按 [Brightness] 选择见 [AppTokens.of]。
class AppTokenSet {
  /// 以源值表构造（仅供测试/校验脚本构造异常输入使用）。
  const AppTokenSet(this.id, this.values);

  /// 主题标识：`light` / `dark`。
  final String id;

  /// 令牌源值（71 基表 ＋ 批 9 增量 4 项；值形态见文件头说明）。
  final AppTokenValues values;

  /// 取某个令牌的源值串；未登记的令牌名抛 [ArgumentError]。
  String raw(String name) {
    final value = values[name];
    if (value == null) {
      throw ArgumentError.value(name, 'name', '未登记的令牌名（$id 主题）');
    }
    return value;
  }

  /// 颜色令牌（53 个单 hex 值）→ [Color]。
  Color color(String name) => parseHexColor(raw(name));

  /// 遮罩令牌（2 个 rgba 值）→ [Color]（含 alpha）。
  Color mask(String name) => parseRgbaColor(raw(name));

  /// 渐变令牌（2 个 linear-gradient 值）→ [LinearGradient]。
  LinearGradient gradient(String name) => parseLinearGradient(raw(name));

  /// 阴影令牌（8 个整串值）→ [List<BoxShadow>]（整串解析，见 token_value.dart）。
  List<BoxShadow> shadow(String name) => parseShadowToken(raw(name));

  /// 圆角令牌（6 个 px 值）→ [Radius]。
  Radius radius(String name) => Radius.circular(parsePixel(raw(name)));
}

/// 令牌入口：浅色 / 深色两套。
class AppTokens {
  const AppTokens._();

  /// 浅色运行时取值表 = 71 令牌基表 ∪ 批 9 增量表（design-spec §1.5）。
  static const AppTokenValues _lightValues = <String, String>{
    ...appTokenLightValues,
    ...appTokenBatch9LightValues,
  };

  /// 深色运行时取值表 = 71 令牌基表 ∪ 批 9 增量表（design-spec §1.5）。
  static const AppTokenValues _darkValues = <String, String>{
    ...appTokenDarkValues,
    ...appTokenBatch9DarkValues,
  };

  /// 浅色令牌集（design-tokens.md §2.1 ＋ 批 9 §1.5 增量）。
  static const AppTokenSet light = AppTokenSet('light', _lightValues);

  /// 深色令牌集（design-tokens.md 附录 B.2 ＋ 批 9 §1.5 增量）。
  static const AppTokenSet dark = AppTokenSet('dark', _darkValues);

  /// 按 [Brightness] 取对应令牌集。
  static AppTokenSet of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  /// 全部令牌名（71 基表 ＋ 4 批 9 增量；浅色表键序 = 源文档声明序）。
  static List<String> get names =>
      _lightValues.keys.toList(growable: false);
}

/// 间距尺度常量（`--sp-1..8`）——**不计入 71 令牌**（design-tokens §2.7）。
///
/// px 值：4 / 8 / 12 / 16 / 20 / 24 / 28 / 32。
class AppSpacing {
  const AppSpacing._();

  /// `--sp-1` = 4px（图标与文字的间距、chip 内微间距）。
  static const double sp1 = 4;

  /// `--sp-2` = 8px（元素内间距、标签间隙）。
  static const double sp2 = 8;

  /// `--sp-3` = 12px（卡片内元素间距、统计卡间距）。
  static const double sp3 = 12;

  /// `--sp-4` = 16px（页面左右边距、卡片内边距）。
  static const double sp4 = 16;

  /// `--sp-5` = 20px（卡片内边距纵向）。
  static const double sp5 = 20;

  /// `--sp-6` = 24px（区块间距·紧）。
  static const double sp6 = 24;

  /// `--sp-7` = 28px（区块间距）。
  static const double sp7 = 28;

  /// `--sp-8` = 32px（区块间距·松、页面顶部留白）。
  static const double sp8 = 32;
}

/// 字阶层级的一档规格（design-tokens §4.1 层级表）。
class FontLevel {
  /// 构造字阶层级。
  const FontLevel({
    required this.size,
    required this.weight,
    required this.lineHeight,
    required this.letterSpacing,
    required this.serif,
  });

  /// 字号（px）。
  final double size;

  /// 字重。
  final FontWeight weight;

  /// 行高（倍数）。
  final double lineHeight;

  /// 字距（em）。
  final double letterSpacing;

  /// 是否用衬线字体栈（design-tokens §4.3：标题用衬线，正文不用）。
  final bool serif;
}

/// 字阶层级（design-tokens §4.1 层级表）——**不计入 71 令牌**（§2.7）。
///
/// ⚠️ §2.7 的令牌表头写「字阶 `--fs-*` 8 档」，但同条注明
///    「字阶以 §4.1 层级表为准（原视觉定稿 §6.1 的 8 档表已随快照归档，不再作为规格）」；
///    §4.1 实际列出 **10 级**。此处以 §4.1 为准（10 级），差异已登记。
class AppFontScale {
  const AppFontScale._();

  /// 衬线字体栈（标题专用；design-tokens §4.2，含 Android 可落的回退）。
  static const List<String> serifStack = <String>[
    'Songti SC',
    'STSong',
    'Noto Serif SC',
    'Georgia',
    'Times New Roman',
    'serif',
  ];

  /// 无衬线字体栈（正文；design-tokens §4.2）。
  static const List<String> sansStack = <String>[
    'Inter',
    '-apple-system',
    'BlinkMacSystemFont',
    'PingFang SC',
    'Helvetica Neue',
    'Microsoft YaHei',
    'sans-serif',
  ];

  /// Display —— 衬线 34px / 700 / 行高 1.2 / 字距 .01em。
  static const FontLevel display = FontLevel(
    size: 34,
    weight: FontWeight.w700,
    lineHeight: 1.2,
    letterSpacing: 0.01,
    serif: true,
  );

  /// H1 页面主标题 —— 衬线 25px / 700 / 行高 1.25 / 字距 .02em。
  static const FontLevel h1 = FontLevel(
    size: 25,
    weight: FontWeight.w700,
    lineHeight: 1.25,
    letterSpacing: 0.02,
    serif: true,
  );

  /// H2 区块标题 —— 衬线 20px / 700 / 行高 1.35 / 字距 .01em。
  static const FontLevel h2 = FontLevel(
    size: 20,
    weight: FontWeight.w700,
    lineHeight: 1.35,
    letterSpacing: 0.01,
    serif: true,
  );

  /// H3 卡片标题 —— 衬线 17px / 700 / 行高 1.35 / 字距 .01em。
  static const FontLevel h3 = FontLevel(
    size: 17,
    weight: FontWeight.w700,
    lineHeight: 1.35,
    letterSpacing: 0.01,
    serif: true,
  );

  /// Eyebrow 小标签 —— 无衬线 10px / 700 / 行高 1.2 / 字距 .18em。
  static const FontLevel eyebrow = FontLevel(
    size: 10,
    weight: FontWeight.w700,
    lineHeight: 1.2,
    letterSpacing: 0.18,
    serif: false,
  );

  /// Body 正文 —— 无衬线 15px / 400 / 行高 1.55。
  static const FontLevel body = FontLevel(
    size: 15,
    weight: FontWeight.w400,
    lineHeight: 1.55,
    letterSpacing: 0,
    serif: false,
  );

  /// Body-S 次正文 —— 无衬线 13px / 400 / 行高 1.5。
  static const FontLevel bodySmall = FontLevel(
    size: 13,
    weight: FontWeight.w400,
    lineHeight: 1.5,
    letterSpacing: 0,
    serif: false,
  );

  /// Micro 徽标 —— 无衬线 11px / 500 / 行高 1.4。
  static const FontLevel micro = FontLevel(
    size: 11,
    weight: FontWeight.w500,
    lineHeight: 1.4,
    letterSpacing: 0,
    serif: false,
  );

  /// Num 大数字 —— 无衬线 32px / 700 / 行高 1.1（tabular-nums 必需）。
  static const FontLevel num = FontLevel(
    size: 32,
    weight: FontWeight.w700,
    lineHeight: 1.1,
    letterSpacing: 0,
    serif: false,
  );

  /// Num-L 超大数字 —— 无衬线 44px / 700 / 行高 1.0（tabular-nums 必需）。
  static const FontLevel numLarge = FontLevel(
    size: 44,
    weight: FontWeight.w700,
    lineHeight: 1.0,
    letterSpacing: 0,
    serif: false,
  );
}
