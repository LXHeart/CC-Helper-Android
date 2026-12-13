import 'dart:async';
import 'dart:io';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/daily_plan_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/maintenance_gate.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

class _UnavailableTransactionStore extends FakeRawStore {
  bool unavailable = false;

  @override
  Future<T> transaction<T>(Future<T> Function() action) {
    if (unavailable) throw RawStoreTransactionException('lockTimeout');
    return super.transaction(action);
  }
}

class _PausedFileStore extends FileRawStore {
  _PausedFileStore(super.directory);

  String? pauseWrite;
  String? pauseRemove;
  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<bool> write(String key, Object value) async {
    if (key == pauseWrite) {
      pauseWrite = null;
      entered.complete();
      await release.future;
    }
    return super.write(key, value);
  }

  @override
  Future<bool> remove(String key) async {
    if (key == pauseRemove) {
      pauseRemove = null;
      entered.complete();
      await release.future;
    }
    return super.remove(key);
  }
}

StorageService _service(RawStore raw) {
  final queue = SerialWriteQueue();
  return StorageService(
    rawStore: raw,
    todoStore: TodoStore(rawStore: raw, queue: queue),
    queue: queue,
  );
}

void main() {
  late Directory directory;

  setUp(() async {
    setDB(null);
    directory = await Directory.systemTemp.createTemp('cc-clear-cross-engine-');
  });
  tearDown(() async {
    await directory.delete(recursive: true);
    setDB(null);
  });

  test('清空未取得事务锁时保留数据、解除维护门并允许重试', () async {
    final raw = _UnavailableTransactionStore();
    final service = _service(raw);
    await service.load();
    raw.seed(StorageKeys.habits, 'existing-data');
    raw.unavailable = true;
    final result = await service.clearAll();
    expect(result.ok, isFalse);
    expect(result.status, 'busy');
    expect(service.gate.isOpen, isTrue);
    expect(raw.disk[StorageKeys.habits], 'existing-data');
    expect(raw.has(StorageKeys.clearUndo), isFalse);
    raw.unavailable = false;
    expect((await service.clearAll()).ok, isTrue);
    expect(raw.has(StorageKeys.habits), isFalse);
  });

  test('未完成的清空 journal 阻止已有后台实例继续写待办或习惯', () async {
    final raw = FakeRawStore();
    final service = _service(raw);
    await service.load();
    raw.seed(StorageKeys.clearUndo, 'pending-clear');
    var calls = 0;
    final todo = await service.todoStore.mutate((tasks) {
      calls++;
      return tasks;
    });
    final habit = await service.habitsStore.mutate((habits, checkins) {
      calls++;
      return (habits: habits, checkins: checkins);
    });
    expect(todo['reason'], 'busy');
    expect(habit['reason'], 'busy');
    expect(calls, 0);
    expect(raw.has(StorageKeys.todo), isFalse);
    expect(raw.has(StorageKeys.habits), isFalse);
    expect(raw.disk[StorageKeys.clearUndo], 'pending-clear');
  });

  // ⚠️ **PA-2A 步骤 4（P1-A）**：草稿写入口与待办 / 习惯同一条纪律 ——
  //   清空 journal 在途（另一引擎清到一半）→ **不许继续写**（否则清空提交后
  //   草稿「复活」，而草稿含当日计划事实）。
  test('未完成的清空 journal 阻止已有后台实例继续写每日规划草稿（PA-2A）', () async {
    final raw = FakeRawStore();
    final service = _service(raw);
    await service.load();
    raw.seed(StorageKeys.clearUndo, 'pending-clear');
    var calls = 0;
    final draft = await service.dailyPlanStore.mutate((current) {
      calls++;
      return current.copyWith(
        recommended: <DailyPlanItem>[
          const DailyPlanItem(id: 't1', title: '交周报'),
        ],
      );
    });
    expect(draft.reason, 'busy');
    expect(draft.written, isFalse);
    expect(calls, 0, reason: 'fn 根本没被调用');
    expect(raw.has(StorageKeys.dailyPlan), isFalse);
    expect(raw.disk[StorageKeys.clearUndo], 'pending-clear');
  });

  for (final clearAll in <bool>[false, true]) {
    test('${clearAll ? '清空全部' : '清空习惯'}等待另一引擎在途打卡，成功后数据不复活', () async {
      final writer = _PausedFileStore(directory);
      final background = HabitsStore(rawStore: writer);
      expect(
        (await background.mutate(
          (habits, checkins) => (
            habits: <Habit>[
              const Habit(
                id: 'h1',
                name: '读书',
                createdAtLocalDay: '2026-12-01',
              ),
            ],
            checkins: checkins,
          ),
        ))['ok'],
        isTrue,
      );
      final foreground = _service(FileRawStore(directory));
      await foreground.load();
      writer.pauseWrite = StorageKeys.habits;
      final writing = background.mutate(
        (habits, checkins) => (
          habits: habits,
          checkins: <CheckIn>[
            ...checkins,
            const CheckIn(habitId: 'h1', dateKey: '2026-12-06', updatedAt: 1),
          ],
        ),
      );
      await writer.entered.future;
      var completed = false;
      final clearing =
          (clearAll ? foreground.clearAll() : foreground.clearHabits()).then((
            result,
          ) {
            completed = true;
            return result;
          });
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final completedWhileWriting = completed;
      writer.release.complete();
      expect((await writing)['ok'], isTrue);
      expect((await clearing).ok, isTrue);
      expect(completedWhileWriting, isFalse, reason: '清空不能在另一引擎读改写尚未提交时宣称成功');
      expect((await foreground.habitsStore.loadState()).habits, isEmpty);
      expect((await foreground.habitsStore.loadState()).checkins, isEmpty);
    });
  }

  test('新引擎启动等待正在提交的清空，不把活跃 journal 当崩溃残留恢复', () async {
    final writer = _PausedFileStore(directory);
    final foreground = _service(writer);
    await foreground.load();
    expect(
      (await foreground.habitsStore.mutate(
        (habits, checkins) => (
          habits: <Habit>[
            const Habit(id: 'h1', name: '读书', createdAtLocalDay: '2026-12-01'),
          ],
          checkins: checkins,
        ),
      ))['ok'],
      isTrue,
    );
    writer.pauseRemove = StorageKeys.main;
    final clearing = foreground.clearAll();
    await writer.entered.future;
    final background = _service(FileRawStore(directory));
    var loaded = false;
    final loading = background.load().then((result) {
      loaded = true;
      return result;
    });
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final loadedDuringClear = loaded;
    writer.release.complete();
    expect((await clearing).ok, isTrue);
    expect((await loading).loadError, isFalse);
    expect(loadedDuringClear, isFalse);
    expect(background.lastRecovery, isNull, reason: '活跃清空完成后 journal 已提交，无需恢复');
    expect((await background.habitsStore.loadState()).habits, isEmpty);
  });

  // ── PA-2A 步骤 4（P1-A）：草稿键在**真实文件后端**上的清空归属 ────────────

  test('真实文件后端：清空全部后草稿键文件被删（键枚举证明缺席）', () async {
    final service = _service(FileRawStore(directory));
    await service.load();
    final written = await service.dailyPlanStore.mutate(
      (current) => current.copyWith(
        recommended: <DailyPlanItem>[
          const DailyPlanItem(id: 't1', title: '交周报'),
        ],
      ),
    );
    expect(written.written, isTrue);
    expect(
      (await FileRawStore(directory).read(StorageKeys.dailyPlan)).state,
      RawReadState.present,
      reason: '前置：草稿键文件确实在盘上',
    );

    expect((await service.clearAll()).ok, isTrue);

    expect(
      (await FileRawStore(directory).read(StorageKeys.dailyPlan)).state,
      RawReadState.absent,
      reason: '**清空全部后草稿键文件不在了**',
    );
    expect((await service.dailyPlanStore.load()).state, 'empty');
  });

  test('清空全部等待另一引擎在途写草稿，成功后草稿不复活（PA-2A）', () async {
    final writer = _PausedFileStore(directory);
    final background = DailyPlanStore(
      rawStore: writer,
      queue: SerialWriteQueue(),
      gate: MaintenanceGate(),
    );
    expect(
      (await background.mutate(
        (current) => current.copyWith(
          recommended: <DailyPlanItem>[
            const DailyPlanItem(id: 't1', title: '第一版'),
          ],
        ),
      )).written,
      isTrue,
    );
    final foreground = _service(FileRawStore(directory));
    await foreground.load();
    writer.pauseWrite = StorageKeys.dailyPlan;
    final writing = background.mutate(
      (current) => current.copyWith(
        recommended: <DailyPlanItem>[
          const DailyPlanItem(id: 't2', title: '第二版'),
        ],
      ),
    );
    await writer.entered.future;
    var completed = false;
    final clearing = foreground.clearAll().then((result) {
      completed = true;
      return result;
    });
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final completedWhileWriting = completed;
    writer.release.complete();
    expect((await writing).ok, isTrue);
    expect((await clearing).ok, isTrue);
    expect(completedWhileWriting, isFalse, reason: '清空不能在另一引擎读改写尚未提交时宣称成功');
    expect(
      (await FileRawStore(directory).read(StorageKeys.dailyPlan)).state,
      RawReadState.absent,
      reason: '清空删掉的是**提交后的**草稿 → 不复活',
    );
    expect((await foreground.dailyPlanStore.load()).state, 'empty');
  });
}
