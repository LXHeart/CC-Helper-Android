import 'dart:convert';
import 'dart:math';

import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/habit/habit.dart';
import 'package:cc_helper_app/core_logic/kit/dev_tools.dart';
import 'package:cc_helper_app/core_logic/ledger/ledger.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('插入已有后缀、纯下划线和自动编号时仍选择第一个可用 ID', () {
    final random = Random(123);
    final ids = [
      'a',
      'a__',
      'a',
      'a_',
      '_',
      '__',
      '_',
      't_auto_8',
      '',
      for (var i = 0; i < 300; i++)
        ['a', '', '🐱'][random.nextInt(3)] + '_' * random.nextInt(10),
    ];
    final rows = [
      {'title': '  '},
      for (final id in ids) {'title': '任务', 'id': id},
    ];
    final before = jsonEncode(rows);
    final used = <String>{};
    final expected = <String>[];
    for (final raw in ids) {
      var id = raw.isEmpty ? 't_auto_${expected.length}' : raw;
      while (!used.add(id)) {
        id += '_';
      }
      expected.add(id);
    }
    for (final migrate in [
      todoNormTasks,
      todoMigrateTasksToV2,
      todoMigrateTasksToV3,
      todoMigrateTasksToV4,
    ]) {
      final result = migrate(rows, 0);
      expect(result.map((task) => task['id']), expected);
      expect(migrate(result, 0), result);
    }
    expect(todoMigrateEnvelopeToV4({'tasks': rows}, 0), isNull);
    expect(jsonEncode(rows), before);
  });

  test('日程兼容未补零日期，习惯和账本各自保留格式和年份限制', () {
    expect(parseIsoDate(' 2000-2-29 '), DateTime(2000, 2, 29));
    expect(habitDayOrdinal('2000-2-29'), isNull);
    expect(habitDayOrdinal(' 2000-02-29 '), isNotNull);
    expect(todoIsRealDate('1900-02-29'), isFalse);
    expect(todoIsRealDate('2000-02-29'), isTrue);
    expect(todoIsRealDate('0999-01-01'), isTrue);
    expect(ledgerIsRealDate('0999-01-01'), isFalse);
    expect(ledgerIsRealDate('2000-02-29 '), isFalse);
    expect(coreFromIso('2026-02-30'), DateTime(2026, 3, 2));
    expect(coreValidDirectExpiry('2026-02-30'), isNull);
  });

  test('本地日期、UTC 秒和毫秒、时区偏移、微秒及错误格式与标准解析一致', () {
    for (final input in [
      '2026-12-31',
      '2026-12-31T23:59:59Z',
      '2026-12-31T23:59:59.007Z',
      '2026-12-31T23:59:59.999999Z',
      '1969-12-31T23:59:59.900Z',
      '2026-02-30T25:61:00Z',
      '2026-12-31T23:59:59+03:00',
      '2026-12-31Txx:59:59Z',
      '2026-12-31T23:59:59.00xZ',
    ]) {
      expect(todoToDate(input), DateTime.tryParse(input), reason: input);
    }
  });

  test('半年趋势跨年补零，保留金额转换，忽略无效和窗口之外的账目', () {
    final result = ledgerTrendMonths([
      {'date': '2025-07-31', 'amountFen': 12},
      {'date': '2025-08-01', 'amountFen': '23'},
      {'date': '2026-01-31', 'amountFen': 17, 'type': 'income'},
      {'date': '2026-01-32', 'amountFen': 99},
      {'date': '2026-02-01', 'amountFen': 44},
    ], '2026-01-01');
    expect(result.map((e) => e['monthKey']), [
      '2025-08',
      '2025-09',
      '2025-10',
      '2025-11',
      '2025-12',
      '2026-01',
    ]);
    expect(result.map((e) => e['expenseFen']), [23, 0, 0, 0, 0, 0]);
    expect(result.map((e) => e['incomeFen']), [0, 0, 0, 0, 0, 17]);
  });

  test('按旧规则处理 BOM、尾部填充、百分号和代理项', () {
    const text = '\ufeff\ufeff中文😀';
    expect(devBase64Decode(base64.encode(utf8.encode(text)))['out'], text);
    expect(devBase64Decode(' Zh==== ')['out'], 'f');
    expect(devUrlDecode('中+%25%F0%9F%98%80')['out'], '中+%😀');
    expect(devUrlEncode('\ud800')['err'], devUrlErr);
    expect(devUrlDecode('\ud800')['out'], '\ufffd');
    for (final s in ['%', '%a', '%gg', '%c0%80', '%ed%a0%80']) {
      expect(devUrlDecode(s)['err'], devUrlErr);
    }
  });

  test('导出保留转义、键顺序、日期、数字和缩进', () {
    expect(
      coreJsonEncode({
        'a"': ['\b\t\r\n\f\u0001\\', -0.0, 2.0, double.infinity, double.nan],
        '日期': DateTime.utc(2026),
      }),
      r'{"a\"":["\b\t\r\n\f\u0001\\",0,2,null,null],"日期":"2026-01-01T00:00:00.000Z"}',
    );
    expect(
      devJsonFormat('{"a":[{},1.0]}')['out'],
      '{\n  "a": [\n    {},\n    1\n  ]\n}',
    );
  });
}
