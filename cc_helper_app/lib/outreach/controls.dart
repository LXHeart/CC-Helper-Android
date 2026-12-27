import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../notify/outreach_runtime.dart';
import '../settings/background_budget.dart';
import '../settings/settings_store.dart';
import '../settings/model_pool.dart';
import '../settings/strict_ui_preferences.dart';
import 'notices.dart';
import '../notify/review_runtime.dart';
import '../storage/change_signal.dart';
import '../storage/outreach_state.dart';
import '../storage/storage_service.dart';
import '../storage/storage_session.dart';

/// 展示给用户的本机权限与可授权的未完成事项。
typedef Controls = ({
  Map<String, dynamic> box,
  List<Map<String, dynamic>> tasks,
});

/// Missing or stale configuration never enables the external switches.
final FutureProvider<ReviewDestination?> reviewDestinationProvider =
    FutureProvider.autoDispose<ReviewDestination?>((ref) async {
      ref.watch(backgroundBudgetProvider);
      ref.watch(modelPoolProvider);
      final prefs = await ref.watch(strictUiPreferencesProvider.future);
      if (prefs is SharedSettingsPrefs) await prefs.prefs.reload();
      return reviewDestination(prefs);
    }, retry: (_, _) => null);

/// 只有用户进入控制页后才读取，关闭待办许可不读取清单。
final outreachControlsProvider =
    AsyncNotifierProvider<OutreachControls, Controls>(OutreachControls.new);

/// 修改独立用途。开关不能隐式开启普通聊天或后台预算。
class OutreachControls extends AsyncNotifier<Controls> {
  StorageService get _db => ref.read(storageSessionProvider).service;
  @override
  Future<Controls> build() async {
    final signal = _db.changeSignal;
    void refresh(StorageChangeScope scope) {
      if (scope.involves(StorageChangeScope.todo) ||
          scope.involves(StorageChangeScope.preferences)) {
        ref.invalidateSelf();
      }
    }

    signal.addListener(refresh);
    ref.onDispose(() => signal.removeListener(refresh));
    final settings = await OutreachState(_db.rawStore).read();
    final result = settings['todos'] == true
        ? await _db.todoStore.loadState()
        : null;
    if (result != null && TodoStore.isReadError(result.state)) {
      throw StateError('清单不可读');
    }
    return (
      box: settings,
      tasks: [
        if (result != null)
          for (final t in result.tasks)
            if (t['done'] != true) t,
      ],
    );
  }

  /// Clearing a grant is always possible, even after changing providers.
  Future<void> setReviewGrant(String source, String? recipient) async {
    if (!const {
      'reviewHistory',
      'reviewNotes',
      'reviewSummary',
    }.contains(source)) {
      throw ArgumentError();
    }
    final db = _db;
    final prefs = recipient == null
        ? null
        : await ref.read(strictUiPreferencesProvider.future);
    await OutreachState(db.rawStore).locked((box, save) async {
      if (prefs is SharedSettingsPrefs) await prefs.prefs.reload();
      if (recipient != null &&
          (prefs == null ||
              reviewDestination(prefs)?.id != recipient ||
              box['progressChat'] != true ||
              box['enabled'] == false ||
              source != 'reviewSummary' && box[source] != true)) {
        throw StateError('授权条件变更');
      }
      final grants = (box['reviewGrants'] ??= <String, dynamic>{}) as Map;
      if (recipient == null) {
        grants.remove(source);
      } else {
        grants[source] = recipient;
      }
      box['reviewGrantGeneration'] =
          (box['reviewGrantGeneration'] as int? ?? 0) + 1;
      await save();
    }, withClues: false);
    db.changeSignal.emit(StorageChangeScope.preferences);
    if (ref.mounted) ref.invalidateSelf();
    await syncReviewWork(invalidate: true);
  }

  /// 修改一项，只在撤回对应授权时清理依赖数据。
  Future<void> set(
    String name,
    bool value, {
    Map<String, dynamic>? task,
  }) async {
    final db = _db;
    await OutreachState(db.rawStore).edit((box) {
      box['epoch'] = (box['epoch'] as int? ?? 0) + 1;
      if (task != null) {
        final items = (box['items'] ??= <String, dynamic>{}) as Map;
        final id = task['id'];
        final permission =
            (items[id] ??= <String, dynamic>{'created': task['createdAt']})
                as Map;
        if (name == 'notify' && value) {
          permission['baseline'] = registrationVersion(
            task['note'] as String? ?? '',
          );
          permission['zone'] = DateTime.now().timeZoneOffset.inMinutes;
        }
        permission[name] = value;
        if (name == 'notify' && !value) {
          permission.remove('ordinary');
          permission.remove('critical');
        }
        return;
      }
      box[name] = value;
      if (!value &&
          const {
            'reviewHistory',
            'reviewNotes',
            'enabled',
            'progressChat',
          }.contains(name)) {
        if (name == 'enabled' || name == 'progressChat') {
          box.remove('reviewGrants');
        } else {
          (box['reviewGrants'] as Map?)?.remove(name);
        }
        box['reviewGrantGeneration'] =
            (box['reviewGrantGeneration'] as int? ?? 0) + 1;
      }
      if (name == 'autoExperiences' && !value) {
        box.remove('reviewExperiences');
        box['sourceGeneration'] = (box['sourceGeneration'] as int? ?? 0) + 1;
      }
      if (name == 'clues' && !value) {
        box.remove('trip');
        box.remove('chair');
      }
      if (name == 'todos' && !value) box.remove('items');
      if (name == 'care') {
        box.remove('busyDay');
        box.remove('busyVersion');
      }
    });
    db.changeSignal.emit(StorageChangeScope.preferences);
    ref.invalidateSelf();
    if (name == 'history' && !value) {
      await db.scheduleStore.mutate(
        (events) => [for (final e in events) e.copyWith(clearOriginal: true)],
      );
    }
    if (name == 'reviewRhythm' && !value) await resetRhythm();
    if (const {
      'enabled',
      'care',
      'noBusyChat',
      'wishChat',
      'emotionChat',
      'dailyChat',
      'progressChat',
      'reviewHistory',
      'reviewShifts',
      'reviewNotes',
    }.contains(name)) {
      await syncReviewWork(invalidate: true);
    }
    await syncSuggestions(db);
  }

  /// 保留明确的休息指令、免打扰和提醒，仅清除归纳的作息。
  Future<void> resetRhythm() async {
    await ref.read(proactiveReviewProvider).resetRhythm();
    await cancelReviewNotification();
  }

  /// 保留联想开关，仅清除目前暂存的线索。
  Future<void> clearClues() async {
    await OutreachState(_db.rawStore).edit((box) {
      box.remove('trip');
      box.remove('chair');
    });
    _db.changeSignal.emit(StorageChangeScope.preferences);
  }

  /// 只清指定线索。
  Future<void> forget(String key) async {
    await OutreachState(_db.rawStore).edit((box) => box.remove(key));
    _db.changeSignal.emit(StorageChangeScope.preferences);
    ref.invalidateSelf();
  }
}
