// ============================================================================
// test/theme/material_picker_theme_test.dart —— B 主题的 DatePicker / TimePicker 映射
// ----------------------------------------------------------------------------
// 锁定 material_ui: 1.11.1；只验证 ThemeData resolver 契约，不替代真实 widget 渲染验收。
// ============================================================================

import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Color? _resolve(
  WidgetStateProperty<Color?>? property,
  Set<WidgetState> states,
) => property?.resolve(states);

void main() {
  for (final tokens in <AppTokenSet>[AppTokens.light, AppTokens.dark]) {
    group('${tokens.id} · Material 3 Picker 主题映射', () {
      test('DatePicker 的选中优先、禁用不透明映射与今日边界', () {
        final picker = buildTheme(tokens).datePickerTheme;
        expect(picker.backgroundColor, tokens.color('surface'));
        expect(picker.elevation, 6);
        expect(picker.shadowColor, tokens.shadow('shadow-e2').first.color);
        expect(
          (picker.shape! as RoundedRectangleBorder).borderRadius,
          BorderRadius.all(tokens.radius('r-lg')),
        );
        expect(picker.dayForegroundColor, isA<WidgetStateProperty<Color?>>());
        expect(
          _resolve(picker.dayForegroundColor, <WidgetState>{
            WidgetState.selected,
          }),
          tokens.color('chart-text'),
        );
        expect(
          _resolve(picker.dayForegroundColor, <WidgetState>{
            WidgetState.disabled,
          }),
          tokens.color('text-disabled'),
        );
        expect(
          _resolve(picker.dayForegroundColor, <WidgetState>{
            WidgetState.selected,
            WidgetState.disabled,
          }),
          tokens.color('chart-text'),
          reason: 'selected 必须优先于 disabled',
        );
        expect(
          _resolve(picker.dayForegroundColor, <WidgetState>{}),
          tokens.color('text'),
        );
        expect(
          _resolve(picker.yearForegroundColor, <WidgetState>{}),
          tokens.color('text-sub'),
        );
        expect(
          _resolve(picker.todayForegroundColor, <WidgetState>{}),
          tokens.color('primary-deep'),
        );
        expect(
          _resolve(picker.todayForegroundColor, <WidgetState>{
            WidgetState.disabled,
          }),
          tokens.color('text-disabled'),
        );
        expect(picker.todayBorder!.color, tokens.color('primary-deep'));
        expect(picker.todayBorder!.width, 2);
        expect(
          _resolve(picker.dayBackgroundColor, <WidgetState>{
            WidgetState.selected,
          }),
          tokens.color('primary'),
        );
        expect(
          _resolve(picker.dayBackgroundColor, <WidgetState>{}),
          Colors.transparent,
        );
        expect(picker.cancelButtonStyle, isNotNull);
        expect(picker.confirmButtonStyle, isNotNull);
      });

      test('TimePicker 时分 / AM-PM / dial / 输入 hint 都按状态取令牌', () {
        final theme = buildTheme(tokens);
        final picker = theme.timePickerTheme;
        expect(picker.backgroundColor, tokens.color('surface'));
        expect(picker.elevation, 6);
        expect(
          (picker.shape! as RoundedRectangleBorder).borderRadius,
          BorderRadius.all(tokens.radius('r-lg')),
        );
        expect(
          _resolve(
            picker.hourMinuteColor as WidgetStateProperty<Color?>?,
            <WidgetState>{WidgetState.selected},
          ),
          tokens.color('tag-bg'),
        );
        expect(
          _resolve(
            picker.hourMinuteColor as WidgetStateProperty<Color?>?,
            <WidgetState>{},
          ),
          tokens.color('surface-2'),
        );
        expect(
          _resolve(
            picker.hourMinuteTextColor as WidgetStateProperty<Color?>?,
            <WidgetState>{WidgetState.selected},
          ),
          tokens.color('primary-deep'),
        );
        expect(
          _resolve(
            picker.hourMinuteTextColor as WidgetStateProperty<Color?>?,
            <WidgetState>{},
          ),
          tokens.color('text'),
        );
        expect(
          _resolve(
            picker.dayPeriodColor as WidgetStateProperty<Color?>?,
            <WidgetState>{WidgetState.selected},
          ),
          tokens.color('tag-bg'),
        );
        expect(
          _resolve(
            picker.dayPeriodColor as WidgetStateProperty<Color?>?,
            <WidgetState>{},
          ),
          Colors.transparent,
        );
        expect(
          _resolve(
            picker.dayPeriodTextColor as WidgetStateProperty<Color?>?,
            <WidgetState>{WidgetState.selected},
          ),
          tokens.color('primary-deep'),
        );
        expect(
          _resolve(
            picker.dayPeriodTextColor as WidgetStateProperty<Color?>?,
            <WidgetState>{},
          ),
          tokens.color('text-sub'),
        );
        expect(
          _resolve(
            picker.dialTextColor as WidgetStateProperty<Color?>?,
            <WidgetState>{WidgetState.selected},
          ),
          tokens.color('chart-text'),
        );
        expect(
          _resolve(
            picker.dialTextColor as WidgetStateProperty<Color?>?,
            <WidgetState>{},
          ),
          tokens.color('text'),
        );
        expect(picker.dialBackgroundColor, tokens.color('surface-2'));
        expect(picker.dialHandColor, tokens.color('primary'));
        expect(picker.inputDecorationTheme, isA<InputDecorationThemeData>());
        final input = picker.inputDecorationTheme!;
        expect(input.fillColor, isA<WidgetStateColor>());
        expect(
          (input.fillColor as WidgetStateColor).resolve(<WidgetState>{
            WidgetState.selected,
          }),
          tokens.color('tag-bg'),
        );
        expect(
          (input.fillColor as WidgetStateColor).resolve(<WidgetState>{}),
          tokens.color('surface-2'),
        );
        expect(input.hintStyle!.color, tokens.color('text-sub'));
        expect(input.hintStyle!.fontFamily, isNull);
        expect(input.hintStyle!.fontFamilyFallback, AppFontScale.sansStack);
        expect(
          input.focusedBorder!.borderSide.color,
          tokens.color('primary-deep'),
        );
        expect(
          input.errorBorder!.borderSide.color,
          tokens.color('line-danger'),
        );
        expect(
          input.focusedErrorBorder!.borderSide.color,
          tokens.color('danger'),
        );
      });
    });
  }
}
