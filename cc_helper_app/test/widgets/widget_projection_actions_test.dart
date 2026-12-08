// ============================================================================
// test/widgets/widget_projection_actions_test.dart —— 小组件**可操作写路径**
// 单测（方向 C 可操作版 · proposal-c 2026-12-06 §5.2 验证门）
// ----------------------------------------------------------------------------
// 【覆盖面】（对应实施契约：bg 通道 run 载荷 {action, id} 的 Dart 执行体）
//   A. 动作分发（薄封装 → 命令层唯一校验，不绕过）：
//      todo.complete / todo.uncomplete（15 秒硬窗口内可撤 / 超窗拒 AD-034）/
//      habit.checkin（幂等） / habit.undoCheckin（当天可撤）/ 未知动作与空 id
//      如实失败 / 纯重算（action 缺省）。
//   B. writeError 面（写失败如实显示，不假装已打卡）：失败原因码置写目标行，
//      随同一份投影提交；成功后的重算天然不带此字段。
//   C. 投影行级字段契约（Dart ↔ Kotlin 逐字一致）：completedAt /
//      undoExpiresAt / writeError 编解码回写 + 旧投影（缺新键）向后兼容。
//   D. compute 撤销窗口行（纯函数表驱动）：窗口内收行（undoExpiresAt =
//      completedAt + todoUndoMs）、恰超窗 / 未来时刻 / 缺 completedAt 不收、
//      全部完成但有窗口行 → ok 非空态、窗口行置前。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/data_repositories.dart' show ToolServices;
import 'package:cc_helper_app/agent/domain_models.dart'
    show ExpiryRecord, LedgerRecord, RecordSource, TodoRecord, WeightEntry;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show StorageSession, buildPersistedToolServices;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/core_logic/todo/todo.dart' show todoUndoMs;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart'
    show StorageKeys2, StorageService, TodoStore;
import 'package:cc_helper_app/storage/envelope.dart'
    show CheckIn, Habit, Note, StorageKeys;
import 'package:cc_helper_app/widgets/widget_projection.dart';
import 'package:cc_helper_app/widgets/widget_projection_actions.dart';
import 'package:cc_helper_app/widgets/widget_projection_compute.dart';
import 'package:cc_helper_app/widgets/widget_projection_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

// ============================================================================
// 种子数据（与 widget_projection_test 同款最小形状）
// ============================================================================

String _todayIso() {
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${now.year}-${two(now.month)}-${two(now.day)}';
}

Map<String, dynamic> _mainEnvelope() => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'categories': <dynamic>[],
  'items': <dynamic>[],
  'weights': <dynamic>[],
  'ledgerEntries': <dynamic>[],
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
};

Map<String, dynamic> _task(
  String id,
  String title, {
  String? dueISO,
  bool done = false,
  int? doneAt,
  int createdAt = 100,
}) => <String, dynamic>{
  'id': id,
  'title': title,
  'source': 'manual',
  'createdAt': createdAt,
  'dueISO': dueISO ?? '',
  'repeat': '',
  'note': '',
  'done': done,
  'doneAt': doneAt,
};

Map<String, dynamic> _todoEnvelope(List<Map<String, dynamic>> tasks) =>
    <String, dynamic>{'version': 2, 'tasks': tasks, 'updatedAt': 1};

Map<String, dynamic> _habitMap(String id, String name, String created) =>
    <String, dynamic>{'id': id, 'name': name, 'createdAtLocalDay': created};

Map<String, dynamic> _habitsEnvelope({
  List<Map<String, dynamic>> habits = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> checkins = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'version': 1,
  'habits': habits,
  'checkins': checkins,
  'updatedAt': 1,
};

StorageService _newService(FakeRawStore store) {
  final queue = SerialWriteQueue();
  return StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
}

Future<StorageSession> _newLoadedSession(FakeRawStore store) async {
  final service = _newService(store);
  final session = StorageSession(service);
  await session.load();
  return session;
}

/// 组装读取器 + 仓储包（与生产 bootstrap 同形；命令层经 services 注入）。
Future<(WidgetProjectionReader, ToolServices)> _newReaderAndServices(
  FakeRawStore store,
) async {
  final session = await _newLoadedSession(store);
  final reader = WidgetProjectionReader(session: session);
  return (reader, buildPersistedToolServices(session: session));
}

/// 撤销窗口内的 doneAt（刚刚完成；留 2 秒余量防测试执行跨窗）。
int _justCompletedMs() => DateTime.now().millisecondsSinceEpoch - 2000;

/// 撤销窗口外的 doneAt（超窗 1 秒以上）。
int _expiredCompletedMs() =>
    DateTime.now().millisecondsSinceEpoch - todoUndoMs - 1000;

void main() {
  setUp(() {
    setDB(null);
  });

  // ==========================================================================
  // A. 动作分发（薄封装 → 命令层唯一校验）
  // ==========================================================================
  group('A1 todo.complete（勾选完成 → 行翻转为撤销窗口行）', () {
    test('完成成功；重算后原行离开 open、带 completedAt/undoExpiresAt 留行', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_mainEnvelope()));
      store.seed(
        StorageKeys.todo,
        jsonEncode(_todoEnvelope([_task('t1', '取快递', dueISO: _todayIso())])),
      );
      final (reader, services) = await _newReaderAndServices(store);

      final report = await runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: kWidgetActionTodoComplete,
        id: 't1',
        now: DateTime.now(),
      );
      expect(report.ok, isTrue, reason: '命令层落库成功');
      expect(report.reason, 'committed');

      final p = WidgetProjection.tryDecode(report.projectionJson)!;
      expect(p.todo.status, WidgetDomainStatus.ok);
      // openTotal 0（未完成总数）；撤销窗口行带完成时刻与窗口截止。
      expect(p.todo.openTotal, 0);
      expect(p.todo.rows, hasLength(1));
      final row = p.todo.rows.single;
      expect(row.id, 't1');
      expect(row.completedAt, isNotNull);
      expect(
        row.undoExpiresAt,
        row.completedAt! + todoUndoMs,
        reason: 'undoExpiresAt = completedAt + 15 秒（AD-034 窗口）',
      );
      expect(row.writeError, isNull, reason: '成功不带失败标记');
    });
  });

  group('A2 todo.uncomplete（15 秒硬窗口：命令层唯一校验，AD-034）', () {
    test('窗口内 → 撤销成功，行回到未完成（completedAt 清空）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_mainEnvelope()));
      store.seed(
        StorageKeys.todo,
        jsonEncode(
          _todoEnvelope([
            _task('t1', '已完成任务', done: true, doneAt: _justCompletedMs()),
          ]),
        ),
      );
      final (reader, services) = await _newReaderAndServices(store);

      final report = await runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: kWidgetActionTodoUncomplete,
        id: 't1',
        now: DateTime.now(),
      );
      expect(report.ok, isTrue);
      final p = WidgetProjection.tryDecode(report.projectionJson)!;
      expect(p.todo.openTotal, 1);
      final row = p.todo.rows.single;
      expect(row.id, 't1');
      expect(row.completedAt, isNull, reason: '未完成行不带完成时刻');
      expect(row.undoExpiresAt, isNull);
    });

    test('超窗拒绝保留真实反馈行，计数与落盘不变，普通重算清除', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_mainEnvelope()));
      store.seed(
        StorageKeys.todo,
        jsonEncode(
          _todoEnvelope([
            _task('t1', '已完成任务', done: true, doneAt: _expiredCompletedMs()),
          ]),
        ),
      );
      final (reader, services) = await _newReaderAndServices(store);

      final report = await runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: kWidgetActionTodoUncomplete,
        id: 't1',
        now: DateTime.now(),
      );
      expect(report.ok, isFalse);
      expect(report.reason, 'undo_window_expired', reason: '命令层原因码逐字透传');
      final p = WidgetProjection.tryDecode(report.projectionJson)!;
      expect(p.todo.status, WidgetDomainStatus.ok);
      expect(p.todo.rows.single.id, 't1');
      expect(p.todo.rows.single.writeError, 'undo_window_expired');
      expect(
        p.todo.rows.single.undoExpiresAt,
        lessThan(DateTime.now().millisecondsSinceEpoch),
      );
      expect(p.todo.openTotal, 0);
      expect((await services.todo.find('t1'))!.completedAt, isNotNull);
      final refreshed = await reader.readObject(now: DateTime.now());
      expect(refreshed.todo.rows, isEmpty);
      expect(refreshed.todo.status, WidgetDomainStatus.empty);
    });
  });

  group('A3 habit 打卡 / 撤卡（当天可撤、无窗口；重复打卡幂等）', () {
    test('打卡 → doneToday=true；重复打卡幂等成功（already_checked 非 failure）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_mainEnvelope()));
      store.seed(
        StorageKeys.habits,
        jsonEncode(
          _habitsEnvelope(habits: [_habitMap('h1', '每天喝八杯水', '2026-11-01')]),
        ),
      );
      final (reader, services) = await _newReaderAndServices(store);

      final report = await runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: kWidgetActionHabitCheckin,
        id: 'h1',
        now: DateTime.now(),
      );
      expect(report.ok, isTrue);
      final p = WidgetProjection.tryDecode(report.projectionJson)!;
      final row = p.habits.rows.single;
      expect(row.doneToday, isTrue);
      expect(row.writeError, isNull);

      // 幂等：命令层 alreadyChecked 仍回成功（HABIT-AC 幂等口径）→ 不标失败。
      final again = await runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: kWidgetActionHabitCheckin,
        id: 'h1',
        now: DateTime.now(),
      );
      expect(again.ok, isTrue);
      final p2 = WidgetProjection.tryDecode(again.projectionJson)!;
      expect(p2.habits.rows.single.writeError, isNull);
    });

    test('撤销今天打卡 → doneToday=false；再撤幂等成功（未打如实说明）', () async {
      final today = _todayIso();
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_mainEnvelope()));
      store.seed(
        StorageKeys.habits,
        jsonEncode(
          _habitsEnvelope(
            habits: [_habitMap('h1', '每天读书 20 分钟', '2026-11-01')],
            checkins: [
              <String, dynamic>{
                'habitId': 'h1',
                'dateKey': today,
                'updatedAt': 5,
              },
            ],
          ),
        ),
      );
      final (reader, services) = await _newReaderAndServices(store);

      final report = await runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: kWidgetActionHabitUndoCheckin,
        id: 'h1',
        now: DateTime.now(),
      );
      expect(report.ok, isTrue);
      expect(
        WidgetProjection.tryDecode(report.projectionJson)!
            .habits
            .rows
            .single
            .doneToday,
        isFalse,
      );

      // 再撤（未打卡状态）→ 命令层幂等成功（wasChecked=false，如实说明不炸）。
      final again = await runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: kWidgetActionHabitUndoCheckin,
        id: 'h1',
        now: DateTime.now(),
      );
      expect(again.ok, isTrue);
    });
  });

  group('A4 动作码闭集与载荷校验（不猜、不执行）', () {
    Future<WidgetActionReport> runOn(
      FakeRawStore store,
      String? action,
      String? id,
    ) async {
      store.seed(StorageKeys2.main, jsonEncode(_mainEnvelope()));
      store.seed(
        StorageKeys.todo,
        jsonEncode(_todoEnvelope([_task('t1', '任务')])),
      );
      final (reader, services) = await _newReaderAndServices(store);
      return runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: action,
        id: id,
        now: DateTime.now(),
      );
    }

    test('未知 action → unsupported_action（投影照常重算，无行被标记）', () async {
      final report = await runOn(FakeRawStore(), 'widget.unknown', 't1');
      expect(report.ok, isFalse);
      expect(report.reason, 'unsupported_action');
      final p = WidgetProjection.tryDecode(report.projectionJson)!;
      for (final row in p.todo.rows) {
        expect(row.writeError, isNull);
      }
    });

    test('id 为空 → invalid_input', () async {
      final report = await runOn(FakeRawStore(), kWidgetActionTodoComplete, '');
      expect(report.ok, isFalse);
      expect(report.reason, 'invalid_input');
    });

    test('action 缺省 = 纯重算（recomputed；与日期/时区/开机事件同链路）', () async {
      final report = await runOn(FakeRawStore(), null, null);
      expect(report.ok, isTrue);
      expect(report.reason, 'recomputed');
      expect(WidgetProjection.tryDecode(report.projectionJson), isNotNull);
    });
  });

  // ==========================================================================
  // B. writeError 面（写失败如实显示，不假装已打卡 / 已撤销）
  // ==========================================================================
  group('B1 失败原因码置写目标行（随同一份投影提交）', () {
    test('todo.complete 打已完成行 → already_done 标到该行（行仍在窗口内可见）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_mainEnvelope()));
      store.seed(
        StorageKeys.todo,
        jsonEncode(
          _todoEnvelope([
            _task('t1', '已完成任务', done: true, doneAt: _justCompletedMs()),
          ]),
        ),
      );
      final (reader, services) = await _newReaderAndServices(store);

      final report = await runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: kWidgetActionTodoComplete,
        id: 't1',
        now: DateTime.now(),
      );
      expect(report.ok, isFalse);
      expect(report.reason, 'already_done');
      // 该行（撤销窗口行）如实带失败标记 → 原生渲染「没打上，重试」+ 可重试。
      final p = WidgetProjection.tryDecode(report.projectionJson)!;
      final row = p.todo.rows.single;
      expect(row.id, 't1');
      expect(row.writeError, 'already_done');
      expect(row.completedAt, isNotNull, reason: '数据没动：完成态如实保留');
      final schedule = p.dashboard!['schedule'] as Map;
      final undated = schedule['undated'] as Map;
      expect(undated['total'], 0);
      for (final key in ['dateRows', 'moduleRows']) {
        final row = (undated[key] as List).single as Map;
        expect(row['id'], 't1');
        expect(row['writeError'], 'already_done');
        expect(row['action'], 'todo.uncomplete');
      }
    });

    test('habit.checkin 写盘失败 → save_failed 标到该习惯行', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_mainEnvelope()));
      store.seed(
        StorageKeys.habits,
        jsonEncode(
          _habitsEnvelope(habits: [_habitMap('h1', '每天喝八杯水', '2026-11-01')]),
        ),
      );
      store.failWriteKeys.add(StorageKeys.habits);
      final (reader, services) = await _newReaderAndServices(store);

      final report = await runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: kWidgetActionHabitCheckin,
        id: 'h1',
        now: DateTime.now(),
      );
      expect(report.ok, isFalse);
      expect(report.reason, 'save_failed');
      final p = WidgetProjection.tryDecode(report.projectionJson)!;
      final row = p.habits.rows.single;
      expect(row.id, 'h1');
      expect(row.writeError, 'save_failed');
      expect(row.doneToday, isFalse, reason: '没打上就是没打上，不假装已打卡');
      final dashboard = p.dashboard!;
      expect(
        ((dashboard['habits'] as Map)['rows'] as List).single['writeError'],
        'save_failed',
      );
      final today = (dashboard['schedule'] as Map)['today'] as Map;
      for (final key in ['dateRows', 'moduleRows']) {
        final projected = (today[key] as List).single as Map;
        expect(projected['id'], 'h1');
        expect(projected['writeError'], 'save_failed');
        expect(projected['action'], 'habit.checkin');
      }
    });

    test('成功后的重算天然不带 writeError（下一次刷新清除失败标记）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_mainEnvelope()));
      store.seed(
        StorageKeys.habits,
        jsonEncode(
          _habitsEnvelope(habits: [_habitMap('h1', '每天喝八杯水', '2026-11-01')]),
        ),
      );
      final (reader, services) = await _newReaderAndServices(store);

      // 先制造一次失败（占住写盘），再恢复写盘纯重算 → 标记消失。
      store.failWriteKeys.add(StorageKeys.habits);
      await runWidgetActionAndRecompute(
        reader: reader,
        services: services,
        action: kWidgetActionHabitCheckin,
        id: 'h1',
        now: DateTime.now(),
      );
      store.failWriteKeys.remove(StorageKeys.habits);
      final json = await reader.readJson(now: DateTime.now());
      final p = WidgetProjection.tryDecode(json)!;
      expect(p.habits.rows.single.writeError, isNull);
      expect(p.habits.rows.single.doneToday, isFalse, reason: '失败未落数据');
    });
  });

  // ==========================================================================
  // C. 行级字段契约（Dart ↔ Kotlin 逐字一致；缺键向后兼容）
  // ==========================================================================
  group('C1 投影行级字段编解码（completedAt / undoExpiresAt / writeError）', () {
    test('tryDecode 回写三个新键；theme 新五色回写', () {
      final now = DateTime.parse('2026-11-27 10:30:00');
      final projection = computeWidgetProjection(
        source: _snapshotWithUndoRow(now.millisecondsSinceEpoch - 3000),
        now: now,
        zone: '',
        theme: const WidgetProjectionTheme(
          isDark: false,
          surface: '#FFFFFF',
          text: '#16181C',
          textSub: '#6B7079',
          line: '#EEF0F3',
          danger: '#C62828',
          ok: '#0F7A4C',
          blue: '#2563EB',
          blueD: '#1F52E0',
          faint: '#878C95',
          block2: '#EAECEF',
          text2: '#2E3138',
        ),
      );
      final decoded = WidgetProjection.tryDecode(projection.encode())!;
      final row = decoded.todo.rows.single;
      expect(row.completedAt, isNotNull);
      expect(row.undoExpiresAt, row.completedAt! + todoUndoMs);
      expect(decoded.theme.blue, '#2563EB');
      expect(decoded.theme.blueD, '#1F52E0');
      expect(decoded.theme.faint, '#878C95');
      expect(decoded.theme.block2, '#EAECEF');
      expect(decoded.theme.text2, '#2E3138');
    });

    test('旧投影（无新键）解码 → 行级字段 null、theme 新五色空串（向后兼容）', () {
      final oldShape = <String, Object?>{
        'schemaVersion': 1,
        'revision': 0,
        'computedAt': '2026-11-27T10:00:00.000+08:00',
        'computedAtMillis': 0,
        'dateKey': '2026-11-27',
        'monthKey': '2026-11',
        'zone': '',
        'theme': <String, Object?>{
          'isDark': false,
          'surface': '#FFFFFF',
          'text': '#16181C',
          'textSub': '#6B7079',
          'line': '#EEF0F3',
          'danger': '#C62828',
          'ok': '#0F7A4C',
        },
        'todo': <String, Object?>{
          'status': 'ok',
          'overdue': 0,
          'today': 0,
          'openTotal': 1,
          'rows': <Object?>[
            <String, Object?>{
              'id': 't1',
              'title': '旧投影行',
              'overdue': false,
              'dueDate': '2026-11-27',
            },
          ],
        },
        'items': <String, Object?>{
          'status': 'empty',
          'total': 0,
          'rows': <Object?>[],
        },
        'notes': <String, Object?>{
          'status': 'empty',
          'total': 0,
          'rows': <Object?>[],
        },
        'habits': <String, Object?>{
          'status': 'ok',
          'total': 1,
          'dateKey': '2026-11-27',
          'rows': <Object?>[
            <String, Object?>{
              'id': 'h1',
              'name': '旧习惯',
              'doneToday': false,
              'streak': 3,
            },
          ],
        },
        'ledger': <String, Object?>{
          'status': 'ok',
          'monthKey': '2026-11',
          'expenseFen': 0,
        },
        'weight': <String, Object?>{
          'status': 'ok',
          'latestDisplay': '68.4',
          'unit': 'kg',
          'latestDateKey': '2026-11-27',
          'hasDelta': false,
          'deltaDisplay': null,
        },
        'errors': <String, Object?>{
          'todo': 'ok',
          'items': 'empty',
          'notes': 'empty',
          'habits': 'ok',
          'ledger': 'ok',
          'weight': 'ok',
        },
      };
      final p = WidgetProjection.tryDecode(jsonEncode(oldShape))!;
      expect(p.todo.rows.single.completedAt, isNull);
      expect(p.todo.rows.single.undoExpiresAt, isNull);
      expect(p.todo.rows.single.writeError, isNull);
      expect(p.habits.rows.single.writeError, isNull);
      expect(p.theme.blue, '', reason: '缺键 → 空串（原生按 C 浅色兜底）');
    });
  });

  // ==========================================================================
  // D. compute 撤销窗口行（纯函数表驱动）
  // ==========================================================================
  group('D1 撤销窗口行收行边界（与命令层 todoUndoMs 同一边界）', () {
    final now = DateTime.parse('2026-11-27 10:30:00');
    final nowMs = now.millisecondsSinceEpoch;

    test('窗口内完成行收行（undoExpiresAt = completedAt + todoUndoMs）', () {
      final p = _computeAt(_snapshotWithUndoRow(nowMs - 5000), now);
      final row = p.todo.rows.single;
      expect(row.id, 't-done');
      expect(row.completedAt, nowMs - 5000);
      expect(row.undoExpiresAt, nowMs - 5000 + todoUndoMs);
    });

    test('恰满 15 秒（=已超窗，命令层同边界）→ 不收行', () {
      final p = _computeAt(_snapshotWithUndoRow(nowMs - todoUndoMs), now);
      expect(p.todo.rows, isEmpty);
    });

    test('未来时刻（时钟回拨 / 伪造）→ 不收行', () {
      final p = _computeAt(_snapshotWithUndoRow(nowMs + 60000), now);
      expect(p.todo.rows, isEmpty);
    });

    test('缺 completedAt（历史 done 条）→ 不收行', () {
      final p = _computeAt(
        WidgetSourceSnapshot(
          todoState: 'ok',
          todoOpen: const <TodoRecord>[],
          todoOverdue: const <TodoRecord>[],
          todoToday: const <TodoRecord>[],
          todoDone: [
            // doneAt 缺 → 仓储 completedAt 为 null（无法证明窗口，不猜）。
            TodoRecord(
              id: 't-done',
              title: '已完成任务',
              dueDate: _todayIso(),
              source: RecordSource.manual,
              createdAt: 100,
            ),
          ],
          items: const <ExpiryRecord>[],
          notesState: 'empty',
          notes: const <Note>[],
          habitsState: 'empty',
          habits: const <Habit>[],
          checkins: const <CheckIn>[],
          ledgerMonth: const <LedgerRecord>[],
          hasAnyLedgerEntry: false,
          weights: const <WeightEntry>[],
          weightUnit: 'kg',
          monthKey: '2026-11',
        ),
        now,
      );
      expect(p.todo.rows, isEmpty);
    });

    test('全部待办已完成但有窗口行 → ok 非空态（撤销入口可见，不冒充空库）', () {
      final p = _computeAt(_snapshotWithUndoRow(nowMs - 2000), now);
      expect(p.todo.status, WidgetDomainStatus.ok);
      expect(p.todo.rows, hasLength(1));
    });

    test('窗口行置前（刚完成在上），其后是逾期在前的未完成行', () {
      final base = _snapshotWithUndoRow(nowMs - 1000);
      final p = _computeAt(
        WidgetSourceSnapshot(
          todoState: 'ok',
          todoOpen: [_openTodo('t-open', '未完成')],
          todoOverdue: base.todoOverdue,
          todoToday: base.todoToday,
          todoDone: base.todoDone,
          items: base.items,
          notesState: 'empty',
          notes: base.notes,
          habitsState: 'empty',
          habits: base.habits,
          checkins: base.checkins,
          ledgerMonth: base.ledgerMonth,
          hasAnyLedgerEntry: false,
          weights: base.weights,
          weightUnit: 'kg',
          monthKey: '2026-11',
        ),
        now,
      );
      expect(p.todo.rows.map((r) => r.id).toList(), <String>[
        't-done',
        't-open',
      ]);
    });
  });

  group('D2 物品 todayCount（标题计数同源派生，方向 C 计数右上）', () {
    test('剩余 0 天行数（全量行内统计，非截断行）', () {
      final now = DateTime.parse('2026-11-27 10:30:00');
      final base = _snapshotWithUndoRow(0);
      final p = _computeAt(
        WidgetSourceSnapshot(
          todoState: 'empty',
          todoOpen: base.todoOpen,
          todoOverdue: base.todoOverdue,
          todoToday: base.todoToday,
          items: [
            _expiry('i1', '牛奶今天到期', '2026-11-27'),
            _expiry('i2', '酸奶明天到期', '2026-11-28'),
          ],
          notesState: 'empty',
          notes: base.notes,
          habitsState: 'empty',
          habits: base.habits,
          checkins: base.checkins,
          ledgerMonth: base.ledgerMonth,
          hasAnyLedgerEntry: false,
          weights: base.weights,
          weightUnit: 'kg',
          monthKey: '2026-11',
        ),
        now,
      );
      expect(p.items.status, WidgetDomainStatus.ok);
      expect(p.items.todayCount, 1);
    });
  });
}

// ============================================================================
// 测试小工具
// ============================================================================

/// 一条已完成任务（doneAt 毫秒可空）→ 快照（撤销窗口行来源）。
WidgetSourceSnapshot _snapshotWithUndoRow(int? doneAtMs) {
  final today = _todayIso();
  return WidgetSourceSnapshot(
    todoState: 'ok',
    todoOpen: const <TodoRecord>[],
    todoOverdue: const <TodoRecord>[],
    todoToday: const <TodoRecord>[],
    todoDone: [
      TodoRecord(
        id: 't-done',
        title: '已完成任务',
        dueDate: today,
        source: RecordSource.manual,
        createdAt: 100,
        completedAt: doneAtMs,
      ),
    ],
    items: const <ExpiryRecord>[],
    notesState: 'empty',
    notes: const <Note>[],
    habitsState: 'empty',
    habits: const <Habit>[],
    checkins: const <CheckIn>[],
    ledgerMonth: const <LedgerRecord>[],
    hasAnyLedgerEntry: false,
    weights: const <WeightEntry>[],
    weightUnit: 'kg',
    monthKey: '2026-11',
  );
}

/// 一条未完成任务（TypedRecord 形状与仓储输出同形）。
TodoRecord _openTodo(String id, String title) => TodoRecord(
  id: id,
  title: title,
  dueDate: _todayIso(),
  source: RecordSource.manual,
  createdAt: 100,
);

ExpiryRecord _expiry(String id, String name, String directExpiry) =>
    ExpiryRecord(
      id: id,
      name: name,
      categoryId: 'c1',
      categoryName: '食品',
      directExpiryDate: directExpiry,
    );

WidgetProjection _computeAt(WidgetSourceSnapshot source, DateTime now) =>
    computeWidgetProjection(
      source: source,
      now: now,
      zone: '',
      theme: const WidgetProjectionTheme(
        isDark: false,
        surface: '#FFFFFF',
        text: '#16181C',
        textSub: '#6B7079',
        line: '#EEF0F3',
        danger: '#C62828',
        ok: '#0F7A4C',
      ),
    );
