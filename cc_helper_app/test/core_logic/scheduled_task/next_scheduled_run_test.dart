// ============================================================================
// test/core_logic/scheduled_task/next_scheduled_run_test.dart
//   —— P1-C · PA-2B 步骤 2：下次执行时间纯函数（读侧投影）
// ----------------------------------------------------------------------------
// 依据：docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//       §3 步骤 2（:104）、§4 测试行 2（:128）；
//       设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//       第四章 §3.2（触发规则 / 下次时间 :566-575、31 日钳制 :573）、
//       §3.1（`nextRunAt` 读侧投影 :559）、§6 验收 2 / 4（:625 / :627）；
//       总则 :29（不猜值）、:33（core_logic 纯 Dart）。
//
// 【覆盖】
//   N0 五档总表：同一个 now 下 none / daily / weekly / monthly / yearly
//      各给出确定的下次时间（表驱动）。
//   N1 一次（none）：只有今天这一个执行点；时刻已过 → 无法计算（不猜明天）。
//   N2 每天（daily）：今天未到 / 已过 / 恰好到（严格 `>`）/ 跨午夜 / 逐次迭代。
//   N3 每周（weekly）：weekday 1..7 全边界、同一天时刻未到、恰好在上次执行
//      时刻（恢复后从下一周期继续，设计 :625）。
//   N4 每月（monthly）：31 日在 2 月按 28 / 29 日、4 月按 30 日，不挪下月、
//      不漂移（1/31 → 2/28 → 3/31 → 4/30 → 5/31）。
//   N5 每年（yearly）：本月日未到 / 已过；2/29 只在闰年发生（跳过平年，
//      不降级）；世纪闰年（2100 不是闰年）。
//   N6 无法计算：weekly 缺 weekday / monthly 缺 dayOfMonth / yearly 缺 month
//      或 dayOfMonth / 缺 time / 直接构造的非法值（`9:00`、集外 repeat、
//      2 月 30 日）一律返回原因码、**不猜值**。
//   N7 时区注入与 DST：同一 now 在 UTC 与 UTC+8 下「今天」不同、epoch 差
//      16 小时；DST gap 当天执行点不存在（重复档跳过、none 报原因）；
//      注入 zone 给不出日期 → 报原因；候选触底不谎称「无下次」；设备时区
//      实现与平台本地时间同口径。
//   N8 纯函数守卫：同输入同输出；源码只 import core_logic 内部模块、
//      不取系统时钟、不碰文件 IO。
//   W  （步骤 6）时间窗执行点统计 `scheduledRunsBetween`：左开右闭、五档展开、
//      缺口报原因、DST gap 跳过、一次性任务只认 createdAt 那天。
//   P  （评审 C2 / C3）一次性任务的唯一执行点 `scheduledTaskOncePointMs`：
//      = 创建日当地的那一刻；与 W 的 none 分支同一个点；不是一次性 / 缺口 /
//      墙钟不存在 → null。
//
// 【注入形态】照 `test/notify/reminder_planner_test.dart`：受控 `now` +
//   固定偏移 zone（UTC+8，无 DST），期望值都是确定的墙钟。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/core_logic/scheduled_task/next_scheduled_run.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:flutter_test/flutter_test.dart';

/// UTC+8 固定偏移（无 DST；表驱动的主时区）。
const ScheduledTaskZone _east = FixedOffsetTaskZone(offsetMinutes: 8 * 60);

/// UTC 固定偏移（无 DST；时区注入的对照）。
const ScheduledTaskZone _utc = FixedOffsetTaskZone(offsetMinutes: 0);

/// `YYYY-MM-DD HH:mm` 墙钟 → epoch 毫秒（默认按 UTC+8 解释）。
int _t(String wall, {int offsetMinutes = 8 * 60}) {
  final space = wall.indexOf(' ');
  final date = wall.substring(0, space).split('-').map(int.parse).toList();
  final hm = wall.substring(space + 1).split(':').map(int.parse).toList();
  return DateTime.utc(date[0], date[1], date[2], hm[0], hm[1])
          .millisecondsSinceEpoch -
      offsetMinutes * 60000;
}

/// epoch 毫秒 → UTC+8 的 `YYYY-MM-DD HH:mm`（表驱动的期望值写成墙钟更好读）。
String _wallText(int ms) {
  final wall = DateTime.fromMillisecondsSinceEpoch(
    ms + 8 * 3600000,
    isUtc: true,
  );
  String two(int v) => v.toString().padLeft(2, '0');
  return '${wall.year}-${two(wall.month)}-${two(wall.day)} '
      '${two(wall.hour)}:${two(wall.minute)}';
}

/// 触发规则（默认 daily 09:00）。
ScheduledTaskTrigger _trigger({
  String repeat = scheduledTaskRepeatDaily,
  String? time = '09:00',
  int? weekday,
  int? month,
  int? dayOfMonth,
}) => ScheduledTaskTrigger(
  repeat: repeat,
  time: time,
  weekday: weekday,
  month: month,
  dayOfMonth: dayOfMonth,
);

/// 跑一次下次时间计算（默认 UTC+8、默认 daily 09:00）。
NextScheduledRun _next({
  ScheduledTaskTrigger? trigger,
  required int nowMs,
  ScheduledTaskZone zone = _east,
}) => nextScheduledRun(
  trigger: trigger ?? _trigger(),
  nowMs: nowMs,
  zone: zone,
);

/// 假时区：UTC+8，但 2026-03-29 的 02:00–02:59 不存在（模拟春季 DST gap）。
class _GapZone extends ScheduledTaskZone {
  const _GapZone();

  @override
  String localDateKey(int epochMs) => _east.localDateKey(epochMs);

  @override
  int? resolveEpoch(String dateKey, String time) {
    if (dateKey == '2026-03-29' && time.startsWith('02:')) return null;
    return _east.resolveEpoch(dateKey, time);
  }
}

/// 假时区：「今天」写死成 [today]（用于「今天」非法 / 墙钟永远解析不出）。
class _FixedTodayZone extends ScheduledTaskZone {
  const _FixedTodayZone(this.today);

  final String today;

  @override
  String localDateKey(int epochMs) => today;

  @override
  int? resolveEpoch(String dateKey, String time) => null;
}

/// 定位包根（向上找含被测源文件的目录），用于「纯 Dart」源码扫描。
Directory _findPackageRoot() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    final probe = File(
      '${dir.path}/lib/core_logic/scheduled_task/next_scheduled_run.dart',
    );
    if (probe.existsSync()) return dir;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('未能定位包根（找不到 next_scheduled_run.dart）');
}

void main() {
  group('N0 五档总表（同一个 now 下各档的下次时间）', () {
    test('none / daily / weekly / monthly / yearly 各给出确定时间', () {
      // 2026-06-15 是周一，08:00 早于 09:00。
      final now = _t('2026-06-15 08:00');
      final cases = <({String name, ScheduledTaskTrigger trigger, String at})>[
        (
          name: 'none 今天 09:00',
          trigger: _trigger(repeat: scheduledTaskRepeatNone),
          at: '2026-06-15 09:00',
        ),
        (
          name: 'daily 今天 09:00',
          trigger: _trigger(repeat: scheduledTaskRepeatDaily),
          at: '2026-06-15 09:00',
        ),
        (
          name: 'weekly 周一 09:00',
          trigger: _trigger(repeat: scheduledTaskRepeatWeekly, weekday: 1),
          at: '2026-06-15 09:00',
        ),
        (
          name: 'monthly 20 日 09:00',
          trigger: _trigger(
            repeat: scheduledTaskRepeatMonthly,
            dayOfMonth: 20,
          ),
          at: '2026-06-20 09:00',
        ),
        (
          name: 'yearly 6 月 20 日 09:00',
          trigger: _trigger(
            repeat: scheduledTaskRepeatYearly,
            month: 6,
            dayOfMonth: 20,
          ),
          at: '2026-06-20 09:00',
        ),
      ];
      for (final c in cases) {
        final result = _next(trigger: c.trigger, nowMs: now);
        expect(result.isComputable, isTrue, reason: c.name);
        expect(result.reasonCode, isNull, reason: c.name);
        expect(_wallText(result.nextRunAt!), c.at, reason: c.name);
      }
    });
  });

  group('N1 一次（none）：只有今天这一个执行点', () {
    test('今天时刻未到 → 今天', () {
      final result = _next(
        trigger: _trigger(repeat: scheduledTaskRepeatNone),
        nowMs: _t('2026-06-15 08:00'),
      );
      expect(result.nextRunAt, _t('2026-06-15 09:00'));
      expect(result.isComputable, isTrue);
      expect(result.isUncomputable, isFalse);
      expect(result.reasonCode, isNull);
    });

    test('今天时刻已过 / 恰好到 → 无法计算（不猜明天）', () {
      final trigger = _trigger(repeat: scheduledTaskRepeatNone);
      for (final now in <String>[
        '2026-06-15 09:00',
        '2026-06-15 09:01',
        '2026-06-15 23:59',
        '2026-06-16 09:00',
        '2026-06-16 10:00',
      ]) {
        final result = _next(trigger: trigger, nowMs: _t(now));
        expect(result.nextRunAt, isNull, reason: now);
        expect(result.isComputable, isFalse, reason: now);
        expect(result.isUncomputable, isTrue, reason: now);
        expect(result.reasonCode, scheduledTaskNextRunNoFuture, reason: now);
      }
    });

    test('换一天、那天的时刻还没到 → 投影到那一天的 09:00', () {
      // 一次性任务没有日期字段，「只有今天」是每一天重新算的投影；
      // 真正「只执行一次」由调用方按创建日的那一个执行点
      // （`scheduledTaskOncePointMs`，见 P 组）收口，不按 lastRunAt 判。
      final result = _next(
        trigger: _trigger(repeat: scheduledTaskRepeatNone),
        nowMs: _t('2026-06-16 08:00'),
      );
      expect(_wallText(result.nextRunAt!), '2026-06-16 09:00');
    });

    test('跨午夜的一次性任务（23:59 才建 00:05）→ 无法计算（设计缺口，不猜）', () {
      // 触发规则没有日期字段（设计 §3.2 :572-573），「明天 00:05」是猜的。
      final result = _next(
        trigger: _trigger(repeat: scheduledTaskRepeatNone, time: '00:05'),
        nowMs: _t('2026-06-15 23:59'),
      );
      expect(result.nextRunAt, isNull);
      expect(result.reasonCode, scheduledTaskNextRunNoFuture);
    });
  });

  group('N2 每天（daily）', () {
    test('表：今天未到 → 今天；已过 / 恰好到 → 次日', () {
      final cases = <({String now, String at})>[
        (now: '2026-06-15 00:00', at: '2026-06-15 09:00'),
        (now: '2026-06-15 08:59', at: '2026-06-15 09:00'),
        (now: '2026-06-15 09:00', at: '2026-06-16 09:00'),
        (now: '2026-06-15 09:01', at: '2026-06-16 09:00'),
        (now: '2026-06-15 23:59', at: '2026-06-16 09:00'),
        (now: '2026-12-31 23:59', at: '2027-01-01 09:00'),
      ];
      for (final c in cases) {
        final result = _next(nowMs: _t(c.now));
        expect(result.isComputable, isTrue, reason: c.now);
        expect(_wallText(result.nextRunAt!), c.at, reason: c.now);
      }
    });

    test('跨午夜：23:59 的下一次是次日 00:05', () {
      final result = _next(
        trigger: _trigger(time: '00:05'),
        nowMs: _t('2026-06-15 23:59'),
      );
      expect(_wallText(result.nextRunAt!), '2026-06-16 00:05');
    });

    test('逐次迭代：从上次执行点往后一天一天推进', () {
      var now = _t('2026-06-15 09:00');
      final sequence = <String>[];
      for (var i = 0; i < 3; i++) {
        final result = _next(nowMs: now);
        expect(result.isComputable, isTrue);
        sequence.add(_wallText(result.nextRunAt!));
        now = result.nextRunAt!;
      }
      expect(sequence, <String>[
        '2026-06-16 09:00',
        '2026-06-17 09:00',
        '2026-06-18 09:00',
      ]);
    });
  });

  group('N3 每周（weekly）：weekday 1..7 边界', () {
    test('从周一 10:00 起，weekday=1..7 逐个给出下一个对应星期', () {
      // 2026-06-15 是周一；09:00 已过 → weekday=1 要等下周。
      final now = _t('2026-06-15 10:00');
      final expected = <int, String>{
        1: '2026-06-22 09:00',
        2: '2026-06-16 09:00',
        3: '2026-06-17 09:00',
        4: '2026-06-18 09:00',
        5: '2026-06-19 09:00',
        6: '2026-06-20 09:00',
        7: '2026-06-21 09:00',
      };
      for (final entry in expected.entries) {
        final result = _next(
          trigger: _trigger(
            repeat: scheduledTaskRepeatWeekly,
            weekday: entry.key,
          ),
          nowMs: now,
        );
        expect(result.isComputable, isTrue, reason: 'weekday=${entry.key}');
        expect(
          _wallText(result.nextRunAt!),
          entry.value,
          reason: 'weekday=${entry.key}',
        );
        // 结论的星期必须就是规则要的那一天（1 = 周一，与 DateTime.weekday 同口径）。
        final weekday = DateTime.fromMillisecondsSinceEpoch(
          result.nextRunAt! + 8 * 3600000,
          isUtc: true,
        ).weekday;
        expect(weekday, entry.key, reason: 'weekday=${entry.key}');
      }
    });

    test('同一天但时刻还没到 → 就是今天', () {
      final result = _next(
        trigger: _trigger(repeat: scheduledTaskRepeatWeekly, weekday: 1, time: '23:00'),
        nowMs: _t('2026-06-15 10:00'),
      );
      expect(_wallText(result.nextRunAt!), '2026-06-15 23:00');
    });

    test('恰好在上次执行时刻 → 下一周（恢复后从下一周期继续，设计 :625）', () {
      final result = _next(
        trigger: _trigger(repeat: scheduledTaskRepeatWeekly, weekday: 1),
        nowMs: _t('2026-06-15 09:00'),
      );
      expect(_wallText(result.nextRunAt!), '2026-06-22 09:00');
    });

    test('周日（weekday=7）从周日早上算 → 下周日', () {
      final result = _next(
        trigger: _trigger(repeat: scheduledTaskRepeatWeekly, weekday: 7),
        nowMs: _t('2026-06-21 10:00'),
      );
      expect(_wallText(result.nextRunAt!), '2026-06-28 09:00');
    });
  });

  group('N4 每月（monthly）：31 日按月末钳制、不挪月、不漂移', () {
    test('本月日未到 → 本月；已过 → 下月', () {
      final trigger = _trigger(
        repeat: scheduledTaskRepeatMonthly,
        dayOfMonth: 15,
      );
      expect(
        _wallText(_next(trigger: trigger, nowMs: _t('2026-06-10 10:00')).nextRunAt!),
        '2026-06-15 09:00',
      );
      expect(
        _wallText(_next(trigger: trigger, nowMs: _t('2026-06-20 10:00')).nextRunAt!),
        '2026-07-15 09:00',
      );
    });

    test('31 日：2 月按 28 日、4 月按 30 日，且逐次迭代不漂移', () {
      final trigger = _trigger(
        repeat: scheduledTaskRepeatMonthly,
        dayOfMonth: 31,
      );
      var now = _t('2026-01-31 10:00');
      final sequence = <String>[];
      for (var i = 0; i < 5; i++) {
        final result = _next(trigger: trigger, nowMs: now);
        expect(result.isComputable, isTrue, reason: '第 ${i + 1} 次');
        sequence.add(_wallText(result.nextRunAt!));
        now = result.nextRunAt!;
      }
      expect(sequence, <String>[
        '2026-02-28 09:00', // 平年 2 月
        '2026-03-31 09:00', // 回到 31 日（不漂移到 28 日）
        '2026-04-30 09:00', // 30 天的月份
        '2026-05-31 09:00',
        '2026-06-30 09:00',
      ]);
    });

    test('闰年 2 月按 29 日钳制', () {
      final result = _next(
        trigger: _trigger(repeat: scheduledTaskRepeatMonthly, dayOfMonth: 31),
        nowMs: _t('2028-01-31 10:00'),
      );
      expect(_wallText(result.nextRunAt!), '2028-02-29 09:00');
    });

    test('30 日在平年 2 月按 28 日', () {
      final result = _next(
        trigger: _trigger(repeat: scheduledTaskRepeatMonthly, dayOfMonth: 30),
        nowMs: _t('2026-02-01 10:00'),
      );
      expect(_wallText(result.nextRunAt!), '2026-02-28 09:00');
    });

    test('每月 1 日：本月 1 日已过 → 下月 1 日（跨年）', () {
      final result = _next(
        trigger: _trigger(repeat: scheduledTaskRepeatMonthly, dayOfMonth: 1),
        nowMs: _t('2026-12-15 10:00'),
      );
      expect(_wallText(result.nextRunAt!), '2027-01-01 09:00');
    });
  });

  group('N5 每年（yearly）：2/29 只在闰年发生', () {
    test('本月日未到 → 今年；已过 → 明年', () {
      final trigger = _trigger(
        repeat: scheduledTaskRepeatYearly,
        month: 6,
        dayOfMonth: 15,
      );
      expect(
        _wallText(_next(trigger: trigger, nowMs: _t('2026-06-10 10:00')).nextRunAt!),
        '2026-06-15 09:00',
      );
      expect(
        _wallText(_next(trigger: trigger, nowMs: _t('2026-06-20 10:00')).nextRunAt!),
        '2027-06-15 09:00',
      );
    });

    test('12 月 25 日：今年的已过 → 明年', () {
      final result = _next(
        trigger: _trigger(
          repeat: scheduledTaskRepeatYearly,
          month: 12,
          dayOfMonth: 25,
        ),
        nowMs: _t('2026-12-26 10:00'),
      );
      expect(_wallText(result.nextRunAt!), '2027-12-25 09:00');
    });

    test('2 月 29 日：跳过平年、找下一个闰年，不降级成 2/28', () {
      final trigger = _trigger(
        repeat: scheduledTaskRepeatYearly,
        month: 2,
        dayOfMonth: 29,
      );
      expect(
        _wallText(_next(trigger: trigger, nowMs: _t('2026-06-15 10:00')).nextRunAt!),
        '2028-02-29 09:00',
      );
      // 逐次迭代：2028 → 2032（中间 3 年是平年，不降级、不重复）。
      final second = _next(trigger: trigger, nowMs: _t('2028-02-29 09:00'));
      expect(_wallText(second.nextRunAt!), '2032-02-29 09:00');
    });

    test('世纪闰年：2100 不是闰年，2096-02-29 之后是 2104-02-29', () {
      final result = _next(
        trigger: _trigger(
          repeat: scheduledTaskRepeatYearly,
          month: 2,
          dayOfMonth: 29,
        ),
        nowMs: _t('2096-02-29 10:00'),
      );
      expect(_wallText(result.nextRunAt!), '2104-02-29 09:00');
    });
  });

  group('N6 无法计算：缺口与直接构造的非法值一律不猜', () {
    test('表：原因码逐条对应，且不给出任何时间戳', () {
      final cases = <({String name, ScheduledTaskTrigger trigger, String reason})>[
        (
          name: '任何档缺 time',
          trigger: const ScheduledTaskTrigger(repeat: scheduledTaskRepeatDaily),
          reason: scheduledTaskErrorTimeRequired,
        ),
        (
          name: 'weekly 缺 weekday',
          trigger: const ScheduledTaskTrigger(
            repeat: scheduledTaskRepeatWeekly,
            time: '09:00',
          ),
          reason: scheduledTaskErrorWeekdayRequired,
        ),
        (
          name: 'monthly 缺 dayOfMonth',
          trigger: const ScheduledTaskTrigger(
            repeat: scheduledTaskRepeatMonthly,
            time: '09:00',
          ),
          reason: scheduledTaskErrorDayOfMonthRequired,
        ),
        (
          name: 'yearly 缺 month（连带缺日号，先报月份）',
          trigger: const ScheduledTaskTrigger(
            repeat: scheduledTaskRepeatYearly,
            time: '09:00',
          ),
          reason: scheduledTaskErrorMonthRequired,
        ),
        (
          name: 'yearly 缺 dayOfMonth',
          trigger: const ScheduledTaskTrigger(
            repeat: scheduledTaskRepeatYearly,
            time: '09:00',
            month: 3,
          ),
          reason: scheduledTaskErrorDayOfMonthRequired,
        ),
        (
          name: 'yearly 2 月 30 日（该日在该月不真实）',
          trigger: const ScheduledTaskTrigger(
            repeat: scheduledTaskRepeatYearly,
            time: '09:00',
            month: 2,
            dayOfMonth: 30,
          ),
          reason: scheduledTaskErrorDayOfMonthInvalid,
        ),
        (
          name: 'time 有值但不是严格 HH:mm（直接构造才会到这层）',
          trigger: const ScheduledTaskTrigger(
            repeat: scheduledTaskRepeatDaily,
            time: '9:00',
          ),
          reason: scheduledTaskNextRunTimeInvalid,
        ),
        (
          name: 'repeat 在五档闭集外（直接构造才会到这层）',
          trigger: const ScheduledTaskTrigger(repeat: 'hourly', time: '09:00'),
          reason: scheduledTaskNextRunRepeatInvalid,
        ),
      ];
      for (final c in cases) {
        final result = _next(trigger: c.trigger, nowMs: _t('2026-06-15 10:00'));
        expect(result.nextRunAt, isNull, reason: c.name);
        expect(result.isComputable, isFalse, reason: c.name);
        expect(result.isUncomputable, isTrue, reason: c.name);
        expect(result.reasonCode, c.reason, reason: c.name);
      }
    });

    test('原因码与触发规则的校验码是同一套（不另造第二套词表）', () {
      final gaps = <ScheduledTaskTrigger>[
        const ScheduledTaskTrigger(repeat: scheduledTaskRepeatWeekly, time: '09:00'),
        const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatMonthly,
          time: '09:00',
        ),
      ];
      for (final trigger in gaps) {
        final result = _next(trigger: trigger, nowMs: _t('2026-06-15 10:00'));
        expect(result.reasonCode, trigger.errorCode);
      }
    });
  });

  group('N7 时区注入与 DST', () {
    test('「今天」由注入的 zone 决定：UTC 与 UTC+8 差 16 小时', () {
      // 2026-06-15T20:00Z：UTC 的今天是 6/15，UTC+8 的今天已是 6/16。
      // 期望值（22:00 / 差 16 小时）对应的是「每天 22:00」这条规则，
      // 不是 `_next` 的默认规则（每天 09:00）→ 必须显式传进去。
      final now = _t('2026-06-15 20:00', offsetMinutes: 0);
      final inUtc = _next(trigger: _trigger(time: '22:00'), nowMs: now, zone: _utc);
      final inEast = _next(trigger: _trigger(time: '22:00'), nowMs: now, zone: _east);
      expect(inUtc.nextRunAt, _t('2026-06-15 22:00', offsetMinutes: 0));
      expect(inEast.nextRunAt, _t('2026-06-16 22:00'));
      expect(inEast.nextRunAt! - inUtc.nextRunAt!, 16 * 3600 * 1000);
    });

    test('固定偏移 zone 的本地日期换算（跨午夜 / 超范围）', () {
      expect(_east.localDateKey(_t('2026-06-15 23:30')), '2026-06-15');
      expect(_east.localDateKey(_t('2026-06-16 00:30')), '2026-06-16');
      expect(_east.localDateKey(8640000000000000 + 1), '');
    });

    test('DST gap：重复档跳过那一天，none 报 wall_clock_missing', () {
      const gap = _GapZone();
      // 2026-03-29（周日）02:30 这个墙钟不存在。
      final daily = _next(
        trigger: _trigger(time: '02:30'),
        nowMs: _t('2026-03-28 12:00'),
        zone: gap,
      );
      expect(_wallText(daily.nextRunAt!), '2026-03-30 02:30');

      final weekly = _next(
        trigger: _trigger(
          repeat: scheduledTaskRepeatWeekly,
          weekday: 7,
          time: '02:30',
        ),
        nowMs: _t('2026-03-28 12:00'),
        zone: gap,
      );
      expect(_wallText(weekly.nextRunAt!), '2026-04-05 02:30');

      final once = _next(
        trigger: _trigger(repeat: scheduledTaskRepeatNone, time: '02:30'),
        nowMs: _t('2026-03-29 01:00'),
        zone: gap,
      );
      expect(once.nextRunAt, isNull);
      expect(once.reasonCode, scheduledTaskNextRunWallClockMissing);
    });

    test('注入的 zone 给不出合法「今天」→ zone_invalid（不猜日期）', () {
      for (final today in <String>['', '2026-13-40', '2026-02-30', 'not-a-date']) {
        final result = _next(
          nowMs: _t('2026-06-15 10:00'),
          zone: _FixedTodayZone(today),
        );
        expect(result.nextRunAt, isNull, reason: today);
        expect(
          result.reasonCode,
          scheduledTaskNextRunZoneInvalid,
          reason: today,
        );
      }
    });

    test('候选触底报 search_exhausted，不谎称「无下次」', () {
      final result = _next(
        nowMs: _t('2026-06-15 10:00'),
        zone: const _FixedTodayZone('2026-06-15'),
      );
      expect(result.nextRunAt, isNull);
      expect(result.reasonCode, scheduledTaskNextRunSearchExhausted);
    });

    test('设备时区实现与平台本地时间同口径（生产路径）', () {
      const device = DeviceLocalTaskZone();
      final ms = device.resolveEpoch('2026-06-15', '09:00');
      expect(ms, isNotNull);
      expect(ms, DateTime(2026, 6, 15, 9).millisecondsSinceEpoch);
      expect(device.localDateKey(ms!), '2026-06-15');
      // 非法输入 / 超范围 → null / 空串，不猜。
      expect(device.resolveEpoch('2026-02-30', '09:00'), isNull);
      expect(device.resolveEpoch('2026-06-15', '9:00'), isNull);
      expect(device.localDateKey(8640000000000000 + 1), '');

      // 走一遍完整计算：设备本地 10:00 起，daily 09:00 → 次日 09:00。
      final result = _next(
        nowMs: DateTime(2026, 6, 15, 10).millisecondsSinceEpoch,
        zone: device,
      );
      expect(
        result.nextRunAt,
        DateTime(2026, 6, 16, 9).millisecondsSinceEpoch,
      );
    });
  });

  group('N8 纯函数守卫', () {
    test('同输入同输出（无隐藏状态、无随机、不取时钟）', () {
      final first = _next(nowMs: _t('2026-06-15 10:00'));
      final second = _next(nowMs: _t('2026-06-15 10:00'));
      expect(first, second);
      expect(first.nextRunAt, second.nextRunAt);
      expect(first.reasonCode, second.reasonCode);
    });

    test('被测模块只 import core_logic 内部模块（零 Flutter / storage / agent / notify）', () {
      final root = _findPackageRoot();
      final source = File(
        '${root.path}/lib/core_logic/scheduled_task/next_scheduled_run.dart',
      ).readAsStringSync();
      final directives = source
          .split('\n')
          .map((line) => line.trimRight())
          .where((line) => line.startsWith('import '))
          .toList();
      expect(directives, hasLength(2));
      expect(directives[0], contains('../todo/todo.dart'));
      expect(directives[1], contains('scheduled_task.dart'));
      for (final line in directives) {
        expect(line, startsWith('import '));
        expect(line, isNot(contains('package:')));
        expect(line, isNot(contains('dart:')));
        expect(line, isNot(contains('/storage/')));
        expect(line, isNot(contains('/agent/')));
        expect(line, isNot(contains('/notify/')));
      }
    });

    test('模块不取系统时钟、不碰文件 IO（now 与 zone 都靠注入）', () {
      final root = _findPackageRoot();
      final source = File(
        '${root.path}/lib/core_logic/scheduled_task/next_scheduled_run.dart',
      ).readAsStringSync();
      expect(source, isNot(contains('DateTime.now(')));
      expect(source, isNot(contains('dart:io')));
    });
  });

  group('W 时间窗执行点统计 scheduledRunsBetween（步骤 6 错过回算）', () {
    ScheduledRunWindow count({
      ScheduledTaskTrigger? trigger,
      required String anchor,
      required String after,
      required String until,
      ScheduledTaskZone zone = _east,
    }) => scheduledRunsBetween(
      trigger: trigger ?? _trigger(),
      anchorMs: _t(anchor),
      afterMs: _t(after),
      untilMs: _t(until),
      zone: zone,
    );

    test('W1 daily：左开右闭（起点那一刻不算、终点那一刻算）', () {
      final window = count(
        anchor: '2026-06-15 00:00',
        after: '2026-06-15 09:00',
        until: '2026-06-16 09:00',
      );
      expect(window.isComputable, isTrue);
      expect(window.count, 1);
      expect(window.firstRunAt, _t('2026-06-16 09:00'));
      expect(window.lastRunAt, _t('2026-06-16 09:00'));
      expect(window.truncated, isFalse);
    });

    test('W2 daily：跨两天数出全部执行点并给出首尾', () {
      final window = count(
        anchor: '2026-06-15 00:00',
        after: '2026-06-14 00:00',
        until: '2026-06-16 10:00',
      );
      expect(window.count, 3, reason: '6/14、6/15、6/16 各一个 09:00');
      expect(window.firstRunAt, _t('2026-06-14 09:00'));
      expect(window.lastRunAt, _t('2026-06-16 09:00'));
    });

    test('W3 weekly：只数该星期的执行点', () {
      // 2026-06-15 是周一。
      final window = count(
        trigger: _trigger(repeat: scheduledTaskRepeatWeekly, weekday: 1),
        anchor: '2026-06-15 00:00',
        after: '2026-06-14 00:00',
        until: '2026-06-30 00:00',
      );
      expect(window.count, 3, reason: '6/15、6/22、6/29');
      expect(window.lastRunAt, _t('2026-06-29 09:00'));
    });

    test('W4 monthly：31 日按月末钳制（不挪下月）', () {
      final window = count(
        trigger: _trigger(repeat: scheduledTaskRepeatMonthly, dayOfMonth: 31),
        anchor: '2026-01-01 00:00',
        after: '2026-01-01 00:00',
        until: '2026-04-30 09:00',
      );
      expect(window.count, 4, reason: '1/31、2/28、3/31、4/30');
      expect(window.firstRunAt, _t('2026-01-31 09:00'));
      expect(window.lastRunAt, _t('2026-04-30 09:00'));
    });

    test('W5 yearly：2/29 只在闰年发生（平年不计数、不降级）', () {
      final window = count(
        trigger: _trigger(
          repeat: scheduledTaskRepeatYearly,
          month: 2,
          dayOfMonth: 29,
        ),
        anchor: '2026-01-01 00:00',
        after: '2026-01-01 00:00',
        until: '2029-12-31 00:00',
      );
      expect(window.count, 1, reason: '只有 2028-02-29');
      expect(window.lastRunAt, _t('2028-02-29 09:00'));
    });

    test('W6 none：只数 createdAt 所在那一天的执行点', () {
      final trigger = _trigger(repeat: scheduledTaskRepeatNone);
      final hit = count(
        trigger: trigger,
        anchor: '2026-06-15 00:00',
        after: '2026-06-14 00:00',
        until: '2026-06-17 00:00',
      );
      expect(hit.count, 1);
      expect(hit.lastRunAt, _t('2026-06-15 09:00'));

      // 起点就是那个执行点 → 左开 → 0 个（已经执行过 / 已消费）。
      final atPoint = count(
        trigger: trigger,
        anchor: '2026-06-15 00:00',
        after: '2026-06-15 09:00',
        until: '2026-06-17 00:00',
      );
      expect(atPoint.count, 0);
      expect(atPoint.isComputable, isTrue);
      expect(atPoint.lastRunAt, isNull);

      // 换一天创建 → 执行点跟着那一天，不按「每一天的今天」重复。
      final otherDay = count(
        trigger: trigger,
        anchor: '2026-06-16 00:00',
        after: '2026-06-15 00:00',
        until: '2026-06-18 00:00',
      );
      expect(otherDay.count, 1);
      expect(otherDay.lastRunAt, _t('2026-06-16 09:00'));
    });

    test('W7 缺口 / 非法触发规则 → 数不出来（原因码原样，count=0）', () {
      final window = count(
        trigger: _trigger(repeat: scheduledTaskRepeatWeekly),
        anchor: '2026-06-15 00:00',
        after: '2026-06-14 00:00',
        until: '2026-06-30 00:00',
      );
      expect(window.isUncomputable, isTrue);
      expect(window.count, 0);
      expect(window.reasonCode, scheduledTaskErrorWeekdayRequired);
      expect(window.firstRunAt, isNull);
      expect(window.lastRunAt, isNull);
    });

    test('W8 空窗 / 没有执行点 → 0 个（数得出来）', () {
      final emptyWindow = count(
        anchor: '2026-06-15 00:00',
        after: '2026-06-15 10:00',
        until: '2026-06-15 10:00',
      );
      expect(emptyWindow.count, 0);
      expect(emptyWindow.isComputable, isTrue);
      expect(emptyWindow.lastRunAt, isNull);

      // daily 09:00：起点 10:00、终点 10:30（下次 09:00 在明天）→ 0 个。
      final noPoint = count(
        anchor: '2026-06-15 00:00',
        after: '2026-06-15 10:00',
        until: '2026-06-15 10:30',
      );
      expect(noPoint.count, 0);
      expect(noPoint.lastRunAt, isNull);
    });

    test('W9 DST gap：那天不存在的墙钟不计入（跳过该日）', () {
      final window = count(
        trigger: _trigger(time: '02:30'),
        anchor: '2026-03-28 00:00',
        after: '2026-03-28 00:00',
        until: '2026-03-30 10:00',
        zone: const _GapZone(),
      );
      expect(window.count, 2, reason: '3/28、3/30；3/29 02:30 不存在');
      expect(window.firstRunAt, _t('2026-03-28 02:30'));
      expect(window.lastRunAt, _t('2026-03-30 02:30'));
    });
  });

  group('P 一次性任务的唯一执行点 scheduledTaskOncePointMs（评审 C2 / C3）', () {
    test('点 = 创建日当地的那一刻；与「今天」无关、与时刻已过无关', () {
      // 创建于 6/15 08:00、09:00 的一次性任务：点 = 6/15 09:00（UTC+8）。
      final created = _t('2026-06-15 08:00');
      expect(
        scheduledTaskOncePointMs(
          trigger: _trigger(repeat: scheduledTaskRepeatNone),
          createdAtMs: created,
          zone: _east,
        ),
        _t('2026-06-15 09:00'),
      );
      // 创建时刻晚于当天的触发时刻（点已过）：点仍是创建日的那个时刻
      // （不挪到明天）——是否「已过期」由读侧按补发窗口判，不在这里猜。
      expect(
        scheduledTaskOncePointMs(
          trigger: _trigger(repeat: scheduledTaskRepeatNone),
          createdAtMs: _t('2026-06-15 10:00'),
          zone: _east,
        ),
        _t('2026-06-15 09:00'),
      );
      // 时区注入：同一瞬间在 UTC 的本地日可能不同（6/15 23:30 UTC+8 = 6/15 15:30Z
      // → UTC 下仍是 6/15；6/15 05:00 UTC+8 = 6/14 21:00Z → UTC 下是 6/14）。
      expect(
        scheduledTaskOncePointMs(
          trigger: _trigger(repeat: scheduledTaskRepeatNone),
          createdAtMs: _t('2026-06-15 05:00'),
          zone: _utc,
        ),
        _t('2026-06-14 09:00', offsetMinutes: 0),
      );
    });

    test('与 scheduledRunsBetween 的 none 分支同一个点', () {
      final created = _t('2026-06-15 08:00');
      final point = scheduledTaskOncePointMs(
        trigger: _trigger(repeat: scheduledTaskRepeatNone),
        createdAtMs: created,
        zone: _east,
      )!;
      final window = scheduledRunsBetween(
        trigger: _trigger(repeat: scheduledTaskRepeatNone),
        anchorMs: created,
        afterMs: created,
        untilMs: _t('2026-06-30 00:00'),
        zone: _east,
      );
      expect(window.count, 1);
      expect(window.lastRunAt, point);
    });

    test('不是一次性 / 缺口 / 墙钟不存在 → null（不猜另一个点）', () {
      expect(
        scheduledTaskOncePointMs(
          trigger: _trigger(),
          createdAtMs: _t('2026-06-15 08:00'),
          zone: _east,
        ),
        isNull,
        reason: 'daily 没有唯一执行点',
      );
      expect(
        scheduledTaskOncePointMs(
          trigger: _trigger(repeat: scheduledTaskRepeatNone, time: null),
          createdAtMs: _t('2026-06-15 08:00'),
          zone: _east,
        ),
        isNull,
        reason: '缺 time',
      );
      expect(
        scheduledTaskOncePointMs(
          trigger: _trigger(repeat: scheduledTaskRepeatNone, time: '02:30'),
          createdAtMs: _t('2026-03-29 08:00'),
          zone: const _GapZone(),
        ),
        isNull,
        reason: 'DST gap：那一次不存在',
      );
    });
  });
}
