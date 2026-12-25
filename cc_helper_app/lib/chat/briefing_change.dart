import '../agent/cards.dart';
import '../notify/dnd_window.dart';
import '../settings/briefing_preferences.dart';

/// 本地解析设置请求，只生成待确认的草稿。
class BriefingChange {
  /// 当前版本与提议值。
  const BriefingChange(this.before, this.after);

  /// 提议前的设置。
  final BriefingConfig before;

  /// 尚未写入的设置。
  final BriefingConfig after;

  /// 避免把与简报同名的普通待办或笔记当作配置指令。
  static bool matches(String text) =>
      RegExp(r'^(?:请|帮我|请帮我)?(?:把|将|关闭|停用|开启|启用|设置|修改|调整|取消)?(?:早报|晚报)')
          .hasMatch(text);

  /// 不支持的时间、空选择及歧义请求返回可直接展示的提示。
  static BriefingChange parse(String text, BriefingPreferences prefs) {
    final periods = BriefingPeriod.values
        .where((p) => text.contains(p.label))
        .toList();
    if (periods.length != 1) {
      throw const FormatException('一次可以调整一份简报。请说明要调整早报还是晚报。');
    }
    final period = periods.single;
    final before = prefs.configs[period]!;
    final requested = <String, int>{};
    for (final entry in briefingLabels.entries) {
      final index = text.indexOf(entry.key == 'items' ? '物品' : entry.value);
      if (index >= 0) requested[entry.key] = index;
    }
    final keys = requested.keys.toList()
      ..sort((a, b) => requested[a]!.compareTo(requested[b]!));
    var order = before.order;
    var enabled = before.enabled.toSet();
    var active = before.active;
    final only = RegExp('只看|只显示|只展示|只留|只保留').hasMatch(text);
    final first = RegExp('排在最前|放到最前|放在最前|置顶').hasMatch(text);
    if (keys.isNotEmpty) {
      if (only || first) {
        order = [
          ...keys,
          ...before.order.where((k) => !requested.containsKey(k)),
        ];
        if (only) enabled = keys.toSet();
      } else if (RegExp('移除|去掉|不看|不显示|不展示|关闭|取消').hasMatch(text)) {
        enabled.removeAll(keys);
      } else if (RegExp('加上|加入|新增|添加|开启|启用').hasMatch(text)) {
        enabled.addAll(keys);
      }
    } else if (RegExp('关闭|停用|开启|启用|取消').hasMatch(text)) {
      active = RegExp('开启|启用').hasMatch(text);
    }
    if (enabled.length > 6 && enabled.difference(before.enabled).isNotEmpty) {
      throw const FormatException('每份简报最多显示 6 项，请先取消其他项。');
    }
    if (enabled.isEmpty) throw const FormatException('每份简报至少保留一项内容。');
    var time = before.time;
    final match = RegExp(r'(?:^|[^0-9])([0-9]{1,2})[:：]([0-9]{2})(?![0-9])')
        .firstMatch(text);
    if (match != null) time = '${match[1]!.padLeft(2, '0')}:${match[2]}';
    if (parseHhMmToMinute(time) == null ||
        (match == null && RegExp('[0-9][:：]').hasMatch(text))) {
      throw const FormatException('请填写有效的播报时间，例如 07:30。');
    }
    var range = before.range;
    if (requested.containsKey('ledger')) {
      final choice = RegExp('本周|本月|今天|今日').firstMatch(text)?[0];
      if (choice != null) range = choice == '今天' ? '今日' : choice;
      if (!period.ranges.contains(range)) {
        throw const FormatException('早报的记账周期可以选本周或本月，统计到昨晚。');
      }
    }
    final change = BriefingChange(
      before,
      before.copyWith(
        active: active,
        enabled: enabled,
        order: order,
        time: time,
        range: range,
      ),
    );
    if (change.fields.isEmpty) {
      throw const FormatException('设置没有变化。可以试试早报只显示待办和提醒，或晚报改为 21:00。');
    }
    return change;
  }

  /// 仅展示有变化的配置。
  List<CardField> get fields {
    String labels(BriefingConfig c) =>
        c.visible.map((key) => briefingLabels[key]).join('、');
    return [
      if (before.active != after.active)
        CardField(label: '播报', value: after.active ? '开启' : '关闭'),
      if (before.time != after.time)
        CardField(label: '播报时间', value: '${before.time} → ${after.time}'),
      if (before.range != after.range)
        CardField(
          label: '记账周期',
          value: '${before.rangeLabel} → ${after.rangeLabel}',
        ),
      if (labels(before) != labels(after))
        CardField(label: '显示内容', value: labels(after)),
    ];
  }
}
