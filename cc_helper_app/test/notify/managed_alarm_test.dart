import 'package:cc_helper_app/notify/habit_reminder.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/reminder_commander.dart';
import 'package:cc_helper_app/notify/schedule_reminder.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reminder_engine_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const habit = Habit(
    id: 'h',
    name: '阅读',
    createdAtLocalDay: '2026-01-01',
    reminderMinute: 480,
  );
  const alarm = {'channel': 'alarm', 'mode': 'atDeadline'};
  const zone = FixedOffsetZone(offsetMinutes: 0);
  const prefs = ReminderGlobalSettings();
  test('每日提醒跨年，已打卡直接排明天，通知受阻也会续排', () async {
    final session = engineSession(MemoryRawStore());
    final bridge = FakeTodoAlarmGateway();
    final store = session.service.habitsStore;
    await store.mutate(
      (h, c) => (
        habits: [habit],
        checkins: [
          const CheckIn(habitId: 'h', dateKey: '2026-12-31', updatedAt: 1),
        ],
      ),
    );
    await syncHabitReminders(
      store,
      bridge: bridge,
      clock: () => DateTime(2026, 12, 31, 7),
    );
    expect(bridge.lastPayload?.dateKey, '2027-01-01');
    for (var day = 1; day <= 4; day++) {
      final deps = TodoAlarmDeps(
        session: session,
        zone: zone,
        settings: () => prefs,
        bridge: bridge,
        publisher: FakeTodoReminderPublisher(allowed: false),
        now: () => DateTime(2027, 1, day, 8),
      );
      final result = await runHabitReminderAlarm(bridge.lastPayload!, deps);
      expect(result['ok'], false);
      expect(
        bridge.scheduled.last.atMs,
        DateTime(2027, 1, day + 1, 8).millisecondsSinceEpoch,
      );
    }
    bridge.scheduleSucceeds = false;
    expect(await syncHabitReminders(store, bridge: bridge), isFalse);
    expect(bridge.cancelled, isEmpty);
    await store.mutate((h, c) => (habits: <Habit>[], checkins: <CheckIn>[]));
    await syncHabitReminders(store, bridge: bridge);
    expect(bridge.cancelled, contains(todoAlarmRequestCode('habit:h')));
  });
  test('每天七点闹钟响一次，前台未打开时继续排次日。改通知或关闭时替换原闹钟', () async {
    final session = engineSession(MemoryRawStore());
    final bridge = FakeTodoAlarmGateway();
    final publisher = FakeTodoReminderPublisher();
    var now = DateTime.utc(2026, 12, 31, 6);
    final deps = TodoAlarmDeps(
      session: session,
      zone: zone,
      settings: () => prefs,
      bridge: bridge,
      publisher: publisher,
      now: () => now,
    );
    Future<void> update(Map<String, dynamic> reminder, int rev) async {
      await session.service.scheduleStore.mutate(
        (_) => [
          ScheduleEvent(
            id: 's',
            title: '阅读',
            startDate: '2026-12-31',
            startTime: '07:00',
            repeat: 'daily',
            reminder: reminder,
            createdAt: 1,
            updatedAt: rev,
          ),
        ],
      );
      await const ScheduleReminderSync().syncAll(
        session: session,
        zone: zone,
        settings: () => prefs,
        bridge: bridge,
        nowMs: deps.nowMs,
      );
    }

    await update(alarm, 1);
    final first = TodoAlarmPayload.tryDecode(bridge.lastPayload!.encode())!;
    expect(first.ringing, isTrue);
    expect(
      bridge.scheduled.last.atMs,
      DateTime.utc(2026, 12, 31, 7).millisecondsSinceEpoch,
    );
    now = DateTime.utc(2026, 12, 31, 7, 0, 4);
    expect(
      (await runTodoAlarmDispatch(first, deps: deps))['verdict'],
      'claimAndPublish',
    );
    expect(
      bridge.scheduled.last.atMs,
      DateTime.utc(2027, 1, 1, 7).millisecondsSinceEpoch,
    );
    await runTodoAlarmDispatch(first, deps: deps);
    expect(publisher.published.single.ringing, isTrue);
    await update({'mode': 'atDeadline', 'channel': 'notification'}, 3);
    expect(bridge.lastPayload!.ringing, isFalse);
    expect(bridge.lastPayload!.todoId, first.todoId);
    await update({'mode': 'off'}, 4);
    expect(bridge.cancelled, contains(todoAlarmRequestCode(first.todoId!)));
    await runTodoAlarmDispatch(first, deps: deps);
    expect(publisher.published, hasLength(1));
  });
  test('待办闹钟到点只走一次响铃发布', () async {
    final session = engineSession(MemoryRawStore());
    final bridge = FakeTodoAlarmGateway();
    final publisher = FakeTodoReminderPublisher();
    var now = DateTime.utc(2030, 6, 20, 6);
    final deps = TodoAlarmDeps(
      session: session,
      zone: zone,
      settings: () => prefs,
      bridge: bridge,
      publisher: publisher,
      now: () => now,
    );
    await seedTask(
      session.service.todoStore,
      id: 't',
      dueTime: '07:00',
      reminder: alarm,
    );
    await ReminderCommander(deps).syncAll();
    final trigger = bridge.lastPayload!;
    expect(trigger.ringing, isTrue);
    now = DateTime.utc(2030, 6, 20, 7, 0, 3);
    await runTodoAlarmDispatch(trigger, deps: deps);
    await runTodoAlarmDispatch(trigger, deps: deps);
    expect(publisher.published.single.ringing, isTrue);
  });
}
