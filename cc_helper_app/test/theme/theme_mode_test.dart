// ============================================================================
// test/theme/theme_mode_test.dart —— 三档主题状态机（批 4 · AUX-AC-15~18）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2.1（深色模式三档 · 默认跟随系统）
//       + §7（AUX-AC-15/16/17/18）
//       + docs/android/architecture/development-plan.md §3 C-4（三档状态机）
//
// 【覆盖】
//   · **默认档 = 跟随系统**（AUX-AC-15：全新安装、未手动选过即此档）；
//   · **即时切换**（AUX-AC-16）：`setMode` 同步改状态 → 界面立刻按新档渲染；
//   · **重启保持**（AUX-AC-18）：档位落**轻偏好独立键** → 冷启动初值注入，
//     首帧即按所选档渲染（不闪白）；
//   · **跟随档实时响应 platformBrightness**（AUX-AC-17）；
//   · **脏偏好回落默认档**（不猜、不抛）；读偏好类型错误降级为内存偏好；
//   · 集中键兼容、写入失败 / 超时不回滚、不抛，写入中同档防重复提交。
//
// 【接线纪律】
//   · 覆盖一律放**根层**（D-B3-03 实证：嵌套 ProviderScope 的覆盖对依赖解析
//     不可见）→ 本文件全部用根层 `ProviderScope` / `ProviderContainer`；
//   · 主题偏好用 `MemoryThemePrefs` 替身（不碰真实平台通道）。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 可控写入：测试显式结束写入或注入异常，不依赖真实磁盘与计时器。
class _ControlledThemePrefs extends MemoryThemePrefs {
  final write = Completer<void>();
  int writeCount = 0;

  @override
  Future<void> setString(String key, String value) async {
    writeCount++;
    await write.future;
    await super.setString(key, value);
  }
}

/// 造一个**带主题接线**的容器（与生产 `main.dart` 同接线：偏好实例 + 初始档）。
ProviderContainer _themeContainer(ThemePrefs prefs, AppThemeMode initialMode) {
  final container = ProviderContainer(
    overrides: [
      themePrefsProvider.overrideWith((ref) async => prefs),
      appThemeModeProvider.overrideWith(
        () => AppThemeModeNotifier(initialMode: initialMode),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// 造一个**只带主题接线**的根层作用域（widget 测试用）。
Widget _themeScope(ThemePrefs prefs, AppThemeMode initialMode, Widget child) {
  return ProviderScope(
    overrides: [
      themePrefsProvider.overrideWith((ref) async => prefs),
      appThemeModeProvider.overrideWith(
        () => AppThemeModeNotifier(initialMode: initialMode),
      ),
    ],
    child: child,
  );
}

void main() {
  group('现代扁平主题默认值', () {
    for (final tokens in <AppTokenSet>[AppTokens.light, AppTokens.dark]) {
      test('${tokens.id}：平面层级与面底使用语义令牌', () {
        final theme = buildTheme(tokens);
        final scheme = theme.colorScheme;
        expect(theme.scaffoldBackgroundColor, tokens.color('bg'));
        expect(scheme.surface, tokens.color('card'));
        expect(scheme.onSurface, tokens.color('text'));
        expect(scheme.onSurfaceVariant, tokens.color('sub'));
        expect(scheme.surfaceContainerHigh, tokens.color('card'));
        expect(scheme.surfaceContainerLow, tokens.color('block'));
        expect(scheme.secondaryContainer, tokens.color('block2'));
        expect(scheme.onSecondaryContainer, tokens.color('text-2'));
        expect(scheme.tertiaryContainer, tokens.color('blue-bg'));
        expect(scheme.onTertiaryContainer, tokens.color('blue-d'));
        expect(scheme.inverseSurface, tokens.color('text'));
        expect(scheme.onInverseSurface, tokens.color('bg'));
        expect(scheme.inversePrimary, tokens.color('blue-d'));
        expect(scheme.surfaceDim, tokens.color('sw-off'));
        expect(scheme.error, tokens.color('danger'));
        expect(scheme.errorContainer, tokens.color('danger-bg'));
        expect(scheme.onErrorContainer, tokens.color('danger'));
        expect(scheme.outlineVariant, tokens.color('line'));
        expect(theme.appBarTheme.backgroundColor, tokens.color('bg'));
        expect(theme.appBarTheme.foregroundColor, tokens.color('text-2'));
        expect(theme.appBarTheme.elevation, 0);
        expect(theme.appBarTheme.scrolledUnderElevation, 0);
        // C6 / AD-046：页面标题全局居中（真源 §8 appBarTheme）。
        expect(theme.appBarTheme.centerTitle, isTrue);
        expect(theme.cardTheme.elevation, 0);
        expect(theme.cardTheme.surfaceTintColor, Colors.transparent);
        final shape = theme.cardTheme.shape! as RoundedRectangleBorder;
        expect(shape.borderRadius, BorderRadius.all(tokens.radius('r-xl')));
        expect(shape.side, BorderSide.none);
        expect(theme.dividerTheme.thickness, 1);
        expect(theme.dividerTheme.color, tokens.color('line'));
        expect(theme.dialogTheme.elevation, 6);
        expect(theme.dialogTheme.surfaceTintColor, Colors.transparent);
        final dialogShape = theme.dialogTheme.shape! as RoundedRectangleBorder;
        expect(
          dialogShape.borderRadius,
          BorderRadius.all(tokens.radius('r-lg')),
        );
        expect(dialogShape.side, BorderSide.none);
        expect(theme.dialogTheme.barrierColor, tokens.mask('mask'));
        expect(theme.bottomSheetTheme.elevation, 0);
        expect(theme.bottomSheetTheme.modalElevation, 0);
      });

      test('${tokens.id}：全应用无衬线（AD-046：h2 与 serifStack 已删除）', () {
        final theme = buildTheme(tokens);
        // 衬线已整体移除（AD-046）：家族回落平台默认无衬线（ThemeData 按
        // typography 合并填充，如 Roboto），无衬线栈钉在 fontFamilyFallback。
        expect(theme.textTheme.displayLarge!.fontFamily, isNot('serif'));
        expect(
          theme.textTheme.displayLarge!.fontFamilyFallback,
          AppFontScale.sansStack,
        );
        expect(theme.textTheme.titleLarge!.fontFamily, isNot('serif'));
        expect(theme.textTheme.titleMedium!.fontFamily, isNot('serif'));
        expect(
          theme.textTheme.titleMedium!.fontFamilyFallback,
          AppFontScale.sansStack,
        );
        expect(
          theme.appBarTheme.titleTextStyle!.fontSize,
          AppFontScale.h1.size,
          reason: 'AppBar 标题 = h1（C：18/600 居中）',
        );
      });

      test('${tokens.id}：按钮所有交互态无抬高、禁用实色且热区不缩水', () {
        final theme = buildTheme(tokens);
        final styles = <ButtonStyle>[
          theme.filledButtonTheme.style!,
          theme.elevatedButtonTheme.style!,
          theme.outlinedButtonTheme.style!,
          theme.textButtonTheme.style!,
        ];
        for (final style in styles) {
          for (final states in <Set<WidgetState>>[
            <WidgetState>{},
            <WidgetState>{WidgetState.hovered},
            <WidgetState>{WidgetState.focused},
            <WidgetState>{WidgetState.pressed},
            <WidgetState>{WidgetState.disabled},
          ]) {
            expect(style.elevation!.resolve(states), 0);
            final size = style.minimumSize!.resolve(states)!;
            expect(size.width, greaterThanOrEqualTo(44));
            expect(size.height, greaterThanOrEqualTo(44));
          }
          expect(
            style.foregroundColor!.resolve(<WidgetState>{WidgetState.disabled}),
            tokens.color('faint'),
          );
          expect(style.tapTargetSize, MaterialTapTargetSize.padded);
        }
        for (final style in styles.take(2)) {
          expect(
            style.backgroundColor!.resolve(<WidgetState>{}),
            tokens.color('blue'),
          );
          expect(
            style.foregroundColor!.resolve(<WidgetState>{}),
            tokens.color('chart-text'),
          );
          expect(
            style.backgroundColor!.resolve(<WidgetState>{WidgetState.disabled}),
            tokens.color('sw-off'),
          );
        }
        expect(
          theme.iconButtonTheme.style!.foregroundColor!.resolve(<WidgetState>{
            WidgetState.disabled,
          }),
          tokens.color('faint'),
        );
      });

      test('${tokens.id}：输入框聚焦、错误、禁用均有明确描边', () {
        final input = buildTheme(tokens).inputDecorationTheme;
        expect(input.filled, isTrue);
        expect(input.fillColor, isA<WidgetStateColor>());
        expect(
          (input.fillColor! as WidgetStateColor).resolve(<WidgetState>{}),
          tokens.color('block'),
          reason: '输入框填充 = block（真源 §3 用途表 / §7 「block 填充分层」）',
        );
        expect(
          (input.fillColor! as WidgetStateColor).resolve(<WidgetState>{
            WidgetState.disabled,
          }),
          tokens.color('sw-off'),
        );
        final hintStyle = input.hintStyle! as WidgetStateTextStyle;
        expect(
          WidgetStateProperty.resolveAs<TextStyle>(
            hintStyle,
            <WidgetState>{},
          ).color,
          tokens.color('sub'),
        );
        expect(
          WidgetStateProperty.resolveAs<TextStyle>(hintStyle, <WidgetState>{
            WidgetState.disabled,
          }).color,
          tokens.color('faint'),
        );
        final borders = <InputBorder?, String>{
          input.enabledBorder: 'faint',
          input.focusedBorder: 'blue-d',
          input.disabledBorder: 'faint',
          input.errorBorder: 'danger',
          input.focusedErrorBorder: 'danger',
        };
        for (final entry in borders.entries) {
          final border = entry.key! as OutlineInputBorder;
          expect(border.borderRadius, BorderRadius.all(tokens.radius('r-md')));
          expect(border.borderSide.color, tokens.color(entry.value));
        }
        expect(input.focusedBorder!.borderSide.width, 2);
        expect(input.focusedErrorBorder!.borderSide.width, 2);
        expect(input.errorStyle!.color, tokens.color('danger'));
        for (final state in <WidgetState, String>{
          WidgetState.disabled: 'faint',
          WidgetState.error: 'danger',
          WidgetState.focused: 'blue-d',
        }.entries) {
          final style = WidgetStateProperty.resolveAs<TextStyle>(
            input.floatingLabelStyle!,
            <WidgetState>{state.key},
          );
          expect(style.color, tokens.color(state.value));
        }
      });

      test('${tokens.id}：chip 选择与禁用态仍有文字、勾选和描边线索', () {
        final chip = buildTheme(tokens).chipTheme;
        expect(chip.elevation, 0);
        expect(chip.pressElevation, 0);
        expect(chip.selectedColor, tokens.color('blue'));
        expect(chip.disabledColor, tokens.color('sw-off'));
        expect(chip.checkmarkColor, tokens.color('chart-text'));
        for (final entry in <WidgetState, String>{
          WidgetState.selected: 'chart-text',
          WidgetState.disabled: 'faint',
          WidgetState.dragged: 'text-2',
        }.entries) {
          final label = WidgetStateProperty.resolveAs<TextStyle>(
            chip.labelStyle!,
            <WidgetState>{entry.key},
          );
          expect(label.color, tokens.color(entry.value));
        }
        final selectedSide = WidgetStateProperty.resolveAs<BorderSide?>(
          chip.side,
          <WidgetState>{WidgetState.selected},
        );
        expect(selectedSide, BorderSide.none);
        final restingSide = WidgetStateProperty.resolveAs<BorderSide?>(
          chip.side,
          <WidgetState>{},
        );
        expect(restingSide!.color, tokens.color('faint'));
        final disabledSide = WidgetStateProperty.resolveAs<BorderSide?>(
          chip.side,
          <WidgetState>{WidgetState.disabled},
        );
        expect(disabledSide!.color, tokens.color('faint'));
      });
    }
  });

  group('三档状态机（单元）', () {
    test('默认档 = 跟随系统（全新安装未手动选过）', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(appThemeModeProvider), AppThemeMode.system);
    });

    test('三档 ↔ Flutter ThemeMode 一一对应（跟随档 = ThemeMode.system）', () {
      expect(AppThemeMode.system.themeMode, ThemeMode.system);
      expect(AppThemeMode.light.themeMode, ThemeMode.light);
      expect(AppThemeMode.dark.themeMode, ThemeMode.dark);
      for (final mode in AppThemeMode.values) {
        expect(AppThemeMode.fromThemeMode(mode.themeMode), mode);
      }
    });

    test('setMode 即时切换（状态同步变化，不等落盘）', () async {
      final prefs = MemoryThemePrefs();
      final container = _themeContainer(prefs, AppThemeMode.system);
      final notifier = container.read(appThemeModeProvider.notifier);
      await notifier.setMode(AppThemeMode.dark);
      expect(container.read(appThemeModeProvider), AppThemeMode.dark);
      await notifier.setMode(AppThemeMode.light);
      expect(container.read(appThemeModeProvider), AppThemeMode.light);
    });

    test('主题键只从 SettingsPrefKeys 取值，兼容入口保持既有键名', () {
      expect(SettingsPrefKeys.themeMode, 'cc_helper.theme_mode');
      expect(ThemePrefKeys.themeMode, SettingsPrefKeys.themeMode);
    });

    for (final failure in <Object>[
      StateError('主题偏好写入失败'),
      TimeoutException('主题偏好写入超时'),
    ]) {
      test('偏好写入 ${failure.runtimeType}：状态即时生效且完成不抛异常', () async {
        final prefs = _ControlledThemePrefs();
        final container = _themeContainer(prefs, AppThemeMode.system);
        await container.read(themePrefsProvider.future);

        final setting = container
            .read(appThemeModeProvider.notifier)
            .setMode(AppThemeMode.dark);
        expect(container.read(appThemeModeProvider), AppThemeMode.dark);
        await Future<void>.value();
        expect(prefs.writeCount, 1);
        expect(prefs.getString(ThemePrefKeys.themeMode), isNull);

        prefs.write.completeError(failure);
        await expectLater(setting, completes);
        expect(container.read(appThemeModeProvider), AppThemeMode.dark);
        expect(prefs.getString(ThemePrefKeys.themeMode), isNull);
      });
    }

    test('写入未完成时重复选同档不重复提交，完成后保持所选档', () async {
      final prefs = _ControlledThemePrefs();
      final container = _themeContainer(prefs, AppThemeMode.system);
      await container.read(themePrefsProvider.future);
      final notifier = container.read(appThemeModeProvider.notifier);

      final first = notifier.setMode(AppThemeMode.dark);
      await notifier.setMode(AppThemeMode.dark);
      expect(container.read(appThemeModeProvider), AppThemeMode.dark);
      expect(prefs.writeCount, 1);
      expect(prefs.getString(ThemePrefKeys.themeMode), isNull);

      prefs.write.complete();
      await first;
      expect(prefs.getString(ThemePrefKeys.themeMode), 'dark');
      expect(container.read(appThemeModeProvider), AppThemeMode.dark);
    });

    test('setMode 落轻偏好独立键（不进主信封）', () async {
      final prefs = MemoryThemePrefs();
      final container = _themeContainer(prefs, AppThemeMode.system);
      await container
          .read(appThemeModeProvider.notifier)
          .setMode(AppThemeMode.dark);
      expect(prefs.getString(ThemePrefKeys.themeMode), 'dark');
      expect(
        ThemePrefKeys.themeMode,
        isNot(contains('envelope')),
        reason: '主题档是独立键，不进主信封',
      );
    });

    test('重启保持：冷启动初值从偏好读回，仍是手动所选档（AUX-AC-18）', () async {
      final prefs = MemoryThemePrefs();
      final first = _themeContainer(prefs, AppThemeMode.system);
      await first
          .read(appThemeModeProvider.notifier)
          .setMode(AppThemeMode.dark);

      // 模拟重启：新容器 + 用偏好里的档位作初值（生产 = main.dart 的接法）。
      final restored = AppThemeMode.fromName(
        prefs.getString(ThemePrefKeys.themeMode),
      );
      final second = _themeContainer(prefs, restored);
      expect(
        second.read(appThemeModeProvider),
        AppThemeMode.dark,
        reason: '重启后保持手动所选档，不重置为默认跟随系统',
      );
    });

    test('bootstrapTheme：读偏好拿初值；脏值 / 空值回落跟随系统', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ThemePrefKeys.themeMode: 'dark',
      });
      final boot = await bootstrapTheme();
      expect(boot.mode, AppThemeMode.dark);
      expect(boot.prefs.getString(ThemePrefKeys.themeMode), 'dark');

      SharedPreferences.setMockInitialValues(<String, Object>{
        ThemePrefKeys.themeMode: '外星档位',
      });
      final dirty = await bootstrapTheme();
      expect(dirty.mode, AppThemeMode.system, reason: '脏偏好回落默认档，不猜不抛');

      SharedPreferences.setMockInitialValues(<String, Object>{});
      final empty = await bootstrapTheme();
      expect(empty.mode, AppThemeMode.system, reason: '未手动选过 = 跟随系统');
    });

    test('bootstrapTheme：偏好类型错误时回落跟随系统与内存偏好', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ThemePrefKeys.themeMode: true,
      });
      final boot = await bootstrapTheme();
      expect(boot.mode, AppThemeMode.system);
      expect(boot.prefs, isA<MemoryThemePrefs>());
      await boot.prefs.setString(ThemePrefKeys.themeMode, 'light');
      expect(boot.prefs.getString(ThemePrefKeys.themeMode), 'light');
    });

    test('跟随档映射：effective 按 platformBrightness 解析（手动档不受系统影响）', () {
      expect(
        effectiveThemeMode(AppThemeMode.system, Brightness.dark),
        AppThemeMode.dark,
      );
      expect(
        effectiveThemeMode(AppThemeMode.system, Brightness.light),
        AppThemeMode.light,
      );
      expect(
        effectiveThemeMode(AppThemeMode.dark, Brightness.light),
        AppThemeMode.dark,
        reason: '手动深色档不随系统变化',
      );
      expect(
        effectiveThemeMode(AppThemeMode.light, Brightness.dark),
        AppThemeMode.light,
        reason: '手动浅色档不随系统变化',
      );
    });
  });

  group('三档状态机（界面渲染）', () {
    testWidgets('跟随档：系统深色 → 界面深色；系统转浅 → 即时转浅（AUX-AC-17）', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(
        _themeScope(
          MemoryThemePrefs(),
          AppThemeMode.system,
          const CcHelperApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        Theme.of(tester.element(find.byType(ChatPage))).brightness,
        Brightness.dark,
        reason: '跟随档 + 系统深色 → 界面深色',
      );

      // 系统切浅色（应用不重启）→ 界面即时跟随。
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        Theme.of(tester.element(find.byType(ChatPage))).brightness,
        Brightness.light,
        reason: '跟随档实时响应 platformBrightness（AUX-AC-17）',
      );
    });

    testWidgets('手动档：选深色即时生效，不随系统变化（AUX-AC-16）', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      final prefs = MemoryThemePrefs();
      late ProviderContainer container;
      await tester.pumpWidget(
        _themeScope(prefs, AppThemeMode.system, const CcHelperApp()),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );
      await container
          .read(appThemeModeProvider.notifier)
          .setMode(AppThemeMode.dark);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        Theme.of(tester.element(find.byType(ChatPage))).brightness,
        Brightness.dark,
        reason: '手动深色档即时生效（不重启、不退出重进）',
      );

      // 系统转深色不影响手动档（仍按应用内所选为准）。
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        Theme.of(tester.element(find.byType(ChatPage))).brightness,
        Brightness.dark,
      );
      await container
          .read(appThemeModeProvider.notifier)
          .setMode(AppThemeMode.light);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        Theme.of(tester.element(find.byType(ChatPage))).brightness,
        Brightness.light,
        reason: '手动浅色档即时生效',
      );
    });

    testWidgets('冷启动：首帧即按所选档渲染（不闪白，AUX-AC-18）', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      final prefs = MemoryThemePrefs();
      await prefs.setString(ThemePrefKeys.themeMode, 'dark');
      await tester.pumpWidget(
        _themeScope(
          prefs,
          AppThemeMode.fromName(prefs.getString(ThemePrefKeys.themeMode)),
          const CcHelperApp(),
        ),
      );
      // 只 pump 一帧：首帧就该是深色（若首帧浅色 = 闪白）。
      await tester.pump();
      expect(
        Theme.of(tester.element(find.byType(ChatPage))).brightness,
        Brightness.dark,
        reason: '冷启动首帧即按所选档渲染，不闪白',
      );
    });
  });
}
