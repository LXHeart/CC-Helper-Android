import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/tools/kit_dev_tools_page.dart';
import 'package:cc_helper_app/tools/kit_finance_tools_page.dart';
import 'package:cc_helper_app/tools/kit_life_tools_page.dart';
import 'package:cc_helper_app/tools/local_tools_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 在窄屏设备上挂载本地工具页，可选放大文字。
Future<void> pumpTool(
  WidgetTester tester,
  Widget page, {
  bool dark = false,
  bool largeText = false,
}) async {
  tester.view.physicalSize = const Size(320, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsPrefsProvider.overrideWith(
          (Ref ref) async => MemorySettingsPrefs(),
        ),
      ],
      child: MaterialApp(
        theme: buildTheme(dark ? AppTokens.dark : AppTokens.light),
        home: largeText
            ? Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(2)),
                  child: page,
                ),
              )
            : page,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// 在当前工具输入文本并执行处理。
Future<void> enterAndSubmit(WidgetTester tester, String value) async {
  await tester.enterText(find.byType(TextField).last, value);
  await tester.ensureVisible(find.widgetWithText(FilledButton, '处理'));
  await tester.tap(find.widgetWithText(FilledButton, '处理'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('房贷测算展示月供、总利息与还款总额，错误金额诚实报错', (tester) async {
    await pumpTool(tester, const KitFinanceToolPage(kind: 'mortgage'));
    await tester.enterText(find.byType(TextField).at(0), '100');
    await tester.enterText(find.byType(TextField).at(1), '30');
    await tester.enterText(find.byType(TextField).at(2), '5');
    await tester.ensureVisible(find.text('计算'));
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('月供'), findsOneWidget);
    expect(find.textContaining('总还款'), findsOneWidget);
    await tester.ensureVisible(find.text('等额本金'));
    await tester.tap(find.text('等额本金'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('计算'));
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('首月月供'), findsOneWidget);
    expect(find.textContaining('末月月供'), findsOneWidget);
    expect(find.textContaining('月供逐月递减'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '0');
    await tester.ensureVisible(find.text('计算'));
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.text('这几个数算不了（年限 1–50 年、年利率 0–30%）。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('定投与目标倒推使用核心方案并展示年度摘要', (tester) async {
    await pumpTool(
      tester,
      const KitFinanceToolPage(kind: 'invest'),
      dark: true,
    );
    await tester.enterText(find.byType(TextField).at(0), '1000');
    await tester.enterText(find.byType(TextField).at(1), '5');
    await tester.enterText(find.byType(TextField).at(2), '6');
    await tester.ensureVisible(find.text('计算'));
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('期末资产约'), findsOneWidget);
    expect(find.textContaining('年度明细'), findsOneWidget);
    await tester.ensureVisible(find.text('按目标金额反推每月定投'));
    await tester.tap(find.text('按目标金额反推每月定投'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '100000');
    await tester.ensureVisible(find.text('计算'));
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('每月约需定投'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('农历查询显示农历干支生肖，非法日期显示错误', (tester) async {
    await pumpTool(tester, const KitLifeToolPage(kind: 'lunar'));
    await tester.enterText(find.byType(TextField), '2024-02-10');
    await tester.tap(find.text('查询'));
    await tester.pumpAndSettle();
    expect(find.textContaining('农历：'), findsOneWidget);
    expect(find.textContaining('生肖：'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2024-02-30');
    await tester.tap(find.text('查询'));
    await tester.pumpAndSettle();
    expect(find.text('请检查输入'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('无空格直接输入关系链时退格删除最后一段', (tester) async {
    await pumpTool(tester, const KitLifeToolPage(kind: 'kinship'));
    await tester.enterText(find.byType(TextField), '爸爸的哥哥');
    await tester.ensureVisible(find.text('退格'));
    await tester.tap(find.text('退格'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '爸爸',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('亲戚称呼按关系键生成关系链并可复制', (tester) async {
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
    await pumpTool(tester, const KitLifeToolPage(kind: 'kinship'), dark: true);
    await tester.ensureVisible(find.widgetWithText(OutlinedButton, '父'));
    await tester.tap(find.widgetWithText(OutlinedButton, '父'));
    await tester.tap(find.widgetWithText(OutlinedButton, '兄'));
    await tester.ensureVisible(find.text('计算称呼'));
    await tester.tap(find.text('计算称呼'));
    await tester.pumpAndSettle();
    expect(find.textContaining('爸爸的哥哥'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('kinship-copy-result')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('kinship-copy-result')));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(copied, '爸爸的哥哥');
    expect(tester.takeException(), isNull);
  });

  testWidgets('JSON 格式化及非法 JSON 错误，复制格式化结果', (tester) async {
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
    await pumpTool(tester, const KitDevToolPage(kind: 'jsonfmt'));
    await enterAndSubmit(tester, '{"a":1}');
    expect(find.textContaining('"a": 1'), findsOneWidget);
    await tester.tap(find.text('复制结果'));
    await tester.pumpAndSettle();
    expect(copied, contains('"a": 1'));
    await enterAndSubmit(tester, '{bad');
    expect(find.textContaining('JSON 格式无效'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Base64 编解码往返与非法编码提示', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'base64'));
    await enterAndSubmit(tester, 'hello');
    expect(find.text('aGVsbG8='), findsOneWidget);
    await tester.ensureVisible(find.text('解码'));
    await tester.tap(find.text('解码'));
    await tester.pumpAndSettle();
    await enterAndSubmit(tester, 'aGVsbG8=');
    expect(find.text('hello'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '*');
    await tester.tap(find.widgetWithText(FilledButton, '处理'));
    await tester.pumpAndSettle();
    expect(find.text('这段不是合法的 Base64，解不了。'), findsOneWidget);
  });

  testWidgets('URL 编解码输出百分号转义并拒绝非法序列', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'urlcode'), dark: true);
    await enterAndSubmit(tester, '你好');
    expect(find.textContaining('%'), findsOneWidget);
    await tester.ensureVisible(find.text('解码'));
    await tester.tap(find.text('解码'));
    await tester.pumpAndSettle();
    await enterAndSubmit(tester, '%ZZ');
    expect(find.text('这段不是合法的 URL 编码，解不了。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('时间戳日期互转与当前时间戳按钮可用', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'timestamp'));
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    final epochDate =
        '${epoch.year}-${twoDigits(epoch.month)}-${twoDigits(epoch.day)} '
        '${twoDigits(epoch.hour)}:${twoDigits(epoch.minute)}:${twoDigits(epoch.second)}';
    await enterAndSubmit(tester, epochDate);
    expect(find.text('0'), findsOneWidget);
    await tester.ensureVisible(find.text('时间戳转日期'));
    await tester.tap(find.text('时间戳转日期'));
    await tester.pumpAndSettle();
    await enterAndSubmit(tester, '0');
    expect(find.text(epochDate), findsOneWidget);
    await tester.ensureVisible(find.text('当前时间戳'));
    await tester.tap(find.text('当前时间戳'));
    await tester.pumpAndSettle();
    expect(find.text('处理结果'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cron 展示近期触发时间并拒绝非法及超范围字段', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'cron'), dark: true);
    await enterAndSubmit(tester, '0 9 * * *');
    expect(find.textContaining('近期触发时间'), findsOneWidget);
    await enterAndSubmit(tester, 'bad cron');
    expect(find.textContaining('Cron 表达式无效'), findsOneWidget);
    for (final invalid in <String>[
      '*/999999999999999999999999999999 * * * *',
      '999999999999999999999999999999-999999999999999999999999999999 * * * *',
      '999999999999999999999999999999 * * * *',
    ]) {
      await enterAndSubmit(tester, invalid);
      expect(find.textContaining('Cron 表达式无效'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('颜色码输入时实时更新令牌主题中的色块预览', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'colorconv'));
    final field = find.byType(TextField);
    await tester.enterText(field, 'rgb(255, 0, 0)');
    await tester.pump();
    expect(
      find.byKey(const ValueKey('local-tool-color-preview')),
      findsOneWidget,
    );
    expect(find.textContaining('RGB rgb(255, 0, 0)'), findsOneWidget);
    final preview = tester.widget<Container>(
      find.byKey(const ValueKey('local-tool-color-preview')),
    );
    expect(
      (preview.decoration! as BoxDecoration).color,
      const Color.fromARGB(255, 255, 0, 0),
    );
    await tester.enterText(field, 'not a color');
    await tester.pump();
    expect(
      find.byKey(const ValueKey('local-tool-color-preview')),
      findsNothing,
    );
    expect(find.text('请检查输入'), findsOneWidget);
    await tester.enterText(field, '');
    await tester.pump();
    expect(
      find.byKey(const ValueKey('local-tool-color-preview')),
      findsNothing,
    );
    expect(find.text('请检查输入'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('哈希摘要支持核心库三种算法与全部输出', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'hash'));
    await enterAndSubmit(tester, 'hello');
    expect(
      find.text(
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('全部三种'));
    await tester.tap(find.text('全部三种'));
    await tester.pumpAndSettle();
    await enterAndSubmit(tester, 'hello');
    expect(
      find.textContaining('MD5 5d41402abc4b2a76b9719d911017c592'),
      findsOneWidget,
    );
    expect(
      find.textContaining('SHA1 aaf4c61ddcc5e8a2dabede0f3b482cd9aea9434d'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('UUID 按数量生成，并支持大写和去连字符选项', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'uuid'), dark: true);
    await tester.enterText(find.byType(TextField).first, '2');
    await tester.tap(find.widgetWithText(SwitchListTile, '大写字母'));
    await tester.tap(find.widgetWithText(SwitchListTile, '移除连字符'));
    await tester.tap(find.widgetWithText(FilledButton, '处理'));
    await tester.pumpAndSettle();
    final output = tester
        .widget<SelectableText>(find.byType(SelectableText))
        .data!;
    expect(output.split('\n'), hasLength(2));
    expect(output, matches(RegExp(r'^[0-9A-F]{32}\n[0-9A-F]{32}$')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('进制转换使用 L1 数值转换并拒绝非法源数', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'radix'));
    await tester.tap(find.text('16').last);
    await tester.pumpAndSettle();
    await enterAndSubmit(tester, '255');
    expect(find.text('FF'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'not-a-number');
    await tester.tap(find.widgetWithText(FilledButton, '处理'));
    await tester.pumpAndSettle();
    expect(find.textContaining('不是 10 进制能表示的数'), findsOneWidget);
  });

  testWidgets('全角半角按所选方向转换且清空输入', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'fullwidth'), dark: true);
    await enterAndSubmit(tester, 'ABC');
    expect(find.text('ＡＢＣ'), findsOneWidget);
    await tester.ensureVisible(find.text('全角转半角'));
    await tester.tap(find.text('全角转半角'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清空输入'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('逐行文本去重与升序排序', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'dedupe'));
    await enterAndSubmit(tester, '香蕉\n苹果\n香蕉\n');
    final output = tester
        .widget<SelectableText>(find.byType(SelectableText))
        .data!;
    expect(output, '苹果\n香蕉');
    expect(find.textContaining('去重 1 行'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('字数统计展示中文、词数、行数与 UTF-8 字节', (tester) async {
    await pumpTool(tester, const KitDevToolPage(kind: 'charcount'), dark: true);
    await enterAndSubmit(tester, 'hello 世界');
    expect(find.textContaining('中文字符：2'), findsOneWidget);
    expect(find.textContaining('英文及其他词段：2'), findsOneWidget);
    expect(find.textContaining('UTF-8 字节数：12'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('BMI 可选基础代谢与窄屏深色布局无溢出', (tester) async {
    await pumpTool(
      tester,
      const LocalToolFormPage(kind: 'bmi', title: 'BMI 与基础代谢'),
      dark: true,
    );
    await tester.enterText(find.byType(TextField).at(0), '180');
    await tester.enterText(find.byType(TextField).at(1), '72');
    await tester.ensureVisible(find.text('计算'));
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('22.2'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(2), '30');
    await tester.ensureVisible(find.text('计算'));
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('基础代谢（BMR）'), findsOneWidget);
    expect(find.textContaining('每日消耗（TDEE）'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('工具目录大字号下仍可筛选并打开换算', (tester) async {
    await pumpTool(tester, const LocalToolsPage(), dark: true, largeText: true);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('tool-search-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '温度');
    await tester.pumpAndSettle();
    expect(find.text('单位换算'), findsOneWidget);
    expect(find.text('日期间隔'), findsNothing);
    await tester.ensureVisible(find.text('单位换算'));
    await tester.tap(find.text('单位换算'));
    await tester.pumpAndSettle();
    expect(find.text('换算为'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('全部二十项工具在窄屏大字号浅深主题下无布局异常', (tester) async {
    const pages = <Widget>[
      LocalToolFormPage(kind: 'convert', title: '单位换算'),
      LocalToolFormPage(kind: 'date', title: '日期间隔'),
      LocalToolFormPage(kind: 'bmi', title: 'BMI 与基础代谢'),
      LocalToolFormPage(kind: 'random', title: '随机选择'),
      KitFinanceToolPage(kind: 'mortgage'),
      KitFinanceToolPage(kind: 'invest'),
      KitLifeToolPage(kind: 'lunar'),
      KitLifeToolPage(kind: 'kinship'),
      KitDevToolPage(kind: 'jsonfmt'),
      KitDevToolPage(kind: 'base64'),
      KitDevToolPage(kind: 'urlcode'),
      KitDevToolPage(kind: 'timestamp'),
      KitDevToolPage(kind: 'cron'),
      KitDevToolPage(kind: 'colorconv'),
      KitDevToolPage(kind: 'hash'),
      KitDevToolPage(kind: 'uuid'),
      KitDevToolPage(kind: 'radix'),
      KitDevToolPage(kind: 'fullwidth'),
      KitDevToolPage(kind: 'dedupe'),
      KitDevToolPage(kind: 'charcount'),
    ];
    for (var index = 0; index < pages.length; index++) {
      await pumpTool(tester, pages[index], dark: index.isEven, largeText: true);
      expect(tester.takeException(), isNull, reason: '工具索引 $index 首屏布局');
      await tester.dragFrom(const Offset(160, 680), const Offset(160, 100));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '工具索引 $index 滚动布局');
    }
  });
}
