// ============================================================================
// test/core_logic/sleep/sleep_test.dart —— 睡眠纯函数（P1-4）
// ----------------------------------------------------------------------------
//
// · 跨午夜时长（23:30→07:00 = 450 分钟）；起床 = 入睡 → 24 小时（再由区间校验拒绝）；
// · 时长区间 30 / 960 含端点通过，29 / 961 拒绝；
// · 日期真实日历日（拒 2 月 30 日、非闰年 2 月 29 日）与未来拒绝；
// · 备注 ≤ 50 字；超长拒绝不截断；
// · 趋势点缺测不补零；区间统计（条数 / 总时长 / 平均 / 区间变化）；
// · 时长与变化的中性展示（只呈现事实，不评价）。
// ============================================================================

import 'package:cc_helper_app/core_logic/sleep/sleep.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('时刻解析与时长', () {
    test('23:30→07:00 跨午夜 = 450 分钟', () {
      final bed = sleepParseTime('23:30')!;
      final wake = sleepParseTime('07:00')!;
      expect(sleepDurationMinutes(bed, wake), 450);
    });

    test('同日 22:00→06:00 也是跨午夜 = 480 分钟', () {
      expect(
        sleepDurationMinutes(
          sleepParseTime('22:00')!,
          sleepParseTime('06:00')!,
        ),
        480,
      );
    });

    test('起床 = 入睡 → 24 小时（由区间校验拒绝，不收敛）', () {
      final minutes = sleepDurationMinutes(
        sleepParseTime('23:00')!,
        sleepParseTime('23:00')!,
      );
      expect(minutes, 1440);
      expect(sleepValidateDuration(minutes)['ok'], isFalse);
    });

    test('非法时刻 → null（24:00 / 7:00 / 空）', () {
      expect(sleepParseTime('24:00'), isNull);
      expect(sleepParseTime('7:00'), isNull);
      expect(sleepParseTime(''), isNull);
      expect(sleepParseTime(null), isNull);
    });

    test('格式化往返 23:30 ↔ 1410', () {
      expect(sleepParseTime('23:30'), 1410);
      expect(sleepFormatTime(1410), '23:30');
      expect(sleepFormatTime(1440), isNull);
    });
  });

  group('时长区间 30 分钟 ~ 16 小时（含端点）', () {
    test('30 / 960 通过', () {
      expect(sleepValidateDuration(30)['ok'], isTrue);
      expect(sleepValidateDuration(960)['ok'], isTrue);
    });

    test('29 / 961 拒绝', () {
      expect(sleepValidateDuration(29), <String, dynamic>{
        'ok': false,
        'code': 'E_SLEEP_DURATION',
      });
      expect(sleepValidateDuration(961)['ok'], isFalse);
    });
  });

  group('日期校验', () {
    test('真实日历日通过；2 月 30 日 / 非闰年 2 月 29 日拒绝', () {
      expect(sleepValidateDate('2026-02-28', '2026-12-09')['ok'], isTrue);
      expect(
        sleepValidateDate('2026-02-29', '2026-12-09')['code'],
        'E_SLEEP_DATE',
      );
      expect(
        sleepValidateDate('2026-02-30', '2026-12-09')['code'],
        'E_SLEEP_DATE',
      );
      expect(sleepValidateDate('2024-02-29', '2026-12-09')['ok'], isTrue);
    });

    test('未来日期拒绝（E_SLEEP_FUTURE），今天通过', () {
      expect(
        sleepValidateDate('2026-12-10', '2026-12-09')['code'],
        'E_SLEEP_FUTURE',
      );
      expect(sleepValidateDate('2026-12-09', '2026-12-09')['ok'], isTrue);
    });
  });

  group('sleepMakeRecord', () {
    Map<String, dynamic> params({
      String bedtime = '23:30',
      String wakeTime = '07:00',
    }) => <String, dynamic>{
      'bedtime': bedtime,
      'wakeTime': wakeTime,
      'date': '2026-12-09',
      'today': '2026-12-09',
      'note': '',
      'createdAt': 1000,
    };

    test('合法记录：时长 450 分钟，时刻规范化', () {
      final made = sleepMakeRecord(params());
      expect(made['ok'], isTrue);
      final record = made['record'] as Map<String, dynamic>;
      expect(record['minutes'], 450);
      expect(record['bedtime'], '23:30');
      expect(record['wakeTime'], '07:00');
      expect(record['date'], '2026-12-09');
    });

    test('时刻非法 → E_SLEEP_TIME；时长 20 分钟 → E_SLEEP_DURATION', () {
      expect(sleepMakeRecord(params(bedtime: '25:00'))['code'], 'E_SLEEP_TIME');
      expect(
        sleepMakeRecord(params(bedtime: '23:00', wakeTime: '23:20'))['code'],
        'E_SLEEP_DURATION',
      );
    });

    test('备注 51 字 → E_SLEEP_NOTE；50 字通过', () {
      final tooLong = params()..['note'] = 'x' * 51;
      expect(sleepMakeRecord(tooLong)['code'], 'E_SLEEP_NOTE');
      final ok = params()..['note'] = 'x' * 50;
      expect(sleepMakeRecord(ok)['ok'], isTrue);
    });

    test('编辑：改起床时刻重算时长，source 保留、edited 置真', () {
      final made = sleepMakeRecord(params());
      final record = made['record'] as Map<String, dynamic>;
      final edited = sleepEditRecord(record, <String, dynamic>{
        'wakeTime': '08:00',
      });
      expect(edited['ok'], isTrue);
      final out = edited['record'] as Map<String, dynamic>;
      expect(out['minutes'], 510);
      expect(out['edited'], isTrue);
      expect(out['source'], 'manual');
    });
  });

  group('趋势与统计', () {
    List<Map<String, dynamic>> records() => <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'a',
        'date': '2026-12-07',
        'bedtime': '23:30',
        'wakeTime': '07:00',
        'minutes': 450,
        'createdAt': 1,
      },
      <String, dynamic>{
        'id': 'b',
        'date': '2026-12-09',
        'bedtime': '23:00',
        'wakeTime': '07:30',
        'minutes': 510,
        'createdAt': 3,
      },
    ];

    test('趋势点：缺测不补零（12-08 无记录 → 只有 2 个点）', () {
      final points = sleepTrendPoints(records(), 30, '2026-12-09');
      expect(points.length, 2);
      expect(points.map((p) => p['date']).toList(), <String>[
        '2026-12-07',
        '2026-12-09',
      ]);
    });

    test('区间统计：条数 2 / 总 960 / 平均 480 / 变化 +60', () {
      final stats = sleepRangeStats(records(), 30, '2026-12-09')!;
      expect(stats['count'], 2);
      expect(stats['totalMinutes'], 960);
      expect(stats['avgMinutes'], 480);
      expect(stats['changeMinutes'], 60);
    });

    test('空区间 → null；单条 → 变化 null', () {
      expect(
        sleepRangeStats(<Map<String, dynamic>>[], 30, '2026-12-09'),
        isNull,
      );
      final one = sleepRangeStats(records().sublist(0, 1), 30, '2026-12-09')!;
      expect(one['changeMinutes'], isNull);
    });
  });

  group('中性展示', () {
    test('时长：450 → 7小时30分钟；45 → 45分钟；480 → 8小时', () {
      expect(sleepFormatDuration(450), '7小时30分钟');
      expect(sleepFormatDuration(45), '45分钟');
      expect(sleepFormatDuration(480), '8小时');
    });

    test('变化：+60 → +1小时；−30 → −30分钟；0 → 0分钟', () {
      expect(sleepFormatChange(60), '+1小时');
      expect(sleepFormatChange(-30), '−30分钟');
      expect(sleepFormatChange(0), '0分钟');
    });
  });
}
