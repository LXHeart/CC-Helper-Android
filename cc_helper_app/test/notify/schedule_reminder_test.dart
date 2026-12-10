// ============================================================================
// test/notify/schedule_reminder_test.dart —— 日程提醒规划 + 排程（P1-1）
// ----------------------------------------------------------------------------
//
// · planScheduleReminder 映射（复用待办五模式规划器，同一口径）：
// 默认开始时刻准点 / 提前 1 小时 / DND 顺延 / 过点不排 / 重复取下一场 /
// 全天事件隐含截止 23:59 / off 与 null 不排；
// · ScheduleReminderSync.syncAll：排上的场次调桥 schedule（载荷
// `schedule:<id>`），过期场次撤闹钟，单场失败不阻断其他场。
//
// 一切经 [FixedOffsetZone]（UTC+8，无 DST）→ 期望值都是确定的墙钟。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/schedule_reminder.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart'
    show todoAlarmRequestCode;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import 'reminder_engine_fakes.dart';

/// UTC+8 固定偏移（无 DST）。
const FixedOffsetZone zone = FixedOffsetZone(offsetMinutes: 8 * 60);

/// 本地墙钟 → epoch（UTC+8）。
int local(int y, int m, int d, int hh, int mm, [int ss = 0, int ms = 0]) {
  final utc = DateTime.utc(y, m, d, hh, mm, ss, ms);
  return utc.millisecondsSinceEpoch - 8 * 60 * 60000;
}

/// 无免打扰的全局设置。
const ReminderGlobalSettings noDnd = ReminderGlobalSettings(dndEnabled: false);

/// 免打扰 22:00–08:00（产品默认窗）。
const ReminderGlobalSettings dndOn = ReminderGlobalSettings(dndEnabled: true);

ScheduleEvent _event({
  String id = 's1',
  String title = '开会',
  String startDate = '2026-11-27',
  String? startTime = '15:00',
  String? repeat,
  Map<String, dynamic>? reminder,
  int updatedAt = 100,
}) => ScheduleEvent(
  id: id,
  title: title,
  startDate: startDate,
  startTime: startTime,
  repeat: repeat,
  reminder: reminder,
  createdAt: 1,
  updatedAt: updatedAt,
);

ReminderPlan _plan(
  ScheduleEvent event, {
  ReminderGlobalSettings settings = noDnd,
  required int nowMs,
}) => planScheduleReminder(
  event: event,
  settings: settings,
  zone: zone,
  nowMs: nowMs,
);

void main() {
  group('planScheduleReminder 映射（复用五模式规划器）', () {
    test('默认 atDeadline → 开始时刻准点', () {
      final plan = _plan(
        _event(reminder: <String, dynamic>{'mode': 'atDeadline'}),
        nowMs: local(2026, 11, 26, 9, 0),
      );
      expect(plan.state, 'scheduled');
      expect(plan.basePointEpoch, local(2026, 11, 27, 15, 0));
    });

    test('提前 1 小时 → 14:00', () {
      final plan = _plan(
        _event(reminder: <String, dynamic>{'mode': 'offset', 'offset': '1h'}),
        nowMs: local(2026, 11, 26, 9, 0),
      );
      expect(plan.state, 'scheduled');
      expect(plan.basePointEpoch, local(2026, 11, 27, 14, 0));
    });

    test('基础点落 DND 窗 → 顺延到窗后 08:05', () {
      final plan = _plan(
        _event(
          startDate: '2026-11-26',
          startTime: '23:00',
          reminder: <String, dynamic>{'mode': 'atDeadline'},
        ),
        settings: dndOn,
        nowMs: local(2026, 11, 26, 9, 0),
      );
      expect(plan.state, 'deferred');
      expect(plan.deferredToEpoch, local(2026, 11, 27, 8, 5));
    });

    test('过期的单场 → 不排（none：下一场不存在，不追发）', () {
      final plan = _plan(
        _event(
          startDate: '2026-11-25',
          startTime: '15:00',
          reminder: <String, dynamic>{'mode': 'atDeadline'},
        ),
        nowMs: local(2026, 11, 26, 9, 0),
      );
      expect(plan.state, 'none');
      expect(plan.basePointEpoch, isNull);
    });

    test('重复事件 → 只规划下一场（今天这场，时刻未过）', () {
      final plan = _plan(
        _event(
          startDate: '2026-11-20',
          startTime: '07:00',
          repeat: 'daily',
          reminder: <String, dynamic>{'mode': 'atDeadline'},
        ),
        nowMs: local(2026, 11, 26, 6, 0),
      );
      expect(plan.state, 'scheduled');
      expect(plan.basePointEpoch, local(2026, 11, 26, 7, 0));
    });

    test('重复事件今天这场已过点 → unplanned（不跳到明天；下次同步再排）', () {
      // ⚠️ 「下一场」含今天：每天 07:00 的事件在当天 09:00 时，下一场仍是
      //   今天 07:00（已过点）→ 五模式判 unplanned，不提前排明天 07:00；
      //   明天 07:00 的排程由启动 / 回前台 / 周期扫描的下次同步建立。
      final plan = _plan(
        _event(
          startDate: '2026-11-20',
          startTime: '07:00',
          repeat: 'daily',
          reminder: <String, dynamic>{'mode': 'atDeadline'},
        ),
        nowMs: local(2026, 11, 26, 9, 0),
      );
      expect(plan.state, 'unplanned');
      // ⚠️ unplanned 仍保留已过的基础点（ReminderPlan 纪律：只有 none /
      //   挂起态的 basePoint 可为 null；过点态的 basePoint 是已过那一点）。
      expect(plan.basePointEpoch, local(2026, 11, 26, 7, 0));
    });

    test('全天事件 → 隐含截止当天 23:59', () {
      final plan = _plan(
        _event(
          startDate: '2026-11-27',
          startTime: null,
          reminder: <String, dynamic>{'mode': 'atDeadline'},
        ),
        nowMs: local(2026, 11, 26, 9, 0),
      );
      expect(plan.state, 'scheduled');
      expect(plan.basePointEpoch, local(2026, 11, 27, 23, 59));
    });

    test('off / 未配置 → none，不排', () {
      final off = _plan(
        _event(reminder: <String, dynamic>{'mode': 'off'}),
        nowMs: local(2026, 11, 26, 9, 0),
      );
      expect(off.state, 'none');
      final unconfigured = _plan(
        _event(reminder: null),
        nowMs: local(2026, 11, 26, 9, 0),
      );
      expect(unconfigured.state, 'none');
    });
  });

  group('ScheduleReminderSync.syncAll', () {
    test('排上未来场次（载荷 schedule:<id>），过期场次撤闹钟', () async {
      setDB(null);
      final store = FakeRawStore();
      final queue = SerialWriteQueue();
      final service = StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      );
      final session = StorageSession(service);
      await session.load();
      await service.scheduleStore.mutate((List<ScheduleEvent> events) {
        return <ScheduleEvent>[
          ...events,
          _event(
            id: 's-future',
            startDate: '2026-11-27',
            startTime: '15:00',
            reminder: <String, dynamic>{'mode': 'atDeadline'},
          ),
          _event(
            id: 's-past',
            startDate: '2026-11-25',
            startTime: '15:00',
            reminder: <String, dynamic>{'mode': 'atDeadline'},
          ),
        ];
      });
      final bridge = FakeTodoAlarmGateway();
      const sync = ScheduleReminderSync();
      final scheduled = await sync.syncAll(
        session: session,
        zone: zone,
        settings: () => noDnd,
        bridge: bridge,
        nowMs: () => local(2026, 11, 26, 9, 0),
      );
      expect(scheduled, 1);
      expect(bridge.scheduled, hasLength(1));
      expect(bridge.scheduled.first.payload.todoId, 'schedule:s-future');
      expect(bridge.scheduled.first.atMs, local(2026, 11, 27, 15, 0));
      expect(bridge.scheduled.first.payload.deadlineRevision, 100);
      // 过期场次 → 撤闹钟（按 requestCode 记）。
      expect(
        bridge.cancelled,
        contains(todoAlarmRequestCode('schedule:s-past')),
      );
    });
  });
}
