import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/persisted_data.dart';
import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../agent/tools/ledger_tools.dart';
import '../core_logic/sleep/sleep.dart' show sleepFormatDuration;
import '../core_logic/weight/weight.dart';
import '../records/record_image_store.dart';
import '../settings/settings_widgets.dart' show showStrongConfirm;
import '../storage/envelope.dart';
import '../storage/storage_service.dart' show NoteDeletionUndo;
import '../storage/storage_session.dart' show storageSessionProvider;
import '../records/record_image_cleanup.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart';
import 'dc_writes.dart';

/// Everything needed to describe and clean up one deleted data-center record.
class RecordDeletionTarget {
  /// Creates deletion metadata for one record.
  const RecordDeletionTarget({
    required this.name,
    this.restore,
    this.imageNames = const <String>[],
    this.checkinCount = 0,
    this.deviceSleep = false,
  });

  /// User-visible record name used in confirmation copy.
  final String name;

  /// 只插回本条，不回写删除前的整个列表。
  final Future<bool> Function()? restore;

  /// Attached image names eligible for reference-checked cleanup.
  final List<String> imageNames;

  /// All check-in rows belonging to a habit.
  final int checkinCount;

  /// 本机隐藏设备睡眠时，不会删除来源应用中的记录。
  final bool deviceSleep;
}

/// Result of the shared confirm-and-delete flow.
enum RecordDeleteOutcomeKind {
  /// User cancelled the confirmation dialog.
  cancelled,

  /// The record no longer exists.
  missing,

  /// The record could not be read or deleted.
  failed,

  /// The business write succeeded.
  deleted,
}

/// Shared result consumed by the list and detail pages.
class RecordDeleteOutcome {
  /// Creates one deletion outcome.
  const RecordDeleteOutcome(this.kind, [this.message]);

  /// Outcome category.
  final RecordDeleteOutcomeKind kind;

  /// User-readable failure message when [kind] is failed.
  final String? message;

  /// Whether deletion completed successfully.
  bool get deleted => kind == RecordDeleteOutcomeKind.deleted;
}

/// Resolves the user-visible name and related data for a record deletion.
Future<RecordDeletionTarget?> readRecordDeletionTarget(
  WidgetRef ref,
  DataCenterModule module,
  String id,
) async {
  try {
    switch (module) {
      case DataCenterModule.expiry:
        final read = await ref.read(expiryListProvider.future);
        if (read.failed) throw ToolReadException(read.error!);
        final record = _find(read.value!.records, id, (ExpiryRecord r) => r.id);
        if (record == null) return null;
        final repository = ref.read(expiryRepositoryProvider);
        return RecordDeletionTarget(
          restore: repository is PersistedExpiryRepository
              ? repository.captureRow('items', id)
              : () async {
                  if ((await repository.list()).any((row) => row.id == id)) {
                    return false;
                  }
                  final saved = await repository.add(record);
                  return saved.id == id;
                },
          name: record.name,
          imageNames: record.images,
        );
      case DataCenterModule.ledger:
        final read = await ref.read(ledgerListProvider.future);
        if (read.failed) throw ToolReadException(read.error!);
        final record = _find(read.value!.records, id, (LedgerRecord r) => r.id);
        if (record == null) return null;
        final repository = ref.read(ledgerRepositoryProvider);
        return RecordDeletionTarget(
          restore: repository is PersistedLedgerRepository
              ? repository.captureRow('ledgerEntries', id)
              : () async {
                  if ((await repository.list()).any((row) => row.id == id)) {
                    return false;
                  }
                  final saved = await repository.add(record);
                  return saved.id == id;
                },
          name:
              '${directionLabel(record.direction)} · ${formatMoney(record.amountCents)}',
          imageNames: record.images,
        );
      case DataCenterModule.todo:
        final read = await ref.read(todoListProvider.future);
        if (read.failed) throw ToolReadException(read.error!);
        final record = _find(read.value!, id, (TodoRecord r) => r.id);
        if (record == null) return null;
        final store = ref.read(todoCommandsProvider).store;
        final task = (await store.loadState()).tasks
            .where((row) => row['id'] == id)
            .firstOrNull;
        return RecordDeletionTarget(
          restore: task == null
              ? null
              : () async =>
                    (await store.mutate(
                      (rows) => rows.any((row) => row['id'] == id)
                          ? null
                          : [...rows, task],
                    ))['ok'] ==
                    true,
          name: record.title,
          imageNames: record.images,
        );
      case DataCenterModule.weight:
        final read = await ref.read(weightListProvider.future);
        if (read.failed) throw ToolReadException(read.error!);
        final data = read.value!;
        final record = _find(data.entries, id, (WeightEntry e) => e.id);
        if (record == null) return null;
        final value = weightFromGrams(record.grams, data.unit);
        final name = value == null
            ? record.dateKey
            : '${value.toStringAsFixed(data.unit == 'lb' ? 2 : 1)} '
                  '${_unitShort(data.unit)}';
        final repository = ref.read(weightRepositoryProvider);
        return RecordDeletionTarget(
          restore: repository is PersistedWeightRepository
              ? repository.captureRow('weights', id)
              : () async {
                  if ((await repository.list()).any((row) => row.id == id)) {
                    return false;
                  }
                  final saved = await repository.add(record);
                  return saved.id == id;
                },
          name: name,
        );
      case DataCenterModule.notes:
        final read = await ref.read(notesListProvider.future);
        if (read.failed) throw ToolReadException(read.error!);
        final record = _find(read.value!, id, (Note n) => n.id);
        if (record == null) return null;
        return RecordDeletionTarget(name: noteDisplayTitle(record));
      case DataCenterModule.habits:
        final read = await ref.read(habitsListProvider.future);
        if (read.failed) throw ToolReadException(read.error!);
        final data = read.value!;
        final record = _find(data.habits, id, (Habit h) => h.id);
        if (record == null) return null;
        var checkinCount = 0;
        for (final checkin in data.checkins) {
          if (checkin.habitId == id) checkinCount += 1;
        }
        final store = ref.read(habitsCommandsProvider).store;
        final checks = data.checkins.where((row) => row.habitId == id).toList();
        return RecordDeletionTarget(
          restore: () async =>
              (await store.mutate(
                (rows, logs) => rows.any((row) => row.id == id)
                    ? null
                    : (
                        habits: [...rows, record],
                        checkins: [...logs, ...checks],
                      ),
              ))['ok'] ==
              true,
          name: record.name,
          checkinCount: checkinCount,
        );
      case DataCenterModule.schedule:
        final read = await ref.read(scheduleListProvider.future);
        if (read.failed) throw ToolReadException(read.error!);
        final record = _find(read.value!, id, (ScheduleEvent e) => e.id);
        if (record == null) return null;
        final store = ref.read(scheduleCommandsProvider).store;
        return RecordDeletionTarget(
          restore: () async =>
              (await store.mutate(
                (rows) =>
                    rows.any((row) => row.id == id) ? null : [...rows, record],
              ))['ok'] ==
              true,
          name: record.title,
          imageNames: record.images,
        );
      case DataCenterModule.sleep:
        final read = await ref.read(sleepListProvider.future);
        if (read.failed) throw ToolReadException(read.error!);
        final record = _find(read.value!.entries, id, (SleepEntry e) => e.id);
        if (record == null) return null;
        final repository = ref.read(sleepRepositoryProvider);
        if (repository is PersistedSleepRepository) {
          final store = repository.storage.sleepStore;
          final raw = (await store.loadState()).records
              .where((row) => row.id == id)
              .firstOrNull;
          if (raw == null) return null;
          return RecordDeletionTarget(
            name: '${sleepFormatDuration(record.minutes)}（${record.dateKey}）',
            deviceSleep: record.source == RecordSource.device,
            restore: () async =>
                (await store.mutate(
                  (rows) =>
                      rows.any((row) => row.id == id) ? null : [...rows, raw],
                ))['ok'] ==
                true,
          );
        }
        return RecordDeletionTarget(
          restore: () async {
            if ((await repository.list()).any((row) => row.id == id)) {
              return false;
            }
            final saved = await repository.add(record);
            return saved.id == id;
          },
          name: '${sleepFormatDuration(record.minutes)}（${record.dateKey}）',
        );
    }
  } on Object {
    throw const ToolReadException('读取记录失败，未删除。请重试。');
  }
}

/// Deletes one record through its owning command or repository.
///
/// Returns `null` on success, otherwise a user-readable failure message.
Future<String?> deleteDataCenterRecord(
  WidgetRef ref,
  DataCenterModule module,
  String id,
) async {
  try {
    switch (module) {
      case DataCenterModule.expiry:
        final ok = await ref.read(expiryRepositoryProvider).remove(id);
        return ok ? null : '这件物品已经不在了，删除没落上。';
      case DataCenterModule.ledger:
        final ok = await ref.read(ledgerRepositoryProvider).remove(id);
        return ok ? null : '这笔记账已经不在了，删除没落上。';
      case DataCenterModule.todo:
        final outcome = await ref.read(todoCommandsProvider).delete(id);
        return outcome.ok ? null : todoReasonText(outcome.reason);
      case DataCenterModule.weight:
        final ok = await ref.read(weightRepositoryProvider).remove(id);
        return ok ? null : '这条体重记录已经不在了，删除没落上。';
      case DataCenterModule.notes:
        final outcome = await ref.read(notesCommandsProvider).delete(id);
        return outcome.ok ? null : notesReasonText(outcome.reason);
      case DataCenterModule.habits:
        final outcome = await ref.read(habitsCommandsProvider).delete(id);
        return outcome.ok ? null : habitsReasonText(outcome.reason);
      case DataCenterModule.schedule:
        final outcome = await ref.read(scheduleCommandsProvider).delete(id);
        return outcome.ok ? null : scheduleReasonText(outcome.reason);
      case DataCenterModule.sleep:
        final ok = await ref.read(sleepRepositoryProvider).remove(id);
        return ok ? null : '这条睡眠记录已经不在了，删除没落上。';
    }
  } on ToolWriteException catch (error) {
    return error.reason;
  } on ToolReadException {
    return '数据读不出来，这次没有改动任何数据。';
  } on Object {
    return '删除失败，记录仍保留，可重试。';
  }
}

/// Shows the shared strong confirmation and performs the confirmed deletion.
Future<RecordDeleteOutcome> confirmAndDeleteDataCenterRecord({
  required BuildContext context,
  required WidgetRef ref,
  required DataCenterModule module,
  required String id,
  VoidCallback? onRestored,
  Future<bool> Function()? executeConfirmedTool,
}) async {
  final RecordDeletionTarget? target;
  try {
    target = await readRecordDeletionTarget(ref, module, id);
  } on ToolReadException catch (error) {
    if (context.mounted) {
      ref.invalidate(switch (module) {
        DataCenterModule.expiry => expiryListProvider,
        DataCenterModule.ledger => ledgerListProvider,
        DataCenterModule.todo => todoListProvider,
        DataCenterModule.weight => weightListProvider,
        DataCenterModule.notes => notesListProvider,
        DataCenterModule.habits => habitsListProvider,
        DataCenterModule.schedule => scheduleListProvider,
        DataCenterModule.sleep => sleepListProvider,
      });
    }
    return RecordDeleteOutcome(RecordDeleteOutcomeKind.failed, error.reason);
  }
  if (target == null) {
    return const RecordDeleteOutcome(RecordDeleteOutcomeKind.missing);
  }
  if (!context.mounted) {
    return const RecordDeleteOutcome(RecordDeleteOutcomeKind.cancelled);
  }
  if (executeConfirmedTool == null) {
    final copy = deleteConfirmCopyOf(
      module,
      name: target.name,
      checkinCount: target.checkinCount,
      deviceSleep: target.deviceSleep,
    );
    final confirmed = await showStrongConfirm(
      context,
      title: copy.title,
      scopeLines: copy.scopeLines,
      confirmLabel: copy.confirmLabel,
    );
    if (!context.mounted || !confirmed) {
      return const RecordDeleteOutcome(RecordDeleteOutcomeKind.cancelled);
    }
  }
  final cleanup = target.imageNames.isEmpty
      ? null
      : RecordImageCleanup(
          ref.read(storageSessionProvider).service,
          ref.read(recordImageStoreProvider),
        );
  if (cleanup != null && !await cleanup.prepare(target.imageNames)) {
    return const RecordDeleteOutcome(
      RecordDeleteOutcomeKind.failed,
      '无法登记图片清理，记录已保留，请重试。',
    );
  }
  if (!context.mounted) {
    return const RecordDeleteOutcome(RecordDeleteOutcomeKind.cancelled);
  }
  final messenger = ScaffoldMessenger.maybeOf(context);
  final service = ref.read(storageSessionProvider).service;
  final generation = service.replacementGeneration;
  final release = cleanup?.retain(target.imageNames);
  Future<String?> execute() async {
    if (executeConfirmedTool == null) {
      return deleteDataCenterRecord(ref, module, id);
    }
    return await executeConfirmedTool() ? null : '操作未完成，请查看确认卡。';
  }
  Future<bool> Function()? restore;
  final String? failure;
  if (module == DataCenterModule.notes) {
    final container = ProviderScope.containerOf(context, listen: false);
    final undo = NoteDeletionUndo(ref.read(notesCommandsProvider).store, id);
    failure = await undo.capture(execute);
    restore = () => undo.restore(
      stillCurrent: () => generation == service.replacementGeneration,
      historyLimit: container.read(notesCommandsProvider).historyLimit,
    );
  } else {
    restore = target.restore;
    failure = await execute();
  }
  if (failure != null) {
    release?.call();
    return RecordDeleteOutcome(RecordDeleteOutcomeKind.failed, failure);
  }
  final restoreAction = restore;
  if (restoreAction != null && messenger != null && messenger.mounted) {
    Future<bool>? restoring;
    Future<bool> undo() async {
      try {
        if (generation == service.replacementGeneration && await restoreAction()) {
          onRestored?.call();
          return true;
        }
      } on Object {
        /* 通过页面反馈写入失败。 */
      }
      if (messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('无法撤销，请检查当前记录。')));
      }
      return false;
    }

    final notice = messenger.showSnackBar(
      SnackBar(
        persist: false,
        content: Text(
          target.deviceSleep ? '已在本机隐藏「${target.name}」' : '已删除「${target.name}」',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () {
            restoring ??= undo();
          },
        ),
      ),
    );
    unawaited(
      notice.closed.then((_) async {
        await restoring;
        release?.call();
        if (cleanup != null && !await cleanup.finish() && messenger.mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('部分图片将在下次启动时重试清理。')),
          );
        }
      }),
    );
  } else {
    release?.call();
    if (cleanup != null && !await cleanup.finish() && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('记录已删除，部分图片将在下次启动时重试清理。')));
    }
  }
  return const RecordDeleteOutcome(RecordDeleteOutcomeKind.deleted);
}

T? _find<T>(Iterable<T> values, String id, String Function(T value) idOf) {
  for (final value in values) {
    if (idOf(value) == id) return value;
  }
  return null;
}

String _unitShort(String unit) {
  switch (unit) {
    case 'kg':
      return '公斤';
    case 'jin':
      return '斤';
    case 'lb':
      return '磅';
    default:
      return unit;
  }
}
