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
/// 常用组件统一使用平面底色、轻描边和令牌圆角；浅/深色共用同一映射。
/// 页面保留专属的危险态、布局和热区覆盖，禁用文字使用实色而非透明度。
ThemeData buildTheme(AppTokenSet tokens) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: tokens.color('primary'),
        brightness: tokens.id == 'dark' ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: tokens.color('primary'),
        onPrimary: tokens.color('chart-text'),
        primaryContainer: tokens.color('tag-bg'),
        onPrimaryContainer: tokens.color('primary-deep'),
        secondary: tokens.color('primary'),
        onSecondary: tokens.color('chart-text'),
        secondaryContainer: tokens.color('tag-bg'),
        onSecondaryContainer: tokens.color('primary-deep'),
        surface: tokens.color('surface'),
        onSurface: tokens.color('text'),
        onSurfaceVariant: tokens.color('text-sub'),
        surfaceDim: tokens.color('surface-sunken'),
        surfaceBright: tokens.color('surface'),
        surfaceContainerLowest: tokens.color('bg'),
        surfaceContainerLow: tokens.color('surface-2'),
        surfaceContainer: tokens.color('surface'),
        // AlertDialog / TimePicker 的默认面底也必须来自令牌。
        surfaceContainerHigh: tokens.color('surface'),
        surfaceContainerHighest: tokens.color('surface-2'),
        error: tokens.color('danger'),
        onError: tokens.color('chart-text'),
        errorContainer: tokens.color('danger-bg'),
        onErrorContainer: tokens.color('danger-deep'),
        outline: tokens.color('line-input'),
        outlineVariant: tokens.color('line'),
      );
  final controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(tokens.radius('r-sm')),
  );
  final cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(tokens.radius('r-xl')),
    side: BorderSide(color: tokens.color('line')),
  );
  OutlineInputBorder inputBorder(String color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
        borderSide: BorderSide(color: tokens.color(color), width: width),
      );
  WidgetStateProperty<Color> controlColor(String enabled, String disabled) =>
      WidgetStateProperty.resolveWith((states) {
        return tokens.color(
          states.contains(WidgetState.disabled) ? disabled : enabled,
        );
      });
  final buttonStyle = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
    tapTargetSize: MaterialTapTargetSize.padded,
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: AppSpacing.sp3,
      ),
    ),
    shape: WidgetStatePropertyAll(controlShape),
    // 包括按下、悬停和聚焦状态，均不以抬高阴影表达交互。
    elevation: const WidgetStatePropertyAll(0),
    foregroundColor: controlColor('primary-deep', 'text-disabled'),
    textStyle: WidgetStatePropertyAll(
      TextStyle(
        fontSize: AppFontScale.bodySmall.size,
        fontWeight: FontWeight.w600,
        height: AppFontScale.bodySmall.lineHeight,
      ),
    ),
  );
  final solidButtonStyle = buttonStyle.copyWith(
    foregroundColor: controlColor('chart-text', 'text-disabled'),
    backgroundColor: controlColor('primary', 'surface-sunken'),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: tokens.color('bg'),
    canvasColor: tokens.color('bg'),
    cardColor: tokens.color('surface'),
    dividerColor: tokens.color('line'),
    disabledColor: tokens.color('text-disabled'),
    hintColor: tokens.color('text-sub'),
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashColor: tokens.mask('mask'),
    highlightColor: tokens.mask('mask'),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.color('surface'),
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
        side: BorderSide(width: 1, color: tokens.color('line')),
      ),
    ),
    textTheme: _buildTextTheme(tokens),
  );
  return base.copyWith(
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: tokens.color('bg'),
      foregroundColor: tokens.color('text'),
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleSpacing: AppSpacing.sp4,
    ),
    cardTheme: base.cardTheme.copyWith(
      color: tokens.color('surface'),
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: cardShape,
    ),
    dividerTheme: base.dividerTheme.copyWith(
      color: tokens.color('line'),
      thickness: 1,
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: tokens.color('surface-2'),
      contentPadding: const EdgeInsets.all(AppSpacing.sp3),
      hintStyle: TextStyle(color: tokens.color('text-sub')),
      labelStyle: TextStyle(color: tokens.color('text-sub')),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith((states) {
        return TextStyle(
          color: tokens.color(
            states.contains(WidgetState.disabled)
                ? 'text-disabled'
                : states.contains(WidgetState.error)
                ? 'danger'
                : states.contains(WidgetState.focused)
                ? 'primary-deep'
                : 'text-sub',
          ),
        );
      }),
      helperStyle: TextStyle(color: tokens.color('text-sub')),
      errorStyle: TextStyle(color: tokens.color('danger-deep')),
      border: inputBorder('line-input'),
      enabledBorder: inputBorder('line-input'),
      focusedBorder: inputBorder('primary-deep', width: 2),
      disabledBorder: inputBorder('line-disabled'),
      errorBorder: inputBorder('line-danger'),
      focusedErrorBorder: inputBorder('danger', width: 2),
    ),
    filledButtonTheme: FilledButtonThemeData(style: solidButtonStyle),
    elevatedButtonTheme: ElevatedButtonThemeData(style: solidButtonStyle),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: buttonStyle.copyWith(
        side: WidgetStateProperty.resolveWith((states) {
          return BorderSide(
            color: tokens.color(
              states.contains(WidgetState.disabled)
                  ? 'line-disabled'
                  : states.contains(WidgetState.focused)
                  ? 'primary-deep'
                  : 'line-btn',
            ),
          );
        }),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: buttonStyle),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        tapTargetSize: MaterialTapTargetSize.padded,
        foregroundColor: controlColor('primary-deep', 'text-disabled'),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: tokens.color('surface'),
      selectedColor: tokens.color('tag-bg'),
      disabledColor: tokens.color('surface-sunken'),
      checkmarkColor: tokens.color('primary-deep'),
      labelStyle: WidgetStateTextStyle.resolveWith((states) {
        return TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          color: tokens.color(
            states.contains(WidgetState.disabled)
                ? 'text-disabled'
                : states.contains(WidgetState.selected)
                ? 'primary-deep'
                : 'text-2',
          ),
        );
      }),
      side: WidgetStateBorderSide.resolveWith((states) {
        return BorderSide(
          color: tokens.color(
            states.contains(WidgetState.disabled)
                ? 'line-disabled'
                : states.contains(WidgetState.selected)
                ? 'primary-deep'
                : 'line',
          ),
        );
      }),
      shape: controlShape,
      elevation: 0,
      pressElevation: 0,
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: tokens.color('surface'),
      modalBackgroundColor: tokens.color('surface'),
      elevation: 0,
      modalElevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: tokens.radius('r-xl')),
        side: BorderSide(color: tokens.color('line')),
      ),
    ),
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
