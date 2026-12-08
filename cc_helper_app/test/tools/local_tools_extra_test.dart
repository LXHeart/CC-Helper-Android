import 'dart:math' as math;

import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/tools/extra/extra_tool_descriptors.dart';
import 'package:cc_helper_app/tools/extra/extra_tools_logic.dart';
import 'package:cc_helper_app/tools/extra/extra_tools_pages.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('离线逻辑算法', () {
    test('科学计算保留优先级、括号、角度三角与错误信息', () {
      expect(evaluateScientific('2 + 3 × 4'), 14);
      expect(evaluateScientific('(2 + 3) × 4'), 20);
      expect(evaluateScientific('sin(30)'), closeTo(0.5, 1e-10));
      expect(evaluateScientific('cos(π)', degrees: false), closeTo(-1, 1e-10));
      expect(() => evaluateScientific('5 / 0'), throwsFormatException);
      expect(() => evaluateScientific('2 + @'), throwsFormatException);
      expect(() => evaluateScientific('sqrt(-1)'), throwsFormatException);
    });

    test('个税按年度起征点和七级超额累进税率估算', () {
      final none = estimateIncomeTax(monthlySalary: 5000);
      expect(none.taxableIncome, 0);
      expect(none.annualTax, 0);
      expect(none.rate, 0);
      final estimate = estimateIncomeTax(
        monthlySalary: 10000,
        monthlyInsurance: 1000,
        monthlyDeduction: 1000,
      );
      expect(estimate.taxableIncome, 36000);
      expect(estimate.rate, 0.03);
      expect(estimate.annualTax, 1080);
      expect(estimate.monthlyTakeHome, 8910);
      expect(
        estimateIncomeTax(monthlySalary: 10000, annualBonus: 12000).taxableIncome,
        72000,
      );
      expect(() => estimateIncomeTax(monthlySalary: 500, monthlyInsurance: 600), throwsFormatException);
    });

    test('时长自动进借位，时刻推算返回跨日偏移', () {
      expect(durationSeconds(1, 60, 60), 7260);
      expect(formatDuration(calculateDuration(3600, 61, subtract: true)), '00:58:59');
      expect(shiftClock('23:30', 90).time, '01:00');
      expect(shiftClock('23:30', 90).dayOffset, 1);
      expect(shiftClock('00:15', -30).time, '23:45');
      expect(shiftClock('00:15', -30).dayOffset, -1);
      expect(() => shiftClock('24:00', 0), throwsFormatException);
    });

    test('人民币大写正确覆盖零、角分、整、亿与超限', () {
      expect(numberToChinese('0'), '零元整');
      expect(numberToChinese('1234.56'), '壹仟贰佰叁拾肆元伍角陆分');
      expect(numberToChinese('1.05'), '壹元零伍分');
      expect(numberToChinese('100000000'), '壹亿元整');
      expect(numberToChinese('-12.3'), '负壹拾贰元叁角');
      expect(numberToChinese('10', financial: false), '十');
      expect(() => numberToChinese('1000000000000'), throwsFormatException);
      expect(() => numberToChinese('1.234'), throwsFormatException);
    });

    test('密码每类字符至少出现一次，排除易混字符且强度随长度变化', () {
      const options = PasswordOptions(length: 24, excludeConfusing: true);
      final password = generatePassword(options, random: _FixedRandom(8));
      expect(password.length, 24);
      expect(password, matches(RegExp('[A-Z]')));
      expect(password, matches(RegExp('[a-z]')));
      expect(password, matches(RegExp('[0-9]')));
      expect(password, matches(RegExp('[^A-Za-z0-9]')));
      expect(password.contains(RegExp('[0OIl1]')), isFalse);
      expect(passwordStrength('abc'), '弱');
      expect(
        passwordStrength(String.fromCharCodes(List<int>.generate(20, (index) => 33 + index))),
        '很强',
      );
      expect(
        generatePassword(const PasswordOptions(length: 8, uppercase: false, lowercase: false, digits: true, symbols: false), random: _FixedRandom(2)),
        matches(RegExp(r'^\d{8}$')),
      );
      expect(() => generatePassword(const PasswordOptions(length: 5)), throwsFormatException);
      expect(() => generatePassword(const PasswordOptions(uppercase: false, lowercase: false, digits: false, symbols: false)), throwsFormatException);
    });

    test('随机整数边界含端点，不重复抽样拒绝不可满足数量', () {
      final values = generateRandomNumbers(minimum: 1, maximum: 5, count: 5, allowDuplicates: false, random: _FixedRandom(1));
      expect(values.toSet().length, 5);
      expect(values.toSet(), {1, 2, 3, 4, 5});
      expect(() => generateRandomNumbers(minimum: 1, maximum: 2, count: 3, allowDuplicates: false), throwsFormatException);
      expect(() => generateRandomNumbers(minimum: 2, maximum: 1, count: 1), throwsFormatException);
      expect(rollDice(count: 3, sides: 20, random: _FixedRandom(4)), everyElement(inInclusiveRange(1, 20)));
    });

    test('行级 LCS 标记新增删除未变并限制过大输入', () {
      final diff = compareTextLines('同一行\n旧行\n末行', '同一行\n新行\n末行');
      expect((diff.added, diff.removed, diff.unchanged), (1, 1, 2));
      expect(diff.lines.map((line) => line.marker), ['=', '-', '+', '=']);
      expect(diff.report, contains('+ 新行'));
      expect(() => compareTextLines(List<String>.filled(601, 'x').join('\n'), ''), throwsFormatException);
    });

    test('盘古排版只插入汉字和半角字母数字间空格并保留换行', () {
      final result = addPanguSpacing('今天用Flutter写了2026年代码\nOK');
      expect(result.text, '今天用 Flutter 写了 2026 年代码\nOK');
      expect(result.adjustments, 4);
      expect(addPanguSpacing('已有 空格\n内容').text, '已有 空格\n内容');
    });

    test('摩斯电码双向编解码并诚实报告不支持字符', () {
      expect(encodeMorse('SOS 2!'), '... --- ... / ..--- -.-.--');
      expect(decodeMorse('... --- ... / ..--- -.-.--'), 'SOS 2!');
      expect(() => encodeMorse('你好'), throwsFormatException);
      expect(() => decodeMorse('..--- .......'), throwsFormatException);
    });
  });

  test('清单含十四项、id 唯一、类别与图标有效', () {
    final entries = buildExtraToolEntries();
    expect(entries, hasLength(14));
    expect(entries.map((entry) => entry.id).toSet(), hasLength(14));
    expect(entries.map((entry) => entry.id), containsAll([
      'extra_sci_calc', 'extra_tax', 'extra_time_calc', 'extra_cn_num',
      'extra_password', 'extra_pomodoro', 'extra_coin_dice', 'extra_rand_num',
      'extra_barrage', 'extra_scoreboard', 'extra_ruler', 'extra_text_diff',
      'extra_pangu', 'extra_morse',
    ]));
    expect(entries.map((entry) => entry.categoryKey).toSet(), {'calc', 'finance', 'life', 'dev'});
    expect(entries.every((entry) => lineIconPaths.containsKey(entry.icon)), isTrue);
  });

  testWidgets('科学计算器在浅深主题、320px 下计算与历史回填可用', (tester) async {
    for (final dark in [false, true]) {
      await _pump(
        tester,
        ExtraScientificCalculatorPage(key: ValueKey('sci-$dark')),
        dark: dark,
      );
      await tester.enterText(find.byKey(const ValueKey('expression')), '2 + 3 × 4');
      await _tap(tester, '计算');
      expect(find.text('14'), findsOneWidget);
      expect(find.byKey(const ValueKey('tool-result')), findsOneWidget);
      expect(find.textContaining('2 + 3 × 4 = 14'), findsOneWidget);
      final history = find.byKey(const ValueKey('calc-history-0'));
      await tester.ensureVisible(history);
      await tester.tap(history);
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('expression'))).controller!.text,
        '2 + 3 × 4',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('个税与随机密码页面在浅深主题下接受输入并输出结果', (tester) async {
    for (final dark in [false, true]) {
      await _pump(tester, const ExtraTaxPage(), dark: dark);
      await tester.enterText(find.byKey(const ValueKey('salary')), '10000');
      await tester.enterText(find.byKey(const ValueKey('insurance')), '1000');
      await tester.enterText(find.byKey(const ValueKey('deduction')), '1000');
      await _tap(tester, '估算全年个税');
      expect(find.textContaining('全年个税：1080.00 元'), findsOneWidget);
      expect(find.text('按现行综合所得税率估算，仅供参考'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _pump(tester, const ExtraPasswordPage(), dark: dark);
      await _tap(tester, '生成密码');
      expect(find.byKey(const ValueKey('tool-result')), findsOneWidget);
      expect(find.textContaining('强度：'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('番茄钟可启动、暂停並在销毁页面时清理计时器', (tester) async {
    await _pump(tester, const ExtraPomodoroPage());
    await _tap(tester, '开始');
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('正在计时'), findsOneWidget);
    await _tap(tester, '暂停');
    expect(find.text('尚未开始或已暂停'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('记分牌窄屏加分、撤销与归零可交互', (tester) async {
    await _pump(tester, const ExtraScoreboardPage());
    expect(tester.widget<TextField>(find.byKey(const ValueKey('team-0'))).controller!.text, '红队');
    await tester.tap(find.byKey(const ValueKey('score-0-1')));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('undo')));
    await tester.pump();
    expect(find.text('0'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('盘古之白保留换行并提供可复制结果', (tester) async {
    await _pump(tester, const ExtraPanguPage(), dark: true);
    await tester.enterText(find.byKey(const ValueKey('input')), '今天用Flutter\n写2026年');
    await _tap(tester, '插入中英文空格');
    expect(find.text('今天用 Flutter\n写 2026 年'), findsOneWidget);
    expect(find.text('调整处数：3'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('input')), '修改后的文案');
    await tester.pump();
    expect(find.byKey(const ValueKey('copy-pangu')), findsNothing);
    expect(find.text('调整处数：3'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('摩斯编码和解码都能在窄屏完成', (tester) async {
    await _pump(tester, const ExtraMorsePage(), dark: true);
    await tester.enterText(find.byKey(const ValueKey('morse-input')), 'SOS');
    await _tap(tester, '编码');
    expect(find.text('... --- ...'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('morse-input')), '... --- ...');
    await _tap(tester, '解码');
    expect(find.text('SOS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('弹幕全屏展示、轻点显隐返回并退出', (tester) async {
    await _pump(tester, const ExtraBarragePage(), dark: true);
    await tester.enterText(find.byKey(const ValueKey('barrage')), '测试弹幕');
    await _tap(tester, '全屏展示');
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byKey(const ValueKey('barrage-display')), findsOneWidget);
    expect(find.byKey(const ValueKey('leave-fullscreen')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('barrage-display')));
    await tester.pump();
    expect(find.byKey(const ValueKey('leave-fullscreen')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('barrage-display')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('leave-fullscreen')));
    await tester.pumpAndSettle();
    expect(find.byType(ExtraBarragePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('尺子可切换英寸、拖动游标和校准', (tester) async {
    await _pump(tester, const ExtraRulerPage());
    expect(find.textContaining('不同屏幕密度可能略有偏差'), findsOneWidget);
    final distance = tester.widget<Text>(find.byKey(const ValueKey('ruler-distance')));
    expect(distance.data, contains('cm'));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('ruler-distance'))).data,
      contains('inch'),
    );
    final beforeDrag = tester.widget<Text>(find.byKey(const ValueKey('ruler-distance'))).data;
    await tester.ensureVisible(find.byKey(const ValueKey('ruler-surface')));
    await tester.drag(find.byKey(const ValueKey('ruler-surface')), const Offset(0, 40));
    await tester.pump();
    final afterDrag = tester.widget<Text>(find.byKey(const ValueKey('ruler-distance'))).data;
    expect(afterDrag, isNot(beforeDrag));
    expect(tester.takeException(), isNull);
  });

  testWidgets('核心页面在另一主题下仍可交互且窄屏无布局异常', (tester) async {
    await _pump(tester, const ExtraPomodoroPage(), dark: true);
    await _tap(tester, '开始');
    await tester.pump(const Duration(seconds: 1));
    await _tap(tester, '暂停');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);

    await _pump(tester, const ExtraScoreboardPage(), dark: true);
    await tester.tap(find.byKey(const ValueKey('score-1-2')));
    await tester.pump();
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('undo')));
    await tester.pump();
    expect(tester.takeException(), isNull);

    await _pump(tester, const ExtraPanguPage());
    await tester.enterText(find.byKey(const ValueKey('input')), '用Flutter写中文');
    await _tap(tester, '插入中英文空格');
    expect(find.text('用 Flutter 写中文'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _pump(tester, const ExtraMorsePage());
    await tester.enterText(find.byKey(const ValueKey('morse-input')), 'OK');
    await _tap(tester, '编码');
    expect(find.text('--- -.-'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _pump(tester, const ExtraBarragePage());
    await _tap(tester, '全屏展示');
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byKey(const ValueKey('barrage-display')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('leave-fullscreen')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await _pump(tester, const ExtraRulerPage(), dark: true);
    final previousDistance = tester.widget<Text>(find.byKey(const ValueKey('ruler-distance'))).data;
    await tester.ensureVisible(find.byKey(const ValueKey('ruler-surface')));
    await tester.drag(find.byKey(const ValueKey('ruler-surface')), const Offset(0, -40));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('ruler-distance'))).data,
      isNot(previousDistance),
    );
    expect(tester.takeException(), isNull);

    await _pump(tester, const ExtraTextDiffPage());
    await tester.enterText(find.byKey(const ValueKey('original')), 'A');
    await tester.enterText(find.byKey(const ValueKey('updated')), 'B');
    await _tap(tester, '逐行对比');
    expect(find.text('新增 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('大字号下记分牌与文本工具保持可滚动且不溢出', (tester) async {
    await _pump(tester, const ExtraScoreboardPage(), dark: true, textScale: 1.8);
    await tester.ensureVisible(find.byKey(const ValueKey('score-0-3')));
    await tester.tap(find.byKey(const ValueKey('score-0-3')));
    await tester.pump();
    expect(find.byKey(const ValueKey('score-0')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('score-0'))).data, '3');
    expect(tester.takeException(), isNull);

    await _pump(tester, const ExtraTextDiffPage(), textScale: 1.8);
    await tester.enterText(find.byKey(const ValueKey('original')), '长文本原文');
    await tester.enterText(find.byKey(const ValueKey('updated')), '长文本新文');
    await tester.ensureVisible(find.byKey(const ValueKey('compare')));
    await tester.tap(find.byKey(const ValueKey('compare')));
    await tester.pump();
    await tester.ensureVisible(find.text('新增 1'));
    expect(find.text('新增 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('文本差异报告展示新增删除与未变行', (tester) async {
    await _pump(tester, const ExtraTextDiffPage(), dark: true);
    await tester.enterText(find.byKey(const ValueKey('original')), '相同\n删除');
    await tester.enterText(find.byKey(const ValueKey('updated')), '相同\n新增');
    await _tap(tester, '逐行对比');
    expect(find.text('+', skipOffstage: false), findsWidgets);
    expect(find.byKey(const ValueKey('diff-added-count')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('diff-added-count'))).data, '新增 1');
    await tester.enterText(find.byKey(const ValueKey('updated')), '相同\n新版本');
    await tester.pump();
    expect(find.text('复制差异报告'), findsNothing);
    expect(find.byKey(const ValueKey('diff-added-count')), findsNothing);
    await _tap(tester, '逐行对比');
    expect(tester.widget<Text>(find.byKey(const ValueKey('diff-added-count'))).data, '新增 1');
    expect(tester.widget<Text>(find.byKey(const ValueKey('diff-removed-count'))).data, '删除 1');
    expect(tester.widget<Text>(find.byKey(const ValueKey('diff-unchanged-count'))).data, '未变 1');
    expect(find.text('新增 1', skipOffstage: false), findsOneWidget);
    expect(find.text('+', skipOffstage: false), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pump(WidgetTester tester, Widget page, {bool dark = false, double textScale = 1}) async {
  tester.view.physicalSize = const Size(320, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: buildTheme(dark ? AppTokens.dark : AppTokens.light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: page,
  ));
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await tester.pump();
}

class _FixedRandom implements math.Random {
  _FixedRandom(this.value);
  final int value;
  @override
  bool nextBool() => value.isOdd;
  @override
  double nextDouble() => (value % 10) / 10;
  @override
  int nextInt(int max) => value % max;
}
