// ============================================================================
// app_tokens.dart —— 设计令牌单源（工程内唯一实现载体）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-4（主题令牌映射）
// 源文档（唯一设计真源）：docs/android/design/android-design-tokens.md —— 曜石灵岛
//         · 基础表 50 项 = §2 基础色（35）∪ §4 非颜色（15）
//           → 本文件 `appTokenLightValues` / `appTokenDarkValues`
//         · 身份色表 12 项 = §3 身份色（accent-1/3/4/5/6/7 与 accent-bg-*）
//           → 本文件 `appTokenBatch9LightValues` / `appTokenBatch9DarkValues`
//           （常量名沿用历史；六域身份色值冻结不动）
//         · 运行时取值表 = 基础表 ∪ 身份色表 = 62 项
//           = 47 个颜色令牌（35 基础色 + 12 身份色）+ 15 个非颜色令牌
//
// 【单源纪律】（development-plan.md §1.4）
//   工程内 **本文件是令牌的唯一实现载体**；规范 / 原型内不得再抄第二份色值表。
//   一致性由守卫 `tool/check_tokens.dart` 对真源**逐名逐值**核对保证
//   （62 项 × light / dark = 62×2 值；缺名 / 多名 / 值不符一律非零退出），
//   `tool/check_contrast.dart` 只读真源做对比度与色差判定，
//   `tool/scan_bare_colors.dart` 保证 lib/ 其它文件不写裸色值。
//
// 【旧名与页面迁移】
//   运行时只接受下列 62 个令牌，旧方向名称（surface / primary / tag-bg 等）
//   仍抛 ArgumentError，不提供别名桥。现有页面仍引用的过渡键（blue / blue-d /
//   blue-bg、block2、text-2、faint、sw-off、bg-chat、cancel-*、voice-glow-*）
//   保留名字并直接取新角色值，页面迁移后另批删除。
//
// 【值形态】
//   15 个非颜色令牌 = 2 遮罩/面纱（rgba）+ 3 阴影（整串）+ 10 圆角（px）
//   · 阴影令牌是**整串**（真源 §4：替换时必须整串匹配）→ 本文件原样保留
//     源串，解析在 token_value.dart 内做，**不做拆分再重组**。
//   · 真源无渐变令牌；`gradient()` 保留但零调用点。
//   · 间距 `AppSpacing` 与字阶 `AppFontScale` 属**尺度常量**，不计入 51 项
//     （真源 §6），同文件组给出。
//
// 【角色提醒】（真源 §1）
//   · 主操作 / 选中 / 链接用 `green`；`blue`、`blue-d`、`blue-bg` 只为迁移
//     暂留旧名；发送按钮专用 `send`。
//   · 用户气泡是 `user` + `on-user`；主按钮是 `green` + `on-green`；
//     语音气泡是 `voice` + `on-voice`。
//   · `send` 与 `island` 两主题同值；`island` 固定深色，不随主题翻转。
//   · `ok` / `ok-bg` 对应原型 good / good-bg，`danger` / `danger-bg`
//     对应 bad / bad-bg。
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

/// 浅色 · 基础表（50 项）—— 对真源 §2 基础色 ∪ §4 非颜色逐名逐值。
const AppTokenValues appTokenLightValues = <String, String>{
  'bg': '#F3F4F7',
  'bg-chat': '#F3F4F7',
  'card': '#FFFFFF',
  'block': '#E9ECF2',
  'block2': '#E9ECF2',
  'text': '#151820',
  'text-2': '#151820',
  'sub': '#697181',
  'faint': '#697181',
  'line': '#E1E4EB',
  'user': '#161A24',
  'on-user': '#FFFFFF',
  'green': '#315D4D',
  'on-green': '#FFFFFF',
  'mint': '#E7F2EB',
  'ok': '#32724F',
  'ok-bg': '#E7F3EB',
  'warn': '#94662A',
  'warn-bg': '#F7EFDF',
  'danger': '#B44650',
  'danger-bg': '#FAE9EB',
  'cancel-bg': '#FAE9EB',
  'cancel-fg': '#B44650',
  'sw-off': '#E9ECF2',
  'send': '#1677EF',
  'island': '#12141B',
  'chart-text': '#FFFFFF',
  'voice': '#252B35',
  'on-voice': '#F7F9FA',
  'voice-accent': '#426553',
  'voice-glow-blue': '#252B35',
  'voice-glow-cyan': '#426553',
  'blue': '#315D4D',
  'blue-d': '#315D4D',
  'blue-bg': '#E7F2EB',
  'r-xs': '8px',
  'r-tail': '5px',
  'r-sm': '16px',
  'r-md': '11px',
  'r-lg': '22px',
  'r-xl': '20px',
  'r-blk': '20px',
  'r-composer': '27px',
  'r-scenario': '18px',
  'r-pill': '999px',
  'sh1': '0 1px 2px rgba(16,24,40,.04)',
  'sh2': '0 8px 28px rgba(16,24,40,.10)',
  'sh3': '0 14px 40px rgba(16,24,40,.18)',
  'mask': 'rgba(16,18,22,.42)',
  'veil': 'rgba(255,255,255,.76)',
};

/// 深色 · 基础表（50 项）—— 对真源 §2 基础色 ∪ §4 非颜色逐名逐值。
const AppTokenValues appTokenDarkValues = <String, String>{
  'bg': '#0C0D11',
  'bg-chat': '#0C0D11',
  'card': '#171A22',
  'block': '#252B37',
  'block2': '#252B37',
  'text': '#F0F3F8',
  'text-2': '#F0F3F8',
  'sub': '#A3ABBB',
  'faint': '#A3ABBB',
  'line': '#2A303D',
  'user': '#30384A',
  'on-user': '#F7F9FF',
  'green': '#91BCA5',
  'on-green': '#10261B',
  'mint': '#23372E',
  'ok': '#A1D1B3',
  'ok-bg': '#1A3427',
  'warn': '#E3C18B',
  'warn-bg': '#3E3020',
  'danger': '#F1A8AF',
  'danger-bg': '#3B242B',
  'cancel-bg': '#3B242B',
  'cancel-fg': '#F1A8AF',
  'sw-off': '#252B37',
  'send': '#1677EF',
  'island': '#12141B',
  'chart-text': '#FFFFFF',
  'voice': '#DCE5DF',
  'on-voice': '#1A2E22',
  'voice-accent': '#A4CBB5',
  'voice-glow-blue': '#DCE5DF',
  'voice-glow-cyan': '#A4CBB5',
  'blue': '#91BCA5',
  'blue-d': '#91BCA5',
  'blue-bg': '#23372E',
  'r-xs': '8px',
  'r-tail': '5px',
  'r-sm': '16px',
  'r-md': '11px',
  'r-lg': '22px',
  'r-xl': '20px',
  'r-blk': '20px',
  'r-composer': '27px',
  'r-scenario': '18px',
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

/// 一套主题的令牌（源值 + 类型化读取）。
///
/// [AppTokens.light] / [AppTokens.dark] 是全局唯二实例；
/// 按 [Brightness] 选择见 [AppTokens.of]。
class AppTokenSet {
  /// 以源值表构造（仅供测试 / 校验脚本构造异常输入使用）。
  const AppTokenSet(this.id, this.values);

  /// 主题标识：`light` / `dark`。
  final String id;

  /// 令牌源值（基础表 50 ＋ 身份色表 12 = 62 项；值形态见文件头说明）。
  final AppTokenValues values;

  /// 取某个令牌的源值串；未登记的令牌名抛 [ArgumentError]。
  String raw(String name) {
    final value = values[name];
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

  /// 全部令牌名（基础表 50 ＋ 身份色表 12 = 62；键序 = 本文件声明序）。
  static List<String> get names => _lightValues.keys.toList(growable: false);
}

/// 间距尺度常量——**不计入 62 项令牌**（真源 §6）。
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

  /// 落地到 Flutter 时使用的字距（逻辑像素）。
  double get letterSpacingPx => letterSpacing * size;
}

/// 字阶层级（真源 §6）——**不计入 62 项令牌**，共 12 级。
///
/// 本轮只收口原型明确要求的角色：页面标题 `h1`、卡片标题 `cardTitle`、
/// 正文 `body`、说明 `bodySmall`、字段 `field`、操作 `action`；其余既有档位
/// 保持不动，不做无关的大规模字阶改写。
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

  /// H1 页面标题 —— 19px / 600 / 行高 1.30 / 字距 -0.03em。
  static const FontLevel h1 = FontLevel(
    size: 19,
    weight: FontWeight.w600,
    lineHeight: 1.30,
    letterSpacing: -0.03,
  );

  /// H3 对象标题 —— 无衬线 24px / 700 / 行高 1.30 / 字距 0。
  static const FontLevel h3 = FontLevel(
    size: 24,
    weight: FontWeight.w700,
    lineHeight: 1.30,
    letterSpacing: 0,
  );

  /// CardTitle 卡片标题 —— 13px / 600 / 行高 1.50（原型 13/650）。
  static const FontLevel cardTitle = FontLevel(
    size: 13,
    weight: FontWeight.w600,
    lineHeight: 1.50,
    letterSpacing: 0,
  );

  /// RowTitle 行标题 —— 无衬线 17px / 500 / 行高 1.40 / 字距 0（新增档）。
  static const FontLevel rowTitle = FontLevel(
    size: 17,
    weight: FontWeight.w500,
    lineHeight: 1.40,
    letterSpacing: 0,
  );

  /// Body 正文 —— 14px / 400 / 行高 1.75。
  static const FontLevel body = FontLevel(
    size: 14,
    weight: FontWeight.w400,
    lineHeight: 1.75,
    letterSpacing: 0,
  );

  /// Body-S 说明文字 —— 11px / 400 / 行高 1.70。
  static const FontLevel bodySmall = FontLevel(
    size: 12,
    weight: FontWeight.w400,
    lineHeight: 1.70,
    letterSpacing: 0,
  );

  /// Field 字段正文 —— 13px / 400 / 行高 1.50。
  static const FontLevel field = FontLevel(
    size: 13,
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

  /// Action 动作钮文字 —— 12px / 600 / 行高 1.40。
  static const FontLevel action = FontLevel(
    size: 12,
    weight: FontWeight.w600,
    lineHeight: 1.40,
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

/// 早晚报色块在明暗模式下使用同一组底色与前景色。
abstract final class BriefingColors {
  /// 色块底色和文字颜色。
  static (Color, Color) tile(String? kind) => switch (kind) {
    'todo' => (const Color(0xFFDED7FB), const Color(0xFF382962)),
    'sleep' => (const Color(0xFF233968), const Color(0xFFFFFFFF)),
    'ledger' => (const Color(0xFFD8F2DF), const Color(0xFF175A45)),
    'items' => (const Color(0xFFFFE7C9), const Color(0xFF803F17)),
    'habits' ||
    'reminders' => (const Color(0xFFFFE2E3), const Color(0xFF84303A)),
    'weight' ||
    'schedule' => (const Color(0xFFE2EFFD), const Color(0xFF1A497C)),
    _ => (const Color(0xFFECE6FC), const Color(0xFF382962)),
  };

  /// 待办折角。
  static const Color fold = Color(0xFFBBA9EC);

  /// 睡眠夜空。
  static const Color night = Color(0xFF304A83);

  /// 睡眠月亮。
  static const Color moon = Color(0xFFFFF1BB);
}

/// 松绿手帐使用同一组纸色、墨色和强调色，危险操作沿用应用的警示色。
abstract final class PineTokens {
  /// 浅色纸面。
  static final light = AppTokenSet('light', {
    ...AppTokens.light.values,
    'card': '#FDFEFD',
    'text': '#1C302C',
    'sub': '#61736B',
    'line': '#DFE8E2',
    'block': '#E9F3EC',
    'blue-bg': '#E9F3EC',
    'ok-bg': '#E9F3EC',
    'ok': '#286450',
    'blue-d': '#286450',
    'blue': '#286450',
    'green': '#286450',
    'send': '#246245',
    'sh1': '0 2px 7px rgba(35,63,50,.11)',
  });

  /// 深色纸面。
  static final dark = AppTokenSet('dark', {
    ...AppTokens.dark.values,
    'card': '#172925',
    'text': '#E3EFE9',
    'sub': '#AABDB6',
    'line': '#30463F',
    'block': '#244039',
    'blue-bg': '#244039',
    'ok-bg': '#244039',
    'ok': '#9ADDBA',
    'blue-d': '#9ADDBA',
    'blue': '#286450',
    'green': '#9ADDBA',
    'send': '#347856',
  });

  /// 使用当前页面的明暗模式。
  static AppTokenSet of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

/// 桌面小组件画廊的彩色拼图与暮色山湖配色。
abstract final class WidgetPreviewColors {
  /// 彩色拼图的五种底色，依次为黄、绿、紫、蓝、橙。
  static List<Color> tiles(bool dark) => dark
      ? const [
          Color(0xFF544215),
          Color(0xFF164535),
          Color(0xFF403576),
          Color(0xFF204365),
          Color(0xFF613424),
        ]
      : const [
          Color(0xFFFFEB9A),
          Color(0xFFC7F2DA),
          Color(0xFFDFDBFF),
          Color(0xFFCCE7FF),
          Color(0xFFFFDCCA),
        ];

  /// 拼图图标与强调色。
  static Color mosaicAccent(bool dark) =>
      dark ? const Color(0xFFE6E0FF) : const Color(0xFF393281);

  /// 拼图底色。
  static Color mosaicSurface(bool dark) =>
      dark ? const Color(0xFF1C2030) : const Color(0xFFFFFFFF);

  /// 山湖底色。
  static Color duskSurface(bool dark) =>
      dark ? const Color(0xFF111A34) : const Color(0xFF192542);

  /// 山湖正文。
  static const duskText = Color(0xFFFCFAFF);

  /// 山湖次要文字。
  static const duskSub = Color(0xFFC8CFE9);

  /// 山湖强调色。
  static const duskAccent = Color(0xFFB6F5DE);

  /// 打卡按钮。
  static const duskAction = Color(0xFF436286);

  /// 山湖高亮行。
  static const duskBlock = Color(0xFF36436B);

  /// 晚霞渐变。
  static const sunset = [Color(0xFFA996A5), Color(0x006F65A2)];

  /// 夕阳。
  static const sun = Color(0xFFFFE8BE);

  /// 远山。
  static const farPeak = Color(0xFF243457);

  /// 近山。
  static const nearPeak = Color(0xFF14203C);
}
