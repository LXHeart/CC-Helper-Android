// ============================================================================
// test/core_logic/scheduled_task/scheduled_task_model_test.dart —— P1-C · PA-2B 步骤 1
// 定时任务纯模型：触发规则归一、缺口标记、标题校验、id 口径、落盘往返
// ----------------------------------------------------------------------------
// 依据：docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//       §3 步骤 1、§4 测试行 1、§2「命名口径」、§1 不做项 5（id 落名）；
//       设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//       第四章 §3.1（数据模型 :551-564）、§3.2（触发规则 :566-575）、
//       总则「歧义阶梯（缺字段追问一次、不猜值）」与「读侧投影不落盘」。
//
// 【覆盖】
//   M1 重复档五档闭集：与 `todoRepeats` + `todoRepeatNone` 同值；集外 → `none`；
//      逐值对照 `todoNormalizeRepeat`（同输入同结论，只是 `none` 的写法不同）；
//      大小写 / 空白 / 非字符串入参的收敛。
//   M2 触发规则归一：`weekly` 缺 `weekday` / `monthly` 缺 `dayOfMonth` /
//      `yearly` 缺 `month` 归一后**保留缺口标记**（不猜值）；无关档的子字段
//      归一化时丢掉；`time` 只认严格 `HH:mm`（宽容形留给命令层）。
//   M3 日期合法性：日号要在该月真实存在（2 月 30 日 → 校验失败；2 月 29 日
//      合法，闰年由步骤 2 的下次时间函数往后找）。
//   M4 标题校验：1–50 码点（去首尾空白后算）——超长给 `title_too_long`，
//      命令层据此拒绝（工单步骤 7 接线，见结果说明）。
//   M5 id 口径：`st<毫秒>n<序号>`、同毫秒不撞号、创建后不变（toMap / decode /
//      copyWith 都不改 id 与 createdAt）。
//   M6 落盘往返：逐字段相等；**`nextRunAt` 不进 toMap**（读侧投影不落盘）；
//      「从未执行」写显式 null。
//   M7 解码分态：结构 / 身份字段 / 取值域不合法 → null（损坏）；缺口不是
//      损坏；时间戳与计数读不出来按 0 / null 收敛。
//   M8 状态与动作闭集：`active` / `paused` 两档、三种动作 + 集外标不支持。
//   M9 已消费水位 `consumedThrough`（评审 C4）：新建 = 创建时刻；存量记录
//      （null）按回退口径；copyWith 改 updatedAt 不抬水位；往返不丢。
// ============================================================================

import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:flutter_test/flutter_test.dart';

/// 一条完整可执行的 `weekly` 触发规则（1 = 周一 09:00）。
ScheduledTaskTrigger _weeklyMonday({int? weekday = 1, String? time = '09:00'}) =>
    ScheduledTaskTrigger(
      repeat: scheduledTaskRepeatWeekly,
      time: time,
      weekday: weekday,
    );

/// 一条完整的定时任务（用于往返 / 解码用例）。
ScheduledTaskRecord _record({
  String id = 'st1700000000000n0',
  String title = '提醒我交物业费',
  ScheduledTaskTrigger? trigger,
  String actionKind = scheduledTaskActionRemind,
  Map<String, dynamic>? action,
  String status = scheduledTaskStatusActive,
  int createdAt = 1700000000000,
  int updatedAt = 1700000000000,
  int? lastRunAt,
  String? lastResult,
  String? lastError,
  int missedCount = 0,
  int? consumedThrough,
}) => ScheduledTaskRecord(
  id: id,
  title: title,
  trigger: trigger ?? _weeklyMonday(),
  actionKind: actionKind,
  action: action ?? const <String, dynamic>{'title': '交物业费', 'body': '别忘了'},
  status: status,
  createdAt: createdAt,
  updatedAt: updatedAt,
  lastRunAt: lastRunAt,
  lastResult: lastResult,
  lastError: lastError,
  missedCount: missedCount,
  consumedThrough: consumedThrough,
);

void main() {
  group('M1 重复档五档闭集与归一', () {
    test('五档闭集与待办同值（不另造第六档）', () {
      expect(scheduledTaskRepeats, hasLength(5));
      expect(scheduledTaskRepeats, contains(scheduledTaskRepeatNone));
      expect(
        scheduledTaskRepeats
            .where((String r) => r != scheduledTaskRepeatNone)
            .toList(),
        orderedEquals(todoRepeats),
      );
      expect(todoRepeats, isNot(contains(todoRepeatNone)));
    });

    test('五档原值原样通过；大小写 / 空白归一', () {
      expect(scheduledTaskNormalizeRepeat('none'), scheduledTaskRepeatNone);
      expect(scheduledTaskNormalizeRepeat('daily'), scheduledTaskRepeatDaily);
      expect(scheduledTaskNormalizeRepeat('weekly'), scheduledTaskRepeatWeekly);
      expect(
        scheduledTaskNormalizeRepeat('monthly'),
        scheduledTaskRepeatMonthly,
      );
      expect(scheduledTaskNormalizeRepeat('yearly'), scheduledTaskRepeatYearly);
      expect(
        scheduledTaskNormalizeRepeat('  YEARLY  '),
        scheduledTaskRepeatYearly,
      );
    });

    test('集外值 / null / 空串 → none（照 todoNormalizeRepeat 口径）', () {
      for (final raw in <Object?>[
        null,
        '',
        '   ',
        'hourly',
        '每周',
        'none ',
        3,
        true,
        <String, dynamic>{'repeat': 'daily'},
      ]) {
        final todoValue = todoNormalizeRepeat(raw);
        final expected = todoValue.isEmpty
            ? scheduledTaskRepeatNone
            : todoValue;
        expect(
          scheduledTaskNormalizeRepeat(raw),
          expected,
          reason: '与 todoNormalizeRepeat 同结论：raw=$raw',
        );
      }
      // 待办的「不重复」用空串表达；定时任务用 `none`（设计 §3.2 五档闭集）。
      expect(todoRepeatNone, '');
      expect(scheduledTaskNormalizeRepeat(todoRepeatNone), 'none');
    });

    test('全部输入逐值对照 todoNormalizeRepeat（同一张表两条断言）', () {
      const inputs = <Object?>[
        null,
        '',
        'daily',
        'DAILY',
        ' weekly ',
        'monthly',
        'yearly',
        'none',
        'NONE',
        'hourly',
        'cron',
      ];
      for (final raw in inputs) {
        final todoValue = todoNormalizeRepeat(raw);
        expect(
          scheduledTaskNormalizeRepeat(raw),
          todoValue.isEmpty ? scheduledTaskRepeatNone : todoValue,
          reason: 'raw=$raw',
        );
      }
    });
  });

  group('M2 触发规则归一与缺口标记', () {
    test('weekly 缺 weekday：归一后保留缺口，不猜值', () {
      final trigger = ScheduledTaskTrigger.normalize(
        <String, dynamic>{'repeat': 'weekly', 'time': '09:00'},
      );
      expect(trigger.repeat, scheduledTaskRepeatWeekly);
      expect(trigger.time, '09:00');
      expect(trigger.weekday, isNull);
      expect(trigger.missingFields, <String>[scheduledTaskGapWeekday]);
      expect(trigger.isComplete, isFalse);
      expect(trigger.errorCode, scheduledTaskErrorWeekdayRequired);
      // 缺口不写成 null：落盘只写当前档用得到的**已知**子字段。
      expect(trigger.toMap(), <String, dynamic>{
        'repeat': 'weekly',
        'time': '09:00',
      });
    });

    test('monthly 缺 dayOfMonth：归一后保留缺口', () {
      final trigger = ScheduledTaskTrigger.normalize(
        <String, dynamic>{'repeat': 'monthly', 'time': '08:30'},
      );
      expect(trigger.dayOfMonth, isNull);
      expect(trigger.month, isNull);
      expect(trigger.missingFields, <String>[scheduledTaskGapDayOfMonth]);
      expect(trigger.errorCode, scheduledTaskErrorDayOfMonthRequired);
    });

    test('yearly 缺 month / 缺 dayOfMonth：两级缺口分开报', () {
      final noMonth = ScheduledTaskTrigger.normalize(
        <String, dynamic>{'repeat': 'yearly', 'time': '10:00'},
      );
      // 月份与日号都还是缺口（缺什么报什么）；追问层先问哪个看 `errorCode`。
      expect(noMonth.missingFields, <String>[
        scheduledTaskGapMonth,
        scheduledTaskGapDayOfMonth,
      ]);
      expect(noMonth.errorCode, scheduledTaskErrorMonthRequired);

      final noDay = ScheduledTaskTrigger.normalize(<String, dynamic>{
        'repeat': 'yearly',
        'time': '10:00',
        'month': 2,
      });
      expect(noDay.month, 2);
      expect(noDay.missingFields, <String>[scheduledTaskGapDayOfMonth]);
      expect(noDay.errorCode, scheduledTaskErrorDayOfMonthRequired);

      final full = ScheduledTaskTrigger.normalize(<String, dynamic>{
        'repeat': 'yearly',
        'time': '10:00',
        'month': 2,
        'dayOfMonth': 14,
      });
      expect(full.missingFields, isEmpty);
      expect(full.isComplete, isTrue);
      expect(full.errorCode, isNull);
    });

    test('缺 time：任何档都先报 time 缺口', () {
      final trigger = ScheduledTaskTrigger.normalize(
        <String, dynamic>{'repeat': 'daily'},
      );
      expect(trigger.time, isNull);
      expect(trigger.missingFields, <String>[scheduledTaskGapTime]);
      expect(trigger.errorCode, scheduledTaskErrorTimeRequired);
    });

    test('无关档的子字段归一化时丢掉（不落盘、不留误导值）', () {
      final daily = ScheduledTaskTrigger.normalize(<String, dynamic>{
        'repeat': 'daily',
        'time': '07:00',
        'weekday': 3,
        'month': 5,
        'dayOfMonth': 9,
      });
      expect(daily.weekday, isNull);
      expect(daily.month, isNull);
      expect(daily.dayOfMonth, isNull);
      expect(daily.toMap(), <String, dynamic>{
        'repeat': 'daily',
        'time': '07:00',
      });

      final weekly = ScheduledTaskTrigger.normalize(<String, dynamic>{
        'repeat': 'weekly',
        'time': '07:00',
        'weekday': 7,
        'month': 5,
        'dayOfMonth': 9,
      });
      expect(weekly.weekday, 7);
      expect(weekly.month, isNull);
      expect(weekly.dayOfMonth, isNull);

      final monthly = ScheduledTaskTrigger.normalize(<String, dynamic>{
        'repeat': 'monthly',
        'time': '07:00',
        'weekday': 3,
        'month': 5,
        'dayOfMonth': 31,
      });
      expect(monthly.month, isNull);
      expect(monthly.dayOfMonth, 31);
      expect(monthly.weekday, isNull);
    });

    test('time 只认严格 HH:mm；宽容形留给命令层', () {
      expect(scheduledTaskNormalizeTime('09:00'), '09:00');
      expect(scheduledTaskNormalizeTime('00:00'), '00:00');
      expect(scheduledTaskNormalizeTime('23:59'), '23:59');
      for (final raw in <Object?>[
        '9:00',
        '09:0',
        '24:00',
        '09:60',
        '0900',
        '09:00:00',
        '',
        900,
        null,
        '早上九点',
      ]) {
        expect(scheduledTaskNormalizeTime(raw), isNull, reason: 'raw=$raw');
      }
      // 归一后 time 缺口 = 没有可用时刻（与「缺 time」同一处理）。
      final trigger = ScheduledTaskTrigger.normalize(<String, dynamic>{
        'repeat': 'daily',
        'time': '9:00',
      });
      expect(trigger.time, isNull);
      expect(trigger.missingFields, <String>[scheduledTaskGapTime]);
    });

    test('weekday / month / dayOfMonth 的取值域与边界', () {
      expect(scheduledTaskNormalizeWeekday(1), 1);
      expect(scheduledTaskNormalizeWeekday(7), 7);
      expect(scheduledTaskNormalizeWeekday(0), isNull);
      expect(scheduledTaskNormalizeWeekday(8), isNull);
      expect(scheduledTaskNormalizeWeekday(null), isNull);

      expect(scheduledTaskNormalizeMonth(1), 1);
      expect(scheduledTaskNormalizeMonth(12), 12);
      expect(scheduledTaskNormalizeMonth(0), isNull);
      expect(scheduledTaskNormalizeMonth(13), isNull);

      expect(scheduledTaskNormalizeDayOfMonth(1), 1);
      expect(scheduledTaskNormalizeDayOfMonth(31), 31);
      expect(scheduledTaskNormalizeDayOfMonth(0), isNull);
      expect(scheduledTaskNormalizeDayOfMonth(32), isNull);
    });

    test('非 Map 入参归一为一次（none）+ 缺时刻，不抛异常', () {
      for (final raw in <Object?>[null, 'weekly', 7, <String>['daily']]) {
        final trigger = ScheduledTaskTrigger.normalize(raw);
        expect(trigger.repeat, scheduledTaskRepeatNone);
        expect(trigger.time, isNull);
        expect(trigger.missingFields, <String>[scheduledTaskGapTime]);
      }
    });

    test('完整触发规则的存储形态（只写用得到的键）', () {
      expect(_weeklyMonday().toMap(), <String, dynamic>{
        'repeat': 'weekly',
        'time': '09:00',
        'weekday': 1,
      });
      expect(
        const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatYearly,
          time: '10:00',
          month: 2,
          dayOfMonth: 14,
        ).toMap(),
        <String, dynamic>{
          'repeat': 'yearly',
          'time': '10:00',
          'month': 2,
          'dayOfMonth': 14,
        },
      );
      // 直接构造出「daily 却带着 weekday / month / dayOfMonth」的触发规则：
      // 落盘形状仍只写 daily 用得到的键（不把无关子字段带进盘）。
      expect(
        const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatDaily,
          time: '07:00',
          weekday: 3,
          month: 5,
          dayOfMonth: 9,
        ).toMap(),
        <String, dynamic>{'repeat': 'daily', 'time': '07:00'},
      );
    });
  });

  group('M3 日期合法性（yearly 的 month + dayOfMonth）', () {
    test('日号要在该月真实存在（2 月按 29 天）', () {
      expect(scheduledTaskDayExistsInMonth(1, 31), isTrue);
      expect(scheduledTaskDayExistsInMonth(2, 28), isTrue);
      expect(scheduledTaskDayExistsInMonth(2, 29), isTrue);
      expect(scheduledTaskDayExistsInMonth(2, 30), isFalse);
      expect(scheduledTaskDayExistsInMonth(4, 30), isTrue);
      expect(scheduledTaskDayExistsInMonth(4, 31), isFalse);
      expect(scheduledTaskDayExistsInMonth(12, 31), isTrue);
      expect(scheduledTaskDayExistsInMonth(0, 1), isFalse);
      expect(scheduledTaskDayExistsInMonth(13, 1), isFalse);
      expect(scheduledTaskDayExistsInMonth(1, 0), isFalse);
      expect(scheduledTaskDayExistsInMonth(1, 32), isFalse);
    });

    test('2 月 30 日 → 校验失败；2 月 29 日合法（闰年由步骤 2 找年份）', () {
      const invalid = ScheduledTaskTrigger(
        repeat: scheduledTaskRepeatYearly,
        time: '10:00',
        month: 2,
        dayOfMonth: 30,
      );
      expect(invalid.missingFields, isEmpty);
      expect(invalid.errorCode, scheduledTaskErrorDayOfMonthInvalid);

      const leapDay = ScheduledTaskTrigger(
        repeat: scheduledTaskRepeatYearly,
        time: '10:00',
        month: 2,
        dayOfMonth: 29,
      );
      expect(leapDay.errorCode, isNull);
      expect(leapDay.isComplete, isTrue);
    });

    test('monthly 的日号不受月份约束（31 日按月钳制在步骤 2）', () {
      const monthly31 = ScheduledTaskTrigger(
        repeat: scheduledTaskRepeatMonthly,
        time: '10:00',
        dayOfMonth: 31,
      );
      expect(monthly31.errorCode, isNull);
      expect(monthly31.isComplete, isTrue);
    });
  });

  group('M4 标题校验（1–50 码点，命令层写侧用）', () {
    test('空 / 空白 → title_empty', () {
      expect(scheduledTaskValidateTitle(null), scheduledTaskErrorTitleEmpty);
      expect(scheduledTaskValidateTitle(''), scheduledTaskErrorTitleEmpty);
      expect(scheduledTaskValidateTitle('   '), scheduledTaskErrorTitleEmpty);
      expect(
        scheduledTaskValidateTitle('\n\t '),
        scheduledTaskErrorTitleEmpty,
      );
    });

    test('50 码点通过；51 码点 → title_too_long', () {
      final ok = '字' * 50;
      final tooLong = '字' * 51;
      expect(scheduledTaskValidateTitle(ok), isNull);
      expect(
        scheduledTaskValidateTitle(tooLong),
        scheduledTaskErrorTitleTooLong,
      );
      // 码点口径不是 UTF-16 码元：中文 50 字正好 50 码点。
      expect(ok.runes.length, 50);
      expect(tooLong.runes.length, 51);
    });

    test('首尾空白不计入长度', () {
      expect(scheduledTaskValidateTitle('  ${'字' * 50}  '), isNull);
      expect(
        scheduledTaskValidateTitle(' ${'字' * 51} '),
        scheduledTaskErrorTitleTooLong,
      );
    });

    test('常量口径：上限 50 码点、提醒正文上限 200 码点', () {
      expect(scheduledTaskTitleMaxCodePoints, 50);
      expect(scheduledTaskBodyMaxCodePoints, 200);
    });
  });

  group('M5 id 口径', () {
    test('形如 st<毫秒>n<序号>，同毫秒不撞号且序号递增', () {
      final a = scheduledTaskMakeId(1700000000000);
      final b = scheduledTaskMakeId(1700000000000);
      expect(a, startsWith('st1700000000000n'));
      expect(b, startsWith('st1700000000000n'));
      expect(a, isNot(b));
      expect(RegExp(r'^st\d+n\d+$').hasMatch(a), isTrue);

      final seqA = int.parse(a.split('n').last);
      final seqB = int.parse(b.split('n').last);
      expect(seqB, seqA + 1);
    });

    test('newTask 的默认值：新建即生效、从未执行不伪装 0', () {
      final record = ScheduledTaskRecord.newTask(
        title: '提醒我交物业费',
        trigger: _weeklyMonday(),
        nowMs: 1700000000123,
        action: const <String, dynamic>{'title': '交物业费'},
      );
      expect(RegExp(r'^st1700000000123n\d+$').hasMatch(record.id), isTrue);
      expect(record.createdAt, 1700000000123);
      expect(record.updatedAt, 1700000000123);
      expect(record.status, scheduledTaskStatusActive);
      expect(record.isActive, isTrue);
      expect(record.isPaused, isFalse);
      expect(record.lastRunAt, isNull);
      expect(record.lastResult, isNull);
      expect(record.lastError, isNull);
      expect(record.missedCount, 0);
      expect(record.actionKind, scheduledTaskActionRemind);
    });

    test('创建后 id 与 createdAt 不变（toMap / decode / copyWith 都不改）', () {
      final record = _record(id: 'st1700000000000n7');
      expect(record.toMap()['id'], 'st1700000000000n7');
      expect(record.toMap()['createdAt'], 1700000000000);

      final decoded = ScheduledTaskRecord.decode(record.toMap())!;
      expect(decoded.id, 'st1700000000000n7');
      expect(decoded.createdAt, 1700000000000);

      final edited = record.copyWith(
        title: '改过的标题',
        status: scheduledTaskStatusPaused,
        updatedAt: 1800000000000,
      );
      expect(edited.id, 'st1700000000000n7');
      expect(edited.createdAt, 1700000000000);
      expect(edited.updatedAt, 1800000000000);
      expect(edited.title, '改过的标题');
    });
  });

  group('M6 落盘往返', () {
    test('逐字段相等（含 action 内容与执行结果）', () {
      final record = _record(
        lastRunAt: 1700000900000,
        lastResult: scheduledTaskResultFailed,
        lastError: '提醒写盘失败',
        missedCount: 2,
        action: const <String, dynamic>{
          'title': '交物业费',
          'body': '今天是最后一天',
        },
      );
      final decoded = ScheduledTaskRecord.decode(record.toMap());
      expect(decoded, isNotNull);
      final back = decoded!;
      expect(back.id, record.id);
      expect(back.title, record.title);
      expect(back.trigger, record.trigger);
      expect(back.actionKind, record.actionKind);
      expect(back.action, record.action);
      expect(back.status, record.status);
      expect(back.createdAt, record.createdAt);
      expect(back.updatedAt, record.updatedAt);
      expect(back.lastRunAt, record.lastRunAt);
      expect(back.lastResult, record.lastResult);
      expect(back.lastError, record.lastError);
      expect(back.missedCount, record.missedCount);
      // 再来一轮也稳定（往返幂等）。
      expect(ScheduledTaskRecord.decode(back.toMap()), isNotNull);
      expect(back.toMap(), record.toMap());
    });

    test('nextRunAt 不进落盘形状（读侧投影不落盘）', () {
      final map = _record().toMap();
      expect(map.containsKey('nextRunAt'), isFalse);

      // 盘上带着 nextRunAt（旧版本 / 外部写入）→ 解码后也**不写回去**。
      final raw = _record().toMap()..['nextRunAt'] = 1700000100000;
      final decoded = ScheduledTaskRecord.decode(raw)!;
      expect(decoded.toMap().containsKey('nextRunAt'), isFalse);
    });

    test('「从未执行」写显式 null（不伪装 0 / 空串）', () {
      final map = _record().toMap();
      expect(map.containsKey('lastRunAt'), isTrue);
      expect(map['lastRunAt'], isNull);
      expect(map.containsKey('lastResult'), isTrue);
      expect(map['lastResult'], isNull);
      expect(map.containsKey('lastError'), isTrue);
      expect(map['lastError'], isNull);
      expect(map['missedCount'], 0);
    });

    test('toMap 返回的 action 是拷贝（改它不影响记录本身）', () {
      final record = _record();
      final map = record.toMap();
      (map['action'] as Map<String, dynamic>)['title'] = '被外部改了';
      expect(record.action['title'], '交物业费');
    });
  });

  group('M9 已消费水位 consumedThrough（评审 C4：与 updatedAt 拆开）', () {
    test('newTask 的水位 = 创建时刻', () {
      final record = ScheduledTaskRecord.newTask(
        title: '提醒我交物业费',
        trigger: _weeklyMonday(),
        nowMs: 1700000000123,
      );
      expect(record.consumedThrough, 1700000000123);
      expect(record.consumedThroughMs, 1700000000123);
    });

    test('存量记录（consumedThrough 为 null）按回退口径：max(lastRunAt ?? createdAt, updatedAt)',
        () {
      // 从未执行：水位 = updatedAt（updatedAt 恒 ≥ createdAt）。
      expect(
        _record(createdAt: 1000, updatedAt: 3000).consumedThroughMs,
        3000,
      );
      // 上次执行晚于最近更新：水位 = lastRunAt。
      expect(
        _record(
          createdAt: 1000,
          updatedAt: 3000,
          lastRunAt: 5000,
        ).consumedThroughMs,
        5000,
      );
      // 最近更新晚于上次执行：水位 = updatedAt。
      expect(
        _record(
          createdAt: 1000,
          updatedAt: 9000,
          lastRunAt: 5000,
        ).consumedThroughMs,
        9000,
      );
      // 显式水位优先于回退口径。
      expect(
        _record(
          createdAt: 1000,
          updatedAt: 9000,
          lastRunAt: 5000,
          consumedThrough: 2000,
        ).consumedThroughMs,
        2000,
      );
    });

    test('copyWith 改 updatedAt 不抬水位，且把改动前的水位显式落下', () {
      final edited = _record(createdAt: 1000, updatedAt: 1000).copyWith(
        title: '只改标题',
        updatedAt: 9000,
      );
      expect(edited.updatedAt, 9000);
      expect(edited.consumedThrough, 1000);
      expect(edited.consumedThroughMs, 1000);

      // 存量记录（显式水位为 null）：先按回退口径算出 5000，再显式落下。
      final legacy = _record(
        createdAt: 1000,
        updatedAt: 3000,
        lastRunAt: 5000,
      );
      expect(legacy.consumedThrough, isNull);
      final touched = legacy.copyWith(updatedAt: 9000);
      expect(touched.consumedThrough, 5000);
      expect(touched.consumedThroughMs, 5000);
    });

    test('水位只能显式抬；落盘往返不丢', () {
      final record = _record(createdAt: 1000, updatedAt: 1000);
      final ran = record.copyWith(
        lastRunAt: 2000,
        lastResult: scheduledTaskResultSuccess,
        consumedThrough: 2000,
      );
      expect(ran.consumedThroughMs, 2000);
      // 只动执行结果、不动水位：水位保持 2000，不被 lastRunAt 带着走。
      expect(
        ran.copyWith(lastResult: scheduledTaskResultFailed).consumedThroughMs,
        2000,
      );

      final decoded = ScheduledTaskRecord.decode(ran.toMap())!;
      expect(decoded.consumedThrough, 2000);
      expect(decoded.toMap(), ran.toMap());
      expect(ran.toMap()['consumedThrough'], 2000);
    });
  });

  group('M7 解码分态', () {
    Map<String, dynamic> valid() => _record().toMap();

    test('合法形状 → 可解码', () {
      expect(ScheduledTaskRecord.decode(valid()), isNotNull);
    });

    test('结构与身份字段不合法 → null（损坏）', () {
      expect(ScheduledTaskRecord.decode(null), isNull);
      expect(ScheduledTaskRecord.decode('任务'), isNull);
      expect(ScheduledTaskRecord.decode(<String, dynamic>{}), isNull);

      for (final broken in <Map<String, dynamic>>[
        valid()..['id'] = '',
        valid()..['id'] = 7,
        valid()..['title'] = '',
        valid()..['title'] = 7,
        valid()..['actionKind'] = '',
        valid()..['actionKind'] = 7,
        valid()..['action'] = 'not-a-map',
        valid()..['status'] = 'archived',
        valid()..['status'] = null,
        valid()..['trigger'] = 'weekly',
      ]) {
        expect(
          ScheduledTaskRecord.decode(broken),
          isNull,
          reason: '应判损坏：$broken',
        );
      }
    });

    test('触发规则「有值但不合法」→ null（与缺口区分）', () {
      for (final broken in <Map<String, dynamic>>[
        // 集外重复档（宽容归一才收成 none；落盘解码算损坏）。
        valid()..['trigger'] = <String, dynamic>{'repeat': 'hourly', 'time': '09:00'},
        // 时刻是宽容形 / 越界。
        valid()..['trigger'] = <String, dynamic>{'repeat': 'daily', 'time': '9:00'},
        valid()..['trigger'] = <String, dynamic>{'repeat': 'daily', 'time': '24:00'},
        // 星期越界（weekly 才有这个字段）。
        valid()..['trigger'] = <String, dynamic>{
          'repeat': 'weekly',
          'time': '09:00',
          'weekday': 8,
        },
        valid()..['trigger'] = <String, dynamic>{
          'repeat': 'weekly',
          'time': '09:00',
          'weekday': '1',
        },
        // 月份 / 日号越界。
        valid()..['trigger'] = <String, dynamic>{
          'repeat': 'yearly',
          'time': '09:00',
          'month': 13,
          'dayOfMonth': 1,
        },
        valid()..['trigger'] = <String, dynamic>{
          'repeat': 'monthly',
          'time': '09:00',
          'dayOfMonth': 32,
        },
      ]) {
        expect(
          ScheduledTaskRecord.decode(broken),
          isNull,
          reason: '应判损坏：${broken['trigger']}',
        );
      }
    });

    test('缺口不是损坏（weekly 缺 weekday 可解码、缺口照旧保留）', () {
      final raw = valid()
        ..['trigger'] = <String, dynamic>{
          'repeat': 'weekly',
          'time': '09:00',
        };
      final decoded = ScheduledTaskRecord.decode(raw);
      expect(decoded, isNotNull);
      final task = decoded!;
      expect(task.trigger.weekday, isNull);
      expect(task.trigger.missingFields, <String>[scheduledTaskGapWeekday]);
      expect(task.trigger.errorCode, scheduledTaskErrorWeekdayRequired);
    });

    test('跨字段不真实（2 月 30 日）保留数据、读侧报不合法', () {
      final raw = valid()
        ..['trigger'] = <String, dynamic>{
          'repeat': 'yearly',
          'time': '09:00',
          'month': 2,
          'dayOfMonth': 30,
        };
      final decoded = ScheduledTaskRecord.decode(raw);
      expect(decoded, isNotNull);
      expect(
        decoded!.trigger.errorCode,
        scheduledTaskErrorDayOfMonthInvalid,
      );
    });

    test('时间戳 / 计数 / 结果读不出来按「没有」收敛', () {
      final raw = valid()
        ..['createdAt'] = 'x'
        ..['updatedAt'] = null
        ..['lastRunAt'] = 'x'
        ..['lastResult'] = 'weird'
        ..['lastError'] = ''
        ..['missedCount'] = -3;
      final decoded = ScheduledTaskRecord.decode(raw)!;
      expect(decoded.createdAt, 0);
      expect(decoded.updatedAt, 0);
      expect(decoded.lastRunAt, isNull);
      expect(decoded.lastResult, isNull);
      expect(decoded.lastError, isNull);
      expect(decoded.missedCount, 0);
    });

    test('action 缺失收敛为空 Map（内容形状归命令层校验）', () {
      final raw = valid()..remove('action');
      final decoded = ScheduledTaskRecord.decode(raw)!;
      expect(decoded.action, isEmpty);
    });
  });

  group('M8 状态与动作闭集', () {
    test('状态两档；新建默认 active', () {
      expect(scheduledTaskStatuses, <String>['active', 'paused']);
      expect(_record().isActive, isTrue);
      expect(_record().isPaused, isFalse);
      expect(_record(status: scheduledTaskStatusPaused).isPaused, isTrue);
      expect(_record(status: scheduledTaskStatusPaused).isActive, isFalse);
    });

    test('三种动作 + 集外标「不支持」', () {
      expect(scheduledTaskActionKinds, <String>[
        'remind',
        'create_todo',
        'create_schedule',
      ]);
      for (final kind in scheduledTaskActionKinds) {
        expect(_record(actionKind: kind).isActionSupported, isTrue);
      }
      expect(_record(actionKind: 'send_email').isActionSupported, isFalse);
    });

    test('copyWith：可空字段不传保持、显式 null 清空', () {
      final record = _record(
        lastRunAt: 1700000900000,
        lastResult: scheduledTaskResultSuccess,
        lastError: null,
      );
      final kept = record.copyWith(title: '只改标题');
      expect(kept.lastRunAt, 1700000900000);
      expect(kept.lastResult, scheduledTaskResultSuccess);

      final cleared = record.copyWith(
        lastRunAt: null,
        lastResult: null,
        lastError: null,
      );
      expect(cleared.lastRunAt, isNull);
      expect(cleared.lastResult, isNull);
      expect(cleared.lastError, isNull);

      final failed = record.copyWith(
        lastResult: scheduledTaskResultFailed,
        lastError: '提醒写盘失败',
      );
      expect(failed.lastResult, scheduledTaskResultFailed);
      expect(failed.lastError, '提醒写盘失败');
      expect(failed.lastRunAt, 1700000900000);
    });
  });
}
