import 'dart:io';

import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

// Run twice with the same unique CC_RUN in the widgettest package.
// The second process must find the actual writes of the first.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox());
  const id = String.fromEnvironment('CC_RUN');
  final base = await getTemporaryDirectory();
  if (!RegExp(r'^[a-zA-Z0-9]+$').hasMatch(id) ||
      !base.path.contains('/com.cchelper.app.widgettest/')) {
    throw StateError('Isolated test package and run ID required');
  }
  final dir = Directory('${base.path}/storage-check-$id');
  final first = !await dir.exists();
  if (first) await dir.create();
  final timer = Stopwatch()..start();
  void check(bool ok, String label) {
    if (!ok) throw StateError(label);
  }

  try {
    final store = FileRawStore(dir);
    final queue = SerialWriteQueue();
    final service = StorageService(
      rawStore: store,
      queue: queue,
      todoStore: TodoStore(rawStore: store, queue: queue),
    );
    final session = StorageSession(service);
    check((await session.load()).writable, 'load');
    final api = buildPersistedToolServices(session: session);
    final today = todayIso();
    if (first) {
      await api.ledger.add(
        LedgerRecord(
          id: '',
          amountCents: 1235,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: today,
        ),
      );
      await api.expiry.add(
        const ExpiryRecord(
          id: '',
          name: '测试牛奶',
          categoryId: 'qa',
          categoryName: '食物',
          directExpiryDate: '2030-01-02',
        ),
      );
      await api.weight.add(WeightEntry(id: '', grams: 67500, dateKey: today));
      await api.sleep!.add(
        SleepEntry(
          id: '',
          dateKey: today,
          bedtime: '23:30',
          wakeTime: '07:30',
          minutes: 480,
        ),
      );
      final t = await api.todo.add(
        TodoRecord(id: '', title: '测试取件', dueDate: today, dueTime: '18:30'),
      );
      check(await api.todo.complete(t.id) == null, 'unexpected repeated task');
      check(
        (await api.notesCommands!.add(body: '仓库验收', tags: ['验收'])).ok,
        'note',
      );
      check((await api.habitsCommands!.create(name: '读书')).ok, 'habit');
      final habit = (await service.habitsStore.loadState()).habits.single;
      check((await api.habitsCommands!.checkIn(habit.id)).ok, 'checkin');
      await api.habitsCommands!.checkIn(habit.id);
      check(
        (await api.scheduleCommands!.add(
          title: '周会',
          startDate: today,
          startTime: '09:00',
          endTime: '10:00',
          repeat: 'weekly',
        )).ok,
        'schedule',
      );
    }
    final bill = (await api.ledger.list()).single;
    check(
      bill.amountCents == 1235 &&
          bill.categoryId == 'food' &&
          bill.direction == LedgerDirection.out,
      'ledger',
    );
    check(
      (await api.expiry.list(keyword: '测试牛奶')).single.directExpiryDate ==
          '2030-01-02',
      'expiry',
    );
    check(
      (await api.weight.list(dateKey: today)).single.grams == 67500,
      'weight',
    );
    check(
      (await api.sleep!.list(dateKey: today)).single.minutes == 480,
      'sleep',
    );
    final todo = (await api.todo.list()).single;
    check(
      todo.completedAt != null &&
          todo.title == '测试取件' &&
          todo.dueTime == '18:30',
      'todo',
    );
    check(
      (await service.notesStore.loadState()).notes.single.body == '仓库验收',
      'note',
    );
    final habits = await service.habitsStore.loadState();
    check(habits.checkins.single.habitId == habits.habits.single.id, 'habit');
    final event = (await service.scheduleStore.loadState()).events.single;
    check(
      event.repeat == 'weekly' &&
          event.startTime == '09:00' &&
          event.title == '周会',
      'schedule',
    );
    debugPrint(
      'CC_DISK ${first ? "write" : "reload"} PASS 8 modules ${timer.elapsedMilliseconds}ms',
    );
  } catch (e, stack) {
    debugPrint('CC_DISK FAIL $e ${stack.toString().split("\n").take(3)}');
  }
}
