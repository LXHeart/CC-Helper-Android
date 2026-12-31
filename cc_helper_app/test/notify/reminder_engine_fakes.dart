// ============================================================================
// test/notify/reminder_engine_fakes.dart —— S4 提醒引擎的**测试替身**（批 9 S4）
// ----------------------------------------------------------------------------
// 依据：工程设计 §7 S4（单测 + 集成：fake 沿既有测试基建纪律——只在 test/
//       内使用、行为显式可编排、断言「发了什么 / 没发什么」）。
//
// ⚠️ 批 6 的 `notify_fakes.dart` 是 expiry 网关的替身（NotifyGateway 口），
//   本文件是 **todo alarm 桥与发布口** 的替身（TodoAlarmGateway /
//   TodoReminderPublishPort 口），互不复用不互改。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/notify/todo_reminder_publisher.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';

// ---------------------------------------------------------------------------
// fake 桥 / fake 发布口
// ---------------------------------------------------------------------------

/// fake 原生 alarm 桥（记录排了什么 / 撤了什么；可编排失败）。
class FakeTodoAlarmGateway implements TodoAlarmGateway {
  /// 构造。
  FakeTodoAlarmGateway({
    this.exactAllowed = true,
    this.scheduleSucceeds = true,
  });

  /// 是否具备 exact 能力。
  bool exactAllowed;

  /// 排程是否成功。
  bool scheduleSucceeds;

  /// 撤销是否成功。
  bool cancelSucceeds = true;

  /// 已排的闹钟（按次序）。
  final List<({TodoAlarmPayload payload, int atMs, bool exact, bool timedTodo})>
  scheduled = [];

  /// 已撤的 alarm id（= todoAlarmRequestCode(todoId)）。
  final List<int> cancelled = <int>[];

  /// configure 收到的句柄。
  final List<int> configured = <int>[];

  @override
  Future<bool> canScheduleExact() async => exactAllowed;

  @override
  Future<bool> schedule(
    TodoAlarmPayload payload,
    int atMs, {
    bool? exact,
    bool timedTodo = false,
  }) async {
    final granted = exact ?? exactAllowed;
    scheduled.add((
      payload: payload,
      atMs: atMs,
      exact: granted,
      timedTodo: timedTodo,
    ));
    return scheduleSucceeds;
  }

  @override
  Future<bool> cancel(String todoId) async {
    cancelled.add(todoAlarmRequestCode(todoId));
    return cancelSucceeds;
  }

  @override
  Future<bool> configure(int callbackHandle) async {
    configured.add(callbackHandle);
    return true;
  }

  /// 最近一次排程的载荷（断言辅助）。
  TodoAlarmPayload? get lastPayload =>
      scheduled.isEmpty ? null : scheduled.last.payload;
}

/// fake 发布口（记录发布请求；可编排权限受阻与发布失败）。
class FakeTodoReminderPublisher implements TodoReminderPublishPort {
  /// 构造。
  FakeTodoReminderPublisher({this.allowed = true, this.publishSucceeds = true});

  /// 通知权限是否允许。
  bool allowed;

  /// 发布是否成功。
  bool publishSucceeds;

  /// 已发出的发布请求（按次序）。
  final List<TodoReminderPublishRequest> published =
      <TodoReminderPublishRequest>[];

  /// ensureReady 调用次数。
  int readyCalls = 0;

  @override
  Future<bool> ensureReady() async {
    readyCalls++;
    return true;
  }

  @override
  Future<bool> canNotify() async => allowed;

  @override
  Future<bool> publish(TodoReminderPublishRequest request) async {
    published.add(request);
    return publishSucceeds;
  }
}

// ---------------------------------------------------------------------------
// 会话 / 任务播种
// ---------------------------------------------------------------------------

/// 以内存 store 建**已装载形态**的会话（引擎栈的测试载体）。
StorageSession engineSession(MemoryRawStore store) {
  final todoStore = TodoStore(rawStore: store);
  final service = StorageService(rawStore: store, todoStore: todoStore);
  return StorageSession(service);
}

/// 播种一条 v2 任务（字段与 todo v2 信封同构；默认未来截止）。
///
/// ⚠️ `todoMakeTaskV2` 的输入**不含** v2 字段（金样本钉住 v1 输出形状）→
///   播种的提醒字段在构建后显式补挂（与命令层的做法一致）。
Future<String> seedTask(
  TodoStore store, {
  required String id,
  String title = '买菜',
  String dueISO = '2030-06-20',
  String? dueTime,
  Map<String, dynamic>? reminder,
  int deadlineRevision = 1,
  Map<String, dynamic>? ledger,
  bool done = false,
}) async {
  final result = await store.mutate((List<TodoTask> tasks) {
    final task = todoMakeTaskV2(<String, dynamic>{
      'id': id,
      'title': title,
      'source': todoSourceManual,
      'createdAt': 0,
      'dueISO': dueISO,
      'done': done,
      'now': DateTime.now(),
    });
    task['dueTime'] = todoNormalizeDueTime(dueTime);
    task['reminder'] = todoNormalizeReminder(reminder);
    task['deadlineRevision'] = deadlineRevision;
    task['ledger'] = todoNormalizeLedger(ledger);
    if (done) task['done'] = true; // ⚠️ todoMakeTask 不读输入 done → 构建后补。
    return <TodoTask>[...tasks, task];
  });
  if (result['ok'] != true) {
    throw StateError('seedTask failed: ${result['reason']}');
  }
  return id;
}

/// 读回任务（断言辅助）。
Future<Map<String, dynamic>?> taskOf(TodoStore store, String id) async {
  final read = await store.loadState();
  for (final t in read.tasks) {
    if (t['id'] == id) return t;
  }
  return null;
}

/// 固定时刻（受控时钟注入）。
DateTime fixedNow(
  int y,
  int m,
  int d,
  int hh,
  int mm, [
  int ss = 0,
  int ms = 0,
]) => DateTime.utc(y, m, d, hh, mm, ss, ms);

/// setDB 清场（S4 各测试文件的公共 setUp 体）。
void resetCoreDb() {
  setDB(null);
}
