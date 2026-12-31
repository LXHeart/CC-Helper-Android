import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core_logic/memory/background_budget.dart';
import 'raw_store.dart';

/// 只迁移用户配置。权限、密钥、投递状态、日志和设备标记均不属于配置。
abstract final class SettingsBackup {
  /// 仅供文件存储映射的逻辑键。
  static const key = 'cc.settings.backup';
  static const Set<String> _strings = {
    'cc.island.preferences.v1',
    'cc.hub.preferences.v1',
    'cc.briefings.v1',
    'cc.voice.hapticStrength.v1',
    'cc_helper.dnd_start',
    'cc_helper.dnd_end',
    'cc_helper.language',
    'cc_helper.theme_mode',
    'cc_helper.schedule_grouping',
    'cc_helper.note_max_tags',
    'cc_helper.record_list_settings.v1',
    'cc_helper.pref_confidence_threshold',
    'cc_helper.expiry_check_ahead_days',
    'cc_helper.today_conflict_buffer_minutes',
    'cc_helper.auto_backup_cycle',
    kBackgroundBudgetPref,
    'cc_helper.ritual_morning_push_time',
    'cc_helper.ritual_evening_push_time',
    'cc_helper.ritual_window_start',
    'cc_helper.ritual_window_end',
    'cc_helper.tool_favorites',
    'cc_helper.brand_appearance.v1',
  };
  static const _flags = {
    'cc_helper.briefing_enabled',
    'cc_helper.todo_reminder_enabled',
    'cc_helper.link_expiry_todo',
    'cc_helper.link_overdue_briefing',
    'cc_helper.link_habit_break',
    'cc_helper.dev_tools_hidden',
    'cc_helper.ritual_enabled',
  };
  static const _numbers = {
    'cc_helper.note_history_limit',
    'cc_helper.chat_context_window',
    'cc_helper.pref_candidate_ttl_days',
    'cc_helper.auto_backup_retention_count',
  };
  static const Set<String> _keys = {..._strings, ..._flags, ..._numbers};

  /// 旧版 prefs 迁移到 values，拒绝未知字段。
  static Map<String, dynamic>? normalize(Object? raw) {
    if (raw is! Map || raw['version'] is! int) return null;
    final data = switch (raw['version']) {
      1 => raw['values'],
      0 => raw['prefs'],
      _ => null,
    };
    if (data is! Map) return null;
    for (final entry in data.entries) {
      final name = entry.key;
      final value = entry.value;
      if (!_keys.contains(name) ||
          (_strings.contains(name) && value is! String) ||
          (_flags.contains(name) && value is! bool) ||
          (_numbers.contains(name) && value is! int)) {
        return null;
      }
    }
    return {'version': 1, 'values': Map<String, dynamic>.from(data)};
  }

  /// 导出和导入都只迁移草稿。内部回滚快照仍需原样保存本机确认状态。
  static Map<String, dynamic>? forTransfer(Object? raw) {
    final data = normalize(raw);
    if (data == null) return null;
    final values = data['values'] as Map<String, dynamic>;
    final saved = values[kBackgroundBudgetPref];
    if (saved is String) {
      try {
        final budget = BackgroundBudgetConfig.fromJson(jsonDecode(saved));
        if (!budget.valid) return null;
        // 仅迁移估算和上限，模型标识、服务地址指纹与授权均留在本机。
        values[kBackgroundBudgetPref] = jsonEncode({
          ...budget.disabled().toJson(),
          'modelAssignment': 'unassigned',
          'endpointId': 'unassigned',
        });
      } on FormatException {
        return null;
      }
    }
    return data;
  }

  /// 读取本机最新配置。
  static Future<RawRead> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final data = normalize({
        'version': 1,
        'values': {
          for (final name in _keys)
            if (prefs.containsKey(name)) name: prefs.get(name),
        },
      });
      if (data != null) return RawRead(RawReadState.present, jsonEncode(data));
    } on Object {
      return const RawRead(RawReadState.ioError);
    }
    return const RawRead(RawReadState.ioError);
  }

  /// 替换白名单内配置，失败由恢复快照回滚。
  static Future<bool> write(Object raw) async {
    try {
      final data = normalize(raw is String ? jsonDecode(raw) : raw);
      if (data == null) return false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final values = data['values'] as Map;
      for (final key in _keys) {
        final value = values[key];
        if (prefs.get(key) == value) continue;
        final saved = await switch (value) {
          String v => prefs.setString(key, v),
          int v => prefs.setInt(key, v),
          bool v => prefs.setBool(key, v),
          _ => prefs.remove(key),
        };
        if (!saved) return false;
      }
      final check = await read();
      return check.state == RawReadState.present &&
          sameRaw(jsonDecode(check.value as String), data);
    } on Object {
      return false;
    }
  }
}
