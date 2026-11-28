// ============================================================================
// chat/notes_egress_prefs.dart —— 「已说明」记录的**偏好层实装**与 provider
// （批 9 S7 · AD-024 / 工程设计 §6.3）
// ----------------------------------------------------------------------------
// 【为什么放在 chat/（组合层）】
//   · 抽象与内存实现在 `agent/notes_egress.dart`（纯 Dart，不碰平台通道）；
//   · SharedPreferences 是平台通道插件 → 按 development-plan §1.1 分层纪律，
//     插件触点留在组合层（与 `notifyPrefsProvider` 同款做法）；实装直接骑在
//     `settingsPrefsProvider` 的 [SettingsPrefs] 抽象口上——生产 =
//     SharedSettingsPrefs（落盘），测试 / 插件不可用 = MemorySettingsPrefs
//     （进程内），两条路都能用同一份实现。
//   · 轻偏好键已并回集中表 `settings/SettingsPrefKeys.notesEgressExplained`
//     （批 9 S7 曾因单写者纪律就近登记，S8a 收尾并回；键值不变、行为零变化）。
//
// 【候选层】说明的记忆 / 确认细则 = NOTE-AC-14 专业候选（按候选口径落码）。
// ============================================================================

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/notes_egress.dart';
import '../settings/settings_store.dart'
    show SettingsPrefKeys, SettingsPrefs, settingsPrefsProvider;

/// 偏好层实装（骑在 [SettingsPrefs] 抽象口上；读写路径与轻偏好同链）。
class PrefsNotesEgressConsentStore extends NotesEgressConsentStore {
  /// 构造偏好层实装。
  const PrefsNotesEgressConsentStore(this._prefs);

  final SettingsPrefs _prefs;

  /// 读当前指纹集合（坏数据 = 视为未记录——保守方向：宁可重新说明一次，
  /// 绝不漏说明）。
  Set<String> _read() {
    final raw = _prefs.getString(SettingsPrefKeys.notesEgressExplained);
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <String>{};
      return <String>{
        for (final item in decoded)
          if (item is String) item,
      };
    } on Object {
      return <String>{};
    }
  }

  @override
  Future<bool> isExplained(String fingerprint) async =>
      _read().contains(fingerprint);

  @override
  Future<void> markExplained(String fingerprint) async {
    final set = _read();
    if (!set.add(fingerprint)) return;
    await _prefs.setString(
      SettingsPrefKeys.notesEgressExplained,
      jsonEncode(set.toList(growable: false)),
    );
  }

  @override
  Future<void> resetAll() async {
    await _prefs.setString(SettingsPrefKeys.notesEgressExplained, '');
  }

  @override
  Future<int> explainedCount() async => _read().length;
}

/// 笔记出网「已说明」存储（**应用级单例**；懒加载偏好层）。
final notesEgressStoreProvider = FutureProvider<NotesEgressConsentStore>((
  ref,
) async {
  final prefs = await ref.watch(settingsPrefsProvider.future);
  return PrefsNotesEgressConsentStore(prefs);
});
