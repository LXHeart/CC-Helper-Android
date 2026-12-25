import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../notify/dnd_window.dart' show parseHhMmToMinute;
import 'settings_store.dart';

/// 每个时段独立排程、排序和计数。
enum BriefingPeriod {
  /// 统计截至昨晚的收支。
  morning('早报', '07:30', ['本周', '本月'], ['todo', 'schedule', 'habits', 'sleep']),

  /// 统计到生成卡片时。
  evening(
    '晚报',
    '20:30',
    ['今日', '本周', '本月'],
    ['todo', 'schedule', 'habits', 'sleep'],
  );

  const BriefingPeriod(
    this.label,
    this.defaultTime,
    this.ranges,
    this.defaults,
  );

  /// 时段名称。
  final String label;

  /// 本地时间。
  final String defaultTime;

  /// 可选记账周期。
  final List<String> ranges;

  /// 首次使用时可见的模块。
  final List<String> defaults;
}

/// 稳定标识也是历史卡片色块的种类。
const Map<String, String> briefingLabels = {
  'todo': '待办',
  'schedule': '日程',
  'items': '物品到期',
  'ledger': '记账',
  'habits': '习惯',
  'weight': '体重',
  'sleep': '睡眠',
  'notes': '笔记',
  'reminders': '提醒',
};

/// 一份简报的完整设置，包括已关闭模块的排序。
class BriefingConfig {
  /// 归一化旧版顺序和缺省值。
  BriefingConfig(
    this.period, {
    this.active = true,
    String? time,
    String? range,
    Iterable<String>? order,
    Iterable<String>? enabled,
    this.version = 0,
  }) : time = time ?? period.defaultTime,
       range = range ?? period.ranges.first,
       order = List.unmodifiable(
         {
           ...(order ?? period.defaults),
           ...briefingLabels.keys,
         }.where(briefingLabels.containsKey),
       ),
       enabled = Set.unmodifiable(
         (enabled ?? period.defaults).where(briefingLabels.containsKey),
       ) {
    if (this.enabled.isEmpty ||
        !RegExp(r'^[0-9]{2}:[0-9]{2}$').hasMatch(this.time) ||
        parseHhMmToMinute(this.time) == null ||
        !period.ranges.contains(this.range)) {
      throw const FormatException('简报配置无效');
    }
  }

  factory BriefingConfig._read(
    BriefingPeriod period,
    Map<String, dynamic> data,
  ) => BriefingConfig(
    period,
    active: data['active'] as bool,
    time: data['time'] as String,
    range: data['range'] as String,
    order: (data['order'] as List).cast<String>(),
    enabled: (data['enabled'] as List).cast<String>(),
    version: data['version'] as int,
  );

  /// 时段。
  final BriefingPeriod period;

  /// 启用状态。
  final bool active;

  /// 播报时间 HH:mm。
  final String time;

  /// 记账周期。
  final String range;

  /// 全部模块顺序。
  final List<String> order;

  /// 已选模块。
  final Set<String> enabled;

  /// 同一时段每次保存递增，防止过期提议覆盖新设置。
  final int version;

  /// 显示顺序。
  List<String> get visible => order.where(enabled.contains).take(6).toList();

  /// 与统计口径一致的周期名称。
  String get rangeLabel =>
      period == BriefingPeriod.morning ? '$range（截至昨晚）' : range;

  /// 当天的播报时刻。
  DateTime at(DateTime day) {
    final minute = parseHhMmToMinute(time)!;
    return DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
  }

  /// 生成尚未保存的新配置。
  BriefingConfig copyWith({
    bool? active,
    String? time,
    String? range,
    Iterable<String>? order,
    Iterable<String>? enabled,
    int? version,
  }) => BriefingConfig(
    period,
    active: active ?? this.active,
    time: time ?? this.time,
    range: range ?? this.range,
    order: order ?? this.order,
    enabled: enabled ?? this.enabled,
    version: version ?? this.version,
  );

  Map<String, Object> _encode() => {
    'active': active,
    'time': time,
    'range': range,
    'order': order,
    'enabled': order.where(enabled.contains).toList(),
    'version': version,
  };
}

/// 最近确认的对话修改，保留原值和目标版本。
typedef BriefingUndo = ({String id, BriefingConfig before, int version});

/// 两份设置和最近一次可撤销修改一起保存。
class BriefingPreferences {
  BriefingPreferences._(this.configs, this.undo);

  /// 按时段取配置。
  final Map<BriefingPeriod, BriefingConfig> configs;

  /// 最近一次对话修改。
  final BriefingUndo? undo;

  /// 今天到点的简报，按时间排序，同时到点时早报优先。
  List<BriefingConfig> due(DateTime now) =>
      configs.values.where((c) => c.active && !c.at(now).isAfter(now)).toList()
        ..sort(
          (a, b) => a.time == b.time
              ? a.period.index.compareTo(b.period.index)
              : a.time.compareTo(b.time),
        );

  /// 离现在最近的下一次触发点。
  DateTime? next(DateTime now) {
    DateTime? next;
    for (final config in configs.values.where((c) => c.active)) {
      var at = config.at(now);
      if (!at.isAfter(now)) {
        at = config.at(DateTime(now.year, now.month, now.day + 1));
      }
      if (next == null || at.isBefore(next)) next = at;
    }
    return next;
  }

  String _encode() => jsonEncode({
    for (final c in configs.values) c.period.name: c._encode(),
    if (undo case final item?)
      'undo': {
        'period': item.before.period.name,
        'before': item.before._encode(),
        'version': item.version,
        'id': item.id,
      },
  });
}

/// 读写设置与对话共用的版本化配置。
final briefingPreferencesProvider =
    AsyncNotifierProvider<BriefingPreferencesController, BriefingPreferences>(
      BriefingPreferencesController.new,
      retry: (_, _) => null,
    );

/// 保存时统一校验版本。失败时继续使用上次成功的设置。
class BriefingPreferencesController extends AsyncNotifier<BriefingPreferences> {
  static const _key = 'cc.briefings.v1';
  bool _saving = false;

  @override
  Future<BriefingPreferences> build() async {
    final prefs = await ref.watch(settingsPrefsProvider.future);
    final raw = prefs.getString(_key);
    final data = raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
    final legacy = prefs.getBool(SettingsPrefKeys.briefingEnabled) ?? true;
    final configs = {
      for (final period in BriefingPeriod.values)
        period: data == null
            ? BriefingConfig(period, active: legacy)
            : BriefingConfig._read(
                period,
                data[period.name] as Map<String, dynamic>,
              ),
    };
    BriefingUndo? undo;
    if (data?['undo'] case final Map<String, dynamic> saved) {
      final period = BriefingPeriod.values.byName(saved['period'] as String);
      undo = (
        id: saved['id'] as String,
        version: saved['version'] as int,
        before: BriefingConfig._read(
          period,
          saved['before'] as Map<String, dynamic>,
        ),
      );
    }
    return BriefingPreferences._(Map.unmodifiable(configs), undo);
  }

  /// 返回失败原因，成功返回 null。对话修改附上回执消息标识。
  Future<String?> save(
    BriefingConfig draft, {
    String? receipt,
    String? undoId,
  }) async {
    if (_saving) return '正在保存，请稍后再试。';
    final previous = state.requireValue;
    final before = previous.configs[draft.period]!;
    if (before.version != draft.version ||
        (undoId != null && previous.undo?.id != undoId)) {
      return '${draft.period.label}设置已变化，请先核对当前设置。';
    }
    if (undoId == null &&
        draft.enabled.length > 6 &&
        draft.enabled.difference(before.enabled).isNotEmpty) {
      return '每份简报最多显示 6 项，请先取消其他项。';
    }
    final updated = draft.copyWith(version: before.version + 1);
    final undo = receipt != null
        ? (id: receipt, before: before, version: updated.version)
        : undoId == null
        ? previous.undo
        : null;
    final next = BriefingPreferences._(
      Map.unmodifiable({...previous.configs, draft.period: updated}),
      undo,
    );
    _saving = true;
    const failure = '保存失败，请重试。';
    try {
      final prefs = await ref.read(settingsPrefsProvider.future);
      if (!await prefs.trySetString(_key, next._encode())) return failure;
      if (ref.mounted) state = AsyncData(next);
      return null;
    } on Object {
      return failure;
    } finally {
      _saving = false;
    }
  }

  /// 只撤销原回执所对应的版本。
  Future<String?> undo(String id) async {
    final action = state.requireValue.undo;
    if (action == null || action.id != id) return '这次修改已失效，请核对当前设置。';
    return save(action.before.copyWith(version: action.version), undoId: id);
  }
}
