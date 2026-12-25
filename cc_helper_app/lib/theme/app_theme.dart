// ============================================================================
// theme/ · ThemeData 构建（light/dark）+ 三档状态机
// ----------------------------------------------------------------------------
// 方向与映射唯一依据：docs/android/design/android-design-tokens.md §1 / §6 / §8（曜石灵岛）
// 颜色取值只从 AppTokenSet 按令牌名读取；本文件不写 hex 裸色值。
// material_ui 版本：1.11.1（Picker resolver / inputDecorationTheme 按锁定 API 映射）
//
// 【三档机制】（C-4 / design-spec §7.3）
//   · mode 持久化于**轻偏好**（`shared_preferences`）；
//   · `effective = (mode == system) ? platformBrightness : mode`；
//   · UI 永远按 **effective** 渲染；跟随档实时响应系统亮度；
//   · 即时切换由 notifier 驱动 MaterialApp 重建，重启后由轻偏好恢复；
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

/// ChoiceChip 合并主题样式时不会解析选中态，构建时直接指定前景色。
TextStyle choiceLabelStyle(AppTokenSet tokens, bool selected) => TextStyle(
  fontSize: AppFontScale.bodySmall.size,
  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
  color: tokens.color(selected ? 'on-green' : 'text-2'),
  fontFamilyFallback: AppFontScale.sansStack,
);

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

/// 三档主题模式的用户可见文案（**单一实现**）。
///
/// ⚠️ 设置页与入口页都要显示主题档位 → 文案只此一处，避免两页各写一份
///   以后漂移（设置页原来的私有 `_themeLabel` 已改为调用本函数）。
String appThemeModeLabel(AppThemeMode mode) {
  switch (mode) {
    case AppThemeMode.system:
      return '跟随系统';
    case AppThemeMode.light:
      return '浅色';
    case AppThemeMode.dark:
      return '深色';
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

/// 浮层采用 Material M3 默认对话框 elevation，并以真源阴影 token 的色基着色。
const double _overlayElevation = 6;

/// 构建某套令牌对应的 [ThemeData]。
///
/// 常用组件统一使用令牌面色与形状；浅/深色共用同一映射。页面保留专属的
/// 危险态、布局和热区覆盖，禁用文字使用不透明令牌色而非透明度。
ThemeData buildTheme(AppTokenSet tokens) {
  final brightness = tokens.id == 'dark' ? Brightness.dark : Brightness.light;
  final primary = tokens.color('green');
  final onPrimary = tokens.color('on-green');
  final accent = tokens.color('green');
  final overlayShadow = tokens.shadow('sh3').first.color;
  final focus = accent.withValues(alpha: 0.12);
  final hover = accent.withValues(alpha: 0.08);
  final pressed = hover;

  final scheme =
      ColorScheme.fromSeed(seedColor: primary, brightness: brightness).copyWith(
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: tokens.color('mint'),
        onPrimaryContainer: accent,
        secondary: primary,
        onSecondary: onPrimary,
        secondaryContainer: tokens.color('block'),
        onSecondaryContainer: tokens.color('text'),
        tertiary: primary,
        onTertiary: onPrimary,
        tertiaryContainer: tokens.color('mint'),
        onTertiaryContainer: accent,
        surface: tokens.color('card'),
        onSurface: tokens.color('text'),
        onSurfaceVariant: tokens.color('sub'),
        surfaceDim: tokens.color('block'),
        surfaceBright: tokens.color('card'),
        surfaceContainerLowest: tokens.color('bg'),
        surfaceContainerLow: tokens.color('block'),
        surfaceContainer: tokens.color('card'),
        surfaceContainerHigh: tokens.color('card'),
        surfaceContainerHighest: tokens.color('block'),
        error: tokens.color('danger'),
        onError: tokens.color('card'),
        errorContainer: tokens.color('danger-bg'),
        onErrorContainer: tokens.color('danger'),
        outline: tokens.color('sub'),
        outlineVariant: tokens.color('line'),
        inverseSurface: tokens.color('text'),
        onInverseSurface: tokens.color('bg'),
        inversePrimary: accent,
      );

  const OutlinedBorder buttonShape = StadiumBorder();
  final OutlinedBorder cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(tokens.radius('r-xl')),
  );
  final OutlinedBorder dialogShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(tokens.radius('r-lg')),
  );
  final OutlinedBorder pickerShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(tokens.radius('r-lg')),
  );
  final OutlinedBorder timeBlockShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(tokens.radius('r-sm')),
  );

  OutlineInputBorder inputBorder(String color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
        borderSide: BorderSide(color: tokens.color(color), width: width),
      );

  WidgetStateProperty<Color?> stateColor(
    Color enabled,
    Color disabled, {
    Color? selected,
    Color? focused,
  }) => WidgetStateProperty.resolveWith((Set<WidgetState> states) {
    if (states.contains(WidgetState.selected) && selected != null) {
      return selected;
    }
    if (states.contains(WidgetState.disabled)) return disabled;
    if (states.contains(WidgetState.focused) && focused != null) {
      return focused;
    }
    return enabled;
  });

  WidgetStateTextStyle stateTextStyle(
    Color enabled,
    Color disabled, {
    Color? selected,
    Color? error,
    Color? focused,
  }) => WidgetStateTextStyle.resolveWith((Set<WidgetState> states) {
    final color = states.contains(WidgetState.selected) && selected != null
        ? selected
        : states.contains(WidgetState.disabled)
        ? disabled
        : states.contains(WidgetState.error) && error != null
        ? error
        : states.contains(WidgetState.focused) && focused != null
        ? focused
        : enabled;
    return TextStyle(color: color);
  });

  final buttonTextStyle = TextStyle(
    fontSize: AppFontScale.bodySmall.size,
    fontWeight: FontWeight.w600,
    height: AppFontScale.bodySmall.lineHeight,
  );
  const noBorder = BorderSide.none;
  final disabledButtonBorder = BorderSide(color: tokens.color('sub'));
  final restingButtonBorder = BorderSide(color: tokens.color('line'));
  final focusedButtonBorder = BorderSide(color: accent, width: 2);

  final baseButtonStyle = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll<Size>(Size(44, 44)),
    tapTargetSize: MaterialTapTargetSize.padded,
    padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
      EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: AppSpacing.sp3,
      ),
    ),
    shape: const WidgetStatePropertyAll<OutlinedBorder>(buttonShape),
    elevation: const WidgetStatePropertyAll<double>(0),
    textStyle: WidgetStatePropertyAll<TextStyle>(buttonTextStyle),
    splashFactory: InkRipple.splashFactory,
    overlayColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.pressed) ? pressed : null,
    ),
  );

  final primaryButtonStyle = baseButtonStyle.copyWith(
    foregroundColor: stateColor(onPrimary, tokens.color('sub')),
    backgroundColor: stateColor(primary, tokens.color('block')),
    overlayColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.pressed)
          ? onPrimary.withValues(alpha: 0.08)
          : null,
    ),
    side: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
      if (states.contains(WidgetState.disabled)) return disabledButtonBorder;
      if (states.contains(WidgetState.focused)) return focusedButtonBorder;
      return noBorder;
    }),
    surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
  );

  final outlineButtonStyle = baseButtonStyle.copyWith(
    foregroundColor: stateColor(tokens.color('text'), tokens.color('sub')),
    backgroundColor: stateColor(tokens.color('card'), tokens.color('block')),
    side: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
      if (states.contains(WidgetState.disabled)) return disabledButtonBorder;
      if (states.contains(WidgetState.focused)) return focusedButtonBorder;
      return restingButtonBorder;
    }),
    surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
  );

  final textButtonStyle = baseButtonStyle.copyWith(
    foregroundColor: stateColor(accent, tokens.color('sub')),
    backgroundColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
    side: const WidgetStatePropertyAll<BorderSide>(noBorder),
  );

  final iconButtonStyle = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll<Size>(Size(44, 44)),
    tapTargetSize: MaterialTapTargetSize.padded,
    shape: const WidgetStatePropertyAll<OutlinedBorder>(buttonShape),
    foregroundColor: stateColor(
      tokens.color('text'),
      tokens.color('sub'),
      focused: accent,
    ),
    splashFactory: InkRipple.splashFactory,
    overlayColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.pressed)) return pressed;
      if (states.contains(WidgetState.focused)) return focus;
      return states.contains(WidgetState.hovered) ? hover : null;
    }),
  );

  final fieldFillColor = WidgetStateColor.resolveWith((
    Set<WidgetState> states,
  ) {
    return states.contains(WidgetState.disabled)
        ? tokens.color('block')
        : tokens.color('bg');
  });
  final fieldHintStyle = stateTextStyle(
    tokens.color('sub'),
    tokens.color('sub'),
    error: tokens.color('danger'),
    focused: accent,
  );
  final fieldLabelStyle = stateTextStyle(
    tokens.color('sub'),
    tokens.color('sub'),
    error: tokens.color('danger'),
    focused: accent,
  );
  final inputTheme = InputDecorationThemeData(
    filled: true,
    fillColor: fieldFillColor,
    contentPadding: const EdgeInsets.all(AppSpacing.sp3),
    hintStyle: fieldHintStyle,
    labelStyle: fieldLabelStyle,
    floatingLabelStyle: stateTextStyle(
      tokens.color('sub'),
      tokens.color('sub'),
      error: tokens.color('danger'),
      focused: accent,
    ),
    helperStyle: TextStyle(color: tokens.color('sub')),
    errorStyle: TextStyle(color: tokens.color('danger')),
    border: inputBorder('line'),
    enabledBorder: inputBorder('line'),
    focusedBorder: inputBorder('green', width: 2),
    disabledBorder: inputBorder('line'),
    errorBorder: inputBorder('danger'),
    focusedErrorBorder: inputBorder('danger', width: 2),
  );

  final textTheme = _buildTextTheme(tokens);
  final datePickerTheme = DatePickerThemeData(
    backgroundColor: tokens.color('card'),
    elevation: _overlayElevation,
    shadowColor: overlayShadow,
    surfaceTintColor: Colors.transparent,
    shape: pickerShape,
    headerBackgroundColor: tokens.color('card'),
    headerForegroundColor: tokens.color('text'),
    headerHeadlineStyle: _textStyle(AppFontScale.h3, tokens.color('text')),
    headerHelpStyle: _textStyle(AppFontScale.bodySmall, tokens.color('sub')),
    weekdayStyle: _textStyle(AppFontScale.micro, tokens.color('sub')),
    dayStyle: _textStyle(AppFontScale.bodySmall, tokens.color('text')),
    dayForegroundColor: WidgetStateProperty.resolveWith(
      (Set<WidgetState> states) => _dateForeground(
        states,
        selected: onPrimary,
        disabled: tokens.color('sub'),
        normal: tokens.color('text'),
      ),
    ),
    dayBackgroundColor: WidgetStateProperty.resolveWith(
      (Set<WidgetState> states) =>
          states.contains(WidgetState.selected) ? primary : Colors.transparent,
    ),
    todayForegroundColor: WidgetStateProperty.resolveWith(
      (Set<WidgetState> states) => _dateForeground(
        states,
        selected: onPrimary,
        disabled: tokens.color('sub'),
        normal: accent,
      ),
    ),
    todayBackgroundColor: WidgetStateProperty.resolveWith(
      (Set<WidgetState> states) =>
          states.contains(WidgetState.selected) ? primary : Colors.transparent,
    ),
    todayBorder: BorderSide(color: accent, width: 2),
    yearStyle: _textStyle(AppFontScale.bodySmall, tokens.color('sub')),
    yearForegroundColor: WidgetStateProperty.resolveWith(
      (Set<WidgetState> states) => _dateForeground(
        states,
        selected: onPrimary,
        disabled: tokens.color('sub'),
        normal: tokens.color('sub'),
      ),
    ),
    yearBackgroundColor: WidgetStateProperty.resolveWith(
      (Set<WidgetState> states) =>
          states.contains(WidgetState.selected) ? primary : Colors.transparent,
    ),
    dividerColor: tokens.color('line'),
    cancelButtonStyle: textButtonStyle,
    confirmButtonStyle: textButtonStyle,
    subHeaderForegroundColor: accent,
  );

  final timePeriodColor = WidgetStateColor.resolveWith((
    Set<WidgetState> states,
  ) {
    return states.contains(WidgetState.selected)
        ? tokens.color('mint')
        : Colors.transparent;
  });
  final timeHourMinuteColor = WidgetStateColor.resolveWith((
    Set<WidgetState> states,
  ) {
    return states.contains(WidgetState.selected)
        ? tokens.color('mint')
        : tokens.color('block');
  });
  final timeHourMinuteTextColor = WidgetStateColor.resolveWith((
    Set<WidgetState> states,
  ) {
    return states.contains(WidgetState.selected)
        ? accent
        : tokens.color('text');
  });
  final timeInputTheme = InputDecorationThemeData(
    filled: true,
    fillColor: timeHourMinuteColor,
    contentPadding: EdgeInsets.zero,
    focusColor: Colors.transparent,
    hintStyle: TextStyle(
      fontSize: AppFontScale.display.size,
      fontWeight: AppFontScale.display.weight,
      height: AppFontScale.display.lineHeight,
      letterSpacing: AppFontScale.display.letterSpacingPx,
      color: tokens.color('sub'),
      fontFamilyFallback: AppFontScale.sansStack,
    ),
    enabledBorder: const OutlineInputBorder(borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(
      borderSide: BorderSide(color: accent, width: 2),
    ),
    errorBorder: OutlineInputBorder(
      borderSide: BorderSide(color: tokens.color('danger')),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderSide: BorderSide(color: tokens.color('danger'), width: 2),
    ),
    errorStyle: const TextStyle(fontSize: 0, height: 1),
  );
  final timePickerTheme = TimePickerThemeData(
    backgroundColor: tokens.color('card'),
    elevation: _overlayElevation,
    shape: pickerShape,
    dayPeriodColor: timePeriodColor,
    dayPeriodTextColor: WidgetStateColor.resolveWith(
      (Set<WidgetState> states) =>
          states.contains(WidgetState.selected) ? accent : tokens.color('sub'),
    ),
    dayPeriodBorderSide: BorderSide(color: tokens.color('line')),
    dayPeriodShape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(tokens.radius('r-pill')),
    ),
    dialBackgroundColor: tokens.color('block'),
    dialHandColor: primary,
    dialTextColor: WidgetStateColor.resolveWith(
      (Set<WidgetState> states) => states.contains(WidgetState.selected)
          ? onPrimary
          : tokens.color('text'),
    ),
    entryModeIconColor: accent,
    helpTextStyle: _textStyle(AppFontScale.bodySmall, tokens.color('sub')),
    hourMinuteColor: timeHourMinuteColor,
    hourMinuteShape: timeBlockShape,
    hourMinuteTextColor: timeHourMinuteTextColor,
    hourMinuteTextStyle: _textStyle(AppFontScale.h3, tokens.color('text')),
    inputDecorationTheme: timeInputTheme,
    cancelButtonStyle: textButtonStyle,
    confirmButtonStyle: textButtonStyle,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: tokens.color('bg'),
    canvasColor: tokens.color('bg'),
    cardColor: tokens.color('card'),
    dividerColor: tokens.color('line'),
    disabledColor: tokens.color('sub'),
    hintColor: tokens.color('sub'),
    shadowColor: overlayShadow,
    focusColor: focus,
    hoverColor: hover,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: NoSplash.splashFactory,
    splashColor: pressed,
    highlightColor: pressed,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: accent,
      selectionColor: primary.withValues(alpha: 0.40),
      selectionHandleColor: accent,
    ),
    inputDecorationTheme: inputTheme,
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.color('card'),
      elevation: _overlayElevation,
      shadowColor: overlayShadow,
      surfaceTintColor: Colors.transparent,
      shape: dialogShape,
      titleTextStyle: _textStyle(
        AppFontScale.h1,
        tokens.color('text'),
      ).copyWith(fontWeight: FontWeight.w700),
      contentTextStyle: _textStyle(AppFontScale.bodySmall, tokens.color('sub')),
      barrierColor: tokens.mask('mask'),
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 360),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    ),
    datePickerTheme: datePickerTheme,
    timePickerTheme: timePickerTheme,
    textTheme: textTheme,
  );

  return base.copyWith(
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: tokens.color('bg'),
      foregroundColor: tokens.color('text'),
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
      titleSpacing: AppSpacing.sp4,
      toolbarHeight: 56,
      titleTextStyle: _textStyle(AppFontScale.h1, tokens.color('text')),
      iconTheme: IconThemeData(color: tokens.color('text')),
      actionsIconTheme: IconThemeData(color: tokens.color('text')),
    ),
    cardTheme: base.cardTheme.copyWith(
      color: tokens.color('card'),
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: cardShape,
    ),
    dividerTheme: base.dividerTheme.copyWith(
      color: tokens.color('line'),
      thickness: 1,
    ),
    filledButtonTheme: FilledButtonThemeData(style: primaryButtonStyle),
    elevatedButtonTheme: ElevatedButtonThemeData(style: primaryButtonStyle),
    outlinedButtonTheme: OutlinedButtonThemeData(style: outlineButtonStyle),
    textButtonTheme: TextButtonThemeData(style: textButtonStyle),
    iconButtonTheme: IconButtonThemeData(style: iconButtonStyle),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: tokens.color('card'),
      selectedColor: primary,
      disabledColor: tokens.color('block'),
      showCheckmark: true,
      checkmarkColor: onPrimary,
      labelStyle: WidgetStateTextStyle.resolveWith(
        (Set<WidgetState> states) => TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w400,
          color: states.contains(WidgetState.disabled)
              ? tokens.color('sub')
              : states.contains(WidgetState.selected)
              ? onPrimary
              : tokens.color('text'),
        ),
      ),
      side: WidgetStateBorderSide.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.selected)) return BorderSide.none;
        return BorderSide(color: tokens.color('line'));
      }),
      shape: buttonShape,
      elevation: 0,
      pressElevation: 0,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.disabled)) {
          return tokens.color('sub');
        }
        return states.contains(WidgetState.selected)
            ? onPrimary
            : tokens.color('sub');
      }),
      trackColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.disabled)) {
          return tokens.color('block');
        }
        return states.contains(WidgetState.selected)
            ? primary
            : tokens.color('block');
      }),
      // 开关关态使用 block 轨道与 sub 滑钮，无额外描边。
      trackOutlineColor: const WidgetStatePropertyAll<Color>(
        Colors.transparent,
      ),
      overlayColor: WidgetStatePropertyAll<Color>(focus),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: tokens.color('card'),
      modalBackgroundColor: tokens.color('card'),
      modalBarrierColor: tokens.mask('mask'),
      elevation: 0,
      modalElevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: tokens.radius('r-lg')),
      ),
      dragHandleColor: tokens.color('sub'),
      dragHandleSize: const Size(32, 4),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: tokens.color('card'),
      shape: pickerShape,
      elevation: _overlayElevation,
      shadowColor: overlayShadow,
      surfaceTintColor: Colors.transparent,
      textStyle: _textStyle(AppFontScale.body, tokens.color('text')),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: tokens.color('text'),
      actionTextColor: tokens.color('bg'),
      disabledActionTextColor: tokens.color('sub'),
      contentTextStyle: _textStyle(AppFontScale.bodySmall, tokens.color('bg')),
      elevation: _overlayElevation,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(tokens.radius('r-lg')),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: tokens.color('text'),
      textColor: tokens.color('text'),
      titleTextStyle: _textStyle(AppFontScale.rowTitle, tokens.color('text')),
      subtitleTextStyle: _textStyle(
        AppFontScale.bodySmall,
        tokens.color('sub'),
      ),
      minTileHeight: 56,
    ),
    expansionTileTheme: ExpansionTileThemeData(
      iconColor: tokens.color('text'),
      collapsedIconColor: tokens.color('text'),
      textColor: tokens.color('text'),
      collapsedTextColor: tokens.color('text'),
    ),
  );
}

/// 日期 day/year/today 前景：selected 优先于 disabled；普通状态由调用方映射。
Color? _dateForeground(
  Set<WidgetState> states, {
  required Color selected,
  required Color disabled,
  required Color normal,
}) {
  if (states.contains(WidgetState.selected)) return selected;
  if (states.contains(WidgetState.disabled)) return disabled;
  return normal;
}

/// 依真源 §6 字阶表构建文字层级。
TextTheme _buildTextTheme(AppTokenSet tokens) {
  final text = tokens.color('text');
  final secondary = tokens.color('sub');
  final neutral = tokens.color('text');
  return TextTheme(
    displayLarge: _textStyle(AppFontScale.display, text),
    bodyLarge: _textStyle(AppFontScale.body, text),
    bodyMedium: _textStyle(AppFontScale.bodySmall, secondary),
    titleLarge: _textStyle(AppFontScale.h1, text),
    titleMedium: _textStyle(AppFontScale.h3, text),
    labelLarge: _textStyle(AppFontScale.action, tokens.color('green')),
    labelSmall: _textStyle(AppFontScale.micro, neutral),
  );
}

/// 把一档 [FontLevel] 转成 [TextStyle]（无衬线栈；AD-046 后全应用无衬线）。
TextStyle _textStyle(FontLevel level, Color color) => TextStyle(
  fontSize: level.size,
  fontWeight: level.weight,
  height: level.lineHeight,
  letterSpacing: level.letterSpacingPx,
  color: color,
  fontFamilyFallback: AppFontScale.sansStack,
);
