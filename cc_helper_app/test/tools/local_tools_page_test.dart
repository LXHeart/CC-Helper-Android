import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/tools/extra/extra_tool_descriptors.dart';
import 'package:cc_helper_app/tools/extra/extra_tools_pages.dart';
import 'package:cc_helper_app/tools/local_tool_registry.dart';
import 'package:cc_helper_app/tools/local_tools_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpTool(
  WidgetTester tester,
  Widget page, {
  bool dark = false,
  SettingsPrefs? prefs,
}) async {
  tester.view.physicalSize = const Size(320, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsPrefsProvider.overrideWith(
          (Ref ref) async => prefs ?? MemorySettingsPrefs(),
        ),
      ],
      child: MaterialApp(
        theme: buildTheme(dark ? AppTokens.dark : AppTokens.light),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('目录可按用途搜索并进入真实表单', (tester) async {
    await pumpTool(tester, const LocalToolsPage());
    await tester.tap(find.byKey(const Key('tool-search-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '温度');
    expect(find.text('单位换算'), findsOneWidget);
    await tester.pump();
    expect(find.text('日期间隔'), findsNothing);
    await tester.tap(find.widgetWithText(ListTile, '单位换算'));
    await tester.pumpAndSettle();
    expect(find.text('换算为'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('目录包含全部内置工具并支持分类过滤', (tester) async {
    expect(localToolItems, hasLength(20));
    await pumpTool(tester, const LocalToolsPage());
    await tester.tap(find.byKey(const Key('tool-search-toggle')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('开发文本'));
    await tester.tap(find.text('开发文本'));
    await tester.pump();
    expect(find.text('JSON 格式化'), findsOneWidget);
    expect(find.text('房贷计算器'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('目录总计至少34项、id唯一且木函工具可搜索和打开', (tester) async {
    final entries = registerLocalTools();
    final ids = entries.map((item) => item.id).toSet();
    expect(entries.length, greaterThanOrEqualTo(34));
    expect(ids, hasLength(entries.length));
    expect(
      entries.map((item) => item.id),
      containsAll(buildExtraToolEntries().map((entry) => entry.id)),
    );

    await pumpTool(tester, const LocalToolsPage());
    await tester.tap(find.byKey(const Key('tool-search-toggle')));
    await tester.pumpAndSettle();
    for (final entry in const <(String, String)>[
      ('科学计算器', '科学 计算'),
      ('个税计算器', '个人所得税'),
      ('盘古之白', '盘古'),
    ]) {
      final title = entry.$1;
      await tester.enterText(find.byType(TextField).first, entry.$2);
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      final toolTile = find.widgetWithText(ListTile, title);
      await tester.ensureVisible(toolTile);
      await tester.tap(toolTile);
      await tester.pumpAndSettle();
      expect(find.byType(LocalToolsPage), findsNothing);
      if (title == '科学计算器') {
        expect(find.byType(ExtraScientificCalculatorPage), findsOneWidget);
      } else if (title == '个税计算器') {
        expect(find.byType(ExtraTaxPage), findsOneWidget);
      } else {
        expect(find.byType(ExtraPanguPage), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('settings-topbar-back')));
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(find.text('最近使用'), findsOneWidget);
    // P1-7：首屏「最近使用」只留日常类——开发类的盘古之白不在此出现，
    // 搜到后仍可打开；日常类的科学计算器仍在最近使用里。
    expect(find.widgetWithText(ActionChip, '盘古之白'), findsNothing);
    final recentScientific = find.widgetWithText(ActionChip, '科学计算器');
    await tester.ensureVisible(recentScientific);
    await tester.tap(recentScientific);
    await tester.pumpAndSettle();
    expect(find.byType(ExtraScientificCalculatorPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('182 cm 转米、复制、修改清除旧结果、拒绝无穷、清空', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpTool(
      tester,
      const LocalToolFormPage(kind: 'convert', title: '单位换算'),
    );
    await tester.enterText(find.byType(TextField), '182');
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.text('1.82 米'), findsOneWidget);
    await tester.ensureVisible(find.text('复制结果'));
    await tester.tap(find.text('复制结果'));
    await tester.pumpAndSettle();
    expect(copied, '1.82 米');
    await tester.enterText(find.byType(TextField), 'Infinity');
    await tester.pump();
    expect(find.text('1.82 米'), findsNothing);
    await tester.ensureVisible(find.text('计算'));
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.text('请输入有效数值'), findsOneWidget);
    await tester.tap(find.text('清空输入'));
    await tester.pump();
    expect(find.text('请输入有效数值'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('日期间隔按自然日并拒绝不存在的日期', (tester) async {
    await pumpTool(
      tester,
      const LocalToolFormPage(kind: 'date', title: '日期间隔'),
      dark: true,
    );
    await tester.enterText(find.byType(TextField).at(0), '2026-12-07');
    await tester.enterText(find.byType(TextField).at(1), '2026-12-14');
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('相隔 7 天'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), '2026-02-30');
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.text('请检查输入'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('BMI 计算与随机候选走已有计算服务', (tester) async {
    await pumpTool(
      tester,
      const LocalToolFormPage(kind: 'bmi', title: 'BMI 计算'),
    );
    await tester.enterText(find.byType(TextField).at(0), '180');
    await tester.enterText(find.byType(TextField).at(1), '72');
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('22.2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await pumpTool(
      tester,
      const LocalToolFormPage(kind: 'random', title: '随机选择'),
      dark: true,
    );
    await tester.enterText(find.byType(TextField), '苹果\n香蕉');
    await tester.tap(find.widgetWithText(FilledButton, '随机选择'));
    await tester.pumpAndSettle();
    expect(find.text('计算结果'), findsOneWidget);
    final value = tester
        .widget<SelectableText>(find.byType(SelectableText))
        .data;
    expect(['苹果', '香蕉'], contains(value));
    expect(tester.takeException(), isNull);
  });
}
