import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/change_signal.dart';
import '../storage/storage_session.dart' show storageSessionProvider;
import 'personal_memory.dart';
import 'memory_policy.dart';
import 'personal_memory_store.dart';

/// Local management commands; none are exposed to the model as tools.
class PersonalMemoryController {
  /// Connects local management to the authoritative store.
  const PersonalMemoryController(this.store);

  /// The shared persistent store.
  final PersonalMemoryStore store;

  /// Saves only after an explicit form submission.
  Future<void> save({
    PersonalMemory? previous,
    required String title,
    required String content,
    required bool enabled,
    MemoryPrivacy privacy = MemoryPrivacy.ordinary,
    List<MemoryUse> allowedUses = const <MemoryUse>[],
    int? expiresAt,
    bool confirmPrivate = false,
  }) => store.save(
    id: previous?.id,
    expectedRevision: previous?.revision,
    source:
        previous != null &&
            previous.sourceRef?.startsWith('experience:') == true &&
            (previous.content != content.trim() ||
                previous.title != title.trim())
        ? 'correction'
        : null,
    title: title,
    content: content,
    enabled: enabled,
    privacy: privacy,
    allowedUses: allowedUses,
    expiresAt: expiresAt,
    clearExpiry: previous?.expiresAt != null && expiresAt == null,
    confirmPrivate: confirmPrivate,
  );

  /// Updates the per-item AI authorization switch.
  Future<void> setEnabled(PersonalMemory item, bool enabled) =>
      store.setEnabled(item, enabled);

  /// Deletes the confirmed item and its AI permission.
  Future<void> forget(PersonalMemory item) => store.forget(item);
}

/// Application-scoped local commands.
final personalMemoryControllerProvider = Provider<PersonalMemoryController>((
  ref,
) {
  return PersonalMemoryController(
    ref.watch(storageSessionProvider).service.personalMemoryStore,
  );
});

/// Fresh management view, refreshed by successful writes and clear-all.
final personalMemoriesProvider = FutureProvider<PersonalMemoryRead>((
  ref,
) async {
  final session = ref.watch(storageSessionProvider);
  void changed(StorageChangeScope scope) {
    if (scope.involves(StorageChangeScope.personalMemory) ||
        scope.involves(StorageChangeScope.notes)) {
      ref.invalidateSelf();
    }
  }

  session.service.changeSignal.addListener(changed);
  ref.onDispose(() => session.service.changeSignal.removeListener(changed));
  await session.ensureLoaded();
  if (!session.service.gate.isOpen) return const PersonalMemoryRead('busy');
  return session.service.personalMemoryStore.loadState();
});

/// Maps fixed error codes to actionable text, without exposing exceptions.
String personalMemoryError(Object error) {
  final code = error is PersonalMemoryException ? error.code : '';
  return switch (code) {
    'invalidInput' => '名称和内容都要填写，名称最多 40 字，内容最多 500 字。',
    'highlyConfidential' => '高度机密内容不能保存为个人记忆。',
    'privateConfirmation' => '请先确认将这条私密信息保存在本机。',
    'invalidExpiry' => '有效期必须晚于当前时间。',
    'appSetting' => '显示单位、提醒和免打扰等请在设置里修改，个人记忆不会改变这些设置。',
    'duplicateTitle' => '已有同名记忆，请编辑原来的那一条。',
    'limit' => '已保存 50 条记忆，请先整理或忘记不再需要的内容。',
    'stale' || 'notFound' => '这条记忆已发生变化，请返回列表刷新后再试。',
    'busy' => '正在维护数据，请稍后再试。',
    'readFailed' => '个人记忆读取失败，这次没有修改。',
    _ => '这次没有保存成功，请重试。',
  };
}
