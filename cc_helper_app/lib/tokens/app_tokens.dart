// ============================================================================
// app_tokens.dart —— 设计令牌单源（工程内唯一实现载体）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-4（主题令牌映射）
// 源文档（唯一设计真源）：docs/android/design/android-design-tokens.md —— 方向 B「清透钴蓝」
//         · 基础表 73 项 = §2 基础色（55）∪ §4 非颜色（18）
//           → 本文件 `appTokenLightValues` / `appTokenDarkValues`
//         · 身份色表 4 项 = §3 身份色（accent-6 / accent-bg-6 / accent-7 / accent-bg-7）
//           → 本文件 `appTokenBatch9LightValues` / `appTokenBatch9DarkValues`
//           （常量名沿用历史，内容已并入真源 §3；不再是「增量」）
//         · 运行时取值表 = 基础表 ∪ 身份色表 = 77 项
//           = 59 个颜色令牌（55 基础色 + 4 身份色）+ 18 个非颜色令牌
//
// 【单源纪律】（development-plan.md §1.4）
//   工程内 **本文件是令牌的唯一实现载体**；规范 / 原型内不得再抄第二份色值表。
//   一致性由守卫 `tool/check_tokens.dart` 对真源**逐名逐值**核对保证
//   （77 项 × light / dark = 77×2 值；缺名 / 多名 / 值不符一律非零退出），
//   `tool/check_contrast.dart` 只读真源做对比度与色差判定，
//   `tool/scan_bare_colors.dart` 保证 lib/ 其它文件不写裸色值。
//
// 【值形态】
//   18 个非颜色令牌 = 2 遮罩（rgba）+ 2 渐变（linear-gradient）
//                   + 8 阴影（整串）+ 6 圆角（px）
//   · 阴影令牌是**整串**（真源 §4：替换时必须整串匹配）→ 本文件原样保留
//     源串，解析在 token_value.dart 内做，**不做拆分再重组**。
//   · 两条渐变已停用（两端同色平涂，工程内零引用），名称保留。
//   · 间距 `AppSpacing` 与字阶 `AppFontScale` 属**尺度常量**，不计入 77 项
//     （真源 §6），同文件组给出。
//
// 【AD-043】浅色记账身份色 #66658E；深色体重身份色 #9E7DCC。
//   两值经用户选择并记入决定台账；浅色记账对 warn、深色体重对 primary
//   的标准 OKLab 区分度由 tool/check_contrast.dart 守卫复验。
//
// 【深色角色翻转提醒】（真源 §1，最易错）
//   · `primary` 两套主题都是**实底 ＋ 纯白字**（深色稍亮）；`chart-text` 恒为纯白。
//   · `primary-deep` 只作文字 / 图标 / 焦点环，深色**不作实底**。
//   · `danger` / `warn` / `ok` 深色是**亮字**，不作实底（浅色 `danger` 兼未读角标实底）。
//   · `surface-sunken` 在两套主题里都**比 `surface` 暗**（语义不翻转）。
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
/// 令牌名 = 真源表格第一列（例：`bg`、`surface-sunken`、`shadow-e1`、`r-xs`）。
typedef AppTokenValues = Map<String, String>;

/// 浅色 · 基础表（73 项）—— 对真源 §2 基础色 ∪ §4 非颜色逐名逐值。
const AppTokenValues appTokenLightValues = <String, String>{
  'bg': '#FBFCFE',
  'bg2': '#F3F5FA',
  'bg-grad': 'linear-gradient(180deg,#FBFCFE 0%,#FBFCFE 100%)',
  'surface': '#ECF1FA',
  'surface-2': '#DFE6F3',
  'surface-sunken': '#D0D9E8',
  'surface-note': '#F5F0E6',
  'primary': '#2563EB',
  'voice-glow-blue': '#236EE8',
  'voice-glow-cyan': '#4DC3F4',
  'primary-deep': '#1E40AF',
  'primary-grad': 'linear-gradient(135deg,#2563EB,#2563EB)',
  'tag-bg': '#DCE6FB',
  'label-bg': '#D9DEE8',
  'label-fg': '#454D5C',
  'text': '#151922',
  'text-2': '#343B48',
  'text-sub': '#4A5262',
  'text-disabled': '#545C6C',
  'hint': '#6B5B47',
  'danger': '#B3261E',
  'danger-bg': '#F9E3E0',
  'danger-deep': '#8A1C16',
  'warn': '#855000',
  'warn-bg': '#FBEDCF',
  'ok': '#176A41',
  'ok-bg': '#DCF0E3',
  'line': '#C5CCDA',
  'line-2': '#CFD6E2',
  'line-input': '#667085',
  'line-check': '#667085',
  'line-btn': '#667085',
  'line-mark': '#667085',
  'line-danger': '#A85A52',
  'line-warn': '#E7C78E',
  'line-disabled': '#BFC5D0',
  'line-mark-warn': '#D9CDB6',
  'track-bg': '#DCE1EA',
  'chart-art': '#C5CBD7',
  'chart-text': '#FFFFFF',
  'band-1': '#E4E8F0',
  'band-2': '#D4DAE6',
  'band-3': '#C0C8D7',
  'band-4': '#A8B2C3',
  'band-5': '#8A96AA',
  'accent-1': '#3F8265',
  'accent-2': '#3C7E9A',
  'accent-3': '#2B2B82',
  'accent-4': '#66658E',
  'accent-5': '#955D98',
  'accent-bg-1': '#E8F2EC',
  'accent-bg-2': '#EAEFF1',
  'accent-bg-3': '#E9E9F1',
  'accent-bg-4': '#F1EEE9',
  'accent-bg-5': '#EFEBEF',
  'accent-planned': '#C6D2CB',
  'accent-planned-bg': '#F1F5F2',
  'mask': 'rgba(16,24,40,.35)',
  'mask-strong': 'rgba(16,24,40,.42)',
  'r-xs': '8px',
  'r-sm': '12px',
  'r-md': '16px',
  'r-lg': '20px',
  'r-xl': '28px',
  'r-pill': '999px',
  'shadow-e1': '0 1px 2px rgba(24,39,77,.05)',
  'shadow-e2': '0 4px 16px rgba(24,39,77,.08)',
  'shadow-e3': '0 10px 22px rgba(24,39,77,.24)',
  'shadow-e4': '0 16px 40px rgba(24,39,77,.10)',
  'shadow-seg': '0 2px 6px rgba(24,39,77,.08)',
  'shadow-card-legacy': '0 4px 18px rgba(24,39,77,.06)',
  'shadow-fab': '0 8px 20px rgba(24,39,77,.28)',
  'shadow-float': '0 8px 24px rgba(24,39,77,.22)',
};

/// 深色 · 基础表（73 项）—— 对真源 §2 基础色 ∪ §4 非颜色逐名逐值。
const AppTokenValues appTokenDarkValues = <String, String>{
  'bg': '#12141A',
  'bg2': '#0E1015',
  'bg-grad': 'linear-gradient(180deg,#12141A 0%,#12141A 100%)',
  'surface': '#1C2029',
  'surface-2': '#262B36',
  'surface-sunken': '#171A21',
  'surface-note': '#2C2621',
  'primary': '#3D6DED',
  'voice-glow-blue': '#236EE8',
  'voice-glow-cyan': '#4DC3F4',
  'primary-deep': '#9FBCFF',
  'primary-grad': 'linear-gradient(135deg,#3D6DED,#3D6DED)',
  'tag-bg': '#1E2B4C',
  'label-bg': '#2C323E',
  'label-fg': '#C6CCD8',
  'text': '#EEF1F6',
  'text-2': '#D4D9E2',
  'text-sub': '#AFB6C3',
  'text-disabled': '#9EA6B6',
  'hint': '#D2C0A4',
  'danger': '#FFB4AB',
  'danger-bg': '#55201B',
  'danger-deep': '#FFDAD5',
  'warn': '#FFC96B',
  'warn-bg': '#463712',
  'ok': '#7FDBA1',
  'ok-bg': '#1C3A2A',
  'line': '#353B48',
  'line-2': '#2E3440',
  'line-input': '#98A1B3',
  'line-check': '#98A1B3',
  'line-btn': '#98A1B3',
  'line-mark': '#98A1B3',
  'line-danger': '#F08C82',
  'line-warn': '#6E5A36',
  'line-disabled': '#4A5160',
  'line-mark-warn': '#5A4E42',
  'track-bg': '#272D38',
  'chart-art': '#3E4552',
  'chart-text': '#FFFFFF',
  'band-1': '#1A1E27',
  'band-2': '#2A303C',
  'band-3': '#3C4452',
  'band-4': '#525C6C',
  'band-5': '#6E7A8C',
  'accent-1': '#3E9A6A',
  'accent-2': '#7FBBD3',
  'accent-3': '#9E7DCC',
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
  'r-xl': '28px',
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

/// 浅色 · 身份色表（4 项）—— 对真源 §3 逐名逐值。
///
/// 笔记（莓红）/ 习惯（苔绿）域专属强调色；纪律同 `accent-1..5`：只作图标底 /
/// 描边 / 图形，不进任何文字通道。常量名沿用批 9 交付时的历史名，值以真源 §3 为准。
const AppTokenValues appTokenBatch9LightValues = <String, String>{
  'accent-6': '#823553',
  'accent-bg-6': '#F4EBEF',
  'accent-7': '#597B32',
  'accent-bg-7': '#ECF1E3',
};

/// 深色 · 身份色表（4 项）—— 对真源 §3 逐名逐值。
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
  /// 以源值表构造（仅供测试 / 校验脚本构造异常输入使用）。
  const AppTokenSet(this.id, this.values);

  /// 主题标识：`light` / `dark`。
  final String id;

  /// 令牌源值（基础表 73 ＋ 身份色表 4 = 77 项；值形态见文件头说明）。
  final AppTokenValues values;

  /// 取某个令牌的源值串；未登记的令牌名抛 [ArgumentError]。
  String raw(String name) {
    final value = values[name];
    if (value == null) {
      throw ArgumentError.value(name, 'name', '未登记的令牌名（$id 主题）');
    }
    return value;
  }

  /// 颜色令牌（59 个单 hex 值）→ [Color]。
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

  /// 全部令牌名（基础表 73 ＋ 身份色表 4 = 77；键序 = 本文件声明序）。
  static List<String> get names => _lightValues.keys.toList(growable: false);
}

/// 间距尺度常量——**不计入 77 项令牌**（真源 §6）。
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

  /// 是否用衬线字体栈（真源 §6：仅品牌字 `h2` 会在运行时使用）。
  final bool serif;
}

/// 字阶层级（真源 §6）——**不计入 77 项令牌**，共 11 级（方向 B 新增 `action`）。
///
/// 方向 B 的改值：`h1` 25/700 衬线 → 22/700 无衬线；`h3` 17/700 衬线 →
/// 18/600 无衬线；`body` 15 → 16；`bodySmall` 13 → 14；`micro` 11 → 12。
/// 其中 `h1` / `h3` 去衬线依据 AD-042 明确授权的 B 字体范围「衬线只留品牌字 CC Helper」；
/// 不设页标题衬线回退，若要扩大衬线范围须另行授权。
class AppFontScale {
  const AppFontScale._();

  /// 衬线字体栈（仅品牌字 `h2` 使用；真源 §6，含 Android 可落的回退）。
  static const List<String> serifStack = <String>[
    'Songti SC',
    'STSong',
    'Noto Serif SC',
    'Georgia',
    'Times New Roman',
    'serif',
  ];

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

  /// Display —— 无衬线 34px / 700 / 行高 1.2 / 字距 .01em；衬线只用于品牌字。
  static const FontLevel display = FontLevel(
    size: 34,
    weight: FontWeight.w700,
    lineHeight: 1.2,
    letterSpacing: 0.01,
    serif: false,
  );

  /// H1 页面标题 —— 无衬线 22px / 700 / 行高 1.30 / 字距 0。
  static const FontLevel h1 = FontLevel(
    size: 22,
    weight: FontWeight.w700,
    lineHeight: 1.30,
    letterSpacing: 0,
    serif: false,
  );

  /// H2 品牌字「CC Helper」—— 衬线 20px / 700 / 行高 1.35 / 字距 .01em（不变）。
  static const FontLevel h2 = FontLevel(
    size: 20,
    weight: FontWeight.w700,
    lineHeight: 1.35,
    letterSpacing: 0.01,
    serif: true,
  );

  /// H3 对象标题 —— 无衬线 18px / 600 / 行高 1.35 / 字距 0。
  static const FontLevel h3 = FontLevel(
    size: 18,
    weight: FontWeight.w600,
    lineHeight: 1.35,
    letterSpacing: 0,
    serif: false,
  );

  /// Eyebrow 小标签 —— 无衬线 10px / 700 / 行高 1.2 / 字距 .18em（不变）。
  static const FontLevel eyebrow = FontLevel(
    size: 10,
    weight: FontWeight.w700,
    lineHeight: 1.2,
    letterSpacing: 0.18,
    serif: false,
  );

  /// Body 正文 —— 无衬线 16px / 400 / 行高 1.60。
  static const FontLevel body = FontLevel(
    size: 16,
    weight: FontWeight.w400,
    lineHeight: 1.60,
    letterSpacing: 0,
    serif: false,
  );

  /// Body-S 次正文 —— 无衬线 14px / 400 / 行高 1.50。
  static const FontLevel bodySmall = FontLevel(
    size: 14,
    weight: FontWeight.w400,
    lineHeight: 1.50,
    letterSpacing: 0,
    serif: false,
  );

  /// Micro 胶囊 / 时间戳 —— 无衬线 12px / 500 / 行高 1.40。
  static const FontLevel micro = FontLevel(
    size: 12,
    weight: FontWeight.w500,
    lineHeight: 1.40,
    letterSpacing: 0,
    serif: false,
  );

  /// Action 动作钮文字 —— 无衬线 13px / 600 / 行高 1.2（方向 B 新增）。
  ///
  /// 只给结果卡 / 候选卡的动作钮，钉在 design-spec §2.3 的「13/600」，不随
  /// `bodySmall` 变大。
  static const FontLevel action = FontLevel(
    size: 13,
    weight: FontWeight.w600,
    lineHeight: 1.2,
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
