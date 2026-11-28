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
// ⚠️ 批 4 补：三档状态机本体（Notifier + 偏好持久化 + 冷启动初值注入）在
//    `app.dart`（`AppThemeModeNotifier` / `appThemeModeProvider`），本文件只留
//    **档位枚举 + effective 解析 + ThemeData 构建**。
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

  /// 由**偏好串**转回（**脏值 / 空值 = 跟随系统**；AUX-AC-15 的默认档）。
  ///
  /// ⚠️ 不猜、不抛：偏好里的陌生串一律回落默认档（与
  ///   `InterfaceLanguage.fromCode` 同构），避免脏偏好把界面卡住。
  static AppThemeMode fromName(String? name) {
    for (final mode in AppThemeMode.values) {
      if (mode.name == name) return mode;
    }
    return AppThemeMode.system;
  }
}

/// 按亮度解析 effective 主题（跟随档实时取 platformBrightness）。
AppThemeMode effectiveThemeMode(
  AppThemeMode mode,
  Brightness platformBrightness,
) {
  if (mode != AppThemeMode.system) return mode;
  return platformBrightness == Brightness.dark
      ? AppThemeMode.dark
      : AppThemeMode.light;
}

/// 构建某套令牌对应的 [ThemeData]。
///
/// 色板全部来自 [AppTokens]（**零裸色值**）；组件级细节（按钮 / 输入框 / 卡片等）
/// 由批 4 依 design-spec §7.3 深色要点逐项补齐。
ThemeData buildTheme(AppTokenSet tokens) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: tokens.color('primary'),
        brightness: tokens.id == 'dark' ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: tokens.color('primary'),
        onPrimary: tokens.color('chart-text'),
        surface: tokens.color('surface'),
        onSurface: tokens.color('text'),
        // ⚠️ **批 4 主理人裁定（面底对齐令牌）**：AlertDialog / TimePicker 等 M3
        //   组件的默认面底取 `surfaceContainerHigh`——不覆盖时是 seed 派生色
        //   （带紫调、脱离令牌体系；实测值见批 4 交付文档 DELIVERY §六.2）。
        //   design-spec §7.3.3 要求面底 `--surface` → 统一对齐（主理人核收
        //   client-theme-b4 交付时裁定落地，非席位遗漏）。
        surfaceContainerHigh: tokens.color('surface'),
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
    // ⚠️ **批 4 主理人裁定（对话框对齐令牌）**：design-spec §7.3.3「强确认
    //   对话框：面底 `--surface` + 1dp `--line` 描边」+ §3.1 密钥输入对话框
    //   r-md 圆角。不落 dialogTheme 时 AlertDialog 用 M3 默认（seed 派生面
    //   底 + 28dp 圆角 + 无描边）——统一按令牌收口（浅/深两套同构）。
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.color('surface'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
        side: BorderSide(width: 1, color: tokens.color('line')),
      ),
    ),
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
