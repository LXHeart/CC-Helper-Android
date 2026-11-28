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
//   · **脏偏好回落默认档**（不猜、不抛）。
//
// 【接线纪律】
//   · 覆盖一律放**根层**（D-B3-03 实证：嵌套 ProviderScope 的覆盖对依赖解析
//     不可见）→ 本文件全部用根层 `ProviderScope` / `ProviderContainer`；
//   · 主题偏好用 `MemoryThemePrefs` 替身（不碰真实平台通道）。
// ============================================================================

import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
