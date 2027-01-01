// ============================================================================
// test/app_smoke_test.dart —— 骨架冒烟测试
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4「测试三层」
//       ①`flutter_test` 纯 Dart 单测（L1 移植镜像 + 金样本、状态机、契约解析）
//
// 【批 0 范围】
//   本批只验**骨架可装载**（空壳对话页能起来、主题三档接线不抛异常），
//   业务断言在对应批次补（批 1 对话、批 2 金样本、批 4 主题三档）。
// ============================================================================

import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/nav_intent.dart';
import 'package:cc_helper_app/tools/extra/extra_tools_pages.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('骨架：应用能装载并进入对话页', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: CcHelperApp()));
    expect(find.byType(ChatPage), findsOneWidget);
  });

  testWidgets('对话导航可打开五个独立工具页面', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: CcHelperApp()));
    final navigator = Navigator.of(tester.element(find.byType(ChatPage)));
    for (final item in const {
      ChatNavTarget.password: ExtraPasswordPage,
      ChatNavTarget.pomodoro: ExtraPomodoroPage,
      ChatNavTarget.barrage: ExtraBarragePage,
      ChatNavTarget.scoreboard: ExtraScoreboardPage,
      ChatNavTarget.ruler: ExtraRulerPage,
    }.entries) {
      final closed = navigator.pushNamed<void>(item.key.route);
      await tester.pumpAndSettle();
      expect(find.byType(item.value), findsOneWidget);
      navigator.pop();
      await tester.pumpAndSettle();
      await closed;
    }
  });

  test('令牌：基础表 50 + 身份色表 12 = 62 项，浅深名称集合一致', () {
    // 真源 docs/android/design/android-design-tokens.md：35 基础色 + 12 身份色 + 15 非颜色 = 62。
    expect(appTokenLightValues.length, 50);
    expect(appTokenDarkValues.length, 50);
    expect(appTokenBatch9LightValues.length, 12);
    expect(appTokenBatch9DarkValues.length, 12);
    expect(AppTokens.light.values.length, 62);
    expect(AppTokens.dark.values.length, 62);
    expect(
      AppTokens.light.values.keys.toSet(),
      equals(AppTokens.dark.values.keys.toSet()),
    );
    // 身份色表四名在两主题都可解析（浅 / 深取唯一真源 §3 同名异值）。
    for (final name in const <String>[
      'accent-6',
      'accent-bg-6',
      'accent-7',
      'accent-bg-7',
    ]) {
      expect(AppTokens.light.raw(name), isNotEmpty);
      expect(AppTokens.dark.raw(name), isNotEmpty);
    }
  });

  test('主题：三档 ↔ Flutter 内建 ThemeMode 一一对应', () {
    expect(AppThemeMode.system.themeMode, ThemeMode.system);
    expect(AppThemeMode.light.themeMode, ThemeMode.light);
    expect(AppThemeMode.dark.themeMode, ThemeMode.dark);
  });

  test('主题：跟随档按 platformBrightness 解析 effective', () {
    expect(
      effectiveThemeMode(AppThemeMode.system, Brightness.dark),
      AppThemeMode.dark,
    );
    expect(
      effectiveThemeMode(AppThemeMode.system, Brightness.light),
      AppThemeMode.light,
    );
    expect(
      effectiveThemeMode(AppThemeMode.light, Brightness.dark),
      AppThemeMode.light,
      reason: '固定档不受系统亮度影响',
    );
  });
}
