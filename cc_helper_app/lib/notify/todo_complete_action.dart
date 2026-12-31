// ============================================================================
// notify/todo_complete_action.dart —— 通知上「完成」的**后台完成事务**（批 9 S5 · §3.6）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §3.6（完成事务：
//       opId 幂等 → 自举存储 → 写提交 journal → 串行队列内重读权威库校验
//       （存在/revision 现行/未完成）→ 同一提交内完成本条 + 生成唯一一条
//       下一期 → 提交成功才撤通知/刷新摘要；失败/结果不明不假报，journal
//       残留 intent 支持幂等重试）+ §4.2（旧 generation 诚实态；失败反馈
//       不新增有声提醒）+ AD-025（后台完成须持久化成功才反馈成功；重复点击、
//       陈旧版本、已完成/已删除不得误写或重复生成下一期）+ AD-029①（跨
//       isolate 不加文件锁——以「重读权威 + journal + 幂等键」收敛窗口）。
//
// 【状态闭集】（组件层断言用稳定字符串）
//   · completed         —— 本次提交完成（含下一期 generatedId，重复任务才有）；
//   · alreadyDone       —— 已完成（幂等如实反馈，不重写、不再生 PRO-AC-55）；
//   · staleNotification —— 旧版本 / 旧 generation（诚实失效，不写当前版本
//                          PRO-AC-54）；
//   · notFound          —— 已删除 / 不存在（不复活、不旁路 PRO-AC-56）；
//   · failed            —— 明确写失败（不伪造已完成 PRO-AC-52；通知保留可重试）；
//   · unconfirmed       —— 结果不明（核对持久状态后再定：done → alreadyDone）。
//
// 【纪律】
//   · **opId = 'complete:' + todoId + ':' + deadlineRevision**：同一通知重复
//     点击 → 同键；「至多一次有效转换」由权威库状态机（already_done 拒绝）
//     保证，journal 提供意图序与可恢复性；
//   · **同一提交内**完成 + 生成下一期（队列临界段 fn 里一次算完）——不存在
//     「完成落了、下一期没落」的中间盘态；
//   · **通知即撤只在提交成功后**（cancelNotification:false + 事务内显式撤）；
//   · 完成后刷新失败**不反推业务失败**，也不重新执行完成（§3.6）。
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

import '../bootstrap.dart' show bootstrapStorage;
import '../core_logic/core/core.dart';
import '../core_logic/todo/todo.dart';
import '../storage/file_raw_store.dart';
import '../storage/storage_service.dart' show TodoStore;
import 'background_scan.dart'
    show isAckActionResponse, notificationActionBackgroundHandler;
import 'habit_reminder.dart'
    show handleHabitReminderBackgroundResponse, kHabitReminderActionId;
import 'notify_copy.dart';
import 'todo_alarm_bridge.dart' show loadTodoSettingsPrefs;
import 'todo_reminder_publisher.dart';

/// 「完成」动作 id（与 [NotifyCopy.todoCompleteActionId] 同值；集中引用）。
const String kTodoCompleteActionId = NotifyCopy.todoCompleteActionId;

/// opId（§3.6：重复点击同通知 → 同键；同键至多一次有效转换）。
String todoCompleteOpId(String todoId, int deadlineRevision) =>
    'complete:$todoId:$deadlineRevision';

/// 子通知载荷（S4 起同款格式；编码/解码唯一出口）。
class TodoReminderPayload {
  /// 构造载荷。
  const TodoReminderPayload({
    required this.todoId,
    required this.deadlineRevision,
    required this.generation,
  });

  /// 待办 id。
  final String todoId;

  /// 业务截止版本。
  final int deadlineRevision;

  /// 技术代。
  final int generation;

  /// 编码（发布口写入通知 payload 的串）。
  String encode() => 'todo-reminder|$todoId|$deadlineRevision|$generation';

  /// 解码（前缀不对 / 缺段 / 非整数 → null，不猜、不宽匹配 PRO-AC-54）。
  static TodoReminderPayload? tryParse(String? raw) {
    if (raw == null) return null;
    final parts = raw.split('|');
    if (parts.length != 4 || parts[0] != 'todo-reminder') return null;
    final todoId = parts[1];
    final revision = int.tryParse(parts[2]);
    final generation = int.tryParse(parts[3]);
    if (todoId.isEmpty || revision == null || generation == null) return null;
    return TodoReminderPayload(
      todoId: todoId,
      deadlineRevision: revision,
      generation: generation,
    );
  }
}

// ---------------------------------------------------------------------------
// journal（提交意图序；AD-029① 的「journal + 幂等键」落点）
// ---------------------------------------------------------------------------

/// 完成事务的 **journal**（应用文档目录 JSON 文件；intent → done 两态）。
class TodoCompleteJournal {
  /// 构造（[path] 为 journal 文件全路径）。
  TodoCompleteJournal(this.path);

  /// journal 文件全路径。
  final String path;

  static const int _maxEntries = 32;

  List<Map<String, dynamic>> _readAll() {
    try {
      final file = File(path);
      if (!file.existsSync()) return <Map<String, dynamic>>[];
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! List) return <Map<String, dynamic>>[];
      return <Map<String, dynamic>>[
        for (final e in decoded)
          if (e is Map) <String, dynamic>{...e.cast<String, Object?>()},
      ];
    } on Object {
      // 读不出来 → 按空账处理（journal 是意图辅助，不阻断主链；如实降级）。
      return <Map<String, dynamic>>[];
    }
  }

  bool _writeAll(List<Map<String, dynamic>> entries) {
    try {
      final tmp = File('$path.tmp');
      tmp.writeAsStringSync(jsonEncode(entries), flush: true);
      tmp.renameSync(path);
      return true;
    } on Object {
      return false;
    }
  }

  /// 写提交**意图**（同 opId 已存在 → 不覆盖原 intent，保序）。
  Future<bool> writeIntent({
    required String opId,
    required String todoId,
    required int deadlineRevision,
    required int generation,
  }) async {
    final entries = _readAll();
    for (final e in entries) {
      if (e['opId'] == opId) return true; // 已有同键 intent/done → 不重复写。
    }
    entries.add(<String, dynamic>{
      'opId': opId,
      'todoId': todoId,
      'deadlineRevision': deadlineRevision,
      'generation': generation,
      'status': 'intent',
      'at': coreNow().millisecondsSinceEpoch,
    });
    return _writeAll(_compact(entries));
  }

  /// 标 done（只有 intent 存在才翻；返回 false = 没找到对应 intent）。
  Future<bool> markDone(String opId) async {
    final entries = _readAll();
    var changed = false;
    for (final e in entries) {
      if (e['opId'] == opId && e['status'] != 'done') {
        e['status'] = 'done';
        changed = true;
      }
    }
    if (!changed) return false;
    return _writeAll(entries);
  }

  /// 键状态：`intent` / `done` / null（无记录）。
  Future<String?> statusOf(String opId) async {
    for (final e in _readAll()) {
      if (e['opId'] == opId) {
        return e['status'] is String ? e['status']! as String : null;
      }
    }
    return null;
  }

  /// 该待办是否存在**未确认**的完成意图（批 9 S5b · D-B9-02 详情状态行）。
  ///
  /// ⚠️ 语义诚实：intent 存在 = 通知上曾发起过一次「完成」且**从未翻成
  ///   done**——可能仍在处理中，也可能已失败/失效（journal 不区分终态）。
  ///   文案按「结果未确认」双态陈述（见 NotifyCopy），重试接应用内既有完成
  ///   路径（重复点击不记两次 PRO-AC-55；任务完成后调用方按 done 掩蔽本行）。
  Future<bool> hasPendingIntent(String todoId) async {
    for (final e in _readAll()) {
      if (e['todoId'] == todoId && e['status'] == 'intent') return true;
    }
    return false;
  }

  /// 收敛（只保留最近 [_maxEntries] 条 done；intent 永不全删——可恢复性）。
  List<Map<String, dynamic>> _compact(List<Map<String, dynamic>> entries) {
    if (entries.length <= _maxEntries) return entries;
    final intents = <Map<String, dynamic>>[
      ...entries.where((Map<String, dynamic> e) => e['status'] != 'done'),
    ];
    final done = <Map<String, dynamic>>[
      ...entries.where((Map<String, dynamic> e) => e['status'] == 'done'),
    ];
    // Pending intents are never evicted: they are the recovery source for an
    // interrupted completion. Only completed history is bounded. When there
    // are fewer than [_maxEntries] completed records, keep them all (calling
    // sublist with a negative start used to throw for 33 pending intents and
    // zero completed records).
    final completedToKeep = done.length <= _maxEntries
        ? done
        : done.sublist(done.length - _maxEntries);
    return <Map<String, dynamic>>[...intents, ...completedToKeep];
  }
}

/// 完成意图与待办必须使用同一目录，目录不可用时保留通知供重试。
Future<TodoCompleteJournal> defaultTodoCompleteJournal({
  TodoStore? store,
}) async {
  final raw = store?.rawStore;
  final directory = raw is FileRawStore
      ? raw.directory
      : await getApplicationDocumentsDirectory();
  return TodoCompleteJournal('${directory.path}/todo_complete_journal.json');
}

// ---------------------------------------------------------------------------
// 完成事务
// ---------------------------------------------------------------------------

/// 一次完成事务的**结果**（状态闭集见文件头；组件层按稳定串断言）。
class TodoCompleteOutcome {
  /// 构造结果。
  const TodoCompleteOutcome({
    required this.status,
    this.reason,
    this.generatedId,
    this.journalProtected = false,
  });

  /// 终态（completed / alreadyDone / staleNotification / notFound / failed /
  /// unconfirmed）。
  final String status;

  /// 机器原因码（稳定串；null = 无）。
  final String? reason;

  /// 重复任务生成的下一期 id（仅 completed 且原任务是重复任务时有值）。
  final String? generatedId;

  /// journal intent 是否已落（false = 本次无意图序保护，如实呈现）。
  final bool journalProtected;

  /// 是否成功语义（completed 或幂等 alreadyDone）。
  bool get ok => status == 'completed' || status == 'alreadyDone';
}

/// 通知可见面收尾口（完成成功后撤通知/刷新摘要；测试用 fake 替身）。
abstract class TodoCompleteNotifications {
  /// 撤掉该待办的子通知并重绘组摘要（§3.6：提交成功后才调）。
  Future<void> retireChild(String todoId);
}

/// 生产可见面（复用分组发布口的插件实例与台账）。
class RegistryTodoCompleteNotifications implements TodoCompleteNotifications {
  /// 构造（[publisher] 提供插件与台账维护面）。
  const RegistryTodoCompleteNotifications(this.publisher);

  /// 分组发布口（提供插件实例与可见台账维护面）。
  final GroupedTodoReminderPublisher publisher;

  @override
  Future<void> retireChild(String todoId) => publisher.retireChild(todoId);
}

/// 通知「完成」动作的**后台完成事务**（§3.6 全链；可注入供组件/集成测试）。
class TodoCompleteTransaction {
  /// 构造事务。
  TodoCompleteTransaction({
    required this.store,
    required this.journal,
    required this.notifications,
    this.now,
  });

  /// 权威 todo 存储（互斥提交的唯一入口 = 串行写队列）。
  final TodoStore store;

  /// 提交 journal。
  final TodoCompleteJournal journal;

  /// 可见面收尾口。
  final TodoCompleteNotifications notifications;

  /// 受控时钟（null = 真实时钟；单测注入）。
  final DateTime Function()? now;

  DateTime get _nowOrReal => (now ?? coreNow)();

  /// 执行一次「完成」动作（幂等；同 opId 至多一次有效转换）。
  Future<TodoCompleteOutcome> run({
    required String todoId,
    required int deadlineRevision,
    required int generation,
  }) async {
    if (todoId.isEmpty) {
      return const TodoCompleteOutcome(
        status: 'notFound',
        reason: 'payloadInvalid',
      );
    }
    final opId = todoCompleteOpId(todoId, deadlineRevision);
    // ── journal intent（写失败不阻断主链：权威库 already_done 状态机是主守卫；
    //    journalProtected=false 如实呈现，不假报有保护）。
    final journalOk = await journal.writeIntent(
      opId: opId,
      todoId: todoId,
      deadlineRevision: deadlineRevision,
      generation: generation,
    );

    // ── 串行队列内：重读权威库 → 校验 → 同一提交内完成 + 生成下一期（§3.6）。
    String? decision;
    String? generatedId;
    Map<String, dynamic> result;
    try {
      result = await store.mutate((List<Map<String, dynamic>> tasks) {
        final idx = tasks.indexWhere(
          (Map<String, dynamic> t) => t['id'] == todoId,
        );
        if (idx < 0) {
          decision = 'notFound'; // 已删除/不存在：不复活、不旁路（PRO-AC-56）。
          return null;
        }
        final task = tasks[idx];
        final currentRevision = todoNormalizeDeadlineRevision(
          task['deadlineRevision'],
        );
        if (currentRevision != deadlineRevision) {
          decision = 'staleNotification'; // 旧版本：不完成新版本（PRO-AC-54）。
          return null;
        }
        final ledger = task['ledger'];
        final currentGeneration = ledger is Map && ledger['generation'] is num
            ? (ledger['generation']! as num).toInt()
            : 0;
        if (generation != currentGeneration) {
          decision =
              'staleNotification'; // 旧 generation：诚实失效（§4.2 / PRO-AC-54）。
          return null;
        }
        if (task['done'] == true) {
          decision = 'alreadyDone'; // 已完成：幂等如实反馈（PRO-AC-55）。
          return null;
        }
        final r = todoCompleteTask(
          tasks,
          todoId,
          todoTodayIso(_nowOrReal),
          _nowOrReal,
        );
        if (r['ok'] != true) {
          decision = r['err'] == 'already_done' ? 'alreadyDone' : 'notFound';
          return null;
        }
        decision = 'completed';
        final list = List<Map<String, dynamic>>.of(
          r['tasks']! as List<Map<String, dynamic>>,
        );
        // ⚠️ **PA-2A：完成清零顺延计数**（设计第二章 §3.4 / §9 A8）——三条
        //   完成入口同源（命令层 `TodoCommands.complete` / 仓库层
        //   `PersistedTodoRepository.complete` / 本通知旁路），写法与清零范围
        //   保持一致：只清**被完成的这一条**（按 id 定位——`list` 是
        //   `todoUsableTasks` 过滤后的列表，下标与入参不保证一致）；下一期
        //   （生成或复用）的计数归它自己，不动。
        final completedIdx = list.indexWhere(
          (Map<String, dynamic> t) => t['id'] == todoId,
        );
        if (completedIdx >= 0) {
          list[completedIdx]['postponeCount'] = 0;
        }
        final generated = r['generated'];
        if (generated is Map) {
          // 下一期迁到 v2 形状（新 task、新 revision=1、无账——独立账，PRO-AC-28）。
          final gid = generated['id'] is String
              ? generated['id']! as String
              : null;
          final gidx = gid == null
              ? -1
              : list.indexWhere((Map<String, dynamic> t) => t['id'] == gid);
          if (gidx >= 0) {
            list[gidx] = todoMigrateTaskToV2(list[gidx])!;
            // ⚠️ **AD-031**：下一期**原样继承父代提醒配置**（父代 null → 子代
            //   null，不按新任务默认另配）。core_logic 的 spawn 不复制该字段
            //   → 在**落库点**补齐：命令层 `TodoCommands.complete`、仓库层
            //   `PersistedTodoRepository.complete` 与本处用**同一个**
            //   `todoNormalizeReminder` —— 三条生成路径（命令层/仓库层/通知旁路）
            //   同源，语义一致。
            final parentIdx = list.indexWhere(
              (Map<String, dynamic> t) => t['id'] == todoId,
            );
            list[gidx]['reminder'] = parentIdx < 0
                ? null
                : todoNormalizeReminder(list[parentIdx]['reminder']);
            generatedId = list[gidx]['id'] as String?;
          }
        }
        return list;
      });
    } on Object {
      // ── 结果不明 → **核对持久状态后再处理**（PRO-AC-52）：done → 如实已
      //    完成；未 done → 如实未确认（不假报成功也不咬定失败）。
      return _resolveAfterUnknown(todoId: todoId, journalOk: journalOk);
    }

    if (decision != null) {
      // fn 给出明确处置（含 no-write 的幂等/失效分支；mutate ok:false 是
      // 预期内的 null 返回，不是写失败）。
      switch (decision!) {
        case 'completed':
          if (result['ok'] != true) {
            // fn 判可写但提交失败（saveFailed）→ 明确失败（PRO-AC-52）。
            return TodoCompleteOutcome(
              status: 'failed',
              reason: result['reason'] as String? ?? 'saveFailed',
              journalProtected: journalOk,
            );
          }
          // ── 提交成功才：journal done + 撤通知/刷新摘要（§3.6 顺序）。
          await journal.markDone(opId);
          try {
            await notifications.retireChild(todoId);
          } on Object {
            // 刷新失败不反推业务失败，也不重新执行完成（§3.6）。
          }
          return TodoCompleteOutcome(
            status: 'completed',
            generatedId: generatedId,
            journalProtected: journalOk,
          );
        case 'alreadyDone':
          await journal.markDone(opId);
          return TodoCompleteOutcome(
            status: 'alreadyDone',
            journalProtected: journalOk,
          );
        case 'staleNotification':
          return TodoCompleteOutcome(
            status: 'staleNotification',
            reason: 'staleIdentity',
            journalProtected: journalOk,
          );
        case 'notFound':
          return TodoCompleteOutcome(
            status: 'notFound',
            reason: 'taskMissing',
            journalProtected: journalOk,
          );
      }
    }
    // fn 没给决策但 mutate 失败（读失败等）→ 明确失败。
    return TodoCompleteOutcome(
      status: 'failed',
      reason: result['reason'] as String? ?? 'saveFailed',
      journalProtected: journalOk,
    );
  }

  Future<TodoCompleteOutcome> _resolveAfterUnknown({
    required String todoId,
    required bool journalOk,
  }) async {
    try {
      final read = await store.loadState();
      if (TodoStore.isReadError(read.state)) {
        return TodoCompleteOutcome(
          status: 'unconfirmed',
          reason: 'readFailed',
          journalProtected: journalOk,
        );
      }
      for (final t in read.tasks) {
        if (t['id'] == todoId) {
          return t['done'] == true
              ? TodoCompleteOutcome(
                  status: 'alreadyDone',
                  journalProtected: journalOk,
                )
              : TodoCompleteOutcome(
                  status: 'unconfirmed',
                  reason: 'storeException',
                  journalProtected: journalOk,
                );
        }
      }
      return TodoCompleteOutcome(
        status: 'unconfirmed',
        reason: 'taskMissing',
        journalProtected: journalOk,
      );
    } on Object {
      return TodoCompleteOutcome(
        status: 'unconfirmed',
        reason: 'verifyFailed',
        journalProtected: journalOk,
      );
    }
  }
}

// ---------------------------------------------------------------------------
// 后台分发（共享回调注册口的**路由器**；todo / expiry / 划掉三路）
// ---------------------------------------------------------------------------

/// **通知后台回调的共享分发器**（批 9 S5）。
///
/// ⚠️ expiry 链（批 6）与 todo 链（批 9）共用**同一个**
///   `onDidReceiveBackgroundNotificationResponse` 注册位（插件一进程只有
///   一份后台句柄）→ 按 actionId 路由，互不误触：
///   · 划掉（dismissed）→ todo 台账维护（PRO-AC-60：仅移除显示）；
///   · `complete` → todo 后台完成事务（§3.6）；
///   · `ack` → expiry「知道了」（批 6 既有）。
///   ⚠️ 通知**正文点击**（actionId 为空）**不会**进后台回调——正文落点走
///     `onDidReceiveNotificationResponse`（NotificationInbox）。
@pragma('vm:entry-point')
void notificationBackgroundDispatcher(NotificationResponse response) {
  if (response.actionId == kHabitReminderActionId) {
    unawaited(handleHabitReminderBackgroundResponse(response));
    return;
  }
  switch (todoBackgroundRouteOf(response)) {
    case 'todoDismissed':
      final id = response.id;
      if (id != null) unawaited(_dismissedMaintenance(id));
      return;
    case 'todoComplete':
      todoCompleteActionBackgroundHandler(response);
      return;
    case 'expiryAck':
      notificationActionBackgroundHandler(response);
      return;
    default:
      // 其它 actionId → 不认识的动作不处理（不误 ack、不误完成）。
      return;
  }
}

/// 划掉的可见面维护（自举口；测试可走 [GroupedTodoReminderPublisher.handleDismissed]）。
Future<void> _dismissedMaintenance(int notificationId) async {
  try {
    final publisher = GroupedTodoReminderPublisher(
      prefs: await loadTodoSettingsPrefs(),
    );
    await publisher.handleDismissed(notificationId);
  } on Object {
    // 维护失败 → 台账/摘要可能短暂不一致；下次发布或对账重建（尽力而为面）。
  }
}

/// 后台响应的**路由闭集**（纯函数可断言；dispatcher 按它分派）。
///
/// · `todoDismissed` —— 划掉维护（仅移除显示，PRO-AC-60）；
/// · `todoComplete` —— 后台完成事务（§3.6）；
/// · `expiryAck` —— expiry「知道了」（批 6 既有；PRO-AC-40 不互吞）；
/// · `ignore` —— 其它（不认识的动作 / 正文点击不进后台链）。
String todoBackgroundRouteOf(NotificationResponse response) {
  if (response.notificationResponseType ==
      NotificationResponseType.notificationDismissed) {
    return 'todoDismissed';
  }
  if (response.actionId == kTodoCompleteActionId) return 'todoComplete';
  if (isAckActionResponse(response)) return 'expiryAck';
  return 'ignore';
}

/// 「完成」动作的**后台回调**（独立引擎 isolate；不得引用主 isolate 单例）。
@pragma('vm:entry-point')
void todoCompleteActionBackgroundHandler(NotificationResponse response) {
  final payload = TodoReminderPayload.tryParse(response.payload);
  if (payload == null) return; // 载荷不认识 → 不写、不撤（诚实不动）。
  unawaited(
    runTodoCompleteAction(
      todoId: payload.todoId,
      deadlineRevision: payload.deadlineRevision,
      generation: payload.generation,
    ),
  );
}

/// 生产执行体（自举存储 + journal + 可见面；扫完即弃）。
///
/// ⚠️ [store] / [journal] / [notifications] 可注入（分发集成测试与后台链单测
///   用；生产不传 = 全部自举）。
Future<TodoCompleteOutcome> runTodoCompleteAction({
  required String todoId,
  required int deadlineRevision,
  required int generation,
  TodoStore? store,
  TodoCompleteJournal? journal,
  TodoCompleteNotifications? notifications,
}) async {
  if (todoId.isEmpty) {
    return const TodoCompleteOutcome(
      status: 'notFound',
      reason: 'payloadInvalid',
    );
  }
  try {
    final resolvedStore =
        store ??
        (await bootstrapStorage()).backgroundSession?.service.todoStore;
    if (resolvedStore == null) {
      return const TodoCompleteOutcome(
        status: 'unconfirmed',
        reason: 'bootstrapFailed',
      );
    }
    final resolvedJournal =
        journal ?? await defaultTodoCompleteJournal(store: resolvedStore);
    final resolvedVisible =
        notifications ??
        RegistryTodoCompleteNotifications(
          GroupedTodoReminderPublisher(prefs: await loadTodoSettingsPrefs()),
        );
    final outcome =
        await TodoCompleteTransaction(
          store: resolvedStore,
          journal: resolvedJournal,
          notifications: resolvedVisible,
        ).run(
          todoId: todoId,
          deadlineRevision: deadlineRevision,
          generation: generation,
        );
    return outcome;
  } on Object {
    return const TodoCompleteOutcome(
      status: 'unconfirmed',
      reason: 'bootstrapFailed',
    );
  }
}
