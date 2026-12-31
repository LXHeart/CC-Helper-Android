// 136 表 I · 工具箱 35 项逐行验收（正常值、边界、错误与复制出口）。
//
// 设备相关项（真实系统栏恢复、实体刻度校准）在这里只能验证数学口径与
// 页面行为，真机验收单列，不用本文件冒充。

import 'dart:convert';

import 'package:cc_helper_app/core_logic/kit/dev_tools.dart';
import 'package:cc_helper_app/core_logic/kit/kit.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/tools/extra/extra_tools_logic.dart';
import 'package:cc_helper_app/tools/extra/extra_tools_pages.dart';
import 'package:cc_helper_app/tools/kit_dev_tools_page.dart';
import 'package:cc_helper_app/tools/kit_finance_tools_page.dart';
import 'package:cc_helper_app/tools/kit_life_tools_page.dart';
import 'package:cc_helper_app/tools/local_tool_registry.dart';
import 'package:cc_helper_app/tools/local_tools_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  SettingsPrefs? prefs,
  Size size = const Size(420, 900),
  bool dark = false,
  double textScale = 1,
  bool disableAnimations = false,
}) async {
  tester.view.physicalSize = size;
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  if (finder.hitTestable().evaluate().isEmpty) await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _tapText(WidgetTester tester, String text) =>
    _tap(tester, find.text(text));

Future<void> _submit(WidgetTester tester, String label) async {
  await _tap(tester, find.widgetWithText(FilledButton, label));
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _selectDropdown(
  WidgetTester tester,
  Finder dropdown,
  String option,
) async {
  await _tap(tester, dropdown);
  await _tap(tester, find.text(option).last);
}

Future<void> _toggleSwitchNear(WidgetTester tester, String label) async {
  final row = find.ancestor(of: find.text(label), matching: find.byType(Row));
  await _tap(tester, find.descendant(of: row.first, matching: find.byType(Switch)));
}

List<String> _mockClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<Object?, Object?>;
        copied.add(args['text']! as String);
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
  return copied;
}

String _selectable(WidgetTester tester) => tester
    .widgetList<SelectableText>(find.byType(SelectableText))
    .map((widget) => widget.data ?? '')
    .join('\n');

String _resultText(WidgetTester tester) {
  final scoped = find.descendant(
    of: find.byKey(const ValueKey('tool-result')),
    matching: find.byType(SelectableText),
  );
  if (scoped.evaluate().isNotEmpty) {
    return tester.widget<SelectableText>(scoped.first).data!;
  }
  return tester.widgetList<SelectableText>(find.byType(SelectableText)).single.data!;
}

String _money(double value) => '¥${value.toStringAsFixed(2)}';

Future<void> _press(WidgetTester tester, String key) =>
    _tap(tester, find.byKey(ValueKey(key)));

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(ValueKey(key)), text);
  await tester.pump();
}

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data!;

List<String> _mockPlatformCalls(WidgetTester tester) {
  final calls = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      calls.add(call.method);
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return calls;
}

void main() {
  testWidgets('CC-0198 弹幕滚动只重绘，连续 60 帧复用同一画笔和排版', (tester) async {
    await _pump(tester, const ExtraBarragePage());
    await _enter(tester, 'barrage', '相同文案' * 100);
    await _press(tester, 'fullscreen');
    await tester.pump(const Duration(milliseconds: 400));
    final paint = find.byKey(const ValueKey('barrage-scrolling'));
    final first = tester.widget<CustomPaint>(paint).painter!;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.widget<CustomPaint>(paint).painter, same(first));
    }
    await tester.tap(find.byKey(const ValueKey('leave-fullscreen')));
    await tester.pumpAndSettle();
  });

  testWidgets('CC-0199 关闭动画时弹幕可以手动滚至末尾和返回', (tester) async {
    await _pump(tester, const ExtraBarragePage(),
        size: const Size(900, 420), disableAnimations: true);
    final text = '开头${'长句' * 100}末尾';
    await _enter(tester, 'barrage', text);
    await _press(tester, 'fullscreen');
    await tester.pumpAndSettle();
    final scroll = find.byKey(const ValueKey('barrage-static'));
    final content = find.descendant(of: scroll, matching: find.text(text));
    final bounds = tester.getRect(scroll);
    final start = tester.getRect(content);
    expect(start.left, greaterThanOrEqualTo(bounds.left));
    expect(start.right, greaterThan(bounds.right));
    await tester.pump(const Duration(seconds: 5));
    expect(tester.getRect(content), start);
    await tester.drag(scroll, Offset(-start.width, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(content).right, lessThanOrEqualTo(bounds.right));
    await tester.tap(find.byKey(const ValueKey('leave-fullscreen')));
    await tester.pumpAndSettle();
    expect(find.byType(ExtraBarragePage), findsOneWidget);
  });

  testWidgets('CC-0200 1200 行按需构建，报告完整，末行可见', (tester) async {
    final copied = _mockClipboard(tester);
    await _pump(tester, const ExtraTextDiffPage());
    final a = List.generate(600, (i) => '旧$i').join('\n');
    final b = List.generate(600, (i) => '新$i').join('\n');
    await _enter(tester, 'original', a);
    await _enter(tester, 'updated', b);
    await _press(tester, 'compare');
    final rendered = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('diff-line-'),
    );
    expect(rendered.evaluate().length, inInclusiveRange(1, 40));
    await _press(tester, 'copy-diff');
    expect(copied.single, compareTextLines(a, b).report);
    expect(copied.single.split('\n'), hasLength(1201));
    final viewport = find.byType(Scrollable).first;
    final position = tester.state<ScrollableState>(viewport).position;
    for (var i = 0; i < 3; i++) {
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const ValueKey('diff-line-1199')), findsOneWidget);
    expect(tester.getBottomLeft(find.text('新599')).dy, lessThanOrEqualTo(900));
  });

  testWidgets('tools：34 项全部从目录逐类打开，入口与分类一致', (tester) async {
    final entries = registerLocalTools();
    expect(entries, hasLength(34));
    expect(entries.map((entry) => entry.id).toSet(), hasLength(34));

    await _pump(tester, const LocalToolsPage());
    await tester.tap(find.byKey(const Key('tool-search-toggle')));
    await tester.pumpAndSettle();
    for (final entry in entries) {
      await tester.enterText(find.byType(TextField), entry.title);
      await tester.pump();
      final tile = find.widgetWithText(ListTile, entry.title);
      expect(tile, findsOneWidget, reason: '搜索能命中 ${entry.title}');
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.byType(LocalToolsPage), findsNothing);
      expect(find.byType(Scaffold), findsWidgets);
      expect(tester.takeException(), isNull, reason: '${entry.title} 打开无异常');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(LocalToolsPage), findsOneWidget);
    }
  });

  testWidgets('tools：隐藏开发文本工具后，目录/搜索/收藏/最近入口各自如实', (
    tester,
  ) async {
    final prefs = MemorySettingsPrefs(<String, Object>{
      SettingsPrefKeys.devToolsHidden: true,
      SettingsPrefKeys.toolFavorites: '["jsonfmt"]',
    });
    await _pump(tester, const LocalToolsPage(), prefs: prefs);
    await tester.tap(find.byKey(const Key('tool-search-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('单位换算'), findsOneWidget);
    expect(find.textContaining('开发文本 · '), findsNothing);
    expect(find.text('收藏'),findsNothing);
    expect(find.text('JSON 格式化'),findsNothing);
    await tester.enterText(find.byType(TextField),'JSON');await tester.pumpAndSettle();
    expect(find.text('JSON 格式化'),findsNothing);
    expect(prefs.getString(SettingsPrefKeys.toolFavorites),contains('jsonfmt'));
    expect(tester.takeException(), isNull);
  });

  group('tool-0 ~ tool-3 · 本地计算表单', () {
    testWidgets('tool-0 单位：1 千米=1000 米、0 摄氏度=32 华氏度、方向互换', (
      tester,
    ) async {
      await _pump(
        tester,
        const LocalToolFormPage(kind: 'convert', title: '单位换算'),
      );
      Finder dropdowns() => find.byType(DropdownButtonFormField<String>);
      await _selectDropdown(tester, dropdowns().at(1), '千米 (km)');
      await tester.enterText(find.byType(TextField), '1');
      await _submit(tester, '计算');
      expect(_selectable(tester), '1000 米');

      await _selectDropdown(tester, dropdowns().at(0), '温度');
      await tester.enterText(find.byType(TextField), '0');
      await _submit(tester, '计算');
      expect(_selectable(tester), '32 °F');

      await _selectDropdown(tester, dropdowns().at(1), '华氏度 (f)');
      await _selectDropdown(tester, dropdowns().at(2), '摄氏度 (c)');
      await tester.enterText(find.byType(TextField), '32');
      await _submit(tester, '计算');
      expect(_selectable(tester), '0 °C');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-1 日期间隔：闰年 2 天边界与同日 0 天', (tester) async {
      await _pump(
        tester,
        const LocalToolFormPage(kind: 'date', title: '日期间隔'),
      );
      await tester.enterText(find.byType(TextField).at(0), '2024-02-28');
      await tester.enterText(find.byType(TextField).at(1), '2024-03-01');
      await _submit(tester, '计算');
      expect(find.textContaining('相隔 2 天'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), '2024-02-28');
      await _submit(tester, '计算');
      expect(find.textContaining('相隔 0 天'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-2 BMI：180cm/81kg=25、年龄留空只算 BMI、身高 0 拒绝', (
      tester,
    ) async {
      await _pump(
        tester,
        const LocalToolFormPage(kind: 'bmi', title: 'BMI 与基础代谢'),
      );
      await tester.enterText(find.byType(TextField).at(0), '180');
      await tester.enterText(find.byType(TextField).at(1), '81');
      await _submit(tester, '计算');
      expect(_selectable(tester), 'BMI 25');
      expect(_selectable(tester), isNot(contains('基础代谢')));

      await tester.enterText(find.byType(TextField).at(2), '30');
      await _submit(tester, '计算');
      expect(_selectable(tester), contains('基础代谢（BMR）约'));
      expect(_selectable(tester), contains('每日消耗（TDEE）约'));

      await tester.enterText(find.byType(TextField).at(0), '0');
      await _submit(tester, '计算');
      expect(find.text('身高要大于 0 才算得出 BMI。'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-3 随机选择：单候选必中、空候选提示、重选只命中候选集', (
      tester,
    ) async {
      await _pump(
        tester,
        const LocalToolFormPage(kind: 'random', title: '随机选择'),
      );
      await tester.enterText(find.byType(TextField), 'A');
      await _submit(tester, '随机选择');
      expect(_selectable(tester), 'A');

      await tester.enterText(find.byType(TextField), '\n \n');
      await _submit(tester, '随机选择');
      expect(find.text('至少给一个选项才选得出来。'), findsOneWidget);
      expect(_selectable(tester), isNot('A'));

      await tester.enterText(find.byType(TextField), '苹果\n香蕉\n葡萄');
      await _submit(tester, '随机选择');
      final picked = _selectable(tester);
      expect(<String>['苹果', '香蕉', '葡萄'], contains(picked));
      expect(tester.takeException(), isNull);
    });
  });

  group('tool-4 ~ tool-7 · 金融与生活工具', () {
    testWidgets('tool-4 房贷：万元/元等价，本息与本金首期及总利息一致', (
      tester,
    ) async {
      await _pump(tester, const KitFinanceToolPage(kind: 'mortgage'));
      await tester.enterText(find.byType(TextField).at(0), '10');
      await tester.enterText(find.byType(TextField).at(1), '30');
      await tester.enterText(find.byType(TextField).at(2), '5');
      await _submit(tester, '计算');
      final wanText = _selectable(tester);
      final plan = kitMortgagePlan(<String, dynamic>{
        'principal': 100000,
        'years': 30,
        'annualRate': 5,
        'method': 'equal',
      })!;
      expect(wanText, contains(_money((plan['first']! as num).toDouble())));
      expect(wanText, contains(_money((plan['totalInterest']! as num).toDouble())));

      await _tapText(tester, '元');
      await tester.enterText(find.byType(TextField).at(0), '100000');
      await _submit(tester, '计算');
      expect(_selectable(tester), wanText, reason: '10 万元与 100000 元结果一致');

      await _tapText(tester, '等额本金');
      await _submit(tester, '计算');
      final principalPlan = kitMortgagePlan(<String, dynamic>{
        'principal': 100000,
        'years': 30,
        'annualRate': 5,
        'method': 'principal',
      })!;
      final principalText = _selectable(tester);
      expect(principalText, contains('首月月供'));
      expect(
        principalText,
        contains(_money((principalPlan['first']! as num).toDouble())),
      );
      expect(
        principalText,
        contains(_money((principalPlan['totalInterest']! as num).toDouble())),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-5 定投：正算后再用终值反推月供，误差只在显示舍入', (
      tester,
    ) async {
      await _pump(tester, const KitFinanceToolPage(kind: 'invest'));
      await tester.enterText(find.byType(TextField).at(0), '1000');
      await tester.enterText(find.byType(TextField).at(1), '5');
      await tester.enterText(find.byType(TextField).at(2), '6');
      await _submit(tester, '计算');
      final plan = kitInvestPlan(<String, dynamic>{
        'monthly': 1000,
        'years': 5,
        'annualRate': 6,
      })!;
      final future = (plan['future']! as num).toDouble();
      expect(_selectable(tester), contains(_money(future)));

      await _tap(
        tester,
        find.widgetWithText(SwitchListTile, '按目标金额反推每月定投'),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(0), future.toStringAsFixed(2));
      await _submit(tester, '计算');
      final text = _selectable(tester);
      final match = RegExp(r'每月约需定投 ¥([0-9.]+)').firstMatch(text);
      expect(match, isNotNull);
      expect(double.parse(match!.group(1)!), closeTo(1000, 0.05));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-6 农历：2024-02-10 正月初一、今天回系统日、越界提示', (
      tester,
    ) async {
      await _pump(tester, const KitLifeToolPage(kind: 'lunar'));
      await tester.enterText(find.byType(TextField), '2024-02-10');
      await _submit(tester, '查询');
      expect(_selectable(tester), contains('正月初一'));

      final now = DateTime.now();
      String p(int value) => value.toString().padLeft(2, '0');
      final today = '${now.year}-${p(now.month)}-${p(now.day)}';
      await _tapText(tester, '今天');
      expect(_selectable(tester), contains('公历：$today'));

      await tester.enterText(find.byType(TextField), '2101-01-01');
      await _submit(tester, '查询');
      expect(find.textContaining('超范围'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-7 亲戚：爸爸→妈妈得奶奶，退一步回爸爸，清空关系链', (
      tester,
    ) async {
      await _pump(tester, const KitLifeToolPage(kind: 'kinship'));
      await _tap(tester, find.widgetWithText(OutlinedButton, '父'));
      await _tap(tester, find.widgetWithText(OutlinedButton, '母'));
      final field = find.byType(TextField);
      expect(
        tester.widget<TextField>(field).controller!.text,
        '爸爸 的 妈妈',
      );
      await _submit(tester, '计算称呼');
      expect(_selectable(tester), contains('奶奶'));
      expect(_selectable(tester), contains('爸爸的妈妈'));

      await _tapText(tester, '退格');
      expect(tester.widget<TextField>(field).controller!.text, '爸爸');
      await _submit(tester, '计算称呼');
      expect(_selectable(tester), contains('爸爸'));

      await _tapText(tester, '清空输入');
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.text('查询结果'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('tool-8 ~ tool-12 · 计算与生成', () {
    testWidgets('tool-8 科学计算器：优先级、角度制、错误保留输入与历史回填', (
      tester,
    ) async {
      await _pump(tester, const ExtraScientificCalculatorPage());
      await _enter(tester, 'expression', '2 + 3 × 4');
      await _press(tester, 'calculate');
      expect(_resultText(tester), '14');

      await _enter(tester, 'expression', 'sin(30)');
      await _press(tester, 'calculate');
      expect(_resultText(tester), '0.5');

      await _enter(tester, 'expression', '2 + @');
      await _press(tester, 'calculate');
      var expectedError = '';
      try {
        evaluateScientific('2 + @');
      } on FormatException catch (error) {
        expectedError = error.message;
      }
      expect(expectedError, isNotEmpty);
      expect(_resultText(tester), expectedError);
      expect(find.text('请检查输入'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('expression')))
            .controller!
            .text,
        '2 + @',
        reason: '错误表达式保留原输入',
      );

      await _press(tester, 'calc-history-1');
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('expression')))
            .controller!
            .text,
        '2 + 3 × 4',
      );
      await _press(tester, 'calculate');
      expect(_resultText(tester), '14');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-9 个税：起征点内为零、跨档金额、扣除项与五险一金校验', (
      tester,
    ) async {
      await _pump(tester, const ExtraTaxPage());
      await _enter(tester, 'salary', '3000');
      await _press(tester, 'calculate');
      expect(_resultText(tester), contains('全年应纳税所得额：0.00 元'));
      expect(_resultText(tester), contains('适用税率：0%'));
      expect(_resultText(tester), contains('全年个税：0.00 元'));

      await _enter(tester, 'salary', '20000');
      await _press(tester, 'calculate');
      expect(_resultText(tester), contains('全年应纳税所得额：180000.00 元'));
      expect(_resultText(tester), contains('适用税率：20%'));
      expect(_resultText(tester), contains('全年个税：19080.00 元'));

      await _enter(tester, 'insurance', '2000');
      await _enter(tester, 'deduction', '1000');
      await _press(tester, 'calculate');
      expect(_resultText(tester), contains('全年应纳税所得额：144000.00 元'));
      expect(_resultText(tester), contains('适用税率：10%'));
      expect(_resultText(tester), contains('全年个税：11880.00 元'));

      await _enter(tester, 'salary', '3000');
      await _enter(tester, 'insurance', '4000');
      await _press(tester, 'calculate');
      expect(_resultText(tester), '个人五险一金不能超过月薪');
      expect(find.text('请检查输入'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-10 时间：23:50 加 20 分钟跨日，再减回 23:50', (tester) async {
      await _pump(tester, const ExtraTimeCalculatorPage());
      await _selectDropdown(
        tester,
        find.byKey(const ValueKey('模式-duration')),
        '时刻推算',
      );
      await _enter(tester, 'start', '23:50');
      await _enter(tester, 'hours', '0');
      await _enter(tester, 'minutes', '20');
      await _press(tester, 'calculate');
      expect(_resultText(tester), '目标时刻：00:10\n跨天天数：+1 天');

      await _toggleSwitchNear(tester, '减去（关闭为加上）');
      await _enter(tester, 'start', '00:10');
      await _press(tester, 'calculate');
      expect(_resultText(tester), '目标时刻：23:50\n跨天天数：-1 天');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-11 中文大写：1001.05 财务大写与普通中文数字', (tester) async {
      await _pump(tester, const ExtraChineseNumberPage());
      await _enter(tester, 'number', '1001.05');
      await _press(tester, 'calculate');
      expect(_resultText(tester), '壹仟零壹元零伍分');

      await _toggleSwitchNear(tester, '财务人民币大写（关闭为普通中文数字）');
      await _press(tester, 'calculate');
      expect(_resultText(tester), '一千零一点零五');

      await _toggleSwitchNear(tester, '财务人民币大写（关闭为普通中文数字）');
      await _enter(tester, 'number', '1.234');
      await _press(tester, 'calculate');
      expect(_resultText(tester), '整数最多十二位，小数最多两位');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-12 密码：仅数字 12 位，取消全部字符集时阻止生成', (
      tester,
    ) async {
      await _pump(tester, const ExtraPasswordPage());
      tester.widget<Slider>(find.byType(Slider)).onChanged!(12);
      await tester.pump();
      await _toggleSwitchNear(tester, '大写字母');
      await _toggleSwitchNear(tester, '小写字母');
      await _toggleSwitchNear(tester, '符号');
      await _press(tester, 'generate');
      expect(_resultText(tester), matches(RegExp(r'^\d{12}$')));

      await _toggleSwitchNear(tester, '数字');
      await _press(tester, 'generate');
      expect(_resultText(tester), '长度须为 6–64，且至少勾选一类字符');
      expect(find.text('请检查输入'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('tool-13 ~ tool-18 · 生活与展示', () {
    testWidgets('tool-13 番茄钟：启动、暂停、继续、重置与离页释放计时', (tester) async {
      await _pump(tester, const ExtraPomodoroPage());
      expect(_textOf(tester, 'countdown'), '00:25:00');
      expect(_textOf(tester, 'timer-status'), '尚未开始或已暂停');

      await _press(tester, 'start');
      await tester.pump(const Duration(seconds: 2));
      expect(_textOf(tester, 'countdown'), '00:24:58');
      expect(_textOf(tester, 'timer-status'), '正在计时');

      await _press(tester, 'pause');
      await tester.pump(const Duration(seconds: 5));
      expect(_textOf(tester, 'countdown'), '00:24:58');
      expect(_textOf(tester, 'timer-status'), '尚未开始或已暂停');

      await _press(tester, 'start');
      await tester.pump(const Duration(seconds: 1));
      expect(_textOf(tester, 'countdown'), '00:24:57');

      await _press(tester, 'reset');
      expect(_textOf(tester, 'countdown'), '00:25:00');
      expect(_textOf(tester, 'timer-status'), '尚未开始或已暂停');

      await _press(tester, 'start');
      await tester.pump(const Duration(seconds: 2));
      expect(_textOf(tester, 'countdown'), '00:24:58');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 30));
      expect(tester.takeException(), isNull);

      await _pump(tester, const ExtraPomodoroPage());
      expect(_textOf(tester, 'countdown'), '00:25:00');
      expect(_textOf(tester, 'timer-status'), '尚未开始或已暂停');
    });

    testWidgets('tool-14 硬币骰子：十次六面骰均在 1–6，统计与清空归零', (
      tester,
    ) async {
      await _pump(tester, const ExtraCoinDicePage());
      expect(find.text('本次统计：正面 0 次 / 反面 0 次'), findsOneWidget);
      var heads = 0;
      var tails = 0;
      for (var index = 0; index < 10; index++) {
        await _press(tester, 'generate');
        final result = _resultText(tester);
        if (result == '正面') {
          heads++;
        } else {
          expect(result, '反面');
          tails++;
        }
      }
      expect(heads + tails, 10);
      expect(find.text('本次统计：正面 $heads 次 / 反面 $tails 次'), findsOneWidget);

      await _selectDropdown(
        tester,
        find.byKey(const ValueKey('玩法-coin')),
        '掷骰子',
      );
      for (var index = 0; index < 10; index++) {
        await _press(tester, 'generate');
        final text = _resultText(tester);
        final match = RegExp(r'每颗点数：(\d+)').firstMatch(text);
        expect(match, isNotNull);
        final value = int.parse(match!.group(1)!);
        expect(value, inInclusiveRange(1, 6));
        expect(text, contains('总和：$value'));
      }
      expect(find.textContaining('6 面骰：'), findsNWidgets(10));

      await _tapText(tester, '清空本次统计与历史');
      expect(find.text('最近历史'), findsNothing);
      expect(find.textContaining('6 面骰：'), findsNothing);

      await _selectDropdown(
        tester,
        find.byKey(const ValueKey('玩法-dice')),
        '抛硬币',
      );
      expect(find.text('本次统计：正面 0 次 / 反面 0 次'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-15 随机数：1–3 无放回抽 3 覆盖全集，抽 4 提示区间不足', (
      tester,
    ) async {
      await _pump(tester, const ExtraRandomNumberPage());
      await _enter(tester, 'minimum', '1');
      await _enter(tester, 'maximum', '3');
      await _enter(tester, 'count', '3');
      await _toggleSwitchNear(tester, '允许重复');
      await _press(tester, 'generate');
      final values = _resultText(tester).split('、');
      expect(values, hasLength(3));
      expect(values.toSet(), {'1', '2', '3'});

      await _enter(tester, 'count', '4');
      await _press(tester, 'generate');
      expect(_resultText(tester), '不重复时，生成个数不能超过区间长度');
      expect(find.text('请检查输入'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-16 弹幕：竖屏旋转画布全屏、轻点显隐返回、系统返回不异常', (
      tester,
    ) async {
      final calls = _mockPlatformCalls(tester);
      await _pump(tester, const ExtraBarragePage());
      await _enter(tester, 'barrage', '欢迎来到手持弹幕展示现场');
      tester.widget<Slider>(find.byType(Slider).at(1)).onChanged!(5);
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('fullscreen')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('barrage-display')), findsOneWidget);
      expect(
        tester
            .widgetList<RotatedBox>(find.byType(RotatedBox))
            .any((box) => box.quarterTurns == 1),
        isTrue,
      );
      expect(tester.view.physicalSize, const Size(420, 900));
      expect(calls, isNot(contains('SystemChrome.setPreferredOrientations')));
      expect(calls, isNot(contains('SystemChrome.setEnabledSystemUIMode')));

      await tester.tap(find.byKey(const ValueKey('barrage-display')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const ValueKey('leave-fullscreen')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('barrage-display')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const ValueKey('leave-fullscreen')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('leave-fullscreen')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.byKey(const ValueKey('barrage-display')), findsNothing);
      expect(find.byKey(const ValueKey('fullscreen')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fullscreen')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('barrage-display')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.byKey(const ValueKey('barrage-display')), findsNothing);
      expect(find.byKey(const ValueKey('fullscreen')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-17 记分牌：只撤销最近一步，四队分别加分与全部归零', (tester) async {
      await _pump(tester, const ExtraScoreboardPage());
      expect(_textOf(tester, 'score-0'), '0');
      expect(_textOf(tester, 'score-1'), '0');

      await _press(tester, 'score-0-2');
      await _press(tester, 'score-1-1');
      expect(_textOf(tester, 'score-0'), '2');
      expect(_textOf(tester, 'score-1'), '1');
      await _press(tester, 'undo');
      expect(_textOf(tester, 'score-0'), '2');
      expect(_textOf(tester, 'score-1'), '0');

      await _selectDropdown(
        tester,
        find.byKey(const ValueKey('队伍数量-2')),
        '4 队',
      );
      for (var index = 0; index < 4; index++) {
        expect(_textOf(tester, 'score-$index'), '0');
      }
      await _press(tester, 'score-3-3');
      expect(_textOf(tester, 'score-3'), '3');
      await _press(tester, 'reset');
      for (var index = 0; index < 4; index++) {
        expect(_textOf(tester, 'score-$index'), '0');
      }
      await _press(tester, 'undo');
      expect(_textOf(tester, 'score-3'), '3');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-18 尺子：厘米英寸互换、微调游标、校准与旋转视口', (
      tester,
    ) async {
      await _pump(tester, const ExtraRulerPage());
      String distanceText() => _textOf(tester, 'ruler-distance');
      expect(
        distanceText(),
        '游标间距：${rulerDistance(180).toStringAsFixed(2)} cm',
      );

      await _toggleSwitchNear(tester, '英寸 inch（关闭为厘米 cm）');
      expect(
        distanceText(),
        '游标间距：${rulerDistance(180, inches: true).toStringAsFixed(2)} inch',
      );
      await _toggleSwitchNear(tester, '英寸 inch（关闭为厘米 cm）');

      final up = find.widgetWithText(OutlinedButton, '向上 1 px');
      final down = find.widgetWithText(OutlinedButton, '向下 1 px');
      expect(up, findsNWidgets(2));
      expect(down, findsNWidgets(2));
      await _tap(tester, up.at(0));
      expect(
        distanceText(),
        '游标间距：${rulerDistance(181).toStringAsFixed(2)} cm',
      );
      await _tap(tester, down.at(1));
      expect(
        distanceText(),
        '游标间距：${rulerDistance(182).toStringAsFixed(2)} cm',
      );

      tester.widget<Slider>(find.byType(Slider)).onChanged!(1.2);
      await tester.pump();
      expect(
        distanceText(),
        '游标间距：${rulerDistance(182, calibration: 1.2).toStringAsFixed(2)} cm',
      );

      tester.view.physicalSize = const Size(800, 400);
      await tester.pump();
      expect(
        distanceText(),
        '游标间距：${rulerDistance(182, calibration: 1.2).toStringAsFixed(2)} cm',
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('tool-19 ~ tool-24 · 开发文本（一）', () {
    testWidgets('tool-19 JSON：格式化与压缩等值，缺右括号提示并保留原文', (
      tester,
    ) async {
      await _pump(tester, const KitDevToolPage(kind: 'jsonfmt'));
      const source = '{"a":{"b":[1,2]}}';
      await tester.enterText(find.byType(TextField), source);
      await tester.pump();
      await _submit(tester, '处理');
      final pretty = _resultText(tester);
      expect(jsonDecode(pretty), jsonDecode(source));
      expect(pretty, contains('\n'));

      await _tap(tester, find.widgetWithText(SwitchListTile, '压缩 JSON'));
      await _submit(tester, '处理');
      final compact = _resultText(tester);
      expect(jsonDecode(compact), jsonDecode(source));
      expect(compact, isNot(contains('\n')));

      const broken = '{"a":1';
      await tester.enterText(find.byType(TextField), broken);
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), startsWith('JSON 格式无效（位置 '));
      expect(find.text('请检查输入'), findsOneWidget);
      expect(find.text('处理结果'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        broken,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-20 Base64：中文换行往返一致，非法输入不沿用旧结果', (
      tester,
    ) async {
      await _pump(tester, const KitDevToolPage(kind: 'base64'));
      const source = '中文\n换行';
      await tester.enterText(find.byType(TextField), source);
      await tester.pump();
      await _submit(tester, '处理');
      final encoded = _resultText(tester);
      expect(utf8.decode(base64Decode(encoded)), source);

      await _tap(tester, find.widgetWithText(OutlinedButton, '解码'));
      await tester.enterText(find.byType(TextField), encoded);
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), source);

      await tester.enterText(find.byType(TextField), '!!!');
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), '这段不是合法的 Base64，解不了。');
      expect(find.text('处理结果'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-21 URL：空格加号编码、解码还原与残缺百分号拦截', (
      tester,
    ) async {
      await _pump(tester, const KitDevToolPage(kind: 'urlcode'));
      await tester.enterText(find.byType(TextField), 'a b+c');
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), 'a%20b%2Bc');

      await _tap(tester, find.widgetWithText(OutlinedButton, '解码'));
      await tester.enterText(find.byType(TextField), 'a%20b%2Bc');
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), 'a b+c');

      await tester.enterText(find.byType(TextField), '%ZZ');
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), '这段不是合法的 URL 编码，解不了。');
      expect(find.text('处理结果'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-22 时间戳：秒与毫秒同一时刻，本地时间反算一致', (tester) async {
      await _pump(tester, const KitDevToolPage(kind: 'timestamp'));
      await _tap(tester, find.widgetWithText(OutlinedButton, '时间戳转日期'));
      final expected = devFormatDateTime(
        1700000000000,
        <String, Object>{
          'tzOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
        },
      )['out'] as String;
      for (final input in ['1700000000', '1700000000000']) {
        await tester.enterText(find.byType(TextField), input);
        await tester.pump();
        await _submit(tester, '处理');
        expect(_resultText(tester), expected);
      }

      await _tap(tester, find.widgetWithText(OutlinedButton, '日期转时间戳'));
      await tester.enterText(find.byType(TextField), expected);
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), '1700000000');

      await _tap(tester, find.widgetWithText(OutlinedButton, '当前时间戳'));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        matches(RegExp(r'^\d{10}$')),
      );
      expect(_resultText(tester), matches(RegExp(r'^\d{10}$')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-23 Cron：0 9 * * 1 解析为周一 09:00，字段缺失报错', (
      tester,
    ) async {
      await _pump(tester, const KitDevToolPage(kind: 'cron'));
      await tester.enterText(find.byType(TextField), '0 9 * * 1');
      await tester.pump();
      await _submit(tester, '处理');
      final text = _resultText(tester);
      expect(text, contains('解析结果：'));
      expect(text, contains('近期触发时间：'));
      final times = text
          .split('\n')
          .where(
            (line) => RegExp(
              r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$',
            ).hasMatch(line),
          )
          .toList();
      expect(times, hasLength(5));
      for (final line in times) {
        final time = DateTime.parse(line);
        expect(time.weekday, DateTime.monday);
        expect(time.hour, 9);
        expect(time.minute, 0);
      }

      await tester.enterText(find.byType(TextField), '0 9 * *');
      await tester.pump();
      await _submit(tester, '处理');
      expect(
        _resultText(tester),
        'Cron 表达式无效，需要五段分、时、日、月、周字段。',
      );
      expect(find.text('请检查输入'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-24 颜色：HEX 转 RGB/HSL 与预览，分量越界拦截', (tester) async {
      await _pump(tester, const KitDevToolPage(kind: 'colorconv'));
      await tester.enterText(find.byType(TextField), '#FF0000');
      await tester.pump();
      expect(
        _resultText(tester),
        'HEX #FF0000\nRGB rgb(255, 0, 0)\nHSL hsl(0, 100%, 50%)',
      );
      final preview = tester.widget<Container>(
        find.byKey(const ValueKey('local-tool-color-preview')),
      );
      expect(
        (preview.decoration! as BoxDecoration).color,
        const Color(0xFFFF0000),
      );

      await tester.enterText(find.byType(TextField), 'rgb(256,0,0)');
      await tester.pump();
      expect(_resultText(tester), '无法识别颜色格式，请输入 HEX、RGB 或 HSL 格式。');
      expect(
        find.byKey(const ValueKey('local-tool-color-preview')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('tool-25 ~ tool-30 · 开发文本（二）', () {
    testWidgets('tool-25 哈希：abc 的 SHA256 与三种摘要复制一致', (tester) async {
      final copied = _mockClipboard(tester);
      await _pump(tester, const KitDevToolPage(kind: 'hash'));
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.pump();
      await _submit(tester, '处理');
      expect(
        _resultText(tester),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );

      await _tap(tester, find.widgetWithText(OutlinedButton, '全部三种'));
      await _submit(tester, '处理');
      final all = devHashAll('abc');
      final threeLines = 'MD5 ${all['md5']}\nSHA1 ${all['sha1']}\nSHA256 ${all['sha256']}';
      expect(_resultText(tester), threeLines);
      expect(threeLines, contains('MD5 900150983cd24fb0d6963f7d28e17f72'));
      expect(threeLines, contains('SHA1 a9993e364706816aba3e25717850c26c9cd0d89d'));

      await _tap(tester, find.widgetWithText(TextButton, '复制结果'));
      expect(copied, [threeLines]);
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-26 UUID：十个去连字符大写 v4 互异，数量 0 与 11 拦截', (
      tester,
    ) async {
      await _pump(tester, const KitDevToolPage(kind: 'uuid'));
      await tester.enterText(find.byType(TextField).first, '10');
      await tester.pump();
      await _tap(tester, find.widgetWithText(SwitchListTile, '大写字母'));
      await _tap(tester, find.widgetWithText(SwitchListTile, '移除连字符'));
      await _submit(tester, '处理');
      final upper = _resultText(tester).split('\n');
      expect(upper, hasLength(10));
      expect(upper.toSet(), hasLength(10));
      for (final line in upper) {
        expect(line, matches(RegExp(r'^[0-9A-F]{32}$')));
      }

      await _tap(tester, find.widgetWithText(SwitchListTile, '大写字母'));
      await _tap(tester, find.widgetWithText(SwitchListTile, '移除连字符'));
      await _submit(tester, '处理');
      final lower = _resultText(tester).split('\n');
      expect(lower, hasLength(10));
      for (final line in lower) {
        expect(
          line,
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        );
      }

      for (final count in ['0', '11']) {
        await tester.enterText(find.byType(TextField).first, count);
        await tester.pump();
        await _submit(tester, '处理');
        expect(_resultText(tester), '生成数量请输入 1 至 10 的整数。');
        expect(find.text('处理结果'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-27 进制：FF 得 255 与 11111111，二进制输入 2 提示错误', (
      tester,
    ) async {
      await _pump(tester, const KitDevToolPage(kind: 'radix'));
      await _tap(tester, find.widgetWithText(OutlinedButton, '16').first);
      await _tap(tester, find.widgetWithText(OutlinedButton, '10').last);
      await tester.enterText(find.byType(TextField), 'FF');
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), '255');

      await _tap(tester, find.widgetWithText(OutlinedButton, '2').last);
      await _submit(tester, '处理');
      expect(_resultText(tester), '11111111');

      await _tap(tester, find.widgetWithText(OutlinedButton, '2').first);
      await tester.enterText(find.byType(TextField), '2');
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), '「2」不是 2 进制能表示的数。');
      expect(find.text('请检查输入'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-28 全角半角：A1 中 转全角再转回，全角空格与中文保留', (
      tester,
    ) async {
      await _pump(tester, const KitDevToolPage(kind: 'fullwidth'));
      await tester.enterText(find.byType(TextField), 'A1 中');
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), 'Ａ１　中');

      await _tap(tester, find.widgetWithText(OutlinedButton, '全角转半角'));
      await tester.enterText(find.byType(TextField), 'Ａ１　中');
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), 'A1 中');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-29 去重排序：忽略大小写与保留大小写两种结果及条数', (
      tester,
    ) async {
      await _pump(tester, const KitDevToolPage(kind: 'dedupe'));
      await tester.enterText(find.byType(TextField), 'b\nA\na\n\n');
      await tester.pump();
      await _submit(tester, '处理');
      expect(_resultText(tester), 'A\nb');
      expect(find.text('原 5 行，保留 2 行，去重 1 行，清理空行 2 行。'), findsOneWidget);

      await _tap(tester, find.widgetWithText(SwitchListTile, '忽略大小写去重'));
      await _submit(tester, '处理');
      expect(_resultText(tester), 'A\na\nb');
      expect(find.text('原 5 行，保留 3 行，去重 0 行，清理空行 2 行。'), findsOneWidget);

      await _tap(tester, find.widgetWithText(OutlinedButton, '降序'));
      await _submit(tester, '处理');
      expect(_resultText(tester), 'b\na\nA');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-30 字数：中A 为 2 字符 1 中文 4 字节，换行后行数与字节变化', (
      tester,
    ) async {
      await _pump(tester, const KitDevToolPage(kind: 'charcount'));
      await tester.enterText(find.byType(TextField), '中A');
      await tester.pump();
      await _submit(tester, '处理');
      var text = _resultText(tester);
      expect(text, contains('总字符数：2'));
      expect(text, contains('中文字符：1'));
      expect(text, contains('行数：1'));
      expect(text, contains('UTF-8 字节数：4'));

      await tester.enterText(find.byType(TextField), '中A\n');
      await tester.pump();
      await _submit(tester, '处理');
      text = _resultText(tester);
      expect(text, contains('总字符数：3'));
      expect(text, contains('行数：2'));
      expect(text, contains('UTF-8 字节数：5'));
      expect(tester.takeException(), isNull);
    });
  });

  group('tool-31 ~ tool-33 · 扩展开发文本', () {
    testWidgets('tool-31 文本差异：A/B→A/C 计数正确、标记与复制报告一致', (
      tester,
    ) async {
      final copied = _mockClipboard(tester);
      await _pump(tester, const ExtraTextDiffPage());
      await _enter(tester, 'original', 'A\nB');
      await _enter(tester, 'updated', 'A\nC');
      await _press(tester, 'compare');
      final report = compareTextLines('A\nB', 'A\nC').report;
      expect(report, '新增 1 / 删除 1 / 未变 1\n= A\n- B\n+ C');
      expect(_textOf(tester, 'diff-added-count'), '新增 1');
      expect(_textOf(tester, 'diff-removed-count'), '删除 1');
      expect(_textOf(tester, 'diff-unchanged-count'), '未变 1');
      expect(find.text('='), findsOneWidget);
      expect(find.text('-'), findsOneWidget);
      expect(find.text('+'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('C'), findsOneWidget);

      await _press(tester, 'copy-diff');
      expect(copied, [report]);
      await tester.pump(const Duration(seconds: 5));

      await _enter(tester, 'updated', 'A\nD');
      expect(find.byKey(const ValueKey('diff-added-count')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-32 盘古之白：中文ABC 插空格，再执行一次零调整', (tester) async {
      await _pump(tester, const ExtraPanguPage());
      await _enter(tester, 'input', '中文ABC');
      await _press(tester, 'format');
      List<String?> selectable() => tester
          .widgetList<SelectableText>(find.byType(SelectableText))
          .map((widget) => widget.data)
          .toList();
      expect(selectable(), contains('调整处数：1'));
      expect(
        tester
            .widget<SelectableText>(find.byKey(const ValueKey('pangu-output')))
            .data,
        '中文 ABC',
      );

      await _enter(tester, 'input', '中文 ABC');
      expect(find.byKey(const ValueKey('pangu-output')), findsNothing);
      await _press(tester, 'format');
      expect(selectable(), contains('调整处数：0'));
      expect(
        tester
            .widget<SelectableText>(find.byKey(const ValueKey('pangu-output')))
            .data,
        '中文 ABC',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('tool-33 摩斯：SOS 编码、反向解码与非法码组报错', (tester) async {
      await _pump(tester, const ExtraMorsePage());
      await _enter(tester, 'morse-input', 'SOS');
      await _press(tester, 'convert-morse');
      expect(_resultText(tester), '... --- ...');

      await _toggleSwitchNear(tester, '文本 → 摩斯（关闭为摩斯 → 文本）');
      await _enter(tester, 'morse-input', '... --- ...');
      await _press(tester, 'convert-morse');
      expect(_resultText(tester), 'SOS');

      await _enter(tester, 'morse-input', '..--- .......');
      await _press(tester, 'convert-morse');
      expect(_resultText(tester), '无法识别的码组：.......');
      expect(find.text('请检查输入'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
