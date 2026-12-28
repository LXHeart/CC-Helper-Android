import 'package:cc_helper_app/agent/schedule_rules.dart';
import 'package:cc_helper_app/core_logic/kit/dev_tools.dart';
import 'package:cc_helper_app/core_logic/kit/kit.dart';
import 'package:cc_helper_app/core_logic/ledger/budget.dart';
import 'package:cc_helper_app/core_logic/ledger/ledger.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('待办顺延从原日期算，保留月底、闰日和最多 20001 期的行为', () {
    expect(todoNextDue('2020-02-29', 'yearly', '2024-02-28'), '2024-02-29');
    expect(todoNextDue('2024-01-31', 'monthly', '2024-03-01'), '2024-03-31');
    expect(todoNextDue('2020-01-01', 'weekly', '2020-01-09'), '2020-01-15');
    expect(todoNextDue('2016-12-28', 'daily', '2026-12-28'), '2026-12-28');
    expect(
      todoNextDue('1900-01-01', 'daily', '2026-12-28'),
      todoAddDaysIso('1900-01-01', 20001),
    );
  });

  test('重复日程保留前一天跨入的时段及原有展开上限', () {
    List<(int, int)> blocks(String day) => [
      for (final block in scheduleDayBlocksOf(
        startDate: '2016-12-28',
        dateKey: day,
        startTime: '23:30',
        endTime: '00:30',
        repeat: 'daily',
      ))
        (block.start, block.end),
    ];
    expect(blocks('2026-12-28'), [(0, 30), (1410, 1440)]);
    expect(blocks('2030-12-28'), isEmpty);
  });

  test('日期间隔不计开始日，保留反向区间的工作日口径', () {
    expect(kitDateDiff('2026-12-18', '2026-12-28')!['workdays'], 6);
    expect(kitDateDiff('2026-12-28', '2026-12-18')!['workdays'], 0);
  });

  test('订阅包含当天，月末扣款保留 1200 期边界', () {
    String due(String from, String period) => budgetNextSubscriptionDueDate(
      startMonthKey: '1900-01',
      period: period,
      dayOfMonth: 31,
      firstDueDate: '2016-12-26',
      fromDateKey: from,
    );
    expect(due('2026-12-28', 'weekly'), '2026-12-28');
    expect(due('2026-12-29', 'weekly'), '2027-01-04');
    expect(due('1999-12-31', 'monthly'), '1999-12-31');
    expect(due('2000-01-01', 'monthly'), '');
  });

  test('六个月趋势保留空月和跨年顺序，忽略无效日', () {
    final rows = ledgerTrendMonths([
      {'date': '2025-12-31', 'type': 'income', 'amountFen': 20},
      {'date': '2026-02-29', 'type': 'expense', 'amountFen': 50},
    ], '2026-03-01');
    expect(rows.map((r) => r['monthKey']), [
      '2025-10',
      '2025-11',
      '2025-12',
      '2026-01',
      '2026-02',
      '2026-03',
    ]);
    expect(rows[2]['incomeFen'], 20);
    expect(rows[4]['expenseFen'], 0);
  });

  test('单进制和全部进制保留精度、符号与长度限制', () {
    expect(devRadixConvertTo('F' * 512, 16, 2)['value'], '1' * 2048);
    expect(devRadixConvertTo('F' * 513, 16, 2)['ok'], isFalse);
    expect(devRadixConvertTo('0x-FF', 16, 10)['ok'], isFalse);
    expect(devRadixConvertTo(' -0x F F ', 16, 10)['value'], '-255');
    final zero = devRadixConvert('-000', 10);
    expect(zero['negative'], isTrue);
    expect(zero['digits'], 1);
    expect(
      (zero['list'] as List).cast<Map<String, dynamic>>().map(
        (e) => e['value'],
      ),
      everyElement('0'),
    );
  });

  test('文本统计保留 CRLF、孤立代理项与非 BMP 字符的口径', () {
    const text = 'Ａ😀\r\n中\r\ud800';
    expect(devCharCount(text), {
      'ok': true,
      'codePoints': 7,
      'utf16': 8,
      'chars': 4,
      'spaces': 3,
      'words': 3,
      'han': 1,
      'lines': 3,
      'bytes': 16,
    });
    expect(devFullToHalf(text)['text'], 'A😀\r\n中\r\ud800');
    expect(
      devBase64Decode(devBase64Encode(text, {'urlSafe': true})['out'])['out'],
      'Ａ😀\r\n中\r\ufffd',
    );
  });
}
