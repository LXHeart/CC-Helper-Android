import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/change_signal.dart';
import '../storage/storage_session.dart' show storageSessionProvider;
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
  ///
  /// [source] 只有两个取值（[UserPreference.decode] 只认这两个）：记忆页
  /// 手动记录沿用缺省 `manual`；对话检测路（规则 / LLM 两路）显式传
  /// `correction`，并带候选初值 [confidence]（固定 0.5）与 [expiresAt]
  /// （按设置档位换算），见 P1-D 裁决 3 / 10。
  ///
  /// 返回 [PreferenceProposeResult]：`created` 才出候选卡；`merged`
  /// （命中去重或 7 天冷却内）静默不出卡。
  Future<PreferenceProposeResult> propose({
    required PreferenceCategory category,
    required String title,
    required String content,
    String source = 'manual',
    String sourceDetail = '',
    double? confidence,
    int? expiresAt,
  }) => store.propose(
    category: category,
    title: title,
    content: content,
    source: source,
    sourceDetail: sourceDetail,
    confidence: confidence,
    expiresAt: expiresAt,
  );

  /// Edits a pending proposal without activating it.
  Future<void> edit(
    UserPreference item, {
    required PreferenceCategory category,
    required String title,
    required String content,
    String? sourceDetail,
  }) => store.edit(
    item,
    category: category,
    title: title,
    content: content,
    sourceDetail: sourceDetail,
  );

  /// Confirms a pending proposal; only this step makes it effective.
  Future<void> confirm(UserPreference item) => store.confirm(item);

  /// Withdraws a pending proposal without confirming it.
  Future<void> reject(UserPreference item) => store.reject(item);

  /// 已过期条目一键恢复（P1-D 设计 1.3.4，工单步骤 8）：
  /// 置 `active`、`expiresAt = null`、`confidence` 按来源默认值重算；
  /// 只接受已过期条目（`notExpired` 错误码给误触发如实原因）。
  Future<void> reconfirm(UserPreference item) => store.reconfirm(item);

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
    'duplicateContent' => '已有相同内容的偏好，请先处理原来的那一条。',
    'limit' => '已保存 50 条偏好，请先整理或忘记不再需要的内容。',
    // 过期候选仍占待确认名额（store 不看过期）→ 文案要指出它可能已列在
    //   「已过期」分组，避免用户在常规列表里找不到（评审 C8）。
    'pendingExists' => '还有一条待确认的偏好（到期后会显示在「已过期」分组），请先确认或放弃它，再提下一条。',
    'notPending' => '这条偏好已经确认过了，请刷新列表后再试。',
    'pending' => '这条偏好还在待确认，请先确认或放弃它。',
    // P1-D：`reconfirm` 只接受已过期条目；页面「已过期」分组误触发时
    // 给如实原因，不显示成保存失败。
    'notExpired' => '这条偏好还没有过期，不需要恢复。',
    'stale' || 'notFound' => '这条偏好已发生变化，请返回列表刷新后再试。',
    'busy' => '正在维护数据，请稍后再试。',
    'readFailed' => '偏好读取失败，这次没有修改。',
    _ => '这次没有保存成功，请重试。',
  };
}
