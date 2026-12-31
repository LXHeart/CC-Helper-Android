// ============================================================================
// C-8 · 备份导出与清空契约（**批 7 实装**）
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-8（2026-11-22-1）
//
// 【冻结纪律】
//   ⚠️ **抽象签名一律不改**（`BackupExporter` / `DataClear` / 三个结果类 /
//   `ModuleKey`）——本批只**补实现**，不重定义契约。
//
// 【导出口径】
//   · 备份 JSON 当前为 24 键（`coreExportPayload()` 11 键 + `exportBackup()`
//     追加 13 键，重写 `exportedAt` 只计一次）。
//   · **不含密钥**（OV-7）；
//   · **todo 读取失败 = 整体导出失败**（不得以空数组冒充）。
//   · 批 9（AD-020）由 12 键扩到 14 键（+ notes + habits）；
//     本轮再加 personalMemory 独立信封。notes / habits / personalMemory
//     任一读失败 → 整体导出失败（不以空数组冒充）。
//   · P0-5 再加对话历史独立信封（`chat`；图片单独打包、去密钥，
//     最多 500 条 / 512 KiB，口径见 `storage/chat_backup.dart`）；
//     对话读失败 / 损坏 / 部分损坏 → 整体导出失败（`chatReadFailed`）。
//   · P1-1 由 16 键扩到 17 键（+ schedule）；日程读失败同样整体导出失败。
//   · P1-2 再加 preferences / weeklySummaries 两键（→ 19 键），同口径：
//     任一读失败 → 整体导出失败。
//   · P1-4 再加 sleep 独立信封（→ 20 键）；睡眠读失败 → 整体导出失败。
//   · P1-3 由 20 键扩到 21 键（+ ledgerBudget）；预算 / 订阅读失败同样整体导出失败。
//   · P1-C（PA-2B）由 21 键扩到 22 键（+ scheduledTasks，定时任务独立键）。
//     读失败 / 损坏同样整体导出失败，恢复编排归 PA-3A。
//   · PA-3A 段一由 22 键扩到 23 键（+ crossDomainLinks，联动记录）。
//     坏行或超限整包导出失败。
//   · PA-3A 段二由 23 键扩到 24 键（+ chat.archives，归档话题与索引副本）。
//     最新 10 个话题各保留最近 500 条，合计 512 KiB，超限从最旧整话题丢弃。
//     索引或任一归档读取失败、损坏或部分损坏均整包失败（`chatArchivesReadFailed`）。
//
// 【三通道】（AF-5）
//   ① 剪贴板（`Clipboard`）；
//   ② `share_plus` 系统分享；
//   ③ SAF 文件保存（**自写 MethodChannel + `ACTION_CREATE_DOCUMENT`**，
//      Kotlin 侧 `android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt`
//      —— **零新增 pubspec 依赖**）。
//
// 【清空口径】
//   · `ModuleKey` 共九项。最初四项为账目 / 已完成待办 / 物品 / 体重（各自**强确认**）。
//   · 物品、体重为 **Android 新增能力**（AD-012 ③）——小程序 L1 无对应函数
//     （expiry 仅全量清空、weight 明确不清）；
//   · 新增两操作在 storage 层实现，**复用清空事务 / journal / 回滚纪律**；
//   · 该扩展已登记为 **L1 语义的有意扩展**（AD-010 ②）；
//   · ⚠️ **批 9（AD-019/AD-020）**：`ModuleKey` 四值 → **六值**（+ `notes` +
//     `habits`）；习惯清空**含全部打卡记录**（HABIT-AC-05）。设置页「数据」组
//     两行新 UI 归 S3；本文件只扩**枚举与分派**。
//   · **P1-1**：`ModuleKey` 六值 → **七值**（+ `schedule`；独立键整键清空）。
//   · **P1-4**：`ModuleKey` 七值 → **八值**（+ `sleep`）。
//   · **P1-3**：`ModuleKey` 八值 → **九值**（+ `ledgerBudget`；独立键整键
//     清空，**账目记录本身不动**）。
// ============================================================================

import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'storage_service.dart';

/// 可清空的模块。
///
/// ⚠️ **批 9**：四值 → **六值**（+ `notes` / `habits`，AD-019/AD-020）；
///   这是 C-8 契约枚举的**授权扩展**（工程设计 §2.6），消费方的穷举 switch
///   由各片按共享文件表协调更新（S3：设置页数据组六行）。
/// ⚠️ **P1-1**：六值 → **七值**（+ `schedule`）。
/// ⚠️ **P1-4**：七值 → **八值**（+ `sleep`）。
/// ⚠️ **P1-3**：八值 → **九值**（+ `ledgerBudget`）。
enum ModuleKey {
  /// 账目。
  ledger,

  /// 已完成待办。
  completedTodos,

  /// 物品。
  items,

  /// 体重。
  weights,

  /// 笔记（**批 9 新增**；独立键整键清空）。
  notes,

  /// 习惯（**批 9 新增**；**含全部打卡记录**，HABIT-AC-05）。
  habits,

  /// 日程（**P1-1 新增**；独立键整键清空）。
  schedule,

  /// 睡眠（**P1-4 新增**；独立键整键清空）。
  sleep,

  /// 预算与订阅（**P1-3 新增**；独立键整键清空，**账目记录本身不动**）。
  ledgerBudget,
}

/// 导出通道（**三选一**；AF-5）。
enum ExportChannel {
  /// 剪贴板。
  clipboard,

  /// 系统分享（`share_plus`）。
  share,

  /// SAF 文件保存（`ACTION_CREATE_DOCUMENT`）。
  file,
}

/// 导出结果。
class BackupResult {
  /// 构造导出结果。
  const BackupResult({required this.ok, this.json, this.reason});

  /// 是否成功。
  final bool ok;

  /// 导出内容（24 键信封 JSON；失败时为 null）。
  final String? json;

  /// 失败原因（如 todo 读取失败）。
  final String? reason;
}

/// 单通道导出结果。
class ChannelResult {
  /// 构造通道结果。
  const ChannelResult({required this.ok, this.reason});

  /// 是否成功。
  final bool ok;

  /// 失败原因。
  final String? reason;
}

/// 清空结果。
class ClearResult {
  /// 构造清空结果。
  const ClearResult({required this.ok, this.reason});

  /// 是否成功。
  final bool ok;

  /// 失败原因。
  final String? reason;
}

/// 备份导出接口（三通道）。
abstract class BackupExporter {
  /// 导出业务数据与可用的设置 JSON（PA-3A 追加 `crossDomainLinks` 与 `chat.archives`）。
  ///
  /// 不含密钥。todo / notes / habits / schedule / personalMemory / chat /
  /// preferences / weeklySummaries / sleep / ledgerBudget / scheduledTasks /
  /// crossDomainLinks / chat.archives 任一读失败则整体失败。
  Future<BackupResult> exportJson();

  /// 通道一：复制到剪贴板。
  Future<ChannelResult> toClipboard(String json);

  /// 通道二：`share_plus` 系统分享。
  Future<ChannelResult> toShare(String json);

  /// 通道三：SAF 文件保存。
  Future<ChannelResult> toFile(String json);
}

/// 数据清空接口。
abstract class DataClear {
  /// 清空单个模块（九项操作之一，各自强确认）。
  Future<ClearResult> clearModule(ModuleKey m);

  /// 清空全部（保留密钥；undo journal 机制照搬）。
  Future<ClearResult> clearAll();
}

/// SAF 文档读写共用的平台通道名（**与 Kotlin 侧同名**）。
const String kSafDocumentChannel = 'cc_helper/saf_document';

/// SAF 文档保存的方法名（**与 Kotlin 侧同名**）。
const String kSafCreateDocumentMethod = 'createDocument';

/// SAF 文档读取的方法名（与 Kotlin 侧同名）。
const String kSafOpenDocumentMethod = 'openDocument';

/// 新客户端只将平台明确报告的取消视为取消。旧平台的 false 仍按失败处理。
Future<ChannelResult> saveDocumentViaSaf({
  required String fileName,
  required String content,
}) async {
  try {
    final ok = await const MethodChannel(kSafDocumentChannel)
        .invokeMethod<bool>(kSafCreateDocumentMethod, <String, Object?>{
          'fileName': fileName,
          'content': content,
        });
    if (ok == true) return const ChannelResult(ok: true);
  } on MissingPluginException {
    return const ChannelResult(ok: false, reason: 'pickerUnavailable');
  } on PlatformException catch (error) {
    if (error.code == 'fileCancelled' || error.code == 'pickerUnavailable') {
      return ChannelResult(ok: false, reason: error.code);
    }
  } on Object {
    return const ChannelResult(ok: false, reason: 'fileSaveFailed');
  }
  return const ChannelResult(ok: false, reason: 'fileSaveFailed');
}

/// 离开导入页或主动取消时，原生会停止读取并结束原请求。
Future<void> cancelBackupRead() async {
  try {
    await const MethodChannel(kSafDocumentChannel).invokeMethod<void>('cancelOpenDocument');
  } on Exception {
    // 旧版平台不支持取消，原请求仍由 readDocumentViaSaf 结算。
  }
}

/// SAF 读取结果。成功时有原文，失败时有原因码，取消时两者都为空。
class SafReadResult {
  /// 读取成功：带文件原文。
  const SafReadResult.success(String text) : json = text, reason = null;

  /// 读取失败：带平台或通道返回的原因码。
  const SafReadResult.failure(String code) : json = null, reason = code;

  /// 用户取消：原文与原因码都为空。
  const SafReadResult.cancel() : json = null, reason = null;

  /// 文件原文，包含空串。读取成功后仍需校验 JSON。
  final String? json;

  /// 平台或通道返回的失败原因码。
  final String? reason;

  /// 是否读到了原文。
  bool get ok => json != null;

  /// 是否为用户取消（原文与原因码都为空）。
  bool get cancelled => json == null && reason == null;
}

/// 通过 SAF 选择并读取备份。仅平台明确返回 null 时视为用户取消。
Future<SafReadResult> readDocumentViaSaf() async {
  try {
    final text = await const MethodChannel(kSafDocumentChannel)
        .invokeMethod<Object>(kSafOpenDocumentMethod);
    if (text == null) return const SafReadResult.cancel();
    if (text is! String) return const SafReadResult.failure('invalidResponse');
    return SafReadResult.success(text);
  } on PlatformException catch (error) {
    return SafReadResult.failure(error.code);
  } on MissingPluginException {
    return const SafReadResult.failure('missingPlugin');
  } on Object {
    return const SafReadResult.failure('readFailed');
  }
}

/// 备份文件默认名（**带时刻** → 多次导出不会互相覆盖）。
String defaultBackupFileName([DateTime? now]) {
  final t = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return 'cc_helper_backup_${t.year}${two(t.month)}${two(t.day)}'
      '_${two(t.hour)}${two(t.minute)}${two(t.second)}.json';
}

/// **storage 层实装**的导出器（C-8 `BackupExporter` 三通道）。
///
/// ⚠️ **失败一律如实回报**（OV-2）：任一通道失败 → `ChannelResult.ok == false`
///   + 可读原因码；**绝不假报成功**（剪贴板写不进 / 分享起不来 / SAF 取消）。
class StorageBackupExporter implements BackupExporter {
  /// 构造导出器。
  StorageBackupExporter({required this.service});

  /// 存储编排层（导出本体；24 键信封）。
  final StorageService service;

  /// 导出 24 键信封（**任一域读失败 → 整体失败**）。
  @override
  Future<BackupResult> exportJson() async {
    final result = await service.exportBackup();
    if (!result.ok || result.json == null) {
      return BackupResult(ok: false, reason: result.reason);
    }
    return BackupResult(ok: true, json: result.json);
  }

  /// 通道一：剪贴板。
  @override
  Future<ChannelResult> toClipboard(String json) async {
    if (json.isEmpty) {
      return const ChannelResult(ok: false, reason: 'emptyPayload');
    }
    try {
      await Clipboard.setData(ClipboardData(text: json));
      return const ChannelResult(ok: true);
    } on Object {
      return const ChannelResult(ok: false, reason: 'clipboardFailed');
    }
  }

  /// 通道二：系统分享（`share_plus`）。
  ///
  /// ⚠️ **批 7 · F10：核 `ShareResult` 的取消语义**（与 SAF 通道对齐 · 如实）：
  ///   · `success` → 分享被选中 → **成功**；
  ///   · `dismissed` → 用户**关掉了**分享面板 → **没分享成** → 如实报失败
  ///     （与 SAF「用户取消 = 没存成」同口径 → 界面文案一致，不给假成功）；
  ///   · `unavailable` → 平台**没回报结果**（无法确认是否分享出去）→ 如实报失败
  ///     （**不猜**；界面提示「没能确认分享结果」）。
  @override
  Future<ChannelResult> toShare(String json) async {
    if (json.isEmpty) {
      return const ChannelResult(ok: false, reason: 'emptyPayload');
    }
    try {
      final result = await SharePlus.instance.share(
        ShareParams(text: json, subject: 'CC 备份'),
      );
      switch (result.status) {
        case ShareResultStatus.success:
          return const ChannelResult(ok: true);
        case ShareResultStatus.dismissed:
          return const ChannelResult(ok: false, reason: 'shareDismissed');
        case ShareResultStatus.unavailable:
          return const ChannelResult(ok: false, reason: 'shareUnavailable');
      }
    } on Object {
      return const ChannelResult(ok: false, reason: 'shareFailed');
    }
  }

  /// 通道三：SAF 文件保存。
  @override
  Future<ChannelResult> toFile(String json) async {
    if (json.isEmpty) {
      return const ChannelResult(ok: false, reason: 'emptyPayload');
    }
    return saveDocumentViaSaf(fileName: defaultBackupFileName(), content: json);
  }

  /// 按通道跑一次（**通道层统一入口**；失败如实回报）。
  Future<ChannelResult> run(ExportChannel channel, String json) async {
    switch (channel) {
      case ExportChannel.clipboard:
        return toClipboard(json);
      case ExportChannel.share:
        return toShare(json);
      case ExportChannel.file:
        return toFile(json);
    }
  }
}

/// **模块级清空的唯一分派**（批 7 · F10：两处 switch 收敛到**一处**）。
///
/// ⚠️ **为什么收敛**：批 7 初版在 [StorageDataClear.clearModule] 与
///   `DataOps.clearModule` 各写了一份 `switch` → 同一套映射写两遍 → 迟早漂移
///   （加一个模块就要改两处，漏一处 = 某个模块清错域）。
///   → 现在**只有这一处**映射；设置层与 C-8 适配器都调它。
///
/// ⚠️ **口径**：账目 / 物品 / 体重 = 主信封里的**一个列表**；
///   已完成待办 = **待办独立键**里过滤 `done`（作用域 = 单键）；
///   笔记 / 习惯（批 9）= **各自独立键**整键清空（习惯**含全部打卡**）；
///   日程、睡眠、预算与订阅各自按独立键整键清空。
Future<StorageClearResult> dispatchModuleClear(
  StorageService service,
  ModuleKey m,
) async {
  switch (m) {
    case ModuleKey.ledger:
      return service.clearEnvelopeCollection('ledgerEntries');
    case ModuleKey.completedTodos:
      return service.clearCompletedTodos();
    case ModuleKey.items:
      return service.clearEnvelopeCollection('items');
    case ModuleKey.weights:
      return service.clearEnvelopeCollection('weights');
    case ModuleKey.notes:
      return service.clearNotes();
    case ModuleKey.habits:
      return service.clearHabits();
    case ModuleKey.schedule:
      return service.clearSchedule();
    case ModuleKey.sleep:
      return service.clearSleep();
    case ModuleKey.ledgerBudget:
      return service.clearLedgerBudget();
  }
}

/// **storage 层实装**的数据清空（C-8 `DataClear`）。
///
/// ⚠️ **模块级清空不写 clearAll 的 journal**（JS 无模块级 journal；作用域 = 单键）：
///   失败即**原样保留** + 如实报错。
/// ⚠️ **清空全部** = `StorageService.clearAll()`（**持久 undo journal**，D-221）。
///
/// v10 清空当前对话和归档，密钥仅在 AI 连接页单独删除。
class StorageDataClear implements DataClear {
  /// 构造清空器。
  ///
  /// [onCleared] = 清空**成功后**执行的回调。
  StorageDataClear({required this.service, this.onCleared});

  /// 存储编排层。
  final StorageService service;

  /// 清空成功后的回调（失败不改变清空结论）。
  final Future<void> Function()? onCleared;

  /// 清空单个模块（**只清自己那一个域**；AUX-AC-14）。
  @override
  Future<ClearResult> clearModule(ModuleKey m) async {
    final result = await dispatchModuleClear(service, m);
    if (!result.ok) {
      return ClearResult(ok: false, reason: result.reason);
    }
    return const ClearResult(ok: true);
  }

  /// 清空全部（保留密钥；**持久 undo journal**）。
  @override
  Future<ClearResult> clearAll() async {
    final result = await clearAllDetailed();
    if (!result.ok) {
      return ClearResult(ok: false, reason: result.reason);
    }
    return const ClearResult(ok: true);
  }

  /// 清空全部（**带完整结果**：状态 + 失败项）。
  ///
  /// ⚠️ **为什么多一个口**：[ClearResult] 是**冻结契约**（只有 ok + reason），
  ///   而设置层要按 `status`（`busy` / `recoveryRequired` / `outcomeUnknown` /
  ///   `failed`）给**可读中文文案** → 这里补一个**带完整结果**的口，
  ///   契约方法 [clearAll] 仍按冻结形态返回。
  Future<StorageClearResult> clearAllDetailed({
    Future<StorageClearResult> Function(Future<StorageClearResult> Function())?
    withHistoryLock,
  }) async {
    final result = await service.clearAll(withHistoryLock: withHistoryLock);
    if (result.ok) {
      // ⚠️ **密钥内存缓存同步**（F9）：盘上已删 → 缓存也要清（否则界面还显示掩码）。
      await onCleared?.call();
    }
    return result;
  }
}
