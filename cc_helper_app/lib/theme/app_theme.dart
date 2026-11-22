// ============================================================================
// theme/ · ThemeData 构建（light/dark）+ 三档状态机
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-4「主题令牌映射」
//
// 【三档机制】（C-4 / design-spec §7.3）
//   · mode 持久化于**轻偏好**（`shared_preferences`）；
//   · `effective = (mode == system) ? platformBrightness : mode`；
//   · UI 永远按 **effective** 渲染；
//   · 跟随档 = `platformBrightness` **实时响应**；
//   · 即时切换 = notifier 驱动 MaterialApp 重建；
//   · 重启保持 = 偏好持久化；
//   · 显示层系统变换叠加**不对抗**；OEM 强制浅色归真机矩阵（AD-013 附带收口）。
//
// 【映射】
//   `MaterialApp.theme = buildTheme(light)`、`darkTheme = buildTheme(dark)`、
//   `themeMode ↔ ThemeMode.system/light/dark` **三值一一对应**（产品三档 = Flutter 内建）。
//
// ⚠️ 批 0 只落**骨架**：buildTheme 按令牌填充基础色板，三档状态机以 Riverpod
//    notifier 承载但**状态迁移逻辑留待批 4**（计划 §4 批 4「深色三档 + 主题全量」）。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';

/// 三档主题模式（产品三档 ↔ Flutter 内建 ThemeMode 一一对应）。
enum AppThemeMode {
  /// 跟随系统。
  system,

  /// 固定浅色。
  light,

  /// 固定深色。
  dark;

  /// 转 Flutter 内建 [ThemeMode]。
  ThemeMode get themeMode => switch (this) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
      };

  /// 由 Flutter 内建 [ThemeMode] 转回（用于偏好持久化）。
  static AppThemeMode fromThemeMode(ThemeMode mode) => switch (mode) {
        ThemeMode.system => AppThemeMode.system,
        ThemeMode.light => AppThemeMode.light,
        ThemeMode.dark => AppThemeMode.dark,
      };
}

/// 按亮度解析 effective 主题（跟随档实时取 platformBrightness）。
AppThemeMode effectiveThemeMode(AppThemeMode mode, Brightness platformBrightness) {
  if (mode != AppThemeMode.system) return mode;
  return platformBrightness == Brightness.dark ? AppThemeMode.dark : AppThemeMode.light;
}

/// 构建某套令牌对应的 [ThemeData]。
///
/// 色板全部来自 [AppTokens]（**零裸色值**）；组件级细节（按钮 / 输入框 / 卡片等）
/// 由批 4 依 design-spec §7.3 深色要点逐项补齐。
ThemeData buildTheme(AppTokenSet tokens) {
  final scheme = ColorScheme.fromSeed(
    seedColor: tokens.color('primary'),
    brightness: tokens.id == 'dark' ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: tokens.color('primary'),
    onPrimary: tokens.color('chart-text'),
    surface: tokens.color('surface'),
    onSurface: tokens.color('text'),
    error: tokens.color('danger'),
    onError: tokens.color('chart-text'),
    outline: tokens.color('line-input'),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: tokens.color('bg'),
    canvasColor: tokens.color('bg'),
    cardColor: tokens.color('surface'),
    dividerColor: tokens.color('line'),
    splashColor: tokens.mask('mask'),
    highlightColor: tokens.mask('mask'),
    textTheme: _buildTextTheme(tokens),
  );
}

/// 依 design-tokens §4.1 层级表构建文字层级。
///
/// ⚠️ 批 0 仅落基础层级（正文 / 次正文 / 标题 / 徽标）；行高与字距按 §4.1 数值。
TextTheme _buildTextTheme(AppTokenSet tokens) {
  final textColor = tokens.color('text');
  return TextTheme(
    bodyLarge: _textStyle(AppFontScale.body, textColor),
    bodyMedium: _textStyle(AppFontScale.bodySmall, tokens.color('text-sub')),
    titleLarge: _textStyle(AppFontScale.h2, tokens.color('text')),
    titleMedium: _textStyle(AppFontScale.h3, tokens.color('text')),
    labelSmall: _textStyle(AppFontScale.micro, tokens.color('label-fg')),
  );
}

/// 把一档 [FontLevel] 转成 [TextStyle]（含颜色）。
TextStyle _textStyle(FontLevel level, Color color) => TextStyle(
      fontSize: level.size,
      fontWeight: level.weight,
      height: level.lineHeight,
      letterSpacing: level.letterSpacing,
      color: color,
    );
