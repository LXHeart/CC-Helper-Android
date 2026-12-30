// ============================================================================
// storage/storage_service.dart —— 存储编排层（`storage.js` 的语义对照重写）
// 2026-12-05：个人记忆独立信封加入导出（15 键）与清空（8 槽，journal v3）。
// 2026-12-09：P0-5 对话历史加入导出（16 键；去图片数据、去密钥，上限见 chat_backup.dart）。
// 2026-12-10：P1-1 日程加入导出（17 键）。
// 2026-12-10（P1-4）：睡眠独立信封加入导出（20 键）与清空（12 槽，journal v6）。
// 2026-12-10（P1-3）：记账预算与订阅独立信封加入导出（21 键）与清空（13 槽，journal v7）。
// 2026-12-13（P1-A · PA-2A）：每日规划草稿独立键加入清空（14 槽，journal v8）；
//   它不进导出备份 → 导出仍 21 键。
// 2026-12-14（P1-C · PA-2B）：定时任务独立键加入导出（21 键 → 22 键）与清空
//   （14 槽 → 15 槽，journal v8 → v9；本批只做导出侧，恢复编排归 PA-3A）。
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2（`storage.js`（926 行） +
//       `storage-runtime.js`（100 行）→ `storage/` **语义对照重写**，非逐行翻译）
//       + §3 C-1「七模块存储信封 Dart schema」+ §2.4「RawStore 抽象 + 三态 +
//       sameRaw + maintenance gate 语义原样」。
//
// 【映射来源】tool/l1_golden/source/utils/storage.js（历史存储语义兼容快照）
// 【护栏】tool/l1_golden/fixtures/storage.json ⇄ test/l1_golden/
//
// 【重写说明（JS Promise 队列 → Dart async）】
//   · JS 的 `wx.setStorage`（异步）+ `wx.setStorageSync`（同步）→ Dart 的
//     `RawStore.write`（异步）+ 同键再写（影子键）。**顺序语义保留**：
//     主键成功 → 才写影子键（这是「可保证的事实」，不是「意图」）。
//   · JS 的 `writeChain`（Promise 链）→ Dart 的 `SerialWriteQueue`（串行队列）。
//   · JS 的 `runtime`（maintenance gate）→ Dart 的 `MaintenanceGate`。
//
// 【核心纪律（照搬，勿改）】
//   ① **零同步布尔回滚** —— 一切写盘都走 async，成功/失败分支分别处理；
//   ② **回滚是快照式** —— 取**操作前**的值，不靠自减；
//   ③ **读盘四态**（待办）/ **五态**（主库）：空 ≠ 损坏 ≠ 版本不认识 ≠ IO 错误；
//   ④ **坏结构也是「数据损坏」** —— 留副本 + 提示，**不静默清空用户真实数据**；
//   ⑤ **清空全部必须连 `_corrupted` 副本一起删**（隐私承诺）；
//   ⑥ **业务备份为 24 键，文件存储另有 settings**（L1 的 11 键 + 13 个追加键）。**todo 读失败 → 整体导出失败**
//      （不得以空数组冒充完整备份）。
//      ⚠️ **批 9（§2.6）**：12 键 → **14 键**（+ `notes` + `habits`，AD-020）；
//        notes / habits 任一读失败 → **整体导出失败**（不以空数组冒充，AUX-AC-23）。
//      ⚠️ **P1-3**：20 键 → **21 键**（+ `ledgerBudget`；读失败同样整体失败）。
//      ⚠️ **P1-C（PA-2B）**：21 键 → **22 键**（+ `scheduledTasks`；读失败 /
//        损坏 / 版本不认识 → **整体导出失败** `scheduledTasksReadFailed`）。
//   ⑦ **批 9（AD-020 / AD-029①）**：笔记、习惯 = **独立键信封**（NotesStore /
//      HabitsStore），与主信封、todo **共用同一条写队列**；跨 isolate 互斥**不加
//      文件锁**（按「重读权威 + 队列内存在性检查」收敛，AD-029①）。
//      ⚠️ **收窄（批 12 + 2026-12-06 方向 C 复审修复）**：todo / habits 的
//        mutate 整段读改写改包 `rawStore.transaction`（跨引擎文件锁）——
//        小组件 headless 每次广播起新引擎，旧口径拦不住两个引擎并发
//        读改写互相覆盖（打卡静默丢失）；主信封 / notes 仍按 AD-029① 队列收敛。
// ============================================================================

import 'dart:async' show FutureOr;
import 'dart:convert';
import 'dart:math';
import 'dart:io' show Directory;

import 'package:flutter/foundation.dart';

import '../core_logic/core/core.dart';
import '../core_logic/ledger/budget.dart'
    show
        budgetCustomPeriodKey,
        budgetIsMonthKey,
        budgetIsPeriod,
        budgetIsWeeklyFirstDueDate,
        budgetPendingBillId,
        budgetPendingBillIdForDate,
        budgetPeriodTypeCustom,
        budgetPeriodTypeMonth,
        budgetRangeOf,
        budgetRangesOverlap;
import '../core_logic/ledger/ledger.dart'
    show ledgerIsCategory, ledgerIsReadableEntries;
import '../core_logic/record_image_names.dart';
import '../core_logic/todo/todo.dart';
import '../core_logic/weight/weight.dart';
import '../memory/personal_memory_store.dart';
import '../memory/preference_store.dart';
import '../memory/weekly_summary_store.dart';
import 'change_signal.dart';
import 'chat_backup.dart';
import 'file_raw_store.dart';
import 'image_bundle.dart';

import 'package:path_provider/path_provider.dart';

import 'cross_domain_link.dart';
import 'daily_plan_store.dart';
import 'device_id.dart';
import 'envelope.dart';
import 'maintenance_gate.dart';
import 'memory_raw_store.dart';
import 'outreach_state.dart';
import 'migrate.dart';
import 'queue.dart';
import 'raw_store.dart';
import 'restore_snapshot.dart';
import 'settings_backup.dart';
import 'scheduled_task_store.dart';

/// 存储追踪开关（**编译期常量**；`--dart-define=kStorageTrace=true` 才开）。
///
/// ⚠️ **默认全静**：不开时所有探针**一行都不输出**（release 也不噪声）。
/// ⚠️ **只在复跑取证时开**（D-B3-04 归因；架构裁定 §2.3）。
const bool kStorageTraceEnabled = bool.fromEnvironment('kStorageTrace');

/// 删除与后台读改写共用事务，防止清空成功后在途写重新创建旧信封。
Future<bool> _clearStoredKey(RawStore store, WriteQueue queue, String key) =>
    queue.submit<bool>(() async {
      try {
        return await store.transaction(() async {
          final journal = await store.read(StorageKeys.clearUndo);
          if (journal.state != RawReadState.absent) return false;
          return store.remove(key);
        });
      } on Object {
        return false;
      }
    });

/// 门控追踪输出（**一行一条**；经 `adb logcat -s flutter` 采集）。
///
/// ⚠️ **用 [debugPrint] 不用 `print`**（裁定 §2.3：`print` 在 release AOT 里不受控）。
void storageTrace(String tag, String message) {
  if (!kStorageTraceEnabled) return;
  debugPrint('[storage-trace][$tag] $message');
}

/// 信封里某个集合的长度（**读不出来 → -1**；探针用）。
int _traceLen(Object? raw) => raw is List ? raw.length : -1;

/// 存储键常量（**与小程序一致，不新造**）。
///
/// ⚠️ **批 7 · D-B7-01（键名归一）**：本类原先**另抄了一份**键名字面量
///   （与 `envelope.dart` 的 `StorageKeys` 各写一份 → 两套会漂移；
///   批 7 逐槽核对时**真的漂了**：密钥键差了一个下划线 → 清空全部没清掉密钥）。
///   现**全部改为引用 [StorageKeys]** → **键名只有一处真相**，
///   本类保留只为**不破坏既有调用方**（测试与工具层按 `StorageKeys2.*` 取键）。
///   ⚠️ 新增键一律加到 `envelope.dart` 的 [StorageKeys]，**不在这里另抄**。
class StorageKeys2 {
  const StorageKeys2._();

  /// 主键。
  static const String main = StorageKeys.main;

  /// 偏好影子键（主键整份损坏时用它把用户的关键选择救回来）。
  static const String prefs = StorageKeys.prefsShadow;

  /// 损坏副本（检测到主键损坏时留一份供事后诊断）。
  static const String corrupted = StorageKeys.corrupted;

  /// 清空 undo journal。
  static const String clearUndo = StorageKeys.clearUndo;

  /// 待办独立键。
  static const String todo = StorageKeys.todo;

  /// 密钥键（**旧清空日志第 3 槽**；与 JS `ai.KEY_STORAGE` 逐字一致）。
  static const String aiKey = StorageKeys.aiKey;
}

/// 清空全部的**槽位表**（照搬 `storage.js` 的 `CLEAR_SLOTS`，:561-564）。
///
/// ⚠️ **顺序即语义**：先删主键、后删附属（**不得先删附属再删主键**）。
/// ⚠️ **journal 键不属本表**（它是 undo 记录，不是被清的数据）。
/// v10 纳入当前对话与归档，密钥仅用于兼容旧日志。
class ClearSlot {
  /// 构造槽位。
  const ClearSlot(this.slot, this.key);

  /// 槽位名（失败上报用；与 JS 的 `slot` 同名）。
  final String slot;

  /// 存储键。
  final String key;
}

/// 清空全部的 16 个固定槽，归档正文根据本机归档索引追加。
///
/// ⚠️ **P1-2**：在尾部追加 `preferences` / `weeklySummaries` 两槽
///   （**顺序即语义**：先删主键、后删附属，新槽追加在尾部 → 旧槽的
///   **下标与顺序原样保留**；在途 v4 journal 仍按自身 entries 还原）。
/// ⚠️ **P1-4**：`sleep` 一槽插在 `habits` 之后、`personalMemory` 之前
///   （睡眠独立键整键清空；在途 v5 journal 仍按自身 entries 还原）。
/// ⚠️ **P1-3**：尾部追加 `ledgerBudget` 一槽（预算 / 订阅独立键整键清空，
///   **账目记录本身不动**；在途 v6 journal 仍按自身 entries 还原）。
///
/// ⚠️ **批 9（AD-019/AD-020 · 工程设计 §2.6）**：5 槽 → **7 槽**
///   （追加 `notes` / `habits` 两个独立键；**顺序即语义**：先删主键、后删附属，
///   新槽追加在尾部 → 旧槽的**下标与顺序原样保留**）。
/// ⚠️ **P1-1**：8 槽 → **9 槽**（在 `personalMemory` 后追加 `schedule`，
///   journal 版本 3 → **4**，v3 槽位名表见 [kClearJournalV3SlotNames]）。
/// ⚠️ **P1-3**：12 槽 → **13 槽**（追加 `ledgerBudget`；同上追加在尾部，
///   journal 版本 6 → **7**，v6 槽位名表见 [kClearJournalV6SlotNames]）。
/// ⚠️ **P1-A（PA-2A）**：13 槽 → **14 槽**（尾部追加 `dailyPlan`；每日规划
///   草稿独立键整键清空 —— 草稿含当日计划事实，2026-12-11 开工确认拍板
///   「新增清空槽」；它**不进导出备份**，只进清空槽。同上追加在尾部，
///   journal 版本 7 → **8**，v7 槽位名表见 [kClearJournalV7SlotNames]）。
/// ⚠️ **P1-C（PA-2B）**：14 槽 → **15 槽**（尾部追加 `scheduledTasks`；定时
///   任务独立键整键清空 —— **只清任务表本身**，待办 / 日程 / 物品的提醒位
///   仍按各自的槽与主键清理）。同上追加在尾部，journal 版本 8 → **9**，
///   v8 槽位名表见 [kClearJournalV8SlotNames]）。
/// ⚠️ **AD-014 保留偏好原则不变**：`prefs` 影子仍在槽位表里（数据确实清掉），
///   成功后由 `_finishCleared` 把**保留的偏好**重写回影子（D-B8-02）。
const List<ClearSlot> clearSlots = <ClearSlot>[
  ClearSlot('main', StorageKeys.main),
  ClearSlot('prefs', StorageKeys.prefsShadow),
  ClearSlot('todo', StorageKeys.todo),
  ClearSlot('corrupted', StorageKeys.corrupted),
  ClearSlot('notes', StorageKeys.notes),
  ClearSlot('habits', StorageKeys.habits),
  ClearSlot('sleep', StorageKeys.sleep),
  ClearSlot('personalMemory', StorageKeys.personalMemory),
  ClearSlot('schedule', StorageKeys.schedule),
  ClearSlot('preferences', StorageKeys.preferences),
  ClearSlot('weeklySummaries', StorageKeys.weeklySummaries),
  ClearSlot('ledgerBudget', StorageKeys.ledgerBudget),
  ClearSlot('dailyPlan', StorageKeys.dailyPlan),
  ClearSlot('scheduledTasks', StorageKeys.scheduledTasks),
  ClearSlot('chat', StorageKeys.chat),
  ClearSlot('chatArchives', StorageKeys.chatArchiveIndex),
];

/// v10 的固定槽后跟归档正文。旧版本只按各自的槽位表回滚。
const int kClearJournalVersion = 10;

/// v9 最后一个槽为定时任务。
const List<String> kClearJournalV9SlotNames = [
  ...kClearJournalV8SlotNames,
  'scheduledTasks',
];

/// 最早支持的清空记录。
const int kClearJournalLegacyVersion = 1;

/// 历史槽位必须逐一同序匹配。v6 在习惯与个人记忆之间插入了睡眠。
const List<String> kClearJournalLegacySlotNames = [
  'main',
  'prefs',
  'aiKey',
  'todo',
  'corrupted',
];

/// v2 新增笔记和习惯。
const List<String> kClearJournalV2SlotNames = [
  ...kClearJournalLegacySlotNames,
  'notes',
  'habits',
];

/// v3 新增个人记忆。
const List<String> kClearJournalV3SlotNames = [
  ...kClearJournalV2SlotNames,
  'personalMemory',
];

/// v4 新增日程。
const List<String> kClearJournalV4SlotNames = [
  ...kClearJournalV3SlotNames,
  'schedule',
];

/// v5 新增偏好和周报。
const List<String> kClearJournalV5SlotNames = [
  ...kClearJournalV4SlotNames,
  'preferences',
  'weeklySummaries',
];

/// v6 按当时的顺序保留十二个槽位。
const List<String> kClearJournalV6SlotNames = [
  ...kClearJournalV2SlotNames,
  'sleep',
  'personalMemory',
  'schedule',
  'preferences',
  'weeklySummaries',
];

/// v7 新增预算。
const List<String> kClearJournalV7SlotNames = [
  ...kClearJournalV6SlotNames,
  'ledgerBudget',
];

/// v8 新增每日规划。
const List<String> kClearJournalV8SlotNames = [
  ...kClearJournalV7SlotNames,
  'dailyPlan',
];

/// 提醒阈值的合法闭集（只有这四个值合法）。
const List<int> storageThresholdSet = <int>[3, 7, 15, 30];

// 设备同步、重复任务及规划关联仍需内部标识。移除纯展示用的录入方式与修改标记。
Map<String, dynamic> _businessFields(Map<String, dynamic> row) => {
  for (final field in row.entries)
    if (field.key != 'edited' &&
        (field.key != 'source' ||
            !const {
              'manual',
              'chat',
              'voice',
              'image',
              'text',
            }.contains(field.value)))
      field.key: field.value,
};
void _stripEntryMetadata(Map<String, dynamic> payload) {
  for (final key in ['ledgerEntries', 'weights', 'items', 'tasks']) {
    final list = payload[key];
    if (list is List)
      payload[key] = [
        for (final row in list)
          if (row is Map<String, dynamic>) _businessFields(row) else row,
      ];
  }
}

/// 主信封列表键 → **变更作用域**（**分域刷新**；D-B7-02）。
///
/// ⚠️ **只有一处映射**：模块级清空（`clearEnvelopeCollection`）据此声明
///   「我只动了这一个域」→ 读侧**只重算那一个域**（其余域保持原缓存）。
/// ⚠️ **不认识的键 → 保守取 `all`**（宁可多刷，不可漏刷）。
StorageChangeScope envelopeKeyScope(String key) {
  switch (key) {
    case 'items':
      return StorageChangeScope.expiry;
    case 'weights':
      return StorageChangeScope.weight;
    case 'ledgerEntries':
      return StorageChangeScope.ledger;
    default:
      return StorageChangeScope.all;
  }
}

/// 主库读盘状态。
class StorageReadState {
  /// 构造读盘结果。
  const StorageReadState({
    required this.state,
    required this.writable,
    required this.corrupted,
    required this.deviceIdFresh,
    this.db,
    this.raw,
    this.moduleErrors = const <String, String>{},
    this.loadError = false,
  });

  /// 读盘状态：`ok` / `empty` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 是否允许写入。
  final bool writable;

  /// 是否走了损坏分支。
  final bool corrupted;

  /// 本次加载**新生成**了设备标识（调用方必须立刻落盘，否则下次冷启动会再生成）。
  final bool deviceIdFresh;

  /// 库对象（损坏且不可写时为 null）。
  final Map<String, dynamic>? db;

  /// 原始内容（损坏时带出来，供留副本用）。
  final Object? raw;

  /// 模块级错误（`weights` / `ledgerEntries` 结构非法时记一笔）。
  final Map<String, String> moduleErrors;

  /// 是否读失败（界面据此显示「读取失败」而不是空态）。
  final bool loadError;
}

/// 清空结果（结构化；**不谎报清空完成**）。
class StorageClearResult {
  /// 构造清空结果。
  const StorageClearResult({
    required this.ok,
    required this.mainDeleted,
    required this.status,
    required this.reason,
    this.failures = const <String>[],
    this.recoveryRequired = false,
    this.reportCount,
  });

  /// 是否清空成功。
  final bool ok;

  /// 主键是否已删（= 清空是否完成）。
  final bool mainDeleted;

  /// 状态：`cleared` / `failed` / `busy` / `recoveryRequired` / `outcomeUnknown`。
  final String status;

  /// 原因码。
  final String reason;

  /// 失败项（键名 / slot 名）。
  final List<String> failures;

  /// 是否需要进恢复态。
  final bool recoveryRequired;

  /// 清空前的物品数（用于如实上报「清掉了 N 件」）。
  final int? reportCount;
}

/// 备份结果（含可选 settings 信封，含定时任务、联动记录和归档话题）。
class StorageBackupResult {
  /// 构造备份结果。
  const StorageBackupResult({
    this.missingImages = const [],
    required this.ok,
    this.json,
    this.reason,
    this.todoState,
    this.notesState,
    this.habitsState,
    this.chatTruncated = false,
    this.chatTextTruncated = false,
    this.chatListTruncated = false,
    this.chatArchiveTruncation = ChatArchiveTruncation.none,
    this.scheduleState,
    this.sleepState,
    this.ledgerBudgetState,
    this.scheduledTasksState,
  });

  /// 是否成功。
  final bool ok;

  /// 每个缺失的图片引用对应一条记录说明。
  final List<String> missingImages;

  /// 业务与设置 JSON 文本。
  final String? json;

  /// 失败原因（`todoReadFailed` / `notesReadFailed` / `habitsReadFailed` /
  /// `chatReadFailed` / `scheduleReadFailed` / `sleepReadFailed` /
  /// `ledgerBudgetReadFailed` / `scheduledTasksReadFailed` /
  /// `crossDomainLinksReadFailed` / `chatArchivesReadFailed` / `itemsReadFailed` / `mainReadFailed` / `exportFailed`）。
  final String? reason;

  /// 待办读盘状态（排查用）。
  final String? todoState;

  /// 笔记读盘状态（排查用；批 9）。
  final String? notesState;

  /// 习惯读盘状态（排查用；批 9）。
  final String? habitsState;

  /// 对话历史是否因正文、条数或体积上限被截断（成功时才有意义）。
  final bool chatTruncated;

  /// 单条正文超过上限，实际发生了文字截断。
  final bool chatTextTruncated;

  /// 因条数或体积限制丢弃整条消息。
  final bool chatListTruncated;

  /// 归档是否因整个键的体积上限遗漏部分或全部话题。仅超过 10 个不算体积截断。
  final ChatArchiveTruncation chatArchiveTruncation;

  /// 是否因体积限制丢弃过整话题。
  bool get chatArchivesTruncated =>
      chatArchiveTruncation != ChatArchiveTruncation.none;

  /// 日程读盘状态（排查用；P1-1）。
  final String? scheduleState;

  /// 睡眠读盘状态（排查用；P1-4）。
  final String? sleepState;

  /// 记账闭环读盘状态（排查用；P1-3）。
  final String? ledgerBudgetState;

  /// 定时任务读盘状态（排查用；P1-C · PA-2B）。
  final String? scheduledTasksState;
}

/// 读取文件后先解码，解析失败或顶层非对象均交给恢复入口按 invalidBackup 拒绝。
Map<String, dynamic>? decodeBackupJson(String text) {
  try {
    final decoded = jsonDecode(text);
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// 已通过某个域读侧校验的值。写入与确认摘要共用同一份归一化结果。
class RestoreValue {
  /// [value] 只交还给本键处理器，不进入用户可见结果。
  const RestoreValue(
    this.value,
    this.count, {
    this.truncated = false,
    this.textTruncated = false,
    this.listTruncated = false,
    this.archiveIds = const <String>[],
  });

  /// 归档处理器将要写入的话题 id，快照必须同时记录新增键的缺席状态。
  final List<String> archiveIds;

  /// 规范化后的数据。
  final Object value;

  /// 实际可恢复条数，允许为零。
  final int count;

  /// 清洗时是否触发上限。
  final bool truncated;

  /// 活动对话本次是否缩短正文。
  final bool textTruncated;

  /// 活动对话本次是否丢弃旧条目。
  final bool listTruncated;
}

/// 由同一会话的活动历史源提供，归档和活动键共用。
typedef RestoreHistoryLock = Future<StorageRestoreResult> Function(
  Future<StorageRestoreResult> Function() run,
);

/// 每个备份键的校验和写入接缝。校验须只读，提交阶段不得再等待本队列或嵌套文件事务。
class RestoreHandler {
  /// 校验返回 null 或抛错即拒绝整份备份，写入返回 false 或抛错即回滚。
  const RestoreHandler({
    required this.validate,
    required this.write,
    this.withHistoryLock,
    this.writeMain,
  });

  /// 注入当前会话的恢复方法。损坏分支也走该方法的只读拒绝路径，保留原有诊断。
  factory RestoreHandler.chat(
    Future<bool> Function(Object?) restoreFromBackup, {
    required RestoreHistoryLock withHistoryLock,
  }) {
    return RestoreHandler(
      withHistoryLock: withHistoryLock,
      validate: (raw) async {
        final clean = sanitizeChatBackupEnvelope(raw);
        if (!clean.ok || clean.envelope == null) {
          // 同一个清洗器已确定拒绝，该方法只记录 lastError，不会提交写入。
          await restoreFromBackup(raw);
          return null;
        }
        // 消息时间由导入、导出共用的清洗器在裁剪前逐条校验。
        final entries = clean.envelope!['entries'] as List<dynamic>;
        return RestoreValue(
          clean.envelope!,
          entries.length,
          truncated: clean.truncated || clean.textTruncated,
          textTruncated: clean.textTruncated,
          listTruncated: clean.truncated,
        );
      },
      write: restoreFromBackup,
    );
  }

  /// 需要主信封的注入仓储只在这个回调中取得本次事务的私有副本。
  final Future<bool> Function(Object value, Map<String, dynamic> db)? writeMain;

  /// 在同一条历史写链上预留从快照到提交或回滚结束的独占段。
  final RestoreHistoryLock? withHistoryLock;

  /// 解析、校验，返回已清洗的数据与条数。
  final FutureOr<RestoreValue?> Function(Object? raw) validate;

  /// 串行写入。参数只来自本处理器的 [validate]。
  final Future<bool> Function(Object value) write;
}

/// 逐键结果。预检通过不代表已经落盘。
enum RestoreStatus {
  /// 已通过校验，待确认。
  validated,

  /// 已恢复。
  restored,

  /// 备份中无此键，未覆盖。
  missing,

  /// 恢复未完成，见整库原因码和失败键。
  failed,
}

/// 已检查的数据键，元数据另见 [StorageRestoreResult]。
typedef RestoreEntry = ({RestoreStatus status, int count, bool truncated});

/// 预检和恢复共用的逐键清单。失败不会留下已成功的条数。
class StorageRestoreResult {
  const StorageRestoreResult._({
    required this.ok,
    required this.entries,
    required this.chatTextTruncated,
    required this.chatListTruncated,
    required this.keyCount,
    this.exportedAt,
    this.reason,
    this.failedKey,
    this.rolledBack = false,
  });

  /// 整体是否成功。
  final bool ok;

  /// 失败原因码。不暴露异常原文或文件内容。
  final String? reason;

  /// 出错的备份键名，未知输入键不透传。
  final String? failedKey;

  /// 仅在写入失败且已逐键确认还原时为真。
  final bool rolledBack;

  /// 活动对话正文截断与整条消息裁剪分开提示。
  final bool chatTextTruncated;

  /// 是否丢弃了整条消息。
  final bool chatListTruncated;

  /// 原始备份键数，包含版本与导出时间。
  final int keyCount;

  /// 导出时间，老包缺失时不补当前时间。
  final DateTime? exportedAt;

  /// 业务键和设置键，包含缺失项。
  final Map<String, RestoreEntry> entries;

  /// 缺键说明，区别于已成功写入零条记录。
  static const String missingMessage = '备份中无此键，未覆盖';
}

const _restoreMainKeys = <String>{
  'threshold',
  'notify',
  'dnd',
  'analytics',
  'categories',
  'items',
  'weights',
  'weightSettings',
  'ledgerEntries',
};

class _RestorePlan {
  _RestorePlan(this.keys);

  final Iterable<String> keys;
  final values = <String, RestoreValue>{};
  final present = <String>{};
  int keyCount = 0;
  DateTime? exportedAt;

  StorageRestoreResult result({
    String? reason,
    String? failedKey,
    bool committed = false,
    bool rolledBack = false,
  }) {
    final entries = <String, RestoreEntry>{};
    for (final key in keys) {
      final value = values[key];
      final status = !present.contains(key)
          ? RestoreStatus.missing
          : reason != null
          ? RestoreStatus.failed
          : committed
          ? RestoreStatus.restored
          : RestoreStatus.validated;
      entries[key] = (
        status: status,
        count: reason == null ? value?.count ?? 0 : 0,
        truncated: value?.truncated ?? false,
      );
    }
    return StorageRestoreResult._(
      ok: reason == null,
      reason: reason,
      failedKey: failedKey,
      rolledBack: rolledBack,
      keyCount: keyCount,
      exportedAt: exportedAt,
      entries: Map.unmodifiable(entries),
      chatTextTruncated: values['chat']?.textTruncated ?? false,
      chatListTruncated: values['chat']?.listTruncated ?? false,
    );
  }
}

/// 定时任务认领后、结果确认前持久化的占位原因。引擎和恢复合并共用同一值。
const String kScheduledTaskErrorClaimPending = '执行结果未确认（认领后中断或结果写盘失败）';

/// 待办发布的本机凭据，和消费账同一次替换，随任务删除或改期失效。
/// 进程和端口只标识一次投递，不进入导出信封，也不从备份接受。
typedef TodoDelivery = ({
  int revision,
  int generation,
  int? consumedAt,
  int process,
  int port,
  bool retry,
  bool pending,
});

Map<String, TodoDelivery> _readDeliveries(Object? raw) {
  final result = <String, TodoDelivery>{};
  if (raw is! Map) return result;
  for (final entry in raw.entries) {
    final id = entry.key;
    if (id is! String) continue;
    if (entry.value case {
      'revision': final int revision,
      'generation': final int generation,
      'consumedAt': final int? consumedAt,
      'process': final int process,
      'port': final int port,
      'retry': final bool retry,
      'pending': final bool pending,
    }) {
      if (process <= 0 || port <= 0) continue;
      result[id] = (
        revision: revision,
        generation: generation,
        consumedAt: consumedAt,
        process: process,
        port: port,
        retry: retry,
        pending: pending,
      );
    }
  }
  return result;
}

Map<String, TodoDelivery> _matchingDeliveries(
  List<TodoTask> tasks,
  Map<String, TodoDelivery> deliveries,
) {
  final result = <String, TodoDelivery>{};
  if (deliveries.isEmpty) return result;
  for (final task in tasks) {
    final id = task['id'];
    final delivery = deliveries[id];
    if (id is! String ||
        delivery == null ||
        delivery.revision !=
            todoNormalizeDeadlineRevision(task['deadlineRevision'])) {
      continue;
    }
    final ledger = todoNormalizeLedger(task['ledger']);
    if (ledger?['state'] == 'consumed' &&
        ledger?['publishState'] != 'ok' &&
        ledger?['generation'] == delivery.generation &&
        ledger?['consumedAtEpoch'] == delivery.consumedAt) {
      result[id] = delivery;
    }
  }
  return result;
}

Map<String, dynamic> _localDeliveryFields(
  List<TodoTask> tasks,
  Map<String, TodoDelivery> deliveries,
) {
  final matching = _matchingDeliveries(tasks, deliveries);
  if (matching.isEmpty) return const {};
  return {
    'localDeliveries': matching.map(
      (id, d) => MapEntry(id, {
        'revision': d.revision,
        'generation': d.generation,
        'consumedAt': d.consumedAt,
        'process': d.process,
        'port': d.port,
        'retry': d.retry,
        'pending': d.pending,
      }),
    ),
  };
}

/// 待办读盘状态（四态 · F-07 异常表）。
class TodoReadResult {
  /// 构造读盘结果。
  const TodoReadResult({
    required this.state,
    required this.tasks,
    this.envelope,
    this.deliveries = const {},
  });

  /// 本机未确认成功的投递，不是可迁移的任务内容。
  final Map<String, TodoDelivery> deliveries;

  /// 状态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 条目（只在 `ok` 时有内容）。
  final List<TodoTask> tasks;

  /// 存储信封的可用副本（`empty` / `ok` 时有；读不出来 → null）。
  final Map<String, dynamic>? envelope;
}

/// 待办存储层（独立键；照搬 `todo-store.js` 的语义）。
class TodoStore {
  /// 构造待办存储层。
  TodoStore({required this.rawStore, WriteQueue? queue})
    : queue = queue ?? SerialWriteQueue();

  /// 底层原始存储。
  final RawStore rawStore;
  late final _business = RestoreBusinessStore(rawStore);

  /// 待办独立键。
  static const String todoKey = StorageKeys2.todo;

  /// 信封结构版本。
  static const int todoVersion = todoSchemaVersion;

  /// 「读不出来」判定（**页面层只能用这一个**）。
  ///
  /// ⚠️ `empty`（本机没有待办 = 正常态）**不算**错误 → 否则新用户看到「读取失败」。
  /// ⚠️ **不认识的状态一律算「读不出来」**（**不猜**）——宁可显示错误态，也不显示空态。
  static bool isReadError(String state) => !(state == 'ok' || state == 'empty');

  /// 空信封（**合法空态**，不是错误态）。
  static Map<String, dynamic> emptyEnvelope() => <String, dynamic>{
    'version': todoVersion,
    'tasks': <dynamic>[],
    'updatedAt': 0,
  };

  /// 串行写队列（与主库共用一条链 → 写入串行化）。
  final WriteQueue queue;

  /// 会话草稿表（**进程内内存**；不落盘 → 备份里不会带出用户没确认过的待办）。
  final Map<String, Object?> drafts = <String, Object?>{};

  // 改期可以沿用同一排程目标和技术代，但闹钟里的截止版本必须更新。
  // 只记本会话尚未重挂的活账。冷启动和整库恢复本身会按库内版本强制重挂。
  final _revisedAlarms = <String, (int, int)>{};

  /// 仅当前截止版本和技术代匹配的闹钟需要刷新载荷。
  bool needsAlarmRefresh(String id, int revision, int generation) =>
      _revisedAlarms[id] == (revision, generation);

  /// 只在设备排程成功后确认，旧回调不能消费后一次改期的刷新请求。
  void confirmAlarmRefresh(String id, int revision, int generation) {
    if (needsAlarmRefresh(id, revision, generation)) _revisedAlarms.remove(id);
  }

  static Map<String, (int, int)> _liveAlarms(List<TodoTask> tasks) {
    final result = <String, (int, int)>{};
    for (final task in tasks) {
      final id = task['id'];
      final ledger = task['ledger'];
      if (id is! String ||
          task['done'] == true ||
          ledger is! Map ||
          !const {'scheduled', 'deferred'}.contains(ledger['state'])) {
        continue;
      }
      final generation = ledger['generation'];
      if (generation is int && generation > 0) {
        result[id] = (
          todoNormalizeDeadlineRevision(task['deadlineRevision']),
          generation,
        );
      }
    }
    return result;
  }

  /// **变更回调**（**待办域真变了才发**；D-B7-02：读侧据此重算）。
  ///
  /// ⚠️ **可空**：独立使用 [TodoStore]（不经 [StorageService]）时无人订阅
  ///   → 不发信号（不误伤）。
  /// ⚠️ **只在真写成功后才发**（失败 / 回滚 → 不发 → 读侧保持原值）。
  void Function()? onChanged;

  /// 读盘 + 状态（四态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`）。
  Future<TodoReadResult> loadState() async {
    final raw = await _business.read(todoKey);
    if (raw.state == RawReadState.absent) {
      return TodoReadResult(
        state: 'empty',
        tasks: const <TodoTask>[],
        envelope: emptyEnvelope(),
      );
    }
    if (raw.state == RawReadState.ioError) {
      return const TodoReadResult(state: 'ioError', tasks: <TodoTask>[]);
    }
    Object? parsed;
    var broken = false;
    try {
      final value = raw.value;
      parsed = value is String ? jsonDecode(value) : value;
    } catch (_) {
      broken = true; // ⚠️ **JSON 解析失败 = 数据坏了**（不是「没有待办」）
    }
    List<dynamic>? list;
    if (!broken) {
      if (parsed is List) {
        list = parsed; // 旧格式：裸数组（无版本号）→ 照旧认
      } else if (parsed is Map && parsed['tasks'] is List) {
        list = parsed['tasks'] as List<dynamic>;
      } else {
        broken = true; // ⚠️ **合法 JSON ≠ 合法待办数据**（结构不对 = 坏了）
      }
    }
    if (broken) {
      return const TodoReadResult(state: 'corrupted', tasks: <TodoTask>[]);
    }
    // ⚠️ **版本不认识**（形状可能变了 → **不猜、不静默当空**）。
    // ⚠️ **迁移链 1 → 2 → 3 → 4**（批 9 AD-018 + PA-1A + PA-2A）：盘上 version 1
    //   → **内存内迁移**到 v2（补 `dueTime/reminder/deadlineRevision/ledger`，
    //   **零追发**：存量任务 `reminder=null` 不排程、不建账 —— AD-029②）；
    //   version 2 → 再过 v3（补 `estimatedMinutes=null`，缺字段**不伪装默认值**）；
    //   version 3 → 再过 v4（只补 `postponeCount=0` = 从未顺延，合法值原样
    //   保留，**不排程、不建账**）；version 4 → 直接收；其余 → badVersion（迁移
    //   只在内存做，随下一次正常保存惰性落盘，与主信封迁移同口径）。裸数组
    //   （无版本号的旧格式）按 v1 认。
    // ⚠️ **白名单 = `1..todoVersion` 全部历史版本**：递版后盘上旧版本照旧可读
    //   —— 只认「当前版 + v1」会让 v2 存量信封在 v3 发布后全判 badVersion，
    //   而按「读不出来一律不写」纪律（[mutate]）待办域读写全断。
    if (parsed is Map && parsed['version'] != null) {
      final version = parsed['version'];
      final numVersion = version is num
          ? version
          : num.tryParse(version.toString()) ?? double.nan;
      if (numVersion.isNaN ||
          numVersion.toInt() < 1 ||
          numVersion.toInt() > todoVersion) {
        return const TodoReadResult(state: 'badVersion', tasks: <TodoTask>[]);
      }
    }
    // ⚠️ **归一化必须走 L1 的迁移链**（唯一一份；v1 → v2 → v3 → v4 单入口，
    //   内含 `normTasks` 同款收敛与 id 去重，v2 / v3 / v4 幂等保形）。
    // ⚠️ PA-2A · 工单漏项（经主会话授权补入）：递 3 → 4 时同步把本处调用点
    //   换成 v4 链函数，否则 v4 环节在读盘路径上跑不到（手法同 PA-1A 递版）。
    final normalized = todoMigrateTasksToV4(list);
    // ⚠️ **静默丢条目 = 损坏**（不许把「丢了一条」说成「正常」）。
    if (normalized.length != list!.length) {
      return const TodoReadResult(state: 'corrupted', tasks: <TodoTask>[]);
    }
    // ⚠️ 信封的 `updatedAt` = **存储原值**（裸数组的旧格式没有信封 → 记 0）。
    final updatedAt = (parsed is Map && parsed['updatedAt'] is num)
        ? (parsed['updatedAt']! as num).toInt()
        : 0;
    return TodoReadResult(
      state: 'ok',
      tasks: normalized,
      deliveries: _matchingDeliveries(
        normalized,
        _readDeliveries(parsed is Map ? parsed['localDeliveries'] : null),
      ),
      envelope: <String, dynamic>{
        'version': todoVersion,
        'tasks': normalized,
        'updatedAt': updatedAt,
      },
    );
  }

  /// 读盘（**宽容版**：坏数据也返回数组；状态仍由 [loadState] 给）。
  Future<List<TodoTask>> load() async {
    final r = await loadState();
    return r.state == 'ok' ? r.tasks : <TodoTask>[];
  }

  /// 未完成条数（角标计数用）。
  Future<int> countPending() async {
    final tasks = await load();
    var n = 0;
    for (final t in tasks) {
      if (t['done'] != true) n++;
    }
    return n;
  }

  /// **读 → 改 → 写**（写路径唯一入口）。
  ///
  /// ⚠️ **读不出来时一律不写**（否则「删一条」会把它余下的全覆盖掉）。
  /// ⚠️ **空库 → 必须能写**（新用户一条待办都存不进去 = P0）。
  ///
  /// 返回 `{ok, reason, tasks}`；`reason` ∈ {`""`, `readFailed`, `notFound`,
  /// `saveFailed`, `busy`}（与原 JS 同一套取值）。
  Future<Map<String, dynamic>> mutate(
    List<TodoTask>? Function(List<TodoTask> tasks) fn,
  ) => mutateWithDeliveries((tasks, _) => fn(tasks));

  /// 发布认领、补投资格与任务共用同一目录事务。普通变更原样携带仍匹配的凭据。
  Future<Map<String, dynamic>> mutateWithDeliveries(
    FutureOr<List<TodoTask>?> Function(
      List<TodoTask> tasks,
      Map<String, TodoDelivery> deliveries,
    )
    fn,
  ) async {
    final result = await queue.submit<Map<String, dynamic>>(() async {
      return _business.transaction<Map<String, dynamic>>(() async {
        final journal = await _business.read(StorageKeys.clearUndo);
        if (journal.state != RawReadState.absent) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'busy',
            'tasks': <TodoTask>[],
          };
        }
        final r = await loadState();
        if (isReadError(r.state)) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'readFailed',
            'tasks': <TodoTask>[],
          };
        }
        final before = List<TodoTask>.from(r.tasks);
        final alarms = _liveAlarms(r.tasks);
        final deliveries = Map<String, TodoDelivery>.of(r.deliveries);
        List<TodoTask>? next;
        try {
          next = await fn(before, deliveries);
        } catch (_) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'saveFailed',
            'tasks': <TodoTask>[],
          };
        }
        if (next == null) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'notFound',
            'tasks': <TodoTask>[],
          };
        }
        final ok = await _writeTasks(next, deliveries, alarms);
        return <String, dynamic>{
          'ok': ok,
          'reason': ok ? '' : 'saveFailed',
          'tasks': ok ? next : <TodoTask>[],
        };
      });
    });
    // ⚠️ **D-B7-02**：**真写成功才发变更信号**（失败 → 不发 → 读侧保持原值）。
    //   **在队列临界段之外发**（与 [StorageService.commit] 同款纪律）：
    //   此刻盘上已是新值 → 读侧重算即拿到新值（不与在途写交错）。
    if (result['ok'] == true) onChanged?.call();
    return result;
  }

  /// 写回（独立键 + 带版本号）。
  Future<bool> write(List<TodoTask> tasks) => _business.guarded(
    false,
    () async {
      final current = await loadState();
      if (isReadError(current.state)) return false;
      return _writeTasks(tasks, current.deliveries, _liveAlarms(current.tasks));
    },
  );

  Future<bool> _writeTasks(
    List<TodoTask> tasks,
    Map<String, TodoDelivery> deliveries,
    Map<String, (int, int)> previous,
  ) async {
    final envelope = <String, dynamic>{
      'version': todoVersion,
      'tasks': tasks,
      'updatedAt': coreNow().millisecondsSinceEpoch,
      ..._localDeliveryFields(tasks, deliveries),
    };
    _stripEntryMetadata(envelope);
    final current = _liveAlarms(tasks);
    if (!await _business.write(todoKey, jsonEncode(envelope))) return false;
    // 写成功才登记。删除、终局或已换技术代的任务不再沿用旧排程。
    _revisedAlarms.removeWhere((id, alarm) => current[id] != alarm);
    for (final entry in current.entries) {
      final old = previous[entry.key];
      if (old != null && old.$1 != entry.value.$1 && old.$2 == entry.value.$2) {
        _revisedAlarms[entry.key] = entry.value;
      }
    }
    return true;
  }

  /// 清空（**只删待办那一个键**；其他工具的数据与识别密钥不受影响）。
  Future<bool> clear() async {
    final ok = await _clearStoredKey(_business, queue, todoKey);
    if (ok) {
      _revisedAlarms.clear();
      clearDrafts();
      // ⚠️ **D-B7-02**：待办键真被删了 → 发变更信号（读侧据此重算）。
      onChanged?.call();
    }
    return ok;
  }

  /// 取一份会话草稿（**没有就是 null**）。
  Object? getDraft(String key) => drafts[key];

  /// 存一份会话草稿（同 key 覆盖）。
  void setDraft(String key, Object? draft) {
    drafts[key] = draft;
  }

  /// 删掉一份会话草稿（**只删这一格**）。
  void deleteDraft(String key) {
    drafts.remove(key);
  }

  /// 清空整张会话草稿表（**不依赖页面栈** → 栈外残留的草稿也一并作废）。
  void clearDrafts() {
    drafts.clear();
  }
}

// ===========================================================================
// 批 9 S1 · 笔记 / 习惯独立键存储层（AD-020；照搬 `TodoStore` 的纪律）
// ---------------------------------------------------------------------------
// ⚠️ **读侧五态**（`empty/ok/corrupted/badVersion/ioError`）：静默丢条目 = 损坏
//    （NOTE-AC-05 / HABIT-AC-06：读取失败态**不伪装空库**）。
// ⚠️ **写侧**：全部经既有 [SerialWriteQueue]（与主信封 / todo **同一条链**）；
//    写失败不假报（OV-2）。
// ⚠️ **没有 JS 权威**：本层是 Android 的新域（工程设计 §2.1），归一化规则
//    就地定义并自建金样本钉住（§8.1）。
// ===========================================================================

// 先核对必需数组，再核对版本。旧信封允许缺版本，结构损坏不能当作空库。
({String state, Map<dynamic, dynamic>? data}) _readCollections(
  RawRead raw,
  int version,
  List<String> keys,
) {
  if (raw.state == RawReadState.absent) return (state: 'empty', data: null);
  if (raw.state == RawReadState.ioError) return (state: 'ioError', data: null);
  final value = raw.value;
  final Object? data;
  try {
    data = value is String ? jsonDecode(value) : value;
  } on Object {
    return (state: 'corrupted', data: null);
  }
  if (data is! Map) return (state: 'corrupted', data: null);
  for (final key in keys) {
    if (data[key] is! List) return (state: 'corrupted', data: null);
  }
  final stored = data['version'];
  if (stored != null && (stored is! num || stored.toInt() != version)) {
    return (state: 'badVersion', data: null);
  }
  return (state: 'ok', data: data);
}

int _updatedAt(Map<dynamic, dynamic> data) {
  final stamp = data['updatedAt'];
  return stamp is num ? stamp.toInt() : 0;
}

// 任何一条记录无效或重复，整个集合读取失败。
List<T>? _uniqueRows<T extends Object>(
  List<dynamic> entries,
  T? Function(Object?) normalize,
  String Function(T) keyOf,
) {
  final seen = <String>{};
  final rows = <T>[];
  for (final entry in entries) {
    final row = normalize(entry);
    if (row == null || !seen.add(keyOf(row))) return null;
    rows.add(row);
  }
  return rows;
}

/// 笔记存储层（独立键 [StorageKeys.notes]；版本 1）。
class NotesStore {
  /// 构造笔记存储层。
  NotesStore({required this.rawStore, WriteQueue? queue})
    : queue = queue ?? SerialWriteQueue();

  /// 底层原始存储。
  final RawStore rawStore;
  late final _business = RestoreBusinessStore(rawStore);

  /// 笔记独立键。
  static const String notesKey = StorageKeys.notes;

  /// 信封结构版本。
  static const int notesVersion = 1;

  /// 「读不出来」判定（**页面层只能用这一个**；口径同 [TodoStore.isReadError]）。
  static bool isReadError(String state) => !(state == 'ok' || state == 'empty');

  /// 串行写队列（与主库 / todo 共用一条链）。
  final WriteQueue queue;

  /// **变更回调**（真写成功才发；口径同 [TodoStore.onChanged]）。
  void Function()? onChanged;

  /// 单条归一化（**脏数据收敛**；身份字段不合法 → null = 该条损坏）。
  ///
  /// ⚠️ 身份字段 = id 非空 + 正文非空（正文必填）；时间戳读不出来 → 收敛 0；
  ///   source 读侧容忍全枚举（manual / voice / image）。
  /// ⚠️ P1-6：`tags` / `attachmentSummary` 是**非身份字段**，非法只收敛
  ///   不判损坏（见 `normalizeNoteTags` /
  ///   `normalizeNoteAttachmentSummary`：超限截断、非法丢弃）；旧信封
  ///   无此二字段 → 默认空标签 / 无摘要，**版本仍为 1**（老版本读新信封
  ///   时忽略未知字段，不会判坏版本）。
  Note? _normNote(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final body = raw['body'];
    if (id is! String || id.isEmpty) return null;
    if (body is! String || body.isEmpty) return null;
    // 数据中心和笔记工具会将业务时间转成本地 DateTime。保留旧记录的缺省值，
    // 但越界数字不能留到展示时才报错，也不能通过备份覆盖可用数据。
    for (final key in const ['createdAt', 'updatedAt']) {
      final time = raw[key];
      if (time is num &&
          (!time.isFinite ||
              time < -8640000000000000 ||
              time > 8640000000000000)) {
        return null;
      }
    }
    final title = raw['title'];
    int intOf(Object? v) => v is num && v.isFinite ? v.toInt() : 0;
    // Q1 方案 A：读侧截断前记一笔脏数据提示（不判损坏、不阻塞使用；
    // 归一化行为不变，见 [normalizeNoteAttachmentSummary]；kStorageTrace
    // 关闭时全静，见 [storageTrace]）。
    if (noteAttachmentSummaryExceedsLimit(raw['attachmentSummary'])) {
      storageTrace(
        'notes',
        '附件摘要超长已截断（id=$id，截到 $kNoteAttachmentSummaryMaxCodePoints 码点）',
      );
    }
    return Note(
      id: id,
      title: title is String && title.isNotEmpty ? title : null,
      body: body,
      createdAt: intOf(raw['createdAt']),
      updatedAt: intOf(raw['updatedAt']),
      source: raw['source'] is String
          ? raw['source']! as String
          : (raw['independentNote'] == true ? 'manual' : 'derived'),
      tags: normalizeNoteTags(raw['tags']),
      attachmentSummary: normalizeNoteAttachmentSummary(
        raw['attachmentSummary'],
      ),
    );
  }

  /// 读盘 + 状态（五态；**静默丢条目 = 损坏**）。
  Future<NotesReadResult> loadState() async {
    NotesReadResult withoutData(String state) => NotesReadResult(
      state: state,
      notes: const [],
      envelope: state == 'empty' ? emptyEnvelope() : null,
    );

    final raw = await _business.read(notesKey);
    final read = _readCollections(raw, notesVersion, const ['notes']);
    final parsed = read.data;
    if (parsed == null) return withoutData(read.state);
    final notes = _uniqueRows(
      parsed['notes'] as List<dynamic>,
      _normNote,
      (n) => n.id,
    );
    if (notes == null) return withoutData('corrupted');
    // 旧信封可缺历史，损坏的历史条目单独丢弃。
    final history = _normHistory(
      parsed['history'],
      noteIds: notes.map((n) => n.id).toSet(),
    );
    return NotesReadResult(
      state: 'ok',
      notes: notes,
      history: history,
      envelope: exportEnvelope(
        notes,
        history: history,
        updatedAt: _updatedAt(parsed),
      ),
    );
  }

  /// 历史归一化：按新到旧排序；坏条丢弃；找不到原记录的孤儿快照也丢弃
  /// （删除笔记时已连带清理，读侧再兜一次）。
  static List<NoteHistoryEntry> _normHistory(
    Object? raw, {
    required Set<String> noteIds,
  }) {
    if (raw is! List) return const <NoteHistoryEntry>[];
    final out = <NoteHistoryEntry>[];
    for (final item in raw) {
      final entry = normalizeNoteHistoryEntry(item);
      if (entry == null) continue;
      if (!noteIds.contains(entry.noteId)) continue;
      out.add(entry);
    }
    return sortNoteHistoryNewestFirst(out);
  }

  /// 空信封（**合法空态**，不是错误态）。
  static Map<String, dynamic> emptyEnvelope() => <String, dynamic>{
    'version': notesVersion,
    'notes': <dynamic>[],
    'updatedAt': 0,
  };

  /// 导出信封（**24 键备份的 `notes` 键**；字段名与本地存储同构）。
  static Map<String, dynamic> exportEnvelope(
    List<Note> notes, {
    required int updatedAt,
    List<NoteHistoryEntry> history = const <NoteHistoryEntry>[],
  }) => <String, dynamic>{
    'version': notesVersion,
    'notes': notes.map((Note n) => n.toMap()).toList(),
    if (history.isNotEmpty)
      'history': history.map((NoteHistoryEntry e) => e.toMap()).toList(),
    'updatedAt': updatedAt,
  };

  /// **读 → 改 → 写**（写路径唯一入口；纪律同 [TodoStore.mutate]）。
  ///
  /// 返回 `{ok, reason, notes}`；`reason` ∈ {`""`, `readFailed`, `notFound`,
  /// `saveFailed`}。
  ///
  /// ⚠️ **修改历史在这一层自动记**（F2）：一次事务里比较改前 / 改后的
  ///   每条笔记，内容真有变化 → 把改前那一版头插进历史，再写新值；
  ///   新建、内容相同、校验失败、取消、重复重试都不产生快照。
  ///   删除的笔记连带清掉它的历史。`historyLimit` 是每篇保留条数（1–1000，
  ///   运行时传设置值；默认 10），按每篇新到旧截取。
  Future<Map<String, dynamic>> mutate(
    List<Note>? Function(List<Note> notes) fn, {
    int historyLimit = kNoteHistoryDefaultLimit,
  }) async {
    final result = await queue.submit<Map<String, dynamic>>(() async {
      final r = await loadState();
      if (isReadError(r.state)) {
        return <String, dynamic>{
          'ok': false,
          'reason': 'readFailed',
          'notes': <Note>[],
          'history': <NoteHistoryEntry>[],
        };
      }
      List<Note>? next;
      try {
        next = fn(r.notes);
      } catch (_) {
        return <String, dynamic>{
          'ok': false,
          'reason': 'saveFailed',
          'notes': <Note>[],
          'history': <NoteHistoryEntry>[],
        };
      }
      if (next == null) {
        return <String, dynamic>{
          'ok': false,
          'reason': 'notFound',
          'notes': <Note>[],
          'history': <NoteHistoryEntry>[],
        };
      }
      final history = noteHistoryAfterEdit(
        before: r.notes,
        after: next,
        history: r.history,
        limit: historyLimit,
        savedAt: coreNow().millisecondsSinceEpoch,
      );
      final ok = await _write(next, history);
      return <String, dynamic>{
        'ok': ok,
        'reason': ok ? '' : 'saveFailed',
        'notes': ok ? next : <Note>[],
        'history': ok ? history : <NoteHistoryEntry>[],
      };
    });
    if (result['ok'] == true) onChanged?.call();
    return result;
  }

  /// 按 [limit] 裁剪每篇的修改历史（**设置下调时用**；只删不改现值）。
  ///
  /// ⚠️ 无需裁剪（调高 / 条数本来就不超）→ **不写盘**，返回 `true`（幂等）；
  ///   读失败 / 写失败 → `false`，历史原样保留（调用方据此回滚偏好）。
  Future<bool> pruneHistory(int limit) async {
    final ok = await queue.submit<bool>(() async {
      final r = await loadState();
      if (isReadError(r.state)) return false;
      final trimmed = trimNoteHistory(r.history, limit);
      if (trimmed.length == r.history.length) return true;
      return _write(r.notes, trimmed);
    });
    if (ok) onChanged?.call();
    return ok;
  }

  /// 写回（独立键 + 带版本号；原子替换由 RawStore 保证）。
  Future<bool> _write(List<Note> notes, List<NoteHistoryEntry> history) async {
    final envelope = exportEnvelope(
      notes,
      history: history,
      updatedAt: coreNow().millisecondsSinceEpoch,
    );
    return OutreachState.writeWithNoteEvidence(
      rawStore,
      notes,
      () => _business.write(notesKey, jsonEncode(envelope)),
    );
  }

  /// 清空（**只删笔记那一个键**；其余域与密钥不受影响）。
  Future<bool> clear() async {
    final ok = await queue.submit<bool>(
      () => OutreachState.writeWithNoteEvidence(
        rawStore,
        const [],
        () => _business.remove(notesKey),
      ),
    );
    if (ok) onChanged?.call();
    return ok;
  }
}

/// 两版笔记的正文侧字段是否有真实变化（显式标题 / 正文 / 标签 / 附件摘要）。
///
/// 只比这几项：`updatedAt` 每次写都会推进，拿它判断会产生假快照。
bool noteContentChanged(Note before, Note after) =>
    before.title != after.title ||
    before.body != after.body ||
    before.tags.join('\u0000') != after.tags.join('\u0000') ||
    before.attachmentSummary != after.attachmentSummary;

/// 按「新到旧」归正顺序；**`savedAt` 相同的条目保持传入顺序**（同一毫秒内
/// 连续修改时，先传入的那条是后改的——头插的那一份）。
///
/// ⚠️ 不能用 `List.sort` 直接比 `savedAt`：Dart 的排序不稳定，同一时刻的
///   多条会被打乱（固定时钟的测试会立刻暴露）。
List<NoteHistoryEntry> sortNoteHistoryNewestFirst(
  List<NoteHistoryEntry> history,
) {
  final order = List<int>.generate(history.length, (int i) => i);
  order.sort((int a, int b) {
    final byTime = history[b].savedAt.compareTo(history[a].savedAt);
    return byTime != 0 ? byTime : a.compareTo(b);
  });
  return <NoteHistoryEntry>[for (final i in order) history[i]];
}

/// 每篇按新到旧保留 [limit] 条（越界收敛到 1–1000；顺序按 `savedAt` 归正）。
List<NoteHistoryEntry> trimNoteHistory(
  List<NoteHistoryEntry> history,
  int limit,
) {
  final cap = limit.clamp(kNoteHistoryMinLimit, kNoteHistoryMaxLimit);
  final sorted = sortNoteHistoryNewestFirst(history);
  final keptPerNote = <String, int>{};
  final out = <NoteHistoryEntry>[];
  for (final entry in sorted) {
    final count = (keptPerNote[entry.noteId] ?? 0) + 1;
    if (count > cap) continue;
    keptPerNote[entry.noteId] = count;
    out.add(entry);
  }
  return out;
}

/// 降到 [limit] 会淘汰多少条（设置页保存前预告用；不写盘）。
int noteHistoryEvictionCount(List<NoteHistoryEntry> history, int limit) =>
    history.length - trimNoteHistory(history, limit).length;

/// 一次编辑之后的历史集合（`NotesStore.mutate` 事务内的纯函数）。
///
/// · 有真实变化的笔记：把改前那一版头插进历史；内容相同 / 新建 → 不记；
/// · 已删除的笔记：连带清掉它的历史；
/// · 最后按每篇新到旧截到 [limit]（[trimNoteHistory]）。
List<NoteHistoryEntry> noteHistoryAfterEdit({
  required List<Note> before,
  required List<Note> after,
  required List<NoteHistoryEntry> history,
  required int limit,
  required int savedAt,
}) {
  final afterById = <String, Note>{for (final note in after) note.id: note};
  final kept = <NoteHistoryEntry>[
    for (final entry in history)
      if (afterById.containsKey(entry.noteId)) entry,
  ];
  for (final old in before) {
    final current = afterById[old.id];
    if (current == null || !noteContentChanged(old, current)) continue;
    kept.insert(
      0,
      NoteHistoryEntry(
        noteId: old.id,
        savedAt: savedAt,
        title: old.title,
        body: old.body,
        tags: old.tags,
        attachmentSummary: old.attachmentSummary,
      ),
    );
  }
  return trimNoteHistory(kept, limit);
}

/// 笔记读盘结果（五态）。
class NotesReadResult {
  /// 构造读盘结果。
  const NotesReadResult({
    required this.state,
    required this.notes,
    this.history = const <NoteHistoryEntry>[],
    this.envelope,
  });

  /// 状态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 条目（只在 `ok` 时有内容）。
  final List<Note> notes;

  /// 修改历史（按新到旧；旧信封 / 没有历史时为空）。
  final List<NoteHistoryEntry> history;

  /// 存储信封的可用副本（`empty` / `ok` 时有）。
  final Map<String, dynamic>? envelope;
}

/// 习惯存储层（独立键 [StorageKeys.habits]；版本 1；**习惯 + 打卡同信封**）。
class HabitsStore {
  /// 构造习惯存储层。
  HabitsStore({required this.rawStore, WriteQueue? queue})
    : queue = queue ?? SerialWriteQueue();

  /// 底层原始存储。
  final RawStore rawStore;
  late final _business = RestoreBusinessStore(rawStore);

  /// 习惯独立键。
  static const String habitsKey = StorageKeys.habits;

  /// 信封结构版本。
  static const int habitsVersion = 1;

  /// 「读不出来」判定（口径同 [TodoStore.isReadError]）。
  static bool isReadError(String state) => !(state == 'ok' || state == 'empty');

  /// 串行写队列（与主库 / todo 共用一条链）。
  final WriteQueue queue;

  /// **变更回调**（真写成功才发）。
  void Function()? onChanged;

  /// 习惯条目归一化（身份字段不合法 → null = 该条损坏）。
  ///
  /// ⚠️ `createdAtLocalDay` = **创建日冻结**（HABIT-AC-10/12）：非法日期**不猜**
  ///   → 该条按损坏算（收敛一个假创建日会毁掉连续算法的下界）。
  /// ⚠️ P1-4：`kind` 原样保留（只认 `water` / `exercise`，其余收敛 null）。
  Habit? _normHabit(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    final day = raw['createdAtLocalDay'];
    if (id is! String || id.isEmpty) return null;
    if (name is! String || name.isEmpty) return null;
    if (!todoIsRealDate(day)) return null;
    final kind = raw['kind'];
    return Habit(
      id: id,
      name: name,
      createdAtLocalDay: day.toString(),
      reminderMinute: Habit.readReminder(raw['reminderMinute']),
      kind: kind == 'water' || kind == 'exercise' ? kind as String : null,
    );
  }

  /// 打卡条目归一化（身份字段不合法 → null = 该条损坏）。
  ///
  /// ⚠️ 打卡指向的习惯不存在 → **容忍**（孤儿打卡是惰性数据，不影响任何
  ///   现存习惯的连续计算；删除习惯时命令层连带清理，不再孳生）。
  /// ⚠️ P1-4：`amount` / `count` 原样保留（非负整数才认；其余收敛 null）。
  CheckIn? _normCheckIn(Object? raw) {
    if (raw is! Map) return null;
    final habitId = raw['habitId'];
    final dateKey = raw['dateKey'];
    if (habitId is! String || habitId.isEmpty) return null;
    if (!todoIsRealDate(dateKey)) return null;
    int? amountOf(Object? v) =>
        v is num && v.isFinite && v.toInt() >= 0 ? v.toInt() : null;
    return CheckIn(
      habitId: habitId,
      dateKey: dateKey.toString(),
      updatedAt: raw['updatedAt'] is num && (raw['updatedAt']! as num).isFinite
          ? (raw['updatedAt']! as num).toInt()
          : 0,
      amount: amountOf(raw['amount']),
      count: amountOf(raw['count']),
    );
  }

  /// 读盘 + 状态（五态；**静默丢条目 = 损坏**；`(habitId, dateKey)` 重复 = 损坏）。
  Future<HabitsReadResult> loadState() async {
    HabitsReadResult withoutData(String state) => HabitsReadResult(
      state: state,
      habits: const [],
      checkins: const [],
      envelope: state == 'empty' ? emptyEnvelope() : null,
    );

    final raw = await _business.read(habitsKey);
    final read = _readCollections(raw, habitsVersion, const [
      'habits',
      'checkins',
    ]);
    final parsed = read.data;
    if (parsed == null) return withoutData(read.state);
    final habits = _uniqueRows(
      parsed['habits'] as List<dynamic>,
      _normHabit,
      (h) => h.id,
    );
    if (habits == null) return withoutData('corrupted');
    final checkins = _uniqueRows(
      parsed['checkins'] as List<dynamic>,
      _normCheckIn,
      (c) => '${c.habitId}|${c.dateKey}',
    );
    if (checkins == null) return withoutData('corrupted');
    return HabitsReadResult(
      state: 'ok',
      habits: habits,
      checkins: checkins,
      envelope: exportEnvelope(habits, checkins, updatedAt: _updatedAt(parsed)),
    );
  }

  /// 空信封（**合法空态**）。
  static Map<String, dynamic> emptyEnvelope() => <String, dynamic>{
    'version': habitsVersion,
    'habits': <dynamic>[],
    'checkins': <dynamic>[],
    'updatedAt': 0,
  };

  /// 导出信封（**24 键备份的 `habits` 键**）。
  static Map<String, dynamic> exportEnvelope(
    List<Habit> habits,
    List<CheckIn> checkins, {
    required int updatedAt,
  }) => <String, dynamic>{
    'version': habitsVersion,
    'habits': habits.map((Habit h) => h.toMap()).toList(),
    'checkins': checkins.map((CheckIn c) => c.toMap()).toList(),
    'updatedAt': updatedAt,
  };

  /// **读 → 改 → 写**（写路径唯一入口；纪律同 [NotesStore.mutate]）。
  ///
  /// ⚠️ fn 拿到的 `(habits, checkins)` 是**同一份权威读数**；习惯删除连带打卡
  ///   在**同一个提交**内完成（信封两数组同键 → 天然原子）。
  ///
  /// ⚠️ **跨引擎互斥（2026-12-06 方向 C 复审修复）**：整段读改写包在
  ///   `_business.transaction` 内（同 [TodoStore.mutate]）——小组件 headless
  ///   每次广播起一个新引擎，只靠本 isolate 的写队列拦不住「前台 + headless
  ///   各自读旧盘面再整包写回」的互相覆盖（打卡静默丢失）。
  Future<Map<String, dynamic>> mutate(
    ({List<Habit>? habits, List<CheckIn>? checkins})? Function(
      List<Habit> habits,
      List<CheckIn> checkins,
    )
    fn,
  ) async {
    final result = await queue.submit<Map<String, dynamic>>(() async {
      return _business.transaction<Map<String, dynamic>>(() async {
        final journal = await _business.read(StorageKeys.clearUndo);
        if (journal.state != RawReadState.absent) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'busy',
            'habits': <Habit>[],
            'checkins': <CheckIn>[],
          };
        }
        final r = await loadState();
        if (isReadError(r.state)) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'readFailed',
            'habits': <Habit>[],
            'checkins': <CheckIn>[],
          };
        }
        ({List<Habit>? habits, List<CheckIn>? checkins})? next;
        try {
          next = fn(r.habits, r.checkins);
        } catch (_) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'saveFailed',
            'habits': <Habit>[],
            'checkins': <CheckIn>[],
          };
        }
        if (next == null) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'notFound',
            'habits': <Habit>[],
            'checkins': <CheckIn>[],
          };
        }
        final habits = next.habits ?? r.habits;
        final checkins = next.checkins ?? r.checkins;
        final ok = await _write(habits, checkins);
        return <String, dynamic>{
          'ok': ok,
          'reason': ok ? '' : 'saveFailed',
          'habits': ok ? habits : <Habit>[],
          'checkins': ok ? checkins : <CheckIn>[],
        };
      });
    });
    if (result['ok'] == true) onChanged?.call();
    return result;
  }

  /// 写回（独立键 + 带版本号）。
  Future<bool> _write(List<Habit> habits, List<CheckIn> checkins) async {
    final envelope = exportEnvelope(
      habits,
      checkins,
      updatedAt: coreNow().millisecondsSinceEpoch,
    );
    return _business.write(habitsKey, jsonEncode(envelope));
  }

  /// 清空（**习惯与打卡一起删** —— 同一个键）。
  Future<bool> clear() async {
    final ok = await _clearStoredKey(_business, queue, habitsKey);
    if (ok) onChanged?.call();
    return ok;
  }
}

/// 习惯读盘结果（五态）。
class HabitsReadResult {
  /// 构造读盘结果。
  const HabitsReadResult({
    required this.state,
    required this.habits,
    required this.checkins,
    this.envelope,
  });

  /// 状态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 习惯条目（只在 `ok` 时有内容）。
  final List<Habit> habits;

  /// 打卡条目（只在 `ok` 时有内容）。
  final List<CheckIn> checkins;

  /// 存储信封的可用副本（`empty` / `ok` 时有）。
  final Map<String, dynamic>? envelope;
}

/// 日程存储层（独立键 [StorageKeys.schedule]；版本 1，P1-1）。
///
/// 口径同 [NotesStore]：单列表独立键；**静默丢条目 = 损坏**；写路径唯一
/// 入口是 [mutate]（读 → 改 → 写，串行写队列）。
class ScheduleStore {
  /// 构造日程存储层。
  ScheduleStore({required this.rawStore, WriteQueue? queue})
    : queue = queue ?? SerialWriteQueue();

  /// 底层原始存储。
  final RawStore rawStore;
  late final _business = RestoreBusinessStore(rawStore);

  /// 日程独立键。
  static const String scheduleKey = StorageKeys.schedule;

  /// 信封结构版本。
  ///
  /// ⚠️ PA-1A 加可空字段 `estimatedMinutes` **不递版本**：旧信封缺键收敛
  ///   null、形状未破坏，故仍为 1。
  static const int scheduleVersion = 1;

  /// 「读不出来」判定（**页面层只能用这一个**；口径同 [TodoStore.isReadError]）。
  static bool isReadError(String state) => !(state == 'ok' || state == 'empty');

  /// 串行写队列（与主库 / todo 共用一条链）。
  final WriteQueue queue;

  /// **变更回调**（真写成功才发；口径同 [TodoStore.onChanged]）。
  void Function()? onChanged;

  /// 日程提醒的旧模式迁移；只改旧 `default` / `inherit`，当前格式原样保留。
  ///
  /// ⚠️ 不能对每条提醒做全量补字段：认领 / 恢复会用整条 Map 做并发校验，
  ///   读侧擅自补字段会让旧记录的严格比较失配。
  Map<String, dynamic>? _migrateLegacyScheduleReminder(Object? raw) {
    if (raw is! Map) return null;
    final mode = raw['mode'];
    if (mode != 'default' && mode != 'inherit') {
      return Map<String, dynamic>.from(raw);
    }
    final migrated = Map<String, dynamic>.from(raw)..['mode'] = 'atDeadline';
    final sound = migrated['sound'];
    if (sound == 'inherit' || sound == '' || sound == null) {
      migrated['sound'] = 'silent';
    }
    final channel = migrated['channel'];
    if (channel != 'notification' && channel != 'alarm') {
      migrated['channel'] = 'notification';
    }
    return migrated;
  }

  /// 单条归一化（**脏数据收敛**；身份字段不合法 → null = 该条损坏）。
  ///
  /// ⚠️ 身份字段 = id 非空 + 标题非空 + 开始日是真实日期；时间戳读不出来 →
  ///   收敛 0；`repeat` 集外收敛 null（不重复）；`reminder` 形状不对 →
  ///   收敛 null（未配置，不激活提醒）；关联 id 只留非空串。
  /// ⚠️ `estimatedMinutes`（PA-1A）——**缺键 / 非法值一律收敛 null = 未填**，
  ///   **不判损坏、不丢条目**（与坏 `reminder` 的收敛先例同口径）。非法 =
  ///   非 int / 不在 5–480 / 非 5 步进（B6）；口径复用待办侧同一归一化函数，
  ///   日程与待办的读侧收敛不各写一套。
  ScheduleEvent? _normEvent(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    final startDate = raw['startDate'];
    if (id is! String || id.isEmpty) return null;
    if (title is! String || title.isEmpty) return null;
    if (!todoIsRealDate(startDate)) return null;
    int intOf(Object? v) => v is num && v.isFinite ? v.toInt() : 0;
    String? strOf(Object? v) => v is String && v.isNotEmpty ? v : null;
    final repeat = raw['repeat'];
    // ⚠️ 存储层不依赖 agent 层：重复闭集在此处字面复述（与
    //   `kScheduleRepeats` 同值；改闭集需同步两处）。
    const repeats = <String>['none', 'daily', 'weekly', 'monthly', 'yearly'];
    return ScheduleEvent(
      id: id,
      title: title,
      startDate: startDate.toString(),
      originalStart: strOf(raw['originalStart']),
      startTime: strOf(raw['startTime']),
      endDate: raw['endDate'] is String ? raw['endDate']! as String : null,
      endTime: strOf(raw['endTime']),
      location: strOf(raw['location']),
      note: raw['note'] is String ? raw['note']! as String : '',
      repeat: repeat is String && repeats.contains(repeat) ? repeat : null,
      reminder: _migrateLegacyScheduleReminder(raw['reminder']),
      linkedTodoId: strOf(raw['linkedTodoId']),
      linkedExpiryId: strOf(raw['linkedExpiryId']),
      createdAt: intOf(raw['createdAt']),
      updatedAt: intOf(raw['updatedAt']),
      source: raw['source'] is String ? raw['source']! as String : 'manual',
      lastRemindedAtMs: raw['lastRemindedAtMs'] is num
          ? (raw['lastRemindedAtMs']! as num).toInt()
          : null,
      estimatedMinutes: todoNormalizeEstimatedMinutes(raw['estimatedMinutes']),
      images: normalizeRecordImageNames(raw['images']),
    );
  }

  /// 读盘 + 状态（五态；**静默丢条目 = 损坏**）。
  Future<ScheduleReadResult> loadState() async {
    ScheduleReadResult withoutData(String state) => ScheduleReadResult(
      state: state,
      events: const [],
      envelope: state == 'empty' ? emptyEnvelope() : null,
    );

    final raw = await _business.read(scheduleKey);
    final read = _readCollections(raw, scheduleVersion, const ['events']);
    final parsed = read.data;
    if (parsed == null) return withoutData(read.state);
    final events = _uniqueRows(
      parsed['events'] as List<dynamic>,
      _normEvent,
      (r) => r.id,
    );
    if (events == null) return withoutData('corrupted');
    return ScheduleReadResult(
      state: 'ok',
      events: events,
      envelope: exportEnvelope(events, updatedAt: _updatedAt(parsed)),
    );
  }

  /// 空信封（**合法空态**，不是错误态）。
  static Map<String, dynamic> emptyEnvelope() => <String, dynamic>{
    'version': scheduleVersion,
    'events': <dynamic>[],
    'updatedAt': 0,
  };

  /// 导出信封（**24 键备份的 `schedule` 键**，字段名与本地存储同构）。
  static Map<String, dynamic> exportEnvelope(
    List<ScheduleEvent> events, {
    required int updatedAt,
  }) => <String, dynamic>{
    'version': scheduleVersion,
    'events': events.map((ScheduleEvent e) => e.toMap()).toList(),
    'updatedAt': updatedAt,
  };

  /// **读 → 改 → 写**（写路径唯一入口；纪律同 [NotesStore.mutate]）。
  ///
  /// 返回 `{ok, reason, events}`；`reason` ∈ {`""`, `readFailed`, `notFound`,
  /// `saveFailed`, `busy`}。
  Future<Map<String, dynamic>> mutate(
    FutureOr<List<ScheduleEvent>?> Function(List<ScheduleEvent> events) fn,
  ) async {
    final Map<String, dynamic> result;
    try {
      result = await queue.submit<Map<String, dynamic>>(
        () => _business.transaction(() async {
          final journal = await _business.read(StorageKeys.clearUndo);
          if (journal.state != RawReadState.absent) {
            return <String, dynamic>{
              'ok': false,
              'reason': 'busy',
              'events': <ScheduleEvent>[],
            };
          }
          final r = await loadState();
          if (isReadError(r.state)) {
            return <String, dynamic>{
              'ok': false,
              'reason': 'readFailed',
              'events': <ScheduleEvent>[],
            };
          }
          List<ScheduleEvent>? next;
          try {
            next = await fn(r.events);
          } catch (_) {
            return <String, dynamic>{
              'ok': false,
              'reason': 'saveFailed',
              'events': <ScheduleEvent>[],
            };
          }
          if (next == null) {
            return <String, dynamic>{
              'ok': false,
              'reason': 'notFound',
              'events': <ScheduleEvent>[],
            };
          }
          // 只在用户允许后记录新场次，绝不把旧记录的最终时间当原计划。
          final previous = {for (final e in r.events) e.id: e};
          if (next.any(
            (e) =>
                e.originalStart != null ||
                !previous.containsKey(e.id) &&
                    (e.source == 'plan' || e.source == 'confirmedStudy'),
          )) {
            final enabled =
                (await OutreachState(rawStore)
                    .read(withClues: false))['history'] ==
                true;
            next = [
              for (final e in next)
                if (!enabled ||
                    (previous[e.id] != null &&
                        previous[e.id]!.title != e.title))
                  e.copyWith(clearOriginal: true)
                else if (!previous.containsKey(e.id) &&
                    (e.source == 'plan' || e.source == 'confirmedStudy') &&
                    RegExp(r'^(学英语|英语学习|学习英语|练英语)$').hasMatch(e.title) &&
                    e.startTime != null &&
                    e.startDate == e.endDate &&
                    (e.repeat == null || e.repeat == 'none'))
                  e.copyWith(originalStart: '${e.startDate} ${e.startTime}')
                else
                  e,
            ];
          }
          final ok = await _write(next);
          return <String, dynamic>{
            'ok': ok,
            'reason': ok ? '' : 'saveFailed',
            'events': ok ? next : <ScheduleEvent>[],
          };
        }),
      );
    } on RawStoreTransactionException {
      return <String, dynamic>{
        'ok': false,
        'reason': 'busy',
        'events': <ScheduleEvent>[],
      };
    }
    if (result['ok'] == true) onChanged?.call();
    return result;
  }

  /// 写回（独立键 + 带版本号；原子替换由 RawStore 保证）。
  Future<bool> _write(List<ScheduleEvent> events) async {
    final envelope = exportEnvelope(
      events,
      updatedAt: coreNow().millisecondsSinceEpoch,
    );
    return _business.write(scheduleKey, jsonEncode(envelope));
  }

  /// 清空（**只删日程那一个键**；其余域与密钥不受影响）。
  Future<bool> clear() async {
    final ok = await queue.submit<bool>(() => _business.remove(scheduleKey));
    if (ok) onChanged?.call();
    return ok;
  }
}

/// 日程读盘结果（五态）。
class ScheduleReadResult {
  /// 构造读盘结果。
  const ScheduleReadResult({
    required this.state,
    required this.events,
    this.envelope,
  });

  /// 状态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 条目（只在 `ok` 时有内容）。
  final List<ScheduleEvent> events;

  /// 存储信封的可用副本（`empty` / `ok` 时有）。
  final Map<String, dynamic>? envelope;
}

/// 睡眠存储层（独立键 [StorageKeys.sleep]；版本 1；P1-4）。
class SleepStore {
  /// 构造睡眠存储层。
  SleepStore({required this.rawStore, WriteQueue? queue})
    : queue = queue ?? SerialWriteQueue();

  /// 底层原始存储。
  final RawStore rawStore;
  late final _business = RestoreBusinessStore(rawStore);

  /// 睡眠独立键。
  static const String sleepKey = StorageKeys.sleep;

  /// 信封结构版本。
  static const int sleepVersion = 1;

  /// 「读不出来」判定（口径同 [TodoStore.isReadError]）。
  static bool isReadError(String state) => !(state == 'ok' || state == 'empty');

  /// 串行写队列（与主库 / todo 共用一条链）。
  final WriteQueue queue;

  /// **变更回调**（真写成功才发）。
  void Function()? onChanged;

  /// 睡眠条目归一化（身份字段不合法 → null = 该条损坏）。
  ///
  /// ⚠️ 时长必须与起止时刻**自洽**（`minutes == 跨午夜时长`）且落在
  ///   30 分钟 ~ 16 小时内；不一致 = 该条损坏（不猜、不收敛）。
  SleepRecord? _normRecord(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final date = raw['date'];
    final bedtime = raw['bedtime'];
    final wakeTime = raw['wakeTime'];
    final minutes = raw['minutes'];
    if (id is! String || id.isEmpty) return null;
    if (!todoIsRealDate(date)) return null;
    if (bedtime is! String || wakeTime is! String) return null;
    final bed = _parseMinutes(bedtime);
    final wake = _parseMinutes(wakeTime);
    if (bed == null || wake == null) return null;
    if (minutes is! num || !minutes.isFinite) return null;
    var expected = wake - bed;
    if (expected <= 0) expected += 1440;
    if (minutes.toInt() != expected) return null;
    if (expected < 30 || expected > 960) return null;
    int intOf(Object? v) => v is num && v.isFinite ? v.toInt() : 0;
    return SleepRecord(
      id: id,
      date: date.toString(),
      bedtime: bedtime,
      wakeTime: wakeTime,
      minutes: expected,
      note: raw['note'] is String ? raw['note']! as String : '',
      source: raw['source'] is String ? raw['source']! as String : 'manual',
      edited: raw['edited'] == true,
      createdAt: intOf(raw['createdAt']),
    );
  }

  /// `HH:mm` → 自 00:00 起的分钟数；不合法 → null。
  static int? _parseMinutes(String text) {
    final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(text);
    if (m == null) return null;
    return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }

  /// 读盘 + 状态（五态；**静默丢条目 = 损坏**；id 重复 = 损坏）。
  Future<SleepReadResult> loadState() async {
    SleepReadResult withoutData(String state) => SleepReadResult(
      state: state,
      records: const [],
      envelope: state == 'empty' ? emptyEnvelope() : null,
    );

    final raw = await _business.read(sleepKey);
    final read = _readCollections(raw, sleepVersion, const ['records']);
    final parsed = read.data;
    if (parsed == null) return withoutData(read.state);
    final records = _uniqueRows(
      parsed['records'] as List<dynamic>,
      _normRecord,
      (r) => r.id,
    );
    if (records == null) return withoutData('corrupted');
    // 排除标记只属于当前设备，不放进备份信封。
    final Object? excluded = parsed['excludedDeviceIds'] ?? const <String>[];
    if (excluded is! List<dynamic> ||
        excluded.any((id) => id is! String || id.isEmpty)) {
      return withoutData('corrupted');
    }
    return SleepReadResult(
      state: 'ok',
      records: records,
      excludedDeviceIds: Set<String>.unmodifiable(excluded.cast<String>()),
      envelope: exportEnvelope(records, updatedAt: _updatedAt(parsed)),
    );
  }

  /// 空信封（**合法空态**）。
  static Map<String, dynamic> emptyEnvelope() => <String, dynamic>{
    'version': sleepVersion,
    'records': <dynamic>[],
    'updatedAt': 0,
  };

  /// 导出信封（**24 键备份的 `sleep` 键**）。
  static Map<String, dynamic> exportEnvelope(
    List<SleepRecord> records, {
    required int updatedAt,
  }) => <String, dynamic>{
    'version': sleepVersion,
    'records': records.map((SleepRecord r) => r.toMap()).toList(),
    'updatedAt': updatedAt,
  };

  /// **读 → 改 → 写**（写路径唯一入口；纪律同 [NotesStore.mutate]）。
  Future<Map<String, dynamic>> mutate(
    List<SleepRecord>? Function(List<SleepRecord> records) fn,
  ) => mutateWithExclusions((rows, _) => fn(rows));

  /// 同步时在写队列内复核排除标记，避免等待期间被删除的记录再次导入。
  Future<Map<String, dynamic>> mutateWithExclusions(
    List<SleepRecord>? Function(List<SleepRecord> records, Set<String> excluded)
    fn,
  ) async {
    final result = await queue.submit<Map<String, dynamic>>(() async {
      final r = await loadState();
      if (isReadError(r.state)) {
        return <String, dynamic>{
          'ok': false,
          'reason': 'readFailed',
          'records': <SleepRecord>[],
        };
      }
      // 移除设备记录和保存排除标记在同一次写入完成。撤销删除时同步清掉标记。
      final excluded = <String>{
        ...r.excludedDeviceIds,
        for (final record in r.records)
          if (record.source == 'health_connect' || record.id.startsWith('hc_'))
            record.id,
      };
      List<SleepRecord>? next;
      try {
        next = fn(r.records, r.excludedDeviceIds);
      } catch (_) {
        return <String, dynamic>{
          'ok': false,
          'reason': 'saveFailed',
          'records': <SleepRecord>[],
        };
      }
      if (next == null) {
        return <String, dynamic>{
          'ok': false,
          'reason': 'notFound',
          'records': <SleepRecord>[],
        };
      }
      excluded.removeAll(next.map((record) => record.id));
      final ok = await _write(next, excluded);
      return <String, dynamic>{
        'ok': ok,
        'reason': ok ? '' : 'saveFailed',
        'records': ok ? next : <SleepRecord>[],
      };
    });
    if (result['ok'] == true) onChanged?.call();
    return result;
  }

  /// 写回（独立键 + 带版本号）。
  Future<bool> _write(List<SleepRecord> records, Set<String> excluded) async {
    final envelope = exportEnvelope(
      records,
      updatedAt: coreNow().millisecondsSinceEpoch,
    );
    if (excluded.isNotEmpty) envelope['excludedDeviceIds'] = excluded.toList();
    return _business.write(sleepKey, jsonEncode(envelope));
  }

  /// 清空（**只删睡眠那一个键**；其余域与密钥不受影响）。
  Future<bool> clear() async {
    final ok = await _clearStoredKey(_business, queue, sleepKey);
    if (ok) onChanged?.call();
    return ok;
  }
}

/// 睡眠读盘结果（五态）。
class SleepReadResult {
  /// 构造读盘结果。
  const SleepReadResult({
    required this.state,
    required this.records,
    this.excludedDeviceIds = const <String>{},
    this.envelope,
  });

  /// 状态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 条目（只在 `ok` 时有内容）。
  final List<SleepRecord> records;

  /// 本机已隐藏的设备记录 ID。
  final Set<String> excludedDeviceIds;

  /// 存储信封的可用副本（`empty` / `ok` 时有）。
  final Map<String, dynamic>? envelope;
}

/// 记账闭环读盘结果（五态）。
class LedgerBudgetReadResult {
  /// 构造读盘结果。
  const LedgerBudgetReadResult({
    required this.state,
    required this.budgets,
    required this.subscriptions,
    required this.bills,
    this.envelope,
    this.recoveryOriginal,
  });

  /// 状态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 预算（自然月 / 自定义周期；只在 `ok` 时有内容）。
  final List<MonthlyBudget> budgets;

  /// 订阅登记（只在 `ok` 时有内容）。
  final List<Subscription> subscriptions;

  /// 待确认账单（只在 `ok` 时有内容）。
  final List<PendingBill> bills;

  /// 存储信封的可用副本（`empty` / `ok` 时有）。
  final Map<String, dynamic>? envelope;

  /// 仅在本机保留发生过旧版账单撞号的原始内容，清空本模块时一并移除。
  final String? recoveryOriginal;
}

/// 记账闭环存储层（独立键 [StorageKeys.ledgerBudget]；版本 1；P1-3）。
///
/// 口径同 [HabitsStore]：预算 + 订阅 + 账单**同信封** → 删除订阅连带其
/// 待确认账单在**同一个提交**内完成；**静默丢条目 = 损坏**；写路径唯一
/// 入口是 [mutate]（读 → 改 → 写，串行写队列 + 跨引擎事务）。
class LedgerBudgetStore {
  /// 构造记账闭环存储层。
  LedgerBudgetStore({required this.rawStore, WriteQueue? queue})
    : queue = queue ?? SerialWriteQueue();

  /// 底层原始存储。
  final RawStore rawStore;
  late final _business = RestoreBusinessStore(rawStore);

  /// 记账闭环独立键。
  static const String ledgerBudgetKey = StorageKeys.ledgerBudget;

  /// 信封结构版本。
  static const int ledgerBudgetVersion = 1;

  /// 「读不出来」判定（口径同 [TodoStore.isReadError]）。
  static bool isReadError(String state) => !(state == 'ok' || state == 'empty');

  /// 串行写队列（与主库 / todo 共用一条链）。
  final WriteQueue queue;

  /// **变更回调**（真写成功才发）。
  void Function()? onChanged;

  /// 预算条目归一化（身份字段不合法 → null = 该条损坏）。
  ///
  /// ⚠️ 周期键两种格式都收：自然月 `YYYY-MM`（与旧信封一致）/ 自定义
  ///   `起..止`（起止必须真实、起不晚于止，且与周期键逐字一致——不猜）。
  /// ⚠️ 旧信封没有 `periodType` → 按自然月读（向后兼容，不判损坏）。
  ///   集外 `periodType` → 该条按损坏算。
  MonthlyBudget? _normBudget(Object? raw) {
    if (raw is! Map) return null;
    final monthKey = raw['monthKey'];
    final amount = raw['amountCents'];
    if (monthKey is! String) return null;
    if (amount is! num || !amount.isFinite) return null;
    final cents = amount.toInt();
    if (cents < 1 || cents > 999999999) return null;
    final periodTypeRaw = raw['periodType'];
    final periodType = periodTypeRaw is String
        ? periodTypeRaw
        : budgetPeriodTypeMonth;
    if (periodType == budgetPeriodTypeMonth) {
      if (!budgetIsMonthKey(monthKey)) return null;
      return MonthlyBudget(monthKey: monthKey, amountCents: cents);
    }
    if (periodType != budgetPeriodTypeCustom) return null;
    final periodStart = raw['periodStart'];
    final periodEnd = raw['periodEnd'];
    if (periodStart is! String || periodEnd is! String) return null;
    final derivedKey = budgetCustomPeriodKey(
      periodStart: periodStart,
      periodEnd: periodEnd,
    );
    if (derivedKey.isEmpty || derivedKey != monthKey) return null;
    return MonthlyBudget(
      monthKey: monthKey,
      amountCents: cents,
      periodType: periodType,
      periodStart: periodStart,
      periodEnd: periodEnd,
    );
  }

  /// 订阅条目归一化（身份字段不合法 → null = 该条损坏）。
  ///
  /// ⚠️ 分类集外 / 周期集外 / 扣款日越界 → 该条按损坏算（不猜一个分类或
  ///   周期替用户做主；收敛一个假周期会改掉扣款月的判定）。
  Subscription? _normSubscription(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    final amount = raw['amountCents'];
    final categoryId = raw['categoryId'];
    final period = raw['period'];
    final day = raw['dayOfMonth'];
    final startMonth = raw['startMonthKey'];
    final firstDueDate = raw['firstDueDate'];
    if (id is! String || id.isEmpty) return null;
    if (name is! String || name.isEmpty) return null;
    if (amount is! num || !amount.isFinite) return null;
    final cents = amount.toInt();
    if (cents < 1 || cents > 999999999) return null;
    if (categoryId is! String || categoryId.isEmpty) return null;
    // ⚠️ 分类必须是固定 16 类之一（集外分类的账单入账时无处归类 → 损坏）。
    if (!ledgerIsCategory(categoryId)) return null;
    if (period is! String || !budgetIsPeriod(period)) return null;
    if (day is! num || !day.isFinite) return null;
    final dayOfMonth = day.toInt();
    if (dayOfMonth < 1 || dayOfMonth > 31) return null;
    if (startMonth is! String || !budgetIsMonthKey(startMonth)) return null;
    final effective = raw['effectiveFrom'] ?? '';
    if (effective is! String ||
        effective.isNotEmpty && !todoIsRealDate(effective)) {
      return null;
    }
    final weeklyFirstDue = firstDueDate is String ? firstDueDate : '';
    if (period == 'weekly' && !budgetIsWeeklyFirstDueDate(weeklyFirstDue)) {
      return null;
    }
    return Subscription(
      id: id,
      name: name,
      amountCents: cents,
      categoryId: categoryId,
      period: period,
      dayOfMonth: dayOfMonth,
      startMonthKey: startMonth,
      active: raw['active'] == true,
      createdAt: raw['createdAt'] is num && (raw['createdAt']! as num).isFinite
          ? (raw['createdAt']! as num).toInt()
          : 0,
      firstDueDate: period == 'weekly' ? weeklyFirstDue : '',
      effectiveFrom: effective,
    );
  }

  /// 账单条目归一化（身份字段不合法 → null = 该条损坏）。
  ///
  /// ⚠️ 状态集外 → 该条按损坏算（`pending / deferred / confirmed / dismissed` 之外
  ///   的状态无法判定「该不该入账」，不猜）。
  PendingBill? _normBill(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final subscriptionId = raw['subscriptionId'];
    final monthKey = raw['monthKey'];
    final dueDateKey = raw['dueDateKey'];
    final amount = raw['amountCents'];
    final status = raw['status'];
    if (id is! String || id.isEmpty) return null;
    if (subscriptionId is! String || subscriptionId.isEmpty) return null;
    if (monthKey is! String || !budgetIsMonthKey(monthKey)) return null;
    if (dueDateKey is! String || !todoIsRealDate(dueDateKey)) return null;
    if (amount is! num || !amount.isFinite) return null;
    final cents = amount.toInt();
    if (cents < 1 || cents > 999999999) return null;
    if (status is! String ||
        (status != 'pending' &&
            status != 'deferred' &&
            status != 'confirmed' &&
            status != 'dismissed')) {
      return null;
    }
    final category = raw['categoryId'] ?? '';
    final name = raw['subscriptionName'] ?? '';
    if (category is! String ||
        category.isNotEmpty && !ledgerIsCategory(category) ||
        name is! String) {
      return null;
    }
    return PendingBill(
      id: id,
      categoryId: category,
      subscriptionName: name,
      subscriptionId: subscriptionId,
      monthKey: monthKey,
      dueDateKey: dueDateKey,
      amountCents: cents,
      status: status,
      createdAt: raw['createdAt'] is num && (raw['createdAt']! as num).isFinite
          ? (raw['createdAt']! as num).toInt()
          : 0,
      ledgerEntryId: raw['ledgerEntryId'] is String
          ? raw['ledgerEntryId'] as String
          : null,
      confirmedAt: raw['confirmedAt'] is num
          ? (raw['confirmedAt']! as num).toInt()
          : null,
    );
  }

  /// 读盘 + 状态（五态；**静默丢条目 = 损坏**；预算的**周期键** / `id` /
  ///   `(subscriptionId, monthKey)` 重复 = 损坏；预算**日期区间重叠** = 损坏）。
  Future<LedgerBudgetReadResult> loadState() async {
    LedgerBudgetReadResult withoutData(String state) => LedgerBudgetReadResult(
      state: state,
      budgets: const [],
      subscriptions: const [],
      bills: const [],
      envelope: state == 'empty' ? emptyEnvelope() : null,
    );

    final raw = await _business.read(ledgerBudgetKey);
    final read = _readCollections(raw, ledgerBudgetVersion, const [
      'budgets',
      'subscriptions',
      'bills',
    ]);
    final parsed = read.data;
    if (parsed == null) return withoutData(read.state);
    final budgets = _uniqueRows(
      parsed['budgets'] as List<dynamic>,
      _normBudget,
      (b) => b.monthKey,
    );
    if (budgets == null) return withoutData('corrupted');
    // 只排序校验用的区间，保留预算原始顺序。闭区间共用一天也算重叠。
    final ranges = <({String start, String end})>[];
    for (final budget in budgets) {
      final range = budgetRangeOf(
        periodType: budget.periodType,
        monthKey: budget.monthKey,
        periodStart: budget.periodStart,
        periodEnd: budget.periodEnd,
      );
      if (range == null) return withoutData('corrupted');
      ranges.add(range);
    }
    ranges.sort((a, b) => a.start.compareTo(b.start));
    for (var i = 1; i < ranges.length; i++) {
      if (budgetRangesOverlap(
        startA: ranges[i - 1].start,
        endA: ranges[i - 1].end,
        startB: ranges[i].start,
        endB: ranges[i].end,
      )) {
        return withoutData('corrupted');
      }
    }
    final subscriptions = _uniqueRows(
      parsed['subscriptions'] as List<dynamic>,
      _normSubscription,
      (s) => s.id,
    );
    if (subscriptions == null) return withoutData('corrupted');
    final bills = <PendingBill>[];
    final billIds = <String>{};
    final billPairs = <String>{};
    var recoveryOriginal = parsed['recoveryOriginal'] is String
        ? parsed['recoveryOriginal'] as String
        : null;
    for (final entry in parsed['bills'] as List<dynamic>) {
      var bill = _normBill(entry);
      // 旧版改扣款日可生成同月同 ID 的两张账单。仅重命名已知冲突，保留原始状态和账目关联。
      if (bill != null &&
          billIds.contains(bill.id) &&
          bill.id == budgetPendingBillId(bill.subscriptionId, bill.monthKey) &&
          bill.dueDateKey.startsWith(bill.monthKey)) {
        recoveryOriginal ??= raw.value is String
            ? raw.value as String
            : jsonEncode(parsed);
        bill = PendingBill.fromMap({
          ...bill.toMap(),
          'id': budgetPendingBillIdForDate(
            bill.subscriptionId,
            bill.dueDateKey,
          ),
        });
      }
      if (bill == null || billIds.contains(bill.id)) {
        return withoutData('corrupted');
      }
      // ⚠️ `(subscriptionId, dueDateKey)` **唯一**是信封契约（周订阅同月
      //   允许多条、但同一应扣日只能一条）→ 重复 = 损坏。
      //   旧账单缺应扣日时退回按月判，兼容存量。
      final pair = bill.dueDateKey.isEmpty
          ? '${bill.subscriptionId}|${bill.monthKey}'
          : '${bill.subscriptionId}|${bill.dueDateKey}';
      if (billPairs.contains(pair)) {
        return withoutData('corrupted');
      }
      billIds.add(bill.id);
      billPairs.add(pair);
      bills.add(bill);
    }
    return LedgerBudgetReadResult(
      state: 'ok',
      budgets: budgets,
      subscriptions: subscriptions,
      bills: bills,
      recoveryOriginal: recoveryOriginal,
      envelope: exportEnvelope(
        budgets,
        subscriptions,
        bills,
        updatedAt: _updatedAt(parsed),
      ),
    );
  }

  /// 空信封（**合法空态**）。
  static Map<String, dynamic> emptyEnvelope() => <String, dynamic>{
    'version': ledgerBudgetVersion,
    'budgets': <dynamic>[],
    'subscriptions': <dynamic>[],
    'bills': <dynamic>[],
    'updatedAt': 0,
  };

  /// 导出信封（**24 键备份的 `ledgerBudget` 键**）。
  static Map<String, dynamic> exportEnvelope(
    List<MonthlyBudget> budgets,
    List<Subscription> subscriptions,
    List<PendingBill> bills, {
    required int updatedAt,
  }) => <String, dynamic>{
    'version': ledgerBudgetVersion,
    'budgets': budgets.map((MonthlyBudget b) => b.toMap()).toList(),
    'subscriptions': subscriptions.map((Subscription s) => s.toMap()).toList(),
    'bills': bills.map((PendingBill b) => b.toMap()).toList(),
    'updatedAt': updatedAt,
  };

  /// **读 → 改 → 写**（写路径唯一入口；纪律同 [HabitsStore.mutate]）。
  ///
  /// ⚠️ fn 拿到的三份列表是**同一份权威读数**；删除订阅连带其待确认账单
  ///   在**同一个提交**内完成（信封三数组同键 → 天然原子）。
  /// ⚠️ 整段读改写包在 `_business.transaction` 内（跨引擎互斥，同
  ///   [HabitsStore.mutate] 的方向 C 复审修复）。
  Future<Map<String, dynamic>> mutate(
    ({
      List<MonthlyBudget>? budgets,
      List<Subscription>? subscriptions,
      List<PendingBill>? bills,
    })?
    Function(
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    )
    fn,
  ) async {
    final result = await queue.submit<Map<String, dynamic>>(() async {
      return _business.transaction<Map<String, dynamic>>(() async {
        final journal = await _business.read(StorageKeys.clearUndo);
        if (journal.state != RawReadState.absent) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'busy',
            'budgets': <MonthlyBudget>[],
            'subscriptions': <Subscription>[],
            'bills': <PendingBill>[],
          };
        }
        final r = await loadState();
        if (isReadError(r.state)) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'readFailed',
            'budgets': <MonthlyBudget>[],
            'subscriptions': <Subscription>[],
            'bills': <PendingBill>[],
          };
        }
        ({
          List<MonthlyBudget>? budgets,
          List<Subscription>? subscriptions,
          List<PendingBill>? bills,
        })?
        next;
        try {
          next = fn(r.budgets, r.subscriptions, r.bills);
        } catch (_) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'saveFailed',
            'budgets': <MonthlyBudget>[],
            'subscriptions': <Subscription>[],
            'bills': <PendingBill>[],
          };
        }
        if (next == null) {
          return <String, dynamic>{
            'ok': false,
            'reason': 'notFound',
            'budgets': <MonthlyBudget>[],
            'subscriptions': <Subscription>[],
            'bills': <PendingBill>[],
          };
        }
        final budgets = next.budgets ?? r.budgets;
        final subscriptions = next.subscriptions ?? r.subscriptions;
        final bills = next.bills ?? r.bills;
        final ok = await _write(
          budgets,
          subscriptions,
          bills,
          r.recoveryOriginal,
        );
        return <String, dynamic>{
          'ok': ok,
          'reason': ok ? '' : 'saveFailed',
          'budgets': ok ? budgets : <MonthlyBudget>[],
          'subscriptions': ok ? subscriptions : <Subscription>[],
          'bills': ok ? bills : <PendingBill>[],
        };
      });
    });
    if (result['ok'] == true) onChanged?.call();
    return result;
  }

  /// 写回（独立键 + 带版本号）。
  Future<bool> _write(
    List<MonthlyBudget> budgets,
    List<Subscription> subscriptions,
    List<PendingBill> bills,
    String? recoveryOriginal,
  ) async {
    final ids = <String>{};
    final dates = <(String, String)>{};
    for (final bill in bills) {
      if (!ids.add(bill.id) ||
          !dates.add((bill.subscriptionId, bill.dueDateKey)) ||
          _normBill(bill.toMap()) == null) {
        return false;
      }
    }
    final envelope = exportEnvelope(
      budgets,
      subscriptions,
      bills,
      updatedAt: coreNow().millisecondsSinceEpoch,
    );
    if (recoveryOriginal != null) {
      envelope['recoveryOriginal'] = recoveryOriginal;
    }
    return _business.write(ledgerBudgetKey, jsonEncode(envelope));
  }

  /// 清空（**预算 + 订阅 + 账单一并删** —— 同一个键）。
  Future<bool> clear() async {
    final ok = await _clearStoredKey(_business, queue, ledgerBudgetKey);
    if (ok) onChanged?.call();
    return ok;
  }
}

/// 存储编排层（照搬 `storage.js` 的可观察语义）。
class StorageService {
  /// 业务记录图片所在的应用支持目录。聊天图片归对话存储目录管理。
  final Future<Directory> Function() imageSupportDirectory;

  /// 构造存储层。
  ///
  /// ⚠️ **批 9**：[notesStore] / [habitsStore] 可注入；不传 → 用同一
  ///   [rawStore] / [queue] **就地构造**（与主信封、todo **共用同一条写队列**，
  ///   工程设计 §2.4「notes/habits 加入同一条队列」）。
  /// ⚠️ **P1-1**：[scheduleStore] 同口径可注入（不传 → 就地构造）。
  /// ⚠️ **P1-3**：[ledgerBudgetStore] 同口径（预算 + 订阅 + 账单同键）。
  /// ⚠️ **P1-A（PA-2A）**：[dailyPlanStore] 同口径（每日规划草稿独立键；
  ///   时钟取 `coreNow`，与本文件各 store 的 `updatedAt` 同源）。
  /// ⚠️ **P1-C（PA-2B）**：[scheduledTaskStore] 同口径（定时任务独立键；
  ///   导出侧与清空槽均已接入（见 `clearSlots` 尾部与 `exportBackup`），
  ///   恢复编排归 PA-3A）。
  StorageService({
    this.imageSupportDirectory = getApplicationSupportDirectory,
    required this.rawStore,
    required this.todoStore,
    NotesStore? notesStore,
    HabitsStore? habitsStore,
    ScheduleStore? scheduleStore,
    SleepStore? sleepStore,
    LedgerBudgetStore? ledgerBudgetStore,
    DailyPlanStore? dailyPlanStore,
    ScheduledTaskStore? scheduledTaskStore,
    EnvelopeMigrator? migrator,
    MaintenanceGate? gate,
    WriteQueue? queue,
  }) : migrator = migrator ?? EnvelopeMigratorImpl(),
       gate = gate ?? MaintenanceGate(),
       queue = queue ?? SerialWriteQueue() {
    this.notesStore =
        notesStore ?? NotesStore(rawStore: rawStore, queue: queue);
    this.habitsStore =
        habitsStore ?? HabitsStore(rawStore: rawStore, queue: queue);
    this.scheduleStore =
        scheduleStore ?? ScheduleStore(rawStore: rawStore, queue: queue);
    this.sleepStore =
        sleepStore ?? SleepStore(rawStore: rawStore, queue: queue);
    this.ledgerBudgetStore =
        ledgerBudgetStore ??
        LedgerBudgetStore(rawStore: rawStore, queue: queue);
    this.dailyPlanStore =
        dailyPlanStore ??
        DailyPlanStore(
          rawStore: rawStore,
          queue: this.queue,
          gate: this.gate,
          now: () => coreNow(),
        );
    // ⚠️ **P1-C（PA-2B）**：定时任务与主信封 / todo 共用同一条写队列
    //   （跨引擎互斥由 `ScheduledTaskStore` 自己的 `RawStore.transaction` 兜底）。
    final business = RestoreBusinessStore(rawStore);
    this.scheduledTaskStore =
        scheduledTaskStore ??
        ScheduledTaskStore(rawStore: business, queue: this.queue);
    this.scheduledTaskStore.onChanged = () =>
        changeSignal.emit(StorageChangeScope.scheduledTasks);
    personalMemoryStore = PersonalMemoryStore(
      rawStore: business,
      queue: this.queue,
      gate: this.gate,
    );
    personalMemoryStore.onChanged = () =>
        changeSignal.emit(StorageChangeScope.personalMemory);
    preferenceStore = PreferenceStore(
      rawStore: business,
      queue: this.queue,
      gate: this.gate,
    );
    preferenceStore.onChanged = () =>
        changeSignal.emit(StorageChangeScope.preferences);
    weeklySummaryStore = WeeklySummaryStore(
      rawStore: business,
      queue: this.queue,
      gate: this.gate,
    );
    weeklySummaryStore.onChanged = () =>
        changeSignal.emit(StorageChangeScope.weeklySummary);
    // ⚠️ **D-B7-02**：各域的变更信号**由这里接上**（域写入走各自的 Store，
    //   不经 [commit]）→ 读侧不必挨个写路径去通知。
    todoStore.onChanged = () => changeSignal.emit(StorageChangeScope.todo);
    this.notesStore.onChanged = () =>
        changeSignal.emit(StorageChangeScope.notes);
    this.habitsStore.onChanged = () =>
        changeSignal.emit(StorageChangeScope.habits);
    this.scheduleStore.onChanged = () =>
        changeSignal.emit(StorageChangeScope.schedule);
    this.sleepStore.onChanged = () =>
        changeSignal.emit(StorageChangeScope.sleep);
    this.ledgerBudgetStore.onChanged = () =>
        changeSignal.emit(StorageChangeScope.ledgerBudget);
  }

  /// 整库清空或恢复后，先前的单条撤销不能再写回旧数据。
  int get replacementGeneration => _replacementGeneration;
  int _replacementGeneration = 0;

  /// 底层原始存储。
  final RawStore rawStore;

  /// 待办存储层。
  final TodoStore todoStore;

  /// 笔记存储层（**批 9**；构造时未注入 → 就地构造，见 [StorageService]）。
  late final NotesStore notesStore;

  /// 习惯存储层（**批 9**；构造时未注入 → 就地构造）。
  late final HabitsStore habitsStore;

  /// 日程存储层（**P1-1**；构造时未注入 → 就地构造）。
  late final ScheduleStore scheduleStore;

  /// 睡眠存储层（**P1-4**；构造时未注入 → 就地构造）。
  late final SleepStore sleepStore;

  /// 记账闭环存储层（**P1-3**；构造时未注入 → 就地构造）。
  late final LedgerBudgetStore ledgerBudgetStore;

  /// 每日规划草稿存储层（**P1-A**；构造时未注入 → 就地构造；不进导出备份）。
  late final DailyPlanStore dailyPlanStore;

  /// 定时任务存储层（**P1-C · PA-2B**；构造时未注入 → 就地构造）。
  ///
  /// `scheduledTasks` 同时用于导出和应用内恢复，在 journal v9 加入 [clearSlots]。
  /// ⚠️ `onChanged` 暂未接 `StorageChangeScope`（枚举没有定时任务域；
  ///   接线归 UI / 引擎步骤，不在本步扩枚举）。
  late final ScheduledTaskStore scheduledTaskStore;

  /// Explicit personal memories, sharing the resolved queue and gate.
  late final PersonalMemoryStore personalMemoryStore;

  /// P1-2 preference layer, sharing the resolved queue and gate.
  late final PreferenceStore preferenceStore;

  /// P1-2 weekly-summary layer, sharing the resolved queue and gate.
  late final WeeklySummaryStore weeklySummaryStore;

  /// 迁移器。
  final EnvelopeMigrator migrator;

  /// 维护闸门。
  final MaintenanceGate gate;

  /// 写队列。
  final WriteQueue queue;

  /// **业务数据变更信号**（**一处发信号、读侧按域订阅**；D-B7-02）。
  ///
  /// ⚠️ **成功才发**：写失败 / 回滚 → 不发 → 读侧保持原值（不误刷）。
  final StorageChangeSignal changeSignal = StorageChangeSignal();

  String _readState = 'initializing';
  Map<String, String> _moduleErrors = <String, String>{};

  /// 「曾成功录入的件数」（**只增不减**；模块级状态，不在库对象里）。
  int everAdded = 0;

  /// 「添加到我的小程序」引导条的关闭位（模块级状态）。
  bool favHintOff = false;

  /// 当前读盘状态。
  String get readState => _readState;

  /// 模块级错误。
  Map<String, String> get moduleErrors =>
      Map<String, String>.from(_moduleErrors);

  /// 是否允许写入（读资格正常 + 无模块级错误 + gate 开放）。
  bool get canWrite =>
      gate.isOpen &&
      (_readState == 'ok' || _readState == 'empty') &&
      _moduleErrors.isEmpty;

  /// 读失败的结果（**不伪装空库**）。
  StorageReadState _readFailure(String state) {
    _readState = state;
    return StorageReadState(
      state: state,
      writable: false,
      corrupted: state == 'corrupted',
      deviceIdFresh: false,
      db: getDB() ?? coreDefaults(),
      loadError: true,
      moduleErrors: _moduleErrors,
    );
  }

  /// 读盘（主键 + 影子键）。
  ///
  /// [recoverCorrupted] 为真时走**受保护恢复**（留损坏副本 → 重置落盘 → 沿用影子键
  /// 里的既有 deviceId 与隐私偏好）。
  ///
  /// ⚠️ **D-221 启动恢复优先**（批 7）：进来先看**有没有未完成的清空**
  ///   （journal 键）→ 有就**先按 journal 还原**（恢复优先于一切用户操作；
  ///   恢复是**消费** journal，不重复弹确认）→ 再读盘。
  ///   没有 journal 时这一步是 **no-op**（不多读一次盘）。
  Future<StorageReadState> load({bool recoverCorrupted = false}) async {
    // 启动恢复也必须等活跃清空提交，不能把另一引擎正在写的 journal
    // 当成崩溃残留并回滚。与后台待办/打卡复用同一个目录事务。
    return queue.submit<StorageReadState>(() async {
      try {
        return await rawStore.transaction(
          () => _loadInTransaction(recoverCorrupted: recoverCorrupted),
        );
      } on Object {
        // 目录锁不可用时不能重放。若无法证明快照缺席，独立业务键同样保持隔离。
        try {
          if ((await rawStore.read(RestoreSnapshot.key)).state !=
              RawReadState.absent) {
            _blockPendingSnapshot();
          }
        } on Object {
          _blockPendingSnapshot();
        }
        return _readFailure('ioError');
      }
    });
  }

  Future<StorageReadState> _loadInTransaction({
    required bool recoverCorrupted,
  }) async {
    // 导入快照独立于清空日志。成功删除前都视为未提交，先恢复再开放业务库。
    if (!await RestoreSnapshot.recoverPending(rawStore)) {
      _blockPendingSnapshot();
      return _readFailure('ioError');
    }
    if (_snapshotPending) {
      _snapshotPending = false;
      gate.open();
    }
    RestoreSnapshot.blockBusiness(rawStore, false);
    // 快照核对完成后，沿用原有的旧键名迁移和清空日志处理顺序。
    await _migrateLegacyAiKey();
    // ⚠️ **先恢复未完成的清空**（journal 存在才动；没有则完全不打扰）。
    final pending = await _recoverPendingOnInit();
    if (pending != null) {
      final restored = _restoredReadState;
      if (restored != null) {
        if (restored.state == 'corrupted' && recoverCorrupted) {
          return _recoverCorrupted(restored);
        }
        return restored;
      }
      // ⚠️ **恢复没成功** → 如实返回读不出来态（不假装正常空库）。
      return _readFailure('ioError');
    }
    final res = await _loadNow();
    // P1-A · PA-2A 评审 C7：过期草稿只在「打开今日规划页」时才懒删，用户长期
    // 不打开就会把昨天的个人计划留在盘上。装载事务内顺手清一次（best-effort；
    // 坏档 / 清空 journal 在途 / 读失败都不动）。
    await dailyPlanStore.purgeStaleInLoadTransaction();
    if (res.state == 'corrupted' && recoverCorrupted) {
      return _recoverCorrupted(res);
    }
    return res;
  }

  /// **旧键名密钥文件的一次性迁移**（批 7 · F3）。
  ///
  /// ⚠️ **P0-1（2026-12-09）**：本方法只负责「旧名 → 新名」这一步；
  ///   新名文件随后由 `FileKeyStore.load()` 一次性迁进 Android Keystore
  ///   加密存储并删除（`lib/settings/key_store.dart`）—— 密钥最终的家
  ///   是加密存储，不是新名明文文件。
  ///
  /// ⚠️ **为什么需要**：键名归一（D-B7-01）后，新键名与旧键名**不是同一个文件**
  ///   → 升级设备上「用户已配的密钥」还躺在**旧名文件**里（明文）。
  ///   若只删旧名 → **用户密钥丢失**（要重新配）；若不处理 → 旧名文件**永久残留**
  ///   （旧键名不在 15 槽中，清空全部时由 `_finishCleared` 另行尝试删除）。
  ///   → **改名迁移**：旧名在、新名不在 → 把值写到新名 → 删旧名。
  ///
  /// ⚠️ **数据安全（等价于原子改名）**：
  ///   · 新名**先**原子落盘（`RawStore.write` = temp + rename）→ 旧名**后**删；
  ///   · 中途崩溃 → **两名都在** → 下次启动走「新名已在」分支 → **只删旧名**；
  ///   · **用户密钥任何时刻都不会丢**（最坏情况是两份都在，下一次启动收敛成一份）。
  /// ⚠️ **新名已在** → 旧名是**残留**（迁移已完成过 / 上次崩在中途）→ **删掉旧名**。
  /// ⚠️ **写失败** → **旧名原样保留**（不丢密钥；下次启动再试）。
  Future<void> _migrateLegacyAiKey() async {
    final legacy = await rawStore.read(StorageKeys.aiKeyLegacy);
    if (legacy.state != RawReadState.present) return;
    final current = await rawStore.read(StorageKeys.aiKey);
    if (current.state == RawReadState.present) {
      // 新名已在 → 旧名是残留 → 删掉（**不覆盖新名**：新名才是当前真相）。
      await rawStore.remove(StorageKeys.aiKeyLegacy);
      storageTrace('P1', 'migrateLegacyAiKey: 新名已在 → 删旧名残留');
      return;
    }
    if (legacy.value == null) {
      await rawStore.remove(StorageKeys.aiKeyLegacy);
      return;
    }
    final ok = await rawStore.write(StorageKeys.aiKey, legacy.value as Object);
    if (!ok) {
      // ⚠️ **写失败 → 旧名原样保留**（宁可多留一份，也不丢用户密钥）。
      storageTrace('P1', 'migrateLegacyAiKey: 写新名失败 → 旧名保留');
      return;
    }
    await rawStore.remove(StorageKeys.aiKeyLegacy);
    storageTrace('P1', 'migrateLegacyAiKey: 已迁移到新名');
  }

  /// 启动期的**待恢复清空**检查（**只在初始化路径调用**）。
  ///
  /// ⚠️ **没有 journal → 返回 null**（no-op，不多读盘）。
  /// ⚠️ 恢复失败 → **如实进入待恢复态**（gate 关 → 不可写）。
  Future<StorageClearResult?> _recoverPendingOnInit() async {
    final log = await rawStore.read(StorageKeys.clearUndo);
    if (log.state == RawReadState.absent) return null;
    final result = await _recoverNow();
    lastRecovery = result;
    return result;
  }

  /// 读盘的内部实现（**不走队列**；只在**队列临界区内**调用）。
  ///
  /// ⚠️ **D-B4-01（批 5）**：本方法会 **`setDB` 换库 + 重置 `readState`** →
  ///   **绝不能在队列外直调** → 调用方必须把它排进**既有写队列**
  ///   （`exportBackup` / `reloadFromDisk` 都这么做）→ 与在途写互斥。
  Future<StorageReadState> _loadNow({bool forRestore = false}) async {
    // 恢复重读期间沿用上次读态，新的 commit/save 仍可排队。启动和重载不变。
    if (!forRestore) _readState = 'initializing';
    _moduleErrors = <String, String>{};
    final main = await rawStore.read(StorageKeys2.main);
    final prefsRead = await rawStore.read(StorageKeys2.prefs);
    if (main.state == RawReadState.ioError ||
        prefsRead.state == RawReadState.ioError) {
      return _readFailure('ioError');
    }

    var prefs = <String, dynamic>{};
    if (prefsRead.state == RawReadState.present) {
      try {
        final raw = prefsRead.value;
        final decoded = raw is String ? jsonDecode(raw) : raw;
        if (decoded is Map) prefs = Map<String, dynamic>.from(decoded);
      } catch (_) {
        prefs = <String, dynamic>{};
      }
    }

    Object? parsed;
    Object? raw;
    var corrupted = false;
    if (main.state == RawReadState.present) {
      raw = main.value;
      try {
        parsed = raw is String ? jsonDecode(raw) : raw;
      } catch (_) {
        corrupted = true;
      }
      if (parsed is! Map) corrupted = true;
    }

    // 版本不认识 → **不猜**（形状可能变了）。
    if (!corrupted && parsed is Map && parsed.containsKey('schemaVersion')) {
      final v = parsed['schemaVersion'];
      final n = v is num ? v.toInt() : coreJsNumber(v).toInt();
      if (n < 1 || n > migrator.currentSchemaVersion) {
        return _readFailure('badVersion');
      }
    }

    // ⚠️ **合法 JSON ≠ 合法数据库**：结构错同样是「数据损坏」。
    if (!corrupted && main.state == RawReadState.present) {
      final structurallyBad =
          !(parsed is Map &&
              !identical(parsed, <dynamic>[]) &&
              parsed['items'] is List &&
              (parsed['categories'] == null || parsed['categories'] is List));
      if (structurallyBad) corrupted = true;
    }

    if (!corrupted && parsed is Map && parsed['items'] is List) {
      for (final key in <String>['weights', 'ledgerEntries']) {
        final v = parsed[key];
        if (v != null && v is! List) _moduleErrors[key] = 'invalidCollection';
      }
      // 「曾录入件数」**只在主键有效时恢复**。
      everAdded = (prefs['everAdded'] is num)
          ? (prefs['everAdded'] as num).toInt()
          : 0;
      favHintOff = prefs['favHintOff'] == true;
      final hadDeviceId = coreTruthy(parsed['deviceId']);
      final db = <String, dynamic>{
        'schemaVersion': parsed.containsKey('schemaVersion')
            ? parsed['schemaVersion']
            : 5,
        'threshold': _validThreshold(parsed['threshold']),
        'notify': parsed.containsKey('notify') ? parsed['notify'] : true,
        'dnd': parsed['dnd'] == true,
        'analytics': parsed.containsKey('analytics')
            ? parsed['analytics']
            : true,
        'continuousMode': parsed.containsKey('continuousMode')
            ? parsed['continuousMode']
            : true,
        'categories':
            (parsed['categories'] is List &&
                (parsed['categories'] as List).isNotEmpty)
            ? parsed['categories']
            : coreDefaultCategories
                  .map((Map<String, dynamic> c) => Map<String, dynamic>.from(c))
                  .toList(),
        'items': parsed['items'],
        // 修复 480f6583 后冷启动丢联动记录，原值留给备份处理器严格校验。
        if (parsed.containsKey('crossDomainLinks'))
          'crossDomainLinks': parsed['crossDomainLinks'],
        'weights': parsed['weights'] is List ? parsed['weights'] : <dynamic>[],
        'ledgerEntries': parsed['ledgerEntries'] is List
            ? parsed['ledgerEntries']
            : <dynamic>[],
        'weightSettings': weightNormSettings(parsed['weightSettings']),
        'deviceId': coreTruthy(parsed['deviceId'])
            ? parsed['deviceId']
            : _newDeviceId(),
        'lastCategory': parsed.containsKey('lastCategory')
            ? parsed['lastCategory']
            : null,
        'lastShelfByCat': parsed['lastShelfByCat'] is Map
            ? parsed['lastShelfByCat']
            : <String, dynamic>{},
      };
      final migrated = await migrator.migrate(db);
      if (!migrated.ok) {
        return _readFailure('ioError');
      }
      final finalDb = migrated.db!;
      _readState = 'ok';
      if (!forRestore) {
        storageTrace(
          'P1',
          'setDB@loadNow-ok id=${identityHashCode(finalDb)} weights=${_traceLen(finalDb['weights'])} ledgerEntries=${_traceLen(finalDb['ledgerEntries'])} items=${_traceLen(finalDb['items'])}',
        );
        setDB(finalDb);
      }
      return StorageReadState(
        state: _readState,
        writable: canWrite,
        corrupted: false,
        deviceIdFresh: !hadDeviceId,
        db: finalDb,
        moduleErrors: _moduleErrors,
      );
    }

    // ⚠️ **恢复用户的关键选择**（主键坏了 ≠ 用户的选择作废）。
    if (!corrupted) {
      everAdded = 0;
      favHintOff = prefs['favHintOff'] == true;
    }
    final freshFromPrefs = !coreTruthy(prefs['deviceId']);
    final fresh = <String, dynamic>{
      'schemaVersion': 5,
      'threshold': _validThreshold(prefs['threshold']),
      'notify': prefs.containsKey('notify') ? prefs['notify'] : true,
      'dnd': prefs['dnd'] == true,
      'analytics': prefs.containsKey('analytics') ? prefs['analytics'] : true,
      'continuousMode': prefs.containsKey('continuousMode')
          ? prefs['continuousMode']
          : true,
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
      'deviceId': coreTruthy(prefs['deviceId'])
          ? prefs['deviceId']
          : _newDeviceId(),
      'categories': coreDefaultCategories
          .map((Map<String, dynamic> c) => Map<String, dynamic>.from(c))
          .toList(),
      'items': <dynamic>[],
      'weights': <dynamic>[],
      // ⚠️ **批 10 S10-3（AD-014 · 跨重启面）**：fresh 分支（主键 absent /
      //   损坏）此前一律 `weightNormSettings(null)` → 清空全部（删主键）后
      //   冷启动会把体重单位 / 身高 / 目标回落默认。现与同分支的
      //   threshold / notify / deviceId 同口径**从影子键读回**（影子自本次
      //   修改起携带 `weightSettings`，见 `_writePrefs`）；旧影子无此字段 →
      //   `weightNormSettings(null)` 落默认（与旧行为一致，不制造迁移）。
      'weightSettings': weightNormSettings(prefs['weightSettings']),
      'ledgerEntries': <dynamic>[],
    };
    final migrated = await migrator.migrate(fresh);
    final finalFresh = migrated.ok ? migrated.db! : fresh;
    _readState = corrupted ? 'corrupted' : 'empty';
    if (!corrupted && !forRestore) {
      storageTrace(
        'P1',
        'setDB@loadNow-empty id=${identityHashCode(finalFresh)} weights=${_traceLen(finalFresh['weights'])} ledgerEntries=${_traceLen(finalFresh['ledgerEntries'])} items=${_traceLen(finalFresh['items'])}',
      );
      setDB(finalFresh);
    }
    return StorageReadState(
      state: _readState,
      writable: canWrite,
      corrupted: corrupted,
      deviceIdFresh: !corrupted && freshFromPrefs,
      db: corrupted ? (getDB() ?? finalFresh) : finalFresh,
      raw: raw,
      moduleErrors: _moduleErrors,
      loadError: corrupted,
    );
  }

  /// 受保护恢复（留损坏副本 → 重置落盘 → 沿用影子键里的 deviceId 与隐私偏好）。
  Future<StorageReadState> _recoverCorrupted(StorageReadState res) async {
    final copied = await _copyCorruptedNow(res.raw);
    if (!copied) return res;
    final recoveryDb = res.db ?? coreDefaults();
    final written = await rawStore.write(
      StorageKeys2.main,
      jsonEncode(recoveryDb),
    );
    if (!written) return res;
    storageTrace(
      'P1',
      'setDB@recoverCorrupted id=${identityHashCode(recoveryDb)} weights=${_traceLen(recoveryDb['weights'])} ledgerEntries=${_traceLen(recoveryDb['ledgerEntries'])} items=${_traceLen(recoveryDb['items'])}',
    );
    setDB(recoveryDb);
    everAdded = 0;
    _readState = 'ok';
    await _writePrefs();
    return StorageReadState(
      state: _readState,
      writable: true,
      corrupted: true,
      deviceIdFresh: false,
      db: recoveryDb,
      moduleErrors: const <String, String>{},
    );
  }

  /// 损坏副本（**必须排进统一写队列**；清空时不得让副本落在「已清空」之后）。
  Future<bool> writeCorruptedCopy(Object? raw) async {
    if (_readState != 'corrupted') return false;
    final main = await rawStore.read(StorageKeys2.main);
    if (main.state != RawReadState.present) return false;
    if (!_sameRawValue(main.value, raw)) return false;
    return _copyCorruptedNow(raw);
  }

  /// 写损坏副本并回读校验。
  Future<bool> _copyCorruptedNow(Object? raw) async {
    final ok = await rawStore.write(
      StorageKeys2.corrupted,
      raw is String ? raw : jsonEncode(raw),
    );
    if (!ok) return false;
    final copy = await rawStore.read(StorageKeys2.corrupted);
    return copy.state == RawReadState.present && _sameRawValue(copy.value, raw);
  }

  /// 冷启动生成标识后可能已有另一引擎恢复了主库。只补仍缺失的标识。
  Future<bool> persistFreshDeviceId(String id) => queue.submit(
    () => RestoreBusinessStore(rawStore).guarded(false, () async {
      if (!canWrite ||
          (await rawStore.read(StorageKeys.clearUndo)).state !=
              RawReadState.absent) {
        return false;
      }
      final latest = await _loadNow();
      final db = latest.db;
      if (!latest.writable || db == null) return false;
      if (!latest.deviceIdFresh) return true;
      db['deviceId'] = id;
      if (!await rawStore.write(StorageKeys.main, jsonEncode(db))) return false;
      _readState = 'ok';
      await _writePrefs(db);
      return true;
    }),
  );

  /// 后台回执与扫描只合并本次改动的物品。事务内重新取盘上整库，
  /// 其余域及偏好影子均不写旧快照。物品内容或提醒状态已变时整次拒绝。
  Future<bool> commitBackgroundAlerts(
    Future<bool> Function() apply, {
    String? itemId,
  }) => queue.submit(
    () => RestoreBusinessStore(rawStore).guarded(false, () async {
      final db = getDB();
      if (!canWrite || db == null || db['items'] is! List) return false;
      if ((await rawStore.read(StorageKeys.clearUndo)).state !=
          RawReadState.absent) {
        return false;
      }
      final read = await rawStore.read(StorageKeys.main);
      if (read.state == RawReadState.ioError) return false;
      final original = decodeSnapshot(encodeSnapshot(db));
      final before = original['items'] as List<dynamic>;
      var written = false;
      try {
        if (!await apply()) return false;
        // 初装尚未写第一份主信封，盘上从未有过数据才可按内存初始化。
        if (read.state == RawReadState.absent) {
          if (_readState != 'empty') return false;
          written = await rawStore.write(StorageKeys.main, jsonEncode(db));
          if (written) _readState = 'ok';
          return written;
        }
        final value = read.value;
        final current = value is String ? jsonDecode(value) : value;
        if (current is! Map<String, dynamic> ||
            current['items'] is! List ||
            current['schemaVersion'] != migrator.currentSchemaVersion) {
          return false;
        }
        // 扫描根据装载时的阈值、通知与免打扰设置计算档位。设置变化后由新一轮重算。
        if (itemId == null &&
            (_validThreshold(current['threshold']) != db['threshold'] ||
                (current['notify'] ?? true) != db['notify'] ||
                (current['dnd'] == true) != db['dnd'])) {
          return false;
        }
        final items = (current['items'] as List<dynamic>).toList();
        final changed = db['items'] as List<dynamic>;
        if (changed.length != before.length) return false;
        var dirty = false;
        for (final (i, old) in before.indexed) {
          final target = itemId != null && old is Map && old['id'] == itemId;
          if (!target && sameRaw(old, changed[i])) continue;
          if (old is! Map || old['id'] == null) return false;
          final matches = items.indexed
              .where((pair) => pair.$2 is Map && pair.$2['id'] == old['id'])
              .toList();
          if (matches.length != 1 || !sameRaw(matches.single.$2, old)) {
            return false;
          }
          items[matches.single.$1] = changed[i];
          dirty = true;
        }
        written =
            !dirty ||
            await rawStore.write(
              StorageKeys.main,
              jsonEncode({...current, 'items': items}),
            );
        return written;
      } on Object {
        return false;
      } finally {
        if (!written) {
          // 恢复原对象，保留既有扫描/补偿路径持有的条目引用。
          final changed = db['items'];
          if (changed is List && changed.length == before.length) {
            for (final (i, old) in before.indexed) {
              final row = changed[i];
              if (row is Map && old is Map && !sameRaw(row, old)) {
                row
                  ..clear()
                  ..addAll(old);
              }
            }
          }
        }
      }
    }),
  );

  /// 落盘（主键 → 影子键）。
  ///
  /// ⚠️ **「已受理」不等于「已落盘」** —— 成功提示只能在成功分支给。
  /// ⚠️ **出队时以当前 `getDB()` 为真相源序列化**（排队期间调用方持有的旧引用可能已回滚）。
  Future<bool> save(
    Map<String, dynamic> db, {
    bool quiet = false,
    bool keepCorrupted = false,
    bool grantAnalytics = false,
  }) async {
    if (!canWrite) {
      // ⚠️ **照搬 JS**：`canWrite()` 为假 → 非静默写要弹失败提示（静默写不弹）。
      if (!quiet) showToast(failToastText);
      return false;
    }
    Future<bool> persist() async {
      if (!canWrite) return false;
      final dbNow = _restoring ? db : (getDB() ?? db);
      final payload = <String, dynamic>{
        ...dbNow,
        if (grantAnalytics) 'analytics': true,
      };
      _stripEntryMetadata(payload);
      final ok = await rawStore.write(StorageKeys2.main, jsonEncode(payload));
      if (!ok) {
        // ⚠️ quiet 失败**不弹 toast**，但**必须留痕**（原实现是 console.warn）。
        lastWarn = '保存失败: storageWriteFailed';
        // ⚠️ **非静默写失败 → 弹失败提示**（照搬 JS `save()` 的 fail 分支）。
        if (!quiet) showToast(failToastText);
        return false;
      }
      if (grantAnalytics) dbNow['analytics'] = true;
      // ── 主键落盘成功 → 影子键写入（顺序可保证）──
      // 恢复内仅联动 upsert 嵌套走 save，它不改变任何影子字段。
      // 主信封设置的必要影子写由整库编排独立检查和回滚。
      if (!_restoring) await _writePrefs();
      // ── 主键成功 → 按约定清理损坏副本（恢复路径豁免）──
      if (!keepCorrupted && !quiet) {
        await _cleanupCorruptedQuiet();
      }
      return true;
    }

    return queue.submit(
      () => _restoring
          ? persist()
          : RestoreBusinessStore(rawStore).guarded(false, persist),
    );
  }

  /// 清理损坏副本（**失败不撤销已成功的主保存**；下次成功保存重试）。
  Future<bool> _cleanupCorruptedQuiet() async {
    final ok = await rawStore.remove(StorageKeys2.corrupted);
    return ok;
  }

  /// 写影子键（**只在主键成功之后调用**）。
  ///
  /// ⚠️ **返回值 = 影子是否真的落盘**（D-B8-02：清空后**重写影子**要判成败
  ///   → 落盘与内存必须一致）。
  /// ⚠️ **批 10 S10-3（AD-014 · 跨重启面收口）**：影子键现**携带
  ///   `weightSettings`**（体重显示单位 / 身高 / 目标体重 / 目标日期 /
  ///   引导态 = 用户配置）→ 清空全部删掉主键与影子后，`_finishCleared`
  ///   重写的影子带着**保留的偏好** → 冷启动 `fresh` 分支才能读回，
  ///   「清空 → 未再写盘即重启」不再回落公斤 / 丢目标。
  ///   写入前**归一化**（与主信封 `:1229` 同源），坏值落默认，不携带垃圾。
  ///   ⚠️ 影子仍**不含数据**（items / weights / ledgerEntries 不进影子）。
  Future<bool> _writePrefs([Map<String, dynamic>? staged]) async {
    prefsWriteAttempts++;
    final db = staged ?? getDB() ?? <String, dynamic>{};
    return await rawStore.write(
      StorageKeys2.prefs,
      jsonEncode(<String, dynamic>{
        'analytics': db['analytics'] != false,
        'continuousMode': db['continuousMode'] != false,
        'notify': db['notify'] != false,
        'dnd': db['dnd'] == true,
        'threshold': db['threshold'],
        'everAdded': everAdded,
        'favHintOff': favHintOff,
        'deviceId': db['deviceId'],
        'weightSettings': weightNormSettings(db['weightSettings']),
      }),
    );
  }

  /// 影子键写入的**累计尝试次数**（**测试可观测**；D-B8-02 重试收口的探针：
  ///   「清空成功后恰好两次尝试（1 失败 + 1 重试）」只有重试路径能命中）。
  int prefsWriteAttempts = 0;

  /// 用户可见的写操作统一入口（**落盘失败就回滚，且绝不谎报成功**）。
  ///
  /// ⚠️ **回滚必须是快照式**；⚠️ **模块级计数单独快照**（不在库对象里）。
  ///
  /// ⚠️ **D-B7-02 · 变更作用域**：[changeScope] 声明这次写**动了哪些域**
  ///   → 读侧据此**只重算相关的域**（默认 `all` = 保守全刷；
  ///   模块级清空会传**自己那一个域** → 分域刷新）。
  Future<bool> commit(
    Object? Function() apply, {
    String? okMessage,
    StorageChangeScope changeScope = StorageChangeScope.all,
  }) async {
    if (!canWrite) {
      showToast(failToastText);
      return false;
    }
    final ok = await queue.submit<bool>(() async {
      if (!canWrite) {
        showToast(failToastText);
        return false;
      }
      if (_restoring) {
        // 联动写入只改暂存副本；整库编排负责回滚，不得改写全局库。
        // 兑现值可能是 Future，与下方普通写入同一口径：是就等它落定再判。
        var applied = apply();
        if (applied is Future) applied = await applied;
        return applied == true;
      }
      final snapshot = jsonEncode(getDB() ?? <String, dynamic>{});
      final everBefore = everAdded;
      final favBefore = favHintOff;
      Object? result;
      try {
        result = apply();
        // ⚠️ **兑现值被拒也要回滚**（照搬 JS：Promise 拒绝分支 → 快照回滚 + 失败提示）。
        if (result is Future) result = await result;
      } catch (_) {
        _rollback(snapshot, everBefore, favBefore);
        showToast(failToastText);
        return false;
      }
      // ⚠️ **apply 的兑现值决定成败**（照搬 JS：apply 返回 save() 的 Promise，
      //   其兑现值为假 → 视为失败 → 快照式回滚）。
      if (result != true) {
        // ⚠️ **兑现值为假 → 只回滚，不弹失败提示**（照搬 JS）：
        //   失败提示由 `save()` 自己按 quiet 决定（静默写不弹）→ 这里再弹 = 重复提示。
        _rollback(snapshot, everBefore, favBefore);
        return false;
      }
      if (okMessage != null && okMessage.isNotEmpty) {
        showToast(okMessage);
      }
      return true;
    });
    // ⚠️ **D-B7-02**：**写成功才发变更信号**（失败 / 回滚 → 不发 →
    //   读侧保持原值，不误刷成空态或失败态）。
    // 同一恢复任务内联动仓储可能多次 commit，留给恢复终态统一刷新。
    if (ok && !_restoring) changeSignal.emit(changeScope);
    return ok;
  }

  /// 最近一次成功提示（测试可观测；生产由界面消费）。
  String? lastToast;

  /// 最近一次失败提示（测试可观测）。
  String? lastFailToast;

  /// 最近一次失败留痕（quiet 路径；**不弹 toast 但必须有痕**）。
  String? lastWarn;

  /// 唯一的失败提示文案（照搬 JS `i18n.t("toast.saveFailed")`）。
  static const String failToastText = '保存失败，请重试';

  /// 已发出的提示（**按发出顺序**；`wx.showToast` 的可观察替身）。
  ///
  /// ⚠️ **为什么要有这条通道**：`lastToast` / `lastFailToast` 两个字段表达不了
  ///   「一次都没弹」与「弹了一次」的区别（值都是 null）→ 金样本要断言
  ///   **提示条数**与**第一条是不是成功提示**，必须有一份**有序**的提示流水。
  final List<String> toasts = <String>[];

  /// 弹一条提示（**唯一出口** → 计数与顺序可比）。
  void showToast(String message) {
    toasts.add(message);
    if (message == failToastText) {
      lastFailToast = message;
    } else {
      lastToast = message;
    }
  }

  /// 回滚（**快照式**，不是自减）。
  ///
  /// ⚠️ **只回滚，不弹提示**：提示由调用方决定（照搬 JS：兑现值为假 → 静默回滚；
  ///   抛异常 / 承诺被拒 → 回滚 + 失败提示）。
  void _rollback(String snapshot, int everBefore, bool favBefore) {
    final restored = jsonDecode(snapshot) as Map<String, dynamic>;
    storageTrace(
      'P1',
      'setDB@rollback id=${identityHashCode(restored)} weights=${_traceLen(restored['weights'])} ledgerEntries=${_traceLen(restored['ledgerEntries'])} items=${_traceLen(restored['items'])}',
    );
    setDB(restored);
    everAdded = everBefore;
    favHintOff = favBefore;
  }

  /// 清空全部业务数据、对话和归档，保留密钥与应用设置。
  ///
  /// ⚠️ **D-B4-01（批 5 · R3 串行化）**：清空会 **`setDB` 换库 + 重置
  ///   `readState`** → 原来**绕过写队列** → 与在途写交错 → 撕裂
  ///   （在途写把已删的主键又写回来 → 冷启动数据"复活"）。
  ///   现在**整个清空体排进既有同一条写队列**（`service.queue`）：
  ///   快照 → 删主键 → 删附属 → 换库 全在**一个队列任务**里完成 →
  ///   与 `commit` / `save` / `reloadFromDisk` / `exportBackup` **互斥**
  ///   （发起顺序 = 完成顺序）。**零新原语**（裁定 X5：不新建锁 / 不新建队列）。
  /// ⚠️ **gate 时序与语义原样保留**：`close(preparing)` 在**入队前**
  ///   （挡住新写入口：`canWrite` 恒假 → 新写被入口拒绝）；
  ///   队列排空（**在途写先完整落盘 / 回滚**）后才删键 + 换库。
  /// ⚠️ **失败语义不变**：删附属失败 → 已删槽位还原 + `recoveryRequired`；
  ///   快照读失败 / 删主键失败 → `gate.open()` + 如实报失败。
  ///
  /// 【D-221 · 持久 undo journal（批 7；逐条移植 `storage.js` 的 `clearAll`）】
  ///   ① **入口先读 journal 键** → prior 存在 → `recoverNow()`
  ///      （**恢复优先于一切用户操作**；恢复是**消费** journal，不重复弹确认）；
  ///   ② 按 [clearSlots] 的顺序对固定槽与归档正文取快照，逐槽核对键名。
  ///   ③ journal = `{version:10, kind:"clearAllUndo", operationId, createdAt, entries}`
  ///      —— **不可变完整**；序列化往返校验失败 → `snapshotUnsupported`；
  ///   ④ **写 journal → 读回验证**：读回 ABSENT → `journalWriteFailed`；
  ///      读回不一致 → pending `recoveryRequired/journalVerifyFailed`；
  ///      写失败 → 按 journal 回滚；
  ///   ⑤ **先删主键后删附属**；任一失败 → 按 journal **回滚**；
  ///   ⑥ **删 journal = 提交**；journal 删除 IO_ERROR → pending
  ///      `outcomeUnknown/commitUnconfirmed`；journal 仍在 → 按 journal 回滚。
  ///
  /// ⚠️ **全程保持批 5 的队列纪律**：整个协议在**同一个队列临界体**里；
  ///   临界体内**不排队**（只做原始 IO 与 `setDB`）→ **不死锁**（纪律 ⑤）。
  Future<StorageClearResult> clearAll({
    Future<StorageClearResult> Function(Future<StorageClearResult> Function())?
    withHistoryLock,
  }) async {
    if (!gate.isOpen) {
      return StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'busy',
        reason: gate.reason,
      );
    }
    // ⚠️ **gate.close 在入队前**（挡住新写入口）。
    await gate.close(MaintenancePhase.preparing);
    // ⚠️ **临界段排进既有写队列**（发起顺序 = 完成顺序 → 在途写先落盘）。
    final result = await queue.submit<StorageClearResult>(() async {
      var entered = false;
      try {
        Future<StorageClearResult> run() =>
            rawStore.transaction<StorageClearResult>(() async {
              entered = true;
              // 入队前可能尚在恢复，出队时若仍有未提交快照，禁止开始清空协议。
              if (_snapshotPending ||
                  (await rawStore.read(RestoreSnapshot.key)).state !=
                      RawReadState.absent) {
                _blockPendingSnapshot();
                return _pending(
                  'recoveryRequired',
                  'snapshotPending',
                  <String>[],
                );
              }
              final old = await referencedChatImages(rawStore);
              final cleared = await _clearAllInQueue();
              if (cleared.ok) await removeUnusedChatImages(rawStore, old);
              return cleared;
            });
        return await (withHistoryLock == null ? run() : withHistoryLock(run));
      } on Object {
        if (!entered) {
          // 未获锁，清空协议尚未开始；不把暂时繁忙变成永久维护态。
          gate.open();
          return const StorageClearResult(
            ok: false,
            mainDeleted: false,
            status: 'busy',
            reason: 'transactionUnavailable',
          );
        }
        // 已进入协议的异常不能保证没有写入；保留 journal 交给启动恢复。
        gate.setPhase(MaintenancePhase.recoveryRequired);
        return _pending('recoveryRequired', 'clearInterrupted', <String>[]);
      }
    });
    // ⚠️ **D-B7-02**：清空全部 = **四个域全变** → 发全域信号
    //   （**成功才发**；失败 / 待恢复 → 不发 → 读侧保持原值）。
    if (result.ok) {
      _replacementGeneration++;
      changeSignal.emit(StorageChangeScope.all);
    }
    return result;
  }

  /// 清空全部的**队列临界体**（D-B4-01 + D-221 协议整体）。
  ///
  /// ⚠️ **必须整段在同一个队列任务里**：快照 → 写 journal → 删键 → 删 journal
  ///   → 换库，中间**不能让在途写插进来**（否则主键删完又被写回来 → 数据"复活"）。
  /// ⚠️ **临界体内不再排新任务**（队列纪律 ⑤）：本段只做原始 IO 与
  ///   `setDB`（都不排队）→ **不死锁**。
  /// 对话和记忆各自跨多个文件，通过恢复快照保证中断后可以整体回滚。
  Future<bool> clearPersonalData({
    required bool conversations,
    String? retainExperience,
    ExperienceDeletion? experienceDecision,
    Future<bool> Function(Future<bool> Function())? withHistoryLock,
  }) async {
    if (!gate.isOpen) return false;
    await gate.close(MaintenancePhase.preparing);
    final cleared = await queue.submit<bool>(() async {
      try {
        Future<bool> run() => rawStore.transaction(() async {
          if ((await rawStore.read(StorageKeys.clearUndo)).state !=
              RawReadState.absent) {
            return false;
          }
          final old = conversations
              ? await referencedChatImages(rawStore)
              : null;
          final archives = conversations
              ? await _archiveSlots()
              : <ClearSlot>[];
          final targets = conversations
              ? {
                  StorageKeys.chat,
                  StorageKeys.chatArchiveIndex,
                  for (final slot in archives) slot.key,
                }
              : {
                  StorageKeys.personalMemory,
                  StorageKeys.preferences,
                  StorageKeys.weeklySummaries,
                };
          final writeSet = {
            ...targets,
            OutreachState.key,
            OutreachState.cluesKey,
            'cc.proactive.inbox.v1',
            StorageKeys.personalMemory,
          };
          final snapshot = await RestoreSnapshot.snapshot(
            rawStore,
            targets: writeSet,
            archiveIds: archives.map((s) => s.slot.substring(8)),
          );
          try {
            await OutreachState.eraseSources(
              rawStore,
              memoryOnly: !conversations,
              retain: retainExperience,
              decision: experienceDecision,
            );
            for (final key in targets) {
              if (await _removeForClear(key) != RawReadState.absent) {
                throw StateError('deleteFailed');
              }
            }
            final state = await snapshot.discard();
            if (state == RawReadState.absent) {
              await removeUnusedChatImages(rawStore, old);
              return true;
            }
            if (state == RawReadState.ioError) {
              _blockPendingSnapshot();
              return false;
            }
          } on Object {
            // 下方统一回滚。
          }
          if (!await snapshot.rollback(writeSet) ||
              await snapshot.discard() != RawReadState.absent) {
            _blockPendingSnapshot();
          }
          return false;
        });
        return await (withHistoryLock == null ? run() : withHistoryLock(run));
      } on RestoreSnapshotException catch (error) {
        if (error.reason == 'snapshotPending' ||
            error.reason == 'snapshotCleanupFailed') {
          _blockPendingSnapshot();
        }
        return false;
      } on Object {
        return false;
      } finally {
        if (gate.phase == MaintenancePhase.preparing) gate.open();
      }
    });
    if (cleared) changeSignal.emit(StorageChangeScope.all);
    return cleared;
  }

  Future<List<ClearSlot>> _archiveSlots() async {
    final prefix = StorageKeys.chatArchiveKey('');
    final store = rawStore;
    final keys = switch (store) {
      FileRawStore() => store.listKeys(),
      MemoryRawStore() => store.disk.keys,
      _ => const <String>[],
    };
    final ids = <String>{
      for (final key in keys)
        if (key.startsWith(prefix)) key.substring(prefix.length),
    };
    final index = await store.read(StorageKeys.chatArchiveIndex);
    if (index.state == RawReadState.ioError) throw const FormatException();
    if (index.state == RawReadState.present) {
      final value = index.value;
      final rows = parseChatArchiveIndex(
        value is String ? jsonDecode(value) : value,
      );
      if (rows == null) throw const FormatException();
      ids.addAll(rows.keys);
    }
    if (!ids.every(isChatArchiveId)) throw const FormatException();
    return [
      for (final id in ids)
        ClearSlot('archive:$id', StorageKeys.chatArchiveKey(id)),
    ];
  }

  List<ClearSlot> _pendingClearSlots = clearSlots;

  Future<StorageClearResult> _clearAllInQueue() async {
    // ── ① 入口先读 journal 键 → prior 存在 → 先恢复 ───────────────────
    // ⚠️ **JS 口径**：`prior.state !== ABSENT`（**含 IO_ERROR**）→ 一律走
    //   `recoverNow()` —— 由**重读**判定到底有没有 journal（读不出来不猜）。
    //   → 与 JS 逐字一致（批 7 · F11 补用例时发现的口径差）：
    //     · prior = IO_ERROR → `_recoverNow()` 重读 →
    //       仍读不出来 → `journalReadFailed`（`_unresolved=='commit'` 时为
    //       `outcomeUnknown`）；重读=ABSENT 且未决=commit → `clearUnconfirmed`。
    final prior = await rawStore.read(StorageKeys.clearUndo);
    if (prior.state != RawReadState.absent) {
      // ⚠️ **恢复优先于一切用户操作**（本次「清空」请求被 journal 消费掉）。
      return _recoverNow();
    }

    // ── ② 快照全部槽位（批 9 · 7 槽；**只删主键成功后才删附属**）──────────
    try {
      _pendingClearSlots = [...clearSlots, ...await _archiveSlots()];
    } on Object {
      gate.open();
      return const StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'snapshotReadFailed',
        failures: ['chatArchives'],
      );
    }
    final entries = <Map<String, dynamic>>[];
    for (final target in _pendingClearSlots) {
      final read = await rawStore.read(target.key);
      if (read.state == RawReadState.ioError) {
        gate.open();
        return StorageClearResult(
          ok: false,
          mainDeleted: false,
          status: 'failed',
          reason: 'snapshotReadFailed',
          failures: <String>[target.slot],
        );
      }
      entries.add(
        read.state == RawReadState.present
            ? <String, dynamic>{
                'slot': target.slot,
                'present': true,
                'value': read.value,
              }
            : <String, dynamic>{'slot': target.slot, 'present': false},
      );
    }

    // ── ③ 构造 journal（不可变完整）+ 序列化往返校验 ───────────────────
    final journal = _buildClearJournal(entries);
    final String serialized;
    try {
      serialized = jsonEncode(journal);
      if (decodeClearJournal(journal) == null) {
        throw const FormatException('journal 往返校验不通过');
      }
      if (!sameRaw(jsonDecode(serialized), journal)) {
        throw const FormatException('journal 序列化后内容不一致');
      }
    } on Object {
      gate.open();
      return const StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'snapshotUnsupported',
      );
    }

    // ── ④ 写 journal → 读回验证 ────────────────────────────────────────
    _rememberClearJournal(journal);
    _unresolved = 'prepare';
    gate.setPhase(MaintenancePhase.preparing);
    final written = await rawStore.write(StorageKeys.clearUndo, serialized);
    final verified = await rawStore.read(StorageKeys.clearUndo);
    if (verified.state == RawReadState.absent) {
      // 写没落盘 → **如实报失败**（磁盘原样保留）。
      _unresolved = '';
      gate.open();
      return const StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'journalWriteFailed',
        failures: <String>['journal'],
      );
    }
    if (verified.state != RawReadState.present ||
        !sameRaw(verified.value, serialized)) {
      // 读回不一致 → **待恢复**（不猜、不继续删）。
      gate.setPhase(MaintenancePhase.recoveryRequired);
      return _pending('recoveryRequired', 'journalVerifyFailed', <String>[
        'journal',
      ]);
    }
    if (!written) {
      // 写失败（但读回看着对）→ **按 journal 回滚**（JS 同款分支）。
      return _restoreClearJournal(journal, 'journalWriteFailed', <String>[
        'journal',
      ]);
    }

    // ── ⑤ 先删主键 → 再删附属（任一失败 → 按 journal 回滚）──────────────
    gate.setPhase(MaintenancePhase.deleting);
    for (final target in _pendingClearSlots) {
      final state = await _removeForClear(target.key);
      if (state != RawReadState.absent) {
        // ⚠️ **failures 记的是键名**（照搬 JS 的 `restoreJournal(..., [target.key])`）；
        //   快照读失败才记**槽位名**（JS：`[target.slot]`）。
        return _restoreClearJournal(journal, 'deleteFailed', <String>[
          target.key,
        ]);
      }
    }

    // ── ⑥ 删 journal = 提交 ─────────────────────────────────────────────
    gate.setPhase(MaintenancePhase.committing);
    _unresolved = 'commit';
    final removed = await _removeForClear(StorageKeys.clearUndo);
    if (removed == RawReadState.ioError) {
      // 提交结果**不可确认** → pending（**不谎报清空成功**）。
      gate.setPhase(MaintenancePhase.outcomeUnknown);
      return _pending('outcomeUnknown', 'commitUnconfirmed', <String>[
        'journal',
      ]);
    }
    if (removed == RawReadState.present) {
      // journal 还在 → **按 journal 回滚**（清空没提交 → 还原数据）。
      return _restoreClearJournal(journal, 'journalDeleteFailed', <String>[
        'journal',
      ]);
    }
    return await _finishCleared();
  }

  /// 构造 journal（**不可变完整**；照搬 JS 的 journal 结构）。
  ///
  /// 新清空写 v10，兼容 v1 至 v9。
  Map<String, dynamic> _buildClearJournal(List<Map<String, dynamic>> entries) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return <String, dynamic>{
      'version': kClearJournalVersion,
      'kind': 'clearAllUndo',
      'operationId': 'clear-$now-${_journalNonce()}',
      'createdAt': now,
      'entries': entries,
    };
  }

  /// journal 的随机后缀（**`Random.secure`**；批 7 · F10）。
  ///
  /// ⚠️ **为什么不用时钟派生**（旧实现）：`microsecondsSinceEpoch ^ identityHashCode`
  ///   是**可预测**的（进程启动时刻 + 对象地址）→ journal 的 `operationId`
  ///   不具备唯一性保证（同毫秒同地址可能撞）。
  ///   → 改用 **`Random.secure()`**（内核熵源）→ 跨进程不撞、不可预测。
  ///   ⚠️ 形状仍照搬 JS（十六进制串）；JS 的 `Math.random()` 非密码学安全，
  ///   Android 侧**加严**不构成口径冲突（该字段不参与任何逐值对照）。
  String _journalNonce() {
    return _secureRandom.nextInt(1 << 32).toRadixString(16);
  }

  /// 强随机源（**进程级单例**；只在生成 `operationId` 时用）。
  static final Random _secureRandom = Random.secure();

  /// 解码并校验 journal（不合格一律 null；兼容 v1/v2/v3/v4/v5/v6/v7/v8）。
  ///
  /// ⚠️ **不合格 = 不许猜**：宁可报「journal 无效」也不按半份快照还原。
  /// v1（五槽）、v2（七槽）、v3（八槽）、v4（九槽）、v5（十一槽）、v6（十二槽）、
  /// v7（十三槽）、v8（十四槽）、v9（十五槽）与 v10（十六槽加归档正文）均合法；
  /// entries 长度、槽位名及顺序必须与各自版本的槽位表逐一对齐。
  static Map<String, dynamic>? decodeClearJournal(Object? raw) {
    Object? journal;
    try {
      journal = raw is String ? jsonDecode(raw) : raw;
    } on Object {
      return null;
    }
    if (journal is! Map) return null;
    final version = journal['version'];
    if (version is! int) return null;
    final slotNames = switch (version) {
      kClearJournalLegacyVersion => kClearJournalLegacySlotNames,
      2 => kClearJournalV2SlotNames,
      3 => kClearJournalV3SlotNames,
      4 => kClearJournalV4SlotNames,
      5 => kClearJournalV5SlotNames,
      6 => kClearJournalV6SlotNames,
      7 => kClearJournalV7SlotNames,
      8 => kClearJournalV8SlotNames,
      9 => kClearJournalV9SlotNames,
      kClearJournalVersion => clearSlots.map((s) => s.slot).toList(),
      _ => null,
    };
    if (slotNames == null) return null;
    if (journal['kind'] != 'clearAllUndo') return null;
    final operationId = journal['operationId'];
    if (operationId is! String || operationId.isEmpty) return null;
    final createdAt = journal['createdAt'];
    if (createdAt is! num || !createdAt.isFinite) return null;
    final entries = journal['entries'];
    if (entries is! List) return null;
    if (version == kClearJournalVersion) {
      final seen = <String>{};
      for (final entry in entries.skip(clearSlots.length)) {
        if (entry is! Map || entry['slot'] is! String) return null;
        final slot = entry['slot'] as String;
        if (!_isArchiveSlot(slot) || !seen.add(slot)) return null;
        slotNames.add(slot);
      }
    }
    if (entries.length != slotNames.length) return null;
    for (var i = 0; i < slotNames.length; i++) {
      final entry = entries[i];
      if (entry is! Map) return null;
      if (entry['slot'] != slotNames[i]) return null;
      final present = entry['present'];
      if (present is! bool) return null;
      // ⚠️ **`value` 的存在性必须与 `present` 一致**（JS 同款：缺 value 即不合格）。
      if (entry.containsKey('value') != present) return null;
    }
    // ⚠️ **往返一致**：序列化不得改变内容（JS 的 `sameRaw(journal, JSON.parse(...))`）。
    try {
      if (!sameRaw(jsonDecode(jsonEncode(journal)), journal)) return null;
    } on Object {
      return null;
    }
    return Map<String, dynamic>.from(journal);
  }

  /// journal 的 `slot` 名 → **当前槽位表的键**（不认识 → null，不猜）。
  static bool _isArchiveSlot(String slot) =>
      slot.startsWith('archive:') &&
      isChatArchiveId(slot.substring('archive:'.length));

  static String? _clearSlotKeyByName(String slot) {
    if (slot == 'aiKey') return StorageKeys.aiKey;
    if (_isArchiveSlot(slot)) {
      return StorageKeys.chatArchiveKey(slot.substring(8));
    }
    for (final target in clearSlots) {
      if (target.slot == slot) return target.key;
    }
    return null;
  }

  /// 记住 journal 里的**已确认读视图**（照搬 JS 的 `rememberJournal`）。
  ///
  /// ⚠️ **批 9**：按 journal **自身的 entries** 逐条登记（v1 journal 只登记它的
  ///   5 个槽；v2 登记 7 个）→ 槽位表扩槽不影响在途 journal 的视图登记。
  void _rememberClearJournal(Map<String, dynamic> journal) {
    final entries = journal['entries'];
    if (entries is! List) return;
    for (final entryValue in entries) {
      if (entryValue is! Map) continue;
      final slot = entryValue['slot'];
      if (slot is! String) continue;
      final key = _clearSlotKeyByName(slot);
      if (key == null) continue;
      final present = entryValue['present'] == true;
      gate.remember(
        key,
        present
            ? <String, Object?>{'state': 'present', 'raw': entryValue['value']}
            : <String, Object?>{'state': 'absent'},
      );
    }
  }

  /// 读回值是否与 journal 条目**一致**（照搬 JS 的 `matchesEntry`）。
  static bool _matchesClearEntry(RawRead read, Map<String, dynamic> entry) {
    if (entry['present'] == true) {
      return read.state == RawReadState.present &&
          sameRaw(read.value, entry['value']);
    }
    return read.state == RawReadState.absent;
  }

  /// 删一个键并回报**三态**（照搬 JS 的 `removeForClear`）。
  Future<RawReadState> _removeForClear(String key) async {
    final state = await rawStore.removeState(key);
    if (state != RawReadState.absent) {
      storageTrace('P1', 'removeForClear key=$key state=${state.name}');
    }
    return state;
  }

  /// 按 journal **回滚**（照搬 JS 的 `restoreJournal`）。
  Future<StorageClearResult> _restoreClearJournal(
    Map<String, dynamic> journal,
    String reason,
    List<String> failures,
  ) async {
    gate.setPhase(MaintenancePhase.rollingBack);
    _rememberClearJournal(journal);
    _unresolved = 'rollback';
    final entries = journal['entries'];
    if (entries is! List) {
      gate.setPhase(MaintenancePhase.recoveryRequired);
      return _pending('recoveryRequired', 'restoreFailed', <String>['journal']);
    }
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      if (entry is! Map) {
        gate.setPhase(MaintenancePhase.recoveryRequired);
        return _pending('recoveryRequired', 'restoreFailed', <String>[
          'entries[$i]',
        ]);
      }
      // ⚠️ **批 9**：按 journal **自身的 entries** 逐条还原（v1 = 5 槽、v2 = 7 槽
      //   都按它自己的槽位名单还原）→ 槽位表扩槽不打断在途 journal 的恢复。
      final slot = entry['slot'];
      final key = slot is String ? _clearSlotKeyByName(slot) : null;
      if (key == null) {
        gate.setPhase(MaintenancePhase.recoveryRequired);
        return _pending('recoveryRequired', 'restoreFailed', <String>[
          'entries[$i]',
        ]);
      }
      var read = await rawStore.read(key);
      if (!_matchesClearEntry(read, Map<String, dynamic>.from(entry))) {
        // ⚠️ **「报失败的写」也可能真落盘了** → 只由**读回**决定等价性。
        if (entry['present'] == true) {
          await rawStore.write(key, entry['value'] as Object);
        } else {
          await _removeForClear(key);
        }
        read = await rawStore.read(key);
      }
      if (!_matchesClearEntry(read, Map<String, dynamic>.from(entry))) {
        gate.setPhase(MaintenancePhase.recoveryRequired);
        return _pending('recoveryRequired', 'restoreFailed', <String>[
          entry['slot'] as String,
        ]);
      }
    }
    // 槽位都还原了 → **journal 也必须删掉**（否则下次启动又来一次还原）。
    final removed = await _removeForClear(StorageKeys.clearUndo);
    if (removed != RawReadState.absent) {
      gate.setPhase(MaintenancePhase.recoveryRequired);
      return _pending('recoveryRequired', 'journalCleanupFailed', <String>[
        'journal',
      ]);
    }
    return _finishRestored(reason, failures);
  }

  /// **立刻恢复**未完成的清空（照搬 JS 的 `recoverNow`）。
  Future<StorageClearResult> _recoverNow() async {
    final log = await rawStore.read(StorageKeys.clearUndo);
    if (log.state == RawReadState.ioError) {
      final status = _unresolved == 'commit'
          ? 'outcomeUnknown'
          : 'recoveryRequired';
      gate.setPhase(
        _unresolved == 'commit'
            ? MaintenancePhase.outcomeUnknown
            : MaintenancePhase.recoveryRequired,
      );
      return _pending(status, 'journalReadFailed', <String>['journal']);
    }
    if (log.state == RawReadState.present) {
      final journal = decodeClearJournal(log.value);
      if (journal == null) {
        gate.setPhase(MaintenancePhase.recoveryRequired);
        return _pending('recoveryRequired', 'journalInvalid', <String>[
          'journal',
        ]);
      }
      return _restoreClearJournal(journal, '', <String>[]);
    }
    if (_unresolved == 'commit') {
      // 提交结果未知 → **逐槽核实**（只有槽位都真的没了才算清空完成）。
      for (final target in _pendingClearSlots) {
        final read = await rawStore.read(target.key);
        if (read.state != RawReadState.absent) {
          gate.setPhase(MaintenancePhase.outcomeUnknown);
          return _pending('outcomeUnknown', 'clearUnconfirmed', <String>[
            target.slot,
          ]);
        }
      }
      return await _finishCleared();
    }
    if (_unresolved == 'rollback') {
      return _finishRestored('', <String>[]);
    }
    _unresolved = '';
    gate.open();
    return const StorageClearResult(
      ok: false,
      mainDeleted: false,
      status: 'failed',
      reason: 'noPendingClear',
    );
  }

  /// 最近一次**启动恢复**的结果（**如实上报**；null = 没有待恢复的清空）。
  StorageClearResult? lastRecovery;

  /// 还原完成（照搬 JS 的 `finishRestored`）：**重读盘** → 恢复读资格 → 开放 gate。
  Future<StorageClearResult> _finishRestored(
    String reason,
    List<String> failures,
  ) async {
    // ⚠️ **重读盘**（真实读回，不靠内存猜）→ 读资格按真实盘面刷新。
    final res = await _loadNow();
    _restoredReadState = res;
    if (res.state != 'ok' && res.state != 'empty') {
      gate.setPhase(MaintenancePhase.recoveryRequired);
      return _pending('recoveryRequired', 'restoreReadFailed', <String>[
        'main',
        'prefs',
      ]);
    }
    _unresolved = '';
    gate.open();
    return StorageClearResult(
      ok: false,
      mainDeleted: false,
      status: 'failed',
      reason: reason.isEmpty ? 'restored' : reason,
      failures: failures,
    );
  }

  /// 清空完成（照搬 JS 的 `finishCleared`）：换库 + 归零临时态 + 开放 gate。
  ///
  /// ⚠️ **D-B8-02（AD-014 · Android 有意语义 · 与 JS 不同）**：
  ///   JS 的 `finishCleared` 把偏好**重置为默认值**；Android **保留用户偏好**
  ///   （清数据 ≠ 恢复出厂）。槽位表里**含 `prefs` 影子** → 清空会把它删掉
  ///   → **必须在这里把保留的偏好重写回影子**（同一写队列临界体内）→
  ///   否则冷启动走 `fresh` 分支 → 偏好回落默认（阈值 30→7、deviceId 重生）。
  Future<StorageClearResult> _finishCleared() async {
    await OutreachState.invalidateDeviceData(rawStore);
    todoStore._revisedAlarms.clear();
    // 重置库（**items 归零，默认分类保留** → 清空后应用仍可用）。
    final db = getDB() ?? coreDefaults();
    final cleared = <String, dynamic>{
      'schemaVersion': 5,
      'threshold': db['threshold'] ?? 7,
      'notify': db['notify'] ?? true,
      'dnd': db['dnd'] ?? false,
      'analytics': db['analytics'] ?? true,
      'continuousMode': db['continuousMode'] ?? true,
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
      'deviceId': db['deviceId'] ?? _newDeviceId(),
      'categories': coreDefaultCategories
          .map((Map<String, dynamic> c) => Map<String, dynamic>.from(c))
          .toList(),
      'items': <dynamic>[],
      'weights': <dynamic>[],
      // ⚠️ **批 10 S10-3 · C06-2（AD-014 · 保留用户偏好）**：体重**显示单位 /
      //   身高 / 目标体重 / 目标日期**是用户配置而非业务数据 → 跨清空**原样
      //   保留**（不再重置为默认）。旧口径一律 `weightNormSettings(null)`
      //   （对照 :1274 fresh 分支）→ 用户设了「斤 + 目标体重」后清空全部会
      //   悄悄回到公斤并丢目标。`weightNormSettings` 对 null 落默认 →
      //   无旧库（getDB() 为 null，走 coreDefaults）时行为不变。
      //   ⚠️ 体重**记录**（weights）照清——保留的是「偏好」，不是「数据」。
      'weightSettings': weightNormSettings(db['weightSettings']),
      'ledgerEntries': <dynamic>[],
    };
    storageTrace(
      'P1',
      'setDB@clearAll id=${identityHashCode(cleared)} weights=${_traceLen(cleared['weights'])} ledgerEntries=${_traceLen(cleared['ledgerEntries'])} items=${_traceLen(cleared['items'])}',
    );
    setDB(cleared);
    everAdded = 0;
    favHintOff = false;
    _readState = 'empty';
    _moduleErrors = <String, String>{};
    for (final target in _pendingClearSlots) {
      gate.remember(target.key, <String, Object?>{'state': 'absent'});
    }
    // ⚠️ **D-B8-02（AD-014 · 跨重启面 · 批 9 S1 收口）**：槽位表里**含 `prefs`
    //   影子** → 清空把它删了；**不重写**的话冷启动 `_loadNow` 走 `fresh` 分支
    //   （main 与 prefs **均 absent**）→ 偏好**回落默认**
    //   （阈值 30→7、deviceId 重生）→ 违反 AD-014「清空全部保留用户偏好」。
    //   → 在**同一写队列临界体内**把**保留的偏好**（+ 已清零的临时态
    //     `everAdded=0` / `favHintOff=false`）**重写回影子**
    //     → **落盘与内存一致**（`getDB()` = 刚 `setDB` 的 cleared 库）。
    //   ⚠️ **重试一次（批 9 收口）**：第一次写失败（磁盘瞬时压力 / 竞态窗口）→
    //     **同一临界体内立刻重试一次**，把「一次失败就丢偏好」的窗口收窄；
    //     两次都失败 → **不谎报清空失败**（数据确实清掉了）→ 只**留痕**
    //     （残余限制：重载会回落默认，已登记 P3；下次成功保存会补写影子）。
    //   ⚠️ **不改槽位协议**：`clearSlots` 仍删影子（数据确实清掉）；
    //     这里只是**把「按 AD-014 保留的那部分」重新落盘**。
    var prefsWritten = await _writePrefs();
    if (!prefsWritten) {
      prefsWritten = await _writePrefs();
    }
    if (prefsWritten) {
      // 已确认读视图：影子键**又在了**（不再是 absent）。
      final read = await rawStore.read(StorageKeys2.prefs);
      gate.remember(
        StorageKeys2.prefs,
        read.state == RawReadState.present
            ? <String, Object?>{'state': 'present', 'raw': read.value}
            : <String, Object?>{'state': 'absent'},
      );
    } else {
      // ⚠️ **不谎报清空失败**（数据确实清掉了）→ 只**留痕**
      //   （沿用 `save()` 的失败留痕口径；下次成功保存会把影子补写回去）。
      lastWarn = '保存失败: storageWriteFailed';
    }
    _unresolved = '';
    // ⚠️ 旧键名残留清理（best-effort；失败不改变清空结论）。
    gate.open();
    return const StorageClearResult(
      ok: true,
      mainDeleted: true,
      status: 'cleared',
      reason: '',
    );
  }

  /// 待恢复结果（**如实上报**；不谎报清空完成）。
  StorageClearResult _pending(
    String status,
    String reason,
    List<String> failures,
  ) {
    return StorageClearResult(
      ok: false,
      mainDeleted: false,
      status: status,
      reason: reason,
      failures: failures,
      recoveryRequired: true,
    );
  }

  /// 未完成清空的**未决标记**（`''` / `prepare` / `commit` / `rollback`）。
  String _unresolved = '';

  /// 还原后重读盘的读状态（供 [load] 直接复用；避免二次读盘）。
  StorageReadState? _restoredReadState;

  /// 仅在导出队列内调用。只有索引缺席代表没有归档，索引引用的原件缺席是错误。
  Future<({Map<String, dynamic> envelope, ChatArchiveTruncation truncation})?>
  _readChatArchivesForBackup() async {
    Object? decode(Object? value) =>
        value is String ? jsonDecode(value) : value;
    try {
      final raw = await rawStore.read(StorageKeys.chatArchiveIndex);
      if (raw.state == RawReadState.ioError) return null;
      final index = raw.state == RawReadState.absent
          ? const <String, dynamic>{
              'version': kChatArchiveBackupVersion,
              'sessions': <dynamic>[],
            }
          : decode(raw.value);
      return await buildChatArchivesBackup(index, (id) async {
        final file = await rawStore.read(StorageKeys.chatArchiveKey(id));
        return file.state == RawReadState.present ? decode(file.value) : null;
      });
    } on Object {
      return null;
    }
  }

  /// 导出 **24 键**备份（**任一新域读失败 → 整体导出失败**）。
  ///
  /// PA-3A 追加 `crossDomainLinks` 和 `chat.archives`。归档与当前会话分别封顶，
  /// 联动记录不套用对话截断规则。
  ///
  /// ⚠️ **P1-C（PA-2B）**：21 键 → **22 键**（+ `scheduledTasks`；定时任务
  ///   独立键）。读失败 / 损坏 / 版本不认识 → **整体导出失败**
  ///   （`scheduledTasksReadFailed`，不以空数组冒充）。**本批只做导出侧**：
  ///   恢复编排归 PA-3A（逐键写链消费 `ScheduledTaskStore.exportEnvelope`
  ///   的同一形状）；清空槽与 journal 已由步骤 4 接入。
  /// ⚠️ **P1-3**：20 键 → **21 键**（+ `ledgerBudget`）；预算 / 订阅读失败 →
  ///   **整体导出失败**（AUX-AC-23 同口径，不以空数组冒充）。
  /// ⚠️ **P1-4**：19 键 → **20 键**（+ `sleep`）；睡眠读失败 → **整体导出失败**
  ///   （AUX-AC-23 同口径，不以空数组冒充）。
  /// ⚠️ **批 9（§2.6 / AUX-AC-23）**：12 键 → **14 键**（+ `notes` + `habits`）；
  ///   notes / habits 任一读取失败 → **整体导出失败**（不以空数组冒充）。
  /// ⚠️ **P0-5**：14 键 + 个人记忆 + 对话历史 + 日程 + 偏好 + 周摘要 + 睡眠 = 20 键。对话信封经
  ///   `sanitizeChatBackupEnvelope` 清洗 + 封顶（去图片数据、去密钥、
  ///   最多 500 条 / 512 KiB，见 `chat_backup.dart`）；读不出来 / 损坏 /
  ///   部分损坏 → **整体导出失败**（`chatReadFailed`，不拿残缺历史冒充
  ///   完整备份）；盘上无对话键 → 合法空信封（不是缺键）。
  /// ⚠️ **D-B4-01（批 5 · R3 串行化）**：`_loadNow` 会 **`setDB` 换库 +
  ///   重置 `readState`** → 原来**直调 `_loadNow`（绕过写队列）** → 与在途写
  ///   交错 → 撕裂（导出的内容与刚落盘的内容对不上）。
  ///   现在**整个导出体排进既有同一条写队列**（`service.queue`）：
  ///   重读盘 + 换库 + 取快照都在**一个临界区**内完成 → 与 `commit` /
  ///   `save` / `reloadFromDisk` / `clearAll` **互斥**（发起顺序 = 完成顺序）。
  ///   **零新原语**（裁定 X5：不新建锁 / 不新建队列）。
  /// ⚠️ **失败语义**：重读仍坏 → 保留旧内存态并如实报失败（`mainReadFailed`）；
  ///   todo / notes / habits 读失败 → 整体导出失败（各自 `*ReadFailed`）。
  Future<StorageBackupResult> exportBackup([int? now]) =>
      _export(now, rescue: false);

  /// 只用于手动确认后的救援导出。自动轮换始终要求图片齐全。
  Future<StorageBackupResult> exportRescueBackup() =>
      _export(null, rescue: true);

  Future<StorageBackupResult> _export(int? now, {required bool rescue}) async {
    if (!gate.isOpen) {
      return StorageBackupResult(ok: false, reason: gate.reason);
    }
    // ⚠️ **临界体内不再排新任务**（队列纪律 ⑤）：本段只调 `_loadNow` 与
    //   各 Store 的 `loadState()`（**都不排队**）→ **不死锁**。
    Future<StorageBackupResult> exportInTransaction() async {
      final main = await _loadNow();
      if (!gate.isOpen) {
        return StorageBackupResult(ok: false, reason: gate.reason);
      }
      final db = main.db;
      if (!canWrite || db == null) {
        return const StorageBackupResult(ok: false, reason: 'mainReadFailed');
      }
      final todoRes = await todoStore.loadState();
      if (TodoStore.isReadError(todoRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'todoReadFailed',
          todoState: todoRes.state,
        );
      }
      // ⚠️ **批 9 · 14 键**：笔记 / 习惯读失败 → **整体导出失败**（AUX-AC-23）。
      final notesRes = await notesStore.loadState();
      if (NotesStore.isReadError(notesRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'notesReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
        );
      }
      final habitsRes = await habitsStore.loadState();
      if (HabitsStore.isReadError(habitsRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'habitsReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
          habitsState: habitsRes.state,
        );
      }
      // ⚠️ **P1-1 · 17 键**：日程读失败 → **整体导出失败**（与 notes/habits 同口径）。
      final scheduleRes = await scheduleStore.loadState();
      if (ScheduleStore.isReadError(scheduleRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'scheduleReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
          habitsState: habitsRes.state,
          scheduleState: scheduleRes.state,
        );
      }
      // ⚠️ **P1-4 · 20 键**：睡眠读失败 → **整体导出失败**（与 notes/habits 同口径）。
      final sleepRes = await sleepStore.loadState();
      if (SleepStore.isReadError(sleepRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'sleepReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
          habitsState: habitsRes.state,
          sleepState: sleepRes.state,
        );
      }
      final memoryRes = await personalMemoryStore.loadState();
      if (!memoryRes.readable) {
        return const StorageBackupResult(
          ok: false,
          reason: 'personalMemoryReadFailed',
        );
      }
      // ⚠️ **P0-5 · 对话历史进备份**：与 notes / habits / personalMemory
      //   同口径 —— 读失败 / 损坏 / 部分损坏 → **整体导出失败**
      //   （`chatReadFailed`）；盘上无对话键 → 合法空信封。
      //   清洗 + 封顶在 `sanitizeChatBackupEnvelope`（去图片数据、去密钥、
      //   最多 500 条 / 512 KiB）；`truncated` 带回给调用方如实呈现。
      final chatRead = await rawStore.read(StorageKeys.chat);
      Map<String, dynamic> chatEnvelope;
      var chatListTruncated = false;
      var chatTextTruncated = false;
      if (chatRead.state == RawReadState.absent) {
        chatEnvelope = emptyChatBackupEnvelope();
      } else if (chatRead.state == RawReadState.ioError) {
        return const StorageBackupResult(ok: false, reason: 'chatReadFailed');
      } else {
        Object? decoded;
        try {
          final value = chatRead.value;
          decoded = value is String ? jsonDecode(value) : value;
        } on Object {
          return const StorageBackupResult(ok: false, reason: 'chatReadFailed');
        }
        final sanitized = sanitizeChatBackupEnvelope(decoded);
        if (!sanitized.ok || sanitized.envelope == null) {
          return const StorageBackupResult(ok: false, reason: 'chatReadFailed');
        }
        chatEnvelope = sanitized.envelope!;
        chatListTruncated = sanitized.truncated;
        chatTextTruncated = sanitized.textTruncated;
      }
      // ⚠️ **P1-2 · 19 键**：偏好 / 周摘要读失败 → **整体导出失败**。
      //   （P1-4 后备份为 20 键；本行读失败口径不变。）
      final preferencesRes = await preferenceStore.loadState();
      if (!preferencesRes.readable) {
        return const StorageBackupResult(
          ok: false,
          reason: 'preferencesReadFailed',
        );
      }
      final weeklyRes = await weeklySummaryStore.loadState();
      if (!weeklyRes.readable) {
        return const StorageBackupResult(
          ok: false,
          reason: 'weeklySummariesReadFailed',
        );
      }
      // ⚠️ **P1-3 · 21 键**：记账闭环读失败 → **整体导出失败**（同上口径）。
      final ledgerBudgetRes = await ledgerBudgetStore.loadState();
      if (LedgerBudgetStore.isReadError(ledgerBudgetRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'ledgerBudgetReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
          habitsState: habitsRes.state,
          ledgerBudgetState: ledgerBudgetRes.state,
        );
      }
      // ⚠️ **P1-C（PA-2B）· 22 键**：定时任务读失败 / 损坏 / 版本不认识 →
      //   **整体导出失败**（`scheduledTasksReadFailed`；不以空数组冒充）。
      //   盘上无定时任务键 → 合法空信封（不是缺键）。
      final scheduledTasksRes = await scheduledTaskStore.loadState();
      if (ScheduledTaskStore.isReadError(scheduledTasksRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'scheduledTasksReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
          habitsState: habitsRes.state,
          scheduleState: scheduleRes.state,
          sleepState: sleepRes.state,
          ledgerBudgetState: ledgerBudgetRes.state,
          scheduledTasksState: scheduledTasksRes.state,
        );
      }
      // 只读本次队列内重载的原数组。旧库缺键可导出空表，显式 null 或坏行
      // 必须报错。仓储可保留超限的待确认记录，导出不能悄悄裁掉其中任何一条。
      final rawLinks = db.containsKey('crossDomainLinks')
          ? db['crossDomainLinks']
          : const <dynamic>[];
      if (rawLinks is! List ||
          rawLinks.length > kCrossDomainLinkMaxRecords ||
          parseCrossDomainLinksStrict(rawLinks) == null) {
        return const StorageBackupResult(
          ok: false,
          reason: 'crossDomainLinksReadFailed',
        );
      }
      final archives = await _readChatArchivesForBackup();
      if (archives == null) {
        return const StorageBackupResult(
          ok: false,
          reason: 'chatArchivesReadFailed',
        );
      }
      // 在 coreJsonEncode 把非有限值转为 null 前逐键校验，避免坏包参与轮转。
      if (db['schemaVersion'] is! int ||
          db['schemaVersion'] != migrator.currentSchemaVersion) {
        return const StorageBackupResult(ok: false, reason: 'mainReadFailed');
      }
      for (final key in _restoreMainKeys) {
        if (await _validateMainKey(key, db[key], db) == null) {
          return StorageBackupResult(
            ok: false,
            reason: key == 'items' ? 'itemsReadFailed' : 'mainReadFailed',
          );
        }
      }
      final payload = jsonDecode(coreExportPayload()) as Map<String, dynamic>;
      if (now != null) {
        payload['exportedAt'] = DateTime.fromMillisecondsSinceEpoch(now)
            .toUtc()
            .toIso8601String();
      }
      payload['todo'] = todoExportTasksPayload(todoRes.tasks, <String, dynamic>{
        'updatedAt': (todoRes.envelope?['updatedAt'] ?? 0),
      });
      payload['personalMemory'] = memoryRes.toJson();
      payload['preferences'] = preferencesRes.toJson();
      payload['weeklySummaries'] = weeklyRes.toJson();
      // loadState 已用各模块的 exportEnvelope 生成了校验后的快照。
      payload['notes'] = notesRes.envelope!;
      payload['habits'] = habitsRes.envelope!;
      payload['chat'] = chatEnvelope;
      payload['schedule'] = scheduleRes.envelope!;
      payload['sleep'] = sleepRes.envelope!;
      payload['ledgerBudget'] = ledgerBudgetRes.envelope!;
      // ⚠️ **P1-C（PA-2B）**：定时任务进备份（**驼峰**键，census 可数；
      //   形状 = 存储信封 `{version, tasks, updatedAt}`，与盘上同构、
      //   **不含 `nextRunAt`**（读侧投影不落盘））。
      payload['scheduledTasks'] = ScheduledTaskStore.exportEnvelope(
        scheduledTasksRes.tasks,
        updatedAt: (scheduledTasksRes.envelope?['updatedAt'] ?? 0) as int,
      );
      payload['crossDomainLinks'] = rawLinks;
      payload['chat.archives'] = archives.envelope;
      final settings = await rawStore.read(SettingsBackup.key);
      if (settings.state != RawReadState.absent) {
        try {
          final raw = settings.value;
          final envelope = SettingsBackup.forTransfer(
            raw is String ? jsonDecode(raw) : raw,
          );
          if (envelope == null) throw const FormatException();
          payload['settings'] = envelope;
        } on Object {
          return const StorageBackupResult(
            ok: false,
            reason: 'settingsReadFailed',
          );
        }
      }
      // 读侧仍容忍旧形态。交给手动导出或自动轮转前，按恢复规则检查最终信封。
      for (final entry in restoreStoreKeys.entries) {
        if (await _validateStoreKey(
              entry.key,
              entry.value,
              payload[entry.key],
            ) ==
            null) {
          return StorageBackupResult(
            ok: false,
            reason: '${entry.key}ReadFailed',
          );
        }
      }
      _stripEntryMetadata(payload);
      _stripEntryMetadata(payload['todo'] as Map<String, dynamic>);
      var missing = const <String>[];
      final dir = chatImageDirectory(rawStore);
      if (dir != null) {
        try {
          missing = await ImageBundle(
            dir,
            imageSupportDirectory,
          ).export(payload);
          if (missing.isNotEmpty && !rescue) {
            return StorageBackupResult(
              ok: false,
              reason: 'imageReadFailed',
              missingImages: missing,
            );
          }
        } on Object {
          return const StorageBackupResult(
            ok: false,
            reason: 'imageReadFailed',
          );
        }
      }
      return StorageBackupResult(
        ok: true,
        missingImages: missing,
        json: jsonEncode(payload),
        reason: '',
        todoState: todoRes.state,
        notesState: notesRes.state,
        habitsState: habitsRes.state,
        chatTruncated: chatListTruncated || chatTextTruncated,
        chatTextTruncated: chatTextTruncated,
        chatListTruncated: chatListTruncated,
        chatArchiveTruncation: archives.truncation,
        scheduleState: scheduleRes.state,
        sleepState: sleepRes.state,
        ledgerBudgetState: ledgerBudgetRes.state,
        scheduledTasksState: scheduledTasksRes.state,
      );
    }

    return queue.submit<StorageBackupResult>(() async {
      if (!gate.isOpen) {
        return StorageBackupResult(ok: false, reason: gate.reason);
      }
      // 主信封、活动对话与独立域取自同一个目录事务，不能混读另一引擎的恢复中间态。
      final business = RestoreBusinessStore(rawStore);
      try {
        return await business.transaction(() async {
          if (!business.accessAllowed) {
            _blockPendingSnapshot();
            return const StorageBackupResult(
              ok: false,
              reason: 'recoveryRequired',
            );
          }
          return exportInTransaction();
        });
      } on RawStoreTransactionException {
        return const StorageBackupResult(ok: false, reason: 'exportFailed');
      }
    });
  }

  // ── PA-3A · 恢复备份 ──────────────────────────────────────────────────

  // 只在串行队列的逐键写入与回滚中置位，供同任务的嵌套 commit 判定。
  bool _restoring = false;
  bool _snapshotPending = false;

  void _blockPendingSnapshot() {
    _snapshotPending = true;
    _readState = 'ioError';
    gate.setPhase(MaintenancePhase.recoveryRequired);
    RestoreSnapshot.blockBusiness(rawStore, true);
  }

  /// 供强确认单使用。只校验传入的已解析对象，不读写本机，也不更换全局库。
  Future<StorageRestoreResult> inspectBackup(
    Object? decoded,
    Map<String, RestoreHandler> handlers,
  ) => _prepareRestore(decoded, handlers, commit: false);

  /// 整库恢复。出队后重新校验，不依赖先前的预检结果。
  ///
  /// 主库、独立键、注入的写入以及回滚都在同一任务内。目录事务还与后台
  /// 定时任务 / 小组件互斥，处理器不能另开同目录事务或等待队列排空。
  Future<StorageRestoreResult> restoreBackup(
    Object? decoded,
    Map<String, RestoreHandler> handlers,
  ) async {
    final result = await queue.submit<StorageRestoreResult>(
      () => _prepareRestore(decoded, handlers, commit: true),
    );
    // 读侧重读最终结果，业务监听只处理真正提交的域。回滚后不触发重排。
    if (result.ok || result.rolledBack || result.reason == 'rollbackFailed') {
      _replacementGeneration++;
      changeSignal.emitRestore([
        for (final entry in result.entries.entries)
          if (entry.value.status == RestoreStatus.restored) entry.key,
      ]);
    }
    return result;
  }

  Future<StorageRestoreResult> _prepareRestore(
    Object? decoded,
    Map<String, RestoreHandler> injected, {
    required bool commit,
  }) async {
    final keys = <String>{
      ..._restoreMainKeys,
      ...restoreStoreKeys.keys,
      if (decoded is Map && decoded.containsKey('settings')) 'settings',
      if (injected.containsKey('crossDomainLinks')) 'crossDomainLinks',
      if (injected.containsKey('chat.archives') ||
          (decoded is Map && decoded.containsKey('chat.archives')))
        'chat.archives',
      // 活动键与归档共用同一历史源的独占段。
      'chat',
    };
    final plan = _RestorePlan(keys);
    if (decoded is! Map<String, dynamic>) {
      return plan.result(reason: 'invalidBackup');
    }
    plan.keyCount = decoded.length;
    plan.present.addAll(keys.where(decoded.containsKey));
    final schema = decoded['schemaVersion'];
    if (schema is! int || schema < 1) {
      return plan.result(reason: 'badVersion', failedKey: 'schemaVersion');
    }
    if (schema > migrator.currentSchemaVersion) {
      return plan.result(reason: 'futureVersion', failedKey: 'schemaVersion');
    }
    if (decoded.containsKey('exportedAt')) {
      final time = decoded['exportedAt'];
      if (time is! String ||
          time.length < 10 ||
          !todoIsRealDate(time.substring(0, 10)) ||
          DateTime.tryParse(time) == null) {
        return plan.result(reason: 'invalidKey', failedKey: 'exportedAt');
      }
      plan.exportedAt = DateTime.parse(time);
    }
    if (decoded.containsKey('missingImages')) {
      final count = decoded['missingImages'];
      if (count is! int || count <= 0) {
        return plan.result(reason: 'invalidBackup');
      }
    }
    if (decoded.keys.any(
      (key) =>
          key != 'schemaVersion' &&
          key != 'exportedAt' &&
          key != 'imageFiles' &&
          key != 'missingImages' &&
          !keys.contains(key),
    )) {
      return plan.result(reason: 'unknownKey');
    }
    if (plan.present.isEmpty) return plan.result(reason: 'emptyBackup');

    // 与调用者解耦。迁移器会就地改旧物品，用户取消时也不能改动传入的原件。
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(
        jsonEncode({
          for (final entry in decoded.entries)
            if (entry.key != 'imageFiles') entry.key: entry.value,
        }),
      ) as Map<String, dynamic>;
      if (decoded.containsKey('imageFiles'))
        data['imageFiles'] = decoded['imageFiles'];
    } on Object {
      return plan.result(reason: 'invalidBackup');
    }
    final directory = chatImageDirectory(rawStore);
    if (directory == null && data.containsKey('imageFiles'))
      return plan.result(reason: 'invalidBackup');
    final bundle = directory == null
        ? null
        : ImageBundle(directory, imageSupportDirectory);
    var keepFiles = false;
    try {
      try {
        await bundle?.restore(data, commit: commit);
      } on Object {
        return plan.result(reason: 'invalidBackup');
      }
      final staged = <String, dynamic>{};
      final handlers = _restoreHandlers(data, staged, injected);
      for (final key in plan.present) {
        final handler = handlers[key];
        if (handler == null ||
            (key == 'crossDomainLinks' && handler.writeMain == null) ||
            ((key == 'chat' || key == 'chat.archives') &&
                injected['chat']?.withHistoryLock == null)) {
          return plan.result(reason: 'missingHandler', failedKey: key);
        }
        try {
          final value = await handler.validate(data[key]);
          if (value == null) {
            return plan.result(reason: 'invalidKey', failedKey: key);
          }
          plan.values[key] = value;
        } on Object {
          return plan.result(reason: 'invalidKey', failedKey: key);
        }
      }
      if (!commit) return plan.result();
      if (_snapshotPending) return plan.result(reason: 'snapshotPending');
      if (!gate.isOpen) return plan.result(reason: gate.reason);
      try {
        Future<StorageRestoreResult> run() => rawStore.transaction(() async {
          final old = plan.present.contains('chat')
              ? await referencedChatImages(rawStore)
              : null;
          final result = await _restoreInTransaction(plan, handlers, staged);
          if (result.ok) await removeUnusedChatImages(rawStore, old);
          return result;
        });
        // 先排存储队列，再预留历史写链，最后取得目录事务，绝不反向等队列。
        final lock = injected['chat']?.withHistoryLock;
        final result = await (lock == null ? run() : lock(run));
        keepFiles =
            result.ok || result.reason == 'rollbackFailed' || _snapshotPending;
        return result;
      } on Object {
        keepFiles = _snapshotPending;
        return plan.result(reason: 'transactionUnavailable');
      }
    } finally {
      if (!keepFiles) await bundle?.rollback();
    }
  }

  Map<String, RestoreHandler> _restoreHandlers(
    Map<String, dynamic> data,
    Map<String, dynamic> staged,
    Map<String, RestoreHandler> injected,
  ) => <String, RestoreHandler>{
    ...injected,
    'settings': RestoreHandler(
      validate: (raw) {
        final data = SettingsBackup.forTransfer(raw);
        return data == null
            ? null
            : RestoreValue(data, (data['values'] as Map).length);
      },
      write: (value) => rawStore.write(SettingsBackup.key, jsonEncode(value)),
    ),
    for (final key in _restoreMainKeys)
      key: RestoreHandler(
        validate: (value) => _validateMainKey(key, value, data),
        // 这九个逻辑键共用一份主信封，收齐后只做一次原子替换。
        write: (value) async {
          staged[key] = value;
          return true;
        },
      ),
    for (final entry in restoreStoreKeys.entries)
      entry.key: RestoreHandler(
        validate: (value) => _validateStoreKey(entry.key, entry.value, value),
        write: (value) => rawStore.write(entry.value, jsonEncode(value)),
      ),
  };

  Future<RestoreValue?> _validateMainKey(
    String key,
    Object? raw,
    Map<String, dynamic> data,
  ) async {
    switch (key) {
      case 'threshold':
        return raw is int && storageThresholdSet.contains(raw)
            ? RestoreValue(raw, 1)
            : null;
      case 'notify':
      case 'dnd':
      case 'analytics':
        return raw is bool ? RestoreValue(raw, 1) : null;
      case 'categories':
      case 'items':
        if (raw is! List) return null;
        var rows = raw;
        if (key == 'items' &&
            data['schemaVersion'] != migrator.currentSchemaVersion) {
          // 只取迁移后的物品，迁移器给缺键补的默认值不得覆盖本机数据。
          final migrated = await migrator.migrate(<String, Object?>{
            'schemaVersion': data['schemaVersion'],
            'items': raw,
            'threshold': data['threshold'],
            'deviceId': 'preview',
          });
          final items = migrated.db?['items'];
          if (!migrated.ok || items is! List || items.length != raw.length) {
            return null;
          }
          rows = items;
        }
        final ids = <String>{};
        for (final row in rows) {
          if (row is! Map) return null;
          final id = row['id'];
          final name = row['name'];
          if (id is! String ||
              id.trim().isEmpty ||
              !ids.add(id) ||
              name is! String ||
              name.trim().isEmpty) {
            return null;
          }
          if (key == 'items') {
            for (final field in const ['createdAt', 'ackAt', 'handledAt']) {
              final millis = row[field];
              if (millis != null &&
                  (millis is! num ||
                      !millis.isFinite ||
                      millis < -8640000000000000 ||
                      millis > 8640000000000000)) {
                return null;
              }
            }
          }
        }
        return RestoreValue(rows, rows.length);
      case 'weights':
        return raw is List && weightIsReadableRecords(raw)
            ? RestoreValue(raw, raw.length)
            : null;
      case 'ledgerEntries':
        return raw is List && ledgerIsReadableEntries(raw)
            ? RestoreValue(raw, raw.length)
            : null;
      case 'weightSettings':
        if (raw is! Map || raw.isEmpty) return null;
        final clean = weightNormSettings(raw);
        for (final field in raw.keys) {
          if (!clean.containsKey(field) || clean[field] != raw[field]) {
            return null;
          }
        }
        return RestoreValue(clean, 1);
      default:
        return null;
    }
  }

  // 以临时内存读视图复用各 Store 的真实读分支和迁移链。只读 loadState，
  // 不调用 mutate（它会重入目录事务），也绝不直接落盘未校验的源信封。
  Future<RestoreValue?> _validateStoreKey(
    String key,
    String storageKey,
    Object? raw,
  ) async {
    if (raw == null) return null;
    if (raw is Map) {
      final version = raw['version'];
      final updatedAt = raw['updatedAt'];
      if (version is! int ||
          version < 1 ||
          (raw.containsKey('updatedAt') &&
              (updatedAt is! int || updatedAt < 0))) {
        return null;
      }
    } else if (key != 'todo' || raw is! List) {
      return null;
    }
    final source = MemoryRawStore(<String, Object>{storageKey: raw});
    switch (key) {
      case 'todo':
        final read = await TodoStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (TodoStore.isReadError(read.state)) return null;
        return RestoreValue(read.envelope!, read.tasks.length);
      case 'personalMemory':
        final read = await PersonalMemoryStore(
          rawStore: source,
          queue: queue,
          gate: gate,
        ).loadState();
        if (!read.readable) return null;
        return RestoreValue(read.toJson(), read.items.length);
      case 'preferences':
        final read = await PreferenceStore(
          rawStore: source,
          queue: queue,
          gate: gate,
        ).loadState();
        if (!read.readable) return null;
        return RestoreValue(read.toJson(), read.items.length);
      case 'weeklySummaries':
        final read = await WeeklySummaryStore(
          rawStore: source,
          queue: queue,
          gate: gate,
        ).loadState();
        if (!read.readable) return null;
        return RestoreValue(read.toJson(), read.items.length);
      case 'notes':
        final read = await NotesStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (NotesStore.isReadError(read.state)) return null;
        return RestoreValue(read.envelope!, read.notes.length);
      case 'habits':
        final read = await HabitsStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (HabitsStore.isReadError(read.state)) return null;
        return RestoreValue(
          read.envelope!,
          read.habits.length + read.checkins.length,
        );
      case 'schedule':
        final read = await ScheduleStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (ScheduleStore.isReadError(read.state)) return null;
        return RestoreValue(read.envelope!, read.events.length);
      case 'sleep':
        final read = await SleepStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (SleepStore.isReadError(read.state)) return null;
        return RestoreValue(read.envelope!, read.records.length);
      case 'ledgerBudget':
        final read = await LedgerBudgetStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (LedgerBudgetStore.isReadError(read.state)) return null;
        return RestoreValue({
          ...read.envelope!,
          if (read.recoveryOriginal != null)
            'recoveryOriginal': read.recoveryOriginal,
        }, read.budgets.length + read.subscriptions.length + read.bills.length);
      case 'scheduledTasks':
        final read = await ScheduledTaskStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (ScheduledTaskStore.isReadError(read.state)) return null;
        return RestoreValue(read.envelope!, read.tasks.length);
      default:
        return null;
    }
  }

  // 消费额度按 (todoId, deadlineRevision) 归属，技术代、重排和恢复均不能重置。
  // 正在发布与已失败待补投的认领同样不能重置。
  Future<Object> _keepPublishedCycles(Object value, Object? previous) async {
    if (previous == null) return value;
    final source = MemoryRawStore({StorageKeys.todo: previous});
    final read = await TodoStore(rawStore: source, queue: queue).loadState();
    if (TodoStore.isReadError(read.state)) return value;
    final published = <(String, int), Map<String, dynamic>>{};
    for (final task in read.tasks) {
      final ledger = todoNormalizeLedger(task['ledger']);
      if (ledger != null && ledger['state'] == 'consumed') {
        published[(
              task['id'] as String,
              todoNormalizeDeadlineRevision(task['deadlineRevision']),
            )] =
            ledger;
      }
    }
    if (published.isEmpty) return value;
    final envelope = value as Map<String, dynamic>;
    final rows = (envelope['tasks'] as List).cast<TodoTask>();
    final tasks = <TodoTask>[];
    for (final row in rows) {
      final cycle = (
        row['id'] as String,
        todoNormalizeDeadlineRevision(row['deadlineRevision']),
      );
      final ledger = published[cycle];
      final incoming = todoNormalizeLedger(row['ledger']);
      final alreadyPublished =
          incoming?['state'] == 'consumed' && incoming?['publishState'] == 'ok';
      tasks.add(
        ledger == null || (alreadyPublished && ledger['publishState'] != 'ok')
            ? row
            : {...row, 'ledger': ledger},
      );
    }
    return {
      ...envelope,
      'tasks': tasks,
      ..._localDeliveryFields(tasks, read.deliveries),
    };
  }

  // 同一规则只前移消费水位，避免旧包让已执行的动作再次创建记录。
  Future<Object> _keepTaskProgress(Object value, Object? previous) async {
    final incoming = value as Map<String, dynamic>;
    for (final row
        in (incoming['tasks'] as List).cast<Map<String, dynamic>>()) {
      if (!(row['id'] as String).startsWith('follow-')) continue;
      final trigger = row['trigger'] as Map;
      final date = DateTime.tryParse(
        '${trigger['onceDate']}T${trigger['time']}',
      );
      if (date == null ||
          !date.isAfter(coreNow()) ||
          row['lastRunAt'] != null) {
        row['status'] = 'paused';
        (row['action'] as Map)['shown'] = true;
      }
    }
    if (previous == null) return value;
    final read = await ScheduledTaskStore(
      rawStore: MemoryRawStore({StorageKeys.scheduledTasks: previous}),
      queue: queue,
    ).loadState();
    if (ScheduledTaskStore.isReadError(read.state)) return value;
    final local = {for (final task in read.tasks) task.id: task};
    final envelope = incoming;
    final rows = (envelope['tasks'] as List).cast<Map<String, dynamic>>();
    for (final row in rows) {
      final old = local[row['id']];
      if (old == null || !sameRaw(old.trigger.toMap(), row['trigger'])) {
        continue;
      }
      if (old.id.startsWith('follow-') &&
          (old.isPaused ||
              old.lastRunAt != null ||
              old.action['shown'] == true)) {
        row['status'] = 'paused';
        row['action'] = {...old.action, 'shown': true};
      }
      final last = row['lastRunAt'] as int?;
      final water =
          row['consumedThrough'] as int? ??
          max(last ?? row['createdAt'] as int, row['updatedAt'] as int);
      final newerWater = old.consumedThroughMs > water;
      final newerRun =
          old.lastRunAt != null && (last == null || old.lastRunAt! > last);
      // 超窗只推进水位，暂停回算错过次数甚至不动水位。执行时刻单独取最新，
      // 结果和原因则必须跟随最近一次消费或同一暂停窗口的更新。
      final samePoint = old.consumedThroughMs == water && old.lastRunAt == last;
      final moreMisses =
          samePoint &&
          old.isPaused &&
          row['status'] == 'paused' &&
          old.updatedAt == row['updatedAt'] &&
          old.missedCount > (row['missedCount'] as int);
      if (newerWater) row['consumedThrough'] = old.consumedThroughMs;
      if (newerRun) row['lastRunAt'] = old.lastRunAt;
      final localProgress =
          newerWater ||
          (old.consumedThroughMs == water && newerRun) ||
          moreMisses;
      if (localProgress) row['missedCount'] = old.missedCount;
      // 认领和最终回写共用水位与执行时刻。相同执行点的已确认结果优先于占位，
      // 包内、本机任一侧为占位都不能抹掉另一侧的成功或具体失败原因。
      final localPending = old.lastError == kScheduledTaskErrorClaimPending;
      final incomingPending =
          row['lastError'] == kScheduledTaskErrorClaimPending;
      final preferLocal = samePoint && localPending != incomingPending
          ? incomingPending && old.lastResult != null
          : localProgress;
      if (preferLocal) {
        row['lastResult'] = old.lastResult;
        row['lastError'] = old.lastError;
      }
    }
    return envelope;
  }

  Future<StorageRestoreResult> _restoreInTransaction(
    _RestorePlan plan,
    Map<String, RestoreHandler> handlers,
    Map<String, dynamic> staged,
  ) async {
    if (!gate.isOpen) return plan.result(reason: gate.reason);
    final prior = await rawStore.read(RestoreSnapshot.key);
    if (prior.state == RawReadState.ioError) {
      return plan.result(reason: 'snapshotReadFailed');
    }
    if (prior.state == RawReadState.present) {
      _blockPendingSnapshot();
      return plan.result(reason: 'snapshotPending');
    }
    final journal = await rawStore.read(StorageKeys.clearUndo);
    if (journal.state != RawReadState.absent) {
      return plan.result(reason: 'recoveryRequired');
    }
    // 不调用 load()，以免消费清空日志、清理草稿或再次申请目录锁。
    final StorageReadState read;
    try {
      read = await _loadNow(forRestore: true);
    } on Object {
      _readFailure('ioError');
      return plan.result(reason: 'mainReadFailed');
    }
    final original = read.db;
    if (!canWrite || original == null) {
      return plan.result(reason: 'mainReadFailed');
    }
    final archiveIds =
        plan.values['chat.archives']?.archiveIds ?? const <String>[];
    final targets = <String>{
      if (plan.present.any(_restoreMainKeys.contains)) ...[
        StorageKeys.main,
        StorageKeys.prefsShadow,
      ],
      for (final key in plan.present)
        if (restoreStoreKeys.containsKey(key)) restoreStoreKeys[key]!,
      if (plan.present.contains('crossDomainLinks')) StorageKeys.main,
      if (plan.present.contains('chat.archives')) ...[
        StorageKeys.chatArchiveIndex,
        ...archiveIds.map(StorageKeys.chatArchiveKey),
      ],
      if (plan.present.contains('chat')) StorageKeys.chat,
      if (plan.present.contains('settings')) SettingsBackup.key,
      OutreachState.key,
      OutreachState.cluesKey,
      'cc.proactive.inbox.v1',
    };
    final RestoreSnapshot snapshot;
    try {
      snapshot = await RestoreSnapshot.snapshot(
        rawStore,
        targets: targets,
        archiveIds: archiveIds,
      );
    } on RestoreSnapshotException catch (error) {
      if (error.reason == 'snapshotPending' ||
          error.reason == 'snapshotCleanupFailed') {
        _blockPendingSnapshot();
      }
      return plan.result(reason: error.reason);
    }
    final attempted = <String>{};
    String? current;
    var reason = 'writeFailed';
    _restoring = true;
    try {
      final next = decodeSnapshot(encodeSnapshot(original));
      for (final key in plan.present.where(_restoreMainKeys.contains)) {
        current = key;
        await handlers[key]!.write(plan.values[key]!.value);
      }
      if (staged.isNotEmpty) {
        // 主信封整体写失败时不能误报成最后一个逻辑键出错。
        current = null;
        reason = 'mainWriteFailed';
        next.addAll(staged);
        attempted.add(StorageKeys.main);
        if (!await rawStore.write(StorageKeys.main, jsonEncode(next))) {
          throw StateError(reason);
        }
        reason = 'prefsWriteFailed';
        attempted.add(StorageKeys.prefsShadow);
        if (!await _writePrefs(next)) throw StateError(reason);
        reason = 'writeFailed';
      }
      for (final key in plan.present) {
        if (_restoreMainKeys.contains(key)) continue;
        current = key;
        if (key == 'settings') {
          attempted.add(SettingsBackup.key);
        } else if (key == 'crossDomainLinks') {
          attempted.add(StorageKeys.main);
        } else if (key == 'chat.archives') {
          attempted.add(StorageKeys.chatArchiveIndex);
          attempted.addAll(archiveIds.map(StorageKeys.chatArchiveKey));
        } else {
          attempted.add(
            key == 'chat' ? StorageKeys.chat : restoreStoreKeys[key]!,
          );
        }
        final value = plan.values[key]!.value;
        final handler = handlers[key]!;
        final ok = switch (key) {
          'crossDomainLinks' => await handler.writeMain!(value, next),
          'chat' => await snapshot.writeChat(() => handler.write(value)),
          'todo' => await handler.write(
            await _keepPublishedCycles(value, snapshot.previousTodo),
          ),
          'scheduledTasks' => await handler.write(
            await _keepTaskProgress(value, snapshot.previousScheduledTasks),
          ),
          _ => await handler.write(value),
        };
        if (!ok) throw const FormatException('恢复写入失败');
      }
      if (plan.present.any(
        {
          'personalMemory',
          'notes',
          'todo',
          'schedule',
          'chat',
          'chat.archives',
        }.contains,
      )) {
        attempted.addAll([
          OutreachState.key,
          OutreachState.cluesKey,
          'cc.proactive.inbox.v1',
        ]);
        await OutreachState.invalidateDeviceData(rawStore);
      }
      current = null;
      final commitState = await snapshot.discard();
      if (commitState == RawReadState.ioError) {
        // 所有正向写已完成，快照可能已经删除。没有持久依据不得反向写半库。
        // 后续装载在目录锁内重新核查：仍有快照就回滚，确认缺席则读取新库。
        _blockPendingSnapshot();
        return plan.result(reason: 'snapshotCommitUnknown');
      }
      if (commitState == RawReadState.present) {
        reason = 'snapshotCleanupFailed';
        throw const FormatException('快照清理失败');
      }
      if (attempted.contains(StorageKeys.todo)) {
        todoStore._revisedAlarms.clear();
      }
      if (attempted.contains(StorageKeys.main)) {
        setDB(next);
        _readState = 'ok';
      }
      return plan.result(committed: true);
    } on Object {
      final restored = await snapshot.rollback(attempted);
      if (!restored) {
        // 保留快照供排查，不能把不完整的磁盘状态当作正常库继续写。
        _blockPendingSnapshot();
        return plan.result(reason: 'rollbackFailed', failedKey: current);
      }
      if (await snapshot.discard() != RawReadState.absent) {
        _blockPendingSnapshot();
        reason = 'snapshotCleanupFailed';
      }
      return plan.result(reason: reason, failedKey: current, rolledBack: true);
    } finally {
      _restoring = false;
    }
  }

  // ── 模块级清空（C-8 `DataClear.clearModule` 的 storage 层实装）────────────

  /// 清空主信封里的**一个列表**（模块级清空；**只清自己那一个域**）。
  ///
  /// ⚠️ **隔离性（AUX-AC-14）**：只把 `db[key]` 置空 → **其余模块的数据原样保留**；
  ///   密钥键、对话键、待办键**都不碰**。
  /// ⚠️ **不写 clearAll 的 journal**（JS 无模块级 journal；作用域 = 单键）：
  ///   失败即**原样保留**（快照回滚）+ 如实报错。
  /// ⚠️ **事务纪律**：走 `commit`（快照式回滚 + 原子落盘）→ 失败**不假报成功**。
  ///
  /// [key] = 主信封里的列表键（`items` / `weights` / `ledgerEntries`）。
  Future<StorageClearResult> clearEnvelopeCollection(String key) async {
    if (!canWrite) {
      return const StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'notWritable',
      );
    }
    var removed = 0;
    final ok = await commit(
      () async {
        final db = getDB();
        if (db == null) return false;
        final list = db[key];
        removed = list is List ? list.length : 0;
        db[key] = <dynamic>[];
        return save(db, quiet: true);
      },
      // ⚠️ **D-B7-02 · 分域刷新**：只动**自己那一个域** → 读侧只重算那一个域
      //   （其余域的缓存保持有效 → 不做无谓重算，也不误刷别的域）。
      changeScope: envelopeKeyScope(key),
    );
    if (!ok) {
      // ⚠️ **失败 → 原样保留**（commit 已做快照回滚）+ 如实报错。
      return const StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'saveFailed',
      );
    }
    return StorageClearResult(
      ok: true,
      mainDeleted: false,
      status: 'cleared',
      reason: '',
      reportCount: removed,
    );
  }

  /// 清空**已完成的待办**（模块级清空；**只动待办那一个键**）。
  ///
  /// ⚠️ **隔离性**：未完成的待办、账目、物品、体重与密钥**都不受影响**。
  /// ⚠️ **不写 clearAll 的 journal**（同 [clearEnvelopeCollection]）。
  /// ⚠️ **批 10 S10-3 · C06-1**：清空计算与写回**必须在队列内**——
  ///   旧口径「队列外 `loadState` 取 tasks 算 next → `mutate((_) => next)`
  ///   整包写回」把**队列出队时的权威读数丢弃了**：若读盘时有另一条待办写
  ///   （mutate/commit）在队列中尚未出队，本次读到的是写前盘面，随后它先落盘、
  ///   本任务再整信封替换 → 对方改动被静默回退（丢更新：通知上的「完成」被
  ///   回退、刚新增的待办被写丢）。现改为 fn 内基于**出队时**的权威读数计算
  ///   next，removed 也从 fn 内统计（经闭包带出），不再写回队列外旧读数。
  Future<StorageClearResult> clearCompletedTodos() async {
    var removed = 0;
    final written = await todoStore.mutate((List<TodoTask> tasks) {
      // ⚠️ 队列纪律②：任务**出队时**才基于当时的权威读数计算下一状态
      //   （queue.dart：前序任务无论成败都已完成 → 无「进行中」中间态）。
      final before = tasks.length;
      final next = todoClearDone(tasks);
      removed = before - next.length;
      return next;
    });
    if (written['ok'] != true) {
      final reason = written['reason'];
      // ⚠️ **读不出来 → 不写**（mutate 队列内已保证：不得拿空数组冒充「已清空」）；
      //   其余失败（写盘失败 / fn 抛错）一律按 saveFailed 如实上报。
      return StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: reason == 'readFailed' ? 'readFailed' : 'saveFailed',
      );
    }
    return StorageClearResult(
      ok: true,
      mainDeleted: false,
      status: 'cleared',
      reason: '',
      // ⚠️ removed=0 = **没有已完成待办 = 合法空态**（不是失败）；
      //   报告数从**队列内权威读数**统计（不再是队列外旧读数）。
      reportCount: removed,
    );
  }

  // ── 批 9 · 模块级清空扩两域（AD-019/AD-020；AUX-AC-21 为候选未逐项批准）──

  /// 清空**笔记**（模块级清空；**只动笔记独立键**）。
  ///
  /// ⚠️ **隔离性**：其他模块与密钥**都不受影响**；不写 clearAll 的 journal。
  Future<StorageClearResult> clearNotes() async {
    final ok = await notesStore.clear();
    if (!ok) {
      return const StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'saveFailed',
      );
    }
    return const StorageClearResult(
      ok: true,
      mainDeleted: false,
      status: 'cleared',
      reason: '',
    );
  }

  /// 清空**习惯**（模块级清空；**习惯与全部打卡一起删** —— 同一个键）。
  ///
  /// ⚠️ 确认文案必须写明「含全部打卡记录」（HABIT-AC-05 / AUX-AC-21）。
  Future<StorageClearResult> clearHabits() async {
    final ok = await habitsStore.clear();
    if (!ok) {
      return const StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'saveFailed',
      );
    }
    return const StorageClearResult(
      ok: true,
      mainDeleted: false,
      status: 'cleared',
      reason: '',
    );
  }

  /// 清空**日程**（模块级清空；**只动日程独立键**；P1-1）。
  ///
  /// ⚠️ **隔离性**：其他模块与密钥**都不受影响**；不写 clearAll 的 journal。
  ///   已排程的日程闹钟不由本处逐条撤——触发时发布门按「事件已不在库」
  ///   判 drop（与待办删除后残留闹钟同一处置），不产生误提醒。
  Future<StorageClearResult> clearSchedule() async {
    final ok = await scheduleStore.clear();
    if (!ok) {
      return const StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'saveFailed',
      );
    }
    return const StorageClearResult(
      ok: true,
      mainDeleted: false,
      status: 'cleared',
      reason: '',
    );
  }

  /// 清空**睡眠**（模块级清空；**只动睡眠独立键**，P1-4）。
  ///
  /// ⚠️ **隔离性**：其他模块与密钥**都不受影响**；不写 clearAll 的 journal。
  Future<StorageClearResult> clearSleep() async {
    final ok = await sleepStore.clear();
    if (!ok) {
      return const StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'saveFailed',
      );
    }
    return const StorageClearResult(
      ok: true,
      mainDeleted: false,
      status: 'cleared',
      reason: '',
    );
  }

  /// 清空**预算与订阅**（模块级清空；**预算 + 订阅 + 待确认账单一并删** ——
  ///   同一个键；**账目记录本身不动**，只清 P1-3 的闭环数据）。
  ///
  /// ⚠️ 确认文案必须写明「账目记录不受影响」（只清预算/订阅/待确认账单）。
  Future<StorageClearResult> clearLedgerBudget() async {
    final ok = await ledgerBudgetStore.clear();
    if (!ok) {
      return const StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'saveFailed',
      );
    }
    return const StorageClearResult(
      ok: true,
      mainDeleted: false,
      status: 'cleared',
      reason: '',
    );
  }

  /// 阈值合法性（**只有四个值合法**）。
  int _validThreshold(Object? raw) {
    if (raw is num && storageThresholdSet.contains(raw.toInt())) {
      return raw.toInt();
    }
    return 7;
  }

  /// 新设备标识（`d-` + 8 位**随机**十六进制；**每次生成都是新标识**）。
  ///
  /// ⚠️ **照搬 `storage.js` 的 `newDeviceId()`（随机 8 位十六进制）**：
  ///   **不能**用时钟派生 —— 同一毫秒内两次生成会撞成同一个标识，
  ///   且两台设备同一毫秒冷启动会撞标识（JS 侧旧缺陷探针
  ///   「两次空存储加载生成不同 deviceId」依赖的就是这条语义）。
  /// ⚠️ **撞号就重发**：JS 侧纯随机 → 两次生成撞号概率 2^-32；这里把
  ///   「每次生成都是新标识」做成**确定保证** → 金样本不引入随机抖动。
  /// ⚠️ **唯一实现在 `storage/device_id.dart`**（与 `migrate.dart` 共用一份，
  ///   避免「时钟派生 / 随机派生」两套口径）。
  String _newDeviceId() => newDeviceId();
}

/// 两个原始值是否等价（照搬 `sameRaw` 语义）。
bool _sameRawValue(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key)) return false;
      if (!_sameRawValue(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameRawValue(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
