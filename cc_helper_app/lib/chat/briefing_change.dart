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

  static final _lead = RegExp(
    r'^(?:请帮我|帮我|请)?(?:把|将)?(关闭|停用|开启|启用|设置|修改|调整|取消)?(?:早报|晚报)',
  );
  static final _operation = RegExp(
    '只看|只显示|只展示|只留|只保留|排在最前|放到最前|放在最前|置顶|移除|去掉|不看|不显示|不展示|关闭|取消|停用|加上|加入|新增|添加|开启|启用',
  );
  static final _keys = <String, String>{
    for (final entry in briefingLabels.entries) entry.value: entry.key,
    '物品': 'items',
  };
  static final _module = RegExp(_keys.keys.map(RegExp.escape).join('|'));
  static final _absent = RegExp(
    '^(?:今天|今日|明天)?没有(?:${_module.pattern})(?:[、和与](?:${_module.pattern}))*\$',
  );
  static final _time = RegExp(r'(?<![0-9])([0-9]{1,2})[:：]([0-9]{2})(?![0-9])');

  /// 避免把与简报同名的普通待办或笔记当作配置指令。
  static bool matches(String text) {
    final input = text.trim();
    final lead = _lead.firstMatch(input);
    if (lead == null) return false;
    final rest = input.substring(lead.end).trimLeft();
    if (RegExp('提醒(?:我|一下|下)|帮我设个提醒|吗|[?？]').hasMatch(rest)) return false;
    if (lead[1] != null) return true;
    return _operation.matchAsPrefix(rest) != null ||
        RegExp(r'^(?:播报时间|时间)?(?:改为|改成|改到|调到|设为|设置|修改|调整)|^\d{1,2}[:：]')
            .hasMatch(rest) ||
        ((rest.startsWith('把') || _module.matchAsPrefix(rest) != null) &&
            (_operation.hasMatch(rest) ||
                RegExp('记账.*(?:本周|本月|今天|今日)').hasMatch(rest)));
  }

  /// 按片段组合修改。任一指令有歧义时整份草稿都不生成。
  static BriefingChange parse(String text, BriefingPreferences prefs) {
    final periods = BriefingPeriod.values
        .where((p) => text.contains(p.label))
        .toList();
    if (periods.length != 1) {
      throw const FormatException('一次可以调整一份简报。请说明要调整早报还是晚报。');
    }
    final period = periods.single;
    if (prefs.needsReset(period)) {
      throw FormatException('${period.label}设置已损坏，请先在设置中重置这一时段。');
    }
    final before = prefs.configs[period]!;
    var order = before.order;
    var enabled = before.enabled.toSet();
    var active = before.active;
    var time = before.time;
    var range = before.range;
    const unclear = FormatException('请分别说明要调整哪些内容，例如早报去掉待办，加上记账。');
    const conflict = FormatException('前后的设置要求有冲突，请说明最终要保留哪些设置。');
    var changedTime = false;
    bool? requestedActive;
    String? requestedRange;
    final visibility = <String, bool>{};
    void requestVisibility(String key, bool show) {
      if (visibility.putIfAbsent(key, () => show) != show) throw conflict;
    }

    for (final raw in text.trim().split(RegExp(r'[，,。；;\n]'))) {
      final part = raw
          .replaceAll(RegExp(r'\s+'), '')
          .replaceFirst(RegExp(r'^(?:请帮我|帮我|请)?(?:把|将)?'), '')
          .replaceFirst(period.label, '');
      if (part.isEmpty || _absent.hasMatch(part)) continue;
      if (RegExp('如果|没有.*就').hasMatch(part)) {
        throw const FormatException('暂不支持按条件调整简报，请直接说明要改的内容和时间。');
      }
      final ops = _operation.allMatches(part).toList();
      if (ops.length > 1) throw unclear;
      final op = ops.firstOrNull?[0];
      final keys = <String>{
        for (final m in _module.allMatches(part)) _keys[m[0]]!,
      };
      final choices = RegExp('本周|本月|今天|今日').allMatches(part);
      if (choices.length > 1) throw unclear;
      final choice = choices.firstOrNull?[0];
      if (choice != null && !keys.contains('ledger')) throw unclear;
      final match = _time.firstMatch(part);
      if (match != null || RegExp('[0-9][:：]').hasMatch(part)) {
        if (match == null ||
            changedTime ||
            _time.allMatches(part).length != 1 ||
            parseHhMmToMinute(match[0]!.replaceAll('：', ':')) == null) {
          throw const FormatException('请填写一个有效的播报时间，例如 07:30。');
        }
        changedTime = true;
        time = '${match[1]!.padLeft(2, '0')}:${match[2]}';
      }
      if (keys.contains('ledger') && choice != null) {
        range = choice == '今天' ? '今日' : choice;
        if (requestedRange != null && requestedRange != range) throw conflict;
        requestedRange = range;
        if (!period.ranges.contains(range)) {
          throw const FormatException('早报的记账周期可以选本周或本月，统计到昨晚。');
        }
      }
      final rest = part
          .replaceAll(_operation, '')
          .replaceAll(_module, '')
          .replaceAll(_time, '')
          .replaceAll(
            RegExp(
              '播报时间|时间|播报|改为|改成|改到|调到|设为|设置|修改|调整|周期|显示|本周|本月|今天|今日|以及|和|与|、|把|将|再|并|的|请|了|吧',
            ),
            '',
          );
      if (rest.isNotEmpty) throw unclear;
      if (op == null) {
        if (keys.isNotEmpty
            ? (keys.length != 1 || !keys.contains('ledger') || choice == null)
            : match == null) {
          throw unclear;
        }
      } else if (keys.isEmpty) {
        if (!const ['关闭', '停用', '取消', '开启', '启用'].contains(op)) throw unclear;
        active = op == '开启' || op == '启用';
        if (requestedActive != null && requestedActive != active) {
          throw conflict;
        }
        requestedActive = active;
      } else if (op.startsWith('只') || op.endsWith('最前') || op == '置顶') {
        order = [...keys, ...order.where((k) => !keys.contains(k))];
        if (op.startsWith('只')) {
          for (final key in briefingLabels.keys) {
            requestVisibility(key, keys.contains(key));
          }
          enabled = keys;
        }
      } else {
        final show = const ['加上', '加入', '新增', '添加', '开启', '启用'].contains(op);
        for (final key in keys) {
          requestVisibility(key, show);
        }
        if (show) {
          enabled.addAll(keys);
        } else {
          enabled.removeAll(keys);
        }
      }
    }
    if (enabled.isEmpty) throw const FormatException('每份简报至少保留一项内容。');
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
