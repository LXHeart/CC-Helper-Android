// ============================================================================
// settings/settings_store.dart —— 设置页的**读写通道**（信封 + 轻偏好）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-1（主信封字段）
//       + docs/android/requirements/aux-ui.md §2（各分组落位）
//       + requirements/overview.md OV-2（写入以落盘成功为成功）
//
// 【写入口径】
//   · **一切写走 `StorageService.commit`**（改内存库 → `save()` → 失败**快照
//     回滚**）；本文件**不碰 RawStore**（文件 IO 只在 storage 层发生）；
//   · 体重设置（单位 / 身高 / 目标）走 `PersistedWeightRepository.saveProfile`
//     → 与对话里的 `weight.settings` 工具**同一份数据**（aux-ui §2「两入口同源」）；
//   · 轻偏好（免打扰时段 / 今日简报 / 界面语言）走 `shared_preferences`
//     （§1.3「轻偏好 KV」；**密钥不入此库**）。
//
// 【只读纪律】
//   设置页**不产生任何业务记录**（aux-ui §2）→ 这里只改偏好与阈值；
//   体重单位切换**只改展示单位**，历史克数不动（B1.2/B1.7 不重算）。
// ============================================================================

import 'package:shared_preferences/shared_preferences.dart';

import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../agent/persisted_data.dart';
import '../core_logic/core/core.dart';
import '../storage/storage_service.dart';
import 'settings_models.dart';

/// 轻偏好键（**集中登记**，避免各页面各写各的）。
class SettingsPrefKeys {
  const SettingsPrefKeys._();

  /// 免打扰开始（`HH:mm`）。
  static const String dndStart = 'cc_helper.dnd_start';

  /// 免打扰结束（`HH:mm`）。
  static const String dndEnd = 'cc_helper.dnd_end';

  /// 今日简报开关。
  static const String briefingEnabled = 'cc_helper.briefing_enabled';

  /// 界面语言代码。
  static const String language = 'cc_helper.language';
}

/// 轻偏好读写口（**密钥不入此库**，§1.3）。
abstract class SettingsPrefs {
  /// 构造轻偏好。
  const SettingsPrefs();

  /// 读字符串（未设置 = null）。
  String? getString(String key);

  /// 读布尔（未设置 = null）。
  bool? getBool(String key);

  /// 写字符串。
  Future<void> setString(String key, String value);

  /// 写布尔。
  Future<void> setBool(String key, bool value);
}

/// 进程内轻偏好（**测试与偏好读不出来时的兜底**）。
class MemorySettingsPrefs extends SettingsPrefs {
  /// 构造内存偏好。
  MemorySettingsPrefs([Map<String, Object>? initial]) {
    if (initial != null) _values.addAll(initial);
  }

  final Map<String, Object> _values = <String, Object>{};

  @override
  String? getString(String key) {
    final value = _values[key];
    return value is String ? value : null;
  }

  @override
  bool? getBool(String key) {
    final value = _values[key];
    return value is bool ? value : null;
  }

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> setBool(String key, bool value) async {
    _values[key] = value;
  }
}

/// `shared_preferences` 实现（**生产口径**）。
class SharedSettingsPrefs extends SettingsPrefs {
  /// 构造偏好实现。
  const SharedSettingsPrefs(this.prefs);

  /// 底层偏好实例。
  final SharedPreferences prefs;

  @override
  String? getString(String key) => prefs.getString(key);

  @override
  bool? getBool(String key) => prefs.getBool(key);

  @override
  Future<void> setString(String key, String value) async {
    await prefs.setString(key, value);
  }

  @override
  Future<void> setBool(String key, bool value) async {
    await prefs.setBool(key, value);
  }
}

/// 设置页的**信封读写通道**（只改偏好与阈值，不产生业务记录）。
class SettingsStore {
  /// 构造设置仓储。
  SettingsStore({required this.session});

  /// 存储会话（**一次装载、全工程共用**）。
  final StorageSession session;

  /// 存储编排层。
  StorageService get storage => session.service;

  /// 确保存储已装载（**只装一次**）。
  Future<void> ensureReady() => session.ensureLoaded();

  /// 临期阈值（天；**只认合法闭集**，脏值回落默认）。
  int get threshold {
    final value = getDB()?['threshold'];
    if (value is num && kExpiryThresholdOptions.contains(value.toInt())) {
      return value.toInt();
    }
    return kDefaultExpiryThresholdDays;
  }

  /// 到期提醒总开关（默认开）。
  bool get notifyEnabled => getDB()?['notify'] != false;

  /// 免打扰开关（默认关）。
  bool get dndEnabled => getDB()?['dnd'] == true;

  /// 体重设置（单位 / 身高 / 目标体重 / 目标日期）。
  Future<WeightProfile> weightProfile() async {
    final repo = PersistedWeightRepository(session: session);
    return repo.profile();
  }

  /// 写体重设置（**与 `weight.settings` 工具同一份数据**）。
  ///
  /// ⚠️ 只写 `weightSettings`（**不动历史记录的克数**）→ 单位切换是
  ///   「显示换算不重算」（B1.2/B1.7）。
  Future<bool> saveWeightProfile(WeightProfile profile) async {
    final repo = PersistedWeightRepository(session: session);
    try {
      await repo.saveProfile(profile);
      return true;
    } on ToolWriteException {
      return false;
    }
  }

  /// 写信封字段（阈值 / 提醒开关 / 免打扰）。
  ///
  /// ⚠️ **一切写走 `StorageService.commit`**：改内存库 → `save()` 落盘 →
  ///   失败**快照回滚**（OV-2：不改可见数据、不假报成功）。
  Future<bool> patchEnvelope(void Function(Map<String, dynamic> db) apply) async {
    final service = storage;
    return service.commit(() async {
      final db = getDB();
      if (db == null) return false;
      apply(db);
      return service.save(db, quiet: true);
    });
  }

  /// 写临期阈值。
  Future<bool> saveThreshold(int days) {
    if (!kExpiryThresholdOptions.contains(days)) return Future<bool>.value(false);
    return patchEnvelope((db) => db['threshold'] = days);
  }

  /// 写到期提醒总开关。
  Future<bool> saveNotifyEnabled(bool enabled) {
    return patchEnvelope((db) => db['notify'] = enabled);
  }

  /// 写免打扰开关。
  Future<bool> saveDndEnabled(bool enabled) {
    return patchEnvelope((db) => db['dnd'] = enabled);
  }
}
