import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/chat_controller.dart' show storageSessionProvider;
import '../storage/change_signal.dart';
import 'personal_memory.dart';
import 'preference_store.dart';
import 'user_preference.dart';

/// Local preference commands; none are exposed to the model as tools.
///
/// P1-2 偏好层：提议（pending）→ 用户确认 → 生效（active）→ 一键停用
/// （disabled）/ 忘记（删除）。写操作只走 [PreferenceStore]（命令层），
/// UI 不直接碰存储。
class PreferenceController {
  /// Connects local management to the authoritative store.
  const PreferenceController(this.store);

  /// The shared persistent store.
  final PreferenceStore store;

  /// Proposes one preference. It stays pending until the user confirms it.
  Future<void> propose({
    required PreferenceCategory category,
    required String title,
    required String content,
    String sourceDetail = '',
  }) => store.propose(
    category: category,
    title: title,
    content: content,
    sourceDetail: sourceDetail,
  );

  /// Confirms a pending proposal; only this step makes it effective.
  Future<void> confirm(UserPreference item) => store.confirm(item);

  /// Withdraws a pending proposal without confirming it.
  Future<void> reject(UserPreference item) => store.reject(item);

  /// Updates the per-item pause switch (confirmed items only).
  Future<void> setEnabled(UserPreference item, bool enabled) =>
      store.setEnabled(item, enabled);

  /// Deletes the confirmed item and its AI permission.
  Future<void> forget(UserPreference item) => store.forget(item);
}

/// Application-scoped local commands.
final preferenceControllerProvider = Provider<PreferenceController>((ref) {
  return PreferenceController(
    ref.watch(storageSessionProvider).service.preferenceStore,
  );
});

/// Fresh management view, refreshed by successful writes and clear-all.
final preferencesProvider = FutureProvider<PreferenceRead>((ref) async {
  final session = ref.watch(storageSessionProvider);
  void changed(StorageChangeScope scope) {
    if (scope.involves(StorageChangeScope.preferences)) ref.invalidateSelf();
  }

  session.service.changeSignal.addListener(changed);
  ref.onDispose(() => session.service.changeSignal.removeListener(changed));
  await session.ensureLoaded();
  if (!session.service.gate.isOpen) return const PreferenceRead('busy');
  return session.service.preferenceStore.loadState();
});

/// Maps fixed error codes to actionable text, without exposing exceptions.
String preferenceError(Object error) {
  final code = error is PersonalMemoryException ? error.code : '';
  return switch (code) {
    'invalidInput' => '名称和内容都要填写，名称最多 40 字，内容最多 500 字，来源说明最多 200 字。',
    'duplicateTitle' => '已有同名偏好，请先处理原来的那一条。',
    'limit' => '已保存 50 条偏好，请先整理或忘记不再需要的内容。',
    'pendingExists' => '还有一条待确认的偏好，请先确认或放弃它，再提下一条。',
    'notPending' => '这条偏好已经确认过了，请刷新列表后再试。',
    'pending' => '这条偏好还在待确认，请先确认或放弃它。',
    'stale' || 'notFound' => '这条偏好已发生变化，请返回列表刷新后再试。',
    'busy' => '正在维护数据，请稍后再试。',
    'readFailed' => '偏好读取失败，这次没有修改。',
    _ => '这次没有保存成功，请重试。',
  };
}
