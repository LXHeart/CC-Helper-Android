// ============================================================================
// settings/settings_controller.dart —— 设置页控制器（Riverpod）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2（设置页八分组）
//       + docs/android/architecture/development-plan.md §4 批 3
//
// 【纪律】
//   · **写入以落盘成功为成功**（OV-2）→ 失败不改可见数据、不假报成功；
//   · **读不出来就说读不出来**（OV-3）→ 装载失败显示失败态，不伪装默认值；
//   · **不产生任何业务记录**（aux-ui §2）→ 控制器只改偏好、阈值与体重设置；
//   · 单位切换**只改展示单位**，历史记录**不重算**（B1.2/B1.7）。
// ============================================================================

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/domain_models.dart';
import '../chat/chat_controller.dart';
import 'key_store.dart';
import 'settings_models.dart';
import 'settings_store.dart';

/// 设置仓储 Provider（**信封读写通道**）。
final settingsStoreProvider = Provider<SettingsStore>((ref) {
  return SettingsStore(session: ref.read(storageSessionProvider));
});

/// ⚠️ 轻偏好 Provider **已上移到 `settings_store.dart`**（批 6 / client-notify-b6）：
///   通知编排层也要读轻偏好（免打扰时段 / 简报频控），而上移后依赖方向仍是
///   `settings → agent / storage`，**不与 `chat_controller.dart` 成环**。

/// 设置页状态 Provider。
final settingsProvider =
    AsyncNotifierProvider<SettingsController, SettingsState>(SettingsController.new);

/// 设置页控制器（**读 = 信封 / 偏好 / 密钥文件；写 = 各自通道**）。
class SettingsController extends AsyncNotifier<SettingsState> {
  @override
  Future<SettingsState> build() async {
    final loaded = await _load();
    // ⚠️ **轻偏好异步补齐**：偏好走 `shared_preferences`（平台通道），
    //   读不出来 / 未就绪**都不该把整页卡在「读取中」** → 先给信封 + 密钥的真值，
    //   偏好到位后再合并（免打扰时段 / 今日简报 / 界面语言）。
    unawaited(_mergePrefs());
    return loaded;
  }

  /// 读一遍信封与密钥（**任何一处读不出来 → 如实报错**，不伪装默认值）。
  Future<SettingsState> _load() async {
    final store = ref.read(settingsStoreProvider);
    final keyStore = ref.read(fileKeyStoreProvider);
    try {
      await store.ensureReady();
      await keyStore.load();
      final profile = await store.weightProfile();
      final secret = keyStore.currentKey;
      return SettingsState(
        loading: false,
        keyConfigured: (secret ?? '').isNotEmpty,
        keyMask: (secret ?? '').isEmpty ? null : maskSecret(secret),
        threshold: store.threshold,
        notifyEnabled: store.notifyEnabled,
        dndEnabled: store.dndEnabled,
        weightUnit: profile.unit,
        heightCm: profile.heightCm,
        targetWeightKg: profile.targetWeightKg,
        targetDate: profile.targetDate,
      );
    } on Object {
      return const SettingsState(
        loading: false,
        loadError: '设置读取失败，请重试',
      );
    }
  }

  /// 把轻偏好合并进当前状态（**读不出来就保持默认值**，不崩、不假装）。
  Future<void> _mergePrefs() async {
    try {
      final prefs = await ref.read(settingsPrefsProvider.future);
      if (!ref.mounted) return;
      final current = state.value;
      if (current == null) return;
      state = AsyncValue<SettingsState>.data(
        current.copyWith(
          dndStart: prefs.getString(SettingsPrefKeys.dndStart) ?? current.dndStart,
          dndEnd: prefs.getString(SettingsPrefKeys.dndEnd) ?? current.dndEnd,
          briefingEnabled:
              prefs.getBool(SettingsPrefKeys.briefingEnabled) ?? current.briefingEnabled,
          todoSoundDefault: _normalizeTodoSound(
            prefs.getString(SettingsPrefKeys.todoSoundDefault),
          ) ?? current.todoSoundDefault,
          language: InterfaceLanguage.fromCode(
            prefs.getString(SettingsPrefKeys.language) ?? current.language.code,
          ),
        ),
      );
    } on Object {
      // 偏好读不出来 → 保持默认（如实降级，不崩）。
    }
  }

  /// 重新读取（失败重试用）。
  Future<void> reload() async {
    state = const AsyncValue<SettingsState>.loading();
    state = AsyncValue<SettingsState>.data(await _load());
  }
  /// 写入密钥（AUX-AC-01）。
  Future<void> saveKey(String secret) async {
    await _write(
      () => ref.read(fileKeyStoreProvider).save(secret),
      (current) => current.copyWith(
        keyConfigured: true,
        keyMask: maskSecret(secret),
      ),
    );
    // D-B3-03：保存成功即时通知降级状态机（横幅立即消失，不等下一条消息）。
    if (state.value?.keyConfigured ?? false) {
      ref.read(connectivityProvider.notifier).reportKeyConfigured();
    }
  }

  /// 清除密钥（AUX-AC-02）。
  Future<void> clearKey() async {
    await _write(
      () => ref.read(fileKeyStoreProvider).clear(),
      (current) => current.copyWith(
        keyConfigured: false,
        clearKeyMask: true,
      ),
    );
    // D-B3-03：清除成功即时回到降级引导态（横幅立即回来）。
    if (!(state.value?.keyConfigured ?? true)) {
      ref.read(connectivityProvider.notifier).reportKeyCleared();
    }
  }

  /// 写临期阈值（3/7/15/30）。
  Future<void> setThreshold(int days) async {
    await _write(
      () => ref.read(settingsStoreProvider).saveThreshold(days),
      (current) => current.copyWith(threshold: days),
    );
  }

  /// 写到期提醒总开关（AUX-AC-03 的行 UI；行为归批 6）。
  Future<void> setNotifyEnabled(bool enabled) async {
    await _write(
      () => ref.read(settingsStoreProvider).saveNotifyEnabled(enabled),
      (current) => current.copyWith(notifyEnabled: enabled),
    );
  }

  /// 写免打扰开关。
  Future<void> setDndEnabled(bool enabled) async {
    await _write(
      () => ref.read(settingsStoreProvider).saveDndEnabled(enabled),
      (current) => current.copyWith(dndEnabled: enabled),
    );
  }

  /// 写免打扰时段（默认 22:00–08:00）。
  Future<void> setDndWindow(String start, String end) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(
      () async {
        await prefs.setString(SettingsPrefKeys.dndStart, start);
        await prefs.setString(SettingsPrefKeys.dndEnd, end);
        return true;
      },
      (current) => current.copyWith(dndStart: start, dndEnd: end),
    );
  }

  /// 写今日简报开关（默认开；行为归批 6）。
  Future<void> setBriefingEnabled(bool enabled) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(
      () async {
        await prefs.setBool(SettingsPrefKeys.briefingEnabled, enabled);
        return true;
      },
      (current) => current.copyWith(briefingEnabled: enabled),
    );
  }

  /// 写 todo 提醒**全局默认提醒方式**（批 9 S5 · AD-018：`silent` / `sound`；
  ///   未指定默认静默，U12；单条配置仍可覆盖）。
  Future<void> setTodoSoundDefault(String value) async {
    final normalized = value == 'sound' ? 'sound' : 'silent';
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(
      () async {
        await prefs.setString(SettingsPrefKeys.todoSoundDefault, normalized);
        return true;
      },
      (current) => current.copyWith(todoSoundDefault: normalized),
    );
  }

  /// 写体重显示单位（**只改展示单位，历史不重算**；AUX-AC-04）。
  Future<void> setWeightUnit(String unit) async {
    final store = ref.read(settingsStoreProvider);
    final current = state.value;
    if (current == null) return;
    await _write(
      () async {
        final profile = await store.weightProfile();
        return store.saveWeightProfile(profile.copyWith(unit: unit));
      },
      (value) => value.copyWith(weightUnit: unit),
    );
  }

  /// 写身高（厘米；null = 清除）。
  Future<void> setHeightCm(double? heightCm) async {
    final store = ref.read(settingsStoreProvider);
    await _write(
      () async {
        final profile = await store.weightProfile();
        return store.saveWeightProfile(
          profile.copyWith(heightCm: heightCm, clearHeight: heightCm == null),
        );
      },
      (current) => current.copyWith(
        heightCm: heightCm,
        clearHeight: heightCm == null,
      ),
    );
  }

  /// 写目标体重（公斤；null = 清除）。
  Future<void> setTargetWeightKg(double? targetWeightKg) async {
    final store = ref.read(settingsStoreProvider);
    await _write(
      () async {
        final profile = await store.weightProfile();
        return store.saveWeightProfile(
          profile.copyWith(
            targetWeightKg: targetWeightKg,
            clearTargetWeight: targetWeightKg == null,
          ),
        );
      },
      (current) => current.copyWith(
        targetWeightKg: targetWeightKg,
        clearTargetWeight: targetWeightKg == null,
      ),
    );
  }

  /// 写目标日期（`YYYY-MM-DD`；null = 清除）。
  Future<void> setTargetDate(String? targetDate) async {
    final store = ref.read(settingsStoreProvider);
    await _write(
      () async {
        final profile = await store.weightProfile();
        return store.saveWeightProfile(
          profile.copyWith(targetDate: targetDate, clearTargetDate: targetDate == null),
        );
      },
      (current) => current.copyWith(
        targetDate: targetDate,
        clearTargetDate: targetDate == null,
      ),
    );
  }

  /// 写界面语言（**对话语言跟随界面语言**，OQ-05）。
  Future<void> setLanguage(InterfaceLanguage language) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(
      () async {
        await prefs.setString(SettingsPrefKeys.language, language.code);
        return true;
      },
      (current) => current.copyWith(language: language),
    );
  }

  /// 统一的写入通道（**失败不改可见数据、不假报成功**；OV-2）。
  Future<void> _write(
    Future<bool> Function() action,
    SettingsState Function(SettingsState current) apply,
  ) async {
    final current = state.value;
    if (current == null || current.busy) return;
    state = AsyncValue<SettingsState>.data(
      current.copyWith(busy: true, clearActionError: true),
    );
    var ok = false;
    try {
      ok = await action();
    } on Object {
      ok = false;
    }
    if (!ref.mounted) return;
    final base = state.value ?? current;
    state = AsyncValue<SettingsState>.data(
      ok
          ? apply(base).copyWith(busy: false)
          : base.copyWith(busy: false, actionError: '保存失败，请重试'),
    );
  }
}

/// todo 全局默认提醒方式的**闭集归一**（批 9 S5：`silent` / `sound`；集外/未
///   设置 → null = 沿当前默认静默；不猜，U12）。
String? _normalizeTodoSound(String? raw) {
  if (raw == 'sound' || raw == 'silent') return raw;
  return null;
}

/// 体重设置模型（**供外部读取当前值**；避免页面各处重复读信封）。
typedef WeightSettingsSnapshot = WeightProfile;
