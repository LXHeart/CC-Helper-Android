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

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/daily_ritual.dart' show DailyRitualSettings;
import '../agent/domain_models.dart';
import '../chat/chat_controller.dart';
import '../notify/daily_ritual_trigger.dart' show scheduleDailyRitualAlarms;
import '../notify/dnd_window.dart' show parseHhMmToMinute;
import '../notify/reminder_preview.dart';
import '../notify/reminder_commander.dart' show ReminderCommander;
import '../notify/reminder_zone_tz.dart' show buildDeviceReminderZone;
import '../notify/todo_alarm_bridge.dart'
    show
        MethodChannelTodoAlarmBridge,
        TodoAlarmDeps,
        TodoAlarmGateway,
        buildSessionTodoAlarmDeps;
import '../storage/envelope.dart'
    show kNoteHistoryMaxLimit, kNoteHistoryMinLimit;
import 'key_store.dart';
import 'settings_models.dart';
import 'settings_store.dart';

/// 灵动岛共用的提醒设置与时区。只在有已配置的提醒时读取。
final FutureProvider<ReminderPreviewInputs> reminderInputsProvider =
    FutureProvider.autoDispose<ReminderPreviewInputs>(
      (ref) => loadReminderPreviewInputs(),
    );

/// 设置仓储 Provider（**信封读写通道**）。
final settingsStoreProvider = Provider<SettingsStore>((ref) {
  return SettingsStore(session: ref.read(storageSessionProvider));
});

/// **待办 alarm 依赖束构建口**（批 10 · AD-030：总开关切换时收敛排程）。
///
/// ⚠️ 独立成 Provider 的唯一目的：**单测可注入 fake 桥 + fake 发布口**，
///   从而断言「关 → 每条 cancel / 开 → 每条重建」的真实效果（生产默认走
///   `buildSessionTodoAlarmDeps` = 真实桥与真实通知口）。
final todoAlarmConvergenceDepsProvider = FutureProvider<TodoAlarmDeps>((
  Ref ref,
) async {
  final session = ref.read(storageSessionProvider);
  final zone = await buildDeviceReminderZone();
  return buildSessionTodoAlarmDeps(session: session, zone: zone);
});

/// **每日规划仪式 · 排程桥**（PA-2A 步骤 7：开关 / 时刻 / 窗口改动后重排
/// 晨 / 晚两条每日任务）。
///
/// ⚠️ 独立成 Provider 的唯一目的：**单测可注入 fake 桥** → 断言「改动后按
///   新值重排」「关 → 撤掉两条」的真实效果（生产默认 =
///   `MethodChannelTodoAlarmBridge`，与 `buildSessionTodoAlarmDeps` 同款）。
final dailyRitualAlarmBridgeProvider = FutureProvider<TodoAlarmGateway>((
  Ref ref,
) async {
  return MethodChannelTodoAlarmBridge();
});

/// ⚠️ 轻偏好 Provider **已上移到 `settings_store.dart`**（批 6 / client-notify-b6）：
///   通知编排层也要读轻偏好（免打扰时段 / 简报频控），而上移后依赖方向仍是
///   `settings → agent / storage`，**不与 `chat_controller.dart` 成环**。

/// 设置页状态 Provider。
final settingsProvider =
    AsyncNotifierProvider<SettingsController, SettingsState>(
      SettingsController.new,
    );

/// 设置页控制器（**读 = 信封 / 偏好 / 密钥文件；写 = 各自通道**）。
class SettingsController extends AsyncNotifier<SettingsState> {
  @override
  Future<SettingsState> build() async {
    // 先呈现已加载的信封；轻偏好就绪后合并，不重建正在加载的控制器。
    // 若偏好在 _load 期间就绪，_withPrefs 会直接合并同一份值。
    ref.listen(settingsPrefsProvider, (_, next) {
      final current = state.value;
      if (current != null && next.value != null) {
        state = AsyncValue.data(_withPrefs(current));
      }
    });
    return _load();
  }

  /// 读一遍信封与密钥（**任何一处读不出来 → 如实报错**，不伪装默认值）。
  ///
  /// ⚠️ **批 10 · C09-1**：旧实现只靠 `try/catch` 兜异常，但**存储降级不抛**
  ///   ——`ioError` / 恢复失败的 `corrupted` / `badVersion` 会返回一个
  ///   「能读、但读到的是兜底默认库」的装载态（`StorageReadState.loadError`）
  ///   → 设置页照渲染「密钥未配置 / 阈值 7 天」的**默认值假象**，而密钥文件
  ///   其实还在。现在**先看装载态**：只有 `ok` / `empty` 才算读得出来。
  ///   catch 仍保留（密钥文件读抛错等）；页面按 `loadError` 渲染失败态。
  Future<SettingsState> _load() async {
    final store = ref.read(settingsStoreProvider);
    final keyStore = ref.read(fileKeyStoreProvider);
    try {
      await store.ensureReady();
      final loaded = await store.session.load();
      // ⚠️ 只有 ok / empty 是「真的读出来了」；其余三态（corrupted /
      //   badVersion / ioError）一律如实报失败 —— 恢复成功的 corrupted
      //   会由存储层翻成 ok（`_recoverCorrupted`），故此判不误伤。
      if (loaded.state != 'ok' && loaded.state != 'empty') {
        return const SettingsState(loading: false, loadError: '设置读取失败，请重试');
      }
      if (!await keyStore.load()) {
        return const SettingsState(loading: false, loadError: '设置读取失败，请重试');
      }
      final profile = await store.weightProfile();
      final secret = keyStore.currentKey;
      return _withPrefs(
        SettingsState(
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
        ),
      );
    } on Object {
      return const SettingsState(loading: false, loadError: '设置读取失败，请重试');
    }
  }

  /// 每一次载入都合并已经就绪的轻偏好；平台尚未就绪时不阻塞页面。
  SettingsState _withPrefs(SettingsState current) {
    final prefs = ref.read(settingsPrefsProvider).value;
    if (prefs == null) return current;
    // 每日规划仪式（PA-2A 步骤 7）：五枚轻偏好经 `DailyRitualSettings.resolve`
    // 一次解析（时钟与窗口合法性都在那儿归一，未设置 / 非法回默认）。
    final ritual = readDailyRitualSettings(prefs);
    return current.copyWith(
      dndStart: prefs.getString(SettingsPrefKeys.dndStart) ?? current.dndStart,
      dndEnd: prefs.getString(SettingsPrefKeys.dndEnd) ?? current.dndEnd,
      briefingEnabled:
          prefs.getBool(SettingsPrefKeys.briefingEnabled) ??
          current.briefingEnabled,
      ritualEnabled: ritual.enabled,
      ritualMorningPushTime: ritual.morningPushTime,
      ritualEveningPushTime: ritual.eveningPushTime,
      ritualWindowStart: ritual.windowStart,
      ritualWindowEnd: ritual.windowEnd,
      todoSoundDefault:
          _normalizeTodoSound(
            prefs.getString(SettingsPrefKeys.todoSoundDefault),
          ) ??
          current.todoSoundDefault,
      todoReminderEnabled:
          prefs.getBool(SettingsPrefKeys.todoReminderEnabled) ??
          current.todoReminderEnabled,
      todoDefaultTiming: resolveTodoDefaultTiming(
        prefs.getString(SettingsPrefKeys.todoDefaultTiming),
      ),
      linkExpiryTodo:
          prefs.getBool(SettingsPrefKeys.linkExpiryTodo) ??
          current.linkExpiryTodo,
      linkOverdueBriefing:
          prefs.getBool(SettingsPrefKeys.linkOverdueBriefing) ??
          current.linkOverdueBriefing,
      linkHabitBreak:
          prefs.getBool(SettingsPrefKeys.linkHabitBreak) ??
          current.linkHabitBreak,
      language: InterfaceLanguage.fromCode(
        prefs.getString(SettingsPrefKeys.language) ?? current.language.code,
      ),
      devToolsHidden:
          prefs.getBool(SettingsPrefKeys.devToolsHidden) ??
          current.devToolsHidden,
      // PA-0B-gap Q2：字符串闭集口径（解析函数自带默认回退，同
      // todoDefaultTiming 模式，不走 `?? current`）。
      noteMaxTags: resolveNoteMaxTags(
        prefs.getString(SettingsPrefKeys.noteMaxTags),
      ),
      // F2：每篇修改记录保留条数（1–1000，脏值 / 越界回默认 10）。
      noteHistoryLimit: readNoteHistoryLimit(prefs),
      // 数据中心列表显示（原型 savedRecordListSettings）：两项同一版本化
      // JSON 值，脏值整条目回默认（不猜半截）。
      recordListSettings: resolveRecordListSettings(
        prefs.getString(SettingsPrefKeys.recordListSettings),
      ),
      // PA-2B 步骤 9：物品到期巡检提醒的提前天数（字符串闭集，默认 3）。
      expiryCheckAheadDays: readExpiryCheckAheadDays(prefs),
      // PA-1B 裁决 6：两档轻偏好走同一「闭集解析自带默认回退」口径
      // （阈值 0.3 / 0.5 / 0.7 → 默认 0.5；过期时长 30 / 90 / 180 → 默认 90）。
      prefConfidenceThreshold: preferenceConfidenceThresholdCode(
        readPreferenceConfidenceThreshold(prefs),
      ),
      candidateTtlDays: readPreferenceCandidateTtlDays(prefs),
    );
  }

  /// 重新读取（失败重试用）。
  Future<void> reload() async {
    state = const AsyncValue<SettingsState>.loading();
    await ref.read(settingsStoreProvider).session.reloadFromDisk();
    if (!ref.mounted) return;
    final loaded = await _load();
    if (!ref.mounted) return;
    state = AsyncValue<SettingsState>.data(loaded);
  }

  /// **静默重读**（清空成功后用；批 10 · C09-4）。
  ///
  /// ⚠️ 与 [reload] 的唯一差别：**不先置 loading** → 页面不会被换成中央
  ///   「正在读取设置…」再换回来（整页闪一下）。读失败时 `_load` 自带
  ///   `loadError` → 页面照旧渲染失败态（如实，不假报成功）。
  Future<void> refreshSilently() async {
    final next = await _load();
    if (!ref.mounted) return;
    state = AsyncValue<SettingsState>.data(next);
  }

  /// 写入密钥（AUX-AC-01）。
  Future<bool> saveKey(String secret) async {
    final value = secret.trim();
    if (value.isEmpty) return clearKey();
    final ok = await _write(
      () => ref.read(fileKeyStoreProvider).save(value),
      (current) =>
          current.copyWith(keyConfigured: true, keyMask: maskSecret(value)),
    );
    // D-B3-03：保存成功即时通知降级状态机（横幅立即消失，不等下一条消息）。
    if (ok && ref.mounted) {
      ref.read(connectivityProvider.notifier).reportKeyConfigured();
    }
    return ok;
  }

  /// 清除密钥（AUX-AC-02）。
  Future<bool> clearKey() async {
    final ok = await _write(
      () => ref.read(fileKeyStoreProvider).clear(),
      (current) => current.copyWith(keyConfigured: false, clearKeyMask: true),
    );
    // D-B3-03：清除成功即时回到降级引导态（横幅立即回来）。
    if (ok && ref.mounted) {
      ref.read(connectivityProvider.notifier).reportKeyCleared();
    }
    return ok;
  }

  /// 写临期阈值（3/7/15/30）。
  Future<void> setThreshold(int days) async {
    await _write(
      () => ref.read(settingsStoreProvider).saveThreshold(days),
      (current) => current.copyWith(threshold: days),
    );
  }

  /// 写「物品到期巡检提醒」提前天数（PA-2B 步骤 9：1/3/7/14/30）。
  ///
  /// · 闭集外值**直接返回**（不落盘、不猜；OV-5）；
  /// · 轻偏好键 `expiry_check_ahead_days` 落**字符串**（同 `noteMaxTags` 口径）；
  /// · 落盘失败 → `_write` 落 `actionError`，不改可见状态（OV-2）。
  Future<void> setExpiryCheckAheadDays(int days) async {
    if (!kExpiryCheckAheadOptions.contains(days)) return;
    await _write(() async {
      final prefs = await ref.read(settingsPrefsProvider.future);
      return writeExpiryCheckAheadDays(prefs, days);
    }, (current) => current.copyWith(expiryCheckAheadDays: days));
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
    if (ref.mounted) ref.invalidate(reminderInputsProvider);
  }

  /// 写免打扰时段（默认 22:00–08:00）。
  Future<void> setDndWindow(String start, String end) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(() async {
      await prefs.setString(SettingsPrefKeys.dndStart, start);
      await prefs.setString(SettingsPrefKeys.dndEnd, end);
      return true;
    }, (current) => current.copyWith(dndStart: start, dndEnd: end));
    if (ref.mounted) ref.invalidate(reminderInputsProvider);
  }

  /// 写今日简报开关（默认开；行为归批 6）。
  Future<void> setBriefingEnabled(bool enabled) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(() async {
      await prefs.setBool(SettingsPrefKeys.briefingEnabled, enabled);
      return true;
    }, (current) => current.copyWith(briefingEnabled: enabled));
  }

  /// 写**「每日规划仪式」开关**（PA-2A 步骤 7；默认开）。
  ///
  /// ⚠️ 关 = 晨间规划与晚间复盘**整段跳过**（推送与入口都不出现）；
  ///   **不删**已生成的当日草稿（设计 §3.1：开关只控推送与入口展示，
  ///   草稿自己按当日失效收尾）。
  /// ⚠️ 写成功后经 [_rescheduleDailyRitual] 按新开关重排 / 撤掉两条每日任务。
  Future<bool> setRitualEnabled(bool enabled) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    final ok = await _write(
      () => writeDailyRitualEnabled(prefs, enabled: enabled),
      (current) => current.copyWith(ritualEnabled: enabled),
    );
    if (!ok) return false;
    await _rescheduleDailyRitual();
    return true;
  }

  /// 写每日规划仪式的**晨 / 晚推送时刻**（`HH:mm`；默认 07:30 / 20:00）。
  ///
  /// ⚠️ 非法时刻**直接拒绝**（不猜，OV-5）：不落盘、不改状态、也不误报
  ///   保存失败（拒绝 ≠ 失败，`actionError` 保持不变）。
  /// ⚠️ 写成功后重排两条每日任务——新时刻从下一次到点起生效（今天已过的
  ///   那次不补推，草稿仅当日有效）。
  Future<bool> setRitualPushTimes({
    required String morning,
    required String evening,
  }) async {
    if (parseHhMmToMinute(morning) == null ||
        parseHhMmToMinute(evening) == null) {
      return false; // 非法时刻拒绝，不落盘
    }
    // 写侧落盘的形态 = 解析后的规范 `HH:mm`（与 resolve 同一归一）。
    final normalized = DailyRitualSettings.resolve(
      morningPushTime: morning,
      eveningPushTime: evening,
    );
    final prefs = await ref.read(settingsPrefsProvider.future);
    final ok = await _write(
      () =>
          writeDailyRitualPushTimes(prefs, morning: morning, evening: evening),
      (current) => current.copyWith(
        ritualMorningPushTime: normalized.morningPushTime,
        ritualEveningPushTime: normalized.eveningPushTime,
      ),
    );
    if (!ok) return false;
    await _rescheduleDailyRitual();
    return true;
  }

  /// 写每日规划仪式的**可用窗口**（`HH:mm` 起止；默认 08:00–22:00）。
  ///
  /// 窗口必须 `起点 < 终点`，否则拒绝（不猜，OV-5）；改后空闲 N 由
  /// `core_logic/ritual/` 按新窗口重算（`SettingsState.ritualSettings` 携带）。
  /// ⚠️ 写成功后重排两条每日任务（窗口不改变推送时刻，但排程入口统一按
  ///   最新轻偏好重算，避免两处各存一份「上次排程用的设置」）。
  Future<bool> setRitualWindow({
    required String start,
    required String end,
  }) async {
    final startMinute = parseHhMmToMinute(start);
    final endMinute = parseHhMmToMinute(end);
    if (startMinute == null || endMinute == null || startMinute >= endMinute) {
      return false; // 非法 / 空窗口拒绝，不落盘
    }
    final normalized = DailyRitualSettings.resolve(
      windowStart: start,
      windowEnd: end,
    );
    final prefs = await ref.read(settingsPrefsProvider.future);
    final ok = await _write(
      () => writeDailyRitualWindow(prefs, start: start, end: end),
      (current) => current.copyWith(
        ritualWindowStart: normalized.windowStart,
        ritualWindowEnd: normalized.windowEnd,
      ),
    );
    if (!ok) return false;
    await _rescheduleDailyRitual();
    return true;
  }

  /// **按最新轻偏好重排仪式两条每日任务**（PA-2A 步骤 6 的排程入口
  /// `scheduleDailyRitualAlarms`）。
  ///
  /// · 读**刚落盘的**轻偏好（排程入口内部经 `loadDailyRitualSettings` 现读）：
  ///   开关关 → 撤掉两条闹钟；开关开 → 按新时刻各排一条；
  /// · 任一步失败**吞掉不假报**（排程引擎故障不反推设置保存；下次应用启动 /
  ///   到点续排 / 开机对账会再收敛——与 `_convergeTodoAlarms` 同口径）。
  Future<void> _rescheduleDailyRitual() async {
    try {
      final prefs = await ref.read(settingsPrefsProvider.future);
      final bridge = await ref.read(dailyRitualAlarmBridgeProvider.future);
      await scheduleDailyRitualAlarms(bridge: bridge, prefs: prefs);
    } on Object {
      // 排不上 / 偏好读不出来 → 如实吞掉（不反推设置保存失败）。
    }
  }

  /// 写跨域联动规则 ① 开关（P1-5：物品 3 天内到期 → 待办建议；默认开）。
  Future<void> setLinkExpiryTodo(bool enabled) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(() async {
      await prefs.setBool(SettingsPrefKeys.linkExpiryTodo, enabled);
      return true;
    }, (current) => current.copyWith(linkExpiryTodo: enabled));
  }

  /// 写跨域联动规则 ② 开关（P1-5：待办逾期 → 次日简报置顶；默认开）。
  Future<void> setLinkOverdueBriefing(bool enabled) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(() async {
      await prefs.setBool(SettingsPrefKeys.linkOverdueBriefing, enabled);
      return true;
    }, (current) => current.copyWith(linkOverdueBriefing: enabled));
  }

  /// 写跨域联动规则 ③ 开关（P1-5：习惯连续中断 3 天 → 简报中性事实提示；
  /// 默认开）。
  Future<void> setLinkHabitBreak(bool enabled) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(() async {
      await prefs.setBool(SettingsPrefKeys.linkHabitBreak, enabled);
      return true;
    }, (current) => current.copyWith(linkHabitBreak: enabled));
  }

  /// 写 todo 提醒**全局默认提醒方式**（批 9 S5 · AD-018：`silent` / `sound`；
  ///   未指定默认静默，U12；单条配置仍可覆盖）。
  Future<void> setTodoSoundDefault(String value) async {
    final normalized = value == 'sound' ? 'sound' : 'silent';
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(() async {
      await prefs.setString(SettingsPrefKeys.todoSoundDefault, normalized);
      return true;
    }, (current) => current.copyWith(todoSoundDefault: normalized));
  }

  /// 写**「待办到期提醒」总开关**（批 10 · AD-030 · AUX-AC-19；默认开）。
  ///
  /// ⚠️ 只管 todo 发布链（物品链的「物品到期提醒」是信封 `db['notify']`）。
  ///   关闭后**不投递、不改账**（候下次开启；不补发历史）。
  /// ⚠️ **切换后同步收敛既有排程**（见 [_convergeTodoAlarms]）：关 → 撤掉全部
  ///   待办 alarm；开 → 按规则重建（否则「关了仍有 alarm 到点被门丢弃」的
  ///   空跑与「开了等下一次业务写才恢复」的滞后都会出现）。
  Future<void> setTodoReminderEnabled(bool enabled) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(() async {
      await prefs.setBool(SettingsPrefKeys.todoReminderEnabled, enabled);
      return true;
    }, (current) => current.copyWith(todoReminderEnabled: enabled));
    if (state.value?.actionError != null) return; // 落盘失败 → 不冒出收敛动作
    ref.invalidate(reminderInputsProvider);
    await _convergeTodoAlarms(enabled: enabled);
  }

  /// **按总开关收敛待办 alarm**（批 10 · AD-030）。
  ///
  /// · 关 → 逐条 `bridge.cancel`（撤排程；账不动、通知在栏由引擎的可见面
  ///   对账收敛）；
  /// · 开 → `syncTask(forceRearmBridge: true)` 逐条重建（同 id 幂等覆盖，
  ///   generation 不加额度）；
  /// · 任一步失败 → **吞掉不假报**（引擎故障不反推设置保存；下一次业务写 /
  ///   扫描对账会再收敛）。
  ///
  /// ⚠️ 只用既有公开面（`ReminderCommander.syncTask` / `deps.bridge.cancel`），
  ///   不改指挥器内部判定（门 / 补投 / 指挥器三处一致的总开关判定已各自就位）。
  Future<void> _convergeTodoAlarms({required bool enabled}) async {
    try {
      // 类型由 provider 推断（analysis_options: omit_local_variable_types）。
      final deps = await ref.read(todoAlarmConvergenceDepsProvider.future);
      final session = deps.session;
      final read = await session.service.todoStore.loadState();
      if (read.state != 'ok' && read.state != 'empty') return; // 读不出来就不动
      final commander = ReminderCommander(deps);
      for (final task in read.tasks) {
        final id = task['id'];
        if (!enabled) {
          if (id is String && id.isNotEmpty) await deps.bridge.cancel(id);
          continue;
        }
        await commander.syncTask(task, forceRearmBridge: true);
      }
    } on Object {
      // 如实吞掉（不反推设置保存失败；下次业务写 / 扫描对账再收敛）。
    }
  }

  /// 写**全局默认提醒时机**（批 10 · AD-030 / AD-018：`10m` / `1h` / `1d` / `7d`）。
  ///
  /// ⚠️ 集外值一律归 `1d`（产品默认，不猜）；单条任务仍可覆盖本行。
  Future<void> setTodoDefaultTiming(String lead) async {
    final normalized = resolveTodoDefaultTiming(lead);
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(() async {
      await prefs.setString(SettingsPrefKeys.todoDefaultTiming, normalized);
      return true;
    }, (current) => current.copyWith(todoDefaultTiming: normalized));
    if (ref.mounted) ref.invalidate(reminderInputsProvider);
  }

  /// 写体重显示单位（**只改展示单位，历史不重算**；AUX-AC-04）。
  Future<void> setWeightUnit(String unit) async {
    final store = ref.read(settingsStoreProvider);
    final current = state.value;
    if (current == null) return;
    await _write(() async {
      final profile = await store.weightProfile();
      return store.saveWeightProfile(profile.copyWith(unit: unit));
    }, (value) => value.copyWith(weightUnit: unit));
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
      (current) =>
          current.copyWith(heightCm: heightCm, clearHeight: heightCm == null),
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
          profile.copyWith(
            targetDate: targetDate,
            clearTargetDate: targetDate == null,
          ),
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
    await _write(() async {
      await prefs.setString(SettingsPrefKeys.language, language.code);
      return true;
    }, (current) => current.copyWith(language: language));
  }

  /// 写工具箱 · 开发文本组是否隐藏（P1-7：默认显示但折叠；隐藏只影响浏览态
  ///   分组展示，搜索仍可找到这些工具）。
  Future<void> setDevToolsHidden(bool hidden) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(() async {
      await prefs.setBool(SettingsPrefKeys.devToolsHidden, hidden);
      return true;
    }, (current) => current.copyWith(devToolsHidden: hidden));
  }

  /// 写**每条笔记标签上限**（PA-0B-gap Q2：设计 2.10 Q2 拍板——用户在设置里
  ///   自选，默认 3；闭集 [kNoteMaxTagsOptions] = 3 / 5 / 10）。
  ///
  /// ⚠️ 闭集外值**直接拒绝**（不猜，OV-5 歧义阶梯）：不落盘、不改状态、
  ///   不误报保存失败（拒绝 ≠ 失败，`actionError` 保持不变）。
  /// ⚠️ 写成功后 invalidate [noteMaxTagsProvider] → 连带重建
  ///   `chat_controller.dart` 的 `toolServicesProvider`，对话链与界面链读
  ///   同一上限（工单风险 2：不可 watch `settingsPrefsProvider`——
  ///   FutureProvider 只解析一次，改设置不触发重建；也不可 watch settings
  ///   一组 Notifier——本文件已 import chat_controller，反向成环且任意 busy
  ///   翻转都会重建全部仓储）。
  /// ⚠️ 重复设置同一值幂等无害（同值覆盖写同一字符串，OV-5 写操作幂等）。
  Future<void> setNoteMaxTags(int n) async {
    if (!kNoteMaxTagsOptions.contains(n)) return; // 闭集外拒绝，不猜
    final prefs = await ref.read(settingsPrefsProvider.future);
    final ok = await _write(() async {
      await prefs.setString(SettingsPrefKeys.noteMaxTags, '$n');
      return true;
    }, (current) => current.copyWith(noteMaxTags: n));
    if (!ok) return; // busy / loadError / 落盘失败 → 不动信号源（OV-2 不假报成功）
    ref.invalidate(noteMaxTagsProvider);
  }

  /// 写**每篇笔记修改记录保留条数**（F2：原型 `noteHistoryLimit`，1–1000）。
  ///
  /// ⚠️ **偏好与历史一起提交**（两者分属两个存储）：先写轻偏好（发布新值），
  ///   再把笔记信封里的历史按每篇新到旧裁到新上限；裁剪失败（读不出笔记库 /
  ///   落盘失败）→ **把偏好写回旧值**并如实失败（不留下「设置说 3 条、
  ///   历史还是 10 条」的半截状态）。
  /// ⚠️ 调高不恢复已淘汰条目（截取是单向的）；越界值直接拒绝（不猜，OV-5）。
  /// 写成功 invalidate [noteHistoryLimitProvider] → 命令层与设置页同帧换值。
  Future<bool> setNoteHistoryLimit(int limit) async {
    if (limit < kNoteHistoryMinLimit || limit > kNoteHistoryMaxLimit) {
      return false;
    }
    final current = state.value;
    if (current == null || current.busy || current.loadError != null) {
      return false;
    }
    final previous = current.noteHistoryLimit;
    final prefs = await ref.read(settingsPrefsProvider.future);
    final notesStore = ref.read(storageSessionProvider).service.notesStore;
    final ok = await _write(() async {
      if (!await writeNoteHistoryLimit(prefs, limit)) return false;
      if (await notesStore.pruneHistory(limit)) return true;
      // 裁剪没落上（笔记库读不出 / 写失败）→ 回滚偏好，历史保持原样。
      await writeNoteHistoryLimit(prefs, previous);
      return false;
    }, (current) => current.copyWith(noteHistoryLimit: limit));
    if (!ok) return false;
    ref.invalidate(noteHistoryLimitProvider);
    return true;
  }

  /// 写**数据中心列表显示偏好**（原型 `savedRecordListSettings`）。
  ///
  /// 行数必须落在 1–100（[RecordListSettings.isValid]）；越界**直接拒绝**：
  /// 不落盘、不改状态、不误报保存失败（拒绝 ≠ 失败，`actionError` 不变）。
  /// 两项写进同一个版本化 JSON 值 → 冷启不会出现半截状态。
  /// 写成功后 invalidate [recordListSettingsProvider] → 八类列表同一帧换页。
  Future<bool> setRecordListSettings(RecordListSettings settings) async {
    if (!settings.isValid) return false; // 越界拒绝，不猜
    final prefs = await ref.read(settingsPrefsProvider.future);
    final ok = await _write(() async {
      await prefs.setString(
        SettingsPrefKeys.recordListSettings,
        jsonEncode(settings.toJson()),
      );
      return true;
    }, (current) => current.copyWith(recordListSettings: settings));
    if (!ok) return false; // busy / loadError / 落盘失败 → 不动信号源
    ref.invalidate(recordListSettingsProvider);
    return true;
  }

  /// 写**偏好可信度阈值**档位（PA-1B 裁决 6：设计 1.3.3 / Q1 / Q7 拍板
  ///   「0.3 / 0.5 / 0.7 三档，默认 0.5」）。
  ///
  /// ⚠️ 闭集外值**直接拒绝**（不猜，OV-5）：不落盘、不改状态、不误报失败。
  /// ⚠️ 只写轻偏好键；发送侧过滤每次组装请求时经 `settingsPrefsProvider`
  ///   现读（`settingsPrefsProvider` 返回的就是同一个偏好实例），无需额外
  ///   失效信号，也不得反向让 chat 依赖本控制器（成环）。
  Future<void> setPrefConfidenceThreshold(double value) async {
    if (!isPreferenceConfidenceThresholdOption(value)) return; // 闭集外拒绝
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(
      () => writePreferenceConfidenceThreshold(prefs, value),
      (current) => current.copyWith(
        prefConfidenceThreshold: preferenceConfidenceThresholdCode(value),
      ),
    );
  }

  /// 写**候选提议过期时长**档位（天；PA-1B 裁决 6：30 / 90 / 180，默认 90）。
  ///
  /// ⚠️ 闭集外值直接拒绝（不猜，OV-5）；只写轻偏好键，生成链在下次生成
  ///   候选提议时现读（已生成条目的 `expiresAt` 不变，裁决 6）。
  Future<void> setCandidateTtlDays(int days) async {
    if (!kPreferenceCandidateTtlDayOptions.contains(days)) return; // 闭集外拒绝
    final prefs = await ref.read(settingsPrefsProvider.future);
    await _write(
      () => writePreferenceCandidateTtlDays(prefs, days),
      (current) => current.copyWith(candidateTtlDays: days),
    );
  }

  /// 统一的写入通道（**失败不改可见数据、不假报成功**；OV-2）。
  Future<bool> _write(
    Future<bool> Function() action,
    SettingsState Function(SettingsState current) apply,
  ) async {
    final current = state.value;
    if (current == null || current.busy || current.loadError != null) {
      return false;
    }
    state = AsyncValue<SettingsState>.data(
      current.copyWith(busy: true, clearActionError: true),
    );
    var ok = false;
    try {
      ok = await action();
    } on Object {
      ok = false;
    }
    if (!ref.mounted) return false;
    final base = state.value ?? current;
    state = AsyncValue<SettingsState>.data(
      ok
          ? apply(base).copyWith(busy: false)
          : base.copyWith(busy: false, actionError: '保存失败，请重试'),
    );
    return ok;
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
