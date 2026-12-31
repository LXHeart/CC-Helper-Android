import 'dart:math' show min;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/auto_backup_store.dart';
import '../storage/storage_session.dart' show storageSessionProvider;
import 'data_ops.dart';
import 'key_store.dart';
import 'settings_store.dart';

/// 自动备份周期，与轻偏好存盘值同名。
enum AutoBackupCycle {
  /// 满一天。
  daily,

  /// 满七天。
  weekly,

  /// 下月同日同一时刻，目标月没有该日时取月末。
  monthly,

  /// 仅由立即备份触发。
  manual;

  /// 选择行沿用轻偏好闭集，与调度读取的周期一致。
  static final List<AutoBackupCycle> options = List.unmodifiable(
    kAutoBackupCycleOptions.map(AutoBackupCycle.values.byName),
  );

  /// 设置页显示名。
  String get label => switch (this) {
    daily => '每天',
    weekly => '每周',
    monthly => '每月',
    manual => '仅手动',
  };

  /// 仅在目录枚举成功后使用。空目录立即到期，时钟回拨不提前触发。
  bool isDue({required DateTime? lastBackupAt, required DateTime now}) {
    if (this == manual) return false;
    if (lastBackupAt == null) return true;
    final last = lastBackupAt.toLocal();
    final due = switch (this) {
      manual => last,
      daily => last.add(const Duration(days: 1)),
      weekly => last.add(const Duration(days: 7)),
      monthly => DateTime(
        last.year,
        last.month + 1,
        min(last.day, DateTime(last.year, last.month + 2, 0).day),
        last.hour,
        last.minute,
        last.second,
        last.millisecond,
        last.microsecond,
      ),
    };
    return !now.isBefore(due);
  }
}

/// 自动备份状态。时间和实际份数只来自私有目录，不在偏好里另存一份。
class AutoBackupStatus {
  const AutoBackupStatus._({
    required this.checkedAt,
    required this.cycle,
    required this.keep,
    required this.temporarySettings,
    this.lastBackupAt,
    this.firstCheckAt,
    this.count,
    this.failure,
    this.invalidCount = 0,
    this.coverageKnown = false,
    this.chatTruncated = false,
    this.chatTextTruncated = false,
    this.chatListTruncated = false,
    this.archiveNotice,
  });

  /// 最近一次检查时间，供状态行按同一时钟展示相对天数。
  final DateTime checkedAt;

  /// 本次检查实际使用的周期。
  final AutoBackupCycle cycle;

  /// 选择行与轻偏好写入使用同一组可选上限。
  static const List<int> retentionOptions = kAutoBackupRetentionCountOptions;

  /// 保留上限。
  final int keep;

  /// 降级为内存偏好时提示仅本次有效。null 表示未能读取设置。
  final bool? temporarySettings;

  /// 最近一份自动备份的本地时间。
  final DateTime? lastBackupAt;

  /// 空目录以第一次检查为起点，不把首次打开视为逾期。
  final DateTime? firstCheckAt;

  /// 已确认的本地份数。读取失败时未知，空目录才是零份。
  final int? count;

  /// 可直接展示的失败原因，不暴露平台报文或文件内容。
  final String? failure;

  /// 不可用的文件单独计数，不参与到期判断。
  final int invalidCount;

  /// 旧版文件缺少裁剪记录时不能承诺完整。
  final bool coverageKnown;

  /// 最近一份的对话历史是否被截断。
  final bool chatTruncated;

  /// 单条正文超过上限，实际发生了文字截断。
  final bool chatTextTruncated;

  /// 因条数或体积限制丢弃整条消息。
  final bool chatListTruncated;

  /// 最近一份备份中因体积遗漏部分或全部归档的说明。
  final String? archiveNotice;

  /// 以实际份数重建状态，应用重启或周期尚未到期也不会丢失。
  bool get cleanupPending => count != null && count! > keep;

  /// 目录不可读时不能把未知状态当作从未备份。
  bool get due =>
      count != null &&
      cycle.isDue(lastBackupAt: lastBackupAt ?? firstCheckAt, now: checkedAt);
}

/// 仅业务快照与手动导出共用会话队列，写包走独立目录。
final autoBackupStoreProvider = Provider<AutoBackupStore>((ref) {
  return AutoBackupStore(
    canRestore: ref.watch(restoreDataOpsProvider).canRestore,
  );
});

/// 在同一应用会话内共享备份状态，页面重建不重复调度。
final autoBackupControllerProvider =
    NotifierProvider<AutoBackupController, AutoBackupStatus?>(
      AutoBackupController.new,
    );

/// 启动或回前台时按周期备份，设置页也可手动触发。
class AutoBackupController extends Notifier<AutoBackupStatus?> {
  /// 测试可注入本地时钟。
  AutoBackupController({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  bool _busy = false;

  @override
  AutoBackupStatus? build() => null;

  /// 保存后按当前时钟重算到期状态。调档本身不生成备份。
  Future<bool> setCycle(AutoBackupCycle cycle) =>
      _saveSetting((prefs) => writeAutoBackupCycle(prefs, cycle.name));

  /// 只改上限。现有文件和实际份数留到下次生成后再滚动更新。
  Future<bool> setRetentionCount(int keep) =>
      _saveSetting((prefs) => writeAutoBackupRetentionCount(prefs, keep));

  Future<bool> _saveSetting(Future<bool> Function(SettingsPrefs) write) async {
    if (_busy || !ref.mounted) return false;
    final current = state;
    if (current == null || current.temporarySettings == null) return false;
    _busy = true;
    try {
      final prefs = await ref.read(settingsPrefsProvider.future);
      if (!ref.mounted) return false;
      final saved = await write(prefs);
      if (!saved || !ref.mounted) return false;
      state = AutoBackupStatus._(
        checkedAt: _clock(),
        cycle: AutoBackupCycle.values.byName(readAutoBackupCycle(prefs)),
        keep: readAutoBackupRetentionCount(prefs),
        temporarySettings: prefs is MemorySettingsPrefs,
        lastBackupAt: current.lastBackupAt,
        firstCheckAt: current.firstCheckAt,
        count: current.count,
        invalidCount: current.invalidCount,
        coverageKnown: current.coverageKnown,
        // 修改设置后按实际份数重算清理提示，保留无关的生成错误。
        failure: switch (current.failure) {
          _pruneError || _cleanupError => null,
          final other => other,
        },
        chatTruncated: current.chatTruncated,
        chatTextTruncated: current.chatTextTruncated,
        chatListTruncated: current.chatListTruncated,
        archiveNotice: current.archiveNotice,
      );
      return true;
    } on Object {
      return false;
    } finally {
      _busy = false;
    }
  }

  /// 仅由前台事件或用户点按触发。离开前台时不再发起生成。
  Future<void> checkDue({
    required bool Function() isForeground,
    bool force = false,
  }) => _check(isForeground: isForeground, force: force);

  /// 单独重试轮转，即使已经到期也不生成新包。
  Future<void> retryCleanup({required bool Function() isForeground}) =>
      _check(isForeground: isForeground, cleanupOnly: true);

  Future<void> _check({
    required bool Function() isForeground,
    bool force = false,
    bool cleanupOnly = false,
  }) async {
    if (_busy || !ref.mounted || !isForeground()) return;
    _busy = true;
    var cycle = AutoBackupCycle.values.byName(kDefaultAutoBackupCycle);
    var keep = kDefaultAutoBackupRetentionCount;
    bool? temporarySettings;
    var error = '自动备份设置读不出来，请稍后重试。';
    AutoBackupResult? files;
    DateTime? firstCheckAt;
    void publish([String? failure]) {
      if (!ref.mounted) return;
      final coverage = files?.coverage;
      state = AutoBackupStatus._(
        checkedAt: _clock(),
        cycle: cycle,
        keep: keep,
        temporarySettings: temporarySettings,
        lastBackupAt: files?.lastBackupAt,
        firstCheckAt: firstCheckAt,
        count: files?.count,
        failure: failure,
        invalidCount: files?.invalidCount ?? 0,
        coverageKnown: coverage != null,
        chatTruncated: coverage != null && (coverage.text || coverage.list),
        chatTextTruncated: coverage?.text ?? false,
        chatListTruncated: coverage?.list ?? false,
        archiveNotice: coverage == null
            ? null
            : ExportOutcome.archiveMessage(coverage.archives),
      );
    }

    try {
      final prefs = await ref.read(settingsPrefsProvider.future);
      if (!ref.mounted || !isForeground()) return;
      cycle = AutoBackupCycle.values.byName(readAutoBackupCycle(prefs));
      keep = readAutoBackupRetentionCount(prefs);
      temporarySettings = prefs is MemorySettingsPrefs;
      error = _directoryError;
      final store = ref.read(autoBackupStoreProvider);
      final listed = cleanupOnly ? await store.prune(keep) : await store.list();
      if (!ref.mounted || !isForeground()) return;
      files = listed;
      if (!listed.ok && listed.reason != 'autoBackupPruneFailed') {
        publish(_directoryError);
        return;
      }
      if (cleanupOnly) {
        publish(listed.ok ? null : _cleanupError);
        return;
      }
      if (listed.lastBackupAt == null && listed.invalidCount == 0 && !force) {
        const firstKey = 'cc_helper.backup_first_check';
        final now = _clock();
        final first = prefs.getInt(firstKey);
        if (first == null || first > now.millisecondsSinceEpoch) {
          firstCheckAt = now;
          await prefs.setInt(firstKey, now.millisecondsSinceEpoch);
        } else {
          firstCheckAt = DateTime.fromMillisecondsSinceEpoch(first);
        }
      }
      if (!ref.mounted || !isForeground()) return;
      publish();
      if (!force && !state!.due) return;
      error = '自动备份生成失败，请重试。';
      final ops = DataOps(
        session: ref.read(storageSessionProvider),
        keyStore: ref.read(fileKeyStoreProvider),
      );
      final exported = await ops.exportBackup();
      if (!ref.mounted) return;
      final json = exported.json;
      if (!exported.ok || json == null || json.isEmpty) {
        publish(exported.reason ?? error);
        return;
      }
      if (!isForeground()) {
        publish('已离开设置页或切到后台，本次自动备份未保存。');
        return;
      }
      // 原文直传到独立备份目录，不再拼装或重读各域。
      error = '自动备份文件写入失败，请检查存储空间后重试。';
      final saved = await store.write(json, keep: keep, now: _clock());
      if (!ref.mounted) return;
      files = saved;
      publish(switch (saved.reason) {
        null => null,
        'autoBackupReadFailed' => _directoryError,
        'autoBackupInvalidKeep' => '自动备份保留份数无效，请重新设置。',
        'autoBackupInvalidTime' => '自动备份时间无效，请检查设备时间。',
        'autoBackupNameConflict' => '同一秒已有自动备份，未覆盖原文件。',
        'autoBackupPruneFailed' => _pruneError,
        _ => error,
      });
    } on Object {
      publish(error);
    } finally {
      _busy = false;
    }
  }

  static const String _cleanupError = '旧备份清理未完成，请重试。';
  static const String _pruneError = '新备份已写入，旧备份未能按保留份数清理。';
  static const String _directoryError = '自动备份目录读不出来，请稍后重试。';
}
