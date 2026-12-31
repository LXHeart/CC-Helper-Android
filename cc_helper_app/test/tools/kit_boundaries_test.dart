import 'package:cc_helper_app/agent/l1_kit_service.dart';
import 'package:cc_helper_app/core_logic/kit/kit.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/tools/extra/extra_tools_logic.dart';
import 'package:cc_helper_app/tools/kit_finance_tools_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('CC-0194 全范围日期差与整周、余日、反向计算', () {
    final diff = kitDateDiff('0001-01-01', '9999-12-31')!;
    expect(diff['days'], 3652058);
    expect(diff['workdays'], 2608614);
    expect(const L1KitService().dateDiff(from: '0001-01-01', to: '9999-12-31').value,
        contains('3652058 天'));
    for (var weekday = 1; weekday <= 7; weekday++) {
      final start = DateTime.utc(2000, 1, weekday);
      var count = 0;
      for (var i = 1; i <= 31; i++) {
        final end = start.add(Duration(days: i));
        if (end.weekday <= 5) count++;
        expect(kitDateDiff(kitYmd(start), kitYmd(end))!['workdays'], count);
        expect(kitDateDiff(kitYmd(end), kitYmd(start))!['workdays'], 0);
      }
    }
  });

  test('CC-0192 春秋换时的自然日间隔、距今天数和生日倒数', () {
    for (final (start, end) in [
      ('2026-03-28', '2026-03-30'),
      ('2026-10-24', '2026-10-26'),
    ]) {
      expect(kitDateDiff(start, end), {'days': 2, 'workdays': 1, 'sign': 1});
      expect(kitDateDiff(end, start)!['days'], -2);
      expect(kitDaysFromToday(start, end), 2);
      expect(kitDaysToBirthday(start, end.replaceFirst('2026', '1990')), 2);
      final day = kitParseYmd(start)!;
      expect(
        kitDayIndex(day),
        kitDayIndex(DateTime.utc(day.year, day.month, day.day)),
      );
    }
  });

  test('CC-0193 记分牌两队加减、归零后连续撤销最近 100 步', () {
    var board = ScoreBoard(2);
    final snapshots = <List<int>>[];
    for (var i = 0; i < 163; i++) {
      snapshots.add(board.scores);
      board = i % 23 == 0
          ? board.reset()
          : board.add(i % 2, [1, 2, -1, 3, -1][i % 5]);
    }
    for (final previous in snapshots.reversed.take(100)) {
      expect(board.canUndo, isTrue);
      board = board.undo();
      expect(board.scores, previous);
    }
    expect(board.canUndo, isFalse);
    expect(board.undo(), same(board));
  });

  test('CC-0197 定投月金额含上限，超限或非有限值不返回方案', () {
    for (final monthly in [
      kitInvestMaxMonthly,
      kitInvestMaxMonthly + .01,
      1e308,
      double.infinity,
    ]) {
      final plan = kitInvestPlan({
        'monthly': monthly,
        'years': 60,
        'annualRate': 50,
      });
      final reply = const L1KitService().finance({
        'type': 'compound',
        'monthly': monthly,
        'years': 1,
        'rate': 5,
      });
      if (monthly == kitInvestMaxMonthly) {
        expect(reply.ok, isTrue);
        for (final key in ['principal', 'future', 'interest']) {
          expect((plan![key] as num).isFinite, isTrue);
        }
      } else {
        expect(plan, isNull);
        expect(reply.ok, isFalse);
        if (monthly.isFinite) expect(reply.error, kitInvestAmountError);
      }
    }
    expect(
      kitInvestTarget({'target': 1e308, 'years': 1, 'annualRate': 5}),
      isNull,
    );
  });

  testWidgets('CC-0197 定投表单拒绝 1e308，清除上次结果', (tester) async {
    tester.view.physicalSize = const Size(540, 1150);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const KitFinanceToolPage(kind: 'invest'),
      ),
    );
    await tester.enterText(find.byType(TextField).at(1), '1');
    await tester.enterText(find.byType(TextField).last, '5');
    for (final amount in ['$kitInvestMaxMonthly', '1e308']) {
      await tester.enterText(find.byType(TextField).first, amount);
      await tester.tap(find.text('计算'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('期末资产约'),
        amount == '1e308' ? findsNothing : findsOneWidget,
      );
    }
    expect(find.textContaining(kitInvestAmountError), findsOneWidget);
  });

  test('CC-0195 正算及倒推采用相同的非零月数', () {
    for (final (years, months) in [
      (0.01, 0),
      (1 / 12, 1),
      (1.25, 15),
      (1.3, 16),
    ]) {
      final params = <String, dynamic>{
        'annualRate': 4,
        'years': years,
        'monthly': 500,
        'target': 500,
      };
      final plan = kitInvestPlan(params);
      final target = kitInvestTarget(params);
      if (months == 0) {
        expect(plan, isNull);
        expect(target, isNull);
      } else {
        expect(plan!['months'], months);
        expect(target!['months'], months);
      }
    }
  });

  testWidgets('CC-0195 表单两种模式显示最短周期、舍入方式和实际期数', (tester) async {
    tester.view.physicalSize = const Size(540, 1150);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const KitFinanceToolPage(kind: 'invest'),
      ),
    );
    expect(find.textContaining('四舍五入'), findsOneWidget);
    for (final reverse in [false, true]) {
      if (reverse) {
        await tester.tap(find.text('按目标金额反推每月定投'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField).first, '500');
      await tester.enterText(find.byType(TextField).last, '4');
      for (final (years, message) in [
        ('0.01', '不足一期'),
        ('0.083333', '共 1 期'),
        ('1.25', '共 15 期'),
      ]) {
        await tester.enterText(find.byType(TextField).at(1), years);
        await tester.tap(find.text('计算'));
        await tester.pumpAndSettle();
        expect(find.textContaining(message), findsOneWidget);
      }
    }
  });

  test('CC-0196 零、极小和常用利率的月供、利息和还款总额均有限且一致', () {
    for (final rate in [0.0, 1e-15, 1e-10, 4.9]) {
      final plan = kitMortgagePlan({
        'principal': 100000,
        'years': 1,
        'annualRate': rate,
      })!;
      final schedule = plan['schedule']! as List<Map<String, dynamic>>;
      expect(schedule, hasLength(12));
      var principal = 0.0;
      for (final row in schedule) {
        final payment = row['pay']! as double;
        final capital = row['principal']! as double;
        final interest = row['interest']! as double;
        expect(payment.isFinite, isTrue);
        expect(payment, closeTo(capital + interest, 1e-8));
        if (rate < 1e-6) expect(payment, closeTo(100000 / 12, 1e-6));
        principal += capital;
      }
      expect(principal, closeTo(100000, 1e-6));
      expect(
        plan['totalPay'],
        closeTo(100000 + (plan['totalInterest']! as double), 1e-6),
      );
      final reply = const L1KitService().finance({
        'type': 'mortgage',
        'principal': 100000,
        'years': 1,
        'rate': rate,
      });
      expect(reply.ok, isTrue);
      expect(
        '${reply.value} ${reply.note}',
        isNot(matches(RegExp('NaN|Infinity|∞'))),
      );
    }
    expect(
      kitMortgagePlan({
        'principal': double.maxFinite,
        'years': 30,
        'annualRate': 5,
      }),
      isNull,
    );
  });
}
