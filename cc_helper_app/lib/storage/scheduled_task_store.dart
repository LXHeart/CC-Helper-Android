// ============================================================================
// storage/scheduled_task_store.dart —— 定时任务中心独立键存储（P1-C · PA-2B）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//     §2「新增」表（`ScheduledTaskStore` 一行）、§3 步骤 1、§4 测试行 1；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第四章 §3.1（数据模型 :551-564）、§3.2（触发规则与「读侧投影不落盘」
//     :559/:574）、§3.3（草稿进程内内存、不落库 :582）、§7（存储键 :639）；
//     总则「不说谎」（读失败不伪装空）与「分层与存储纪律」。
//
// 【键与信封】
//   · 键 = `StorageKeys.scheduledTasks`（值
//     `shelf-life-manager-v1_scheduled_tasks`；独立键：不进主信封；
//     进导出备份、归清空全部的槽位表管 —— 接线分别在步骤 3 / 步骤 4）。
//   · 信封（JSON 文本，经 `RawStore` 原子写）：
//       {version: 1, tasks: [ScheduledTaskRecord.toMap(), ...], updatedAt}
//     · `tasks` = 用户确认后的定时任务；**不含会话草稿**（草稿只在内存里，
//       见下「会话草稿」）；
//     · 单条形状见 `core_logic/scheduled_task/scheduled_task.dart`；
//     · **`nextRunAt` 不在信封里**：下次执行时间是读侧投影（设计 :559），
//       由 `next_scheduled_run.dart` 按触发规则现算，本层不写这个键。
//
// 【读侧分态】`empty` / `ok` / `corrupted` / `badVersion` / `ioError`（照
//   `ScheduleStore` 的信封读盘纪律）：空 ≠ 损坏 ≠ 版本不认识 ≠ IO 错误；
//   一条任务解不出来（身份字段 / 取值域 / 触发规则不合法、id 重复）→
//   **整份判 `corrupted`**，不静默丢条目。
//
// 【损坏不静默清空】`loadState` 只读不写：坏档原样留在盘上（这就是「留副本」
//   —— 不删、不覆盖、不改成空信封）；`mutate` 遇读失败一律 `readFailed`、
//   **不写**（否则会整份覆盖坏档）。用户侧提示与「另存副本」的既有机制
//   （`StorageKeys.corrupted`）归数据中心 / 清空链路，本层不越权改盘。
//
// 【会话草稿】照 `TodoStore` 的 `drafts` 表先例（`storage_service.dart` 的
//   `getDraft` / `setDraft` / `deleteDraft` / `clearDrafts`）：进程内内存、
//   **不落盘**（设计 §3.3 :582「草稿进程内内存，不落库」）；`clear()` 一并作废。
//   草稿的内容形状由命令层 / 工具层定（步骤 7），本层只提供「一格一格」的
//   存取，不解释草稿。
//
// 【写纪律】与 `TodoStore.mutate` / `DailyPlanStore.mutate` 同款：
//   排既有写队列 → `RawStore.transaction`（跨引擎文件锁 —— 步骤 5 的到点
//   检查会在后台 isolate 里写同一个键，队列只在进程内串行，不够）→
//   读 → 改 → 写；写失败如实回码、不发 onChanged；`onChanged` 在队列临界段
//   之外发（此刻盘上已是新值）。
//
// 【不在本文件】导出备份接线（步骤 3）、清空槽与 journal（步骤 4）、
//   到点执行（步骤 5）、工具与命令层（步骤 7）、界面（步骤 8）。
// ============================================================================

import 'dart:convert';

import '../core_logic/core/core.dart' show coreNow;
import '../core_logic/scheduled_task/scheduled_task.dart'
    show ScheduledTaskRecord;
import 'envelope.dart';
import 'queue.dart';
import 'raw_store.dart';

/// 定时任务信封的结构版本（当前 **1**）。
///
/// 新增独立键不带历史数据 → 没有迁移链；将来加字段时按「可解析的旧格式
/// 照常读、下次写入落新版本」或「加可选字段不递版本」两条先例择一。
const int kScheduledTaskVersion = 1;

/// 定时任务读盘结果（五态；读取失败不与「没有任务」混同）。
class ScheduledTaskReadResult {
  /// 构造读盘结果。
  const ScheduledTaskReadResult({
    required this.state,
    required this.tasks,
    this.envelope,
  });

  /// 状态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 任务（只在 `ok` 时有内容）。
  final List<ScheduledTaskRecord> tasks;

  /// 存储信封的可用副本（`empty` / `ok` 时有；读不出来 → null）。
  final Map<String, dynamic>? envelope;
}

/// 定时任务存储层（独立键 [StorageKeys.scheduledTasks]；版本 1）。
///
/// 口径同 `ScheduleStore`：单列表独立键；**静默丢条目 = 损坏**；写路径唯一
/// 入口是 [mutate]（读 → 改 → 写，串行写队列 + 跨引擎事务）。
class ScheduledTaskStore {
  /// 构造定时任务存储层。
  ScheduledTaskStore({required this.rawStore, WriteQueue? queue})
    : queue = queue ?? SerialWriteQueue();

  /// 底层原始存储。
  final RawStore rawStore;

  /// 定时任务独立键。
  static const String key = StorageKeys.scheduledTasks;

  /// 信封结构版本（= [kScheduledTaskVersion]）。
  static const int version = kScheduledTaskVersion;

  /// 「读不出来」判定（**页面层只能用这一个**；口径同 `ScheduleStore.isReadError`）。
  static bool isReadError(String state) => !(state == 'ok' || state == 'empty');

  /// 串行写队列（与主库 / todo 共用一条链）。
  final WriteQueue queue;

  /// **变更回调**（真写成功才发；口径同 `ScheduleStore.onChanged`）。
  void Function()? onChanged;

  /// 会话草稿表（**进程内内存、不落盘**；照 `TodoStore` 的 `drafts` 表先例）。
  final Map<String, Object?> _drafts = <String, Object?>{};

  /// 取一份会话草稿（**没有就是 null**）。
  Object? getDraft(String draftKey) => _drafts[draftKey];

  /// 存一份会话草稿（同 key 覆盖；**不产生盘上键**）。
  void setDraft(String draftKey, Object? draft) {
    _drafts[draftKey] = draft;
  }

  /// 删掉一份会话草稿（**只删这一格**）。
  void deleteDraft(String draftKey) {
    _drafts.remove(draftKey);
  }

  /// 清空整张会话草稿表（**不依赖页面栈** → 栈外残留的草稿也一并作废）。
  void clearDrafts() {
    _drafts.clear();
  }

  /// 读盘 + 状态（五态；**静默丢条目 = 损坏**）。
  Future<ScheduledTaskReadResult> loadState() async {
    final raw = await _readRaw();
    if (raw.state == RawReadState.absent) {
      return ScheduledTaskReadResult(
        state: 'empty',
        tasks: const <ScheduledTaskRecord>[],
        envelope: emptyEnvelope(),
      );
    }
    if (raw.state == RawReadState.ioError) {
      return const ScheduledTaskReadResult(
        state: 'ioError',
        tasks: <ScheduledTaskRecord>[],
      );
    }
    Object? parsed;
    var broken = false;
    try {
      final value = raw.value;
      parsed = value is String ? jsonDecode(value) : value;
    } on Object {
      broken = true; // JSON 解析失败 = 数据坏了
    }
    List<dynamic>? list;
    if (!broken) {
      if (parsed is Map && parsed['tasks'] is List) {
        list = parsed['tasks'] as List<dynamic>;
      } else {
        broken = true; // 合法 JSON ≠ 合法定时任务数据（结构不对 = 坏了）
      }
    }
    if (broken) {
      return const ScheduledTaskReadResult(
        state: 'corrupted',
        tasks: <ScheduledTaskRecord>[],
      );
    }
    if (parsed is Map && parsed['version'] != null) {
      final versionRaw = parsed['version'];
      final n = versionRaw is num ? versionRaw.toInt() : -1;
      if (n != kScheduledTaskVersion) {
        return const ScheduledTaskReadResult(
          state: 'badVersion',
          tasks: <ScheduledTaskRecord>[],
        );
      }
    }
    final out = <ScheduledTaskRecord>[];
    final ids = <String>{};
    for (final entry in list!) {
      final task = ScheduledTaskRecord.decode(entry);
      if (task == null) {
        // ⚠️ **静默丢条目 = 损坏**（不许把「丢了一条」说成「正常」）。
        return const ScheduledTaskReadResult(
          state: 'corrupted',
          tasks: <ScheduledTaskRecord>[],
        );
      }
      if (!ids.add(task.id)) {
        return const ScheduledTaskReadResult(
          state: 'corrupted',
          tasks: <ScheduledTaskRecord>[],
        );
      }
      out.add(task);
    }
    final updatedAt = (parsed is Map && parsed['updatedAt'] is num)
        ? (parsed['updatedAt']! as num).toInt()
        : 0;
    return ScheduledTaskReadResult(
      state: 'ok',
      tasks: out,
      envelope: <String, dynamic>{
        'version': kScheduledTaskVersion,
        'tasks': out.map((ScheduledTaskRecord t) => t.toMap()).toList(),
        'updatedAt': updatedAt,
      },
    );
  }

  /// 空信封（**合法空态**，不是错误态）。
  static Map<String, dynamic> emptyEnvelope() => <String, dynamic>{
    'version': kScheduledTaskVersion,
    'tasks': <dynamic>[],
    'updatedAt': 0,
  };

  /// 导出信封（**备份的 `scheduledTasks` 键**；字段名与本地存储同构）。
  ///
  /// ⚠️ **形状声明（供 PA-3A 逐键写链消费）**：`{version: 1, tasks: [...],
  ///   updatedAt: int}` —— 与盘上存储信封逐个字段同构，`tasks` 的每一条就是
  ///   [ScheduledTaskRecord.toMap] 的原样输出。
  /// ⚠️ `exportBackup`（步骤 3）已把它直接挂到备份负载的 `scheduledTasks`
  ///   键上；**恢复编排归 PA-3A**：其逐键写链按本形状把 `tasks` 逐条写回
  ///   [key]（`updatedAt` 原样带回），本层**不提供恢复入口**、不做落盘。
  /// ⚠️ **不含 `nextRunAt`**（读侧投影不落盘，设计 §3.1 :559）。
  static Map<String, dynamic> exportEnvelope(
    List<ScheduledTaskRecord> tasks, {
    required int updatedAt,
  }) => <String, dynamic>{
    'version': kScheduledTaskVersion,
    'tasks': tasks.map((ScheduledTaskRecord t) => t.toMap()).toList(),
    'updatedAt': updatedAt,
  };

  /// **读 → 改 → 写**（写路径唯一入口；纪律同 `ScheduleStore.mutate`）。
  ///
  /// 返回 `{ok, reason, tasks}`；`reason` ∈ {`""`, `readFailed`, `notFound`,
  /// `saveFailed`}。`fn` 返回 null = 本次不写（`notFound`，语义同待办 / 日程：
  /// 目标条目不在，调用方据此回报「没找到」）。
  Future<Map<String, dynamic>> mutate(
    List<ScheduledTaskRecord>? Function(List<ScheduledTaskRecord> tasks) fn,
  ) async {
    final result = await queue.submit<Map<String, dynamic>>(() async {
      try {
        return await rawStore.transaction<Map<String, dynamic>>(() async {
          final r = await loadState();
          if (isReadError(r.state)) {
            return <String, dynamic>{
              'ok': false,
              'reason': 'readFailed',
              'tasks': <ScheduledTaskRecord>[],
            };
          }
          List<ScheduledTaskRecord>? next;
          try {
            next = fn(r.tasks);
          } on Object {
            return <String, dynamic>{
              'ok': false,
              'reason': 'saveFailed',
              'tasks': <ScheduledTaskRecord>[],
            };
          }
          if (next == null) {
            return <String, dynamic>{
              'ok': false,
              'reason': 'notFound',
              'tasks': <ScheduledTaskRecord>[],
            };
          }
          final ok = await _write(next);
          return <String, dynamic>{
            'ok': ok,
            'reason': ok ? '' : 'saveFailed',
            'tasks': ok ? next : <ScheduledTaskRecord>[],
          };
        });
      } on Object {
        // 事务失败（锁等待超时 / IO / 回调异常）：结果不明 → **不谎报成功**。
        return <String, dynamic>{
          'ok': false,
          'reason': 'saveFailed',
          'tasks': <ScheduledTaskRecord>[],
        };
      }
    });
    // ⚠️ **真写成功才发变更信号**，且**在队列临界段之外发**（此刻盘上已是新值）。
    if (result['ok'] == true) onChanged?.call();
    return result;
  }

  /// 写回（独立键 + 带版本号；原子替换由 `RawStore` 保证）。
  Future<bool> _write(List<ScheduledTaskRecord> tasks) {
    final envelope = exportEnvelope(
      tasks,
      updatedAt: coreNow().millisecondsSinceEpoch,
    );
    return rawStore.write(key, jsonEncode(envelope));
  }

  /// 清空（**只删定时任务那一个键**；其余域与密钥不受影响）。
  ///
  /// ⚠️ 清空全部（`clearSlots`）走槽位表直接删键，不经过本方法；本方法是
  ///   模块级清空入口（口径同 `TodoStore.clear`）：清空 journal 在途 → 不删
  ///   （返回 false），避免把在途 undo 覆盖掉。
  Future<bool> clear() async {
    final ok = await queue.submit<bool>(() async {
      try {
        return await rawStore.transaction<bool>(() async {
          final journal = await rawStore.read(StorageKeys.clearUndo);
          if (journal.state != RawReadState.absent) return false;
          return rawStore.remove(key);
        });
      } on Object {
        return false;
      }
    });
    if (ok) {
      clearDrafts();
      onChanged?.call();
    }
    return ok;
  }

  /// 读一次原始值（读抛异常不等于键不存在 → 如实报读不出来）。
  Future<RawRead> _readRaw() async {
    try {
      return await rawStore.read(key);
    } on Object {
      return const RawRead(RawReadState.ioError);
    }
  }
}
