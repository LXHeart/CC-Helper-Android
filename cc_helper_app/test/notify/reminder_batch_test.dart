import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/notify/recovery_reconciler.dart';
import 'package:cc_helper_app/notify/reminder_commander.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/schedule_reminder.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'reminder_engine_fakes.dart';

class _Counts extends MemoryRawStore {
  int reads = 0;
  @override
  Future<RawRead> read(String key) {
    if (key == TodoStore.todoKey || key == ScheduleStore.scheduleKey) reads++;
    return super.read(key);
  }
}

const _zone = FixedOffsetZone(offsetMinutes: 0);
ReminderGlobalSettings _settings() =>
    const ReminderGlobalSettings(dndEnabled: false);
DateTime _now() => DateTime.utc(2030, 6, 19, 12);
TodoAlarmDeps _deps(RawStore raw) => TodoAlarmDeps(
  session: StorageSession(
    StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw),
    ),
  ),
  bridge: FakeTodoAlarmGateway(),
  publisher: FakeTodoReminderPublisher(),
  zone: _zone,
  settings: _settings,
  now: _now,
);

Future<String> _seed(int n) async {
  final deps = _deps(MemoryRawStore());
  final store = deps.session.service.todoStore;
  await seedTask(
    store,
    id: 't0',
    dueTime: '14:00',
    reminder: {'mode': 'atDeadline'},
  );
  await ReminderCommander(deps).syncAll();
  final task = (await store.loadState()).tasks.single;
  return jsonEncode({
    ...TodoStore.emptyEnvelope(),
    'tasks': [
      for (var i = 0; i < n; i++) {...task, 'id': 't$i'},
    ],
  });
}

void main() {
  late DebugPrintCallback report;
  setUp(() {
    report = debugPrint;
    debugPrint = (message, {wrapWidth}) {};
  });
  tearDown(() => debugPrint = report);

  for (final n in [100, 500, 2000]) {
    test('日程 $n 场只加载一次正文', () async {
      final raw = _Counts();
      final bridge = FakeTodoAlarmGateway();
      raw.seed(
        ScheduleStore.scheduleKey,
        jsonEncode({
          ...ScheduleStore.emptyEnvelope(),
          'events': [
            for (var i = 0; i < n; i++)
              {
                'id': 'e$i',
                'title': '测试',
                'startDate': '2030-06-20',
                'startTime': '15:00',
                'reminder': {'mode': 'atDeadline'},
                'createdAt': 1,
                'updatedAt': 2,
              },
          ],
        }),
      );
      final watch = Stopwatch()..start();
      final count = await const ScheduleReminderSync().syncAll(
        session: engineSession(raw),
        zone: _zone,
        settings: _settings,
        bridge: bridge,
        nowMs: () => _now().millisecondsSinceEpoch,
      );
      report(
        'schedule n=$n reads=${raw.reads} scheduled=$count ms=${watch.elapsedMilliseconds}',
      );
      expect(count, n);
      expect(bridge.scheduled.length, n);
      expect(raw.reads, 1);
    });
  }
  for (final n in [10, 100, 1000]) {
    test('单改 $n 条中最后一条', () async {
      final raw = _Counts()..seed(TodoStore.todoKey, await _seed(n));
      final deps = _deps(raw);
      final store = deps.session.service.todoStore;
      Set<String>? ids;
      store.onChanged = () => ids = store.changedTaskIds;
      final watch = Stopwatch()..start();
      await store.mutate((tasks) {
        tasks.last['title'] = '改名';
        return tasks;
      });
      expect(ids, {'t${n - 1}'});
      final entries = await ReminderCommander(deps).syncAll(onlyIds: ids);
      report(
        'edit n=$n reads=${raw.reads} tasks=${entries.length} ms=${watch.elapsedMilliseconds}',
      );
      expect(entries.single.todoId, 't${n - 1}');
      expect((deps.bridge as FakeTodoAlarmGateway).scheduled, isEmpty);
      expect(raw.reads, 2);
    });
  }
  for (final n in [100, 1000, 10000]) {
    test('恢复 $n 条的单次与批量正文读取', () async {
      final value = await _seed(n);
      for (final single in [true, false]) {
        final raw = _Counts()..seed(TodoStore.todoKey, value);
        final deps = _deps(raw);
        final watch = Stopwatch()..start();
        final result = await RecoveryReconciler(deps: deps)
            .reconcile(source: 'boot', todoId: single ? 't${n - 1}' : null);
        report(
          'recover n=$n single=$single reads=${raw.reads} count=${result.entries.length} ms=${watch.elapsedMilliseconds}',
        );
        expect(result.entries.length, single ? 1 : n);
        expect(
          (deps.bridge as FakeTodoAlarmGateway).scheduled.length,
          single ? 1 : n,
        );
        expect(raw.reads, 1);
      }
    });
  }
  test('旧库首次对账补版本，另一实例同长度改期后旧回调无效', () async {
    final dir = await Directory.systemTemp.createTemp('reminder_batch');
    addTearDown(() => dir.delete(recursive: true));
    final raw = FileRawStore(dir);
    final data = await _seed(5);
    await raw.fileFor(TodoStore.todoKey).writeAsString(data);
    final deps = _deps(raw);
    final commander = ReminderCommander(deps);
    final old = await commander.readSnapshot();
    expect(identical(old, await commander.readSnapshot()), isTrue);
    final other = TodoStore(rawStore: FileRawStore(dir));
    await other.mutate((tasks) {
      tasks.last['dueTime'] = '16:00';
      tasks.last['deadlineRevision'] = 2;
      return tasks;
    });
    expect((await commander.syncTask(old.tasks.last)).reason, 'staleTask');
    expect((deps.bridge as FakeTodoAlarmGateway).scheduled, isEmpty);
  });
}
