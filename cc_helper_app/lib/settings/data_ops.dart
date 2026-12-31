// ============================================================================
// settings/data_ops.dart —— 设置页「数据」组的动作（导出 / 恢复 / 清空）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2「数据」组
//       + docs/android/architecture/development-plan.md §3 C-8（备份导出与清空契约）
//       + requirements/overview.md OV-6（不可逆操作必须显式确认，确认文案写清范围）
//
// 【归属说明（批 7 · client-data-b7）】
//   · 导出 = `StorageService.exportBackup()` 的 业务及设置信封（**不含密钥**），
//     通道由 **C-8 `BackupExporter` 实装**（剪贴板 / `share_plus` 系统分享 /
//     SAF 文件保存），通道选择与执行都在本层，导出本体由存储层统一生成。
//   · 清空全部 = `StorageService.clearAll()`（含对话与归档、保留密钥；
//     **持久 undo journal**，D-221 协议已落 storage 层）；
//   · 模块级清空按 `ModuleKey` 的九个值分派，由 storage 层执行。
//   · ⚠️ **模块级清空不写 clearAll 的 journal**（JS 无模块级 journal；
//     作用域 = 单键；失败即原样保留 + 如实报错）。
//
// 【枚举归一（批 7 · D-B7-03）】
//   批 3 存在 `ClearScope`（设置层）与 `ModuleKey`（C-8 契约）**两套同义枚举**
//   → 迟早漂移。现**只留 `ModuleKey` 一套**（C-8 冻结的那套），
//   `ClearScope` **已删除**（不再有第二个清空域枚举）。
//
// 【纪律】
//   · 一切写走 storage 层（快照回滚 / journal 回滚）；**失败不假报成功**（OV-2）；
//   · 清空**只清自己那一个域**（其余模块与密钥不受影响，AUX-AC-14）；
//   · **取消 = 什么都不做**（AUX-AC-07）。
// ============================================================================

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/chat_history.dart';
import '../agent/cross_domain.dart';
import '../agent/persisted_data.dart';
import '../chat/chat_controller.dart'
    show chatHistoryProvider, storageSessionProvider;
import '../storage/backup.dart';
import '../records/record_image_cleanup.dart';
import '../records/record_image_store.dart';
import '../storage/chat_backup.dart';
import '../storage/envelope.dart' show StorageKeys;
import '../storage/raw_store.dart' show RawReadState, sameRaw;
import '../storage/storage_service.dart';
import 'key_store.dart';

/// 清空结果（**如实上报**，不谎报完成）。
class ClearOutcome {
  /// 构造清空结果。
  const ClearOutcome({required this.ok, this.reason, this.removed});

  /// 是否成功。
  final bool ok;

  /// 失败原因（成功时为 null）。
  final String? reason;

  /// 清掉的条数（**如实上报**，不编造）。
  final int? removed;
}

/// 导出结果（业务及设置信封；todo 读失败 → 整体导出失败，C-1）。
class ExportOutcome {
  /// 构造导出结果。
  const ExportOutcome({
    this.missingImages = const [],
    required this.ok,
    this.json,
    this.reason,
    this.reasonCode,
    this.chatTruncated = false,
    this.chatTextTruncated = false,
    this.chatListTruncated = false,
    this.chatArchiveTruncation = ChatArchiveTruncation.none,
  });

  /// 是否成功。
  final bool ok;

  /// 缺失图片所关联的记录，仅供用户确认救援范围。
  final List<String> missingImages;

  /// 24 键 JSON 文本（成功时非空）。
  final String? json;

  /// 失败原因（成功时为 null）。
  final String? reason;

  /// 供用户展开查看的故障码。
  final String? reasonCode;

  /// 本次导出的对话是否因正文、条数或体积上限被截断。
  final bool chatTruncated;

  /// 单条正文超过上限，实际发生了文字截断。
  final bool chatTextTruncated;

  /// 因条数或体积限制丢弃整条消息。
  final bool chatListTruncated;

  /// 与活动对话分开提示归档话题因体积超限而部分或全部未包含。
  final ChatArchiveTruncation chatArchiveTruncation;

  /// 是否需要另行提示归档话题体积超限。
  bool get chatArchivesTruncated =>
      chatArchiveTruncation != ChatArchiveTruncation.none;

  /// 手动导出与自动备份共用的提示。未超限时不追加文案。
  String? get archiveNotice => archiveMessage(chatArchiveTruncation);

  /// 导出回执与读取旧文件时使用相同说明。
  static String? archiveMessage(ChatArchiveTruncation range) => switch (range) {
    ChatArchiveTruncation.none => null,
    ChatArchiveTruncation.partial => '部分归档话题因体积未包含在备份中。',
    ChatArchiveTruncation.all => '归档话题因体积未包含在备份中。',
  };
}

typedef _ArchiveReport = ({
  int originalCount,
  bool indexMismatch,
  bool messagesTruncated,
});

/// 预检与恢复共用的只读结果。元数据计入键数，逐键清单只列可覆盖的数据。
class RestoreOutcome {
  const RestoreOutcome._(
    this._result,
    this.reasonCode,
    this._archives, {
    this.imagesCleaned = true,
    this.missingImageCount = 0,
  });

  /// 业务恢复成功后，文件回收可能需要冷启动重试。
  final bool imagesCleaned;

  /// 救援包中未能导出的图片引用数。
  final int missingImageCount;

  final StorageRestoreResult _result;
  final _ArchiveReport? _archives;

  /// 本阶段是否成功。预检成功时各键仍待确认。
  bool get ok => _result.ok;

  /// 备份原始键数，含版本和导出时间。
  int get keyCount => _result.keyCount;

  /// 老备份未记录导出时间时为 null。
  DateTime? get exportedAt => _result.exportedAt;

  /// 各数据键的状态、条数和截断标记。失败时不会报告成功条数。
  Map<String, RestoreEntry> get entries => _result.entries;

  /// 仅预检通过且确实包含活动对话时，才需要检查在途轮次。
  bool get willRestoreChat =>
      ok && entries['chat']?.status == RestoreStatus.validated;

  /// 供页面按本次实际覆盖范围刷新，缺键、回滚或仅预检时都不刷新。
  bool restored(String key) =>
      ok && entries[key]?.status == RestoreStatus.restored;

  /// 失败原因码，供调用方区分处理。
  final String? reasonCode;

  /// 失败键。文件格式、整库故障等不归属于单键的错误为 null。
  String? get failedKey => _result.failedKey;

  /// 只有存储层逐键确认已恢复快照时才为真。
  bool get rolledBack => _result.rolledBack;

  /// 仅展示已知数据域的名称，不回显文件中的未知键名或原始报文。
  static String _label(String? key) => switch (key) {
    'exportedAt' => '导出时间',
    'threshold' => '临期阈值',
    'notify' => '通知开关',
    'dnd' => '免打扰开关',
    'analytics' => '统计开关',
    'categories' => '物品分类',
    'items' => '物品',
    'weights' => '体重',
    'weightSettings' => '体重设置',
    'ledgerEntries' => '记账',
    'todo' => '待办',
    'personalMemory' => '个人记忆',
    'preferences' => '偏好',
    'weeklySummaries' => '周摘要',
    'notes' => '笔记',
    'habits' => '习惯与打卡',
    'schedule' => '日程',
    'sleep' => '睡眠',
    'ledgerBudget' => '预算与订阅',
    'scheduledTasks' => '定时任务',
    'crossDomainLinks' => '联动记录',
    'chat.archives' => '归档话题',
    'chat' => '对话历史',
    'settings' => '应用设置',
    _ => '备份数据',
  };

  /// 用户可见的整库失败说明。未验证回滚成功时绝不承诺数据原样保留。
  String? get reason {
    if (ok) return null;
    final label = _label(failedKey);
    final message = switch (reasonCode) {
      'invalidImage' => '备份中的图片 $failedKey 缺失、损坏或格式不符，请更换备份后重试。',
      'invalidBackup' => '请选择有效的 JSON 备份文件。',
      'badVersion' => '备份版本无法识别，拒绝恢复。',
      'futureVersion' => '备份版本较新，拒绝恢复。',
      'unknownKey' => '备份含有无法识别的数据项，拒绝恢复。',
      'emptyBackup' => '备份中没有可恢复的数据。',
      'invalidKey' => '$label损坏或版本不兼容，拒绝恢复。',
      'missingHandler' => '$label的恢复功能不可用，拒绝恢复。',
      'busy' => '正在维护数据，请稍后再试。',
      'recoveryRequired' => '本机数据处于待恢复状态，无法导入。',
      'mainReadFailed' => '本机数据读不出来，无法开始恢复。',
      'transactionUnavailable' => '本机存储暂不可用，无法确认恢复结果。',
      'snapshotPending' => '本机有尚未处理的恢复快照，无法开始恢复。请检查存储空间并重新打开应用重试。',
      'snapshotReadFailed' => '无法读取本机数据以创建快照，未开始恢复。',
      'snapshotUnsupported' => '本机数据无法完整保存为快照，未开始恢复。',
      'snapshotWriteFailed' => '本机快照保存失败，未开始恢复。',
      'snapshotVerifyFailed' => '本机快照校验失败，未开始恢复。',
      'snapshotCleanupFailed' => '恢复快照清理失败，本次恢复未完成。',
      'snapshotCommitUnknown' => '暂时无法确认恢复是否完成，已暂停读写。请检查存储空间并重新打开应用核对。',
      'mainWriteFailed' => '本机主数据写入失败。',
      'prefsWriteFailed' => '本机设置副本写入失败。',
      'writeFailed' => '$label写入失败。',
      'chatArchivesReadFailed' => '本机归档列表读不出来，无法合并。',
      'crossDomainLinksReadFailed' => '本机联动记录读不出来，无法合并。',
      'crossDomainLinksVerifyFailed' => '联动记录写入后核对失败。',
      'crossDomainLinksLimitExceeded' =>
        '已决联动记录合并后超过 ${PersistedCrossDomainLinkRepository.maxRecords} 条上限，请减少要合并的已决记录后重试。',
      'rollbackFailed' => '恢复失败，回滚也未完成。本机数据可能不完整，已保留快照。',
      _ => '备份恢复未完成。',
    };
    return rolledBack ? '$message已回滚，本机数据未改动。' : message;
  }

  /// 预检时列出可恢复条数，提交后列出实际条数。缺失和合法空表分开呈现。
  List<String> get lines => <String>[
    if (missingImageCount > 0) '救援备份缺少 $missingImageCount 张图片，恢复后这些图片将不可用。',
    if (!imagesCleaned) '部分旧图片未能清理，请重新打开应用后重试。',
    for (final item in entries.entries)
      '${_label(item.key)}：${_description(item.key, item.value)}',
  ];

  String _archiveDescription(RestoreEntry entry) {
    final report = _archives!;
    final count = entry.count;
    final done = entry.status == RestoreStatus.restored;
    final parts = <String>[
      if (count == 0)
        '备份中没有可恢复的归档话题，本机归档话题未改动'
      else if (done)
        '已恢复 $count 个，本机其余归档话题保留'
      else
        '$count 个（与本机同 id 的话题会被覆盖，其余本机归档话题保留）',
      if (count < report.originalCount)
        '备份共 ${report.originalCount} 个，受数量或体积限制，只恢复最新 $count 个',
      if (report.messagesTruncated) '本次导入已截断部分消息或消息列表',
      if (report.indexMismatch)
        done && count > 0 ? '备份的归档索引与内容不一致，已按内容恢复' : '备份的归档索引与内容不一致，以内容为准',
    ];
    return parts.join('。');
  }

  String _description(String key, RestoreEntry entry) {
    switch (entry.status) {
      case RestoreStatus.missing:
        return StorageRestoreResult.missingMessage;
      case RestoreStatus.failed:
        if (key == failedKey) return reason!;
        if (rolledBack) return '未恢复，已回滚';
        return reasonCode == 'rollbackFailed' ||
                reasonCode == 'transactionUnavailable' ||
                reasonCode == 'snapshotCommitUnknown'
            ? '恢复结果无法确认'
            : '整份备份未恢复';
      case RestoreStatus.validated:
      case RestoreStatus.restored:
        if (key == 'chat.archives') return _archiveDescription(entry);
        final prefix = entry.status == RestoreStatus.restored ? '已恢复 ' : '';
        // 只报告本次清洗发生的变化，不追溯原包导出前的历史。
        final suffix = key != 'chat'
            ? ''
            : switch ((_result.chatListTruncated, _result.chatTextTruncated)) {
                (true, true) => '（本次导入已截断消息列表和部分消息正文）',
                (true, false) => '（本次导入已截断消息列表）',
                (false, true) => '（本次导入已截断部分消息正文）',
                (false, false) => '（本次导入未截断消息列表）',
              };
        return '$prefix${entry.count} 条$suffix';
    }
  }
}

/// 恢复和对话页共用同一条历史写链。非持久化的测试替身没有恢复能力，
/// 这时含对话键的包会在预检阶段被拒绝，不能临时另建一个历史源。
final Provider<DataOps> restoreDataOpsProvider = Provider<DataOps>((ref) {
  final history = ref.watch(chatHistoryProvider);
  return DataOps(
    session: ref.watch(storageSessionProvider),
    images: ref.watch(recordImageStoreProvider),
    keyStore: ref.watch(fileKeyStoreProvider),
    chatHistory: history is PersistedChatHistorySource ? history : null,
  );
});

/// 设置页「数据」组的动作通道。
class DataOps {
  /// 构造动作通道。恢复和清空在 [chatHistory] 上串行处理。
  DataOps({
    required this.session,
    required this.keyStore,
    this.chatHistory,
    this.images,
  });

  /// 记录图片的本地存储。
  final RecordImageStore? images;

  /// 从对话页的 Provider 注入，恢复时只接受本会话的活动对话键。
  final PersistedChatHistorySource? chatHistory;

  /// 存储会话。
  final StorageSession session;

  /// 密钥实现，独立于数据清空。
  final FileKeyStore keyStore;

  /// 存储编排层。
  StorageService get storage => session.service;

  RecordImageCleanup? get _cleanup =>
      images == null ? null : RecordImageCleanup(storage, images!);

  /// 导出器（**C-8 三通道实装**；剪贴板 / 系统分享 / SAF 文件保存）。
  StorageBackupExporter get exporter => StorageBackupExporter(service: storage);

  /// 数据清除与密钥管理独立。
  StorageDataClear get clearer => StorageDataClear(service: storage);

  /// 导出备份（**不含密钥**；todo / 日程 / 睡眠 / 对话历史 / 偏好 / 周摘要 /
  /// 预算与订阅 / 定时任务 / 联动记录 / 归档话题读失败 → 整体失败）。
  Future<ExportOutcome> exportBackup({bool rescue = false}) async {
    final result = rescue
        ? await storage.exportRescueBackup()
        : await storage.exportBackup();
    if (!result.ok || result.json == null) {
      return ExportOutcome(
        ok: false,
        missingImages: result.missingImages,
        reason: _exportReason(result.reason),
        reasonCode: result.reason,
      );
    }
    return ExportOutcome(
      ok: true,
      missingImages: result.missingImages,
      json: result.json,
      chatTruncated: result.chatTruncated,
      chatTextTruncated: result.chatTextTruncated,
      chatListTruncated: result.chatListTruncated,
      chatArchiveTruncation: result.chatArchiveTruncation,
    );
  }

  /// 只从系统文件选择器读取。取消时两项都为空，空串仍交给 JSON 预检。
  Future<({String? json, String? error})> pickBackupFile() async {
    final read = await readDocumentViaSaf();
    if (read.cancelled) return (json: null, error: null);
    if (read.ok) return (json: read.json, error: null);
    final message = switch (read.reason) {
      'busy' => '正在读取另一份备份，请稍后重试。',
      'pickerUnavailable' || 'missingPlugin' => '无法打开系统文件选择器。',
      'invalidDocument' || 'invalidResponse' => '文件选择器没有返回可读取的备份文件。',
      'permissionDenied' => '没有权限读取备份文件，请重新选择。',
      'invalidUtf8' => '备份文件不是有效的 UTF-8 文本。',
      'tooLarge' => '备份超过 64 MiB，无法直接导入。原记录未改动。',
      'insufficientMemory' => '可用内存不足，无法读取这份备份。',
      'activityDestroyed' => '备份读取中断，请重新选择文件。',
      _ => '读取备份文件失败，请重新选择。',
    };
    return (json: null, error: message);
  }

  /// 只预检 SAF 返回的原文，摘要按实际可恢复条数计算，不读取或写入本机数据。
  Future<RestoreOutcome> inspectBackupJson(String json) =>
      _processBackup(decodeBackupJson(json), commit: false);

  /// 用户确认后传入同一份原文。存储层在写队列中重新校验，再做快照和提交。
  Future<RestoreOutcome> restoreBackup(String json) =>
      _processBackup(decodeBackupJson(json), commit: true);

  /// 供自动备份目录检查复用，避免再次解码大图片所在的 JSON。
  Future<bool> canRestore(Map<String, dynamic> data) async =>
      (await _processBackup(data, commit: false)).ok;

  Future<RestoreOutcome> _processBackup(
    Map<String, dynamic>? decoded, {
    required bool commit,
  }) async {
    final history = chatHistory;
    // 校验摘要与写失败的细分原因只属于本次请求。
    final links = _LinkRestore(storage);
    final archives = ChatArchivesRestoreHandler(storage);
    final active =
        history != null &&
            identical(history.rawStore, storage.rawStore) &&
            history.key == StorageKeys.chat
        ? history
        : null;
    final handlers = <String, RestoreHandler>{
      'chat.archives': archives.handler,
      if (active != null)
        'chat': RestoreHandler.chat(
          active.restoreFromBackup,
          withHistoryLock: active.withRestoreLock<StorageRestoreResult>,
        ),
      PersistedCrossDomainLinkRepository.envelopeKey: links.handler,
    };
    final cleanup = commit ? _cleanup : null;
    final prepared = await cleanup?.prepare() ?? true;
    final result = commit
        ? await storage.restoreBackup(decoded, handlers)
        : await storage.inspectBackup(decoded, handlers);
    final cleaned = !result.ok || (await cleanup?.finish() ?? true) && prepared;
    if (commit && active != null) await active.writesDone;
    // 快照清理或回滚失败优先报告，不能误报「本机数据未改动」。
    return RestoreOutcome._(
      result,
      switch (result.reason) {
        'writeFailed' => archives._failure ?? links.failure ?? result.reason,
        'invalidKey' when result.failedKey == 'crossDomainLinks' =>
          links.failure ?? result.reason,
        _ => result.reason,
      },
      archives._report,
      missingImageCount: result.ok
          ? (decoded?['missingImages'] as int? ?? 0)
          : 0,
      imagesCleaned: cleaned,
    );
  }

  /// 清空业务数据、对话及归档，保留密钥与应用配置。
  Future<ClearOutcome> clearAll() async {
    final cleanup = _cleanup;
    if (cleanup != null && !await cleanup.prepare()) {
      return const ClearOutcome(
        ok: false,
        reason: '无法登记待清理的记录图片，数据未清空。请重试。',
      );
    }
    final history = chatHistory;
    final result = await clearer.clearAllDetailed(
      withHistoryLock: history == null
          ? null
          : history.withRestoreLock<StorageClearResult>,
    );
    if (!result.ok) {
      return ClearOutcome(
        ok: false,
        reason: _clearReason(result.status, result.reason),
      );
    }
    return ClearOutcome(
      ok: true,
      reason: (await cleanup?.finish() ?? true)
          ? null
          : '业务数据已清空，部分记录图片未能清理。',
    );
  }

  /// 模块级清空（**只清自己那一个域**；AUX-AC-14）。
  ///
  /// ⚠️ **调用 storage 层**（不再走工具层仓储端口）——模块级清空的事务 /
  ///   回滚纪律**只有一处实现**（`StorageService.clearEnvelopeCollection` /
  ///   `clearCompletedTodos`）。
  /// ⚠️ **分派也只一处**（批 7 · F10）：`dispatchModuleClear` 是**唯一**的
  ///   `ModuleKey → 存储动作` 映射（C-8 适配器与设置层共用 → 禁两套漂移）。
  Future<ClearOutcome> clearModule(ModuleKey module) async {
    final cleanup =
        const {
          ModuleKey.items,
          ModuleKey.ledger,
          ModuleKey.completedTodos,
          ModuleKey.schedule,
        }.contains(module)
        ? _cleanup
        : null;
    final prepared = await cleanup?.prepare() ?? true;
    final result = await dispatchModuleClear(storage, module);
    if (!result.ok) {
      return ClearOutcome(ok: false, reason: _moduleClearReason(result.reason));
    }
    return ClearOutcome(
      ok: true,
      removed: result.reportCount,
      reason: (await cleanup?.finish() ?? true) && prepared
          ? null
          : '记录已清除，部分图片未能清理。',
    );
  }

  /// 导出失败原因（**可读中文，不回显内部报文**）。
  static String _exportReason(String? reason) {
    switch (reason) {
      case 'settingsReadFailed':
        return '应用设置读取失败，导出没完成。';
      case 'todoReadFailed':
        return '待办数据读不出来，导出没完成（没有拿空数据冒充完整备份）。';
      case 'personalMemoryReadFailed':
        return '个人记忆读不出来，导出没完成。';
      case 'imageReadFailed':
        return '有图片无法读取，备份未完成。';
      case 'backupTooLarge':
        return '备份超过 64 MiB，未生成无法重新导入的文件。请减少历史记录或图片后重试。';
      case 'chatReadFailed':
        return '对话历史读不出来，导出没完成。';
      case 'chatArchivesReadFailed':
        return '归档话题读不出来，导出没完成。';
      case 'itemsReadFailed':
        return '物品记录损坏，导出没完成。';
      case 'mainReadFailed':
        return '数据读不出来，导出没完成。';
      case 'notesReadFailed':
        return '笔记读不出来，导出没完成。';
      case 'habitsReadFailed':
        return '习惯读不出来，导出没完成。';
      case 'scheduleReadFailed':
        return '日程读不出来，导出没完成。';
      case 'sleepReadFailed':
        return '睡眠记录读不出来，导出没完成。';
      case 'preferencesReadFailed':
        return '偏好读不出来，导出没完成。';
      case 'weeklySummariesReadFailed':
        return '周摘要读不出来，导出没完成。';
      case 'ledgerBudgetReadFailed':
        return '预算与订阅读不出来，导出没完成。';
      case 'scheduledTasksReadFailed':
        return '定时任务读不出来，导出没完成。';
      case 'crossDomainLinksReadFailed':
        return '联动记录读取失败或已决记录超过 ${PersistedCrossDomainLinkRepository.maxRecords} 条，导出没完成。';
      case 'busy':
        return '正在维护数据，请稍后再试。';
      case 'recoveryRequired':
        return '数据处于待恢复状态，导出没完成。';
      case null:
        return '导出没完成。';
      default:
        return '导出没完成，请检查存储空间后重试。';
    }
  }

  /// 清空全部失败原因（**可读中文**）。
  static String _clearReason(String status, String reason) {
    switch (status) {
      case 'busy':
        return '正在维护数据，请稍后再试。';
      case 'recoveryRequired':
        return '数据处于待恢复状态，这次清空没完成。';
      case 'outcomeUnknown':
        return '这次清空的结果没能确认，请打开应用重试一次。';
      case 'failed':
        return '清空没完成（$reason）。';
      default:
        return '清空没完成。';
    }
  }

  /// 模块级清空失败原因（**可读中文**；**不谎报完成**）。
  static String _moduleClearReason(String? reason) {
    switch (reason) {
      case 'notWritable':
        return '数据现在写不进去（读不出来或正在维护），这次没清。';
      case 'readFailed':
        return '待办数据读不出来，这次没清。';
      case 'saveFailed':
        return '这次没清成，数据原样保留（保存失败）。';
      case null:
        return '这次没清成，数据原样保留。';
      default:
        return '这次没清成，数据原样保留（$reason）。';
    }
  }
}

/// 一次导入的归档处理器。只在编排已持有写队列、目录事务和快照时写入。
class ChatArchivesRestoreHandler {
  /// 注入与整库恢复相同的存储服务。
  ChatArchivesRestoreHandler(this._storage);

  final StorageService _storage;
  _ArchiveReport? _report;
  String? _failure;

  /// 预检不碰本机数据。只交给快照实际要写入的 id，含可能尚未存在的文件。
  RestoreHandler get handler => RestoreHandler(
    validate: (raw) {
      final plan = prepareChatArchivesRestore(raw);
      if (plan == null) return null;
      _report = (
        originalCount: plan.originalCount,
        indexMismatch: plan.indexMismatch,
        messagesTruncated: plan.messagesTruncated,
      );
      return RestoreValue(
        plan,
        plan.archives.length,
        truncated:
            plan.messagesTruncated || plan.archives.length < plan.originalCount,
        archiveIds: [for (final topic in plan.archives) topic['id'] as String],
      );
    },
    write: (value) => _write(value as ChatArchivesRestore),
  );

  Future<bool> _write(ChatArchivesRestore plan) async {
    if (plan.archives.isEmpty) return true;
    final store = _storage.rawStore;
    _failure = 'chatArchivesReadFailed';
    final read = await store.read(StorageKeys.chatArchiveIndex);
    if (read.state == RawReadState.ioError) return false;
    final raw = read.value;
    final local = read.state == RawReadState.absent
        ? <String, Map<String, dynamic>>{}
        : parseChatArchiveIndex(raw is String ? jsonDecode(raw) : raw);
    if (local == null) return false;
    final sessions = mergeChatArchiveIndex(plan.sessions, local);
    _failure = null;

    // 先写所有正文，最后一次性发布重建后的索引，避免暴露没有正文的行。
    for (final (i, topic) in plan.archives.indexed) {
      final saved = await store.write(
        StorageKeys.chatArchiveKey(topic['id'] as String),
        jsonEncode(<String, dynamic>{
          'version': kChatArchiveBackupVersion,
          ...topic,
          'createdAt': plan.sessions[i]['createdAt'],
        }),
      );
      if (!saved) return false;
    }
    return store.write(
      StorageKeys.chatArchiveIndex,
      jsonEncode(<String, dynamic>{
        'version': kChatArchiveBackupVersion,
        'sessions': sessions,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }
}

/// 一次导入内的联动处理器。按 id 合并后一次落盘，不执行联动规则或创建待办。
class _LinkRestore {
  _LinkRestore(this._storage);

  static const String _key = PersistedCrossDomainLinkRepository.envelopeKey;
  final StorageService _storage;
  String? failure;

  RestoreHandler get handler => RestoreHandler(
    validate: (raw) {
      final links = parseCrossDomainLinksStrict(raw);
      if (links == null) return null;
      if (exceedsLinkHistoryLimit(links.values)) {
        failure = 'crossDomainLinksLimitExceeded';
        return null;
      }
      return RestoreValue(links, links.length);
    },
    write: (_) async => false, // 未提供事务私有主库时禁止写入。
    writeMain: (value, db) => _write(value as Map<String, CrossDomainLink>, db),
  );

  Future<bool> _write(
    Map<String, CrossDomainLink> incoming,
    Map<String, dynamic> db,
  ) async {
    if (incoming.isEmpty) return true;
    // 这里已在目录事务中，主信封刚经存储层重读。把原记录独立解码，避免被
    // 仓储的原地改动影响核对，也不能用空数组掩盖本机损坏的联动键。
    failure = 'crossDomainLinksReadFailed';
    final before = db.containsKey(_key)
        ? parseCrossDomainLinksStrict(db[_key])
        : <String, CrossDomainLink>{};
    if (before == null) return false;
    final expected = <String, CrossDomainLink>{...before, ...incoming};
    if (exceedsLinkHistoryLimit(expected.values)) {
      failure = 'crossDomainLinksLimitExceeded';
      return false;
    }
    failure = null;
    // 已在恢复事务内。一次写入完整合并结果，避免逐条写整库和中途裁剪。
    db[_key] = [for (final link in expected.values) link.toJson()];
    if (!await _storage.save(db, quiet: true)) return false;

    // 在释放快照前回读主信封，逐 id 核对完整内容，任一不符即整库回滚。
    failure = 'crossDomainLinksVerifyFailed';
    final read = await _storage.rawStore.read(StorageKeys.main);
    if (read.state != RawReadState.present) return false;
    final raw = read.value;
    final saved = raw is String ? jsonDecode(raw) : raw;
    if (saved is! Map) return false;
    final actual = parseCrossDomainLinksStrict(saved[_key]);
    if (actual == null) return false;
    if (actual.length != expected.length) return false;
    for (final link in expected.values) {
      if (!sameRaw(actual[link.id]?.toJson(), link.toJson())) return false;
    }
    failure = null;
    return true;
  }
}

/// 导出 JSON 的**字节数**（展示用；长 JSON 的剪贴板限制归真机矩阵 AF-5）。
int exportJsonLength(String json) => utf8.encode(json).length;
